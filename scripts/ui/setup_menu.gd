class_name SetupMenu
extends Control

signal start_requested(settings: GameSettings)

const MIN_PLAYERS := 2
const MAX_PLAYERS := 15

const MIN_BOARD_LENGTH := 10
const MAX_BOARD_LENGTH := 150
const BOARD_LENGTH_STEP := 5

var _player_count := 4
var _board_length := 70
var _name_fields: Array[LineEdit] = []

var _player_count_label: Label
var _board_length_label: Label
var _name_list_content: VBoxContainer
var _manual_dice_toggle: CheckButton
var _manual_order_toggle: CheckButton
var _manual_order_field: LineEdit

func _ready() -> void:
	anchor_right = 1.0
	anchor_bottom = 1.0
	_build()

func _build() -> void:
	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	add_child(center)

	var panel := UIFactory.create_panel(center, "SetupPanel")
	panel.custom_minimum_size = Vector2(560, 0)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	panel.add_child(layout)

	UIFactory.create_label(layout, "Trivia Party — Setup", 28)

	var count_row := UIFactory.create_row(layout, "PlayerCountRow")
	UIFactory.create_button(count_row, "-", _decrease_player_count, 50)
	_player_count_label = UIFactory.create_label(count_row, "Players: %d" % _player_count, 22)
	_player_count_label.custom_minimum_size = Vector2(160, 0)
	UIFactory.create_button(count_row, "+", _increase_player_count, 50)

	var board_length_row := UIFactory.create_row(layout, "BoardLengthRow")
	UIFactory.create_button(board_length_row, "-", _decrease_board_length, 50)
	_board_length_label = UIFactory.create_label(board_length_row, "Steps: %d" % _board_length, 22)
	_board_length_label.custom_minimum_size = Vector2(160, 0)
	UIFactory.create_button(board_length_row, "+", _increase_board_length, 50)

	_name_list_content = UIFactory.create_scroll_list(layout, 240)

	_manual_dice_toggle = UIFactory.create_check_button(layout, "Use a physical dice (manual input)", false, Callable())
	_manual_order_toggle = UIFactory.create_check_button(layout, "Set turn order manually", false, _on_manual_order_toggled)

	_manual_order_field = UIFactory.create_line_edit(layout, "e.g. 3,1,2,4 (player numbers, one full order)")
	_manual_order_field.visible = false

	var actions_row := UIFactory.create_row(layout, "ActionsRow")
	UIFactory.create_button(actions_row, "Start Game", _on_start_game, 180, UIFactory.BUTTON_PRIMARY_BG)
	UIFactory.create_button(actions_row, "Quit", _on_quit, 120, UIFactory.BUTTON_DANGER_BG)

	_rebuild_name_fields()

func _increase_player_count() -> void:
	if _player_count >= MAX_PLAYERS:
		return
	_player_count += 1
	_refresh_player_count_ui()

func _decrease_player_count() -> void:
	if _player_count <= MIN_PLAYERS:
		return
	_player_count -= 1
	_refresh_player_count_ui()

func _refresh_player_count_ui() -> void:
	_player_count_label.text = "Players: %d" % _player_count
	_rebuild_name_fields()

func _increase_board_length() -> void:
	_board_length = mini(_board_length + BOARD_LENGTH_STEP, MAX_BOARD_LENGTH)
	_board_length_label.text = "Steps: %d" % _board_length

func _decrease_board_length() -> void:
	_board_length = maxi(_board_length - BOARD_LENGTH_STEP, MIN_BOARD_LENGTH)
	_board_length_label.text = "Steps: %d" % _board_length

func _rebuild_name_fields() -> void:
	var existing_names: Array[String] = []
	for field in _name_fields:
		existing_names.append(field.text)

	for field in _name_fields:
		field.queue_free()
	_name_fields.clear()

	for i in range(_player_count):
		var field := UIFactory.create_line_edit(_name_list_content, "Player %d name" % (i + 1))
		if i < existing_names.size():
			field.text = existing_names[i]
		_name_fields.append(field)

func _on_manual_order_toggled(is_on: bool) -> void:
	_manual_order_field.visible = is_on

func _on_start_game() -> void:
	var settings := GameSettings.new()
	settings.player_count = _player_count
	settings.board_length = _board_length
	settings.dice_mode = Enums.DiceMode.MANUAL if _manual_dice_toggle.button_pressed else Enums.DiceMode.VIRTUAL

	for field in _name_fields:
		var trimmed := field.text.strip_edges()
		settings.player_names.append(trimmed if not trimmed.is_empty() else "Player %d" % (settings.player_names.size() + 1))

	if _manual_order_toggle.button_pressed:
		settings.manual_turn_order = _parse_manual_order(_manual_order_field.text, _player_count)

	start_requested.emit(settings)

func _on_quit() -> void:
	get_tree().quit()

func _parse_manual_order(raw: String, player_count: int):
	var parts := raw.split(",")
	var order: Array[int] = []
	for part in parts:
		var trimmed := part.strip_edges()
		if trimmed.is_valid_int():
			order.append(int(trimmed) - 1)

	var unique := {}
	for id in order:
		unique[id] = true

	var is_valid_permutation := order.size() == player_count \
		and unique.size() == player_count \
		and order.all(func(id): return id >= 0 and id < player_count)

	if not is_valid_permutation:
		push_warning("Manual turn order was invalid (must list every player number exactly once) — falling back to sequential order.")
		return null

	return order
