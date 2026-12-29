extends NPCBase

const ARRIVAL_FLAG: String = "bucee_arrived"
const CAR_SALE_FLAG: String = "bucee_car_sold"

## Canonical GDD §2.2 schedule hours (always-daytime 6:00 AM - 6:00 PM).
const WEEKDAY_START_HOUR: int = 14 # 2:00 PM
const WEEKDAY_CAR_SALE_START_HOUR: int = 15 # 3:00 PM after Car Sale
const WEEKDAY_END_HOUR: int = 18 # 6:00 PM
const HOLIDAY_START_HOUR: int = 7 # 7:00 AM on Weekends / Holidays / Spring 17
const HOLIDAY_END_HOUR: int = 17 # 5:00 PM

@onready var _collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D

var _arrived: bool = false
var _store_ref: Node2D = null


func _ready() -> void:
	super._ready()
	add_to_group("bucee")
	if GameState:
		if not GameState.flag_changed.is_connected(_on_flag_changed):
			GameState.flag_changed.connect(_on_flag_changed)
		if not GameState.world_loaded.is_connected(_on_world_loaded):
			GameState.world_loaded.connect(_on_world_loaded)
	if TimeManager:
		if not TimeManager.day_started.is_connected(_on_day_started):
			TimeManager.day_started.connect(_on_day_started)
		if not TimeManager.hour_changed.is_connected(_on_hour_changed):
			TimeManager.hour_changed.connect(_on_hour_changed)
		if not TimeManager.time_system_unlocked.is_connected(_on_time_changed_state):
			TimeManager.time_system_unlocked.connect(_on_time_changed_state)
		if not TimeManager.time_state_loaded.is_connected(_on_time_changed_state):
			TimeManager.time_state_loaded.connect(_on_time_changed_state)
	call_deferred("_sync_arrival_state")


func _process(_delta: float) -> void:
	_sync_store_home()


func _sync_store_home() -> void:
	if not is_inside_tree() or not _arrived:
		return
	var store: Node2D = get_tree().get_first_node_in_group("bucees_store") as Node2D
	if is_instance_valid(store) and not store.is_queued_for_deletion():
		if _store_ref != store:
			_store_ref = store
			home_position = store.global_position + Vector2(0.0, 56.0)


func is_arrived() -> bool:
	return GameState != null and GameState.get_flag(ARRIVAL_FLAG)


## Returns true when Bucee has arrived and is on-schedule for the current day and hour.
## Weekdays: 2:00 PM - 6:00 PM (3:00 PM - 6:00 PM after Car Sale).
## Weekends / Holidays / Birthday (Spring 17): 7:00 AM - 5:00 PM.
## Absent on Fall 29 (Day 46).
func is_scheduled_present() -> bool:
	if not is_arrived():
		return false
	if TimeManager == null or not TimeManager.is_time_active():
		return true
	if TimeManager.is_parents_absence_day():
		return false
	var hour: int = TimeManager.get_hour()
	if TimeManager.is_bucee_holiday_hours():
		return hour >= HOLIDAY_START_HOUR and hour < HOLIDAY_END_HOUR
	var start_hour: int = (
		WEEKDAY_CAR_SALE_START_HOUR
		if (GameState != null and GameState.get_flag(CAR_SALE_FLAG))
		else WEEKDAY_START_HOUR
	)
	return hour >= start_hour and hour < WEEKDAY_END_HOUR


func is_available_now() -> bool:
	return is_scheduled_present()


func _on_flag_changed(flag_name: String, _value: bool) -> void:
	if flag_name == ARRIVAL_FLAG or flag_name == CAR_SALE_FLAG:
		_sync_arrival_state()


func _on_world_loaded(_world_id: String) -> void:
	call_deferred("_sync_arrival_state")


func _on_day_started(_day: int, _season: int = 0, _dom: int = 0, _year: int = 0, _weekday: int = 0) -> void:
	_sync_arrival_state()


func _on_hour_changed(_hour: int) -> void:
	_sync_arrival_state()


func _on_time_changed_state() -> void:
	_sync_arrival_state()


func _sync_arrival_state() -> void:
	var should_be_present: bool = is_scheduled_present()
	_arrived = should_be_present
	set_present(should_be_present, _collision_shape)
	if should_be_present and state_machine and state_machine.current_state == null:
		state_machine.transition_to("idle")


func interact() -> void:
	if is_interacting or not is_scheduled_present():
		return

	if interact_prompt:
		interact_prompt.hide_prompt()

	is_interacting = true
	state_machine.transition_to("talk")
	interaction_started.emit()

	var player: Node = get_tree().get_first_node_in_group("player")
	if player:
		_face_target(player.global_position)

	if intro_dialogue and not DialogueManager.has_shown(intro_dialogue.dialogue_id):
		_start_dialogue(intro_dialogue, true)
		return

	_open_actions_menu()


func handle_action(action_id: String) -> void:
	if action_id == "talk":
		if _try_play_quest_dialogue():
			return
		if greeting_dialogue:
			_start_dialogue(greeting_dialogue)
		else:
			_end_interaction()
		return
	super.handle_action(action_id)
