extends PanelContainer

## Panel for reviewing and turning in a quest.
##
## Requirement rows display live progress directly from the player's inventory
## and placed buildings. Required items are removed from the inventory only when
## the quest is completed.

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
		title_label.text = SkeinManager.get_ui_text("UI_NPC_QUEST_ACTION", "Quest") if SkeinManager else "Quest"
		description_label.text = ""
		status_label.text = SkeinManager.get_ui_text("UI_QUEST_NO_SELECTION", "No quest selected.") if SkeinManager else "No quest selected."
		complete_button.disabled = true
		return

	title_label.text = current_quest.title
	description_label.text = current_quest.description

	var state: int = QuestManager.get_quest_state(current_quest.id)

	for item_id in current_quest.required_items:
		var required_count: int = int(current_quest.required_items[item_id])
		var current_count: int = QuestManager.get_item_progress(str(item_id))
		var item: InventoryItem = Registries.get_item(str(item_id))

		var row: PanelContainer = QuestRequirementRowScene.instantiate()
		grid_container.add_child(row)
		row.setup(item, current_count, required_count)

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
			var full_default: String = "Make room in your inventory to claim rewards."
			status_label.text = (
				SkeinManager.get_ui_text("UI_QUEST_INVENTORY_FULL", full_default)
				if SkeinManager
				else full_default
			)
		else:
			status_label.text = ""
	elif state == QuestManager.QuestState.UNLOCKED:
		var act_default: String = "Activate this quest before turning it in."
		status_label.text = (
			SkeinManager.get_ui_text("UI_QUEST_ACTIVATE_FIRST", act_default)
			if SkeinManager
			else act_default
		)
	elif state == QuestManager.QuestState.COMPLETED:
		status_label.text = SkeinManager.get_ui_text("UI_QUEST_COMPLETED", "Quest completed.") if SkeinManager else "Quest completed."
	else:
		status_label.text = SkeinManager.get_ui_text("UI_QUEST_UNAVAILABLE", "Quest unavailable.") if SkeinManager else "Quest unavailable."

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
func notify_completion_failed(message: String = "") -> void:
	_submitting = false
	_refresh_ui()
	if message.is_empty():
		message = SkeinManager.get_ui_text("UI_QUEST_COMPLETE_FAILED", "Could not complete the quest.") if SkeinManager else "Could not complete the quest."
	status_label.text = message


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return

	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI


func _set_status(message: String) -> void:
	status_label.text = message


func _on_quest_updated(quest_id: String) -> void:
	if current_quest and quest_id == current_quest.id:
		_refresh_ui()


func _on_inventory_changed(_slot: int, _item: InventoryItem, _count: int) -> void:
	if is_open and current_quest:
		_refresh_ui()


# ------------------------------------------------------------------------------
# Signal Handlers
# ------------------------------------------------------------------------------

func _on_complete_pressed() -> void:
	if not current_quest or _submitting:
		return

	if not QuestManager.can_complete_quest(current_quest.id):
		_refresh_ui()
		_set_status(SkeinManager.get_ui_text("UI_QUEST_MISSING_ITEMS", "Still missing required items.") if SkeinManager else "Still missing required items.")
		return

	_submitting = true
	complete_button.disabled = true
	_set_status("")
	quest_submitted.emit(current_quest.id)


func _on_close_pressed() -> void:
	close()
