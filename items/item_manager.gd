extends Node2D
class_name ItemManager

signal goal_item_matched
signal goal_item_submitted(item_text : String)

const SaveManagerScript := preload("res://save_system/save_manager.gd")
const SerializationUtilsScript := preload("res://save_system/serialization_utils.gd")
const TILES_DIR : String = "res://tilemap/tiles"

@export var tilemap : TileMapLayer
@export var ore_layer : TileMapLayer
@export var tile_manager : TileManager
@export var item_scene : PackedScene
@export var max_pool_size : int = 50
@export var move_speed : float = 256.0

var active_items : Array[Item] = []
var unused_items : Array[Item] = []
var occupied_cells : Dictionary[Vector2i, Item] = {}
var tracked_tiles : Dictionary[Vector2i, TrackedTileData] = {}
var current_goal_word : String = ""
var tunnel_range_bonus : int = 0

var _tile_data_classes : Dictionary[TileManager.Tile, GDScript] = {}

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

func _process(delta: float) -> void:
	for tile_data : TrackedTileData in tracked_tiles.values():
		tile_data.update(delta)
		
	for item : Item in active_items:
		_update_item_movement(item, delta)

func _update_item_movement(item : Item, delta : float) -> void:
	if not item.is_moving:
		var current_tile_data : TrackedTileData = tracked_tiles.get(item.cell_pos)
		if current_tile_data == null or not current_tile_data.is_conveyor:
			return
		
		var next_cell : Vector2i = item.cell_pos + current_tile_data.get_output_direction(item)
		var next_tile_data : TrackedTileData = tracked_tiles.get(next_cell)
		
		if next_tile_data == null or not next_tile_data.is_conveyor:
			return
		
		if occupied_cells.has(next_cell):
			return
			
		item.target_cell = next_cell
		item.is_moving = true
		occupied_cells[next_cell] = item
	
	if item.is_moving:
		var target_pos : Vector2 = tilemap.map_to_local(item.target_cell)
		item.position = item.position.move_toward(target_pos, move_speed * delta)
		if item.position.is_equal_approx(target_pos):
			item.position = target_pos
			if occupied_cells.get(item.cell_pos) == item:
				occupied_cells.erase(item.cell_pos)
			item.cell_pos = item.target_cell
			item.is_moving = false

func can_spawn_item_at(cell_pos : Vector2i) -> bool:
	if occupied_cells.has(cell_pos):
		return false
	var tile_data : TrackedTileData = tracked_tiles.get(cell_pos)
	return tile_data != null and tile_data.is_conveyor

func _acquire_item_instance() -> Item:
	if not unused_items.is_empty():
		var pooled_item : Item = unused_items.pop_back()
		pooled_item.visible = true
		return pooled_item
	var inst : Item = item_scene.instantiate() as Item
	add_child(inst)
	return inst

func create_new_item(cell_pos : Vector2i, initial_string : String) -> Item:
	if not can_spawn_item_at(cell_pos):
		return null
	
	var new_item : Item = _acquire_item_instance()
	new_item.text = initial_string
	new_item.cell_pos = cell_pos
	new_item.target_cell = cell_pos
	new_item.is_moving = false
	new_item.position = tilemap.map_to_local(cell_pos)
	
	active_items.append(new_item)
	occupied_cells[cell_pos] = new_item
	return new_item

func remove_item(item : Item) -> void:
	var index : int = active_items.find(item)
	if index != -1:
		active_items.remove_at(index)
	
	if occupied_cells.get(item.cell_pos) == item:
		occupied_cells.erase(item.cell_pos)
	if occupied_cells.get(item.target_cell) == item:
		occupied_cells.erase(item.target_cell)
	
	item.is_moving = false
	
	if unused_items.size() < max_pool_size:
		item.visible = false
		unused_items.append(item)
	else:
		item.queue_free()

func clear_all_items() -> void:
	for i : int in range(active_items.size() - 1, -1, -1):
		remove_item(active_items[i])
	occupied_cells.clear()

func get_tunnel_range_bonus() -> int:
	return tunnel_range_bonus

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

func submit_goal_item(item_text : String) -> void:
	goal_item_submitted.emit(item_text)
	if not current_goal_word.is_empty() and item_text == current_goal_word:
		goal_item_matched.emit()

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
		if occupied_cells.has(cell_pos):
			continue

		if is_moving:
			var next_tile : TrackedTileData = tracked_tiles.get(target_cell)
			if next_tile == null or not next_tile.is_conveyor or occupied_cells.has(target_cell):
				is_moving = false
				target_cell = cell_pos
				progress = 0.0

		var restored_item : Item = _acquire_item_instance()
		restored_item.text = text_str
		restored_item.cell_pos = cell_pos
		restored_item.target_cell = target_cell
		restored_item.is_moving = is_moving

		var start_pos : Vector2 = tilemap.map_to_local(cell_pos)
		if is_moving:
			var end_pos : Vector2 = tilemap.map_to_local(target_cell)
			restored_item.position = start_pos.lerp(end_pos, progress)
			occupied_cells[target_cell] = restored_item
		else:
			restored_item.position = start_pos

		active_items.append(restored_item)
		occupied_cells[cell_pos] = restored_item

func _handle_conveyor_removed(cell_coords : Vector2i) -> void:
	var item : Item = occupied_cells.get(cell_coords)
	if item == null:
		return
	
	# If the item is currently on the removed cell, delete the item
	if item.cell_pos == cell_coords:
		remove_item(item)
	# If the item was moving toward the removed cell, stop its movement
	elif item.target_cell == cell_coords:
		occupied_cells.erase(cell_coords)
		item.target_cell = item.cell_pos
		item.is_moving = false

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
