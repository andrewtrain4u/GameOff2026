extends Node2D
class_name PointsPopup

const POP_DURATION : float = 0.35
const FLOAT_DURATION : float = 0.85
const FADE_DELAY : float = 0.45
const FADE_DURATION : float = 0.4

@export var sprite : Sprite2D
@export var float_distance : float = 48.0
@export var max_scale : Vector2 = Vector2.ONE
@export var tween_curve : Curve

var _tween : Tween = null

func play(points_amount : int, on_finished : Callable = Callable()) -> void:
	_kill_tween()
	
	var target_node : Node2D = sprite if sprite != null else self
	target_node.position = Vector2.ZERO
	target_node.scale = Vector2.ZERO
	target_node.modulate = Color.WHITE

	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(target_node, ^"scale", max_scale, POP_DURATION).set_custom_interpolator(tween_curve.sample_baked)
	#_tween.tween_property(target_node, ^"position:y", -float_distance, FLOAT_DURATION) \
		#.set_trans(Tween.TRANS_QUAD) \
		#.set_ease(Tween.EASE_OUT)
	_tween.tween_property(target_node, ^"modulate:a", 0.0, FADE_DURATION) \
		.set_delay(FADE_DELAY) \
		.set_trans(Tween.TRANS_EXPO) \
		.set_ease(Tween.EASE_IN)

	if on_finished.is_valid():
		_tween.chain().tween_callback(on_finished)

func reset_visuals() -> void:
	_kill_tween()
	var target_node : Node2D = sprite if sprite != null else self
	target_node.position = Vector2.ZERO
	target_node.scale = max_scale
	target_node.modulate = Color.WHITE

func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
