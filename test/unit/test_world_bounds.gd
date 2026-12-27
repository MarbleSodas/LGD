extends GutTest

## Unit tests for 240-tile radius circular WorldBounds, non-traversable ponds, and clustered ResourceRingGenerator.

const ResourceRingGeneratorScript = preload("res://scripts/world/resource_ring_generator.gd")


func before_each() -> void:
	WorldBounds.clear_pond_tiles()


func after_each() -> void:
	WorldBounds.clear_pond_tiles()


func test_constants_match_world_size() -> void:
	assert_eq(WorldBounds.TILE_SIZE, 32)
	assert_eq(WorldBounds.LAND_RADIUS_TILES, 240)
	assert_eq(WorldBounds.WATER_RING_TILES, 16)
	assert_eq(WorldBounds.INNER_SANCTUARY_RADIUS_TILES, 90)
	assert_eq(WorldBounds.MID_RING_OUTER_RADIUS_TILES, 165)
	assert_eq(WorldBounds.WORLD_RECT_TILES, Rect2i(-256, -256, 512, 512))
	assert_eq(WorldBounds.LAND_RECT_TILES, Rect2i(-240, -240, 480, 480))
	assert_eq(WorldBounds.WORLD_RECT_PIXELS, Rect2(-8192, -8192, 16384, 16384))
	assert_eq(WorldBounds.LAND_RECT_PIXELS, Rect2(-7680, -7680, 15360, 15360))
	assert_eq(WorldBounds.LAND_RADIUS_PIXELS, 7680.0)


func test_land_tile_circular_edges() -> void:
	assert_true(WorldBounds.is_land_tile(Vector2i.ZERO))
	assert_true(WorldBounds.is_land_tile(Vector2i(-239, 0)))
	assert_true(WorldBounds.is_land_tile(Vector2i(239, 0)))
	assert_true(WorldBounds.is_land_tile(Vector2i(169, 169)))
	assert_false(WorldBounds.is_land_tile(Vector2i(-240, 0)))
	assert_false(WorldBounds.is_land_tile(Vector2i(240, 0)))
	assert_false(WorldBounds.is_land_tile(Vector2i(0, -240)))
	assert_false(WorldBounds.is_land_tile(Vector2i(0, 240)))
	assert_false(WorldBounds.is_land_tile(Vector2i(170, 170)))


func test_water_tile_ring_and_ponds() -> void:
	assert_true(WorldBounds.is_water_tile(Vector2i(-256, -256)))
	assert_true(WorldBounds.is_water_tile(Vector2i(-240, 0)))
	assert_true(WorldBounds.is_water_tile(Vector2i(170, 170)))
	assert_false(WorldBounds.is_water_tile(Vector2i.ZERO))
	assert_false(WorldBounds.is_water_tile(Vector2i(256, 0)))
	assert_false(WorldBounds.is_water_tile(Vector2i(-257, 0)))

	# Pond tiles inside the island count as water and are not buildable land
	WorldBounds.set_pond_tiles([Vector2i(-3, 6), Vector2i(-2, 6)])
	assert_true(WorldBounds.is_pond_tile(Vector2i(-3, 6)))
	assert_true(WorldBounds.is_water_tile(Vector2i(-3, 6)))
	assert_false(WorldBounds.is_land_tile(Vector2i(-3, 6)))
	assert_true(WorldBounds.is_land_tile(Vector2i(0, 0)))


func test_zone_classification() -> void:
	assert_eq(WorldBounds.get_zone_for_tile(Vector2i(10, 6)), "sanctuary")
	assert_eq(WorldBounds.get_zone_for_tile(Vector2i(89, 0)), "sanctuary")
	assert_eq(WorldBounds.get_zone_for_tile(Vector2i(90, 0)), "mid_ring")
	assert_eq(WorldBounds.get_zone_for_tile(Vector2i(164, 0)), "mid_ring")
	assert_eq(WorldBounds.get_zone_for_tile(Vector2i(165, 0)), "outer_wilderness")
	assert_eq(WorldBounds.get_zone_for_tile(Vector2i(239, 0)), "outer_wilderness")
	assert_eq(WorldBounds.get_zone_for_tile(Vector2i(240, 0)), "ocean")


func test_clamp_land_position_uses_circular_margin() -> void:
	assert_eq(WorldBounds.clamp_land_position(Vector2(100, 200)), Vector2(100, 200))
	var clamped_x: Vector2 = WorldBounds.clamp_land_position(Vector2(99999, 0))
	assert_almost_eq(clamped_x.length(), WorldBounds.LAND_RADIUS_PIXELS - WorldBounds.PLAYER_MARGIN, 0.01)
	var clamped_diag: Vector2 = WorldBounds.clamp_land_position(Vector2(-99999, 99999), 30.0)
	assert_almost_eq(clamped_diag.length(), WorldBounds.LAND_RADIUS_PIXELS - 30.0, 0.01)


func test_clamp_npc_position_uses_npc_margin() -> void:
	var clamped: Vector2 = WorldBounds.clamp_npc_position(Vector2(-99999, 99999))
	assert_almost_eq(clamped.length(), WorldBounds.LAND_RADIUS_PIXELS - WorldBounds.NPC_MARGIN, 0.01)
	assert_eq(WorldBounds.clamp_npc_position(Vector2(10, 20)), Vector2(10, 20))


func test_pond_and_resource_ring_generator() -> void:
	var ponds: Array[Rect2i] = ResourceRingGeneratorScript.generate_ponds(101)
	assert_gte(ponds.size(), 10, "Expected starter pond plus randomized ponds across rings")
	assert_eq(ponds[0], ResourceRingGeneratorScript.STARTER_POND_RECT)

	var pond_excluded: Array[Vector2i] = []
	for rect in ponds:
		assert_false(rect.intersects(ResourceRingGeneratorScript.HUB_CLEAR_RECT), "Ponds must not overlap hub clearing")
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var tile := Vector2i(x, y)
				assert_true(WorldBounds.is_land_tile(tile), "Pond tile %s must be inside land radius" % tile)
				pond_excluded.append(tile)

	var rings_a: Dictionary = ResourceRingGeneratorScript.generate_rings(101, pond_excluded)
	var rings_b: Dictionary = ResourceRingGeneratorScript.generate_rings(202, pond_excluded)
	assert_ne(rings_a["stone_deposit"], rings_b["stone_deposit"], "Different seeds should randomize placement")
	assert_false(rings_a.has("tree"), "Trees should come from the questline, not random worldgen")
	assert_false(rings_a.has("mushroom_plant"), "Mushrooms should come from the questline, not random worldgen")

	var stones: Array[Vector2i] = rings_a["stone_deposit"]
	assert_gte(stones.size(), 80, "Expected denser clustered stone_deposit nodes across all rings")

	var occupied: Dictionary = {}
	var zones_seen: Dictionary = {}
	var clustered_nodes: int = 0
	for i in range(stones.size()):
		var tile: Vector2i = stones[i]
		zones_seen[WorldBounds.get_zone_for_tile(tile)] = true
		for dx in range(-1, 2):
			var fp: Vector2i = tile + Vector2i(dx, 0)
			assert_true(WorldBounds.is_land_tile(fp), "Footprint %s must be on land" % fp)
			assert_false(ResourceRingGeneratorScript.HUB_CLEAR_RECT.has_point(fp), "Must not spawn inside hub clearing")
			assert_false(occupied.has(fp), "Footprint overlap at %s" % fp)
			occupied[fp] = true

		# Verify nodes respect minimum walkable spacing and form dense local clusters
		var has_close_neighbor: bool = false
		for j in range(stones.size()):
			if i == j:
				continue
			var delta: Vector2i = tile - stones[j]
			var dist_sq: int = delta.x * delta.x + delta.y * delta.y
			assert_gte(dist_sq, 16, "Nodes %s and %s must maintain >= 4-tile spacing" % [tile, stones[j]])
			if dist_sq <= 20 * 20:
				has_close_neighbor = true
		if has_close_neighbor:
			clustered_nodes += 1

	assert_gt(clustered_nodes, int(stones.size() * 0.8), "Most stone nodes should belong to dense local clusters")
	assert_true(zones_seen.has("sanctuary"))
	assert_true(zones_seen.has("mid_ring"))
	assert_true(zones_seen.has("outer_wilderness"))
	assert_false(zones_seen.has("ocean"))
