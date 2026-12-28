class_name Schijnwedstrijd
extends Resource
## A match that is not played but told: how many spirits are out and how many
## have got through, from its first second to its last. The music room
## sends it over the bus as the events a real match would send
## (naspeler.gd), so the music hears no difference.
##
## Both curves run over the whole match: 0 is its start, 1 its end.

## What its button says.
@export var label := ""
## What it is meant to try; the button's tooltip.
@export_multiline var note := ""
## How long the whole match takes at x1.
@export_range(5.0, 1200.0, 1.0, "suffix:s") var seconds := 150.0
@export_range(1, 30) var waves := 6
@export var won := true

@export_group("Waves")
## The share of the match before the first ebb, when nothing has begun.
@export_range(0.0, 0.5, 0.01) var start_share := 0.04
## How much of the time of a wave is ebb; the rest is its flood.
@export_range(0.0, 0.95, 0.01) var ebb_share := 0.3

@export_group("Spirits")
## Spirits out at that moment.
@export var spirits: Curve
## Spirits that have got through by that moment, counted from the start, so
## this one never goes down.
@export var leaks: Curve
@export_range(1, 200) var lives := 20
## What one that gets through takes with it.
@export_range(1, 20) var steals := 1


func spirits_at(moment: float) -> int:
	return maxi(roundi(spirits.sample(moment)), 0) if spirits != null else 0


func leaks_at(moment: float) -> int:
	return maxi(floori(leaks.sample(moment) + 0.001), 0) if leaks != null else 0
