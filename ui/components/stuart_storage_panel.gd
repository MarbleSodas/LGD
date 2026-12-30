class_name StuartStoragePanel
extends PanelContainer

## STUART — Storage That's Universally Available, Right There.
## Aggregates Inventory + all linked Barrels with search, category filter,
## quick Withdraw (1 / 10 / Stack), and quick Deposit from Inventory.

signal panel_closed

const CATEGORIES: Array[String] = ["All", "Material", "Tool", "Consumable", "Decor", "Augment", "Misc"]

@onready var auto_pull_badge: Label = %AutoPullBadge
@onready var locked_panel: PanelContainer = %LockedPanel
@onready var locked_label: Label = %LockedLabel
@onready var controls_box: HBoxContainer = %ControlsBox
@onready var search_edit: LineEdit = %SearchEdit
@onready var category_option: OptionButton = %CategoryOption
@onready var summary_label: Label = %SummaryLabel
@onready var items_scroll: ScrollContainer = %ItemsScroll
@onready var items_list: VBoxContainer = %ItemsList
@onready var status_label: Label = %StatusLabel
@onready var close_button: Button = %CloseButton

var is_open: bool = false
var _game_ui: GameUI = null
var _search_query: String = ""
var _selected_category: String = "All"


func _ready() -> void:
	add_to_group("stuart_storage_panel")
	visible = false
	close_button.pressed.connect(close)
	if search_edit:
		search_edit.text_changed.connect(_on_search_changed)
	if category_option:
		category_option.clear()
		for cat in CATEGORIES:
			category_option.add_item(cat)
		category_option.item_selected.connect(_on_category_selected)
	if ProgressionManager:
		ProgressionManager.stuart_changed.connect(_on_state_changed)
		ProgressionManager.progression_changed.connect(_on_state_changed)
	if Inventory:
		Inventory.inventory_changed.connect(_on_inventory_changed)
	_resolve_game_ui()


func _exit_tree() -> void:
	if is_open:
		is_open = false
		if _game_ui:
			_game_ui.set_modal_presentation(false)


func open() -> void:
	is_open = true
	visible = true
	if status_label:
		status_label.text = ""
	_resolve_game_ui()
	if _game_ui:
		_game_ui.set_modal_presentation(true)
	refresh()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	if _game_ui:
		_game_ui.set_modal_presentation(false)
	panel_closed.emit()


func refresh() -> void:
	var unlocked: bool = ProgressionManager != null and ProgressionManager.is_stuart_available()
	if locked_panel:
		locked_panel.visible = not unlocked
	if controls_box:
		controls_box.visible = unlocked
	if items_scroll:
		items_scroll.visible = unlocked
	if summary_label:
		summary_label.visible = unlocked
	if auto_pull_badge:
		auto_pull_badge.visible = unlocked
		auto_pull_badge.text = "Auto-Pull Active for Crafting & Building"

	if not unlocked:
		var owner_name: String = (
			ProgressionManager.get_tinkerer_display_name()
			if ProgressionManager != null
			else "The Tinkerer"
		)
		if locked_label:
			locked_label.text = (
				"STUART is not yet unlocked.\n"
				+ "Find Field Note: STUART and research it at %s's Workshop " % owner_name
				+ "to link all your Barrels for remote access and auto-pull crafting!"
			)
		return

	var containers: Array = ProgressionManager.get_linked_containers()
	var inv_counts: Dictionary = Inventory.get_item_count_map() if Inventory else {}
	var barrel_counts: Dictionary = {}
	for container in containers:
		if container != null and container.has_method("to_item_counts"):
			var c_map: Dictionary = container.to_item_counts()
			for item_id in c_map:
				barrel_counts[item_id] = int(barrel_counts.get(item_id, 0)) + int(c_map[item_id])

	var all_ids: Dictionary = {}
	for item_id in inv_counts:
		all_ids[str(item_id)] = true
	for item_id in barrel_counts:
		all_ids[str(item_id)] = true

	var sorted_ids: Array[String] = []
	for raw_id in all_ids:
		sorted_ids.append(str(raw_id))
	sorted_ids.sort()

	if summary_label:
		summary_label.text = "Linked Barrels: %d · Unique Items: %d" % [
			containers.size(),
			sorted_ids.size(),
		]

	_clear_list()
	var query_lower: String = _search_query.strip_edges().to_lower()
	var shown: int = 0

	for item_id in sorted_ids:
		var item: InventoryItem = Registries.get_item(item_id) if Registries else null
		var display_name: String = item.display_name if item else item_id.capitalize()
		var cat: String = item.category if item else "Misc"
		if _selected_category != "All" and cat != _selected_category:
			continue
		if not query_lower.is_empty():
			if (
				not display_name.to_lower().contains(query_lower)
				and not item_id.to_lower().contains(query_lower)
			):
				continue

		var inv_qty: int = int(inv_counts.get(item_id, 0))
		var barrel_qty: int = int(barrel_counts.get(item_id, 0))
		items_list.add_child(_build_item_row(item_id, item, inv_qty, barrel_qty))
		shown += 1

	if shown == 0:
		var empty_lbl := Label.new()
		empty_lbl.text = (
			"No items match your filter."
			if not sorted_ids.is_empty()
			else "Your Inventory and linked Barrels are empty."
		)
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_color_override("font_color", Color(0.5, 0.4, 0.32, 1.0))
		items_list.add_child(empty_lbl)


func _build_item_row(
	item_id: String,
	item: InventoryItem,
	inv_qty: int,
	barrel_qty: int
) -> Control:
	var row_panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.98, 0.94, 0.85, 0.95)
	style.border_color = Color(0.58, 0.42, 0.30, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	row_panel.add_theme_stylebox_override("panel", style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	row_panel.add_child(hbox)

	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(24, 24)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if item and item.icon:
		icon.texture = item.icon
	hbox.add_child(icon)

	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_theme_constant_override("separation", 1)
	hbox.add_child(info_box)

	var name_lbl := Label.new()
	name_lbl.text = item.display_name if item else item_id.capitalize()
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", Color(0.26, 0.18, 0.14, 1.0))
	info_box.add_child(name_lbl)

	var count_lbl := Label.new()
	count_lbl.text = "Inv: %d | Barrels: %d | Total: %d" % [
		inv_qty,
		barrel_qty,
		inv_qty + barrel_qty,
	]
	count_lbl.add_theme_font_size_override("font_size", 10)
	count_lbl.add_theme_color_override("font_color", Color(0.46, 0.34, 0.25, 1.0))
	info_box.add_child(count_lbl)

	var stack_amt: int = item.max_stack if item else 400
	var btn_1 := _make_row_btn("-1", barrel_qty > 0, func() -> void: _withdraw(item_id, 1))
	var btn_10 := _make_row_btn("-10", barrel_qty > 0, func() -> void: _withdraw(item_id, 10))
	var btn_stk := _make_row_btn(
		"-Stack",
		barrel_qty > 0,
		func() -> void: _withdraw(item_id, mini(barrel_qty, stack_amt))
	)
	var btn_dep := _make_row_btn(
		"+Deposit",
		inv_qty > 0,
		func() -> void: _deposit(item_id, inv_qty)
	)
	hbox.add_child(btn_1)
	hbox.add_child(btn_10)
	hbox.add_child(btn_stk)
	hbox.add_child(btn_dep)

	return row_panel


func _make_row_btn(label_txt: String, enabled: bool, on_press: Callable) -> Button:
	var btn := Button.new()
	btn.text = label_txt
	btn.custom_minimum_size = Vector2(46, 24)
	btn.disabled = not enabled
	btn.add_theme_font_size_override("font_size", 10)
	btn.pressed.connect(on_press)
	return btn


func _withdraw(item_id: String, requested: int) -> void:
	if requested <= 0 or ProgressionManager == null or Inventory == null:
		return
	var item: InventoryItem = Registries.get_item(item_id) if Registries else null
	if item == null:
		return

	var remaining: int = requested
	var moved: int = 0
	for container in ProgressionManager.get_linked_containers():
		if remaining <= 0:
			break
		if container == null or not ("slot_count" in container):
			continue
		for slot_idx in range(int(container.slot_count)):
			if remaining <= 0:
				break
			var slot: Variant = container.get_slot(slot_idx)
			if slot == null or slot.item == null or slot.item.id != item_id:
				continue
			var take: int = mini(remaining, int(slot.count))
			var added: int = Inventory.add_item_quantity(item, take)
			if added > 0:
				container.remove_item(slot_idx, added)
				remaining -= added
				moved += added
			if added < take:
				remaining = 0
				break

	if moved > 0:
		_set_status("Withdrew %d %s." % [moved, item.display_name])
	else:
		_set_status("Inventory full or no %s in Barrels." % item.display_name)
	refresh()


func _deposit(item_id: String, requested: int) -> void:
	if requested <= 0 or ProgressionManager == null or Inventory == null:
		return
	var item: InventoryItem = Registries.get_item(item_id) if Registries else null
	if item == null:
		return
	var containers: Array = ProgressionManager.get_linked_containers()
	if containers.is_empty():
		_set_status("No linked Barrels placed yet.")
		return

	var remaining: int = mini(requested, Inventory.count_item(item_id))
	var moved: int = 0
	for container in containers:
		if remaining <= 0:
			break
		if container == null or not container.has_method("add_item_quantity"):
			continue
		var added: int = int(container.add_item_quantity(item, remaining))
		if added > 0:
			Inventory.consume_item(item_id, added)
			remaining -= added
			moved += added

	if moved > 0:
		_set_status("Deposited %d %s to linked Barrels." % [moved, item.display_name])
	else:
		_set_status("Linked Barrels are full.")
	refresh()


func _on_search_changed(new_text: String) -> void:
	_search_query = new_text
	if is_open:
		refresh()


func _on_category_selected(index: int) -> void:
	if index >= 0 and index < CATEGORIES.size():
		_selected_category = CATEGORIES[index]
	if is_open:
		refresh()


func _on_state_changed() -> void:
	if is_open:
		refresh()


func _on_inventory_changed(_slot: int = -1, _item: InventoryItem = null, _count: int = 0) -> void:
	if is_open:
		refresh()


func _clear_list() -> void:
	if not items_list:
		return
	for child in items_list.get_children():
		items_list.remove_child(child)
		child.queue_free()


func _set_status(message: String) -> void:
	if status_label:
		status_label.text = message


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI
