class_name CottageInterior
extends Node2D

## Self-contained Cozy Cottage interior room.
## Hosted inside World while the player is indoors so PlantingSystem and world
## state remain intact for Bed manual saving and Glider's indoor schedule.

signal exit_requested
signal bed_saved(success: bool)
signal calendar_opened
signal basement_requested

const ROOM_RECT_LOCAL: Rect2 = Rect2(-320.0, -208.0, 640.0, 416.0)
const PLAYER_SPAWN_LOCAL: Vector2 = Vector2(0.0, 154.0)
const GLIDER_SPAWN_LOCAL: Vector2 = Vector2(112.0, 48.0)
const GLIDER_WALK_RECT_LOCAL: Rect2 = Rect2(60.0, 16.0, 100.0, 88.0)
const INTERACT_RANGE: float = 92.0
const HOVER_HIGHLIGHT_MODULATE: Color = Color(1.08, 1.06, 1.02, 1.0)
const FLOATING_TEXT_SCENE := preload("res://ui/components/floating_text.tscn")

@onready var room_sprite: Sprite2D = $RoomSprite
@onready var ysort_root: Node2D = $YSortRoot
@onready var bed_area: Area2D = $YSortRoot/BedInteractArea
@onready var calendar_area: Area2D = $CalendarInteractArea
@onready var basement_area: Area2D = $BasementHatchInteractArea
@onready var exit_area: Area2D = $ExitInteractArea

@onready var bed_sprite: Sprite2D = $YSortRoot/BedInteractArea/BedSprite
@onready var calendar_sprite: Sprite2D = $CalendarInteractArea/CalendarSprite
@onready var hatch_sprite: Sprite2D = $BasementHatchInteractArea/HatchSprite

@onready var bed_prompt: Control = $YSortRoot/BedInteractArea/InteractPrompt
@onready var calendar_prompt: Control = $CalendarInteractArea/InteractPrompt
@onready var basement_prompt: Control = $BasementHatchInteractArea/InteractPrompt
@onready var exit_prompt: Control = $ExitInteractArea/InteractPrompt

var _active: bool = false
var _player: CharacterBody2D = null
var _hovered_target: Node2D = null
var _save_pulse_tween: Tween = null
var _bed_menu_open: bool = false
var _folded_note_marker: Node2D = null


func _ready() -> void:
	_ensure_folded_note_marker()
	_refresh_prompts()
	if SettingsManager and not SettingsManager.keybind_changed.is_connected(_on_keybind_changed):
		SettingsManager.keybind_changed.connect(_on_keybind_changed)
	if GameState and not GameState.flag_changed.is_connected(_on_flag_changed):
		GameState.flag_changed.connect(_on_flag_changed)
	if TimeManager and not TimeManager.day_started.is_connected(_on_day_started):
		TimeManager.day_started.connect(_on_day_started)
	set_process(false)
	set_process_unhandled_input(false)


func _on_keybind_changed(action_name: StringName) -> void:
	if action_name == &"harvest":
		_refresh_prompts()


func _on_flag_changed(flag_name: String, _value: bool) -> void:
	if flag_name == "tinkerer_unlocked" or flag_name == "tinkerer_name_revealed":
		_refresh_prompts()


func _on_day_started(_day: int, _season: int = 0, _dom: int = 0, _year: int = 0, _wk: int = 0) -> void:
	_refresh_prompts()


func _is_basement_unlocked() -> bool:
	if ProgressionManager != null:
		return ProgressionManager.is_tinkerer_unlocked()
	if TimeManager != null and TimeManager.is_time_active():
		return TimeManager.current_day >= TimeManager.TINKERER_UNLOCK_DAY
	return false


func _get_tinkerer_display_name() -> String:
	if ProgressionManager != null:
		return ProgressionManager.get_tinkerer_display_name()
	if GameState != null and GameState.get_flag("tinkerer_name_revealed"):
		return "Kevin"
	return "The Tinkerer"


func _refresh_prompts() -> void:
	var key_label := "E"
	if SettingsManager and SettingsManager.has_method("get_action_key_label"):
		key_label = SettingsManager.get_action_key_label(&"harvest")
	_configure_prompt(bed_prompt, "[%s] Rest & Save" % key_label)
	_configure_prompt(calendar_prompt, "[%s] Calendar" % key_label)
	var unlocked: bool = _is_basement_unlocked()
	var hatch_label: String = (
		"[%s] %s's Workshop" % [key_label, _get_tinkerer_display_name()]
		if unlocked
		else "[%s] Read Folded Note (Basement)" % key_label
	)
	_configure_prompt(basement_prompt, hatch_label)
	if is_instance_valid(_folded_note_marker):
		_folded_note_marker.visible = not unlocked
	_configure_prompt(exit_prompt, "[%s] Leave Cottage" % key_label)


func _ensure_folded_note_marker() -> void:
	if is_instance_valid(_folded_note_marker) or not is_instance_valid(basement_area):
		return
	var marker := Node2D.new()
	marker.name = "FoldedNoteMarker"
	marker.position = Vector2(20.0, -14.0)
	marker.z_index = 6

	var shadow := ColorRect.new()
	shadow.position = Vector2(-6.0, -4.0)
	shadow.size = Vector2(14.0, 11.0)
	shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadow.color = Color(0.18, 0.13, 0.10, 0.45)
	marker.add_child(shadow)

	var paper := ColorRect.new()
	paper.position = Vector2(-7.0, -6.0)
	paper.size = Vector2(14.0, 11.0)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.color = Color(0.98, 0.94, 0.82, 1.0)
	marker.add_child(paper)

	var fold := ColorRect.new()
	fold.position = Vector2(-7.0, -6.0)
	fold.size = Vector2(14.0, 4.0)
	fold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fold.color = Color(0.90, 0.82, 0.65, 1.0)
	marker.add_child(fold)

	var seal := ColorRect.new()
	seal.position = Vector2(-2.0, -3.0)
	seal.size = Vector2(4.0, 4.0)
	seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seal.color = Color(0.76, 0.36, 0.28, 1.0)
	marker.add_child(seal)

	basement_area.add_child(marker)
	_folded_note_marker = marker


func activate(player_node: CharacterBody2D) -> void:
	_player = player_node
	_active = true
	visible = true
	_ensure_folded_note_marker()
	_refresh_prompts()
	set_process(true)
	set_process_unhandled_input(true)
	_clear_hover()


func deactivate() -> void:
	_active = false
	_clear_hover()
	_player = null
	visible = false
	set_process(false)
	set_process_unhandled_input(false)


func get_spawn_position() -> Vector2:
	return to_global(PLAYER_SPAWN_LOCAL)


func get_door_entry_position() -> Vector2:
	return to_global(PLAYER_SPAWN_LOCAL)


func get_glider_spawn_position() -> Vector2:
	return to_global(GLIDER_SPAWN_LOCAL)


func get_glider_walk_rect_global() -> Rect2:
	return Rect2(to_global(GLIDER_WALK_RECT_LOCAL.position), GLIDER_WALK_RECT_LOCAL.size)


func get_camera_bounds_global() -> Rect2:
	return Rect2(to_global(ROOM_RECT_LOCAL.position), ROOM_RECT_LOCAL.size)


func _process(_delta: float) -> void:
	if not _active or not is_instance_valid(_player):
		return
	if DialogueManager and DialogueManager.is_active():
		_clear_hover()
		return
	if _is_calendar_open():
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
	if _is_calendar_open():
		return

	if event.is_action_pressed("harvest"):
		var target: Node2D = _hovered_target if is_instance_valid(_hovered_target) else _find_interact_target()
		if target:
			_interact_with_target(target)
			get_viewport().set_input_as_handled()


func _find_interact_target() -> Node2D:
	if not is_instance_valid(_player):
		return null

	var mouse_pos: Vector2 = get_global_mouse_position()
	var candidates: Array[Node2D] = [bed_area, calendar_area, basement_area, exit_area]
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
	if target == bed_area:
		open_bed_menu()
	elif target == calendar_area:
		open_calendar()
	elif target == basement_area:
		request_basement()
	elif target == exit_area:
		request_exit()
	elif target is NPCBase:
		target.interact()


func open_bed_menu() -> void:
	if not DialogueManager or not DialogueManager.dialogue_box:
		save_at_bed()
		return
	if DialogueManager.is_active():
		return

	var actions: Array = []
	var save_act := NPCAction.new()
	save_act.display_name = "Rest & Save"
	save_act.action_id = "bed_save"
	actions.append(save_act)

	var time_active: bool = TimeManager != null and TimeManager.is_time_active()
	if time_active:
		var sleep_act := NPCAction.new()
		sleep_act.display_name = "Sleep Until Next Morning (6:00 AM)"
		sleep_act.action_id = "bed_sleep_day"
		actions.append(sleep_act)

		if TimeManager.current_day >= TimeManager.ELIAS_ARRIVAL_DAY:
			var season_act := NPCAction.new()
			season_act.display_name = "Dream Ahead -> Next Season"
			season_act.action_id = "bed_dream_season"
			actions.append(season_act)

			var elias_act := NPCAction.new()
			elias_act.display_name = "Dream Ahead -> Elias's Next Birthday"
			elias_act.action_id = "bed_dream_elias"
			actions.append(elias_act)

	var cancel_act := NPCAction.new()
	cancel_act.display_name = "Cancel"
	cancel_act.action_id = "bed_cancel"
	actions.append(cancel_act)

	var prompt_txt: String = "The bed is warm and inviting. How would you like to rest?"
	if ProgressionManager != null and not ProgressionManager.collected_tide_bottles.is_empty():
		var count: int = ProgressionManager.collected_tide_bottles.size()
		prompt_txt = (
			"A tide bottle shimmers softly on the nightstand (%d collected). " % count
			+ "How would you like to rest?"
		)

	_bed_menu_open = true
	DialogueManager.start_custom("Cozy Bed", null)
	if not DialogueManager.dialogue_finished.is_connected(_on_bed_dialogue_finished):
		DialogueManager.dialogue_finished.connect(_on_bed_dialogue_finished)
	DialogueManager.dialogue_box.show_actions(actions, prompt_txt)
	if not DialogueManager.dialogue_box.action_selected.is_connected(_on_bed_action_selected):
		DialogueManager.dialogue_box.action_selected.connect(
			_on_bed_action_selected,
			CONNECT_ONE_SHOT
		)


func _on_bed_action_selected(action_id: String) -> void:
	if not _bed_menu_open:
		return
	_bed_menu_open = false
	if DialogueManager and DialogueManager.is_active():
		DialogueManager.close_dialogue()

	match action_id:
		"bed_save":
			save_at_bed()
		"bed_sleep_day":
			save_at_bed()
			if TimeManager != null and TimeManager.is_time_active():
				TimeManager.advance_to_next_day()
				_spawn_feedback(
					"Good Morning! Day %d" % TimeManager.current_day,
					bed_area.global_position + Vector2(0.0, -52.0)
				)
		"bed_dream_season":
			save_at_bed()
			if TimeManager != null and TimeManager.is_time_active():
				TimeManager.advance_to_next_season()
				_spawn_feedback(
					"Dreamed Ahead: %s" % TimeManager.get_season_name(),
					bed_area.global_position + Vector2(0.0, -52.0)
				)
		"bed_dream_elias":
			save_at_bed()
			if TimeManager != null and TimeManager.is_time_active():
				TimeManager.advance_to_elias_birthday()
				var age_txt: String = (
					" (Age %d)" % ProgressionManager.get_elias_age_years()
					if ProgressionManager != null
					else ""
				)
				_spawn_feedback(
					"Elias's Birthday!%s" % age_txt,
					bed_area.global_position + Vector2(0.0, -52.0)
				)
		_:
			pass


func _on_bed_dialogue_finished() -> void:
	_bed_menu_open = false
	if DialogueManager and DialogueManager.dialogue_finished.is_connected(_on_bed_dialogue_finished):
		DialogueManager.dialogue_finished.disconnect(_on_bed_dialogue_finished)


func save_at_bed() -> bool:
	if GameState.current_world_id.is_empty():
		_spawn_feedback("No Active World", bed_area.global_position + Vector2(0.0, -34.0))
		bed_saved.emit(false)
		return false

	var saved: bool = SaveManager.save_game(GameState.current_world_id)
	if saved:
		_play_save_pulse()
		_spawn_feedback("Game Saved!", bed_area.global_position + Vector2(0.0, -34.0))
	else:
		_spawn_feedback("Save Failed", bed_area.global_position + Vector2(0.0, -34.0))

	bed_saved.emit(saved)
	return saved


func open_calendar() -> void:
	var panel: Control = _get_calendar_panel()
	if panel and panel.has_method("open"):
		panel.open()
		calendar_opened.emit()
	else:
		push_warning("CottageInterior: CalendarPanel not found in UI.")


func request_basement() -> void:
	if not _is_basement_unlocked():
		if not _play_hatch_dialogue("cottage_basement_note"):
			_spawn_feedback(
				"A folded note rests by the hatch: 'Come down in a couple of days.'",
				basement_area.global_position + Vector2(0.0, -36.0)
			)
		return

	var workshop_name: String = "%s's Workshop" % _get_tinkerer_display_name()
	_spawn_feedback(
		"Basement Hatch — %s" % workshop_name,
		basement_area.global_position + Vector2(0.0, -36.0)
	)
	basement_requested.emit()


func _play_hatch_dialogue(dialogue_id: String) -> bool:
	var path: String = "res://resources/dialogues/%s.tres" % dialogue_id
	if not ResourceLoader.exists(path):
		return false
	var res: DialogueResource = load(path) as DialogueResource
	if res == null or DialogueManager == null or DialogueManager.is_active():
		return false
	if DialogueManager.dialogue_box == null:
		return false
	DialogueManager.start_dialogue(res)
	return true


func request_exit() -> void:
	exit_requested.emit()


func _get_calendar_panel() -> Control:
	if not is_inside_tree():
		return null
	var panel: Control = get_tree().get_first_node_in_group("calendar_panel") as Control
	if panel:
		return panel
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	if ui_layer:
		return ui_layer.get_node_or_null("CalendarPanel") as Control
	return null


func _is_calendar_open() -> bool:
	var panel: Control = _get_calendar_panel()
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
	var sprite: Sprite2D = _get_target_sprite(target)
	if sprite:
		sprite.modulate = HOVER_HIGHLIGHT_MODULATE if shown else Color.WHITE
	var prompt: Control = target.get_node_or_null("InteractPrompt") as Control
	if prompt:
		if shown and prompt.has_method("show_prompt"):
			prompt.show_prompt()
		elif not shown and prompt.has_method("hide_prompt"):
			prompt.hide_prompt()


func _get_target_sprite(target: Node2D) -> Sprite2D:
	if target == bed_area:
		return bed_sprite
	if target == calendar_area:
		return calendar_sprite
	if target == basement_area:
		return hatch_sprite
	return null


func _clear_hover() -> void:
	_set_target_prompt(_hovered_target, false)
	_hovered_target = null


func _play_save_pulse() -> void:
	if not is_instance_valid(room_sprite) or not is_inside_tree():
		return
	if _save_pulse_tween:
		_save_pulse_tween.kill()
	room_sprite.modulate = Color(1.08, 1.05, 0.98, 1.0)
	_save_pulse_tween = create_tween()
	_save_pulse_tween.set_parallel(true)
	_save_pulse_tween.tween_property(room_sprite, "modulate", Color.WHITE, 0.35)
	if is_instance_valid(bed_sprite):
		bed_sprite.modulate = Color(1.18, 1.14, 1.0, 1.0)
		var rest_color: Color = HOVER_HIGHLIGHT_MODULATE if _hovered_target == bed_area else Color.WHITE
		_save_pulse_tween.tween_property(bed_sprite, "modulate", rest_color, 0.35)


func _spawn_feedback(message: String, world_pos: Vector2) -> void:
	if not is_inside_tree():
		return
	FloatingText.spawn(self, world_pos, message)
