extends GutTest

## Unit tests for the Inventory autoload.
## Each test resets the Inventory autoload to a clean default state.

func before_each() -> void:
	Inventory.reset()
	Registries.reset()


func _make_item(id: String, max_stack: int = 400, category: String = "Misc") -> InventoryItem:
	var item := InventoryItem.new()
	item.id = id
	item.display_name = id.capitalize()
	item.max_stack = max_stack
	item.category = category
	return item


func test_empty_inventory_state() -> void:
	assert_eq(Inventory.get_slot_count(), Inventory.DEFAULT_SLOTS)
	assert_true(Inventory.is_empty())
	assert_false(Inventory.is_full())
	assert_eq(Inventory.get_first_empty_slot(), 0)
	assert_null(Inventory.get_slot(0))
	assert_null(Inventory.get_slot(-1))
	assert_null(Inventory.get_slot(Inventory.DEFAULT_SLOTS))


func test_add_item_returns_first_slot() -> void:
	var item := _make_item("wood")
	var slot := Inventory.add_item(item, 3)
	assert_eq(slot, 0)
	assert_eq(Inventory.count_item("wood"), 3)
	assert_eq(Inventory.get_slot(0).item, item)
	assert_eq(Inventory.get_slot(0).count, 3)


func test_add_item_rejects_invalid_input() -> void:
	assert_eq(Inventory.add_item(null, 1), -1)
	var item := _make_item("wood")
	assert_eq(Inventory.add_item(item, 0), -1)
	assert_eq(Inventory.add_item(item, -5), -1)
	assert_true(Inventory.is_empty())


func test_stackable_items_stack_into_existing_slot() -> void:
	var item := _make_item("wood", 400)
	Inventory.add_item(item, 5)
	var slot := Inventory.add_item(item, 7)
	assert_eq(slot, 0)
	assert_eq(Inventory.get_slot(0).count, 12)
	assert_eq(Inventory.get_slot(1), null)


func test_stack_overflow_creates_new_slot() -> void:
	var item := _make_item("wood", 10)
	Inventory.add_item(item, 8)
	var slot := Inventory.add_item(item, 7)
	assert_eq(slot, 1)
	assert_eq(Inventory.get_slot(0).count, 10)
	assert_eq(Inventory.get_slot(1).count, 5)
	assert_eq(Inventory.count_item("wood"), 15)


func test_non_stackable_items_use_separate_slots() -> void:
	var item := _make_item("tool", 1)
	Inventory.add_item(item, 1)
	Inventory.add_item(item, 1)
	assert_eq(Inventory.get_slot(0).count, 1)
	assert_eq(Inventory.get_slot(1).count, 1)


func test_add_item_quantity_returns_added_count() -> void:
	var item := _make_item("wood", 10)
	var added := Inventory.add_item_quantity(item, 25)
	assert_eq(added, 25)
	assert_eq(Inventory.count_item("wood"), 25)
	assert_eq(Inventory.get_slot(0).count, 10)
	assert_eq(Inventory.get_slot(2).count, 5)


func test_add_item_quantity_caps_at_capacity() -> void:
	var item := _make_item("tool", 1)
	var added := Inventory.add_item_quantity(item, Inventory.DEFAULT_SLOTS + 5)
	assert_eq(added, Inventory.DEFAULT_SLOTS)
	assert_true(Inventory.is_full())
	assert_eq(Inventory.add_item(item, 1), -1)


func test_remove_item_partial_and_full() -> void:
	var item := _make_item("wood")
	Inventory.add_item(item, 10)
	var removed := Inventory.remove_item(0, 4)
	assert_eq(removed.item, item)
	assert_eq(removed.count, 4)
	assert_eq(Inventory.get_slot(0).count, 6)
	removed = Inventory.remove_item(0, 99)
	assert_eq(removed.count, 6)
	assert_null(Inventory.get_slot(0))
	assert_true(Inventory.remove_item(0, 1).is_empty())


func test_clear_slot_returns_removed_stack() -> void:
	var item := _make_item("wood")
	Inventory.add_item(item, 6)
	var removed := Inventory.clear_slot(0)
	assert_eq(removed.count, 6)
	assert_eq(removed.item, item)
	assert_true(Inventory.is_empty())
	assert_true(Inventory.clear_slot(0).is_empty())


func test_consume_item_across_slots() -> void:
	var item := _make_item("wood", 5)
	Inventory.add_item_quantity(item, 12)
	assert_eq(Inventory.get_slot(0).count, 5)
	assert_eq(Inventory.get_slot(1).count, 5)
	assert_eq(Inventory.get_slot(2).count, 2)
	assert_true(Inventory.consume_item("wood", 7))
	assert_eq(Inventory.count_item("wood"), 5)
	assert_eq(Inventory.get_slot(0), null)
	assert_eq(Inventory.get_slot(1).count, 3)
	assert_eq(Inventory.get_slot(2).count, 2)


func test_consume_item_fails_when_not_enough() -> void:
	var item := _make_item("wood")
	Inventory.add_item(item, 2)
	assert_false(Inventory.consume_item("wood", 3))
	assert_eq(Inventory.count_item("wood"), 2)


func test_has_item_checks_count() -> void:
	var item := _make_item("wood")
	Inventory.add_item(item, 5)
	assert_true(Inventory.has_item("wood"))
	assert_true(Inventory.has_item("wood", 5))
	assert_false(Inventory.has_item("wood", 6))
	assert_false(Inventory.has_item("stone"))


func test_expand_slots() -> void:
	Inventory.expand_slots(5)
	assert_eq(Inventory.get_slot_count(), Inventory.DEFAULT_SLOTS + 5)
	Inventory.expand_slots(0)
	Inventory.expand_slots(-3)
	assert_eq(Inventory.get_slot_count(), Inventory.DEFAULT_SLOTS + 5)


func test_swap_slots() -> void:
	var wood := _make_item("wood")
	var stone := _make_item("stone")
	Inventory.add_item(wood, 2)
	Inventory.add_item(stone, 4)
	Inventory.swap_slots(0, 1)
	assert_eq(Inventory.get_slot(0).item, stone)
	assert_eq(Inventory.get_slot(1).item, wood)
	Inventory.swap_slots(0, 99)
	assert_eq(Inventory.get_slot(0).item, stone)


func test_pickup_and_place_item() -> void:
	var item := _make_item("wood")
	Inventory.add_item(item, 5)
	assert_true(Inventory.pickup_item(0))
	assert_true(Inventory.is_holding_item())
	assert_eq(Inventory.get_held_item().count, 5)
	assert_false(Inventory.pickup_item(0))
	assert_true(Inventory.place_item(3))
	assert_false(Inventory.is_holding_item())
	assert_eq(Inventory.get_slot(3).count, 5)


func test_place_item_merges_same_item() -> void:
	var item := _make_item("wood", 10)
	Inventory.add_item(item, 6)
	Inventory.add_item(item, 2)
	Inventory.pickup_item(0)
	assert_true(Inventory.place_item(1))
	assert_eq(Inventory.get_slot(1).count, 8)
	assert_false(Inventory.is_holding_item())


func test_return_held_item_goes_to_source() -> void:
	var item := _make_item("wood")
	Inventory.add_item(item, 5)
	Inventory.pickup_item(0)
	Inventory.return_held_item()
	assert_false(Inventory.is_holding_item())
	assert_eq(Inventory.get_slot(0).count, 5)


func test_save_roundtrip_with_registry_item() -> void:
	var wood: InventoryItem = Registries.get_item("wood")
	assert_not_null(wood)
	Inventory.add_item(wood, 7)
	Inventory.expand_slots(2)
	var data := Inventory.to_save_data()
	Inventory.reset()
	Inventory.from_save_data(data)
	assert_eq(Inventory.get_slot_count(), Inventory.DEFAULT_SLOTS + 2)
	assert_eq(Inventory.count_item("wood"), 7)
	assert_eq(Inventory.get_slot(0).item, wood)


func test_from_save_data_skips_unknown_items() -> void:
	Inventory.from_save_data({
		"max_slots": 4,
		"slots": [
			{"item_id": "does_not_exist", "count": 3},
			null,
			{"item_id": "wood", "count": 2},
		]
	})
	assert_eq(Inventory.get_slot_count(), 4)
	assert_null(Inventory.get_slot(0))
	assert_null(Inventory.get_slot(1))
	assert_eq(Inventory.count_item("wood"), 2)
	assert_null(Inventory.get_slot(3))


func test_sort_inventory_orders_by_category_then_id() -> void:
	var misc := _make_item("zzz", 10, "Misc")
	var material_b := _make_item("wood", 10, "Material")
	var material_a := _make_item("acorn", 10, "Material")
	var tool := _make_item("axe", 10, "Tool")
	Inventory.add_item(misc, 1)
	Inventory.add_item(material_b, 1)
	Inventory.add_item(tool, 1)
	Inventory.add_item(material_a, 1)
	Inventory.sort_inventory()
	assert_eq(Inventory.get_slot(0).item.id, "acorn")
	assert_eq(Inventory.get_slot(1).item.id, "wood")
	assert_eq(Inventory.get_slot(2).item.id, "axe")
	assert_eq(Inventory.get_slot(3).item.id, "zzz")
