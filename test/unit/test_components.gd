extends GutTest

## Unit tests for reusable scene components: ContainerInventory, State, and StateMachine.




func _item(id: String) -> InventoryItem:
	var item: InventoryItem = Registries.get_item(id)
	assert_not_null(item, "Missing test item %s" % id)
	return item


func _recipe(input_id: String, input_count: int, output_id: String, output_count: int, duration: float = 2.0) -> ProcessorRecipe:
	var recipe := ProcessorRecipe.new()
	recipe.input_item = _item(input_id)
	recipe.input_count = input_count
	recipe.output_item = _item(output_id)
	recipe.output_count = output_count
	recipe.processing_time = duration
	return recipe


# ------------------------------------------------------------------------------
# ContainerInventory
# ------------------------------------------------------------------------------

func test_container_inventory_add_stack_remove_and_queries() -> void:
	var container := ContainerInventory.new(3)
	var wood := _item("wood")
	assert_eq(container.slot_count, 3)
	assert_true(container.is_empty())
	assert_eq(container.get_empty_slot_count(), 3)
	assert_eq(container.add_item(wood, 5), 0)
	assert_eq(container.count_item("wood"), 5)
	assert_eq(container.get_empty_slot_count(), 2)
	# Stacking into the partial stack.
	assert_eq(container.add_item(wood, 3), 0)
	assert_eq(container.count_item("wood"), 8)
	# add_item_quantity returns accepted amount.
	assert_eq(container.add_item_quantity(wood, 4), 4)
	assert_eq(container.count_item("wood"), 12)
	assert_eq(container.add_item(null, 3), -1)
	assert_eq(container.add_item(wood, 0), -1)
	assert_eq(container.add_item_quantity(null, 3), 0)
	assert_eq(container.add_item_quantity(wood, -2), 0)


func test_container_inventory_fills_and_reports_acceptance() -> void:
	var container := ContainerInventory.new(2)
	var wood := _item("wood")
	# wood max_stack is 400 (default), so 2 slots hold 800.
	assert_eq(container.get_acceptable_count(wood, 1000), 800)
	assert_eq(container.add_item_quantity(wood, 800), 800)
	assert_true(container.is_full())
	assert_eq(container.get_first_empty_slot(), -1)
	assert_eq(container.get_acceptable_count(wood, 10), 0)
	assert_eq(container.get_acceptable_count(null, 10), 0)
	assert_eq(container.get_acceptable_count(wood, 0), 0)
	assert_eq(container.add_item(wood, 1), -1)
	assert_eq(container.get_slot(-1), null)
	assert_eq(container.get_slot(99), null)
	assert_false(container.is_empty())


func test_container_inventory_remove_and_set_slot() -> void:
	var container := ContainerInventory.new(2)
	var wood := _item("wood")
	container.set_slot(0, wood, 10)
	assert_eq(container.count_item("wood"), 10)
	assert_eq(container.remove_item(0, 4), {"item": wood, "count": 4})
	assert_eq(container.get_slot(0).count, 6)
	assert_eq(container.remove_item(0, 99), {"item": wood, "count": 6})
	assert_eq(container.get_slot(0), null)
	assert_eq(container.remove_item(0, 1), {})
	assert_eq(container.remove_item(99, 1), {})
	container.set_slot(1, wood, 5)
	container.set_slot(1, null, 0)
	assert_eq(container.get_slot(1), null)
	container.set_slot(99, wood, 1)


func test_container_inventory_emits_signals() -> void:
	var container := ContainerInventory.new(2)
	watch_signals(container)
	var wood := _item("wood")
	container.add_item(wood, 2)
	assert_signal_emitted(container, "slot_changed")
	assert_signal_emitted(container, "item_added")
	assert_signal_emitted_with_parameters(container, "item_added", [wood, 0, 2])
	container.remove_item(0, 1)
	assert_signal_emitted_with_parameters(container, "item_removed", [wood, 0, 1])


func test_container_inventory_sort_consolidates_and_orders() -> void:
	var container := ContainerInventory.new(6)
	var wood := _item("wood")
	var stone := _item("stone")
	var dandelion_tuft := _item("dandelion_tuft")
	var shroom := _item("shroom")
	container.set_slot(0, stone, 3)
	container.set_slot(1, wood, 2)
	container.set_slot(2, shroom, 5)
	container.set_slot(3, wood, 4)
	container.set_slot(4, dandelion_tuft, 1)
	watch_signals(container)
	container.sort_inventory()
	# Materials sort alphabetically by id, then consumables.
	assert_eq(container.get_slot(0).item.id, "dandelion_tuft")
	assert_eq(container.get_slot(0).count, 1)
	assert_eq(container.get_slot(1).item.id, "stone")
	assert_eq(container.get_slot(2).item.id, "wood")
	assert_eq(container.get_slot(2).count, 6, "Wood stacks should consolidate")
	assert_eq(container.get_slot(3).item.id, "shroom")
	assert_eq(container.get_slot(4), null)
	assert_eq(container.get_slot(5), null)
	assert_signal_emitted(container, "slot_changed")


func test_container_inventory_save_load_roundtrip() -> void:
	var container := ContainerInventory.new(3)
	container.add_item(_item("wood"), 7)
	container.set_slot(2, _item("stone"), 4)
	var data: Array = container.to_save_data()
	assert_eq(data.size(), 3)
	assert_eq(data[0].get("item_id"), "wood")
	assert_eq(data[0].get("count"), 7)
	assert_eq(data[1], null)
	var restored := ContainerInventory.new(3)
	restored.from_save_data(data)
	assert_eq(restored.count_item("wood"), 7)
	assert_eq(restored.get_slot(2).item.id, "stone")
	assert_eq(restored.get_slot(2).count, 4)
	# Unknown ids become empty slots; missing trailing slots padded.
	var partial := ContainerInventory.new(3)
	partial.from_save_data([{"item_id": "missing_item", "count": 3}, {"item_id": "wood", "count": 2}])
	assert_eq(partial.get_slot(0), null)
	assert_eq(partial.get_slot(1).item.id, "wood")
	assert_eq(partial.get_slot(2), null)




# ------------------------------------------------------------------------------
# State / StateMachine
# ------------------------------------------------------------------------------

class TestState:
	extends State

	var enter_count: int = 0
	var exit_count: int = 0
	var update_count: int = 0
	var physics_count: int = 0

	func enter() -> void:
		enter_count += 1

	func exit() -> void:
		exit_count += 1

	func update(_delta: float) -> void:
		update_count += 1

	func physics_update(_delta: float) -> void:
		physics_count += 1


func test_state_machine_transitions_and_updates() -> void:
	var owner_node := Node.new()
	var machine := StateMachine.new()
	owner_node.add_child(machine)
	var idle := TestState.new()
	idle.name = "Idle"
	var walk := TestState.new()
	walk.name = "Walk"
	machine.add_child(idle)
	machine.add_child(walk)
	machine.initial_state = idle
	machine.owner = owner_node
	add_child_autofree(owner_node)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(machine.current_state, idle)
	assert_eq(machine.states.keys().size(), 2)
	assert_true(machine.states.has("idle"))
	assert_true(machine.states.has("walk"))
	assert_eq(idle.enter_count, 1)
	assert_eq(idle.entity, owner_node)
	var updates_before: int = idle.update_count
	var physics_before: int = idle.physics_count
	machine._process(0.1)
	machine._physics_process(0.1)
	assert_eq(idle.update_count, updates_before + 1)
	assert_eq(idle.physics_count, physics_before + 1)
	# Transition requested by a non-current state is ignored.
	walk.transition_requested.emit(walk, "idle")
	assert_eq(machine.current_state, idle)
	idle.transition_requested.emit(idle, "Walk")
	assert_eq(machine.current_state, walk)
	assert_eq(idle.exit_count, 1)
	assert_eq(walk.enter_count, 1)
	walk.transition_requested.emit(walk, "idle")
	assert_eq(machine.current_state, idle)
	assert_eq(walk.exit_count, 1)
	assert_eq(idle.enter_count, 2)
