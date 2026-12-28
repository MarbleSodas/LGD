extends PanelContainer

## Panel for depositing items required for a quest.
##
## Requirement rows are read-only. Deposits are explicit button presses (or a
## verified player-inventory drag) that consume from the inventory and record
## the quest deposit transactionally.

signal quest_submitted(quest_id: String)
signal panel_closed

@onready var title_label: Label = %TitleLabel
@onready var description_label: Label = %DescriptionLabel
@onready var status_label: Label = %StatusLabel
@onready var grid_container: GridContainer = %GridContainer
@onready var complete_button: Button = %CompleteButton
@onready var close_button: Button = %CloseButton

const QuestRequirementRowScene = preload("res://ui/components/quest_requirement_row.tscn")

var current_quest: QuestResource = null
var is_open: bool = false
var _game_ui: GameUI
var _submitting: bool = false


func _ready() -> void:
	add_to_group("quest_panel")
	complete_button.pressed.connect(_on_complete_pressed)
	close_button.pressed.connect(_on_close_pressed)
	if SkeinManager:
		SkeinManager.bind_text(complete_button, "UI_COMMON_COMPLETE")
		SkeinManager.bind_text(close_button, "UI_COMMON_CLOSE")
	complete_button.disabled = true
	_resolve_game_ui()

	if QuestManager and not QuestManager.quest_updated.is_connected(_on_quest_updated):
		QuestManager.quest_updated.connect(_on_quest_updated)
	if Inventory and not Inventory.inventory_changed.is_connected(_on_inventory_changed):
		Inventory.inventory_changed.connect(_on_inventory_changed)


func _exit_tree() -> void:
	if QuestManager and QuestManager.quest_updated.is_connected(_on_quest_updated):
		QuestManager.quest_updated.disconnect(_on_quest_updated)
	if Inventory and Inventory.inventory_changed.is_connected(_on_inventory_changed):
		Inventory.inventory_changed.disconnect(_on_inventory_changed)

	# Never leave the player movement-locked if the panel is freed while open.
	if is_open:
		is_open = false
		if _game_ui:
			_game_ui.set_modal_presentation(false)


## Initializes and opens the panel. The caller is responsible for activating
## the quest first (see NPCBase._handle_quest_action()).
func setup(quest: QuestResource) -> void:
	current_quest = quest
	is_open = true
	_submitting = false
	visible = true

	_resolve_game_ui()
	if _game_ui:
		_game_ui.set_modal_presentation(true)
	else:
		push_warning("QuestDepositPanel: GameUI was not found; movement will not lock.")

	_refresh_ui()


## Updates the UI elements based on current quest and inventory state.
func _refresh_ui() -> void:
	for child in grid_container.get_children():
		grid_container.remove_child(child)
		child.queue_free()

	if not current_quest:
		title_label.text = "Quest"
		description_label.text = ""
		status_label.text = "No quest selected."
		complete_button.disabled = true
		return

	title_label.text = current_quest.title
	description_label.text = current_quest.description

	var state: int = QuestManager.get_quest_state(current_quest.id)
	var is_active: bool = state == QuestManager.QuestState.ACTIVE
	var quest_data: Dictionary = QuestManager.get_active_quests().get(current_quest.id, {})
	var deposited_items: Dictionary = quest_data.get("current_items", {})

	for item_id in current_quest.required_items:
		var required_count: int = int(current_quest.required_items[item_id])
		var current_count: int = int(deposited_items.get(item_id, 0))
		var available: int = Inventory.count_item(item_id) if is_active else 0
		var item: InventoryItem = Registries.get_item(item_id)

		var row: PanelContainer = QuestRequirementRowScene.instantiate()
		grid_container.add_child(row)
		row.deposit_requested.connect(_on_deposit_requested)
		row.setup(item, current_count, required_count, available)

	for buildable_id in current_quest.required_buildings:
		var required_count: int = int(current_quest.required_buildings[buildable_id])
		var built_count: int = QuestManager.get_building_progress(str(buildable_id))
		var buildable: BuildableItem = Registries.get_buildable(str(buildable_id))

		var row: PanelContainer = QuestRequirementRowScene.instantiate()
		grid_container.add_child(row)
		row.setup_building(buildable, built_count, required_count)

	var block_reason: String = QuestManager.get_completion_block_reason(current_quest.id)
	if state == QuestManager.QuestState.ACTIVE:
		if block_reason == "inventory_full":
			status_label.text = "Make room in your inventory to claim rewards."
		else:
			status_label.text = ""
	elif state == QuestManager.QuestState.UNLOCKED:
		status_label.text = "Activate this quest before depositing."
	elif state == QuestManager.QuestState.COMPLETED:
		status_label.text = "Quest completed."
	else:
		status_label.text = "Quest unavailable."

	complete_button.disabled = _submitting or block_reason != ""


func close() -> void:
	if not is_open:
		return

	is_open = false
	_submitting = false

	if Inventory and Inventory.is_holding_item():
		Inventory.return_held_item()

	if _game_ui:
		_game_ui.set_modal_presentation(false)

	hide()
	panel_closed.emit()


## Called by NPCBase when QuestManager refuses completion so the player can
## retry without reopening the panel.
func notify_completion_failed(message: String = "Could not complete the quest.") -> void:
	_submitting = false
	_refresh_ui()
	status_label.text = message


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return

	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI


func _set_status(message: String) -> void:
	status_label.text = message


func _on_deposit_requested(item_id: String, amount: int) -> void:
	if not current_quest or not QuestManager.is_quest_active(current_quest.id):
		_set_status("This quest is not active.")
		return

	var accepted: int = QuestManager.deposit_from_inventory(current_quest.id, item_id, amount)
	_refresh_ui()
	if accepted > 0:
		_set_status("Deposited %d %s." % [accepted, item_id])
	else:
		_set_status("No %s available to deposit." % item_id)


func _on_quest_updated(quest_id: String) -> void:
	if current_quest and quest_id == current_quest.id:
		_refresh_ui()


func _on_inventory_changed(_slot: int, _item: InventoryItem, _count: int) -> void:
	if is_open and current_quest:
		_refresh_ui()


# ------------------------------------------------------------------------------
# Drag and Drop Handling
# ------------------------------------------------------------------------------

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	if data.get("source", "") != "player_inventory":
		return false
	if not current_quest or not QuestManager.is_quest_active(current_quest.id):
		return false

	var dropped_item: Variant = data.get("item")
	if not dropped_item is InventoryItem:
		return false
	if not current_quest.required_items.has(dropped_item.id):
		return false

	var amount: int = int(data.get("count", 0))
	if amount <= 0 or Inventory.count_item(dropped_item.id) < amount:
		return false
	return QuestManager.get_remaining_required(current_quest.id, dropped_item.id) > 0


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if not _can_drop_data(_at_position, data):
		return

	var dropped_item: InventoryItem = data["item"]
	var amount: int = int(data.get("count", 0))
	var accepted: int = QuestManager.deposit_from_inventory(current_quest.id, dropped_item.id, amount)
	_refresh_ui()
	if accepted > 0:
		_set_status("Deposited %d %s." % [accepted, dropped_item.id])


# ------------------------------------------------------------------------------
# Signal Handlers
# ------------------------------------------------------------------------------

func _on_complete_pressed() -> void:
	if not current_quest or _submitting:
		return

	if not QuestManager.can_complete_quest(current_quest.id):
		_refresh_ui()
		_set_status("Still missing required items.")
		return

	_submitting = true
	complete_button.disabled = true
	_set_status("")
	quest_submitted.emit(current_quest.id)


func _on_close_pressed() -> void:
	close()
