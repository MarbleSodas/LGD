class_name CalendarPanel
extends PanelContainer

## Wall calendar panel inside the Cozy Cottage.
## Displays a 7-day weekly calendar grid for the current season,
## highlights today and calendar events.

signal panel_closed

const WEEKDAYS_COUNT: int = 7
const UPCOMING_EVENT_LIMIT: int = 3

@onready var season_label: Label = %SeasonLabel
@onready var weekday_header: GridContainer = %WeekdayHeader
@onready var calendar_grid: GridContainer = %CalendarGrid
@onready var events_label: Label = %EventsLabel
@onready var close_button: Button = %CloseButton

var is_open: bool = false
var viewed_year: int = 1
var viewed_season: int = 1 # Summer
var selected_day_of_month: int = -1

var _game_ui: GameUI = null
var _style_regular: StyleBoxFlat
var _style_regular_hover: StyleBoxFlat
var _style_today: StyleBoxFlat
var _style_event: StyleBoxFlat
var _style_selected: StyleBoxFlat
var _style_pre_start: StyleBoxFlat


func _ready() -> void:
	add_to_group("calendar_panel")
	visible = false
	_init_cell_styles()
	_build_weekday_headers()

	close_button.pressed.connect(close)

	if SkeinManager:
		var title_lbl: Node = get_node_or_null("MarginContainer/VBoxContainer/HeaderPanel/TitleLabel")
		if title_lbl:
			SkeinManager.bind_text(title_lbl, "UI_CALENDAR_TITLE")
		SkeinManager.bind_text(close_button, "UI_COMMON_CLOSE", close_button.text)

	if TimeManager:
		viewed_year = TimeManager.current_year
		viewed_season = TimeManager.current_season
		TimeManager.day_started.connect(_on_day_updated)
		TimeManager.time_system_unlocked.connect(_on_time_unlocked)
		TimeManager.time_state_loaded.connect(_on_time_unlocked)

	_resolve_game_ui()


func _exit_tree() -> void:
	if is_open:
		is_open = false
		if _game_ui:
			_game_ui.set_modal_presentation(false)


func open() -> void:
	is_open = true
	visible = true
	if TimeManager:
		viewed_year = TimeManager.current_year
		viewed_season = TimeManager.current_season
	selected_day_of_month = -1
	_resolve_game_ui()
	if _game_ui:
		_game_ui.set_modal_presentation(true)
	refresh()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	if _game_ui:
		_game_ui.set_modal_presentation(false)
	panel_closed.emit()


func refresh() -> void:
	if TimeManager:
		viewed_year = TimeManager.current_year
		viewed_season = TimeManager.current_season
	var season_name: String = TimeManager.get_season_name(viewed_season) if TimeManager else "Summer"
	var sy_tpl: String = SkeinManager.get_ui_text("UI_CALENDAR_SEASON_YEAR", "%s · Year %d") if SkeinManager else "%s · Year %d"
	season_label.text = sy_tpl % [season_name, viewed_year]
	_rebuild_calendar_grid()
	_refresh_events()


func _build_weekday_headers() -> void:
	if not weekday_header:
		return
	for child in weekday_header.get_children():
		child.queue_free()

	var names: Array[String] = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
	if TimeManager:
		names = TimeManager.WEEKDAY_SHORT_NAMES
	for i in range(WEEKDAYS_COUNT):
		var lbl := Label.new()
		lbl.text = names[i] if i < names.size() else ""
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 10)
		var is_wknd: bool = (i >= 5)
		lbl.add_theme_color_override(
			"font_color",
			Color(0.58, 0.34, 0.22, 1.0) if is_wknd else Color(0.42, 0.31, 0.24, 1.0)
		)
		weekday_header.add_child(lbl)


func _rebuild_calendar_grid() -> void:
	if not calendar_grid:
		return
	for child in calendar_grid.get_children():
		calendar_grid.remove_child(child)
		child.queue_free()

	var cal_info: Dictionary = _get_viewed_calendar_info()
	var season_len: int = int(cal_info["days_in_season"])
	var first_weekday: int = int(cal_info["first_weekday"])
	var first_day_num: int = int(cal_info["first_day_number"])

	# Leading empty cells so day 1 aligns with its weekday column.
	for _i in range(first_weekday):
		calendar_grid.add_child(_create_spacer_cell())

	# Day cells 1..season_len.
	for dom in range(1, season_len + 1):
		var day_num: int = first_day_num + (dom - 1)
		var wd: int = (first_weekday + (dom - 1)) % WEEKDAYS_COUNT
		var cell: Button = _create_day_cell(dom, day_num, wd)
		calendar_grid.add_child(cell)

	# Trailing empty cells to complete the last week row cleanly.
	var total_cells: int = first_weekday + season_len
	var remainder: int = total_cells % WEEKDAYS_COUNT
	if remainder != 0:
		for _i in range(WEEKDAYS_COUNT - remainder):
			calendar_grid.add_child(_create_spacer_cell())


func get_season_calendar_info(year: int, season: int) -> Dictionary:
	var clamped_season: int = clampi(season, 0, 3)
	var lengths: Array[int] = [30, 31, 30, 31]
	if TimeManager:
		lengths = TimeManager.SEASON_LENGTHS
	var days_per_year: int = TimeManager.DAYS_PER_YEAR if TimeManager else 122
	var start_year: int = TimeManager.START_YEAR if TimeManager else 1
	var start_dom: int = TimeManager.START_DAY_OF_MONTH if TimeManager else 15
	var start_weekday: int = TimeManager.START_WEEKDAY if TimeManager else 0

	var season_offset: int = 0
	for s in range(clamped_season):
		season_offset += lengths[s]
	var abs_index: int = (year - start_year) * days_per_year + season_offset
	var start_day_in_year: int = lengths[0] + (start_dom - 1)
	var first_day_num: int = 1 + (abs_index - start_day_in_year)
	var first_weekday: int = posmod(start_weekday + (first_day_num - 1), WEEKDAYS_COUNT)
	return {
		"year": year,
		"season": clamped_season,
		"season_name": TimeManager.get_season_name(clamped_season) if TimeManager else "Summer",
		"days_in_season": lengths[clamped_season],
		"first_weekday": first_weekday,
		"first_day_number": first_day_num,
	}


func _get_viewed_calendar_info() -> Dictionary:
	return get_season_calendar_info(viewed_year, viewed_season)


func _create_spacer_cell() -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 26)
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


func _create_day_cell(dom: int, day_num: int, weekday: int) -> Button:
	var btn := Button.new()
	btn.name = "DayCell_%d" % dom
	btn.custom_minimum_size = Vector2(0, 26)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 11)

	var is_pre_start: bool = day_num < 1
	var is_today: bool = (
		TimeManager != null
		and viewed_year == TimeManager.current_year
		and viewed_season == TimeManager.current_season
		and dom == TimeManager.current_day_of_month
	)
	var day_events: Array[Dictionary] = []
	if TimeManager != null and not is_pre_start:
		day_events = _filter_calendar_events(TimeManager.get_events_for_day(day_num))
	var has_events: bool = not day_events.is_empty()
	var is_selected: bool = (dom == selected_day_of_month)

	btn.text = "%d ★" % dom if has_events else str(dom)
	btn.tooltip_text = _build_day_tooltip(dom, day_num, weekday, day_events)

	var cell_style: StyleBoxFlat = _style_regular
	var text_color := Color(0.290196, 0.215686, 0.180392, 1.0)
	if is_today:
		cell_style = _style_today
		text_color = Color(0.22, 0.13, 0.06, 1.0)
	elif is_selected:
		cell_style = _style_selected
		text_color = Color(0.22, 0.15, 0.10, 1.0)
	elif has_events:
		cell_style = _style_event
		text_color = Color(0.55, 0.26, 0.10, 1.0)
	elif is_pre_start:
		cell_style = _style_pre_start
		text_color = Color(0.55, 0.48, 0.42, 0.75)

	btn.add_theme_stylebox_override("normal", cell_style)
	btn.add_theme_stylebox_override("hover", _style_today if is_today else _style_regular_hover)
	btn.add_theme_stylebox_override("pressed", _style_selected)
	btn.add_theme_color_override("font_color", text_color)
	btn.add_theme_color_override("font_hover_color", Color(0.20, 0.13, 0.08, 1.0))
	btn.add_theme_color_override("font_pressed_color", Color(0.20, 0.13, 0.08, 1.0))

	btn.pressed.connect(_on_day_cell_pressed.bind(dom))
	return btn


func _build_day_tooltip(dom: int, day_num: int, weekday: int, day_events: Array[Dictionary]) -> String:
	var season_name: String = TimeManager.get_season_name(viewed_season) if TimeManager else "Summer"
	var wd_name: String = TimeManager.get_weekday_name(weekday, true) if TimeManager else ""
	var header: String = "%s %d, Year %d (%s)" % [season_name, dom, viewed_year, wd_name]
	if day_num >= 1:
		header += " — Day %d" % day_num
	if day_events.is_empty():
		return header
	var lines: PackedStringArray = PackedStringArray([header])
	for ev in day_events:
		var title: String = str(ev.get("title", "Event"))
		var desc: String = str(ev.get("description", ""))
		if desc.is_empty():
			lines.append("★ " + title)
		else:
			lines.append("★ %s — %s" % [title, desc])
	return "\n".join(lines)


func _on_day_cell_pressed(dom: int) -> void:
	if selected_day_of_month == dom:
		selected_day_of_month = -1
	else:
		selected_day_of_month = dom
	_rebuild_calendar_grid()
	_refresh_events()


func _refresh_events() -> void:
	if not events_label:
		return
	if not TimeManager:
		events_label.text = ""
		return

	if selected_day_of_month > 0:
		var cal_info: Dictionary = _get_viewed_calendar_info()
		var day_num: int = int(cal_info["first_day_number"]) + (selected_day_of_month - 1)
		var wd: int = (int(cal_info["first_weekday"]) + (selected_day_of_month - 1)) % WEEKDAYS_COUNT
		var season_name: String = TimeManager.get_season_name(viewed_season)
		var wd_name: String = TimeManager.get_weekday_name(wd, true)
		var lines: PackedStringArray = PackedStringArray()
		if day_num < 1:
			var ba_default: String = "%s %d, Year %d (%s): Before your arrival."
			var ba_tpl: String = (
				SkeinManager.get_ui_text("UI_CALENDAR_BEFORE_ARRIVAL", ba_default)
				if SkeinManager
				else ba_default
			)
			lines.append(ba_tpl % [season_name, selected_day_of_month, viewed_year, wd_name])
		else:
			var day_events: Array[Dictionary] = _filter_calendar_events(TimeManager.get_events_for_day(day_num))
			if day_events.is_empty():
				var ne_default: String = "%s %d, Year %d (%s) — Day %d: No events scheduled."
				var ne_tpl: String = (
					SkeinManager.get_ui_text("UI_CALENDAR_NO_EVENTS", ne_default)
					if SkeinManager
					else ne_default
				)
				lines.append(ne_tpl % [
					season_name,
					selected_day_of_month,
					viewed_year,
					wd_name,
					day_num,
				])
			else:
				lines.append("%s %d, Year %d (%s) — Day %d:" % [
					season_name,
					selected_day_of_month,
					viewed_year,
					wd_name,
					day_num,
				])
				for ev in day_events:
					lines.append("  ★ %s — %s" % [str(ev.get("title", "Event")), str(ev.get("description", ""))])
		events_label.text = "\n".join(lines)
		return

	var lines: PackedStringArray = PackedStringArray()
	lines.append(SkeinManager.get_ui_text("UI_CALENDAR_UPCOMING_HEADER", "Upcoming Events:") if SkeinManager else "Upcoming Events:")
	var upcoming: Array[Dictionary] = _filter_calendar_events(
		TimeManager.get_upcoming_events(UPCOMING_EVENT_LIMIT + 1),
		UPCOMING_EVENT_LIMIT
	)
	if upcoming.is_empty():
		var empty_default: String = "  • No upcoming events scheduled."
		lines.append(
			SkeinManager.get_ui_text("UI_CALENDAR_UPCOMING_EMPTY", empty_default)
			if SkeinManager
			else empty_default
		)
	else:
		var lbl_today: String = SkeinManager.get_ui_text("UI_CALENDAR_TODAY", "Today!") if SkeinManager else "Today!"
		var lbl_tomorrow: String = SkeinManager.get_ui_text("UI_CALENDAR_TOMORROW", "Tomorrow") if SkeinManager else "Tomorrow"
		var tpl_in_days: String = SkeinManager.get_ui_text("UI_CALENDAR_IN_DAYS", "in %d days") if SkeinManager else "in %d days"
		for ev in upcoming:
			var season_name: String = TimeManager.get_season_name(int(ev.get("season", 0)))
			var dom: int = int(ev.get("day_of_month", 1))
			var title: String = str(ev.get("title", "Event"))
			var days_until: int = int(ev.get("days_until", 0))
			var timing: String = lbl_today if days_until == 0 else (lbl_tomorrow if days_until == 1 else tpl_in_days % days_until)
			lines.append("  • %s %d — %s (%s)" % [season_name, dom, title, timing])
	events_label.text = "\n".join(lines)


func _filter_calendar_events(events: Array[Dictionary], limit: int = -1) -> Array[Dictionary]:
	var visible_events: Array[Dictionary] = []
	for ev in events:
		if bool(ev.get("hidden_on_calendar", false)):
			continue
		visible_events.append(ev)
		if limit > 0 and visible_events.size() >= limit:
			break
	return visible_events


func _init_cell_styles() -> void:
	_style_regular = _make_cell_style(Color(0.97, 0.94, 0.87, 0.95), Color(0.76, 0.65, 0.52, 0.85), 1)
	_style_regular_hover = _make_cell_style(Color(0.99, 0.95, 0.83, 1.0), Color(0.58, 0.42, 0.30, 1.0), 1)
	_style_today = _make_cell_style(Color(0.99, 0.89, 0.58, 1.0), Color(0.76, 0.46, 0.14, 1.0), 2)
	_style_event = _make_cell_style(Color(0.98, 0.92, 0.82, 1.0), Color(0.74, 0.42, 0.18, 0.95), 1)
	_style_selected = _make_cell_style(Color(0.94, 0.87, 0.72, 1.0), Color(0.45, 0.30, 0.20, 1.0), 2)
	_style_pre_start = _make_cell_style(Color(0.89, 0.84, 0.75, 0.55), Color(0.74, 0.66, 0.57, 0.55), 1)


func _make_cell_style(bg_color: Color, border_color: Color, border_width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_color
	sb.border_color = border_color
	sb.border_width_left = border_width
	sb.border_width_top = border_width
	sb.border_width_right = border_width
	sb.border_width_bottom = border_width
	sb.corner_radius_top_left = 3
	sb.corner_radius_top_right = 3
	sb.corner_radius_bottom_right = 3
	sb.corner_radius_bottom_left = 3
	sb.content_margin_left = 2.0
	sb.content_margin_right = 2.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	return sb


func _on_day_updated(_day: int, _season: int, _dom: int, _year: int, _weekday: int) -> void:
	if is_open:
		if TimeManager:
			viewed_year = TimeManager.current_year
			viewed_season = TimeManager.current_season
		selected_day_of_month = -1
		refresh()


func _on_time_unlocked() -> void:
	if is_open:
		refresh()


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI
