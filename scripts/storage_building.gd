class_name StorageBuilding
extends BuildingBase

## Base class for buildable storage structures (barrels, chests, etc.)
## Handles interaction and container management.

@export var storage_slots: int = 30
@export var container_title: String = "Storage Barrel"

var container: ContainerInventory


func _ready() -> void:
	super._ready()
	add_to_group("storage_barrel")
	container = ContainerInventory.new(storage_slots)
	container.wish_crate_enabled = true


func get_menu_node() -> Control:
	var ui_layer: Node = get_tree().get_first_node_in_group(GROUP_UI_LAYER)
	if ui_layer:
		var panel: Control = ui_layer.get_node_or_null("ContainerPanel") as Control
		if panel:
			return panel
	var current_scene: Node = get_tree().current_scene
	if current_scene:
		var ui: Node = current_scene.get_node_or_null("UI")
		if ui:
			return ui.get_node_or_null("ContainerPanel") as Control
	return null


func _open_menu(menu: Control) -> void:
	menu.open(container, container_title, self)


func get_harvest_inventory() -> ContainerInventory:
	return container


func get_container() -> ContainerInventory:
	return container


## Aggregates all stored items for safe refund on deletion.
func get_refund_items() -> Dictionary:
	return container.to_item_counts() if container else {}


# ------------------------------------------------------------------------------
# Save/Load Support
# ------------------------------------------------------------------------------

func get_save_data() -> Dictionary:
	var data: Dictionary = get_base_save_data()
	data["container"] = container.to_save_data()
	return data


func load_save_data(data: Dictionary) -> void:
	if data.has("container"):
		container.from_save_data(data["container"])
	load_base_save_data(data)
