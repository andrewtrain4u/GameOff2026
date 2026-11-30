extends TrackedTileData
class_name TrashTileData

const TILE : TileManager.Tile = TileManager.Tile.TRASH
const INPUT_PORTS : Dictionary[Vector2i, Vector2i] = {
	Vector2i.UP: Vector2i.ZERO,
	Vector2i.DOWN: Vector2i.ZERO,
	Vector2i.LEFT: Vector2i.ZERO,
	Vector2i.RIGHT: Vector2i.ZERO,
}
const COST := 1
const TOOLTIP := "Destroys all items put into it."
func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST
	tooltip = TOOLTIP

func update(_delta : float) -> void:
	# Deletes arrived items from neighboring conveyors pointing directly into the trash
	for from_offset : Vector2i in INPUT_PORTS.keys():
		var port_offset : Vector2i = INPUT_PORTS[from_offset]
		var input : Item = get_directed_input_item(from_offset, port_offset)
		if input != null:
			consume_directed_input_item(input, port_offset)
			play_trigger_sfx()
