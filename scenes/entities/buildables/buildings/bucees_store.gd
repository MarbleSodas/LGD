class_name BuceesStore
extends Node2D

## Bucee's Store trading post building.
##
## Exposes a deterministic 6-slot daily stock seeded by (world_id + current_day)
## where players trade Dandelion Tufts for meadow supplies and seeds/resources.

signal stock_updated
signal purchase_completed(slot_index: int, item_id: String, quantity: int, cost: int)

const GROUP_NAME: String = "bucees_store"
const CURRENCY_ITEM_ID: String = "dandelion_tuft"
const STOCK_SLOT_COUNT: int = 6

# Weighted daily offer pools matching LGD's currently registered items.
const OFFER_POOLS: Array = [
	# Slot 0: Core timber
	[
		{"item_id": "wood", "quantity": 15, "cost": 45},
		{"item_id": "wood", "quantity": 25, "cost": 70},
		{"item_id": "wood", "quantity": 40, "cost": 110},
	],
	# Slot 1: Masonry stone
	[
		{"item_id": "stone", "quantity": 10, "cost": 50},
		{"item_id": "stone", "quantity": 20, "cost": 95},
		{"item_id": "stone", "quantity": 30, "cost": 135},
	],
	# Slot 2: Forest mushrooms
	[
		{"item_id": "shroom", "quantity": 10, "cost": 60},
		{"item_id": "shroom", "quantity": 20, "cost": 110},
		{"item_id": "shroom", "quantity": 35, "cost": 180},
	],
	# Slot 3: Tree acorns
	[
		{"item_id": "acorn", "quantity": 5, "cost": 40},
		{"item_id": "acorn", "quantity": 10, "cost": 75},
		{"item_id": "acorn", "quantity": 15, "cost": 105},
	],
	# Slot 4: Bulk supply bundle
	[
		{"item_id": "wood", "quantity": 50, "cost": 130},
		{"item_id": "stone", "quantity": 35, "cost": 150},
		{"item_id": "shroom", "quantity": 30, "cost": 150},
	],
	# Slot 5: Daily special
	[
		{"item_id": "acorn", "quantity": 20, "cost": 130},
		{"item_id": "wood", "quantity": 60, "cost": 145},
		{"item_id": "stone", "quantity": 40, "cost": 165},
		{"item_id": "shroom", "quantity": 45, "cost": 200},
	],
]

var is_interacting: bool = false
var _stock_day: int = -1
var _stock_world_id: String = ""
var _daily_stock: Array[Dictionary] = []
var _purchased_slots: Array[bool] = []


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
	for slot_idx in range(STOCK_SLOT_COUNT):
		var pool: Array = OFFER_POOLS[slot_idx % OFFER_POOLS.size()]
		var pick: Dictionary = pool[rng.randi() % pool.size()]
		offers.append({
			"slot_index": slot_idx,
			"item_id": str(pick["item_id"]),
			"quantity": int(pick["quantity"]),
			"cost": int(pick["cost"]),
		})
	return offers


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


func interact() -> void:
	is_interacting = true
	var menu: Node = get_tree().get_first_node_in_group("bucees_store_menu")
	if menu and menu.has_method("open"):
		menu.open(self)
	else:
		is_interacting = false
		push_warning("BuceesStore: bucees_store_menu was not found.")


func close_interaction() -> void:
	var menu: Node = get_tree().get_first_node_in_group("bucees_store_menu")
	if menu and menu.get("is_open") == true and menu.get("current_store") == self:
		menu.close()
	else:
		is_interacting = false


func on_ui_closed() -> void:
	is_interacting = false
	var planting_system: Node = get_tree().get_first_node_in_group("planting_system")
	if not planting_system:
		var current_scene: Node = get_tree().current_scene
		if current_scene:
			planting_system = current_scene.get_node_or_null("PlantingSystem")
	if planting_system and planting_system.interaction_manager:
		planting_system.interaction_manager.on_building_closed(self)


func get_save_data() -> Dictionary:
	return {
		"stock_day": _stock_day,
		"stock_world_id": _stock_world_id,
		"purchased_slots": _purchased_slots.duplicate(),
	}


func load_save_data(data: Dictionary) -> void:
	var saved_day: int = int(data.get("stock_day", -1))
	var saved_world: String = str(data.get("stock_world_id", ""))
	refresh_daily_stock(true)
	if saved_day == _stock_day and saved_world == _stock_world_id:
		var raw_purchased: Array = data.get("purchased_slots", [])
		for i in range(mini(raw_purchased.size(), _purchased_slots.size())):
			_purchased_slots[i] = bool(raw_purchased[i])
	stock_updated.emit()
