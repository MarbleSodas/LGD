extends GutTest

## Unit tests for the GameState autoload: world identity, story flags, and persistence.


func before_each() -> void:
	GameState.clear_current_world()


func after_each() -> void:
	GameState.clear_current_world()


func test_initial_state_is_empty() -> void:
	assert_eq(GameState.current_world_id, "")
	assert_eq(GameState.current_world_name, "")
	assert_false(GameState.is_world_loaded)


func test_set_current_world_updates_identity_and_emits() -> void:
	watch_signals(GameState)
	GameState.set_current_world("world_1", "Cozy Meadow")
	assert_eq(GameState.current_world_id, "world_1")
	assert_eq(GameState.current_world_name, "Cozy Meadow")
	assert_true(GameState.is_world_loaded)
	assert_signal_emitted_with_parameters(GameState, "world_loaded", ["world_1"])


func test_clear_current_world_resets_and_emits() -> void:
	GameState.set_current_world("world_1", "Cozy Meadow")
	GameState.set_flag("met_glider", true)
	watch_signals(GameState)
	GameState.clear_current_world()
	assert_eq(GameState.current_world_id, "")
	assert_eq(GameState.current_world_name, "")
	assert_false(GameState.is_world_loaded)
	assert_false(GameState.get_flag("met_glider"))
	assert_signal_emitted(GameState, "world_unloaded")


func test_set_flag_notifies_only_on_change() -> void:
	watch_signals(GameState)
	GameState.set_flag("met_glider", true)
	assert_true(GameState.get_flag("met_glider"))
	assert_true(GameState.has_flag("met_glider"))
	assert_signal_emitted_with_parameters(GameState, "flag_changed", ["met_glider", true])
	var count: int = get_signal_emit_count(GameState, "flag_changed")
	GameState.set_flag("met_glider", true)
	assert_eq(get_signal_emit_count(GameState, "flag_changed"), count)
	GameState.set_flag("met_glider", false)
	assert_false(GameState.get_flag("met_glider"))
	assert_eq(get_signal_emit_count(GameState, "flag_changed"), count + 1)


func test_unknown_flag_defaults_false() -> void:
	assert_false(GameState.get_flag("never_set"))
	assert_false(GameState.has_flag("never_set"))


func test_reset_progress_clears_flags() -> void:
	GameState.set_flag("a", true)
	GameState.set_flag("b", true)
	GameState.reset_progress()
	assert_false(GameState.get_flag("a"))
	assert_false(GameState.get_flag("b"))


func test_save_roundtrip_is_deep_copied() -> void:
	GameState.set_flag("a", true)
	var data: Dictionary = GameState.to_save_data()
	data["a"] = false
	data["b"] = true
	assert_true(GameState.get_flag("a"), "to_save_data must return a copy")
	assert_false(GameState.get_flag("b"))
	GameState.from_save_data(data)
	assert_false(GameState.get_flag("a"))
	assert_true(GameState.get_flag("b"))
	data["b"] = false
	assert_true(GameState.get_flag("b"), "from_save_data must copy incoming data")


func test_from_save_data_does_not_emit_flag_changed() -> void:
	watch_signals(GameState)
	GameState.from_save_data({"saved": true})
	assert_true(GameState.get_flag("saved"))
	assert_signal_not_emitted(GameState, "flag_changed")
