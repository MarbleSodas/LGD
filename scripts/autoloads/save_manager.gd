extends Node

## Handles all save/load operations and world management.
##
## Manages persistent data for worlds, inventory, and scene objects.
## Saves data to JSON files in the user directory.

# Constants
const SAVE_DIR: String = "user://saves/"
const METADATA_FILE: String = "world.json"
const SAVE_FILE: String = "save.json"
const SAVE_BACKUP_FILE: String = "save.json.bak"
const MAX_WORLDS: int = 10

func _ready() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		DirAccess.make_dir_absolute(SAVE_DIR)

# ------------------------------------------------------------------------------
# World Management
# ------------------------------------------------------------------------------

## Returns list of all worlds with their metadata
func get_all_worlds() -> Array[Dictionary]:
	var worlds: Array[Dictionary] = []
	var dir: DirAccess = DirAccess.open(SAVE_DIR)
	
	if dir:
		dir.list_dir_begin()
		var file_name: String = dir.get_next()
		
		while file_name != "":
			if dir.current_is_dir() and not file_name.begins_with("."):
				var metadata: Dictionary = _load_world_metadata(file_name)
				if not metadata.is_empty():
					worlds.append(metadata)
			
			file_name = dir.get_next()
	
	# Sort by last played (most recently played first)
	worlds.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_time := Time.get_unix_time_from_datetime_string(str(a.get("last_played", a.get("created_at", ""))))
		var b_time := Time.get_unix_time_from_datetime_string(str(b.get("last_played", b.get("created_at", ""))))
		return a_time > b_time
	)

	return worlds


## Updates the last_played timestamp for a world when it is opened.
func touch_last_played(world_id: String) -> bool:
	if world_id.is_empty():
		return false
	var world_dir: String = SAVE_DIR + world_id
	if not DirAccess.dir_exists_absolute(world_dir):
		return false
	var metadata: Dictionary = _load_world_metadata(world_id)
	if metadata.is_empty():
		return false
	metadata["last_played"] = Time.get_datetime_string_from_system()
	return _save_json(world_dir + "/" + METADATA_FILE, metadata)

## Creates a new world folder and metadata.
## Returns the new world ID if successful, empty string if failed.
func create_world(world_name: String) -> String:
	# Check limits
	if get_all_worlds().size() >= MAX_WORLDS:
		push_error("Maximum number of worlds reached")
		return ""
		
	# Generate ID (using timestamp + random suffix)
	var timestamp: int = int(Time.get_unix_time_from_system())
	var random_suffix: int = randi() % 1000
	var world_id: String = "world_%d_%d" % [timestamp, random_suffix]
	
	var world_dir: String = SAVE_DIR + world_id
	
	# Create directory
	var err: Error = DirAccess.make_dir_absolute(world_dir)
	if err != OK:
		push_error("Failed to create world directory: %s" % error_string(err))
		return ""
		
	# Create initial metadata
	var current_time: String = Time.get_datetime_string_from_system()
	var metadata: Dictionary = {
		"id": world_id,
		"name": world_name,
		"created_at": current_time,
		"last_played": current_time,
		"version": 2
	}
	
	if not _save_json(world_dir + "/" + METADATA_FILE, metadata):
		return ""
		
	return world_id

## Deletes a world and all its files
func delete_world(world_id: String) -> bool:
	var world_dir: String = SAVE_DIR + world_id
	if not DirAccess.dir_exists_absolute(world_dir):
		return false
		
	# Delete all files in the directory first
	var dir: DirAccess = DirAccess.open(world_dir)
	if dir:
		# Ensure we see hidden files (like .DS_Store) so we can empty the dir
		dir.include_hidden = true
		dir.include_navigational = false
		dir.list_dir_begin()
		var file_name: String = dir.get_next()
		while file_name != "":
			if not dir.current_is_dir():
				dir.remove(file_name)
			file_name = dir.get_next()
			
	# Remove the directory itself
	var err: Error = DirAccess.remove_absolute(world_dir)
	return err == OK

# ------------------------------------------------------------------------------
# Save/Load Logic
# ------------------------------------------------------------------------------

## Saves the current game state to the current world's folder
func save_game(world_id: String) -> bool:
	if world_id.is_empty():
		return false
		
	var world_dir: String = SAVE_DIR + world_id
	if not DirAccess.dir_exists_absolute(world_dir):
		return false
	
	# 1. Update Metadata (Last Played)
	var metadata: Dictionary = _load_world_metadata(world_id)
	metadata["last_played"] = Time.get_datetime_string_from_system()
	_save_json(world_dir + "/" + METADATA_FILE, metadata)
	
	# 2. Collect Game State
	var save_data: Dictionary = {
		"version": 2,
		"timestamp": Time.get_datetime_string_from_system(),
		"inventory": Inventory.to_save_data(),
		"planting": {}, # Will be filled if PlantingSystem is found
		"tips": TipsManager.to_save_data(),
		"story_flags": GameState.to_save_data(),
		"skein_state": SkeinManager.to_save_data() if SkeinManager else {},
		"dialogue": DialogueManager.to_save_data(),
		"registries": Registries.to_save_data(),
		"quests": QuestManager.to_save_data(),
		"time": TimeManager.to_save_data() if TimeManager else {},
		"herbarium": HerbariumManager.to_save_data() if HerbariumManager else {},
		"progression": ProgressionManager.to_save_data() if ProgressionManager else {},
		"player": {},
		"ui_state": {}
	}
	
	# Get data from active scene nodes
	var tree: SceneTree = get_tree()
	if tree.current_scene:
		# Find Player
		var player: Node = tree.current_scene.find_child("Hana", true, false) 
		if player:
			var save_pos: Vector2 = player.global_position
			if tree.current_scene.has_method("get_player_save_position"):
				save_pos = tree.current_scene.call("get_player_save_position")
			save_data["player"] = {
				"position": {
					"x": save_pos.x,
					"y": save_pos.y
				}
			}
			
		# Find PlantingSystem
		var planting_system: Node = tree.current_scene.find_child("PlantingSystem", true, false)
		if planting_system and planting_system.has_method("to_save_data"):
			save_data["planting"] = planting_system.to_save_data()
			
		# Find BuildMenu and save UI state
		var build_menu: Control = tree.current_scene.find_child("BuildMenu", true, false)
		if build_menu and build_menu.has_method("get_category_states"):
			save_data["ui_state"]["build_menu_collapsed"] = build_menu.get_category_states()
			
	# 3. Write Save File (preserving previous valid save as .bak)
	return _save_json(world_dir + "/" + SAVE_FILE, save_data, true)

## Loads the game state from the specified world
## Returns true if save was loaded, false if it's a new world (no save file)
func load_game(world_id: String) -> bool:
	var world_dir: String = SAVE_DIR + world_id
	var file_path: String = world_dir + "/" + SAVE_FILE
	var backup_path: String = world_dir + "/" + SAVE_BACKUP_FILE
	var has_primary: bool = FileAccess.file_exists(file_path)
	var has_backup: bool = FileAccess.file_exists(backup_path)

	if not has_primary and not has_backup:
		# If neither save nor backup exists (new world), that's fine, just init default state
		print("No save file found for %s, starting fresh." % world_id)
		return false

	if has_primary:
		var save_data: Variant = _load_json(file_path)
		if save_data is Dictionary and not save_data.is_empty():
			_apply_save_data(save_data)
			return true

	if has_backup:
		push_warning("SaveManager: Primary save %s is missing or corrupted; falling back to %s." % [file_path, backup_path])
		var backup_data: Variant = _load_json(backup_path)
		if backup_data is Dictionary and not backup_data.is_empty():
			_apply_save_data(backup_data)
			return true
		push_error("SaveManager: Backup save %s is also corrupted or invalid." % backup_path)

	return false

## Resets all game systems to their default state.
## Should be called before starting a new game or loading a save.
func reset_game_state() -> void:
	# 1. Reset Inventory first (as Registries depends on it)
	Inventory.reset()
	
	# 2. Reset Registries (Unlocks, Hotbar)
	Registries.reset()
	
	# 3. Reset Dialogue
	DialogueManager.reset()
	
	# 4. Reset Tips
	TipsManager.reset_tips()
	
	# 5. Reset world-specific progression without losing the selected world
	GameState.reset_progress()
	if SkeinManager:
		SkeinManager.reset_runtime_state()
	
	# 6. Reset Quests
	QuestManager.reset()

	# 7. Reset Time & Calendar
	if TimeManager:
		TimeManager.reset()

	# 8. Reset Herbarium
	if HerbariumManager:
		HerbariumManager.reset()

	# 9. Reset Progression
	if ProgressionManager:
		ProgressionManager.reset()

func _apply_save_data(data: Dictionary) -> void:
	# Reset everything first to ensure clean state
	reset_game_state()

	var save_version: int = int(data.get("version", 1))
	if save_version < 2:
		push_warning("SaveManager: Loading pre-v2 save (version %d); unknown legacy quest IDs will be ignored." % save_version)

	# 1. Inventory
	if data.has("inventory"):
		Inventory.from_save_data(data["inventory"])
		
	# 2. Scene Objects (Player, Plants)
	var tree: SceneTree = get_tree()
	if tree.current_scene:
		# Apply Player Position
		var player_data: Variant = data.get("player")
		if player_data is Dictionary:
			var pos_data: Variant = player_data.get("position")
			if pos_data is Dictionary and pos_data.has("x") and pos_data.has("y"):
				var player: Node2D = tree.current_scene.find_child("Hana", true, false)
				if player:
					player.global_position = Vector2(float(pos_data["x"]), float(pos_data["y"]))
				
		# Apply Planting System
		if data.has("planting"):
			var planting_system: Node = tree.current_scene.find_child("PlantingSystem", true, false)
			if planting_system and planting_system.has_method("from_save_data"):
				planting_system.from_save_data(data["planting"])

	# Apply Tips
	if data.has("tips"):
		TipsManager.from_save_data(data["tips"])

	# Apply Story Flags
	var story_flags: Variant = data.get("story_flags", {})
	if story_flags is Dictionary:
		GameState.from_save_data(story_flags)
	else:
		push_warning("SaveManager: Ignoring malformed story_flags save data.")
		GameState.reset_progress()

	# Apply Skein State (additive; seed Flags.* from GameState for legacy saves)
	if SkeinManager:
		var skein_state: Variant = data.get("skein_state", {})
		if skein_state is Dictionary and not skein_state.is_empty():
			SkeinManager.from_save_data(skein_state)
		SkeinManager.sync_flags_from_game_state()

	# Apply Dialogue
	if data.has("dialogue"):
		DialogueManager.from_save_data(data["dialogue"])
		
	# Apply Registries (Unlock progression)
	if data.has("registries"):
		Registries.from_save_data(data["registries"])
		
	# Apply Quests
	if data.has("quests"):
		QuestManager.from_save_data(data["quests"])

	# Apply Time & Calendar (after story flags and quests are restored)
	if TimeManager:
		var time_data: Variant = data.get("time", {})
		if time_data is Dictionary and not time_data.is_empty():
			TimeManager.from_save_data(time_data)
		else:
			TimeManager.reconcile_unlock_state()

	# Apply Herbarium (after story flags, inventory, and quests are restored)
	if HerbariumManager:
		var herbarium_data: Variant = data.get("herbarium", {})
		if herbarium_data is Dictionary and not herbarium_data.is_empty():
			HerbariumManager.from_save_data(herbarium_data)
		elif HerbariumManager.is_unlocked():
			HerbariumManager.retroactive_sync(true)

	# Apply Progression (meta upgrades, augments, hydration graph, Elias, notes, map fog)
	if ProgressionManager:
		var progression_data: Variant = data.get("progression", {})
		if progression_data is Dictionary and not progression_data.is_empty():
			ProgressionManager.from_save_data(progression_data)

	# Quest progression can unlock recipes; reconcile after quests are restored.
	Registries.reconcile_progression()

	# Apply UI state
	var ui_state: Variant = data.get("ui_state")
	if ui_state is Dictionary and ui_state.has("build_menu_collapsed") and tree.current_scene:
		var build_menu: Control = tree.current_scene.find_child("BuildMenu", true, false)
		if build_menu and build_menu.has_method("set_category_states"):
			build_menu.set_category_states(ui_state["build_menu_collapsed"])

# ------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------

func _load_world_metadata(world_id: String) -> Dictionary:
	var path: String = SAVE_DIR + world_id + "/" + METADATA_FILE
	var data: Variant = _load_json(path)
	if data is Dictionary:
		return data
	return {}

func _save_json(path: String, data: Variant, create_backup: bool = false) -> bool:
	var tmp_path: String = path + ".tmp"
	var file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if not file:
		push_error("Failed to open temp file for writing: %s" % tmp_path)
		return false

	file.store_string(JSON.stringify(data, "  "))
	file.close()

	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_target: String = ProjectSettings.globalize_path(path)
	if create_backup and FileAccess.file_exists(path) and _is_valid_json_dict(path):
		var abs_backup: String = ProjectSettings.globalize_path(path + ".bak")
		var copy_err: Error = DirAccess.copy_absolute(abs_target, abs_backup)
		if copy_err != OK:
			push_warning("Failed to create backup save %s.bak (err=%d)" % [path, copy_err])

	var err: Error = DirAccess.rename_absolute(abs_tmp, abs_target)
	if err != OK:
		push_error("Failed to rename temp save file %s to %s (err=%d)" % [tmp_path, path, err])
		return false
	return true

func _is_valid_json_dict(path: String) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if not file:
		return false
	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return false
	return json.data is Dictionary and not (json.data as Dictionary).is_empty()

func _load_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return {}
		
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if not file:
		push_error("Failed to open file for reading: %s" % path)
		return {}
		
	var content: String = file.get_as_text()
	var json: JSON = JSON.new()
	var err: Error = json.parse(content)
	
	if err != OK:
		push_error("JSON Parse Error: %s in %s at line %s" % [json.get_error_message(), path, json.get_error_line()])
		return {}
		
	return json.data
