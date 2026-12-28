extends "res://core/module.gd"
## Building out over the bog: decks, ramps, ziplines, launchers, stairs and
## ladders that join at their sockets. Take up a piece (select(), which the
## build menu calls): a see-through ghost of it glides to where it would go,
## green where it may stand, red with the reason where not, and the socket it
## would join lights up. Aim at a deck's
## edge and the next deck lies flush against it; aim at its middle and the next
## one stacks on top; aim near the edge of a square (or any level piece in
## group "aanleg") and it stands on the spot there, ready to build out from;
## aim at a tower's side or a house's door and it lies flush against that;
## aim at open ground and it lands on a grid, or, for a kind with `pull` (the
## glijbanen), joins a free end that one of its own ends would nearly touch. A kind that may stretch (the
## vlonder) placed between two things that almost fit, such as a row built
## toward a tower off the grid, stretches a little to join both (`rek`,
## passen.gd): its ghost says "op maat gemaakt" and both sockets light up.
## A kind that is drawn out (bouwstuk.gd `drawn`: the glijbaan) takes two
## clicks. The first sets where it begins: its end on the free socket aimed
## at, or on the ground there; until then the ghost is its shortest self. The
## second sets where it ends: the ghost follows the aim, as long as the kind's
## Stretching limits allow, its far end on a free socket by the aimed spot or
## that the look passes, and else level with its beginning; the wheel moves
## the far end up or down. Its label says how long it is and what that costs.
## In build mode the free spots and edges near you that are not on a piece
## light up. Left mouse places (and
## stays in build mode), R turns a quarter, the mouse wheel tries the other ways it
## fits (on open ground, where there is one, it turns the piece by the kind's
## turn_step instead; while a piece is drawn out it moves the far end up or
## down), right mouse steps back. X removes the piece you look at.
##
## The kinds are scenes in `pieces` (vlonder.tscn, glijbaan.tscn,
## tokkelbaan.tscn, springplank.tscn, glijbaan_afdaling, glijbaan_bocht,
## glijbaan_aanloop, trap and ladder), in the order the build menu lists them
## within a group; each root extends bouwstuk.gd and holds its sockets
## (aansluiting.gd). Any node in the scene tree with a socket under it offers
## a join the same way: a placed piece, a tower, a house, a level node
## (sockets()). How pieces join is in passen.gd. A piece appears at once;
## there is no build time.
##
## A piece may cross a road (`Pad`) high above it: no solid part of it that is
## over the road, seen from above, may be lower than `road_clearance` above
## it, so spirits walk under. On the road the reason is "Niet op de weg",
## higher up but not high enough "Te laag boven de weg". Each pole of a
## zipline is held to the same; its rope may cross a road at any height. The
## posts under a model are looks only and do not count.
##
## Pieces are a host-owned set that every peer and late joiner sees. Any peer
## asks; the host checks again and builds or denies. A set item holds kind,
## xf, xf2, rek, by and paid, and fixed for a piece that nobody may remove.
##
## A level can hold pieces that stand from the start: for every node in level
## group "bouwwerk" (a `Bouwwerk`: its `kind`, its place and, for a two-point
## piece, its far_end()) the host stands that piece when the level loads and
## again after "match.reset". Nobody built it (by 0, paid 0), so it is not
## announced, costs nothing, needs no unlock and is held to no rule of where
## a piece may stand. Players join theirs to it and may remove it, unless the
## node says `fixed`: then the host answers "Dit hoort bij het huis" and X
## does not offer it.
##
## Riding (local, each peer for its own kolver): a kolver in the air catches a
## zipline's rope when the rope is within reach (on its way up from up to
## `grab_below` under it, otherwise when its hands pass the rope) and hangs
## from it while rit.gd carries it (kolvers.carry_local). Walking under a rope
## does not catch it. A kolver that comes into a launcher's `Veer` area is
## thrown up (kolvers.launch_local, cancel_fall). The numbers are on the
## pieces: tokkelbaan.gd and springplank.gd. Every peer draws a strap from
## each rider's hands to the rope and makes the launcher's board kick.
## A kolver in a ladder's `Klim` area takes hold when it walks or pushes
## toward the ladder, or is in the air looking at it, and klim.gd carries it up
## and down the ladders hung in one column (kolvers.carry_local; numbers in ladder.gd).
## Others see a climber through the kolvers' own position sync; climbing
## sends nothing. A trap is a ramp to walk on and needs no code.
##
## Uses "kolvers" (aim, positions), "arena" (markers pad, bouwverbod with
## forbids_pieces, aanleg with sockets()), "mods"
## (bonuses), "treasury" (coins, spend, add) and "progress" (unlocked). Every
## one of them may be missing.
##
## Service "structures":
##   kinds() -> Array[Dictionary]   [{id, label, description, category, cost, base_cost, unlocked, icon}]
##                                  cost: what the local player pays (for a drawn kind: at the
##                                  length the scene made it)
##   select(kind) / selected()      local build mode; "" leaves it
##   snap(kind, aim, turns := 0, variant := 0, fine := 0) -> {xf, on_socket, ok, reason, rek}
##                                  where the piece would go for an aim {origin, dir}
##                                  (from kolvers.local_aim()), judged for the local player;
##                                  variant: mouse wheel notches at a socket, fine: on open ground;
##                                  rek: how it stretches to close a gap (passen.gd), or null
##   begin(kind, aim, turns := 0, variant := 0) -> {xf, rek, on_socket, ok, reason, begin}
##                                  where a drawn kind would begin for an aim, as its shortest
##                                  self: on the free socket aimed at (on_socket) or on the
##                                  ground; `begin` is what draw() takes
##   draw(kind, begin, aim, lift := 0) -> {xf, rek, on_socket, ok, reason, length, cost, lift}
##                                  the piece drawn out from `begin` to an aim; on_socket: its
##                                  far end joins a socket; lift: notches the far end is moved
##                                  up (what it came to); build it with request_build(kind, xf, null, rek)
##   hand_keys() -> {place, turn, wheel, back}   a Dutch word for what each key does now with
##                                  the piece in hand; "" for a key that does nothing
##   placing() -> {kind, step, ok, reason, cost, length, joins, turn, end}   what the local
##                                  player's ghost shows now; {} when not building. step 1:
##                                  aiming the piece, its first end or its beginning, 2: its
##                                  second end; cost: for the piece as the ghost has it;
##                                  length: of the line between the sockets of a drawn or
##                                  stretched one, else 0; joins: how many sockets the ghost would join
##                                  (0, 1 or 2); turn: degrees the far face of a drawn piece
##                                  is turned (it heads off half as far), and end: where its
##                                  far socket is, null for a piece that is not drawn
##   join(own, aim) -> {xf, target} or {}   where something with sockets `own`
##                                  (in its own space; a tower) joins the free
##                                  socket near an aim; {} when none is near
##   request_build(kind, xf, xf2 = null, rek = null)   any peer; xf2 is the second end of a
##                                  two-point piece, rek the stretch snap gave; the host checks again
##   request_remove(id)             any peer; refunds `refund` of what was paid
##   can_place(kind, xf, xf2 = null, rek = null) -> {ok, reason}   for the local player; reason is Dutch
##   ids() -> Array[int], count() -> int
##   info(id) -> {id, kind, xf, xf2, rek, by, paid}
##   line(id) -> {a: Vector3, b: Vector3}   the rope of a two-point piece, top to top; {} otherwise
##   riding() -> int                the line the local kolver rides, or -1
##   hint() -> String               a short Dutch line for the screen about
##                                  riding (under a rope, on a rope) or the
##                                  keys on a ladder, or ""
## Bus, every peer: emits "structure.built" {id, kind, pos, by},
##   "structure.removed" {id, kind, pos, refund, by},
##   "structure.grabbed" {id, by} and "structure.released" {id, by} (a rider
##   caught or left a rope), "structure.launched" {id, pos, by}. Local only:
##   "structure.denied" {kind, reason}, "structures.mode" {kind}. Leaves build
##   mode on "towers.mode" with a kind. Reacts to "match.reset" (the host
##   removes every piece; no refund).
## Mods read, owner = the builder: bouwsel.korting (fraction off the cost),
##   bouwsel.bereik (fraction more reach). Owner = the rider: tokkel.haak
##   (above 0: forward and back drive you along the rope), tokkel.snelheid
##   (fraction on the hook's speed), springplank.kracht (fraction on the
##   launch speed).
## Net: set "bouwsels"; events bouwsels:build, bouwsels:remove (to the host),
##   bouwsels:denied (to one peer), bouwsels:removed (to everyone);
##   bouwsels:grab, bouwsels:let_go, bouwsels:launch (to the host) and
##   bouwsels:grabbed, bouwsels:released, bouwsels:launched (to everyone).
## --bouwsels-unlocked treats every piece as unlocked (verification runs).
## Every piece body carries meta "structure_id", and so does a ladder's Klim
## area, which lies on the WORLD layer: X looks for areas too.
## Keys: X (bouwsels_weg), and in build mode left and right mouse
##   (bouwsels_plaats, bouwsels_terug), R (bouwsels_draai) and the mouse wheel (at a
##   socket the other ways the piece fits, on open ground turn_step degrees a
##   notch, drawing a piece out lift_step metres a notch), which it swallows so
##   no stroke, blast or stroke change goes off.
##   Choosing a kind is the build menu's.

const InputUtil = preload("res://core/input_util.gd")
const Pad = preload("res://core/pad.gd")
const Layers = preload("res://core/layers.gd")
const ReplicatedSet = preload("res://core/net/replicated_set.gd")
const Aansluiting = preload("res://modules/bouwsels/aansluiting.gd")
const Bouwstuk = preload("res://modules/bouwsels/bouwstuk.gd")
const Klim = preload("res://modules/bouwsels/klim.gd")
const Ladder = preload("res://modules/bouwsels/ladder.gd")
const Opschrift = preload("res://sfeer/papier/opschrift.gd")
const Passen = preload("res://modules/bouwsels/passen.gd")
const Rit = preload("res://modules/bouwsels/rit.gd")
const Springplank = preload("res://modules/bouwsels/springplank.gd")
const Tokkelbaan = preload("res://modules/bouwsels/tokkelbaan.gd")

## The level group of pieces that stand from the start (`Bouwwerk`).
const LEVEL_GROUP := &"bouwwerk"
## A piece refused over a road with a part lower than this above it, in
## metres, stands on the road; a higher one hangs too low over it.
const ON_ROAD := 1.0

## Where the local player is in placing a piece.
enum Stap {
	UIT,      ## not building
	RICHTEN,  ## aiming the piece (or the first end of a two-point piece)
	TWEEDE,   ## aiming the second end; the first stands at _first, or a drawn piece begins at _begin
}

## The piece kinds, in the order the build menu lists them. Each is a scene
## whose root extends bouwstuk.gd.
@export var pieces: Array[PackedScene] = []

@export_group("Joining")
## How close to a free socket the aimed spot must be to join it, in metres.
@export_range(0.2, 5.0, 0.05) var snap_radius := 1.5
## How close the line of sight must pass a free socket to join it, in
## metres. Of the sockets it passes, the one furthest along wins.
@export_range(0.0, 3.0, 0.05) var sight_radius := 0.75
## A look that crosses out over a free edge (anywhere along the edge's
## width) joins it when it passes no more than this many metres above it.
@export_range(0.0, 10.0, 0.1) var sight_height := 2.5
## Away from sockets a piece lands on a world grid of this many metres.
@export_range(0.25, 8.0, 0.25) var grid := 2.0
## A kind that may stretch (bouwstuk.gd, Stretching) reaches a free socket
## past its far side only when that socket faces back at it within this many
## degrees: a tower turned a little still takes a deck's far edge.
@export_range(0.0, 45.0, 1.0) var stretch_angle := 20.0

@export_group("Where a piece may stand")
## How high above a road (`Pad`) every solid part of a piece over it must be,
## in metres, so what walks the road passes under. The tallest spirit, the
## bullebak, is 2.45 m and its health bar reaches 2.9 m. Decks rise a metre a
## level, their planks 0.35 m above their foot: at 3 a row may cross at the
## height of the fourth deck of a stack. To forbid building over roads
## altogether, set it higher than anyone builds, such as 100.
@export_range(0.0, 100.0, 0.05, "or_greater") var road_clearance := 3.0
## How far from the builder a piece may be placed, in metres.
@export_range(1.0, 40.0, 0.5) var reach := 7.0
## Extra metres the host allows, because it sees a client's kolver a moment late.
@export_range(0.0, 10.0, 0.1) var reach_slack := 2.0
## A piece's shapes are shrunk by this many metres before checking that
## nothing stands where it would, so pieces may touch.
@export_range(0.0, 0.3, 0.005) var overlap_margin := 0.05
## The most pieces that may stand at once.
@export_range(1, 2000) var max_pieces := 200

@export_group("Removing")
## The share of what was paid that removing gives back.
@export_range(0.0, 1.0, 0.05) var refund := 0.5

@export_group("Placing feel")
## How quickly the ghost glides to its place (per second). Higher is snappier.
@export_range(1.0, 60.0, 0.5) var ghost_glide := 18.0
## How far the aim looks for something to build on, in metres.
@export_range(5.0, 200.0, 1.0) var aim_distance := 60.0
@export var ok_color := Color("8fb84a")
@export var bad_color := Color("c8372d")
## The socket the ghost would join.
@export var socket_color := Color("ffe08a")
## In build mode, free sockets within this many metres that are not on a
## piece (the spots along a square's edge, the sides of towers, a house's
## door) light up softly where the chosen kind fits: where a way out can
## start. A spot shows as a ring, an edge as a bar along it. 0 shows none.
@export_range(0.0, 60.0, 0.5) var spot_light_range := 14.0

var _set: ReplicatedSet
var _kinds: Dictionary = {}  # id -> {scene, proto, sockets, shapes, tests, corners, hulls, points}
var _order: Array[String] = []
var _pieces: Dictionary = {}  # id -> Bouwstuk
var _from_level: Array[int] = []  # host: the pieces the level asked for
var _sockets: Array[Dictionary] = []
var _holders: Dictionary = {}  # a socket's `piece` -> the node that owns it
## The Aansluiting.revision _sockets was gathered at; -1 gathers again.
var _sockets_at := -1

var _stap := Stap.UIT
var _kind := ""
var _first := Transform3D()
var _turns := 0
var _variant := 0  # wheel notches while the piece joins a socket
var _fine := 0     # wheel notches while it stands on open ground: turn_step each
var _begin: Dictionary = {}  # where the drawn piece in hand begins (_begun): {xf, own, joined, skip, at}
var _lift := 0     # wheel notches while a piece is drawn out: lift_step up each

var _ghost: Bouwstuk
var _ghost_material: StandardMaterial3D
var _ghost_label: Label3D
var _ghost_socket: MeshInstance3D
var _ghost_socket_far: MeshInstance3D  # the socket a stretched ghost's far end reaches
var _ghost_rek: Variant = null  # the rek the ghost is stretched by now
var _ghost_far := Transform3D()
var _ghost_fresh := true
var _pick: Dictionary = {}     # the candidate the ghost shows: {xf, on_socket, target, own}
var _verdict: Dictionary = {}  # {ok, reason} for _pick
var _aimed := -1
var _aimed_label: Label3D
var _spot_lights: Array[MeshInstance3D] = []
var _lit := 0  # how many of _spot_lights show now
var _ring_mesh: TorusMesh  # what a lit spot looks like
var _bar_mesh: BoxMesh     # what a lit edge looks like, one metre long
var _open_spots: Dictionary = {}  # "kind index" -> whether a piece of kind fits on level socket index

var _all_unlocked := false
## Seconds of physics since the start: what cooldowns count in.
var _clock := 0.0
## The local kolver's ride, or null.
var _rit: Rit
## Line id -> _clock when the local kolver may catch that rope again.
var _regrab: Dictionary = {}
## _clock when the local kolver may be launched again.
var _launch_ready := 0.0
## The local kolver's climb, or null.
var _klim: Klim
## _clock when the local kolver may take hold of a ladder again.
var _climb_ready := 0.0
## Every peer: who rides which line, peer id -> line id.
var _riders: Dictionary = {}
var _straps: Dictionary = {}  # peer id -> MeshInstance3D


func _module_setup() -> void:
	InputUtil.ensure_key(&"bouwsels_weg", KEY_X)
	InputUtil.ensure_key(&"bouwsels_draai", KEY_R)
	InputUtil.ensure_mouse(&"bouwsels_plaats", MOUSE_BUTTON_LEFT)
	InputUtil.ensure_mouse(&"bouwsels_terug", MOUSE_BUTTON_RIGHT)
	InputUtil.ensure_pad(&"bouwsels_weg", JOY_BUTTON_X)
	InputUtil.ensure_pad(&"bouwsels_draai", JOY_BUTTON_X)
	InputUtil.ensure_pad(&"bouwsels_plaats", Pad.TRIGGER_RIGHT)
	InputUtil.ensure_pad(&"bouwsels_terug", Pad.TRIGGER_LEFT)
	# What the mouse wheel does: a notch up, a notch down.
	InputUtil.ensure_pad(&"bouwsels_op", JOY_BUTTON_DPAD_RIGHT)
	InputUtil.ensure_pad(&"bouwsels_neer", JOY_BUTTON_DPAD_LEFT)
	for scene in pieces:
		if scene == null:
			continue
		var made := scene.instantiate() as Bouwstuk
		if made == null:
			push_error("[bouwsels] the root of %s does not extend bouwstuk.gd" % scene.resource_path)
			continue
		var shapes := made.shapes()
		_kinds[made.id] = {
			"scene": scene, "proto": made, "sockets": made.sockets(), "shapes": shapes,
			"tests": _shrunk_shapes(shapes), "corners": _corners(shapes), "hulls": _hulls(made, shapes), "points": _shape_points(shapes),
		}
		_order.append(made.id)
	_set = ctx.net.create_set(&"bouwsels", _on_spawn, _on_despawn, _refresh)
	ctx.net.on_event(&"bouwsels:build", _host_on_build)
	ctx.net.on_event(&"bouwsels:remove", _host_on_remove)
	ctx.net.on_event(&"bouwsels:denied", _on_denied)
	ctx.net.on_event(&"bouwsels:removed", _on_removed)
	ctx.net.on_event(&"bouwsels:grab", _host_on_ride.bind(&"bouwsels:grabbed"))
	ctx.net.on_event(&"bouwsels:let_go", _host_on_ride.bind(&"bouwsels:released"))
	ctx.net.on_event(&"bouwsels:launch", _host_on_launch)
	ctx.net.on_event(&"bouwsels:grabbed", _on_grabbed)
	ctx.net.on_event(&"bouwsels:released", _on_released)
	ctx.net.on_event(&"bouwsels:launched", _on_launched)
	_all_unlocked = ctx.args.has("bouwsels-unlocked")
	ctx.bus.on(&"match.reset", _on_reset)
	ctx.bus.on(&"arena.loaded", func(_data: Dictionary) -> void:
		_sockets_at = -1
		_stand_level_pieces())
	ctx.bus.on(&"towers.mode", func(data: Dictionary) -> void:
		if str(data.get("kind", "")) != "":
			select(""))
	ctx.provide(&"structures", self)


func _module_teardown() -> void:
	for kind: String in _kinds:
		((_kinds[kind] as Dictionary)["proto"] as Node).free()
	_kinds.clear()


# --- service ---------------------------------------------------------------

func kinds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var me := ctx.net.local_id()
	for kind in _order:
		var proto := _proto(kind)
		out.append({
			"id": kind,
			"label": proto.label,
			"description": proto.description,
			"category": proto.category,
			"cost": cost_for(kind, me),
			"base_cost": proto.cost,
			"unlocked": _unlocked(kind),
			"icon": proto.icon,
		})
	return out


func select(kind: String) -> void:
	if kind != "" and not _kinds.has(kind):
		return
	if kind != "" and not _unlocked(kind):
		ctx.bus.emit(&"structure.denied", {"kind": kind, "reason": "Nog op slot"})
		kind = ""
	if kind == _kind:
		return
	_kind = kind
	_stap = Stap.RICHTEN if kind != "" else Stap.UIT
	_turns = 0
	_variant = 0
	_fine = 0
	_begin = {}
	_lift = 0
	_rebuild_ghost()
	ctx.bus.emit(&"structures.mode", {"kind": _kind})


func selected() -> String:
	return _kind


func snap(kind: String, aim: Dictionary, turns := 0, variant := 0, fine := 0) -> Dictionary:
	if not _kinds.has(kind) or aim.is_empty():
		return {"xf": Transform3D(), "on_socket": false, "ok": false, "reason": "Onbekend bouwsel"}
	var pick := _candidate(kind, aim, turns, variant, fine, true)
	if pick.is_empty():
		return {"xf": Transform3D(), "on_socket": false, "ok": false, "reason": "Hier is geen grond"}
	var verdict := _evaluate(kind, pick["xf"], null, ctx.net.local_id(), 0.0, pick.get("rek"))
	return {"xf": pick["xf"], "on_socket": pick["on_socket"], "ok": verdict["ok"], "reason": verdict["reason"], "rek": pick.get("rek")}


func begin(kind: String, aim: Dictionary, turns := 0, variant := 0) -> Dictionary:
	if not _kinds.has(kind) or aim.is_empty() or not _proto(kind).drawn:
		return {"xf": Transform3D(), "rek": null, "on_socket": false, "ok": false, "reason": "Onbekend bouwsel", "begin": {}}
	var pick := _begun(kind, aim, turns, variant, true)
	if pick.is_empty():
		return {"xf": Transform3D(), "rek": null, "on_socket": false, "ok": false, "reason": "Hier is geen grond", "begin": {}}
	var verdict := _judged(kind, pick)
	return {"xf": pick["xf"], "rek": pick["rek"], "on_socket": pick["on_socket"], "ok": verdict["ok"], "reason": verdict["reason"], "begin": pick["begin"]}


func draw(kind: String, from: Dictionary, aim: Dictionary, lift := 0) -> Dictionary:
	var pick := {} if not _kinds.has(kind) or from.is_empty() or aim.is_empty() else _drawn_out(kind, from, aim, lift)
	if pick.is_empty():
		return {"xf": Transform3D(), "rek": null, "on_socket": false, "ok": false, "reason": "Onbekend bouwsel", "length": 0.0, "cost": 0, "lift": 0}
	var verdict := _judged(kind, pick)
	return {
		"xf": pick["xf"], "rek": pick["rek"], "on_socket": int(pick["far"]) >= 0, "ok": verdict["ok"], "reason": verdict["reason"],
		"length": pick["length"], "cost": cost_for(kind, ctx.net.local_id(), pick["rek"]), "lift": pick["lift"],
	}


func placing() -> Dictionary:
	if _stap == Stap.UIT:
		return {}
	var rek: Variant = _pick.get("rek")
	var joins := 0
	for key: String in ["target", "far"]:
		joins += 1 if int(_pick.get(key, -1)) >= 0 else 0
	if _pick.has("begin") and bool((_pick["begin"] as Dictionary)["joined"]) and int(_pick.get("target", -1)) < 0:
		joins += 1
	return {
		"kind": _kind, "step": 2 if _stap == Stap.TWEEDE else 1, "ok": bool(_verdict.get("ok", false)),
		"reason": str(_verdict.get("reason", "")), "cost": cost_for(_kind, ctx.net.local_id(), rek),
		"length": float(_pick["length"]) if _pick.has("length") else _proto(_kind).length(rek), "joins": joins,
		"turn": rad_to_deg(float((rek as Dictionary).get("turn", 0.0))) if rek != null else 0.0, "end": _pick.get("end"),
	}


func hand_keys() -> Dictionary:
	var proto := _proto(_kind)
	if proto == null or _stap == Stap.UIT:
		return {}
	if proto.drawn:
		if _stap == Stap.TWEEDE:
			return {"place": "eind", "turn": "", "wheel": "hoger of lager", "back": "terug"}
		return {"place": "begin", "turn": "", "wheel": "", "back": "wegleggen"}
	return {"place": "plaatsen", "turn": "draaien", "wheel": "anders passen", "back": "terug" if _stap == Stap.TWEEDE else "wegleggen"}


## Where something with sockets `own` (in its own space, such as a tower's)
## joins for an aim {origin, dir, yaw}: {xf, target}, with one of `own` on the
## free socket within snap_radius of the aimed spot that it fits, or {} when
## no socket is near. Only the aimed spot counts: a look out over a deck's
## edge to somewhere far beyond does not join it (that is for pieces). Not
## held to the reach for pieces; the asker judges where it may stand.
func join(own: Array[Dictionary], aim: Dictionary) -> Dictionary:
	if own.is_empty() or aim.is_empty():
		return {}
	var no_edges: Array[Dictionary] = []
	var spot: Variant = _aimed_spot(aim, false, no_edges)
	if spot == null:
		return {}
	var found := Passen.candidates(own, sockets(), {"point": spot, "yaw": float(aim.get("yaw", 0.0))}, 0, 0,
		{"snap_radius": snap_radius, "ground": func(_x: float, _z: float) -> float: return NAN})
	if found.is_empty() or not found[0]["on_socket"]:
		return {}
	return {"xf": found[0]["xf"], "target": found[0]["target"]}


func request_build(kind: String, xf: Transform3D, xf2: Variant = null, rek: Variant = null) -> void:
	ctx.net.send_to_host(&"bouwsels:build", {"kind": kind, "xf": xf, "xf2": xf2, "rek": rek})


func request_remove(id: int) -> void:
	ctx.net.send_to_host(&"bouwsels:remove", {"id": id})


func can_place(kind: String, xf: Transform3D, xf2: Variant = null, rek: Variant = null) -> Dictionary:
	return _evaluate(kind, xf, xf2, ctx.net.local_id(), 0.0, rek)


func ids() -> Array[int]:
	var out: Array[int] = []
	for id: int in _pieces:
		out.append(id)
	return out


func count() -> int:
	return _pieces.size()


func info(id: int) -> Dictionary:
	if not _pieces.has(id) or not _set.items.has(id):
		return {}
	var data: Dictionary = _set.items[id]
	return {
		"id": id, "kind": str(data["kind"]), "xf": data["xf"], "xf2": data.get("xf2"), "rek": data.get("rek"),
		"by": int(data.get("by", 0)), "paid": int(data.get("paid", 0)),
	}


func line(id: int) -> Dictionary:
	var data: Dictionary = info(id)
	if data.is_empty() or data["xf2"] == null:
		return {}
	var proto := _proto(data["kind"])
	return {"a": (data["xf"] as Transform3D) * proto.line_point, "b": (data["xf2"] as Transform3D) * proto.line_point}


func riding() -> int:
	return _rit.id if _rit != null else -1


func hint() -> String:
	if _klim != null:
		return "W: omhoog  ·  S: omlaag  ·  Spatie: afspringen  ·  Ctrl: loslaten"
	if _rit != null:
		var keys := "Spatie: afspringen  ·  Ctrl: loslaten"
		return keys + "  ·  W/S: haak" if _rit.hook > 0.0 else keys
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not kolvers.has_method("motion_local"):
		return ""
	var motion: Dictionary = kolvers.motion_local()
	if motion.is_empty() or not motion["on_floor"] or kolvers.carried_local():
		return ""
	var near := _rope_near(motion["pos"])
	if not near.is_empty() and float(near["gap"]) <= (near["piece"] as Tokkelbaan).grab_below:
		return "Spring om de kabel te grijpen"
	return ""


## What a kind costs this peer, after their discount; stretched by `rek`
## what that length costs (bouwstuk.gd price()).
func cost_for(kind: String, peer: int, rek: Variant = null) -> int:
	var proto := _proto(kind)
	if proto == null:
		return 0
	var discount := clampf(_mod(peer, &"bouwsel.korting"), 0.0, 0.9)
	return maxi(roundi(proto.price(rek) * (1.0 - discount)), 0)


## How far this peer may build, in metres.
func reach_for(peer: int) -> float:
	return reach * maxf(1.0 + _mod(peer, &"bouwsel.bereik"), 0.1)


## Every socket in the world, each marked taken or not (see passen.gd): the
## spots of level pieces in group "aanleg" and every Aansluiting in the scene
## tree, under a placed piece, a tower, scenery or a level node. `piece` says
## whose it is: a placed piece's id, or a negative number of its own for any
## other owner (an aanleg node, or the socket's parent). Gathered again when
## a socket enters or leaves the tree, or a level loads.
func sockets() -> Array[Dictionary]:
	if _sockets_at == Aansluiting.revision:
		return _sockets
	_sockets_at = Aansluiting.revision
	_sockets = []
	_holders = {}
	_open_spots.clear()
	var owners: Dictionary = {}  # owner node -> its negative key
	var arena := ctx.service(&"arena")
	for node: Node in (arena.markers(&"aanleg") if arena != null else []):
		if not node.has_method("sockets"):
			continue
		owners[node] = -1 - owners.size()
		_holders[owners[node]] = node
		for socket: Dictionary in node.sockets():
			var found := socket.duplicate()
			found["piece"] = owners[node]
			if not found.has("base"):
				found["base"] = (socket["xf"] as Transform3D).basis
			_sockets.append(found)
	for node in get_tree().get_nodes_in_group(Aansluiting.GROUP):
		var socket := node as Aansluiting
		var holder := socket.get_parent() as Node3D
		if holder == null:
			continue
		var key: int
		if holder is Bouwstuk and (holder as Bouwstuk).structure_id >= 0:
			key = (holder as Bouwstuk).structure_id
		else:
			if not owners.has(holder):
				owners[holder] = -1 - owners.size()
			key = owners[holder]
		_holders[key] = holder
		var found := socket.describe(socket.global_transform)
		found["piece"] = key
		found["base"] = holder.global_basis
		_sockets.append(found)
	Passen.mark_taken(_sockets)
	return _sockets


func debug_text() -> String:
	var mode := ""
	if _stap != Stap.UIT:
		mode = " placing %s%s" % [_kind, " (second end)" if _stap == Stap.TWEEDE else ""]
	return "structures: %d%s" % [_pieces.size(), mode]


func _proto(kind: String) -> Bouwstuk:
	var entry: Dictionary = _kinds.get(kind, {})
	return entry.get("proto") as Bouwstuk


## How far a kind may stretch (bouwstuk.gd stretch_limits()), with `angle`:
## this module's stretch_angle, which a turned far face may go past its bend.
func _limits(kind: String) -> Dictionary:
	var limits := _proto(kind).stretch_limits()
	limits["angle"] = stretch_angle
	return limits


func _mod(owner_id: int, key: StringName) -> float:
	var mods := ctx.service(&"mods")
	if mods == null or not mods.has_method("total"):
		return 0.0
	return float(mods.total(owner_id, key))


func _unlocked(kind: String) -> bool:
	var proto := _proto(kind)
	if proto == null:
		return false
	if proto.unlocked_from_start or _all_unlocked:
		return true
	var progress := ctx.service(&"progress")
	if progress == null or not progress.has_method("unlocked"):
		return true
	return bool(progress.unlocked(kind))


# --- where a piece may stand -------------------------------------------------

## {ok, reason} for a piece of `kind` at xf (and its second end at xf2),
## stretched by `rek`, built by `peer`. `slack` widens the reach.
func _evaluate(kind: String, xf: Transform3D, xf2: Variant, peer: int, slack: float, rek: Variant = null) -> Dictionary:
	if not _kinds.has(kind):
		return _no("Onbekend bouwsel")
	var entry := _shaped(kind, rek)
	var proto: Bouwstuk = entry["proto"]
	if not _unlocked(kind):
		return _no("Nog op slot")
	var treasury := ctx.service(&"treasury")
	if treasury != null and treasury.has_method("coins") and int(treasury.coins()) < cost_for(kind, peer, rek):
		return _no("Te weinig duiten")
	if _pieces.size() >= max_pieces:
		return _no("Er staan al genoeg bouwsels")
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null:
		var seen: Variant = kolvers.position_of(peer)
		if seen is Vector3 and _nearest(entry, xf, seen) > reach_for(peer) + slack:
			return _no("Te ver weg")
	var reason := _spot(entry, xf, peer)
	if reason == "" and xf2 != null:
		reason = _spot(entry, xf2, peer)
	if reason != "":
		return _no(reason)
	if xf2 != null and proto.points >= 2:
		var a: Vector3 = xf * proto.line_point
		var b: Vector3 = (xf2 as Transform3D) * proto.line_point
		var length := a.distance_to(b)
		if length < proto.min_length:
			return _no("Te kort")
		if length > proto.max_length:
			return _no("Te lang")
		var query := PhysicsRayQueryParameters3D.create(a, b, Layers.WORLD)
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			return _no("Lijn geblokkeerd")
	return {"ok": true, "reason": ""}


func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}


## The entry of `kind` (see _kinds) as `rek` stretches it: its shapes, the
## shrunk shapes the block test uses, its corners, hulls and sockets, all bent
## the same way (bouwstuk.gd). The entry itself for null.
func _shaped(kind: String, rek: Variant) -> Dictionary:
	var entry: Dictionary = _kinds[kind]
	if rek == null:
		return entry
	var proto: Bouwstuk = entry["proto"]
	var shape := proto.warp(rek)
	var shaped := entry.duplicate()
	shaped["shapes"] = proto.shapes(rek)
	shaped["tests"] = _shrunk_shapes(shaped["shapes"])
	var corners: Array[Vector3] = []
	for corner: Vector3 in entry["corners"]:
		corners.append(Passen.warped(shape, corner))
	shaped["corners"] = corners
	var hulls: Array[PackedVector3Array] = []
	for hull: PackedVector3Array in entry["hulls"]:
		var bent := PackedVector3Array()
		for point in hull:
			bent.append(Passen.warped(shape, point))
		hulls.append(bent)
	shaped["hulls"] = hulls
	shaped["sockets"] = proto.sockets(rek)
	return shaped


## A Dutch reason when one end of a piece built by `peer` may not stand at
## xf, or "".
func _spot(entry: Dictionary, xf: Transform3D, peer: int) -> String:
	var arena := ctx.service(&"arena")
	if arena != null:
		var points: Array[Vector3] = []
		for corner: Vector3 in entry["corners"]:
			points.append(xf * corner)
		for pad: Node in arena.markers(&"pad"):
			if pad.has_method("runs_near") and _over_road(entry, xf, pad, road_clearance):
				return "Niet op de weg" if _over_road(entry, xf, pad, minf(ON_ROAD, road_clearance)) else "Te laag boven de weg"
		for verbod: Node in arena.markers(&"bouwverbod"):
			if verbod.has_method("contains") and verbod.get(&"forbids_pieces") == true:
				for point in points:
					if verbod.contains(point):
						return "Hier mag niet gebouwd worden"
	return _blocked(entry, xf, peer)


## True when a piece of `entry` at xf has a part over the road `pad`, seen from
## above, that is lower than `clearance` metres above it. Of each hull it takes
## what lies under that height, seen from above, and measures how near that
## comes to the road's middle, so a piece whose corners all lie beside the
## road or high above it is judged by what is between them.
func _over_road(entry: Dictionary, xf: Transform3D, pad: Node, clearance: float) -> bool:
	var half := float(pad.get(&"width")) * 0.5
	for hull: PackedVector3Array in entry["hulls"]:
		var points := xf * hull
		var middle := Vector3.ZERO
		for point in points:
			middle += point / points.size()
		var radius := 0.0
		for point in points:
			radius = maxf(radius, Vector2(point.x - middle.x, point.z - middle.z).length())
		var runs: PackedVector3Array = pad.runs_near(middle, radius + half)
		var low := PackedVector2Array()
		var low_for := Plane()  # what `low` was worked out for: a flat road needs it once
		for index in range(0, runs.size(), 2):
			var from := runs[index]
			var to := runs[index + 1]
			# The plane `clearance` above this stretch of road, level across it.
			var along := Vector3(to.x - from.x, 0.0, to.z - from.z)
			var rise := along * ((to.y - from.y) / maxf(along.length_squared(), 0.000001))
			var limit := Plane(Vector3(-rise.x, 1.0, -rise.z).normalized(), from + Vector3.UP * (clearance - 0.01))
			if index == 0 or not limit.is_equal_approx(low_for):
				low = _below(points, limit)
				low_for = limit
			if _apart(low, Vector2(from.x, from.z), Vector2(to.x, to.z)) <= half:
				return true
	return false


## The part of a convex hull under a plane, seen from above: a convex
## polygon, empty when nothing is under it.
func _below(points: PackedVector3Array, limit: Plane) -> PackedVector2Array:
	var under := PackedVector2Array()
	for index in points.size():
		var point := points[index]
		var over := limit.distance_to(point)
		if over < 0.0:
			under.append(Vector2(point.x, point.z))
		for other in range(index + 1, points.size()):
			var other_over := limit.distance_to(points[other])
			if (over < 0.0) != (other_over < 0.0):
				var cut := point.lerp(points[other], over / (over - other_over))
				under.append(Vector2(cut.x, cut.z))
	return Geometry2D.convex_hull(under) if under.size() > 2 else under


## Metres between a convex polygon and a line from `from` to `to`; 0 when they
## touch, INF for an empty polygon.
func _apart(polygon: PackedVector2Array, from: Vector2, to: Vector2) -> float:
	if polygon.size() > 2 and Geometry2D.is_point_in_polygon(from, polygon):
		return 0.0
	var best := INF
	for index in polygon.size():
		var nearest := Geometry2D.get_closest_points_between_segments(polygon[index], polygon[(index + 1) % polygon.size()], from, to)
		best = minf(best, nearest[0].distance_to(nearest[1]))
	return best


## A Dutch reason when level geometry, a piece or a kolver stands where the
## piece's shapes (shrunk by overlap_margin) would be, or "". When it is the
## builder's own kolver, the reason says to step aside. What the piece joins
## does not count: the owners of the sockets its own sockets land on
## (_joined_bodies), so the far edge of a stretched deck may poke a few
## centimetres into a tower turned a little.
func _blocked(entry: Dictionary, xf: Transform3D, peer: int) -> String:
	var space := get_world_3d().direct_space_state
	var reason := ""
	var joined := _joined_bodies(entry, xf)
	for test: Dictionary in entry["tests"]:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = test["shape"]
		query.transform = xf * (test["xf"] as Transform3D)
		query.collision_mask = Layers.WORLD | Layers.KOLVER
		query.exclude = joined
		for hit in space.intersect_shape(query, 8):
			var collider: Object = hit["collider"]
			if collider is CollisionObject3D and ((collider as CollisionObject3D).collision_layer & Layers.KOLVER) != 0:
				if reason == "":
					reason = "Je staat er zelf op: stap opzij" if collider.get(&"peer_id") == peer else "Er staat iemand in de weg"
			else:
				return "Daar staat iets in de weg"
	return reason


## The bodies a piece of `entry` at xf joins, for the block and support
## tests to leave out: each owner of a socket one of the piece's sockets
## lands on (passen.gd joined()), when it is a body itself (a piece, a
## tower), else the bodies inside it and the body it is in (a house: in a
## level it is the look of a `Model`, whose body is made from its triangles,
## so a doorstep or a sill before the door is part of it). `me` is the
## piece's own id once it is built. Worked out the same on every peer from
## the sockets alone.
func _joined_bodies(entry: Dictionary, xf: Transform3D, me: Variant = null) -> Array[RID]:
	var mine: Array[Dictionary] = []
	for socket: Dictionary in entry["sockets"]:
		var moved := socket.duplicate()
		moved["xf"] = xf * (socket["xf"] as Transform3D)
		mine.append(moved)
	var out: Array[RID] = []
	for key: Variant in Passen.joined(mine, sockets(), me):
		var holder := _holders.get(key) as Node
		if holder is CollisionObject3D:
			out.append((holder as CollisionObject3D).get_rid())
		elif holder != null:
			for body in holder.find_children("*", "CollisionObject3D", true, false):
				out.append((body as CollisionObject3D).get_rid())
			var around := holder.get_parent()
			while around != null and not around is CollisionObject3D:
				around = around.get_parent()
			if around != null:
				out.append((around as CollisionObject3D).get_rid())
	return out


## Seen from above, metres from `from` to the nearest corner of a piece at xf.
func _nearest(entry: Dictionary, xf: Transform3D, from: Vector3) -> float:
	var best := INF
	for corner: Vector3 in entry["corners"]:
		var at := xf * corner
		best = minf(best, Vector2(at.x - from.x, at.z - from.z).length())
	return best


## True when something stands on the piece: a piece joined on top of it, a
## tower, or anything else solid resting on it. What it joins at its sides
## does not count, though a stretched far edge may poke into it.
func _carries(id: int) -> bool:
	for socket: Dictionary in sockets():
		if socket["piece"] != id and socket.get("mate") == id and bool(socket["taken"]) \
				and (socket["xf"] as Transform3D).basis.z.y < -0.7:
			return true
	var piece: Bouwstuk = _pieces.get(id)
	var data: Dictionary = _set.items.get(id, {})
	if piece == null or data.is_empty():
		return false
	var entry := _shaped(str(data["kind"]), data.get("rek"))
	var ends: Array = [data["xf"]]
	if data.get("xf2") != null:
		ends.append(data["xf2"])
	var space := get_world_3d().direct_space_state
	for end: Transform3D in ends:
		for test: Dictionary in entry["tests"]:
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = test["shape"]
			query.transform = Transform3D(Basis.IDENTITY, Vector3.UP * (overlap_margin + 0.1)) * end * (test["xf"] as Transform3D)
			query.collision_mask = Layers.WORLD
			query.exclude = _joined_bodies(entry, end, id) + [piece.get_rid()]
			if not space.intersect_shape(query, 1).is_empty():
				return true
	return false


## Each shape made smaller by overlap_margin on every side.
func _shrunk_shapes(shapes: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var margin := overlap_margin
	for entry in shapes:
		var shape: Shape3D = entry["shape"]
		var small: Shape3D
		if shape is BoxShape3D:
			var box := BoxShape3D.new()
			box.size = ((shape as BoxShape3D).size - Vector3.ONE * margin * 2.0).max(Vector3.ONE * 0.01)
			small = box
		elif shape is CylinderShape3D:
			var cylinder := CylinderShape3D.new()
			cylinder.radius = maxf((shape as CylinderShape3D).radius - margin, 0.01)
			cylinder.height = maxf((shape as CylinderShape3D).height - margin * 2.0, 0.01)
			small = cylinder
		elif shape is SphereShape3D:
			var sphere := SphereShape3D.new()
			sphere.radius = maxf((shape as SphereShape3D).radius - margin, 0.01)
			small = sphere
		elif shape is ConvexPolygonShape3D:
			var points := (shape as ConvexPolygonShape3D).points
			var middle := Vector3.ZERO
			for point in points:
				middle += point
			middle /= maxf(points.size(), 1)
			var pulled := PackedVector3Array()
			for point in points:
				var out_of := point - middle
				pulled.append(middle + out_of * maxf(1.0 - margin / maxf(out_of.length(), 0.001), 0.0))
			var convex := ConvexPolygonShape3D.new()
			convex.points = pulled
			small = convex
		else:
			small = shape
		out.append({"shape": small, "xf": entry["xf"]})
	return out


## The corners and middles of a kind's shapes, in piece space, and its origin:
## what no-build circles and reach are measured against.
func _corners(shapes: Array[Dictionary]) -> Array[Vector3]:
	var out: Array[Vector3] = [Vector3.ZERO]
	for entry in shapes:
		var box := (entry["shape"] as Shape3D).get_debug_mesh().get_aabb()
		var xf: Transform3D = entry["xf"]
		out.append(xf * box.get_center())
		for index in 8:
			out.append(xf * box.get_endpoint(index))
	return out


## The corners of each of a kind's shapes, in piece space: the convex hulls the
## road is measured against. A kind without a solid shape (the ladder) has the
## box around its model instead.
func _hulls(made: Bouwstuk, shapes: Array[Dictionary]) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	for entry in shapes:
		var single: Array[Dictionary] = [entry]
		out.append(PackedVector3Array(_shape_points(single)))
	if not out.is_empty():
		return out
	for node in made.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		var xf := mesh.transform
		var above := mesh.get_parent()
		while above != made:
			if above is Node3D:
				xf = (above as Node3D).transform * xf
			above = above.get_parent()
		var box := mesh.mesh.get_aabb()
		var hull := PackedVector3Array()
		for index in 8:
			hull.append(xf * box.get_endpoint(index))
		out.append(hull)
	return out


## The corners of a kind's shapes, in piece space, each once: how pieces
## joined in the same spot tell whether they stand the same way (passen.gd).
func _shape_points(shapes: Array[Dictionary]) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for entry in shapes:
		var mesh := (entry["shape"] as Shape3D).get_debug_mesh()
		for surface in mesh.get_surface_count():
			for vertex: Vector3 in mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
				var at: Vector3 = (entry["xf"] as Transform3D) * vertex
				if not out.any(func(seen: Vector3) -> bool: return seen.distance_to(at) < 0.01):
					out.append(at)
	return out


# --- host --------------------------------------------------------------------

func _host_on_build(sender: int, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var request: Dictionary = data
	var kind := str(request.get("kind", ""))
	var xf: Variant = request.get("xf")
	var xf2: Variant = request.get("xf2")
	var rek: Variant = request.get("rek")
	if not (xf is Transform3D) or not (xf2 == null or xf2 is Transform3D):
		return
	xf = _upright(xf)
	if xf2 != null:
		xf2 = _upright(xf2)
	var proto := _proto(kind)
	if proto != null and not Passen.rek_ok(rek, (_kinds[kind] as Dictionary)["sockets"], _limits(kind)):
		ctx.net.send_to(sender, &"bouwsels:denied", {"kind": kind, "reason": "Zo ver rekt het niet"})
		return
	if rek != null:
		var turn := float(rek.get("turn", 0.0))
		rek = {"a": int(rek["a"]), "b": int(rek["b"]), "d": rek["d"]}
		if not is_zero_approx(turn):
			rek["turn"] = turn
	var slack := reach_slack if sender != ctx.net.local_id() else 0.0
	var verdict := _evaluate(kind, xf, xf2, sender, slack, rek)
	if verdict["ok"] and proto != null and proto.points >= 2 and xf2 == null:
		verdict = _no("Zet ook de tweede paal")
	var cost := cost_for(kind, sender, rek)
	if verdict["ok"]:
		var treasury := ctx.service(&"treasury")
		if treasury != null and treasury.has_method("spend") and cost > 0 and not bool(treasury.spend(cost)):
			verdict = _no("Te weinig duiten")
	if not verdict["ok"]:
		ctx.net.send_to(sender, &"bouwsels:denied", {"kind": kind, "reason": verdict["reason"]})
		return
	_set.spawn({"kind": kind, "xf": xf, "xf2": xf2 if proto.points >= 2 else null, "rek": rek, "by": sender, "paid": cost})


func _host_on_remove(sender: int, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var id := int((data as Dictionary).get("id", -1))
	if not _pieces.has(id) or not _set.items.has(id):
		return
	var item: Dictionary = _set.items[id]
	var kind := str(item["kind"])
	if bool(item.get("fixed", false)):
		ctx.net.send_to(sender, &"bouwsels:denied", {"kind": kind, "reason": "Dit hoort bij het huis"})
		return
	var pos: Vector3 = (item["xf"] as Transform3D).origin
	var kolvers := ctx.service(&"kolvers")
	var slack := reach_slack if sender != ctx.net.local_id() else 0.0
	if kolvers != null:
		var seen: Variant = kolvers.position_of(sender)
		if seen is Vector3 and _nearest(_shaped(kind, item.get("rek")), item["xf"], seen) > reach_for(sender) + slack:
			ctx.net.send_to(sender, &"bouwsels:denied", {"kind": kind, "reason": "Te ver weg"})
			return
	if _carries(id):
		ctx.net.send_to(sender, &"bouwsels:denied", {"kind": kind, "reason": "Er staat iets op"})
		return
	var back := roundi(int(item.get("paid", 0)) * refund)
	var treasury := ctx.service(&"treasury")
	if treasury != null and treasury.has_method("add") and back > 0:
		treasury.add(back, &"bouwsel.weg", pos)
	ctx.net.broadcast(&"bouwsels:removed", {"id": id, "kind": kind, "pos": pos, "refund": back, "by": sender})
	_set.despawn(id)


## The same place and heading, without scale or skew a client might send.
func _upright(xf: Transform3D) -> Transform3D:
	return Transform3D(xf.basis.orthonormalized(), xf.origin)


func _refresh(_id: int, data: Dictionary) -> Dictionary:
	var current := data.duplicate()
	current["late"] = true
	return current


func _on_reset(_data: Dictionary) -> void:
	if ctx.net.is_host():
		for id: int in _set.items.keys():
			_set.despawn(id)
		_stand_level_pieces()


## Host: stands the pieces the level holds (group "bouwwerk"), in place of the
## ones it stood before.
func _stand_level_pieces() -> void:
	if not ctx.net.is_host():
		return
	for id in _from_level:
		_set.despawn(id)
	_from_level.clear()
	var arena := ctx.service(&"arena")
	if arena == null or not arena.has_method("markers"):
		return
	for node: Variant in arena.markers(LEVEL_GROUP):
		if not (node is Node3D):
			continue
		var kind := str(node.get(&"kind"))
		var proto := _proto(kind)
		if proto == null:
			push_warning("[bouwsels] %s asks for a piece '%s' this ruleset does not have" % [node.name, kind])
			continue
		var xf2: Variant = null
		if proto.points >= 2:
			xf2 = node.call(&"far_end") if node.has_method(&"far_end") else null
			if not (xf2 is Transform3D):
				push_warning("[bouwsels] %s is a '%s' without a far end" % [node.name, kind])
				continue
			xf2 = _upright(xf2)
		_from_level.append(_set.spawn({
			"kind": kind, "xf": _upright((node as Node3D).global_transform), "xf2": xf2,
			"rek": null, "by": 0, "paid": 0, "fixed": bool(node.get(&"fixed")),
		}))


# --- every peer --------------------------------------------------------------

func _on_spawn(id: int, data: Dictionary) -> void:
	var kind := str(data.get("kind", ""))
	if not _kinds.has(kind):
		push_error("[bouwsels] unknown piece kind '%s'" % kind)
		return
	var xf: Transform3D = data["xf"]
	var xf2: Variant = data.get("xf2")
	var piece := ((_kinds[kind] as Dictionary)["scene"] as PackedScene).instantiate() as Bouwstuk
	piece.name = "Bouwsel%d" % id
	piece.setup(id, xf.affine_inverse() * (xf2 as Transform3D) if xf2 != null else null)
	if data.get("rek") != null:
		piece.stretch(data["rek"])
	piece.transform = xf
	add_child(piece)
	_pieces[id] = piece
	# A piece the level holds has no builder and is not announced.
	var by := int(data.get("by", 0))
	if by != 0 and not bool(data.get("late", false)):
		ctx.bus.emit(&"structure.built", {"id": id, "kind": kind, "pos": xf.origin, "by": by})


func _on_despawn(id: int) -> void:
	var piece: Bouwstuk = _pieces.get(id)
	_pieces.erase(id)
	if piece != null:
		Aansluiting.strip(piece)  # its joins end now, not when the frame does
		piece.queue_free()
	if _aimed == id:
		_aimed = -1
	if _rit != null and _rit.id == id:
		_end_ride()
	for peer: int in _riders.keys():
		if _riders[peer] == id:
			_drop_rider(peer)


func _on_removed(_sender: int, data: Variant) -> void:
	ctx.bus.emit(&"structure.removed", data as Dictionary)


func _on_denied(_sender: int, data: Variant) -> void:
	ctx.bus.emit(&"structure.denied", data as Dictionary)


# --- riding and launching ----------------------------------------------------

## Host: a rider caught or left a rope; tell everyone as `relay`.
func _host_on_ride(sender: int, data: Variant, relay: StringName) -> void:
	if not (data is Dictionary):
		return
	var id := int((data as Dictionary).get("id", -1))
	if relay == &"bouwsels:grabbed" and not (_pieces.get(id) is Tokkelbaan):
		return
	ctx.net.broadcast(relay, {"id": id, "by": sender})


## Host: a kolver went off a launcher; tell everyone.
func _host_on_launch(sender: int, data: Variant) -> void:
	if not (data is Dictionary):
		return
	var id := int((data as Dictionary).get("id", -1))
	var pos: Variant = (data as Dictionary).get("pos")
	if not (_pieces.get(id) is Springplank) or not (pos is Vector3):
		return
	ctx.net.broadcast(&"bouwsels:launched", {"id": id, "pos": pos, "by": sender})


func _on_grabbed(_sender: int, data: Variant) -> void:
	var by := int((data as Dictionary)["by"])
	_riders[by] = int((data as Dictionary)["id"])
	ctx.bus.emit(&"structure.grabbed", data as Dictionary)


func _on_released(_sender: int, data: Variant) -> void:
	var by := int((data as Dictionary)["by"])
	if _riders.get(by, -1) == int((data as Dictionary)["id"]):
		_drop_rider(by)
	ctx.bus.emit(&"structure.released", data as Dictionary)


func _on_launched(_sender: int, data: Variant) -> void:
	var piece := _pieces.get(int((data as Dictionary)["id"])) as Springplank
	if piece != null and not ctx.headless:
		piece.kick()
	ctx.bus.emit(&"structure.launched", data as Dictionary)


func _drop_rider(peer: int) -> void:
	_riders.erase(peer)
	var strap: Node = _straps.get(peer)
	_straps.erase(peer)
	if strap != null:
		strap.queue_free()


func _physics_process(delta: float) -> void:
	_clock += delta
	if ctx == null:
		return
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not kolvers.has_method("motion_local"):
		return
	if _rit != null:
		# The ride ended by itself: a pole, a jump or crouch, or something solid.
		if not kolvers.carried_local():
			_end_ride()
		return
	if _klim != null:
		# The climb ended by itself (the top, a jump or crouch, the ground), or
		# a ladder of its column was removed.
		if not kolvers.carried_local() or not _klim.ids.all(func(id: int) -> bool: return _pieces.has(id)):
			kolvers.release_local(_klim)
			_climb_ready = _clock + _klim.tuning.regrab_seconds
			_klim = null
		return
	if kolvers.carried_local():
		return
	var motion: Dictionary = kolvers.motion_local()
	if motion.is_empty():
		return
	_try_launch(kolvers, motion)
	if _try_climb(kolvers, motion):
		return
	if not motion["on_floor"]:
		_try_grab(kolvers, motion)


## The local kolver in a launcher's Veer is thrown up. Only the local kolver
## is on the KOLVER layer, so anything in the area is it.
func _try_launch(kolvers: Object, motion: Dictionary) -> void:
	if _clock < _launch_ready:
		return
	for id: int in _pieces:
		var piece := _pieces[id] as Springplank
		if piece == null:
			continue
		var veer := piece.get_node_or_null(^"Veer") as Area3D
		if veer == null or not veer.has_overlapping_bodies():
			continue
		var boost := piece.launch_speed * maxf(1.0 + _mod(ctx.net.local_id(), &"springplank.kracht"), 0.0)
		kolvers.launch_local(Vector3.UP * boost, true)
		_launch_ready = _clock + piece.relaunch_seconds
		ctx.net.send_to_host(&"bouwsels:launch", {"id": id, "pos": motion["pos"]})
		return


## The local kolver in a ladder's Klim area takes hold and climbs (klim.gd)
## when it moves toward the ladder, when it pushes toward it (what the ladder
## hangs against may stop it from moving), or when it is in the air looking at
## it: stepping backward off the edge the ladder hangs from. Only the local
## kolver is on the KOLVER layer.
func _try_climb(kolvers: Object, motion: Dictionary) -> bool:
	if _clock < _climb_ready:
		return false
	var look: Vector3 = kolvers.local_aim().get("dir", Vector3.FORWARD)
	for id: int in _pieces:
		var ladder := _pieces[id] as Ladder
		if ladder == null:
			continue
		var klim := ladder.get_node_or_null(^"Klim") as Area3D
		if klim == null or not klim.has_overlapping_bodies():
			continue
		var toward := -ladder.global_basis.z
		var walks_in := (motion["vel"] as Vector3).dot(toward) >= ladder.grab_speed
		var looks_in: bool = not motion["on_floor"] and Vector2(look.x, look.z).normalized().dot(Vector2(toward.x, toward.z)) >= 0.5
		var pushes_in := (motion["wish"] as Vector3).normalized().dot(toward) >= 0.5
		if not walks_in and not pushes_in and not looks_in:
			continue
		var ladders: Dictionary = {}  # id -> Transform3D, for the climb's column
		for other: int in _pieces:
			if _pieces[other] is Ladder:
				ladders[other] = (_pieces[other] as Node3D).global_transform
		var climb := Klim.new(id, ladders, ladder)
		if kolvers.carry_local(climb):
			_klim = climb
			return true
	return false


## The nearest rope above the feet, seen from above: {id, piece, a, b, gap
## (rope height over the feet), side (metres beside it)}, or {}. Only where
## the rope may be caught: within grab_side, away from the poles.
func _rope_near(feet: Vector3) -> Dictionary:
	var best := {}
	for id: int in _pieces:
		var piece := _pieces[id] as Tokkelbaan
		if piece == null:
			continue
		var rope := line(id)
		if rope.is_empty():
			continue
		var a: Vector3 = rope["a"]
		var b: Vector3 = rope["b"]
		var flat := Vector2(b.x - a.x, b.z - a.z)
		if flat.length_squared() < 0.01:
			continue
		var t := Vector2(feet.x - a.x, feet.z - a.z).dot(flat) / flat.length_squared()
		var margin := piece.end_margin / a.distance_to(b)
		if t < margin or t > 1.0 - margin:
			continue
		var over := a.lerp(b, t)
		var side := Vector2(feet.x - over.x, feet.z - over.z).length()
		var gap := over.y - feet.y
		if side > piece.grab_side or gap < 0.0 or (not best.is_empty() and side >= float(best["side"])):
			continue
		best = {"id": id, "piece": piece, "a": a, "b": b, "gap": gap, "side": side}
	return best


func _try_grab(kolvers: Object, motion: Dictionary) -> void:
	var feet: Vector3 = motion["pos"]
	var vel: Vector3 = motion["vel"]
	var near := _rope_near(feet)
	if near.is_empty() or _clock < float(_regrab.get(near["id"], 0.0)):
		return
	var piece: Tokkelbaan = near["piece"]
	var gap := float(near["gap"])
	if gap > piece.grab_reach and not (vel.y > 0.0 and gap <= piece.grab_below):
		return
	var me := ctx.net.local_id()
	var hook := 0.0
	if _mod(me, &"tokkel.haak") > 0.0:
		hook = piece.hook_speed * maxf(1.0 + _mod(me, &"tokkel.snelheid"), 0.0)
	var rit := Rit.new(near["id"], near["a"], near["b"], feet, vel, piece, hook)
	if kolvers.carry_local(rit):
		_rit = rit
		ctx.net.send_to_host(&"bouwsels:grab", {"id": rit.id})


## The local ride is over: give the kolver back (it keeps its speed) and tell
## the others.
func _end_ride() -> void:
	var rit := _rit
	_rit = null
	_regrab[rit.id] = _clock + rit.tuning.regrab_seconds
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null:
		kolvers.release_local(rit)
	ctx.net.send_to_host(&"bouwsels:let_go", {"id": rit.id})


## Every peer: a strap from each rider's hands to the rope, in the rope's look.
func _draw_straps() -> void:
	var kolvers := ctx.service(&"kolvers")
	for peer: int in _riders:
		var piece := _pieces.get(_riders[peer]) as Tokkelbaan
		var at: Variant = kolvers.drawn_position_of(peer) if kolvers != null and kolvers.has_method("drawn_position_of") else null
		var strap := _straps.get(peer) as MeshInstance3D
		if piece == null or not (at is Vector3):
			if strap != null:
				strap.visible = false
			continue
		if strap == null:
			strap = MeshInstance3D.new()
			strap.name = "Hengsel%d" % peer
			strap.top_level = true
			strap.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			strap.material_override = piece.rope_material()
			add_child(strap)
			_straps[peer] = strap
		var rope := line(_riders[peer])
		var hands: Vector3 = at + Vector3.UP * piece.hand_height
		var a: Vector3 = rope["a"]
		var b: Vector3 = rope["b"]
		var grip := a.lerp(b, clampf((hands - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0))
		strap.mesh = piece.rope_mesh(hands, grip)
		strap.visible = true


# --- local: aiming -----------------------------------------------------------

## The best place for a piece of `kind` for an aim {origin, dir, yaw}, or {}.
## `fine` turns it that many of its turn_steps on open ground. `within_reach`
## keeps the aimed spot within the local player's reach.
func _candidate(kind: String, aim: Dictionary, turns: int, variant: int, fine: int, within_reach: bool) -> Dictionary:
	var spot: Variant = _aimed_spot(aim, within_reach, (_kinds[kind] as Dictionary)["sockets"])
	if spot == null:
		return {}
	var found := Passen.candidates((_kinds[kind] as Dictionary)["sockets"], sockets(),
		{"point": spot, "yaw": float(aim.get("yaw", 0.0))}, turns, variant,
		{"snap_radius": snap_radius, "grid": grid, "ground": _ground_at.bind(float(spot.y)),
			"points": (_kinds[kind] as Dictionary)["points"], "stretch": _limits(kind),
			"stretch_angle": stretch_angle, "pull": _proto(kind).pull, "pull_angle": _proto(kind).pull_angle}, deg_to_rad(_proto(kind).turn_step) * fine)
	return found[0] if not found.is_empty() else {}


## Where an aim {origin, dir} meets something to build on, or null; or
## the free socket the look passes that the `own` sockets fit (_past_edge),
## also when the look ends in the sky. Without `over_edges` only where the
## look ends counts.
func _aimed_spot(aim: Dictionary, within_reach: bool, own: Array[Dictionary], over_edges := true) -> Variant:
	var origin: Vector3 = aim["origin"]
	var look := _look_end(aim)
	var sky: bool = look["sky"]
	var end: Vector3 = look["point"]
	var point := _past_edge(origin, end, own) if over_edges else end
	if sky and point == end:
		return null
	if not within_reach:
		return point
	var kolvers := ctx.service(&"kolvers")
	var feet: Variant = kolvers.position_of(ctx.net.local_id()) if kolvers != null else null
	if feet is Vector3:
		var out := Vector2(point.x - feet.x, point.z - feet.z)
		var limit := reach_for(ctx.net.local_id()) - 0.5
		if out.length() > limit:
			out = out.normalized() * limit
			point = Vector3(feet.x + out.x, point.y, feet.z + out.y)
	return point


## Where an aim {origin, dir} ends: {point, sky}. On what it hits; with
## nothing hit, on the level of height 0 when it looks down, and else
## aim_distance out in the sky.
func _look_end(aim: Dictionary) -> Dictionary:
	var origin: Vector3 = aim["origin"]
	var direction: Vector3 = (aim["dir"] as Vector3).normalized()
	var hit := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(origin, origin + direction * aim_distance, Layers.WORLD))
	if not hit.is_empty():
		return {"point": hit["position"], "sky": false}
	if direction.y < -0.01:
		return {"point": origin + direction * (origin.y / -direction.y), "sky": false}
	return {"point": origin + direction * aim_distance, "sky": true}


## Where a drawn piece of `kind` would begin for an aim {origin, dir, yaw},
## as a pick {xf, rek, on_socket, target, own, far, end, length, lift, begin},
## or {}: the piece as its shortest self, with its near socket on the free
## socket aimed at (the wheel's `variant` steps through the ways it fits), or
## else standing on the ground of the grid cell aimed at, heading where the
## player looks in steps of the kind's turn_step. A socket the look only
## passes, more than snap_radius short of where it ends, that does not take
## the piece (too low, something in the way) gives way to where the look
## ends: a socket there, or that ground.
## `begin` is what
## _drawn_out() draws it out from: {xf (the piece unstretched), own (its near
## socket), joined, skip (the `piece` it sits on), at (where its near socket
## is)}.
func _begun(kind: String, aim: Dictionary, turns: int, variant: int, within_reach: bool) -> Dictionary:
	var own: Array[Dictionary] = (_kinds[kind] as Dictionary)["sockets"]
	var spot: Variant = _aimed_spot(aim, within_reach, own)
	if spot == null:
		return {}
	var pick := _begun_at(kind, aim, spot, turns, variant)
	if pick.is_empty() or int(pick["target"]) < 0:
		return pick
	# The look may only pass that socket on its way to something beyond it
	# (over the edge of a low deck, to the ground behind): where the socket
	# does not take the piece, it begins where the look ends instead.
	var beyond: Variant = _aimed_spot(aim, within_reach, own, false)
	var at: Vector3 = (sockets()[pick["target"]]["xf"] as Transform3D).origin
	if beyond == null or Vector2(beyond.x - at.x, beyond.z - at.z).length() <= snap_radius or _judged(kind, pick)["ok"]:
		return pick
	var there := _begun_at(kind, aim, beyond, turns, variant)
	return there if not there.is_empty() else pick


## _begun() for the aimed `spot`: on the free socket by it, or else on the
## ground of its grid cell.
func _begun_at(kind: String, aim: Dictionary, spot: Vector3, turns: int, variant: int) -> Dictionary:
	var entry: Dictionary = _kinds[kind]
	var own: Array[Dictionary] = entry["sockets"]
	var all := sockets()
	var found := Passen.candidates(own, all, {"point": spot, "yaw": float(aim.get("yaw", 0.0))}, turns, variant,
		{"snap_radius": snap_radius, "grid": grid, "ground": _ground_at.bind(spot.y), "points": entry["points"]})
	for candidate in found:
		if bool(candidate["on_socket"]) and Passen.far_socket(own, candidate["own"]) >= 0:
			var target: int = candidate["target"]
			return _begin_pick(kind, {"xf": candidate["xf"], "own": candidate["own"], "joined": true, "skip": all[target].get("piece")}, target)
	return _begin_pick(kind, _begin_on_ground(kind, aim, spot), -1)


## Where a drawn piece of `kind` begins on the ground of the grid cell at
## `spot`, heading where the aim {dir, yaw} looks in steps of the kind's
## turn_step: {xf, own, joined, skip} for _begin_pick(), or {}.
func _begin_on_ground(kind: String, aim: Dictionary, spot: Vector3) -> Dictionary:
	var own: Array[Dictionary] = (_kinds[kind] as Dictionary)["sockets"]
	var ends := Passen.ends(own)
	var cell: Variant = Passen.on_grid(spot, 0.0, 0, grid, _ground_at.bind(spot.y))
	if ends[0] < 0 or cell == null:
		return {}
	var near: Vector3 = (own[ends[0]]["xf"] as Transform3D).origin
	var line: Vector3 = (own[ends[1]]["xf"] as Transform3D).origin - near
	var heading := Vector3((aim["dir"] as Vector3).x, 0.0, (aim["dir"] as Vector3).z)
	if heading.length() < 0.05:
		heading = Basis(Vector3.UP, float(aim.get("yaw", 0.0))) * Vector3.FORWARD
	var turn := Basis(Vector3.UP, snappedf(atan2(heading.x, heading.z), deg_to_rad(_proto(kind).turn_step)) - atan2(line.x, line.z))
	return {"xf": Transform3D(turn, (cell as Transform3D).origin - turn * Vector3(near.x, 0.0, near.z)), "own": ends[0], "joined": false, "skip": null}


## The pick of a drawn piece of `kind` that begins at `from` {xf, own,
## joined, skip} on socket `target` of sockets() (-1: on the ground), as its
## shortest self; {} for an empty `from`.
func _begin_pick(kind: String, from: Dictionary, target: int) -> Dictionary:
	if from.is_empty():
		return {}
	var own: Array[Dictionary] = (_kinds[kind] as Dictionary)["sockets"]
	from["at"] = (from["xf"] as Transform3D) * (own[from["own"]]["xf"] as Transform3D).origin
	var none: Array[Dictionary] = []
	var made := Passen.draw(own, from["own"], from["xf"], from["joined"], from["at"], none, null, _draw_options(kind, from, 0))
	if made.is_empty():
		return {}
	return {
		"xf": made["xf"], "rek": made["rek"], "on_socket": from["joined"], "target": target, "own": from["own"], "far": -1,
		"end": made["end"], "length": made["length"], "lift": 0, "begin": from,
	}


## The drawn piece of `kind` that begins at `from` (_begun), drawn out to an
## aim {origin, dir}: a pick like _begun()'s, or {}. Its far end joins a free
## socket by where the look ends or that the look passes; else it goes toward
## where the look ends, `lift` notches of the kind's lift_step up
## (passen.gd draw()).
func _drawn_out(kind: String, from: Dictionary, aim: Dictionary, lift: int) -> Dictionary:
	var own: Array[Dictionary] = (_kinds[kind] as Dictionary)["sockets"]
	var proto := _proto(kind)
	var look := _look_end(aim)
	var options := _draw_options(kind, from, lift)
	options["sight"] = [aim["origin"], look["point"]]
	options["sight_radius"] = sight_radius
	var made := Passen.draw(own, from["own"], from["xf"], from["joined"], look["point"], sockets(), from["skip"], options)
	if made.is_empty():
		return {}
	return {
		"xf": made["xf"], "rek": made["rek"], "on_socket": from["joined"], "target": -1, "own": from["own"], "far": made["far"],
		"end": made["end"], "length": made["length"], "lift": roundi(float(made["lift"]) / proto.lift_step), "begin": from,
	}


func _draw_options(kind: String, from: Dictionary, lift: int) -> Dictionary:
	var proto := _proto(kind)
	var own: Array[Dictionary] = (_kinds[kind] as Dictionary)["sockets"]
	# The ground is looked for around the height the piece's foot has at its beginning.
	var foot := float((from["at"] as Vector3).y) - (own[from["own"]]["xf"] as Transform3D).origin.y
	return {
		"stretch": _limits(kind), "stretch_angle": stretch_angle, "snap_radius": snap_radius, "step": proto.draw_step,
		"bend_step": proto.draw_bend_step, "sink": overlap_margin,
		"turn_step": proto.turn_step, "lift": lift * proto.lift_step, "ground": _ground_at.bind(foot),
	}


## {ok, reason} for a drawn pick, judged for the local player. A piece that
## begins on a socket too low for it sinks into the ground: that reason says
## so.
func _judged(kind: String, pick: Dictionary) -> Dictionary:
	var verdict := _evaluate(kind, pick["xf"], null, ctx.net.local_id(), 0.0, pick["rek"])
	var from: Dictionary = pick["begin"]
	if not verdict["ok"] and verdict["reason"] == "Daar staat iets in de weg" and bool(from["joined"]):
		var own: Array[Dictionary] = (_kinds[kind] as Dictionary)["sockets"]
		var height := (own[from["own"]]["xf"] as Transform3D).origin.y
		var at: Vector3 = from["at"]
		var middle := at.lerp(pick["end"], 0.5)
		var ground := _ground_at(middle.x, middle.z, at.y - height)
		if not is_nan(ground) and at.y - height < ground - overlap_margin:
			verdict["reason"] = "Te laag: een %s is %s m hoog" % [_proto(kind).label.to_lower(), String.num(height, 1).replace(".", ",")]
	return verdict


## Of the free sockets that one of `own` fits and that the line of sight
## from `origin` to `hit` passes, the one furthest along it, as the spot to
## snap from; `hit` when there is none. The look passes an edge when it
## crosses out over it anywhere along its width and no more than
## sight_height above it, and any other socket when it comes within
## sight_radius of it. The look ends at the first edge it crosses: what lies
## beyond or below (a lower deck, a sunken bank) does not count. So looking
## past a deck's edge joins that edge from wherever the player stands on the
## deck, and looking at its middle stacks. Of edges crossed at the same place
## (a stack's edges lie in one plane), the one the look passes least far
## above wins: the edge of the deck the player stands on.
func _past_edge(origin: Vector3, hit: Vector3, own: Array[Dictionary]) -> Vector3:
	var passed: Array[Dictionary] = []  # {at, along, gap}
	var first_edge := INF
	for socket: Dictionary in sockets():
		var at := (socket["xf"] as Transform3D)
		if bool(socket["taken"]) or at.basis.z.y < -0.7 or not own.any(func(mine: Dictionary) -> bool: return Passen.fit(mine, socket)):
			continue
		var passing := _over_edge(at, float(socket.get("width", 0.0)), origin, hit)
		var gap: float
		if passing != Vector3.INF:
			gap = absf((passing - at.origin).dot(at.basis.y))
			first_edge = minf(first_edge, origin.distance_to(passing))
		else:
			passing = Geometry3D.get_closest_point_to_segment(at.origin, origin, hit)
			gap = passing.distance_to(at.origin)
			if gap > sight_radius:
				continue
		passed.append({"at": at.origin, "along": origin.distance_to(passing), "gap": gap})
	var best := hit
	var best_along := -INF
	var best_gap := INF
	for socket: Dictionary in passed:
		var along: float = socket["along"]
		if along > first_edge + 0.05:
			continue
		if along > best_along + 0.05 or (along > best_along - 0.05 and socket["gap"] < best_gap):
			best = socket["at"]
			best_along = along
			best_gap = socket["gap"]
	return best


## Where the look from `origin` to `hit` crosses out over the edge socket
## `at` (its +Z level, pointing out) `width` metres long, when that is on the
## edge and up to sight_height above it; else Vector3.INF.
func _over_edge(at: Transform3D, width: float, origin: Vector3, hit: Vector3) -> Vector3:
	var out := at.basis.z
	if absf(out.y) > 0.3:
		return Vector3.INF
	var inside := (origin - at.origin).dot(out)
	var beyond := (hit - at.origin).dot(out)
	if inside >= 0.0 or beyond <= 0.0:
		return Vector3.INF
	var crossing := origin.lerp(hit, inside / (inside - beyond))
	var offset := crossing - at.origin
	var height := offset.dot(at.basis.y)
	if absf(offset.dot(at.basis.x)) > width * 0.5 or height < -0.25 or height > sight_height:
		return Vector3.INF
	return crossing


## The height of the ground under (x, z), near `near` in height; pieces do
## not count. NAN when there is none.
func _ground_at(x: float, z: float, near: float) -> float:
	var exclude: Array[RID] = []
	for id: int in _pieces:
		exclude.append((_pieces[id] as Bouwstuk).get_rid())
	var query := PhysicsRayQueryParameters3D.create(Vector3(x, near + 3.0, z), Vector3(x, near - 12.0, z), Layers.WORLD)
	query.exclude = exclude
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3).y if not hit.is_empty() else NAN


# --- local: build mode, the ghost, removing ----------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if _stap != Stap.UIT:
		if event.is_action_pressed(&"bouwsels_plaats"):
			_place()
		elif event.is_action_pressed(&"bouwsels_terug"):
			_back()
		elif event.is_action_pressed(&"bouwsels_draai"):
			_turns += 1
		elif event is InputEventMouseButton and event.pressed \
				and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_notch(-1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1)
		elif event.is_action_pressed(&"bouwsels_op"):
			_notch(-1)
		elif event.is_action_pressed(&"bouwsels_neer"):
			_notch(1)
		elif not (event.is_action_released(&"bouwsels_plaats") or event.is_action_released(&"bouwsels_terug")
				or event.is_action_released(&"bouwsels_draai") or event is InputEventMouseButton):
			return
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"bouwsels_weg") and _aimed >= 0:
		request_remove(_aimed)
		get_viewport().set_input_as_handled()


## A notch of the mouse wheel, -1 for up: the far end of a drawn piece goes up
## or down, a piece on a socket fits another way, any other turns a little.
func _notch(notch: int) -> void:
	if _stap == Stap.TWEEDE and _proto(_kind).drawn:
		_lift -= notch
	elif bool(_pick.get("on_socket", false)):
		_variant += notch
	else:
		_fine += notch


## Left mouse: place the piece, or set the first end of a two-point piece or
## the beginning of a drawn one.
func _place() -> void:
	if _pick.is_empty() or _verdict.is_empty():
		_update_pick()
	if not _verdict.get("ok", false):
		ctx.bus.emit(&"structure.denied", {"kind": _kind, "reason": str(_verdict.get("reason", "Hier niet"))})
		return
	var xf: Transform3D = _pick["xf"]
	if _proto(_kind).drawn:
		if _stap == Stap.RICHTEN:
			_begin = _pick["begin"]
			_lift = 0
			_stap = Stap.TWEEDE
		else:
			request_build(_kind, xf, null, _pick.get("rek"))
			_stap = Stap.RICHTEN
			_variant = 0
		return
	if _stap == Stap.RICHTEN and _proto(_kind).points >= 2:
		_first = xf
		_stap = Stap.TWEEDE
		_variant = 0
		_ghost_far = xf
		return
	if _stap == Stap.TWEEDE:
		request_build(_kind, _first, xf)
		_stap = Stap.RICHTEN
		_ghost_fresh = true
		if _ghost != null:
			_ghost.set_second(null)
	else:
		request_build(_kind, xf, null, _pick.get("rek"))


## Right mouse: one step back.
func _back() -> void:
	if _stap == Stap.TWEEDE:
		_stap = Stap.RICHTEN
		_ghost_fresh = true
		if _ghost != null:
			_ghost.set_second(null)
	else:
		select("")


## Where the ghost goes now, and whether it may stand there.
func _update_pick() -> void:
	var kolvers := ctx.service(&"kolvers")
	var aim: Dictionary = kolvers.local_aim() if kolvers != null else {}
	var drawn := _proto(_kind).drawn
	if aim.is_empty():
		_pick = {}
	elif not drawn:
		_pick = _candidate(_kind, aim, _turns, _variant, _fine, _stap == Stap.RICHTEN)
	elif _stap == Stap.RICHTEN:
		_pick = _begun(_kind, aim, _turns, _variant, true)
	else:
		_pick = _drawn_out(_kind, _begin, aim, _lift)
		# The wheel does not wind on past where the far end may go. On a
		# socket the far end takes that socket's height, and the wheel keeps
		# what it had.
		if int(_pick.get("far", 0)) < 0:
			_lift = int(_pick["lift"])
	if _pick.is_empty():
		_verdict = _no("Hier is geen grond")
	elif drawn:
		_verdict = _judged(_kind, _pick)
		if _stap == Stap.TWEEDE:
			return
	elif _stap == Stap.TWEEDE:
		_verdict = _evaluate(_kind, _first, _pick["xf"], ctx.net.local_id(), 0.0)
	else:
		_verdict = _evaluate(_kind, _pick["xf"], null, ctx.net.local_id(), 0.0, _pick.get("rek"))
	if not _verdict["ok"] and _lit > 0 and not bool(_pick.get("on_socket", false)):
		_verdict["reason"] = "%s  ·  richt op een gele ring" % _verdict["reason"]


func _process(delta: float) -> void:
	if ctx == null or ctx.headless:
		return
	_draw_straps()
	if _stap == Stap.UIT or _ghost == null:
		_show_aimed(_find_aimed())
		_light_spots(false)
		return
	_show_aimed(-1)
	_light_spots(true)
	_update_pick()
	var ok: bool = _verdict.get("ok", false)
	var glide := 1.0 - exp(-ghost_glide * delta)
	var proto := _proto(_kind)
	var label_at: Vector3
	if not _pick.is_empty():
		var target: Transform3D = _pick["xf"]
		var rek: Variant = _pick.get("rek")
		if typeof(rek) != typeof(_ghost_rek) or rek != _ghost_rek:
			_ghost.stretch(rek)
			_ghost_rek = rek
		if proto.drawn:
			# It stays on its beginning: only before that does it glide.
			if _stap == Stap.TWEEDE or _ghost_fresh or _ghost.global_position.distance_to(target.origin) > 8.0:
				_ghost.global_transform = target
				_ghost_fresh = false
			else:
				_ghost.global_transform = _ghost.global_transform.interpolate_with(target, glide)
			label_at = (_pick["end"] as Vector3) + _ghost.global_position - target.origin
		elif _stap == Stap.TWEEDE:
			_ghost.global_transform = _first
			_ghost_far = _ghost_far.interpolate_with(target, glide)
			_ghost.set_second(_first.affine_inverse() * _ghost_far)
			label_at = _ghost_far.origin
		else:
			if _ghost_fresh or _ghost.global_position.distance_to(target.origin) > 8.0:
				_ghost.global_transform = target
				_ghost_fresh = false
			else:
				_ghost.global_transform = _ghost.global_transform.interpolate_with(target, glide)
			label_at = _ghost.global_position
		_ghost.visible = true
	else:
		_ghost.visible = false
		label_at = _ghost.global_position
	var color := ok_color if ok else bad_color
	_ghost_material.albedo_color = Color(color, 0.5)
	if proto.drawn:
		_ghost_label.global_position = label_at + Vector3.UP * 0.9
	else:
		_ghost_label.global_position = label_at + Vector3.UP * (proto.line_point.y + 0.8 if proto.points >= 2 else 2.0)
	if not ok:
		_ghost_label.text = str(_verdict.get("reason", ""))
	elif proto.drawn and _stap == Stap.RICHTEN:
		_ghost_label.text = "%s\n%s waar hij begint" % [proto.label, Pad.word(&"bouwsels_plaats", "klik")]
	elif proto.drawn:
		_ghost_label.text = "%s · %s m · %d duiten%s\n%s waar hij eindigt · %s: hoger of lager" % [
			proto.label, String.num(float(_pick["length"]), 1).replace(".", ","), cost_for(_kind, ctx.net.local_id(), _pick["rek"]),
			" · sluit aan" if int(_pick["far"]) >= 0 else "",
			Pad.word(&"bouwsels_plaats", "klik"), Pad.word(&"bouwsels_op", "muiswiel")]
	else:
		var text := "%s · %d duiten" % [proto.label, cost_for(_kind, ctx.net.local_id())]
		if proto.points >= 2:
			text = ("Tweede paal · %s" if _stap == Stap.TWEEDE else "Eerste paal · %s") % text
		if _pick.has("rek"):
			text += "\nop maat gemaakt"
		_ghost_label.text = text
	if not _pick.is_empty() and not bool(_pick["on_socket"]) and not proto.drawn:
		_ghost_label.text += "\n%s: %d° draaien" % [Pad.word(&"bouwsels_op", "muiswiel"), roundi(proto.turn_step)]
	_ghost_label.modulate = Color("f4ecd6") if ok else Color("ff9b8a")
	# The sockets the ghost would join: the one it sits on and the one its far end reaches.
	var all := sockets()
	var joins: Array = [null, null]
	if not _pick.is_empty():
		for which in 2:
			var index := int(_pick.get(["target", "far"][which], -1))
			if index >= 0 and index < all.size():
				joins[which] = ((all[index] as Dictionary)["xf"] as Transform3D).origin
		if _pick.has("begin") and bool((_pick["begin"] as Dictionary)["joined"]):
			joins[0] = (_pick["begin"] as Dictionary)["at"]
	for which in 2:
		var ball: MeshInstance3D = [_ghost_socket, _ghost_socket_far][which]
		ball.visible = joins[which] != null
		if ball.visible:
			ball.global_position = joins[which]
			(ball.material_override as StandardMaterial3D).albedo_color = Color(socket_color if ok else bad_color, 0.9)


func _rebuild_ghost() -> void:
	if ctx.headless:
		return
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	if _ghost_label == null:
		_ghost_label = _make_label()
		_ghost_material = StandardMaterial3D.new()
		_ghost_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
		_ghost_material.roughness = 1.0
		_ghost_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_ghost_socket = _make_socket_light()
		_ghost_socket_far = _make_socket_light()
	_pick = {}
	_verdict = {}
	_ghost_rek = null
	var showing := _kind != ""
	_ghost_label.visible = showing
	_ghost_socket.visible = false
	_ghost_socket_far.visible = false
	if not showing:
		return
	_ghost = ((_kinds[_kind] as Dictionary)["scene"] as PackedScene).instantiate() as Bouwstuk
	_ghost.make_ghost(_ghost_material)
	_ghost.top_level = true
	add_child(_ghost)
	_ghost_fresh = true


## The piece the local player looks at and could remove, or -1.
func _find_aimed() -> int:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or _pieces.is_empty():
		return -1
	var aim: Dictionary = kolvers.local_aim()
	var feet: Variant = kolvers.position_of(ctx.net.local_id())
	if aim.is_empty() or not (feet is Vector3):
		return -1
	var origin: Vector3 = aim["origin"]
	var query := PhysicsRayQueryParameters3D.create(origin, origin + (aim["dir"] as Vector3) * (reach_for(ctx.net.local_id()) + 6.0), Layers.WORLD)
	query.collide_with_areas = true  # a ladder is only its Klim area
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return -1
	var collider: Object = hit["collider"]
	if collider == null or not collider.has_meta(&"structure_id"):
		return -1
	var id := int(collider.get_meta(&"structure_id"))
	var data: Dictionary = _set.items.get(id, {})
	if data.is_empty() or bool(data.get("fixed", false)) \
			or _nearest(_shaped(str(data["kind"]), data.get("rek")), data["xf"], feet) > reach_for(ctx.net.local_id()):
		return -1
	return id


func _show_aimed(id: int) -> void:
	_aimed = id
	if id < 0 or not _pieces.has(id):
		if _aimed_label != null:
			_aimed_label.visible = false
		return
	if _aimed_label == null:
		_aimed_label = _make_label()
	var data: Dictionary = _set.items[id]
	var proto := _proto(str(data["kind"]))
	_aimed_label.visible = true
	_aimed_label.global_position = (data["xf"] as Transform3D).origin + Vector3.UP * 2.0
	_aimed_label.text = "%s\nX: weghalen voor %d" % [proto.label, roundi(int(data.get("paid", 0)) * refund)]
	_aimed_label.modulate = Color("f4ecd6")


## Softly lights the free sockets near the local kolver that are not on a
## piece (the level's, towers', scenery's) and that the chosen kind fits, or
## puts every light out. A spot gets a ring lying on it; an edge (a socket
## pointing sideways) a bar along its width, just outside it.
func _light_spots(on: bool) -> void:
	_lit = 0
	var kolvers := ctx.service(&"kolvers")
	var feet: Variant = kolvers.position_of(ctx.net.local_id()) if kolvers != null and on else null
	if feet is Vector3 and spot_light_range > 0.0:
		var all := sockets()
		for index in all.size():
			var socket: Dictionary = all[index]
			var xf: Transform3D = socket["xf"]
			if int(socket["piece"]) >= 0 or bool(socket["taken"]) or xf.origin.distance_to(feet) > spot_light_range \
					or not _open_spot(index):
				continue
			if _lit == _spot_lights.size():
				_spot_lights.append(_make_spot_light())
			var light := _spot_lights[_lit]
			if absf(xf.basis.z.y) < 0.3:
				light.mesh = _bar_mesh
				var along := xf.basis.orthonormalized() * Basis.from_scale(Vector3(maxf(float(socket.get("width", 1.0)), 0.2), 1.0, 1.0))
				light.global_transform = Transform3D(along, xf.origin + xf.basis.z.normalized() * 0.04)
			else:
				light.mesh = _ring_mesh
				light.global_transform = Transform3D(Basis.IDENTITY, xf.origin + Vector3.UP * 0.08)
			_lit += 1
	for index in _spot_lights.size():
		_spot_lights[index].visible = index < _lit


## Whether a piece of the chosen kind may stand on level socket `index`, as
## far as the level and other pieces go (kolvers move; they do not count).
func _open_spot(index: int) -> bool:
	var key := "%s %d" % [_kind, index]
	if not _open_spots.has(key):
		var entry: Dictionary = _kinds[_kind]
		var socket: Dictionary = sockets()[index]
		var open := false
		for mine: Dictionary in entry["sockets"]:
			if Passen.fit(mine, socket):
				var reason := _spot(entry, Passen.mate(mine, socket, 0), -1)
				open = reason == "" or reason == "Er staat iemand in de weg"
				break
		_open_spots[key] = open
	return _open_spots[key]


## A soft light for a free socket; _light_spots gives it a ring or a bar.
func _make_spot_light() -> MeshInstance3D:
	if _ring_mesh == null:
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.28
		_ring_mesh.outer_radius = 0.4
		_ring_mesh.rings = 24
		_ring_mesh.ring_segments = 4
		_bar_mesh = BoxMesh.new()
		_bar_mesh.size = Vector3(1.0, 0.07, 0.07)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(socket_color, 0.7)
	var light := MeshInstance3D.new()
	light.name = "Plek"
	light.mesh = _ring_mesh
	light.material_override = material
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light.top_level = true
	light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(light)
	return light


## A small glowing ball on the socket the ghost would join.
func _make_socket_light() -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	mesh.radial_segments = 12
	mesh.rings = 6
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = 1
	var light := MeshInstance3D.new()
	light.name = "Aansluiting"
	light.mesh = mesh
	light.material_override = material
	light.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	light.top_level = true
	light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(light)
	return light


func _make_label() -> Label3D:
	var label := Label3D.new()
	label.top_level = true
	label.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0009
	label.font_size = 36
	Opschrift.dress(label)
	label.render_priority = 2
	label.outline_render_priority = 1
	add_child(label)
	return label
