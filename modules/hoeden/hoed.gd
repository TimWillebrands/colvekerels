class_name Hoed
extends Resource
## One hat a player can wear. The hoeden module holds a list of these; add,
## remove or change them in the inspector.

## What code and other players' games call it. Keep it short and stable.
@export var id := ""
## What the player reads.
@export var label := ""
## The hat: a model that faces +Z, whose origin is the middle of the doll's
## head at the height where a hat sits (see `hat_line` in pop.gd). Made in
## art/hoed_NAME-NN.crocotile.
@export var model: PackedScene
## A picture for the hat rack, 256 x 256. May not exist yet; the rack shows a
## letter then.
@export_file("*.png") var icon := ""
