extends Node

## Autoload owning the active Skein database, runtime world state,
## TranslationServer UI string registration, and reversible resource text overlays.

signal reloaded

const DEFAULT_EXPORT_PATH: String = "res://resources/narrative/lgd.game.json"
const COMMAND_START_QUEST: String = "Command.StartQuest"
const COMMAND_COMPLETE_QUEST: String = "Command.CompleteQuest"

var export_path: String = DEFAULT_EXPORT_PATH
var database: SkeinDatabase = SkeinDatabase.new()
var world: SkeinWorld = null

var _active_translation: Translation = null
var _portrait_cache: Dictionary = {} # res path -> Texture2D
var _sync_suppressed: bool = false

# Reversible overlay tracking: instance_id -> { "ref": WeakRef, "kind": String, "id": String, "orig": Dictionary }
var _overlaid_resources: Dictionary = {}
# Live UI text bindings: Array of { "ref": WeakRef, "key": String, "fallback": String, "property": String }
var _ui_bindings: Array[Dictionary] = []


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_export(export_path)
	call_deferred("_connect_game_state")


func _connect_game_state() -> void:
	if Engine.is_editor_hint():
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if gs and gs.has_signal("flag_changed"):
		if not gs.flag_changed.is_connected(_on_game_state_flag_changed):
			gs.flag_changed.connect(_on_game_state_flag_changed)
		sync_flags_from_game_state()


func is_loaded() -> bool:
	return database != null and database.is_loaded and world != null


func load_export(path: String = DEFAULT_EXPORT_PATH) -> bool:
	var next_db: SkeinDatabase = SkeinDatabase.new()
	if not next_db.load_from_file(path):
		push_warning("SkeinManager: %s (falling back to .tres and default UI text)." % next_db.load_error)
		return false
	if _activate_database(next_db, null):
		export_path = path
		return true
	return false


func load_export_from_dict(raw: Dictionary, source_label: String = "<memory>") -> bool:
	var next_db: SkeinDatabase = SkeinDatabase.new()
	if not next_db.load_from_dict(raw, source_label):
		push_warning("SkeinManager: %s" % next_db.load_error)
		return false
	return _activate_database(next_db, null)


func reload(path: String = "") -> bool:
	var dm: Node = get_node_or_null("/root/DialogueManager")
	if dm and dm.has_method("is_active") and dm.is_active():
		push_warning("SkeinManager: Cannot reload while a dialogue is active.")
		return false
	var target_path: String = path if not path.is_empty() else export_path
	var saved_state: Variant = to_save_data() if is_loaded() else null
	var next_db: SkeinDatabase = SkeinDatabase.new()
	if not next_db.load_from_file(target_path):
		push_warning("SkeinManager: Reload failed — %s" % next_db.load_error)
		return false
	export_path = target_path
	return _activate_database(next_db, saved_state)


func _activate_database(next_db: SkeinDatabase, preserved_state: Variant) -> bool:
	var next_world: SkeinWorld = SkeinWorld.new(next_db.data)
	if not next_world.last_error.is_empty():
		push_warning("SkeinManager: %s" % next_world.last_error)
		return false

	database = next_db
	world = next_world
	_portrait_cache.clear()

	if preserved_state is Dictionary and not preserved_state.is_empty():
		from_save_data(preserved_state)
	sync_flags_from_game_state()

	_swap_translations()
	reapply_all_overlays()
	_refresh_ui_bindings()
	reloaded.emit()
	return true


func _swap_translations() -> void:
	var new_tr: Translation = Translation.new()
	new_tr.locale = "en"
	var ui_strings: Dictionary = database.get_all_ui_strings()
	for k_v: Variant in ui_strings.keys():
		var k: String = String(k_v)
		new_tr.add_message(StringName(k), String(ui_strings[k_v]))

	var tips: Dictionary = database.get_all_tips()
	for tid_v: Variant in tips.keys():
		var tid: String = String(tid_v)
		var ent: Dictionary = tips[tid_v]
		var vals: Dictionary = ent.get("values", {}) if ent.get("values", null) is Dictionary else {}
		var t_title: String = String(vals.get("title", ""))
		var t_body: String = String(vals.get("body", ""))
		if not t_title.is_empty():
			new_tr.add_message(StringName("TIP_%s_TITLE" % tid.to_upper()), t_title)
		if not t_body.is_empty():
			new_tr.add_message(StringName("TIP_%s_BODY" % tid.to_upper()), t_body)

	# Add new translation BEFORE removing old one so raw keys never flash.
	TranslationServer.add_translation(new_tr)
	if _active_translation != null:
		TranslationServer.remove_translation(_active_translation)
	_active_translation = new_tr


# ------------------------------------------------------------------------------
# Flow & Character API
# ------------------------------------------------------------------------------

func has_flow(flow_id_or_name: String) -> bool:
	return is_loaded() and database.has_flow(flow_id_or_name)


func create_story(flow_id_or_name: String) -> SkeinStory:
	if not is_loaded():
		return null
	var fid: String = database.resolve_flow_id(flow_id_or_name)
	if fid.is_empty():
		return null
	sync_flags_from_game_state()
	return SkeinStory.new(world, fid)


func get_character_name(speaker_tech_name: String, fallback: String = "") -> String:
	if not is_loaded() or speaker_tech_name.is_empty():
		return fallback if not fallback.is_empty() else speaker_tech_name
	var ent: Dictionary = database.get_character(speaker_tech_name)
	if ent.is_empty():
		return fallback if not fallback.is_empty() else speaker_tech_name
	var vals: Dictionary = ent.get("values", {}) if ent.get("values", null) is Dictionary else {}
	var label: String = String(vals.get("speaker_label", ""))
	if not label.is_empty():
		return label
	var ename: String = String(ent.get("name", ""))
	if not ename.is_empty():
		return ename
	return fallback if not fallback.is_empty() else speaker_tech_name


func get_character_portrait(speaker_tech_name: String) -> Texture2D:
	if not is_loaded() or speaker_tech_name.is_empty():
		return null
	var ent: Dictionary = database.get_character(speaker_tech_name)
	if ent.is_empty():
		return null
	var vals: Dictionary = ent.get("values", {}) if ent.get("values", null) is Dictionary else {}
	var res_path: String = String(vals.get("portrait_res", ""))
	if res_path.is_empty():
		return null
	if _portrait_cache.has(res_path):
		return _portrait_cache[res_path] as Texture2D
	if ResourceLoader.exists(res_path):
		var tex: Texture2D = load(res_path) as Texture2D
		_portrait_cache[res_path] = tex
		return tex
	_portrait_cache[res_path] = null
	push_warning("SkeinManager: Portrait resource not found: %s" % res_path)
	return null


# ------------------------------------------------------------------------------
# UI Strings & Tips API
# ------------------------------------------------------------------------------

func get_ui_text(key: String, fallback: String = "") -> String:
	if key.is_empty():
		return fallback
	if is_loaded():
		var ui_strings: Dictionary = database.get_all_ui_strings()
		if ui_strings.has(key):
			return String(ui_strings[key])
	if _active_translation != null:
		var translated: String = TranslationServer.translate(StringName(key))
		if translated != key:
			return translated
	return fallback if not fallback.is_empty() else key


func bind_text(node: Object, key: String, fallback: String = "", property: String = "text") -> void:
	if Engine.is_editor_hint() or node == null:
		return
	var effective_fallback: String = fallback
	if effective_fallback.is_empty() and property in node:
		effective_fallback = str(node.get(property))
	node.set(property, get_ui_text(key, effective_fallback))
	_ui_bindings.append({
		"ref": weakref(node),
		"key": key,
		"fallback": effective_fallback,
		"property": property,
	})


func _refresh_ui_bindings() -> void:
	var alive: Array[Dictionary] = []
	for entry: Dictionary in _ui_bindings:
		var wref: WeakRef = entry["ref"]
		var obj: Object = wref.get_ref()
		if obj == null or not is_instance_valid(obj):
			continue
		var prop: String = String(entry["property"])
		obj.set(prop, get_ui_text(String(entry["key"]), String(entry["fallback"])))
		alive.append(entry)
	_ui_bindings = alive


func get_tip(tip_id: String, fallback_title: String = "", fallback_body: String = "") -> Dictionary:
	if is_loaded():
		var ent: Dictionary = database.get_tip_entity(tip_id)
		if not ent.is_empty():
			var vals: Dictionary = ent.get("values", {}) if ent.get("values", null) is Dictionary else {}
			var t_title: String = String(vals.get("title", ""))
			var t_body: String = String(vals.get("body", ""))
			return {
				"title": t_title if not t_title.is_empty() else fallback_title,
				"body": t_body if not t_body.is_empty() else fallback_body,
			}
	return {"title": fallback_title, "body": fallback_body}


func get_journal_entry_values(entry_id: String) -> Dictionary:
	if not is_loaded() or entry_id.is_empty():
		return {}
	var ent: Dictionary = database.get_journal_entity(entry_id)
	if ent.is_empty():
		return {}
	var vals: Variant = ent.get("values", null)
	return vals if vals is Dictionary else {}


func get_calendar_event_values(event_id: String) -> Dictionary:
	if not is_loaded() or event_id.is_empty():
		return {}
	var ent: Dictionary = database.get_calendar_event_entity(event_id)
	if ent.is_empty():
		return {}
	var vals: Variant = ent.get("values", null)
	return vals if vals is Dictionary else {}


# ------------------------------------------------------------------------------
# Reversible Resource Text Overlays (.tres)
# ------------------------------------------------------------------------------

func apply_item_overlay(item: InventoryItem) -> void:
	if item == null or item.id.is_empty():
		return
	var iid: int = item.get_instance_id()
	if not _overlaid_resources.has(iid):
		_overlaid_resources[iid] = {
			"ref": weakref(item),
			"kind": "item",
			"id": item.id,
			"orig": {
				"display_name": item.display_name,
				"description": item.description,
			},
		}
	var orig: Dictionary = _overlaid_resources[iid]["orig"]
	item.display_name = String(orig["display_name"])
	item.description = String(orig["description"])
	if not is_loaded():
		return
	var ent: Dictionary = database.get_item_entity(item.id)
	if ent.is_empty():
		return
	var vals: Dictionary = ent.get("values", {}) if ent.get("values", null) is Dictionary else {}
	var dn: String = String(vals.get("display_name", ""))
	var desc: String = String(vals.get("description", ""))
	if not dn.is_empty():
		item.display_name = dn
	if not desc.is_empty():
		item.description = desc


func apply_buildable_overlay(item: BuildableItem) -> void:
	if item == null or item.id.is_empty():
		return
	var iid: int = item.get_instance_id()
	if not _overlaid_resources.has(iid):
		_overlaid_resources[iid] = {
			"ref": weakref(item),
			"kind": "buildable",
			"id": item.id,
			"orig": {
				"display_name": item.display_name,
			},
		}
	var orig: Dictionary = _overlaid_resources[iid]["orig"]
	item.display_name = String(orig["display_name"])
	if not is_loaded():
		return
	var ent: Dictionary = database.get_buildable_entity(item.id)
	if ent.is_empty():
		return
	var vals: Dictionary = ent.get("values", {}) if ent.get("values", null) is Dictionary else {}
	var dn: String = String(vals.get("display_name", ""))
	if not dn.is_empty():
		item.display_name = dn


func apply_quest_overlay(quest: QuestResource) -> void:
	if quest == null or quest.id.is_empty():
		return
	var iid: int = quest.get_instance_id()
	if not _overlaid_resources.has(iid):
		_overlaid_resources[iid] = {
			"ref": weakref(quest),
			"kind": "quest",
			"id": quest.id,
			"orig": {
				"title": quest.title,
				"description": quest.description,
			},
		}
	var orig: Dictionary = _overlaid_resources[iid]["orig"]
	quest.title = String(orig["title"])
	quest.description = String(orig["description"])
	if not is_loaded():
		return
	var ent: Dictionary = database.get_quest_entity(quest.id)
	if ent.is_empty():
		return
	var vals: Dictionary = ent.get("values", {}) if ent.get("values", null) is Dictionary else {}
	var title: String = String(vals.get("title", ""))
	var desc: String = String(vals.get("description", ""))
	if not title.is_empty():
		quest.title = title
	if not desc.is_empty():
		quest.description = desc


func reapply_all_overlays() -> void:
	var dead_ids: Array[int] = []
	for iid_v: Variant in _overlaid_resources.keys():
		var iid: int = int(iid_v)
		var rec: Dictionary = _overlaid_resources[iid]
		var wref: WeakRef = rec["ref"]
		var obj: Object = wref.get_ref()
		if obj == null or not is_instance_valid(obj):
			dead_ids.append(iid)
			continue
		match String(rec["kind"]):
			"item":
				apply_item_overlay(obj as InventoryItem)
			"buildable":
				apply_buildable_overlay(obj as BuildableItem)
			"quest":
				apply_quest_overlay(obj as QuestResource)
	for iid: int in dead_ids:
		_overlaid_resources.erase(iid)


func restore_original_overlays() -> void:
	for iid_v: Variant in _overlaid_resources.keys():
		var rec: Dictionary = _overlaid_resources[int(iid_v)]
		var obj: Object = (rec["ref"] as WeakRef).get_ref()
		if obj == null or not is_instance_valid(obj):
			continue
		var orig: Dictionary = rec["orig"]
		for prop_v: Variant in orig.keys():
			obj.set(String(prop_v), orig[prop_v])


# ------------------------------------------------------------------------------
# Story Flags & Command Sync
# ------------------------------------------------------------------------------

func _on_game_state_flag_changed(flag_name: String, value: bool) -> void:
	if _sync_suppressed or not is_loaded():
		return
	var var_name: String = "Flags.%s" % flag_name
	if world.has_var_def(var_name):
		world.set_var(var_name, value)


func sync_flags_from_game_state() -> void:
	if not is_loaded():
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not gs.has_method("to_save_data"):
		return
	var flags: Dictionary = gs.to_save_data()
	var prev: bool = _sync_suppressed
	_sync_suppressed = true
	for flag_v: Variant in flags.keys():
		var var_name: String = "Flags.%s" % String(flag_v)
		if world.has_var_def(var_name):
			world.set_var(var_name, bool(flags[flag_v]))
	_sync_suppressed = prev


func sync_flags_to_game_state() -> void:
	if not is_loaded():
		return
	var gs: Node = get_node_or_null("/root/GameState")
	if gs == null or not gs.has_method("set_flag"):
		return
	var prev: bool = _sync_suppressed
	_sync_suppressed = true
	for k_v: Variant in world.changes.keys():
		var k: String = String(k_v)
		if k.begins_with("var:Flags."):
			var var_name: String = k.substr("var:".length())
			if not world.has_var_def(var_name):
				continue
			var flag_name: String = k.substr("var:Flags.".length())
			gs.set_flag(flag_name, SkeinWorld.to_bool(world.changes[k_v]))
	_sync_suppressed = prev


func consume_commands() -> Dictionary:
	var result: Dictionary = {"start_quest": "", "complete_quest": ""}
	if not is_loaded():
		return result
	var sq: Variant = world.get_var(COMMAND_START_QUEST)
	if sq != null and not String(sq).is_empty():
		result["start_quest"] = String(sq)
		world.changes.erase("var:%s" % COMMAND_START_QUEST)
	var cq: Variant = world.get_var(COMMAND_COMPLETE_QUEST)
	if cq != null and not String(cq).is_empty():
		result["complete_quest"] = String(cq)
		world.changes.erase("var:%s" % COMMAND_COMPLETE_QUEST)
	return result


# ------------------------------------------------------------------------------
# Save / Load / Reset
# ------------------------------------------------------------------------------

func reset_runtime_state() -> void:
	if database != null and database.is_loaded:
		world = SkeinWorld.new(database.data)
	else:
		world = null


func to_save_data() -> Dictionary:
	if not is_loaded():
		return {}
	var saved: Dictionary = world.save()
	var changes_dict: Dictionary = saved.get("changes", {})
	var filtered: Dictionary = {}
	for k_v: Variant in changes_dict.keys():
		var k: String = String(k_v)
		if k.begins_with("var:Command."):
			continue
		filtered[k] = changes_dict[k_v]
	saved["changes"] = filtered
	return saved


func from_save_data(data: Dictionary) -> void:
	if not is_loaded() or data.is_empty():
		return
	var prev: bool = _sync_suppressed
	_sync_suppressed = true
	world.load_state(data)
	# Strip any stray Command.* keys from incoming saves.
	world.changes.erase("var:%s" % COMMAND_START_QUEST)
	world.changes.erase("var:%s" % COMMAND_COMPLETE_QUEST)
	_sync_suppressed = prev
