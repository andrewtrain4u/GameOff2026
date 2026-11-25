extends Resource
class_name TileManager

const TILES_DIR : String = "res://tilemap/tiles"

var tileset : TileSet = preload("res://tilemap/tileset.tres")

var active_tile : Tile = Tile.CONVEYOR
var direction : Direction = Direction.UP
var is_flipped : bool = false

var _tile_costs : Dictionary[Tile, int] = {}

enum Direction {
	UP,
	RIGHT,
	DOWN,
	LEFT,
}

enum Tile {
	AIR,
	
	CONVEYOR,
	COMBINER,
	TRASH,
	SOURCE,
	TUNNEL_START,
	TUNNEL_END,
	NEXT_LETTER,
	FILTER,
	SPLITTER,
	GOAL,
	SHIFT,
	CONVEYOR_CORNER,
	SPACE,
}

enum Ore {
	A = 0,
	E = 1,
	L = 2,
	R = 3,
}

const ore_letters : Dictionary[Ore, String] = {
	Ore.A : "a",
	Ore.E : "e",
	Ore.L : "l",
	Ore.R : "r",
}

const direction_vectors := {
	Direction.UP : Vector2i.UP,
	Direction.RIGHT : Vector2i.RIGHT,
	Direction.DOWN : Vector2i.DOWN,
	Direction.LEFT : Vector2i.LEFT,
}

const direction_transforms := {
	Direction.UP : 0,
	Direction.RIGHT : TileSetAtlasSource.TRANSFORM_TRANSPOSE | TileSetAtlasSource.TRANSFORM_FLIP_H,
	Direction.DOWN : TileSetAtlasSource.TRANSFORM_FLIP_H | TileSetAtlasSource.TRANSFORM_FLIP_V,
	Direction.LEFT : TileSetAtlasSource.TRANSFORM_TRANSPOSE | TileSetAtlasSource.TRANSFORM_FLIP_V,
}

const flipped_direction_transforms := {
	Direction.UP : TileSetAtlasSource.TRANSFORM_FLIP_H,
	Direction.RIGHT : TileSetAtlasSource.TRANSFORM_TRANSPOSE | TileSetAtlasSource.TRANSFORM_FLIP_H | TileSetAtlasSource.TRANSFORM_FLIP_V,
	Direction.DOWN : TileSetAtlasSource.TRANSFORM_FLIP_V,
	Direction.LEFT : TileSetAtlasSource.TRANSFORM_TRANSPOSE,
}

func get_direction_vector(dir : Direction = direction) -> Vector2i:
	return direction_vectors[dir]

func get_direction_from_vector(vec : Vector2i) -> Direction:
	var dir : Variant = direction_vectors.find_key(vec)
	if dir != null:
		return dir as Direction
	return Direction.UP

func is_conveyor_tile(tile : Tile) -> bool:
	return tile == Tile.CONVEYOR or tile == Tile.CONVEYOR_CORNER

func get_direction_transform(dir : Direction = direction, flipped : bool = is_flipped) -> int:
	if flipped:
		return flipped_direction_transforms[dir]
	return direction_transforms[dir]

func get_direction_from_transform(alt_tile : int) -> Direction:
	var dir : Variant = direction_transforms.find_key(alt_tile)
	if dir != null:
		return dir as Direction
	dir = flipped_direction_transforms.find_key(alt_tile)
	if dir != null:
		return dir as Direction
	return Direction.UP

func is_transform_flipped(alt_tile : int) -> bool:
	return flipped_direction_transforms.find_key(alt_tile) != null

func get_ore_letter(ore_source_id : int) -> String:
	if ore_letters.has(ore_source_id as Ore):
		return ore_letters[ore_source_id as Ore]
	return ""

func get_tile_cost(tile : Tile) -> int:
	if tile == Tile.AIR:
		return 0
	if _tile_costs.is_empty():
		_load_tile_costs()
	return _tile_costs.get(tile, 1)

func _load_tile_costs() -> void:
	_tile_costs.clear()
	_scan_tile_costs_recursive(TILES_DIR)

func _scan_tile_costs_recursive(dir_path : String) -> void:
	for entry : String in ResourceLoader.list_directory(dir_path):
		if entry.ends_with("/"):
			_scan_tile_costs_recursive(dir_path.path_join(entry.trim_suffix("/")))
		elif entry.ends_with(".gd"):
			_try_register_tile_cost(dir_path.path_join(entry))

func _try_register_tile_cost(path : String) -> void:
	var res : Resource = ResourceLoader.load(path)
	if not (res is GDScript):
		return
	var script : GDScript = res as GDScript
	if not _script_extends_tracked_tile_data(script):
		return
	var constants : Dictionary = script.get_script_constant_map()
	if constants.has("TILE"):
		var tile_val : Variant = constants["TILE"]
		if tile_val is int:
			var tile_cost : int = int(constants.get("COST", 1))
			_tile_costs[tile_val as Tile] = tile_cost

func _script_extends_tracked_tile_data(script : GDScript) -> bool:
	var base : Script = script.get_base_script()
	while base != null:
		if base.get_global_name() == &"TrackedTileData":
			return true
		base = base.get_base_script()
	return false

func get_tile_size(tile : Tile) -> Vector2i:
	if not tileset:
		return Vector2i.ONE
	var atlas_source : TileSetAtlasSource = tileset.get_source(tile) as TileSetAtlasSource
	if not atlas_source:
		return Vector2i.ONE
	return atlas_source.get_tile_size_in_atlas(Vector2i.ZERO)

func get_active_tile_size() -> Vector2i:
	return get_tile_size(active_tile)

func get_tile_rect(tile : Tile, dir : Direction = Direction.UP, flipped : bool = false) -> Rect2:
	if tile == Tile.AIR or not tileset:
		return Rect2()
	
	var atlas_source : TileSetAtlasSource = tileset.get_source(tile) as TileSetAtlasSource
	if not atlas_source:
		return Rect2(Vector2.ZERO, Vector2.ONE)
	
	var size : Vector2 = get_tile_size(tile)
	var tile_data : TileData = atlas_source.get_tile_data(Vector2i.ZERO, 0)
	var texture_origin : Vector2 = Vector2(tile_data.texture_origin) if tile_data else Vector2.ZERO
	var cell_size : Vector2 = Vector2(tileset.tile_size)
	
	var pos : Vector2 = -(size - Vector2.ONE) / 2.0 - (texture_origin / cell_size)
	if flipped:
		pos.x = -pos.x - size.x + 1.0
	
	match dir:
		Direction.RIGHT:
			return Rect2(Vector2(-pos.y - size.y + 1.0, pos.x), Vector2(size.y, size.x))
		Direction.DOWN:
			return Rect2(Vector2(-pos.x - size.x + 1.0, -pos.y - size.y + 1.0), size)
		Direction.LEFT:
			return Rect2(Vector2(pos.y, -pos.x - size.x + 1.0), Vector2(size.y, size.x))
		_:
			return Rect2(pos, size)

func get_tile_texture(tile: Tile) -> Texture2D:
	if not tileset:
		return null
	
	var atlas_source: TileSetAtlasSource = tileset.get_source(tile) as TileSetAtlasSource
	if not atlas_source:
		return null
	
	var atlas_texture : AtlasTexture = AtlasTexture.new()
	atlas_texture.atlas = atlas_source.texture
	atlas_texture.region = atlas_source.get_tile_texture_region(Vector2i.ZERO)
	return atlas_texture

func rotate_direction(dir : Direction, ccw := false) -> Direction:
	if ccw:
		return posmod(dir - 1, Direction.size()) as Direction
	else:
		return posmod(dir + 1, Direction.size()) as Direction

func rotate_active_tile(ccw := false) -> void:
	direction = rotate_direction(direction, ccw)

func flip_active_tile() -> void:
	is_flipped = not is_flipped
