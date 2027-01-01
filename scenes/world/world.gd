# gdlint: disable=max-file-lines
@tool
extends Node2D

const TREE_RES = preload("res://resources/buildables/tree.tres")
const MUSHROOM_RES = preload("res://resources/buildables/mushroom_plant.tres")
const STONE_RES = preload("res://resources/buildables/stone_deposit.tres")
const INTRO_DIALOGUE_RES = preload("res://resources/dialogues/intro_awakening.tres")
const WATER_TILE_TEXTURE = preload("res://assets/world/WaterTile.png")
const GRASS_TILE_TEXTURE = preload("res://assets/world/Grass_0.png")
const ResourceRingGeneratorScript = preload("res://scripts/world/resource_ring_generator.gd")
const COTTAGE_INTERIOR_SCENE = preload("res://scenes/world/cottage_interior.tscn")
const BUCEES_STORE_INTERIOR_SCENE = preload("res://scenes/world/bucees_store_interior.tscn")
const COTTAGE_BASEMENT_SCENE = preload("res://scenes/world/cottage_basement.tscn")
const ELIAS_SCENE = preload("res://scenes/entities/npcs/elias.tscn")
const BARNABY_SCENE = preload("res://scenes/entities/npcs/barnaby.tscn")
const WORLD_PICKUP_SCENE = preload("res://scenes/entities/world_pickup.tscn")
const HydrationOverlayScript = preload("res://scripts/systems/hydration_overlay.gd")
const PARENTS_ABSENCE_DIALOGUE_PATH: String = "res://resources/dialogues/parents_absence_note.tres"
const ELIAS_ARRIVAL_DIALOGUE_PATH: String = "res://resources/dialogues/elias_arrival_cutscene.tres"
const ELIAS_SPAWN_POS: Vector2 = Vector2(295.0 * 32.0 - 128.0, 0.0)
const BARNABY_SPAWN_POS: Vector2 = Vector2(14.0 * 32.0, 9.0 * 32.0)
const FIREFLY_PETAL_TILES: Array[Vector2i] = [
	Vector2i(-10, -2),
	Vector2i(-19, 10),
	Vector2i(-10, 14),
]
const COTTAGE_FADE_DURATION: float = 0.22
const COTTAGE_FADE_COLOR: Color = Color(0.14, 0.10, 0.08, 1.0)

const AUTO_SAVE_INTERVAL: float = 60.0
const SCENE_START_MENU: String = "res://scenes/start_menu/start_menu.tscn"
const CIRCULAR_LAND_SHADER_CODE: String = """
shader_type canvas_item;
uniform vec2 rect_size = vec2(15360.0, 15360.0);
uniform float radius_px = 7680.0;
varying vec2 v_local_px;
void vertex() {
	v_local_px = VERTEX - rect_size * 0.5;
}
void fragment() {
	if (length(v_local_px) > radius_px) {
		discard;
	}
	COLOR = texture(TEXTURE, UV);
}
"""

# Starter resource positions (tile coordinates) near Home Meadow (10, 6).
# Trees and mushrooms are obtained through the questline; stone deposits spawn in concentric rings.
@export var starter_trees: Array[Vector2i] = []:
	set(value):
		starter_trees = value
		queue_redraw()

@export var starter_mushrooms: Array[Vector2i] = []:
	set(value):
		starter_mushrooms = value
		queue_redraw()

@export var starter_stone_deposits: Array[Vector2i] = [
	Vector2i(10, -10),
	Vector2i(23, -8),
	Vector2i(28, 6),
	Vector2i(23, 19),
	Vector2i(10, 21),
	Vector2i(-3, 19),
	Vector2i(-3, -8)
]:
	set(value):
		starter_stone_deposits = value
		queue_redraw()

var _pond_rects: Array[Rect2i] = []
var _pond_cells: Array[Vector2i] = []
var _stream_cells: Array[Vector2i] = []

@onready var ui_layer: GameUI = get_node_or_null("UI") as GameUI
@onready var ysort_root: Node2D = get_node_or_null("YSortRoot") as Node2D
@onready var player: CharacterBody2D = get_node_or_null("YSortRoot/Hana") as CharacterBody2D
@onready var glider: Node = get_node_or_null("YSortRoot/Glider")

var is_inside_cottage: bool = false
var cottage_interior: CottageInterior = null
var _active_cottage: CozyCottage = null
var is_inside_store: bool = false
var bucees_store_interior: BuceesStoreInterior = null
var _active_store: BuceesStore = null
var is_inside_basement: bool = false
var cottage_basement: CottageBasement = null
var _hydration_overlay: HydrationOverlay = null
var _elias_npc: Node2D = null
var _barnaby_npc: Node2D = null
var _pickups_root: Node2D = null
var _last_firefly_active: bool = false
var _exterior_return_pos: Vector2 = Vector2.ZERO
var _is_cottage_transitioning: bool = false
var _transition_fade_layer: CanvasLayer = null
var _transition_fade_rect: ColorRect = null
var _daytime_modulate: CanvasModulate = null
var _occlusion_fader: PlayerOcclusionFader = null
var _world_soundscape: WorldSoundscape = null
var _ambient_life: AmbientLifeLayer = null
var auto_save_timer: Timer = null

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
	else:
		call_deferred("_ensure_world_resource_rings")

	# Connect quit notification
	get_tree().set_auto_accept_quit(false)
	_sync_playground_state(false)
	_setup_world_environment()
	_setup_hydration_overlay()
	_setup_story_npcs()
	_connect_ui_panels()

	if glider and glider.has_signal("schedule_phase_changed"):
		if not glider.schedule_phase_changed.is_connected(_on_glider_schedule_changed):
			glider.schedule_phase_changed.connect(_on_glider_schedule_changed)
	if glider and glider.has_signal("door_entered_cottage"):
		if not glider.door_entered_cottage.is_connected(_on_glider_door_entered):
			glider.door_entered_cottage.connect(_on_glider_door_entered)
	if glider and glider.has_signal("door_exited_cottage"):
		if not glider.door_exited_cottage.is_connected(_on_glider_door_exited):
			glider.door_exited_cottage.connect(_on_glider_door_exited)

	if TimeManager:
		if not TimeManager.day_started.is_connected(_on_day_started):
			TimeManager.day_started.connect(_on_day_started)
		if not TimeManager.time_changed.is_connected(_on_time_changed):
			TimeManager.time_changed.connect(_on_time_changed)
		if not TimeManager.time_system_unlocked.is_connected(_on_time_system_unlocked):
			TimeManager.time_system_unlocked.connect(_on_time_system_unlocked)
		if not TimeManager.time_state_loaded.is_connected(_sync_pre_day_autosave):
			TimeManager.time_state_loaded.connect(_sync_pre_day_autosave)
		if not TimeManager.event_triggered.is_connected(_on_calendar_event_triggered):
			TimeManager.event_triggered.connect(_on_calendar_event_triggered)
	if GameState and not GameState.flag_changed.is_connected(_on_flag_changed):
		GameState.flag_changed.connect(_on_flag_changed)
	var planting_system: PlantingSystem = get_node_or_null("PlantingSystem") as PlantingSystem
	if planting_system and not planting_system.buildable_placed.is_connected(_on_buildable_placed):
		planting_system.buildable_placed.connect(_on_buildable_placed)
	_setup_daytime_lighting()
	_setup_player_occlusion_fader()
	_setup_soundscape_and_ambient_life()
	_setup_pre_day_autosave()
	call_deferred("_sync_world_pickups")
	call_deferred("_check_mouse_union_flag")

func _setup_world_environment() -> void:
	_create_backdrop("WaterBackdrop", WATER_TILE_TEXTURE, WorldBounds.WORLD_RECT_PIXELS, -100)
	var grass_backdrop: Sprite2D = _create_backdrop("GrassBackdrop", GRASS_TILE_TEXTURE, WorldBounds.LAND_RECT_PIXELS, -99)
	if grass_backdrop != null:
		var shader := Shader.new()
		shader.code = CIRCULAR_LAND_SHADER_CODE
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("rect_size", WorldBounds.LAND_RECT_PIXELS.size)
		mat.set_shader_parameter("radius_px", WorldBounds.LAND_RADIUS_PIXELS)
		grass_backdrop.material = mat
	_dress_home_meadow()
	_create_water_boundary()
	_create_pond_collisions()
	_apply_camera_limits()
	_clamp_player_to_land()

func _dress_home_meadow() -> void:
	var ground: TileMapLayer = get_node_or_null("TileMapLayer") as TileMapLayer
	var decals: TileMapLayer = get_node_or_null("GroundDecals") as TileMapLayer
	if ground == null:
		return

	ground.clear()
	if decals != null:
		decals.clear()

	# Deterministic seeded variation across the Home Meadow island (Hana at (10, 6), Glider at (11, 6))
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261225

	var land: Rect2i = WorldBounds.LAND_RECT_TILES
	# Dress the active Home Meadow hub & resource-ring area (O(1) backdrops cover the full 240-tile radius)
	var meadow_rect: Rect2i = Rect2i(-20, -20, 60, 52).intersection(land)

	# Fill Home Meadow hub with the 4 Meadow Grass variants
	for y in range(meadow_rect.position.y, meadow_rect.end.y):
		for x in range(meadow_rect.position.x, meadow_rect.end.x):
			var roll: float = rng.randf()
			var variant_x: int = 0
			if roll < 0.16:
				variant_x = 1
			elif roll < 0.28:
				variant_x = 2
			elif roll < 0.35:
				variant_x = 3
			ground.set_cell(Vector2i(x, y), 0, Vector2i(variant_x, 0))

	# Small non-traversable ponds scattered across the flat land for water access
	var world_seed: int = _get_world_seed()
	_pond_rects = ResourceRingGeneratorScript.generate_ponds(world_seed)
	_pond_cells.clear()
	var pond_lookup: Dictionary = {}
	for pond_rect in _pond_rects:
		# Ensure grass surrounds each distant pond so terrain autotiling forms clean banks
		for y in range(pond_rect.position.y - 1, pond_rect.end.y + 1):
			for x in range(pond_rect.position.x - 1, pond_rect.end.x + 1):
				var surround := Vector2i(x, y)
				if ground.get_cell_source_id(surround) == -1:
					ground.set_cell(surround, 0, Vector2i(0, 0))
		for y in range(pond_rect.position.y, pond_rect.end.y):
			for x in range(pond_rect.position.x, pond_rect.end.x):
				var cell := Vector2i(x, y)
				_pond_cells.append(cell)
				pond_lookup[cell] = true
	ground.set_cells_terrain_connect(_pond_cells, 0, 2, false)
	WorldBounds.set_pond_tiles(_pond_cells)

	# West Stream flowing west of Sanctuary
	_stream_cells = ResourceRingGeneratorScript.generate_west_stream()
	for stream_cell in _stream_cells:
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var surround: Vector2i = stream_cell + Vector2i(dx, dy)
				if ground.get_cell_source_id(surround) == -1:
					ground.set_cell(surround, 0, Vector2i(0, 0))
	ground.set_cells_terrain_connect(_stream_cells, 0, 2, false)
	WorldBounds.set_stream_tiles(_stream_cells)

	if decals != null:
		# Subtle pebble/stone ground decals around each stone deposit in the starter stone ring
		var stone_halo_cells: Dictionary = {}
		var stone_decal_cols: Array[int] = [2, 4, 6]
		for deposit in starter_stone_deposits:
			for dy in range(-2, 3):
				for dx in range(-3, 4):
					if dy == 0 and abs(dx) <= 1:
						continue
					var cell := deposit + Vector2i(dx, dy)
					if not land.has_point(cell) or pond_lookup.has(cell):
						continue
					if rng.randf() < 0.22:
						var col: int = stone_decal_cols[rng.randi_range(0, stone_decal_cols.size() - 1)]
						decals.set_cell(cell, 0, Vector2i(col, 4))
						stone_halo_cells[cell] = true

		# Sparse cozy meadow decals (dandelions, clover, pebbles, wildflowers, leaves) across Home Meadow
		for y in range(meadow_rect.position.y + 1, meadow_rect.end.y - 1):
			for x in range(meadow_rect.position.x + 1, meadow_rect.end.x - 1):
				var cell := Vector2i(x, y)
				if stone_halo_cells.has(cell) or pond_lookup.has(cell):
					continue
				if rng.randf() < 0.08:
					var decal_col: int = rng.randi_range(0, 7)
					decals.set_cell(cell, 0, Vector2i(decal_col, 4))

	var planting_system: PlantingSystem = get_node_or_null("PlantingSystem") as PlantingSystem
	if planting_system != null:
		planting_system.sync_occupied_ground_tiles()

func _create_backdrop(node_name: String, texture: Texture2D, rect: Rect2, z_index_value: int) -> Sprite2D:
	if has_node(node_name):
		return get_node(node_name) as Sprite2D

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
	return backdrop

func _create_water_boundary() -> void:
	if has_node("WaterBoundary"):
		return

	var body := StaticBody2D.new()
	body.name = "WaterBoundary"
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)

	# 64-segment circular ocean boundary matching WorldBounds.LAND_RADIUS_PIXELS
	var segments: int = 64
	var radius: float = WorldBounds.LAND_RADIUS_PIXELS
	for i in range(segments):
		var a0: float = TAU * float(i) / float(segments)
		var a1: float = TAU * float(i + 1) / float(segments)
		var seg := SegmentShape2D.new()
		seg.a = Vector2(cos(a0) * radius, sin(a0) * radius)
		seg.b = Vector2(cos(a1) * radius, sin(a1) * radius)
		var collision := CollisionShape2D.new()
		collision.shape = seg
		body.add_child(collision)

func _create_pond_collisions() -> void:
	if has_node("PondCollisions"):
		get_node("PondCollisions").queue_free()

	var body := StaticBody2D.new()
	body.name = "PondCollisions"
	body.collision_layer = 1
	body.collision_mask = 1
	add_child(body)

	var tile_sz: float = float(WorldBounds.TILE_SIZE)
	for pond_rect in _pond_rects:
		var shape := RectangleShape2D.new()
		shape.size = Vector2(pond_rect.size) * tile_sz
		var collision := CollisionShape2D.new()
		collision.shape = shape
		collision.position = (Vector2(pond_rect.position) + Vector2(pond_rect.size) * 0.5) * tile_sz
		body.add_child(collision)

func _get_world_seed() -> int:
	return GameState.current_world_id.hash() if GameState.current_world_id != "" else 20261226

func _apply_camera_limits() -> void:
	if player == null:
		return
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		return
	var bounds: Rect2 = WorldBounds.get_full_world_rect_pixels()
	camera.limit_left = int(bounds.position.x)
	camera.limit_top = int(bounds.position.y)
	camera.limit_right = int(bounds.end.x)
	camera.limit_bottom = int(bounds.end.y)

func _clamp_player_to_land() -> void:
	if player != null and is_instance_valid(player):
		player.global_position = WorldBounds.clamp_land_position(player.global_position)


# ------------------------------------------------------------------------------
# Cozy Cottage Interior & Glider Indoor/Outdoor Sync
# ------------------------------------------------------------------------------

const COTTAGE_INTERIOR_WORLD_OFFSET: Vector2 = Vector2(20000.0, 20000.0)
const BUCEES_STORE_INTERIOR_WORLD_OFFSET: Vector2 = Vector2(24000.0, 20000.0)
const COTTAGE_BASEMENT_WORLD_OFFSET: Vector2 = Vector2(28000.0, 20000.0)


func _ensure_cottage_interior() -> CottageInterior:
	if is_instance_valid(cottage_interior):
		return cottage_interior
	cottage_interior = COTTAGE_INTERIOR_SCENE.instantiate() as CottageInterior
	cottage_interior.name = "CottageInterior"
	cottage_interior.position = COTTAGE_INTERIOR_WORLD_OFFSET
	cottage_interior.visible = false
	add_child(cottage_interior)
	if not cottage_interior.exit_requested.is_connected(exit_cottage):
		cottage_interior.exit_requested.connect(exit_cottage)
	if not cottage_interior.basement_requested.is_connected(enter_cottage_basement):
		cottage_interior.basement_requested.connect(enter_cottage_basement)
	return cottage_interior


func _ensure_cottage_basement() -> CottageBasement:
	if is_instance_valid(cottage_basement):
		return cottage_basement
	cottage_basement = COTTAGE_BASEMENT_SCENE.instantiate() as CottageBasement
	cottage_basement.name = "CottageBasement"
	cottage_basement.position = COTTAGE_BASEMENT_WORLD_OFFSET
	cottage_basement.visible = false
	add_child(cottage_basement)
	if not cottage_basement.exit_requested.is_connected(exit_cottage_basement):
		cottage_basement.exit_requested.connect(exit_cottage_basement)
	return cottage_basement


func _ensure_bucees_store_interior() -> BuceesStoreInterior:
	if is_instance_valid(bucees_store_interior):
		return bucees_store_interior
	bucees_store_interior = BUCEES_STORE_INTERIOR_SCENE.instantiate() as BuceesStoreInterior
	bucees_store_interior.name = "BuceesStoreInterior"
	bucees_store_interior.position = BUCEES_STORE_INTERIOR_WORLD_OFFSET
	bucees_store_interior.visible = false
	add_child(bucees_store_interior)
	if not bucees_store_interior.exit_requested.is_connected(exit_bucees_store):
		bucees_store_interior.exit_requested.connect(exit_bucees_store)
	return bucees_store_interior


func enter_cottage(cottage: CozyCottage) -> void:
	if (
		is_inside_cottage
		or is_inside_store
		or is_inside_basement
		or _is_cottage_transitioning
		or player == null
		or not is_instance_valid(player)
	):
		return
	_run_cottage_transition(_perform_enter_cottage.bind(cottage))


func exit_cottage() -> void:
	if not is_inside_cottage or is_inside_basement or _is_cottage_transitioning:
		return
	_run_cottage_transition(_perform_exit_cottage)


func enter_cottage_basement() -> void:
	if (
		is_inside_basement
		or not is_inside_cottage
		or _is_cottage_transitioning
		or player == null
		or not is_instance_valid(player)
	):
		return
	if ProgressionManager != null and not ProgressionManager.is_tinkerer_unlocked():
		return
	_run_cottage_transition(_perform_enter_cottage_basement)


func exit_cottage_basement() -> void:
	if not is_inside_basement or _is_cottage_transitioning:
		return
	_run_cottage_transition(_perform_exit_cottage_basement)


func enter_bucees_store(store: BuceesStore) -> void:
	if (
		is_inside_cottage
		or is_inside_store
		or is_inside_basement
		or _is_cottage_transitioning
		or player == null
		or not is_instance_valid(player)
	):
		return
	_run_cottage_transition(_perform_enter_bucees_store.bind(store))


func exit_bucees_store() -> void:
	if not is_inside_store or _is_cottage_transitioning:
		return
	_run_cottage_transition(_perform_exit_bucees_store)


func _perform_enter_bucees_store(store: BuceesStore) -> void:
	if player == null or not is_instance_valid(player) or not is_instance_valid(store):
		return

	var interior: BuceesStoreInterior = _ensure_bucees_store_interior()
	_active_store = store
	_exterior_return_pos = store.get_door_position() + Vector2(0.0, 36.0)
	is_inside_store = true

	var planting_system: PlantingSystem = get_node_or_null("PlantingSystem") as PlantingSystem
	if planting_system:
		Registries.clear_active()
		planting_system.set_mode(PlantingSystem.Mode.NONE)
		planting_system.set_process(false)
		planting_system.set_process_input(false)

	_set_exterior_visible(false)

	if player.get_parent() != interior.ysort_root:
		player.reparent(interior.ysort_root, false)
	if player.has_method("set_in_interior"):
		player.set_in_interior(true)
	player.global_position = interior.get_spawn_position()

	interior.activate(player, store)
	_apply_interior_camera_bounds(interior.get_camera_bounds_global())
	_snap_camera_to_player()
	_update_daytime_lighting()


func _perform_exit_bucees_store() -> void:
	is_inside_store = false
	if is_instance_valid(bucees_store_interior):
		bucees_store_interior.deactivate()

	if player != null and is_instance_valid(player):
		if ysort_root and player.get_parent() != ysort_root:
			player.reparent(ysort_root, false)
		if player.has_method("set_in_interior"):
			player.set_in_interior(false)
		player.global_position = _exterior_return_pos

	_set_exterior_visible(true)

	var planting_system: PlantingSystem = get_node_or_null("PlantingSystem") as PlantingSystem
	if planting_system:
		planting_system.set_process(true)
		planting_system.set_process_input(true)

	_apply_camera_limits()
	_snap_camera_to_player()
	_update_daytime_lighting()


func _perform_enter_cottage(cottage: CozyCottage) -> void:
	if player == null or not is_instance_valid(player) or not is_instance_valid(cottage):
		return

	var interior: CottageInterior = _ensure_cottage_interior()
	_active_cottage = cottage
	_exterior_return_pos = cottage.get_door_position() + Vector2(0.0, 36.0)
	is_inside_cottage = true

	var planting_system: PlantingSystem = get_node_or_null("PlantingSystem") as PlantingSystem
	if planting_system:
		Registries.clear_active()
		planting_system.set_mode(PlantingSystem.Mode.NONE)
		planting_system.set_process(false)
		planting_system.set_process_input(false)

	_set_exterior_visible(false)

	if player.get_parent() != interior.ysort_root:
		player.reparent(interior.ysort_root, false)
	if player.has_method("set_in_interior"):
		player.set_in_interior(true)
	player.global_position = interior.get_spawn_position()

	interior.activate(player)
	_apply_interior_camera_limits(interior)
	_snap_camera_to_player()
	_update_daytime_lighting()


func _perform_exit_cottage() -> void:
	is_inside_cottage = false
	if is_instance_valid(cottage_interior):
		cottage_interior.deactivate()

	if player != null and is_instance_valid(player):
		if ysort_root and player.get_parent() != ysort_root:
			player.reparent(ysort_root, false)
		if player.has_method("set_in_interior"):
			player.set_in_interior(false)
		player.global_position = _exterior_return_pos

	_set_exterior_visible(true)

	var planting_system: PlantingSystem = get_node_or_null("PlantingSystem") as PlantingSystem
	if planting_system:
		planting_system.set_process(true)
		planting_system.set_process_input(true)

	_apply_camera_limits()
	_snap_camera_to_player()
	_update_daytime_lighting()


func _perform_enter_cottage_basement() -> void:
	if player == null or not is_instance_valid(player):
		return

	var basement: CottageBasement = _ensure_cottage_basement()
	if is_instance_valid(cottage_interior):
		cottage_interior.deactivate()

	_set_exterior_visible(false)
	is_inside_basement = true

	if player.get_parent() != basement.ysort_root:
		player.reparent(basement.ysort_root, false)
	if player.has_method("set_in_interior"):
		player.set_in_interior(true)
	player.global_position = basement.get_spawn_position()

	basement.activate(player)
	_apply_interior_camera_bounds(basement.get_camera_bounds_global())
	_snap_camera_to_player()
	_update_daytime_lighting()


func _perform_exit_cottage_basement() -> void:
	is_inside_basement = false
	if is_instance_valid(cottage_basement):
		cottage_basement.deactivate()

	var interior: CottageInterior = _ensure_cottage_interior()
	is_inside_cottage = true
	_set_exterior_visible(false)

	if player != null and is_instance_valid(player):
		if player.get_parent() != interior.ysort_root:
			player.reparent(interior.ysort_root, false)
		if player.has_method("set_in_interior"):
			player.set_in_interior(true)
		var return_pos: Vector2 = interior.get_spawn_position()
		if is_instance_valid(interior.basement_area):
			return_pos = interior.basement_area.global_position + Vector2(0.0, 28.0)
		player.global_position = return_pos

	interior.activate(player)
	_apply_interior_camera_limits(interior)
	_snap_camera_to_player()
	_update_daytime_lighting()


func _ensure_transition_fade_overlay() -> ColorRect:
	if is_instance_valid(_transition_fade_rect):
		return _transition_fade_rect
	_transition_fade_layer = CanvasLayer.new()
	_transition_fade_layer.name = "CottageTransitionFadeLayer"
	_transition_fade_layer.layer = 100
	add_child(_transition_fade_layer)

	_transition_fade_rect = ColorRect.new()
	_transition_fade_rect.name = "FadeRect"
	_transition_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_transition_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transition_fade_rect.color = Color(COTTAGE_FADE_COLOR.r, COTTAGE_FADE_COLOR.g, COTTAGE_FADE_COLOR.b, 0.0)
	_transition_fade_rect.visible = false
	_transition_fade_layer.add_child(_transition_fade_rect)
	return _transition_fade_rect


func _run_cottage_transition(swap_callback: Callable) -> void:
	if not is_inside_tree():
		swap_callback.call()
		return

	_is_cottage_transitioning = true
	var should_restore_movement: bool = false
	if player != null and is_instance_valid(player) and player.has_method("lock_movement"):
		should_restore_movement = player.get("movement_enabled") == true
		player.lock_movement()

	var fade_rect: ColorRect = _ensure_transition_fade_overlay()
	fade_rect.color = Color(COTTAGE_FADE_COLOR.r, COTTAGE_FADE_COLOR.g, COTTAGE_FADE_COLOR.b, 0.0)
	fade_rect.visible = true

	var fade_out: Tween = create_tween()
	fade_out.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade_out.tween_property(fade_rect, "color:a", 1.0, COTTAGE_FADE_DURATION)
	await fade_out.finished

	if not is_inside_tree():
		_is_cottage_transitioning = false
		return

	swap_callback.call()
	# Wait one frame while fully obscured so the snapped Camera2D settles before fading back in.
	await get_tree().process_frame
	if not is_inside_tree():
		_is_cottage_transitioning = false
		return
	_snap_camera_to_player()

	var fade_in: Tween = create_tween()
	fade_in.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade_in.tween_property(fade_rect, "color:a", 0.0, COTTAGE_FADE_DURATION)
	await fade_in.finished

	if is_instance_valid(fade_rect):
		fade_rect.visible = false
	if should_restore_movement and player != null and is_instance_valid(player) and player.has_method("unlock_movement"):
		player.unlock_movement()
	_is_cottage_transitioning = false


func _snap_camera_to_player() -> void:
	if player == null or not is_instance_valid(player):
		return
	player.reset_physics_interpolation()
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		return
	camera.reset_physics_interpolation()
	camera.force_update_scroll()
	camera.reset_smoothing()
	camera.force_update_scroll()


func get_player_save_position() -> Vector2:
	if is_inside_cottage or is_inside_store or is_inside_basement:
		return _exterior_return_pos
	if player != null and is_instance_valid(player):
		return player.global_position
	return Vector2.ZERO


func _set_exterior_visible(shown: bool) -> void:
	for node_name in ["TileMapLayer", "GroundDecals", "WaterBackdrop", "GrassBackdrop", "YSortRoot", "PlantingSystem"]:
		var node: CanvasItem = get_node_or_null(node_name) as CanvasItem
		if node:
			node.visible = shown


func _apply_interior_camera_limits(interior: CottageInterior) -> void:
	_apply_interior_camera_bounds(interior.get_camera_bounds_global())


func _apply_interior_camera_bounds(room_bounds: Rect2) -> void:
	if player == null:
		return
	var camera := player.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		return
	var bounds: Rect2 = room_bounds.grow(128.0)
	camera.limit_left = int(bounds.position.x)
	camera.limit_top = int(bounds.position.y)
	camera.limit_right = int(bounds.end.x)
	camera.limit_bottom = int(bounds.end.y)


func _on_glider_schedule_changed(_phase: int) -> void:
	_sync_glider_location()


func _get_player_cottage() -> CozyCottage:
	if is_instance_valid(_active_cottage):
		return _active_cottage
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group(CozyCottage.GROUP_PLAYER_HOME) as CozyCottage


func _sync_glider_location() -> void:
	if not is_instance_valid(glider):
		return
	var wants_indoors: bool = glider.has_method("is_scheduled_indoors") and glider.is_scheduled_indoors()
	var currently_indoors: bool = glider.get("is_indoors") == true
	if wants_indoors and not currently_indoors:
		if glider.door_transit == glider.DoorTransit.WALKING_TO_ENTER:
			return
		var cottage: CozyCottage = _get_player_cottage()
		if is_instance_valid(cottage) and glider.has_method("begin_walk_to_door_enter"):
			glider.begin_walk_to_door_enter(cottage.get_door_approach_position())
	elif not wants_indoors and currently_indoors:
		if glider.schedule_phase == glider.SchedulePhase.NO_HOUSE or not is_instance_valid(cottage_interior):
			_on_glider_door_exited()
			return
		if glider.door_transit == glider.DoorTransit.WALKING_TO_EXIT:
			return
		if glider.has_method("begin_walk_to_door_exit"):
			glider.begin_walk_to_door_exit(cottage_interior.get_door_entry_position())
	else:
		if (
			(glider.door_transit == glider.DoorTransit.WALKING_TO_ENTER or glider.door_transit == glider.DoorTransit.WALKING_TO_EXIT)
			and glider.has_method("cancel_door_transit")
		):
			glider.cancel_door_transit()


func _on_glider_door_entered() -> void:
	if not is_instance_valid(glider):
		return
	var interior: CottageInterior = _ensure_cottage_interior()
	if glider.get_parent() != interior.ysort_root:
		glider.reparent(interior.ysort_root, false)
	if glider.has_method("enter_interior"):
		glider.enter_interior(interior.get_glider_walk_rect_global(), interior.get_door_entry_position())


func _on_glider_door_exited() -> void:
	if not is_instance_valid(glider):
		return
	if ysort_root and glider.get_parent() != ysort_root:
		glider.reparent(ysort_root, false)
	var cottage: CozyCottage = _get_player_cottage()
	var door_exit_pos: Vector2 = glider.home_position
	if is_instance_valid(cottage):
		door_exit_pos = cottage.get_door_approach_position()
	if glider.has_method("exit_interior"):
		glider.exit_interior(door_exit_pos)

func _spawn_starter_resources() -> void:
	var planting_system: PlantingSystem = $PlantingSystem
	if not planting_system:
		push_error("PlantingSystem not found, cannot spawn starter resources")
		return

	var excluded: Array[Vector2i] = []
	for pond_rect in _pond_rects:
		var padded: Rect2i = pond_rect.grow(1)
		for y in range(padded.position.y, padded.end.y):
			for x in range(padded.position.x, padded.end.x):
				excluded.append(Vector2i(x, y))

	# Spawn curated Home Meadow starter resources
	for tile_coords in starter_trees:
		planting_system.plant_item_at(tile_coords, "tree")
		excluded.append(tile_coords)

	for tile_coords in starter_mushrooms:
		planting_system.plant_item_at(tile_coords, "mushroom_plant")
		excluded.append(tile_coords)

	for tile_coords in starter_stone_deposits:
		planting_system.plant_item_at(tile_coords, "stone_deposit")
		for dx in range(-1, 2):
			excluded.append(tile_coords + Vector2i(dx, 0))

	# Spawn randomized concentric stone deposit, mossy granite, and geode rings
	var world_seed: int = _get_world_seed()
	var generated: Dictionary = ResourceRingGeneratorScript.generate_rings(world_seed, excluded)
	for ring_key in ["stone_deposit", "mossy_granite", "geode_node"]:
		for tile_coords in generated.get(ring_key, []):
			planting_system.plant_item_at(tile_coords, ring_key)


func _ensure_world_resource_rings() -> void:
	var planting_system: PlantingSystem = get_node_or_null("PlantingSystem") as PlantingSystem
	if planting_system == null:
		return
	var need_granite: bool = planting_system.count_buildables("mossy_granite") == 0
	var need_geode: bool = planting_system.count_buildables("geode_node") == 0
	if need_granite or need_geode:
		var excluded: Array[Vector2i] = _build_excluded_tiles()
		var generated: Dictionary = ResourceRingGeneratorScript.generate_rings(_get_world_seed(), excluded)
		if need_granite:
			for tile_coords in generated.get("mossy_granite", []):
				planting_system.plant_item_at(tile_coords, "mossy_granite")
		if need_geode:
			for tile_coords in generated.get("geode_node", []):
				planting_system.plant_item_at(tile_coords, "geode_node")
	if WorldBounds.is_playground_unlocked():
		_ensure_playground_geodes()


func _build_excluded_tiles() -> Array[Vector2i]:
	var excluded: Array[Vector2i] = []
	for pond_rect in _pond_rects:
		var padded: Rect2i = pond_rect.grow(1)
		for y in range(padded.position.y, padded.end.y):
			for x in range(padded.position.x, padded.end.x):
				excluded.append(Vector2i(x, y))
	for stream_cell in _stream_cells:
		excluded.append(stream_cell)
	for tile_coords in starter_trees:
		excluded.append(tile_coords)
	for tile_coords in starter_mushrooms:
		excluded.append(tile_coords)
	for tile_coords in starter_stone_deposits:
		for dx in range(-1, 2):
			excluded.append(tile_coords + Vector2i(dx, 0))
	return excluded


func _ensure_playground_geodes() -> void:
	var planting_system: PlantingSystem = get_node_or_null("PlantingSystem") as PlantingSystem
	if planting_system == null or not WorldBounds.is_playground_unlocked():
		return
	for tile_coords in ResourceRingGeneratorScript.get_playground_geode_spawns():
		if not planting_system.is_tile_occupied(tile_coords):
			planting_system.plant_item_at(tile_coords, "geode_node")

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
		save_and_quit()

func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if ui_layer and ui_layer.handle_cancel_request():
			get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if DialogueManager and DialogueManager.is_active():
		return
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit or focus_owner is TextEdit:
		return

	if event.is_action_pressed("toggle_stuart"):
		var stuart: Node = get_tree().get_first_node_in_group("stuart_storage_panel")
		if stuart == null and ui_layer:
			stuart = ui_layer.get_node_or_null("StuartStoragePanel")
		if stuart != null:
			if stuart.get("is_open") == true and stuart.has_method("close"):
				stuart.call("close")
			elif stuart.has_method("open"):
				stuart.call("open")
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_wrench_overlay"):
		if ProgressionManager != null:
			var next_state: bool = not ProgressionManager.wrench_overlay_enabled
			ProgressionManager.set_wrench_overlay_enabled(next_state)
			_show_toast("Willow Wrench Overlay: %s" % ("ON" if next_state else "OFF"))
			get_viewport().set_input_as_handled()


func _setup_hydration_overlay() -> void:
	if is_instance_valid(_hydration_overlay):
		return
	_hydration_overlay = HydrationOverlayScript.new()
	_hydration_overlay.name = "HydrationOverlay"
	var ground: TileMapLayer = get_node_or_null("TileMapLayer") as TileMapLayer
	if ground != null:
		_hydration_overlay.tile_map = ground
	add_child(_hydration_overlay)


func _setup_story_npcs() -> void:
	if ysort_root == null:
		return
	if not is_instance_valid(_elias_npc):
		_elias_npc = ysort_root.get_node_or_null("Elias") as Node2D
	if not is_instance_valid(_elias_npc):
		_elias_npc = ELIAS_SCENE.instantiate() as Node2D
		_elias_npc.name = "Elias"
		_elias_npc.position = ELIAS_SPAWN_POS
		ysort_root.add_child(_elias_npc)

	if not is_instance_valid(_barnaby_npc):
		_barnaby_npc = ysort_root.get_node_or_null("Barnaby") as Node2D
	if not is_instance_valid(_barnaby_npc):
		_barnaby_npc = BARNABY_SCENE.instantiate() as Node2D
		_barnaby_npc.name = "Barnaby"
		_barnaby_npc.position = BARNABY_SPAWN_POS
		ysort_root.add_child(_barnaby_npc)


func _connect_ui_panels() -> void:
	var map_panel: Node = get_tree().get_first_node_in_group("world_map_panel")
	if map_panel == null and ui_layer:
		map_panel = ui_layer.get_node_or_null("WorldMapPanel")
	if map_panel != null:
		if map_panel.has_signal("fast_travel_requested") and not map_panel.is_connected("fast_travel_requested", _on_fast_travel_requested):
			map_panel.connect("fast_travel_requested", _on_fast_travel_requested)
		if map_panel.has_method("set_ponds") and not _pond_rects.is_empty():
			map_panel.call("set_ponds", _pond_rects)


func _on_fast_travel_requested(world_pos: Vector2) -> void:
	if (
		is_inside_cottage
		or is_inside_store
		or is_inside_basement
		or _is_cottage_transitioning
		or player == null
		or not is_instance_valid(player)
	):
		return
	if ProgressionManager == null or not ProgressionManager.hot_air_balloon_unlocked:
		return
	var target: Vector2 = WorldBounds.clamp_land_position(world_pos)
	_run_cottage_transition(func() -> void:
		if player != null and is_instance_valid(player):
			player.global_position = target
			_snap_camera_to_player()
	)


func trigger_dandeloon_ending() -> void:
	var panel: Node = get_tree().get_first_node_in_group("dandeloon_ending_panel")
	if panel == null and ui_layer:
		panel = ui_layer.get_node_or_null("DandeloonEndingPanel")
	if panel != null and panel.has_method("open"):
		panel.call("open")


func _sync_playground_state(spawn_geodes: bool = true) -> void:
	var unlocked: bool = GameState != null and GameState.get_flag("elias_arrived")
	WorldBounds.set_playground_unlocked(unlocked)
	_apply_camera_limits()
	if unlocked and spawn_geodes:
		_ensure_playground_geodes()


func _ensure_pickups_root() -> Node2D:
	if is_instance_valid(_pickups_root):
		return _pickups_root
	var parent_node: Node = ysort_root if ysort_root != null else self
	_pickups_root = parent_node.get_node_or_null("WorldPickups") as Node2D
	if _pickups_root == null:
		_pickups_root = Node2D.new()
		_pickups_root.name = "WorldPickups"
		parent_node.add_child(_pickups_root)
	return _pickups_root


func _sync_world_pickups() -> void:
	var root: Node2D = _ensure_pickups_root()
	var existing: Dictionary = {}
	for child in root.get_children():
		if is_instance_valid(child) and not child.is_queued_for_deletion():
			existing[child.name] = child

	var tile_sz: float = float(WorldBounds.TILE_SIZE)

	# 1. Field Notes
	for spec in ResourceRingGeneratorScript.get_field_note_spawns():
		var nid: String = String(spec["id"])
		var node_name: String = "Pickup_" + nid
		if existing.has(node_name):
			continue
		if ProgressionManager != null and ProgressionManager.collected_field_notes.has(nid):
			continue
		_spawn_pickup(
			root, node_name, "field_note", nid,
			Vector2(spec["tile"] as Vector2i) * tile_sz,
			String(spec.get("label", "Field Note")),
			String(spec.get("dialogue_id", ""))
		)

	# 2. Dad's Notes (revealed when dads_notes_unlocked)
	if GameState != null and GameState.get_flag("dads_notes_unlocked"):
		for spec in ResourceRingGeneratorScript.get_dads_note_spawns():
			var did: String = String(spec["id"])
			var node_name: String = "Pickup_" + did
			if existing.has(node_name):
				continue
			if ProgressionManager != null and ProgressionManager.collected_dads_notes.has(did):
				continue
			_spawn_pickup(
				root, node_name, "dads_note", did,
				Vector2(spec["tile"] as Vector2i) * tile_sz,
				String(spec.get("label", "Dad's Note")),
				String(spec.get("dialogue_id", "dads_note_found"))
			)

	# 3. Sunday West Stream Stethoscope Charm
	var steth_name: String = "Pickup_stethoscope_charm"
	var steth_owned: bool = (
		(GameState != null and GameState.get_flag("stethoscope_found"))
		or (Inventory != null and Inventory.has_item("stethoscope_charm"))
	)
	var show_steth: bool = (
		TimeManager != null
		and TimeManager.is_sunday()
		and GameState != null
		and GameState.get_flag("bucees_store_built")
		and not steth_owned
	)
	if show_steth and not existing.has(steth_name):
		var steth_tile: Vector2i = ResourceRingGeneratorScript.get_stethoscope_spawn()
		_spawn_pickup(
			root, steth_name, "stethoscope", "stethoscope_charm",
			Vector2(steth_tile) * tile_sz,
			"Stethoscope Charm",
			"",
			"stethoscope_charm"
		)
	elif not show_steth and existing.has(steth_name):
		(existing[steth_name] as Node).queue_free()

	# 4. Summer Firefly Echo Petals (up to 3 during Summer firefly hours)
	var firefly_now: bool = TimeManager != null and TimeManager.is_summer_firefly_hours()
	_last_firefly_active = firefly_now
	for i in range(FIREFLY_PETAL_TILES.size()):
		var petal_id: String = "echo_petal_summer_%d" % i
		var petal_name: String = "Pickup_" + petal_id
		if firefly_now:
			if existing.has(petal_name):
				continue
			if GameState != null and GameState.get_flag("pickup_collected_" + petal_id):
				continue
			_spawn_pickup(
				root, petal_name, "echo_petal", petal_id,
				Vector2(FIREFLY_PETAL_TILES[i]) * tile_sz,
				"Echo Petals",
				"",
				"echo_petals"
			)
		elif existing.has(petal_name):
			(existing[petal_name] as Node).queue_free()

	# 5. Shore Tide Bottle (max 1 active at a time)
	var has_active_bottle: bool = false
	for key in existing.keys():
		if String(key).begins_with("Pickup_tide_bottle_"):
			has_active_bottle = true
			break
	if not has_active_bottle:
		var bottle_spawns: Array[Vector2i] = ResourceRingGeneratorScript.get_tide_bottle_spawns()
		for i in range(bottle_spawns.size()):
			var bid: String = "tide_bottle_%02d" % (i + 1)
			if ProgressionManager != null and ProgressionManager.collected_tide_bottles.has(bid):
				continue
			_spawn_pickup(
				root, "Pickup_" + bid, "tide_bottle", bid,
				Vector2(bottle_spawns[i]) * tile_sz,
				"Message in the Tide",
				"tide_bottle_found"
			)
			break


func _spawn_pickup(
	parent_node: Node2D,
	node_name: String,
	kind: String,
	pickup_id: String,
	world_pos: Vector2,
	label_text: String,
	dialogue_id: String = "",
	reward_id: String = ""
) -> void:
	var pickup: WorldPickup = WORLD_PICKUP_SCENE.instantiate() as WorldPickup
	if pickup == null:
		return
	pickup.name = node_name
	pickup.pickup_kind = kind
	pickup.pickup_id = pickup_id
	pickup.label_text = label_text
	pickup.dialogue_id = dialogue_id
	pickup.item_reward_id = reward_id
	pickup.position = world_pos
	parent_node.add_child(pickup)


func _play_dialogue_by_path(path: String) -> void:
	if not ResourceLoader.exists(path) or DialogueManager == null or DialogueManager.is_active():
		return
	var res: DialogueResource = load(path) as DialogueResource
	if res != null:
		DialogueManager.start_dialogue(res)


func _show_toast(message: String) -> void:
	if player != null and is_instance_valid(player):
		var target_parent: Node = ui_layer if ui_layer != null else self
		FloatingText.spawn(target_parent, get_viewport().get_visible_rect().size * Vector2(0.5, 0.22), message)


func _on_calendar_event_triggered(ev: Dictionary) -> void:
	var event_id: String = String(ev.get("id", ""))
	match event_id:
		"parents_absence":
			_play_dialogue_by_path(PARENTS_ABSENCE_DIALOGUE_PATH)
		"elias_arrival":
			_sync_playground_state(true)
			_play_dialogue_by_path(ELIAS_ARRIVAL_DIALOGUE_PATH)
		"bucee_car_sale":
			_show_toast("Bucee sold his car and bought a bike!")
		"tinkerer_unlock":
			_show_toast("The Cottage Basement hatch unlatched! (Day 11)")
		_:
			pass


func _on_flag_changed(flag_name: String, _value: bool) -> void:
	if flag_name == "elias_arrived":
		_sync_playground_state(true)
	if flag_name in ["dads_notes_unlocked", "bucees_store_built", "elias_arrived"]:
		_sync_world_pickups()


func _on_buildable_placed(buildable_id: String, _coords: Vector2i) -> void:
	if buildable_id == "mushroom_house":
		_check_mouse_union_flag()


func _check_mouse_union_flag() -> void:
	if GameState == null or GameState.get_flag("mouse_union_started"):
		return
	var planting_system: PlantingSystem = get_node_or_null("PlantingSystem") as PlantingSystem
	if planting_system != null and planting_system.count_buildables("mushroom_house") >= 5:
		GameState.set_flag("mouse_union_started", true)


func _setup_daytime_lighting() -> void:
	_daytime_modulate = get_node_or_null("DaytimeModulate") as CanvasModulate
	if _daytime_modulate == null:
		_daytime_modulate = CanvasModulate.new()
		_daytime_modulate.name = "DaytimeModulate"
		add_child(_daytime_modulate)
	_update_daytime_lighting()


func _setup_player_occlusion_fader() -> void:
	_occlusion_fader = get_node_or_null("PlayerOcclusionFader") as PlayerOcclusionFader
	if _occlusion_fader == null:
		_occlusion_fader = PlayerOcclusionFader.new()
		_occlusion_fader.name = "PlayerOcclusionFader"
		add_child(_occlusion_fader)
	_occlusion_fader.setup(ysort_root, player)


func _setup_soundscape_and_ambient_life() -> void:
	_world_soundscape = get_node_or_null("WorldSoundscape") as WorldSoundscape
	if _world_soundscape == null:
		_world_soundscape = WorldSoundscape.new()
		_world_soundscape.name = "WorldSoundscape"
		add_child(_world_soundscape)
	var ground: TileMapLayer = get_node_or_null("TileMapLayer") as TileMapLayer
	_world_soundscape.setup(player, ground, _stream_cells, _pond_cells)

	_ambient_life = get_node_or_null("AmbientLifeLayer") as AmbientLifeLayer
	if _ambient_life == null:
		_ambient_life = AmbientLifeLayer.new()
		add_child(_ambient_life)
	_ambient_life.setup(player)


func _update_daytime_lighting() -> void:
	var inside_any: bool = is_inside_cottage or is_inside_store or is_inside_basement
	if is_instance_valid(_world_soundscape):
		_world_soundscape.set_interior(inside_any)
	if is_instance_valid(_ambient_life):
		_ambient_life.set_interior(inside_any)
	if not is_instance_valid(_daytime_modulate):
		return
	if inside_any or not TimeManager or not TimeManager.is_time_active():
		_daytime_modulate.color = Color.WHITE
	else:
		_daytime_modulate.color = TimeManager.get_daytime_tint()


func _on_day_started(_day: int, _season: int, _dom: int, _year: int, _weekday: int) -> void:
	_update_daytime_lighting()
	_sync_playground_state(true)
	_sync_world_pickups()
	if TimeManager and TimeManager.is_time_active() and GameState.current_world_id != "":
		SaveManager.save_game(GameState.current_world_id)
		print("Daily 6:00 AM auto-save completed")


func _on_time_changed(_hour: int, _minute: int) -> void:
	_update_daytime_lighting()
	var firefly_now: bool = TimeManager != null and TimeManager.is_summer_firefly_hours()
	if firefly_now != _last_firefly_active:
		_sync_world_pickups()


func _on_time_system_unlocked() -> void:
	_update_daytime_lighting()
	_sync_pre_day_autosave()


func _setup_pre_day_autosave() -> void:
	auto_save_timer = get_node_or_null("AutoSaveTimer") as Timer
	if auto_save_timer == null:
		auto_save_timer = Timer.new()
		auto_save_timer.name = "AutoSaveTimer"
		auto_save_timer.wait_time = AUTO_SAVE_INTERVAL
		auto_save_timer.one_shot = false
		auto_save_timer.autostart = false
		add_child(auto_save_timer)
	if not auto_save_timer.timeout.is_connected(_on_auto_save):
		auto_save_timer.timeout.connect(_on_auto_save)
	_sync_pre_day_autosave()


func _sync_pre_day_autosave() -> void:
	if not is_instance_valid(auto_save_timer):
		return
	var should_run: bool = TimeManager == null or not TimeManager.is_time_active()
	if should_run:
		if auto_save_timer.is_stopped():
			auto_save_timer.start(AUTO_SAVE_INTERVAL)
	elif not auto_save_timer.is_stopped():
		auto_save_timer.stop()


func _on_auto_save() -> void:
	if TimeManager and TimeManager.is_time_active():
		if is_instance_valid(auto_save_timer):
			auto_save_timer.stop()
		return
	if GameState.current_world_id != "":
		SaveManager.save_game(GameState.current_world_id)
		print("Pre-day-system auto-save completed")

func save_and_quit() -> void:
	if GameState.current_world_id != "":
		SaveManager.save_game(GameState.current_world_id)
	get_tree().quit()

func save_and_return_to_menu() -> void:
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
