extends GutTest

## Unit tests for the Registries autoload: resource loading, unlocks, hotbar,
## recipes, and save/load roundtrips.

func before_each() -> void:
	Inventory.reset()
	Registries.reset()
	await get_tree().process_frame


func test_loads_item_resources() -> void:
	for id in ["wood", "stone", "acorn", "shroom", "dandelion_tuft"]:
		var item: InventoryItem = Registries.get_item(id)
		assert_not_null(item, "Expected item '%s' to be loaded" % id)
		if item:
			assert_eq(item.id, id)
	assert_null(Registries.get_item("unknown_item"))


func test_loads_buildable_resources() -> void:
	for id in ["dandelion", "tree", "barrel", "mushroom_plant", "mushroom_house", "cozy_cottage"]:
		var buildable: BuildableItem = Registries.get_buildable(id)
		assert_not_null(buildable, "Expected buildable '%s' to be loaded" % id)
		if buildable:
			assert_eq(buildable.id, id)
	assert_null(Registries.get_buildable("unknown_buildable"))


func test_default_unlock_state() -> void:
	assert_true(Registries.is_unlocked("dandelion"))
	assert_eq(Registries.get_hotbar_item(0), Registries.get_buildable("dandelion"))
	assert_false(Registries.is_unlocked("barrel"))
	assert_false(Registries.is_unlocked("tree"))


func test_unlock_item_emits_signal_once() -> void:
	watch_signals(Registries)
	var barrel: BuildableItem = Registries.get_buildable("barrel")
	Registries.unlock_item("barrel")
	assert_true(Registries.is_unlocked("barrel"))
	assert_signal_emitted_with_parameters(Registries, "buildable_unlocked", [barrel])
	assert_eq(Registries.get_hotbar_item(4), barrel)
	var count_before: int = get_signal_emit_count(Registries, "buildable_unlocked")
	Registries.unlock_item("barrel")
	assert_eq(get_signal_emit_count(Registries, "buildable_unlocked"), count_before)


func test_adding_item_unlocks_buildables() -> void:
	var wood: InventoryItem = Registries.get_item("wood")
	Inventory.add_item(wood, 1)
	assert_true(Registries.is_unlocked("barrel"))
	assert_true(Registries.is_unlocked("cozy_cottage"))


func test_processor_requires_wood_and_stone() -> void:
	Inventory.add_item(Registries.get_item("wood"), 1)
	assert_false(Registries.is_unlocked("processor"))
	Inventory.add_item(Registries.get_item("stone"), 1)
	assert_true(Registries.is_unlocked("processor"))


func test_hotbar_assignment_and_clearing() -> void:
	var tree: BuildableItem = Registries.get_buildable("tree")
	Registries.assign_to_hotbar(2, tree)
	assert_eq(Registries.get_hotbar_item(2), tree)
	assert_eq(Registries.get_slot_for_item(tree), 2)
	Registries.assign_to_hotbar(7, tree)
	assert_eq(Registries.get_hotbar_item(2), null)
	assert_eq(Registries.get_hotbar_item(7), tree)
	Registries.unassign_from_hotbar(7)
	assert_eq(Registries.get_hotbar_item(7), null)
	Registries.assign_to_hotbar(99, tree)
	assert_eq(Registries.get_slot_for_item(tree), -1)


func test_recipe_unlock() -> void:
	assert_false(Registries.is_recipe_unlocked(Registries.WOOD_TO_ACORN_RECIPE_PATH))
	Registries.unlock_recipe(Registries.WOOD_TO_ACORN_RECIPE_PATH)
	assert_true(Registries.is_recipe_unlocked(Registries.WOOD_TO_ACORN_RECIPE_PATH))


func test_save_roundtrip() -> void:
	Registries.unlock_item("barrel")
	Registries.unlock_recipe(Registries.WOOD_TO_ACORN_RECIPE_PATH)
	var data := Registries.to_save_data()
	Registries.reset()
	assert_false(Registries.is_unlocked("barrel"))
	assert_false(Registries.is_recipe_unlocked(Registries.WOOD_TO_ACORN_RECIPE_PATH))
	Registries.from_save_data(data)
	assert_true(Registries.is_unlocked("barrel"))
	assert_true(Registries.is_recipe_unlocked(Registries.WOOD_TO_ACORN_RECIPE_PATH))
	assert_eq(Registries.get_hotbar_item(4), Registries.get_buildable("barrel"))


func test_buildable_plant_detection() -> void:
	assert_true(Registries.is_buildable_a_plant("dandelion"))
	assert_false(Registries.is_buildable_a_plant("barrel"))
	assert_false(Registries.is_buildable_a_plant("unknown_buildable"))
