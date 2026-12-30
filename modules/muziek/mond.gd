extends RefCounted
## The mouth of a talker, or of a part that sings. The core makes the sound of
## its line (SlarpThroat, slarp/babbel/keel.slarp) on a worker thread, and this
## plays it on the orchestra, from the exact sample at which a step of its clock
## falls. Loudness, side and dullness go on changing while it sounds.
##
## A line sounds as soon as its first part is made. The rest follows as a second
## sound that takes over in the middle of a syllable: two guests of the orchestra
## in turn, the one rising as fast as the other falls, so nobody hears it.

const Orkest = preload("res://modules/muziek/orkest.gd")

## Classes of consonants, as slarp/babbel names them by number.
enum Klasse { GEEN, HARD, ZACHT, SIS, SCHRAAP, NEUS, VLOEIEND, ADEM }

## A line may sound this many seconds before its first vowel: its consonants
## come before the beat, and a breath before those.
const HEAD := 0.45
## Seconds of a line that are made before any of it sounds, and in a turn after that.
const FIRST := 0.4
const MORE := 3.0
## Seconds in which one sound goes over into the next, and how long it needs
## until the last of it is gone.
const FADE := 0.005
const FADED := 0.045
## Decibels between what the core gives and a voice at its loudest in the mix.
const LEVEL := 1.0
## The drums under consonants: midi against the instrument's home note, velocity,
## cutoff, resonance and how long before the vowel.
const HITS := {
	Klasse.HARD: [0.0, 0.55, 0.9, 0.5, 0.045],
	Klasse.ZACHT: [7.0, 0.75, 0.9, 0.5, 0.012],
	Klasse.SIS: [0.0, 0.62, 0.97, 0.5, 0.1],
	Klasse.SCHRAAP: [-9.0, 0.85, 0.63, 0.72, 0.09],
	Klasse.ADEM: [-7.0, 0.42, 0.66, 0.5, 0.06],
}

## What a worker makes, and how far it is.
class Regel:
	var throat: RefCounted
	var voice: PackedFloat64Array
	var notes: PackedFloat64Array
	var sound: AudioStreamWAV    # of the instrument; null: none
	var root := 60.0
	var loops := false
	var rate := 44100
	var began := 0.0
	var seed := 0
	var wide := false            # left and right differ
	var task := -1
	var lock := Mutex.new()
	# between the two threads, behind `lock`
	var sides: Array[PackedByteArray] = [PackedByteArray(), PackedByteArray()]
	var length := -1             # samples of the whole; -1: not known, 0: the core refuses it
	var ready := 0
	var unwanted := false

	func make() -> void:
		var whole := 0
		if throat.dress(voice):
			throat.reed(sound.data if sound != null else PackedByteArray(), sound.mix_rate if sound != null else rate, root, loops)
			whole = throat.begin(notes, rate, began, seed)
		lock.lock()
		length = whole
		lock.unlock()
		var done := 0
		var until := int(FIRST * rate)
		while done < whole:
			var to: int = throat.sing(until)
			var left: PackedByteArray = throat.cut(false, done, to, 0, 0)
			var right: PackedByteArray = throat.cut(true, done, to, 0, 0) if wide else PackedByteArray()
			lock.lock()
			sides[0].append_array(left)
			sides[1].append_array(right)
			ready = to
			var enough := unwanted
			lock.unlock()
			if enough:
				return
			done = to
			until += int(MORE * rate)


var stem: Stem
## What it says now; null when it is silent.
var praat: Praat
## babbel.gd sets volume (0..1), pan (−1 left to 1 right) and damping with distance.
var near := 1.0
var pan := 0.0
var dull := 0.0

var _orkest: Orkest
var _name := ""
var _gemoederen: Array[Gemoed] = []
var _regel: Regel
var _at_work: Array[Regel] = []    # those with a task nobody has waited for
var _shift := 0.0                  # how far the clock of its line is ahead of the one it is told
var _turn := 0                     # which of the two pairs of guests sounds
var _sounding := false
var _until := 0                    # the sample at which what sounds is at its end; 0: that of a line before
var _now := 0                      # the sample at which the last step stood
var _ringing := 0.0                # seconds until the end of a line that is over has died away
var _wide := false                 # what sounds has a left and a right
var _loud := 0.0
var _row := 0                      # the next syllable to strike along with
var _coda := 0
var _hands: Array[StringName] = []   # the guests of the consonants
var _said: Dictionary = {}   # guest.property -> the value it stands at
static var _bare: Klank


func _init(orkest: Orkest, called: String) -> void:
	_orkest = orkest
	_name = called


## Takes a line to say or to sing. What it says already sounds on until the first
## sound of this one. `from` is where its own sound may begin at the earliest.
func take(next: Praat, gemoederen: Array[Gemoed], from := -INF) -> void:
	_give_up()
	if stem != next.voice:
		_dress(next.voice)
	praat = next
	_gemoederen = gemoederen
	_shift = 0.0
	_until = 0
	_ringing = 0.0
	_row = 0
	_coda = 0
	if praat.rows.is_empty():
		return
	var regel := Regel.new()
	regel.throat = Kern.make(&"SlarpThroat")
	if regel.throat == null:
		return
	regel.rate = int(AudioServer.get_mix_rate())
	regel.began = maxf(float(praat.rows[0]["at"]) - HEAD, from)
	regel.seed = praat.text.hash() & 0xFFFFFF
	regel.voice = Kern.row(stem, regel.throat.voice_names())
	regel.wide = stem.crowd > 1 and stem.spread > 0.0
	var names := Kern.names(regel.throat.note_names())
	var middle := 0.0
	for row in praat.rows:
		var gemoed := _gemoed(row)
		middle += float(row["middle"]) / praat.rows.size()
		for name in names:
			regel.notes.append(float(row[name] if row.has(name) else gemoed.get(name) if gemoed != null else 0.0))
	var sample := _orkest.sample_near(stem.klank, middle)
	if not sample.is_empty():
		regel.sound = sample[0]
		regel.root = sample[1]
		regel.loops = stem.klank.sample_mode == Klank.Wijze.LUS
	_regel = regel
	regel.task = WorkerThreadPool.add_task(regel.make, true, "a line of Babbel")
	_at_work.append(regel)


## Whether a syllable sounds at this moment of the clock it is told, or is about to.
func is_heard(at: float) -> bool:
	return praat != null and not praat.rows.is_empty() \
			and at + _shift > float(praat.rows[0]["at"]) - 0.1 and at + _shift < praat.seconds


## A bar line: the clock it is told begins again, and what it says goes on.
func carry(seconds: float) -> void:
	_shift += seconds


## Falls silent at once.
func stop() -> void:
	_give_up()
	_silence()


## Has no more to say, and lets the last sound die away.
func leave() -> void:
	if _regel != null and _sounding and _until >= _regel.length:
		_ringing = maxf(float(_regel.length - _now) / _regel.rate, 0.001)
		_give_up()
	else:
		stop()


## The clock goes on after leave(): lets go of the note when nothing of it is left.
func ring_out(seconds: float) -> void:
	if _ringing <= 0.0:
		return
	_ringing -= seconds
	if _ringing <= 0.0:
		_silence()


func is_ringing() -> bool:
	return _ringing > 0.0


func close() -> void:
	stop()
	for regel in _at_work:
		WorkerThreadPool.wait_for_task_completion(regel.task)
	_at_work.clear()
	for turn in 2:
		for side in 2:
			_orkest.dismiss(_part(turn, side))
	for guest in _hands:
		_orkest.dismiss(guest)
	_hands.clear()
	stem = null


func _give_up() -> void:
	if _regel != null:
		_regel.lock.lock()
		_regel.unwanted = true
		_regel.lock.unlock()
	_regel = null
	praat = null
	_gemoederen = []
	_at_work = _at_work.filter(func(regel: Regel) -> bool:
		if not WorkerThreadPool.is_task_completed(regel.task):
			return true
		WorkerThreadPool.wait_for_task_completion(regel.task)
		return false)


func _dress(next: Stem) -> void:
	for guest in _hands:
		_orkest.dismiss(guest)
	_hands.clear()
	stem = next
	if _bare == null:
		_bare = Klank.new()
		_bare.sample_mode = Klank.Wijze.AANGEHOUDEN
		_bare.sustain = 1.0
		_bare.attack = FADE
		_bare.release = FADE
		_bare.voices = 2
	if _said.is_empty():
		for turn in 2:
			for side in 2:
				_orkest.hire(_part(turn, side), _bare)
	for klasse: int in HITS:
		var klank := _hitter(klasse)
		if klank == null or stem.knock <= 0.0:
			continue
		var hand := StringName("%s/hand%d" % [_name, klasse])
		_hands.append(hand)
		_orkest.hire(hand, klank)
		_orkest.set_guest(hand, &"cutoff", HITS[klasse][2])
		_orkest.set_guest(hand, &"resonance", HITS[klasse][3])
		_orkest.set_guest(hand, &"voices", 2)
		_orkest.set_guest(hand, &"sample_mode", Klank.Wijze.EENMAAL)


func _part(turn: int, side: int) -> StringName:
	return StringName("%s/%d%s" % [_name, turn, "r" if side == 1 else "l"])


func _hitter(klasse: int) -> Klank:
	match klasse:
		Klasse.HARD:
			return stem.hard
		Klasse.ZACHT:
			return stem.soft
	return stem.hiss


# --- a step of the clock -----------------------------------------------------

## Goes on to `at` seconds on the clock of its line. Call it on every step of
## that clock, inside the signal of the orchestra.
func step(at: float) -> void:
	if praat == null or _regel == null:
		return
	at += _shift
	_mix()
	_strike_along(at)
	_regel.lock.lock()
	var length := _regel.length
	var ready := _regel.ready
	_regel.lock.unlock()
	var now := roundi((at - _regel.began) * _regel.rate)
	if length == 0:
		push_warning("[babbel] the core cannot say '%s'" % praat.text)
		_give_up()
		return
	_now = now
	if length > 0 and now >= length:
		_silence()
		_give_up()
		return
	var fade := int(FADED * _regel.rate)
	if now < 0 or ready < mini(now + fade, length if length > 0 else ready + 1):
		return
	# What sounds is good for a while, or has all there is.
	if _sounding and _until > 0 and (_until - now > 2 * fade or _until >= ready):
		return
	_sound(now, ready)


func _sound(from: int, to: int) -> void:
	_silence()
	_turn = 1 - _turn
	_regel.lock.lock()
	var parts: Array[PackedByteArray] = []
	for side in (2 if _regel.wide else 1):
		parts.append(_regel.sides[side].slice(2 * from, 2 * to))
	_regel.lock.unlock()
	_wide = parts.size() == 2
	_loud = stem.gain * stem.gain * LEVEL * (0.5 if _wide else 1.0)
	_mix()
	for side in parts.size():
		var sound := AudioStreamWAV.new()
		sound.format = AudioStreamWAV.FORMAT_16_BITS
		sound.mix_rate = _regel.rate
		sound.data = parts[side]
		# Who was left to die away still holds its note.
		_orkest.note_off(_part(_turn, side), 60.0)
		_orkest.give_guest(_part(_turn, side), sound)
		_orkest.note_on(_part(_turn, side), 60.0, 1.0)
	_sounding = true
	_until = to


func _silence() -> void:
	if _sounding:
		for side in 2:
			_orkest.note_off(_part(_turn, side), 60.0)
	_sounding = false
	_until = 0
	_ringing = 0.0


func _mix() -> void:
	for side in (2 if _wide else 1):
		var part := _part(_turn, side)
		# The engine squares a gain.
		_tell(part, &"gain", sqrt(clampf(_loud * near, 0.0, 1.0)))
		_tell(part, &"pan", clampf(pan + (0.0 if not _wide else -1.0 if side == 0 else 1.0), -1.0, 1.0))
		_tell(part, &"reverb", clampf(stem.reverb + 0.4 * dull, 0.0, 2.0))
		_tell(part, &"cutoff", 1.0 - 0.45 * dull)


func _strike_along(at: float) -> void:
	if _hands.is_empty():
		return
	while _row < praat.rows.size():
		var row := praat.rows[_row]
		var onset := int(row["onset"])
		var early: float = HITS[onset][4] if HITS.has(onset) else 0.0
		if at < float(row["at"]) - early:
			break
		_row += 1
		_hit(onset, row)
	while _coda < praat.rows.size():
		var row := praat.rows[_coda]
		if at < float(row["at"]) + 0.92 * float(row["seconds"]):
			break
		_coda += 1
		_hit(int(row["coda"]), row, 0.7)


func _hit(klasse: int, row: Dictionary, share := 1.0) -> void:
	if not HITS.has(klasse):
		return
	var klank := _hitter(klasse)
	var hand := StringName("%s/hand%d" % [_name, klasse])
	if klank == null or not _hands.has(hand):
		return
	var mood := _gemoed(row)
	var colour := mood.bright if mood != null else 0.0
	var lift := clampf((float(row["middle"]) - stem.pitch) * 0.25, -3.0, 3.0)
	var midi: float = klank.home_note() + HITS[klasse][0] + stem.consonant_pitch + lift + 2.0 * colour
	_orkest.set_guest(hand, &"pan", pan)
	_orkest.set_guest(hand, &"tone", 0.35 * colour - 0.5 * dull)
	# The velocity is squared too.
	var loud: float = HITS[klasse][1] * share * stem.knock * lerpf(0.28, 1.0, row["loud"]) * near
	# Struck and let go: a hit plays to its end all the same.
	_orkest.note_on(hand, midi, sqrt(clampf(loud, 0.0, 1.0)))
	_orkest.note_off(hand, midi)


func _gemoed(row: Dictionary) -> Gemoed:
	var index := int(row["mood"])
	return _gemoederen[index] if index >= 0 and index < _gemoederen.size() else null


## Only what changed goes to the engine.
func _tell(part: StringName, property: StringName, value: float) -> void:
	var key := String(part) + property
	var stood: Variant = _said.get(key)
	if stood != null and absf(float(stood) - value) < 0.0004:
		return
	_said[key] = value
	_orkest.set_guest(part, property, value)
