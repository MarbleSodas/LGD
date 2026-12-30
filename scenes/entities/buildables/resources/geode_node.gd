class_name GeodeNode
extends Plant

## Outer-wilderness 2x1 crystalline resource node yielding Stone + Wish Shards on a 30s regen cooldown.

const FOOTPRINT_SIZE: Vector2i = Vector2i(2, 1)
const REGEN_SECONDS: float = 30.0

var is_permanent: bool = true
var tile_coords: Vector2i = Vector2i.ZERO


func _ready() -> void:
	harvest_time = 2.5
	harvest_item_id = "stone"
	harvest_amount = 2
	regrows = true
	if growth_stages.is_empty():
		growth_stages = [
			{"frame": 0, "duration": REGEN_SECONDS},
			{"frame": 0, "duration": 0.0},
		]
	add_to_group("geode_node")
	super._ready()
	set_growth_stage(growth_stages.size() - 1)


func _apply_stage(stage_index: int) -> void:
	super._apply_stage(stage_index)
	modulate = Color(1.04, 1.0, 1.08, 1.0) if is_harvest_ready() else Color(0.68, 0.66, 0.78, 0.76)


func harvest() -> Dictionary:
	if not is_harvest_ready():
		return {}
	var result: Dictionary = {
		"item_id": "stone",
		"amount": 2,
		"extra_items": [{"item_id": "wish_shard", "amount": 2}],
	}
	harvested.emit("stone", 2)
	_apply_stage(0)
	return result


func set_placement_data(coords: Vector2i, _flip: bool) -> void:
	tile_coords = coords


func get_center_tile() -> Vector2i:
	return tile_coords


func get_occupied_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for offset in BuildableItem.compute_footprint_offsets(FOOTPRINT_SIZE):
		tiles.append(tile_coords + offset)
	return tiles
