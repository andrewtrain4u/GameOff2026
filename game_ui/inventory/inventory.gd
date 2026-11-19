extends TabContainer

@export var tile_manager : TileManager
@export var progression_manager : ProgressionManager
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

	if progression_manager != null:
		progression_manager.tile_unlocked.connect(_on_tile_unlocked)
		if tile_manager != null and not progression_manager.is_tile_unlocked(tile_manager.active_tile):
			tile_manager.active_tile = TileManager.Tile.AIR

	_refresh_visibility()

func _on_tile_unlocked(_tile : TileManager.Tile) -> void:
	_refresh_visibility()

func _refresh_visibility() -> void:
	for button : InventoryButton in _buttons:
		var unlocked : bool = progression_manager == null or progression_manager.is_tile_unlocked(button.tile)
		button.visible = unlocked

	var first_visible_tab : int = -1
	for tab_idx : int in range(get_tab_count()):
		var tab_control : Control = get_tab_control(tab_idx)
		if tab_control == null:
			continue
		var has_visible_button : bool = false
		for child : Node in tab_control.get_children():
			if child is Control and (child as Control).visible:
				has_visible_button = true
				break
		set_tab_hidden(tab_idx, not has_visible_button)
		if has_visible_button and first_visible_tab == -1:
			first_visible_tab = tab_idx

	if first_visible_tab == -1:
		visible = false
	else:
		visible = true
		if current_tab < 0 or current_tab >= get_tab_count() or is_tab_hidden(current_tab):
			current_tab = first_visible_tab
