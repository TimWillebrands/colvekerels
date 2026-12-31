# Networking: keep our layer, adopt a library, or rewrite it in Rust?

Written 2026-12-22 as research, when the game was still made with Godot. On
2026-12-31 the game left Godot, and its network is in Slarp now: see
[Network model](maken.md#network-model). The model stayed (a host, named messages,
streams), the version check (defect 3) and Steam were built, and there is no
GDScript, ENet or `MultiplayerPeer` any more. So read the numbers, the files and the
defects below as those of the old layer; the reasons, and what it says of other
libraries, still hold.

The question was whether to stop depending on our own GDScript network layer
and bring in an external solution such as SpacetimeDB, or write the layer as
a Rust module.

## Answer

Keep the layer. Do not adopt SpacetimeDB. Do not rewrite the layer in Rust.

The premise does not hold up. The layer is not a home-made network stack in
a slow language. It is 764 lines of GDScript that give modules a small
model (named events, streams, replicated sets, synced bodies). Everything
below that model is already compiled C++ that ships in every Godot game:
ENet and `SceneMultiplayer` do the sockets, reliability, ordering,
fragmentation, wire encoding and sender identity.

Measured with 6 peers and 40 spirits, the host spends 94 to 97 µs per tick in
the layer. That is 0.6 % of a 16.7 ms tick. A rewrite in any language cannot
win back more than that.

What the layer lacks is internet features: a way through home routers,
reconnect, a version check, a bandwidth budget. None of the three routes in
the question delivers those. Small additions behind seams that already exist
do. The work that pays off, in order, is in
[Recommended order of work](#recommended-order-of-work).

How to read the labels in this report:

- **measured**: run on this machine for this report.
- **documented**: stated on the primary source in [Sources](#sources).
- **inferred**: my conclusion from measured or documented facts.
- **not verified**: plausible, not checked.

## What we have today

| Part | Who does it | Size |
|---|---|---|
| UDP sockets, connect, keepalive, timeouts | ENet (C++) | engine |
| Reliable ordered and unreliable sequenced delivery, fragmentation, channels | ENet (C++) | engine |
| RPC dispatch, Variant encoding, sender id | `SceneMultiplayer` (C++) | engine |
| Session, welcome handshake, events by name, streams, host clock | `core/net/net.gd` | 353 lines |
| Replicated sets with replay for late joiners | `core/net/replicated_set.gd` | 83 lines |
| Synced rigid bodies, interpolation 100 ms in the past | `synced_bodies.gd`, `track.gd` | 276 lines |
| Transport seam | `transport.gd`, `enet_transport.gd` | 52 lines |
| Turn-taking for tests only | `core/net/lockstep.gd` | 119 lines |

Modules use the layer at 110 call sites in 14 modules, and tests at 37 more
(measured, counted with `rg`). The interface is seven functions. Swapping
what sits under `net.gd` is cheap. Replacing the model that the modules code
against means porting all 147 call sites plus the behaviour they rely on
without calling it: late-join replay, stale-tick dropping and the host clock.

### What it costs at run time

All numbers are measured with temporary timers and byte counters, 3 runs
each, on a machine shared with other work. Spreads between runs were 5 to
15 %.

| Run | Host, layer time per tick | Host worst tick | Client per tick |
|---|---|---|---|
| Host + 2 clients, 40 spirits | 41 to 44 µs | 0.33 to 0.35 ms | 37 to 39 µs |
| Host + 5 clients, 40 spirits | 94 to 97 µs | 0.32 to 0.36 ms | 61 to 63 µs |

About 40 % of the host's time is the per-entity encode loop in GDScript.
Extrapolated to 500 live spirits, the worst tick stays under 1 ms (inferred
from 0.5 µs per spirit to encode and 0.9 µs to decode).

The stalls a player would feel are not in the layer. A joining client spent
1.10 s in one event handler, most likely the level spawn (measured time,
inferred cause). Spawn handlers take 3 to 6 ms.

| Run | Each client receives | Host uploads |
|---|---|---|
| Host + 5 clients, 40 spirits | 22.8 KB/s | about 106 KB/s (0.85 Mbit/s) |
| Real-time match, 3 players, waves 1 to 3 | 11.3 to 14.0 KB/s | 24 to 32 KB/s |

Scaled to the last wave with 6 players, host upload would be 2.3 Mbit/s with
130 spirits alive and 7 Mbit/s with all 494 alive (inferred by arithmetic,
not measured). Fibre and cable carry that. A 5 to 10 Mbit/s VDSL uplink
would be close to full. This is the one real scaling limit, and it is a
design matter (send less), not a language matter.

Not measured: packet loss, latency, jitter, a real internet link or NAT.
There was no root access for `tc netem`.

## Options compared

The three gaps docs/maken.md names are G1 internet play without port forwarding
or a VPN, G2 host migration, and G3 trusted client movement.

| Option | Role | G1 | G2 | G3 | Lockstep tests | Cost | Verdict |
|---|---|---|---|---|---|---|---|
| Keep the layer, fix its defects | unchanged | no | no | no | kept | days, in small steps | **do this** |
| SpacetimeDB | replaces layer and host | only with their cloud | no | by your own checks | lost or much slower | rewrite of the game's authority model | no |
| Rust rewrite of the layer (godot-rust) | replaces layer | no | no | no | kept only if written for it | weeks, plus a native build per platform | no |
| Rust or prebuilt transport peer (godot-iroh) | under the layer | yes | no | no | ENet stays for tests | small, one transport class | worth a spike |
| GodotSteam peer with Steam Datagram Relay | under the layer | yes | no | no | ENet stays for tests | small to medium, needs a Steam app | **best if we ship on Steam** |
| noray (hole punch, relay fallback) | under the layer | yes | no | no | kept, it is still ENet | small, plus a VPS someone runs | **best without Steam** |
| WebRTC (`webrtc-native`) | under the layer | yes | no | no | ENet stays for tests | medium: signalling, STUN, TURN | more parts than noray |
| Epic Online Services (EOSG) | under the layer | yes | no | no | ENet stays for tests | medium: Epic login flow | only if we need any-store lobbies |
| Godot `MultiplayerSpawner` and `MultiplayerSynchronizer` | replaces part of the layer | no | no | no | harder to drive | medium | no |
| netfox | replaces streams, on the same peer | with noray | no | yes, for the character | not verified | large: movement rewritten | later, only if cheating matters |
| Nakama, Colyseus | backend service | relay only | no | Colyseus moves authority off Godot | no | large | no |

Nothing on the market closes G2. No candidate documents migration of game
state, and the GodotSteam tutorial says host disconnects are not handled
(documented). Our replicated sets with late-join replay are the right base
for it. A new host needs the snapshot a late joiner already gets.

## Why not SpacetimeDB

SpacetimeDB is a database server that runs game logic as modules and pushes
table changes to clients. It suits persistent, MMO-style state. BitCraft
runs on it. It does not suit a host-simulated physics game, for five
reasons.

1. **One TCP stream, no unreliable channel.** Clients connect over a
   WebSocket (documented). The request for QUIC is open with no date
   (documented, issue 2619). Our position streams run at 20 to 30 Hz and
   rely on dropping late packets. On one ordered stream, a lost packet
   stalls every later update (inferred).
2. **Jolt cannot run in it.** Modules are WebAssembly or TypeScript
   (documented). There is no physics integration, and a user's Rapier build
   panics (documented, issues 3088, 5194, 2581). The balls, pins and spirits
   would still be simulated by a Godot host. SpacetimeDB would then be an
   extra hop and a transaction per update between the host and the clients
   (inferred).
3. **No GDScript SDK from the vendor.** The official Godot SDK is C# and
   needs the .NET build of Godot (documented). The request for a GDScript
   SDK is open and unstaffed (documented, issue 2592). The community GDScript
   SDK has one main author and was last tested on Godot 4.6.1 (documented).
   SpacetimeDB releases every 1 to 2 weeks, and 2.x minor releases still
   carry breaking changes (documented).
4. **It closes none of our gaps.** A self-hosted server still needs an open
   port. Only their cloud removes port forwarding, at $0 for roughly 7
   hours of 6-player play a month, then $25 a month (documented prices,
   inferred hours). Physics still dies with the host. Movement checks are
   code we can write on our own host today.
5. **Licence.** Business Source License 1.1 allows one instance in
   production (documented). Every player running their own instance is not
   obviously covered (not verified, needs an answer from the vendor).

It would also break the fast tests. A server tick runs on wall-clock
intervals and skips missed ticks (documented), so it cannot follow the fixed
step that makes our network tests take seconds (inferred).

## Why not a Rust module

godot-rust is usable and active: version 0.5.6 from 2026-11-22, with a
release every 1 to 3 months (documented). The problem is what a rewrite
would buy here.

- **Speed.** The hot code is already C++. The GDScript part costs 0.6 % of
  a tick with 6 peers (measured). A call across the boundary costs about
  0.1 to 0.5 µs (documented benchmark of godot-rust), so the boundary is
  neither a reason for nor against. The encode and decode callbacks live in
  the modules, in GDScript, and would stay there.
- **Safety.** GDScript is already memory safe. Rust's guarantees apply to
  the code moved, which is 764 lines that have no memory bugs to fix.
- **Features.** The Rust crates that fit (renet, renet2) do what ENet does.
  The ones that do more want the game state in Rust (naia) or in Bevy
  (lightyear), or need a rewindable simulation (ggrs) (documented).
- **Cost.** A Rust toolchain, a build before every test of net code, one
  native library per platform from CI, LLDB for crashes, and an upgrade per
  0.x release. godot-rust is still pre-1.0 and the 4.8 API level is not
  released yet (documented). The game loses "edit a script and press play"
  for its most cross-cutting system.

The narrow version does make sense. A compiled `MultiplayerPeerExtension`
can replace only the transport, behind `core/net/transport.gd`, and leave
every line of the layer alone. One exists as a prebuilt addon: godot-iroh
(QUIC with hole punching and relay fallback, MIT, v0.2.0 from 2026-10-28,
desktop only) (documented). Using it needs no Rust on our side. I found no
shipped game that uses it (not verified), so treat it as a spike, not a
plan.

## What does close the gaps

**G1, internet play.** Add a second transport behind the seam. `net.gd`
already asks `transport.gd` for its peer, and every candidate below hands
back a `MultiplayerPeer`.

- With a Steam release: GodotSteam's peer over Steam Datagram Relay. Valve
  runs the relays, IPs stay hidden, and invites come with it (documented).
  It needs a Steam app ($100, repaid after $1,000 revenue) and every player
  on Steam. A headless host must be a logged-in Steam client (documented).
- Without Steam: noray. It punches through NAT and falls back to a UDP
  relay. The Godot side stays a plain ENet peer, so it is the smallest
  change (documented). Someone must run it on a reachable machine; there is
  no public instance.
- For playtests this month: a VPN, which docs/maken.md already names. It
  costs nothing to build.

Tests keep ENet in every case. The lockstep tests need a transport that
only moves packets when the game polls it. Steam and async peers do not
(inferred).

**G2, host migration.** Build it ourselves, later, on the late-join replay.
No library helps.

**G3, trusted movement.** For co-op among friends docs/maken.md accepts this,
and I agree. If it starts to matter, netfox gives prediction and
reconciliation for the player's own character (documented). It cannot roll
back the balls or spirits on stock Godot 4.8 with Jolt, because the engine
has no manual physics step (documented, PR 76462 open since 2023). Adopting
it means rewriting player movement around inputs. A cheaper first step is a
speed and NaN check on the host.

## Defects in the current layer

The audit found these. They are the real cost of "our own implementation",
and each is a small change, not a reason to replace the layer. Ordered by
how likely a player is to hit them. Line numbers are at commit `5e2d5b7`.

| # | Defect | Where | Fix size |
|---|---|---|---|
| 1 | A dropped player rejoins as a new player: kolver, class and progress are gone. There is no reconnect and no stable identity. | `kolvers.gd:296`, `ambachten.gd:142`, `aanwas.gd:384` | medium |
| 2 | The host leaving ends the session (G2). | `net.gd:347` | large |
| 3 | No version check. An older build connects and drifts out of sync without an error. | `net.gd:327` | tiny |
| 4 | The interpolation buffer is a fixed 6 ticks, and the host-clock estimate snaps on a latency spike over 0.5 s. Spirits stream at 20 Hz, so two lost packets in a row run past the buffer. | `synced_bodies.gd:17`, `net.gd:284`, `track.gd:50` | small |
| 5 | All events of all modules share one ordered reliable channel. One lost packet delays every later event. | `net.gd:293` | small |
| 6 | The host runs any handler a client names, including the ones meant for messages from the host, such as `set:*:reset`. A mismatched build or a cheat can wipe host state. | `net.gd:296`, `replicated_set.gd:75` | small |
| 7 | Server relay is on, so a client can make the host forward traffic. | not set anywhere | tiny |
| 8 | A body's first snapshots can arrive before its spawn event and are dropped. It heals in a few packets. | `synced_bodies.gd:172` | small |
| 9 | A full packet of rotating bodies is 1760 bytes, above ENet's MTU, so it fragments. | `synced_bodies.gd:16` | tiny |
| 10 | The host logs an error when it broadcasts to a peer that just left. Harmless. | `kolvers.gd:298`, `net.gd:164` | tiny |
| 11 | The 8 s join timeout can trip while the host loads a level. | `net.gd:18` | tiny |

Defects 4, 5, 8 and 9 are argued from the code and from how ENet works.
They were not observed, because loss and latency could not be simulated.
Two things were checked and are fine: a client cannot pretend to be another
client, and a client cannot send objects or code.

## Recommended order of work

1. **Version check in the welcome** (defect 3). A few lines. It turns a
   whole class of confusing desync reports into one clear message.
2. **Only accept host-bound events on the host** (defects 6 and 7). Mark
   each handler with the direction it accepts, and turn server relay off.
3. **A loss and latency test.** Give the test transport a seeded drop and
   delay, so defects 4, 5 and 8 can be seen and fixed with a test that
   fails first. Tests already play in turns at a fixed step, so such a test
   would run in seconds and play the same way every time (inferred).
4. **Pick the internet transport** by how the game will be distributed:
   GodotSteam for Steam, noray otherwise. Spike godot-iroh for a day first
   (guess) if neither a Steam app nor a VPS is wanted yet.
5. **Reconnect with a stable player identity** (defect 1). Key player state
   by a token the client keeps, not by the ENet peer id.
6. **A bandwidth budget** before the big waves are tuned for 6 players:
   quantised positions, a cap per client, and send-on-change for spirits
   that move on a known path.
7. **Host migration**, only when the rest is done.

## What would change this advice

- The game needs dedicated servers, a persistent world or accounts. Then a
  backend becomes worth its cost, and SpacetimeDB or Nakama deserve a second
  look.
- A profile shows the encode and decode loops above 1 ms per tick. Then move
  only those loops to compiled code. That is a codec, not a network layer.
- Godot merges a manual physics step. Then client prediction for balls
  becomes possible and netfox's physics rollback is worth testing.
- SpacetimeDB ships an unreliable transport and a first-party GDScript SDK.
  It would still not run Jolt, so the verdict holds for this game.

## Limits of this report

- No measurement under packet loss, latency or jitter, and none over a real
  internet link.
- The 6-player numbers come from a test with 40 spirits. Larger waves are
  scaled by arithmetic.
- Not verified: whether netfox, godot-iroh and the community SpacetimeDB SDK
  run on Godot 4.8; whether Steam Datagram Relay has traffic fees;
  GodotSteam's licence; production use of godot-iroh.
- Library versions and dates are as read on 2026-12-21 and 2026-12-22.

## Sources

SpacetimeDB

- Product model, reducers, single thread: https://spacetimedb.com/docs/intro/misconceptions/
- WebSocket transport: https://spacetimedb.com/docs/clients/connection
- QUIC request: https://github.com/clockworklabs/SpacetimeDB/issues/2619
- Godot tutorial, C# and .NET build: https://spacetimedb.com/docs/tutorials/godot
- GDScript SDK request: https://github.com/clockworklabs/SpacetimeDB/issues/2592
- Community GDScript SDK: https://github.com/flametime/Godot-SpacetimeDB-SDK
- Physics issues: https://github.com/clockworklabs/SpacetimeDB/issues/3088 , https://github.com/clockworklabs/SpacetimeDB/issues/5194 , https://github.com/clockworklabs/SpacetimeDB/issues/2581
- Releases and breaking changes: https://github.com/clockworklabs/SpacetimeDB/releases
- Pricing: https://spacetimedb.com/pricing
- Licence: https://github.com/clockworklabs/SpacetimeDB/blob/master/LICENSE.txt
- BitCraft server code: https://github.com/clockworklabs/BitCraftPublic

Rust

- godot-rust: https://github.com/godot-rust/gdext , https://godot-rust.github.io/book/toolchain/compatibility.html
- Call benchmarks: https://github.com/godot-rust/gdext/pull/1688
- `MultiplayerPeerExtension`: https://docs.godotengine.org/en/stable/classes/class_multiplayerpeerextension.html
- godot-iroh: https://github.com/tipragot/godot-iroh
- renet: https://github.com/lucaspoffo/renet , renet2: https://github.com/UkoeHB/renet2
- naia: https://github.com/naia-lib/naia , lightyear: https://github.com/cBournhonesque/lightyear , ggrs: https://github.com/gschup/ggrs

Godot options

- GodotSteam releases: https://codeberg.org/godotsteam/godotsteam/releases
- GodotSteam MultiplayerPeer: https://godotsteam.com/tutorials/multiplayer_peer/
- Steam Datagram Relay: https://partner.steamgames.com/doc/features/multiplayer/steamdatagramrelay
- Steam Direct fee: https://partner.steamgames.com/steamdirect
- noray: https://github.com/foxssake/noray
- netfox: https://github.com/foxssake/netfox , physics guide: https://foxssake.github.io/netfox/latest/netfox.extras/guides/physics
- Manual physics step PR: https://github.com/godotengine/godot/pull/76462
- Jolt determinism: https://jrouwe.github.io/JoltPhysics/index.html
- webrtc-native: https://github.com/godotengine/webrtc-native
- Epic Online Services for Godot: https://github.com/3ddelano/epic-online-services-godot
- `MultiplayerSynchronizer`: https://docs.godotengine.org/en/stable/classes/class_multiplayersynchronizer.html
- Nakama Godot client: https://github.com/heroiclabs/nakama-godot
- Colyseus Godot SDK: https://docs.colyseus.io/getting-started/godot
