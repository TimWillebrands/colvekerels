class_name Groeipad
extends Resource
## One path a player grows along: dealing damage, building or getting around.
## Steps are taken in order, one point each.

## What code and other players' games call it. Keep it short and stable.
@export var id := "slag"
## What the player reads.
@export var label := ""
## What the path is about, in one or two plain Dutch sentences.
@export_multiline var description := ""
@export var steps: Array[Groeistap] = []
