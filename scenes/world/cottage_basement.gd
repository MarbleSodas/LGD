class_name CottageBasement
extends Node2D

## Self-contained Cottage Basement workshop room (6 steps down).
## Hosted inside World while the player visits the Tinkerer below the Cottage.

signal exit_requested
signal workshop_opened

const ROOM_RECT_LOCAL: Rect2 = Rect2(-320.0, -208.0, 640.0, 416.0)
const PLAYER_SPAWN_LOCAL: Vector2 = Vector2(0.0, 128.0)
const INTERACT_RANGE: float = 96.0
const HOVER_HIGHLIGHT_MODULATE: Color = Color(1.12, 1.08, 1.0, 1.0)

@onready var ysort_root: Node2D = $YSortRoot
@onready var workbench_area: Area2D = $YSortRoot/WorkbenchInteractArea
@onready var workbench_visual: Node2D = $YSortRoot/WorkbenchInteractArea/WorkbenchVisual
@onready var workbench_prompt: Control = $YSortRoot/WorkbenchInteractArea/InteractPrompt
@onready var exit_area: Area2D = $ExitInteractArea
@onready var exit_prompt: Control = $ExitInteractArea/InteractPrompt
@onready var lantern_glow_left: ColorRect = $LightingLayer/LanternGlowLeft
@onready var lantern_glow_right: ColorRect = $LightingLayer/LanternGlowRight
@onready var tinkerer: NPCBase = $YSortRoot/Tinkerer

var _active: bool = false
var _player: CharacterBody2D = null
var _hovered_target: Node2D = null
var _glow_time: float = 0.0


func _ready() -> void:
	_refresh_prompts()
	if SettingsManager and not SettingsManager.keybind_changed.is_connected(_on_keybind_changed):
		SettingsManager.keybind_changed.connect(_on_keybind_changed)
	if GameState and not GameState.flag_changed.is_connected(_on_flag_changed):
		GameState.flag_changed.connect(_on_flag_changed)
	set_process(false)
	set_process_unhandled_input(false)


func _on_keybind_changed(action_name: StringName) -> void:
	if action_name == &"harvest":
		_refresh_prompts()


func _on_flag_changed(flag_name: String, _value: bool) -> void:
	if flag_name == "tinkerer_name_revealed":
		_refresh_prompts()


func _refresh_prompts() -> void:
	var key_label := "E"
	if SettingsManager and SettingsManager.has_method("get_action_key_label"):
		key_label = SettingsManager.get_action_key_label(&"harvest")
	var owner_name: String = (
		ProgressionManager.get_tinkerer_display_name()
		if ProgressionManager != null
		else "The Tinkerer"
	)
	_configure_prompt(workbench_prompt, "[%s] %s's Workbench" % [key_label, owner_name])
	_configure_prompt(exit_prompt, "[%s] Climb 6 Steps Up" % key_label)


func activate(player_node: CharacterBody2D) -> void:
	_player = player_node
	_active = true
	visible = true
	_refresh_prompts()
	set_process(true)
	set_process_unhandled_input(true)
	_clear_hover()


func deactivate() -> void:
	_active = false
	_clear_hover()
	var panel: Control = _get_workshop_panel()
	if panel and panel.get("is_open") == true and panel.has_method("close"):
		panel.close()
	_player = null
	visible = false
	set_process(false)
	set_process_unhandled_input(false)


func get_spawn_position() -> Vector2:
	return to_global(PLAYER_SPAWN_LOCAL)


func get_door_entry_position() -> Vector2:
	return to_global(PLAYER_SPAWN_LOCAL)


func get_camera_bounds_global() -> Rect2:
	return Rect2(to_global(ROOM_RECT_LOCAL.position), ROOM_RECT_LOCAL.size)


func _process(delta: float) -> void:
	if not _active:
		return
	_glow_time += delta
	var pulse: float = 0.14 + sin(_glow_time * 2.1) * 0.025
	if is_instance_valid(lantern_glow_left):
		lantern_glow_left.color.a = pulse
	if is_instance_valid(lantern_glow_right):
		lantern_glow_right.color.a = pulse * 0.92

	if not is_instance_valid(_player):
		return
	if DialogueManager and DialogueManager.is_active():
		_clear_hover()
		return
	if _is_workshop_open():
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
		if _is_workshop_open():
			var panel: Control = _get_workshop_panel()
			if panel and panel.has_method("close"):
				panel.close()
				get_viewport().set_input_as_handled()
			return

		var target: Node2D = (
			_hovered_target if is_instance_valid(_hovered_target) else _find_interact_target()
		)
		if target:
			_interact_with_target(target)
			get_viewport().set_input_as_handled()


func _find_interact_target() -> Node2D:
	if not is_instance_valid(_player):
		return null

	var mouse_pos: Vector2 = get_global_mouse_position()
	var candidates: Array[Node2D] = [workbench_area, exit_area]
	for child in ysort_root.get_children():
		if child is NPCBase and child.visible:
			candidates.append(child)

	var hovered: Node2D = _get_hovered_candidate(mouse_pos, candidates)
	if hovered and _is_in_range(hovered):
		return hovered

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
			var shape_node := candidate.get_node_or_null("CollisionShape2D") as CollisionShape2D
			if shape_node and shape_node.shape is RectangleShape2D:
				var rect_shape: RectangleShape2D = shape_node.shape as RectangleShape2D
				var rect := Rect2(
					shape_node.global_position - rect_shape.size * 0.5,
					rect_shape.size
				)
				if rect.has_point(mouse_pos):
					return candidate
		elif candidate is NPCBase:
			if mouse_pos.distance_to(candidate.global_position) <= 32.0:
				return candidate
	return null


func _is_in_range(target: Node2D) -> bool:
	if not is_instance_valid(_player) or not is_instance_valid(target):
		return false
	return _player.global_position.distance_to(target.global_position) <= INTERACT_RANGE


func _interact_with_target(target: Node2D) -> void:
	if target == workbench_area:
		open_workshop()
	elif target == exit_area:
		request_exit()
	elif target is NPCBase:
		target.interact()


func open_workshop() -> void:
	var panel: Control = _get_workshop_panel()
	if panel and panel.has_method("open"):
		panel.open()
		workshop_opened.emit()
	else:
		push_warning("CottageBasement: TinkererWorkshopPanel not found in UI.")


func request_exit() -> void:
	exit_requested.emit()


func _get_workshop_panel() -> Control:
	if not is_inside_tree():
		return null
	var panel: Control = get_tree().get_first_node_in_group("tinkerer_workshop_panel") as Control
	if panel:
		return panel
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	if ui_layer:
		return ui_layer.get_node_or_null("TinkererWorkshopPanel") as Control
	return null


func _is_workshop_open() -> bool:
	var panel: Control = _get_workshop_panel()
	return panel != null and panel.get("is_open") == true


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
	if target == workbench_area and is_instance_valid(workbench_visual):
		workbench_visual.modulate = HOVER_HIGHLIGHT_MODULATE if shown else Color.WHITE
	var prompt: Control = target.get_node_or_null("InteractPrompt") as Control
	if prompt:
		if shown and prompt.has_method("show_prompt"):
			prompt.show_prompt()
		elif not shown and prompt.has_method("hide_prompt"):
			prompt.hide_prompt()


func _clear_hover() -> void:
	_set_target_prompt(_hovered_target, false)
	_hovered_target = null
