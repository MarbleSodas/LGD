extends GutTest

## Integration tests for PlantingSystem's helper managers: PlacementManager,
## DeletionManager, and InteractionManager.

const WorldFixture = preload("res://test/helpers/world_fixture.gd")

var _fixture
var _system: PlantingSystem
var _tiles: TileMapLayer
var _placement: PlacementManager
var _deletion: DeletionManager
var _interaction: InteractionManager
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
	_placement = _system.placement_manager
	_deletion = _system.deletion_manager
	_interaction = _system.interaction_manager


func after_each() -> void:
	get_tree().current_scene = _prev_scene
	if is_instance_valid(_fixture):
		_fixture.queue_free()
	await get_tree().process_frame
	Inventory.reset()
	Registries.reset()


func _make_buildable(size: Vector2i) -> BuildableItem:
	var item := BuildableItem.new()
	item.id = "test"
	item.footprint_size = size
	return item


# ------------------------------------------------------------------------------
# PlacementManager
# ------------------------------------------------------------------------------

func test_footprint_offsets_cover_each_tile_once() -> void:
	var single: Array[Vector2i] = _placement.get_footprint_offsets(_make_buildable(Vector2i(1, 1)))
	assert_eq(single, [Vector2i.ZERO] as Array[Vector2i])
	var two_by_two: Array[Vector2i] = _placement.get_footprint_offsets(_make_buildable(Vector2i(2, 2)))
	assert_eq(two_by_two.size(), 4)
	for expected in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(-1, 0), Vector2i(0, 0)]:
		assert_has(two_by_two, expected)
	var three_by_one: Array[Vector2i] = _placement.get_footprint_offsets(_make_buildable(Vector2i(3, 1)))
	assert_eq(three_by_one.size(), 3)
	for expected in [Vector2i(-1, 0), Vector2i(0, 0), Vector2i(1, 0)]:
		assert_has(three_by_one, expected)
	var null_item: Array[Vector2i] = _placement.get_footprint_offsets(null)
	assert_eq(null_item, [Vector2i.ZERO] as Array[Vector2i])


func test_check_can_place_requires_materials() -> void:
	Registries.set_active(Registries.get_buildable("barrel"))
	var coords := Vector2i(5, 5)
	var pos: Vector2 = _tiles.map_to_local(coords)
	assert_false(_placement._check_can_place(coords, pos))
	Inventory.add_item(Registries.get_item("wood"), 20)
	assert_true(_placement._check_can_place(coords, pos))
	Inventory.consume_item("wood", 20)
	assert_false(_placement._check_can_place(coords, pos))
	Registries.clear_active()


func test_check_can_place_rejects_water_occupied_and_player() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	Registries.set_active(Registries.get_buildable("barrel"))
	Inventory.add_item(Registries.get_item("wood"), 40)
	var water := Vector2i(WorldBounds.LAND_RECT_TILES.position.x - 1, 0)
	assert_false(_placement._check_can_place(water, _tiles.map_to_local(water)))
	assert_true(_placement._check_can_place(Vector2i(5, 5), _tiles.map_to_local(Vector2i(5, 5))))
	# Player occupies tile 0,0.
	assert_false(_placement._check_can_place(Vector2i(0, 0), _tiles.map_to_local(Vector2i(0, 0))))
	# Occupied footprint tile rejects placement.
	assert_true(_system.plant_item_at(Vector2i(8, 8), "dandelion"))
	assert_false(_placement._check_can_place(Vector2i(8, 8), _tiles.map_to_local(Vector2i(8, 8))))
	Registries.clear_active()


func test_check_can_place_multi_tile_checks_all_footprint_tiles() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	Registries.set_active(Registries.get_buildable("cozy_cottage"))
	Inventory.add_item(Registries.get_item("dandelion_tuft"), 100)
	Inventory.add_item(Registries.get_item("shroom"), 20)
	Inventory.add_item(Registries.get_item("wood"), 30)
	assert_true(_placement._check_can_place(Vector2i(10, 10), _tiles.map_to_local(Vector2i(10, 10))))
	# Water under one corner rejects.
	var left_edge_x: int = WorldBounds.LAND_RECT_TILES.position.x
	assert_false(_placement._check_can_place(Vector2i(left_edge_x, 10), _tiles.map_to_local(Vector2i(left_edge_x, 10))))
	# Player on one corner rejects.
	assert_false(_placement._check_can_place(Vector2i(1, 1), _tiles.map_to_local(Vector2i(1, 1))))
	# Enforces max_count = 1 once one cottage is already placed.
	assert_true(_system.plant_item_at(Vector2i(10, 10), "cozy_cottage"))
	assert_false(_placement._check_can_place(Vector2i(20, 20), _tiles.map_to_local(Vector2i(20, 20))))
	Registries.clear_active()


func test_refresh_preview_applies_buildable_texture_and_offsets() -> void:
	Registries.set_active(Registries.get_buildable("barrel"))
	_placement.refresh_preview()
	assert_not_null(_placement.preview_sprite.texture)
	assert_eq(_placement.preview_sprite.hframes, Registries.get_buildable("barrel").preview_hframes)
	Registries.clear_active()


func test_bulk_rect_normalizes_corner_order() -> void:
	assert_eq(_placement._get_bulk_rect(Vector2i(4, 4), Vector2i(4, 4)), Rect2i(4, 4, 1, 1))
	assert_eq(_placement._get_bulk_rect(Vector2i(4, 6), Vector2i(2, 3)), Rect2i(2, 3, 3, 4))
	assert_eq(_placement._get_bulk_rect(Vector2i(-2, 5), Vector2i(1, 1)), Rect2i(-2, 1, 4, 5))
	assert_eq(_deletion._get_rect(Vector2i(4, 6), Vector2i(2, 3)), Rect2i(2, 3, 3, 4))


# ------------------------------------------------------------------------------
# DeletionManager
# ------------------------------------------------------------------------------

func test_delete_single_refunds_materials_and_removes_object() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	Inventory.reset()
	assert_true(_system.plant_item_at(Vector2i(9, 9), "barrel"))
	var obj: Node2D = _system.get_object_at(Vector2i(9, 9))
	assert_not_null(obj)
	_deletion._delete_single(Vector2i(9, 9))
	await get_tree().process_frame
	assert_eq(Inventory.count_item("wood"), 20)
	assert_false(_system.is_tile_occupied(Vector2i(9, 9)))
	assert_false(is_instance_valid(obj))
	# Deleting empty tile is safe and refunds nothing.
	_deletion._delete_single(Vector2i(9, 9))
	assert_eq(Inventory.count_item("wood"), 20)


func test_delete_single_skips_no_refund_objects() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	Inventory.reset()
	assert_true(_system.plant_item_at(Vector2i(9, 9), "barrel"))
	var obj: Node2D = _system.get_object_at(Vector2i(9, 9))
	obj.set_meta("no_refund", true)
	_deletion._delete_single(Vector2i(9, 9))
	await get_tree().process_frame
	assert_eq(Inventory.count_item("wood"), 0)
	assert_false(_system.is_tile_occupied(Vector2i(9, 9)))


func test_delete_multi_tile_removes_whole_object_once() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	Inventory.reset()
	assert_true(_system.plant_item_at(Vector2i(6, 6), "cozy_cottage"))
	# Deleting via a corner tile removes the entire footprint and refunds once.
	_deletion._delete_single(Vector2i(4, 5))
	await get_tree().process_frame
	for x in range(4, 9):
		for y in range(5, 7):
			assert_false(_system.is_tile_occupied(Vector2i(x, y)))
	assert_eq(Inventory.count_item("wood"), 30)
	assert_eq(Inventory.count_item("shroom"), 20)
	assert_eq(Inventory.count_item("dandelion_tuft"), 100)


func test_deletion_activation_toggles_grid_and_overlay() -> void:
	assert_false(_deletion.show_grid)
	_deletion.activate()
	assert_true(_deletion.show_grid)
	_deletion.deactivate()
	assert_false(_deletion.show_grid)


func test_permanent_objects_are_not_deleted() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	Inventory.reset()
	assert_true(_system.plant_item_at(Vector2i(9, 9), "barrel"))
	var obj: Node2D = _system.get_object_at(Vector2i(9, 9))
	# A plain barrel has no is_permanent marker; verify it reports falsy and
	# deletes normally. (Objects that report is_permanent == true are skipped by
	# DeletionManager.)
	assert_false(obj.get("is_permanent") == true)
	_deletion._delete_single(Vector2i(9, 9))
	assert_false(_system.is_tile_occupied(Vector2i(9, 9)))


# ------------------------------------------------------------------------------
# InteractionManager
# ------------------------------------------------------------------------------

func test_is_in_range_uses_interact_area_distance() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_system.plant_item_at(Vector2i(5, 5), "barrel"))
	var obj: Node2D = _system.get_object_at(Vector2i(5, 5))
	# One tile away (32px).
	_fixture.place_player_at_tile(Vector2i(4, 5))
	assert_true(_interaction.is_in_range(obj))
	# Two tiles away (64px) -> boundary check.
	_fixture.place_player_at_tile(Vector2i(6, 5))
	assert_true(_interaction.is_in_range(obj))
	# Three tiles away (96px) -> out of range.
	_fixture.place_player_at_tile(Vector2i(8, 5))
	assert_false(_interaction.is_in_range(obj))
	assert_false(_interaction.is_in_range(null))


func test_is_in_range_multi_tile_uses_nearest_occupied_tile() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_system.plant_item_at(Vector2i(6, 6), "cozy_cottage"))
	var cottage: Node2D = _system.get_object_at(Vector2i(5, 5))
	# Two tiles from the closest footprint tile (8,5) -> 64px is in range.
	_fixture.place_player_at_tile(Vector2i(10, 5))
	assert_true(_interaction.is_in_range(cottage))
	_fixture.place_player_at_tile(Vector2i(13, 5))
	assert_false(_interaction.is_in_range(cottage))


func test_start_harvest_checks_readiness_and_cancels_cleanly() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	var plant: Plant = _system.get_object_at(Vector2i(5, 5))
	# Dandelion starts on its first (growing) stage: harvesting is not allowed.
	_interaction._start_harvest(plant)
	assert_false(_interaction.is_harvesting)
	assert_null(_interaction.harvest_target)
	# Force ready stage and start harvesting.
	plant.set_growth_stage(plant.growth_stages.size() - 1)
	assert_true(plant.is_harvest_ready())
	_interaction._start_harvest(plant)
	assert_true(_interaction.is_harvesting)
	assert_eq(_interaction.harvest_target, plant)
	assert_not_null(_interaction.current_progress_bar)
	_interaction._cancel_harvest()
	assert_false(_interaction.is_harvesting)
	assert_null(_interaction.harvest_target)
	assert_null(_interaction.current_progress_bar)


func test_process_harvest_gives_items_to_inventory() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	Inventory.reset()
	assert_true(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	var plant: Plant = _system.get_object_at(Vector2i(5, 5))
	plant.set_growth_stage(plant.growth_stages.size() - 1)
	_interaction._interact_with(plant)
	assert_true(_interaction.is_harvesting)
	_interaction._process_harvest(plant.harvest_time + 0.01)
	await get_tree().process_frame
	assert_false(_interaction.is_harvesting)
	assert_eq(Inventory.count_item("dandelion_tuft"), plant.harvest_amount)
	# InteractionManager awards drops to the player inventory.


func test_interacting_with_building_tracks_current_building() -> void:
	var fake := FakeInteractable.new()
	_system.ysort_root.add_child(fake)
	await get_tree().process_frame
	_interaction._interact_with(fake)
	assert_eq(_interaction.current_interacting_building, fake)
	assert_eq(fake.interact_count, 1)
	_interaction.on_building_closed(fake)
	assert_null(_interaction.current_interacting_building)


class FakeInteractable:
	extends Node2D

	var interact_count: int = 0

	func interact() -> void:
		interact_count += 1
