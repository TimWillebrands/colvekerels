@tool
class_name Steektrap
extends StaticBody3D
## A straight flight of stairs. Its origin is the middle of its lowest edge; it
## climbs `rise` metres over `run` metres toward -Z. The steps are looks: it
## collides as one smooth slope, so a kolver keeps their speed on it.

const Kit = preload("res://bouwdoos/kit.gd")
const Metsel = preload("res://bouwdoos/metsel.gd")

@export_range(0.5, 10.0, 0.1) var width := 2.0:
	set(value):
		width = value
		_rebuild()
@export_range(0.1, 30.0, 0.05) var rise := 3.0:
	set(value):
		rise = value
		_rebuild()
@export_range(0.2, 60.0, 0.05) var run := 6.0:
	set(value):
		run = value
		_rebuild()
@export_enum("planken", "natuursteen", "baksteen", "plavuizen") var tread := "planken":
	set(value):
		tread = value
		_rebuild()
@export_enum("balk", "natuursteen", "baksteen") var side := "balk":
	set(value):
		side = value
		_rebuild()

const THICK := 0.35


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	Kit.clear(self)
	var slope := atan2(rise, run)
	var long := Vector2(run, rise).length()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, THICK, long)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.transform = Transform3D(Basis(Vector3.RIGHT, slope), Vector3(0.0, rise * 0.5, -run * 0.5))
	collider.position += collider.basis.y * -THICK * 0.5
	collider.set_meta(Kit.MARK, true)
	add_child(collider, false, Node.INTERNAL_MODE_BACK)
	if not Metsel.seen():
		return
	var work := Metsel.new(global_transform)
	var steps := maxi(roundi(rise / 0.24), 1)
	var up := rise / steps
	var deep := run / steps
	for step in steps:
		# The slope runs through the middle of the treads.
		var y := up * (step + 0.5)
		var z := -deep * step
		work.panel(Metsel.rect(0.0, 0.0, width, deep), [],
				Transform3D(Basis(Vector3.RIGHT, -PI / 2.0), Vector3(-width * 0.5, y, z)), tread, Vector2(0.0, step * 0.37))
		work.panel(Metsel.rect(0.0, 0.0, width, up), [], Transform3D(Basis.IDENTITY, Vector3(-width * 0.5, y - up, z)), side)
	var lean := Basis(Vector3.RIGHT, slope)
	var under := lean * Basis(Vector3.RIGHT, PI / 2.0)
	work.panel(Metsel.rect(0.0, 0.0, width, long), [],
			Transform3D(under, lean.y * -THICK + lean.z * -long - Vector3.RIGHT * width * 0.5), tread)
	for hand: float in [-1.0, 1.0]:
		var face := lean * Basis(Vector3.UP, hand * PI / 2.0)
		var start := Vector3.RIGHT * hand * width * 0.5 + (Vector3.ZERO if hand > 0.0 else lean.z * -long)
		work.panel(Metsel.rect(0.0, -THICK, long, THICK + 0.12), [], Transform3D(face, start), side)
	work.show_in(self, Kit.MARK)
