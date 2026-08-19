class_name TriviaQuestion
extends RefCounted

var text: String
var answers: Array[String]
var correct_answer_index: int

func _init(p_text: String, p_answers: Array[String], p_correct_answer_index: int) -> void:
	text = p_text
	answers = p_answers
	correct_answer_index = p_correct_answer_index
