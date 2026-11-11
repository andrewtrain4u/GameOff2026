extends RefCounted
class_name TrackedTileData

var cell_pos : Vector2i
var tile_type : TileManager.Tile
var tilemap : TileMapLayer
var item_manager : ItemManager
var atlas_coords : Vector2i
var direction : Vector2i = Vector2i.UP
var is_conveyor : bool = false

func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP) -> void:
	cell_pos = pos
	tile_type = type
	item_manager = manager
	direction = dir
	tilemap = new_tilemap

func get_global_cell(relative_cell : Vector2i) -> Vector2i:
	var rotated_offset : Vector2i
	match direction:
		Vector2i.RIGHT:
			rotated_offset = Vector2i(-relative_cell.y, relative_cell.x)
		Vector2i.DOWN:
			rotated_offset = Vector2i(-relative_cell.x, -relative_cell.y)
		Vector2i.LEFT:
			rotated_offset = Vector2i(relative_cell.y, -relative_cell.x)
		_:
			rotated_offset = relative_cell
	return cell_pos + rotated_offset

func update(_delta : float) -> void:
	pass

class ConveyorTileData extends TrackedTileData:
	func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP) -> void:
		super(pos, type, manager, new_tilemap, dir)
		is_conveyor = true

class SourceTileData extends TrackedTileData:
	const SPAWN_INTERVAL : float = 1.5
	var cooldown : float = SPAWN_INTERVAL
	var spawn_string : String = "A"

	func update(delta : float) -> void:
		cooldown -= delta
		if cooldown <= 0.0:
			var spawn_cell : Vector2i = cell_pos + direction
			if not item_manager.occupied_cells.has(spawn_cell):
				item_manager.create_new_item(spawn_cell, spawn_string)
				cooldown = SPAWN_INTERVAL
			else:
				cooldown = 0.0

class CombinerTileData extends TrackedTileData:
	var input_cell_1 : Vector2i = Vector2i(-2, 1)
	var input_cell_2 : Vector2i = Vector2i(2, 1)
	var output_cell : Vector2i = Vector2i(0, -1)
	var input_1 : Item
	var input_2 : Item

	const COMBINE_INTERVAL := 1.5
	var cooldown : float = COMBINE_INTERVAL

	func update(delta : float) -> void:
		if cooldown > 0:
			cooldown -= delta
		
		# Gets the inputs for the adder
		var check_cell_1 : Vector2i = get_global_cell(input_cell_1)
		var check_cell_2 : Vector2i = get_global_cell(input_cell_2)
		var out_cell : Vector2i = get_global_cell(output_cell)
		
		input_1 = item_manager.occupied_cells.get(check_cell_1)
		input_2 = item_manager.occupied_cells.get(check_cell_2)
		
		# If it has both inputs and it is cooled down
		if cooldown <= 0 and input_1 and input_2 and not item_manager.occupied_cells.has(out_cell):
			cooldown = COMBINE_INTERVAL
			item_manager.remove_item(input_1)
			item_manager.remove_item(input_2)
			item_manager.create_new_item(out_cell, input_1.text + input_2.text)

class TrashTileData extends TrackedTileData:
	const input_cells := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]
	func update(_delta : float) -> void:
		# Gets items from neighboring cells and deletes them
		for offset in input_cells:
			var input = item_manager.occupied_cells.get(cell_pos + offset)
			if input != null:
				item_manager.remove_item(input)

class TunnelStartTileData extends TrackedTileData:
	const MAX_DISTANCE : int = 5

	func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP) -> void:
		super(pos, type, manager, new_tilemap, dir)
		is_conveyor = true

	func update(_delta : float) -> void:
		var item : Item = item_manager.occupied_cells.get(cell_pos)
		if not item or item.is_moving:
			return

		# Looks up to MAX_DISTANCE cells away for a matching tunnel end
		for i : int in range(1, MAX_DISTANCE + 1):
			var check_cell : Vector2i = cell_pos + direction * i
			var target_tile : TrackedTileData = item_manager.tracked_tiles.get(check_cell)
			if target_tile and target_tile.tile_type == TileManager.Tile.TUNNEL_END and target_tile.direction == direction:
				if not item_manager.occupied_cells.has(check_cell):
					item_manager.occupied_cells.erase(cell_pos)
					item_manager.occupied_cells[check_cell] = item
					item.cell_pos = check_cell
					item.target_cell = check_cell
					item.position = tilemap.map_to_local(check_cell)
				return
