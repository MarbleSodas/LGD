class_name BuceesStoreInterior
extends Node2D

## Self-contained Bucee's Store interior room.
## Hosted inside World while the player is inside the shop so PlantingSystem and
## world state remain intact while accessing the shop counter.

signal exit_requested
signal shop_opened

const ROOM_RECT_LOCAL: Rect2 = Rect2(-320.0, -208.0, 640.0, 416.0)
const PLAYER_SPAWN_LOCAL: Vector2 = Vector2(0.0, 154.0)
const INTERACT_RANGE: float = 96.0
const HOVER_HIGHLIGHT_MODULATE: Color = Color(1.08, 1.06, 1.02, 1.0)

@onready var room_sprite: Sprite2D = $RoomSprite
@onready var ysort_root: Node2D = $YSortRoot
@onready var counter_area: Area2D = $YSortRoot/CounterInteractArea
@onready var exit_area: Area2D = $ExitInteractArea

@onready var counter_sprite: Sprite2D = $YSortRoot/CounterInteractArea/CounterSprite

@onready var counter_prompt: Control = $YSortRoot/CounterInteractArea/InteractPrompt
@onready var exit_prompt: Control = $ExitInteractArea/InteractPrompt

var _active: bool = false
var _player: CharacterBody2D = null
var _store: BuceesStore = null
var _hovered_target: Node2D = null


func _ready() -> void:
	_refresh_prompts()
	if SettingsManager and not SettingsManager.keybind_changed.is_connected(_on_keybind_changed):
		SettingsManager.keybind_changed.connect(_on_keybind_changed)
	set_process(false)
	set_process_unhandled_input(false)


func _on_keybind_changed(action_name: StringName) -> void:
	if action_name == &"harvest":
		_refresh_prompts()


func _refresh_prompts() -> void:
	var key_label: String = "E"
	if SettingsManager and SettingsManager.has_method("get_action_key_label"):
		key_label = SettingsManager.get_action_key_label(&"harvest")
	_configure_prompt(counter_prompt, "[%s] Browse Shop" % key_label)
	_configure_prompt(exit_prompt, "[%s] Leave Store" % key_label)


func activate(player_node: CharacterBody2D, store: BuceesStore = null) -> void:
	_player = player_node
	_store = store
	_active = true
	visible = true
	set_process(true)
	set_process_unhandled_input(true)
	_clear_hover()


func deactivate() -> void:
	_active = false
	_clear_hover()
	var menu: Control = _get_store_menu()
	if menu and menu.get("is_open") == true and menu.has_method("close"):
		menu.close()
	_player = null
	_store = null
	visible = false
	set_process(false)
	set_process_unhandled_input(false)


func get_spawn_position() -> Vector2:
	return to_global(PLAYER_SPAWN_LOCAL)


func get_camera_bounds_global() -> Rect2:
	return Rect2(to_global(ROOM_RECT_LOCAL.position), ROOM_RECT_LOCAL.size)


func _process(_delta: float) -> void:
	if not _active or not is_instance_valid(_player):
		return
	if DialogueManager and DialogueManager.is_active():
		_clear_hover()
		return
	if _is_store_menu_open():
		_clear_hover()
		return

	var target: Node2D = _find_interact_target()
	if target != _hovered_target:
		_set_target_prompt(_hovered_target, false)
		_hovered_target = target
		_set_target_prompt(_hovered_target, true)


func _unhandled_input(event: InputEvent) -> void:
	if not _active:
		return
	if DialogueManager and DialogueManager.is_active():
		return

	if event.is_action_pressed("harvest"):
		if _is_store_menu_open():
			var menu: Control = _get_store_menu()
			if menu and menu.has_method("close"):
				menu.close()
				get_viewport().set_input_as_handled()
			return

		var target: Node2D = _hovered_target if is_instance_valid(_hovered_target) else _find_interact_target()
		if target:
			_interact_with_target(target)
			get_viewport().set_input_as_handled()


func _find_interact_target() -> Node2D:
	if not is_instance_valid(_player):
		return null

	var mouse_pos: Vector2 = get_global_mouse_position()
	var candidates: Array[Node2D] = [counter_area, exit_area]
	for child in ysort_root.get_children():
		if child is NPCBase and child.visible:
			candidates.append(child)

	# Priority 1: hovered target within range
	var hovered: Node2D = _get_hovered_candidate(mouse_pos, candidates)
	if hovered and _is_in_range(hovered):
		return hovered

	# Priority 2: closest hotspot within range so keyboard-only interact works too
	var best: Node2D = null
	var best_dist: float = INTERACT_RANGE
	for candidate in candidates:
		if not is_instance_valid(candidate):
			continue
		var dist: float = _player.global_position.distance_to(candidate.global_position)
		if dist <= best_dist:
			best_dist = dist
			best = candidate
	return best


func _get_hovered_candidate(mouse_pos: Vector2, candidates: Array[Node2D]) -> Node2D:
	for candidate in candidates:
		if not is_instance_valid(candidate):
			continue
		if candidate is Area2D:
			var shape_node: CollisionShape2D = candidate.get_node_or_null("CollisionShape2D") as CollisionShape2D
			if shape_node and shape_node.shape is RectangleShape2D:
				var rect_shape: RectangleShape2D = shape_node.shape as RectangleShape2D
				var rect := Rect2(shape_node.global_position - rect_shape.size * 0.5, rect_shape.size)
				if rect.has_point(mouse_pos):
					return candidate
		elif candidate is NPCBase:
			if mouse_pos.distance_to(candidate.global_position) <= 28.0:
				return candidate
	return null


func _is_in_range(target: Node2D) -> bool:
	if not is_instance_valid(_player) or not is_instance_valid(target):
		return false
	return _player.global_position.distance_to(target.global_position) <= INTERACT_RANGE


func _interact_with_target(target: Node2D) -> void:
	if target == counter_area:
		open_shop_counter()
	elif target == exit_area:
		request_exit()
	elif target is NPCBase:
		target.interact()


func open_shop_counter() -> void:
	var store: BuceesStore = _store
	if not is_instance_valid(store) and is_inside_tree():
		store = get_tree().get_first_node_in_group(BuceesStore.GROUP_NAME) as BuceesStore
	var menu: Control = _get_store_menu()
	if is_instance_valid(store) and menu and menu.has_method("open"):
		store.open_shop()
		shop_opened.emit()
	else:
		push_warning("BuceesStoreInterior: BuceesStore or BuceesStoreMenu not found.")


func request_exit() -> void:
	exit_requested.emit()


func _get_store_menu() -> Control:
	if not is_inside_tree():
		return null
	var menu: Control = get_tree().get_first_node_in_group("bucees_store_menu") as Control
	if menu:
		return menu
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	if ui_layer:
		return ui_layer.get_node_or_null("BuceesStoreMenu") as Control
	return null


func _is_store_menu_open() -> bool:
	var menu: Control = _get_store_menu()
	return menu != null and menu.get("is_open") == true


func _configure_prompt(prompt: Control, text: String) -> void:
	if not prompt:
		return
	if prompt.has_method("set_text"):
		prompt.set_text(text)
	if prompt.has_method("hide_prompt"):
		prompt.hide_prompt()


func _set_target_prompt(target: Node2D, shown: bool) -> void:
	if not is_instance_valid(target):
		return
	if target is NPCBase:
		if shown:
			target.on_hover_enter()
		else:
			target.on_hover_exit()
		return
	if target == counter_area and is_instance_valid(counter_sprite):
		counter_sprite.modulate = HOVER_HIGHLIGHT_MODULATE if shown else Color.WHITE
	var prompt: Control = target.get_node_or_null("InteractPrompt") as Control
	if prompt:
		if shown and prompt.has_method("show_prompt"):
			prompt.show_prompt()
		elif not shown and prompt.has_method("hide_prompt"):
			prompt.hide_prompt()


func _clear_hover() -> void:
	_set_target_prompt(_hovered_target, false)
	_hovered_target = null
