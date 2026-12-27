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
const PLAYER_MARGIN: float = 12.0
const NPC_MARGIN: float = 16.0

static var _pond_tiles: Dictionary = {}

static func set_pond_tiles(tiles: Array[Vector2i]) -> void:
	_pond_tiles.clear()
	for tile in tiles:
		_pond_tiles[tile] = true

static func clear_pond_tiles() -> void:
	_pond_tiles.clear()

static func is_pond_tile(tile: Vector2i) -> bool:
	return _pond_tiles.has(tile)

static func is_land_tile(tile: Vector2i) -> bool:
	if _pond_tiles.has(tile):
		return false
	return tile.x * tile.x + tile.y * tile.y < LAND_RADIUS_TILES * LAND_RADIUS_TILES

static func is_water_tile(tile: Vector2i) -> bool:
	if _pond_tiles.has(tile):
		return true
	return WORLD_RECT_TILES.has_point(tile) and not is_land_tile(tile)

static func get_zone_for_tile(tile: Vector2i) -> String:
	var dist_sq: int = tile.x * tile.x + tile.y * tile.y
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
	return position.normalized() * max_radius

static func clamp_npc_position(position: Vector2) -> Vector2:
	return clamp_land_position(position, NPC_MARGIN)
