extends Node

## Central runtime coordinator for Developer Mode toggles, cheats, and the
## in-game Developer Console.
##
## Persisted enable/disable state lives in [SettingsManager.dev_mode_enabled].
## All runtime overrides (free build, speed multiplier, instant growth, time
## scale/pause overrides, console state) automatically reset when Dev Mode is
## disabled or when unloading a world.

signal dev_state_changed
signal console_toggled(is_open: bool)
signal log_appended(entry: Dictionary)
signal logs_cleared

const DevConsoleCommandsScript = preload("res://scripts/debug/dev_console_commands.gd")

const MAX_HISTORY: int = 100
const MAX_LOGS: int = 250
const MIN_SPEED_MULT: float = 0.5
const MAX_SPEED_MULT: float = 10.0

const STARTER_PACK_ITEMS: Dictionary = {
	"dandelion_tuft": 50,
	"wood": 50,
	"stone": 50,
	"shroom": 50,
	"acorn": 50,
	"scrap_ore": 50,
	"dandelion_fiber": 50,
	"wish_shard": 25,
}

var free_build: bool = false
var instant_grow: bool = false
var player_speed_multiplier: float = 1.0
var is_console_open: bool = false

var command_history: Array[String] = []
var log_entries: Array[Dictionary] = []

var _commands: RefCounted = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_commands = DevConsoleCommandsScript.new()
	if SettingsManager and not SettingsManager.dev_mode_changed.is_connected(_on_dev_mode_changed):
		SettingsManager.dev_mode_changed.connect(_on_dev_mode_changed)
	if GameState and not GameState.world_unloaded.is_connected(_on_world_unloaded):
		GameState.world_unloaded.connect(_on_world_unloaded)


func is_dev_mode_enabled() -> bool:
	return SettingsManager != null and SettingsManager.dev_mode_enabled


func is_free_build_active() -> bool:
	return is_dev_mode_enabled() and free_build


func is_instant_grow_active() -> bool:
	return is_dev_mode_enabled() and instant_grow


func get_player_speed_multiplier() -> float:
	if not is_dev_mode_enabled():
		return 1.0
	return player_speed_multiplier


func set_free_build(enabled: bool) -> void:
	var next_val: bool = enabled and is_dev_mode_enabled()
	if free_build == next_val:
		return
	free_build = next_val
	dev_state_changed.emit()


func set_instant_grow(enabled: bool) -> void:
	var next_val: bool = enabled and is_dev_mode_enabled()
	if instant_grow == next_val:
		return
	instant_grow = next_val
	dev_state_changed.emit()


func set_player_speed_multiplier(mult: float) -> void:
	var next_val: float = clampf(mult, MIN_SPEED_MULT, MAX_SPEED_MULT) if is_dev_mode_enabled() else 1.0
	if is_equal_approx(player_speed_multiplier, next_val):
		return
	player_speed_multiplier = next_val
	dev_state_changed.emit()


func is_debug_overlay_enabled() -> bool:
	var overlay: DebugOverlay = _find_debug_overlay()
	return overlay != null and overlay.is_enabled


func set_debug_overlay_enabled(enabled: bool) -> bool:
	var overlay: DebugOverlay = _find_debug_overlay()
	if overlay == null:
		return false
	overlay.set_enabled(enabled)
	dev_state_changed.emit()
	return true


func open_console() -> void:
	if not is_dev_mode_enabled() or is_console_open:
		return
	is_console_open = true
	console_toggled.emit(true)
	dev_state_changed.emit()


func close_console() -> void:
	if not is_console_open:
		return
	is_console_open = false
	console_toggled.emit(false)
	dev_state_changed.emit()


func toggle_console() -> void:
	if is_console_open:
		close_console()
	else:
		open_console()


func append_log(text: String, level: String = "info") -> void:
	var entry: Dictionary = {"text": text, "level": level}
	log_entries.append(entry)
	while log_entries.size() > MAX_LOGS:
		log_entries.pop_front()
	log_appended.emit(entry)


func clear_logs() -> void:
	log_entries.clear()
	logs_cleared.emit()


func execute_command(raw_input: String) -> Dictionary:
	var trimmed: String = raw_input.strip_edges()
	if trimmed.is_empty():
		return {"ok": true, "lines": []}

	if command_history.is_empty() or command_history[command_history.size() - 1] != trimmed:
		command_history.append(trimmed)
		while command_history.size() > MAX_HISTORY:
			command_history.pop_front()

	append_log("> " + trimmed, "cmd")

	if _commands == null:
		_commands = DevConsoleCommandsScript.new()

	var result: Dictionary = _commands.execute(trimmed, self)
	if bool(result.get("clear", false)):
		clear_logs()
		return result

	var lines: Array = result.get("lines", [])
	for line_var in lines:
		if line_var is Dictionary:
			append_log(str(line_var.get("text", "")), str(line_var.get("level", "info")))
		else:
			append_log(str(line_var), "info")
	return result


func get_completions(raw_input: String) -> Array[String]:
	if _commands == null:
		_commands = DevConsoleCommandsScript.new()
	return _commands.get_completions(raw_input)


func grant_starter_pack() -> int:
	if not Inventory or not Registries:
		return 0
	var granted_types: int = 0
	for item_id in STARTER_PACK_ITEMS:
		var item: InventoryItem = Registries.get_item(item_id)
		if item != null:
			var added: int = Inventory.add_item_quantity(item, int(STARTER_PACK_ITEMS[item_id]))
			if added > 0:
				granted_types += 1
	return granted_types


func grow_all_plants() -> int:
	var tree: SceneTree = get_tree()
	if tree == null:
		return 0
	var matured: int = 0
	for root in tree.get_nodes_in_group("world_ysort"):
		for child in root.get_children():
			if child is Plant:
				var plant: Plant = child as Plant
				if not plant.growth_stages.is_empty() and not plant.is_harvest_ready():
					plant.set_growth_stage(plant.growth_stages.size() - 1)
					matured += 1
	return matured


func reset_runtime_overrides() -> void:
	var was_open: bool = is_console_open
	is_console_open = false
	free_build = false
	instant_grow = false
	player_speed_multiplier = 1.0

	if TimeManager:
		TimeManager.time_scale = 1.0
		TimeManager.is_time_paused = false

	var overlay: DebugOverlay = _find_debug_overlay()
	if overlay != null and overlay.is_enabled:
		overlay.set_enabled(false)

	if was_open:
		console_toggled.emit(false)
	dev_state_changed.emit()


func _find_debug_overlay() -> DebugOverlay:
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var ps: Node = tree.get_first_node_in_group("planting_system")
	if ps == null:
		return null
	return ps.get_node_or_null("DebugOverlay") as DebugOverlay


func _on_dev_mode_changed(enabled: bool) -> void:
	if not enabled:
		reset_runtime_overrides()
	else:
		dev_state_changed.emit()


func _on_world_unloaded() -> void:
	reset_runtime_overrides()
