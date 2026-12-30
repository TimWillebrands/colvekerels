class_name Praat
extends RefCounted
## One text on its way out of a mouth: what the service "music" gives back
## from say(). It tells how far the talker is, for the words on a screen and
## the mouth of a figure. Nothing in it is ahead of what is heard.

## A syllable begins to sound; `row` has the fields that SlarpBabble names.
signal syllable(row: Dictionary)
## The orchestra may say something here.
signal gesture(row: Dictionary)
## It is said to the end, or was cut short. Comes once.
signal ended

## The text without its tags.
var text := ""
## How long it takes.
var seconds := 0.0

# babbel.gd fills these in and moves `at`.
var rows: Array[Dictionary] = []
var gestures: Array[Dictionary] = []
var voice: Stem
var moods: Array[StringName] = []
## Seconds of it that have been heard; below zero before the first.
var at := -1.0

var _row := -1       # the last syllable that has begun
var _gesture := 0
var _over := false


func is_playing() -> bool:
	return not _over


## Characters of `text` said so far.
func heard() -> int:
	if at >= seconds and seconds > 0.0:
		return text.length()
	if _row < 0:
		return 0
	var row := rows[_row]
	var into := clampf((at - float(row["at"])) / maxf(float(row["seconds"]), 0.001), 0.0, 1.0)
	return mini(ceili(lerpf(row["first"], row["last"], into)), text.length())


## How open the mouth is now, 0..1.
func mouth() -> float:
	if _over or _row < 0:
		return 0.0
	var row := rows[_row]
	var length := maxf(float(row["seconds"]), 0.001)
	var into := (at - float(row["at"])) / length
	if into >= 1.0:
		return 0.0
	var open := lerpf(row["open"], row["to_open"], into)
	return (0.25 + 0.75 * open) * sin(PI * clampf(into, 0.0, 1.0)) * lerpf(0.6, 1.0, row["loud"])


## The mood of the sentence it is in. &"" when there are no moods.
func mood() -> StringName:
	if rows.is_empty():
		return &""
	var index := int(rows[maxi(_row, 0)]["mood"])
	return moods[index] if index >= 0 and index < moods.size() else &""


func stem() -> StringName:
	return voice.id if voice != null else &""


## Moves on to a second of the text and tells what began on the way.
func hear(second: float) -> void:
	if _over:
		return
	at = second
	while _row + 1 < rows.size() and float(rows[_row + 1]["at"]) <= at:
		_row += 1
		syllable.emit(rows[_row])
		if _over:
			return
	while _gesture < gestures.size() and float(gestures[_gesture]["at"]) <= at:
		_gesture += 1
		gesture.emit(gestures[_gesture - 1])
		if _over:
			return
	if at >= seconds:
		finish()


func finish() -> void:
	if not _over:
		_over = true
		ended.emit()
