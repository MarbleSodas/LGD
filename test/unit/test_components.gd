extends GutTest

## Unit tests for reusable scene components: ContainerInventory, ContainerComponent,
## HarvestComponent, ProcessingComponent, FootprintComponent, SaveableComponent,
## and the State/StateMachine primitives.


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
# ContainerComponent
# ------------------------------------------------------------------------------

func test_container_component_wraps_inventory_and_save_data() -> void:
	var comp := ContainerComponent.new()
	comp.slot_count = 2
	add_child_autofree(comp)
	await get_tree().process_frame
	assert_not_null(comp.container)
	assert_eq(comp.container.slot_count, 2)
	assert_true(comp.is_empty())
	assert_false(comp.is_full())
	watch_signals(comp)
	assert_true(comp.add_item(_item("wood"), 3))
	assert_signal_emitted(comp, "slot_changed")
	assert_false(comp.is_empty())
	assert_eq(comp.get_slot(0).count, 3)
	var data: Dictionary = comp.get_save_data()
	assert_true(data.has("container"))
	var other := ContainerComponent.new()
	other.slot_count = 2
	add_child_autofree(other)
	await get_tree().process_frame
	other.load_save_data(data)
	assert_eq(other.get_slot(0).item.id, "wood")
	assert_eq(other.get_slot(0).count, 3)
	other.remove_item(0, 3)
	assert_true(other.is_empty())


# ------------------------------------------------------------------------------
# HarvestComponent
# ------------------------------------------------------------------------------

func test_harvest_component_simple_mode() -> void:
	var comp := HarvestComponent.new()
	comp.harvest_item_id = "shroom"
	comp.harvest_amount = 2
	add_child_autofree(comp)
	await get_tree().process_frame
	assert_true(comp.is_harvest_ready())
	watch_signals(comp)
	assert_eq(comp.harvest(), {"item_id": "shroom", "amount": 2})
	assert_signal_emitted_with_parameters(comp, "harvested", ["shroom", 2])


func test_harvest_component_simple_without_item_not_ready() -> void:
	var comp := HarvestComponent.new()
	add_child_autofree(comp)
	await get_tree().process_frame
	assert_false(comp.is_harvest_ready())
	assert_eq(comp.harvest(), {})


func test_harvest_component_container_mode() -> void:
	var container_comp := ContainerComponent.new()
	container_comp.slot_count = 3
	add_child_autofree(container_comp)
	await get_tree().process_frame
	var comp := HarvestComponent.new()
	comp.container_component = container_comp
	add_child_autofree(comp)
	await get_tree().process_frame
	assert_false(comp.is_harvest_ready())
	assert_eq(comp.harvest(), {})
	watch_signals(comp)
	container_comp.add_item(_item("wood"), 4)
	assert_true(comp.is_harvest_ready())
	assert_signal_emitted(comp, "harvest_ready")
	# Requests more than any single slot can give, draining slot 0 then slot 1.
	container_comp.container.set_slot(1, _item("stone"), 3)
	watch_signals(comp)
	var result: Dictionary = comp.harvest(5)
	assert_eq(result["item_id"], "wood")
	assert_eq(result["amount"], 4)
	assert_eq(result["extra_items"], [{"item_id": "stone", "amount": 1}])
	assert_eq(container_comp.container.count_item("wood"), 0)
	assert_eq(container_comp.container.count_item("stone"), 2)
	assert_signal_emitted_with_parameters(comp, "harvested", ["wood", 4])


# ------------------------------------------------------------------------------
# ProcessingComponent
# ------------------------------------------------------------------------------

func _make_processing() -> Dictionary:
	var input := ContainerComponent.new()
	input.slot_count = 1
	add_child_autofree(input)
	var output := ContainerComponent.new()
	output.slot_count = 1
	add_child_autofree(output)
	await get_tree().process_frame
	var proc := ProcessingComponent.new()
	var recipe := _recipe("wood", 2, "acorn", 1, 2.0)
	proc.recipes = [recipe]
	proc.input_container = input
	proc.output_container = output
	add_child_autofree(proc)
	await get_tree().process_frame
	return {"input": input, "output": output, "proc": proc, "recipe": recipe}


func test_processing_component_requires_selected_recipe() -> void:
	var ctx: Dictionary = await _make_processing()
	var proc: ProcessingComponent = ctx.proc
	var input: ContainerComponent = ctx.input
	var recipe: ProcessorRecipe = ctx.recipe
	input.add_item(_item("wood"), 2)
	assert_eq(proc.current_state, ProcessingComponent.State.IDLE)
	assert_eq(proc.get_processing_progress(), 0.0)
	assert_eq(proc.get_wanted_item_id(), "")
	watch_signals(proc)
	proc.set_selected_recipe(recipe)
	assert_signal_emitted_with_parameters(proc, "selected_recipe_changed", [recipe])
	assert_eq(proc.get_wanted_item_id(), "wood")
	# Recipe auto-starts once selected with matching input.
	assert_eq(proc.current_state, ProcessingComponent.State.PROCESSING)
	assert_eq(proc.current_recipe, recipe)
	assert_signal_emitted(proc, "processing_started")


func test_processing_component_completes_recipe() -> void:
	var ctx: Dictionary = await _make_processing()
	var proc: ProcessingComponent = ctx.proc
	var input: ContainerComponent = ctx.input
	var output: ContainerComponent = ctx.output
	input.add_item(_item("wood"), 3)
	proc.set_selected_recipe(ctx.recipe)
	watch_signals(proc)
	proc._on_process_timer_timeout()
	assert_eq(proc.current_state, ProcessingComponent.State.IDLE)
	assert_eq(input.container.count_item("wood"), 1)
	assert_eq(output.container.count_item("acorn"), 1)
	assert_signal_emitted_with_parameters(proc, "processing_complete", [ctx.recipe])
	# Remaining 1 wood is not enough for another craft.
	assert_eq(proc.current_state, ProcessingComponent.State.IDLE)


func test_processing_component_waits_for_output_space() -> void:
	var ctx: Dictionary = await _make_processing()
	var proc: ProcessingComponent = ctx.proc
	var input: ContainerComponent = ctx.input
	var output: ContainerComponent = ctx.output
	# Fill the single output slot with the wrong item.
	output.add_item(_item("stone"), 1)
	input.add_item(_item("wood"), 2)
	proc.set_selected_recipe(ctx.recipe)
	assert_eq(proc.current_state, ProcessingComponent.State.PROCESSING)
	proc._on_process_timer_timeout()
	assert_eq(proc.current_state, ProcessingComponent.State.WAITING_OUTPUT)
	assert_eq(proc.get_processing_progress(), 1.0)
	assert_eq(input.container.count_item("wood"), 2, "Input is not consumed while waiting")
	# Freeing the output triggers completion through slot_changed.
	output.container.set_slot(0, null, 0)
	assert_eq(proc.current_state, ProcessingComponent.State.IDLE)
	assert_eq(input.container.count_item("wood"), 0)
	assert_eq(output.container.count_item("acorn"), 1)


func test_processing_component_cancels_when_input_removed() -> void:
	var ctx: Dictionary = await _make_processing()
	var proc: ProcessingComponent = ctx.proc
	var input: ContainerComponent = ctx.input
	input.add_item(_item("wood"), 2)
	proc.set_selected_recipe(ctx.recipe)
	assert_eq(proc.current_state, ProcessingComponent.State.PROCESSING)
	input.container.set_slot(0, null, 0)
	assert_eq(proc.current_state, ProcessingComponent.State.IDLE)
	assert_null(proc.current_recipe)


func test_processing_component_wrong_input_does_not_start() -> void:
	var ctx: Dictionary = await _make_processing()
	var proc: ProcessingComponent = ctx.proc
	var input: ContainerComponent = ctx.input
	input.add_item(_item("stone"), 2)
	proc.set_selected_recipe(ctx.recipe)
	assert_eq(proc.current_state, ProcessingComponent.State.IDLE)
	# Changing selection to the same recipe is a noop.
	watch_signals(proc)
	proc.set_selected_recipe(ctx.recipe)
	assert_signal_not_emitted(proc, "selected_recipe_changed")


func test_processing_component_insufficient_count_does_not_start() -> void:
	var ctx: Dictionary = await _make_processing()
	var proc: ProcessingComponent = ctx.proc
	var input: ContainerComponent = ctx.input
	input.add_item(_item("wood"), 1)
	proc.set_selected_recipe(ctx.recipe)
	assert_eq(proc.current_state, ProcessingComponent.State.IDLE)
	input.add_item(_item("wood"), 1)
	assert_eq(proc.current_state, ProcessingComponent.State.PROCESSING)


func test_processing_component_save_load_restores_selection_and_state() -> void:
	var wood_recipe: ProcessorRecipe = load("res://resources/recipes/wood_to_acorn.tres")
	assert_not_null(wood_recipe)
	var input := ContainerComponent.new()
	input.slot_count = 1
	add_child_autofree(input)
	var output := ContainerComponent.new()
	output.slot_count = 1
	add_child_autofree(output)
	await get_tree().process_frame
	var proc := ProcessingComponent.new()
	proc.recipes = [wood_recipe]
	proc.input_container = input
	proc.output_container = output
	add_child_autofree(proc)
	await get_tree().process_frame
	input.add_item(_item("wood"), 2)
	proc.set_selected_recipe(wood_recipe)
	var data: Dictionary = proc.get_save_data()
	assert_eq(data["current_state"], ProcessingComponent.State.PROCESSING)
	assert_eq(data["selected_recipe_id"], wood_recipe.resource_path)
	assert_eq(data["current_recipe_id"], wood_recipe.resource_path)
	# Restore into a fresh component.
	var input2 := ContainerComponent.new()
	input2.slot_count = 1
	add_child_autofree(input2)
	var output2 := ContainerComponent.new()
	output2.slot_count = 1
	add_child_autofree(output2)
	await get_tree().process_frame
	var proc2 := ProcessingComponent.new()
	proc2.recipes = [wood_recipe]
	proc2.input_container = input2
	proc2.output_container = output2
	add_child_autofree(proc2)
	await get_tree().process_frame
	proc2.load_save_data(data)
	assert_eq(proc2.selected_recipe, wood_recipe)
	assert_eq(proc2.current_state, ProcessingComponent.State.PROCESSING)
	assert_eq(proc2.current_recipe, wood_recipe)
	assert_gt(proc2.process_timer.time_left, 0.0)
	# Waiting-output load stays WAITING_OUTPUT when output is blocked.
	var waiting_data: Dictionary = data.duplicate(true)
	waiting_data["current_state"] = ProcessingComponent.State.WAITING_OUTPUT
	output2.add_item(_item("stone"), 1)
	var proc3 := ProcessingComponent.new()
	proc3.recipes = [wood_recipe]
	var input3 := ContainerComponent.new()
	input3.slot_count = 1
	add_child_autofree(input3)
	var output3 := ContainerComponent.new()
	output3.slot_count = 1
	add_child_autofree(output3)
	await get_tree().process_frame
	proc3.input_container = input3
	proc3.output_container = output3
	add_child_autofree(proc3)
	await get_tree().process_frame
	input3.add_item(_item("wood"), 1)
	output3.add_item(_item("stone"), 1)
	proc3.load_save_data(waiting_data)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(proc3.current_state, ProcessingComponent.State.WAITING_OUTPUT)
	assert_eq(proc3.current_recipe, wood_recipe)


# ------------------------------------------------------------------------------
# FootprintComponent
# ------------------------------------------------------------------------------

func test_footprint_component_occupied_tiles() -> void:
	var parent := Node2D.new()
	add_child_autofree(parent)
	var footprint := FootprintComponent.new()
	footprint.footprint_size = Vector2i(2, 2)
	parent.add_child(footprint)
	footprint.set_placement_data(Vector2i(5, 5), false)
	var tiles: Array[Vector2i] = footprint.get_occupied_tiles()
	assert_eq(tiles.size(), 4)
	for expected in [Vector2i(4, 4), Vector2i(5, 4), Vector2i(4, 5), Vector2i(5, 5)]:
		assert_has(tiles, expected)
	assert_eq(footprint.get_center_tile(), Vector2i(5, 5))
	assert_eq(footprint.get_input_tile(), Vector2i(5, 5))
	assert_eq(footprint.get_output_tile(), Vector2i(5, 5))
	footprint.footprint_size = Vector2i(3, 1)
	var row: Array[Vector2i] = footprint.get_occupied_tiles()
	assert_eq(row.size(), 3)
	for expected in [Vector2i(4, 5), Vector2i(5, 5), Vector2i(6, 5)]:
		assert_has(row, expected)


func test_footprint_component_flip_and_save_roundtrip() -> void:
	var parent := Node2D.new()
	parent.scale = Vector2(2, 1)
	add_child_autofree(parent)
	var footprint := FootprintComponent.new()
	footprint.supports_flip = true
	parent.add_child(footprint)
	footprint.set_placement_data(Vector2i(3, 4), true)
	assert_eq(parent.scale.x, -2.0)
	var data: Dictionary = footprint.get_save_data()
	assert_eq(data, {"center_tile_x": 3, "center_tile_y": 4, "is_flipped": true})
	var other := FootprintComponent.new()
	other.supports_flip = true
	var other_parent := Node2D.new()
	add_child_autofree(other_parent)
	other_parent.add_child(other)
	other.load_save_data(data)
	assert_eq(other.center_tile, Vector2i(3, 4))
	assert_true(other.is_flipped)
	assert_lt(other_parent.scale.x, 0.0)


# ------------------------------------------------------------------------------
# SaveableComponent
# ------------------------------------------------------------------------------

func test_saveable_component_merges_and_forwards_to_siblings() -> void:
	var parent := Node2D.new()
	add_child_autofree(parent)
	var footprint := FootprintComponent.new()
	footprint.name = "Footprint"
	parent.add_child(footprint)
	footprint.set_placement_data(Vector2i(7, 8), false)
	var saveable := SaveableComponent.new()
	parent.add_child(saveable)
	var data: Dictionary = saveable.get_save_data()
	assert_eq(data["version"], 2)
	assert_eq(data["center_tile_x"], 7)
	assert_eq(data["center_tile_y"], 8)
	saveable.load_save_data({"center_tile_x": 1, "center_tile_y": 2, "is_flipped": true})
	assert_eq(footprint.center_tile, Vector2i(1, 2))
	assert_true(footprint.is_flipped)
	var orphan := SaveableComponent.new()
	assert_eq(orphan.get_save_data(), {"version": 2})
	orphan.load_save_data({"anything": true})
	orphan.free()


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
