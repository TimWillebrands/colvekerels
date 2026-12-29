extends "res://core/module.gd"
## The juice: particles, flashes, floating numbers and sound in answer to
## what happens. Owns no gameplay and sends nothing over the network: every
## peer hears the same bus events and makes its own effects. Does nothing at
## all when headless.
##
## What answers what is the `effects` list: one Uitwerking per reaction
## (event, filters, scene, text, sound). Add or change reactions there.
## Ball trails and the ambience are separate properties below.
##
## No service. Uses services "kolvers" (position_of), "balls" (ball_ids,
## ball_position, ball_heat), "towers" (info), "arena" (markers "pad") and "music" (answers:
## an event the music answers makes no sound here), all optional.
## Bus: listens to every event named in `effects`, plus "arena.loaded" and
## "match.reset". Emits nothing.
##
## Feeding a tower: "tower.fed" makes the sound, on every peer and at the
## tower. The "ui.sound" names `verre` and `kanjer`, which the screen sends for
## who struck the ball, therefore have no reaction here: it would sound twice.
## Audio buses: makes "Effecten", "Muziek" and "Scherm" under Master when
## they do not exist, and removes the ones it made at teardown.

const Clock = preload("res://core/clock.gd")
const Opschrift = preload("res://sfeer/papier/opschrift.gd")
const Vonk = preload("res://modules/effecten/vonk.gd")

## The reactions. Order does not matter; every one that matches plays.
@export var effects: Array[Uitwerking] = []

@export_group("Volume")
## Everything in the world: hits, towers, coins.
@export_range(-60.0, 12.0, 0.5) var effects_volume_db := 0.0:
	set(value):
		effects_volume_db = value
		_set_bus_volume(&"Effecten", value)
## The ambience loop, and the music when it plays on this bus.
@export_range(-60.0, 12.0, 0.5) var music_volume_db := 0.0:
	set(value):
		music_volume_db = value
		_set_bus_volume(&"Muziek", value)
## Interface clicks.
@export_range(-60.0, 12.0, 0.5) var ui_volume_db := 0.0:
	set(value):
		ui_volume_db = value
		_set_bus_volume(&"Scherm", value)

@export_group("Ambience")
## A quiet loop under everything; import it with loop mode Forward.
@export var ambience: AudioStream
@export_range(-60.0, 12.0, 0.5) var ambience_db := -14.0:
	set(value):
		ambience_db = value
		if _ambience_player != null:
			_ambience_player.volume_db = value

@export_group("Sound playback")
## Sounds in the world that may play at once; the oldest is cut after that.
## Read once.
@export_range(4, 64) var voices_3d := 24
## Flat sounds (the interface) that may play at once. Read once.
@export_range(2, 16) var voices_flat := 8
## Distance in metres at which a world sound is at its own volume; it gets
## quieter beyond.
@export var unit_size := 9.0
## World sounds farther than this from the camera are not played.
@export var max_distance := 90.0

@export_group("Budget")
## Scenes farther than this from the camera are not shown.
@export var max_effect_distance := 120.0

@export_group("Floating text")
## Texts on screen at once; the oldest goes after that.
@export_range(1, 64) var max_texts := 20
@export var text_seconds := 1.0
## How far a text floats up, in metres.
@export var text_rise := 1.3
## Metres per font pixel at text size 1.
@export var text_pixel_size := 0.008

@export_group("Ball trails")
## Scene whose first GPUParticles3D lays puffs behind a fast ball (with
## emit_particle; keep it not emitting, in world coordinates).
@export var trail_scene: PackedScene
## Balls faster than this, in m/s, leave a trail.
@export var trail_speed := 16.0
## A ball hotter than this (balls.ball_heat: 1 coloured, 2 glowing, 3 blazing)
## leaves no puffs: they would hide its glow, and it throws its own sparks.
@export_range(0.0, 3.0, 0.1) var trail_max_heat := 0.5
## Metres between the puffs of a trail.
@export var trail_spacing := 0.15
## Most trails at once.
@export_range(0, 32) var max_trails := 10

var _local_id := 1
var _handlers: Dictionary = {}  # StringName -> Callable on the bus
var _by_event: Dictionary = {}  # StringName -> Array of Uitwerking
var _added_buses: Array[StringName] = []
var _pads: Array = []

var _pools: Dictionary = {}  # Uitwerking -> Array[Node3D]
var _pool_next: Dictionary = {}  # Uitwerking -> int
var _follows: Array[Dictionary] = []  # {node, peer, until, offset}
var _last_sound: Dictionary = {}  # Uitwerking -> seconds
var _climb: Dictionary = {}  # Uitwerking -> steps

var _voices_3d: Array[AudioStreamPlayer3D] = []
var _voices_flat: Array[AudioStreamPlayer] = []
var _voice_use: Dictionary = {}  # voice -> {effect, id}: what it plays or played last
var _voice_3d_next := 0
var _voice_flat_next := 0
var _ambience_player: AudioStreamPlayer

var _texts: Array[Label3D] = []
var _text_age: PackedFloat32Array = []
var _text_life: PackedFloat32Array = []
var _text_base: Array[Vector3] = []
var _text_scale: PackedFloat32Array = []
var _text_next := 0

var _trails: Array[Node3D] = []
var _trail_ball: PackedInt32Array = []  # -1 when free
var _trail_idle: PackedFloat32Array = []  # seconds since the ball went slow
var _ball_last: Dictionary = {}  # ball id -> Vector3 last frame

## Counts what was made and skipped since the start, for tests and F3.
var stats := {"scenes": 0, "texts": 0, "sounds": 0, "skipped": 0}


func _module_setup() -> void:
	if ctx.headless:
		set_process(false)
		return
	_local_id = ctx.net.local_id()
	for effect: Uitwerking in effects:
		if effect == null or effect.event == &"":
			continue
		if not _by_event.has(effect.event):
			_by_event[effect.event] = []
		_by_event[effect.event].append(effect)
	for event: StringName in _by_event:
		var handler := _react.bind(event)
		_handlers[event] = handler
		ctx.bus.on(event, handler)
	ctx.bus.on(&"arena.loaded", _on_arena_loaded)
	ctx.bus.on(&"match.reset", _on_match_reset)


func _module_start() -> void:
	if ctx.headless:
		return
	_local_id = ctx.net.local_id()
	_ensure_bus(&"Effecten", effects_volume_db)
	_ensure_bus(&"Muziek", music_volume_db)
	_ensure_bus(&"Scherm", ui_volume_db)
	for i in voices_3d:
		var voice := AudioStreamPlayer3D.new()
		voice.name = "Stem3D%d" % i
		voice.bus = &"Effecten"
		voice.unit_size = unit_size
		voice.max_distance = max_distance
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		voice.attenuation_filter_cutoff_hz = 6000.0
		voice.attenuation_filter_db = -12.0
		voice.panning_strength = 0.8
		add_child(voice)
		_voices_3d.append(voice)
	for i in voices_flat:
		var voice := AudioStreamPlayer.new()
		voice.name = "Stem%d" % i
		add_child(voice)
		_voices_flat.append(voice)
	if ambience != null:
		_ambience_player = AudioStreamPlayer.new()
		_ambience_player.name = "Sfeer"
		_ambience_player.stream = ambience
		_ambience_player.bus = &"Muziek"
		_ambience_player.volume_db = ambience_db
		add_child(_ambience_player)
		_ambience_player.play()
	_on_arena_loaded({})


func _module_teardown() -> void:
	if ctx.headless:
		return
	for event: StringName in _handlers:
		ctx.bus.off(event, _handlers[event])
	_handlers.clear()
	ctx.bus.off(&"arena.loaded", _on_arena_loaded)
	ctx.bus.off(&"match.reset", _on_match_reset)
	for bus_name: StringName in _added_buses:
		var index := AudioServer.get_bus_index(bus_name)
		if index > 0:
			AudioServer.remove_bus(index)
	_added_buses.clear()


func debug_text() -> String:
	return "effecten: %d scenes, %d texts, %d sounds, %d skipped" % [
		stats["scenes"], stats["texts"], stats["sounds"], stats["skipped"]]


# --- reacting ----------------------------------------------------------------

func _react(data: Dictionary, event: StringName) -> void:
	var list: Array = _by_event.get(event, [])
	for effect: Uitwerking in list:
		if effect.matches(data, _local_id):
			_fire(effect, data)


func _fire(effect: Uitwerking, data: Dictionary) -> void:
	if not effect.ends_sounds.is_empty():
		_end_sounds(effect.ends_sounds, data.get("id"))
	var found: Variant = _anchor(effect, data)
	var strength := effect.strength_of(data)
	if found is Vector3:
		var at: Vector3 = found + effect.offset
		var near := _near_camera(at, max_effect_distance)
		if effect.scene != null:
			if near:
				_show(effect, at, strength, data)
			else:
				stats["skipped"] += 1
		if effect.text != "" and near:
			_float_text(effect.text_for(data), at, effect, strength)
		_sound(effect, data, at, strength)
	else:
		_sound(effect, data, null, strength)


## Whether the music answers this event itself, in its own key and on its beat.
func _music_answers(event: StringName, data: Dictionary) -> bool:
	var music := ctx.service(&"music")
	return music != null and music.has_method(&"answers") and bool(music.call(&"answers", event, data))


func _anchor(effect: Uitwerking, data: Dictionary) -> Variant:
	match effect.anchor:
		Uitwerking.Anker.POSITIE:
			var at: Variant = data.get(effect.anchor_key)
			return at if at is Vector3 else null
		Uitwerking.Anker.SPELER:
			return _kolver_position(data.get(effect.anchor_key))
		Uitwerking.Anker.IKZELF:
			return _kolver_position(_local_id)
		Uitwerking.Anker.BAL:
			var balls := ctx.service(&"balls")
			var id: Variant = data.get(effect.anchor_key)
			if balls == null or not balls.has_method(&"ball_position") or not (id is int or id is float):
				return null
			var at: Variant = balls.ball_position(int(id))
			return at if at is Vector3 else null
		Uitwerking.Anker.TOREN:
			var towers := ctx.service(&"towers")
			var id: Variant = data.get(effect.anchor_key)
			if towers == null or not towers.has_method(&"info") or not (id is int or id is float):
				return null
			var at: Variant = (towers.info(int(id)) as Dictionary).get("pos")
			return at if at is Vector3 else null
	return null


func _kolver_position(peer: Variant) -> Variant:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null or not kolvers.has_method(&"position_of") or not (peer is int or peer is float):
		return null
	var at: Variant = kolvers.position_of(int(peer))
	return at if at is Vector3 else null


func _near_camera(at: Vector3, reach: float) -> bool:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return true
	return camera.global_position.distance_squared_to(at) <= reach * reach


# --- scenes ------------------------------------------------------------------

func _show(effect: Uitwerking, at: Vector3, strength: float, data: Dictionary) -> void:
	var pool: Array = _pools.get(effect, [])
	_pools[effect] = pool
	var node: Node3D = null
	for candidate: Node3D in pool:
		if not candidate.get(&"busy"):
			node = candidate
			break
	if node == null:
		if pool.size() < effect.max_alive:
			node = effect.scene.instantiate() as Node3D
			if node == null:
				return
			node.set(&"pooled", true)
			add_child(node)
			pool.append(node)
		else:
			var next: int = _pool_next.get(effect, 0) % pool.size()
			_pool_next[effect] = next + 1
			node = pool[next]
			_unfollow(node)
	var size := effect.scale * lerpf(1.0, strength, effect.scale_by_strength)
	var basis := Basis.IDENTITY
	if effect.along_road:
		var back := _road_back(at)
		if back != Vector3.ZERO:
			basis = Basis.looking_at(back, Vector3.UP)
	var other: Variant = data.get(effect.stretch_key) if effect.stretch_key != "" else null
	if other is Vector3 and at.distance_squared_to(other) > 0.0001:
		var way: Vector3 = (other as Vector3) - at
		basis = Basis.looking_at(way, Vector3.RIGHT if absf(way.normalized().y) > 0.99 else Vector3.UP)
		basis = basis * Basis.from_scale(Vector3(size, size, way.length()))
	else:
		basis = basis.scaled(Vector3.ONE * size)
	node.global_transform = Transform3D(basis, at)
	if node.has_method(&"play"):
		node.call(&"play", strength)
	stats["scenes"] += 1
	if effect.follow_seconds > 0.0 and effect.anchor in [Uitwerking.Anker.SPELER, Uitwerking.Anker.IKZELF]:
		var peer: Variant = _local_id if effect.anchor == Uitwerking.Anker.IKZELF else data.get(effect.anchor_key)
		_follows.append({"node": node, "peer": peer, "until": Clock.now() + effect.follow_seconds, "offset": effect.offset})


func _unfollow(node: Node3D) -> void:
	for i in range(_follows.size() - 1, -1, -1):
		if _follows[i]["node"] == node:
			_follows.remove_at(i)


## The direction back down the nearest road at a point, flat; zero without one.
func _road_back(at: Vector3) -> Vector3:
	var best: Object = null
	var best_distance := INF
	for pad: Object in _pads:
		if not is_instance_valid(pad) or not pad.has_method(&"distance_to"):
			continue
		var distance: float = pad.distance_to(at)
		if distance < best_distance:
			best_distance = distance
			best = pad
	if best == null or not best.has_method(&"forward_at"):
		return Vector3.ZERO
	var forward: Vector3 = best.forward_at(best.nearest_offset(at))
	forward.y = 0.0
	return -forward.normalized() if forward.length_squared() > 0.0001 else Vector3.ZERO


# --- floating text -----------------------------------------------------------

func _float_text(text: String, at: Vector3, effect: Uitwerking, strength: float) -> void:
	if text == "":
		return
	var label: Label3D
	var index: int
	if _texts.size() < max_texts:
		label = Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.fixed_size = false
		label.font_size = 64
		Opschrift.dress(label, Opschrift.HEADING)
		label.render_priority = 10
		label.outline_render_priority = 9
		label.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(label)
		_texts.append(label)
		_text_age.append(0.0)
		_text_life.append(0.0)
		_text_base.append(Vector3.ZERO)
		_text_scale.append(1.0)
		index = _texts.size() - 1
	else:
		index = _text_next % _texts.size()
		_text_next = index + 1
		label = _texts[index]
	var big := strength >= effect.text_big_at
	label.text = text
	label.modulate = effect.text_big_color if big else effect.text_color
	var jitter := Vector3(randf_range(-0.25, 0.25), randf_range(0.0, 0.25), randf_range(-0.25, 0.25))
	_text_base[index] = at + jitter
	_text_scale[index] = effect.text_size * (1.0 + 0.45 * clampf(strength - 1.0, -0.5, 1.5))
	_text_age[index] = 0.0
	_text_life[index] = text_seconds * (1.25 if big else 1.0)
	label.visible = true
	_place_text(index)
	stats["texts"] += 1


func _place_text(index: int) -> void:
	var label := _texts[index]
	var t := _text_age[index] / maxf(_text_life[index], 0.01)
	# Pops up a little larger, settles, floats up slowing down, fades late.
	var pop := 1.0 + 0.35 * maxf(0.0, 1.0 - t * 8.0)
	label.pixel_size = text_pixel_size * _text_scale[index] * pop
	label.global_position = _text_base[index] + Vector3.UP * text_rise * (1.0 - pow(1.0 - t, 2.0))
	var alpha := clampf((1.0 - t) / 0.4, 0.0, 1.0)
	label.modulate.a = alpha
	label.outline_modulate.a = alpha


# --- sound -------------------------------------------------------------------

func _sound(effect: Uitwerking, data: Dictionary, at: Variant, strength: float) -> void:
	var stream := effect.sound_for(data)
	if stream == null or (not effect.with_music and _music_answers(effect.event, data)):
		return
	var now := Clock.now()
	var last: float = _last_sound.get(effect, -1000.0)
	if now - last < effect.min_seconds:
		return
	if effect.max_voices > 0 and _sounding(effect) >= effect.max_voices:
		return
	var pitch := effect.pitch * (1.0 + randf_range(-effect.pitch_spread, effect.pitch_spread))
	if effect.climb_semitones != 0.0:
		var steps: int = _climb.get(effect, 0)
		steps = mini(steps + 1, effect.climb_steps) if now - last <= effect.climb_window else 0
		if effect.climb_key != "":
			steps = clampi(int(data.get(effect.climb_key, 1)) - 1, 0, effect.climb_steps)
		_climb[effect] = steps
		pitch *= pow(2.0, steps * effect.climb_semitones / 12.0)
	var volume := effect.volume_db
	if effect.volume_by_strength_db != 0.0:
		volume += effect.volume_by_strength_db * log(maxf(strength, 0.01)) / log(2.0)
	if effect.positional and at is Vector3:
		if not _near_camera(at, max_distance * effect.carries) or _voices_3d.is_empty():
			return
		var voice := _free_voice_3d(effect)
		if voice == null:
			return
		voice.stop()
		voice.unit_size = unit_size * effect.carries
		voice.max_distance = max_distance * effect.carries
		_voice_use[voice] = {"effect": effect, "id": data.get("id")}
		voice.stream = stream
		voice.bus = effect.bus
		voice.volume_db = volume
		voice.pitch_scale = maxf(pitch, 0.05)
		voice.global_position = at
		voice.play()
	else:
		if _voices_flat.is_empty():
			return
		var voice := _free_voice_flat()
		voice.stop()
		_voice_use[voice] = {"effect": effect, "id": data.get("id")}
		voice.stream = stream
		voice.bus = effect.bus
		voice.volume_db = volume
		voice.pitch_scale = maxf(pitch, 0.05)
		voice.play()
	_last_sound[effect] = now
	stats["sounds"] += 1


## How many voices play this reaction's sound now.
func _sounding(effect: Uitwerking) -> int:
	var count := 0
	for voice: Node in _voice_use:
		if voice.get(&"playing") and _voice_use[voice]["effect"] == effect:
			count += 1
	return count


## Stops the sounds of these reactions that were made for the same id.
func _end_sounds(labels: PackedStringArray, id: Variant) -> void:
	if id == null:
		return
	for voice: Node in _voice_use:
		var use: Dictionary = _voice_use[voice]
		if use["id"] == id and labels.has((use["effect"] as Uitwerking).label) and voice.get(&"playing"):
			voice.call(&"stop")


## A voice that is silent, or else the one that started longest ago (round
## robin order) and is not important. Null when only important ones play and
## this sound is not.
func _free_voice_3d(effect: Uitwerking) -> AudioStreamPlayer3D:
	for wanted in 2:  # first a silent one, then one to cut
		for i in _voices_3d.size():
			var index := (_voice_3d_next + i) % _voices_3d.size()
			var voice := _voices_3d[index]
			var use: Dictionary = _voice_use.get(voice, {})
			var free := not voice.playing if wanted == 0 else not (use["effect"] as Uitwerking).important
			if free:
				_voice_3d_next = (index + 1) % _voices_3d.size()
				return voice
	if not effect.important:
		return null
	var oldest := _voices_3d[_voice_3d_next]
	_voice_3d_next = (_voice_3d_next + 1) % _voices_3d.size()
	return oldest


func _free_voice_flat() -> AudioStreamPlayer:
	for i in _voices_flat.size():
		var voice := _voices_flat[(_voice_flat_next + i) % _voices_flat.size()]
		if not voice.playing:
			_voice_flat_next = (_voice_flat_next + i + 1) % _voices_flat.size()
			return voice
	var oldest := _voices_flat[_voice_flat_next]
	_voice_flat_next = (_voice_flat_next + 1) % _voices_flat.size()
	return oldest


func _ensure_bus(bus_name: StringName, volume: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index == -1:
		AudioServer.add_bus()
		index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(index, bus_name)
		AudioServer.set_bus_send(index, &"Master")
		_added_buses.append(bus_name)
	AudioServer.set_bus_volume_db(index, volume)


func _set_bus_volume(bus_name: StringName, volume: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index != -1 and _added_buses.has(bus_name):
		AudioServer.set_bus_volume_db(index, volume)


# --- every frame -------------------------------------------------------------

func _process(delta: float) -> void:
	if ctx == null:
		return
	_update_follows()
	_update_texts(delta)
	_update_trails(delta)


func _update_follows() -> void:
	if _follows.is_empty():
		return
	var now := Clock.now()
	for i in range(_follows.size() - 1, -1, -1):
		var follow: Dictionary = _follows[i]
		var node: Node3D = follow["node"]
		var at: Variant = _kolver_position(follow["peer"])
		if now > float(follow["until"]) or not is_instance_valid(node) or not (at is Vector3):
			_follows.remove_at(i)
			continue
		node.global_position = at + follow["offset"]


func _update_texts(delta: float) -> void:
	for i in _texts.size():
		var label := _texts[i]
		if not label.visible:
			continue
		_text_age[i] += delta
		if _text_age[i] >= _text_life[i]:
			label.visible = false
			continue
		_place_text(i)


func _update_trails(delta: float) -> void:
	if trail_scene == null or max_trails <= 0:
		return
	var balls := ctx.service(&"balls")
	if balls == null or not balls.has_method(&"ball_ids") or not balls.has_method(&"ball_position"):
		return
	var seen := {}
	var fast_limit := trail_speed * trail_speed
	var slow_limit := fast_limit * 0.5
	for raw_id: Variant in balls.ball_ids():
		var id := int(raw_id)
		var found: Variant = balls.ball_position(id)
		if not (found is Vector3):
			continue
		var at: Vector3 = found
		seen[id] = true
		var before: Variant = _ball_last.get(id)
		_ball_last[id] = at
		if not (before is Vector3) or delta <= 0.0:
			continue
		var speed_squared := (at - (before as Vector3)).length_squared() / (delta * delta)
		var slot := _trail_ball.find(id)
		if slot == -1 and speed_squared > fast_limit and _near_camera(at, max_effect_distance):
			slot = _take_trail(id)
		if slot == -1:
			continue
		_trails[slot].global_position = at
		var hot: bool = balls.has_method(&"ball_heat") and float(balls.ball_heat(id)) > trail_max_heat
		if speed_squared > slow_limit and not hot:
			_trail_idle[slot] = 0.0
			_lay_trail(_emitter_of(_trails[slot]), before, at)
		else:
			_trail_idle[slot] += delta
	# Let trails of slow or vanished balls fade out, then free the slot.
	for slot in _trails.size():
		var id := _trail_ball[slot]
		if id == -1:
			continue
		if not seen.has(id):
			_trail_idle[slot] += delta
		if _trail_idle[slot] > 0.5:
			_trail_ball[slot] = -1
	if _ball_last.size() > seen.size():
		for id: int in _ball_last.keys():
			if not seen.has(id):
				_ball_last.erase(id)


## Puts particles along the way the ball went since last frame. A ball moves
## a metre a frame or so, and particles emitted only where it is now would
## leave a row of dots.
func _lay_trail(emitter: GPUParticles3D, from: Vector3, to: Vector3) -> void:
	if emitter == null:
		return
	var count := clampi(ceili(from.distance_to(to) / maxf(trail_spacing, 0.02)), 1, 12)
	var places := PackedVector3Array()
	for i in count:
		var at := from.lerp(to, float(i + 1) / count)
		places.append(at)
		emitter.emit_particle(Transform3D(Basis.IDENTITY, at), Vector3.ZERO, Color.WHITE, Color.WHITE,
				GPUParticles3D.EMIT_FLAG_POSITION)
	get_tree().call_group(&"toverlantaarn", &"lay", emitter, places)


func _take_trail(ball_id: int) -> int:
	var slot := _trail_ball.find(-1)
	if slot == -1:
		if _trails.size() >= max_trails:
			return -1
		var trail := trail_scene.instantiate() as Node3D
		if trail == null:
			return -1
		trail.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(trail)
		_trails.append(trail)
		_trail_ball.append(-1)
		_trail_idle.append(0.0)
		slot = _trails.size() - 1
	_trail_ball[slot] = ball_id
	_trail_idle[slot] = 0.0
	return slot


func _emitter_of(trail: Node3D) -> GPUParticles3D:
	if trail is GPUParticles3D:
		return trail as GPUParticles3D
	for child in trail.get_children():
		if child is GPUParticles3D:
			return child as GPUParticles3D
	return null


# --- bus ---------------------------------------------------------------------

func _on_arena_loaded(_data: Dictionary) -> void:
	var arena := ctx.service(&"arena")
	if arena != null and arena.has_method(&"markers"):
		_pads = arena.markers(&"pad")


func _on_match_reset(_data: Dictionary) -> void:
	for pool: Array in _pools.values():
		for node: Node3D in pool:
			if node.has_method(&"stop"):
				node.call(&"stop")
	_follows.clear()
	for label in _texts:
		label.visible = false
	for slot in _trails.size():
		var emitter := _emitter_of(_trails[slot])
		if emitter != null:
			emitter.emitting = false
		_trail_ball[slot] = -1
