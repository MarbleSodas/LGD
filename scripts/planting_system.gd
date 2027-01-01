class_name PlantingSystem
extends Node2D

## Main controller for the planting and building system.
##
## Delegates specific logic to child managers (Placement, Deletion, Interaction).
## Maintains the state of the world (occupied tiles).

## Emitted when a buildable is placed live (suppressed during save load)
signal buildable_placed(buildable_id: String, coords: Vector2i)
## Emitted when a buildable is removed live (suppressed during save load)
signal buildable_removed(buildable_id: String, coords: Vector2i)

# --- Dependencies (Injected via Editor) ---
@export var tile_map: TileMapLayer
@export var ground_decals: TileMapLayer
@export var ysort_root: Node2D
@export var player: CharacterBody2D
@export var ui_root: CanvasLayer

# --- Configuration ---
@export var tile_size: Vector2 = Vector2(32, 32)

# --- Constants ---
const STANDARD_GRASS_SOURCE_ID: int = 0
const STANDARD_GRASS_ATLAS_COORDS: Vector2i = Vector2i(0, 0)
const MAX_GRASS_VARIANT_COL: int = 3

# --- State ---
## Dictionary { Vector2i: Node2D } - Maps coordinates to objects (Plants, Buildings)
var occupied_tiles: Dictionary = {}
## Dictionary { Vector2i: Dictionary } - Original ground & decal cell snapshots for occupied tiles
var _saved_ground_tiles: Dictionary = {}

enum Mode { NONE, PLACE, DELETE }
var current_mode: Mode = Mode.NONE
var _is_loading: bool = false

# --- Managers ---
var placement_manager: PlacementManager
var deletion_manager: DeletionManager
var interaction_manager: InteractionManager

func _ready() -> void:
	add_to_group("planting_system")
	_resolve_dependencies()
	if ysort_root:
		ysort_root.add_to_group("world_ysort")
	_setup_managers()
	_setup_debug_overlay()
	_connect_signals()
	_scan_existing_objects()
	if QuestManager and QuestManager.has_method("register_planting_system"):
		QuestManager.register_planting_system(self)
	if HerbariumManager and HerbariumManager.has_method("register_planting_system"):
		HerbariumManager.register_planting_system(self)

func _exit_tree() -> void:
	if QuestManager and QuestManager.has_method("unregister_planting_system"):
		QuestManager.unregister_planting_system(self)
	if HerbariumManager and HerbariumManager.has_method("unregister_planting_system"):
		HerbariumManager.unregister_planting_system(self)

func _resolve_dependencies() -> void:
	# Fallback search if not assigned in Editor
	if not tile_map: 
		tile_map = get_parent().get_node_or_null("TileMapLayer")
	if not ground_decals and get_parent():
		ground_decals = get_parent().get_node_or_null("GroundDecals") as TileMapLayer
	if not ysort_root: 
		ysort_root = get_parent().get_node_or_null("YSortRoot")
	if not player and ysort_root: 
		player = ysort_root.get_node_or_null("Hana")
	if not ui_root: 
		ui_root = get_parent().get_node_or_null("UI")
	
	if not tile_map or not player:
		push_error("PlantingSystem: Missing essential dependencies.")

func _setup_managers() -> void:
	# create managers
	placement_manager = PlacementManager.new()
	deletion_manager = DeletionManager.new()
	interaction_manager = InteractionManager.new()
	
	add_child(placement_manager)
	add_child(deletion_manager)
	add_child(interaction_manager)
	
	# inject dependencies
	var bulk_panel: Control = ui_root.get_node_or_null("BulkCostPanel") if ui_root else null
	placement_manager.setup(self, tile_map, ysort_root, player, bulk_panel)
	
	var delete_overlay: Control = ui_root.get_node_or_null("DeleteModeOverlay") if ui_root else null
	var refund_panel: Control = ui_root.get_node_or_null("RefundPanel") if ui_root else null
	deletion_manager.setup(self, tile_map, delete_overlay, refund_panel)
	
	var interact_area: Area2D = player.get_node_or_null("InteractArea") if player else null
	if not interact_area and player and player.has_method("get_interact_area"):
		interact_area = player.get_interact_area()
		
	interaction_manager.setup(self, tile_map, player, interact_area)
	
	# Start in default state (Interaction active)
	set_mode(Mode.NONE)

func _setup_debug_overlay() -> void:
	var overlay := DebugOverlay.new()
	overlay.name = "DebugOverlay"
	overlay.setup(self)
	add_child(overlay)

func _connect_signals() -> void:
	if Registries:
		Registries.active_buildable_changed.connect(_on_buildable_changed)

func _scan_existing_objects() -> void:
	if not ysort_root or not tile_map: return
	
	for child in ysort_root.get_children():
		if (
			child.has_meta("buildable_id")
			or child is Plant
			or child is StorageBuilding
			or child is FabricatorBuilding
			or child is DandelionSeedbed
			or child is WaterPump
			or child is FungalAqueduct
			or child is MycelialRelay
			or child is BobHarvester
			or child is Dandeloon
			or child is DecorProp
		):
			var coords: Vector2i = tile_map.local_to_map(child.global_position)
			register_object(coords, child)

# --- Mode Management ---

func set_mode(new_mode: Mode) -> void:
	if current_mode == new_mode: return
	
	# Exit previous
	match current_mode:
		Mode.PLACE: placement_manager.deactivate()
		Mode.DELETE: deletion_manager.deactivate()
		Mode.NONE: interaction_manager.deactivate()
		
	current_mode = new_mode
	
	# Enter new
	match current_mode:
		Mode.PLACE: placement_manager.activate()
		Mode.DELETE: deletion_manager.activate()
		Mode.NONE: interaction_manager.activate()

func _on_buildable_changed(item: BuildableItem) -> void:
	if item:
		set_mode(Mode.PLACE)
		placement_manager.refresh_preview()
	else:
		if current_mode == Mode.PLACE:
			set_mode(Mode.NONE)

func _process(delta: float) -> void:
	match current_mode:
		Mode.PLACE: placement_manager.update(delta)
		Mode.DELETE: deletion_manager.update(delta)
		Mode.NONE: interaction_manager.update(delta)

func _input(event: InputEvent) -> void:
	if DevModeManager and DevModeManager.is_console_open:
		return
	if DialogueManager and DialogueManager.is_active():
		return

	# Block if Rat Manager is open
	var rat_manager = get_tree().get_first_node_in_group("rat_manager_panel")
	if rat_manager and rat_manager.visible: return

	# Global Toggle: Delete Mode (F)
	if event.is_action_pressed("toggle_delete_mode"):
		if current_mode == Mode.DELETE:
			set_mode(Mode.NONE)
		else:
			# If building, clear active item first
			if Registries.active_buildable:
				Registries.clear_active()
			set_mode(Mode.DELETE)
		return
		
	# Route input to active manager
	match current_mode:
		Mode.PLACE: placement_manager.handle_input(event)
		Mode.DELETE: deletion_manager.handle_input(event)
		Mode.NONE: interaction_manager.handle_input(event)

# --- Public API for Managers ---

## Check if a tile is occupied by an object
func is_tile_occupied(coords: Vector2i) -> bool:
	return occupied_tiles.has(coords) and is_instance_valid(occupied_tiles[coords])

## Get the object at a specific tile coordinate
func get_object_at(coords: Vector2i) -> Node2D:
	if is_tile_occupied(coords):
		return occupied_tiles[coords]
	return null

## Register an object at a coordinate (Internal use)
func register_object(coords: Vector2i, object: Node2D) -> void:
	var tiles: Array[Vector2i] = _get_object_tiles(coords, object)
	for tile in tiles:
		occupied_tiles[tile] = object
		_apply_occupied_ground_tile(tile)

## Notify listeners of a live buildable placement (suppressed during load).
func notify_buildable_placed(buildable_id: String, coords: Vector2i) -> void:
	if _is_loading or buildable_id.is_empty():
		return
	buildable_placed.emit(buildable_id, coords)
	if buildable_id == "mushroom_house":
		_check_mouse_union_flag()


func _check_mouse_union_flag() -> void:
	if GameState == null or GameState.get_flag("mouse_union_started"):
		return
	if count_buildables("mushroom_house") >= 5:
		GameState.set_flag("mouse_union_started", true)

## Remove an object from a coordinate
func remove_object(coords: Vector2i) -> bool:
	if not is_tile_occupied(coords): return false
	
	var obj: Node2D = occupied_tiles[coords]
	var removed_id: String = ""
	if is_instance_valid(obj) and obj.has_meta("buildable_id"):
		removed_id = str(obj.get_meta("buildable_id"))
	var tiles: Array[Vector2i] = _get_object_tiles(coords, obj)
	for tile in tiles:
		occupied_tiles.erase(tile)
		_restore_ground_tile(tile)
	
	if is_instance_valid(obj):
		obj.queue_free()

	if not _is_loading and not removed_id.is_empty():
		buildable_removed.emit(removed_id, coords)
		
	return true

## Re-snapshots and flattens ground tiles under all currently occupied tiles.
## Call after regenerating the ground/decal TileMapLayers (e.g. World._dress_home_meadow).
func sync_occupied_ground_tiles() -> void:
	_saved_ground_tiles.clear()
	for tile in occupied_tiles:
		if is_instance_valid(occupied_tiles[tile]):
			_apply_occupied_ground_tile(tile)

func _get_object_tiles(coords: Vector2i, object: Node2D) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if is_instance_valid(object) and object.has_method("get_occupied_tiles"):
		var raw_tiles: Array = object.get_occupied_tiles()
		for tile in raw_tiles:
			if tile is Vector2i:
				result.append(tile)
	if result.is_empty():
		result.append(coords)
	return result

func _is_grass_variant_tile(source_id: int, atlas_coords: Vector2i) -> bool:
	return (
		source_id == STANDARD_GRASS_SOURCE_ID
		and atlas_coords.y == 0
		and atlas_coords.x > 0
		and atlas_coords.x <= MAX_GRASS_VARIANT_COL
	)

func _apply_occupied_ground_tile(coords: Vector2i) -> void:
	if _saved_ground_tiles.has(coords):
		return

	var modify_ground: bool = false
	var ground_source: int = -1
	var ground_atlas: Vector2i = Vector2i(-1, -1)
	var ground_alt: int = 0
	if tile_map != null:
		ground_source = tile_map.get_cell_source_id(coords)
		ground_atlas = tile_map.get_cell_atlas_coords(coords)
		ground_alt = tile_map.get_cell_alternative_tile(coords)
		modify_ground = _is_grass_variant_tile(ground_source, ground_atlas)

	var modify_decal: bool = false
	var decal_source: int = -1
	var decal_atlas: Vector2i = Vector2i(-1, -1)
	var decal_alt: int = 0
	if ground_decals != null:
		decal_source = ground_decals.get_cell_source_id(coords)
		decal_atlas = ground_decals.get_cell_atlas_coords(coords)
		decal_alt = ground_decals.get_cell_alternative_tile(coords)
		modify_decal = decal_source != -1

	if not modify_ground and not modify_decal:
		return

	_saved_ground_tiles[coords] = {
		"modify_ground": modify_ground,
		"ground_source": ground_source,
		"ground_atlas": ground_atlas,
		"ground_alt": ground_alt,
		"modify_decal": modify_decal,
		"decal_source": decal_source,
		"decal_atlas": decal_atlas,
		"decal_alt": decal_alt,
	}

	if modify_ground:
		tile_map.set_cell(coords, STANDARD_GRASS_SOURCE_ID, STANDARD_GRASS_ATLAS_COORDS)
	if modify_decal:
		ground_decals.erase_cell(coords)

func _restore_ground_tile(coords: Vector2i) -> void:
	if not _saved_ground_tiles.has(coords):
		return

	var saved: Dictionary = _saved_ground_tiles[coords]
	_saved_ground_tiles.erase(coords)

	if saved.get("modify_ground", false) and tile_map != null:
		if saved["ground_source"] == -1:
			tile_map.erase_cell(coords)
		else:
			tile_map.set_cell(coords, saved["ground_source"], saved["ground_atlas"], saved["ground_alt"])

	if saved.get("modify_decal", false) and ground_decals != null:
		if saved["decal_source"] == -1:
			ground_decals.erase_cell(coords)
		else:
			ground_decals.set_cell(coords, saved["decal_source"], saved["decal_atlas"], saved["decal_alt"])

## Get the building/object at a tile (Alias)
func get_building_at_tile(coords: Vector2i) -> Node2D:
	return get_object_at(coords)

## Count how many unique instances of a buildable_id are currently placed.
func count_buildables(buildable_id: String) -> int:
	if buildable_id.is_empty():
		return 0
	var seen: Dictionary = {}
	for obj in occupied_tiles.values():
		if not is_instance_valid(obj) or seen.has(obj):
			continue
		if obj.has_meta("buildable_id") and obj.get_meta("buildable_id") == buildable_id:
			seen[obj] = true
	return seen.size()

## Returns true if placing `additional` copies of `item` stays within its max_count limit.
func can_place_more(item: BuildableItem, additional: int = 1) -> bool:
	if not item or item.max_count <= 0:
		return true
	return count_buildables(item.id) + additional <= item.max_count

## Plant an item at a specific coordinate programmatically
func plant_item_at(coords: Vector2i, buildable_id: String) -> bool:
	if not tile_map or not ysort_root:
		push_error("PlantingSystem: Cannot plant %s; tile_map or ysort_root is missing." % buildable_id)
		return false

	var item: BuildableItem = Registries.get_buildable(buildable_id)
	if not item or not item.scene:
		push_error("PlantingSystem: Unknown or incomplete buildable '%s'." % buildable_id)
		return false

	if not can_place_more(item, 1):
		push_warning("PlantingSystem: Cannot plant %s; maximum limit (%d) reached." % [buildable_id, item.max_count])
		return false

	var footprint: Array[Vector2i] = _get_footprint_offsets(item)
	for offset in footprint:
		var tile: Vector2i = coords + offset
		if not WorldBounds.is_land_tile(tile):
			push_warning("PlantingSystem: Cannot plant %s; tile %s is outside the playable land." % [buildable_id, tile])
			return false
		if is_tile_occupied(tile):
			push_warning("PlantingSystem: Cannot plant %s; tile %s is occupied." % [buildable_id, tile])
			return false

	if player and is_instance_valid(player):
		var player_tile: Vector2i = tile_map.local_to_map(player.global_position)
		for offset in footprint:
			if player_tile == coords + offset:
				push_warning("PlantingSystem: Cannot plant %s; the player occupies tile %s." % [buildable_id, player_tile])
				return false

	var instance: Node2D = item.scene.instantiate() as Node2D
	if not instance:
		push_error("PlantingSystem: Failed to instantiate buildable '%s'." % buildable_id)
		return false

	var pos: Vector2 = tile_map.map_to_local(coords)
	
	var final_offset: Vector2 = item.placement_offset
	if not item.ignore_system_offset and placement_manager:
		final_offset += placement_manager.plant_offset
		
	instance.global_position = pos + final_offset
	instance.set_meta("buildable_id", buildable_id)
	
	if instance.has_method("set_placement_data"):
		instance.set_placement_data(coords, false)
	
	ysort_root.add_child(instance)
	register_object(coords, instance)
	notify_buildable_placed(buildable_id, coords)
	
	return true

func _get_footprint_offsets(item: BuildableItem) -> Array[Vector2i]:
	if not item:
		return [Vector2i.ZERO]
	return item.get_footprint_offsets()

# --- Save / Load ---

func to_save_data() -> Dictionary:
	var plants_data: Array = []
	var processed_objects: Dictionary = {}
	
	for tile_coords in occupied_tiles:
		var plant: Node2D = occupied_tiles[tile_coords]
		if not is_instance_valid(plant): continue
		
		# Deduplicate multi-tile objects
		if processed_objects.has(plant): continue
		processed_objects[plant] = true
		
		# Only save objects with a buildable_id
		if not plant.has_meta("buildable_id"): continue
		
		var save_coords = tile_coords
		# Ensure we save the center coordinate for multi-tile objects
		if plant.has_method("get_center_tile"):
			save_coords = plant.get_center_tile()
		
		var data: Dictionary = {
			"x": save_coords.x,
			"y": save_coords.y,
			"buildable_id": plant.get_meta("buildable_id")
		}
		
		# Delegate detailed saving to object itself
		if plant.has_method("get_save_data"):
			var extra: Dictionary = plant.get_save_data()
			data.merge(extra)
			
		plants_data.append(data)
		
	return { "plants": plants_data }

## Frees objects owned by the planting system before restoring a save.
func _clear_existing_objects() -> void:
	var to_free: Array[Node] = []

	for obj in occupied_tiles.values():
		if is_instance_valid(obj) and obj not in to_free:
			to_free.append(obj)

	if ysort_root:
		for child in ysort_root.get_children():
			if child.has_meta("buildable_id") and child not in to_free:
				to_free.append(child)

	for tile in _saved_ground_tiles.keys():
		_restore_ground_tile(tile)

	occupied_tiles.clear()

	for obj in to_free:
		obj.queue_free()

func from_save_data(data: Dictionary) -> void:
	if not data.has("plants"): return

	_is_loading = true
	# Loading into an already-populated world must not duplicate objects.
	_clear_existing_objects()
	
	for entry in data["plants"]:
		var coords: Vector2i = Vector2i(entry["x"], entry["y"])
		var id: String = entry.get("buildable_id", "")
		
		var item: BuildableItem = Registries.get_buildable(id)
		if not item or not item.scene: continue
		
		# Spawn
		var instance: Node2D = item.scene.instantiate() as Node2D
		var pos: Vector2 = tile_map.map_to_local(coords)
		
		var offset: Vector2 = item.placement_offset
		if not item.ignore_system_offset:
			offset += placement_manager.plant_offset
			
		instance.global_position = pos + offset
		instance.set_meta("buildable_id", id)
		
		# Set placement data (Crucial for multi-tile objects like StoneDeposit)
		if instance.has_method("set_placement_data"):
			instance.set_placement_data(coords, false)
		
		ysort_root.add_child(instance)
		
		# Restore State BEFORE registering (so orientation/footprint is known)
		if instance.has_method("load_save_data"):
			instance.load_save_data(entry)
			
		register_object(coords, instance)
	_is_loading = false
	_check_mouse_union_flag()
