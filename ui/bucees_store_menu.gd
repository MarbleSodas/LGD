extends PanelContainer

const BUCEE_PORTRAIT = preload("res://resources/ui/bucee_portrait.tres")

@onready var portrait_rect: TextureRect = $MarginContainer/VBoxContainer/Header/PortraitFrame/Portrait
@onready var balance_label: Label = $MarginContainer/VBoxContainer/Header/TitleBox/BalanceLabel
@onready var stock_list: VBoxContainer = $MarginContainer/VBoxContainer/StockScroll/StockList
@onready var close_button: Button = $MarginContainer/VBoxContainer/CloseButton

var current_store: BuceesStore = null
var is_open: bool = false
var _game_ui: GameUI = null


func _ready() -> void:
	add_to_group("bucees_store_menu")
	_game_ui = get_parent() as GameUI
	visible = false
	close_button.pressed.connect(close)
	if SkeinManager:
		var title_lbl: Node = get_node_or_null("MarginContainer/VBoxContainer/HeaderPanel/TitleLabel")
		if title_lbl:
			SkeinManager.bind_text(title_lbl, "UI_BUCEE_STORE_TITLE", "Bucee's Store")
		SkeinManager.bind_text(close_button, "UI_COMMON_CLOSE", "Close")
	if portrait_rect:
		portrait_rect.texture = BUCEE_PORTRAIT
	if Inventory and not Inventory.inventory_changed.is_connected(_on_inventory_changed):
		Inventory.inventory_changed.connect(_on_inventory_changed)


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
	var category: String = str(entry.get("category", ""))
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

	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_theme_constant_override("separation", 2)
	hbox.add_child(info_box)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 6)
	info_box.add_child(title_row)

	var label := Label.new()
	var display_name: String = item.display_name if item else item_id.capitalize()
	label.text = "%s ×%d" % [display_name, quantity]
	label.add_theme_color_override("font_color", Color(0.29, 0.22, 0.18, 1.0))
	label.add_theme_font_size_override("font_size", 12)
	title_row.add_child(label)

	var badge_text: String = category if not category.is_empty() else (item.category if item else "")
	if not badge_text.is_empty():
		var badge := Label.new()
		badge.text = badge_text
		badge.add_theme_font_size_override("font_size", 9)
		badge.add_theme_color_override("font_color", Color(0.99, 0.96, 0.90, 1.0))
		var badge_style := StyleBoxFlat.new()
		badge_style.bg_color = _category_badge_color(badge_text)
		badge_style.set_corner_radius_all(3)
		badge_style.content_margin_left = 5
		badge_style.content_margin_right = 5
		badge_style.content_margin_top = 1
		badge_style.content_margin_bottom = 1
		badge.add_theme_stylebox_override("normal", badge_style)
		title_row.add_child(badge)

	if item and not item.description.is_empty():
		var desc_lbl := Label.new()
		desc_lbl.text = item.description
		desc_lbl.add_theme_font_size_override("font_size", 10)
		desc_lbl.add_theme_color_override("font_color", Color(0.48, 0.37, 0.28, 1.0))
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_box.add_child(desc_lbl)

	var buy_btn := Button.new()
	buy_btn.custom_minimum_size = Vector2(104, 28)
	buy_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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


func _category_badge_color(category: String) -> Color:
	match category:
		"Decor":
			return Color(0.44, 0.56, 0.42, 1.0)
		"Utility":
			return Color(0.36, 0.50, 0.62, 1.0)
		"Rare":
			return Color(0.62, 0.40, 0.62, 1.0)
		"Holiday":
			return Color(0.76, 0.34, 0.28, 1.0)
		"Milestone":
			return Color(0.74, 0.52, 0.16, 1.0)
		_:
			return Color(0.55, 0.41, 0.30, 1.0)
