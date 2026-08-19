class_name DiceController
extends Node

var mode: Enums.DiceMode = Enums.DiceMode.VIRTUAL

signal dice_resolved(value: int)

## Fired the instant a virtual roll's value is decided, before it's applied to the game. If
## something is listening (e.g. a tumble animation) it's responsible for calling confirm_roll
## once it's done; otherwise the roll resolves immediately.
signal virtual_roll_started(value: int)

var _roll_in_progress: bool = false

func roll_virtual() -> void:
	if mode != Enums.DiceMode.VIRTUAL or _roll_in_progress:
		return

	var value := randi_range(1, 6)

	if virtual_roll_started.get_connections().size() > 0:
		_roll_in_progress = true
		virtual_roll_started.emit(value)
	else:
		dice_resolved.emit(value)

func confirm_roll(value: int) -> void:
	_roll_in_progress = false
	dice_resolved.emit(value)

func submit_manual_value(value: int) -> bool:
	if mode != Enums.DiceMode.MANUAL:
		push_warning("submit_manual_value called while DiceController is in Virtual mode.")
		return false

	if value < 1 or value > 6:
		return false

	dice_resolved.emit(value)
	return true
