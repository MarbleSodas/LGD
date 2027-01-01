extends Control

const SLIDE_DURATION: float = 0.2
const PANEL_WIDTH: float = 230.0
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
@onready var augment_grid: GridContainer = %AugmentGrid
@onready var tea_buff_label: Label = %TeaBuffLabel

var InventorySlotScene = preload("res://ui/components/inventory_slot.tscn")
var is_open: bool = false
var _tween: Tween
var _augment_buttons: Array[Button] = []
var _buff_refresh_accum: float = 0.0

func _ready() -> void:
	add_to_group("inventory_panel")
	# Initial state: Closed (Off-screen right)
	panel.offset_left = 0
	panel.offset_right = PANEL_WIDTH

	_populate_slots()
	_build_augment_slots()
	_refresh_augments_and_tea()

	if Inventory:
		Inventory.slots_expanded.connect(_on_slots_expanded)
		Inventory.held_item_changed.connect(_on_held_item_changed)

		# specific check in case we reloaded scene while holding something
		var held = Inventory.get_held_item()
		if held.has("item") and held.item != null:
			_on_held_item_changed(held.item, held.count)

	if ProgressionManager:
		ProgressionManager.buff_changed.connect(_refresh_augments_and_tea)
		ProgressionManager.progression_changed.connect(_refresh_augments_and_tea)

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

func _process(delta: float) -> void:
	if cursor_preview.visible:
		cursor_preview.global_position = get_global_mouse_position() - (cursor_preview.size / 2.0)
	if is_open:
		_buff_refresh_accum += delta
		if _buff_refresh_accum >= 0.5:
			_buff_refresh_accum = 0.0
			_refresh_tea_buff_label()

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

	if _tween: _tween.kill()
	_tween = create_tween()
	_tween.set_ease(Tween.EASE_OUT)
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.set_parallel(true)
	# Slide in: Left edge becomes -230 (width), Right edge becomes 0 (screen edge)
	_tween.tween_property(panel, "offset_left", -PANEL_WIDTH, SLIDE_DURATION)
	_tween.tween_property(panel, "offset_right", 0.0, SLIDE_DURATION)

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
	# Slide out: Left edge becomes 0 (screen edge), Right edge becomes 230 (width)
	_tween.tween_property(panel, "offset_left", 0.0, SLIDE_DURATION)
	_tween.tween_property(panel, "offset_right", PANEL_WIDTH, SLIDE_DURATION)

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


func _build_augment_slots() -> void:
	if augment_grid == null:
		return
	for child in augment_grid.get_children():
		child.queue_free()
	_augment_buttons.clear()

	var slot_count: int = ProgressionManager.MAX_AUGMENT_SLOTS if ProgressionManager else 6
	for i in range(slot_count):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(31, 31)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.expand_icon = true
		btn.tooltip_text = "Empty Augment Slot"
		var idx: int = i
		btn.pressed.connect(func() -> void: _on_augment_slot_pressed(idx))
		augment_grid.add_child(btn)
		_augment_buttons.append(btn)


func _refresh_augments_and_tea() -> void:
	if ProgressionManager and _augment_buttons.size() == ProgressionManager.MAX_AUGMENT_SLOTS:
		for i in range(_augment_buttons.size()):
			var btn: Button = _augment_buttons[i]
			var item_id: String = ""
			if i < ProgressionManager.augment_slots.size():
				item_id = ProgressionManager.augment_slots[i]
			if item_id.is_empty():
				btn.icon = null
				btn.text = "·"
				btn.tooltip_text = "Empty Augment Slot (right-click an Augment to equip)"
			else:
				var item: InventoryItem = Registries.get_item(item_id) if Registries else null
				btn.icon = item.icon if item != null else null
				btn.text = "" if btn.icon != null else item_id.substr(0, 2).to_upper()
				if item != null:
					btn.tooltip_text = "%s\n%s\nClick to unequip." % [item.display_name, item.description]
				else:
					btn.tooltip_text = "%s\nClick to unequip." % item_id
	_refresh_tea_buff_label()


func _refresh_tea_buff_label() -> void:
	if tea_buff_label == null:
		return
	if not ProgressionManager or ProgressionManager.active_tea_buffs.is_empty():
		tea_buff_label.text = "No active tea buff"
		tea_buff_label.add_theme_color_override("font_color", Color(0.52, 0.43, 0.34, 0.9))
		return

	var parts: Array[String] = []
	for buff_id_v in ProgressionManager.active_tea_buffs.keys():
		var buff_id: String = String(buff_id_v)
		var mins: float = maxf(0.0, float(ProgressionManager.active_tea_buffs[buff_id_v]))
		var label: String = String(TEA_LABELS.get(buff_id, buff_id))
		parts.append("%s: %s" % [label, _format_remaining_time(mins)])
	tea_buff_label.text = "\n".join(parts)
	tea_buff_label.add_theme_color_override("font_color", Color(0.24, 0.48, 0.22, 1.0))


func _format_remaining_time(game_minutes: float) -> String:
	var total_mins: int = int(ceil(game_minutes))
	if total_mins >= 60:
		var hrs: int = total_mins / 60
		var rem: int = total_mins % 60
		return "%dh %02dm" % [hrs, rem] if rem > 0 else "%dh" % hrs
	return "%dm" % total_mins


func _on_augment_slot_pressed(slot_idx: int) -> void:
	if not ProgressionManager or not Inventory:
		return
	if Inventory.is_holding_item():
		var held: Dictionary = Inventory.get_held_item()
		var held_item: InventoryItem = held.get("item") as InventoryItem
		var held_count: int = int(held.get("count", 0))
		if held_item != null and held_item.category == "Augment":
			var prev_id: String = ProgressionManager.augment_slots[slot_idx] if slot_idx < ProgressionManager.augment_slots.size() else ""
			if ProgressionManager.equip_augment(held_item.id, slot_idx):
				Inventory.clear_held_item_external()
				if held_count > 1:
					Inventory.set_held_item_external(held_item, held_count - 1)
				if not prev_id.is_empty() and Registries:
					var prev_item: InventoryItem = Registries.get_item(prev_id)
					if prev_item != null:
						Inventory.add_item(prev_item, 1)
				_refresh_augments_and_tea()
		return

	var removed_id: String = ProgressionManager.unequip_augment(slot_idx)
	if not removed_id.is_empty() and Registries:
		var removed_item: InventoryItem = Registries.get_item(removed_id)
		if removed_item != null:
			if not Inventory.add_item(removed_item, 1):
				ProgressionManager.equip_augment(removed_id, slot_idx)
		_refresh_augments_and_tea()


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
		if item.category == "Augment":
			if ProgressionManager.equip_augment(item.id):
				Inventory.remove_item(slot_idx, 1)
				_refresh_augments_and_tea()
				return true
			return false
		if item.category == "Consumable" and TEA_ITEM_IDS.has(item.id):
			if ProgressionManager.activate_tea_buff(item.id):
				Inventory.remove_item(slot_idx, 1)
				_refresh_augments_and_tea()
				return true
			return false
		return false
	return false
