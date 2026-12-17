extends GutTest

## Unit tests for WorldBounds land/water math and clamp helpers.


func test_constants_match_world_size() -> void:
	assert_eq(WorldBounds.TILE_SIZE, 32)
	assert_eq(WorldBounds.WATER_RING_TILES, 2)
	assert_eq(WorldBounds.WORLD_RECT_TILES, Rect2i(-250, -250, 500, 500))
	assert_eq(WorldBounds.LAND_RECT_TILES, Rect2i(-248, -248, 496, 496))
	assert_eq(WorldBounds.WORLD_RECT_PIXELS, Rect2(-8000, -8000, 16000, 16000))
	assert_eq(WorldBounds.LAND_RECT_PIXELS, Rect2(-7936, -7936, 15872, 15872))


func test_land_tile_edges() -> void:
	assert_true(WorldBounds.is_land_tile(Vector2i.ZERO))
	assert_true(WorldBounds.is_land_tile(Vector2i(-248, -248)))
	assert_true(WorldBounds.is_land_tile(Vector2i(247, 247)))
	assert_false(WorldBounds.is_land_tile(Vector2i(-249, 0)))
	assert_false(WorldBounds.is_land_tile(Vector2i(248, 0)))
	assert_false(WorldBounds.is_land_tile(Vector2i(0, -249)))
	assert_false(WorldBounds.is_land_tile(Vector2i(0, 248)))
	assert_false(WorldBounds.is_land_tile(Vector2i(250, 250)))


func test_water_tile_ring_only() -> void:
	assert_true(WorldBounds.is_water_tile(Vector2i(-250, -250)))
	assert_true(WorldBounds.is_water_tile(Vector2i(-249, 0)))
	assert_true(WorldBounds.is_water_tile(Vector2i(249, 249)))
	assert_false(WorldBounds.is_water_tile(Vector2i.ZERO))
	assert_false(WorldBounds.is_water_tile(Vector2i(250, 0)))
	assert_false(WorldBounds.is_water_tile(Vector2i(-251, 0)))


func test_clamp_land_position_uses_margin() -> void:
	assert_eq(WorldBounds.clamp_land_position(Vector2(100, 200)), Vector2(100, 200))
	var clamped_min: Vector2 = WorldBounds.clamp_land_position(Vector2(-99999, -99999))
	assert_eq(clamped_min, Vector2(-7936 + 12, -7936 + 12))
	var clamped_max: Vector2 = WorldBounds.clamp_land_position(Vector2(99999, 99999))
	assert_eq(clamped_max, Vector2(7936 - 12, 7936 - 12))
	var custom: Vector2 = WorldBounds.clamp_land_position(Vector2(-99999, 99999), 30.0)
	assert_eq(custom, Vector2(-7936 + 30, 7936 - 30))


func test_clamp_npc_position_uses_npc_margin() -> void:
	var clamped: Vector2 = WorldBounds.clamp_npc_position(Vector2(-99999, 99999))
	assert_eq(clamped, Vector2(-7936 + 16, 7936 - 16))
	assert_eq(WorldBounds.clamp_npc_position(Vector2(10, 20)), Vector2(10, 20))
