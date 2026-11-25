extends Node

## Singleton managing world save slots, JSON serialization, migrations, and autosaving.

signal game_saved(slot_name : String)
signal game_loaded(slot_name : String)
signal save_cleared(slot_name : String)
signal save_failed(slot_name : String, error : Error)

const SettingsManagerScript := preload("res://save_system/settings_manager.gd")

const SAVES_DIR : String = "user://saves"
const DEFAULT_SLOT : String = "slot_1"
const GAME_SCENE_PATH : String = "res://main.tscn"
const MAIN_MENU_SCENE_PATH : String = "res://game_ui/main_menu/MainMenu.tscn"
const CURRENT_SAVE_VERSION : int = 1

static var _instance : Node = null

class SaveSectionEntry extends RefCounted:
	var key : String
	var node : Object
	var priority : int

	func _init(p_key : String, p_node : Object, p_priority : int) -> void:
		key = p_key
		node = p_node
		priority = p_priority

var active_slot : String = DEFAULT_SLOT
var playtime_seconds : float = 0.0

## Toggleable autosave support (disabled by default during dev via SettingsManager, ready for release).
var autosave_enabled : bool = false:
	set(value):
		autosave_enabled = value
		_update_autosave_timer()

var autosave_interval_seconds : float = 60.0:
	set(value):
		autosave_interval_seconds = maxf(5.0, value)
		_update_autosave_timer()

var save_on_quit : bool = true

var _sections : Dictionary[String, SaveSectionEntry] = {}
var _pause_targets : Array[Node] = []
var _autosave_timer : Timer
var _is_initialized : bool = false
var _pending_load_slot : String = ""

static func get_instance() -> Node:
	if _instance == null:
		var script_res : GDScript = load("res://save_system/save_manager.gd") as GDScript
		var inst : Node = script_res.new() as Node
		inst.name = "SaveManagerAutoload"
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
		_update_autosave_timer()

func _initialize() -> void:
	if _is_initialized:
		return
	_is_initialized = true
	_ensure_saves_dir()
	_setup_autosave_timer()
	_sync_from_settings()
	var settings : Node = SettingsManagerScript.get_instance()
	if settings != null and not settings.is_connected("setting_changed", _on_setting_changed):
		settings.connect("setting_changed", _on_setting_changed)

func _process(delta : float) -> void:
	if not _sections.is_empty():
		playtime_seconds += delta

func _notification(what : int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if (autosave_enabled or save_on_quit) and not _sections.is_empty():
			save_game(active_slot)

## Starts a fresh game in the given slot, clearing any existing save file before loading the game scene.
func start_new_game(slot_name : String = DEFAULT_SLOT, scene_path : String = GAME_SCENE_PATH) -> Error:
	active_slot = slot_name
	_pending_load_slot = ""
	clear_save(slot_name, false)
	playtime_seconds = 0.0
	get_tree().paused = false
	return get_tree().change_scene_to_file(scene_path)

## Loads the game scene and restores the saved state from the given slot once the scene is ready.
func continue_game(slot_name : String = DEFAULT_SLOT, scene_path : String = GAME_SCENE_PATH) -> Error:
	if not has_save(slot_name):
		return ERR_FILE_NOT_FOUND
	active_slot = slot_name
	_pending_load_slot = slot_name
	var tree : SceneTree = get_tree()
	tree.paused = false
	if not tree.scene_changed.is_connected(_on_game_scene_ready):
		tree.scene_changed.connect(_on_game_scene_ready, CONNECT_ONE_SHOT)
	var err : Error = tree.change_scene_to_file(scene_path)
	if err != OK:
		_pending_load_slot = ""
		if tree.scene_changed.is_connected(_on_game_scene_ready):
			tree.scene_changed.disconnect(_on_game_scene_ready)
	return err

## Saves the active game (if requested and in-world) and transitions back to the Main Menu scene.
func return_to_main_menu(menu_scene_path : String = MAIN_MENU_SCENE_PATH, save_before_exit : bool = true) -> Error:
	if save_before_exit and not _sections.is_empty():
		save_game(active_slot)
	var tree : SceneTree = get_tree()
	tree.paused = false
	return tree.change_scene_to_file(menu_scene_path)

func _on_game_scene_ready() -> void:
	if _pending_load_slot.is_empty():
		return
	var slot_to_load : String = _pending_load_slot
	_pending_load_slot = ""
	load_game(slot_to_load)

## Registers an object with `save_data() -> Dictionary`, `load_data(data: Dictionary) -> void`,
## and optional `reset_save_state() -> void`. Lower `priority` values load first.
func register_saveable(section_key : String, target : Object, priority : int = 100) -> void:
	assert(target.has_method("save_data"), "Saveable '%s' must implement save_data()" % section_key)
	assert(target.has_method("load_data"), "Saveable '%s' must implement load_data()" % section_key)
	_sections[section_key] = SaveSectionEntry.new(section_key, target, priority)

func unregister_saveable(section_key : String, target : Object = null) -> void:
	if not _sections.has(section_key):
		return
	if target == null or _sections[section_key].node == target:
		_sections.erase(section_key)

## Registers simulation nodes whose `_process` should be paused while loading/clearing state.
func register_simulation_node(node : Node) -> void:
	if node != null and not _pause_targets.has(node):
		_pause_targets.append(node)

func unregister_simulation_node(node : Node) -> void:
	_pause_targets.erase(node)

func get_slot_path(slot_name : String = active_slot) -> String:
	var safe_name : String = slot_name.validate_filename()
	if safe_name.is_empty():
		safe_name = DEFAULT_SLOT
	return SAVES_DIR.path_join(safe_name + ".json")

func has_save(slot_name : String = active_slot) -> bool:
	return FileAccess.file_exists(get_slot_path(slot_name))

func list_save_slots() -> Array[Dictionary]:
	_ensure_saves_dir()
	var slots : Array[Dictionary] = []
	var dir : DirAccess = DirAccess.open(SAVES_DIR)
	if dir == null:
		return slots

	dir.list_dir_begin()
	var file_name : String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			var slot_id : String = file_name.trim_suffix(".json")
			var meta : Dictionary = get_slot_metadata(slot_id)
			slots.append({
				"slot": slot_id,
				"meta": meta,
			})
		file_name = dir.get_next()
	dir.list_dir_end()
	return slots

func get_slot_metadata(slot_name : String) -> Dictionary:
	var path : String = get_slot_path(slot_name)
	if not FileAccess.file_exists(path):
		return {}
	var file : FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed : Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary and parsed.has("meta") and parsed["meta"] is Dictionary:
		return parsed["meta"]
	return {}

func save_game(slot_name : String = active_slot) -> Error:
	_ensure_saves_dir()
	active_slot = slot_name

	var root_data : Dictionary = {
		"meta": {
			"version": CURRENT_SAVE_VERSION,
			"slot": active_slot,
			"timestamp": int(Time.get_unix_time_from_system()),
			"datetime": Time.get_datetime_string_from_system(false, true),
			"playtime_seconds": snappedf(playtime_seconds, 0.1),
		}
	}

	var ordered_entries : Array[SaveSectionEntry] = _get_ordered_entries()
	for entry : SaveSectionEntry in ordered_entries:
		if is_instance_valid(entry.node):
			root_data[entry.key] = entry.node.call("save_data")

	var json_string : String = JSON.stringify(root_data, "\t")
	var final_path : String = get_slot_path(active_slot)
	var temp_path : String = final_path + ".tmp"
	var backup_path : String = final_path + ".bak"

	var file : FileAccess = FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		var open_err : Error = FileAccess.get_open_error()
		push_error("SaveManager: Failed to open temp save file %s (Error %d)" % [temp_path, open_err])
		save_failed.emit(active_slot, open_err)
		return open_err

	file.store_string(json_string)
	var write_err : Error = file.get_error()
	file.close()

	if write_err != OK:
		push_error("SaveManager: Failed writing to temp save file %s (Error %d)" % [temp_path, write_err])
		save_failed.emit(active_slot, write_err)
		return write_err

	# Rotate existing save to .bak before replacing atomically
	if FileAccess.file_exists(final_path):
		if FileAccess.file_exists(backup_path):
			DirAccess.remove_absolute(backup_path)
		DirAccess.rename_absolute(final_path, backup_path)

	var rename_err : Error = DirAccess.rename_absolute(temp_path, final_path)
	if rename_err != OK:
		push_error("SaveManager: Failed to finalize save file %s (Error %d)" % [final_path, rename_err])
		save_failed.emit(active_slot, rename_err)
		return rename_err

	game_saved.emit(active_slot)
	return OK

func load_game(slot_name : String = active_slot) -> Error:
	active_slot = slot_name
	var final_path : String = get_slot_path(active_slot)
	if not FileAccess.file_exists(final_path):
		push_warning("SaveManager: No save file found at %s" % final_path)
		return ERR_FILE_NOT_FOUND

	var file : FileAccess = FileAccess.open(final_path, FileAccess.READ)
	if file == null:
		var open_err : Error = FileAccess.get_open_error()
		push_error("SaveManager: Failed to open save file %s (Error %d)" % [final_path, open_err])
		return open_err

	var raw_text : String = file.get_as_text()
	file.close()

	var parsed : Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_error("SaveManager: Corrupted JSON in %s" % final_path)
		return ERR_PARSE_ERROR

	var save_dict : Dictionary = _migrate_save_data(parsed as Dictionary)
	var meta : Dictionary = save_dict.get("meta", {})
	playtime_seconds = float(meta.get("playtime_seconds", 0.0))

	var prev_process_states : Dictionary[Node, bool] = _pause_simulation()

	var ordered_entries : Array[SaveSectionEntry] = _get_ordered_entries()
	# Reset all sections cleanly in reverse priority order first (e.g. items before tiles)
	for i : int in range(ordered_entries.size() - 1, -1, -1):
		var entry : SaveSectionEntry = ordered_entries[i]
		if is_instance_valid(entry.node) and entry.node.has_method("reset_save_state"):
			entry.node.call("reset_save_state")

	# Load all sections in priority order (progression -> world/tiles -> items -> camera)
	for entry : SaveSectionEntry in ordered_entries:
		if is_instance_valid(entry.node):
			var section_data : Variant = save_dict.get(entry.key, {})
			if section_data is Dictionary:
				entry.node.call("load_data", section_data)
			else:
				entry.node.call("load_data", {})

	_restore_simulation(prev_process_states)
	game_loaded.emit(active_slot)
	return OK

## Deletes the save slot file (and backup) from disk, and optionally resets the current world state.
func clear_save(slot_name : String = active_slot, reset_world_state : bool = true) -> Error:
	var final_path : String = get_slot_path(slot_name)
	var backup_path : String = final_path + ".bak"
	var temp_path : String = final_path + ".tmp"

	if FileAccess.file_exists(final_path):
		DirAccess.remove_absolute(final_path)
	if FileAccess.file_exists(backup_path):
		DirAccess.remove_absolute(backup_path)
	if FileAccess.file_exists(temp_path):
		DirAccess.remove_absolute(temp_path)

	if reset_world_state and slot_name == active_slot:
		reset_active_world()

	save_cleared.emit(slot_name)
	return OK

func reset_active_world() -> void:
	playtime_seconds = 0.0
	var prev_process_states : Dictionary[Node, bool] = _pause_simulation()
	var ordered_entries : Array[SaveSectionEntry] = _get_ordered_entries()
	for i : int in range(ordered_entries.size() - 1, -1, -1):
		var entry : SaveSectionEntry = ordered_entries[i]
		if is_instance_valid(entry.node) and entry.node.has_method("reset_save_state"):
			entry.node.call("reset_save_state")
	_restore_simulation(prev_process_states)

func _get_ordered_entries() -> Array[SaveSectionEntry]:
	var entries : Array[SaveSectionEntry] = []
	var stale_keys : Array[String] = []
	for key : String in _sections.keys():
		var entry : SaveSectionEntry = _sections[key]
		if is_instance_valid(entry.node):
			entries.append(entry)
		else:
			stale_keys.append(key)
	for stale : String in stale_keys:
		_sections.erase(stale)

	entries.sort_custom(func(a : SaveSectionEntry, b : SaveSectionEntry) -> bool:
		if a.priority == b.priority:
			return a.key < b.key
		return a.priority < b.priority
	)
	return entries

func _pause_simulation() -> Dictionary[Node, bool]:
	var states : Dictionary[Node, bool] = {}
	for i : int in range(_pause_targets.size() - 1, -1, -1):
		var node : Node = _pause_targets[i]
		if not is_instance_valid(node):
			_pause_targets.remove_at(i)
			continue
		states[node] = node.is_processing()
		node.set_process(false)
	return states

func _restore_simulation(states : Dictionary[Node, bool]) -> void:
	for node : Node in states.keys():
		if is_instance_valid(node):
			node.set_process(states[node])

func _migrate_save_data(data : Dictionary) -> Dictionary:
	var meta : Dictionary = data.get("meta", {})
	var version : int = int(meta.get("version", 1))
	# Future version migrations go here:
	# if version < 2:
	# 	data = _migrate_v1_to_v2(data)
	if version != CURRENT_SAVE_VERSION:
		meta["version"] = CURRENT_SAVE_VERSION
		data["meta"] = meta
	return data

func _ensure_saves_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVES_DIR):
		DirAccess.make_dir_recursive_absolute(SAVES_DIR)

func _setup_autosave_timer() -> void:
	if _autosave_timer != null:
		return
	_autosave_timer = Timer.new()
	_autosave_timer.name = "AutosaveTimer"
	_autosave_timer.one_shot = false
	_autosave_timer.wait_time = autosave_interval_seconds
	_autosave_timer.timeout.connect(_on_autosave_timer_timeout)
	add_child(_autosave_timer)
	_update_autosave_timer()

func _update_autosave_timer() -> void:
	if _autosave_timer == null or not _autosave_timer.is_inside_tree():
		return
	_autosave_timer.wait_time = autosave_interval_seconds
	if autosave_enabled:
		if _autosave_timer.is_stopped():
			_autosave_timer.start()
	else:
		_autosave_timer.stop()

func _on_autosave_timer_timeout() -> void:
	if autosave_enabled and not _sections.is_empty():
		save_game(active_slot)

func _sync_from_settings() -> void:
	var settings : Node = SettingsManagerScript.get_instance()
	if settings == null:
		return
	autosave_enabled = bool(settings.call("get_setting", "gameplay", "autosave_enabled", false))
	autosave_interval_seconds = float(settings.call("get_setting", "gameplay", "autosave_interval_seconds", 60.0))

func _on_setting_changed(section : String, key : String, value : Variant) -> void:
	if section != "gameplay":
		return
	if key == "autosave_enabled":
		autosave_enabled = bool(value)
	elif key == "autosave_interval_seconds":
		autosave_interval_seconds = float(value)
