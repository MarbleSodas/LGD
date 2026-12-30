class_name FungalAqueduct
extends Node2D

## Subsurface water conduit (1x1, non-blocking).
## Softly visible normally; glows cyan/gold when the Willow Wrench overlay is active.

@export var is_flipped: bool = false
var center_tile: Vector2i = Vector2i.ZERO
var _registered: bool = false
var _registered_tile: Vector2i = Vector2i.ZERO
var _pulse: float = 0.0

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D


func _ready() -> void:
	z_index = -1
	add_to_group("fungal_aqueduct")
	if ProgressionManager != null and not ProgressionManager.hydration_changed.is_connected(_on_hydration_changed):
		ProgressionManager.hydration_changed.connect(_on_hydration_changed)
	if not _registered and center_tile != Vector2i.ZERO:
		_register_tile(center_tile)
	_update_visuals()


func _process(delta: float) -> void:
	var overlay_on: bool = ProgressionManager != null and ProgressionManager.wrench_overlay_enabled
	if not overlay_on or sprite == null:
		return
	_pulse += delta * 4.0
	var boost: float = 0.85 + sin(_pulse) * 0.15
	var hydrated: bool = ProgressionManager.is_tile_hydrated(center_tile)
	if hydrated:
		sprite.modulate = Color(0.45, 1.0, 0.96, boost)
	else:
		sprite.modulate = Color(1.0, 0.88, 0.48, boost * 0.85)


func _on_hydration_changed() -> void:
	_update_visuals()


func _update_visuals() -> void:
	if sprite == null:
		return
	var overlay_on: bool = ProgressionManager != null and ProgressionManager.wrench_overlay_enabled
	var hydrated: bool = ProgressionManager != null and ProgressionManager.is_tile_hydrated(center_tile)
	if overlay_on:
		sprite.modulate = Color(0.45, 1.0, 0.96, 0.95) if hydrated else Color(1.0, 0.88, 0.48, 0.82)
	else:
		sprite.modulate = Color(0.75, 0.95, 0.98, 0.28) if hydrated else Color(0.9, 0.85, 0.78, 0.22)


func set_placement_data(center: Vector2i, flipped: bool) -> void:
	if _registered and _registered_tile != center:
		_unregister_tile()
	center_tile = center
	is_flipped = flipped
	_register_tile(center_tile)
	_update_visuals()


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
		ProgressionManager.unregister_aqueduct(_registered_tile)
	ProgressionManager.register_aqueduct(tile)
	_registered = true
	_registered_tile = tile


func _unregister_tile() -> void:
	if not _registered:
		return
	if ProgressionManager != null:
		ProgressionManager.unregister_aqueduct(_registered_tile)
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
