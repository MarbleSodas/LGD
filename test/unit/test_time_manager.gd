extends GutTest

## Unit & integration tests for TimeManager, calendar events, ClockHUD,
## CalendarPanel, main-arc gating, and SaveManager persistence.

const CLOCK_HUD_SCENE := preload("res://ui/components/clock_hud.tscn")
const CALENDAR_PANEL_SCENE := preload("res://ui/components/calendar_panel.tscn")

var _created_worlds: Array[String] = []


func _track(world_id: String) -> String:
	if world_id != "":
		_created_worlds.append(world_id)
	return world_id


func before_each() -> void:
	_created_worlds.clear()
	SaveManager.reset_game_state()
	GameState.clear_current_world()
	await get_tree().process_frame


func after_each() -> void:
	for world_id in _created_worlds:
		if DirAccess.dir_exists_absolute(SaveManager.SAVE_DIR + world_id):
			SaveManager.delete_world(world_id)
	_created_worlds.clear()
	SaveManager.reset_game_state()
	GameState.clear_current_world()
	await get_tree().process_frame


func test_time_is_frozen_and_clock_hidden_before_main_arc_complete() -> void:
	assert_false(TimeManager.is_time_active())
	assert_eq(TimeManager.current_day, 1)
	assert_eq(TimeManager.current_year, 1)
	assert_eq(TimeManager.current_season, TimeManager.Season.SUMMER)
	assert_eq(TimeManager.current_day_of_month, 15)
	assert_eq(TimeManager.current_weekday, TimeManager.Weekday.MONDAY)
	assert_eq(TimeManager.get_formatted_time(), "6:00 AM")

	# Attempting to advance time before unlock has no effect.
	TimeManager.advance_real_seconds(600.0)
	TimeManager.advance_game_minutes(120.0)
	TimeManager.advance_to_next_day()
	assert_eq(TimeManager.current_day, 1)
	assert_eq(TimeManager.get_formatted_time(), "6:00 AM")

	# ClockHUD stays hidden before unlock.
	var hud: ClockHUD = CLOCK_HUD_SCENE.instantiate() as ClockHUD
	add_child_autofree(hud)
	await get_tree().process_frame
	assert_false(hud.visible)


func test_completing_main_arc_unlocks_time_and_reveals_clock() -> void:
	var hud: ClockHUD = CLOCK_HUD_SCENE.instantiate() as ClockHUD
	add_child_autofree(hud)
	await get_tree().process_frame
	assert_false(hud.visible)

	watch_signals(TimeManager)
	# Completing quest_the_processor finishes Arc 1 and unlocks the time system.
	QuestManager.quest_completed.emit(TimeManager.MAIN_ARC_FINAL_QUEST_ID)
	await get_tree().process_frame

	assert_true(TimeManager.is_time_active())
	assert_true(GameState.get_flag(TimeManager.TIME_UNLOCKED_FLAG))
	assert_signal_emitted(TimeManager, "time_system_unlocked")
	assert_signal_emitted(TimeManager, "event_triggered")
	assert_true(TimeManager.has_event_triggered("glider_birthday", 1))
	assert_eq(TimeManager.arc1_completed_day, 1)
	assert_eq(TimeManager.bucee_arrival_day, 2)
	assert_eq(TimeManager.bucee_car_sale_day, 10)
	assert_false(GameState.get_flag("bucee_arrived"))
	assert_false(GameState.get_flag("dads_notes_unlocked"))
	assert_true(hud.visible)
	assert_eq(hud.time_label.text, "6:00 AM")
	assert_eq(hud.date_label.text, "Mon · Summer 15")
	assert_true(hud.event_badge.visible)
	assert_string_contains(hud.event_badge.text, "Glider's Birthday")


func test_daytime_cycle_advances_and_rolls_over_at_6pm() -> void:
	TimeManager.unlock_time_system()

	# 100 real seconds = 1 in-game hour (60 in-game minutes).
	TimeManager.advance_real_seconds(100.0)
	assert_eq(TimeManager.get_hour(), 7)
	assert_eq(TimeManager.get_minute(), 0)
	assert_eq(TimeManager.get_formatted_time(), "7:00 AM")

	# Advance 5 hours 30 minutes -> 12:30 PM.
	TimeManager.advance_game_minutes(330.0)
	assert_eq(TimeManager.get_formatted_time(), "12:30 PM")

	# Advance remaining 5 hours 30 minutes (330 min) -> rolls over to Day 2 at 6:00 AM.
	watch_signals(TimeManager)
	TimeManager.advance_game_minutes(330.0)
	assert_eq(TimeManager.current_day, 2)
	assert_eq(TimeManager.current_season, TimeManager.Season.SUMMER)
	assert_eq(TimeManager.current_day_of_month, 16)
	assert_eq(TimeManager.current_weekday, TimeManager.Weekday.TUESDAY)
	assert_eq(TimeManager.get_formatted_time(), "6:00 AM")
	assert_signal_emitted(TimeManager, "day_started")
	assert_true(TimeManager.has_event_triggered("bucee_arrival", 2))
	assert_true(GameState.get_flag("bucee_arrived"))
	assert_true(GameState.get_flag("dads_notes_unlocked"))


func test_122_day_calendar_math_matches_gdd_dates() -> void:
	# Day 1 = Year 1, Summer 15 (Monday)
	var d1: Dictionary = TimeManager.get_date_for_day(1)
	assert_eq(d1["year"], 1)
	assert_eq(d1["season"], TimeManager.Season.SUMMER)
	assert_eq(d1["day_of_month"], 15)
	assert_eq(d1["weekday"], TimeManager.Weekday.MONDAY)

	# Day 46 = Year 1, Fall 29 (Thursday) — Parents' One-Day Absence
	var d46: Dictionary = TimeManager.get_date_for_day(46)
	assert_eq(d46["year"], 1)
	assert_eq(d46["season"], TimeManager.Season.FALL)
	assert_eq(d46["day_of_month"], 29)
	assert_eq(d46["weekday"], TimeManager.Weekday.THURSDAY)

	# Day 47 = Year 1, Fall 30 (Friday) — Elias's Arrival & Hallow's Eve
	var d47: Dictionary = TimeManager.get_date_for_day(47)
	assert_eq(d47["year"], 1)
	assert_eq(d47["season"], TimeManager.Season.FALL)
	assert_eq(d47["day_of_month"], 30)
	assert_eq(d47["weekday"], TimeManager.Weekday.FRIDAY)

	# Day 72 = Year 1, Winter 25 — Christmas Day
	var d72: Dictionary = TimeManager.get_date_for_day(72)
	assert_eq(d72["year"], 1)
	assert_eq(d72["season"], TimeManager.Season.WINTER)
	assert_eq(d72["day_of_month"], 25)

	# Day 78 = Year 1, Winter 31 — New Year's Day
	var d78: Dictionary = TimeManager.get_date_for_day(78)
	assert_eq(d78["year"], 1)
	assert_eq(d78["season"], TimeManager.Season.WINTER)
	assert_eq(d78["day_of_month"], 31)

	# Day 79 = Year 2, Spring 1
	var d79: Dictionary = TimeManager.get_date_for_day(79)
	assert_eq(d79["year"], 2)
	assert_eq(d79["season"], TimeManager.Season.SPRING)
	assert_eq(d79["day_of_month"], 1)

	# Day 123 (1 + 122) = Year 2, Summer 15 — advances by +3 weekdays (Mon -> Thu)
	var d123: Dictionary = TimeManager.get_date_for_day(123)
	assert_eq(d123["year"], 2)
	assert_eq(d123["season"], TimeManager.Season.SUMMER)
	assert_eq(d123["day_of_month"], 15)
	assert_eq(d123["weekday"], TimeManager.Weekday.THURSDAY)


func test_canonical_holidays_and_custom_events() -> void:
	# Before Day 46/47, parents_absence and elias_arrival are hidden from the calendar to avoid spoilers.
	var day46_pre: Array[Dictionary] = TimeManager.get_events_for_day(46)
	for ev in day46_pre:
		assert_ne(ev["id"], "parents_absence")
	var day47_pre: Array[Dictionary] = TimeManager.get_events_for_day(47)
	var ids47_pre: Array[String] = []
	for ev in day47_pre:
		ids47_pre.append(str(ev["id"]))
	assert_true(ids47_pre.has("hallows_eve"))
	assert_false(ids47_pre.has("elias_arrival"))
	assert_true(TimeManager.is_holiday(47))

	# Once Day 47 arrives, Fall 30 Year 1 has both Hallow's Eve and Elias's Arrival.
	TimeManager.unlock_time_system()
	TimeManager.set_day(47)
	var day47_events: Array[Dictionary] = TimeManager.get_events_for_day(47)
	var ids47: Array[String] = []
	for ev in day47_events:
		ids47.append(str(ev["id"]))
	assert_true(ids47.has("hallows_eve"))
	assert_true(ids47.has("elias_arrival"))
	assert_true(GameState.get_flag("elias_arrived"))
	TimeManager.reset()

	# Verify nth-weekday holidays exist exactly once in Year 1/2 seasons.
	var found_harvest: int = 0
	var found_thanksgiving: int = 0
	for d in range(18, 48): # Year 1 Fall (Days 18..47)
		for ev in TimeManager.get_events_for_day(d):
			if ev["id"] == "harvest_opening":
				found_harvest += 1
				assert_eq(int(ev["weekday"]), TimeManager.Weekday.MONDAY)
				assert_lte(int(ev["day_of_month"]), 7)
			elif ev["id"] == "thanksgiving_day":
				found_thanksgiving += 1
				assert_eq(int(ev["weekday"]), TimeManager.Weekday.THURSDAY)
				assert_between(int(ev["day_of_month"]), 22, 28)
	assert_eq(found_harvest, 1)
	assert_eq(found_thanksgiving, 1)

	var found_resurrection: int = 0
	var found_remembrance: int = 0
	for d in range(79, 109): # Year 2 Spring (Days 79..108)
		for ev in TimeManager.get_events_for_day(d):
			if ev["id"] == "resurrection_day":
				found_resurrection += 1
				assert_eq(int(ev["weekday"]), TimeManager.Weekday.SUNDAY)
				assert_between(int(ev["day_of_month"]), 8, 14)
			elif ev["id"] == "remembrance_day":
				found_remembrance += 1
				assert_eq(int(ev["weekday"]), TimeManager.Weekday.MONDAY)
				assert_gt(int(ev["day_of_month"]) + 7, 30)
	assert_eq(found_resurrection, 1)
	assert_eq(found_remembrance, 1)

	# Custom event registration & triggering on rollover.
	TimeManager.unlock_time_system()
	TimeManager.register_event({
		"id": "meadow_picnic",
		"title": "Meadow Picnic",
		"description": "A special custom event on Day 3.",
		"category": "custom",
		"rule": "day",
		"day_number": 3,
	})
	watch_signals(TimeManager)
	TimeManager.set_day(3)
	assert_true(TimeManager.has_event_triggered("meadow_picnic", 3))
	TimeManager.unregister_event("meadow_picnic")
	var after_remove: Array[Dictionary] = TimeManager.get_events_for_day(3)
	for ev in after_remove:
		assert_ne(ev["id"], "meadow_picnic")


func test_calendar_panel_displays_season_and_upcoming_events() -> void:
	var panel: CalendarPanel = CALENDAR_PANEL_SCENE.instantiate() as CalendarPanel
	add_child_autofree(panel)
	await get_tree().process_frame

	panel.open()
	assert_eq(panel.season_label.text, "Summer · Year 1")
	assert_string_contains(panel.events_label.text, "Glider's Birthday")

	TimeManager.unlock_time_system()
	panel.refresh()
	assert_eq(panel.season_label.text, "Summer · Year 1")
	assert_false(panel.events_label.text.contains("Bucee's Arrival"))
	assert_false(panel.events_label.text.contains("Car Sale"))

	# Bucee's Arrival day cell should not be marked on the calendar.
	var day_cell_16: Button = panel.calendar_grid.get_node("DayCell_16") as Button
	assert_not_null(day_cell_16)
	assert_false(day_cell_16.text.contains("★"))
	assert_false(day_cell_16.tooltip_text.contains("Bucee's Arrival"))
	panel.close()


func test_bucee_car_sale_hidden_from_calendar_until_it_happens() -> void:
	TimeManager.unlock_time_system()
	assert_eq(TimeManager.bucee_car_sale_day, 10)

	# Before Day 10, Car Sale must not appear in calendar queries or UI.
	for ev in TimeManager.get_events_for_day(10):
		assert_ne(ev["id"], "bucee_car_sale")
	for ev in TimeManager.get_upcoming_events(10, 30):
		assert_ne(ev["id"], "bucee_car_sale")

	var panel: CalendarPanel = CALENDAR_PANEL_SCENE.instantiate() as CalendarPanel
	add_child_autofree(panel)
	await get_tree().process_frame
	panel.open()

	# Day 10 is Summer 24 (Day 1 = Summer 15).
	var day_cell_24: Button = panel.calendar_grid.get_node("DayCell_24") as Button
	assert_not_null(day_cell_24)
	assert_false(day_cell_24.text.contains("★"))
	assert_false(day_cell_24.tooltip_text.contains("Car Sale"))
	assert_false(panel.events_label.text.contains("Car Sale"))

	# Once Day 10 arrives, Car Sale triggers, sets bucee_car_sold, and becomes visible on the calendar.
	assert_false(GameState.get_flag("bucee_car_sold"))
	TimeManager.set_day(10)
	assert_true(TimeManager.has_event_triggered("bucee_car_sale", 10))
	assert_true(GameState.get_flag("bucee_car_sold"))
	var day10_ids: Array[String] = []
	for ev in TimeManager.get_events_for_day(10):
		day10_ids.append(str(ev["id"]))
	assert_true(day10_ids.has("bucee_car_sale"))

	panel.refresh()
	day_cell_24 = panel.calendar_grid.get_node("DayCell_24") as Button
	assert_string_contains(day_cell_24.text, "★")
	assert_string_contains(day_cell_24.tooltip_text, "Bucee's Car Sale")
	assert_string_contains(panel.events_label.text, "Bucee's Car Sale")
	panel.close()


func test_calendar_panel_weekly_grid_alignment() -> void:
	var panel: CalendarPanel = CALENDAR_PANEL_SCENE.instantiate() as CalendarPanel
	add_child_autofree(panel)
	await get_tree().process_frame

	panel.open()
	assert_eq(panel.weekday_header.get_child_count(), 7)
	assert_eq(panel.calendar_grid.columns, 7)
	assert_eq(panel.season_label.text, "Summer · Year 1")

	# Year 1 Summer 1 is Monday (0 leading spacers), 31 days -> 35 total grid cells (5 rows).
	var summer_info: Dictionary = panel.get_season_calendar_info(1, TimeManager.Season.SUMMER)
	assert_eq(int(summer_info["first_weekday"]), TimeManager.Weekday.MONDAY)
	assert_eq(int(summer_info["days_in_season"]), 31)
	assert_eq(panel.calendar_grid.get_child_count(), 35)
	var summer_day_1: Button = panel.calendar_grid.get_child(0) as Button
	assert_not_null(summer_day_1)
	assert_eq(summer_day_1.name, "DayCell_1")

	# Summer 15 (Day 1) is Glider's Birthday and should display the event star marker.
	var summer_day_15: Button = panel.calendar_grid.get_node("DayCell_15") as Button
	assert_not_null(summer_day_15)
	assert_string_contains(summer_day_15.text, "15")
	assert_string_contains(summer_day_15.text, "★")

	# Clicking a day cell displays that date's details in EventsLabel.
	summer_day_15.pressed.emit()
	assert_string_contains(panel.events_label.text, "Glider's Birthday")
	panel.close()


func test_save_and_load_roundtrip_preserves_time_state() -> void:
	var world_id: String = _track(SaveManager.create_world("Clock World"))
	GameState.set_current_world(world_id, "Clock World")

	TimeManager.unlock_time_system()
	TimeManager.set_day(12, false)
	TimeManager.set_time_of_day(15, 45)
	TimeManager.register_event({
		"id": "saved_festival",
		"title": "Saved Festival",
		"category": "custom",
		"rule": "day",
		"day_number": 20,
	})

	assert_true(SaveManager.save_game(world_id))

	SaveManager.reset_game_state()
	assert_false(TimeManager.is_time_active())
	assert_eq(TimeManager.current_day, 1)

	assert_true(SaveManager.load_game(world_id))
	assert_true(TimeManager.is_time_active())
	assert_eq(TimeManager.current_day, 12)
	assert_eq(TimeManager.get_formatted_time(), "3:45 PM")
	assert_eq(TimeManager.bucee_arrival_day, 2)
	assert_eq(TimeManager.bucee_car_sale_day, 10)
	var day20_events: Array[Dictionary] = TimeManager.get_events_for_day(20)
	var has_saved_event: bool = false
	for ev in day20_events:
		if ev["id"] == "saved_festival":
			has_saved_event = true
	assert_true(has_saved_event)


func test_pre_absence_window_and_elias_arrival_flags() -> void:
	TimeManager.unlock_time_system()
	assert_false(GameState.get_flag("pre_absence_window"))
	assert_false(GameState.get_flag("elias_arrived"))

	# Day 43 (Fall 26, Year 1) opens the pre-absence foreshadowing window.
	TimeManager.set_day(43)
	assert_true(GameState.get_flag("pre_absence_window"))
	assert_false(GameState.get_flag("elias_arrived"))

	# Day 46 (Fall 29, Year 1) is the 1-day absence: pre_absence_window clears, parents_absence triggers.
	TimeManager.set_day(46)
	assert_false(GameState.get_flag("pre_absence_window"))
	assert_true(TimeManager.has_event_triggered("parents_absence", 46))
	assert_false(GameState.get_flag("elias_arrived"))

	# Day 47 (Fall 30, Year 1) triggers Elias's Arrival and sets elias_arrived.
	TimeManager.set_day(47)
	assert_true(TimeManager.has_event_triggered("elias_arrival", 47))
	assert_true(GameState.get_flag("elias_arrived"))
