# Torengolf

Co-op golf and tower defence for up to six players, in a steam-age Netherlands
that never drowned. The design is in [docs/design.md](docs/design.md).

This repository is at the first milestone, **Speelgoed** (the toy): a test
course, kolvers that run and blast-jump, balls, a block of pins, and a network
session that keeps all of it in step. It exists to answer one question: is
hitting things with a ball fun?

## Run

Godot 4.8, no export templates needed. The one addon, SUCC, is in the
repository and needs no enabling. After a fresh clone, open the project in the
editor once, or run `godot --headless --import`, so Godot knows its classes.

| In the editor | What it does |
| --- | --- |
| F5 | The menu: solo, host or join. |
| F6 on a level (`levels/*.tscn`) | Plays that level offline. |
| F6 on a ruleset (`rulesets/*.tscn`) | Plays that ruleset offline. |

From a shell:

```sh
godot --path . -- --solo                     # straight into an offline match
godot --path . -- --host                     # open a session on port 24565
godot --path . -- --join=192.168.1.20        # join one (address[:port])
godot --path . -- --solo --level=proefbaan   # another level than the ruleset's
godot --headless --path . -- --host          # dedicated host, no window
```

Controls: `WASD` move, `Space` jump (hold it to keep your speed from hop to
hop), `Ctrl` crouch, `Shift` sprint, hold left mouse to wind up and release to
strike, `R` or the wheel to change stroke, right mouse for a blast (aim at
your feet to jump with it), `T` to stand the pins up again, `Esc` to free the
mouse. Rebind them in Project Settings, Input Map.

## Where to change what

Almost everything is a scene or a property. Code is for behaviour.

| To change | Open | And edit |
| --- | --- | --- |
| A level | `levels/proefbaan.tscn` | Move, turn, size and add pieces. |
| How a kolver looks | `modules/kolvers/kolver.tscn` | The nodes under `Rig/Lijf`. |
| How a kolver moves, its height, the camera distance | `modules/kolvers/kolver_loop.tres` | Speed, friction, gravity, jump, crouch, sprint, step height. |
| A ball: mass, bounce, size, look | `modules/ballen/bal_klei.tscn` | The RigidBody3D and its children. |
| A pin | `modules/kegels/kegel.tscn` | The same. |
| The strokes: loft, speed, spin, how many | `rulesets/speelgoed.tscn`, node `slag` | The `kinds` list. |
| The blast, the wind-up time, ball limits | `rulesets/speelgoed.tscn` | The module node's properties. |
| Which systems are in the game | `rulesets/speelgoed.tscn` | Add, remove or swap child nodes. |
| The HUD, the wind-up bar, the menu | `modules/hud/hud.tscn`, `modules/slag/slag.tscn`, `core/shell/menu.tscn` | The `Scherm` layer and its controls. |
| Keys and buttons | Project Settings | Input Map. |

A property changed on a module inside a ruleset scene is kept in that ruleset
only; the module's own scene holds the defaults.

**While the game runs** (started from the editor), changes sync to it when
Debug, Synchronize Scene Changes is on: move a house or change a stroke's
loft in the editor and the running game follows. The Remote tab of the scene
dock does the same for anything, without saving. Properties marked "read
once" in their tooltip apply from the next match. Nodes added while running
may need a restart to show.

### Movement

Kolvers move with [SUCC](https://bearlikelion.github.io/SUCC/) 0.2.0 (MIT), a
Quake and Source style controller: bunnyhopping, air strafing, surfing on steep
slopes, stairs and crouch-jumping. `kolver.gd` extends it and feeds it from the
brain and our own network streams.

`kolver_loop.tres` is our tuning. To try another feel, put a preset from
`addons/SUCC/resources/` (Quake, Half-Life, Quake 2, Half-Life 2, SurfsUp) in
the `config` property of `kolver.tscn`. The presets put the camera at 2 m; set
`third_person_distance` for more. The mouse settings in a config do nothing
here; use `mouse_sensitivity` on the `kolvers` module.

Do not edit `addons/SUCC/`, so it can be replaced by a newer release. Its demo
folder is left out. `kolver.gd` overrides three of its internals, marked with
the reason; run the movement test after an update.

### Building a level

A level is a scene whose root has the `Baan` script. Make a new one by
duplicating `levels/proefbaan.tscn`, or start empty and add nodes from the
Create Node dialog:

| Piece | What it is |
| --- | --- |
| `Blok` | One box: ground, wall, dike, ramp, kerb. `solid` off makes it paint. |
| `Huis` | Walls, a stepped gable and lit windows on its +X side. |
| `Toren` | A hollow tower with a door on its +Z side. |
| `Model` | A model made in Crocotile, from `modellen/`. `solid` off lets things through. |
| `Startplek` | Where a kolver appears. Up to six, used in tree order. |
| `Kegelveld` | A block of pins; shows ghost pins in the editor. |

The box pieces build themselves from their properties, for blocking out.
Anything else Godot offers can go in a level too:
lights, a WorldEnvironment, CSG, your own scenes. Things on physics layer
`world` are solid for kolvers and balls.

A new kind of piece is a `@tool` script in `bouwdoos/` that builds itself with
`bouwdoos/kit.gd`; `blok.gd` is the shortest example. A new kind of marker is
a node that adds itself to a group; a module finds it with
`arena.markers(group)`.

### Making a model

Models are made in [Crocotile 3D](https://crocotile3d.com), by hand or by an
agent through [Crocbrain](https://github.com/AleisterCodely/Crocbrain-Crocotile-3D-MCP),
its MCP server.

1. Save the model as `art/NAME-01.crocotile`; each later version gets the next
   number. One unit is one metre, and the origin is on the ground.
2. Run `tools/publish_model.sh NAME`. It checks the newest revision and writes
   `modellen/NAME.glb`. Add the name of a Theatre act to bake its animation.
3. Put a `Model` piece in a level and pick the `.glb`.

Publishing and the MCP server need Crocbrain once per machine:

```sh
uv tool install --python 3.12 "git+https://github.com/AleisterCodely/Crocbrain-Crocotile-3D-MCP@7691c5ec17536b39e28f612479cfde4cc1973e3f"
claude mcp add crocotile -- "$(command -v crocbrain)" --workspace "$PWD/art"
```

## Layout

```
core/        the kernel: small, and meant to stay small
  boot.gd      entry point: arguments, menu, session, match
  match.gd     root script of a ruleset scene; runs the modules' lifecycle
  module.gd    base class of every module
  context.gd   what a module is handed: net, bus, services
  bus.gd       local events between modules
  net/         session, named events, state streams, replicated sets,
               host-simulated bodies mirrored on clients
  shell/       the menu
addons/SUCC/ the movement controller, unmodified
bouwdoos/    the building kit: pieces and markers for levels
levels/      level scenes
art/         Crocotile sources, numbered revisions
modellen/    models the game loads, made from art/ by tools/
modules/     gameplay: every folder can be deleted or replaced
  arena/       opens the level on every peer
  kolvers/     player bodies and movement
  ballen/      balls
  kegels/      pins, standing in for enemies
  slag/        the stroke
  knal/        the blast
  hud/         debug overlay
rulesets/    ruleset scenes: which modules make up a match
tests/       modules that test and inspect, added with --with
```

## The seam

The game will change shape many times before it is good. Four rules keep that
cheap:

1. **A module never references another module's code or nodes.** It talks
   through `ctx.bus` (events) and `ctx.service(name)` (lookups by name, called
   duck-typed). A missing service is normal and must be handled.
2. **A module never declares an RPC.** It registers named events, streams and
   sets on `ctx.net`. Only `core/net/net.gd` touches the multiplayer API.
3. **Numbers are exported properties**, not constants, so they show in the
   inspector and a ruleset can override them.
4. **Replacing a module never needs a kernel change.** If it seems to, the
   kernel is missing a general tool; add that instead.

To replace a system, make a new module scene that provides the same service
name and swap it into the ruleset. To try a variant next to the original,
make an inherited scene of `rulesets/speelgoed.tscn`, change what differs,
and press F6 on it (or run with `--ruleset=NAME`). To add a system to a
running ruleset without editing it, use `--with=NAME:res://path/to/module.gd`
(or `.tscn`).

### What a module can use

A module is a scene whose root extends `core/module.gd`.

```gdscript
extends "res://core/module.gd"

@export var speed := 7.0           # tuning: shows in the inspector

func _module_setup() -> void:      # register: events, streams, sets, services
func _module_start() -> void:      # every module is set up; begin
func _module_teardown() -> void:   # the match ends

ctx.bus.on(&"world.blast", handler)            # local events
ctx.bus.emit(&"stroke.struck", {...})
ctx.provide(&"balls", self)                    # offer a service
ctx.service(&"balls")                          # use one; may be null

ctx.net.is_host()
ctx.net.on_event(&"slag:strike", handler)      # handler(sender_id, data)
ctx.net.send_to_host(&"slag:strike", data)     # any peer asks the host
ctx.net.broadcast(&"slag:struck", data)        # the host tells everyone
ctx.net.stream_down(name, hz, encode, decode)  # host to clients, unreliable
ctx.net.stream_up(name, hz, encode, decode)    # client to host, unreliable
ctx.net.create_set(name, on_spawn, on_despawn) # host-owned things on all peers
```

`core/net/synced_bodies.gd` wraps a set and a stream for the common case of
rigid bodies that the host simulates and clients see: give it one factory
that instantiates a scene. On clients the same scene is frozen and moved.

Modules set up and start in the order they have in the ruleset scene.

### Contracts in the speelgoed ruleset

| Service | Provided by | Offers |
| --- | --- | --- |
| `arena` | arena | `spawn_point(index)`, `markers(group)`, `open(path)` |
| `kolvers` | kolvers | `local_kolver()`, `position_of(peer)`, `eye_of(peer)`, `local_aim()`, `launch_local(velocity)`, `set_local_brain(brain)`, `kolver_count()` |
| `balls` | ballen | `spawn_ball(pos, vel, kind, spin)`, `strike_ball(id, vel, spin)`, `nearest_ball(pos, radius)`, `ball_position(id)`, `ball_ids()`, `ball_count()` |
| `pins` | kegels | `pin_count()`, `standing_count()`, `request_reset()` |
| `stroke` | slag | `request_strike(kind, power)`, `kind_ids()`, `current_kind()` |
| `blast` | knal | `request_blast()`, `charges()` |

Any service may offer `debug_text()`; the HUD shows what it finds.

| Bus event | Emitted by | Data |
| --- | --- | --- |
| `arena.loaded` | arena, on every peer | `path` |
| `kolver.spawned` | kolvers | `peer`, `local` |
| `stroke.struck` | slag, on every peer | `peer`, `ball`, `kind`, `power` |
| `world.blast` | knal, on every peer | `pos`, `radius`, `speed`, `by` |

| Level group | Added by | A module may call |
| --- | --- | --- |
| `startplek` | `Startplek` | `global_position` |
| `kegelveld` | `Kegelveld` | `positions()` |

`world.blast` shows the pattern for anything that touches several systems:
knal owns no bodies. It announces the blast, and each module moves what it has
authority over: kolvers launches the local kolver, ballen pushes the balls.

## Network model

One peer hosts and has authority over the world; offline play is a host with
no clients. Each client simulates its own kolver and streams it to the host,
so movement answers at once. The host simulates balls and pins and streams
them down; clients draw them 100 ms in the past and interpolate. A body that
comes to rest is confirmed with one reliable message, so every peer agrees on
where it stopped. Someone who joins late receives every set in its current
state, the level included.

Every peer must have the same scenes. Live edits from the editor reach only
the game that editor started.

Movement is trusted from the client. That is right for co-op among friends and
would have to change for anything competitive.

## Tests

```sh
GODOT=/path/to/godot tests/smoke.sh
```

Starts a headless host, a client that walks, bowls a ball into the pins,
drives a second one down the lane and blast-jumps, and a client that joins
afterwards. It passes when all three agree on where everything ended up. It
plays on its own frozen level, `tests/smoke_baan.tscn`, so the real levels
can change freely.

```sh
godot --headless --path . -- --solo --with=loop:res://tests/loop_module.gd
```

Checks movement: speeds, jump height, bunnyhopping, stairs, crouching under a
ceiling and being launched.

```sh
godot --path . -- --solo --with=shot:res://tests/shot_module.gd --shot=/tmp/shot.png
```

Saves one screenshot and quits; see `tests/shot_module.gd` for the options.

## Not there yet

- No internet play without port forwarding or a VPN. `core/net/transport.gd`
  is where a relay or Steam transport goes.
- No host migration: when the host leaves, the session ends.
- Everything in the design document past the toy.
