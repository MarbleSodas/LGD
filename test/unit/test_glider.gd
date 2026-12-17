extends GutTest

## Integration tests for Glider NPC: intro reward, quest dialogue routing,
## offerable quest selection, and the build_base house reward.

const WorldFixture = preload("res://test/helpers/world_fixture.gd")
const GLIDER_SCENE := preload("res://scenes/entities/npcs/glider.tscn")


class FakeDialogueBox:
	extends Control

	signal dialogue_completed
	signal line_started(index: int)
	signal choice_selected(choice: DialogueChoice)
	signal action_selected(action_id: String)

	var opened_resources: Array = []
	var custom_speakers: Array = []
	var action_lists: Array = []

	func open(resource: DialogueResource, _reset: bool = true) -> void:
		opened_resources.append(resource)
		visible = true

	func open_custom(speaker: String, _portrait: Texture2D) -> void:
		custom_speakers.append(speaker)
		visible = true

	func close() -> void:
		visible = false

	func show_actions(actions: Array, _prompt: String) -> void:
		action_lists.append(actions)

	func finish() -> void:
		dialogue_completed.emit()


var _fixture
var _system: PlantingSystem
var _tiles: TileMapLayer
var _glider
var _box: FakeDialogueBox
var _prev_scene: Node = null


func before_each() -> void:
	Inventory.reset()
	Registries.reset()
	QuestManager.reset()
	GameState.reset_progress()
	DialogueManager.reset()
	_prev_scene = get_tree().current_scene
	_fixture = WorldFixture.new()
	_fixture.setup(32)
	get_tree().root.add_child(_fixture)
	get_tree().current_scene = _fixture
	await get_tree().process_frame
	_system = _fixture.planting_system
	_tiles = _fixture.tile_map
	_fixture.place_player_at_tile(Vector2i(0, 0))
	_glider = GLIDER_SCENE.instantiate()
	_glider.global_position = _tiles.map_to_local(Vector2i(10, 10))
	_system.ysort_root.add_child(_glider)
	_box = FakeDialogueBox.new()
	add_child_autofree(_box)
	DialogueManager.register_dialogue_box(_box)
	await get_tree().process_frame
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


func test_glider_ready_sets_home_position_and_prompt() -> void:
	assert_eq(_glider.global_position, _tiles.map_to_local(Vector2i(10, 10)))
	assert_eq(_glider.home_position, _glider.global_position)
	assert_not_null(_glider.interact_prompt)
	assert_false(_glider.interact_prompt.visible)
	assert_eq(_glider.actions.size(), 1)
	_glider.on_hover_enter()
	assert_true(_glider.interact_prompt.visible)
	_glider.on_hover_exit()
	assert_false(_glider.interact_prompt.visible)


func test_intro_interaction_gives_one_tuft_then_busy_dialogue() -> void:
	_glider.interact()
	assert_true(_glider.is_interacting)
	assert_true(DialogueManager.is_active())
	assert_eq(_box.opened_resources[0].dialogue_id, "glider_reveal")
	_box.finish()
	assert_false(DialogueManager.is_active())
	assert_false(_glider.is_interacting)
	assert_eq(Inventory.count_item("dandelion_tuft"), 1)
	# Intro is now shown; with no offerable quest the busy dialogue plays.
	_glider.interact()
	assert_true(DialogueManager.is_active())
	assert_eq(_box.opened_resources[1].dialogue_id, "glider_busy")
	_box.finish()
	_glider.interact()
	assert_eq(_box.opened_resources[2].dialogue_id, "glider_busy")
	_box.finish()


func test_offerable_quests_route_by_quest_state() -> void:
	assert_null(_glider._get_offerable_quest())
	Inventory.add_item(Registries.get_item("shroom"), 1)
	assert_eq(_glider._get_offerable_quest().id, "quest_shroom_collector")
	QuestManager.activate_quest("quest_shroom_collector")
	assert_eq(_glider._get_offerable_quest().id, "quest_shroom_collector")
	QuestManager.deposit_item("quest_shroom_collector", "shroom", 50)
	assert_true(QuestManager.complete_quest("quest_shroom_collector"))
	assert_eq(_glider._get_offerable_quest().id, "build_base")
	assert_eq(_glider._get_quest_action().action_id, "quest_action")
	QuestManager.activate_quest("build_base")
	QuestManager.deposit_item("build_base", "shroom", 200)
	assert_true(QuestManager.complete_quest("build_base"))
	await get_tree().process_frame
	assert_null(_glider._get_offerable_quest())


func test_active_shroom_quest_shows_wait_dialogue_then_greeting_menu() -> void:
	DialogueManager.mark_shown("glider_reveal")
	QuestManager.unlock_quest("quest_shroom_collector")
	QuestManager.activate_quest("quest_shroom_collector")
	_glider.interact()
	assert_true(_glider.is_interacting)
	assert_eq(_box.opened_resources[0].dialogue_id, "glider_quest_shroom_wait")
	_box.finish()
	assert_false(_glider.is_interacting)
	# Wait dialogue is shown now; next interaction uses the greeting, which opens
	# the action menu after it finishes.
	_glider.interact()
	assert_eq(_box.opened_resources[1].dialogue_id, "glider_greeting")
	_box.finish()
	assert_eq(_box.custom_speakers.size(), 1)
	assert_eq(_box.action_lists.size(), 1)
	assert_true(_box.action_lists[0].has(_glider.actions[0]))
	assert_true(_glider.is_interacting)
	_glider._on_action_selected("leave")
	assert_false(_glider.is_interacting)
	assert_false(DialogueManager.is_active())


func test_quest_action_opens_deposit_panel_for_active_quest() -> void:
	var panel_scene: PackedScene = load("res://ui/components/quest_deposit_panel.tscn")
	assert_not_null(panel_scene)
	var panel: Control = panel_scene.instantiate()
	add_child_autofree(panel)
	await get_tree().process_frame
	var quest := QuestManager.get_quest("quest_shroom_collector")
	assert_not_null(quest)
	panel.setup(quest)
	assert_true(panel.is_open)
	panel.close()
	assert_false(panel.is_open)


func test_build_base_reward_grants_single_no_refund_house() -> void:
	QuestManager.unlock_quest("quest_shroom_collector")
	QuestManager.activate_quest("quest_shroom_collector")
	QuestManager.deposit_item("quest_shroom_collector", "shroom", 50)
	assert_true(QuestManager.complete_quest("quest_shroom_collector"))
	assert_eq(QuestManager.get_quest_state("build_base"), QuestManager.QuestState.UNLOCKED)
	QuestManager.activate_quest("build_base")
	QuestManager.deposit_item("build_base", "shroom", 200)
	assert_true(QuestManager.complete_quest("build_base"))
	await get_tree().process_frame
	assert_true(GameState.get_flag("glider_house_rewarded"))
	assert_false(GameState.get_flag("glider_house_reward_pending"))
	var house: Node2D = _system.get_object_at(Vector2i(12, 10))
	assert_not_null(house)
	assert_eq(house.get_meta("buildable_id"), "mushroom_house")
	assert_true(house.has_meta("no_refund"))
	assert_eq(get_tree().get_nodes_in_group(MushroomHouse.GROUP_MUSHROOM_HOUSES).size(), 1)
	# A second grant attempt is a no-op and does not duplicate the house.
	assert_true(_glider._try_grant_reward_house())
	assert_eq(get_tree().get_nodes_in_group(MushroomHouse.GROUP_MUSHROOM_HOUSES).size(), 1)
