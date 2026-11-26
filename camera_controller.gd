extends Camera2D

const SaveManagerScript := preload("res://save_system/save_manager.gd")
const SerializationUtilsScript := preload("res://save_system/serialization_utils.gd")

@export var min_zoom : float = 0.1
@export var max_zoom : float = 2.0
@export var zoom_step : float = 0.1

var _initial_position : Vector2 = Vector2.ZERO
var _initial_zoom : Vector2 = Vector2(0.4, 0.4)
var _audio_listener : AudioListener2D = null

func _ready() -> void:
	_initial_position = position
	_initial_zoom = zoom
	_setup_audio_listener()
	SaveManagerScript.get_instance().call("register_saveable", "camera", self, 40)

func _setup_audio_listener() -> void:
	for child : Node in get_children():
		if child is AudioListener2D:
			_audio_listener = child as AudioListener2D
			break
	if _audio_listener == null:
		_audio_listener = AudioListener2D.new()
		_audio_listener.name = "AudioListener2D"
		add_child(_audio_listener)
	_audio_listener.make_current()

func _exit_tree() -> void:
	SaveManagerScript.get_instance().call("unregister_saveable", "camera", self)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_action_pressed("Pan"):
		var motion_event : InputEventMouseMotion = event as InputEventMouseMotion
		position -= motion_event.relative / zoom
	
	if event.is_action_pressed("ZoomIn"):
		_zoom_camera(zoom_step)
	elif event.is_action_pressed("ZoomOut"):
		_zoom_camera(-zoom_step)

func _zoom_camera(step: float) -> void:
	var prev_mouse_pos : Vector2 = get_global_mouse_position()
	var new_zoom_value : float = clampf(zoom.x + step, min_zoom, max_zoom)
	zoom = Vector2(new_zoom_value, new_zoom_value)
	position += prev_mouse_pos - get_global_mouse_position()

func reset_save_state() -> void:
	position = _initial_position
	zoom = _initial_zoom

func save_data() -> Dictionary:
	return {
		"position": SerializationUtilsScript.vec2_to_array(position),
		"zoom": snappedf(zoom.x, 0.001),
	}

func load_data(data : Dictionary) -> void:
	if data.has("position"):
		position = SerializationUtilsScript.array_to_vec2(data["position"], _initial_position)
	if data.has("zoom"):
		var loaded_zoom : float = clampf(float(data["zoom"]), min_zoom, max_zoom)
		zoom = Vector2(loaded_zoom, loaded_zoom)
