extends Node
class_name UISoundController

## Optional child node for any UI Control to override or mute default UI sound effects.

const META_KEY : StringName = &"_ui_sound_controller"

@export var target_control : Control
@export var apply_to_children : bool = false
@export var mute_default_sounds : bool = false

@export_group("Overrides")
@export var press_sfx : SoundEffect
@export var hover_sfx : SoundEffect
@export var toggle_on_sfx : SoundEffect
@export var toggle_off_sfx : SoundEffect
@export var tab_changed_sfx : SoundEffect
@export var slider_drag_ended_sfx : SoundEffect

var _registered_control : Control = null

func _enter_tree() -> void:
	_register_on_target()

func _ready() -> void:
	_register_on_target()

func _exit_tree() -> void:
	if is_instance_valid(_registered_control) and _registered_control.has_meta(META_KEY):
		if _registered_control.get_meta(META_KEY) == self:
			_registered_control.remove_meta(META_KEY)
	_registered_control = null

func _register_on_target() -> void:
	var ctrl : Control = target_control
	if ctrl == null:
		ctrl = get_parent() as Control
	if ctrl != null and ctrl != _registered_control:
		if is_instance_valid(_registered_control) and _registered_control.has_meta(META_KEY):
			if _registered_control.get_meta(META_KEY) == self:
				_registered_control.remove_meta(META_KEY)
		_registered_control = ctrl
		_registered_control.set_meta(META_KEY, self)
