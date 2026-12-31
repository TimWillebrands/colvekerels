extends Control
## Signs over things in the world that ask for something: a tower without
## food, a tower asleep, the nests that must be broken, and the place the point
## of the agenda is about. They are drawn on
## the screen where the thing stands, always the same size, so they read from
## the far end of the field. One that is out of view waits at the edge of the
## screen, on the side to turn to.
##
## From near, a tower that eats also shows how much it still has, and a sling how far it
## is wound back for its next plane.
##
## speelbeeld.gd owns it and sets `ctx`. Reads, duck-typed: "towers" (ids,
## info), "supply" (stoffen: the pictures and colours; without it no tower
## goes hungry), "planes" (sling), "waves" (targets), "agenda" (now), "kolvers" (position_of).

const Dienst = preload("res://modules/scherm/dienst.gd")

const MOON := preload("res://sfeer/papier/beelden/slaap.png")
const SKULL := preload("res://sfeer/papier/beelden/schedel.png")
const QUILL := preload("res://sfeer/papier/beelden/veer.png")
const LOCK := preload("res://sfeer/papier/beelden/slot.png")

## Seconds between two looks at the towers and nests.
@export var look_seconds := 0.2
@export_group("Towers")
## A tower that has run empty is asked for from this far, in metres.
@export var hungry_metres := 140.0
## From this near a tower shows what it still has; from anywhere when the ball
## at the player's feet is what it eats.
@export var load_metres := 16.0
## Metres above the tower's top.
@export var above := 1.1
## At the edge of the screen stand at most so many signs of hungry towers:
## those of the nearest.
@export_range(0, 12) var most_at_edge := 3
## The sign of the agenda goes when the player is this near.
@export var agenda_metres := 4.0
@export_group("Nests")
## A nest that sleeps or is still locked is drawn this much smaller.
@export_range(0.3, 1.0, 0.05) var quiet_size := 0.62
## Its name shows from this near, or when the player looks at it.
@export var name_metres := 40.0
## Looking at it: this many pixels from the middle of the screen.
@export var name_pixels := 150.0
@export_group("Drawing")
@export var radius := 20.0
@export var radius_nest := 24.0
## Pixels from the edge of the screen a mark waits at.
@export var margin := Vector2(70.0, 120.0)
@export var paper := Color(0.86, 0.78, 0.62)
@export var ink := Color(0.169, 0.129, 0.094)
@export var alarm := Color(0.62, 0.15, 0.12)
@export var words_size := 19
@export var words_colour := Color(1.0, 0.96, 0.86)
@export var empty_bar := Color(0.23, 0.17, 0.12, 0.85)

var ctx: RefCounted

var _elapsed := 1.0
var _clock := 0.0
var _signs: Array[Dictionary] = []  # {pos, icon, colour, share, text, kind}
var _icons := {}   # stof -> Texture2D or null
var _colours := {} # stof -> Color
var _at_foot := ""  # the kind of ball the next stroke plays
var _said: Array[Rect2] = []  # where words already stand, this frame


func _process(delta: float) -> void:
	if ctx == null or not is_visible_in_tree():
		return
	_clock += delta
	_elapsed += delta
	if _elapsed >= look_seconds:
		_elapsed = 0.0
		_look()
	queue_redraw()


# --- what there is to show ---------------------------------------------------

func _look() -> void:
	_signs.clear()
	var me: Variant = Dienst.ask(ctx, &"kolvers", &"position_of", [Dienst.local_id(ctx)])
	var from: Vector3 = me if me is Vector3 else Vector3.ZERO
	_at_foot = str((Dienst.ask(ctx, &"stroke", &"foot_ball", [], {}) as Dictionary).get("kind", ""))
	if Dienst.has(ctx, &"supply", &"stoffen"):
		if _colours.is_empty():
			_learn_stoffen()
		for id: Variant in Dienst.ask(ctx, &"towers", &"ids", [], []):
			_look_at_tower(Dienst.ask(ctx, &"towers", &"info", [id], {}), from)
	for nest: Dictionary in Dienst.ask(ctx, &"waves", &"targets", [], []):
		if bool(nest.get("down", false)):
			continue
		_signs.append({
			"kind": "nest", "pos": (nest["pos"] as Vector3) + Vector3.UP * 4.0, "icon": SKULL,
			"open": bool(nest.get("open", true)),
			"quiet": bool(nest.get("asleep", false)) or not bool(nest.get("open", true)), "far": from.distance_to(nest["pos"]),
			"share": float(nest.get("hp", 0.0)) / maxf(float(nest.get("hp_max", 1.0)), 1.0),
			"text": str(nest.get("label", "")) + ("  ·  slaapt" if bool(nest.get("asleep", false)) else ""),
		})
	var point: Dictionary = Dienst.ask(ctx, &"agenda", &"now", [], {})
	if point.get("place") is Vector3 and from.distance_to(point["place"]) > agenda_metres:
		_signs.append({
			"kind": "agenda", "pos": (point["place"] as Vector3) + Vector3.UP * 2.4, "icon": QUILL,
			"far": from.distance_to(point["place"]), "text": str(point.get("title", "")),
		})


func _look_at_tower(info: Dictionary, from: Vector3) -> void:
	var stof := str(info.get("stof", ""))
	var sling: Dictionary = Dienst.ask(ctx, &"planes", &"sling", [int(info.get("id", -1))], {}) if stof == "" else {}
	if not sling.is_empty():
		stof = str(sling["fuel"])
	if stof == "" or not bool(info.get("ready", false)):
		return
	var at: Vector3 = info["pos"]
	var far := from.distance_to(at)
	var mark := {
		"pos": at + Vector3.UP * (float(info.get("height", 4.0)) + above), "far": far, "stof": stof,
		"share": float(info.get("load", 0.0)) / maxf(float(info.get("load_max", 1.0)), 1.0),
	}
	if not sling.is_empty():
		mark["share"] = 1.0 - float(sling["left"]) / maxf(float(sling["total"]), 0.01)
		if far > load_metres and (stof != _at_foot or far > hungry_metres):
			return
		mark.merge({"kind": "voorraad", "icon": _icons.get(stof)})
	elif float(info.get("asleep", 0.0)) > 0.0:
		mark.merge({"kind": "slaap", "icon": MOON})
	elif float(info.get("load", 0.0)) < 1.0:
		if far > hungry_metres:
			return
		mark.merge({"kind": "honger", "icon": _icons.get(stof)})
	elif far <= load_metres or (stof == _at_foot and far <= hungry_metres):
		mark.merge({"kind": "voorraad", "icon": _icons.get(stof)})
	else:
		return
	_signs.append(mark)


func _learn_stoffen() -> void:
	for entry: Dictionary in Dienst.ask(ctx, &"supply", &"stoffen", [], []):
		var id := str(entry.get("id", ""))
		var path := str(entry.get("icon", ""))
		_icons[id] = load(path) if path != "" and ResourceLoader.exists(path) else null
		_colours[id] = Dienst.colour(entry.get("colour"), ink)


# --- drawing -----------------------------------------------------------------

func _draw() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var at_edge := 0
	# The nearest last, so it lies on top; and counted first at the edge.
	var order := _signs.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["far"] < b["far"])
	var seen: Array = []
	_said.clear()
	for mark: Dictionary in order:
		var spot := _place(camera, mark["pos"])
		if bool(spot["edge"]):
			if mark["kind"] in ["voorraad", "slaap"] or bool(mark.get("quiet", false)):
				continue
			if mark["kind"] == "honger":
				at_edge += 1
				if at_edge > most_at_edge:
					continue
		seen.append([mark, spot])
	# Names are handed out before anything is drawn: the agenda first, then
	# the nearest. One that would lie over another stays away.
	for entry: Array in seen:
		if entry[0]["kind"] == "agenda":
			_give_name(entry[0], entry[1])
	for entry: Array in seen:
		if entry[0]["kind"] == "nest":
			_give_name(entry[0], entry[1])
	seen.reverse()
	for entry: Array in seen:
		_draw_sign(entry[0], entry[1])


## Puts where the words of a sign go in its spot, when there is room for them.
func _give_name(mark: Dictionary, spot: Dictionary) -> void:
	if spot["edge"]:
		return
	var at: Vector2 = spot["at"]
	if bool(mark.get("quiet", false)) and float(mark["far"]) > name_metres \
			and at.distance_to(size * 0.5) > name_pixels:
		return
	var words := "%s  ·  %d m" % [mark["text"], roundi(mark["far"])]
	var font := get_theme_font(&"font", &"Label")
	var width := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, words_size).x
	var foot := at + Vector2(-width * 0.5, -_size_of(mark) - 10.0)
	var box := Rect2(foot + Vector2(-6.0, -words_size - 2.0), Vector2(width + 12.0, words_size + 8.0))
	for other in _said:
		if other.intersects(box):
			return
	_said.append(box)
	spot["words"] = words
	spot["foot"] = foot


func _size_of(mark: Dictionary) -> float:
	if mark["kind"] != "nest":
		return radius
	return radius_nest * (quiet_size if bool(mark.get("quiet", false)) else 1.0)


## Where a place in the world is on this control, held inside the margin.
## {at, edge, turn}: turn points from the middle to it when it is out of view.
func _place(camera: Camera3D, pos: Vector3) -> Dictionary:
	var middle := size * 0.5
	var local := camera.global_transform.affine_inverse() * pos
	var inside := Rect2(margin, size - margin * 2.0)
	if local.z < -0.1:
		var at := get_global_transform_with_canvas().affine_inverse() * camera.unproject_position(pos)
		if inside.has_point(at):
			return {"at": at, "edge": false, "turn": Vector2.ZERO}
		var way := (at - middle).normalized()
		return {"at": _to_edge(middle, way, inside), "edge": true, "turn": way}
	# Behind the player: left or right, low on the screen.
	var side := Vector2(signf(local.x) if absf(local.x) > 0.01 else 1.0, 0.25).normalized()
	return {"at": _to_edge(middle, side, inside), "edge": true, "turn": side}


func _to_edge(middle: Vector2, way: Vector2, inside: Rect2) -> Vector2:
	var reach := inside.size * 0.5
	var steps := INF
	if absf(way.x) > 0.001:
		steps = reach.x / absf(way.x)
	if absf(way.y) > 0.001:
		steps = minf(steps, reach.y / absf(way.y))
	return middle + way * steps


func _draw_sign(mark: Dictionary, spot: Dictionary) -> void:
	var at: Vector2 = spot["at"]
	var kind: String = mark["kind"]
	var font := get_theme_font(&"font", &"Label")
	if kind == "voorraad":
		_draw_load(at, mark)
		return
	var pulse := 0.5 + 0.5 * sin(_clock * 5.0)
	var round_size := _size_of(mark)
	if kind == "agenda":
		round_size += pulse * 2.0
	if kind == "honger":
		round_size += pulse * 2.5
	var ring := alarm if kind == "honger" else ink
	if spot["edge"]:
		var way: Vector2 = spot["turn"]
		var tip := at + way * (round_size + 13.0)
		var foot := at + way * (round_size + 1.0)
		var across := way.orthogonal() * 8.0
		draw_colored_polygon(PackedVector2Array([tip, foot + across, foot - across]), ring)
	elif kind != "nest":
		draw_colored_polygon(PackedVector2Array([at + Vector2(0, round_size + 11.0), at + Vector2(8, round_size - 3.0),
				at + Vector2(-8, round_size - 3.0)]), ring)
	draw_circle(at, round_size + 2.5, ring)
	draw_circle(at, round_size - 0.5, paper)
	var shut: bool = kind == "nest" and not mark["open"]
	var picture: Texture2D = LOCK if shut else mark.get("icon")
	if picture != null:
		var side := round_size * 1.45
		draw_texture_rect(picture, Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side), false)
	else:
		draw_circle(at, round_size * 0.55, _colours.get(mark.get("stof", ""), ink))
	if kind != "nest" and kind != "agenda":
		return
	if kind == "nest" and not bool(mark.get("quiet", false)):
		_draw_bar(at + Vector2(0, round_size + 10.0), 58.0, float(mark["share"]), alarm)
	if spot.has("words"):
		var words: String = spot["words"]
		var foot: Vector2 = spot["foot"]
		draw_string_outline(font, foot, words, HORIZONTAL_ALIGNMENT_LEFT, -1, words_size, 7, ink)
		draw_string(font, foot, words, HORIZONTAL_ALIGNMENT_LEFT, -1, words_size, words_colour)


## Small, for a tower that has enough: what it eats and how much is left.
func _draw_load(at: Vector2, mark: Dictionary) -> void:
	var icon: Texture2D = mark.get("icon")
	if icon != null:
		draw_texture_rect(icon, Rect2(at + Vector2(-40, -10), Vector2(20, 20)), false)
	_draw_bar(at + Vector2(9, 0), 52.0, float(mark["share"]), _colours.get(mark["stof"], ink))


func _draw_bar(middle: Vector2, width: float, share: float, colour: Color) -> void:
	var box := Rect2(middle - Vector2(width * 0.5, 4.0), Vector2(width, 8.0))
	draw_rect(box.grow(2.0), ink)
	draw_rect(box, empty_bar)
	draw_rect(Rect2(box.position, Vector2(width * clampf(share, 0.0, 1.0), box.size.y)), colour.lightened(0.15))
