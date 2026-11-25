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
