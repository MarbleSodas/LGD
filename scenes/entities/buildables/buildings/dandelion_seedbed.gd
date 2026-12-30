class_name DandelionSeedbed
extends Node2D

## 2x2 cultivated Dandelion Seedbed with hydration, fertilizer, and tier bonuses.
## Base growth speed is +100% over wild dandelions (2x speed), scaling further
## with ProgressionManager.seedbed_tier (I: +25%, II: +50%, III: +75%).

signal harvested(item_id: String, amount: int)
signal harvest_ready

const FOOTPRINT_SIZE: Vector2i = Vector2i(2, 2)
const WILD_GROWTH_SECONDS: float = 6.0
const WISH_FERTILIZER_MINUTES: float = 720.0
const SUPER_WISH_NECTAR_MINUTES: float = 1440.0
const HARVEST_ITEM_ID: String = "dandelion_tuft"

@export var is_flipped: bool = false
var center_tile: Vector2i = Vector2i.ZERO
var is_permanent: bool = false
var harvest_item_id: String = HARVEST_ITEM_ID
var harvest_time: float = 0.5
var regrows: bool = true

var growth_progress: float = 0.0
var fertilizer_minutes_left: float = 0.0
var super_nectar_minutes_left: float = 0.0
var _was_ready: bool = false

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D


func _ready() -> void:
	add_to_group("dandelion_seedbed")
	if ProgressionManager != null and not ProgressionManager.hydration_changed.is_connected(_on_hydration_changed):
		ProgressionManager.hydration_changed.connect(_on_hydration_changed)
	queue_redraw()


func _process(delta: float) -> void:
	var needs_redraw: bool = false

	# Tick growth while not yet ready.
	if growth_progress < 1.0:
		var tier: int = ProgressionManager.seedbed_tier if ProgressionManager != null else 0
		var speed_mult: float = 2.0 * (1.0 + 0.25 * float(tier))
		if is_hydrated():
			speed_mult *= 1.15
		growth_progress = minf(1.0, growth_progress + (delta * speed_mult) / WILD_GROWTH_SECONDS)
		needs_redraw = true
		if growth_progress >= 1.0 and not _was_ready:
			_was_ready = true
			harvest_ready.emit()

	# Tick fertilizer and super nectar in game-minutes synced to TimeManager.
	if TimeManager != null and TimeManager.is_unlocked and not TimeManager.is_time_paused:
		var game_minutes: float = delta * TimeManager.GAME_MINUTES_PER_REAL_SECOND * TimeManager.time_scale
		if game_minutes > 0.0:
			if fertilizer_minutes_left > 0.0:
				fertilizer_minutes_left = maxf(0.0, fertilizer_minutes_left - game_minutes)
				needs_redraw = true
			if super_nectar_minutes_left > 0.0:
				super_nectar_minutes_left = maxf(0.0, super_nectar_minutes_left - game_minutes)
				needs_redraw = true

	_update_visual_tint()
	if needs_redraw:
		queue_redraw()


func _on_hydration_changed() -> void:
	_update_visual_tint()
	queue_redraw()


func _update_visual_tint() -> void:
	if sprite == null:
		return
	if super_nectar_minutes_left > 0.0:
		sprite.modulate = Color(1.08, 1.02, 0.86, 1.0)
	elif fertilizer_minutes_left > 0.0:
		sprite.modulate = Color(1.04, 1.04, 0.90, 1.0)
	elif is_hydrated():
		sprite.modulate = Color(0.92, 1.02, 1.04, 1.0)
	else:
		sprite.modulate = Color.WHITE


func _draw() -> void:
	# Progress bar at base of the 2x2 plot.
	var bar_w: float = 48.0
	var bar_h: float = 5.0
	var bar_pos := Vector2(-bar_w * 0.5, -2.0)
	draw_rect(Rect2(bar_pos, Vector2(bar_w, bar_h)), Color(0.18, 0.14, 0.12, 0.65), true)
	var fill_color: Color = Color(1.0, 0.88, 0.42, 0.95) if is_harvest_ready() else Color(0.62, 0.88, 0.48, 0.9)
	if super_nectar_minutes_left > 0.0:
		fill_color = Color(1.0, 0.72, 0.92, 0.95)
	draw_rect(Rect2(bar_pos + Vector2(1.0, 1.0), Vector2((bar_w - 2.0) * clampf(growth_progress, 0.0, 1.0), bar_h - 2.0)), fill_color, true)

	# Small top indicators for hydration & fertilizer.
	var badge_y: float = -54.0
	if is_hydrated():
		draw_circle(Vector2(-12.0, badge_y), 4.0, Color(0.32, 0.82, 0.96, 0.92))
	if fertilizer_minutes_left > 0.0:
		draw_circle(Vector2(0.0, badge_y), 4.0, Color(0.98, 0.84, 0.34, 0.92))
	if super_nectar_minutes_left > 0.0:
		draw_circle(Vector2(12.0, badge_y), 4.5, Color(1.0, 0.62, 0.90, 0.95))

	if is_harvest_ready():
		draw_circle(Vector2(0.0, -34.0), 7.0, Color(1.0, 0.98, 0.84, 0.55))


# ------------------------------------------------------------------------------
# Public API
# ------------------------------------------------------------------------------

func set_placement_data(center: Vector2i, flipped: bool) -> void:
	center_tile = center
	is_flipped = flipped
	queue_redraw()


func get_center_tile() -> Vector2i:
	return center_tile


func get_occupied_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for offset in BuildableItem.compute_footprint_offsets(FOOTPRINT_SIZE):
		tiles.append(center_tile + offset)
	return tiles


func get_harvest_tile() -> Vector2i:
	return center_tile


func is_hydrated() -> bool:
	if ProgressionManager == null:
		return false
	if ProgressionManager.is_tile_hydrated(center_tile):
		return true
	for tile in get_occupied_tiles():
		if ProgressionManager.is_tile_hydrated(tile):
			return true
	return false


func is_fertilized() -> bool:
	return fertilizer_minutes_left > 0.0 or super_nectar_minutes_left > 0.0


func apply_fertilizer(item_id: String) -> bool:
	match item_id:
		"wish_fertilizer":
			fertilizer_minutes_left = WISH_FERTILIZER_MINUTES
			_update_visual_tint()
			queue_redraw()
			return true
		"super_wish_nectar":
			super_nectar_minutes_left = SUPER_WISH_NECTAR_MINUTES
			growth_progress = 1.0
			if not _was_ready:
				_was_ready = true
				harvest_ready.emit()
			_update_visual_tint()
			queue_redraw()
			return true
		_:
			return false


func is_harvest_ready() -> bool:
	return growth_progress >= 1.0


func harvest() -> Dictionary:
	if not is_harvest_ready():
		return {}

	var tier: int = ProgressionManager.seedbed_tier if ProgressionManager != null else 0
	var mult: float = 1.0
	if ProgressionManager != null:
		mult = ProgressionManager.get_dandelion_yield_multiplier(
			true,
			tier,
			is_hydrated(),
			fertilizer_minutes_left > 0.0,
			super_nectar_minutes_left > 0.0
		)
	var amount: int = maxi(1, int(ceilf(mult)))

	growth_progress = 0.0
	_was_ready = false
	harvested.emit(HARVEST_ITEM_ID, amount)
	queue_redraw()

	return {
		"item_id": HARVEST_ITEM_ID,
		"amount": amount,
	}


func interact() -> void:
	# Allow fertilizing if player carries Super Wish Nectar or Wish Fertilizer while growing.
	if not is_harvest_ready() and Inventory != null:
		if Inventory.count_item("super_wish_nectar") > 0 and super_nectar_minutes_left <= 0.0:
			if Inventory.consume_item("super_wish_nectar", 1):
				apply_fertilizer("super_wish_nectar")
				return
		if Inventory.count_item("wish_fertilizer") > 0 and fertilizer_minutes_left <= 0.0:
			if Inventory.consume_item("wish_fertilizer", 1):
				apply_fertilizer("wish_fertilizer")
				return

	# Harvest directly into Inventory if ready.
	if is_harvest_ready():
		var drops: Dictionary = harvest()
		if not drops.is_empty() and Inventory != null and Registries != null:
			var item: InventoryItem = Registries.get_item(str(drops["item_id"]))
			if item != null:
				Inventory.add_item(item, int(drops["amount"]))


# ------------------------------------------------------------------------------
# Save / Load
# ------------------------------------------------------------------------------

func get_save_data() -> Dictionary:
	return {
		"center_tile_x": center_tile.x,
		"center_tile_y": center_tile.y,
		"is_flipped": is_flipped,
		"growth_progress": growth_progress,
		"fertilizer_minutes_left": fertilizer_minutes_left,
		"super_nectar_minutes_left": super_nectar_minutes_left,
		"version": 1,
	}


func load_save_data(data: Dictionary) -> void:
	if data.has("center_tile_x") and data.has("center_tile_y"):
		center_tile = Vector2i(int(data["center_tile_x"]), int(data["center_tile_y"]))
	if data.has("is_flipped"):
		is_flipped = bool(data["is_flipped"])
	growth_progress = clampf(float(data.get("growth_progress", 0.0)), 0.0, 1.0)
	fertilizer_minutes_left = maxf(0.0, float(data.get("fertilizer_minutes_left", 0.0)))
	super_nectar_minutes_left = maxf(0.0, float(data.get("super_nectar_minutes_left", 0.0)))
	_was_ready = growth_progress >= 1.0
	_update_visual_tint()
	queue_redraw()
