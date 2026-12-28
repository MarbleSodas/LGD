extends NPCBase

signal schedule_phase_changed(phase: int)

enum SchedulePhase {
	NO_HOUSE,
	MORNING_MEADOW,
	AFTERNOON_FORAGE,
	EVENING_INDOORS,
}

@export var busy_dialogue: DialogueResource = preload("res://resources/dialogues/glider_busy.tres")

const INTRO_GIFT_FLAG: String = "glider_intro_gift_given"
const INTRO_GIFT_ITEM_ID: String = "dandelion_tuft"
const INTRO_GIFT_COUNT: int = 3
const SCHEDULE_PHASE_DURATION: float = 45.0

var schedule_phase: SchedulePhase = SchedulePhase.NO_HOUSE
var _initial_home_position: Vector2 = Vector2.ZERO
var _schedule_timer: float = 0.0
var _cottage_ref: CozyCottage = null

func _ready() -> void:
	super._ready()
	add_to_group("glider")
	_initial_home_position = home_position
	# Runs after SaveManager.load_game() has restored dialogue & story flags.
	call_deferred("reconcile_intro_gift")
	call_deferred("_sync_cottage_schedule")

func _process(delta: float) -> void:
	_sync_cottage_schedule()
	if schedule_phase == SchedulePhase.NO_HOUSE or is_interacting:
		return
	_schedule_timer += delta
	if _schedule_timer >= SCHEDULE_PHASE_DURATION:
		advance_schedule_phase()

func _sync_cottage_schedule() -> void:
	if not is_inside_tree():
		return
	var cottage: CozyCottage = get_tree().get_first_node_in_group(CozyCottage.GROUP_PLAYER_HOME) as CozyCottage
	if is_instance_valid(cottage) and not cottage.is_queued_for_deletion():
		if _cottage_ref != cottage or schedule_phase == SchedulePhase.NO_HOUSE:
			on_cottage_built(cottage)
	elif schedule_phase != SchedulePhase.NO_HOUSE:
		on_cottage_removed()

func on_cottage_built(cottage: CozyCottage) -> void:
	_cottage_ref = cottage
	if schedule_phase == SchedulePhase.NO_HOUSE:
		set_schedule_phase(SchedulePhase.MORNING_MEADOW)

func on_cottage_removed() -> void:
	_cottage_ref = null
	set_schedule_phase(SchedulePhase.NO_HOUSE)

func advance_schedule_phase() -> void:
	match schedule_phase:
		SchedulePhase.MORNING_MEADOW:
			set_schedule_phase(SchedulePhase.AFTERNOON_FORAGE)
		SchedulePhase.AFTERNOON_FORAGE:
			set_schedule_phase(SchedulePhase.EVENING_INDOORS)
		SchedulePhase.EVENING_INDOORS:
			set_schedule_phase(SchedulePhase.MORNING_MEADOW)
		_:
			pass

func set_schedule_phase(new_phase: SchedulePhase) -> void:
	var changed: bool = schedule_phase != new_phase
	schedule_phase = new_phase
	_schedule_timer = 0.0

	match schedule_phase:
		SchedulePhase.NO_HOUSE:
			is_indoors = false
			indoor_walk_rect = Rect2()
			home_position = _initial_home_position
			wander_radius = 128.0
		SchedulePhase.MORNING_MEADOW:
			is_indoors = false
			indoor_walk_rect = Rect2()
			if is_instance_valid(_cottage_ref):
				home_position = _cottage_ref.get_door_position() + Vector2(0.0, 64.0)
			else:
				home_position = _initial_home_position
			wander_radius = 96.0
		SchedulePhase.AFTERNOON_FORAGE:
			is_indoors = false
			indoor_walk_rect = Rect2()
			if is_instance_valid(_cottage_ref):
				home_position = _cottage_ref.get_door_position() + Vector2(96.0, 80.0)
			else:
				home_position = _initial_home_position
			wander_radius = 160.0
		SchedulePhase.EVENING_INDOORS:
			wander_radius = 64.0

	if changed:
		schedule_phase_changed.emit(schedule_phase)

func is_scheduled_indoors() -> bool:
	return schedule_phase == SchedulePhase.EVENING_INDOORS

func get_schedule_label() -> String:
	match schedule_phase:
		SchedulePhase.MORNING_MEADOW:
			return SkeinManager.get_ui_text("UI_GLIDER_SCHED_MORNING", "Morning — Cottage Yard") if SkeinManager else "Morning — Cottage Yard"
		SchedulePhase.AFTERNOON_FORAGE:
			return SkeinManager.get_ui_text("UI_GLIDER_SCHED_AFTERNOON", "Afternoon — Meadow Forage") if SkeinManager else "Afternoon — Meadow Forage"
		SchedulePhase.EVENING_INDOORS:
			return SkeinManager.get_ui_text("UI_GLIDER_SCHED_EVENING", "Evening — Indoors at Cottage") if SkeinManager else "Evening — Indoors at Cottage"
		_:
			return SkeinManager.get_ui_text("UI_GLIDER_SCHED_HOME", "Home Meadow") if SkeinManager else "Home Meadow"

func enter_interior(walk_rect: Rect2, spawn_pos: Vector2) -> void:
	is_indoors = true
	indoor_walk_rect = walk_rect
	home_position = spawn_pos
	global_position = spawn_pos
	if nav_agent:
		nav_agent.target_position = spawn_pos

func exit_interior(exterior_pos: Vector2) -> void:
	is_indoors = false
	indoor_walk_rect = Rect2()
	global_position = exterior_pos
	if nav_agent:
		nav_agent.target_position = exterior_pos

func _has_available_quest() -> bool:
	return _get_offerable_quest() != null

func handle_action(action_id: String) -> void:
	if action_id == "talk":
		reconcile_intro_gift()
		if _try_play_quest_dialogue():
			return

		if not _has_available_quest() and busy_dialogue:
			_start_dialogue(busy_dialogue)
			return

		if greeting_dialogue:
			_start_dialogue(greeting_dialogue, true)
		elif intro_dialogue:
			_start_dialogue(intro_dialogue, true)
	else:
		super.handle_action(action_id)

func interact() -> void:
	var is_first_interaction: bool = false
	if intro_dialogue and not DialogueManager.has_shown(intro_dialogue.dialogue_id):
		is_first_interaction = true

	if is_first_interaction:
		super.interact()
		if not DialogueManager.dialogue_finished.is_connected(_on_intro_finished):
			DialogueManager.dialogue_finished.connect(_on_intro_finished, CONNECT_ONE_SHOT)
		return

	if is_interacting:
		return

	reconcile_intro_gift()

	if interact_prompt:
		interact_prompt.hide_prompt()

	is_interacting = true
	state_machine._on_transition_requested(state_machine.current_state, "talk")
	interaction_started.emit()

	var player: Node = get_tree().get_first_node_in_group("player")
	if player:
		_face_target(player.global_position)

	if not _has_available_quest():
		if busy_dialogue:
			_start_dialogue(busy_dialogue)
		elif greeting_dialogue:
			_start_dialogue(greeting_dialogue, true)
		else:
			_open_actions_menu()
	else:
		if _try_play_quest_dialogue():
			return

		if greeting_dialogue:
			_start_dialogue(greeting_dialogue, true)
		else:
			_open_actions_menu()

func _on_intro_finished() -> void:
	reconcile_intro_gift()

## Grants the canonical 3 Dandelion Tufts exactly once, even if the player saved
## or quit mid-intro after glider_reveal was already marked shown.
func reconcile_intro_gift() -> bool:
	if GameState == null or Inventory == null or Registries == null:
		return false
	if GameState.get_flag(INTRO_GIFT_FLAG):
		return true
	if intro_dialogue == null or not DialogueManager.has_shown(intro_dialogue.dialogue_id):
		return false

	var gift: Dictionary = {INTRO_GIFT_ITEM_ID: INTRO_GIFT_COUNT}
	if not Inventory.can_add_items(gift):
		push_warning("Glider: Inventory full; deferring intro Dandelion Tuft gift.")
		return false

	var tuft: InventoryItem = Registries.get_item(INTRO_GIFT_ITEM_ID)
	if tuft == null:
		push_error("Glider: Unknown intro gift item '%s'." % INTRO_GIFT_ITEM_ID)
		return false

	Inventory.add_item(tuft, INTRO_GIFT_COUNT)
	GameState.set_flag(INTRO_GIFT_FLAG, true)
	print("Glider gave %d Dandelion Tufts" % INTRO_GIFT_COUNT)
	return true
