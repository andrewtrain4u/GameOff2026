extends Button
class_name InventoryButton

@export var tile_manager : TileManager
@export var selection_manager : SelectionManager
@export var tile : TileManager.Tile

func _ready() -> void:
	assert(tile_manager, "Tile Manager not found! Is the export for the button scene configured right?")
	
	icon = tile_manager.get_tile_texture(tile)
	var tile_key : Variant = TileManager.Tile.find_key(tile)
	text = String(tile_key).capitalize() if tile_key != null else ""

func _on_button_up() -> void:
	tile_manager.active_tile = tile
	if selection_manager:
		selection_manager.cancel()
