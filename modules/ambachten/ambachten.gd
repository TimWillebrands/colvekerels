extends "res://core/module.gd"
## Classes. Every kolver is a Mepper, a Bouwkundige, a Hardrijder or a
## Ratelaar (or whatever `ambachten` holds). A class is an Ambacht resource: its text, its colour, its look and
## the bonuses it grants through the "mods" service, under source "ambacht" of
## that peer. The host decides; every peer knows everyone's class.
##
## The four in ambachten.tscn and the "mods" keys they grant:
##   mepper  slag.schade, slag.kracht, slag.opwinden (a heavy, slow swing),
##           and its signature slag.vol: extra ball speed for a stroke at full
##           wind-up (read by slag). Strong at striking balls at spirits.
##   bouwkundige  bouw.korting, bouw.tempo, bouw.toren_bereik, slag.schade (less),
##           and its signature knal.ladingen + knal.herladen: one more blast,
##           sooner back, to get to where the next tower goes.
##   hardrijder  loop.snelheid, loop.sprong, slag.schade (less), and its
##           signature loop.dras: much faster through the bog (read by
##           kolvers). For crossing the map and reaching what is built.
##   ratelaar  slag.schade (less) and its signature slag.ratel: the Ratelslag, a
##           stroke that goes on for as long as the button is held (read by
##           slag). For who would rather keep striking than aim.
##
## Uses services "waves" (phase(), to know when classes may change; without
## it they always may), "mods" (set_source) and "kolvers" (set_look), all
## duck-typed and optional.
## Service "classes":
##   kinds() -> Array[Dictionary]   [{id, label, motto, description, color, icon}]
##   class_of(peer) -> String       "" until chosen
##   request_class(kind)            any peer, for itself
##   can_change() -> bool
## Bus: emits "class.changed" {peer, kind} on every peer (kind "" when a peer
## leaves). Reacts to "waves.phase" and "kolver.spawned".
## Net: "ambachten:ask" (to the host), "ambachten:set" [peer, kind] and
## "ambachten:all" {peer: kind} (late joiners).
## Classes survive "match.reset". The class the local player asked for and got
## is kept in ctx.session and asked for again in the next match; the default
## class is not, so a player who never chose still gets to choose there.

const Soort = preload("res://modules/ambachten/ambacht.gd")
const SESSION_KEY := "ambachten"

## The classes to choose from, in the order the picker shows them.
@export var ambachten: Array[Soort] = []
## Given to a peer who has not chosen when the first wave starts, so the game
## works without a class picker.
@export var default_class := "mepper"
## The phases of the "waves" service in which a class may be chosen or changed.
@export var change_phases: Array[StringName] = [&"wacht", &"eb"]
## Without a "waves" service there is no moment to wait for: hand out the
## default class as soon as a peer arrives.
@export var default_without_waves := true

var _classes: Dictionary = {}  # peer id -> class id
var _asked := ""  # what the local player asked for last


func _module_setup() -> void:
	ctx.net.on_event(&"ambachten:ask", _host_on_ask)
	ctx.net.on_event(&"ambachten:set", _on_set)
	ctx.net.on_event(&"ambachten:all", _on_all)
	ctx.bus.on(&"waves.phase", _on_waves_phase)
	ctx.bus.on(&"kolver.spawned", _on_kolver_spawned)
	ctx.provide(&"classes", self)


func _module_start() -> void:
	# Before the defaults are handed out: the class chosen in an earlier match.
	var kept := str(ctx.session.get(SESSION_KEY, ""))
	if kept != "":
		request_class(kept)
	if not ctx.net.is_host():
		return
	ctx.net.peer_joined.connect(_host_on_joined)
	ctx.net.peer_left.connect(_host_on_left)
	for peer_id in ctx.net.ready_peers():
		_host_maybe_default(peer_id)


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)
	if ctx.net.peer_left.is_connected(_host_on_left):
		ctx.net.peer_left.disconnect(_host_on_left)


# --- service ---------------------------------------------------------------

func kinds() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for soort in ambachten:
		if soort != null:
			out.append({
				"id": soort.id, "label": soort.label, "motto": soort.motto,
				"description": soort.description, "color": soort.color, "icon": soort.icon,
			})
	return out


func class_of(peer_id: int) -> String:
	return str(_classes.get(peer_id, ""))


func request_class(kind: String) -> void:
	_asked = kind
	ctx.net.send_to_host(&"ambachten:ask", kind)


func can_change() -> bool:
	var waves := ctx.service(&"waves")
	if waves == null or not waves.has_method("phase"):
		return true
	return change_phases.has(StringName(waves.phase()))


func debug_text() -> String:
	var parts: Array[String] = []
	for peer_id: int in _classes:
		parts.append("%d %s" % [peer_id, _classes[peer_id]])
	return "classes: %s" % (", ".join(parts) if not parts.is_empty() else "none")


# --- host ------------------------------------------------------------------

func _host_on_ask(sender: int, data: Variant) -> void:
	var kind := str(data)
	if _find(kind) == null or class_of(sender) == kind or not can_change():
		return
	_host_assign(sender, kind)


func _host_assign(peer_id: int, kind: String) -> void:
	var soort := _find(kind)
	var mods := ctx.service(&"mods")
	if mods != null and mods.has_method("set_source"):
		var granted: Dictionary = soort.mods.duplicate() if soort != null else {}
		mods.set_source(peer_id, &"ambacht", granted)
	ctx.net.broadcast(&"ambachten:set", [peer_id, kind])


func _host_maybe_default(peer_id: int) -> void:
	if class_of(peer_id) != "" or _find(default_class) == null:
		return
	var waves := ctx.service(&"waves")
	if waves == null or not waves.has_method("phase"):
		if default_without_waves:
			_host_assign(peer_id, default_class)
	elif not can_change():
		_host_assign(peer_id, default_class)


func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"ambachten:all", _classes.duplicate())
	_host_maybe_default(peer_id)


func _host_on_left(peer_id: int) -> void:
	if not _classes.has(peer_id):
		return
	var mods := ctx.service(&"mods")
	if mods != null and mods.has_method("set_source"):
		mods.set_source(peer_id, &"ambacht", {})
	ctx.net.broadcast(&"ambachten:set", [peer_id, ""])


func _on_waves_phase(data: Dictionary) -> void:
	if not ctx.net.is_host() or change_phases.has(StringName(str(data.get("phase", "")))):
		return
	for peer_id in ctx.net.ready_peers():
		_host_maybe_default(peer_id)


# --- every peer ------------------------------------------------------------

func _on_set(_sender: int, payload: Variant) -> void:
	var peer_id: int = payload[0]
	var kind: String = payload[1]
	if kind == "":
		_classes.erase(peer_id)
	else:
		_classes[peer_id] = kind
		_show_look(peer_id)
		if peer_id == ctx.net.local_id() and kind == _asked:
			ctx.session[SESSION_KEY] = kind
	ctx.bus.emit(&"class.changed", {"peer": peer_id, "kind": kind})


func _on_all(_sender: int, payload: Variant) -> void:
	var all: Dictionary = payload
	for peer_id: int in all:
		_classes[peer_id] = str(all[peer_id])
		_show_look(peer_id)
		ctx.bus.emit(&"class.changed", {"peer": peer_id, "kind": _classes[peer_id]})


func _on_kolver_spawned(data: Dictionary) -> void:
	_show_look(int(data.get("peer", 0)))


func _show_look(peer_id: int) -> void:
	var soort := _find(class_of(peer_id))
	var kolvers := ctx.service(&"kolvers")
	if soort == null or soort.look == null or kolvers == null or not kolvers.has_method("set_look"):
		return
	kolvers.set_look(peer_id, soort.look)


func _find(id: String) -> Soort:
	for soort in ambachten:
		if soort != null and soort.id == id:
			return soort
	return null
