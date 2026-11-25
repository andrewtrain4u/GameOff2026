extends TrackedTileData
class_name GoalTileData

const TILE : TileManager.Tile = TileManager.Tile.GOAL
const INPUT_CELLS : Array[Vector2i] = [
	# Top edge (7 cells)
	Vector2i(-3, -3), Vector2i(-2, -3), Vector2i(-1, -3), Vector2i(0, -3), Vector2i(1, -3), Vector2i(2, -3), Vector2i(3, -3),
	# Bottom edge (7 cells)
	Vector2i(-3, 3), Vector2i(-2, 3), Vector2i(-1, 3), Vector2i(0, 3), Vector2i(1, 3), Vector2i(2, 3), Vector2i(3, 3),
	# Left edge (5 cells)
	Vector2i(-4, 2), Vector2i(-4, 1), Vector2i(-4, 0), Vector2i(-4, 1), Vector2i(-4, 2),
	# Right edge (5 cells)
	Vector2i(4, 2), Vector2i(4, 1), Vector2i(4, 0), Vector2i(4, 1), Vector2i(4, 2),
]

const COST := 1
func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST

func update(_delta : float) -> void:
	for offset : Vector2i in INPUT_CELLS:
		var check_cell : Vector2i = get_global_cell(offset)
		var input : Item = item_manager.get_settled_item_at(check_cell)
		if input != null:
			var item_text : String = input.text
			item_manager.remove_item(input)
			item_manager.submit_goal_item(item_text)
