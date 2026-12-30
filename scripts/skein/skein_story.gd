class_name SkeinStory
extends RefCounted

## Pure-GDScript port of Skein's reference `SkeinStory` stepper
## (`src/shared/export/runtime.ts`), supporting `skein.export` up to v5.

const MAX_AUTO_STEPS: int = 10000
const MAX_CALL_DEPTH: int = 100
const SECTION_TAG_PREFIX: String = "section:"

var world: SkeinWorld
var flow: Dictionary = {}
var current: Variant = null
var calls: Array[Dictionary] = []
var last_error: String = ""

var _pending: Array[Dictionary] = []
var _section_node_id: Variant = null


func _init(skein_world: SkeinWorld, flow_id_or_name: String) -> void:
	world = skein_world
	var flows_v: Variant = world.data.get("flows", {})
	if not (flows_v is Dictionary):
		last_error = "Export has no flows dictionary."
		return
	var flows: Dictionary = flows_v
	if flows.has(flow_id_or_name):
		var direct: Variant = flows[flow_id_or_name]
		if direct is Dictionary:
			flow = direct
			return
		last_error = "Flow “%s” is malformed." % flow_id_or_name
		return
	for f_v: Variant in flows.values():
		if f_v is Dictionary and String(f_v.get("name", "")) == flow_id_or_name:
			flow = f_v
			return
	var target_tag: String = SECTION_TAG_PREFIX + flow_id_or_name
	for f_v: Variant in flows.values():
		if not (f_v is Dictionary):
			continue
		var nodes_v: Variant = f_v.get("nodes", null)
		if not (nodes_v is Dictionary):
			continue
		var nodes_dict: Dictionary = nodes_v
		for nid_v: Variant in nodes_dict.keys():
			var n_v: Variant = nodes_dict[nid_v]
			if n_v is Dictionary and String(n_v.get("tag", "")) == target_tag:
				flow = f_v
				_section_node_id = String(nid_v)
				return
	last_error = "No flow “%s” in this export." % flow_id_or_name


func set_start_node_id(node_id: String) -> void:
	_section_node_id = node_id if not node_id.is_empty() else null


func start(node_id: Variant = null) -> Dictionary:
	if not last_error.is_empty():
		return _error_beat(last_error)
	world.playing = String(flow.get("id", ""))
	var target_id: Variant = node_id
	if target_id == null:
		target_id = _section_node_id if _section_node_id != null else _first_start()
	if target_id == null:
		return _end_beat(null)
	return _enter(String(target_id))


func choose(index: int = 0) -> Dictionary:
	if not last_error.is_empty():
		return _error_beat(last_error)
	if index < 0 or index >= _pending.size():
		var fin: Dictionary = _finish(current)
		if fin.has("beat"):
			return fin["beat"]
		return _enter(String(fin["next"]))
	var choice: Dictionary = _pending[index]
	world.playing = String(flow.get("id", ""))
	_take(choice)
	return _enter(String(choice["node"]))


func available(node_id: Variant) -> bool:
	if node_id == null:
		return false
	var nodes_v: Variant = flow.get("nodes", {})
	if not (nodes_v is Dictionary):
		return false
	var nodes: Dictionary = nodes_v
	var id_str: String = String(node_id)
	if not nodes.has(id_str):
		return false
	var node_v: Variant = nodes[id_str]
	if not (node_v is Dictionary):
		return false
	var node: Dictionary = node_v
	return world.check(node.get("requires", null))


func _first_start() -> Variant:
	var starts: Array = flow.get("start", [])
	for s: Variant in starts:
		if available(s):
			return String(s)
	return null


func _switch_to(flow_id: String) -> Variant:
	var flows: Dictionary = world.data.get("flows", {})
	if not flows.has(flow_id):
		return null
	flow = flows[flow_id]
	world.playing = String(flow.get("id", ""))
	return _first_start()


func _finish(node: Variant) -> Dictionary:
	var last: Variant = node
	while true:
		if calls.is_empty():
			return {"beat": _end_beat(last)}
		var frame: Dictionary = calls.pop_back()
		flow = frame["flow"]
		world.playing = String(flow.get("id", ""))
		var call_node: Dictionary = frame["node"]
		var next_arr: Array = call_node.get("next", [])
		for n: Variant in next_arr:
			if available(n):
				return {"next": String(n)}
		last = call_node
	return {"beat": _end_beat(last)}


func _take(choice: Dictionary) -> void:
	if not choice.has("choice") or current == null or not (current is Dictionary):
		return
	var cur_dict: Dictionary = current
	var node_choices: Variant = cur_dict.get("choices", null)
	if not (node_choices is Array):
		return
	var cid: String = String(choice["choice"])
	for opt_v: Variant in node_choices:
		if opt_v is Dictionary and String(opt_v.get("id", "")) == cid:
			if bool(opt_v.get("count", false)):
				world.count_visit(cid)
			return


func _choices(node: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var next_arr: Array = node.get("next", [])
	var node_choices: Variant = node.get("choices", null)
	for i: int in range(next_arr.size()):
		var target_id: String = String(next_arr[i])
		var opt: Variant = null
		if node_choices is Array and i < node_choices.size():
			opt = node_choices[i]
		if not available(target_id):
			continue
		if opt is Dictionary and not world.check(opt.get("requires", null)):
			continue
		var label_info: Dictionary
		if opt is Dictionary and opt.has("text") and opt["text"] != null and not String(opt["text"]).is_empty():
			label_info = {
				"text": world.fill(String(opt["text"]), opt.get("vars", null)),
				"lineId": opt.get("line", null),
			}
		else:
			label_info = _label(target_id)
		var entry: Dictionary = {
			"index": out.size(),
			"node": target_id,
			"text": label_info["text"],
			"lineId": label_info["lineId"],
		}
		if opt is Dictionary:
			entry["choice"] = String(opt.get("id", ""))
		out.append(entry)
	return out


func _label(node_id: String) -> Dictionary:
	var nodes: Dictionary = flow.get("nodes", {})
	var n: Dictionary = nodes.get(node_id, {})
	var ntype: String = String(n.get("type", ""))
	if ntype == "dialogue":
		var menu_text: Variant = n.get("menuText", null)
		if menu_text != null and not String(menu_text).is_empty():
			return {
				"text": world.fill(String(menu_text), n.get("vars", null)),
				"lineId": n.get("menuLine", null),
			}
		return {
			"text": world.fill(String(n.get("text", "")), n.get("vars", null)),
			"lineId": n.get("line", null),
		}
	if ntype == "hub":
		return {
			"text": String(n.get("label", "")),
			"lineId": n.get("line", null),
		}
	return {"text": "", "lineId": null}


func _end_beat(node: Variant) -> Dictionary:
	_pending.clear()
	if world.playing == String(flow.get("id", "")):
		world.playing = null
	return {"kind": "end", "node": node}


func _error_beat(msg: String) -> Dictionary:
	last_error = msg
	_pending.clear()
	return {"kind": "error", "message": msg}


func _enter(start_id: String) -> Dictionary:
	var id: Variant = start_id
	for _steps: int in range(MAX_AUTO_STEPS):
		if not available(id):
			var fin: Dictionary = _finish(current)
			if fin.has("beat"):
				return fin["beat"]
			id = fin["next"]
			continue

		var nodes: Dictionary = flow.get("nodes", {})
		var node: Dictionary = nodes[String(id)]
		current = node
		if bool(node.get("count", false)):
			world.count_visit(String(node.get("id", "")))
		var takes: Variant = node.get("takes", null)
		if takes != null and SkeinWorld.to_num(takes) > 0.0:
			world.pass_minutes(SkeinWorld.to_num(takes))
		world.run(node.get("effects", null))

		var ntype: String = String(node.get("type", ""))
		match ntype:
			"dialogue":
				_pending = _choices(node)
				return {
					"kind": "line",
					"node": node,
					"speaker": node.get("speaker", null),
					"text": world.fill(String(node.get("text", "")), node.get("vars", null)),
					"lineId": node.get("line", null),
					"choices": _pending.duplicate(true),
				}
			"condition":
				id = node.get("onTrue", null) if world.check(node.get("condition", null)) else node.get("onFalse", null)
			"instruction":
				world.run(node.get("instruction", null))
				id = _first_available(node.get("next", []))
			"hub":
				var options: Array[Dictionary] = _choices(node)
				if options.size() > 1 or (bool(node.get("ask", false)) and options.size() == 1):
					_pending = options
					return {
						"kind": "choice",
						"node": node,
						"choices": options.duplicate(true),
					}
				if not options.is_empty():
					_take(options[0])
					id = options[0]["node"]
				else:
					id = node.get("fallback", null)
			"jump":
				var jflow: Variant = node.get("jumpFlow", null)
				if jflow != null and not String(jflow).is_empty():
					id = _switch_to(String(jflow))
				else:
					id = node.get("jumpTo", null)
			"call":
				var cflow: Variant = node.get("flow", null)
				var flows: Dictionary = world.data.get("flows", {})
				if cflow != null and not String(cflow).is_empty() and flows.has(String(cflow)):
					if calls.size() >= MAX_CALL_DEPTH:
						return _error_beat("Call nodes nested %d deep: check for flows that call each other in a loop." % MAX_CALL_DEPTH)
					calls.append({"flow": flow, "node": node})
					id = _switch_to(String(cflow))
				elif cflow != null and not String(cflow).is_empty():
					var sec_nid: Variant = _find_section_node(flow, String(cflow))
					if sec_nid != null:
						if calls.size() >= MAX_CALL_DEPTH:
							return _error_beat("Call nodes nested %d deep: check for flows that call each other in a loop." % MAX_CALL_DEPTH)
						calls.append({"flow": flow, "node": node})
						id = String(sec_nid)
					else:
						id = _first_available(node.get("next", []))
				else:
					id = _first_available(node.get("next", []))
			_:
				id = null

		if id == null:
			var fin2: Dictionary = _finish(node)
			if fin2.has("beat"):
				return fin2["beat"]
			id = fin2["next"]

	return _error_beat("The flow ran 10,000 automatic steps without reaching a line: check for a loop of conditions, jumps or hubs.")


func _first_available(next_arr: Array) -> Variant:
	for n: Variant in next_arr:
		if available(n):
			return String(n)
	return null


func _find_section_node(target_flow: Dictionary, section_name: String) -> Variant:
	var nodes_v: Variant = target_flow.get("nodes", null)
	if not (nodes_v is Dictionary):
		return null
	var target_tag: String = SECTION_TAG_PREFIX + section_name
	var nodes_dict: Dictionary = nodes_v
	for nid_v: Variant in nodes_dict.keys():
		var n_v: Variant = nodes_dict[nid_v]
		if n_v is Dictionary and String(n_v.get("tag", "")) == target_tag:
			return String(nid_v)
	return null
