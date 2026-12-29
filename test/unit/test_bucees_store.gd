extends GutTest

const STORE_SCENE = preload("res://scenes/entities/buildables/buildings/bucees_store.tscn")


func before_each() -> void:
	GameState.reset_progress()
	if Inventory and Inventory.has_method("clear"):
		Inventory.clear()


func test_bucees_store_buildable_registered_with_gdd_cost() -> void:
	var buildable: BuildableItem = Registries.get_buildable("bucees_store")
	assert_not_null(buildable, "bucees_store should be registered in Registries")
	assert_eq(buildable.display_name, "Bucee's Store")
	assert_eq(buildable.max_count, 1)
	assert_eq(int(buildable.build_costs.get("wood", 0)), 100)
	assert_eq(int(buildable.build_costs.get("stone", 0)), 40)
	assert_eq(int(buildable.build_costs.get("dandelion_tuft", 0)), 1000)
	assert_eq(int(buildable.build_costs.get("shroom", 0)), 200)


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
