extends Node2D
class_name SFXManager

## Singleton manager for UI and 2D spatial tile sound effects.
## Routes UI audio to the "SFX" bus (active even while paused) and 2D tile audio
## to a "WorldSFX" sub-bus (sending to "SFX") whose gain scales with Camera2D zoom.

const DEFAULT_BANK_PATH : String = "res://sound/sfx/sfx_bank.tres"
const SFX_BUS : StringName = &"SFX"
const WORLD_SFX_BUS : StringName = &"WorldSFX"
const UI_HOOKED_META : StringName = &"_sfx_ui_hooked"

const MAX_UI_POOL_SIZE : int = 16
const MAX_2D_POOL_SIZE : int = 32

static var _instance : SFXManager = null

@export var bank : SFXBank

var _ui_player_root : Node
var _world_player_root : Node2D
var _unused_ui_players : Array[AudioStreamPlayer] = []
var _unused_2d_players : Array[AudioStreamPlayer2D] = []
var _active_2d_players : Array[AudioStreamPlayer2D] = []

var _player_assigned_sfx : Dictionary[Object, SoundEffect] = {}
var _player_base_max_dist : Dictionary[AudioStreamPlayer2D, float] = {}
var _active_counts : Dictionary[SoundEffect, int] = {}
var _last_play_time : Dictionary[SoundEffect, float] = {}

var _world_bus_idx : int = -1
var _last_applied_zoom : float = -1.0
var _had_active_camera : bool = false
var _is_initialized : bool = false

static func get_instance() -> SFXManager:
	if _instance == null:
		var script_res : GDScript = load("res://sound/sfx/sfx_manager.gd") as GDScript
		var inst : SFXManager = script_res.new() as SFXManager
		inst.name = "SFXManagerAutoload"
		_instance = inst
		inst._initialize()
		var main_loop : MainLoop = Engine.get_main_loop()
		if main_loop is SceneTree:
			(main_loop as SceneTree).root.add_child.call_deferred(inst)
	return _instance

static func play_sfx(sfx : SoundEffect, world_pos : Variant = null) -> void:
	var mgr : SFXManager = get_instance()
	if mgr != null:
		mgr.play(sfx, world_pos)

static func play_ui(sfx : SoundEffect) -> void:
	var mgr : SFXManager = get_instance()
	if mgr != null:
		mgr.play_non_spatial(sfx)

static func play_2d(sfx : SoundEffect, world_pos : Vector2) -> void:
	var mgr : SFXManager = get_instance()
	if mgr != null:
		mgr.play_spatial_2d(sfx, world_pos)

static func play_tile_place(tile : TileManager.Tile, world_pos : Vector2) -> void:
	var mgr : SFXManager = get_instance()
	if mgr != null and mgr.bank != null:
		mgr.play(mgr.bank.get_place_sfx(tile), world_pos)

static func play_tile_delete(tile : TileManager.Tile, world_pos : Vector2) -> void:
	var mgr : SFXManager = get_instance()
	if mgr != null and mgr.bank != null:
		mgr.play(mgr.bank.get_delete_sfx(tile), world_pos)

static func play_tile_trigger(tile : TileManager.Tile, world_pos : Vector2) -> void:
	var mgr : SFXManager = get_instance()
	if mgr != null and mgr.bank != null:
		mgr.play(mgr.bank.get_trigger_sfx(tile), world_pos)

static func play_rotate() -> void:
	var mgr : SFXManager = get_instance()
	if mgr != null and mgr.bank != null:
		mgr.play_non_spatial(mgr.bank.rotate_tile_sfx)

static func play_flip() -> void:
	var mgr : SFXManager = get_instance()
	if mgr != null and mgr.bank != null:
		mgr.play_non_spatial(mgr.bank.flip_tile_sfx)

static func play_copy() -> void:
	var mgr : SFXManager = get_instance()
	if mgr != null and mgr.bank != null:
		mgr.play_non_spatial(mgr.bank.copy_sfx)

static func play_paste() -> void:
	var mgr : SFXManager = get_instance()
	if mgr != null and mgr.bank != null:
		mgr.play_non_spatial(mgr.bank.paste_sfx)

static func play_goal_completed() -> void:
	var mgr : SFXManager = get_instance()
	if mgr != null and mgr.bank != null:
		mgr.play_non_spatial(mgr.bank.goal_completed_sfx)

static func play_all_goals_completed() -> void:
	var mgr : SFXManager = get_instance()
	if mgr != null and mgr.bank != null:
		mgr.play_non_spatial(mgr.bank.all_goals_completed_sfx)

func _enter_tree() -> void:
	if _instance == null:
		_instance = self
	elif _instance != self:
		queue_free()

func _ready() -> void:
	if _instance != self:
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	_initialize()

	var tree : SceneTree = get_tree()
	if tree != null:
		if not tree.node_added.is_connected(_on_scene_node_added):
			tree.node_added.connect(_on_scene_node_added)
		if tree.root != null:
			tree.root.audio_listener_enable_2d = true
			_hook_ui_subtree(tree.root)

func _initialize() -> void:
	if _is_initialized:
		return
	_is_initialized = true

	if bank == null and ResourceLoader.exists(DEFAULT_BANK_PATH):
		bank = ResourceLoader.load(DEFAULT_BANK_PATH) as SFXBank

	_ensure_sfx_buses()

	_ui_player_root = Node.new()
	_ui_player_root.name = "UIPlayers"
	_ui_player_root.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ui_player_root)

	_world_player_root = Node2D.new()
	_world_player_root.name = "WorldPlayers2D"
	_world_player_root.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world_player_root)

func _process(_delta : float) -> void:
	var viewport : Viewport = get_viewport()
	if viewport == null:
		return
	if not viewport.audio_listener_enable_2d:
		viewport.audio_listener_enable_2d = true

	var cam : Camera2D = viewport.get_camera_2d()
	if cam != null:
		_had_active_camera = true
		var zoom_x : float = maxf(0.01, cam.zoom.x)
		if not is_equal_approx(zoom_x, _last_applied_zoom):
			_apply_camera_zoom(zoom_x)
	elif _had_active_camera:
		_had_active_camera = false
		_last_applied_zoom = -1.0
		stop_all_world_sfx()
		if _world_bus_idx != -1 and _world_bus_idx < AudioServer.bus_count:
			AudioServer.set_bus_volume_db(_world_bus_idx, 0.0)

func _ensure_sfx_buses() -> void:
	var sfx_idx : int = AudioServer.get_bus_index(SFX_BUS)
	if sfx_idx == -1:
		sfx_idx = AudioServer.bus_count
		AudioServer.add_bus(sfx_idx)
		AudioServer.set_bus_name(sfx_idx, SFX_BUS)
		AudioServer.set_bus_send(sfx_idx, &"Master")

	_world_bus_idx = AudioServer.get_bus_index(WORLD_SFX_BUS)
	if _world_bus_idx == -1:
		_world_bus_idx = AudioServer.bus_count
		AudioServer.add_bus(_world_bus_idx)
		AudioServer.set_bus_name(_world_bus_idx, WORLD_SFX_BUS)
		AudioServer.set_bus_send(_world_bus_idx, SFX_BUS)

func _apply_camera_zoom(zoom_x : float) -> void:
	_last_applied_zoom = zoom_x
	_ensure_sfx_buses()
	if _world_bus_idx != -1 and _world_bus_idx < AudioServer.bus_count:
		var zoom_db : float = _compute_zoom_volume_db(zoom_x)
		AudioServer.set_bus_volume_db(_world_bus_idx, zoom_db)

	for player_2d : AudioStreamPlayer2D in _active_2d_players:
		if is_instance_valid(player_2d) and _player_base_max_dist.has(player_2d):
			player_2d.max_distance = _compute_effective_max_distance(_player_base_max_dist[player_2d], zoom_x)

func _compute_zoom_volume_db(zoom_x : float) -> float:
	if bank == null:
		return 0.0
	var ref_zoom : float = maxf(0.01, bank.reference_zoom)
	var ratio : float = maxf(0.001, zoom_x / ref_zoom)
	var db : float = linear_to_db(pow(ratio, bank.zoom_volume_exponent))
	return clampf(db, bank.min_zoom_volume_db, bank.max_zoom_volume_db)

func _compute_effective_max_distance(base_max_distance : float, zoom_x : float) -> float:
	if bank == null or not bank.scale_max_distance_with_zoom:
		return base_max_distance
	var dist_ref_zoom : float = maxf(0.01, bank.distance_reference_zoom)
	var scale_factor : float = clampf(dist_ref_zoom / maxf(0.01, zoom_x), 0.35, 2.5)
	return base_max_distance * scale_factor

func play(sfx : SoundEffect, world_pos : Variant = null) -> void:
	if sfx == null:
		return
	if sfx.spatial_2d and world_pos is Vector2:
		play_spatial_2d(sfx, world_pos as Vector2)
	else:
		play_non_spatial(sfx)

func play_non_spatial(sfx : SoundEffect) -> void:
	if sfx == null:
		return
	var stream : AudioStream = sfx.pick_stream()
	if stream == null:
		return
	if not _can_trigger_sfx(sfx):
		return

	var player : AudioStreamPlayer = _acquire_ui_player()
	player.stream = stream
	player.volume_db = sfx.volume_db
	player.pitch_scale = sfx.pick_pitch()
	player.bus = SFX_BUS
	_register_active_play(player, sfx)
	player.play(sfx.start_offset)

func play_spatial_2d(sfx : SoundEffect, world_pos : Vector2) -> void:
	if sfx == null:
		return
	var stream : AudioStream = sfx.pick_stream()
	if stream == null:
		return

	var viewport : Viewport = get_viewport()
	var cam : Camera2D = viewport.get_camera_2d() if viewport != null else null
	var zoom_x : float = maxf(0.01, cam.zoom.x) if cam != null else (bank.reference_zoom if bank != null else 0.8)
	var effective_max_dist : float = _compute_effective_max_distance(sfx.max_distance, zoom_x)

	# Cull inaudible off-screen 2D sounds before consuming cooldown or polyphony budget
	if cam != null:
		if not is_equal_approx(zoom_x, _last_applied_zoom):
			_apply_camera_zoom(zoom_x)
		var listener_pos : Vector2 = cam.get_screen_center_position()
		if listener_pos.distance_to(world_pos) > effective_max_dist:
			return

	if not _can_trigger_sfx(sfx):
		return

	var player_2d : AudioStreamPlayer2D = _acquire_2d_player()
	player_2d.global_position = world_pos
	player_2d.stream = stream
	player_2d.volume_db = sfx.volume_db
	player_2d.pitch_scale = sfx.pick_pitch()
	player_2d.max_distance = effective_max_dist
	player_2d.attenuation = sfx.attenuation
	player_2d.panning_strength = sfx.panning_strength
	player_2d.bus = WORLD_SFX_BUS

	_player_base_max_dist[player_2d] = sfx.max_distance
	if not _active_2d_players.has(player_2d):
		_active_2d_players.append(player_2d)
	_register_active_play(player_2d, sfx)
	player_2d.play(sfx.start_offset)

func stop_all_world_sfx() -> void:
	for i : int in range(_active_2d_players.size() - 1, -1, -1):
		var player_2d : AudioStreamPlayer2D = _active_2d_players[i]
		if is_instance_valid(player_2d):
			player_2d.stop()
			_release_2d_player(player_2d)
	_active_2d_players.clear()

func _can_trigger_sfx(sfx : SoundEffect) -> bool:
	var active : int = _active_counts.get(sfx, 0)
	if active >= sfx.max_polyphony:
		return false

	var now_sec : float = float(Time.get_ticks_msec()) * 0.001
	if sfx.min_interval > 0.0 and _last_play_time.has(sfx):
		if now_sec - _last_play_time[sfx] < sfx.min_interval:
			return false

	_last_play_time[sfx] = now_sec
	return true

func _register_active_play(player : Object, sfx : SoundEffect) -> void:
	_player_assigned_sfx[player] = sfx
	_active_counts[sfx] = _active_counts.get(sfx, 0) + 1

func _unregister_active_play(player : Object) -> void:
	if not _player_assigned_sfx.has(player):
		return
	var sfx : SoundEffect = _player_assigned_sfx[player]
	_player_assigned_sfx.erase(player)
	var remaining : int = _active_counts.get(sfx, 1) - 1
	if remaining <= 0:
		_active_counts.erase(sfx)
	else:
		_active_counts[sfx] = remaining

func _acquire_ui_player() -> AudioStreamPlayer:
	if not _unused_ui_players.is_empty():
		return _unused_ui_players.pop_back()
	var player := AudioStreamPlayer.new()
	player.bus = SFX_BUS
	player.finished.connect(_on_ui_player_finished.bind(player))
	_ui_player_root.add_child(player)
	return player

func _on_ui_player_finished(player : AudioStreamPlayer) -> void:
	_unregister_active_play(player)
	if _unused_ui_players.size() < MAX_UI_POOL_SIZE:
		_unused_ui_players.append(player)
	else:
		player.queue_free()

func _acquire_2d_player() -> AudioStreamPlayer2D:
	if not _unused_2d_players.is_empty():
		return _unused_2d_players.pop_back()
	var player_2d := AudioStreamPlayer2D.new()
	player_2d.bus = WORLD_SFX_BUS
	player_2d.finished.connect(_on_2d_player_finished.bind(player_2d))
	_world_player_root.add_child(player_2d)
	return player_2d

func _on_2d_player_finished(player_2d : AudioStreamPlayer2D) -> void:
	_release_2d_player(player_2d)

func _release_2d_player(player_2d : AudioStreamPlayer2D) -> void:
	_unregister_active_play(player_2d)
	_player_base_max_dist.erase(player_2d)
	_active_2d_players.erase(player_2d)
	if _unused_2d_players.size() < MAX_2D_POOL_SIZE:
		_unused_2d_players.append(player_2d)
	else:
		player_2d.queue_free()

# --- Automatic UI Hooking & UISoundController Resolution ---

func _hook_ui_subtree(node : Node) -> void:
	_on_scene_node_added(node)
	for child : Node in node.get_children():
		_hook_ui_subtree(child)

func _on_scene_node_added(node : Node) -> void:
	if not (node is Control):
		return
	var ctrl : Control = node as Control
	if ctrl.has_meta(UI_HOOKED_META):
		return

	if ctrl is CheckButton or ctrl is CheckBox:
		var btn : BaseButton = ctrl as BaseButton
		ctrl.set_meta(UI_HOOKED_META, true)
		btn.mouse_entered.connect(_on_ui_control_hovered.bind(btn))
		btn.toggled.connect(_on_ui_button_toggled.bind(btn))
	elif ctrl is BaseButton:
		var btn : BaseButton = ctrl as BaseButton
		ctrl.set_meta(UI_HOOKED_META, true)
		btn.mouse_entered.connect(_on_ui_control_hovered.bind(btn))
		btn.pressed.connect(_on_ui_button_pressed.bind(btn))
	elif ctrl is TabContainer:
		var tabs : TabContainer = ctrl as TabContainer
		ctrl.set_meta(UI_HOOKED_META, true)
		tabs.tab_hovered.connect(_on_ui_tab_hovered.bind(tabs))
		tabs.tab_changed.connect(_on_ui_tab_changed.bind(tabs))
	elif ctrl is Slider:
		var slider : Slider = ctrl as Slider
		ctrl.set_meta(UI_HOOKED_META, true)
		slider.mouse_entered.connect(_on_ui_control_hovered.bind(slider))
		slider.drag_ended.connect(_on_ui_slider_drag_ended.bind(slider))

func _find_ui_controller(ctrl : Control) -> UISoundController:
	if ctrl == null:
		return null
	if ctrl.has_meta(UISoundController.META_KEY):
		var direct_ctrl : Variant = ctrl.get_meta(UISoundController.META_KEY)
		if direct_ctrl is UISoundController and is_instance_valid(direct_ctrl):
			return direct_ctrl as UISoundController

	var parent : Node = ctrl.get_parent()
	while parent != null:
		if parent is Control and parent.has_meta(UISoundController.META_KEY):
			var anc_val : Variant = parent.get_meta(UISoundController.META_KEY)
			if anc_val is UISoundController and is_instance_valid(anc_val):
				var anc_ctrl : UISoundController = anc_val as UISoundController
				if anc_ctrl.apply_to_children:
					return anc_ctrl
		parent = parent.get_parent()
	return null

func _on_ui_control_hovered(ctrl : Control) -> void:
	if not is_instance_valid(ctrl) or not ctrl.is_visible_in_tree():
		return
	if ctrl is BaseButton and (ctrl as BaseButton).disabled:
		return
	if ctrl is Slider and not (ctrl as Slider).editable:
		return
	var override_ctrl : UISoundController = _find_ui_controller(ctrl)
	if override_ctrl != null:
		if override_ctrl.hover_sfx != null:
			play_non_spatial(override_ctrl.hover_sfx)
			return
		if override_ctrl.mute_default_sounds:
			return
	if bank != null:
		play_non_spatial(bank.ui_button_hover_sfx)

func _on_ui_button_pressed(btn : BaseButton) -> void:
	if not is_instance_valid(btn):
		return
	var override_ctrl : UISoundController = _find_ui_controller(btn)
	if override_ctrl != null:
		if override_ctrl.press_sfx != null:
			play_non_spatial(override_ctrl.press_sfx)
			return
		if override_ctrl.mute_default_sounds:
			return
	if bank != null:
		play_non_spatial(bank.ui_button_press_sfx)

func _on_ui_button_toggled(toggled_on : bool, btn : BaseButton) -> void:
	if not is_instance_valid(btn) or not btn.is_node_ready():
		return
	var override_ctrl : UISoundController = _find_ui_controller(btn)
	if override_ctrl != null:
		var custom_toggle : SoundEffect = override_ctrl.toggle_on_sfx if toggled_on else override_ctrl.toggle_off_sfx
		if custom_toggle == null:
			custom_toggle = override_ctrl.press_sfx
		if custom_toggle != null:
			play_non_spatial(custom_toggle)
			return
		if override_ctrl.mute_default_sounds:
			return
	if bank != null:
		var default_toggle : SoundEffect = bank.ui_toggle_on_sfx if toggled_on else bank.ui_toggle_off_sfx
		if default_toggle == null:
			default_toggle = bank.ui_button_press_sfx
		play_non_spatial(default_toggle)

func _on_ui_tab_hovered(_tab : int, tabs : TabContainer) -> void:
	_on_ui_control_hovered(tabs)

func _on_ui_tab_changed(_tab : int, tabs : TabContainer) -> void:
	if not is_instance_valid(tabs) or not tabs.is_node_ready() or not tabs.is_visible_in_tree():
		return
	var override_ctrl : UISoundController = _find_ui_controller(tabs)
	if override_ctrl != null:
		var custom_tab : SoundEffect = override_ctrl.tab_changed_sfx
		if custom_tab == null:
			custom_tab = override_ctrl.press_sfx
		if custom_tab != null:
			play_non_spatial(custom_tab)
			return
		if override_ctrl.mute_default_sounds:
			return
	if bank != null:
		var sfx : SoundEffect = bank.ui_tab_changed_sfx if bank.ui_tab_changed_sfx != null else bank.ui_button_press_sfx
		play_non_spatial(sfx)

func _on_ui_slider_drag_ended(_value_changed : bool, slider : Slider) -> void:
	if not is_instance_valid(slider):
		return
	var override_ctrl : UISoundController = _find_ui_controller(slider)
	if override_ctrl != null:
		if override_ctrl.slider_drag_ended_sfx != null:
			play_non_spatial(override_ctrl.slider_drag_ended_sfx)
			return
		if override_ctrl.mute_default_sounds:
			return
	if bank != null:
		play_non_spatial(bank.ui_slider_drag_ended_sfx)
