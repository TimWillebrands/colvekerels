# The rules of the game

What happens in a match, in what order, who decides it, and what beats what. For whoever changes a rule, or plays
to win. The design, and the list of bonuses, are in [spelontwerp.md](spelontwerp.md); how to make content is in
[maken.md](maken.md); how a rule is built is in [kern.md](kern.md).

The numbers are not here but in `wereld/`. This page names them as kind and key: `geesten chain_reach` is the key
`chain_reach` of the kind `geesten`. What a key means stands with it in `wereld/soorten.slarp`. A key with a dot
in it, such as `slag.kracht`, is a bonus: a class, a node of the web or a node of the guild gives it (`mods`), and
0.2 is a fifth more. [Bonuses](spelontwerp.md#bonuses-mods-keys) tells what the special ones do.

## What holds everywhere

- **Every computer moves its own kolver.** All the rest is decided by the host: hits, damage, coins, buildings,
  waves, points. A guest asks, the host judges with what is true there at that moment, and tells everybody.
- A match goes in ticks, sixty a second. First the hands: whoever wants a key press gets it in turn, and who uses
  it uses it up. The build menu and the hand that builds come before the blast and the stroke.
- Then the parts go on, always in the same order: kolvers, strokes, blast, arts, spirits, tricks, waves, agenda,
  campaign, race, towers, supply, pushes. The balls move last.
- A level names the parts that play in it. Without a part its rules are not there: no `aanvoer` and no tower is
  ever hungry, no `aanwas` and nothing is locked.
- A bonus belongs to a player or to the team. What counts for a player is the sum of both. The source that gave it
  (a node, a class) also takes it away.
- When a match starts over everything that was built or born in it goes, without coins and without points.

## Strokes and balls

### The stroke

Every kolver wears a **kluitklauw** on the left arm. It makes the balls, and its hook takes hold of ropes
(see [Rides](#rides)). Holding the button makes it let a ball fall. When that lies on
the floor the club goes back, and letting go strikes.

- **The ball is a thing.** It falls from `drop_up` high, `tee_forward` before the feet and `tee_aside` beside them, on the
  side of the club, and takes along the speed of who walks on (`drop_along`); for who stops it falls straight down. At an edge (`edge_below`) it falls nearer to the feet, so that one can strike
  out over it. It bounces and rolls as
  every ball does, and lies when a floor is within `lies_within` under it. A wind-up that began goes on, wherever the ball
  rolls after that.
- **Letting go too early** is no stroke: the ball stays where it falls. A next stroke plays it when it is still in reach.
- **A new ball takes its time.** The kluitklauw rests after each: `slagsoort cooldown` of the kind in hand, less by
  `slag.herstel`. That begins when it lets the ball fall, and anew when its owner strikes it. It is one rest for all
  kinds, so switching does not help. Who holds the button during it gets their ball when it is over.
- **What lies there needs no rest.** Any ball in reach can be struck at once, whoever let it fall and whether or not it was
  struck before. So a row of balls goes one right after the other, each with its own wind-up. A ball that was just
  struck counts again when it goes slower than `lies_slower`.
- **A row has an end.** A kluitklauw leaves `balls_out` balls where they are that nobody struck. For one more it takes back
  the oldest.
- **The feet do not count.** In the air it is all the same: the ball falls there and then, from that height, and goes
  along with who flies. Who still has it in `reach` when it lies can strike it, also before the landing. Who has not
  dropped a ball for nothing, and waits for the next one.
- **The ground counts.** On a slope the ball rolls off. The stroke finds it where it is, or not at all once it is out of
  `reach`. The slope under the ball also tilts the stroke, by `lie_share`: uphill it goes higher, downhill lower, and
  across a slope to the low side.

The wind-up takes `slag windup_seconds`, less by `slag.opwinden`. From `slag full_power` on `slag.vol` counts along with
`slag.kracht`. A bonus on time makes nothing more than four times as long.

The player asks, the host decides. In this order:

1. A player who is dazed is refused.
2. For a new ball the kluitklauw must have rested. Up to `slag early_seconds` too soon is allowed, but the next rest
   counts from when this one was over, so it gains nothing.
3. A stroke takes the nearest ball within `slag reach` of a point just before the feet, whoever let it fall. A loose
   ball (see below) cannot be struck. When there is none, there is no stroke. A kind with its own `ball` makes that one
   at the stroke and needs no other: there the rest is the time between two strokes.
4. If a crouching friend stands in front, the friend is struck and not the ball (see [Arts](#arts)).

The ball leaves in the direction of the look. It does not lie on that line but beside it, and meets it `aim_meets` on. Its loft is `loft_deg` of the kind, plus how far one looks up times
`pitch_gain`, and never below `lowest_deg`. Power picks a speed between `min_speed` and `max_speed`.

- A kind that is `automatic` (de Ratel) strikes at full power as long as the button is held, without wind-up. Its
  balls stray within `spread_deg`, less by `slag.spreiding`.
- A kind with `needs` is taken in hand as soon as it is earned. Who loses it falls back to the first kind.
- `slag.drieling` strikes extra balls, but only beside a ball from the own kluitklauw that nobody struck yet: right, left, right,
  `slag extra_spread` apart. Each does `extra_share` of the damage.
- Being dazed stops a wind-up, closes the build menu, puts the piece in hand away and ends a ride on a ball. Of
  two dazes the longer counts.

### The ball

- A ball is **live** from the stroke until it first touches something solid. It is **in play** until it has been
  slower than `ballen still_speed` for `rest_seconds`.
- It counts the metres it flew and the metres it rolled. Lower than `ballen ground_margin` is rolling.
- **Growth.** Rolled metres make a ball glow, in three steps: `slagsoort coloured_at`, `glowing_at`, `blazing_at`.
  Slower than `cools_below` it cools by `cooling_rate`.
- **What it is worth.** Damage is `damage` of the kind, times what it flew (up to `flown_damage` at `flown_full`),
  times what it grew (up to `rolled_damage`). Growth also makes tough spirits easier to go through
  (`rolled_resistance`).
- **How wide it rolls.** A cold ball hits what it touches. Growth lets it take spirits beside it too, up to
  `rolled_reach` metres farther once it has grown fully. So a stroke from some way off goes through a whole group, and
  one at somebody's feet does not.
- A ball goes when its time is up, when it falls out of the world, or when more than `ballen max_balls` lie about:
  the oldest first.
- A ball that is **loose** by its scene is shot, not played: nobody can strike it, it opens no gates and does not
  count for `max_balls`.
- A blast throws balls, but it is no stroke: it does not make a ball live.

**Pins.** A `kegelveld` stands its pins up at the start, and asking for them puts all of them upright again. The
host lets them fall and roll. The blast does not throw them.

## Spirits, and what a hit does

A spirit walks along its road (`pad`) at some distance beside the middle. It is the host's. At the end of the road
it steals `geestsoort steals` lives and is gone. A spirit that is beaten leaves its `reward` as a coin where it
fell. It dies once: two hits in the same tick pay once.

Each tick: first all spirits walk, then fire bites, then the bursts and blows that are due, then the balls are
tested against the bodies.

### A ball meets a spirit

A ball counts when it is live, or faster than `geesten min_hit_speed`. The same ball hits the same spirit only
once per `hit_cooldown`.

The **smak** is the mass of the ball times its speed. The damage is smak × `geesten damage_per_smak` × what the
ball is worth × (1 + `slag.schade`).

The smak is set against `geestsoort toughness`:

| | The ball | The spirit |
| --- | --- | --- |
| smak is more | goes through, and loses `pass_cost` of that toughness, less by `slag.doorslag` | is knocked aside (`knock_per_smak`) |
| smak is less | bounces back (`bounce`) | staggers back (`stagger_per_smak`) |

A ball that is too slow after the bounce is spent. `push_resistance` of the spirit makes every shove smaller.

After that, in this order: the damage; fire (`bal.vuur`); frost (`bal.vorst`); lightning (`bal.barn`), which jumps
to the nearest that was not struck yet, within `arc_reach`, for `arc_share` of the damage; the blow, for a kind
with `impact`; the chain (`slag.ketting`).

**A blow** (`impact`) goes off at the first thing the ball touches, and the ball is gone. It first pulls everybody
within `suck_radius` in (`slag.zuig` pulls harder), and then hurts all within `impact_radius` (wider by
`slag.inslag`), less towards the rim. The spirit that was hit straight only gets the part of the blow that is more
than the hit.

**The chain.** A ball that kills straight on goes on to the nearest spirit within `chain_reach`, as often a stroke
as `slag.ketting` says. It aims ahead of where that one walks. A ball with a blow does not chain.

**The hunt** (`slag.jacht`). A spirit that a player kills bursts, and hurts those around it by a share of its own
full health. Those who die of it burst too, up to `hunt_depth` deep. Fire of a player's ball counts as the player;
a tower does not.

### Shields

A spirit with a `front_share` below 1 lets only that share through from the front (`front_arc_deg`). A ball that
comes down steeper than `front_over_deg` goes over it. From behind there is no shield. Fire and lightning reckon
with what got through.

These have no direction, so no shield stops them: a blow, fire, a jump of lightning, a wave of a beacon or a mill,
and the shot of a tower that comes from high above (`arc_height`) or whose tower is gone.

### What beats what

| Two at a time | Which counts |
| --- | --- |
| cold | the strongest; as strong makes it last longer |
| fire | as strong or stronger takes over, weaker does nothing |
| a veil that wards | the strongest; as strong makes it last longer |
| the shield of a trick, its pace | the last call |

Towers push a spirit no further than `geesten push_share` of what it walked since the last push. So no row of
towers holds one back for ever. A ball has no such limit. A spirit that stands still (a nest, a sleeper, a
practice doll) is pushed in full, and walks back to its post after `post_rest_seconds`.

## Tricks

A kind of spirit with a `trick` does something besides walking. The host decides all of it. A kolver never dies of
it: it is **thrown** and **dazed**, and is spared for that daze plus `streken mercy_seconds`. In that time no
other trick picks it.

Only a ball that hits straight breaks a trick off. Fire, lightning, a blow and a tower do not.

| Trick | Whom | What | How to stop it |
| --- | --- | --- | --- |
| `sprong` (weerwolf) | the nearest kolver in sight, within `reach`, not nearer than `too_near` | crouches `warn_seconds`, aims until `lock_seconds` before the jump, throws all it lands on, walks back to its road | step aside after the aim is locked; or a ball of `foil_share` of its full health while it crouches |
| `buit` (aardman) | the nearest ball of stof that lies still | runs to it, carries it off at `loot_pace`; at the end of the road the ball is gone | beat it, and it drops the ball; or take the ball away first |
| `sluier` (wit wief) | the spirits around it | towers do only `factor` of their damage to them; balls do all | balls, or beat the wief first |
| `staar` (mare) | the nearest tower that is awake, also an empty one | stares `stare_seconds`, then the tower sleeps `sleep_seconds` | a ball of `foil_share`; the gaze also breaks beyond its reach |
| `stamp` (bullebak) | every kolver around it, once one is within `trigger` | rears up `warn_seconds`, throws all within `radius` | have the feet higher than `clear_height`: jump |
| `schipper` | as `stamp`, with the anchor | fights in phases | see below |

Two mares never stare at the same tower. A tower can only be stared asleep again after it woke.

**The Schipper** goes to a next phase when his health falls to a share of `phase_at`. He looks at that only
between two swings, so one great hit can skip a phase. At a phase he stands and calls: for `call_seconds` towers
do little to him (`call_ward`), then his crew comes up around him, as tough as he was made for this match. After
the first phase he also calls by the clock (`call_every`), but never past `crew_most`. Each phase makes him faster
(`phase_pace`, `phase_pause`).

## Towers

### Building one

The coins are the team's, the bonuses are the builder's. A place is refused for the first of these that is true:
the kind is locked; too few duiten (`cost`, less by `bouw.korting`); too far (`torens reach`); on or too near a
road (`road_margin`), unless on a roof made for it (`bouwdak`); in a `bouwverbod`; too near another tower
(`tower_gap`); nothing under its middle or its rim, or too steep (`max_slope_deg`), or too uneven (`max_step`); on
a roof that is not a `bouwdak` (`max_ground_height` above the road); something in the way, or somebody.

What players built is no roof: on a deck a tower may stand, however high that is. A look at the middle of a deck
puts it there, in the middle and square with the boards, its front as near to the builder as that allows. A look
at the edge puts it beside the deck. A deck on which a tower stands cannot be taken away before the tower.

A tower joins a free edge of a building piece by itself. Else its front turns to the builder. It stands in
scaffolding for `build_seconds`, less by `bouw.tempo`; until then it does nothing and takes no food.

Anybody may sell any tower within `sell_reach`. The team gets `sell_refund` of what was paid.

### What a tower is worth

Damage, reach and pace each add up three bonuses: `bouw.toren_*` of the builder, `toren.*` of the team, and
`toren.<kind>.*` of that kind. `kracht` of a kind makes its own thing stronger: the cold, the jumps, the push or
the fire. `toren.meesterstuk` is for the tower the builder built last, and moves on to the next one.

### Food and sleep

- One ball is `shots_per_ball` times to act. A new tower has food for part of `balls_at_start` (`torens
  food_at_start`), and holds `balls_max` at most, more by `toren.lading`.
- Each time it acts costs one, more by `toren.honger`. An empty tower stops. With `toren.nood` it goes on at that
  share of its pace.
- A mouth (wider by `toren.vang`) takes a ball only of its own `stof`, and only with room for most of it
  (`room_for`). What does not fit is lost. `toren.rantsoen` makes a ball worth more.
- With `voer.gloei` a ball from far makes the tower faster (`glow_haste`); a plain one does not.
- A tower that sleeps does nothing. Of two sleeps the longer counts.

### The kinds

- **Shooters** (Pijltoren, Blijde and the like) take the spirit that is furthest along the road, within their
  reach and beyond `min_range`. They turn, and wait `charge_seconds` before the shot. The shot follows its spirit
  and always arrives. It has the numbers of the moment it left, also when its tower is sold before it lands. Where
  it lands it splashes (`splash_radius`, `splash_share`), also when its own spirit is already gone. With `jumps`
  it goes on to the nearest that had none, each time weaker (`jump_share`). With `toren.eed` every shot also
  chills and splashes a little.
- **The Windmolen** winds up when a spirit is in reach, then pushes and slows all in reach at once.
- **The Vuurbaak** sets everybody in reach on fire, each `interval`.
- **The Kolfmolen** and the barn pass balls on: see [The mill decides](#the-mill-decides).
- **The Aardmansgat** makes the veins near it faster (`vein_haste`).

The towers act in the order in which they were built, and each looks anew at who is still alive. So no two waste a
shot on one that just died.

## Supply

Why there is supply is in [Supply](spelontwerp.md#supply) of the design. All of this is the host's.

### Veins

A vein (`ader`) brings up a ball of its `stof` every `every_seconds`, until `ready_max` lie there that nobody
struck. The next begins as soon as one is struck or carried off. More players make it faster
(`haste_per_extra_player`), and so do burrows near it, together up to `haste_max`. A ball that nobody struck and
that rolled off beyond `stray_metres` is taken away, and comes anew.

### A ball in a mouth

A ball that flies or rolls into the mouth of a tower is offered to it. When two mouths are at one place, the tower
that was finished first goes first; when it refuses, the next gets it.

What the ball is worth depends on the metres from where a kolver last struck it to the tower, seen from above and
lengthened by `voer.ver`:

| Call | From | Worth |
| --- | --- | --- |
| raak | anywhere | one ball |
| verre | `far_metres` | `far_worth` |
| kanjer | `kanjer_metres` | `kanjer_worth` |

`voer.waarde` counts over all of them. A ball that a mill struck is always one plain ball. Then, for the one who
struck it:

- `voer.delen`: every tower that eats, within `share_metres`, gets that share of the ball, in its own stof;
- `voer.rondje`: all kolvers within `round_metres` run faster for a while. A second round starts the time over, it
  does not add up.

`ziel.voer` is apart from this: a spirit that a player kills feeds shots to the nearest tower within `soul_metres`
with room for all of them.

### The stork nest

An `ooievaarsnest` (`role "nest"`) has `hold` storks, one more with `toren.ooievaarsnest.kracht`. Nobody tells them
what to do. A stork without work looks for some a few times a second, and does the best that there is:

1. What it can fetch: a ball that lies still, at a vein or anywhere else, or a ball out of a barn that holds the
   stof of a tower. Both where it fetches and where it brings lie within `attack_range` of the nest, seen from
   above, more by `toren.ooievaarsnest.bereik`. Nothing in between counts: it flies over houses and over mills.
2. For whom: each mouth gets the score of a mill (see below), how full it will be with all that is on its way,
   struck or flown. The way, there and on, costs `hop_price` for each whole reach of the nest. **The lowest score
   wins.** A barn comes after every tower, and wants most the stof of which it has least. From one barn to another
   nothing is carried.
3. No two storks go for one ball. And a ball with a kolver within `shy_metres` is left alone: nobody loses the
   ball that they were about to strike.

It flies `bird_speed` metres a second over the ground, faster by `toren.ooievaarsnest.tempo`, and needs
`relay_seconds` on top of that to take a ball and again to let it go. What it brings is one plain ball, however far
it came: it never counts as `verre` or `kanjer`. When the ball is gone on arrival, or the tower is sold, full or
asleep on the way, it thinks again from where it is, with what it carries. With a ball that nobody wants it
waits at home. When its own nest is sold it lets the ball fall.

A nest that sleeps sends nobody out. Birds are never hit, and they touch nobody.

What a nest is for next to a mill: a mill is cheaper and stronger where it sees the vein and the tower, and a row
of them goes as far as one likes. A nest needs no clear way, no row, and serves every stof at once; but it ends at
its ring. A kolver who strikes far gives up to three times as much as either.

### The mill decides

A mill and a barn take balls of every stof, up to `hold`. They also pick up what lies near them (`lying_reach`).
They leave a ball alone that they struck themselves, or that is on its way to another tower.

A mill that has rested (`relay_seconds`) and does not sleep looks where a ball should go:

1. It takes the stoffen in its store in turn, the oldest ball first.
2. It looks at every tower that eats this stof and that it can reach: straight, or by way of other mills with
   room. Each step must be within reach of the mill that strikes, with a clear way through the air.
3. Each tower gets a score: how full it will be, with the balls that are already on their way, plus `hop_price`
   for each mill in between. **The lowest score wins.** A tower without room for half a ball does not take part.
4. It strikes to the first step on that way. The next mill decides anew.
5. When nobody is hungry a mill gives to the nearest barn in reach that has room, with what is already on its way
   there. A barn gives only to towers, never to another barn.

So a tower far away has to be clearly emptier than one nearby. How it strikes: with the guild's `molen.drijf` flat
and fast (`drijf_*`), else with `molen.boog` high (`boog_*`), else plain (`relay_*`). When something stands in the
way it tries once more, higher and slower (`second_try`). It remembers for a few seconds whether a way is clear,
and forgets it as soon as something is built or taken away.

## Building pieces, and the hand that builds

### Where a piece comes

Pieces have edges (sockets) that fit each other. So have towers, houses and the level itself (`aanleg`). Two edges
join when each fits the kind of the other. The underside of a piece joins others but is never a place to build on.

A tower has four edges at its foot and four at its top. Those at the top (`TopVoor` and so on) lie at the height
of a deck on some whole number of decks: half a metre and then whole metres. So decks, stairs and ladders that
start on the ground come out there, and so do those that come from another tower. Only the slingerbok has none:
there the plane flies.

The hand picks a place in this order:

1. A free edge that the look passes over, no higher above it than `sight_height`: this is how one builds on from a
   bridge into the air. Of edges at some distance from the look (`sight_radius`), the furthest along it wins; of
   those above each other, as of a stack or a tower, the one that the look passes nearest.
2. The free edge nearest to where the look ends (`snap_radius`).
3. No edge: the grid of the world (`grid`), turned with the player in quarters. A piece with `pull` first tries
   whether one of its ends nearly touches a free edge.

**Made to measure.** A piece that joins with one end and nearly meets something with the other is cut to fit
(`stretch_*`). It gets shorter or longer, lies aside and slopes, each up to its own limit. A deck also turns its
far end (`stretch_turn`): it is cut off askew there, and lies flush against what it reaches. So a row of decks
closes with a tower however that one stands, and the next deck goes on square from there. Two things are
refused: an end cut so far askew that one side of the piece has less than a tenth of its length left, and a slope
over `stretch_slope`. Of more than one thing that it can reach, the one that asks least of it wins. It costs the
same as a whole one.

**What hangs** (`hangs`, the ladder) has one end. It is as long as it is from its edge down to the ground or to
the first piece under it, within its own limits; each metre costs the same (`cost_by_length`). The look may be at
the edge, or at anything under it: then it hangs from the nearest edge above, and of a stack from the highest that
it can reach down from. With less under an edge than its shortest there is no place.

The posts of a deck go on down to the ground, or to what stands there (`post_metres`), but not over a road. That
is only how it looks: a piece needs no support, and one in the air stays there when what is under it goes.

A kind that is `drawn` (the paths, the glijbaan) takes two presses: the first is where it begins, the second where
it ends. It can bend (`draw_bend`) and rise. Its far end joins an edge near the look; else it stays as high as it
began, and never comes below the ground. A share of its price goes with its length (`cost_by_length`). A kind with
two `points` (the tokkelbaan) also takes two presses, and its rope must be long enough, not too long, and free.

A place is refused for the first of these that is true: the stretch is wrong; the kind is locked; too few duiten
(`cost`, less by `bouwsel.korting`); too many pieces (`max_pieces`); too far (`reach`, more by `bouwsel.bereik`);
on the road or too low over it (`road_clearance`); a `bouwverbod` that `forbids_pieces`; something in the way; the
builder, or somebody else, in the way; the rope; the second end.

What a piece joins is never in its way. The host judges all of it again before the coins go. There is no
scaffolding: a piece stands at once.

**Taking away.** Anybody may take any piece away within reach, but not one that is `fixed`, and not one that
something still stands on. The team gets `refund` of what was paid. What a level brings itself (`bouwwerk`) costs
nothing and stands there again when the match starts over.

## Movement and rides

What the hands do is in [Movement](maken.md#movement). The rules under it, all of the kind `loop`:

- **On the ground** friction brakes and the wish to run speeds up. **In the air** there is no friction, and only
  the speed in the wished direction counts for `max_air_speed`. So whoever turns along with the flight gains
  speed.
- Holding jump jumps again on landing (`enable_bhop`), before friction bites.
- A slope steeper than `ramp_angle_threshold` is not walked but surfed. A tower wants it flatter still (`torens
  max_slope_deg`).
- A step up to `step_height` is climbed without loss, also in the middle of a hop.
- Crouching in the air pulls the feet up. Nobody stands up under something low.
- `loop.snelheid` and `loop.sprong` make faster and higher. `loop.luchtsprong` is a number of jumps in the air.
  They come back on landing and by any ride. Just above the ground (`kolvers air_jump_floor`) the press is kept
  for the hop.
- **In the bog** one runs slower (`bog_speed`, less so with `loop.dras`), hardly jumps (`bog_jump`), and landing
  eats speed (`bog_landing_keep`). A blast still throws one out. A firm road or island on the bog is no bog.
- Nobody dies. Who falls out of the world stands at the start again.

### Rides

One ride at a time; the springplank is asked first, then the ladder, then the rope. A key that was already held
counts only after it was let go. When a piece is taken away its riders fall.

What carries a kolver turns their speed and does not take it. A run becomes a climb, a climb a run, a run along the
ground a swing up over a wall; and who lets go has the speed that they had, wherever they go on to. One thing takes
speed: a rope that one flies into from aside, faster than anybody runs.

| Ride | Begins | Goes on | Ends |
| --- | --- | --- | --- |
| springplank | feet on it | up with `launch_speed`, more by `springplank.kracht`; the fall is lost, the run is kept | at once; no board throws again for `relaunch_seconds` |
| ladder | moving or pushing towards it, or looking at it in the air | up and down (`climb_speed`, `descend_speed`); ladders above each other are one | jump: off it, to where one looks (`release_away`, `release_up`); crouch: let go; at the top one runs on over the edge |
| the pole | see [Arts](#arts) | | |
| tokkelbaan | in the air, passing the rope with the hands (`grab_reach`), or jumping below it (`grab_below`); or flying fast and along it, from further off (`hook_side`, `hook_below`) | slides down by `slide_gravity`, along the bow that the rope hangs in (`rope_sag`) | jump: a hop (`release_hop`), with all speed ahead, and aside to where one pushes (`release_aside`); crouch: a drop; before a pole one flies on |
| a ball | see [Arts](#arts) | | |

Who takes hold of a rope shoots the hook of the kluitklauw at it and hangs from its line. The ride begins at once, and
does not wait for the hook (`hook_seconds` is looks only). That may be anywhere along the rope. The speed along it is
kept, a fall helps who goes down and does not slow who goes up, and from standing still one pushes off (`push_off`).
One goes the way one moves; who comes from straight aside or stands still, the way they look; and who looks aside too, down. The body goes on
where it went, and swings to where it hangs from there (`swing_rate`, `swing_damping`). It hangs straight under the rope,
swings out beside it to pass a pole (`side_offset`, `pole_distance`), and lifts its feet over a floor that is a little
higher than they hang (`feet_lift`); anything else that is solid ends the ride.

Who flies along a rope is helped to it. At `hook_from` or faster, and at most `hook_angle` degrees off its line, the
hook reaches `hook_side` metres beside one and `hook_below` above one's feet, also on the way down.

The speed across the rope, seen from above, turns along it (`turn_share`) as far as the arms can take it: up to
`jerk_free`, which is more than a run. Faster than that the rope **jerks**. The more speed across, the more is lost,
and at `jerk_full` nothing is left of it. So at 27 metres per second one loses nothing up to 24 degrees off the
rope, and straight across one is left with `push_off`. Who loses speed to a jerk is also dazed: `daze_seconds` for who
loses all of it, less for less. A dazed rider hangs limp and swings longer (`limp_damping`), cannot let go, and is not
driven by `tokkel.haak`; a key that they press meanwhile counts as soon as they come round. The bonus `tokkel.zwenk`
spares one that share of every jerk, and at 1 there is none: then every speed turns along the rope, from any side.

Who runs into a ladder goes up it with that speed (`turn_share`), and slows down to `climb_speed` little by little
(`climb_drag`). Over the top the climb becomes a run as fast, and never slower than `over_speed`, with a small hop over
the edge (`over_hop`). At the bottom, and with a crouch, one keeps the speed down. The figure faces the ladder,
wherever its player looks.

A rope that one let go of is not caught again for `regrab_seconds`, and does not keep one from another rope beside it. So
one rides from rope to rope: off the end of the one, onto the next.

With `tokkel.haak` a rope also takes one up or along, in the direction one pushes, at `hook_speed`.

## Arts

**Polsstokspringen** is for everybody. The pole needs something to push against, within its length (`pole_length`) of
the hands (`grip_height`): ground, the edge of a roof ahead or just behind, or the face of a wall. It looks for that in the
direction one runs, else pushes, else looks, and takes the spot that brings one highest; of spots that are alike, the one
nearest `plant_ahead`. When it reaches nothing, nothing happens and no rest is spent. Who holds the key goes on feeling:
the pole is planted as soon as it reaches something. So who falls short of a roof can still plant it on the edge.

It is seen to come out of the kluitklauw on the left arm (`pole_out_seconds`), which points along it, and to slide in again
when it comes off (`pole_in_seconds`). In the air, while it feels, it is out and sweeps below the feet; every player sees
that of the others. None of this changes where it stands or what it does.

Then one swings round its foot. The speed that one has turns up round it (`vault_turn`), a fall too, and the pole pushes
(`vault_push`) for as long as it reaches, `vault_longest` at most; a jump or a crouch lets go of it. It brings one
`vault_height` up, and higher for who runs fast (`speed_to_height`), up to `vault_highest`; past it the run is whole again.
Near ground gives all of that. Ground at the end of the pole gives less, and when it is less than half the pole does not
take it. Against a wall it lifts less (`vault_on_wall`), and in the bog as well (`vault_in_bog`).

The pole rests `vault_seconds`; `loop.polsstok` makes it higher and sooner. A wall that stops one on the way up gives the
speed back once one is over it (`push_seconds`).

**Balrijden** (`kunst.balrijden`). A stroke of `ride_kind` while crouching takes the kolver along on its ball. It
steers a little (`ride_steer`) and hits what it rolls into, as any ball. It ends with a jump, which keeps the
speed; after `ride_seconds`; when it is too slow; against a wall; by a daze; or when a friend strikes the rider.

**De meeslag.** A friend who crouches in front, within `friend_reach`, says yes: the stroke sends the friend away
and not a ball. The kind of stroke gives the loft (`friend_loft`), the power gives the speed, `kunst.meeslag` adds
to it. The friend's fall is lost first. The host decides that it happens, the friend's own computer moves the
friend.

## A mind that leaves its body

Two things take the mind of a player out of the body: Uittreding and the Vlieger. The view goes there in `kolvers
mind_seconds`. The body stays behind and kneels: it does not walk, strike, blast or build.
What the mind throws is of that player, so their bonuses count for it. Only one thing has the mind at a time, and it
stays home while a screen is open, while the player rides or is dazed. A daze calls it back at once. The button of the
blast lets go. What is thrown out there is no stroke of the club: nobody can take it in the hand.

### Uittreding

Who has `boog.uittreding` and strikes a `uittreding stroke` goes along when the ball is at the top of its arc and has
risen `least_height` above where it lay. A ball that comes to rest or is gone before that takes nobody along, and a new
stroke of that kind takes the place of the last one.

1. The mind hangs there for `hover_seconds`, longer by `boog.zweven`, and looks down.
2. It throws `bolts`, more by `boog.schichten`, each `bolt_pause` after the one before, sooner by `boog.tempo`. None
   goes higher than `highest_deg`. Holding the button goes on throwing.
3. A bolt is a ball of `bolt_ball` that bursts where it lands, worth what the kind `bolt_kind` says; `boog.knal` makes
   it burst harder.
4. After the last bolt it stays `after_seconds` to see it land, and then it is back.

A mind that threw a bolt rests `rest_seconds`, sooner by `boog.rust`. Only a look costs nothing. The host counts the
bolts and the pauses; it allows `early_seconds` too soon and hears a bolt until `late_seconds` after the end.

### The Vlieger

A tower `vlieger` is a sling with a plane on it. It eats nothing and shoots at nothing. A ball of `fuel` that a player
struck and that rolls into its trough is used up and throws the plane up, with the mind of that player in it. A ball
that nobody struck does nothing, nor does one that a mill passed on. When its pilot cannot come the ball lies there
again and the plane stays.

- It lies there for `hold_seconds`, leaves at `launch_speed`, and turns to where its pilot looks, at most `turn_deg` a
  second. A dive makes it faster, a climb slower, and level it goes back to `cruise_speed`.
- One ball burns for `fuel_seconds`, and all of it is gone further than `leash` from the sling. Without fuel the nose
  hangs down (`droop_deg`): the pilot can still turn, but not stay up.
- It has `pellets` of hail, one each `pellet_pause`, that go at most `aim_deg` beside the nose. A pellet is a ball of
  `pellet_ball`, worth what the kind `pellet_kind` says.
- It bursts on whatever it runs into: ground, walls, a spirit within `touch`, or below `deepest`. Letting go bursts it
  too. The unseen walls around a level (the map `border`) let it through; the land behind them does not.
- The crash hurts all spirits within `crash_radius`, by `crash_damage` in the middle, for a slow plane down to
  `crash_least` of that and for a fast one up to `crash_most`. Its pilot sees it for `after_seconds`.
- A daze takes the mind out of it. The plane flies on by itself until it comes down.

After the crash the sling winds back in `rewind_seconds`, and takes no ball meanwhile. The pilot's own computer flies
the plane and says where it bursts. The host launches it, counts the hail and deals the damage, and believes no place
further than `reach_slack` from where it last heard of the plane.

## The blast

The blast has `max_charges`, more by `knal.ladingen`. They come back one by one, each after `recharge_seconds`,
sooner by `knal.herladen`. The host takes the charge. It goes off where the look meets something, or in the air at
`ray_length`.

Everybody sees it leave the kluitklauw of who shot: the arm points at the spot, a streak goes there, and the arm comes back
within `arm_seconds`, sooner for a stroke. The three runes on it are the charges, one that glows for each that is left;
of more than three, the last three.

It pushes away from its middle, less towards `radius`: kolvers (`kolvers blast_gain`) and balls (`ballen
blast_gain`). A fall is not lost first, so a blast late in a fall lifts less. It does nothing to spirits, towers
or pins.

## Friendly fire

What flies against a kolver pushes them. Nobody is hurt: it costs the footing, and sometimes the edge one stood
on. The numbers are of the kind `stoot`; a level without that part has no pushes.

| What | How hard | `source` |
| --- | --- | --- |
| a ball | as two bodies that bump: by the weight of the ball and `kolver_mass`, and by how fast they close in | `bal` |
| the shot of a tower | the same, by its `shot_mass`; 0 goes by, as light does | `toren.` and the kind |
| where a shot bursts (`splash_radius`), or a windmolen blows (its reach) | `shove` right beside it, less further off, nothing at the edge | `toren.` and the kind |
| the impact of a stroke | `burst_speed`, by the smak of the ball (`burst_smak`) and the size of the impact (`burst_radius`), to one and a half times each; less further off | `inslag` |

- The push goes along the line between the two. What comes low lifts, what grazes turns one aside, and who runs
  along with a ball hardly feels it. At least `lift` of it goes up as well, or the ground would stop it at once.
  No push is over `most_speed`.
- The ball loses what the kolver gets, and bounces off (`bounce`). A shot of a tower goes on to its spirit.
- What is slower than `least_speed` does nothing, so one can walk up to a ball, or over it.
- A ball goes past who struck it for `own_seconds`. After that it knows no friends, also not when it comes back.
- The same ball or shot does not push the same kolver again for `again_seconds`.
- **Without footing.** A push takes `reel_per_speed` seconds of footing for each m/s, at most `reel_most`. They
  count only on the ground. Until they are over friction and steering have `kolvers reel_grip` of their hold.
- Who rides or climbs feels nothing, and does not get it later either.
- The host decides for the balls, for it moves them. Shots, bursts and gusts every computer sees by itself, and
  it pushes only its own kolver.

## The purse

One purse for the whole team. Only the host adds and takes. Who asks for what the purse cannot pay is refused; it
never goes below nothing.

A coin joins another that lies near (`merge_radius`). Who comes within `pickup_radius` (wider by `loop.raap`)
picks it up for the team, at full worth. When a wave is over what still lies there comes in by itself, but only
for `sweep_rate` of its worth.

## Growth: the web and the guild

What is in the trees is in [The web](spelontwerp.md#the-web-the-players-tree) and [The
roster](spelontwerp.md#the-roster-the-teams-tree).

| Gives xp | To whom |
| --- | --- |
| damage and kills with balls | who struck |
| damage and kills of a tower | who built it |
| a finished tower, a building piece | who built it |
| a coin | who picked it up |
| a wave that is over | everybody |

The first level takes `first_level_xp`, each next one `level_xp_growth` more. A level gives points for the web. A
node can be bought when it is linked to one that is already held. The start of a class is free and cannot be given
back. Without a class there is no web. Nobody passes through the start of another class.

What somebody wears follows from the nodes they hold and from nothing else, so it is the same on every computer and
goes back with the points. It changes nothing in play. See [What the web makes of a
kolver](spelontwerp.md#what-the-web-makes-of-a-kolver).

Another class gives all points back and begins at its own start. The xp stays.

**The guild** gets points at the start, for each wave, and more for a wave that cost no life. Any player may spend
them, for all. A node can be bought when:

- there are points enough for its `cost`;
- `needs` of the nodes that lead to it are bought. `requires` and `requires_any` together say which those are, each
  counted once. `needs` is 1 unless the node says more; a node that nothing leads to is open. A fusion needs 2;
- no other node of the same `keuze` was bought. Of a choice only one ever counts, so a node that needs more than
  its choices leave would never open.

A guild node is for good. The book shows how far a fusion is ("1/2") and what is still missing.

A kind that no node unlocks is open from the start.

### Over a whole campaign

- Without a campaign every match begins with nothing. In a run levels, nodes and points go along to the next
  chapter. Starting a chapter over gives back what everybody had on arriving there, so every point spent since
  then is free again.
- Who joins later gets `late_share` of the average xp of the others.
- A run that begins in a later chapter begins with the head start of that chapter (`advance_points`,
  `advance_team_points`).

## Classes and hats

A class gives a stroke, a few bonuses and a start in the web. One takes or changes it only in the phases of
`change_phases`; a match without waves is always open. When the waves begin, whoever chose nothing gets
`default_class`. Without waves, as in the hub, nobody needs a class: who chose none has none, and wears plain
undyed linen, until they choose (`default_without_waves` gives them the default class there after all). The class stays when a match starts over, and one that was chosen is asked for again in the next.

A hat does nothing but tell players apart, so no two wear the same. Who asks for one that is taken keeps their
own, or gets the first that is free. With more players than hats somebody goes bareheaded.

## Waves

A match goes: waiting, **vloed** (spirits come), **eb** (rest), vloed, and so on, until it is won or lost. Anybody
may begin, and may call the next wave during the eb. Calling early pays for each second that was left
(`early_bonus_per_second`). During the eb the board counts down and says what comes next. Its last five seconds
are red and tick.

- A wave (`golf`) has files (`groep`) that run side by side, each with its own road, delay and interval.
- More players bring more spirits (`count_per_extra_player`) and tougher ones (`hp_per_extra_player`), up to
  `max_players_scaled`. They are counted when the wave begins; who joins later counts from the next one.
- How hard the campaign is played (`peil`) counts three times: `hardness` for how tough a spirit is, `crowd` for how
  many come in each file (always one at least), and `rest` for how long every eb lasts.
- How tough a spirit is: `difficulty` × the wave's `hp_scale` × the players × the hardness of the campaign.
- A wave is over when none has to come and none is left, beaten or at the end of the road. It pays
  `wave_bonus_base` and `wave_bonus_per_wave` for its number.
- The lives are `have lives`. A spirit that reaches the end during vloed or eb takes some. At none the match is
  lost, and all that still walks goes.
- After the last wave the match is won. Then, or after losing, the same key starts the match over.

### An attack

In a level with a `bestorming` the kolvers go to the spirits. The nests (`nestplek`) stand there from the
beginning, and sleepers (`slaper`) lie on the road like pins.

- It begins when somebody asks, or strikes a nest.
- The first `awake_at_start` nests are awake, and `awake_per_nest` more for each that broke, in the order of the
  level. A nest that is struck wakes too. With `awake_at_start` 0 all are.
- **Vloed.** Every awake nest sends `sorties_per_flood` files, one each `sortie_seconds`. Each file it sent and each
  nest that broke makes the next heavier. It sends nothing while more than `most_alive` walk about. What comes gets
  tougher by the minute (`tougher_per_minute`), and only the minutes of vloed count.
- **Eb.** When all those files were sent and nobody walks any more, it is rest for `lull_seconds`, and the team gets
  `sortie_bonus`. Then the next vloed begins. Sleepers and nests do not keep a vloed going.
- With `sorties_per_flood` 0 a vloed has no end: the nests send on until one breaks.
- A nest that breaks pays `nest_bonus`, calls off what it still had to send, and gives `rest_seconds` in which no
  nest sends anything new. What the others had already sent still comes. Broken during a rest that would last longer,
  it does not shorten that one.
- Calling the next wave ends either rest. Nests can be struck in a rest as well.
- The heart (`heart`) takes only `shut_factor` of all damage while another nest stands. It loses that shield the
  moment the last other one breaks. After the rest it begins to send its own files, and the finale is the first.
- All nests broken is won, however many spirits still walk.

## The agenda

One point at a time, the same for the whole team. A point is done by something that happens a number of times
(`event`, `count`), by a node in the web (`web_node`), or by somebody at a place (`place`), if need be fast enough
(`speed`).

- What happened before its turn counts too with `ahead`, and then the point is done at once.
- A point that is done pays its `coins` and is read out for `pause_seconds`. A point that is passed over, by
  `dropped_by` or by the players, pays nothing, and the next is there at once.
- Anybody may pass a point over. Holding the key ends the agenda for all.

## What one can use

A guide, the guild table, the map table and a `gebruikspunt` are used with the same key. Which one, and what it does, is its own; the numbers for all of
them are the `gebruik` of `waarden/gebruik`.

- A kolver can use what they stand within `reach` of, not more than `reach_height` above or below it, and look toward: at most `look_degrees` beside it,
  seen from above. Who stands on it looks at it.
- Of more such things the key is for one: the one with the least of angle and distance together, each as a share of the most that it may be. Another
  takes over when it is better by `holds_on`. The sign hangs over that one, so a press never does anything that no sign said.
- On a controller the key shares the button that sells. A piece or a tower in the hand, and one that they aim at and may sell, go before, and then there
  is no sign.
- It works while a wave runs. A thing that is used `by_itself` is so without the key, at the start of each visit, but not in a wave, nor by who has
  something in hand or winds up. A visit is over after `visit_ends_seconds` away.
- It is of one player. What the host has to know is asked by what opens.

## A talk with a guide

A `gids` is somebody of the place who stands in a level to tell something. What it says and how it stands is its own; the numbers
for all of them are the `gesprekken` of `waarden/gesprekken`.

- It looks at the nearest kolver within `near`, and turns at most `turns` from its place. To a player who never talked with it, it calls one of its
  `hail`, and not again for `hail_rest`.
- Who stands on the ground [within its reach](#what-one-can-use) can talk with it. The kolver then walks to its place beside the guide, and the view goes to the frame. The
  mind counts as [out of the body](#a-mind-that-leaves-its-body): the kolver does not strike, blast or build, and nobody talks while riding or dazed.
- The first time it says all of `greets`, after that one of `greets_again`, in turn. Then one can ask what its `topics` hold. A topic that is `once` is gone
  after that. Who talked with whom, and who asked what, is remembered by each player's own game until it is closed.
- A talk ends when its player chooses so, or walks on for `walk_off_seconds`. Then the guide says one of `farewell`. It also ends, without a word, when the
  kolver is dazed, carried off or pushed 2.5 m from its place, and when a screen takes the mind back.
- Nothing stops for a talk: waves come, and spirits walk. A talk gives nothing and costs nothing.
- It is of one player. Their own computer starts and ends it, without asking. The host only passes on what is said, and only what the level has; so the others
  see the two stand there, and hear and read the guide if it is `overheard`.
- More players can talk with the same guide at once. The second stands on its other side and sees the frame in the mirror; who comes after those stands
  `stand_apart` farther out.

## The campaign

How one is written is in [A campaign](maken.md#a-campaign).

- A chapter is locked until every chapter in `requires` is won. A won chapter stays open.
- One travels by striking a ball through a gate, by standing on its doorstep for `hold_seconds`, or from the map.
  A countdown follows (`start_seconds`, or `leave_seconds` back to the hub). While it runs any gate or the map
  calls it off.
- When a match is over the countdown starts by itself and cannot be called off; only starting the match over stops
  it. Who won goes on to the next chapter that is open (with `in_one_go`), else to the hub. Who lost goes to the
  hub.
- A campaign that `stays` lets nobody go by itself after a win: everybody is still there. The level can be played once more, or one
  chooses to go on to the next chapter or back to the hub. That starts a countdown which can be called off.
- A won chapter keeps the most lives it was ever won with.
- How hard it is (`peilen`) is chosen in the hub only. It says how tough the spirits are, how many come and how long
  the players rest in between.
- A hub can have more campaigns than one: each that names it as its `hub`. Anybody chooses one at the map table.
  That calls a countdown off and ends the run, and what was won is kept for each campaign apart. The host keeps the
  choice for the session.
- A player can have campaigns of their own, and add one while the game runs. Whoever opens the map table makes the host look for them:
  that calls a countdown off only when something changed. The host tells the guests all of a campaign, so they need nothing to play it.
- A campaign of the game in which a player changed something is there twice: as the game has it, and with their levels in it. What was won is kept
  for each apart; theirs begins with what was won in the other.
- Who began in a hub that they changed comes back to that one.
- What the host has of their own counts for everybody in a match, also a track or the numbers of a tower. What a guest has of their own does not.
- From the start menu a player can go straight into any level, also into a chapter that is still shut. That begins a run there, with the points that a player would
  have by then.
- A gate in the hub that names no chapter leads to the first chapter of the campaign that was chosen.
- The progress is the host's. Guests play along in it.
- A run begins on leaving the hub and ends on coming back.

## The race

- Standing in the first point puts the clock at nothing; it runs from the moment one leaves.
- Points with the same `order` lie on different routes; one of them is enough. With `strict` they must be passed
  in turn. Without it only the start and the bell count.
- One passes a point by being in it: within its `radius`, and below its `height`. A point with a `gate` is also passed
  by who flies over it or beside it: so many metres to each side, up to `gate_height` above it, and from there to 12
  metres on the way that it faces. The start has no gate.
- A point with `catches` holds who passed it last. Whoever falls that many metres below it is put back on it, at
  rest, and the clock runs on. A tap on the key `parcours_terug` (T) does the same at any moment. Who holds it for
  `restart_hold_seconds` is put at the start, for a new run.
- The route of a time is the one on which most of the passed points lie. Of points with the same `order` only the
  first that was passed counts, and of two routes with as many points the one that was passed first.
- With `win_seconds` the race wins a match without waves: once everybody has rung the bell in a run, or that many
  seconds after the first of them did. After that anybody can ask for once more: the match starts over, everybody
  stands at the start, and the best times stay.
- The bell ends the run. A run longer than `give_up_seconds` stops, and a time under `fastest_believed` is not
  believed.
- The board has the best time of each player who is there. Of two equal times the first one set stands above. The
  host keeps the clocks.

## Land, bog and roads

Every computer makes the same ground from the level. In this order:

1. The flat field (`veld`).
2. The shapes (`heuvel`, `dijk`, `golving`) in the order of the level. Each says with `meets` what it does to what
   is already there: add to it, stay where it is the highest, or pull the ground to its own height.
3. The roads that lie on the ground (`follows_ground`): level from side to side, with a `shoulder`, bumps evened
   out over `even_out` metres. Where two meet the last one counts. A bridge leaves the land under it alone.
4. The water (`sloot`) sinks into it; the deepest counts. With `dam_under_roads` the ground stays up under a road.
   A road that `wades` goes down through the water.

With `veld boggy` the field is bog. Roads and shapes that are `firm` are islands in it.

Distances to a road are seen from above.

## The music

How the music is written, and what its words mean, is in [The music](maken.md#the-music). The host's conductor
decides at every bar line what is played; everybody plays the same notes. The conductor reckons with three
numbers:

- **Progress** picks the act. In a defence it is the wave; in an attack it is the share of nests that broke
  (`nest_share`), and the last act is for the heart.
- **Pressure** picks the phrase and the parts. It grows with the spirits that are out, the lives lost, a spirit
  that just got through, a nest nearby and a fight around a kolver. It rises fast (`rise_seconds`), falls slowly
  (`fall_seconds`), and never falls below a share of what it recently was.
- **Rest** comes when no wave runs and nobody is left to fight.

At a bar line the first of these that holds is played:

1. an ending that is under way goes on;
2. the match is over: the ending for won or lost begins;
3. it is rest: the phrase is closed with a cadence, then the phrases for rest go round;
4. the flood is near: the bars until then are counted, the tempo bends a little (`flood_bend`), so that the pickup
   ends when the flood begins;
5. the act changed: over the bridge to the next, at the end of a phrase;
6. else the next phrase that fits the pressure.

A flood that comes early or late is met at the next bar line. The short stings are each player's own and fall on
the next beat.
