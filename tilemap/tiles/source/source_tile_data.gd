extends TrackedTileData
class_name SourceTileData

const TILE : TileManager.Tile = TileManager.Tile.SOURCE
const SPAWN_INTERVAL : float = 1
const COST := 5
var cooldown : float = SPAWN_INTERVAL
var spawn_string : String = "a"

func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST
	spawn_string = item_manager.get_ore_letter_at(cell_pos)

func update(delta : float) -> void:
	if spawn_string.is_empty():
		return
	cooldown -= delta
	if cooldown <= 0.0:
		var spawn_cell : Vector2i = cell_pos + direction
		if item_manager.can_spawn_item_at(spawn_cell):
			item_manager.create_new_item(spawn_cell, spawn_string)
			cooldown = SPAWN_INTERVAL
		else:
			cooldown = 0.0
