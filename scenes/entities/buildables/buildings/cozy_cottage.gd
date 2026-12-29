class_name CozyCottage
extends Node2D

## Vera's unique woodland mushroom cottage (5x2 footprint, max 1 per world).
## Features an interactable front door to enter the house and an outdoor
## taskboard for reviewing active and completed quests.

signal enter_house_requested(cottage: CozyCottage)
signal taskboard_opened(cottage: CozyCottage)

const FOOTPRINT_SIZE: Vector2i = Vector2i(5, 2)
const DOOR_LOCAL_OFFSET: Vector2 = Vector2(-17.0, -26.0)
const DOOR_APPROACH_LOCAL_OFFSET: Vector2 = Vector2(-17.0, 22.0)
const TASKBOARD_LOCAL_OFFSET: Vector2 = Vector2(59.0, -30.0)
const DEFAULT_SOLID_BOUNDS_LOCAL: Rect2 = Rect2(-76.0, -58.0, 152.0, 56.0)
const GROUP_PLANTING_SYSTEM: String = "planting_system"
const GROUP_PLAYER_HOME: String = "player_home"
const GROUP_TASKBOARD_PANEL: String = "taskboard_panel"
const FLOATING_TEXT_SCENE := preload("res://ui/components/floating_text.tscn")

var _center_tile: Vector2i = Vector2i.ZERO
var _flipped: bool = false
var _active_hotspot: Node2D = null

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D
@onready var door_area: CozyCottageHotspot = get_node_or_null("DoorInteractArea") as CozyCottageHotspot
@onready var taskboard_area: CozyCottageHotspot = get_node_or_null("TaskboardInteractArea") as CozyCottageHotspot


func _ready() -> void:
	add_to_group(GROUP_PLAYER_HOME)


func set_placement_data(center_tile: Vector2i, flipped: bool) -> void:
	_center_tile = center_tile
	_flipped = flipped


func get_center_tile() -> Vector2i:
	return _center_tile


func get_occupied_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	var half_x: int = FOOTPRINT_SIZE.x / 2
	var half_y: int = FOOTPRINT_SIZE.y / 2
	for x in range(-half_x, -half_x + FOOTPRINT_SIZE.x):
		for y in range(-half_y, -half_y + FOOTPRINT_SIZE.y):
			tiles.append(_center_tile + Vector2i(x, y))
	return tiles


func get_door_position() -> Vector2:
	return global_position + DOOR_LOCAL_OFFSET


func get_door_approach_position() -> Vector2:
	return global_position + DOOR_APPROACH_LOCAL_OFFSET


func get_solid_bounds_global() -> Rect2:
	var col: CollisionShape2D = get_node_or_null("StaticBody2D/CollisionShape2D") as CollisionShape2D
	if col and col.shape is RectangleShape2D:
		var rect_shape: RectangleShape2D = col.shape as RectangleShape2D
		return Rect2(col.global_position - rect_shape.size * 0.5, rect_shape.size)
	return Rect2(global_position + DEFAULT_SOLID_BOUNDS_LOCAL.position, DEFAULT_SOLID_BOUNDS_LOCAL.size)


func get_taskboard_position() -> Vector2:
	return global_position + TASKBOARD_LOCAL_OFFSET


func enter_house(source: Node2D = null) -> void:
	enter_house_requested.emit(self)
	notify_hotspot_closed(source if source != null else door_area)
	if is_inside_tree():
		var world: Node = get_tree().current_scene
		if world and world.has_method("enter_cottage"):
			world.call("enter_cottage", self)
			return
	_spawn_feedback("Interior coming soon!", DOOR_LOCAL_OFFSET + Vector2(0.0, -32.0))


func open_taskboard(source: Node2D = null) -> void:
	var panel: Control = _get_taskboard_panel()
	if panel and panel.has_method("open"):
		_active_hotspot = source if source != null else taskboard_area
		panel.open(self)
		taskboard_opened.emit(self)
	else:
		push_warning("CozyCottage: TaskboardPanel not found in UI.")
		notify_hotspot_closed(source if source != null else taskboard_area)


func close_taskboard(source: Node2D = null) -> void:
	var panel: Control = _get_taskboard_panel()
	if panel and panel.get("is_open") == true and panel.has_method("close"):
		panel.close()
	else:
		notify_hotspot_closed(source if source != null else _active_hotspot)


func on_taskboard_closed() -> void:
	var hotspot: Node2D = _active_hotspot
	_active_hotspot = null
	notify_hotspot_closed(hotspot if hotspot != null else taskboard_area)


func notify_hotspot_closed(hotspot: Node2D) -> void:
	if not is_inside_tree() or not is_instance_valid(hotspot):
		return
	var planting_system: Node = get_tree().get_first_node_in_group(GROUP_PLANTING_SYSTEM)
	if not planting_system:
		var root: Node = get_tree().current_scene
		if root and root.has_node("PlantingSystem"):
			planting_system = root.get_node("PlantingSystem")
	if planting_system and planting_system.interaction_manager:
		planting_system.interaction_manager.on_building_closed(hotspot)


func _get_taskboard_panel() -> Control:
	if not is_inside_tree():
		return null
	var panel: Control = get_tree().get_first_node_in_group(GROUP_TASKBOARD_PANEL) as Control
	if panel:
		return panel
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	if ui_layer:
		return ui_layer.get_node_or_null("TaskboardPanel") as Control
	return null


func _spawn_feedback(message: String, local_offset: Vector2) -> void:
	if not is_inside_tree() or get_parent() == null:
		return
	var popup: Control = FLOATING_TEXT_SCENE.instantiate() as Control
	if not popup:
		return
	get_parent().add_child(popup)
	popup.global_position = global_position + local_offset
	if popup.has_method("set_content"):
		popup.set_content(message, null)
	elif popup.has_method("set_text_content"):
		popup.set_text_content(message)
