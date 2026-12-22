class_name Bouwgroep
extends Resource
## One group of the build wheel, such as the towers or the slides. The
## bouwmenu module holds a list of these, in the build wheel's order; add, remove, rename
## or reorder them in the inspector. A kind of tower or piece joins the group
## whose `id` its own `category` names.

## What a kind's `category` names. Keep it short and stable.
@export var id: StringName = &"basis"
## The name the player reads on the build wheel and on the build bar.
@export var label := "Basis"
## A picture for the group's part of the wheel. May be empty; the wheel
## shows the name alone then.
@export var icon: Texture2D
