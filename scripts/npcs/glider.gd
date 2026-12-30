extends NPCBase

signal schedule_phase_changed(phase: int)
signal door_entered_cottage
signal door_exited_cottage

enum SchedulePhase {
	NO_HOUSE,
	MORNING_MEADOW,
	AFTERNOON_FORAGE,
	EVENING_INDOORS,
}

enum DoorTransit {
	NONE,
	WALKING_TO_ENTER,
	WALKING_INTO_ROOM,
	WALKING_TO_EXIT,
}

@export var busy_dialogue: DialogueResource = preload("res://resources/dialogues/glider_busy.tres")

const INTRO_GIFT_FLAG: String = "glider_intro_gift_given"
const INTRO_GIFT_ITEM_ID: String = "dandelion_tuft"
const INTRO_GIFT_COUNT: int = 3
const BIRTHDAY_KEEPSAKE_ID: String = "nurses_thermos"
const FEEDING_PAUSE_DIALOGUE_PATH: String = "res://resources/dialogues/glider_feeding_pause.tres"
const RESURRECTION_NOTE_DIALOGUE_PATH: String = "res://resources/dialogues/resurrection_sunday_note.tres"
const BIRTHDAY_DIALOGUE_PATH: String = "res://resources/dialogues/glider_birthday.tres"
const SCHEDULE_PHASE_DURATION: float = 45.0
const DOOR_ARRIVAL_DISTANCE: float = 12.0
const WAYPOINT_ARRIVAL_DISTANCE: float = 16.0
const DOOR_STUCK_WAYPOINT_TIMEOUT: float = 1.5
const DOOR_STUCK_COMPLETE_TIMEOUT: float = 4.0
const DOOR_PROGRESS_DISTANCE: float = 6.0
const COTTAGE_CLEARANCE_MARGIN: float = 24.0

@onready var _collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D

var schedule_phase: SchedulePhase = SchedulePhase.NO_HOUSE
var door_transit: DoorTransit = DoorTransit.NONE
var _is_available: bool = true
var _door_target: Vector2 = Vector2.ZERO
var _door_waypoints: Array[Vector2] = []
var _door_stuck_timer: float = 0.0
var _door_last_progress_pos: Vector2 = Vector2.ZERO
var _initial_home_position: Vector2 = Vector2.ZERO
var _schedule_timer: float = 0.0
var _cottage_ref: CozyCottage = null

func _ready() -> void:
	super._ready()
	add_to_group("glider")
	_initial_home_position = home_position
	if TimeManager and not TimeManager.hour_changed.is_connected(_on_time_hour_changed):
		TimeManager.hour_changed.connect(_on_time_hour_changed)
	if TimeManager and not TimeManager.day_started.is_connected(_on_day_started):
		TimeManager.day_started.connect(_on_day_started)
	if TimeManager and not TimeManager.time_system_unlocked.is_connected(_on_time_unlocked):
		TimeManager.time_system_unlocked.connect(_on_time_unlocked)
	if TimeManager and not TimeManager.time_state_loaded.is_connected(_on_time_state_loaded):
		TimeManager.time_state_loaded.connect(_on_time_state_loaded)
	# Runs after SaveManager.load_game() has restored dialogue & story flags.
	call_deferred("reconcile_intro_gift")
	call_deferred("_sync_cottage_schedule")
	call_deferred("_sync_availability_state")

func _process(delta: float) -> void:
	_sync_cottage_schedule()
	if schedule_phase == SchedulePhase.NO_HOUSE or is_interacting:
		return
	# Once the time system is active, Glider's schedule follows the in-game clock.
	if TimeManager and TimeManager.is_time_active():
		_sync_schedule_to_time()
		return
	_schedule_timer += delta
	if _schedule_timer >= SCHEDULE_PHASE_DURATION:
		advance_schedule_phase()

func _on_time_hour_changed(_hour: int) -> void:
	_sync_availability_state()
	if _is_available and schedule_phase != SchedulePhase.NO_HOUSE and not is_interacting:
		_sync_schedule_to_time()

func _on_day_started(_day: int, _season: int = 0, _dom: int = 0, _year: int = 0, _weekday: int = 0) -> void:
	_sync_availability_state()
	if _is_available and schedule_phase != SchedulePhase.NO_HOUSE and not is_interacting:
		_sync_schedule_to_time()

func _on_time_unlocked() -> void:
	_sync_availability_state()
	if _is_available and schedule_phase != SchedulePhase.NO_HOUSE and not is_interacting:
		_sync_schedule_to_time()

func _on_time_state_loaded() -> void:
	_sync_availability_state()
	if _is_available and schedule_phase != SchedulePhase.NO_HOUSE and not is_interacting:
		_sync_schedule_to_time()

## Glider is available Mon-Sat (6:00 AM - 6:00 PM) and unavailable on Sundays and Fall 29 (Day 46).
func is_available_now() -> bool:
	if TimeManager == null or not TimeManager.is_time_active():
		return true
	if TimeManager.is_parents_absence_day():
		return false
	if TimeManager.is_sunday():
		return false
	return true

func _sync_availability_state() -> void:
	var should_be_present: bool = is_available_now()
	_is_available = should_be_present
	if not should_be_present:
		cancel_door_transit()
	set_present(should_be_present, _collision_shape, door_transit == DoorTransit.NONE)

func _sync_schedule_to_time() -> void:
	if not TimeManager or not TimeManager.is_time_active():
		return
	var h: int = TimeManager.get_hour()
	var target_phase: SchedulePhase = SchedulePhase.MORNING_MEADOW
	if h >= 17:
		target_phase = SchedulePhase.EVENING_INDOORS
	elif h >= 12:
		target_phase = SchedulePhase.AFTERNOON_FORAGE
	if schedule_phase != target_phase:
		set_schedule_phase(target_phase)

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

func _get_exterior_home_position() -> Vector2:
	match schedule_phase:
		SchedulePhase.MORNING_MEADOW:
			if is_instance_valid(_cottage_ref):
				return _cottage_ref.get_door_position() + Vector2(0.0, 64.0)
			return _initial_home_position
		SchedulePhase.AFTERNOON_FORAGE:
			if is_instance_valid(_cottage_ref):
				return _cottage_ref.get_door_position() + Vector2(96.0, 80.0)
			return _initial_home_position
		_:
			return _initial_home_position


func set_schedule_phase(new_phase: SchedulePhase) -> void:
	var changed: bool = schedule_phase != new_phase
	schedule_phase = new_phase
	_schedule_timer = 0.0

	match schedule_phase:
		SchedulePhase.NO_HOUSE:
			wander_radius = 128.0
		SchedulePhase.MORNING_MEADOW:
			wander_radius = 96.0
		SchedulePhase.AFTERNOON_FORAGE:
			wander_radius = 160.0
		SchedulePhase.EVENING_INDOORS:
			wander_radius = 64.0

	if not is_indoors and schedule_phase != SchedulePhase.EVENING_INDOORS:
		home_position = _get_exterior_home_position()

	if changed:
		schedule_phase_changed.emit(schedule_phase)

func is_scheduled_indoors() -> bool:
	return schedule_phase == SchedulePhase.EVENING_INDOORS

func get_schedule_label() -> String:
	if TimeManager and TimeManager.is_time_active():
		if TimeManager.is_parents_absence_day():
			return SkeinManager.get_ui_text("UI_GLIDER_SCHED_AWAY", "Away Today") if SkeinManager else "Away Today"
		if is_resurrection_sunday():
			return (
				SkeinManager.get_ui_text("UI_GLIDER_SCHED_RESURRECTION", "Resurrection Day (Celebratory Note)")
				if SkeinManager
				else "Resurrection Day (Celebratory Note)"
			)
		if TimeManager.is_sunday():
			return SkeinManager.get_ui_text("UI_GLIDER_SCHED_SUNDAY", "Unavailable (Sunday)") if SkeinManager else "Unavailable (Sunday)"
		if TimeManager.is_glider_feeding_pause():
			return (
				SkeinManager.get_ui_text("UI_GLIDER_SCHED_FEEDING", "Feeding Elias — Back Soon")
				if SkeinManager
				else "Feeding Elias — Back Soon"
			)
	match schedule_phase:
		SchedulePhase.MORNING_MEADOW:
			return SkeinManager.get_ui_text("UI_GLIDER_SCHED_MORNING", "Morning — Cottage Yard") if SkeinManager else "Morning — Cottage Yard"
		SchedulePhase.AFTERNOON_FORAGE:
			return SkeinManager.get_ui_text("UI_GLIDER_SCHED_AFTERNOON", "Afternoon — Meadow Forage") if SkeinManager else "Afternoon — Meadow Forage"
		SchedulePhase.EVENING_INDOORS:
			return SkeinManager.get_ui_text("UI_GLIDER_SCHED_EVENING", "Evening — Indoors at Cottage") if SkeinManager else "Evening — Indoors at Cottage"
		_:
			return SkeinManager.get_ui_text("UI_GLIDER_SCHED_HOME", "Home Meadow") if SkeinManager else "Home Meadow"

func _physics_process(delta: float) -> void:
	if door_transit == DoorTransit.NONE:
		return
	if is_interacting or (DialogueManager and DialogueManager.is_active()):
		velocity = Vector2.ZERO
		update_animation(Vector2.ZERO)
		return

	var current_target: Vector2 = _door_waypoints[0] if not _door_waypoints.is_empty() else _door_target
	var is_final_target: bool = _door_waypoints.size() <= 1
	var arrival_dist: float = DOOR_ARRIVAL_DISTANCE if is_final_target else WAYPOINT_ARRIVAL_DISTANCE
	var to_target: Vector2 = current_target - global_position

	if to_target.length() <= arrival_dist:
		if not is_final_target:
			_door_waypoints.remove_at(0)
			_door_stuck_timer = 0.0
			_door_last_progress_pos = global_position
			return
		_complete_door_transit()
		return

	var desired_dir: Vector2 = to_target.normalized()
	var feeler_len: float = FEELER_LENGTH
	if is_final_target:
		feeler_len = minf(FEELER_LENGTH, maxf(8.0, to_target.length() - 4.0))

	var move_dir: Vector2 = compute_steered_direction(desired_dir, feeler_len)
	if move_dir == Vector2.ZERO:
		move_dir = desired_dir

	velocity = move_dir * move_speed
	update_animation(move_dir)
	move_and_slide()

	if global_position.distance_to(_door_last_progress_pos) >= DOOR_PROGRESS_DISTANCE:
		_door_last_progress_pos = global_position
		_door_stuck_timer = 0.0
	else:
		_door_stuck_timer += delta
		if not is_final_target and _door_stuck_timer >= DOOR_STUCK_WAYPOINT_TIMEOUT:
			_door_waypoints.remove_at(0)
			_door_stuck_timer = 0.0
			_door_last_progress_pos = global_position
		elif is_final_target and _door_stuck_timer >= DOOR_STUCK_COMPLETE_TIMEOUT:
			_complete_door_transit()


func _complete_door_transit() -> void:
	var completed: DoorTransit = door_transit
	_clear_door_transit()
	velocity = Vector2.ZERO
	if completed == DoorTransit.WALKING_TO_ENTER:
		facing = "up"
		update_animation(Vector2.ZERO)
		door_entered_cottage.emit()
	elif completed == DoorTransit.WALKING_TO_EXIT:
		facing = "down"
		update_animation(Vector2.ZERO)
		door_exited_cottage.emit()
	else:
		update_animation(Vector2.ZERO)


func _start_door_transit(mode: DoorTransit, waypoints: Array[Vector2]) -> void:
	if waypoints.is_empty():
		return
	door_transit = mode
	_door_waypoints = waypoints
	_door_target = waypoints[waypoints.size() - 1]
	_door_stuck_timer = 0.0
	_door_last_progress_pos = global_position
	if state_machine:
		state_machine.set_physics_process(false)
		state_machine.set_process(false)


func begin_walk_to_door_enter(exterior_door_pos: Vector2) -> void:
	if is_indoors:
		return
	var waypoints: Array[Vector2] = []
	if is_instance_valid(_cottage_ref):
		var bounds: Rect2 = _cottage_ref.get_solid_bounds_global()
		var left_x: float = bounds.position.x - COTTAGE_CLEARANCE_MARGIN
		var right_x: float = bounds.end.x + COTTAGE_CLEARANCE_MARGIN
		var front_y: float = maxf(exterior_door_pos.y + 4.0, bounds.end.y + COTTAGE_CLEARANCE_MARGIN)
		if global_position.y < exterior_door_pos.y - 8.0 and global_position.x > left_x and global_position.x < right_x:
			var left_cost: float = absf(global_position.x - left_x) + absf(exterior_door_pos.x - left_x)
			var right_cost: float = absf(global_position.x - right_x) + absf(exterior_door_pos.x - right_x)
			var side_x: float = left_x if left_cost <= right_cost else right_x
			waypoints.append(Vector2(side_x, global_position.y))
			waypoints.append(Vector2(side_x, front_y))
	waypoints.append(exterior_door_pos)
	_start_door_transit(DoorTransit.WALKING_TO_ENTER, waypoints)


func begin_walk_to_door_exit(interior_door_pos: Vector2) -> void:
	if not is_indoors:
		return
	var waypoints: Array[Vector2] = []
	if global_position.y < interior_door_pos.y - 36.0 and absf(global_position.x - interior_door_pos.x) > 24.0:
		waypoints.append(Vector2(global_position.x, interior_door_pos.y - 24.0))
	waypoints.append(interior_door_pos)
	_start_door_transit(DoorTransit.WALKING_TO_EXIT, waypoints)


func cancel_door_transit() -> void:
	if door_transit != DoorTransit.NONE:
		_clear_door_transit()
		velocity = Vector2.ZERO
		update_animation(Vector2.ZERO)


func _clear_door_transit() -> void:
	door_transit = DoorTransit.NONE
	_door_target = Vector2.ZERO
	_door_waypoints.clear()
	_door_stuck_timer = 0.0
	if state_machine:
		state_machine.set_physics_process(true)
		state_machine.set_process(true)
		if not is_interacting and state_machine.current_state:
			state_machine.transition_to("idle")


func enter_interior(walk_rect: Rect2, spawn_pos: Vector2) -> void:
	_clear_door_transit()
	is_indoors = true
	indoor_walk_rect = walk_rect
	home_position = walk_rect.get_center()
	global_position = spawn_pos
	if nav_agent:
		nav_agent.target_position = home_position
	if walk_rect.size != Vector2.ZERO and not walk_rect.has_point(spawn_pos):
		var waypoints: Array[Vector2] = []
		if spawn_pos.y > walk_rect.end.y + 12.0 and absf(spawn_pos.x - home_position.x) > 24.0:
			waypoints.append(Vector2(home_position.x, spawn_pos.y - 24.0))
		waypoints.append(home_position)
		_start_door_transit(DoorTransit.WALKING_INTO_ROOM, waypoints)


func exit_interior(exterior_pos: Vector2) -> void:
	_clear_door_transit()
	is_indoors = false
	indoor_walk_rect = Rect2()
	home_position = _get_exterior_home_position()
	global_position = exterior_pos
	facing = "down"
	update_animation(Vector2.ZERO)
	if nav_agent:
		nav_agent.target_position = home_position

func _has_available_quest() -> bool:
	return _get_offerable_quest() != null

func _get_talk_dialogue() -> DialogueResource:
	var q: QuestResource = _get_offerable_quest()
	if q != null:
		if q.start_dialogue_id != "":
			var start_res: DialogueResource = _load_dialogue_by_id(q.start_dialogue_id)
			if start_res:
				return start_res
	if busy_dialogue:
		return busy_dialogue
	return intro_dialogue

func is_resurrection_sunday() -> bool:
	if TimeManager == null or not TimeManager.is_time_active():
		return false
	return (
		TimeManager.is_spring()
		and TimeManager.is_sunday()
		and TimeManager.current_day_of_month >= 8
		and TimeManager.current_day_of_month <= 14
	)


func is_glider_birthday() -> bool:
	if TimeManager == null or not TimeManager.is_time_active():
		return false
	return TimeManager.is_summer() and TimeManager.current_day_of_month == 15


func can_claim_birthday_keepsake() -> bool:
	return (
		is_glider_birthday()
		and ProgressionManager != null
		and not ProgressionManager.keepsakes_claimed.has("glider")
	)


func claim_birthday_keepsake() -> bool:
	if not can_claim_birthday_keepsake():
		return false
	if Inventory != null and Registries != null:
		var item: InventoryItem = Registries.get_item(BIRTHDAY_KEEPSAKE_ID)
		if item != null:
			if not Inventory.can_add_items({BIRTHDAY_KEEPSAKE_ID: 1}):
				push_warning("Glider: Inventory full; deferring Nurse's Thermos keepsake.")
				return false
			Inventory.add_item(item, 1)
	if ProgressionManager != null:
		ProgressionManager.claim_keepsake("glider", BIRTHDAY_KEEPSAKE_ID)
	var res: DialogueResource = load(BIRTHDAY_DIALOGUE_PATH) as DialogueResource
	if res and DialogueManager != null and DialogueManager.dialogue_box != null:
		_start_dialogue(res)
	return true


func try_inspect_resurrection_note() -> bool:
	if not is_resurrection_sunday():
		return false
	var res: DialogueResource = load(RESURRECTION_NOTE_DIALOGUE_PATH) as DialogueResource
	if res and DialogueManager != null:
		is_interacting = true
		_start_dialogue(res)
		return true
	return false


func _open_actions_menu() -> void:
	if not can_claim_birthday_keepsake():
		super._open_actions_menu()
		return
	_is_showing_actions = true
	if DialogueManager and not DialogueManager.dialogue_finished.is_connected(_on_dialogue_finished):
		DialogueManager.dialogue_finished.connect(_on_dialogue_finished)
	if DialogueManager == null or DialogueManager.dialogue_box == null:
		return
	var s_name: String = intro_dialogue.speaker_name if intro_dialogue else "Glider"
	var s_portrait: Texture2D = intro_dialogue.portrait if intro_dialogue else null
	DialogueManager.start_custom(s_name, s_portrait)
	var display_actions: Array = []
	for act in actions:
		if act is NPCAction and act.action_id == "talk" and SkeinManager:
			var localized_talk: NPCAction = act.duplicate()
			localized_talk.display_name = SkeinManager.get_ui_text("UI_NPC_TALK_ACTION", act.display_name)
			display_actions.append(localized_talk)
		else:
			display_actions.append(act)
	var bday_act := NPCAction.new()
	bday_act.action_id = "birthday_gift"
	bday_act.display_name = "Birthday Gift"
	display_actions.append(bday_act)
	var quest_action: Resource = _get_quest_action()
	if quest_action:
		display_actions.append(quest_action)
	_show_actions_in_box(display_actions)


func handle_action(action_id: String) -> void:
	if action_id == "birthday_gift":
		if not claim_birthday_keepsake():
			_close_menu()
		return
	if action_id == "talk":
		reconcile_intro_gift()
		if _try_play_quest_dialogue():
			return
		if _get_offerable_quest() == null and can_claim_birthday_keepsake() and claim_birthday_keepsake():
			return

		var talk_dialogue: DialogueResource = _get_talk_dialogue()
		if talk_dialogue:
			_start_dialogue(talk_dialogue)
		else:
			_close_menu()
	else:
		super.handle_action(action_id)

func interact() -> void:
	if not is_available_now():
		if is_resurrection_sunday():
			try_inspect_resurrection_note()
		return
	if TimeManager != null and TimeManager.is_glider_feeding_pause():
		if is_interacting:
			return
		is_interacting = true
		if state_machine:
			state_machine.transition_to("talk")
		interaction_started.emit()
		var p_node: Node = get_tree().get_first_node_in_group("player")
		if p_node:
			_face_target(p_node.global_position)
		var ui_parent: Node = get_tree().get_first_node_in_group("ui_layer")
		if ui_parent == null:
			ui_parent = get_parent()
		if ui_parent:
			FloatingText.spawn(
				ui_parent,
				global_position + Vector2(0.0, -48.0),
				"Glider is feeding Elias — back in a few minutes!"
			)
		var pause_res: DialogueResource = load(FEEDING_PAUSE_DIALOGUE_PATH) as DialogueResource
		if pause_res and DialogueManager != null:
			_start_dialogue(pause_res)
		else:
			_end_interaction()
		return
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
	state_machine.transition_to("talk")
	interaction_started.emit()

	var player: Node = get_tree().get_first_node_in_group("player")
	if player:
		_face_target(player.global_position)

	if not _has_available_quest():
		if busy_dialogue:
			_start_dialogue(busy_dialogue)
		else:
			_open_actions_menu()
	else:
		if _try_play_quest_dialogue():
			return

		_open_actions_menu()

func _on_dialogue_finished() -> void:
	if is_interacting and not _is_switching_dialogue:
		reconcile_intro_gift()
	super._on_dialogue_finished()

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
