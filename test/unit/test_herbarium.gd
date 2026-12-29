extends GutTest

const HERBARIUM_PANEL_SCENE: PackedScene = preload("res://ui/components/herbarium_panel.tscn")
const CLOCK_HUD_SCENE: PackedScene = preload("res://ui/components/clock_hud.tscn")

var _panel: HerbariumPanel = null


func before_each() -> void:
	SaveManager.reset_game_state()
	SettingsManager.reset_to_defaults(false)


func after_each() -> void:
	if is_instance_valid(_panel):
		_panel.queue_free()
		_panel = null
		await get_tree().process_frame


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


func test_all_five_tabs_exist_and_panel_respects_unlock_gating() -> void:
	_panel = HERBARIUM_PANEL_SCENE.instantiate() as HerbariumPanel
	add_child(_panel)
	await get_tree().process_frame

	assert_eq(HerbariumManager.TAB_ORDER.size(), 5)
	for tab_id in HerbariumManager.TAB_ORDER:
		assert_gt(HerbariumManager.get_entries_for_tab(tab_id).size(), 0, "Tab %s must have entries" % tab_id)

	# Locked: open() does nothing
	_panel.open()
	assert_false(_panel.is_open)
	assert_false(_panel.book_spread.visible)
	assert_eq(_panel.tabs_vbox.get_child_count(), 5, "All 5 side bookmark tabs must be built")

	# Unlock and open
	GameState.set_flag("herbarium_unlocked", true)
	_panel.open()
	assert_true(_panel.is_open)
	assert_true(_panel.book_spread.visible)
	_panel.close()
	assert_false(_panel.is_open)


func test_memory_unlock_emits_notification_once_and_shows_toast() -> void:
	_panel = HERBARIUM_PANEL_SCENE.instantiate() as HerbariumPanel
	add_child(_panel)
	await get_tree().process_frame

	GameState.set_flag("herbarium_unlocked", true)
	watch_signals(HerbariumManager)
	HerbariumManager.discover_entry("flora_dandelion", false)
	HerbariumManager.discover_entry("flora_shroom", false)
	HerbariumManager.discover_entry("flora_tree", false)
	assert_signal_not_emitted(HerbariumManager, "memory_unlocked")

	HerbariumManager.discover_entry("struct_mushroom_cottage", false)
	assert_signal_emitted_with_parameters(HerbariumManager, "memory_unlocked", ["mem_01"])
	assert_true(_panel.discovery_toast.visible)
	# Discovering another entry must not re-emit mem_01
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


func test_memory_chapter_claim_expands_inventory_slots_once() -> void:
	var base_slots: int = Inventory.get_slot_count()
	GameState.set_flag("herbarium_unlocked", true)
	HerbariumManager.discover_entry("flora_dandelion", true)
	HerbariumManager.discover_entry("flora_shroom", true)
	HerbariumManager.discover_entry("flora_tree", true)
	HerbariumManager.discover_entry("struct_mushroom_cottage", true)

	assert_true(HerbariumManager.is_memory_unlocked("mem_01"))
	assert_true(HerbariumManager.can_claim_memory("mem_01"))
	assert_true(HerbariumManager.claim_memory("mem_01"))
	assert_eq(Inventory.get_slot_count(), base_slots + 2, "Chapter 1 must grant +2 Inventory Slots")
	assert_false(HerbariumManager.claim_memory("mem_01"), "Cannot claim same chapter twice")


func test_herbarium_save_and_load_roundtrip() -> void:
	GameState.set_flag("herbarium_unlocked", true)
	HerbariumManager.discover_entry("mat_wood", true)
	HerbariumManager.mark_read("mat_wood")
	var saved: Dictionary = HerbariumManager.to_save_data()

	HerbariumManager.reset()
	assert_false(HerbariumManager.is_discovered("mat_wood"))

	HerbariumManager.from_save_data(saved)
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
