extends TrackedTileData
class_name SplitterTileData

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
