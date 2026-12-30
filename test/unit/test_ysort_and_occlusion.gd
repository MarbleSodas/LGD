extends GutTest

const WorldFixture = preload("res://test/helpers/world_fixture.gd")

const PLAYER_SCENE = preload("res://scenes/player/player.tscn")
const RAT_SCENE = preload("res://scenes/entities/npcs/rat_assistant.tscn")
const GLIDER_SCENE = preload("res://scenes/entities/npcs/glider.tscn")
const BUCEE_SCENE = preload("res://scenes/entities/npcs/bucee.tscn")

var _fixture: WorldFixture = null


func before_each() -> void:
	Inventory.reset()
	Registries.reset()
	QuestManager.reset()
	GameState.reset_progress()
	DialogueManager.reset()
	_fixture = WorldFixture.new()
	_fixture.setup(32)
	add_child_autofree(_fixture)
	await get_tree().process_frame


func after_each() -> void:
	Registries.clear_active()
	await get_tree().process_frame
	Inventory.reset()


func test_rat_assistant_visuals_use_zero_z_index_for_ysort() -> void:
	var rat: RatAssistant = RAT_SCENE.instantiate() as RatAssistant
	_fixture.ysort_root.add_child(rat)
	await get_tree().process_frame

	assert_eq(rat.z_index, 0)
	var visuals: RatVisuals = rat.get_node("Visuals") as RatVisuals
	assert_eq(visuals.z_index, 0)
	assert_eq(visuals.body_sprite.z_index, 0)
	assert_eq(visuals.harvest_particles.z_index, 0)
	assert_eq(visuals.carry_badge.z_index, 0)
	assert_eq(visuals.held_item_sprite.z_index, 0)
	assert_eq(visuals.count_label.z_index, 0)

	# Burst particles spawned at runtime must also stay at z_index 0.
	visuals.play_deposit_burst()
	var found_burst: bool = false
	for child in visuals.get_children():
		if child is CPUParticles2D and child != visuals.harvest_particles:
			found_burst = true
			assert_eq(child.z_index, 0, "Runtime burst particles must y-sort with rat")
	assert_true(found_burst)


func test_character_sprites_anchor_feet_at_origin() -> void:
	var player: CharacterBody2D = PLAYER_SCENE.instantiate() as CharacterBody2D
	var rat: RatAssistant = RAT_SCENE.instantiate() as RatAssistant
	var glider: Node2D = GLIDER_SCENE.instantiate() as Node2D
	var bucee: Node2D = BUCEE_SCENE.instantiate() as Node2D
	for node in [player, rat, glider, bucee]:
		_fixture.ysort_root.add_child(node)
	await get_tree().process_frame

	assert_almost_eq(_get_animated_bottom_y(player.get_node("AnimatedSprite2D")), 0.0, 1.0)
	assert_almost_eq(_get_animated_bottom_y(rat.get_node("Visuals/BodySprite")), 0.0, 1.0)
	assert_almost_eq(_get_animated_bottom_y(glider.get_node("Sprite2D")), 0.0, 1.0)
	assert_almost_eq(_get_animated_bottom_y(bucee.get_node("Sprite2D")), 0.0, 1.0)


func test_buildable_sprites_anchor_base_at_origin_inside_tile() -> void:
	var ids: Array[String] = [
		"barrel",
		"mushroom_house",
		"processor",
		"cozy_cottage",
		"bucees_store",
		"stone_deposit",
		"tree",
		"mushroom_plant",
		"dandelion",
	]

	for buildable_id in ids:
		var item: BuildableItem = Registries.get_buildable(buildable_id)
		assert_not_null(item, "Buildable '%s' must exist" % buildable_id)
		assert_lt(
			item.placement_offset.y,
			16.0,
			"%s placement_offset.y must remain strictly inside its tile (< 16)" % buildable_id
		)
		var inst: Node2D = item.scene.instantiate() as Node2D
		_fixture.ysort_root.add_child(inst)
		inst.global_position = Vector2.ZERO
		var rect: Rect2 = PlayerOcclusionFader.get_node_visual_world_rect(inst)
		assert_true(rect.has_area(), "%s should have a visual rect" % buildable_id)
		assert_almost_eq(
			rect.end.y,
			0.0,
			1.0,
			"%s visual base (%.1f) should align with y-sort origin 0" % [buildable_id, rect.end.y]
		)
		inst.queue_free()


func test_occlusion_fader_fades_objects_in_front_of_player_only() -> void:
	var fader := PlayerOcclusionFader.new()
	add_child_autofree(fader)
	fader.setup(_fixture.ysort_root, _fixture.player)

	assert_true(_fixture.planting_system.plant_item_at(Vector2i(6, 6), "tree"))
	var tree: TreePlant = _fixture.planting_system.get_object_at(Vector2i(6, 6)) as TreePlant
	tree.set_growth_stage(2)

	# Place player directly behind the mature tree canopy (player.y < tree.y).
	_fixture.player.global_position = tree.global_position + Vector2(0.0, -20.0)
	fader.update_occlusion(1.0)
	assert_almost_eq(tree.self_modulate.a, fader.occluded_alpha, 0.02)
	assert_true(fader.is_node_faded(tree))

	# Move player in front of the tree (player.y > tree.y): tree must restore to opaque.
	_fixture.player.global_position = tree.global_position + Vector2(0.0, 20.0)
	fader.update_occlusion(1.0)
	assert_almost_eq(tree.self_modulate.a, 1.0, 0.02)
	assert_false(fader.is_node_faded(tree))


func test_occlusion_fader_skips_characters_and_preserves_modulate() -> void:
	var fader := PlayerOcclusionFader.new()
	add_child_autofree(fader)
	fader.setup(_fixture.ysort_root, _fixture.player)

	var rat: RatAssistant = RAT_SCENE.instantiate() as RatAssistant
	_fixture.ysort_root.add_child(rat)
	await get_tree().process_frame

	# Rat directly in front of player must not be faded.
	_fixture.player.global_position = Vector2(200.0, 200.0)
	rat.global_position = Vector2(200.0, 210.0)
	fader.update_occlusion(1.0)
	assert_false(fader.is_node_faded(rat))
	assert_almost_eq(rat.visuals.body_sprite.self_modulate.a, 1.0, 0.01)

	# Fading a cottage uses self_modulate.a so node.modulate (DeletionManager) stays intact.
	_fixture.place_player_at_tile(Vector2i(0, 0))
	assert_true(_fixture.planting_system.plant_item_at(Vector2i(10, 10), "cozy_cottage"))
	var cottage: CozyCottage = _fixture.planting_system.get_object_at(Vector2i(10, 10)) as CozyCottage
	cottage.modulate = Color(1.0, 0.4, 0.4, 1.0)
	_fixture.player.global_position = cottage.global_position + Vector2(0.0, -30.0)
	fader.update_occlusion(1.0)
	assert_almost_eq(cottage.sprite.self_modulate.a, fader.occluded_alpha, 0.02)
	assert_eq(cottage.modulate, Color(1.0, 0.4, 0.4, 1.0))

	# Reset restores alpha cleanly.
	fader.reset_all()
	assert_almost_eq(cottage.sprite.self_modulate.a, 1.0, 0.01)


func _get_animated_bottom_y(sprite: AnimatedSprite2D) -> float:
	var tex: Texture2D = sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	assert_not_null(tex)
	var img: Image = tex.get_image()
	var used: Rect2i = img.get_used_rect()
	var frame_h: float = float(tex.get_height())
	var origin_y: float = sprite.position.y + sprite.offset.y - (frame_h * 0.5 if sprite.centered else 0.0)
	return origin_y + float(used.end.y)
