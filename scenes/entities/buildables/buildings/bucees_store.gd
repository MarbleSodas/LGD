class_name BuceesStore
extends Node2D

## Bucee's Store trading post building.
##
## Exposes a deterministic 6-slot daily stock seeded by (world_id + current_day)
## where players trade Dandelion Tufts for meadow supplies and seeds/resources.

signal stock_updated
signal purchase_completed(slot_index: int, item_id: String, quantity: int, cost: int)
signal enter_store_requested(store: BuceesStore)

const GROUP_NAME: String = "bucees_store"
const CURRENCY_ITEM_ID: String = "dandelion_tuft"
const STOCK_SLOT_COUNT: int = 6
const FOOTPRINT_SIZE: Vector2i = Vector2i(6, 2)
const DOOR_LOCAL_OFFSET: Vector2 = Vector2(32.0, -22.0)

# GDD §3.7 deterministic 6-slot daily stock pools:
#   Slot 0-1: Materials & Utility
#   Slot 2-3: Cozy Decor
#   Slot 4:   Rare / Seasonal (Holiday guaranteed themed item)
#   Slot 5:   Milestone / Permanent (Bicycle after Car Sale if unowned)
const MATERIAL_UTILITY_POOL: Array = [
	{"item_id": "wood", "quantity": 20, "cost": 55, "category": "Material"},
	{"item_id": "wood", "quantity": 35, "cost": 95, "category": "Material"},
	{"item_id": "stone", "quantity": 15, "cost": 65, "category": "Material"},
	{"item_id": "stone", "quantity": 25, "cost": 105, "category": "Material"},
	{"item_id": "shroom", "quantity": 15, "cost": 75, "category": "Material"},
	{"item_id": "acorn", "quantity": 10, "cost": 65, "category": "Material"},
	{"item_id": "wish_fertilizer", "quantity": 3, "cost": 180, "category": "Utility"},
	{"item_id": "dandelion_fiber", "quantity": 10, "cost": 140, "category": "Utility"},
]

const CORE_MATERIAL_POOL: Array = [
	{"item_id": "wood", "quantity": 20, "cost": 55, "category": "Material"},
	{"item_id": "stone", "quantity": 15, "cost": 65, "category": "Material"},
	{"item_id": "shroom", "quantity": 15, "cost": 75, "category": "Material"},
	{"item_id": "acorn", "quantity": 10, "cost": 65, "category": "Material"},
]

const DECOR_POOL: Array = [
	{"item_id": "wish_lantern", "quantity": 1, "cost": 160, "category": "Decor"},
	{"item_id": "mushroom_stool", "quantity": 1, "cost": 140, "category": "Decor"},
	{"item_id": "wooden_fence", "quantity": 4, "cost": 120, "category": "Decor"},
	{"item_id": "stepping_stones", "quantity": 4, "cost": 110, "category": "Decor"},
	{"item_id": "flower_barrel", "quantity": 1, "cost": 190, "category": "Decor"},
	{"item_id": "park_bench", "quantity": 1, "cost": 260, "category": "Decor"},
]

const RARE_SEASONAL_POOL: Array = [
	{"item_id": "mouse_hat", "quantity": 1, "cost": 450, "category": "Rare"},
	{"item_id": "mouse_scarf", "quantity": 1, "cost": 450, "category": "Rare"},
	{"item_id": "echo_petals", "quantity": 3, "cost": 380, "category": "Rare"},
	{"item_id": "wish_shard", "quantity": 2, "cost": 500, "category": "Rare"},
]

const HOLIDAY_THEMED_POOL: Array = [
	{"item_id": "wish_lantern", "quantity": 2, "cost": 220, "category": "Holiday"},
	{"item_id": "echo_petals", "quantity": 5, "cost": 420, "category": "Holiday"},
	{"item_id": "mouse_hat", "quantity": 1, "cost": 360, "category": "Holiday"},
	{"item_id": "wish_shard", "quantity": 3, "cost": 540, "category": "Holiday"},
]

const MILESTONE_FALLBACK_POOL: Array = [
	{"item_id": "park_bench", "quantity": 1, "cost": 240, "category": "Decor"},
	{"item_id": "flower_barrel", "quantity": 1, "cost": 180, "category": "Decor"},
	{"item_id": "wish_lantern", "quantity": 2, "cost": 260, "category": "Decor"},
	{"item_id": "dandelion_fiber", "quantity": 20, "cost": 240, "category": "Utility"},
]

const BICYCLE_OFFER: Dictionary = {
	"item_id": "bicycle",
	"quantity": 1,
	"cost": 1500,
	"category": "Milestone",
}

var is_interacting: bool = false
var _center_tile: Vector2i = Vector2i.ZERO
var _flipped: bool = false
var _active_hotspot: Node2D = null
var _stock_day: int = -1
var _stock_world_id: String = ""
var _daily_stock: Array[Dictionary] = []
var _purchased_slots: Array[bool] = []

@onready var sprite: Sprite2D = get_node_or_null("Sprite2D") as Sprite2D
@onready var shop_area: BuceesStoreHotspot = get_node_or_null("ShopInteractArea") as BuceesStoreHotspot


func set_placement_data(center_tile: Vector2i, flipped: bool) -> void:
	_center_tile = center_tile
	_flipped = flipped


func get_center_tile() -> Vector2i:
	return _center_tile


func get_occupied_tiles() -> Array[Vector2i]:
	var tiles: Array[Vector2i] = []
	for offset: Vector2i in BuildableItem.compute_footprint_offsets(FOOTPRINT_SIZE):
		tiles.append(_center_tile + offset)
	return tiles


func _ready() -> void:
	add_to_group(GROUP_NAME)
	if TimeManager and not TimeManager.day_started.is_connected(_on_day_started):
		TimeManager.day_started.connect(_on_day_started)
	refresh_daily_stock()


func _on_day_started(_day: int, _season: int = 0, _dom: int = 0, _year: int = 0, _weekday: int = 0) -> void:
	refresh_daily_stock(true)


func get_current_day() -> int:
	if TimeManager and TimeManager.has_method("get_day"):
		return int(TimeManager.get_day())
	return 1


func get_world_id() -> String:
	if GameState and GameState.current_world_id != "":
		return GameState.current_world_id
	return "default_world"


func refresh_daily_stock(force: bool = false) -> void:
	var day: int = get_current_day()
	var world_id: String = get_world_id()
	if not force and day == _stock_day and world_id == _stock_world_id and _daily_stock.size() == STOCK_SLOT_COUNT:
		return

	_stock_day = day
	_stock_world_id = world_id
	_daily_stock = build_daily_stock(world_id, day)
	_purchased_slots.resize(STOCK_SLOT_COUNT)
	for i in range(STOCK_SLOT_COUNT):
		_purchased_slots[i] = false
	stock_updated.emit()


static func build_daily_stock(world_id: String, day: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	var seed_str: String = "%s::day_%d" % [world_id, day]
	rng.seed = int(seed_str.hash())
	var offers: Array[Dictionary] = []

	# Slot 0: Core Material (always available early)
	offers.append(_make_offer(0, CORE_MATERIAL_POOL[rng.randi() % CORE_MATERIAL_POOL.size()]))

	# Slot 1: Material / Utility
	offers.append(_make_offer(1, MATERIAL_UTILITY_POOL[rng.randi() % MATERIAL_UTILITY_POOL.size()]))

	# Slot 2 & 3: Cozy Decor (pick two distinct entries)
	var decor_idx_a: int = rng.randi() % DECOR_POOL.size()
	var decor_idx_b: int = (decor_idx_a + 1 + (rng.randi() % (DECOR_POOL.size() - 1))) % DECOR_POOL.size()
	offers.append(_make_offer(2, DECOR_POOL[decor_idx_a]))
	offers.append(_make_offer(3, DECOR_POOL[decor_idx_b]))

	# Slot 4: Rare / Seasonal (guaranteed holiday-themed offer on Holidays)
	var is_hol: bool = TimeManager != null and TimeManager.is_holiday(day)
	if is_hol:
		offers.append(_make_offer(4, HOLIDAY_THEMED_POOL[rng.randi() % HOLIDAY_THEMED_POOL.size()]))
	else:
		offers.append(_make_offer(4, RARE_SEASONAL_POOL[rng.randi() % RARE_SEASONAL_POOL.size()]))

	# Slot 5: Milestone / Permanent (Bicycle after Car Sale if unowned)
	var car_sold: bool = GameState != null and GameState.get_flag("bucee_car_sold")
	var owns_bike: bool = _player_owns_item("bicycle")
	if car_sold and not owns_bike:
		offers.append(_make_offer(5, BICYCLE_OFFER))
	else:
		var pick: Dictionary = MILESTONE_FALLBACK_POOL[rng.randi() % MILESTONE_FALLBACK_POOL.size()]
		offers.append(_make_offer(5, pick))

	return offers


static func _make_offer(slot_idx: int, pick: Dictionary) -> Dictionary:
	return {
		"slot_index": slot_idx,
		"item_id": str(pick["item_id"]),
		"quantity": int(pick["quantity"]),
		"cost": int(pick["cost"]),
		"category": str(pick.get("category", "Material")),
	}


static func _player_owns_item(item_id: String) -> bool:
	if ProgressionManager != null:
		return ProgressionManager.get_combined_item_count(item_id) > 0
	if Inventory != null:
		return Inventory.count_item(item_id) > 0
	return false


func get_stock() -> Array[Dictionary]:
	refresh_daily_stock()
	var result: Array[Dictionary] = []
	for i in range(_daily_stock.size()):
		var entry: Dictionary = _daily_stock[i].duplicate()
		entry["sold_out"] = is_slot_sold_out(i)
		result.append(entry)
	return result


func is_slot_sold_out(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= _purchased_slots.size():
		return true
	return _purchased_slots[slot_index]


func can_purchase_slot(slot_index: int) -> bool:
	refresh_daily_stock()
	if slot_index < 0 or slot_index >= _daily_stock.size():
		return false
	if is_slot_sold_out(slot_index):
		return false
	if Inventory == null or Registries == null:
		return false
	var offer: Dictionary = _daily_stock[slot_index]
	var cost: int = int(offer["cost"])
	if Inventory.count_item(CURRENCY_ITEM_ID) < cost:
		return false
	var item: InventoryItem = Registries.get_item(str(offer["item_id"]))
	if item == null:
		return false
	if Inventory.has_method("can_add_items"):
		return Inventory.can_add_items(
			{str(offer["item_id"]): int(offer["quantity"])},
			{CURRENCY_ITEM_ID: cost}
		)
	return true


func purchase_slot(slot_index: int) -> bool:
	if not can_purchase_slot(slot_index):
		return false
	var offer: Dictionary = _daily_stock[slot_index]
	var item_id: String = str(offer["item_id"])
	var quantity: int = int(offer["quantity"])
	var cost: int = int(offer["cost"])
	var item: InventoryItem = Registries.get_item(item_id)
	if item == null:
		return false
	if not Inventory.consume_item(CURRENCY_ITEM_ID, cost):
		return false
	var added: int = Inventory.add_item_quantity(item, quantity)
	if added < quantity:
		# Refund cleanly if unexpected overflow occurred
		if added > 0:
			Inventory.consume_item(item_id, added)
		var currency: InventoryItem = Registries.get_item(CURRENCY_ITEM_ID)
		if currency:
			Inventory.add_item_quantity(currency, cost)
		return false
	_purchased_slots[slot_index] = true
	stock_updated.emit()
	purchase_completed.emit(slot_index, item_id, quantity, cost)
	return true


func get_door_position() -> Vector2:
	return global_position + DOOR_LOCAL_OFFSET


func enter_store(source: Node2D = null) -> void:
	enter_store_requested.emit(self)
	_active_hotspot = source
	on_ui_closed()
	if is_inside_tree():
		var world: Node = get_tree().current_scene
		if world and world.has_method("enter_bucees_store"):
			world.call("enter_bucees_store", self)
			return
	open_shop(source)


func open_shop(source: Node2D = null) -> void:
	is_interacting = true
	_active_hotspot = source
	var menu: Node = get_tree().get_first_node_in_group("bucees_store_menu")
	if menu and menu.has_method("open"):
		menu.open(self)
	else:
		is_interacting = false
		_active_hotspot = null
		push_warning("BuceesStore: bucees_store_menu was not found.")


func interact(source: Node2D = null) -> void:
	open_shop(source)


func close_interaction() -> void:
	var menu: Node = get_tree().get_first_node_in_group("bucees_store_menu")
	if menu and menu.get("is_open") == true and menu.get("current_store") == self:
		menu.close()
	else:
		on_ui_closed()


func on_ui_closed() -> void:
	is_interacting = false
	var target: Node2D = _active_hotspot if is_instance_valid(_active_hotspot) else self
	_active_hotspot = null
	var planting_system: Node = get_tree().get_first_node_in_group("planting_system")
	if not planting_system:
		var current_scene: Node = get_tree().current_scene
		if current_scene:
			planting_system = current_scene.get_node_or_null("PlantingSystem")
	if planting_system and planting_system.interaction_manager:
		planting_system.interaction_manager.on_building_closed(target)
		if target != self:
			planting_system.interaction_manager.on_building_closed(self)


func get_save_data() -> Dictionary:
	return {
		"center_tile_x": _center_tile.x,
		"center_tile_y": _center_tile.y,
		"stock_day": _stock_day,
		"stock_world_id": _stock_world_id,
		"purchased_slots": _purchased_slots.duplicate(),
	}


func load_save_data(data: Dictionary) -> void:
	if data.has("center_tile_x") and data.has("center_tile_y"):
		_center_tile = Vector2i(int(data["center_tile_x"]), int(data["center_tile_y"]))
	var saved_day: int = int(data.get("stock_day", -1))
	var saved_world: String = str(data.get("stock_world_id", ""))
	refresh_daily_stock(true)
	if saved_day == _stock_day and saved_world == _stock_world_id:
		var raw_purchased: Array = data.get("purchased_slots", [])
		for i in range(mini(raw_purchased.size(), _purchased_slots.size())):
			_purchased_slots[i] = bool(raw_purchased[i])
	stock_updated.emit()
