class_name MycelialRelay
extends Node2D

## Mycelial Relay (1x1). Having at least one placed links farm barrels into the
## Mycelial Network for STUART and cross-farm crafting access.

@export var is_flipped: bool = false
var center_tile: Vector2i = Vector2i.ZERO
var _pulse: float = 0.0

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D


func _ready() -> void:
	add_to_group("mycelial_relay")
	if ProgressionManager != null:
		ProgressionManager.stuart_changed.emit()


func _process(delta: float) -> void:
	if sprite == null:
		return
	var active: bool = ProgressionManager != null and ProgressionManager.mycelial_network_unlocked
	_pulse += delta * (3.2 if active else 1.8)
	var amp: float = 0.10 if active else 0.05
	var glow: float = 0.96 + sin(_pulse) * amp
	sprite.modulate = Color(glow * 0.92, glow * 1.04, glow * 1.10, 1.0)


func set_placement_data(center: Vector2i, flipped: bool) -> void:
	center_tile = center
	is_flipped = flipped


func get_center_tile() -> Vector2i:
	return center_tile


func get_occupied_tiles() -> Array[Vector2i]:
	return [center_tile]


func get_save_data() -> Dictionary:
	return {
		"center_tile_x": center_tile.x,
		"center_tile_y": center_tile.y,
		"is_flipped": is_flipped,
		"version": 1,
	}


func load_save_data(data: Dictionary) -> void:
	if data.has("center_tile_x") and data.has("center_tile_y"):
		center_tile = Vector2i(int(data["center_tile_x"]), int(data["center_tile_y"]))
	if data.has("is_flipped"):
		is_flipped = bool(data["is_flipped"])


func _exit_tree() -> void:
	if ProgressionManager != null:
		ProgressionManager.stuart_changed.emit()
