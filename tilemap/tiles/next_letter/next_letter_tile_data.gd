extends TrackedTileData
class_name NextLetterTileData

const TILE : TileManager.Tile = TileManager.Tile.NEXT_LETTER
const INPUT_CELL : Vector2i = Vector2i(1, 2)
const PORT_CELL : Vector2i = Vector2i(1, 1)
const OUTPUT_CELL : Vector2i = Vector2i(1, -1)
const OUTPUT_PORT_CELL : Vector2i = Vector2i(1, 0)
const INPUT_PORTS : Dictionary[Vector2i, Vector2i] = {
	INPUT_CELL: PORT_CELL,
}

var input_item : Item

const PROCESS_INTERVAL : float = 0.5
var cooldown : float = PROCESS_INTERVAL

const COST := 15
const TOOLTIP := "Turns the first letter of the input text into the next letter in the alphabet."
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
		if _is_first_char_letter(input_item.text):
			cooldown = PROCESS_INTERVAL
			var new_text : String = _increment_first_letter(input_item.text)
			consume_directed_input_item(input_item, PORT_CELL)
			spawn_directed_output_item(OUTPUT_CELL, OUTPUT_PORT_CELL, new_text)
			play_trigger_sfx()

func _is_first_char_letter(text : String) -> bool:
	if text.is_empty():
		return false
	var code : int = text.unicode_at(0)
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122)

func _increment_first_letter(text : String) -> String:
	var code : int = text.unicode_at(0)
	if code >= 65 and code <= 90:
		code = ((code - 65 + 1) % 26) + 65
	elif code >= 97 and code <= 122:
		code = ((code - 97 + 1) % 26) + 97
	return char(code) + text.substr(1)
