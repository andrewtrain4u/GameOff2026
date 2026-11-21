extends VBoxContainer
class_name GoalItem

@export var goal_label : Label
@export var progress_bar : TextureProgressBar

func _ready() -> void:
	assert(goal_label, "GoalLabel node not found! Check the export")
	assert(progress_bar, "TextureProgressBar node not found! Check the export")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

func setup(goal : GoalRequirement) -> void:
	if goal_label:
		goal_label.text = goal.goal_string
	if progress_bar:
		progress_bar.min_value = 0
		progress_bar.max_value = maxi(1, goal.required_amount)
		progress_bar.value = 0

func set_progress(count : int) -> void:
	if progress_bar:
		progress_bar.value = clampi(count, 0, int(progress_bar.max_value))
