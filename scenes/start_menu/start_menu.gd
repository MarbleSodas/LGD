extends Control

const WORLD_SCENE_PATH: String = "res://scenes/world/world.tscn"

@onready var world_list_panel: CanvasLayer = $WorldListPanel
@onready var settings_panel: Control = $SettingsPanel
@onready var menu_card: NinePatchRect = $CenterContainer/VBoxContainer/MenuCard
@onready var button_stack: VBoxContainer = $CenterContainer/VBoxContainer/MenuCard/MarginContainer/ButtonStack
@onready var continue_btn: Button = $CenterContainer/VBoxContainer/MenuCard/MarginContainer/ButtonStack/ContinueButton
@onready var play_btn: TextureButton = $CenterContainer/VBoxContainer/MenuCard/MarginContainer/ButtonStack/PlayButton
@onready var play_label: Label = $CenterContainer/VBoxContainer/MenuCard/MarginContainer/ButtonStack/PlayButton/Label
@onready var settings_btn: Button = $CenterContainer/VBoxContainer/MenuCard/MarginContainer/ButtonStack/SettingsButton
@onready var quit_btn: Button = $CenterContainer/VBoxContainer/MenuCard/MarginContainer/ButtonStack/QuitButton
@onready var controls_hint_label: Label = $ControlsHintBar/ControlsHintLabel

var _latest_world_id: String = ""


func _ready() -> void:
	continue_btn.pressed.connect(_on_continue_pressed)
	play_btn.pressed.connect(_on_play_pressed)
	settings_btn.pressed.connect(_on_settings_pressed)
	quit_btn.pressed.connect(_on_quit_pressed)

	world_list_panel.hide()
	settings_panel.hide()

	if SettingsManager and not SettingsManager.keybind_changed.is_connected(_on_keybind_changed):
		SettingsManager.keybind_changed.connect(_on_keybind_changed)

	_refresh_continue_button()
	_update_menu_card_height()
	_refresh_controls_hint()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if settings_panel.visible:
			return
		if world_list_panel.visible:
			world_list_panel.hide()
			_refresh_continue_button()
			_update_menu_card_height()
			get_viewport().set_input_as_handled()


func _refresh_continue_button() -> void:
	_latest_world_id = ""
	if not SaveManager:
		continue_btn.visible = false
		play_label.text = "PLAY"
		return

	var worlds: Array[Dictionary] = SaveManager.get_all_worlds()
	if worlds.is_empty():
		continue_btn.visible = false
		play_label.text = "PLAY"
		return

	var latest: Dictionary = worlds[0]
	_latest_world_id = String(latest.get("id", ""))
	var world_name: String = String(latest.get("name", "World"))
	if world_name.length() > 14:
		world_name = world_name.substr(0, 13) + "…"
	continue_btn.text = "Continue (%s)" % world_name
	continue_btn.visible = not _latest_world_id.is_empty()
	play_label.text = "WORLDS" if continue_btn.visible else "PLAY"


func _update_menu_card_height() -> void:
	# NinePatchRect does not auto-fit to child MarginContainer height by itself.
	var height: float = 224.0 if continue_btn.visible else 178.0
	menu_card.custom_minimum_size = Vector2(264.0, height)


func _refresh_controls_hint() -> void:
	var inv_key := "E"
	var interact_key := "F"
	var dismantle_key := "G"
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


func _on_continue_pressed() -> void:
	if _latest_world_id.is_empty():
		_on_play_pressed()
		return
	if GameState:
		GameState.set_current_world(_latest_world_id, "Loading...")
	get_tree().change_scene_to_file(WORLD_SCENE_PATH)


func _on_play_pressed() -> void:
	world_list_panel.show()
	world_list_panel.refresh_list()


func _on_settings_pressed() -> void:
	settings_panel.open()


func _on_quit_pressed() -> void:
	get_tree().quit()
