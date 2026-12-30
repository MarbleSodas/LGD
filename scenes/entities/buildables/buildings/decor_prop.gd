class_name DecorProp
extends Node2D

## Lightweight cozy 1x1 decor prop. Reads `buildable_id` metadata to swap its
## sprite texture from Registries.get_buildable(id).
## Special interaction: Restful Cushion saves and advances to the next day.

@export var buildable_id: String = ""
@export var is_flipped: bool = false
var center_tile: Vector2i = Vector2i.ZERO

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D
@onready var collider: CollisionShape2D = get_node_or_null("StaticBody2D/CollisionShape2D") as CollisionShape2D


func _ready() -> void:
	add_to_group("decor_prop")
	if buildable_id.is_empty() and has_meta("buildable_id"):
		buildable_id = str(get_meta("buildable_id"))
	_apply_buildable_visuals()


func _apply_buildable_visuals() -> void:
	if buildable_id.is_empty() or Registries == null:
		return
	var buildable: BuildableItem = Registries.get_buildable(buildable_id)
	if buildable != null and sprite != null:
		var tex: Texture2D = buildable.icon if buildable.icon != null else buildable.preview_texture
		if tex != null:
			sprite.texture = tex
	if buildable_id == "stepping_stones":
		z_index = -1
		if collider != null:
			collider.disabled = true
	else:
		z_index = 0
		if collider != null:
			collider.disabled = false


func interact() -> void:
	if buildable_id == "restful_cushion":
		_rest_until_next_day()
	elif buildable_id == "developer_duck":
		_bounce_prop()
		_spawn_feedback("Quack! (+10% Processor speed)")


func _rest_until_next_day() -> void:
	_spawn_feedback("Sweet dreams...")
	if SaveManager != null and GameState != null and not GameState.current_world_id.is_empty():
		SaveManager.save_game(GameState.current_world_id)
	if TimeManager != null and TimeManager.has_method("advance_to_next_day"):
		TimeManager.advance_to_next_day()


func _bounce_prop() -> void:
	if sprite == null:
		return
	var tween: Tween = create_tween()
	tween.tween_property(sprite, "scale", Vector2(1.18, 0.85), 0.08)
	tween.tween_property(sprite, "scale", Vector2(0.92, 1.12), 0.1)
	tween.tween_property(sprite, "scale", Vector2.ONE, 0.1)


func _spawn_feedback(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.position = Vector2(-48.0, -40.0)
	lbl.z_index = 120
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.98, 0.86, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(0.29, 0.22, 0.18, 1.0))
	lbl.add_theme_constant_override("outline_size", 2)
	add_child(lbl)
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(lbl, "position:y", lbl.position.y - 24.0, 1.1)
	tween.tween_property(lbl, "modulate:a", 0.0, 1.1)
	tween.chain().tween_callback(lbl.queue_free)


func set_placement_data(center: Vector2i, flipped: bool) -> void:
	center_tile = center
	is_flipped = flipped
	if buildable_id.is_empty() and has_meta("buildable_id"):
		buildable_id = str(get_meta("buildable_id"))
	_apply_buildable_visuals()


func get_center_tile() -> Vector2i:
	return center_tile


func get_occupied_tiles() -> Array[Vector2i]:
	return [center_tile]


func get_save_data() -> Dictionary:
	return {
		"buildable_id": buildable_id,
		"center_tile_x": center_tile.x,
		"center_tile_y": center_tile.y,
		"is_flipped": is_flipped,
		"version": 1,
	}


func load_save_data(data: Dictionary) -> void:
	if data.has("buildable_id"):
		buildable_id = str(data["buildable_id"])
		set_meta("buildable_id", buildable_id)
	if data.has("center_tile_x") and data.has("center_tile_y"):
		center_tile = Vector2i(int(data["center_tile_x"]), int(data["center_tile_y"]))
	if data.has("is_flipped"):
		is_flipped = bool(data["is_flipped"])
	_apply_buildable_visuals()
