class_name ProcessorBuilding
extends BuildingBase

## Processor Building with Input/Output inventory and Recipe logic.
##
## Expects:
## - AnimationPlayer (with "Processing_Animation" and "idle")
## - Layers/BaseLayer, Layers/MiddleLayer, Layers/TopLayer etc.

signal selected_recipe_changed(recipe: ProcessorRecipe)

const RECIPES_DIR: String = "res://resources/recipes/"

@onready var animation_player: AnimationPlayer = get_node_or_null("AnimationPlayer") as AnimationPlayer
@onready var layers: Node2D = get_node_or_null("Layers") as Node2D

## Crafting station identifier ("processor" or "fabricator").
@export var station_type: String = "processor"

# --- State ---
enum State { IDLE, PROCESSING, WAITING_OUTPUT }
var current_state: int = State.IDLE
# Prevents slot_changed signals emitted by our own completion mutations from
# re-entering _check_recipe/_try_complete_processing.
var _is_updating_inventory: bool = false

# --- Inventory ---
var input_inventory: ContainerInventory
var output_inventory: ContainerInventory

# --- Recipes ---
@export var recipes: Array[ProcessorRecipe] = []

# --- Recipe Selection ---
## The recipe the player has selected for this processor. Processing only occurs
## when input matches this recipe. Null means no recipe selected.
var selected_recipe: ProcessorRecipe = null

# --- Processing ---
var current_recipe: ProcessorRecipe = null
var process_duration: float = 0.0
var process_timer: Timer

func _ready() -> void:
	super._ready()
	# Initialize inventories (Size 1 each)
	input_inventory = ContainerInventory.new(1)
	output_inventory = ContainerInventory.new(1)

	# Setup Timer
	_setup_timer()

	# Connect signals
	input_inventory.slot_changed.connect(_on_input_changed)
	output_inventory.slot_changed.connect(_on_output_changed)

	# Load recipes
	_load_recipes()

	# Initial check
	_check_recipe()

func _setup_timer() -> void:
	process_timer = Timer.new()
	process_timer.name = "ProcessTimer"
	process_timer.one_shot = true
	process_timer.timeout.connect(_on_process_timer_timeout)
	add_child(process_timer)

func _process(_delta: float) -> void:
	# Keep animation looping only while actively processing
	if current_state == State.PROCESSING and animation_player != null:
		if not animation_player.is_playing() or animation_player.current_animation != "Processing_Animation":
			play_process_animation()

# --- Public API ---

func get_menu_node() -> Control:
	return get_tree().get_first_node_in_group("processor_menu") as Control

func _open_menu(menu: Control) -> void:
	menu.open(input_inventory, output_inventory, self)

func get_harvest_inventory() -> ContainerInventory:
	return output_inventory

func get_processing_progress() -> float:
	if current_state == State.IDLE:
		return 0.0
	if current_state == State.WAITING_OUTPUT:
		return 1.0  # Complete but waiting
	if process_duration <= 0.0:
		return 0.0
	return 1.0 - (process_timer.time_left / process_duration)

## Set the selected recipe for this processor. Only this recipe will be processed.
func set_selected_recipe(recipe: ProcessorRecipe) -> void:
	if selected_recipe == recipe:
		return
	selected_recipe = recipe
	selected_recipe_changed.emit(recipe)
	# Re-check if we can start processing with the new selection
	if current_state == State.IDLE:
		_check_recipe()

## Get the item ID that this processor wants (based on selected recipe).
## Returns empty string if no recipe is selected.
func get_wanted_item_id() -> String:
	if selected_recipe == null or selected_recipe.input_item == null:
		return ""
	return selected_recipe.input_item.id

# --- Recipe Logic ---

func _load_recipes() -> void:
	var loaded_paths: Dictionary = {}
	for existing in recipes:
		if existing != null and not existing.resource_path.is_empty():
			loaded_paths[existing.resource_path] = true

	var dir: DirAccess = DirAccess.open(RECIPES_DIR)
	if dir != null:
		var candidate_paths: Array[String] = []
		dir.list_dir_begin()
		var file_name: String = dir.get_next()
		while not file_name.is_empty():
			if not dir.current_is_dir() and (file_name.ends_with(".tres") or file_name.ends_with(".remap")):
				var clean_name: String = file_name.replace(".remap", "")
				candidate_paths.append(RECIPES_DIR + clean_name)
			file_name = dir.get_next()
		dir.list_dir_end()
		candidate_paths.sort()

		for load_path in candidate_paths:
			if loaded_paths.has(load_path):
				continue
			var recipe: ProcessorRecipe = load(load_path) as ProcessorRecipe
			if recipe == null:
				continue
			var recipe_station: String = recipe.station if not recipe.station.is_empty() else "processor"
			if recipe_station == station_type:
				recipes.append(recipe)
				loaded_paths[load_path] = true
	elif recipes.is_empty() and station_type == "processor":
		if ResourceLoader.exists("res://resources/recipes/wood_to_acorn.tres"):
			recipes.append(load("res://resources/recipes/wood_to_acorn.tres"))

func is_recipe_unlocked(recipe: ProcessorRecipe) -> bool:
	if recipe == null:
		return false
	if not recipe.required_field_note.is_empty():
		return ProgressionManager != null and ProgressionManager.collected_field_notes.has(recipe.required_field_note)
	if recipe.is_locked:
		return Registries != null and Registries.is_recipe_unlocked(recipe.resource_path)
	return true

func _get_available_item_count(item_id: String) -> int:
	if item_id.is_empty():
		return 0
	if ProgressionManager != null and ProgressionManager.is_stuart_available():
		return ProgressionManager.get_combined_item_count(item_id)
	if Inventory != null:
		return Inventory.count_item(item_id)
	return 0

func _consume_available_item(item_id: String, count: int) -> bool:
	if count <= 0:
		return true
	if ProgressionManager != null and ProgressionManager.is_stuart_available():
		return ProgressionManager.consume_combined_item(item_id, count)
	if Inventory != null:
		return Inventory.consume_item(item_id, count)
	return false

func _has_extra_inputs(recipe: ProcessorRecipe) -> bool:
	if recipe == null or recipe.extra_inputs.is_empty():
		return true
	for item_id_variant in recipe.extra_inputs:
		var item_id: String = str(item_id_variant)
		var needed: int = int(recipe.extra_inputs[item_id_variant])
		if needed > 0 and _get_available_item_count(item_id) < needed:
			return false
	return true

func _consume_extra_inputs(recipe: ProcessorRecipe) -> bool:
	if recipe == null or recipe.extra_inputs.is_empty():
		return true
	if not _has_extra_inputs(recipe):
		return false
	for item_id_variant in recipe.extra_inputs:
		var item_id: String = str(item_id_variant)
		var needed: int = int(recipe.extra_inputs[item_id_variant])
		if needed > 0 and not _consume_available_item(item_id, needed):
			return false
	return true

## Pulls required main input items for the selected recipe from STUART/Inventory into the input slot.
func try_fill_input_from_storage() -> bool:
	if selected_recipe == null or selected_recipe.input_item == null:
		return false
	if not is_recipe_unlocked(selected_recipe):
		return false
	var target_item: InventoryItem = selected_recipe.input_item
	var current_slot: Variant = input_inventory.get_slot(0)
	if current_slot != null and current_slot.item != target_item:
		return false
	var currently_held: int = int(current_slot.count) if current_slot != null else 0
	var needed: int = selected_recipe.input_count - currently_held
	if needed <= 0:
		return true
	var available: int = _get_available_item_count(target_item.id)
	var space: int = input_inventory.get_acceptable_count(target_item, needed)
	var take: int = mini(needed, mini(available, space))
	if take <= 0:
		return false
	if not _consume_available_item(target_item.id, take):
		return false
	input_inventory.add_item_quantity(target_item, take)
	return true

func _get_effective_duration(recipe: ProcessorRecipe) -> float:
	var speed_mult: float = 1.0
	if ProgressionManager != null:
		speed_mult = maxf(0.1, ProgressionManager.get_processor_speed_multiplier())
	return maxf(0.1, recipe.processing_time / speed_mult)

func _check_recipe() -> void:
	if current_state != State.IDLE:
		return

	# Must have a selected recipe to process
	if selected_recipe == null or not is_recipe_unlocked(selected_recipe):
		return

	# 1. Check Input
	var input_slot = input_inventory.get_slot(0)
	if input_slot == null:
		return

	var item = input_slot.item
	var count = input_slot.count

	# 2. Check if input matches selected recipe, extra inputs exist, and output has room
	if item == selected_recipe.input_item and count >= selected_recipe.input_count:
		if _has_extra_inputs(selected_recipe) and _can_output(selected_recipe):
			_start_processing(selected_recipe)

func _find_recipe_for(item: InventoryItem, count: int) -> ProcessorRecipe:
	for r in recipes:
		if r.input_item == item and count >= r.input_count and is_recipe_unlocked(r):
			return r
	return null

func _can_output(recipe: ProcessorRecipe) -> bool:
	var slot = output_inventory.get_slot(0)
	if slot == null:
		return true # Empty slot

	if slot.item != recipe.output_item:
		return false # Wrong item

	if slot.count + recipe.output_count > output_inventory.get_max_stack_for(slot.item):
		return false # Full

	return true

func _start_processing(recipe: ProcessorRecipe) -> void:
	current_recipe = recipe
	process_duration = _get_effective_duration(recipe)
	current_state = State.PROCESSING

	# Start timer (input stays in slot - we consume on completion)
	process_timer.start(process_duration)

	play_process_animation()

func _on_process_timer_timeout() -> void:
	_try_complete_processing()

func _try_complete_processing() -> void:
	if _is_updating_inventory:
		return
	if current_recipe == null:
		_reset_to_idle()
		return

	# 1. Verify input and extra inputs still exist (player might have removed them)
	var input_slot = input_inventory.get_slot(0)
	if input_slot == null or input_slot.item != current_recipe.input_item or input_slot.count < current_recipe.input_count:
		# Input was removed - cancel gracefully
		_reset_to_idle()
		return
	if not _has_extra_inputs(current_recipe):
		_reset_to_idle()
		return

	# 2. Check output space
	if not _can_output(current_recipe):
		current_state = State.WAITING_OUTPUT
		# Stop the processing animation while waiting for output space
		if animation_player != null and animation_player.has_animation("RESET"):
			animation_player.play("RESET")
		return

	# 3. Success! Consume inputs and produce output
	var recipe = current_recipe
	_is_updating_inventory = true
	_reset_to_idle()
	input_inventory.remove_item(0, recipe.input_count)
	_consume_extra_inputs(recipe)
	output_inventory.add_item(recipe.output_item, recipe.output_count)
	_is_updating_inventory = false

	# 4. Check for next recipe
	_check_recipe()

func _reset_to_idle() -> void:
	current_state = State.IDLE
	current_recipe = null
	if process_timer != null:
		process_timer.stop()
	if animation_player != null and animation_player.has_animation("RESET"):
		animation_player.play("RESET")

## Aggregates stored input and output items for safe refund on deletion.
func get_refund_items() -> Dictionary:
	var refunds: Dictionary = {}
	for inv in [input_inventory, output_inventory]:
		if inv == null:
			continue
		var counts: Dictionary = inv.to_item_counts()
		for item_id: String in counts:
			refunds[item_id] = int(refunds.get(item_id, 0)) + int(counts[item_id])
	return refunds

# --- Signals ---

func _on_input_changed(_slot_index: int, _item: InventoryItem, _count: int) -> void:
	if _is_updating_inventory:
		return
	match current_state:
		State.IDLE:
			_check_recipe()
		State.PROCESSING, State.WAITING_OUTPUT:
			# Input changed during processing/waiting - verify it's still valid
			if not _is_current_recipe_valid():
				_reset_to_idle()

func _on_output_changed(_slot_index: int, _item: InventoryItem, _count: int) -> void:
	if _is_updating_inventory:
		return
	match current_state:
		State.IDLE:
			_check_recipe()
		State.WAITING_OUTPUT:
			# Output changed - try completing again
			_try_complete_processing()

func _is_current_recipe_valid() -> bool:
	if current_recipe == null:
		return false
	var input_slot = input_inventory.get_slot(0)
	if input_slot == null:
		return false
	return input_slot.item == current_recipe.input_item and input_slot.count >= current_recipe.input_count

# --- Visuals ---

func play_process_animation() -> void:
	if animation_player != null and animation_player.has_animation("Processing_Animation"):
		animation_player.play("Processing_Animation")

func get_save_data() -> Dictionary:
	return {
		"input_inventory": input_inventory.to_save_data(),
		"output_inventory": output_inventory.to_save_data(),
		"current_state": current_state,
		"process_time_left": process_timer.time_left if process_timer else 0.0,
		"current_recipe_id": _get_recipe_id(current_recipe),
		"selected_recipe_id": _get_recipe_id(selected_recipe),
		"is_flipped": is_flipped,
		"center_tile_x": center_tile.x,
		"center_tile_y": center_tile.y,
		"version": 2
	}

func load_save_data(data: Dictionary) -> void:
	if data.has("input_inventory"):
		input_inventory.from_save_data(data["input_inventory"])
	if data.has("output_inventory"):
		output_inventory.from_save_data(data["output_inventory"])

	if data.has("is_flipped"):
		is_flipped = data["is_flipped"]

	if data.has("center_tile_x") and data.has("center_tile_y"):
		center_tile = Vector2i(data["center_tile_x"], data["center_tile_y"])

	_update_orientation()

	current_state = data.get("current_state", State.IDLE)

	# Restore selected recipe (user's choice)
	var selected_id = data.get("selected_recipe_id", "")
	if selected_id != "":
		selected_recipe = _get_recipe_by_id(selected_id)

	# Restore current recipe (in-progress processing)
	var recipe_id = data.get("current_recipe_id", "")
	if recipe_id != "":
		current_recipe = _get_recipe_by_id(recipe_id)
		if current_recipe:
			process_duration = _get_effective_duration(current_recipe)

	# Resume processing if we were mid-process
	if current_state == State.PROCESSING and current_recipe:
		var time_left = data.get("process_time_left", process_duration)
		# Ensure positive time
		if time_left <= 0: time_left = 0.1
		process_timer.start(time_left)
		play_process_animation()
	elif current_state == State.WAITING_OUTPUT:
		if animation_player != null and animation_player.has_animation("RESET"):
			animation_player.play("RESET")
		# Try completing in case output is now available
		call_deferred("_try_complete_processing")

func _get_recipe_id(recipe: ProcessorRecipe) -> String:
	if recipe == null: return ""
	return recipe.resource_path

func _get_recipe_by_id(id: String) -> ProcessorRecipe:
	if id == "": return null
	if ResourceLoader.exists(id):
		return load(id) as ProcessorRecipe
	return null

# --- Dual-Role Interface (Rat Integration) ---

## Returns the tile coordinates where rats should deposit items
func get_deposit_tile() -> Vector2i:
	return get_input_tile()

## Returns the tile coordinates where rats should harvest items
func get_harvest_tile() -> Vector2i:
	return get_output_tile()

func get_input_inventory() -> ContainerInventory:
	return input_inventory

func get_output_inventory() -> ContainerInventory:
	return output_inventory

## Smart inventory access for automated agents
func get_preferred_inventory(action_type: String) -> ContainerInventory:
	if action_type == "insert":
		return input_inventory
	elif action_type == "extract":
		return output_inventory
	return output_inventory

## Compatibility for Rat "Deposit" Logic (Target: Input)
func get_container() -> ContainerInventory:
	return input_inventory
