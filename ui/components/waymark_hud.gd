class_name WaymarkHUD
extends Control

## Subtle HUD border indicator pointing toward the active custom map waymark,
## showing a directional arrow, label, and distance in tiles.

const EDGE_MARGIN: float = 42.0

@onready var indicator: PanelContainer = %Indicator
@onready var arrow_control: Control = %ArrowControl
@onready var label_node: Label = %WaymarkLabel

var _active: bool = false
var _target_world_pos: Vector2 = Vector2.ZERO
var _label_text: String = "Waymark"
var _arrow_angle: float = 0.0


func _ready() -> void:
	add_to_group("waymark_hud")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	indicator.visible = false
	arrow_control.draw.connect(_on_arrow_draw)


func _process(_delta: float) -> void:
	if not _active:
		return
	_update_indicator()


func set_waymark(world_pos: Vector2, label: String = "Waymark") -> void:
	_active = true
	_target_world_pos = world_pos
	_label_text = label if not label.is_empty() else "Waymark"
	indicator.visible = true
	_update_indicator()


func clear_waymark() -> void:
	_active = false
	_target_world_pos = Vector2.ZERO
	indicator.visible = false


func is_waymark_active() -> bool:
	return _active


func _update_indicator() -> void:
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return

	var player: Node2D = get_tree().get_first_node_in_group("player") as Node2D
	var origin: Vector2 = player.global_position if player != null else Vector2.ZERO
	var delta: Vector2 = _target_world_pos - origin
	var dist_tiles: int = int(round(delta.length() / float(WorldBounds.TILE_SIZE)))

	if dist_tiles <= 1:
		label_node.text = "%s • Here" % _label_text
	else:
		label_node.text = "%s • %dt" % [_label_text, dist_tiles]

	var dir: Vector2 = delta.normalized() if delta.length_squared() > 0.001 else Vector2.RIGHT
	_arrow_angle = dir.angle()
	arrow_control.queue_redraw()

	var center: Vector2 = vp_size * 0.5
	var max_half: Vector2 = Vector2(
		maxf(20.0, center.x - EDGE_MARGIN - indicator.size.x * 0.5),
		maxf(20.0, center.y - EDGE_MARGIN - indicator.size.y * 0.5)
	)
	var scale_x: float = max_half.x / absf(dir.x) if absf(dir.x) > 0.001 else 1e9
	var scale_y: float = max_half.y / absf(dir.y) if absf(dir.y) > 0.001 else 1e9
	var edge_pos: Vector2 = center + dir * minf(scale_x, scale_y)
	indicator.position = edge_pos - indicator.size * 0.5


func _on_arrow_draw() -> void:
	var c: Vector2 = arrow_control.size * 0.5
	var pts: PackedVector2Array = PackedVector2Array([
		c + Vector2(6.0, 0.0).rotated(_arrow_angle),
		c + Vector2(-4.0, -4.5).rotated(_arrow_angle),
		c + Vector2(-2.0, 0.0).rotated(_arrow_angle),
		c + Vector2(-4.0, 4.5).rotated(_arrow_angle),
	])
	arrow_control.draw_colored_polygon(pts, Color(0.95, 0.76, 0.22, 1.0))
	arrow_control.draw_polyline(
		PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]),
		Color(0.29, 0.215, 0.18, 1.0),
		1.2
	)
