class_name GameplayHUD
extends Control

const MAX_ANSWER_BUTTONS := 4
const TOAST_DURATION := 3.0

var game_manager: GameManager
var tokens: PlayerTokenController
var events: EventManager
var camera_follow: CameraFollowController

var _turn_label: Label
var _dice_result_label: Label

var _trivia_panel: PanelContainer
var _question_label: Label
var _timer_label: Label
var _timer_active: bool = false
var _timer_remaining: float = 0.0
var _answer_buttons: Array[Button] = []
var _pending_trivia_player: PlayerData
var _pending_trivia_question: TriviaQuestion

var _dice_panel: PanelContainer
var _roll_button: Button
var _manual_dice_row: HBoxContainer

var _event_reveal_panel: PanelContainer
var _event_reveal_description_label: Label
var _pending_event_player_id: int = -1
var _pending_event_definition: GameEventDefinition

var _event_toast: PanelContainer
var _event_toast_label: Label
var _toast_timer: SceneTreeTimer

var _winner_panel: PanelContainer
var _winner_label: Label

func setup(p_game_manager: GameManager, p_tokens: PlayerTokenController, p_events: EventManager, p_camera_follow: CameraFollowController) -> void:
	game_manager = p_game_manager
	tokens = p_tokens
	events = p_events
	camera_follow = p_camera_follow

	anchor_right = 1.0
	anchor_bottom = 1.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_build()
	_subscribe()
	visible = false

func _subscribe() -> void:
	game_manager.turn_started.connect(_on_turn_started)
	game_manager.trivia_question_presented.connect(_on_trivia_presented)
	game_manager.trivia_answered.connect(_on_trivia_answered)
	game_manager.dice_rolled.connect(_on_dice_rolled)
	game_manager.landed_on_event_tile.connect(_on_landed_on_event_tile)
	game_manager.event_triggered.connect(_on_event_triggered)
	game_manager.game_over.connect(_on_game_over)
	game_manager.trivia_time_limited.connect(_on_trivia_time_limited)
	tokens.token_settled.connect(_on_token_settled)
	camera_follow.camera_arrived.connect(_on_camera_arrived)

func _build() -> void:
	_build_turn_banner()
	_build_trivia_panel()
	_build_dice_panel()
	_build_event_reveal_panel()
	_build_event_toast()
	_build_winner_panel()
	_build_quit_button()

func _build_turn_banner() -> void:
	var vbox := VBoxContainer.new()
	vbox.name = "TurnBanner"
	vbox.add_theme_constant_override("separation", 6)
	add_child(vbox)

	_turn_label = UIFactory.create_label(vbox, "", 26, Color(0.98, 0.98, 0.98))
	_dice_result_label = UIFactory.create_label(vbox, "", 20, Color(0.88, 0.88, 0.88))

	vbox.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 20)
	vbox.grow_horizontal = Control.GROW_DIRECTION_BOTH

func _build_trivia_panel() -> void:
	# Top-left so it never covers the board and reads first, before the dice/event panels that
	# follow later in the same turn — all three share this anchor so nothing jumps around the screen.
	_trivia_panel = UIFactory.create_panel(self, "TriviaPanel")
	_trivia_panel.custom_minimum_size = Vector2(480, 0)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	_trivia_panel.add_child(layout)

	_question_label = UIFactory.create_label(layout, "", 24, UIFactory.TEXT_COLOR, true)

	_timer_label = UIFactory.create_label(layout, "", 22, UIFactory.BUTTON_DANGER_BG)
	_timer_label.visible = false

	for i in range(MAX_ANSWER_BUTTONS):
		var index := i
		var color: Color = UIFactory.ANSWER_COLORS[i % UIFactory.ANSWER_COLORS.size()]
		var button := UIFactory.create_button(layout, "", func(): game_manager.submit_trivia_answer(index), 120, color)
		button.custom_minimum_size = Vector2(0, 48)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_answer_buttons.append(button)

	_trivia_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	_trivia_panel.grow_horizontal = Control.GROW_DIRECTION_END
	_trivia_panel.grow_vertical = Control.GROW_DIRECTION_END
	_trivia_panel.visible = false

func _build_dice_panel() -> void:
	_dice_panel = UIFactory.create_panel(self, "DicePanel")
	_dice_panel.custom_minimum_size = Vector2(480, 0)

	var layout := VBoxContainer.new()
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_theme_constant_override("separation", 12)
	_dice_panel.add_child(layout)

	UIFactory.create_label(layout, "Correct! Roll the dice.", 22)
	_roll_button = UIFactory.create_button(layout, "Roll Dice", func(): game_manager.request_roll(), 120, UIFactory.BUTTON_PRIMARY_BG)

	_manual_dice_row = UIFactory.create_row(layout, "ManualDiceRow")
	for i in range(1, 7):
		var value := i
		UIFactory.create_button(_manual_dice_row, str(value), func(): game_manager.submit_manual_roll(value), 50)

	_dice_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	_dice_panel.grow_horizontal = Control.GROW_DIRECTION_END
	_dice_panel.grow_vertical = Control.GROW_DIRECTION_END
	_dice_panel.visible = false

func _build_event_reveal_panel() -> void:
	_event_reveal_panel = UIFactory.create_panel(self, "EventRevealPanel")
	_event_reveal_panel.custom_minimum_size = Vector2(480, 0)

	var layout := VBoxContainer.new()
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_theme_constant_override("separation", 12)
	_event_reveal_panel.add_child(layout)

	UIFactory.create_label(layout, "EVENT", 26)
	_event_reveal_description_label = UIFactory.create_label(layout, "", 20, UIFactory.TEXT_COLOR, true)
	UIFactory.create_button(layout, "Submit", func(): game_manager.submit_event(), 120, UIFactory.BUTTON_PRIMARY_BG)

	_event_reveal_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, 20)
	_event_reveal_panel.grow_horizontal = Control.GROW_DIRECTION_END
	_event_reveal_panel.grow_vertical = Control.GROW_DIRECTION_END
	_event_reveal_panel.visible = false

func _build_event_toast() -> void:
	_event_toast = UIFactory.create_panel(self, "EventToast")
	_event_toast.custom_minimum_size = Vector2(700, 0)
	_event_toast_label = UIFactory.create_label(_event_toast, "", 20, UIFactory.TEXT_COLOR, true)
	_event_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 30)
	_event_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_event_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_event_toast.visible = false

func _build_winner_panel() -> void:
	_winner_panel = UIFactory.create_panel(self, "WinnerPanel")
	_winner_panel.custom_minimum_size = Vector2(500, 0)

	var layout := VBoxContainer.new()
	layout.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_theme_constant_override("separation", 20)
	_winner_panel.add_child(layout)

	_winner_label = UIFactory.create_label(layout, "", 30)
	UIFactory.create_button(layout, "Play Again", func(): get_tree().reload_current_scene(), 120, UIFactory.BUTTON_PRIMARY_BG)

	_winner_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_winner_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_winner_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_winner_panel.visible = false

func _build_quit_button() -> void:
	var quit_button := UIFactory.create_button(self, "Quit", func(): get_tree().quit(), 100, UIFactory.BUTTON_DANGER_BG)
	quit_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 20)
	quit_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN

func _on_turn_started(player: PlayerData) -> void:
	_turn_label.text = "%s's turn" % player.player_name
	_dice_result_label.text = ""

# Fires the instant the next turn's question is chosen — well before the camera has finished
# panning to the new player (it's often still mid-swing away from the previous one). Hide the dice
# panel right away, but hold the question itself until _on_camera_arrived confirms the pan actually
# finished, so it doesn't pop up over a board shot that's still moving.
func _on_trivia_presented(player: PlayerData, question: TriviaQuestion) -> void:
	UIFactory.animate_hide(_dice_panel)
	_pending_trivia_player = player
	_pending_trivia_question = question

func _on_camera_arrived(player_id: int) -> void:
	if _pending_trivia_player == null or _pending_trivia_player.id != player_id:
		return

	_show_trivia_panel(_pending_trivia_player, _pending_trivia_question)
	_pending_trivia_player = null
	_pending_trivia_question = null

	# Only now — question genuinely visible, camera settled — does a "Rushed!" countdown actually
	# start counting; a no-op if this turn's question isn't time-limited.
	game_manager.begin_trivia_countdown_if_needed()

func _show_trivia_panel(_player: PlayerData, question: TriviaQuestion) -> void:
	_question_label.text = question.text

	for i in range(MAX_ANSWER_BUTTONS):
		var has_answer := i < question.answers.size()
		_answer_buttons[i].visible = has_answer
		if has_answer:
			_answer_buttons[i].text = question.answers[i]

	UIFactory.animate_show(_trivia_panel)

func _on_trivia_answered(player: PlayerData, correct: bool) -> void:
	_timer_active = false
	_timer_label.visible = false

	UIFactory.animate_hide(_trivia_panel)
	_show_toast(("Correct! %s may roll." % player.player_name) if correct else ("Wrong — %s's turn is over." % player.player_name))

	if correct:
		_show_dice_panel()

func _on_trivia_time_limited(_player: PlayerData, seconds: float) -> void:
	_timer_remaining = seconds
	_timer_active = true
	_timer_label.visible = true
	_timer_label.text = "⏱ %d seconds left!" % ceili(_timer_remaining)

func _process(delta: float) -> void:
	if not _timer_active:
		return
	_timer_remaining = maxf(0.0, _timer_remaining - delta)
	_timer_label.text = "⏱ %d seconds left!" % ceili(_timer_remaining)
	if _timer_remaining <= 0.0:
		_timer_active = false

func _on_dice_rolled(value: int) -> void:
	_dice_result_label.text = "Rolled: %d" % value
	UIFactory.animate_hide(_dice_panel)

# Fires the instant the player's logical position lands on an event tile — well before their token
# has actually visually hopped there. Don't show the reveal panel yet unless the token's already
# settled (it won't be); wait for _on_token_settled instead so the player actually sees themselves
# arrive before being asked to submit.
func _on_landed_on_event_tile(player: PlayerData, chosen_event: GameEventDefinition) -> void:
	_pending_event_player_id = player.id
	_pending_event_definition = chosen_event
	if not tokens.is_moving(player.id):
		_show_event_reveal_panel()

func _on_token_settled(player_id: int) -> void:
	if player_id == _pending_event_player_id:
		_show_event_reveal_panel()

func _show_event_reveal_panel() -> void:
	_pending_event_player_id = -1
	_event_reveal_description_label.text = events.get_preview_text(_pending_event_definition)
	UIFactory.animate_show(_event_reveal_panel)

func _on_event_triggered(player: PlayerData, result: EventResult) -> void:
	UIFactory.animate_hide(_event_reveal_panel)

	var tag := "GOOD" if result.event.is_good_event else "BAD"
	_show_toast("[%s] %s: %s" % [tag, result.event.title, result.summary])

	# An extra-turn event puts the game back into WAITING_FOR_ROLL, but the dice panel was already
	# hidden by the roll that landed on this tile — without this, the game looks stuck with no way to reroll.
	if result.event.effect_type == Enums.EventEffectType.EXTRA_TURN:
		_show_dice_panel()

func _show_dice_panel() -> void:
	var manual := game_manager.dice_mode() == Enums.DiceMode.MANUAL
	_roll_button.visible = not manual
	_manual_dice_row.visible = manual
	UIFactory.animate_show(_dice_panel)

func _on_game_over(player: PlayerData) -> void:
	_dice_panel.visible = false
	_trivia_panel.visible = false
	_winner_label.text = "%s wins!" % player.player_name
	UIFactory.animate_show(_winner_panel)

func _show_toast(message: String) -> void:
	_event_toast_label.text = message
	UIFactory.animate_show(_event_toast)

	_toast_timer = get_tree().create_timer(TOAST_DURATION)
	var this_timer := _toast_timer
	_toast_timer.timeout.connect(func():
		if _toast_timer == this_timer:
			UIFactory.animate_hide(_event_toast)
	)
