extends NPCBase

const ARRIVAL_FLAG: String = "bucee_arrived"
const CAR_SALE_FLAG: String = "bucee_car_sold"
const BIRTHDAY_KEEPSAKE_ID: String = "refactor_patch"
const BIRTHDAY_DIALOGUE_PATH: String = "res://resources/dialogues/bucee_birthday.tres"
const CAR_SALE_DIALOGUE_ID: String = "bucee_car_sale_event"
const CAR_SALE_DIALOGUE_PATH: String = "res://resources/dialogues/bucee_car_sale_event.tres"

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


func is_bucee_birthday() -> bool:
	if TimeManager == null or not TimeManager.is_time_active():
		return false
	return TimeManager.is_spring() and TimeManager.current_day_of_month == 17


func can_claim_birthday_keepsake() -> bool:
	return (
		is_bucee_birthday()
		and ProgressionManager != null
		and not ProgressionManager.keepsakes_claimed.has("bucee")
	)


func should_play_car_sale_event() -> bool:
	return (
		GameState != null
		and GameState.get_flag(CAR_SALE_FLAG)
		and DialogueManager != null
		and not DialogueManager.has_shown(CAR_SALE_DIALOGUE_ID)
	)


func claim_birthday_keepsake() -> bool:
	if not can_claim_birthday_keepsake():
		return false
	if Inventory != null and Registries != null:
		var item: InventoryItem = Registries.get_item(BIRTHDAY_KEEPSAKE_ID)
		if item != null:
			if not Inventory.can_add_items({BIRTHDAY_KEEPSAKE_ID: 1}):
				push_warning("Bucee: Inventory full; deferring Refactor Patch keepsake.")
				return false
			Inventory.add_item(item, 1)
	if ProgressionManager != null:
		ProgressionManager.claim_keepsake("bucee", BIRTHDAY_KEEPSAKE_ID)
	var res: DialogueResource = load(BIRTHDAY_DIALOGUE_PATH) as DialogueResource
	if res and DialogueManager != null and DialogueManager.dialogue_box != null:
		_start_dialogue(res)
	return true


func _open_actions_menu() -> void:
	if not can_claim_birthday_keepsake():
		super._open_actions_menu()
		return
	_is_showing_actions = true
	if DialogueManager and not DialogueManager.dialogue_finished.is_connected(_on_dialogue_finished):
		DialogueManager.dialogue_finished.connect(_on_dialogue_finished)
	if DialogueManager == null or DialogueManager.dialogue_box == null:
		return
	var s_name: String = intro_dialogue.speaker_name if intro_dialogue else "Bucee"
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
		if _try_play_quest_dialogue():
			return
		if _get_offerable_quest() == null and can_claim_birthday_keepsake() and claim_birthday_keepsake():
			return
		if should_play_car_sale_event():
			var car_res: DialogueResource = load(CAR_SALE_DIALOGUE_PATH) as DialogueResource
			if car_res:
				_start_dialogue(car_res)
				return
		if greeting_dialogue:
			_start_dialogue(greeting_dialogue)
		else:
			_end_interaction()
		return
	super.handle_action(action_id)
