extends Resource
class_name ProgressionManager

signal points_changed(new_points : int)
signal tile_unlocked(tile : TileManager.Tile)
signal upgrades_changed
signal completed_goals_changed

enum UpgradeType {
	SPEED,
	TUNNEL_RANGE,
}

@export var starting_points : int = 0
@export var starting_unlocked_tiles : Array[TileManager.Tile] = [
	TileManager.Tile.CONVEYOR,
	TileManager.Tile.SOURCE,
	TileManager.Tile.TRASH,
]
@export var shop_items : Array[ShopItem] = []

var _initialized : bool = false
var _points : int = 0
var _unlocked_tiles : Dictionary[TileManager.Tile, bool] = {}
var _upgrade_levels : Dictionary[StringName, int] = {}
var _speed_multiplier : float = 1.0
var _tunnel_range_bonus : int = 0
var _completed_goals : Array[GoalRequirement] = []

func _ensure_initialized() -> void:
	if _initialized:
		return
	reset(false)

func reset(emit_signals : bool = true) -> void:
	_initialized = true
	_points = starting_points
	_unlocked_tiles.clear()
	for tile : TileManager.Tile in starting_unlocked_tiles:
		if tile != TileManager.Tile.AIR and tile != TileManager.Tile.GOAL:
			_unlocked_tiles[tile] = true
	_upgrade_levels.clear()
	_speed_multiplier = 1.0
	_tunnel_range_bonus = 0
	_completed_goals.clear()

	if emit_signals:
		points_changed.emit(_points)
		upgrades_changed.emit()
		completed_goals_changed.emit()

func get_points() -> int:
	_ensure_initialized()
	return _points

func add_points(amount : int) -> void:
	_ensure_initialized()
	if amount <= 0:
		return
	_points += amount
	points_changed.emit(_points)

func can_afford(cost : int) -> bool:
	_ensure_initialized()
	return _points >= cost

func spend_points(cost : int) -> bool:
	_ensure_initialized()
	if cost < 0 or _points < cost:
		return false
	_points -= cost
	points_changed.emit(_points)
	return true

func is_tile_unlocked(tile : TileManager.Tile) -> bool:
	_ensure_initialized()
	if tile == TileManager.Tile.AIR:
		return true
	if tile == TileManager.Tile.GOAL:
		return false
	return _unlocked_tiles.get(tile, false)

func unlock_tile(tile : TileManager.Tile) -> void:
	_ensure_initialized()
	if tile == TileManager.Tile.AIR or tile == TileManager.Tile.GOAL:
		return
	if _unlocked_tiles.get(tile, false):
		return
	_unlocked_tiles[tile] = true
	tile_unlocked.emit(tile)

func get_upgrade_level(upgrade_id : StringName) -> int:
	_ensure_initialized()
	return _upgrade_levels.get(upgrade_id, 0)

func apply_upgrade(upgrade_id : StringName, upgrade_type : UpgradeType, bonus : float) -> void:
	_ensure_initialized()
	var current_level : int = _upgrade_levels.get(upgrade_id, 0)
	_upgrade_levels[upgrade_id] = current_level + 1

	match upgrade_type:
		UpgradeType.SPEED:
			_speed_multiplier = maxf(0.1, _speed_multiplier + bonus)
		UpgradeType.TUNNEL_RANGE:
			_tunnel_range_bonus += int(roundf(bonus))

	upgrades_changed.emit()

func get_speed_multiplier() -> float:
	_ensure_initialized()
	return _speed_multiplier

func get_tunnel_range_bonus() -> int:
	_ensure_initialized()
	return _tunnel_range_bonus

func add_completed_goal(goal : GoalRequirement) -> void:
	_ensure_initialized()
	if goal == null:
		return
	if not _completed_goals.has(goal):
		_completed_goals.append(goal)
		completed_goals_changed.emit()

func get_completed_goals() -> Array[GoalRequirement]:
	_ensure_initialized()
	return _completed_goals
