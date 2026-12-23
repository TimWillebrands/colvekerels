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
@export_range(0.0, 30.0, 0.1) var cooldown := 2.0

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
## the spirits module's own. 0: this stroke makes no impact.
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

@export_group("Aiming")
## How many times nearer the view comes at full wind-up. 1: no zoom.
@export_range(1.0, 6.0, 0.1) var zoom := 1.0
## Metres of the ball's path shown while winding up. The rest is judgment.
@export_range(0.0, 200.0, 1.0) var preview_length := 30.0
## Metres between two dots of that path, and the radius of a dot.
@export_range(0.1, 5.0, 0.05) var preview_spacing := 0.8
@export_range(0.01, 0.3, 0.005) var preview_dot := 0.07


## How hot a ball is after rolling this far: 0 cold, 1 coloured, 2 glowing,
## 3 blazing, and everything in between.
func heat_after(rolled: float) -> float:
	if blazing_at <= 0.0:
		return 0.0
	if rolled < coloured_at:
		return rolled / coloured_at
	if rolled < glowing_at:
		return 1.0 + (rolled - coloured_at) / (glowing_at - coloured_at)
	if rolled < blazing_at:
		return 2.0 + (rolled - glowing_at) / (blazing_at - glowing_at)
	return 3.0


## Factor on a direct hit's damage after flying and rolling this far.
func damage_after(flown: float, rolled: float) -> float:
	return damage * lerpf(1.0, flown_damage, clampf(flown / maxf(flown_full, 0.1), 0.0, 1.0)) \
			* lerpf(1.0, rolled_damage, heat_after(rolled) / 3.0)


## Factor on a spirit's toughness after rolling this far.
func resistance_after(rolled: float) -> float:
	return pass_resistance * lerpf(1.0, rolled_resistance, heat_after(rolled) / 3.0)
