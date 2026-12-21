class_name Gildeknoop
extends Resource
## One node of the team's tree in the aanwas module: the whole team pays team
## points for it and everyone gets it.

## What code and other players' games call it. Keep it short and stable.
@export var id := ""
## What the player reads.
@export var label := ""
## Exactly what the team gets, in plain Dutch.
@export_multiline var description := ""
## Team points it costs.
@export_range(0, 10) var cost := 1
## The id of the node that must be bought first, or empty.
@export var requires := ""
## The tower or building piece this node unlocks (its id), or empty. A tower
## or piece that some node unlocks is locked until that node is bought.
@export var unlocks := ""
## What the node grants the whole team through the "mods" service, as
## key -> bonus.
@export var mods: Dictionary = {}
