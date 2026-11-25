extends Node2D

signal tile_placed(tile : TileManager.Tile, cell_coords : Vector2i, direction : Vector2i, is_flipped : bool, filter_text : String)
signal tile_removed(tile : TileManager.Tile, cell_coords : Vector2i)

const SaveManagerScript := preload("res://save_system/save_manager.gd")
const SerializationUtilsScript := preload("res://save_system/serialization_utils.gd")

@export var tilemap : TileMapLayer
@export var ore_layer : TileMapLayer
@export var tile_manager : TileManager
@export var selection_manager : SelectionManager
@export var item_manager : ItemManager
@export var goal_tracker : GoalTracker
@export var particle_player : ParticlePlayer
@export var placement_delay : float = 0.15

const MAX_TILE_SIZE : Vector2i = Vector2i(5, 5)

class PendingPlacement:
	var tile : TileManager.Tile
	var cell_coords : Vector2i
	var direction : TileManager.Direction
	var is_flipped : bool
	var filter_text : String
	var time_remaining : float
	var rect : Rect2
	var cost : int

	func _init(p_tile : TileManager.Tile, p_coords : Vector2i, p_dir : TileManager.Direction, p_flipped : bool, p_filter : String, p_delay : float, p_rect : Rect2, p_cost : int) -> void:
		tile = p_tile
		cell_coords = p_coords
		direction = p_dir
		is_flipped = p_flipped
		filter_text = p_filter
		time_remaining = p_delay
		rect = p_rect
		cost = p_cost

var pending_placements : Array[PendingPlacement] = []
var has_last_drag_conveyor : bool = false
var last_drag_conveyor_cell : Vector2i = Vector2i.ZERO

func _ready() -> void:
	assert(tilemap, "TileMap node not found! Check the export")
	assert(ore_layer, "OreLayer node not found! Check the export")
	assert(tile_manager, "Tile Manager not found! Check the export")
	assert(selection_manager, "Selection Manager not found! Check the export")
	assert(item_manager, "Item Manager not found! Check the export")

	if goal_tracker == null:
		goal_tracker = get_tree().get_first_node_in_group(&"goal_tracker") as GoalTracker
	
	tile_manager.active_tile = TileManager.Tile.AIR

	var save_mgr : Node = SaveManagerScript.get_instance()
	save_mgr.call("register_simulation_node", self)
	save_mgr.call("register_saveable", "world", self, 20)

func _exit_tree() -> void:
	var save_mgr : Node = SaveManagerScript.get_instance()
	save_mgr.call("unregister_simulation_node", self)
	save_mgr.call("unregister_saveable", "world", self)

func _process(delta: float) -> void:
	_update_pending_placements(delta)

	if not Input.is_action_pressed("Place") or not tile_manager.is_conveyor_tile(tile_manager.active_tile):
		has_last_drag_conveyor = false

	var viewport : Viewport = get_viewport()
	var hovered_control : Control = viewport.gui_get_hovered_control()
	var focus_owner : Control = viewport.gui_get_focus_owner()
	
	if Input.is_action_just_pressed("Place") and focus_owner is LineEdit and hovered_control != focus_owner:
		focus_owner.release_focus()
		focus_owner = null
	
	var is_interacting_with_ui : bool = hovered_control != null or focus_owner is LineEdit
	var cell_coords : Vector2i = tilemap.local_to_map(get_local_mouse_position())

	if selection_manager.mode == SelectionManager.Mode.SELECTING:
		if Input.is_action_just_pressed("Clear"):
			selection_manager.cancel()
			tile_manager.active_tile = TileManager.Tile.AIR
			return
		if Input.is_action_pressed("Place"):
			if selection_manager.point_2 != cell_coords:
				selection_manager.update_drag_selection(cell_coords)
				selection_manager.selection_cost = get_selection_cost()
		else:
			selection_manager.end_drag_selection(cell_coords)
			selection_manager.selection_cost = get_selection_cost()
		return

	if is_interacting_with_ui:
		return

	if Input.is_action_just_pressed("Clear"):
		selection_manager.cancel()
		tile_manager.active_tile = TileManager.Tile.AIR
		return

	if Input.is_key_pressed(KEY_SHIFT) and Input.is_action_just_pressed("Place"):
		selection_manager.begin_drag_selection(cell_coords)
		selection_manager.selection_cost = get_selection_cost()
		return

	if Input.is_action_just_pressed("Paste"):
		selection_manager.start_pasting()

	match selection_manager.mode:
		SelectionManager.Mode.SELECTED:
			if Input.is_action_just_pressed("Copy"):
				copy_selection(false)
			elif Input.is_action_just_pressed("Cut"):
				copy_selection(true)
			elif Input.is_action_just_pressed("Place") or Input.is_action_just_pressed("Delete"):
				selection_manager.cancel()

		SelectionManager.Mode.PASTING:
			if Input.is_action_just_pressed("Rotate"):
				selection_manager.rotate_clipboard(tile_manager)
			if Input.is_action_just_pressed("Flip"):
				selection_manager.flip_clipboard()
			if Input.is_action_just_pressed("Place"):
				paste_clipboard(cell_coords)
			elif Input.is_action_just_pressed("Delete"):
				selection_manager.cancel()

		SelectionManager.Mode.NONE:
			if Input.is_action_pressed("Place") and not Input.is_key_pressed(KEY_SHIFT):
				var active_tile : TileManager.Tile = tile_manager.active_tile
				if tile_manager.is_conveyor_tile(active_tile):
					_handle_conveyor_drag_placement(active_tile, cell_coords)
				elif active_tile != TileManager.Tile.AIR and can_place_tile(cell_coords, active_tile, tile_manager.direction, tile_manager.is_flipped):
					queue_tile_placement(active_tile, cell_coords, tile_manager.direction, tile_manager.is_flipped, "")
			
			if Input.is_action_pressed("Delete"):
				delete_tile(cell_coords)
			
			if Input.is_action_just_pressed("Rotate"):
				tile_manager.rotate_active_tile()
			
			if Input.is_action_just_pressed("Flip"):
				tile_manager.flip_active_tile()

func _handle_conveyor_drag_placement(active_tile : TileManager.Tile, target_cell : Vector2i) -> void:
	if not has_last_drag_conveyor:
		if can_place_tile(target_cell, active_tile, tile_manager.direction, tile_manager.is_flipped):
			if queue_tile_placement(active_tile, target_cell, tile_manager.direction, tile_manager.is_flipped, ""):
				has_last_drag_conveyor = true
				last_drag_conveyor_cell = target_cell
		elif _is_conveyor_at_or_pending(target_cell):
			has_last_drag_conveyor = true
			last_drag_conveyor_cell = target_cell
		return

	if target_cell == last_drag_conveyor_cell:
		return

	var path_cells : Array[Vector2i] = _get_conveyor_drag_path(last_drag_conveyor_cell, target_cell)
	for next_cell : Vector2i in path_cells:
		var step : Vector2i = next_cell - last_drag_conveyor_cell
		var step_dir : TileManager.Direction = tile_manager.get_direction_from_vector(step)
		tile_manager.direction = step_dir
		_redirect_conveyor_at(last_drag_conveyor_cell, step_dir)

		if can_place_tile(next_cell, active_tile, tile_manager.direction, tile_manager.is_flipped):
			if queue_tile_placement(active_tile, next_cell, tile_manager.direction, tile_manager.is_flipped, ""):
				last_drag_conveyor_cell = next_cell
			else:
				break
		elif _is_conveyor_at_or_pending(next_cell):
			last_drag_conveyor_cell = next_cell
		else:
			break

func _get_conveyor_drag_path(from_cell : Vector2i, to_cell : Vector2i) -> Array[Vector2i]:
	var path : Array[Vector2i] = []
	var diff : Vector2i = to_cell - from_cell
	var cur : Vector2i = from_cell
	var cur_dir_vec : Vector2i = tile_manager.get_direction_vector(tile_manager.direction)

	# Prefer continuing along the current conveyor direction first before turning
	var x_first : bool = true
	if cur_dir_vec.x != 0 and signi(diff.x) == cur_dir_vec.x:
		x_first = true
	elif cur_dir_vec.y != 0 and signi(diff.y) == cur_dir_vec.y:
		x_first = false
	elif abs(diff.y) > abs(diff.x):
		x_first = false

	# If the preferred intermediate corner cell is blocked by a non-conveyor tile, try the other axis first
	if diff.x != 0 and diff.y != 0:
		var first_corner : Vector2i = Vector2i(to_cell.x, from_cell.y) if x_first else Vector2i(from_cell.x, to_cell.y)
		if not can_place_tile(first_corner, TileManager.Tile.CONVEYOR, tile_manager.direction, tile_manager.is_flipped, false) and not _is_conveyor_at_or_pending(first_corner):
			x_first = not x_first

	if x_first:
		var step_x : int = signi(diff.x)
		while cur.x != to_cell.x:
			cur.x += step_x
			path.append(cur)
		var step_y : int = signi(diff.y)
		while cur.y != to_cell.y:
			cur.y += step_y
			path.append(cur)
	else:
		var step_y : int = signi(diff.y)
		while cur.y != to_cell.y:
			cur.y += step_y
			path.append(cur)
		var step_x : int = signi(diff.x)
		while cur.x != to_cell.x:
			cur.x += step_x
			path.append(cur)

	return path

func _is_conveyor_at_or_pending(cell_coords : Vector2i) -> bool:
	for pending : PendingPlacement in pending_placements:
		if pending.cell_coords == cell_coords and tile_manager.is_conveyor_tile(pending.tile):
			return true
	var existing_tile : TileManager.Tile = tilemap.get_cell_source_id(cell_coords) as TileManager.Tile
	return tile_manager.is_conveyor_tile(existing_tile)

func _redirect_conveyor_at(cell_coords : Vector2i, new_dir : TileManager.Direction) -> void:
	for pending : PendingPlacement in pending_placements:
		if pending.cell_coords == cell_coords and tile_manager.is_conveyor_tile(pending.tile):
			pending.direction = new_dir
			return

	var existing_tile : TileManager.Tile = tilemap.get_cell_source_id(cell_coords) as TileManager.Tile
	if tile_manager.is_conveyor_tile(existing_tile):
		var alt_tile : int = tilemap.get_cell_alternative_tile(cell_coords)
		var flipped : bool = tile_manager.is_transform_flipped(alt_tile)
		var new_alt : int = tile_manager.get_direction_transform(new_dir, flipped)
		tilemap.set_cell(cell_coords, existing_tile, Vector2i.ZERO, new_alt)
		tile_placed.emit(existing_tile, cell_coords, tile_manager.get_direction_vector(new_dir), flipped, "")
		_update_conveyor_and_neighbors(cell_coords)

func queue_tile_placement(tile : TileManager.Tile, cell_coords : Vector2i, dir : TileManager.Direction, flipped : bool, filter_text : String = "", spend_cost : bool = true) -> bool:
	var cost : int = tile_manager.get_tile_cost(tile)
	if spend_cost and goal_tracker != null and not goal_tracker.spend_points(cost):
		return false

	if particle_player != null:
		particle_player.play_placement_particles(tile, cell_coords, dir, flipped)
	
	if placement_delay <= 0.0:
		_finalize_tile_placement(tile, cell_coords, dir, flipped, filter_text)
		return true
	
	var tile_rect : Rect2 = tile_manager.get_tile_rect(tile, dir, flipped)
	tile_rect.position += Vector2(cell_coords)
	var pending := PendingPlacement.new(tile, cell_coords, dir, flipped, filter_text, placement_delay, tile_rect, cost)
	pending_placements.append(pending)
	return true

func flush_pending_placements() -> void:
	while not pending_placements.is_empty():
		var pending : PendingPlacement = pending_placements.pop_front()
		_finalize_tile_placement(pending.tile, pending.cell_coords, pending.direction, pending.is_flipped, pending.filter_text)

func _update_pending_placements(delta : float) -> void:
	for i : int in range(pending_placements.size() - 1, -1, -1):
		var pending : PendingPlacement = pending_placements[i]
		pending.time_remaining -= delta
		if pending.time_remaining <= 0.0:
			pending_placements.remove_at(i)
			_finalize_tile_placement(pending.tile, pending.cell_coords, pending.direction, pending.is_flipped, pending.filter_text)

func _finalize_tile_placement(tile : TileManager.Tile, cell_coords : Vector2i, dir : TileManager.Direction, flipped : bool, filter_text : String) -> void:
	var alt_tile : int = tile_manager.get_direction_transform(dir, flipped)
	tilemap.set_cell(cell_coords, tile, Vector2i.ZERO, alt_tile)
	tile_placed.emit(tile, cell_coords, tile_manager.get_direction_vector(dir), flipped, filter_text)
	if tile_manager.is_conveyor_tile(tile):
		_update_conveyor_and_neighbors(cell_coords)
	if selection_manager.mode == SelectionManager.Mode.SELECTING or selection_manager.mode == SelectionManager.Mode.SELECTED:
		selection_manager.selection_cost = get_selection_cost()

func _update_conveyor_and_neighbors(cell_coords : Vector2i) -> void:
	_update_conveyor_autotile(cell_coords)
	for dir_vec : Vector2i in TileManager.direction_vectors.values():
		_update_conveyor_autotile(cell_coords + dir_vec)

func _update_conveyor_autotile(cell_coords : Vector2i) -> void:
	var current_tile : TileManager.Tile = tilemap.get_cell_source_id(cell_coords) as TileManager.Tile
	if not tile_manager.is_conveyor_tile(current_tile):
		return

	var current_alt : int = tilemap.get_cell_alternative_tile(cell_coords)
	var out_dir : TileManager.Direction = tile_manager.get_direction_from_transform(current_alt)
	var out_vec : Vector2i = tile_manager.get_direction_vector(out_dir)

	# Relative to out_dir:
	# Behind is -out_vec
	# Right side (when facing out_dir) is Vector2i(-out_vec.y, out_vec.x)
	# Left side (when facing out_dir) is Vector2i(out_vec.y, -out_vec.x)
	var behind_vec : Vector2i = -out_vec
	var right_side_vec : Vector2i = Vector2i(-out_vec.y, out_vec.x)
	var left_side_vec : Vector2i = Vector2i(out_vec.y, -out_vec.x)

	var has_behind : bool = _does_conveyor_feed_into(cell_coords + behind_vec, cell_coords)
	var has_right : bool = _does_conveyor_feed_into(cell_coords + right_side_vec, cell_coords)
	var has_left : bool = _does_conveyor_feed_into(cell_coords + left_side_vec, cell_coords)

	var target_tile : TileManager.Tile = TileManager.Tile.CONVEYOR
	var target_flipped : bool = false

	if not has_behind and (has_right != has_left):
		target_tile = TileManager.Tile.CONVEYOR_CORNER
		# Base conveyor_corner.svg faces UP and takes input from the RIGHT (unflipped).
		# When input comes from the LEFT side relative to output, flip horizontally.
		target_flipped = has_left

	var target_alt : int = tile_manager.get_direction_transform(out_dir, target_flipped)
	if current_tile != target_tile or current_alt != target_alt:
		tilemap.set_cell(cell_coords, target_tile, Vector2i.ZERO, target_alt)
		tile_placed.emit(target_tile, cell_coords, out_vec, target_flipped, "")

func _does_conveyor_feed_into(from_cell : Vector2i, to_cell : Vector2i) -> bool:
	var neighbor_tile : TileManager.Tile = tilemap.get_cell_source_id(from_cell) as TileManager.Tile
	if not tile_manager.is_conveyor_tile(neighbor_tile):
		return false
	var neighbor_alt : int = tilemap.get_cell_alternative_tile(from_cell)
	var neighbor_dir : TileManager.Direction = tile_manager.get_direction_from_transform(neighbor_alt)
	var neighbor_out_vec : Vector2i = tile_manager.get_direction_vector(neighbor_dir)
	return from_cell + neighbor_out_vec == to_cell

func get_selection_cost() -> int:
	var rect : Rect2i = selection_manager.get_selection_rect()
	var origins : Dictionary[Vector2i, bool] = {}

	for x : int in range(rect.position.x, rect.end.x):
		for y : int in range(rect.position.y, rect.end.y):
			var origin : Variant = get_large_tile_origin(Vector2i(x, y))
			if origin != null:
				origins[origin as Vector2i] = true

	var total_cost : int = 0
	for origin_coords : Vector2i in origins.keys():
		var tile : TileManager.Tile = tilemap.get_cell_source_id(origin_coords) as TileManager.Tile
		if tile == TileManager.Tile.AIR or tile == TileManager.Tile.GOAL or tile == -1:
			continue
		total_cost += item_manager.get_tile_cost_at(origin_coords, tile)
	return total_cost

func copy_selection(cut : bool = false) -> void:
	var rect : Rect2i = selection_manager.get_selection_rect()
	var center : Vector2i = (rect.position + rect.end - Vector2i.ONE) / 2
	var origins : Dictionary[Vector2i, bool] = {}

	for x : int in range(rect.position.x, rect.end.x):
		for y : int in range(rect.position.y, rect.end.y):
			var origin : Variant = get_large_tile_origin(Vector2i(x, y))
			if origin != null:
				origins[origin as Vector2i] = true

	selection_manager.clipboard.clear()
	for origin_coords : Vector2i in origins.keys():
		var tile : TileManager.Tile = tilemap.get_cell_source_id(origin_coords) as TileManager.Tile
		if tile == TileManager.Tile.AIR or tile == TileManager.Tile.GOAL or tile == -1:
			continue
		var alt_tile : int = tilemap.get_cell_alternative_tile(origin_coords)
		var dir : TileManager.Direction = tile_manager.get_direction_from_transform(alt_tile)
		var flipped : bool = tile_manager.is_transform_flipped(alt_tile)
		var filter_text : String = item_manager.get_filter_text_at(origin_coords)
		var item := SelectionManager.ClipboardItem.new(origin_coords - center, tile, dir, flipped, filter_text)
		selection_manager.clipboard.append(item)

	if cut:
		for origin_coords : Vector2i in origins.keys():
			delete_tile(origin_coords)
		selection_manager.cancel()

	selection_manager.clipboard_updated.emit()

func paste_clipboard(center_coords : Vector2i) -> void:
	if selection_manager.clipboard.is_empty():
		return

	var total_cost : int = selection_manager.get_clipboard_cost(tile_manager)
	if goal_tracker != null and not goal_tracker.can_afford(total_cost):
		return

	var placeable_items : Array[SelectionManager.ClipboardItem] = []
	for item : SelectionManager.ClipboardItem in selection_manager.clipboard:
		var target_coords : Vector2i = center_coords + item.offset
		if can_place_tile(target_coords, item.tile, item.direction, item.is_flipped, false):
			placeable_items.append(item)

	if placeable_items.is_empty():
		return

	if goal_tracker != null and not goal_tracker.spend_points(total_cost):
		return

	for item : SelectionManager.ClipboardItem in placeable_items:
		var target_coords : Vector2i = center_coords + item.offset
		if can_place_tile(target_coords, item.tile, item.direction, item.is_flipped, false):
			queue_tile_placement(item.tile, target_coords, item.direction, item.is_flipped, item.filter_text, false)

func can_place_tile(cell_coords : Vector2i, tile : TileManager.Tile, dir : TileManager.Direction = tile_manager.direction, flipped : bool = tile_manager.is_flipped, check_cost : bool = true) -> bool:
	if tile == TileManager.Tile.GOAL:
		return false

	if check_cost and goal_tracker != null:
		if not goal_tracker.can_afford(tile_manager.get_tile_cost(tile)):
			return false
	
	if tile == TileManager.Tile.SOURCE:
		var ore_id : int = ore_layer.get_cell_source_id(cell_coords)
		if tile_manager.get_ore_letter(ore_id).is_empty():
			return false
	
	var tile_rect : Rect2 = tile_manager.get_tile_rect(tile, dir, flipped)
	tile_rect.position += Vector2(cell_coords)
	
	for x : int in range(int(tile_rect.position.x), int(tile_rect.end.x)):
		for y : int in range(int(tile_rect.position.y), int(tile_rect.end.y)):
			var check_cell := Vector2i(x, y)
			if is_cell_in_large_tile(check_cell) or is_cell_in_pending_tile(check_cell):
				return false
	return true

func is_cell_in_pending_tile(cell_coords : Vector2i) -> bool:
	var cell_point := Vector2(cell_coords)
	for pending : PendingPlacement in pending_placements:
		if pending.rect.has_point(cell_point):
			return true
	return false

func delete_tile(cell_coords : Vector2i) -> void:
	var cell_point := Vector2(cell_coords)
	for i : int in range(pending_placements.size() - 1, -1, -1):
		if pending_placements[i].rect.has_point(cell_point):
			var removed_pending : PendingPlacement = pending_placements[i]
			pending_placements.remove_at(i)
			if goal_tracker != null:
				goal_tracker.handle_tile_deleted(removed_pending.cost)

	var origin : Variant = get_large_tile_origin(cell_coords)
	if origin != null:
		var origin_coords : Vector2i = origin as Vector2i
		var removed_tile : TileManager.Tile = tilemap.get_cell_source_id(origin_coords) as TileManager.Tile
		if removed_tile == TileManager.Tile.GOAL:
			return
		var cost : int = item_manager.get_tile_cost_at(origin_coords, removed_tile)
		tilemap.erase_cell(origin_coords)
		tile_removed.emit(removed_tile, origin_coords)
		if goal_tracker != null:
			goal_tracker.handle_tile_deleted(cost)
		if tile_manager.is_conveyor_tile(removed_tile):
			_update_conveyor_and_neighbors(origin_coords)

func is_cell_in_large_tile(cell_coords : Vector2i) -> bool:
	return get_large_tile_origin(cell_coords) != null

func get_large_tile_origin(cell_coords : Vector2i) -> Variant:
	# Iterates over the possible space a large tile could be
	for x : int in range(-MAX_TILE_SIZE.x, MAX_TILE_SIZE.x + 1):
		for y : int in range(-MAX_TILE_SIZE.y, MAX_TILE_SIZE.y + 1):
			var check_coords : Vector2i = cell_coords + Vector2i(x, y)
			var tile : TileManager.Tile = tilemap.get_cell_source_id(check_coords) as TileManager.Tile
			if (tile == TileManager.Tile.AIR or tile == -1):
				continue
			# Gets the direction and flip state
			var alt_tile : int = tilemap.get_cell_alternative_tile(check_coords)
			var dir : TileManager.Direction = tile_manager.get_direction_from_transform(alt_tile)
			var flipped : bool = tile_manager.is_transform_flipped(alt_tile)
			
			var tile_rect : Rect2 = tile_manager.get_tile_rect(tile, dir, flipped)
			tile_rect.position += Vector2(check_coords)
			if tile_rect.has_point(Vector2(cell_coords)):
				return check_coords
				
	return null

func clear_placed_tiles() -> void:
	pending_placements.clear()
	has_last_drag_conveyor = false
	if selection_manager != null:
		selection_manager.cancel()

	for cell_coords : Vector2i in tilemap.get_used_cells():
		var tile : TileManager.Tile = tilemap.get_cell_source_id(cell_coords) as TileManager.Tile
		if tile == TileManager.Tile.GOAL or tile == TileManager.Tile.AIR or tile == -1:
			continue
		tilemap.erase_cell(cell_coords)
		tile_removed.emit(tile, cell_coords)

func reset_save_state() -> void:
	clear_placed_tiles()

func save_data() -> Dictionary:
	flush_pending_placements()
	var serialized_tiles : Array[Dictionary] = []
	for cell_coords : Vector2i in tilemap.get_used_cells():
		var tile : TileManager.Tile = tilemap.get_cell_source_id(cell_coords) as TileManager.Tile
		if tile == TileManager.Tile.AIR or tile == TileManager.Tile.GOAL or tile == -1:
			continue
		var alt_tile : int = tilemap.get_cell_alternative_tile(cell_coords)
		var dir : TileManager.Direction = tile_manager.get_direction_from_transform(alt_tile)
		var flipped : bool = tile_manager.is_transform_flipped(alt_tile)
		var entry : Dictionary = {
			"type": SerializationUtilsScript.tile_to_string(tile),
			"cell": SerializationUtilsScript.vec2i_to_array(cell_coords),
			"dir": SerializationUtilsScript.direction_to_string(dir),
			"flipped": flipped,
		}
		var extra_state : Dictionary = item_manager.get_tile_state_at(cell_coords)
		if not extra_state.is_empty():
			entry["state"] = extra_state
		serialized_tiles.append(entry)

	return {
		"tiles": serialized_tiles,
	}

func load_data(data : Dictionary) -> void:
	clear_placed_tiles()
	var saved_tiles : Variant = data.get("tiles", [])
	if not (saved_tiles is Array):
		return

	var conveyor_cells : Array[Vector2i] = []
	var pending_states : Array[Dictionary] = []

	# Pass 1: Place all cells onto the TileMapLayer and create TrackedTileData
	for raw_entry : Variant in saved_tiles:
		if not (raw_entry is Dictionary):
			continue
		var entry : Dictionary = raw_entry as Dictionary
		var tile : TileManager.Tile = SerializationUtilsScript.string_to_tile(entry.get("type"))
		if tile == TileManager.Tile.AIR or tile == TileManager.Tile.GOAL:
			continue
		var cell_coords : Vector2i = SerializationUtilsScript.array_to_vec2i(entry.get("cell"))
		var dir : TileManager.Direction = SerializationUtilsScript.string_to_direction(entry.get("dir"))
		var flipped : bool = bool(entry.get("flipped", false))

		var alt_tile : int = tile_manager.get_direction_transform(dir, flipped)
		tilemap.set_cell(cell_coords, tile, Vector2i.ZERO, alt_tile)
		tile_placed.emit(tile, cell_coords, tile_manager.get_direction_vector(dir), flipped, "")

		if tile_manager.is_conveyor_tile(tile):
			conveyor_cells.append(cell_coords)

		var state_var : Variant = entry.get("state", {})
		if state_var is Dictionary and not (state_var as Dictionary).is_empty():
			pending_states.append({
				"cell": cell_coords,
				"state": state_var,
			})

	# Pass 2: Update conveyor corner autotiling now that all neighbor conveyors are in place
	for conv_cell : Vector2i in conveyor_cells:
		_update_conveyor_autotile(conv_cell)

	# Pass 3: Apply per-tile state (filter text, splitter toggle, cooldowns)
	for state_item : Dictionary in pending_states:
		var cell : Vector2i = state_item["cell"]
		var state_dict : Dictionary = state_item["state"]
		item_manager.set_tile_state_at(cell, state_dict)
