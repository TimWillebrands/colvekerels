extends "res://modules/bouwsels/bouwstuk.gd"
## A zipline: two poles and a rope (see bouwstuk.gd). Its numbers say how a
## ride on it feels; rit.gd rides it and the bouwsels module decides when a
## kolver grabs it. Change them in tokkelbaan.tscn.

@export_group("Grabbing")
## How far beside the rope (seen from above) a kolver still catches it, in metres.
@export_range(0.1, 3.0, 0.05) var grab_side := 0.9
## A kolver on its way up catches the rope from this many metres below it
## (feet to rope), so a jump from under the line reaches it.
@export_range(1.0, 8.0, 0.1) var grab_below := 4.0
## A kolver that is not on its way up catches the rope only when it is at
## most this many metres above its feet: when its hands pass the rope. Keep it
## above `hang`.
@export_range(0.5, 5.0, 0.05) var grab_reach := 2.8
## No grabbing this close to a pole, in metres along the rope.
@export_range(0.0, 3.0, 0.05) var end_margin := 0.6
## Seconds after letting go before the same rope can be caught again.
@export_range(0.0, 3.0, 0.05) var regrab_seconds := 0.6

@export_group("Hanging")
## Metres from the rope down to the rider's feet.
@export_range(1.0, 4.0, 0.05) var hang := 2.5
## Metres the rider hangs beside the rope, so the body passes the poles.
@export_range(0.0, 1.5, 0.05) var side_offset := 0.55
## Height of the rider's hands above the feet; the strap runs from there to the rope.
@export_range(0.5, 3.0, 0.05) var hand_height := 1.85
## How fast a rider is drawn to hanging height after the grab, in metres per second.
@export_range(1.0, 40.0, 0.5) var pull_speed := 10.0

@export_group("Sliding")
## Gravity along the rope, in metres per second squared. 18 is a kolver's own.
@export_range(0.0, 60.0, 0.5) var slide_gravity := 18.0
## Share of the speed lost per second to the rope.
@export_range(0.0, 2.0, 0.01) var drag := 0.15
## Upward speed added when a rider jumps off, in metres per second.
@export_range(0.0, 15.0, 0.1) var release_hop := 4.0

@export_group("Hook")
## Speed the hook drives a rider along the rope, in metres per second, when the
## rider's "tokkel.haak" is above 0; "tokkel.snelheid" adds a fraction.
@export_range(0.0, 30.0, 0.5) var hook_speed := 7.0
## How fast the hook reaches that speed, in metres per second squared.
@export_range(1.0, 100.0, 1.0) var hook_accel := 14.0
