class_name Ambacht
extends Resource
## One class a kolver can choose. The ambachten module holds a list of these;
## add, remove or change them in the inspector.

## What code and other players' games call it. Keep it short and stable.
@export var id := "mepper"
## What the player reads.
@export var label := "Mepper"
## One line the class lives by.
@export var motto := ""
## What the player gets, in plain Dutch, for the class picker.
@export_multiline var description := ""
## The class's colour in menus and on the HUD.
@export var color := Color("b5482f")
## A picture for menus, 256 x 256. May not exist yet; menus show text then.
@export_file("*.png") var icon := ""
## The stroke this class has in hand when it is chosen: an id of the slag
## module. Empty leaves the player's own choice. The player may change it.
@export var stroke := ""
## What the class grants through the "mods" service, as key -> bonus. See the
## key table in modules/ambachten/ambachten.gd.
@export var mods: Dictionary = {}
## How a kolver of this class looks: a model facing +Z, feet at the origin,
## 1.8 m tall. Empty keeps the standard figure.
@export var look: PackedScene
