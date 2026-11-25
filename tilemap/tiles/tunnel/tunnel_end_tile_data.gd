extends TrackedTileData
class_name TunnelEndTileData

const TILE : TileManager.Tile = TileManager.Tile.TUNNEL_END
const COST := 5

func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST
	is_conveyor = true
