@tool
class_name Agendapunt
extends Resource
## One point of the agenda: something the players learn by doing it, in the
## middle of the match and with the match's own things. See agenda.gd.

## A short name nobody sees, unique in the agenda.
@export var id := ""
## What it is called in the minutes.
@export var title := ""
## A line from the minutes: why the korps does this.
@export_multiline var story := ""
## What to do, plainly. An action between braces is drawn as its key or its
## button on a controller: "Houd {slag_strike} vast."
@export_multiline var how := ""
## Keys to draw under it, for what the line above does not name: an action,
## or a letter.
@export var keys: PackedStringArray = []
## Read for a moment when it is done.
@export var closing := ""
## Duiten for the team when it is done.
@export_range(0, 1000) var coins := 0

@export_group("Done when")
## This event of the bus happened `count` times, by anyone.
@export var event := ""
## Only events that carry these values count: {"phase": "vloed"}. A list means
## any of its values.
@export var with: Dictionary = {}
@export_range(1, 200) var count := 1
## On: what happened before its turn counts too, so a team that is ahead gets
## its point at once.
@export var ahead := true
## Or: someone took a node in the web, beyond where their class starts.
@export var web_node := false
## The Agendaplek (its id) this is about. Without an event, someone has to get
## there.
@export var place := ""
## And with at least this speed, in metres a second.
@export_range(0.0, 40.0, 0.5) var speed := 0.0

@export_group("Dropped when")
## When this happens first the point is passed over without a word.
@export var dropped_by := ""
@export var dropped_with: Dictionary = {}
@export_range(1, 200) var dropped_count := 1

## For the core, which knows no text: an event is what makes it done.
var by_event: bool:
	get:
		return event != ""
