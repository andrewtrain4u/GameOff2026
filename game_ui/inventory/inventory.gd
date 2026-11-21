extends TabContainer

@export var tile_manager : TileManager
@export var button_scene : PackedScene
@export_group("Movement")
@export var movement_hbox : HBoxContainer
@export var movement_tiles : Array[TileManager.Tile]
@export_group("Processing")
@export var processing_hbox : HBoxContainer
@export var processing_tiles : Array[TileManager.Tile]

var _buttons : Array[InventoryButton] = []

func _ready() -> void:
	for tile : TileManager.Tile in movement_tiles:
		var new_button : InventoryButton = button_scene.instantiate() as InventoryButton
		new_button.tile = tile
		movement_hbox.add_child(new_button)
		_buttons.append(new_button)
	
	for tile : TileManager.Tile in processing_tiles:
		var new_button : InventoryButton = button_scene.instantiate() as InventoryButton
		new_button.tile = tile
		processing_hbox.add_child(new_button)
		_buttons.append(new_button)
