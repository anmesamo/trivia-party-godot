class_name BoardManager
extends RefCounted

## World-unit distance between adjacent tiles. BoardVisualizer builds its floor tiles on this
## same grid, so the two always line up without either side having to duplicate the other's number.
var tile_spacing: float = 4.0
## Random heading change per step, in degrees — the source of the path's curviness.
var max_turn_degrees_per_step: float = 16.0
## Heading is pulled back toward straight-ahead by this fraction each step, so the path meanders
## rather than drifting into an ever-tightening spiral.
var heading_centering_strength: float = 0.08
## Heading is clamped to +/- this many degrees from straight-ahead, so the path never turns back
## on itself and always makes net forward progress.
var max_heading_degrees: float = 70.0

## Good- and bad-event tiles each make up this fraction of the eligible (non-Start/Goal) tiles;
## whatever's left over is Normal — 25%/25% here means Normal ends up at roughly 50%, matching the
## intended 50/25/25 split, with Normal absorbing whatever rounding remainder there is so the three
## counts always sum to the eligible total exactly.
var event_tile_ratio_good: float = 0.25
var event_tile_ratio_bad: float = 0.25
## No run of consecutive event tiles (good or bad, combined) may exceed this length.
var max_consecutive_event_tiles: int = 2

var tiles: Array[Tile] = []

func goal_index() -> int:
	return tiles.size() - 1

func generate_board(step_count: int) -> void:
	var forwards: Array[Vector3] = []
	var positions := _generate_grid_positions(step_count, forwards)
	var types := _assign_tile_types(step_count)

	tiles.clear()
	tiles.resize(step_count + 1)

	for i in range(step_count + 1):
		tiles[i] = Tile.new(i, types[i], positions[i], forwards[i])

## Start and Goal are fixed; every other tile is Normal, Good-event, or Bad-event, in a 50/25/25
## split, placed without ever running more than max_consecutive_event_tiles event tiles (of either
## color) in a row.
func _assign_tile_types(step_count: int) -> Array[Enums.TileType]:
	var total_tiles := step_count + 1
	var types: Array[Enums.TileType] = []
	types.resize(total_tiles)
	types[0] = Enums.TileType.START
	for i in range(1, step_count):
		types[i] = Enums.TileType.NORMAL
	if step_count > 0:
		types[step_count] = Enums.TileType.GOAL

	if step_count <= 1:
		return types

	var eligible: Array[int] = []
	for i in range(1, step_count):
		eligible.append(i)

	var good_count := clampi(roundi(event_tile_ratio_good * eligible.size()), 0, eligible.size())
	var bad_count := clampi(roundi(event_tile_ratio_bad * eligible.size()), 0, eligible.size() - good_count)

	# event_tile_ratio_good/bad default to 0.25 each, so this targets ~50% event density — safely
	# under the ~66% theoretical max for "no run over 2 with at least 1 gap tile between runs", so
	# _place_event_tiles always has enough Normal tiles left to satisfy every required gap.
	var event_indices := _place_event_tiles(eligible, good_count + bad_count)
	event_indices.shuffle()

	for i in range(event_indices.size()):
		types[event_indices[i]] = Enums.TileType.GOOD_EVENT if i < good_count else Enums.TileType.BAD_EVENT

	return types

## Picks exactly target_count indices out of index_pool (ascending) to be event tiles, with no run
## longer than max_consecutive_event_tiles, by randomly sizing event runs (1..max_consecutive_event_tiles
## each) and then randomly distributing the leftover Normal tiles into the gaps between/around them —
## rather than deciding tile-by-tile, which can strand the last tile or two of budget unplaced once a
## forced skip (from the run cap) eats into the pool without reducing what's still owed.
func _place_event_tiles(index_pool: Array[int], target_count: int) -> Array[int]:
	if index_pool.is_empty() or target_count <= 0:
		return []
	target_count = mini(target_count, index_pool.size())

	var run_sizes: Array[int] = []
	var remaining := target_count
	while remaining > 0:
		var run := mini(remaining, max_consecutive_event_tiles)
		if run > 1:
			run = randi_range(1, run)
		run_sizes.append(run)
		remaining -= run

	var group_count := run_sizes.size()
	var gap_slots := group_count + 1
	var gaps: Array[int] = []
	gaps.resize(gap_slots)
	gaps.fill(0)
	for i in range(1, gap_slots - 1):
		gaps[i] = 1

	var normal_budget := index_pool.size() - target_count
	var min_required_gaps := group_count - 1
	var free_budget := maxi(normal_budget - min_required_gaps, 0)
	for i in range(free_budget):
		gaps[randi_range(0, gap_slots - 1)] += 1

	var placed: Array[int] = []
	var cursor := 0
	for g in range(group_count):
		cursor += gaps[g]
		for k in range(run_sizes[g]):
			placed.append(index_pool[cursor])
			cursor += 1

	return placed

func get_tile(index: int) -> Tile:
	index = clampi(index, 0, goal_index())
	return tiles[index]

## A smoothly winding path: each step's heading drifts randomly from the previous step's (bounded
## per-step, and pulled gently back toward straight-ahead) rather than alternating between fixed
## straight runs and sharp 90° turns — every tile sits exactly tile_spacing from the last, just in
## a continuously varying direction, so the route reads as a meandering road rather than a grid.
func _generate_grid_positions(step_count: int, out_forwards: Array[Vector3]) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	positions.resize(step_count + 1)
	out_forwards.resize(step_count + 1)

	var pos := Vector3.ZERO
	var heading_degrees := 0.0 # 0 = Vector3.FORWARD; positive turns toward +X (right)
	positions[0] = pos
	out_forwards[0] = Vector3.FORWARD

	for i in range(1, step_count + 1):
		heading_degrees += randf_range(-max_turn_degrees_per_step, max_turn_degrees_per_step)
		heading_degrees -= heading_degrees * heading_centering_strength
		heading_degrees = clampf(heading_degrees, -max_heading_degrees, max_heading_degrees)

		var rad := deg_to_rad(heading_degrees)
		var dir := Vector3(sin(rad), 0.0, -cos(rad))
		pos += dir * tile_spacing
		positions[i] = pos
		out_forwards[i] = dir

	return positions
