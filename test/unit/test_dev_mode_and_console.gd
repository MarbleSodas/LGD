extends GutTest

## Unit tests for Developer Mode settings persistence, DevModeManager runtime
## teardown, DevConsoleCommands execution & autocomplete, SettingsPanel Dev tab,
## and DevConsole UI integration.

const TEST_SETTINGS_PATH: String = "user://test_dev_mode_settings.cfg"

var _orig_settings_path: String = ""


func before_each() -> void:
	_orig_settings_path = SettingsManager.settings_path
	_remove_test_file()
	SettingsManager.settings_path = TEST_SETTINGS_PATH
	SettingsManager.reset_to_defaults(false)
	DevModeManager.reset_runtime_overrides()
	DevModeManager.clear_logs()
	DevModeManager.command_history.clear()
	Inventory.reset()
	GameState.clear_current_world()
	QuestManager.reset()
	Registries.reset()
	TimeManager.reset()
	ProgressionManager.reset()


func after_each() -> void:
	DevModeManager.reset_runtime_overrides()
	SettingsManager.reset_to_defaults(false)
	_remove_test_file()
	SettingsManager.settings_path = _orig_settings_path
	GameState.clear_current_world()
	Inventory.reset()
	QuestManager.reset()
	Registries.reset()
	TimeManager.reset()
	ProgressionManager.reset()


func _remove_test_file() -> void:
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS_PATH))


func test_dev_mode_settings_persistence_and_reset() -> void:
	assert_false(SettingsManager.dev_mode_enabled)

	SettingsManager.set_dev_mode_enabled(true, false)
	assert_true(SettingsManager.dev_mode_enabled)
	assert_eq(SettingsManager.save_settings(), OK)

	SettingsManager.reset_to_defaults(false)
	assert_false(SettingsManager.dev_mode_enabled)

	assert_eq(SettingsManager.load_settings(), OK)
	assert_true(SettingsManager.dev_mode_enabled)

	SettingsManager.reset_to_defaults(false)
	assert_false(SettingsManager.dev_mode_enabled)


func test_disabling_dev_mode_resets_runtime_overrides() -> void:
	SettingsManager.set_dev_mode_enabled(true, false)
	DevModeManager.set_free_build(true)
	DevModeManager.set_instant_grow(true)
	DevModeManager.set_player_speed_multiplier(3.0)
	DevModeManager.open_console()
	TimeManager.unlock_time_system()
	TimeManager.time_scale = 20.0
	TimeManager.is_time_paused = true

	assert_true(DevModeManager.is_free_build_active())
	assert_true(DevModeManager.is_instant_grow_active())
	assert_almost_eq(DevModeManager.get_player_speed_multiplier(), 3.0, 0.01)
	assert_true(DevModeManager.is_console_open)

	SettingsManager.set_dev_mode_enabled(false, false)

	assert_false(DevModeManager.free_build)
	assert_false(DevModeManager.instant_grow)
	assert_almost_eq(DevModeManager.player_speed_multiplier, 1.0, 0.01)
	assert_false(DevModeManager.is_console_open)
	assert_almost_eq(TimeManager.time_scale, 1.0, 0.01)
	assert_false(TimeManager.is_time_paused)


func test_console_resource_commands() -> void:
	SettingsManager.set_dev_mode_enabled(true, false)

	var res_give: Dictionary = DevModeManager.execute_command("give wood 25")
	assert_true(res_give["ok"])
	assert_eq(Inventory.count_item("wood"), 25)

	var res_take: Dictionary = DevModeManager.execute_command("take wood 10")
	assert_true(res_take["ok"])
	assert_eq(Inventory.count_item("wood"), 15)

	var res_bad: Dictionary = DevModeManager.execute_command("give nonexistent_item 5")
	assert_false(res_bad["ok"])

	var orig_slots: int = Inventory.get_slot_count()
	var res_slots: Dictionary = DevModeManager.execute_command("slots 5")
	assert_true(res_slots["ok"])
	assert_eq(Inventory.get_slot_count(), orig_slots + 5)

	var res_clear: Dictionary = DevModeManager.execute_command("clearinv")
	assert_true(res_clear["ok"])
	assert_true(Inventory.is_empty())


func test_console_time_commands() -> void:
	SettingsManager.set_dev_mode_enabled(true, false)
	assert_false(TimeManager.is_unlocked)

	assert_true(DevModeManager.execute_command("time unlock")["ok"])
	assert_true(TimeManager.is_unlocked)

	assert_true(DevModeManager.execute_command("time pause")["ok"])
	assert_true(TimeManager.is_time_paused)
	assert_true(DevModeManager.execute_command("time resume")["ok"])
	assert_false(TimeManager.is_time_paused)

	assert_true(DevModeManager.execute_command("time scale 10")["ok"])
	assert_almost_eq(TimeManager.time_scale, 10.0, 0.01)

	assert_true(DevModeManager.execute_command("time set 15 30")["ok"])
	assert_eq(TimeManager.get_hour(), 15)
	assert_eq(TimeManager.get_minute(), 30)

	assert_true(DevModeManager.execute_command("time add 1h")["ok"])
	assert_eq(TimeManager.get_hour(), 16)

	var day_before: int = TimeManager.current_day
	assert_true(DevModeManager.execute_command("time nextday")["ok"])
	assert_eq(TimeManager.current_day, day_before + 1)

	assert_true(DevModeManager.execute_command("time milestone elias")["ok"])
	assert_eq(TimeManager.current_day, TimeManager.ELIAS_ARRIVAL_DAY)

	assert_true(DevModeManager.execute_command("time day 12")["ok"])
	assert_eq(TimeManager.current_day, 12)


func test_console_quests_flags_unlocks_and_progression() -> void:
	SettingsManager.set_dev_mode_enabled(true, false)

	assert_true(DevModeManager.execute_command("flag set test_story_flag true")["ok"])
	assert_true(GameState.get_flag("test_story_flag"))
	assert_true(DevModeManager.execute_command("flag set test_story_flag false")["ok"])
	assert_false(GameState.get_flag("test_story_flag"))

	assert_true(DevModeManager.execute_command("quest start quest_getting_started")["ok"])
	assert_true(QuestManager.is_quest_active("quest_getting_started"))

	assert_true(DevModeManager.execute_command("quest complete quest_getting_started")["ok"])
	assert_true(QuestManager.is_quest_completed("quest_getting_started"))

	assert_true(DevModeManager.execute_command("unlock all")["ok"])
	assert_true(Registries.is_unlocked("processor"))
	assert_true(Registries.is_unlocked("fabricator"))

	assert_true(DevModeManager.execute_command("prog set wish_amplifier_tier 3")["ok"])
	assert_eq(ProgressionManager.wish_amplifier_tier, 3)


func test_console_autocomplete_and_history() -> void:
	SettingsManager.set_dev_mode_enabled(true, false)

	var cmd_matches: Array[String] = DevModeManager.get_completions("gi")
	assert_true("give" in cmd_matches)

	var item_matches: Array[String] = DevModeManager.get_completions("give woo")
	assert_true("wood" in item_matches)

	var time_matches: Array[String] = DevModeManager.get_completions("time mi")
	assert_true("milestone" in time_matches)

	var ms_matches: Array[String] = DevModeManager.get_completions("time milestone el")
	assert_true("elias" in ms_matches)

	DevModeManager.execute_command("help")
	DevModeManager.execute_command("status")
	assert_eq(DevModeManager.command_history.size(), 2)
	assert_eq(DevModeManager.command_history[0], "help")
	assert_eq(DevModeManager.command_history[1], "status")


func test_instant_grow_and_free_build_hooks() -> void:
	SettingsManager.set_dev_mode_enabled(true, false)
	DevModeManager.set_instant_grow(true)

	var plant := Plant.new()
	plant.hframes = 3
	plant.growth_stages = [
		{"frame": 0, "duration": 10.0},
		{"frame": 1, "duration": 10.0},
		{"frame": 2, "duration": 0.0},
	]
	add_child_autofree(plant)
	assert_true(plant.is_harvest_ready())
	assert_eq(plant.get_current_stage(), 2)

	DevModeManager.set_free_build(true)
	var pm := PlacementManager.new()
	add_child_autofree(pm)
	var barrel: BuildableItem = Registries.get_buildable("barrel")
	assert_not_null(barrel)
	Registries.set_active(barrel)
	assert_true(pm._can_afford_placement(1))
	assert_true(pm._consume_materials(1))
	Registries.clear_active()


func test_settings_panel_dev_tab_and_console_scene() -> void:
	var settings_scene: PackedScene = load("res://ui/components/settings_panel.tscn")
	var panel: SettingsPanel = settings_scene.instantiate() as SettingsPanel
	add_child_autofree(panel)
	panel.open(SettingsPanel.TAB_DEV)

	assert_true(panel.dev_section.visible)
	assert_false(panel._dev_live_box.visible)

	# Enable Dev Mode without a loaded world: toggle works, live controls stay hidden
	panel._dev_mode_check.button_pressed = true
	assert_true(SettingsManager.dev_mode_enabled)
	assert_false(panel._dev_live_box.visible)

	# Simulate loaded world -> live controls appear
	GameState.set_current_world("test_world", "Test World")
	panel._sync_dev_section()
	assert_true(panel._dev_live_box.visible)

	# Instantiate DevConsole and verify open/close sync
	var console_scene: PackedScene = load("res://ui/components/dev_console.tscn")
	var console: DevConsole = console_scene.instantiate() as DevConsole
	add_child_autofree(console)
	assert_false(console.visible)

	DevModeManager.open_console()
	assert_true(console.visible)
	assert_true(console.is_open)

	DevModeManager.close_console()
	assert_false(console.visible)
	assert_false(console.is_open)
