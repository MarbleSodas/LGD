class_name RatRestState
extends State

## Wait at home while every assigned output tile is full.
## MushroomHouse keeps polling while the rat is resting and assigns work
## as soon as an output tile can accept items again.

@export var arrival_threshold: float = 4.0

func enter() -> void:
	var rat: RatAssistant = entity as RatAssistant
	if not rat: return

	if rat.visuals:
		rat.visuals.update_held_item_visual()
		rat.visuals.reset_bob()

	if not rat.home_building:
		rat.velocity = Vector2.ZERO
		if rat.visuals:
			rat.visuals.set_visible_in_world(false)
		return

	var destination: Vector2 = rat.home_building.get_rest_position() if rat.home_building.has_method("get_rest_position") else rat.home_building.global_position
	if rat.global_position.distance_to(destination) <= arrival_threshold:
		rat.velocity = Vector2.ZERO
		if rat.visuals:
			rat.visuals.set_visible_in_world(false)
	else:
		if rat.visuals:
			rat.visuals.set_visible_in_world(true)
			rat.visuals.play_walk()

func physics_update(delta: float) -> void:
	var rat: RatAssistant = entity as RatAssistant
	if not rat: return

	if not rat.home_building:
		rat.velocity = Vector2.ZERO
		transition_requested.emit(self, "idle")
		return

	var destination: Vector2 = rat.home_building.global_position
	if rat.home_building.has_method("get_rest_position"):
		destination = rat.home_building.get_rest_position()

	var distance: float = rat.global_position.distance_to(destination)
	if distance <= arrival_threshold:
		rat.velocity = Vector2.ZERO
		if rat.visuals:
			rat.visuals.update_bob(delta, false)
			rat.visuals.play_idle()
			rat.visuals.set_visible_in_world(false)
		return

	var direction: Vector2 = (destination - rat.global_position).normalized()
	rat.velocity = direction * rat.move_speed
	rat.move_and_slide()

	if rat.visuals:
		rat.visuals.set_facing_direction(direction)
		rat.visuals.update_bob(delta, true)
