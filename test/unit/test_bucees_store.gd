extends GutTest

const STORE_SCENE = preload("res://scenes/entities/buildables/buildings/bucees_store.tscn")
const STORE_MENU_SCENE = preload("res://ui/bucees_store_menu.tscn")
const WorldFixture = preload("res://test/helpers/world_fixture.gd")


func before_each() -> void:
	SaveManager.reset_game_state()


func after_each() -> void:
	SaveManager.reset_game_state()


func test_bucees_store_buildable_registered_with_gdd_cost() -> void:
	var buildable: BuildableItem = Registries.get_buildable("bucees_store")
	assert_not_null(buildable, "bucees_store should be registered in Registries")
	assert_eq(buildable.display_name, "Bucee's Store")
	assert_eq(buildable.max_count, 1)
	assert_eq(buildable.footprint_size, Vector2i(6, 2))
	assert_eq(int(buildable.build_costs.get("wood", 0)), 100)
	assert_eq(int(buildable.build_costs.get("stone", 0)), 40)
	assert_eq(int(buildable.build_costs.get("dandelion_tuft", 0)), 1000)
	assert_eq(int(buildable.build_costs.get("shroom", 0)), 200)


func test_bucees_store_unlocks_when_quest_activated_and_reconciles_from_save() -> void:
	assert_false(Registries.is_unlocked("bucees_store"), "Should stay locked before quest activation")

	QuestManager.unlock_quest("quest_bucees_store")
	assert_false(Registries.is_unlocked("bucees_store"), "Should stay locked until quest is activated")

	QuestManager.activate_quest("quest_bucees_store")
	assert_true(Registries.is_unlocked("bucees_store"), "Activating quest_bucees_store must unlock bucees_store")
	assert_eq(Registries.get_hotbar_item(7), Registries.get_buildable("bucees_store"))

	# Simulate loading an older save where quest_bucees_store is already active without bucees_store unlocked.
	Registries.reset()
	assert_false(Registries.is_unlocked("bucees_store"))
	QuestManager.from_save_data({"states": {"quest_bucees_store": QuestManager.QuestState.ACTIVE}})
	Registries.reconcile_progression()
	assert_true(Registries.is_unlocked("bucees_store"), "reconcile_progression must unlock buildable for active quest")


func test_bucees_store_footprint_placement_quest_completion_and_save_roundtrip() -> void:
	var fixture: WorldFixture = WorldFixture.new()
	fixture.setup(32)
	add_child_autofree(fixture)
	await get_tree().process_frame

	fixture.place_player_at_tile(Vector2i(0, 0))
	QuestManager.unlock_quest("quest_bucees_store")
	QuestManager.activate_quest("quest_bucees_store")
	assert_true(Registries.is_unlocked("bucees_store"))
	assert_false(QuestManager.can_complete_quest("quest_bucees_store"))

	var center := Vector2i(10, 10)
	assert_true(fixture.planting_system.plant_item_at(center, "bucees_store"))
	var store: BuceesStore = fixture.planting_system.get_object_at(center) as BuceesStore
	assert_not_null(store)
	assert_eq(store.get_center_tile(), center)

	var occupied: Array[Vector2i] = store.get_occupied_tiles()
	assert_eq(occupied.size(), 12, "6x2 footprint should occupy 12 tiles")
	for x in range(7, 13):
		for y in range(9, 11):
			var tile := Vector2i(x, y)
			assert_has(occupied, tile)
			assert_eq(fixture.planting_system.get_object_at(tile), store)

	# Max count of 1 prevents placing a second store.
	assert_false(fixture.planting_system.plant_item_at(Vector2i(20, 10), "bucees_store"))

	# Quest can now be completed and sets bucees_store_built flag.
	assert_true(QuestManager.can_complete_quest("quest_bucees_store"))
	assert_true(QuestManager.complete_quest("quest_bucees_store"))
	assert_true(GameState.get_flag("bucees_store_built"))

	# Save and reload preserves center tile and all 12 occupied tiles.
	var saved: Dictionary = fixture.planting_system.to_save_data()
	fixture.planting_system.from_save_data(saved)
	await get_tree().process_frame
	var restored: BuceesStore = fixture.planting_system.get_object_at(center) as BuceesStore
	assert_not_null(restored)
	assert_eq(restored.get_center_tile(), center)
	assert_eq(fixture.planting_system.get_object_at(Vector2i(7, 9)), restored)
	assert_eq(fixture.planting_system.get_object_at(Vector2i(12, 10)), restored)


func test_bucees_store_uses_proximity_hotspot_without_tile_circle_highlight() -> void:
	var fixture: WorldFixture = WorldFixture.new()
	fixture.setup(32)
	add_child_autofree(fixture)
	await get_tree().process_frame

	fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(fixture.planting_system.plant_item_at(Vector2i(10, 10), "bucees_store"))
	var store: BuceesStore = fixture.planting_system.get_object_at(Vector2i(10, 10)) as BuceesStore
	assert_not_null(store)
	assert_false(store.is_in_group("interactable"), "Store should use proximity hotspot, not interactable circle highlight")
	assert_not_null(store.shop_area)
	await get_tree().process_frame

	var interaction: InteractionManager = fixture.planting_system.interaction_manager
	interaction._update_hover()
	assert_null(interaction.hovered_object)
	assert_false(store.shop_area.interact_prompt.visible)

	# Standing in front of the storefront activates the proximity prompt.
	fixture.player.global_position = store.shop_area.global_position + Vector2(0.0, 32.0)
	interaction._update_hover()
	assert_eq(interaction.hovered_object, store.shop_area)
	assert_true(store.shop_area.interact_prompt.visible)

	# Opening via hotspot emits enter_store_requested and falls back to BuceesStoreMenu when outside World.
	var menu: Control = STORE_MENU_SCENE.instantiate() as Control
	fixture.ui_root.add_child(menu)
	await get_tree().process_frame

	watch_signals(store)
	interaction.current_interacting_building = store.shop_area
	store.shop_area.interact()
	assert_signal_emitted_with_parameters(store, "enter_store_requested", [store])
	assert_true(menu.is_open)
	assert_true(menu.visible)

	store.shop_area.close_interaction()
	assert_false(menu.is_open)
	assert_null(interaction.current_interacting_building)
	menu.queue_free()


func test_bucees_store_interior_counter_and_exit() -> void:
	var fixture: WorldFixture = WorldFixture.new()
	fixture.setup(32)
	add_child_autofree(fixture)
	await get_tree().process_frame

	fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(fixture.planting_system.plant_item_at(Vector2i(10, 10), "bucees_store"))
	var store: BuceesStore = fixture.planting_system.get_object_at(Vector2i(10, 10)) as BuceesStore
	assert_not_null(store)

	var interior_scene: PackedScene = load("res://scenes/world/bucees_store_interior.tscn")
	var interior: BuceesStoreInterior = interior_scene.instantiate() as BuceesStoreInterior
	fixture.add_child(interior)
	var menu: Control = STORE_MENU_SCENE.instantiate() as Control
	fixture.ui_root.add_child(menu)
	await get_tree().process_frame

	watch_signals(interior)
	interior.activate(fixture.player, store)
	assert_true(interior.visible)
	assert_not_null(interior.counter_sprite)
	assert_not_null(interior.counter_sprite.texture)

	# Standing in front of the counter opens BuceesStoreMenu for the active store.
	fixture.player.global_position = interior.counter_area.global_position + Vector2(0.0, 32.0)
	interior.open_shop_counter()
	assert_true(menu.is_open)
	assert_true(menu.visible)
	assert_eq(menu.current_store, store)
	assert_signal_emitted(interior, "shop_opened")

	menu.close()
	assert_false(menu.is_open)

	# Exit emits exit_requested and deactivate hides the room cleanly.
	interior.request_exit()
	assert_signal_emitted(interior, "exit_requested")
	interior.deactivate()
	assert_false(interior.visible)
	menu.queue_free()
	interior.queue_free()


func test_daily_stock_is_deterministic_with_six_slots() -> void:
	var stock_a: Array[Dictionary] = BuceesStore.build_daily_stock("world_alpha", 3)
	var stock_b: Array[Dictionary] = BuceesStore.build_daily_stock("world_alpha", 3)
	assert_eq(stock_a.size(), 6)
	assert_eq(stock_a, stock_b)


func test_purchase_slot_deducts_tufts_grants_item_and_marks_sold_out() -> void:
	var store: BuceesStore = STORE_SCENE.instantiate()
	add_child_autofree(store)
	await get_tree().process_frame

	var stock: Array[Dictionary] = store.get_stock()
	var offer: Dictionary = stock[0]
	var cost: int = int(offer["cost"])
	var item_id: String = str(offer["item_id"])
	var qty: int = int(offer["quantity"])

	assert_false(store.can_purchase_slot(0), "Should not buy without tufts")

	var tuft: InventoryItem = Registries.get_item("dandelion_tuft")
	Inventory.add_item(tuft, cost + 10)
	assert_true(store.can_purchase_slot(0))
	assert_true(store.purchase_slot(0))
	assert_true(store.is_slot_sold_out(0))
	assert_eq(Inventory.count_item("dandelion_tuft"), 10)
	assert_gte(Inventory.count_item(item_id), qty)
	assert_false(store.purchase_slot(0), "Cannot double-buy sold out slot")
