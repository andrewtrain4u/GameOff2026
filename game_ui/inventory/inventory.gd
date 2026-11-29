extends TabContainer

@export var tile_manager : TileManager
@export var goal_tracker : GoalTracker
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

	_bind_goal_tracker()
	if goal_tracker == null:
		_bind_goal_tracker.call_deferred()

func _bind_goal_tracker() -> void:
	if goal_tracker == null:
		goal_tracker = get_tree().get_first_node_in_group(&"goal_tracker") as GoalTracker
	if goal_tracker != null:
		if not goal_tracker.unlocked_tiles_changed.is_connected(_on_unlocked_tiles_changed):
			goal_tracker.unlocked_tiles_changed.connect(_on_unlocked_tiles_changed)
	_refresh_unlocked_tiles()

func _on_unlocked_tiles_changed() -> void:
	_refresh_unlocked_tiles()

func _refresh_unlocked_tiles() -> void:
	for button : InventoryButton in _buttons:
		if goal_tracker != null:
			button.visible = goal_tracker.is_tile_unlocked(button.tile)
		else:
			button.visible = true

	if tile_manager != null and goal_tracker != null and tile_manager.active_tile != TileManager.Tile.AIR:
		if not goal_tracker.is_tile_unlocked(tile_manager.active_tile):
			tile_manager.active_tile = TileManager.Tile.AIR

	_update_tab_visibility()

func _has_visible_buttons(container : Control) -> bool:
	if container == null:
		return false
	for child : Node in container.get_children():
		if child is CanvasItem and (child as CanvasItem).visible:
			return true
	return false

func _update_tab_visibility() -> void:
	var movement_has_tiles : bool = _has_visible_buttons(movement_hbox)
	var processing_has_tiles : bool = _has_visible_buttons(processing_hbox)

	if movement_hbox != null:
		var movement_tab : int = get_tab_idx_from_control(movement_hbox)
		if movement_tab != -1:
			set_tab_hidden(movement_tab, not movement_has_tiles)

	if processing_hbox != null:
		var processing_tab : int = get_tab_idx_from_control(processing_hbox)
		if processing_tab != -1:
			set_tab_hidden(processing_tab, not processing_has_tiles)

	var any_visible : bool = movement_has_tiles or processing_has_tiles
	visible = any_visible
	if any_visible and current_tab >= 0 and current_tab < get_tab_count() and is_tab_hidden(current_tab):
		for i : int in range(get_tab_count()):
			if not is_tab_hidden(i):
				current_tab = i
				break
