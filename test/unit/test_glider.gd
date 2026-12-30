extends GutTest

## Integration tests for Glider NPC: canonical 3-tuft intro reward & reload
## reconciliation, Q1-Q4 quest dialogue routing, and cottage schedule.

const WorldFixture = preload("res://test/helpers/world_fixture.gd")
const GLIDER_SCENE := preload("res://scenes/entities/npcs/glider.tscn")
const PLAYER_SCENE := preload("res://scenes/player/player.tscn")


class FakeDialogueBox:
	extends Control

	signal dialogue_completed
	signal line_started(index: int)
	signal choice_selected(choice: DialogueChoice)
	signal action_selected(action_id: String)

	var opened_resources: Array = []
	var custom_speakers: Array = []
	var action_lists: Array = []
	var action_prompts: Array = []

	func open(resource: DialogueResource, _reset: bool = true) -> void:
		opened_resources.append(resource)
		visible = true

	func open_custom(speaker: String, _portrait: Texture2D) -> void:
		custom_speakers.append(speaker)
		visible = true

	func close() -> void:
		visible = false

	func show_actions(actions: Array, prompt: String) -> void:
		action_lists.append(actions)
		action_prompts.append(prompt)

	func finish() -> void:
		dialogue_completed.emit()


var _fixture
var _system: PlantingSystem
var _tiles: TileMapLayer
var _glider
var _box: FakeDialogueBox
var _prev_scene: Node = null


func before_each() -> void:
	Inventory.reset()
	Registries.reset()
	GameState.reset_progress()
	DialogueManager.reset()
	QuestManager.reset()
	_prev_scene = get_tree().current_scene
	_fixture = WorldFixture.new()
	_fixture.setup(32)
	get_tree().root.add_child(_fixture)
	get_tree().current_scene = _fixture
	await get_tree().process_frame
	_system = _fixture.planting_system
	_tiles = _fixture.tile_map
	_fixture.place_player_at_tile(Vector2i(0, 0))
	_glider = GLIDER_SCENE.instantiate()
	_glider.global_position = _tiles.map_to_local(Vector2i(10, 10))
	_system.ysort_root.add_child(_glider)
	_box = FakeDialogueBox.new()
	add_child_autofree(_box)
	DialogueManager.register_dialogue_box(_box)
	await get_tree().process_frame
	await get_tree().process_frame


func after_each() -> void:
	if DialogueManager.is_active():
		DialogueManager.close_dialogue()
	DialogueManager.dialogue_box = null
	get_tree().current_scene = _prev_scene
	if is_instance_valid(_fixture):
		_fixture.queue_free()
	await get_tree().process_frame
	Inventory.reset()
	Registries.reset()
	QuestManager.reset()
	GameState.reset_progress()


func test_glider_ready_sets_home_position_and_prompt() -> void:
	assert_eq(_glider.global_position, _tiles.map_to_local(Vector2i(10, 10)))
	assert_eq(_glider.home_position, _glider.global_position)
	assert_not_null(_glider.interact_prompt)
	assert_false(_glider.interact_prompt.visible)
	assert_eq(_glider.actions.size(), 1)
	_glider.on_hover_enter()
	assert_true(_glider.interact_prompt.visible)
	_glider.on_hover_exit()
	assert_false(_glider.interact_prompt.visible)


func test_intro_interaction_gives_three_tufts_once_and_chains_into_q1() -> void:
	_glider.interact()
	assert_true(_glider.is_interacting)
	assert_true(DialogueManager.is_active())
	assert_eq(_box.opened_resources[0].dialogue_id, "glider_reveal")
	# Finishing intro grants 3 tufts, activates Q1, and chains directly into glider_q1_start.
	_box.finish()
	assert_eq(Inventory.count_item("dandelion_tuft"), 3)
	assert_true(GameState.get_flag("glider_intro_gift_given"))
	# Calling reconcile_intro_gift again must never duplicate tufts.
	assert_true(_glider.reconcile_intro_gift())
	assert_eq(Inventory.count_item("dandelion_tuft"), 3)
	assert_true(QuestManager.is_quest_active("quest_getting_started"))
	assert_true(_glider.is_interacting)
	assert_true(DialogueManager.is_active())
	assert_eq(_box.opened_resources[1].dialogue_id, "glider_q1_start")
	_box.finish()
	assert_false(DialogueManager.is_active())
	assert_false(_glider.is_interacting)


func test_arc1_quest_submissions_chain_seamlessly_into_next_quest() -> void:
	# Start with intro already done and Q1 active.
	DialogueManager.mark_shown("glider_reveal")
	GameState.set_flag("glider_intro_gift_given", true)
	QuestManager.unlock_quest("quest_getting_started")
	QuestManager.activate_quest("quest_getting_started")

	# Q1 -> Q2
	Inventory.add_item(Registries.get_item("dandelion_tuft"), 10)
	_glider._on_quest_submitted("quest_getting_started")
	assert_eq(_box.opened_resources[-1].dialogue_id, "glider_q1_complete")
	_box.finish()
	assert_true(QuestManager.is_quest_active("quest_shrooms_and_helpers"))
	assert_eq(_box.opened_resources[-1].dialogue_id, "glider_q2_start")
	assert_true(_glider.is_interacting)
	_box.finish()
	assert_false(_glider.is_interacting)

	# Q2 -> Q3
	assert_true(_system.plant_item_at(Vector2i(14, 10), "mushroom_house"))
	_glider._on_quest_submitted("quest_shrooms_and_helpers")
	assert_eq(_box.opened_resources[-1].dialogue_id, "glider_q2_complete")
	_box.finish()
	assert_true(QuestManager.is_quest_active("quest_trees_and_acorns"))
	assert_eq(_box.opened_resources[-1].dialogue_id, "glider_q3_start")
	_box.finish()
	assert_false(_glider.is_interacting)

	# Q3 -> Q4 (Mushroom Cottage)
	assert_true(_system.plant_item_at(Vector2i(16, 10), "barrel"))
	_glider._on_quest_submitted("quest_trees_and_acorns")
	assert_eq(_box.opened_resources[-1].dialogue_id, "glider_q3_complete")
	_box.finish()
	assert_true(QuestManager.is_quest_active("quest_mushroom_cottage"))
	assert_eq(_box.opened_resources[-1].dialogue_id, "glider_cottage_start")
	_box.finish()
	assert_false(_glider.is_interacting)

	# Q4 -> Q5 (The Processor)
	assert_true(_system.plant_item_at(Vector2i(10, 14), "cozy_cottage"))
	_glider._on_quest_submitted("quest_mushroom_cottage")
	assert_eq(_box.opened_resources[-1].dialogue_id, "glider_cottage_complete")
	_box.finish()
	assert_true(QuestManager.is_quest_active("quest_the_processor"))
	assert_eq(_box.opened_resources[-1].dialogue_id, "glider_q4_start")
	_box.finish()
	assert_false(_glider.is_interacting)

	# Q5 completes Arc 1 and does not chain into another Glider quest.
	assert_true(_system.plant_item_at(Vector2i(18, 10), "processor"))
	_glider._on_quest_submitted("quest_the_processor")
	assert_eq(_box.opened_resources[-1].dialogue_id, "glider_q4_complete")
	var count_before_finish: int = _box.opened_resources.size()
	_box.finish()
	assert_eq(_box.opened_resources.size(), count_before_finish)
	assert_false(_glider.is_interacting)


func test_mid_intro_save_reload_reconciles_three_tufts() -> void:
	# Simulate mid-dialogue save: glider_reveal was marked shown at start,
	# but dialogue_finished never fired before quit/reload.
	DialogueManager.mark_shown("glider_reveal")
	assert_false(GameState.get_flag("glider_intro_gift_given"))
	assert_eq(Inventory.count_item("dandelion_tuft"), 0)
	assert_true(_glider.reconcile_intro_gift())
	assert_eq(Inventory.count_item("dandelion_tuft"), 3)
	assert_true(GameState.get_flag("glider_intro_gift_given"))
	# Idempotent on repeat reconcile.
	assert_true(_glider.reconcile_intro_gift())
	assert_eq(Inventory.count_item("dandelion_tuft"), 3)


func test_offerable_quests_route_through_q1_to_q4_then_busy() -> void:
	assert_null(_glider._get_offerable_quest())
	DialogueManager.mark_shown("glider_reveal")
	DialogueManager.dialogue_finished.emit()
	assert_eq(_glider._get_offerable_quest().id, "quest_getting_started")
	QuestManager.activate_quest("quest_getting_started")
	Inventory.add_item(Registries.get_item("dandelion_tuft"), 10)
	assert_true(QuestManager.complete_quest("quest_getting_started"))

	assert_eq(_glider._get_offerable_quest().id, "quest_shrooms_and_helpers")
	QuestManager.activate_quest("quest_shrooms_and_helpers")
	assert_true(_system.plant_item_at(Vector2i(14, 10), "mushroom_house"))
	assert_true(QuestManager.complete_quest("quest_shrooms_and_helpers"))

	assert_eq(_glider._get_offerable_quest().id, "quest_trees_and_acorns")
	QuestManager.activate_quest("quest_trees_and_acorns")
	assert_true(_system.plant_item_at(Vector2i(16, 10), "barrel"))
	assert_true(QuestManager.complete_quest("quest_trees_and_acorns"))

	assert_eq(_glider._get_offerable_quest().id, "quest_mushroom_cottage")
	QuestManager.activate_quest("quest_mushroom_cottage")
	assert_true(_system.plant_item_at(Vector2i(10, 14), "cozy_cottage"))
	assert_true(QuestManager.complete_quest("quest_mushroom_cottage"))
	assert_true(GameState.get_flag("herbarium_unlocked"))

	assert_eq(_glider._get_offerable_quest().id, "quest_the_processor")
	assert_eq(_glider._get_quest_action().action_id, "quest_action")
	QuestManager.activate_quest("quest_the_processor")
	assert_true(_system.plant_item_at(Vector2i(18, 10), "processor"))
	assert_true(QuestManager.complete_quest("quest_the_processor"))
	assert_null(_glider._get_offerable_quest())
	# With all quests complete, Glider shows busy dialogue.
	_glider.interact()
	assert_eq(_box.opened_resources[0].dialogue_id, "glider_busy")
	_box.finish()


func test_active_quest_reaches_action_menu_directly_without_wait_dialogue() -> void:
	DialogueManager.mark_shown("glider_reveal")
	GameState.set_flag("glider_intro_gift_given", true)
	QuestManager.unlock_quest("quest_getting_started")
	QuestManager.activate_quest("quest_getting_started")
	# Active quest skips wait dialogue and opens the action menu directly
	# with Glider's greeting as the initial prompt and both Talk & Quest actions.
	_glider.interact()
	assert_eq(_box.opened_resources.size(), 0)
	assert_eq(_box.custom_speakers.size(), 1)
	assert_eq(_box.action_lists.size(), 1)
	assert_eq(_box.action_prompts[0], "Hello again, Sweetie! How can I help?")
	var has_talk_action: bool = false
	var has_quest_action: bool = false
	for act in _box.action_lists[0]:
		if act.action_id == "talk":
			has_talk_action = true
		if act.action_id == "quest_action":
			has_quest_action = true
	assert_true(has_talk_action, "Action menu must include the Talk option")
	assert_true(has_quest_action, "Action menu must include the Quest option while a quest is active")
	assert_true(_glider.is_interacting)
	# Selecting Talk plays the active quest start dialogue (no wait dialogue) and exits when finished.
	_glider._on_action_selected("talk")
	assert_eq(_box.opened_resources.size(), 1)
	assert_eq(_box.opened_resources[0].dialogue_id, "glider_q1_start")
	_box.finish()
	assert_false(_glider.is_interacting)
	assert_false(DialogueManager.is_active())
	assert_eq(_box.action_lists.size(), 1, "Talk should exit conversation rather than looping back to the menu")


func test_quest_action_opens_deposit_panel_for_active_quest() -> void:
	var panel_scene: PackedScene = load("res://ui/components/quest_deposit_panel.tscn")
	assert_not_null(panel_scene)
	var panel: Control = panel_scene.instantiate()
	add_child_autofree(panel)
	await get_tree().process_frame
	var quest := QuestManager.get_quest("quest_getting_started")
	assert_not_null(quest)
	QuestManager.unlock_quest(quest.id)
	QuestManager.activate_quest(quest.id)
	panel.setup(quest)
	assert_true(panel.is_open)
	assert_true(panel.complete_button.disabled)
	# Adding required items to inventory fills the row and enables Complete automatically.
	Inventory.add_item(Registries.get_item("dandelion_tuft"), 10)
	assert_false(panel.complete_button.disabled)
	panel.close()
	assert_false(panel.is_open)


func test_player_and_glider_do_not_collide_physically() -> void:
	var player_instance: CharacterBody2D = PLAYER_SCENE.instantiate() as CharacterBody2D
	add_child_autofree(player_instance)
	assert_eq(player_instance.collision_mask & _glider.collision_layer, 0, "Player should not collide with Glider")
	assert_eq(_glider.collision_mask & player_instance.collision_layer, 0, "Glider should not collide with Player")
	assert_ne(player_instance.collision_mask & 1, 0, "Player should still collide with world obstacles")
	assert_ne(_glider.collision_mask & 1, 0, "Glider should still collide with world obstacles")
	assert_ne(_glider.collision_layer & 2, 0, "Glider should stay on NPC interactable layer 2")


func test_glider_schedule_activates_when_cottage_built_and_cycles() -> void:
	assert_true(_glider.is_in_group("glider"))
	assert_eq(_glider.schedule_phase, _glider.SchedulePhase.NO_HOUSE)
	assert_false(_glider.is_scheduled_indoors())

	assert_true(_system.plant_item_at(Vector2i(14, 14), "cozy_cottage"))
	await get_tree().process_frame
	_glider._sync_cottage_schedule()
	assert_eq(_glider.schedule_phase, _glider.SchedulePhase.MORNING_MEADOW)
	assert_false(_glider.is_scheduled_indoors())

	watch_signals(_glider)
	_glider.advance_schedule_phase()
	assert_eq(_glider.schedule_phase, _glider.SchedulePhase.AFTERNOON_FORAGE)
	assert_signal_emitted_with_parameters(_glider, "schedule_phase_changed", [_glider.SchedulePhase.AFTERNOON_FORAGE])

	_glider.advance_schedule_phase()
	assert_eq(_glider.schedule_phase, _glider.SchedulePhase.EVENING_INDOORS)
	assert_true(_glider.is_scheduled_indoors())

	# Indoor wandering stays strictly inside Glider's indoor walk rect.
	var walk_rect := Rect2(36.0, -20.0, 126.0, 118.0)
	_glider.enter_interior(walk_rect, Vector2(102.0, 24.0))
	assert_true(_glider.is_indoors)
	for _i in range(10):
		var target: Vector2 = _glider.get_wander_target()
		assert_true(walk_rect.has_point(target), "Indoor wander target %s must stay in walk_rect" % target)
	var clamped: Vector2 = _glider.clamp_position(Vector2(500.0, 500.0))
	assert_eq(clamped, walk_rect.end)

	# Wraps back to morning and resets when cottage is removed.
	_glider.advance_schedule_phase()
	assert_eq(_glider.schedule_phase, _glider.SchedulePhase.MORNING_MEADOW)
	assert_true(_system.remove_object(Vector2i(14, 14)))
	await get_tree().process_frame
	_glider._sync_cottage_schedule()
	assert_eq(_glider.schedule_phase, _glider.SchedulePhase.NO_HOUSE)


func test_glider_avoids_obstacles_and_steers_around_walls() -> void:
	# Occupied building tiles are not walkable targets.
	assert_true(_system.plant_item_at(Vector2i(12, 10), "barrel"))
	assert_false(_glider.is_position_walkable(_tiles.map_to_local(Vector2i(12, 10))))
	assert_true(_glider.is_position_walkable(_tiles.map_to_local(Vector2i(15, 10))))

	# Place a solid wall directly east of Glider and verify steering deflects around it.
	var wall := StaticBody2D.new()
	wall.collision_layer = 1
	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(12, 40)
	col.shape = rect
	wall.add_child(col)
	wall.global_position = _glider.global_position + Vector2(18, -8)
	_fixture.add_child(wall)
	await get_tree().physics_frame
	await get_tree().physics_frame

	assert_false(_glider.is_position_walkable(wall.global_position))
	var steered: Vector2 = _glider.compute_steered_direction(Vector2.RIGHT)
	assert_ne(steered, Vector2.RIGHT, "Glider should steer around a wall directly ahead instead of walking straight into it")
	wall.queue_free()

	# Wander state recovers to idle cleanly when stuck past STUCK_TIMEOUT.
	var wander_state: NPCWanderState = _glider.state_machine.get_node_or_null("Wander") as NPCWanderState
	if wander_state:
		watch_signals(wander_state)
		wander_state.enter()
		wander_state._target = _glider.global_position + Vector2(200, 0)
		wander_state._repick_count = NPCWanderState.MAX_REPICKS
		wander_state._last_progress_pos = _glider.global_position
		wander_state._stuck_timer = NPCWanderState.STUCK_TIMEOUT
		wander_state._handle_blocked(_glider, Vector2.LEFT)
		assert_signal_emitted_with_parameters(wander_state, "transition_requested", [wander_state, "idle"])


func test_glider_avoids_walkthrough_plants_unless_trapped_and_never_enters_solid_placed() -> void:
	# Glider is at tile (10, 10). Place a walk-through dandelion directly east at (11, 10).
	assert_true(_system.plant_item_at(Vector2i(11, 10), "dandelion"))
	assert_false(_glider.is_trapped_by_placed_objects())
	var steered_around_plant: Vector2 = _glider.compute_steered_direction(Vector2.RIGHT)
	assert_ne(steered_around_plant, Vector2.RIGHT, "Should steer around placed dandelion when not trapped")
	assert_ne(steered_around_plant, Vector2.ZERO, "Should find a clear route around a single dandelion")

	# Surround Glider completely with walk-through dandelions (all 8 neighbors).
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var coords := Vector2i(10 + dx, 10 + dy)
			if not _system.is_tile_occupied(coords):
				assert_true(_system.plant_item_at(coords, "dandelion"))
	assert_true(_glider.is_trapped_by_placed_objects(), "Surrounded by plants should register as trapped")
	var escape_dir: Vector2 = _glider.compute_steered_direction(Vector2.RIGHT)
	assert_eq(escape_dir, Vector2.RIGHT, "Trapped Glider may step through walk-through plants to escape")

	# Replace ring with solid barrels -> even when trapped, Glider never walks into solid placed buildings.
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var coords := Vector2i(10 + dx, 10 + dy)
			_system.remove_object(coords)
	await get_tree().process_frame
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			assert_true(_system.plant_item_at(Vector2i(10 + dx, 10 + dy), "barrel"))
	await get_tree().physics_frame
	await get_tree().physics_frame
	assert_true(_glider.is_trapped_by_placed_objects())
	assert_eq(_glider.compute_steered_direction(Vector2.RIGHT), Vector2.ZERO, "Glider must never walk into solid placed buildings even when trapped")


func test_glider_walks_around_cottage_to_enter_front_door() -> void:
	assert_true(_system.plant_item_at(Vector2i(14, 14), "cozy_cottage"))
	await get_tree().process_frame
	_glider._sync_cottage_schedule()

	var cottage: CozyCottage = get_tree().get_first_node_in_group(CozyCottage.GROUP_PLAYER_HOME) as CozyCottage
	assert_not_null(cottage)
	var approach_pos: Vector2 = cottage.get_door_approach_position()

	# Place Glider directly behind (north of) the cottage so straight-line movement would hit the back wall.
	_glider.global_position = cottage.global_position + Vector2(0.0, -76.0)
	await get_tree().physics_frame

	watch_signals(_glider)
	_glider.set_schedule_phase(_glider.SchedulePhase.EVENING_INDOORS)
	_glider.begin_walk_to_door_enter(approach_pos)
	assert_eq(_glider.door_transit, _glider.DoorTransit.WALKING_TO_ENTER)

	var entered: bool = false
	for _step in range(360):
		_glider._physics_process(1.0 / 60.0)
		if _glider.door_transit == _glider.DoorTransit.NONE:
			entered = true
			break

	assert_true(entered, "Glider should route around the cottage and reach the front door")
	assert_signal_emitted(_glider, "door_entered_cottage")
	assert_lt(_glider.global_position.distance_to(approach_pos), _glider.DOOR_ARRIVAL_DISTANCE + 4.0)
	assert_eq(_glider.facing, "up")


func test_glider_enters_interior_walks_into_room_and_exits_through_door() -> void:
	assert_true(_system.plant_item_at(Vector2i(14, 14), "cozy_cottage"))
	await get_tree().process_frame
	_glider._sync_cottage_schedule()

	var cottage: CozyCottage = get_tree().get_first_node_in_group(CozyCottage.GROUP_PLAYER_HOME) as CozyCottage
	assert_not_null(cottage)

	var interior_scene: PackedScene = load("res://scenes/world/cottage_interior.tscn")
	var interior: CottageInterior = interior_scene.instantiate() as CottageInterior
	interior.position = Vector2(20000.0, 20000.0)
	_fixture.add_child(interior)
	await get_tree().physics_frame

	# Enter interior at the doormat; Glider should walk smoothly into the room rather than teleporting.
	var door_entry: Vector2 = interior.get_door_entry_position()
	var walk_rect: Rect2 = interior.get_glider_walk_rect_global()
	_glider.set_schedule_phase(_glider.SchedulePhase.EVENING_INDOORS)
	_glider.reparent(interior.ysort_root, false)
	_glider.enter_interior(walk_rect, door_entry)
	assert_true(_glider.is_indoors)
	assert_eq(_glider.global_position, door_entry)
	assert_eq(_glider.door_transit, _glider.DoorTransit.WALKING_INTO_ROOM)

	for _step in range(300):
		_glider._physics_process(1.0 / 60.0)
		if _glider.door_transit == _glider.DoorTransit.NONE:
			break
	assert_eq(_glider.door_transit, _glider.DoorTransit.NONE, "Glider should finish walking from the door into the room")
	assert_true(walk_rect.has_point(_glider.global_position), "Glider should arrive inside the indoor walk rect")

	# Schedule switches back to morning: is_indoors must remain true until Glider actually exits through the door.
	_glider.set_schedule_phase(_glider.SchedulePhase.MORNING_MEADOW)
	assert_true(_glider.is_indoors, "Changing schedule must not clear is_indoors before Glider walks out the door")

	watch_signals(_glider)
	_glider.begin_walk_to_door_exit(door_entry)
	assert_eq(_glider.door_transit, _glider.DoorTransit.WALKING_TO_EXIT)

	var exited: bool = false
	for _step in range(300):
		_glider._physics_process(1.0 / 60.0)
		if _glider.door_transit == _glider.DoorTransit.NONE:
			exited = true
			break

	assert_true(exited, "Glider should walk around interior furniture to reach the exit door")
	assert_signal_emitted(_glider, "door_exited_cottage")
	assert_lt(_glider.global_position.distance_to(door_entry), _glider.DOOR_ARRIVAL_DISTANCE + 4.0)

	# Exiting places Glider outside the front door and restores the exterior morning home_position.
	var exterior_door_pos: Vector2 = cottage.get_door_approach_position()
	_glider.reparent(_system.ysort_root, false)
	_glider.exit_interior(exterior_door_pos)
	assert_false(_glider.is_indoors)
	assert_eq(_glider.global_position, exterior_door_pos)
	assert_eq(_glider.home_position, cottage.get_door_position() + Vector2(0.0, 64.0))
	assert_eq(_glider.facing, "down")
	assert_true(_glider.is_position_walkable(exterior_door_pos), "Exterior door exit position should be clear of cottage collision")


func test_glider_cancel_door_transit_restores_state_machine() -> void:
	assert_true(_system.plant_item_at(Vector2i(14, 14), "cozy_cottage"))
	await get_tree().process_frame
	_glider._sync_cottage_schedule()

	var cottage: CozyCottage = get_tree().get_first_node_in_group(CozyCottage.GROUP_PLAYER_HOME) as CozyCottage
	_glider.begin_walk_to_door_enter(cottage.get_door_approach_position())
	assert_eq(_glider.door_transit, _glider.DoorTransit.WALKING_TO_ENTER)
	assert_false(_glider.state_machine.is_physics_processing())

	_glider.cancel_door_transit()
	assert_eq(_glider.door_transit, _glider.DoorTransit.NONE)
	assert_true(_glider.state_machine.is_physics_processing())


func test_glider_unavailable_on_sundays_and_fall_29_absence_day() -> void:
	TimeManager.unlock_time_system()

	# Day 1 = Monday (available).
	TimeManager.set_day(1)
	assert_true(_glider.is_available_now())
	assert_true(_glider.visible)
	assert_true(_glider.is_in_group("interactable"))

	# Day 7 = Sunday (unavailable).
	TimeManager.set_day(7)
	assert_false(_glider.is_available_now())
	assert_false(_glider.visible)
	assert_false(_glider.is_in_group("interactable"))
	assert_string_contains(_glider.get_schedule_label(), "Sunday")

	# Day 8 = Monday (returns).
	TimeManager.set_day(8)
	assert_true(_glider.is_available_now())
	assert_true(_glider.visible)
	assert_true(_glider.is_in_group("interactable"))

	# Day 46 = Fall 29 (Parents' 1-day absence: unavailable).
	TimeManager.set_day(46)
	assert_false(_glider.is_available_now())
	assert_false(_glider.visible)
	assert_false(_glider.is_in_group("interactable"))

	# Day 47 = Fall 30 (Friday: returns).
	TimeManager.set_day(47)
	assert_true(_glider.is_available_now())
	assert_true(_glider.visible)
