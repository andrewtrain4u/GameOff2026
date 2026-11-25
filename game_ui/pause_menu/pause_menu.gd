extends Control
class_name PauseMenu

## In-game pause menu controller providing Resume, Settings, Save & Main Menu, and Quit.

const SaveManagerScript := preload("res://save_system/save_manager.gd")

@export var menu_button : Button
@export var pause_overlay : Control
@export var pause_panel : Control
@export var resume_button : Button
@export var settings_button : Button
@export var main_menu_button : Button
@export var quit_button : Button
@export var settings_menu : SettingsMenu
@export var tile_manager : TileManager
@export var selection_manager : SelectionManager
@export_file("*.tscn") var main_menu_scene_path : String = "res://game_ui/main_menu/MainMenu.tscn"

var is_paused : bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	if pause_overlay != null:
		pause_overlay.visible = false
	if settings_menu != null:
		settings_menu.visible = false
		settings_menu.closed.connect(_on_settings_closed)

	if menu_button != null:
		menu_button.focus_mode = Control.FOCUS_NONE
		menu_button.pressed.connect(pause_game)
	if resume_button != null:
		resume_button.pressed.connect(resume_game)
	if settings_button != null:
		settings_button.pressed.connect(_on_settings_pressed)
	if main_menu_button != null:
		main_menu_button.pressed.connect(_on_main_menu_pressed)
	if quit_button != null:
		quit_button.pressed.connect(_on_quit_pressed)
		if OS.has_feature("web"):
			quit_button.visible = false

func _exit_tree() -> void:
	if is_paused:
		get_tree().paused = false

func _input(event : InputEvent) -> void:
	if is_paused or not event.is_action_pressed("ui_cancel") or event.is_echo():
		return

	var focus_owner : Control = get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit:
		focus_owner.release_focus()
		get_viewport().set_input_as_handled()

func _unhandled_input(event : InputEvent) -> void:
	if settings_menu != null and settings_menu.visible:
		return
	if not event.is_action_pressed("ui_cancel") or event.is_echo():
		return

	if is_paused:
		resume_game()
		get_viewport().set_input_as_handled()
		return

	# Clear active selection or placement tool first before opening the pause menu.
	var cleared_active_tool : bool = false
	if selection_manager != null and selection_manager.mode != SelectionManager.Mode.NONE:
		selection_manager.cancel()
		cleared_active_tool = true
	if tile_manager != null and tile_manager.active_tile != TileManager.Tile.AIR:
		tile_manager.active_tile = TileManager.Tile.AIR
		cleared_active_tool = true

	if cleared_active_tool:
		get_viewport().set_input_as_handled()
		return

	pause_game()
	get_viewport().set_input_as_handled()

func pause_game() -> void:
	if is_paused:
		return
	is_paused = true

	var focus_owner : Control = get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit:
		focus_owner.release_focus()

	if selection_manager != null and selection_manager.mode == SelectionManager.Mode.SELECTING:
		selection_manager.cancel()

	get_tree().paused = true
	if settings_menu != null:
		settings_menu.visible = false
	if pause_panel != null:
		pause_panel.visible = true
	if pause_overlay != null:
		pause_overlay.visible = true
	if menu_button != null:
		menu_button.visible = false
	if resume_button != null:
		resume_button.grab_focus()

func resume_game() -> void:
	if not is_paused:
		return
	is_paused = false
	get_tree().paused = false
	if settings_menu != null:
		settings_menu.visible = false
	if pause_panel != null:
		pause_panel.visible = true
	if pause_overlay != null:
		pause_overlay.visible = false
	if menu_button != null:
		menu_button.visible = true

func _clear_editor_state() -> void:
	if selection_manager != null:
		selection_manager.cancel()
	if tile_manager != null:
		tile_manager.active_tile = TileManager.Tile.AIR

func _on_settings_pressed() -> void:
	if settings_menu == null:
		return
	if pause_panel != null:
		pause_panel.visible = false
	settings_menu.open()

func _on_settings_closed() -> void:
	if not is_paused:
		return
	if pause_panel != null:
		pause_panel.visible = true
	if settings_button != null:
		settings_button.grab_focus()

func _on_main_menu_pressed() -> void:
	_clear_editor_state()
	is_paused = false
	var save_mgr : Node = SaveManagerScript.get_instance()
	save_mgr.call("return_to_main_menu", main_menu_scene_path, true)

func _on_quit_pressed() -> void:
	_clear_editor_state()
	is_paused = false
	var save_mgr : Node = SaveManagerScript.get_instance()
	save_mgr.call("save_game")
	get_tree().paused = false
	get_tree().quit()
