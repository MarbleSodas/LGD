extends GutTest

## Integration tests for SkeinManager, DialogueManager/DialogueBox Skein routing,
## reversible .tres overlays, TranslationServer UI bindings, Flags/Command sync,
## reload safety, and SaveManager v2 backward compatibility.

const DIALOGUE_BOX_SCENE: PackedScene = preload("res://ui/components/dialogue_box.tscn")


func before_each() -> void:
	SaveManager.reset_game_state()
	if not SkeinManager.is_loaded():
		SkeinManager.load_export(SkeinManager.DEFAULT_EXPORT_PATH)


func after_each() -> void:
	if DialogueManager.is_active():
		DialogueManager.close_dialogue()
	DialogueManager.dialogue_box = null
	# Restore canonical export after any test that loaded a synthetic dict
	SkeinManager.load_export(SkeinManager.DEFAULT_EXPORT_PATH)
	SaveManager.reset_game_state()


func test_default_export_loads_all_bootstrapped_flows_and_entities() -> void:
	assert_true(SkeinManager.is_loaded(), "Default lgd.game.json should load on startup")
	assert_true(SkeinManager.has_flow("intro_awakening"))
	assert_true(SkeinManager.has_flow("glider_reveal"))
	assert_true(SkeinManager.has_flow("glider_q1_start"))
	assert_true(SkeinManager.has_flow("glider_q4_complete"))
	assert_eq(SkeinManager.get_ui_text("UI_START_PLAY", "fallback"), "Play")
	assert_eq(tr("UI_START_PLAY"), "Play")
	assert_eq(SkeinManager.get_ui_text("UI_NONEXISTENT_KEY", "Fallback Text"), "Fallback Text")


func test_autoload_order_puts_skein_manager_first() -> void:
	var root: Window = get_tree().root
	var skein_idx: int = root.get_node("SkeinManager").get_index()
	var reg_idx: int = root.get_node("Registries").get_index()
	var gs_idx: int = root.get_node("GameState").get_index()
	var save_idx: int = root.get_node("SaveManager").get_index()
	assert_lt(skein_idx, reg_idx, "SkeinManager must load before Registries")
	assert_lt(skein_idx, gs_idx, "SkeinManager must load before GameState")
	assert_lt(skein_idx, save_idx, "SkeinManager must load before SaveManager")


func test_entity_overlays_update_on_reload_and_restore_cleanly() -> void:
	var item: InventoryItem = Registries.get_item("shroom")
	var buildable: BuildableItem = Registries.get_buildable("cozy_cottage")
	var quest: QuestResource = QuestManager.get_quest("quest_getting_started")
	assert_not_null(item)
	assert_not_null(buildable)
	assert_not_null(quest)
	var orig_item_name: String = item.display_name
	var orig_buildable_name: String = buildable.display_name
	var orig_quest_title: String = quest.title

	var modified: Dictionary = SkeinManager.database.data.duplicate(true)
	modified["entities"]["Item_shroom"]["values"]["display_name"] = "Meadow Cap"
	modified["entities"]["Buildable_cozy_cottage"]["values"]["display_name"] = "Snug Cabin"
	modified["entities"]["Quest_quest_getting_started"]["values"]["title"] = "First Sprouts"
	modified["entities"]["Tip_build_menu_hotbar_assign"]["values"]["body"] = "Updated hotbar tip!"
	modified["entities"]["UI_START_PLAY"]["values"]["text"] = "Begin"

	var lbl: Label = Label.new()
	lbl.text = "Play"
	add_child_autofree(lbl)
	SkeinManager.bind_text(lbl, "UI_START_PLAY", "Play")
	assert_eq(lbl.text, "Play")

	assert_true(SkeinManager.load_export_from_dict(modified, "<test_overlay>"))
	assert_eq(item.display_name, "Meadow Cap", "Item overlay must reflect updated Skein export")
	assert_eq(buildable.display_name, "Snug Cabin", "Buildable overlay must reflect updated Skein export")
	assert_eq(quest.title, "First Sprouts", "Quest overlay must reflect updated Skein export")
	assert_eq(SkeinManager.get_tip("build_menu_hotbar_assign")["body"], "Updated hotbar tip!", "Tip must reflect updated Skein export")
	assert_eq(lbl.text, "Begin", "Bound UI label must refresh automatically on reload")
	assert_eq(tr("UI_START_PLAY"), "Begin", "TranslationServer must reflect updated UIString")

	SkeinManager.restore_original_overlays()
	assert_eq(item.display_name, orig_item_name, "restore_original_overlays must revert item text")
	assert_eq(buildable.display_name, orig_buildable_name, "restore_original_overlays must revert buildable text")
	assert_eq(quest.title, orig_quest_title, "restore_original_overlays must revert quest text")


func test_real_dialogue_box_runs_skein_flow_and_emits_line_started_sync() -> void:
	var box: Control = DIALOGUE_BOX_SCENE.instantiate()
	add_child_autofree(box)
	await get_tree().process_frame
	DialogueManager.register_dialogue_box(box)

	var seen_indices: Array[int] = []
	var on_line: Callable = func(idx: int) -> void: seen_indices.append(idx)
	DialogueManager.line_started.connect(on_line)

	var intro_res: DialogueResource = load("res://resources/dialogues/intro_awakening.tres")
	DialogueManager.start_dialogue(intro_res)

	assert_true(DialogueManager.is_active())
	assert_true(DialogueManager.has_shown("intro_awakening"))
	assert_eq(seen_indices, [0], "line_started(0) must emit synchronously on start_dialogue")

	# Advance through line 0 -> line 1 (skip typing then advance)
	box.advance()
	box.advance()
	assert_eq(seen_indices, [0, 1], "line_started(1) must emit on second beat (preserves world.gd intro fade)")

	# Reload must be refused while dialogue is active
	assert_false(SkeinManager.reload(), "SkeinManager.reload() must be refused while dialogue is active")

	DialogueManager.line_started.disconnect(on_line)
	DialogueManager.close_dialogue()
	assert_false(DialogueManager.is_active())


func test_skein_choices_flags_and_commands_integration() -> void:
	var box: Control = DIALOGUE_BOX_SCENE.instantiate()
	add_child_autofree(box)
	await get_tree().process_frame
	DialogueManager.register_dialogue_box(box)

	var custom_export: Dictionary = {
		"format": "skein.export",
		"version": 5,
		"project": {"id": "p1", "name": "Test"},
		"templates": {
			"Character": {"id": "t1", "name": "Character", "properties": {"speaker_label": {"type": "text", "default": ""}}},
		},
		"entities": {
			"Glider": {"id": "e1", "name": "Glider", "template": "Character", "values": {"speaker_label": "Glider"}},
		},
		"state": {
			"variables": {
				"Flags.test_choice_flag": {"type": "boolean", "default": false},
				"Command.StartQuest": {"type": "text", "default": ""},
				"Command.CompleteQuest": {"type": "text", "default": ""},
			},
			"relationships": {},
			"time": {"phases": ["Day"], "labels": ["Day"], "start": {"day": 1, "phase": "Day"}},
			"rules": [],
		},
		"flows": {
			"f_choice": {
				"id": "f_choice",
				"name": "choice_test",
				"start": ["n1"],
				"nodes": {
					"n1": {
						"id": "n1",
						"type": "dialogue",
						"speaker": "Glider",
						"text": "Pick a path.",
						"next": ["n2", "n3"],
					},
					"n2": {
						"id": "n2",
						"type": "dialogue",
						"speaker": "Glider",
						"text": "You picked A!",
						"menuText": "Option A",
						"effects": {
							"do": [
								{"set": {"get": "var", "var": "Flags.test_choice_flag"}, "op": "=", "value": {"lit": true}},
								{"set": {"get": "var", "var": "Command.StartQuest"}, "op": "=", "value": {"lit": "quest_getting_started"}},
							]
						},
						"next": [],
					},
					"n3": {
						"id": "n3",
						"type": "dialogue",
						"speaker": "Glider",
						"text": "You picked B!",
						"menuText": "Option B",
						"next": [],
					},
				},
			},
		},
	}

	assert_true(SkeinManager.load_export_from_dict(custom_export, "<choice_test>"))
	QuestManager.unlock_quest("quest_getting_started")

	assert_true(DialogueManager.start_skein_flow("choice_test"))
	# Skip typing so choice buttons render, verify 2 buttons, then press button 0
	box.advance()
	assert_true(box.choice_list.visible, "Skein choice list must become visible after typing finishes")
	assert_eq(box.choice_list.get_child_count(), 2, "Skein choice list must render both choices")
	var first_choice_btn: Button = box.choice_list.get_child(0) as Button
	first_choice_btn.pressed.emit()
	await get_tree().process_frame

	assert_true(GameState.get_flag("test_choice_flag"), "Skein Flags.* mutation must mirror to GameState")
	assert_true(QuestManager.is_quest_active("quest_getting_started"), "Command.StartQuest must activate quest")

	var saved: Dictionary = SkeinManager.to_save_data()
	var changes: Dictionary = saved.get("changes", {})
	assert_false(changes.has("var:Command.StartQuest"), "Command.* variables must never persist in save data")
	assert_true(changes.get("var:Flags.test_choice_flag", false), "Flags.* must persist in save data")

	# Verify Command.CompleteQuest completes an eligible active quest and does not persist
	Inventory.add_item(Registries.get_item("dandelion_tuft"), 10)
	SkeinManager.world.set_var("Command.CompleteQuest", "quest_getting_started")
	DialogueManager._execute_skein_commands(SkeinManager.consume_commands())
	assert_true(QuestManager.is_quest_completed("quest_getting_started"))
	assert_eq(Inventory.count_item("dandelion_tuft"), 0)
	assert_false(SkeinManager.to_save_data().get("changes", {}).has("var:Command.CompleteQuest"))


func test_malformed_and_missing_export_preserve_previous_good_state() -> void:
	assert_true(SkeinManager.is_loaded())
	var prev_path: String = SkeinManager.export_path
	assert_false(SkeinManager.load_export("res://resources/narrative/does_not_exist.game.json"))
	assert_eq(SkeinManager.export_path, prev_path, "Failed load_export must not overwrite export_path")
	assert_true(SkeinManager.is_loaded(), "Failed load_export must preserve previous good database")
	assert_false(SkeinManager.reload("res://resources/narrative/does_not_exist.game.json"))
	assert_true(SkeinManager.is_loaded(), "Failed reload must preserve previous good database")
	assert_eq(tr("UI_START_PLAY"), "Play", "Translations must survive a failed reload")
	assert_false(SkeinManager.load_export_from_dict({
		"format": "skein.export",
		"version": 5,
		"templates": {},
		"entities": {},
		"state": {"time": {"phases": ["Day"]}},
		"flows": {"bad": "not_a_dict"},
	}, "<malformed_flow>"))
	assert_false(SkeinManager.load_export_from_dict({
		"format": "skein.export",
		"version": 5,
		"templates": {},
		"entities": {},
		"state": {"time": {"phases": ["Day"]}},
		"flows": {"f1": {"id": "f1", "name": "f1", "start": ["n1"], "nodes": {"n1": "not_a_dict"}}},
	}, "<malformed_node>"))
	assert_true(SkeinManager.is_loaded(), "Malformed nested exports must be rejected cleanly")


func test_legacy_v2_save_seeds_flags_and_roundtrips_skein_state() -> void:
	var legacy_save: Dictionary = {
		"version": 2,
		"story_flags": {"glider_intro_gift_given": true},
		"dialogue": {"glider_reveal": true},
		"inventory": Inventory.to_save_data(),
		"registries": Registries.to_save_data(),
		"quests": QuestManager.to_save_data(),
	}
	SaveManager._apply_save_data(legacy_save)
	assert_true(GameState.get_flag("glider_intro_gift_given"))
	assert_true(DialogueManager.has_shown("glider_reveal"))
	assert_true(
		SkeinManager.world.get_var("Flags.glider_intro_gift_given"),
		"Legacy pre-Skein save must seed Flags.* in SkeinWorld from story_flags"
	)

	# Round-trip save with Skein state
	SkeinManager.world.count_visit("test_node_visit")
	var saved_skein: Dictionary = SkeinManager.to_save_data()
	SkeinManager.reset_runtime_state()
	assert_eq(SkeinManager.world.read({"get": "visit", "node": "test_node_visit"}), 0)
	SkeinManager.from_save_data(saved_skein)
	assert_eq(SkeinManager.world.read({"get": "visit", "node": "test_node_visit"}), 1)


func test_non_en_locale_still_resolves_skein_translation() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("fr_FR")
	assert_eq(SkeinManager.get_ui_text("UI_START_PLAY", "fallback"), "Play")
	TranslationServer.set_locale(prev_locale)


func test_master_script_routes_active_sections_without_arc_overview() -> void:
	assert_true(SkeinManager.has_flow("lgd_master_script"), "Master script flow must exist")
	assert_false(SkeinManager.has_flow("lgd_arc_overview"), "Unused lgd_arc_overview must be removed")
	assert_false(SkeinManager.has_flow("glider_q1_wait"))
	assert_false(SkeinManager.has_flow("glider_q2_wait"))
	assert_false(SkeinManager.has_flow("glider_q3_wait"))
	assert_false(SkeinManager.has_flow("glider_q4_wait"))
	assert_false(SkeinManager.has_flow("glider_cottage_wait"))

	# Verify active sections route cleanly inside lgd_master_script.
	GameState.set_flag("elias_arrived", true)
	for section_id in ["glider_reveal", "glider_cottage_complete", "glider_busy"]:
		assert_true(SkeinManager.has_flow(section_id), "Section %s must resolve" % section_id)
		var story: SkeinStory = SkeinManager.create_story(section_id)
		assert_not_null(story, "Section %s must create a story" % section_id)
		var beat: Dictionary = story.start()
		var steps: int = 0
		while String(beat.get("kind", "")) != "end" and steps < 40:
			assert_ne(String(beat.get("kind", "")), "error", "Section %s must not error" % section_id)
			beat = story.choose(0)
			steps += 1
		assert_eq(String(beat.get("kind", "")), "end", "Section %s must reach end cleanly" % section_id)

	SkeinManager.sync_flags_to_game_state()
	assert_true(
		GameState.get_flag("seen_glider_elias_arrived"),
		"Playing glider_busy with elias_arrived must set seen_glider_elias_arrived"
	)


func test_journal_and_calendar_event_overlays_load_and_update_on_reload() -> void:
	assert_true(SkeinManager.is_loaded())
	assert_true(SkeinManager.has_flow("bucee_intro"), "Bucee intro flow must be exported")
	assert_true(SkeinManager.has_flow("bucee_store_start"), "Bucee store start flow must be exported")

	var orig_entry: Dictionary = HerbariumManager.get_entry("npc_glider")
	assert_false(orig_entry.is_empty())
	assert_false(SkeinManager.get_journal_entry_values("npc_glider").is_empty())
	assert_false(SkeinManager.get_calendar_event_values("glider_birthday").is_empty())

	var modified: Dictionary = SkeinManager.database.data.duplicate(true)
	modified["entities"]["Journal_npc_glider"]["values"]["description"] = "Skein-edited Glider profile note."
	modified["entities"]["Event_glider_birthday"]["values"]["title"] = "Glider's Special Day"

	assert_true(SkeinManager.load_export_from_dict(modified, "<test_journal_calendar_overlay>"))
	assert_eq(
		HerbariumManager.get_entry_description(HerbariumManager.get_entry("npc_glider")),
		"Skein-edited Glider profile note.",
		"Herbarium journal entry description must update live on Skein reload"
	)
	var events_day1: Array[Dictionary] = TimeManager.get_events_for_day(1)
	var found_birthday: bool = false
	for ev in events_day1:
		if str(ev.get("id", "")) == "glider_birthday":
			assert_eq(str(ev.get("title", "")), "Glider's Special Day")
			found_birthday = true
	assert_true(found_birthday, "CalendarEvent overlay must apply to TimeManager events")


func test_arc1_quest_chains_flow_directly_in_skein() -> void:
	var box: Control = DIALOGUE_BOX_SCENE.instantiate()
	add_child_autofree(box)
	await get_tree().process_frame
	DialogueManager.register_dialogue_box(box)

	# 1. glider_reveal chains through Command.StartQuest("quest_getting_started") into glider_q1_start.
	var reveal_res: DialogueResource = load("res://resources/dialogues/glider_reveal.tres")
	DialogueManager.start_dialogue(reveal_res)
	assert_true(DialogueManager.is_active())
	var steps: int = 0
	while DialogueManager.is_active() and steps < 30:
		box.advance()
		steps += 1
	assert_false(DialogueManager.is_active(), "glider_reveal -> glider_q1_start chain must finish cleanly")
	assert_true(
		QuestManager.is_quest_active("quest_getting_started"),
		"Skein instruction node must unlock and activate quest_getting_started"
	)

	# 2. Each Arc 1 completion section chains directly into the next quest's start section in Skein.
	var chains: Array[Array] = [
		["glider_q1_complete", "quest_shrooms_and_helpers", "GLIDER_Q2_START_01"],
		["glider_q2_complete", "quest_trees_and_acorns", "GLIDER_Q3_START_01"],
		["glider_q3_complete", "quest_mushroom_cottage", "GLIDER_COTTAGE_START_01"],
		["glider_cottage_complete", "quest_the_processor", "GLIDER_Q4_START_01"],
	]
	for chain in chains:
		var section_id: String = chain[0]
		var next_quest_id: String = chain[1]
		var next_line_id: String = chain[2]
		QuestManager.unlock_quest(next_quest_id)
		var story: SkeinStory = SkeinManager.create_story(section_id)
		assert_not_null(story)
		var saw_next_line: bool = false
		var beat: Dictionary = story.start()
		var guard: int = 0
		while String(beat.get("kind", "")) != "end" and guard < 20:
			if String(beat.get("lineId", "")) == next_line_id:
				saw_next_line = true
			beat = story.choose(0)
			guard += 1
		assert_true(saw_next_line, "Skein section %s must chain directly into %s" % [section_id, next_line_id])
		var cmds: Dictionary = SkeinManager.consume_commands()
		assert_eq(
			String(cmds.get("start_quest", "")),
			next_quest_id,
			"Skein section %s must emit Command.StartQuest = %s" % [section_id, next_quest_id]
		)
