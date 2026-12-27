extends Control

@onready var world_list_panel: CanvasLayer = $WorldListPanel
@onready var settings_panel: Control = $SettingsPanel
@onready var play_btn: Button = $CenterContainer/VBoxContainer/MenuCard/MarginContainer/ButtonStack/PlayButton
@onready var settings_btn: Button = $CenterContainer/VBoxContainer/MenuCard/MarginContainer/ButtonStack/SettingsButton
@onready var quit_btn: Button = $CenterContainer/VBoxContainer/MenuCard/MarginContainer/ButtonStack/QuitButton
@onready var controls_hint_label: Label = $ControlsHintBar/ControlsHintLabel


func _ready() -> void:
	play_btn.pressed.connect(_on_play_pressed)
	settings_btn.pressed.connect(_on_settings_pressed)
	quit_btn.pressed.connect(_on_quit_pressed)

	world_list_panel.hide()
	settings_panel.hide()

	if SettingsManager and not SettingsManager.keybind_changed.is_connected(_on_keybind_changed):
		SettingsManager.keybind_changed.connect(_on_keybind_changed)

	_refresh_controls_hint()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if settings_panel.visible:
			return
		if world_list_panel.visible:
			world_list_panel.hide()
			get_viewport().set_input_as_handled()


func _refresh_controls_hint() -> void:
	var inv_key := "Tab"
	var interact_key := "E"
	var dismantle_key := "F"
	var build_key := "Q"
	if SettingsManager:
		inv_key = SettingsManager.get_action_key_label(&"toggle_inventory")
		interact_key = SettingsManager.get_action_key_label(&"harvest")
		dismantle_key = SettingsManager.get_action_key_label(&"toggle_delete_mode")
		build_key = SettingsManager.get_action_key_label(&"toggle_build_menu")
	controls_hint_label.text = (
		"WASD: Move  •  %s: Inventory  •  %s: Interact  •  %s: Dismantle  •  %s: Build"
		% [inv_key, interact_key, dismantle_key, build_key]
	)


func _on_keybind_changed(_action_name: StringName) -> void:
	_refresh_controls_hint()


func _on_play_pressed() -> void:
	world_list_panel.show()
	world_list_panel.refresh_list()


func _on_settings_pressed() -> void:
	settings_panel.open()


func _on_quit_pressed() -> void:
	get_tree().quit()
