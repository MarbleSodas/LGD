class_name NPCBase
extends CharacterBody2D

signal interaction_started
signal interaction_ended

@export var move_speed: float = 60.0
@export var wander_radius: float = 128.0
@export var intro_dialogue: DialogueResource
@export var greeting_dialogue: DialogueResource # Optional short greeting for repeat interactions
@export var actions: Array[Resource] = [] # NPCAction resources
@export var quest: QuestResource
@export var action_menu_prompt: String = "What would you like to do?"

var interact_prompt_scene = preload("res://ui/components/interact_prompt.tscn")
var interact_prompt: Control = null

@onready var state_machine: StateMachine = $StateMachine
@onready var nav_agent: NavigationAgent2D = $NavigationAgent2D
@onready var sprite: AnimatedSprite2D = $Sprite2D
@onready var wander_area: Area2D = $WanderArea

var home_position: Vector2
var facing: String = "down"
var is_interacting: bool = false
var is_hovered: bool = false
var _is_showing_actions: bool = false
var _is_switching_dialogue: bool = false
var _show_menu_after_dialogue: bool = false
var _quest_panel: Control = null

func _ready() -> void:
	home_position = global_position

	# Configure nav agent
	nav_agent.path_desired_distance = 10.0
	nav_agent.target_desired_distance = 10.0
	nav_agent.avoidance_enabled = true

	# Setup Interact Prompt
	interact_prompt = interact_prompt_scene.instantiate()
	add_child(interact_prompt)
	interact_prompt.position = Vector2(0, 24) # Position below the NPC
	interact_prompt.visible = false
	# Ensure it renders on top
	interact_prompt.z_index = 10

	update_animation(Vector2.ZERO)

func update_animation(direction: Vector2) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return

	var moving: bool = direction.length_squared() > 0.0001
	if moving:
		if absf(direction.x) > absf(direction.y):
			facing = "side"
		elif direction.y < 0.0:
			facing = "up"
		else:
			facing = "down"

	var prefix: String = "walk" if moving else "idle"
	var animation_name := StringName("%s_%s" % [prefix, facing])
	if sprite.animation != animation_name:
		sprite.play(animation_name)

	# The side row faces right, so flip it when moving left.
	if facing == "side":
		if direction.x != 0.0:
			sprite.flip_h = direction.x < 0.0
	else:
		sprite.flip_h = false

func on_hover_enter() -> void:
	is_hovered = true
	if interact_prompt and not is_interacting:
		interact_prompt.show_prompt()

func on_hover_exit() -> void:
	is_hovered = false
	if interact_prompt:
		interact_prompt.hide_prompt()

func interact() -> void:
	if is_interacting: return

	if interact_prompt:
		interact_prompt.hide_prompt()

	is_interacting = true
	state_machine._on_transition_requested(state_machine.current_state, "talk")
	interaction_started.emit()

	var player = get_tree().get_first_node_in_group("player")
	if player:
		_face_target(player.global_position)

	# Determine interaction mode
	var use_intro = true
	if intro_dialogue and DialogueManager.has_shown(intro_dialogue.dialogue_id):
		use_intro = false

	if use_intro and intro_dialogue:
		_start_dialogue(intro_dialogue)
	elif greeting_dialogue:
		_start_dialogue(greeting_dialogue, true)
	else:
		_open_actions_menu()

## Override in subclasses that offer a chain of quests. The resolved quest is
## the one shown in the action menu and opened in the deposit panel.
func _get_offerable_quest() -> QuestResource:
	return quest

func _get_quest_action() -> Resource:
	var offerable_quest: QuestResource = _get_offerable_quest()
	if offerable_quest == null:
		return null

	var state = QuestManager.get_quest_state(offerable_quest.id)
	if state == QuestManager.QuestState.LOCKED or state == QuestManager.QuestState.COMPLETED:
		return null

	if state == QuestManager.QuestState.UNLOCKED or state == QuestManager.QuestState.ACTIVE:
		var action = NPCAction.new()
		action.display_name = "Quest"
		action.action_id = "quest_action"
		return action

	return null

func _start_dialogue(dialogue: DialogueResource, show_menu_after: bool = false) -> void:
	if not DialogueManager.dialogue_finished.is_connected(_on_dialogue_finished):
		DialogueManager.dialogue_finished.connect(_on_dialogue_finished)

	_is_showing_actions = false
	_show_menu_after_dialogue = show_menu_after

	if DialogueManager.is_active():
		_is_switching_dialogue = true
		DialogueManager.close_dialogue()
		_is_switching_dialogue = false

	DialogueManager.start_dialogue(dialogue)

func _face_target(target_pos: Vector2) -> void:
	facing = "side"
	sprite.flip_h = target_pos.x < global_position.x
	if sprite.sprite_frames != null:
		sprite.play("idle_side")

func _on_dialogue_finished() -> void:
	if not is_interacting or _is_switching_dialogue: return

	if _show_menu_after_dialogue:
		_show_menu_after_dialogue = false
		_open_actions_menu()
		return

	if _is_showing_actions:
		# If we were showing actions and the dialogue box closed, we are done
		_end_interaction()
		return

	# Dialogue ended, always end interaction unless specific logic dictates otherwise
	# (User requested to exit instead of returning to action menu)
	_end_interaction()

func _show_actions_in_box(display_actions: Array) -> void:
	if DialogueManager.dialogue_box:
		DialogueManager.dialogue_box.show_actions(display_actions, action_menu_prompt)

		# We need to listen for selection OR close
		if not DialogueManager.dialogue_box.action_selected.is_connected(_on_action_selected):
			DialogueManager.dialogue_box.action_selected.connect(_on_action_selected, CONNECT_ONE_SHOT)

func _open_actions_menu() -> void:
	_is_showing_actions = true
	if not DialogueManager.dialogue_finished.is_connected(_on_dialogue_finished):
		DialogueManager.dialogue_finished.connect(_on_dialogue_finished)

	if DialogueManager.dialogue_box:
		var s_name = "???"
		var s_portrait = null
		if intro_dialogue:
			s_name = intro_dialogue.speaker_name
			s_portrait = intro_dialogue.portrait

		DialogueManager.start_custom(s_name, s_portrait)

		var display_actions = actions.duplicate()
		var quest_action = _get_quest_action()
		if quest_action:
			display_actions.append(quest_action)

		_show_actions_in_box(display_actions)

func _on_action_selected(action_id: String) -> void:
	handle_action(action_id)

func handle_action(action_id: String) -> void:
	# Override in child or use for base quest system
	print("Action: ", action_id)

	if action_id == "quest_action":
		_handle_quest_action()
		return

	# Default behavior: Close menu after action
	if action_id == "leave" or action_id == "close":
		_close_menu()
	else:
		# If action triggers more dialogue, the child class handles it
		pass

func _handle_quest_action() -> void:
	var offerable_quest: QuestResource = _get_offerable_quest()
	if offerable_quest == null:
		push_warning("NPCBase: Quest action selected but no offerable quest exists.")
		_end_interaction()
		return

	var state: int = QuestManager.get_quest_state(offerable_quest.id)
	if state == QuestManager.QuestState.UNLOCKED:
		QuestManager.activate_quest(offerable_quest.id)
		state = QuestManager.get_quest_state(offerable_quest.id)

	if state != QuestManager.QuestState.ACTIVE:
		push_warning("NPCBase: Quest %s is not active (state %d)." % [offerable_quest.id, state])
		_end_interaction()
		return

	_close_menu()

	var panel_scene: PackedScene = load("res://ui/components/quest_deposit_panel.tscn")
	if panel_scene == null:
		push_error("NPCBase: Could not load quest deposit panel scene.")
		_end_interaction()
		return

	_quest_panel = panel_scene.instantiate()
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	if ui_layer:
		ui_layer.add_child(_quest_panel)
	else:
		push_warning("NPCBase: UI layer not found; adding quest panel to the scene root.")
		get_tree().root.add_child(_quest_panel)

	_quest_panel.quest_submitted.connect(_on_quest_submitted)
	_quest_panel.panel_closed.connect(_on_quest_panel_closed)
	_quest_panel.setup(offerable_quest)

func _close_menu() -> void:
	if DialogueManager.is_active():
		DialogueManager.close_dialogue()
	else:
		_end_interaction()

func _on_quest_submitted(quest_id: String) -> void:
	# The completed quest ID owns the reward dialogue, never the NPC's export.
	var completed_quest: QuestResource = QuestManager.get_quest(quest_id)
	if not QuestManager.complete_quest(quest_id):
		push_warning("NPCBase: Quest %s could not be completed." % quest_id)
		if is_instance_valid(_quest_panel) and _quest_panel.has_method("notify_completion_failed"):
			_quest_panel.notify_completion_failed("Requirements are not met yet.")
		return

	_close_quest_panel()
	_resume_interaction_for_dialogue()

	if completed_quest and completed_quest.reward_dialogue_id != "":
		var d_path: String = "res://resources/dialogues/" + completed_quest.reward_dialogue_id + ".tres"
		if ResourceLoader.exists(d_path):
			var res: DialogueResource = load(d_path) as DialogueResource
			if res:
				_start_dialogue(res)
			else:
				push_error("NPCBase: Reward dialogue is not a DialogueResource: " + d_path)
				_end_interaction()
		else:
			push_error("NPCBase: Missing reward dialogue: " + d_path)
			_end_interaction()
	else:
		_end_interaction()

func _on_quest_panel_closed() -> void:
	if is_instance_valid(_quest_panel):
		_quest_panel.queue_free()
	_quest_panel = null

func _close_quest_panel() -> void:
	var panel: Control = _quest_panel
	_quest_panel = null
	if not is_instance_valid(panel):
		return
	if panel.has_method("close") and panel.get("is_open"):
		panel.call("close")
	panel.queue_free()

## The action menu closes the interaction before the panel opens. Restore the
## talk state so the reward dialogue can finish through the normal path.
func _resume_interaction_for_dialogue() -> void:
	is_interacting = true
	_is_showing_actions = false
	_show_menu_after_dialogue = false
	if interact_prompt:
		interact_prompt.hide_prompt()
	if state_machine and state_machine.current_state:
		state_machine._on_transition_requested(state_machine.current_state, "talk")

func _end_interaction() -> void:
	is_interacting = false
	_is_showing_actions = false
	if DialogueManager.dialogue_finished.is_connected(_on_dialogue_finished):
		DialogueManager.dialogue_finished.disconnect(_on_dialogue_finished)
	interaction_ended.emit()
	state_machine._on_transition_requested(state_machine.current_state, "idle")

	if is_hovered and interact_prompt:
		interact_prompt.show_prompt()

func get_wander_target() -> Vector2:
	# Random point in circle
	if not wander_area:
		var fallback := home_position + Vector2(randf_range(-wander_radius, wander_radius), randf_range(-wander_radius, wander_radius))
		return WorldBounds.clamp_npc_position(fallback)

	# If Area2D used, pick random point in bounds
	# Simplified: just use radius around home for now as per plan
	var angle = randf() * PI * 2
	var dist = randf() * wander_radius
	return WorldBounds.clamp_npc_position(home_position + Vector2(cos(angle), sin(angle)) * dist)
