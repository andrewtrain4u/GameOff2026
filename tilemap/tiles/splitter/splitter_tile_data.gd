extends TrackedTileData
class_name SplitterTileData

const TILE : TileManager.Tile = TileManager.Tile.SPLITTER
const COST := 5
const TOOLTIP := "Splits the input items evenly between both outputs."
var go_right : bool = false

func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST
	tooltip = TOOLTIP
	is_conveyor = true

func get_output_direction(_item : Item) -> Vector2i:
	var right_dir : Vector2i = get_global_cell(Vector2i.RIGHT) - cell_pos
	return right_dir if go_right else direction

func get_output_directions(_item : Item) -> Array[Vector2i]:
	var forward_dir : Vector2i = direction
	var right_dir : Vector2i = get_global_cell(Vector2i.RIGHT) - cell_pos
	if go_right:
		return [right_dir, forward_dir]
	return [forward_dir, right_dir]

func on_item_routed(_item : Item, chosen_dir : Vector2i) -> void:
	var right_dir : Vector2i = get_global_cell(Vector2i.RIGHT) - cell_pos
	var preferred_dir : Vector2i = right_dir if go_right else direction
	if chosen_dir == preferred_dir:
		go_right = not go_right
	play_trigger_sfx(cell_pos)
