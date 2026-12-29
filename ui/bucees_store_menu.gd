extends Control

const BUCEE_PORTRAIT = preload("res://resources/ui/bucee_portrait.tres")

@onready var portrait_rect: TextureRect = $Panel/MarginContainer/VBoxContainer/Header/PortraitFrame/Portrait
@onready var balance_label: Label = $Panel/MarginContainer/VBoxContainer/Header/TitleBox/BalanceLabel
@onready var stock_list: VBoxContainer = $Panel/MarginContainer/VBoxContainer/StockScroll/StockList
@onready var close_button: Button = $Panel/MarginContainer/VBoxContainer/Footer/CloseButton

var current_store: BuceesStore = null
var is_open: bool = false
var _game_ui: GameUI = null


func _ready() -> void:
	add_to_group("bucees_store_menu")
	_game_ui = get_parent() as GameUI
	visible = false
	close_button.pressed.connect(close)
	if SkeinManager:
		var title_lbl: Node = get_node_or_null("Panel/MarginContainer/VBoxContainer/Header/TitleBox/TitleLabel")
		if title_lbl:
			SkeinManager.bind_text(title_lbl, "UI_BUCEE_STORE_TITLE", "Bucee's Store")
		SkeinManager.bind_text(close_button, "UI_COMMON_CLOSE", "Close")
	if portrait_rect:
		portrait_rect.texture = BUCEE_PORTRAIT
	if Inventory and not Inventory.inventory_changed.is_connected(_on_inventory_changed):
		Inventory.inventory_changed.connect(_on_inventory_changed)


func _unhandled_input(event: InputEvent) -> void:
	if is_open and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func open(store: BuceesStore) -> void:
	if current_store and is_instance_valid(current_store) and current_store.stock_updated.is_connected(_refresh):
		current_store.stock_updated.disconnect(_refresh)
	current_store = store
	if current_store and not current_store.stock_updated.is_connected(_refresh):
		current_store.stock_updated.connect(_refresh)
	is_open = true
	visible = true
	if _game_ui:
		_game_ui.set_modal_presentation(true, 0.12)
	_refresh()


func close() -> void:
	if not is_open:
		return
	var store: BuceesStore = current_store
	is_open = false
	visible = false
	if store and is_instance_valid(store) and store.stock_updated.is_connected(_refresh):
		store.stock_updated.disconnect(_refresh)
	current_store = null
	if _game_ui:
		_game_ui.set_modal_presentation(false, 0.12)
	if is_instance_valid(store) and store.has_method("on_ui_closed"):
		store.on_ui_closed()


func _on_inventory_changed(_slot: int = -1, _item: InventoryItem = null, _count: int = 0) -> void:
	if is_open:
		_refresh()


func _refresh() -> void:
	if not is_instance_valid(current_store):
		return
	var tufts: int = Inventory.count_item(BuceesStore.CURRENCY_ITEM_ID) if Inventory else 0
	var bal_tpl: String = SkeinManager.get_ui_text("UI_BUCEE_STORE_BALANCE", "Dandelion Tufts: %d") if SkeinManager else "Dandelion Tufts: %d"
	balance_label.text = bal_tpl % tufts

	for child in stock_list.get_children():
		child.queue_free()

	var stock: Array[Dictionary] = current_store.get_stock()
	for entry in stock:
		stock_list.add_child(_build_offer_row(entry))


func _build_offer_row(entry: Dictionary) -> Control:
	var slot_index: int = int(entry["slot_index"])
	var item_id: String = str(entry["item_id"])
	var quantity: int = int(entry["quantity"])
	var cost: int = int(entry["cost"])
	var sold_out: bool = bool(entry.get("sold_out", false))

	var row_panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.98, 0.94, 0.84, 0.95)
	style.border_color = Color(0.52, 0.37, 0.27, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	row_panel.add_theme_stylebox_override("panel", style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	row_panel.add_child(hbox)

	var item: InventoryItem = Registries.get_item(item_id) if Registries else null
	var icon_rect := TextureRect.new()
	icon_rect.custom_minimum_size = Vector2(28, 28)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if item and item.icon:
		icon_rect.texture = item.icon
	hbox.add_child(icon_rect)

	var label := Label.new()
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var display_name: String = item.display_name if item else item_id.capitalize()
	label.text = "%s ×%d" % [display_name, quantity]
	label.add_theme_color_override("font_color", Color(0.29, 0.22, 0.18, 1.0))
	hbox.add_child(label)

	var buy_btn := Button.new()
	buy_btn.custom_minimum_size = Vector2(104, 28)
	if sold_out:
		buy_btn.text = SkeinManager.get_ui_text("UI_BUCEE_STORE_SOLD_OUT", "Sold Out") if SkeinManager else "Sold Out"
		buy_btn.disabled = true
	else:
		var buy_tpl: String = SkeinManager.get_ui_text("UI_BUCEE_STORE_BUY", "Buy (%d)") if SkeinManager else "Buy (%d)"
		buy_btn.text = buy_tpl % cost
		buy_btn.disabled = not current_store.can_purchase_slot(slot_index)
		buy_btn.pressed.connect(func() -> void:
			if is_instance_valid(current_store):
				current_store.purchase_slot(slot_index)
		)
	hbox.add_child(buy_btn)

	return row_panel
