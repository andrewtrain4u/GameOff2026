extends Control
class_name SettingsMenu

## Reusable Settings Menu overlay managing Audio, Display, and Gameplay settings via SettingsManager.

signal closed

const SettingsManagerScript := preload("res://save_system/settings_manager.gd")

const AUTOSAVE_INTERVALS : Array[Dictionary] = [
	{"label": "15 Seconds", "seconds": 15.0},
	{"label": "30 Seconds", "seconds": 30.0},
	{"label": "1 Minute", "seconds": 60.0},
	{"label": "2 Minutes", "seconds": 120.0},
	{"label": "5 Minutes", "seconds": 300.0},
]

@export var show_backdrop : bool = true
@export var backdrop : Control

@export_group("Audio")
@export var master_slider : HSlider
@export var master_value_label : Label
@export var music_slider : HSlider
@export var music_value_label : Label
@export var sfx_slider : HSlider
@export var sfx_value_label : Label

@export_group("Display")
@export var fullscreen_check : CheckButton
@export var vsync_check : CheckButton

@export_group("Gameplay")
@export var autosave_check : CheckButton

@export_group("Actions")
@export var reset_defaults_button : Button
@export var back_button : Button

var _is_syncing : bool = false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if backdrop != null:
		backdrop.visible = show_backdrop

	_connect_controls()
	refresh_from_settings()
	SettingsManagerScript.get_instance().call("set_setting", "gameplay", "autosave_interval_seconds", 60)
	
	var settings_mgr : Node = SettingsManagerScript.get_instance()
	if settings_mgr != null and not settings_mgr.is_connected("settings_loaded", _on_settings_loaded):
		settings_mgr.connect("settings_loaded", _on_settings_loaded)

func _unhandled_input(event : InputEvent) -> void:
	if not visible or not event.is_action_pressed("ui_cancel") or event.is_echo():
		return
	close()
	get_viewport().set_input_as_handled()

func open() -> void:
	if backdrop != null:
		backdrop.visible = show_backdrop
	refresh_from_settings()
	visible = true
	if back_button != null:
		back_button.grab_focus()

func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()

func refresh_from_settings() -> void:
	var settings_mgr : Node = SettingsManagerScript.get_instance()
	if settings_mgr == null:
		return

	_is_syncing = true

	var master_vol : float = clampf(float(settings_mgr.call("get_setting", "audio", "master_volume", 1.0)), 0.0, 1.0)
	var music_vol : float = clampf(float(settings_mgr.call("get_setting", "audio", "music_volume", 1.0)), 0.0, 1.0)
	var sfx_vol : float = clampf(float(settings_mgr.call("get_setting", "audio", "sfx_volume", 1.0)), 0.0, 1.0)

	if master_slider != null:
		master_slider.set_value_no_signal(master_vol)
	_update_volume_label(master_value_label, master_vol)

	if music_slider != null:
		music_slider.set_value_no_signal(music_vol)
	_update_volume_label(music_value_label, music_vol)

	if sfx_slider != null:
		sfx_slider.set_value_no_signal(sfx_vol)
	_update_volume_label(sfx_value_label, sfx_vol)

	var is_fullscreen : bool = bool(settings_mgr.call("get_setting", "display", "fullscreen", false))
	var is_vsync : bool = bool(settings_mgr.call("get_setting", "display", "vsync", true))
	if fullscreen_check != null:
		fullscreen_check.set_pressed_no_signal(is_fullscreen)
	if vsync_check != null:
		vsync_check.set_pressed_no_signal(is_vsync)

	var is_autosave : bool = bool(settings_mgr.call("get_setting", "gameplay", "autosave_enabled", false))
	var interval_sec : float = float(settings_mgr.call("get_setting", "gameplay", "autosave_interval_seconds", 60.0))
	if autosave_check != null:
		autosave_check.set_pressed_no_signal(is_autosave)
	
	_is_syncing = false

func _find_closest_interval_index(target_seconds : float) -> int:
	var best_idx : int = 0
	var best_diff : float = INF
	for i : int in range(AUTOSAVE_INTERVALS.size()):
		var diff : float = absf(float(AUTOSAVE_INTERVALS[i]["seconds"]) - target_seconds)
		if diff < best_diff:
			best_diff = diff
			best_idx = i
	return best_idx

func _connect_controls() -> void:
	if master_slider != null:
		master_slider.value_changed.connect(_on_master_volume_changed)
	if music_slider != null:
		music_slider.value_changed.connect(_on_music_volume_changed)
	if sfx_slider != null:
		sfx_slider.value_changed.connect(_on_sfx_volume_changed)
	if fullscreen_check != null:
		fullscreen_check.toggled.connect(_on_fullscreen_toggled)
	if vsync_check != null:
		vsync_check.toggled.connect(_on_vsync_toggled)
	if autosave_check != null:
		autosave_check.toggled.connect(_on_autosave_toggled)
	if reset_defaults_button != null:
		reset_defaults_button.pressed.connect(_on_reset_defaults_pressed)
	if back_button != null:
		back_button.pressed.connect(close)

func _update_volume_label(label : Label, linear_value : float) -> void:
	if label != null:
		label.text = "%d%%" % roundi(linear_value * 100.0)

func _on_master_volume_changed(value : float) -> void:
	_update_volume_label(master_value_label, value)
	if _is_syncing:
		return
	SettingsManagerScript.get_instance().call("set_setting", "audio", "master_volume", value)

func _on_music_volume_changed(value : float) -> void:
	_update_volume_label(music_value_label, value)
	if _is_syncing:
		return
	SettingsManagerScript.get_instance().call("set_setting", "audio", "music_volume", value)

func _on_sfx_volume_changed(value : float) -> void:
	_update_volume_label(sfx_value_label, value)
	if _is_syncing:
		return
	SettingsManagerScript.get_instance().call("set_setting", "audio", "sfx_volume", value)

func _on_fullscreen_toggled(toggled_on : bool) -> void:
	if _is_syncing:
		return
	SettingsManagerScript.get_instance().call("set_setting", "display", "fullscreen", toggled_on)

func _on_vsync_toggled(toggled_on : bool) -> void:
	if _is_syncing:
		return
	SettingsManagerScript.get_instance().call("set_setting", "display", "vsync", toggled_on)

func _on_autosave_toggled(toggled_on : bool) -> void:
	if _is_syncing:
		return
	SettingsManagerScript.get_instance().call("set_setting", "gameplay", "autosave_enabled", toggled_on)

func _on_reset_defaults_pressed() -> void:
	SettingsManagerScript.get_instance().call("reset_to_defaults", true)
	refresh_from_settings()

func _on_settings_loaded() -> void:
	refresh_from_settings()
