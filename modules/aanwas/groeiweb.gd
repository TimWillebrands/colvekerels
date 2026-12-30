class_name Groeiweb
extends Resource
## The web every player grows on in the aanwas module: a list of linked
## nodes. groeiweb.tres is written by maak_web.slarp and may be edited in the
## inspector afterwards.

@export var nodes: Array[Webknoop] = []
## Names of parts of the web, and where on it they stand.
@export var words: Dictionary[String, Vector2] = {}


## What a kolver's figure is told (`set_traits` of the kolvers module) of a
## player who holds the nodes `held`: taken, how many of them they took, so
## without the start they were given; shows, what those lend the doll, summed.
func traits_of(held: Array) -> Dictionary:
	var taken := 0
	var shows: Dictionary[String, float] = {}
	for knoop in nodes:
		if knoop == null or knoop.size == "start" or not held.has(knoop.id):
			continue
		taken += 1
		for dress in knoop.shows:
			shows[dress] = shows.get(dress, 0.0) + knoop.shows[dress]
	return {"taken": taken, "shows": shows}


## The fewest nodes a player of class `kind` takes to hold `target`, in the
## order they take them; empty when there is no way. For tools and tests.
func route(kind: String, target: String) -> Array[String]:
	var links := {}
	var came_from := {}
	var todo: Array[String] = []
	for knoop in nodes:
		if knoop.size == "start" and knoop.start_for == kind:
			todo.append(knoop.id)
			came_from[knoop.id] = ""
		for other in knoop.links:
			(links.get_or_add(knoop.id, []) as Array).append(other)
			(links.get_or_add(other, []) as Array).append(knoop.id)
	for knoop in nodes:
		if knoop.size == "start":
			# Nobody walks through a start: it is given, never taken.
			came_from.get_or_add(knoop.id, "")
	var way: Array[String] = []
	while not todo.is_empty():
		var here: String = todo.pop_front()
		if here == target:
			while came_from[here] != "":
				way.push_front(here)
				here = came_from[here]
			return way
		for other: String in links.get(here, []):
			if not came_from.has(other):
				came_from[other] = here
				todo.append(other)
	return way
