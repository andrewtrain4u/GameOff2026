extends Node2D

@export var tilemap : TileMapLayer
@export var selection_manager : SelectionManager
@export var fill_color : Color = Color(0.2, 0.6, 1.0, 0.25)
@export var border_color : Color = Color(0.2, 0.6, 1.0, 0.85)
@export var border_width : float = 2.0

func _ready() -> void:
	assert(tilemap, "TileMap node not found! Check the export")
	assert(selection_manager, "Selection Manager not found! Check the export")
	selection_manager.selection_updated.connect(queue_redraw)
	selection_manager.mode_changed.connect(_on_mode_changed)

func _on_mode_changed(_new_mode : SelectionManager.Mode) -> void:
	queue_redraw()

func _draw() -> void:
	if selection_manager.mode != SelectionManager.Mode.SELECTING_SECOND and selection_manager.mode != SelectionManager.Mode.SELECTED:
		return
	if not tilemap or not tilemap.tile_set:
		return

	var grid_rect : Rect2i = selection_manager.get_selection_rect()
	var cell_size : Vector2 = Vector2(tilemap.tile_set.tile_size)
	var top_left : Vector2 = tilemap.map_to_local(grid_rect.position) - (cell_size / 2.0)
	var size : Vector2 = Vector2(grid_rect.size) * cell_size
	var draw_rect_area : Rect2 = Rect2(top_left, size)

	draw_rect(draw_rect_area, fill_color, true)
	draw_rect(draw_rect_area, border_color, false, border_width)
