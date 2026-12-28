extends Node3D
## Dolls side by side, to look at what pop.gd makes of the growth web: a row
## for every class in `figures`, and in it a doll for every entry of `goals`,
## whose player took the shortest way there. Run this scene from the editor
## (F6) after changing pop.tscn, a class's figure, the web or a hat.
##
## From a shell it can save what it shows and stop (needs a window, so use
## xvfb-run without a desktop):
##
##   godot --path . res://modules/kolvers/figuren/pop_proef.tscn -- --shot=/tmp/poppen.png
##
## More arguments: --klasse=mepper only that class, --doelen=a,b+c these
## goals, --gezicht=N the first doll's face, --kop frame the heads of the first
## row, --draai=DEG look from this far around the dolls (0 is their front; with
## 0,90,180 it saves three pictures, their names ending in -0, -90 and -180),
## --zelfde every doll the same face, --kaal no hats.

const Args = preload("res://core/args.gd")

## The figures to show, one row each, by the id of the class. Every one needs
## show_traits().
@export var figures: Dictionary[String, PackedScene] = {}
## The web the dolls' players took their nodes from.
@export var web: Groeiweb
## The ids of the nodes the players went for, from left to right. "" took
## nothing; "a+b" went for both; "meester:2" is the second of the three
## masters nearest to the class, "meesters" all three.
@export var goals: PackedStringArray = []
## The hats the dolls wear, handed out in turn. May be empty.
@export var hats: Array[PackedScene] = []
## The face of the first doll; every next doll's is one more.
@export var first_face := 1
## Metres between two dolls in a row, and between two rows.
@export var spacing := Vector2(1.1, 1.6)


func _ready() -> void:
	var args := Args.parse(OS.get_cmdline_user_args())
	var shown := goals
	if args.has("doelen"):
		shown = str(args["doelen"]).split(",")
	var rows: Array[String] = figures.keys()
	if args.has("klasse"):
		rows = [str(args["klasse"])]
	var face := int(str(args.get("gezicht", first_face)))
	var count := 0
	for row in rows.size():
		for column in shown.size():
			var doll := figures[rows[row]].instantiate() as Node3D
			doll.position = Vector3((column - (shown.size() - 1) * 0.5) * spacing.x, 0.0, row * spacing.y)
			add_child(doll)
			var held: Array[String] = []
			for goal in shown[column].split("+", false):
				for id in _nodes_of(rows[row], goal):
					held.append_array(web.route(rows[row], id))
			var traits := web.traits_of(held)
			traits["face"] = face if args.has("zelfde") else face + count
			if not hats.is_empty() and not args.has("kaal"):
				traits["hat"] = hats[count % hats.size()]
			doll.call(&"show_traits", traits)
			count += 1

	var camera := $Camera as Camera3D
	camera.fov = 30.0
	var depth := (rows.size() - 1) * spacing.y
	var middle := Vector3(0.0, 0.95, depth * 0.5)
	var half := Vector2(shown.size() * spacing.x * 0.5 + 0.2, 1.25 + depth * 0.25)
	var pitch := deg_to_rad(10.0 + 5.0 * (rows.size() - 1))
	if args.has("kop"):
		middle = Vector3(0.0, 1.68, 0.0)
		half.y = 0.36
		pitch = deg_to_rad(3.0)
	# Far enough to hold the row's width and the dolls' height.
	var size := get_viewport().get_visible_rect().size
	var reach := tan(deg_to_rad(camera.fov * 0.5))
	var away := maxf(half.x / (reach * size.x / size.y), half.y / reach) + depth * 0.5
	var shot := str(args.get("shot", ""))
	var turns := str(args.get("draai", 0.0)).split(",")
	for turn in turns:
		var from := Basis(Vector3.UP, deg_to_rad(float(turn))) * (Basis(Vector3.RIGHT, -pitch) * Vector3.BACK)
		camera.look_at_from_position(middle + from * away, middle)
		if shot == "":
			return
		for frame in 12:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path := shot if turns.size() == 1 else "%s-%s.png" % [shot.get_basename(), turn]
		var saved := get_viewport().get_texture().get_image().save_png(path)
		print("[pop_proef] %d dolls, saved %s: %s" % [count, path, error_string(saved)])
		if saved != OK:
			get_tree().quit(1)
			return
	get_tree().quit()


## The nodes a goal stands for: itself, or masters near the class.
func _nodes_of(kind: String, goal: String) -> Array[String]:
	if not goal.begins_with("meester:") and goal != "meesters":
		return [goal]
	var masters: Array[String] = []
	for knoop in web.nodes:
		if knoop.size == "meester":
			masters.append(knoop.id)
	masters.sort_custom(func(a: String, b: String) -> bool:
		return web.route(kind, a).size() < web.route(kind, b).size())
	masters.resize(3)
	return masters if goal == "meesters" else [masters[clampi(int(goal.get_slice(":", 1)) - 1, 0, 2)]]
