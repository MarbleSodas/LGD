class_name FabricatorBuilding
extends ProcessorBuilding

## Mid-game multi-ingredient crafting station (3x2 footprint).
## Shares ProcessorBuilding's input/output queue, Field Note unlock gating,
## STUART storage pulling, and speed-augment multipliers.

const FOOTPRINT_SIZE: Vector2i = Vector2i(3, 2)

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D

var _pulse_time: float = 0.0


func _ready() -> void:
	station_type = "fabricator"
	super._ready()
	add_to_group("fabricator")


func _process(delta: float) -> void:
	super._process(delta)
	if sprite == null:
		return
	if current_state == State.PROCESSING:
		_pulse_time += delta * 6.0
		var s: float = 1.0 + sin(_pulse_time) * 0.03
		sprite.scale = Vector2(s, 2.0 - s)
		sprite.modulate = Color(1.05, 1.03, 0.96, 1.0)
	else:
		_pulse_time = 0.0
		sprite.scale = sprite.scale.lerp(Vector2.ONE, delta * 10.0)
		sprite.modulate = Color.WHITE


func get_occupied_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for offset in BuildableItem.compute_footprint_offsets(FOOTPRINT_SIZE):
		tiles.append(center_tile + offset)
	return tiles
