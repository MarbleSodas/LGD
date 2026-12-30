class_name BuceesStoreHotspot
extends Area2D

## Proximity-based interactable hotspot for Bucee's Store.
## Matches CozyCottageHotspot so approaching the storefront shows the standard
## keybind-aware InteractPrompt instead of drawing tile highlights.

@export var prompt_text: String = "[E] Enter Store"

@onready var interact_prompt: Control = get_node_or_null("InteractPrompt") as Control


func _ready() -> void:
	add_to_group(CozyCottageHotspot.GROUP_PROXIMITY_HOTSPOTS)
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
	var text: String = prompt_text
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
	var store: BuceesStore = get_parent() as BuceesStore
	if store:
		store.enter_store(self)


func close_interaction() -> void:
	var store: BuceesStore = get_parent() as BuceesStore
	if store:
		store.close_interaction()
