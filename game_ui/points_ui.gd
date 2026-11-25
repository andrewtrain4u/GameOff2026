extends VBoxContainer
class_name PointsUI

@export var points_label : Label
@export var tile_manager : TileManager
@export var selection_manager : SelectionManager
@export var goal_tracker : GoalTracker

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_bind_goal_tracker()
	if goal_tracker == null:
		_bind_goal_tracker.call_deferred()

func _bind_goal_tracker() -> void:
	if goal_tracker == null:
		goal_tracker = get_tree().get_first_node_in_group(&"goal_tracker") as GoalTracker
	if goal_tracker != null:
		if not goal_tracker.points_changed.is_connected(_on_points_changed):
			goal_tracker.points_changed.connect(_on_points_changed)
		_on_points_changed(goal_tracker.points)

func _on_points_changed(new_points : int) -> void:
	if points_label != null:
		points_label.text = "Points: %d" % new_points
