class_name WaterPump
extends Node2D

## Shore-adjacent Water Pump (1x1) that feeds the Fungal Aqueduct hydration graph.

@export var is_flipped: bool = false
var center_tile: Vector2i = Vector2i.ZERO
var _registered: bool = false
var _registered_tile: Vector2i = Vector2i.ZERO

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D

var _pulse: float = 0.0


func _ready() -> void:
	add_to_group("water_pump")
	if not _registered and center_tile != Vector2i.ZERO:
		_register_tile(center_tile)


func _process(delta: float) -> void:
	if sprite == null:
		return
	_pulse += delta * 2.5
	var glow: float = 0.96 + sin(_pulse) * 0.04
	sprite.modulate = Color(glow, 1.0, 1.04, 1.0)


func set_placement_data(center: Vector2i, flipped: bool) -> void:
	if _registered and _registered_tile != center:
		_unregister_tile()
	center_tile = center
	is_flipped = flipped
	_register_tile(center_tile)


func get_center_tile() -> Vector2i:
	return center_tile


func get_occupied_tiles() -> Array[Vector2i]:
	return [center_tile]


func _register_tile(tile: Vector2i) -> void:
	if ProgressionManager == null:
		return
	if _registered and _registered_tile == tile:
		return
	if _registered:
		ProgressionManager.unregister_water_pump(_registered_tile)
	ProgressionManager.register_water_pump(tile)
	_registered = true
	_registered_tile = tile


func _unregister_tile() -> void:
	if not _registered:
		return
	if ProgressionManager != null:
		ProgressionManager.unregister_water_pump(_registered_tile)
	_registered = false


func get_save_data() -> Dictionary:
	return {
		"center_tile_x": center_tile.x,
		"center_tile_y": center_tile.y,
		"is_flipped": is_flipped,
		"version": 1,
	}


func load_save_data(data: Dictionary) -> void:
	if data.has("is_flipped"):
		is_flipped = bool(data["is_flipped"])
	if data.has("center_tile_x") and data.has("center_tile_y"):
		var tile := Vector2i(int(data["center_tile_x"]), int(data["center_tile_y"]))
		set_placement_data(tile, is_flipped)


func _exit_tree() -> void:
	_unregister_tile()
