extends RefCounted
class_name TrackedTileData

var cell_pos : Vector2i
var tile_type : TileManager.Tile
var tilemap : TileMapLayer
var item_manager : ItemManager
var atlas_coords : Vector2i
var direction : Vector2i = Vector2i.UP
var is_flipped : bool = false
var is_conveyor : bool = false

func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	cell_pos = pos
	tile_type = type
	item_manager = manager
	direction = dir
	is_flipped = flipped
	tilemap = new_tilemap

func get_global_cell(relative_cell : Vector2i) -> Vector2i:
	var local_cell : Vector2i = relative_cell
	if is_flipped:
		local_cell.x = -local_cell.x
	
	var rotated_offset : Vector2i
	match direction:
		Vector2i.RIGHT:
			rotated_offset = Vector2i(-local_cell.y, local_cell.x)
		Vector2i.DOWN:
			rotated_offset = Vector2i(-local_cell.x, -local_cell.y)
		Vector2i.LEFT:
			rotated_offset = Vector2i(local_cell.y, -local_cell.x)
		_:
			rotated_offset = local_cell
	return cell_pos + rotated_offset

func get_output_direction(_item : Item) -> Vector2i:
	return direction

func update(_delta : float) -> void:
	pass

func destroy() -> void:
	pass

class ConveyorTileData extends TrackedTileData:
	const TILE : TileManager.Tile = TileManager.Tile.CONVEYOR

	func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
		super(pos, type, manager, new_tilemap, dir, flipped)
		is_conveyor = true

class FilterTileData extends TrackedTileData:
	const TILE : TileManager.Tile = TileManager.Tile.FILTER
	var filter_text : String = ""
	var line_edit : LineEdit
	var line_edit_cell := Vector2i(-1, 0)

	func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
		super(pos, type, manager, new_tilemap, dir, flipped)
		is_conveyor = true
		_setup_gui()

	func _setup_gui() -> void:
		line_edit = LineEdit.new()
		line_edit.placeholder_text = "Filter"
		line_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		line_edit.size = Vector2(64.0, 64.0)
		line_edit.position = tilemap.map_to_local(get_global_cell(line_edit_cell)) - line_edit.size / 2.0
		line_edit.visible = false
		line_edit.z_index = 10
		line_edit.text_changed.connect(_on_text_changed)
		line_edit.text_submitted.connect(_on_text_submitted)
		item_manager.add_child(line_edit)

	func set_filter_text(new_text : String) -> void:
		filter_text = new_text
		if is_instance_valid(line_edit):
			line_edit.text = new_text

	func _on_text_changed(new_text : String) -> void:
		filter_text = new_text

	func _on_text_submitted(_new_text : String) -> void:
		if is_instance_valid(line_edit):
			line_edit.release_focus()

	func get_output_direction(item : Item) -> Vector2i:
		if item and item.text == filter_text:
			return direction
		return get_global_cell(Vector2i.RIGHT) - cell_pos

	func update(_delta : float) -> void:
		if not is_instance_valid(line_edit):
			return
		var mouse_cell : Vector2i = tilemap.local_to_map(tilemap.get_local_mouse_position())
		var is_hovered : bool = (mouse_cell == get_global_cell(line_edit_cell)) or (line_edit.get_viewport().gui_get_hovered_control() == line_edit)
		line_edit.visible = is_hovered or line_edit.has_focus()

	func destroy() -> void:
		if is_instance_valid(line_edit):
			line_edit.queue_free()

class SplitterTileData extends TrackedTileData:
	const TILE : TileManager.Tile = TileManager.Tile.SPLITTER
	var go_right : bool = false

	func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
		super(pos, type, manager, new_tilemap, dir, flipped)
		is_conveyor = true

	func get_output_direction(_item : Item) -> Vector2i:
		var forward_dir : Vector2i = direction
		var right_dir : Vector2i = get_global_cell(Vector2i.RIGHT) - cell_pos
		
		var preferred_dir : Vector2i = right_dir if go_right else forward_dir
		var fallback_dir : Vector2i = forward_dir if go_right else right_dir
		
		if item_manager.can_spawn_item_at(cell_pos + preferred_dir):
			go_right = not go_right
			return preferred_dir
		elif item_manager.can_spawn_item_at(cell_pos + fallback_dir):
			return fallback_dir
		
		return preferred_dir

class TunnelEndTileData extends TrackedTileData:
	const TILE : TileManager.Tile = TileManager.Tile.TUNNEL_END

	func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
		super(pos, type, manager, new_tilemap, dir, flipped)
		is_conveyor = true

class SourceTileData extends TrackedTileData:
	const TILE : TileManager.Tile = TileManager.Tile.SOURCE
	const SPAWN_INTERVAL : float = 1.5
	var cooldown : float = SPAWN_INTERVAL
	var spawn_string : String = "a"

	func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
		super(pos, type, manager, new_tilemap, dir, flipped)
		spawn_string = item_manager.get_ore_letter_at(cell_pos)

	func update(delta : float) -> void:
		if spawn_string.is_empty():
			return
		cooldown -= delta * item_manager.get_speed_multiplier()
		if cooldown <= 0.0:
			var spawn_cell : Vector2i = cell_pos + direction
			if item_manager.can_spawn_item_at(spawn_cell):
				item_manager.create_new_item(spawn_cell, spawn_string)
				cooldown = SPAWN_INTERVAL
			else:
				cooldown = 0.0

class CombinerTileData extends TrackedTileData:
	const TILE : TileManager.Tile = TileManager.Tile.COMBINER
	var input_cell_1 : Vector2i = Vector2i(-2, 1)
	var input_cell_2 : Vector2i = Vector2i(2, 1)
	var output_cell : Vector2i = Vector2i(0, -1)
	var input_1 : Item
	var input_2 : Item

	const COMBINE_INTERVAL := 1.5
	var cooldown : float = COMBINE_INTERVAL

	func update(delta : float) -> void:
		if cooldown > 0.0:
			cooldown -= delta * item_manager.get_speed_multiplier()
		
		# Gets the inputs for the adder
		var check_cell_1 : Vector2i = get_global_cell(input_cell_1)
		var check_cell_2 : Vector2i = get_global_cell(input_cell_2)
		var out_cell : Vector2i = get_global_cell(output_cell)
		
		input_1 = item_manager.occupied_cells.get(check_cell_1)
		input_2 = item_manager.occupied_cells.get(check_cell_2)
		
		# If it has both inputs and it is cooled down
		if cooldown <= 0.0 and input_1 and input_2 and item_manager.can_spawn_item_at(out_cell):
			cooldown = COMBINE_INTERVAL
			item_manager.remove_item(input_1)
			item_manager.remove_item(input_2)
			item_manager.create_new_item(out_cell, input_1.text + input_2.text)

class NextLetterTileData extends TrackedTileData:
	const TILE : TileManager.Tile = TileManager.Tile.NEXT_LETTER
	var input_cell : Vector2i = Vector2i(1, 2)
	var output_cell : Vector2i = Vector2i(1, -1)
	var input_item : Item

	const PROCESS_INTERVAL : float = 1.0
	var cooldown : float = PROCESS_INTERVAL

	func update(delta : float) -> void:
		if cooldown > 0.0:
			cooldown -= delta * item_manager.get_speed_multiplier()

		var check_cell : Vector2i = get_global_cell(input_cell)
		var out_cell : Vector2i = get_global_cell(output_cell)

		input_item = item_manager.occupied_cells.get(check_cell)

		if cooldown <= 0.0 and input_item and item_manager.can_spawn_item_at(out_cell):
			if _is_first_char_letter(input_item.text):
				cooldown = PROCESS_INTERVAL
				var new_text : String = _increment_first_letter(input_item.text)
				item_manager.remove_item(input_item)
				item_manager.create_new_item(out_cell, new_text)

	func _is_first_char_letter(text : String) -> bool:
		if text.is_empty():
			return false
		var code : int = text.unicode_at(0)
		return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)

	func _increment_first_letter(text : String) -> String:
		var code : int = text.unicode_at(0)
		if code >= 65 and code <= 90:
			code = ((code - 65 + 1) % 26) + 65
		elif code >= 97 and code <= 122:
			code = ((code - 97 + 1) % 26) + 97
		return char(code) + text.substr(1)

class ShiftTileData extends TrackedTileData:
	const TILE : TileManager.Tile = TileManager.Tile.SHIFT
	var input_cell : Vector2i = Vector2i(1, 2)
	var output_cell : Vector2i = Vector2i(1, -1)
	var input_item : Item

	const PROCESS_INTERVAL : float = 1.0
	var cooldown : float = PROCESS_INTERVAL

	func update(delta : float) -> void:
		if cooldown > 0.0:
			cooldown -= delta * item_manager.get_speed_multiplier()

		var check_cell : Vector2i = get_global_cell(input_cell)
		var out_cell : Vector2i = get_global_cell(output_cell)

		input_item = item_manager.occupied_cells.get(check_cell)

		if cooldown <= 0.0 and input_item and item_manager.can_spawn_item_at(out_cell):
			if _is_first_char_letter(input_item.text):
				cooldown = PROCESS_INTERVAL
				var new_text : String = _capitalize_first_letter(input_item.text)
				item_manager.remove_item(input_item)
				item_manager.create_new_item(out_cell, new_text)

	func _is_first_char_letter(text : String) -> bool:
		if text.is_empty():
			return false
		var code : int = text.unicode_at(0)
		return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)

	func _capitalize_first_letter(text : String) -> String:
		return text.substr(0, 1).to_upper() + text.substr(1)

class TrashTileData extends TrackedTileData:
	const TILE : TileManager.Tile = TileManager.Tile.TRASH
	const input_cells : Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	func update(_delta : float) -> void:
		# Gets items from neighboring cells and deletes them
		for offset : Vector2i in input_cells:
			var input : Item = item_manager.occupied_cells.get(cell_pos + offset)
			if input != null:
				item_manager.remove_item(input)

class GoalTileData extends TrackedTileData:
	const TILE : TileManager.Tile = TileManager.Tile.GOAL
	const INPUT_CELLS : Array[Vector2i] = [
		# Top edge (5 cells)
		Vector2i(-2, -2), Vector2i(-1, -2), Vector2i(0, -2), Vector2i(1, -2), Vector2i(2, -2),
		# Bottom edge (5 cells)
		Vector2i(-2, 2), Vector2i(-1, 2), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2),
		# Left edge (3 cells)
		Vector2i(-3, -1), Vector2i(-3, 0), Vector2i(-3, 1),
		# Right edge (3 cells)
		Vector2i(3, -1), Vector2i(3, 0), Vector2i(3, 1),
	]

	func update(_delta : float) -> void:
		for offset : Vector2i in INPUT_CELLS:
			var check_cell : Vector2i = get_global_cell(offset)
			var input : Item = item_manager.occupied_cells.get(check_cell)
			if input != null and not input.is_moving and input.cell_pos == check_cell:
				var item_text : String = input.text
				item_manager.remove_item(input)
				item_manager.submit_goal_item(item_text)

class TunnelStartTileData extends TrackedTileData:
	const TILE : TileManager.Tile = TileManager.Tile.TUNNEL_START
	const MAX_DISTANCE : int = 5

	func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
		super(pos, type, manager, new_tilemap, dir, flipped)
		is_conveyor = true

	func update(_delta : float) -> void:
		var item : Item = item_manager.occupied_cells.get(cell_pos)
		if not item or item.is_moving:
			return

		var max_distance : int = MAX_DISTANCE + item_manager.get_tunnel_range_bonus()
		# Looks up to max_distance cells away for a matching tunnel end
		for i : int in range(1, max_distance + 1):
			var check_cell : Vector2i = cell_pos + direction * i
			var target_tile : TrackedTileData = item_manager.tracked_tiles.get(check_cell)
			if target_tile and target_tile.tile_type == TileManager.Tile.TUNNEL_END and target_tile.direction == direction:
				if not item_manager.occupied_cells.has(check_cell):
					item_manager.occupied_cells.erase(cell_pos)
					item_manager.occupied_cells[check_cell] = item
					item.cell_pos = check_cell
					item.target_cell = check_cell
					item.position = tilemap.map_to_local(check_cell)
				return
