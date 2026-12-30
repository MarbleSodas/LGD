# gdlint: disable=max-public-methods
extends Node

## Manages the canonical 122-day calendar, daytime clock (6:00 AM - 6:00 PM),
## and day-anchored calendar events (holidays, birthdays, story milestones).
##
## Time does not proceed until the main arc (Arc 1: "quest_the_processor") is
## completed. Before unlock, the date remains frozen at Summer 15, Year 1
## (Monday, Day 1) at 6:00 AM and the HUD clock stays hidden.

signal time_system_unlocked
signal time_state_loaded
signal time_changed(hour: int, minute: int)
signal hour_changed(hour: int)
signal day_started(day_number: int, season: int, day_of_month: int, year: int, weekday: int)
signal season_changed(season: int, year: int)
signal event_triggered(event: Dictionary)

enum Season {
	SPRING = 0,
	SUMMER = 1,
	FALL = 2,
	WINTER = 3,
}

enum Weekday {
	MONDAY = 0,
	TUESDAY = 1,
	WEDNESDAY = 2,
	THURSDAY = 3,
	FRIDAY = 4,
	SATURDAY = 5,
	SUNDAY = 6,
}

const MAIN_ARC_FINAL_QUEST_ID: String = "quest_the_processor"
const TIME_UNLOCKED_FLAG: String = "time_system_unlocked"

## Always-daytime cycle: 6:00 AM (360 min) to 6:00 PM (1080 min) = 720 in-game minutes.
const START_HOUR: int = 6
const END_HOUR: int = 18
const START_MINUTE_OF_DAY: float = 360.0
const END_MINUTE_OF_DAY: float = 1080.0
const MINUTES_PER_DAY: float = 720.0

## 10 real-world minutes per in-game day (50 real seconds per in-game hour).
const DAY_DURATION_SECONDS: float = 600.0
const GAME_MINUTES_PER_REAL_SECOND: float = MINUTES_PER_DAY / DAY_DURATION_SECONDS

const DAYS_PER_YEAR: int = 122
const SEASON_LENGTHS: Array[int] = [30, 31, 30, 31] # Spring, Summer, Fall, Winter
const SEASON_NAMES: Array[String] = ["Spring", "Summer", "Fall", "Winter"]
const WEEKDAY_NAMES: Array[String] = [
	"Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"
]
const WEEKDAY_SHORT_NAMES: Array[String] = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

## Year 1 starts on Summer 15 (Monday, Day 1).
const START_YEAR: int = 1
const START_SEASON: int = Season.SUMMER
const START_DAY_OF_MONTH: int = 15
const START_WEEKDAY: int = Weekday.MONDAY

## Canonical Year 1 milestone day numbers (1-indexed).
const TINKERER_UNLOCK_DAY: int = 11 # After Year 1 Day 10, at 6:00 AM
const PRE_ABSENCE_WINDOW_START_DAY: int = 43 # Fall 26, Year 1 (days leading up to Fall 29)
const PARENTS_ABSENCE_DAY: int = 46 # Fall 29, Year 1
const ELIAS_ARRIVAL_DAY: int = 47 # Fall 30, Year 1

## Runtime state
var is_unlocked: bool = false
var is_time_paused: bool = false
var time_scale: float = 1.0

var current_day: int = 1
var current_year: int = START_YEAR
var current_season: int = START_SEASON
var current_day_of_month: int = START_DAY_OF_MONTH
var current_weekday: int = START_WEEKDAY
var minutes_of_day: float = START_MINUTE_OF_DAY

## Dynamic milestone day numbers derived when Arc 1 completes (-1 = not yet scheduled).
var arc1_completed_day: int = -1
var bucee_arrival_day: int = -1
var bucee_car_sale_day: int = -1

## Custom events registered by quests, NPCs, or mods: { event_id: Dictionary }
var _custom_events: Dictionary = {}

## Tracks triggered event keys ("event_id@day_number") so events fire once per occurrence.
var _triggered_events: Dictionary = {}

var _cached_event_defs: Array[Dictionary] = []
var _event_cache_key: Array = []
var _event_cache_version: int = 0

var _last_emitted_hour: int = START_HOUR
var _last_emitted_minute: int = 0


func _ready() -> void:
	if QuestManager and not QuestManager.quest_completed.is_connected(_on_quest_completed):
		QuestManager.quest_completed.connect(_on_quest_completed)
	if GameState and not GameState.flag_changed.is_connected(_on_flag_changed):
		GameState.flag_changed.connect(_on_flag_changed)
	if SkeinManager and SkeinManager.has_signal("reloaded") and not SkeinManager.reloaded.is_connected(_invalidate_event_cache):
		SkeinManager.reloaded.connect(_invalidate_event_cache)
	reconcile_unlock_state()


func _invalidate_event_cache() -> void:
	_event_cache_version += 1
	_cached_event_defs.clear()
	_event_cache_key.clear()


func _process(delta: float) -> void:
	if not _should_advance_time():
		return
	advance_real_seconds(delta * time_scale)


## Returns true once the main arc has been completed and the time system is active.
func is_time_active() -> bool:
	return is_unlocked


## Returns true when time should tick forward during gameplay frames.
func _should_advance_time() -> bool:
	if not is_unlocked or is_time_paused or time_scale <= 0.0:
		return false
	if DialogueManager and DialogueManager.is_active():
		return false
	if GameState and not GameState.is_world_loaded:
		return false
	return true


## Unlocks the time system after the main arc completes.
func unlock_time_system() -> void:
	if is_unlocked:
		return
	is_unlocked = true
	if arc1_completed_day < 1:
		arc1_completed_day = current_day
	if bucee_arrival_day < 1:
		bucee_arrival_day = arc1_completed_day + 1
	if bucee_car_sale_day < 1:
		bucee_car_sale_day = maxi(10, bucee_arrival_day + 5)

	if GameState and not GameState.get_flag(TIME_UNLOCKED_FLAG):
		GameState.set_flag(TIME_UNLOCKED_FLAG, true)

	time_system_unlocked.emit()
	_trigger_events_for_current_day()
	_reconcile_milestone_flags()


## Checks QuestManager / GameState to ensure saves with a completed main arc unlock time.
func reconcile_unlock_state() -> void:
	if not is_unlocked:
		var flag_unlocked: bool = GameState != null and GameState.get_flag(TIME_UNLOCKED_FLAG)
		var quest_done: bool = QuestManager != null and QuestManager.is_quest_completed(MAIN_ARC_FINAL_QUEST_ID)
		if flag_unlocked or quest_done:
			unlock_time_system()
	_reconcile_milestone_flags()


## Advances time by real-world seconds (respecting the 10-minute day cycle).
func advance_real_seconds(real_seconds: float) -> void:
	if not is_unlocked or real_seconds <= 0.0:
		return
	advance_game_minutes(real_seconds * GAME_MINUTES_PER_REAL_SECOND)


## Advances time by in-game minutes, rolling over days at 6:00 PM -> next day 6:00 AM.
func advance_game_minutes(game_minutes: float) -> void:
	if not is_unlocked or game_minutes <= 0.0:
		return

	var remaining: float = game_minutes
	while remaining > 0.0:
		var minutes_until_end: float = END_MINUTE_OF_DAY - minutes_of_day
		if remaining >= minutes_until_end:
			remaining -= minutes_until_end
			_rollover_to_next_day()
		else:
			minutes_of_day += remaining
			if ProgressionManager != null:
				ProgressionManager.advance_buffs(remaining)
			remaining = 0.0
			_emit_time_signals_if_changed()


## Advances immediately to the next day at 6:00 AM (e.g., resting or debug).
func advance_to_next_day() -> void:
	if not is_unlocked:
		return
	_rollover_to_next_day()


## Advances forward by `count` days (Dream Ahead).
func advance_days(count: int) -> void:
	if not is_unlocked or count <= 0:
		return
	for _i in range(count):
		_rollover_to_next_day()


## Advances to Day 1 of the next season at 6:00 AM.
func advance_to_next_season() -> void:
	if not is_unlocked:
		return
	var days_remaining: int = SEASON_LENGTHS[current_season] - current_day_of_month + 1
	advance_days(maxi(1, days_remaining))


## Advances to the next Elias's birthday (Fall 30; Day 47 in Year 1).
func advance_to_elias_birthday() -> void:
	if not is_unlocked:
		return
	if current_day < ELIAS_ARRIVAL_DAY:
		advance_days(ELIAS_ARRIVAL_DAY - current_day)
		return
	var offset: int = DAYS_PER_YEAR - ((current_day - ELIAS_ARRIVAL_DAY) % DAYS_PER_YEAR)
	advance_days(offset)


## Sets the current time within the active day (clamped to 6:00 AM - 5:59 PM).
func set_time_of_day(hour: int, minute: int = 0) -> void:
	var clamped_min: float = clampf(
		float(hour * 60 + minute),
		START_MINUTE_OF_DAY,
		END_MINUTE_OF_DAY - 1.0
	)
	minutes_of_day = clamped_min
	_emit_time_signals_if_changed()


## Jumps directly to a specific 1-indexed day number at 6:00 AM.
func set_day(day_number: int, emit_signals: bool = true) -> void:
	var prev_season: int = current_season
	current_day = maxi(1, day_number)
	var info: Dictionary = get_date_for_day(current_day)
	current_year = int(info["year"])
	current_season = int(info["season"])
	current_day_of_month = int(info["day_of_month"])
	current_weekday = int(info["weekday"])
	minutes_of_day = START_MINUTE_OF_DAY
	_last_emitted_hour = START_HOUR
	_last_emitted_minute = 0
	time_state_loaded.emit()

	if emit_signals:
		if current_season != prev_season:
			season_changed.emit(current_season, current_year)
		day_started.emit(current_day, current_season, current_day_of_month, current_year, current_weekday)
		time_changed.emit(START_HOUR, 0)
		hour_changed.emit(START_HOUR)
		if is_unlocked:
			_trigger_events_for_current_day()
			_reconcile_milestone_flags()


func get_day() -> int:
	return current_day


func get_hour() -> int:
	return clampi(int(floor(minutes_of_day / 60.0)), START_HOUR, END_HOUR)


func get_minute() -> int:
	return int(floor(minutes_of_day)) % 60


## Returns 0.0 at 6:00 AM and 1.0 at 6:00 PM.
func _get_day_progress() -> float:
	return clampf((minutes_of_day - START_MINUTE_OF_DAY) / MINUTES_PER_DAY, 0.0, 1.0)


func get_formatted_time() -> String:
	var h: int = get_hour()
	var m: int = get_minute()
	var suffix: String = "AM" if h < 12 else "PM"
	var display_hour: int = h % 12
	if display_hour == 0:
		display_hour = 12
	return "%d:%02d %s" % [display_hour, m, suffix]


func get_season_name(season: int = -1) -> String:
	var idx: int = current_season if season < 0 else season
	if idx >= 0 and idx < SEASON_NAMES.size():
		return SEASON_NAMES[idx]
	return "Summer"


func get_weekday_name(weekday: int = -1, short_name: bool = false) -> String:
	var idx: int = current_weekday if weekday < 0 else weekday
	var list: Array[String] = WEEKDAY_SHORT_NAMES if short_name else WEEKDAY_NAMES
	if idx >= 0 and idx < list.size():
		return list[idx]
	return "Mon" if short_name else "Monday"


func get_formatted_date(day_number: int = -1) -> String:
	var info: Dictionary = get_date_for_day(current_day if day_number < 1 else day_number)
	return "%s %d, Year %d (%s)" % [
		get_season_name(int(info["season"])),
		int(info["day_of_month"]),
		int(info["year"]),
		get_weekday_name(int(info["weekday"]), true),
	]


func get_short_date(day_number: int = -1) -> String:
	var info: Dictionary = get_date_for_day(current_day if day_number < 1 else day_number)
	return "%s · %s %d" % [
		get_weekday_name(int(info["weekday"]), true),
		get_season_name(int(info["season"])),
		int(info["day_of_month"]),
	]


## Returns subtle warm lighting tint across the always-daytime cycle (never dark).
func get_daytime_tint() -> Color:
	if not is_unlocked:
		return Color.WHITE
	var progress: float = _get_day_progress()
	var morning_tint := Color(1.0, 0.97, 0.92, 1.0)
	var midday_tint := Color(1.0, 1.0, 1.0, 1.0)
	var golden_tint := Color(1.0, 0.93, 0.84, 1.0)
	if progress < 0.35:
		return morning_tint.lerp(midday_tint, progress / 0.35)
	elif progress < 0.7:
		return midday_tint
	else:
		return midday_tint.lerp(golden_tint, (progress - 0.7) / 0.3)


## Pure calendar math: converts any 1-indexed day_number into {day_number, year, season, day_of_month, weekday}.
func get_date_for_day(day_number: int) -> Dictionary:
	var target_day: int = maxi(1, day_number)
	var offset: int = target_day - 1
	var weekday: int = (START_WEEKDAY + offset) % 7

	# Convert Year 1 Summer 15 into an absolute day index from Year 1 Spring 1 (0-indexed).
	var start_day_in_year: int = SEASON_LENGTHS[Season.SPRING] + (START_DAY_OF_MONTH - 1) # 30 + 14 = 44
	var abs_index: int = start_day_in_year + offset
	var year: int = START_YEAR + int(abs_index / DAYS_PER_YEAR)
	var day_in_year: int = abs_index % DAYS_PER_YEAR

	var season: int = Season.SPRING
	var day_of_month: int = 1
	var remaining: int = day_in_year
	for s in range(SEASON_LENGTHS.size()):
		var length: int = SEASON_LENGTHS[s]
		if remaining < length:
			season = s
			day_of_month = remaining + 1
			break
		remaining -= length

	return {
		"day_number": target_day,
		"year": year,
		"season": season,
		"day_of_month": day_of_month,
		"weekday": weekday,
	}


func _is_weekend(day_number: int = -1) -> bool:
	var info: Dictionary = get_date_for_day(current_day if day_number < 1 else day_number)
	var wd: int = int(info["weekday"])
	return wd == Weekday.SATURDAY or wd == Weekday.SUNDAY


func is_holiday(day_number: int = -1) -> bool:
	var target_day: int = current_day if day_number < 1 else day_number
	for ev in get_events_for_day(target_day):
		if str(ev.get("category", "")) == "holiday":
			return true
	return false


func is_sunday(day_number: int = -1) -> bool:
	var info: Dictionary = get_date_for_day(current_day if day_number < 1 else day_number)
	return int(info["weekday"]) == Weekday.SUNDAY


func is_spring(day_number: int = -1) -> bool:
	var info: Dictionary = get_date_for_day(current_day if day_number < 1 else day_number)
	return int(info["season"]) == Season.SPRING


func is_summer(day_number: int = -1) -> bool:
	var info: Dictionary = get_date_for_day(current_day if day_number < 1 else day_number)
	return int(info["season"]) == Season.SUMMER


func is_fall(day_number: int = -1) -> bool:
	var info: Dictionary = get_date_for_day(current_day if day_number < 1 else day_number)
	return int(info["season"]) == Season.FALL


func is_winter(day_number: int = -1) -> bool:
	var info: Dictionary = get_date_for_day(current_day if day_number < 1 else day_number)
	return int(info["season"]) == Season.WINTER


func is_summer_firefly_hours() -> bool:
	var hour: int = get_hour()
	return is_summer() and hour >= 15 and hour < 18


## Active during Elias's Year 1 (Days 47..168 inclusive) during Glider's 30-min feeding pauses.
func is_glider_feeding_pause() -> bool:
	if current_day < ELIAS_ARRIVAL_DAY or current_day > ELIAS_ARRIVAL_DAY + DAYS_PER_YEAR - 1:
		return false
	var m: float = minutes_of_day
	return (
		(m >= 510.0 and m < 540.0) # 8:30 - 9:00 AM
		or (m >= 660.0 and m < 690.0) # 11:00 - 11:30 AM
		or (m >= 810.0 and m < 840.0) # 1:30 - 2:00 PM
		or (m >= 960.0 and m < 990.0) # 4:00 - 4:30 PM
	)


func is_parents_absence_day(day_number: int = -1) -> bool:
	var target_day: int = current_day if day_number < 1 else day_number
	return target_day == PARENTS_ABSENCE_DAY


func _is_bucee_birthday(day_number: int = -1) -> bool:
	var info: Dictionary = get_date_for_day(current_day if day_number < 1 else day_number)
	return int(info["season"]) == Season.SPRING and int(info["day_of_month"]) == 17


func is_bucee_holiday_hours(day_number: int = -1) -> bool:
	return _is_weekend(day_number) or is_holiday(day_number) or _is_bucee_birthday(day_number)


# ------------------------------------------------------------------------------
# Calendar Events System
# ------------------------------------------------------------------------------

## Registers a custom event dictionary.
## Supported rules:
##   - rule = "day": { id, title, description, category, rule = "day", day_number = int }
##   - rule = "annual_date": { id, title, description, category, rule = "annual_date", season = Season, day_of_month = int, min_year = 1 }
##   - rule = "nth_weekday": { id, title, description, category, rule = "nth_weekday", season = Season, weekday = Weekday, occurrence = int (-1 for last) }
func register_event(event: Dictionary) -> void:
	var event_id: String = str(event.get("id", ""))
	if event_id.is_empty():
		push_warning("TimeManager: Cannot register event with empty id.")
		return
	_custom_events[event_id] = event.duplicate(true)
	_invalidate_event_cache()


func unregister_event(event_id: String) -> void:
	_custom_events.erase(event_id)
	_invalidate_event_cache()


func has_event_triggered(event_id: String, day_number: int = -1) -> bool:
	if day_number > 0:
		return _triggered_events.has(_event_key(event_id, day_number))
	var prefix: String = event_id + "@"
	for key in _triggered_events:
		if str(key).begins_with(prefix):
			return true
	return false


func get_today_events() -> Array[Dictionary]:
	return get_events_for_day(current_day)


## Returns all canonical and custom events occurring on the specified 1-indexed day.
func get_events_for_day(day_number: int) -> Array[Dictionary]:
	var target_day: int = maxi(1, day_number)
	var info: Dictionary = get_date_for_day(target_day)
	var results: Array[Dictionary] = []

	for event_def in _get_all_event_definitions():
		if bool(event_def.get("hidden_until_day", false)) and current_day < target_day:
			continue
		if _does_event_match_date(event_def, info):
			var instance: Dictionary = event_def.duplicate(true)
			instance["day_number"] = target_day
			instance["year"] = int(info["year"])
			instance["season"] = int(info["season"])
			instance["day_of_month"] = int(info["day_of_month"])
			instance["weekday"] = int(info["weekday"])
			results.append(instance)

	return results


## Returns the next `count` upcoming events starting from `from_day` (defaults to current_day).
func get_upcoming_events(count: int = 5, max_lookahead_days: int = DAYS_PER_YEAR, from_day: int = -1) -> Array[Dictionary]:
	var start_day: int = current_day if from_day < 1 else from_day
	var upcoming: Array[Dictionary] = []
	var limit: int = maxi(1, max_lookahead_days)

	for offset in range(limit):
		var d: int = start_day + offset
		var day_events: Array[Dictionary] = get_events_for_day(d)
		for ev in day_events:
			ev["days_until"] = offset
			upcoming.append(ev)
			if upcoming.size() >= count:
				return upcoming

	return upcoming


func _get_all_event_definitions() -> Array[Dictionary]:
	var skein_loaded: bool = SkeinManager != null and SkeinManager.is_loaded()
	var key: Array = [bucee_arrival_day, bucee_car_sale_day, _custom_events.size(), skein_loaded, _event_cache_version]
	if _event_cache_key == key and not _cached_event_defs.is_empty():
		return _cached_event_defs

	var defs: Array[Dictionary] = [
		# NPC Birthdays
		{
			"id": "glider_birthday",
			"title": "Glider's Birthday",
			"description": "Celebrate Mom's birthday with a warm visit at the cottage.",
			"category": "birthday",
			"rule": "annual_date",
			"season": Season.SUMMER,
			"day_of_month": 15,
			"min_year": 1,
		},
		{
			"id": "bucee_birthday",
			"title": "Bucee's Birthday",
			"description": "Dad's birthday! Bucee keeps holiday hours today.",
			"category": "birthday",
			"rule": "annual_date",
			"season": Season.SPRING,
			"day_of_month": 17,
			"min_year": 1,
		},
		{
			"id": "elias_birthday",
			"title": "Elias's Birthday",
			"description": "Celebrate Elias's birthday at Elias's Playground!",
			"category": "birthday",
			"rule": "annual_date",
			"season": Season.FALL,
			"day_of_month": 30,
			"min_year": 2,
		},
		# Fixed Annual Holidays
		{
			"id": "midsummer_day",
			"title": "Midsummer Day",
			"description": "Golden sunbeams and fireflies across the meadow.",
			"category": "holiday",
			"rule": "annual_date",
			"season": Season.SUMMER,
			"day_of_month": 4,
			"min_year": 1,
		},
		{
			"id": "hallows_eve",
			"title": "Hallow's Eve",
			"description": "Lanterns glow warmly along the autumn paths.",
			"category": "holiday",
			"rule": "annual_date",
			"season": Season.FALL,
			"day_of_month": 30,
			"min_year": 1,
		},
		{
			"id": "christmas_day",
			"title": "Christmas Day",
			"description": "Cozy hearthlight and wish snow fill the sanctuary.",
			"category": "holiday",
			"rule": "annual_date",
			"season": Season.WINTER,
			"day_of_month": 25,
			"min_year": 1,
		},
		{
			"id": "new_years_day",
			"title": "New Year's Day",
			"description": "A fresh year of wishes begins tomorrow!",
			"category": "holiday",
			"rule": "annual_date",
			"season": Season.WINTER,
			"day_of_month": 31,
			"min_year": 1,
		},
		# Nth-Weekday Annual Holidays
		{
			"id": "resurrection_day",
			"title": "Resurrection Day",
			"description": "A peaceful spring Sunday; Glider leaves a celebratory note.",
			"category": "holiday",
			"rule": "nth_weekday",
			"season": Season.SPRING,
			"weekday": Weekday.SUNDAY,
			"occurrence": 2,
			"min_year": 1,
		},
		{
			"id": "remembrance_day",
			"title": "Remembrance Day",
			"description": "A quiet spring day for cherished memories.",
			"category": "holiday",
			"rule": "nth_weekday",
			"season": Season.SPRING,
			"weekday": Weekday.MONDAY,
			"occurrence": -1,
			"min_year": 1,
		},
		{
			"id": "harvest_opening",
			"title": "Harvest Opening",
			"description": "The autumn acorn harvest begins!",
			"category": "holiday",
			"rule": "nth_weekday",
			"season": Season.FALL,
			"weekday": Weekday.MONDAY,
			"occurrence": 1,
			"min_year": 1,
		},
		{
			"id": "thanksgiving_day",
			"title": "Thanksgiving Day",
			"description": "A cozy day of gratitude across the island.",
			"category": "holiday",
			"rule": "nth_weekday",
			"season": Season.FALL,
			"weekday": Weekday.THURSDAY,
			"occurrence": 4,
			"min_year": 1,
		},
		# Canonical Year 1 Story Milestones
		{
			"id": "tinkerer_unlock",
			"title": "The Tinkerer Arrives",
			"description": "A curious visitor sets up a workshop beneath the Mushroom Cottage.",
			"category": "milestone",
			"rule": "day",
			"day_number": TINKERER_UNLOCK_DAY,
			"hidden_until_day": true,
		},
		{
			"id": "parents_absence",
			"title": "A Quiet Day",
			"description": "Glider and Bucee are away today preparing for something special.",
			"category": "story",
			"rule": "day",
			"day_number": PARENTS_ABSENCE_DAY,
			"hidden_until_day": true,
		},
		{
			"id": "elias_arrival",
			"title": "Elias's Arrival",
			"description": "Your little brother Elias arrives today! Elias's Playground opens.",
			"category": "milestone",
			"rule": "day",
			"day_number": ELIAS_ARRIVAL_DAY,
			"hidden_until_day": true,
		},
	]

	if bucee_arrival_day > 0:
		defs.append({
			"id": "bucee_arrival",
			"title": "Bucee's Arrival",
			"description": "Dad arrives on the island today with plans for Bucee's Store.",
			"category": "milestone",
			"rule": "day",
			"day_number": bucee_arrival_day,
			"hidden_on_calendar": true,
		})

	if bucee_car_sale_day > 0:
		defs.append({
			"id": "bucee_car_sale",
			"title": "Bucee's Car Sale",
			"description": "Bucee switches to biking! A Bicycle is now stocked at Bucee's Store.",
			"category": "milestone",
			"rule": "day",
			"day_number": bucee_car_sale_day,
			"hidden_until_day": true,
		})

	for custom_id in _custom_events:
		defs.append(_custom_events[custom_id])

	if SkeinManager and SkeinManager.is_loaded():
		for ev in defs:
			var ev_id: String = str(ev.get("id", ""))
			if ev_id.is_empty():
				continue
			var vals: Dictionary = SkeinManager.get_calendar_event_values(ev_id)
			if not vals.is_empty():
				var ov_title: String = String(vals.get("title", ""))
				var ov_desc: String = String(vals.get("description", ""))
				if not ov_title.is_empty():
					ev["title"] = ov_title
				if not ov_desc.is_empty():
					ev["description"] = ov_desc

	_cached_event_defs = defs
	_event_cache_key = key
	return _cached_event_defs


func _does_event_match_date(event_def: Dictionary, info: Dictionary) -> bool:
	var rule: String = str(event_def.get("rule", ""))
	var min_year: int = int(event_def.get("min_year", 1))
	if int(info["year"]) < min_year:
		return false

	match rule:
		"day":
			return int(info["day_number"]) == int(event_def.get("day_number", -1))
		"annual_date":
			return (
				int(info["season"]) == int(event_def.get("season", -1))
				and int(info["day_of_month"]) == int(event_def.get("day_of_month", -1))
			)
		"nth_weekday":
			if int(info["season"]) != int(event_def.get("season", -1)):
				return false
			if int(info["weekday"]) != int(event_def.get("weekday", -1)):
				return false
			var dom: int = int(info["day_of_month"])
			var season_len: int = SEASON_LENGTHS[int(info["season"])]
			var occ: int = int(event_def.get("occurrence", 1))
			if occ > 0:
				return int((dom - 1) / 7) + 1 == occ
			elif occ == -1:
				return dom + 7 > season_len
			return false
		_:
			return false


# ------------------------------------------------------------------------------
# Internal Rollover & Signal Helpers
# ------------------------------------------------------------------------------

func _rollover_to_next_day() -> void:
	var elapsed_minutes: float = maxf(0.0, END_MINUTE_OF_DAY - minutes_of_day)
	var prev_season: int = current_season
	current_day += 1
	var info: Dictionary = get_date_for_day(current_day)
	current_year = int(info["year"])
	current_season = int(info["season"])
	current_day_of_month = int(info["day_of_month"])
	current_weekday = int(info["weekday"])
	minutes_of_day = START_MINUTE_OF_DAY
	_last_emitted_hour = START_HOUR
	_last_emitted_minute = 0
	if ProgressionManager != null and elapsed_minutes > 0.0:
		ProgressionManager.advance_buffs(elapsed_minutes)
	time_state_loaded.emit()

	if current_season != prev_season:
		season_changed.emit(current_season, current_year)

	day_started.emit(current_day, current_season, current_day_of_month, current_year, current_weekday)
	time_changed.emit(START_HOUR, 0)
	hour_changed.emit(START_HOUR)
	_trigger_events_for_current_day()
	_reconcile_milestone_flags()


func _emit_time_signals_if_changed() -> void:
	var h: int = get_hour()
	var m: int = get_minute()
	if h != _last_emitted_hour or m != _last_emitted_minute:
		var hour_did_change: bool = h != _last_emitted_hour
		_last_emitted_hour = h
		_last_emitted_minute = m
		time_changed.emit(h, m)
		if hour_did_change:
			hour_changed.emit(h)


func _trigger_events_for_current_day() -> void:
	for ev in get_today_events():
		var event_id: String = str(ev.get("id", ""))
		if event_id.is_empty():
			continue
		var key: String = _event_key(event_id, current_day)
		if _triggered_events.has(key):
			continue
		_triggered_events[key] = true
		_apply_event_side_effects(event_id)
		event_triggered.emit(ev)


func _apply_event_side_effects(event_id: String) -> void:
	if GameState == null:
		return
	match event_id:
		"tinkerer_unlock":
			if not GameState.get_flag("tinkerer_unlocked"):
				GameState.set_flag("tinkerer_unlocked", true)
		"bucee_arrival":
			if not GameState.get_flag("bucee_arrived"):
				GameState.set_flag("bucee_arrived", true)
			if not GameState.get_flag("dads_notes_unlocked"):
				GameState.set_flag("dads_notes_unlocked", true)
		"bucee_car_sale":
			if not GameState.get_flag("bucee_car_sold"):
				GameState.set_flag("bucee_car_sold", true)
		"elias_arrival":
			if not GameState.get_flag("elias_arrived"):
				GameState.set_flag("elias_arrived", true)


func _reconcile_milestone_flags() -> void:
	if not is_unlocked or GameState == null:
		return
	if current_day >= TINKERER_UNLOCK_DAY:
		_apply_event_side_effects("tinkerer_unlock")
	if bucee_arrival_day > 0 and current_day >= bucee_arrival_day:
		_apply_event_side_effects("bucee_arrival")
	if bucee_car_sale_day > 0 and current_day >= bucee_car_sale_day:
		_apply_event_side_effects("bucee_car_sale")
	if current_day >= ELIAS_ARRIVAL_DAY:
		_apply_event_side_effects("elias_arrival")
	var in_pre_absence: bool = current_day >= PRE_ABSENCE_WINDOW_START_DAY and current_day < PARENTS_ABSENCE_DAY
	GameState.set_flag("pre_absence_window", in_pre_absence)


func _event_key(event_id: String, day_number: int) -> String:
	return "%s@%d" % [event_id, day_number]


func _on_quest_completed(quest_id: String) -> void:
	if quest_id == MAIN_ARC_FINAL_QUEST_ID:
		unlock_time_system()


func _on_flag_changed(flag_name: String, value: bool) -> void:
	if flag_name == TIME_UNLOCKED_FLAG and value:
		unlock_time_system()


# ------------------------------------------------------------------------------
# Save / Load / Reset
# ------------------------------------------------------------------------------

func to_save_data() -> Dictionary:
	return {
		"is_unlocked": is_unlocked,
		"current_day": current_day,
		"minutes_of_day": minutes_of_day,
		"arc1_completed_day": arc1_completed_day,
		"bucee_arrival_day": bucee_arrival_day,
		"bucee_car_sale_day": bucee_car_sale_day,
		"triggered_events": _triggered_events.duplicate(true),
		"custom_events": _custom_events.duplicate(true),
	}


func from_save_data(data: Dictionary) -> void:
	reset()
	if data.is_empty():
		reconcile_unlock_state()
		return

	is_unlocked = bool(data.get("is_unlocked", false))
	arc1_completed_day = int(data.get("arc1_completed_day", -1))
	bucee_arrival_day = int(data.get("bucee_arrival_day", -1))
	bucee_car_sale_day = int(data.get("bucee_car_sale_day", -1))

	var saved_triggered: Variant = data.get("triggered_events", {})
	if saved_triggered is Dictionary:
		_triggered_events = saved_triggered.duplicate(true)

	var saved_custom: Variant = data.get("custom_events", {})
	if saved_custom is Dictionary:
		_custom_events = saved_custom.duplicate(true)

	set_day(int(data.get("current_day", 1)), false)
	var saved_minutes: float = float(data.get("minutes_of_day", START_MINUTE_OF_DAY))
	minutes_of_day = clampf(saved_minutes, START_MINUTE_OF_DAY, END_MINUTE_OF_DAY - 1.0)
	_last_emitted_hour = get_hour()
	_last_emitted_minute = get_minute()

	reconcile_unlock_state()
	time_state_loaded.emit()


func reset() -> void:
	is_unlocked = false
	is_time_paused = false
	time_scale = 1.0
	current_day = 1
	current_year = START_YEAR
	current_season = START_SEASON
	current_day_of_month = START_DAY_OF_MONTH
	current_weekday = START_WEEKDAY
	minutes_of_day = START_MINUTE_OF_DAY
	arc1_completed_day = -1
	bucee_arrival_day = -1
	bucee_car_sale_day = -1
	_custom_events.clear()
	_triggered_events.clear()
	_last_emitted_hour = START_HOUR
	_last_emitted_minute = 0
	time_state_loaded.emit()
