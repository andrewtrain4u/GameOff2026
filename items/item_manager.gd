extends Node2D
class_name ItemManager

signal goal_item_matched
signal goal_item_submitted(item_text : String)

@export var tilemap : TileMapLayer
@export var ore_layer : TileMapLayer
@export var tile_manager : TileManager
@export var progression_manager : ProgressionManager
@export var item_scene : PackedScene
@export var max_pool_size : int = 50
@export var move_speed : float = 256.0

var active_items : Array[Item] = []
var unused_items : Array[Item] = []
var occupied_cells : Dictionary[Vector2i, Item] = {}
var tracked_tiles : Dictionary[Vector2i, TrackedTileData] = {}
var current_goal_word : String = ""

func _ready() -> void:
	assert(tilemap, "TileMap node not found! Check the export")
	assert(ore_layer, "OreLayer node not found! Check the export")
	assert(tile_manager, "Tile Manager not found! Check the export")
	assert(item_scene, "Item scene not found! Check the export")
	
	for cell_coords : Vector2i in tilemap.get_used_cells():
		var tile : TileManager.Tile = tilemap.get_cell_source_id(cell_coords) as TileManager.Tile
		if tile != TileManager.Tile.AIR and tile != -1:
			var alt_tile : int = tilemap.get_cell_alternative_tile(cell_coords)
			var dir : TileManager.Direction = tile_manager.get_direction_from_transform(alt_tile)
			var flipped : bool = tile_manager.is_transform_flipped(alt_tile)
			_on_tile_editor_tile_placed(tile, cell_coords, tile_manager.get_direction_vector(dir), flipped)

func _process(delta: float) -> void:
	for tile_data : TrackedTileData in tracked_tiles.values():
		tile_data.update(delta)
		
	for item : Item in active_items:
		_update_item_movement(item, delta)

func get_speed_multiplier() -> float:
	if progression_manager != null:
		return progression_manager.get_speed_multiplier()
	return 1.0

func get_tunnel_range_bonus() -> int:
	if progression_manager != null:
		return progression_manager.get_tunnel_range_bonus()
	return 0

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
		var effective_speed : float = move_speed * get_speed_multiplier()
		item.position = item.position.move_toward(target_pos, effective_speed * delta)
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

func create_new_item(cell_pos : Vector2i, initial_string : String) -> Item:
	if not can_spawn_item_at(cell_pos):
		return null
	
	var new_item : Item
	if not unused_items.is_empty():
		new_item = unused_items.pop_back()
		new_item.visible = true
	else:
		new_item = item_scene.instantiate() as Item
		add_child(new_item)
	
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

func get_filter_text_at(cell_coords : Vector2i) -> String:
	var tile_data : TrackedTileData = tracked_tiles.get(cell_coords)
	if tile_data is TrackedTileData.FilterTileData:
		return (tile_data as TrackedTileData.FilterTileData).filter_text
	return ""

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

func _create_tile_data(tile : TileManager.Tile, cell_coords : Vector2i, direction : Vector2i, is_flipped : bool = false) -> TrackedTileData:
	var constant_map : Dictionary = (TrackedTileData as GDScript).get_script_constant_map()
	for value : Variant in constant_map.values():
		if value is GDScript and value.get_script_constant_map().get("TILE") == tile:
			return value.new(cell_coords, tile, self, tilemap, direction, is_flipped)
	return null

func _on_tile_editor_tile_placed(tile : TileManager.Tile, cell_coords : Vector2i, direction : Vector2i, is_flipped : bool = false, filter_text : String = "") -> void:
	if tracked_tiles.has(cell_coords):
		tracked_tiles[cell_coords].destroy()
		tracked_tiles.erase(cell_coords)
	var tile_data : TrackedTileData = _create_tile_data(tile, cell_coords, direction, is_flipped)
	if tile_data != null:
		if tile_data is TrackedTileData.FilterTileData and not filter_text.is_empty():
			(tile_data as TrackedTileData.FilterTileData).set_filter_text(filter_text)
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
