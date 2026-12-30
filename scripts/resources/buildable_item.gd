class_name BuildableItem
extends Resource

enum BuildableType { PLANT, BUILDING, DECOR }

## Unique identifier for the item (e.g., "dandelion")
@export var id: String = ""

@export var buildable_type: BuildableType = BuildableType.PLANT

## Name displayed in the UI
@export var display_name: String = ""

## Icon used in the build menu and hotbar
@export var icon: Texture2D

## The scene to be instantiated when placed
@export var scene: PackedScene

## Texture used for the placement preview
@export var preview_texture: Texture2D

## Frame index for the preview sprite (if using a spritesheet)
@export var preview_frame: int = 0

## Number of horizontal frames in the preview texture (for calculating frame width)
@export var preview_hframes: int = 1

## Offset for the preview sprite relative to the tile center
@export var preview_offset: Vector2 = Vector2.ZERO

## Offset for the actual placed object relative to the tile center
@export var placement_offset: Vector2 = Vector2.ZERO

## If true, ignores the system-wide plant_offset/preview_visual_offset
@export var ignore_system_offset: bool = false

## Footprint size in tiles (x=width, y=height)
@export var footprint_size: Vector2i = Vector2i(1, 1)

## If true, the building can be flipped horizontally (swapping input/output)
@export var supports_flip: bool = false

## Dictionary of required materials: { "item_id": quantity }
@export var build_costs: Dictionary = {}

## Maximum number of instances allowed in the world (0 = unlimited)
@export var max_count: int = 0

## If true, placement requires adjacency to a water tile (e.g., Water Pump)
@export var requires_water_adjacent: bool = false

## If true, object sits underground (e.g., Fungal Aqueduct)
@export var is_subsurface: bool = false


## Standard footprint centering: center tile is at (floor(w/2), floor(h/2)).
static func compute_footprint_offsets(size: Vector2i) -> Array[Vector2i]:
	var offsets: Array[Vector2i] = []
	var half_x: int = size.x / 2
	var half_y: int = size.y / 2
	for x in range(-half_x, -half_x + size.x):
		for y in range(-half_y, -half_y + size.y):
			offsets.append(Vector2i(x, y))
	return offsets


func get_footprint_offsets() -> Array[Vector2i]:
	return compute_footprint_offsets(footprint_size)

