extends GutTest

## Integration tests for PlantingSystem using a minimal TileMap world fixture.

const WorldFixture = preload("res://test/helpers/world_fixture.gd")

var _fixture
var _system: PlantingSystem
var _tiles: TileMapLayer
var _decals: TileMapLayer
var _ysort: Node2D
var _player: CharacterBody2D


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
	_decals = _fixture.ground_decals
	_ysort = _fixture.ysort_root
	_player = _fixture.player


func after_each() -> void:
	Registries.clear_active()
	await get_tree().process_frame
	Inventory.reset()
	Registries.reset()


func _count_buildables() -> int:
	var count: int = 0
	for child in _ysort.get_children():
		if child.has_meta("buildable_id"):
			count += 1
	return count


func test_ready_builds_managers_and_enters_group() -> void:
	assert_not_null(_system.placement_manager)
	assert_not_null(_system.deletion_manager)
	assert_not_null(_system.interaction_manager)
	assert_true(_system.is_in_group("planting_system"))
	assert_true(_ysort.is_in_group("world_ysort"))
	assert_eq(_system.current_mode, PlantingSystem.Mode.NONE)


func test_plant_item_at_spawns_registers_and_preserves_tile() -> void:
	_tiles.set_cell(Vector2i(5, 5), 0, Vector2i.ZERO)
	assert_true(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	assert_eq(_count_buildables(), 1)
	var obj: Node2D = _system.get_object_at(Vector2i(5, 5))
	assert_not_null(obj)
	assert_eq(_system.get_building_at_tile(Vector2i(5, 5)), obj)
	assert_true(_system.is_tile_occupied(Vector2i(5, 5)))
	assert_eq(obj.get_meta("buildable_id"), "dandelion")
	var dandelion_item: BuildableItem = Registries.get_buildable("dandelion")
	var expected: Vector2 = _tiles.map_to_local(Vector2i(5, 5)) + dandelion_item.placement_offset
	assert_eq(obj.global_position, expected)
	assert_eq(_tiles.get_cell_source_id(Vector2i(5, 5)), 0)
	assert_eq(_tiles.get_cell_atlas_coords(Vector2i(5, 5)), Vector2i.ZERO)


func test_plant_item_at_rejects_occupied_tile() -> void:
	assert_true(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	assert_false(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	assert_eq(_count_buildables(), 1)
	assert_false(_system.is_tile_occupied(Vector2i(6, 6)))


func test_plant_item_at_rejects_outside_land() -> void:
	var land: Rect2i = WorldBounds.LAND_RECT_TILES
	assert_false(_system.plant_item_at(Vector2i(land.position.x - 1, 0), "dandelion"))
	assert_false(_system.plant_item_at(Vector2i(land.end.x, 0), "dandelion"))
	assert_false(_system.plant_item_at(Vector2i(0, land.position.y - 1), "dandelion"))
	assert_eq(_count_buildables(), 0)


func test_plant_item_at_rejects_player_tile() -> void:
	_fixture.place_player_at_tile(Vector2i(5, 5))
	assert_false(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_system.plant_item_at(Vector2i(5, 5), "dandelion"))


func test_multi_tile_building_occupies_and_enforces_max_count() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	var expected_tiles: Array[Vector2i] = []
	for x in range(4, 9):
		for y in range(5, 7):
			expected_tiles.append(Vector2i(x, y))
	for coords in expected_tiles:
		_tiles.set_cell(coords, 0, Vector2i.ZERO)
	assert_true(_system.plant_item_at(Vector2i(6, 6), "cozy_cottage"))
	assert_eq(_system.count_buildables("cozy_cottage"), 1)
	for coords in expected_tiles:
		assert_true(_system.is_tile_occupied(coords), "Expected occupied tile %s" % coords)
		var obj: Node2D = _system.get_object_at(coords)
		assert_not_null(obj)
		assert_eq(obj.get_center_tile(), Vector2i(6, 6))
		assert_eq(_tiles.get_cell_source_id(coords), 0)
		assert_eq(_tiles.get_cell_atlas_coords(coords), Vector2i.ZERO)
	# Second cottage is rejected both on overlap and on open land (max_count = 1).
	assert_false(_system.plant_item_at(Vector2i(7, 7), "cozy_cottage"))
	assert_false(_system.plant_item_at(Vector2i(16, 16), "cozy_cottage"))
	assert_eq(_count_buildables(), 1)
	# Removing the cottage allows building it again.
	assert_true(_system.remove_object(Vector2i(6, 6)))
	assert_eq(_system.count_buildables("cozy_cottage"), 0)
	assert_true(_system.plant_item_at(Vector2i(16, 16), "cozy_cottage"))
	assert_eq(_system.count_buildables("cozy_cottage"), 1)


func test_multi_tile_rejects_player_on_corner_offset() -> void:
	_fixture.place_player_at_tile(Vector2i(4, 5))
	assert_false(_system.plant_item_at(Vector2i(6, 6), "cozy_cottage"))


func test_placement_offsets_respect_system_offset_flag() -> void:
	_system.placement_manager.plant_offset = Vector2(4, 8)
	var dandelion_item: BuildableItem = Registries.get_buildable("dandelion")
	assert_true(_system.plant_item_at(Vector2i(8, 8), "dandelion"))
	var dandelion: Node2D = _system.get_object_at(Vector2i(8, 8))
	assert_eq(
		dandelion.global_position,
		_tiles.map_to_local(Vector2i(8, 8)) + dandelion_item.placement_offset + Vector2(4, 8)
	)
	_fixture.place_player_at_tile(Vector2i(0, 0))
	var cottage_item: BuildableItem = Registries.get_buildable("cozy_cottage")
	assert_true(_system.plant_item_at(Vector2i(12, 12), "cozy_cottage"))
	var cottage: Node2D = _system.get_object_at(Vector2i(12, 12))
	assert_eq(
		cottage.global_position,
		_tiles.map_to_local(Vector2i(12, 12)) + cottage_item.placement_offset,
		"ignore_system_offset skips plant_offset"
	)


func test_remove_object_clears_all_footprint_tiles_and_frees() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_system.plant_item_at(Vector2i(6, 6), "cozy_cottage"))
	var obj: Node2D = _system.get_object_at(Vector2i(4, 5))
	assert_true(_system.remove_object(Vector2i(4, 5)))
	for x in range(4, 9):
		for y in range(5, 7):
			assert_false(_system.is_tile_occupied(Vector2i(x, y)))
	assert_false(_system.remove_object(Vector2i(4, 5)))
	await get_tree().process_frame
	assert_false(is_instance_valid(obj))


func test_register_and_scan_existing_objects() -> void:
	var plant := Plant.new()
	plant.growth_stages = [{"frame": 0, "duration": 0}]
	plant.harvest_item_id = "shroom"
	plant.set_meta("buildable_id", "dandelion")
	plant.global_position = _tiles.map_to_local(Vector2i(4, 4))
	_ysort.add_child(plant)
	await get_tree().process_frame
	_system._scan_existing_objects()
	assert_true(_system.is_tile_occupied(Vector2i(4, 4)))
	assert_eq(_system.get_object_at(Vector2i(4, 4)), plant)


func test_save_and_load_roundtrip_restores_plants_and_containers() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	assert_true(_system.plant_item_at(Vector2i(8, 8), "barrel"))
	var barrel: StorageBuilding = _system.get_object_at(Vector2i(8, 8))
	barrel.set_placement_data(Vector2i(8, 8), false)
	barrel.container.add_item(Registries.get_item("wood"), 9)
	var data: Dictionary = _system.to_save_data()
	assert_eq(data["plants"].size(), 2)
	# Wipe world and reload.
	_system.remove_object(Vector2i(5, 5))
	_system.remove_object(Vector2i(8, 8))
	await get_tree().process_frame
	assert_eq(_count_buildables(), 0)
	_system.from_save_data(data)
	await get_tree().process_frame
	var restored_plant: Node2D = _system.get_object_at(Vector2i(5, 5))
	assert_not_null(restored_plant)
	assert_eq(restored_plant.get_meta("buildable_id"), "dandelion")
	var restored_barrel: StorageBuilding = _system.get_object_at(Vector2i(8, 8))
	assert_not_null(restored_barrel)
	assert_eq(restored_barrel.container.count_item("wood"), 9)
	# Loading into a populated world must not duplicate objects.
	var before_count: int = _count_buildables()
	_system.from_save_data(data)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(_count_buildables(), before_count)


func test_save_deduplicates_multi_tile_objects_and_uses_center_tile() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_system.plant_item_at(Vector2i(6, 6), "cozy_cottage"))
	var data: Dictionary = _system.to_save_data()
	assert_eq(data["plants"].size(), 1)
	assert_eq(data["plants"][0]["x"], 6)
	assert_eq(data["plants"][0]["y"], 6)
	assert_eq(data["plants"][0]["buildable_id"], "cozy_cottage")


func test_save_skips_unknown_entries_and_handles_empty_data() -> void:
	_system.from_save_data({})
	assert_eq(_count_buildables(), 0)
	assert_true(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	_system.from_save_data({"plants": [{"x": 9, "y": 9, "buildable_id": "missing_buildable"}]})
	await get_tree().process_frame
	assert_eq(_count_buildables(), 0)


func test_mode_switching_activates_and_deactivates_managers() -> void:
	_system.set_mode(PlantingSystem.Mode.PLACE)
	assert_eq(_system.current_mode, PlantingSystem.Mode.PLACE)
	assert_true(_system.placement_manager.show_grid)
	_system.set_mode(PlantingSystem.Mode.DELETE)
	assert_true(_system.deletion_manager.show_grid)
	assert_false(_system.placement_manager.show_grid)
	_system.set_mode(PlantingSystem.Mode.NONE)
	assert_false(_system.deletion_manager.show_grid)
	assert_false(_system.interaction_manager.is_harvesting)


func test_active_buildable_toggles_place_mode() -> void:
	Registries.set_active(Registries.get_buildable("dandelion"))
	assert_eq(_system.current_mode, PlantingSystem.Mode.PLACE)
	assert_true(_system.placement_manager.show_grid)
	Registries.clear_active()
	assert_eq(_system.current_mode, PlantingSystem.Mode.NONE)
	assert_false(_system.placement_manager.show_grid)


func test_place_flattens_grass_variant_and_decal_and_remove_restores() -> void:
	var coords := Vector2i(5, 5)
	_tiles.set_cell(coords, 0, Vector2i(3, 0))
	_decals.set_cell(coords, 0, Vector2i(2, 4))

	assert_true(_system.plant_item_at(coords, "dandelion"))
	assert_eq(_tiles.get_cell_source_id(coords), 0)
	assert_eq(_tiles.get_cell_atlas_coords(coords), Vector2i(0, 0))
	assert_eq(_decals.get_cell_source_id(coords), -1)

	assert_true(_system.remove_object(coords))
	assert_eq(_tiles.get_cell_source_id(coords), 0)
	assert_eq(_tiles.get_cell_atlas_coords(coords), Vector2i(3, 0))
	assert_eq(_decals.get_cell_source_id(coords), 0)
	assert_eq(_decals.get_cell_atlas_coords(coords), Vector2i(2, 4))


func test_multi_tile_building_flattens_and_restores_entire_footprint() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	var original_ground: Dictionary = {}
	var original_decals: Dictionary = {}
	var idx: int = 0
	for x in range(4, 9):
		for y in range(5, 7):
			var coords := Vector2i(x, y)
			var variant_col: int = idx % 4
			_tiles.set_cell(coords, 0, Vector2i(variant_col, 0))
			original_ground[coords] = Vector2i(variant_col, 0)
			if idx % 2 == 0:
				var decal_col: int = (idx / 2) % 8
				_decals.set_cell(coords, 0, Vector2i(decal_col, 4))
				original_decals[coords] = Vector2i(decal_col, 4)
			idx += 1

	assert_true(_system.plant_item_at(Vector2i(6, 6), "cozy_cottage"))
	for coords in original_ground:
		assert_eq(_tiles.get_cell_atlas_coords(coords), Vector2i(0, 0))
		assert_eq(_decals.get_cell_source_id(coords), -1)

	assert_true(_system.remove_object(Vector2i(4, 5)))
	for coords in original_ground:
		assert_eq(_tiles.get_cell_atlas_coords(coords), original_ground[coords])
		if original_decals.has(coords):
			assert_eq(_decals.get_cell_source_id(coords), 0)
			assert_eq(_decals.get_cell_atlas_coords(coords), original_decals[coords])
		else:
			assert_eq(_decals.get_cell_source_id(coords), -1)


func test_dirt_path_tile_is_preserved_when_object_placed() -> void:
	var coords := Vector2i(9, 6)
	_tiles.set_cell(coords, 0, Vector2i(1, 2))
	assert_true(_system.plant_item_at(coords, "dandelion"))
	assert_eq(_tiles.get_cell_atlas_coords(coords), Vector2i(1, 2))
	assert_true(_system.remove_object(coords))
	assert_eq(_tiles.get_cell_atlas_coords(coords), Vector2i(1, 2))


func test_sync_occupied_ground_tiles_after_redressing_world() -> void:
	var coords := Vector2i(5, 5)
	assert_true(_system.plant_item_at(coords, "dandelion"))
	# Simulate World._dress_home_meadow() clearing and repopulating layers after save load
	_tiles.clear()
	_decals.clear()
	_tiles.set_cell(coords, 0, Vector2i(2, 0))
	_decals.set_cell(coords, 0, Vector2i(4, 4))

	_system.sync_occupied_ground_tiles()
	assert_eq(_tiles.get_cell_atlas_coords(coords), Vector2i(0, 0))
	assert_eq(_decals.get_cell_source_id(coords), -1)

	assert_true(_system.remove_object(coords))
	assert_eq(_tiles.get_cell_atlas_coords(coords), Vector2i(2, 0))
	assert_eq(_decals.get_cell_atlas_coords(coords), Vector2i(4, 4))


func test_from_save_data_restores_old_tiles_and_flattens_loaded_tiles() -> void:
	var old_coords := Vector2i(5, 5)
	var new_coords := Vector2i(7, 7)
	_tiles.set_cell(old_coords, 0, Vector2i(1, 0))
	_decals.set_cell(old_coords, 0, Vector2i(6, 4))
	_tiles.set_cell(new_coords, 0, Vector2i(2, 0))
	_decals.set_cell(new_coords, 0, Vector2i(3, 4))

	assert_true(_system.plant_item_at(old_coords, "dandelion"))
	assert_eq(_tiles.get_cell_atlas_coords(old_coords), Vector2i(0, 0))
	assert_eq(_decals.get_cell_source_id(old_coords), -1)

	_system.from_save_data({"plants": [{"x": 7, "y": 7, "buildable_id": "dandelion"}]})
	await get_tree().process_frame

	# Old tile reverted
	assert_eq(_tiles.get_cell_atlas_coords(old_coords), Vector2i(1, 0))
	assert_eq(_decals.get_cell_atlas_coords(old_coords), Vector2i(6, 4))
	# Newly loaded tile flattened
	assert_eq(_tiles.get_cell_atlas_coords(new_coords), Vector2i(0, 0))
	assert_eq(_decals.get_cell_source_id(new_coords), -1)


func test_dandelion_idle_sway_only_when_fully_grown() -> void:
	assert_true(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	var dandelion: Plant = _system.get_object_at(Vector2i(5, 5)) as Plant
	assert_not_null(dandelion)
	assert_true(dandelion.idle_sway_enabled)
	assert_false(dandelion.is_harvest_ready())
	assert_false(dandelion.is_processing())
	assert_eq(dandelion.skew, 0.0)
	assert_eq(dandelion.rotation, 0.0)

	# Reach final growth stage -> idle sway activates and animates within bounds.
	dandelion.set_growth_stage(dandelion.growth_stages.size() - 1)
	assert_true(dandelion.is_harvest_ready())
	assert_true(dandelion.is_processing())

	var saw_sway: bool = false
	for _i in range(20):
		dandelion._process(0.1)
		assert_lte(absf(dandelion.skew), dandelion.idle_sway_skew_radians + 0.0001)
		assert_lte(absf(dandelion.rotation), dandelion.idle_sway_rotation_radians + 0.0001)
		if absf(dandelion.skew) > 0.001 and absf(dandelion.rotation) > 0.001:
			saw_sway = true
	assert_true(saw_sway, "Fully grown dandelion should sway in _process")

	# Harvesting regrows from stage 0 and resets sway.
	var drops: Dictionary = dandelion.harvest()
	assert_eq(drops.get("item_id", ""), "dandelion_tuft")
	assert_false(dandelion.is_harvest_ready())
	assert_false(dandelion.is_processing())
	assert_eq(dandelion.skew, 0.0)
	assert_eq(dandelion.rotation, 0.0)


func test_mushroom_plant_does_not_enable_idle_sway() -> void:
	assert_true(_system.plant_item_at(Vector2i(6, 5), "mushroom_plant"))
	var mushroom: Plant = _system.get_object_at(Vector2i(6, 5)) as Plant
	assert_not_null(mushroom)
	assert_false(mushroom.idle_sway_enabled)
	mushroom.set_growth_stage(mushroom.growth_stages.size() - 1)
	assert_true(mushroom.is_harvest_ready())
	assert_false(mushroom.is_processing())
	assert_eq(mushroom.skew, 0.0)
	assert_eq(mushroom.rotation, 0.0)
