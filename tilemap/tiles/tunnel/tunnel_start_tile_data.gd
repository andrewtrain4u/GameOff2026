extends TrackedTileData
class_name TunnelStartTileData

const TILE : TileManager.Tile = TileManager.Tile.TUNNEL_START
const MAX_DISTANCE : int = 5

func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	is_conveyor = true

func update(_delta : float) -> void:
	var item : Item = item_manager.occupied_cells.get(cell_pos)
	if not item or item.is_moving:
		return

	var max_distance : int = MAX_DISTANCE + item_manager.get_tunnel_range_bonus()
	# Looks up to max_distance cells away for a matching tunnel end
	for i : int in range(1, max_distance + 1):
		var check_cell : Vector2i = cell_pos + direction * i
		var target_tile : TrackedTileData = item_manager.tracked_tiles.get(check_cell)
		if target_tile and target_tile.tile_type == TileManager.Tile.TUNNEL_END and target_tile.direction == direction:
			if not item_manager.occupied_cells.has(check_cell):
				item_manager.occupied_cells.erase(cell_pos)
				item_manager.occupied_cells[check_cell] = item
				item.cell_pos = check_cell
				item.target_cell = check_cell
				item.position = tilemap.map_to_local(check_cell)
			return
