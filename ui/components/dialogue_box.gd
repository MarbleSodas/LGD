extends Control

signal line_displayed
signal line_started(index: int)
signal dialogue_completed
signal action_selected(action_id: String)
signal choice_selected(choice: DialogueChoice)
signal skein_advance_requested
signal skein_choice_selected(index: int)

@onready var speaker_label = %SpeakerLabel
@onready var dialogue_label = %DialogueLabel
@onready var portrait = %Portrait
@onready var continue_indicator = %ContinueIndicator
@onready var action_buttons_container = %ActionButtons
@onready var choice_list: VBoxContainer = %ChoiceList

const ACTION_BUTTON_SCENE = preload("res://ui/components/action_button.tscn")

@onready var overlay = $Overlay
@onready var dialogue_panel = $DialoguePanel
@onready var background = $DialoguePanel/Background
@onready var portrait_container = $DialoguePanel/HBoxContainer/MarginContainer
@onready var content = $DialoguePanel/HBoxContainer/Content

var current_dialogue: DialogueResource
var current_line_index: int = 0
var is_typing: bool = false
var is_open: bool = false
var _skein_mode: bool = false
var _skein_choices: Array[Dictionary] = []

var _type_tween: Tween
var _close_tween: Tween
var default_portrait: Texture2D
var _last_blip_char: int = -1

func _ready() -> void:
	if DialogueManager:
		DialogueManager.register_dialogue_box(self)
	visible = false
	continue_indicator.visible = false
	choice_list.visible = false

	# Capture the default portrait assigned in the editor scene
	# This ensures editor WYSIWYG matches runtime default
	if portrait.texture:
		default_portrait = portrait.texture

	_play_indicator_anim()

func show_actions(actions: Array, prompt_text: String = "") -> void:
	# Clean up previous buttons
	for child in action_buttons_container.get_children():
		child.queue_free()

	if actions.is_empty():
		action_buttons_container.visible = false
		return

	action_buttons_container.visible = true
	continue_indicator.visible = false # Hide indicator when actions are shown

	# Display prompt text if provided
	if prompt_text != "":
		dialogue_label.text = prompt_text
		dialogue_label.visible_characters = -1

	# Ensure the whole box is visible and active if showing actions
	visible = true
	is_open = true
	overlay.visible = true
	dialogue_panel.modulate.a = 1.0

	for action in actions:
		if action is NPCAction:
			# Check flags if needed
			if action.requires_flag != "" and GameState and GameState.has_method("has_flag"):
				if not GameState.has_flag(action.requires_flag):
					continue

			if action.disabled_if_flag != "" and GameState and GameState.has_method("has_flag"):
				if GameState.has_flag(action.disabled_if_flag):
					continue

			var btn = ACTION_BUTTON_SCENE.instantiate()
			btn.text = action.display_name
			if action.icon:
				btn.icon = action.icon

			btn.pressed.connect(func(): _on_action_pressed(action.action_id))
			action_buttons_container.add_child(btn)

	# If no actions ended up being shown (due to flags), maybe close or just show nothing?
	if action_buttons_container.get_child_count() == 0:
		action_buttons_container.visible = false

func _on_action_pressed(action_id: String) -> void:
	emit_signal("action_selected", action_id)
	# Actions usually lead to new dialogue or closing, so we don't auto-close here
	# The controller (NPC) should decide whether to start new dialogue or close

func open(dialogue: DialogueResource, animate: bool = true) -> void:
	# Kill any pending close tween to prevent it from hiding us
	if _close_tween and _close_tween.is_valid():
		_close_tween.kill()

	current_dialogue = dialogue
	_skein_mode = false
	_skein_choices.clear()
	_clear_choices()

	# Guard against empty dialogues which would otherwise block player movement
	if not current_dialogue.entries or current_dialogue.entries.is_empty():
		emit_signal("dialogue_completed")
		return

	current_line_index = 0
	is_open = true
	visible = true
	overlay.visible = true

	# Setup UI - set defaults
	speaker_label.text = dialogue.speaker_name

	# Hide actions when starting new dialogue
	if action_buttons_container:
		action_buttons_container.visible = false

	# Always portrait configuration
	portrait_container.visible = true
	background.visible = true
	content.add_theme_constant_override("margin_left", 0)
	speaker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	if dialogue.portrait:
		portrait.texture = dialogue.portrait
	else:
		portrait.texture = default_portrait

	# Animation slide in
	_play_slide_in(animate)

	_show_current_entry()


func _play_slide_in(animate: bool) -> void:
	if animate:
		dialogue_panel.modulate.a = 0.0
		dialogue_panel.position.y += 20
		var tween: Tween = create_tween()
		tween.parallel().tween_property(dialogue_panel, "modulate:a", 1.0, 0.2)
		tween.parallel().tween_property(dialogue_panel, "position:y", dialogue_panel.position.y - 20, 0.2)
	else:
		dialogue_panel.modulate.a = 1.0


func _start_typewriter(text_content: String) -> void:
	var resolved_text: String = _format_dynamic_keybinds(text_content)
	dialogue_label.text = resolved_text
	var parsed_len: int = dialogue_label.get_parsed_text().length()
	dialogue_label.visible_characters = 0

	if _type_tween and _type_tween.is_valid():
		_type_tween.kill()

	var chars_per_second: float = 35.0
	if SettingsManager:
		chars_per_second = SettingsManager.text_speed_cps

	if chars_per_second <= 0.0 or parsed_len <= 0:
		dialogue_label.visible_characters = -1
		_on_typing_finished()
	else:
		_last_blip_char = -1
		_type_tween = create_tween()
		var duration: float = parsed_len / chars_per_second
		_type_tween.tween_method(_on_typewriter_step.bind(dialogue_label.get_parsed_text()), 0, parsed_len, duration)
		_type_tween.tween_callback(_on_typing_finished)


func _format_dynamic_keybinds(text_content: String) -> String:
	if SettingsManager == null or not text_content.contains("["):
		return text_content
	var token_map: Dictionary = {
		"[J]": &"toggle_herbarium",
		"[E]": &"harvest",
		"[Q]": &"toggle_build_menu",
		"[F]": &"toggle_delete_mode",
	}
	# Two-pass via sentinel tokens so rebinding one key onto another default key never collides.
	var result: String = text_content
	var idx: int = 0
	for token in token_map.keys():
		if result.contains(token):
			result = result.replace(token, "\u0001%d\u0002" % idx)
		idx += 1
	idx = 0
	for token in token_map.keys():
		var placeholder: String = "\u0001%d\u0002" % idx
		if result.contains(placeholder):
			var action_name: StringName = token_map[token]
			result = result.replace(placeholder, "[%s]" % SettingsManager.get_action_key_label(action_name))
		idx += 1
	return result


func _on_typewriter_step(char_count: int, parsed_text: String) -> void:
	dialogue_label.visible_characters = char_count
	if char_count <= _last_blip_char or char_count <= 0:
		return
	if char_count - _last_blip_char < 3:
		return
	var idx: int = mini(char_count - 1, parsed_text.length() - 1)
	if idx >= 0:
		var ch: String = parsed_text[idx]
		if ch != " " and ch != "\n" and ch != "\t":
			_last_blip_char = char_count
			if AudioManager:
				AudioManager.play_named_sfx(&"dialogue_blip", -10.0, 0.07, 0.055)

func close() -> void:
	if not is_open: return  # Prevent double-close
	is_open = false
	_skein_mode = false
	_skein_choices.clear()
	_clear_choices()

	# Kill any existing close tween to prevent stale callbacks
	if _close_tween and _close_tween.is_valid():
		_close_tween.kill()

	_close_tween = create_tween()
	_close_tween.tween_property(dialogue_panel, "modulate:a", 0.0, 0.2)
	_close_tween.tween_callback(func(): visible = false)

func advance() -> void:
	if not is_open: return

	# A pending choice must be resolved before the conversation can continue.
	if choice_list and choice_list.visible:
		return

	if is_typing:
		_skip_typing()
	elif _skein_mode:
		skein_advance_requested.emit()
	elif current_dialogue:
		current_line_index += 1
		if current_line_index < current_dialogue.entries.size():
			_show_current_entry()
		else:
			# DialogueManager handles close via dialogue_completed signal
			emit_signal("dialogue_completed")
	else:
		pass


func show_skein_beat(
	beat: Dictionary,
	speaker_name: String,
	portrait_tex: Texture2D,
	beat_index: int,
	animate: bool = false
) -> void:
	if _close_tween and _close_tween.is_valid():
		_close_tween.kill()

	_skein_mode = true
	current_dialogue = null
	current_line_index = beat_index
	_skein_choices.clear()
	_clear_choices()

	is_open = true
	visible = true
	overlay.visible = true
	if action_buttons_container:
		action_buttons_container.visible = false

	portrait_container.visible = true
	background.visible = true
	content.add_theme_constant_override("margin_left", 0)
	speaker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	_play_slide_in(animate)

	var raw_choices: Array = beat.get("choices", [])
	for c_v: Variant in raw_choices:
		if c_v is Dictionary:
			_skein_choices.append(c_v)

	var kind: String = String(beat.get("kind", ""))
	if kind == "choice":
		is_typing = false
		continue_indicator.visible = false
		_show_skein_choices()
		return

	speaker_label.text = speaker_name
	portrait.texture = portrait_tex if portrait_tex else default_portrait
	is_typing = true
	continue_indicator.visible = false

	line_started.emit(beat_index)
	_start_typewriter(String(beat.get("text", "")))


func _show_skein_choices() -> void:
	_clear_choices()
	var first_button: Button = null
	for choice: Dictionary in _skein_choices:
		var button: Button = ACTION_BUTTON_SCENE.instantiate()
		button.text = String(choice.get("text", ""))
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 32)
		var idx: int = int(choice.get("index", 0))
		button.pressed.connect(func():
			_clear_choices()
			skein_choice_selected.emit(idx)
		)
		choice_list.add_child(button)
		if first_button == null:
			first_button = button

	if first_button == null:
		choice_list.visible = false
		continue_indicator.visible = true
		return

	choice_list.visible = true
	continue_indicator.visible = false
	first_button.grab_focus()

func _show_current_entry() -> void:
	is_typing = true
	continue_indicator.visible = false
	_clear_choices()

	emit_signal("line_started", current_line_index)

	var entry: DialogueEntry = current_dialogue.entries[current_line_index]
	var text = entry.text

	# Handle overrides
	if entry.speaker_override != "":
		speaker_label.text = entry.speaker_override
	else:
		speaker_label.text = current_dialogue.speaker_name

	if entry.portrait_override:
		portrait.texture = entry.portrait_override
	elif current_dialogue.portrait:
		portrait.texture = current_dialogue.portrait
	else:
		portrait.texture = default_portrait

	# Handle translation if key exists
	if entry.translation_key != "":
		text = tr(entry.translation_key)

	_start_typewriter(text)

func open_custom(name_text: String, portrait_texture: Texture2D) -> void:
	# Kill any pending close tween to prevent it from hiding us
	if _close_tween and _close_tween.is_valid():
		_close_tween.kill()

	_clear_choices()

	# Clear stale dialogue state so advance() doesn't auto-close action menus
	current_dialogue = null
	_skein_mode = false
	_skein_choices.clear()
	current_line_index = 0
	is_open = true
	visible = true
	overlay.visible = true

	speaker_label.text = name_text
	if portrait_texture:
		portrait.texture = portrait_texture
	else:
		portrait.texture = default_portrait

	# Hide text/typing related stuff
	dialogue_label.text = ""
	continue_indicator.visible = false

	# Reset actions
	if action_buttons_container:
		for child in action_buttons_container.get_children():
			child.queue_free()
		action_buttons_container.visible = false

	# Animation slide in
	_play_slide_in(true)

func _skip_typing() -> void:
	if _type_tween and _type_tween.is_valid():
		_type_tween.kill()
	dialogue_label.visible_characters = -1 # Show all
	_on_typing_finished()

func _on_typing_finished() -> void:
	is_typing = false
	emit_signal("line_displayed")

	if _skein_mode:
		if _skein_choices.size() > 1:
			_show_skein_choices()
			return
		continue_indicator.visible = true
		return

	var entry: DialogueEntry = _current_entry()
	if entry and _has_visible_choices(entry):
		_show_choices(entry)
		continue_indicator.visible = false
		return

	continue_indicator.visible = true

# ------------------------------------------------------------------------------
# Dialogue choices
# ------------------------------------------------------------------------------

func _current_entry() -> DialogueEntry:
	if current_dialogue == null:
		return null
	if current_line_index < 0 or current_line_index >= current_dialogue.entries.size():
		return null
	return current_dialogue.entries[current_line_index]

func _has_visible_choices(entry: DialogueEntry) -> bool:
	if entry == null or entry.choices.is_empty():
		return false
	for choice in entry.choices:
		if _is_choice_available(choice):
			return true
	return false

func _is_choice_available(choice: DialogueChoice) -> bool:
	if choice == null:
		return false
	if choice.required_flag != "" and GameState and GameState.has_method("has_flag"):
		if GameState.has_flag(choice.required_flag) != choice.required_flag_value:
			return false
	if choice.hidden_if_flag != "" and GameState and GameState.has_method("has_flag"):
		if GameState.has_flag(choice.hidden_if_flag):
			return false
	return true

func _show_choices(entry: DialogueEntry) -> void:
	_clear_choices()

	var first_button: Button = null
	for choice in entry.choices:
		if not _is_choice_available(choice):
			continue

		var button: Button = ACTION_BUTTON_SCENE.instantiate()
		button.text = choice.text
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.custom_minimum_size = Vector2(0, 32)
		button.pressed.connect(_on_choice_pressed.bind(choice))
		choice_list.add_child(button)

		if first_button == null:
			first_button = button

	if first_button == null:
		# Every choice was gated out; fall back to normal advance behaviour.
		choice_list.visible = false
		return

	choice_list.visible = true
	first_button.grab_focus()

func _on_choice_pressed(choice: DialogueChoice) -> void:
	_clear_choices()
	emit_signal("choice_selected", choice)

func _clear_choices() -> void:
	if not choice_list:
		return
	for child in choice_list.get_children():
		choice_list.remove_child(child)
		child.queue_free()
	choice_list.visible = false

func _play_indicator_anim() -> void:
	if has_node("AnimationPlayer"):
		$AnimationPlayer.play("bounce")

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance()
		accept_event()
