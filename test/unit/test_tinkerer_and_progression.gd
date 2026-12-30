extends GutTest

## Tests for Tinkerer Day 11+ basement unlock, Kevin name reveal, Wish/Seedbed
## math (1B Dandeloon reachability), Hydration BFS, Wish Crate 10k stacking,
## STUART linked storage, BOB harvesting, Processor/Fabricator extra inputs +
## speed augments + Field Note recipes, and ProgressionManager save/load.

const WorldFixture = preload("res://test/helpers/world_fixture.gd")
const COTTAGE_INTERIOR_SCENE: PackedScene = preload("res://scenes/world/cottage_interior.tscn")
const TINKERER_SCENE: PackedScene = preload("res://scenes/entities/npcs/tinkerer.tscn")
const PROCESSOR_SCENE: PackedScene = preload("res://scenes/entities/buildables/buildings/processor_building.tscn")
const FABRICATOR_SCENE: PackedScene = preload("res://scenes/entities/buildables/buildings/fabricator_building.tscn")
const SEEDBED_SCENE: PackedScene = preload("res://scenes/entities/buildables/buildings/dandelion_seedbed.tscn")
const BOB_SCENE: PackedScene = preload("res://scenes/entities/buildables/buildings/bob_harvester.tscn")
const MOSSY_GRANITE_SCENE: PackedScene = preload("res://scenes/entities/buildables/resources/mossy_granite.tscn")
const GEODE_NODE_SCENE: PackedScene = preload("res://scenes/entities/buildables/resources/geode_node.tscn")

var _fixture = null
var _prev_scene: Node = null


func before_each() -> void:
	SaveManager.reset_game_state()
	if ProgressionManager:
		ProgressionManager.reset()
	_prev_scene = get_tree().current_scene
	_fixture = WorldFixture.new()
	_fixture.setup(32)
	get_tree().root.add_child(_fixture)
	get_tree().current_scene = _fixture
	await get_tree().process_frame


func after_each() -> void:
	get_tree().current_scene = _prev_scene
	if is_instance_valid(_fixture):
		_fixture.queue_free()
		_fixture = null
	await get_tree().process_frame
	SaveManager.reset_game_state()
	if ProgressionManager:
		ProgressionManager.reset()


func test_tinkerer_basement_locked_days_1_to_10_and_unlocked_day_11() -> void:
	var interior: CottageInterior = COTTAGE_INTERIOR_SCENE.instantiate() as CottageInterior
	_fixture.add_child(interior)
	await get_tree().process_frame

	TimeManager.unlock_time_system()
	watch_signals(interior)

	var note_marker: Node2D = interior.basement_area.get_node_or_null("FoldedNoteMarker") as Node2D
	assert_not_null(note_marker, "FoldedNoteMarker must exist by basement hatch")

	for locked_day in [1, 5, 10]:
		GameState.set_flag("tinkerer_unlocked", false)
		TimeManager.set_day(locked_day)
		assert_true(note_marker.visible, "FoldedNoteMarker must be visible on Day %d" % locked_day)
		assert_false(
			GameState.get_flag("tinkerer_unlocked"),
			"tinkerer_unlocked flag must stay false on Day %d" % locked_day
		)
		assert_false(
			ProgressionManager.is_tinkerer_unlocked(),
			"ProgressionManager.is_tinkerer_unlocked() must be false on Day %d" % locked_day
		)
		interior.request_basement()
		assert_signal_not_emitted(
			interior,
			"basement_requested",
			"request_basement() must NOT emit basement_requested on Day %d" % locked_day
		)

	TimeManager.set_day(11)
	assert_false(note_marker.visible, "FoldedNoteMarker must hide once Day 11 unlocks")
	assert_true(
		GameState.get_flag("tinkerer_unlocked"),
		"tinkerer_unlocked flag must become true on Day 11"
	)
	assert_true(
		ProgressionManager.is_tinkerer_unlocked(),
		"ProgressionManager.is_tinkerer_unlocked() must be true on Day 11"
	)
	interior.request_basement()
	assert_signal_emitted(
		interior,
		"basement_requested",
		"request_basement() must emit basement_requested on Day 11"
	)
	interior.queue_free()


func test_tinkerer_sprite_has_ghostly_translucency() -> void:
	var tinkerer: Node2D = TINKERER_SCENE.instantiate() as Node2D
	add_child_autofree(tinkerer)
	await get_tree().process_frame
	assert_not_null(tinkerer.sprite)
	assert_lt(tinkerer.sprite.modulate.a, 1.0, "Tinkerer sprite must use ghostly translucency")


func test_tinkerer_name_is_hidden_until_hot_air_balloon_research() -> void:
	assert_eq(ProgressionManager.get_tinkerer_display_name(), "The Tinkerer")
	assert_false(ProgressionManager.hot_air_balloon_unlocked)
	assert_false(GameState.get_flag("tinkerer_name_revealed"))

	assert_true(ProgressionManager.unlock_hot_air_balloon())
	assert_true(ProgressionManager.hot_air_balloon_unlocked)
	assert_true(GameState.get_flag("tinkerer_name_revealed"))
	assert_eq(ProgressionManager.get_tinkerer_display_name(), "Kevin")
	assert_false(ProgressionManager.unlock_hot_air_balloon(), "Cannot unlock twice")


func test_wish_amplifier_seedbed_nectar_and_spring_math_reach_1b() -> void:
	var expected_amps: Array[float] = [5.0, 25.0, 100.0, 500.0, 2000.0]
	assert_eq(ProgressionManager.get_wish_amplifier_multiplier(), 1.0)
	for i in range(expected_amps.size()):
		assert_true(ProgressionManager.upgrade_wish_amplifier())
		assert_almost_eq(
			ProgressionManager.get_wish_amplifier_multiplier(),
			expected_amps[i],
			0.001
		)
	assert_false(ProgressionManager.upgrade_wish_amplifier(), "Capped at tier 5")

	# Reset amplifiers to verify seedbed tier multipliers directly.
	ProgressionManager.wish_amplifier_tier = 0
	TimeManager.unlock_time_system()
	# Summer day (no spring bonus).
	TimeManager.set_day(1)
	assert_true(TimeManager.is_summer())
	assert_almost_eq(ProgressionManager.get_dandelion_yield_multiplier(true, 0, false, false, false), 1.0, 0.001)
	assert_almost_eq(ProgressionManager.get_dandelion_yield_multiplier(true, 1, false, false, false), 2.0, 0.001)
	assert_almost_eq(ProgressionManager.get_dandelion_yield_multiplier(true, 2, false, false, false), 5.0, 0.001)
	assert_almost_eq(ProgressionManager.get_dandelion_yield_multiplier(true, 3, false, false, false), 10.0, 0.001)
	# Tier 3 hydrated + fertilized = 20x seedbed base * 3x wish fertilizer = 60x.
	assert_almost_eq(ProgressionManager.get_dandelion_yield_multiplier(true, 3, true, true, false), 60.0, 0.001)

	# Full stack: Spring (+50%) * Tier 3 hydrated+fertilized (20x) * Wish Fertilizer (3x)
	# * Super Wish Nectar (4x) * Wish Amp Tier 5 (2000x) = 720,000 per seedbed harvest!
	ProgressionManager.wish_amplifier_tier = 5
	# Advance to Spring Year 2 (Day 109 is Spring 1, Year 2: 122 - 44 + 1 = 79).
	TimeManager.set_day(79)
	assert_true(TimeManager.is_spring())
	var peak_mult: float = ProgressionManager.get_dandelion_yield_multiplier(true, 3, true, true, true)
	assert_almost_eq(peak_mult, 1.5 * 20.0 * 3.0 * 4.0 * 2000.0, 0.01)
	var dandeloon_cost: int = 1000000000
	var harvests_needed: int = int(ceilf(float(dandeloon_cost) / peak_mult))
	assert_lt(harvests_needed, 1500, "1B Dandeloon cost must be reachable with stacked multipliers")

	# Verify DandelionSeedbed applies multiplier & instant-ready for super wish nectar.
	var seedbed: DandelionSeedbed = SEEDBED_SCENE.instantiate() as DandelionSeedbed
	_fixture.planting_system.ysort_root.add_child(seedbed)
	await get_tree().process_frame
	seedbed.set_placement_data(Vector2i(10, 10), false)
	ProgressionManager.seedbed_tier = 3
	ProgressionManager.register_water_pump(Vector2i(9, 10))
	assert_true(seedbed.is_hydrated())
	assert_true(seedbed.apply_fertilizer("wish_fertilizer"))
	assert_true(seedbed.apply_fertilizer("super_wish_nectar"))
	assert_true(seedbed.is_harvest_ready())
	var yield_result: Dictionary = seedbed.harvest()
	assert_eq(str(yield_result.get("item_id", "")), "dandelion_tuft")
	assert_eq(int(yield_result.get("amount", 0)), int(ceilf(peak_mult)))


func test_hydration_bfs_reaches_30_aqueduct_steps_and_stops() -> void:
	ProgressionManager.register_water_pump(Vector2i(0, 0))
	assert_true(ProgressionManager.is_tile_hydrated(Vector2i(0, 0)))
	assert_true(ProgressionManager.is_tile_hydrated(Vector2i(1, 0)))
	assert_false(ProgressionManager.is_tile_hydrated(Vector2i(2, 0)))

	for x in range(1, 35):
		ProgressionManager.register_aqueduct(Vector2i(x, 0))

	# Pump at x=0 hydrates aqueducts up to dist=30, and tile dist+1 (x=31) gets cardinal splash.
	assert_true(ProgressionManager.is_tile_hydrated(Vector2i(30, 0)))
	assert_true(ProgressionManager.is_tile_hydrated(Vector2i(31, 0)))
	assert_false(ProgressionManager.is_tile_hydrated(Vector2i(32, 0)))

	# Removing a middle aqueduct disconnects downstream tiles immediately (binary connected).
	ProgressionManager.unregister_aqueduct(Vector2i(10, 0))
	assert_true(ProgressionManager.is_tile_hydrated(Vector2i(9, 0)))
	assert_false(ProgressionManager.is_tile_hydrated(Vector2i(15, 0)))


func test_wish_crate_stacks_10000_agri_and_stuart_auto_pulls() -> void:
	var barrel := StorageBuilding.new()
	barrel.storage_slots = 4
	_fixture.planting_system.ysort_root.add_child(barrel)
	await get_tree().process_frame

	var tuft: InventoryItem = Registries.get_item("dandelion_tuft")
	var stone: InventoryItem = Registries.get_item("stone")
	assert_not_null(tuft)
	assert_true(tuft.is_agricultural)
	assert_false(stone.is_agricultural)

	# Locked: normal max stack.
	assert_eq(barrel.container.get_max_stack_for(tuft), tuft.max_stack)
	ProgressionManager.wish_crate_unlocked = true
	assert_eq(barrel.container.get_max_stack_for(tuft), ProgressionManager.WISH_CRATE_STACK_LIMIT)
	assert_eq(barrel.container.get_max_stack_for(stone), stone.max_stack)
	assert_eq(barrel.container.add_item_quantity(tuft, 10000), 10000)
	assert_eq(barrel.container.get_slot(0).count, 10000)

	# STUART locked -> only Inventory counts.
	Inventory.add_item(tuft, 250)
	assert_eq(ProgressionManager.get_combined_item_count("dandelion_tuft"), 250)

	# STUART unlocked -> combines Inventory + Barrel and auto-pulls cleanly.
	ProgressionManager.stuart_unlocked = true
	assert_true(ProgressionManager.is_stuart_available())
	assert_eq(ProgressionManager.get_combined_item_count("dandelion_tuft"), 10250)
	assert_true(ProgressionManager.consume_combined_item("dandelion_tuft", 500))
	assert_eq(Inventory.count_item("dandelion_tuft"), 0)
	assert_eq(barrel.container.count_item("dandelion_tuft"), 9750)
	assert_eq(ProgressionManager.get_combined_item_count("dandelion_tuft"), 9750)


func test_bob_harvester_harvests_quarry_nodes_into_barrel() -> void:
	var barrel := StorageBuilding.new()
	barrel.storage_slots = 6
	barrel.global_position = Vector2(32.0, 0.0)
	_fixture.planting_system.ysort_root.add_child(barrel)

	var bob: BobHarvester = BOB_SCENE.instantiate() as BobHarvester
	bob.global_position = Vector2(0.0, 0.0)
	_fixture.planting_system.ysort_root.add_child(bob)

	var mossy: MossyGranite = MOSSY_GRANITE_SCENE.instantiate() as MossyGranite
	mossy.global_position = Vector2(64.0, 0.0)
	_fixture.planting_system.ysort_root.add_child(mossy)

	var geode: GeodeNode = GEODE_NODE_SCENE.instantiate() as GeodeNode
	geode.global_position = Vector2(96.0, 0.0)
	_fixture.planting_system.ysort_root.add_child(geode)

	var stone_dep := StoneDeposit.new()
	stone_dep.global_position = Vector2(128.0, 0.0)
	_fixture.planting_system.ysort_root.add_child(stone_dep)
	await get_tree().process_frame

	bob._run_harvest_cycle()
	assert_gt(bob.total_harvested, 0)
	assert_eq(barrel.container.count_item("scrap_ore"), 2)
	assert_eq(barrel.container.count_item("wish_shard"), 2)
	assert_gte(barrel.container.count_item("stone"), 4)
	assert_false(mossy.is_harvest_ready())
	assert_false(geode.is_harvest_ready())


func test_processor_and_fabricator_extra_inputs_speed_buffs_and_note_recipes() -> void:
	var processor: ProcessorBuilding = PROCESSOR_SCENE.instantiate() as ProcessorBuilding
	_fixture.planting_system.ysort_root.add_child(processor)
	var fabricator: FabricatorBuilding = FABRICATOR_SCENE.instantiate() as FabricatorBuilding
	_fixture.planting_system.ysort_root.add_child(fabricator)
	await get_tree().process_frame

	# Processor speed buffs: Refactor Patch +15%, Developer Duck +10%.
	assert_almost_eq(ProgressionManager.get_processor_speed_multiplier(), 1.0, 0.001)
	assert_true(ProgressionManager.equip_augment("refactor_patch"))
	assert_almost_eq(ProgressionManager.get_processor_speed_multiplier(), 1.15, 0.001)
	assert_true(ProgressionManager.equip_augment("developer_duck"))
	assert_almost_eq(ProgressionManager.get_processor_speed_multiplier(), 1.25, 0.001)

	# Field Note locked alt recipe stays locked until note is collected.
	var alt_recipe: ProcessorRecipe = null
	for r in processor.recipes:
		if r != null and r.required_field_note == "note_proc_fiber_bulk":
			alt_recipe = r
			break
	assert_not_null(alt_recipe, "Processor must load note_proc_fiber_bulk alt recipe")
	assert_false(processor.is_recipe_unlocked(alt_recipe))
	ProgressionManager.collect_field_note("note_proc_fiber_bulk")
	assert_true(processor.is_recipe_unlocked(alt_recipe))

	# Fabricator loads extra_inputs recipes and consumes both main & extra inputs.
	var extra_recipe: ProcessorRecipe = null
	for r in fabricator.recipes:
		if r != null and not r.extra_inputs.is_empty():
			extra_recipe = r
			break
	assert_not_null(extra_recipe, "Fabricator must load recipes with extra_inputs")
	ProgressionManager.collect_field_note("note_bob")
	fabricator.set_selected_recipe(extra_recipe)

	fabricator.input_inventory.add_item(extra_recipe.input_item, extra_recipe.input_count)
	assert_eq(fabricator.current_state, ProcessorBuilding.State.IDLE, "Missing extra_inputs must block start")

	for extra_id_variant in extra_recipe.extra_inputs:
		var extra_item_id: String = str(extra_id_variant)
		var extra_needed: int = int(extra_recipe.extra_inputs[extra_id_variant])
		var extra_item: InventoryItem = Registries.get_item(extra_item_id)
		assert_not_null(extra_item, "Missing extra input item %s" % extra_item_id)
		Inventory.add_item(extra_item, extra_needed)
	fabricator._check_recipe()
	assert_eq(fabricator.current_state, ProcessorBuilding.State.PROCESSING)
	# Duration must reflect the 1.25x speed multiplier from equipped augments.
	assert_almost_eq(fabricator.process_duration, extra_recipe.processing_time / 1.25, 0.01)


func test_progression_manager_save_load_roundtrip() -> void:
	ProgressionManager.seedbed_tier = 2
	ProgressionManager.wish_amplifier_tier = 4
	ProgressionManager.wish_crate_unlocked = true
	ProgressionManager.spore_pouch_unlocked = true
	ProgressionManager.bob_unlocked = true
	ProgressionManager.stuart_unlocked = true
	ProgressionManager.hot_air_balloon_unlocked = true
	ProgressionManager.helper_speed_level = 3
	ProgressionManager.mouse_union_rest_bonus = true
	ProgressionManager.mouse_cosmetic_mode = "scarf"
	ProgressionManager.helper_names = {"1,2": "Pip"}
	ProgressionManager.equip_augment("refactor_patch", 0)
	ProgressionManager.equip_augment("developer_duck", 2)
	ProgressionManager.activate_tea_buff("dandelion_infusion_tea")
	ProgressionManager.register_water_pump(Vector2i(5, 5))
	ProgressionManager.register_aqueduct(Vector2i(6, 5))
	ProgressionManager.elias_relationship_level = 4
	ProgressionManager.elias_relationship_exp = 55
	ProgressionManager.elias_chess_matches = 7
	ProgressionManager.elias_chess_wins = 3
	ProgressionManager.elias_age_bonus_years = 2
	ProgressionManager.collect_field_note("note_bob")
	ProgressionManager.collect_dads_note("dad_01")
	ProgressionManager.collect_tide_bottle("tide_01")
	ProgressionManager.claim_keepsake("bucee", "refactor_patch")
	ProgressionManager.discovered_zones["mid_ring"] = true
	ProgressionManager.fog_revealed_chunks["0,0"] = true

	var saved: Dictionary = ProgressionManager.to_save_data()
	ProgressionManager.reset()
	assert_eq(ProgressionManager.seedbed_tier, 0)
	assert_eq(ProgressionManager.wish_amplifier_tier, 0)
	assert_false(ProgressionManager.is_tile_hydrated(Vector2i(6, 5)))
	assert_false(ProgressionManager.has_augment("refactor_patch"))

	ProgressionManager.from_save_data(saved)
	assert_eq(ProgressionManager.seedbed_tier, 2)
	assert_eq(ProgressionManager.wish_amplifier_tier, 4)
	assert_true(ProgressionManager.wish_crate_unlocked)
	assert_true(ProgressionManager.spore_pouch_unlocked)
	assert_true(ProgressionManager.bob_unlocked)
	assert_true(ProgressionManager.stuart_unlocked)
	assert_true(ProgressionManager.hot_air_balloon_unlocked)
	assert_eq(ProgressionManager.helper_speed_level, 3)
	assert_true(ProgressionManager.mouse_union_rest_bonus)
	assert_eq(ProgressionManager.mouse_cosmetic_mode, "scarf")
	assert_eq(str(ProgressionManager.helper_names.get("1,2", "")), "Pip")
	assert_true(ProgressionManager.has_augment("refactor_patch"))
	assert_true(ProgressionManager.has_augment("developer_duck"))
	assert_true(ProgressionManager.active_tea_buffs.has("dandelion_infusion_tea"))
	assert_true(ProgressionManager.is_tile_hydrated(Vector2i(6, 5)))
	assert_eq(ProgressionManager.elias_relationship_level, 4)
	assert_eq(ProgressionManager.elias_relationship_exp, 55)
	assert_eq(ProgressionManager.elias_chess_matches, 7)
	assert_eq(ProgressionManager.elias_chess_wins, 3)
	assert_eq(ProgressionManager.elias_age_bonus_years, 2)
	assert_true(ProgressionManager.collected_field_notes.has("note_bob"))
	assert_true(ProgressionManager.collected_dads_notes.has("dad_01"))
	assert_true(ProgressionManager.collected_tide_bottles.has("tide_01"))
	assert_eq(str(ProgressionManager.keepsakes_claimed.get("bucee", "")), "refactor_patch")
	assert_true(ProgressionManager.discovered_zones.has("mid_ring"))
	assert_true(ProgressionManager.fog_revealed_chunks.has("0,0"))
