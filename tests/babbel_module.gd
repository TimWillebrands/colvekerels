extends "res://core/module.gd"
## Tries the talking orchestra: the service say(), hush(), stems() and moods(),
## the Praat it gives, and the pieces that use it. Without sound it runs on the
## game's clock; with --muziek-zonder-beeld on the engine's, and then it also
## holds the music against itself: the same bars with and without a talker.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn \
##     --with=muziek:res://modules/muziek/muziek.tscn \
##     --with=test:res://tests/babbel_module.gd
##
## Prints BABBEL PASS or BABBEL FAIL: why, and exits 0 or 1.

const Babbel = preload("res://modules/muziek/babbel.gd")
const Dirigent = preload("res://modules/muziek/dirigent.gd")
const Mond = preload("res://modules/muziek/mond.gd")

const LINE := "Dit wordt genotuleerd. Wie heeft het vat geopend? {boos}Schande!"
const SHOWN := "Dit wordt genotuleerd. Wie heeft het vat geopend? Schande!"

var _problems: Array[String] = []
var _music: Node
var _babbel: Babbel


## An arena with one talker in it.
class ArenaStandIn extends RefCounted:
	var pieces: Array = []

	func markers(group: StringName) -> Array:
		return pieces.filter(func(piece: Node) -> bool: return is_instance_valid(piece) and piece.is_in_group(group))


func _module_start() -> void:
	_music = ctx.service(&"music")
	_babbel = _music.get_node(^"Babbel")
	_voices()
	_articulation()
	await _to_the_end()
	await _cut_short()
	await _freed()
	await _chained()
	await _together()
	_the_same()
	await _pieces()
	if _music.available():
		await _beside_the_music()
	await _teardown()
	print("BABBEL PASS" if _problems.is_empty() else "BABBEL FAIL: " + "; ".join(_problems))
	get_tree().quit(0 if _problems.is_empty() else 1)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_problems.append(what)


## Lets the talk go on until `done`, at most so many seconds.
func _while(running: Callable, seconds := 20.0) -> bool:
	var frames := int(seconds * 60.0)
	while running.call():
		frames -= 1
		if frames < 0:
			return false
		await get_tree().process_frame
	return true


func _voices() -> void:
	_check(_music.stems().size() >= 8, "only %d voices" % _music.stems().size())
	_check(_music.moods().size() >= 8, "only %d moods" % _music.moods().size())
	_check(_music.moods()[0]["id"] == &"gewoon", "the first mood is not the usual one")
	_check(_babbel.problems().is_empty(), "; ".join(_babbel.problems()))
	for list: Array in [_babbel.stems, _babbel.moods]:
		for one: Resource in list:
			_check(one.label != "" and one.note != "", "'%s' has no label or note" % one.id)
			_check((Prater.VOICES if one is Stem else Prater.MOODS).split(",").has(one.id), "a Prater does not suggest '%s'" % one.id)
	for stem in _babbel.stems:
		var praat: Praat = _music.say("Aa.", stem.id)
		_check(praat.stem() == stem.id and praat.rows.size() > 0, "the voice '%s' says nothing" % stem.id)
	for gemoed in _babbel.moods:
		var praat: Praat = _music.say("Aa.", &"vat", {"mood": gemoed.id})
		_check(praat.mood() == gemoed.id, "asked for %s, got %s" % [gemoed.id, praat.mood()])
		for steek in gemoed.gestures:
			var where := "%s, %s" % [gemoed.id, steek.id]
			_check(not Dirigent.lay(steek, 0, 0, [0, 2, 3, 5, 7, 9, 10], {"root": 0, "tones": [0, 3, 7], "bass": 0}).is_empty(), where + ": no note in it")
	_music.hush()
	# What the words of the real moods make of a sentence.
	for told: Array in [["Hahaha!", &"blij"], ["Hihi, dat was goed.", &"blij"], ["Ga weg!", &"boos"], ["NEE!", &"boos"],
			["Brand!", &"bang"], ["Helaas.", &"droef"], ["Hè hè, dat zit erop.", &"gewoon"], ["OK.", &"gewoon"],
			["Zes nekkers slapen midden op de weg.", &"gewoon"], ["De bal zet in brand: 5% schade.", &"gewoon"],
			["Ik heb genoeg kaas.", &"gewoon"], ["Houd de linkermuisknop vast.", &"gewoon"],
			["Dat is niet leuk.", &"gewoon"], ["Ik ben niet boos.", &"gewoon"]]:
		var praat: Praat = _music.say(told[0], &"vat")
		_check(praat.mood() == told[1], "'%s' is %s, not %s" % [told[0], praat.mood(), told[1]])
	var marked: Praat = _music.say("\uFEFFHallo vat", &"vat")
	_check(int(marked.rows[-1]["last"]) == marked.text.length(), "a byte order mark shifts the letters")
	_music.hush()
	_mistakes()
	for empty: String in ["", "   ", "{boos}"]:
		var nothing: Praat = _music.say(empty)
		_check(nothing != null and not nothing.is_playing(), "'%s' is being said" % empty)


## A slip in the lists of the inspector is told, and spoils nothing else.
func _mistakes() -> void:
	var whole := _babbel.moods
	var before: Praat = _music.say("Aa.", &"vat", {"mood": &"boos", "seed": 1})
	var nameless := Gemoed.new()
	var astray := Gemoed.new()
	astray.id = &"astray"
	var steek := Steek.new()
	steek.id = &"stlt"
	steek.instrument = &"celo"
	astray.gestures = [steek]
	_babbel.moods = [whole[0], null, nameless] as Array[Gemoed] + whole.slice(1) + ([astray] as Array[Gemoed])
	var after: Praat = _music.say("Aa.", &"vat", {"mood": &"boos", "seed": 1})
	_check(after.mood() == &"boos" and after.seconds == before.seconds, "an empty mood in the list shifts those after it")
	_check(_music.say("{boos}Aa.", &"vat").mood() == &"boos", "an empty mood in the list shifts the tags")
	var told := "\n".join(_babbel.problems())
	for part: String in ["mood 2 of the list is empty", "mood 3 of the list has no id", "'stlt'", "'celo'"]:
		_check(told.contains(part), "nobody tells of %s: %s" % [part, told])
	_babbel.moods = whole
	_music.hush()


## Capture the sounds and settings sent to the mixer, even without audio.
class Score extends "res://modules/muziek/orkest.gd":
	var parts: Dictionary[StringName, Klank] = {}
	var given: Dictionary[StringName, AudioStreamWAV] = {}
	var held: Dictionary[StringName, float] = {}
	var strikes: Array[StringName] = []
	var overlap := false

	func hire(guest: StringName, klank: Klank) -> bool:
		parts[guest] = klank.duplicate()
		return true

	func dismiss(guest: StringName) -> void:
		parts.erase(guest)
		held.erase(guest)

	func set_guest(guest: StringName, property: StringName, value: Variant) -> void:
		parts[guest].set(property, value)

	func give_guest(guest: StringName, sound: AudioStreamWAV) -> void:
		overlap = overlap or held.has(guest)
		given[guest] = sound

	func note_on(id: StringName, midi: float, _velocity: float, _late := 0.0) -> void:
		overlap = overlap or held.has(id)
		held[id] = midi
		strikes.append(id)

	func note_off(id: StringName, midi: float) -> void:
		if held.get(id) == midi:
			held.erase(id)


## Steps a mouth through [from, to) as the clock does, and waits for its worker.
func _speak(mouth: Mond, from: float, to: float) -> void:
	var at := from
	while at < to:
		for regel in mouth._at_work:
			WorkerThreadPool.wait_for_task_completion(regel.task)
		mouth._at_work.clear()
		mouth.step(at)
		at += Dirigent.Orkest.TALK_STEP


func _articulation() -> void:
	var score := Score.new()
	var mouth := Mond.new(score, "test")
	var line: Praat = _music.say("Sa.", &"notulist")
	_music.hush()
	line.voice = line.voice.duplicate()
	line.voice.knock = 0.0
	mouth.take(line, _babbel.moods, -0.2)
	_speak(mouth, -0.3, -0.21)
	_check(score.strikes.is_empty(), "it sounds before its line begins")
	_speak(mouth, -0.2, 0.05)
	_check(score.strikes.size() == 1 and score.held.size() == 1, "one voice makes %d sounds" % score.strikes.size())
	var sound: AudioStreamWAV = score.given.values()[0]
	_check(sound.data.size() > 2 * sound.mix_rate * 0.2, "a sound of %d bytes" % sound.data.size())
	# The s hisses before the vowel, and the vowel begins on its moment.
	var rate := sound.mix_rate
	var hiss := _loudness(sound, int(0.10 * rate), int(0.19 * rate))
	var vowel := _loudness(sound, int(0.22 * rate), int(0.30 * rate))
	_check(hiss > 0.001 and vowel > hiss, "an s of %.4f and a vowel of %.4f" % [hiss, vowel])
	# A new line lets the old one sound until it has something of its own.
	var next: Praat = _music.say("Aa.", &"notulist")
	_music.hush()
	next.voice = line.voice
	mouth.take(next, _babbel.moods, 0.0)
	_check(score.held.size() == 1, "a next line cuts the last one off")
	_speak(mouth, 0.0, 0.1)
	_check(not score.overlap and score.held.size() == 1 and score.strikes.size() == 2, "expected only the new line")
	# A crowd stands left and right.
	next.voice = line.voice.duplicate()
	next.voice.crowd = 3
	mouth.take(next, _babbel.moods, 0.0)
	_speak(mouth, 0.0, 0.1)
	var sides := score.held.keys().map(func(id: StringName) -> float: return score.parts[id].pan)
	_check(sides == [-1.0, 1.0], "a crowd stands at %s" % [sides])
	# Who is left to die away is heard again after that.
	_speak(mouth, 0.1, 5.0)
	mouth.leave()
	for again in 3:
		mouth.take(next, _babbel.moods, 0.0)
		_speak(mouth, 0.0, 5.0)
	_check(not score.overlap, "a note was struck that was still held")
	mouth.take(next, _babbel.moods, 0.0)
	_speak(mouth, 0.0, 0.1)
	mouth.stop()
	_check(not score.overlap and score.held.values().size() <= 2, "stop left a sound playing: %s" % [score.held])
	line.voice.knock = 1.0
	mouth.take(line, _babbel.moods, 0.0)
	_speak(mouth, 0.0, 0.1)
	_check(score.strikes.any(func(id: StringName) -> bool: return id.contains("hand")), "no drum strikes along with an s")
	mouth.close()
	_check(score.parts.is_empty(), "close left instruments in the orchestra")
	score.free()


func _loudness(sound: AudioStreamWAV, from: int, to: int) -> float:
	var total := 0.0
	for i in range(from, to):
		var x := sound.data.decode_s16(2 * i) / 32768.0
		total += x * x
	return sqrt(total / (to - from))


## A text comes out whole, letter after letter, with a mouth that moves.
func _to_the_end() -> void:
	var praat: Praat = _music.say(LINE, &"vat")
	_check(praat.text == SHOWN, "shown: " + praat.text)
	_check(praat.is_playing() and praat.heard() == 0, "it has been heard before it sounds")
	var seen := {"syllables": 0, "ended": 0, "back": false, "mouth": 0.0, "last": 0, "moods": {}, "gestures": 0}
	praat.syllable.connect(func(row: Dictionary) -> void:
		seen["syllables"] += 1
		seen["moods"][praat.mood()] = true
		_check(row["at"] <= praat.at, "a syllable is told before it is heard"))
	praat.gesture.connect(func(_row: Dictionary) -> void: seen["gestures"] += 1)
	praat.ended.connect(func() -> void: seen["ended"] += 1)
	var going := func() -> bool:
		seen["back"] = seen["back"] or praat.heard() < seen["last"]
		seen["last"] = praat.heard()
		seen["mouth"] = maxf(seen["mouth"], praat.mouth())
		return praat.is_playing()
	_check(await _while(going), "it does not end")
	_check(praat.heard() == SHOWN.length(), "heard %d of %d" % [praat.heard(), SHOWN.length()])
	_check(not seen["back"], "heard() goes back")
	_check(seen["syllables"] == praat.rows.size() and praat.rows.size() > 8, "%d of %d syllables told" % [seen["syllables"], praat.rows.size()])
	_check(seen["gestures"] == praat.gestures.size() and praat.gestures.size() >= 3, "%d of %d gestures told" % [seen["gestures"], praat.gestures.size()])
	_check(seen["ended"] == 1, "ended %d times" % seen["ended"])
	_check(seen["mouth"] > 0.4 and praat.mouth() == 0.0, "the mouth: %.2f, then %.2f" % [seen["mouth"], praat.mouth()])
	_check(seen["moods"].has(&"boos"), "the tag did not make it angry: %s" % [seen["moods"].keys()])


func _cut_short() -> void:
	var first: Praat = _music.say(LINE, &"vat")
	await _while(func() -> bool: return first.heard() < 5)
	var second: Praat = _music.say("Nee.", &"vat")
	_check(not first.is_playing() and second.is_playing(), "a talker does not cut itself short")
	_check(first.heard() < SHOWN.length(), "what was cut short is heard whole")
	_music.hush(second)
	_check(not second.is_playing(), "hush() of one does nothing")
	var others: Array = [_music.say(LINE, &"vat"), _music.say(LINE, &"foet")]
	_check(others.all(func(praat: Praat) -> bool: return praat.is_playing()), "two voices cut each other short")
	_music.hush()
	_check(not others.any(func(praat: Praat) -> bool: return praat.is_playing()), "hush() leaves somebody talking")
	# Whoever listens may say the next thing at once.
	var chain := {"next": null}
	var one: Praat = _music.say("Ja.", &"vat")
	one.ended.connect(func() -> void: chain["next"] = _music.say("En nee.", &"vat"))
	await _while(func() -> bool: return one.is_playing())
	_check(chain["next"] != null and chain["next"].is_playing(), "nothing can be said when a text ends")
	_music.hush()


func _freed() -> void:
	var talker := Node3D.new()
	add_child(talker)
	var praat: Praat = _music.say(LINE, &"foet", {"from": talker})
	var other := Node3D.new()
	add_child(other)
	var beside: Praat = _music.say(LINE, &"foet", {"from": other})
	_check(praat.is_playing(), "the same voice from two nodes is one talker")
	await _while(func() -> bool: return praat.heard() < 5)
	talker.free()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(not praat.is_playing(), "a freed talker talks on")
	_check(beside.is_playing(), "it took another with it")
	other.free()
	await get_tree().process_frame
	await get_tree().process_frame
	var gone := Node3D.new()
	var late := {"from": gone}
	gone.free()
	var nobody: Praat = _music.say(LINE, &"foet", late)
	_check(nobody != null and not nobody.is_playing(), "who is freed begins to talk")


## Who says a next line as soon as the last has ended, is cut short by a new
## one all the same: one talker, one text.
func _chained() -> void:
	var next: Array[Praat] = []
	var first: Praat = _music.say(LINE, &"vat")
	first.ended.connect(func() -> void: next.append(_music.say("En nog iets.", &"vat")))
	var mine: Praat = _music.say("Nu ik.", &"vat")
	_check(next.size() == 1 and not first.is_playing(), "the line before did not end")
	_check(mine.is_playing() and not next[0].is_playing(), "one talker says two texts")
	_check(_babbel._beurten.size() == 1, "%d turns for one talker" % _babbel._beurten.size())
	_music.hush()
	await get_tree().process_frame


## More talkers than may sound: all their words come, two are heard.
func _together() -> void:
	var camera := Camera3D.new()
	add_child(camera)
	camera.make_current()
	var praten: Array[Praat] = []
	var spots: Array[Node3D] = []
	for metres: float in [3.0, 12.0, 6.0, 500.0]:
		var spot := Node3D.new()
		add_child(spot)
		spot.global_position = camera.global_position + Vector3(0.0, 0.0, -metres)
		spots.append(spot)
		praten.append(_music.say("Daar gaat het bier.", &"vat", {"from": spot}))
	if _music.available():
		var heard: Array = _babbel._beurten.map(func(beurt: Babbel.Beurt) -> bool: return beurt.mond != null)
		_check(heard == [true, false, true, false], "heard at 3, 12, 6 and 500 metres: %s" % [heard])
	_check(await _while(func() -> bool: return praten.any(func(praat: Praat) -> bool: return praat.is_playing())), "four talkers do not end")
	for praat in praten:
		_check(praat.heard() == praat.text.length(), "a talker nobody hears loses its words")
	for spot in spots:
		spot.free()
	camera.free()


## Two peers with the same text, voice and seed make the same of it, and
## another seed makes something else.
func _the_same() -> void:
	_music.stop()
	var rows: Array = []
	for options: Dictionary in [{"seed": 7}, {"seed": 7}, {"seed": 8}]:
		rows.append(_music.say(LINE, &"buurvrouw", options).rows)
	_check(rows[0] == rows[1], "the same seed gives other rows")
	_check(rows[0] != rows[2], "another seed gives the same rows")
	_music.hush()


func _pieces() -> void:
	var prater := Prater.new()
	prater.lines = PackedStringArray(["Wie daar? Een kerel klopt eerst, dan pas komt hij binnen.", "Weer een."])
	prater.rest_seconds = 0.2
	add_child(prater)
	prater.speak()   # before anybody came by: the line stands there whole
	_check(prater.remark() != "" and prater.said() == prater.remark(), "without music a piece shows no words")
	prater.speak("{boos}Weg jij! {}Of *toch* niet, {hoor}. 2 * 3 * 4")
	_check(prater.remark() == "Weg jij! Of toch niet, {hoor}. 2 * 3 * 4", "without music it shows '%s'" % prater.remark())
	prater.hush()
	prater._next = 0
	var arena := ArenaStandIn.new()
	arena.pieces = [prater]
	var real := ctx.service(&"arena")
	ctx.provide(&"arena", arena)
	_check(await _while(func() -> bool: return prater._music == null, 2.0), "nobody came by the piece")
	ctx.provide(&"arena", real)
	prater.hush()
	prater._next = 0
	prater._rested = 0.0
	prater._met = false
	var here: Array[Vector3] = [prater.global_position + Vector3(2.0, 0.0, 0.0)]
	var away: Array[Vector3] = [prater.global_position + Vector3(50.0, 0.0, 0.0)]
	prater.heed(_music, away)
	_check(not prater.is_talking(), "it talks to nobody")
	prater.heed(_music, here)
	_check(prater.is_talking() and prater.remark().begins_with("Wie daar?"), "it does not greet who comes near")
	await _while(func() -> bool: return prater.said().length() < 6)
	_check(prater.said().length() < prater.remark().length(), "its words are there before it says them")
	_check(await _while(func() -> bool: return prater.is_talking()), "it does not stop")
	_check(prater.said() == prater.remark() and prater.remark() != "", "its last words are missing")
	prater.heed(_music, here)
	_check(not prater.is_talking(), "it greets who was there already")
	_check(await _while(func() -> bool: return prater.remark() != ""), "its words stay")
	prater.rest_seconds = 1.0   # its rest is longer than its words stay
	prater.linger_seconds = 0.2
	prater.speak("Klaar.")
	await _while(func() -> bool: return prater.said() == "")
	_check(prater._label.visible, "its words do not show")
	await _while(func() -> bool: return prater.is_processing())
	_check(not prater._label.visible, "its words hang there after its rest")
	prater.free()

	var barrel := Praatvat.new()
	add_child(barrel)
	barrel._prater.heed(_music, [] as Array[Vector3])
	barrel.strike()
	_check(barrel.remark() == barrel.remarks[0], "the barrel says '%s'" % barrel.remark())
	var widest := {"y": 0.0}
	await _while(func() -> bool:
		widest["y"] = maxf(widest["y"], barrel._visual().scale.y if barrel._buck == null or not barrel._buck.is_running() else 0.0)
		return barrel._prater.is_talking())
	_check(widest["y"] > 1.02, "its belly does not move with its mouth: %.3f" % widest["y"])
	barrel.strike()
	remove_child(barrel)   # a level that goes, in the middle of a word
	barrel.free()
	await get_tree().process_frame


# --- with sound --------------------------------------------------------------

## The same track from the start, twice, once with two people talking through
## it: the same notes, at the same place in every bar.
func _beside_the_music() -> void:
	_music.hush()
	await _while(func() -> bool: return _music._orkest.is_talking())
	_music.set_manual(true)
	_music.set_progress(0.4)
	_music.set_pressure(0.6)
	_music.set_rest(0.0)
	var takes: Array = []
	for talking: bool in [false, true]:
		var bars: Array = []
		var on_bar := func(now: Dictionary) -> void:
			bars.append([now["phrase"], now["bar"], now["tempo"], _music.score().duplicate(true), _music._dirigent._tick])
		_music.bar_started.connect(on_bar)
		_music.set_score(true)
		_music.play(&"springtij")
		var praat: Praat = null
		var beside: Praat = null
		var lowest := {"way": 1.0}
		await _while(func() -> bool:
			if talking and (praat == null or not praat.is_playing()):
				praat = _music.say(LINE, &"vat")
				beside = _music.say(LINE, &"buurvrouw")
			lowest["way"] = minf(lowest["way"], _music._orkest._way)
			return bars.size() < 5, 30.0)
		_music.bar_started.disconnect(on_bar)
		takes.append(bars.slice(0, 5))
		_check((lowest["way"] < 0.7) == talking, "talking %s: the music at %.2f of its level" % [talking, lowest["way"]])
	_check(takes[0].size() == 5 and takes[0] == takes[1], "talk changes the music")
	_check(takes[0].any(func(bar: Array) -> bool: return not bar[3].is_empty()), "there were no notes to compare")
	# The gesture on the last word does not wait for the rest after another.
	_babbel._rounds.clear()
	var short: Praat = _music.say("Nu ga ik.", &"vat", {"mood": &"droef"})
	_babbel._gesture_from = INF
	await _while(short.is_playing)
	_check(_babbel._rounds.has("droef/stelt"), "the orchestra does not answer the end of a text: %s" % [_babbel._rounds.keys()])
	_music.hush()
	_check(await _while(func() -> bool: return _music._orkest.is_talking(), 10.0), "the clock of speech runs on after the last word")
	_check(is_equal_approx(_music._orkest._way, 1.0), "the music does not come back: %.2f" % _music._orkest._way)
	_check(_music.state()["playing"], "the music stopped with the talker")
	# A note of nobody: every instrument of the talkers is silent.
	for guest: StringName in _music._orkest._guests:
		var voice: Node = _music._orkest._guests[guest]
		for half in range(24 * 2, 100 * 2):
			if voice.call(&"is_note_on", (half * 0.5 - 60.0) / 12.0):
				_problems.append("%s hangs on a note" % guest)
				break
	_music.set_manual(false)


## The match ends in the middle of a sentence.
func _teardown() -> void:
	var piece := Prater.new()
	add_child(piece)
	piece.heed(_music, [] as Array[Vector3])
	piece.speak(LINE)
	var praat: Praat = _music.say(LINE, &"vat")
	var after: Array[Praat] = []
	praat.ended.connect(func() -> void: after.append(_music.say("En nog iets.", &"vat")))
	await get_tree().process_frame
	_music._module_teardown()
	_check(after.size() == 1 and not after[0].is_playing(), "a next line outlives the match")
	_check(not praat.is_playing() and not piece.is_talking(), "somebody talks on after the match")
	var late: Praat = _music.say(LINE, &"vat")
	_check(late != null and not late.is_playing(), "somebody begins after the match")
	_music._module_teardown()   # the match itself does it again, on the way out
	piece.speak("Nog iets.")
	await get_tree().process_frame
	piece.free()
