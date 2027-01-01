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

	if SkeinManager:
		var title_lbl: Node = get_node_or_null("CenterContainer/VBoxContainer/TitleBlock/Title")
		var subtitle_lbl: Node = get_node_or_null("CenterContainer/VBoxContainer/TitleBlock/Subtitle")
		if title_lbl:
			SkeinManager.bind_text(title_lbl, "UI_START_TITLE", str(title_lbl.get("text")))
		if subtitle_lbl:
			SkeinManager.bind_text(subtitle_lbl, "UI_START_SUBTITLE", str(subtitle_lbl.get("text")))
		SkeinManager.bind_text(play_btn, "UI_START_PLAY", play_btn.text)
		SkeinManager.bind_text(settings_btn, "UI_START_SETTINGS", settings_btn.text)
		SkeinManager.bind_text(quit_btn, "UI_START_QUIT", quit_btn.text)
		if not SkeinManager.reloaded.is_connected(_refresh_controls_hint):
			SkeinManager.reloaded.connect(_refresh_controls_hint)

	_refresh_controls_hint()

	if AudioManager:
		AudioManager.stop_ambience()
		AudioManager.play_named_music(&"title_theme", -10.0, false)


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
	var move_txt: String = SkeinManager.get_ui_text("UI_HINT_MOVE", "WASD: Move") if SkeinManager else "WASD: Move"
	var inv_lbl: String = SkeinManager.get_ui_text("UI_HINT_INVENTORY", "Inventory") if SkeinManager else "Inventory"
	var int_lbl: String = SkeinManager.get_ui_text("UI_HINT_INTERACT", "Interact") if SkeinManager else "Interact"
	var dis_lbl: String = SkeinManager.get_ui_text("UI_HINT_DISMANTLE", "Dismantle") if SkeinManager else "Dismantle"
	var bld_lbl: String = SkeinManager.get_ui_text("UI_HINT_BUILD", "Build") if SkeinManager else "Build"
	controls_hint_label.text = (
		"%s  •  %s: %s  •  %s: %s  •  %s: %s  •  %s: %s"
		% [move_txt, inv_key, inv_lbl, interact_key, int_lbl, dismantle_key, dis_lbl, build_key, bld_lbl]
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
