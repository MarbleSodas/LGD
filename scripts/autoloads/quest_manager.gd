extends Node

## Manages quest progression, states, and condition-based unlocks.

signal quest_unlocked(quest_id)
signal quest_activated(quest_id)
signal quest_started(quest_id) # For backward compatibility
signal quest_completed(quest_id)
signal quest_updated(quest_id)

enum QuestState {
	LOCKED,
	UNLOCKED,
	ACTIVE,
	COMPLETED
}

const QUESTS_PATH = "res://resources/quests/"

## Cache of all QuestResources found in QUESTS_PATH
var _all_quests: Dictionary = {} # { quest_id: QuestResource }

## Current states of all quests
var _quest_states: Dictionary = {} # { quest_id: QuestState }

## Items deposited into quests
var _quest_deposits: Dictionary = {} # { quest_id: { item_id: count } }

## Active world PlantingSystem used as the single source of truth for build objectives
var _planting_system: PlantingSystem = null

# For backward compatibility with scripts accessing active_quests directly
var active_quests: Dictionary :
	get:
		var active = {}
		for q_id in _quest_states:
			if _quest_states[q_id] == QuestState.ACTIVE:
				active[q_id] = {
					"current_items": _quest_deposits.get(q_id, {})
				}
		return active

# For backward compatibility with scripts accessing completed_quests directly
var completed_quests: Dictionary :
	get:
		var completed = {}
		for q_id in _quest_states:
			if _quest_states[q_id] == QuestState.COMPLETED:
				completed[q_id] = true
		return completed

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_scan_quests()
	
	# Connect to reactive signals
	if Inventory:
		Inventory.item_added.connect(_on_inventory_changed)
	if DialogueManager:
		DialogueManager.dialogue_finished.connect(_on_dialogue_finished)
	if GameState:
		GameState.flag_changed.connect(_on_flag_changed)
	
	# Re-check triggers on completion of any quest for potential chain unlocks
	quest_completed.connect(func(_id): _check_conditions_for_unlocks())
	
	# Initial check
	_check_conditions_for_unlocks()

func _scan_quests() -> void:
	var dir = DirAccess.open(QUESTS_PATH)
	if dir:
		dir.list_dir_begin()
		var file_name = dir.get_next()
		while file_name != "":
			if not dir.current_is_dir() and (file_name.ends_with(".tres") or file_name.ends_with(".remap")):
				var path = QUESTS_PATH + file_name.replace(".remap", "")
				var quest = load(path) as QuestResource
				if quest and quest.id != "":
					if SkeinManager:
						SkeinManager.apply_quest_overlay(quest)
					_all_quests[quest.id] = quest
			file_name = dir.get_next()
	else:
		push_error("QuestManager: Could not open quests directory: " + QUESTS_PATH)

func get_quest_state(quest_id: String) -> int:
	return _quest_states.get(quest_id, QuestState.LOCKED)

func get_quest(quest_id: String) -> QuestResource:
	return _all_quests.get(quest_id)

func unlock_quest(quest_id: String) -> void:
	if get_quest_state(quest_id) == QuestState.LOCKED:
		_quest_states[quest_id] = QuestState.UNLOCKED
		quest_unlocked.emit(quest_id)
		print("Quest Unlocked: ", quest_id)

func activate_quest(quest_id: String) -> void:
	var state = get_quest_state(quest_id)
	if state == QuestState.ACTIVE:
		return
	if state != QuestState.UNLOCKED:
		push_warning("QuestManager: Cannot activate quest %s from state %d." % [quest_id, state])
		return
		
	_quest_states[quest_id] = QuestState.ACTIVE
	if not _quest_deposits.has(quest_id):
		_quest_deposits[quest_id] = {}

	quest_activated.emit(quest_id)
	quest_started.emit(quest_id) # Compatibility
	quest_updated.emit(quest_id)
	print("Quest Activated: ", quest_id)

## Returns how many more of an item the quest still needs.
func get_remaining_required(quest_id: String, item_id: String) -> int:
	if not _all_quests.has(quest_id):
		return 0
	var quest: QuestResource = _all_quests[quest_id]
	if not quest.required_items.has(item_id):
		return 0
	var deposited: int = _quest_deposits.get(quest_id, {}).get(item_id, 0)
	return maxi(0, int(quest.required_items[item_id]) - deposited)

func register_planting_system(ps: PlantingSystem) -> void:
	if _planting_system == ps:
		return
	if is_instance_valid(_planting_system):
		if _planting_system.buildable_placed.is_connected(_on_world_buildables_changed):
			_planting_system.buildable_placed.disconnect(_on_world_buildables_changed)
		if _planting_system.buildable_removed.is_connected(_on_world_buildables_changed):
			_planting_system.buildable_removed.disconnect(_on_world_buildables_changed)

	_planting_system = ps
	if is_instance_valid(_planting_system):
		if not _planting_system.buildable_placed.is_connected(_on_world_buildables_changed):
			_planting_system.buildable_placed.connect(_on_world_buildables_changed)
		if not _planting_system.buildable_removed.is_connected(_on_world_buildables_changed):
			_planting_system.buildable_removed.connect(_on_world_buildables_changed)

func unregister_planting_system(ps: PlantingSystem) -> void:
	if _planting_system != ps:
		return
	if is_instance_valid(_planting_system):
		if _planting_system.buildable_placed.is_connected(_on_world_buildables_changed):
			_planting_system.buildable_placed.disconnect(_on_world_buildables_changed)
		if _planting_system.buildable_removed.is_connected(_on_world_buildables_changed):
			_planting_system.buildable_removed.disconnect(_on_world_buildables_changed)
	_planting_system = null

func _on_world_buildables_changed(buildable_id: String, _coords: Vector2i) -> void:
	for quest_id in _quest_states:
		if _quest_states[quest_id] != QuestState.ACTIVE:
			continue
		var quest: QuestResource = _all_quests.get(quest_id)
		if quest and quest.required_buildings.has(buildable_id):
			quest_updated.emit(quest_id)

## Live count of a placed buildable in the active world.
func get_building_progress(buildable_id: String) -> int:
	if buildable_id.is_empty():
		return 0
	var ps: PlantingSystem = _planting_system
	if not is_instance_valid(ps) and get_tree():
		ps = get_tree().get_first_node_in_group("planting_system") as PlantingSystem
	if is_instance_valid(ps):
		return ps.count_buildables(buildable_id)
	return 0

## Returns "" when the quest is ready to complete, or a reason code:
## "not_active", "requirements", or "inventory_full".
func get_completion_block_reason(quest_id: String) -> String:
	if get_quest_state(quest_id) != QuestState.ACTIVE:
		return "not_active"
	if not _all_quests.has(quest_id):
		return "not_active"
	var quest: QuestResource = _all_quests[quest_id]
	var deposits: Dictionary = _quest_deposits.get(quest_id, {})
	for req_id in quest.required_items:
		if int(deposits.get(req_id, 0)) < int(quest.required_items[req_id]):
			return "requirements"
	for buildable_id in quest.required_buildings:
		if get_building_progress(str(buildable_id)) < int(quest.required_buildings[buildable_id]):
			return "requirements"
	if not quest.rewards.is_empty() and Inventory and not Inventory.can_add_items(quest.rewards):
		return "inventory_full"
	return ""

## Returns true when all item deposits and build objectives are satisfied
## (even if completion is temporarily blocked by a full inventory).
func are_requirements_met(quest_id: String) -> bool:
	var reason: String = get_completion_block_reason(quest_id)
	return reason == "" or reason == "inventory_full"

## Returns true only when the quest is active, requirements are met, and rewards fit.
func can_complete_quest(quest_id: String) -> bool:
	return get_completion_block_reason(quest_id) == ""

## Records an already-consumed deposit. Prefer deposit_from_inventory() for
## player interactions so the inventory and quest state change transactionally.
## Returns the amount actually recorded.
func deposit_item(quest_id: String, item_id: String, count: int) -> int:
	if get_quest_state(quest_id) != QuestState.ACTIVE or count <= 0:
		return 0
	if not _all_quests.has(quest_id):
		return 0

	var quest: QuestResource = _all_quests[quest_id]
	if not quest.required_items.has(item_id):
		return 0

	var accepted: int = mini(count, get_remaining_required(quest_id, item_id))
	if accepted <= 0:
		return 0
		
	if not _quest_deposits.has(quest_id):
		_quest_deposits[quest_id] = {}
		
	var current: int = _quest_deposits[quest_id].get(item_id, 0)
	_quest_deposits[quest_id][item_id] = current + accepted
	
	quest_updated.emit(quest_id)
	print("Quest Deposit: ", quest_id, " | ", item_id, " +", accepted)
	return accepted

## Consumes up to requested_count from the player inventory and records the
## deposit. Returns the accepted count so callers can report failures.
func deposit_from_inventory(quest_id: String, item_id: String, requested_count: int) -> int:
	if get_quest_state(quest_id) != QuestState.ACTIVE or requested_count <= 0:
		return 0
	if not _all_quests.has(quest_id):
		return 0

	var quest: QuestResource = _all_quests[quest_id]
	if not quest.required_items.has(item_id):
		return 0

	var to_deposit: int = mini(requested_count, get_remaining_required(quest_id, item_id))
	to_deposit = mini(to_deposit, Inventory.count_item(item_id))
	if to_deposit <= 0:
		return 0

	if not Inventory.consume_item(item_id, to_deposit):
		return 0

	return deposit_item(quest_id, item_id, to_deposit)

func check_quest_completion(quest_id: String) -> bool:
	return can_complete_quest(quest_id)

func complete_quest(quest_id: String) -> bool:
	if not can_complete_quest(quest_id):
		return false
		
	_quest_states[quest_id] = QuestState.COMPLETED
	
	# Distribute Rewards & Story Flags
	if _all_quests.has(quest_id):
		var quest: QuestResource = _all_quests[quest_id]
		for reward_id in quest.rewards:
			var count: int = int(quest.rewards[reward_id])
			var item: InventoryItem = Registries.get_item(reward_id)
			if item:
				var added: int = Inventory.add_item_quantity(item, count)
				if added < count:
					push_warning("QuestManager: Inventory full, could not add full reward " + reward_id)
				print("Quest Reward: ", reward_id, " x", count)
			else:
				push_error("QuestManager: Unknown reward item " + reward_id)
		if GameState:
			for flag_name in quest.completion_flags:
				if not flag_name.is_empty():
					GameState.set_flag(flag_name, true)
	
	quest_completed.emit(quest_id)
	quest_updated.emit(quest_id)
	print("Quest Completed: ", quest_id)
	return true

func is_quest_active(quest_id: String) -> bool:
	return get_quest_state(quest_id) == QuestState.ACTIVE

func is_quest_completed(quest_id: String) -> bool:
	return get_quest_state(quest_id) == QuestState.COMPLETED

func start_quest(quest_id: String) -> void:
	# Backward compatibility: ensures quest is active
	activate_quest(quest_id)

func _on_inventory_changed(_item, _slot, _count) -> void:
	_check_conditions_for_unlocks()

func _on_dialogue_finished() -> void:
	_check_conditions_for_unlocks()

func _on_flag_changed(_flag, _val) -> void:
	_check_conditions_for_unlocks()

func _check_conditions_for_unlocks() -> void:
	for quest_id in _all_quests:
		if get_quest_state(quest_id) == QuestState.LOCKED:
			var quest = _all_quests[quest_id]
			if quest.are_conditions_met():
				unlock_quest(quest_id)

func get_active_quests() -> Dictionary:
	return active_quests

func get_completed_quests() -> Dictionary:
	return completed_quests

func get_completed_quest_resources() -> Array[QuestResource]:
	var result: Array[QuestResource] = []
	for quest_id in _quest_states:
		if _quest_states[quest_id] == QuestState.COMPLETED and _all_quests.has(quest_id):
			result.append(_all_quests[quest_id])
	return result

## Returns the highest-priority active quest (lowest sort_order, then id) for HUD tracking.
func get_primary_active_quest() -> QuestResource:
	var best: QuestResource = null
	for quest_id in _quest_states:
		if _quest_states[quest_id] != QuestState.ACTIVE:
			continue
		var quest: QuestResource = _all_quests.get(quest_id)
		if quest == null:
			continue
		if best == null or quest.sort_order < best.sort_order or (quest.sort_order == best.sort_order and quest.id < best.id):
			best = quest
	return best

# Save/Load Support
func to_save_data() -> Dictionary:
	return {
		"states": _quest_states.duplicate(),
		"deposits": _quest_deposits.duplicate(true)
	}

func from_save_data(data: Dictionary) -> void:
	_quest_states.clear()
	_quest_deposits.clear()

	if data.has("states") and data["states"] is Dictionary:
		for key in data["states"]:
			if _all_quests.has(key):
				_quest_states[key] = int(data["states"][key])
			else:
				push_warning("QuestManager: Ignoring unknown saved quest '%s'." % str(key))
			
	if data.has("deposits") and data["deposits"] is Dictionary:
		for key in data["deposits"]:
			if _all_quests.has(key) and data["deposits"][key] is Dictionary:
				_quest_deposits[key] = data["deposits"][key].duplicate(true)
	
	_check_conditions_for_unlocks()

func reset() -> void:
	_quest_states.clear()
	_quest_deposits.clear()
	_check_conditions_for_unlocks()
