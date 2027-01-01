class_name HerbariumPanel
extends Control

## Antique leather-bound pressed-flower Herbarium (journal) with side ribbon
## bookmarks. Unlocked by Glider after Q4: The Mushroom Cottage; toggled via `J`.

signal panel_opened
signal panel_closed

const TAB_DEFS: Array[Dictionary] = [
	{"id": "notes", "ui_key": "UI_HERBARIUM_TAB_NOTES", "fallback": "Field Notes", "color": Color(0.357, 0.478, 0.329, 1.0)},
	{"id": "people", "ui_key": "UI_HERBARIUM_TAB_PEOPLE", "fallback": "People", "color": Color(0.620, 0.345, 0.384, 1.0)},
	{"id": "memories", "ui_key": "UI_HERBARIUM_TAB_MEMORIES", "fallback": "Memories", "color": Color(0.710, 0.537, 0.196, 1.0)},
]

@onready var book_spread: HBoxContainer = %BookSpread
@onready var book_frame: PanelContainer = %BookFrame
@onready var left_page: PanelContainer = %LeftPage
@onready var right_page: PanelContainer = %RightPage
@onready var page_flip_overlay: PanelContainer = %PageFlipOverlay
@onready var title_label: Label = %TitleLabel
@onready var search_input: LineEdit = %SearchInput
@onready var close_button: Button = %CloseButton
@onready var tabs_vbox: VBoxContainer = %TabsVBox
@onready var tab_progress_label: Label = %TabProgressLabel
@onready var entry_list_vbox: VBoxContainer = %EntryListVBox
@onready var back_button: Button = %BackButton
@onready var chapter_header_label: Label = %ChapterHeaderLabel
@onready var page_number_label: Label = %PageNumberLabel
@onready var specimen_frame: PanelContainer = %SpecimenFrame
@onready var detail_icon: TextureRect = %DetailIcon
@onready var detail_title_label: Label = %DetailTitleLabel
@onready var detail_subtitle_label: Label = %DetailSubtitleLabel
@onready var detail_desc_label: Label = %DetailDescLabel
@onready var detail_source_header: Label = %DetailSourceHeader
@onready var detail_source_label: Label = %DetailSourceLabel
@onready var memory_reward_box: VBoxContainer = %MemoryRewardBox
@onready var memory_progress_label: Label = %MemoryProgressLabel
@onready var claim_reward_button: Button = %ClaimRewardButton
@onready var links_header: Label = %LinksHeader
@onready var links_flow: HFlowContainer = %LinksFlow
@onready var footer_label: Label = %FooterLabel
@onready var discovery_toast: PanelContainer = %DiscoveryToast
@onready var toast_label: Label = %ToastLabel

const DEFAULT_TOAST_TOP_OFFSET: float = 14.0
const DEFAULT_TOAST_MIN_HEIGHT: float = 40.0
const DEFAULT_TOAST_RIGHT_OFFSET: float = -12.0
const DEFAULT_TOAST_WIDTH: float = 276.0
const TOAST_INVENTORY_GAP: float = 8.0

var is_open: bool = false
var _current_tab: String = "notes"
var _selected_entry_id: String = ""
var _history: Array[String] = []
var _tab_buttons: Dictionary = {} # tab_id -> Button
var _game_ui: GameUI = null
var _clock_hud: ClockHUD = null
var _inventory_panel: Control = null
var _toast_tween: Tween = null
var _flip_tween: Tween = null
var _toast_queue: Array[Dictionary] = []
var _toast_showing: bool = false
var _default_cover_style: StyleBox = null


func _ready() -> void:
	add_to_group("herbarium_panel")
	book_spread.visible = false
	discovery_toast.visible = false
	if book_frame:
		_default_cover_style = book_frame.get_theme_stylebox("panel")

	close_button.pressed.connect(close)
	back_button.pressed.connect(_on_back_pressed)
	search_input.text_changed.connect(_on_search_changed)
	claim_reward_button.pressed.connect(_on_claim_reward_pressed)

	if SkeinManager:
		SkeinManager.bind_text(title_label, "UI_HERBARIUM_TITLE", "HERBARIUM")
		SkeinManager.bind_text(search_input, "UI_HERBARIUM_SEARCH", "Search entries...", "placeholder_text")
		SkeinManager.bind_text(close_button, "UI_COMMON_CLOSE", "Close")
		SkeinManager.bind_text(links_header, "UI_HERBARIUM_HEADER_LINKS", "Related Entries:")

	_build_bookmark_tabs()
	_resolve_game_ui()
	_connect_clock_hud()
	_connect_inventory_panel()
	update_toast_position()

	if HerbariumManager:
		HerbariumManager.herbarium_unlocked.connect(_on_herbarium_unlocked)
		HerbariumManager.entry_discovered.connect(_on_entry_discovered)
		HerbariumManager.memory_unlocked.connect(_on_memory_unlocked)
		HerbariumManager.state_changed.connect(_on_state_changed)
	if GameState and not GameState.flag_changed.is_connected(_on_flag_changed):
		GameState.flag_changed.connect(_on_flag_changed)
	_apply_cover_style()


func _exit_tree() -> void:
	if is_open:
		is_open = false
		if _game_ui:
			_game_ui.set_modal_presentation(false)
	if is_instance_valid(_clock_hud) and _clock_hud.layout_changed.is_connected(update_toast_position):
		_clock_hud.layout_changed.disconnect(update_toast_position)
	if is_instance_valid(_inventory_panel) and _inventory_panel.has_signal("layout_changed"):
		if _inventory_panel.layout_changed.is_connected(update_toast_position):
			_inventory_panel.layout_changed.disconnect(update_toast_position)
	if HerbariumManager:
		if HerbariumManager.herbarium_unlocked.is_connected(_on_herbarium_unlocked):
			HerbariumManager.herbarium_unlocked.disconnect(_on_herbarium_unlocked)
		if HerbariumManager.entry_discovered.is_connected(_on_entry_discovered):
			HerbariumManager.entry_discovered.disconnect(_on_entry_discovered)
		if HerbariumManager.memory_unlocked.is_connected(_on_memory_unlocked):
			HerbariumManager.memory_unlocked.disconnect(_on_memory_unlocked)
		if HerbariumManager.state_changed.is_connected(_on_state_changed):
			HerbariumManager.state_changed.disconnect(_on_state_changed)
	if GameState and GameState.flag_changed.is_connected(_on_flag_changed):
		GameState.flag_changed.disconnect(_on_flag_changed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if not event.is_action_pressed("toggle_herbarium"):
		return

	if is_open:
		if search_input and search_input.has_focus():
			return
		close()
		get_viewport().set_input_as_handled()
		return

	if not HerbariumManager or not HerbariumManager.is_unlocked():
		return
	if DialogueManager and DialogueManager.is_active():
		return

	open()
	get_viewport().set_input_as_handled()


func open(initial_tab: String = "") -> void:
	if not HerbariumManager or not HerbariumManager.is_unlocked():
		return
	if not initial_tab.is_empty():
		_current_tab = initial_tab
	is_open = true
	book_spread.visible = true
	_resolve_game_ui()
	if _game_ui:
		_game_ui.set_modal_presentation(true)
	refresh()
	panel_opened.emit()


func close() -> void:
	if not is_open:
		return
	is_open = false
	if _flip_tween and _flip_tween.is_running():
		_flip_tween.kill()
	if page_flip_overlay:
		page_flip_overlay.visible = false
	book_spread.visible = false
	if search_input:
		search_input.release_focus()
	if _game_ui:
		_game_ui.set_modal_presentation(false)
	panel_closed.emit()


func select_tab(tab_id: String, animate: bool = true) -> void:
	if tab_id == _current_tab:
		refresh()
		return

	var old_idx: int = _get_tab_index(_current_tab)
	var new_idx: int = _get_tab_index(tab_id)
	var forward: bool = new_idx >= old_idx

	_current_tab = tab_id
	_history.clear()
	_selected_entry_id = ""

	if animate and is_open and is_inside_tree() and page_flip_overlay and left_page and right_page:
		if AudioManager:
			AudioManager.play_named_ui(&"ui_page_turn", -3.0, 0.04)
		_play_page_flip(forward, refresh)
	else:
		if is_open and AudioManager:
			AudioManager.play_named_ui(&"ui_page_turn", -3.0, 0.04)
		refresh()


func _get_tab_index(tab_id: String) -> int:
	for i in range(TAB_DEFS.size()):
		if String(TAB_DEFS[i]["id"]) == tab_id:
			return i
	return 0


func _play_page_flip(forward: bool, on_midpoint: Callable) -> void:
	if _flip_tween and _flip_tween.is_running():
		_flip_tween.kill()

	var start_page: Control = right_page if forward else left_page
	var end_page: Control = left_page if forward else right_page
	if start_page.size.x <= 1.0 or end_page.size.x <= 1.0:
		on_midpoint.call()
		return

	# Phase 1: lift the departing page toward the center spine
	page_flip_overlay.visible = true
	page_flip_overlay.position = start_page.position
	page_flip_overlay.size = start_page.size
	page_flip_overlay.pivot_offset = Vector2(0.0 if forward else start_page.size.x, start_page.size.y * 0.5)
	page_flip_overlay.scale = Vector2(1.0, 1.0)
	page_flip_overlay.modulate = Color(1.0, 1.0, 1.0, 0.96)

	_flip_tween = create_tween()
	_flip_tween.set_parallel(true)
	_flip_tween.tween_property(page_flip_overlay, "scale:x", 0.02, 0.11).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	_flip_tween.tween_property(page_flip_overlay, "modulate", Color(0.84, 0.78, 0.67, 0.98), 0.11)

	# Midpoint: swap page content and unfold onto the opposite page
	_flip_tween.chain().tween_callback(func() -> void:
		on_midpoint.call()
		page_flip_overlay.position = end_page.position
		page_flip_overlay.size = end_page.size
		page_flip_overlay.pivot_offset = Vector2(end_page.size.x if forward else 0.0, end_page.size.y * 0.5)
		page_flip_overlay.scale = Vector2(0.02, 1.0)
	)
	_flip_tween.chain().set_parallel(true)
	_flip_tween.tween_property(page_flip_overlay, "scale:x", 1.0, 0.11).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	_flip_tween.tween_property(page_flip_overlay, "modulate", Color(1.0, 1.0, 1.0, 0.0), 0.11)
	_flip_tween.chain().tween_callback(page_flip_overlay.hide)


func select_entry(entry_id: String, push_history: bool = false) -> void:
	if not HerbariumManager:
		return
	var entry: Dictionary = HerbariumManager.get_entry(entry_id)
	if entry.is_empty():
		return
	if push_history and not _selected_entry_id.is_empty() and _selected_entry_id != entry_id:
		_history.append(_selected_entry_id)

	var entry_tab: String = String(entry.get("tab", _current_tab))
	if entry_tab != _current_tab:
		_current_tab = entry_tab
	_selected_entry_id = entry_id
	if HerbariumManager.is_discovered(entry_id):
		HerbariumManager.mark_read(entry_id)
	refresh()


func refresh() -> void:
	if not HerbariumManager:
		return
	_apply_cover_style()
	_refresh_bookmark_tabs()
	_refresh_entry_list()
	_refresh_detail_pane()
	_refresh_footer()


func _has_golden_cover() -> bool:
	return GameState != null and GameState.get_flag("golden_herbarium_cover")


func _apply_cover_style() -> void:
	if not book_frame:
		return
	if _has_golden_cover():
		var gold_cover := StyleBoxFlat.new()
		gold_cover.bg_color = Color(0.36, 0.24, 0.12, 1.0)
		gold_cover.border_width_left = 4
		gold_cover.border_width_top = 4
		gold_cover.border_width_right = 4
		gold_cover.border_width_bottom = 5
		gold_cover.border_color = Color(0.92, 0.75, 0.28, 1.0)
		gold_cover.corner_radius_top_left = 5
		gold_cover.corner_radius_top_right = 5
		gold_cover.corner_radius_bottom_right = 5
		gold_cover.corner_radius_bottom_left = 5
		gold_cover.content_margin_left = 8.0
		gold_cover.content_margin_top = 7.0
		gold_cover.content_margin_right = 8.0
		gold_cover.content_margin_bottom = 9.0
		book_frame.add_theme_stylebox_override("panel", gold_cover)
		if title_label:
			title_label.add_theme_color_override("font_color", Color(0.76, 0.56, 0.12, 1.0))
	else:
		if _default_cover_style != null:
			book_frame.add_theme_stylebox_override("panel", _default_cover_style)
		if title_label:
			title_label.remove_theme_color_override("font_color")


func _make_bookmark_style(base_color: Color, active: bool) -> StyleBoxFlat:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = base_color.lightened(0.12) if active else base_color.darkened(0.15)
	sb.border_width_left = 0
	sb.border_width_top = 2 if active else 1
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.95, 0.85, 0.62, 1.0) if active else base_color.darkened(0.42)
	sb.corner_radius_top_left = 0
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_right = 6
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	return sb


func _build_bookmark_tabs() -> void:
	for child in tabs_vbox.get_children():
		child.queue_free()
	_tab_buttons.clear()

	for tab_def in TAB_DEFS:
		var tab_id: String = String(tab_def["id"])
		var base_color: Color = tab_def["color"]
		var btn: Button = Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		btn.toggle_mode = true
		btn.add_theme_color_override("font_color", Color(0.99, 0.96, 0.89, 1.0))
		btn.add_theme_color_override("font_hover_color", Color(1.0, 0.99, 0.94, 1.0))
		btn.add_theme_color_override("font_pressed_color", Color(1.0, 0.98, 0.90, 1.0))
		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_stylebox_override("normal", _make_bookmark_style(base_color, false))
		btn.add_theme_stylebox_override("hover", _make_bookmark_style(base_color.lightened(0.06), false))
		btn.add_theme_stylebox_override("pressed", _make_bookmark_style(base_color, true))
		btn.pressed.connect(func() -> void: select_tab(tab_id))
		tabs_vbox.add_child(btn)
		_tab_buttons[tab_id] = btn


func _refresh_bookmark_tabs() -> void:
	for tab_def in TAB_DEFS:
		var tab_id: String = String(tab_def["id"])
		var btn: Button = _tab_buttons.get(tab_id) as Button
		if btn == null:
			continue
		var label: String = String(tab_def["fallback"])
		if SkeinManager:
			label = SkeinManager.get_ui_text(String(tab_def["ui_key"]), label)
		var unread: int = HerbariumManager.get_unread_count(tab_id)
		var is_active: bool = (tab_id == _current_tab)
		btn.text = "%s •" % label if unread > 0 else label
		btn.custom_minimum_size = Vector2(118.0 if is_active else 104.0, 34.0)
		btn.set_pressed_no_signal(is_active)
		if is_active and chapter_header_label:
			var ch_tpl: String = SkeinManager.get_ui_text("UI_HERBARIUM_CHAPTER_HEADER", "%s — Field Notes") if SkeinManager else "%s — Field Notes"
			chapter_header_label.text = ch_tpl % label
		if is_active and page_number_label:
			var pg_tpl: String = SkeinManager.get_ui_text("UI_HERBARIUM_PAGE_NUM", "p. %d") if SkeinManager else "p. %d"
			page_number_label.text = pg_tpl % (_get_tab_index(tab_id) + 1)


func _refresh_entry_list() -> void:
	for child in entry_list_vbox.get_children():
		child.queue_free()

	var query: String = search_input.text if search_input else ""
	var entries: Array[Dictionary] = (
		HerbariumManager.search_entries(query, "")
		if not query.strip_edges().is_empty()
		else HerbariumManager.get_entries_for_tab(_current_tab)
	)

	var prog: Dictionary = HerbariumManager.get_tab_progress(_current_tab)
	if not query.strip_edges().is_empty():
		var sr_tpl: String = SkeinManager.get_ui_text("UI_HERBARIUM_SEARCH_RESULTS", "Search Results: %d") if SkeinManager else "Search Results: %d"
		tab_progress_label.text = sr_tpl % entries.size()
	else:
		var pr_tpl: String = SkeinManager.get_ui_text("UI_HERBARIUM_PRESSED_COUNT", "Pressed: %d / %d") if SkeinManager else "Pressed: %d / %d"
		tab_progress_label.text = pr_tpl % [int(prog["discovered"]), int(prog["total"])]

	if entries.is_empty():
		_selected_entry_id = ""
		var empty_lbl: Label = Label.new()
		if query.strip_edges().is_empty():
			if _current_tab == HerbariumManager.TAB_MEMORIES:
				empty_lbl.text = SkeinManager.get_ui_text("UI_HERBARIUM_NO_MEMORIES", "No memories yet.") if SkeinManager else "No memories yet."
			elif _current_tab == HerbariumManager.TAB_PEOPLE:
				empty_lbl.text = "No people recorded yet."
			else:
				empty_lbl.text = SkeinManager.get_ui_text("UI_HERBARIUM_NO_NOTES", "No field notes yet.") if SkeinManager else "No field notes yet."
		else:
			empty_lbl.text = SkeinManager.get_ui_text("UI_HERBARIUM_NO_MATCHES", "No matching entries yet.") if SkeinManager else "No matching entries yet."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		entry_list_vbox.add_child(empty_lbl)
		return

	if _selected_entry_id.is_empty():
		_selected_entry_id = String(entries[0]["id"])
		if HerbariumManager.is_discovered(_selected_entry_id):
			HerbariumManager.mark_read(_selected_entry_id)

	for entry in entries:
		var eid: String = String(entry["id"])
		var discovered: bool = HerbariumManager.is_discovered(eid)
		var is_memory: bool = String(entry.get("tab", "")) == HerbariumManager.TAB_MEMORIES
		var btn: Button = Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.toggle_mode = true
		btn.set_pressed_no_signal(eid == _selected_entry_id)

		if discovered:
			var prefix: String = ""
			if is_memory:
				if HerbariumManager.can_claim_memory(eid):
					prefix = "★ "
				elif HerbariumManager.is_memory_claimed(eid):
					prefix = "✓ "
			elif HerbariumManager.is_unread(eid):
				prefix = "• "
			btn.text = prefix + HerbariumManager.get_entry_title(entry)
		else:
			btn.text = "???"
			btn.modulate = Color(0.72, 0.66, 0.58, 0.85)

		btn.pressed.connect(func() -> void: select_entry(eid, false))
		entry_list_vbox.add_child(btn)


func _refresh_detail_pane() -> void:
	back_button.visible = not _history.is_empty()
	memory_reward_box.visible = false
	links_header.visible = false
	for child in links_flow.get_children():
		child.queue_free()

	if _selected_entry_id.is_empty():
		detail_icon.texture = null
		specimen_frame.visible = false
		if _current_tab == HerbariumManager.TAB_MEMORIES and HerbariumManager.get_entries_for_tab(HerbariumManager.TAB_MEMORIES).is_empty():
			detail_title_label.text = "No Memories Yet"
			detail_subtitle_label.text = ""
			detail_desc_label.text = "Memories are cleared and ready to draft."
		else:
			detail_title_label.text = SkeinManager.get_ui_text("UI_HERBARIUM_SELECT_TITLE", "Select an Entry") if SkeinManager else "Select an Entry"
			detail_subtitle_label.text = ""
			var select_desc: String = "Turn to any pressed page on the left to read its notes."
			detail_desc_label.text = (
				SkeinManager.get_ui_text("UI_HERBARIUM_SELECT_DESC", select_desc)
				if SkeinManager
				else select_desc
			)
		detail_source_header.visible = false
		detail_source_label.text = ""
		return

	var entry: Dictionary = HerbariumManager.get_entry(_selected_entry_id)
	if entry.is_empty():
		return

	var discovered: bool = HerbariumManager.is_discovered(_selected_entry_id)
	var tab_id: String = String(entry.get("tab", ""))
	var is_memory: bool = tab_id == HerbariumManager.TAB_MEMORIES

	detail_icon.texture = HerbariumManager.get_entry_icon(entry) if discovered else null
	specimen_frame.visible = detail_icon.texture != null

	if discovered:
		detail_title_label.text = HerbariumManager.get_entry_title(entry)
		detail_subtitle_label.text = String(entry.get("subtitle", ""))
		detail_desc_label.text = HerbariumManager.get_entry_description(entry)
		detail_source_header.visible = true
		if tab_id == HerbariumManager.TAB_PEOPLE:
			detail_source_header.text = SkeinManager.get_ui_text("UI_HERBARIUM_HEADER_SCHEDULE", "Schedule & Keepsake:") if SkeinManager else "Schedule & Keepsake:"
			detail_source_label.text = HerbariumManager.get_live_schedule_text(_selected_entry_id)
		elif is_memory:
			detail_source_header.text = SkeinManager.get_ui_text("UI_HERBARIUM_HEADER_REWARD", "Chapter Reward:") if SkeinManager else "Chapter Reward:"
			detail_source_label.text = String(entry.get("source", ""))
		elif tab_id == HerbariumManager.TAB_NOTES:
			detail_source_header.text = "Status: Unlocked"
			detail_source_label.text = String(entry.get("source", ""))
		else:
			detail_source_header.text = SkeinManager.get_ui_text("UI_HERBARIUM_HEADER_SOURCE", "Where Found / Uses:") if SkeinManager else "Where Found / Uses:"
			detail_source_label.text = String(entry.get("source", ""))
	else:
		detail_title_label.text = SkeinManager.get_ui_text("UI_HERBARIUM_UNDISCOVERED_TITLE", "??? (Undiscovered)") if SkeinManager else "??? (Undiscovered)"
		var undisc_default: String = "Not yet pressed in this book"
		var undisc_sub: String = (
			SkeinManager.get_ui_text("UI_HERBARIUM_UNDISCOVERED_SUBTITLE", undisc_default)
			if SkeinManager
			else undisc_default
		)
		detail_subtitle_label.text = String(entry.get("subtitle", "")) if is_memory else undisc_sub
		var hint_default: String = "Keep exploring the meadow to discover this entry."
		var fallback_hint: String = (
			SkeinManager.get_ui_text("UI_HERBARIUM_UNDISCOVERED_HINT", hint_default)
			if SkeinManager
			else hint_default
		)
		detail_desc_label.text = String(entry.get("hint", fallback_hint))
		if tab_id == HerbariumManager.TAB_NOTES:
			detail_source_header.visible = true
			detail_source_header.text = "Status:"
			detail_source_label.text = "Found in the world"
		else:
			detail_source_header.visible = false
			detail_source_label.text = ""

	if is_memory:
		memory_reward_box.visible = true
		var prog: Dictionary = HerbariumManager.get_memory_progress(_selected_entry_id)
		var mp_tpl: String = SkeinManager.get_ui_text("UI_HERBARIUM_MEMORY_PROGRESS", "Chapter Progress: %d / %d") if SkeinManager else "Chapter Progress: %d / %d"
		memory_progress_label.text = mp_tpl % [int(prog["current"]), int(prog["total"])]
		var reward_label: String = String(entry.get("reward_label", "Reward"))
		if HerbariumManager.is_memory_claimed(_selected_entry_id):
			var cl_tpl: String = SkeinManager.get_ui_text("UI_HERBARIUM_CLAIM_CLAIMED", "Claimed (%s)") if SkeinManager else "Claimed (%s)"
			claim_reward_button.text = cl_tpl % reward_label
			claim_reward_button.disabled = true
		elif HerbariumManager.can_claim_memory(_selected_entry_id):
			var cr_tpl: String = SkeinManager.get_ui_text("UI_HERBARIUM_CLAIM_READY", "Claim %s") if SkeinManager else "Claim %s"
			claim_reward_button.text = cr_tpl % reward_label
			claim_reward_button.disabled = false
		else:
			var ck_tpl: String = SkeinManager.get_ui_text("UI_HERBARIUM_CLAIM_LOCKED", "Locked (%s)") if SkeinManager else "Locked (%s)"
			claim_reward_button.text = ck_tpl % reward_label
			claim_reward_button.disabled = true

	var links: Array = entry.get("links", [])
	if discovered and not links.is_empty():
		links_header.visible = true
		for link_v in links:
			var target_id: String = String(link_v)
			var target_entry: Dictionary = HerbariumManager.get_entry(target_id)
			if target_entry.is_empty():
				continue
			var chip: Button = Button.new()
			var target_disc: bool = HerbariumManager.is_discovered(target_id)
			chip.text = HerbariumManager.get_entry_title(target_entry) if target_disc else "???"
			chip.pressed.connect(func() -> void: select_entry(target_id, true))
			links_flow.add_child(chip)


func _refresh_footer() -> void:
	var overall: Dictionary = HerbariumManager.get_overall_progress()
	var mem_prog: Dictionary = HerbariumManager.get_tab_progress(HerbariumManager.TAB_MEMORIES)
	var key_label: String = SettingsManager.get_action_key_label(&"toggle_herbarium") if SettingsManager else "J"
	var ft_default: String = "Entries: %d/%d  •  Memories: %d/%d  •  [%s]"
	var ft_tpl: String = (
		SkeinManager.get_ui_text("UI_HERBARIUM_FOOTER", ft_default)
		if SkeinManager
		else ft_default
	)
	footer_label.text = ft_tpl % [
		int(overall["discovered"]),
		int(overall["total"]),
		int(mem_prog["discovered"]),
		int(mem_prog["total"]),
		key_label,
	]
	if _has_golden_cover():
		footer_label.text += "  •  Golden Herbarium Cover"


func _enqueue_toast(message: String, is_memory: bool = false) -> void:
	if not is_inside_tree():
		return
	_toast_queue.append({"message": message, "is_memory": is_memory})
	if not _toast_showing:
		_play_next_toast()


func update_toast_position() -> void:
	if not discovery_toast:
		return
	_connect_clock_hud()
	_connect_inventory_panel()
	var top_y: float = DEFAULT_TOAST_TOP_OFFSET
	if is_instance_valid(_clock_hud) and _clock_hud.visible:
		top_y = _clock_hud.get_notification_anchor_y()
	var toast_height: float = maxf(discovery_toast.get_combined_minimum_size().y, DEFAULT_TOAST_MIN_HEIGHT)
	discovery_toast.offset_top = top_y
	discovery_toast.offset_bottom = top_y + toast_height

	var right_x: float = DEFAULT_TOAST_RIGHT_OFFSET
	if is_instance_valid(_inventory_panel) and _inventory_panel.get("is_open") == true:
		var inv_left: float = (
			float(_inventory_panel.call("get_open_left_offset"))
			if _inventory_panel.has_method("get_open_left_offset")
			else -242.0
		)
		right_x = inv_left - TOAST_INVENTORY_GAP
	discovery_toast.offset_right = right_x
	discovery_toast.offset_left = right_x - DEFAULT_TOAST_WIDTH


func _connect_clock_hud() -> void:
	if is_instance_valid(_clock_hud):
		return
	if not is_inside_tree():
		return
	var hud: ClockHUD = get_tree().get_first_node_in_group("clock_hud") as ClockHUD
	if not hud:
		return
	_clock_hud = hud
	if not _clock_hud.layout_changed.is_connected(update_toast_position):
		_clock_hud.layout_changed.connect(update_toast_position)


func _connect_inventory_panel() -> void:
	if is_instance_valid(_inventory_panel):
		return
	if not is_inside_tree():
		return
	var inv: Control = get_tree().get_first_node_in_group("inventory_panel") as Control
	if not inv:
		return
	_inventory_panel = inv
	if _inventory_panel.has_signal("layout_changed") and not _inventory_panel.layout_changed.is_connected(update_toast_position):
		_inventory_panel.layout_changed.connect(update_toast_position)


func _play_next_toast() -> void:
	if _toast_queue.is_empty() or not is_inside_tree():
		_toast_showing = false
		discovery_toast.visible = false
		return

	_toast_showing = true
	var item: Dictionary = _toast_queue.pop_front()
	var is_memory: bool = bool(item.get("is_memory", false))
	toast_label.text = String(item.get("message", ""))

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	if is_memory:
		sb.bg_color = Color(0.988, 0.945, 0.808, 0.98)
		sb.border_color = Color(0.753, 0.561, 0.176, 1.0)
	else:
		sb.bg_color = Color(0.953, 0.914, 0.820, 0.97)
		sb.border_color = Color(0.451, 0.318, 0.231, 1.0)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_right = 2
	sb.border_width_bottom = 2
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_right = 4
	sb.corner_radius_bottom_left = 4
	sb.content_margin_left = 12.0
	sb.content_margin_top = 7.0
	sb.content_margin_right = 12.0
	sb.content_margin_bottom = 7.0
	discovery_toast.add_theme_stylebox_override("panel", sb)
	update_toast_position()

	discovery_toast.visible = true
	discovery_toast.modulate.a = 0.0

	if _toast_tween:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(discovery_toast, "modulate:a", 1.0, 0.2)
	_toast_tween.tween_interval(3.0 if is_memory else 2.5)
	_toast_tween.tween_property(discovery_toast, "modulate:a", 0.0, 0.35)
	_toast_tween.tween_callback(_play_next_toast)


func _on_herbarium_unlocked() -> void:
	var key_label: String = SettingsManager.get_action_key_label(&"toggle_herbarium") if SettingsManager else "J"
	var unlock_default: String = "Herbarium Unlocked! Press [%s] to open."
	var tpl: String = (
		SkeinManager.get_ui_text("UI_HERBARIUM_TOAST_UNLOCKED", unlock_default)
		if SkeinManager
		else unlock_default
	)
	_enqueue_toast(tpl % key_label, false)
	if is_open:
		refresh()


func _on_entry_discovered(entry_id: String, silent: bool) -> void:
	if not silent and HerbariumManager and HerbariumManager.is_unlocked():
		var entry: Dictionary = HerbariumManager.get_entry(entry_id)
		if not entry.is_empty():
			var tpl: String = SkeinManager.get_ui_text("UI_HERBARIUM_TOAST_UPDATED", "Herbarium Updated: %s") if SkeinManager else "Herbarium Updated: %s"
			_enqueue_toast(tpl % HerbariumManager.get_entry_title(entry), false)
	if is_open:
		refresh()


func _on_memory_unlocked(memory_id: String) -> void:
	if not HerbariumManager or not HerbariumManager.is_unlocked():
		return
	var entry: Dictionary = HerbariumManager.get_entry(memory_id)
	if entry.is_empty():
		return
	var key_label: String = SettingsManager.get_action_key_label(&"toggle_herbarium") if SettingsManager else "J"
	var tpl: String = SkeinManager.get_ui_text("UI_HERBARIUM_TOAST_MEMORY", "★ Memory Unlocked: %s ([%s])") if SkeinManager else "★ Memory Unlocked: %s ([%s])"
	_enqueue_toast(tpl % [HerbariumManager.get_entry_title(entry), key_label], true)
	if is_open:
		refresh()


func _on_state_changed() -> void:
	if is_open:
		refresh()


func _on_flag_changed(flag_name: String, _value: bool) -> void:
	if flag_name == "golden_herbarium_cover":
		_apply_cover_style()
		if is_open:
			_refresh_footer()


func _on_search_changed(_new_text: String) -> void:
	refresh()


func _on_back_pressed() -> void:
	if _history.is_empty():
		return
	var prev_id: String = _history.pop_back()
	select_entry(prev_id, false)


func _on_claim_reward_pressed() -> void:
	if HerbariumManager and not _selected_entry_id.is_empty():
		if HerbariumManager.claim_memory(_selected_entry_id):
			refresh()


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI
