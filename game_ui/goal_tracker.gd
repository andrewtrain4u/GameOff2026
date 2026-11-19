extends Control
class_name GoalTracker

@export var goals : Array[GoalRequirement] = []
@export var progression_manager : ProgressionManager
@export var item_manager : ItemManager
@export var goal_label : Label
@export var progress_bar : ProgressBar

var current_goal_index : int = 0
var current_count : int = 0
var _has_goal_pos : bool = false
var _goal_world_pos : Vector2 = Vector2.ZERO

func _ready() -> void:
	assert(item_manager, "Item Manager not found! Check the export")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if goal_label:
		goal_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if progress_bar:
		progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_cache_goal_tile_position()
	item_manager.goal_item_submitted.connect(_on_goal_item_submitted)
	_update_active_goal()
	call_deferred("_position_over_goal_tile")

func _cache_goal_tile_position() -> void:
	if item_manager == null or item_manager.tilemap == null:
		return
	var tilemap : TileMapLayer = item_manager.tilemap
	for cell_coords : Vector2i in tilemap.get_used_cells():
		if tilemap.get_cell_source_id(cell_coords) == TileManager.Tile.GOAL:
			_goal_world_pos = tilemap.to_global(tilemap.map_to_local(cell_coords))
			_has_goal_pos = true
			return

func _position_over_goal_tile() -> void:
	if not _has_goal_pos:
		_cache_goal_tile_position()
	if _has_goal_pos:
		reset_size()
		global_position = _goal_world_pos - size / 2.0

func _update_active_goal() -> void:
	if current_goal_index < goals.size() and goals[current_goal_index] != null:
		var active_goal : GoalRequirement = goals[current_goal_index]
		item_manager.set_goal_word(active_goal.goal_string)
		if progress_bar:
			progress_bar.visible = true
			progress_bar.max_value = maxi(1, active_goal.required_amount)
			progress_bar.value = current_count
		if goal_label:
			goal_label.text = "\"%s\" (%d/%d)" % [active_goal.goal_string, current_count, active_goal.required_amount]
	else:
		item_manager.set_goal_word("")
		if progress_bar:
			progress_bar.value = progress_bar.max_value
		if goal_label:
			goal_label.text = "All Goals Complete!"
	call_deferred("_position_over_goal_tile")

func _on_goal_item_submitted(item_text : String) -> void:
	if progression_manager != null:
		var completed_limit : int = mini(current_goal_index, goals.size())
		for i : int in range(completed_limit):
			var completed_goal : GoalRequirement = goals[i]
			if completed_goal != null and completed_goal.goal_string == item_text:
				progression_manager.add_points(completed_goal.points_per_item)

	if current_goal_index >= goals.size() or goals[current_goal_index] == null:
		return

	var active_goal : GoalRequirement = goals[current_goal_index]
	if item_text != active_goal.goal_string:
		return

	current_count += 1
	if current_count >= active_goal.required_amount:
		_complete_goal(active_goal)
		current_goal_index += 1
		current_count = 0

	_update_active_goal()

func _complete_goal(goal : GoalRequirement) -> void:
	if progression_manager == null:
		return
	for tile : TileManager.Tile in goal.unlocked_tiles:
		progression_manager.unlock_tile(tile)
	progression_manager.add_completed_goal(goal)
