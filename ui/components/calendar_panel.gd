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
	day_label.text = "Meadow Season — Day 1\nAuto-save runs daily at 7:00 AM.\nRest in your bed anytime to save manually."
	schedule_label.text = (
		"Glider's Schedule:\n"
		+ "  • Morning (7:00 AM): Cottage Yard\n"
		+ "  • Afternoon (12:00 PM): Meadow Forage\n"
		+ "  • Evening (5:00 PM): Indoors at Cottage"
	)

	var glider: Node = get_tree().get_first_node_in_group("glider") if is_inside_tree() else null
	if glider and glider.has_method("get_schedule_label"):
		status_label.text = "Glider right now: " + str(glider.get_schedule_label())
	else:
		status_label.text = "Glider right now: Home Meadow"


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI
