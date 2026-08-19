class_name DiceVisualController
extends Node3D

const DICE_TEXTURE_DIR := "res://assets/kenny/board_game/PNG/Dice/"
const THROW_SOUND_PATH := "res://assets/kenny/board_game/Bonus/dieThrow1.ogg"

# Which local axis points "up" out of the die when that value is rolled — arbitrary but fixed,
# and opposite faces sum to 7 like a real die.
const FACE_NORMAL_FOR_VALUE := {
	1: Vector3.RIGHT, 6: Vector3.LEFT,
	2: Vector3.UP, 5: Vector3.DOWN,
	3: Vector3.FORWARD, 4: Vector3.BACK,
}

@export var tumble_duration: float = 1.1
@export var settle_duration: float = 0.25
@export var read_pause: float = 0.4
@export var spin_speed_degrees: float = 900.0
@export var hover_offset: Vector3 = Vector3(0.0, 2.6, 0.0)

var dice: DiceController
var game_manager: GameManager
var tokens: PlayerTokenController

var _die_visual: Node3D
var _throw_sound: AudioStreamPlayer3D
var _active_player_id: int = -1

func setup(p_dice: DiceController, p_game_manager: GameManager, p_tokens: PlayerTokenController) -> void:
	dice = p_dice
	game_manager = p_game_manager
	tokens = p_tokens

	_build_die_visual()

	dice.virtual_roll_started.connect(_on_roll_started)
	game_manager.turn_started.connect(func(player: PlayerData): _active_player_id = player.id)

func _build_die_visual() -> void:
	_die_visual = Node3D.new()
	_die_visual.name = "DiceVisual"

	var half := 0.4
	for value in FACE_NORMAL_FOR_VALUE.keys():
		var normal: Vector3 = FACE_NORMAL_FOR_VALUE[value]

		var face := MeshInstance3D.new()
		face.name = "Face_%d" % value
		var quad := QuadMesh.new()
		quad.size = Vector2(0.8, 0.8)
		face.mesh = quad

		var material := StandardMaterial3D.new()
		material.albedo_texture = load("%sdieWhite%d.png" % [DICE_TEXTURE_DIR, value])
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		face.material_override = material

		face.position = normal * half
		# QuadMesh faces +Z (Vector3.BACK) by default; rotate that to point along this face's normal.
		face.quaternion = Quaternion(Vector3.BACK, normal)
		_die_visual.add_child(face)

	_die_visual.visible = false
	add_child(_die_visual)

	_throw_sound = AudioStreamPlayer3D.new()
	_throw_sound.stream = load(THROW_SOUND_PATH)
	_die_visual.add_child(_throw_sound)

func _on_roll_started(value: int) -> void:
	var token := tokens.get_token_node(_active_player_id)
	_die_visual.global_position = (token.global_position if token != null else Vector3.ZERO) + hover_offset
	_throw_sound.play()
	_tumble_and_settle(value)

func _tumble_and_settle(value: int) -> void:
	_die_visual.visible = true
	_die_visual.quaternion = Quaternion.IDENTITY
	var random_axis := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()

	var elapsed := 0.0
	while elapsed < tumble_duration:
		var delta := get_process_delta_time()
		elapsed += delta
		_die_visual.rotate(random_axis, deg_to_rad(spin_speed_degrees) * delta)
		await get_tree().process_frame

	var start_rotation := _die_visual.quaternion
	var target_rotation := Quaternion(FACE_NORMAL_FOR_VALUE[value], Vector3.UP)

	var settle_elapsed := 0.0
	while settle_elapsed < settle_duration:
		var delta := get_process_delta_time()
		settle_elapsed += delta
		_die_visual.quaternion = start_rotation.slerp(target_rotation, clampf(settle_elapsed / settle_duration, 0.0, 1.0))
		await get_tree().process_frame
	_die_visual.quaternion = target_rotation

	await get_tree().create_timer(read_pause).timeout

	_die_visual.visible = false
	dice.confirm_roll(value)
