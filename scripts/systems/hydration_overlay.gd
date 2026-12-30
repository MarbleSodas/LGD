class_name HydrationOverlay
extends Node2D

## Draws subsurface Fungal Aqueduct connections, Water Pump pulse rings,
## and hydrated/unhydrated indicators over Dandelion Seedbeds whenever
## ProgressionManager.wrench_overlay_enabled is true (or Willow Wrench is active).

const TILE_SIZE: float = 32.0
const CARDINAL_DIRS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]

var tile_map: TileMapLayer = null
var _pulse_time: float = 0.0


func _ready() -> void:
	z_index = 90
	add_to_group("hydration_overlay")
	if ProgressionManager != null and not ProgressionManager.hydration_changed.is_connected(_on_hydration_changed):
		ProgressionManager.hydration_changed.connect(_on_hydration_changed)
	if tile_map == null:
		var ps: Node = get_tree().get_first_node_in_group("planting_system")
		if ps != null and "tile_map" in ps:
			tile_map = ps.tile_map as TileMapLayer


func _on_hydration_changed() -> void:
	queue_redraw()


func _is_overlay_active() -> bool:
	if ProgressionManager != null and ProgressionManager.wrench_overlay_enabled:
		return true
	if Registries != null and Registries.active_buildable != null:
		var active_id: String = Registries.active_buildable.id
		if active_id == "water_pump" or active_id == "fungal_aqueduct":
			return true
	return false


func _process(delta: float) -> void:
	var active: bool = _is_overlay_active()
	visible = active
	if active:
		_pulse_time += delta * 3.0
		queue_redraw()


func _tile_to_local(tile: Vector2i) -> Vector2:
	if tile_map != null:
		return to_local(tile_map.map_to_local(tile))
	return to_local(Vector2(tile) * TILE_SIZE + Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5))


func _draw() -> void:
	if ProgressionManager == null or not _is_overlay_active():
		return

	var half := Vector2(TILE_SIZE * 0.5, TILE_SIZE * 0.5)
	var size := Vector2(TILE_SIZE, TILE_SIZE)
	var pumps: Array[Vector2i] = ProgressionManager.get_water_pumps()
	var aqueducts: Array[Vector2i] = ProgressionManager.get_aqueducts()
	var node_set: Dictionary = {}
	for p in pumps:
		node_set[p] = true
	for a in aqueducts:
		node_set[a] = true

	# Soft glow on hydrated tiles.
	for tile in ProgressionManager.get_hydrated_tiles():
		var pos: Vector2 = _tile_to_local(tile)
		draw_rect(Rect2(pos - half, size), Color(0.25, 0.85, 0.95, 0.14), true)

	# Subsurface aqueduct network connections.
	var drawn_edges: Dictionary = {}
	for tile_var in node_set:
		var tile: Vector2i = tile_var
		var from_pos: Vector2 = _tile_to_local(tile)
		var line_color: Color = Color(0.35, 0.95, 1.0, 0.85) if ProgressionManager.is_tile_hydrated(tile) else Color(0.95, 0.82, 0.40, 0.65)
		for dir in CARDINAL_DIRS:
			var neighbor: Vector2i = tile + dir
			if not node_set.has(neighbor):
				continue
			var edge_key: String = "%s|%s" % [str(tile), str(neighbor)] if str(tile) < str(neighbor) else "%s|%s" % [str(neighbor), str(tile)]
			if drawn_edges.has(edge_key):
				continue
			drawn_edges[edge_key] = true
			draw_line(from_pos, _tile_to_local(neighbor), line_color, 4.0, true)

	# Water Pump cyan pulse rings.
	var ring_phase: float = fmod(_pulse_time, 1.0)
	var ring_radius: float = lerpf(10.0, 34.0, ring_phase)
	var ring_alpha: float = (1.0 - ring_phase) * 0.75
	for pump_tile in pumps:
		var p_pos: Vector2 = _tile_to_local(pump_tile)
		draw_arc(p_pos, ring_radius, 0.0, TAU, 28, Color(0.35, 0.95, 1.0, ring_alpha), 2.5, true)
		draw_circle(p_pos, 6.0, Color(0.42, 0.95, 1.0, 0.92))

	# Hydrated / unhydrated indicators over Dandelion Seedbeds.
	for node in get_tree().get_nodes_in_group("dandelion_seedbed"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var bed: Node2D = node as Node2D
		var bed_pos: Vector2 = to_local(bed.global_position)
		var hydrated: bool = bed.has_method("is_hydrated") and bool(bed.is_hydrated())
		var border_col: Color = Color(0.30, 0.95, 1.0, 0.9) if hydrated else Color(1.0, 0.56, 0.36, 0.85)
		var fill_col: Color = Color(0.30, 0.95, 1.0, 0.14) if hydrated else Color(1.0, 0.56, 0.36, 0.14)
		var rect := Rect2(bed_pos - Vector2(TILE_SIZE, TILE_SIZE), Vector2(TILE_SIZE * 2.0, TILE_SIZE * 2.0))
		draw_rect(rect, fill_col, true)
		draw_rect(rect, border_col, false, 2.0)
