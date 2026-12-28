extends GutTest

## Conformance & unit tests for the pure-GDScript Skein v5 runtime (`SkeinWorld` + `SkeinStory`).
## Runs the exact `trace()` harness from Skein's `runtimes/conformance/generate.ts`
## against all 13 vendored official conformance fixtures.

const FIXTURE_DIR: String = "res://test/fixtures/skein_conformance/"
const FIXTURES: Array[String] = [
	"lighthouse",
	"synthetic-1",
	"synthetic-2",
	"synthetic-3",
	"synthetic-4",
	"synthetic-5",
	"synthetic-6",
	"synthetic-7",
	"synthetic-8",
	"synthetic-9",
	"synthetic-10",
	"synthetic-11",
	"synthetic-12",
]


static func _js_json(v: Variant) -> String:
	if v == null:
		return "null"
	var t: int = typeof(v)
	if t == TYPE_BOOL:
		return "true" if bool(v) else "false"
	if t == TYPE_INT:
		return str(int(v))
	if t == TYPE_FLOAT:
		var f: float = float(v)
		if is_nan(f) or is_inf(f):
			return "null"
		if f == 0.0:
			return "0"
		if f == floor(f) and absf(f) <= 9007199254740992.0:
			return str(int(f))
		var mag: int = int(floor(log(absf(f)) / log(10.0)))
		for sig: int in [15, 16, 17]:
			var decs: int = maxi(0, sig - mag - 1)
			var s: String = String.num(f, decs)
			if s.to_float() == f:
				return s
		return String.num(f, maxi(0, 17 - mag - 1))
	if t == TYPE_STRING:
		return JSON.stringify(String(v))
	if t == TYPE_ARRAY:
		var parts: PackedStringArray = []
		for item: Variant in v:
			parts.append(_js_json(item))
		return "[%s]" % ",".join(parts)
	if t == TYPE_DICTIONARY:
		var dict: Dictionary = v
		var parts: PackedStringArray = []
		for k: Variant in dict.keys():
			parts.append("%s:%s" % [JSON.stringify(String(k)), _js_json(dict[k])])
		return "{%s}" % ",".join(parts)
	return JSON.stringify(v)


static func _collect_walk(v: Variant, conds: Array, stmts: Array) -> void:
	if v is Array:
		for item: Variant in v:
			_collect_walk(item, conds, stmts)
		return
	if not (v is Dictionary):
		return
	var o: Dictionary = v
	if o.has("expr") and o["expr"] is Dictionary:
		conds.append(o["expr"])
	if o.has("do") and o["do"] is Array:
		for s: Variant in o["do"]:
			stmts.append(s)
	var keys: Array[String] = []
	for k: Variant in o.keys():
		keys.append(String(k))
	keys.sort()
	for k: String in keys:
		_collect_walk(o[k], conds, stmts)


static func _beat_line(b: Dictionary) -> String:
	var kind: String = String(b.get("kind", ""))
	if kind == "end":
		var node: Variant = b.get("node", null)
		var nid: String = String(node.get("id", "-")) if node is Dictionary else "-"
		return "END %s" % nid
	var choices_parts: PackedStringArray = []
	var choices_arr: Array = b.get("choices", [])
	for c_v: Variant in choices_arr:
		var c: Dictionary = c_v
		var lid: Variant = c.get("lineId", null)
		var lid_str: String = String(lid) if lid != null else "-"
		choices_parts.append("%d:%s:%s#%s" % [int(c["index"]), String(c["node"]), String(c["text"]), lid_str])
	var choices_str: String = " | ".join(choices_parts)
	var bnode: Dictionary = b["node"]
	if kind == "line":
		var spk: Variant = b.get("speaker", null)
		var spk_str: String = String(spk) if spk != null else "-"
		var lid: Variant = b.get("lineId", null)
		var lid_str: String = String(lid) if lid != null else "-"
		return "LINE %s %s %s #%s [%s]" % [String(bnode["id"]), spk_str, _js_json(String(b["text"])), lid_str, choices_str]
	return "CHOICE %s [%s]" % [String(bnode["id"]), choices_str]


static func _trace_export(file: Dictionary) -> String:
	var lines: PackedStringArray = []
	var conds: Array = []
	var stmts: Array = []
	_collect_walk(file, conds, stmts)

	var entities: Dictionary = file.get("entities", {})
	var ent_names: Array[String] = []
	for k: Variant in entities.keys():
		ent_names.append(String(k))
	ent_names.sort()

	var selves: Array = [null]
	for n: String in ent_names:
		selves.append(n)

	# 0. Tags, portraits, images
	for name: String in ent_names:
		var ent: Dictionary = entities[name]
		var tags: Variant = ent.get("tags", null)
		if tags is Array and not tags.is_empty():
			var tparts: PackedStringArray = []
			for tv: Variant in tags:
				tparts.append(String(tv))
			lines.append("TAGS %s %s" % [name, ",".join(tparts)])
		var portrait: Variant = ent.get("portrait", null)
		if portrait != null and not String(portrait).is_empty():
			lines.append("PORTRAIT %s %s" % [name, String(portrait)])
		var images: Variant = ent.get("images", null)
		if images is Array:
			for i: int in range(images.size()):
				var im: Dictionary = images[i]
				lines.append("IMAGE %s %d %s %s" % [name, i, String(im["file"]), String(im["name"])])

	# 1. Statement sweep
	var w1: SkeinWorld = SkeinWorld.new(file)
	for i: int in range(stmts.size()):
		var self_name: Variant = selves[i % selves.size()]
		w1.execute(stmts[i], self_name)
		var vals: PackedStringArray = []
		for j: int in range(conds.size()):
			vals.append(_js_json(w1.evaluate(conds[j], selves[j % selves.size()])))
		var p_str: String = String(w1.get_phase()) if w1.get_phase() != null else "-"
		lines.append("S%d day=%d phase=%s s=%d %s" % [i, w1.day, p_str, w1.seconds, ",".join(vals)])
	lines.append("SAVE %s" % _js_json(w1.save()))
	for l: String in w1.log:
		lines.append("LOG %s" % l)

	# 2. Playthroughs
	var flows: Dictionary = file.get("flows", {})
	for flow_id_v: Variant in flows.keys():
		var flow_id: String = String(flow_id_v)
		for seed_idx: int in range(6):
			var seed_val: Variant = null if seed_idx == 0 else ((seed_idx * 2654435761) & 0xFFFFFFFF)
			var world: SkeinWorld = SkeinWorld.new(file, null, seed_val)
			lines.append("FLOW %s seed=%d" % [flow_id, seed_idx])
			var story: SkeinStory = SkeinStory.new(world, flow_id)
			var beat: Dictionary = story.start()
			var errored: bool = false
			for step: int in range(40):
				if String(beat.get("kind", "")) == "error":
					lines.append("ERROR %s" % String(beat.get("message", "")))
					errored = true
					break
				var playing_str: String = String(world.playing) if world.playing != null else "-"
				var phase_str: String = String(world.get_phase()) if world.get_phase() != null else "-"
				var clk: Dictionary = world.get_clock()
				lines.append("%s playing=%s flow=%s depth=%d t=%d/%s/%d/%d:%d" % [
					_beat_line(beat), playing_str, String(story.flow["id"]), story.calls.size(),
					world.day, phase_str, world.seconds, int(clk["hour"]), int(clk["minute"])
				])
				if String(beat.get("kind", "")) == "end":
					break
				if (step + seed_idx) % 3 == 0:
					world.advance(1 + (seed_idx % 2))
				var choices_arr: Array = beat.get("choices", [])
				var n: int = choices_arr.size()
				beat = story.choose(0 if n == 0 else (step * 31 + seed_idx * 17) % n)
			if not errored and String(beat.get("kind", "")) == "error":
				lines.append("ERROR %s" % String(beat.get("message", "")))
			lines.append("SAVE %s" % _js_json(world.save()))

	# 3. Save/restore round trip
	var wa: SkeinWorld = SkeinWorld.new(file)
	var limit: int = mini(20, stmts.size())
	for i: int in range(limit):
		wa.execute(stmts[i])
	var saved_json: String = _js_json(wa.save())
	var parser: JSON = JSON.new()
	assert(parser.parse(saved_json) == OK)
	var wb: SkeinWorld = SkeinWorld.new(file, parser.data)
	var same: String = "true" if _js_json(wb.save()) == saved_json else "false"
	var cvals: PackedStringArray = []
	for c: Variant in conds:
		cvals.append(_js_json(wb.evaluate(c)))
	lines.append("RESTORE %s %s" % [same, ",".join(cvals)])

	# 4. Clock edge cases
	for back: int in [0, 1]:
		var wc: SkeinWorld = SkeinWorld.new(file)
		wc.pass_minutes(float(wc.phase_seconds(wc.phase_index) - wc.seconds) / 60.0 - float(back))
		var clk1: Dictionary = wc.get_clock()
		var p1: String = String(wc.get_phase()) if wc.get_phase() != null else "-"
		lines.append("EDGE%d %d %s %d %d:%d" % [back, wc.day, p1, wc.seconds, int(clk1["hour"]), int(clk1["minute"])])
		wc.pass_minutes(3.0 * 1440.0 + 17.5)
		var clk2: Dictionary = wc.get_clock()
		var p2: String = String(wc.get_phase()) if wc.get_phase() != null else "-"
		lines.append("DAYS%d %d %s %d %d:%d" % [back, wc.day, p2, wc.seconds, int(clk2["hour"]), int(clk2["minute"])])

	return "\n".join(lines) + "\n"


func _assert_conformance_fixture(name: String) -> void:
	var game_path: String = FIXTURE_DIR + name + ".game.json"
	var trace_path: String = FIXTURE_DIR + name + ".trace.txt"
	assert_true(FileAccess.file_exists(game_path), "Missing fixture: %s" % game_path)
	assert_true(FileAccess.file_exists(trace_path), "Missing trace: %s" % trace_path)

	var game_file: FileAccess = FileAccess.open(game_path, FileAccess.READ)
	var json: JSON = JSON.new()
	assert_eq(json.parse(game_file.get_as_text()), OK, "Fixture JSON parse failed: %s" % name)
	game_file.close()

	var trace_file: FileAccess = FileAccess.open(trace_path, FileAccess.READ)
	var expected: String = trace_file.get_as_text().replace("\r\n", "\n")
	trace_file.close()

	var actual: String = _trace_export(json.data)
	if actual != expected:
		var exp_lines: PackedStringArray = expected.split("\n")
		var act_lines: PackedStringArray = actual.split("\n")
		var max_i: int = mini(exp_lines.size(), act_lines.size())
		for i: int in range(max_i):
			if exp_lines[i] != act_lines[i]:
				fail_test("Fixture %s diverged at line %d:\n  EXP: %s\n  ACT: %s" % [name, i + 1, exp_lines[i], act_lines[i]])
				return
		fail_test("Fixture %s line count mismatch: exp=%d act=%d" % [name, exp_lines.size(), act_lines.size()])
		return
	pass_test("Fixture %s matched trace byte-for-byte." % name)


func test_conformance_all_13_fixtures() -> void:
	for fixture_name: String in FIXTURES:
		_assert_conformance_fixture(fixture_name)


func test_godot48_numeric_and_coercion_edges() -> void:
	assert_eq(SkeinWorld.js_round(-1.5), -1, "JS Math.round(-1.5) == -1")
	assert_eq(SkeinWorld.js_round(-2.5), -2, "JS Math.round(-2.5) == -2")
	assert_eq(SkeinWorld.js_round(1.5), 2, "JS Math.round(1.5) == 2")
	assert_eq(SkeinWorld.to_num("0x1f"), 31.0, "Hex string coercion")
	assert_eq(SkeinWorld.to_num(" 4 "), 4.0, "Trimmed numeric string coercion")
	assert_eq(SkeinWorld.to_num("abc"), 0.0, "Non-numeric string -> 0")
	assert_false(SkeinWorld.strict_eq(true, 1), "true !== 1")
	assert_true(SkeinWorld.strict_eq(1, 1.0), "1 === 1.0")

	var minimal: Dictionary = {
		"format": "skein.export",
		"version": 5,
		"templates": {},
		"entities": {},
		"state": {
			"variables": {},
			"relationships": {},
			"time": {"phases": ["Day"], "labels": ["Day"], "start": {"day": 1, "phase": "Day"}},
			"rules": [],
		},
		"flows": {},
	}
	var w: SkeinWorld = SkeinWorld.new(minimal)
	assert_eq(w.evaluate({"op": "/", "a": {"lit": 7}, "b": {"lit": 2}}), 3.5, "7 / 2 == 3.5 (float division)")
	assert_eq(w.evaluate({"op": "/", "a": {"lit": 7}, "b": {"lit": 0}}), 0, "7 / 0 == 0 (guarded)")
	assert_eq(w.evaluate({"op": "/", "a": {"lit": 7.0}, "b": {"lit": 0.0}}), 0, "7.0 / 0.0 == 0 (guarded)")


func test_database_rejects_malformed_and_future_versions() -> void:
	var db: SkeinDatabase = SkeinDatabase.new()
	assert_false(db.load_from_file("res://does_not_exist.game.json"))
	assert_false(db.is_loaded)
	assert_false(db.load_from_json_string("{bad json"))
	assert_false(db.load_from_dict({"format": "wrong", "version": 5}))
	assert_false(db.load_from_dict({"format": "skein.export", "version": 99, "templates": {}, "entities": {}, "state": {}, "flows": {}}))
	assert_false(db.load_from_dict({"format": "skein.export", "version": 5, "templates": {}}))
