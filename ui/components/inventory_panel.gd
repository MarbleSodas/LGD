extends Control

signal layout_changed

const SLIDE_DURATION: float = 0.2
const PANEL_WIDTH: float = 230.0
const RIGHT_MARGIN: float = 12.0
const DEFAULT_TOP_OFFSET: float = 12.0
const BOTTOM_MARGIN: float = 16.0
const CLOCK_GAP: float = 8.0
const TEA_ITEM_IDS: Array[String] = ["dandelion_infusion_tea", "chamomile_dandelion_tea"]
const TEA_LABELS: Dictionary = {
	"dandelion_infusion_tea": "Infusion Tea (+25% Spd)",
	"chamomile_dandelion_tea": "Chamomile Tea (+Pickup)",
}

@onready var panel: NinePatchRect = $Panel
@onready var grid: GridContainer = $Panel/MarginContainer/VBoxContainer/ScrollContainer/GridContainer
@onready var sort_button: Button = $Panel/MarginContainer/VBoxContainer/Footer/SortButton
@onready var cursor_preview: TextureRect = $HeldItemCursor
@onready var cursor_label: Label = $HeldItemCursor/CountLabel
@onready var buff_bar: PanelContainer = %BuffBar
@onready var active_buffs_label: Label = %ActiveBuffsLabel

var InventorySlotScene = preload("res://ui/components/inventory_slot.tscn")
var is_open: bool = false
var _tween: Tween
var _clock_hud: ClockHUD = null
var _buff_refresh_accum: float = 0.0

func _ready() -> void:
	add_to_group("inventory_panel")
	# Initial state: Closed (Off-screen right)
	panel.offset_left = 0.0
	panel.offset_right = PANEL_WIDTH

	_populate_slots()
	_refresh_buff_display()
	_connect_clock_hud()
	update_layout_position()

	if Inventory:
		Inventory.slots_expanded.connect(_on_slots_expanded)
		Inventory.held_item_changed.connect(_on_held_item_changed)

		# specific check in case we reloaded scene while holding something
		var held = Inventory.get_held_item()
		if held.has("item") and held.item != null:
			_on_held_item_changed(held.item, held.count)

	if ProgressionManager:
		ProgressionManager.buff_changed.connect(_refresh_buff_display)

	sort_button.pressed.connect(_on_sort_pressed)

	if SkeinManager:
		var header_lbl: Node = get_node_or_null("Panel/MarginContainer/VBoxContainer/HeaderPanel/Header")
		if header_lbl:
			SkeinManager.bind_text(header_lbl, "UI_INVENTORY_TITLE")
		SkeinManager.bind_text(sort_button, "UI_COMMON_SORT")

	cursor_preview.visible = false
	cursor_preview.size = Vector2(48, 48) # Match slot size
	cursor_preview.z_index = 100 # Ensure cursor is always on top of other UI panels
	cursor_preview.top_level = true # Render independently from parent hierarchy
	mouse_filter = MouseFilter.MOUSE_FILTER_IGNORE

func _exit_tree() -> void:
	if is_instance_valid(_clock_hud) and _clock_hud.layout_changed.is_connected(update_layout_position):
		_clock_hud.layout_changed.disconnect(update_layout_position)
	if ProgressionManager and ProgressionManager.buff_changed.is_connected(_refresh_buff_display):
		ProgressionManager.buff_changed.disconnect(_refresh_buff_display)

func _process(delta: float) -> void:
	if cursor_preview.visible:
		cursor_preview.global_position = get_global_mouse_position() - (cursor_preview.size / 2.0)
	if is_open:
		_buff_refresh_accum += delta
		if _buff_refresh_accum >= 0.5:
			_buff_refresh_accum = 0.0
			_refresh_buff_display()

func _input(event: InputEvent) -> void:
	if DevModeManager and DevModeManager.is_console_open:
		return
	if DialogueManager and DialogueManager.is_active(): return
	if event.is_action_pressed("toggle_inventory"):
		if Inventory and Inventory.is_holding_item():
			Inventory.return_held_item()
		toggle()
		return
	if is_open and event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		if Inventory and not Inventory.is_holding_item() and not Input.is_key_pressed(KEY_SHIFT):
			if _try_quick_use_slot_under_mouse():
				get_viewport().set_input_as_handled()

func _gui_input(event: InputEvent) -> void:
	# Detect clicks outside the panel when holding an item to return it
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if Inventory and Inventory.is_holding_item():
			var global_mouse = get_global_mouse_position()
			if not panel.get_global_rect().has_point(global_mouse):
				Inventory.return_held_item()
				get_viewport().set_input_as_handled()

func toggle() -> void:
	if is_open:
		close()
	else:
		open()

func open() -> void:
	if is_open: return
	is_open = true
	update_layout_position()
	_refresh_buff_display()

	if _tween: _tween.kill()
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_OUT)
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.set_parallel(true)
	# Slide in aligned with ClockHUD's right margin
	_tween.tween_property(panel, "offset_left", get_open_left_offset(), SLIDE_DURATION)
	_tween.tween_property(panel, "offset_right", get_open_right_offset(), SLIDE_DURATION)
	layout_changed.emit()

func close() -> void:
	if not is_open: return
	is_open = false

	# Force return held item when closing
	if Inventory:
		Inventory.return_held_item()

	if _tween: _tween.kill()
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_IN)
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.set_parallel(true)
	# Slide out: Left edge becomes 0 (screen edge), Right edge becomes PANEL_WIDTH
	_tween.tween_property(panel, "offset_left", 0.0, SLIDE_DURATION)
	_tween.tween_property(panel, "offset_right", PANEL_WIDTH, SLIDE_DURATION)
	layout_changed.emit()


func get_open_left_offset() -> float:
	return -(PANEL_WIDTH + RIGHT_MARGIN)


func get_open_right_offset() -> float:
	return -RIGHT_MARGIN


func get_panel_top_offset() -> float:
	return panel.offset_top if panel else DEFAULT_TOP_OFFSET


func get_panel_bottom_offset() -> float:
	return panel.offset_bottom if panel else -BOTTOM_MARGIN


func update_layout_position() -> void:
	if not panel:
		return
	_connect_clock_hud()
	var top_y: float = DEFAULT_TOP_OFFSET
	if is_instance_valid(_clock_hud) and _clock_hud.visible:
		top_y = _clock_hud.get_notification_anchor_y(CLOCK_GAP)
	panel.offset_top = top_y
	panel.offset_bottom = -BOTTOM_MARGIN
	layout_changed.emit()


func _connect_clock_hud() -> void:
	if is_instance_valid(_clock_hud):
		return
	if not is_inside_tree():
		return
	var hud: ClockHUD = get_tree().get_first_node_in_group("clock_hud") as ClockHUD
	if not hud:
		return
	_clock_hud = hud
	if not _clock_hud.layout_changed.is_connected(update_layout_position):
		_clock_hud.layout_changed.connect(update_layout_position)

func _populate_slots() -> void:
	# Clear existing slots
	for child in grid.get_children():
		child.queue_free()

	# Create slots based on inventory capacity
	var slot_count = Inventory.get_slot_count() if Inventory else 20
	for i in range(slot_count):
		_add_slot(i)

func _add_slot(index: int) -> void:
	var slot = InventorySlotScene.instantiate()
	slot.slot_index = index  # Set BEFORE add_child so _ready() has correct index
	grid.add_child(slot)
	# slot_clicked signal is no longer needed as slots handle their own input

func _on_slots_expanded(new_max: int) -> void:
	# Add new slots when inventory expands
	var current_count = grid.get_child_count()
	for i in range(current_count, new_max):
		_add_slot(i)

func _on_held_item_changed(item: InventoryItem, count: int) -> void:
	if item and count > 0:
		cursor_preview.texture = item.icon
		cursor_label.text = str(count)
		cursor_label.visible = count > 1
		cursor_preview.visible = true
		cursor_preview.global_position = get_global_mouse_position() - (cursor_preview.size / 2.0)

		# Allow clicking container slots (which are in front) but catch clicks outside (behind)
		mouse_filter = MouseFilter.MOUSE_FILTER_PASS
	else:
		cursor_preview.visible = false
		# Let mouse clicks pass through to the world when not holding anything
		mouse_filter = MouseFilter.MOUSE_FILTER_IGNORE

func _on_sort_pressed() -> void:
	if Inventory:
		Inventory.sort_inventory()


func _refresh_buff_display() -> void:
	if buff_bar == null or active_buffs_label == null:
		return
	if not ProgressionManager or ProgressionManager.active_tea_buffs.is_empty():
		buff_bar.visible = false
		active_buffs_label.text = ""
		return

	var parts: Array[String] = []
	for buff_id_v in ProgressionManager.active_tea_buffs.keys():
		var buff_id: String = String(buff_id_v)
		var mins: float = maxf(0.0, float(ProgressionManager.active_tea_buffs[buff_id_v]))
		var label: String = String(TEA_LABELS.get(buff_id, buff_id))
		parts.append("%s: %s" % [label, _format_remaining_time(mins)])
	active_buffs_label.text = "\n".join(parts)
	buff_bar.visible = true


func _format_remaining_time(game_minutes: float) -> String:
	var total_mins: int = int(ceil(game_minutes))
	if total_mins >= 60:
		var hrs: int = total_mins / 60
		var rem: int = total_mins % 60
		return "%dh %02dm" % [hrs, rem] if rem > 0 else "%dh" % hrs
	return "%dm" % total_mins


func _try_quick_use_slot_under_mouse() -> bool:
	if not ProgressionManager or not Inventory:
		return false
	var mouse_pos: Vector2 = get_global_mouse_position()
	if not panel.get_global_rect().has_point(mouse_pos):
		return false

	for child in grid.get_children():
		if not (child is Control):
			continue
		var slot_ctrl: Control = child
		if not slot_ctrl.get_global_rect().has_point(mouse_pos):
			continue
		if not ("slot_index" in slot_ctrl):
			return false
		var slot_idx: int = int(slot_ctrl.get("slot_index"))
		var slot_data: Variant = Inventory.get_slot(slot_idx)
		if slot_data == null or slot_data.item == null:
			return false
		var item: InventoryItem = slot_data.item
		if item.category == "Consumable" and TEA_ITEM_IDS.has(item.id):
			if ProgressionManager.activate_tea_buff(item.id):
				Inventory.remove_item(slot_idx, 1)
				_refresh_buff_display()
				return true
			return false
		return false
	return false
