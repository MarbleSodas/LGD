class_name GameUI
extends CanvasLayer

## Coordinates top-level UI behavior shared by the world and modal panels.

@onready var container_panel: Control = $ContainerPanel
@onready var processor_menu: Control = $ProcessorMenu
@onready var rat_manager_panel: RatManagerPanel = $RatManagerPanel
@onready var taskboard_panel: Control = get_node_or_null("TaskboardPanel") as Control
@onready var calendar_panel: Control = get_node_or_null("CalendarPanel") as Control
@onready var herbarium_panel: Control = get_node_or_null("HerbariumPanel") as Control
@onready var bucees_store_menu: Control = get_node_or_null("BuceesStoreMenu") as Control
@onready var tinkerer_workshop_panel: Control = get_node_or_null("TinkererWorkshopPanel") as Control
@onready var stuart_storage_panel: Control = get_node_or_null("StuartStoragePanel") as Control
@onready var protection_battler_panel: Control = get_node_or_null("ProtectionBattlerPanel") as Control
@onready var companion_chess_panel: Control = get_node_or_null("CompanionChessPanel") as Control
@onready var dandeloon_ending_panel: Control = get_node_or_null("DandeloonEndingPanel") as Control
@onready var world_map_panel: Control = get_node_or_null("WorldMapPanel") as Control
@onready var waymark_hud: Control = get_node_or_null("WaymarkHUD") as Control
@onready var dev_console: Control = get_node_or_null("DevConsole") as Control
@onready var pause_menu: Control = $PauseMenu
@onready var dimming_layer: ColorRect = $DimmingLayer

var _dimming_tween: Tween
var _player: CharacterBody2D
var _is_modal_active: bool = false


func handle_cancel_request() -> bool:
	if close_topmost():
		return true

	if pause_menu and not pause_menu.visible and pause_menu.has_method("open"):
		pause_menu.call("open")
		return true

	return false


func close_topmost() -> bool:
	if _is_open(dev_console):
		dev_console.call("close")
		return true

	if DialogueManager and DialogueManager.is_active():
		DialogueManager.close_dialogue()
		return true

	if Inventory and Inventory.is_holding_item():
		Inventory.return_held_item()
		return true

	var quest_panel: Node = get_tree().get_first_node_in_group("quest_panel")
	if quest_panel and quest_panel.get("is_open") == true and quest_panel.has_method("close"):
		quest_panel.call("close")
		return true

	if _is_open(dandeloon_ending_panel):
		dandeloon_ending_panel.call("close")
		return true

	if _is_open(companion_chess_panel):
		companion_chess_panel.call("close")
		return true

	if _is_open(protection_battler_panel):
		protection_battler_panel.call("close")
		return true

	if _is_open(tinkerer_workshop_panel):
		tinkerer_workshop_panel.call("close")
		return true

	if _is_open(stuart_storage_panel):
		stuart_storage_panel.call("close")
		return true

	if _is_open(world_map_panel):
		world_map_panel.call("close")
		return true

	if _is_open(herbarium_panel):
		herbarium_panel.call("close")
		return true

	if _is_open(calendar_panel):
		calendar_panel.call("close")
		return true

	if _is_open(taskboard_panel):
		taskboard_panel.call("close")
		return true

	if _is_open(container_panel):
		container_panel.call("close")
		return true

	if _is_open(processor_menu):
		processor_menu.call("close")
		return true

	if _is_open(bucees_store_menu):
		bucees_store_menu.call("close")
		return true

	if rat_manager_panel and rat_manager_panel.visible:
		rat_manager_panel.close()
		return true

	return false


func set_modal_presentation(active: bool, transition_duration: float = 0.1) -> void:
	var state_changed: bool = active != _is_modal_active
	_is_modal_active = active
	if state_changed and AudioManager:
		AudioManager.play_named_ui(&"ui_panel_open" if active else &"ui_panel_close", -3.0, 0.03)

	_set_player_movement_enabled(not active)

	if not dimming_layer:
		return

	if _dimming_tween:
		_dimming_tween.kill()

	if active:
		if not dimming_layer.visible:
			dimming_layer.modulate.a = 0.0
		dimming_layer.visible = true

	_dimming_tween = create_tween()
	_dimming_tween.set_ease(Tween.EASE_OUT if active else Tween.EASE_IN)
	_dimming_tween.tween_property(
		dimming_layer,
		"modulate:a",
		1.0 if active else 0.0,
		transition_duration
	)

	if not active:
		_dimming_tween.tween_callback(dimming_layer.hide)


func _is_open(panel: Control) -> bool:
	return panel != null and panel.get("is_open") == true and panel.has_method("close")


func _set_player_movement_enabled(enabled: bool) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody2D

	if not _player:
		push_warning("GameUI: Cannot change movement because the player was not found.")
		return

	var method_name: StringName = &"unlock_movement" if enabled else &"lock_movement"
	if _player.has_method(method_name):
		_player.call(method_name)
	else:
		push_warning("GameUI: Player does not implement %s()." % method_name)
