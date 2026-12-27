extends Control

## Animated cozy storybook pastel meadow backdrop for the Start Menu.
## Uses colors strictly from the LGD Master Palette (no pure black or white).

const SKY_TOP := Color("#C2E8DF")
const SKY_MID := Color("#E6F7F0")
const SKY_HORIZON := Color("#FFFBF0")
const SUN_GLOW := Color("#FFF7D6")
const SUN_CORE := Color("#FFE7AB")

const CLOUD_MAIN := Color("#FFFBF0")
const CLOUD_SHADE := Color("#E6F7F0")

const HILL_FAR := Color("#DDF0B4")
const HILL_MID := Color("#BEE096")
const HILL_NEAR := Color("#98C47B")
const HILL_FOREGROUND := Color("#73A168")
const PATH_COLOR := Color("#EDD8B0")
const PATH_EDGE := Color("#D6B889")

const SPARKLE_LIGHT := Color("#FFF7D6")
const SPARKLE_GOLD := Color("#FAD082")

var _time: float = 0.0
var _clouds: Array[Dictionary] = [
	{"x": 0.12, "y": 0.16, "scale": 1.15, "speed": 0.008},
	{"x": 0.48, "y": 0.11, "scale": 0.90, "speed": 0.006},
	{"x": 0.80, "y": 0.21, "scale": 1.25, "speed": 0.009},
	{"x": 0.28, "y": 0.27, "scale": 0.72, "speed": 0.005},
]
var _motes: Array[Dictionary] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_init_motes()


func _init_motes() -> void:
	_motes.clear()
	var seeds: Array[Vector2] = [
		Vector2(0.08, 0.56), Vector2(0.16, 0.70), Vector2(0.24, 0.48),
		Vector2(0.32, 0.80), Vector2(0.66, 0.52), Vector2(0.74, 0.68),
		Vector2(0.84, 0.44), Vector2(0.91, 0.74), Vector2(0.45, 0.62),
		Vector2(0.58, 0.78), Vector2(0.19, 0.36), Vector2(0.78, 0.32),
	]
	for i in range(seeds.size()):
		_motes.append({
			"base": seeds[i],
			"phase": float(i) * 0.95,
			"radius": 2.0 + float(i % 3),
			"speed": 0.6 + float(i % 4) * 0.2,
		})


func _process(delta: float) -> void:
	_time += delta
	for cloud in _clouds:
		cloud["x"] = fmod(float(cloud["x"]) + float(cloud["speed"]) * delta, 1.3)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w <= 0.0 or h <= 0.0:
		return

	_draw_sky(w, h)
	_draw_sun(w, h)
	_draw_clouds(w, h)
	_draw_hills(w, h)
	_draw_motes(w, h)


func _draw_sky(w: float, h: float) -> void:
	var sky_h := h * 0.68
	var bands := 14
	for i in range(bands):
		var t0 := float(i) / float(bands)
		var t1 := float(i + 1) / float(bands)
		var col := SKY_TOP.lerp(SKY_MID, minf(t0 * 1.8, 1.0)) if t0 < 0.55 else SKY_MID.lerp(SKY_HORIZON, (t0 - 0.55) / 0.45)
		draw_rect(Rect2(0.0, sky_h * t0, w, sky_h * (t1 - t0) + 1.5), col)
	draw_rect(Rect2(0.0, sky_h, w, h - sky_h), SKY_HORIZON)


func _draw_sun(w: float, h: float) -> void:
	var sun_pos := Vector2(w * 0.82, h * 0.19)
	var pulse := sin(_time * 1.1) * 3.0
	draw_circle(sun_pos, 64.0 + pulse, Color(SUN_GLOW, 0.35))
	draw_circle(sun_pos, 42.0 + pulse * 0.5, Color(SUN_GLOW, 0.65))
	draw_circle(sun_pos, 26.0, SUN_CORE)


func _draw_clouds(w: float, h: float) -> void:
	for cloud in _clouds:
		var cx := (float(cloud["x"]) - 0.15) * w
		var cy := float(cloud["y"]) * h
		var s := float(cloud["scale"])
		_draw_cloud_puff(Vector2(cx, cy), s)


func _draw_cloud_puff(pos: Vector2, s: float) -> void:
	# Soft underside shadow
	draw_circle(pos + Vector2(-22.0, 5.0) * s, 16.0 * s, CLOUD_SHADE)
	draw_circle(pos + Vector2(0.0, 6.0) * s, 21.0 * s, CLOUD_SHADE)
	draw_circle(pos + Vector2(24.0, 5.0) * s, 15.0 * s, CLOUD_SHADE)
	# Warm cream cloud top
	draw_circle(pos + Vector2(-22.0, 0.0) * s, 16.0 * s, CLOUD_MAIN)
	draw_circle(pos + Vector2(-4.0, -7.0) * s, 22.0 * s, CLOUD_MAIN)
	draw_circle(pos + Vector2(20.0, -2.0) * s, 17.0 * s, CLOUD_MAIN)
	draw_rect(Rect2(pos.x - 24.0 * s, pos.y - 2.0 * s, 46.0 * s, 16.0 * s), CLOUD_MAIN)


func _draw_hills(w: float, h: float) -> void:
	_draw_hill_layer(w, h, h * 0.62, 26.0, 0.0042, 0.5, HILL_FAR)
	_draw_hill_layer(w, h, h * 0.70, 22.0, 0.0055, 2.3, HILL_MID)
	_draw_hill_layer(w, h, h * 0.79, 16.0, 0.0068, 4.1, HILL_NEAR)
	_draw_path(w, h)
	_draw_hill_layer(w, h, h * 0.92, 10.0, 0.009, 1.2, HILL_FOREGROUND)


func _draw_hill_layer(
	w: float,
	h: float,
	base_y: float,
	amp: float,
	freq: float,
	phase: float,
	color: Color
) -> void:
	var pts := PackedVector2Array()
	var steps := 36
	pts.append(Vector2(0.0, h))
	for i in range(steps + 1):
		var x := w * (float(i) / float(steps))
		var y := base_y + sin(x * freq + phase) * amp + cos(x * freq * 0.5 - phase) * (amp * 0.35)
		pts.append(Vector2(x, y))
	pts.append(Vector2(w, h))
	draw_colored_polygon(pts, color)


func _draw_path(w: float, h: float) -> void:
	# Winding warm dirt path from bottom-center toward the cozy cottage on the right
	var path_pts := PackedVector2Array([
		Vector2(w * 0.44, h),
		Vector2(w * 0.52, h * 0.89),
		Vector2(w * 0.65, h * 0.83),
		Vector2(w * 0.76, h * 0.81),
		Vector2(w * 0.80, h * 0.84),
		Vector2(w * 0.68, h * 0.88),
		Vector2(w * 0.58, h * 0.94),
		Vector2(w * 0.54, h),
	])
	draw_colored_polygon(path_pts, PATH_COLOR)
	draw_polyline(
		PackedVector2Array([path_pts[0], path_pts[1], path_pts[2], path_pts[3]]),
		PATH_EDGE,
		2.0
	)


func _draw_motes(w: float, h: float) -> void:
	for mote in _motes:
		var base: Vector2 = mote["base"]
		var phase: float = mote["phase"]
		var speed: float = mote["speed"]
		var r: float = mote["radius"]
		var x := base.x * w + sin(_time * speed + phase) * 14.0
		var y := base.y * h + cos(_time * speed * 0.8 + phase) * 9.0
		var alpha := 0.35 + 0.45 * (0.5 + 0.5 * sin(_time * 2.1 + phase))
		draw_circle(Vector2(x, y), r * 2.1, Color(SPARKLE_GOLD, alpha * 0.35))
		draw_circle(Vector2(x, y), r, Color(SPARKLE_LIGHT, alpha))
