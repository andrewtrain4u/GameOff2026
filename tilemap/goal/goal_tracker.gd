extends Control
class_name GoalTracker

const SaveManagerScript := preload("res://save_system/save_manager.gd")
const GOALS_PER_PAGE : int = 6

@export var goals : Array[GoalRequirement] = []
@export var item_manager : ItemManager
@export var goal_item_scene : PackedScene
@export var left_button : BaseButton
@export var right_button : BaseButton

var current_goal_index : int = 0
var current_count : int = 0
var current_page : int = 0
var active_goal_item : GoalItem = null
var goal_items : Array[GoalItem] = []

## Extensible progression dictionaries for future unlocks, upgrades, and lifetime stats.
var unlocked_tiles : Array[String] = []
var upgrades : Dictionary = {}
var stats : Dictionary = {}

func _ready() -> void:
	assert(item_manager, "Item Manager not found! Check the export")
	assert(goal_item_scene, "GoalItem scene not found! Check the export")
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	if left_button != null:
		left_button.focus_mode = Control.FOCUS_NONE
		left_button.pressed.connect(_on_left_button_pressed)
	if right_button != null:
		right_button.focus_mode = Control.FOCUS_NONE
		right_button.pressed.connect(_on_right_button_pressed)

	item_manager.goal_item_submitted.connect(_on_goal_item_submitted)
	_start_next_goal()

	SaveManagerScript.get_instance().call("register_saveable", "progression", self, 10)

func _exit_tree() -> void:
	SaveManagerScript.get_instance().call("unregister_saveable", "progression", self)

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
	stats["total_submitted"] = int(stats.get("total_submitted", 0)) + 1

	if active_goal_item == null or current_goal_index >= goals.size():
		return

	var active_goal : GoalRequirement = goals[current_goal_index]
	if active_goal == null or item_text != active_goal.goal_string:
		return

	current_count += 1
	active_goal_item.set_progress(current_count)

	if current_count >= active_goal.required_amount:
		current_goal_index += 1
		_start_next_goal()

func reset_save_state() -> void:
	current_goal_index = 0
	current_count = 0
	unlocked_tiles.clear()
	upgrades.clear()
	stats.clear()
	_apply_upgrades()
	_rebuild_goal_ui()

func save_data() -> Dictionary:
	return {
		"current_goal_index": current_goal_index,
		"current_count": current_count,
		"unlocked_tiles": unlocked_tiles.duplicate(),
		"upgrades": upgrades.duplicate(true),
		"stats": stats.duplicate(true),
	}

func load_data(data : Dictionary) -> void:
	current_goal_index = int(data.get("current_goal_index", 0))
	current_count = int(data.get("current_count", 0))

	unlocked_tiles.clear()
	var raw_unlocked : Variant = data.get("unlocked_tiles", [])
	if raw_unlocked is Array:
		for entry : Variant in raw_unlocked:
			unlocked_tiles.append(String(entry))

	var raw_upgrades : Variant = data.get("upgrades", {})
	upgrades = (raw_upgrades as Dictionary).duplicate(true) if raw_upgrades is Dictionary else {}

	var raw_stats : Variant = data.get("stats", {})
	stats = (raw_stats as Dictionary).duplicate(true) if raw_stats is Dictionary else {}

	_apply_upgrades()
	_rebuild_goal_ui()
