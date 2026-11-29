extends TileMapLayer

@export var tile_manager : TileManager
@export var selection_manager : SelectionManager
@export var tile_editor : TilemapEditor

var previous_mouse_cell_coord : Vector2i = Vector2i.MAX
var previous_direction : TileManager.Direction = TileManager.Direction.UP
var previous_tile : TileManager.Tile = TileManager.Tile.AIR
var previous_flipped : bool = false
var previous_mode : SelectionManager.Mode = SelectionManager.Mode.NONE
var clipboard_dirty : bool = false

func _ready() -> void:
	assert(tile_manager, "Tile Manager not found! Check the export")
	assert(selection_manager, "Selection Manager not found! Check the export")
	if tile_editor == null and get_parent() != null:
		tile_editor = get_parent().get_node_or_null("PlacementLayer/TileEditor") as TilemapEditor
	selection_manager.clipboard_updated.connect(_on_clipboard_updated)
	
func _on_clipboard_updated() -> void:
	clipboard_dirty = true

func _process(_delta: float) -> void:
	var mouse_cell_coord : Vector2i = local_to_map(get_local_mouse_position())
	var mode : SelectionManager.Mode = selection_manager.mode

	if mode == SelectionManager.Mode.PASTING:
		if mouse_cell_coord != previous_mouse_cell_coord or mode != previous_mode or clipboard_dirty:
			clear()
			var tracker : GoalTracker = tile_editor.goal_tracker if tile_editor != null else null
			for item : SelectionManager.ClipboardItem in selection_manager.clipboard:
				if tracker != null and not tracker.is_tile_unlocked(item.tile):
					continue
				var alt_tile : int = tile_manager.get_direction_transform(item.direction, item.is_flipped)
				set_cell(mouse_cell_coord + item.offset, item.tile, Vector2i.ZERO, alt_tile)
			previous_mouse_cell_coord = mouse_cell_coord
			previous_mode = mode
			clipboard_dirty = false
	elif mode == SelectionManager.Mode.NONE:
		var active_tile : TileManager.Tile = tile_manager.active_tile
		var preview_dir : TileManager.Direction = tile_manager.direction
		if tile_manager.is_conveyor_tile(active_tile) and tile_editor != null:
			preview_dir = tile_editor.get_effective_conveyor_direction(mouse_cell_coord, tile_manager.direction)

		if mouse_cell_coord != previous_mouse_cell_coord or preview_dir != previous_direction or active_tile != previous_tile or tile_manager.is_flipped != previous_flipped or mode != previous_mode:
			clear()
			if active_tile != TileManager.Tile.AIR:
				var alt_tile : int = tile_manager.get_direction_transform(preview_dir, tile_manager.is_flipped)
				set_cell(mouse_cell_coord, active_tile, Vector2i.ZERO, alt_tile)
			
			previous_mouse_cell_coord = mouse_cell_coord
			previous_direction = preview_dir
			previous_tile = active_tile
			previous_flipped = tile_manager.is_flipped
			previous_mode = mode
	else:
		if mode != previous_mode:
			clear()
			previous_mode = mode
