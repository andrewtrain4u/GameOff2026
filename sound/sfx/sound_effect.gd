extends Resource
class_name SoundEffect

## Configurable sound effect resource supporting random stream variations,
## pitch randomization, anti-spam throttling, polyphony caps, and 2D spatial settings.

@export var streams : Array[AudioStream] = []
@export_range(-40.0, 12.0, 0.1, "suffix:dB") var volume_db : float = 0.0
@export_range(0.1, 4.0, 0.01) var min_pitch : float = 0.95
@export_range(0.1, 4.0, 0.01) var max_pitch : float = 1.05
@export_range(0.0, 2.0, 0.005, "suffix:s") var min_interval : float = 0.04
@export var start_offset : float = 0.0
@export_range(1, 32, 1) var max_polyphony : int = 4


@export_group("2D Spatial")
@export var spatial_2d : bool = true
@export_range(100.0, 10000.0, 10.0, "suffix:px") var max_distance : float = 2400.0
@export_range(0.1, 5.0, 0.05) var attenuation : float = 1.2
@export_range(0.0, 3.0, 0.05) var panning_strength : float = 1.0

func has_valid_stream() -> bool:
	for stream : AudioStream in streams:
		if stream != null:
			return true
	return false

func pick_stream() -> AudioStream:
	if streams.is_empty():
		return null
	if streams.size() == 1:
		return streams[0]
	var valid_streams : Array[AudioStream] = []
	for stream : AudioStream in streams:
		if stream != null:
			valid_streams.append(stream)
	if valid_streams.is_empty():
		return null
	return valid_streams[randi() % valid_streams.size()]

func pick_pitch() -> float:
	var low : float = minf(min_pitch, max_pitch)
	var high : float = maxf(min_pitch, max_pitch)
	if is_equal_approx(low, high):
		return low
	return randf_range(low, high)
