extends Node2D
class_name Item

const SPAWN_DURATION : float = 0.18
const CONSUME_DURATION : float = 0.15

@export var visual : Node2D
@export var label : Label

var cell_pos : Vector2i = Vector2i.ZERO
var target_cell : Vector2i = Vector2i.ZERO
var is_moving : bool = false
var remaining_move : float = 0.0

var _tween : Tween = null

var text : String:
	get:
		return label.text if label else ""
	set(value):
		if label:
			label.text = value
			label.size = Vector2.ZERO
			label.reset_size()
			label.position = -label.size / 2.0

## Cancels any active animation and restores default visual scale and offset.
func reset_visuals() -> void:
	_kill_tween()
	scale = Vector2.ONE
	var target_node : Node2D = _get_visual_node()
	target_node.scale = Vector2.ONE
	target_node.position = Vector2.ZERO

## Animates the item growing from scale 0 to 1 with a quick bounce while emerging from from_offset.
func play_spawn_animation(from_offset : Vector2 = Vector2.ZERO) -> void:
	_kill_tween()
	scale = Vector2.ONE
	var target_node : Node2D = _get_visual_node()
	target_node.scale = Vector2.ZERO
	target_node.position = from_offset

	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(target_node, ^"scale", Vector2.ONE, SPAWN_DURATION) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_OUT)
	if not from_offset.is_zero_approx():
		_tween.tween_property(target_node, ^"position", Vector2.ZERO, SPAWN_DURATION) \
			.set_trans(Tween.TRANS_QUAD) \
			.set_ease(Tween.EASE_OUT)

## Animates the item shrinking to scale 0 with a quick bounce while sliding toward to_offset.
func play_consume_animation(to_offset : Vector2 = Vector2.ZERO, on_finished : Callable = Callable()) -> void:
	_kill_tween()
	var target_node : Node2D = _get_visual_node()

	_tween = create_tween()
	_tween.set_parallel(true)
	_tween.tween_property(target_node, ^"scale", Vector2.ZERO, CONSUME_DURATION) \
		.set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_IN)
	if not target_node.position.is_equal_approx(to_offset):
		_tween.tween_property(target_node, ^"position", to_offset, CONSUME_DURATION) \
			.set_trans(Tween.TRANS_QUAD) \
			.set_ease(Tween.EASE_IN)

	if on_finished.is_valid():
		_tween.chain().tween_callback(on_finished)

func _get_visual_node() -> Node2D:
	return visual if visual != null else self

func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
