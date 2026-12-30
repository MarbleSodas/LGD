class_name SkeinDatabase
extends RefCounted

## Loads and indexes a compiled `skein.export` v5 JSON file for fast lookup
## of flows, characters, quests, items, buildables, tips, and UI strings.

var data: Dictionary = {}
var is_loaded: bool = false
var load_error: String = ""

const SECTION_TAG_PREFIX: String = "section:"

var _flows_by_name: Dictionary = {}      # flow.name -> flow.id
var _sections_by_name: Dictionary = {}   # section_name -> { "flow_id": String, "node_id": String }
var _characters_by_name: Dictionary = {} # technical name -> entity dict
var _quests_by_id: Dictionary = {}       # quest_id -> entity dict
var _items_by_id: Dictionary = {}        # item_id -> entity dict
var _buildables_by_id: Dictionary = {}   # buildable_id -> entity dict
var _tips_by_id: Dictionary = {}         # tip_id -> entity dict
var _journal_by_id: Dictionary = {}      # entry_id -> entity dict
var _calendar_events_by_id: Dictionary = {} # event_id -> entity dict
var _ui_strings: Dictionary = {}         # key -> text


func load_from_file(path: String) -> bool:
	_clear()
	if not FileAccess.file_exists(path):
		load_error = "Skein export not found: %s" % path
		return false
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		load_error = "Could not open Skein export: %s" % path
		return false
	var content: String = file.get_as_text()
	file.close()
	return load_from_json_string(content, path)


func load_from_json_string(content: String, source_label: String = "<memory>") -> bool:
	_clear()
	var json: JSON = JSON.new()
	var err: Error = json.parse(content)
	if err != OK:
		load_error = "JSON parse error in %s at line %d: %s" % [source_label, json.get_error_line(), json.get_error_message()]
		return false
	if not (json.data is Dictionary):
		load_error = "Skein export root in %s must be a JSON object." % source_label
		return false
	return load_from_dict(json.data, source_label)


func load_from_dict(raw: Dictionary, source_label: String = "<dict>") -> bool:
	_clear()
	var fmt: String = String(raw.get("format", ""))
	if fmt != "skein.export":
		load_error = "Invalid Skein export format '%s' in %s (expected 'skein.export')." % [fmt, source_label]
		return false
	var ver: int = int(raw.get("version", 0))
	if ver < 1 or ver > SkeinWorld.EXPORT_VERSION:
		load_error = "Unsupported Skein export version %d in %s (supported: 1..%d)." % [ver, source_label, SkeinWorld.EXPORT_VERSION]
		return false
	for req_key: String in ["templates", "entities", "state", "flows"]:
		if not (raw.get(req_key, null) is Dictionary):
			load_error = "Skein export %s missing required object '%s'." % [source_label, req_key]
			return false

	var state_dict: Dictionary = raw["state"]
	var time_v: Variant = state_dict.get("time", null)
	if not (time_v is Dictionary) or not (time_v.get("phases", null) is Array):
		load_error = "Skein export %s has invalid state.time definition." % source_label
		return false

	var flows_dict: Dictionary = raw["flows"]
	for fid_v: Variant in flows_dict.keys():
		var f_v: Variant = flows_dict[fid_v]
		if not (f_v is Dictionary) or not (f_v.get("nodes", null) is Dictionary) or not (f_v.get("start", null) is Array):
			load_error = "Skein export %s has malformed flow '%s'." % [source_label, str(fid_v)]
			return false
		var nodes_dict: Dictionary = f_v["nodes"]
		for nid_v: Variant in nodes_dict.keys():
			if not (nodes_dict[nid_v] is Dictionary):
				load_error = "Skein export %s has malformed node '%s' in flow '%s'." % [source_label, str(nid_v), str(fid_v)]
				return false

	data = raw
	_index()
	is_loaded = true
	return true


func resolve_flow_id(flow_id_or_name: String) -> String:
	if not is_loaded or flow_id_or_name.is_empty():
		return ""
	var flows: Dictionary = data.get("flows", {})
	if flows.has(flow_id_or_name):
		return flow_id_or_name
	if _flows_by_name.has(flow_id_or_name):
		return String(_flows_by_name[flow_id_or_name])
	var sec: Variant = _sections_by_name.get(flow_id_or_name, null)
	if sec is Dictionary:
		return String(sec.get("flow_id", ""))
	return ""


func resolve_section(section_name: String) -> Dictionary:
	if not is_loaded or section_name.is_empty():
		return {}
	var flows: Dictionary = data.get("flows", {})
	if flows.has(section_name) or _flows_by_name.has(section_name):
		return {}
	var sec: Variant = _sections_by_name.get(section_name, null)
	return sec if sec is Dictionary else {}


func get_all_sections() -> Dictionary:
	return _sections_by_name


func has_flow(flow_id_or_name: String) -> bool:
	return not resolve_flow_id(flow_id_or_name).is_empty()


func get_character(tech_name: String) -> Dictionary:
	var c: Variant = _characters_by_name.get(tech_name, null)
	return c if c is Dictionary else {}


func get_quest_entity(quest_id: String) -> Dictionary:
	var q: Variant = _quests_by_id.get(quest_id, null)
	return q if q is Dictionary else {}


func get_item_entity(item_id: String) -> Dictionary:
	var it: Variant = _items_by_id.get(item_id, null)
	return it if it is Dictionary else {}


func get_buildable_entity(buildable_id: String) -> Dictionary:
	var b: Variant = _buildables_by_id.get(buildable_id, null)
	return b if b is Dictionary else {}


func get_tip_entity(tip_id: String) -> Dictionary:
	var t: Variant = _tips_by_id.get(tip_id, null)
	return t if t is Dictionary else {}


func get_journal_entity(entry_id: String) -> Dictionary:
	var j: Variant = _journal_by_id.get(entry_id, null)
	return j if j is Dictionary else {}


func get_all_journal_entities() -> Dictionary:
	return _journal_by_id


func get_calendar_event_entity(event_id: String) -> Dictionary:
	var ev: Variant = _calendar_events_by_id.get(event_id, null)
	return ev if ev is Dictionary else {}


func get_all_calendar_event_entities() -> Dictionary:
	return _calendar_events_by_id


func get_all_ui_strings() -> Dictionary:
	return _ui_strings


func get_all_tips() -> Dictionary:
	return _tips_by_id


func _clear() -> void:
	data = {}
	is_loaded = false
	load_error = ""
	_flows_by_name.clear()
	_sections_by_name.clear()
	_characters_by_name.clear()
	_quests_by_id.clear()
	_items_by_id.clear()
	_buildables_by_id.clear()
	_tips_by_id.clear()
	_journal_by_id.clear()
	_calendar_events_by_id.clear()
	_ui_strings.clear()


func _index() -> void:
	var flows: Dictionary = data.get("flows", {})
	for fid_v: Variant in flows.keys():
		var fid: String = String(fid_v)
		var f_v: Variant = flows[fid]
		if not (f_v is Dictionary):
			continue
		var fname: String = String(f_v.get("name", ""))
		if not fname.is_empty():
			if _flows_by_name.has(fname):
				push_warning("SkeinDatabase: Duplicate flow name '%s' (%s vs %s)." % [fname, _flows_by_name[fname], fid])
			else:
				_flows_by_name[fname] = fid

		var nodes_v: Variant = f_v.get("nodes", null)
		if nodes_v is Dictionary:
			var nodes_dict: Dictionary = nodes_v
			for nid_v: Variant in nodes_dict.keys():
				var node_v: Variant = nodes_dict[nid_v]
				if not (node_v is Dictionary):
					continue
				var tag: String = String(node_v.get("tag", ""))
				if tag.begins_with(SECTION_TAG_PREFIX):
					var sec_name: String = tag.substr(SECTION_TAG_PREFIX.length())
					if not sec_name.is_empty():
						if _sections_by_name.has(sec_name):
							push_warning(
								"SkeinDatabase: Duplicate section '%s' (%s vs %s)."
								% [sec_name, _sections_by_name[sec_name]["node_id"], str(nid_v)]
							)
						else:
							_sections_by_name[sec_name] = {
								"flow_id": fid,
								"node_id": String(nid_v),
							}

	var entities: Dictionary = data.get("entities", {})
	for tech_v: Variant in entities.keys():
		var tech: String = String(tech_v)
		var ent_v: Variant = entities[tech]
		if not (ent_v is Dictionary):
			continue
		var ent: Dictionary = ent_v
		var tmpl: String = String(ent.get("template", ""))
		var vals: Dictionary = ent.get("values", {}) if ent.get("values", null) is Dictionary else {}
		match tmpl:
			"Character":
				_characters_by_name[tech] = ent
			"Quest":
				var qid: String = String(vals.get("quest_id", ""))
				if not qid.is_empty():
					_quests_by_id[qid] = ent
			"Item":
				var iid: String = String(vals.get("item_id", ""))
				if not iid.is_empty():
					_items_by_id[iid] = ent
			"Buildable":
				var bid: String = String(vals.get("buildable_id", ""))
				if not bid.is_empty():
					_buildables_by_id[bid] = ent
			"Tip":
				var tid: String = String(vals.get("tip_id", ""))
				if not tid.is_empty():
					_tips_by_id[tid] = ent
			"JournalEntry":
				var jeid: String = String(vals.get("entry_id", ""))
				if not jeid.is_empty():
					_journal_by_id[jeid] = ent
			"CalendarEvent":
				var ceid: String = String(vals.get("event_id", ""))
				if not ceid.is_empty():
					_calendar_events_by_id[ceid] = ent
			"UIString":
				var ukey: String = String(vals.get("key", tech))
				var utext: Variant = vals.get("text", null)
				if not ukey.is_empty() and utext != null:
					_ui_strings[ukey] = String(utext)
