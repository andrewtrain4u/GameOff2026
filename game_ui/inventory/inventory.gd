extends TabContainer

@export var tile_manager : TileManager
@export var selection_manager : SelectionManager
@export var button_scene : PackedScene
@export_group("Movement")
@export var movement_hbox : HBoxContainer
@export var movement_tiles : Array[TileManager.Tile]
@export_group("Processing")
@export var processing_hbox : HBoxContainer
@export var processing_tiles : Array[TileManager.Tile]

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	for tile in movement_tiles:
		var new_button := button_scene.instantiate()
		new_button.tile = tile
		movement_hbox.add_child(new_button)
	
	for tile in processing_tiles:
		var new_button := button_scene.instantiate()
		new_button.tile = tile
		processing_hbox.add_child(new_button)

func _on_select_button_pressed() -> void:
	if selection_manager:
		selection_manager.start_selection()

func _on_paste_button_pressed() -> void:
	if selection_manager:
		selection_manager.start_pasting()
