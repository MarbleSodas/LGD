class_name RatVisuals
extends Node2D

const COLOR_HARVEST_GOLD := Color(1.0, 0.905882, 0.670588, 1.0) # #FFE7AB
const COLOR_HARVEST_MEADOW := Color(0.745098, 0.878431, 0.588235, 1.0) # #BEE096
const COLOR_DEPOSIT_CREAM := Color(1.0, 0.968627, 0.839216, 1.0) # #FFF7D6
const HARVEST_PALETTE_MAX_SAMPLES: int = 16
const HARVEST_MIN_ALPHA: float = 0.5
const HARVEST_OUTLINE_VALUE_THRESHOLD: float = 0.18

static var _source_palette_cache: Dictionary = {}

@export var body_sprite: AnimatedSprite2D
@export var carry_badge: Node2D
@export var held_item_sprite: Sprite2D
@export var count_label: Label
@export var inventory: RatInventory
@export var harvest_particles: CPUParticles2D

var facing: String = "down"
var _current_action: String = "idle"

var _base_body_offset_y: float = -15.0
var _base_badge_pos_y: float = -28.0
var _base_item_pos_y: float = 0.0
var _base_label_pos_y: float = -1.0

var _bob_timer: float = 0.0
var _bob_offset: float = 0.0
var _hover_timer: float = 0.0
var _last_item_count: int = 0
var _has_carried_items: bool = false
var _world_visible: bool = true
var _pop_tween: Tween = null
var _harvest_palette_gradient: Gradient = null
var _cosmetic_overlay: Node2D = null
var _cosmetic_mode: String = "none"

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
		_apply_harvest_palette(PackedColorArray([COLOR_HARVEST_GOLD, COLOR_HARVEST_MEADOW]))

	_setup_cosmetic_overlay()
	update_held_item_visual()
	update_cosmetics()
	play_idle()


func _setup_cosmetic_overlay() -> void:
	_cosmetic_overlay = Node2D.new()
	_cosmetic_overlay.name = "CosmeticOverlay"
	_cosmetic_overlay.z_index = 2
	add_child(_cosmetic_overlay)
	_cosmetic_overlay.draw.connect(_draw_cosmetics)
	if ProgressionManager != null and not ProgressionManager.progression_changed.is_connected(update_cosmetics):
		ProgressionManager.progression_changed.connect(update_cosmetics)
	if TimeManager != null and not TimeManager.season_changed.is_connected(_on_cosmetic_season_changed):
		TimeManager.season_changed.connect(_on_cosmetic_season_changed)


func _on_cosmetic_season_changed(_season: int, _year: int) -> void:
	update_cosmetics()


func update_cosmetics() -> void:
	var mode: String = "none"
	if ProgressionManager != null:
		mode = str(ProgressionManager.mouse_cosmetic_mode)
	if mode == "none" and TimeManager != null and TimeManager.is_fall():
		mode = "fall_leaf"
	_cosmetic_mode = mode
	if _cosmetic_overlay != null:
		_cosmetic_overlay.visible = _world_visible and _cosmetic_mode != "none"
		_cosmetic_overlay.queue_redraw()


func _draw_cosmetics() -> void:
	if _cosmetic_overlay == null or _cosmetic_mode == "none":
		return
	var bob_y: float = _bob_offset
	if _cosmetic_mode == "hat" or _cosmetic_mode == "both":
		# Cozy straw/mushroom cap hat.
		_cosmetic_overlay.draw_rect(Rect2(Vector2(-8.0, -23.0 + bob_y), Vector2(16.0, 3.0)), Color(0.95, 0.80, 0.45, 0.96), true)
		_cosmetic_overlay.draw_rect(Rect2(Vector2(-5.0, -27.0 + bob_y), Vector2(10.0, 4.0)), Color(0.84, 0.38, 0.30, 0.96), true)
	elif _cosmetic_mode == "fall_leaf":
		# Tiny autumn leaf hat during Fall!
		_cosmetic_overlay.draw_circle(Vector2(0.0, -24.0 + bob_y), 4.0, Color(0.92, 0.48, 0.22, 0.95))
		_cosmetic_overlay.draw_line(Vector2(0.0, -28.0 + bob_y), Vector2(2.0, -30.0 + bob_y), Color(0.42, 0.28, 0.16, 1.0), 1.5)
	if _cosmetic_mode == "scarf" or _cosmetic_mode == "both":
		# Cozy scarf accent around neck.
		_cosmetic_overlay.draw_rect(Rect2(Vector2(-6.0, -10.0 + bob_y), Vector2(12.0, 3.0)), Color(0.86, 0.32, 0.32, 0.94), true)
		_cosmetic_overlay.draw_rect(Rect2(Vector2(3.0, -8.0 + bob_y), Vector2(3.0, 5.0)), Color(0.76, 0.26, 0.26, 0.94), true)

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

func play_harvest(source: Node = null) -> void:
	_current_action = "harvest"
	if source != null:
		set_harvest_source(source)
	elif _harvest_palette_gradient == null:
		set_harvest_source(null)
	_set_harvest_particles(true)
	_play_current_animation()

func set_harvest_source(source: Node) -> void:
	var colors: PackedColorArray = extract_source_colors(source)
	if colors.is_empty():
		colors = PackedColorArray([COLOR_HARVEST_GOLD, COLOR_HARVEST_MEADOW])
	_apply_harvest_palette(colors)

func _apply_harvest_palette(colors: PackedColorArray) -> void:
	_harvest_palette_gradient = _build_palette_gradient(colors)
	if harvest_particles:
		harvest_particles.color = Color.WHITE
		harvest_particles.color_initial_ramp = _harvest_palette_gradient

static func extract_source_colors(source: Node) -> PackedColorArray:
	if source == null:
		return PackedColorArray()

	var sprites: Array[Node] = []
	_collect_source_sprites(source, sprites)

	var combined := PackedColorArray()
	for sprite in sprites:
		var sprite_colors: PackedColorArray = _sample_sprite_colors(sprite)
		for col in sprite_colors:
			combined.append(col)

	return _downsample_colors(combined, HARVEST_PALETTE_MAX_SAMPLES)

static func _collect_source_sprites(node: Node, out_sprites: Array[Node]) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	if node is Sprite2D or node is AnimatedSprite2D:
		out_sprites.append(node)
		return
	for child in node.get_children():
		_collect_source_sprites(child, out_sprites)

static func _sample_sprite_colors(node: Node) -> PackedColorArray:
	var texture: Texture2D = null
	var sample_rect := Rect2i()
	var use_rect: bool = false
	var tint := Color.WHITE

	if node is Sprite2D:
		var sprite: Sprite2D = node as Sprite2D
		texture = sprite.texture
		if texture == null:
			return PackedColorArray()
		tint = sprite.modulate * sprite.self_modulate
		var tex_size := Vector2i(int(texture.get_width()), int(texture.get_height()))
		sample_rect = Rect2i(Vector2i.ZERO, tex_size)
		if sprite.region_enabled and sprite.region_rect.size.x > 0.0 and sprite.region_rect.size.y > 0.0:
			sample_rect = Rect2i(
				Vector2i(int(sprite.region_rect.position.x), int(sprite.region_rect.position.y)),
				Vector2i(int(sprite.region_rect.size.x), int(sprite.region_rect.size.y))
			)
		var hframes: int = maxi(1, sprite.hframes)
		var vframes: int = maxi(1, sprite.vframes)
		if hframes > 1 or vframes > 1:
			var frame_w: int = maxi(1, sample_rect.size.x / hframes)
			var frame_h: int = maxi(1, sample_rect.size.y / vframes)
			var col_idx: int = sprite.frame % hframes
			var row_idx: int = sprite.frame / hframes
			sample_rect = Rect2i(
				sample_rect.position + Vector2i(col_idx * frame_w, row_idx * frame_h),
				Vector2i(frame_w, frame_h)
			)
		use_rect = true
	elif node is AnimatedSprite2D:
		var anim_sprite: AnimatedSprite2D = node as AnimatedSprite2D
		if anim_sprite.sprite_frames == null or not anim_sprite.sprite_frames.has_animation(anim_sprite.animation):
			return PackedColorArray()
		texture = anim_sprite.sprite_frames.get_frame_texture(anim_sprite.animation, anim_sprite.frame)
		if texture == null:
			return PackedColorArray()
		tint = anim_sprite.modulate * anim_sprite.self_modulate
		sample_rect = Rect2i(Vector2i.ZERO, Vector2i(int(texture.get_width()), int(texture.get_height())))
		use_rect = true
	else:
		return PackedColorArray()

	var tex_key: String = texture.resource_path if not texture.resource_path.is_empty() else str(texture.get_instance_id())
	var cache_key: String = "%s|%d,%d,%d,%d|%s" % [
		tex_key,
		sample_rect.position.x,
		sample_rect.position.y,
		sample_rect.size.x,
		sample_rect.size.y,
		tint.to_html(true)
	]
	if _source_palette_cache.has(cache_key):
		return _source_palette_cache[cache_key]

	var img: Image = texture.get_image()
	if img == null or img.is_empty():
		return PackedColorArray()
	if img.is_compressed():
		if img.decompress() != OK:
			return PackedColorArray()

	var img_bounds := Rect2i(Vector2i.ZERO, img.get_size())
	var rect: Rect2i = sample_rect.intersection(img_bounds) if use_rect else img_bounds
	if rect.size.x <= 0 or rect.size.y <= 0:
		return PackedColorArray()

	var all_opaque := PackedColorArray()
	var bright_opaque := PackedColorArray()
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var px: Color = img.get_pixel(x, y)
			if px.a < HARVEST_MIN_ALPHA:
				continue
			var tinted := Color(px.r * tint.r, px.g * tint.g, px.b * tint.b, 1.0)
			all_opaque.append(tinted)
			if tinted.v > HARVEST_OUTLINE_VALUE_THRESHOLD:
				bright_opaque.append(tinted)

	var pool: PackedColorArray = bright_opaque if not bright_opaque.is_empty() else all_opaque
	var sampled: PackedColorArray = _downsample_colors(pool, HARVEST_PALETTE_MAX_SAMPLES)
	_source_palette_cache[cache_key] = sampled
	return sampled

static func _downsample_colors(pool: PackedColorArray, max_count: int) -> PackedColorArray:
	var total: int = pool.size()
	if total <= max_count:
		return pool
	var result := PackedColorArray()
	result.resize(max_count)
	for i in range(max_count):
		var idx: int = int(floor(float(i) * float(total) / float(max_count)))
		result[i] = pool[mini(idx, total - 1)]
	return result

static func _build_palette_gradient(colors: PackedColorArray) -> Gradient:
	var gradient := Gradient.new()
	gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var count: int = colors.size()
	if count == 0:
		gradient.offsets = PackedFloat32Array([0.0])
		gradient.colors = PackedColorArray([COLOR_HARVEST_GOLD])
		return gradient
	var offsets := PackedFloat32Array()
	offsets.resize(count)
	for i in range(count):
		offsets[i] = float(i) / float(count)
	gradient.offsets = offsets
	gradient.colors = colors
	return gradient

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

func play_harvest_burst(source: Node = null) -> void:
	if source != null:
		set_harvest_source(source)
	if _harvest_palette_gradient != null:
		_spawn_burst(Color.WHITE, 12, _harvest_palette_gradient)
	else:
		_spawn_burst(COLOR_HARVEST_GOLD, 8)
		_spawn_burst(COLOR_HARVEST_MEADOW, 4)

func play_deposit_burst() -> void:
	_spawn_burst(COLOR_DEPOSIT_CREAM, 6)

func _spawn_burst(tint: Color, count: int, palette: Gradient = null) -> void:
	if not is_inside_tree() or (body_sprite and not body_sprite.visible):
		return

	var burst := CPUParticles2D.new()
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
	burst.scale_amount_min = 1.0
	burst.scale_amount_max = 2.0
	burst.color = tint
	if palette != null:
		burst.color_initial_ramp = palette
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
	if _cosmetic_overlay != null and _cosmetic_overlay.visible:
		_cosmetic_overlay.queue_redraw()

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
	if _cosmetic_overlay != null:
		_cosmetic_overlay.visible = visible_state and _cosmetic_mode != "none"
