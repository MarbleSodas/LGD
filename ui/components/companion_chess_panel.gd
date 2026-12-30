# gdlint: disable=max-public-methods
class_name CompanionChessPanel
extends PanelContainer

## Full playable 8x8 Companion Chess against Elias.
## AI strength scales with ProgressionManager.get_elias_chess_elo() (400 -> 1600).
## Supports legal move filtering, check indicator, pawn auto-promotion to Queen,
## castling, en passant, checkmate/stalemate detection, New Game / Resign / Close.

signal panel_closed
signal match_finished(result: String, elo: int)

const PIECE_UNICODE: Dictionary = {
	"K": "♔", "Q": "♕", "R": "♖", "B": "♗", "N": "♘", "P": "♙",
	"k": "♚", "q": "♛", "r": "♜", "b": "♝", "n": "♞", "p": "♟",
}

const PIECE_VALUES: Dictionary = {
	"P": 1.0, "N": 3.0, "B": 3.25, "R": 5.0, "Q": 9.0, "K": 0.0,
	"p": -1.0, "n": -3.0, "b": -3.25, "r": -5.0, "q": -9.0, "k": 0.0,
}

const KNIGHT_DIRS: Array[Vector2i] = [
	Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, -2), Vector2i(-1, 2),
	Vector2i(1, -2), Vector2i(1, 2), Vector2i(2, -1), Vector2i(2, 1),
]
const BISHOP_DIRS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1),
]
const ROOK_DIRS: Array[Vector2i] = [
	Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1),
]
const KING_DIRS: Array[Vector2i] = [
	Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1),
	Vector2i(0, -1), Vector2i(0, 1),
	Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
]

const COLOR_LIGHT_SQ := Color(0.96, 0.92, 0.82, 1.0)
const COLOR_DARK_SQ := Color(0.72, 0.56, 0.40, 1.0)
const COLOR_SELECTED := Color(0.95, 0.82, 0.42, 1.0)
const COLOR_LEGAL := Color(0.70, 0.86, 0.58, 1.0)
const COLOR_CHECK := Color(0.92, 0.48, 0.42, 1.0)

@onready var title_label: Label = %TitleLabel
@onready var status_label: Label = %StatusLabel
@onready var elo_label: Label = %EloLabel
@onready var board_grid: GridContainer = %BoardGrid
@onready var new_game_button: Button = %NewGameButton
@onready var resign_button: Button = %ResignButton
@onready var close_button: Button = %CloseButton

var is_open: bool = false
var board: Array[String] = []
var white_to_move: bool = true
var castling_rights: Dictionary = {"K": true, "Q": true, "k": true, "q": true}
var en_passant_target: int = -1
var selected_square: int = -1
var highlighted_moves: Array[int] = []
var game_status: String = "playing"
var game_over: bool = false

var _square_buttons: Array[Button] = []
var _styles: Dictionary = {}
var _game_ui: GameUI = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("companion_chess_panel")
	visible = false
	_rng.randomize()
	_init_styles()
	_build_board_buttons()
	reset_board()

	new_game_button.pressed.connect(start_new_game)
	resign_button.pressed.connect(resign_match)
	close_button.pressed.connect(close)
	_resolve_game_ui()


func _exit_tree() -> void:
	if is_open:
		is_open = false
		if _game_ui:
			_game_ui.set_modal_presentation(false)


func open() -> void:
	is_open = true
	visible = true
	_resolve_game_ui()
	if _game_ui:
		_game_ui.set_modal_presentation(true)
	if GameState != null:
		GameState.set_flag("elias_chess_unlocked", true)
	start_new_game()


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	if _game_ui:
		_game_ui.set_modal_presentation(false)
	panel_closed.emit()


func start_new_game() -> void:
	reset_board()
	_refresh_ui()


func reset_board() -> void:
	board.resize(64)
	var rows: Array[String] = [
		"rnbqkbnr",
		"pppppppp",
		"........",
		"........",
		"........",
		"........",
		"PPPPPPPP",
		"RNBQKBNR",
	]
	for r in range(8):
		for c in range(8):
			var ch: String = rows[r][c]
			board[r * 8 + c] = "" if ch == "." else ch
	white_to_move = true
	castling_rights = {"K": true, "Q": true, "k": true, "q": true}
	en_passant_target = -1
	selected_square = -1
	highlighted_moves.clear()
	game_status = "playing"
	game_over = false


func get_game_status() -> String:
	return game_status


func get_current_elo() -> int:
	if ProgressionManager == null:
		return 400
	return ProgressionManager.get_elias_chess_elo()


static func is_white_piece(piece: String) -> bool:
	return not piece.is_empty() and piece == piece.to_upper()


static func is_black_piece(piece: String) -> bool:
	return not piece.is_empty() and piece == piece.to_lower()


static func _same_color(p1: String, p2: String) -> bool:
	if p1.is_empty() or p2.is_empty():
		return false
	return is_white_piece(p1) == is_white_piece(p2)


static func _in_bounds(r: int, c: int) -> bool:
	return r >= 0 and r < 8 and c >= 0 and c < 8


func _create_state() -> Dictionary:
	return {
		"board": board.duplicate(),
		"castling": castling_rights.duplicate(),
		"ep": en_passant_target,
	}


func get_legal_moves_for_square(sq: int, b: Array[String] = [], for_white: int = -1) -> Array[int]:
	var active_board: Array[String] = board if b.is_empty() else b
	if sq < 0 or sq >= 64:
		return []
	var piece: String = active_board[sq]
	if piece.is_empty():
		return []
	var piece_is_white: bool = is_white_piece(piece)
	if for_white >= 0 and piece_is_white != (for_white == 1):
		return []

	var state: Dictionary = {
		"board": active_board,
		"castling": castling_rights if b.is_empty() else {"K": false, "Q": false, "k": false, "q": false},
		"ep": en_passant_target if b.is_empty() else -1,
	}
	var legal: Array[int] = []
	for to_sq in _pseudo_legal_moves(sq, state):
		var next_state: Dictionary = _apply_move_to_state(state, sq, to_sq)
		if not is_in_check(piece_is_white, next_state["board"]):
			legal.append(to_sq)
	return legal


func _get_all_legal_moves(is_white: bool, state: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var active_board: Array[String] = state["board"]
	for sq in range(64):
		var p: String = active_board[sq]
		if p.is_empty() or is_white_piece(p) != is_white:
			continue
		for to_sq in _pseudo_legal_moves(sq, state):
			var next_state: Dictionary = _apply_move_to_state(state, sq, to_sq)
			if not is_in_check(is_white, next_state["board"]):
				out.append({"from": sq, "to": to_sq})
	return out


func _pseudo_legal_moves(sq: int, state: Dictionary) -> Array[int]:
	var active_board: Array[String] = state["board"]
	var piece: String = active_board[sq]
	if piece.is_empty():
		return []
	var moves: Array[int] = []
	var r: int = int(sq / 8)
	var c: int = sq % 8
	var is_w: bool = is_white_piece(piece)
	var ptype: String = piece.to_upper()

	match ptype:
		"P":
			_add_pawn_moves(r, c, is_w, state, moves)
		"N":
			for d in KNIGHT_DIRS:
				var nr: int = r + d.x
				var nc: int = c + d.y
				if _in_bounds(nr, nc) and not _same_color(piece, active_board[nr * 8 + nc]):
					moves.append(nr * 8 + nc)
		"B":
			_add_sliding_moves(r, c, piece, BISHOP_DIRS, active_board, moves)
		"R":
			_add_sliding_moves(r, c, piece, ROOK_DIRS, active_board, moves)
		"Q":
			_add_sliding_moves(r, c, piece, BISHOP_DIRS, active_board, moves)
			_add_sliding_moves(r, c, piece, ROOK_DIRS, active_board, moves)
		"K":
			for d in KING_DIRS:
				var nr: int = r + d.x
				var nc: int = c + d.y
				if _in_bounds(nr, nc) and not _same_color(piece, active_board[nr * 8 + nc]):
					moves.append(nr * 8 + nc)
			_add_castling_moves(is_w, state, moves)
	return moves


func _add_pawn_moves(r: int, c: int, is_w: bool, state: Dictionary, moves: Array[int]) -> void:
	var active_board: Array[String] = state["board"]
	var dir: int = -1 if is_w else 1
	var start_row: int = 6 if is_w else 1
	var nr: int = r + dir
	if _in_bounds(nr, c) and active_board[nr * 8 + c].is_empty():
		moves.append(nr * 8 + c)
		var nr2: int = r + dir * 2
		if r == start_row and active_board[nr2 * 8 + c].is_empty():
			moves.append(nr2 * 8 + c)
	var ep: int = int(state["ep"])
	for dc in [-1, 1]:
		var nc: int = c + dc
		if not _in_bounds(nr, nc):
			continue
		var target_sq: int = nr * 8 + nc
		var target: String = active_board[target_sq]
		if not target.is_empty() and is_white_piece(target) != is_w:
			moves.append(target_sq)
		elif target_sq == ep:
			moves.append(target_sq)


func _add_sliding_moves(
	r: int, c: int, piece: String, dirs: Array[Vector2i], active_board: Array[String], moves: Array[int]
) -> void:
	for d in dirs:
		var nr: int = r + d.x
		var nc: int = c + d.y
		while _in_bounds(nr, nc):
			var sq: int = nr * 8 + nc
			var target: String = active_board[sq]
			if target.is_empty():
				moves.append(sq)
			else:
				if not _same_color(piece, target):
					moves.append(sq)
				break
			nr += d.x
			nc += d.y


func _add_castling_moves(is_w: bool, state: Dictionary, moves: Array[int]) -> void:
	var active_board: Array[String] = state["board"]
	var rights: Dictionary = state["castling"]
	var row: int = 7 if is_w else 0
	var k_sq: int = row * 8 + 4
	if active_board[k_sq] != ("K" if is_w else "k"):
		return
	if is_in_check(is_w, active_board):
		return

	var k_key: String = "K" if is_w else "k"
	var q_key: String = "Q" if is_w else "q"
	if bool(rights.get(k_key, false)):
		if (
			active_board[row * 8 + 5].is_empty()
			and active_board[row * 8 + 6].is_empty()
			and active_board[row * 8 + 7] == ("R" if is_w else "r")
			and not _is_square_attacked(row * 8 + 5, not is_w, active_board)
			and not _is_square_attacked(row * 8 + 6, not is_w, active_board)
		):
			moves.append(row * 8 + 6)
	if bool(rights.get(q_key, false)):
		if (
			active_board[row * 8 + 3].is_empty()
			and active_board[row * 8 + 2].is_empty()
			and active_board[row * 8 + 1].is_empty()
			and active_board[row * 8 + 0] == ("R" if is_w else "r")
			and not _is_square_attacked(row * 8 + 3, not is_w, active_board)
			and not _is_square_attacked(row * 8 + 2, not is_w, active_board)
		):
			moves.append(row * 8 + 2)


func is_in_check(is_white: bool, b: Array[String] = []) -> bool:
	var active_board: Array[String] = board if b.is_empty() else b
	var king_char: String = "K" if is_white else "k"
	var king_sq: int = active_board.find(king_char)
	if king_sq == -1:
		return false
	return _is_square_attacked(king_sq, not is_white, active_board)


func _is_square_attacked(sq: int, by_white: bool, active_board: Array[String]) -> bool:
	var r: int = int(sq / 8)
	var c: int = sq % 8

	# Pawn attacks
	var pawn_row: int = r + 1 if by_white else r - 1
	var pawn_char: String = "P" if by_white else "p"
	for dc in [-1, 1]:
		if _in_bounds(pawn_row, c + dc) and active_board[pawn_row * 8 + (c + dc)] == pawn_char:
			return true

	# Knight attacks
	var knight_char: String = "N" if by_white else "n"
	for d in KNIGHT_DIRS:
		if _in_bounds(r + d.x, c + d.y) and active_board[(r + d.x) * 8 + (c + d.y)] == knight_char:
			return true

	# King attacks
	var king_char: String = "K" if by_white else "k"
	for d in KING_DIRS:
		if _in_bounds(r + d.x, c + d.y) and active_board[(r + d.x) * 8 + (c + d.y)] == king_char:
			return true

	# Sliding diagonal & straight
	var bishop_char: String = "B" if by_white else "b"
	var rook_char: String = "R" if by_white else "r"
	var queen_char: String = "Q" if by_white else "q"
	if _ray_hits_attacker(r, c, BISHOP_DIRS, [bishop_char, queen_char], active_board):
		return true
	if _ray_hits_attacker(r, c, ROOK_DIRS, [rook_char, queen_char], active_board):
		return true
	return false


func _ray_hits_attacker(
	r: int, c: int, dirs: Array[Vector2i], attackers: Array[String], active_board: Array[String]
) -> bool:
	for d in dirs:
		var nr: int = r + d.x
		var nc: int = c + d.y
		while _in_bounds(nr, nc):
			var p: String = active_board[nr * 8 + nc]
			if not p.is_empty():
				if attackers.has(p):
					return true
				break
			nr += d.x
			nc += d.y
	return false


func _apply_move_to_state(state: Dictionary, from_sq: int, to_sq: int) -> Dictionary:
	var next_board: Array[String] = state["board"].duplicate()
	var next_rights: Dictionary = state["castling"].duplicate()
	var ep: int = int(state["ep"])
	var next_ep: int = -1

	var piece: String = next_board[from_sq]
	var from_r: int = int(from_sq / 8)
	var from_c: int = from_sq % 8
	var to_r: int = int(to_sq / 8)
	var to_c: int = to_sq % 8

	# En passant capture
	if (piece == "P" or piece == "p") and to_sq == ep and next_board[to_sq].is_empty():
		var cap_row: int = from_r
		next_board[cap_row * 8 + to_c] = ""

	# Move piece
	next_board[to_sq] = piece
	next_board[from_sq] = ""

	# Pawn double step sets en passant target
	if (piece == "P" or piece == "p") and abs(to_r - from_r) == 2:
		next_ep = int((from_r + to_r) / 2) * 8 + from_c

	# Auto-promote to Queen
	if piece == "P" and to_r == 0:
		next_board[to_sq] = "Q"
	elif piece == "p" and to_r == 7:
		next_board[to_sq] = "q"

	# Castling rook hop
	if piece == "K" and abs(to_c - from_c) == 2:
		if to_c == 6:
			next_board[7 * 8 + 5] = "R"
			next_board[7 * 8 + 7] = ""
		elif to_c == 2:
			next_board[7 * 8 + 3] = "R"
			next_board[7 * 8 + 0] = ""
	elif piece == "k" and abs(to_c - from_c) == 2:
		if to_c == 6:
			next_board[5] = "r"
			next_board[7] = ""
		elif to_c == 2:
			next_board[3] = "r"
			next_board[0] = ""

	# Update castling rights
	if piece == "K":
		next_rights["K"] = false
		next_rights["Q"] = false
	elif piece == "k":
		next_rights["k"] = false
		next_rights["q"] = false
	if from_sq == 63 or to_sq == 63:
		next_rights["K"] = false
	if from_sq == 56 or to_sq == 56:
		next_rights["Q"] = false
	if from_sq == 7 or to_sq == 7:
		next_rights["k"] = false
	if from_sq == 0 or to_sq == 0:
		next_rights["q"] = false

	return {"board": next_board, "castling": next_rights, "ep": next_ep}


func make_move(from_sq: int, to_sq: int) -> bool:
	if game_over:
		return false
	var expected_white: int = 1 if white_to_move else 0
	var legal: Array[int] = get_legal_moves_for_square(from_sq, [], expected_white)
	if not legal.has(to_sq):
		return false

	var next_state: Dictionary = _apply_move_to_state(_create_state(), from_sq, to_sq)
	board = next_state["board"]
	castling_rights = next_state["castling"]
	en_passant_target = int(next_state["ep"])
	white_to_move = not white_to_move
	selected_square = -1
	highlighted_moves.clear()
	_update_game_status()
	_refresh_ui()
	return true


func _update_game_status() -> void:
	var moves: Array[Dictionary] = _get_all_legal_moves(white_to_move, _create_state())
	var in_check: bool = is_in_check(white_to_move, board)
	if moves.is_empty():
		game_over = true
		if in_check:
			game_status = "checkmate_black" if white_to_move else "checkmate_white"
		else:
			game_status = "stalemate"
		_record_match_result(game_status)
	elif in_check:
		game_status = "check"
	else:
		game_status = "playing"


func _record_match_result(result: String) -> void:
	var exp_gain: int = 15
	if ProgressionManager != null:
		ProgressionManager.elias_chess_matches += 1
		if result == "checkmate_white":
			ProgressionManager.elias_chess_wins += 1
			exp_gain = 40
		elif result == "stalemate":
			exp_gain = 25
		ProgressionManager.add_elias_exp(exp_gain)
		ProgressionManager.progression_changed.emit()
	match_finished.emit(result, get_current_elo())


func resign_match() -> void:
	if game_over:
		return
	game_over = true
	game_status = "resigned"
	selected_square = -1
	highlighted_moves.clear()
	_record_match_result("resigned")
	_refresh_ui()


func evaluate_board(b: Array[String] = []) -> float:
	var active_board: Array[String] = board if b.is_empty() else b
	var score: float = 0.0
	for sq in range(64):
		var p: String = active_board[sq]
		if p.is_empty():
			continue
		var val: float = float(PIECE_VALUES.get(p, 0.0))
		score += val
		var r: int = int(sq / 8)
		var c: int = sq % 8
		var center_dist: float = absf(float(r) - 3.5) + absf(float(c) - 3.5)
		var bonus: float = (7.0 - center_dist) * 0.04
		score += bonus if is_white_piece(p) else -bonus
	return score


func choose_ai_move(elo: int = -1) -> Dictionary:
	var eff_elo: int = get_current_elo() if elo < 0 else elo
	var state: Dictionary = _create_state()
	var moves: Array[Dictionary] = _get_all_legal_moves(false, state)
	if moves.is_empty():
		return {}

	# Low ELO (< 700): random move biased slightly toward captures.
	if eff_elo < 700:
		var captures: Array[Dictionary] = []
		for mv in moves:
			if not board[int(mv["to"])].is_empty():
				captures.append(mv)
		if not captures.is_empty() and _rng.randf() < 0.45:
			return captures[_rng.randi_range(0, captures.size() - 1)]
		return moves[_rng.randi_range(0, moves.size() - 1)]

	# Mid ELO (700..1149): 1-ply material eval with slight randomness.
	if eff_elo < 1150:
		var scored: Array[Dictionary] = []
		for mv in moves:
			var next_state: Dictionary = _apply_move_to_state(state, int(mv["from"]), int(mv["to"]))
			var val: float = -evaluate_board(next_state["board"]) + _rng.randf_range(-0.35, 0.35)
			scored.append({"move": mv, "score": val})
		scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) > float(b["score"]))
		return scored[0]["move"]

	# High ELO (1150..1600): 2-ply minimax with alpha-beta pruning.
	var best_score: float = -99999.0
	var best_move: Dictionary = moves[0]
	for mv in moves:
		var next_state: Dictionary = _apply_move_to_state(state, int(mv["from"]), int(mv["to"]))
		var val: float = _minimax_ab(next_state, 1, -99999.0, 99999.0, false)
		val += _rng.randf_range(-0.05, 0.05)
		if val > best_score:
			best_score = val
			best_move = mv
	return best_move


func _minimax_ab(
	state: Dictionary, depth: int, alpha: float, beta: float, maximizing_black: bool
) -> float:
	if depth == 0:
		return -evaluate_board(state["board"])

	var moves: Array[Dictionary] = _get_all_legal_moves(not maximizing_black, state)
	if moves.is_empty():
		if is_in_check(not maximizing_black, state["board"]):
			return -1000.0 if maximizing_black else 1000.0
		return 0.0

	if maximizing_black:
		var max_eval: float = -99999.0
		var a: float = alpha
		for mv in moves:
			var child: Dictionary = _apply_move_to_state(state, int(mv["from"]), int(mv["to"]))
			var eval_val: float = _minimax_ab(child, depth - 1, a, beta, false)
			max_eval = maxf(max_eval, eval_val)
			a = maxf(a, eval_val)
			if beta <= a:
				break
		return max_eval

	var min_eval: float = 99999.0
	var b_val: float = beta
	for mv in moves:
		var child: Dictionary = _apply_move_to_state(state, int(mv["from"]), int(mv["to"]))
		var eval_val: float = _minimax_ab(child, depth - 1, alpha, b_val, true)
		min_eval = minf(min_eval, eval_val)
		b_val = minf(b_val, eval_val)
		if b_val <= alpha:
			break
	return min_eval


func _on_square_pressed(sq: int) -> void:
	if game_over or not white_to_move:
		return
	if selected_square >= 0 and highlighted_moves.has(sq):
		var moved: bool = make_move(selected_square, sq)
		if moved and not game_over and not white_to_move:
			call_deferred("_perform_ai_turn")
		return

	var piece: String = board[sq]
	if is_white_piece(piece):
		selected_square = sq
		highlighted_moves = get_legal_moves_for_square(sq, [], 1)
	else:
		selected_square = -1
		highlighted_moves.clear()
	_refresh_ui()


func _perform_ai_turn() -> void:
	if game_over or white_to_move:
		return
	var ai_mv: Dictionary = choose_ai_move()
	if not ai_mv.is_empty():
		make_move(int(ai_mv["from"]), int(ai_mv["to"]))


func _build_board_buttons() -> void:
	if board_grid == null:
		return
	for child in board_grid.get_children():
		child.queue_free()
	_square_buttons.clear()
	for sq in range(64):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(36, 36)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 20)
		btn.pressed.connect(_on_square_pressed.bind(sq))
		board_grid.add_child(btn)
		_square_buttons.append(btn)


func _init_styles() -> void:
	_styles["light"] = _make_sq_style(COLOR_LIGHT_SQ)
	_styles["dark"] = _make_sq_style(COLOR_DARK_SQ)
	_styles["selected"] = _make_sq_style(COLOR_SELECTED)
	_styles["legal"] = _make_sq_style(COLOR_LEGAL)
	_styles["check"] = _make_sq_style(COLOR_CHECK)


func _make_sq_style(col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.45, 0.34, 0.24, 0.6)
	sb.content_margin_left = 0.0
	sb.content_margin_right = 0.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	return sb


func _refresh_ui() -> void:
	var elo: int = get_current_elo()
	if title_label:
		title_label.text = "Companion Chess"
	if elo_label:
		elo_label.text = "Elias ELO: %d" % elo
	if status_label:
		status_label.text = _get_status_message()
	if resign_button:
		resign_button.disabled = game_over

	if _square_buttons.size() != 64:
		return
	var check_sq: int = -1
	if not game_over and is_in_check(white_to_move, board):
		check_sq = board.find("K" if white_to_move else "k")
	elif game_status == "checkmate_white":
		check_sq = board.find("k")
	elif game_status == "checkmate_black":
		check_sq = board.find("K")

	for sq in range(64):
		var btn: Button = _square_buttons[sq]
		var p: String = board[sq]
		var is_light: bool = (int(sq / 8) + (sq % 8)) % 2 == 0
		var style_key: String = "light" if is_light else "dark"
		if sq == check_sq:
			style_key = "check"
		elif sq == selected_square:
			style_key = "selected"
		elif highlighted_moves.has(sq):
			style_key = "legal"

		var sb: StyleBoxFlat = _styles[style_key]
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_color_override("font_color", Color(0.20, 0.14, 0.10, 1.0))

		if not p.is_empty():
			btn.text = str(PIECE_UNICODE.get(p, p))
		elif highlighted_moves.has(sq):
			btn.text = "·"
		else:
			btn.text = ""


func _get_status_message() -> String:
	match game_status:
		"checkmate_white":
			return "Checkmate! Vera wins! (+40 EXP)"
		"checkmate_black":
			return "Checkmate! Elias wins! (+15 EXP)"
		"stalemate":
			return "Stalemate! Cozy draw. (+25 EXP)"
		"resigned":
			return "Match resigned. Elias beams! (+15 EXP)"
		"check":
			return "Check! %s to move." % ("Vera (White)" if white_to_move else "Elias (Black)")
		_:
			return "Your turn (White)" if white_to_move else "Elias is thinking..."


func _resolve_game_ui() -> void:
	_game_ui = get_parent() as GameUI
	if _game_ui:
		return
	var ui_layer: Node = get_tree().get_first_node_in_group("ui_layer")
	_game_ui = ui_layer as GameUI
