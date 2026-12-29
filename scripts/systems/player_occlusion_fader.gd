class_name PlayerOcclusionFader
extends Node

## Smoothly reduces opacity of foreground world objects in YSortRoot when the
## player walks behind them so the player remains visible.
##
## Modulates only visual Sprite2D.self_modulate.a so it never conflicts with
## DeletionManager (which uses Node2D.modulate) or UI prompts / overlays.

const ALPHA_SNAP_EPSILON: float = 0.005
const CULL_DISTANCE_X: float = 256.0
const CULL_DISTANCE_Y: float = 256.0

## Target alpha applied to occluding sprites in front of the player.
@export_range(0.1, 1.0, 0.05) var occluded_alpha: float = 0.45
## Exponential smoothing rate for fading in and out.
@export var fade_speed: float = 12.0
## Player visual silhouette in player-local space (excludes bottom ankle pixels
## so tiny ground sprouts at the player's feet do not flicker).
@export var player_body_rect_local: Rect2 = Rect2(-11.0, -50.0, 22.0, 42.0)

static var _opaque_rect_cache: Dictionary = {}

var ysort_root: Node2D = null
var player: Node2D = null

## Maps occluder root Node2D -> current alpha (float).
var _faded_nodes: Dictionary = {}


func setup(root: Node2D, player_node: Node2D) -> void:
	ysort_root = root
	player = player_node


func _process(delta: float) -> void:
	update_occlusion(delta)


func update_occlusion(delta: float) -> void:
	var active_occluders: Dictionary = {}

	if (
		is_instance_valid(ysort_root)
		and is_instance_valid(player)
		and ysort_root.visible
		and player.get_parent() == ysort_root
	):
		var player_pos: Vector2 = player.global_position
		var player_rect := Rect2(
			player_pos + player_body_rect_local.position,
			player_body_rect_local.size
		)

		for child in ysort_root.get_children():
			if not _is_occluder_candidate(child):
				continue
			var node: Node2D = child as Node2D
			var dy: float = node.global_position.y - player_pos.y
			if dy <= 0.0 or dy > CULL_DISTANCE_Y:
				continue
			if absf(node.global_position.x - player_pos.x) > CULL_DISTANCE_X:
				continue

			var visual_rect: Rect2 = get_node_visual_world_rect(node)
			if visual_rect.has_area() and visual_rect.intersects(player_rect):
				active_occluders[node] = true
				if not _faded_nodes.has(node):
					_faded_nodes[node] = 1.0

	var blend: float = clampf(1.0 - exp(-fade_speed * maxf(delta, 0.0)), 0.0, 1.0)
	var to_remove: Array = []

	for node in _faded_nodes.keys():
		if not is_instance_valid(node):
			to_remove.append(node)
			continue

		var target_alpha: float = occluded_alpha if active_occluders.has(node) else 1.0
		var current_alpha: float = float(_faded_nodes[node])
		var next_alpha: float = lerpf(current_alpha, target_alpha, blend)
		if absf(next_alpha - target_alpha) <= ALPHA_SNAP_EPSILON:
			next_alpha = target_alpha

		_faded_nodes[node] = next_alpha
		_apply_alpha_to_node(node, next_alpha)

		if not active_occluders.has(node) and is_equal_approx(next_alpha, 1.0):
			to_remove.append(node)

	for node in to_remove:
		_faded_nodes.erase(node)


func reset_all() -> void:
	for node in _faded_nodes.keys():
		if is_instance_valid(node):
			_apply_alpha_to_node(node, 1.0)
	_faded_nodes.clear()


func is_node_faded(node: Node2D) -> bool:
	return _faded_nodes.has(node) and float(_faded_nodes[node]) < 0.999


func get_node_alpha(node: Node2D) -> float:
	if _faded_nodes.has(node):
		return float(_faded_nodes[node])
	return 1.0


func _is_occluder_candidate(node: Node) -> bool:
	if node == player or not (node is Node2D):
		return false
	if node is CharacterBody2D:
		return false
	return (node as Node2D).visible


static func get_visual_sprites(node: Node2D) -> Array[Sprite2D]:
	var result: Array[Sprite2D] = []
	if node is Sprite2D:
		result.append(node as Sprite2D)
		return result
	_collect_visual_sprites(node, result)
	return result


static func _collect_visual_sprites(node: Node, out_sprites: Array[Sprite2D]) -> void:
	for child in node.get_children():
		if child is Area2D or child is Control:
			continue
		if child is Sprite2D:
			if (child as Sprite2D).visible:
				out_sprites.append(child as Sprite2D)
		elif child is Node2D and (child as Node2D).visible:
			_collect_visual_sprites(child, out_sprites)


static func _apply_alpha_to_node(node: Node2D, alpha: float) -> void:
	var sprites: Array[Sprite2D] = get_visual_sprites(node)
	for sprite in sprites:
		sprite.self_modulate.a = alpha


static func get_node_visual_world_rect(node: Node2D) -> Rect2:
	var sprites: Array[Sprite2D] = get_visual_sprites(node)
	var combined := Rect2()
	var has_rect: bool = false

	for sprite in sprites:
		var rect: Rect2 = get_sprite_visual_world_rect(sprite)
		if not rect.has_area():
			continue
		if not has_rect:
			combined = rect
			has_rect = true
		else:
			combined = combined.merge(rect)

	return combined


static func get_sprite_visual_world_rect(sprite: Sprite2D) -> Rect2:
	if sprite == null or sprite.texture == null:
		return Rect2()

	var frame_size: Vector2 = _get_sprite_frame_size(sprite)
	if frame_size.x <= 0.0 or frame_size.y <= 0.0:
		return Rect2()

	var local_opaque: Rect2 = _get_cached_opaque_rect(sprite, frame_size)
	if sprite.flip_h:
		local_opaque.position.x = frame_size.x - (local_opaque.position.x + local_opaque.size.x)
	if sprite.flip_v:
		local_opaque.position.y = frame_size.y - (local_opaque.position.y + local_opaque.size.y)

	var origin: Vector2 = sprite.offset - (frame_size * 0.5 if sprite.centered else Vector2.ZERO)
	var local_rect := Rect2(origin + local_opaque.position, local_opaque.size)
	var xform: Transform2D = sprite.get_global_transform()
	var p0: Vector2 = xform * local_rect.position
	var p1: Vector2 = xform * Vector2(local_rect.end.x, local_rect.position.y)
	var p2: Vector2 = xform * local_rect.end
	var p3: Vector2 = xform * Vector2(local_rect.position.x, local_rect.end.y)

	var min_x: float = minf(minf(p0.x, p1.x), minf(p2.x, p3.x))
	var min_y: float = minf(minf(p0.y, p1.y), minf(p2.y, p3.y))
	var max_x: float = maxf(maxf(p0.x, p1.x), maxf(p2.x, p3.x))
	var max_y: float = maxf(maxf(p0.y, p1.y), maxf(p2.y, p3.y))
	return Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))


static func _get_sprite_frame_size(sprite: Sprite2D) -> Vector2:
	var tex_size: Vector2 = sprite.texture.get_size()
	if sprite.region_enabled and sprite.region_rect.size.x > 0.0 and sprite.region_rect.size.y > 0.0:
		tex_size = sprite.region_rect.size
	var hframes: int = maxi(1, sprite.hframes)
	var vframes: int = maxi(1, sprite.vframes)
	return Vector2(tex_size.x / float(hframes), tex_size.y / float(vframes))


static func _get_cached_opaque_rect(sprite: Sprite2D, frame_size: Vector2) -> Rect2:
	var texture: Texture2D = sprite.texture
	var tex_key: String = texture.resource_path if not texture.resource_path.is_empty() else str(texture.get_instance_id())
	var region_key: String = str(sprite.region_rect) if sprite.region_enabled else "full"
	var cache_key: String = "%s|%s|%d|%d|%d" % [tex_key, region_key, sprite.hframes, sprite.vframes, sprite.frame]
	if _opaque_rect_cache.has(cache_key):
		return _opaque_rect_cache[cache_key]

	var fallback := Rect2(Vector2.ZERO, frame_size)
	var img: Image = texture.get_image()
	if img == null or img.is_empty():
		_opaque_rect_cache[cache_key] = fallback
		return fallback
	if img.is_compressed() and img.decompress() != OK:
		_opaque_rect_cache[cache_key] = fallback
		return fallback

	var base_pos := Vector2i.ZERO
	if sprite.region_enabled and sprite.region_rect.size.x > 0.0 and sprite.region_rect.size.y > 0.0:
		base_pos = Vector2i(int(sprite.region_rect.position.x), int(sprite.region_rect.position.y))

	var hframes: int = maxi(1, sprite.hframes)
	var fw: int = maxi(1, int(roundf(frame_size.x)))
	var fh: int = maxi(1, int(roundf(frame_size.y)))
	var col: int = sprite.frame % hframes
	var row: int = sprite.frame / hframes
	var frame_rect := Rect2i(base_pos + Vector2i(col * fw, row * fh), Vector2i(fw, fh))
	var clipped: Rect2i = frame_rect.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	if clipped.size.x <= 0 or clipped.size.y <= 0:
		_opaque_rect_cache[cache_key] = fallback
		return fallback

	var sub_img: Image = img.get_region(clipped)
	var used: Rect2i = sub_img.get_used_rect()
	var result: Rect2 = Rect2(Vector2(used.position), Vector2(used.size)) if used.has_area() else fallback
	_opaque_rect_cache[cache_key] = result
	return result
