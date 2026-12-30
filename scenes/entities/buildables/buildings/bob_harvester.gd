class_name BobHarvester
extends Node2D

## Deployable 2x2 quarry harvester robot (BOB).
## Scans every 2.0s for StoneDeposit, MossyGranite, and GeodeNode within 20 tiles
## (640px), harvests up to 3 ready nodes per cycle, and deposits yields into the
## nearest StorageBuilding (or Mycelial linked container), falling back to Inventory.

signal harvested_node(target: Node2D, drops: Dictionary)

const FOOTPRINT_SIZE: Vector2i = Vector2i(2, 2)
const SCAN_INTERVAL: float = 2.0
const SCAN_RADIUS_TILES: int = 20
const SCAN_RADIUS_PX: float = float(SCAN_RADIUS_TILES) * 32.0
const MAX_NODES_PER_CYCLE: int = 3
const BEAM_DURATION: float = 0.35

@export var is_flipped: bool = false
var center_tile: Vector2i = Vector2i.ZERO
var total_harvested: int = 0

var _scan_timer: float = 0.0
var _active_beams: Array[Dictionary] = []

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D


func _ready() -> void:
	add_to_group("bob_harvester")


func _process(delta: float) -> void:
	if not _active_beams.is_empty():
		var kept: Array[Dictionary] = []
		for beam in _active_beams:
			var t: float = float(beam["time_left"]) - delta
			if t > 0.0:
				beam["time_left"] = t
				kept.append(beam)
		_active_beams = kept
		queue_redraw()

	_scan_timer += delta
	if _scan_timer >= SCAN_INTERVAL:
		_scan_timer = 0.0
		_run_harvest_cycle()


func _draw() -> void:
	for beam in _active_beams:
		var alpha: float = clampf(float(beam["time_left"]) / BEAM_DURATION, 0.0, 1.0)
		var target_local: Vector2 = beam["target_local"]
		draw_line(Vector2(0.0, -18.0), target_local, Color(1.0, 0.86, 0.38, alpha * 0.85), 2.5, true)
		draw_circle(target_local, 5.0 * alpha, Color(1.0, 0.94, 0.62, alpha))


func _run_harvest_cycle() -> void:
	var candidates: Array[Node2D] = _find_harvestable_nodes()
	if candidates.is_empty():
		return

	var harvested_count: int = 0
	for node in candidates:
		if harvested_count >= MAX_NODES_PER_CYCLE:
			break
		if not is_instance_valid(node) or not node.has_method("harvest"):
			continue
		var drops: Dictionary = node.harvest()
		if drops.is_empty():
			continue

		harvested_count += 1
		_deposit_drops(drops)
		harvested_node.emit(node, drops)
		_active_beams.append({
			"target_local": to_local(node.global_position + Vector2(0.0, -10.0)),
			"time_left": BEAM_DURATION,
		})

	if harvested_count > 0:
		queue_redraw()


func _find_harvestable_nodes() -> Array[Node2D]:
	var tree: SceneTree = get_tree()
	if tree == null:
		return []

	var seen: Dictionary = {}
	var results: Array[Node2D] = []
	var max_dist_sq: float = SCAN_RADIUS_PX * SCAN_RADIUS_PX

	for group_name in ["stone_deposit", "mossy_granite", "geode_node"]:
		for node in tree.get_nodes_in_group(group_name):
			_try_collect_candidate(node, max_dist_sq, seen, results)

	for ps in tree.get_nodes_in_group("planting_system"):
		if "occupied_tiles" in ps and ps.occupied_tiles is Dictionary:
			for tile_node in ps.occupied_tiles.values():
				if tile_node is StoneDeposit or tile_node is MossyGranite or tile_node is GeodeNode:
					_try_collect_candidate(tile_node, max_dist_sq, seen, results)

	results.sort_custom(func(a: Node2D, b: Node2D) -> bool:
		return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position)
	)
	return results


func _try_collect_candidate(node: Variant, max_dist_sq: float, seen: Dictionary, out: Array[Node2D]) -> void:
	if node == null or not is_instance_valid(node) or not (node is Node2D):
		return
	var n2d: Node2D = node as Node2D
	var id: int = n2d.get_instance_id()
	if seen.has(id):
		return
	seen[id] = true
	if global_position.distance_squared_to(n2d.global_position) > max_dist_sq:
		return
	if n2d.has_method("is_harvest_ready") and not bool(n2d.is_harvest_ready()):
		return
	out.append(n2d)


func _deposit_drops(drops: Dictionary) -> void:
	var item_id: String = str(drops.get("item_id", ""))
	var amount: int = int(drops.get("amount", 0))
	if not item_id.is_empty() and amount > 0:
		_deposit_item(item_id, amount)

	if drops.has("extra_items") and drops["extra_items"] is Array:
		for extra in drops["extra_items"]:
			if extra is Dictionary:
				var extra_id: String = str(extra.get("item_id", ""))
				var extra_amt: int = int(extra.get("amount", 0))
				if not extra_id.is_empty() and extra_amt > 0:
					_deposit_item(extra_id, extra_amt)


func _deposit_item(item_id: String, amount: int) -> void:
	var item: InventoryItem = Registries.get_item(item_id) if Registries != null else null
	if item == null or amount <= 0:
		return

	var remaining: int = amount

	# Try nearest barrels first.
	var barrels: Array[Node2D] = []
	var tree: SceneTree = get_tree()
	if tree != null:
		for node in tree.get_nodes_in_group("storage_barrel"):
			if is_instance_valid(node) and node is Node2D:
				barrels.append(node as Node2D)
	barrels.sort_custom(func(a: Node2D, b: Node2D) -> bool:
		return global_position.distance_squared_to(a.global_position) < global_position.distance_squared_to(b.global_position)
	)

	for barrel in barrels:
		if remaining <= 0:
			break
		if barrel.has_method("get_container"):
			var container: ContainerInventory = barrel.get_container() as ContainerInventory
			if container != null:
				remaining -= container.add_item_quantity(item, remaining)

	# Try Mycelial linked containers if any remain.
	if remaining > 0 and ProgressionManager != null and ProgressionManager.is_stuart_available():
		for container in ProgressionManager.get_linked_containers():
			if remaining <= 0:
				break
			if container != null and container.has_method("add_item_quantity"):
				remaining -= int(container.add_item_quantity(item, remaining))

	# Fallback to player inventory.
	if remaining > 0 and Inventory != null:
		Inventory.add_item(item, remaining)
		total_harvested += remaining
		remaining = 0

	var stored: int = amount - remaining
	if stored > 0:
		total_harvested += stored


func set_placement_data(center: Vector2i, flipped: bool) -> void:
	center_tile = center
	is_flipped = flipped


func get_center_tile() -> Vector2i:
	return center_tile


func get_occupied_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for offset in BuildableItem.compute_footprint_offsets(FOOTPRINT_SIZE):
		tiles.append(center_tile + offset)
	return tiles


func get_save_data() -> Dictionary:
	return {
		"center_tile_x": center_tile.x,
		"center_tile_y": center_tile.y,
		"is_flipped": is_flipped,
		"total_harvested": total_harvested,
		"version": 1,
	}


func load_save_data(data: Dictionary) -> void:
	if data.has("center_tile_x") and data.has("center_tile_y"):
		center_tile = Vector2i(int(data["center_tile_x"]), int(data["center_tile_y"]))
	if data.has("is_flipped"):
		is_flipped = bool(data["is_flipped"])
	total_harvested = int(data.get("total_harvested", 0))
