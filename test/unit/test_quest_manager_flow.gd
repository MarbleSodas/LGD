extends GutTest

## Additional coverage for QuestManager: unlock/activation chain, deposits,
## completion rewards, conditions, backward-compatible getters, signals, save/load,
## and built-in quest data.

const Q1 := "quest_getting_started"
const Q2 := "quest_shrooms_and_helpers"
const Q3 := "quest_trees_and_acorns"
const Q4 := "quest_the_processor"
const WOOD_TO_ACORN := "res://resources/recipes/wood_to_acorn.tres"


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
	var q1: QuestResource = QuestManager.get_quest(Q1)
	assert_not_null(q1)
	assert_eq(int(q1.required_items.get("dandelion_tuft", 0)), 10)
	assert_eq(int(q1.rewards.get("shroom", 0)), 3)
	var q2: QuestResource = QuestManager.get_quest(Q2)
	assert_not_null(q2)
	assert_eq(int(q2.required_buildings.get("mushroom_house", 0)), 1)
	assert_eq(q2.reward_dialogue_id, "glider_q2_complete")
	assert_true(q2.unlock_conditions.size() > 0)
	assert_not_null(QuestManager.get_quest(Q3))
	assert_not_null(QuestManager.get_quest(Q4))
	assert_null(QuestManager.get_quest("unknown_quest"))


func test_unlock_emits_once_and_only_from_locked() -> void:
	watch_signals(QuestManager)
	QuestManager.unlock_quest(Q1)
	assert_eq(QuestManager.get_quest_state(Q1), QuestManager.QuestState.UNLOCKED)
	assert_signal_emitted_with_parameters(QuestManager, "quest_unlocked", [Q1])
	QuestManager.unlock_quest(Q1)
	assert_eq(get_signal_emit_count(QuestManager, "quest_unlocked"), 1)


func test_activate_requires_unlocked_state() -> void:
	QuestManager.activate_quest(Q1)
	assert_eq(QuestManager.get_quest_state(Q1), QuestManager.QuestState.LOCKED)
	QuestManager.unlock_quest(Q1)
	watch_signals(QuestManager)
	QuestManager.activate_quest(Q1)
	assert_true(QuestManager.is_quest_active(Q1))
	assert_signal_emitted_with_parameters(QuestManager, "quest_activated", [Q1])
	assert_signal_emitted_with_parameters(QuestManager, "quest_started", [Q1])
	assert_signal_emitted_with_parameters(QuestManager, "quest_updated", [Q1])
	var updated_count: int = get_signal_emit_count(QuestManager, "quest_updated")
	QuestManager.activate_quest(Q1)
	assert_eq(get_signal_emit_count(QuestManager, "quest_updated"), updated_count, "Re-activating is a noop")


func test_unknown_quest_has_no_requirements_or_completion() -> void:
	assert_eq(QuestManager.get_quest_state("unknown_quest"), QuestManager.QuestState.LOCKED)
	assert_false(QuestManager.can_complete_quest("unknown_quest"))
	assert_false(QuestManager.complete_quest("unknown_quest"))
	assert_eq(QuestManager.get_remaining_required("unknown_quest", "dandelion_tuft"), 0)
	assert_null(QuestManager.get_quest("unknown_quest"))


func test_remaining_required_and_unknown_quest() -> void:
	assert_eq(QuestManager.get_remaining_required("unknown_quest", "dandelion_tuft"), 0)
	assert_eq(QuestManager.get_remaining_required(Q1, "wood"), 0)
	_unlock_and_activate(Q1)
	assert_eq(QuestManager.get_remaining_required(Q1, "dandelion_tuft"), 10)
	assert_eq(QuestManager.deposit_item(Q1, "dandelion_tuft", 4), 4)
	assert_eq(QuestManager.get_remaining_required(Q1, "dandelion_tuft"), 6)
	assert_eq(QuestManager.deposit_item(Q1, "wood", 5), 0, "Unrequested item rejected")
	assert_eq(QuestManager.deposit_item(Q1, "dandelion_tuft", 0), 0)
	assert_eq(QuestManager.deposit_item(Q1, "dandelion_tuft", -4), 0)


func test_deposit_caps_at_remaining_requirement() -> void:
	_unlock_and_activate(Q1)
	assert_eq(QuestManager.deposit_item(Q1, "dandelion_tuft", 999), 10)
	assert_eq(QuestManager.get_remaining_required(Q1, "dandelion_tuft"), 0)
	assert_eq(QuestManager.deposit_item(Q1, "dandelion_tuft", 1), 0)
	assert_true(QuestManager.can_complete_quest(Q1))


func test_deposit_rejected_when_not_active_or_locked() -> void:
	assert_eq(QuestManager.deposit_item(Q1, "dandelion_tuft", 5), 0)
	QuestManager.unlock_quest(Q1)
	assert_eq(QuestManager.deposit_item(Q1, "dandelion_tuft", 5), 0)
	assert_eq(QuestManager.deposit_from_inventory(Q1, "dandelion_tuft", 5), 0)
	assert_eq(QuestManager.deposit_from_inventory("unknown_quest", "dandelion_tuft", 5), 0)
	assert_eq(QuestManager.deposit_from_inventory(Q1, "dandelion_tuft", 0), 0)


func test_deposit_from_inventory_limited_by_inventory_count() -> void:
	_unlock_and_activate(Q1)
	Inventory.add_item(Registries.get_item("dandelion_tuft"), 6)
	assert_eq(QuestManager.deposit_from_inventory(Q1, "dandelion_tuft", 10), 6)
	assert_eq(Inventory.count_item("dandelion_tuft"), 0)
	assert_eq(QuestManager.get_remaining_required(Q1, "dandelion_tuft"), 4)
	assert_eq(QuestManager.deposit_from_inventory(Q1, "dandelion_tuft", 5), 0)
	# Unrequested item is not consumed.
	Inventory.add_item(Registries.get_item("wood"), 4)
	assert_eq(QuestManager.deposit_from_inventory(Q1, "wood", 4), 0)
	assert_eq(Inventory.count_item("wood"), 4)


func test_complete_quest_requires_active_and_met_requirements() -> void:
	assert_false(QuestManager.complete_quest(Q1))
	_unlock_and_activate(Q1)
	assert_false(QuestManager.can_complete_quest(Q1))
	assert_false(QuestManager.check_quest_completion(Q1))
	assert_false(QuestManager.complete_quest(Q1))
	QuestManager.deposit_item(Q1, "dandelion_tuft", 10)
	watch_signals(QuestManager)
	assert_true(QuestManager.check_quest_completion(Q1))
	assert_true(QuestManager.complete_quest(Q1))
	assert_true(QuestManager.is_quest_completed(Q1))
	assert_false(QuestManager.complete_quest(Q1), "Cannot complete twice")
	assert_signal_emitted_with_parameters(QuestManager, "quest_completed", [Q1])
	assert_signal_emitted_with_parameters(QuestManager, "quest_updated", [Q1])


func test_complete_q1_distributes_shrooms_sets_flag_and_unlocks_q2() -> void:
	_unlock_and_activate(Q1)
	QuestManager.deposit_item(Q1, "dandelion_tuft", 10)
	assert_true(QuestManager.complete_quest(Q1))
	assert_eq(Inventory.count_item("shroom"), 3, "Reward shrooms should be granted")
	assert_true(GameState.get_flag("herbarium_unlocked"))
	assert_eq(QuestManager.get_quest_state(Q2), QuestManager.QuestState.UNLOCKED)


func test_backward_compatible_active_and_completed_getters() -> void:
	assert_eq(QuestManager.active_quests, {})
	assert_eq(QuestManager.completed_quests, {})
	_unlock_and_activate(Q1)
	QuestManager.deposit_item(Q1, "dandelion_tuft", 4)
	var active: Dictionary = QuestManager.get_active_quests()
	assert_true(active.has(Q1))
	assert_eq(int(active[Q1]["current_items"].get("dandelion_tuft", 0)), 4)
	QuestManager.deposit_item(Q1, "dandelion_tuft", 6)
	QuestManager.complete_quest(Q1)
	assert_false(QuestManager.active_quests.has(Q1))
	assert_true(QuestManager.get_completed_quests().has(Q1))
	assert_true(QuestManager.completed_quests.has(Q1))


func test_start_quest_compatibility_alias() -> void:
	QuestManager.unlock_quest(Q1)
	QuestManager.start_quest(Q1)
	assert_true(QuestManager.is_quest_active(Q1))


func test_unlock_conditions_react_to_dialogue_seen() -> void:
	assert_eq(QuestManager.get_quest_state(Q1), QuestManager.QuestState.LOCKED)
	DialogueManager.mark_shown("glider_reveal")
	DialogueManager.dialogue_finished.emit()
	assert_eq(QuestManager.get_quest_state(Q1), QuestManager.QuestState.UNLOCKED)


func test_save_data_is_deep_copied_and_restored() -> void:
	_unlock_and_activate(Q1)
	QuestManager.deposit_item(Q1, "dandelion_tuft", 4)
	var data: Dictionary = QuestManager.to_save_data()
	var probe: Dictionary = data["states"]
	probe[Q1] = QuestManager.QuestState.LOCKED
	probe = data["deposits"]
	probe[Q1]["dandelion_tuft"] = 99
	assert_true(QuestManager.is_quest_active(Q1), "Save data mutation must not affect live state")
	assert_eq(QuestManager.get_remaining_required(Q1, "dandelion_tuft"), 6)
	data["states"][Q1] = QuestManager.QuestState.ACTIVE
	data["deposits"][Q1]["dandelion_tuft"] = 4
	QuestManager.reset()
	assert_eq(QuestManager.get_quest_state(Q1), QuestManager.QuestState.LOCKED)
	QuestManager.from_save_data(data)
	assert_true(QuestManager.is_quest_active(Q1))
	assert_eq(QuestManager.get_remaining_required(Q1, "dandelion_tuft"), 6)


func test_reset_clears_states_and_deposits() -> void:
	_unlock_and_activate(Q1)
	QuestManager.deposit_item(Q1, "dandelion_tuft", 10)
	QuestManager.complete_quest(Q1)
	QuestManager.reset()
	assert_eq(QuestManager.get_quest_state(Q1), QuestManager.QuestState.LOCKED)
	assert_false(QuestManager.is_quest_completed(Q1))
	# Re-activating starts clean.
	_unlock_and_activate(Q1)
	assert_eq(QuestManager.get_remaining_required(Q1, "dandelion_tuft"), 10)


func test_state_values_are_stable() -> void:
	assert_eq(QuestManager.QuestState.LOCKED, 0)
	assert_eq(QuestManager.QuestState.UNLOCKED, 1)
	assert_eq(QuestManager.QuestState.ACTIVE, 2)
	assert_eq(QuestManager.QuestState.COMPLETED, 3)
