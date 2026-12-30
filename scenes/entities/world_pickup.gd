class_name WorldPickup
extends Area2D

## Interactable glowing world collectible (Field Notes, Dad's Notes, Stethoscope,
## Echo Petals, Messages in the Tide). Emits picked_up on interact and persists
## via ProgressionManager / GameState so it stays collected across reloads.

signal picked_up(kind: String, id: String)

const ICON_PATHS: Dictionary = {
	"field_note": "res://assets/placeholders/field_note.png",
	"dads_note": "res://assets/placeholders/dads_note.png",
	"stethoscope": "res://assets/placeholders/stethoscope_charm.png",
	"echo_petal": "res://assets/placeholders/echo_petals.png",
	"tide_bottle": "res://assets/placeholders/tide_bottle.png",
}

const DEFAULT_LABELS: Dictionary = {
	"field_note": "Field Note",
	"dads_note": "Dad's Note",
	"stethoscope": "Stethoscope Charm",
	"echo_petal": "Echo Petals",
	"tide_bottle": "Message in the Tide",
}

@export_enum("field_note", "dads_note", "stethoscope", "echo_petal", "tide_bottle")
var pickup_kind: String = "field_note"
@export var pickup_id: String = ""
@export var dialogue_id: String = ""
@export var item_reward_id: String = ""
@export var item_reward_count: int = 1
@export var label_text: String = ""

@onready var sprite: Sprite2D = $Sprite2D
@onready var glow_sprite: Sprite2D = $GlowSprite
@onready var name_label: Label = $NameLabel

var _bob_time: float = 0.0
var _base_sprite_y: float = -6.0
var _collected: bool = false


func _ready() -> void:
	add_to_group("world_pickup")
	add_to_group("interactable")
	collision_layer = 2
	collision_mask = 0
	monitoring = false
	monitorable = true

	if _is_already_collected():
		queue_free()
		return

	_bob_time = fmod(absf(position.x * 0.03 + position.y * 0.05), TAU)
	if sprite:
		_base_sprite_y = sprite.position.y
	_apply_visuals()


func _process(delta: float) -> void:
	_bob_time += delta * 2.4
	if sprite:
		sprite.position.y = _base_sprite_y + sin(_bob_time) * 3.0
	if glow_sprite:
		var pulse: float = 0.72 + 0.24 * sin(_bob_time * 1.4)
		glow_sprite.modulate.a = pulse
		var s: float = 0.92 + 0.1 * sin(_bob_time * 1.1)
		glow_sprite.scale = Vector2(s, s)


func get_prompt_text() -> String:
	if not label_text.is_empty():
		return label_text
	return String(DEFAULT_LABELS.get(pickup_kind, "Pick Up"))


func interact() -> void:
	if _collected:
		return
	_collected = true

	_grant_reward_and_progression()
	_play_pickup_dialogue()
	picked_up.emit(pickup_kind, pickup_id)
	queue_free()


func _apply_visuals() -> void:
	if sprite:
		var icon_path: String = String(ICON_PATHS.get(pickup_kind, ICON_PATHS["field_note"]))
		if ResourceLoader.exists(icon_path):
			sprite.texture = load(icon_path) as Texture2D
	if glow_sprite:
		var glow_path: String = "res://assets/placeholders/world_pickup_sprite.png"
		if ResourceLoader.exists(glow_path):
			glow_sprite.texture = load(glow_path) as Texture2D
	if name_label:
		name_label.text = get_prompt_text()


func _is_already_collected() -> bool:
	if ProgressionManager:
		match pickup_kind:
			"field_note":
				return not pickup_id.is_empty() and ProgressionManager.collected_field_notes.has(pickup_id)
			"dads_note":
				return not pickup_id.is_empty() and ProgressionManager.collected_dads_notes.has(pickup_id)
			"tide_bottle":
				return not pickup_id.is_empty() and ProgressionManager.collected_tide_bottles.has(pickup_id)
			_:
				pass
	if GameState:
		if pickup_kind == "stethoscope" and GameState.get_flag("stethoscope_found"):
			return true
		if not pickup_id.is_empty() and GameState.get_flag("pickup_collected_" + pickup_id):
			return true
	return false


func _grant_reward_and_progression() -> void:
	var reward_id: String = item_reward_id
	if reward_id.is_empty():
		if pickup_kind == "stethoscope":
			reward_id = "stethoscope_charm"
		elif pickup_kind == "echo_petal":
			reward_id = "echo_petals"

	if not reward_id.is_empty() and Inventory and Registries:
		var item: InventoryItem = Registries.get_item(reward_id)
		if item != null:
			Inventory.add_item(item, maxi(1, item_reward_count))

	match pickup_kind:
		"field_note":
			if ProgressionManager and not pickup_id.is_empty():
				ProgressionManager.collect_field_note(pickup_id)
			if HerbariumManager and not pickup_id.is_empty():
				HerbariumManager.discover_entry(pickup_id, false)
		"dads_note":
			if ProgressionManager and not pickup_id.is_empty():
				ProgressionManager.collect_dads_note(pickup_id)
			if HerbariumManager:
				HerbariumManager.discover_entry("note_dads_devlog", false)
		"tide_bottle":
			if ProgressionManager and not pickup_id.is_empty():
				ProgressionManager.collect_tide_bottle(pickup_id)
			if HerbariumManager:
				HerbariumManager.discover_entry("note_tide_echoes", false)
		"stethoscope":
			if GameState:
				GameState.set_flag("stethoscope_found", true)
		"echo_petal":
			if HerbariumManager:
				HerbariumManager.discover_entry("flora_echo_petals", false)
		_:
			pass

	if GameState and not pickup_id.is_empty() and pickup_kind not in ["field_note", "dads_note", "tide_bottle"]:
		GameState.set_flag("pickup_collected_" + pickup_id, true)


func _play_pickup_dialogue() -> void:
	if dialogue_id.is_empty() or not DialogueManager:
		return
	var res_path: String = "res://resources/dialogues/%s.tres" % dialogue_id
	if ResourceLoader.exists(res_path):
		var dlg: DialogueResource = load(res_path) as DialogueResource
		if dlg != null:
			DialogueManager.start_dialogue(dlg)
			return
	if SkeinManager and SkeinManager.has_flow(dialogue_id):
		DialogueManager.start_skein_flow(dialogue_id)
