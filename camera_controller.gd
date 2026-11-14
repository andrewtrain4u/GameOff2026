extends Camera2D

@export var min_zoom : float = 0.1
@export var max_zoom : float = 2.0
@export var zoom_step : float = 0.1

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
