extends Node
class_name DialogueTriggerManager

## Listens to player actions and progression milestones to queue and display Dialogue Manager conversations.

signal trigger_fired(trigger_id : String, trigger : DialogueTrigger)
signal dialogue_queue_finished()

const SaveManagerScript := preload("res://save_system/save_manager.gd")

@export_group("Dialogue Setup")
## Fallback `.dialogue` resource used by triggers that leave their own `dialogue_resource` empty.
@export var default_dialogue_resource : DialogueResource

## Optional custom balloon scene override. Uses the project's configured default balloon if null.
@export var custom_balloon_scene : PackedScene

## Character definitions automatically registered with every spawned balloon.
@export var characters : Array[DialogueCharacter] = []

## List of event-driven dialogue triggers.
@export var triggers : Array[DialogueTrigger] = []

@export_group("Scene References")
@export var goal_tracker : GoalTracker
@export var tile_editor : Node2D
@export var item_manager : ItemManager


class QueuedDialogue extends RefCounted:
	var resource : DialogueResource
	var cue : String
	var delay_seconds : float
	var trigger_id : String

	func _init(p_resource : DialogueResource, p_cue : String, p_delay : float, p_trigger_id : String = "") -> void:
		resource = p_resource
		cue = p_cue
		delay_seconds = p_delay
		trigger_id = p_trigger_id


var _completed_triggers : Dictionary[String, bool] = {}
var _queue : Array[QueuedDialogue] = []
var _active_balloon : Node = null
var _is_playing_dialogue : bool = false
var _is_ready_for_events : bool = false
var _queue_generation : int = 0


func _enter_tree() -> void:
	add_to_group(&"dialogue_trigger_manager")


func _ready() -> void:
	if goal_tracker == null:
		goal_tracker = get_tree().get_first_node_in_group(&"goal_tracker") as GoalTracker

	if goal_tracker != null:
		goal_tracker.goal_completed.connect(_on_goal_completed)
		goal_tracker.all_goals_completed.connect(_on_all_goals_completed)
		goal_tracker.points_changed.connect(_on_points_changed)

	if tile_editor != null:
		if tile_editor.has_signal("player_tile_placed"):
			tile_editor.connect("player_tile_placed", _on_player_tile_placed)
		if tile_editor.has_signal("player_tile_removed"):
			tile_editor.connect("player_tile_removed", _on_player_tile_removed)

	if item_manager != null:
		item_manager.goal_item_submitted.connect(_on_goal_item_submitted)

	var save_mgr : Node = SaveManagerScript.get_instance()
	save_mgr.call("register_saveable", "dialogue", self, 5)
	if not save_mgr.is_connected("save_cleared", _on_save_cleared):
		save_mgr.connect("save_cleared", _on_save_cleared)

	# Wait one frame so SaveManager finishes `load_game()` when continuing from the Main Menu.
	await get_tree().process_frame
	if not is_inside_tree():
		return

	_is_ready_for_events = true
	_evaluate_game_start()
	if goal_tracker != null:
		_on_points_changed(goal_tracker.points)


func _exit_tree() -> void:
	_cancel_active_and_queued_dialogue()
	var save_mgr : Node = SaveManagerScript.get_instance()
	save_mgr.call("unregister_saveable", "dialogue", self)
	if save_mgr.is_connected("save_cleared", _on_save_cleared):
		save_mgr.disconnect("save_cleared", _on_save_cleared)


#region Public API

## Manually queues a dialogue file and cue to be shown.
func play_dialogue(resource : DialogueResource = null, cue : String = "", delay_seconds : float = 0.0) -> void:
	var target_resource : DialogueResource = resource if resource != null else default_dialogue_resource
	if target_resource == null:
		push_warning("DialogueTriggerManager: Cannot play dialogue because no DialogueResource was provided.")
		return

	_queue.append(QueuedDialogue.new(target_resource, cue, maxf(0.0, delay_seconds)))
	_process_queue()


## Fires all enabled `CUSTOM_EVENT` triggers matching `event_name`.
func trigger_custom_event(event_name : String) -> void:
	if event_name.is_empty():
		return
	for trigger : DialogueTrigger in triggers:
		if not _can_evaluate_trigger(trigger, DialogueTrigger.EventType.CUSTOM_EVENT):
			continue
		if trigger.matches_custom_event(event_name):
			_activate_trigger(trigger)


## Returns true if a one-shot trigger with `id` has already fired in this save.
func has_completed_trigger(id : String) -> bool:
	return _completed_triggers.has(id)


## Clears the completed state of a specific trigger ID so it can fire again.
func reset_trigger(id : String) -> void:
	_completed_triggers.erase(id)

#endregion


#region Trigger Evaluation

func _evaluate_game_start() -> void:
	for trigger : DialogueTrigger in triggers:
		if not _can_evaluate_trigger(trigger, DialogueTrigger.EventType.GAME_START):
			continue
		_activate_trigger(trigger)


func _can_evaluate_trigger(trigger : DialogueTrigger, expected_type : DialogueTrigger.EventType) -> bool:
	if trigger == null or not trigger.enabled:
		return false
	if trigger.event_type != expected_type:
		return false
	if trigger.one_shot and _completed_triggers.has(trigger.get_effective_id()):
		return false
	return true


func _activate_trigger(trigger : DialogueTrigger) -> void:
	var target_resource : DialogueResource = trigger.dialogue_resource if trigger.dialogue_resource != null else default_dialogue_resource
	if target_resource == null:
		push_warning("DialogueTriggerManager: Trigger '%s' has no DialogueResource assigned." % trigger.get_effective_id())
		return

	var effective_id : String = trigger.get_effective_id()
	if trigger.one_shot:
		_completed_triggers[effective_id] = true

	_queue.append(QueuedDialogue.new(target_resource, trigger.start_cue, maxf(0.0, trigger.delay_seconds), effective_id))
	trigger_fired.emit(effective_id, trigger)
	_process_queue()


func _process_queue() -> void:
	if _is_playing_dialogue or _queue.is_empty():
		return

	_is_playing_dialogue = true
	var generation : int = _queue_generation

	while not _queue.is_empty() and is_inside_tree() and _queue_generation == generation:
		var next_entry : QueuedDialogue = _queue.pop_front()
		if next_entry.delay_seconds > 0.0:
			await get_tree().create_timer(next_entry.delay_seconds).timeout
			if not is_inside_tree() or _queue_generation != generation:
				return

		var balloon : Node = _spawn_balloon(next_entry.resource, next_entry.cue)
		if is_instance_valid(balloon):
			_active_balloon = balloon
			if _active_balloon.is_inside_tree():
				await _active_balloon.tree_exited
			else:
				await get_tree().process_frame
				if is_instance_valid(_active_balloon) and _active_balloon.is_inside_tree():
					await _active_balloon.tree_exited
			if _queue_generation != generation:
				return
			_active_balloon = null

	if _queue_generation == generation:
		_is_playing_dialogue = false
		dialogue_queue_finished.emit()


func _spawn_balloon(resource : DialogueResource, cue : String) -> Node:
	var dm : Node = _get_dialogue_manager()
	if dm == null:
		push_error("DialogueTriggerManager: DialogueManager singleton not found.")
		return null

	var extra_states : Array = [self]
	if not characters.is_empty():
		extra_states.append(characters)
	if goal_tracker != null:
		extra_states.append(goal_tracker)

	if custom_balloon_scene != null:
		return dm.call("show_dialogue_balloon_scene", custom_balloon_scene, resource, cue, extra_states) as Node
	return dm.call("show_dialogue_balloon", resource, cue, extra_states) as Node


func _get_dialogue_manager() -> Node:
	if Engine.has_singleton("DialogueManager"):
		return Engine.get_singleton("DialogueManager") as Node
	if is_inside_tree():
		return get_node_or_null("/root/DialogueManager")
	return null


func _cancel_active_and_queued_dialogue() -> void:
	_queue_generation += 1
	_queue.clear()
	_is_playing_dialogue = false
	if is_instance_valid(_active_balloon):
		_active_balloon.queue_free()
		_active_balloon = null

#endregion


#region Event Handlers

func _on_goal_completed(goal_index : int, goal : GoalRequirement) -> void:
	if not _is_ready_for_events:
		return
	for trigger : DialogueTrigger in triggers:
		if not _can_evaluate_trigger(trigger, DialogueTrigger.EventType.GOAL_COMPLETED):
			continue
		if trigger.matches_goal_completed(goal_index, goal):
			_activate_trigger(trigger)


func _on_all_goals_completed() -> void:
	if not _is_ready_for_events:
		return
	for trigger : DialogueTrigger in triggers:
		if not _can_evaluate_trigger(trigger, DialogueTrigger.EventType.ALL_GOALS_COMPLETED):
			continue
		_activate_trigger(trigger)


func _on_player_tile_placed(tile : TileManager.Tile, _cell_coords : Vector2i) -> void:
	if not _is_ready_for_events:
		return
	for trigger : DialogueTrigger in triggers:
		if not _can_evaluate_trigger(trigger, DialogueTrigger.EventType.TILE_PLACED):
			continue
		if trigger.matches_tile(tile):
			_activate_trigger(trigger)


func _on_player_tile_removed(tile : TileManager.Tile, _cell_coords : Vector2i) -> void:
	if not _is_ready_for_events:
		return
	for trigger : DialogueTrigger in triggers:
		if not _can_evaluate_trigger(trigger, DialogueTrigger.EventType.TILE_REMOVED):
			continue
		if trigger.matches_tile(tile):
			_activate_trigger(trigger)


func _on_goal_item_submitted(item_text : String) -> void:
	if not _is_ready_for_events:
		return
	for trigger : DialogueTrigger in triggers:
		if not _can_evaluate_trigger(trigger, DialogueTrigger.EventType.ITEM_SUBMITTED):
			continue
		if trigger.matches_item_submitted(item_text):
			_activate_trigger(trigger)


func _on_points_changed(new_points : int) -> void:
	if not _is_ready_for_events:
		return
	for trigger : DialogueTrigger in triggers:
		if not _can_evaluate_trigger(trigger, DialogueTrigger.EventType.POINTS_REACHED):
			continue
		if trigger.matches_points(new_points):
			_activate_trigger(trigger)


func _on_save_cleared(_slot_name : String) -> void:
	if _is_ready_for_events and is_inside_tree():
		_evaluate_game_start.call_deferred()

#endregion


#region Save Integration

func reset_save_state() -> void:
	_cancel_active_and_queued_dialogue()
	_completed_triggers.clear()


func save_data() -> Dictionary:
	var completed_ids : Array[String] = []
	for id : String in _completed_triggers.keys():
		completed_ids.append(id)
	return {
		"completed_triggers": completed_ids,
	}


func load_data(data : Dictionary) -> void:
	_cancel_active_and_queued_dialogue()
	_completed_triggers.clear()
	var raw_completed : Variant = data.get("completed_triggers", [])
	if raw_completed is Array:
		for item : Variant in raw_completed:
			_completed_triggers[String(item)] = true

#endregion
