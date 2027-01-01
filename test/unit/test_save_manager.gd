extends GutTest

## Unit tests for the SaveManager autoload: world creation, deletion, listing,
## save/load JSON roundtrips, and reset behavior. Only worlds created by these
## tests are touched; each is deleted in after_each.

var _created_worlds: Array[String] = []


func _track(world_id: String) -> String:
	if world_id != "":
		_created_worlds.append(world_id)
	return world_id


func before_each() -> void:
	_created_worlds.clear()
	Inventory.reset()
	Registries.reset()
	GameState.clear_current_world()
	DialogueManager.reset()
	TipsManager.reset_tips()
	QuestManager.reset()
	await get_tree().process_frame


func after_each() -> void:
	for world_id in _created_worlds:
		if DirAccess.dir_exists_absolute(SaveManager.SAVE_DIR + world_id):
			SaveManager.delete_world(world_id)
	_created_worlds.clear()
	Inventory.reset()
	Registries.reset()
	GameState.clear_current_world()
	DialogueManager.reset()
	TipsManager.reset_tips()
	QuestManager.reset()
	await get_tree().process_frame


func test_constants() -> void:
	assert_eq(SaveManager.SAVE_FILE, "save.json")
	assert_eq(SaveManager.SAVE_BACKUP_FILE, "save.json.bak")
	assert_eq(SaveManager.METADATA_FILE, "world.json")
	assert_eq(SaveManager.MAX_WORLDS, 10)


func test_create_world_writes_metadata() -> void:
	var world_id: String = _track(SaveManager.create_world("Test Meadow"))
	assert_ne(world_id, "")
	var metadata: Dictionary = SaveManager._load_world_metadata(world_id)
	assert_eq(metadata.get("id"), world_id)
	assert_eq(metadata.get("name"), "Test Meadow")
	assert_eq(int(metadata.get("version", 0)), 2)
	assert_true(metadata.has("created_at"))
	assert_true(metadata.has("last_played"))
	assert_true(FileAccess.file_exists(SaveManager.SAVE_DIR + world_id + "/" + SaveManager.METADATA_FILE))


func test_get_all_worlds_returns_created_metadata() -> void:
	var world_id: String = _track(SaveManager.create_world("Listed World"))
	var worlds: Array[Dictionary] = SaveManager.get_all_worlds()
	var found: Dictionary = {}
	for entry in worlds:
		if entry.get("id") == world_id:
			found = entry
	assert_eq(found.get("name"), "Listed World")


func test_get_all_worlds_sorts_by_last_played_descending() -> void:
	var older: String = _track(SaveManager.create_world("Older"))
	var newer: String = _track(SaveManager.create_world("Newer"))
	assert_ne(older, newer)
	var older_meta: Dictionary = SaveManager._load_world_metadata(older)
	older_meta["last_played"] = "2020-01-01T00:00:00"
	SaveManager._save_json(SaveManager.SAVE_DIR + older + "/" + SaveManager.METADATA_FILE, older_meta)
	var newer_meta: Dictionary = SaveManager._load_world_metadata(newer)
	newer_meta["last_played"] = "2030-01-01T00:00:00"
	SaveManager._save_json(SaveManager.SAVE_DIR + newer + "/" + SaveManager.METADATA_FILE, newer_meta)
	var worlds: Array[Dictionary] = SaveManager.get_all_worlds()
	var older_index: int = -1
	var newer_index: int = -1
	for i in range(worlds.size()):
		if worlds[i].get("id") == older:
			older_index = i
		if worlds[i].get("id") == newer:
			newer_index = i
	assert_true(newer_index >= 0 and older_index >= 0)
	assert_lt(newer_index, older_index, "Newest last_played should sort first")


func test_delete_world_removes_directory_and_returns_status() -> void:
	var world_id: String = _track(SaveManager.create_world("Doomed"))
	assert_true(DirAccess.dir_exists_absolute(SaveManager.SAVE_DIR + world_id))
	assert_true(SaveManager.delete_world(world_id))
	assert_false(DirAccess.dir_exists_absolute(SaveManager.SAVE_DIR + world_id))
	assert_false(SaveManager.delete_world(world_id))
	assert_false(SaveManager.delete_world("does_not_exist_world"))


func test_save_game_rejects_empty_or_missing_world() -> void:
	assert_false(SaveManager.save_game(""))
	assert_false(SaveManager.save_game("missing_world_id"))


func test_load_game_returns_false_when_no_save_file() -> void:
	var world_id: String = _track(SaveManager.create_world("Fresh"))
	assert_false(SaveManager.load_game(world_id))


func test_save_and_load_roundtrip_restores_progress() -> void:
	var world_id: String = _track(SaveManager.create_world("Save Load"))
	GameState.set_current_world(world_id, "Save Load")
	Inventory.add_item(Registries.get_item("wood"), 12)
	Inventory.add_item(Registries.get_item("shroom"), 7)
	GameState.set_flag("met_glider", true)
	DialogueManager.mark_shown("glider_intro")
	TipsManager.mark_seen("first_harvest")
	var wood_to_acorn := "res://resources/recipes/wood_to_acorn.tres"
	Registries.unlock_recipe(wood_to_acorn)
	QuestManager.unlock_quest("quest_getting_started")
	QuestManager.activate_quest("quest_getting_started")
	Inventory.add_item(Registries.get_item("dandelion_tuft"), 3)
	assert_true(SaveManager.save_game(world_id))
	var save_path: String = SaveManager.SAVE_DIR + world_id + "/" + SaveManager.SAVE_FILE
	assert_true(FileAccess.file_exists(save_path))
	# Reset everything, then load.
	SaveManager.reset_game_state()
	GameState.set_flag("after_reset", true)
	assert_false(Inventory.has_item("wood"))
	assert_true(SaveManager.load_game(world_id))
	assert_eq(Inventory.count_item("wood"), 12)
	assert_eq(Inventory.count_item("shroom"), 7)
	assert_true(GameState.get_flag("met_glider"))
	assert_true(DialogueManager.has_shown("glider_intro"))
	assert_true(TipsManager.is_seen("first_harvest"))
	assert_true(Registries.is_recipe_unlocked(wood_to_acorn))
	assert_true(QuestManager.is_quest_active("quest_getting_started"))
	assert_eq(QuestManager.get_remaining_required("quest_getting_started", "dandelion_tuft"), 7)


func test_pre_v2_save_strips_unknown_legacy_quest_ids() -> void:
	var world_id: String = _track(SaveManager.create_world("Legacy v1"))
	var save_path: String = SaveManager.SAVE_DIR + world_id + "/" + SaveManager.SAVE_FILE
	assert_true(SaveManager._save_json(save_path, {
		"version": 1,
		"quests": {
			"states": {"quest_shroom_collector": 3, "quest_getting_started": 2},
			"deposits": {"quest_shroom_collector": {"shroom": 50}, "quest_getting_started": {"dandelion_tuft": 4}}
		}
	}))
	assert_true(SaveManager.load_game(world_id))
	assert_eq(QuestManager.get_quest_state("quest_shroom_collector"), QuestManager.QuestState.LOCKED)
	assert_true(QuestManager.is_quest_active("quest_getting_started"))
	assert_eq(QuestManager.get_remaining_required("quest_getting_started", "dandelion_tuft"), 10)


func test_load_rejects_non_dictionary_json() -> void:
	var world_id: String = _track(SaveManager.create_world("Bad Shape"))
	var save_path: String = SaveManager.SAVE_DIR + world_id + "/" + SaveManager.SAVE_FILE
	assert_true(SaveManager._save_json(save_path, ["not", "a", "dictionary"]))
	assert_false(SaveManager.load_game(world_id))


func test_load_empty_dictionary_returns_false() -> void:
	var world_id: String = _track(SaveManager.create_world("Empty Dict"))
	var save_path: String = SaveManager.SAVE_DIR + world_id + "/" + SaveManager.SAVE_FILE
	assert_true(SaveManager._save_json(save_path, {}))
	assert_false(SaveManager.load_game(world_id))


func test_malformed_story_flags_resets_progress() -> void:
	var world_id: String = _track(SaveManager.create_world("Malformed Flags"))
	GameState.set_flag("leftover", true)
	var save_path: String = SaveManager.SAVE_DIR + world_id + "/" + SaveManager.SAVE_FILE
	assert_true(SaveManager._save_json(save_path, {"story_flags": ["not", "a", "dict"]}))
	assert_true(SaveManager.load_game(world_id))
	assert_false(GameState.get_flag("leftover"))
	assert_eq(GameState.to_save_data(), {})


func test_reset_game_state_clears_all_systems_but_keeps_world_identity() -> void:
	var world_id: String = _track(SaveManager.create_world("Keep Identity"))
	GameState.set_current_world(world_id, "Keep Identity")
	Inventory.add_item(Registries.get_item("wood"), 5)
	GameState.set_flag("flag", true)
	DialogueManager.mark_shown("intro")
	TipsManager.mark_seen("tip")
	QuestManager.unlock_quest("quest_getting_started")
	SaveManager.reset_game_state()
	assert_eq(GameState.current_world_id, world_id)
	assert_true(GameState.is_world_loaded)
	assert_true(Inventory.is_empty())
	assert_false(Registries.is_unlocked("barrel"))
	assert_false(GameState.get_flag("flag"))
	assert_false(DialogueManager.has_shown("intro"))
	assert_false(TipsManager.is_seen("tip"))
	assert_eq(QuestManager.get_quest_state("quest_getting_started"), QuestManager.QuestState.LOCKED)


func test_save_updates_last_played_metadata() -> void:
	var world_id: String = _track(SaveManager.create_world("Timestamp"))
	var metadata: Dictionary = SaveManager._load_world_metadata(world_id)
	metadata["last_played"] = "2000-01-01T00:00:00"
	SaveManager._save_json(SaveManager.SAVE_DIR + world_id + "/" + SaveManager.METADATA_FILE, metadata)
	assert_true(SaveManager.save_game(world_id))
	var updated: Dictionary = SaveManager._load_world_metadata(world_id)
	assert_ne(updated.get("last_played"), "2000-01-01T00:00:00")
	assert_eq(updated.get("name"), "Timestamp")


func test_save_creates_bak_backup_on_overwrite() -> void:
	var world_id: String = _track(SaveManager.create_world("Backup Creation"))
	var save_path: String = SaveManager.SAVE_DIR + world_id + "/" + SaveManager.SAVE_FILE
	var bak_path: String = SaveManager.SAVE_DIR + world_id + "/" + SaveManager.SAVE_BACKUP_FILE

	Inventory.add_item(Registries.get_item("wood"), 5)
	assert_true(SaveManager.save_game(world_id))
	assert_true(FileAccess.file_exists(save_path))
	assert_false(FileAccess.file_exists(bak_path), "First save should not create a .bak file yet")

	Inventory.add_item(Registries.get_item("wood"), 7)
	assert_true(SaveManager.save_game(world_id))
	assert_true(FileAccess.file_exists(bak_path), "Overwriting save.json should copy previous save to save.json.bak")


func test_load_falls_back_to_bak_on_corrupted_primary_save() -> void:
	var world_id: String = _track(SaveManager.create_world("Corrupted Fallback"))
	var save_path: String = SaveManager.SAVE_DIR + world_id + "/" + SaveManager.SAVE_FILE

	Inventory.add_item(Registries.get_item("wood"), 5)
	GameState.set_flag("met_glider", true)
	assert_true(SaveManager.save_game(world_id))

	Inventory.add_item(Registries.get_item("wood"), 10)
	assert_true(SaveManager.save_game(world_id))

	var corrupt_file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	assert_not_null(corrupt_file)
	corrupt_file.store_string("{corrupted json!!!")
	corrupt_file.close()

	SaveManager.reset_game_state()
	assert_true(SaveManager.load_game(world_id))
	assert_eq(Inventory.count_item("wood"), 5, "Should restore previous save from save.json.bak")
	assert_true(GameState.get_flag("met_glider"))


func test_load_falls_back_to_bak_when_primary_missing() -> void:
	var world_id: String = _track(SaveManager.create_world("Missing Primary"))
	var save_path: String = SaveManager.SAVE_DIR + world_id + "/" + SaveManager.SAVE_FILE

	Inventory.add_item(Registries.get_item("shroom"), 4)
	assert_true(SaveManager.save_game(world_id))
	Inventory.add_item(Registries.get_item("shroom"), 6)
	assert_true(SaveManager.save_game(world_id))

	assert_eq(DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path)), OK)
	SaveManager.reset_game_state()
	assert_true(SaveManager.load_game(world_id))
	assert_eq(Inventory.count_item("shroom"), 4)


func test_save_does_not_overwrite_good_bak_with_corrupted_primary() -> void:
	var world_id: String = _track(SaveManager.create_world("Preserve Good Bak"))
	var save_path: String = SaveManager.SAVE_DIR + world_id + "/" + SaveManager.SAVE_FILE
	var bak_path: String = SaveManager.SAVE_DIR + world_id + "/" + SaveManager.SAVE_BACKUP_FILE

	Inventory.add_item(Registries.get_item("wood"), 4)
	assert_true(SaveManager.save_game(world_id))
	Inventory.add_item(Registries.get_item("wood"), 5)
	assert_true(SaveManager.save_game(world_id))

	var corrupt_file: FileAccess = FileAccess.open(save_path, FileAccess.WRITE)
	corrupt_file.store_string("not valid json")
	corrupt_file.close()

	Inventory.add_item(Registries.get_item("wood"), 6)
	assert_true(SaveManager.save_game(world_id))
	var bak_data: Variant = SaveManager._load_json(bak_path)
	assert_true(bak_data is Dictionary and not (bak_data as Dictionary).is_empty(), "Good .bak should not be overwritten by corrupted primary")


func test_pre_day_system_autosave_runs_only_before_time_unlock() -> void:
	TimeManager.reset()
	var world_id: String = _track(SaveManager.create_world("Pre Day Autosave"))
	GameState.set_current_world(world_id, "Pre Day Autosave")

	var world_script: GDScript = load("res://scenes/world/world.gd")
	var world_node: Node2D = partial_double(world_script).new()
	stub(world_node, "_ready").to_do_nothing()
	world_node.set_process(false)
	world_node.set_process_input(false)
	add_child_autofree(world_node)
	world_node._setup_pre_day_autosave()

	assert_not_null(world_node.auto_save_timer)
	assert_eq(world_node.auto_save_timer.wait_time, world_script.AUTO_SAVE_INTERVAL)
	assert_false(world_node.auto_save_timer.is_stopped(), "Autosave timer should run before the day system starts")

	Inventory.add_item(Registries.get_item("wood"), 3)
	world_node._on_auto_save()
	var save_path: String = SaveManager.SAVE_DIR + world_id + "/" + SaveManager.SAVE_FILE
	assert_true(FileAccess.file_exists(save_path), "Pre-day autosave should write save.json")

	TimeManager.unlock_time_system()
	world_node._on_time_system_unlocked()
	assert_true(world_node.auto_save_timer.is_stopped(), "Autosave timer should stop once the day system starts")

	Inventory.add_item(Registries.get_item("wood"), 9)
	world_node._on_auto_save()
	SaveManager.reset_game_state()
	assert_true(SaveManager.load_game(world_id))
	assert_eq(Inventory.count_item("wood"), 3, "Periodic autosave must not overwrite save after day system unlocks")

	TimeManager.reset()
