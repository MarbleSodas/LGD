class_name StorageBuilding
extends DirectionalBuilding

## Base class for buildable storage structures (barrels, chests, etc.)
## Handles interaction and container management.

@export var storage_slots: int = 30

const GROUP_UI_LAYER: String = "ui_layer"
const GROUP_PLANTING_SYSTEM: String = "planting_system"

var container: ContainerInventory
var is_interacting: bool = false
var _current_panel: Control = null

func _ready() -> void:
	super._ready()
	# Initialize the container
	container = ContainerInventory.new(storage_slots)

# --- IO Interface for Rats ---

## Returns the tile coordinates where rats should deposit items
func get_deposit_tile() -> Vector2i:
	return get_input_tile()

## Returns the tile coordinates where rats should harvest items
func get_harvest_tile() -> Vector2i:
	return get_output_tile()

# --- Interaction ---

## Called by PlantingSystem when player interacts
func interact() -> void:
	is_interacting = true

	# Find the ContainerPanel in the UI and open it
	var ui_layer: Node = get_tree().get_first_node_in_group(GROUP_UI_LAYER)
	if ui_layer:
		var container_panel: Control = ui_layer.get_node_or_null("ContainerPanel")
		if container_panel:
			_current_panel = container_panel
			container_panel.open(container, "Storage Barrel", self) # TODO: Make title configurable
			return

	# Fallback search if group not set
	var current_scene: Node = get_tree().current_scene
	var ui: Node = current_scene.get_node_or_null("UI")
	if ui:
		var panel: Control = ui.get_node_or_null("ContainerPanel")
		if panel:
			_current_panel = panel
			panel.open(container, "Storage Barrel", self)
		else:
			print("StorageBuilding: ContainerPanel not found in UI")
	else:
		print("StorageBuilding: UI node not found in current_scene")

func close_interaction() -> void:
	if _current_panel and _current_panel.get("is_open"):
		_current_panel.close()

func on_ui_closed() -> void:
	is_interacting = false
	_current_panel = null
	_notify_interaction_manager_closed()

func _notify_interaction_manager_closed() -> void:
	var planting_system: Node = get_tree().get_first_node_in_group(GROUP_PLANTING_SYSTEM)
	if not planting_system:
		var root: Node = get_tree().current_scene
		if root.has_node("PlantingSystem"):
			planting_system = root.get_node("PlantingSystem")

	if planting_system and planting_system.interaction_manager:
		planting_system.interaction_manager.on_building_closed(self)

func get_container() -> ContainerInventory:
	return container

## Aggregates all stored items for safe refund on deletion.
func get_refund_items() -> Dictionary:
	var refunds: Dictionary = {}
	if not container:
		return refunds
	for i in range(container.slot_count):
		var slot: Variant = container.get_slot(i)
		if slot != null and slot.item != null and int(slot.count) > 0:
			var item_id: String = slot.item.id
			refunds[item_id] = int(refunds.get(item_id, 0)) + int(slot.count)
	return refunds

## Returns true if the container has any items to harvest
func is_harvest_ready() -> bool:
	if not container: return false
	return not container.is_empty()

## Harvest items from the container (up to max_amount)
## Returns dictionary with harvested items: { "item_id": id, "amount": amt, "extra_items": [...] }
func harvest(max_amount: int = 10) -> Dictionary:
	if not container or container.is_empty():
		return {}

	var harvested_items: Array[Dictionary] = []
	var remaining: int = max_amount

	for i in range(container.slot_count):
		if remaining <= 0:
			break

		var slot: Variant = container.get_slot(i)
		if slot == null:
			continue

		var available: int = slot.count
		var take_amount: int = mini(available, remaining)
		var item_id: String = slot.item.id

		container.remove_item(i, take_amount)

		harvested_items.append({"item_id": item_id, "amount": take_amount})
		remaining -= take_amount

	if harvested_items.is_empty():
		return {}

	# Format result
	var result: Dictionary = {
		"item_id": harvested_items[0]["item_id"],
		"amount": harvested_items[0]["amount"]
	}

	if harvested_items.size() > 1:
		result["extra_items"] = harvested_items.slice(1)

	return result

# ------------------------------------------------------------------------------
# Save/Load Support
# ------------------------------------------------------------------------------

# These are called by PlantingSystem during save/load

func get_save_data() -> Dictionary:
	return {
		"container": container.to_save_data(),
		"is_flipped": is_flipped,
		"center_tile_x": center_tile.x,
		"center_tile_y": center_tile.y,
		"version": 2
	}

func load_save_data(data: Dictionary) -> void:
	if data.has("container"):
		container.from_save_data(data["container"])

	if data.has("is_flipped"):
		is_flipped = data["is_flipped"]

	if data.has("center_tile_x") and data.has("center_tile_y"):
		center_tile = Vector2i(data["center_tile_x"], data["center_tile_y"])

	# Update orientation (for visuals and logic)
	_update_orientation()
