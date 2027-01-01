class_name SettingsPanel
extends Control

## Reusable settings overlay for both the landing screen and the in-game pause menu.
## Manages Audio, Display & Gameplay, and Controls (live key rebinding).

signal closed

const TAB_AUDIO: int = 0
const TAB_DISPLAY: int = 1
const TAB_CONTROLS: int = 2
const TAB_DEV: int = 3

const DEV_SPEED_OPTIONS: Array[Dictionary] = [
	{"mult": 1.0, "label": "1x (Normal)"},
	{"mult": 2.0, "label": "2x"},
	{"mult": 3.0, "label": "3x"},
	{"mult": 5.0, "label": "5x"},
]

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
@onready var dev_tab_btn: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/TabBar/DevTabButton

@onready var audio_section: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/AudioSection
@onready var display_section: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/DisplaySection
@onready var controls_section: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/ControlsSection
@onready var dev_section: VBoxContainer = $CenterContainer/Panel/MarginContainer/VBoxContainer/ScrollContainer/Sections/DevSection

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

# Dev tab controls (built dynamically inside DevSection)
var _dev_mode_check: CheckButton = null
var _dev_hint_label: Label = null
var _dev_live_box: VBoxContainer = null
var _dev_time_status_label: Label = null
var _dev_unlock_time_btn: Button = null
var _dev_pause_time_check: CheckButton = null
var _dev_time_scale_slider: HSlider = null
var _dev_time_scale_label: Label = null
var _dev_free_build_check: CheckButton = null
var _dev_instant_grow_check: CheckButton = null
var _dev_overlay_check: CheckButton = null
var _dev_speed_option: OptionButton = null
var _dev_feedback_label: Label = null


func _ready() -> void:
	visible = false
	_build_audio_rows()
	_populate_display_options()
	_build_control_rows()
	_build_dev_section()

	close_button.pressed.connect(close)
	done_button.pressed.connect(close)
	reset_button.pressed.connect(_on_reset_pressed)

	audio_tab_btn.pressed.connect(func() -> void: _select_tab(TAB_AUDIO))
	display_tab_btn.pressed.connect(func() -> void: _select_tab(TAB_DISPLAY))
	controls_tab_btn.pressed.connect(func() -> void: _select_tab(TAB_CONTROLS))
	dev_tab_btn.pressed.connect(func() -> void: _select_tab(TAB_DEV))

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
	dev_section.visible = (tab_index == TAB_DEV)

	var active_mod := Color(1.0, 0.94, 0.78, 1.0)
	var inactive_mod := Color(0.88, 0.84, 0.78, 1.0)
	audio_tab_btn.modulate = active_mod if tab_index == TAB_AUDIO else inactive_mod
	display_tab_btn.modulate = active_mod if tab_index == TAB_DISPLAY else inactive_mod
	controls_tab_btn.modulate = active_mod if tab_index == TAB_CONTROLS else inactive_mod
	dev_tab_btn.modulate = active_mod if tab_index == TAB_DEV else inactive_mod
	if tab_index == TAB_DEV:
		_sync_dev_section()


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
	_sync_dev_section()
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


# ------------------------------------------------------------------------------
# Dev Tab UI & Actions
# ------------------------------------------------------------------------------

func _build_dev_section() -> void:
	for child in dev_section.get_children():
		child.queue_free()

	# Master Developer Mode toggle row
	var toggle_row := HBoxContainer.new()
	toggle_row.add_theme_constant_override("separation", 10)
	var toggle_lbl := Label.new()
	toggle_lbl.text = "Developer Mode"
	toggle_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toggle_row.add_child(toggle_lbl)

	_dev_mode_check = CheckButton.new()
	_dev_mode_check.name = "DevModeCheck"
	_dev_mode_check.toggled.connect(_on_dev_mode_toggled)
	toggle_row.add_child(_dev_mode_check)
	dev_section.add_child(toggle_row)

	_dev_hint_label = Label.new()
	_dev_hint_label.add_theme_color_override("font_color", Color(0.478431, 0.388235, 0.333333, 1.0))
	_dev_hint_label.add_theme_font_size_override("font_size", 12)
	_dev_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dev_section.add_child(_dev_hint_label)

	_dev_live_box = VBoxContainer.new()
	_dev_live_box.name = "DevLiveControls"
	_dev_live_box.add_theme_constant_override("separation", 8)
	dev_section.add_child(_dev_live_box)

	var console_btn := Button.new()
	console_btn.name = "OpenConsoleButton"
	console_btn.text = "Open Dev Console (` or F1)"
	console_btn.pressed.connect(_on_open_console_pressed)
	_dev_live_box.add_child(console_btn)

	_dev_live_box.add_child(HSeparator.new())
	_add_dev_time_controls(_dev_live_box)
	_dev_live_box.add_child(HSeparator.new())
	_add_dev_gameplay_controls(_dev_live_box)
	_dev_live_box.add_child(HSeparator.new())
	_add_dev_quick_grant_controls(_dev_live_box)

	_dev_feedback_label = Label.new()
	_dev_feedback_label.add_theme_color_override("font_color", Color(0.28, 0.48, 0.24, 1.0))
	_dev_feedback_label.add_theme_font_size_override("font_size", 12)
	_dev_feedback_label.visible = false
	_dev_live_box.add_child(_dev_feedback_label)


func _add_dev_time_controls(parent: VBoxContainer) -> void:
	var header := Label.new()
	header.text = "Time Manipulation"
	header.add_theme_font_size_override("font_size", 14)
	parent.add_child(header)

	_dev_time_status_label = Label.new()
	_dev_time_status_label.add_theme_color_override("font_color", Color(0.478431, 0.388235, 0.333333, 1.0))
	_dev_time_status_label.add_theme_font_size_override("font_size", 12)
	parent.add_child(_dev_time_status_label)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	_dev_unlock_time_btn = Button.new()
	_dev_unlock_time_btn.text = "Unlock Time"
	_dev_unlock_time_btn.pressed.connect(_on_dev_unlock_time_pressed)
	top_row.add_child(_dev_unlock_time_btn)

	_dev_pause_time_check = CheckButton.new()
	_dev_pause_time_check.text = "Pause Clock"
	_dev_pause_time_check.toggled.connect(_on_dev_pause_time_toggled)
	top_row.add_child(_dev_pause_time_check)
	parent.add_child(top_row)

	var scale_row := HBoxContainer.new()
	scale_row.add_theme_constant_override("separation", 8)
	var scale_lbl := Label.new()
	scale_lbl.text = "Time Scale"
	scale_lbl.custom_minimum_size = Vector2(82, 0)
	scale_row.add_child(scale_lbl)

	_dev_time_scale_slider = HSlider.new()
	_dev_time_scale_slider.min_value = 0.5
	_dev_time_scale_slider.max_value = 60.0
	_dev_time_scale_slider.step = 0.5
	_dev_time_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dev_time_scale_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dev_time_scale_slider.value_changed.connect(_on_dev_time_scale_changed)
	scale_row.add_child(_dev_time_scale_slider)

	_dev_time_scale_label = Label.new()
	_dev_time_scale_label.custom_minimum_size = Vector2(48, 0)
	_dev_time_scale_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	scale_row.add_child(_dev_time_scale_label)
	parent.add_child(scale_row)

	var presets_row := HBoxContainer.new()
	presets_row.add_theme_constant_override("separation", 6)
	for mult in [1.0, 5.0, 20.0, 60.0]:
		var btn := Button.new()
		btn.text = "%dx" % int(mult)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void: _set_dev_time_scale(mult))
		presets_row.add_child(btn)
	parent.add_child(presets_row)

	var jump_row := HBoxContainer.new()
	jump_row.add_theme_constant_override("separation", 6)
	_add_dev_action_btn(jump_row, "+1 Hour", func() -> void: _run_dev_cmd("time add 1h"))
	_add_dev_action_btn(jump_row, "+1 Day", func() -> void: _run_dev_cmd("time nextday"))
	_add_dev_action_btn(jump_row, "+1 Season", func() -> void: _run_dev_cmd("time nextseason"))
	parent.add_child(jump_row)

	var tod_row := HBoxContainer.new()
	tod_row.add_theme_constant_override("separation", 6)
	_add_dev_action_btn(tod_row, "6 AM", func() -> void: _run_dev_cmd("time set 6 0"))
	_add_dev_action_btn(tod_row, "Noon", func() -> void: _run_dev_cmd("time set 12 0"))
	_add_dev_action_btn(tod_row, "Firefly 3 PM", func() -> void: _run_dev_cmd("time set 15 0"))
	parent.add_child(tod_row)


func _add_dev_gameplay_controls(parent: VBoxContainer) -> void:
	var header := Label.new()
	header.text = "Testing Cheats"
	header.add_theme_font_size_override("font_size", 14)
	parent.add_child(header)

	_dev_free_build_check = _add_dev_toggle_row(parent, "Free Build (No Costs)", _on_dev_free_build_toggled)
	_dev_instant_grow_check = _add_dev_toggle_row(parent, "Instant Plant Growth", _on_dev_instant_grow_toggled)
	_dev_overlay_check = _add_dev_toggle_row(parent, "Debug Overlay (F3)", _on_dev_overlay_toggled)

	var speed_row := HBoxContainer.new()
	speed_row.add_theme_constant_override("separation", 10)
	var speed_lbl := Label.new()
	speed_lbl.text = "Player Speed"
	speed_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speed_row.add_child(speed_lbl)

	_dev_speed_option = OptionButton.new()
	_dev_speed_option.custom_minimum_size = Vector2(140, 28)
	for opt in DEV_SPEED_OPTIONS:
		_dev_speed_option.add_item(opt["label"])
	_dev_speed_option.item_selected.connect(_on_dev_speed_selected)
	speed_row.add_child(_dev_speed_option)
	parent.add_child(speed_row)


func _add_dev_quick_grant_controls(parent: VBoxContainer) -> void:
	var header := Label.new()
	header.text = "Quick Grants"
	header.add_theme_font_size_override("font_size", 14)
	parent.add_child(header)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_add_dev_action_btn(row, "Starter Pack", _on_dev_starter_pack_pressed)
	_add_dev_action_btn(row, "Unlock All", func() -> void: _run_dev_cmd("unlock all"))
	_add_dev_action_btn(row, "Grow Plants", func() -> void: _run_dev_cmd("grow"))
	parent.add_child(row)


func _add_dev_toggle_row(parent: VBoxContainer, label_text: String, callback: Callable) -> CheckButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lbl)

	var chk := CheckButton.new()
	chk.toggled.connect(callback)
	row.add_child(chk)
	parent.add_child(row)
	return chk


func _add_dev_action_btn(parent: HBoxContainer, text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.pressed.connect(callback)
	parent.add_child(btn)
	return btn


func _sync_dev_section() -> void:
	if _dev_mode_check == null or not SettingsManager:
		return
	var prev_suppress: bool = _suppress_signals
	_suppress_signals = true

	var enabled: bool = SettingsManager.dev_mode_enabled
	var world_loaded: bool = GameState != null and GameState.is_world_loaded
	var on_txt: String = SkeinManager.get_ui_text("UI_SETTINGS_ON", "On") if SkeinManager else "On"
	var off_txt: String = SkeinManager.get_ui_text("UI_SETTINGS_OFF", "Off") if SkeinManager else "Off"

	_dev_mode_check.button_pressed = enabled
	_dev_mode_check.text = on_txt if enabled else off_txt

	if not enabled:
		_dev_hint_label.text = "Enable Developer Mode to unlock time controls, testing cheats, and the in-game console (` or F1)."
	elif not world_loaded:
		_dev_hint_label.text = "Developer Mode is ON. Load a world to use live time controls, cheats, and the console (` or F1)."
	else:
		_dev_hint_label.text = "Press ` (backtick) or F1 during gameplay to toggle the Developer Console."

	_dev_live_box.visible = enabled and world_loaded
	if _dev_live_box.visible:
		_sync_dev_live_controls(on_txt, off_txt)

	_suppress_signals = prev_suppress


func _sync_dev_live_controls(on_txt: String, off_txt: String) -> void:
	if TimeManager:
		var state_txt: String = "Locked"
		if TimeManager.is_unlocked:
			state_txt = "Paused" if TimeManager.is_time_paused else ("%.1fx" % TimeManager.time_scale)
		_dev_time_status_label.text = "%s · %s (Day %d) [%s]" % [
			TimeManager.get_formatted_date(),
			TimeManager.get_formatted_time(),
			TimeManager.current_day,
			state_txt,
		]
		_dev_unlock_time_btn.disabled = TimeManager.is_unlocked
		_dev_unlock_time_btn.text = "Time Unlocked" if TimeManager.is_unlocked else "Unlock Time"
		_dev_pause_time_check.button_pressed = TimeManager.is_time_paused
		_dev_time_scale_slider.value = clampf(TimeManager.time_scale, _dev_time_scale_slider.min_value, _dev_time_scale_slider.max_value)
		_dev_time_scale_label.text = "%.1fx" % TimeManager.time_scale

	if DevModeManager:
		_dev_free_build_check.button_pressed = DevModeManager.free_build
		_dev_free_build_check.text = on_txt if DevModeManager.free_build else off_txt
		_dev_instant_grow_check.button_pressed = DevModeManager.instant_grow
		_dev_instant_grow_check.text = on_txt if DevModeManager.instant_grow else off_txt
		var ov_on: bool = DevModeManager.is_debug_overlay_enabled()
		_dev_overlay_check.button_pressed = ov_on
		_dev_overlay_check.text = on_txt if ov_on else off_txt

		var speed_idx: int = 0
		for i in range(DEV_SPEED_OPTIONS.size()):
			if is_equal_approx(float(DEV_SPEED_OPTIONS[i]["mult"]), DevModeManager.player_speed_multiplier):
				speed_idx = i
				break
		_dev_speed_option.select(speed_idx)


func _on_dev_mode_toggled(toggled_on: bool) -> void:
	if _suppress_signals or not SettingsManager:
		return
	SettingsManager.set_dev_mode_enabled(toggled_on)
	_sync_dev_section()


func _on_open_console_pressed() -> void:
	close()
	var parent_node: Node = get_parent()
	if parent_node != null and parent_node.has_method("resume"):
		parent_node.call("resume")
	if DevModeManager:
		DevModeManager.open_console()


func _on_dev_unlock_time_pressed() -> void:
	_run_dev_cmd("time unlock")


func _on_dev_pause_time_toggled(toggled_on: bool) -> void:
	if _suppress_signals or not TimeManager:
		return
	TimeManager.is_time_paused = toggled_on
	_sync_dev_section()


func _on_dev_time_scale_changed(value: float) -> void:
	if _dev_time_scale_label:
		_dev_time_scale_label.text = "%.1fx" % value
	if _suppress_signals or not TimeManager:
		return
	TimeManager.time_scale = value
	_sync_dev_section()


func _set_dev_time_scale(mult: float) -> void:
	if not TimeManager:
		return
	TimeManager.time_scale = mult
	_sync_dev_section()


func _on_dev_free_build_toggled(toggled_on: bool) -> void:
	if _suppress_signals or not DevModeManager:
		return
	DevModeManager.set_free_build(toggled_on)
	_sync_dev_section()


func _on_dev_instant_grow_toggled(toggled_on: bool) -> void:
	if _suppress_signals or not DevModeManager:
		return
	DevModeManager.set_instant_grow(toggled_on)
	_sync_dev_section()


func _on_dev_overlay_toggled(toggled_on: bool) -> void:
	if _suppress_signals or not DevModeManager:
		return
	DevModeManager.set_debug_overlay_enabled(toggled_on)
	_sync_dev_section()


func _on_dev_speed_selected(index: int) -> void:
	if _suppress_signals or not DevModeManager:
		return
	if index >= 0 and index < DEV_SPEED_OPTIONS.size():
		DevModeManager.set_player_speed_multiplier(float(DEV_SPEED_OPTIONS[index]["mult"]))


func _on_dev_starter_pack_pressed() -> void:
	if not DevModeManager:
		return
	var count: int = DevModeManager.grant_starter_pack()
	_show_dev_feedback("Granted starter pack (%d resource types)." % count)


func _run_dev_cmd(command: String) -> void:
	if not DevModeManager:
		return
	var res: Dictionary = DevModeManager.execute_command(command)
	var lines: Array = res.get("lines", [])
	if not lines.is_empty() and lines[0] is Dictionary:
		_show_dev_feedback(str(lines[0].get("text", "")))
	_sync_dev_section()


func _show_dev_feedback(msg: String) -> void:
	if _dev_feedback_label == null:
		return
	_dev_feedback_label.text = msg
	_dev_feedback_label.visible = not msg.is_empty()
