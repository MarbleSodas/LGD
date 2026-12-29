class_name SkeinWorld
extends RefCounted

## Pure-GDScript port of Skein's reference runtime (`SkeinWorld` from
## `src/shared/export/runtime.ts`), supporting `skein.export` up to v5.

const EXPORT_VERSION: int = 5
const DEFAULT_SEED: int = 0x5EED

var data: Dictionary = {}
var changes: Dictionary = {}
var day: int = 1
var phase_index: int = 0
var seconds: int = 0
var log: Array[String] = []
var playing: Variant = null
var rng: int = DEFAULT_SEED
var last_error: String = ""


static func to_seconds(minutes: float) -> int:
	return floori(minutes * 60.0 + 0.5)


static func js_round(value: float) -> int:
	return floori(value + 0.5)


static func _imul32(a: int, b: int) -> int:
	var ua: int = a & 0xFFFFFFFF
	var ub: int = b & 0xFFFFFFFF
	var al: int = ua & 0xFFFF
	var ah: int = (ua >> 16) & 0xFFFF
	var bl: int = ub & 0xFFFF
	var bh: int = (ub >> 16) & 0xFFFF
	return (al * bl + (((ah * bl + al * bh) & 0xFFFF) << 16)) & 0xFFFFFFFF


static func is_number(v: Variant) -> bool:
	var t: int = typeof(v)
	return t == TYPE_INT or t == TYPE_FLOAT


static func to_num(v: Variant) -> float:
	if v == null:
		return 0.0
	var t: int = typeof(v)
	if t == TYPE_INT:
		return float(v)
	if t == TYPE_FLOAT:
		var f: float = float(v)
		return 0.0 if is_nan(f) else f
	if t == TYPE_BOOL:
		return 1.0 if bool(v) else 0.0
	if t == TYPE_STRING:
		var s: String = String(v).strip_edges()
		if s.is_empty():
			return 0.0
		if s.begins_with("0x") or s.begins_with("0X"):
			var hex_body: String = s.substr(2)
			if not hex_body.is_empty() and hex_body.is_valid_hex_number(false):
				return float(s.hex_to_int())
			return 0.0
		if s.is_valid_float():
			return s.to_float()
		return 0.0
	return 0.0


static func to_bool(v: Variant) -> bool:
	if v == null:
		return false
	var t: int = typeof(v)
	if t == TYPE_BOOL:
		return bool(v)
	if t == TYPE_INT:
		return int(v) != 0
	if t == TYPE_FLOAT:
		var f: float = float(v)
		return f != 0.0 and not is_nan(f)
	if t == TYPE_STRING:
		return not String(v).is_empty()
	return true


static func strict_eq(a: Variant, b: Variant) -> bool:
	if a == null and b == null:
		return true
	if a == null or b == null:
		return false
	if is_number(a) and is_number(b):
		var fa: float = float(a)
		var fb: float = float(b)
		if is_nan(fa) or is_nan(fb):
			return false
		return fa == fb
	var ta: int = typeof(a)
	var tb: int = typeof(b)
	if ta != tb:
		return false
	return a == b


static func canonical_number(v: Variant) -> Variant:
	if typeof(v) == TYPE_FLOAT:
		var f: float = float(v)
		if is_nan(f) or is_inf(f):
			return f
		if f == 0.0:
			return 0
		if f == floor(f) and absf(f) <= 9007199254740992.0:
			return int(f)
	return v


static func state_key(p: Dictionary) -> String:
	var kind: String = String(p.get("get", ""))
	match kind:
		"var":
			return "var:%s" % String(p.get("var", ""))
		"prop":
			return "prop:%s.%s" % [String(p.get("entity", "")), String(p.get("prop", ""))]
		"rel":
			return "rel:%s:%s:%s" % [
				String(p.get("rel", "")),
				String(p.get("from", "")),
				String(p.get("to", ""))
			]
		"time":
			return "time:%s" % String(p.get("field", ""))
		"visit":
			return "visit:%s" % String(p.get("node", ""))
	return ""


func _init(export_data: Dictionary, saved: Variant = null, seed_override: Variant = null) -> void:
	data = export_data
	var ver: int = int(data.get("version", 0))
	if ver > EXPORT_VERSION:
		last_error = "This export is version %d, but this runtime reads version %d. Update the Skein runtime." % [ver, EXPORT_VERSION]
		return

	var time_data: Dictionary = _time_dict()
	var phases: Array = time_data.get("phases", [])
	var start_data: Dictionary = time_data.get("start", {})
	day = int(start_data.get("day", 1))
	var start_phase: Variant = start_data.get("phase", phases[0] if not phases.is_empty() else null)
	phase_index = maxi(0, phases.find(start_phase))
	var start_min: float = to_num(start_data.get("minute", 0.0))
	seconds = to_seconds(start_min)
	rng = (int(seed_override) if seed_override != null else DEFAULT_SEED) & 0xFFFFFFFF

	if saved is Dictionary:
		load_state(saved)


func load_state(saved: Dictionary) -> void:
	changes.clear()
	var saved_changes: Variant = saved.get("changes", {})
	if saved_changes is Dictionary:
		for k: Variant in saved_changes.keys():
			changes[String(k)] = saved_changes[k]
	var phases: Array = _phases()
	day = int(saved.get("day", day))
	var saved_phase: Variant = saved.get("phase", phases[0] if not phases.is_empty() else null)
	phase_index = maxi(0, phases.find(saved_phase))
	var saved_sec: Variant = saved.get("seconds", 0)
	seconds = int(saved_sec) if is_number(saved_sec) else 0
	var saved_rng: Variant = saved.get("rng", null)
	if is_number(saved_rng):
		rng = int(saved_rng) & 0xFFFFFFFF


func get_phase() -> Variant:
	var phases: Array = _phases()
	if phase_index >= 0 and phase_index < phases.size():
		return phases[phase_index]
	return null


func save() -> Dictionary:
	var sorted_keys: Array[String] = []
	for k: Variant in changes.keys():
		sorted_keys.append(String(k))
	sorted_keys.sort()
	var sorted_changes: Dictionary = {}
	for k: String in sorted_keys:
		sorted_changes[k] = canonical_number(changes[k])
	return {
		"changes": sorted_changes,
		"day": day,
		"phase": get_phase(),
		"seconds": seconds,
		"rng": rng,
	}


func phase_seconds(i: int) -> int:
	var t: Dictionary = _time_dict()
	var phases: Array = t.get("phases", [])
	var minutes_arr: Variant = t.get("minutes", null)
	var m: float
	if minutes_arr is Array and i >= 0 and i < minutes_arr.size() and minutes_arr[i] != null:
		m = to_num(minutes_arr[i])
	else:
		m = float(floori(1440.0 / float(maxi(1, phases.size()))))
	return maxi(1, to_seconds(m))


func get_clock() -> Dictionary:
	var t: Dictionary = _time_dict()
	var total: int = to_seconds(to_num(t.get("dayStart", 0.0))) + seconds
	for i: int in range(phase_index):
		total += phase_seconds(i)
	var m: int = floori(float(total) / 60.0) % 1440
	if m < 0:
		m += 1440
	return {
		"hour": floori(float(m) / 60.0),
		"minute": m % 60,
	}


func pass_minutes(minutes: float) -> void:
	var s: int = to_seconds(minutes)
	if s <= 0 or _phases().is_empty():
		return
	for _guard: int in range(100000):
		var left: int = phase_seconds(phase_index) - seconds
		if s < left:
			seconds += s
			return
		s -= left
		advance(1)


func next_random() -> int:
	rng = (rng + 0x6D2B79F5) & 0xFFFFFFFF
	var t: int = rng
	t = _imul32(t ^ ((t >> 15) & 0xFFFFFFFF), t | 1)
	t = (t ^ ((t + _imul32(t ^ ((t >> 7) & 0xFFFFFFFF), t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF
	return (t ^ ((t >> 14) & 0xFFFFFFFF)) & 0xFFFFFFFF


func _draw_chance(p: int) -> bool:
	return (next_random() % 100) < p


func _draw_roll(min_val: int, max_val: int) -> int:
	var span: int = max_val - min_val + 1
	if span <= 0:
		return min_val
	return min_val + (next_random() % span)


func _resolve_path(p: Dictionary, self_name: Variant) -> Dictionary:
	var kind: String = String(p.get("get", ""))
	if kind == "prop" and String(p.get("entity", "")) == "$self":
		var copy: Dictionary = p.duplicate()
		copy["entity"] = String(self_name) if self_name != null else "$self"
		return copy
	if kind == "rel":
		var from_val: String = String(p.get("from", ""))
		var to_val: String = String(p.get("to", ""))
		if from_val == "$self" or to_val == "$self":
			var copy: Dictionary = p.duplicate()
			copy["from"] = (String(self_name) if self_name != null else "$self") if from_val == "$self" else from_val
			copy["to"] = (String(self_name) if self_name != null else "$self") if to_val == "$self" else to_val
			return copy
	return p


func definition(p: Dictionary) -> Variant:
	var state_dict: Dictionary = data.get("state", {})
	var kind: String = String(p.get("get", ""))
	if kind == "var":
		var vars: Dictionary = state_dict.get("variables", {})
		return vars.get(String(p.get("var", "")), null)
	if kind == "rel":
		var rels: Dictionary = state_dict.get("relationships", {})
		return rels.get(String(p.get("rel", "")), null)
	if kind == "prop":
		var entities: Dictionary = data.get("entities", {})
		var ent: Variant = entities.get(String(p.get("entity", "")), null)
		if ent is Dictionary:
			var templates: Dictionary = data.get("templates", {})
			var tmpl: Variant = templates.get(String(ent.get("template", "")), null)
			if tmpl is Dictionary:
				var props: Dictionary = tmpl.get("properties", {})
				return props.get(String(p.get("prop", "")), null)
	return null


func read(path: Dictionary, self_name: Variant = null) -> Variant:
	var p: Dictionary = _resolve_path(path, self_name)
	var kind: String = String(p.get("get", ""))
	if kind == "time":
		var field: String = String(p.get("field", ""))
		if field == "day":
			return day
		if field == "phase":
			return get_phase()
		var clk: Dictionary = get_clock()
		if field == "hour":
			return clk["hour"]
		return clk["minute"]
	if kind == "visit":
		var vk: String = state_key(p)
		return int(changes.get(vk, 0))

	var k: String = state_key(p)
	if changes.has(k):
		return changes[k]

	var state_dict: Dictionary = data.get("state", {})
	match kind:
		"var":
			var vars: Dictionary = state_dict.get("variables", {})
			var vd: Variant = vars.get(String(p.get("var", "")), null)
			return vd.get("default", null) if vd is Dictionary else null
		"prop":
			var entities: Dictionary = data.get("entities", {})
			var ent: Variant = entities.get(String(p.get("entity", "")), null)
			if ent is Dictionary:
				var vals: Dictionary = ent.get("values", {})
				return vals.get(String(p.get("prop", "")), null)
			return null
		"rel":
			var rels: Dictionary = state_dict.get("relationships", {})
			var r: Variant = rels.get(String(p.get("rel", "")), null)
			if r is Dictionary:
				var rvals: Dictionary = r.get("values", {})
				var from_map: Variant = rvals.get(String(p.get("from", "")), null)
				var to_key: String = String(p.get("to", ""))
				if from_map is Dictionary and from_map.has(to_key):
					return from_map[to_key]
				return r.get("default", null)
			return null
	return null


func get_var(var_name: String) -> Variant:
	return read({"get": "var", "var": var_name})


func set_var(var_name: String, value: Variant) -> void:
	write({"get": "var", "var": var_name}, value)


func has_var_def(var_name: String) -> bool:
	var state_dict: Dictionary = data.get("state", {})
	var vars: Dictionary = state_dict.get("variables", {})
	return vars.has(var_name)


func count_visit(node_id: String) -> void:
	var k: String = "visit:%s" % node_id
	changes[k] = int(changes.get(k, 0)) + 1


func write(path: Dictionary, value: Variant, self_name: Variant = null) -> void:
	var p: Dictionary = _resolve_path(path, self_name)
	var kind: String = String(p.get("get", ""))
	if kind == "time" or kind == "visit":
		return
	var def: Variant = definition(p)
	var v: Variant = value
	if def is Dictionary and String(def.get("type", "")) == "number" and is_number(v):
		var fv: float = float(v)
		if bool(def.get("integer", false)):
			fv = float(js_round(fv))
		if def.has("min") and def["min"] != null:
			fv = maxf(to_num(def["min"]), fv)
		if def.has("max") and def["max"] != null:
			fv = minf(to_num(def["max"]), fv)
		v = canonical_number(fv)
	var k: String = state_key(p)
	changes[k] = canonical_number(v)


func evaluate(e: Dictionary, self_name: Variant = null) -> Variant:
	if e.has("lit"):
		return e["lit"]
	if e.has("get"):
		return read(e, self_name)
	if e.has("not"):
		return not to_bool(evaluate(e["not"], self_name))
	if e.has("neg"):
		var nv: float = -to_num(evaluate(e["neg"], self_name))
		return canonical_number(nv)
	if e.has("chance"):
		return _draw_chance(int(e["chance"]))
	if e.has("roll"):
		var bounds: Array = e["roll"]
		return _draw_roll(int(bounds[0]), int(bounds[1]))

	var op: String = String(e.get("op", ""))
	if op == "and":
		var ea_v: Variant = e.get("a", null)
		var eb_v: Variant = e.get("b", null)
		if not (ea_v is Dictionary) or not (eb_v is Dictionary):
			return false
		if not to_bool(evaluate(ea_v, self_name)):
			return false
		return to_bool(evaluate(eb_v, self_name))
	if op == "or":
		var ea_v: Variant = e.get("a", null)
		var eb_v: Variant = e.get("b", null)
		if not (ea_v is Dictionary) or not (eb_v is Dictionary):
			return false
		if to_bool(evaluate(ea_v, self_name)):
			return true
		return to_bool(evaluate(eb_v, self_name))

	var a_expr: Variant = e.get("a", null)
	var b_expr: Variant = e.get("b", null)
	if not (a_expr is Dictionary) or not (b_expr is Dictionary):
		return null
	var a: Variant = evaluate(a_expr, self_name)
	var b: Variant = evaluate(b_expr, self_name)
	return _eval_binary_op(op, a, b)


func _eval_binary_op(op: String, a: Variant, b: Variant) -> Variant:
	match op:
		"==":
			return strict_eq(a, b)
		"!=":
			return not strict_eq(a, b)
		"<":
			return to_num(a) < to_num(b)
		"<=":
			return to_num(a) <= to_num(b)
		">":
			return to_num(a) > to_num(b)
		">=":
			return to_num(a) >= to_num(b)
		"phase<":
			return _phase_index_of(a) < _phase_index_of(b)
		"phase<=":
			return _phase_index_of(a) <= _phase_index_of(b)
		"phase>":
			return _phase_index_of(a) > _phase_index_of(b)
		"phase>=":
			return _phase_index_of(a) >= _phase_index_of(b)
		"+":
			return canonical_number(to_num(a) + to_num(b))
		"-":
			return canonical_number(to_num(a) - to_num(b))
		"*":
			return canonical_number(to_num(a) * to_num(b))
		"/":
			var nb: float = to_num(b)
			if nb == 0.0:
				return 0
			return canonical_number(to_num(a) / nb)
	return null


func fill(text: String, vars: Variant = null) -> String:
	if not text.contains("{") and not text.contains("}"):
		return text
	var vars_dict: Dictionary = vars if vars is Dictionary else {}
	var parts: PackedStringArray = PackedStringArray()
	var i: int = 0
	var length: int = text.length()
	while i < length:
		var c: String = text[i]
		if (c == "{" or c == "}") and i + 1 < length and text[i + 1] == c:
			parts.append(c)
			i += 2
			continue
		if c == "{":
			var close_idx: int = text.find("}", i + 1)
			var open_idx: int = text.find("{", i + 1)
			if close_idx >= 0 and (open_idx < 0 or open_idx > close_idx):
				var source: String = text.substr(i + 1, close_idx - i - 1).strip_edges()
				var expr: Variant = vars_dict.get(source, null)
				if expr is Dictionary:
					parts.append(format_value(expr, evaluate(expr)))
				else:
					parts.append(text.substr(i, close_idx - i + 1))
				i = close_idx + 1
				continue
		parts.append(c)
		i += 1
	return "".join(parts)


func format_value(e: Dictionary, v: Variant) -> String:
	if v == null:
		return ""
	if typeof(v) == TYPE_BOOL:
		return "true" if bool(v) else "false"
	if is_number(v):
		var r: float = floor(float(v) * 100.0 + 0.5) / 100.0
		if r == 0.0:
			return "0"
		if r == floor(r):
			return str(int(r))
		var s: String = "%.2f" % r
		while s.ends_with("0"):
			s = s.substr(0, s.length() - 1)
		return s
	var sv: String = str(v)
	if e.has("get"):
		if String(e.get("get", "")) == "time" and String(e.get("field", "")) == "phase":
			var t: Dictionary = _time_dict()
			var phases: Array = t.get("phases", [])
			var labels: Array = t.get("labels", [])
			var idx: int = phases.find(sv)
			if idx >= 0 and idx < labels.size() and labels[idx] != null:
				return String(labels[idx])
			return sv
		var def: Variant = definition(e)
		if def is Dictionary:
			var dtype: String = String(def.get("type", ""))
			if dtype == "enum":
				var opts: Array = def.get("options", [])
				var lbls: Array = def.get("labels", [])
				var idx: int = opts.find(sv)
				if idx >= 0 and idx < lbls.size() and lbls[idx] != null:
					return String(lbls[idx])
				return sv
			if dtype == "entity":
				var entities: Dictionary = data.get("entities", {})
				var ent: Variant = entities.get(sv, null)
				if ent is Dictionary and ent.has("name"):
					return String(ent["name"])
				return sv
	return sv


func check(c: Variant, self_name: Variant = null) -> bool:
	if c == null or not (c is Dictionary):
		return true
	var expr: Variant = c.get("expr", null)
	if expr == null or not (expr is Dictionary):
		return true
	return to_bool(evaluate(expr, self_name))


func run(effects: Variant, self_name: Variant = null) -> void:
	if effects == null or not (effects is Dictionary):
		return
	var stmts: Variant = effects.get("do", null)
	if not (stmts is Array):
		return
	for s: Variant in stmts:
		if s is Dictionary:
			execute(s, self_name)


func execute(s: Dictionary, self_name: Variant = null) -> void:
	if s.has("advance"):
		advance(int(s["advance"]))
		return
	if s.has("advanceTo"):
		advance_to(String(s["advanceTo"]), bool(s.get("stay", false)))
		return
	if s.has("pass"):
		pass_minutes(to_num(s["pass"]))
		return
	var target_v: Variant = s.get("set", null)
	var val_expr_v: Variant = s.get("value", null)
	if not (target_v is Dictionary) or not (val_expr_v is Dictionary):
		return
	var target: Dictionary = target_v
	var value: Variant = evaluate(val_expr_v, self_name)
	var op: String = String(s.get("op", "="))
	if op == "=":
		write(target, value, self_name)
		return
	var cur: float = to_num(read(target, self_name))
	var delta: float = to_num(value)
	var next_val: float = cur + delta if op == "+=" else cur - delta
	write(target, canonical_number(next_val), self_name)


func advance(count: int = 1) -> void:
	var phases: Array = _phases()
	if phases.is_empty():
		return
	for _i: int in range(count):
		phase_index = (phase_index + 1) % phases.size()
		seconds = 0
		var new_day: bool = phase_index == 0
		if new_day:
			day += 1
		log.append("Time → Day %d, %s" % [day, str(get_phase())])
		if new_day:
			_run_rules("day")
		_run_rules("phase")


func advance_to(phase_name: String, stay: bool = false) -> void:
	var phases: Array = _phases()
	var target: int = phases.find(phase_name)
	if target < 0:
		return
	if target == phase_index and stay:
		return
	var steps: int = ((target - phase_index + phases.size() - 1) % phases.size()) + 1
	advance(steps)


func _run_rules(trigger: String) -> void:
	var state_dict: Dictionary = data.get("state", {})
	var rules: Array = state_dict.get("rules", [])
	var entities: Dictionary = data.get("entities", {})
	for rule_v: Variant in rules:
		if not (rule_v is Dictionary):
			continue
		var rule: Dictionary = rule_v
		if String(rule.get("trigger", "")) != trigger:
			continue
		var rule_flow: Variant = rule.get("flow", null)
		if rule_flow != null and String(rule_flow) != "" and rule_flow != playing:
			continue
		if trigger == "phase":
			var rule_phase: Variant = rule.get("phase", null)
			if rule_phase != null and String(rule_phase) != "" and rule_phase != get_phase():
				continue
		var for_each: Variant = rule.get("forEach", null)
		var selves: Array = []
		if for_each != null and String(for_each) != "":
			var tmpl_name: String = String(for_each)
			var matching: Array[String] = []
			for ename_v: Variant in entities.keys():
				var ename: String = String(ename_v)
				var ent: Dictionary = entities[ename]
				if String(ent.get("template", "")) == tmpl_name:
					matching.append(ename)
			matching.sort_custom(func(a: String, b: String) -> bool:
				return String(entities[a].get("id", "")) < String(entities[b].get("id", ""))
			)
			for m: String in matching:
				selves.append(m)
		else:
			selves.append(null)

		for self_name: Variant in selves:
			if not check(rule.get("when", null), self_name):
				continue
			run(rule.get("effects", null), self_name)
			var suffix: String = (" for %s" % String(self_name)) if self_name != null else ""
			log.append("Rule “%s”%s" % [String(rule.get("name", "")), suffix])


func _time_dict() -> Dictionary:
	var state_dict: Dictionary = data.get("state", {})
	var t: Variant = state_dict.get("time", {})
	return t if t is Dictionary else {}


func _phases() -> Array:
	var p: Variant = _time_dict().get("phases", [])
	return p if p is Array else []


func _phase_index_of(v: Variant) -> int:
	return _phases().find("null" if v == null else str(v))
