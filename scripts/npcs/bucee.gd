extends NPCBase

const ARRIVAL_FLAG: String = "bucee_arrived"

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
	if TimeManager and not TimeManager.day_started.is_connected(_on_day_started):
		TimeManager.day_started.connect(_on_day_started)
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


func _on_flag_changed(flag_name: String, _value: bool) -> void:
	if flag_name == ARRIVAL_FLAG:
		_sync_arrival_state()


func _on_world_loaded(_world_id: String) -> void:
	call_deferred("_sync_arrival_state")


func _on_day_started(_day: int, _season: int = 0, _dom: int = 0, _year: int = 0, _weekday: int = 0) -> void:
	_sync_arrival_state()


func _sync_arrival_state() -> void:
	var should_be_present: bool = is_arrived()
	_arrived = should_be_present
	visible = should_be_present
	set_process(should_be_present)
	set_physics_process(should_be_present)
	if _collision_shape:
		_collision_shape.disabled = not should_be_present
	if should_be_present:
		if not is_in_group("interactable"):
			add_to_group("interactable")
		update_animation(Vector2.ZERO)
		if state_machine and state_machine.current_state == null:
			state_machine._on_transition_requested(null, "idle")
	else:
		if interact_prompt:
			interact_prompt.hide_prompt()
		if is_in_group("interactable"):
			remove_from_group("interactable")


func interact() -> void:
	if is_interacting or not is_arrived():
		return

	if interact_prompt:
		interact_prompt.hide_prompt()

	is_interacting = true
	state_machine._on_transition_requested(state_machine.current_state, "talk")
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
