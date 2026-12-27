extends GutTest

## Unit tests for QuestCondition evaluation, QuestResource condition operators,
## and QuestManager deposit/complete flow.

func before_each() -> void:
	Inventory.reset()
	Registries.reset()
	GameState.reset_progress()
	DialogueManager.reset()
	QuestManager.reset()
	await get_tree().process_frame


func _make_condition(type: QuestCondition.ConditionType, target: String, count: int = 1) -> QuestCondition:
	var condition := QuestCondition.new()
	condition.condition_type = type
	condition.target_id = target
	condition.required_count = count
	return condition


func test_has_item_condition() -> void:
	var condition := _make_condition(QuestCondition.ConditionType.HAS_ITEM, "wood", 3)
	assert_false(condition.is_met())
	Inventory.add_item(Registries.get_item("wood"), 2)
	assert_false(condition.is_met())
	Inventory.add_item(Registries.get_item("wood"), 1)
	assert_true(condition.is_met())


func test_has_flag_condition() -> void:
	var condition := _make_condition(QuestCondition.ConditionType.HAS_FLAG, "met_glider")
	assert_false(condition.is_met())
	GameState.set_flag("met_glider", true)
	assert_true(condition.is_met())


func test_dialogue_seen_condition() -> void:
	var condition := _make_condition(QuestCondition.ConditionType.DIALOGUE_SEEN, "glider_intro")
	assert_false(condition.is_met())
	DialogueManager.mark_shown("glider_intro")
	assert_true(condition.is_met())


func test_quest_completed_condition() -> void:
	var condition := _make_condition(QuestCondition.ConditionType.QUEST_COMPLETED, "quest_getting_started")
	assert_false(condition.is_met())
	QuestManager.unlock_quest("quest_getting_started")
	QuestManager.activate_quest("quest_getting_started")
	Inventory.add_item(Registries.get_item("dandelion_tuft"), 10)
	QuestManager.deposit_from_inventory("quest_getting_started", "dandelion_tuft", 10)
	assert_true(QuestManager.complete_quest("quest_getting_started"))
	assert_true(condition.is_met())


func test_quest_resource_and_operator() -> void:
	var quest := QuestResource.new()
	quest.unlock_conditions = [
		_make_condition(QuestCondition.ConditionType.HAS_FLAG, "a"),
		_make_condition(QuestCondition.ConditionType.HAS_FLAG, "b"),
	]
	quest.condition_operator = "AND"
	GameState.set_flag("a", true)
	assert_false(quest.are_conditions_met())
	GameState.set_flag("b", true)
	assert_true(quest.are_conditions_met())
	quest.condition_operator = "OR"
	GameState.reset_progress()
	assert_false(quest.are_conditions_met())
	GameState.set_flag("b", true)
	assert_true(quest.are_conditions_met())


func test_quest_resource_without_conditions_is_met() -> void:
	var quest := QuestResource.new()
	assert_true(quest.are_conditions_met())


func test_quest_manager_loads_getting_started() -> void:
	var quest: QuestResource = QuestManager.get_quest("quest_getting_started")
	assert_not_null(quest)
	assert_eq(quest.id, "quest_getting_started")
	assert_eq(int(quest.required_items.get("dandelion_tuft", 0)), 10)


func test_deposit_from_inventory_moves_items_transactionally() -> void:
	var quest_id := "quest_getting_started"
	QuestManager.unlock_quest(quest_id)
	QuestManager.activate_quest(quest_id)
	Inventory.add_item(Registries.get_item("dandelion_tuft"), 15)
	var deposited := QuestManager.deposit_from_inventory(quest_id, "dandelion_tuft", 10)
	assert_eq(deposited, 10)
	assert_eq(Inventory.count_item("dandelion_tuft"), 5)
	assert_true(QuestManager.can_complete_quest(quest_id))
	assert_true(QuestManager.complete_quest(quest_id))
	assert_true(QuestManager.is_quest_completed(quest_id))
	# Reward is 3 shrooms.
	assert_eq(Inventory.count_item("shroom"), 3)
	# Depositing after completion is rejected.
	assert_eq(QuestManager.deposit_from_inventory(quest_id, "dandelion_tuft", 1), 0)


func test_quest_save_roundtrip() -> void:
	var quest_id := "quest_getting_started"
	QuestManager.unlock_quest(quest_id)
	QuestManager.activate_quest(quest_id)
	var data := QuestManager.to_save_data()
	QuestManager.reset()
	assert_false(QuestManager.is_quest_active(quest_id))
	QuestManager.from_save_data(data)
	assert_true(QuestManager.is_quest_active(quest_id))
