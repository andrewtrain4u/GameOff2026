extends Node2D
class_name ParticlePlayer

@export var particle_scene : PackedScene
@export var tilemap : TileMapLayer
@export var tile_manager : TileManager
@export var max_pool_size : int = 50
@export var particles_per_tile : int = 12

var unused_particles : Array[CPUParticles2D] = []

func _ready() -> void:
	assert(particle_scene, "Particle scene not found! Check the export")
	assert(tilemap, "TileMap node not found! Check the export")
	assert(tile_manager, "Tile Manager not found! Check the export")
	
	for child : Node in get_children():
		if child is CPUParticles2D:
			var particles : CPUParticles2D = child as CPUParticles2D
			particles.emitting = false
			particles.visible = false
			if not particles.finished.is_connected(_on_particles_finished):
				particles.finished.connect(_on_particles_finished.bind(particles))
			unused_particles.append(particles)

func play_placement_particles(tile : TileManager.Tile, cell_coords : Vector2i, dir : TileManager.Direction, flipped : bool) -> void:
	var tile_rect : Rect2 = tile_manager.get_tile_rect(tile, dir, flipped)
	tile_rect.position += Vector2(cell_coords)
	
	var cell_size : Vector2 = Vector2(tilemap.tile_set.tile_size) if tilemap.tile_set else Vector2(64.0, 64.0)
	var center_offset_cells : Vector2 = tile_rect.position + (tile_rect.size - Vector2.ONE) * 0.5
	var world_center : Vector2 = tilemap.map_to_local(Vector2i.ZERO) + center_offset_cells * cell_size
	
	var particles : CPUParticles2D = _get_particles()
	particles.position = world_center
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.emission_rect_extents = (tile_rect.size * cell_size) * 0.5
	
	var tile_area : int = maxi(1, int(round(tile_rect.size.x * tile_rect.size.y)))
	particles.amount = maxi(1, particles_per_tile * tile_area)
	
	particles.restart()
	particles.emitting = true

func _get_particles() -> CPUParticles2D:
	var particles : CPUParticles2D
	if not unused_particles.is_empty():
		particles = unused_particles.pop_back()
		particles.visible = true
	else:
		particles = particle_scene.instantiate() as CPUParticles2D
		particles.finished.connect(_on_particles_finished.bind(particles))
		add_child(particles)
	return particles

func _on_particles_finished(particles : CPUParticles2D) -> void:
	particles.emitting = false
	if unused_particles.size() < max_pool_size:
		particles.visible = false
		unused_particles.append(particles)
	else:
		particles.queue_free()
