extends Control

@onready var settings_panel: Control = $SettingsPanel

func _ready() -> void:
	# Hide initially
	visible = false

	# Connect buttons
	var resume_btn: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/ResumeButton
	var settings_btn: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/SettingsButton
	var menu_btn: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/MainMenuButton
	var quit_btn: Button = $CenterContainer/Panel/MarginContainer/VBoxContainer/QuitButton
	resume_btn.pressed.connect(resume)
	settings_btn.pressed.connect(_on_settings_pressed)
	menu_btn.pressed.connect(quit_to_menu)
	quit_btn.pressed.connect(quit_game)

	if SkeinManager:
		var title_lbl: Node = get_node_or_null("CenterContainer/Panel/MarginContainer/VBoxContainer/HeaderPanel/Label")
		if title_lbl:
			SkeinManager.bind_text(title_lbl, "UI_PAUSE_TITLE", str(title_lbl.get("text")))
		SkeinManager.bind_text(resume_btn, "UI_PAUSE_RESUME", resume_btn.text)
		SkeinManager.bind_text(settings_btn, "UI_PAUSE_SETTINGS", settings_btn.text)
		SkeinManager.bind_text(menu_btn, "UI_PAUSE_RETURN_MENU", menu_btn.text)
		SkeinManager.bind_text(quit_btn, "UI_PAUSE_QUIT", quit_btn.text)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if settings_panel and settings_panel.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		resume()
		get_viewport().set_input_as_handled()

func open() -> void:
	visible = true
	get_tree().paused = true

func resume() -> void:
	if settings_panel and settings_panel.visible:
		settings_panel.close()
	visible = false
	get_tree().paused = false

func _on_settings_pressed() -> void:
	if settings_panel:
		settings_panel.open()

func quit_to_menu() -> void:
	resume() # Unpause first
	# Save game before quitting (optional but good practice, usually handled by world)
	var world = get_tree().current_scene
	if world.has_method("_save_and_quit"):
		# We don't want to quit the app, just save.
		# world.gd has _save_and_quit which quits tree.
		# world.gd has _return_to_menu which saves and changes scene.
		world._return_to_menu()
	else:
		# Fallback
		get_tree().change_scene_to_file("res://scenes/start_menu/start_menu.tscn")

func quit_game() -> void:
	resume() # Unpause first
	var world = get_tree().current_scene
	if world.has_method("_save_and_quit"):
		world._save_and_quit()
	else:
		get_tree().quit()
