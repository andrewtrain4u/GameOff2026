extends TrackedTileData
class_name CombinerTileData

const TILE : TileManager.Tile = TileManager.Tile.COMBINER
const INPUT_CELL_1 : Vector2i = Vector2i(-2, 1)
const PORT_CELL_1 : Vector2i = Vector2i(-1, 1)
const INPUT_CELL_2 : Vector2i = Vector2i(2, 1)
const PORT_CELL_2 : Vector2i = Vector2i(1, 1)
const OUTPUT_CELL : Vector2i = Vector2i(0, -1)
const OUTPUT_PORT_CELL : Vector2i = Vector2i(0, 0)
const INPUT_PORTS : Dictionary[Vector2i, Vector2i] = {
	INPUT_CELL_1: PORT_CELL_1,
	INPUT_CELL_2: PORT_CELL_2,
}

var input_1 : Item
var input_2 : Item

const COMBINE_INTERVAL := 1.0
var cooldown : float = COMBINE_INTERVAL

const COST := 30
const TOOLTIP := "Combines two inputs into one output word. Inputs can be one or more letters."

func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST
	tooltip = TOOLTIP

func update(delta : float) -> void:
	if cooldown > 0.0:
		cooldown -= delta
	
	# Only accept items from conveyors pointing directly into the combiner's input ports
	var out_cell : Vector2i = get_global_cell(OUTPUT_CELL)
	input_1 = get_directed_input_item(INPUT_CELL_1, PORT_CELL_1)
	input_2 = get_directed_input_item(INPUT_CELL_2, PORT_CELL_2)
	
	# If it has both inputs and it is cooled down
	if cooldown <= 0.0 and input_1 and input_2 and item_manager.can_spawn_item_at(out_cell):
		cooldown = COMBINE_INTERVAL
		var combined_text : String = input_1.text + input_2.text
		consume_directed_input_item(input_1, PORT_CELL_1)
		consume_directed_input_item(input_2, PORT_CELL_2)
		spawn_directed_output_item(OUTPUT_CELL, OUTPUT_PORT_CELL, combined_text)
		play_trigger_sfx()
