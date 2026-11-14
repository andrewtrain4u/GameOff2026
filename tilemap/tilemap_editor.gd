extends Node2D

signal tile_placed(tile : TileManager.Tile, cell_coords : Vector2i, direction : Vector2i, is_flipped : bool, filter_text : String)
signal tile_removed(tile : TileManager.Tile, cell_coords : Vector2i)

@export var tilemap : TileMapLayer
@export var tile_manager : TileManager
@export var selection_manager : SelectionManager
@export var item_manager : ItemManager

const MAX_TILE_SIZE : Vector2i = Vector2i(5, 5)

func _ready() -> void:
	assert(tilemap, "TileMap node not found! Check the export")
	assert(tile_manager, "Tile Manager not found! Check the export")
	assert(selection_manager, "Selection Manager not found! Check the export")
	assert(item_manager, "Item Manager not found! Check the export")

func _process(_delta: float) -> void:
	var viewport : Viewport = get_viewport()
	var hovered_control : Control = viewport.gui_get_hovered_control()
	var focus_owner : Control = viewport.gui_get_focus_owner()
	
	if Input.is_action_just_pressed("Place") and focus_owner is LineEdit and hovered_control != focus_owner:
		focus_owner.release_focus()
		focus_owner = null
	
	var is_interacting_with_ui : bool = hovered_control != null or focus_owner is LineEdit
	if is_interacting_with_ui:
		return

	var cell_coords : Vector2i = tilemap.local_to_map(get_local_mouse_position())

	if Input.is_action_just_pressed("Paste"):
		selection_manager.start_pasting()

	match selection_manager.mode:
		SelectionManager.Mode.SELECTING_FIRST:
			if Input.is_action_just_pressed("Place"):
				selection_manager.set_first_point(cell_coords)
			elif Input.is_action_just_pressed("Delete"):
				selection_manager.cancel()

		SelectionManager.Mode.SELECTING_SECOND:
			selection_manager.update_second_point(cell_coords)
			if Input.is_action_just_pressed("Place"):
				selection_manager.confirm_second_point(cell_coords)
			elif Input.is_action_just_pressed("Delete"):
				selection_manager.cancel()

		SelectionManager.Mode.SELECTED:
			if Input.is_action_just_pressed("Copy"):
				copy_selection(false)
			elif Input.is_action_just_pressed("Cut"):
				copy_selection(true)
			elif Input.is_action_just_pressed("Place"):
				selection_manager.set_first_point(cell_coords)
			elif Input.is_action_just_pressed("Delete"):
				selection_manager.cancel()

		SelectionManager.Mode.PASTING:
			if Input.is_action_just_pressed("Rotate"):
				selection_manager.rotate_clipboard(tile_manager)
			if Input.is_action_just_pressed("Flip"):
				selection_manager.flip_clipboard()
			if Input.is_action_just_pressed("Place"):
				paste_clipboard(cell_coords)
			elif Input.is_action_just_pressed("Delete"):
				selection_manager.cancel()

		SelectionManager.Mode.NONE:
			if Input.is_action_pressed("Place"):
				var active_tile : TileManager.Tile = tile_manager.active_tile
				if can_place_tile(cell_coords, active_tile, tile_manager.direction, tile_manager.is_flipped):
					var alt_tile : int = tile_manager.get_direction_transform()
					tilemap.set_cell(cell_coords, active_tile, Vector2i.ZERO, alt_tile)
					tile_placed.emit(active_tile, cell_coords, tile_manager.get_direction_vector(), tile_manager.is_flipped, "")
			
			if Input.is_action_pressed("Delete"):
				delete_tile(cell_coords)
			
			if Input.is_action_just_pressed("Rotate"):
				tile_manager.rotate_active_tile()
			
			if Input.is_action_just_pressed("Flip"):
				tile_manager.flip_active_tile()

func copy_selection(cut : bool = false) -> void:
	var rect : Rect2i = selection_manager.get_selection_rect()
	var center : Vector2i = (rect.position + rect.end - Vector2i.ONE) / 2
	var origins : Dictionary[Vector2i, bool] = {}

	for x : int in range(rect.position.x, rect.end.x):
		for y : int in range(rect.position.y, rect.end.y):
			var origin : Variant = get_large_tile_origin(Vector2i(x, y))
			if origin != null:
				origins[origin as Vector2i] = true

	selection_manager.clipboard.clear()
	for origin_coords : Vector2i in origins.keys():
		var tile : TileManager.Tile = tilemap.get_cell_source_id(origin_coords) as TileManager.Tile
		if tile == TileManager.Tile.AIR or tile == -1:
			continue
		var alt_tile : int = tilemap.get_cell_alternative_tile(origin_coords)
		var dir : TileManager.Direction = tile_manager.get_direction_from_transform(alt_tile)
		var flipped : bool = tile_manager.is_transform_flipped(alt_tile)
		var filter_text : String = item_manager.get_filter_text_at(origin_coords)
		var item := SelectionManager.ClipboardItem.new(origin_coords - center, tile, dir, flipped, filter_text)
		selection_manager.clipboard.append(item)

	if cut:
		for origin_coords : Vector2i in origins.keys():
			delete_tile(origin_coords)
		selection_manager.cancel()

	selection_manager.clipboard_updated.emit()

func paste_clipboard(center_coords : Vector2i) -> void:
	for item : SelectionManager.ClipboardItem in selection_manager.clipboard:
		var target_coords : Vector2i = center_coords + item.offset
		if can_place_tile(target_coords, item.tile, item.direction, item.is_flipped):
			var alt_tile : int = tile_manager.get_direction_transform(item.direction, item.is_flipped)
			tilemap.set_cell(target_coords, item.tile, Vector2i.ZERO, alt_tile)
			tile_placed.emit(item.tile, target_coords, tile_manager.get_direction_vector(item.direction), item.is_flipped, item.filter_text)

func can_place_tile(cell_coords : Vector2i, tile : TileManager.Tile, dir : TileManager.Direction = tile_manager.direction, flipped : bool = tile_manager.is_flipped) -> bool:
	var tile_rect : Rect2 = tile_manager.get_tile_rect(tile, dir, flipped)
	tile_rect.position += Vector2(cell_coords)
	
	for x : int in range(int(tile_rect.position.x), int(tile_rect.end.x)):
		for y : int in range(int(tile_rect.position.y), int(tile_rect.end.y)):
			if is_cell_in_large_tile(Vector2i(x, y)):
				return false
	return true

func delete_tile(cell_coords : Vector2i) -> void:
	var origin : Variant = get_large_tile_origin(cell_coords)
	if origin != null:
		var origin_coords : Vector2i = origin as Vector2i
		var removed_tile : TileManager.Tile = tilemap.get_cell_source_id(origin_coords) as TileManager.Tile
		tilemap.erase_cell(origin_coords)
		tile_removed.emit(removed_tile, origin_coords)

func is_cell_in_large_tile(cell_coords : Vector2i) -> bool:
	return get_large_tile_origin(cell_coords) != null

func get_large_tile_origin(cell_coords : Vector2i) -> Variant:
	# Iterates over the possible space a large tile could be
	for x : int in range(-MAX_TILE_SIZE.x, MAX_TILE_SIZE.x + 1):
		for y : int in range(-MAX_TILE_SIZE.y, MAX_TILE_SIZE.y + 1):
			var check_coords : Vector2i = cell_coords + Vector2i(x, y)
			var tile : TileManager.Tile = tilemap.get_cell_source_id(check_coords) as TileManager.Tile
			#print(tile)
			if (tile == TileManager.Tile.AIR or tile == -1):
				continue
			# Gets the direction and flip state
			var alt_tile : int = tilemap.get_cell_alternative_tile(check_coords)
			var dir : TileManager.Direction = tile_manager.get_direction_from_transform(alt_tile)
			var flipped : bool = tile_manager.is_transform_flipped(alt_tile)
			
			var tile_rect : Rect2 = tile_manager.get_tile_rect(tile, dir, flipped)
			tile_rect.position += Vector2(check_coords)
			if tile_rect.has_point(Vector2(cell_coords)):
				return check_coords
				
	return null
