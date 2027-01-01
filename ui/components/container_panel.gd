extends Control

const SLIDE_DURATION: float = 0.2
const PANEL_WIDTH: float = 230.0

@onready var panel: NinePatchRect = $Panel
@onready var container_grid: GridContainer = $Panel/MarginContainer/VBoxContainer/ScrollContainer/GridContainer
@onready var title_label: Label = $Panel/MarginContainer/VBoxContainer/HeaderPanel/TitleLabel
@onready var close_button: Button = $Panel/MarginContainer/VBoxContainer/Footer/CloseButton
@onready var sort_button: Button = $Panel/MarginContainer/VBoxContainer/Footer/SortButton

var InventorySlotScene = preload("res://ui/components/inventory_slot.tscn")
var current_container: ContainerInventory = null
var source_building: Node2D = null
var is_open: bool = false
var _tween: Tween
var _game_ui: GameUI
var _inventory_panel: Control = null

func _ready() -> void:
	add_to_group("container_panel")
	_connect_inventory_panel()
	var hidden_bounds: Vector2 = _get_hidden_x_bounds()
	panel.offset_left = hidden_bounds.x
	panel.offset_right = hidden_bounds.y
	_sync_vertical_layout()

	visible = false # Hide initially
	close_button.pressed.connect(close)
	sort_button.pressed.connect(_on_sort_pressed)
	if SkeinManager:
		SkeinManager.bind_text(title_label, "UI_CONTAINER_TITLE")
		SkeinManager.bind_text(sort_button, "UI_COMMON_SORT")
		SkeinManager.bind_text(close_button, "UI_COMMON_CLOSE")
	_game_ui = get_parent() as GameUI

func _exit_tree() -> void:
	if is_instance_valid(_inventory_panel) and _inventory_panel.has_signal("layout_changed"):
		if _inventory_panel.layout_changed.is_connected(_sync_vertical_layout):
			_inventory_panel.layout_changed.disconnect(_sync_vertical_layout)

func _on_sort_pressed() -> void:
	if current_container:
		current_container.sort_inventory()

func open(container: ContainerInventory, title: String = "Container", building: Node2D = null) -> void:
	if container == null:
		return

	current_container = container
	source_building = building
	if title == "Container" and SkeinManager:
		title_label.text = SkeinManager.get_ui_text("UI_CONTAINER_TITLE", "CONTAINER").to_upper()
	else:
		title_label.text = title.to_upper()

	_populate_container_slots()

	# Ensure Inventory Panel is open first so its layout matches ClockHUD
	var inventory_panel: Node = _get_inventory_panel()
	if inventory_panel and inventory_panel.has_method("open"):
		if not inventory_panel.is_open:
			inventory_panel.open()

	_connect_inventory_panel()
	_sync_vertical_layout()
	var hidden_bounds: Vector2 = _get_hidden_x_bounds()
	if not visible:
		panel.offset_left = hidden_bounds.x
		panel.offset_right = hidden_bounds.y

	visible = true
	is_open = true

	if _game_ui:
		_game_ui.set_modal_presentation(true, SLIDE_DURATION * 0.5)
	else:
		push_warning("ContainerPanel: GameUI parent was not found.")

	# Animate slide out to the left of InventoryPanel
	if _tween: _tween.kill()
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_OUT)
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.set_parallel(true)

	var overlap_offset: float = 4.0
	var target_right: float = hidden_bounds.x + overlap_offset
	var target_left: float = target_right - PANEL_WIDTH

	_tween.tween_property(panel, "offset_left", target_left, SLIDE_DURATION)
	_tween.tween_property(panel, "offset_right", target_right, SLIDE_DURATION)

func close() -> void:
	if not is_open: return
	is_open = false
	current_container = null

	if source_building and source_building.has_method("on_ui_closed"):
		source_building.on_ui_closed()
	source_building = null

	# Return any held item to player inventory
	if Inventory and Inventory.is_holding_item():
		Inventory.return_held_item()

	# Close Inventory Panel along with the container panel
	var inventory_panel: Node = _get_inventory_panel()
	if inventory_panel and inventory_panel.has_method("close"):
		inventory_panel.close()

	if _game_ui:
		_game_ui.set_modal_presentation(false, SLIDE_DURATION * 0.5)

	if _tween: _tween.kill()
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_IN)
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.set_parallel(true)

	var hidden_bounds: Vector2 = _get_hidden_x_bounds()
	_tween.tween_property(panel, "offset_left", hidden_bounds.x, SLIDE_DURATION)
	_tween.tween_property(panel, "offset_right", hidden_bounds.y, SLIDE_DURATION)
	_tween.tween_callback(func(): visible = false)

func _connect_inventory_panel() -> void:
	if is_instance_valid(_inventory_panel):
		return
	var inv: Control = _get_inventory_panel() as Control
	if not inv:
		return
	_inventory_panel = inv
	if _inventory_panel.has_signal("layout_changed") and not _inventory_panel.layout_changed.is_connected(_sync_vertical_layout):
		_inventory_panel.layout_changed.connect(_sync_vertical_layout)

func _get_hidden_x_bounds() -> Vector2:
	var inv: Node = _get_inventory_panel()
	if inv and inv.has_method("get_open_left_offset") and inv.has_method("get_open_right_offset"):
		return Vector2(float(inv.call("get_open_left_offset")), float(inv.call("get_open_right_offset")))
	return Vector2(-PANEL_WIDTH, 0.0)

func _sync_vertical_layout() -> void:
	if not panel:
		return
	var inv: Node = _get_inventory_panel()
	if inv and inv.has_method("get_panel_top_offset") and inv.has_method("get_panel_bottom_offset"):
		panel.offset_top = float(inv.call("get_panel_top_offset"))
		panel.offset_bottom = float(inv.call("get_panel_bottom_offset"))

func _get_inventory_panel() -> Node:
	var inventory_panel: Node = get_tree().get_first_node_in_group("inventory_panel")
	if not inventory_panel and get_parent():
		inventory_panel = get_parent().get_node_or_null("InventoryPanel")
	return inventory_panel

func _populate_container_slots() -> void:
	# Clear existing
	for child in container_grid.get_children():
		child.queue_free()

	if current_container == null:
		return

	for i in range(current_container.slot_count):
		var slot = InventorySlotScene.instantiate()
		slot.slot_index = i
		slot.target_inventory = current_container # Bind to container
		container_grid.add_child(slot)

func _input(event: InputEvent) -> void:
	if not is_open:
		return

	if event.is_action_pressed("toggle_inventory"):
		close()
		get_viewport().set_input_as_handled()
