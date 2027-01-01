extends GutTest

const HERBARIUM_PANEL_SCENE: PackedScene = preload("res://ui/components/herbarium_panel.tscn")
const CLOCK_HUD_SCENE: PackedScene = preload("res://ui/components/clock_hud.tscn")
const INVENTORY_PANEL_SCENE: PackedScene = preload("res://ui/components/inventory_panel.tscn")

var _panel: HerbariumPanel = null


func before_each() -> void:
	SaveManager.reset_game_state()
	SettingsManager.reset_to_defaults(false)


func after_each() -> void:
	if is_instance_valid(_panel):
		_panel.queue_free()
		_panel = null
		await get_tree().process_frame
	HerbariumManager._build_catalog()
	HerbariumManager.apply_skein_overlays()
	HerbariumManager.reset()


func _register_mock_memory(mem_id: String = "mock_mem_01") -> void:
	HerbariumManager._entries[mem_id] = {
		"id": mem_id,
		"tab": HerbariumManager.TAB_MEMORIES,
		"title": "Mock Pressed Memory",
		"subtitle": "Test Memory",
		"description": "Temporary test memory entry.",
		"hint": "Discover test items.",
		"source": "Test",
		"required_entries": [
			"flora_dandelion",
			"flora_shroom",
			"flora_tree",
			"struct_mushroom_cottage",
		],
		"required_flags": [],
		"reward_slots": 2,
		"reward_label": "+2 Inventory Slots",
		"links": [],
	}
	var tab_list: Array = HerbariumManager._tab_entries.get(HerbariumManager.TAB_MEMORIES, [])
	if not tab_list.has(mem_id):
		tab_list.append(mem_id)
		HerbariumManager._tab_entries[HerbariumManager.TAB_MEMORIES] = tab_list


func test_keybinds_assign_j_to_herbarium_and_quest_tracker_removed() -> void:
	assert_eq(SettingsManager.get_action_keycode(&"toggle_herbarium"), KEY_J)
	assert_true(InputMap.has_action(&"toggle_herbarium"))
	assert_false(InputMap.has_action(&"toggle_quest_tracker"))


func test_herbarium_starts_locked_and_unlocks_via_flag_with_retroactive_sync() -> void:
	assert_false(HerbariumManager.is_unlocked())
	Inventory.add_item(Registries.get_item("dandelion_tuft"), 5)
	Inventory.add_item(Registries.get_item("shroom"), 2)

	watch_signals(HerbariumManager)
	GameState.set_flag("herbarium_unlocked", true)
	assert_true(HerbariumManager.is_unlocked())
	assert_signal_emitted(HerbariumManager, "herbarium_unlocked")
	assert_true(HerbariumManager.is_discovered("mat_dandelion_tuft"))
	assert_true(HerbariumManager.is_discovered("flora_dandelion"))
	assert_true(HerbariumManager.is_discovered("mat_shroom"))
	assert_true(HerbariumManager.is_discovered("flora_shroom"))


func test_all_three_tabs_exist_and_panel_respects_unlock_gating() -> void:
	_panel = HERBARIUM_PANEL_SCENE.instantiate() as HerbariumPanel
	add_child(_panel)
	await get_tree().process_frame

	assert_eq(HerbariumManager.TAB_ORDER.size(), 3)
	assert_eq(HerbariumManager.TAB_ORDER, [
		HerbariumManager.TAB_NOTES,
		HerbariumManager.TAB_PEOPLE,
		HerbariumManager.TAB_MEMORIES,
	])
	assert_eq(HerbariumManager.get_entries_for_tab(HerbariumManager.TAB_NOTES).size(), 7)
	assert_gt(HerbariumManager.get_entries_for_tab(HerbariumManager.TAB_PEOPLE).size(), 0)
	assert_eq(HerbariumManager.get_entries_for_tab(HerbariumManager.TAB_MEMORIES).size(), 0)

	# Locked: open() does nothing
	_panel.open()
	assert_false(_panel.is_open)
	assert_false(_panel.book_spread.visible)
	assert_eq(_panel.tabs_vbox.get_child_count(), 3, "All 3 side bookmark tabs must be built")

	# Unlock and open; verify empty Memories tab renders cleanly.
	GameState.set_flag("herbarium_unlocked", true)
	_panel.open()
	assert_true(_panel.is_open)
	assert_true(_panel.book_spread.visible)
	_panel.select_tab(HerbariumManager.TAB_MEMORIES, false)
	await get_tree().process_frame
	assert_gt(_panel.entry_list_vbox.get_child_count(), 0)
	var mem_empty_lbl: Label = _panel.entry_list_vbox.get_child(0) as Label
	assert_not_null(mem_empty_lbl)
	assert_string_contains(mem_empty_lbl.text, "No memories yet.")
	_panel.close()
	assert_false(_panel.is_open)


func test_memory_unlock_emits_notification_once_and_shows_toast() -> void:
	_register_mock_memory("mock_mem_01")
	_panel = HERBARIUM_PANEL_SCENE.instantiate() as HerbariumPanel
	add_child(_panel)
	await get_tree().process_frame

	GameState.set_flag("herbarium_unlocked", true)
	watch_signals(HerbariumManager)
	HerbariumManager.discover_entry("flora_dandelion", false)
	HerbariumManager.discover_entry("flora_shroom", false)
	HerbariumManager.discover_entry("flora_tree", false)
	assert_signal_not_emitted(HerbariumManager, "entry_discovered")
	assert_signal_not_emitted(HerbariumManager, "memory_unlocked")

	HerbariumManager.discover_entry("struct_mushroom_cottage", false)
	assert_signal_emitted_with_parameters(HerbariumManager, "memory_unlocked", ["mock_mem_01"])
	assert_true(_panel.discovery_toast.visible)
	# Discovering another entry must not re-emit mock_mem_01
	HerbariumManager.discover_entry("mat_wood", false)
	assert_eq(get_signal_emit_count(HerbariumManager, "memory_unlocked"), 1)


func test_discovery_toast_stacks_below_visible_clock_hud_without_overlap() -> void:
	var hud: ClockHUD = CLOCK_HUD_SCENE.instantiate() as ClockHUD
	add_child_autofree(hud)
	_panel = HERBARIUM_PANEL_SCENE.instantiate() as HerbariumPanel
	add_child(_panel)
	await get_tree().process_frame

	# Before time unlocks, ClockHUD is hidden and DiscoveryToast sits near the top-right.
	assert_false(hud.visible)
	_panel.update_toast_position()
	assert_eq(_panel.discovery_toast.offset_top, HerbariumPanel.DEFAULT_TOAST_TOP_OFFSET)

	# Once time unlocks, ClockHUD is visible and DiscoveryToast shifts strictly below ClockPanel.
	TimeManager.unlock_time_system()
	hud.toast_panel.visible = false
	await get_tree().process_frame
	assert_true(hud.visible)
	var clock_bottom: float = hud.offset_top + maxf(
		hud.clock_panel.size.y,
		hud.clock_panel.get_combined_minimum_size().y
	)
	assert_gt(_panel.discovery_toast.offset_top, clock_bottom)

	# When ClockHUD also shows an event toast, DiscoveryToast shifts below both panels.
	var top_with_clock_only: float = _panel.discovery_toast.offset_top
	hud.show_event_toast("★ Festival", "Celebration in the meadow!")
	await get_tree().process_frame
	assert_true(hud.toast_panel.visible)
	assert_gt(_panel.discovery_toast.offset_top, top_with_clock_only)


func test_inventory_panel_stacks_below_clock_hud_and_toast_avoids_overlap() -> void:
	var hud: ClockHUD = CLOCK_HUD_SCENE.instantiate() as ClockHUD
	add_child_autofree(hud)
	var inv_panel: Control = INVENTORY_PANEL_SCENE.instantiate() as Control
	add_child_autofree(inv_panel)
	_panel = HERBARIUM_PANEL_SCENE.instantiate() as HerbariumPanel
	add_child(_panel)
	await get_tree().process_frame

	# Before time unlocks, ClockHUD is hidden and InventoryPanel uses its default top offset.
	assert_false(hud.visible)
	inv_panel.update_layout_position()
	assert_eq(inv_panel.panel.offset_top, inv_panel.DEFAULT_TOP_OFFSET)

	# Once time unlocks, InventoryPanel positions strictly below ClockPanel.
	TimeManager.unlock_time_system()
	hud.toast_panel.visible = false
	await get_tree().process_frame
	assert_true(hud.visible)
	var clock_bottom: float = hud.offset_top + maxf(
		hud.clock_panel.size.y,
		hud.clock_panel.get_combined_minimum_size().y
	)
	assert_gt(inv_panel.panel.offset_top, clock_bottom)

	# When ClockHUD displays an event toast, InventoryPanel shifts further below it.
	var top_with_clock_only: float = inv_panel.panel.offset_top
	hud.show_event_toast("★ Festival", "Celebration in the meadow!")
	await get_tree().process_frame
	assert_true(hud.toast_panel.visible)
	assert_gt(inv_panel.panel.offset_top, top_with_clock_only)

	# Opening InventoryPanel shifts DiscoveryToast horizontally to the left so they never overlap.
	inv_panel.open()
	await get_tree().process_frame
	assert_lt(_panel.discovery_toast.offset_right, inv_panel.get_open_left_offset())

	# Closing InventoryPanel restores DiscoveryToast to the top-right edge.
	inv_panel.close()
	await get_tree().process_frame
	assert_eq(_panel.discovery_toast.offset_right, HerbariumPanel.DEFAULT_TOAST_RIGHT_OFFSET)


func test_memory_chapter_claim_expands_inventory_slots_once() -> void:
	_register_mock_memory("mock_mem_01")
	var base_slots: int = Inventory.get_slot_count()
	GameState.set_flag("herbarium_unlocked", true)
	HerbariumManager.discover_entry("flora_dandelion", true)
	HerbariumManager.discover_entry("flora_shroom", true)
	HerbariumManager.discover_entry("flora_tree", true)
	HerbariumManager.discover_entry("struct_mushroom_cottage", true)

	assert_true(HerbariumManager.is_memory_unlocked("mock_mem_01"))
	assert_true(HerbariumManager.can_claim_memory("mock_mem_01"))
	assert_true(HerbariumManager.claim_memory("mock_mem_01"))
	assert_eq(Inventory.get_slot_count(), base_slots + 2, "Mock memory must grant +2 Inventory Slots")
	assert_false(HerbariumManager.claim_memory("mock_mem_01"), "Cannot claim same chapter twice")


func test_herbarium_save_and_load_roundtrip() -> void:
	GameState.set_flag("herbarium_unlocked", true)
	HerbariumManager.discover_entry("npc_glider", true)
	assert_true(HerbariumManager.is_unread("npc_glider"))
	HerbariumManager.mark_read("npc_glider")
	HerbariumManager.discover_entry("mat_wood", true)
	var saved: Dictionary = HerbariumManager.to_save_data()

	HerbariumManager.reset()
	assert_false(HerbariumManager.is_discovered("npc_glider"))
	assert_false(HerbariumManager.is_discovered("mat_wood"))

	HerbariumManager.from_save_data(saved)
	assert_true(HerbariumManager.is_discovered("npc_glider"))
	assert_false(HerbariumManager.is_unread("npc_glider"))
	assert_true(HerbariumManager.is_discovered("mat_wood"))
	assert_false(HerbariumManager.is_unread("mat_wood"))


func test_glider_busy_skein_one_time_event_and_tier3_auto_skip() -> void:
	# With no event flags set, Tier 2 and Tier 3 auto-skip straight to default GLIDER_BUSY_01.
	var story0: SkeinStory = SkeinManager.create_story("glider_busy")
	var beat0: Dictionary = story0.start()
	assert_eq(String(beat0.get("kind", "")), "line")
	assert_eq(String(beat0.get("lineId", "")), "GLIDER_BUSY_01")

	# When Elias arrives on first Hallow's Eve, Tier 2 fires once and sets seen flag.
	GameState.set_flag("elias_arrived", true)
	var story1: SkeinStory = SkeinManager.create_story("glider_busy")
	var beat1: Dictionary = story1.start()
	assert_eq(String(beat1.get("kind", "")), "line")
	assert_eq(String(beat1.get("lineId", "")), "GLIDER_BUSY_ELIAS")
	SkeinManager.sync_flags_to_game_state()
	assert_true(GameState.get_flag("seen_glider_elias_arrived"))

	# Next chat skips seen Tier 2 and presents Tier 3 curiosity choice ("Do you think Elias likes the meadow?" + "Just checking in").
	var story2: SkeinStory = SkeinManager.create_story("glider_busy")
	var beat2: Dictionary = story2.start()
	assert_eq(String(beat2.get("kind", "")), "choice")
	assert_gte((beat2.get("choices", []) as Array).size(), 2)


func test_tinkerer_name_stays_hidden_until_revealed_and_schedules_match_gdd() -> void:
	var tinkerer_entry: Dictionary = HerbariumManager.get_entry("npc_kevin")
	assert_eq(HerbariumManager.get_entry_title(tinkerer_entry), "The Tinkerer")
	GameState.set_flag("tinkerer_name_revealed", true)
	assert_eq(HerbariumManager.get_entry_title(tinkerer_entry), "Kevin")

	var glider_sched: String = HerbariumManager.get_live_schedule_text("npc_glider")
	assert_string_contains(glider_sched, "6:00 AM – 6:00 PM")
	var bucee_pre: String = HerbariumManager.get_live_schedule_text("npc_bucee")
	assert_string_contains(bucee_pre, "2:00 PM – 6:00 PM")
	assert_string_contains(bucee_pre, "Spring 17")
	GameState.set_flag("bucee_car_sold", true)
	var bucee_post: String = HerbariumManager.get_live_schedule_text("npc_bucee")
	assert_string_contains(bucee_post, "3:00 PM – 6:00 PM")
