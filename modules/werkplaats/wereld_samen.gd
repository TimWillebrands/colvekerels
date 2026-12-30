extends RefCounted
## Where everybody in the session looks and what they have chosen, so that the others
## can see it. It passes this on and draws nothing, so a headless host needs it as well.
##
##   var together := Blikken.new(ctx, workshop)
##   together.mine = [file, eye, way, ids]
##   together.others() -> [{peer, name, colour, file, eye, way, chosen}]

const Context = preload("res://core/context.gd")
const Colours = preload("res://core/ui/colours.gd")

const STREAM := &"workshop.look"
const TIMES_A_SECOND := 10.0
## So many chosen things go over; more says no more.
const MOST := 40
## In the order in which people came, as the panels give them.
const COLOURS: Array[Color] = [Colours.ONE, Colours.TWO, Colours.THREE, Colours.FOUR, Colours.FIVE, Colours.SIX]

var mine: Array = ["", Vector3.ZERO, Vector3.FORWARD, []]

var _ctx: Context
var _workshop: Object
var _looks := {}     # peer -> what they said last


func _init(ctx: Context, workshop: Object) -> void:
	_ctx = ctx
	_workshop = workshop
	ctx.net.stream_up(STREAM, TIMES_A_SECOND, _say, _hear)
	ctx.net.stream_down(STREAM, TIMES_A_SECOND, _say_all, _hear_all)


func others() -> Array:
	var found: Array = []
	var people: Array = _workshop.people()
	for index in people.size():
		var peer: int = people[index]["peer"]
		if peer == _ctx.net.local_id() or not _looks.has(peer):
			continue
		var look: Array = _looks[peer]
		found.append({"peer": peer, "name": people[index]["name"], "colour": COLOURS[index % COLOURS.size()],
				"file": look[0], "eye": look[1], "way": look[2], "chosen": look[3]})
	return found


func _said() -> Array:
	return [mine[0], mine[1], mine[2], (mine[3] as Array).slice(0, MOST)]


func _say() -> PackedByteArray:
	return var_to_bytes(_said())


func _hear(peer: int, bytes: PackedByteArray, _tick: int) -> void:
	var said: Variant = bytes_to_var(bytes)
	if _is_look(said):
		_looks[peer] = said


func _say_all() -> PackedByteArray:
	_looks[_ctx.net.local_id()] = _said()
	return var_to_bytes(_looks)


func _hear_all(bytes: PackedByteArray, _tick: int) -> void:
	var said: Variant = bytes_to_var(bytes)
	if said is Dictionary:
		_looks = {}
		for peer: Variant in said:
			if peer is int and _is_look(said[peer]):
				_looks[peer] = said[peer]


static func _is_look(said: Variant) -> bool:
	return said is Array and said.size() == 4 and said[0] is String and said[1] is Vector3 and said[2] is Vector3 and said[3] is Array \
			and (said[3] as Array).size() <= MOST and (said[3] as Array).all(func(id: Variant) -> bool: return id is int)
