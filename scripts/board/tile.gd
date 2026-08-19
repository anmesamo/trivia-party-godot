class_name Tile
extends RefCounted

var index: int
var type: Enums.TileType
var world_position: Vector3
var forward: Vector3

func _init(p_index: int, p_type: Enums.TileType, p_world_position: Vector3, p_forward: Vector3) -> void:
	index = p_index
	type = p_type
	world_position = p_world_position
	forward = p_forward
