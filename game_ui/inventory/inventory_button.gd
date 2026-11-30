extends Button
class_name InventoryButton

@export var tile_manager : TileManager
@export var selection_manager : SelectionManager
@export var tile : TileManager.Tile
@export var cost_label : Label

func _ready() -> void:
	assert(tile_manager, "Tile Manager not found! Is the export for the button scene configured right?")
	
	icon = tile_manager.get_tile_texture(tile)
	var tile_key : Variant = TileManager.Tile.find_key(tile)
	text = String(tile_key).capitalize() if tile_key != null else ""
	if cost_label != null:
		cost_label.text = str(tile_manager.get_tile_cost(tile))
	tooltip_text = tile_manager.get_tile_tooltip(tile)
	
	
func _on_button_up() -> void:
	tile_manager.active_tile = tile
	if selection_manager:
		selection_manager.cancel()

func _make_custom_tooltip(for_text: String) -> Object:
	var label := Label.new()
	label.text = for_text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = 250 # Required so the label knows when to wrap
	label.theme = theme
	return label
