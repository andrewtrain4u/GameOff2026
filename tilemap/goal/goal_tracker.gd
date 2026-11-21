extends Control
class_name GoalTracker

@export var goals : Array[GoalRequirement] = []
@export var item_manager : ItemManager
@export var goal_item_scene : PackedScene

var current_goal_index : int = 0
var current_count : int = 0
var active_goal_item : GoalItem = null

func _ready() -> void:
	assert(item_manager, "Item Manager not found! Check the export")
	assert(goal_item_scene, "GoalItem scene not found! Check the export")
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	item_manager.goal_item_submitted.connect(_on_goal_item_submitted)
	_start_next_goal()

func _start_next_goal() -> void:
	# Skip any unassigned goal entries
	while current_goal_index < goals.size() and goals[current_goal_index] == null:
		current_goal_index += 1

	if current_goal_index >= goals.size():
		active_goal_item = null
		item_manager.set_goal_word("")
		return

	current_count = 0
	var active_goal : GoalRequirement = goals[current_goal_index]
	item_manager.set_goal_word(active_goal.goal_string)

	active_goal_item = goal_item_scene.instantiate() as GoalItem
	add_child(active_goal_item)
	active_goal_item.setup(active_goal)

func _on_goal_item_submitted(item_text : String) -> void:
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
