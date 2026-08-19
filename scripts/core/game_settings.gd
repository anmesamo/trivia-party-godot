class_name GameSettings
extends RefCounted

var player_count: int = 4
var board_length: int = 70
var dice_mode: Enums.DiceMode = Enums.DiceMode.VIRTUAL
var player_names: Array[String] = []

## Player IDs in the order friends want to go (e.g. entered after a physical dice-off).
## Null or a mismatched length falls back to sequential order.
var manual_turn_order = null
