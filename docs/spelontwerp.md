# Game design

What the game wants to be: the evening, the trees, the levels. The rules as they
are now are in [The rules of the game](regels.md), the world is in
[wereld.md](wereld.md), the look in [design.md](design.md). Numbers here are
targets; the ones that count are in the documents of `wereld/`.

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
- An **ooievaarsnest** automates it another way: two storks live on it and carry
  balls in a cloth, from the veins and barns in its ring to the tower there that
  has least. They fly over everything, so a nest needs no clear line and no row,
  and it serves all three stoffen at once. What it cannot do is reach beyond its
  ring. A mill is cheaper and stronger where it has the line. Neither beats a
  player who strikes from far: that is where the multiplier is. Nobody gives a
  stork an order, and it never takes a ball that a kolver stands beside.
- A tower starts with half a load, so a first tower works at once.

Early in a run players feed by hand, in Wiron nobody can: that is what the
mills and the nests are for, and where they stand is the plan of the defence.

**The calm way to play.** Who would rather build than strike must be able to hold a
level of the easy difficulty with towers that are fed by themselves, and be of use to
the others on a harder one. So a tower that is fed is strong, and a defence that
nobody feeds goes quiet. The work of a builder is where things stand.

**Towers are places too.** The top of every tower takes decks, stairs and ladders, a
ladder reaches the ground by itself, and a deck carries a tower. So the defence is
also the way to move through the level: up one tower, over the decks to the next,
and a tower on a deck sees over a house. A deck that nearly reaches something is
cut to measure, whatever angle that stands at: players think of where a path goes,
never of a grid.

## The roster (the team's tree)

`wereld/waarden/gilden.slarp`. The team earns points by beating waves and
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
- **ooievaarsnest** (given), *keuze* `nest`: Kroostrijk (a third stork) / Wijde vlucht (faster, and a wider ring)
- **aardmansgat**: a bound aardman who digs a vein twice as fast
- **voorraadschuur** (keeps balls and hands them out) and Groot rantsoen (half a load more from each ball)
- Trekvaart (2), after either: mills strike twice as fast, and storks fly faster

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

Everything that can be had together costs 38. A first fusion costs 4 with what
leads to it (weerlicht 5), so a team that goes straight for it has it once the
third nest falls, and one that looks around first has it early in Stroe. The first
doctrine costs 9 with all that leads to it, the crown 12, both 14: the middle of
Stroe, the beginning of Wiron, its third wave.

## The web (the player's tree)

`wereld/waarden/groeiweb.slarp`; `tools/maak_web.slarp` lays it out from its tables. It is a wheel with a
start for each of the six classes, all at the same distance from each other. No sector is larger or richer
than another, so every choice at the start is an equal one. The model is the passive tree of Path of Exile.

With the clock, from the top:

| Start | id | For | Coat | Keystones at the edge |
| --- | --- | --- | --- | --- |
| Mepper | `mepper` | Damage with the ball | red | Stoommoker, Drieling, Kettingslag |
| Bezweerder | `bezweerder` | Spirits on the ball: fire, frost, lightning | purple | Oog van de Storm, Drie Heren, Zielbinder |
| Bouwkundige | `bouwkundige` | Towers | blue | Vestingbouwer, Meesterstuk, Noodrantsoen |
| Hardrijder | `hardrijder` | Going places | teal | Balrijder, Luchtsprong, Zevenmijls |
| Ratelaar | `ratelaar` | Many small balls, without aiming | green | Orgeldraaier, Hagelslag, De Zot |
| Foerier | `foerier` | Feeding, helping | ochre | Rondje van de Zaak, Vangnet, Kanonnenvoer |

**Clusters.** A big node never stands alone: it lies in the middle of a few small ones of its own, and those
are the way to it. So the prize is in sight before it is paid for, and no point is spent on a node that leads
nowhere. A `klein` node is a small number, a `groot` one a strong number, and a `meester` (a keystone)
changes a rule, often at a price. A class has three themes, each with a cluster around a groot and, further
out, one around a meester. The first groot costs 4 or 5 points, a meester of one's own 9 to 11.

**Roads.** Small nodes string the clusters together. The inner road runs around the whole web past all
starts. The outer one also goes around, but through the clusters of the middle themes. Along the rim a
smugglers' way leads from the last meester of one class to the first of the next. The meester in the middle
of a class is a pocket with one way in. From any start every node can be reached, and nobody walks through the
start of another class.

**Borders.** The nodes between two classes give something of both, and the themes beside a border are the
ones that suit the neighbour. So who strays finds something to use at once. Going deep comes first, going wide
is what a long campaign is for.

**In the book** the map is ink on paper. Only what is held, and what the pointer is on, has colour. Pointing at
a node far away draws the shortest way to it and says how many points it costs.

### What the web makes of a kolver

Every node shows on the doll of whoever takes it (`shows`), so a friend can read from a distance what
somebody went for.

- **A start dresses.** Nobody begins bare: each class has a plain outfit from the first minute, in faded colours.
  The Mepper has a leather apron and a shoulder guard, the Bezweerder a hooded cape, the Bouwkundige a tool belt
  and drawings, the Hardrijder a number and a scarf, the Ratelaar a net of marbles, the Foerier an apron and a
  tea towel.
- **A big node adds a piece** that no other node gives: epaulettes, a boiler, antlers, a barrel organ. The book
  says which (`outfit`).
- **A small node makes more of what is there.** The colours get stronger, the build goes from ordinary to a
  caricature of itself, a limb gets thicker or leaner, and the piece of its cluster will be larger once it comes.
- **The coat takes its hue from the wheel.** Each class is a colour at its place on the circle. All held nodes pull
  toward their own side, a groot harder than a klein and a meester hardest (the `kleurwiel` in
  `wereld/waarden/figuren.slarp`). A Mepper who goes to the Bezweerder next door turns from red by way of crimson to
  purple. The colours between two classes are mixed by hue and not by paint, so none of them is grey or brown.
- **The kluitklauw joins in.** It carries a small fitting of the class that its owner leans to, which need not be their
  own, and a little of the colour of the coat.

### De Hoge Boog (a theme of the Bezweerder)

It lies on the border with the Mepper, who has the ball for it. Its groot,
**Uittreding**, costs a Bezweerder four points and a Mepper six. From then on the
mind of who strikes a Boogslag leaves the body at the top of the ball's curve, when that is 6 m or more above where the ball lay. It hangs there for
3.6 s and looks down on the map. The left button, held, throws eight small bolts
that burst where they land; the right button goes home at once. The body kneels
meanwhile, and a friend or a spirit can push it about: a daze calls the mind back.

- Only the first bolt starts the rest of 12 s. A look around is free.
- The rest of the theme makes it longer, faster, harder or sooner rested. Its
  keystone, **Oog van de Storm**, gives six bolts more, half as long again and a
  stroke that recovers sooner.

Numbers: the thing `uittreding` of a level, and the stroke `schicht` in
`wereld/waarden/slagen.slarp`.

## The kluitklauw

What makes a kolver a kolver is on the left arm: the **kluitklauw** (*kluit*, a
lump of clay; *klauw*, a claw). Nobody plays without one, whatever their class.
It is a mortar of bog oak on a leather bracer, bound with iron and hemp, with a
rim of bone and the runes ᚲᛚᚢ (k, l, u) cut in it. The oak lay in the bog for a
thousand years. The runes call the clay up from it, and glow while it comes. Folded
beside the mortar sits a pulley with a hook on a line.

It does these things, and all are things in the world, not menus:

- **It makes the balls.** Hold the stroke, and a lump of clay falls out before your
  feet. When it lies you pull back, and you strike it where it lies. So where you
  stand is part of the stroke: on a flat floor the ball waits, on a slope it rolls
  off and leaves askew, and in the air it falls away from under you. Run on and the ball
  rolls along; a tap lays one down for a friend.
- **It needs a while for the next one, and the club does not.** So balls are worth
  laying out: three in a row before the spirits come, and then all three away in one
  breath. The wait is in the making, never in the striking.
- **Its hook takes hold of ropes.** Jump at a tokkelbaan and the hook shoots out,
  grows to its full size and runs along the rope with you under it.
- **It holds the pole.** The polsstok shoots out of the mortar in sleeves that slide
  into one another, stands on the ground with its top in the arm, and slides in again
  when you let go. Hold the key in the air and it sweeps below you for something to
  stand on.
- **It fires the blast.** The arm points, a lump of fire goes out of the mortar, and it
  goes off where it lands: at your feet, that is a jump. The three runes are the three
  charges, and a spent one is dark until it comes back. So you see on a friend's arm
  what they have left.

It is medieval craft with a little magic in it, no machine: oak, iron, bone,
leather and hemp, and amber only in the runes. Anything new that a kolver makes or
throws from the arm belongs to it. The game never explains it in words: the player
sees it work.

Each class has its own fitting on it, made of the same stuff, and it follows the
web ([What the web makes of a kolver](#what-the-web-makes-of-a-kolver)): iron studs for the
Mepper, marbles for the Ratelaar. It never covers the runes. Numbers: the things `slag`, `kunsten` and `knal` of a level; the model
is `Kluitklauw` in `art/kolver_delen`, the hook `art/katrol`, the pole `art/polsstok`.

## Getting about

Everyone, from the first minute: running, bunnyhopping, air strafing, surfing
on slopes, the blast jump, ladders, ropes, launchers, and the
**polsstok** (E): plant the pole and vault. A slow player gets over a wall
with it, and who falls short of a roof plants it on the edge. A fast one turns speed into height, and a blast at the top into both.
**Meeslag**: strike a friend who crouches and off they go.

**Friendly fire** (`stoot`): whatever flies against a kolver pushes them,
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
**agenda** (`agenda`) lists what is to be done, in the dry voice of the
notulist: skittles that turn out to be sleeping nekkers, a tower that is empty
until somebody strikes a ball into it, a nest that sleeps until you knock. Each
point is something the match needs at that moment, done with the match's own
things. A team that is ahead gets its point at once, a point that no longer
matters drops off by itself, and N passes over one (held: closes the meeting).
Only one nest is awake at the start (`awake_at_start`); each one that breaks
wakes the next. Later levels have no agenda.

**Attack** (`bestorming`): each road runs from a nest to the wagon.
A nest that is awake sends files down its road. Once they are met there is a
rest, with a clock that everybody sees: time to build, to choose and to go for
the nest. Break the nest and the road falls silent. Towers built forward keep pressure on the next one.
When all three are gone the heart opens and everything that is left comes at
once.

## Where the parts tell what they do

- What a thing in a level or a module can be told: its kind in `wereld/soorten.slarp`,
  with every key, its default and a line of help. The editor shows the same.
- What a module of a match does for the others: the head of its file in
  `slarp/partij/`.
- What happens, and who hears it: the messages in `slarp/partij/berichten.slarp`.

### Bonuses

What a node of either tree can give: the keys of `mods` on a `webknoop` or a
`gildeknoop`.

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
| `slag.drieling` | slag | this many extra balls beside one fresh from the kluitklauw, each at 60% |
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
