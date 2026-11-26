extends Resource
class_name SFXBank

## Central sound effects bank holding default tile, progression, UI, and per-tile SFX,
## along with 2D camera zoom attenuation settings.

@export_group("Tile Defaults")
@export var default_place_sfx : SoundEffect
@export var default_delete_sfx : SoundEffect
@export var rotate_tile_sfx : SoundEffect
@export var flip_tile_sfx : SoundEffect
@export var copy_sfx : SoundEffect
@export var paste_sfx : SoundEffect

@export_group("Goal & Progression")
@export var goal_item_submitted_sfx : SoundEffect
@export var goal_completed_sfx : SoundEffect
@export var all_goals_completed_sfx : SoundEffect

@export_group("Per-Tile Overrides & Triggers")
@export var tile_entries : Array[TileSFXEntry] = []

@export_group("UI Defaults")
@export var ui_button_press_sfx : SoundEffect
@export var ui_button_hover_sfx : SoundEffect
@export var ui_toggle_on_sfx : SoundEffect
@export var ui_toggle_off_sfx : SoundEffect
@export var ui_tab_changed_sfx : SoundEffect
@export var ui_slider_drag_ended_sfx : SoundEffect

@export_group("2D Camera Zoom Attenuation")
@export_range(0.05, 4.0, 0.05) var reference_zoom : float = 0.8
@export_range(0.0, 3.0, 0.05) var zoom_volume_exponent : float = 0.85
@export_range(-40.0, 0.0, 0.5, "suffix:dB") var min_zoom_volume_db : float = -18.0
@export_range(0.0, 12.0, 0.5, "suffix:dB") var max_zoom_volume_db : float = 4.0
@export var scale_max_distance_with_zoom : bool = true
@export_range(0.05, 4.0, 0.05) var distance_reference_zoom : float = 0.4

func get_tile_entry(tile : TileManager.Tile) -> TileSFXEntry:
	for entry : TileSFXEntry in tile_entries:
		if entry != null and entry.tile == tile:
			return entry
	if tile == TileManager.Tile.CONVEYOR_CORNER:
		for entry : TileSFXEntry in tile_entries:
			if entry != null and entry.tile == TileManager.Tile.CONVEYOR:
				return entry
	return null

func get_place_sfx(tile : TileManager.Tile) -> SoundEffect:
	var entry : TileSFXEntry = get_tile_entry(tile)
	if entry != null and entry.place_sfx != null and entry.place_sfx.has_valid_stream():
		return entry.place_sfx
	return default_place_sfx

func get_delete_sfx(tile : TileManager.Tile) -> SoundEffect:
	var entry : TileSFXEntry = get_tile_entry(tile)
	if entry != null and entry.delete_sfx != null and entry.delete_sfx.has_valid_stream():
		return entry.delete_sfx
	return default_delete_sfx

func get_trigger_sfx(tile : TileManager.Tile) -> SoundEffect:
	var entry : TileSFXEntry = get_tile_entry(tile)
	if entry != null and entry.trigger_sfx != null and entry.trigger_sfx.has_valid_stream():
		return entry.trigger_sfx
	if tile == TileManager.Tile.GOAL:
		return goal_item_submitted_sfx
	return null
