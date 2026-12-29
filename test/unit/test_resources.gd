extends GutTest

## Unit tests for resource classes and the integrity of shipped resource data.


func test_dialogue_resource_defaults_and_fields() -> void:
	var resource := DialogueResource.new()
	assert_eq(resource.dialogue_id, "")
	assert_eq(resource.speaker_name, "")
	assert_null(resource.portrait)
	assert_eq(resource.entries.size(), 0)
	var entry := DialogueEntry.new()
	assert_eq(entry.text, "")
	assert_eq(entry.speaker_override, "")
	assert_null(entry.portrait_override)
	assert_eq(entry.expression, "")
	assert_eq(entry.translation_key, "")
	assert_eq(entry.quest_to_start, "")
	assert_eq(entry.quest_to_complete, "")
	assert_eq(entry.choices.size(), 0)
	var choice := DialogueChoice.new()
	assert_eq(choice.text, "")
	assert_null(choice.next_dialogue)
	assert_eq(choice.set_flag, "")
	assert_eq(choice.required_flag, "")
	assert_true(choice.required_flag_value)
	assert_eq(choice.hidden_if_flag, "")
	resource.entries.append(entry)
	resource.dialogue_id = "test"
	assert_eq(resource.entries[0], entry)


func test_processor_recipe_defaults() -> void:
	var recipe := ProcessorRecipe.new()
	assert_null(recipe.input_item)
	assert_eq(recipe.input_count, 1)
	assert_null(recipe.output_item)
	assert_eq(recipe.output_count, 1)
	assert_eq(recipe.processing_time, 3.0)
	assert_false(recipe.is_locked)


func test_buildable_item_defaults_and_enum() -> void:
	var item := BuildableItem.new()
	assert_eq(item.id, "")
	assert_eq(item.buildable_type, BuildableItem.BuildableType.PLANT)
	assert_eq(BuildableItem.BuildableType.PLANT, 0)
	assert_eq(BuildableItem.BuildableType.BUILDING, 1)
	assert_eq(item.display_name, "")
	assert_null(item.icon)
	assert_null(item.scene)
	assert_null(item.preview_texture)
	assert_eq(item.preview_frame, 0)
	assert_eq(item.preview_hframes, 1)
	assert_eq(item.preview_offset, Vector2.ZERO)
	assert_eq(item.placement_offset, Vector2.ZERO)
	assert_false(item.ignore_system_offset)
	assert_eq(item.footprint_size, Vector2i(1, 1))
	assert_false(item.supports_flip)
	assert_eq(item.build_costs, {})


func test_inventory_item_defaults() -> void:
	var item := InventoryItem.new()
	assert_eq(item.id, "")
	assert_eq(item.display_name, "")
	assert_null(item.icon)
	assert_eq(item.max_stack, 400)
	assert_eq(item.description, "")
	assert_eq(item.category, "Misc")


func test_npc_action_defaults() -> void:
	var action := NPCAction.new()
	assert_eq(action.action_id, "")
	assert_eq(action.display_name, "")
	assert_null(action.icon)
	assert_eq(action.requires_flag, "")
	assert_eq(action.disabled_if_flag, "")


func test_dialogue_choice_resource_assigns_next_dialogue() -> void:
	var next := DialogueResource.new()
	next.dialogue_id = "next"
	var choice := DialogueChoice.new()
	choice.next_dialogue = next
	assert_eq(choice.next_dialogue, next)


func test_shipped_items_are_valid() -> void:
	for id in ["wood", "stone", "acorn", "shroom", "dandelion_tuft"]:
		var item: InventoryItem = Registries.get_item(id)
		assert_not_null(item)
		assert_eq(item.id, id)
		assert_ne(item.display_name, "", "Item %s missing display name" % id)
		assert_not_null(item.icon, "Item %s missing icon" % id)
		assert_gt(item.max_stack, 0)


func test_shipped_buildables_are_valid() -> void:
	var ids: Array[String] = ["dandelion", "tree", "barrel", "mushroom_plant", "mushroom_house", "cozy_cottage", "processor"]
	for id in ids:
		var buildable: BuildableItem = Registries.get_buildable(id)
		assert_not_null(buildable, "Missing buildable %s" % id)
		if buildable == null:
			continue
		assert_eq(buildable.id, id)
		assert_ne(buildable.display_name, "")
		assert_not_null(buildable.scene, "Buildable %s missing scene" % id)
		if buildable.scene:
			assert_true(buildable.scene.can_instantiate(), "Buildable %s scene cannot instantiate" % id)
		for material_id in buildable.build_costs:
			assert_not_null(Registries.get_item(material_id), "Unknown cost item %s on %s" % [material_id, id])
			assert_gt(int(buildable.build_costs[material_id]), 0)


func test_cozy_cottage_and_mushroom_house_footprints() -> void:
	var cottage: BuildableItem = Registries.get_buildable("cozy_cottage")
	assert_eq(cottage.footprint_size, Vector2i(5, 2))
	assert_eq(cottage.max_count, 1)
	assert_true(cottage.ignore_system_offset)
	var house: BuildableItem = Registries.get_buildable("mushroom_house")
	assert_true(house.ignore_system_offset)
	var tree: BuildableItem = Registries.get_buildable("tree")
	assert_eq(tree.buildable_type, BuildableItem.BuildableType.PLANT)


func test_wood_to_acorn_recipe_resource() -> void:
	var recipe: ProcessorRecipe = load("res://resources/recipes/wood_to_acorn.tres")
	assert_not_null(recipe)
	assert_not_null(recipe.input_item)
	assert_not_null(recipe.output_item)
	assert_eq(recipe.input_item.id, "wood")
	assert_eq(recipe.output_item.id, "acorn")
	assert_gt(recipe.input_count, 0)
	assert_gt(recipe.output_count, 0)
	assert_gt(recipe.processing_time, 0.0)


func test_shipped_dialogues_are_valid() -> void:
	var dir := DirAccess.open("res://resources/dialogues/")
	assert_not_null(dir)
	for file_name in DirAccess.get_files_at("res://resources/dialogues/"):
		if not file_name.ends_with(".tres"):
			continue
		var resource: DialogueResource = load("res://resources/dialogues/" + file_name)
		assert_not_null(resource, "Could not load dialogue %s" % file_name)
		if resource == null:
			continue
		assert_ne(resource.dialogue_id, "", "Dialogue %s has no id" % file_name)
		assert_ne(resource.speaker_name, "", "Dialogue %s has no speaker" % file_name)
		assert_gt(resource.entries.size(), 0, "Dialogue %s has no entries" % file_name)
		for entry in resource.entries:
			assert_not_null(entry, "Dialogue %s has null entry" % file_name)
			if entry:
				assert_true(entry.text != "" or entry.translation_key != "", "Empty line in %s" % file_name)
				if entry.quest_to_start != "":
					assert_not_null(QuestManager.get_quest(entry.quest_to_start), "Unknown quest_to_start in %s" % file_name)
				if entry.quest_to_complete != "":
					assert_not_null(QuestManager.get_quest(entry.quest_to_complete), "Unknown quest_to_complete in %s" % file_name)
				for choice in entry.choices:
					assert_not_null(choice, "Null choice in %s" % file_name)
					if choice:
						assert_ne(choice.text, "", "Empty choice text in %s" % file_name)


func test_shipped_quests_are_valid() -> void:
	for quest_id in ["quest_getting_started", "quest_shrooms_and_helpers", "quest_trees_and_acorns", "quest_the_processor"]:
		var quest: QuestResource = QuestManager.get_quest(quest_id)
		assert_not_null(quest, "Missing quest %s" % quest_id)
		if quest == null:
			continue
		assert_eq(quest.id, quest_id)
		assert_ne(quest.title, "")
		for item_id in quest.required_items:
			assert_not_null(Registries.get_item(str(item_id)), "Unknown required item %s in %s" % [item_id, quest_id])
		for buildable_id in quest.required_buildings:
			assert_not_null(Registries.get_buildable(str(buildable_id)), "Unknown required building %s in %s" % [buildable_id, quest_id])
		for reward_id in quest.rewards:
			assert_not_null(Registries.get_item(str(reward_id)), "Unknown reward item %s in %s" % [reward_id, quest_id])
		for condition in quest.unlock_conditions:
			assert_not_null(condition, "Null condition in %s" % quest_id)


func test_glider_talk_npc_action_resource() -> void:
	var action: NPCAction = load("res://resources/npc_actions/glider_talk.tres")
	assert_not_null(action)
	assert_eq(action.action_id, "talk")
	assert_ne(action.display_name, "")


func test_quest_resource_or_operator_with_no_met_conditions() -> void:
	var quest := QuestResource.new()
	var first := QuestCondition.new()
	first.condition_type = QuestCondition.ConditionType.HAS_FLAG
	first.target_id = "flag_a"
	var second := QuestCondition.new()
	second.condition_type = QuestCondition.ConditionType.HAS_FLAG
	second.target_id = "flag_b"
	quest.unlock_conditions = [first, second]
	quest.condition_operator = "OR"
	assert_false(quest.are_conditions_met())
	GameState.set_flag("flag_a", true)
	assert_true(quest.are_conditions_met())
	GameState.reset_progress()


func test_quest_condition_required_count_has_item() -> void:
	Inventory.reset()
	var condition := QuestCondition.new()
	condition.condition_type = QuestCondition.ConditionType.HAS_ITEM
	condition.target_id = "wood"
	condition.required_count = 2
	assert_false(condition.is_met())
	Inventory.add_item(Registries.get_item("wood"), 1)
	assert_false(condition.is_met())
	Inventory.add_item(Registries.get_item("wood"), 1)
	assert_true(condition.is_met())
	Inventory.reset()
