extends PanelContainer

## Lightweight non-blocking HUD corner tracker showing the active quest and live progress.

@onready var title_label: Label = %TitleLabel
@onready var objectives_label: Label = %ObjectivesLabel

var _modal_hidden: bool = false
var _dialogue_hidden: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if QuestManager:
		QuestManager.quest_unlocked.connect(_on_quest_changed)
		QuestManager.quest_activated.connect(_on_quest_changed)
		QuestManager.quest_updated.connect(_on_quest_changed)
		QuestManager.quest_completed.connect(_on_quest_changed)
	if DialogueManager:
		DialogueManager.dialogue_started.connect(_on_dialogue_started)
		DialogueManager.dialogue_finished.connect(_on_dialogue_finished)
		_dialogue_hidden = DialogueManager.is_active()
	if Inventory:
		Inventory.inventory_changed.connect(_on_inventory_changed)
	refresh()


func _exit_tree() -> void:
	if Inventory and Inventory.inventory_changed.is_connected(_on_inventory_changed):
		Inventory.inventory_changed.disconnect(_on_inventory_changed)
	if QuestManager:
		if QuestManager.quest_unlocked.is_connected(_on_quest_changed):
			QuestManager.quest_unlocked.disconnect(_on_quest_changed)
		if QuestManager.quest_activated.is_connected(_on_quest_changed):
			QuestManager.quest_activated.disconnect(_on_quest_changed)
		if QuestManager.quest_updated.is_connected(_on_quest_changed):
			QuestManager.quest_updated.disconnect(_on_quest_changed)
		if QuestManager.quest_completed.is_connected(_on_quest_changed):
			QuestManager.quest_completed.disconnect(_on_quest_changed)
	if DialogueManager:
		if DialogueManager.dialogue_started.is_connected(_on_dialogue_started):
			DialogueManager.dialogue_started.disconnect(_on_dialogue_started)
		if DialogueManager.dialogue_finished.is_connected(_on_dialogue_finished):
			DialogueManager.dialogue_finished.disconnect(_on_dialogue_finished)


func set_modal_hidden(hidden: bool) -> void:
	_modal_hidden = hidden
	refresh()


func _on_dialogue_started() -> void:
	_dialogue_hidden = true
	refresh()


func _on_dialogue_finished() -> void:
	_dialogue_hidden = false
	refresh()


func _on_quest_changed(_quest_id: String) -> void:
	refresh()


func _on_inventory_changed(_slot: int, _item: InventoryItem, _count: int) -> void:
	refresh()


func refresh() -> void:
	if not QuestManager:
		visible = false
		return

	var quest: QuestResource = QuestManager.get_primary_active_quest()
	if quest == null or _modal_hidden or _dialogue_hidden:
		visible = false
		return

	visible = true
	title_label.text = quest.title

	var lines: PackedStringArray = PackedStringArray()
	var deposits: Dictionary = QuestManager.get_active_quests().get(quest.id, {}).get("current_items", {})

	for item_id in quest.required_items:
		var req: int = int(quest.required_items[item_id])
		var cur: int = mini(int(deposits.get(item_id, 0)), req)
		var item: InventoryItem = Registries.get_item(str(item_id)) if Registries else null
		var label_name: String = item.display_name if (item and item.display_name != "") else str(item_id)
		lines.append("%s: %d / %d" % [label_name, cur, req])

	for buildable_id in quest.required_buildings:
		var req: int = int(quest.required_buildings[buildable_id])
		var cur: int = mini(QuestManager.get_building_progress(str(buildable_id)), req)
		var buildable: BuildableItem = Registries.get_buildable(str(buildable_id)) if Registries else null
		var label_name: String = buildable.display_name if (buildable and buildable.display_name != "") else str(buildable_id)
		lines.append("Build %s: %d / %d" % [label_name, cur, req])

	if QuestManager.are_requirements_met(quest.id):
		if QuestManager.get_completion_block_reason(quest.id) == "inventory_full":
			lines.append("Make room in inventory, then return to Glider")
		else:
			lines.append("Return to Glider")

	objectives_label.text = "\n".join(lines)
