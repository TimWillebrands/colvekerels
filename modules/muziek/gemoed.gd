class_name Gemoed
extends Resource
## A mood: how a voice bends while it is in it, the words that bring it on and
## what the orchestra says to that. Make one in modules/muziek/gemoederen/ and
## add it to `moods` of the node Babbel in muziek.tscn.

## The name by which a tag in a text ({boos}) or a talker asks for it.
@export var id: StringName = &""
## What the music room shows.
@export var label := ""
@export_multiline var note := ""
## What puts a sentence in this mood when nobody asks for one: a word, a few
## words, or a beginning ("schurk*"). After "niet" or "geen" it does not count.
## Signs work too: "brand!" is a cry and not "in brand", and "!", "!!", "?", "?!",
## "..." or "haha" alone claim every sentence that ends or laughs so.
## Choose words that mean one thing. "weg" is also a road. A mood without words
## comes only when a tag or a talker asks for it.
@export var words: PackedStringArray = []

@export_group("Melody")
## The voice higher or lower.
@export_range(-12.0, 12.0, 0.1, "suffix:st") var pitch := 0.0
## Its range times this.
@export_range(0.0, 4.0, 0.01) var range := 1.0
## Semitones a sentence sinks from begin to end. Below 0 it climbs.
@export_range(-12.0, 12.0, 0.1, "suffix:st") var fall := 2.0
## Semitones a stressed syllable jumps up on top of that.
@export_range(0.0, 12.0, 0.1, "suffix:st") var jump := 0.0
## Semitones of whim from one syllable to the next.
@export_range(0.0, 6.0, 0.1, "suffix:st") var jitter := 0.5

@export_group("Delivery")
## Its speed times this.
@export_range(0.3, 3.0, 0.01) var speed := 1.0
## Its loudness times this.
@export_range(0.2, 2.0, 0.01) var loud := 1.0
## Its pauses times this.
@export_range(0.2, 4.0, 0.01) var pause := 1.0
## How far one syllable is tied to the next.
@export_range(0.0, 1.0, 0.01) var legato := 0.4
## How much it trembles.
@export_range(0.0, 1.0, 0.01) var shake := 0.0

@export_group("Colour")
## Below 0 a dark, covered mouth, above 0 a bright, open one.
@export_range(-1.0, 1.0, 0.01) var bright := 0.0
## How much the voice growls: the false folds swing along, a third as fast.
@export_range(0.0, 1.0, 0.01) var rough := 0.0
## How much of the voice is breath. 1 is a whisper and has no pitch.
@export_range(0.0, 1.0, 0.01) var breath := 0.0
## How much it screams: the throat tight and wide open, the folds overblown.
@export_range(0.0, 1.0, 0.01) var scream := 0.0

@export_group("Orchestra")
## What the orchestra adds, behind the voice, in the key and on the chord of
## the music. The id says where: opent, stelt (.), vraagt (?), roept (!),
## zweeft (...), rust (, and ;), lacht or zucht. The instrument is one of
## `gesture_klanken` of the node Babbel. Several with one id sound together.
@export var gestures: Array[Steek] = []
