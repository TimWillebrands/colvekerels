# Torengolf

Co-op golf and tower defence for up to six players, in a steam-age Netherlands
that never drowned. The design is in [docs/design.md](docs/design.md).

This repository is at the first milestone, **Speelgoed** (the toy): a test
course, kolvers that run and blast-jump, balls, a block of pins, and a network
session that keeps all of it in step. It exists to answer one question: is
hitting things with a ball fun?

## Run

Godot 4.8, no export templates or plugins needed. Open the project and press
F5, or from a shell:

```sh
godot --path .                               # menu: solo, host or join
godot --path . -- --solo                     # straight into an offline match
godot --path . -- --host                     # open a session on port 24565
godot --path . -- --join=192.168.1.20        # join one (address[:port])
godot --headless --path . -- --host          # dedicated host, no window
```

Controls: `WASD` move, `Space` jump, hold left mouse to wind up and release to
strike, `R` or the wheel to change stroke, right mouse for a blast (aim at
your feet to jump with it), `T` to stand the pins up again, `Esc` to free the
mouse.

## Layout

```
core/        the kernel: small, and meant to stay small
  boot.gd      entry point: arguments, menu, session, match
  match.gd     loads the modules a ruleset lists, runs their lifecycle
  module.gd    base class of every module
  context.gd   what a module is handed: net, bus, tuning, services
  bus.gd       local events between modules
  tuning.gd    per-module numbers from JSON, reloaded when the file changes
  net/         session, named events, state streams, replicated sets,
               host-simulated bodies mirrored on clients
modules/     gameplay: every folder can be deleted or replaced
  arena/       the test course, built from boxes in code
  kolvers/     player bodies and movement
  kloten/      balls
  kegels/      pins, standing in for enemies
  slag/        the stroke
  knal/        the blast
  hud/         debug overlay
rulesets/    which modules make up a match
tests/       modules that test and inspect, added with --with
```

## The seam

The game will change shape many times before it is good. Four rules keep that
cheap:

1. **A module never references another module's code.** It talks through
   `ctx.bus` (events) and `ctx.service(name)` (lookups by name, called
   duck-typed). A missing service is normal and must be handled.
2. **A module never declares an RPC.** It registers named events, streams and
   sets on `ctx.net`. Only `core/net/net.gd` touches the multiplayer API.
3. **Numbers live in `tuning.json`** next to the module and are read through
   `cfg`. Saving the file changes a running game. Values that are read when a
   thing is made, like a mass, apply to the next thing made.
4. **Replacing a module never needs a kernel change.** If it seems to, the
   kernel is missing a general tool; add that instead.

To replace a system, write a new module that provides the same service name
and point the ruleset at it. To try a variant next to the original, copy
`rulesets/speelgoed.json`, change one line, and run with `--ruleset=NAME`.
To add a system to a running ruleset without editing it, use
`--with=NAME:res://path/to/module.gd`.

### What a module can use

```gdscript
extends "res://core/module.gd"

func _module_setup() -> void:      # register: events, streams, sets, services
func _module_start() -> void:      # every module is set up; begin
func _module_teardown() -> void:   # the match ends

cfg.num("speed", 7.0)                          # tuning, with a fallback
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
rigid bodies that the host simulates and clients see: give it a factory for
the body and one for the puppet.

### Contracts in the speelgoed ruleset

| Service | Provided by | Offers |
| --- | --- | --- |
| `arena` | arena | `spawn_point(index)` |
| `kolvers` | kolvers | `local_kolver()`, `position_of(peer)`, `local_aim()`, `launch_local(velocity)`, `set_local_brain(brain)`, `kolver_count()` |
| `balls` | kloten | `spawn_ball(pos, vel, kind, spin)`, `strike_ball(id, vel, spin)`, `nearest_ball(pos, radius)`, `ball_position(id)`, `ball_ids()`, `ball_count()` |
| `pins` | kegels | `pin_count()`, `standing_count()`, `request_reset()` |
| `stroke` | slag | `request_strike(kind, power)`, `kinds()`, `current_kind()` |
| `blast` | knal | `request_blast()`, `charges()` |

Any service may offer `debug_text()`; the HUD shows what it finds.

| Bus event | Emitted by | Data |
| --- | --- | --- |
| `kolver.spawned` | kolvers | `peer`, `local` |
| `stroke.struck` | slag, on every peer | `peer`, `ball`, `kind`, `power` |
| `world.blast` | knal, on every peer | `pos`, `radius`, `speed`, `by` |

`world.blast` shows the pattern for anything that touches several systems:
knal owns no bodies. It announces the blast, and each module moves what it has
authority over: kolvers launches the local kolver, kloten pushes the balls.

## Network model

One peer hosts and has authority over the world; offline play is a host with
no clients. Each client simulates its own kolver and streams it to the host,
so movement answers at once. The host simulates balls and pins and streams
them down; clients draw them 100 ms in the past and interpolate. A body that
comes to rest is confirmed with one reliable message, so every peer agrees on
where it stopped. Someone who joins late receives every set in its current
state.

Movement is trusted from the client. That is right for co-op among friends and
would have to change for anything competitive.

## Tests

```sh
GODOT=/path/to/godot tests/smoke.sh
```

Starts a headless host, a client that walks, bowls a ball into the pins,
drives a second one down the lane and blast-jumps, and a client that joins
afterwards. It passes when all three agree on where everything ended up.

```sh
godot --path . -- --solo --with=shot:res://tests/shot_module.gd --shot=/tmp/shot.png
```

Saves one screenshot and quits; see `tests/shot_module.gd` for the options.

## Not there yet

- No internet play without port forwarding or a VPN. `core/net/transport.gd`
  is where a relay or Steam transport goes.
- No host migration: when the host leaves, the session ends.
- Everything in the design document past the toy.
