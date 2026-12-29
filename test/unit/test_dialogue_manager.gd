extends GutTest

## Unit tests for the DialogueManager autoload using a lightweight fake dialogue box.


class FakeDialogueBox:
	extends Control

	signal dialogue_completed
	signal line_started(index: int)
	signal choice_selected(choice: DialogueChoice)
	signal action_selected(action_id: String)

	var opened_resources: Array = []
	var opened_with_reset: Array = []
	var custom_speakers: Array = []
	var close_count: int = 0
	var advance_count: int = 0

	func _init() -> void:
		visible = false

	func open(resource: DialogueResource, reset: bool = true) -> void:
		opened_resources.append(resource)
		opened_with_reset.append(reset)
		visible = true

	func open_custom(speaker: String, _portrait: Texture2D) -> void:
		custom_speakers.append(speaker)
		visible = true

	func close() -> void:
		close_count += 1
		visible = false

	func advance() -> void:
		advance_count += 1

	func finish() -> void:
		dialogue_completed.emit()

	func start_line(index: int) -> void:
		line_started.emit(index)

	func choose(choice: DialogueChoice) -> void:
		choice_selected.emit(choice)


var _box: FakeDialogueBox


func _make_resource(id: String = "intro", line_count: int = 1) -> DialogueResource:
	var resource := DialogueResource.new()
	resource.dialogue_id = id
	resource.speaker_name = "Glider"
	for i in range(line_count):
		var entry := DialogueEntry.new()
		entry.text = "Line %d" % i
		resource.entries.append(entry)
	return resource


func before_each() -> void:
	Inventory.reset()
	Registries.reset()
	GameState.reset_progress()
	QuestManager.reset()
	DialogueManager.reset()
	_box = FakeDialogueBox.new()
	add_child_autofree(_box)
	DialogueManager.register_dialogue_box(_box)
	await get_tree().process_frame


func after_each() -> void:
	if DialogueManager.is_active():
		DialogueManager.close_dialogue()
	DialogueManager.dialogue_box = null


func test_start_dialogue_opens_box_and_marks_shown() -> void:
	watch_signals(DialogueManager)
	var resource := _make_resource("intro")
	DialogueManager.start_dialogue(resource)
	assert_true(DialogueManager.is_active())
	assert_eq(DialogueManager.current_resource, resource)
	assert_eq(_box.opened_resources, [resource])
	assert_true(DialogueManager.has_shown("intro"))
	assert_signal_emitted(DialogueManager, "dialogue_started")


func test_start_dialogue_ignores_second_call_while_active() -> void:
	var first := _make_resource("first")
	var second := _make_resource("second")
	DialogueManager.start_dialogue(first)
	DialogueManager.start_dialogue(second)
	assert_eq(DialogueManager.current_resource, first)
	assert_eq(_box.opened_resources.size(), 1)
	assert_false(DialogueManager.has_shown("second"))


func test_dialogue_without_id_is_not_marked_shown() -> void:
	var resource := _make_resource("")
	DialogueManager.start_dialogue(resource)
	assert_true(DialogueManager.is_active())
	assert_false(DialogueManager.has_shown(""))


func test_start_custom_without_registered_box_is_safe() -> void:
	DialogueManager.register_dialogue_box(_box)
	DialogueManager.dialogue_box = null
	DialogueManager.start_custom("Glider", null)
	assert_false(DialogueManager.is_active())


func test_completion_closes_dialogue_and_emits_finished() -> void:
	var resource := _make_resource("intro")
	DialogueManager.start_dialogue(resource)
	watch_signals(DialogueManager)
	_box.finish()
	assert_false(DialogueManager.is_active())
	assert_null(DialogueManager.current_resource)
	assert_eq(_box.close_count, 1)
	assert_signal_emitted(DialogueManager, "dialogue_finished")
	# Finishing again while inactive must not close again.
	_box.finish()
	assert_eq(_box.close_count, 1)


func test_close_dialogue_when_inactive_is_noop() -> void:
	watch_signals(DialogueManager)
	DialogueManager.close_dialogue()
	assert_eq(_box.close_count, 0)
	assert_signal_not_emitted(DialogueManager, "dialogue_finished")


func test_start_custom_opens_custom_speaker() -> void:
	watch_signals(DialogueManager)
	DialogueManager.start_custom("Glider", null)
	assert_true(DialogueManager.is_active())
	assert_eq(_box.custom_speakers, ["Glider"])
	assert_signal_emitted(DialogueManager, "dialogue_started")
	# Custom dialogue does not mark any id as shown.
	assert_eq(DialogueManager.shown_dialogues.size(), 0)
	# Second call while active is ignored.
	DialogueManager.start_custom("Other", null)
	assert_eq(_box.custom_speakers.size(), 1)


func test_color_choice_sets_flag_emits_and_closes() -> void:
	DialogueManager.start_dialogue(_make_resource("intro"))
	watch_signals(DialogueManager)
	var choice := DialogueChoice.new()
	choice.text = "Tend the flower"
	choice.set_flag = "tended_flower"
	_box.choose(choice)
	assert_true(GameState.get_flag("tended_flower"))
	assert_signal_emitted_with_parameters(DialogueManager, "choice_selected", [choice])
	assert_false(DialogueManager.is_active())
	assert_eq(_box.close_count, 1)


func test_choice_with_next_dialogue_continues_without_closing() -> void:
	var intro := _make_resource("intro")
	var answer := _make_resource("answer")
	var choice := DialogueChoice.new()
	choice.next_dialogue = answer
	DialogueManager.start_dialogue(intro)
	_box.choose(choice)
	assert_true(DialogueManager.is_active())
	assert_eq(DialogueManager.current_resource, answer)
	assert_eq(_box.opened_resources, [intro, answer])
	assert_eq(_box.opened_with_reset, [true, false], "continued dialogue must not reset box state")
	assert_true(DialogueManager.has_shown("answer"))


func test_null_choice_is_ignored() -> void:
	DialogueManager.start_dialogue(_make_resource("intro"))
	watch_signals(DialogueManager)
	_box.choose(null)
	assert_true(DialogueManager.is_active())
	assert_signal_not_emitted(DialogueManager, "choice_selected")


func test_line_started_forwards_signal_and_starts_quest() -> void:
	QuestManager.unlock_quest("quest_getting_started")
	var resource := _make_resource("quest", 2)
	resource.entries[1].quest_to_start = "quest_getting_started"
	DialogueManager.start_dialogue(resource)
	watch_signals(DialogueManager)
	_box.start_line(1)
	assert_signal_emitted_with_parameters(DialogueManager, "line_started", [1])
	assert_true(QuestManager.is_quest_active("quest_getting_started"))


func test_line_completion_quest_event_completes_quest() -> void:
	QuestManager.unlock_quest("quest_getting_started")
	QuestManager.activate_quest("quest_getting_started")
	Inventory.add_item(Registries.get_item("dandelion_tuft"), 10)
	var resource := _make_resource("reward")
	resource.entries[0].quest_to_complete = "quest_getting_started"
	DialogueManager.start_dialogue(resource)
	_box.start_line(0)
	assert_true(QuestManager.is_quest_completed("quest_getting_started"))
	assert_eq(Inventory.count_item("dandelion_tuft"), 0)


func test_line_event_for_out_of_range_entry_does_not_crash() -> void:
	var resource := _make_resource("short")
	DialogueManager.start_dialogue(resource)
	_box.start_line(99)
	assert_true(DialogueManager.is_active())


func test_input_accept_and_harvest_advance_dialogue() -> void:
	DialogueManager.start_dialogue(_make_resource("intro"))
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	DialogueManager._unhandled_input(accept)
	assert_eq(_box.advance_count, 1)
	var harvest := InputEventAction.new()
	harvest.action = "harvest"
	harvest.pressed = true
	DialogueManager._unhandled_input(harvest)
	assert_eq(_box.advance_count, 2)


func test_input_cancel_closes_dialogue() -> void:
	DialogueManager.start_dialogue(_make_resource("intro"))
	var cancel := InputEventAction.new()
	cancel.action = "ui_cancel"
	cancel.pressed = true
	DialogueManager._unhandled_input(cancel)
	assert_false(DialogueManager.is_active())


func test_input_is_ignored_when_inactive() -> void:
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	DialogueManager._unhandled_input(accept)
	assert_eq(_box.advance_count, 0)


func test_mark_shown_and_reset() -> void:
	DialogueManager.mark_shown("manual")
	assert_true(DialogueManager.has_shown("manual"))
	DialogueManager.reset()
	assert_false(DialogueManager.has_shown("manual"))


func test_save_roundtrip_copies_shown_dialogues() -> void:
	DialogueManager.mark_shown("intro")
	var data: Dictionary = DialogueManager.to_save_data()
	data.erase("intro")
	data["extra"] = true
	assert_true(DialogueManager.has_shown("intro"), "to_save_data must return a copy")
	assert_false(DialogueManager.has_shown("extra"))
	DialogueManager.reset()
	DialogueManager.from_save_data(data)
	assert_false(DialogueManager.has_shown("intro"))
	assert_true(DialogueManager.has_shown("extra"))
	data.erase("extra")
	assert_true(DialogueManager.has_shown("extra"), "from_save_data must copy incoming data")
