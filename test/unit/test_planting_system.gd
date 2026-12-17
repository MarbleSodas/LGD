extends GutTest

## Integration tests for PlantingSystem using a minimal TileMap world fixture.

const WorldFixture = preload("res://test/helpers/world_fixture.gd")

var _fixture
var _system: PlantingSystem
var _tiles: TileMapLayer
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


func test_plant_item_at_spawns_registers_and_clears_tile() -> void:
	assert_true(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	assert_eq(_count_buildables(), 1)
	var obj: Node2D = _system.get_object_at(Vector2i(5, 5))
	assert_not_null(obj)
	assert_eq(_system.get_building_at_tile(Vector2i(5, 5)), obj)
	assert_true(_system.is_tile_occupied(Vector2i(5, 5)))
	assert_eq(obj.get_meta("buildable_id"), "dandelion")
	var expected: Vector2 = _tiles.map_to_local(Vector2i(5, 5))
	assert_eq(obj.global_position, expected)
	assert_eq(_tiles.get_cell_source_id(Vector2i(5, 5)), PlantingSystem.GRASS_CLEAR_SOURCE_ID)


func test_plant_item_at_rejects_occupied_tile() -> void:
	assert_true(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	assert_false(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	assert_eq(_count_buildables(), 1)
	assert_false(_system.is_tile_occupied(Vector2i(6, 6)))


func test_plant_item_at_rejects_outside_land() -> void:
	assert_false(_system.plant_item_at(Vector2i(-249, 0), "dandelion"))
	assert_false(_system.plant_item_at(Vector2i(248, 0), "dandelion"))
	assert_false(_system.plant_item_at(Vector2i(0, -249), "dandelion"))
	assert_eq(_count_buildables(), 0)


func test_plant_item_at_rejects_player_tile() -> void:
	_fixture.place_player_at_tile(Vector2i(5, 5))
	assert_false(_system.plant_item_at(Vector2i(5, 5), "dandelion"))
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_system.plant_item_at(Vector2i(5, 5), "dandelion"))


func test_multi_tile_building_occupies_and_rejects_footprint_overlap() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_system.plant_item_at(Vector2i(6, 6), "cozy_cottage"))
	for coords in [Vector2i(5, 5), Vector2i(6, 5), Vector2i(5, 6), Vector2i(6, 6)]:
		assert_true(_system.is_tile_occupied(coords), "Expected occupied tile %s" % coords)
		var obj: Node2D = _system.get_object_at(coords)
		assert_not_null(obj)
		assert_eq(obj.get_center_tile(), Vector2i(6, 6))
		assert_eq(_tiles.get_cell_source_id(coords), PlantingSystem.GRASS_CLEAR_SOURCE_ID)
	# Overlapping another building on any footprint tile is rejected.
	assert_false(_system.plant_item_at(Vector2i(7, 7), "cozy_cottage"))
	assert_eq(_count_buildables(), 1)
	# Player in footprint rejects placement too.
	_fixture.place_player_at_tile(Vector2i(10, 10))
	assert_true(_system.plant_item_at(Vector2i(12, 12), "cozy_cottage"))


func test_multi_tile_rejects_player_on_corner_offset() -> void:
	_fixture.place_player_at_tile(Vector2i(5, 5))
	assert_false(_system.plant_item_at(Vector2i(6, 6), "cozy_cottage"))


func test_placement_offsets_respect_system_offset_flag() -> void:
	_system.placement_manager.plant_offset = Vector2(4, 8)
	assert_true(_system.plant_item_at(Vector2i(8, 8), "dandelion"))
	var dandelion: Node2D = _system.get_object_at(Vector2i(8, 8))
	assert_eq(dandelion.global_position, _tiles.map_to_local(Vector2i(8, 8)) + Vector2(4, 8))
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_system.plant_item_at(Vector2i(12, 12), "cozy_cottage"))
	var cottage: Node2D = _system.get_object_at(Vector2i(12, 12))
	assert_eq(cottage.global_position, _tiles.map_to_local(Vector2i(12, 12)), "ignore_system_offset skips plant_offset")


func test_remove_object_clears_all_footprint_tiles_and_frees() -> void:
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_system.plant_item_at(Vector2i(6, 6), "cozy_cottage"))
	var obj: Node2D = _system.get_object_at(Vector2i(5, 5))
	assert_true(_system.remove_object(Vector2i(5, 5)))
	for coords in [Vector2i(5, 5), Vector2i(6, 5), Vector2i(5, 6), Vector2i(6, 6)]:
		assert_false(_system.is_tile_occupied(coords))
	assert_false(_system.remove_object(Vector2i(5, 5)))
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
