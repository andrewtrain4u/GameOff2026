extends Control
class_name MainMenu

## Main menu controller handling Continue, New Game (with overwrite confirmation), Settings, and Quit.

const SaveManagerScript := preload("res://save_system/save_manager.gd")

@export var continue_button : Button
@export var new_game_button : Button
@export var settings_button : Button
@export var quit_button : Button
@export var confirm_overlay : Control
@export var confirm_yes_button : Button
@export var confirm_cancel_button : Button
@export var settings_menu : SettingsMenu
@export_file("*.tscn") var game_scene_path : String = "res://main.tscn"

func _ready() -> void:
	if confirm_overlay != null:
		confirm_overlay.visible = false
	if settings_menu != null:
		settings_menu.visible = false
		settings_menu.closed.connect(_on_settings_closed)

	if continue_button != null:
		continue_button.pressed.connect(_on_continue_pressed)
	if new_game_button != null:
		new_game_button.pressed.connect(_on_new_game_pressed)
	if settings_button != null:
		settings_button.pressed.connect(_on_settings_pressed)
	if quit_button != null:
		quit_button.pressed.connect(_on_quit_pressed)
		if OS.has_feature("web"):
			quit_button.visible = false

	if confirm_yes_button != null:
		confirm_yes_button.pressed.connect(_on_confirm_new_game_pressed)
	if confirm_cancel_button != null:
		confirm_cancel_button.pressed.connect(_on_cancel_new_game_pressed)

	_refresh_menu_state()

func _unhandled_input(event : InputEvent) -> void:
	if settings_menu != null and settings_menu.visible:
		return
	if confirm_overlay != null and confirm_overlay.visible and event.is_action_pressed("ui_cancel"):
		_on_cancel_new_game_pressed()
		get_viewport().set_input_as_handled()

func _refresh_menu_state() -> void:
	var save_mgr : Node = SaveManagerScript.get_instance()
	var save_exists : bool = bool(save_mgr.call("has_save", SaveManagerScript.DEFAULT_SLOT))

	if continue_button != null:
		continue_button.disabled = not save_exists
		if save_exists:
			continue_button.grab_focus()
		elif new_game_button != null:
			new_game_button.grab_focus()
	elif new_game_button != null:
		new_game_button.grab_focus()

func _on_continue_pressed() -> void:
	var save_mgr : Node = SaveManagerScript.get_instance()
	save_mgr.call("continue_game", SaveManagerScript.DEFAULT_SLOT, game_scene_path)

func _on_new_game_pressed() -> void:
	var save_mgr : Node = SaveManagerScript.get_instance()
	var save_exists : bool = bool(save_mgr.call("has_save", SaveManagerScript.DEFAULT_SLOT))
	if save_exists and confirm_overlay != null:
		confirm_overlay.visible = true
		if confirm_cancel_button != null:
			confirm_cancel_button.grab_focus()
		return

	_start_new_game()

func _on_confirm_new_game_pressed() -> void:
	if confirm_overlay != null:
		confirm_overlay.visible = false
	_start_new_game()

func _on_cancel_new_game_pressed() -> void:
	if confirm_overlay != null:
		confirm_overlay.visible = false
	if new_game_button != null:
		new_game_button.grab_focus()

func _start_new_game() -> void:
	var save_mgr : Node = SaveManagerScript.get_instance()
	save_mgr.call("start_new_game", SaveManagerScript.DEFAULT_SLOT, game_scene_path)

func _on_settings_pressed() -> void:
	if settings_menu != null:
		settings_menu.open()

func _on_settings_closed() -> void:
	if settings_button != null:
		settings_button.grab_focus()

func _on_quit_pressed() -> void:
	get_tree().quit()
