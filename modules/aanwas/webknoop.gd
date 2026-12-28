class_name Webknoop
extends Resource
## One node of the growth web in the aanwas module. A player holds the start
## node of their class for free and takes the others one point each, always
## next to a node they already hold. What it grants adds up with the rest.

## What code and other players' games call it. Keep it short and stable.
@export var id := ""
## What the player reads.
@export var label := ""
## Exactly what the player gets, in plain Dutch.
@export_multiline var description := ""
## What the node grants through the "mods" service, as key -> bonus.
@export var mods: Dictionary = {}
## What it changes on the doll of whoever takes it, as name -> amount, added up
## over all their nodes. The names are those of `trimmings` and `accents` on
## modules/kolvers/figuren/pop.tscn: a trimming ("ketel": 1) is worn from 1
## on, an accent ("armen": 0.1) makes a limb that much thicker, or leaner
## below 0. How many nodes somebody took shapes the doll by itself.
@export var shows: Dictionary[String, float] = {}
## Where the book draws it. The middle of the web is (0, 0); one unit is one
## pixel at the book's normal zoom.
@export var position := Vector2.ZERO
## The ids of the nodes it is joined to. One side of a link is enough: the
## link holds both ways.
@export var links: PackedStringArray = []
## "klein" a modest bonus, "groot" one strong bonus, "meester" a keystone at
## the edge that changes a rule, "start" where a class begins (never taken,
## only given).
@export_enum("klein", "groot", "meester", "start") var size := "klein"
## For a start node: the id of the class that begins here. Empty otherwise.
@export var start_for := ""
