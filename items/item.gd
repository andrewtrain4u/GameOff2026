extends Node2D
class_name Item

@export var label : Label

var cell_pos : Vector2i = Vector2i.ZERO
var target_cell : Vector2i = Vector2i.ZERO
var is_moving : bool = false
var remaining_move : float = 0.0

var text : String:
	get:
		return label.text if label else ""
	set(value):
		if label:
			label.text = value
			label.size = Vector2.ZERO
			label.reset_size()
			label.position = -label.size / 2.0
