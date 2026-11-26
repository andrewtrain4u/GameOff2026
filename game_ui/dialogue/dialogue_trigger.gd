extends Resource
class_name DialogueTrigger

## Configures when a dialogue resource and cue should be triggered by player actions.

enum EventType {
	GAME_START,
	GOAL_COMPLETED,
	ALL_GOALS_COMPLETED,
	TILE_PLACED,
	TILE_REMOVED,
	ITEM_SUBMITTED,
	POINTS_REACHED,
	CUSTOM_EVENT,
}

## Whether this trigger is active.
@export var enabled : bool = true

## The gameplay event that activates this trigger.
@export var event_type : EventType = EventType.GAME_START

## If true, this trigger fires only the first time its condition is met per save slot.
@export var one_shot : bool = true

## Optional unique ID used when saving completed one-shot triggers. Auto-generated if empty.
@export var trigger_id : String = ""

## Optional delay (in seconds) before displaying the dialogue balloon.
@export_range(0.0, 30.0, 0.05, "suffix:s") var delay_seconds : float = 0.0

@export_group("Dialogue")
## Specific `.dialogue` file to open. Falls back to `DialogueTriggerManager.default_dialogue_resource` if null.
@export var dialogue_resource : DialogueResource

## Cue/title (`~ cue_name`) within the `.dialogue` file to start from. Starts at the first cue if empty.
@export var start_cue : String = ""

@export_group("Condition Filters")
## For `GOAL_COMPLETED`: matches the completed goal's `goal_string` if non-empty (e.g. "a", "are").
@export var target_goal_string : String = ""

## For `GOAL_COMPLETED`: matches the completed goal's index if >= 0. Leave at -1 to ignore index.
@export var target_goal_index : int = -1

## For `TILE_PLACED` / `TILE_REMOVED`: matches a specific tile, or any tile if set to `AIR`.
@export var target_tile : TileManager.Tile = TileManager.Tile.AIR

## For `ITEM_SUBMITTED`: matches a specific submitted string, or any item if empty.
@export var target_item_text : String = ""

## For `POINTS_REACHED`: fires when points are greater than or equal to this value.
@export var target_points : int = 100

## For `CUSTOM_EVENT`: matches the event name passed to `trigger_custom_event()`.
@export var custom_event_name : String = ""


## Returns `trigger_id` if set, or a deterministic identifier derived from this trigger's settings.
func get_effective_id() -> String:
	if not trigger_id.is_empty():
		return trigger_id

	var res_path : String = dialogue_resource.resource_path if dialogue_resource != null else "default"
	match event_type:
		EventType.GAME_START:
			return "game_start:%s:%s" % [res_path, start_cue]
		EventType.GOAL_COMPLETED:
			return "goal_completed:%s:%d:%s:%s" % [target_goal_string, target_goal_index, res_path, start_cue]
		EventType.ALL_GOALS_COMPLETED:
			return "all_goals_completed:%s:%s" % [res_path, start_cue]
		EventType.TILE_PLACED:
			return "tile_placed:%d:%s:%s" % [target_tile, res_path, start_cue]
		EventType.TILE_REMOVED:
			return "tile_removed:%d:%s:%s" % [target_tile, res_path, start_cue]
		EventType.ITEM_SUBMITTED:
			return "item_submitted:%s:%s:%s" % [target_item_text, res_path, start_cue]
		EventType.POINTS_REACHED:
			return "points_reached:%d:%s:%s" % [target_points, res_path, start_cue]
		EventType.CUSTOM_EVENT:
			return "custom_event:%s:%s:%s" % [custom_event_name, res_path, start_cue]
	return "trigger:%d:%s:%s" % [event_type, res_path, start_cue]


func matches_goal_completed(goal_index : int, goal : GoalRequirement) -> bool:
	if not target_goal_string.is_empty():
		if goal == null or goal.goal_string != target_goal_string:
			return false
	if target_goal_index >= 0 and goal_index != target_goal_index:
		return false
	return true


func matches_tile(tile : TileManager.Tile) -> bool:
	if target_tile == TileManager.Tile.AIR:
		return true
	if target_tile == TileManager.Tile.CONVEYOR and tile == TileManager.Tile.CONVEYOR_CORNER:
		return true
	return tile == target_tile


func matches_item_submitted(item_text : String) -> bool:
	if target_item_text.is_empty():
		return true
	return item_text == target_item_text


func matches_points(points : int) -> bool:
	return points >= target_points


func matches_custom_event(event_name : String) -> bool:
	if custom_event_name.is_empty():
		return false
	return event_name == custom_event_name
