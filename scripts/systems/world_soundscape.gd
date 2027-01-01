class_name WorldSoundscape
extends Node

## Manages world music, daytime meadow breeze ambience, and stream proximity audio.

const STREAM_AUDIBLE_RADIUS_PX: float = 280.0
const STREAM_CHECK_INTERVAL_SEC: float = 0.25

var _player: Node2D = null
var _tile_map: TileMapLayer = null
var _water_world_points: PackedVector2Array = PackedVector2Array()
var _is_interior: bool = false
var _check_timer: float = 0.0


func setup(player_node: Node2D, tile_map_node: TileMapLayer, stream_cells: Array[Vector2i], pond_cells: Array[Vector2i]) -> void:
	_player = player_node
	_tile_map = tile_map_node
	_water_world_points.clear()

	# Sample water cells (every 2nd cell) to keep distance queries fast and allocation-free.
	var idx: int = 0
	for cell in stream_cells:
		if idx % 2 == 0:
			_water_world_points.append(_cell_to_world(cell))
		idx += 1
	for cell in pond_cells:
		if idx % 3 == 0:
			_water_world_points.append(_cell_to_world(cell))
		idx += 1

	set_interior(false)


func set_interior(inside: bool) -> void:
	_is_interior = inside
	if AudioManager == null:
		return
	if inside:
		AudioManager.play_named_music(&"cottage_cozy", -11.0, false)
		AudioManager.stop_ambience()
	else:
		AudioManager.play_named_music(&"meadow_day", -11.0, false)
		AudioManager.play_named_ambience(&"meadow_breeze", -14.0, false)
		_update_stream_proximity()


func _process(delta: float) -> void:
	if _is_interior or _water_world_points.is_empty():
		return
	_check_timer += delta
	if _check_timer < STREAM_CHECK_INTERVAL_SEC:
		return
	_check_timer = 0.0
	_update_stream_proximity()


func _update_stream_proximity() -> void:
	if AudioManager == null or not is_instance_valid(_player) or _water_world_points.is_empty():
		return
	var p_pos: Vector2 = _player.global_position
	var min_dist_sq: float = STREAM_AUDIBLE_RADIUS_PX * STREAM_AUDIBLE_RADIUS_PX
	for pt in _water_world_points:
		var d_sq: float = p_pos.distance_squared_to(pt)
		if d_sq < min_dist_sq:
			min_dist_sq = d_sq

	var dist: float = sqrt(min_dist_sq)
	var level: float = clampf(1.0 - (dist / STREAM_AUDIBLE_RADIUS_PX), 0.0, 1.0)
	AudioManager.set_secondary_ambience(&"stream_water", level * level, -12.0)


func _cell_to_world(cell: Vector2i) -> Vector2:
	if is_instance_valid(_tile_map):
		return _tile_map.to_global(_tile_map.map_to_local(cell))
	return Vector2(cell) * 32.0 + Vector2(16.0, 16.0)
