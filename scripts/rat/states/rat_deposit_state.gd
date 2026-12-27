class_name RatDepositState
extends State

@export var deposit_duration: float = 0.4

var _timer: float = 0.0

func enter() -> void:
	_timer = 0.0
	var rat: RatAssistant = entity as RatAssistant
	if rat and rat.visuals:
		rat.visuals.reset_bob()
		rat.visuals.face_target(rat.global_position, rat.target_position)
		rat.visuals.play_deposit()

func exit() -> void:
	var rat: RatAssistant = entity as RatAssistant
	if rat and rat.visuals:
		rat.visuals.play_idle()

func update(delta: float) -> void:
	_timer += delta
	var rat: RatAssistant = entity as RatAssistant
	if not rat: return
	
	if rat.visuals:
		rat.visuals.update_bob(delta, false)
	
	if _timer >= deposit_duration:
		_complete_deposit(rat)

func _complete_deposit(rat: RatAssistant) -> void:
	var obj = rat.target_container
	if not obj and rat.planting_system:
		obj = rat.planting_system.get_object_at(rat.target_coords)

	var total_accepted: int = 0

	if obj and obj.has_method("get_container"):
		var wanted_id: String = ""
		if obj.has_method("get_wanted_item_id"):
			wanted_id = obj.get_wanted_item_id()

		var container: Object = obj.get_container()
		if container:
			# Snapshot keys because accepted deposits remove entries below.
			var carried_ids: Array = rat.inventory.items.keys()

			for item_id in carried_ids:
				# Filter Logic: Only deposit wanted items if specified
				if wanted_id != "" and item_id != wanted_id:
					continue

				var amount: int = int(rat.inventory.items.get(item_id, 0))
				var item: InventoryItem = Registries.get_item(item_id) if Registries else null
				if item == null or amount <= 0:
					continue

				var accepted: int = 0
				if container.has_method("add_item_quantity"):
					accepted = container.add_item_quantity(item, amount)
				elif container.has_method("add_item"):
					# Legacy fallback: add_item reports a slot index, not an
					# accepted count. Treat a failed insert as accepting nothing.
					var slot_index: int = container.add_item(item, amount)
					accepted = amount if slot_index >= 0 else 0

				if accepted <= 0:
					continue

				rat.item_deposited.emit(item_id, accepted)
				rat.inventory.remove_item(item_id, accepted)
				total_accepted += accepted

	# A failed deposit must not immediately re-target the same full container.
	if total_accepted <= 0:
		transition_requested.emit(self, "idle")
		return

	if rat.visuals:
		rat.visuals.play_deposit_burst()

	# Try to get next task immediately without going to idle
	if rat.home_building and rat.home_building.has_method("assign_next_task"):
		if rat.home_building.assign_next_task(true):
			# Task assigned successfully, transitioned to 'move'
			return

	transition_requested.emit(self, "idle")
