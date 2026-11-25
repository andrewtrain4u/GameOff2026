extends TrackedTileData
class_name NextLetterTileData

const TILE : TileManager.Tile = TileManager.Tile.NEXT_LETTER
var input_cell : Vector2i = Vector2i(1, 2)
var output_cell : Vector2i = Vector2i(1, -1)
var input_item : Item

const PROCESS_INTERVAL : float = 0.5
var cooldown : float = PROCESS_INTERVAL

const COST := 10
func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST

func update(delta : float) -> void:
	if cooldown > 0.0:
		cooldown -= delta

	var check_cell : Vector2i = get_global_cell(input_cell)
	var out_cell : Vector2i = get_global_cell(output_cell)

	input_item = item_manager.get_settled_item_at(check_cell)

	if cooldown <= 0.0 and input_item and item_manager.can_spawn_item_at(out_cell):
		if _is_first_char_letter(input_item.text):
			cooldown = PROCESS_INTERVAL
			var new_text : String = _increment_first_letter(input_item.text)
			item_manager.remove_item(input_item)
			item_manager.create_new_item(out_cell, new_text)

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
