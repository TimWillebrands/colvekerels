extends "res://core/module.gd"
## A stand-in for verify-torengolf: the local player has played before the
## scenario starts. It gives them the experience of level N at the start of
## the match, as damage done by their ball, so that a scenario can look at a
## kolver's doll further along than a short run gets (modules/kolvers/pop.gd).
## A scenario adds it with the line
##   # args: --with=groei:res://.claude/skills/verify-torengolf/groei_nep.gd --groei-niveau=15
## (see scenarios/pop_gekleed.txt). Solo runs only: it speaks as the host.

func _module_start() -> void:
	var wanted := int(str(ctx.args.get("groei-niveau", 1)))
	var progress := ctx.service(&"progress")
	if progress == null or not ctx.net.is_host():
		return
	var me := ctx.net.local_id()
	for attempt in 200:
		if int(progress.level(me)) >= wanted:
			return
		# One level's worth at a time, so it never overshoots by much.
		var per_damage := maxf(float(progress.get(&"xp_per_damage")), 0.001)
		var missing := float(progress.get(&"first_level_xp")) + float(progress.get(&"level_xp_growth")) * float(progress.level(me))
		ctx.bus.emit(&"mob.hit", {"id": 0, "kind": "kaasdief", "pos": Vector3.ZERO, "amount": missing / per_damage, "by": me, "source": &"bal", "left": 0.0})
		await get_tree().create_timer(0.3).timeout
