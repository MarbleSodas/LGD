extends GutTest

## Additional coverage for QuestManager: unlock/activation chain, deposits,
## completion rewards, conditions, backward-compatible getters, signals, save/load,
## and built-in quest data.

const SHROOM_QUEST := "quest_shroom_collector"
const BASE_QUEST := "build_base"


func before_each() -> void:
	Inventory.reset()
	Registries.reset()
	GameState.clear_current_world()
	DialogueManager.reset()
	QuestManager.reset()
	await get_tree().process_frame


func after_each() -> void:
	Inventory.reset()
	Registries.reset()
	GameState.clear_current_world()
	DialogueManager.reset()
	QuestManager.reset()
	await get_tree().process_frame


func _unlock_and_activate(quest_id: String) -> void:
	QuestManager.unlock_quest(quest_id)
	QuestManager.activate_quest(quest_id)


func test_builtin_quests_are_loaded() -> void:
	var shroom: QuestResource = QuestManager.get_quest(SHROOM_QUEST)
	assert_not_null(shroom)
	assert_eq(int(shroom.required_items.get("shroom", 0)), 50)
	assert_eq(int(shroom.rewards.get("stone", 0)), 50)
	var base: QuestResource = QuestManager.get_quest(BASE_QUEST)
	assert_not_null(base)
	assert_eq(int(base.required_items.get("shroom", 0)), 200)
	assert_eq(base.reward_dialogue_id, "glider_quest_shroom_complete")
	assert_true(base.unlock_conditions.size() > 0)
	assert_null(QuestManager.get_quest("unknown_quest"))


func test_unlock_emits_once_and_only_from_locked() -> void:
	watch_signals(QuestManager)
	QuestManager.unlock_quest(SHROOM_QUEST)
	assert_eq(QuestManager.get_quest_state(SHROOM_QUEST), QuestManager.QuestState.UNLOCKED)
	assert_signal_emitted_with_parameters(QuestManager, "quest_unlocked", [SHROOM_QUEST])
	QuestManager.unlock_quest(SHROOM_QUEST)
	assert_eq(get_signal_emit_count(QuestManager, "quest_unlocked"), 1)


func test_activate_requires_unlocked_state() -> void:
	QuestManager.activate_quest(SHROOM_QUEST)
	assert_eq(QuestManager.get_quest_state(SHROOM_QUEST), QuestManager.QuestState.LOCKED)
	QuestManager.unlock_quest(SHROOM_QUEST)
	watch_signals(QuestManager)
	QuestManager.activate_quest(SHROOM_QUEST)
	assert_true(QuestManager.is_quest_active(SHROOM_QUEST))
	assert_signal_emitted_with_parameters(QuestManager, "quest_activated", [SHROOM_QUEST])
	assert_signal_emitted_with_parameters(QuestManager, "quest_started", [SHROOM_QUEST])
	assert_signal_emitted_with_parameters(QuestManager, "quest_updated", [SHROOM_QUEST])
	var updated_count: int = get_signal_emit_count(QuestManager, "quest_updated")
	QuestManager.activate_quest(SHROOM_QUEST)
	assert_eq(get_signal_emit_count(QuestManager, "quest_updated"), updated_count, "Re-activating is a noop")


func test_unknown_quest_has_no_requirements_or_completion() -> void:
	assert_eq(QuestManager.get_quest_state("unknown_quest"), QuestManager.QuestState.LOCKED)
	assert_false(QuestManager.can_complete_quest("unknown_quest"))
	assert_false(QuestManager.complete_quest("unknown_quest"))
	assert_eq(QuestManager.get_remaining_required("unknown_quest", "shroom"), 0)
	assert_null(QuestManager.get_quest("unknown_quest"))


func test_remaining_required_and_unknown_quest() -> void:
	assert_eq(QuestManager.get_remaining_required("unknown_quest", "shroom"), 0)
	assert_eq(QuestManager.get_remaining_required(SHROOM_QUEST, "wood"), 0)
	_unlock_and_activate(SHROOM_QUEST)
	assert_eq(QuestManager.get_remaining_required(SHROOM_QUEST, "shroom"), 50)
	assert_eq(QuestManager.deposit_item(SHROOM_QUEST, "shroom", 20), 20)
	assert_eq(QuestManager.get_remaining_required(SHROOM_QUEST, "shroom"), 30)
	assert_eq(QuestManager.deposit_item(SHROOM_QUEST, "wood", 5), 0, "Unrequested item rejected")
	assert_eq(QuestManager.deposit_item(SHROOM_QUEST, "shroom", 0), 0)
	assert_eq(QuestManager.deposit_item(SHROOM_QUEST, "shroom", -4), 0)


func test_deposit_caps_at_remaining_requirement() -> void:
	_unlock_and_activate(SHROOM_QUEST)
	assert_eq(QuestManager.deposit_item(SHROOM_QUEST, "shroom", 999), 50)
	assert_eq(QuestManager.get_remaining_required(SHROOM_QUEST, "shroom"), 0)
	assert_eq(QuestManager.deposit_item(SHROOM_QUEST, "shroom", 1), 0)
	assert_true(QuestManager.can_complete_quest(SHROOM_QUEST))


func test_deposit_rejected_when_not_active_or_locked() -> void:
	assert_eq(QuestManager.deposit_item(SHROOM_QUEST, "shroom", 5), 0)
	QuestManager.unlock_quest(SHROOM_QUEST)
	assert_eq(QuestManager.deposit_item(SHROOM_QUEST, "shroom", 5), 0)
	assert_eq(QuestManager.deposit_from_inventory(SHROOM_QUEST, "shroom", 5), 0)
	assert_eq(QuestManager.deposit_from_inventory("unknown_quest", "shroom", 5), 0)
	assert_eq(QuestManager.deposit_from_inventory(SHROOM_QUEST, "shroom", 0), 0)


func test_deposit_from_inventory_limited_by_inventory_count() -> void:
	_unlock_and_activate(SHROOM_QUEST)
	Inventory.add_item(Registries.get_item("shroom"), 12)
	assert_eq(QuestManager.deposit_from_inventory(SHROOM_QUEST, "shroom", 50), 12)
	assert_eq(Inventory.count_item("shroom"), 0)
	assert_eq(QuestManager.get_remaining_required(SHROOM_QUEST, "shroom"), 38)
	assert_eq(QuestManager.deposit_from_inventory(SHROOM_QUEST, "shroom", 5), 0)
	# Unrequested item is not consumed.
	Inventory.add_item(Registries.get_item("wood"), 4)
	assert_eq(QuestManager.deposit_from_inventory(SHROOM_QUEST, "wood", 4), 0)
	assert_eq(Inventory.count_item("wood"), 4)


func test_complete_quest_requires_active_and_met_requirements() -> void:
	assert_false(QuestManager.complete_quest(SHROOM_QUEST))
	_unlock_and_activate(SHROOM_QUEST)
	assert_false(QuestManager.can_complete_quest(SHROOM_QUEST))
	assert_false(QuestManager.check_quest_completion(SHROOM_QUEST))
	assert_false(QuestManager.complete_quest(SHROOM_QUEST))
	QuestManager.deposit_item(SHROOM_QUEST, "shroom", 50)
	watch_signals(QuestManager)
	assert_true(QuestManager.check_quest_completion(SHROOM_QUEST))
	assert_true(QuestManager.complete_quest(SHROOM_QUEST))
	assert_true(QuestManager.is_quest_completed(SHROOM_QUEST))
	assert_false(QuestManager.complete_quest(SHROOM_QUEST), "Cannot complete twice")
	assert_signal_emitted_with_parameters(QuestManager, "quest_completed", [SHROOM_QUEST])
	assert_signal_emitted_with_parameters(QuestManager, "quest_updated", [SHROOM_QUEST])


func test_complete_quest_distributes_rewards_and_unlocks_recipe() -> void:
	_unlock_and_activate(SHROOM_QUEST)
	QuestManager.deposit_item(SHROOM_QUEST, "shroom", 50)
	assert_true(QuestManager.complete_quest(SHROOM_QUEST))
	assert_eq(Inventory.count_item("stone"), 50, "Reward stone should be granted")
	# Quest completion emits quest_completed; Registries listens and unlocks the recipe.
	assert_true(Registries.is_recipe_unlocked(Registries.WOOD_TO_ACORN_RECIPE_PATH))
	# Completing shroom collector unlocks build_base via its unlock condition chain.
	assert_eq(QuestManager.get_quest_state(BASE_QUEST), QuestManager.QuestState.UNLOCKED)


func test_backward_compatible_active_and_completed_getters() -> void:
	assert_eq(QuestManager.active_quests, {})
	assert_eq(QuestManager.completed_quests, {})
	_unlock_and_activate(SHROOM_QUEST)
	QuestManager.deposit_item(SHROOM_QUEST, "shroom", 10)
	var active: Dictionary = QuestManager.get_active_quests()
	assert_true(active.has(SHROOM_QUEST))
	assert_eq(int(active[SHROOM_QUEST]["current_items"].get("shroom", 0)), 10)
	QuestManager.deposit_item(SHROOM_QUEST, "shroom", 40)
	QuestManager.complete_quest(SHROOM_QUEST)
	assert_false(QuestManager.active_quests.has(SHROOM_QUEST))
	assert_true(QuestManager.get_completed_quests().has(SHROOM_QUEST))
	assert_true(QuestManager.completed_quests.has(SHROOM_QUEST))


func test_start_quest_compatibility_alias() -> void:
	QuestManager.unlock_quest(SHROOM_QUEST)
	QuestManager.start_quest(SHROOM_QUEST)
	assert_true(QuestManager.is_quest_active(SHROOM_QUEST))


func test_unlock_conditions_react_to_inventory() -> void:
	assert_eq(QuestManager.get_quest_state(SHROOM_QUEST), QuestManager.QuestState.LOCKED)
	Inventory.add_item(Registries.get_item("shroom"), 1)
	assert_eq(QuestManager.get_quest_state(SHROOM_QUEST), QuestManager.QuestState.UNLOCKED)


func test_build_base_unlocks_after_shroom_collector_completes() -> void:
	assert_eq(QuestManager.get_quest_state(BASE_QUEST), QuestManager.QuestState.LOCKED)
	_unlock_and_activate(SHROOM_QUEST)
	QuestManager.deposit_item(SHROOM_QUEST, "shroom", 50)
	QuestManager.complete_quest(SHROOM_QUEST)
	assert_eq(QuestManager.get_quest_state(BASE_QUEST), QuestManager.QuestState.UNLOCKED)


func test_save_data_is_deep_copied_and_restored() -> void:
	_unlock_and_activate(SHROOM_QUEST)
	QuestManager.deposit_item(SHROOM_QUEST, "shroom", 15)
	var data: Dictionary = QuestManager.to_save_data()
	var probe: Dictionary = data["states"]
	probe[SHROOM_QUEST] = QuestManager.QuestState.LOCKED
	probe = data["deposits"]
	probe[SHROOM_QUEST]["shroom"] = 99
	assert_true(QuestManager.is_quest_active(SHROOM_QUEST), "Save data mutation must not affect live state")
	assert_eq(QuestManager.get_remaining_required(SHROOM_QUEST, "shroom"), 35)
	data["states"][SHROOM_QUEST] = QuestManager.QuestState.ACTIVE
	data["deposits"][SHROOM_QUEST]["shroom"] = 15
	QuestManager.reset()
	assert_eq(QuestManager.get_quest_state(SHROOM_QUEST), QuestManager.QuestState.LOCKED)
	QuestManager.from_save_data(data)
	assert_true(QuestManager.is_quest_active(SHROOM_QUEST))
	assert_eq(QuestManager.get_remaining_required(SHROOM_QUEST, "shroom"), 35)


func test_reset_clears_states_and_deposits() -> void:
	_unlock_and_activate(SHROOM_QUEST)
	QuestManager.deposit_item(SHROOM_QUEST, "shroom", 10)
	QuestManager.complete_quest(SHROOM_QUEST)
	QuestManager.reset()
	assert_eq(QuestManager.get_quest_state(SHROOM_QUEST), QuestManager.QuestState.LOCKED)
	assert_false(QuestManager.is_quest_completed(SHROOM_QUEST))
	# Re-activating starts clean.
	_unlock_and_activate(SHROOM_QUEST)
	assert_eq(QuestManager.get_remaining_required(SHROOM_QUEST, "shroom"), 50)


func test_state_values_are_stable() -> void:
	assert_eq(QuestManager.QuestState.LOCKED, 0)
	assert_eq(QuestManager.QuestState.UNLOCKED, 1)
	assert_eq(QuestManager.QuestState.ACTIVE, 2)
	assert_eq(QuestManager.QuestState.COMPLETED, 3)
