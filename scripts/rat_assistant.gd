class_name RatAssistant
extends CharacterBody2D

## Autonomous harvesting assistant.
##
## Rewritten Logic:
## - One task at a time (Harvest or Deposit).
## - Returns to Idle after every task to get new assignment from MushroomHouse.
## - Rests at home while every assigned output tile is full.

@warning_ignore("unused_signal")
signal task_completed(source_coords: Vector2i)
@warning_ignore("unused_signal")
signal item_deposited(item_id: String, amount: int)

enum TaskType { NONE, HARVEST, DEPOSIT }

## Movement speed in pixels/second
@export var move_speed: float = 80.0
var base_move_speed: float = 80.0
var helper_name: String = ""

## Components
@onready var state_machine: StateMachine = $StateMachine
@onready var inventory: RatInventory = $Inventory
@onready var visuals: RatVisuals = $Visuals

## Context References
var home_building: Node2D = null
var planting_system: PlantingSystem = null
var tile_map: TileMapLayer = null

## Task Data
var current_task: TaskType = TaskType.NONE
var target_coords: Vector2i = Vector2i.ZERO
var target_position: Vector2 = Vector2.ZERO
var target_container: Node2D = null # Cached reference to target object

func _ready() -> void:
	base_move_speed = move_speed
	_sync_progression_stats()
	if ProgressionManager != null:
		if not ProgressionManager.progression_changed.is_connected(_sync_progression_stats):
			ProgressionManager.progression_changed.connect(_sync_progression_stats)
		if not ProgressionManager.buff_changed.is_connected(_sync_progression_stats):
			ProgressionManager.buff_changed.connect(_sync_progression_stats)
	if TimeManager != null and not TimeManager.season_changed.is_connected(_on_season_changed):
		TimeManager.season_changed.connect(_on_season_changed)


func _on_season_changed(_season: int, _year: int) -> void:
	_sync_progression_stats()


func _sync_progression_stats() -> void:
	var speed_mult: float = ProgressionManager.get_helper_speed_multiplier() if ProgressionManager != null else 1.0
	move_speed = base_move_speed * speed_mult
	if inventory != null and inventory.has_method("get_effective_max_capacity"):
		inventory.max_capacity = inventory.get_effective_max_capacity()
	if visuals != null and visuals.has_method("update_cosmetics"):
		visuals.update_cosmetics()
	if home_building != null and home_building.has_method("get_helper_name"):
		helper_name = str(home_building.get_helper_name())


func _physics_process(_delta: float) -> void:
	if ProgressionManager == null:
		return
	var target_speed: float = base_move_speed * ProgressionManager.get_helper_speed_multiplier()
	if not is_equal_approx(move_speed, target_speed):
		move_speed = target_speed
	# Gently auto-fertilize a DandelionSeedbed we are visiting if unlocked.
	if ProgressionManager.auto_fertilize_unlocked and target_container is DandelionSeedbed:
		var bed: DandelionSeedbed = target_container as DandelionSeedbed
		if not bed.is_fertilized() and global_position.distance_squared_to(bed.global_position) <= 48.0 * 48.0:
			_try_auto_fertilize_bed(bed)


func _try_auto_fertilize_bed(bed: DandelionSeedbed) -> void:
	if bed == null or bed.is_fertilized():
		return
	var consumed: bool = false
	if ProgressionManager != null and ProgressionManager.is_stuart_available():
		if ProgressionManager.get_combined_item_count("wish_fertilizer") > 0:
			consumed = ProgressionManager.consume_combined_item("wish_fertilizer", 1)
	elif Inventory != null and Inventory.count_item("wish_fertilizer") > 0:
		consumed = Inventory.consume_item("wish_fertilizer", 1)
	if consumed:
		bed.apply_fertilizer("wish_fertilizer")

# ------------------------------------------------------------------------------
# Public API
# ------------------------------------------------------------------------------

## Assign a specific task to the rat
func assign_task(type: TaskType, target: Vector2i, force: bool = false) -> void:
	# Ensure we are ready before accepting tasks
	if not is_node_ready():
		await ready

	# Always show rat when given work
	if visuals:
		visuals.set_visible_in_world(true)

	if not force and not is_available():
		return

	current_task = type
	target_coords = target

	# Cache position and object
	if tile_map:
		target_position = tile_map.map_to_local(target)

	if planting_system:
		target_container = planting_system.get_object_at(target)
	else:
		target_container = null

	# Start moving
	if state_machine.current_state:
		state_machine.transition_to("move")

## Check if the rat is available for a new task
func is_available() -> bool:
	if not state_machine or not state_machine.current_state:
		return false
	var state_name: String = state_machine.current_state.name.to_lower()
	return state_name == "idle" or state_name == "rest"

## Check whether the rat is currently resting at home
func is_resting() -> bool:
	if not state_machine or not state_machine.current_state:
		return false
	return state_machine.current_state.name.to_lower() == "rest"

## Send the rat home to rest until an output tile has space again
func rest() -> void:
	if not state_machine or not state_machine.current_state:
		return
	if is_resting():
		return
	current_task = TaskType.NONE
	state_machine.transition_to("rest")

## Force the rat to return home (cancel current task)
func return_home() -> void:
	if state_machine.current_state:
		state_machine.transition_to("returnhome")

# ------------------------------------------------------------------------------
# Save/Load
# ------------------------------------------------------------------------------

func get_save_data() -> Dictionary:
	var state_name: String = "idle"
	if state_machine.current_state:
		state_name = state_machine.current_state.name.to_lower()

	return {
		"state_name": state_name,
		"current_task": current_task,
		"target_coords": {"x": target_coords.x, "y": target_coords.y},
		"position": {"x": global_position.x, "y": global_position.y},
		"inventory": inventory.items
	}

func load_save_data(data: Dictionary) -> void:
	if not is_node_ready():
		await ready

	# Wait for StateMachine to initialize
	if state_machine and not state_machine.current_state:
		await get_tree().process_frame

	if data.has("target_coords"):
		target_coords = Vector2i(data["target_coords"]["x"], data["target_coords"]["y"])
		if tile_map:
			target_position = tile_map.map_to_local(target_coords)

	if data.has("position"):
		global_position = Vector2(data["position"]["x"], data["position"]["y"])

	if data.has("current_task"):
		current_task = int(data["current_task"]) as TaskType

	if data.has("inventory"):
		inventory.items = data["inventory"]
		inventory.inventory_changed.emit()

	# Restore state
	if data.has("state_name"):
		if state_machine.current_state:
			var state_name: String = str(data["state_name"])
			if state_name in ["move", "harvest", "deposit"]:
				if home_building and home_building.has_method("is_tile_in_operating_range"):
					if not home_building.is_tile_in_operating_range(target_coords):
						current_task = TaskType.NONE
						state_name = "idle"
			state_machine.transition_to(state_name)
