extends CharacterBody2D

## Player movement speeds
@export var walk_speed: float = 160.0
@export var run_speed: float = 220.0

@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D

var movement_enabled: bool = true
var facing: String = "down"

func _ready() -> void:
	_update_animation(Vector2.ZERO)


func _physics_process(_delta: float) -> void:
	if not movement_enabled or (DialogueManager and DialogueManager.is_active()):
		velocity = Vector2.ZERO
		move_and_slide()
		global_position = WorldBounds.clamp_land_position(global_position)
		_update_animation(Vector2.ZERO)
		return

	# Get input direction (8-directional)
	var input_dir := Vector2.ZERO
	input_dir.x = Input.get_axis("Left", "Right")
	input_dir.y = Input.get_axis("Up", "Down")

	# Normalize for consistent diagonal speed
	var direction := input_dir.normalized()

	# Determine speed (shift to run)
	var speed := run_speed if Input.is_action_pressed("sprint") else walk_speed

	# Apply velocity
	velocity = direction * speed

	_update_animation(direction)
	move_and_slide()
	global_position = WorldBounds.clamp_land_position(global_position)

func _update_animation(direction: Vector2) -> void:
	var moving: bool = direction.length_squared() > 0.0001
	if moving:
		if absf(direction.x) > absf(direction.y):
			facing = "side"
		elif direction.y < 0.0:
			facing = "up"
		else:
			facing = "down"

	var prefix: String = "walk" if moving else "idle"
	var animation_name := StringName("%s_%s" % [prefix, facing])
	if sprite.animation != animation_name:
		sprite.play(animation_name)

	# The side row faces right, so flip it when moving left.
	if facing == "side":
		if direction.x != 0.0:
			sprite.flip_h = direction.x < 0.0
	else:
		sprite.flip_h = false

func get_interact_area() -> Area2D:
	return $InteractArea

func lock_movement() -> void:
	movement_enabled = false
	velocity = Vector2.ZERO

func unlock_movement() -> void:
	movement_enabled = true
