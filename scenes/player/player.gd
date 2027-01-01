extends CharacterBody2D

## Player movement speeds
@export var walk_speed: float = 160.0
@export var run_speed: float = 220.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

const FOOTSTEP_WALK_INTERVAL: float = 0.34
const FOOTSTEP_RUN_INTERVAL: float = 0.24

var movement_enabled: bool = true
var is_in_interior: bool = false
var facing: String = "down"
var _footstep_timer: float = 0.0

func _ready() -> void:
	_update_animation(Vector2.ZERO)


func _physics_process(delta: float) -> void:
	if not movement_enabled or (DialogueManager and DialogueManager.is_active()):
		velocity = Vector2.ZERO
		_footstep_timer = 0.0
		move_and_slide()
		if not is_in_interior:
			global_position = WorldBounds.clamp_land_position(global_position)
		_update_animation(Vector2.ZERO)
		return

	# Get input direction (8-directional)
	var input_dir := Vector2.ZERO
	input_dir.x = Input.get_axis("Left", "Right")
	input_dir.y = Input.get_axis("Up", "Down")

	# Normalize for consistent diagonal speed
	var direction := input_dir.normalized()

	# Determine speed (shift to run), scaled by ProgressionManager augments/buffs
	var is_sprinting: bool = Input.is_action_pressed("sprint")
	var base_speed: float = run_speed if is_sprinting else walk_speed
	var speed_mult: float = (
		ProgressionManager.get_player_speed_multiplier()
		if ProgressionManager != null
		else 1.0
	)
	if DevModeManager != null:
		speed_mult *= DevModeManager.get_player_speed_multiplier()
	var speed: float = base_speed * speed_mult

	# Apply velocity
	velocity = direction * speed

	_update_animation(direction)
	_update_footsteps(delta, direction.length_squared() > 0.0001, is_sprinting)
	move_and_slide()
	if not is_in_interior:
		global_position = WorldBounds.clamp_land_position(global_position)


func _update_footsteps(delta: float, is_moving: bool, is_sprinting: bool) -> void:
	if not is_moving:
		_footstep_timer = 0.0
		return
	_footstep_timer -= delta
	if _footstep_timer > 0.0:
		return
	_footstep_timer = FOOTSTEP_RUN_INTERVAL if is_sprinting else FOOTSTEP_WALK_INTERVAL
	if AudioManager:
		var step_id: StringName = &"footstep_wood" if is_in_interior else &"footstep_grass"
		AudioManager.play_named_sfx(step_id, -9.0, 0.06, 0.12)

func _update_animation(direction: Vector2) -> void:
	var moving: bool = direction.length_squared() > 0.0001
	if moving:
		if absf(direction.x) > absf(direction.y):
			facing = "left" if direction.x < 0.0 else "right"
		elif direction.y < 0.0:
			facing = "up"
		else:
			facing = "down"

	var prefix: String = "walk" if moving else "idle"
	var animation_name := StringName("%s_%s" % [prefix, facing])
	if sprite.animation != animation_name or not sprite.is_playing():
		sprite.play(animation_name)

	sprite.flip_h = false

func get_interact_area() -> Area2D:
	return $InteractArea


func get_effective_pickup_radius() -> float:
	var base_radius: float = 64.0
	var area: Area2D = get_node_or_null("InteractArea") as Area2D
	if area != null:
		var shape_node: CollisionShape2D = area.get_node_or_null("CollisionShape2D") as CollisionShape2D
		if shape_node != null and shape_node.shape is CircleShape2D:
			base_radius = (shape_node.shape as CircleShape2D).radius
	var mult: float = (
		ProgressionManager.get_pickup_radius_multiplier()
		if ProgressionManager != null
		else 1.0
	)
	return base_radius * mult

func lock_movement() -> void:
	movement_enabled = false
	velocity = Vector2.ZERO

func unlock_movement() -> void:
	movement_enabled = true

func set_in_interior(inside: bool) -> void:
	is_in_interior = inside
