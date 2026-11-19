extends Node2D

signal tile_placed(tile : TileManager.Tile, cell_coords : Vector2i, direction : Vector2i, is_flipped : bool, filter_text : String)
signal tile_removed(tile : TileManager.Tile, cell_coords : Vector2i)

@export var tilemap : TileMapLayer
@export var ore_layer : TileMapLayer
@export var tile_manager : TileManager
@export var selection_manager : SelectionManager
@export var progression_manager : ProgressionManager
@export var item_manager : ItemManager
@export var particle_player : ParticlePlayer
@export var placement_delay : float = 0.15

const MAX_TILE_SIZE : Vector2i = Vector2i(5, 5)

class PendingPlacement:
	var tile : TileManager.Tile
	var cell_coords : Vector2i
	var direction : TileManager.Direction
	var is_flipped : bool
	var filter_text : String
	var time_remaining : float
	var rect : Rect2

	func _init(p_tile : TileManager.Tile, p_coords : Vector2i, p_dir : TileManager.Direction, p_flipped : bool, p_filter : String, p_delay : float, p_rect : Rect2) -> void:
		tile = p_tile
		cell_coords = p_coords
		direction = p_dir
		is_flipped = p_flipped
		filter_text = p_filter
		time_remaining = p_delay
		rect = p_rect

var pending_placements : Array[PendingPlacement] = []

func _ready() -> void:
	assert(tilemap, "TileMap node not found! Check the export")
	assert(ore_layer, "OreLayer node not found! Check the export")
	assert(tile_manager, "Tile Manager not found! Check the export")
	assert(selection_manager, "Selection Manager not found! Check the export")
	assert(item_manager, "Item Manager not found! Check the export")
	
	if progression_manager != null and not progression_manager.is_tile_unlocked(tile_manager.active_tile):
		tile_manager.active_tile = TileManager.Tile.AIR

func _process(delta: float) -> void:
	_update_pending_placements(delta)

	var viewport : Viewport = get_viewport()
	var hovered_control : Control = viewport.gui_get_hovered_control()
	var focus_owner : Control = viewport.gui_get_focus_owner()
	
	if Input.is_action_just_pressed("Place") and focus_owner is LineEdit and hovered_control != focus_owner:
		focus_owner.release_focus()
		focus_owner = null
	
	var is_interacting_with_ui : bool = hovered_control != null or focus_owner is LineEdit
	var cell_coords : Vector2i = tilemap.local_to_map(get_local_mouse_position())

	if selection_manager.mode == SelectionManager.Mode.SELECTING:
		if Input.is_action_just_pressed("Clear"):
			selection_manager.cancel()
			tile_manager.active_tile = TileManager.Tile.AIR
			return
		if Input.is_action_pressed("Place"):
			selection_manager.update_drag_selection(cell_coords)
		else:
			selection_manager.end_drag_selection(cell_coords)
		return

	if is_interacting_with_ui:
		return

	if Input.is_action_just_pressed("Clear"):
		selection_manager.cancel()
		tile_manager.active_tile = TileManager.Tile.AIR
		return

	if Input.is_key_pressed(KEY_SHIFT) and Input.is_action_just_pressed("Place"):
		selection_manager.begin_drag_selection(cell_coords)
		return

	if Input.is_action_just_pressed("Paste"):
		selection_manager.start_pasting()

	match selection_manager.mode:
		SelectionManager.Mode.SELECTED:
			if Input.is_action_just_pressed("Copy"):
				copy_selection(false)
			elif Input.is_action_just_pressed("Cut"):
				copy_selection(true)
			elif Input.is_action_just_pressed("Place") or Input.is_action_just_pressed("Delete"):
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
			if Input.is_action_pressed("Place") and not Input.is_key_pressed(KEY_SHIFT):
				var active_tile : TileManager.Tile = tile_manager.active_tile
				if active_tile != TileManager.Tile.AIR and can_place_tile(cell_coords, active_tile, tile_manager.direction, tile_manager.is_flipped):
					queue_tile_placement(active_tile, cell_coords, tile_manager.direction, tile_manager.is_flipped, "")
			
			if Input.is_action_pressed("Delete"):
				delete_tile(cell_coords)
			
			if Input.is_action_just_pressed("Rotate"):
				tile_manager.rotate_active_tile()
			
			if Input.is_action_just_pressed("Flip"):
				tile_manager.flip_active_tile()

func queue_tile_placement(tile : TileManager.Tile, cell_coords : Vector2i, dir : TileManager.Direction, flipped : bool, filter_text : String = "") -> void:
	if particle_player != null:
		particle_player.play_placement_particles(tile, cell_coords, dir, flipped)
	
	if placement_delay <= 0.0:
		_finalize_tile_placement(tile, cell_coords, dir, flipped, filter_text)
		return
	
	var tile_rect : Rect2 = tile_manager.get_tile_rect(tile, dir, flipped)
	tile_rect.position += Vector2(cell_coords)
	var pending := PendingPlacement.new(tile, cell_coords, dir, flipped, filter_text, placement_delay, tile_rect)
	pending_placements.append(pending)

func _update_pending_placements(delta : float) -> void:
	for i : int in range(pending_placements.size() - 1, -1, -1):
		var pending : PendingPlacement = pending_placements[i]
		pending.time_remaining -= delta
		if pending.time_remaining <= 0.0:
			pending_placements.remove_at(i)
			_finalize_tile_placement(pending.tile, pending.cell_coords, pending.direction, pending.is_flipped, pending.filter_text)

func _finalize_tile_placement(tile : TileManager.Tile, cell_coords : Vector2i, dir : TileManager.Direction, flipped : bool, filter_text : String) -> void:
	var alt_tile : int = tile_manager.get_direction_transform(dir, flipped)
	tilemap.set_cell(cell_coords, tile, Vector2i.ZERO, alt_tile)
	tile_placed.emit(tile, cell_coords, tile_manager.get_direction_vector(dir), flipped, filter_text)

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
		if tile == TileManager.Tile.AIR or tile == TileManager.Tile.GOAL or tile == -1:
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
			queue_tile_placement(item.tile, target_coords, item.direction, item.is_flipped, item.filter_text)

func can_place_tile(cell_coords : Vector2i, tile : TileManager.Tile, dir : TileManager.Direction = tile_manager.direction, flipped : bool = tile_manager.is_flipped) -> bool:
	if tile == TileManager.Tile.GOAL:
		return false
	
	if progression_manager != null and not progression_manager.is_tile_unlocked(tile):
		return false
	
	if tile == TileManager.Tile.SOURCE:
		var ore_id : int = ore_layer.get_cell_source_id(cell_coords)
		if tile_manager.get_ore_letter(ore_id).is_empty():
			return false
	
	var tile_rect : Rect2 = tile_manager.get_tile_rect(tile, dir, flipped)
	tile_rect.position += Vector2(cell_coords)
	
	for x : int in range(int(tile_rect.position.x), int(tile_rect.end.x)):
		for y : int in range(int(tile_rect.position.y), int(tile_rect.end.y)):
			var check_cell := Vector2i(x, y)
			if is_cell_in_large_tile(check_cell) or is_cell_in_pending_tile(check_cell):
				return false
	return true

func is_cell_in_pending_tile(cell_coords : Vector2i) -> bool:
	var cell_point := Vector2(cell_coords)
	for pending : PendingPlacement in pending_placements:
		if pending.rect.has_point(cell_point):
			return true
	return false

func delete_tile(cell_coords : Vector2i) -> void:
	var cell_point := Vector2(cell_coords)
	for i : int in range(pending_placements.size() - 1, -1, -1):
		if pending_placements[i].rect.has_point(cell_point):
			pending_placements.remove_at(i)

	var origin : Variant = get_large_tile_origin(cell_coords)
	if origin != null:
		var origin_coords : Vector2i = origin as Vector2i
		var removed_tile : TileManager.Tile = tilemap.get_cell_source_id(origin_coords) as TileManager.Tile
		if removed_tile == TileManager.Tile.GOAL:
			return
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
