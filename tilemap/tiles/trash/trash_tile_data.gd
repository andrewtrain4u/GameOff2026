extends TrackedTileData
class_name TrashTileData

const TILE : TileManager.Tile = TileManager.Tile.TRASH
const INPUT_CELLS : Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
const COST := 1

func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST

func update(_delta : float) -> void:
	# Gets arrived items from neighboring cells and deletes them
	for offset : Vector2i in INPUT_CELLS:
		var input : Item = item_manager.get_settled_item_at(cell_pos + offset)
		if input != null:
			item_manager.remove_item(input)
