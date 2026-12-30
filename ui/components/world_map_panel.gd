class_name WorldMapPanel
extends Control

## Live custom 2D island map with Fog of War persistence, landmark/NPC markers,
## right-click custom Waymarks, and Hot Air Balloon fast-travel buttons.

signal panel_opened
signal panel_closed
signal fast_travel_requested(world_pos: Vector2)
signal waymark_changed(active: bool, world_pos: Vector2, label: String)

const FOG_CHUNK_TILES: int = 16
const REVEAL_RADIUS_TILES: int = 36
const WAYMARK_CLEAR_RADIUS_PX: float = 14.0

const COLOR_OCEAN: Color = Color(0.32, 0.56, 0.65, 1.0)
const COLOR_OCEAN_WAVE: Color = Color(0.45, 0.70, 0.78, 0.35)
const COLOR_OUTER: Color = Color(0.38, 0.55, 0.34, 1.0)
const COLOR_MID: Color = Color(0.48, 0.66, 0.39, 1.0)
const COLOR_SANCTUARY: Color = Color(0.60, 0.76, 0.45, 1.0)
const COLOR_WATER: Color = Color(0.36, 0.67, 0.78, 1.0)
const COLOR_BRIDGE: Color = Color(0.70, 0.52, 0.34, 1.0)
const COLOR_PLAYGROUND: Color = Color(0.67, 0.80, 0.49, 1.0)
const COLOR_FOG: Color = Color(0.84, 0.79, 0.68, 0.72)
const COLOR_INK: Color = Color(0.29, 0.215, 0.18, 1.0)
const COLOR_WAYMARK: Color = Color(0.95, 0.76, 0.22, 1.0)

const FAST_TRAVEL_DESTS: Array[Dictionary] = [
	{"id": "sanctuary", "label": "Sanctuary", "tile": Vector2i(8, 6), "requires_elias": false},
	{"id": "west_stream", "label": "West Stream", "tile": Vector2i(-10, 4), "requires_elias": false},
	{"id": "mid_quarry", "label": "Mid Ring Quarry", "tile": Vector2i(-120, 20), "requires_elias": false},
	{"id": "outer_shore", "label": "Outer Shore", "tile": Vector2i(226, -12), "requires_elias": false},
	{
		"id": "elias_playground",
		"label": "Elias's Playground",
		"tile": WorldBounds.PLAYGROUND_CENTER_TILE,
		"requires_elias": true,
	},
]

@onready var map_frame: PanelContainer = %MapFrame
@onready var map_canvas: Control = %MapCanvas
@onready var close_button: Button = %CloseButton
@onready var clear_waymark_button: Button = %ClearWaymarkButton
@onready var status_label: Label = %StatusLabel
@onready var travel_box: HBoxContainer = %TravelBox
@onready var balloon_hint_label: Label = %BalloonHintLabel

var is_open: bool = false
var custom_waymark_active: bool = false
var custom_waymark_world_pos: Vector2 = Vector2.ZERO
var custom_waymark_label: String = "Waymark"

var _stream_tiles: Array[Vector2i] = []
var _ponds: Array[Rect2i] = []
var _travel_buttons: Dictionary = {}
var _view_world_rect: Rect2 = Rect2()
var _game_ui: GameUI = null
var _last_reveal_chunk: Vector2i = Vector2i(99999, 99999)


func _ready() -> void:
	add_to_group("world_map_panel")
	map_frame.visible = false
	_stream_tiles = ResourceRingGenerator.generate_west_stream()
	_ponds = [ResourceRingGenerator.STARTER_POND_RECT]

	close_button.pressed.connect(close)
	clear_waymark_button.pressed.connect(clear_waymark)
	map_canvas.draw.connect(_on_canvas_draw)
	map_canvas.gui_input.connect(_on_canvas_gui_input)

	_build_fast_travel_buttons()
	_update_clear_waymark_button()
	_update_fast_travel_state()

	if ProgressionManager:
		ProgressionManager.progression_changed.connect(_on_progression_changed)
	if GameState:
		GameState.flag_changed.connect(_on_flag_changed)


func _exit_tree() -> void:
	if is_open:
		is_open = false
		if _game_ui:
			_game_ui.set_modal_presentation(false)


func _process(_delta: float) -> void:
	var player: Node2D = _get_player()
	if player != null:
		var tile: Vector2i = _world_to_tile(player.global_position)
		var chunk := Vector2i(
			int(floor(float(tile.x) / float(FOG_CHUNK_TILES))),
			int(floor(float(tile.y) / float(FOG_CHUNK_TILES)))
		)
		if chunk != _last_reveal_chunk:
			_last_reveal_chunk = chunk
			reveal_around(player.global_position)
	if is_open:
		map_canvas.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("toggle_map"):
		if DialogueManager and DialogueManager.is_active():
			return
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	if is_open:
		close()
	else:
		open()


func open() -> void:
	if is_open:
		return
	is_open = true
	map_frame.visible = true
	_resolve_game_ui()
	if _game_ui:
		_game_ui.set_modal_presentation(true)
	var player: Node2D = _get_player()
	if player != null:
		reveal_around(player.global_position)
	_update_fast_travel_state()
	_update_clear_waymark_button()
	map_canvas.queue_redraw()
	panel_opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	map_frame.visible = false
	if _game_ui:
		_game_ui.set_modal_presentation(false)
	panel_closed.emit()


func reveal_around(world_pos: Vector2, radius_tiles: int = REVEAL_RADIUS_TILES) -> void:
	if not ProgressionManager:
		return
	var center_tile: Vector2i = _world_to_tile(world_pos)
	var min_cx: int = int(floor(float(center_tile.x - radius_tiles) / float(FOG_CHUNK_TILES)))
	var max_cx: int = int(floor(float(center_tile.x + radius_tiles) / float(FOG_CHUNK_TILES)))
	var min_cy: int = int(floor(float(center_tile.y - radius_tiles) / float(FOG_CHUNK_TILES)))
	var max_cy: int = int(floor(float(center_tile.y + radius_tiles) / float(FOG_CHUNK_TILES)))
	var radius_sq: float = float(radius_tiles * radius_tiles)
	var center_f := Vector2(center_tile)

	for cy in range(min_cy, max_cy + 1):
		for cx in range(min_cx, max_cx + 1):
			var chunk_center := Vector2(
				(float(cx) + 0.5) * float(FOG_CHUNK_TILES),
				(float(cy) + 0.5) * float(FOG_CHUNK_TILES)
			)
			if chunk_center.distance_squared_to(center_f) <= radius_sq:
				var key: String = "%d,%d" % [cx, cy]
				ProgressionManager.fog_revealed_chunks[key] = true

	var zone: String = WorldBounds.get_zone_for_tile(center_tile)
	if zone != "ocean":
		ProgressionManager.discovered_zones[zone] = true


func set_waymark(world_pos: Vector2, label: String = "Waymark") -> void:
	custom_waymark_active = true
	custom_waymark_world_pos = world_pos
	custom_waymark_label = label if not label.is_empty() else "Waymark"
	_update_clear_waymark_button()
	_sync_waymark_hud()
	waymark_changed.emit(true, custom_waymark_world_pos, custom_waymark_label)
	if is_open:
		map_canvas.queue_redraw()


func clear_waymark() -> void:
	if not custom_waymark_active:
		return
	custom_waymark_active = false
	custom_waymark_world_pos = Vector2.ZERO
	_update_clear_waymark_button()
	_sync_waymark_hud()
	waymark_changed.emit(false, Vector2.ZERO, "")
	if is_open:
		map_canvas.queue_redraw()


func set_ponds(pond_rects: Array[Rect2i]) -> void:
	_ponds = pond_rects.duplicate()
	if is_open:
		map_canvas.queue_redraw()


func _is_elias_unlocked() -> bool:
	if WorldBounds.is_playground_unlocked():
		return true
	return GameState != null and GameState.get_flag("elias_arrived")


func _build_fast_travel_buttons() -> void:
	for child in travel_box.get_children():
		child.queue_free()
	_travel_buttons.clear()

	for dest in FAST_TRAVEL_DESTS:
		var dest_id: String = String(dest["id"])
		var btn := Button.new()
		btn.text = String(dest["label"])
		btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var target_pos: Vector2 = Vector2(dest["tile"] as Vector2i) * float(WorldBounds.TILE_SIZE)
		btn.pressed.connect(func() -> void: _on_fast_travel_pressed(target_pos))
		travel_box.add_child(btn)
		_travel_buttons[dest_id] = btn


func _update_fast_travel_state() -> void:
	var unlocked: bool = ProgressionManager != null and ProgressionManager.hot_air_balloon_unlocked
	var elias_open: bool = _is_elias_unlocked()
	if balloon_hint_label:
		balloon_hint_label.visible = not unlocked
	for dest in FAST_TRAVEL_DESTS:
		var dest_id: String = String(dest["id"])
		var btn: Button = _travel_buttons.get(dest_id) as Button
		if btn == null:
			continue
		var req_elias: bool = bool(dest.get("requires_elias", false))
		btn.visible = unlocked
		btn.disabled = not unlocked or (req_elias and not elias_open)


func _update_clear_waymark_button() -> void:
	if clear_waymark_button:
		clear_waymark_button.disabled = not custom_waymark_active


func _on_fast_travel_pressed(world_pos: Vector2) -> void:
	if not ProgressionManager or not ProgressionManager.hot_air_balloon_unlocked:
		return
	fast_travel_requested.emit(world_pos)
	close()


func _on_canvas_gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb: InputEventMouseButton = event
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_RIGHT:
		return

	if custom_waymark_active:
		var wm_canvas: Vector2 = _world_to_canvas(custom_waymark_world_pos)
		if mb.position.distance_to(wm_canvas) <= WAYMARK_CLEAR_RADIUS_PX:
			clear_waymark()
			map_canvas.accept_event()
			return

	var target_world: Vector2 = _canvas_to_world(mb.position)
	set_waymark(target_world, "Waymark")
	map_canvas.accept_event()


func _on_canvas_draw() -> void:
	var sz: Vector2 = map_canvas.size
	if sz.x <= 4.0 or sz.y <= 4.0:
		return

	_compute_view_rect()
	map_canvas.draw_rect(Rect2(Vector2.ZERO, sz), COLOR_OCEAN)
	_draw_ocean_waves(sz)

	var scale_px: float = _get_map_scale(sz)
	var main_center: Vector2 = _world_to_canvas(Vector2.ZERO)

	# Main circular island & concentric exploration rings
	map_canvas.draw_circle(main_center, float(WorldBounds.LAND_RADIUS_TILES * WorldBounds.TILE_SIZE) * scale_px, COLOR_OUTER)
	map_canvas.draw_circle(
		main_center,
		float(WorldBounds.MID_RING_OUTER_RADIUS_TILES * WorldBounds.TILE_SIZE) * scale_px,
		COLOR_MID
	)
	map_canvas.draw_circle(
		main_center,
		float(WorldBounds.INNER_SANCTUARY_RADIUS_TILES * WorldBounds.TILE_SIZE) * scale_px,
		COLOR_SANCTUARY
	)
	map_canvas.draw_arc(
		main_center,
		float(WorldBounds.LAND_RADIUS_TILES * WorldBounds.TILE_SIZE) * scale_px,
		0.0,
		TAU,
		64,
		COLOR_INK,
		2.0
	)

	# Elias's Playground (locked fog silhouette until elias_arrived)
	_draw_elias_playground(scale_px)

	# West Stream & Ponds
	_draw_water_features(scale_px)

	# Fog of War grid
	_draw_fog_of_war(scale_px)

	# Zone labels
	_draw_zone_labels(main_center, scale_px)

	# Landmarks, Water Pumps, NPCs, Vera, and custom Waymark
	_draw_markers()


func _compute_view_rect() -> void:
	var min_x: float = -260.0 * float(WorldBounds.TILE_SIZE)
	var max_x: float = 400.0 * float(WorldBounds.TILE_SIZE)
	var half_y: float = 260.0 * float(WorldBounds.TILE_SIZE)
	_view_world_rect = Rect2(min_x, -half_y, max_x - min_x, half_y * 2.0)


func _get_map_scale(canvas_size: Vector2) -> float:
	if _view_world_rect.size.x <= 0.0 or _view_world_rect.size.y <= 0.0:
		return 0.02
	return minf(canvas_size.x / _view_world_rect.size.x, canvas_size.y / _view_world_rect.size.y) * 0.96


func _world_to_canvas(world_pos: Vector2) -> Vector2:
	var sz: Vector2 = map_canvas.size
	var s: float = _get_map_scale(sz)
	var world_center: Vector2 = _view_world_rect.position + _view_world_rect.size * 0.5
	return sz * 0.5 + (world_pos - world_center) * s


func _canvas_to_world(canvas_pos: Vector2) -> Vector2:
	var sz: Vector2 = map_canvas.size
	var s: float = _get_map_scale(sz)
	if s <= 0.0:
		return Vector2.ZERO
	var world_center: Vector2 = _view_world_rect.position + _view_world_rect.size * 0.5
	return world_center + (canvas_pos - sz * 0.5) / s


func _draw_ocean_waves(sz: Vector2) -> void:
	var step_x: float = 64.0
	var step_y: float = 40.0
	var row: int = 0
	var y: float = 20.0
	while y < sz.y:
		var x_off: float = 32.0 if row % 2 == 1 else 0.0
		var x: float = 12.0 + x_off
		while x < sz.x - 16.0:
			map_canvas.draw_line(Vector2(x, y), Vector2(x + 14.0, y), COLOR_OCEAN_WAVE, 1.5)
			x += step_x
		y += step_y
		row += 1


func _draw_elias_playground(scale_px: float) -> void:
	var pg_center: Vector2 = _world_to_canvas(Vector2(WorldBounds.PLAYGROUND_CENTER_TILE) * float(WorldBounds.TILE_SIZE))
	var pg_r: float = float(WorldBounds.PLAYGROUND_RADIUS_TILES * WorldBounds.TILE_SIZE) * scale_px
	var unlocked: bool = _is_elias_unlocked()

	if unlocked:
		var br: Rect2i = WorldBounds.BRIDGE_RECT_TILES
		var br_tl: Vector2 = _world_to_canvas(Vector2(br.position) * float(WorldBounds.TILE_SIZE))
		var br_sz: Vector2 = Vector2(br.size) * float(WorldBounds.TILE_SIZE) * scale_px
		map_canvas.draw_rect(Rect2(br_tl, Vector2(maxf(br_sz.x, 4.0), maxf(br_sz.y, 6.0))), COLOR_BRIDGE)
		map_canvas.draw_rect(
			Rect2(br_tl, Vector2(maxf(br_sz.x, 4.0), maxf(br_sz.y, 6.0))),
			Color(1.0, 0.92, 0.55, 0.9),
			false,
			1.5
		)
		map_canvas.draw_circle(pg_center, pg_r, COLOR_PLAYGROUND)
		map_canvas.draw_arc(pg_center, pg_r, 0.0, TAU, 48, Color(0.95, 0.84, 0.42, 1.0), 2.0)
	else:
		map_canvas.draw_circle(pg_center, pg_r, Color(0.75, 0.72, 0.66, 0.45))
		map_canvas.draw_arc(pg_center, pg_r, 0.0, TAU, 36, Color(0.50, 0.46, 0.40, 0.75), 1.5)


func _draw_water_features(scale_px: float) -> void:
	var tile_px: float = maxf(2.0, float(WorldBounds.TILE_SIZE) * scale_px)
	for tile in _stream_tiles:
		var p: Vector2 = _world_to_canvas(Vector2(tile) * float(WorldBounds.TILE_SIZE))
		map_canvas.draw_rect(Rect2(p, Vector2(tile_px, tile_px)), COLOR_WATER)

	for rect in _ponds:
		var tl: Vector2 = _world_to_canvas(Vector2(rect.position) * float(WorldBounds.TILE_SIZE))
		var sz := Vector2(maxf(3.0, float(rect.size.x) * tile_px), maxf(3.0, float(rect.size.y) * tile_px))
		map_canvas.draw_rect(Rect2(tl, sz), COLOR_WATER)


func _draw_fog_of_war(scale_px: float) -> void:
	if not ProgressionManager:
		return
	var chunk_world_px: float = float(FOG_CHUNK_TILES * WorldBounds.TILE_SIZE)
	var chunk_draw_px: float = chunk_world_px * scale_px
	var min_c: int = -int(ceili(float(WorldBounds.LAND_RADIUS_TILES) / float(FOG_CHUNK_TILES)))
	var max_c: int = int(ceili(float(WorldBounds.LAND_RADIUS_TILES) / float(FOG_CHUNK_TILES)))
	var land_r_sq: int = WorldBounds.LAND_RADIUS_TILES * WorldBounds.LAND_RADIUS_TILES
	var revealed: Dictionary = ProgressionManager.fog_revealed_chunks

	for cy in range(min_c, max_c + 1):
		for cx in range(min_c, max_c + 1):
			var center_tile := Vector2i(cx * FOG_CHUNK_TILES + FOG_CHUNK_TILES / 2, cy * FOG_CHUNK_TILES + FOG_CHUNK_TILES / 2)
			if center_tile.x * center_tile.x + center_tile.y * center_tile.y > land_r_sq:
				continue
			var key: String = "%d,%d" % [cx, cy]
			if revealed.has(key):
				continue
			var tl: Vector2 = _world_to_canvas(Vector2(float(cx) * chunk_world_px, float(cy) * chunk_world_px))
			map_canvas.draw_rect(Rect2(tl, Vector2(chunk_draw_px + 0.5, chunk_draw_px + 0.5)), COLOR_FOG)


func _draw_zone_labels(main_center: Vector2, scale_px: float) -> void:
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return
	map_canvas.draw_string(
		font,
		main_center + Vector2(-46.0, float(WorldBounds.INNER_SANCTUARY_RADIUS_TILES * WorldBounds.TILE_SIZE) * scale_px + 12.0),
		"Sanctuary",
		HORIZONTAL_ALIGNMENT_CENTER,
		92.0,
		10,
		COLOR_INK
	)
	var pg_center: Vector2 = _world_to_canvas(Vector2(WorldBounds.PLAYGROUND_CENTER_TILE) * float(WorldBounds.TILE_SIZE))
	var pg_text: String = "Elias's Playground" if _is_elias_unlocked() else "???"
	map_canvas.draw_string(font, pg_center + Vector2(-56.0, 4.0), pg_text, HORIZONTAL_ALIGNMENT_CENTER, 112.0, 10, COLOR_INK)


func _draw_markers() -> void:
	# Water Pumps
	if ProgressionManager:
		for pump_tile in ProgressionManager.get_water_pumps():
			_draw_dot(_world_to_canvas(Vector2(pump_tile) * float(WorldBounds.TILE_SIZE)), 4.0, Color(0.24, 0.72, 0.96, 1.0), "Pump")

	# Landmarks
	var cottage: Node2D = get_tree().get_first_node_in_group("cozy_cottage") as Node2D
	var cottage_pos: Vector2 = cottage.global_position if cottage != null else Vector2(10.0, 5.0) * float(WorldBounds.TILE_SIZE)
	_draw_dot(_world_to_canvas(cottage_pos), 5.0, Color(0.86, 0.42, 0.34, 1.0), "Cottage")

	var store: Node2D = get_tree().get_first_node_in_group("bucees_store") as Node2D
	if store != null:
		_draw_dot(_world_to_canvas(store.global_position), 4.5, Color(0.85, 0.65, 0.25, 1.0), "Store")

	# NPCs
	var npc_specs: Array[Dictionary] = [
		{"group": "glider", "color": Color(0.95, 0.90, 0.72, 1.0), "label": "Glider"},
		{"group": "bucee", "color": Color(0.62, 0.40, 0.22, 1.0), "label": "Bucee"},
		{"group": "elias", "color": Color(0.98, 0.72, 0.42, 1.0), "label": "Elias"},
		{"group": "barnaby", "color": Color(0.76, 0.68, 0.58, 1.0), "label": "Barnaby"},
	]
	for spec in npc_specs:
		var npc: Node2D = get_tree().get_first_node_in_group(String(spec["group"])) as Node2D
		if npc != null:
			_draw_dot(_world_to_canvas(npc.global_position), 4.0, spec["color"] as Color, String(spec["label"]))

	# Custom Waymark
	if custom_waymark_active:
		var wm: Vector2 = _world_to_canvas(custom_waymark_world_pos)
		var diamond: PackedVector2Array = PackedVector2Array([
			wm + Vector2(0.0, -7.0),
			wm + Vector2(6.0, 0.0),
			wm + Vector2(0.0, 7.0),
			wm + Vector2(-6.0, 0.0),
		])
		map_canvas.draw_colored_polygon(diamond, COLOR_WAYMARK)
		map_canvas.draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), COLOR_INK, 1.5)
		var font: Font = ThemeDB.fallback_font
		if font:
			map_canvas.draw_string(font, wm + Vector2(8.0, 4.0), custom_waymark_label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, COLOR_INK)

	# Vera (player)
	var player: Node2D = _get_player()
	var player_pos: Vector2 = player.global_position if player != null else Vector2(8.0, 6.0) * float(WorldBounds.TILE_SIZE)
	var p_canvas: Vector2 = _world_to_canvas(player_pos)
	map_canvas.draw_circle(p_canvas, 6.0, Color(1.0, 0.98, 0.88, 1.0))
	map_canvas.draw_arc(p_canvas, 6.0, 0.0, TAU, 16, COLOR_INK, 2.0)
	map_canvas.draw_circle(p_canvas, 2.5, Color(0.88, 0.36, 0.28, 1.0))


func _draw_dot(pos: Vector2, radius: float, color: Color, label: String) -> void:
	map_canvas.draw_circle(pos, radius, color)
	map_canvas.draw_arc(pos, radius, 0.0, TAU, 14, COLOR_INK, 1.2)
	var font: Font = ThemeDB.fallback_font
	if font and not label.is_empty():
		map_canvas.draw_string(font, pos + Vector2(radius + 3.0, 3.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, COLOR_INK)


func _world_to_tile(world_pos: Vector2) -> Vector2i:
	return Vector2i(
		int(floor(world_pos.x / float(WorldBounds.TILE_SIZE))),
		int(floor(world_pos.y / float(WorldBounds.TILE_SIZE)))
	)


func _get_player() -> Node2D:
	return get_tree().get_first_node_in_group("player") as Node2D if is_inside_tree() else null


func _sync_waymark_hud() -> void:
	if not is_inside_tree():
		return
	var hud: Node = get_tree().get_first_node_in_group("waymark_hud")
	if hud == null:
		return
	if custom_waymark_active and hud.has_method("set_waymark"):
		hud.call("set_waymark", custom_waymark_world_pos, custom_waymark_label)
	elif not custom_waymark_active and hud.has_method("clear_waymark"):
		hud.call("clear_waymark")


func _on_progression_changed() -> void:
	if is_open:
		_update_fast_travel_state()
		map_canvas.queue_redraw()


func _on_flag_changed(flag_name: String, _value: bool) -> void:
	if flag_name == "elias_arrived":
		if is_open:
			_update_fast_travel_state()
			map_canvas.queue_redraw()


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI
