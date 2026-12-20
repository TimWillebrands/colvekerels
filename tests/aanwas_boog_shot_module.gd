extends "res://core/module.gd"
## Puts the scene in a state worth a screenshot with tests/shot_module.gd:
##   --klasse=ID          choose this class first
##   --boog-kind=ID       hold a wind-up of this stroke kind ...
##   --boog-charge=0..1   ... at this charge, so the arc preview shows
##   --voorkant           turn the figure round and show the seat marker, to
##                        see the class model from the front


func _module_start() -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	var classes := ctx.service(&"classes")
	if classes != null and ctx.args.has("klasse"):
		classes.request_class(str(ctx.args["klasse"]))
	if ctx.args.has("voorkant"):
		await get_tree().create_timer(1.0).timeout
		var lijf := kolvers.local_kolver().get_node("Rig/Lijf") as Node3D
		lijf.rotation.y = PI
		var marker := lijf.get_node_or_null("Kenteken") as Node3D
		if marker != null:
			marker.visible = true
	var stroke := ctx.service(&"stroke")
	if stroke == null or not ctx.args.has("boog-kind"):
		return
	var kinds: Array = stroke.kind_ids()
	stroke.set("_kind_index", maxi(kinds.find(str(ctx.args["boog-kind"])), 0))
	stroke.set("_charge", float(str(ctx.args.get("boog-charge", 0.7))))
	# Hold the wind-up without a mouse: the charge stays where it was put.
	stroke.set("windup_seconds", 1000000.0)
	stroke.set("_charging", true)
