extends RefCounted
## How often each player may do a thing that has to rest, such as a blast or a vault:
## so many at once, and after that one more every so many seconds. The count itself is
## the core's (slarp/beurten/). A module makes one for each such thing, calls tick()
## every physics tick, and asks and spends at `core`:
##
##   core.spend(peer, early) -> float   takes one and gives what is left; below 0, and
##                                      nothing taken, when there is none. `early`:
##                                      seconds it may come too soon
##   core.follow(peer, left)            a client: what the host says that is left
##   core.refill()                      everybody has all of them again
##   core.left(peer) -> float           2.5: two, and half of the next
##   core.most(peer) -> int
##   core.wait(peer) -> float           seconds until there is one
##   core.rest(peer) -> float           seconds that one takes

const Context = preload("res://core/context.gd")

var core := Kern.make(&"SlarpTurns")

var _ctx: Context
var _extra: StringName
var _sooner: StringName


## The bonuses of a player that change it: `extra` how many more at once, `sooner` how
## much sooner one comes back. Either may be empty.
func _init(ctx: Context, extra: StringName, sooner: StringName) -> void:
	_ctx = ctx
	_extra = extra
	_sooner = sooner


## `most` at once, and `seconds` for one to come back. The host counts for everybody,
## a client for its own player.
func tick(most: int, seconds: float, delta: float) -> void:
	core.set_rules(most, seconds)
	var rows := PackedFloat64Array()
	for peer: int in _ctx.net.ready_peers() if _ctx.net.is_host() else [_ctx.net.local_id()]:
		rows.append_array([peer, _ctx.bonus(peer, _extra), _ctx.bonus(peer, _sooner)])
	core.tick(rows, delta)
