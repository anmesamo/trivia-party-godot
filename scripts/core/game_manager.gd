class_name GameManager
extends Node

@export var event_reveal_pause: float = 1.5

var state: Enums.GameState = Enums.GameState.SETUP
var players: Array[PlayerData] = []

var board: BoardManager
var dice: DiceController
var events: EventManager
var trivia: TriviaManager

signal turn_started(player: PlayerData)
signal trivia_question_presented(player: PlayerData, question: TriviaQuestion)
signal trivia_answered(player: PlayerData, correct: bool)
signal dice_rolled(value: int)
signal player_moved(player: PlayerData, tile_index: int)
signal landed_on_event_tile(player: PlayerData, event_def: GameEventDefinition)
signal event_triggered(player: PlayerData, result: EventResult)
signal game_over(player: PlayerData)
## Fired once the current question actually becomes answerable (see begin_trivia_countdown_if_needed)
## when the "Rushed!" event applies — the HUD is what knows when that truly is, since the question
## itself can be presented well before the camera finishes panning to it.
signal trivia_time_limited(player: PlayerData, seconds: float)

var _turns := TurnManager.new()
var _current_question: TriviaQuestion
var _pending_event: GameEventDefinition
var _pending_time_limit_seconds: float = 0.0
var _trivia_timeout_token: int = 0

## Called explicitly by whoever creates this node, right after add_child — rather than relying on
## _ready() ordering between this node and the child components it owns.
func initialize() -> void:
	board = BoardManager.new()

	dice = DiceController.new()
	dice.name = "DiceController"
	add_child(dice)

	events = EventManager.new()
	events.name = "EventManager"
	add_child(events)

	trivia = TriviaManager.new()
	trivia.name = "TriviaManager"
	add_child(trivia)
	trivia.load_questions()

	dice.dice_resolved.connect(_on_dice_resolved)

func dice_mode() -> Enums.DiceMode:
	return dice.mode

func start_game(settings: GameSettings) -> void:
	dice.mode = settings.dice_mode
	board.generate_board(settings.board_length)

	players = []
	for i in range(settings.player_count):
		var player_name: String = settings.player_names[i] if i < settings.player_names.size() else "Player %d" % (i + 1)
		players.append(PlayerData.new(i, player_name, i))

	var manual_order: Array = settings.manual_turn_order if settings.manual_turn_order != null else []
	_turns.set_turn_order(players, manual_order)

	_begin_turn(_turns.current_player())

func _begin_turn(player: PlayerData) -> void:
	state = Enums.GameState.AWAITING_TRIVIA
	turn_started.emit(player)

	_current_question = trivia.get_random_question()
	trivia_question_presented.emit(player, _current_question)

	# Consumed here (this question is the one it was meant for) but not yet acted on — the actual
	# countdown only starts once the HUD confirms the question is genuinely on screen, via
	# begin_trivia_countdown_if_needed(), so a player never loses time to a camera pan they can't
	# even see the question during.
	_pending_time_limit_seconds = player.pending_question_time_limit
	player.pending_question_time_limit = 0.0

## Called by the HUD once the trivia panel is actually visible to the player — starts the real
## countdown for a "Rushed!" question, forcing a wrong answer if time runs out first.
func begin_trivia_countdown_if_needed() -> void:
	if _pending_time_limit_seconds <= 0.0:
		return
	var seconds := _pending_time_limit_seconds
	_pending_time_limit_seconds = 0.0
	trivia_time_limited.emit(_turns.current_player(), seconds)
	_run_trivia_timeout(seconds)

func _run_trivia_timeout(seconds: float) -> void:
	_trivia_timeout_token += 1
	var token := _trivia_timeout_token
	await get_tree().create_timer(seconds).timeout

	# A newer turn/timeout superseded this one, or the player already answered — either way, this
	# timeout is stale and must not force anything.
	if token != _trivia_timeout_token or state != Enums.GameState.AWAITING_TRIVIA:
		return

	submit_trivia_answer(-1) # always wrong — TriviaManager never assigns a negative correct index

func submit_trivia_answer(answer_index: int) -> bool:
	if state != Enums.GameState.AWAITING_TRIVIA:
		return false

	var player := _turns.current_player()
	var correct := trivia.check_answer(_current_question, answer_index)
	trivia_answered.emit(player, correct)

	if correct:
		state = Enums.GameState.WAITING_FOR_ROLL
	else:
		_end_turn()

	return correct

func request_roll() -> void:
	if state != Enums.GameState.WAITING_FOR_ROLL or dice.mode != Enums.DiceMode.VIRTUAL:
		return

	dice.roll_virtual()

func submit_manual_roll(value: int) -> bool:
	if state != Enums.GameState.WAITING_FOR_ROLL or dice.mode != Enums.DiceMode.MANUAL:
		return false

	return dice.submit_manual_value(value)

func _on_dice_resolved(value: int) -> void:
	dice_rolled.emit(value)
	_move_current_player(value)

func _move_current_player(steps: int) -> void:
	state = Enums.GameState.MOVING
	var player := _turns.current_player()
	player.current_tile_index = mini(board.goal_index(), player.current_tile_index + steps)
	player_moved.emit(player, player.current_tile_index)

	_resolve_tile(player)

func _resolve_tile(player: PlayerData) -> void:
	state = Enums.GameState.RESOLVING_TILE

	if player.current_tile_index >= board.goal_index():
		state = Enums.GameState.GAME_OVER
		game_over.emit(player)
		return

	var tile := board.get_tile(player.current_tile_index)
	if tile.type == Enums.TileType.GOOD_EVENT or tile.type == Enums.TileType.BAD_EVENT:
		# Choose the event now so the UI can show what it actually does (title + concrete effect),
		# but don't apply it yet — nothing happens until the player explicitly hits Submit. The
		# tile's own color already committed to good-or-bad, so the event is drawn from that pool.
		state = Enums.GameState.AWAITING_EVENT_REVEAL
		_pending_event = events.choose_random_event(tile.type == Enums.TileType.GOOD_EVENT)
		landed_on_event_tile.emit(player, _pending_event)
		return

	_end_turn()

func submit_event() -> bool:
	if state != Enums.GameState.AWAITING_EVENT_REVEAL or _pending_event == null:
		return false

	var player := _turns.current_player()
	var result := events.apply_event(_pending_event, player, players, board.goal_index())
	_pending_event = null

	# Reuse RESOLVING_TILE as a transient "outcome is on screen, nothing else may happen yet" state —
	# without this pause, the next turn's trivia (or the extra-turn reroll) would appear in the very
	# same instant as the event's outcome message, leaving no moment where only the outcome is visible.
	state = Enums.GameState.RESOLVING_TILE
	event_triggered.emit(player, result)

	_proceed_after_event_reveal(player, result)
	return true

func _proceed_after_event_reveal(player: PlayerData, result: EventResult) -> void:
	await get_tree().create_timer(event_reveal_pause).timeout

	if player.current_tile_index >= board.goal_index():
		state = Enums.GameState.GAME_OVER
		game_over.emit(player)
		return

	if result.event.effect_type == Enums.EventEffectType.EXTRA_TURN:
		# Reward for a turn already earned by answering correctly — reroll without a new question.
		state = Enums.GameState.WAITING_FOR_ROLL
		return

	_end_turn()

func _end_turn() -> void:
	state = Enums.GameState.TURN_COMPLETE
	var next := _turns.advance()
	_begin_turn(next)
