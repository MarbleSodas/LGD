extends GutTest

## Integration tests for world buildings: DirectionalBuilding, BuildingBase,
## CozyCottage, StorageBuilding, ProcessorBuilding, and MushroomHouse config.

const WorldFixture = preload("res://test/helpers/world_fixture.gd")
const PROCESSOR_SCENE := preload("res://scenes/entities/buildables/buildings/processor_building.tscn")
const UI_SCENE := preload("res://ui/ui.tscn")

var _fixture
var _system: PlantingSystem
var _tiles: TileMapLayer
var _ui: CanvasLayer
var _prev_scene: Node = null


class FakeBuilding:
	extends BuildingBase

	var menu: Control = null
	var harvest_inventory: ContainerInventory = null

	func get_menu_node() -> Control:
		return menu

	func _open_menu(m: Control) -> void:
		m.is_open = true

	func get_harvest_inventory() -> ContainerInventory:
		return harvest_inventory


func before_each() -> void:
	Inventory.reset()
	Registries.reset()
	QuestManager.reset()
	GameState.reset_progress()
	DialogueManager.reset()
	_prev_scene = get_tree().current_scene
	_fixture = WorldFixture.new()
	_fixture.setup(32)
	# current_scene must be a direct child of root; add the fixture there so
	# MushroomHouse/ProcessorBuilding can discover PlantingSystem via current_scene.
	get_tree().root.add_child(_fixture)
	get_tree().current_scene = _fixture
	await get_tree().process_frame
	_system = _fixture.planting_system
	_tiles = _fixture.tile_map
	_ui = _fixture.ui_root


func after_each() -> void:
	get_tree().current_scene = _prev_scene
	if is_instance_valid(_fixture):
		_fixture.queue_free()
	await get_tree().process_frame
	Inventory.reset()
	Registries.reset()


func _add_stub_panel(panel_name: String, group: String = "") -> Control:
	var panel = _fixture.StubPanel.new()
	panel.name = panel_name
	if group != "":
		panel.add_to_group(group)
	_ui.add_child(panel)
	return panel


# ------------------------------------------------------------------------------
# DirectionalBuilding / CozyCottage
# ------------------------------------------------------------------------------

func test_directional_building_defaults_and_placement_data() -> void:
	var building := DirectionalBuilding.new()
	add_child_autofree(building)
	assert_eq(building.center_tile, Vector2i.ZERO)
	assert_false(building.is_flipped)
	assert_eq(building.get_center_tile(), Vector2i.ZERO)
	assert_eq(building.get_input_tile(), Vector2i.ZERO)
	assert_eq(building.get_output_tile(), Vector2i.ZERO)
	var origin_tiles: Array[Vector2i] = [Vector2i.ZERO]
	assert_eq(building.get_occupied_tiles(), origin_tiles)
	assert_eq(building.get_all_tiles(), origin_tiles)
	building.set_placement_data(Vector2i(3, 4), true)
	assert_eq(building.center_tile, Vector2i(3, 4))
	assert_true(building.is_flipped)
	assert_eq(building.get_center_tile(), Vector2i(3, 4))
	assert_eq(building.get_input_tile(), Vector2i(3, 4))
	assert_eq(building.get_output_tile(), Vector2i(3, 4))
	var placed_tiles: Array[Vector2i] = [Vector2i(3, 4)]
	assert_eq(building.get_occupied_tiles(), placed_tiles)


func test_cozy_cottage_footprint() -> void:
	var cottage := CozyCottage.new()
	add_child_autofree(cottage)
	assert_eq(cottage.get_center_tile(), Vector2i.ZERO)
	assert_eq(cottage.get_occupied_tiles().size(), 10)
	cottage.set_placement_data(Vector2i(6, 6), true)
	assert_eq(cottage.get_center_tile(), Vector2i(6, 6))
	var tiles: Array[Vector2i] = cottage.get_occupied_tiles()
	assert_eq(tiles.size(), 10)
	for x in range(4, 9):
		for y in range(5, 7):
			assert_has(tiles, Vector2i(x, y))


func test_cozy_cottage_door_and_taskboard_hotspots() -> void:
	_fixture.place_player_at_tile(Vector2i(10, 10))
	var cottage_scene: PackedScene = load("res://scenes/entities/buildables/buildings/cozy_cottage.tscn")
	var cottage: CozyCottage = cottage_scene.instantiate() as CozyCottage
	_system.ysort_root.add_child(cottage)
	await get_tree().process_frame
	assert_true(cottage.is_in_group(CozyCottage.GROUP_PLAYER_HOME))
	assert_false(cottage.has_method("interact"), "Cottage body should not directly save or interact")
	assert_not_null(cottage.door_area)
	assert_not_null(cottage.taskboard_area)

	# Door hotspot toggles prompt and emits enter_house_requested.
	assert_false(cottage.door_area.interact_prompt.visible)
	cottage.door_area.on_hover_enter()
	assert_true(cottage.door_area.interact_prompt.visible)
	cottage.door_area.on_hover_exit()
	assert_false(cottage.door_area.interact_prompt.visible)

	watch_signals(cottage)
	_system.interaction_manager.current_interacting_building = cottage.door_area
	cottage.door_area.interact()
	assert_signal_emitted_with_parameters(cottage, "enter_house_requested", [cottage])
	assert_null(_system.interaction_manager.current_interacting_building)

	# Taskboard hotspot toggles prompt and opens TaskboardPanel with active quests.
	var taskboard_scene: PackedScene = load("res://ui/components/taskboard_panel.tscn")
	var taskboard_panel: TaskboardPanel = taskboard_scene.instantiate() as TaskboardPanel
	_ui.add_child(taskboard_panel)
	await get_tree().process_frame

	QuestManager.unlock_quest("quest_getting_started")
	QuestManager.activate_quest("quest_getting_started")

	assert_false(cottage.taskboard_area.interact_prompt.visible)
	cottage.taskboard_area.on_hover_enter()
	assert_true(cottage.taskboard_area.interact_prompt.visible)
	cottage.taskboard_area.on_hover_exit()
	assert_false(cottage.taskboard_area.interact_prompt.visible)

	_system.interaction_manager.current_interacting_building = cottage.taskboard_area
	cottage.taskboard_area.interact()
	assert_true(taskboard_panel.is_open)
	assert_true(taskboard_panel.visible)
	assert_false(taskboard_panel.empty_label.visible)
	assert_gt(taskboard_panel.quest_list.get_child_count(), 0)
	assert_signal_emitted_with_parameters(cottage, "taskboard_opened", [cottage])

	cottage.taskboard_area.close_interaction()
	assert_false(taskboard_panel.is_open)
	assert_null(_system.interaction_manager.current_interacting_building)
	taskboard_panel.queue_free()


func test_cozy_cottage_hotspots_use_proximity_not_tile_hover() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_system.plant_item_at(Vector2i(10, 10), "cozy_cottage"))
	var cottage: CozyCottage = _system.get_object_at(Vector2i(10, 10)) as CozyCottage
	assert_not_null(cottage)
	await get_tree().process_frame

	var interaction: InteractionManager = _system.interaction_manager
	# Far away: neither hotspot is active.
	interaction._update_hover()
	assert_null(interaction.hovered_object)
	assert_false(cottage.door_area.interact_prompt.visible)
	assert_false(cottage.taskboard_area.interact_prompt.visible)

	# Stand in front of the door: door prompt activates by proximity alone.
	_fixture.player.global_position = cottage.door_area.global_position + Vector2(0.0, 32.0)
	interaction._update_hover()
	assert_eq(interaction.hovered_object, cottage.door_area)
	assert_true(cottage.door_area.interact_prompt.visible)
	assert_false(cottage.taskboard_area.interact_prompt.visible)

	# Move in front of the taskboard: switches prompt to taskboard.
	_fixture.player.global_position = cottage.taskboard_area.global_position + Vector2(0.0, 32.0)
	interaction._update_hover()
	assert_eq(interaction.hovered_object, cottage.taskboard_area)
	assert_false(cottage.door_area.interact_prompt.visible)
	assert_true(cottage.taskboard_area.interact_prompt.visible)

	# Move away again: clears proximity prompt.
	_fixture.place_player_at_tile(Vector2i(0, 0))
	interaction._update_hover()
	assert_null(interaction.hovered_object)
	assert_false(cottage.door_area.interact_prompt.visible)
	assert_false(cottage.taskboard_area.interact_prompt.visible)


func test_cottage_interior_bed_save_calendar_and_exit() -> void:
	var interior_scene: PackedScene = load("res://scenes/world/cottage_interior.tscn")
	var interior: CottageInterior = interior_scene.instantiate() as CottageInterior
	_fixture.add_child(interior)
	var calendar_scene: PackedScene = load("res://ui/components/calendar_panel.tscn")
	var calendar_panel: CalendarPanel = calendar_scene.instantiate() as CalendarPanel
	_ui.add_child(calendar_panel)
	await get_tree().process_frame

	# Glider's indoor walk area contains her spawn point.
	var glider_rect: Rect2 = interior.get_glider_walk_rect_global()
	assert_true(glider_rect.has_point(interior.get_glider_spawn_position()))

	watch_signals(interior)

	# Calendar opens and displays the current season.
	interior.open_calendar()
	assert_true(calendar_panel.is_open)
	assert_true(calendar_panel.visible)
	assert_true(calendar_panel.season_label.text.contains(TimeManager.get_season_name(TimeManager.current_season)))
	assert_signal_emitted(interior, "calendar_opened")
	calendar_panel.close()
	assert_false(calendar_panel.is_open)

	# Bed save handles empty world and real world cleanly.
	var prev_world_id: String = GameState.current_world_id
	var prev_world_name: String = GameState.current_world_name
	GameState.clear_current_world()
	assert_false(interior.save_at_bed())
	assert_signal_emitted_with_parameters(interior, "bed_saved", [false])

	var test_world_id: String = SaveManager.create_world("InteriorBedTestWorld")
	assert_ne(test_world_id, "")
	GameState.set_current_world(test_world_id, "InteriorBedTestWorld")
	assert_true(interior.save_at_bed())
	assert_signal_emitted_with_parameters(interior, "bed_saved", [true])
	assert_true(FileAccess.file_exists(SaveManager.SAVE_DIR + test_world_id + "/" + SaveManager.SAVE_FILE))

	# Basement hatch stays sealed on Days 1-10 and emits basement_requested on Day 11+.
	assert_not_null(interior.basement_area)
	TimeManager.unlock_time_system()
	for locked_day in [1, 5, 10]:
		GameState.set_flag("tinkerer_unlocked", false)
		TimeManager.set_day(locked_day)
		interior.request_basement()
		assert_signal_not_emitted(interior, "basement_requested")
	TimeManager.set_day(11)
	assert_true(ProgressionManager.is_tinkerer_unlocked())
	interior.request_basement()
	assert_signal_emitted(interior, "basement_requested")

	# Exit emits exit_requested.
	interior.request_exit()
	assert_signal_emitted(interior, "exit_requested")

	SaveManager.delete_world(test_world_id)
	if prev_world_id != "":
		GameState.set_current_world(prev_world_id, prev_world_name)
	else:
		GameState.clear_current_world()
	calendar_panel.queue_free()
	interior.queue_free()


# ------------------------------------------------------------------------------
# BuildingBase
# ------------------------------------------------------------------------------

func test_building_base_interaction_and_close_flow() -> void:
	var building := FakeBuilding.new()
	_system.ysort_root.add_child(building)
	await get_tree().process_frame
	var menu = _fixture.StubPanel.new()
	_ui.add_child(menu)
	building.menu = menu
	building.set_placement_data(Vector2i(2, 2), true)
	var data: Dictionary = building.get_base_save_data()
	assert_eq(data["center_tile_x"], 2)
	assert_eq(data["center_tile_y"], 2)
	assert_true(data["is_flipped"])
	assert_eq(data["version"], 2)
	building.load_base_save_data({"center_tile_x": 5, "center_tile_y": 6, "is_flipped": false})
	assert_eq(building.center_tile, Vector2i(5, 6))
	assert_false(building.is_flipped)
	building.interact()
	assert_true(building.is_interacting)
	building.close_interaction()
	assert_false(menu.is_open)
	assert_eq(menu.close_count, 1)
	_system.interaction_manager.current_interacting_building = building
	building.on_ui_closed()
	assert_false(building.is_interacting)
	assert_null(_system.interaction_manager.current_interacting_building)
	assert_eq(building.get_deposit_tile(), building.get_input_tile())
	assert_eq(building.get_harvest_tile(), building.get_output_tile())


func test_building_base_without_menu_warns_and_does_not_mark_interacting() -> void:
	var building := FakeBuilding.new()
	_system.ysort_root.add_child(building)
	await get_tree().process_frame
	# push_warning path only; ensure safe behavior.
	building.interact()
	assert_false(building.is_interacting)
	building.close_interaction()
	building.on_ui_closed()


func test_building_base_shared_harvest_logic() -> void:
	var building := FakeBuilding.new()
	_system.ysort_root.add_child(building)
	building.harvest_inventory = ContainerInventory.new(3)
	assert_false(building.is_harvest_ready())
	assert_eq(building.harvest(), {})
	building.harvest_inventory.set_slot(0, Registries.get_item("wood"), 4)
	building.harvest_inventory.set_slot(1, Registries.get_item("stone"), 3)
	assert_true(building.is_harvest_ready())
	var result: Dictionary = building.harvest(5)
	assert_eq(result["item_id"], "wood")
	assert_eq(result["amount"], 4)
	assert_eq(result["extra_items"], [{"item_id": "stone", "amount": 1}])
	assert_eq(building.harvest_inventory.count_item("wood"), 0)
	assert_eq(building.harvest_inventory.count_item("stone"), 2)
	# Draining everything makes it not ready.
	building.harvest(10)
	assert_false(building.is_harvest_ready())
	assert_eq(building.harvest(), {})


# ------------------------------------------------------------------------------
# StorageBuilding
# ------------------------------------------------------------------------------

func test_storage_building_container_harvest_and_orientation() -> void:
	var storage := StorageBuilding.new()
	storage.storage_slots = 3
	_system.ysort_root.add_child(storage)
	await get_tree().process_frame
	assert_not_null(storage.container)
	assert_eq(storage.container.slot_count, 3)
	storage.set_placement_data(Vector2i(9, 9), false)
	assert_eq(storage.get_center_tile(), Vector2i(9, 9))
	assert_eq(storage.get_deposit_tile(), Vector2i(9, 9))
	assert_eq(storage.get_harvest_tile(), Vector2i(9, 9))
	assert_eq(storage.get_container(), storage.container)
	assert_false(storage.is_harvest_ready())
	assert_eq(storage.harvest(), {})
	storage.container.add_item(Registries.get_item("wood"), 6)
	storage.container.set_slot(1, Registries.get_item("stone"), 2)
	assert_true(storage.is_harvest_ready())
	var harvested: Dictionary = storage.harvest(5)
	assert_eq(harvested["item_id"], "wood")
	assert_eq(harvested["amount"], 5)
	assert_eq(storage.container.count_item("wood"), 1)
	assert_eq(storage.container.count_item("stone"), 2)
	var next: Dictionary = storage.harvest(10)
	assert_eq(next["item_id"], "wood")
	assert_eq(next["amount"], 1)
	assert_eq(next["extra_items"], [{"item_id": "stone", "amount": 2}])
	assert_false(storage.is_harvest_ready())


func test_storage_building_interact_with_container_panel() -> void:
	var storage := StorageBuilding.new()
	storage.storage_slots = 2
	_system.ysort_root.add_child(storage)
	await get_tree().process_frame
	storage.container.add_item(Registries.get_item("shroom"), 4)
	var panel = _add_stub_panel("ContainerPanel")
	storage.interact()
	assert_true(storage.is_interacting)
	assert_true(panel.is_open)
	assert_eq(panel.open_calls.size(), 1)
	assert_eq(panel.open_calls[0][0], storage.container)
	assert_eq(panel.open_calls[0][1], "Storage Barrel")
	assert_eq(panel.open_calls[0][2], storage)
	storage.close_interaction()
	assert_false(panel.is_open)
	assert_eq(panel.close_count, 1)
	_system.interaction_manager.current_interacting_building = storage
	storage.on_ui_closed()
	assert_false(storage.is_interacting)
	assert_null(_system.interaction_manager.current_interacting_building)
	panel.queue_free()


func test_storage_building_save_load_roundtrip() -> void:
	var storage := StorageBuilding.new()
	storage.storage_slots = 3
	_system.ysort_root.add_child(storage)
	await get_tree().process_frame
	storage.set_placement_data(Vector2i(4, 7), true)
	storage.container.add_item(Registries.get_item("acorn"), 15)
	storage.container.set_slot(2, Registries.get_item("stone"), 2)
	var data: Dictionary = storage.get_save_data()
	assert_eq(data["version"], 2)
	assert_eq(data["center_tile_x"], 4)
	assert_eq(data["center_tile_y"], 7)
	assert_true(data["is_flipped"])
	var restored := StorageBuilding.new()
	restored.storage_slots = 3
	_system.ysort_root.add_child(restored)
	await get_tree().process_frame
	restored.load_save_data(data)
	assert_eq(restored.center_tile, Vector2i(4, 7))
	assert_true(restored.is_flipped)
	assert_eq(restored.container.count_item("acorn"), 15)
	assert_eq(restored.container.get_slot(2).item.id, "stone")
	assert_eq(restored.container.get_slot(2).count, 2)


# ------------------------------------------------------------------------------
# ProcessorBuilding
# ------------------------------------------------------------------------------

func _spawn_processor() -> ProcessorBuilding:
	var building: ProcessorBuilding = PROCESSOR_SCENE.instantiate()
	_system.ysort_root.add_child(building)
	await get_tree().process_frame
	return building


func _get_basic_unlocked_recipe(processor: ProcessorBuilding) -> ProcessorRecipe:
	for r in processor.recipes:
		if r != null and processor.is_recipe_unlocked(r) and r.extra_inputs.is_empty():
			if r.resource_path.ends_with("wood_to_acorn.tres"):
				return r
	for r in processor.recipes:
		if r != null and processor.is_recipe_unlocked(r) and r.extra_inputs.is_empty():
			return r
	return processor.recipes[0]


func test_processor_ready_loads_recipes_and_inventories() -> void:
	var processor: ProcessorBuilding = await _spawn_processor()
	assert_not_null(processor.input_inventory)
	assert_not_null(processor.output_inventory)
	assert_eq(processor.input_inventory.slot_count, 1)
	assert_eq(processor.output_inventory.slot_count, 1)
	assert_gt(processor.recipes.size(), 0)
	var has_wood_to_acorn: bool = false
	for r in processor.recipes:
		if r != null and r.resource_path.ends_with("wood_to_acorn.tres"):
			has_wood_to_acorn = true
			break
	assert_true(has_wood_to_acorn, "Processor must include wood_to_acorn.tres")
	assert_eq(processor.current_state, ProcessorBuilding.State.IDLE)
	assert_null(processor.selected_recipe)
	assert_eq(processor.get_wanted_item_id(), "")
	assert_eq(processor.get_processing_progress(), 0.0)
	assert_eq(processor.get_center_tile(), Vector2i.ZERO)
	assert_eq(processor.get_deposit_tile(), processor.get_input_tile())
	assert_eq(processor.get_harvest_tile(), processor.get_output_tile())
	assert_eq(processor.get_preferred_inventory("insert"), processor.input_inventory)
	assert_eq(processor.get_preferred_inventory("extract"), processor.output_inventory)
	assert_eq(processor.get_preferred_inventory("other"), processor.output_inventory)
	assert_eq(processor.get_container(), processor.input_inventory)
	assert_false(processor.is_harvest_ready())
	assert_eq(processor.harvest(), {})


func test_processor_selected_recipe_processes_to_output() -> void:
	var processor: ProcessorBuilding = await _spawn_processor()
	var recipe: ProcessorRecipe = _get_basic_unlocked_recipe(processor)
	watch_signals(processor)
	processor.set_selected_recipe(recipe)
	assert_eq(processor.selected_recipe, recipe)
	assert_eq(processor.get_wanted_item_id(), recipe.input_item.id)
	assert_signal_emitted_with_parameters(processor, "selected_recipe_changed", [recipe])
	# Same recipe is ignored.
	processor.set_selected_recipe(recipe)
	assert_eq(get_signal_emit_count(processor, "selected_recipe_changed"), 1)
	# Feeding matching input starts processing.
	processor.input_inventory.add_item(recipe.input_item, recipe.input_count)
	assert_eq(processor.current_state, ProcessorBuilding.State.PROCESSING)
	assert_eq(processor.current_recipe, recipe)
	assert_gt(processor.process_timer.time_left, 0.0)
	# Progress is 0.0 immediately after starting (timer just began), then climbs.
	assert_gte(processor.get_processing_progress(), 0.0)
	assert_lte(processor.get_processing_progress(), 1.0)
	# Complete immediately for a deterministic test.
	processor._on_process_timer_timeout()
	assert_eq(processor.current_state, ProcessorBuilding.State.IDLE)
	assert_eq(processor.input_inventory.get_slot(0), null)
	assert_eq(processor.output_inventory.count_item(recipe.output_item.id), recipe.output_count)
	assert_true(processor.is_harvest_ready())
	var output: Dictionary = processor.harvest(10)
	assert_eq(output["item_id"], recipe.output_item.id)
	assert_eq(output["amount"], recipe.output_count)
	assert_false(processor.is_harvest_ready())


func test_processor_wrong_input_does_not_start() -> void:
	var processor: ProcessorBuilding = await _spawn_processor()
	var recipe: ProcessorRecipe = _get_basic_unlocked_recipe(processor)
	processor.set_selected_recipe(recipe)
	processor.input_inventory.add_item(Registries.get_item("stone"), 1)
	assert_eq(processor.current_state, ProcessorBuilding.State.IDLE)


func test_processor_waits_for_output_and_resumes() -> void:
	var processor: ProcessorBuilding = await _spawn_processor()
	var recipe: ProcessorRecipe = _get_basic_unlocked_recipe(processor)
	processor.set_selected_recipe(recipe)
	# Start processing first (empty output accepts the output item).
	processor.input_inventory.add_item(recipe.input_item, recipe.input_count)
	assert_eq(processor.current_state, ProcessorBuilding.State.PROCESSING)
	# Block the output with a wrong item while processing.
	processor.output_inventory.add_item(Registries.get_item("stone"), 1)
	processor._on_process_timer_timeout()
	assert_eq(processor.current_state, ProcessorBuilding.State.WAITING_OUTPUT)
	assert_eq(processor.get_processing_progress(), 1.0)
	assert_eq(processor.input_inventory.count_item(recipe.input_item.id), recipe.input_count)
	# Freeing the output completes the recipe.
	processor.output_inventory.remove_item(0, 1)
	assert_eq(processor.current_state, ProcessorBuilding.State.IDLE)
	assert_eq(processor.input_inventory.count_item(recipe.input_item.id), 0)
	assert_eq(processor.output_inventory.count_item(recipe.output_item.id), recipe.output_count)


func test_processor_cancels_when_input_removed_mid_process() -> void:
	var processor: ProcessorBuilding = await _spawn_processor()
	var recipe: ProcessorRecipe = _get_basic_unlocked_recipe(processor)
	processor.set_selected_recipe(recipe)
	processor.input_inventory.add_item(recipe.input_item, recipe.input_count)
	assert_eq(processor.current_state, ProcessorBuilding.State.PROCESSING)
	processor.input_inventory.remove_item(0, recipe.input_count)
	assert_eq(processor.current_state, ProcessorBuilding.State.IDLE)
	assert_null(processor.current_recipe)


func test_processor_interact_and_close_via_menu() -> void:
	var processor: ProcessorBuilding = await _spawn_processor()
	var menu = _add_stub_panel("ProcessorMenu", "processor_menu")
	processor.interact()
	assert_true(processor.is_interacting)
	assert_true(menu.is_open)
	assert_eq(menu.current_building, processor)
	processor.close_interaction()
	assert_false(menu.is_open)
	# close_interaction for a different building does not close the menu.
	menu.is_open = true
	menu.current_building = _fixture
	processor.close_interaction()
	assert_false(processor.is_interacting)
	assert_true(menu.is_open)
	_system.interaction_manager.current_interacting_building = processor
	processor.on_ui_closed()
	assert_null(_system.interaction_manager.current_interacting_building)
	menu.queue_free()
	await get_tree().process_frame
	processor.interact()
	assert_false(processor.is_interacting)


func test_building_menus_close_also_closes_inventory() -> void:
	var processor: ProcessorBuilding = await _spawn_processor()
	var ui_root: Node = UI_SCENE.instantiate()
	add_child_autofree(ui_root)
	await get_tree().process_frame

	var processor_menu: Control = ui_root.get_node("ProcessorMenu")
	var inventory_panel: Control = ui_root.get_node("InventoryPanel")

	# Opening processor menu opens inventory panel.
	processor_menu.open(processor.input_inventory, processor.output_inventory, processor)
	assert_true(processor_menu.is_open)
	assert_true(inventory_panel.is_open)

	# Closing processor menu via close() also closes inventory panel.
	processor_menu.close()
	assert_false(processor_menu.is_open)
	assert_false(inventory_panel.is_open)

	# Re-open and close via toggle_inventory input; inventory should close and not toggle back open.
	processor_menu.open(processor.input_inventory, processor.output_inventory, processor)
	assert_true(processor_menu.is_open)
	assert_true(inventory_panel.is_open)

	var toggle_event := InputEventAction.new()
	toggle_event.action = "toggle_inventory"
	toggle_event.pressed = true
	get_viewport().push_input(toggle_event)
	await get_tree().process_frame

	assert_false(processor_menu.is_open)
	assert_false(inventory_panel.is_open)

	var storage := StorageBuilding.new()
	storage.storage_slots = 4
	_system.ysort_root.add_child(storage)
	var container_panel: Control = ui_root.get_node("ContainerPanel")

	# Opening container panel opens inventory panel.
	container_panel.open(storage.get_container(), "Storage Barrel", storage)
	assert_true(container_panel.is_open)
	assert_true(inventory_panel.is_open)

	# Closing container panel via close() also closes inventory panel.
	container_panel.close()
	assert_false(container_panel.is_open)
	assert_false(inventory_panel.is_open)

	# Re-open and close via toggle_inventory input; inventory should close and not toggle back open.
	container_panel.open(storage.get_container(), "Storage Barrel", storage)
	assert_true(container_panel.is_open)
	assert_true(inventory_panel.is_open)

	var toggle_event2 := InputEventAction.new()
	toggle_event2.action = "toggle_inventory"
	toggle_event2.pressed = true
	get_viewport().push_input(toggle_event2)
	await get_tree().process_frame

	assert_false(container_panel.is_open)
	assert_false(inventory_panel.is_open)


func test_processor_save_load_roundtrip_and_return_items() -> void:
	var processor: ProcessorBuilding = await _spawn_processor()
	var recipe: ProcessorRecipe = _get_basic_unlocked_recipe(processor)
	processor.set_placement_data(Vector2i(3, 3), true)
	processor.set_selected_recipe(recipe)
	processor.input_inventory.add_item(recipe.input_item, recipe.input_count)
	processor.output_inventory.add_item(Registries.get_item("stone"), 2)
	var data: Dictionary = processor.get_save_data()
	assert_eq(data["version"], 2)
	assert_eq(data["center_tile_x"], 3)
	assert_eq(data["selected_recipe_id"], recipe.resource_path)
	assert_eq(data["current_recipe_id"], recipe.resource_path)
	var restored: ProcessorBuilding = await _spawn_processor()
	restored.load_save_data(data)
	assert_eq(restored.center_tile, Vector2i(3, 3))
	assert_true(restored.is_flipped)
	assert_eq(restored.selected_recipe, recipe)
	assert_eq(restored.current_recipe, recipe)
	assert_eq(restored.current_state, ProcessorBuilding.State.PROCESSING)
	assert_eq(restored.input_inventory.count_item(recipe.input_item.id), recipe.input_count)
	assert_eq(restored.output_inventory.count_item("stone"), 2)
	# Refunds are reported via get_refund_items(); freeing during reload does not duplicate into Inventory.
	var refunds: Dictionary = processor.get_refund_items()
	assert_eq(refunds.get(recipe.input_item.id, 0), recipe.input_count)
	assert_eq(refunds.get("stone", 0), 2)
	Inventory.reset()
	processor.queue_free()
	await get_tree().process_frame
	assert_eq(Inventory.count_item(recipe.input_item.id), 0)
	assert_eq(Inventory.count_item("stone"), 0)


# ------------------------------------------------------------------------------
# MushroomHouse configuration
# ------------------------------------------------------------------------------

func _spawn_house(home_tile: Vector2i = Vector2i(20, 20)) -> MushroomHouse:
	var house := MushroomHouse.new()
	house.global_position = _tiles.map_to_local(home_tile)
	_system.ysort_root.add_child(house)
	await get_tree().process_frame
	await get_tree().process_frame
	return house


func test_mushroom_house_ready_spawns_rat_and_rest_position() -> void:
	var house: MushroomHouse = await _spawn_house(Vector2i(20, 20))
	assert_true(house.is_in_group(MushroomHouse.GROUP_MUSHROOM_HOUSES))
	assert_eq(house.planting_system, _system)
	assert_eq(house.tile_map, _tiles)
	assert_not_null(house.rat_instance)
	assert_eq(house.rat_instance.home_building, house)
	assert_eq(house.rat_instance.planting_system, _system)
	assert_eq(house.rat_instance.tile_map, _tiles)
	assert_eq(house.get_rest_position(), house.global_position + MushroomHouse.FRONT_DOOR_OFFSET)
	assert_eq(house.get_source_count(), 0)
	assert_eq(house.get_output_count(), 0)
	assert_eq(house.get_output_info(), "None")
	assert_eq(house.get_output_priority(Vector2i(20, 20)), 0)


func test_mushroom_house_operating_range() -> void:
	var house: MushroomHouse = await _spawn_house(Vector2i(20, 20))
	assert_true(house.is_tile_in_operating_range(Vector2i(20, 20)))
	assert_true(house.is_tile_in_operating_range(Vector2i(50, 20)))
	assert_true(house.is_tile_in_operating_range(Vector2i(20, -10)))
	assert_false(house.is_tile_in_operating_range(Vector2i(51, 20)))
	assert_false(house.is_tile_in_operating_range(Vector2i(20, 51)))


func test_mushroom_house_sources_validation_and_max() -> void:
	var house: MushroomHouse = await _spawn_house(Vector2i(20, 20))
	# Empty in-range tile allowed as a managed source.
	assert_true(house.can_add_source(Vector2i(21, 20)))
	# Out of range rejected.
	assert_false(house.can_add_source(Vector2i(60, 20)))
	assert_false(house.add_source(Vector2i(60, 20)))
	# Harvestable plant allowed.
	assert_true(_system.plant_item_at(Vector2i(22, 20), "dandelion"))
	assert_true(house.can_add_source(Vector2i(22, 20)))
	# Storage container is not a source because it has harvest too; valid.
	assert_true(_system.plant_item_at(Vector2i(23, 20), "barrel"))
	assert_true(house.can_add_source(Vector2i(23, 20)))
	# Add, duplicate, and remove.
	assert_true(house.add_source(Vector2i(21, 20)))
	assert_eq(house.get_source_count(), 1)
	assert_false(house.add_source(Vector2i(21, 20)))
	assert_false(house.add_source(Vector2i(70, 20)))
	house.remove_source(Vector2i(21, 20))
	assert_eq(house.get_source_count(), 0)
	# Max 10 sources.
	for i in range(MushroomHouse.MAX_SOURCES):
		assert_true(house.add_source(Vector2i(10 + i, 10)), "Source %d should be addable" % i)
	assert_eq(house.get_source_count(), MushroomHouse.MAX_SOURCES)
	assert_false(house.add_source(Vector2i(1, 1)))


func test_mushroom_house_outputs_priority_and_validation() -> void:
	var house: MushroomHouse = await _spawn_house(Vector2i(20, 20))
	# Empty tile is not a valid output.
	assert_false(house.can_set_output(Vector2i(21, 20)))
	assert_false(house.toggle_output(Vector2i(21, 20)))
	assert_true(_system.plant_item_at(Vector2i(22, 20), "barrel"))
	assert_true(_system.plant_item_at(Vector2i(23, 20), "barrel"))
	assert_true(house.can_set_output(Vector2i(22, 20)))
	assert_true(house.toggle_output(Vector2i(22, 20)))
	assert_eq(house.get_output_count(), 1)
	assert_eq(house.get_output_priority(Vector2i(22, 20)), 1)
	assert_true(house.get_output_info().contains("22"))
	assert_true(house.toggle_output(Vector2i(23, 20)))
	assert_eq(house.get_output_priority(Vector2i(23, 20)), 2)
	assert_eq(house.get_output_priority(Vector2i(22, 20)), 1)
	assert_eq(house.get_output_info(), "2 defined")
	# Mutual exclusivity between sources and outputs.
	assert_false(house.add_source(Vector2i(22, 20)))
	assert_true(house.toggle_output(Vector2i(22, 20)))
	assert_eq(house.get_output_count(), 1)
	assert_eq(house.get_output_priority(Vector2i(23, 20)), 1)
	assert_true(house.add_source(Vector2i(22, 20)))
	assert_false(house.toggle_output(Vector2i(22, 20)))
	house.remove_source(Vector2i(22, 20))
	assert_true(house.toggle_output(Vector2i(23, 20)), "Removing existing output succeeds")
	assert_eq(house.get_output_count(), 0)
	# Out of range tile rejected.
	assert_false(house.is_tile_in_operating_range(Vector2i(70, 20)))
	# Fill outputs up to the maximum, then the next one is rejected.
	_fixture.place_player_at_tile(Vector2i(0, 0))
	for i in range(MushroomHouse.MAX_OUTPUTS + 1):
		var coords := Vector2i(4 + i, 22)
		assert_true(_system.plant_item_at(coords, "barrel"), "Could spawn barrel at %s" % coords)
		var added: bool = house.toggle_output(coords)
		if i < MushroomHouse.MAX_OUTPUTS:
			assert_true(added, "Output %d should be addable" % i)
		else:
			assert_false(added, "Output beyond max should be rejected")
	assert_eq(house.get_output_count(), MushroomHouse.MAX_OUTPUTS)


func test_mushroom_house_assigned_to_others_and_hover() -> void:
	var house: MushroomHouse = await _spawn_house(Vector2i(20, 20))
	var other: MushroomHouse = await _spawn_house(Vector2i(60, 60))
	assert_true(house.add_source(Vector2i(21, 20)))
	assert_true(house.is_tile_assigned_to_others(Vector2i(21, 20)) == false)
	assert_true(other.is_tile_assigned_to_others(Vector2i(21, 20)))
	# Out of range for the other house anyway.
	assert_false(other.add_source(Vector2i(21, 20)))
	# Hover validity and clearing.
	house.update_hover(Vector2i(22, 20))
	assert_eq(house.hover_coords, Vector2i(22, 20))
	assert_true(house.hover_valid)
	house.update_hover(Vector2i(99, 99))
	assert_false(house.hover_valid)
	house.clear_hover()
	assert_eq(house.hover_coords, Vector2i.MAX)
	# Visual toggle.
	house.set_show_visuals(true)
	assert_true(house.show_debug_visuals)
	house.set_show_visuals(false)
	assert_false(house.show_debug_visuals)
	house.on_hover_enter()
	assert_true(house.show_debug_visuals)
	house.on_hover_exit()
	assert_false(house.show_debug_visuals)


func test_mushroom_house_interact_with_rat_manager_panel() -> void:
	var house: MushroomHouse = await _spawn_house(Vector2i(20, 20))
	var panel = _add_stub_panel("RatManagerPanel")
	house.interact()
	assert_true(house.is_interacting)
	assert_true(house.show_debug_visuals)
	assert_true(panel.is_open)
	assert_eq(panel.open_calls[0][0], house)
	house.on_ui_closed()
	assert_false(house.is_interacting)
	assert_false(house.show_debug_visuals)
	house.interact()
	house.close_interaction()
	assert_false(panel.is_open)
	panel.queue_free()


func test_mushroom_house_save_load_roundtrip() -> void:
	var house: MushroomHouse = await _spawn_house(Vector2i(20, 20))
	assert_true(house.add_source(Vector2i(21, 20)))
	assert_true(_system.plant_item_at(Vector2i(22, 20), "barrel"))
	assert_true(house.toggle_output(Vector2i(22, 20)))
	house.rat_instance.inventory.add_item("shroom", 3)
	var data: Dictionary = house.get_save_data()
	assert_eq(data["sources"], [{"x": 21, "y": 20}])
	assert_eq(data["outputs"], [{"x": 22, "y": 20}])
	assert_true(data.has("rat"))
	assert_false(data.has("no_refund"))
	var restored: MushroomHouse = await _spawn_house(Vector2i(30, 30))
	restored.load_save_data(data)
	assert_eq(restored.assigned_sources.size(), 1)
	assert_eq(restored.assigned_sources[0], Vector2i(21, 20))
	assert_eq(restored.assigned_outputs.size(), 1)
	assert_eq(restored.assigned_outputs[0], Vector2i(22, 20))
	assert_eq(restored.rat_instance.inventory.items.get("shroom"), 3)
	var no_refund_data: Dictionary = data.duplicate(true)
	no_refund_data["no_refund"] = true
	restored.load_save_data(no_refund_data)
	assert_true(restored.has_meta("no_refund"))
	restored.load_save_data(data)
	assert_false(restored.has_meta("no_refund"))


func test_mushroom_house_output_badge_uses_ui_font() -> void:
	assert_not_null(MushroomHouse.PRIORITY_BADGE_FONT)
	assert_eq(
		MushroomHouse.PRIORITY_BADGE_FONT.resource_path,
		"res://assets/sproutlands/fonts/friendlyscribbles.ttf"
	)
