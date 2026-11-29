extends Control
class_name GoalTracker

signal points_changed(new_points : int)
signal goal_completed(goal_index : int, goal : GoalRequirement)
signal all_goals_completed()
signal tile_unlocked(tile : TileManager.Tile)
signal unlocked_tiles_changed()

const SaveManagerScript := preload("res://save_system/save_manager.gd")
const SerializationUtilsScript := preload("res://save_system/serialization_utils.gd")
const GOALS_PER_PAGE : int = 6

@export var goals : Array[GoalRequirement] = []
@export var starting_tiles : Array[TileManager.Tile] = [
	TileManager.Tile.CONVEYOR,
	TileManager.Tile.SOURCE,
]
@export var item_manager : ItemManager
@export var dialogue_trigger_manager : DialogueTriggerManager
@export var goal_item_scene : PackedScene
@export var left_button : BaseButton
@export var right_button : BaseButton
@export var starting_points : int = 100
@export var restore_points_on_delete : bool = false

var points : int = 0
var current_goal_index : int = 0
var current_count : int = 0
var current_page : int = 0
var active_goal_item : GoalItem = null
var goal_items : Array[GoalItem] = []

## Extensible progression dictionaries for future unlocks, upgrades, and lifetime stats.
var unlocked_tiles : Array[String] = []
var upgrades : Dictionary = {}
var stats : Dictionary = {}

func _enter_tree() -> void:
	add_to_group(&"goal_tracker")
	if unlocked_tiles.is_empty():
		_initialize_starting_tiles()

func _ready() -> void:
	assert(item_manager, "Item Manager not found! Check the export")
	assert(goal_item_scene, "GoalItem scene not found! Check the export")
	assert(dialogue_trigger_manager, "DialogueTriggerManager not found! Check the export")
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_initialize_starting_tiles()
	unlocked_tiles_changed.emit()

	points = starting_points
	points_changed.emit(points)
	points_changed.connect(_on_points_changed)

	if left_button != null:
		left_button.focus_mode = Control.FOCUS_NONE
		left_button.pressed.connect(_on_left_button_pressed)
	if right_button != null:
		right_button.focus_mode = Control.FOCUS_NONE
		right_button.pressed.connect(_on_right_button_pressed)

	item_manager.goal_item_submitted_at.connect(_on_goal_item_submitted_at)
	_start_next_goal()

	SaveManagerScript.get_instance().call("register_saveable", "progression", self, 10)

func _exit_tree() -> void:
	SaveManagerScript.get_instance().call("unregister_saveable", "progression", self)

func is_tile_unlocked(tile : TileManager.Tile) -> bool:
	if tile == TileManager.Tile.AIR or tile == TileManager.Tile.GOAL:
		return false
	if tile == TileManager.Tile.CONVEYOR_CORNER:
		return (
			unlocked_tiles.has(SerializationUtilsScript.tile_to_string(TileManager.Tile.CONVEYOR))
			or unlocked_tiles.has(SerializationUtilsScript.tile_to_string(TileManager.Tile.CONVEYOR_CORNER))
		)
	return unlocked_tiles.has(SerializationUtilsScript.tile_to_string(tile))

func unlock_tile(tile : TileManager.Tile, emit_signals : bool = true) -> bool:
	if tile == TileManager.Tile.AIR or tile == TileManager.Tile.GOAL:
		return false
	var key : String = SerializationUtilsScript.tile_to_string(tile)
	if key == "AIR" or unlocked_tiles.has(key):
		return false
	unlocked_tiles.append(key)
	if emit_signals:
		tile_unlocked.emit(tile)
		unlocked_tiles_changed.emit()
	return true

func unlock_tiles(tiles : Array[TileManager.Tile], emit_signals : bool = true) -> bool:
	var newly_unlocked : Array[TileManager.Tile] = []
	for tile : TileManager.Tile in tiles:
		if unlock_tile(tile, false):
			newly_unlocked.append(tile)
	if emit_signals and not newly_unlocked.is_empty():
		for tile : TileManager.Tile in newly_unlocked:
			tile_unlocked.emit(tile)
		unlocked_tiles_changed.emit()
	return not newly_unlocked.is_empty()

func _initialize_starting_tiles() -> void:
	unlock_tiles(starting_tiles, false)

func _sync_completed_goal_unlocks() -> void:
	var completed_limit : int = mini(current_goal_index, goals.size())
	for i : int in range(completed_limit):
		var completed_goal : GoalRequirement = goals[i]
		if completed_goal != null:
			unlock_tiles(completed_goal.unlocked_tiles, false)

func can_afford(cost : int) -> bool:
	return cost <= 0 or points >= cost

func add_points(amount : int) -> void:
	if amount <= 0:
		return
	points += amount
	points_changed.emit(points)

func spend_points(cost : int) -> bool:
	if cost <= 0:
		return true
	if points < cost:
		return false
	points -= cost
	points_changed.emit(points)
	return true

func handle_tile_deleted(cost : int) -> void:
	if restore_points_on_delete and cost > 0:
		add_points(cost)

func _on_left_button_pressed() -> void:
	if current_page > 0:
		current_page -= 1
		_update_page_display()

func _on_right_button_pressed() -> void:
	if current_page < _get_max_page():
		current_page += 1
		_update_page_display()

func _get_max_page() -> int:
	if goal_items.is_empty():
		return 0
	return (goal_items.size() - 1) / GOALS_PER_PAGE

func _update_page_display() -> void:
	var max_page : int = _get_max_page()
	current_page = clampi(current_page, 0, max_page)

	var start_index : int = current_page * GOALS_PER_PAGE
	var end_index : int = start_index + GOALS_PER_PAGE

	for i : int in range(goal_items.size()):
		goal_items[i].visible = i >= start_index and i < end_index

	if left_button != null:
		left_button.visible = current_page > 0
	if right_button != null:
		right_button.visible = current_page < max_page

func _spawn_goal_item(goal : GoalRequirement) -> GoalItem:
	var item : GoalItem = goal_item_scene.instantiate() as GoalItem
	add_child(item)
	item.setup(goal)
	goal_items.append(item)
	return item

func _clear_goal_ui() -> void:
	active_goal_item = null
	goal_items.clear()
	current_page = 0
	for child : Node in get_children():
		remove_child(child)
		child.queue_free()

func _start_next_goal() -> void:
	# Skip any unassigned goal entries
	while current_goal_index < goals.size() and goals[current_goal_index] == null:
		current_goal_index += 1

	if current_goal_index >= goals.size():
		active_goal_item = null
		item_manager.set_goal_word("")
		_update_page_display()
		return

	current_count = 0
	var active_goal : GoalRequirement = goals[current_goal_index]
	item_manager.set_goal_word(active_goal.goal_string)

	active_goal_item = _spawn_goal_item(active_goal)
	current_page = _get_max_page()
	_update_page_display()

func _rebuild_goal_ui() -> void:
	_clear_goal_ui()

	var clamped_index : int = clampi(current_goal_index, 0, goals.size())
	# Recreate completed goal items up to current_goal_index
	for i : int in range(clamped_index):
		var past_goal : GoalRequirement = goals[i]
		if past_goal == null:
			continue
		var completed_item : GoalItem = _spawn_goal_item(past_goal)
		completed_item.set_progress(past_goal.required_amount)

	current_goal_index = clamped_index
	while current_goal_index < goals.size() and goals[current_goal_index] == null:
		current_goal_index += 1

	if current_goal_index >= goals.size():
		active_goal_item = null
		item_manager.set_goal_word("")
		current_page = _get_max_page()
		_update_page_display()
		return

	var active_goal : GoalRequirement = goals[current_goal_index]
	current_count = clampi(current_count, 0, active_goal.required_amount)
	item_manager.set_goal_word(active_goal.goal_string)

	active_goal_item = _spawn_goal_item(active_goal)
	active_goal_item.set_progress(current_count)
	current_page = _get_max_page()
	_update_page_display()

func _apply_upgrades() -> void:
	if item_manager != null:
		item_manager.tunnel_range_bonus = int(upgrades.get("tunnel_range_bonus", 0))

func _on_goal_item_submitted(item_text : String) -> void:
	_on_goal_item_submitted_at(item_text, Vector2i.ZERO)

func _on_goal_item_submitted_at(item_text : String, cell_pos : Vector2i) -> void:
	stats["total_submitted"] = int(stats.get("total_submitted", 0)) + 1

	var earned_points : int = 0
	# Award points for any completed goal matching this item
	var completed_limit : int = mini(current_goal_index, goals.size())
	for i : int in range(completed_limit):
		var completed_goal : GoalRequirement = goals[i]
		if completed_goal != null and completed_goal.goal_string == item_text:
			earned_points += completed_goal.points_per_item

	if earned_points > 0:
		add_points(earned_points)
		if item_manager != null:
			item_manager.spawn_points_popup(earned_points, cell_pos)

	if active_goal_item == null or current_goal_index >= goals.size():
		return

	var active_goal : GoalRequirement = goals[current_goal_index]
	if active_goal == null or item_text != active_goal.goal_string:
		return

	current_count += 1
	active_goal_item.set_progress(current_count)

	if current_count >= active_goal.required_amount:
		var completed_index : int = current_goal_index
		current_goal_index += 1
		unlock_tiles(active_goal.unlocked_tiles)
		_start_next_goal()
		goal_completed.emit(completed_index, active_goal)
		if active_goal_item == null and current_goal_index >= goals.size():
			SFXManager.play_all_goals_completed()
			all_goals_completed.emit()
		else:
			SFXManager.play_goal_completed()

func reset_save_state() -> void:
	points = starting_points
	current_goal_index = 0
	current_count = 0
	unlocked_tiles.clear()
	_initialize_starting_tiles()
	upgrades.clear()
	stats.clear()
	_apply_upgrades()
	_rebuild_goal_ui()
	points_changed.emit(points)
	unlocked_tiles_changed.emit()

func save_data() -> Dictionary:
	return {
		"points": points,
		"current_goal_index": current_goal_index,
		"current_count": current_count,
		"unlocked_tiles": unlocked_tiles.duplicate(),
		"upgrades": upgrades.duplicate(true),
		"stats": stats.duplicate(true),
	}

func load_data(data : Dictionary) -> void:
	points = int(data.get("points", starting_points))
	current_goal_index = int(data.get("current_goal_index", 0))
	current_count = int(data.get("current_count", 0))

	unlocked_tiles.clear()
	var raw_unlocked : Variant = data.get("unlocked_tiles", [])
	if raw_unlocked is Array:
		for entry : Variant in raw_unlocked:
			var parsed_tile : TileManager.Tile = SerializationUtilsScript.string_to_tile(entry)
			unlock_tile(parsed_tile, false)

	_initialize_starting_tiles()
	_sync_completed_goal_unlocks()

	var raw_upgrades : Variant = data.get("upgrades", {})
	upgrades = (raw_upgrades as Dictionary).duplicate(true) if raw_upgrades is Dictionary else {}

	var raw_stats : Variant = data.get("stats", {})
	stats = (raw_stats as Dictionary).duplicate(true) if raw_stats is Dictionary else {}

	_apply_upgrades()
	_rebuild_goal_ui()
	points_changed.emit(points)
	unlocked_tiles_changed.emit()

func _on_points_changed(new_points : int) -> void:
	if new_points <= 0:
		dialogue_trigger_manager.trigger_custom_event("out_of_points")
