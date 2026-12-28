class_name SlagSoort
extends Resource
## One kind of stroke. The stroke module holds a list of these; add, remove
## or change them in the inspector.

## What code and other players' games call it. Keep it short and stable.
@export var id := "drijf"
## What the player reads.
@export var label := "Drijfslag"
## One line for the player: what this stroke is good for.
@export var hint := ""
## A picture for the screens; may stay empty.
@export var icon: Texture2D
## Seconds after this stroke before the player can wind up the next one, of
## any kind. The bonus slag.herstel shortens it.
@export_range(0.0, 30.0, 0.01) var cooldown := 2.0
## The bonus (a key of the "mods" service) a player needs above 0 to have this
## stroke, such as one a class grants. Empty: everyone has it.
@export var needs := ""

@export_group("Automatic")
## Hold to keep striking, once every `cooldown`, always at full speed, instead
## of winding up and letting go. slag.opwinden and slag.vol do nothing for it.
@export var automatic := false
## How far a ball may leave beside where the player aims, in degrees. The
## bonus slag.spreiding makes it narrower: spread / (1 + v).
@export_range(0.0, 30.0, 0.1) var spread_deg := 0.0
## The kind of ball it tees, by its name in the balls module. It always tees
## its own then and plays no ball that lies in reach. Empty: the module's
## `tee_ball`, or the ball in reach.
@export var ball := ""

@export_group("Flight")
## How steeply the ball leaves, in degrees above the ground.
@export_range(0.0, 80.0, 0.5) var loft_deg := 10.0
## How much looking up or down adds to the loft: 0 keeps it as it is, 1 makes
## the ball go where the player looks.
@export_range(0.0, 1.0, 0.05) var pitch_gain := 0.5
## Looking down never makes the ball leave lower than this, in degrees. Below
## 0 it can be struck downward, from a deck or a tower.
@export_range(-60.0, 0.0, 1.0) var lowest_deg := 0.0
## Ball speed in m/s at the weakest and at the fullest wind-up.
@export var min_speed := 8.0
@export var max_speed := 48.0
## 1 is topspin (runs on), 0 is none, -1 is backspin (bites and stops).
@export_range(-1.0, 1.0, 0.05) var spin := 0.0

@export_group("Hitting spirits")
## Damage of a direct hit, as a factor on what the ball's mass and speed give.
@export_range(0.0, 10.0, 0.05) var damage := 1.0
## How tough a spirit is to this ball, as a factor on its own toughness.
## Below 1 the ball goes through more of them; above 1 it is stopped sooner.
@export_range(0.0, 10.0, 0.05) var pass_resistance := 1.0
## How much of its bounce off a spirit the ball keeps. Near 0 it drops where it hit.
@export_range(0.0, 1.0, 0.05) var rebound := 1.0
## Damage of the impact (the pull and the explosion around it), as a factor on
## the spirits module's own. Above 0 the ball explodes at its first touch after
## the stroke, whatever it touches, and is gone. 0: this stroke makes no impact
## and keeps its ball.
@export_range(0.0, 10.0, 0.05) var impact := 0.0

@export_group("Growth with distance flown")
## Metres through the air at which the ball has grown to `flown_damage`.
@export_range(1.0, 200.0, 1.0) var flown_full := 40.0
## Damage after that many metres, as a factor on `damage`. 1: no growth.
@export_range(1.0, 10.0, 0.05) var flown_damage := 1.0

@export_group("Growth with distance rolled")
## Metres over the ground at which the ball's colour has fully deepened: the
## end of the first stage. All three at 0: the ball does not heat up.
@export_range(0.0, 200.0, 0.5) var coloured_at := 0.0
## Metres at which it glows at its brightest: the end of the second stage.
@export_range(0.0, 200.0, 0.5) var glowing_at := 0.0
## Metres at which it throws all its sparks and has grown fully: the end of
## the third stage.
@export_range(0.0, 200.0, 0.5) var blazing_at := 0.0
## Damage of a ball that has grown fully, as a factor on `damage`.
@export_range(1.0, 10.0, 0.05) var rolled_damage := 1.0
## `pass_resistance` of a ball that has grown fully, as a factor on it.
@export_range(0.0, 1.0, 0.01) var rolled_resistance := 1.0
## Below this speed, in m/s, the ball stops growing, however far it rolls,
## and cools down. 0: it never cools, and keeps what it has grown until it
## comes to rest.
@export_range(0.0, 30.0, 0.1) var cools_below := 0.0
## Metres of growth it loses per second while it is that slow. A fully grown
## ball is cold after `blazing_at` divided by this many seconds.
@export_range(0.0, 200.0, 0.5) var cooling_rate := 14.0

@export_group("Aiming")
## How many times nearer the view comes at full wind-up. 1: no zoom.
@export_range(1.0, 6.0, 0.1) var zoom := 1.0
## Metres of the ball's path shown while winding up. The rest is judgment.
@export_range(0.0, 200.0, 1.0) var preview_length := 30.0
## Metres between two dots of that path, and the radius of a dot.
@export_range(0.1, 5.0, 0.05) var preview_spacing := 0.8
@export_range(0.01, 0.3, 0.005) var preview_dot := 0.07


## What a ball's growth, in metres, becomes in `seconds` in which it rolled
## `way` metres at `speed`. It never grows past `blazing_at`, so a ball that
## rolled on for long does not stay hot for longer once it is slow.
func growth_after(growth: float, way: float, speed: float, seconds: float) -> float:
	if speed < cools_below:
		return maxf(growth - cooling_rate * seconds, 0.0)
	return minf(growth + way, blazing_at)


## How hot a ball is with this growth: 0 cold, 1 coloured, 2 glowing,
## 3 blazing, and everything in between.
func heat_after(growth: float) -> float:
	if blazing_at <= 0.0:
		return 0.0
	if growth < coloured_at:
		return growth / coloured_at
	if growth < glowing_at:
		return 1.0 + (growth - coloured_at) / (glowing_at - coloured_at)
	if growth < blazing_at:
		return 2.0 + (growth - glowing_at) / (blazing_at - glowing_at)
	return 3.0


## Factor on a direct hit's damage after flying this far, with this growth.
func damage_after(flown: float, growth: float) -> float:
	return damage * lerpf(1.0, flown_damage, clampf(flown / maxf(flown_full, 0.1), 0.0, 1.0)) \
			* lerpf(1.0, rolled_damage, heat_after(growth) / 3.0)


## Factor on a spirit's toughness with this growth.
func resistance_after(growth: float) -> float:
	return pass_resistance * lerpf(1.0, rolled_resistance, heat_after(growth) / 3.0)
