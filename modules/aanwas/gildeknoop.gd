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
## The nodes that lead to this one, by id: `requires` and all of `requires_any`.
## `needs` says how many of them must be bought. None at all: open from the start.
@export var requires := ""
@export var requires_any: PackedStringArray = []
## How many of those must be bought first. 1: any one. As many as there are: all.
## In between it makes a fusion: 2 of [vuurbaak, weerhaken, snelle_pezen], where the
## last two exclude each other, is the vuurbaak and either of the two. Never more
## than the choices leave to be bought (tests/aanwas_module.gd looks).
@export_range(1, 12) var needs := 1
## Nodes with the same word here exclude each other: buying one closes the
## others until the run is over. Empty: no choice.
@export var keuze := ""
## Which of the chains it belongs to; the book draws one column for each.
@export var keten := ""
## Where the book draws it: x to the right, y down, one step per node.
@export var position := Vector2.ZERO
## The tower or building piece this node unlocks (its id), or empty. A tower
## or piece that some node unlocks is locked until that node is bought.
@export var unlocks := ""
## More things it unlocks, for a node that opens several.
@export var unlocks_more: PackedStringArray = []
## What the node grants the whole team through the "mods" service, as
## key -> bonus.
@export var mods: Dictionary = {}
