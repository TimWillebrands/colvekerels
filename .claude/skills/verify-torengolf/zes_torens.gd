extends "res://core/module.gd"
## A stand-in for verify-torengolf: three more towers in the group Torens, so
## that the build wheel shows a group of six kinds in a window. A scenario adds
## it with the line
##   # args: --with=zes:res://.claude/skills/verify-torengolf/zes_torens.gd
## (see scenarios/bouwwiel_zes.txt). It stands between everyone and the real
## "towers" service: kinds() lists the real kinds and three that build
## nothing; select(), selected() and count() go to the real module, except
## that taking up a stand-in only remembers it. Only to look at the wheel.

## The three made-up towers, after the real ones. Long names on purpose.
const EXTRA: Array[Dictionary] = [
	{"id": "proef_kanon", "label": "Kaaskanon", "description": "Een stand-in: bouwt niets.", "cost": 90, "unlocked": true},
	{"id": "proef_klok", "label": "Klokkentoren", "description": "Een stand-in: bouwt niets.", "cost": 120, "unlocked": false},
	{"id": "proef_brug", "label": "Ophaalbrugtoren", "description": "Een stand-in met een lange naam en een lange uitleg, om te zien dat het tekstblok naast het wiel die netjes afbreekt.", "cost": 400, "unlocked": true},
]


class ZesTorens extends RefCounted:
	var real: Object
	var chosen := ""

	func kinds() -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		out.assign(real.kinds())
		for extra in EXTRA:
			var kind := extra.duplicate()
			kind["category"] = &"torens"
			kind["base_cost"] = kind["cost"]
			out.append(kind)
		return out

	func select(kind: String) -> void:
		var made_up := EXTRA.any(func(extra: Dictionary) -> bool: return extra["id"] == kind)
		chosen = kind if made_up else ""
		real.select("" if made_up else kind)

	func selected() -> String:
		return chosen if chosen != "" else str(real.selected())

	func count() -> int:
		return int(real.count())


func _module_start() -> void:
	var real := ctx.service(&"towers")
	if real == null:
		push_error("[zes_torens] there is no towers service to stand in front of")
		return
	var stand_in := ZesTorens.new()
	stand_in.real = real
	ctx.provide(&"towers", stand_in)
