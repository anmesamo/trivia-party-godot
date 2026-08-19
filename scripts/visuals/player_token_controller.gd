class_name PlayerTokenController
extends Node3D

## Fired once a player's token finishes hopping to its final tile — lets other systems (the
## camera) wait for the visual movement to actually finish rather than reacting the instant game
## logic advances.
signal token_settled(player_id: int)

@export var hop_duration: float = 0.4
@export var hop_height: float = 0.6
@export var regroup_duration: float = 0.25

## Matches the avatar capsule's footprint radius (see PlayerAvatarFactory) — twice this is the
## distance at which two tokens are touching edge-to-edge without overlapping.
const TOKEN_FOOTPRINT_RADIUS: float = 0.42
const TOKEN_TOUCH_SPACING: float = TOKEN_FOOTPRINT_RADIUS * 2.0

var game_manager: GameManager
var board: BoardManager

var _tokens: Dictionary = {} # player_id -> Node3D
var _displayed_tile_index: Dictionary = {} # player_id -> int
var _moving_players: Dictionary = {} # player_id -> true
var _hop_generation: Dictionary = {} # player_id -> int; lets a newer hop cancel a stale one in flight

func is_moving(player_id: int) -> bool:
	return _moving_players.has(player_id)

func get_token_node(player_id: int) -> Node3D:
	return _tokens.get(player_id)

func setup(p_game_manager: GameManager, p_board: BoardManager) -> void:
	game_manager = p_game_manager
	board = p_board
	game_manager.turn_started.connect(_on_turn_started)
	game_manager.player_moved.connect(_on_player_moved)
	# Swap-based events (Shortcut/Stumble) silently move a player other than the one the event
	# fired for, so re-sync everyone rather than just the acting player.
	game_manager.event_triggered.connect(func(_player, _result): _sync_all_tokens())

func _on_turn_started(_player: PlayerData) -> void:
	if _tokens.is_empty():
		_spawn_tokens()
	_sync_all_tokens()

func _on_player_moved(player: PlayerData, _tile_index: int) -> void:
	_sync_token(player)

func _spawn_tokens() -> void:
	for player in game_manager.players:
		_displayed_tile_index[player.id] = player.current_tile_index

	for player in game_manager.players:
		var pos := _get_token_position(player.id, player.current_tile_index)
		var token := PlayerAvatarFactory.create(
			"PlayerToken_%d_%s" % [player.id, player.player_name],
			player.player_name,
			player.avatar_color_index,
			pos)
		add_child(token)

		var tile := board.get_tile(player.current_tile_index)
		token.look_at(token.global_position + tile.forward, Vector3.UP)

		_tokens[player.id] = token

func _sync_all_tokens() -> void:
	for player in game_manager.players:
		_sync_token(player)

func _sync_token(player: PlayerData) -> void:
	if not _tokens.has(player.id):
		return
	if _displayed_tile_index[player.id] == player.current_tile_index:
		return

	var generation: int = _hop_generation.get(player.id, 0) + 1
	_hop_generation[player.id] = generation
	_moving_players[player.id] = true
	_hop_to_tile(player, generation)

func _hop_to_tile(player: PlayerData, generation: int) -> void:
	var token: Node3D = _tokens[player.id]
	var target: int = player.current_tile_index
	var current: int = _displayed_tile_index[player.id]
	var step := 1 if current < target else -1

	# Leaving this tile changes how everyone still standing on it should be grouped (e.g. the two
	# left behind can now move back together) — reflow them once, before this token actually moves.
	_reflow_stationary_group(current, player.id)

	# Use the token's actual current position (not a fresh _get_token_position call) as the start
	# of the first segment — the reflow above may have just changed what that call would now return
	# for this tile, but the token's real on-screen position hasn't jumped, so the hop must animate
	# from where it visually is, not from a freshly recomputed (and now different) spot.
	var start := token.position

	while current != target:
		var next := current + step
		var end := _get_token_position(player.id, next)

		var move_direction := end - start
		if move_direction.length_squared() > 0.0001:
			token.look_at(token.global_position + move_direction.normalized(), Vector3.UP)

		var tween := create_tween()
		tween.tween_method(func(t: float):
			var p := start.lerp(end, t)
			p.y += sin(t * PI) * hop_height
			token.position = p
		, 0.0, 1.0, hop_duration)
		await tween.finished

		# A newer sync (game state moved again before this hop finished) superseded us — bail out
		# without emitting token_settled so the newer hop is the one that finishes the sequence.
		if _hop_generation.get(player.id, 0) != generation:
			return

		token.position = end
		current = next
		_displayed_tile_index[player.id] = current
		start = end

	_moving_players.erase(player.id)
	# Arriving at the final tile changes how anyone already parked there should be grouped (e.g.
	# a lone occupant needs to shift off-center to make room) — this token's own position was
	# already set correctly above, so only the others sharing the tile need to be reflowed.
	_reflow_stationary_group(target, player.id)
	token_settled.emit(player.id)

## Smoothly slides every OTHER stationary token sharing tile_index to its up-to-date group
## position — called whenever a token joins or leaves that tile, since the ideal position for
## everyone else on it can shift too (e.g. two players sharing a tile stand apart, but if one
## leaves the other should re-center).
func _reflow_stationary_group(tile_index: int, moved_player_id: int) -> void:
	for player in game_manager.players:
		if player.id == moved_player_id or is_moving(player.id):
			continue
		if _displayed_tile_index.get(player.id, -1) != tile_index:
			continue

		var token: Node3D = _tokens.get(player.id)
		if token == null:
			continue

		var target_pos := _get_token_position(player.id, tile_index)
		if token.position.distance_to(target_pos) < 0.01:
			continue

		var tween := create_tween()
		tween.set_trans(Tween.TRANS_QUAD)
		tween.set_ease(Tween.EASE_OUT)
		tween.tween_property(token, "position", target_pos, regroup_duration)

## Every player currently standing on tile_index (settled there, not mid-hop), sorted for a stable
## left-to-right order — used both to place a token and to decide who else needs to shift for it.
func _stationed_players_at(tile_index: int) -> Array[int]:
	var ids: Array[int] = []
	for player in game_manager.players:
		if is_moving(player.id):
			continue
		if _displayed_tile_index.get(player.id, -1) == tile_index:
			ids.append(player.id)
	ids.sort()
	return ids

func _get_token_position(player_id: int, tile_index: int) -> Vector3:
	var tile := board.get_tile(tile_index)
	var right := Vector3.UP.cross(tile.forward).normalized()

	# Alone on the tile: dead center. Otherwise: spread out just enough to touch, not overlap,
	# centered as a group — growing past the tile's own edge once there truly isn't room is
	# expected rather than something to hide by cramming everyone artificially tight.
	var group := _stationed_players_at(tile_index)
	if not group.has(player_id):
		group.append(player_id)
		group.sort()
	var rank := group.find(player_id)
	var group_center := (group.size() - 1) / 2.0

	var pos := tile.world_position + right * ((rank - group_center) * TOKEN_TOUCH_SPACING)
	pos.y = 0.0
	return pos
