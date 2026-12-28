class_name Uitwerking
extends Resource
## One reaction of the effects module: when a bus event comes by that passes
## the filters, show a little scene, float a text and play a sound there.
## The module holds a list of these; add, remove or change them in the
## inspector. Every field is optional except the event.

enum Anker {
	## The payload's position (the key in anchor_key, usually "pos").
	POSITIE,
	## The kolver of the peer id in anchor_key (for example "peer").
	SPELER,
	## The ball whose id is in anchor_key (for example "ball").
	BAL,
	## The local player, whatever the payload says.
	IKZELF,
	## Nowhere: no scene, and the sound plays without a position.
	NERGENS,
	## The tower whose id is in anchor_key (for example "id").
	TOREN,
}

## The bus event this reacts to, for example "mob.hit".
@export var event: StringName = &""
## A short name for the inspector and the debug overlay.
@export var label := ""

@export_group("Filter")
## Only react when this payload key matches one of the values. Values are
## compared as text and may use * and ? wildcards ("toren.*").
@export var filter_key := ""
@export var filter_values: PackedStringArray = []
## React when the value matches none of the values instead.
@export var filter_negate := false
## Values that never pass, whatever the list above says: "toren.*" except the
## towers with a reaction of their own.
@export var filter_except: PackedStringArray = []
## Only react when this number in the payload lies in [range_min, range_max].
@export var range_key := ""
@export var range_min := -INF
@export var range_max := INF
## Only react when this payload key holds the local player's peer id, for
## example "by" for the local player's own hits.
@export var local_key := ""
## React for everybody else instead: what would hang in the local player's own
## face, such as stars round a dazed head.
@export var local_negate := false

@export_group("Where")
@export var anchor := Anker.POSITIE
## The payload key the anchor reads: a position, a peer id or a ball id.
@export var anchor_key := "pos"
## Added to the anchor, in metres.
@export var offset := Vector3.ZERO
## Keep following a kolver (anchor SPELER or IKZELF) for this many seconds.
@export var follow_seconds := 0.0
## Turn the scene so its -Z points back down the nearest road.
@export var along_road := false
## The payload key of a second point, for a scene made one metre long along
## its -Z (a bolt): it is turned to that point and stretched to reach it.
@export var stretch_key := ""

@export_group("Strength")
## The payload number that makes the effect bigger, for example "amount".
## Strength is value / strength_reference, clamped; 1 without a key.
@export var strength_key := ""
@export var strength_reference := 1.0
@export var strength_min := 0.5
@export var strength_max := 2.0

@export_group("Scene")
## A small scene with vonk.gd on its root (particles that end by themselves).
@export var scene: PackedScene
## Size of the scene at strength 1.
@export var scale := 1.0
## How much the strength grows the scene: 0 keeps it the same size.
@export_range(0.0, 1.0, 0.05) var scale_by_strength := 1.0
## At most this many of this effect at once; the oldest is reused after that.
@export_range(1, 64) var max_alive := 8

@export_group("Text")
## A floating text. {key} is replaced by that payload value; numbers are
## rounded. Empty: no text.
@export var text := ""
@export var text_color := Color("#ffe0a0")
## Colour and size once the strength reaches text_big_at.
@export var text_big_color := Color("#ffb84a")
@export var text_big_at := 1.6
@export var text_size := 1.0

@export_group("Sound")
## One stream is chosen: at random, or by a payload number (sound_key) when
## given, counting from 1 like waves do.
@export var sounds: Array[AudioStream] = []
@export var sound_key := ""
@export_range(-40.0, 12.0, 0.5) var volume_db := 0.0
## Louder with strength: decibels added per doubling of the strength.
@export var volume_by_strength_db := 0.0
## Playback speed: 1 as made, 2 an octave up. Lets one sound serve twice.
@export_range(0.25, 4.0, 0.01) var pitch := 1.0
## Random pitch change, as a fraction (0.06 is about one semitone either way).
@export_range(0.0, 0.5, 0.01) var pitch_spread := 0.05
## Played in the world where the effect is; off: flat, like the interface.
@export var positional := true
## How many times as far as other sounds it carries: 1 is the module's
## unit_size and max_distance. For what everyone should hear.
@export_range(0.25, 20.0, 0.25) var carries := 1.0
## An event the music answers itself (`stings` and `rest_stings` of the muziek
## module) needs no sound here: while the music answers it, this one is silent.
## On: it sounds all the same, for the thing itself (a crash) under the music's
## comment on it.
@export var with_music := false
## The sound waits at least this long before it plays again.
@export var min_seconds := 0.05
## At most this many of this sound at once; one more is left out. 0: no limit
## but the voices of the module.
@export_range(0, 16) var max_voices := 0
## When all voices of the module are busy the oldest is cut. This one is only
## cut when all of them are important: a warning, a fallen nest.
@export var important := false
## Labels of reactions whose sound stops now, when it was made for the same
## "id": a stare that is broken off falls silent.
@export var ends_sounds: PackedStringArray = []
## Quick repeats climb in pitch: semitones per repeat within climb_window.
@export var climb_semitones := 0.0
@export var climb_window := 0.6
@export var climb_steps := 8
## Take the steps from this payload number instead, counting from 1.
@export var climb_key := ""
## Bus: "Effecten" (the world), "Muziek" (music and ambience) or
## "Scherm" (the interface). The module makes these buses when it starts.
@export var bus: StringName = &"Effecten"


func matches(data: Dictionary, local_id: int) -> bool:
	if filter_key != "":
		var value := str(data.get(filter_key, ""))
		if not filter_values.is_empty() and _in(value, filter_values) == filter_negate:
			return false
		if _in(value, filter_except):
			return false
	if range_key != "":
		var number: Variant = data.get(range_key)
		if not (number is float or number is int):
			return false
		if float(number) < range_min or float(number) > range_max:
			return false
	if local_key != "":
		var who: Variant = data.get(local_key)
		if not (who is int or who is float) or (int(who) == local_id) == local_negate:
			return false
	return true


func _in(value: String, patterns: PackedStringArray) -> bool:
	for pattern: String in patterns:
		if value.match(pattern):
			return true
	return false


func strength_of(data: Dictionary) -> float:
	if strength_key == "":
		return 1.0
	var number: Variant = data.get(strength_key)
	if not (number is float or number is int):
		return 1.0
	return clampf(float(number) / maxf(strength_reference, 0.0001), strength_min, strength_max)


func text_for(data: Dictionary) -> String:
	if text == "":
		return ""
	var shown := {}
	for key: Variant in data:
		var value: Variant = data[key]
		shown[key] = str(roundi(value)) if value is float else str(value)
	return text.format(shown)


func sound_for(data: Dictionary) -> AudioStream:
	if sounds.is_empty():
		return null
	if sound_key != "":
		var number: Variant = data.get(sound_key)
		if number is float or number is int:
			return sounds[posmod(int(number) - 1, sounds.size())]
	return sounds[randi() % sounds.size()]
