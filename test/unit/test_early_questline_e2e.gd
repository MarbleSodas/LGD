extends GutTest

## Non-cheating end-to-end test of the canonical early-game questline (Q0 -> Q4).
## Starts from an empty inventory with zero starter trees/mushrooms, and acquires
## every resource strictly through real plant/harvest/build/quest APIs.

const WorldFixture = preload("res://test/helpers/world_fixture.gd")
const GLIDER_SCENE := preload("res://scenes/entities/npcs/glider.tscn")
const WOOD_TO_ACORN := "res://resources/recipes/wood_to_acorn.tres"


class FakeDialogueBox:
	extends Control

	signal dialogue_completed
	signal line_started(index: int)
	signal choice_selected(choice: DialogueChoice)
	signal action_selected(action_id: String)

	var opened_resources: Array = []

	func open(resource: DialogueResource, _reset: bool = true) -> void:
		opened_resources.append(resource)
		visible = true

	func open_custom(_speaker: String, _portrait: Texture2D) -> void:
		visible = true

	func close() -> void:
		visible = false

	func show_actions(_actions: Array, _prompt: String) -> void:
		pass

	func finish() -> void:
		dialogue_completed.emit()


var _fixture
var _system: PlantingSystem
var _glider
var _box: FakeDialogueBox
var _prev_scene: Node = null


func before_each() -> void:
	Inventory.reset()
	Registries.reset()
	QuestManager.reset()
	GameState.reset_progress()
	TimeManager.reset()
	DialogueManager.reset()
	_prev_scene = get_tree().current_scene
	_fixture = WorldFixture.new()
	_fixture.setup(32)
	get_tree().root.add_child(_fixture)
	get_tree().current_scene = _fixture
	await get_tree().process_frame
	_system = _fixture.planting_system
	_fixture.place_player_at_tile(Vector2i(0, 0))
	_glider = GLIDER_SCENE.instantiate()
	_glider.global_position = _fixture.tile_map.map_to_local(Vector2i(10, 10))
	_system.ysort_root.add_child(_glider)
	_box = FakeDialogueBox.new()
	add_child_autofree(_box)
	DialogueManager.register_dialogue_box(_box)
	await get_tree().process_frame


func after_each() -> void:
	if DialogueManager.is_active():
		DialogueManager.close_dialogue()
	DialogueManager.dialogue_box = null
	get_tree().current_scene = _prev_scene
	if is_instance_valid(_fixture):
		_fixture.queue_free()
	await get_tree().process_frame
	Inventory.reset()
	Registries.reset()
	QuestManager.reset()
	GameState.reset_progress()
	TimeManager.reset()


## Consumes real build_costs from Inventory and places the buildable via PlantingSystem.
func _player_build_at(coords: Vector2i, buildable_id: String) -> Node2D:
	assert_true(Registries.is_unlocked(buildable_id), "Buildable '%s' must be unlocked before building" % buildable_id)
	var item: BuildableItem = Registries.get_buildable(buildable_id)
	assert_not_null(item)
	for mat_id in item.build_costs:
		var cost: int = int(item.build_costs[mat_id])
		assert_gte(Inventory.count_item(str(mat_id)), cost, "Not enough %s to build %s" % [mat_id, buildable_id])
		assert_true(Inventory.consume_item(str(mat_id), cost))
	assert_true(_system.plant_item_at(coords, buildable_id))
	return _system.get_object_at(coords)


## Advances a regrowing plant to mature and harvests it into Inventory using real Plant.harvest().
func _harvest_plant(plant: Plant) -> void:
	assert_not_null(plant)
	plant._apply_stage(plant.growth_stages.size() - 1)
	assert_true(plant.is_harvest_ready())
	var result: Dictionary = plant.harvest()
	assert_false(result.is_empty())
	var item: InventoryItem = Registries.get_item(str(result["item_id"]))
	assert_not_null(item)
	assert_ne(Inventory.add_item(item, int(result["amount"])), -1)


func test_full_early_questline_reachable_from_zero_without_cheats() -> void:
	# Spawn 1 permanent starter stone deposit (world.gd spawns 7).
	assert_true(_system.plant_item_at(Vector2i(20, 20), "stone_deposit"))
	var stone_node: Node2D = _system.get_object_at(Vector2i(20, 20))
	assert_true(Inventory.is_empty())

	# --- Q0: Intro with Glider (+3 Dandelion Tufts) ---
	_glider.interact()
	assert_eq(_box.opened_resources[-1].dialogue_id, "glider_reveal")
	_box.finish()
	assert_eq(Inventory.count_item("dandelion_tuft"), 3)
	assert_eq(QuestManager.get_quest_state("quest_getting_started"), QuestManager.QuestState.UNLOCKED)

	# --- Q1: Getting Started (Bring 10 Dandelion Tufts -> Reward 3 Shrooms) ---
	_glider.interact()
	assert_eq(_box.opened_resources[-1].dialogue_id, "glider_q1_start")
	_box.finish()
	assert_true(QuestManager.is_quest_active("quest_getting_started"))

	var dandelions: Array[Plant] = []
	for i in range(3):
		dandelions.append(_player_build_at(Vector2i(2 + i, 2), "dandelion") as Plant)
	# Harvest 4 cycles -> 12 tufts (>= 10 needed for Q1).
	for _cycle in range(4):
		for d in dandelions:
			_harvest_plant(d)
	assert_eq(Inventory.count_item("dandelion_tuft"), 12)
	assert_true(QuestManager.complete_quest("quest_getting_started"))
	assert_eq(Inventory.count_item("dandelion_tuft"), 2, "Turning in Q1 consumes 10 tufts from inventory")
	assert_eq(Inventory.count_item("shroom"), 3)
	assert_false(GameState.get_flag("herbarium_unlocked"), "Herbarium unlocks after Q4 Mushroom Cottage, not Q1")
	assert_true(Registries.is_unlocked("mushroom_plant"))
	assert_true(Registries.is_unlocked("mushroom_house"))

	# --- Q2: Shrooms & Helper Mouse Huts (Build 1x Mushroom House -> Reward 3 Acorns) ---
	QuestManager.activate_quest("quest_shrooms_and_helpers")
	var mushrooms: Array[Plant] = []
	for i in range(3):
		mushrooms.append(_player_build_at(Vector2i(2 + i, 4), "mushroom_plant") as Plant)
	# Harvest 17 cycles -> 51 shrooms (>= 50 for mushroom_house).
	for _cycle in range(17):
		for m in mushrooms:
			_harvest_plant(m)
	assert_gte(Inventory.count_item("shroom"), 50)
	_player_build_at(Vector2i(8, 4), "mushroom_house")
	await get_tree().process_frame
	assert_true(QuestManager.can_complete_quest("quest_shrooms_and_helpers"))

	# Deleting the Mushroom House before turn-in decrements live progress immediately (H4).
	_system.deletion_manager._delete_single(Vector2i(8, 4))
	await get_tree().process_frame
	assert_false(QuestManager.can_complete_quest("quest_shrooms_and_helpers"))
	# Refunded 50 shrooms allow rebuilding immediately with zero loss.
	_player_build_at(Vector2i(8, 4), "mushroom_house")
	await get_tree().process_frame
	assert_true(QuestManager.complete_quest("quest_shrooms_and_helpers"))
	assert_eq(Inventory.count_item("acorn"), 3)
	assert_true(Registries.is_unlocked("tree"))

	# --- Q3: Trees & Acorns (Build 1x Barrel -> Unlocks Processor + wood_to_acorn) ---
	QuestManager.activate_quest("quest_trees_and_acorns")
	var trees: Array[Plant] = []
	for i in range(3):
		trees.append(_player_build_at(Vector2i(2 + i * 2, 7), "tree") as Plant)
	# 3 cycles of 3 trees * 3 wood = 27 wood (>= 20 for barrel).
	for _cycle in range(3):
		for t in trees:
			_harvest_plant(t)
	assert_true(Registries.is_unlocked("barrel"))
	assert_false(Registries.is_unlocked("processor"))
	_player_build_at(Vector2i(10, 7), "barrel")
	assert_true(QuestManager.complete_quest("quest_trees_and_acorns"))
	assert_true(Registries.is_unlocked("cozy_cottage"))
	assert_false(Registries.is_unlocked("processor"))

	# --- Q4: The Mushroom Cottage (Build 1x Cozy Cottage -> Unlocks Herbarium + Processor) ---
	QuestManager.activate_quest("quest_mushroom_cottage")
	for _cycle in range(3):
		for t in trees:
			_harvest_plant(t)
	for _cycle in range(7):
		for m in mushrooms:
			_harvest_plant(m)
	# 33 dandelion cycles on 3 plants -> 2 + 99 = 101 tufts (>= 100 for cottage).
	for _cycle in range(33):
		for d in dandelions:
			_harvest_plant(d)
	assert_gte(Inventory.count_item("wood"), 30)
	assert_gte(Inventory.count_item("shroom"), 20)
	assert_gte(Inventory.count_item("dandelion_tuft"), 100)
	_player_build_at(Vector2i(16, 4), "cozy_cottage")
	assert_true(QuestManager.complete_quest("quest_mushroom_cottage"))
	assert_true(GameState.get_flag("mushroom_cottage_built"))
	assert_true(GameState.get_flag("herbarium_unlocked"))
	assert_true(Registries.is_unlocked("processor"))
	assert_true(Registries.is_recipe_unlocked(WOOD_TO_ACORN))

	# --- Q5: The Processor (Build 1x Processor: 40 Wood, 10 Stone, 200 Tufts) ---
	QuestManager.activate_quest("quest_the_processor")
	# 5 more wood cycles -> >= 40 wood.
	for _cycle in range(5):
		for t in trees:
			_harvest_plant(t)
	# 10 stone harvests from starter stone deposit.
	for _s in range(10):
		var s_res: Dictionary = stone_node.harvest()
		Inventory.add_item(Registries.get_item(str(s_res["item_id"])), int(s_res["amount"]))
	# 67 dandelion cycles on 3 plants -> 1 + 201 = 202 tufts (>= 200 for processor).
	for _cycle in range(67):
		for d in dandelions:
			_harvest_plant(d)

	assert_gte(Inventory.count_item("wood"), 40)
	assert_gte(Inventory.count_item("stone"), 10)
	assert_gte(Inventory.count_item("dandelion_tuft"), 200)
	_player_build_at(Vector2i(12, 7), "processor")
	assert_true(QuestManager.complete_quest("quest_the_processor"))
	assert_true(TimeManager.is_time_active())
	assert_eq(TimeManager.current_day, 1)
	assert_eq(TimeManager.bucee_arrival_day, 2)
	assert_false(GameState.get_flag("bucee_arrived"), "Bucee should not arrive immediately on Day 1")
	assert_false(GameState.get_flag("dads_notes_unlocked"), "Dad's Notes should unlock when Bucee arrives on Day 2")
	assert_eq(QuestManager.get_quest_state("quest_bucees_store"), QuestManager.QuestState.LOCKED)

	# Rolling over to Year 1 Day 2 triggers Bucee's arrival.
	TimeManager.advance_to_next_day()
	assert_eq(TimeManager.current_day, 2)
	assert_true(GameState.get_flag("bucee_arrived"))
	assert_true(GameState.get_flag("dads_notes_unlocked"))
	assert_eq(QuestManager.get_quest_state("quest_bucees_store"), QuestManager.QuestState.UNLOCKED)


func test_full_inventory_blocks_reward_quest_completion_without_losing_rewards() -> void:
	QuestManager.unlock_quest("quest_getting_started")
	QuestManager.activate_quest("quest_getting_started")
	var tuft: InventoryItem = Registries.get_item("dandelion_tuft")
	var stone: InventoryItem = Registries.get_item("stone")
	# Slot 0 holds 15 tufts (5 remain after consuming 10, so no slot is freed).
	Inventory._slots[0] = {"item": tuft, "count": 15}
	for i in range(1, Inventory._slots.size()):
		Inventory._slots[i] = {"item": stone, "count": stone.max_stack}

	assert_true(QuestManager.are_requirements_met("quest_getting_started"))
	assert_eq(QuestManager.get_completion_block_reason("quest_getting_started"), "inventory_full")
	assert_false(QuestManager.can_complete_quest("quest_getting_started"))
	assert_false(QuestManager.complete_quest("quest_getting_started"))
	assert_true(QuestManager.is_quest_active("quest_getting_started"))
	assert_eq(Inventory.count_item("dandelion_tuft"), 15, "Blocked turn-in must not consume items")

	# Exact stack of 10 tufts frees slot 0 on turn-in, so rewards fit even when all slots are full.
	Inventory._slots[0] = {"item": tuft, "count": 10}
	assert_eq(QuestManager.get_completion_block_reason("quest_getting_started"), "")
	assert_true(QuestManager.complete_quest("quest_getting_started"))
	assert_eq(Inventory.count_item("dandelion_tuft"), 0)
	assert_eq(Inventory.count_item("shroom"), 3)
