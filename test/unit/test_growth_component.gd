extends GutTest

## Unit tests for GrowthComponent stage progression and persistence.

func _make_component(stages: Array[Dictionary]) -> GrowthComponent:
	var component := GrowthComponent.new()
	component.growth_stages = stages
	add_child_autofree(component)
	return component


func test_empty_stages_is_fully_grown() -> void:
	var component := _make_component([])
	assert_true(component.is_fully_grown())
	assert_eq(component.get_current_stage(), 0)


func test_starts_at_first_stage() -> void:
	var component := _make_component([
		{"frame": 0, "duration": 5.0},
		{"frame": 1, "duration": 0.0},
	])
	assert_eq(component.get_current_stage(), 0)
	assert_false(component.is_fully_grown())


func test_advances_through_stages_over_time() -> void:
	var component := _make_component([
		{"frame": 0, "duration": 0.2},
		{"frame": 1, "duration": 0.2},
		{"frame": 2, "duration": 0.0},
	])
	assert_eq(component.get_current_stage(), 0)
	await wait_seconds(0.25)
	assert_eq(component.get_current_stage(), 1)
	await wait_seconds(0.25)
	assert_eq(component.get_current_stage(), 2)
	assert_true(component.is_fully_grown())


func test_set_growth_stage_clamps_and_restarts_timer() -> void:
	var component := _make_component([
		{"frame": 0, "duration": 10.0},
		{"frame": 1, "duration": 10.0},
		{"frame": 2, "duration": 0.0},
	])
	component.set_growth_stage(1)
	assert_eq(component.get_current_stage(), 1)
	assert_false(component.growth_timer.is_stopped())
	component.set_growth_stage(99)
	assert_eq(component.get_current_stage(), 2)
	assert_true(component.is_fully_grown())
	assert_true(component.growth_timer.is_stopped())
	component.set_growth_stage(-5)
	assert_eq(component.get_current_stage(), 0)


func test_save_data_roundtrip() -> void:
	var component := _make_component([
		{"frame": 0, "duration": 10.0},
		{"frame": 1, "duration": 10.0},
		{"frame": 2, "duration": 0.0},
	])
	component.set_growth_stage(1)
	var data := component.get_save_data()
	assert_eq(data.current_stage, 1)
	var restored := _make_component([
		{"frame": 0, "duration": 10.0},
		{"frame": 1, "duration": 10.0},
		{"frame": 2, "duration": 0.0},
	])
	restored.load_save_data({"current_stage": 1, "time_left": 0.0})
	assert_eq(restored.get_current_stage(), 1)
	restored.load_save_data({"current_stage": 2, "time_left": 5.0})
	assert_eq(restored.get_current_stage(), 2)
	assert_true(restored.is_fully_grown())
