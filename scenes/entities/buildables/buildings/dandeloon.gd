class_name Dandeloon
extends Node2D

## Grand finale 4x4 wish-balloon monument (The Dandeloon).
## Interacting emits dandeloon_activated and invokes trigger_dandeloon_ending()
## on the active scene when available.

signal dandeloon_activated

const FOOTPRINT_SIZE: Vector2i = Vector2i(4, 4)

@export var is_flipped: bool = false
var center_tile: Vector2i = Vector2i.ZERO
var _bob_time: float = 0.0
var _base_sprite_y: float = 0.0

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D


func _ready() -> void:
	add_to_group("dandeloon")
	if sprite != null:
		_base_sprite_y = sprite.position.y


func _process(delta: float) -> void:
	if sprite == null:
		return
	_bob_time += delta * 1.6
	sprite.position.y = _base_sprite_y + sin(_bob_time) * 4.5
	var glow: float = 1.0 + sin(_bob_time * 1.3) * 0.06
	sprite.modulate = Color(glow * 1.03, glow * 1.0, glow * 0.90, 1.0)


func interact() -> void:
	dandeloon_activated.emit()
	var scene: Node = get_tree().current_scene
	if scene != null and scene.has_method("trigger_dandeloon_ending"):
		scene.trigger_dandeloon_ending()


func set_placement_data(center: Vector2i, flipped: bool) -> void:
	center_tile = center
	is_flipped = flipped


func get_center_tile() -> Vector2i:
	return center_tile


func get_occupied_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for offset in BuildableItem.compute_footprint_offsets(FOOTPRINT_SIZE):
		tiles.append(center_tile + offset)
	return tiles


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
