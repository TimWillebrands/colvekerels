class_name Golf
extends Resource
## One wave: a few files of spirits, each with its own start delay. The wave
## is over when every spirit of it has been beaten or has reached the market.

## What the players read, e.g. "Het tweede schip".
@export var label := ""
## The files of spirits. They run side by side, each after its own delay.
@export var groups: Array[GolfGroep] = []
## How tough the spirits of this wave are: 1.5 gives each half as much hp again.
@export_range(0.1, 20.0, 0.05) var hp_scale := 1.0
