extends TrackedTileData
class_name GoalTileData

const TILE : TileManager.Tile = TileManager.Tile.GOAL
const INPUT_PORTS : Dictionary[Vector2i, Vector2i] = {
	# Top edge (7 cells, pointing DOWN into y = -2)
	Vector2i(-3, -3): Vector2i(-3, -2),
	Vector2i(-2, -3): Vector2i(-2, -2),
	Vector2i(-1, -3): Vector2i(-1, -2),
	Vector2i(0, -3): Vector2i(0, -2),
	Vector2i(1, -3): Vector2i(1, -2),
	Vector2i(2, -3): Vector2i(2, -2),
	Vector2i(3, -3): Vector2i(3, -2),
	# Bottom edge (7 cells, pointing UP into y = 2)
	Vector2i(-3, 3): Vector2i(-3, 2),
	Vector2i(-2, 3): Vector2i(-2, 2),
	Vector2i(-1, 3): Vector2i(-1, 2),
	Vector2i(0, 3): Vector2i(0, 2),
	Vector2i(1, 3): Vector2i(1, 2),
	Vector2i(2, 3): Vector2i(2, 2),
	Vector2i(3, 3): Vector2i(3, 2),
	# Left edge (5 cells, pointing RIGHT into x = -3)
	Vector2i(-4, 2): Vector2i(-3, 2),
	Vector2i(-4, 1): Vector2i(-3, 1),
	Vector2i(-4, 0): Vector2i(-3, 0),
	Vector2i(-4, -1): Vector2i(-3, -1),
	Vector2i(-4, -2): Vector2i(-3, -2),
	# Right edge (5 cells, pointing LEFT into x = 3)
	Vector2i(4, 2): Vector2i(3, 2),
	Vector2i(4, 1): Vector2i(3, 1),
	Vector2i(4, 0): Vector2i(3, 0),
	Vector2i(4, -1): Vector2i(3, -1),
	Vector2i(4, -2): Vector2i(3, -2),
}

const COST := 1
func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST

func update(_delta : float) -> void:
	for from_offset : Vector2i in INPUT_PORTS.keys():
		var port_offset : Vector2i = INPUT_PORTS[from_offset]
		var input : Item = get_directed_input_item(from_offset, port_offset)
		if input != null:
			var item_text : String = input.text
			var global_port_cell : Vector2i = get_global_cell(port_offset)
			consume_directed_input_item(input, port_offset)
			play_trigger_sfx(global_port_cell)
			item_manager.submit_goal_item(item_text, global_port_cell)
