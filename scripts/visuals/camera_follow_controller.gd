class_name CameraFollowController
extends Node

## Isometric chase-cam: orientation is fixed (a true board-game isometric view doesn't rotate with
## the path), only the position pans to keep whoever's turn it is centered.
signal camera_arrived(player_id: int)

## Looking down and due south — no X component — so the board's primary direction of travel
## (BoardManager's initial heading is Vector3.FORWARD, i.e. -Z) reads as heading up-screen, like
## north on a map, rather than the old diagonal isometric corner view.
@export var view_direction: Vector3 = Vector3(0.0, -1.0, -1.4142136)
@export var follow_distance: float = 40.0
@export var follow_speed: float = 3.0
@export var arrival_position_threshold: float = 0.5

var camera: Camera3D
var game_manager: GameManager
var tokens: PlayerTokenController

var _iso_basis: Basis
var _offset: Vector3

# Game logic advances (and fires turn_started for the next player) the instant a move resolves —
# long before that player's token has actually finished hopping there. Switching immediately would
# make the camera jump to the next player while the previous one is still visibly mid-move. So we
# track the player currently being followed separately from the pending next player, and only
# switch once the followed player's token reports itself settled (or immediately, if nothing was
# moving to begin with).
var _followed_player_id: int = -1
var _pending_player_id: int = -1
var _arrived_player_id: int = -1

func setup(p_camera: Camera3D, p_game_manager: GameManager, p_tokens: PlayerTokenController) -> void:
	camera = p_camera
	game_manager = p_game_manager
	tokens = p_tokens

	var dir := view_direction.normalized()
	_iso_basis = Basis.looking_at(dir, Vector3.UP)
	_offset = -dir * follow_distance
	camera.global_transform.basis = _iso_basis

	game_manager.turn_started.connect(_on_turn_started)
	tokens.token_settled.connect(_on_token_settled)

func _on_turn_started(player: PlayerData) -> void:
	_pending_player_id = player.id

	# Every new turn needs its own camera_arrived — including when the same player goes again
	# right away (e.g. the other player in a 2-player game just got skipped). Without this reset,
	# _arrived_player_id was already equal to _followed_player_id from the previous turn, so the
	# arrival check in _process below would never re-fire, the HUD would never be told the camera
	# "arrived", and the next trivia question would never be shown.
	_arrived_player_id = -1

	if _followed_player_id < 0 or not tokens.is_moving(_followed_player_id):
		_followed_player_id = _pending_player_id

func _on_token_settled(player_id: int) -> void:
	if player_id == _followed_player_id:
		_followed_player_id = _pending_player_id

func _process(delta: float) -> void:
	if camera == null or _followed_player_id < 0:
		return

	var token := tokens.get_token_node(_followed_player_id)
	if token == null:
		return

	var target_position: Vector3 = token.global_position + _offset

	# Exponential decay smoothing (frame-rate independent) rather than a naive delta*speed lerp.
	var position_t := 1.0 - exp(-follow_speed * delta)
	camera.global_position = camera.global_position.lerp(target_position, position_t)
	camera.global_transform.basis = _iso_basis

	if _arrived_player_id != _followed_player_id:
		var position_error := camera.global_position.distance_to(target_position)
		if position_error <= arrival_position_threshold:
			_arrived_player_id = _followed_player_id
			camera_arrived.emit(_followed_player_id)
