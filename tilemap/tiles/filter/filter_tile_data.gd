extends TrackedTileData
class_name FilterTileData

const TILE : TileManager.Tile = TileManager.Tile.FILTER
const COMPACT_SIZE := Vector2(10.0, 40.0)
const EXPANDED_MIN_SIZE := Vector2(64.0, 48.0)
const COMPACT_FONT_SIZE : int = 12
const EXPANDED_FONT_SIZE : int = 18
const FILTER_THEME : Theme = preload("res://tilemap/tiles/filter/filter_theme.tres")
const COST := 30
const TOOLTIP := "Outputs items not matching the fliter text to the side, while letting matching items through."

var filter_text : String = ""
var line_edit : LineEdit
var line_edit_cell := Vector2i(-1, 0)
var _is_expanded : bool = false

func _init(pos : Vector2i, type : TileManager.Tile, manager : ItemManager, new_tilemap : TileMapLayer, dir : Vector2i = Vector2i.UP, flipped : bool = false) -> void:
	super(pos, type, manager, new_tilemap, dir, flipped)
	is_conveyor = true
	cost = COST
	tooltip = TOOLTIP
	_setup_gui()

func _setup_gui() -> void:
	line_edit = LineEdit.new()
	line_edit.placeholder_text = "Filter"
	line_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	line_edit.expand_to_text_length = false
	line_edit.visible = true
	line_edit.z_index = 10
	line_edit.text_changed.connect(_on_text_changed)
	line_edit.text_submitted.connect(_on_text_submitted)
	line_edit.theme = FILTER_THEME
	item_manager.add_child(line_edit)
	_apply_box_layout(false)

func set_filter_text(new_text : String) -> void:
	filter_text = new_text
	if is_instance_valid(line_edit):
		line_edit.text = new_text
		_apply_box_layout(_is_expanded)

func _on_text_changed(new_text : String) -> void:
	filter_text = new_text
	_apply_box_layout(_is_expanded)

func _on_text_submitted(_new_text : String) -> void:
	if is_instance_valid(line_edit):
		line_edit.release_focus()

func _apply_box_layout(expanded : bool) -> void:
	if not is_instance_valid(line_edit):
		return
	_is_expanded = expanded
	var cell_center : Vector2 = tilemap.map_to_local(get_global_cell(line_edit_cell))
	if expanded:
		line_edit.placeholder_text = "Filter"
		line_edit.add_theme_font_size_override("font_size", EXPANDED_FONT_SIZE)
		line_edit.expand_to_text_length = true
		line_edit.custom_minimum_size = EXPANDED_MIN_SIZE
		line_edit.z_index = 20
		line_edit.reset_size()
		var font : Font = line_edit.get_theme_font("font")
		var display_str : String = filter_text if not filter_text.is_empty() else line_edit.placeholder_text
		var text_width : float = EXPANDED_MIN_SIZE.x
		if font != null:
			text_width = font.get_string_size(display_str, HORIZONTAL_ALIGNMENT_CENTER, -1, EXPANDED_FONT_SIZE).x + 24.0
		var target_width : float = maxf(EXPANDED_MIN_SIZE.x, maxf(line_edit.size.x, text_width))
		line_edit.size = Vector2(target_width, EXPANDED_MIN_SIZE.y)
	else:
		line_edit.placeholder_text = "..."
		line_edit.add_theme_font_size_override("font_size", COMPACT_FONT_SIZE)
		line_edit.expand_to_text_length = false
		line_edit.custom_minimum_size = Vector2.ZERO
		line_edit.z_index = 10
		line_edit.size = COMPACT_SIZE
	line_edit.position = cell_center - line_edit.size / 2.0

func get_output_direction(item : Item) -> Vector2i:
	if item and item.text == filter_text:
		return direction
	return get_global_cell(Vector2i.RIGHT) - cell_pos

func on_item_routed(_item : Item, _chosen_dir : Vector2i) -> void:
	play_trigger_sfx(cell_pos)

func update(_delta : float) -> void:
	if not is_instance_valid(line_edit):
		return
	var mouse_cell : Vector2i = tilemap.local_to_map(tilemap.get_local_mouse_position())
	var is_hovered : bool = (mouse_cell == get_global_cell(line_edit_cell)) or (line_edit.get_viewport().gui_get_hovered_control() == line_edit)
	var should_expand : bool = is_hovered or line_edit.has_focus()
	if should_expand != _is_expanded:
		_apply_box_layout(should_expand)

func destroy() -> void:
	if is_instance_valid(line_edit):
		line_edit.queue_free()

func serialize() -> Dictionary:
	return {
		"filter_text" : filter_text
	}

func deserialize(state : Dictionary) -> void:
	set_filter_text(String(state.get("filter_text", "")))
