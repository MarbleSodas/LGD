extends GutTest

## Tests for the debug overlay toggle and footprint helper.

func test_overlay_toggles_in_debug_builds() -> void:
	if not OS.is_debug_build():
		pending("Debug overlay is only available in debug builds.")
		return
	var overlay := DebugOverlay.new()
	add_child_autofree(overlay)
	overlay.setup(null)
	assert_false(overlay.is_enabled)
	assert_false(overlay.visible)
	overlay.set_enabled(true)
	assert_true(overlay.is_enabled)
	assert_true(overlay.visible)
	overlay.toggle()
	assert_false(overlay.is_enabled)
	assert_false(overlay.visible)
	overlay.set_enabled(true)
	overlay.toggle()
	assert_false(overlay.is_enabled)


func test_placement_manager_exposes_footprint_offsets() -> void:
	var manager := PlacementManager.new()
	var item := BuildableItem.new()
	item.footprint_size = Vector2i(2, 2)
	var offsets := manager.get_footprint_offsets(item)
	assert_eq(offsets.size(), 4)
	assert_true(offsets.has(Vector2i(-1, -1)))
	assert_true(offsets.has(Vector2i(0, 0)))
	manager.free()


func test_placement_manager_default_footprint_is_single_tile() -> void:
	var manager := PlacementManager.new()
	var item := BuildableItem.new()
	var offsets := manager.get_footprint_offsets(item)
	assert_eq(offsets, [Vector2i.ZERO] as Array[Vector2i])
	manager.free()
