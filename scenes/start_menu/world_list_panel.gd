extends CanvasLayer

# Preloads
const WORLD_ITEM_SCENE = preload("res://scenes/start_menu/world_list_item.tscn")
const WORLD_SCENE_PATH = "res://scenes/world/world.tscn"

# Nodes
@onready var world_container = $Control/Panel/MarginContainer/VBoxContainer/ScrollContainer/WorldList
@onready var new_world_dialog = $Control/NewWorldDialog
@onready var delete_confirm_dialog = $Control/DeleteConfirmDialog

# State
var world_to_delete_id: String = ""

func _ready() -> void:
	new_world_dialog.hide()
	# DeleteConfirmDialog hides itself on ready

	# Connect top-level buttons
	$Control/Panel/MarginContainer/VBoxContainer/HeaderPanel/Header/CloseButton.pressed.connect(hide)
	$Control/Panel/MarginContainer/VBoxContainer/Footer/NewWorldButton.pressed.connect(_on_new_world_pressed)

	# Connect dialog signals
	new_world_dialog.confirmed.connect(_on_create_confirmed)

	# Connect Delete Dialog signals
	delete_confirm_dialog.confirmed.connect(_on_delete_confirmed)
	delete_confirm_dialog.cancelled.connect(func(): world_to_delete_id = "")

	if SkeinManager:
		var title_lbl: Node = get_node_or_null("Control/Panel/MarginContainer/VBoxContainer/HeaderPanel/Header/Title")
		var new_btn: Node = get_node_or_null("Control/Panel/MarginContainer/VBoxContainer/Footer/NewWorldButton")
		if title_lbl:
			SkeinManager.bind_text(title_lbl, "UI_START_SELECT_WORLD")
		if new_btn:
			SkeinManager.bind_text(new_btn, "UI_START_NEW_WORLD")
		var nwd_lbl: Node = new_world_dialog.get_node_or_null("VBoxContainer/Label")
		var nwd_input: Node = new_world_dialog.get_node_or_null("VBoxContainer/NameInput")
		var nwd_cancel: Node = new_world_dialog.get_node_or_null("VBoxContainer/HBoxContainer/CancelButton")
		var nwd_create: Node = new_world_dialog.get_node_or_null("VBoxContainer/HBoxContainer/CreateButton")
		if nwd_lbl:
			SkeinManager.bind_text(nwd_lbl, "UI_START_ENTER_WORLD_NAME")
		if nwd_input:
			SkeinManager.bind_text(nwd_input, "UI_START_WORLD_PLACEHOLDER", "", "placeholder_text")
		if nwd_cancel:
			SkeinManager.bind_text(nwd_cancel, "UI_START_CANCEL")
		if nwd_create:
			SkeinManager.bind_text(nwd_create, "UI_START_CREATE")
		var dcd_lbl: Node = delete_confirm_dialog.get_node_or_null("DialogPanel/VBoxContainer/Label")
		var dcd_cancel: Node = delete_confirm_dialog.get_node_or_null("DialogPanel/VBoxContainer/HBoxContainer/CancelButton")
		var dcd_delete: Node = delete_confirm_dialog.get_node_or_null("DialogPanel/VBoxContainer/HBoxContainer/DeleteButton")
		if dcd_lbl:
			SkeinManager.bind_text(dcd_lbl, "UI_START_DELETE_CONFIRM")
		if dcd_cancel:
			SkeinManager.bind_text(dcd_cancel, "UI_START_CANCEL")
		if dcd_delete:
			SkeinManager.bind_text(dcd_delete, "UI_START_DELETE")

func refresh_list() -> void:
	# Clear existing - Use remove_child to instantly detach from tree before freeing
	for child in world_container.get_children():
		world_container.remove_child(child)
		child.queue_free()

	# Fetch worlds
	var worlds = SaveManager.get_all_worlds()

	# Create items
	for data in worlds:
		var item = WORLD_ITEM_SCENE.instantiate()
		world_container.add_child(item)
		item.setup(data)
		item.load_requested.connect(_on_load_world)
		item.delete_requested.connect(_on_delete_request)

	# Check limit for New World button
	var new_btn = $Control/Panel/MarginContainer/VBoxContainer/Footer/NewWorldButton
	new_btn.disabled = (worlds.size() >= 10)
	if new_btn.disabled:
		new_btn.modulate = Color(0.5, 0.5, 0.5) # Dim it
	else:
		new_btn.modulate = Color(1, 1, 1)

func _on_new_world_pressed() -> void:
	new_world_dialog.show_dialog()

func _on_create_confirmed(world_name: String) -> void:
	if world_name.length() > 20:
		world_name = world_name.substr(0, 20)

	var id = SaveManager.create_world(world_name)
	if id != "":
		_on_load_world(id)
	else:
		pass

func _on_load_world(world_id: String) -> void:
	# Record this world as most recently played before loading
	SaveManager.touch_last_played(world_id)
	GameState.set_current_world(world_id, "Loading...")
	get_tree().change_scene_to_file(WORLD_SCENE_PATH)

func _on_delete_request(world_id: String, world_name: String) -> void:
	world_to_delete_id = world_id
	var default_confirm: String = "Delete '%s'?\nThis cannot be undone."
	var tpl: String = (
		SkeinManager.get_ui_text("UI_START_DELETE_CONFIRM", default_confirm)
		if SkeinManager
		else default_confirm
	)
	var msg: String = tpl % world_name if tpl.contains("%s") else tpl
	delete_confirm_dialog.show_confirm(msg)

func _on_delete_confirmed() -> void:
	if world_to_delete_id != "":
		SaveManager.delete_world(world_to_delete_id)
		world_to_delete_id = ""
		refresh_list()
