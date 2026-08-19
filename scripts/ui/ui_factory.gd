class_name UIFactory
extends RefCounted

## Builds plain Control nodes at runtime, styled consistently, so the game doesn't depend on
## hand-wired scene files for its UI. Palette matches the bright party-board scene (cream cards,
## saturated buttons) rather than a generic dark-UI look.

const PANEL_BG := Color(0.99, 0.97, 0.92, 0.97)
const BUTTON_BG := Color(0.30, 0.55, 0.95) # matches the Normal-tile blue
const BUTTON_PRIMARY_BG := Color(1.0, 0.75, 0.15) # matches the Goal-tile gold — reserved for the main call-to-action
const BUTTON_DANGER_BG := Color(0.90, 0.35, 0.32)
const ACCENT_GOOD := Color(0.30, 0.80, 0.40) # matches the Event-tile green
const ACCENT_BAD := Color(0.90, 0.30, 0.30)
const TEXT_COLOR := Color(0.22, 0.18, 0.14)
const MUTED_TEXT_COLOR := Color(0.48, 0.42, 0.36)
const TEXT_ON_DARK_BUTTON := Color(0.98, 0.98, 0.98)

## Answer buttons cycle through these so each option reads as a distinct choice, Kahoot-style.
const ANSWER_COLORS: Array[Color] = [
	Color(0.30, 0.55, 0.95), # blue
	Color(0.90, 0.35, 0.32), # red
	Color(0.98, 0.75, 0.15), # gold
	Color(0.30, 0.80, 0.40), # green
]

static func make_stylebox(bg: Color, corner: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(corner)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.12)
	sb.shadow_size = 6
	return sb

static func create_panel(parent: Node, panel_name: String, bg: Color = PANEL_BG, corner: int = 18) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = panel_name
	var sb := make_stylebox(bg, corner)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	panel.add_theme_stylebox_override("panel", sb)
	parent.add_child(panel)
	return panel

## autowrap must stay off by default: a word-wrapping Label reports a near-zero minimum width
## (since it could always wrap further), which collapses any container that sizes itself off that
## minimum (e.g. via set_anchors_and_offsets_preset in MINSIZE mode) down to a sliver a single
## character wide. Only pass true for labels sitting inside a container with its own fixed/floored
## width, where that collapse can't happen.
static func create_label(parent: Node, text: String, font_size: int = 22, color: Color = TEXT_COLOR, autowrap: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if autowrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

## bg_color picks the button's identity (defaults to the neutral blue); text is always white on
## these saturated fills. Also wires a little hover-grow / press-shrink so buttons feel tactile.
static func create_button(parent: Node, text: String, on_pressed: Callable, min_width: float = 120.0, bg_color: Color = BUTTON_BG) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(min_width, 48)
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", TEXT_ON_DARK_BUTTON)
	button.add_theme_color_override("font_hover_color", TEXT_ON_DARK_BUTTON)
	button.add_theme_color_override("font_pressed_color", TEXT_ON_DARK_BUTTON)
	button.add_theme_stylebox_override("normal", make_stylebox(bg_color, 10))
	button.add_theme_stylebox_override("hover", make_stylebox(bg_color.lightened(0.12), 10))
	button.add_theme_stylebox_override("pressed", make_stylebox(bg_color.darkened(0.15), 10))
	button.add_theme_stylebox_override("focus", make_stylebox(bg_color.lightened(0.12), 10))
	if on_pressed.is_valid():
		button.pressed.connect(on_pressed)

	button.resized.connect(func(): button.pivot_offset = button.size / 2.0)
	button.mouse_entered.connect(func(): _animate_scale(button, 1.06))
	button.mouse_exited.connect(func(): _animate_scale(button, 1.0))
	button.button_down.connect(func(): _animate_scale(button, 0.93))
	button.button_up.connect(func(): _animate_scale(button, 1.06 if button.is_hovered() else 1.0))

	parent.add_child(button)
	return button

static func create_row(parent: Node, row_name: String, spacing: int = 10) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.name = row_name
	row.add_theme_constant_override("separation", spacing)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(row)
	return row

static func create_line_edit(parent: Node, placeholder: String) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.custom_minimum_size = Vector2(0, 40)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.add_theme_font_size_override("font_size", 18)
	field.add_theme_color_override("font_color", TEXT_COLOR)
	field.add_theme_color_override("font_placeholder_color", MUTED_TEXT_COLOR)
	field.add_theme_color_override("font_selected_color", TEXT_COLOR)
	field.add_theme_color_override("selection_color", BUTTON_BG.lightened(0.4))
	var normal_sb := make_stylebox(Color(1.0, 1.0, 1.0, 0.9), 8)
	normal_sb.shadow_size = 0
	var focus_sb := make_stylebox(Color(1.0, 1.0, 1.0, 1.0), 8)
	focus_sb.shadow_size = 0
	focus_sb.border_width_left = 2
	focus_sb.border_width_right = 2
	focus_sb.border_width_top = 2
	focus_sb.border_width_bottom = 2
	focus_sb.border_color = BUTTON_BG
	field.add_theme_stylebox_override("normal", normal_sb)
	field.add_theme_stylebox_override("focus", focus_sb)
	parent.add_child(field)
	return field

static func create_check_button(parent: Node, text: String, default_value: bool, on_toggled: Callable) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.text = text
	toggle.button_pressed = default_value
	toggle.add_theme_font_size_override("font_size", 18)
	toggle.add_theme_color_override("font_color", TEXT_COLOR)
	toggle.add_theme_color_override("font_hover_color", TEXT_COLOR)
	if on_toggled.is_valid():
		toggle.toggled.connect(on_toggled)
	parent.add_child(toggle)
	return toggle

static func create_scroll_list(parent: Node, height: float) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, height)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var content := VBoxContainer.new()
	content.name = "Content"
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	scroll.add_child(content)

	return content

## Pops the control in with a quick scale+fade — used for every panel that appears mid-game
## (trivia, dice, event reveal, toast, winner) so the UI feels alive rather than just snapping on.
## Several of these panels share the same screen slot and get shown right as another one in that
## slot is being hidden (e.g. the trivia panel closing the instant the dice panel opens) — a short
## leading delay, with the control kept invisible until it elapses, keeps the two from ever
## double-rendering on top of each other during that handoff.
static func animate_show(control: Control) -> void:
	_kill_existing_tween(control)
	control.visible = false
	control.pivot_offset = control.size / 2.0
	control.modulate.a = 0.0
	control.scale = Vector2(0.85, 0.85)

	var tween := control.create_tween()
	control.set_meta("_anim_tween", tween)
	tween.tween_interval(0.1)
	tween.tween_callback(func(): control.visible = true)
	tween.set_parallel(true)
	tween.set_trans(Tween.TRANS_BACK)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "scale", Vector2.ONE, 0.32)
	tween.tween_property(control, "modulate:a", 1.0, 0.2)

## Fades the control out, then hides it and resets modulate/scale so the next animate_show starts clean.
static func animate_hide(control: Control) -> void:
	_kill_existing_tween(control)
	if not control.visible:
		return

	var tween := control.create_tween()
	control.set_meta("_anim_tween", tween)
	tween.tween_property(control, "modulate:a", 0.0, 0.1)
	tween.tween_callback(func():
		control.visible = false
		control.modulate = Color.WHITE
		control.scale = Vector2.ONE
	)

static func _animate_scale(control: Control, target_scale: float) -> void:
	_kill_existing_tween(control)
	var tween := control.create_tween()
	control.set_meta("_anim_tween", tween)
	tween.set_trans(Tween.TRANS_QUAD)
	tween.set_ease(Tween.EASE_OUT)
	tween.tween_property(control, "scale", Vector2.ONE * target_scale, 0.1)

static func _kill_existing_tween(control: Control) -> void:
	if control.has_meta("_anim_tween"):
		var existing: Tween = control.get_meta("_anim_tween")
		if existing != null and existing.is_valid():
			existing.kill()
