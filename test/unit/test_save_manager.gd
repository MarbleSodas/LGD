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
	QuestManager.deposit_item("quest_getting_started", "dandelion_tuft", 3)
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
	assert_eq(QuestManager.get_remaining_required("quest_getting_started", "dandelion_tuft"), 6)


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
