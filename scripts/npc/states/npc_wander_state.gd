class_name NPCWanderState
extends State

const ARRIVAL_DISTANCE: float = 14.0
const MAX_WANDER_TIME: float = 8.0
const STUCK_TIMEOUT: float = 0.65
const MIN_PROGRESS_DISTANCE: float = 6.0
const MAX_REPICKS: int = 1

var _target: Vector2 = Vector2.ZERO
var _wander_elapsed: float = 0.0
var _stuck_timer: float = 0.0
var _last_progress_pos: Vector2 = Vector2.ZERO
var _repick_count: int = 0


func enter() -> void:
	var npc: NPCBase = entity as NPCBase
	if not npc:
		return

	_wander_elapsed = 0.0
	_stuck_timer = 0.0
	_repick_count = 0
	_last_progress_pos = npc.global_position

	_pick_target(npc, Vector2.ZERO)


func _pick_target(npc: NPCBase, avoid_normal: Vector2) -> void:
	_target = npc.get_wander_target(avoid_normal)
	_stuck_timer = 0.0
	_last_progress_pos = npc.global_position

	if _target.distance_to(npc.global_position) <= ARRIVAL_DISTANCE:
		npc.velocity = Vector2.ZERO
		transition_requested.emit(self, "idle")
		return

	if npc.nav_agent:
		npc.nav_agent.target_position = _target


func physics_update(delta: float) -> void:
	var npc: NPCBase = entity as NPCBase
	if not npc:
		return

	_wander_elapsed += delta
	if _wander_elapsed >= MAX_WANDER_TIME:
		_finish_wander(npc)
		return

	if npc.global_position.distance_to(_target) <= ARRIVAL_DISTANCE:
		_finish_wander(npc)
		return

	if npc.nav_agent and npc.nav_agent.is_navigation_finished():
		_finish_wander(npc)
		return

	var next_path_pos: Vector2 = _target
	if npc.nav_agent:
		var nav_next: Vector2 = npc.nav_agent.get_next_path_position()
		if nav_next.distance_to(npc.global_position) > 2.0:
			next_path_pos = nav_next

	var desired_dir: Vector2 = npc.global_position.direction_to(next_path_pos)
	var steered_dir: Vector2 = npc.compute_steered_direction(desired_dir)
	if steered_dir == Vector2.ZERO:
		_handle_blocked(npc, -desired_dir)
		return

	npc.velocity = steered_dir * npc.move_speed
	npc.update_animation(steered_dir)
	npc.move_and_slide()
	npc.global_position = npc.clamp_position(npc.global_position)

	# Check forward progress to detect getting wedged against a wall or corner.
	if npc.global_position.distance_to(_last_progress_pos) >= MIN_PROGRESS_DISTANCE:
		_last_progress_pos = npc.global_position
		_stuck_timer = 0.0
	else:
		_stuck_timer += delta
		if _stuck_timer >= STUCK_TIMEOUT:
			var avoid_normal: Vector2 = -steered_dir
			if npc.get_slide_collision_count() > 0:
				avoid_normal = npc.get_slide_collision(0).get_normal()
			_handle_blocked(npc, avoid_normal)


func _handle_blocked(npc: NPCBase, avoid_normal: Vector2) -> void:
	if _repick_count < MAX_REPICKS:
		_repick_count += 1
		_pick_target(npc, avoid_normal)
	else:
		_finish_wander(npc)


func _finish_wander(npc: NPCBase) -> void:
	npc.velocity = Vector2.ZERO
	npc.update_animation(Vector2.ZERO)
	transition_requested.emit(self, "idle")
