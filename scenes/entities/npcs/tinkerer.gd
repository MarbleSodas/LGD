extends NPCBase

## The Tinkerer (basement workshop NPC).
## Name remains "The Tinkerer" until Hot Air Balloon research reveals it.

const TINKERER_PORTRAIT: Texture2D = preload("res://assets/placeholders/tinkerer_portrait.png")
const INTRO_DIALOGUE: DialogueResource = preload("res://resources/dialogues/tinkerer_intro.tres")
const GREETING_DIALOGUE: DialogueResource = preload("res://resources/dialogues/tinkerer_greeting.tres")
const GHOST_MODULATE: Color = Color(0.92, 0.96, 1.0, 0.82)
const GHOST_FLOAT_AMPLITUDE: float = 3.0
const GHOST_FLOAT_SPEED: float = 1.6

var _base_sprite_y: float = -24.0
var _ghost_time: float = 0.0


func _ready() -> void:
	add_to_group("tinkerer")
	is_indoors = true
	wander_radius = 0.0
	if intro_dialogue == null:
		intro_dialogue = INTRO_DIALOGUE
	if greeting_dialogue == null:
		greeting_dialogue = GREETING_DIALOGUE
	super._ready()
	if sprite:
		_base_sprite_y = sprite.position.y
		sprite.modulate = GHOST_MODULATE
	set_process(true)
	if GameState and not GameState.flag_changed.is_connected(_on_flag_changed):
		GameState.flag_changed.connect(_on_flag_changed)


func _process(delta: float) -> void:
	if sprite == null:
		return
	_ghost_time += delta
	sprite.position.y = _base_sprite_y + sin(_ghost_time * GHOST_FLOAT_SPEED) * GHOST_FLOAT_AMPLITUDE
	var alpha_pulse: float = GHOST_MODULATE.a + sin(_ghost_time * 1.1) * 0.04
	sprite.modulate = Color(GHOST_MODULATE.r, GHOST_MODULATE.g, GHOST_MODULATE.b, alpha_pulse)


func get_display_name() -> String:
	if ProgressionManager != null:
		return ProgressionManager.get_tinkerer_display_name()
	if GameState != null and GameState.get_flag("tinkerer_name_revealed"):
		return "Kevin"
	return "The Tinkerer"


func _on_flag_changed(flag_name: String, _value: bool) -> void:
	if flag_name == "tinkerer_name_revealed" and interact_prompt:
		interact_prompt.set_text("[E] %s" % get_display_name())


func interact() -> void:
	if is_interacting:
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

	if intro_dialogue and not DialogueManager.has_shown(intro_dialogue.dialogue_id):
		_start_dialogue(intro_dialogue, true)
		return

	_open_actions_menu()


func _open_actions_menu() -> void:
	_is_showing_actions = true
	if not DialogueManager.dialogue_finished.is_connected(_on_dialogue_finished):
		DialogueManager.dialogue_finished.connect(_on_dialogue_finished)

	if not DialogueManager.dialogue_box:
		open_workshop()
		_end_interaction()
		return

	DialogueManager.start_custom(get_display_name(), TINKERER_PORTRAIT)

	var display_actions: Array = []
	var workshop_act := NPCAction.new()
	workshop_act.display_name = "Open Workshop"
	workshop_act.action_id = "workshop"
	display_actions.append(workshop_act)

	var talk_act := NPCAction.new()
	talk_act.display_name = "Talk"
	talk_act.action_id = "talk"
	display_actions.append(talk_act)

	var quest_action: Resource = _get_quest_action()
	if quest_action:
		display_actions.append(quest_action)

	var leave_act := NPCAction.new()
	leave_act.display_name = "Leave"
	leave_act.action_id = "leave"
	display_actions.append(leave_act)

	_show_actions_in_box(display_actions)


func handle_action(action_id: String) -> void:
	match action_id:
		"workshop":
			_close_menu()
			open_workshop()
		"talk":
			if _try_play_quest_dialogue():
				return
			if greeting_dialogue:
				_start_dialogue(greeting_dialogue, false)
			else:
				_end_interaction()
		"leave", "close":
			_close_menu()
		_:
			super.handle_action(action_id)


func open_workshop() -> void:
	if not is_inside_tree():
		return
	var panel: Control = get_tree().get_first_node_in_group("tinkerer_workshop_panel") as Control
	if panel and panel.has_method("open"):
		panel.open()
		return
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	if ui_layer:
		var fallback: Control = ui_layer.get_node_or_null("TinkererWorkshopPanel") as Control
		if fallback and fallback.has_method("open"):
			fallback.open()
			return
	push_warning("Tinkerer: TinkererWorkshopPanel not found in UI.")
