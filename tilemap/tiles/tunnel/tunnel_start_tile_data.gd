extends TrackedTileData
class_name TunnelStartTileData

const TILE : TileManager.Tile = TileManager.Tile.TUNNEL_START
const MAX_DISTANCE : int = 5
const COST := 5
const TOOLTIP := "Starts a tunnel that lets items cross ohter belts. Must be in a straight line with the end tunnel."
func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST
	tooltip = TOOLTIP
	is_conveyor = true

func get_output_direction(_item : Item) -> Vector2i:
	# Items exit via teleportation to a matching TunnelEnd rather than stepping onto cell_pos + direction.
	return Vector2i.ZERO

func update(_delta : float) -> void:
	var item : Item = item_manager.get_settled_item_at(cell_pos)
	if not item:
		return

	var max_distance : int = MAX_DISTANCE + item_manager.get_tunnel_range_bonus()
	# Looks up to max_distance cells away for a matching tunnel end
	for i : int in range(1, max_distance + 1):
		var check_cell : Vector2i = cell_pos + direction * i
		var target_tile : TrackedTileData = item_manager.tracked_tiles.get(check_cell)
		if target_tile and target_tile.tile_type == TileManager.Tile.TUNNEL_END:
			if item_manager.teleport_item(item, check_cell):
				play_trigger_sfx()
			return
