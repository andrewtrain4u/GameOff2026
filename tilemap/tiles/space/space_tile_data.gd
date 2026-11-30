extends TrackedTileData
class_name SpaceTileData

const TILE : TileManager.Tile = TileManager.Tile.SPACE
const INPUT_CELL : Vector2i = Vector2i(0, 2)
const PORT_CELL : Vector2i = Vector2i(0, 1)
const OUTPUT_CELL : Vector2i = Vector2i(0, -2)
const OUTPUT_PORT_CELL : Vector2i = Vector2i(0, -1)
const INPUT_PORTS : Dictionary[Vector2i, Vector2i] = {
	INPUT_CELL: PORT_CELL,
}

var input_item : Item

const PROCESS_INTERVAL : float = 0.5
var cooldown : float = PROCESS_INTERVAL

const COST := 15
const TOOLTIP := "Adds a space to the end of the input text."
func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST
	tooltip = TOOLTIP

func update(delta : float) -> void:
	if cooldown > 0.0:
		cooldown -= delta

	var out_cell : Vector2i = get_global_cell(OUTPUT_CELL)
	input_item = get_directed_input_item(INPUT_CELL, PORT_CELL)

	if cooldown <= 0.0 and input_item and item_manager.can_spawn_item_at(out_cell):
		cooldown = PROCESS_INTERVAL
		var new_text : String = input_item.text + " "
		consume_directed_input_item(input_item, PORT_CELL)
		spawn_directed_output_item(OUTPUT_CELL, OUTPUT_PORT_CELL, new_text)
		play_trigger_sfx()
