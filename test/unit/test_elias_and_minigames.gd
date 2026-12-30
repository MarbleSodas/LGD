extends GutTest

## Tests for Elias arrival/aging/Dream Ahead, Glider feeding pause & keepsakes,
## ProtectionBattlerPanel, CompanionChessPanel (400..1600 ELO), and
## DandeloonEndingPanel (Memory 10 / Golden Herbarium Cover).

const ELIAS_SCENE: PackedScene = preload("res://scenes/entities/npcs/elias.tscn")
const BATTLER_SCENE: PackedScene = preload("res://ui/components/protection_battler_panel.tscn")
const CHESS_SCENE: PackedScene = preload("res://ui/components/companion_chess_panel.tscn")
const ENDING_SCENE: PackedScene = preload("res://ui/components/dandeloon_ending_panel.tscn")


func before_each() -> void:
	SaveManager.reset_game_state()
	if ProgressionManager:
		ProgressionManager.reset()
	WorldBounds.set_playground_unlocked(false)


func after_each() -> void:
	SaveManager.reset_game_state()
	if ProgressionManager:
		ProgressionManager.reset()
	WorldBounds.set_playground_unlocked(false)


func test_elias_arrival_playground_unlock_aging_and_dream_ahead() -> void:
	TimeManager.unlock_time_system()
	assert_false(GameState.get_flag("elias_arrived"))
	assert_false(WorldBounds.is_playground_unlocked())

	TimeManager.set_day(47)
	assert_true(GameState.get_flag("elias_arrived"))
	assert_eq(ProgressionManager.get_elias_age_years(), 0)

	WorldBounds.set_playground_unlocked(true)
	assert_true(WorldBounds.is_playground_unlocked())
	assert_eq(WorldBounds.get_zone_for_tile(WorldBounds.PLAYGROUND_CENTER_TILE), "elias_playground")

	# Elias NPC sprite stages progress from Age 0 (baby) to Age 6+ (chess).
	var elias: EliasNPC = ELIAS_SCENE.instantiate() as EliasNPC
	add_child_autofree(elias)
	await get_tree().process_frame
	assert_true(elias.is_arrived())
	assert_eq(elias.get_age_stage(0), 0)
	assert_eq(elias.get_age_stage(1), 1)
	assert_eq(elias.get_age_stage(3), 2)
	assert_eq(elias.get_age_stage(6), 3)
	assert_eq(elias.get_sprite_texture_for_age(0), EliasNPC.SPRITE_BABY)
	assert_eq(elias.get_sprite_texture_for_age(6), EliasNPC.SPRITE_CHESS)

	# Dream Ahead -> next season & next Elias birthday.
	var prev_season: int = TimeManager.current_season
	TimeManager.advance_to_next_season()
	assert_ne(TimeManager.current_season, prev_season)
	assert_eq(TimeManager.current_day_of_month, 1)

	TimeManager.advance_to_elias_birthday()
	assert_true(TimeManager.is_fall())
	assert_eq(TimeManager.current_day_of_month, 30)
	assert_eq(TimeManager.current_year, 2)
	assert_eq(ProgressionManager.get_elias_age_years(), 1)
	assert_true(elias.can_claim_birthday_gift())

	# Age 6+ via days elapsed.
	TimeManager.set_day(TimeManager.ELIAS_ARRIVAL_DAY + TimeManager.DAYS_PER_YEAR * 6)
	assert_eq(ProgressionManager.get_elias_age_years(), 6)


func test_glider_feeding_pause_and_keepsake_claims() -> void:
	TimeManager.unlock_time_system()

	# Before Elias arrives -> no feeding pause.
	TimeManager.set_day(46)
	TimeManager.set_time_of_day(8, 30)
	assert_false(TimeManager.is_glider_feeding_pause())

	# Year 1 with Elias (Days 47..168): 8:30 AM is feeding pause, 10:00 AM is not.
	TimeManager.set_day(47)
	TimeManager.set_time_of_day(8, 30)
	assert_true(TimeManager.is_glider_feeding_pause())
	TimeManager.set_time_of_day(10, 0)
	assert_false(TimeManager.is_glider_feeding_pause())
	TimeManager.set_day(168)
	TimeManager.set_time_of_day(13, 30)
	assert_true(TimeManager.is_glider_feeding_pause())
	# Day 169+ (Year 2) -> feeding pause ends.
	TimeManager.set_day(169)
	TimeManager.set_time_of_day(8, 30)
	assert_false(TimeManager.is_glider_feeding_pause())

	# Keepsakes track once per NPC.
	assert_true(ProgressionManager.claim_keepsake("glider", "nurses_thermos"))
	assert_false(ProgressionManager.claim_keepsake("glider", "nurses_thermos"))
	assert_true(ProgressionManager.claim_keepsake("bucee", "refactor_patch"))
	assert_true(ProgressionManager.claim_keepsake("elias", "paper_crown"))
	assert_eq(str(ProgressionManager.keepsakes_claimed.get("glider", "")), "nurses_thermos")
	assert_eq(str(ProgressionManager.keepsakes_claimed.get("bucee", "")), "refactor_patch")
	assert_eq(str(ProgressionManager.keepsakes_claimed.get("elias", "")), "paper_crown")


func test_protection_battler_enemy_evolution_actions_assist_and_exp() -> void:
	var panel: ProtectionBattlerPanel = BATTLER_SCENE.instantiate() as ProtectionBattlerPanel
	add_child_autofree(panel)
	await get_tree().process_frame

	# Enemy pools evolve with Elias's age.
	var baby_pool: Array[Dictionary] = ProtectionBattlerPanel.get_enemy_pool_for_age(0)
	var kid_pool: Array[Dictionary] = ProtectionBattlerPanel.get_enemy_pool_for_age(3)
	var chess_pool: Array[Dictionary] = ProtectionBattlerPanel.get_enemy_pool_for_age(6)
	assert_eq(str(baby_pool[0]["name"]), "Runaway Diaper")
	assert_eq(str(kid_pool[0]["name"]), "Towering Blocks")
	assert_eq(str(chess_pool[0]["name"]), "Pop Quiz")

	# Age 0 level 1 -> exactly 1% assist chance for 1 damage.
	assert_almost_eq(ProtectionBattlerPanel.get_elias_assist_chance(0, 1), 0.01, 0.0001)
	assert_eq(ProtectionBattlerPanel.get_elias_assist_damage(0, 1), 1)

	TimeManager.unlock_time_system()
	TimeManager.set_day(47)
	panel.open()
	assert_true(panel.is_open)
	panel.start_battle(0)

	# Forced roll 0.005 (< 0.01) triggers Elias's 1 damage assist.
	var r1: Dictionary = panel.perform_player_action("wish_pulse", 0.005)
	assert_eq(int(r1.get("elias_damage", 0)), 1)

	# Shield blocks enemy attack cleanly; tea_sip heals & buffs.
	var hp_before_shield: int = panel.party_hp
	panel.perform_player_action("shield", 0.99)
	assert_eq(panel.party_hp, hp_before_shield)
	panel.perform_player_action("tea_sip", 0.99)
	assert_gt(panel.tea_buff_turns, 0)

	# Finish the enemy and confirm EXP is awarded.
	var start_exp: int = ProgressionManager.elias_relationship_exp
	var start_lvl: int = ProgressionManager.elias_relationship_level
	for _i in range(6):
		if panel.battle_over:
			break
		panel.perform_player_action("wish_pulse", 0.99)
	assert_true(panel.battle_over)
	assert_true(panel.victory)
	assert_true(
		ProgressionManager.elias_relationship_exp > start_exp
		or ProgressionManager.elias_relationship_level > start_lvl
	)
	panel.close()
	assert_false(panel.is_open)


func test_companion_chess_rules_ai_elo_and_unlock_flag() -> void:
	var panel: CompanionChessPanel = CHESS_SCENE.instantiate() as CompanionChessPanel
	add_child_autofree(panel)
	await get_tree().process_frame

	assert_false(GameState.get_flag("elias_chess_unlocked"))
	panel.open()
	assert_true(panel.is_open)
	assert_true(GameState.get_flag("elias_chess_unlocked"))

	# Pawn at e2 (sq 52) has 2 legal moves: e3 (44) and e4 (36).
	var e2_moves: Array[int] = panel.get_legal_moves_for_square(52)
	assert_eq(e2_moves.size(), 2)
	assert_has(e2_moves, 44)
	assert_has(e2_moves, 36)
	assert_true(panel.make_move(52, 36))
	assert_false(panel.white_to_move)

	# AI generates legal moves at both 400 ELO and 1600 ELO.
	var low_move: Dictionary = panel.choose_ai_move(400)
	assert_true(low_move.has("from") and low_move.has("to"))
	assert_has(panel.get_legal_moves_for_square(int(low_move["from"])), int(low_move["to"]))

	var high_move: Dictionary = panel.choose_ai_move(1600)
	assert_true(high_move.has("from") and high_move.has("to"))
	assert_has(panel.get_legal_moves_for_square(int(high_move["from"])), int(high_move["to"]))

	# Check detection: black queen on e2 attacks white king on e1.
	var check_board: Array[String] = []
	check_board.resize(64)
	check_board.fill("")
	check_board[60] = "K"
	check_board[52] = "q"
	check_board[4] = "k"
	assert_true(panel.is_in_check(true, check_board))
	assert_false(panel.is_in_check(false, check_board))

	# Pawn auto-promotion to Queen on rank 8 (row 0).
	panel.reset_board()
	panel.board.fill("")
	panel.board[60] = "K"
	panel.board[4] = "k"
	panel.board[8] = "P"
	panel.white_to_move = true
	assert_true(panel.make_move(8, 0))
	assert_eq(panel.board[0], "Q")

	panel.close()
	assert_false(panel.is_open)


func test_dandeloon_ending_panel_unlocks_golden_cover() -> void:
	var panel: DandeloonEndingPanel = ENDING_SCENE.instantiate() as DandeloonEndingPanel
	add_child_autofree(panel)
	await get_tree().process_frame

	assert_false(GameState.get_flag("dandeloon_built"))
	assert_false(GameState.get_flag("golden_herbarium_cover"))

	panel.open()
	assert_true(panel.is_open)
	assert_true(GameState.get_flag("dandeloon_built"))
	assert_true(GameState.get_flag("golden_herbarium_cover"))
	assert_true(HerbariumManager.is_discovered("struct_dandeloon"))
	assert_string_contains(panel.reward_label.text, "Golden Herbarium Cover")
	assert_string_contains(panel.story_label.text.to_lower(), "let go")
	assert_string_contains(panel.story_label.text.to_lower(), "peace")

	panel.close()
	assert_false(panel.is_open)
