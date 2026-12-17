extends GutTest

## Unit tests for the TipsManager autoload.

func before_each() -> void:
	TipsManager.reset_tips()


func after_each() -> void:
	TipsManager.reset_tips()


func test_unseen_tip_returns_false() -> void:
	assert_false(TipsManager.is_seen("first_harvest"))


func test_mark_seen_emits_once() -> void:
	watch_signals(TipsManager)
	TipsManager.mark_seen("first_harvest")
	assert_true(TipsManager.is_seen("first_harvest"))
	assert_signal_emitted_with_parameters(TipsManager, "tip_state_changed", ["first_harvest", true])
	var count: int = get_signal_emit_count(TipsManager, "tip_state_changed")
	TipsManager.mark_seen("first_harvest")
	assert_eq(get_signal_emit_count(TipsManager, "tip_state_changed"), count)


func test_reset_tips_clears_seen_state() -> void:
	TipsManager.mark_seen("a")
	TipsManager.mark_seen("b")
	TipsManager.reset_tips()
	assert_false(TipsManager.is_seen("a"))
	assert_false(TipsManager.is_seen("b"))


func test_save_roundtrip_is_deep_copied_and_emits() -> void:
	TipsManager.mark_seen("a")
	var data: Dictionary = TipsManager.to_save_data()
	data["a"] = false
	data["b"] = true
	assert_true(TipsManager.is_seen("a"), "to_save_data must return a copy")
	assert_false(TipsManager.is_seen("b"))
	TipsManager.reset_tips()
	watch_signals(TipsManager)
	TipsManager.from_save_data(data)
	assert_false(TipsManager.is_seen("a"))
	assert_true(TipsManager.is_seen("b"))
	assert_signal_emitted_with_parameters(TipsManager, "tip_state_changed", ["b", true])
	data["b"] = false
	assert_true(TipsManager.is_seen("b"), "from_save_data must copy incoming data")
