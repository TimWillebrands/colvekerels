extends Node
## The orchestra talks: a text becomes syllables in the core (SlarpBabble,
## slarp/babbel/), and this node says them on the instruments through
## orkest.gd, in the key and on the beat of the music, with a gesture of the
## orchestra behind the ends of sentences. It is a part of the module "muziek",
## whose service offers it: say(), hush(), stems() and moods() in muziek.gd.
##
## The same text, voice and seed give the same babble, so every peer says it
## for itself and nothing crosses the network. Only the pull to the beat may
## differ a little, as much as the music of two peers does.
##
## As many talkers sound at once as `at_once` says. One more takes the voice
## of the farthest of them, or of the oldest when they are as far: whoever
## loses its voice goes on in silence, so its words still come. A talker that
## says something new cuts itself short. A talker is the node it speaks from,
## or without one its voice.
##
## Without sound everything runs on a silent clock (stil_orkest.gd).
##
## The pieces of a level in the group "prater" (bouwdoos/prater.gd) are told
## here, a few times a second, whom to talk through and where everybody is:
## heed(music, places).

const Dirigent = preload("res://modules/muziek/dirigent.gd")
const Harmonie = preload("res://modules/muziek/harmonie.gd")
const Mond = preload("res://modules/muziek/mond.gd")
const Orkest = preload("res://modules/muziek/orkest.gd")
const Patroon = preload("res://modules/muziek/patroon.gd")
const StilOrkest = preload("res://modules/muziek/stil_orkest.gd")

const PRATER_GROUP := &"prater"
## Seconds between two rounds past those pieces.
const LOOK_SECONDS := 0.2
## Where the orchestra may answer, by the numbers of SlarpBabble.
const KINDS: Array[StringName] = [&"opent", &"stelt", &"vraagt", &"roept", &"zweeft", &"rust", &"lacht", &"zucht"]
## What the bus reads for quiet and for loud music, and for a voice at its
## loudest: averages, all with the module's volume_db at 0. Measured with
## tests/babbel_opname_module.gd.
const QUIET_DB := -37.0
const LOUD_DB := -16.0
const VOICE_DB := -28.0
## The meter shows peaks; the average lies about so far below them.
const PEAK_DB := 9.0
const METER_SECONDS := 2.0
## Seconds a text lasts per character when there is no core to divide it.
const PLAIN_SECONDS := 0.06
## Seconds a talker needs before the first vowel, for the consonants and the core.
const PREPARE := 0.16

## Who can talk. The first is the voice of whoever names none.
@export var stems: Array[Stem] = []
## The moods a text can be in. The first is the usual one.
@export var moods: Array[Gemoed] = []

@export_group("Loudness")
## How loud talk is where it is quiet. The engine squares it.
@export_range(0.0, 1.0, 0.01) var loudness := 0.58
## Over louder music everybody raises their voice, to stand this far above
## what is left of it.
@export_range(0.0, 18.0, 0.5, "suffix:dB") var stand_out_db := 8.0
## How far the music steps back while somebody talks, when it is quiet and
## when it is loud...
@export_range(-24.0, 0.0, 0.5, "suffix:dB") var give_way_db := -6.0
@export_range(-24.0, 0.0, 0.5, "suffix:dB") var give_way_loud_db := -19.0
## ...how fast, and how slowly it comes back.
@export_range(0.02, 2.0, 0.01, "suffix:s") var give_way_seconds := 0.15
@export_range(0.05, 5.0, 0.05, "suffix:s") var give_back_seconds := 0.9
## Talkers that sound at once.
@export_range(1, 4) var at_once := 2

@export_group("Distance")
## A talker within this many metres is as loud as it gets...
@export_range(0.0, 50.0, 0.5, "suffix:m") var near_metres := 4.0
## ...and beyond this many it cannot be heard. Between them it grows softer
## and duller.
@export_range(1.0, 200.0, 1.0, "suffix:m") var far_metres := 32.0
## How far to one side a talker beside you sounds.
@export_range(0.0, 1.0, 0.01) var width := 0.65

@export_group("Orchestra")
## The instruments the moods write their gestures for.
@export var gesture_klanken: Array[Klank] = []
## How loud they are where it is quiet; over louder music they rise as the
## voices do.
@export_range(0.0, 1.0, 0.01) var gesture_loudness := 0.55
## A place in the text that weighs less than this gets no gesture.
@export_range(0.0, 1.0, 0.01) var gesture_weight := 0.45
## At least this long between two of them; only the end of a text does not
## wait for it.
@export_range(0.0, 20.0, 0.1, "suffix:s") var gesture_rest := 2.0
## What a bar of a gesture lasts, and the key and the scale it is in, when no
## music plays that says so. Voices that sing sing in that key too.
@export_range(0.4, 8.0, 0.1, "suffix:s") var gesture_bar := 2.2
@export var own_key := "D"
@export var own_scale := "dorisch"
@export var own_chord := "i"

## A text that is being said.
class Beurt:
	var praat: Praat
	var began := 0.0       # on the clock of speech
	var from: Variant      # the Node3D, null for the middle; it may be freed
	var placed := false    # it has, or had, such a node
	var moods: Array[Gemoed] = []   # those the core knew when it was divided
	var talker := ""       # who says it: that node's id, or the name of the voice
	var mond: Mond         # null: nobody hears it
	var next_gesture := 0
	var near := 1.0
	var pan := 0.0
	var dull := 0.0

var _ctx: Object
var _audible := false               # somebody hears what is said
var _orkest: Orkest                 # null until there is something to say, on a silent peer
var _dirigent: Dirigent
var _core: RefCounted
var _known: Array[Gemoed] = []      # the moods the core took, in its order
var _beurten: Array[Beurt] = []
var _monden: Array[Mond] = []       # one for every place in `at_once`
var _taking_over := ""              # the talker that is cutting itself short now
var _written := 0.0                 # the last step of the clock
var _due: Array[Array] = []         # notes of gestures: [seconds, on, guest, midi, velocity]
var _hired: Dictionary = {}         # klank id -> true
var _gesture_from := 0.0            # no gesture before this second
var _rounds: Dictionary = {}        # gemoed id + kind -> how often it sounded
var _share := 1.0
var _raised := 1.0                  # how much louder than in the quiet a voice is now
var _music_db := QUIET_DB           # how loud it was when last nobody talked
var _look_in := 0.0


## Called by the module, with the orchestra and the conductor it has: neither
## on a silent peer that conducts for nobody.
func open(ctx: Object, orkest: Orkest, dirigent: Dirigent, audible: bool) -> void:
	_ctx = ctx
	_dirigent = dirigent
	_audible = audible
	_core = Kern.make(&"SlarpBabble")
	for problem in problems():
		push_warning("[babbel] " + problem)
	if orkest != null:
		_use(orkest)
	set_process(true)


func _use(orkest: Orkest) -> void:
	_orkest = orkest
	_orkest.talked.connect(_on_step)
	if _audible:
		_keep_instruments.call_deferred()   # after the track, which waits for its own


## Has everything unpacked that a talker or a gesture may ask for.
func _keep_instruments() -> void:
	if _orkest == null:
		return
	var all: Array = gesture_klanken.duplicate()
	for stem in stems:
		if stem != null:
			all.append_array([stem.klank, stem.hard, stem.soft, stem.hiss])
	_orkest.keep(all)


func close() -> void:
	_ctx = null   # first: what says a next line when one has ended is too late
	hush()
	set_process(false)
	if _orkest == null:
		return
	for mond in _monden:
		mond.close()
	_monden.clear()
	for id: StringName in _hired:
		_orkest.dismiss(_guest(id))
	_hired.clear()
	_orkest.give_way(1.0)
	_orkest.hush()
	_orkest.talked.disconnect(_on_step)
	_orkest = null
	_dirigent = null


## What is wrong with the voices, the moods and their gestures: what the
## inspector lets one do and nobody would hear.
func problems() -> PackedStringArray:
	var out := PackedStringArray()
	for kind: String in ["voice", "mood"]:
		var seen := {}
		var all: Array = stems if kind == "voice" else moods
		for i in all.size():
			if all[i] == null or all[i].id == &"":
				out.append("%s %d of the list %s" % [kind, i + 1, "is empty" if all[i] == null else "has no id"])
			elif seen.has(all[i].id):
				out.append("two of the %ss are called '%s'" % [kind, all[i].id])
			else:
				seen[all[i].id] = true
	var hired := {}
	for klank in gesture_klanken:
		if klank != null:
			hired[klank.id] = true
	for gemoed in moods:
		for steek: Steek in gemoed.gestures if gemoed != null else []:
			if steek == null:
				continue
			var where := "a gesture of the mood '%s'" % gemoed.id
			if not KINDS.has(steek.id):
				out.append("%s is for '%s'; there is only %s" % [where, steek.id, ", ".join(KINDS)])
			if not hired.has(steek.instrument):
				out.append("%s wants '%s', which is not in gesture_klanken" % [where, steek.instrument])
			if Patroon.error_in(steek.pattern) != "":
				out.append("%s: %s" % [where, Patroon.error_in(steek.pattern)])
	return out


func list(of: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for one: Resource in of:
		if one != null:
			out.append({"id": one.id, "label": one.label if one.label != "" else str(one.id), "note": one.note})
	return out


func say(text: String, id: StringName = &"", options: Dictionary = {}) -> Praat:
	var praat := Praat.new()
	praat.voice = _stem(id)
	var from: Variant = options.get("from")
	var placed := typeof(from) == TYPE_OBJECT
	var gone := placed and not is_instance_valid(from)
	var talker := str((from as Node3D).get_instance_id()) if placed and not gone else "stem:%s" % praat.stem()
	if _ctx == null or gone or talker == _taking_over or not _divide(praat, text, options):
		praat.finish()
		return praat
	if _orkest == null:
		var clock := StilOrkest.new()
		add_child(clock)
		clock.open(&"", 0.0, 0.0)
		_use(clock)
	var beurt := Beurt.new()
	beurt.praat = praat
	beurt.moods = _known
	beurt.from = from
	beurt.placed = placed
	beurt.talker = talker
	_taking_over = talker
	for other: Beurt in _beurten.duplicate():
		if other.talker == talker:
			_end(other)
	_taking_over = ""
	if not _orkest.is_talking():
		_written = 0.0
		beurt.began = 0.0
		_gesture_from = 0.0
		_orkest.talk()
	else:
		beurt.began = _written + Orkest.TALK_STEP
	beurt.began += PREPARE   # for the consonants before its first vowel
	_place(beurt)
	_seat(beurt, true)
	_beurten.append(beurt)
	return praat


## A singer belongs to a score part. It uses the music clock and leaves the
## dialogue mouths, gesture queue and ducking envelope to the speakers. False
## when the words do not fit the notes.
func sing(mouth: Mond, voice: Stem, text: String, notes: Array[Dirigent.SungNote]) -> bool:
	var line := Praat.new()
	line.voice = voice
	if not _divide(line, text, {}) or line.rows.is_empty():
		return false
	if line.rows.size() != notes.size():
		push_warning("[babbel] Cannot sing '%s' (%d syllables, %d notes)" % [text, line.rows.size(), notes.size()])
		return false
	for i in notes.size():
		var note := notes[i]
		var row := line.rows[i]
		var span := note.seconds
		if i + 1 < notes.size():
			span = minf(span, notes[i + 1].at - note.at)
		if span < 0.01:
			return false
		row["at"] = note.at
		row["seconds"] = span
		var old := float(row["middle"])
		row["from"] = note.pitch + clampf((float(row["from"]) - old) * 0.55, -3.0, 3.0)
		row["middle"] = note.pitch
		row["to"] = note.pitch + clampf((float(row["to"]) - old) * 0.65, -4.0, 3.0)
		row["loud"] = clampf((0.22 + 0.78 * float(row["loud"])) * note.velocity, 0.0, 1.2)
		if note.velocity > 1.05:
			row["stress"] = 3.0
			row["to"] = note.pitch - minf(3.5, 9.0 * span)
	line.seconds = notes[-1].at + notes[-1].seconds
	mouth.take(line, _known, 0.0)
	return true


func hush(praat: Praat = null) -> void:
	for beurt: Beurt in _beurten.duplicate():
		if praat == null or beurt.praat == praat:
			_end(beurt)


func _ready() -> void:
	set_process(false)   # until open()


# --- the text ----------------------------------------------------------------

## Lets the core make syllables of a text, as the music stands now.
func _divide(praat: Praat, text: String, options: Dictionary) -> bool:
	_known = []
	for gemoed in moods:
		if gemoed != null and gemoed.id != &"":
			_known.append(gemoed)
	if _core == null or praat.voice == null:
		praat.text = text.strip_edges()
		praat.seconds = praat.text.length() * PLAIN_SECONDS
		return praat.text != ""
	if not _core.set_voice(Kern.row(praat.voice, _core.voice_names())):
		push_warning("[babbel] the core refuses the voice '%s'" % praat.voice.id)
	_core.clear_moods()
	# The core counts only what it takes, so this list may hold nothing else.
	_known = _known.filter(func(gemoed: Gemoed) -> bool:
		var taken: bool = _core.add_mood(Kern.row(gemoed, _core.mood_names()),
				"\n".join(PackedStringArray([gemoed.id]) + gemoed.words).to_utf8_buffer())
		if not taken:
			push_warning("[babbel] the core refuses the mood '%s'" % gemoed.id)
		return taken)
	for gemoed in _known:
		praat.moods.append(gemoed.id)
	var now := _harmony()
	_core.tune(now["beat"], now["to_beat"], _tones(now))
	var asked := StringName(str(options.get("mood", &"")))
	var mood := praat.moods.find(asked) if asked != &"" else -1
	if asked != &"" and mood == -1:
		push_warning("[babbel] no mood '%s'" % asked)
	if not _core.speak(text.to_utf8_buffer(), mood, int(options.get("seed", text.hash()))):
		return false
	praat.text = (_core.shown() as PackedByteArray).get_string_from_utf8()
	praat.rows = _rows(_core.syllable_names(), _core.syllables())
	praat.gestures = _rows(_core.gesture_names(), _core.gestures())
	praat.seconds = _core.length()
	return true


static func _rows(told: String, numbers: PackedFloat64Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var names := Kern.names(told)
	for at in range(0, numbers.size(), names.size()):
		var row := {}
		for i in names.size():
			row[names[i]] = numbers[at + i]
		out.append(row)
	return out


## The key, scale, chord and beat of the music, or our own when none plays.
func _harmony() -> Dictionary:
	var now := _dirigent.harmony() if _dirigent != null else {}
	if now.is_empty():
		var key := Harmonie.key(own_key)
		now = {"key": key, "scale": Harmonie.scale(own_scale), "chord": Harmonie.chord(own_chord, key),
				"beat": 0.0, "to_beat": 0.0}
	return now


## How well each of the twelve notes fits: 1 in the chord, a half in the scale.
static func _tones(now: Dictionary) -> PackedFloat64Array:
	var tones := PackedFloat64Array()
	tones.resize(12)
	for step: int in now["scale"]:
		tones[posmod(int(now["key"]) + step, 12)] = 0.5
	for tone: int in now["chord"]["tones"]:
		tones[posmod(int(now["chord"]["root"]) + tone, 12)] = 1.0
	return tones


func _stem(id: StringName) -> Stem:
	var first: Stem = null
	for one in stems:
		if one == null:
			continue
		if one.id == id:
			return one
		if first == null:
			first = one
	if id != &"":
		push_warning("[babbel] no voice '%s'" % id)
	return first


# --- who is heard ------------------------------------------------------------

## Loudness, side and dullness of a talker for the camera of this peer.
func _place(beurt: Beurt) -> void:
	if not beurt.placed:
		return
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null:
		return
	var there: Vector3 = camera.global_transform.affine_inverse() * (beurt.from as Node3D).global_position
	var away := clampf(inverse_lerp(near_metres, maxf(far_metres, near_metres + 0.1), there.length()), 0.0, 1.0)
	beurt.near = (1.0 - away) * (1.0 - away)
	beurt.dull = away
	beurt.pan = clampf(there.x / maxf(there.length(), near_metres * 0.5), -1.0, 1.0) * width


## Gives a talker a mouth. `push`: it may take another's.
func _seat(beurt: Beurt, push: bool) -> void:
	if not _audible or beurt.near <= 0.0 or beurt.mond != null or beurt.praat.rows.is_empty():
		return
	while _monden.size() < at_once:
		_monden.append(Mond.new(_orkest, "praat%d" % _monden.size()))
	var free: Mond = null
	for i in at_once:
		var taken := _beurten.any(func(other: Beurt) -> bool: return other.mond == _monden[i])
		# Preferably the one that is dressed for this voice.
		if not taken and (free == null or _monden[i].stem == beurt.praat.voice):
			free = _monden[i]
	if free == null and push:
		var loser: Beurt = null
		for other in _beurten:   # the oldest is first
			if other.mond != null and (loser == null or other.near < loser.near):
				loser = other
		free = loser.mond
		loser.mond = null
	if free != null:
		beurt.mond = free
		free.take(beurt.praat, beurt.moods, -PREPARE)


## `cut`: in the middle of a word, so what sounds stops too.
func _end(beurt: Beurt, cut := true) -> void:
	_beurten.erase(beurt)
	if beurt.mond != null:
		if cut:
			beurt.mond.stop()
		else:
			beurt.mond.leave()
		beurt.mond = null
	beurt.praat.finish()


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_SECONDS
		_go_round()
	if _orkest == null:
		return
	_listen(delta)
	for beurt: Beurt in _beurten.duplicate():
		if not _beurten.has(beurt):
			continue   # ended by who listened to another
		if beurt.placed and (not is_instance_valid(beurt.from) or not (beurt.from as Node3D).is_inside_tree()):
			_end(beurt)
			continue
		_place(beurt)
		_seat(beurt, false)
		beurt.praat.hear(_written - _orkest.ahead() - beurt.began)
		if not beurt.praat.is_playing():
			_end(beurt, false)


## Tells the talking pieces of the level whom to talk through.
func _go_round() -> void:
	var music := get_parent()
	var pieces: Array = _ctx.markers(PRATER_GROUP)
	if pieces.is_empty():
		return
	var places: Array[Vector3] = music.call(&"places")
	for piece: Node in pieces:
		piece.call(&"heed", music, places)


# --- a step of the clock -----------------------------------------------------

func _on_step(seconds: float) -> void:
	_written = seconds
	var loudest := 0.0
	var level := clampf(db_to_linear(_music_db + _yield_db() + stand_out_db - VOICE_DB), loudness * loudness, 1.0)
	_raised = level / maxf(loudness * loudness, 0.01)
	for beurt in _beurten:
		var at := seconds - beurt.began
		if at < -PREPARE:
			continue
		if beurt.mond != null and at <= beurt.praat.seconds:
			loudest = maxf(loudest, beurt.near)
			beurt.mond.near = beurt.near * level
			beurt.mond.pan = beurt.pan
			beurt.mond.dull = beurt.dull
			beurt.mond.step(at)
		# Also past the end: the last gesture stands on it.
		var gestures := beurt.praat.gestures
		while beurt.next_gesture < gestures.size() and float(gestures[beurt.next_gesture]["at"]) <= at:
			if beurt.mond != null:
				_answer(gestures[beurt.next_gesture], beurt)
			beurt.next_gesture += 1
	var ringing := false
	for mond in _monden:
		mond.ring_out(Orkest.TALK_STEP)
		ringing = ringing or mond.is_ringing()
	_play_due(seconds)
	_give_way(loudest)
	if _beurten.is_empty() and _due.is_empty() and not ringing and _share >= 1.0:
		_orkest.hush()


func _yield_db() -> float:
	return lerpf(give_way_db, give_way_loud_db, clampf(inverse_lerp(QUIET_DB, LOUD_DB, _music_db), 0.0, 1.0))


## Listens how loud the music is, while nobody talks through it.
func _listen(delta: float) -> void:
	if not _audible or not _beurten.is_empty() or _share < 1.0 or _dirigent == null:
		return
	var bus := AudioServer.get_bus_index(get_parent().bus)
	var set_db := AudioServer.get_bus_volume_db(bus)
	if set_db < -40.0:
		return   # turned off: nothing to measure
	var peak := maxf(AudioServer.get_bus_peak_volume_left_db(bus, 0), AudioServer.get_bus_peak_volume_right_db(bus, 0))
	var heard := maxf(peak - PEAK_DB - set_db - get_parent().volume_db, QUIET_DB - 20.0)
	_music_db = linear_to_db(lerpf(db_to_linear(_music_db), db_to_linear(heard), 1.0 - exp(-delta / METER_SECONDS)))


## The music steps back for a talker, less for a far one.
func _give_way(loudest: float) -> void:
	var least := db_to_linear(_yield_db())
	var wanted := lerpf(1.0, least, sqrt(loudest))
	var seconds := give_way_seconds if wanted < _share else give_back_seconds
	_share = move_toward(_share, wanted, (1.0 - least) * Orkest.TALK_STEP / maxf(seconds, 0.01))
	_orkest.give_way(_share)


# --- the orchestra behind it -------------------------------------------------

func _guest(id: StringName) -> StringName:
	return StringName("gebaar/%s" % id)


## Lays the gesture of this place in the text down, from the next half beat.
func _answer(row: Dictionary, beurt: Beurt) -> void:
	var mood := int(row["mood"])
	var kind := int(row["kind"])
	if mood < 0 or mood >= beurt.moods.size() or kind < 0 or kind >= KINDS.size():
		return
	var last := beurt.next_gesture == beurt.praat.gestures.size() - 1
	if float(row["weight"]) < gesture_weight or (_written < _gesture_from and not last):
		return
	var gemoed := beurt.moods[mood]
	var now := _harmony()
	var beat: float = now["beat"]
	var bar := beat * 4.0 if beat > 0.0 else gesture_bar
	var start := _written + (fmod(float(now["to_beat"]), beat * 0.5) if beat > 0.0 else 0.0)
	var name := "%s/%s" % [gemoed.id, KINDS[kind]]
	var round := int(_rounds.get(name, 0))
	var sounded := false
	for steek: Steek in gemoed.gestures:
		if steek == null or steek.id != KINDS[kind] or not _hire(steek.instrument):
			continue
		sounded = true
		for note: Array in Dirigent.lay(steek, round, now["key"], now["scale"], now["chord"]):
			# The velocity is squared by the engine.
			var loud := sqrt(clampf(float(note[3]) * gesture_loudness * _raised * beurt.near * lerpf(0.6, 1.0, row["weight"]), 0.0, 1.0))
			_due.append([start + float(note[0]) * bar, true, _guest(steek.instrument), float(note[2]), loud])
			_due.append([start + float(note[1]) * bar, false, _guest(steek.instrument), float(note[2]), 0.0])
	if sounded:
		_rounds[name] = round + 1
		_gesture_from = _written + gesture_rest
		_due.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and not a[1] and b[1]))


func _hire(id: StringName) -> bool:
	if _hired.has(id):
		return true
	for klank in gesture_klanken:
		if klank != null and klank.id == id and _orkest.hire(_guest(id), klank):
			_hired[id] = true
			return true
	return false


func _play_due(seconds: float) -> void:
	while not _due.is_empty() and float(_due[0][0]) <= seconds:
		var note: Array = _due.pop_front()
		if note[1]:
			_orkest.note_off(note[2], note[3])
			_orkest.note_on(note[2], note[3], note[4])
		else:
			_orkest.note_off(note[2], note[3])
