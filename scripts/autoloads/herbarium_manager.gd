extends Node

## Global Herbarium (journal) state, entry catalog, auto-discovery hooks,
## Pressed Memory chapter rewards, and save/load persistence.

signal herbarium_unlocked
signal entry_discovered(entry_id: String, silent: bool)
signal entry_read(entry_id: String)
signal memory_unlocked(memory_id: String)
signal memory_claimed(memory_id: String, reward_slots: int)
signal state_changed

const TAB_NOTES: String = "notes"
const TAB_PEOPLE: String = "people"
const TAB_MEMORIES: String = "memories"

const TAB_ORDER: Array[String] = [
	TAB_NOTES,
	TAB_PEOPLE,
	TAB_MEMORIES,
]

const UNLOCK_FLAG: String = "herbarium_unlocked"
const FLAG_DISCOVERY_MAP: Dictionary = {
	"glider_intro_gift_given": ["npc_glider", "mat_dandelion_tuft", "flora_dandelion"],
	"helpers_unlocked": ["flora_mouse_helper", "struct_mushroom_mouse_hut"],
	"mushroom_cottage_built": ["struct_mushroom_cottage"],
	"bucee_arrived": ["npc_bucee"],
	"bucees_store_built": ["struct_bucees_store"],
	"kevin_met": ["npc_kevin", "struct_cottage_basement"],
	"elias_arrived": ["npc_elias"],
	"mouse_union_started": ["npc_barnaby"],
	"dandeloon_built": ["struct_dandeloon"],
}

## Master catalog: entry_id -> Dictionary
var _entries: Dictionary = {}
## Silently tracked discovery IDs (flora/materials/structures) for Memory unlocks
var _background_ids: Dictionary = {}
## Original catalog text snapshots before Skein overlay: entry_id -> Dictionary
var _base_entry_texts: Dictionary = {}
## Ordered entry IDs per tab: tab_id -> Array[String]
var _tab_entries: Dictionary = {}
## Runtime discovery state: entry_id -> { "read": bool, "count": int }
var _discovered: Dictionary = {}
## Claimed memory chapter IDs (e.g., "mem_01")
var _claimed_memories: Dictionary = {}
## Memories whose unlock notification has already fired (prevents repeat toasts)
var _notified_memories: Dictionary = {}
## Cached icon textures loaded from entry icon_path
var _icon_cache: Dictionary = {}

var _planting_system: PlantingSystem = null
var _was_unlocked: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_catalog()
	apply_skein_overlays()
	call_deferred("_connect_signals")


func _connect_signals() -> void:
	if SkeinManager and not SkeinManager.reloaded.is_connected(_on_skein_reloaded):
		SkeinManager.reloaded.connect(_on_skein_reloaded)
		apply_skein_overlays()
	if Inventory and not Inventory.item_added.is_connected(_on_item_added):
		Inventory.item_added.connect(_on_item_added)
	if Registries and not Registries.buildable_unlocked.is_connected(_on_buildable_unlocked):
		Registries.buildable_unlocked.connect(_on_buildable_unlocked)
	if GameState and not GameState.flag_changed.is_connected(_on_flag_changed):
		GameState.flag_changed.connect(_on_flag_changed)
	if ProgressionManager and not ProgressionManager.note_collected.is_connected(_on_note_collected):
		ProgressionManager.note_collected.connect(_on_note_collected)
	if DialogueManager and not DialogueManager.dialogue_finished.is_connected(_on_dialogue_finished):
		DialogueManager.dialogue_finished.connect(_on_dialogue_finished)

	_was_unlocked = is_unlocked()
	if _was_unlocked:
		retroactive_sync(true)


func register_planting_system(ps: PlantingSystem) -> void:
	if _planting_system == ps:
		return
	unregister_planting_system(_planting_system)
	_planting_system = ps
	if is_instance_valid(_planting_system):
		if not _planting_system.buildable_placed.is_connected(_on_buildable_placed):
			_planting_system.buildable_placed.connect(_on_buildable_placed)
		if is_unlocked():
			_sync_world_buildables(true)


func unregister_planting_system(ps: PlantingSystem) -> void:
	if ps == null or _planting_system != ps:
		return
	if is_instance_valid(_planting_system):
		if _planting_system.buildable_placed.is_connected(_on_buildable_placed):
			_planting_system.buildable_placed.disconnect(_on_buildable_placed)
	_planting_system = null


# ------------------------------------------------------------------------------
# Public Query API
# ------------------------------------------------------------------------------

func is_unlocked() -> bool:
	return GameState != null and GameState.get_flag(UNLOCK_FLAG)


func get_entry(entry_id: String) -> Dictionary:
	return _entries.get(entry_id, {})


func get_entries_for_tab(tab_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids: Array = _tab_entries.get(tab_id, [])
	for id_v in ids:
		var eid: String = String(id_v)
		if _entries.has(eid):
			out.append(_entries[eid])
	return out


func search_entries(query: String, tab_filter: String = "") -> Array[Dictionary]:
	var q: String = query.strip_edges().to_lower()
	var tabs: Array[String] = []
	if not tab_filter.is_empty():
		tabs.append(tab_filter)
	else:
		tabs.assign(TAB_ORDER)
	var results: Array[Dictionary] = []
	for tab_id in tabs:
		for entry in get_entries_for_tab(tab_id):
			if q.is_empty():
				results.append(entry)
				continue
			var eid: String = String(entry["id"])
			if not is_discovered(eid):
				continue
			var title: String = get_entry_title(entry).to_lower()
			var desc: String = get_entry_description(entry).to_lower()
			var source: String = String(entry.get("source", "")).to_lower()
			if title.contains(q) or desc.contains(q) or source.contains(q):
				results.append(entry)
	return results


func is_discovered(entry_id: String) -> bool:
	if _entries.has(entry_id):
		var entry: Dictionary = _entries[entry_id]
		if String(entry.get("tab", "")) == TAB_MEMORIES:
			return is_memory_unlocked(entry_id)
		return _discovered.has(entry_id)
	if _background_ids.has(entry_id):
		return _discovered.has(entry_id)
	return false


func is_unread(entry_id: String) -> bool:
	if not _discovered.has(entry_id):
		return false
	return not bool(_discovered[entry_id].get("read", false))


func get_discovery_count(entry_id: String) -> int:
	if not _discovered.has(entry_id):
		return 0
	return int(_discovered[entry_id].get("count", 1))


func get_unread_count(tab_id: String = "") -> int:
	var total: int = 0
	var tabs: Array[String] = []
	if not tab_id.is_empty():
		tabs.append(tab_id)
	else:
		tabs.assign(TAB_ORDER)
	for t in tabs:
		for entry in get_entries_for_tab(t):
			var eid: String = String(entry["id"])
			if t == TAB_MEMORIES:
				if can_claim_memory(eid):
					total += 1
			elif is_unread(eid):
				total += 1
	return total


func get_tab_progress(tab_id: String) -> Dictionary:
	var entries: Array[Dictionary] = get_entries_for_tab(tab_id)
	var discovered_count: int = 0
	for entry in entries:
		if is_discovered(String(entry["id"])):
			discovered_count += 1
	return {"discovered": discovered_count, "total": entries.size()}


func get_overall_progress() -> Dictionary:
	var discovered_count: int = 0
	var total_count: int = 0
	for tab_id in [TAB_NOTES, TAB_PEOPLE]:
		var p: Dictionary = get_tab_progress(tab_id)
		discovered_count += int(p["discovered"])
		total_count += int(p["total"])
	return {"discovered": discovered_count, "total": total_count}


func get_entry_title(entry: Dictionary) -> String:
	if String(entry.get("id", "")) == "npc_kevin":
		if GameState and GameState.get_flag("tinkerer_name_revealed"):
			return "Kevin"
		return "The Tinkerer"
	var item_id: String = String(entry.get("item_id", ""))
	if not item_id.is_empty() and Registries:
		var item: InventoryItem = Registries.get_item(item_id)
		if item and not item.display_name.is_empty():
			return item.display_name
	var buildable_id: String = String(entry.get("buildable_id", ""))
	if not buildable_id.is_empty() and Registries:
		var b: BuildableItem = Registries.get_buildable(buildable_id)
		if b and not b.display_name.is_empty() and buildable_id != "cozy_cottage":
			return b.display_name
	return String(entry.get("title", entry.get("id", "")))


func get_entry_description(entry: Dictionary) -> String:
	if String(entry.get("id", "")) == "mem_07":
		if GameState and GameState.get_flag("elias_arrived"):
			return String(entry.get("post_elias_description", entry.get("description", "")))
	return String(entry.get("description", ""))


func get_entry_icon(entry: Dictionary) -> Texture2D:
	var item_id: String = String(entry.get("item_id", ""))
	if not item_id.is_empty() and Registries:
		var item: InventoryItem = Registries.get_item(item_id)
		if item and item.icon:
			return item.icon
	var buildable_id: String = String(entry.get("buildable_id", ""))
	if not buildable_id.is_empty() and Registries:
		var b: BuildableItem = Registries.get_buildable(buildable_id)
		if b and b.icon:
			return b.icon
	var icon_path: String = String(entry.get("icon_path", ""))
	if not icon_path.is_empty():
		if _icon_cache.has(icon_path):
			return _icon_cache[icon_path] as Texture2D
		if ResourceLoader.exists(icon_path):
			var tex: Texture2D = load(icon_path) as Texture2D
			_icon_cache[icon_path] = tex
			return tex
	return null


func get_live_schedule_text(entry_id: String) -> String:
	if entry_id == "npc_glider":
		var base: String = SkeinManager.get_ui_text(
			"UI_HERBARIUM_SCHED_GLIDER",
			"Mon–Sat: 6:00 AM – 6:00 PM (Unavailable Sundays)"
		) if SkeinManager else "Mon–Sat: 6:00 AM – 6:00 PM (Unavailable Sundays)"
		var tree: SceneTree = get_tree()
		if tree:
			var glider: Node = tree.get_first_node_in_group("glider")
			if glider and glider.has_method("get_schedule_label"):
				var tpl: String = SkeinManager.get_ui_text(
					"UI_HERBARIUM_SCHED_GLIDER_NOW",
					"%s\nRight now: %s"
				) if SkeinManager else "%s\nRight now: %s"
				return tpl % [base, String(glider.get_schedule_label())]
		return base
	if entry_id == "npc_bucee":
		if GameState and GameState.get_flag("bucee_car_sold"):
			return SkeinManager.get_ui_text(
				"UI_HERBARIUM_SCHED_BUCEE_BIKE",
				"Weekdays: 3:00 PM – 6:00 PM (Bike & Metro)\nWeekends / Holidays / Birthday (Spring 17): 7:00 AM – 5:00 PM"
			) if SkeinManager else "Weekdays: 3:00 PM – 6:00 PM (Bike & Metro)\nWeekends / Holidays / Birthday (Spring 17): 7:00 AM – 5:00 PM"
		return SkeinManager.get_ui_text(
			"UI_HERBARIUM_SCHED_BUCEE_CAR",
			"Weekdays: 2:00 PM – 6:00 PM\nWeekends / Holidays / Birthday (Spring 17): 7:00 AM – 5:00 PM"
		) if SkeinManager else "Weekdays: 2:00 PM – 6:00 PM\nWeekends / Holidays / Birthday (Spring 17): 7:00 AM – 5:00 PM"
	if entry_id == "npc_elias":
		return SkeinManager.get_ui_text(
			"UI_HERBARIUM_SCHED_ELIAS",
			"Arrives on the first Hallow's Eve.\nLocation: Elias's Playground (All Day)."
		) if SkeinManager else "Arrives on the first Hallow's Eve.\nLocation: Elias's Playground (All Day)."
	return String(get_entry(entry_id).get("source", ""))


func apply_skein_overlays() -> void:
	for eid_v: Variant in _entries.keys():
		var eid: String = String(eid_v)
		var entry: Dictionary = _entries[eid]
		if not _base_entry_texts.has(eid):
			_base_entry_texts[eid] = {
				"title": String(entry.get("title", "")),
				"subtitle": String(entry.get("subtitle", "")),
				"description": String(entry.get("description", "")),
				"post_elias_description": String(entry.get("post_elias_description", "")),
				"hint": String(entry.get("hint", "")),
				"source": String(entry.get("source", "")),
				"reward_label": String(entry.get("reward_label", "")),
			}
		var base: Dictionary = _base_entry_texts[eid]
		for field: String in base.keys():
			if entry.has(field) or not String(base[field]).is_empty():
				entry[field] = base[field]
		if SkeinManager and SkeinManager.is_loaded():
			var vals: Dictionary = SkeinManager.get_journal_entry_values(eid)
			if not vals.is_empty():
				for field: String in base.keys():
					var ov: String = String(vals.get(field, ""))
					if not ov.is_empty():
						entry[field] = ov


func _on_skein_reloaded() -> void:
	apply_skein_overlays()
	state_changed.emit()


# ------------------------------------------------------------------------------
# Discovery & Read State
# ------------------------------------------------------------------------------

func discover_entry(entry_id: String, silent: bool = false, increment: int = 1) -> bool:
	if _entries.has(entry_id):
		if String(_entries[entry_id].get("tab", "")) == TAB_MEMORIES:
			return false

		var is_new: bool = not _discovered.has(entry_id)
		if is_new:
			_discovered[entry_id] = {
				"read": false,
				"count": maxi(1, increment),
			}
			entry_discovered.emit(entry_id, silent)
			_check_memory_unlocks(silent)
			state_changed.emit()
			return true

		_discovered[entry_id]["count"] = int(_discovered[entry_id].get("count", 1)) + maxi(0, increment)
		return false

	if _background_ids.has(entry_id):
		var is_new_bg: bool = not _discovered.has(entry_id)
		if is_new_bg:
			_discovered[entry_id] = {
				"read": true,
				"count": maxi(1, increment),
			}
			_check_memory_unlocks(silent)
			state_changed.emit()
			return true
		_discovered[entry_id]["count"] = int(_discovered[entry_id].get("count", 1)) + maxi(0, increment)
		return false

	return false


func mark_read(entry_id: String) -> void:
	if not _discovered.has(entry_id):
		return
	if bool(_discovered[entry_id].get("read", false)):
		return
	_discovered[entry_id]["read"] = true
	entry_read.emit(entry_id)
	state_changed.emit()


## Retroactively logs items, buildables, and characters already encountered
## before the Herbarium was gifted by Glider.
func retroactive_sync(silent: bool = true) -> void:
	if Inventory:
		for i in range(Inventory.get_slot_count()):
			var slot: Variant = Inventory.get_slot(i)
			if slot != null and slot.item != null:
				_discover_for_item_id(slot.item.id, silent, int(slot.count))

	if Registries:
		for b in Registries.get_unlocked_items():
			if b != null:
				_discover_for_buildable_id(b.id, silent)

	_sync_world_buildables(silent)

	if DialogueManager and DialogueManager.has_shown("glider_reveal"):
		discover_entry("npc_glider", silent)
	if GameState:
		for flag_name: String in FLAG_DISCOVERY_MAP:
			if GameState.get_flag(flag_name):
				for entry_id: String in FLAG_DISCOVERY_MAP[flag_name]:
					discover_entry(entry_id, silent)
	_check_memory_unlocks(silent)


func _sync_world_buildables(silent: bool) -> void:
	if not is_instance_valid(_planting_system):
		return
	var seen_ids: Dictionary = {}
	for coords in _planting_system.occupied_tiles:
		var node: Variant = _planting_system.occupied_tiles[coords]
		if not is_instance_valid(node):
			continue
		if node is CozyCottage:
			seen_ids["cozy_cottage"] = true
		elif node.has_method("get_buildable_id"):
			seen_ids[String(node.call("get_buildable_id"))] = true
		elif "buildable_id" in node:
			seen_ids[String(node.get("buildable_id"))] = true
	for bid in seen_ids:
		_discover_for_buildable_id(String(bid), silent)


# ------------------------------------------------------------------------------
# Pressed Memory Entries (GDD §3.6)
# ------------------------------------------------------------------------------

func get_memory_progress(memory_id: String) -> Dictionary:
	var entry: Dictionary = get_entry(memory_id)
	var req_entries: Array = entry.get("required_entries", [])
	var req_flags: Array = entry.get("required_flags", [])
	var total: int = req_entries.size() + req_flags.size()
	var current: int = 0

	for eid_v in req_entries:
		if _discovered.has(String(eid_v)):
			current += 1
	for fl_v in req_flags:
		if GameState and GameState.get_flag(String(fl_v)):
			current += 1

	return {"current": current, "total": maxi(1, total)}


func is_memory_unlocked(memory_id: String) -> bool:
	var entry: Dictionary = get_entry(memory_id)
	if entry.is_empty():
		return false
	var prog: Dictionary = get_memory_progress(memory_id)
	return int(prog["current"]) >= int(prog["total"])


func is_memory_claimed(memory_id: String) -> bool:
	return _claimed_memories.has(memory_id)


func can_claim_memory(memory_id: String) -> bool:
	return is_unlocked() and is_memory_unlocked(memory_id) and not is_memory_claimed(memory_id)


func claim_memory(memory_id: String) -> bool:
	if not can_claim_memory(memory_id):
		return false
	var entry: Dictionary = get_entry(memory_id)
	var reward_slots: int = int(entry.get("reward_slots", 0))
	_claimed_memories[memory_id] = true
	if reward_slots > 0 and Inventory:
		Inventory.expand_slots(reward_slots)
	var reward_buildable: String = String(entry.get("reward_buildable", ""))
	if not reward_buildable.is_empty() and Registries:
		Registries.unlock_item(reward_buildable)
	var reward_flag: String = String(entry.get("reward_flag", ""))
	if not reward_flag.is_empty():
		if GameState:
			GameState.set_flag(reward_flag, true)
		_sync_progression_flag(reward_flag)
	memory_claimed.emit(memory_id, reward_slots)
	state_changed.emit()
	return true


func _sync_progression_flag(flag_name: String) -> void:
	if ProgressionManager == null:
		return
	var changed: bool = false
	match flag_name:
		"auto_fertilize_unlocked":
			if not ProgressionManager.auto_fertilize_unlocked:
				ProgressionManager.auto_fertilize_unlocked = true
				changed = true
		"spore_pouch_unlocked":
			if not ProgressionManager.spore_pouch_unlocked:
				ProgressionManager.spore_pouch_unlocked = true
				changed = true
		"mycelial_network_unlocked":
			if not ProgressionManager.mycelial_network_unlocked:
				ProgressionManager.mycelial_network_unlocked = true
				ProgressionManager.stuart_changed.emit()
				changed = true
		_:
			pass
	if changed:
		ProgressionManager.progression_changed.emit()


# ------------------------------------------------------------------------------
# Signal Callbacks
# ------------------------------------------------------------------------------

func _on_item_added(item: InventoryItem, _slot: int, count: int) -> void:
	if item == null:
		return
	var silent: bool = not is_unlocked()
	_discover_for_item_id(item.id, silent, count)


func _on_buildable_unlocked(item: BuildableItem) -> void:
	if item == null:
		return
	var silent: bool = not is_unlocked()
	_discover_for_buildable_id(item.id, silent)


func _on_buildable_placed(buildable_id: String, _coords: Vector2i) -> void:
	var silent: bool = not is_unlocked()
	_discover_for_buildable_id(buildable_id, silent)


func _on_dialogue_finished() -> void:
	if DialogueManager and DialogueManager.has_shown("glider_reveal"):
		discover_entry("npc_glider", not is_unlocked())


func _on_note_collected(note_id: String) -> void:
	var silent: bool = not is_unlocked()
	if _entries.has(note_id):
		discover_entry(note_id, silent)
	elif note_id.begins_with("dads_note"):
		discover_entry("note_dads_devlog", silent)
	elif note_id.begins_with("tide_bottle"):
		discover_entry("note_tide_echoes", silent)


func _on_flag_changed(flag_name: String, value: bool) -> void:
	if not value:
		return
	_sync_progression_flag(flag_name)
	if flag_name == UNLOCK_FLAG and not _was_unlocked:
		_was_unlocked = true
		retroactive_sync(true)
		herbarium_unlocked.emit()
		# Notify for any memories that are already ready to claim upon receiving the Herbarium.
		for entry in get_entries_for_tab(TAB_MEMORIES):
			var mid: String = String(entry["id"])
			if is_memory_unlocked(mid) and not is_memory_claimed(mid):
				_notified_memories[mid] = true
				memory_unlocked.emit(mid)
		state_changed.emit()
		return

	var silent: bool = not is_unlocked()
	if FLAG_DISCOVERY_MAP.has(flag_name):
		for entry_id: String in FLAG_DISCOVERY_MAP[flag_name]:
			discover_entry(entry_id, silent)
	_check_memory_unlocks(silent)
	state_changed.emit()


func _check_memory_unlocks(silent: bool) -> void:
	for entry in get_entries_for_tab(TAB_MEMORIES):
		var mid: String = String(entry["id"])
		if _notified_memories.has(mid) or is_memory_claimed(mid):
			continue
		if is_memory_unlocked(mid):
			_notified_memories[mid] = true
			if not silent and is_unlocked():
				memory_unlocked.emit(mid)


func _discover_for_item_id(item_id: String, silent: bool, count: int = 1) -> void:
	match item_id:
		"dandelion_tuft":
			discover_entry("mat_dandelion_tuft", silent, count)
			discover_entry("flora_dandelion", silent, 1)
		"shroom":
			discover_entry("mat_shroom", silent, count)
			discover_entry("flora_shroom", silent, 1)
		"wood":
			discover_entry("mat_wood", silent, count)
			discover_entry("flora_tree", silent, 1)
		"stone":
			discover_entry("mat_stone", silent, count)
		"acorn":
			discover_entry("mat_acorn", silent, count)
			discover_entry("flora_tree", silent, 1)
		"dandelion_fiber":
			discover_entry("mat_dandelion_fiber", silent, count)
		"metal_parts":
			discover_entry("mat_metal_parts", silent, count)
		"wish_fertilizer":
			discover_entry("mat_wish_fertilizer", silent, count)
		"wish_block":
			discover_entry("mat_wish_block", silent, count)
		"dandelion_infusion_tea":
			discover_entry("mat_infusion_tea", silent, count)
		"echo_petals":
			discover_entry("flora_echo_petals", silent, count)
		"willow_wrench":
			discover_entry("struct_willow_wrench", silent, count)
		_:
			pass


func _discover_for_buildable_id(buildable_id: String, silent: bool) -> void:
	match buildable_id:
		"dandelion":
			discover_entry("flora_dandelion", silent)
		"mushroom_plant":
			discover_entry("flora_shroom", silent)
		"tree":
			discover_entry("flora_tree", silent)
		"mushroom_house":
			discover_entry("struct_mushroom_mouse_hut", silent)
			discover_entry("flora_mouse_helper", silent)
		"barrel":
			discover_entry("struct_barrel", silent)
		"cozy_cottage":
			discover_entry("struct_mushroom_cottage", silent)
		"processor":
			discover_entry("struct_processor", silent)
		"bucees_store":
			discover_entry("struct_bucees_store", silent)
		"stone_deposit":
			discover_entry("mat_stone", silent)
		"fabricator":
			discover_entry("struct_fabricator", silent)
		"dandelion_seedbed":
			discover_entry("struct_dandelion_seedbed", silent)
		"water_pump":
			discover_entry("struct_water_pump", silent)
		"dandeloon":
			discover_entry("struct_dandeloon", silent)
		_:
			pass


# ------------------------------------------------------------------------------
# Save / Load / Reset
# ------------------------------------------------------------------------------

func reset() -> void:
	_discovered.clear()
	_claimed_memories.clear()
	_notified_memories.clear()
	_was_unlocked = false
	state_changed.emit()


func to_save_data() -> Dictionary:
	return {
		"discovered": _discovered.duplicate(true),
		"claimed_memories": _claimed_memories.keys(),
		"notified_memories": _notified_memories.keys(),
	}


func from_save_data(data: Dictionary) -> void:
	_discovered.clear()
	_claimed_memories.clear()
	_notified_memories.clear()

	var disc: Variant = data.get("discovered", {})
	if disc is Dictionary:
		for eid_v in disc.keys():
			var eid: String = String(eid_v)
			if (_entries.has(eid) or _background_ids.has(eid)) and disc[eid_v] is Dictionary:
				_discovered[eid] = {
					"read": true if _background_ids.has(eid) else bool(disc[eid_v].get("read", false)),
					"count": maxi(1, int(disc[eid_v].get("count", 1))),
				}

	var claimed: Variant = data.get("claimed_memories", [])
	if claimed is Array:
		for mid_v in claimed:
			var mid: String = String(mid_v)
			if _entries.has(mid):
				_claimed_memories[mid] = true
				_notified_memories[mid] = true

	var notified: Variant = data.get("notified_memories", [])
	if notified is Array:
		for mid_v in notified:
			var mid: String = String(mid_v)
			if _entries.has(mid):
				_notified_memories[mid] = true

	_was_unlocked = is_unlocked()
	if _was_unlocked:
		retroactive_sync(true)
	state_changed.emit()


# ------------------------------------------------------------------------------
# Catalog Definition (All 3 Tabs + Silent Background Milestones)
# ------------------------------------------------------------------------------

func _register(entry: Dictionary) -> void:
	var eid: String = String(entry["id"])
	var tab_id: String = String(entry["tab"])
	_entries[eid] = entry
	if not _tab_entries.has(tab_id):
		_tab_entries[tab_id] = []
	_tab_entries[tab_id].append(eid)


func _build_catalog() -> void:
	_entries.clear()
	_background_ids.clear()
	_tab_entries.clear()
	for t in TAB_ORDER:
		_tab_entries[t] = []

	for bg_id in HerbariumCatalog.get_background_discovery_ids():
		_background_ids[bg_id] = true

	for entry in HerbariumCatalog.get_entries():
		_register(entry)
