extends Control
class_name HUDController

@export var progression_manager : ProgressionManager
@export var points_label : Label
@export var shop_button : Button
@export var point_shop : PointShop
@export var completed_goals_list : VBoxContainer
@export var hud_font : Font

func _ready() -> void:
	assert(progression_manager, "Progression Manager not found! Check the export")
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	if shop_button and point_shop:
		shop_button.pressed.connect(point_shop.toggle_shop)

	progression_manager.points_changed.connect(_on_points_changed)
	progression_manager.completed_goals_changed.connect(_refresh_completed_goals)

	_on_points_changed(progression_manager.get_points())
	_refresh_completed_goals()

func _on_points_changed(new_points : int) -> void:
	if points_label:
		points_label.text = "Points: %d" % new_points

func _refresh_completed_goals() -> void:
	if completed_goals_list == null or progression_manager == null:
		return

	for child : Node in completed_goals_list.get_children():
		child.queue_free()

	var completed : Array[GoalRequirement] = progression_manager.get_completed_goals()
	if completed.is_empty():
		var empty_label := Label.new()
		empty_label.text = "None yet"
		empty_label.add_theme_color_override("font_color", Color(0.4, 0.4, 0.4, 1.0))
		empty_label.add_theme_font_size_override("font_size", 14)
		if hud_font:
			empty_label.add_theme_font_override("font", hud_font)
		completed_goals_list.add_child(empty_label)
		return

	for goal : GoalRequirement in completed:
		if goal == null:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)

		var word_label := Label.new()
		word_label.text = "\"%s\"" % goal.goal_string
		word_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		word_label.add_theme_color_override("font_color", Color(0.0, 0.0, 0.0, 1.0))
		word_label.add_theme_font_size_override("font_size", 15)
		if hud_font:
			word_label.add_theme_font_override("font", hud_font)
		row.add_child(word_label)

		var pts_suffix : String = "pt" if goal.points_per_item == 1 else "pts"
		var pts_label := Label.new()
		pts_label.text = "+%d %s / item" % [goal.points_per_item, pts_suffix]
		pts_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pts_label.add_theme_color_override("font_color", Color(0.1, 0.45, 0.15, 1.0))
		pts_label.add_theme_font_size_override("font_size", 14)
		if hud_font:
			pts_label.add_theme_font_override("font", hud_font)
		row.add_child(pts_label)

		completed_goals_list.add_child(row)
