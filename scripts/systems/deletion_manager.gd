class_name DeletionManager
extends Node2D

## Manages deletion of placed objects.
## Handles highlighting, bulk selection, and removal validation.

# --- Configuration ---
@export var tile_size: Vector2 = Vector2(32, 32)
@export var delete_highlight_color: Color = Color(1.0, 0.4, 0.4, 1.0)
@export var delete_grid_color: Color = Color(1.0, 0.3, 0.3, 0.6)
@export var delete_bulk_color: Color = Color(1.0, 0.2, 0.2, 0.7)
@export var grid_radius: int = 2

# --- Dependencies ---
var planting_system: PlantingSystem
var tile_map: TileMapLayer
var delete_overlay: Control
var refund_panel: Control

var floating_text_scene = preload("res://ui/components/floating_text.tscn")

# --- State ---
var show_grid: bool = false
var current_tile_center: Vector2 = Vector2.ZERO
var hovered_tile: Vector2i = Vector2i.ZERO
var hovered_plant: Node2D = null
var last_hovered_plant: Node2D = null

# Bulk Delete State
var bulk_start_tile: Vector2i = Vector2i.ZERO
var bulk_start_set: bool = false

func _ready() -> void:
	name = "DeletionManager"

func setup(system: PlantingSystem, _tile_map: TileMapLayer, _overlay: Control, _refund_panel: Control = null) -> void:
	planting_system = system
	tile_map = _tile_map
	delete_overlay = _overlay
	refund_panel = _refund_panel

# --- Public API ---

func activate() -> void:
	show_grid = true
	if delete_overlay: delete_overlay.show_overlay()
	queue_redraw()

func deactivate() -> void:
	show_grid = false
	_cancel_bulk_delete()
	_clear_plant_highlight()
	if delete_overlay: delete_overlay.hide_overlay()
	if refund_panel: refund_panel.hide()
	queue_redraw()

func update(_delta: float) -> void:
	_update_preview()

func _draw() -> void:
	if not show_grid: return

	if bulk_start_set:
		_draw_bulk_delete_selection()
	else:
		_draw_delete_grid()

# --- Logic ---

func handle_input(event: InputEvent) -> void:
	# Right Click: Cancel
	if event.is_action_pressed("cancel"):
		if bulk_start_set:
			_cancel_bulk_delete()
		else:
			planting_system.set_mode(PlantingSystem.Mode.NONE)
		return

	# Left Click: Action
	if event.is_action_pressed("place"):
		if bulk_start_set:
			_execute_bulk_delete()
		elif Input.is_action_pressed("bulk_modifier"):
			_start_bulk_delete()
		elif hovered_plant:
			_delete_single(hovered_tile)

func _update_preview() -> void:
	if not tile_map: return

	var mouse_pos = get_global_mouse_position()
	var tile_coords = tile_map.local_to_map(mouse_pos)
	current_tile_center = tile_map.map_to_local(tile_coords)
	hovered_tile = tile_coords
	queue_redraw()

	if bulk_start_set:
		_clear_plant_highlight()
		return

	var plant = planting_system.get_object_at(tile_coords)

	if plant != hovered_plant:
		_clear_plant_highlight()
		hovered_plant = plant
		if hovered_plant:
			if not hovered_plant.get("is_permanent"):
				_highlight_plant(hovered_plant)

func _delete_single(coords: Vector2i) -> void:
	var obj: Node2D = planting_system.get_object_at(coords)
	if not obj or obj.get("is_permanent"):
		return

	var refunds: Dictionary = _collect_refund_items(obj)
	if not refunds.is_empty() and not Inventory.can_add_items(refunds):
		_spawn_status_text(obj.global_position, "Inventory full!")
		return

	var obj_pos: Vector2 = obj.global_position

	if planting_system.remove_object(coords):
		_grant_refund_items(refunds, obj_pos)
		if AudioManager:
			AudioManager.play_named_sfx(&"delete_refund", -3.0, 0.05)
		var vfx_parent: Node = get_tree().current_scene if get_tree() and get_tree().current_scene else get_parent()
		CozyVfx.spawn_delete_burst(vfx_parent, obj_pos)
		_clear_plant_highlight()

func _collect_refund_items(obj: Node2D) -> Dictionary:
	var refunds: Dictionary = {}
	if not is_instance_valid(obj) or obj.has_meta("no_refund"):
		return refunds

	if obj.has_meta("buildable_id"):
		var buildable_id: String = obj.get_meta("buildable_id")
		var buildable: BuildableItem = Registries.get_buildable(buildable_id)
		if buildable:
			_merge_item_counts(refunds, buildable.build_costs)

	if obj.has_method("get_refund_items"):
		var stored: Variant = obj.get_refund_items()
		if stored is Dictionary:
			_merge_item_counts(refunds, stored)

	return refunds

func _merge_item_counts(target: Dictionary, source: Dictionary) -> void:
	for item_id in source:
		var amount: int = int(source[item_id])
		if amount > 0:
			target[item_id] = int(target.get(item_id, 0)) + amount

func _grant_refund_items(refunds: Dictionary, world_pos: Vector2) -> void:
	var y_offset: int = 0
	var scene: Node = get_tree().current_scene if get_tree() else null

	for material_id in refunds:
		var amount: int = int(refunds[material_id])
		if amount <= 0:
			continue
		var item: InventoryItem = Registries.get_item(material_id)
		if item:
			Inventory.add_item(item, amount)
			if scene:
				FloatingText.spawn(scene, world_pos + Vector2(0, -20 + y_offset), "+" + str(amount), item.icon)
				y_offset -= 20

func _spawn_status_text(world_pos: Vector2, message: String) -> void:
	if not get_tree() or not get_tree().current_scene:
		return
	FloatingText.spawn(get_tree().current_scene, world_pos + Vector2(0, -24), message)

# --- Bulk Logic ---

func _start_bulk_delete() -> void:
	var mouse_pos = get_global_mouse_position()
	bulk_start_tile = tile_map.local_to_map(mouse_pos)
	bulk_start_set = true
	_clear_plant_highlight()
	queue_redraw()

func _cancel_bulk_delete() -> void:
	bulk_start_set = false
	queue_redraw()

func _execute_bulk_delete() -> void:
	if not tile_map: return

	var mouse_pos: Vector2 = get_global_mouse_position()
	var end_tile: Vector2i = tile_map.local_to_map(mouse_pos)
	var rect: Rect2i = _get_rect(bulk_start_tile, end_tile)
	_execute_bulk_delete_rect(rect, mouse_pos)

func _execute_bulk_delete_rect(rect: Rect2i, fallback_pos: Vector2 = Vector2.ZERO) -> bool:
	var seen_objects: Dictionary = {}
	var targets: Array[Dictionary] = []
	var total_refunds: Dictionary = {}

	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			var coords: Vector2i = Vector2i(x, y)
			if not planting_system.is_tile_occupied(coords):
				continue
			var obj: Node2D = planting_system.get_object_at(coords)
			if not is_instance_valid(obj) or obj.get("is_permanent"):
				continue
			var obj_id: int = obj.get_instance_id()
			if seen_objects.has(obj_id):
				continue
			seen_objects[obj_id] = true
			var refunds: Dictionary = _collect_refund_items(obj)
			_merge_item_counts(total_refunds, refunds)
			targets.append({
				"coords": coords,
				"obj": obj,
				"refunds": refunds,
				"pos": obj.global_position
			})

	if not total_refunds.is_empty() and not Inventory.can_add_items(total_refunds):
		var feedback_pos: Vector2 = targets[0]["pos"] if not targets.is_empty() else fallback_pos
		_spawn_status_text(feedback_pos, "Inventory full!")
		_cancel_bulk_delete()
		return false

	var removed_any: bool = false
	var vfx_parent: Node = get_tree().current_scene if get_tree() and get_tree().current_scene else get_parent()
	for entry in targets:
		var obj: Node2D = entry["obj"]
		if not is_instance_valid(obj):
			continue
		if planting_system.remove_object(entry["coords"]):
			_grant_refund_items(entry["refunds"], entry["pos"])
			CozyVfx.spawn_delete_burst(vfx_parent, entry["pos"])
			removed_any = true

	if removed_any and AudioManager:
		AudioManager.play_named_sfx(&"delete_refund", -3.0, 0.05)

	_cancel_bulk_delete()
	return true

func _get_rect(start: Vector2i, end: Vector2i) -> Rect2i:
	var min_x = mini(start.x, end.x)
	var min_y = mini(start.y, end.y)
	var max_x = maxi(start.x, end.x)
	var max_y = maxi(start.y, end.y)
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)

# --- Visuals ---

func _highlight_plant(plant: Node2D) -> void:
	if not is_instance_valid(plant): return
	last_hovered_plant = plant

	if not plant.has_meta("original_modulate"):
		plant.set_meta("original_modulate", plant.modulate)
	plant.modulate = delete_highlight_color

	if refund_panel and plant.has_meta("buildable_id"):
		if plant.has_meta("no_refund"):
			refund_panel.hide()
			return
		var buildable_id = plant.get_meta("buildable_id")
		var buildable = Registries.get_buildable(buildable_id)
		if buildable:
			if refund_panel.has_method("update_refunds"):
				refund_panel.update_refunds(buildable)

func _clear_plant_highlight() -> void:
	if is_instance_valid(last_hovered_plant):
		var orig = last_hovered_plant.get_meta("original_modulate", Color.WHITE)
		last_hovered_plant.modulate = orig
		last_hovered_plant.remove_meta("original_modulate")
	last_hovered_plant = null
	hovered_plant = null

	if refund_panel:
		refund_panel.hide()

func _draw_delete_grid() -> void:
	for x in range(-grid_radius, grid_radius + 1):
		for y in range(-grid_radius, grid_radius + 1):
			var dist = maxi(absi(x), absi(y))
			var alpha = 1.0 - (float(dist) / float(grid_radius + 1))
			var col = delete_grid_color
			col.a *= alpha

			var offset = Vector2(x * tile_size.x, y * tile_size.y)
			_draw_tile_outline(current_tile_center + offset, col)

			if x == 0 and y == 0 and hovered_plant:
				_draw_x_marker(current_tile_center)

func _draw_bulk_delete_selection() -> void:
	if not tile_map: return
	var mouse_pos = get_global_mouse_position()
	var end_tile = tile_map.local_to_map(mouse_pos)
	var rect = _get_rect(bulk_start_tile, end_tile)

	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			var coords = Vector2i(x, y)
			var w_pos = tile_map.map_to_local(coords)
			var occupied = planting_system.is_tile_occupied(coords)

			var col = delete_bulk_color if occupied else delete_grid_color
			if not occupied: col.a = 0.3

			_draw_tile_outline(w_pos, col)
			if occupied:
				_draw_x_marker(w_pos)

func _draw_tile_outline(center: Vector2, color: Color) -> void:
	var half = tile_size / 2.0
	var local = to_local(center)
	draw_rect(Rect2(local - half, tile_size), color, false, 1.0)

func _draw_x_marker(center: Vector2) -> void:
	var size = tile_size.x * 0.3
	var local = to_local(center)
	var col = Color(1.0, 0.2, 0.2, 0.8)

	draw_line(local + Vector2(-size, -size), local + Vector2(size, size), col, 2.0)
	draw_line(local + Vector2(size, -size), local + Vector2(-size, size), col, 2.0)
