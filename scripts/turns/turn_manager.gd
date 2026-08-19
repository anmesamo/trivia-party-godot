class_name TurnManager
extends RefCounted

var _turn_order: Array[PlayerData] = []
var _current_index: int = 0

func current_player() -> PlayerData:
	return _turn_order[_current_index] if _turn_order.size() > 0 else null

func turn_order() -> Array[PlayerData]:
	return _turn_order

## manual_order holds player IDs in the order friends agreed on (e.g. from a physical dice-off
## before the game starts). Pass an empty array (or a mismatched length) to keep sequential order.
func set_turn_order(players: Array[PlayerData], manual_order: Array = []) -> void:
	_turn_order.clear()

	if manual_order.size() == players.size():
		for player_id in manual_order:
			_turn_order.append(players.filter(func(p): return p.id == player_id)[0])
	else:
		_turn_order.append_array(players)

	_current_index = 0

func advance() -> PlayerData:
	if _turn_order.is_empty():
		return null

	for i in range(_turn_order.size()):
		_current_index = (_current_index + 1) % _turn_order.size()

		if current_player().skip_next_turn:
			current_player().skip_next_turn = false
			continue

		break

	return current_player()
