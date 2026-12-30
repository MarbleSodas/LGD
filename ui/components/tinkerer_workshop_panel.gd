class_name TinkererWorkshopPanel
extends PanelContainer

## Cozy 4-tab workshop UI for The Tinkerer's basement upgrades, seedbed density,
## wish amplifiers, player augments, and major research unlocks.

signal panel_closed

const TINKERER_PORTRAIT: Texture2D = preload("res://assets/placeholders/tinkerer_portrait.png")

const HELPER_SPEED_COSTS: Array[Dictionary] = [
	{"dandelion_tuft": 250, "wood": 25},
	{"dandelion_tuft": 750, "wood": 50, "metal_parts": 5},
	{"dandelion_tuft": 2500, "metal_parts": 15, "dandelion_fiber": 20},
	{"dandelion_tuft": 10000, "metal_parts": 30, "wish_shard": 5},
	{"dandelion_tuft": 40000, "metal_parts": 60, "wish_shard": 15},
]

const SPORE_POUCH_COST: Dictionary = {
	"dandelion_tuft": 800,
	"shroom": 40,
	"dandelion_fiber": 25,
}
const WISH_CRATE_COST: Dictionary = {
	"dandelion_tuft": 1500,
	"wood": 80,
	"metal_parts": 20,
}
const AUTO_FERTILIZE_COST: Dictionary = {
	"dandelion_tuft": 2500,
	"wish_fertilizer": 15,
	"metal_parts": 15,
}

const SEEDBED_TIER_DEFS: Array[Dictionary] = [
	{
		"tier": 1,
		"name": "Tier I: Sprout Cluster",
		"desc": "Seedbeds yield x2 Dandelion Tufts per harvest.",
		"costs": {"dandelion_tuft": 500, "wood": 50},
		"min_pumps": 0,
	},
	{
		"tier": 2,
		"name": "Tier II: Deep-Root Network",
		"desc": "Seedbeds yield x5 Dandelion Tufts per harvest.",
		"costs": {"dandelion_tuft": 5000, "wood": 200, "stone": 50},
		"min_pumps": 0,
	},
	{
		"tier": 3,
		"name": "Tier III: Golden Canopy",
		"desc": "Seedbeds yield x10 Tufts (x20 when hydrated + fertilized).",
		"costs": {"dandelion_tuft": 50000, "wood": 1000, "stone": 300},
		"min_pumps": 20,
	},
]

const WISH_AMP_COSTS: Array[Dictionary] = [
	{"dandelion_tuft": 1500, "metal_parts": 10},
	{"dandelion_tuft": 15000, "metal_parts": 30, "wish_shard": 5},
	{"dandelion_tuft": 250000, "metal_parts": 100, "wish_shard": 20},
	{"dandelion_tuft": 5000000, "wish_shard": 50, "wish_block": 5},
	{"dandelion_tuft": 50000000, "wish_shard": 200, "wish_block": 20},
]

const STARTER_AUGMENT_RECIPES: Array[Dictionary] = [
	{
		"item_id": "willow_wrench",
		"desc": "Reveals underground Fungal Aqueduct hydration flow.",
		"costs": {"dandelion_tuft": 600, "wood": 30, "metal_parts": 8},
	},
	{
		"item_id": "refactor_patch",
		"desc": "+15% Processor & Fabricator crafting speed.",
		"costs": {"dandelion_tuft": 1200, "dandelion_fiber": 20, "metal_parts": 10},
	},
	{
		"item_id": "developer_duck",
		"desc": "+10% Processor speed and comforting workbench company.",
		"costs": {"dandelion_tuft": 2500, "wish_shard": 5, "dandelion_fiber": 30},
	},
]

const HOT_AIR_BALLOON_COST: Dictionary = {
	"dandelion_tuft": 2500,
	"dandelion_fiber": 60,
	"wood": 40,
	"metal_parts": 20,
}

const KNOWN_AUGMENT_IDS: Array[String] = [
	"willow_wrench",
	"refactor_patch",
	"paper_crown",
	"developer_duck",
	"stethoscope_charm",
	"nurses_thermos",
]

@onready var title_label: Label = %TitleLabel
@onready var portrait_rect: TextureRect = %Portrait
@onready var balance_label: Label = %BalanceLabel
@onready var stuart_badge: Label = %StuartBadge
@onready var tabs: TabContainer = %Tabs
@onready var helpers_list: VBoxContainer = %HelpersList
@onready var seedbeds_list: VBoxContainer = %SeedbedsList
@onready var augments_list: VBoxContainer = %AugmentsList
@onready var research_list: VBoxContainer = %ResearchList
@onready var status_label: Label = %StatusLabel
@onready var close_button: Button = %CloseButton

var is_open: bool = false
var _game_ui: GameUI = null
var _auto_fertilize_paused_note: String = ""


func _ready() -> void:
	add_to_group("tinkerer_workshop_panel")
	visible = false
	close_button.pressed.connect(close)
	if portrait_rect:
		portrait_rect.texture = TINKERER_PORTRAIT
	if tabs:
		tabs.set_tab_title(0, "Helpers")
		tabs.set_tab_title(1, "Seedbeds & Wishes")
		tabs.set_tab_title(2, "Player Augments")
		tabs.set_tab_title(3, "Research")
	if ProgressionManager:
		ProgressionManager.progression_changed.connect(_on_state_changed)
		ProgressionManager.stuart_changed.connect(_on_state_changed)
		ProgressionManager.buff_changed.connect(_on_state_changed)
	if Inventory:
		Inventory.inventory_changed.connect(_on_inventory_changed)
	if GameState:
		GameState.flag_changed.connect(_on_flag_changed)
	_resolve_game_ui()


func _exit_tree() -> void:
	if is_open:
		is_open = false
		if _game_ui:
			_game_ui.set_modal_presentation(false)


func open() -> void:
	is_open = true
	visible = true
	_auto_fertilize_paused_note = ""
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
	var owner_name: String = _get_tinkerer_name()
	if title_label:
		title_label.text = "%s's Workshop" % owner_name

	var tufts: int = _get_count("dandelion_tuft")
	if balance_label:
		balance_label.text = "Dandelion Tufts: %s" % _format_number(tufts)

	if stuart_badge:
		var stuart_on: bool = ProgressionManager != null and ProgressionManager.is_stuart_available()
		stuart_badge.text = (
			"STUART Auto-Pull Active"
			if stuart_on
			else "Pulling from Inventory"
		)
		stuart_badge.add_theme_color_override(
			"font_color",
			Color(0.18, 0.48, 0.24, 1.0) if stuart_on else Color(0.48, 0.36, 0.27, 1.0)
		)

	_rebuild_helpers_tab()
	_rebuild_seedbeds_tab()
	_rebuild_augments_tab()
	_rebuild_research_tab()


func _get_tinkerer_name() -> String:
	if ProgressionManager != null:
		return ProgressionManager.get_tinkerer_display_name()
	if GameState != null and GameState.get_flag("tinkerer_name_revealed"):
		return "Kevin"
	return "The Tinkerer"


func _rebuild_helpers_tab() -> void:
	_clear_container(helpers_list)
	if ProgressionManager == null:
		return

	# 1. Helper Speed Upgrade (Levels 1-5)
	var spd_lvl: int = ProgressionManager.helper_speed_level
	var max_spd: int = HELPER_SPEED_COSTS.size()
	if spd_lvl < max_spd:
		var next_cost: Dictionary = HELPER_SPEED_COSTS[spd_lvl]
		helpers_list.add_child(_build_action_card(
			"Helper Speed Upgrade (Lv %d -> %d)" % [spd_lvl, spd_lvl + 1],
			"+15% Mouse Helper movement speed per level.",
			_format_costs(next_cost),
			"Upgrade",
			_can_afford(next_cost),
			_buy_helper_speed
		))
	else:
		helpers_list.add_child(_build_done_card(
			"Helper Speed Upgrade (MAX Lv %d)" % max_spd,
			"Your Mouse Helpers zip across the meadow at peak speed."
		))

	# 2. Spore-Pouch Logistics
	if ProgressionManager.spore_pouch_unlocked:
		helpers_list.add_child(_build_done_card(
			"Spore-Pouch Logistics",
			"Unlocked: 2x Helper speed and 50 carry capacity."
		))
	else:
		helpers_list.add_child(_build_action_card(
			"Spore-Pouch Logistics",
			"Doubles Mouse Helper speed and boosts carry capacity to 50.",
			_format_costs(SPORE_POUCH_COST),
			"Unlock",
			_can_afford(SPORE_POUCH_COST),
			_buy_spore_pouch
		))

	# 3. Wish Crate Compression
	if ProgressionManager.wish_crate_unlocked:
		helpers_list.add_child(_build_done_card(
			"Wish Crate Compression",
			"Unlocked: Agricultural Barrel stacks hold up to 10,000."
		))
	else:
		helpers_list.add_child(_build_action_card(
			"Wish Crate Compression",
			"Compresses agricultural items in Barrels to 10,000 per stack.",
			_format_costs(WISH_CRATE_COST),
			"Unlock",
			_can_afford(WISH_CRATE_COST),
			_buy_wish_crate
		))

	# 4. Auto-Fertilize Unlock / Toggle
	if ProgressionManager.auto_fertilize_unlocked:
		var enabled: bool = not (GameState != null and GameState.get_flag("auto_fertilize_paused"))
		var toggle_text: String = "Disable" if enabled else "Enable"
		var state_desc: String = (
			"Active: Helpers apply Wish Fertilizer automatically."
			if enabled
			else "Paused: Click Enable to resume automatic fertilizing."
		)
		helpers_list.add_child(_build_action_card(
			"Auto-Fertilize",
			state_desc,
			"Status: %s" % ("ON" if enabled else "OFF"),
			toggle_text,
			true,
			_toggle_auto_fertilize
		))
	else:
		helpers_list.add_child(_build_action_card(
			"Auto-Fertilize",
			"Lets Mouse Helpers spread Wish Fertilizer onto Seedbeds automatically.",
			_format_costs(AUTO_FERTILIZE_COST),
			"Unlock",
			_can_afford(AUTO_FERTILIZE_COST),
			_buy_auto_fertilize
		))

	# 5. Mouse Cosmetic Selector
	helpers_list.add_child(_build_cosmetic_selector())


func _build_cosmetic_selector() -> Control:
	var card: PanelContainer = _make_card_panel()
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	card.add_child(vbox)

	var title := Label.new()
	title.text = "Mouse Helper Cosmetic"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.29, 0.21, 0.17, 1.0))
	vbox.add_child(title)

	var union_done: bool = GameState != null and GameState.get_flag("mouse_union_completed")
	var has_hat: bool = union_done or _get_count("mouse_hat") > 0
	var has_scarf: bool = union_done or _get_count("mouse_scarf") > 0
	var unlocked_any: bool = has_hat or has_scarf

	var desc := Label.new()
	desc.text = (
		"Choose cozy attire for your Mouse Helpers."
		if unlocked_any
		else "Complete Mouse Union or buy a Mouse Hat / Scarf at Bucee's Store."
	)
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", Color(0.45, 0.35, 0.27, 1.0))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	vbox.add_child(hbox)

	var current_mode: String = ProgressionManager.mouse_cosmetic_mode
	var options: Array[Dictionary] = [
		{"id": "none", "label": "None", "ok": true},
		{"id": "mouse_hat", "label": "Mouse Hat", "ok": has_hat},
		{"id": "mouse_scarf", "label": "Mouse Scarf", "ok": has_scarf},
	]
	for opt in options:
		var opt_id: String = str(opt["id"])
		var btn := Button.new()
		btn.text = str(opt["label"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var is_active: bool = current_mode == opt_id
		if is_active:
			btn.text = "★ %s" % btn.text
		btn.disabled = not bool(opt["ok"]) or is_active
		btn.pressed.connect(func() -> void: _set_mouse_cosmetic(opt_id))
		hbox.add_child(btn)

	return card


func _rebuild_seedbeds_tab() -> void:
	_clear_container(seedbeds_list)
	if ProgressionManager == null:
		return

	var cur_header := Label.new()
	cur_header.text = "Seedbed Density Upgrades (Current: Tier %d)" % ProgressionManager.seedbed_tier
	cur_header.add_theme_font_size_override("font_size", 13)
	cur_header.add_theme_color_override("font_color", Color(0.32, 0.22, 0.16, 1.0))
	seedbeds_list.add_child(cur_header)

	for def in SEEDBED_TIER_DEFS:
		var tier: int = int(def["tier"])
		var costs: Dictionary = def["costs"]
		var min_pumps: int = int(def["min_pumps"])
		if ProgressionManager.seedbed_tier >= tier:
			seedbeds_list.add_child(_build_done_card(str(def["name"]), str(def["desc"])))
		else:
			var pumps_have: int = ProgressionManager.get_water_pumps().size()
			var req_line: String = _format_costs(costs)
			if min_pumps > 0:
				req_line += " · Water Pumps: %d/%d" % [pumps_have, min_pumps]
			var is_next: bool = ProgressionManager.seedbed_tier == tier - 1
			var can_buy: bool = is_next and _can_afford(costs) and pumps_have >= min_pumps
			var btn_label: String = "Upgrade" if is_next else "Unlock Prev"
			seedbeds_list.add_child(_build_action_card(
				str(def["name"]),
				str(def["desc"]),
				req_line,
				btn_label,
				can_buy,
				func() -> void: _buy_seedbed_tier(tier, costs, min_pumps)
			))

	var amp_mult: float = ProgressionManager.get_wish_amplifier_multiplier()
	var amp_header := Label.new()
	amp_header.text = (
		"Wish Amplifiers (Current: x%s yield)" % _format_number(int(amp_mult))
	)
	amp_header.add_theme_font_size_override("font_size", 13)
	amp_header.add_theme_color_override("font_color", Color(0.32, 0.22, 0.16, 1.0))
	seedbeds_list.add_child(amp_header)

	for idx in range(WISH_AMP_COSTS.size()):
		var tier: int = idx + 1
		var mult_val: int = int(ProgressionManager.WISH_AMPLIFIER_MULTIPLIERS[tier])
		var title: String = "Wish Amplifier Tier %d (x%s)" % [tier, _format_number(mult_val)]
		var desc: String = "Multiplies all Dandelion Tuft harvests by x%s." % _format_number(mult_val)
		if ProgressionManager.wish_amplifier_tier >= tier:
			seedbeds_list.add_child(_build_done_card(title, desc))
		else:
			var costs: Dictionary = WISH_AMP_COSTS[idx]
			var is_next: bool = ProgressionManager.wish_amplifier_tier == tier - 1
			var can_buy: bool = is_next and _can_afford(costs)
			var btn_label: String = "Amplify" if is_next else "Locked"
			seedbeds_list.add_child(_build_action_card(
				title,
				desc,
				_format_costs(costs),
				btn_label,
				can_buy,
				func() -> void: _buy_wish_amplifier(tier, costs)
			))


func _rebuild_augments_tab() -> void:
	_clear_container(augments_list)
	if ProgressionManager == null:
		return

	var slots_header := Label.new()
	slots_header.text = "Equipped Augment Slots (%d)" % ProgressionManager.MAX_AUGMENT_SLOTS
	slots_header.add_theme_font_size_override("font_size", 13)
	slots_header.add_theme_color_override("font_color", Color(0.32, 0.22, 0.16, 1.0))
	augments_list.add_child(slots_header)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	augments_list.add_child(grid)

	for i in range(ProgressionManager.MAX_AUGMENT_SLOTS):
		var item_id: String = (
			ProgressionManager.augment_slots[i]
			if i < ProgressionManager.augment_slots.size()
			else ""
		)
		var slot_card: PanelContainer = _make_card_panel()
		slot_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 6)
		slot_card.add_child(hbox)

		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		if item_id.is_empty():
			lbl.text = "Slot %d: Empty" % (i + 1)
			lbl.add_theme_color_override("font_color", Color(0.55, 0.45, 0.36, 1.0))
			hbox.add_child(lbl)
		else:
			lbl.text = "Slot %d: %s" % [i + 1, _get_item_display_name(item_id)]
			lbl.add_theme_color_override("font_color", Color(0.24, 0.18, 0.14, 1.0))
			hbox.add_child(lbl)
			var unequip_btn := Button.new()
			unequip_btn.text = "Unequip"
			var slot_idx: int = i
			unequip_btn.pressed.connect(func() -> void: _unequip_slot(slot_idx))
			hbox.add_child(unequip_btn)
		grid.add_child(slot_card)

	var owned_header := Label.new()
	owned_header.text = "Available Augments to Equip"
	owned_header.add_theme_font_size_override("font_size", 13)
	owned_header.add_theme_color_override("font_color", Color(0.32, 0.22, 0.16, 1.0))
	augments_list.add_child(owned_header)

	var any_owned: bool = false
	for item_id in KNOWN_AUGMENT_IDS:
		var count: int = _get_count(item_id)
		var equipped: bool = ProgressionManager.has_augment(item_id)
		if count <= 0 and not equipped:
			continue
		any_owned = true
		var item: InventoryItem = Registries.get_item(item_id) if Registries else null
		var desc: String = item.description if (item and not item.description.is_empty()) else "Equippable augment."
		var btn_label: String = "Equipped" if equipped else "Equip"
		augments_list.add_child(_build_action_card(
			_get_item_display_name(item_id),
			desc,
			"Owned: %d" % count,
			btn_label,
			not equipped and count > 0,
			func() -> void: _equip_augment(item_id)
		))
	if not any_owned:
		var empty_lbl := Label.new()
		empty_lbl.text = "No augments in your Inventory or STUART yet. Craft a starter below!"
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", Color(0.5, 0.4, 0.32, 1.0))
		augments_list.add_child(empty_lbl)

	var craft_header := Label.new()
	craft_header.text = "Starter Tinkerer Augments"
	craft_header.add_theme_font_size_override("font_size", 13)
	craft_header.add_theme_color_override("font_color", Color(0.32, 0.22, 0.16, 1.0))
	augments_list.add_child(craft_header)

	for recipe in STARTER_AUGMENT_RECIPES:
		var item_id: String = str(recipe["item_id"])
		var costs: Dictionary = recipe["costs"]
		var owned_count: int = _get_count(item_id)
		if owned_count > 0 or ProgressionManager.has_augment(item_id):
			augments_list.add_child(_build_done_card(
				_get_item_display_name(item_id),
				"Crafted! %s" % str(recipe["desc"])
			))
		else:
			augments_list.add_child(_build_action_card(
				_get_item_display_name(item_id),
				str(recipe["desc"]),
				_format_costs(costs),
				"Craft",
				_can_afford(costs),
				func() -> void: _craft_starter_augment(item_id, costs)
			))


func _rebuild_research_tab() -> void:
	_clear_container(research_list)
	if ProgressionManager == null:
		return

	# BOB (Breaker of Buildings)
	if ProgressionManager.bob_unlocked:
		research_list.add_child(_build_done_card(
			"BOB (Breaker of Buildings)",
			"Researched! BOB Harvester blueprint unlocked for placement."
		))
	else:
		var has_bob_note: bool = ProgressionManager.collected_field_notes.has("note_bob")
		research_list.add_child(_build_action_card(
			"BOB (Breaker of Buildings)",
			"Unlocks the BOB Harvester blueprint to clear & gather busy plots automatically.",
			"Requires: Field Note: BOB" if not has_bob_note else "Field Note: BOB Found!",
			"Research" if has_bob_note else "Find Field Note: BOB",
			has_bob_note,
			_research_bob
		))

	# STUART (Storage That's Universally Available, Right There)
	if ProgressionManager.stuart_unlocked:
		research_list.add_child(_build_done_card(
			"STUART (Universal Storage)",
			"Researched! Barrels auto-link for crafting, building, and remote access."
		))
	else:
		var has_stuart_note: bool = ProgressionManager.collected_field_notes.has("note_stuart")
		research_list.add_child(_build_action_card(
			"STUART (Universal Storage)",
			"Storage That's Universally Available, Right There — auto-pulls from all Barrels.",
			"Requires: Field Note: STUART" if not has_stuart_note else "Field Note: STUART Found!",
			"Research" if has_stuart_note else "Find Field Note: STUART",
			has_stuart_note,
			_research_stuart
		))

	# Hot Air Balloon (reveals Kevin & unlocks World Map fast-travel!)
	if ProgressionManager.hot_air_balloon_unlocked:
		research_list.add_child(_build_done_card(
			"Hot Air Balloon",
			"Complete! World Map fast-travel is now unlocked across the valley."
		))
	else:
		research_list.add_child(_build_action_card(
			"Hot Air Balloon",
			"Unlocks World Map fast-travel — and %s wants to share something personal."
			% _get_tinkerer_name(),
			_format_costs(HOT_AIR_BALLOON_COST),
			"Research",
			_can_afford(HOT_AIR_BALLOON_COST),
			_research_hot_air_balloon
		))


# ------------------------------------------------------------------------------
# Purchase / Action Handlers
# ------------------------------------------------------------------------------

func _buy_helper_speed() -> void:
	var lvl: int = ProgressionManager.helper_speed_level
	if lvl >= HELPER_SPEED_COSTS.size():
		return
	var costs: Dictionary = HELPER_SPEED_COSTS[lvl]
	if not _consume_costs(costs):
		_set_status("Not enough materials.")
		return
	ProgressionManager.helper_speed_level = lvl + 1
	ProgressionManager.upgrade_purchased.emit("helper_speed_%d" % ProgressionManager.helper_speed_level)
	ProgressionManager.progression_changed.emit()
	_set_status("Helper Speed upgraded to Level %d!" % ProgressionManager.helper_speed_level)


func _buy_spore_pouch() -> void:
	if ProgressionManager.spore_pouch_unlocked or not _consume_costs(SPORE_POUCH_COST):
		_set_status("Not enough materials for Spore-Pouch Logistics.")
		return
	ProgressionManager.spore_pouch_unlocked = true
	ProgressionManager.upgrade_purchased.emit("spore_pouch")
	ProgressionManager.progression_changed.emit()
	_set_status("Spore-Pouch Logistics unlocked!")


func _buy_wish_crate() -> void:
	if ProgressionManager.wish_crate_unlocked or not _consume_costs(WISH_CRATE_COST):
		_set_status("Not enough materials for Wish Crate Compression.")
		return
	ProgressionManager.wish_crate_unlocked = true
	ProgressionManager.upgrade_purchased.emit("wish_crate")
	ProgressionManager.progression_changed.emit()
	_set_status("Wish Crate Compression unlocked!")


func _buy_auto_fertilize() -> void:
	if ProgressionManager.auto_fertilize_unlocked or not _consume_costs(AUTO_FERTILIZE_COST):
		_set_status("Not enough materials for Auto-Fertilize.")
		return
	ProgressionManager.auto_fertilize_unlocked = true
	if GameState:
		GameState.set_flag("auto_fertilize_paused", false)
	ProgressionManager.upgrade_purchased.emit("auto_fertilize")
	ProgressionManager.progression_changed.emit()
	_set_status("Auto-Fertilize unlocked and enabled!")


func _toggle_auto_fertilize() -> void:
	if GameState == null:
		return
	var paused: bool = GameState.get_flag("auto_fertilize_paused")
	GameState.set_flag("auto_fertilize_paused", not paused)
	_set_status("Auto-Fertilize %s." % ("enabled" if paused else "paused"))
	refresh()


func _set_mouse_cosmetic(mode: String) -> void:
	ProgressionManager.mouse_cosmetic_mode = mode
	ProgressionManager.progression_changed.emit()
	_set_status("Mouse cosmetic set to %s." % mode.replace("_", " ").capitalize())


func _buy_seedbed_tier(tier: int, costs: Dictionary, min_pumps: int) -> void:
	if ProgressionManager.seedbed_tier != tier - 1:
		return
	if min_pumps > 0 and ProgressionManager.get_water_pumps().size() < min_pumps:
		_set_status("Requires %d placed Water Pumps." % min_pumps)
		return
	if not _consume_costs(costs):
		_set_status("Not enough materials for Seedbed Tier %d." % tier)
		return
	ProgressionManager.seedbed_tier = tier
	ProgressionManager.upgrade_purchased.emit("seedbed_tier_%d" % tier)
	ProgressionManager.progression_changed.emit()
	_set_status("Seedbed Density upgraded to Tier %d!" % tier)


func _buy_wish_amplifier(tier: int, costs: Dictionary) -> void:
	if ProgressionManager.wish_amplifier_tier != tier - 1:
		return
	if not _consume_costs(costs):
		_set_status("Not enough materials for Wish Amplifier Tier %d." % tier)
		return
	ProgressionManager.upgrade_wish_amplifier()
	var mult_val: int = int(ProgressionManager.get_wish_amplifier_multiplier())
	_set_status("Wish Amplifier Tier %d active (x%s)!" % [tier, _format_number(mult_val)])


func _equip_augment(item_id: String) -> void:
	if ProgressionManager.equip_augment(item_id):
		_set_status("Equipped %s." % _get_item_display_name(item_id))
	else:
		_set_status("No empty augment slot (unequip one first).")


func _unequip_slot(slot_idx: int) -> void:
	var prev: String = ProgressionManager.unequip_augment(slot_idx)
	if not prev.is_empty():
		_set_status("Unequipped %s." % _get_item_display_name(prev))


func _craft_starter_augment(item_id: String, costs: Dictionary) -> void:
	var item: InventoryItem = Registries.get_item(item_id) if Registries else null
	if item == null:
		_set_status("Item not registered: %s" % item_id)
		return
	if not _consume_costs(costs):
		_set_status("Not enough materials to craft %s." % item.display_name)
		return
	if Inventory:
		Inventory.add_item_quantity(item, 1)
	_set_status("Crafted %s!" % item.display_name)
	refresh()


func _research_bob() -> void:
	if ProgressionManager.bob_unlocked:
		return
	if not ProgressionManager.collected_field_notes.has("note_bob"):
		_set_status("Find Field Note: BOB first.")
		return
	ProgressionManager.bob_unlocked = true
	if Registries and Registries.get_buildable("bob_harvester") != null:
		Registries.unlock_item("bob_harvester")
	ProgressionManager.research_completed.emit("bob")
	ProgressionManager.progression_changed.emit()
	_set_status("BOB researched! BOB Harvester blueprint unlocked.")
	_play_dialogue("tinkerer_bob_unlocked")


func _research_stuart() -> void:
	if ProgressionManager.stuart_unlocked:
		return
	if not ProgressionManager.collected_field_notes.has("note_stuart"):
		_set_status("Find Field Note: STUART first.")
		return
	ProgressionManager.stuart_unlocked = true
	ProgressionManager.stuart_changed.emit()
	ProgressionManager.research_completed.emit("stuart")
	ProgressionManager.progression_changed.emit()
	_set_status("STUART researched! Universal Barrel storage is online.")
	_play_dialogue("tinkerer_stuart_unlocked")


func _research_hot_air_balloon() -> void:
	if ProgressionManager.hot_air_balloon_unlocked:
		return
	if not _consume_costs(HOT_AIR_BALLOON_COST):
		_set_status("Not enough materials for Hot Air Balloon research.")
		return
	if ProgressionManager.unlock_hot_air_balloon():
		_set_status("Hot Air Balloon researched! Fast-travel unlocked.")
		refresh()
		_play_dialogue("tinkerer_kevin_reveal")


func _play_dialogue(dialogue_id: String) -> void:
	var path: String = "res://resources/dialogues/%s.tres" % dialogue_id
	if not ResourceLoader.exists(path):
		return
	var res: DialogueResource = load(path) as DialogueResource
	if res and DialogueManager and not DialogueManager.is_active():
		DialogueManager.start_dialogue(res)


# ------------------------------------------------------------------------------
# Combined Cost Helpers (STUART-aware)
# ------------------------------------------------------------------------------

func _get_count(item_id: String) -> int:
	if ProgressionManager != null:
		return ProgressionManager.get_combined_item_count(item_id)
	return Inventory.count_item(item_id) if Inventory != null else 0


func _can_afford(costs: Dictionary) -> bool:
	for item_id in costs:
		if _get_count(str(item_id)) < int(costs[item_id]):
			return false
	return true


func _consume_costs(costs: Dictionary) -> bool:
	if not _can_afford(costs):
		return false
	for item_id in costs:
		var amount: int = int(costs[item_id])
		if amount <= 0:
			continue
		var ok: bool = (
			ProgressionManager.consume_combined_item(str(item_id), amount)
			if ProgressionManager != null
			else (Inventory != null and Inventory.consume_item(str(item_id), amount))
		)
		if not ok:
			return false
	return true


func _format_costs(costs: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for item_id in costs:
		var need: int = int(costs[item_id])
		var have: int = _get_count(str(item_id))
		var name_txt: String = _get_item_display_name(str(item_id))
		parts.append("%s: %s/%s" % [name_txt, _format_number(have), _format_number(need)])
	return " · ".join(parts)


func _get_item_display_name(item_id: String) -> String:
	if Registries:
		var item: InventoryItem = Registries.get_item(item_id)
		if item and not item.display_name.is_empty():
			return item.display_name
	return item_id.replace("_", " ").capitalize()


func _format_number(value: int) -> String:
	var raw: String = str(value)
	var out: String = ""
	var count: int = 0
	for i in range(raw.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = raw[i] + out
		count += 1
	return out


# ------------------------------------------------------------------------------
# Card Builders
# ------------------------------------------------------------------------------

func _make_card_panel() -> PanelContainer:
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.98, 0.94, 0.85, 0.96)
	style.border_color = Color(0.58, 0.42, 0.30, 1.0)
	style.set_border_width_all(1)
	style.set_corner_radius_all(3)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	card.add_theme_stylebox_override("panel", style)
	return card


func _build_action_card(
	title_txt: String,
	desc_txt: String,
	cost_txt: String,
	btn_txt: String,
	enabled: bool,
	on_pressed: Callable
) -> Control:
	var card: PanelContainer = _make_card_panel()
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	card.add_child(hbox)

	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 2)
	hbox.add_child(text_box)

	var title := Label.new()
	title.text = title_txt
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.26, 0.18, 0.14, 1.0))
	text_box.add_child(title)

	var desc := Label.new()
	desc.text = desc_txt
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", Color(0.42, 0.32, 0.24, 1.0))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_box.add_child(desc)

	if not cost_txt.is_empty():
		var cost := Label.new()
		cost.text = cost_txt
		cost.add_theme_font_size_override("font_size", 10)
		cost.add_theme_color_override("font_color", Color(0.55, 0.35, 0.18, 1.0))
		cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_box.add_child(cost)

	var btn := Button.new()
	btn.text = btn_txt
	btn.custom_minimum_size = Vector2(116, 30)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.disabled = not enabled
	btn.pressed.connect(on_pressed)
	hbox.add_child(btn)

	return card


func _build_done_card(title_txt: String, desc_txt: String) -> Control:
	var card: PanelContainer = _make_card_panel()
	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	card.add_child(hbox)

	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 2)
	hbox.add_child(text_box)

	var title := Label.new()
	title.text = title_txt
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.24, 0.38, 0.24, 1.0))
	text_box.add_child(title)

	var desc := Label.new()
	desc.text = desc_txt
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", Color(0.36, 0.44, 0.34, 1.0))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_box.add_child(desc)

	var badge := Label.new()
	badge.text = "✓ Done"
	badge.add_theme_font_size_override("font_size", 12)
	badge.add_theme_color_override("font_color", Color(0.18, 0.48, 0.24, 1.0))
	badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hbox.add_child(badge)

	return card


func _clear_container(container: Node) -> void:
	if not container:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _set_status(message: String) -> void:
	if status_label:
		status_label.text = message


func _on_state_changed() -> void:
	if is_open:
		refresh()


func _on_inventory_changed(_slot: int = -1, _item: InventoryItem = null, _count: int = 0) -> void:
	if is_open:
		refresh()


func _on_flag_changed(flag_name: String, _value: bool) -> void:
	if is_open and (
		flag_name == "tinkerer_name_revealed"
		or flag_name == "mouse_union_completed"
		or flag_name == "auto_fertilize_paused"
	):
		refresh()


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI
