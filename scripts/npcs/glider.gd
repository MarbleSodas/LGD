extends NPCBase

@export var busy_dialogue: DialogueResource = preload("res://resources/dialogues/glider_busy.tres")

@export var quest_shroom_start: DialogueResource = preload("res://resources/dialogues/glider_quest_shroom_start.tres")
@export var quest_shroom_wait: DialogueResource = preload("res://resources/dialogues/glider_quest_shroom_wait.tres")
@export var quest_shroom_complete: DialogueResource = preload("res://resources/dialogues/glider_quest_shroom_complete.tres")

@export var quest_resource: QuestResource = preload("res://resources/quests/build_base_quest.tres")
@export var shroom_collector_quest: QuestResource = preload("res://resources/quests/quest_shroom_collector.tres")

const HOUSE_REWARDED_FLAG: String = "glider_house_rewarded"
const HOUSE_PENDING_FLAG: String = "glider_house_reward_pending"
const HOUSE_BUILDABLE_ID: String = "mushroom_house"
const HOUSE_SEARCH_RADIUS: int = 4
const INVALID_TILE: Vector2i = Vector2i(2147483647, 2147483647)

func _ready():
	super._ready()
	if not QuestManager.quest_completed.is_connected(_on_quest_completed_signal):
		QuestManager.quest_completed.connect(_on_quest_completed_signal)
	# Runs after SaveManager.load_game() has restored quests on scene start.
	call_deferred("_reconcile_reward_house")

func _is_offerable(quest: QuestResource) -> bool:
	if quest == null:
		return false
	var state = QuestManager.get_quest_state(quest.id)
	return state == QuestManager.QuestState.UNLOCKED or state == QuestManager.QuestState.ACTIVE

func _get_offerable_quest() -> QuestResource:
	if _is_offerable(shroom_collector_quest):
		return shroom_collector_quest
	if _is_offerable(quest_resource):
		return quest_resource
	return null

func _has_available_quest() -> bool:
	return _get_offerable_quest() != null

func handle_action(action_id: String) -> void:
	if action_id == "talk":
		_retry_pending_reward_house()
		# Check for specific quest dialogues first
		if _handle_quest_dialogue():
			return

		# If no quests active/available, show busy dialogue
		if not _has_available_quest() and busy_dialogue:
			_start_dialogue(busy_dialogue)
			return

		# For repeat interactions, prefer greeting if available, otherwise fallback to intro
		if greeting_dialogue:
			_start_dialogue(greeting_dialogue, true)
		elif intro_dialogue:
			_start_dialogue(intro_dialogue, true)

	else:
		super.handle_action(action_id)

func interact() -> void:
	# Check if this is the first interaction (intro hasn't been shown yet)
	var is_first_interaction = false
	if intro_dialogue and not DialogueManager.has_shown(intro_dialogue.dialogue_id):
		is_first_interaction = true
	
	if is_first_interaction:
		super.interact()
		# Hook into the finished signal to give the item
		if not DialogueManager.dialogue_finished.is_connected(_on_intro_finished):
			DialogueManager.dialogue_finished.connect(_on_intro_finished, CONNECT_ONE_SHOT)
		return

	# If intro is done, check for quests
	if is_interacting: return
	_retry_pending_reward_house()
	
	if interact_prompt:
		interact_prompt.hide_prompt()
	
	is_interacting = true
	state_machine._on_transition_requested(state_machine.current_state, "talk")
	interaction_started.emit()
	
	var player = get_tree().get_first_node_in_group("player")
	if player:
		_face_target(player.global_position)
	
	if not _has_available_quest():
		# No active quests -> Busy dialogue
		if busy_dialogue:
			_start_dialogue(busy_dialogue)
		elif greeting_dialogue:
			_start_dialogue(greeting_dialogue, true)
		else:
			_open_actions_menu()
	else:
		# Active quests -> Standard greeting (or quest specific logic)
		if _handle_quest_dialogue():
			return
			
		if greeting_dialogue:
			_start_dialogue(greeting_dialogue, true)
		else:
			_open_actions_menu()

func _on_intro_finished() -> void:
	# Give 1 Dandelion Tuft
	if Inventory and Registries:
		var tuft = Registries.get_item("dandelion_tuft")
		if tuft:
			Inventory.add_item(tuft, 1)
			print("Glider gave 1 Dandelion Tuft")

func _handle_quest_dialogue() -> bool:
	if QuestManager.is_quest_active(shroom_collector_quest.id):
		if quest_shroom_wait and not DialogueManager.has_shown(quest_shroom_wait.dialogue_id):
			_start_dialogue(quest_shroom_wait)
			return true

	if QuestManager.is_quest_active(quest_resource.id):
		if quest_shroom_start and not DialogueManager.has_shown(quest_shroom_start.dialogue_id):
			_start_dialogue(quest_shroom_start)
			return true
			
	return false

func _on_quest_completed_signal(quest_id: String) -> void:
	# NPCBase owns the reward dialogue. Glider only grants the house.
	if quest_id != quest_resource.id:
		return

	_try_grant_reward_house()

func _retry_pending_reward_house() -> void:
	if GameState.get_flag(HOUSE_PENDING_FLAG):
		_reconcile_reward_house()

## Grants the house once. Safe to call repeatedly and from deferred startup.
func _reconcile_reward_house() -> void:
	if GameState.get_flag(HOUSE_REWARDED_FLAG):
		return
	if not QuestManager.is_quest_completed(quest_resource.id):
		return

	_try_grant_reward_house()

func _try_grant_reward_house() -> bool:
	if GameState.get_flag(HOUSE_REWARDED_FLAG):
		return true

	var planting_system: PlantingSystem = get_tree().get_first_node_in_group("planting_system")
	if not planting_system or not planting_system.tile_map:
		push_warning("Glider: PlantingSystem is unavailable; deferring the reward house.")
		GameState.set_flag(HOUSE_PENDING_FLAG, true)
		return false

	# A player-built house also satisfies the reward, so never duplicate one.
	if _has_existing_reward_house(planting_system):
		GameState.set_flag(HOUSE_REWARDED_FLAG, true)
		GameState.set_flag(HOUSE_PENDING_FLAG, false)
		return true

	var coords: Vector2i = _find_reward_house_tile(planting_system)
	if coords == INVALID_TILE:
		push_warning("Glider: No free tile within radius %d for the reward house." % HOUSE_SEARCH_RADIUS)
		GameState.set_flag(HOUSE_PENDING_FLAG, true)
		return false

	if not planting_system.plant_item_at(coords, HOUSE_BUILDABLE_ID):
		push_warning("Glider: Could not place the reward house at %s." % coords)
		GameState.set_flag(HOUSE_PENDING_FLAG, true)
		return false

	var house: Node2D = planting_system.get_object_at(coords)
	if house:
		house.set_meta("no_refund", true)
	else:
		push_warning("Glider: Reward house was placed but could not be marked no_refund.")

	GameState.set_flag(HOUSE_REWARDED_FLAG, true)
	GameState.set_flag(HOUSE_PENDING_FLAG, false)
	return true

func _find_reward_house_tile(planting_system: PlantingSystem) -> Vector2i:
	var tile_map: TileMapLayer = planting_system.tile_map
	if not tile_map:
		return INVALID_TILE

	var home_tile: Vector2i = tile_map.local_to_map(home_position)
	var player_tile: Vector2i = INVALID_TILE
	var player: Node2D = get_tree().get_first_node_in_group("player")
	if player:
		player_tile = tile_map.local_to_map(player.global_position)

	var preferred: Vector2i = home_tile + Vector2i(2, 0)
	if _is_reward_house_tile_free(planting_system, preferred, home_tile, player_tile):
		return preferred

	for radius in range(1, HOUSE_SEARCH_RADIUS + 1):
		for x in range(-radius, radius + 1):
			for y in range(-radius, radius + 1):
				if maxi(absi(x), absi(y)) != radius:
					continue
				var candidate: Vector2i = home_tile + Vector2i(x, y)
				if _is_reward_house_tile_free(planting_system, candidate, home_tile, player_tile):
					return candidate

	return INVALID_TILE

func _is_reward_house_tile_free(
	planting_system: PlantingSystem,
	coords: Vector2i,
	home_tile: Vector2i,
	player_tile: Vector2i
) -> bool:
	if coords == home_tile or coords == player_tile:
		return false
	return not planting_system.is_tile_occupied(coords)

func _has_existing_reward_house(planting_system: PlantingSystem) -> bool:
	for house in get_tree().get_nodes_in_group(MushroomHouse.GROUP_MUSHROOM_HOUSES):
		if is_instance_valid(house):
			return true

	for tile in planting_system.occupied_tiles:
		var obj: Node2D = planting_system.occupied_tiles[tile]
		if not is_instance_valid(obj):
			continue
		if obj.has_meta("buildable_id") and obj.get_meta("buildable_id") == HOUSE_BUILDABLE_ID:
			return true

	return false
