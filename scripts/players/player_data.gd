class_name PlayerData
extends RefCounted

var id: int
var player_name: String
var avatar_color_index: int
var current_tile_index: int = 0
var skip_next_turn: bool = false
## Set by the "Rushed!" bad event — >0 means this player's next trivia question is answerable
## within only this many seconds. Consumed (reset to 0) the moment that next question is presented.
var pending_question_time_limit: float = 0.0

func _init(p_id: int, p_name: String, p_avatar_color_index: int) -> void:
	id = p_id
	player_name = p_name
	avatar_color_index = p_avatar_color_index
