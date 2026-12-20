class_name Golf
extends Resource
## One wave: a few files of spirits, each with its own start delay. The wave
## is over when every spirit of it has been beaten or has reached the market.

## What the players read, e.g. "De eerste dieven".
@export var label := ""
## The files of spirits. They run side by side, each after its own delay.
@export var groups: Array[GolfGroep] = []
## How tough the spirits of this wave are: 1.5 gives each half as much hp again.
@export_range(0.1, 20.0, 0.05) var hp_scale := 1.0


## [{kind, count}] for one player, the counts of a kind added up.
func totals() -> Array[Dictionary]:
	var order: Array[String] = []
	var by_kind: Dictionary = {}
	for group in groups:
		if group == null:
			continue
		if not by_kind.has(group.kind):
			order.append(group.kind)
			by_kind[group.kind] = 0
		by_kind[group.kind] += group.count
	var out: Array[Dictionary] = []
	for kind in order:
		out.append({"kind": kind, "count": by_kind[kind]})
	return out
