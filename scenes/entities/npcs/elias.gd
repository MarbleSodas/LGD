class_name EliasNPC
extends NPCBase

## Little brother Elias NPC.
## Appears at Elias's Playground once `elias_arrived` is set (Fall 30, Day 47+).
## Evolves visually with age, offers Protection Battler, Companion Chess (Age 6+),
## and grants the Paper Crown birthday keepsake on Fall 30 (Year 2+).

const ARRIVAL_FLAG: String = "elias_arrived"
const CHESS_UNLOCK_AGE: int = 6
const KEEPSAKE_ID: String = "paper_crown"
const KEEPSAKE_NPC_ID: String = "elias"

const SPRITE_BABY: Texture2D = preload("res://assets/placeholders/elias_baby_sprite.png")
const SPRITE_TODDLER: Texture2D = preload("res://assets/placeholders/elias_toddler_sprite.png")
const SPRITE_KID: Texture2D = preload("res://assets/placeholders/elias_kid_sprite.png")
const SPRITE_CHESS: Texture2D = preload("res://assets/placeholders/elias_chess_sprite.png")
const PORTRAIT: Texture2D = preload("res://assets/placeholders/elias_portrait.png")

const DIALOGUE_BABY_PATH: String = "res://resources/dialogues/elias_greeting_baby.tres"
const DIALOGUE_KID_PATH: String = "res://resources/dialogues/elias_greeting_kid.tres"
const DIALOGUE_CHESS_INTRO_PATH: String = "res://resources/dialogues/elias_chess_intro.tres"
const DIALOGUE_BIRTHDAY_PATH: String = "res://resources/dialogues/elias_birthday.tres"

const BATTLER_SCENE_PATH: String = "res://ui/components/protection_battler_panel.tscn"
const CHESS_SCENE_PATH: String = "res://ui/components/companion_chess_panel.tscn"

@onready var _collision_shape: CollisionShape2D = get_node_or_null("CollisionShape2D") as CollisionShape2D

var _current_stage: int = -1
var _open_chess_after_intro: bool = false


func _ready() -> void:
	super._ready()
	add_to_group("elias")
	if GameState:
		if not GameState.flag_changed.is_connected(_on_flag_changed):
			GameState.flag_changed.connect(_on_flag_changed)
		if not GameState.world_loaded.is_connected(_on_world_loaded):
			GameState.world_loaded.connect(_on_world_loaded)
	if TimeManager:
		if not TimeManager.day_started.is_connected(_on_day_started):
			TimeManager.day_started.connect(_on_day_started)
		if not TimeManager.time_state_loaded.is_connected(_on_time_state_loaded):
			TimeManager.time_state_loaded.connect(_on_time_state_loaded)
	if ProgressionManager and not ProgressionManager.elias_progressed.is_connected(_sync_age_sprite):
		ProgressionManager.elias_progressed.connect(_sync_age_sprite)
	call_deferred("_sync_arrival_state")


func is_arrived() -> bool:
	return GameState != null and GameState.get_flag(ARRIVAL_FLAG)


func get_elias_age() -> int:
	if ProgressionManager == null:
		return 0
	return maxi(0, ProgressionManager.get_elias_age_years())


func can_claim_birthday_gift() -> bool:
	if TimeManager == null or not TimeManager.is_time_active():
		return false
	if ProgressionManager == null:
		return false
	if ProgressionManager.keepsakes_claimed.has(KEEPSAKE_NPC_ID):
		return false
	return (
		TimeManager.current_year >= 2
		and TimeManager.is_fall()
		and TimeManager.current_day_of_month == 30
	)


func get_age_stage(age: int) -> int:
	if age <= 0:
		return 0
	if age <= 2:
		return 1
	if age <= 5:
		return 2
	return 3


func get_sprite_texture_for_age(age: int) -> Texture2D:
	match get_age_stage(age):
		0:
			return SPRITE_BABY
		1:
			return SPRITE_TODDLER
		2:
			return SPRITE_KID
		_:
			return SPRITE_CHESS


func _sync_arrival_state() -> void:
	var present: bool = is_arrived()
	set_present(present, _collision_shape)
	_sync_age_sprite()
	if present and state_machine and state_machine.current_state == null:
		state_machine.transition_to("idle")


func _sync_age_sprite() -> void:
	var stage: int = get_age_stage(get_elias_age())
	if stage == _current_stage and sprite != null and sprite.sprite_frames != null:
		return
	_current_stage = stage
	if sprite == null:
		return
	var tex: Texture2D = get_sprite_texture_for_age(get_elias_age())
	sprite.sprite_frames = _build_static_sprite_frames(tex)
	update_animation(Vector2.ZERO)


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


func _on_flag_changed(flag_name: String, _value: bool) -> void:
	if flag_name == ARRIVAL_FLAG:
		_sync_arrival_state()


func _on_world_loaded(_world_id: String) -> void:
	call_deferred("_sync_arrival_state")


func _on_day_started(_day: int, _season: int = 0, _dom: int = 0, _year: int = 0, _weekday: int = 0) -> void:
	_sync_arrival_state()


func _on_time_state_loaded() -> void:
	_sync_arrival_state()


func interact() -> void:
	if is_interacting or not is_arrived():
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

	_sync_age_sprite()
	_open_actions_menu()


func _open_actions_menu() -> void:
	_is_showing_actions = true
	if DialogueManager and not DialogueManager.dialogue_finished.is_connected(_on_dialogue_finished):
		DialogueManager.dialogue_finished.connect(_on_dialogue_finished)

	if DialogueManager == null or DialogueManager.dialogue_box == null:
		_end_interaction()
		return

	DialogueManager.start_custom("Elias", PORTRAIT)
	var display_actions: Array = [
		_make_action("talk", "Talk"),
		_make_action("protection_battler", "Protection Battler"),
		_make_action("companion_chess", "Companion Chess"),
	]
	if can_claim_birthday_gift():
		display_actions.append(_make_action("birthday_gift", "Birthday Gift"))
	_show_actions_in_box(display_actions)


func _get_action_menu_prompt() -> String:
	var age: int = get_elias_age()
	if age <= 0:
		return "Elias blinks up at you happily. (Age 0)"
	return "What would you like to do with Elias? (Age %d)" % age


func _make_action(action_id: String, display_name: String) -> NPCAction:
	var act := NPCAction.new()
	act.action_id = action_id
	act.display_name = display_name
	return act


func handle_action(action_id: String) -> void:
	match action_id:
		"talk":
			var path: String = DIALOGUE_BABY_PATH if get_elias_age() < 3 else DIALOGUE_KID_PATH
			var res: DialogueResource = load(path) as DialogueResource
			if res:
				_start_dialogue(res)
			else:
				_close_menu()
		"protection_battler":
			_close_menu()
			_open_panel_by_group("protection_battler_panel", BATTLER_SCENE_PATH)
		"companion_chess":
			var age: int = get_elias_age()
			if age < CHESS_UNLOCK_AGE:
				_show_inline_message(
					"elias_chess_locked",
					"Unlocks when Elias turns 6 (Age %d/6). Rest or Dream Ahead!" % age
				)
				return
			if DialogueManager and not DialogueManager.has_shown("elias_chess_intro"):
				var intro_res: DialogueResource = load(DIALOGUE_CHESS_INTRO_PATH) as DialogueResource
				if intro_res:
					_open_chess_after_intro = true
					_start_dialogue(intro_res)
					return
			_close_menu()
			_open_panel_by_group("companion_chess_panel", CHESS_SCENE_PATH)
		"birthday_gift":
			_grant_birthday_keepsake()
		_:
			super.handle_action(action_id)


func _on_dialogue_finished() -> void:
	var should_open_chess: bool = _open_chess_after_intro
	_open_chess_after_intro = false
	super._on_dialogue_finished()
	if should_open_chess:
		_open_panel_by_group("companion_chess_panel", CHESS_SCENE_PATH)


func _grant_birthday_keepsake() -> void:
	if not can_claim_birthday_gift():
		_close_menu()
		return
	if Inventory != null and Registries != null:
		var item: InventoryItem = Registries.get_item(KEEPSAKE_ID)
		if item != null:
			if not Inventory.can_add_items({KEEPSAKE_ID: 1}):
				_show_inline_message(
					"elias_gift_full",
					"Make room in your inventory for Elias's Paper Crown!"
				)
				return
			Inventory.add_item(item, 1)
	if ProgressionManager != null:
		ProgressionManager.claim_keepsake(KEEPSAKE_NPC_ID, KEEPSAKE_ID)
	var res: DialogueResource = load(DIALOGUE_BIRTHDAY_PATH) as DialogueResource
	if res:
		_start_dialogue(res)
	else:
		_close_menu()


func _show_inline_message(dialogue_id: String, text: String) -> void:
	var entry := DialogueEntry.new()
	entry.text = text
	var res := DialogueResource.new()
	res.dialogue_id = dialogue_id
	res.speaker_name = "Elias"
	res.portrait = PORTRAIT
	res.entries = Array([entry], TYPE_OBJECT, "Resource", DialogueEntry)
	_start_dialogue(res)


func _open_panel_by_group(group_name: String, scene_path: String) -> void:
	var panel: Node = get_tree().get_first_node_in_group(group_name)
	if panel == null:
		var packed: PackedScene = load(scene_path) as PackedScene
		if packed == null:
			push_warning("EliasNPC: Could not load panel scene '%s'." % scene_path)
			return
		panel = packed.instantiate()
		var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
		if ui_layer:
			ui_layer.add_child(panel)
		else:
			get_tree().root.add_child(panel)
	if panel.has_method("open"):
		panel.call("open")
