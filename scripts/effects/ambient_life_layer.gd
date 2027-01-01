class_name AmbientLifeLayer
extends Node2D

## Ambient daytime outdoor life around the player:
## - Floating dandelion seeds drifting on the meadow breeze
## - Soft drifting leaves (heavier in Fall)
## - Warm golden-hour summer fireflies when TimeManager.is_summer_firefly_hours()

const COLOR_SEED_FLUFF: Color = Color(1.0, 0.98, 0.86, 0.78)
const COLOR_LEAF_SPRING: Color = Color(0.64, 0.82, 0.54, 0.70)
const COLOR_LEAF_FALL: Color = Color(0.88, 0.58, 0.34, 0.78)
const COLOR_FIREFLY_GLOW: Color = Color(1.0, 0.93, 0.52, 0.92)

var _target: Node2D = null
var _is_interior: bool = false

var _seed_particles: CPUParticles2D = null
var _leaf_particles: CPUParticles2D = null
var _firefly_particles: CPUParticles2D = null


func _ready() -> void:
	name = "AmbientLifeLayer"
	z_index = 45
	_build_emitters()
	refresh_environment_state()


func setup(follow_target: Node2D) -> void:
	_target = follow_target
	if is_instance_valid(_target):
		global_position = _target.global_position
	refresh_environment_state()


func set_interior(inside: bool) -> void:
	_is_interior = inside
	visible = not inside
	refresh_environment_state()


func refresh_environment_state() -> void:
	var exterior_active: bool = not _is_interior
	if _seed_particles != null:
		_seed_particles.emitting = exterior_active

	var is_fall: bool = TimeManager != null and TimeManager.is_fall()
	if _leaf_particles != null:
		_leaf_particles.emitting = exterior_active
		_leaf_particles.color = COLOR_LEAF_FALL if is_fall else COLOR_LEAF_SPRING

	var fireflies_active: bool = (
		exterior_active
		and TimeManager != null
		and TimeManager.is_summer_firefly_hours()
	)
	if _firefly_particles != null:
		_firefly_particles.emitting = fireflies_active


func _process(_delta: float) -> void:
	if is_instance_valid(_target) and not _is_interior:
		global_position = _target.global_position


func _build_emitters() -> void:
	_seed_particles = _create_drift_emitter("DandelionSeeds", {
		"amount": 14,
		"lifetime": 7.5,
		"box_extents": Vector2(280.0, 170.0),
		"direction": Vector2(1.0, 0.18),
		"spread": 24.0,
		"vel_min": 10.0,
		"vel_max": 22.0,
		"gravity": Vector2(0.0, -2.0),
		"scale_min": 1.4,
		"scale_max": 2.4,
		"tint": COLOR_SEED_FLUFF,
	})
	_leaf_particles = _create_drift_emitter("SoftLeaves", {
		"amount": 6,
		"lifetime": 6.5,
		"box_extents": Vector2(280.0, 160.0),
		"direction": Vector2(0.8, 0.55),
		"spread": 30.0,
		"vel_min": 12.0,
		"vel_max": 24.0,
		"gravity": Vector2(0.0, 4.0),
		"scale_min": 1.8,
		"scale_max": 3.0,
		"tint": COLOR_LEAF_SPRING,
	})
	_firefly_particles = _create_drift_emitter("SummerFireflies", {
		"amount": 12,
		"lifetime": 4.5,
		"box_extents": Vector2(250.0, 150.0),
		"direction": Vector2(0.0, -1.0),
		"spread": 180.0,
		"vel_min": 4.0,
		"vel_max": 12.0,
		"gravity": Vector2(0.0, -1.5),
		"scale_min": 1.8,
		"scale_max": 3.2,
		"tint": COLOR_FIREFLY_GLOW,
	})
	_firefly_particles.emitting = false


func _create_drift_emitter(emitter_name: String, cfg: Dictionary) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = emitter_name
	p.amount = int(cfg.get("amount", 10))
	p.lifetime = float(cfg.get("lifetime", 6.0))
	p.preprocess = p.lifetime * 0.5
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = cfg.get("box_extents", Vector2(260.0, 160.0))
	p.direction = cfg.get("direction", Vector2.RIGHT)
	p.spread = float(cfg.get("spread", 30.0))
	p.initial_velocity_min = float(cfg.get("vel_min", 10.0))
	p.initial_velocity_max = float(cfg.get("vel_max", 20.0))
	p.gravity = cfg.get("gravity", Vector2.ZERO)
	p.scale_amount_min = float(cfg.get("scale_min", 1.5))
	p.scale_amount_max = float(cfg.get("scale_max", 2.5))
	p.color = cfg.get("tint", Color.WHITE)

	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
	fade.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 1.0),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	p.color_ramp = fade
	add_child(p)
	return p
