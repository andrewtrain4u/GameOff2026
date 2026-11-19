extends ShopItem
class_name ShopTileUnlock

@export var tile : TileManager.Tile = TileManager.Tile.CONVEYOR
@export var additional_tiles : Array[TileManager.Tile] = []
@export var cost : int = 10
@export var custom_name : String = ""
@export_multiline var description : String = ""
@export var custom_icon : Texture2D

func is_tile_unlock() -> bool:
	return true

func get_all_tiles() -> Array[TileManager.Tile]:
	var result : Array[TileManager.Tile] = []
	if tile != TileManager.Tile.AIR and tile != TileManager.Tile.GOAL:
		result.append(tile)
	for extra_tile : TileManager.Tile in additional_tiles:
		if extra_tile != TileManager.Tile.AIR and extra_tile != TileManager.Tile.GOAL and not result.has(extra_tile):
			result.append(extra_tile)
	return result

func get_display_name(_tile_manager : TileManager) -> String:
	if not custom_name.is_empty():
		return custom_name
	var key_name : Variant = TileManager.Tile.find_key(tile)
	if key_name != null:
		return String(key_name).capitalize()
	return "Tile Unlock"

func get_display_description() -> String:
	return description

func get_display_icon(tile_manager : TileManager) -> Texture2D:
	if custom_icon != null:
		return custom_icon
	if tile_manager != null:
		return tile_manager.get_tile_texture(tile)
	return null

func get_current_cost(_progression : ProgressionManager) -> int:
	return maxi(0, cost)

func is_maxed_or_owned(progression : ProgressionManager) -> bool:
	if progression == null:
		return false
	var tiles : Array[TileManager.Tile] = get_all_tiles()
	if tiles.is_empty():
		return true
	for check_tile : TileManager.Tile in tiles:
		if not progression.is_tile_unlocked(check_tile):
			return false
	return true

func get_status_text(progression : ProgressionManager) -> String:
	if is_maxed_or_owned(progression):
		return "Unlocked"
	return "Locked"

func purchase(progression : ProgressionManager) -> bool:
	if not can_purchase(progression):
		return false
	if not progression.spend_points(get_current_cost(progression)):
		return false
	for target_tile : TileManager.Tile in get_all_tiles():
		progression.unlock_tile(target_tile)
	return true
