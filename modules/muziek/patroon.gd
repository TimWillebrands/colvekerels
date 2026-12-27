extends RefCounted
## The notation every line of music is written in: one string per part, a bar
## per segment, and each bar divided evenly by the words in it.
##
##   5 3 4 5 | 8 7 5 ~        two bars of four steps; ~ is a rest
##   5 _ 3 4                  _ holds the step before it one step longer
##   5 [3 4] 5 8              a group fills one step: two notes in the second
##   [1,3,5] ~ [1,3,5] ~      a comma sounds things together
##   x*4   x@3 x              a*n: n times within its step; a@n: n steps wide
##   <5 [5 6]> 3 4 5          one of them per round, in turn
##   x? x?0.2                 plays half the time; plays 80% of the time
##   x(3,8)  x(3,8,2)         3 hits spread over 8 steps (Euclid); turned 2
##
## What a word means is up to whoever reads the pattern: a scale degree, a
## chord tone, a drum hit, a chord symbol. This file only says when each word
## sounds. A word is anything without a space or one of [ ] < > , * @ ? ( ) |.
##
## Parsing is cached by text, so asking for the same pattern every bar is cheap.

const REST := "~"
const HOLD := "_"

## One parsed bar: nested Arrays. A node is
##   ["word", text]            ["seq", [steps]]     ["stack", [seqs]]
##   ["alt", [steps]]          and a step is {"node", "weight", "times",
##   "chance", "euclid": [k, n, turn] or []}.
static var _cache: Dictionary = {}  # text -> Array of parsed bars
static var _errors: Dictionary = {}  # text -> first error, for the ones that have one


## The bars of a pattern text, parsed. An empty text has no bars.
static func bars(text: String) -> Array:
	var found: Variant = _cache.get(text)
	if found != null:
		return found
	var made: Array = []
	if text.strip_edges() != "":
		for segment: String in text.split("|"):
			var parser := _Parser.new(segment)
			made.append(parser.sequence(""))
			if parser.error != "" and not _errors.has(text):
				_errors[text] = parser.error
	_cache[text] = made
	return made


## "" when the text parses, otherwise what is wrong with it.
static func error_in(text: String) -> String:
	bars(text)
	return str(_errors.get(text, ""))


static func bar_count(text: String) -> int:
	return bars(text).size()


## A zero period needs a live walk (a random group or a long cycle).
static func period_of(node: Array) -> int:
	if node[0] == "word":
		return 1
	var period := 1
	for item: Variant in node[1]:
		var child: Array = item if node[0] == "stack" else item.node
		if node[0] != "stack" and item.chance < 1.0 and child[0] != "word":
			return 0
		var other := period_of(child)
		if other == 0:
			return 0
		var common := period
		var b := other
		while b > 0:
			var rem := common % b
			common = b
			b = rem
		period = int(period * other / common)
	if node[0] == "alt":
		period *= node[1].size()
	if period < 1 or period > 64:
		return 0
	return period


## What sounds in one bar: an Array of [begin, end, word], begin and end as
## fractions of the bar, in order of begin. `bar` picks the segment (it wraps
## around), `round` is how often the whole pattern came by before, for < >.
## With defer_words the fourth field holds a word's probability for Slarp.
## The host still draws once per group. Otherwise rng decides all chances.
static func events(text: String, bar: int, round: int = 0, rng: RandomNumberGenerator = null, defer_words := false) -> Array:
	var all := bars(text)
	if all.is_empty():
		return []
	var count := all.size()
	var out: Array = []
	_walk(all[posmod(bar, count)], 0.0, 1.0, round + int(floor(float(bar) / count)), rng, out, defer_words)
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	return out


## The word that sounds at a moment of the bar (0..1), or "" when none does.
static func word_at(text: String, bar: int, moment: float, round: int = 0) -> String:
	var best := ""
	for event: Array in events(text, bar, round):
		if float(event[0]) <= moment + 0.000001 and moment < float(event[1]):
			best = str(event[2])
	return best


static func _walk(node: Array, begin: float, end: float, round: int, rng: RandomNumberGenerator, out: Array, defer_words := false) -> void:
	match str(node[0]):
		"word":
			var word := str(node[1])
			if word != REST:
				out.append([begin, end, word])
		"stack":
			for part: Array in node[1]:
				_walk(part, begin, end, round, rng, out, defer_words)
		"alt":
			var steps: Array = node[1]
			if not steps.is_empty():
				_walk_step(steps[posmod(round, steps.size())], begin, end, round / maxi(steps.size(), 1), rng, out, defer_words)
		"seq":
			var steps: Array = node[1]
			var total := 0.0
			for step: Dictionary in steps:
				total += float(step["weight"])
			if total <= 0.0:
				return
			var at := 0.0
			var span := end - begin
			for step: Dictionary in steps:
				var width := float(step["weight"]) / total
				_walk_step(step, begin + at * span, begin + (at + width) * span, round, rng, out, defer_words)
				at += width


static func _walk_step(step: Dictionary, begin: float, end: float, round: int, rng: RandomNumberGenerator, out: Array, defer_words := false) -> void:
	var node: Array = step["node"]
	var euclid: Array = step["euclid"]
	var times := int(step["times"])
	var slots: Array = []  # [begin, end] of every time the node sounds
	if not euclid.is_empty():
		var hits := int(euclid[0])
		var of := maxi(int(euclid[1]), 1)
		var turn := int(euclid[2])
		var width := (end - begin) / of
		for i in of:
			# Bjorklund's spread, as the line that rises `hits` over `of` steps.
			var slot := posmod(i + turn, of)
			if (slot * hits) % of < hits:
				slots.append([begin + i * width, begin + (i + 1) * width])
	else:
		var width := (end - begin) / maxi(times, 1)
		for i in maxi(times, 1):
			slots.append([begin + i * width, begin + (i + 1) * width])
	var chance := float(step["chance"])
	for slot: Array in slots:
		if defer_words and node[0] == "word":
			if node[1] != REST:
				out.append([slot[0], slot[1], node[1], chance])
			continue
		if chance < 1.0 and rng != null and rng.randf() >= chance:
			continue
		_walk(node, slot[0], slot[1], round, rng, out, defer_words)


class _Parser extends RefCounted:
	const STRUCTURE := "[]<>,*@?()| \t\n"

	var text := ""
	var at := 0
	var error := ""

	func _init(source: String) -> void:
		text = source

	func _skip() -> void:
		while at < text.length() and text[at] in " \t\n":
			at += 1

	func _fail(what: String) -> void:
		if error == "":
			error = "%s at %d in '%s'" % [what, at, text.strip_edges()]

	## Steps until one of the characters in `closers`, which is left unread.
	func sequence(closers: String) -> Array:
		var steps: Array = []
		while true:
			_skip()
			if at >= text.length() or text[at] in closers:
				break
			var step := _step()
			if step.is_empty():
				break
			if str(step["node"][0]) == "word" and str(step["node"][1]) == HOLD:
				if steps.is_empty():
					steps.append(_as_step(["word", REST]))
				else:
					steps[-1]["weight"] = float(steps[-1]["weight"]) + 1.0
				continue
			steps.append(step)
		return ["seq", steps]

	func _as_step(node: Array) -> Dictionary:
		return {"node": node, "weight": 1.0, "times": 1, "chance": 1.0, "euclid": []}

	func _step() -> Dictionary:
		var node: Array
		var c := text[at]
		if c == "[":
			at += 1
			var parts: Array = [sequence(",]")]
			while at < text.length() and text[at] == ",":
				at += 1
				parts.append(sequence(",]"))
			if at >= text.length() or text[at] != "]":
				_fail("missing ]")
			else:
				at += 1
			node = parts[0] if parts.size() == 1 else ["stack", parts]
		elif c == "<":
			at += 1
			var inner := sequence(">")
			if at >= text.length() or text[at] != ">":
				_fail("missing >")
			else:
				at += 1
			node = ["alt", inner[1]]
		else:
			var start := at
			while at < text.length() and not (text[at] in STRUCTURE):
				at += 1
			if at == start:
				_fail("unexpected '%s'" % c)
				at += 1
				return {}
			node = ["word", text.substr(start, at - start)]
		var step := _as_step(node)
		while at < text.length():
			var m := text[at]
			if m == "*":
				at += 1
				step["times"] = maxi(int(_number(1.0)), 1)
			elif m == "@":
				at += 1
				step["weight"] = maxf(_number(1.0), 0.0)
			elif m == "?":
				at += 1
				step["chance"] = 1.0 - clampf(_number(0.5), 0.0, 1.0)
			elif m == "(":
				at += 1
				var k := int(_number(1.0))
				_expect(",")
				var n := int(_number(8.0))
				var turn := 0
				_skip()
				if at < text.length() and text[at] == ",":
					at += 1
					turn = int(_number(0.0))
				_expect(")")
				step["euclid"] = [k, n, turn]
			else:
				break
		return step

	func _expect(c: String) -> void:
		_skip()
		if at < text.length() and text[at] == c:
			at += 1
		else:
			_fail("missing %s" % c)

	## A number right here, or `fallback` when there is none.
	func _number(fallback: float) -> float:
		_skip()
		var start := at
		while at < text.length() and (text[at].is_valid_int() or text[at] == "."):
			at += 1
		if at == start:
			return fallback
		return float(text.substr(start, at - start))
