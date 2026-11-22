extends RefCounted
class_name SerializationUtils

## Static utility helpers for converting Godot types to and from JSON-safe values.

static func vec2i_to_array(vec : Vector2i) -> Array[int]:
	return [vec.x, vec.y]

static func array_to_vec2i(value : Variant, default_value : Vector2i = Vector2i.ZERO) -> Vector2i:
	if value is Array and value.size() >= 2:
		return Vector2i(int(value[0]), int(value[1]))
	return default_value

static func vec2_to_array(vec : Vector2) -> Array[float]:
	return [snappedf(vec.x, 0.001), snappedf(vec.y, 0.001)]

static func array_to_vec2(value : Variant, default_value : Vector2 = Vector2.ZERO) -> Vector2:
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return default_value

static func tile_to_string(tile : TileManager.Tile) -> String:
	var key : Variant = TileManager.Tile.find_key(tile)
	if key != null:
		return String(key)
	return "AIR"

static func string_to_tile(value : Variant) -> TileManager.Tile:
	if value is String:
		if TileManager.Tile.has(value):
			return TileManager.Tile[value] as TileManager.Tile
	elif value is int or value is float:
		var int_val : int = int(value)
		if TileManager.Tile.values().has(int_val):
			return int_val as TileManager.Tile
	return TileManager.Tile.AIR

static func direction_to_string(dir : TileManager.Direction) -> String:
	var key : Variant = TileManager.Direction.find_key(dir)
	if key != null:
		return String(key)
	return "UP"

static func string_to_direction(value : Variant) -> TileManager.Direction:
	if value is String:
		if TileManager.Direction.has(value):
			return TileManager.Direction[value] as TileManager.Direction
	elif value is int or value is float:
		var int_val : int = int(value)
		if TileManager.Direction.values().has(int_val):
			return int_val as TileManager.Direction
	return TileManager.Direction.UP
