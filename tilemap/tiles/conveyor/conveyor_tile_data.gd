extends TrackedTileData
class_name ConveyorTileData

const TILE : TileManager.Tile = TileManager.Tile.CONVEYOR
const COST := 1
const TOOLTIP := "Carries items from one place to another. Hold down and drag to place."
func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	is_conveyor = true
	cost = COST
	tooltip = TOOLTIP
