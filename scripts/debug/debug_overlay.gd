class_name DebugOverlay
extends Node2D

## Debug-only world overlay drawing interaction reach, placement footprints,
## and rat steering information.
##
## Only instantiated in debug builds (see [PlantingSystem]). Toggle with F3.
## Start enabled with the user command line flag [code]-- --debug-overlay[/code]
## (or the environment variable [code]LGD_DEBUG_OVERLAY=1[/code]).

const TOGGLE_KEY: Key = KEY_F3
const CMDLINE_FLAG: String = "--debug-overlay"
const ENV_FLAG: String = "LGD_DEBUG_OVERLAY"
const REDRAW_INTERVAL: float = 0.05

const COLOR_INTERACT_RANGE: Color = Color(1.0, 0.9, 0.2, 0.9)
const COLOR_INTERACT_READY: Color = Color(0.3, 1.0, 0.45, 0.95)
const COLOR_INTERACT_OUT: Color = Color(1.0, 0.35, 0.3, 0.95)
const COLOR_FACING_CONE: Color = Color(1.0, 1.0, 1.0, 0.2)
const COLOR_OCCUPIED_TILE: Color = Color(0.35, 0.65, 1.0, 0.45)
const COLOR_FOOTPRINT_VALID: Color = Color(0.3, 1.0, 0.45, 0.85)
const COLOR_FOOTPRINT_INVALID: Color = Color(1.0, 0.3, 0.3, 0.85)
const COLOR_RAT_IDLE: Color = Color(0.7, 0.7, 0.7, 0.9)
const COLOR_RAT_MOVE: Color = Color(1.0, 0.85, 0.2, 0.95)
const COLOR_RAT_HARVEST: Color = Color(0.4, 1.0, 0.5, 0.95)
const COLOR_RAT_DEPOSIT: Color = Color(0.4, 0.7, 1.0, 0.95)
const COLOR_RAT_REST: Color = Color(0.4, 0.9, 0.9, 0.95)
const COLOR_RAT_RETURN: Color = Color(0.8, 0.5, 1.0, 0.95)
const COLOR_STEERING_LINE: Color = Color(1.0, 0.85, 0.2, 0.8)
const COLOR_VELOCITY: Color = Color(1.0, 0.5, 0.2, 0.95)
const COLOR_TEXT: Color = Color(1.0, 1.0, 1.0, 0.95)
const COLOR_HUD_BG: Color = Color(0.0, 0.0, 0.0, 0.6)

var planting_system: PlantingSystem
var is_enabled: bool = false

var _redraw_timer: float = 0.0


func _ready() -> void:
	z_index = 1000
	z_as_relative = false
	visible = is_enabled


func setup(system: PlantingSystem) -> void:
	planting_system = system
	is_enabled = _is_overlay_allowed() and _should_start_enabled()
	visible = is_enabled
	queue_redraw()


func _is_overlay_allowed() -> bool:
	return OS.is_debug_build() or (DevModeManager != null and DevModeManager.is_dev_mode_enabled())


func _should_start_enabled() -> bool:
	if OS.get_cmdline_user_args().has(CMDLINE_FLAG):
		return true
	return OS.get_environment(ENV_FLAG) == "1"


func set_enabled(value: bool) -> void:
	is_enabled = value and _is_overlay_allowed()
	visible = is_enabled
	queue_redraw()


func toggle() -> void:
	set_enabled(not is_enabled)


func _unhandled_input(event: InputEvent) -> void:
	if not _is_overlay_allowed():
		return
	if DevModeManager != null and DevModeManager.is_console_open:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == TOGGLE_KEY:
			toggle()
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not is_enabled:
		return
	_redraw_timer -= delta
	if _redraw_timer <= 0.0:
		_redraw_timer = REDRAW_INTERVAL
		queue_redraw()


func _draw() -> void:
	if not is_enabled or not is_instance_valid(planting_system):
		return
	_draw_interaction_debug()
	_draw_footprint_debug()
	_draw_rat_debug()
	_draw_hud()


# ------------------------------------------------------------------------------
# Interaction debug
# ------------------------------------------------------------------------------

func _draw_interaction_debug() -> void:
	var manager: InteractionManager = planting_system.interaction_manager
	if manager == null:
		return
	var interact_area: Area2D = manager.interact_area
	if interact_area == null or manager.player == null:
		return

	var area_pos := to_local(interact_area.global_position)
	var hovered := manager.hovered_object
	var hovered_valid := hovered != null and is_instance_valid(hovered)
	var in_range := hovered_valid and manager.is_in_range(hovered)

	var ring_color := COLOR_INTERACT_RANGE
	if hovered_valid:
		ring_color = COLOR_INTERACT_READY if in_range else COLOR_INTERACT_OUT

	# Reach used by InteractionManager._is_in_range().
	draw_arc(area_pos, InteractionManager.INTERACT_RANGE, 0.0, TAU, 64, ring_color, 1.5, true)

	# Physical Area2D shape radius.
	var shape_node := interact_area.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node != null and shape_node.shape is CircleShape2D:
		var circle := shape_node.shape as CircleShape2D
		draw_arc(area_pos, circle.radius, 0.0, TAU, 48, Color(0.3, 0.85, 1.0, 0.6), 1.0, true)

	# Facing wedge (visual hint only; interaction reach is radial).
	_draw_facing_cone(manager.player)

	if hovered_valid:
		var target_pos := to_local(hovered.global_position)
		draw_line(area_pos, target_pos, ring_color, 1.5, true)
		_draw_target_outline(manager, hovered, ring_color)
		var status := "IN RANGE" if in_range else "OUT OF RANGE"
		var label_pos := target_pos + Vector2(-28.0, -22.0)
		_draw_text(label_pos, "%s (%s)" % [_node_label(hovered), status], ring_color)
	elif manager.tile_map != null:
		var hovered_tile: Vector2i = manager.hovered_tile
		if hovered_tile.x > -900 and hovered_tile.y > -900:
			_draw_tile_outline(_tile_center_world(manager.tile_map, hovered_tile), Color(1.0, 1.0, 1.0, 0.5), false)


func _draw_facing_cone(player: CharacterBody2D) -> void:
	var facing_dir := _get_facing_direction(player)
	var origin := to_local(player.global_position)
	var cone_length: float = InteractionManager.INTERACT_RANGE * 0.9
	var half_angle: float = deg_to_rad(35.0)
	var base_angle := facing_dir.angle()
	draw_arc(origin, cone_length, base_angle - half_angle, base_angle + half_angle, 12, COLOR_FACING_CONE, 1.0, true)
	draw_line(origin, origin + Vector2.from_angle(base_angle - half_angle) * cone_length, COLOR_FACING_CONE, 1.0, true)
	draw_line(origin, origin + Vector2.from_angle(base_angle + half_angle) * cone_length, COLOR_FACING_CONE, 1.0, true)


func _get_facing_direction(player: CharacterBody2D) -> Vector2:
	var facing: String = str(player.get("facing"))
	match facing:
		"up":
			return Vector2.UP
		"left":
			return Vector2.LEFT
		"right":
			return Vector2.RIGHT
		"side":
			var sprite := player.get("sprite") as AnimatedSprite2D
			if sprite != null and sprite.flip_h:
				return Vector2.LEFT
			return Vector2.RIGHT
		_:
			return Vector2.DOWN


func _draw_target_outline(manager: InteractionManager, target: Node2D, color: Color) -> void:
	if manager.tile_map == null:
		return
	if target.has_method("get_occupied_tiles"):
		var tiles: Array = target.get_occupied_tiles()
		for tile in tiles:
			if tile is Vector2i:
				_draw_tile_outline(_tile_center_world(manager.tile_map, tile), color, false)
	else:
		_draw_tile_outline(_tile_center_world(manager.tile_map, manager.hovered_tile), color, false)


# ------------------------------------------------------------------------------
# Footprint debug
# ------------------------------------------------------------------------------

func _draw_footprint_debug() -> void:
	var tile_map: TileMapLayer = planting_system.tile_map
	if tile_map == null:
		return

	# Occupied tiles registered in the planting system.
	for tile in planting_system.occupied_tiles:
		var obj: Node = planting_system.occupied_tiles[tile]
		if is_instance_valid(obj) and tile is Vector2i:
			_draw_tile_outline(_tile_center_world(tile_map, tile), COLOR_OCCUPIED_TILE, false)

	# Active placement footprint at the mouse tile.
	var placement: PlacementManager = planting_system.placement_manager
	if placement == null:
		return
	var item: BuildableItem = Registries.active_buildable
	if item == null:
		return
	var mouse_world := get_global_mouse_position()
	var tile_coords: Vector2i = tile_map.local_to_map(tile_map.to_local(mouse_world))
	var color := COLOR_FOOTPRINT_VALID if placement.can_place else COLOR_FOOTPRINT_INVALID
	for offset in placement.get_footprint_offsets(item):
		var center: Vector2 = _tile_center_world(tile_map, tile_coords + offset)
		_draw_tile_outline(center, color, true)


func _tile_center_world(tile_map: TileMapLayer, tile: Vector2i) -> Vector2:
	return tile_map.to_global(tile_map.map_to_local(tile))


func _draw_tile_outline(center: Vector2, color: Color, filled: bool) -> void:
	var tile_size: Vector2 = planting_system.tile_size
	var local_center := to_local(center)
	var rect := Rect2(local_center - tile_size * 0.5, tile_size)
	if filled:
		draw_rect(rect, Color(color.r, color.g, color.b, color.a * 0.22), true)
	draw_rect(rect, color, false, 1.0)


# ------------------------------------------------------------------------------
# Rat steering debug
# ------------------------------------------------------------------------------

func _draw_rat_debug() -> void:
	var ysort_root: Node2D = planting_system.ysort_root
	if ysort_root == null:
		return
	for child in ysort_root.get_children():
		if child is RatAssistant:
			_draw_rat(child as RatAssistant)


func _draw_rat(rat: RatAssistant) -> void:
	var rat_pos := to_local(rat.global_position)
	var state_name := "none"
	if rat.state_machine != null and rat.state_machine.current_state != null:
		state_name = rat.state_machine.current_state.name
	var state_color := _rat_state_color(state_name.to_lower())

	draw_circle(rat_pos, 7.0, Color(state_color.r, state_color.g, state_color.b, 0.35))
	draw_arc(rat_pos, 7.0, 0.0, TAU, 16, state_color, 1.5, true)

	if rat.current_task != RatAssistant.TaskType.NONE:
		var target_pos := to_local(rat.target_position)
		_draw_arrow(rat_pos, target_pos, COLOR_STEERING_LINE, 1.2)
		draw_line(target_pos - Vector2(4.0, 0.0), target_pos + Vector2(4.0, 0.0), COLOR_STEERING_LINE, 1.2, true)
		draw_line(target_pos - Vector2(0.0, 4.0), target_pos + Vector2(0.0, 4.0), COLOR_STEERING_LINE, 1.2, true)

	if rat.home_building != null and is_instance_valid(rat.home_building):
		var home_pos := rat.home_building.global_position
		if rat.home_building.has_method("get_rest_position"):
			home_pos = rat.home_building.get_rest_position()
		_draw_arrow(rat_pos, to_local(home_pos), Color(COLOR_RAT_RETURN, 0.45), 1.0)

	var speed := rat.velocity.length()
	if speed > 0.01:
		var vel_dir := rat.velocity / speed
		var vel_end := rat_pos + vel_dir * minf(speed * 0.25, 24.0)
		_draw_arrow(rat_pos, vel_end, COLOR_VELOCITY, 1.5)

	_draw_text(rat_pos + Vector2(-14.0, -14.0), "rat: %s" % state_name, state_color)


func _rat_state_color(state_name: String) -> Color:
	match state_name:
		"move":
			return COLOR_RAT_MOVE
		"harvest":
			return COLOR_RAT_HARVEST
		"deposit":
			return COLOR_RAT_DEPOSIT
		"rest":
			return COLOR_RAT_REST
		"returnhome":
			return COLOR_RAT_RETURN
		"idle":
			return COLOR_RAT_IDLE
		_:
			return COLOR_TEXT


# ------------------------------------------------------------------------------
# HUD / drawing helpers
# ------------------------------------------------------------------------------

func _draw_hud() -> void:
	var camera := get_viewport().get_camera_2d()
	var top_left := Vector2(0.0, 0.0)
	if camera != null:
		var view_size := get_viewport_rect().size / camera.zoom
		top_left = camera.get_screen_center_position() - view_size * 0.5
	var origin := to_local(top_left) + Vector2(8.0, 8.0)

	var mode_name := _mode_name(planting_system.current_mode)
	var hovered: Node2D = null
	if planting_system.interaction_manager != null:
		hovered = planting_system.interaction_manager.hovered_object
	var hover_text := "none"
	if hovered != null and is_instance_valid(hovered):
		var in_range := planting_system.interaction_manager.is_in_range(hovered)
		hover_text = "%s (%s)" % [_node_label(hovered), "in range" if in_range else "out of range"]
	var rat_count := _count_rats()

	var lines: Array[String] = [
		"DEBUG OVERLAY [F3]",
		"mode: %s | hover: %s | rats: %d" % [mode_name, hover_text, rat_count],
		"yellow=interact reach  blue=occupied  green/red=placement footprint",
	]
	var bg := Rect2(origin - Vector2(4.0, 2.0), Vector2(430.0, 46.0))
	draw_rect(bg, COLOR_HUD_BG, true)
	var font := ThemeDB.fallback_font
	for i in range(lines.size()):
		draw_string(
			font,
			origin + Vector2(0.0, 10.0 + i * 13.0),
			lines[i],
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			10,
			COLOR_TEXT
		)


func _mode_name(mode: PlantingSystem.Mode) -> String:
	match mode:
		PlantingSystem.Mode.PLACE:
			return "PLACE"
		PlantingSystem.Mode.DELETE:
			return "DELETE"
		_:
			return "INTERACT"


func _count_rats() -> int:
	var ysort_root: Node2D = planting_system.ysort_root
	if ysort_root == null:
		return 0
	var count := 0
	for child in ysort_root.get_children():
		if child is RatAssistant:
			count += 1
	return count


func _node_label(node: Node) -> String:
	if node == null:
		return "none"
	if node.name != "":
		return String(node.name)
	return node.get_class()


func _draw_arrow(from: Vector2, to: Vector2, color: Color, width: float = 1.5) -> void:
	draw_line(from, to, color, width, true)
	var delta := to - from
	if delta.length_squared() <= 0.001:
		return
	var angle := delta.angle()
	var head_len := 6.0
	draw_line(to, to - Vector2.from_angle(angle - 0.5) * head_len, color, width, true)
	draw_line(to, to - Vector2.from_angle(angle + 0.5) * head_len, color, width, true)


func _draw_text(pos: Vector2, text: String, color: Color) -> void:
	draw_string(ThemeDB.fallback_font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, color)
