extends TileMapLayer

@export var tile_manager : TileManager
@export var selection_manager : SelectionManager
@export var progression_manager : ProgressionManager

var previous_mouse_cell_coord : Vector2i = Vector2i.MAX
var previous_direction : TileManager.Direction = TileManager.Direction.UP
var previous_tile : TileManager.Tile = TileManager.Tile.AIR
var previous_flipped : bool = false
var previous_mode : SelectionManager.Mode = SelectionManager.Mode.NONE
var clipboard_dirty : bool = false

func _ready() -> void:
	assert(tile_manager, "Tile Manager not found! Check the export")
	assert(selection_manager, "Selection Manager not found! Check the export")
	selection_manager.clipboard_updated.connect(_on_clipboard_updated)
	if progression_manager != null:
		progression_manager.tile_unlocked.connect(_on_tile_unlocked)

func _on_clipboard_updated() -> void:
	clipboard_dirty = true

func _on_tile_unlocked(_tile : TileManager.Tile) -> void:
	clipboard_dirty = true
	previous_tile = -1 as TileManager.Tile

func _is_unlocked(tile : TileManager.Tile) -> bool:
	if progression_manager == null:
		return true
	return progression_manager.is_tile_unlocked(tile)

func _process(_delta: float) -> void:
	var mouse_cell_coord : Vector2i = local_to_map(get_local_mouse_position())
	var mode : SelectionManager.Mode = selection_manager.mode

	if mode == SelectionManager.Mode.PASTING:
		if mouse_cell_coord != previous_mouse_cell_coord or mode != previous_mode or clipboard_dirty:
			clear()
			for item : SelectionManager.ClipboardItem in selection_manager.clipboard:
				if _is_unlocked(item.tile):
					var alt_tile : int = tile_manager.get_direction_transform(item.direction, item.is_flipped)
					set_cell(mouse_cell_coord + item.offset, item.tile, Vector2i.ZERO, alt_tile)
			previous_mouse_cell_coord = mouse_cell_coord
			previous_mode = mode
			clipboard_dirty = false
	elif mode == SelectionManager.Mode.NONE:
		if mouse_cell_coord != previous_mouse_cell_coord or tile_manager.direction != previous_direction or tile_manager.active_tile != previous_tile or tile_manager.is_flipped != previous_flipped or mode != previous_mode:
			clear()
			var active_tile : TileManager.Tile = tile_manager.active_tile
			if active_tile != TileManager.Tile.AIR and _is_unlocked(active_tile):
				var alt_tile : int = tile_manager.get_direction_transform()
				set_cell(mouse_cell_coord, active_tile, Vector2i.ZERO, alt_tile)
			
			previous_mouse_cell_coord = mouse_cell_coord
			previous_direction = tile_manager.direction
			previous_tile = tile_manager.active_tile
			previous_flipped = tile_manager.is_flipped
			previous_mode = mode
	else:
		if mode != previous_mode:
			clear()
			previous_mode = mode
