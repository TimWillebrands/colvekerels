# Game design

What the game is, and the contracts between the modules that make it. The
world is in `docs/wereld.md`, the look in `docs/design.md`. Numbers here are
targets; the ones that count are in the inspector.

## One evening

Up to six players stand in the korpshuis at Medemblik. They pick a hat, race
each other up the tower, and gather at the map table. The Oudste picks a
campaign and a difficulty. They leave through the great door and play three
levels in a row, 10 to 20 minutes each. Then they are back in the house, with
a trophy or an excuse.

**What a run keeps.** A run is one campaign from start to end. The skill web
and the roster of buildings both start empty and grow over the whole run.
Between runs nothing stays but looks (hats, faces) and records. Lost a level?
Play it again with what you had when you arrived, or go home and end the run.

**Pace.** The outer edge of both trees comes within reach after about 20
minutes of play, for a player who goes deep. A whole run gives enough for one
deep branch and half of another. Nobody ever has everything.

## The three pillars

1. **Every stroke counts twice.** A ball does something on its way and
   something where it lands.
2. **The supply is the attack.** What towers eat are balls. They fly over the
   battlefield, and through whoever stands on it.
3. **Speed is a skill.** Everyone can get anywhere. A good player gets there
   in a third of the time and strikes on the way.

## Supply

Towers are bound spirits and **a spirit that is not fed does nothing**. Not
slower: nothing. Its fire goes out and it asks for what it eats.

| Stof | id | From | Eaten by |
| --- | --- | --- | --- |
| IJzer | `ijzer` | A bank of bog iron | What shoots |
| Turf | `turf` | A peat cutting | What burns or blows |
| Barnsteen | `barnsteen` | A beach or a mound | What is not of this world: ice, lightning, sleep |

- A **vein** (`Ader` in a level) puts out balls of one stof until a few lie
  ready. Whoever strikes near one plays that ball.
- A ball of its stof that comes near a tower is caught and eaten. Rolling,
  flying, off a roof, off a friend: all the same.
- **Distance pays.** `raak` below 30 m counts once, `verre raak` from 30 m
  twice, `kanjer` from 60 m three times.
- A ball on its way hurts what it hits, like any other ball.
- A **kolfmolen** automates it. It catches any ball of stof in its ring and
  strikes it on: to the hungriest tower in reach that eats it, or else to the
  next mill on the way to one. Nothing to set. It always counts once.
- A tower starts with half a load, so a first tower works at once.

Early in a run players feed by hand, in Wiron nobody can: that is what the
mills are for, and where they stand is the plan of the defence.

## The roster (the team's tree)

`aanwas.tscn`, `gildeknopen`. The team earns points by beating waves and
nests and spends them together. Three chains, each from something everybody
has. **Points are what is scarce, not towers**: every base tower is for sale from
the start, and a run buys about half of the tree.

- Nodes with the same `keuze` exclude each other: **taking one closes the others
  for the run**. That is for the upgrades of one tower, for two rivals and for the
  doctrine, never for whole kinds of towers.
- A node opens when `needs` of the nodes that lead to it (`requires`,
  `requires_any`) are bought: 1 is any one, all of them is all, in between is a
  **fusion**. "2 of vuurbaak, Weerhaken, Snelle pezen" is the vuurbaak and either
  of the two, because those two exclude each other.

**Geschut.** Four spirits: the arrow (pijltoren, ijzer, given), the wind, the ice
and the fire.

| Spirit | Costs | One upgrade of two (1) |
| --- | --- | --- |
| Arrow: **pijltoren** (ijzer) | given | Weerhaken / Snelle pezen |
| Wind: **windmolen** (turf, pushes back) | 1 | Stormwieken / Brede wieken |
| Ice: **ijspegeltoren** (barnsteen, slows) | 1 | Strenge vorst / Zware pegels |
| Fire: **vuurbaak** (turf, burns what is near) | 1 | Loopvuur / Smidse |

Every two of them make something that only who has both can get. For the arrow its
upgrade counts, since everybody has the tower.

| | Wind | Ice | Fire |
| --- | --- | --- | --- |
| **Arrow** | **blijde** (2): far and heavy, not near | IJzel (2): every shot bursts and chills | **donderbus** (2): short and wide |
| **Wind** | | **weerlicht** (3): lightning that jumps | **vlieger** (2): a plane you fly yourself |
| **Ice** | | | Stoomgilde (2): a tower fed from afar works faster for 6 s |

- *keuze* `zwaar`: the blijde and the donderbus are rivals.
- *keuze* `leer`, the doctrine (2): how the towers eat. Each asks for two of the
  three fusions of one spirit. Wind: Dubbele binding (twice the load). Ice: De Oude
  Eed (an empty tower works on at half speed). Fire: Razernij (faster, eats more).
- The crown, Het Grote Verbond (3), asks for any three fusions: fire, frost and
  lightning on everybody's balls, and stronger towers.

**Aanvoer**: kolfmolen (given)
- *keuze* `molen`: Drijfmolen (flat and hard, through the enemy) / Boogmolen (high and far)
- **aardmansgat**: a bound aardman who digs a vein twice as fast
- **voorraadschuur** (keeps balls and hands them out) and Groot rantsoen (half a load more from each ball)
- Trekvaart (2), after either: mills strike twice as fast

**Wegen**: vlonder, trap, ladder (given)
- **tokkelbaan**, **springplank** and **glijbanen**, each with its upgrade
- Waaghalzen (2), after two of those upgrades: everybody jumps once more in the air, and building pieces are cheaper

**What a run gives.** One point for each nest and wave, and what the level starts
with (`start_team_points`, which counts in that level and is not added up).

| | Starts with | Earned there | Had at the end |
| --- | --- | --- | --- |
| De Duinen van Kinhem | 1 | 3 nests, the heart | 5 |
| Stroe | 2 + 4 = 6 | 6 waves | 12 |
| Wiron | 2 + 10 = 12 | 8 waves, of which the last ends the run | 19 to spend |

Everything that can be had together costs 37. A first fusion costs 4 with what
leads to it (weerlicht 5), so a team that goes straight for it has it once the
third nest falls, and one that looks around first has it early in Stroe. The first
doctrine costs 9 with all that leads to it, the crown 12, both 14: the middle of
Stroe, the beginning of Wiron, its third wave.

## The web (the player's tree)

`groeiweb.tres`, written by `maak_web.slarp`. Five places to start, in a ring:

| Start | id | For | Coat | Keystones at the edge |
| --- | --- | --- | --- | --- |
| Mepper | `mepper` | Damage with the ball | red | Kettingslag, Drieling, Stoommoker |
| Bezweerder | `bezweerder` | Spirits on the ball: fire, frost, lightning | purple | Wilde Jacht, Zielbinder, Drie Heren |
| Hardrijder | `hardrijder` | Going places | teal | Balrijder, Luchtsprong, Zevenmijls |
| Bouwkundige | `bouwkundige` | Towers | blue | Noodrantsoen, Meesterstuk, Vestingbouwer |
| Foerier | `foerier` | Feeding, helping | ochre | Kanonnenvoer, Vangnet, Rondje van de Zaak |

Most nodes are a number. A `groot` node is a strong number. A `meester` node
(a keystone) changes a rule and lies on the outer ring, 10 to 12 points from
its start. The web is five rings with links between them, not five spikes:
there are no dead ends, every way out crosses somebody else's, and from one
keystone the next is at most 5 points along the edge. Going deep comes first,
going wide is what a long campaign is for. Every node shows on the doll of
whoever takes it. `modules/aanwas/maak_web.slarp` lays it out.

### De Hoge Boog (a section of the web)

Its first node, **Uittreding**, lies five points from the Mepper's start. From
then on the mind of who strikes a Boogslag leaves the body at the top of the
ball's curve, when that is 6 m or more above where the ball lay. It hangs there for
3.6 s and looks down on the map. The left button, held, throws eight small bolts
that burst where they land; the right button goes home at once. The body kneels
meanwhile, and a friend or a spirit can push it about: a daze calls the mind back.

- Only the first bolt starts the rest of 12 s. A look around is free.
- The rest of the section makes it longer, faster, harder or sooner rested. Its
  keystone, **Oog van de Storm**, gives six bolts more, half as long again and a
  stroke that recovers sooner.

Numbers: `modules/uittreding/uittreding.tscn`. What a bolt is worth: the stroke
`schicht` in `modules/slag/slag.tscn`.

## Getting about

Everyone, from the first minute: running, bunnyhopping, air strafing, surfing
on slopes, the blast jump, ladders, ropes, launchers, and the
**polsstok** (E): plant the pole and vault. A slow player gets over a wall
with it. A fast one turns speed into height, and a blast at the top into both.
**Meeslag**: strike a friend who crouches and off they go.

**Friendly fire** (`modules/stoot`): whatever flies against a kolver pushes them,
and hurts nobody. A ball gives and takes as two bodies that bump, by their masses:
an iron ball throws you further than a clay one, and goes off another way itself.
What is low lifts you, what grazes turns you aside, and who runs along hardly
feels it. The impact of a Boogslag, also your own, pushes away from its middle; so
do a stone of the blijde and a gust of the windmolen. A push costs your footing
for a moment, so you slide on. It is a nuisance on a narrow deck and a way across
a ditch for who asks a friend nicely. Your own ball passes you for the first
0.45 s, a rolling one below 7 m/s does nothing.

**The Vlieger** (a tower, wind and fire together): a plane on a sling. Strike a
ball of turf into its firebox and your mind flies along. The mouse steers, diving
gains speed, the left button fires 26 pellets of hail, and what it runs into it
bursts on: 170 damage around it at cruising speed, more out of a dive, less when
it crawls. It has fuel for 14 s; then the nose drops, so spend it on somebody. The
right button bursts it where it is. The border of a level does not stop it, but
170 m from its sling the fuel is out. The sling winds back in 22 s. A ball that a
mill passed on launches nothing: it takes a player.

Nobody dies. An enemy that gets hold of a kolver throws them and leaves them
**dazed** for a moment: no stroke, no building.

## The levels

| | De Duinen van Kinhem | Stroe | Wiron |
| --- | --- | --- | --- |
| Length | 10 to 13 min | 12 to 15 min | 16 to 20 min |
| Task | Attack: three nests, then the camp's heart | Defend: six waves, from more sides each time | Defend: seven waves off ships, then the Schipper |
| To keep (`Have`) | 20 vaten on the korps's wagon | 25 dorpelingen in the church | 40 lichten of the town |
| Hour | A bright morning by the sea | Night with fog | Deep night, storm over sea |
| Track | `dwaallicht` | `windeken` | `springtij` |
| Director | `bestorming` | `golven` | `golven` |

**The first level teaches.** Nobody reads a manual, so the dunes are the
manual, and it never says so. The korps holds a meeting out there, and the
**agenda** (`modules/agenda`) lists what is to be done, in the dry voice of the
notulist: skittles that turn out to be sleeping nekkers, a tower that is empty
until somebody strikes a ball into it, a nest that sleeps until you knock. Each
point is something the match needs at that moment, done with the match's own
things. A team that is ahead gets its point at once, a point that no longer
matters drops off by itself, and N passes over one (held: closes the meeting).
Only one nest is awake at the start (`awake_at_start`); each one that breaks
wakes the next. Later levels have no agenda.

**Attack** (`modules/bestorming`): each road runs from a nest to the wagon.
A living nest sends files down its road, on its own clock. Break the nest and
the road falls silent. Towers built forward keep pressure on the next one.
When all three are gone the heart opens and everything that is left comes at
once.

## Contracts

The header of each module is the full contract. This is what is new.

### Level pieces (`bouwdoos/`)

| Piece | Group | What the modules read |
| --- | --- | --- |
| `Have` | `have` | `lives`, `one`, `many`, `icon`, `show_left(n)`, `item_position(i)` |
| `Ader` | `ader` | `stof`, `every_seconds`, `ready_max`, `spread` |
| `Nestplek` | `nestplek` | `lane`, `kind`, `distance`, `hp_scale`, `heart` |
| `Slaper` | `slaper` | `lane`, `distance`, `kind`, `rows`, `spots()`: spirits asleep on a road, like skittles |
| `Agendaplek` | `agendaplek` | `id`, `covers(point)`: a place the agenda speaks of |
| `Kaarttafel` | `kaarttafel` | `covers(point)`: the map screen opens there |
| `Kiempunt` | `kiempunt` | a checkpoint of the tower race: `order`, `route`, `radius`, `height` |

### Services

| Service | Module | New |
| --- | --- | --- |
| `waves` | golven or bestorming | `lives()`, `lives_max()`, `lives_words()` -> {one, many, icon}, `kind()` -> `&"verdediging"` or `&"bestorming"`, `targets()` -> [{label, id, hp, hp_max, pos, down, heart, open, asleep}] |
| `towers` | torens | `feed(id, stof, shots, by, metres)` (host) -> taken, `hungry()`, `sleep(id, seconds)` (host), `info()` adds `stof`, `load`, `load_max`, `asleep` |
| `supply` | aanvoer | `stoffen()` -> [{id, label, colour, icon}], `veins()`, `stof_of(ball)` |
| `balls` | ballen | `ball_kind(id)` |
| `mobs` | geesten | `ward(id, factor, seconds)` (host): towers do this much of their damage, `burn(id, dps, seconds, by)` (host), `kind_of(id)` |
| `campaign` | veldtocht | `run()` -> {active, chapter, of, difficulty}, `difficulties()`, `request_difficulty(id)`, `request_run()` |
| `agenda` | agenda | `now()` -> {id, title, story, how, keys, number, of, have, count, place}, `request_skip()`, `request_close()` |
| `stroke` | slag | `foot_ball()` -> {ball, kind, pos}: the ball on the ground the next stroke plays |
| `arts` | kunsten | `vault()`, `state()` -> {pole_left, riding} |
| `ascent` | uittreding | `state()` -> {taught, away, left, total, kind}, `throw_bolt(dir)` |
| `planes` | vlieger | `state()` -> {pos, yaw, pitch, speed, fuel, shots}, `wait(tower)`, `sling(tower)` -> {fuel, left, total}, `steer(yaw, pitch)`, `shoot()` |
| `kolvers` | kolvers | `send_mind(mind)`, `call_mind_back(mind)`, `mind_away()`, `mind_board()`: see "A mind that leaves" in [maken.md](maken.md) |

### Bus

| Event | Data |
| --- | --- |
| `waves.lost` | {left, max, lost, pos} |
| `nest.broken` | {label, pos, left, heart} |
| `supply.ball` | {ball, stof, pos}: a vein put one out |
| `tower.fed` | {id, stof, by, shots, metres, call}; call `raak`, `verre`, `kanjer` |
| `tower.hungry`, `tower.slept` | {id, kind, pos}, {id, kind, pos, seconds} |
| `agenda.point`, `agenda.changed` | {id, title, closing, number, of, passed}, {} |
| `relay.struck` | {id, ball, from, to} |
| `kolver.dazed` | {peer, seconds, by}: no stroke and no building meanwhile |
| `arts.vault`, `arts.ride`, `arts.launched` | {peer, pos} |
| `mind.left`, `mind.back` | {peer, what, pos}; what `uittreding` or `vlieger` |
| `plane.launched`, `plane.crashed` | {peer, tower, pos}, {peer, tower, pos, seconds} |
| `plane.out`, `plane.ready` | {tower}, {tower, pos}: a sling is empty, or wound back |
| `kolver.pushed` | {peer, by, source, speed, pos, push}; source `bal`, `inslag` or `toren.<kind>` |
| `tower.shoved` | {kind, pos, radius, speed}: a tower's burst or gust, for who stands there |
| `race.checkpoint`, `race.finished` | {peer, order, of, seconds}, {peer, seconds, best} |

### Bonuses (`mods` keys)

Every one is a fraction or a count and 0 without a node. Existing keys stay.

| Key | Read by | Means |
| --- | --- | --- |
| `bal.vuur` | geesten | burns for this share of the hit, over 4 s |
| `bal.vorst` | geesten | slows by this share for 2.5 s |
| `bal.barn` | geesten | jumps to this many others within 6 m, half the damage each time |
| `slag.ketting` | geesten | after a kill the ball turns to the next spirit within 14 m, this many times |
| `slag.jacht` | geesten | a kill by this player bursts, for this share of the victim's health, within 3.5 m |
| `boog.uittreding` | uittreding | 1: the mind leaves at the top of a Boogslag |
| `boog.schichten` | uittreding | this many bolts more |
| `boog.knal` | uittreding | bolts burst this much harder |
| `boog.tempo` | uittreding | bolts follow each other this much faster |
| `boog.zweven` | uittreding | the mind stays this much longer |
| `boog.rust` | uittreding | the mind is rested this much sooner |
| `slag.drieling` | slag | this many extra balls beside a teed one, each at 60% |
| `ziel.voer` | aanvoer | every kill by this player puts this many shots in the nearest hungry tower |
| `loop.luchtsprong` | kolvers | jumps in the air |
| `loop.polsstok` | kunsten | a stronger vault, a shorter wait |
| `kunst.balrijden` | kunsten | 1: a Drijfslag while you crouch takes you along |
| `kunst.meeslag` | kunsten | a harder meeslag |
| `voer.waarde` | aanvoer | more shots from a ball this player struck |
| `voer.ver` | aanvoer | distances count this much longer |
| `voer.delen` | aanvoer | this share also goes to towers within 8 m of the one fed |
| `voer.gloei` | aanvoer, torens | after a verre raak or kanjer the tower works 50% faster for this many seconds |
| `voer.rondje` | aanvoer | feeding makes kolvers within 12 m of the tower this much faster for 6 s |
| `toren.vang` | torens | more reach to catch a ball |
| `toren.lading` | torens | a bigger load |
| `toren.nood` | torens | an empty tower still works at this share of its speed |
| `toren.meesterstuk` | torens | the tower this player built last does this much more damage |
| `molen.tempo`, `molen.bereik` | aanvoer | relay mills: faster, further |
| `molen.drijf`, `molen.boog` | aanvoer | 1: the team chose that stroke for its mills |
