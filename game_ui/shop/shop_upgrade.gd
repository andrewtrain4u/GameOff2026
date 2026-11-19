extends ShopItem
class_name ShopUpgrade

@export var upgrade_id : StringName = &""
@export var upgrade_type : ProgressionManager.UpgradeType = ProgressionManager.UpgradeType.SPEED
@export var title : String = "Speed Upgrade"
@export_multiline var description : String = ""
@export var icon : Texture2D
@export var base_cost : int = 15
@export var cost_multiplier : float = 1.5
@export var max_level : int = 5
@export var bonus_per_level : float = 0.25

func _get_effective_id() -> StringName:
	if not upgrade_id.is_empty():
		return upgrade_id
	if not title.is_empty():
		return StringName(title)
	return StringName(str(get_instance_id()))

func get_display_name(_tile_manager : TileManager) -> String:
	return title

func get_display_description() -> String:
	if not description.is_empty():
		return description
	match upgrade_type:
		ProgressionManager.UpgradeType.SPEED:
			return "+%d%% speed for all tiles" % int(roundf(bonus_per_level * 100.0))
		ProgressionManager.UpgradeType.TUNNEL_RANGE:
			return "+%d tunnel max distance" % int(roundf(bonus_per_level))
	return ""

func get_display_icon(_tile_manager : TileManager) -> Texture2D:
	return icon

func get_level(progression : ProgressionManager) -> int:
	if progression == null:
		return 0
	return progression.get_upgrade_level(_get_effective_id())

func get_current_cost(progression : ProgressionManager) -> int:
	var level : int = get_level(progression)
	var scaled_cost : float = float(base_cost) * pow(maxf(1.0, cost_multiplier), float(level))
	return maxi(0, int(roundf(scaled_cost)))

func is_maxed_or_owned(progression : ProgressionManager) -> bool:
	if max_level <= 0:
		return false
	return get_level(progression) >= max_level

func get_status_text(progression : ProgressionManager) -> String:
	var level : int = get_level(progression)
	if max_level > 0:
		return "Lv. %d / %d" % [level, max_level]
	return "Lv. %d" % level

func purchase(progression : ProgressionManager) -> bool:
	if not can_purchase(progression):
		return false
	var cost_to_pay : int = get_current_cost(progression)
	if not progression.spend_points(cost_to_pay):
		return false
	progression.apply_upgrade(_get_effective_id(), upgrade_type, bonus_per_level)
	return true
