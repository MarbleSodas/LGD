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

	# Advancing to the start of Year 1 Day 2 (Tuesday, 6:00 AM) sets bucee_arrived,
	# and Bucee appears once his weekday shift starts at 2:00 PM.
	TimeManager.advance_to_next_day()
	await get_tree().process_frame

	assert_eq(TimeManager.current_year, 1)
	assert_eq(TimeManager.current_day, 2)
	assert_eq(TimeManager.get_formatted_time(), "6:00 AM")
	assert_true(GameState.get_flag("bucee_arrived"))
	assert_true(GameState.get_flag("dads_notes_unlocked"))
	assert_false(bucee.visible, "Bucee is off-shift at 6:00 AM on a weekday")

	TimeManager.set_time_of_day(14, 0)
	await get_tree().process_frame
	assert_true(bucee.visible, "Bucee should appear at 2:00 PM on weekdays")
	assert_true(bucee.is_in_group("interactable"))


func test_bucee_schedule_hours_car_sale_weekends_and_absence_day() -> void:
	var bucee = BUCEE_SCENE.instantiate()
	add_child_autofree(bucee)
	await get_tree().process_frame

	TimeManager.unlock_time_system()
	# Day 2 = Tuesday (weekday, pre-Car Sale: 2:00 PM - 6:00 PM).
	TimeManager.set_day(2)
	TimeManager.set_time_of_day(13, 0)
	assert_false(bucee.visible, "Absent at 1:00 PM on pre-Car Sale weekday")
	TimeManager.set_time_of_day(14, 0)
	assert_true(bucee.visible, "Present at 2:00 PM on pre-Car Sale weekday")

	# Day 6 = Saturday (weekend: 7:00 AM - 5:00 PM).
	TimeManager.set_day(6)
	TimeManager.set_time_of_day(6, 0)
	assert_false(bucee.visible, "Absent at 6:00 AM on weekend")
	TimeManager.set_time_of_day(7, 0)
	assert_true(bucee.visible, "Present at 7:00 AM on weekend")
	TimeManager.set_time_of_day(16, 0)
	assert_true(bucee.visible, "Present at 4:00 PM on weekend")
	TimeManager.set_time_of_day(17, 0)
	assert_false(bucee.visible, "Absent at 5:00 PM on weekend")

	# Day 10 = Wednesday (Car Sale day: weekday hours shift to 3:00 PM - 6:00 PM).
	TimeManager.set_day(10)
	assert_true(GameState.get_flag("bucee_car_sold"))
	TimeManager.set_time_of_day(14, 0)
	assert_false(bucee.visible, "Absent at 2:00 PM on weekday after Car Sale")
	TimeManager.set_time_of_day(15, 0)
	assert_true(bucee.visible, "Present at 3:00 PM on weekday after Car Sale")

	# Day 46 = Fall 29 (Parents' 1-day absence: absent all day).
	TimeManager.set_day(46)
	TimeManager.set_time_of_day(15, 0)
	assert_false(bucee.visible, "Absent all day on Fall 29 (Day 46)")
	assert_false(bucee.is_in_group("interactable"))

	# Day 47 = Fall 30 (Hallow's Eve holiday: 7:00 AM - 5:00 PM).
	TimeManager.set_day(47)
	TimeManager.set_time_of_day(7, 0)
	assert_true(bucee.visible, "Present at 7:00 AM on Hallow's Eve holiday")
