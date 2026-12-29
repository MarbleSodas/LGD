extends Node

signal dialogue_started
signal dialogue_finished
signal line_started(index: int)
signal choice_selected(choice: DialogueChoice)

var is_dialogue_active: bool = false
var dialogue_box: Control
var shown_dialogues: Dictionary = {}
var current_resource: DialogueResource

var _active_skein_story: SkeinStory = null
var _active_skein_flow_id: String = ""
var _skein_beat_index: int = 0
var _skein_fallback_portrait: Texture2D = null

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

func register_dialogue_box(box: Control) -> void:
	dialogue_box = box
	# Check if signal is already connected to avoid errors on reload
	if not dialogue_box.dialogue_completed.is_connected(_on_dialogue_box_completed):
		dialogue_box.dialogue_completed.connect(_on_dialogue_box_completed)
	
	if not dialogue_box.line_started.is_connected(_on_line_started):
		dialogue_box.line_started.connect(_on_line_started)
	
	if not dialogue_box.choice_selected.is_connected(_on_choice_selected):
		dialogue_box.choice_selected.connect(_on_choice_selected)

	if dialogue_box.has_signal("skein_advance_requested"):
		if not dialogue_box.skein_advance_requested.is_connected(_on_skein_advance_requested):
			dialogue_box.skein_advance_requested.connect(_on_skein_advance_requested)

	if dialogue_box.has_signal("skein_choice_selected"):
		if not dialogue_box.skein_choice_selected.is_connected(_on_skein_choice_selected):
			dialogue_box.skein_choice_selected.connect(_on_skein_choice_selected)

func start_dialogue(resource: DialogueResource) -> void:
	if is_dialogue_active: return
	if resource == null:
		push_error("DialogueManager: Cannot start a null dialogue resource.")
		return
	if not dialogue_box:
		push_error("DialogueManager: No dialogue box registered!")
		return

	# Capability-gated Skein auto-routing (D2 Option A): falls back cleanly to
	# DialogueResource for legacy tests using FakeDialogueBox or unmigrated flows.
	if _try_start_skein_flow_for_resource(resource, true, true):
		return

	is_dialogue_active = true
	current_resource = resource
	if resource.dialogue_id != "":
		shown_dialogues[resource.dialogue_id] = true
	dialogue_started.emit()
	
	dialogue_box.open(resource)


func _try_start_skein_flow_for_resource(
	resource: DialogueResource, animate: bool, emit_start: bool
) -> bool:
	if (
		resource.dialogue_id.is_empty()
		or not SkeinManager
		or not SkeinManager.has_flow(resource.dialogue_id)
		or not dialogue_box.has_method("show_skein_beat")
	):
		return false
	if emit_start:
		return start_skein_flow(resource.dialogue_id, resource.portrait)
	var story: SkeinStory = SkeinManager.create_story(resource.dialogue_id)
	if story == null or not story.last_error.is_empty():
		return false
	current_resource = null
	_active_skein_story = story
	_active_skein_flow_id = resource.dialogue_id
	_skein_beat_index = 0
	_skein_fallback_portrait = resource.portrait
	shown_dialogues[resource.dialogue_id] = true
	_present_skein_beat(_active_skein_story.start(), animate)
	return true


func start_skein_flow(flow_id_or_name: String, fallback_portrait: Texture2D = null) -> bool:
	if is_dialogue_active:
		return false
	if not dialogue_box or not dialogue_box.has_method("show_skein_beat"):
		return false
	if not SkeinManager or not SkeinManager.has_flow(flow_id_or_name):
		return false

	var story: SkeinStory = SkeinManager.create_story(flow_id_or_name)
	if story == null or not story.last_error.is_empty():
		return false

	is_dialogue_active = true
	current_resource = null
	_active_skein_story = story
	_active_skein_flow_id = flow_id_or_name
	_skein_beat_index = 0
	_skein_fallback_portrait = fallback_portrait
	if not flow_id_or_name.is_empty():
		shown_dialogues[flow_id_or_name] = true
	dialogue_started.emit()

	var beat: Dictionary = _active_skein_story.start()
	_present_skein_beat(beat, true)
	return true


func _present_skein_beat(beat: Dictionary, animate: bool) -> void:
	if SkeinManager:
		SkeinManager.sync_flags_to_game_state()
		_execute_skein_commands(SkeinManager.consume_commands())

	var kind: String = String(beat.get("kind", "end"))
	if kind == "error":
		push_warning("DialogueManager: Skein flow '%s' error: %s" % [_active_skein_flow_id, String(beat.get("message", ""))])
		close_dialogue()
		return
	if kind == "end":
		close_dialogue()
		return

	var speaker_raw: Variant = beat.get("speaker", null)
	var speaker_key: String = String(speaker_raw) if speaker_raw != null else ""
	var speaker_display: String = SkeinManager.get_character_name(speaker_key, speaker_key) if SkeinManager else speaker_key
	var portrait_tex: Texture2D = SkeinManager.get_character_portrait(speaker_key) if SkeinManager else null
	if portrait_tex == null:
		portrait_tex = _skein_fallback_portrait

	var beat_idx: int = _skein_beat_index
	if kind == "line":
		_skein_beat_index += 1
	dialogue_box.show_skein_beat(beat, speaker_display, portrait_tex, beat_idx, animate)


func _on_skein_advance_requested() -> void:
	if not is_dialogue_active or _active_skein_story == null:
		return
	var beat: Dictionary = _active_skein_story.choose(0)
	_present_skein_beat(beat, false)


func _on_skein_choice_selected(index: int) -> void:
	if not is_dialogue_active or _active_skein_story == null:
		return
	var beat: Dictionary = _active_skein_story.choose(index)
	_present_skein_beat(beat, false)


func _execute_skein_commands(commands: Dictionary) -> void:
	var start_q: String = String(commands.get("start_quest", ""))
	if not start_q.is_empty() and QuestManager:
		if QuestManager.get_quest(start_q) != null:
			QuestManager.start_quest(start_q)
		else:
			push_warning("DialogueManager: Skein Command.StartQuest referenced unknown quest '%s'." % start_q)

	var complete_q: String = String(commands.get("complete_quest", ""))
	if not complete_q.is_empty() and QuestManager:
		if QuestManager.get_quest(complete_q) == null:
			push_warning("DialogueManager: Skein Command.CompleteQuest referenced unknown quest '%s'." % complete_q)
		elif not QuestManager.complete_quest(complete_q):
			push_warning("DialogueManager: Quest %s could not be completed from Skein dialogue." % complete_q)

func start_custom(speaker: String, portrait: Texture2D) -> void:
	if is_dialogue_active: return
	if not dialogue_box: return
	
	is_dialogue_active = true
	dialogue_started.emit()
	dialogue_box.open_custom(speaker, portrait)

func close_dialogue() -> void:
	if not is_dialogue_active: return
	
	is_dialogue_active = false
	current_resource = null
	_active_skein_story = null
	_active_skein_flow_id = ""
	_skein_beat_index = 0
	_skein_fallback_portrait = null
	dialogue_box.close()
	dialogue_finished.emit()

func is_active() -> bool:
	return is_dialogue_active

func has_shown(dialogue_id: String) -> bool:
	return shown_dialogues.has(dialogue_id)

func mark_shown(dialogue_id: String) -> void:
	shown_dialogues[dialogue_id] = true

func _on_dialogue_box_completed() -> void:
	close_dialogue()

## A choice is attention, not progress: it may set a colour flag and hand off to
## another dialogue, but it never advances quests on its own.
func _on_choice_selected(choice: DialogueChoice) -> void:
	if choice == null:
		return
	
	if choice.set_flag != "" and GameState:
		GameState.set_flag(choice.set_flag, true)
	
	choice_selected.emit(choice)
	
	if choice.next_dialogue is DialogueResource:
		_continue_dialogue(choice.next_dialogue)
	else:
		close_dialogue()

## Continues the active conversation without closing it, so the player never
## regains movement for a frame between a reply and its answer.
func _continue_dialogue(resource: DialogueResource) -> void:
	if resource == null:
		push_error("DialogueManager: Cannot continue into a null dialogue.")
		return
	if not dialogue_box:
		push_error("DialogueManager: No dialogue box registered!")
		return

	if _try_start_skein_flow_for_resource(resource, false, false):
		return
	
	current_resource = resource
	if resource.dialogue_id != "":
		shown_dialogues[resource.dialogue_id] = true
	dialogue_box.open(resource, false)

func _on_line_started(index: int) -> void:
	line_started.emit(index)
	
	if current_resource and index >= 0 and index < current_resource.entries.size():
		var entry = current_resource.entries[index]
		if entry.quest_to_start != "":
			if QuestManager:
				QuestManager.start_quest(entry.quest_to_start)
		if entry.quest_to_complete != "":
			if QuestManager:
				if not QuestManager.complete_quest(entry.quest_to_complete):
					push_warning(
						"DialogueManager: Quest %s could not be completed from dialogue."
						% entry.quest_to_complete
					)

func _unhandled_input(event: InputEvent) -> void:
	if not is_dialogue_active: return
	
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("harvest"):
		if dialogue_box:
			dialogue_box.advance()
		get_viewport().set_input_as_handled()
		
	elif event.is_action_pressed("ui_cancel"):
		close_dialogue()
		get_viewport().set_input_as_handled()

# ------------------------------------------------------------------------------
# Save/Load Support
# ------------------------------------------------------------------------------

func reset() -> void:
	shown_dialogues.clear()
	close_dialogue()

func to_save_data() -> Dictionary:
	return shown_dialogues.duplicate()

func from_save_data(data: Dictionary) -> void:
	shown_dialogues = data.duplicate()
