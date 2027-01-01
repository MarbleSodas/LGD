class_name CozyVfx
extends RefCounted

## Lightweight micro-particle bursts and tactile squash/pop helpers for cozy game feel.

const COLOR_DANDELION_FLUFF: Color = Color(1.0, 0.96, 0.78, 0.95)
const COLOR_DANDELION_GOLD: Color = Color(0.98, 0.84, 0.36, 0.95)
const COLOR_LEAF_SAGE: Color = Color(0.58, 0.78, 0.48, 0.92)
const COLOR_SOIL_WARM: Color = Color(0.62, 0.47, 0.35, 0.9)
const COLOR_DUST_CREAM: Color = Color(0.96, 0.91, 0.80, 0.88)
const COLOR_SPARKLE_MINT: Color = Color(0.76, 0.93, 0.78, 0.92)


static func spawn_harvest_burst(parent: Node, world_pos: Vector2, item_id: String = "") -> CPUParticles2D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null

	var gradient := Gradient.new()
	if item_id == "dandelion_tuft" or item_id.contains("dandelion"):
		gradient.set_color(0, COLOR_DANDELION_FLUFF)
		gradient.set_color(1, COLOR_DANDELION_GOLD)
	else:
		gradient.set_color(0, COLOR_LEAF_SAGE)
		gradient.set_color(1, COLOR_DANDELION_FLUFF)

	return _spawn_one_shot(parent, world_pos + Vector2(0.0, -8.0), {
		"amount": 10,
		"lifetime": 0.55,
		"direction": Vector2(0.0, -1.0),
		"spread": 85.0,
		"vel_min": 24.0,
		"vel_max": 52.0,
		"gravity": Vector2(0.0, 55.0),
		"scale_min": 1.5,
		"scale_max": 2.8,
		"color": Color.WHITE,
		"ramp": gradient,
	})


static func spawn_plant_burst(parent: Node, world_pos: Vector2) -> CPUParticles2D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null

	var gradient := Gradient.new()
	gradient.set_color(0, COLOR_SOIL_WARM)
	gradient.set_color(1, COLOR_LEAF_SAGE)

	return _spawn_one_shot(parent, world_pos + Vector2(0.0, 4.0), {
		"amount": 8,
		"lifetime": 0.42,
		"direction": Vector2(0.0, -1.0),
		"spread": 70.0,
		"vel_min": 18.0,
		"vel_max": 38.0,
		"gravity": Vector2(0.0, 95.0),
		"scale_min": 1.2,
		"scale_max": 2.4,
		"color": Color.WHITE,
		"ramp": gradient,
	})


static func spawn_build_burst(parent: Node, world_pos: Vector2) -> CPUParticles2D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null

	return _spawn_one_shot(parent, world_pos + Vector2(0.0, 8.0), {
		"amount": 12,
		"lifetime": 0.45,
		"direction": Vector2(0.0, -0.35),
		"spread": 160.0,
		"vel_min": 22.0,
		"vel_max": 46.0,
		"gravity": Vector2(0.0, 45.0),
		"scale_min": 1.8,
		"scale_max": 3.2,
		"color": COLOR_DUST_CREAM,
		"ramp": null,
	})


static func spawn_delete_burst(parent: Node, world_pos: Vector2) -> CPUParticles2D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null

	return _spawn_one_shot(parent, world_pos + Vector2(0.0, -4.0), {
		"amount": 9,
		"lifetime": 0.42,
		"direction": Vector2(0.0, -1.0),
		"spread": 140.0,
		"vel_min": 20.0,
		"vel_max": 42.0,
		"gravity": Vector2(0.0, 30.0),
		"scale_min": 1.4,
		"scale_max": 2.5,
		"color": COLOR_SPARKLE_MINT,
		"ramp": null,
	})


static func pulse_node_pop(node: Node2D, scale_boost: float = 1.12, duration: float = 0.16) -> void:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return
	var base_scale: Vector2 = node.get_meta("_cozy_base_scale", node.scale)
	node.set_meta("_cozy_base_scale", base_scale)
	var tween: Tween = node.create_tween()
	tween.tween_property(node, "scale", base_scale * scale_boost, duration * 0.45).set_ease(Tween.EASE_OUT)
	tween.tween_property(node, "scale", base_scale, duration * 0.55).set_ease(Tween.EASE_IN_OUT)


static func _spawn_one_shot(parent: Node, world_pos: Vector2, cfg: Dictionary) -> CPUParticles2D:
	var burst := CPUParticles2D.new()
	burst.z_index = 40
	burst.one_shot = true
	burst.explosiveness = 0.88
	burst.amount = int(cfg.get("amount", 8))
	burst.lifetime = float(cfg.get("lifetime", 0.45))
	burst.direction = cfg.get("direction", Vector2.UP)
	burst.spread = float(cfg.get("spread", 90.0))
	burst.gravity = cfg.get("gravity", Vector2(0.0, 60.0))
	burst.initial_velocity_min = float(cfg.get("vel_min", 20.0))
	burst.initial_velocity_max = float(cfg.get("vel_max", 45.0))
	burst.scale_amount_min = float(cfg.get("scale_min", 1.5))
	burst.scale_amount_max = float(cfg.get("scale_max", 2.5))
	burst.color = cfg.get("color", Color.WHITE)
	var ramp: Gradient = cfg.get("ramp", null) as Gradient
	if ramp != null:
		burst.color_initial_ramp = ramp

	var alpha_curve := Gradient.new()
	alpha_curve.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	alpha_curve.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	burst.color_ramp = alpha_curve

	parent.add_child(burst)
	burst.global_position = world_pos
	burst.emitting = true
	burst.finished.connect(burst.queue_free)
	return burst
