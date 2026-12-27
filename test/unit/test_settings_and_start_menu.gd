extends GutTest

## Unit tests for updated keybindings (Inventory E, Interact F, Dismantle G),
## SettingsManager persistence & live rebinding, SettingsPanel, StartMenu, and PauseMenu.

const TEST_SETTINGS_PATH: String = "user://test_settings_unit.cfg"

var _orig_settings_path: String = ""


func before_each() -> void:
	_orig_settings_path = SettingsManager.settings_path
	_remove_test_file()
	SettingsManager.settings_path = TEST_SETTINGS_PATH
	SettingsManager.reset_to_defaults(false)


func after_each() -> void:
	SettingsManager.reset_to_defaults(false)
	_remove_test_file()
	SettingsManager.settings_path = _orig_settings_path


func _remove_test_file() -> void:
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))


func test_default_keybindings_inventory_e_interact_f_dismantle_g() -> void:
	assert_eq(SettingsManager.get_action_keycode(&"toggle_inventory"), KEY_E)
	assert_eq(SettingsManager.get_action_key_label(&"toggle_inventory"), "E")

	assert_eq(SettingsManager.get_action_keycode(&"harvest"), KEY_F)
	assert_eq(SettingsManager.get_action_key_label(&"harvest"), "F")

	assert_eq(SettingsManager.get_action_keycode(&"toggle_delete_mode"), KEY_G)
	assert_eq(SettingsManager.get_action_key_label(&"toggle_delete_mode"), "G")

	# Verify InputMap events match
	var inv_event := InputEventKey.new()
	inv_event.physical_keycode = KEY_E
	assert_true(InputMap.action_has_event(&"toggle_inventory", inv_event))

	var interact_event := InputEventKey.new()
	interact_event.physical_keycode = KEY_F
	assert_true(InputMap.action_has_event(&"harvest", interact_event))

	var dismantle_event := InputEventKey.new()
	dismantle_event.physical_keycode = KEY_G
	assert_true(InputMap.action_has_event(&"toggle_delete_mode", dismantle_event))


func test_format_action_prompt_updates_with_rebind() -> void:
	assert_eq(SettingsManager.format_action_prompt(&"harvest", "[F] Enter House"), "[F] Enter House")
	assert_true(SettingsManager.rebind_action(&"harvest", KEY_H, false))
	assert_eq(SettingsManager.format_action_prompt(&"harvest", "[F] Enter House"), "[H] Enter House")


func test_settings_save_and_load_roundtrip() -> void:
	SettingsManager.set_bus_volume(&"Music", 0.42, false)
	SettingsManager.set_window_mode(SettingsManager.WINDOW_MODE_FULLSCREEN, false)
	SettingsManager.set_vsync_enabled(false, false)
	SettingsManager.set_text_speed(SettingsManager.TEXT_SPEED_FAST, false)
	SettingsManager.rebind_action(&"toggle_delete_mode", KEY_X, false)
	assert_eq(SettingsManager.save_settings(), OK)

	# Reset in-memory state without overwriting file, then reload
	SettingsManager.reset_to_defaults(false)
	assert_eq(SettingsManager.get_action_keycode(&"toggle_delete_mode"), KEY_G)

	assert_eq(SettingsManager.load_settings(), OK)
	assert_almost_eq(SettingsManager.get_bus_volume(&"Music"), 0.42, 0.005)
	assert_almost_eq(AudioManager.get_bus_volume_linear(&"Music"), 0.42, 0.01)
	assert_eq(SettingsManager.window_mode, SettingsManager.WINDOW_MODE_FULLSCREEN)
	assert_false(SettingsManager.vsync_enabled)
	assert_almost_eq(SettingsManager.text_speed_cps, SettingsManager.TEXT_SPEED_FAST, 0.01)
	assert_eq(SettingsManager.get_action_keycode(&"toggle_delete_mode"), KEY_X)


func test_start_menu_opens_settings_and_shows_key_hints() -> void:
	var scene: PackedScene = load("res://scenes/start_menu/start_menu.tscn")
	var menu := scene.instantiate()
	add_child_autofree(menu)

	var settings_panel: Control = menu.get_node("SettingsPanel")
	var settings_btn: Button = menu.get_node("CenterContainer/VBoxContainer/MenuCard/MarginContainer/ButtonStack/SettingsButton")
	var hint_label: Label = menu.get_node("ControlsHintBar/ControlsHintLabel")

	assert_false(settings_panel.visible)
	assert_true(hint_label.text.contains("E: Inventory"))
	assert_true(hint_label.text.contains("F: Interact"))
	assert_true(hint_label.text.contains("G: Dismantle"))

	settings_btn.pressed.emit()
	assert_true(settings_panel.visible)

	# Rebinding updates the landing screen controls hint live
	SettingsManager.rebind_action(&"toggle_inventory", KEY_I, false)
	assert_true(hint_label.text.contains("I: Inventory"))

	settings_panel.close()
	assert_false(settings_panel.visible)


func test_pause_menu_opens_settings_panel() -> void:
	var scene: PackedScene = load("res://ui/pause_menu.tscn")
	var pause_menu := scene.instantiate()
	add_child_autofree(pause_menu)

	var settings_panel: Control = pause_menu.get_node("SettingsPanel")
	var settings_btn: Button = pause_menu.get_node("CenterContainer/Panel/MarginContainer/VBoxContainer/SettingsButton")

	assert_false(settings_panel.visible)
	settings_btn.pressed.emit()
	assert_true(settings_panel.visible)
	settings_panel.close()
	assert_false(settings_panel.visible)
