extends TrackedTileData
class_name DividerTileData

const TILE : TileManager.Tile = TileManager.Tile.DIVIDER
const INPUT_CELL : Vector2i = Vector2i(0, 1)
const PORT_CELL : Vector2i = Vector2i(0, 0)
const OUTPUT_CELL_1 : Vector2i = Vector2i(-1, -2)
const OUTPUT_PORT_CELL_1 : Vector2i = Vector2i(-1, -1)
const OUTPUT_CELL_2 : Vector2i = Vector2i(1, -2)
const OUTPUT_PORT_CELL_2 : Vector2i = Vector2i(1, -1)

var input : Item

const DIVIDE_INTERVAL := 1.0
var cooldown : float = DIVIDE_INTERVAL

const COST := 50
const TOOLTIP := "Splits one input word into two outputs. The first output has the larger half if it has an odd length."
func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST
	tooltip = TOOLTIP

func update(delta : float) -> void:
	if cooldown > 0.0:
		cooldown -= delta
	
	# Only accept items from conveyors pointing directly into the divider's input port
	var out_cell_1 : Vector2i = get_global_cell(OUTPUT_CELL_1)
	var out_cell_2 : Vector2i = get_global_cell(OUTPUT_CELL_2)
	input = get_directed_input_item(INPUT_CELL, PORT_CELL)
	
	# If it has an input and both outputs are clear and cooled down
	if cooldown <= 0.0 and input and item_manager.can_spawn_item_at(out_cell_1) and item_manager.can_spawn_item_at(out_cell_2):
		cooldown = DIVIDE_INTERVAL
		var input_length : float = input.text.length()
		var output_1_text : String = input.text.left(ceil(input_length * 0.5))
		var output_2_text : String = input.text.right(input_length - ceil(input_length * 0.5))
		consume_directed_input_item(input, PORT_CELL)
		if output_1_text.length() > 0:
			spawn_directed_output_item(OUTPUT_CELL_1, OUTPUT_PORT_CELL_1, output_1_text)
		if output_2_text.length() > 0:
			spawn_directed_output_item(OUTPUT_CELL_2, OUTPUT_PORT_CELL_2, output_2_text)
		play_trigger_sfx()
