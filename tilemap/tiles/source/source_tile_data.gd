extends TrackedTileData
class_name SourceTileData

const TILE : TileManager.Tile = TileManager.Tile.SOURCE
const SPAWN_INTERVAL : float = 1
const COST := 10
const TOOLTIP := "Spawns single letters on top of it based on the rock beneath it."
var cooldown : float = SPAWN_INTERVAL
var spawn_string : String = "a"

func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	cost = COST
	tooltip = TOOLTIP
	is_conveyor = true
	spawn_string = item_manager.get_ore_letter_at(cell_pos)

func update(delta : float) -> void:
	if spawn_string.is_empty():
		return
	cooldown -= delta
	if cooldown <= 0.0:
		if item_manager.can_spawn_item_at(cell_pos):
			item_manager.create_new_item(cell_pos, spawn_string, cell_pos)
			play_trigger_sfx()
			cooldown = SPAWN_INTERVAL
		else:
			cooldown = 0.0
