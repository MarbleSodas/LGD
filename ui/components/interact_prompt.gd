extends Control

@onready var label: Label = $PanelContainer/MarginContainer/HBoxContainer/Label
@onready var icon: TextureRect = $PanelContainer/MarginContainer/HBoxContainer/Icon

var _raw_text: String = ""
var _action_name: StringName = &"harvest"


func _ready() -> void:
	visible = false
	if label and _raw_text.is_empty():
		_raw_text = label.text
	if SettingsManager and not SettingsManager.keybind_changed.is_connected(_on_keybind_changed):
		SettingsManager.keybind_changed.connect(_on_keybind_changed)
	_apply_formatted_text()


func _exit_tree() -> void:
	if SettingsManager and SettingsManager.keybind_changed.is_connected(_on_keybind_changed):
		SettingsManager.keybind_changed.disconnect(_on_keybind_changed)


func set_text(text: String) -> void:
	_raw_text = text
	_apply_formatted_text()


func set_action_prompt(action_name: StringName, template: String) -> void:
	_action_name = action_name
	_raw_text = template
	_apply_formatted_text()


func show_prompt() -> void:
	_apply_formatted_text()
	visible = true


func hide_prompt() -> void:
	visible = false


func _on_keybind_changed(changed_action: StringName) -> void:
	if changed_action == _action_name:
		_apply_formatted_text()


func _apply_formatted_text() -> void:
	if not label or _raw_text.is_empty():
		return
	if SettingsManager and _raw_text.begins_with("["):
		label.text = SettingsManager.format_action_prompt(_action_name, _raw_text)
	else:
		label.text = _raw_text
