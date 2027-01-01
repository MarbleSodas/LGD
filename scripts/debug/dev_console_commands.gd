class_name DevConsoleCommands
extends RefCounted

## Command parser, executor, and tab-autocomplete engine for the in-game
## Developer Console.

const COMMAND_HELP: Dictionary = {
	"help": "help [command] - List all commands or show usage for a specific command.",
	"clear": "clear - Clear the console log output.",
	"status": "status - Print current time/date, player position, active quests, and dev toggles.",
	"give": "give <item_id|all> [count=1] - Grant item(s) to the player inventory.",
	"take": "take <item_id> [count=1] - Remove item(s) from the player inventory.",
	"clearinv": "clearinv - Empty all player inventory slots.",
	"slots": "slots <count> - Expand player inventory by <count> slots.",
	"items": "items [filter] - List all registered InventoryItem IDs.",
	"time": "time [unlock|pause|resume|toggle|scale <x>|set <h> [m]|add <N>[m|h|d]|day <N>|nextday|nextseason|milestone <name>]",
	"quest": "quest <list [filter]|unlock <id>|start <id>|complete <id>|arc1>",
	"flag": "flag <list [filter]|get <name>|set <name> [true|false]>",
	"unlock": "unlock <buildable_id|all> - Unlock a buildable or all buildables.",
	"buildables": "buildables [filter] - List all registered BuildableItem IDs.",
	"grow": "grow - Instantly mature all planted crops/trees in the world.",
	"spawn": "spawn <buildable_id> [dx=1] [dy=0] - Place a buildable near the player.",
	"tp": "tp <preset|x y> - Teleport player to tile (x, y) or preset (home, playground, stream, north, south, east, west).",
	"prog": "prog [set <key> <value>] - View or modify ProgressionManager state.",
	"herbarium": "herbarium <unlock|discover_all> - Unlock or complete Herbarium entries.",
	"map": "map reveal - Reveal all world map zones and fog chunks.",
	"freebuild": "freebuild [on|off] - Toggle free building placement (no material costs).",
	"instantgrow": "instantgrow [on|off] - Toggle instant growth for newly planted crops.",
	"speed": "speed <mult> - Set player movement speed multiplier (0.5 - 10.0).",
	"overlay": "overlay [on|off] - Toggle the world DebugOverlay (F3).",
	"save": "save - Immediately save the current world.",
}

const ARC1_QUEST_CHAIN: Array[String] = [
	"quest_getting_started",
	"quest_trees_and_acorns",
	"quest_shrooms_and_helpers",
	"quest_mushroom_cottage",
	"quest_the_processor",
]

const TP_PRESETS: Dictionary = {
	"home": Vector2i(10, 6),
	"playground": Vector2i(295, 0),
	"stream": Vector2i(-85, 6),
	"north": Vector2i(0, -180),
	"south": Vector2i(0, 180),
	"east": Vector2i(180, 0),
	"west": Vector2i(-180, 0),
}

const TIME_SUBCOMMANDS: Array[String] = [
	"unlock", "pause", "resume", "toggle", "scale", "set", "add", "day", "nextday", "nextseason", "milestone",
]
const QUEST_SUBCOMMANDS: Array[String] = ["list", "unlock", "start", "complete", "arc1"]
const FLAG_SUBCOMMANDS: Array[String] = ["list", "get", "set"]
const MILESTONES: Array[String] = ["tinkerer", "absence", "elias"]
const PROG_KEYS: Array[String] = [
	"seedbed_tier", "wish_amplifier_tier", "bob", "stuart", "mycelial",
	"spore_pouch", "auto_fertilize", "balloon", "elias_exp", "helper_speed",
]


func tokenize(raw_input: String) -> Array[String]:
	var tokens: Array[String] = []
	var current: String = ""
	var in_quotes: bool = false
	var i: int = 0
	var length: int = raw_input.length()

	while i < length:
		var ch: String = raw_input.substr(i, 1)
		if ch == "\"":
			in_quotes = not in_quotes
		elif (ch == " " or ch == "\t") and not in_quotes:
			if not current.is_empty():
				tokens.append(current)
				current = ""
		else:
			current += ch
		i += 1

	if not current.is_empty():
		tokens.append(current)
	return tokens


func execute(raw_input: String, dev_manager: Node) -> Dictionary:
	var tokens: Array[String] = tokenize(raw_input)
	if tokens.is_empty():
		return _ok([])

	var cmd: String = tokens[0].to_lower()
	var args: Array[String] = tokens.slice(1)
	var result: Dictionary = {}

	match cmd:
		"help", "?":
			result = _cmd_help(args)
		"clear", "cls":
			result = {"ok": true, "clear": true, "lines": []}
		"status":
			result = _cmd_status(dev_manager)
		"give":
			result = _cmd_give(args)
		"take":
			result = _cmd_take(args)
		"clearinv":
			result = _cmd_clearinv()
		"slots":
			result = _cmd_slots(args)
		"items":
			result = _cmd_items(args)
		"time":
			result = _cmd_time(args, dev_manager)
		"quest":
			result = _cmd_quest(args)
		"flag":
			result = _cmd_flag(args)
		"unlock":
			result = _cmd_unlock(args)
		"buildables":
			result = _cmd_buildables(args)
		"grow":
			result = _cmd_grow(dev_manager)
		"spawn":
			result = _cmd_spawn(args, dev_manager)
		"tp":
			result = _cmd_tp(args, dev_manager)
		"prog":
			result = _cmd_prog(args)
		"herbarium":
			result = _cmd_herbarium(args)
		"map":
			result = _cmd_map(args)
		"freebuild":
			result = _cmd_toggle_flag(args, dev_manager, "free_build", "Free Build")
		"instantgrow":
			result = _cmd_toggle_flag(args, dev_manager, "instant_grow", "Instant Plant Growth")
		"speed":
			result = _cmd_speed(args, dev_manager)
		"overlay":
			result = _cmd_overlay(args, dev_manager)
		"save":
			result = _cmd_save()
		_:
			result = _err("Unknown command '%s'. Type 'help' for a list of commands." % cmd)

	return result


func get_completions(raw_input: String) -> Array[String]:
	var ends_with_space: bool = raw_input.ends_with(" ")
	var tokens: Array[String] = tokenize(raw_input)

	if tokens.is_empty():
		return _sorted_command_names()

	if tokens.size() == 1 and not ends_with_space:
		return _filter_prefix(_sorted_command_names(), tokens[0].to_lower())

	var cmd: String = tokens[0].to_lower()
	var arg_index: int = tokens.size() - 1 if ends_with_space else tokens.size() - 2
	var prefix: String = "" if ends_with_space else tokens[tokens.size() - 1].to_lower()

	var candidates: Array[String] = _get_arg_candidates(cmd, tokens, arg_index)
	return _filter_prefix(candidates, prefix)


func _get_arg_candidates(cmd: String, tokens: Array[String], arg_index: int) -> Array[String]:
	match cmd:
		"help":
			return _sorted_command_names() if arg_index == 0 else []
		"give":
			if arg_index == 0:
				var list: Array[String] = ["all"]
				if Registries:
					list.append_array(Registries.get_all_item_ids())
				return list
		"take":
			if arg_index == 0 and Registries:
				return Registries.get_all_item_ids()
		"time":
			if arg_index == 0:
				return TIME_SUBCOMMANDS.duplicate()
			if arg_index == 1 and tokens.size() >= 2 and tokens[1].to_lower() == "milestone":
				return MILESTONES.duplicate()
		"quest":
			if arg_index == 0:
				return QUEST_SUBCOMMANDS.duplicate()
			if arg_index == 1 and tokens.size() >= 2:
				var sub: String = tokens[1].to_lower()
				if sub in ["unlock", "start", "complete"] and QuestManager:
					return QuestManager.get_all_quest_ids()
				if sub == "list":
					return ["all", "active", "completed", "locked"]
		"flag":
			if arg_index == 0:
				return FLAG_SUBCOMMANDS.duplicate()
			if arg_index == 1 and GameState:
				var keys: Array[String] = []
				for k in GameState.get_all_flags().keys():
					keys.append(str(k))
				keys.sort()
				return keys
		"unlock":
			if arg_index == 0:
				var list: Array[String] = ["all"]
				if Registries:
					list.append_array(Registries.get_all_buildable_ids())
				return list
		"spawn":
			if arg_index == 0 and Registries:
				return Registries.get_all_buildable_ids()
		"tp":
			if arg_index == 0:
				var presets: Array[String] = []
				for k in TP_PRESETS.keys():
					presets.append(str(k))
				presets.sort()
				return presets
		"prog":
			if arg_index == 0:
				return ["set"]
			if arg_index == 1:
				return PROG_KEYS.duplicate()
		"herbarium":
			if arg_index == 0:
				return ["unlock", "discover_all"]
		"map":
			if arg_index == 0:
				return ["reveal"]
		"freebuild", "instantgrow", "overlay":
			if arg_index == 0:
				return ["on", "off"]
	return []


# ------------------------------------------------------------------------------
# Command Implementations
# ------------------------------------------------------------------------------

func _cmd_help(args: Array[String]) -> Dictionary:
	if not args.is_empty():
		var target: String = args[0].to_lower()
		if COMMAND_HELP.has(target):
			return _ok([_line(COMMAND_HELP[target], "info")])
		return _err("No help entry for '%s'." % target)

	var lines: Array[Dictionary] = [
		_line("=== Developer Console Commands ===", "success"),
	]
	for key in _sorted_command_names():
		lines.append(_line("  " + COMMAND_HELP[key], "info"))
	return _ok(lines)


func _cmd_status(dev_manager: Node) -> Dictionary:
	var lines: Array[Dictionary] = []
	if TimeManager:
		var state_str: String = "Locked"
		if TimeManager.is_unlocked:
			state_str = "Paused" if TimeManager.is_time_paused else ("%.2fx" % TimeManager.time_scale)
		lines.append(_line(
			"Time: %s | %s (Day %d) [%s]" % [
				TimeManager.get_formatted_date(),
				TimeManager.get_formatted_time(),
				TimeManager.current_day,
				state_str,
			],
			"info"
		))
	if GameState:
		lines.append(_line(
			"World: %s (loaded=%s, flags=%d)" % [
				GameState.current_world_name if not GameState.current_world_name.is_empty() else "<none>",
				str(GameState.is_world_loaded),
				GameState.get_all_flags().size(),
			],
			"info"
		))
	var player: Node2D = _find_player(dev_manager)
	if player != null:
		var tile: Vector2i = Vector2i(
			int(floor(player.global_position.x / float(WorldBounds.TILE_SIZE))),
			int(floor(player.global_position.y / float(WorldBounds.TILE_SIZE)))
		)
		lines.append(_line("Player: pos=(%.0f, %.0f) tile=%s" % [player.global_position.x, player.global_position.y, str(tile)], "info"))
	if QuestManager:
		var active_ids: PackedStringArray = PackedStringArray()
		for q in QuestManager.get_active_quest_resources():
			active_ids.append(q.id)
		lines.append(_line(
			"Active Quests (%d): %s" % [active_ids.size(), ", ".join(active_ids) if not active_ids.is_empty() else "none"],
			"info"
		))
	lines.append(_line(
		"Toggles: freebuild=%s | instantgrow=%s | speed=%.2fx | overlay=%s" % [
			str(dev_manager.is_free_build_active()),
			str(dev_manager.is_instant_grow_active()),
			dev_manager.get_player_speed_multiplier(),
			str(dev_manager.is_debug_overlay_enabled()),
		],
		"info"
	))
	return _ok(lines)


func _cmd_give(args: Array[String]) -> Dictionary:
	if args.is_empty():
		return _err("Usage: give <item_id|all> [count=1]")
	if not Inventory or not Registries:
		return _err("Inventory or Registries autoload unavailable.")

	var target: String = args[0]
	var count: int = 1
	if args.size() >= 2:
		if not args[1].is_valid_int() or int(args[1]) <= 0:
			return _err("Count must be a positive integer.")
		count = int(args[1])

	if target.to_lower() == "all":
		var granted: int = 0
		for item_id in Registries.get_all_item_ids():
			var item: InventoryItem = Registries.get_item(item_id)
			if item and Inventory.add_item_quantity(item, count) > 0:
				granted += 1
		return _ok([_line("Granted %d item type(s) (x%d each; limited by inventory slots)." % [granted, count], "success")])

	var item: InventoryItem = Registries.get_item(target)
	if item == null:
		return _err("Unknown item '%s'. Use 'items' to list valid item IDs." % target)

	var added: int = Inventory.add_item_quantity(item, count)
	if added <= 0:
		return _err("Inventory is full; could not add '%s'." % target)
	if added < count:
		return _ok([_line("Added %d/%d '%s' (inventory full)." % [added, count, target], "warn")])
	return _ok([_line("Granted %s x%d." % [target, added], "success")])


func _cmd_take(args: Array[String]) -> Dictionary:
	if args.is_empty():
		return _err("Usage: take <item_id> [count=1]")
	if not Inventory:
		return _err("Inventory autoload unavailable.")

	var item_id: String = args[0]
	var count: int = 1
	if args.size() >= 2:
		if not args[1].is_valid_int() or int(args[1]) <= 0:
			return _err("Count must be a positive integer.")
		count = int(args[1])

	var have: int = Inventory.count_item(item_id)
	if have <= 0:
		return _err("No '%s' in inventory." % item_id)
	var to_take: int = mini(have, count)
	Inventory.consume_item(item_id, to_take)
	return _ok([_line("Removed %s x%d (remaining: %d)." % [item_id, to_take, Inventory.count_item(item_id)], "success")])


func _cmd_clearinv() -> Dictionary:
	if not Inventory:
		return _err("Inventory autoload unavailable.")
	var cleared: int = 0
	for i in range(Inventory.get_slot_count()):
		if Inventory.get_slot(i) != null:
			Inventory.clear_slot(i)
			cleared += 1
	return _ok([_line("Cleared %d inventory slot(s)." % cleared, "success")])


func _cmd_slots(args: Array[String]) -> Dictionary:
	if args.is_empty() or not args[0].is_valid_int() or int(args[0]) <= 0:
		return _err("Usage: slots <positive_count>")
	if not Inventory:
		return _err("Inventory autoload unavailable.")
	var add_count: int = int(args[0])
	Inventory.expand_slots(add_count)
	return _ok([_line("Expanded inventory by %d slots (total: %d)." % [add_count, Inventory.get_slot_count()], "success")])


func _cmd_items(args: Array[String]) -> Dictionary:
	if not Registries:
		return _err("Registries autoload unavailable.")
	var query: String = args[0].to_lower() if not args.is_empty() else ""
	var matched: PackedStringArray = PackedStringArray()
	for id in Registries.get_all_item_ids():
		if query.is_empty() or id.to_lower().contains(query):
			matched.append(id)
	if matched.is_empty():
		return _ok([_line("No items matched '%s'." % query, "warn")])
	return _ok([_line("Items (%d): %s" % [matched.size(), ", ".join(matched)], "info")])


func _cmd_time(args: Array[String], dev_manager: Node) -> Dictionary:
	if not TimeManager:
		return _err("TimeManager autoload unavailable.")
	if args.is_empty():
		var state: String = "Locked"
		if TimeManager.is_unlocked:
			state = "Paused" if TimeManager.is_time_paused else ("%.2fx" % TimeManager.time_scale)
		return _ok([_line(
			"%s · %s (Day %d) [%s]" % [
				TimeManager.get_formatted_date(),
				TimeManager.get_formatted_time(),
				TimeManager.current_day,
				state,
			],
			"info"
		)])

	var sub: String = args[0].to_lower()
	match sub:
		"unlock":
			TimeManager.unlock_time_system()
			dev_manager.dev_state_changed.emit()
			return _ok([_line("Time system unlocked (%s, %s)." % [TimeManager.get_formatted_date(), TimeManager.get_formatted_time()], "success")])
		"pause":
			TimeManager.is_time_paused = true
			dev_manager.dev_state_changed.emit()
			return _ok([_line("Time paused.", "success")])
		"resume":
			TimeManager.is_time_paused = false
			dev_manager.dev_state_changed.emit()
			return _ok([_line("Time resumed.", "success")])
		"toggle":
			TimeManager.is_time_paused = not TimeManager.is_time_paused
			dev_manager.dev_state_changed.emit()
			return _ok([_line("Time %s." % ("paused" if TimeManager.is_time_paused else "resumed"), "success")])
		"scale":
			if args.size() < 2 or not args[1].is_valid_float():
				return _err("Usage: time scale <multiplier>")
			var mult: float = clampf(float(args[1]), 0.0, 120.0)
			TimeManager.time_scale = mult
			dev_manager.dev_state_changed.emit()
			return _ok([_line("Time scale set to %.2fx." % mult, "success")])
		"set":
			if args.size() < 2 or not args[1].is_valid_int():
				return _err("Usage: time set <hour 6..17> [minute 0..59]")
			var hour: int = int(args[1])
			var minute: int = int(args[2]) if args.size() >= 3 and args[2].is_valid_int() else 0
			TimeManager.set_time_of_day(hour, minute)
			dev_manager.dev_state_changed.emit()
			return _ok([_line("Time set to %s." % TimeManager.get_formatted_time(), "success")])
		"add":
			return _cmd_time_add(args, dev_manager)
		"day":
			if args.size() < 2 or not args[1].is_valid_int() or int(args[1]) < 1:
				return _err("Usage: time day <day_number >= 1>")
			if not TimeManager.is_unlocked:
				TimeManager.unlock_time_system()
			TimeManager.set_day(int(args[1]))
			dev_manager.dev_state_changed.emit()
			return _ok([_line("Jumped to Day %d (%s)." % [TimeManager.current_day, TimeManager.get_formatted_date()], "success")])
		"nextday":
			if not TimeManager.is_unlocked:
				TimeManager.unlock_time_system()
			TimeManager.advance_to_next_day()
			dev_manager.dev_state_changed.emit()
			return _ok([_line("Advanced to Day %d (%s)." % [TimeManager.current_day, TimeManager.get_formatted_date()], "success")])
		"nextseason":
			if not TimeManager.is_unlocked:
				TimeManager.unlock_time_system()
			TimeManager.advance_to_next_season()
			dev_manager.dev_state_changed.emit()
			return _ok([_line("Advanced to Day %d (%s)." % [TimeManager.current_day, TimeManager.get_formatted_date()], "success")])
		"milestone":
			return _cmd_time_milestone(args, dev_manager)
		_:
			return _err("Unknown time subcommand '%s'. Try: help time" % sub)


func _cmd_time_add(args: Array[String], dev_manager: Node) -> Dictionary:
	if args.size() < 2:
		return _err("Usage: time add <N>[m|h|d] (e.g. 'time add 90m', 'time add 2h', 'time add 3d')")
	if not TimeManager.is_unlocked:
		TimeManager.unlock_time_system()

	var raw: String = args[1].to_lower()
	var unit: String = raw.right(1)
	var num_str: String = raw
	if unit in ["m", "h", "d"]:
		num_str = raw.left(raw.length() - 1)
	else:
		unit = "m"

	if not num_str.is_valid_float() or float(num_str) <= 0.0:
		return _err("Invalid duration '%s'." % args[1])

	var amount: float = float(num_str)
	match unit:
		"d":
			TimeManager.advance_days(maxi(1, int(round(amount))))
		"h":
			TimeManager.advance_game_minutes(amount * 60.0)
		_:
			TimeManager.advance_game_minutes(amount)

	dev_manager.dev_state_changed.emit()
	return _ok([_line(
		"Advanced time -> %s · %s (Day %d)." % [
			TimeManager.get_formatted_date(),
			TimeManager.get_formatted_time(),
			TimeManager.current_day,
		],
		"success"
	)])


func _cmd_time_milestone(args: Array[String], dev_manager: Node) -> Dictionary:
	if args.size() < 2:
		return _err("Usage: time milestone <tinkerer|absence|elias>")
	if not TimeManager.is_unlocked:
		TimeManager.unlock_time_system()
	var target: String = args[1].to_lower()
	var day_num: int = -1
	match target:
		"tinkerer":
			day_num = TimeManager.TINKERER_UNLOCK_DAY
		"absence":
			day_num = TimeManager.PARENTS_ABSENCE_DAY
		"elias":
			day_num = TimeManager.ELIAS_ARRIVAL_DAY
		_:
			return _err("Unknown milestone '%s'. Valid: tinkerer, absence, elias." % target)
	TimeManager.set_day(day_num)
	dev_manager.dev_state_changed.emit()
	return _ok([_line("Jumped to milestone '%s' (Day %d · %s)." % [target, TimeManager.current_day, TimeManager.get_formatted_date()], "success")])


func _cmd_quest(args: Array[String]) -> Dictionary:
	if not QuestManager:
		return _err("QuestManager autoload unavailable.")
	if args.is_empty():
		return _err("Usage: quest <list [filter]|unlock <id>|start <id>|complete <id>|arc1>")

	var sub: String = args[0].to_lower()
	match sub:
		"list":
			var filter: String = args[1].to_lower() if args.size() >= 2 else "all"
			var lines: Array[Dictionary] = []
			for qid in QuestManager.get_all_quest_ids():
				var st: int = QuestManager.get_quest_state(qid)
				var st_name: String = _quest_state_name(st)
				if filter != "all" and st_name != filter:
					continue
				lines.append(_line("  %s [%s]" % [qid, st_name], "info"))
			if lines.is_empty():
				return _ok([_line("No quests matched filter '%s'." % filter, "warn")])
			return _ok(lines)
		"unlock":
			if args.size() < 2:
				return _err("Usage: quest unlock <quest_id>")
			if QuestManager.get_quest(args[1]) == null:
				return _err("Unknown quest '%s'." % args[1])
			QuestManager.unlock_quest(args[1])
			return _ok([_line("Unlocked quest '%s'." % args[1], "success")])
		"start":
			if args.size() < 2:
				return _err("Usage: quest start <quest_id>")
			if QuestManager.get_quest(args[1]) == null:
				return _err("Unknown quest '%s'." % args[1])
			if QuestManager.get_quest_state(args[1]) == QuestManager.QuestState.LOCKED:
				QuestManager.unlock_quest(args[1])
			QuestManager.activate_quest(args[1])
			return _ok([_line("Activated quest '%s'." % args[1], "success")])
		"complete":
			if args.size() < 2:
				return _err("Usage: quest complete <quest_id>")
			if not QuestManager.force_complete_quest(args[1]):
				return _err("Unknown quest '%s'." % args[1])
			return _ok([_line("Force-completed quest '%s'." % args[1], "success")])
		"arc1":
			var done: int = 0
			for qid in ARC1_QUEST_CHAIN:
				if QuestManager.force_complete_quest(qid):
					done += 1
			if TimeManager and not TimeManager.is_unlocked:
				TimeManager.unlock_time_system()
			return _ok([_line("Completed Arc 1 (%d quests) and unlocked time system." % done, "success")])
		_:
			return _err("Unknown quest subcommand '%s'." % sub)


func _cmd_flag(args: Array[String]) -> Dictionary:
	if not GameState:
		return _err("GameState autoload unavailable.")
	if args.is_empty():
		return _err("Usage: flag <list [filter]|get <name>|set <name> [true|false]>")

	var sub: String = args[0].to_lower()
	match sub:
		"list":
			var query: String = args[1].to_lower() if args.size() >= 2 else ""
			var all_flags: Dictionary = GameState.get_all_flags()
			var keys: Array[String] = []
			for k in all_flags.keys():
				var ks: String = str(k)
				if query.is_empty() or ks.to_lower().contains(query):
					keys.append(ks)
			keys.sort()
			if keys.is_empty():
				return _ok([_line("No story flags set.", "warn")])
			var lines: Array[Dictionary] = []
			for k in keys:
				lines.append(_line("  %s = %s" % [k, str(all_flags[k])], "info"))
			return _ok(lines)
		"get":
			if args.size() < 2:
				return _err("Usage: flag get <name>")
			return _ok([_line("%s = %s" % [args[1], str(GameState.get_flag(args[1]))], "info")])
		"set":
			if args.size() < 2:
				return _err("Usage: flag set <name> [true|false]")
			var val: bool = true if args.size() < 3 else _parse_bool(args[2], true)
			GameState.set_flag(args[1], val)
			return _ok([_line("Flag '%s' set to %s." % [args[1], str(val)], "success")])
		_:
			return _err("Unknown flag subcommand '%s'." % sub)


func _cmd_unlock(args: Array[String]) -> Dictionary:
	if not Registries:
		return _err("Registries autoload unavailable.")
	if args.is_empty():
		return _err("Usage: unlock <buildable_id|all>")
	var target: String = args[0]
	if target.to_lower() == "all":
		var count: int = Registries.unlock_all_buildables()
		return _ok([_line("Unlocked all buildables (%d newly unlocked)." % count, "success")])
	if Registries.get_buildable(target) == null:
		return _err("Unknown buildable '%s'. Use 'buildables' to list valid IDs." % target)
	Registries.unlock_item(target)
	return _ok([_line("Unlocked buildable '%s'." % target, "success")])


func _cmd_buildables(args: Array[String]) -> Dictionary:
	if not Registries:
		return _err("Registries autoload unavailable.")
	var query: String = args[0].to_lower() if not args.is_empty() else ""
	var matched: PackedStringArray = PackedStringArray()
	for id in Registries.get_all_buildable_ids():
		if query.is_empty() or id.to_lower().contains(query):
			matched.append(id)
	if matched.is_empty():
		return _ok([_line("No buildables matched '%s'." % query, "warn")])
	return _ok([_line("Buildables (%d): %s" % [matched.size(), ", ".join(matched)], "info")])


func _cmd_grow(dev_manager: Node) -> Dictionary:
	var matured: int = dev_manager.grow_all_plants()
	return _ok([_line("Matured %d plant(s) to harvest-ready." % matured, "success")])


func _cmd_spawn(args: Array[String], dev_manager: Node) -> Dictionary:
	if args.is_empty():
		return _err("Usage: spawn <buildable_id> [dx=1] [dy=0]")
	var tree: SceneTree = dev_manager.get_tree()
	if tree == null:
		return _err("No active scene tree.")
	var ps: PlantingSystem = tree.get_first_node_in_group("planting_system") as PlantingSystem
	var player: Node2D = _find_player(dev_manager)
	if ps == null or player == null or ps.tile_map == null:
		return _err("World PlantingSystem or Player not found.")

	var dx: int = int(args[1]) if args.size() >= 2 and args[1].is_valid_int() else 1
	var dy: int = int(args[2]) if args.size() >= 3 and args[2].is_valid_int() else 0
	var player_tile: Vector2i = ps.tile_map.local_to_map(player.global_position)
	var target_tile: Vector2i = player_tile + Vector2i(dx, dy)
	if ps.plant_item_at(target_tile, args[0]):
		return _ok([_line("Spawned '%s' at tile %s." % [args[0], str(target_tile)], "success")])
	return _err("Could not spawn '%s' at tile %s (invalid ID, occupied, or limit reached)." % [args[0], str(target_tile)])


func _cmd_tp(args: Array[String], dev_manager: Node) -> Dictionary:
	if args.is_empty():
		return _err("Usage: tp <preset|x y>")
	var player: Node2D = _find_player(dev_manager)
	if player == null:
		return _err("Player not found in active scene.")

	var target_tile: Vector2i = Vector2i.ZERO
	var key: String = args[0].to_lower()
	if TP_PRESETS.has(key):
		target_tile = TP_PRESETS[key]
		if key == "playground":
			WorldBounds.set_playground_unlocked(true)
	elif args.size() >= 2 and args[0].is_valid_int() and args[1].is_valid_int():
		target_tile = Vector2i(int(args[0]), int(args[1]))
	else:
		return _err("Invalid destination. Use a preset (%s) or tile coords 'tp <x> <y>'." % ", ".join(TP_PRESETS.keys()))

	var world_pos := Vector2(
		(float(target_tile.x) + 0.5) * float(WorldBounds.TILE_SIZE),
		(float(target_tile.y) + 0.5) * float(WorldBounds.TILE_SIZE)
	)
	player.global_position = WorldBounds.clamp_land_position(world_pos)
	return _ok([_line("Teleported player to tile %s." % str(target_tile), "success")])


func _cmd_prog(args: Array[String]) -> Dictionary:
	if not ProgressionManager:
		return _err("ProgressionManager autoload unavailable.")
	if args.is_empty():
		return _ok([
			_line(
				"seedbed_tier=%d | wish_amp=%d (%.0fx) | helper_speed=%d" % [
					ProgressionManager.seedbed_tier,
					ProgressionManager.wish_amplifier_tier,
					ProgressionManager.get_wish_amplifier_multiplier(),
					ProgressionManager.helper_speed_level,
				],
				"info"
			),
			_line(
				"bob=%s | stuart=%s | mycelial=%s | spore_pouch=%s | auto_fert=%s | balloon=%s" % [
					str(ProgressionManager.bob_unlocked),
					str(ProgressionManager.stuart_unlocked),
					str(ProgressionManager.mycelial_network_unlocked),
					str(ProgressionManager.spore_pouch_unlocked),
					str(ProgressionManager.auto_fertilize_unlocked),
					str(ProgressionManager.hot_air_balloon_unlocked),
				],
				"info"
			),
		])

	if args[0].to_lower() != "set" or args.size() < 3:
		return _err("Usage: prog [set <key> <value>]")

	var key: String = args[1].to_lower()
	var val_str: String = args[2]
	match key:
		"seedbed_tier":
			ProgressionManager.seedbed_tier = clampi(int(val_str), 0, ProgressionManager.MAX_SEEDBED_TIER)
		"wish_amplifier_tier":
			ProgressionManager.wish_amplifier_tier = clampi(int(val_str), 0, ProgressionManager.MAX_WISH_AMPLIFIER_TIER)
		"helper_speed":
			ProgressionManager.helper_speed_level = maxi(0, int(val_str))
		"bob":
			ProgressionManager.bob_unlocked = _parse_bool(val_str, true)
		"stuart":
			ProgressionManager.stuart_unlocked = _parse_bool(val_str, true)
			ProgressionManager.stuart_changed.emit()
		"mycelial":
			ProgressionManager.mycelial_network_unlocked = _parse_bool(val_str, true)
			ProgressionManager.stuart_changed.emit()
		"spore_pouch":
			ProgressionManager.spore_pouch_unlocked = _parse_bool(val_str, true)
		"auto_fertilize":
			ProgressionManager.auto_fertilize_unlocked = _parse_bool(val_str, true)
		"balloon":
			ProgressionManager.hot_air_balloon_unlocked = _parse_bool(val_str, true)
		"elias_exp":
			ProgressionManager.add_elias_exp(maxi(1, int(val_str)))
		_:
			return _err("Unknown progression key '%s'. Valid: %s" % [key, ", ".join(PROG_KEYS)])

	ProgressionManager.progression_changed.emit()
	return _ok([_line("Updated progression '%s' -> %s." % [key, val_str], "success")])


func _cmd_herbarium(args: Array[String]) -> Dictionary:
	if not HerbariumManager:
		return _err("HerbariumManager autoload unavailable.")
	if args.is_empty():
		return _err("Usage: herbarium <unlock|discover_all>")
	var sub: String = args[0].to_lower()
	match sub:
		"unlock":
			if GameState:
				GameState.set_flag(HerbariumManager.UNLOCK_FLAG, true)
			return _ok([_line("Herbarium unlocked.", "success")])
		"discover_all":
			if GameState:
				GameState.set_flag(HerbariumManager.UNLOCK_FLAG, true)
			var count: int = 0
			for tab_id in HerbariumManager.TAB_ORDER:
				for entry in HerbariumManager.get_entries_for_tab(tab_id):
					var eid: String = str(entry.get("id", ""))
					if not eid.is_empty() and HerbariumManager.discover_entry(eid, true):
						count += 1
			return _ok([_line("Discovered %d Herbarium entries." % count, "success")])
		_:
			return _err("Usage: herbarium <unlock|discover_all>")


func _cmd_map(args: Array[String]) -> Dictionary:
	if args.is_empty() or args[0].to_lower() != "reveal":
		return _err("Usage: map reveal")
	if not ProgressionManager:
		return _err("ProgressionManager autoload unavailable.")
	for zone in ["home_meadow", "inner_sanctuary", "mid_ring", "outer_wilderness", "west_stream", "elias_playground"]:
		ProgressionManager.discovered_zones[zone] = true
	for x in range(-12, 16):
		for y in range(-12, 13):
			ProgressionManager.fog_revealed_chunks["%d,%d" % [x, y]] = true
	ProgressionManager.progression_changed.emit()
	return _ok([_line("Revealed world map zones and fog chunks.", "success")])


func _cmd_toggle_flag(args: Array[String], dev_manager: Node, prop: String, label: String) -> Dictionary:
	var current: bool = bool(dev_manager.get(prop))
	var next_val: bool = not current if args.is_empty() else _parse_bool(args[0], not current)
	if prop == "free_build":
		dev_manager.set_free_build(next_val)
	else:
		dev_manager.set_instant_grow(next_val)
	return _ok([_line("%s: %s." % [label, "ON" if next_val else "OFF"], "success")])


func _cmd_speed(args: Array[String], dev_manager: Node) -> Dictionary:
	if args.is_empty():
		return _ok([_line("Player speed multiplier: %.2fx." % dev_manager.get_player_speed_multiplier(), "info")])
	if not args[0].is_valid_float():
		return _err("Usage: speed <multiplier 0.5..10.0>")
	dev_manager.set_player_speed_multiplier(float(args[0]))
	return _ok([_line("Player speed multiplier set to %.2fx." % dev_manager.get_player_speed_multiplier(), "success")])


func _cmd_overlay(args: Array[String], dev_manager: Node) -> Dictionary:
	var current: bool = dev_manager.is_debug_overlay_enabled()
	var next_val: bool = not current if args.is_empty() else _parse_bool(args[0], not current)
	if not dev_manager.set_debug_overlay_enabled(next_val):
		return _err("DebugOverlay is not active in the current scene.")
	return _ok([_line("Debug Overlay: %s." % ("ON" if next_val else "OFF"), "success")])


func _cmd_save() -> Dictionary:
	if not SaveManager or not GameState or GameState.current_world_id.is_empty():
		return _err("No loaded world to save.")
	if SaveManager.save_game(GameState.current_world_id):
		return _ok([_line("Saved world '%s'." % GameState.current_world_name, "success")])
	return _err("Failed to save world '%s'." % GameState.current_world_id)


# ------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------

func _find_player(dev_manager: Node) -> Node2D:
	var tree: SceneTree = dev_manager.get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group("player") as Node2D


func _sorted_command_names() -> Array[String]:
	var names: Array[String] = []
	for key in COMMAND_HELP.keys():
		names.append(str(key))
	names.sort()
	return names


func _filter_prefix(candidates: Array[String], prefix: String) -> Array[String]:
	var out: Array[String] = []
	for c in candidates:
		if prefix.is_empty() or c.to_lower().begins_with(prefix):
			out.append(c)
	return out


func _parse_bool(text: String, fallback: bool) -> bool:
	var lower: String = text.to_lower()
	if lower in ["1", "true", "on", "yes", "enable"]:
		return true
	if lower in ["0", "false", "off", "no", "disable"]:
		return false
	return fallback


func _quest_state_name(state: int) -> String:
	match state:
		QuestManager.QuestState.UNLOCKED:
			return "unlocked"
		QuestManager.QuestState.ACTIVE:
			return "active"
		QuestManager.QuestState.COMPLETED:
			return "completed"
		_:
			return "locked"


func _line(text: String, level: String) -> Dictionary:
	return {"text": text, "level": level}


func _ok(lines: Array[Dictionary]) -> Dictionary:
	return {"ok": true, "lines": lines}


func _err(message: String) -> Dictionary:
	return {"ok": false, "lines": [_line(message, "error")]}
