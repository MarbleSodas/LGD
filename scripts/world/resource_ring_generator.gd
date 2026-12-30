class_name ResourceRingGenerator
extends RefCounted

## Generates randomized clustered resource placements across the concentric rings:
## - Starter Hub (0–32 tiles): curated Home Meadow starter stone ring + pond
## - Inner Base Sanctuary (32–90 tiles): small 2–3 node stone pockets + ponds
## - Mid-Game Exploration Ring (90–165 tiles): 3–5 node quarry clusters + ponds
## - Outer Wilderness (165–240 tiles): rich 5–7 node stone veins + ponds

const HUB_CLEAR_RECT: Rect2i = Rect2i(4, 1, 13, 11)
const STARTER_POND_RECT: Rect2i = Rect2i(-4, 5, 4, 3)

const POND_RING_SPECS: Array[Dictionary] = [
	{"min_r": 36, "max_r": 86, "count": 3, "min_spacing": 26},
	{"min_r": 96, "max_r": 160, "count": 5, "min_spacing": 36},
	{"min_r": 170, "max_r": 224, "count": 6, "min_spacing": 48},
]

const RING_SPECS: Array[Dictionary] = [
	# Inner Base Sanctuary (32–90 tile radius): small 2–3 node stone pockets
	{
		"id": "stone_deposit",
		"min_r": 32,
		"max_r": 88,
		"clusters": 5,
		"nodes_min": 2,
		"nodes_max": 3,
		"cluster_radius": 7,
		"min_cluster_spacing": 28,
		"min_node_spacing": 4,
		"footprint_half_x": 1,
	},
	# Mid-Game Exploration Ring (90–165 tile radius): 3–5 node quarry clusters
	{
		"id": "stone_deposit",
		"min_r": 94,
		"max_r": 162,
		"clusters": 9,
		"nodes_min": 3,
		"nodes_max": 5,
		"cluster_radius": 10,
		"min_cluster_spacing": 36,
		"min_node_spacing": 4,
		"footprint_half_x": 1,
	},
	# Outer Wilderness Ring (165–240 tile radius): rich 5–7 node stone veins
	{
		"id": "stone_deposit",
		"min_r": 168,
		"max_r": 228,
		"clusters": 10,
		"nodes_min": 5,
		"nodes_max": 7,
		"cluster_radius": 12,
		"min_cluster_spacing": 44,
		"min_node_spacing": 4,
		"footprint_half_x": 1,
	},
	# Mid-Game Exploration Ring (90–165 tile radius): mossy granite outcrops
	{
		"id": "mossy_granite",
		"min_r": 94,
		"max_r": 162,
		"clusters": 8,
		"nodes_min": 2,
		"nodes_max": 4,
		"cluster_radius": 10,
		"min_cluster_spacing": 38,
		"min_node_spacing": 4,
		"footprint_half_x": 1,
	},
	# Outer Wilderness Ring (165–230 tile radius): crystalline geode clusters
	{
		"id": "geode_node",
		"min_r": 168,
		"max_r": 228,
		"clusters": 8,
		"nodes_min": 2,
		"nodes_max": 4,
		"cluster_radius": 11,
		"min_cluster_spacing": 42,
		"min_node_spacing": 4,
		"footprint_half_x": 1,
	},
]

static func generate_west_stream() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for y in range(-22, 33):
		var cx: int = int(round(-14.0 + sin(float(y) * 0.14) * 2.5))
		tiles.append(Vector2i(cx, y))
		tiles.append(Vector2i(cx + 1, y))
	return tiles

static func get_field_note_spawns() -> Array[Dictionary]:
	return [
		{
			"id": "note_bob",
			"tile": Vector2i(178, -52),
			"label": "Blueprint: BOB",
			"dialogue_id": "",
		},
		{
			"id": "note_stuart",
			"tile": Vector2i(22, -16),
			"label": "Blueprint: STUART",
			"dialogue_id": "",
		},
		{
			"id": "note_proc_fiber_bulk",
			"tile": Vector2i(-26, 8),
			"label": "Braided Fiber Shortcut",
			"dialogue_id": "",
		},
		{
			"id": "note_proc_metal_efficient",
			"tile": Vector2i(-118, 28),
			"label": "Hot-Press Scrap Smelting",
			"dialogue_id": "",
		},
		{
			"id": "note_proc_fertilizer_rich",
			"tile": Vector2i(68, -22),
			"label": "Mycelial Compost Ratio",
			"dialogue_id": "",
		},
	]

static func get_dads_note_spawns() -> Array[Dictionary]:
	return [
		{"id": "dads_note_01", "tile": Vector2i(-24, -18), "label": "Dad's Note #1", "dialogue_id": "dads_note_found"},
		{"id": "dads_note_02", "tile": Vector2i(36, 18), "label": "Dad's Note #2", "dialogue_id": "dads_note_found"},
		{"id": "dads_note_03", "tile": Vector2i(12, -52), "label": "Dad's Note #3", "dialogue_id": "dads_note_found"},
		{"id": "dads_note_04", "tile": Vector2i(-64, 42), "label": "Dad's Note #4", "dialogue_id": "dads_note_found"},
		{"id": "dads_note_05", "tile": Vector2i(98, -36), "label": "Dad's Note #5", "dialogue_id": "dads_note_found"},
		{"id": "dads_note_06", "tile": Vector2i(-106, -48), "label": "Dad's Note #6", "dialogue_id": "dads_note_found"},
		{"id": "dads_note_07", "tile": Vector2i(44, 118), "label": "Dad's Note #7", "dialogue_id": "dads_note_found"},
		{"id": "dads_note_08", "tile": Vector2i(-152, 92), "label": "Dad's Note #8", "dialogue_id": "dads_note_found"},
		{"id": "dads_note_09", "tile": Vector2i(142, 134), "label": "Dad's Note #9", "dialogue_id": "dads_note_found"},
		{"id": "dads_note_10", "tile": Vector2i(-28, -192), "label": "Dad's Note #10", "dialogue_id": "dads_note_found"},
	]

static func get_stethoscope_spawn() -> Vector2i:
	return Vector2i(-20, -4)

static func get_tide_bottle_spawns() -> Array[Vector2i]:
	return [
		Vector2i(230, -14),
		Vector2i(164, 162),
		Vector2i(-12, 232),
		Vector2i(-168, 158),
		Vector2i(-231, 6),
		Vector2i(158, -166),
	]

static func get_playground_geode_spawns() -> Array[Vector2i]:
	var center: Vector2i = WorldBounds.PLAYGROUND_CENTER_TILE
	return [
		center + Vector2i(-28, -22),
		center + Vector2i(24, -30),
		center + Vector2i(42, -8),
		center + Vector2i(36, 26),
		center + Vector2i(6, 44),
		center + Vector2i(-32, 30),
		center + Vector2i(-14, -46),
		center + Vector2i(18, 12),
	]

static func generate_ponds(world_seed: int) -> Array[Rect2i]:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed ^ 0x504F4E44

	var ponds: Array[Rect2i] = [STARTER_POND_RECT]
	var centers: Array[Vector2i] = [STARTER_POND_RECT.position + STARTER_POND_RECT.size / 2]

	for spec in POND_RING_SPECS:
		var min_r: float = float(spec["min_r"])
		var max_r: float = float(spec["max_r"])
		var target_count: int = int(spec["count"])
		var min_spacing_sq: int = int(spec["min_spacing"]) * int(spec["min_spacing"])
		var placed: int = 0
		var attempts: int = 0
		var max_attempts: int = target_count * 25

		while placed < target_count and attempts < max_attempts:
			attempts += 1
			var r: float = sqrt(rng.randf_range(min_r * min_r, max_r * max_r))
			var theta: float = rng.randf_range(0.0, TAU)
			var w: int = rng.randi_range(3, 4)
			var h: int = rng.randi_range(3, 4)
			var center := Vector2i(int(round(cos(theta) * r)), int(round(sin(theta) * r)))
			var rect := Rect2i(center.x - int(w / 2.0), center.y - int(h / 2.0), w, h)

			if rect.intersects(HUB_CLEAR_RECT.grow(2)):
				continue

			var valid: bool = true
			for y in range(rect.position.y - 1, rect.end.y + 1):
				for x in range(rect.position.x - 1, rect.end.x + 1):
					if x * x + y * y >= WorldBounds.LAND_RADIUS_TILES * WorldBounds.LAND_RADIUS_TILES:
						valid = false
						break
				if not valid:
					break
			if not valid:
				continue

			for existing in centers:
				var delta: Vector2i = center - existing
				if delta.x * delta.x + delta.y * delta.y < min_spacing_sq:
					valid = false
					break
			if not valid:
				continue

			ponds.append(rect)
			centers.append(center)
			placed += 1

	return ponds

static func generate_rings(world_seed: int, excluded_tiles: Array[Vector2i] = []) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed

	var result: Dictionary = {
		"stone_deposit": [] as Array[Vector2i],
		"mossy_granite": [] as Array[Vector2i],
		"geode_node": [] as Array[Vector2i],
	}

	var occupied: Dictionary = {}
	for tile in excluded_tiles:
		occupied[tile] = true

	var centers_by_id: Dictionary = {}
	var all_placed_nodes: Array[Vector2i] = []
	var max_coastal_r_sq: int = (WorldBounds.LAND_RADIUS_TILES - 6) * (WorldBounds.LAND_RADIUS_TILES - 6)

	for spec in RING_SPECS:
		var item_id: String = spec["id"]
		if not centers_by_id.has(item_id):
			centers_by_id[item_id] = [] as Array[Vector2i]
		var type_centers: Array[Vector2i] = centers_by_id[item_id]
		var min_r: float = float(spec["min_r"])
		var max_r: float = float(spec["max_r"])
		var target_clusters: int = int(spec["clusters"])
		var nodes_min: int = int(spec["nodes_min"])
		var nodes_max: int = int(spec["nodes_max"])
		var cluster_radius: float = float(spec["cluster_radius"])
		var min_cluster_spacing: int = int(spec["min_cluster_spacing"])
		var min_cluster_spacing_sq: int = min_cluster_spacing * min_cluster_spacing
		var min_node_spacing: int = int(spec["min_node_spacing"])
		var min_node_spacing_sq: int = min_node_spacing * min_node_spacing
		var half_x: int = int(spec["footprint_half_x"])

		var clusters_placed: int = 0
		var max_center_attempts: int = target_clusters * 30
		var center_attempts: int = 0

		while clusters_placed < target_clusters and center_attempts < max_center_attempts:
			center_attempts += 1
			var r: float = sqrt(rng.randf_range(min_r * min_r, max_r * max_r))
			var theta: float = rng.randf_range(0.0, TAU)
			var center := Vector2i(int(round(cos(theta) * r)), int(round(sin(theta) * r)))

			if not _is_center_spaced(center, type_centers, min_cluster_spacing_sq):
				continue
			if not _is_candidate_valid(center, half_x, occupied, all_placed_nodes, min_node_spacing_sq):
				continue

			# Commit cluster center anchor node
			_mark_occupied(center, half_x, occupied)
			type_centers.append(center)
			all_placed_nodes.append(center)
			result[item_id].append(center)
			clusters_placed += 1

			# Populate satellite nodes tightly around the cluster center
			var target_nodes: int = rng.randi_range(nodes_min, nodes_max)
			var cluster_nodes: int = 1
			var node_attempts: int = 0
			var max_node_attempts: int = target_nodes * 25

			while cluster_nodes < target_nodes and node_attempts < max_node_attempts:
				node_attempts += 1
				var offset_r: float = sqrt(rng.randf()) * cluster_radius
				var offset_theta: float = rng.randf_range(0.0, TAU)
				var tile := center + Vector2i(
					int(round(cos(offset_theta) * offset_r)),
					int(round(sin(offset_theta) * offset_r))
				)

				if tile.x * tile.x + tile.y * tile.y > max_coastal_r_sq:
					continue
				if not _is_candidate_valid(tile, half_x, occupied, all_placed_nodes, min_node_spacing_sq):
					continue

				_mark_occupied(tile, half_x, occupied)
				all_placed_nodes.append(tile)
				result[item_id].append(tile)
				cluster_nodes += 1

	return result

static func _mark_occupied(tile: Vector2i, half_x: int, occupied: Dictionary) -> void:
	for dx in range(-half_x, half_x + 1):
		occupied[tile + Vector2i(dx, 0)] = true

static func _is_center_spaced(
	center: Vector2i,
	existing_centers: Array[Vector2i],
	min_spacing_sq: int
) -> bool:
	for other in existing_centers:
		var delta: Vector2i = center - other
		if delta.x * delta.x + delta.y * delta.y < min_spacing_sq:
			return false
	return true

static func _is_candidate_valid(
	tile: Vector2i,
	half_x: int,
	occupied: Dictionary,
	placed_nodes: Array[Vector2i],
	min_spacing_sq: int
) -> bool:
	for dx in range(-half_x, half_x + 1):
		var fp := tile + Vector2i(dx, 0)
		if not WorldBounds.is_land_tile(fp):
			return false
		if HUB_CLEAR_RECT.has_point(fp):
			return false
		if occupied.has(fp):
			return false

	for other in placed_nodes:
		var delta: Vector2i = tile - other
		if delta.x * delta.x + delta.y * delta.y < min_spacing_sq:
			return false

	return true
