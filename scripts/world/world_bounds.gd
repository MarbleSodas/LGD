class_name WorldBounds
extends RefCounted

## Shared limits for the 240-tile radius circular landmass surrounded by ocean,
## plus the concentric exploration zones and non-traversable interior ponds:
## - Inner Base Sanctuary: 0–90 tile radius
## - Mid-Game Exploration Ring: 90–165 tile radius
## - Outer Wilderness: 165–240 tile radius

const TILE_SIZE: int = 32
const LAND_RADIUS_TILES: int = 240
const WATER_RING_TILES: int = 16
const WORLD_RADIUS_TILES: int = LAND_RADIUS_TILES + WATER_RING_TILES

const INNER_SANCTUARY_RADIUS_TILES: int = 90
const MID_RING_OUTER_RADIUS_TILES: int = 165
const OUTER_WILDERNESS_RADIUS_TILES: int = LAND_RADIUS_TILES

## Elias's Playground island (prototype-scaled east of main island, unlocked with Elias)
const PLAYGROUND_CENTER_TILE: Vector2i = Vector2i(295, 0)
const PLAYGROUND_RADIUS_TILES: int = 80
const BRIDGE_RECT_TILES: Rect2i = Rect2i(215, -3, 31, 7)

const WORLD_RECT_TILES: Rect2i = Rect2i(
	-WORLD_RADIUS_TILES,
	-WORLD_RADIUS_TILES,
	WORLD_RADIUS_TILES * 2,
	WORLD_RADIUS_TILES * 2
)
const LAND_RECT_TILES: Rect2i = Rect2i(
	-LAND_RADIUS_TILES,
	-LAND_RADIUS_TILES,
	LAND_RADIUS_TILES * 2,
	LAND_RADIUS_TILES * 2
)
const WORLD_RECT_PIXELS: Rect2 = Rect2(
	-WORLD_RADIUS_TILES * TILE_SIZE,
	-WORLD_RADIUS_TILES * TILE_SIZE,
	WORLD_RADIUS_TILES * 2 * TILE_SIZE,
	WORLD_RADIUS_TILES * 2 * TILE_SIZE
)
const LAND_RECT_PIXELS: Rect2 = Rect2(
	-LAND_RADIUS_TILES * TILE_SIZE,
	-LAND_RADIUS_TILES * TILE_SIZE,
	LAND_RADIUS_TILES * 2 * TILE_SIZE,
	LAND_RADIUS_TILES * 2 * TILE_SIZE
)
const LAND_RADIUS_PIXELS: float = float(LAND_RADIUS_TILES * TILE_SIZE)
const PLAYGROUND_RADIUS_PIXELS: float = float(PLAYGROUND_RADIUS_TILES * TILE_SIZE)
const PLAYER_MARGIN: float = 12.0
const NPC_MARGIN: float = 16.0

const CARDINAL_NEIGHBORS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]

static var _pond_tiles: Dictionary = {}
static var _stream_tiles: Dictionary = {}
static var _playground_unlocked: bool = false

static func set_pond_tiles(tiles: Array[Vector2i]) -> void:
	_pond_tiles.clear()
	for tile in tiles:
		_pond_tiles[tile] = true

static func clear_pond_tiles() -> void:
	_pond_tiles.clear()

static func is_pond_tile(tile: Vector2i) -> bool:
	return _pond_tiles.has(tile)

static func set_stream_tiles(tiles: Array[Vector2i]) -> void:
	_stream_tiles.clear()
	for tile in tiles:
		_stream_tiles[tile] = true

static func clear_stream_tiles() -> void:
	_stream_tiles.clear()

static func is_stream_tile(tile: Vector2i) -> bool:
	return _stream_tiles.has(tile)

static func set_playground_unlocked(unlocked: bool) -> void:
	_playground_unlocked = unlocked

static func is_playground_unlocked() -> bool:
	return _playground_unlocked

static func is_bridge_tile(tile: Vector2i) -> bool:
	return BRIDGE_RECT_TILES.has_point(tile)

static func is_playground_tile(tile: Vector2i) -> bool:
	var delta: Vector2i = tile - PLAYGROUND_CENTER_TILE
	return delta.x * delta.x + delta.y * delta.y < PLAYGROUND_RADIUS_TILES * PLAYGROUND_RADIUS_TILES

static func get_full_world_rect_tiles() -> Rect2i:
	if not _playground_unlocked:
		return WORLD_RECT_TILES
	var max_x: int = PLAYGROUND_CENTER_TILE.x + PLAYGROUND_RADIUS_TILES + WATER_RING_TILES
	return Rect2i(
		-WORLD_RADIUS_TILES,
		-WORLD_RADIUS_TILES,
		max_x + WORLD_RADIUS_TILES,
		WORLD_RADIUS_TILES * 2
	)

static func get_full_world_rect_pixels() -> Rect2:
	var rect: Rect2i = get_full_world_rect_tiles()
	return Rect2(
		float(rect.position.x * TILE_SIZE),
		float(rect.position.y * TILE_SIZE),
		float(rect.size.x * TILE_SIZE),
		float(rect.size.y * TILE_SIZE)
	)

static func is_land_tile(tile: Vector2i) -> bool:
	if _pond_tiles.has(tile) or _stream_tiles.has(tile):
		return false
	if _playground_unlocked and (is_bridge_tile(tile) or is_playground_tile(tile)):
		return true
	return tile.x * tile.x + tile.y * tile.y < LAND_RADIUS_TILES * LAND_RADIUS_TILES

static func is_water_tile(tile: Vector2i) -> bool:
	if _pond_tiles.has(tile) or _stream_tiles.has(tile):
		return true
	return get_full_world_rect_tiles().has_point(tile) and not is_land_tile(tile)

static func is_adjacent_to_water(tile: Vector2i) -> bool:
	for dir in CARDINAL_NEIGHBORS:
		if is_water_tile(tile + dir):
			return true
	return false

static func get_zone_for_tile(tile: Vector2i) -> String:
	var dist_sq: int = tile.x * tile.x + tile.y * tile.y
	if _playground_unlocked:
		if is_playground_tile(tile) and dist_sq >= LAND_RADIUS_TILES * LAND_RADIUS_TILES:
			return "elias_playground"
		if is_bridge_tile(tile) and dist_sq >= LAND_RADIUS_TILES * LAND_RADIUS_TILES:
			return "elias_playground"
	if dist_sq >= LAND_RADIUS_TILES * LAND_RADIUS_TILES:
		return "ocean"
	if dist_sq < INNER_SANCTUARY_RADIUS_TILES * INNER_SANCTUARY_RADIUS_TILES:
		return "sanctuary"
	if dist_sq < MID_RING_OUTER_RADIUS_TILES * MID_RING_OUTER_RADIUS_TILES:
		return "mid_ring"
	return "outer_wilderness"

static func clamp_land_position(position: Vector2, margin: float = PLAYER_MARGIN) -> Vector2:
	var max_radius: float = maxf(0.0, LAND_RADIUS_PIXELS - margin)
	if position.length_squared() <= max_radius * max_radius:
		return position
	if not _playground_unlocked:
		return position.normalized() * max_radius

	var pg_center: Vector2 = Vector2(PLAYGROUND_CENTER_TILE) * float(TILE_SIZE)
	var pg_radius: float = maxf(0.0, PLAYGROUND_RADIUS_PIXELS - margin)
	if position.distance_squared_to(pg_center) <= pg_radius * pg_radius:
		return position

	var bridge_rect := Rect2(
		float(BRIDGE_RECT_TILES.position.x * TILE_SIZE),
		float(BRIDGE_RECT_TILES.position.y * TILE_SIZE) + margin,
		float(BRIDGE_RECT_TILES.size.x * TILE_SIZE),
		maxf(0.0, float(BRIDGE_RECT_TILES.size.y * TILE_SIZE) - margin * 2.0)
	)
	if bridge_rect.has_point(position):
		return position

	var on_main: Vector2 = position.normalized() * max_radius
	var pg_delta: Vector2 = position - pg_center
	var on_pg: Vector2 = pg_center + (pg_delta.normalized() * pg_radius if pg_delta.length_squared() > 0.0 else Vector2.ZERO)
	var on_bridge := Vector2(
		clampf(position.x, bridge_rect.position.x, bridge_rect.end.x),
		clampf(position.y, bridge_rect.position.y, bridge_rect.end.y)
	)

	var best: Vector2 = on_main
	var best_dist: float = position.distance_squared_to(on_main)
	var pg_dist: float = position.distance_squared_to(on_pg)
	if pg_dist < best_dist:
		best = on_pg
		best_dist = pg_dist
	if position.distance_squared_to(on_bridge) < best_dist:
		best = on_bridge
	return best

static func clamp_npc_position(position: Vector2) -> Vector2:
	return clamp_land_position(position, NPC_MARGIN)
