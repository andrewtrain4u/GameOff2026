extends Node2D
class_name ItemManager

signal goal_item_matched
signal goal_item_submitted(item_text : String)
signal goal_item_submitted_at(item_text : String, cell_pos : Vector2i)

const SaveManagerScript := preload("res://save_system/save_manager.gd")
const SerializationUtilsScript := preload("res://save_system/serialization_utils.gd")
const PointsPopupScript := preload("res://tilemap/tiles/goal/points_popup.gd")
const PointsPopupScene : PackedScene = preload("res://tilemap/tiles/goal/PointsPopup.tscn")
const TILES_DIR : String = "res://tilemap/tiles"
const MAX_FRAME_DELTA : float = 0.5
const PORT_SLIDE_FRACTION : float = 0.45
const TUNNEL_SLIDE_FRACTION : float = 0.3
const POPUP_RANDOM_OFFSET_FRACTION : float = 0.35
const MERGE_OFFSETS : Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.RIGHT,
	Vector2i.DOWN,
	Vector2i.LEFT,
]

@export var tilemap : TileMapLayer
@export var ore_layer : TileMapLayer
@export var tile_manager : TileManager
@export var item_scene : PackedScene
@export var max_pool_size : int = 50
@export var move_speed : float = 256.0

var active_items : Array[Item] = []
var unused_items : Array[Item] = []
var _consuming_items : Array[Item] = []
var _active_popups : Array[Node2D] = []
var _unused_popups : Array[Node2D] = []
## Maps each item's claimed cell (target_cell when moving, cell_pos when stationary) to that Item.
var occupied_cells : Dictionary[Vector2i, Item] = {}
## Maps source cell_pos to the Item currently departing it while moving toward target_cell.
var departing_cells : Dictionary[Vector2i, Item] = {}
var tracked_tiles : Dictionary[Vector2i, TrackedTileData] = {}
var current_goal_word : String = ""
var tunnel_range_bonus : int = 0

var _tile_data_classes : Dictionary[TileManager.Tile, GDScript] = {}
var _merge_turn : Dictionary[Vector2i, int] = {}
var _current_step_budget : float = 0.0

func _ready() -> void:
	assert(tilemap, "TileMap node not found! Check the export")
	assert(ore_layer, "OreLayer node not found! Check the export")
	assert(tile_manager, "Tile Manager not found! Check the export")
	assert(item_scene, "Item scene not found! Check the export")
	
	_register_tile_data_classes()
	
	for cell_coords : Vector2i in tilemap.get_used_cells():
		var tile : TileManager.Tile = tilemap.get_cell_source_id(cell_coords) as TileManager.Tile
		if tile != TileManager.Tile.AIR and tile != -1:
			var alt_tile : int = tilemap.get_cell_alternative_tile(cell_coords)
			var dir : TileManager.Direction = tile_manager.get_direction_from_transform(alt_tile)
			var flipped : bool = tile_manager.is_transform_flipped(alt_tile)
			_on_tile_editor_tile_placed(tile, cell_coords, tile_manager.get_direction_vector(dir), flipped)

	var save_mgr : Node = SaveManagerScript.get_instance()
	save_mgr.call("register_simulation_node", self)
	save_mgr.call("register_saveable", "items", self, 30)

func _exit_tree() -> void:
	var save_mgr : Node = SaveManagerScript.get_instance()
	save_mgr.call("unregister_simulation_node", self)
	save_mgr.call("unregister_saveable", "items", self)

func _process(delta : float) -> void:
	var remaining_time : float = minf(delta, MAX_FRAME_DELTA)
	if remaining_time <= 0.0:
		return

	if move_speed <= 0.0:
		for tile_data : TrackedTileData in tracked_tiles.values():
			tile_data.update(remaining_time)
		return

	var cell_px : float = _get_cell_pixel_size()
	var max_step_delta : float = maxf(1.0, cell_px * 0.5) / move_speed

	while remaining_time > 0.0:
		var step_delta : float = minf(remaining_time, max_step_delta)
		remaining_time -= step_delta
		_step_simulation(step_delta)

func _get_cell_pixel_size() -> float:
	if tilemap != null and tilemap.tile_set != null:
		return float(mini(tilemap.tile_set.tile_size.x, tilemap.tile_set.tile_size.y))
	return 64.0

func _step_simulation(step_delta : float) -> void:
	_current_step_budget = move_speed * step_delta

	# Phase 1: Advance items already in motion; arrived items settle and keep leftover movement budget.
	_advance_moving_items(_current_step_budget)

	# Phase 2: Update all tracked tiles (goals, trash, tunnels, machines, and spawners).
	for tile_data : TrackedTileData in tracked_tiles.values():
		tile_data.update(step_delta)

	_current_step_budget = 0.0

	# Phase 3 & 4: Resolve new belt moves (downstream-first + closed loops) and apply leftover budget.
	_resolve_and_start_new_movements()

func _advance_moving_items(move_budget : float) -> void:
	for item : Item in active_items:
		if item.is_moving:
			var target_pos : Vector2 = tilemap.map_to_local(item.target_cell)
			var dist : float = item.position.distance_to(target_pos)
			if dist <= move_budget + 0.0001:
				item.position = target_pos
				if departing_cells.get(item.cell_pos) == item:
					departing_cells.erase(item.cell_pos)
				item.cell_pos = item.target_cell
				item.is_moving = false
				item.remaining_move = maxf(0.0, move_budget - dist)
			else:
				item.position = item.position.move_toward(target_pos, move_budget)
				item.remaining_move = 0.0
		else:
			item.remaining_move = move_budget

func _resolve_and_start_new_movements() -> void:
	var newly_moving : Array[Item] = []
	var open_cells : Array[Vector2i] = []
	var queued_open : Dictionary[Vector2i, bool] = {}

	# Seed open conveyor cells targeted by stationary items' preferred outputs.
	for item : Item in active_items:
		if item.is_moving:
			continue
		var tile_data : TrackedTileData = tracked_tiles.get(item.cell_pos)
		if tile_data == null or not tile_data.is_conveyor:
			continue
		var out_dirs : Array[Vector2i] = tile_data.get_output_directions(item)
		if out_dirs.is_empty():
			continue
		var pref_cell : Vector2i = item.cell_pos + out_dirs[0]
		if _is_conveyor_cell_open(pref_cell) and not queued_open.has(pref_cell):
			queued_open[pref_cell] = true
			open_cells.append(pref_cell)

	# Stage A: Downstream pull wavefront with round-robin merges and splitter fallback support.
	while true:
		var read_idx : int = 0
		while read_idx < open_cells.size():
			var target_cell : Vector2i = open_cells[read_idx]
			read_idx += 1
			queued_open.erase(target_cell)
			_try_pull_into_open_cell(target_cell, false, newly_moving, open_cells, queued_open)
		open_cells.clear()

		var fallback_cells : Array[Vector2i] = []
		var queued_fallback : Dictionary[Vector2i, bool] = {}
		for item : Item in active_items:
			if item.is_moving:
				continue
			var tile_data : TrackedTileData = tracked_tiles.get(item.cell_pos)
			if tile_data == null or not tile_data.is_conveyor:
				continue
			var out_dirs : Array[Vector2i] = tile_data.get_output_directions(item)
			for i : int in range(1, out_dirs.size()):
				var alt_cell : Vector2i = item.cell_pos + out_dirs[i]
				if _is_conveyor_cell_open(alt_cell) and not queued_fallback.has(alt_cell):
					queued_fallback[alt_cell] = true
					fallback_cells.append(alt_cell)

		if fallback_cells.is_empty():
			break

		var progressed : bool = false
		for alt_cell : Vector2i in fallback_cells:
			if _try_pull_into_open_cell(alt_cell, true, newly_moving, open_cells, queued_open):
				progressed = true
		if not progressed:
			break

	for item : Item in newly_moving:
		_advance_newly_started_item(item)

	# Stage B: Detect and rotate completely full closed conveyor loops.
	var visit_state : Dictionary[Vector2i, int] = {}
	var stack_cells : Array[Vector2i] = []
	for item : Item in active_items:
		if item.is_moving:
			continue
		if visit_state.get(item.cell_pos, 0) == 0:
			_find_and_commit_cycle(item.cell_pos, visit_state, stack_cells)

	for item : Item in active_items:
		if not item.is_moving:
			item.remaining_move = 0.0

func _is_conveyor_cell_open(cell_pos : Vector2i) -> bool:
	if occupied_cells.has(cell_pos):
		return false
	var tile_data : TrackedTileData = tracked_tiles.get(cell_pos)
	return tile_data != null and tile_data.is_conveyor

func _try_pull_into_open_cell(
	target_cell : Vector2i,
	allow_fallback : bool,
	newly_moving : Array[Item],
	open_cells : Array[Vector2i],
	queued_open : Dictionary[Vector2i, bool]
) -> bool:
	if not _is_conveyor_cell_open(target_cell):
		return false

	var last_turn : int = _merge_turn.get(target_cell, -1)
	for step : int in range(1, 5):
		var dir_idx : int = posmod(last_turn + step, 4)
		var from_cell : Vector2i = target_cell + MERGE_OFFSETS[dir_idx]
		var cand_item : Item = get_settled_item_at(from_cell)
		if cand_item == null:
			continue
		var from_tile : TrackedTileData = tracked_tiles.get(from_cell)
		if from_tile == null or not from_tile.is_conveyor:
			continue
		var out_dirs : Array[Vector2i] = from_tile.get_output_directions(cand_item)
		if out_dirs.is_empty():
			continue

		var wanted_dir : Vector2i = target_cell - from_cell
		var matches : bool = out_dirs[0] == wanted_dir
		if not matches and allow_fallback:
			for i : int in range(1, out_dirs.size()):
				if out_dirs[i] == wanted_dir:
					matches = true
					break
		if not matches:
			continue

		_commit_item_move(cand_item, target_cell, from_tile, dir_idx)
		newly_moving.append(cand_item)
		if not queued_open.has(from_cell):
			queued_open[from_cell] = true
			open_cells.append(from_cell)
		return true

	return false

func _commit_item_move(item : Item, target_cell : Vector2i, from_tile : TrackedTileData, merge_dir_idx : int) -> void:
	var from_cell : Vector2i = item.cell_pos
	if occupied_cells.get(from_cell) == item:
		occupied_cells.erase(from_cell)
	departing_cells[from_cell] = item
	occupied_cells[target_cell] = item
	item.target_cell = target_cell
	item.is_moving = true
	_merge_turn[target_cell] = merge_dir_idx
	from_tile.on_item_routed(item, target_cell - from_cell)

func _advance_newly_started_item(item : Item) -> void:
	var start_pos : Vector2 = tilemap.map_to_local(item.cell_pos)
	var end_pos : Vector2 = tilemap.map_to_local(item.target_cell)
	var total_dist : float = start_pos.distance_to(end_pos)
	var step_dist : float = item.remaining_move

	# Never advance further along our cell than the item currently departing target_cell.
	var ahead_item : Item = departing_cells.get(item.target_cell)
	if ahead_item != null and ahead_item != item:
		var ahead_origin : Vector2 = tilemap.map_to_local(ahead_item.cell_pos)
		var ahead_dist : float = ahead_origin.distance_to(ahead_item.position)
		step_dist = minf(step_dist, ahead_dist)

	step_dist = clampf(step_dist, 0.0, maxf(0.0, total_dist - 0.001))
	item.position = start_pos.move_toward(end_pos, step_dist)
	item.remaining_move = 0.0

func _find_and_commit_cycle(cell : Vector2i, visit_state : Dictionary[Vector2i, int], stack_cells : Array[Vector2i]) -> bool:
	var item : Item = get_settled_item_at(cell)
	if item == null:
		visit_state[cell] = 2
		return false
	var tile_data : TrackedTileData = tracked_tiles.get(cell)
	if tile_data == null or not tile_data.is_conveyor:
		visit_state[cell] = 2
		return false

	visit_state[cell] = 1
	stack_cells.append(cell)

	var out_dirs : Array[Vector2i] = tile_data.get_output_directions(item)
	for dir : Vector2i in out_dirs:
		var next_cell : Vector2i = cell + dir
		var next_tile : TrackedTileData = tracked_tiles.get(next_cell)
		if next_tile == null or not next_tile.is_conveyor:
			continue
		var next_state : int = visit_state.get(next_cell, 0)
		if next_state == 1:
			var cycle_start_idx : int = stack_cells.find(next_cell)
			if cycle_start_idx != -1:
				var cycle_slice : Array[Vector2i] = stack_cells.slice(cycle_start_idx)
				_commit_cycle_moves(cycle_slice)
				stack_cells.pop_back()
				visit_state[cell] = 2
				return true
		elif next_state == 0:
			if get_settled_item_at(next_cell) != null:
				if _find_and_commit_cycle(next_cell, visit_state, stack_cells) and item.is_moving:
					stack_cells.pop_back()
					visit_state[cell] = 2
					return true

	stack_cells.pop_back()
	visit_state[cell] = 2
	return false

func _commit_cycle_moves(cycle_cells : Array[Vector2i]) -> void:
	var count : int = cycle_cells.size()
	if count < 2:
		return

	var cycle_items : Array[Item] = []
	var cycle_move : float = INF
	for cell : Vector2i in cycle_cells:
		var itm : Item = get_settled_item_at(cell)
		if itm == null:
			return
		cycle_items.append(itm)
		cycle_move = minf(cycle_move, itm.remaining_move)

	for i : int in range(count):
		var from_cell : Vector2i = cycle_cells[i]
		var to_cell : Vector2i = cycle_cells[(i + 1) % count]
		var itm : Item = cycle_items[i]
		var from_tile : TrackedTileData = tracked_tiles.get(from_cell)

		departing_cells[from_cell] = itm
		occupied_cells[to_cell] = itm
		itm.target_cell = to_cell
		itm.is_moving = true

		var merge_idx : int = MERGE_OFFSETS.find(from_cell - to_cell)
		if merge_idx != -1:
			_merge_turn[to_cell] = merge_idx

		if from_tile != null:
			from_tile.on_item_routed(itm, to_cell - from_cell)

	for i : int in range(count):
		var itm : Item = cycle_items[i]
		var start_pos : Vector2 = tilemap.map_to_local(itm.cell_pos)
		var end_pos : Vector2 = tilemap.map_to_local(itm.target_cell)
		var total_dist : float = start_pos.distance_to(end_pos)
		var step_dist : float = clampf(cycle_move, 0.0, maxf(0.0, total_dist - 0.001))
		itm.position = start_pos.move_toward(end_pos, step_dist)
		itm.remaining_move = 0.0

func get_settled_item_at(cell_pos : Vector2i) -> Item:
	var item : Item = occupied_cells.get(cell_pos)
	if item != null and not item.is_moving and item.cell_pos == cell_pos:
		return item
	return null

func get_directed_settled_item(from_cell : Vector2i, into_cell : Vector2i) -> Item:
	var item : Item = get_settled_item_at(from_cell)
	if item == null:
		return null
	var from_tile : TrackedTileData = tracked_tiles.get(from_cell)
	if from_tile == null or not from_tile.is_conveyor:
		return null
	var out_dirs : Array[Vector2i] = from_tile.get_output_directions(item)
	if out_dirs.is_empty():
		return null
	var wanted_dir : Vector2i = into_cell - from_cell
	if out_dirs[0] == wanted_dir:
		return item
	if not _is_conveyor_cell_open(from_cell + out_dirs[0]):
		for i : int in range(1, out_dirs.size()):
			if out_dirs[i] == wanted_dir:
				return item
	return null

func consume_settled_item(item : Item, into_cell : Vector2i) -> void:
	if item == null:
		return
	var from_cell : Vector2i = item.cell_pos
	var from_tile : TrackedTileData = tracked_tiles.get(from_cell)
	if from_tile != null:
		from_tile.on_item_routed(item, into_cell - from_cell)

	var slide_offset : Vector2 = (tilemap.map_to_local(into_cell) - item.position) * PORT_SLIDE_FRACTION
	_consume_item_visually(item, slide_offset)

func can_spawn_item_at(cell_pos : Vector2i) -> bool:
	if occupied_cells.has(cell_pos) or departing_cells.has(cell_pos):
		return false
	var tile_data : TrackedTileData = tracked_tiles.get(cell_pos)
	return tile_data != null and tile_data.is_conveyor

func teleport_item(item : Item, dest_cell : Vector2i) -> bool:
	if item == null or item.is_moving or not can_spawn_item_at(dest_cell):
		return false

	var entry_cell : Vector2i = item.cell_pos
	var entry_tile : TrackedTileData = tracked_tiles.get(entry_cell)
	var travel_dir : Vector2 = Vector2(entry_tile.direction) if entry_tile != null else Vector2(dest_cell - entry_cell).normalized()
	var slide_vec : Vector2 = travel_dir * (_get_cell_pixel_size() * TUNNEL_SLIDE_FRACTION)

	# Spawn a purely visual proxy at the tunnel entrance so throughput to dest_cell is instant.
	_spawn_consume_proxy(item.text, item.position, slide_vec)

	if occupied_cells.get(entry_cell) == item:
		occupied_cells.erase(entry_cell)
	occupied_cells[dest_cell] = item
	item.cell_pos = dest_cell
	item.target_cell = dest_cell
	item.position = tilemap.map_to_local(dest_cell)
	item.play_spawn_animation(-slide_vec)
	return true

func _spawn_consume_proxy(item_text : String, world_pos : Vector2, slide_offset : Vector2) -> void:
	var proxy : Item = _acquire_item_instance()
	proxy.text = item_text
	proxy.is_moving = false
	proxy.remaining_move = 0.0
	proxy.position = world_pos
	proxy.reset_visuals()
	_consuming_items.append(proxy)
	proxy.play_consume_animation(slide_offset, _on_consume_animation_finished.bind(proxy))

func _acquire_item_instance() -> Item:
	if not unused_items.is_empty():
		var pooled_item : Item = unused_items.pop_back()
		pooled_item.visible = true
		pooled_item.reset_visuals()
		return pooled_item
	var inst : Item = item_scene.instantiate() as Item
	add_child(inst)
	inst.reset_visuals()
	return inst

func create_new_item(cell_pos : Vector2i, initial_string : String, from_port_cell : Variant = null) -> Item:
	if not can_spawn_item_at(cell_pos):
		return null
	
	var new_item : Item = _acquire_item_instance()
	new_item.text = initial_string
	new_item.cell_pos = cell_pos
	new_item.target_cell = cell_pos
	new_item.is_moving = false
	new_item.remaining_move = _current_step_budget
	var spawn_pos : Vector2 = tilemap.map_to_local(cell_pos)
	new_item.position = spawn_pos

	var from_offset : Vector2 = Vector2.ZERO
	if from_port_cell is Vector2i:
		from_offset = (tilemap.map_to_local(from_port_cell as Vector2i) - spawn_pos) * PORT_SLIDE_FRACTION
	new_item.play_spawn_animation(from_offset)
	
	active_items.append(new_item)
	occupied_cells[cell_pos] = new_item
	return new_item

func _detach_item_from_simulation(item : Item) -> void:
	var index : int = active_items.find(item)
	if index != -1:
		active_items.remove_at(index)
	
	if occupied_cells.get(item.cell_pos) == item:
		occupied_cells.erase(item.cell_pos)
	if occupied_cells.get(item.target_cell) == item:
		occupied_cells.erase(item.target_cell)
	if departing_cells.get(item.cell_pos) == item:
		departing_cells.erase(item.cell_pos)
	
	item.is_moving = false
	item.remaining_move = 0.0

func _return_item_to_pool(item : Item) -> void:
	item.reset_visuals()
	if unused_items.size() < max_pool_size:
		item.visible = false
		if not unused_items.has(item):
			unused_items.append(item)
	else:
		item.queue_free()

func _consume_item_visually(item : Item, slide_offset : Vector2) -> void:
	_detach_item_from_simulation(item)
	if not _consuming_items.has(item):
		_consuming_items.append(item)
	item.play_consume_animation(slide_offset, _on_consume_animation_finished.bind(item))

func _on_consume_animation_finished(item : Item) -> void:
	if not is_instance_valid(item):
		return
	var idx : int = _consuming_items.find(item)
	if idx == -1:
		return
	_consuming_items.remove_at(idx)
	_return_item_to_pool(item)

func remove_item(item : Item) -> void:
	_detach_item_from_simulation(item)
	var consuming_idx : int = _consuming_items.find(item)
	if consuming_idx != -1:
		_consuming_items.remove_at(consuming_idx)
	_return_item_to_pool(item)

func clear_all_items() -> void:
	for i : int in range(active_items.size() - 1, -1, -1):
		remove_item(active_items[i])
	for i : int in range(_consuming_items.size() - 1, -1, -1):
		var consuming_item : Item = _consuming_items[i]
		_consuming_items.remove_at(i)
		if is_instance_valid(consuming_item):
			_return_item_to_pool(consuming_item)
	for i : int in range(_active_popups.size() - 1, -1, -1):
		var popup : Node2D = _active_popups[i]
		_active_popups.remove_at(i)
		if is_instance_valid(popup):
			_return_popup_to_pool(popup)
	occupied_cells.clear()
	departing_cells.clear()
	_merge_turn.clear()

func get_tunnel_range_bonus() -> int:
	return tunnel_range_bonus

func get_tile_cost_at(cell_coords : Vector2i, fallback_tile : TileManager.Tile = TileManager.Tile.AIR) -> int:
	var tile_data : TrackedTileData = tracked_tiles.get(cell_coords)
	if tile_data != null:
		return tile_data.cost
	if fallback_tile != TileManager.Tile.AIR and tile_manager != null:
		return tile_manager.get_tile_cost(fallback_tile)
	return 0

func get_filter_text_at(cell_coords : Vector2i) -> String:
	var tile_data : TrackedTileData = tracked_tiles.get(cell_coords)
	if tile_data is FilterTileData:
		return (tile_data as FilterTileData).filter_text
	return ""

func get_tile_state_at(cell_coords : Vector2i) -> Dictionary:
	var tile_data : TrackedTileData = tracked_tiles.get(cell_coords)
	if tile_data != null:
		return tile_data.serialize()
	return {}

func set_tile_state_at(cell_coords : Vector2i, state : Dictionary) -> void:
	var tile_data : TrackedTileData = tracked_tiles.get(cell_coords)
	if tile_data != null and not state.is_empty():
		tile_data.deserialize(state)

func get_ore_letter_at(cell_coords : Vector2i) -> String:
	if not ore_layer:
		return ""
	var ore_id : int = ore_layer.get_cell_source_id(cell_coords)
	return tile_manager.get_ore_letter(ore_id)

func set_goal_word(word : String) -> void:
	current_goal_word = word

func submit_goal_item(item_text : String, at_cell : Variant = null) -> void:
	goal_item_submitted.emit(item_text)
	if at_cell is Vector2i:
		goal_item_submitted_at.emit(item_text, at_cell as Vector2i)
	if not current_goal_word.is_empty() and item_text == current_goal_word:
		goal_item_matched.emit()

func spawn_points_popup(points_amount : int, cell_pos : Vector2i) -> void:
	if points_amount <= 0 or tilemap == null:
		return
	var popup : Node2D = _acquire_popup_instance()
	var base_pos : Vector2 = tilemap.map_to_local(cell_pos)
	var spread : float = _get_cell_pixel_size() * POPUP_RANDOM_OFFSET_FRACTION
	var random_offset : Vector2 = Vector2(
		randf_range(-spread, spread),
		randf_range(-spread, spread)
	)
	popup.position = base_pos + random_offset
	_active_popups.append(popup)
	popup.call("play", points_amount, _on_popup_finished.bind(popup))

func _acquire_popup_instance() -> Node2D:
	if not _unused_popups.is_empty():
		var pooled_popup : Node2D = _unused_popups.pop_back()
		pooled_popup.visible = true
		pooled_popup.call("reset_visuals")
		return pooled_popup
	var inst : Node2D = PointsPopupScene.instantiate() as Node2D
	add_child(inst)
	inst.call("reset_visuals")
	return inst

func _on_popup_finished(popup : Node2D) -> void:
	if not is_instance_valid(popup):
		return
	var idx : int = _active_popups.find(popup)
	if idx == -1:
		return
	_active_popups.remove_at(idx)
	_return_popup_to_pool(popup)

func _return_popup_to_pool(popup : Node2D) -> void:
	popup.call("reset_visuals")
	if _unused_popups.size() < max_pool_size:
		popup.visible = false
		if not _unused_popups.has(popup):
			_unused_popups.append(popup)
	else:
		popup.queue_free()

func reset_save_state() -> void:
	clear_all_items()

func save_data() -> Dictionary:
	var serialized_items : Array[Dictionary] = []
	for item : Item in active_items:
		var progress : float = 0.0
		if item.is_moving and item.cell_pos != item.target_cell:
			var start_pos : Vector2 = tilemap.map_to_local(item.cell_pos)
			var end_pos : Vector2 = tilemap.map_to_local(item.target_cell)
			var total_dist : float = start_pos.distance_to(end_pos)
			if total_dist > 0.001:
				progress = clampf(start_pos.distance_to(item.position) / total_dist, 0.0, 1.0)
		serialized_items.append({
			"text": item.text,
			"cell": SerializationUtilsScript.vec2i_to_array(item.cell_pos),
			"target": SerializationUtilsScript.vec2i_to_array(item.target_cell),
			"moving": item.is_moving,
			"progress": snappedf(progress, 0.001),
		})
	return {
		"items": serialized_items,
	}

func load_data(data : Dictionary) -> void:
	clear_all_items()
	var saved_items : Variant = data.get("items", [])
	if not (saved_items is Array):
		return

	for entry : Variant in saved_items:
		if not (entry is Dictionary):
			continue
		var item_dict : Dictionary = entry as Dictionary
		var cell_pos : Vector2i = SerializationUtilsScript.array_to_vec2i(item_dict.get("cell"))
		var target_cell : Vector2i = SerializationUtilsScript.array_to_vec2i(item_dict.get("target"), cell_pos)
		var is_moving : bool = bool(item_dict.get("moving", false)) and (cell_pos != target_cell)
		var progress : float = clampf(float(item_dict.get("progress", 0.0)), 0.0, 1.0)
		var text_str : String = String(item_dict.get("text", ""))

		# Verify cell still has a valid conveyor before restoring item
		var current_tile : TrackedTileData = tracked_tiles.get(cell_pos)
		if current_tile == null or not current_tile.is_conveyor:
			continue

		if is_moving:
			var next_tile : TrackedTileData = tracked_tiles.get(target_cell)
			if next_tile == null or not next_tile.is_conveyor or occupied_cells.has(target_cell) or departing_cells.has(cell_pos):
				is_moving = false
				target_cell = cell_pos
				progress = 0.0

		if not is_moving and occupied_cells.has(cell_pos):
			continue

		var restored_item : Item = _acquire_item_instance()
		restored_item.text = text_str
		restored_item.cell_pos = cell_pos
		restored_item.target_cell = target_cell
		restored_item.is_moving = is_moving
		restored_item.remaining_move = 0.0

		var start_pos : Vector2 = tilemap.map_to_local(cell_pos)
		if is_moving:
			var end_pos : Vector2 = tilemap.map_to_local(target_cell)
			restored_item.position = start_pos.lerp(end_pos, progress)
			occupied_cells[target_cell] = restored_item
			departing_cells[cell_pos] = restored_item
		else:
			restored_item.position = start_pos
			occupied_cells[cell_pos] = restored_item

		active_items.append(restored_item)

func _handle_conveyor_removed(cell_coords : Vector2i) -> void:
	_merge_turn.erase(cell_coords)

	# Remove any item currently departing the removed cell
	var departing_item : Item = departing_cells.get(cell_coords)
	if departing_item != null:
		remove_item(departing_item)

	var item : Item = occupied_cells.get(cell_coords)
	if item == null:
		return

	# If the item is settled on the removed cell, delete it; if moving toward it, roll back cleanly
	if item.cell_pos == cell_coords:
		remove_item(item)
	elif item.target_cell == cell_coords:
		_rollback_item_move(item)

func _rollback_item_move(item : Item) -> void:
	var origin : Vector2i = item.cell_pos
	if occupied_cells.get(item.target_cell) == item:
		occupied_cells.erase(item.target_cell)
	if departing_cells.get(origin) == item:
		departing_cells.erase(origin)

	var follower : Item = occupied_cells.get(origin)
	if follower != null and follower != item and follower.is_moving and follower.target_cell == origin:
		_rollback_item_move(follower)

	var origin_tile : TrackedTileData = tracked_tiles.get(origin)
	if origin_tile != null and origin_tile.is_conveyor and not occupied_cells.has(origin):
		item.target_cell = origin
		item.is_moving = false
		item.remaining_move = 0.0
		item.position = tilemap.map_to_local(origin)
		occupied_cells[origin] = item
	else:
		remove_item(item)

func _register_tile_data_classes() -> void:
	_tile_data_classes.clear()

	var global_classes : Array[Dictionary] = ProjectSettings.get_global_class_list()
	var base_map : Dictionary[StringName, StringName] = {}
	for entry : Dictionary in global_classes:
		var cls_name : StringName = StringName(entry.get("class", &""))
		var base_name : StringName = StringName(entry.get("base", &""))
		if not cls_name.is_empty():
			base_map[cls_name] = base_name

	for entry : Dictionary in global_classes:
		var cls_name : StringName = StringName(entry.get("class", &""))
		if _inherits_from_tracked_tile_data(cls_name, base_map):
			var path : String = String(entry.get("path", ""))
			if not path.is_empty():
				_try_register_tile_script(path)

	_scan_tile_scripts_recursive(TILES_DIR)

func _inherits_from_tracked_tile_data(cls_name : StringName, base_map : Dictionary[StringName, StringName]) -> bool:
	var cur : StringName = base_map.get(cls_name, &"")
	while not cur.is_empty():
		if cur == &"TrackedTileData":
			return true
		cur = base_map.get(cur, &"")
	return false

func _scan_tile_scripts_recursive(dir_path : String) -> void:
	for entry : String in ResourceLoader.list_directory(dir_path):
		if entry.ends_with("/"):
			_scan_tile_scripts_recursive(dir_path.path_join(entry.trim_suffix("/")))
		elif entry.ends_with(".gd"):
			_try_register_tile_script(dir_path.path_join(entry))

func _try_register_tile_script(path : String) -> void:
	var res : Resource = ResourceLoader.load(path)
	if not (res is GDScript):
		return
	var script : GDScript = res as GDScript
	if not _script_extends_tracked_tile_data(script):
		return
	var constants : Dictionary = script.get_script_constant_map()
	if constants.has("TILE"):
		var tile_val : Variant = constants["TILE"]
		if tile_val is int:
			_tile_data_classes[tile_val as TileManager.Tile] = script

func _script_extends_tracked_tile_data(script : GDScript) -> bool:
	var base : Script = script.get_base_script()
	while base != null:
		if base == TrackedTileData:
			return true
		base = base.get_base_script()
	return false

func _create_tile_data(tile : TileManager.Tile, cell_coords : Vector2i, direction : Vector2i, is_flipped : bool = false) -> TrackedTileData:
	if _tile_data_classes.is_empty():
		_register_tile_data_classes()
	var script : GDScript = _tile_data_classes.get(tile)
	if script != null:
		return script.new(cell_coords, tile, self, tilemap, direction, is_flipped)
	return null

func _on_tile_editor_tile_placed(tile : TileManager.Tile, cell_coords : Vector2i, direction : Vector2i, is_flipped : bool = false, filter_text : String = "") -> void:
	if tracked_tiles.has(cell_coords):
		tracked_tiles[cell_coords].destroy()
		tracked_tiles.erase(cell_coords)
	var tile_data : TrackedTileData = _create_tile_data(tile, cell_coords, direction, is_flipped)
	if tile_data != null:
		if tile_data is FilterTileData and not filter_text.is_empty():
			(tile_data as FilterTileData).set_filter_text(filter_text)
		tracked_tiles[cell_coords] = tile_data
		if not tile_data.is_conveyor:
			_handle_conveyor_removed(cell_coords)
	else:
		_handle_conveyor_removed(cell_coords)

func _on_tile_editor_tile_removed(_tile : TileManager.Tile, cell_coords : Vector2i) -> void:
	if tracked_tiles.has(cell_coords):
		tracked_tiles[cell_coords].destroy()
		tracked_tiles.erase(cell_coords)
	_handle_conveyor_removed(cell_coords)
