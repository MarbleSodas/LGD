class_name PlacementManager
extends Node2D

## Manages the placement of new buildings and plants.
##
## Handles grid snapping, previews, cost calculation, and spawning.
## Validates placement rules (cost, overlap, terrain).

# --- Configuration ---
@export var tile_size: Vector2 = Vector2(32, 32)
@export var plant_offset: Vector2 = Vector2(0, 0)
@export var preview_visual_offset: Vector2 = Vector2(0, 0)

# UI Resources
const UI_THEME: Theme = preload("res://themes/sproutlands_ui_theme.tres")
const PANEL_CARD_TEX: Texture2D = preload("res://assets/ui/panel_card.png")
const COLOR_MISSING_HEADER: Color = Color(0.521569, 0.286275, 0.356863, 1.0) # Palette berry[4] #85495B
const COLOR_MISSING_TEXT: Color = Color(0.290196, 0.215686, 0.180392, 1.0) # Palette ink[3] #4A372E

# Colors
@export var preview_color_valid: Color = Color(0.5, 0.7, 1.0, 0.7)
@export var preview_color_invalid: Color = Color(1.0, 0.3, 0.3, 0.7)
@export var grid_outline_color: Color = Color(1.0, 1.0, 1.0, 0.5)
@export var bulk_start_marker_color: Color = Color(0.2, 1.0, 0.2, 0.9)

# Grid Settings
@export var grid_radius: int = 2
@export var grid_outline_width: float = 1.0

# --- Dependencies ---
var planting_system: PlantingSystem
var tile_map: TileMapLayer
var ysort_root: Node2D
var player: CharacterBody2D
var bulk_cost_panel: Control

# --- State ---
var preview_sprite: Sprite2D
var missing_resources_ui: PanelContainer
var last_missing_key: String = ""
var show_grid: bool = false
var can_place: bool = false
var current_tile_center: Vector2 = Vector2.ZERO
var current_flip_state: bool = false
var last_buildable_id: String = ""

# Bulk Placement State
var bulk_start_tile: Vector2i = Vector2i.ZERO
var bulk_start_set: bool = false

func _ready() -> void:
	name = "PlacementManager"
	_setup_preview_sprite()
	_setup_missing_resources_ui()

func setup(system: PlantingSystem, _tile_map: TileMapLayer, _ysort_root: Node2D, _player: CharacterBody2D, _bulk_panel: Control) -> void:
	planting_system = system
	tile_map = _tile_map
	ysort_root = _ysort_root
	player = _player
	bulk_cost_panel = _bulk_panel

func _setup_preview_sprite() -> void:
	preview_sprite = Sprite2D.new()
	preview_sprite.name = "PreviewSprite"
	preview_sprite.visible = false
	preview_sprite.z_index = 100
	preview_sprite.offset = preview_visual_offset
	add_child(preview_sprite)

func _setup_missing_resources_ui() -> void:
	missing_resources_ui = PanelContainer.new()
	missing_resources_ui.name = "MissingResourcesUI"
	missing_resources_ui.visible = false
	missing_resources_ui.z_index = 101
	missing_resources_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	missing_resources_ui.theme = UI_THEME
	missing_resources_ui.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var style := StyleBoxTexture.new()
	style.texture = PANEL_CARD_TEX
	style.texture_margin_left = 8.0
	style.texture_margin_top = 8.0
	style.texture_margin_right = 8.0
	style.texture_margin_bottom = 8.0
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 5.0
	style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	missing_resources_ui.add_theme_stylebox_override("panel", style)

	add_child(missing_resources_ui)

# ------------------------------------------------------------------------------
# Public API
# ------------------------------------------------------------------------------

func activate() -> void:
	show_grid = true
	refresh_preview()

func deactivate() -> void:
	show_grid = false
	preview_sprite.visible = false
	if missing_resources_ui: missing_resources_ui.visible = false
	_cancel_bulk_mode()
	queue_redraw()

func update(_delta: float) -> void:
	_update_preview()

func _draw() -> void:
	if not show_grid:
		return

	if bulk_start_set:
		_draw_bulk_selection()
	else:
		_draw_normal_grid()

# ------------------------------------------------------------------------------
# Logic
# ------------------------------------------------------------------------------

func _update_preview() -> void:
	if not tile_map or not player:
		return

	var mouse_world_pos: Vector2 = get_global_mouse_position()
	var tile_coords: Vector2i = tile_map.local_to_map(mouse_world_pos)
	var snapped_pos: Vector2 = tile_map.map_to_local(tile_coords)

	current_tile_center = snapped_pos

	queue_redraw()

	if preview_sprite.texture == null:
		refresh_preview()

	var item: BuildableItem = Registries.active_buildable
	if item and item.id != last_buildable_id:
		current_flip_state = false
		last_buildable_id = item.id

	if bulk_start_set:
		preview_sprite.visible = false
		missing_resources_ui.visible = false
	else:
		preview_sprite.global_position = snapped_pos + plant_offset
		preview_sprite.visible = true

		can_place = _check_can_place(tile_coords, snapped_pos)
		preview_sprite.modulate = preview_color_valid if can_place else preview_color_invalid

		_update_missing_resources_display(snapped_pos)

func _update_missing_resources_display(pos: Vector2) -> void:
	var item: BuildableItem = Registries.active_buildable
	if not item:
		missing_resources_ui.visible = false
		last_missing_key = ""
		return

	# Check building count limit first
	if item.max_count > 0 and planting_system and not planting_system.can_place_more(item, 1):
		var current_count: int = planting_system.count_buildables(item.id)
		var limit_key: String = "LIMIT:%s:%d/%d" % [item.id, current_count, item.max_count]
		missing_resources_ui.visible = true
		if limit_key != last_missing_key:
			last_missing_key = limit_key
			_rebuild_limit_reached_ui(current_count, item.max_count)
			missing_resources_ui.reset_size()
		missing_resources_ui.global_position = pos + Vector2(-missing_resources_ui.size.x / 2, tile_size.y * 0.6)
		return

	if item.build_costs.is_empty() or (DevModeManager and DevModeManager.is_free_build_active()):
		missing_resources_ui.visible = false
		last_missing_key = ""
		return

	# Identify missing items
	var missing_items: Array[Dictionary] = []
	for material_id in item.build_costs:
		var required: int = item.build_costs[material_id]
		var current: int = _get_material_count(material_id)
		if current < required:
			missing_items.append({
				"id": material_id,
				"required": required,
				"current": current
			})

	if missing_items.is_empty():
		missing_resources_ui.visible = false
		last_missing_key = ""
		return

	# Generate cache key
	var current_key = ""
	for data in missing_items:
		current_key += "%s:%d/%d|" % [data.id, data.current, data.required]

	missing_resources_ui.visible = true

	if current_key != last_missing_key:
		last_missing_key = current_key
		_rebuild_missing_resources_ui(missing_items)
		missing_resources_ui.reset_size()

	# Position center bottom
	missing_resources_ui.global_position = pos + Vector2(-missing_resources_ui.size.x / 2, tile_size.y * 0.6)

func _rebuild_limit_reached_ui(current_count: int, max_allowed: int) -> void:
	for child in missing_resources_ui.get_children():
		child.queue_free()

	var label := Label.new()
	label.text = "Limit reached (%d/%d)" % [current_count, max_allowed]
	label.add_theme_color_override("font_color", Color(1.0, 0.5, 0.4))
	label.add_theme_font_size_override("font_size", 10)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	missing_resources_ui.add_child(label)

func _rebuild_missing_resources_ui(missing_items: Array[Dictionary]) -> void:
	for child in missing_resources_ui.get_children():
		child.queue_free()

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	missing_resources_ui.add_child(vbox)

	var header := Label.new()
	header.text = "Missing"
	header.add_theme_color_override("font_color", COLOR_MISSING_HEADER)
	header.add_theme_font_size_override("font_size", 11)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(header)

	for data in missing_items:
		var hbox := HBoxContainer.new()
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		hbox.add_theme_constant_override("separation", 4)

		var item_data = Registries.get_item(data.id)

		if item_data and item_data.icon:
			var icon := TextureRect.new()
			icon.texture = item_data.icon
			icon.custom_minimum_size = Vector2(16, 16)
			icon.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			hbox.add_child(icon)

		var label := Label.new()
		label.text = "%d/%d" % [data.current, data.required]
		label.add_theme_font_size_override("font_size", 11)
		label.add_theme_color_override("font_color", COLOR_MISSING_TEXT)
		hbox.add_child(label)

		vbox.add_child(hbox)

## Public footprint helper used by placement logic and the debug overlay.
func get_footprint_offsets(item: BuildableItem) -> Array[Vector2i]:
	return _get_footprint_offsets(item)

func _get_footprint_offsets(item: BuildableItem) -> Array[Vector2i]:
	if not item:
		return [Vector2i.ZERO]
	return item.get_footprint_offsets()

func _check_can_place(tile_coords: Vector2i, _world_pos: Vector2) -> bool:
	var item: BuildableItem = Registries.active_buildable
	if item and planting_system and not planting_system.can_place_more(item, 1):
		return false

	var is_subsurface: bool = item != null and item.is_subsurface
	var requires_water: bool = item != null and item.requires_water_adjacent
	var offsets = _get_footprint_offsets(item)

	for offset in offsets:
		var check_coords = tile_coords + offset
		var check_pos = tile_map.map_to_local(check_coords)

		# Check 0: Keep every footprint tile on playable land.
		if not WorldBounds.is_land_tile(check_coords):
			return false

		# Check 0.5: Water-adjacent requirement (e.g., Water Pump).
		if requires_water and not WorldBounds.is_adjacent_to_water(check_coords):
			return false

		# Check 1: Tile occupied? (Subsurface still prevents duplicate aqueduct on same tile.)
		if planting_system.is_tile_occupied(check_coords):
			return false

		# Check 2: Overlaps player? (Subsurface conduits do not block movement.)
		if not is_subsurface and _overlaps_player(check_pos):
			return false

	# Check 3: Can afford?
	if not bulk_start_set and not _can_afford_placement(1):
		return false

	return true

func _overlaps_player(tile_center: Vector2) -> bool:
	if not player: return false

	var collision_shape: CollisionShape2D = player.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if not collision_shape: return false

	var shape: RectangleShape2D = collision_shape.shape as RectangleShape2D
	if not shape: return false

	var player_pos: Vector2 = player.global_position + collision_shape.position
	var player_rect: Rect2 = Rect2(player_pos - shape.size / 2.0, shape.size)
	var tile_rect: Rect2 = Rect2(tile_center - tile_size / 2.0, tile_size)

	return player_rect.intersects(tile_rect)

func _get_material_count(material_id: String) -> int:
	if ProgressionManager != null and ProgressionManager.is_stuart_available():
		return ProgressionManager.get_combined_item_count(material_id)
	return Inventory.count_item(material_id)


func _consume_material(material_id: String, count: int) -> bool:
	if ProgressionManager != null and ProgressionManager.is_stuart_available():
		return ProgressionManager.consume_combined_item(material_id, count)
	return Inventory.consume_item(material_id, count)


func _can_afford_placement(count: int) -> bool:
	if DevModeManager and DevModeManager.is_free_build_active():
		return true
	var item: BuildableItem = Registries.active_buildable
	if not item or item.build_costs.is_empty():
		return true

	for material_id in item.build_costs:
		var required: int = item.build_costs[material_id] * count
		if _get_material_count(material_id) < required:
			return false
	return true

func _consume_materials(count: int) -> bool:
	if DevModeManager and DevModeManager.is_free_build_active():
		return true
	var item: BuildableItem = Registries.active_buildable
	if not item or item.build_costs.is_empty():
		return true

	for material_id in item.build_costs:
		var required: int = item.build_costs[material_id] * count
		if not _consume_material(material_id, required):
			return false
	return true

func refresh_preview() -> void:
	var item: BuildableItem = Registries.active_buildable
	if not item: return

	if item.preview_texture:
		preview_sprite.texture = item.preview_texture
		preview_sprite.hframes = item.preview_hframes
		preview_sprite.frame = item.preview_frame
		# Use item offset override if exists, otherwise keep system default
		if item.preview_offset != Vector2.ZERO:
			preview_sprite.offset = item.preview_offset
		else:
			preview_sprite.offset = Vector2.ZERO

# ------------------------------------------------------------------------------
# Actions
# ------------------------------------------------------------------------------

func handle_input(event: InputEvent) -> void:
	if event.is_action_pressed("cancel"):
		if bulk_start_set:
			_cancel_bulk_mode()
		else:
			Registries.clear_active()
		return

	if event.is_action_pressed("rotate_build"):
		var item: BuildableItem = Registries.active_buildable
		if item and item.supports_flip:
			current_flip_state = not current_flip_state
			queue_redraw()
		return

	if event.is_action_pressed("place"):
		if bulk_start_set:
			_place_bulk()
		elif Input.is_action_pressed("bulk_modifier"):
			_set_bulk_start()
		elif can_place:
			_place_single()

func _place_single() -> void:
	var mouse_pos: Vector2 = get_global_mouse_position()
	var tile_coords: Vector2i = tile_map.local_to_map(mouse_pos)
	var snapped_pos: Vector2 = tile_map.map_to_local(tile_coords)

	if not _check_can_place(tile_coords, snapped_pos):
		return

	if _consume_materials(1):
		var spawned: Node2D = _spawn_object(tile_coords, snapped_pos)
		_play_placement_feedback(Registries.active_buildable, spawned, snapped_pos, true)

func _spawn_object(tile_coords: Vector2i, world_pos: Vector2) -> Node2D:
	var item: BuildableItem = Registries.active_buildable
	if not item or not item.scene:
		return null

	# Spawn
	var instance: Node2D = item.scene.instantiate() as Node2D

	var final_offset: Vector2 = item.placement_offset
	if not item.ignore_system_offset:
		final_offset += plant_offset

	instance.global_position = world_pos + final_offset
	instance.set_meta("buildable_id", item.id)

	if instance.has_method("set_placement_data"):
		instance.set_placement_data(tile_coords, current_flip_state)

	ysort_root.add_child(instance)
	planting_system.register_object(tile_coords, instance)
	planting_system.notify_buildable_placed(item.id, tile_coords)
	return instance


func _play_placement_feedback(item: BuildableItem, spawned: Node2D, world_pos: Vector2, play_audio: bool) -> void:
	if item == null:
		return
	var is_plant_like: bool = (
		(spawned is Plant)
		or (spawned is DandelionSeedbed)
		or item.buildable_type == BuildableItem.BuildableType.PLANT
	)
	if play_audio and AudioManager:
		var sfx_id: StringName = &"plant_rustle" if is_plant_like else &"build_thud"
		AudioManager.play_named_sfx(sfx_id, -3.0, 0.05)
	var vfx_parent: Node = ysort_root if is_instance_valid(ysort_root) else get_parent()
	var burst_pos: Vector2 = spawned.global_position if is_instance_valid(spawned) else world_pos
	if is_plant_like:
		CozyVfx.spawn_plant_burst(vfx_parent, burst_pos)
	else:
		CozyVfx.spawn_build_burst(vfx_parent, burst_pos)

# ------------------------------------------------------------------------------
# Bulk Logic
# ------------------------------------------------------------------------------

func _set_bulk_start() -> void:
	var item: BuildableItem = Registries.active_buildable
	if item and item.footprint_size != Vector2i.ONE:
		return
	var mouse_pos: Vector2 = get_global_mouse_position()
	bulk_start_tile = tile_map.local_to_map(mouse_pos)
	bulk_start_set = true
	if bulk_cost_panel: bulk_cost_panel.show()
	queue_redraw()

func _cancel_bulk_mode() -> void:
	bulk_start_set = false
	if bulk_cost_panel: bulk_cost_panel.hide()
	queue_redraw()

func _place_bulk() -> void:
	if not tile_map: return
	var mouse_pos: Vector2 = get_global_mouse_position()
	var end_tile: Vector2i = tile_map.local_to_map(mouse_pos)

	var rect: Rect2i = _get_bulk_rect(bulk_start_tile, end_tile)
	var tiles_to_place: Array[Vector2i] = []

	# Validate all
	var active_item: BuildableItem = Registries.active_buildable
	var is_subsurface: bool = active_item != null and active_item.is_subsurface
	var requires_water: bool = active_item != null and active_item.requires_water_adjacent
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			var coords: Vector2i = Vector2i(x, y)
			var world_pos: Vector2 = tile_map.map_to_local(coords)
			var water_ok: bool = not requires_water or WorldBounds.is_adjacent_to_water(coords)
			var player_ok: bool = is_subsurface or not _overlaps_player(world_pos)
			if WorldBounds.is_land_tile(coords) and water_ok and not planting_system.is_tile_occupied(coords) and player_ok:
				tiles_to_place.append(coords)

	# Cost & limit check
	if tiles_to_place.is_empty(): return
	if not planting_system.can_place_more(Registries.active_buildable, tiles_to_place.size()): return
	if not _can_afford_placement(tiles_to_place.size()): return
	if not _consume_materials(tiles_to_place.size()): return

	# Place
	var played_bulk_audio: bool = false
	for coords in tiles_to_place:
		var pos: Vector2 = tile_map.map_to_local(coords)
		var spawned: Node2D = _spawn_object(coords, pos)
		_play_placement_feedback(active_item, spawned, pos, not played_bulk_audio)
		played_bulk_audio = true

	_cancel_bulk_mode()

func _get_bulk_rect(start: Vector2i, end: Vector2i) -> Rect2i:
	var min_x: int = mini(start.x, end.x)
	var min_y: int = mini(start.y, end.y)
	var max_x: int = maxi(start.x, end.x)
	var max_y: int = maxi(start.y, end.y)
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)

# ------------------------------------------------------------------------------
# Drawing Helpers
# ------------------------------------------------------------------------------

func _draw_normal_grid() -> void:
	# Draw footprint highlight if active item exists
	var item: BuildableItem = Registries.active_buildable
	if item:
		var col = preview_color_valid if can_place else preview_color_invalid
		var offsets = _get_footprint_offsets(item)
		for offset in offsets:
			var tile_local_pos = Vector2(offset.x * tile_size.x, offset.y * tile_size.y)
			# Draw slightly thicker or distinct outline for footprint
			_draw_tile_outline(current_tile_center + tile_local_pos, col)

	for x in range(-grid_radius, grid_radius + 1):
		for y in range(-grid_radius, grid_radius + 1):
			var dist: int = maxi(absi(x), absi(y))
			var alpha: float = 1.0 - (float(dist) / float(grid_radius + 1))
			var col: Color = grid_outline_color
			col.a *= alpha

			var offset: Vector2 = Vector2(x * tile_size.x, y * tile_size.y)
			_draw_tile_outline(current_tile_center + offset, col)

func _draw_bulk_selection() -> void:
	if not tile_map: return
	var mouse_pos: Vector2 = get_global_mouse_position()
	var end_tile: Vector2i = tile_map.local_to_map(mouse_pos)
	var rect: Rect2i = _get_bulk_rect(bulk_start_tile, end_tile)

	# Check validity for color
	var all_valid: bool = true
	var count: int = 0
	var active_item: BuildableItem = Registries.active_buildable
	var is_subsurface: bool = active_item != null and active_item.is_subsurface
	var requires_water: bool = active_item != null and active_item.requires_water_adjacent

	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			count += 1
			var coords: Vector2i = Vector2i(x, y)
			var w_pos: Vector2 = tile_map.map_to_local(coords)
			var water_ok: bool = not requires_water or WorldBounds.is_adjacent_to_water(coords)
			var player_ok: bool = is_subsurface or not _overlaps_player(w_pos)
			if not WorldBounds.is_land_tile(coords) or not water_ok or planting_system.is_tile_occupied(coords) or not player_ok:
				all_valid = false
				break

	if all_valid and not planting_system.can_place_more(Registries.active_buildable, count):
		all_valid = false

	if all_valid and not _can_afford_placement(count):
		all_valid = false

	# UI Update
	if bulk_cost_panel and bulk_cost_panel.has_method("update_costs"):
		bulk_cost_panel.update_costs(Registries.active_buildable, count, all_valid)

	# Draw
	var preview_tex: Texture2D = preview_sprite.texture
	var frame_w: float = float(preview_tex.get_width()) / float(preview_sprite.hframes)
	var src_rect: Rect2 = Rect2(frame_w * preview_sprite.frame, 0, frame_w, preview_tex.get_height())
	var col: Color = preview_color_valid if all_valid else preview_color_invalid

	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			var coords: Vector2i = Vector2i(x, y)
			var w_pos: Vector2 = tile_map.map_to_local(coords)

			var outline: Color = bulk_start_marker_color if coords == bulk_start_tile else grid_outline_color
			_draw_tile_outline(w_pos, outline)

			# Draw Texture
			var draw_pos: Vector2 = to_local(w_pos + plant_offset) + preview_sprite.offset
			var dest_rect: Rect2 = Rect2(draw_pos - Vector2(frame_w/2, preview_tex.get_height()/2.0), Vector2(frame_w, preview_tex.get_height()))
			draw_texture_rect_region(preview_tex, dest_rect, src_rect, col)

func _draw_tile_outline(center: Vector2, color: Color) -> void:
	var half: Vector2 = tile_size / 2.0
	var local_center: Vector2 = to_local(center)
	var top_left: Vector2 = local_center + Vector2(-half.x, -half.y)
	var top_right: Vector2 = local_center + Vector2(half.x, -half.y)
	var bottom_right: Vector2 = local_center + Vector2(half.x, half.y)
	var bottom_left: Vector2 = local_center + Vector2(-half.x, half.y)

	draw_line(top_left, top_right, color, grid_outline_width)
	draw_line(top_right, bottom_right, color, grid_outline_width)
	draw_line(bottom_right, bottom_left, color, grid_outline_width)
	draw_line(bottom_left, top_left, color, grid_outline_width)
