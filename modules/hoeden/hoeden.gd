extends "res://core/module.gd"
## Hats. Every player wears a silly hat, so that the others can tell who is
## who: no two players wear the same one. A hat is a Hoed resource in `hoeden`.
## With the hat goes a face: a number that a kolver's doll makes its own looks
## from (pop.gd). The host decides; every peer knows everyone's hat and face.
##
## Every peer asks for its hat and face when a match starts, and gets one
## answer: the hat it asked for if nobody wears it, else the first that is
## free. With more players than hats the last ones go bareheaded.
##
## A peer asks for the hat it wore in the match before of this session, so a
## journey from level to level changes nobody's hat. Else it asks for the hat
## its player chose, which is kept with the face in `file` between sessions.
## A hat that was refused stays the player's choice: in a next session it may
## be free. What the host gave unasked is no choice. A player who never played
## gets a face of their own, kept in the file too, so their doll is the same
## in every game.
##
## Uses service "kolvers" (set_traits: the kolver's figure wears the hat and
## takes the face), duck-typed and optional.
## Service "hats":
##   kinds() -> Array[Dictionary]   [{id, label, icon, worn_by}]; worn_by: the
##                                  peer that wears it, or 0
##   hat_of(peer) -> String         "" for none
##   face_of(peer) -> int           0 for none
##   request_hat(id)                any peer, for itself; refused when another
##                                  player wears it
##   request_face(face)             any peer, for itself; any number but 0
## Bus: emits "hat.changed" {peer, hat, face} on every peer (hat "" and face 0
## when a peer leaves).
## Net: "hoeden:ask" [hat, face] (to the host; "" and 0 for whatever is
## given), "hoeden:set" [peer, hat, face] and "hoeden:all" {peer: [hat, face]}
## (to a peer that arrives).
## Hats survive "match.reset".
##
## Arguments:
##   --hoeden-bestand=PATH  the file of the local player's choice; "geen" for
##                          none: nothing is read or written, and the player
##                          takes what the host gives

const Args = preload("res://core/args.gd")
const Soort = preload("res://modules/hoeden/hoed.gd")
## In ctx.session: what the local player chose, {"hat", "face"}.
const SESSION_KEY := "hoeden"
## In ctx.session: the hat the local player wore last.
const WORN_KEY := "hoeden_op"
const NO_FILE := "geen"

## The hats to choose from, in the order the hat rack shows them and the
## order in which they are handed out.
@export var hoeden: Array[Soort] = []
## Where the local player's hat and face are kept between sessions.
@export var file := "user://hoed.json"

var _worn: Dictionary = {}  # peer id -> {"hat": String, "face": int}
## What the local player chose: {"hat", "face"}, hat "" for whichever is
## free. Empty when the player chose nothing and nothing is kept.
var _choice: Dictionary = {}
var _file := ""


func _module_setup() -> void:
	var given := Args.list(ctx.args, "hoeden-bestand")
	_file = str(given.back()) if not given.is_empty() else file
	ctx.net.on_event(&"hoeden:ask", _host_on_ask)
	ctx.net.on_host_event(&"hoeden:set", _on_set)
	ctx.net.on_host_event(&"hoeden:all", _on_all)
	ctx.provide(&"hats", self)


func _module_start() -> void:
	if ctx.net.is_host():
		ctx.net.peer_joined.connect(_host_on_joined)
		ctx.net.peer_left.connect(_host_on_left)
	_choice = _recall()
	_ask(str(ctx.session.get(WORN_KEY, _choice.get("hat", ""))), int(_choice.get("face", 0)))


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)
	if ctx.net.peer_left.is_connected(_host_on_left):
		ctx.net.peer_left.disconnect(_host_on_left)


# --- service ---------------------------------------------------------------

func kinds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for soort in hoeden:
		if soort != null and soort.id != "":
			out.append({"id": soort.id, "label": soort.label, "icon": soort.icon, "worn_by": _wearer(soort.id)})
	return out


func hat_of(peer_id: int) -> String:
	return str((_worn.get(peer_id, {}) as Dictionary).get("hat", ""))


func face_of(peer_id: int) -> int:
	return int((_worn.get(peer_id, {}) as Dictionary).get("face", 0))


func request_hat(id: String) -> void:
	if _find(id) == null:
		return
	var worn := face_of(ctx.net.local_id())
	var face := worn if worn != 0 else int(_choice.get("face", 0))
	_choose(id, face)
	_ask(id, face)


## Changes the face only: the hat the player wears stays on.
func request_face(face: int) -> void:
	if face == 0:
		return
	_choose(str(_choice.get("hat", "")), face)
	_ask(hat_of(ctx.net.local_id()), face)


func debug_text() -> String:
	var parts: Array[String] = []
	for peer_id: int in _worn:
		parts.append("%d %s" % [peer_id, hat_of(peer_id) if hat_of(peer_id) != "" else "-"])
	return "hats: %s" % (", ".join(parts) if not parts.is_empty() else "none")


# --- host ------------------------------------------------------------------

## A hat "" or one that cannot be had keeps the hat the peer wears, or gives
## the first free one; a face 0 keeps the face.
func _host_on_ask(sender: int, data: Variant) -> void:
	if not (data is Array) or (data as Array).size() < 2:
		return
	var hat := str(data[0])
	var face := int(data[1])
	if _find(hat) == null or not [0, sender].has(_wearer(hat)):
		hat = hat_of(sender) if hat_of(sender) != "" else _free_hat()
	if face == 0:
		face = face_of(sender) if face_of(sender) != 0 else _first_face(sender)
	if hat != hat_of(sender) or face != face_of(sender):
		ctx.net.broadcast(&"hoeden:set", [sender, hat, face])


## The peer's own hat comes when it asks.
func _host_on_joined(peer_id: int) -> void:
	var all := {}
	for worn_by: int in _worn:
		all[worn_by] = [hat_of(worn_by), face_of(worn_by)]
	ctx.net.send_to(peer_id, &"hoeden:all", all)


func _host_on_left(peer_id: int) -> void:
	if _worn.has(peer_id):
		ctx.net.broadcast(&"hoeden:set", [peer_id, "", 0])


## The first hat nobody wears, or "" when every hat is worn.
func _free_hat() -> String:
	for soort in hoeden:
		if soort != null and soort.id != "" and _wearer(soort.id) == 0:
			return soort.id
	return ""


## The face of a peer that brought none: never 0, the same in every game for
## the same peer id.
func _first_face(peer_id: int) -> int:
	return maxi(absi(hash(peer_id)) % 1000000, 1)


# --- every peer ------------------------------------------------------------

func _on_set(_sender: int, payload: Variant) -> void:
	var peer_id: int = payload[0]
	var hat: String = payload[1]
	var face: int = payload[2]
	if hat == "" and face == 0:
		_worn.erase(peer_id)
		ctx.bus.emit(&"hat.changed", {"peer": peer_id, "hat": "", "face": 0})
	else:
		_put_on(peer_id, hat, face)


func _on_all(_sender: int, payload: Variant) -> void:
	var all: Dictionary = payload
	for peer_id: int in all:
		_put_on(peer_id, str(all[peer_id][0]), int(all[peer_id][1]))


func _put_on(peer_id: int, hat: String, face: int) -> void:
	_worn[peer_id] = {"hat": hat, "face": face}
	if peer_id == ctx.net.local_id() and hat != "":
		ctx.session[WORN_KEY] = hat
	_show(peer_id)
	ctx.bus.emit(&"hat.changed", {"peer": peer_id, "hat": hat, "face": face})


func _show(peer_id: int) -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not kolvers.has_method("set_traits"):
		return
	var soort := _find(hat_of(peer_id))
	kolvers.set_traits(peer_id, {"hat": soort.model if soort != null else null, "face": face_of(peer_id)})


func _ask(hat: String, face: int) -> void:
	ctx.net.send_to_host(&"hoeden:ask", [hat, face])


## Keeps what the local player chose, for the next match and the next session.
func _choose(hat: String, face: int) -> void:
	_choice = {"hat": hat, "face": face}
	ctx.session[SESSION_KEY] = _choice
	_save(_choice)


## What the local player chose before: from this session, or at its start
## from the file. A player with neither gets a face of their own to keep.
func _recall() -> Dictionary:
	var kept: Variant = ctx.session.get(SESSION_KEY)
	if kept is Dictionary:
		return kept
	if _file == NO_FILE:
		return {}
	var read := _load()
	if read.is_empty():
		read = {"hat": "", "face": randi_range(1, 999999)}
		_save(read)
	ctx.session[SESSION_KEY] = read
	return read


func _load() -> Dictionary:
	if not FileAccess.file_exists(_file):
		return {}
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(_file))
	if not (read is Dictionary) or int(read.get("face", 0)) == 0:
		push_warning("[hoeden] cannot read %s: starting afresh" % _file)
		return {}
	return {"hat": str(read.get("hat", "")), "face": int(read["face"])}


func _save(kept: Dictionary) -> void:
	if _file == NO_FILE or int(kept.get("face", 0)) == 0:
		return
	var written := FileAccess.open(_file, FileAccess.WRITE)
	if written == null:
		push_warning("[hoeden] cannot write %s: %s" % [_file, error_string(FileAccess.get_open_error())])
		return
	written.store_string(JSON.stringify(kept, "\t"))
	written.close()


func _wearer(hat: String) -> int:
	for peer_id: int in _worn:
		if hat_of(peer_id) == hat:
			return peer_id
	return 0


func _find(id: String) -> Soort:
	for soort in hoeden:
		if soort != null and soort.id == id and id != "":
			return soort
	return null
