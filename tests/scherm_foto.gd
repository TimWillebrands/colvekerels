extends "res://core/module.gd"
## Photographs the screens with the real services behind them, to look at them:
##
##   godot --path . --resolution 1920x1080 -- --solo --ruleset=res://tests/oefenkaal.tscn \
##       --level=res://tests/bestorming_baan.tscn --with=... --with=foto:res://tests/scherm_foto.gd \
##       --foto-map=/tmp/foto
##
## tests/scherm_foto.slarp starts it with everything it needs. It is no test: it
## judges nothing. The campaign on the map is veldtochten/wiron.tres, told by
## a stand-in, for no level of it needs to be loaded for this.

class NepVeldtocht extends RefCounted:
	var campaign: Veldtocht = load("res://veldtochten/wiron.tres")
	var chosen := "winterpeil"

	func about() -> Dictionary:
		return {"id": campaign.id, "title": campaign.title, "prologue": campaign.prologue, "map": campaign.map,
				"hub_name": campaign.hub_name, "hub_at": campaign.hub_at, "in_one_go": true}

	func chapters() -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		var states := ["won", "open", "locked"]
		for index in campaign.chapters.size():
			var entry := campaign.chapters[index]
			out.append({"id": entry.id, "title": entry.title, "place": entry.place, "state": states[index],
					"line": ["Gewonnen: 17 van de 20 vaten behouden", "", "Eerst: Stroe"][index], "best": {},
					"intro": entry.intro, "map_at": entry.map_at})
		return out

	func difficulties() -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for entry in campaign.peilen:
			out.append({"id": entry.id, "label": entry.label, "line": entry.line, "chosen": entry.id == chosen})
		return out

	func request_difficulty(id: String) -> void:
		chosen = id

	func countdown() -> Dictionary:
		return {}

	func hardness() -> float:
		return 1.0


var _dir := "/tmp/foto"


func _module_setup() -> void:
	_dir = str(ctx.args.get("foto-map", _dir))
	DirAccess.make_dir_recursive_absolute(_dir)
	ctx.provide(&"campaign", NepVeldtocht.new())


func _module_start() -> void:
	_run.call_deferred()


func _run() -> void:
	var scherm: Node = get_parent().get_node(^"scherm")
	await _wait(2.0)
	await _shot("01_keuze")
	if ctx.service(&"classes") != null:
		var kinds: Array = ctx.service(&"classes").kinds()
		ctx.service(&"classes").request_class(str(kinds[0]["id"]))
	scherm.call(&"close_screen")
	await _wait(1.0)
	var towers: Object = ctx.service(&"towers")
	var me: Vector3 = ctx.service(&"kolvers").position_of(ctx.net.local_id())
	var ahead := Vector3(0, 0, -1)
	if ctx.service(&"kolvers").has_method(&"local_aim"):
		var aim: Variant = ctx.service(&"kolvers").local_aim()
		if aim is Dictionary and aim.has("yaw"):
			ahead = Vector3.FORWARD.rotated(Vector3.UP, float(aim["yaw"]))
	var side := ahead.cross(Vector3.UP)
	towers.request_build("pijltoren", me + ahead * 9.0 + side * 4.0, 0.0)
	towers.request_build("pijltoren", me + ahead * 14.0 - side * 5.0, 0.0)
	await _wait(6.0)
	await _shot("02_gebouwd")
	for id: int in towers.ids():
		if id == towers.ids()[0]:
			towers.get(&"_towers")[id].food = 0.0
	ctx.service(&"waves").request_next()
	ctx.bus.emit(&"tower.fed", {"id": 1, "kind": "pijltoren", "stof": "ijzer", "by": ctx.net.local_id(), "shots": 40.0,
			"metres": 63.0, "call": "kanjer", "pos": me})
	await _wait(0.5)
	await _shot("03_honger")
	scherm.call(&"toggle_book")
	await _wait(0.6)
	await _shot("04_boek_jij")
	var book: Node = scherm.get_node(^"%Boek")
	if ctx.service(&"progress") != null:
		for node in ["windmolen", "stormwieken", "drijfmolen", "aardmansgat"]:
			ctx.service(&"progress").request_team_node(node)
	await _wait(0.4)
	book.call(&"turn_to", true)
	await _wait(0.6)
	await _shot("05_boek_gilde")
	scherm.call(&"close_screen")
	await _wait(0.4)
	scherm.call(&"open_screen", scherm.get_node(^"%Kaartscherm"))
	await _wait(0.6)
	await _shot("06_kaart")
	var map: Node = scherm.get_node(^"%Kaartscherm").get_node(^"%Kaart")
	map.call(&"_point_at", map.call(&"screen_position", "duinen"))
	await _wait(0.4)
	await _shot("07_kaart_hoofdstuk")
	scherm.call(&"close_screen")
	await _wait(0.3)
	scherm.call(&"open_screen", scherm.get_node(^"%Einde"))
	await _wait(1.4)
	await _shot("08_einde")
	get_tree().quit()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dir.path_join(shot_name + ".png"))
	print("foto ", shot_name)
