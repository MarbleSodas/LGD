class_name SettingsPanel
extends Control

## Reusable settings overlay for both the landing screen and the in-game pause menu.
## Manages Audio, Display & Gameplay, and Controls (live key rebinding).

signal closed

const TAB_AUDIO: int = 0
const TAB_DISPLAY: int = 1
const TAB_CONTROLS: int = 2

const AUDIO_ROWS: Array[Dictionary] = [
	{"bus": &"Master", "label": "Master Volume"},
	{"bus": &"Music", "label": "Music"},
	{"bus": &"SFX", "label": "Sound Effects"},
	{"bus": &"Ambience", "label": "Ambience"},
	{"bus": &"UI", "label": "UI Sounds"},
]

const WINDOW_MODE_OPTIONS: Array[Dictionary] = [
	{"id": "windowed", "label": "Windowed"},
	{"id": "fullscreen", "label": "Fullscreen"},
	{"id": "borderless", "label": "Borderless"},
]

const TEXT_SPEED_OPTIONS: Array[Dictionary] = [
	{"cps": 20.0, "label": "Slow"},
	{"cps": 35.0, "label": "Normal"},
	{"cps": 60.0, "label": "Fast"},
	{"cps": 0.0, "label": "Instant"},
]

@onready var close_button: TextureButton = $CenterContainer/Panel/MarginContainer/VBoxContainer/HeaderPanel/Header/CloseButton
@onready var audio_tab_btn: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/TabBar/AudioTabButton
@onready var display_tab_btn: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/TabBar/DisplayTabButton
@onready var controls_tab_btn: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/TabBar/ControlsTabButton

@onready var audio_section: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/AudioSection
@onready var display_section: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/DisplaySection
@onready var controls_section: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/ControlsSection

@onready var window_mode_option: OptionButton = (
	$CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/DisplaySection/WindowModeRow/WindowModeOption
)
@onready var vsync_check: CheckButton = (
	$CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/DisplaySection/VsyncRow/VsyncCheck
)
@onready var text_speed_option: OptionButton = (
	$CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/DisplaySection/TextSpeedRow/TextSpeedOption
)

@onready var controls_list: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/ControlsSection/ControlsList
@onready var reset_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/Footer/ResetButton
@onready var done_button: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/Footer/DoneButton

var _current_tab: int = TAB_AUDIO
var _audio_sliders: Dictionary = {} # bus_name -> HSlider
var _audio_value_labels: Dictionary = {} # bus_name -> Label
var _keybind_buttons: Dictionary = {} # action_name -> Button
var _listening_action: StringName = &""
var _suppress_signals: bool = false


func _ready() -> void:
	visible = false
	_build_audio_rows()
	_populate_display_options()
	_build_control_rows()

	close_button.pressed.connect(close)
	done_button.pressed.connect(close)
	reset_button.pressed.connect(_on_reset_pressed)

	audio_tab_btn.pressed.connect(func() -> void: _select_tab(TAB_AUDIO))
	display_tab_btn.pressed.connect(func() -> void: _select_tab(TAB_DISPLAY))
	controls_tab_btn.pressed.connect(func() -> void: _select_tab(TAB_CONTROLS))

	window_mode_option.item_selected.connect(_on_window_mode_selected)
	vsync_check.toggled.connect(_on_vsync_toggled)
	text_speed_option.item_selected.connect(_on_text_speed_selected)

	if SkeinManager:
		var title_lbl: Node = get_node_or_null("CenterContainer/Panel/MarginContainer/VBoxContainer/HeaderPanel/Header/Title")
		var wm_lbl: Node = get_node_or_null("CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/DisplaySection/WindowModeRow/Label")
		var vs_lbl: Node = get_node_or_null("CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/DisplaySection/VsyncRow/Label")
		var ts_lbl: Node = get_node_or_null("CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/DisplaySection/TextSpeedRow/Label")
		var hint_lbl: Node = get_node_or_null("CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/ControlsSection/HintLabel")
		if title_lbl:
			SkeinManager.bind_text(title_lbl, "UI_SETTINGS_TITLE")
		SkeinManager.bind_text(audio_tab_btn, "UI_SETTINGS_AUDIO")
		SkeinManager.bind_text(display_tab_btn, "UI_SETTINGS_DISPLAY")
		SkeinManager.bind_text(controls_tab_btn, "UI_SETTINGS_CONTROLS")
		if wm_lbl:
			SkeinManager.bind_text(wm_lbl, "UI_SETTINGS_WINDOW_MODE")
		if vs_lbl:
			SkeinManager.bind_text(vs_lbl, "UI_SETTINGS_VSYNC")
		SkeinManager.bind_text(vsync_check, "UI_SETTINGS_ON")
		if ts_lbl:
			SkeinManager.bind_text(ts_lbl, "UI_SETTINGS_TEXT_SPEED")
		if hint_lbl:
			SkeinManager.bind_text(hint_lbl, "UI_SETTINGS_REBIND_HINT")
		SkeinManager.bind_text(reset_button, "UI_SETTINGS_RESET")
		SkeinManager.bind_text(done_button, "UI_SETTINGS_DONE")

	_select_tab(TAB_AUDIO)
	_sync_from_manager()


func open(initial_tab: int = TAB_AUDIO) -> void:
	_listening_action = &""
	_sync_from_manager()
	_select_tab(initial_tab)
	visible = true


func close() -> void:
	if not visible:
		return
	_listening_action = &""
	visible = false
	closed.emit()


func is_listening_for_key() -> bool:
	return _listening_action != &""


func _input(event: InputEvent) -> void:
	if not visible:
		return

	if _listening_action != &"":
		if event is InputEventKey and event.pressed and not event.echo:
			var key_event := event as InputEventKey
			var keycode: Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
			if keycode == KEY_ESCAPE:
				_cancel_listening()
			elif SettingsManager:
				var action_to_bind := _listening_action
				_listening_action = &""
				SettingsManager.rebind_action(action_to_bind, keycode)
				_refresh_keybind_labels()
			get_viewport().set_input_as_handled()
		return

	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _select_tab(tab_index: int) -> void:
	_cancel_listening()
	_current_tab = tab_index
	audio_section.visible = (tab_index == TAB_AUDIO)
	display_section.visible = (tab_index == TAB_DISPLAY)
	controls_section.visible = (tab_index == TAB_CONTROLS)

	var active_mod := Color(1.0, 0.94, 0.78, 1.0)
	var inactive_mod := Color(0.88, 0.84, 0.78, 1.0)
	audio_tab_btn.modulate = active_mod if tab_index == TAB_AUDIO else inactive_mod
	display_tab_btn.modulate = active_mod if tab_index == TAB_DISPLAY else inactive_mod
	controls_tab_btn.modulate = active_mod if tab_index == TAB_CONTROLS else inactive_mod


func _build_audio_rows() -> void:
	for child in audio_section.get_children():
		child.queue_free()
	_audio_sliders.clear()
	_audio_value_labels.clear()

	var slider_bg := StyleBoxFlat.new()
	slider_bg.bg_color = Color(0.929412, 0.847059, 0.690196, 1.0)
	slider_bg.border_width_left = 1
	slider_bg.border_width_top = 1
	slider_bg.border_width_right = 1
	slider_bg.border_width_bottom = 1
	slider_bg.border_color = Color(0.521569, 0.368627, 0.27451, 1.0)
	slider_bg.set_corner_radius_all(3)
	slider_bg.content_margin_top = 4.0
	slider_bg.content_margin_bottom = 4.0

	var slider_fill := StyleBoxFlat.new()
	slider_fill.bg_color = Color(0.596078, 0.768627, 0.482353, 1.0)
	slider_fill.set_corner_radius_all(3)

	for row_data in AUDIO_ROWS:
		var bus_name: StringName = row_data["bus"]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)

		var lbl := Label.new()
		lbl.text = row_data["label"]
		lbl.custom_minimum_size = Vector2(128, 0)
		row.add_child(lbl)

		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 100.0
		slider.step = 1.0
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.add_theme_stylebox_override("slider", slider_bg)
		slider.add_theme_stylebox_override("grabber_area", slider_fill)
		slider.add_theme_stylebox_override("grabber_area_highlight", slider_fill)
		slider.value_changed.connect(
			func(val: float) -> void: _on_audio_slider_changed(bus_name, val)
		)
		row.add_child(slider)

		var pct_lbl := Label.new()
		pct_lbl.custom_minimum_size = Vector2(44, 0)
		pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(pct_lbl)

		audio_section.add_child(row)
		_audio_sliders[bus_name] = slider
		_audio_value_labels[bus_name] = pct_lbl


func _populate_display_options() -> void:
	window_mode_option.clear()
	for opt in WINDOW_MODE_OPTIONS:
		window_mode_option.add_item(opt["label"])

	text_speed_option.clear()
	for opt in TEXT_SPEED_OPTIONS:
		text_speed_option.add_item(opt["label"])


func _build_control_rows() -> void:
	for child in controls_list.get_children():
		child.queue_free()
	_keybind_buttons.clear()

	if not SettingsManager:
		return

	for entry in SettingsManager.REBINDABLE_ACTIONS:
		var action_name: StringName = entry["action"]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)

		var lbl := Label.new()
		lbl.text = entry["label"]
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(110, 28)
		btn.pressed.connect(func() -> void: _start_listening(action_name))
		row.add_child(btn)

		controls_list.add_child(row)
		_keybind_buttons[action_name] = btn


func _sync_from_manager() -> void:
	if not SettingsManager:
		return
	_suppress_signals = true

	for bus_name in _audio_sliders:
		var linear: float = SettingsManager.get_bus_volume(bus_name)
		var pct: int = int(round(linear * 100.0))
		(_audio_sliders[bus_name] as HSlider).value = pct
		(_audio_value_labels[bus_name] as Label).text = "%d%%" % pct

	var mode_idx: int = 0
	for i in range(WINDOW_MODE_OPTIONS.size()):
		if WINDOW_MODE_OPTIONS[i]["id"] == SettingsManager.window_mode:
			mode_idx = i
			break
	window_mode_option.select(mode_idx)

	vsync_check.button_pressed = SettingsManager.vsync_enabled
	var on_txt: String = SkeinManager.get_ui_text("UI_SETTINGS_ON", "On") if SkeinManager else "On"
	var off_txt: String = SkeinManager.get_ui_text("UI_SETTINGS_OFF", "Off") if SkeinManager else "Off"
	vsync_check.text = on_txt if SettingsManager.vsync_enabled else off_txt

	var speed_idx: int = 1
	for i in range(TEXT_SPEED_OPTIONS.size()):
		if is_equal_approx(float(TEXT_SPEED_OPTIONS[i]["cps"]), SettingsManager.text_speed_cps):
			speed_idx = i
			break
	text_speed_option.select(speed_idx)

	_refresh_keybind_labels()
	_suppress_signals = false


func _refresh_keybind_labels() -> void:
	if not SettingsManager:
		return
	for action_name in _keybind_buttons:
		var btn: Button = _keybind_buttons[action_name]
		if action_name == _listening_action:
			btn.text = "Press key..."
		else:
			btn.text = SettingsManager.get_action_key_label(action_name)


func _start_listening(action_name: StringName) -> void:
	_listening_action = action_name
	_refresh_keybind_labels()


func _cancel_listening() -> void:
	if _listening_action == &"":
		return
	_listening_action = &""
	_refresh_keybind_labels()


func _on_audio_slider_changed(bus_name: StringName, value: float) -> void:
	var pct := int(round(value))
	if _audio_value_labels.has(bus_name):
		(_audio_value_labels[bus_name] as Label).text = "%d%%" % pct
	if _suppress_signals or not SettingsManager:
		return
	SettingsManager.set_bus_volume(bus_name, value / 100.0)


func _on_window_mode_selected(index: int) -> void:
	if _suppress_signals or not SettingsManager:
		return
	if index >= 0 and index < WINDOW_MODE_OPTIONS.size():
		SettingsManager.set_window_mode(WINDOW_MODE_OPTIONS[index]["id"])


func _on_vsync_toggled(toggled_on: bool) -> void:
	var on_txt: String = SkeinManager.get_ui_text("UI_SETTINGS_ON", "On") if SkeinManager else "On"
	var off_txt: String = SkeinManager.get_ui_text("UI_SETTINGS_OFF", "Off") if SkeinManager else "Off"
	vsync_check.text = on_txt if toggled_on else off_txt
	if _suppress_signals or not SettingsManager:
		return
	SettingsManager.set_vsync_enabled(toggled_on)


func _on_text_speed_selected(index: int) -> void:
	if _suppress_signals or not SettingsManager:
		return
	if index >= 0 and index < TEXT_SPEED_OPTIONS.size():
		SettingsManager.set_text_speed(float(TEXT_SPEED_OPTIONS[index]["cps"]))


func _on_reset_pressed() -> void:
	_listening_action = &""
	if SettingsManager:
		SettingsManager.reset_to_defaults()
	_sync_from_manager()
