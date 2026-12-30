extends "res://core/module.gd"
## The music of a match. It is not a recording: a track (a Stuk in `tracks`)
## is written a bar at a time while it plays, from three numbers this module
## keeps of the match:
##
##   progress  0..1  how far the match is: which wave of how many. It picks
##                   the act (mellow, hairy, the rest).
##   pressure  0..1  how hard it goes now: the spirits out, what is lost,
##                   a spirit that just got through, and a memory of how hard
##                   it has been. It picks how full and how mad the act plays.
##   rest      0..1  how much of a lull it is: 1 before the first wave and
##                   between two waves once the last spirit is gone, 0 in a
##                   flood. In a lull the act plays its rest phrases.
##
## So an easy match gets the mild version of every act, a match that goes
## wrong in the middle hears that in the middle, and the time between the
## waves is music of its own. The music also knows when the flood comes (the
## clock of the ebb): it counts its bars toward it, plays a run-up, and the
## first bar of the wave falls on the wave. After the match it plays on
## softly until the next one (`after_match`).
##
## An attack (`waves.kind()` is &"bestorming") is read in its own terms. Broken
## nests move the acts: the first nest is the first act, the others the middle,
## and the last act is kept for the heart and goes on as the heart gives way.
## The pressure also rises with whoever stands near a living nest and with the
## spirits around the players. The lull is the quiet after a nest has fallen,
## whoever still walks the road, and the time before the attack begins.
##
## A place that is no match (no service "waves", as in the korpshuis) follows
## who is there: more kolvers play it faster, and a race up the house, or
## spirits on the range, make it a dance. The faster the best run, the fuller.
##
## Every player hears the same music: the host's conductor decides every bar
## and tells the others in one small message, from which each writes the same
## notes (see dirigent.gd). A guest is behind the host by the way of that
## message and `cushion`. The stingers are each peer's own, on its own next
## beat, since they answer what that player sees. A host without sound
## conducts all the same, on a clock alone (stil_orkest.gd).
##
## The orchestra also talks: say() turns a text into yapping on its
## instruments, in the key and on the beat of the track. That is babbel.gd,
## the node Babbel of this scene, which holds the voices (stem.gd) and the
## moods (gemoed.gd). A Praat (praat.gd) tells how far a talker is, also where
## nothing sounds.
##
## The parts: stuk.gd and the resources it holds are a track, dirigent.gd
## runs the native Slarp conductor, orkest.gd plays the notes on the engine in
## addons/barelymusician. Without that addon, and on a headless peer, this
## module is silent; unless it conducts for guests, everything below then
## answers as if nothing plays.
##
## Service "music":
##   available() -> bool              this peer hears the music
##   track_list() -> Array[Dictionary]   [{id, title, note}]
##   play(id = &"")                   that track from its first bar; "" the
##                                    ruleset's own
##   stop()                           at once
##   finish(won)                      the track's ending, then silence
##   sting(id)                        the track's stingers of that id, on the
##                                    next beat
##   answers(event, data) -> bool     the music sets off a stinger for this bus
##                                    event now, so nothing else need sound
##   state() -> Dictionary            where the music is; see dirigent.gd, plus
##                                    "lyrics" (sung lines on this peer),
##                                    "available", "manual" and "inputs"
##                                    {kind, phase, wave, of, alive,
##                                    lost_share, kick, near, fight, pace,
##                                    memory, rest, flood_in}
##   set_manual(on)                   on: the match no longer moves the three
##                                    numbers, set_progress(0..1),
##                                    set_pressure(0..1) and set_rest(0..1)
##                                    do, and no clock runs to a flood
##   set_score(on)                    on: keep the notes of every bar
##   score() -> Array                 those of the bar that plays; see
##                                    written() in dirigent.gd
##   heard() -> float                 bars since the start that have been
##                                    heard; below zero when nothing plays
##   instruments() -> Array[Dictionary]   [{id, label, note}] of the track that
##                                    plays; note is where to try it (the note
##                                    of its sample, or middle C)
##   audition(id, midi, velocity = 0.8, seconds = 1.0)   one note, now
##   mute_part(index, muted)          silence one part of the track
##   say(text, stem = &"", options = {}) -> Praat   says a text aloud. `stem` is
##                                    a voice, &"" the first. Options: "mood" (a
##                                    mood's id; without it the text decides, and
##                                    {boos} in the text switches), "from" (a
##                                    Node3D it sounds from and that dies with
##                                    it; without it: the middle), "seed" (default
##                                    from the text). Never null; a text with
##                                    nothing in it, or before this module has
##                                    started, gives a Praat that is over
##   hush(praat = null)               silences that one, or everybody. What says a
##                                    next line on `ended` is heard again
##   stems(), moods() -> Array[Dictionary]   [{id, label, note}]
##   signal bar_started(state)
## Uses services "waves" (phase, wave, wave_count, lives, lives_max,
## seconds_left, kind, targets), "mobs" (ids and standing, or alive_count;
## in_range) and "kolvers" (peer_ids, position_of), all optional. Spirits that
## stand on a post (a nest, a target on the range) do not count as out.
## Service "arena" (markers): the talking pieces of a level, see babbel.gd.
## Bus: listens to "waves.phase", "waves.lost", "mob.spawned", "mob.died",
## "mob.leaked", "match.reset", "race.started", "race.checkpoint",
## "race.finished" and every event named in `stings` and
## `rest_stings`. Emits
## "music.bar" {the state} at every bar line and "music.act" {act, label}
## when an act begins, so anything may move with the music.
## Net: the host tells "muziek:maat" {a sheet, see dirigent.gd} at every bar
## line.
## Audio bus: plays on `bus`, which it makes under Master when it is not
## there and removes again at teardown. It puts a limiter on that bus and
## takes it off again.
## Command line: --muziek=uit silences it on this peer; --muziek=ID plays that track;
## --muziek-zonder-beeld lets a headless peer play (for tests that listen).

const Dirigent = preload("res://modules/muziek/dirigent.gd")
const Babbel = preload("res://modules/muziek/babbel.gd")
const Orkest = preload("res://modules/muziek/orkest.gd")
const StilOrkest = preload("res://modules/muziek/stil_orkest.gd")

const WACHT := &"wacht"
const EB := &"eb"
const VLOED := &"vloed"
const BESTORMING := &"bestorming"

signal bar_started(state: Dictionary)

## The tracks a match may play.
@export var tracks: Array[Stuk] = []
## The id of the one this ruleset plays. Empty: the first. The inspector offers
## the ids there are; any other id in `tracks` may be typed.
@export_custom(PROPERTY_HINT_ENUM_SUGGESTION, "zomeravond,dwaallicht,windeken,gildehof,springtij,ijzeren_ring") var track: StringName = &""
## Begin when the match does. Off: wait for play().
@export var autoplay := true

@export_group("Sound")
@export var bus: StringName = &"Muziek"
## The level of that bus when this module has to make it.
@export_range(-60.0, 12.0, 0.5) var bus_volume_db := 0.0
## The music against everything else on its bus. The engine leaves a lot of
## headroom, so this stands well above 0.
@export_range(-40.0, 24.0, 0.5, "suffix:dB") var volume_db := 8.0:
	set(value):
		volume_db = value
		if _orkest != null:
			_orkest.set_volume_db(value)
## Keeps the loudest moments from clipping: a limiter on the bus, at this
## ceiling. 0 or above: none.
@export_range(-12.0, 0.0, 0.1, "suffix:dB") var ceiling_db := -1.0
## How far ahead of the sound the notes are written. Shorter follows the
## game sooner; under a tenth of a second notes come late.
@export_range(0.1, 0.5, 0.01, "suffix:s") var lookahead := 0.12

## How human the players are, over what each track says of its own (Stuk.human):
## 0 plays every note exactly as written. Heard from the next bar.
@export_range(0.0, 2.0, 0.05) var human := 1.0:
	set(value):
		human = value
		if _dirigent != null:
			_dirigent.human = value

@export_group("Together")
## A guest keeps the next bar this long in hand. A packet that is later than
## that makes it play on by itself for a bar. Longer stands a worse network,
## and is that much further behind the host.
@export_range(0.0, 0.5, 0.01, "suffix:s") var cushion := 0.08

@export_group("How far")
## How much of its wave a flood counts for: in the ebb before wave 3 of 6
## the match is at 2/6, in that flood at 2/6 plus this much of a sixth.
@export_range(0.0, 1.0, 0.01) var flood_share := 0.5
## Bends the match (across) onto the track (up), both 0..1. Empty: straight,
## so three acts each take a third of the waves.
@export var progress_curve: Curve
## An act may cut a phrase short at a bar that divides by this.
@export_range(1, 16) var leave_every := 4

@export_group("How hard")
## Spirits out at once that count as all the pressure spirits can give.
@export_range(1, 300) var spirits_full := 22
@export_range(0.0, 1.0, 0.01) var spirit_weight := 0.75
## The pressure of having lost all there was to keep; it stays through the ebb.
@export_range(0.0, 1.0, 0.01) var loss_weight := 0.45
## A spirit that gets through adds this, and it wears off over `leak_seconds`.
@export_range(0.0, 1.0, 0.01) var leak_kick := 0.22
@export_range(0.5, 60.0, 0.5, "suffix:s") var leak_seconds := 9.0
## How fast the pressure follows the match up, and how slowly it lets go.
@export_range(0.1, 30.0, 0.1, "suffix:s") var rise_seconds := 3.0
@export_range(0.1, 60.0, 0.1, "suffix:s") var fall_seconds := 11.0
## The music remembers how hard it has been over about this long...
@export_range(1.0, 300.0, 1.0, "suffix:s") var memory_seconds := 50.0
## ...and never plays calmer than this share of that memory.
@export_range(0.0, 1.0, 0.01) var memory_share := 0.55

@export_group("In an attack")
## Where the match stands when the heart opens, 0..1. From here to 1 it goes as
## the heart gives way. Two thirds is the start of the last of three acts.
@export_range(0.0, 1.0, 0.01) var heart_from := 0.67
## How much of the next nest counts as done while it still stands: with 0.75,
## and three nests, the first is the first act and the other two the second.
@export_range(0.0, 1.0, 0.01) var nest_share := 0.75
## The pressure of a kolver right at a living nest.
@export_range(0.0, 1.0, 0.01) var near_weight := 0.3
## It is all of that within the first distance, and nothing beyond the second.
@export_range(0.0, 100.0, 0.5, "suffix:m") var near_full := 12.0
@export_range(0.0, 200.0, 0.5, "suffix:m") var near_none := 45.0
## The pressure of a fight: so many spirits within so many metres of one kolver.
@export_range(0.0, 1.0, 0.01) var fight_weight := 0.35
@export_range(1, 50) var fight_full := 6
@export_range(1.0, 60.0, 0.5, "suffix:m") var fight_metres := 14.0

@export_group("In a place that is no match")
## So many kolvers together are as lively as company makes it.
@export_range(2, 12) var present_full := 6
@export_range(0.0, 1.0, 0.01) var present_weight := 0.4
## The pressure of a run at `race_par` or faster; half as fast is half of it.
@export_range(0.0, 1.0, 0.01) var race_weight := 0.85
## Seconds a good run takes from the first point to the bell.
@export_range(5.0, 600.0, 1.0, "suffix:s") var race_par := 45.0
## A run that reaches no next point for so long is over, for the music.
@export_range(2.0, 120.0, 1.0, "suffix:s") var race_patience := 20.0
## The dance goes on this long after the bell.
@export_range(0.0, 60.0, 0.5, "suffix:s") var race_after := 8.0

@export_group("Between the waves")
## How long after the last spirit of a wave the music takes it for a lull,
## and how fast it takes a flood for a flood.
@export_range(0.0, 10.0, 0.05, "suffix:s") var rest_rise_seconds := 1.2
@export_range(0.0, 10.0, 0.05, "suffix:s") var rest_fall_seconds := 0.25
## How far the tempo may bend in a lull to make the first bar of the flood
## fall on the flood: 0.05 is a twentieth faster or slower. 0: the music
## keeps its tempo and the wave comes where it comes.
@export_range(0.0, 0.2, 0.01) var flood_bend := 0.05
## After the ending of a won or lost match the music plays on in rest
## phrases until the next match begins. Off: silence after the ending.
@export var after_match := true

@export_group("Stingers")
## Bus event -> the id of the stingers it sets off. An event with a "phase"
## (waves.phase) is looked up as "waves.phase:vloed" first, one with a "call"
## (tower.fed) as "tower.fed:kanjer", and one that says "flawless"
## (waves.cleared, of a wave that let nothing through) as
## "waves.cleared:flawless".
@export var stings: Dictionary[StringName, StringName] = {
	&"waves.phase:vloed": &"vloed",
	&"waves.phase:eb": &"eb",
	&"waves.cleared": &"golf_klaar",
	&"waves.cleared:flawless": &"foutloos",
	&"nest.broken": &"nest",
	&"tower.fed:kanjer": &"kanjer",
	&"race.finished": &"gehaald",
	&"mob.leaked": &"lek",
	&"progress.levelup": &"niveau",
	&"progress.unlocked": &"niveau",
}
## The same, for what is only heard in a lull: what the players do between
## the waves becomes notes in the key of the moment. A stinger sounds at
## most once a beat.
@export var rest_stings: Dictionary[StringName, StringName] = {
	&"tower.built": &"bouw",
	&"tower.sold": &"sloop",
	&"treasury.picked": &"oogst",
}

## Somebody records the bus. Then a headless peer too plays through the sound
## server, in the time of the sound card. Set it before the match starts.
var recorded := false

## Who talks; without that node nobody can.
@onready var _babbel: Babbel = get_node_or_null(^"Babbel")

var _orkest: Orkest
var _dirigent: Dirigent
var _current: Stuk
var _made_bus := false
var _limiter: AudioEffectHardLimiter
var _manual := false
var _audible := false   # there is an engine to hear it on
var _act := 0

var _phase: StringName = WACHT
var _wave := 1
var _of := 0
var _alive := 0
var _counted := 0   # spirits by bus events, when no service counts them
var _lost_share := 0.0
var _kick := 0.0
var _near := 0.0    # 0..1, how near a living nest somebody is
var _fight := 0.0   # 0..1, how thick the spirits stand round one of us
var _look_in := 0.0   # seconds until those two are looked up again
var _runs: Dictionary = {}   # peer -> {pace: 0..1, left: seconds}, of a race
var _quick := 0.0   # the pressure of this moment, smoothed
var _memory := 0.0
var _rest := 1.0    # how much of a lull it is, smoothed
var _flood_in := -1.0   # seconds until the flood; below zero: no clock runs
var _auditions: Dictionary = {}  # "id:midi" -> serial of the note that rings
var _audition_serial := 0
var _sting_handlers: Dictionary = {}  # event -> Callable

## Seconds between two looks at who stands where.
const LOOK_SECONDS := 0.25


func _module_setup() -> void:
	ctx.provide(&"music", self)
	ctx.bus.on(&"waves.phase", _on_phase)
	ctx.bus.on(&"waves.lost", _on_lost)
	ctx.bus.on(&"mob.spawned", _on_spawned)
	ctx.bus.on(&"mob.died", _on_gone)
	ctx.bus.on(&"mob.leaked", _on_leaked)
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.bus.on(&"race.started", _on_race_started)
	ctx.bus.on(&"race.checkpoint", _on_race_point)
	ctx.bus.on(&"race.finished", _on_race_finished)
	ctx.net.on_host_event(&"muziek:maat", _on_sheet)
	for event: StringName in stings.keys() + rest_stings.keys():
		var name := StringName(str(event).get_slice(":", 0))
		if not _sting_handlers.has(name):
			var handler := _on_sting_event.bind(name)
			_sting_handlers[name] = handler
			ctx.bus.on(name, handler)


func _module_start() -> void:
	set_process(false)
	var wanted := str(ctx.args.get("muziek", ""))
	var silenced := wanted == "uit"
	if not silenced and not ctx.headless and not Orkest.available():
		push_warning("[muziek] no music: the addon in addons/barelymusician is not loaded")
	_audible = Orkest.available() and not silenced and (not ctx.headless or ctx.args.has("muziek-zonder-beeld"))
	if _audible:
		_make_bus()
	elif not (ctx.net.is_host() and ctx.net.is_networked()):
		_let_talk()
		return
	_orkest = Orkest.new() if _audible else StilOrkest.new()
	_orkest.name = "Orkest"
	add_child(_orkest)
	_orkest.open(bus, volume_db, lookahead, ctx.headless and not recorded)
	_dirigent = Dirigent.new()
	_dirigent.human = human
	_let_talk()
	_dirigent.bar_started.connect(_on_bar)
	_read_match()
	set_process(true)
	if wanted != "" and _find(StringName(wanted)) != null:
		track = StringName(wanted)
	if autoplay:
		play()


func _let_talk() -> void:
	if _babbel != null:
		_babbel.open(ctx, _orkest, _dirigent, _audible)
		if _audible:
			_dirigent.sing = _babbel.sing


## The bus the music plays on, with its limiter.
func _make_bus() -> void:
	if AudioServer.get_bus_index(bus) == -1:
		AudioServer.add_bus()
		var index := AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus)
		AudioServer.set_bus_send(index, &"Master")
		AudioServer.set_bus_volume_db(index, bus_volume_db)
		_made_bus = true
	if ceiling_db < 0.0:
		_limiter = AudioEffectHardLimiter.new()
		_limiter.ceiling_db = ceiling_db
		AudioServer.add_bus_effect(AudioServer.get_bus_index(bus), _limiter)


func _module_teardown() -> void:
	ctx.withdraw(&"music")
	ctx.bus.off(&"waves.phase", _on_phase)
	ctx.bus.off(&"waves.lost", _on_lost)
	ctx.bus.off(&"mob.spawned", _on_spawned)
	ctx.bus.off(&"mob.died", _on_gone)
	ctx.bus.off(&"mob.leaked", _on_leaked)
	ctx.bus.off(&"match.reset", _on_reset)
	ctx.bus.off(&"race.started", _on_race_started)
	ctx.bus.off(&"race.checkpoint", _on_race_point)
	ctx.bus.off(&"race.finished", _on_race_finished)
	for event: StringName in _sting_handlers:
		ctx.bus.off(event, _sting_handlers[event])
	_sting_handlers.clear()
	if _babbel != null:
		_babbel.close()
	if _dirigent != null:
		_dirigent.stop()
		_dirigent = null
	if _orkest != null:
		_orkest.close()
		_orkest = null
	_remove_from_bus()


## Takes the limiter off the bus, and the bus itself away when this module made it.
func _remove_from_bus() -> void:
	var index := AudioServer.get_bus_index(bus)
	if _limiter != null and index != -1:
		for i in AudioServer.get_bus_effect_count(index):
			if AudioServer.get_bus_effect(index, i) == _limiter:
				AudioServer.remove_bus_effect(index, i)
				break
	_limiter = null
	if _made_bus and index > 0:
		AudioServer.remove_bus(index)
	_made_bus = false


func debug_text() -> String:
	if _dirigent == null:
		return "muziek: stil"
	var now := _dirigent.state()
	return "muziek: %s, bedrijf %d, %s maat %d, %d bpm, druk %.2f, kracht %.2f, waan %.2f, rust %.2f%s" % [
		now["track"], now["act"], now["phrase"], now["bar"], roundi(float(now["tempo"])),
		now["pressure"], now["force"], now["madness"], now["rest"],
		", vloed over %d maten" % now["to_flood"] if int(now["to_flood"]) >= 0 else ""]


# --- the service -------------------------------------------------------------

func available() -> bool:
	return _audible


func track_list() -> Array:
	var out: Array = []
	for stuk: Stuk in tracks:
		if stuk != null:
			out.append({"id": stuk.id, "title": stuk.title, "note": stuk.note})
	return out


func play(id: StringName = &"") -> void:
	if _dirigent == null:
		return
	var stuk := _find(id if id != &"" else track)
	if stuk == null:
		push_warning("[muziek] no track '%s'" % (id if id != &"" else track))
		return
	for problem: String in Dirigent.problems(stuk):
		push_warning("[muziek] %s: %s" % [stuk.id, problem])
	_current = stuk
	_act = 0
	_auditions.clear()
	_dirigent.leave_every = leave_every
	_dirigent.flood_bend = flood_bend
	_dirigent.linger = after_match
	_dirigent.follows = not ctx.net.is_host() and not _manual
	_dirigent.cushion = cushion
	if not _manual:
		_dirigent.progress = _progress()
		_follow_tide(0.0)
	_dirigent.start(stuk, _orkest)
	if not _dirigent.is_playing():
		_current = null


func stop() -> void:
	if _dirigent != null:
		_dirigent.stop()


func finish(won: bool) -> void:
	if _dirigent != null:
		_dirigent.finish(won)


func sting(id: StringName) -> void:
	if _dirigent != null:
		_dirigent.sting(id)


func answers(event: StringName, data: Dictionary) -> bool:
	return _sting_for(event, data) != &""


func state() -> Dictionary:
	var out: Dictionary = _dirigent.state() if _dirigent != null else {"playing": false}
	out["available"] = _audible
	out["manual"] = _manual
	out["inputs"] = {"kind": _kind(), "phase": _phase, "wave": _wave, "of": _of, "alive": _alive,
			"lost_share": _lost_share, "kick": _kick, "near": _near, "fight": _fight, "pace": _pace(),
			"memory": _memory,
			"rest": _rest, "flood_in": _flood_in}
	return out


func set_manual(on: bool) -> void:
	_manual = on
	if on and _dirigent != null:
		_dirigent.flood_in = -1.0
		_dirigent.flood_progress = -1.0


func set_progress(value: float) -> void:
	if _manual and _dirigent != null:
		_dirigent.progress = clampf(value, 0.0, 1.0)


func set_pressure(value: float) -> void:
	if _manual and _dirigent != null:
		_dirigent.pressure = clampf(value, 0.0, 1.0)


func set_rest(value: float) -> void:
	if _manual and _dirigent != null:
		_dirigent.rest = clampf(value, 0.0, 1.0)


func set_score(on: bool) -> void:
	if _dirigent != null:
		_dirigent.note_down = on


func score() -> Array:
	return _dirigent.written() if _dirigent != null else []


## What is written now sounds `lookahead` later.
func heard() -> float:
	return _dirigent.place(lookahead) if _dirigent != null else -1.0


func instruments() -> Array:
	var out: Array = []
	if _current != null and _dirigent != null:
		for klank: Klank in _current.instruments:
			if klank != null:
				out.append({"id": klank.id, "label": klank.label if klank.label != "" else str(klank.id),
						"note": klank.home_note()})
	return out


func audition(id: StringName, midi: int, velocity: float = 0.8, seconds: float = 1.0) -> void:
	if _orkest == null or not _orkest.has_instrument(id):
		return
	var key := "%s:%d" % [id, midi]
	_audition_serial += 1
	var serial := _audition_serial
	if _auditions.has(key):
		_orkest.note_off(id, midi)
	_auditions[key] = serial
	_orkest.note_on(id, midi, velocity)
	await get_tree().create_timer(maxf(seconds, 0.02)).timeout
	if _orkest != null and _auditions.get(key) == serial:
		_auditions.erase(key)
		_orkest.note_off(id, midi)


func mute_part(index: int, muted: bool) -> void:
	if _dirigent != null:
		_dirigent.mute_part(index, muted)


func say(text: String, stem: StringName = &"", options: Dictionary = {}) -> Praat:
	if _babbel != null:
		return _babbel.say(text, stem, options)
	var nobody := Praat.new()
	nobody.finish()
	return nobody


func hush(praat: Praat = null) -> void:
	if _babbel != null:
		_babbel.hush(praat)


func stems() -> Array[Dictionary]:
	return _babbel.list(_babbel.stems) if _babbel != null else []


func moods() -> Array[Dictionary]:
	return _babbel.list(_babbel.moods) if _babbel != null else []


# --- the match ---------------------------------------------------------------

## Where the match stands when this module comes in: a late joiner, or a
## ruleset travelled to.
func _read_match() -> void:
	var waves := ctx.service(&"waves")
	if waves == null:
		return
	if waves.has_method(&"phase"):
		_phase = waves.call(&"phase")
	if waves.has_method(&"wave"):
		_wave = int(waves.call(&"wave"))
	if waves.has_method(&"wave_count"):
		_of = int(waves.call(&"wave_count"))
	if waves.has_method(&"lives") and waves.has_method(&"lives_max"):
		_lost_share = 1.0 - float(waves.call(&"lives")) / maxf(float(waves.call(&"lives_max")), 1.0)
	_rest = 0.0 if _phase == VLOED else 1.0


## What sort of match this is: &"verdediging", &"bestorming", or &"" for none.
func _kind() -> StringName:
	var waves := ctx.service(&"waves")
	if waves == null:
		return &"" if _of <= 0 else &"verdediging"  # told of over the bus alone
	return StringName(str(waves.call(&"kind"))) if waves.has_method(&"kind") else &"verdediging"


func _progress() -> float:
	if _of <= 0 or _phase == WACHT:
		return 0.0
	if _phase != VLOED and _phase != EB:
		return _on_track(1.0)
	if _kind() == BESTORMING:
		return _on_track(_attack_at(_phase == VLOED))
	return _on_track((_wave - 1 + (flood_share if _phase == VLOED else 0.0)) / _of)


## Where the match will stand once the flood has begun that this lull waits
## for; below zero when no flood is to come.
func _flood_progress() -> float:
	if _of <= 0 or (_phase != WACHT and _phase != EB):
		return -1.0
	if _kind() == BESTORMING:
		return _on_track(_attack_at(true))
	return _on_track((_wave - 1 + flood_share) / _of)


## How far an attack is. The last of its nests is the heart; the quiet before
## it is still this side of `heart_from`, so the last act begins with the heart.
func _attack_at(under_attack: bool) -> float:
	var broken := _wave - 1
	var before := _of - 1
	if broken < before:
		return heart_from * (broken + (nest_share if under_attack else 0.0)) / before
	if not under_attack:
		return maxf(heart_from - 0.01, 0.0) if before > 0 else 0.0
	return lerpf(heart_from, 1.0, _heart_hurt())


## 0 the heart is whole, 1 it is gone.
func _heart_hurt() -> float:
	var waves := ctx.service(&"waves")
	if waves == null or not waves.has_method(&"targets"):
		return 0.0
	for target: Dictionary in waves.call(&"targets"):
		if bool(target.get("heart", false)):
			return clampf(1.0 - float(target.get("hp", 0.0)) / maxf(float(target.get("hp_max", 1.0)), 0.001), 0.0, 1.0)
	return 0.0


func _on_track(at: float) -> float:
	at = clampf(at, 0.0, 1.0)
	return clampf(progress_curve.sample_baked(at), 0.0, 1.0) if progress_curve != null else at


## Keeps the lull and the clock to the flood, and tells the conductor.
func _follow_tide(delta: float) -> void:
	var lull := _phase != VLOED and (_alive == 0 or _kind() == BESTORMING) and _runs.is_empty()
	var seconds := rest_rise_seconds if lull else rest_fall_seconds
	_rest = move_toward(_rest, 1.0 if lull else 0.0, delta / seconds) if seconds > 0.0 else (1.0 if lull else 0.0)
	if _phase != EB:
		_flood_in = -1.0
	else:
		# The wave module counts the ebb down; an ebb only told of over the
		# bus is counted here.
		var waves := ctx.service(&"waves")
		if waves != null and waves.has_method(&"seconds_left"):
			_flood_in = float(waves.call(&"seconds_left"))
		elif _flood_in >= 0.0:
			_flood_in = maxf(_flood_in - delta, 0.0)
	if _manual or _dirigent == null:
		return
	_dirigent.rest = _rest
	# A tick is heard `lookahead` after it is written.
	_dirigent.flood_in = maxf(_flood_in - lookahead, 0.0) if _flood_in >= 0.0 else -1.0
	_dirigent.flood_progress = _flood_progress()


func _process(delta: float) -> void:
	_alive = _walking()
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = LOOK_SECONDS
		_look_around()
	_follow_runs(delta)
	_kick = maxf(_kick - leak_kick * delta / maxf(leak_seconds, 0.01), 0.0)
	var raw := spirit_weight * minf(float(_alive) / spirits_full, 1.0) + loss_weight * _lost_share + _kick
	raw += near_weight * _near + fight_weight * _fight
	raw = clampf(raw + _company() + race_weight * _pace(), 0.0, 1.0)
	var seconds := rise_seconds if raw > _quick else fall_seconds
	_quick = lerpf(_quick, raw, 1.0 - exp(-delta / maxf(seconds, 0.01)))
	_memory = lerpf(_memory, _quick, 1.0 - exp(-delta / maxf(memory_seconds, 0.01)))
	_follow_tide(delta)
	if _manual or _dirigent == null:
		return
	_dirigent.pressure = clampf(maxf(_quick, _memory * memory_share), 0.0, 1.0)
	_dirigent.progress = _progress()


## The spirits that walk: one that stands on a post is a target, not a threat.
func _walking() -> int:
	var mobs := ctx.service(&"mobs")
	if mobs == null:
		return _counted
	if not mobs.has_method(&"ids") or not mobs.has_method(&"standing"):
		return int(mobs.call(&"alive_count")) if mobs.has_method(&"alive_count") else _counted
	var count := 0
	for id: int in mobs.call(&"ids"):
		if not mobs.call(&"standing", id):
			count += 1
	return count


## In an attack: how near a living nest somebody stands, and how many spirits
## stand around one of us.
func _look_around() -> void:
	_near = 0.0
	_fight = 0.0
	if _kind() != BESTORMING or (_phase != VLOED and _phase != EB):
		return
	var mobs := ctx.service(&"mobs")
	var nests: Array[Vector3] = []
	var waves := ctx.service(&"waves")
	if waves != null and waves.has_method(&"targets"):
		for target: Dictionary in waves.call(&"targets"):
			if not bool(target.get("down", false)) and bool(target.get("open", true)):
				nests.append(target["pos"])
	for at in places():
		for nest in nests:
			var metres := Vector2(at.x - nest.x, at.z - nest.z).length()
			_near = maxf(_near, clampf(inverse_lerp(near_none, minf(near_full, near_none - 0.1), metres), 0.0, 1.0))
		if mobs != null and mobs.has_method(&"in_range"):
			var round_us := 0
			for id: int in mobs.call(&"in_range", at, fight_metres):
				if not mobs.has_method(&"standing") or not mobs.call(&"standing", id):
					round_us += 1
			_fight = maxf(_fight, minf(float(round_us) / fight_full, 1.0))


## Where every kolver is, as far as this peer knows.
func places() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not kolvers.has_method(&"peer_ids") or not kolvers.has_method(&"position_of"):
		return out
	for peer: int in kolvers.call(&"peer_ids"):
		var at: Variant = kolvers.call(&"position_of", peer)
		if at is Vector3:
			out.append(at)
	return out


## In a place that is no match: what the company adds, nothing for one alone.
func _company() -> float:
	if _kind() != &"":
		return 0.0
	var kolvers := ctx.service(&"kolvers")
	var count := int(kolvers.call(&"kolver_count")) if kolvers != null and kolvers.has_method(&"kolver_count") else 1
	return present_weight * clampf(float(count - 1) / maxi(present_full - 1, 1), 0.0, 1.0)


## The best run that is on, 0..1; 0 with none.
func _pace() -> float:
	var best := 0.0
	for run: Dictionary in _runs.values():
		best = maxf(best, run["pace"])
	return best


func _follow_runs(delta: float) -> void:
	for peer: int in _runs.keys():
		_runs[peer]["left"] -= delta
		if float(_runs[peer]["left"]) <= 0.0:
			_runs.erase(peer)


## A race is music only where there is no match to follow.
func _on_race_started(data: Dictionary) -> void:
	if _kind() == &"":
		_runs[int(data.get("peer", 0))] = {"pace": 0.35, "left": race_patience}


## The seconds so far, drawn out over the whole course, against a good run.
func _on_race_point(data: Dictionary) -> void:
	var share := float(data.get("order", 0)) / maxf(float(data.get("of", 0)), 1.0)
	if _kind() == &"" and share > 0.0:
		_runs[int(data.get("peer", 0))] = {"left": race_patience,
				"pace": clampf(race_par * share / maxf(float(data.get("seconds", 0.0)), 0.1), 0.0, 1.0)}


func _on_race_finished(data: Dictionary) -> void:
	if _kind() == &"":
		_runs[int(data.get("peer", 0))] = {"left": race_after,
				"pace": clampf(race_par / maxf(float(data.get("seconds", 0.0)), 0.1), 0.0, 1.0)}


func _on_phase(data: Dictionary) -> void:
	_phase = data.get("phase", _phase)
	_wave = int(data.get("wave", _wave))
	_of = int(data.get("of", _of))
	var seconds := float(data.get("seconds", 0.0))
	_flood_in = seconds if _phase == EB and seconds > 0.0 else -1.0
	if _dirigent == null or _manual:
		return
	if _phase == &"gewonnen":
		_dirigent.finish(true)
	elif _phase == &"verloren":
		_dirigent.finish(false)


func _on_lost(data: Dictionary) -> void:
	_lost_share = 1.0 - float(data.get("left", 0)) / maxf(float(data.get("max", 1)), 1.0)


func _on_spawned(_data: Dictionary) -> void:
	_counted += 1


func _on_gone(_data: Dictionary) -> void:
	_counted = maxi(_counted - 1, 0)


func _on_leaked(_data: Dictionary) -> void:
	_counted = maxi(_counted - 1, 0)
	_kick = minf(_kick + leak_kick, 1.0)


func _on_reset(_data: Dictionary) -> void:
	_counted = 0
	_lost_share = 0.0
	_kick = 0.0
	_quick = 0.0
	_memory = 0.0
	_phase = WACHT
	_wave = 1
	_rest = 1.0
	_flood_in = -1.0
	_near = 0.0
	_fight = 0.0
	_runs.clear()
	if _dirigent != null and autoplay and not _manual:
		play(_current.id if _current != null else &"")


func _on_sting_event(data: Dictionary, event: StringName) -> void:
	var id := _sting_for(event, data)
	if id != &"":
		_dirigent.sting(id)


## The stinger this event sets off now; "" when nobody would hear one.
func _sting_for(event: StringName, data: Dictionary) -> StringName:
	if _dirigent == null or not _audible:
		return &""
	var id: StringName = stings.get(event, &"")
	if data.has("phase"):
		id = stings.get(StringName("%s:%s" % [event, data["phase"]]), id)
	if data.has("call"):
		id = stings.get(StringName("%s:%s" % [event, data["call"]]), id)
	if bool(data.get("flawless", false)):
		id = stings.get(StringName("%s:flawless" % event), id)
	if id == &"" and _dirigent.rest >= 0.5:
		id = rest_stings.get(event, &"")
	return id if _dirigent.has_sting(id) else &""


## Guest: the host has begun a bar.
func _on_sheet(_sender: int, sheet: Dictionary) -> void:
	if _dirigent == null or _manual:
		return
	var id: StringName = sheet.get("track", &"")
	if _find(id) == null:
		return
	if not _dirigent.is_playing() or _current.id != id:
		play(id)
	_dirigent.hand(sheet)


func _on_bar(now: Dictionary) -> void:
	if ctx.net.is_host():
		ctx.net.broadcast(&"muziek:maat", _dirigent.sheet(), false)
	bar_started.emit(now)
	ctx.bus.emit(&"music.bar", now)
	if int(now["act"]) != _act:
		_act = int(now["act"])
		ctx.bus.emit(&"music.act", {"act": _act, "label": now["act_label"]})


func _find(id: StringName) -> Stuk:
	var first: Stuk = null
	for stuk: Stuk in tracks:
		if stuk == null:
			continue
		if first == null:
			first = stuk
		if stuk.id == id:
			return stuk
	return first if id == &"" else null
