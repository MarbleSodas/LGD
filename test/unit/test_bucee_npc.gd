extends GutTest

const BUCEE_SCENE = preload("res://scenes/entities/npcs/bucee.tscn")
const BUCEE_FRAMES = preload("res://resources/animations/bucee_sprite_frames.tres")
const BUCEE_PORTRAIT = preload("res://resources/ui/bucee_portrait.tres")
const BUCEE_STORE_QUEST = preload("res://resources/quests/quest_bucees_store.tres")


func before_each() -> void:
	SaveManager.reset_game_state()


func after_each() -> void:
	SaveManager.reset_game_state()


func test_sprite_frames_have_all_four_direction_idle_and_walk_animations() -> void:
	for dir_name in ["down", "left", "right", "up"]:
		var idle_name := StringName("idle_" + dir_name)
		var walk_name := StringName("walk_" + dir_name)
		assert_true(BUCEE_FRAMES.has_animation(idle_name), "Missing %s" % idle_name)
		assert_eq(BUCEE_FRAMES.get_frame_count(idle_name), 4, "%s should have 4 frames" % idle_name)
		assert_true(BUCEE_FRAMES.has_animation(walk_name), "Missing %s" % walk_name)
		assert_eq(BUCEE_FRAMES.get_frame_count(walk_name), 8, "%s should have 8 frames" % walk_name)


func test_portrait_loads_at_64x64() -> void:
	assert_not_null(BUCEE_PORTRAIT)
	assert_eq(BUCEE_PORTRAIT.get_size(), Vector2(64, 64))


func test_bucee_hidden_before_arrival_flag_and_visible_after() -> void:
	var bucee = BUCEE_SCENE.instantiate()
	add_child_autofree(bucee)
	await get_tree().process_frame

	assert_false(bucee.visible, "Bucee should be hidden before bucee_arrived is set")
	assert_false(bucee.is_in_group("interactable"))

	GameState.set_flag("bucee_arrived", true)
	await get_tree().process_frame

	assert_true(bucee.visible, "Bucee should appear once bucee_arrived is true")
	assert_true(bucee.is_in_group("interactable"))
	assert_true(bucee.is_arrived())
	assert_true(bucee.is_physics_processing(), "Bucee should wander outside once arrived")
	assert_gt(bucee.wander_radius, 0.0)


func test_bucee_carries_trader_building_quest() -> void:
	assert_not_null(BUCEE_STORE_QUEST)
	assert_eq(BUCEE_STORE_QUEST.id, "quest_bucees_store")
	assert_eq(BUCEE_STORE_QUEST.npc_id, "bucee")
	assert_true(BUCEE_STORE_QUEST.required_buildings.has("bucees_store"))
	assert_true(BUCEE_STORE_QUEST.completion_flags.has("bucees_store_built"))

	var bucee = BUCEE_SCENE.instantiate()
	add_child_autofree(bucee)
	await get_tree().process_frame

	assert_eq(bucee.quest_chain.size(), 1)
	assert_eq(bucee.quest_chain[0].id, "quest_bucees_store")


func test_bucee_arrives_at_start_of_year_1_day_2_not_immediately_after_arc_1() -> void:
	var bucee = BUCEE_SCENE.instantiate()
	add_child_autofree(bucee)
	await get_tree().process_frame

	assert_false(bucee.visible)
	assert_false(GameState.get_flag("bucee_arrived"))

	# Completing Arc 1 unlocks the clock on Year 1 Day 1, but Bucee does not appear yet.
	QuestManager.quest_completed.emit(TimeManager.MAIN_ARC_FINAL_QUEST_ID)
	await get_tree().process_frame

	assert_true(TimeManager.is_time_active())
	assert_eq(TimeManager.current_year, 1)
	assert_eq(TimeManager.current_day, 1)
	assert_false(GameState.get_flag("bucee_arrived"))
	assert_false(GameState.get_flag("dads_notes_unlocked"))
	assert_false(bucee.visible, "Bucee should remain hidden on Year 1 Day 1 after Arc 1")
	assert_false(bucee.is_in_group("interactable"))

	# Advancing to the start of Year 1 Day 2 (6:00 AM) triggers Bucee's arrival.
	TimeManager.advance_to_next_day()
	await get_tree().process_frame

	assert_eq(TimeManager.current_year, 1)
	assert_eq(TimeManager.current_day, 2)
	assert_eq(TimeManager.get_formatted_time(), "6:00 AM")
	assert_true(GameState.get_flag("bucee_arrived"))
	assert_true(GameState.get_flag("dads_notes_unlocked"))
	assert_true(bucee.visible, "Bucee should appear at the start of Year 1 Day 2")
	assert_true(bucee.is_in_group("interactable"))
