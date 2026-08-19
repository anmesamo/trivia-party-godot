class_name TriviaManager
extends Node

@export var csv_path: String = "res://data/trivia_questions.csv"

var _questions: Array[TriviaQuestion] = []

## Indices not yet drawn this cycle — a "shuffled bag" so no question repeats until every question
## has been asked once, at which point the bag refills and cycling starts over.
var _remaining_indices: Array[int] = []

func load_questions() -> void:
	_questions = CsvTriviaLoader.load_from_file(csv_path)

	if _questions.is_empty():
		push_warning("No trivia questions loaded from '%s'. Falling back to the built-in sample set." % csv_path)
		_questions = CsvTriviaLoader.fallback_questions()

	_refill_pool()

func get_random_question() -> TriviaQuestion:
	if _remaining_indices.is_empty():
		_refill_pool()

	var pool_index := randi() % _remaining_indices.size()
	var question_index := _remaining_indices[pool_index]
	_remaining_indices.remove_at(pool_index)
	return _shuffle_answers(_questions[question_index])

func check_answer(question: TriviaQuestion, answer_index: int) -> bool:
	return answer_index == question.correct_answer_index

func _refill_pool() -> void:
	_remaining_indices.clear()
	for i in range(_questions.size()):
		_remaining_indices.append(i)

## Returns a fresh copy with answers in a new random order each time a question is dealt out, so
## the correct answer isn't always in the same position. The loaded question list itself is left
## untouched — only the copy handed to the caller is shuffled.
static func _shuffle_answers(original: TriviaQuestion) -> TriviaQuestion:
	var shuffled := original.answers.duplicate()
	var correct_index := original.correct_answer_index

	for i in range(shuffled.size() - 1, 0, -1):
		var j := randi() % (i + 1)
		var temp = shuffled[i]
		shuffled[i] = shuffled[j]
		shuffled[j] = temp

		if correct_index == i:
			correct_index = j
		elif correct_index == j:
			correct_index = i

	return TriviaQuestion.new(original.text, shuffled, correct_index)
