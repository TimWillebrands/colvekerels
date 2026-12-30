extends "res://core/module.gd"
## Tries the music room through its own buttons and sliders, on a small track
## made here from bare oscillators, with the real music module playing:
##
##   godot --headless --fixed-fps 60 --path . -- --solo --seed=1 \
##     --ruleset=muziekkamer --muziek-zonder-beeld \
##     --with=test:res://tests/muziekkamer_module.gd
##
## The music runs on the clock of the sound card, not on that of the game, so
## the test holds the game back to about the pace of the wall clock.
##
##   --muziekkamer-stil    the same room without anything to play on (leave
##                         out --muziek-zonder-beeld): it must say so, and
##                         the babble side must write along all the same
##   --muziekkamer-zonder  the room without the module muziek (another
##                         ruleset, with the room in --with)
##   --muziekkamer-shots=DIR (in a window, under xvfb-run): walks through the
##                         room and saves DIR/NN_name.png
##
## Prints MUZIEKKAMER PASS or MUZIEKKAMER FAIL: why, and exits 0 or 1.

const Dirigent = preload("res://modules/muziek/dirigent.gd")
const Naspeler = preload("res://modules/muziekkamer/naspeler.gd")
const Noteer = preload("res://modules/muziekkamer/noteer.gd")
const TRACK := &"kamerproef"
const FRAME_USEC := 16000
const EVENTS: Array[StringName] = [&"waves.phase", &"waves.lost", &"waves.cleared", &"mob.spawned",
		&"mob.died", &"mob.leaked", &"match.reset", &"progress.levelup", &"tower.built", &"treasury.picked"]

var _room: Node
var _music: Object
var _heard: Dictionary = {}   # event -> Array of what it carried
var _problems := PackedStringArray()
var _left := 0
var _leave: Callable
var _paced := true


func _module_setup() -> void:
	_room = get_parent().get_node_or_null(^"muziekkamer")
	var music := get_parent().get_node_or_null(^"muziek")
	if music != null:
		var tracks: Array[Stuk] = []
		tracks.assign(music.get(&"tracks"))
		tracks.append(_make_track())
		music.set(&"tracks", tracks)
	for event in EVENTS:
		_heard[event] = []
		ctx.bus.on(event, func(data: Dictionary) -> void: (_heard[event] as Array).append(data))
	_leave = ctx.on_leave
	ctx.on_leave = func() -> void: _left += 1


func _module_start() -> void:
	_music = ctx.service(&"music")
	if ctx.args.has("muziekkamer-shots"):
		_paced = false
		await _shots(str(ctx.args["muziekkamer-shots"]))
	elif ctx.args.has("muziekkamer-stil"):
		await _silent()
	elif ctx.args.has("muziekkamer-zonder"):
		await _without()
	else:
		await _play_room()
	_finish()


func _process(_delta: float) -> void:
	if _paced:
		OS.delay_usec(FRAME_USEC)


# --- the checks --------------------------------------------------------------

func _play_room() -> void:
	_check(_room != null, "no muziekkamer in the ruleset")
	_check(_music != null, "no service 'music'")
	if not _problems.is_empty():
		return
	var wrong := Dirigent.problems(_make_track())
	_check(wrong.is_empty(), "the test track is not sound: %s" % ", ".join(wrong))
	_check(_music.available(), "the music has nothing to play on; start with --muziek-zonder-beeld")
	if not _problems.is_empty():
		return
	await _frames(2)

	# The list, and Speel.
	var track_button := _button_with("Stukken", "Kamerproef")
	_check(track_button != null and track_button.tooltip_text == "Een proef.", "missing track tooltip")
	_check(not _now()["playing"], "something plays before Speel")
	_push(track_button, "Kamerproef")
	_press("Speel")
	_check(await _until(func() -> bool: return _now()["playing"] and int(_now()["bar_count"]) >= 3, 15.0),
			"no bars after Speel: %s" % [_now()])
	_check(_now()["track"] == TRACK, "another track plays: %s" % _now()["track"])
	await _frames(2)
	_check(_label("Bedrijf") == "Bedrijf 1 van 3: Zacht", "the act on the sheet is '%s'" % _label("Bedrijf"))
	_check(_label("Maat").ends_with("van 2"), "the bar on the sheet is '%s'" % _label("Maat"))

	# By hand.
	_check(_now()["manual"], "the room does not begin in hand mode")
	_slider("Voortgang").value = 0.9
	_slider("Druk").value = 0.7
	await _frames(2)
	_check(is_equal_approx(_now()["progress"], 0.9) and is_equal_approx(_now()["pressure"], 0.7),
			"the sliders moved nothing: %s, %s" % [_now()["progress"], _now()["pressure"]])
	_check(await _until(func() -> bool: return int(_now()["act"]) == 3, 15.0), "progress 0.9 does not bring act 3")
	_check(_label("DrukGetal") == "70%", "the sheet shows a pressure of %s" % _label("DrukGetal"))

	# The lull, by hand: the rest phrase with the part of the ebb, and back.
	_check(not _now()["resting"] and _part("Melodie")["on"], "the room begins in a lull by hand")
	_slider("Rust").value = 1.0
	_check(await _until(func() -> bool: return _now()["resting"], 10.0), "Rust at the top brings no lull")
	await _frames(2)
	_check(_now()["phrase"] == &"rust" and _part("Kalm")["on"] and not _part("Melodie")["on"],
			"the lull plays '%s' with %s" % [_now()["phrase"], _now()["parts"]])
	_check(_label("Bedrijf") == "Bedrijf 3 van 3: De rest · eb", "the act on the sheet in a lull is '%s'" % _label("Bedrijf"))
	_check(_label("RustGetal") == "100%", "the sheet shows a rest of %s" % _label("RustGetal"))
	_slider("Rust").value = 0.0
	_check(await _until(func() -> bool: return not _now()["resting"] and _part("Melodie")["on"], 10.0),
			"Rust at the bottom does not end the lull")

	# A part, by its button.
	var part := _button_with("Partijlijst", "Bas")
	_check(part != null, "no button for the part Bas")
	if part != null:
		part.pressed.emit()
		_check(_part("Bas")["muted"], "pressing a part does not silence it")
		await _frames(2)
		_check(part.get(&"silenced"), "the button does not show that its part is silent")
		part.pressed.emit()
		_check(not _part("Bas")["muted"], "pressing it again does not bring it back")

	# The instruments: nothing to read back but that it runs.
	_check(_node("Instrumentlijst").get_child_count() == 2, "the instruments are not listed")
	_press_in("Instrumentlijst", "Fluit")
	_node("Klavier").call(&"press", 67)

	# The events, one each, and walking through a match with them.
	_press("Volgen")
	_check(not _now()["manual"], "Volg de wedstrijd leaves the hand mode on")
	_check(not _slider("Druk").editable, "the sliders can be moved while they show the match")
	_forget()
	_press("Vloed")
	_press("Lek")
	_press("Niveau")
	_press("Geslagen")
	_press("Eb")
	for event: StringName in [&"mob.leaked", &"progress.levelup", &"waves.cleared"]:
		_check((_heard[event] as Array).size() == 1, "%s was heard %d times" % [event, (_heard[event] as Array).size()])
	_check(_phases() == ["vloed 1", "eb 2"], "the phases sent by hand are %s" % [_phases()])
	await _frames(2)
	_check(float(_now()["inputs"]["kick"]) > 0.0, "the leak did not reach the music")
	_check(_now()["inputs"]["wave"] == 2 and float(_now()["progress"]) > 0.1, "the ebb of wave 2 did not move the music")
	# The ebb is a lull, what is built in it is heard, and the flood ends it.
	_check(await _until(func() -> bool: return _now()["resting"], 10.0), "the ebb brought no lull")
	_check(not _slider("Rust").editable and _slider("Rust").value > 0.99, "the Rust slider does not show the ebb")
	_press("Toren")
	_press("Barnsteen")
	_check((_heard[&"tower.built"] as Array).size() == 1 and (_heard[&"treasury.picked"] as Array).size() == 1,
			"the tower and the amber were not told of")
	_press("Vloed")
	_check(await _until(func() -> bool: return not _now()["resting"], 10.0), "the flood did not end the lull")

	_check_spelling()
	await _check_score()
	await _check_matches()
	await _check_drum()
	await _check_babble()
	await _check_singing()

	# The way back.
	_press("Terug")
	_check(_left == 1, "Terug does not leave")
	var esc := InputEventAction.new()
	esc.action = &"ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await _frames(3)
	_check(_left == 2, "Esc does not leave")


## How notes are written down, against what a theory book says.
func _check_spelling() -> void:
	for made: Array in [["G", "majeur", 1], ["F", "majeur", -1], ["D", "dorisch", 0], ["E", "harmonisch", 1],
			["D", "frygisch_dominant", -2], ["A", "mineur", 0]]:
		var fifths := Noteer.signature(made[0], made[1])
		_check(fifths == made[2], "%s %s gets %d signs, not %d" % [made[0], made[1], fifths, made[2]])
	# [midi, fifths, key, step from C0, sign]
	for made: Array in [[60, 0, 0, 28, 0], [59, 0, 0, 27, 0], [66, 1, 7, 31, 1], [70, -1, 5, 34, -1],
			[61, -1, 2, 28, 1], [63, 1, 4, 29, 1], [65, 1, 7, 31, 0], [71, -1, 5, 34, 0]]:
		var spelled := Noteer.spell(made[0], made[1], made[2])
		_check(spelled == Vector2i(made[3], made[4]), "note %d with %d signs is written as %s" % [made[0], made[1], spelled])
	# [beats, head, flags, dot, in three]
	for made: Array in [[4.0, 0, 0, false, false], [3.0, 1, 0, true, false], [2.0, 1, 0, false, false], [1.0, 2, 0, false, false],
			[0.75, 2, 1, true, false], [0.5, 2, 1, false, false], [0.25, 2, 2, false, false], [1.0 / 3.0, 2, 1, false, true]]:
		var shape := Noteer.shape(made[0])
		_check([shape["head"], shape["flags"], shape["dot"]] == made.slice(1, 4) and Noteer.in_three(made[0]) == made[4],
				"%s beats are written as %s" % [made[0], shape])
	for made: Array in [[[0, 8], 0], [[-9, 4], 0], [[18, 20], 1], [[-15, -12], -1]]:
		_check(Noteer.octaves_off(made[0], -9, 13) == made[1], "steps %s are moved %d octaves" % [made[0], Noteer.octaves_off(made[0], -9, 13)])


## The score: every bar engraved from the notes that were written.
func _check_score() -> void:
	var sheet := _node("Partituur")
	_press("Hand")
	_press("Stop")
	(_node("NaarPartituur") as Button).button_pressed = true
	await _frames(2)
	_check((sheet as Control).is_visible_in_tree(), "the button Partituur does not open the score")
	_check(sheet.get(&"heard") < 0.0, "the score says that something sounds in the silence")
	sheet.emit_signal(&"pressed")
	_check(await _until(func() -> bool: return int(_now()["bar_count"]) >= 3, 15.0), "a click on the silent score plays nothing")
	await _frames(3)
	var bars: Array = sheet.get(&"_bars")
	_check(bars.size() >= 2, "%d bars stand in the score" % bars.size())
	if not bars.is_empty():
		var newest: Object = bars[-1]
		_check(not (newest.get(&"notes") as Array).is_empty(), "the bar in the score is empty")
		_check(newest.get(&"index") == int(_now()["bar_count"]) - 1, "the score is at another bar than the music")
		_check(absf(float(sheet.get(&"heard")) - float(newest.get(&"index"))) < 1.5, "the quill is at %s in bar %s" % [sheet.get(&"heard"), newest.get(&"index")])
		for i in range(1, bars.size()):
			_check(bars[i].index == bars[i - 1].index + 1, "bars are missing from the score")
			_check(is_equal_approx(bars[i].position.x, bars[i - 1].position.x + bars[i - 1].wide()), "the bars of the score do not join")
	# Esc folds the score up first, and does not leave.
	var left := _left
	var esc := InputEventAction.new()
	esc.action = &"ui_cancel"
	esc.pressed = true
	Input.parse_input_event(esc)
	await _frames(3)
	_check(_left == left and not (sheet as Control).is_visible_in_tree(), "Esc does not close the score")
	_press("Stop")


func _check_matches() -> void:
	# What each match in the room says, played at one go on a bus of its own.
	for wedstrijd: Schijnwedstrijd in _room.get(&"matches"):
		_check_told(wedstrijd)

	# One of them through the room, shortened, up to the act it changes.
	_forget()
	var short := (_room.get(&"matches") as Array)[1] as Schijnwedstrijd
	var seconds := short.seconds
	short.seconds = 60.0
	_press("Hand")
	_press("Vaart4")
	_press_in("Wedstrijden", short.label)
	_check(not _now()["manual"], "a match runs while the hand has the sliders")
	_check((_heard[&"match.reset"] as Array).size() >= 1, "a match does not begin with match.reset")
	_check(_now()["playing"] and int(_now()["act"]) == 1, "a match does not start the music in act 1")
	_check(_now()["resting"] or int(_now()["bar_count"]) == 0, "a match does not begin in the lull before its first wave")
	var most := [0]
	var clock := [-1.0]
	_check(await _until(func() -> bool:
		most[0] = maxi(most[0], int(_now()["inputs"]["alive"]))
		clock[0] = maxf(clock[0], float(_now()["inputs"]["flood_in"]))
		return int(_now()["act"]) >= 2, 25.0), "the act never changed during a match")
	_check(most[0] > 0, "no spirits reached the music")
	_check(clock[0] > 0.0 and clock[0] < 1.0, "the clock of an ebb at four times the speed stood at %.2f s" % clock[0])
	_check(await _until(func() -> bool: return float(_now()["inputs"]["lost_share"]) > 0.2, 25.0), "no cheese was lost")
	_check(float(_now()["pressure"]) > 0.05, "the pressure did not follow the match")
	_check(await _until(func() -> bool: return _now()["inputs"]["phase"] == &"gewonnen", 25.0), "the match was not won")
	# After the ending the music plays on, in the lull of the first act.
	_check(await _until(func() -> bool: return _now()["lingering"], 20.0), "the music did not play on after the match")
	await _frames(2)
	_check(_now()["playing"] and _now()["phrase"] == &"rust" and int(_now()["act"]) == 1, "after the match plays: %s" % [_now()])
	_check(_label("Bedrijf") == "Na de wedstrijd: Zacht", "the sheet after the match says '%s'" % _label("Bedrijf"))
	_check(int(_now()["inputs"]["alive"]) == 0, "%d spirits are left after a win" % _now()["inputs"]["alive"])
	_press_in("Wedstrijden", short.label)
	await _frames(30)
	_press("Afbreken")
	_check(_now()["inputs"]["phase"] == &"wacht", "a match that is broken off leaves its phase behind")
	_check(_now()["playing"], "breaking off a match stops the music")
	_press("Stop")
	_check(not _now()["playing"], "Stop does not stop")
	short.seconds = seconds


## A drum of a real track is tried at the note it was made at, with the keys
## laid round that note: a kick is not heard two octaves up.
func _check_drum() -> void:
	var real := ""
	for track: Dictionary in _music.track_list():
		if track["id"] != TRACK:
			real = str(track["title"])
			break
	if real == "":
		return
	_press_in("Stukken", real)
	_press("Speel")
	_check(await _until(func() -> bool: return _now()["playing"] and _node("Instrumentlijst").get_child_count() > 2, 15.0),
			"the instruments of '%s' are not listed" % real)
	var keys := _node("Klavier")
	for instrument: Dictionary in _music.instruments():
		var note := int(instrument["note"])
		if note >= 48:
			continue
		_press_in("Instrumentlijst", str(instrument["label"]))
		var first := int(keys.get(&"first_note"))
		_check(first <= note and note <= first + 12 * int(keys.get(&"octaves")),
				"'%s' is at home on note %d, the keys run from %d" % [instrument["label"], note, first])
		break
	_press("Stop")
	_press_in("Stukken", "Kamerproef")


func _check_singing() -> void:
	var piece := _button_with("Stukken", "De IJzeren Ring")
	_push(piece, "De IJzeren Ring")
	if piece == null:
		return
	_press("Hand")
	_slider("Voortgang").value = 0.9
	_slider("Druk").value = 0.95
	_slider("Rust").value = 0.0
	await _frames(2)
	_press("Speel")
	var sings := await _until(func() -> bool: return _label("Bericht").contains("Everything"), 6.0)
	_check(sings and _now()["act"] == 3, "the Ring has no opening voice in act 3")
	_check(not _label("Bericht").contains("{"), "the lyrics show a mood tag")
	_press_in("Partijlijst", "Voorzang")
	await _frames(3)
	_check(_label("Bericht") == "", "muting the lead left its lyrics on screen")
	_press_in("Partijlijst", "Voorzang")
	_check(await _until(func() -> bool: return _label("Bericht") != "", 5.0), "the lead did not return")
	var spoken: Praat = _music.say("Wie heeft er aan mijn kolf gezeten?", &"ratelaar")
	_press("Stop")
	await _frames(3)
	_check(_label("Bericht") == "" and not _now()["playing"], "Stop left a singer behind")
	_check(spoken.is_playing(), "stopping the music interrupted a speaker")
	_music.hush(spoken)


## Compare the same vowels across voices and moods, including a pluck after an s.
func _check_auditions() -> void:
	var sample := _choice(_in_babble("Regels"), "Klankproef")
	_push(sample, "Klankproef")
	if sample == null:
		return
	var text := "Aa, ie, oe. Sa, sie, soe."
	_check(await _until(func() -> bool: return not _babble().is_talking(), 10.0), "Klankproef did not finish")
	_check(_written() == text, "Klankproef wrote '%s'" % _written())
	for list: String in ["Stemmen", "Gemoederen"]:
		var choices: Array = _music.stems() if list == "Stemmen" else _music.moods()
		var field := &"heading" if list == "Stemmen" else &"remark"
		for choice: Dictionary in choices:
			var label: String = choice["label"]
			var button := _choice(_in_babble(list), label)
			var before := _lines().size()
			_push(button, label)
			if button == null:
				continue
			var shown := await _until(func() -> bool:
				return _lines().size() > before and _lines()[before].get(field) == label, 3.0)
			_check(shown and button.button_pressed, "No preview for %s" % label)
	_check((_in_babble("Tekst") as TextEdit).text == text, "Choosing a voice or mood changed the text")
	_push(_in_babble("Zwijg") as Button, "Zwijg")


func _check_babble() -> void:
	var was_left := _left
	_turn("NaarBabbel", true)
	_check(_babble().visible and not (_node("Kolommen") as Control).visible, "Babbel does not turn the sheet")
	_check((_in_babble("Tekst") as Control).has_focus(), "the text has no focus when the side opens")
	_check((_in_babble("Tekst") as Control).find_valid_focus_neighbor(SIDE_BOTTOM) == _in_babble("Zeg"), "down from the text is not Zeg")
	for button: String in ["Zeg", "Zwijg"]:
		_check(_in_babble("Regels").is_ancestor_of((_in_babble(button) as Control).find_valid_focus_neighbor(SIDE_BOTTOM)), "down from %s are not the ready texts" % button)

	# Typing goes into the text, and nowhere else.
	var field := _in_babble("Tekst") as TextEdit
	field.select_all()
	for letter in "Dag Jan, waar is de bal?":
		await _key(OS.find_keycode_from_string(letter.to_upper()), letter)
	_check(field.text == "Dag Jan, waar is de bal?", "typed '%s'" % field.text)
	_check(_babble().visible and not _now()["playing"], "a typed letter worked the room")

	# Ctrl+Enter says it: it comes on, gets further, and ends.
	await _key(KEY_ENTER, "", true)
	_check(field.text == "Dag Jan, waar is de bal?", "Ctrl+Enter typed something: '%s'" % field.text)
	_check(_babble().call(&"is_talking"), "Ctrl+Enter says nothing")
	_check(await _until(func() -> bool: return _written().length() >= 5, 10.0), "nothing is written while it talks")
	var early := _written()
	_check(field.text.begins_with(early) and early != field.text, "halfway the sheet reads '%s'" % early)
	_check(await _until(func() -> bool: return not _babble().call(&"is_talking"), 20.0), "the utterance does not end")
	_check(_written() == field.text, "at the end the sheet reads '%s'" % _written())

	# Hush breaks it off, and leaves what was written.
	var lines_before := _lines().size()
	_push(_in_babble("Zeg") as Button, "Zeg")
	_check(await _until(func() -> bool: return _lines().size() > lines_before, 10.0), "a second utterance begins no line of its own")
	await _seconds(0.3)
	_push(_in_babble("Zwijg") as Button, "Zwijg")
	_check(not _babble().call(&"is_talking"), "Zwijg does not hush")
	var hushed := _written()
	await _seconds(0.6)
	_check(_written() == hushed and hushed.length() < 2 * field.text.length(), "after Zwijg the pen goes on: '%s'" % _written())

	# Nothing to say.
	_type("  ")
	_push(_in_babble("Zeg") as Button, "Zeg")
	_check(not _babble().call(&"is_talking"), "two spaces are said")
	_check((_in_babble("Hint") as Label).text == _babble().get(&"nothing_text"), "the sheet does not say that there is nothing to say")

	# Two voices, by turns, each on a line of its own; a track goes on under it, and changes.
	_push(_in_babble("Samen") as Button, "Samen")
	_type("Ja?\n\nNee!\nToch.")
	var from := _lines().size()
	_push(_in_babble("Zeg") as Button, "Zeg")
	_push(_in_babble("Eronder").get_child(1) as Button, "the first track")
	_check(await _until(func() -> bool: return _now()["playing"], 15.0), "the track under it does not play")
	_push(_in_babble("Eronder").get_child(2) as Button, "the second track")
	_check(_babble().call(&"is_talking"), "another track breaks off the talk")
	_check(await _until(func() -> bool: return not _babble().call(&"is_talking"), 30.0), "the dialogue does not end")
	await _seconds(1.5)
	var paper := (_in_babble("Papier") as Control).get_global_rect()
	_check(_lines().size() > 4 and (_lines()[-1] as Control).get_global_rect().end.y <= paper.end.y + 1.0,
			"the last line is out of sight: %s below %s" % [(_lines()[-1] as Control).get_global_rect(), paper])
	var voices := _lines().slice(from).map(func(line: Node) -> String: return str(line.get(&"heading")))
	_check(voices.size() == 3 and voices[0] == voices[2] and voices[0] != voices[1], "the turns are of %s" % [voices])
	var second: String = str(_music.track_list()[1]["id"])
	_check(str(_now()["track"]) == second, "under it plays '%s'" % _now()["track"])
	_check(_button_with("Stukken", str(_music.track_list()[1]["title"])).button_pressed, "the front does not know which track plays")
	_push(_in_babble("Eronder").get_child(0) as Button, "Stilte")
	_check(not _now()["playing"], "Stilte does not stop the music")

	# A very long text keeps the sheet within bounds.
	_push(_in_babble("Alleen") as Button, "Alleen")
	_type("Een heel lang verhaal over het veen, de kerels en de bal. ".repeat(60))
	_push(_in_babble("Zeg") as Button, "Zeg")
	await _seconds(1.0)
	_check(_babble().call(&"is_talking"), "a long text is not said")

	# To the score and back: nobody talks on behind the sheet. Then Esc, from the text.
	_turn("NaarPartituur", true)
	_check(not _babble().visible and not _babble().call(&"is_talking"), "the talk goes on behind the score")
	_check((_node("Kolommen") as Control).visible and not (_node("NaarBabbel") as Button).button_pressed, "two sides are up at once")
	_turn("NaarBabbel", true)
	_check(_babble().visible and not (_node("NaarPartituur") as Button).button_pressed, "Babbel does not come up from the score")
	await _check_auditions()
	await _key(KEY_ESCAPE)
	_check(not _babble().visible and (_node("Kolommen") as Control).visible, "Esc does not turn the sheet back")
	_check((_node("Links") as Control).visible and not (_node("Muziekpapier") as Control).visible, "the front is not whole after Esc")
	_check(_left == was_left, "Esc from the babble side leaves the room")


func _babble() -> Control:
	return _node("Babbelblad") as Control


func _in_babble(unique: String) -> Node:
	return _babble().get_node("%" + unique)


func _turn(button: String, on: bool) -> void:
	(_node(button) as Button).button_pressed = on


func _type(text: String) -> void:
	(_in_babble("Tekst") as TextEdit).text = text


func _lines() -> Array:
	return _in_babble("Geschreven").get_children()


## What the pen wrote since the last heading.
func _written() -> String:
	var out := ""
	for line: Node in _lines():
		if line.get(&"heading") != "":
			out = ""
		out += str(line.call(&"text"))
	return out


func _key(code: Key, letter := "", ctrl := false) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = letter.unicode_at(0) if letter != "" else 0
		event.ctrl_pressed = ctrl
		event.pressed = down
		Input.parse_input_event(event)
		await _frames(1)


func _check_told(wedstrijd: Schijnwedstrijd) -> void:
	var bus := Naspeler.Bus.new()
	var told := {"out": 0, "leaked": 0, "left": wedstrijd.lives, "cleared": 0, "phases": []}
	bus.on(&"mob.spawned", func(_data: Dictionary) -> void: told["out"] += 1)
	bus.on(&"mob.died", func(_data: Dictionary) -> void: told["out"] -= 1)
	bus.on(&"mob.leaked", func(_data: Dictionary) -> void:
		told["out"] -= 1
		told["leaked"] += 1)
	bus.on(&"waves.lost", func(data: Dictionary) -> void: told["left"] = data["left"])
	bus.on(&"waves.cleared", func(_data: Dictionary) -> void: told["cleared"] += 1)
	bus.on(&"waves.phase", func(data: Dictionary) -> void: (told["phases"] as Array).append(str(data["phase"])))
	var player := Naspeler.new(bus)
	player.start(wedstrijd)
	var worst := 0
	while player.is_running():
		player.advance(0.1)
		if player.is_running() and told["out"] != wedstrijd.spirits_at(player.place()):
			worst += 1
	var phases: Array = told["phases"]
	var where := "match '%s': " % wedstrijd.label
	_check(worst == 0, where + "%d moments with another number of spirits than its curve" % worst)
	_check(told["out"] == 0, where + "%d spirits left at the end" % told["out"])
	_check(phases.size() == wedstrijd.waves * 2 + 2 and phases[0] == "wacht" and phases[1] == "eb" and phases[2] == "vloed",
			where + "its phases are %s" % ", ".join(phases))
	_check(phases[-1] == ("gewonnen" if wedstrijd.won else "verloren"), where + "it ends in %s" % phases[-1])
	_check(told["cleared"] == wedstrijd.waves - (0 if wedstrijd.won else 1), where + "%d waves cleared" % told["cleared"])
	_check((int(told["left"]) > 0) == wedstrijd.won, where + "%d lives left" % told["left"])


func _silent() -> void:
	await _frames(3)
	_check(not _music.available(), "there is music; leave out --muziek-zonder-beeld")
	_check(_label("Bericht") == _room.get(&"no_sound_text"), "the sheet says '%s'" % _label("Bericht"))
	_check((_node("Speel") as Button).disabled, "Speel can be pressed without music")
	# Without sound the pen writes all the same.
	_turn("NaarBabbel", true)
	_check(not (_in_babble("Muziekvak") as Control).visible, "the babble side offers tracks that cannot play")
	_type("Dag kerels, is er bier?")
	_push(_in_babble("Zeg") as Button, "Zeg")
	_check(_babble().call(&"is_talking"), "Zeg says nothing without sound")
	_check(await _until(func() -> bool: return not _babble().call(&"is_talking"), 20.0), "without sound the utterance does not end")
	_check(_written() == "Dag kerels, is er bier?", "without sound the sheet reads '%s'" % _written())
	await _check_auditions()
	_turn("NaarBabbel", false)
	_press("Terug")
	_check(_left == 1, "Terug does not leave")


## No module muziek at all: nothing to turn to, and the way back works.
func _without() -> void:
	await _frames(3)
	_check(_music == null, "there is a service 'music'")
	_check(_label("Bericht") == _room.get(&"no_module_text"), "the sheet says '%s'" % _label("Bericht"))
	_check((_node("NaarBabbel") as Button).disabled, "Babbel can be pressed without the module muziek")
	_check((_node("NaarPartituur") as Button).disabled, "Partituur can be pressed without the module muziek")
	_press("Terug")
	_check(_left == 1, "Terug does not leave")


# --- pictures ----------------------------------------------------------------

func _shots(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	await _seconds(0.5)
	await _shot(dir, "01_leeg")
	_press_in("Stukken", "Kamerproef")
	_press("Speel")
	_slider("Voortgang").value = 0.45
	_slider("Druk").value = 0.6
	await _seconds(7.0)
	_button_with("Partijlijst", "Bas").pressed.emit()
	await _seconds(0.3)
	await _shot(dir, "02_met_de_hand")
	(_room.get(&"matches") as Array)[1].seconds = 60.0
	_press("Vaart4")
	_press_in("Wedstrijden", (_room.get(&"matches") as Array)[1].label)
	await _seconds(9.0)
	await _shot(dir, "03_wedstrijd")
	_press("Vaart1")
	(_node("Klavier") as Control).grab_focus()
	_node("Klavier").call(&"press", 63)
	await _seconds(0.1)
	await _shot(dir, "04_klavier")
	_press("Hand")
	_press("Speel")
	_slider("Rust").value = 1.0
	await _seconds(3.0)
	await _shot(dir, "05_eb")
	(_node("NaarPartituur") as Button).button_pressed = true
	_slider("Rust").value = 0.0
	_slider("Voortgang").value = 0.9
	await _seconds(6.0)
	await _shot(dir, "06_partituur")


func _shot(dir: String, name_of_it: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [dir, name_of_it])


# --- helpers -----------------------------------------------------------------

func _now() -> Dictionary:
	return _music.state()


func _node(unique: String) -> Node:
	return _room.get_node("%" + unique)


func _label(unique: String) -> String:
	return (_node(unique) as Label).text


func _slider(unique: String) -> Slider:
	return _node(unique) as Slider


## What a click does: nothing on a button that is disabled.
func _press(unique: String) -> void:
	_push(_node(unique) as Button, unique)


func _press_in(list: String, text: String) -> void:
	_push(_button_with(list, text), text)


func _push(button: Button, what: String) -> void:
	if button == null or button.disabled:
		_check(false, "there is no button '%s' to press" % what)
		return
	if button.toggle_mode:
		button.button_pressed = true
	button.pressed.emit()


func _button_with(list: String, text: String) -> Button:
	return _choice(_node(list), text)


func _choice(list: Node, text: String) -> Button:
	for button: Node in list.get_children():
		if (button as Button).text == text:
			return button
	return null


func _part(label: String) -> Dictionary:
	for part: Dictionary in _now()["parts"]:
		if part["label"] == label:
			return part
	return {}


func _phases() -> Array:
	return (_heard[&"waves.phase"] as Array).map(func(data: Dictionary) -> String: return "%s %d" % [data["phase"], data["wave"]])


func _forget() -> void:
	for event: StringName in _heard:
		(_heard[event] as Array).clear()


func _check(holds: bool, otherwise: String) -> void:
	if not holds:
		_problems.append(otherwise)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _seconds(count: float) -> void:
	var until := Time.get_ticks_msec() + int(count * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame


## Waits for it on the wall clock. False when it did not come in time.
func _until(holds: Callable, seconds: float) -> bool:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while not holds.call():
		if Time.get_ticks_msec() > until:
			return false
		await get_tree().process_frame
	return true


func _finish() -> void:
	print("MUZIEKKAMER PASS" if _problems.is_empty() else "MUZIEKKAMER FAIL: " + "; ".join(_problems))
	if _music != null:
		_music.stop()
	await _frames(3)
	get_tree().quit(0 if _problems.is_empty() else 1)


func _make_track() -> Stuk:
	var stuk := Stuk.new()
	stuk.id = TRACK
	stuk.title = "Kamerproef"
	stuk.note = "Een proef."
	for made: Array in [[&"bas", "Bas", 0.33, 0.45], [&"fluit", "Fluit", 0.0, 0.4]]:
		var klank := Klank.new()
		klank.id = made[0]
		klank.label = made[1]
		klank.osc_mix = 1.0
		klank.osc_shape = made[2]
		klank.gain = made[3]
		stuk.instruments.append(klank)
	for made: Array in [["Zacht", "C", "majeur"], ["Harig", "A", "mineur"], ["De rest", "D", "frygisch_dominant"]]:
		var zin := Zin.new()
		zin.id = &"a"
		zin.bars = 2
		zin.chords = "I | V7" if made[2] == "majeur" else "i | V7"
		zin.lines = {&"melodie": "1 3 5 3 | 2 4 5 7-"}
		var act := Bedrijf.new()
		act.label = made[0]
		act.key = made[1]
		act.scale = made[2]
		act.tempo = 180.0
		act.phrases = [zin]
		var rust := Zin.new()
		rust.id = &"rust"
		rust.bars = 2
		rust.chords = "I | IV" if made[2] == "majeur" else "i | iv"
		rust.lines = {&"kalm": "1 _ 3 _ | 4 _ _ _"}
		act.rest_phrases = [rust]
		stuk.acts.append(act)
	var slot := Zin.new()
	slot.id = &"slot"
	slot.bars = 1
	slot.chords = "I"
	slot.lines = {&"melodie": "8 5 1 _"}
	stuk.ending_won = slot
	for made: Array in [["Melodie", &"fluit", &"melodie", 4, 0.0], ["Bas", &"bas", &"", 2, 0.0], ["Drukte", &"fluit", &"", 5, 0.5]]:
		var part := Partij.new()
		part.label = made[0]
		part.instrument = made[1]
		part.line = made[2]
		if part.line == &"":
			part.kind = Partij.Soort.AKKOORD
			part.patterns = ["1 ~ 3 ~"]
		part.octave = made[3]
		part.from = made[4]
		part.tide = Partij.Tij.VLOED
		stuk.parts.append(part)
	var calm := Partij.new()
	calm.label = "Kalm"
	calm.instrument = &"fluit"
	calm.line = &"kalm"
	calm.tide = Partij.Tij.EB
	stuk.parts.append(calm)
	return stuk
