class_name CsvTriviaLoader
extends RefCounted

## Expected columns: question,correct,incorrect1,incorrect2,incorrect3
## The correct answer is always column 2 — TriviaManager shuffles display order per-deal, so the
## file itself doesn't need to hide which option is correct.
static func load_from_file(path: String) -> Array[TriviaQuestion]:
	if not FileAccess.file_exists(path):
		return []

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return []

	var questions: Array[TriviaQuestion] = []
	var row_number := 0
	var fields := file.get_csv_line() # row 0 is the header

	while not file.eof_reached():
		row_number += 1
		fields = file.get_csv_line()

		if fields.size() == 1 and fields[0].is_empty():
			continue

		if fields.size() < 5:
			push_warning("Skipping malformed trivia CSV row %d: expected 5 columns, got %d." % [row_number + 1, fields.size()])
			continue

		var answers: Array[String] = [fields[1], fields[2], fields[3], fields[4]]
		questions.append(TriviaQuestion.new(fields[0], answers, 0))

	return questions

static func fallback_questions() -> Array[TriviaQuestion]:
	return [
		TriviaQuestion.new("What is the capital of France?", ["Paris", "Rome", "Berlin", "Madrid"], 0),
		TriviaQuestion.new("Which planet is known as the Red Planet?", ["Venus", "Jupiter", "Mars", "Saturn"], 2),
		TriviaQuestion.new("What is the largest ocean on Earth?", ["Atlantic", "Indian", "Arctic", "Pacific"], 3),
	]
