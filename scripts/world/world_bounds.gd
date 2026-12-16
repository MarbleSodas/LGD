class_name WorldBounds
extends RefCounted

## Shared limits for the 500x500 world and its 2-tile water ring.
## The playable land is inset by two tiles on every side.

const TILE_SIZE: int = 32
const WATER_RING_TILES: int = 2
const WORLD_RECT_TILES: Rect2i = Rect2i(-250, -250, 500, 500)
const LAND_RECT_TILES: Rect2i = Rect2i(-248, -248, 496, 496)
const WORLD_RECT_PIXELS: Rect2 = Rect2(-8000, -8000, 16000, 16000)
const LAND_RECT_PIXELS: Rect2 = Rect2(-7936, -7936, 15872, 15872)
const PLAYER_MARGIN: float = 12.0
const NPC_MARGIN: float = 16.0

static func is_land_tile(tile: Vector2i) -> bool:
	return LAND_RECT_TILES.has_point(tile)

static func is_water_tile(tile: Vector2i) -> bool:
	return WORLD_RECT_TILES.has_point(tile) and not is_land_tile(tile)

static func clamp_land_position(position: Vector2, margin: float = PLAYER_MARGIN) -> Vector2:
	var min_x: float = LAND_RECT_PIXELS.position.x + margin
	var max_x: float = LAND_RECT_PIXELS.end.x - margin
	var min_y: float = LAND_RECT_PIXELS.position.y + margin
	var max_y: float = LAND_RECT_PIXELS.end.y - margin
	return Vector2(clampf(position.x, min_x, max_x), clampf(position.y, min_y, max_y))

static func clamp_npc_position(position: Vector2) -> Vector2:
	return clamp_land_position(position, NPC_MARGIN)
