class_name TreePlant
extends Plant

## Extended Plant script for Trees that enables collision at later growth stages.

func _ready() -> void:
	super._ready()
	# Ensure collision is set correctly when spawned/loaded
	_update_collision()

func _apply_stage(stage_index: int) -> void:
	super._apply_stage(stage_index)
	_update_collision()

func harvest() -> Dictionary:
	var result = super.harvest()
	if not result.is_empty() and not regrows:
		queue_free()
	return result

const STAGE_COLLISION_SIZES: Dictionary = {
	1: Vector2(12, 8),
	2: Vector2(18, 10),
}
const STAGE_COLLISION_POSITIONS: Dictionary = {
	1: Vector2(0, -6),
	2: Vector2(0, -7),
}

func _update_collision() -> void:
	var collider: CollisionShape2D = get_node_or_null("StaticBody2D/CollisionShape2D") as CollisionShape2D
	if not collider:
		return
	# Stage 0 is Small Sapling (no collision); Stage 1 (Young) and Stage 2 (Mature) scale with the trunk.
	collider.disabled = (current_stage < 1)
	if current_stage >= 1 and STAGE_COLLISION_SIZES.has(current_stage):
		collider.position = STAGE_COLLISION_POSITIONS[current_stage]
		var rect_shape: RectangleShape2D = collider.shape as RectangleShape2D
		if rect_shape:
			rect_shape.size = STAGE_COLLISION_SIZES[current_stage]
