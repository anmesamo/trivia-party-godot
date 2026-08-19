class_name EventManager
extends Node

## Used whenever a swap-type event has no valid target to swap with (e.g. no one ahead, already in
## the lead, or — for Stumble — already in last place) — the fallback is always a plain, guaranteed
## move of this many steps in the direction the event's polarity implies (forward for good, back for bad).
const SWAP_FALLBACK_MAGNITUDE := 2

var _good_events: Array[GameEventDefinition] = [
	GameEventDefinition.new("Second Wind", true, Enums.EventEffectType.EXTRA_TURN, 0),
	GameEventDefinition.new("Bonus Sprint", true, Enums.EventEffectType.MOVE_FORWARD, 4),
	GameEventDefinition.new("Quick Hop", true, Enums.EventEffectType.MOVE_FORWARD, 2),
	GameEventDefinition.new("Shortcut", true, Enums.EventEffectType.SWAP_WITH_NEAREST_AHEAD, SWAP_FALLBACK_MAGNITUDE),
	GameEventDefinition.new("Catch Up", true, Enums.EventEffectType.MOVE_TO_LEADER, SWAP_FALLBACK_MAGNITUDE),
]

var _bad_events: Array[GameEventDefinition] = [
	GameEventDefinition.new("Stubbed Toe", false, Enums.EventEffectType.MOVE_BACKWARD, 2),
	GameEventDefinition.new("Wrong Turn", false, Enums.EventEffectType.MOVE_BACKWARD, 4),
	GameEventDefinition.new("Tripped!", false, Enums.EventEffectType.SKIP_NEXT_TURN, 0),
	GameEventDefinition.new("Stumble", false, Enums.EventEffectType.SWAP_WITH_FURTHEST_BEHIND, SWAP_FALLBACK_MAGNITUDE),
	GameEventDefinition.new("Rushed!", false, Enums.EventEffectType.TIME_LIMIT_NEXT_QUESTION, 10),
]

## Chooses which event a landed-on tile will trigger, without applying it — lets the UI show the
## player what's about to happen (title + concrete effect) before they confirm it. The tile's own
## color already told them whether this will be good or bad, so the pool to draw from is fixed by
## that color, not random across both.
func choose_random_event(is_good: bool) -> GameEventDefinition:
	var pool := _good_events if is_good else _bad_events
	return pool[randi() % pool.size()]

func get_preview_text(evt: GameEventDefinition) -> String:
	match evt.effect_type:
		Enums.EventEffectType.MOVE_FORWARD:
			return "Move forward %d tiles!" % evt.magnitude
		Enums.EventEffectType.MOVE_BACKWARD:
			return "Move backward %d tiles!" % evt.magnitude
		Enums.EventEffectType.SKIP_NEXT_TURN:
			return "Skip your next turn!"
		Enums.EventEffectType.EXTRA_TURN:
			return "Roll again!"
		Enums.EventEffectType.SWAP_WITH_NEAREST_AHEAD:
			return "Trade places with whoever's just ahead of you! (or move forward %d if no one is)" % evt.magnitude
		Enums.EventEffectType.SWAP_WITH_FURTHEST_BEHIND:
			return "Swap places with whoever's in last! (or move back %d if you're already in last)" % evt.magnitude
		Enums.EventEffectType.MOVE_TO_LEADER:
			return "Catch up to the leader! (or move forward %d if you're already in the lead)" % evt.magnitude
		Enums.EventEffectType.TIME_LIMIT_NEXT_QUESTION:
			return "Your next question will be timed — only %d seconds to answer!" % evt.magnitude
		_:
			return ""

func apply_event(evt: GameEventDefinition, player: PlayerData, all_players: Array[PlayerData], goal_index: int) -> EventResult:
	var summary := _apply(evt, player, all_players, goal_index)
	var result := EventResult.new()
	result.event = evt
	result.summary = summary
	return result

func _apply(evt: GameEventDefinition, player: PlayerData, all_players: Array[PlayerData], goal_index: int) -> String:
	match evt.effect_type:
		Enums.EventEffectType.MOVE_FORWARD:
			player.current_tile_index = mini(goal_index, player.current_tile_index + evt.magnitude)
			return "%s moved forward %d steps." % [player.player_name, evt.magnitude]

		Enums.EventEffectType.MOVE_BACKWARD:
			player.current_tile_index = maxi(0, player.current_tile_index - evt.magnitude)
			return "%s moved back %d steps." % [player.player_name, evt.magnitude]

		Enums.EventEffectType.SKIP_NEXT_TURN:
			player.skip_next_turn = true
			return "%s will skip their next turn." % player.player_name

		Enums.EventEffectType.EXTRA_TURN:
			return "%s gets to roll again!" % player.player_name

		Enums.EventEffectType.SWAP_WITH_NEAREST_AHEAD:
			var nearest := _find_nearest_ahead(player, all_players)
			if nearest != null:
				return _swap_with(player, nearest, "trades places with")
			player.current_tile_index = mini(goal_index, player.current_tile_index + evt.magnitude)
			return "%s has no one ahead to trade with — moved forward %d steps instead." % [player.player_name, evt.magnitude]

		Enums.EventEffectType.SWAP_WITH_FURTHEST_BEHIND:
			var worst := _find_furthest_behind(player, all_players)
			# _find_furthest_behind only ever looks at OTHER players, so if this player is already
			# in (or tied for) last place, "worst" is actually at or ahead of them — swapping with
			# that player would move this player FORWARD, which is backwards for a bad event. Only
			# swap when it's a genuine step down; otherwise fall back to a guaranteed move back.
			if worst != null and worst.current_tile_index < player.current_tile_index:
				return _swap_with(player, worst, "falls back to")
			player.current_tile_index = maxi(0, player.current_tile_index - evt.magnitude)
			return "%s is already in last place — moved back %d steps instead." % [player.player_name, evt.magnitude]

		Enums.EventEffectType.MOVE_TO_LEADER:
			var leader_index := _find_leader_tile_index(player, all_players)
			if leader_index > player.current_tile_index:
				player.current_tile_index = mini(goal_index, leader_index)
				return "%s catches up to the leader." % player.player_name
			player.current_tile_index = mini(goal_index, player.current_tile_index + evt.magnitude)
			return "%s is already in the lead — moved forward %d steps instead." % [player.player_name, evt.magnitude]

		Enums.EventEffectType.TIME_LIMIT_NEXT_QUESTION:
			player.pending_question_time_limit = float(evt.magnitude)
			return "%s will have only %d seconds to answer their next question!" % [player.player_name, evt.magnitude]

		_:
			return ""

func _swap_with(player: PlayerData, other: PlayerData, verb: String) -> String:
	if other == null or other.id == player.id:
		return "%s stays put — no one to swap with." % player.player_name

	var temp := player.current_tile_index
	player.current_tile_index = other.current_tile_index
	other.current_tile_index = temp
	return "%s %s %s's position." % [player.player_name, verb, other.player_name]

## The player immediately ahead — the smallest current_tile_index that's still greater than this
## player's own — not necessarily the overall leader.
func _find_nearest_ahead(player: PlayerData, all_players: Array[PlayerData]) -> PlayerData:
	var best: PlayerData = null
	for other in all_players:
		if other.id == player.id:
			continue
		if other.current_tile_index <= player.current_tile_index:
			continue
		if best == null or other.current_tile_index < best.current_tile_index:
			best = other
	return best

func _find_furthest_behind(player: PlayerData, all_players: Array[PlayerData]) -> PlayerData:
	var worst: PlayerData = null
	for other in all_players:
		if other.id == player.id:
			continue
		if worst == null or other.current_tile_index < worst.current_tile_index:
			worst = other
	return worst

## The current tile_index of whoever is furthest ahead among the OTHER players (-1 if there are
## none), used to tell whether this player already leads outright.
func _find_leader_tile_index(player: PlayerData, all_players: Array[PlayerData]) -> int:
	var max_index := -1
	for other in all_players:
		if other.id == player.id:
			continue
		max_index = maxi(max_index, other.current_tile_index)
	return max_index
