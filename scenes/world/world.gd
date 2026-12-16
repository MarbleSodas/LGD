@tool
extends Node2D

const TREE_RES = preload("res://resources/buildables/tree.tres")
const MUSHROOM_RES = preload("res://resources/buildables/mushroom_plant.tres")
const STONE_RES = preload("res://resources/buildables/stone_deposit.tres")
const INTRO_DIALOGUE_RES = preload("res://resources/dialogues/intro_awakening.tres")
const WATER_TILE_TEXTURE = preload("res://assets/world/WaterTile.png")
const GRASS_TILE_TEXTURE = preload("res://assets/world/Grass_0.png")

const AUTO_SAVE_INTERVAL: float = 60.0
const SCENE_START_MENU: String = "res://scenes/start_menu/start_menu.tscn"

# Starter resource positions (tile coordinates)
@export var starter_trees: Array[Vector2i] = [
	Vector2i(-20, 43),
	Vector2i(23, 6),
	Vector2i(-3, 25),
	Vector2i(24, 56),
	Vector2i(8, 2)
]:
	set(value):
		starter_trees = value
		queue_redraw()

@export var starter_mushrooms: Array[Vector2i] = [
	Vector2i(24, 30),
	Vector2i(2, 6),
	Vector2i(-14, -15)
]:
	set(value):
		starter_mushrooms = value
		queue_redraw()

@export var starter_stone_deposits: Array[Vector2i] = [
	Vector2i(14, 5),
	Vector2i(30, -42),
	Vector2i(-20, 20)
]:
	set(value):
		starter_stone_deposits = value
		queue_redraw()

@onready var ui_layer: GameUI = $UI
@onready var player: CharacterBody2D = get_node_or_null("YSortRoot/Hana") as CharacterBody2D

var auto_save_timer: Timer

func _ready() -> void:
	if Engine.is_editor_hint():
		return

	var is_new_world: bool = true

	# Load game data if we have a current world
	if GameState.current_world_id != "":
		if SaveManager.load_game(GameState.current_world_id):
			is_new_world = false
			print("Loaded world: ", GameState.current_world_name)
		else:
			# If load fails (new world or corrupted), ensure we start with clean state
			print("New world or load failed: Resetting game state.")
			SaveManager.reset_game_state()
			is_new_world = true
	else:
		print("No world context (playtest mode?)")

	# Spawn starter resources for new worlds (deferred to ensure PlantingSystem is ready)
	if is_new_world:
		call_deferred("_spawn_starter_resources")
		call_deferred("_play_intro")

	# Setup auto-save
	auto_save_timer = Timer.new()
	auto_save_timer.wait_time = AUTO_SAVE_INTERVAL
	auto_save_timer.autostart = true
	auto_save_timer.timeout.connect(_on_auto_save)
	add_child(auto_save_timer)

	# Connect quit notification
	get_tree().set_auto_accept_quit(false)
	_setup_world_environment()

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_clamp_player_to_land()

func _setup_world_environment() -> void:
	_create_backdrop("WaterBackdrop", WATER_TILE_TEXTURE, WorldBounds.WORLD_RECT_PIXELS, -100)
	_create_backdrop("GrassBackdrop", GRASS_TILE_TEXTURE, WorldBounds.LAND_RECT_PIXELS, -99)
	_create_water_boundary()
	_apply_camera_limits()
	_clamp_player_to_land()

func _create_backdrop(node_name: String, texture: Texture2D, rect: Rect2, z_index_value: int) -> void:
	if has_node(node_name):
		return

	var backdrop := Sprite2D.new()
	backdrop.name = node_name
	backdrop.texture = texture
	backdrop.centered = false
	backdrop.position = rect.position
	backdrop.region_enabled = true
	backdrop.region_rect = Rect2(Vector2.ZERO, rect.size)
	backdrop.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	backdrop.z_index = z_index_value
	add_child(backdrop)

func _create_water_boundary() -> void:
	if has_node("WaterBoundary"):
		return

	var body := StaticBody2D.new()
	body.name = "WaterBoundary"
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)

	var wall_data: Array[Dictionary] = [
		{"position": Vector2(0, -7968), "size": Vector2(16000, 32)},
		{"position": Vector2(0, 7968), "size": Vector2(16000, 32)},
		{"position": Vector2(-7968, 0), "size": Vector2(32, 16000)},
		{"position": Vector2(7968, 0), "size": Vector2(32, 16000)},
	]

	for data in wall_data:
		var shape := RectangleShape2D.new()
		shape.size = data["size"]
		var collision := CollisionShape2D.new()
		collision.shape = shape
		collision.position = data["position"]
		body.add_child(collision)

func _apply_camera_limits() -> void:
	if player == null:
		return
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		return
	camera.limit_left = int(WorldBounds.WORLD_RECT_PIXELS.position.x)
	camera.limit_top = int(WorldBounds.WORLD_RECT_PIXELS.position.y)
	camera.limit_right = int(WorldBounds.WORLD_RECT_PIXELS.end.x)
	camera.limit_bottom = int(WorldBounds.WORLD_RECT_PIXELS.end.y)

func _clamp_player_to_land() -> void:
	if player != null and is_instance_valid(player):
		player.global_position = WorldBounds.clamp_land_position(player.global_position)

func _spawn_starter_resources() -> void:
	var planting_system: PlantingSystem = $PlantingSystem
	if not planting_system:
		push_error("PlantingSystem not found, cannot spawn starter resources")
		return

	# Spawn trees
	for tile_coords in starter_trees:
		planting_system.plant_item_at(tile_coords, "tree")

	# Spawn mushrooms
	for tile_coords in starter_mushrooms:
		planting_system.plant_item_at(tile_coords, "mushroom_plant")

	# Spawn stone deposits
	for tile_coords in starter_stone_deposits:
		planting_system.plant_item_at(tile_coords, "stone_deposit")

func _play_intro() -> void:
	if not ui_layer:
		push_error("UI layer not found, cannot play intro")
		return

	var overlay: Control = ui_layer.get_node_or_null("IntroFadeOverlay")
	if not overlay:
		push_error("IntroFadeOverlay not found in UI layer")
		return

	# Start with full opacity
	overlay.visible = true
	overlay.modulate.a = 1.0

	# Start dialogue immediately
	DialogueManager.start_dialogue(INTRO_DIALOGUE_RES)

	# Listen for specific line to trigger fade
	# Using CONNECT_ONE_SHOT to ensure it only happens once
	if not DialogueManager.line_started.is_connected(_on_intro_line_started):
		DialogueManager.line_started.connect(_on_intro_line_started.bind(overlay), CONNECT_ONE_SHOT)

	# Hide overlay when dialogue finishes (safeguard)
	DialogueManager.dialogue_finished.connect(func():
		overlay.visible = false
		if DialogueManager.line_started.is_connected(_on_intro_line_started):
			DialogueManager.line_started.disconnect(_on_intro_line_started)
	, CONNECT_ONE_SHOT)

func _on_intro_line_started(index: int, overlay: Control) -> void:
	# Trigger fade on the second line (index 1)
	# Lines: 0="...", 1="Where... am I?", 2="I should look around."
	if index == 1:
		var tween: Tween = create_tween()
		tween.tween_property(overlay, "modulate:a", 0.0, 1.5)
		# Re-connect for subsequent lines if needed? No, purely one-shot for now.
		# If we wanted multi-stage fade, we'd need more logic.


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_and_quit()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if ui_layer and ui_layer.handle_cancel_request():
			get_viewport().set_input_as_handled()

func _on_auto_save() -> void:
	if GameState.current_world_id != "":
		SaveManager.save_game(GameState.current_world_id)
		print("Auto-saved world")

func _save_and_quit() -> void:
	if GameState.current_world_id != "":
		SaveManager.save_game(GameState.current_world_id)
	get_tree().quit()

func _return_to_menu() -> void:
	if GameState.current_world_id != "":
		SaveManager.save_game(GameState.current_world_id)

	GameState.clear_current_world()
	get_tree().change_scene_to_file(SCENE_START_MENU)

func _draw() -> void:
	if not Engine.is_editor_hint():
		return

	# Default tile size (32x32) as in PlantingSystem
	var tile_size = Vector2(32, 32)

	_draw_resources(starter_trees, TREE_RES, tile_size)
	_draw_resources(starter_mushrooms, MUSHROOM_RES, tile_size)
	_draw_resources(starter_stone_deposits, STONE_RES, tile_size)

func _draw_resources(coords_list: Array[Vector2i], item: Resource, tile_size: Vector2) -> void:
	if not item or not item.preview_texture:
		return

	var tex = item.preview_texture
	var hframes = item.preview_hframes if "preview_hframes" in item else 1
	var frame = item.preview_frame if "preview_frame" in item else 0
	var offset = item.placement_offset if "placement_offset" in item else Vector2.ZERO
	var preview_offset = item.preview_offset if "preview_offset" in item else Vector2.ZERO

	var frame_w = float(tex.get_width()) / float(hframes)
	var frame_h = float(tex.get_height())

	var src_rect = Rect2(frame * frame_w, 0, frame_w, frame_h)

	for coords in coords_list:
		# Map center
		var pos = Vector2(coords) * tile_size + (tile_size / 2.0)

		# Center texture on pos, apply offsets
		var dest_pos = pos + offset + preview_offset - Vector2(frame_w / 2.0, frame_h / 2.0)

		draw_texture_rect_region(tex, Rect2(dest_pos, Vector2(frame_w, frame_h)), src_rect, Color(1, 1, 1, 0.8))
