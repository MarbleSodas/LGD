extends GutTest

## Integration tests for RatAssistant, RatInventory, RatVisuals, and the rat
## harvesting/depositing state flow against a planted world fixture.

const WorldFixture = preload("res://test/helpers/world_fixture.gd")
const RAT_SCENE := preload("res://scenes/entities/npcs/rat_assistant.tscn")

var _fixture
var _system: PlantingSystem
var _tiles: TileMapLayer
var _rat: RatAssistant


func before_each() -> void:
	Inventory.reset()
	Registries.reset()
	QuestManager.reset()
	GameState.reset_progress()
	DialogueManager.reset()
	_fixture = WorldFixture.new()
	_fixture.setup(32)
	add_child_autofree(_fixture)
	await get_tree().process_frame
	_system = _fixture.planting_system
	_tiles = _fixture.tile_map
	_rat = RAT_SCENE.instantiate()
	_system.ysort_root.add_child(_rat)
	await get_tree().process_frame
	await get_tree().process_frame
	_rat.planting_system = _system
	_rat.tile_map = _tiles
	_fixture.place_player_at_tile(Vector2i(0, 0))


func after_each() -> void:
	await get_tree().process_frame
	Inventory.reset()
	Registries.reset()


# ------------------------------------------------------------------------------
# RatInventory
# ------------------------------------------------------------------------------

func test_rat_inventory_add_remove_and_capacity() -> void:
	var inv := RatInventory.new()
	inv.max_capacity = 5
	watch_signals(inv)
	inv.add_item("", 3)
	assert_true(inv.is_empty())
	assert_eq(get_signal_emit_count(inv, "inventory_changed"), 0)
	inv.add_item("shroom", 2)
	assert_true(inv.has_item("shroom"))
	assert_true(inv.has_items())
	assert_false(inv.is_full())
	assert_eq(inv.get_total_count(), 2)
	assert_eq(inv.get_remaining_capacity(), 3)
	assert_eq(inv.get_first_item_id(), "shroom")
	inv.add_item("shroom", 2)
	assert_eq(inv.items["shroom"], 4)
	assert_false(inv.has_item("wood"))
	inv.add_item("wood", 1)
	assert_true(inv.is_full())
	assert_eq(inv.get_remaining_capacity(), 0)
	assert_signal_emitted(inv, "full_capacity_reached")
	assert_signal_emit_count(inv, "inventory_changed", 3)
	inv.remove_item("shroom", 4)
	assert_false(inv.has_item("shroom"))
	assert_false(inv.items.has("shroom"))
	assert_eq(inv.get_total_count(), 1)
	inv.remove_item("missing", 2)
	inv.clear()
	assert_true(inv.is_empty())
	inv.free()


# ------------------------------------------------------------------------------
# RatVisuals
# ------------------------------------------------------------------------------

func test_rat_visuals_show_held_item_and_count() -> void:
	var visuals: RatVisuals = _rat.visuals
	var inv: RatInventory = _rat.inventory
	assert_null(visuals.held_item_sprite.texture)
	assert_eq(visuals.count_label.text, "")
	assert_false(visuals.carry_badge.visible)
	inv.add_item("shroom", 1)
	assert_eq(visuals.held_item_sprite.texture, Registries.get_item("shroom").icon)
	assert_eq(visuals.count_label.text, "", "Single item hides count label")
	assert_true(visuals.carry_badge.visible)
	inv.add_item("shroom", 2)
	assert_eq(visuals.count_label.text, "3")
	inv.clear()
	assert_null(visuals.held_item_sprite.texture)
	assert_eq(visuals.count_label.text, "")
	assert_false(visuals.carry_badge.visible)


func test_rat_visuals_facing_and_visibility() -> void:
	var visuals: RatVisuals = _rat.visuals
	visuals.set_facing_direction(Vector2(-1, 0))
	assert_eq(visuals.facing, "left")
	assert_eq(visuals.body_sprite.animation, &"idle_left")
	assert_false(visuals.body_sprite.flip_h)
	visuals.set_facing_direction(Vector2(1, 0))
	assert_eq(visuals.facing, "right")
	assert_eq(visuals.body_sprite.animation, &"idle_right")
	assert_false(visuals.body_sprite.flip_h)
	visuals.set_facing_direction(Vector2(0, -1))
	assert_eq(visuals.facing, "up")
	assert_eq(visuals.body_sprite.animation, &"idle_up")
	visuals.set_facing_direction(Vector2(0, 1))
	assert_eq(visuals.facing, "down")
	assert_eq(visuals.body_sprite.animation, &"idle_down")
	visuals.update_bob(0.1, true)
	var moving_offset: float = visuals.body_sprite.offset.y
	assert_ne(moving_offset, visuals._base_body_offset_y)
	visuals.reset_bob()
	assert_almost_eq(visuals.body_sprite.offset.y, visuals._base_body_offset_y, 0.001)
	visuals.set_visible_in_world(false)
	assert_false(visuals.body_sprite.visible)
	assert_false(visuals.held_item_sprite.visible)
	assert_false(visuals.count_label.visible)
	assert_false(visuals.harvest_particles.emitting)
	visuals.set_visible_in_world(true)
	assert_true(visuals.body_sprite.visible)


func test_rat_visuals_walk_harvest_and_deposit_animations() -> void:
	var visuals: RatVisuals = _rat.visuals
	visuals.set_facing_direction(Vector2(1, 0))
	visuals.play_walk()
	assert_eq(visuals.body_sprite.animation, &"walk_right")
	assert_false(visuals.harvest_particles.emitting)
	visuals.play_harvest()
	assert_eq(visuals.body_sprite.animation, &"harvest_right")
	assert_true(visuals.harvest_particles.emitting)
	visuals.play_deposit()
	assert_eq(visuals.body_sprite.animation, &"harvest_right")
	assert_eq(visuals.get_current_action(), "deposit")
	assert_false(visuals.harvest_particles.emitting)
	visuals.play_idle()
	assert_eq(visuals.body_sprite.animation, &"idle_right")
	assert_false(visuals.harvest_particles.emitting)


func test_rat_harvest_particles_use_source_sprite_pixel_colors() -> void:
	var visuals: RatVisuals = _rat.visuals
	# Build a 2-frame sprite where frame 0 is red and frame 1 is cyan.
	var img := Image.create(4, 2, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var red := Color(0.9, 0.2, 0.2, 1.0)
	var cyan := Color(0.2, 0.85, 0.9, 1.0)
	img.set_pixel(0, 0, red)
	img.set_pixel(1, 0, red)
	img.set_pixel(2, 0, cyan)
	img.set_pixel(3, 0, cyan)
	var sprite := Sprite2D.new()
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.hframes = 2
	sprite.frame = 1
	add_child_autofree(sprite)

	visuals.play_harvest(sprite)
	assert_true(visuals.harvest_particles.emitting)
	assert_eq(visuals.harvest_particles.color, Color.WHITE)
	var ramp: Gradient = visuals.harvest_particles.color_initial_ramp
	assert_not_null(ramp)
	assert_eq(ramp.interpolation_mode, Gradient.GRADIENT_INTERPOLATE_CONSTANT)
	assert_gt(ramp.colors.size(), 0)
	for col in ramp.colors:
		assert_almost_eq(col.r, cyan.r, 0.02, "Harvest particle color should come from active frame")
		assert_almost_eq(col.g, cyan.g, 0.02)
		assert_almost_eq(col.b, cyan.b, 0.02)

	# Composite Node2D source (like ProcessorBuilding) samples child Sprite2D pixels.
	var composite := Node2D.new()
	var child_img := Image.create(2, 2, false, Image.FORMAT_RGBA8)
	var purple := Color(0.6, 0.3, 0.85, 1.0)
	child_img.fill(purple)
	var child_sprite := Sprite2D.new()
	child_sprite.texture = ImageTexture.create_from_image(child_img)
	composite.add_child(child_sprite)
	add_child_autofree(composite)

	var composite_colors: PackedColorArray = RatVisuals.extract_source_colors(composite)
	assert_gt(composite_colors.size(), 0)
	assert_almost_eq(composite_colors[0].r, purple.r, 0.02)
	assert_almost_eq(composite_colors[0].g, purple.g, 0.02)
	assert_almost_eq(composite_colors[0].b, purple.b, 0.02)


# ------------------------------------------------------------------------------
# RatAssistant state flow
# ------------------------------------------------------------------------------

func test_rat_starts_idle_and_available() -> void:
	assert_true(_rat.is_available())
	assert_false(_rat.is_resting())
	assert_eq(_rat.state_machine.current_state.name, "Idle")
	assert_eq(_rat.current_task, RatAssistant.TaskType.NONE)


func test_assign_harvest_task_moves_and_harvests_plant() -> void:
	var target := Vector2i(5, 5)
	assert_true(_system.plant_item_at(target, "dandelion"))
	var plant: Plant = _system.get_object_at(target)
	plant.set_growth_stage(plant.growth_stages.size() - 1)
	assert_true(plant.is_harvest_ready())
	_rat.assign_task(RatAssistant.TaskType.HARVEST, target)
	assert_false(_rat.is_available())
	assert_eq(_rat.current_task, RatAssistant.TaskType.HARVEST)
	assert_eq(_rat.target_coords, target)
	assert_eq(_rat.target_position, _tiles.map_to_local(target))
	assert_eq(_rat.target_container, plant)
	assert_eq(_rat.state_machine.current_state.name, "Move")
	# Place the rat on the target tile; the next physics tick arrives.
	_rat.global_position = _tiles.map_to_local(target)
	_rat.state_machine._physics_process(0.016)
	assert_eq(_rat.state_machine.current_state.name, "Harvest")
	var completed: Array = []
	_rat.task_completed.connect(func(coords: Vector2i): completed.append(coords))
	_rat.state_machine._process(10.0)
	var harvested_count: int = _rat.inventory.items.get("dandelion_tuft", 0)
	assert_eq(harvested_count, plant.harvest_amount)
	assert_true(completed.has(target))
	assert_eq(_rat.state_machine.current_state.name, "Idle")
	# Dandelion regrows: the harvested plant remains and resets to its first stage.
	assert_eq(_system.get_object_at(target), plant)
	assert_true(plant.regrows)
	assert_eq(plant.current_stage, 0)


func test_assign_deposit_task_deposits_into_storage() -> void:
	var target := Vector2i(6, 6)
	assert_true(_system.plant_item_at(target, "barrel"))
	var barrel: StorageBuilding = _system.get_object_at(target)
	_rat.inventory.add_item("wood", 4)
	_rat.inventory.add_item("stone", 2)
	_rat.assign_task(RatAssistant.TaskType.DEPOSIT, target)
	assert_eq(_rat.state_machine.current_state.name, "Move")
	_rat.global_position = _tiles.map_to_local(target)
	_rat.state_machine._physics_process(0.016)
	assert_eq(_rat.state_machine.current_state.name, "Deposit")
	var deposited: Array = []
	_rat.item_deposited.connect(func(item_id: String, amount: int): deposited.append([item_id, amount]))
	_rat.state_machine._process(1.0)
	assert_eq(barrel.container.count_item("wood"), 4)
	assert_eq(barrel.container.count_item("stone"), 2)
	assert_true(_rat.inventory.is_empty())
	assert_eq(deposited.size(), 2)
	assert_eq(_rat.state_machine.current_state.name, "Idle")


func test_assign_task_is_ignored_while_busy_unless_forced() -> void:
	var first := Vector2i(5, 5)
	var second := Vector2i(7, 7)
	_rat.assign_task(RatAssistant.TaskType.HARVEST, first)
	assert_eq(_rat.target_coords, first)
	_rat.assign_task(RatAssistant.TaskType.HARVEST, second)
	assert_eq(_rat.target_coords, first, "Busy rat ignores non-forced assignments")
	_rat.assign_task(RatAssistant.TaskType.HARVEST, second, true)
	assert_eq(_rat.target_coords, second)


func test_rest_and_return_home_transitions() -> void:
	_rat.rest()
	assert_true(_rat.is_resting())
	assert_true(_rat.is_available())
	assert_eq(_rat.current_task, RatAssistant.TaskType.NONE)
	# With no home building, rest immediately returns to idle.
	_rat.state_machine.current_state.physics_update(0.016)
	assert_eq(_rat.state_machine.current_state.name, "Idle")
	_rat.assign_task(RatAssistant.TaskType.HARVEST, Vector2i(5, 5))
	assert_eq(_rat.state_machine.current_state.name, "Move")
	_rat.return_home()
	assert_eq(_rat.state_machine.current_state.name, "ReturnHome")
	# No home building sends the rat back to idle.
	_rat.state_machine.current_state.physics_update(0.016)
	assert_eq(_rat.state_machine.current_state.name, "Idle")


func test_idle_state_returns_home_after_delay_when_far_away() -> void:
	var house := FakeRatHome.new()
	house.global_position = _tiles.map_to_local(Vector2i(20, 20))
	_system.ysort_root.add_child(house)
	await get_tree().process_frame
	_rat.home_building = house
	_rat.global_position = _tiles.map_to_local(Vector2i(5, 5))
	_rat.state_machine.current_state.enter()
	_rat.state_machine._process(0.1)
	assert_eq(_rat.state_machine.current_state.name, "Idle")
	_rat.state_machine._process(10.0)
	assert_eq(_rat.state_machine.current_state.name, "ReturnHome")
	house.queue_free()


func test_rat_hides_when_idle_at_home() -> void:
	var house := FakeRatHome.new()
	var rest_pos: Vector2 = _tiles.map_to_local(Vector2i(20, 20)) + Vector2(0, 20)
	house.global_position = _tiles.map_to_local(Vector2i(20, 20))
	_system.ysort_root.add_child(house)
	await get_tree().process_frame
	_rat.home_building = house
	_rat.global_position = rest_pos
	_rat.visuals.set_visible_in_world(true)
	_rat.state_machine.current_state.enter()
	assert_false(_rat.visuals.body_sprite.visible)
	house.queue_free()


func test_save_and_load_data_roundtrip() -> void:
	_rat.inventory.add_item("shroom", 3)
	_rat.assign_task(RatAssistant.TaskType.HARVEST, Vector2i(9, 9))
	_rat.global_position = Vector2(123, 456)
	var data: Dictionary = _rat.get_save_data()
	assert_eq(data["target_coords"], {"x": 9, "y": 9})
	assert_eq(data["current_task"], RatAssistant.TaskType.HARVEST)
	assert_eq(data["inventory"], {"shroom": 3})
	assert_eq(data["position"]["x"], 123.0)
	assert_eq(data["position"]["y"], 456.0)
	assert_eq(data["state_name"], "move")
	# Reset and restore (replace the dictionary; clear() would mutate the snapshot).
	_rat.inventory.items = {}
	_rat.global_position = Vector2.ZERO
	_rat.current_task = RatAssistant.TaskType.NONE
	_rat.target_coords = Vector2i.ZERO
	_rat.state_machine._on_transition_requested(_rat.state_machine.current_state, "idle")
	_rat.load_save_data(data)
	await get_tree().process_frame
	assert_eq(_rat.inventory.items, {"shroom": 3})
	assert_lt(_rat.global_position.distance_to(Vector2(123, 456)), 5.0)
	assert_eq(_rat.current_task, RatAssistant.TaskType.HARVEST)
	assert_eq(_rat.target_coords, Vector2i(9, 9))
	assert_eq(_rat.state_machine.current_state.name, "Move")
	# Unknown state falls back to an idle transition (no warning when valid).
	data["state_name"] = "idle"
	data["current_task"] = RatAssistant.TaskType.NONE
	_rat.load_save_data(data)
	assert_eq(_rat.state_machine.current_state.name, "Idle")


class FakeRatHome:
	extends Node2D

	var rest_position: Vector2 = Vector2.ZERO
	var idle_callbacks: int = 0

	func get_rest_position() -> Vector2:
		return _rest_position()

	func _rest_position() -> Vector2:
		return global_position + Vector2(0, 20)

	func on_rat_idle(_rat: RatAssistant) -> void:
		idle_callbacks += 1
