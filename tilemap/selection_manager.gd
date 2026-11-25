extends Resource
class_name SelectionManager

signal mode_changed(new_mode : Mode)
signal selection_updated
signal selection_cost_changed(new_cost : int)
signal clipboard_updated

enum Mode {
	NONE,
	SELECTING,
	SELECTED,
	PASTING,
}

class ClipboardItem extends RefCounted:
	var offset : Vector2i
	var tile : TileManager.Tile
	var direction : TileManager.Direction
	var is_flipped : bool
	var filter_text : String

	func _init(p_offset : Vector2i, p_tile : TileManager.Tile, p_dir : TileManager.Direction, p_flipped : bool, p_filter_text : String = "") -> void:
		offset = p_offset
		tile = p_tile
		direction = p_dir
		is_flipped = p_flipped
		filter_text = p_filter_text

var mode : Mode = Mode.NONE:
	set(value):
		if mode != value:
			mode = value
			mode_changed.emit(mode)
			selection_updated.emit()

var selection_cost : int = 0:
	set(value):
		if selection_cost != value:
			selection_cost = value
			selection_cost_changed.emit(selection_cost)

var point_1 : Vector2i = Vector2i.ZERO
var point_2 : Vector2i = Vector2i.ZERO
var clipboard : Array[ClipboardItem] = []

func start_pasting() -> void:
	if not clipboard.is_empty():
		mode = Mode.PASTING

func cancel() -> void:
	mode = Mode.NONE
	selection_cost = 0

func begin_drag_selection(cell : Vector2i) -> void:
	point_1 = cell
	point_2 = cell
	mode = Mode.SELECTING
	selection_updated.emit()

func update_drag_selection(cell : Vector2i) -> void:
	if point_2 != cell:
		point_2 = cell
		selection_updated.emit()

func end_drag_selection(cell : Vector2i) -> void:
	point_2 = cell
	mode = Mode.SELECTED
	selection_updated.emit()

func get_selection_rect() -> Rect2i:
	var min_pos : Vector2i = Vector2i(mini(point_1.x, point_2.x), mini(point_1.y, point_2.y))
	var max_pos : Vector2i = Vector2i(maxi(point_1.x, point_2.x), maxi(point_1.y, point_2.y))
	return Rect2i(min_pos, (max_pos - min_pos) + Vector2i.ONE)

func get_clipboard_cost(tile_manager : TileManager) -> int:
	if tile_manager == null:
		return 0
	var total : int = 0
	for item : ClipboardItem in clipboard:
		total += tile_manager.get_tile_cost(item.tile)
	return total

func rotate_clipboard(tile_manager : TileManager, ccw : bool = false) -> void:
	if clipboard.is_empty():
		return
	for item : ClipboardItem in clipboard:
		if ccw:
			item.offset = Vector2i(item.offset.y, -item.offset.x)
		else:
			item.offset = Vector2i(-item.offset.y, item.offset.x)
		item.direction = tile_manager.rotate_direction(item.direction, ccw)
	clipboard_updated.emit()

func flip_clipboard() -> void:
	if clipboard.is_empty():
		return
	for item : ClipboardItem in clipboard:
		item.offset.x = -item.offset.x
		item.is_flipped = not item.is_flipped
		if item.direction == TileManager.Direction.RIGHT:
			item.direction = TileManager.Direction.LEFT
		elif item.direction == TileManager.Direction.LEFT:
			item.direction = TileManager.Direction.RIGHT
	clipboard_updated.emit()
