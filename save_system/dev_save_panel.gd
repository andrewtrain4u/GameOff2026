extends PanelContainer
class_name DevSavePanel

## Temporary developer UI panel for saving, loading, clearing saves, switching slots, and testing autosave.

const SaveManagerScript := preload("res://save_system/save_manager.gd")
const SettingsManagerScript := preload("res://save_system/settings_manager.gd")

@export var slot_selector : OptionButton
@export var save_button : Button
@export var load_button : Button
@export var clear_button : Button
@export var autosave_check : CheckBox
@export var status_label : Label

const DEV_SLOTS : Array[String] = ["slot_1", "slot_2", "slot_3"]

var _status_timer : float = 0.0

func _ready() -> void:
	var save_mgr : Node = SaveManagerScript.get_instance()
	var settings_mgr : Node = SettingsManagerScript.get_instance()
	var current_slot : String = String(save_mgr.get("active_slot"))

	if slot_selector != null:
		slot_selector.clear()
		for i : int in range(DEV_SLOTS.size()):
			slot_selector.add_item("Slot %d" % (i + 1), i)
		var active_idx : int = DEV_SLOTS.find(current_slot)
		slot_selector.selected = active_idx if active_idx != -1 else 0
		slot_selector.item_selected.connect(_on_slot_selected)

	if save_button != null:
		save_button.pressed.connect(_on_save_pressed)
	if load_button != null:
		load_button.pressed.connect(_on_load_pressed)
	if clear_button != null:
		clear_button.pressed.connect(_on_clear_pressed)
	if autosave_check != null:
		autosave_check.button_pressed = bool(save_mgr.get("autosave_enabled"))
		autosave_check.text = "Autosave (%ds)" % int(float(save_mgr.get("autosave_interval_seconds")))
		autosave_check.toggled.connect(_on_autosave_toggled)

	save_mgr.connect("game_saved", _on_game_saved)
	save_mgr.connect("game_loaded", _on_game_loaded)
	save_mgr.connect("save_cleared", _on_save_cleared)
	save_mgr.connect("save_failed", _on_save_failed)
	if settings_mgr != null and not settings_mgr.is_connected("setting_changed", _on_setting_changed):
		settings_mgr.connect("setting_changed", _on_setting_changed)

	_refresh_button_states()

func _process(delta : float) -> void:
	if _status_timer > 0.0:
		_status_timer -= delta
		if _status_timer <= 0.0 and status_label != null:
			status_label.text = ""

func _get_selected_slot() -> String:
	if slot_selector != null and slot_selector.selected >= 0 and slot_selector.selected < DEV_SLOTS.size():
		return DEV_SLOTS[slot_selector.selected]
	return String(SaveManagerScript.get_instance().get("active_slot"))

func _refresh_button_states() -> void:
	var save_mgr : Node = SaveManagerScript.get_instance()
	var slot : String = _get_selected_slot()
	var exists : bool = bool(save_mgr.call("has_save", slot))
	if load_button != null:
		load_button.disabled = not exists

func _show_status(message : String) -> void:
	if status_label != null:
		status_label.text = message
		_status_timer = 3.0

func _on_slot_selected(_index : int) -> void:
	var save_mgr : Node = SaveManagerScript.get_instance()
	var slot : String = _get_selected_slot()
	save_mgr.set("active_slot", slot)
	_refresh_button_states()
	_show_status("Active: %s" % slot)

func _on_save_pressed() -> void:
	SaveManagerScript.get_instance().call("save_game", _get_selected_slot())

func _on_load_pressed() -> void:
	var slot : String = _get_selected_slot()
	var err : int = int(SaveManagerScript.get_instance().call("load_game", slot))
	if err == ERR_FILE_NOT_FOUND:
		_show_status("No save in %s" % slot)
	_refresh_button_states()

func _on_clear_pressed() -> void:
	SaveManagerScript.get_instance().call("clear_save", _get_selected_slot(), true)

func _on_autosave_toggled(toggled_on : bool) -> void:
	SettingsManagerScript.get_instance().call("set_setting", "gameplay", "autosave_enabled", toggled_on)
	_show_status("Autosave: %s" % ("ON" if toggled_on else "OFF"))

func _on_setting_changed(section : String, key : String, value : Variant) -> void:
	if section != "gameplay" or autosave_check == null:
		return
	if key == "autosave_enabled":
		autosave_check.set_pressed_no_signal(bool(value))
	elif key == "autosave_interval_seconds":
		autosave_check.text = "Autosave (%ds)" % int(float(value))

func _on_game_saved(slot_name : String) -> void:
	_refresh_button_states()
	_show_status("Saved %s" % slot_name)

func _on_game_loaded(slot_name : String) -> void:
	_refresh_button_states()
	_show_status("Loaded %s" % slot_name)

func _on_save_cleared(slot_name : String) -> void:
	_refresh_button_states()
	_show_status("Cleared %s" % slot_name)

func _on_save_failed(slot_name : String, err : Error) -> void:
	_show_status("Save failed (%s: %d)" % [slot_name, err])
