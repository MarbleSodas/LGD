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
@export var quest_chain: Array[QuestResource] = []
## If true, finishing intro_dialogue automatically activates and starts the
## first unlocked quest offered by this NPC.
@export var auto_chain_intro_to_quest: bool = false
@export var action_menu_prompt: String = "What would you like to do?"

var interact_prompt_scene = preload("res://ui/components/interact_prompt.tscn")
var interact_prompt: Control = null

@onready var state_machine: StateMachine = $StateMachine
@onready var nav_agent: NavigationAgent2D = $NavigationAgent2D
@onready var sprite: AnimatedSprite2D = $Sprite2D
@onready var wander_area: Area2D = $WanderArea

const TARGET_SAMPLE_ATTEMPTS: int = 14
const MIN_WANDER_DISTANCE: float = 24.0
const OBSTACLE_CLEARANCE_RADIUS: float = 12.0
const FEELER_LENGTH: float = 28.0
const OBSTACLE_COLLISION_MASK: int = 1

var home_position: Vector2
var is_indoors: bool = false
var indoor_walk_rect: Rect2 = Rect2()
var facing: String = "down"
var _last_steer_sign: float = 1.0
var is_interacting: bool = false
var is_hovered: bool = false
var _is_showing_actions: bool = false
var _is_switching_dialogue: bool = false
var _show_menu_after_dialogue: bool = false
var _chain_next_quest_after_dialogue: bool = false
var _quest_panel: Control = null
var _obstacle_shape: CircleShape2D = null
var _obstacle_query: PhysicsShapeQueryParameters2D = null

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

	var has_four_dir: bool = sprite.sprite_frames.has_animation(&"idle_left") and sprite.sprite_frames.has_animation(&"idle_right")
	var moving: bool = direction.length_squared() > 0.0001
	if moving:
		if absf(direction.x) > absf(direction.y):
			if has_four_dir:
				facing = "left" if direction.x < 0.0 else "right"
			else:
				facing = "side"
		elif direction.y < 0.0:
			facing = "up"
		else:
			facing = "down"

	var prefix: String = "walk" if moving else "idle"
	var animation_name := StringName("%s_%s" % [prefix, facing])
	if sprite.animation != animation_name or not sprite.is_playing():
		sprite.play(animation_name)

	if has_four_dir:
		sprite.flip_h = false
	elif facing == "side":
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
	state_machine.transition_to("talk")
	interaction_started.emit()

	var player = get_tree().get_first_node_in_group("player")
	if player:
		_face_target(player.global_position)

	# Determine interaction mode
	var use_intro = true
	if intro_dialogue and DialogueManager.has_shown(intro_dialogue.dialogue_id):
		use_intro = false

	if use_intro and intro_dialogue:
		_start_dialogue(intro_dialogue, false, auto_chain_intro_to_quest)
	else:
		_open_actions_menu()

## Override in subclasses that offer custom quest selection. By default,
## returns the first UNLOCKED or ACTIVE quest in quest_chain, falling back to quest.
func _get_offerable_quest() -> QuestResource:
	for q in quest_chain:
		if q == null:
			continue
		var state: int = QuestManager.get_quest_state(q.id)
		if state == QuestManager.QuestState.UNLOCKED or state == QuestManager.QuestState.ACTIVE:
			return q
	return quest

## Plays a quest's start_dialogue_id at most once (gated by
## DialogueManager.has_shown) so subsequent interactions always reach the action menu.
func _try_play_quest_dialogue() -> bool:
	var q: QuestResource = _get_offerable_quest()
	if q == null:
		return false

	var state: int = QuestManager.get_quest_state(q.id)
	if state == QuestManager.QuestState.UNLOCKED:
		QuestManager.activate_quest(q.id)
		if q.start_dialogue_id != "" and not DialogueManager.has_shown(q.start_dialogue_id):
			var start_res: DialogueResource = _load_dialogue_by_id(q.start_dialogue_id)
			if start_res:
				_start_dialogue(start_res)
				return true

	return false

func _load_dialogue_by_id(dialogue_id: String) -> DialogueResource:
	var d_path: String = "res://resources/dialogues/" + dialogue_id + ".tres"
	if not ResourceLoader.exists(d_path):
		push_error("NPCBase: Missing dialogue resource: " + d_path)
		return null
	var res: DialogueResource = load(d_path) as DialogueResource
	if res == null:
		push_error("NPCBase: Resource is not a DialogueResource: " + d_path)
	return res

func _get_quest_action() -> Resource:
	var offerable_quest: QuestResource = _get_offerable_quest()
	if offerable_quest == null:
		return null

	var state = QuestManager.get_quest_state(offerable_quest.id)
	if state == QuestManager.QuestState.LOCKED or state == QuestManager.QuestState.COMPLETED:
		return null

	if state == QuestManager.QuestState.UNLOCKED or state == QuestManager.QuestState.ACTIVE:
		var action = NPCAction.new()
		action.display_name = SkeinManager.get_ui_text("UI_NPC_QUEST_ACTION", "Quest") if SkeinManager else "Quest"
		action.action_id = "quest_action"
		return action

	return null

func _start_dialogue(
	dialogue: DialogueResource,
	show_menu_after: bool = false,
	chain_next_quest: bool = false
) -> void:
	if not DialogueManager.dialogue_finished.is_connected(_on_dialogue_finished):
		DialogueManager.dialogue_finished.connect(_on_dialogue_finished)

	_is_showing_actions = false
	_show_menu_after_dialogue = show_menu_after
	_chain_next_quest_after_dialogue = chain_next_quest

	if DialogueManager.is_active():
		_is_switching_dialogue = true
		DialogueManager.close_dialogue()
		_is_switching_dialogue = false

	DialogueManager.start_dialogue(dialogue)

func _face_target(target_pos: Vector2) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	var is_left: bool = target_pos.x < global_position.x
	if sprite.sprite_frames.has_animation(&"idle_left") and sprite.sprite_frames.has_animation(&"idle_right"):
		facing = "left" if is_left else "right"
		sprite.flip_h = false
		sprite.play(StringName("idle_%s" % facing))
	else:
		facing = "side"
		sprite.flip_h = is_left
		sprite.play("idle_side")

func _on_dialogue_finished() -> void:
	if not is_interacting or _is_switching_dialogue: return

	if _chain_next_quest_after_dialogue:
		_chain_next_quest_after_dialogue = false
		if _try_play_quest_dialogue():
			return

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

func _get_action_menu_prompt() -> String:
	if greeting_dialogue and not greeting_dialogue.entries.is_empty():
		var first_entry: DialogueEntry = greeting_dialogue.entries[0]
		if first_entry:
			var greeting_text: String = tr(first_entry.translation_key) if first_entry.translation_key != "" else first_entry.text
			if not greeting_text.is_empty():
				return greeting_text
	if not action_menu_prompt.is_empty() and action_menu_prompt != "What would you like to do?":
		return action_menu_prompt
	return SkeinManager.get_ui_text("UI_NPC_ACTION_PROMPT", action_menu_prompt) if SkeinManager else action_menu_prompt

func _show_actions_in_box(display_actions: Array) -> void:
	if DialogueManager.dialogue_box:
		var prompt_txt: String = _get_action_menu_prompt()
		DialogueManager.dialogue_box.show_actions(display_actions, prompt_txt)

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
		elif greeting_dialogue:
			s_name = greeting_dialogue.speaker_name
			s_portrait = greeting_dialogue.portrait

		DialogueManager.start_custom(s_name, s_portrait)

		var display_actions: Array = []
		for act in actions:
			if act is NPCAction and act.action_id == "talk" and SkeinManager:
				var localized_talk: NPCAction = act.duplicate()
				localized_talk.display_name = SkeinManager.get_ui_text("UI_NPC_TALK_ACTION", act.display_name)
				display_actions.append(localized_talk)
			else:
				display_actions.append(act)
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
	var block_reason: String = QuestManager.get_completion_block_reason(quest_id)
	if not QuestManager.complete_quest(quest_id):
		push_warning("NPCBase: Quest %s could not be completed (%s)." % [quest_id, block_reason])
		if is_instance_valid(_quest_panel) and _quest_panel.has_method("notify_completion_failed"):
			var inv_full_msg: String = (
				SkeinManager.get_ui_text("UI_QUEST_INVENTORY_FULL", "Make room in your inventory to claim rewards.")
				if SkeinManager
				else "Make room in your inventory to claim rewards."
			)
			var reqs_msg: String = (
				SkeinManager.get_ui_text("UI_QUEST_REQS_NOT_MET", "Requirements are not met yet.")
				if SkeinManager
				else "Requirements are not met yet."
			)
			var msg: String = inv_full_msg if block_reason == "inventory_full" else reqs_msg
			_quest_panel.notify_completion_failed(msg)
		return

	_close_quest_panel()
	_resume_interaction_for_dialogue()

	var should_chain: bool = completed_quest != null and completed_quest.auto_chain_next_quest
	if completed_quest and completed_quest.reward_dialogue_id != "":
		var res: DialogueResource = _load_dialogue_by_id(completed_quest.reward_dialogue_id)
		if res:
			_start_dialogue(res, false, should_chain)
			return

	if should_chain and _try_play_quest_dialogue():
		return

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
	_chain_next_quest_after_dialogue = false
	if interact_prompt:
		interact_prompt.hide_prompt()
	if state_machine and state_machine.current_state:
		state_machine.transition_to("talk")

func _end_interaction() -> void:
	is_interacting = false
	_is_showing_actions = false
	_chain_next_quest_after_dialogue = false
	if DialogueManager.dialogue_finished.is_connected(_on_dialogue_finished):
		DialogueManager.dialogue_finished.disconnect(_on_dialogue_finished)
	interaction_ended.emit()
	state_machine.transition_to("idle")

	if is_hovered and interact_prompt:
		interact_prompt.show_prompt()

func clamp_position(pos: Vector2) -> Vector2:
	if is_indoors and indoor_walk_rect.size != Vector2.ZERO:
		return Vector2(
			clampf(pos.x, indoor_walk_rect.position.x, indoor_walk_rect.end.x),
			clampf(pos.y, indoor_walk_rect.position.y, indoor_walk_rect.end.y)
		)
	return WorldBounds.clamp_npc_position(pos)

func _is_placed_object_walkthrough(obj: Node) -> bool:
	if not is_instance_valid(obj):
		return true
	var body: StaticBody2D = obj.get_node_or_null("StaticBody2D") as StaticBody2D
	if body == null:
		return true
	for child in body.get_children():
		if child is CollisionShape2D and not child.disabled:
			return false
		if child is CollisionPolygon2D and not child.disabled:
			return false
	return true

func set_present(
	present: bool, collision_shape: CollisionShape2D = null, enable_state_machine: bool = true
) -> void:
	visible = present
	set_process(present)
	set_physics_process(present)
	if collision_shape:
		collision_shape.disabled = not present
	if present:
		if not is_in_group("interactable"):
			add_to_group("interactable")
		if state_machine and enable_state_machine:
			state_machine.set_process(true)
			state_machine.set_physics_process(true)
		update_animation(Vector2.ZERO)
	else:
		if interact_prompt:
			interact_prompt.hide_prompt()
		if is_in_group("interactable"):
			remove_from_group("interactable")
		if state_machine:
			state_machine.set_process(false)
			state_machine.set_physics_process(false)


func _is_tile_blocked_by_placed_object(
	pos: Vector2, allow_walkthrough_placed: bool, planting_system: Node = null
) -> bool:
	if is_indoors or not is_inside_tree():
		return false
	var ps: Node = planting_system if planting_system != null else get_tree().get_first_node_in_group("planting_system")
	if not ps or not ps.tile_map:
		return false
	var tile_coords: Vector2i = ps.tile_map.local_to_map(pos)
	var obj: Node2D = ps.get_object_at(tile_coords)
	if obj == null:
		return false
	if allow_walkthrough_placed and _is_placed_object_walkthrough(obj):
		return false
	return true

## Returns true when `pos` is free of solid obstacles and (unless allowed) placed objects.
func is_position_walkable(pos: Vector2, allow_walkthrough_placed: bool = false) -> bool:
	if not is_inside_tree():
		return true

	if _is_tile_blocked_by_placed_object(pos, allow_walkthrough_placed):
		return false

	var world_2d: World2D = get_world_2d()
	if not world_2d:
		return true
	var space_state: PhysicsDirectSpaceState2D = world_2d.direct_space_state
	if not space_state:
		return true

	if _obstacle_shape == null:
		_obstacle_shape = CircleShape2D.new()
		_obstacle_shape.radius = OBSTACLE_CLEARANCE_RADIUS
	if _obstacle_query == null:
		_obstacle_query = PhysicsShapeQueryParameters2D.new()
		_obstacle_query.shape = _obstacle_shape
		_obstacle_query.collision_mask = OBSTACLE_COLLISION_MASK
		_obstacle_query.collide_with_bodies = true
		_obstacle_query.collide_with_areas = false
	_obstacle_query.transform = Transform2D(0.0, pos)
	_obstacle_query.exclude = [get_rid()]
	return space_state.intersect_shape(_obstacle_query, 1).is_empty()

## Returns true if a straight segment from `from_pos` to `to_pos` hits no solid obstacle
## and (unless `allow_walkthrough_placed` is true) crosses no player-placed objects.
func has_clear_path(from_pos: Vector2, to_pos: Vector2, allow_walkthrough_placed: bool = false) -> bool:
	if not is_inside_tree():
		return true
	var world_2d: World2D = get_world_2d()
	if world_2d and world_2d.direct_space_state:
		var query := PhysicsRayQueryParameters2D.create(from_pos, to_pos, OBSTACLE_COLLISION_MASK, [get_rid()])
		query.collide_with_bodies = true
		query.collide_with_areas = false
		if not world_2d.direct_space_state.intersect_ray(query).is_empty():
			return false

	if not is_indoors:
		var planting_system: Node = get_tree().get_first_node_in_group("planting_system")
		if planting_system and planting_system.tile_map:
			var start_tile: Vector2i = planting_system.tile_map.local_to_map(global_position)
			var dist: float = from_pos.distance_to(to_pos)
			var steps: int = maxi(1, int(ceil(dist / 16.0)))
			for i in range(1, steps + 1):
				var sample: Vector2 = from_pos.lerp(to_pos, float(i) / float(steps))
				var sample_tile: Vector2i = planting_system.tile_map.local_to_map(sample)
				if sample_tile == start_tile:
					continue
				if _is_tile_blocked_by_placed_object(sample, allow_walkthrough_placed, planting_system):
					return false

	return true

## Returns true when every surrounding escape direction is blocked unless Glider
## is permitted to step through walk-through placed objects (e.g. crops/flowers).
func is_trapped_by_placed_objects() -> bool:
	if is_indoors or not is_inside_tree():
		return false
	var origin: Vector2 = global_position + Vector2(0.0, -8.0)
	for i in range(8):
		var dir: Vector2 = Vector2.RIGHT.rotated(float(i) * PI * 0.25)
		var probe: Vector2 = global_position + dir * 32.0
		if is_position_walkable(probe, false) and has_clear_path(origin, origin + dir * FEELER_LENGTH, false):
			return false
	return true

func _find_steered_direction(base_dir: Vector2, allow_walkthrough_placed: bool, feeler_length: float = FEELER_LENGTH) -> Vector2:
	var origin: Vector2 = global_position + Vector2(0.0, -8.0)
	if has_clear_path(origin, origin + base_dir * feeler_length, allow_walkthrough_placed):
		return base_dir

	# Try progressively wider angles, favoring the previous turn side to prevent oscillation.
	var angles_deg: Array[float] = [30.0, 60.0, 90.0, 120.0, 150.0]
	for deg in angles_deg:
		for s in [_last_steer_sign, -_last_steer_sign]:
			var candidate: Vector2 = base_dir.rotated(deg_to_rad(deg * s))
			if has_clear_path(origin, origin + candidate * feeler_length, allow_walkthrough_placed):
				_last_steer_sign = s
				return candidate

	return Vector2.ZERO

## Steers `desired_dir` smoothly around nearby obstacles and player-placed objects.
## Only steps through walk-through placed objects if trapped with no clear way out.
func compute_steered_direction(desired_dir: Vector2, feeler_length: float = FEELER_LENGTH) -> Vector2:
	if desired_dir.length_squared() < 0.0001:
		return Vector2.ZERO
	var base_dir: Vector2 = desired_dir.normalized()
	if not is_inside_tree():
		return base_dir

	var strict_dir: Vector2 = _find_steered_direction(base_dir, false, feeler_length)
	if strict_dir != Vector2.ZERO:
		return strict_dir

	if is_trapped_by_placed_objects():
		return _find_steered_direction(base_dir, true, feeler_length)

	# Surrounded by solid obstacles: signal blocked so wander state can repick/idle.
	return Vector2.ZERO

func _sample_raw_wander_point() -> Vector2:
	if is_indoors and indoor_walk_rect.size != Vector2.ZERO:
		return Vector2(
			randf_range(indoor_walk_rect.position.x, indoor_walk_rect.end.x),
			randf_range(indoor_walk_rect.position.y, indoor_walk_rect.end.y)
		)

	var angle: float = randf() * PI * 2.0
	var dist: float = randf_range(MIN_WANDER_DISTANCE, maxf(MIN_WANDER_DISTANCE, wander_radius))
	return clamp_position(home_position + Vector2(cos(angle), sin(angle)) * dist)

func get_wander_target(avoid_normal: Vector2 = Vector2.ZERO) -> Vector2:
	var fallback_walkable: Vector2 = Vector2.INF
	var trapped: bool = is_trapped_by_placed_objects()

	for _attempt in range(TARGET_SAMPLE_ATTEMPTS):
		var candidate: Vector2 = _sample_raw_wander_point()
		if candidate.distance_to(global_position) < MIN_WANDER_DISTANCE * 0.5:
			continue
		if avoid_normal != Vector2.ZERO and (candidate - global_position).normalized().dot(avoid_normal) < 0.0:
			continue
		if not is_position_walkable(candidate, false):
			continue
		if has_clear_path(global_position + Vector2(0.0, -8.0), candidate + Vector2(0.0, -8.0), trapped):
			return candidate
		if fallback_walkable == Vector2.INF:
			fallback_walkable = candidate

	if fallback_walkable != Vector2.INF:
		return fallback_walkable

	# No walkable target found: stay calmly at current position.
	return global_position
