class_name GameEventDefinition
extends RefCounted

var title: String
var is_good_event: bool
var effect_type: Enums.EventEffectType
var magnitude: int

func _init(p_title: String, p_is_good_event: bool, p_effect_type: Enums.EventEffectType, p_magnitude: int) -> void:
	title = p_title
	is_good_event = p_is_good_event
	effect_type = p_effect_type
	magnitude = p_magnitude
