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
var cost : int = 1
var tooltip : String = ""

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

func get_world_center() -> Vector2:
	if tilemap == null:
		return Vector2.ZERO
	if item_manager != null and item_manager.tile_manager != null:
		var tm : TileManager = item_manager.tile_manager
		var dir_enum : TileManager.Direction = tm.get_direction_from_vector(direction)
		var tile_rect : Rect2 = tm.get_tile_rect(tile_type, dir_enum, is_flipped)
		tile_rect.position += Vector2(cell_pos)
		var cell_size : Vector2 = Vector2(tilemap.tile_set.tile_size) if tilemap.tile_set != null else Vector2(64.0, 64.0)
		var center_offset_cells : Vector2 = tile_rect.position + (tile_rect.size - Vector2.ONE) * 0.5
		var local_center : Vector2 = tilemap.map_to_local(Vector2i.ZERO) + center_offset_cells * cell_size
		return tilemap.to_global(local_center)
	return tilemap.to_global(tilemap.map_to_local(cell_pos))

func play_trigger_sfx(at_cell : Variant = null) -> void:
	var world_pos : Vector2
	if at_cell is Vector2i and tilemap != null:
		world_pos = tilemap.to_global(tilemap.map_to_local(at_cell as Vector2i))
	else:
		world_pos = get_world_center()
	SFXManager.play_tile_trigger(tile_type, world_pos)

func play_custom_sfx(sfx : SoundEffect, at_cell : Variant = null) -> void:
	if sfx == null:
		return
	var world_pos : Vector2
	if at_cell is Vector2i and tilemap != null:
		world_pos = tilemap.to_global(tilemap.map_to_local(at_cell as Vector2i))
	else:
		world_pos = get_world_center()
	SFXManager.play_sfx(sfx, world_pos)

func get_directed_input_item(local_conveyor_cell : Vector2i, local_port_cell : Vector2i) -> Item:
	var from_cell : Vector2i = get_global_cell(local_conveyor_cell)
	var port_cell : Vector2i = get_global_cell(local_port_cell)
	return item_manager.get_directed_settled_item(from_cell, port_cell)

func consume_directed_input_item(item : Item, local_port_cell : Vector2i) -> void:
	var port_cell : Vector2i = get_global_cell(local_port_cell)
	item_manager.consume_settled_item(item, port_cell)

func spawn_directed_output_item(local_output_cell : Vector2i, local_port_cell : Vector2i, initial_string : String) -> Item:
	var out_cell : Vector2i = get_global_cell(local_output_cell)
	var port_cell : Vector2i = get_global_cell(local_port_cell)
	return item_manager.create_new_item(out_cell, initial_string, port_cell)

func get_output_direction(_item : Item) -> Vector2i:
	return direction

func get_output_directions(item : Item) -> Array[Vector2i]:
	var dir : Vector2i = get_output_direction(item)
	if dir == Vector2i.ZERO:
		return []
	return [dir]

func on_item_routed(_item : Item, _chosen_dir : Vector2i) -> void:
	pass

func update(_delta : float) -> void:
	pass

func destroy() -> void:
	pass

func serialize() -> Dictionary:
	return {}

func deserialize(_state : Dictionary) -> void:
	pass
