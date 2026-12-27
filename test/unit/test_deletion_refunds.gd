extends GutTest

## Regression tests for safe deletion refunds:
## - Inventory.can_add_items() multi-item & held-item reservation
## - Barrel container refund + Processor exact-once refund (no PREDELETE double-credit)
## - Single and atomic bulk delete refusal when inventory is full
## - MushroomHouse teardown frees its RatAssistant cleanly

const WorldFixture = preload("res://test/helpers/world_fixture.gd")

var _fixture
var _system: PlantingSystem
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
	_fixture.place_player_at_tile(Vector2i(0, 0))
	await get_tree().process_frame


func after_each() -> void:
	get_tree().current_scene = _prev_scene
	if is_instance_valid(_fixture):
		_fixture.queue_free()
	await get_tree().process_frame
	Inventory.reset()
	Registries.reset()
	QuestManager.reset()
	GameState.reset_progress()


func _fill_inventory_with_distinct_stacks(item_id: String = "stone") -> void:
	var item: InventoryItem = Registries.get_item(item_id)
	assert_not_null(item)
	for i in range(Inventory._slots.size()):
		Inventory._slots[i] = {"item": item, "count": item.max_stack}


func test_can_add_items_respects_stacks_and_held_item_reservation() -> void:
	assert_true(Inventory.can_add_items({"wood": 50, "stone": 20}))
	_fill_inventory_with_distinct_stacks("stone")
	assert_false(Inventory.can_add_items({"wood": 1}))
	# Free 1 slot: wood fits, but wood + shroom (2 slots) does not.
	Inventory.clear_slot(0)
	assert_true(Inventory.can_add_items({"wood": 1}))
	assert_false(Inventory.can_add_items({"wood": 1, "shroom": 1}))
	# Pick up slot 1 so _held_item is occupied (reserves 1 empty slot):
	# With 2 empty slots total and 1 reserved for held item, 1 new item fits, 2 do not.
	Inventory.pickup_item(1)
	assert_true(Inventory.can_add_items({"wood": 1}))
	assert_false(Inventory.can_add_items({"wood": 1, "shroom": 1}))
	Inventory.return_held_item()


func test_deleting_barrel_refunds_build_cost_and_stored_items() -> void:
	assert_true(_system.plant_item_at(Vector2i(6, 6), "barrel"))
	var barrel: StorageBuilding = _system.get_object_at(Vector2i(6, 6)) as StorageBuilding
	assert_not_null(barrel)
	barrel.get_container().add_item(Registries.get_item("shroom"), 12)
	barrel.get_container().add_item(Registries.get_item("acorn"), 4)

	_system.deletion_manager._delete_single(Vector2i(6, 6))
	await get_tree().process_frame

	assert_null(_system.get_object_at(Vector2i(6, 6)))
	assert_eq(Inventory.count_item("wood"), 20, "Barrel build cost refunded")
	assert_eq(Inventory.count_item("shroom"), 12, "Barrel shrooms refunded")
	assert_eq(Inventory.count_item("acorn"), 4, "Barrel acorns refunded")


func test_deleting_processor_refunds_contents_exactly_once() -> void:
	assert_true(_system.plant_item_at(Vector2i(8, 8), "processor"))
	var proc: ProcessorBuilding = _system.get_object_at(Vector2i(8, 8)) as ProcessorBuilding
	assert_not_null(proc)
	proc.input_inventory.add_item(Registries.get_item("wood"), 5)
	proc.output_inventory.add_item(Registries.get_item("acorn"), 2)

	_system.deletion_manager._delete_single(Vector2i(8, 8))
	await get_tree().process_frame
	await get_tree().process_frame

	assert_null(_system.get_object_at(Vector2i(8, 8)))
	# Build cost (40 wood, 10 stone, 200 tufts) + stored (5 wood, 2 acorn) — NOT double-credited.
	assert_eq(Inventory.count_item("wood"), 45)
	assert_eq(Inventory.count_item("stone"), 10)
	assert_eq(Inventory.count_item("dandelion_tuft"), 200)
	assert_eq(Inventory.count_item("acorn"), 2)


func test_single_delete_aborts_when_inventory_is_full() -> void:
	assert_true(_system.plant_item_at(Vector2i(6, 6), "barrel"))
	_fill_inventory_with_distinct_stacks("stone")

	_system.deletion_manager._delete_single(Vector2i(6, 6))
	await get_tree().process_frame

	assert_not_null(_system.get_object_at(Vector2i(6, 6)), "Barrel must remain placed when refund cannot fit")
	assert_eq(Inventory.count_item("wood"), 0)


func test_bulk_delete_is_atomic_when_aggregate_refund_does_not_fit() -> void:
	assert_true(_system.plant_item_at(Vector2i(5, 5), "barrel"))
	assert_true(_system.plant_item_at(Vector2i(6, 5), "mushroom_house"))
	_fill_inventory_with_distinct_stacks("stone")
	# Free only 1 slot: enough for barrel (wood) alone, NOT enough for barrel (wood) + mushroom_house (shroom).
	Inventory.clear_slot(0)

	var dm: DeletionManager = _system.deletion_manager
	dm.bulk_start_tile = Vector2i(5, 5)
	dm.bulk_start_set = true
	var deleted: bool = dm._execute_bulk_delete_rect(Rect2i(5, 5, 2, 1))
	await get_tree().process_frame

	assert_false(deleted, "Bulk delete must abort atomically when aggregate refund does not fit")
	assert_false(dm.bulk_start_set, "Bulk selection state must reset on abort")
	assert_not_null(_system.get_object_at(Vector2i(5, 5)), "Barrel must remain intact on atomic abort")
	assert_not_null(_system.get_object_at(Vector2i(6, 5)), "MushroomHouse must remain intact on atomic abort")
	assert_eq(Inventory.count_item("wood"), 0)
	assert_eq(Inventory.count_item("shroom"), 0)

	# Free a second slot: now both fit and bulk delete succeeds atomically.
	Inventory.clear_slot(1)
	dm.bulk_start_set = true
	assert_true(dm._execute_bulk_delete_rect(Rect2i(5, 5, 2, 1)))
	await get_tree().process_frame
	assert_null(_system.get_object_at(Vector2i(5, 5)))
	assert_null(_system.get_object_at(Vector2i(6, 5)))
	assert_eq(Inventory.count_item("wood"), 20)
	assert_eq(Inventory.count_item("shroom"), 50)


func test_deleting_mushroom_house_frees_rat_without_orphans() -> void:
	assert_true(_system.plant_item_at(Vector2i(7, 7), "mushroom_house"))
	await get_tree().process_frame
	var house: MushroomHouse = _system.get_object_at(Vector2i(7, 7)) as MushroomHouse
	assert_not_null(house)
	var rat: RatAssistant = house.rat_instance
	assert_not_null(rat)
	assert_true(is_instance_valid(rat))

	_system.deletion_manager._delete_single(Vector2i(7, 7))
	await get_tree().process_frame
	await get_tree().process_frame

	assert_null(_system.get_object_at(Vector2i(7, 7)))
	assert_false(is_instance_valid(rat), "Helper rat must be freed when its MushroomHouse is deleted")
	assert_eq(Inventory.count_item("shroom"), 50)
