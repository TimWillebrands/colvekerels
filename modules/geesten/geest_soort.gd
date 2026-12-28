class_name GeestSoort
extends Resource
## One kind of spirit. The spirits module holds a list of these; add, remove
## or change them in the inspector. How a kind looks is its scene; how big it
## is for hits (the sphere of its Raak area) is in that scene too.

## What code and other players' games call it. Keep it short and stable.
@export var id := "kaasdief"
## What the player reads.
@export var label := "Kaasdief"
## The body: a scene whose root has modules/geesten/geest.gd.
@export var scene: PackedScene
## A picture for the HUD, 256 x 256. Shown only when the file exists.
@export_file("*.png") var icon := ""

@export_group("Strength")
## Health at hp_scale 1.
@export var hp := 30.0
## Walking speed along the road, in m/s.
@export var speed := 2.6
## Duiten paid when it is beaten.
@export var reward := 5
## Cheeses it takes when it reaches the market.
@export var steals := 1
## Smak (ball mass times speed) a ball needs to go through it instead of bouncing off.
@export var toughness := 60.0
## 0..1: the share of every push and knock it ignores.
@export_range(0.0, 1.0, 0.05) var push_resistance := 0.0
## Its trick: the `id` of one of the tricks in modules/streken/streken.tscn, or
## empty. How a trick goes and all its numbers are there.
@export var trick: StringName = &""

@export_group("Shield")
## Share of the damage of a hit from the front that comes through. 1: no shield.
@export_range(0.0, 1.0, 0.05) var front_share := 1.0
## How wide the shield covers, in degrees around the way it faces.
@export_range(0.0, 360.0, 5.0) var front_arc_deg := 140.0
## A hit steeper than this, in degrees above level, comes over the shield.
@export_range(0.0, 90.0, 1.0) var front_over_deg := 40.0
## How many times its toughness a ball meets at the shield.
@export_range(1.0, 20.0, 0.5) var front_toughness := 4.0

@export_group("Gait")
## How high its origin floats above the road, in metres. Its scene can float higher still.
@export var hover_height := 0.0
## Share of the road's width it may use, 0 is the middle line, 1 is edge to edge.
@export_range(0.0, 1.0, 0.05) var spread := 0.8
## How far it sways from its own line, sideways, in metres.
@export var sway := 0.3
## Sways per second.
@export var sway_speed := 0.35
## 0..1: 0 sways smoothly, 1 darts about at random.
@export_range(0.0, 1.0, 0.05) var erratic := 0.0
## 0..1: how much its speed surges and drops as it goes.
@export_range(0.0, 1.0, 0.05) var surge := 0.0
## How quickly it turns to face where it goes; higher is snappier.
@export var turn_rate := 6.0

@export_group("Look")
## How far its body bobs up and down, in metres.
@export var bob_height := 0.1
## Bobs per second.
@export var bob_speed := 0.9
## How far it rocks from side to side as it goes, in degrees. Heavy kinds lumber.
@export var waddle_deg := 0.0
## How far it leans into the way it goes, in degrees.
@export var lean_deg := 8.0
