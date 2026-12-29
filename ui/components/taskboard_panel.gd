class_name TaskboardPanel
extends PanelContainer

## Quest review panel opened from the Cozy Cottage's outdoor taskboard.
## Displays active quests (with live item progress) and completed quests.

signal panel_closed

@onready var quest_list: VBoxContainer = %QuestList
@onready var empty_label: Label = %EmptyLabel
@onready var close_button: Button = %CloseButton

var is_open: bool = false
var _game_ui: GameUI = null
var _source_cottage: CozyCottage = null


func _ready() -> void:
	add_to_group("taskboard_panel")
	visible = false
	close_button.pressed.connect(close)
	if SkeinManager:
		var title_lbl: Node = get_node_or_null("MarginContainer/VBoxContainer/HeaderPanel/TitleLabel")
		if title_lbl:
			SkeinManager.bind_text(title_lbl, "UI_TASKBOARD_TITLE")
		SkeinManager.bind_text(empty_label, "UI_TASKBOARD_EMPTY", empty_label.text)
		SkeinManager.bind_text(close_button, "UI_COMMON_CLOSE", close_button.text)
	_resolve_game_ui()

	if QuestManager and not QuestManager.quest_updated.is_connected(_on_quest_changed):
		QuestManager.quest_updated.connect(_on_quest_changed)
	if QuestManager and not QuestManager.quest_completed.is_connected(_on_quest_changed):
		QuestManager.quest_completed.connect(_on_quest_changed)
	if Inventory and not Inventory.inventory_changed.is_connected(_on_inventory_changed):
		Inventory.inventory_changed.connect(_on_inventory_changed)


func _exit_tree() -> void:
	if QuestManager and QuestManager.quest_updated.is_connected(_on_quest_changed):
		QuestManager.quest_updated.disconnect(_on_quest_changed)
	if QuestManager and QuestManager.quest_completed.is_connected(_on_quest_changed):
		QuestManager.quest_completed.disconnect(_on_quest_changed)
	if Inventory and Inventory.inventory_changed.is_connected(_on_inventory_changed):
		Inventory.inventory_changed.disconnect(_on_inventory_changed)

	if is_open:
		is_open = false
		if _game_ui:
			_game_ui.set_modal_presentation(false)


func open(cottage: CozyCottage = null) -> void:
	_source_cottage = cottage
	is_open = true
	visible = true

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

	var cottage: CozyCottage = _source_cottage
	_source_cottage = null
	if is_instance_valid(cottage) and cottage.has_method("on_taskboard_closed"):
		cottage.on_taskboard_closed()

	panel_closed.emit()


func refresh() -> void:
	for child in quest_list.get_children():
		quest_list.remove_child(child)
		child.queue_free()

	var active: Dictionary = QuestManager.get_active_quests() if QuestManager else {}
	var completed: Dictionary = QuestManager.get_completed_quests() if QuestManager else {}

	var has_any: bool = not active.is_empty() or not completed.is_empty()
	empty_label.visible = not has_any

	if not active.is_empty():
		_add_section_header(SkeinManager.get_ui_text("UI_TASKBOARD_ACTIVE", "Active Quests") if SkeinManager else "Active Quests")
		for quest_id in active:
			var quest: QuestResource = QuestManager.get_quest(quest_id)
			if quest:
				_add_quest_card(quest, false)

	if not completed.is_empty():
		_add_section_header(SkeinManager.get_ui_text("UI_TASKBOARD_COMPLETED", "Completed Quests") if SkeinManager else "Completed Quests")
		for quest_id in completed:
			var quest: QuestResource = QuestManager.get_quest(quest_id)
			if quest:
				_add_quest_card(quest, true)


func _add_section_header(text: String) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", Color(0.521569, 0.368627, 0.27451, 1.0))
	label.add_theme_font_size_override("font_size", 13)
	quest_list.add_child(label)


func _add_quest_card(quest: QuestResource, is_completed: bool) -> void:
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.98, 0.941, 0.843, 0.95) if not is_completed else Color(0.93, 0.91, 0.85, 0.75)
	style.border_color = Color(0.521569, 0.368627, 0.27451, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	card.add_child(vbox)

	var title := Label.new()
	var done_prefix: String = SkeinManager.get_ui_text("UI_TASKBOARD_DONE_PREFIX", "[Done] ") if SkeinManager else "[Done] "
	title.text = (done_prefix + quest.title) if is_completed else quest.title
	title.add_theme_color_override("font_color", Color(0.29, 0.215, 0.18, 1.0))
	title.add_theme_font_size_override("font_size", 13)
	vbox.add_child(title)

	if quest.description != "":
		var desc := Label.new()
		desc.text = quest.description
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_color_override("font_color", Color(0.42, 0.33, 0.28, 1.0))
		desc.add_theme_font_size_override("font_size", 11)
		vbox.add_child(desc)

	if not is_completed and not quest.required_items.is_empty():
		for item_id in quest.required_items:
			var required_count: int = int(quest.required_items[item_id])
			var cur: int = mini(QuestManager.get_item_progress(str(item_id)), required_count)
			var item_res: InventoryItem = Registries.get_item(item_id) if Registries else null
			var item_name: String = item_res.display_name if item_res else item_id

			var req_label := Label.new()
			req_label.text = "  - %s: %d / %d" % [item_name, cur, required_count]
			req_label.add_theme_color_override("font_color", Color(0.35, 0.27, 0.22, 1.0))
			req_label.add_theme_font_size_override("font_size", 11)
			vbox.add_child(req_label)

	quest_list.add_child(card)


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI


func _on_quest_changed(_quest_id: String) -> void:
	if is_open:
		refresh()


func _on_inventory_changed(_slot: int, _item: InventoryItem, _count: int) -> void:
	if is_open:
		refresh()
