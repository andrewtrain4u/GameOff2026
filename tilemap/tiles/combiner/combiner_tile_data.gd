extends TrackedTileData
class_name CombinerTileData

const TILE : TileManager.Tile = TileManager.Tile.COMBINER
var input_cell_1 : Vector2i = Vector2i(-2, 1)
var input_cell_2 : Vector2i = Vector2i(2, 1)
var output_cell : Vector2i = Vector2i(0, -1)
var input_1 : Item
var input_2 : Item

const COMBINE_INTERVAL := 1.0
var cooldown : float = COMBINE_INTERVAL

const COST := 20
func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST

func update(delta : float) -> void:
	if cooldown > 0.0:
		cooldown -= delta
	
	# Gets the inputs for the adder
	var check_cell_1 : Vector2i = get_global_cell(input_cell_1)
	var check_cell_2 : Vector2i = get_global_cell(input_cell_2)
	var out_cell : Vector2i = get_global_cell(output_cell)
	
	input_1 = item_manager.get_settled_item_at(check_cell_1)
	input_2 = item_manager.get_settled_item_at(check_cell_2)
	
	# If it has both inputs and it is cooled down
	if cooldown <= 0.0 and input_1 and input_2 and item_manager.can_spawn_item_at(out_cell):
		cooldown = COMBINE_INTERVAL
		var combined_text : String = input_1.text + input_2.text
		item_manager.remove_item(input_1)
		item_manager.remove_item(input_2)
		item_manager.create_new_item(out_cell, combined_text)
