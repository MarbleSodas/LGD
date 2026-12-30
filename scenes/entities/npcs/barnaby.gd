class_name BarnabyNPC
extends NPCBase

## Barnaby, representative of The Mouse Union.
## Appears once `mouse_union_started` is set (5+ Mushroom Mouse Huts).
## Offers `quest_mouse_union`; completing it grants Mouse Hats/Scarves,
## activates the permanent rest bonus, and unlocks cosmetic mode toggling.

const START_FLAG: String = "mouse_union_started"
const QUEST_ID: String = "quest_mouse_union"
const COMPLETE_FLAG: String = "mouse_union_complete"

const SPRITE_TEX: Texture2D = preload("res://assets/placeholders/barnaby_sprite.png")
const PORTRAIT: Texture2D = preload("res://assets/placeholders/barnaby_portrait.png")
const INTRO_DIALOGUE_PATH: String = "res://resources/dialogues/barnaby_intro.tres"
const COMPLETE_DIALOGUE_PATH: String = "res://resources/dialogues/barnaby_complete.tres"

const COSMETIC_MODES: Array[String] = ["none", "hat", "scarf"]
const COSMETIC_LABELS: Dictionary = {
	"none": "None",
	"hat": "Hat",
	"scarf": "Scarf",
}

@onready var _collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D


func _ready() -> void:
	super._ready()
	add_to_group("barnaby")
	if sprite != null:
		sprite.sprite_frames = _build_static_sprite_frames(SPRITE_TEX)
		update_animation(Vector2.ZERO)
	if GameState:
		if not GameState.flag_changed.is_connected(_on_flag_changed):
			GameState.flag_changed.connect(_on_flag_changed)
		if not GameState.world_loaded.is_connected(_on_world_loaded):
			GameState.world_loaded.connect(_on_world_loaded)
	if QuestManager and not QuestManager.quest_completed.is_connected(_on_quest_completed):
		QuestManager.quest_completed.connect(_on_quest_completed)
	call_deferred("_sync_presence")


func _build_static_sprite_frames(tex: Texture2D) -> SpriteFrames:
	var frames := SpriteFrames.new()
	for anim_name in [
		&"idle_down", &"idle_up", &"idle_left", &"idle_right",
		&"walk_down", &"walk_up", &"walk_left", &"walk_right",
	]:
		if not frames.has_animation(anim_name):
			frames.add_animation(anim_name)
		frames.set_animation_loop(anim_name, true)
		frames.set_animation_speed(anim_name, 1.0)
		frames.add_frame(anim_name, tex)
	return frames


func is_started() -> bool:
	return GameState != null and GameState.get_flag(START_FLAG)


func is_union_complete() -> bool:
	if GameState != null and GameState.get_flag(COMPLETE_FLAG):
		return true
	return QuestManager != null and QuestManager.is_quest_completed(QUEST_ID)


func _sync_presence() -> void:
	var present: bool = is_started()
	set_present(present, _collision_shape)
	if is_union_complete():
		_apply_union_bonus()
	if present and state_machine and state_machine.current_state == null:
		state_machine.transition_to("idle")


func _apply_union_bonus() -> void:
	if ProgressionManager != null and not ProgressionManager.mouse_union_rest_bonus:
		ProgressionManager.mouse_union_rest_bonus = true
		ProgressionManager.progression_changed.emit()


func _on_flag_changed(flag_name: String, _value: bool) -> void:
	if flag_name == START_FLAG or flag_name == COMPLETE_FLAG:
		_sync_presence()


func _on_world_loaded(_world_id: String) -> void:
	call_deferred("_sync_presence")


func _on_quest_completed(completed_id: String) -> void:
	if completed_id == QUEST_ID:
		_apply_union_bonus()


func interact() -> void:
	if is_interacting or not is_started():
		return
	if interact_prompt:
		interact_prompt.hide_prompt()
	is_interacting = true
	if state_machine:
		state_machine.transition_to("talk")
	interaction_started.emit()

	var player: Node = get_tree().get_first_node_in_group("player")
	if player:
		_face_target(player.global_position)

	if intro_dialogue and DialogueManager and not DialogueManager.has_shown(intro_dialogue.dialogue_id):
		_start_dialogue(intro_dialogue, true)
		return

	_open_actions_menu()


func _open_actions_menu() -> void:
	_is_showing_actions = true
	if DialogueManager and not DialogueManager.dialogue_finished.is_connected(_on_dialogue_finished):
		DialogueManager.dialogue_finished.connect(_on_dialogue_finished)

	if DialogueManager == null or DialogueManager.dialogue_box == null:
		_end_interaction()
		return

	DialogueManager.start_custom("Barnaby", PORTRAIT)
	var display_actions: Array = [_make_action("talk", "Talk")]
	var quest_action: Resource = _get_quest_action()
	if quest_action:
		display_actions.append(quest_action)
	if is_union_complete():
		var mode: String = get_cosmetic_mode()
		var label: String = str(COSMETIC_LABELS.get(mode, "None"))
		display_actions.append(_make_action("cycle_cosmetic", "Helper Style: %s" % label))
	_show_actions_in_box(display_actions)


func _get_action_menu_prompt() -> String:
	if is_union_complete():
		return "The Mouse Union is thriving! Rest bonus active."
	return "Barnaby adjusts his tiny spectacles."


func _make_action(action_id: String, display_name: String) -> NPCAction:
	var act := NPCAction.new()
	act.action_id = action_id
	act.display_name = display_name
	return act


func get_cosmetic_mode() -> String:
	if ProgressionManager == null:
		return "none"
	return ProgressionManager.mouse_cosmetic_mode


func cycle_cosmetic_mode() -> String:
	if ProgressionManager == null:
		return "none"
	var idx: int = COSMETIC_MODES.find(ProgressionManager.mouse_cosmetic_mode)
	var next_mode: String = COSMETIC_MODES[(idx + 1) % COSMETIC_MODES.size()]
	ProgressionManager.mouse_cosmetic_mode = next_mode
	ProgressionManager.progression_changed.emit()
	return next_mode


func handle_action(action_id: String) -> void:
	match action_id:
		"talk":
			if _try_play_quest_dialogue():
				return
			if is_union_complete():
				var comp_res: DialogueResource = load(COMPLETE_DIALOGUE_PATH) as DialogueResource
				if comp_res:
					_start_dialogue(comp_res)
				else:
					_close_menu()
			else:
				var intro_res: DialogueResource = load(INTRO_DIALOGUE_PATH) as DialogueResource
				if intro_res:
					_start_dialogue(intro_res)
				else:
					_close_menu()
		"cycle_cosmetic":
			var new_mode: String = cycle_cosmetic_mode()
			var label: String = str(COSMETIC_LABELS.get(new_mode, "None"))
			var ui_parent: Node = get_tree().get_first_node_in_group("ui_layer")
			if ui_parent == null:
				ui_parent = get_parent()
			if ui_parent:
				FloatingText.spawn(ui_parent, global_position + Vector2(0.0, -48.0), "Mouse Helpers: %s" % label)
			_close_menu()
		_:
			super.handle_action(action_id)
