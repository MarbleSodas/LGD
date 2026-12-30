class_name DandeloonEndingPanel
extends PanelContainer

## Somber, peaceful twilight-gold ending panel triggered upon completing the Dandeloon.
## Animates a softly rising Dandeloon silhouette with slow drifting dandelion seeds,
## fades in the `dandeloon_ending` lines (preferring SkeinManager when loaded),
## unlocks Memory 10, and lets Vera continue dreaming or return to the title screen.

signal panel_closed

const ENDING_DIALOGUE_ID: String = "dandeloon_ending"
const ENDING_DIALOGUE_PATH: String = "res://resources/dialogues/dandeloon_ending.tres"
const START_MENU_SCENE_PATH: String = "res://scenes/start_menu/start_menu.tscn"
const SEED_COUNT: int = 20
const MAX_SKEIN_LINES: int = 24

const SKY_TOP_COLOR := Color(0.20, 0.25, 0.35, 0.98)
const SKY_MID_COLOR := Color(0.39, 0.38, 0.46, 0.98)
const SKY_HORIZON_COLOR := Color(0.76, 0.62, 0.44, 0.98)

@onready var seed_layer: Control = %SeedLayer
@onready var dandeloon_rect: TextureRect = %DandeloonRect
@onready var story_label: RichTextLabel = %StoryLabel
@onready var reward_label: Label = %RewardLabel
@onready var continue_button: Button = %ContinueButton
@onready var title_button: Button = %ReturnTitleButton

var is_open: bool = false

var _game_ui: GameUI = null
var _seeds: Array[Dictionary] = []
var _bob_time: float = 0.0
var _dandeloon_base_y: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("dandeloon_ending_panel")
	visible = false
	_rng.randomize()
	_init_seeds()
	if seed_layer:
		seed_layer.draw.connect(_on_seed_layer_draw)
	continue_button.pressed.connect(close)
	title_button.pressed.connect(_on_return_to_title_pressed)
	if dandeloon_rect:
		_dandeloon_base_y = dandeloon_rect.position.y
	_populate_story_lines()
	_resolve_game_ui()


func _exit_tree() -> void:
	if is_open:
		is_open = false
		if _game_ui:
			_game_ui.set_modal_presentation(false)


func _process(delta: float) -> void:
	if not is_open:
		return
	_bob_time += delta
	if dandeloon_rect:
		dandeloon_rect.position.y = _dandeloon_base_y + sin(_bob_time * 0.75) * 4.0
	_update_seeds(delta)
	if seed_layer:
		seed_layer.queue_redraw()


func open() -> void:
	is_open = true
	visible = true
	_bob_time = 0.0
	_resolve_game_ui()
	if _game_ui:
		_game_ui.set_modal_presentation(true)
	_populate_story_lines()
	_unlock_ending_milestones()
	_play_rise_animation()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	if _game_ui:
		_game_ui.set_modal_presentation(false)
	panel_closed.emit()


func _unlock_ending_milestones() -> void:
	if GameState != null:
		GameState.set_flag("dandeloon_built", true)
		GameState.set_flag("golden_herbarium_cover", true)
	if HerbariumManager != null:
		HerbariumManager.discover_entry("struct_dandeloon", true)
		if (
			HerbariumManager.has_method("get_entry")
			and not HerbariumManager.get_entry("mem_10").is_empty()
			and HerbariumManager.has_method("is_memory_unlocked")
		):
			HerbariumManager.is_memory_unlocked("mem_10")
	if reward_label:
		reward_label.text = "Golden Herbarium Cover & Ending Keepsake Unlocked!"


func _populate_story_lines() -> void:
	if story_label == null:
		return
	var skein_lines: PackedStringArray = _load_skein_lines()
	if not skein_lines.is_empty():
		story_label.text = "\n\n".join(skein_lines)
		return
	var res: DialogueResource = load(ENDING_DIALOGUE_PATH) as DialogueResource
	if res == null:
		story_label.text = "The Dandeloon drifts softly into a quiet twilight sky."
		return
	var default_speaker: String = res.speaker_name
	var lines: PackedStringArray = PackedStringArray()
	for entry in res.entries:
		if entry == null:
			continue
		var speaker: String = entry.speaker_override if not entry.speaker_override.is_empty() else default_speaker
		lines.append("[b]%s:[/b] %s" % [speaker, entry.text])
	story_label.text = "\n\n".join(lines)


func _load_skein_lines() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	if SkeinManager == null or not SkeinManager.is_loaded():
		return lines
	if not SkeinManager.has_flow(ENDING_DIALOGUE_ID):
		return lines
	var story: SkeinStory = SkeinManager.create_story(ENDING_DIALOGUE_ID)
	if story == null:
		return lines
	var beat: Dictionary = story.start()
	for _i in range(MAX_SKEIN_LINES):
		if String(beat.get("kind", "")) != "line":
			break
		var text: String = String(beat.get("text", "")).strip_edges()
		if not text.is_empty():
			var raw_speaker: String = String(beat.get("speaker", ""))
			if raw_speaker.is_empty():
				lines.append(text)
			else:
				var speaker_name: String = SkeinManager.get_character_name(raw_speaker, raw_speaker)
				lines.append("[b]%s:[/b] %s" % [speaker_name, text])
		var choices: Array = beat.get("choices", [])
		if choices.is_empty():
			break
		beat = story.choose(0)
	return lines


func _play_rise_animation() -> void:
	if dandeloon_rect != null:
		var start_y: float = _dandeloon_base_y + 24.0
		dandeloon_rect.position.y = start_y
		dandeloon_rect.modulate = Color(1.0, 0.96, 0.88, 0.0)
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.tween_property(
			dandeloon_rect,
			"position:y",
			_dandeloon_base_y,
			2.2
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(dandeloon_rect, "modulate:a", 0.92, 1.8)
	if story_label != null:
		story_label.modulate.a = 0.0
		var text_tw: Tween = create_tween()
		text_tw.tween_interval(0.35)
		text_tw.tween_property(story_label, "modulate:a", 1.0, 1.4).set_trans(Tween.TRANS_SINE)


func _init_seeds() -> void:
	_seeds.clear()
	for _i in range(SEED_COUNT):
		_seeds.append({
			"x": _rng.randf(),
			"y": _rng.randf(),
			"speed": _rng.randf_range(0.018, 0.052),
			"drift": _rng.randf_range(-0.018, 0.018),
			"phase": _rng.randf() * TAU,
			"size": _rng.randf_range(1.6, 3.2),
			"alpha": _rng.randf_range(0.38, 0.68),
		})


func _update_seeds(delta: float) -> void:
	for s in _seeds:
		var y: float = float(s["y"]) - float(s["speed"]) * delta
		var x: float = float(s["x"]) + (float(s["drift"]) + sin(_bob_time * 0.6 + float(s["phase"])) * 0.012) * delta
		if y < -0.05:
			y = 1.05
			x = _rng.randf()
		if x < -0.05:
			x = 1.05
		elif x > 1.05:
			x = -0.05
		s["x"] = x
		s["y"] = y


func _on_seed_layer_draw() -> void:
	if seed_layer == null:
		return
	var sz: Vector2 = seed_layer.size
	_draw_twilight_sky(sz)
	for s in _seeds:
		var pos := Vector2(float(s["x"]) * sz.x, float(s["y"]) * sz.y)
		var r: float = float(s["size"])
		var a: float = float(s["alpha"])
		seed_layer.draw_circle(pos, r, Color(0.98, 0.94, 0.84, a))
		seed_layer.draw_line(
			pos,
			pos + Vector2(sin(_bob_time * 0.5 + float(s["phase"])) * 1.5, r * 2.4),
			Color(0.92, 0.84, 0.66, a * 0.65),
			1.0
		)


func _draw_twilight_sky(sz: Vector2) -> void:
	var bands: int = 24
	var band_h: float = sz.y / float(bands)
	for i in range(bands):
		var t: float = float(i) / float(maxi(1, bands - 1))
		var col: Color = (
			SKY_TOP_COLOR.lerp(SKY_MID_COLOR, t * 2.0)
			if t < 0.5
			else SKY_MID_COLOR.lerp(SKY_HORIZON_COLOR, (t - 0.5) * 2.0)
		)
		seed_layer.draw_rect(Rect2(0.0, float(i) * band_h, sz.x, band_h + 1.0), col, true)


func _on_return_to_title_pressed() -> void:
	close()
	var world: Node = get_tree().current_scene
	if world and world.has_method("save_and_return_to_menu"):
		world.save_and_return_to_menu()
	else:
		get_tree().change_scene_to_file(START_MENU_SCENE_PATH)


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI
