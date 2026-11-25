extends CanvasLayer
class_name DialogueBalloon

## Bottom-centered Dialogue Manager balloon supporting multiple characters and persistent expressions.

## The dialogue resource to play when auto-starting or calling `start()` without arguments.
@export var dialogue_resource : DialogueResource

## Cue title to start from when running as a scene node.
@export var start_from_cue : String = ""

## Automatically start the dialogue on `_ready()`.
@export var auto_start : bool = false

## Block unhandled game input while the dialogue balloon is visible.
@export var will_block_other_input : bool = true

## Input action used to advance dialogue.
@export var next_action : StringName = &"ui_accept"

## Input action used to skip typing animation.
@export var skip_action : StringName = &"ui_cancel"

## Registered characters and their expression portraits.
@export var characters : Array[DialogueCharacter] = []

## Temporary game states exposed to Dialogue Manager.
var temporary_game_states : Array = []

## Whether the balloon is waiting for player input to advance.
var is_waiting_for_input : bool = false

## Whether a non-inline mutation is hiding the balloon.
var will_hide_balloon : bool = false

## Ephemeral dictionary accessible from dialogue lines.
var locals : Dictionary = {}

## Cooldown timer before hiding the balloon during long mutations.
var mutation_cooldown : Timer = Timer.new()

var _locale : String = TranslationServer.get_locale()
var _character_map : Dictionary[String, DialogueCharacter] = {}
var _current_expressions : Dictionary[String, String] = {}

## The active dialogue line.
var dialogue_line : DialogueLine:
	set(value):
		if value:
			dialogue_line = value
			apply_dialogue_line()
		else:
			if owner == null:
				queue_free()
			else:
				hide()
	get:
		return dialogue_line

@onready var balloon : Control = %Balloon
@onready var character_label : RichTextLabel = %CharacterLabel
@onready var dialogue_label : DialogueLabel = %DialogueLabel
@onready var character_portrait : TextureRect = %CharacterPortrait
@onready var responses_menu : DialogueResponsesMenu = %ResponsesMenu
@onready var progress : Polygon2D = %Progress
@onready var audio_stream_player : AudioStreamPlayer = %AudioStreamPlayer


func _ready() -> void:
	balloon.hide()
	_rebuild_character_map()

	if Engine.has_singleton("DialogueManager"):
		Engine.get_singleton("DialogueManager").mutated.connect(_on_mutated)
	elif has_node("/root/DialogueManager"):
		get_node("/root/DialogueManager").mutated.connect(_on_mutated)

	if responses_menu.next_action.is_empty():
		responses_menu.next_action = next_action

	mutation_cooldown.one_shot = true
	mutation_cooldown.timeout.connect(_on_mutation_cooldown_timeout)
	add_child(mutation_cooldown)

	if auto_start:
		if not is_instance_valid(dialogue_resource):
			assert(false, DMConstants.get_error_message(DMConstants.ERR_MISSING_RESOURCE_FOR_AUTOSTART))
		start()


func _process(_delta : float) -> void:
	if is_instance_valid(dialogue_line):
		progress.visible = (
			not dialogue_label.is_typing
			and dialogue_line.responses.size() == 0
			and not dialogue_line.has_tag("voice")
		)


func _unhandled_input(_event : InputEvent) -> void:
	if visible and balloon.visible and will_block_other_input:
		get_viewport().set_input_as_handled()


func _notification(what : int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _locale != TranslationServer.get_locale() and is_instance_valid(dialogue_label):
		_locale = TranslationServer.get_locale()
		if is_instance_valid(dialogue_line):
			var visible_ratio : float = dialogue_label.visible_ratio
			await dialogue_line.refresh()
			if visible_ratio < 1.0:
				dialogue_label.skip_typing()


## Starts a dialogue conversation.
func start(with_dialogue_resource : DialogueResource = null, cue : String = "", extra_game_states : Array = []) -> void:
	_rebuild_character_map()
	_extract_extra_characters(extra_game_states)
	_current_expressions.clear()

	temporary_game_states = [self] + extra_game_states
	is_waiting_for_input = false

	if is_instance_valid(with_dialogue_resource):
		dialogue_resource = with_dialogue_resource
	if not cue.is_empty():
		start_from_cue = cue

	dialogue_line = await dialogue_resource.get_next_dialogue_line(start_from_cue, temporary_game_states)
	show()


## Applies a new `DialogueLine` to the balloon UI.
func apply_dialogue_line() -> void:
	mutation_cooldown.stop()

	progress.hide()
	is_waiting_for_input = false
	balloon.focus_mode = Control.FOCUS_ALL
	balloon.grab_focus()

	_apply_character_and_portrait(dialogue_line)

	dialogue_label.hide()
	dialogue_label.dialogue_line = dialogue_line

	responses_menu.hide()
	responses_menu.responses = dialogue_line.responses

	balloon.show()
	will_hide_balloon = false

	dialogue_label.show()
	if not dialogue_line.text.is_empty():
		dialogue_label.type_out()
		await dialogue_label.finished_typing

	if dialogue_line.has_tag("voice"):
		audio_stream_player.stream = load(dialogue_line.get_tag_value("voice"))
		audio_stream_player.play()
		await audio_stream_player.finished
		next(dialogue_line.next_id)
	elif dialogue_line.responses.size() > 0:
		balloon.focus_mode = Control.FOCUS_NONE
		responses_menu.show()
		responses_menu.focus_first_item()
	elif dialogue_line.time != "":
		var time : float = dialogue_line.text.length() * 0.02 if dialogue_line.time == "auto" else dialogue_line.time.to_float()
		await get_tree().create_timer(time).timeout
		next(dialogue_line.next_id)
	else:
		is_waiting_for_input = true
		balloon.focus_mode = Control.FOCUS_ALL
		balloon.grab_focus()


## Advances to the next dialogue line by ID.
func next(next_id : String) -> void:
	dialogue_line = await dialogue_resource.get_next_dialogue_line(next_id, temporary_game_states)


#region Character & Expression API

## Registers or replaces a `DialogueCharacter` at runtime.
func register_character(character : DialogueCharacter) -> void:
	if character == null or character.character_id.is_empty():
		return
	if not characters.has(character):
		characters.append(character)
	_character_map[character.character_id.to_lower()] = character


## Looks up a registered `DialogueCharacter` by name (case-insensitive).
func get_character(character_name : String) -> DialogueCharacter:
	if character_name.is_empty():
		return null
	return _character_map.get(character_name.to_lower())


## Sets and persists the expression for `character_name` (defaults to the current speaker).
## Can be called from `.dialogue` files via `do set_expression("happy")`.
func set_expression(expression_name : String, character_name : String = "") -> void:
	var target_name : String = character_name
	if target_name.is_empty() and is_instance_valid(dialogue_line):
		target_name = dialogue_line.character
	if target_name.is_empty():
		return

	var key : String = _get_character_key(target_name)
	_current_expressions[key] = expression_name

	if is_instance_valid(dialogue_line) and _get_character_key(dialogue_line.character) == key:
		_refresh_portrait_for_speaker(dialogue_line.character)


## Returns the active expression name for `character_name` (defaults to the current speaker).
func get_expression(character_name : String = "") -> String:
	var target_name : String = character_name
	if target_name.is_empty() and is_instance_valid(dialogue_line):
		target_name = dialogue_line.character
	if target_name.is_empty():
		return ""

	var key : String = _get_character_key(target_name)
	if _current_expressions.has(key):
		return _current_expressions[key]

	var character_data : DialogueCharacter = get_character(target_name)
	return character_data.default_expression if character_data != null else "default"


## Resets `character_name` (or the current speaker) back to their `default_expression`.
func reset_expression(character_name : String = "") -> void:
	var target_name : String = character_name
	if target_name.is_empty() and is_instance_valid(dialogue_line):
		target_name = dialogue_line.character
	if target_name.is_empty():
		return

	var character_data : DialogueCharacter = get_character(target_name)
	var default_expr : String = character_data.default_expression if character_data != null else "default"
	set_expression(default_expr, target_name)


func _rebuild_character_map() -> void:
	_character_map.clear()
	for character : DialogueCharacter in characters:
		if character != null and not character.character_id.is_empty():
			_character_map[character.character_id.to_lower()] = character


func _extract_extra_characters(extra_states : Array) -> void:
	for state : Variant in extra_states:
		if state is DialogueCharacter:
			register_character(state)
		elif state is Array:
			for item : Variant in state:
				if item is DialogueCharacter:
					register_character(item)


func _get_character_key(speaker : String) -> String:
	var character_data : DialogueCharacter = get_character(speaker)
	if character_data != null:
		return character_data.character_id.to_lower()
	return speaker.to_lower()


func _apply_character_and_portrait(line : DialogueLine) -> void:
	var speaker : String = line.character
	if speaker.is_empty():
		character_label.visible = false
		character_label.text = ""
		character_portrait.texture = null
		character_portrait.visible = false
		return

	var character_data : DialogueCharacter = get_character(speaker)
	var display_text : String = character_data.get_display_name() if character_data != null else speaker
	character_label.visible = true
	character_label.text = tr(display_text, "dialogue")

	var key : String = _get_character_key(speaker)
	var tagged_expression : String = _extract_expression_from_tags(line, character_data)
	if not tagged_expression.is_empty():
		_current_expressions[key] = tagged_expression
	elif not _current_expressions.has(key):
		_current_expressions[key] = character_data.default_expression if character_data != null else "default"

	_refresh_portrait_for_speaker(speaker)


func _extract_expression_from_tags(line : DialogueLine, character_data : DialogueCharacter) -> String:
	if line.has_tag("expression"):
		return line.get_tag_value("expression")
	if line.has_tag("mood"):
		return line.get_tag_value("mood")

	if character_data != null:
		for tag : String in line.tags:
			if "=" not in tag and character_data.has_expression(tag):
				return tag

	return ""


func _refresh_portrait_for_speaker(speaker : String) -> void:
	var character_data : DialogueCharacter = get_character(speaker)
	if character_data == null:
		character_portrait.texture = null
		character_portrait.visible = false
		return

	var key : String = _get_character_key(speaker)
	var active_expression : String = _current_expressions.get(key, character_data.default_expression)
	var portrait_texture : Texture2D = character_data.get_expression_texture(active_expression)
	character_portrait.texture = portrait_texture
	character_portrait.visible = portrait_texture != null

#endregion


#region Signals

func _on_mutation_cooldown_timeout() -> void:
	if will_hide_balloon:
		will_hide_balloon = false
		balloon.hide()


func _on_mutated(mutation : Dictionary) -> void:
	if not mutation.is_inline:
		is_waiting_for_input = false
		will_hide_balloon = true
		mutation_cooldown.start(0.1)


func _on_balloon_gui_input(event : InputEvent) -> void:
	if dialogue_label.is_typing:
		var mouse_was_clicked : bool = event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.is_pressed()
		var skip_button_was_pressed : bool = event.is_action_pressed(skip_action)
		if mouse_was_clicked or skip_button_was_pressed:
			get_viewport().set_input_as_handled()
			dialogue_label.skip_typing()
			return

	if not is_waiting_for_input:
		return
	if dialogue_line.responses.size() > 0:
		return

	get_viewport().set_input_as_handled()

	if event is InputEventMouseButton and event.is_pressed() and event.button_index == MOUSE_BUTTON_LEFT:
		next(dialogue_line.next_id)
	elif event.is_action_pressed(next_action) and get_viewport().gui_get_focus_owner() == balloon:
		next(dialogue_line.next_id)


func _on_responses_menu_response_selected(response : DialogueResponse) -> void:
	next(response.next_id)

#endregion
