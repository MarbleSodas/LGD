# gdlint: disable=max-public-methods
extends Node

## Tracks long-term meta-progression: Tinkerer upgrades & research, augments,
## tea buffs, the Fungal Aqueduct hydration graph, Elias's growth & chess ELO,
## collectible notes/bottles/keepsakes, world map fog, and STUART / Mycelial
## Network linked storage access.

signal progression_changed
signal hydration_changed
signal upgrade_purchased(upgrade_id: String)
signal research_completed(project_id: String)
signal buff_changed
signal elias_progressed
signal note_collected(note_id: String)
signal stuart_changed

const MAX_AUGMENT_SLOTS: int = 6
const MAX_SEEDBED_TIER: int = 3
const MAX_WISH_AMPLIFIER_TIER: int = 5
const WISH_AMPLIFIER_MULTIPLIERS: Array[float] = [1.0, 5.0, 25.0, 100.0, 500.0, 2000.0]
const SEEDBED_TIER_MULTIPLIERS: Array[float] = [1.0, 2.0, 5.0, 10.0]
const SEEDBED_TIER3_MAX_MULTIPLIER: float = 20.0
const WISH_FERTILIZER_MULTIPLIER: float = 3.0
const SUPER_WISH_NECTAR_MULTIPLIER: float = 4.0
const SPRING_YIELD_MULTIPLIER: float = 1.5

const TEA_BUFF_DURATION_MINUTES: float = 720.0
const WINTER_TEA_MULTIPLIER: float = 2.0

const HYDRATION_MAX_STEPS: int = 30
const WISH_CRATE_STACK_LIMIT: int = 10000

const HELPER_BASE_CARRY: int = 10
const HELPER_SPORE_POUCH_CARRY: int = 50
const HELPER_FALL_SPEED_BONUS: float = 0.25

const ELIAS_ARRIVAL_DAY: int = 47
const DAYS_PER_YEAR: int = 122
const ELIAS_BASE_ELO: int = 400
const ELIAS_MAX_ELO: int = 1600
const ELIAS_EXP_PER_LEVEL: int = 100

const CARDINAL_DIRS: Array[Vector2i] = [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
]

# Tinkerer & Research
var seedbed_tier: int = 0
var wish_amplifier_tier: int = 0
var wish_crate_unlocked: bool = false
var spore_pouch_unlocked: bool = false
var mycelial_network_unlocked: bool = false
var auto_fertilize_unlocked: bool = false
var helper_speed_level: int = 0
var mouse_union_rest_bonus: bool = false
var mouse_cosmetic_mode: String = "none"
var helper_names: Dictionary = {}
var bob_unlocked: bool = false
var stuart_unlocked: bool = false
var hot_air_balloon_unlocked: bool = false

# Augments & Tea Buffs
var augment_slots: Array[String] = []
var active_tea_buffs: Dictionary = {}

# Hydration Graph
var _water_pumps: Dictionary = {}
var _aqueducts: Dictionary = {}
var _hydrated_tiles: Dictionary = {}
var wrench_overlay_enabled: bool = false

# Elias & Side Arcs
var elias_relationship_level: int = 1
var elias_relationship_exp: int = 0
var elias_chess_matches: int = 0
var elias_chess_wins: int = 0
var elias_age_bonus_years: int = 0

var collected_field_notes: Dictionary = {}
var collected_dads_notes: Dictionary = {}
var collected_tide_bottles: Dictionary = {}
var keepsakes_claimed: Dictionary = {}

# World Map Exploration Persistence
var discovered_zones: Dictionary = {}
var fog_revealed_chunks: Dictionary = {}


func _ready() -> void:
	_reset_augment_slots()


# ------------------------------------------------------------------------------
# Tinkerer & Research
# ------------------------------------------------------------------------------

func get_wish_amplifier_multiplier() -> float:
	var idx: int = clampi(wish_amplifier_tier, 0, WISH_AMPLIFIER_MULTIPLIERS.size() - 1)
	return WISH_AMPLIFIER_MULTIPLIERS[idx]


func upgrade_wish_amplifier() -> bool:
	if wish_amplifier_tier >= MAX_WISH_AMPLIFIER_TIER:
		return false
	wish_amplifier_tier += 1
	upgrade_purchased.emit("wish_amplifier_tier_%d" % wish_amplifier_tier)
	progression_changed.emit()
	return true


func unlock_hot_air_balloon() -> bool:
	if hot_air_balloon_unlocked:
		return false
	hot_air_balloon_unlocked = true
	if GameState != null:
		GameState.set_flag("tinkerer_name_revealed", true)
	research_completed.emit("hot_air_balloon")
	progression_changed.emit()
	return true


func get_tinkerer_display_name() -> String:
	if GameState != null and GameState.get_flag("tinkerer_name_revealed"):
		return "Kevin"
	return "The Tinkerer"


func is_tinkerer_unlocked() -> bool:
	if GameState != null and GameState.get_flag("tinkerer_unlocked"):
		return true
	if TimeManager != null and TimeManager.is_time_active() and TimeManager.current_day >= TimeManager.TINKERER_UNLOCK_DAY:
		return true
	return false


# ------------------------------------------------------------------------------
# Augments & Tea Buffs
# ------------------------------------------------------------------------------

func equip_augment(item_id: String, slot_idx: int = -1) -> bool:
	if item_id.is_empty():
		return false
	_ensure_augment_slots_size()

	var existing_idx: int = augment_slots.find(item_id)
	if slot_idx < 0:
		if existing_idx != -1:
			return false
		var empty_idx: int = augment_slots.find("")
		if empty_idx == -1:
			return false
		augment_slots[empty_idx] = item_id
	else:
		if slot_idx < 0 or slot_idx >= MAX_AUGMENT_SLOTS:
			return false
		if existing_idx != -1 and existing_idx != slot_idx:
			return false
		augment_slots[slot_idx] = item_id

	buff_changed.emit()
	progression_changed.emit()
	return true


func unequip_augment(slot_idx: int) -> String:
	_ensure_augment_slots_size()
	if slot_idx < 0 or slot_idx >= MAX_AUGMENT_SLOTS:
		return ""
	var previous: String = augment_slots[slot_idx]
	if previous.is_empty():
		return ""
	augment_slots[slot_idx] = ""
	buff_changed.emit()
	progression_changed.emit()
	return previous


func has_augment(item_id: String) -> bool:
	return not item_id.is_empty() and augment_slots.has(item_id)


func get_equipped_augments() -> Array[String]:
	var equipped: Array[String] = []
	for item_id in augment_slots:
		if not item_id.is_empty():
			equipped.append(item_id)
	return equipped


func activate_tea_buff(item_id: String) -> bool:
	var duration: float = 0.0
	match item_id:
		"dandelion_infusion_tea":
			duration = TEA_BUFF_DURATION_MINUTES
			if TimeManager != null and TimeManager.is_winter():
				duration *= WINTER_TEA_MULTIPLIER
		"chamomile_dandelion_tea":
			duration = TEA_BUFF_DURATION_MINUTES
		_:
			return false

	active_tea_buffs[item_id] = duration
	buff_changed.emit()
	progression_changed.emit()
	return true


func advance_buffs(game_minutes: float) -> void:
	if game_minutes <= 0.0 or active_tea_buffs.is_empty():
		return
	var expired: Array[String] = []
	var changed: bool = false
	for buff_id in active_tea_buffs:
		var remaining: float = float(active_tea_buffs[buff_id]) - game_minutes
		if remaining <= 0.0:
			expired.append(str(buff_id))
			changed = true
		else:
			active_tea_buffs[buff_id] = remaining
	for buff_id in expired:
		active_tea_buffs.erase(buff_id)
	if changed:
		buff_changed.emit()


# ------------------------------------------------------------------------------
# Multipliers & Helper Stats
# ------------------------------------------------------------------------------

func get_player_speed_multiplier() -> float:
	var mult: float = 1.0
	if active_tea_buffs.has("dandelion_infusion_tea"):
		mult += 0.25
	if has_augment("breeze_charm"):
		mult += 0.15
	return mult


func get_pickup_radius_multiplier() -> float:
	var mult: float = 1.0
	if active_tea_buffs.has("chamomile_dandelion_tea"):
		mult += 0.25
	if has_augment("magnet_charm"):
		mult += 0.5
	return mult


func get_processor_speed_multiplier() -> float:
	var mult: float = 1.0
	if has_augment("refactor_patch"):
		mult += 0.15
	if has_augment("developer_duck"):
		mult += 0.10
	return mult


func get_dandelion_yield_multiplier(
	is_seedbed: bool = false,
	tier: int = 0,
	hydrated: bool = false,
	fertilized: bool = false,
	super_nectar: bool = false
) -> float:
	var mult: float = 1.0
	if TimeManager != null and TimeManager.is_spring():
		mult *= SPRING_YIELD_MULTIPLIER
	if is_seedbed:
		var eff_tier: int = clampi(tier, 0, MAX_SEEDBED_TIER)
		if eff_tier == MAX_SEEDBED_TIER and hydrated and fertilized:
			mult *= SEEDBED_TIER3_MAX_MULTIPLIER
		else:
			mult *= SEEDBED_TIER_MULTIPLIERS[eff_tier]
	if fertilized:
		mult *= WISH_FERTILIZER_MULTIPLIER
	if super_nectar:
		mult *= SUPER_WISH_NECTAR_MULTIPLIER
	mult *= get_wish_amplifier_multiplier()
	return mult


func get_helper_speed_multiplier() -> float:
	var mult: float = 1.0
	if spore_pouch_unlocked:
		mult *= 2.0
	if helper_speed_level > 0:
		mult += float(helper_speed_level) * 0.15
	if TimeManager != null and TimeManager.is_fall():
		mult *= 1.0 + HELPER_FALL_SPEED_BONUS
	return mult


func get_helper_carry_capacity() -> int:
	return HELPER_SPORE_POUCH_CARRY if spore_pouch_unlocked else HELPER_BASE_CARRY


## Returns the recovery-rate multiplier for resting Mouse Helpers (higher = faster rest).
func get_helper_rest_multiplier() -> float:
	var mult: float = 1.0
	if mouse_union_rest_bonus:
		mult *= 1.25
	if active_tea_buffs.has("chamomile_dandelion_tea"):
		mult *= 1.15
	return mult


# ------------------------------------------------------------------------------
# Hydration Graph (Water Pumps + Fungal Aqueducts)
# ------------------------------------------------------------------------------

func register_water_pump(tile: Vector2i) -> void:
	if _water_pumps.has(tile):
		return
	_water_pumps[tile] = true
	_recompute_hydration()
	hydration_changed.emit()


func unregister_water_pump(tile: Vector2i) -> void:
	if not _water_pumps.erase(tile):
		return
	_recompute_hydration()
	hydration_changed.emit()


func register_aqueduct(tile: Vector2i) -> void:
	if _aqueducts.has(tile):
		return
	_aqueducts[tile] = true
	_recompute_hydration()
	hydration_changed.emit()


func unregister_aqueduct(tile: Vector2i) -> void:
	if not _aqueducts.erase(tile):
		return
	_recompute_hydration()
	hydration_changed.emit()


func get_water_pumps() -> Array[Vector2i]:
	var pumps: Array[Vector2i] = []
	for tile in _water_pumps:
		pumps.append(tile)
	return pumps


func get_aqueducts() -> Array[Vector2i]:
	var pipes: Array[Vector2i] = []
	for tile in _aqueducts:
		pipes.append(tile)
	return pipes


func is_tile_hydrated(tile: Vector2i) -> bool:
	return _hydrated_tiles.has(tile)


func get_hydrated_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for tile in _hydrated_tiles:
		tiles.append(tile)
	return tiles


func set_wrench_overlay_enabled(enabled: bool) -> void:
	if wrench_overlay_enabled == enabled:
		return
	wrench_overlay_enabled = enabled
	hydration_changed.emit()


func _recompute_hydration() -> void:
	_hydrated_tiles.clear()
	if _water_pumps.is_empty():
		return

	var queue: Array[Dictionary] = []
	var visited_conduits: Dictionary = {}

	for pump_tile in _water_pumps:
		var pt: Vector2i = pump_tile
		visited_conduits[pt] = true
		queue.append({"tile": pt, "dist": 0})

	var head: int = 0
	while head < queue.size():
		var entry: Dictionary = queue[head]
		head += 1
		var tile: Vector2i = entry["tile"]
		var dist: int = int(entry["dist"])

		_hydrated_tiles[tile] = true
		for dir in CARDINAL_DIRS:
			var neighbor: Vector2i = tile + dir
			_hydrated_tiles[neighbor] = true
			if dist < HYDRATION_MAX_STEPS and _aqueducts.has(neighbor) and not visited_conduits.has(neighbor):
				visited_conduits[neighbor] = true
				queue.append({"tile": neighbor, "dist": dist + 1})


# ------------------------------------------------------------------------------
# Elias & Side Arcs
# ------------------------------------------------------------------------------

func get_elias_age_years() -> int:
	var day: int = TimeManager.current_day if TimeManager != null else 1
	if day < ELIAS_ARRIVAL_DAY:
		return 0
	return int((day - ELIAS_ARRIVAL_DAY) / DAYS_PER_YEAR) + elias_age_bonus_years


func add_elias_exp(amount: int) -> void:
	if amount <= 0:
		return
	var mult: float = 1.0
	if has_augment("paper_crown"):
		mult += 0.10
	if HerbariumManager != null and HerbariumManager.has_method("is_memory_claimed"):
		if HerbariumManager.is_memory_claimed("mem_08"):
			mult += 0.10
	var gained: int = maxi(1, int(round(float(amount) * mult)))
	elias_relationship_exp += gained
	while elias_relationship_exp >= elias_relationship_level * ELIAS_EXP_PER_LEVEL:
		elias_relationship_exp -= elias_relationship_level * ELIAS_EXP_PER_LEVEL
		elias_relationship_level += 1
	elias_progressed.emit()
	progression_changed.emit()


func get_elias_chess_elo() -> int:
	var age: int = maxi(0, get_elias_age_years())
	var age_bonus: int = mini(600, age * 60)
	var match_bonus: int = elias_chess_matches * 15 + elias_chess_wins * 10
	return clampi(ELIAS_BASE_ELO + age_bonus + match_bonus, ELIAS_BASE_ELO, ELIAS_MAX_ELO)


func collect_field_note(note_id: String) -> bool:
	if note_id.is_empty() or collected_field_notes.has(note_id):
		return false
	collected_field_notes[note_id] = true
	note_collected.emit(note_id)
	progression_changed.emit()
	return true


func collect_dads_note(note_id: String) -> bool:
	if note_id.is_empty() or collected_dads_notes.has(note_id):
		return false
	collected_dads_notes[note_id] = true
	note_collected.emit(note_id)
	progression_changed.emit()
	return true


func collect_tide_bottle(bottle_id: String) -> bool:
	if bottle_id.is_empty() or collected_tide_bottles.has(bottle_id):
		return false
	collected_tide_bottles[bottle_id] = true
	note_collected.emit(bottle_id)
	progression_changed.emit()
	return true


func claim_keepsake(npc_id: String, item_id: String) -> bool:
	if npc_id.is_empty() or item_id.is_empty() or keepsakes_claimed.has(npc_id):
		return false
	keepsakes_claimed[npc_id] = item_id
	progression_changed.emit()
	return true


# ------------------------------------------------------------------------------
# STUART & Mycelial Network Linked Storage
# ------------------------------------------------------------------------------

func is_stuart_available() -> bool:
	return stuart_unlocked or mycelial_network_unlocked


func get_linked_containers() -> Array:
	var containers: Array = []
	if not is_stuart_available():
		return containers
	var tree: SceneTree = get_tree()
	if tree == null:
		return containers

	var seen_ids: Dictionary = {}
	for node in tree.get_nodes_in_group("storage_barrel"):
		_collect_container_from_node(node, containers, seen_ids)

	for ps in tree.get_nodes_in_group("planting_system"):
		if "occupied_tiles" in ps and ps.occupied_tiles is Dictionary:
			for tile_node in ps.occupied_tiles.values():
				_collect_container_from_node(tile_node, containers, seen_ids)

	return containers


func get_combined_item_count(item_id: String) -> int:
	var total: int = Inventory.count_item(item_id) if Inventory != null else 0
	for container in get_linked_containers():
		if container != null and container.has_method("count_item"):
			total += int(container.count_item(item_id))
	return total


func consume_combined_item(item_id: String, count: int) -> bool:
	if count <= 0:
		return true
	if get_combined_item_count(item_id) < count:
		return false

	var remaining: int = count
	if Inventory != null:
		var inv_have: int = Inventory.count_item(item_id)
		var inv_take: int = mini(remaining, inv_have)
		if inv_take > 0 and Inventory.consume_item(item_id, inv_take):
			remaining -= inv_take

	if remaining <= 0:
		return true

	for container in get_linked_containers():
		if remaining <= 0:
			break
		if container == null or not ("slot_count" in container):
			continue
		for slot_idx in range(int(container.slot_count)):
			if remaining <= 0:
				break
			var slot: Variant = container.get_slot(slot_idx)
			if slot != null and slot.item != null and slot.item.id == item_id:
				var take: int = mini(remaining, int(slot.count))
				container.remove_item(slot_idx, take)
				remaining -= take

	return remaining <= 0


func get_all_stored_item_counts() -> Dictionary:
	var counts: Dictionary = {}
	if Inventory != null:
		var inv_counts: Dictionary = Inventory.get_item_count_map()
		for item_id in inv_counts:
			counts[item_id] = int(counts.get(item_id, 0)) + int(inv_counts[item_id])
	for container in get_linked_containers():
		if container != null and container.has_method("to_item_counts"):
			var c_counts: Dictionary = container.to_item_counts()
			for item_id in c_counts:
				counts[item_id] = int(counts.get(item_id, 0)) + int(c_counts[item_id])
	return counts


func _collect_container_from_node(node: Variant, out: Array, seen_ids: Dictionary) -> void:
	if node == null or not is_instance_valid(node):
		return
	var container: Variant = null
	if node.has_method("get_container"):
		container = node.get_container()
	elif "container" in node:
		container = node.container
	if container == null or not is_instance_valid(container):
		return
	var cid: int = container.get_instance_id()
	if seen_ids.has(cid):
		return
	seen_ids[cid] = true
	out.append(container)


# ------------------------------------------------------------------------------
# Save / Load / Reset
# ------------------------------------------------------------------------------

func to_save_data() -> Dictionary:
	var pumps_data: Array = []
	for tile in _water_pumps:
		var pt: Vector2i = tile
		pumps_data.append([pt.x, pt.y])
	var aqueducts_data: Array = []
	for tile in _aqueducts:
		var at: Vector2i = tile
		aqueducts_data.append([at.x, at.y])

	return {
		"seedbed_tier": seedbed_tier,
		"wish_amplifier_tier": wish_amplifier_tier,
		"wish_crate_unlocked": wish_crate_unlocked,
		"spore_pouch_unlocked": spore_pouch_unlocked,
		"mycelial_network_unlocked": mycelial_network_unlocked,
		"auto_fertilize_unlocked": auto_fertilize_unlocked,
		"helper_speed_level": helper_speed_level,
		"mouse_union_rest_bonus": mouse_union_rest_bonus,
		"mouse_cosmetic_mode": mouse_cosmetic_mode,
		"helper_names": helper_names.duplicate(true),
		"bob_unlocked": bob_unlocked,
		"stuart_unlocked": stuart_unlocked,
		"hot_air_balloon_unlocked": hot_air_balloon_unlocked,
		"augment_slots": augment_slots.duplicate(),
		"active_tea_buffs": active_tea_buffs.duplicate(true),
		"water_pumps": pumps_data,
		"aqueducts": aqueducts_data,
		"wrench_overlay_enabled": wrench_overlay_enabled,
		"elias_relationship_level": elias_relationship_level,
		"elias_relationship_exp": elias_relationship_exp,
		"elias_chess_matches": elias_chess_matches,
		"elias_chess_wins": elias_chess_wins,
		"elias_age_bonus_years": elias_age_bonus_years,
		"collected_field_notes": collected_field_notes.duplicate(true),
		"collected_dads_notes": collected_dads_notes.duplicate(true),
		"collected_tide_bottles": collected_tide_bottles.duplicate(true),
		"keepsakes_claimed": keepsakes_claimed.duplicate(true),
		"discovered_zones": discovered_zones.duplicate(true),
		"fog_revealed_chunks": fog_revealed_chunks.duplicate(true),
	}


func from_save_data(data: Dictionary) -> void:
	reset()
	if data.is_empty():
		return

	seedbed_tier = clampi(int(data.get("seedbed_tier", 0)), 0, MAX_SEEDBED_TIER)
	wish_amplifier_tier = clampi(int(data.get("wish_amplifier_tier", 0)), 0, MAX_WISH_AMPLIFIER_TIER)
	wish_crate_unlocked = bool(data.get("wish_crate_unlocked", false))
	spore_pouch_unlocked = bool(data.get("spore_pouch_unlocked", false))
	mycelial_network_unlocked = bool(data.get("mycelial_network_unlocked", false))
	auto_fertilize_unlocked = bool(data.get("auto_fertilize_unlocked", false))
	helper_speed_level = maxi(0, int(data.get("helper_speed_level", 0)))
	mouse_union_rest_bonus = bool(data.get("mouse_union_rest_bonus", false))
	mouse_cosmetic_mode = str(data.get("mouse_cosmetic_mode", "none"))
	helper_names = _copy_dict(data.get("helper_names", {}))
	bob_unlocked = bool(data.get("bob_unlocked", false))
	stuart_unlocked = bool(data.get("stuart_unlocked", false))
	hot_air_balloon_unlocked = bool(data.get("hot_air_balloon_unlocked", false))

	_reset_augment_slots()
	var saved_augments: Variant = data.get("augment_slots", [])
	if saved_augments is Array:
		var limit: int = mini(saved_augments.size(), MAX_AUGMENT_SLOTS)
		for i in range(limit):
			augment_slots[i] = str(saved_augments[i])

	active_tea_buffs = _copy_dict(data.get("active_tea_buffs", {}))

	_load_tile_set(data.get("water_pumps", []), _water_pumps)
	_load_tile_set(data.get("aqueducts", []), _aqueducts)
	wrench_overlay_enabled = bool(data.get("wrench_overlay_enabled", false))
	_recompute_hydration()

	elias_relationship_level = maxi(1, int(data.get("elias_relationship_level", 1)))
	elias_relationship_exp = maxi(0, int(data.get("elias_relationship_exp", 0)))
	elias_chess_matches = maxi(0, int(data.get("elias_chess_matches", 0)))
	elias_chess_wins = maxi(0, int(data.get("elias_chess_wins", 0)))
	elias_age_bonus_years = maxi(0, int(data.get("elias_age_bonus_years", 0)))

	collected_field_notes = _copy_dict(data.get("collected_field_notes", {}))
	collected_dads_notes = _copy_dict(data.get("collected_dads_notes", {}))
	collected_tide_bottles = _copy_dict(data.get("collected_tide_bottles", {}))
	keepsakes_claimed = _copy_dict(data.get("keepsakes_claimed", {}))
	discovered_zones = _copy_dict(data.get("discovered_zones", {}))
	fog_revealed_chunks = _copy_dict(data.get("fog_revealed_chunks", {}))

	progression_changed.emit()
	hydration_changed.emit()
	buff_changed.emit()
	elias_progressed.emit()
	stuart_changed.emit()


func reset() -> void:
	seedbed_tier = 0
	wish_amplifier_tier = 0
	wish_crate_unlocked = false
	spore_pouch_unlocked = false
	mycelial_network_unlocked = false
	auto_fertilize_unlocked = false
	helper_speed_level = 0
	mouse_union_rest_bonus = false
	mouse_cosmetic_mode = "none"
	helper_names.clear()
	bob_unlocked = false
	stuart_unlocked = false
	hot_air_balloon_unlocked = false

	_reset_augment_slots()
	active_tea_buffs.clear()

	_water_pumps.clear()
	_aqueducts.clear()
	_hydrated_tiles.clear()
	wrench_overlay_enabled = false

	elias_relationship_level = 1
	elias_relationship_exp = 0
	elias_chess_matches = 0
	elias_chess_wins = 0
	elias_age_bonus_years = 0

	collected_field_notes.clear()
	collected_dads_notes.clear()
	collected_tide_bottles.clear()
	keepsakes_claimed.clear()
	discovered_zones.clear()
	fog_revealed_chunks.clear()

	progression_changed.emit()
	hydration_changed.emit()
	buff_changed.emit()
	elias_progressed.emit()
	stuart_changed.emit()


func _reset_augment_slots() -> void:
	augment_slots.clear()
	for _i in range(MAX_AUGMENT_SLOTS):
		augment_slots.append("")


func _ensure_augment_slots_size() -> void:
	while augment_slots.size() < MAX_AUGMENT_SLOTS:
		augment_slots.append("")
	if augment_slots.size() > MAX_AUGMENT_SLOTS:
		augment_slots.resize(MAX_AUGMENT_SLOTS)


func _copy_dict(value: Variant) -> Dictionary:
	if value is Dictionary:
		return value.duplicate(true)
	return {}


func _load_tile_set(raw: Variant, target: Dictionary) -> void:
	target.clear()
	if not (raw is Array):
		return
	for entry in raw:
		if entry is Array and entry.size() >= 2:
			target[Vector2i(int(entry[0]), int(entry[1]))] = true
		elif entry is Dictionary and entry.has("x") and entry.has("y"):
			target[Vector2i(int(entry["x"]), int(entry["y"]))] = true
