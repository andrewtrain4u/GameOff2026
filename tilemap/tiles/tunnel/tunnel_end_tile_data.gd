extends TrackedTileData
class_name TunnelEndTileData

const TILE : TileManager.Tile = TileManager.Tile.TUNNEL_END
const COST := 5
const TOOLTIP := "Ends a tunnel that lets items cross ohter belts. Must be in a straight line with the start tunnel."
func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST
	tooltip = TOOLTIP
	is_conveyor = true
