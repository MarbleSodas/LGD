class_name InteractionManager
extends Node2D

## Manages player interaction with the world (Harvesting, Opening containers).
## Handles hovering highlights, range checks, and progress bars.

## Maximum distance from the player's InteractArea to a target for interaction.
const INTERACT_RANGE: float = 64.0

# --- Configuration ---
@export var tile_size: Vector2 = Vector2(32, 32)
@export var interact_highlight_color: Color = Color(1.0, 1.0, 0.0, 1.0) # Yellow (Out of range)
@export var interact_ready_color: Color = Color(0.0, 1.0, 0.0, 1.0)    # Green (Ready)
@export var interact_building_color: Color = Color(0.3, 0.5, 1.0, 1.0) # Blue (Building)

# --- Dependencies ---
var planting_system: PlantingSystem
var tile_map: TileMapLayer
var player: CharacterBody2D
var interact_area: Area2D

# --- Resources ---
var floating_text_scene = preload("res://ui/components/floating_text.tscn")
var progress_bar_scene = preload("res://ui/components/harvest_progress_bar.tscn")

# --- State ---
var hovered_tile: Vector2i = Vector2i.ZERO
var hovered_object: Node2D = null
var current_tile_center: Vector2 = Vector2.ZERO

# Harvesting State
var is_harvesting: bool = false
var harvest_target: Node2D = null
var harvest_timer: float = 0.0
var current_progress_bar: Control = null

# Building Interaction State
var current_interacting_building: Node2D = null

func _ready() -> void:
	name = "InteractionManager"

func setup(system: PlantingSystem, _tile_map: TileMapLayer, _player: CharacterBody2D, _interact_area: Area2D) -> void:
	planting_system = system
	tile_map = _tile_map
	player = _player
	interact_area = _interact_area

# --- Public API ---

func activate() -> void:
	queue_redraw()

func deactivate() -> void:
	if is_instance_valid(hovered_object) and hovered_object.has_method("on_hover_exit"):
		hovered_object.on_hover_exit()
	_cancel_harvest()
	hovered_object = null
	hovered_tile = Vector2i(-999, -999)
	queue_redraw()

func update(delta: float) -> void:
	# 1. Update Hover
	_update_hover()

	# 2. Process Harvest
	if is_harvesting:
		_process_harvest(delta)

	# 3. Auto-Harvest (Hold Key)
	if Input.is_action_pressed("harvest") and not is_harvesting:
		if hovered_object and _is_in_range(hovered_object):
			# Only auto-harvest plants (not chests); seedbeds auto-harvest only when ready.
			if hovered_object.has_method("harvest"):
				if not (hovered_object is DandelionSeedbed) or hovered_object.is_harvest_ready():
					_interact_with(hovered_object)

func _draw() -> void:
	if hovered_object:
		_draw_interaction_highlight()

func handle_input(event: InputEvent) -> void:
	if event.is_action_pressed("harvest"):
		# Case 1: Toggle logic for building interactions
		if current_interacting_building:
			# If interaction is open, ANY interact press should close it
			_close_current_interaction()
			get_viewport().set_input_as_handled()
			return

		# Case 2: Standard Interaction
		if hovered_object and _is_in_range(hovered_object):
			_interact_with(hovered_object)
			get_viewport().set_input_as_handled()

	elif event.is_action_released("harvest"):
		if is_harvesting:
			_cancel_harvest()

# --- Logic ---

func _set_hovered_object(new_object: Node2D, new_tile: Vector2i) -> void:
	if new_object != hovered_object:
		if is_instance_valid(hovered_object) and hovered_object.has_method("on_hover_exit"):
			hovered_object.on_hover_exit()
		hovered_object = new_object
		if is_instance_valid(hovered_object) and hovered_object.has_method("on_hover_enter"):
			hovered_object.on_hover_enter()
	hovered_tile = new_tile

func _update_hover() -> void:
	if not tile_map: return

	var mouse_pos: Vector2 = get_global_mouse_position()

	# Priority 1: In-range mouse-hovered entity (e.g. NPC), excluding proximity hotspots.
	var entity: Node2D = _get_entity_under_mouse(mouse_pos)
	if entity and _is_in_range(entity):
		_set_hovered_object(entity, Vector2i(-999, -999))
		current_tile_center = entity.global_position
		queue_redraw()
		return

	# Priority 2: In-range mouse-hovered tile object (excluding buildings whose
	# doors/counters use proximity prompts instead of tile highlights).
	var tile_coords: Vector2i = tile_map.local_to_map(mouse_pos)
	var tile_center: Vector2 = tile_map.map_to_local(tile_coords)
	var tile_obj: Node2D = planting_system.get_object_at(tile_coords)
	if tile_obj is CozyCottage or tile_obj is BuceesStore:
		tile_obj = null

	if tile_obj and _is_in_range(tile_obj):
		_set_hovered_object(tile_obj, tile_coords)
		current_tile_center = tile_center
		if is_harvesting and harvest_target and not _is_in_range(harvest_target):
			_cancel_harvest()
		queue_redraw()
		return

	# Priority 3: Proximity-based hotspots (e.g. CozyCottage door and taskboard).
	var proximity_hotspot: Node2D = _get_closest_proximity_hotspot()
	if proximity_hotspot:
		_set_hovered_object(proximity_hotspot, Vector2i(-999, -999))
		current_tile_center = proximity_hotspot.global_position
		if is_harvesting and harvest_target and not _is_in_range(harvest_target):
			_cancel_harvest()
		queue_redraw()
		return

	# Fallback: Out-of-range mouse hover (yellow indicator for distant targets).
	if entity:
		_set_hovered_object(entity, Vector2i(-999, -999))
		current_tile_center = entity.global_position
		queue_redraw()
		return

	current_tile_center = tile_center
	_set_hovered_object(tile_obj, tile_coords)

	# If moving while harvesting, check range break
	if is_harvesting and harvest_target:
		if not _is_in_range(harvest_target):
			_cancel_harvest()

	# Always redraw to update dynamic range color or clear stale highlight
	queue_redraw()

func _get_closest_proximity_hotspot() -> Node2D:
	if not is_inside_tree() or not interact_area:
		return null
	if current_interacting_building != null:
		return null
	if DialogueManager and DialogueManager.is_active():
		return null

	var interact_pos: Vector2 = interact_area.global_position
	var best: Node2D = null
	var best_dist: float = _get_effective_interact_range()
	for node in get_tree().get_nodes_in_group(CozyCottageHotspot.GROUP_PROXIMITY_HOTSPOTS):
		if not (node is Node2D) or not is_instance_valid(node) or node.is_queued_for_deletion():
			continue
		var hotspot: Node2D = node as Node2D
		if not hotspot.is_visible_in_tree():
			continue
		var dist: float = interact_pos.distance_to(hotspot.global_position)
		if dist <= best_dist:
			best_dist = dist
			best = hotspot
	return best

func _get_entity_under_mouse(pos: Vector2) -> Node2D:
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsPointQueryParameters2D.new()
	query.position = pos
	query.collide_with_areas = true # Check areas (NPCs might be Area2D or have one)
	query.collide_with_bodies = true
	query.collision_mask = 1 | 2 | 4 # Check standard layers (adjust if needed)

	var results = space_state.intersect_point(query)
	for result in results:
		var collider = result.collider
		if collider is CozyCottageHotspot or collider.is_in_group(CozyCottageHotspot.GROUP_PROXIMITY_HOTSPOTS):
			continue
		if collider.has_method("interact") and not collider.has_method("harvest"): # Distinguish from plants if needed
			return collider
	return null

## Public range check used by the interaction logic and debug overlay.
func is_in_range(target: Node2D) -> bool:
	return _is_in_range(target)

func _get_effective_interact_range() -> float:
	var mult: float = (
		ProgressionManager.get_pickup_radius_multiplier()
		if ProgressionManager != null
		else 1.0
	)
	return INTERACT_RANGE * mult

func _is_in_range(target: Node2D) -> bool:
	if not is_instance_valid(target) or not interact_area: return false

	# Simple distance check scaled by pickup radius multiplier
	var max_dist: float = _get_effective_interact_range()

	# Check distance to ANY occupied tile for multi-tile objects
	if target.has_method("get_occupied_tiles"):
		var tiles = target.get_occupied_tiles()
		if not tiles.is_empty():
			var min_dist = 9999.0
			var interact_pos = interact_area.global_position

			for tile_coords in tiles:
				# Get center of the tile
				var tile_center = tile_map.map_to_local(tile_coords)
				var dist = interact_pos.distance_to(tile_center)
				if dist < min_dist:
					min_dist = dist

			return min_dist <= max_dist

	# Fallback: Distance to object origin
	return target.global_position.distance_to(interact_area.global_position) <= max_dist

func _interact_with(target: Node2D) -> void:
	if is_harvesting: return

	# Case 0: Dandelion Seedbed (fertilize when growing, harvest when ready)
	if target is DandelionSeedbed:
		var seedbed: DandelionSeedbed = target as DandelionSeedbed
		if seedbed.is_harvest_ready():
			_start_harvest(seedbed)
		else:
			var had_super: bool = seedbed.super_nectar_minutes_left > 0.0
			var had_fert: bool = seedbed.fertilizer_minutes_left > 0.0
			seedbed.interact()
			if not had_super and seedbed.super_nectar_minutes_left > 0.0:
				_spawn_text(seedbed.global_position, "Super Nectar Applied!")
			elif not had_fert and seedbed.fertilizer_minutes_left > 0.0:
				_spawn_text(seedbed.global_position, "Fertilized!")
		return

	# Case 1: Building / NPC / Pickup / Prop (Immediate Interaction)
	if target.has_method("interact"):
		var is_instant_entity: bool = (
			target is NPCBase
			or target is WorldPickup
			or target is Dandeloon
			or target is DecorProp
		)
		if not is_instant_entity:
			current_interacting_building = target
		target.interact()
		return

	# Case 2: Plant (Harvesting with Timer)
	_start_harvest(target)

func _start_harvest(target: Node2D) -> void:
	if not target.has_method("harvest"): return
	if target.has_method("is_harvest_ready") and not target.is_harvest_ready(): return

	is_harvesting = true
	harvest_target = target
	harvest_timer = 0.0

	_create_progress_bar(target)

func _create_progress_bar(target: Node2D) -> void:
	if current_progress_bar: current_progress_bar.queue_free()

	current_progress_bar = progress_bar_scene.instantiate()
	add_child(current_progress_bar)
	current_progress_bar.global_position = target.global_position + Vector2(-12, 16)
	current_progress_bar.visible = true

func _process_harvest(delta: float) -> void:
	if not is_instance_valid(harvest_target):
		_cancel_harvest()
		return

	var duration = harvest_target.get("harvest_time") if "harvest_time" in harvest_target else 0.5
	harvest_timer += delta

	if current_progress_bar:
		if current_progress_bar.has_method("update_progress"):
			current_progress_bar.update_progress(harvest_timer, duration)
		else:
			current_progress_bar.value = (harvest_timer / duration) * 100

	if harvest_timer >= duration:
		_complete_harvest()

func _complete_harvest() -> void:
	var target = harvest_target
	_cancel_harvest()

	if not is_instance_valid(target): return

	var drops = target.harvest()
	if drops.is_empty(): return

	var harvested_id: String = str(drops.get("item_id", ""))
	if AudioManager:
		AudioManager.play_named_sfx(&"harvest_pop", -3.0, 0.05)
	var vfx_parent: Node = get_tree().current_scene if get_tree() and get_tree().current_scene else get_parent()
	CozyVfx.spawn_harvest_burst(vfx_parent, target.global_position, harvested_id)

	# Give Item(s)
	if Inventory and Registries:
		var item = Registries.get_item(drops.get("item_id", ""))
		var amount = drops.get("amount", 1)
		if item:
			Inventory.add_item(item, amount)
			_spawn_text(target.global_position, "+%d" % amount, item.icon)

		var extra_items: Variant = drops.get("extra_items", [])
		if extra_items is Array:
			var extra_idx: int = 0
			for extra_var in extra_items:
				if not (extra_var is Dictionary):
					continue
				var extra_dict: Dictionary = extra_var
				var extra_id: String = str(extra_dict.get("item_id", ""))
				var extra_amt: int = int(extra_dict.get("amount", 0))
				if extra_id.is_empty() or extra_amt <= 0:
					continue
				var extra_item: InventoryItem = Registries.get_item(extra_id)
				if extra_item:
					Inventory.add_item(extra_item, extra_amt)
					extra_idx += 1
					_spawn_text(
						target.global_position + Vector2(0.0, -16.0 * float(extra_idx)),
						"+%d" % extra_amt,
						extra_item.icon
					)

	# Check if destroyed
	if not is_instance_valid(target) or target.is_queued_for_deletion():
		# Need to remove from system
		var tile = planting_system.occupied_tiles.find_key(target)
		if tile:
			planting_system.remove_object(tile)

func _cancel_harvest() -> void:
	is_harvesting = false
	harvest_target = null
	harvest_timer = 0.0
	if current_progress_bar:
		current_progress_bar.queue_free()
		current_progress_bar = null

func _spawn_text(pos: Vector2, text: String, icon: Texture2D = null) -> void:
	var target_parent: Node = get_tree().current_scene if get_tree() and get_tree().current_scene else get_parent()
	FloatingText.spawn(target_parent, pos + Vector2(0, -20), text, icon)

# --- Interaction State Management ---

func _close_current_interaction() -> void:
	if not is_instance_valid(current_interacting_building):
		current_interacting_building = null
		return

	# Close via the building's API if available
	if current_interacting_building.has_method("close_interaction"):
		current_interacting_building.close_interaction()

	# Clear reference
	current_interacting_building = null

func on_building_closed(building: Node2D) -> void:
	# Callback from building when closed by other means (Escape, Close Button)
	if current_interacting_building == building:
		current_interacting_building = null

# --- Visuals ---

func _draw_interaction_highlight() -> void:
	if not is_instance_valid(hovered_object): return
	if (
		hovered_object is CozyCottage
		or hovered_object is BuceesStore
		or hovered_object is CozyCottageHotspot
		or hovered_object.is_in_group(CozyCottageHotspot.GROUP_PROXIMITY_HOTSPOTS)
	):
		return

	var in_range = _is_in_range(hovered_object)
	var col = interact_highlight_color

	if hovered_object.has_method("is_harvest_ready"):
		# Plant
		if in_range and hovered_object.is_harvest_ready():
			col = interact_ready_color
	else:
		# Building / Entity
		if in_range:
			col = interact_building_color

	if hovered_object.is_in_group("interactable"):
		# Skip highlight for NPCs that have their own interact prompt
		if hovered_object is NPCBase:
			return

		draw_circle(to_local(current_tile_center), 20.0, col)
		draw_circle(to_local(current_tile_center), 22.0, col, false, 2.0)
	else:
		_draw_tile_outline(current_tile_center, col)

func _draw_tile_outline(center: Vector2, color: Color) -> void:
	var half = tile_size / 2.0
	var local = to_local(center)
	draw_rect(Rect2(local - half, tile_size), color, false, 1.0)
