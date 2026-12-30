class_name ProtectionBattlerPanel
extends PanelContainer

## Playable Turn-Based Protection Battler starring Vera & Elias.
## Enemies evolve as Elias grows older, and Elias's ally assist starts at
## 1% chance for 1 damage as a newborn (Age 0), scaling up with age & level.

signal panel_closed
signal battle_finished(victory: bool, exp_gained: int)

const MAX_PARTY_HP: int = 50
const WISH_PULSE_DAMAGE: int = 10
const TEA_BUFF_BONUS: int = 4
const TEA_BUFF_TURNS: int = 2
const COMFORT_HEAL: int = 14
const TEA_HEAL: int = 8

@onready var title_label: Label = %TitleLabel
@onready var enemy_name_label: Label = %EnemyNameLabel
@onready var enemy_hp_bar: ProgressBar = %EnemyHPBar
@onready var enemy_hp_label: Label = %EnemyHPLabel
@onready var party_status_label: Label = %PartyStatusLabel
@onready var party_hp_bar: ProgressBar = %PartyHPBar
@onready var party_hp_label: Label = %PartyHPLabel
@onready var log_label: RichTextLabel = %LogLabel
@onready var summary_label: Label = %SummaryLabel

@onready var wish_button: Button = %WishPulseButton
@onready var shield_button: Button = %ShieldButton
@onready var comfort_button: Button = %ComfortButton
@onready var tea_button: Button = %TeaSipButton
@onready var play_again_button: Button = %PlayAgainButton
@onready var close_button: Button = %CloseButton

var is_open: bool = false
var battle_over: bool = false
var victory: bool = false
var turn_count: int = 0

var enemy_name: String = "Runaway Diaper"
var enemy_hp: int = 28
var enemy_max_hp: int = 28
var enemy_atk: int = 6
var enemy_exp: int = 35

var party_hp: int = MAX_PARTY_HP
var party_max_hp: int = MAX_PARTY_HP
var shield_active: bool = false
var tea_buff_turns: int = 0

var _game_ui: GameUI = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("protection_battler_panel")
	visible = false
	_rng.randomize()

	wish_button.pressed.connect(_on_action_pressed.bind("wish_pulse"))
	shield_button.pressed.connect(_on_action_pressed.bind("shield"))
	comfort_button.pressed.connect(_on_action_pressed.bind("comfort"))
	tea_button.pressed.connect(_on_action_pressed.bind("tea_sip"))
	play_again_button.pressed.connect(start_battle)
	close_button.pressed.connect(close)
	_resolve_game_ui()


func _exit_tree() -> void:
	if is_open:
		is_open = false
		if _game_ui:
			_game_ui.set_modal_presentation(false)


func open() -> void:
	is_open = true
	visible = true
	_resolve_game_ui()
	if _game_ui:
		_game_ui.set_modal_presentation(true)
	start_battle()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	if _game_ui:
		_game_ui.set_modal_presentation(false)
	panel_closed.emit()


static func get_enemy_pool_for_age(age: int) -> Array[Dictionary]:
	if age <= 1:
		return [
			{"name": "Runaway Diaper", "hp": 28, "atk": 6, "exp": 35},
			{"name": "Lost Pacifier", "hp": 24, "atk": 5, "exp": 30},
		]
	if age <= 4:
		return [
			{"name": "Towering Blocks", "hp": 44, "atk": 9, "exp": 50},
			{"name": "Spilled Juice", "hp": 40, "atk": 10, "exp": 55},
		]
	return [
		{"name": "Pop Quiz", "hp": 62, "atk": 13, "exp": 75},
		{"name": "Schoolyard Bully", "hp": 68, "atk": 14, "exp": 85},
	]


static func get_elias_assist_chance(age: int, level: int) -> float:
	var clamped_age: int = maxi(0, age)
	var clamped_lvl: int = maxi(1, level)
	return clampf(0.01 + float(clamped_age) * 0.12 + float(clamped_lvl - 1) * 0.04, 0.01, 0.95)


static func get_elias_assist_damage(age: int, level: int) -> int:
	if age <= 0:
		return 1
	return maxi(1, 1 + age + int((maxi(1, level) - 1) / 2))


func get_current_age() -> int:
	if ProgressionManager == null:
		return 0
	return maxi(0, ProgressionManager.get_elias_age_years())


func get_current_level() -> int:
	if ProgressionManager == null:
		return 1
	return maxi(1, ProgressionManager.elias_relationship_level)


func start_battle(enemy_index: int = -1) -> void:
	var age: int = get_current_age()
	var pool: Array[Dictionary] = get_enemy_pool_for_age(age)
	var pick: int = enemy_index if (enemy_index >= 0 and enemy_index < pool.size()) else _rng.randi_range(0, pool.size() - 1)
	var data: Dictionary = pool[pick]

	enemy_name = str(data["name"])
	enemy_max_hp = int(data["hp"])
	enemy_hp = enemy_max_hp
	enemy_atk = int(data["atk"])
	enemy_exp = int(data["exp"])

	party_max_hp = MAX_PARTY_HP + maxi(0, get_current_level() - 1) * 4
	party_hp = party_max_hp
	shield_active = false
	tea_buff_turns = 0
	turn_count = 0
	battle_over = false
	victory = false

	if log_label:
		log_label.text = "A mischievous %s approaches! Protect Elias!" % enemy_name
	if summary_label:
		summary_label.text = ""
	_refresh_ui()


func _on_action_pressed(action_id: String) -> void:
	perform_player_action(action_id)


func perform_player_action(action_id: String, force_elias_roll: float = -1.0) -> Dictionary:
	if battle_over:
		return {"battle_over": true, "victory": victory}

	turn_count += 1
	var lines: PackedStringArray = PackedStringArray()
	var age: int = get_current_age()
	var lvl: int = get_current_level()

	match action_id:
		"wish_pulse":
			var dmg: int = WISH_PULSE_DAMAGE + (TEA_BUFF_BONUS if tea_buff_turns > 0 else 0)
			enemy_hp = maxi(0, enemy_hp - dmg)
			lines.append("Vera casts Wish Pulse for %d damage!" % dmg)
		"shield":
			shield_active = true
			lines.append("Vera raises a glowing Shield around Elias!")
		"comfort":
			var healed: int = mini(COMFORT_HEAL, party_max_hp - party_hp)
			party_hp += healed
			lines.append("Vera offers warm Comfort (+%d HP)." % healed)
		"tea_sip":
			var tea_healed: int = mini(TEA_HEAL, party_max_hp - party_hp)
			party_hp += tea_healed
			tea_buff_turns = TEA_BUFF_TURNS
			lines.append("Vera sips soothing tea (+%d HP, +%d DMG for %d turns)!" % [tea_healed, TEA_BUFF_BONUS, TEA_BUFF_TURNS])
		_:
			return {"battle_over": false, "victory": false}

	if enemy_hp <= 0:
		lines.append("%s drifted away peacefully!" % enemy_name)
		return _finish_battle(true, lines)

	# Elias ally turn!
	var assist_chance: float = get_elias_assist_chance(age, lvl)
	var roll: float = force_elias_roll if force_elias_roll >= 0.0 else _rng.randf()
	var elias_dmg: int = 0
	if roll < assist_chance:
		elias_dmg = get_elias_assist_damage(age, lvl)
		enemy_hp = maxi(0, enemy_hp - elias_dmg)
		if age == 0:
			lines.append("Elias waves a tiny fist and bonks %s for %d damage!" % [enemy_name, elias_dmg])
		else:
			lines.append("Elias cheers and strikes %s for %d damage!" % [enemy_name, elias_dmg])
	else:
		if age == 0:
			lines.append("Elias watches curiously from his blanket.")
		else:
			lines.append("Elias cheers Vera on!")

	if enemy_hp <= 0:
		lines.append("%s retreated in defeat!" % enemy_name)
		return _finish_battle(true, lines)

	# Enemy turn!
	if shield_active:
		shield_active = false
		lines.append("%s swings, but Vera's Shield blocks it completely!" % enemy_name)
	else:
		party_hp = maxi(0, party_hp - enemy_atk)
		lines.append("%s bumps the duo for %d damage!" % [enemy_name, enemy_atk])

	if tea_buff_turns > 0 and action_id != "tea_sip":
		tea_buff_turns -= 1

	if party_hp <= 0:
		lines.append("Vera and Elias need a quick breather.")
		return _finish_battle(false, lines)

	if log_label:
		log_label.text = "\n".join(lines)
	_refresh_ui()
	return {
		"battle_over": false,
		"victory": false,
		"elias_damage": elias_dmg,
		"enemy_hp": enemy_hp,
		"party_hp": party_hp,
	}


func _finish_battle(did_win: bool, lines: PackedStringArray) -> Dictionary:
	battle_over = true
	victory = did_win
	var exp_gained: int = enemy_exp if did_win else 5
	if ProgressionManager != null:
		ProgressionManager.add_elias_exp(exp_gained)

	if summary_label:
		if did_win:
			summary_label.text = "Victory in %d turns! +%d Sibling EXP" % [turn_count, exp_gained]
		else:
			summary_label.text = "Nice try! +%d Sibling EXP" % exp_gained

	if log_label:
		log_label.text = "\n".join(lines)
	_refresh_ui()
	battle_finished.emit(did_win, exp_gained)
	return {
		"battle_over": true,
		"victory": did_win,
		"exp_gained": exp_gained,
	}


func _refresh_ui() -> void:
	var age: int = get_current_age()
	var lvl: int = get_current_level()
	var chance_pct: int = int(round(get_elias_assist_chance(age, lvl) * 100.0))
	var assist_dmg: int = get_elias_assist_damage(age, lvl)

	if title_label:
		title_label.text = "Turn-Based Protection Battler (Age %d)" % age
	if enemy_name_label:
		enemy_name_label.text = "%s (ATK %d)" % [enemy_name, enemy_atk]
	if enemy_hp_bar:
		enemy_hp_bar.max_value = enemy_max_hp
		enemy_hp_bar.value = enemy_hp
	if enemy_hp_label:
		enemy_hp_label.text = "HP: %d / %d" % [enemy_hp, enemy_max_hp]
	if party_status_label:
		var status_bits: PackedStringArray = PackedStringArray(["Vera & Elias · Lv.%d" % lvl])
		status_bits.append("Elias %d%% (%d DMG)" % [chance_pct, assist_dmg])
		if shield_active:
			status_bits.append("Shielded")
		if tea_buff_turns > 0:
			status_bits.append("Tea +%d (%dt)" % [TEA_BUFF_BONUS, tea_buff_turns])
		party_status_label.text = " · ".join(status_bits)
	if party_hp_bar:
		party_hp_bar.max_value = party_max_hp
		party_hp_bar.value = party_hp
	if party_hp_label:
		party_hp_label.text = "HP: %d / %d" % [party_hp, party_max_hp]

	var actions_enabled: bool = not battle_over
	wish_button.disabled = not actions_enabled
	shield_button.disabled = not actions_enabled
	comfort_button.disabled = not actions_enabled
	tea_button.disabled = not actions_enabled
	play_again_button.visible = battle_over


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI
