class_name ContainerInventory
extends Resource

## Instance-based inventory for storage containers (chests, barrels, etc.)
## Mirrors the API of the Inventory autoload for compatibility

signal slot_changed(slot_index: int, item: InventoryItem, count: int)
signal item_added(item: InventoryItem, slot: int, count: int)
signal item_removed(item: InventoryItem, slot: int, count: int)

@export var slot_count: int = 30
## When true, agricultural items stack up to ProgressionManager.WISH_CRATE_STACK_LIMIT
## once the Wish Crate upgrade is unlocked.
var wish_crate_enabled: bool = false
var _slots: Array = []

func _init(p_slot_count: int = 30) -> void:
	slot_count = p_slot_count
	_init_slots()

func _init_slots() -> void:
	_slots.clear()
	for i in range(slot_count):
		_slots.append(null)

# ------------------------------------------------------------------------------
# Public API
# ------------------------------------------------------------------------------

func add_item(item: InventoryItem, count: int = 1) -> int:
	if item == null or count <= 0:
		return -1
	var result: Dictionary = _insert_item(item, count)
	if int(result["remaining"]) <= 0:
		return int(result["last_slot"])
	return -1

func add_item_quantity(item: InventoryItem, count: int) -> int:
	if item == null or count <= 0:
		return 0
	var result: Dictionary = _insert_item(item, count)
	return int(result["added"])

func _get_progression_manager() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		return tree.root.get_node_or_null("ProgressionManager")
	return null

func get_max_stack_for(item: InventoryItem) -> int:
	if item == null:
		return 0
	if wish_crate_enabled and item.is_agricultural:
		var pm: Node = _get_progression_manager()
		if pm != null and bool(pm.get("wish_crate_unlocked")):
			var limit: int = int(pm.get("WISH_CRATE_STACK_LIMIT"))
			return maxi(item.max_stack, limit)
	return item.max_stack

func _insert_item(item: InventoryItem, count: int) -> Dictionary:
	var remaining: int = count
	var total_added: int = 0
	var last_slot: int = -1
	var max_stack: int = get_max_stack_for(item)

	if max_stack > 1:
		for i in range(slot_count):
			if _slots[i] != null and _slots[i].item.id == item.id:
				var space: int = max_stack - _slots[i].count
				if space > 0:
					var to_add: int = mini(remaining, space)
					_slots[i].count += to_add
					remaining -= to_add
					total_added += to_add
					last_slot = i
					slot_changed.emit(i, _slots[i].item, _slots[i].count)
					if remaining <= 0:
						item_added.emit(item, i, total_added)
						return {"added": total_added, "remaining": 0, "last_slot": i}

	while remaining > 0:
		var empty_slot: int = get_first_empty_slot()
		if empty_slot == -1:
			break
		var to_add: int = mini(remaining, max_stack)
		_slots[empty_slot] = { "item": item, "count": to_add }
		remaining -= to_add
		total_added += to_add
		last_slot = empty_slot
		slot_changed.emit(empty_slot, item, to_add)

	if total_added > 0:
		var emit_slot: int = last_slot if remaining <= 0 else -1
		item_added.emit(item, emit_slot, total_added)

	return {"added": total_added, "remaining": remaining, "last_slot": last_slot}

func harvest_items(max_amount: int = 10) -> Dictionary:
	if is_empty() or max_amount <= 0:
		return {}

	var harvested_items: Array[Dictionary] = []
	var remaining: int = max_amount

	for i in range(slot_count):
		if remaining <= 0:
			break
		var slot: Variant = get_slot(i)
		if slot == null or slot.item == null:
			continue
		var take_amount: int = mini(int(slot.count), remaining)
		var item_id: String = slot.item.id
		remove_item(i, take_amount)
		harvested_items.append({"item_id": item_id, "amount": take_amount})
		remaining -= take_amount

	if harvested_items.is_empty():
		return {}

	var result: Dictionary = {
		"item_id": harvested_items[0]["item_id"],
		"amount": harvested_items[0]["amount"],
	}
	if harvested_items.size() > 1:
		result["extra_items"] = harvested_items.slice(1)
	return result

func to_item_counts() -> Dictionary:
	var counts: Dictionary = {}
	for i in range(slot_count):
		var slot: Variant = get_slot(i)
		if slot != null and slot.item != null and int(slot.count) > 0:
			var item_id: String = slot.item.id
			counts[item_id] = int(counts.get(item_id, 0)) + int(slot.count)
	return counts

func remove_item(slot: int, count: int = 1) -> Dictionary:
	if slot < 0 or slot >= slot_count or _slots[slot] == null:
		return {}
	
	var slot_data: Dictionary = _slots[slot]
	var to_remove: int = min(count, slot_data.count)
	var removed_item: InventoryItem = slot_data.item
	
	slot_data.count -= to_remove
	
	if slot_data.count <= 0:
		_slots[slot] = null
		slot_changed.emit(slot, null, 0)
	else:
		slot_changed.emit(slot, slot_data.item, slot_data.count)
	
	item_removed.emit(removed_item, slot, to_remove)
	return { "item": removed_item, "count": to_remove }

func get_slot(slot: int) -> Variant:
	if slot < 0 or slot >= slot_count:
		return null
	return _slots[slot]

func set_slot(slot: int, item: InventoryItem, count: int) -> void:
	if slot < 0 or slot >= slot_count:
		return
	
	if item == null or count <= 0:
		_slots[slot] = null
		slot_changed.emit(slot, null, 0)
	else:
		_slots[slot] = { "item": item, "count": count }
		slot_changed.emit(slot, item, count)

func get_first_empty_slot() -> int:
	for i in range(slot_count):
		if _slots[i] == null:
			return i
	return -1

func is_full() -> bool:
	return get_first_empty_slot() == -1

func get_empty_slot_count() -> int:
	var empty_count: int = 0
	for i in range(slot_count):
		if _slots[i] == null:
			empty_count += 1
	return empty_count

## Returns how many of `count` this container can actually accept: free space
## in existing stacks plus whole empty slots, clamped to the requested amount.
func get_acceptable_count(item: InventoryItem, count: int) -> int:
	if item == null or count <= 0:
		return 0

	var max_stack: int = get_max_stack_for(item)
	var capacity: int = 0
	for i in range(slot_count):
		var slot = _slots[i]
		if slot != null and slot.item.id == item.id:
			capacity += maxi(0, max_stack - int(slot.count))

	capacity += get_empty_slot_count() * max_stack
	return mini(count, capacity)

func is_empty() -> bool:
	for slot in _slots:
		if slot != null:
			return false
	return true

func count_item(item_id: String) -> int:
	var total: int = 0
	for slot_data in _slots:
		if slot_data != null and slot_data.item.id == item_id:
			total += slot_data.count
	return total

# Category order for sorting (mirrors InventoryItem's exported values)
const CATEGORY_ORDER: Array[String] = ["Material", "Tool", "Consumable", "Decor", "Augment", "Misc"]

func sort_inventory() -> void:
	# 1. Consolidate stacks
	var consolidated: Array[Dictionary] = []
	for slot in _slots:
		if slot == null: continue
		
		# Try to merge with existing items in consolidated list
		var merged: bool = false
		var max_stack: int = get_max_stack_for(slot.item)
		for existing in consolidated:
			if existing.item.id == slot.item.id:
				var space: int = max_stack - existing.count
				if space > 0:
					var transfer: int = min(slot.count, space)
					existing.count += transfer
					slot.count -= transfer
					if slot.count <= 0:
						merged = true
						break
		
		if !merged and slot.count > 0:
			consolidated.append({ "item": slot.item, "count": slot.count })
			
	# 2. Sort the consolidated list
	consolidated.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var cat_a: int = CATEGORY_ORDER.find(a.item.category)
		var cat_b: int = CATEGORY_ORDER.find(b.item.category)
		
		# 1. Category (lower index = higher priority)
		if cat_a != cat_b:
			if cat_a == -1: return false 
			if cat_b == -1: return true
			return cat_a < cat_b
			
		# 2. Item ID (Alphabetical)
		if a.item.id != b.item.id:
			return a.item.id < b.item.id
			
		# 3. Count (Descending)
		return a.count > b.count
	)
	
	# 3. Refill slots
	for i in range(slot_count):
		if i < consolidated.size():
			_slots[i] = consolidated[i]
			slot_changed.emit(i, _slots[i].item, _slots[i].count)
		else:
			_slots[i] = null
			slot_changed.emit(i, null, 0)

# ------------------------------------------------------------------------------
# Save/Load
# ------------------------------------------------------------------------------

func to_save_data() -> Array:
	var slots_data: Array = []
	for slot in _slots:
		if slot == null:
			slots_data.append(null)
		else:
			slots_data.append({
				"item_id": slot.item.id,
				"count": slot.count
			})
	return slots_data

func from_save_data(data: Array) -> void:
	_slots.clear()
	for slot_data in data:
		if slot_data == null:
			_slots.append(null)
		else:
			var item: InventoryItem = Registries.get_item(slot_data["item_id"])
			if item:
				_slots.append({
					"item": item,
					"count": int(slot_data["count"])
				})
			else:
				_slots.append(null)
	
	# Ensure size matches
	while _slots.size() < slot_count:
		_slots.append(null)
	
	# Notify listeners
	for i in range(slot_count):
		if _slots[i]:
			slot_changed.emit(i, _slots[i].item, _slots[i].count)
		else:
			slot_changed.emit(i, null, 0)
