class_name CalendarPanel
extends PanelContainer

## Wall calendar panel inside the Cozy Cottage.
## Shows the current day/auto-save note and Glider's daily schedule.

signal panel_closed

@onready var day_label: Label = %DayLabel
@onready var schedule_label: Label = %ScheduleLabel
@onready var status_label: Label = %StatusLabel
@onready var close_button: Button = %CloseButton

var is_open: bool = false
var _game_ui: GameUI = null


func _ready() -> void:
	add_to_group("calendar_panel")
	visible = false
	close_button.pressed.connect(close)
	if SkeinManager:
		var title_lbl: Node = get_node_or_null("MarginContainer/VBoxContainer/HeaderPanel/TitleLabel")
		if title_lbl:
			SkeinManager.bind_text(title_lbl, "UI_CALENDAR_TITLE")
		SkeinManager.bind_text(close_button, "UI_COMMON_CLOSE", close_button.text)
	_resolve_game_ui()


func _exit_tree() -> void:
	if is_open:
		is_open = false
		if _game_ui:
			_game_ui.set_modal_presentation(false)


func open() -> void:
	is_open = true
	visible = true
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
	var season_hdr: String = SkeinManager.get_ui_text("UI_CALENDAR_SEASON", "Meadow Season — Day 1") if SkeinManager else "Meadow Season — Day 1"
	day_label.text = "%s\nAuto-save runs daily at 7:00 AM.\nRest in your bed anytime to save manually." % season_hdr
	var sched_hdr: String = SkeinManager.get_ui_text("UI_CALENDAR_GLIDER_SCHEDULE", "Glider's Schedule") if SkeinManager else "Glider's Schedule"
	schedule_label.text = (
		"%s:\n" % sched_hdr
		+ "  • Morning (7:00 AM): Cottage Yard\n"
		+ "  • Afternoon (12:00 PM): Meadow Forage\n"
		+ "  • Evening (5:00 PM): Indoors at Cottage"
	)

	var prefix: String = SkeinManager.get_ui_text("UI_CALENDAR_GLIDER_PREFIX", "Glider right now: ") if SkeinManager else "Glider right now: "
	var glider: Node = get_tree().get_first_node_in_group("glider") if is_inside_tree() else null
	if glider and glider.has_method("get_schedule_label"):
		status_label.text = prefix + str(glider.get_schedule_label())
	else:
		var home_lbl: String = SkeinManager.get_ui_text("UI_GLIDER_SCHED_HOME", "Home Meadow") if SkeinManager else "Home Meadow"
		status_label.text = prefix + home_lbl


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI
