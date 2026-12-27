class_name RatVisuals
extends Node2D

const COLOR_HARVEST_GOLD := Color(1.0, 0.905882, 0.670588, 1.0) # #FFE7AB
const COLOR_HARVEST_MEADOW := Color(0.745098, 0.878431, 0.588235, 1.0) # #BEE096
const COLOR_DEPOSIT_CREAM := Color(1.0, 0.968627, 0.839216, 1.0) # #FFF7D6

@export var body_sprite: AnimatedSprite2D
@export var carry_badge: Node2D
@export var held_item_sprite: Sprite2D
@export var count_label: Label
@export var inventory: RatInventory
@export var harvest_particles: CPUParticles2D

var facing: String = "down"
var _current_action: String = "idle"

var _base_body_offset_y: float = -14.0
var _base_badge_pos_y: float = -27.0
var _base_item_pos_y: float = 0.0
var _base_label_pos_y: float = -1.0

var _bob_timer: float = 0.0
var _bob_offset: float = 0.0
var _hover_timer: float = 0.0
var _last_item_count: int = 0
var _has_carried_items: bool = false
var _world_visible: bool = true
var _pop_tween: Tween = null

func _ready() -> void:
	if inventory:
		inventory.inventory_changed.connect(update_held_item_visual)

	# Initialize base positions from current inspector values
	if body_sprite:
		_base_body_offset_y = body_sprite.offset.y
	if carry_badge:
		_base_badge_pos_y = carry_badge.position.y
	if held_item_sprite:
		_base_item_pos_y = held_item_sprite.position.y
	if count_label:
		_base_label_pos_y = count_label.position.y

	if harvest_particles:
		harvest_particles.emitting = false

	update_held_item_visual()
	play_idle()

func _process(delta: float) -> void:
	if carry_badge and _has_carried_items and _world_visible:
		_hover_timer += delta * 3.8
		var hover_offset: float = roundf(sin(_hover_timer) * 1.5)
		carry_badge.position.y = _base_badge_pos_y + hover_offset + roundf(_bob_offset * 0.5)

func update_held_item_visual() -> void:
	if not held_item_sprite or not inventory:
		return

	if not inventory.has_items():
		_has_carried_items = false
		_last_item_count = 0
		_hover_timer = 0.0
		held_item_sprite.texture = null
		if count_label:
			count_label.text = ""
		if carry_badge:
			carry_badge.visible = false
			carry_badge.position.y = _base_badge_pos_y
		return

	# Show first item
	var first_id: String = inventory.get_first_item_id()
	var item: InventoryItem = Registries.get_item(first_id) if Registries else null

	if item:
		held_item_sprite.texture = item.icon
	else:
		held_item_sprite.texture = null

	var total: int = inventory.get_total_count()
	if count_label:
		count_label.text = str(total) if total > 1 else ""

	_has_carried_items = item != null
	if carry_badge:
		carry_badge.visible = _has_carried_items and _world_visible
		if total > _last_item_count and is_inside_tree() and carry_badge.visible:
			_play_badge_pop()
	_last_item_count = total

func _play_badge_pop() -> void:
	if not carry_badge:
		return
	if _pop_tween and _pop_tween.is_running():
		_pop_tween.kill()
	carry_badge.scale = Vector2(1.22, 1.22)
	_pop_tween = create_tween()
	_pop_tween.tween_property(carry_badge, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func set_facing_direction(direction: Vector2) -> void:
	if direction.length_squared() <= 0.0001:
		return

	if absf(direction.x) >= absf(direction.y):
		facing = "left" if direction.x < 0.0 else "right"
	elif direction.y < 0.0:
		facing = "up"
	else:
		facing = "down"

	_play_current_animation()

func face_target(from_pos: Vector2, target_pos: Vector2) -> void:
	var delta: Vector2 = target_pos - from_pos
	if delta.length_squared() > 0.0001:
		set_facing_direction(delta)

func play_idle() -> void:
	_current_action = "idle"
	_set_harvest_particles(false)
	_play_current_animation()

func play_walk() -> void:
	_current_action = "walk"
	_set_harvest_particles(false)
	_play_current_animation()

func play_harvest() -> void:
	_current_action = "harvest"
	_set_harvest_particles(true)
	_play_current_animation()

func play_deposit() -> void:
	_current_action = "deposit"
	_set_harvest_particles(false)
	_play_current_animation()

func get_current_action() -> String:
	return _current_action

func _play_current_animation() -> void:
	if body_sprite == null or body_sprite.sprite_frames == null:
		return

	var frames: SpriteFrames = body_sprite.sprite_frames
	var anim_prefix: String = "harvest" if _current_action == "deposit" else _current_action
	var anim_name := StringName("%s_%s" % [anim_prefix, facing])

	if not frames.has_animation(anim_name):
		var fallback := StringName("idle_%s" % facing)
		if frames.has_animation(fallback):
			anim_name = fallback
		elif frames.has_animation(&"idle_down"):
			anim_name = &"idle_down"
		else:
			return

	body_sprite.flip_h = false
	if _current_action == "deposit":
		if body_sprite.animation != anim_name or not body_sprite.is_playing():
			body_sprite.play_backwards(anim_name)
	else:
		if body_sprite.animation != anim_name or not body_sprite.is_playing():
			body_sprite.play(anim_name)

func _set_harvest_particles(active: bool) -> void:
	if harvest_particles:
		harvest_particles.emitting = active and (body_sprite == null or body_sprite.visible)

func play_harvest_burst() -> void:
	_spawn_burst(COLOR_HARVEST_GOLD, 8)
	_spawn_burst(COLOR_HARVEST_MEADOW, 4)

func play_deposit_burst() -> void:
	_spawn_burst(COLOR_DEPOSIT_CREAM, 6)

func _spawn_burst(tint: Color, count: int) -> void:
	if not is_inside_tree() or (body_sprite and not body_sprite.visible):
		return

	var burst := CPUParticles2D.new()
	burst.z_index = 3
	burst.position = Vector2(0, -10)
	burst.one_shot = true
	burst.explosiveness = 0.85
	burst.amount = count
	burst.lifetime = 0.45
	burst.direction = Vector2(0, -1)
	burst.spread = 80.0
	burst.gravity = Vector2(0, 95)
	burst.initial_velocity_min = 22.0
	burst.initial_velocity_max = 44.0
	burst.scale_amount_min = 2.0
	burst.scale_amount_max = 3.0
	burst.color = tint
	add_child(burst)
	burst.emitting = true
	burst.finished.connect(burst.queue_free)

func update_bob(delta: float, is_moving: bool) -> void:
	if not body_sprite:
		return

	if is_moving:
		_bob_timer += delta * 14.0
		_bob_offset = sin(_bob_timer) * 1.0
	else:
		var current_bob: float = body_sprite.offset.y - _base_body_offset_y
		_bob_offset = lerpf(current_bob, 0.0, delta * 10.0)
		_bob_timer = 0.0

	body_sprite.offset.y = _base_body_offset_y + _bob_offset

	if not carry_badge:
		if held_item_sprite:
			held_item_sprite.position.y = _base_item_pos_y + _bob_offset
		if count_label:
			count_label.position.y = _base_label_pos_y + _bob_offset

func reset_bob() -> void:
	_bob_timer = 0.0
	_bob_offset = 0.0
	if body_sprite:
		body_sprite.offset.y = _base_body_offset_y
	if carry_badge:
		carry_badge.position.y = _base_badge_pos_y
	else:
		if held_item_sprite:
			held_item_sprite.position.y = _base_item_pos_y
		if count_label:
			count_label.position.y = _base_label_pos_y

func set_visible_in_world(visible_state: bool) -> void:
	_world_visible = visible_state
	if body_sprite:
		body_sprite.visible = visible_state
	if carry_badge:
		carry_badge.visible = visible_state and _has_carried_items
	if held_item_sprite:
		held_item_sprite.visible = visible_state
	if count_label:
		count_label.visible = visible_state
	if harvest_particles:
		harvest_particles.visible = visible_state
		if not visible_state:
			harvest_particles.emitting = false
