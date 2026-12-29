class_name ClockHUD
extends Control

## Cozy top-right HUD clock showing the current in-game time, date, weekday,
## and active calendar events.
##
## Remains hidden until the main arc is completed and TimeManager unlocks.

const FADE_IN_DURATION: float = 0.4
const TOAST_SHOW_DURATION: float = 5.0
const TOAST_FADE_DURATION: float = 0.35
const NOTIFICATION_GAP: float = 8.0
const DEFAULT_NOTIFICATION_TOP: float = 14.0

signal layout_changed

@onready var content_vbox: VBoxContainer = $VBoxContainer
@onready var clock_panel: PanelContainer = %ClockPanel
@onready var date_label: Label = %DateLabel
@onready var year_day_label: Label = %YearDayLabel
@onready var time_label: Label = %TimeLabel
@onready var event_badge: Label = %EventBadgeLabel
@onready var toast_panel: PanelContainer = %EventToastPanel
@onready var toast_title: Label = %ToastTitleLabel
@onready var toast_desc: Label = %ToastDescLabel

var _fade_tween: Tween = null
var _toast_tween: Tween = null


func _ready() -> void:
	add_to_group("clock_hud")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if toast_panel:
		toast_panel.visible = false
		toast_panel.resized.connect(_notify_layout_changed)
		toast_panel.visibility_changed.connect(_notify_layout_changed)
	if clock_panel:
		clock_panel.resized.connect(_notify_layout_changed)
	visibility_changed.connect(_notify_layout_changed)

	if TimeManager:
		TimeManager.time_system_unlocked.connect(_on_time_system_unlocked)
		TimeManager.time_state_loaded.connect(refresh)
		TimeManager.time_changed.connect(_on_time_changed)
		TimeManager.day_started.connect(_on_day_started)
		TimeManager.event_triggered.connect(_on_event_triggered)

	refresh()


func refresh() -> void:
	if not TimeManager or not TimeManager.is_time_active():
		visible = false
		_notify_layout_changed()
		return

	visible = true
	modulate.a = 1.0
	_update_labels()
	_notify_layout_changed()


## Returns the viewport Y coordinate directly below all visible ClockHUD panels
## so external notifications (such as Herbarium toasts) stack below without overlapping.
func get_notification_anchor_y(gap: float = NOTIFICATION_GAP) -> float:
	if not visible:
		return DEFAULT_NOTIFICATION_TOP
	var bottom_y: float = offset_top
	if clock_panel:
		bottom_y += maxf(clock_panel.size.y, clock_panel.get_combined_minimum_size().y)
	if toast_panel and toast_panel.visible:
		var sep: float = float(content_vbox.get_theme_constant("separation")) if content_vbox else 6.0
		bottom_y += sep + maxf(toast_panel.size.y, toast_panel.get_combined_minimum_size().y)
	return bottom_y + gap


func _notify_layout_changed() -> void:
	layout_changed.emit()


func _update_labels() -> void:
	if not TimeManager:
		return

	if date_label:
		date_label.text = TimeManager.get_short_date()
	if year_day_label:
		var yd_tpl: String = SkeinManager.get_ui_text("UI_CLOCK_YEAR_DAY", "Year %d · Day %d") if SkeinManager else "Year %d · Day %d"
		year_day_label.text = yd_tpl % [TimeManager.current_year, TimeManager.current_day]
	if time_label:
		time_label.text = TimeManager.get_formatted_time()

	if event_badge:
		var today_events: Array[Dictionary] = TimeManager.get_today_events()
		if today_events.is_empty():
			event_badge.visible = false
			event_badge.text = ""
		else:
			var titles: PackedStringArray = PackedStringArray()
			for ev in today_events:
				titles.append("★ " + str(ev.get("title", "Event")))
			event_badge.text = "\n".join(titles)
			event_badge.visible = true


func show_event_toast(title: String, description: String = "") -> void:
	if not toast_panel or not is_inside_tree():
		return
	if toast_title:
		toast_title.text = title
	if toast_desc:
		toast_desc.text = description
		toast_desc.visible = not description.is_empty()

	if _toast_tween:
		_toast_tween.kill()

	toast_panel.visible = true
	toast_panel.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(toast_panel, "modulate:a", 1.0, TOAST_FADE_DURATION)
	_toast_tween.tween_interval(TOAST_SHOW_DURATION)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, TOAST_FADE_DURATION)
	_toast_tween.tween_callback(toast_panel.hide)


func _on_time_system_unlocked() -> void:
	_update_labels()
	visible = true
	if _fade_tween:
		_fade_tween.kill()
	modulate.a = 0.0
	_fade_tween = create_tween()
	_fade_tween.tween_property(self, "modulate:a", 1.0, FADE_IN_DURATION)


func _on_time_changed(_hour: int, _minute: int) -> void:
	if not TimeManager or not TimeManager.is_time_active():
		return
	if not visible:
		visible = true
	if time_label:
		time_label.text = TimeManager.get_formatted_time()


func _on_day_started(_day: int, _season: int, _dom: int, _year: int, _weekday: int) -> void:
	if not TimeManager or not TimeManager.is_time_active():
		return
	_update_labels()
	var today_events: Array[Dictionary] = TimeManager.get_today_events()
	if today_events.is_empty():
		var morning_default: String = "A bright new morning begins."
		var morning_msg: String = (
			SkeinManager.get_ui_text("UI_CLOCK_MORNING_TOAST", morning_default)
			if SkeinManager
			else morning_default
		)
		show_event_toast(TimeManager.get_formatted_date(), morning_msg)


func _on_event_triggered(event: Dictionary) -> void:
	if not TimeManager or not TimeManager.is_time_active():
		return
	_update_labels()
	var title: String = "★ " + str(event.get("title", "Calendar Event"))
	var desc: String = str(event.get("description", ""))
	show_event_toast(title, desc)
