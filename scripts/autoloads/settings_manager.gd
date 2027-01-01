extends Node

## Central settings service for audio, display, gameplay, and keybindings.
## Persists user preferences to [code]user://settings.cfg[/code] via ConfigFile.

signal settings_changed
signal keybind_changed(action_name: StringName)
signal dev_mode_changed(enabled: bool)

const DEFAULT_SETTINGS_PATH: String = "user://settings.cfg"

const WINDOW_MODE_WINDOWED: String = "windowed"
const WINDOW_MODE_FULLSCREEN: String = "fullscreen"
const WINDOW_MODE_BORDERLESS: String = "borderless"
const VALID_WINDOW_MODES: Array[String] = [
	WINDOW_MODE_WINDOWED,
	WINDOW_MODE_FULLSCREEN,
	WINDOW_MODE_BORDERLESS,
]

const TEXT_SPEED_SLOW: float = 20.0
const TEXT_SPEED_NORMAL: float = 35.0
const TEXT_SPEED_FAST: float = 60.0
const TEXT_SPEED_INSTANT: float = 0.0

## Ordered list of user-rebindable actions shown in the Controls tab.
const REBINDABLE_ACTIONS: Array[Dictionary] = [
	{"action": &"Up", "label": "Move Up", "default_key": KEY_W},
	{"action": &"Down", "label": "Move Down", "default_key": KEY_S},
	{"action": &"Left", "label": "Move Left", "default_key": KEY_A},
	{"action": &"Right", "label": "Move Right", "default_key": KEY_D},
	{"action": &"sprint", "label": "Sprint", "default_key": KEY_SHIFT},
	{"action": &"harvest", "label": "Interact / Harvest", "default_key": KEY_E},
	{"action": &"toggle_inventory", "label": "Inventory", "default_key": KEY_TAB},
	{"action": &"toggle_delete_mode", "label": "Dismantle", "default_key": KEY_F},
	{"action": &"toggle_build_menu", "label": "Build Menu", "default_key": KEY_Q},
	{"action": &"rotate_build", "label": "Rotate Build", "default_key": KEY_R},
	{"action": &"toggle_herbarium", "label": "Herbarium", "default_key": KEY_J},
]

const AUDIO_BUS_DEFAULTS: Dictionary = {
	&"Master": 1.0,
	&"Music": 0.85,
	&"SFX": 1.0,
	&"Ambience": 0.85,
	&"UI": 1.0,
}

## Path used for ConfigFile persistence (overridable in unit tests).
var settings_path: String = DEFAULT_SETTINGS_PATH

var window_mode: String = WINDOW_MODE_WINDOWED
var vsync_enabled: bool = true
var text_speed_cps: float = TEXT_SPEED_NORMAL
var dev_mode_enabled: bool = false

var _bus_volumes: Dictionary = {}
var _keybinds: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_defaults()
	load_settings()


func _init_defaults() -> void:
	_bus_volumes.clear()
	for bus_name in AUDIO_BUS_DEFAULTS:
		_bus_volumes[bus_name] = AUDIO_BUS_DEFAULTS[bus_name]

	_keybinds.clear()
	for entry in REBINDABLE_ACTIONS:
		var action_name: StringName = entry["action"]
		_keybinds[action_name] = entry["default_key"]

	window_mode = WINDOW_MODE_WINDOWED
	vsync_enabled = true
	text_speed_cps = TEXT_SPEED_NORMAL
	dev_mode_enabled = false


# ------------------------------------------------------------------------------
# Audio settings
# ------------------------------------------------------------------------------

func get_bus_volume(bus_name: StringName) -> float:
	if _bus_volumes.has(bus_name):
		return float(_bus_volumes[bus_name])
	if AudioManager:
		return AudioManager.get_bus_volume_linear(bus_name)
	return 1.0


func set_bus_volume(bus_name: StringName, linear_volume: float, persist: bool = true) -> void:
	var clamped := clampf(linear_volume, 0.0, 1.0)
	_bus_volumes[bus_name] = clamped
	if AudioManager:
		AudioManager.set_bus_volume_linear(bus_name, clamped)
	if persist:
		save_settings()
	settings_changed.emit()


# ------------------------------------------------------------------------------
# Display settings
# ------------------------------------------------------------------------------

func set_window_mode(mode: String, persist: bool = true) -> void:
	if mode not in VALID_WINDOW_MODES:
		mode = WINDOW_MODE_WINDOWED
	window_mode = mode
	_apply_window_mode()
	if persist:
		save_settings()
	settings_changed.emit()


func set_vsync_enabled(enabled: bool, persist: bool = true) -> void:
	vsync_enabled = enabled
	_apply_vsync()
	if persist:
		save_settings()
	settings_changed.emit()


func _apply_window_mode() -> void:
	if _is_headless():
		return
	match window_mode:
		WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		WINDOW_MODE_BORDERLESS:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		_:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)


func _apply_vsync() -> void:
	if _is_headless():
		return
	var mode := DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED
	DisplayServer.window_set_vsync_mode(mode)


func _is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


# ------------------------------------------------------------------------------
# Gameplay settings
# ------------------------------------------------------------------------------

func set_text_speed(chars_per_second: float, persist: bool = true) -> void:
	text_speed_cps = maxf(chars_per_second, 0.0)
	if persist:
		save_settings()
	settings_changed.emit()


func set_dev_mode_enabled(enabled: bool, persist: bool = true) -> void:
	var changed: bool = dev_mode_enabled != enabled
	dev_mode_enabled = enabled
	if persist:
		save_settings()
	if changed:
		dev_mode_changed.emit(dev_mode_enabled)
	settings_changed.emit()


# ------------------------------------------------------------------------------
# Keybindings
# ------------------------------------------------------------------------------

func get_action_keycode(action_name: StringName) -> Key:
	if _keybinds.has(action_name):
		return _keybinds[action_name] as Key
	if InputMap.has_action(action_name):
		for event in InputMap.action_get_events(action_name):
			if event is InputEventKey:
				var key_event := event as InputEventKey
				if key_event.physical_keycode != KEY_NONE:
					return key_event.physical_keycode
				if key_event.keycode != KEY_NONE:
					return key_event.keycode
	return KEY_NONE


func get_action_key_label(action_name: StringName) -> String:
	var keycode := get_action_keycode(action_name)
	if keycode == KEY_NONE:
		return "Unbound"
	return OS.get_keycode_string(keycode)


func rebind_action(action_name: StringName, physical_keycode: Key, persist: bool = true) -> bool:
	if physical_keycode == KEY_NONE or physical_keycode == KEY_ESCAPE:
		return false
	if not InputMap.has_action(action_name):
		return false

	_keybinds[action_name] = physical_keycode
	_apply_action_keybind(action_name, physical_keycode)
	if persist:
		save_settings()
	keybind_changed.emit(action_name)
	settings_changed.emit()
	return true


func format_action_prompt(action_name: StringName, template: String) -> String:
	var key_label := get_action_key_label(action_name)
	if template.begins_with("["):
		var close_idx := template.find("]")
		if close_idx > 0:
			return "[%s]%s" % [key_label, template.substr(close_idx + 1)]
	return "[%s] %s" % [key_label, template]


func _apply_action_keybind(action_name: StringName, physical_keycode: Key) -> void:
	if not InputMap.has_action(action_name):
		return

	var preserved_events: Array[InputEvent] = []
	for event in InputMap.action_get_events(action_name):
		if event != null and not (event is InputEventKey):
			preserved_events.append(event)

	InputMap.action_erase_events(action_name)
	for event in preserved_events:
		InputMap.action_add_event(action_name, event)

	var new_event := InputEventKey.new()
	new_event.physical_keycode = physical_keycode
	InputMap.action_add_event(action_name, new_event)


# ------------------------------------------------------------------------------
# Persistence & Reset
# ------------------------------------------------------------------------------

func apply_all() -> void:
	for bus_name in _bus_volumes:
		if AudioManager:
			AudioManager.set_bus_volume_linear(bus_name, float(_bus_volumes[bus_name]))
	_apply_window_mode()
	_apply_vsync()
	for action_name in _keybinds:
		_apply_action_keybind(action_name, _keybinds[action_name] as Key)


func save_settings() -> Error:
	var cfg := ConfigFile.new()

	for bus_name in _bus_volumes:
		cfg.set_value("audio", String(bus_name), float(_bus_volumes[bus_name]))

	cfg.set_value("display", "window_mode", window_mode)
	cfg.set_value("display", "vsync_enabled", vsync_enabled)
	cfg.set_value("gameplay", "text_speed_cps", text_speed_cps)
	cfg.set_value("dev", "dev_mode_enabled", dev_mode_enabled)

	for action_name in _keybinds:
		cfg.set_value("controls", String(action_name), int(_keybinds[action_name]))

	var err := cfg.save(settings_path)
	if err != OK:
		push_warning("SettingsManager: Failed to save settings to '%s' (%s)." % [settings_path, error_string(err)])
	return err


func load_settings() -> Error:
	var cfg := ConfigFile.new()
	var err := cfg.load(settings_path)
	if err != OK:
		# First run or missing file — apply clean defaults without warning
		apply_all()
		return err

	for bus_name in AUDIO_BUS_DEFAULTS:
		var default_val: float = AUDIO_BUS_DEFAULTS[bus_name]
		_bus_volumes[bus_name] = clampf(
			float(cfg.get_value("audio", String(bus_name), default_val)),
			0.0,
			1.0
		)

	var loaded_mode := String(cfg.get_value("display", "window_mode", WINDOW_MODE_WINDOWED))
	window_mode = loaded_mode if loaded_mode in VALID_WINDOW_MODES else WINDOW_MODE_WINDOWED
	vsync_enabled = bool(cfg.get_value("display", "vsync_enabled", true))
	text_speed_cps = maxf(float(cfg.get_value("gameplay", "text_speed_cps", TEXT_SPEED_NORMAL)), 0.0)
	var prev_dev_mode: bool = dev_mode_enabled
	dev_mode_enabled = bool(cfg.get_value("dev", "dev_mode_enabled", false))

	for entry in REBINDABLE_ACTIONS:
		var action_name: StringName = entry["action"]
		var default_key: Key = entry["default_key"]
		var loaded_key := int(cfg.get_value("controls", String(action_name), int(default_key)))
		if loaded_key != KEY_NONE and loaded_key != KEY_ESCAPE:
			_keybinds[action_name] = loaded_key as Key
		else:
			_keybinds[action_name] = default_key

	apply_all()
	if dev_mode_enabled != prev_dev_mode:
		dev_mode_changed.emit(dev_mode_enabled)
	settings_changed.emit()
	for action_name in _keybinds:
		keybind_changed.emit(action_name)
	return OK


func reset_to_defaults(persist: bool = true) -> void:
	var prev_dev_mode: bool = dev_mode_enabled
	_init_defaults()
	apply_all()
	if persist:
		save_settings()
	if prev_dev_mode != dev_mode_enabled:
		dev_mode_changed.emit(dev_mode_enabled)
	for action_name in _keybinds:
		keybind_changed.emit(action_name)
	settings_changed.emit()
