extends Resource
class_name DialogueCharacter

## Defines a dialogue speaker's metadata and expression portrait textures.

## Identifier matching the character name used in `.dialogue` files.
@export var character_id : String = ""

## Optional display name shown in the balloon header. Defaults to `character_id` if empty.
@export var display_name : String = ""

## The initial expression key used before another expression is set.
@export var default_expression : String = "default"

## Maps expression names (e.g. "default", "happy", "thinking") to portrait textures.
@export var expressions : Dictionary[String, Texture2D] = {}


## Returns the name to display in the character label.
func get_display_name() -> String:
	if not display_name.is_empty():
		return display_name
	return character_id


## Returns true if this character defines an expression matching `expression_name`.
func has_expression(expression_name : String) -> bool:
	return not _resolve_expression_key(expression_name).is_empty()


## Returns the portrait texture for `expression_name`, falling back to `default_expression`.
func get_expression_texture(expression_name : String = "") -> Texture2D:
	var key : String = _resolve_expression_key(expression_name)
	if not key.is_empty():
		return expressions.get(key)

	var fallback_key : String = _resolve_expression_key(default_expression)
	if not fallback_key.is_empty():
		return expressions.get(fallback_key)

	for texture : Texture2D in expressions.values():
		if texture != null:
			return texture

	return null


func _resolve_expression_key(expression_name : String) -> String:
	if expression_name.is_empty():
		return ""
	if expressions.has(expression_name):
		return expression_name

	var target_lower : String = expression_name.to_lower()
	for key : String in expressions.keys():
		if key.to_lower() == target_lower:
			return key

	return ""
