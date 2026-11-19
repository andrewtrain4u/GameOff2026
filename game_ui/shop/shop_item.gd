extends Resource
class_name ShopItem

func get_display_name(_tile_manager : TileManager) -> String:
	return "Shop Item"

func get_display_description() -> String:
	return ""

func get_display_icon(_tile_manager : TileManager) -> Texture2D:
	return null

func get_current_cost(_progression : ProgressionManager) -> int:
	return 0

func is_maxed_or_owned(_progression : ProgressionManager) -> bool:
	return false

func get_status_text(_progression : ProgressionManager) -> String:
	return ""

func is_tile_unlock() -> bool:
	return false

func can_purchase(progression : ProgressionManager) -> bool:
	if progression == null or is_maxed_or_owned(progression):
		return false
	return progression.can_afford(get_current_cost(progression))

func purchase(_progression : ProgressionManager) -> bool:
	return false
