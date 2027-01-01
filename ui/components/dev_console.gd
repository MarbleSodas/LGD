class_name DevConsole
extends Control

## In-game Developer Console overlay.
##
## Toggleable with ` (backtick) or F1 whenever Developer Mode is enabled in
## Settings. Features a quick-action time/cheat bar, color-coded output log,
## command history (Up/Down), and Tab autocomplete.

const LEVEL_COLORS: Dictionary = {
	"cmd": "#F3D27A",
	"success": "#8CE08A",
	"info": "#F2EAD8",
	"warn": "#F2B866",
	"error": "#F27979",
}

var is_open: bool = false

@onready var time_badge: Label = $Panel/Margin/VBox/HeaderRow/TimeBadge
@onready var pause_btn: Button = $Panel/Margin/VBox/HeaderRow/QuickBar/PauseButton
@onready var scale_1x_btn: Button = $Panel/Margin/VBox/HeaderRow/QuickBar/Scale1xButton
@onready var scale_5x_btn: Button = $Panel/Margin/VBox/HeaderRow/QuickBar/Scale5xButton
@onready var scale_20x_btn: Button = $Panel/Margin/VBox/HeaderRow/QuickBar/Scale20xButton
@onready var add_hour_btn: Button = $Panel/Margin/VBox/HeaderRow/QuickBar/AddHourButton
@onready var add_day_btn: Button = $Panel/Margin/VBox/HeaderRow/QuickBar/AddDayButton
@onready var free_build_btn: Button = $Panel/Margin/VBox/HeaderRow/QuickBar/FreeBuildButton
@onready var overlay_btn: Button = $Panel/Margin/VBox/HeaderRow/QuickBar/OverlayButton
@onready var close_btn: Button = $Panel/Margin/VBox/HeaderRow/CloseButton
@onready var output_log: RichTextLabel = $Panel/Margin/VBox/OutputLog
@onready var completion_hint: Label = $Panel/Margin/VBox/CompletionHint
@onready var input_field: LineEdit = $Panel/Margin/VBox/InputRow/CommandInput
@onready var run_btn: Button = $Panel/Margin/VBox/InputRow/RunButton

var _history_index: int = -1
var _draft_input: String = ""
var _status_refresh_accum: float = 0.0
var _locked_player: bool = false


func _ready() -> void:
	add_to_group("dev_console")
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false

	pause_btn.pressed.connect(func() -> void: _run_quick("time toggle"))
	scale_1x_btn.pressed.connect(func() -> void: _run_quick("time scale 1"))
	scale_5x_btn.pressed.connect(func() -> void: _run_quick("time scale 5"))
	scale_20x_btn.pressed.connect(func() -> void: _run_quick("time scale 20"))
	add_hour_btn.pressed.connect(func() -> void: _run_quick("time add 1h"))
	add_day_btn.pressed.connect(func() -> void: _run_quick("time nextday"))
	free_build_btn.pressed.connect(func() -> void: _run_quick("freebuild"))
	overlay_btn.pressed.connect(func() -> void: _run_quick("overlay"))
	close_btn.pressed.connect(close)

	run_btn.pressed.connect(_submit_current_input)
	input_field.text_submitted.connect(_on_text_submitted)
	input_field.text_changed.connect(_on_text_changed)

	if DevModeManager:
		DevModeManager.console_toggled.connect(_on_console_toggled)
		DevModeManager.log_appended.connect(_on_log_appended)
		DevModeManager.logs_cleared.connect(_on_logs_cleared)
		DevModeManager.dev_state_changed.connect(_refresh_header)
		_rebuild_log_from_manager()

	if TimeManager:
		TimeManager.time_changed.connect(func(_h: int, _m: int) -> void: _refresh_header())
		TimeManager.day_started.connect(func(_d: int, _s: int, _dom: int, _y: int, _w: int) -> void: _refresh_header())
		TimeManager.time_system_unlocked.connect(_refresh_header)

	if DevModeManager and DevModeManager.log_entries.is_empty():
		DevModeManager.append_log("Developer Console ready. Type 'help' for commands, Tab to autocomplete.", "info")

	_refresh_header()


func _process(delta: float) -> void:
	if not is_open:
		return
	_status_refresh_accum += delta
	if _status_refresh_accum >= 0.35:
		_status_refresh_accum = 0.0
		_refresh_header()


func _input(event: InputEvent) -> void:
	if not DevModeManager or not DevModeManager.is_dev_mode_enabled():
		return
	if not (event is InputEventKey):
		return

	var key_event: InputEventKey = event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return

	var code: Key = key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
	if code == KEY_QUOTELEFT or code == KEY_F1:
		if _is_settings_listening_for_key():
			return
		DevModeManager.toggle_console()
		get_viewport().set_input_as_handled()
		return

	if not is_open:
		return

	if code == KEY_TAB:
		_apply_autocomplete()
		get_viewport().set_input_as_handled()
	elif code == KEY_UP:
		_navigate_history(-1)
		get_viewport().set_input_as_handled()
	elif code == KEY_DOWN:
		_navigate_history(1)
		get_viewport().set_input_as_handled()


func open() -> void:
	if DevModeManager:
		DevModeManager.open_console()


func close() -> void:
	if DevModeManager:
		DevModeManager.close_console()


func _on_console_toggled(opened: bool) -> void:
	is_open = opened
	visible = opened
	if opened:
		_history_index = -1
		_draft_input = ""
		_set_player_locked(true)
		_refresh_header()
		_update_completion_hint(input_field.text)
		call_deferred("_focus_input")
	else:
		if input_field.has_focus():
			input_field.release_focus()
		_set_player_locked(false)


func _focus_input() -> void:
	if not is_open or not is_instance_valid(input_field):
		return
	input_field.grab_focus()
	input_field.caret_column = input_field.text.length()


func _submit_current_input() -> void:
	_on_text_submitted(input_field.text)


func _on_text_submitted(raw_text: String) -> void:
	var trimmed: String = raw_text.strip_edges()
	input_field.text = ""
	_history_index = -1
	_draft_input = ""
	_update_completion_hint("")
	if not trimmed.is_empty() and DevModeManager:
		DevModeManager.execute_command(trimmed)
	_refresh_header()
	call_deferred("_focus_input")


func _on_text_changed(new_text: String) -> void:
	_update_completion_hint(new_text)


func _run_quick(command: String) -> void:
	if DevModeManager:
		DevModeManager.execute_command(command)
	_refresh_header()
	if is_open:
		call_deferred("_focus_input")


func _navigate_history(direction: int) -> void:
	if not DevModeManager or DevModeManager.command_history.is_empty():
		return
	var history: Array[String] = DevModeManager.command_history
	if _history_index == -1:
		if direction < 0:
			_draft_input = input_field.text
			_history_index = history.size() - 1
		else:
			return
	else:
		_history_index += direction
		if _history_index < 0:
			_history_index = 0
		elif _history_index >= history.size():
			_history_index = -1
			input_field.text = _draft_input
			input_field.caret_column = input_field.text.length()
			_update_completion_hint(input_field.text)
			return

	input_field.text = history[_history_index]
	input_field.caret_column = input_field.text.length()
	_update_completion_hint(input_field.text)


func _apply_autocomplete() -> void:
	if not DevModeManager:
		return
	var raw: String = input_field.text
	var matches: Array[String] = DevModeManager.get_completions(raw)
	if matches.is_empty():
		return

	var ends_with_space: bool = raw.ends_with(" ")
	var base_prefix: String = ""
	if ends_with_space:
		base_prefix = raw
	else:
		var last_space: int = raw.rfind(" ")
		if last_space >= 0:
			base_prefix = raw.left(last_space + 1)

	if matches.size() == 1:
		input_field.text = base_prefix + matches[0] + " "
	else:
		var common: String = _longest_common_prefix(matches)
		if not common.is_empty():
			input_field.text = base_prefix + common
		var preview: PackedStringArray = PackedStringArray()
		var limit: int = mini(matches.size(), 12)
		for i in range(limit):
			preview.append(matches[i])
		var suffix: String = " ..." if matches.size() > limit else ""
		DevModeManager.append_log("Matches: %s%s" % [", ".join(preview), suffix], "info")

	input_field.caret_column = input_field.text.length()
	_update_completion_hint(input_field.text)


func _update_completion_hint(raw: String) -> void:
	if not completion_hint or not DevModeManager:
		return
	if raw.strip_edges().is_empty():
		completion_hint.text = "Tip: 'give wood 100', 'time add 2h', 'time day 47', 'quest arc1', 'unlock all', 'tp playground'"
		return
	var matches: Array[String] = DevModeManager.get_completions(raw)
	if matches.is_empty():
		completion_hint.text = "No matching completions."
		return
	var shown: PackedStringArray = PackedStringArray()
	var limit: int = mini(matches.size(), 8)
	for i in range(limit):
		shown.append(matches[i])
	var more: String = " (+%d more)" % (matches.size() - limit) if matches.size() > limit else ""
	completion_hint.text = "Tab: %s%s" % [" | ".join(shown), more]


func _longest_common_prefix(items: Array[String]) -> String:
	if items.is_empty():
		return ""
	var prefix: String = items[0]
	for i in range(1, items.size()):
		var other: String = items[i]
		var max_len: int = mini(prefix.length(), other.length())
		var idx: int = 0
		while idx < max_len and prefix.substr(idx, 1).to_lower() == other.substr(idx, 1).to_lower():
			idx += 1
		prefix = prefix.left(idx)
		if prefix.is_empty():
			break
	return prefix


func _rebuild_log_from_manager() -> void:
	output_log.clear()
	if not DevModeManager:
		return
	for entry in DevModeManager.log_entries:
		_append_entry_to_view(entry)


func _on_log_appended(entry: Dictionary) -> void:
	_append_entry_to_view(entry)


func _on_logs_cleared() -> void:
	output_log.clear()


func _append_entry_to_view(entry: Dictionary) -> void:
	var level: String = str(entry.get("level", "info"))
	var color_hex: String = str(LEVEL_COLORS.get(level, LEVEL_COLORS["info"]))
	var escaped: String = str(entry.get("text", "")).replace("[", "[lb]")
	output_log.append_text("[color=%s]%s[/color]\n" % [color_hex, escaped])


func _refresh_header() -> void:
	if not is_node_ready():
		return
	if TimeManager:
		var state_str: String = "Locked"
		if TimeManager.is_unlocked:
			state_str = "Paused" if TimeManager.is_time_paused else ("%.1fx" % TimeManager.time_scale)
		time_badge.text = "Day %d · %s · %s [%s]" % [
			TimeManager.current_day,
			TimeManager.get_short_date(),
			TimeManager.get_formatted_time(),
			state_str,
		]
		pause_btn.text = "Resume" if TimeManager.is_time_paused else "Pause"
	if DevModeManager:
		free_build_btn.text = "FreeBuild:ON" if DevModeManager.free_build else "FreeBuild"
		overlay_btn.text = "F3:ON" if DevModeManager.is_debug_overlay_enabled() else "F3"


func _set_player_locked(locked: bool) -> void:
	if _locked_player == locked:
		return
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	var player: Node = tree.get_first_node_in_group("player")
	if player == null:
		return
	_locked_player = locked
	if locked and player.has_method("lock_movement"):
		player.call("lock_movement")
	elif not locked and player.has_method("unlock_movement"):
		player.call("unlock_movement")


func _is_settings_listening_for_key() -> bool:
	var tree: SceneTree = get_tree()
	if tree == null:
		return false
	for node in tree.get_nodes_in_group("ui_layer"):
		var pause_menu: Node = node.get_node_or_null("PauseMenu")
		if pause_menu != null:
			var settings: Node = pause_menu.get_node_or_null("SettingsPanel")
			if settings != null and settings.visible and settings.has_method("is_listening_for_key"):
				if settings.call("is_listening_for_key"):
					return true
	return false
