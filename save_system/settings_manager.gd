extends Node

## Singleton manager for device-wide settings stored in user://settings.cfg.

signal settings_loaded
signal settings_saved
signal setting_changed(section : String, key : String, value : Variant)

const SETTINGS_PATH : String = "user://settings.cfg"

static var _instance : Node = null

var _config : ConfigFile = ConfigFile.new()
var _is_initialized : bool = false

const DEFAULT_SETTINGS : Dictionary = {
	"audio": {
		"master_volume": 1.0,
		"music_volume": 1.0,
		"sfx_volume": 1.0,
	},
	"display": {
		"fullscreen": false,
		"vsync": true,
	},
	"gameplay": {
		"autosave_enabled": false,
		"autosave_interval_seconds": 60.0,
	},
}

static func get_instance() -> Node:
	if _instance == null:
		var script_res : GDScript = load("res://save_system/settings_manager.gd") as GDScript
		var inst : Node = script_res.new() as Node
		inst.name = "SettingsManagerAutoload"
		_instance = inst
		inst.call("_initialize")
		var main_loop : MainLoop = Engine.get_main_loop()
		if main_loop is SceneTree:
			(main_loop as SceneTree).root.add_child.call_deferred(inst)
	return _instance

func _enter_tree() -> void:
	if _instance == null:
		_instance = self
	elif _instance != self:
		queue_free()

func _ready() -> void:
	if _instance == self:
		_initialize()

func _initialize() -> void:
	if _is_initialized:
		return
	_is_initialized = true
	_ensure_audio_buses()
	load_settings()

func _ensure_audio_buses() -> void:
	for bus_name : String in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			var new_idx : int = AudioServer.bus_count
			AudioServer.add_bus(new_idx)
			AudioServer.set_bus_name(new_idx, bus_name)
			AudioServer.set_bus_send(new_idx, &"Master")

func load_settings() -> Error:
	_config.clear()
	var err : Error = _config.load(SETTINGS_PATH)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		push_warning("SettingsManager: Failed to load %s (Error %d). Using defaults." % [SETTINGS_PATH, err])

	# Populate any missing defaults
	for section : String in DEFAULT_SETTINGS.keys():
		var section_dict : Dictionary = DEFAULT_SETTINGS[section]
		for key : String in section_dict.keys():
			if not _config.has_section_key(section, key):
				_config.set_value(section, key, section_dict[key])

	apply_all_settings()
	if err == ERR_FILE_NOT_FOUND:
		save_settings()
	settings_loaded.emit()
	return OK

func save_settings() -> Error:
	var err : Error = _config.save(SETTINGS_PATH)
	if err != OK:
		push_error("SettingsManager: Failed to save %s (Error %d)." % [SETTINGS_PATH, err])
		return err
	settings_saved.emit()
	return OK

func get_setting(section : String, key : String, default_value : Variant = null) -> Variant:
	var fallback : Variant = default_value
	if fallback == null and DEFAULT_SETTINGS.has(section):
		fallback = DEFAULT_SETTINGS[section].get(key, null)
	return _config.get_value(section, key, fallback)

func set_setting(section : String, key : String, value : Variant, save_immediately : bool = true) -> void:
	_config.set_value(section, key, value)
	_apply_setting(section, key, value)
	setting_changed.emit(section, key, value)
	if save_immediately:
		save_settings()

func reset_to_defaults(save_immediately : bool = true) -> void:
	_config.clear()
	for section : String in DEFAULT_SETTINGS.keys():
		var section_dict : Dictionary = DEFAULT_SETTINGS[section]
		for key : String in section_dict.keys():
			var default_val : Variant = section_dict[key]
			_config.set_value(section, key, default_val)
			_apply_setting(section, key, default_val)
			setting_changed.emit(section, key, default_val)
	if save_immediately:
		save_settings()
	settings_loaded.emit()

func apply_all_settings() -> void:
	for section : String in _config.get_sections():
		for key : String in _config.get_section_keys(section):
			_apply_setting(section, key, _config.get_value(section, key))

func _apply_setting(section : String, key : String, value : Variant) -> void:
	match section:
		"audio":
			var bus_name : String = ""
			match key:
				"master_volume":
					bus_name = "Master"
				"music_volume":
					bus_name = "Music"
				"sfx_volume":
					bus_name = "SFX"
			if not bus_name.is_empty():
				_ensure_audio_buses()
				var bus_idx : int = AudioServer.get_bus_index(bus_name)
				if bus_idx != -1:
					var linear_vol : float = clampf(float(value), 0.0, 1.0)
					AudioServer.set_bus_volume_db(bus_idx, linear_to_db(linear_vol))
					AudioServer.set_bus_mute(bus_idx, is_zero_approx(linear_vol))
		"display":
			match key:
				"fullscreen":
					var target_mode : DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN if bool(value) else DisplayServer.WINDOW_MODE_WINDOWED
					if DisplayServer.window_get_mode() != target_mode:
						DisplayServer.window_set_mode(target_mode)
				"vsync":
					var vsync_mode : DisplayServer.VSyncMode = DisplayServer.VSYNC_ENABLED if bool(value) else DisplayServer.VSYNC_DISABLED
					DisplayServer.window_set_vsync_mode(vsync_mode)
