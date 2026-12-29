class_name CozyCottageHotspot
extends Area2D

## Interactable hotspot on the Cozy Cottage (either the front door or the outdoor taskboard).
## Discovered by player proximity in InteractionManager (similar to CottageInterior)
## so each hotspot shows its own prompt without drawing a tile highlight.

const GROUP_PROXIMITY_HOTSPOTS: String = "proximity_interact_hotspots"

@export_enum("door", "taskboard") var hotspot_type: String = "door"
@export var prompt_text: String = "[E] Enter House"

@onready var interact_prompt: Control = get_node_or_null("InteractPrompt") as Control


func _ready() -> void:
	add_to_group(GROUP_PROXIMITY_HOTSPOTS)
	_refresh_prompt_text()
	if interact_prompt and interact_prompt.has_method("hide_prompt"):
		interact_prompt.hide_prompt()
	if SettingsManager and not SettingsManager.keybind_changed.is_connected(_on_keybind_changed):
		SettingsManager.keybind_changed.connect(_on_keybind_changed)


func _on_keybind_changed(action_name: StringName) -> void:
	if action_name == &"harvest":
		_refresh_prompt_text()


func _refresh_prompt_text() -> void:
	if not interact_prompt or not interact_prompt.has_method("set_text"):
		return
	var text := prompt_text
	if SettingsManager and SettingsManager.has_method("format_action_prompt"):
		text = SettingsManager.format_action_prompt(&"harvest", prompt_text)
	interact_prompt.set_text(text)


func on_hover_enter() -> void:
	if interact_prompt and interact_prompt.has_method("show_prompt"):
		interact_prompt.show_prompt()


func on_hover_exit() -> void:
	if interact_prompt and interact_prompt.has_method("hide_prompt"):
		interact_prompt.hide_prompt()


func interact() -> void:
	var cottage: CozyCottage = get_parent() as CozyCottage
	if not cottage:
		return
	if hotspot_type == "door":
		cottage.enter_house(self)
	elif hotspot_type == "taskboard":
		cottage.open_taskboard(self)


func close_interaction() -> void:
	var cottage: CozyCottage = get_parent() as CozyCottage
	if not cottage:
		return
	if hotspot_type == "taskboard":
		cottage.close_taskboard(self)
	else:
		cottage.notify_hotspot_closed(self)
