extends GutTest

## Additional Registries coverage: progression signals, active buildable,
## recipe fallback/reconciliation, reset behavior, and lookup helpers.

const SHROOM_QUEST := "quest_shroom_collector"


func before_each() -> void:
	Inventory.reset()
	GameState.reset_progress()
	QuestManager.reset()
	Registries.reset()
	await get_tree().process_frame


func after_each() -> void:
	Registries.clear_active()
	Inventory.reset()
	Registries.reset()
	GameState.reset_progress()
	QuestManager.reset()
	await get_tree().process_frame


func _complete_shroom_quest() -> void:
	QuestManager.unlock_quest(SHROOM_QUEST)
	QuestManager.activate_quest(SHROOM_QUEST)
	QuestManager.deposit_item(SHROOM_QUEST, "shroom", 50)
	assert_true(QuestManager.complete_quest(SHROOM_QUEST))


func test_set_and_clear_active_buildable_emits() -> void:
	watch_signals(Registries)
	var barrel: BuildableItem = Registries.get_buildable("barrel")
	Registries.set_active(barrel)
	assert_eq(Registries.active_buildable, barrel)
	assert_signal_emitted_with_parameters(Registries, "active_buildable_changed", [barrel])
	var count: int = get_signal_emit_count(Registries, "active_buildable_changed")
	Registries.set_active(barrel)
	assert_eq(get_signal_emit_count(Registries, "active_buildable_changed"), count, "Same value should not re-emit")
	Registries.clear_active()
	assert_null(Registries.active_buildable)
	assert_signal_emitted_with_parameters(Registries, "active_buildable_changed", [null])


func test_unlock_unknown_item_is_ignored() -> void:
	Registries.unlock_item("does_not_exist")
	assert_false(Registries.is_unlocked("does_not_exist"))


func test_get_unlocked_items_contains_dandelion_and_new_unlock() -> void:
	var initial: Array[BuildableItem] = Registries.get_unlocked_items()
	assert_eq(initial.size(), 1)
	assert_eq(initial[0].id, "dandelion")
	Registries.unlock_item("tree")
	var items: Array[BuildableItem] = Registries.get_unlocked_items()
	assert_eq(items.size(), 2)
	var ids: Array[String] = []
	for item in items:
		ids.append(item.id)
	assert_has(ids, "dandelion")
	assert_has(ids, "tree")


func test_hotbar_signal_and_preferred_slot_auto_assignment() -> void:
	watch_signals(Registries)
	Inventory.add_item(Registries.get_item("acorn"), 1)
	var tree: BuildableItem = Registries.get_buildable("tree")
	assert_true(Registries.is_unlocked("tree"))
	assert_eq(Registries.get_hotbar_item(2), tree, "Tree should auto-assign to preferred slot 2")
	assert_signal_emitted_with_parameters(Registries, "hotbar_changed", [2, tree])


func test_unassign_emits_only_for_occupied_slot() -> void:
	var barrel: BuildableItem = Registries.get_buildable("barrel")
	Registries.assign_to_hotbar(4, barrel)
	watch_signals(Registries)
	Registries.unassign_from_hotbar(9)
	assert_signal_not_emitted(Registries, "hotbar_changed")
	Registries.unassign_from_hotbar(4)
	assert_signal_emitted_with_parameters(Registries, "hotbar_changed", [4, null])


func test_get_buildable_id_from_cost_matches_single_cost_unlocked() -> void:
	assert_eq(Registries.get_buildable_id_from_cost("stone"), "", "Unknown cost returns empty")
	Inventory.add_item(Registries.get_item("wood"), 1)
	assert_eq(Registries.get_buildable_id_from_cost("wood"), "barrel")


func test_recipe_unlocked_by_quest_completion_signal() -> void:
	assert_false(Registries.is_recipe_unlocked(Registries.WOOD_TO_ACORN_RECIPE_PATH))
	_complete_shroom_quest()
	assert_true(Registries.is_recipe_unlocked(Registries.WOOD_TO_ACORN_RECIPE_PATH))


func test_recipe_defensive_fallback_for_legacy_saves() -> void:
	QuestManager.from_save_data({"states": {SHROOM_QUEST: QuestManager.QuestState.COMPLETED}, "deposits": {}})
	# Recipe not explicitly in registry unlock list yet, but fallback should report unlocked.
	assert_false(Registries.to_save_data()["unlocked_recipes"].has(Registries.WOOD_TO_ACORN_RECIPE_PATH))
	assert_true(Registries.is_recipe_unlocked(Registries.WOOD_TO_ACORN_RECIPE_PATH))
	Registries.reconcile_progression()
	assert_true(Registries.to_save_data()["unlocked_recipes"].has(Registries.WOOD_TO_ACORN_RECIPE_PATH))


func test_from_save_data_without_recipes_clears_recipe_list() -> void:
	Registries.unlock_recipe(Registries.WOOD_TO_ACORN_RECIPE_PATH)
	Registries.from_save_data({"unlocked_buildables": ["dandelion"]})
	assert_false(Registries.is_recipe_unlocked(Registries.WOOD_TO_ACORN_RECIPE_PATH))


func test_from_save_data_restores_hotbar_and_reconciles_inventory_unlocks() -> void:
	Registries.from_save_data({
		"unlocked_buildables": ["dandelion", "barrel"],
		"hotbar": {"4": "barrel", "0": "dandelion"}
	})
	assert_true(Registries.is_unlocked("barrel"))
	assert_eq(Registries.get_hotbar_item(4), Registries.get_buildable("barrel"))
	# Reset with an empty inventory drops back to defaults.
	Registries.reset()
	assert_false(Registries.is_unlocked("barrel"))
	# Holding wood afterwards triggers the barrel unlock again.
	Inventory.add_item(Registries.get_item("wood"), 1)
	assert_true(Registries.is_unlocked("barrel"))


func test_reset_emits_registries_reset_and_hotbar_changes() -> void:
	Registries.unlock_item("barrel")
	watch_signals(Registries)
	Registries.reset()
	assert_signal_emitted(Registries, "registries_reset")
	assert_gte(get_signal_emit_count(Registries, "hotbar_changed"), Registries.HOTBAR_SIZE)
	assert_true(Registries.is_unlocked("dandelion"))
	assert_false(Registries.is_unlocked("barrel"))
	assert_false(Registries.is_unlocked("tree"))


func test_recipe_unlock_is_idempotent() -> void:
	Registries.unlock_recipe(Registries.WOOD_TO_ACORN_RECIPE_PATH)
	Registries.unlock_recipe(Registries.WOOD_TO_ACORN_RECIPE_PATH)
	var recipes: Array = Registries.to_save_data()["unlocked_recipes"]
	assert_eq(recipes.count(Registries.WOOD_TO_ACORN_RECIPE_PATH), 1)


func test_is_unlocked_for_unknown_id_is_false() -> void:
	assert_false(Registries.is_unlocked("mystery"))
	assert_false(Registries.is_recipe_unlocked("res://resources/recipes/missing.tres"))
