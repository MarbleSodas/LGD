extends GutTest

## Tests for West Stream & quarry ring generation, WorldPickup collectibles,
## WorldMapPanel fog of war & WaymarkHUD, InventoryPanel 6 Augment slots + Tea
## buffs (Winter 2x duration), Barnaby / Mouse Union, Bucee's Store 6-slot stock,
## and single-page Skein master flow resolving all 59 active dialogue IDs.

const PICKUP_SCENE: PackedScene = preload("res://scenes/entities/world_pickup.tscn")
const MAP_SCENE: PackedScene = preload("res://ui/components/world_map_panel.tscn")
const WAYMARK_SCENE: PackedScene = preload("res://ui/components/waymark_hud.tscn")
const INVENTORY_SCENE: PackedScene = preload("res://ui/components/inventory_panel.tscn")
const BARNABY_SCENE: PackedScene = preload("res://scenes/entities/npcs/barnaby.tscn")
const BUILD_MENU_SCENE: PackedScene = preload("res://ui/components/build_menu.tscn")
const HERBARIUM_SCENE: PackedScene = preload("res://ui/components/herbarium_panel.tscn")

const ALL_59_DIALOGUE_IDS: Array[String] = [
	# Arc 1 — Awakening & Glider (14)
	"intro_awakening",
	"glider_reveal",
	"glider_greeting",
	"glider_busy",
	"glider_q1_start",
	"glider_q1_complete",
	"glider_cottage_start",
	"glider_cottage_complete",
	"glider_q2_start",
	"glider_q2_complete",
	"glider_q3_start",
	"glider_q3_complete",
	"glider_q4_start",
	"glider_q4_complete",
	# Phase 2 — Bucee & Commerce (5)
	"bucee_intro",
	"bucee_greeting",
	"bucee_store_start",
	"bucee_store_complete",
	"bucee_car_sale_event",
	# Cottage Basement — The Tinkerer (10)
	"cottage_basement_note",
	"tinkerer_intro",
	"tinkerer_greeting",
	"tinkerer_kevin_reveal",
	"tinkerer_bob_unlocked",
	"tinkerer_stuart_unlocked",
	"tinkerer_hatch_day1_2",
	"tinkerer_hatch_day3_6",
	"tinkerer_hatch_day7_9",
	"tinkerer_hatch_day10",
	# Mid-Game Quests & Automation (12)
	"fabricator_start",
	"fabricator_complete",
	"out_beyond_start",
	"out_beyond_complete",
	"roots_deeper_start",
	"roots_deeper_complete",
	"plumbing_start",
	"plumbing_complete",
	"mycelial_start",
	"mycelial_complete",
	"lanterns_start",
	"lanterns_complete",
	# Elias & Playground (6)
	"parents_absence_note",
	"elias_arrival_cutscene",
	"elias_greeting_baby",
	"elias_greeting_kid",
	"elias_chess_intro",
	"glider_feeding_pause",
	# Calendar, Birthdays & Holidays (4)
	"resurrection_sunday_note",
	"glider_birthday",
	"bucee_birthday",
	"elias_birthday",
	# Optional Side Arcs (7)
	"dads_note_found",
	"missing_sunday_start",
	"missing_sunday_complete",
	"barnaby_intro",
	"barnaby_complete",
	"tide_bottle_found",
	"big_sister_prep_complete",
	# Ending (1)
	"dandeloon_ending",
]


func before_each() -> void:
	SaveManager.reset_game_state()
	if ProgressionManager:
		ProgressionManager.reset()
	WorldBounds.clear_stream_tiles()
	WorldBounds.set_playground_unlocked(false)


func after_each() -> void:
	WorldBounds.clear_stream_tiles()
	WorldBounds.set_playground_unlocked(false)
	SaveManager.reset_game_state()
	if ProgressionManager:
		ProgressionManager.reset()


func test_west_stream_water_adjacency_and_ring_spawns() -> void:
	var stream: Array[Vector2i] = ResourceRingGenerator.generate_west_stream()
	assert_gt(stream.size(), 50, "West Stream should generate many winding tiles")
	WorldBounds.set_stream_tiles(stream)
	var sample: Vector2i = stream[0]
	assert_true(WorldBounds.is_stream_tile(sample))
	assert_true(WorldBounds.is_adjacent_to_water(sample + Vector2i(1, 0)))

	var rings: Dictionary = ResourceRingGenerator.generate_rings(42)
	assert_true(rings.has("mossy_granite"))
	assert_true(rings.has("geode_node"))
	var mossy: Array = rings["mossy_granite"]
	var geodes: Array = rings["geode_node"]
	assert_gt(mossy.size(), 0)
	assert_gt(geodes.size(), 0)

	# Spot check zone classification: mossy_granite in Mid Ring, geode_node in Outer.
	assert_eq(WorldBounds.get_zone_for_tile(mossy[0] as Vector2i), "mid_ring")
	assert_eq(WorldBounds.get_zone_for_tile(geodes[0] as Vector2i), "outer_wilderness")


func test_world_pickups_collect_notes_stethoscope_and_tide_bottle() -> void:
	# Field note -> unlocks TAB_NOTES entry in Herbarium.
	var note_pickup: WorldPickup = PICKUP_SCENE.instantiate() as WorldPickup
	note_pickup.pickup_kind = "field_note"
	note_pickup.pickup_id = "note_bob"
	add_child_autofree(note_pickup)
	note_pickup.interact()
	assert_true(ProgressionManager.collected_field_notes.has("note_bob"))
	assert_true(HerbariumManager.is_discovered("note_bob"))

	# Dad's Note
	var dad_pickup: WorldPickup = PICKUP_SCENE.instantiate() as WorldPickup
	dad_pickup.pickup_kind = "dads_note"
	dad_pickup.pickup_id = "dad_note_1"
	add_child_autofree(dad_pickup)
	dad_pickup.interact()
	assert_true(ProgressionManager.collected_dads_notes.has("dad_note_1"))
	assert_true(HerbariumManager.is_discovered("note_dads_devlog"))

	# Stethoscope Charm
	var steth: WorldPickup = PICKUP_SCENE.instantiate() as WorldPickup
	steth.pickup_kind = "stethoscope"
	steth.pickup_id = "sunday_stethoscope"
	add_child_autofree(steth)
	steth.interact()
	assert_true(GameState.get_flag("stethoscope_found"))
	assert_gt(Inventory.count_item("stethoscope_charm"), 0)

	# Tide Bottle
	var bottle: WorldPickup = PICKUP_SCENE.instantiate() as WorldPickup
	bottle.pickup_kind = "tide_bottle"
	bottle.pickup_id = "tide_1"
	add_child_autofree(bottle)
	bottle.interact()
	assert_true(ProgressionManager.collected_tide_bottles.has("tide_1"))
	assert_true(HerbariumManager.is_discovered("note_tide_echoes"))


func test_world_map_fog_persistence_waymark_and_inventory_augments_winter_tea() -> void:
	var waymark: WaymarkHUD = WAYMARK_SCENE.instantiate() as WaymarkHUD
	add_child_autofree(waymark)
	var map_panel: WorldMapPanel = MAP_SCENE.instantiate() as WorldMapPanel
	add_child_autofree(map_panel)
	var inv_panel: Control = INVENTORY_SCENE.instantiate() as Control
	add_child_autofree(inv_panel)
	await get_tree().process_frame

	map_panel.reveal_around(Vector2(0.0, 0.0))
	assert_gt(ProgressionManager.fog_revealed_chunks.size(), 0)
	var saved_fog: Dictionary = ProgressionManager.to_save_data()
	ProgressionManager.reset()
	assert_eq(ProgressionManager.fog_revealed_chunks.size(), 0)
	ProgressionManager.from_save_data(saved_fog)
	assert_gt(ProgressionManager.fog_revealed_chunks.size(), 0)

	map_panel.set_waymark(Vector2(320.0, 0.0), "Quarry")
	assert_true(map_panel.custom_waymark_active)
	assert_true(waymark.is_waymark_active())
	map_panel.clear_waymark()
	assert_false(waymark.is_waymark_active())

	# ProgressionManager keeps 6 Augment slots (managed in TinkererWorkshopPanel),
	# while InventoryPanel omits AugmentsSection and shows a compact auto-hiding BuffBar.
	assert_eq(ProgressionManager.MAX_AUGMENT_SLOTS, 6)
	assert_null(inv_panel.get_node_or_null("Panel/MarginContainer/VBoxContainer/AugmentsSection"))
	assert_false(inv_panel.buff_bar.visible)

	# Tea buff duration: normal = 720 min, Winter = 2x (1440 min).
	TimeManager.unlock_time_system()
	TimeManager.set_day(1)
	assert_true(TimeManager.is_summer())
	assert_true(ProgressionManager.activate_tea_buff("dandelion_infusion_tea"))
	assert_true(inv_panel.buff_bar.visible)
	assert_true(inv_panel.active_buffs_label.text.contains("Infusion Tea"))
	assert_almost_eq(
		float(ProgressionManager.active_tea_buffs["dandelion_infusion_tea"]),
		ProgressionManager.TEA_BUFF_DURATION_MINUTES,
		0.1
	)
	assert_almost_eq(ProgressionManager.get_player_speed_multiplier(), 1.25, 0.001)

	# Jump into Winter (Day 19 is Winter 1? Verify exact season via loop).
	var winter_day: int = -1
	for d in range(1, TimeManager.DAYS_PER_YEAR + 1):
		if TimeManager.is_winter(d):
			winter_day = d
			break
	assert_gt(winter_day, 0)
	TimeManager.set_day(winter_day)
	assert_true(TimeManager.is_winter())
	assert_true(ProgressionManager.activate_tea_buff("dandelion_infusion_tea"))
	assert_almost_eq(
		float(ProgressionManager.active_tea_buffs["dandelion_infusion_tea"]),
		ProgressionManager.TEA_BUFF_DURATION_MINUTES * ProgressionManager.WINTER_TEA_MULTIPLIER,
		0.1
	)


func test_barnaby_mouse_union_cosmetics_and_rest_bonus() -> void:
	var barnaby: BarnabyNPC = BARNABY_SCENE.instantiate() as BarnabyNPC
	add_child_autofree(barnaby)
	await get_tree().process_frame

	assert_false(barnaby.is_started())
	GameState.set_flag("mouse_union_started", true)
	assert_true(barnaby.is_started())

	assert_almost_eq(ProgressionManager.get_helper_rest_multiplier(), 1.0, 0.001)
	QuestManager.unlock_quest("quest_mouse_union")
	QuestManager.activate_quest("quest_mouse_union")
	GameState.set_flag("mouse_union_complete", true)
	barnaby._sync_presence()
	assert_true(ProgressionManager.mouse_union_rest_bonus)
	assert_almost_eq(ProgressionManager.get_helper_rest_multiplier(), 1.25, 0.001)

	assert_eq(barnaby.get_cosmetic_mode(), "none")
	assert_eq(barnaby.cycle_cosmetic_mode(), "hat")
	assert_eq(barnaby.cycle_cosmetic_mode(), "scarf")
	assert_eq(barnaby.cycle_cosmetic_mode(), "none")


func test_bucees_store_6_slot_stock_holiday_and_post_car_sale_bicycle() -> void:
	TimeManager.unlock_time_system()

	# Find Christmas Day (Winter 25) and a normal day.
	var holiday_day: int = -1
	var normal_day: int = 1
	for d in range(1, TimeManager.DAYS_PER_YEAR + 1):
		if TimeManager.is_holiday(d):
			holiday_day = d
			break
	assert_gt(holiday_day, 0)

	var stock_a: Array[Dictionary] = BuceesStore.build_daily_stock("world_alpha", normal_day)
	var stock_b: Array[Dictionary] = BuceesStore.build_daily_stock("world_alpha", normal_day)
	assert_eq(stock_a.size(), 6)
	assert_eq(stock_a, stock_b, "Daily stock must be deterministic for same world_id + day")

	var holiday_stock: Array[Dictionary] = BuceesStore.build_daily_stock("world_alpha", holiday_day)
	assert_eq(holiday_stock.size(), 6)
	assert_eq(str(holiday_stock[4].get("category", "")), "Holiday")

	GameState.set_flag("bucee_car_sold", true)
	var bike_stock: Array[Dictionary] = BuceesStore.build_daily_stock("world_alpha", normal_day)
	assert_eq(str(bike_stock[5].get("item_id", "")), "bicycle")


func test_master_skein_flow_resolves_all_59_dialogue_ids() -> void:
	assert_true(SkeinManager.is_loaded())
	assert_true(SkeinManager.has_flow("lgd_master_script"))
	assert_false(SkeinManager.has_flow("lgd_arc_overview"))
	assert_true(SkeinManager.has_flow("cottage_basement_note"))
	assert_eq(ALL_59_DIALOGUE_IDS.size(), 59)

	var missing: Array[String] = []
	var failed_stories: Array[String] = []
	for dlg_id in ALL_59_DIALOGUE_IDS:
		if not SkeinManager.has_flow(dlg_id):
			missing.append(dlg_id)
			continue
		var story: SkeinStory = SkeinManager.create_story(dlg_id)
		if story == null:
			failed_stories.append(dlg_id)
	assert_eq(missing, [], "All 59 dialogue IDs must resolve via SkeinManager.has_flow")
	assert_eq(failed_stories, [], "All 59 dialogue IDs must instantiate via create_story")


func test_build_menu_decor_category_and_save_load_herbarium_tabs() -> void:
	var build_menu: Control = BUILD_MENU_SCENE.instantiate() as Control
	add_child_autofree(build_menu)
	var herbarium: HerbariumPanel = HERBARIUM_SCENE.instantiate() as HerbariumPanel
	add_child_autofree(herbarium)
	await get_tree().process_frame

	# Unlock DECOR items directly and confirm category exists with no duplicates.
	Registries.unlock_item("mushroom_stool")
	Registries.unlock_item("wooden_fence")
	Registries.unlock_item("mushroom_stool")
	await get_tree().process_frame

	assert_true(build_menu._category_nodes.has(BuildableItem.BuildableType.DECOR))
	var decor_cat: Node = build_menu._category_nodes[BuildableItem.BuildableType.DECOR]
	var slot_ids: Array[String] = []
	for slot in decor_cat.items_container.get_children():
		var bi: BuildableItem = slot.get("buildable_item") as BuildableItem
		if bi != null:
			slot_ids.append(bi.id)
	assert_has(slot_ids, "mushroom_stool")
	assert_has(slot_ids, "wooden_fence")
	assert_eq(slot_ids.size(), 2, "Duplicate unlock must not duplicate BuildMenu slots")

	# Simulate loading a save dictionary matching the user's real progress flags.
	var mock_save_registries: Dictionary = {
		"unlocked_items": ["dandelion", "mushroom_stool", "wooden_fence"],
		"unlocked_recipes": [],
	}
	GameState.set_flag("bucees_store_built", true)
	GameState.set_flag("bucee_car_sold", true)
	GameState.set_flag("herbarium_unlocked", true)
	GameState.set_flag("time_system_unlocked", true)
	Registries.from_save_data(mock_save_registries)
	await get_tree().process_frame

	assert_true(build_menu._category_nodes.has(BuildableItem.BuildableType.DECOR))
	var reloaded_decor_cat: Node = build_menu._category_nodes[BuildableItem.BuildableType.DECOR]
	assert_gte(reloaded_decor_cat.items_container.get_child_count(), 2)

	# Open Herbarium and cycle across all 3 tabs cleanly (Memories is empty).
	herbarium.open()
	assert_true(herbarium.is_open)
	herbarium.select_tab(HerbariumManager.TAB_NOTES, false)
	herbarium.select_tab(HerbariumManager.TAB_PEOPLE, false)
	herbarium.select_tab(HerbariumManager.TAB_MEMORIES, false)
	await get_tree().process_frame
	assert_eq(HerbariumManager.get_entries_for_tab(HerbariumManager.TAB_MEMORIES).size(), 0)
	assert_gt(herbarium.entry_list_vbox.get_child_count(), 0)
	var mem_empty_lbl: Label = herbarium.entry_list_vbox.get_child(0) as Label
	assert_not_null(mem_empty_lbl)
	assert_string_contains(mem_empty_lbl.text, "No memories yet.")
	herbarium.close()
