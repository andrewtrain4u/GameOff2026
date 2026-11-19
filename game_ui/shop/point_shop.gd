extends PanelContainer
class_name PointShop

@export var progression_manager : ProgressionManager
@export var tile_manager : TileManager
@export var extra_shop_items : Array[ShopItem] = []
@export var header_bar : Control
@export var points_label : Label
@export var stats_label : Label
@export var close_button : Button
@export var shop_tabs : TabContainer
@export var tiles_list : VBoxContainer
@export var upgrades_list : VBoxContainer
@export var shop_font : Font

class ShopRowRefs extends RefCounted:
	var item : ShopItem
	var status_label : Label
	var buy_button : Button

var _rows : Array[ShopRowRefs] = []
var _dragging : bool = false
var _drag_offset : Vector2 = Vector2.ZERO

func _ready() -> void:
	assert(progression_manager, "Progression Manager not found! Check the export")
	assert(tile_manager, "Tile Manager not found! Check the export")

	if close_button:
		close_button.pressed.connect(close_shop)
	if header_bar:
		header_bar.gui_input.connect(_on_header_gui_input)

	progression_manager.points_changed.connect(_on_progression_updated_points)
	progression_manager.tile_unlocked.connect(_on_progression_updated_tile)
	progression_manager.upgrades_changed.connect(_refresh_ui)

	_build_shop_rows()
	_refresh_ui()

func _unhandled_input(event : InputEvent) -> void:
	if visible and event is InputEventKey:
		var key_event : InputEventKey = event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			close_shop()
			get_viewport().set_input_as_handled()

func toggle_shop() -> void:
	if visible:
		close_shop()
	else:
		open_shop()

func open_shop() -> void:
	_refresh_ui()
	visible = true

func close_shop() -> void:
	visible = false
	_dragging = false

func _on_header_gui_input(event : InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb : InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_offset = get_global_mouse_position() - global_position
			else:
				_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		var viewport_size : Vector2 = get_viewport_rect().size
		var target_pos : Vector2 = get_global_mouse_position() - _drag_offset
		target_pos.x = clampf(target_pos.x, 0.0, maxf(0.0, viewport_size.x - size.x))
		target_pos.y = clampf(target_pos.y, 0.0, maxf(0.0, viewport_size.y - size.y))
		global_position = target_pos

func _get_all_shop_items() -> Array[ShopItem]:
	var combined : Array[ShopItem] = []
	if progression_manager != null:
		for item : ShopItem in progression_manager.shop_items:
			if item != null:
				combined.append(item)
	for item : ShopItem in extra_shop_items:
		if item != null and not combined.has(item):
			combined.append(item)
	return combined

func _build_shop_rows() -> void:
	_rows.clear()
	if tiles_list:
		for child : Node in tiles_list.get_children():
			child.queue_free()
	if upgrades_list:
		for child : Node in upgrades_list.get_children():
			child.queue_free()

	var items : Array[ShopItem] = _get_all_shop_items()
	var tile_count : int = 0
	var upgrade_count : int = 0

	for item : ShopItem in items:
		var card : PanelContainer = _create_item_card(item)
		if item.is_tile_unlock():
			if tiles_list:
				tiles_list.add_child(card)
				tile_count += 1
		else:
			if upgrades_list:
				upgrades_list.add_child(card)
				upgrade_count += 1

	if shop_tabs:
		if shop_tabs.get_tab_count() >= 2:
			shop_tabs.set_tab_hidden(0, tile_count == 0)
			shop_tabs.set_tab_hidden(1, upgrade_count == 0)
			if tile_count == 0 and upgrade_count > 0:
				shop_tabs.current_tab = 1
			elif tile_count > 0:
				shop_tabs.current_tab = 0

func _create_item_card(item : ShopItem) -> PanelContainer:
	var card := PanelContainer.new()
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.97, 0.97, 0.97, 1.0)
	card_style.border_color = Color(0.0, 0.0, 0.0, 1.0)
	card_style.set_border_width_all(2)
	card_style.set_corner_radius_all(6)
	card_style.content_margin_left = 12.0
	card_style.content_margin_right = 12.0
	card_style.content_margin_top = 10.0
	card_style.content_margin_bottom = 10.0
	card.add_theme_stylebox_override("panel", card_style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	card.add_child(hbox)

	var tex : Texture2D = item.get_display_icon(tile_manager)
	if tex != null:
		var icon_rect := TextureRect.new()
		icon_rect.texture = tex
		icon_rect.custom_minimum_size = Vector2(48.0, 48.0)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hbox.add_child(icon_rect)

	var info_vbox := VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(info_vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	info_vbox.add_child(top_row)

	var title_label := Label.new()
	title_label.text = item.get_display_name(tile_manager)
	title_label.add_theme_color_override("font_color", Color(0.0, 0.0, 0.0, 1.0))
	title_label.add_theme_font_size_override("font_size", 18)
	if shop_font:
		title_label.add_theme_font_override("font", shop_font)
	top_row.add_child(title_label)

	var status_label := Label.new()
	status_label.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3, 1.0))
	status_label.add_theme_font_size_override("font_size", 14)
	if shop_font:
		status_label.add_theme_font_override("font", shop_font)
	top_row.add_child(status_label)

	var desc_text : String = item.get_display_description()
	if not desc_text.is_empty():
		var desc_label := Label.new()
		desc_label.text = desc_text
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_label.add_theme_color_override("font_color", Color(0.25, 0.25, 0.25, 1.0))
		desc_label.add_theme_font_size_override("font_size", 14)
		info_vbox.add_child(desc_label)

	var buy_button := Button.new()
	buy_button.custom_minimum_size = Vector2(120.0, 40.0)
	buy_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if shop_font:
		buy_button.add_theme_font_override("font", shop_font)
	buy_button.pressed.connect(_on_buy_pressed.bind(item))
	hbox.add_child(buy_button)

	var refs := ShopRowRefs.new()
	refs.item = item
	refs.status_label = status_label
	refs.buy_button = buy_button
	_rows.append(refs)

	return card

func _on_buy_pressed(item : ShopItem) -> void:
	if item.purchase(progression_manager):
		_refresh_ui()

func _on_progression_updated_points(_new_points : int) -> void:
	_refresh_ui()

func _on_progression_updated_tile(_tile : TileManager.Tile) -> void:
	_refresh_ui()

func _refresh_ui() -> void:
	if progression_manager == null:
		return

	if points_label:
		points_label.text = "Points: %d" % progression_manager.get_points()

	if stats_label:
		var speed_pct : int = int(roundf(progression_manager.get_speed_multiplier() * 100.0))
		var tunnel_dist : int = TrackedTileData.TunnelStartTileData.MAX_DISTANCE + progression_manager.get_tunnel_range_bonus()
		stats_label.text = "Speed: %d%%   |   Tunnel Range: %d" % [speed_pct, tunnel_dist]

	for row : ShopRowRefs in _rows:
		row.status_label.text = "(%s)" % row.item.get_status_text(progression_manager)
		if row.item.is_maxed_or_owned(progression_manager):
			row.buy_button.text = "Unlocked" if row.item.is_tile_unlock() else "Maxed"
			row.buy_button.disabled = true
		else:
			var cost : int = row.item.get_current_cost(progression_manager)
			row.buy_button.text = "%d pts" % cost
			row.buy_button.disabled = not row.item.can_purchase(progression_manager)
