extends Resource
class_name TileManager

const TILES_DIR : String = "res://tilemap/tiles"

var tileset : TileSet = preload("res://tilemap/tileset.tres")

var active_tile : Tile = Tile.CONVEYOR
var direction : Direction = Direction.UP
var is_flipped : bool = false

var _metadata_loaded : bool = false
var _tile_costs : Dictionary[Tile, int] = {}
var _tile_input_ports : Dictionary[Tile, Dictionary] = {}
var _tile_tooltips : Dictionary[Tile, String] = {}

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
	DIVIDER,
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

func is_belt_tile(tile : Tile) -> bool:
	return (
		tile == Tile.CONVEYOR
		or tile == Tile.CONVEYOR_CORNER
		or tile == Tile.FILTER
		or tile == Tile.SPLITTER
		or tile == Tile.TUNNEL_START
		or tile == Tile.TUNNEL_END
	)

func transform_relative_cell(origin : Vector2i, relative_cell : Vector2i, dir_vec : Vector2i, flipped : bool = false) -> Vector2i:
	var local_cell : Vector2i = relative_cell
	if flipped:
		local_cell.x = -local_cell.x
	
	var rotated_offset : Vector2i
	match dir_vec:
		Vector2i.RIGHT:
			rotated_offset = Vector2i(-local_cell.y, local_cell.x)
		Vector2i.DOWN:
			rotated_offset = Vector2i(-local_cell.x, -local_cell.y)
		Vector2i.LEFT:
			rotated_offset = Vector2i(local_cell.y, -local_cell.x)
		_:
			rotated_offset = local_cell
	return origin + rotated_offset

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
	if not _metadata_loaded:
		_load_tile_metadata()
	return _tile_costs.get(tile, 1)

func get_tile_tooltip(tile : Tile) -> String:
	if tile == Tile.AIR:
		return ""
	if not _metadata_loaded:
		_load_tile_metadata()
	return _tile_tooltips.get(tile, "")

func get_tile_input_ports(tile : Tile) -> Dictionary:
	if tile == Tile.AIR:
		return {}
	if not _metadata_loaded:
		_load_tile_metadata()
	return _tile_input_ports.get(tile, {})

func get_global_tile_input_ports(tile : Tile, origin : Vector2i, dir : Direction, flipped : bool = false) -> Dictionary[Vector2i, Vector2i]:
	var result : Dictionary[Vector2i, Vector2i] = {}
	var local_ports : Dictionary = get_tile_input_ports(tile)
	if local_ports.is_empty():
		return result
	var dir_vec : Vector2i = get_direction_vector(dir)
	for from_rel : Variant in local_ports.keys():
		var port_rel : Variant = local_ports[from_rel]
		if from_rel is Vector2i and port_rel is Vector2i:
			var global_from : Vector2i = transform_relative_cell(origin, from_rel as Vector2i, dir_vec, flipped)
			var global_port : Vector2i = transform_relative_cell(origin, port_rel as Vector2i, dir_vec, flipped)
			result[global_from] = global_port
	return result

func _load_tile_metadata() -> void:
	_tile_costs.clear()
	_tile_input_ports.clear()
	_tile_tooltips.clear()
	_scan_tile_metadata_recursive(TILES_DIR)
	_metadata_loaded = true

func _scan_tile_metadata_recursive(dir_path : String) -> void:
	for entry : String in ResourceLoader.list_directory(dir_path):
		if entry.ends_with("/"):
			_scan_tile_metadata_recursive(dir_path.path_join(entry.trim_suffix("/")))
		elif entry.ends_with(".gd"):
			_try_register_tile_metadata(dir_path.path_join(entry))

func _try_register_tile_metadata(path : String) -> void:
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
			var tile_enum : Tile = tile_val as Tile
			var tile_cost : int = int(constants.get("COST", 1))
			_tile_costs[tile_enum] = tile_cost
			var input_ports_val : Variant = constants.get("INPUT_PORTS", {})
			if input_ports_val is Dictionary and not (input_ports_val as Dictionary).is_empty():
				_tile_input_ports[tile_enum] = input_ports_val as Dictionary
			var tile_tooltip : String = String(constants.get("TOOLTIP", ""))
			_tile_tooltips[tile_enum] = tile_tooltip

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
