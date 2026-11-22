extends TrackedTileData
class_name TrashTileData

const TILE : TileManager.Tile = TileManager.Tile.TRASH
const INPUT_CELLS : Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

func update(_delta : float) -> void:
	# Gets items from neighboring cells and deletes them
	for offset : Vector2i in INPUT_CELLS:
		var input : Item = item_manager.occupied_cells.get(cell_pos + offset)
		if input != null:
			item_manager.remove_item(input)
