extends Node2D
class_name TilemapEditor

signal tile_placed(tile : TileManager.Tile, cell_coords : Vector2i, direction : Vector2i, is_flipped : bool, filter_text : String)
signal tile_removed(tile : TileManager.Tile, cell_coords : Vector2i)
signal player_tile_placed(tile : TileManager.Tile, cell_coords : Vector2i)
signal player_tile_removed(tile : TileManager.Tile, cell_coords : Vector2i)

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
				SFXManager.play_rotate()
			if Input.is_action_just_pressed("Flip"):
				selection_manager.flip_clipboard()
				SFXManager.play_flip()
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
				if tile_manager.active_tile != TileManager.Tile.AIR:
					SFXManager.play_rotate()
			
			if Input.is_action_just_pressed("Flip"):
				tile_manager.flip_active_tile()
				if tile_manager.active_tile != TileManager.Tile.AIR:
					SFXManager.play_flip()

func _get_tile_world_center(tile : TileManager.Tile, cell_coords : Vector2i, dir : TileManager.Direction, flipped : bool) -> Vector2:
	var tile_rect : Rect2 = tile_manager.get_tile_rect(tile, dir, flipped)
	tile_rect.position += Vector2(cell_coords)
	var cell_size : Vector2 = Vector2(tilemap.tile_set.tile_size) if tilemap.tile_set != null else Vector2(64.0, 64.0)
	var center_offset_cells : Vector2 = tile_rect.position + (tile_rect.size - Vector2.ONE) * 0.5
	var local_center : Vector2 = tilemap.map_to_local(Vector2i.ZERO) + center_offset_cells * cell_size
	return tilemap.to_global(local_center)

func _handle_conveyor_drag_placement(active_tile : TileManager.Tile, target_cell : Vector2i) -> void:
	if goal_tracker != null and not goal_tracker.is_tile_unlocked(active_tile):
		return

	if not has_last_drag_conveyor:
		var initial_dir : TileManager.Direction = get_effective_conveyor_direction(target_cell, tile_manager.direction)
		if can_place_tile(target_cell, active_tile, initial_dir, tile_manager.is_flipped):
			if queue_tile_placement(active_tile, target_cell, initial_dir, tile_manager.is_flipped, ""):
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

		var next_dir : TileManager.Direction = get_effective_conveyor_direction(next_cell, step_dir)
		if can_place_tile(next_cell, active_tile, next_dir, tile_manager.is_flipped):
			if queue_tile_placement(active_tile, next_cell, next_dir, tile_manager.is_flipped, ""):
				last_drag_conveyor_cell = next_cell
			else:
				break
		elif _is_conveyor_at_or_pending(next_cell):
			var existing_dir_var : Variant = _get_conveyor_direction_at_or_pending(next_cell)
			if existing_dir_var != null:
				var existing_dir : TileManager.Direction = existing_dir_var as TileManager.Direction
				var existing_out : Vector2i = next_cell + tile_manager.get_direction_vector(existing_dir)
				if not _does_cell_accept_belt_from(next_cell, existing_out):
					var redirected_dir : TileManager.Direction = get_effective_conveyor_direction(next_cell, step_dir)
					if redirected_dir != existing_dir:
						_redirect_conveyor_at(next_cell, redirected_dir)
			last_drag_conveyor_cell = next_cell
		else:
			break

func get_effective_conveyor_direction(cell_coords : Vector2i, preferred_dir : TileManager.Direction) -> TileManager.Direction:
	var pref_vec : Vector2i = tile_manager.get_direction_vector(preferred_dir)
	if _does_cell_accept_belt_from(cell_coords, cell_coords + pref_vec):
		return preferred_dir

	var cw_dir : TileManager.Direction = tile_manager.rotate_direction(preferred_dir, false)
	var ccw_dir : TileManager.Direction = tile_manager.rotate_direction(preferred_dir, true)
	var opp_dir : TileManager.Direction = tile_manager.rotate_direction(cw_dir, false)
	for cand_dir : TileManager.Direction in [cw_dir, ccw_dir, opp_dir]:
		var cand_vec : Vector2i = tile_manager.get_direction_vector(cand_dir)
		if _is_input_port_from(cell_coords, cell_coords + cand_vec):
			return cand_dir

	return preferred_dir

func _does_cell_accept_belt_from(from_cell : Vector2i, to_cell : Vector2i) -> bool:
	if _is_input_port_from(from_cell, to_cell):
		return true

	for pending : PendingPlacement in pending_placements:
		if pending.cell_coords == to_cell and tile_manager.is_belt_tile(pending.tile):
			return not _does_belt_tile_output_into(pending.tile, to_cell, pending.direction, pending.is_flipped, from_cell)

	var existing_tile : TileManager.Tile = tilemap.get_cell_source_id(to_cell) as TileManager.Tile
	if tile_manager.is_belt_tile(existing_tile):
		var alt_tile : int = tilemap.get_cell_alternative_tile(to_cell)
		var existing_dir : TileManager.Direction = tile_manager.get_direction_from_transform(alt_tile)
		var existing_flipped : bool = tile_manager.is_transform_flipped(alt_tile)
		return not _does_belt_tile_output_into(existing_tile, to_cell, existing_dir, existing_flipped, from_cell)

	return false

func _does_belt_tile_output_into(tile : TileManager.Tile, belt_cell : Vector2i, dir : TileManager.Direction, flipped : bool, target_cell : Vector2i) -> bool:
	if tile == TileManager.Tile.TUNNEL_START:
		return false
	var out_vec : Vector2i = tile_manager.get_direction_vector(dir)
	if belt_cell + out_vec == target_cell:
		return true
	if tile == TileManager.Tile.FILTER or tile == TileManager.Tile.SPLITTER:
		var side_cell : Vector2i = tile_manager.transform_relative_cell(belt_cell, Vector2i.RIGHT, out_vec, flipped)
		if side_cell == target_cell:
			return true
	return false

func _is_input_port_from(from_cell : Vector2i, target_cell : Vector2i) -> bool:
	var target_point := Vector2(target_cell)
	for pending : PendingPlacement in pending_placements:
		if pending.rect.has_point(target_point):
			var pending_ports : Dictionary[Vector2i, Vector2i] = tile_manager.get_global_tile_input_ports(
				pending.tile, pending.cell_coords, pending.direction, pending.is_flipped
			)
			return pending_ports.has(from_cell) and pending_ports[from_cell] == target_cell

	var origin : Variant = get_large_tile_origin(target_cell)
	if origin != null:
		var origin_coords : Vector2i = origin as Vector2i
		var tile : TileManager.Tile = tilemap.get_cell_source_id(origin_coords) as TileManager.Tile
		if tile != TileManager.Tile.AIR and tile != -1:
			var alt_tile : int = tilemap.get_cell_alternative_tile(origin_coords)
			var dir : TileManager.Direction = tile_manager.get_direction_from_transform(alt_tile)
			var flipped : bool = tile_manager.is_transform_flipped(alt_tile)
			var ports : Dictionary[Vector2i, Vector2i] = tile_manager.get_global_tile_input_ports(tile, origin_coords, dir, flipped)
			return ports.has(from_cell) and ports[from_cell] == target_cell

	return false

func _redirect_adjacent_conveyors_into_tile(tile : TileManager.Tile, origin_coords : Vector2i, dir : TileManager.Direction, flipped : bool) -> void:
	var ports : Dictionary[Vector2i, Vector2i] = tile_manager.get_global_tile_input_ports(tile, origin_coords, dir, flipped)
	if ports.is_empty():
		return

	for conv_cell : Vector2i in ports.keys():
		var cur_dir_var : Variant = _get_conveyor_direction_at_or_pending(conv_cell)
		if cur_dir_var == null:
			continue
		var cur_dir : TileManager.Direction = cur_dir_var as TileManager.Direction
		var cur_out_vec : Vector2i = tile_manager.get_direction_vector(cur_dir)
		var port_cell : Vector2i = ports[conv_cell]
		if conv_cell + cur_out_vec == port_cell:
			continue
		if not _does_cell_accept_belt_from(conv_cell, conv_cell + cur_out_vec):
			var target_dir : TileManager.Direction = tile_manager.get_direction_from_vector(port_cell - conv_cell)
			_redirect_conveyor_at(conv_cell, target_dir)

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
	return _get_conveyor_direction_at_or_pending(cell_coords) != null

func _get_conveyor_direction_at_or_pending(cell_coords : Vector2i) -> Variant:
	for pending : PendingPlacement in pending_placements:
		if pending.cell_coords == cell_coords and tile_manager.is_conveyor_tile(pending.tile):
			return pending.direction
	var existing_tile : TileManager.Tile = tilemap.get_cell_source_id(cell_coords) as TileManager.Tile
	if tile_manager.is_conveyor_tile(existing_tile):
		var alt_tile : int = tilemap.get_cell_alternative_tile(cell_coords)
		return tile_manager.get_direction_from_transform(alt_tile)
	return null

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

	SFXManager.play_tile_place(tile, _get_tile_world_center(tile, cell_coords, dir, flipped))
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
	player_tile_placed.emit(tile, cell_coords)
	if tile_manager.is_conveyor_tile(tile):
		_update_conveyor_and_neighbors(cell_coords)
	else:
		_redirect_adjacent_conveyors_into_tile(tile, cell_coords, dir, flipped)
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
		if goal_tracker != null and not goal_tracker.is_tile_unlocked(tile):
			continue
		var alt_tile : int = tilemap.get_cell_alternative_tile(origin_coords)
		var dir : TileManager.Direction = tile_manager.get_direction_from_transform(alt_tile)
		var flipped : bool = tile_manager.is_transform_flipped(alt_tile)
		var filter_text : String = item_manager.get_filter_text_at(origin_coords)
		var item := SelectionManager.ClipboardItem.new(origin_coords - center, tile, dir, flipped, filter_text)
		selection_manager.clipboard.append(item)

	if not selection_manager.clipboard.is_empty():
		SFXManager.play_copy()

	if cut:
		for origin_coords : Vector2i in origins.keys():
			delete_tile(origin_coords)
		selection_manager.cancel()

	selection_manager.clipboard_updated.emit()

func paste_clipboard(center_coords : Vector2i) -> void:
	if selection_manager.clipboard.is_empty():
		return

	var placeable_items : Array[SelectionManager.ClipboardItem] = []
	var total_cost : int = 0
	for item : SelectionManager.ClipboardItem in selection_manager.clipboard:
		if goal_tracker != null and not goal_tracker.is_tile_unlocked(item.tile):
			continue
		total_cost += tile_manager.get_tile_cost(item.tile)
		var target_coords : Vector2i = center_coords + item.offset
		if can_place_tile(target_coords, item.tile, item.direction, item.is_flipped, false):
			placeable_items.append(item)

	if placeable_items.is_empty():
		return

	if goal_tracker != null and not goal_tracker.can_afford(total_cost):
		return

	if goal_tracker != null and not goal_tracker.spend_points(total_cost):
		return

	SFXManager.play_paste()
	for item : SelectionManager.ClipboardItem in placeable_items:
		var target_coords : Vector2i = center_coords + item.offset
		if can_place_tile(target_coords, item.tile, item.direction, item.is_flipped, false):
			queue_tile_placement(item.tile, target_coords, item.direction, item.is_flipped, item.filter_text, false)

func can_place_tile(cell_coords : Vector2i, tile : TileManager.Tile, dir : TileManager.Direction = tile_manager.direction, flipped : bool = tile_manager.is_flipped, check_cost : bool = true) -> bool:
	if tile == TileManager.Tile.GOAL:
		return false

	if goal_tracker != null and not goal_tracker.is_tile_unlocked(tile):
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
			var pending_center : Vector2 = _get_tile_world_center(
				removed_pending.tile, removed_pending.cell_coords, removed_pending.direction, removed_pending.is_flipped
			)
			SFXManager.play_tile_delete(removed_pending.tile, pending_center)
			if goal_tracker != null:
				goal_tracker.handle_tile_deleted(removed_pending.cost)

	var origin : Variant = get_large_tile_origin(cell_coords)
	if origin != null:
		var origin_coords : Vector2i = origin as Vector2i
		var removed_tile : TileManager.Tile = tilemap.get_cell_source_id(origin_coords) as TileManager.Tile
		if removed_tile == TileManager.Tile.GOAL:
			return
		var alt_tile : int = tilemap.get_cell_alternative_tile(origin_coords)
		var removed_dir : TileManager.Direction = tile_manager.get_direction_from_transform(alt_tile)
		var removed_flipped : bool = tile_manager.is_transform_flipped(alt_tile)
		var removed_center : Vector2 = _get_tile_world_center(removed_tile, origin_coords, removed_dir, removed_flipped)
		var cost : int = item_manager.get_tile_cost_at(origin_coords, removed_tile)
		tilemap.erase_cell(origin_coords)
		SFXManager.play_tile_delete(removed_tile, removed_center)
		tile_removed.emit(removed_tile, origin_coords)
		player_tile_removed.emit(removed_tile, origin_coords)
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
