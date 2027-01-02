# Build decks and other pieces

The player picks a piece from the build wheel (hold Q, steer, let go or press
its number; see bouwwiel.md):
a see-through ghost of it glides to
where it would go, green with "Vlonder · 5 duiten" where it may stand, red with
the reason where not, and a small light shows the socket it would join. In
oefenspel the ground outside the market square is a bog, so a way out starts at
the square's edge: in build mode soft yellow rings mark the free spots just
inside it, and a deck aimed at a ring stands there, its outer edge on the
square's edge. Looking past a deck's far edge (over the brook, a bank or the
bog) lays the next deck flush against it, level; aimed at a deck's middle it
stacks one higher; aimed at a tower's side or a house's front door it lies
flush against it; on open ground it lands on a 2 m grid. Left mouse places
it, spends its cost and stays in build mode; right mouse leaves. X removes the
piece in the crosshair for half of what was paid. A kolver can walk from deck
to deck and jump onto a stacked one, walk up stairs (Trap) one level at a
time, and climb a ladder hung from an edge.

## Sub-features

- `piece-select`: the build wheel's groups hold the pieces: Basis (1 Vlonder), Glijbanen
  (1 Glijbaan, 2 Afdaling, 3 Bocht, 4 Aanloop) and Navigatie (1 Tokkelbaan, 2 Springplank, 3 Trap,
  4 Ladder). With the build wheel on a group its number keys take them; right mouse or a
  short tap of Q leaves.
- `piece-grid`: on open ground the ghost lands on the 2 m grid, turned from where the player faces;
  R turns it a quarter.
- `piece-fine-turn`: on open ground (no socket in reach, so one way to fit) the mouse wheel turns the
  ghost by the kind's `turn_step`, both ways, on top of R's quarter turns: 15 degrees a notch for
  the four glijbaan kinds, a quarter turn for the others. The ghost's label adds "muiswiel:
  15° draaien" (or 90°). At a socket the mouse wheel picks the way it fits instead, and the fine notches are
  kept for the next time the ghost is on open ground. A glijbaan joined to the end of a turned one
  carries the line on at that angle.
- `piece-edge`: looking out past a free edge of a deck, from anywhere on the deck and anywhere
  along the edge, lays the next deck flush against it, level, whatever the look lands on beyond
  (water, a sunken bank, the bog, a deck lower down, or nothing but sky). On a stack it joins the top deck's edge.
- `piece-pull`: a glijbaan kind aimed at open ground joins a free end (a ridge, a raised deck's edge)
  when one of its own ends, as it would stand on the grid, comes within `pull` (1.5 m) of it and faces
  it within `pull_angle` (45 degrees). R turns it across the line and so off the end; the wheel offers
  its other end. Proven by `scenarios/glijbaan_trekt_aan.txt` on the proefbaan, whose line ends off
  the grid.
- `piece-out-of-square`: in build mode yellow rings mark the free spots along the square's edges
  (not where a lamp, barrel or the road is in the way); a deck aimed at one stands on the square
  with its outer edge on the edge. From there the row goes over the brook to the meadow.
- `piece-tower-side`: every tower offers an edge on each side of its `Vorm` at deck height. A deck
  aimed low at a tower's side lies flush against it (the yellow ball sits on the tower's side);
  in build mode the tower's free sides show as yellow bars at deck height, like the rings. A deck
  against a tower can be removed with X; selling the tower frees the deck's edge. `world_joins`
  in a snapshot counts sockets off pieces (tower sides, square spots, doors) with a piece on them.
- `piece-tower-top`: every tower but the slingerbok offers four more edges at its top, at 1.5, 2.5,
  3.5 or 4.5 m: the height of a deck on so many decks. Which of the two a look takes, foot or top,
  is the one that it passes nearest. So decks go from tower to tower, and stairs come out there.
- `piece-stretch`: a vlonder placed between two things that almost fit is made to measure to join
  both: up to 1.75 m shorter (a plank a quarter metre long) or as much longer, its far end up to
  1.75 m aside and half a metre up or down, and turned up to 45 degrees: cut off askew, flush against
  a tower however that stands. So it closes any gap from 0.25 to 3.75 m. The ghost bends to reach,
  its label adds "op maat gemaakt", and both sockets it joins light up. The deck is cut to measure,
  not pulled: across its planks it has fewer or more of them, each still a quarter metre wide (2.4
  planks in a gap of 0.6 m); along them they are sawn off, or go on with the same planks after 2 m.
  Its posts stay 0.15 m thick, and a deck under 0.36 m stands on one row of them.
  `structure_stretched` in a snapshot counts stretched pieces, and a ladder longer or shorter than a
  metre is one too; `structure_spans` has each with its length and where its far end is. The host
  refuses a stretch beyond the limits: "Zo ver rekt het niet".
- `piece-posts`: the posts of a deck go on down to the ground, or to what is under it, at most 14 m;
  not over a road. Looks only. They change when the piece under them goes.
- `piece-door`: three houses (`huis_klein`, `huis_scheef`, `huis_trapgevel`) offer an
  edge at the front door: a deck aimed at the door lies flush in front of it. In oefenspel 20 of 29
  doors are free; the rest are blocked by a neighbour, barrels, a cart or the level's edge.
- `bog-hint`: standing in the bog (not building), the line under the crosshair reads
  "Je zakt weg in het veen · leg vlonders (Q) om erover te lopen", with the build wheel's key, or
  without a key while a deck is in hand.
- `piece-stack`: aimed at a deck's middle the next deck stands 1 m higher; R turns it.
- `piece-variant`: the mouse wheel tries the other ways a piece fits.
- `piece-ramp`: Glijbaan is a ridge 2.5 m up with two steep faces down to the ground, 4 m wide,
  made 8 m long. Its sockets sit at the two ends of the ridge: on the edge of a stack three high
  (top 2.5 m) it lies flush against it on the ground, and on the end of another glijbaan it
  continues the line on flat ground. Both ends are the same, so there is one way it fits.
- `piece-draw`: a Glijbaan is drawn with two clicks. The first sets where it begins: the ghost shows
  its shortest self (2 m) there, labelled "Glijbaan / klik waar hij begint", and the hand panel says
  "begin". The second sets where it ends: the ghost follows the aim, its length in steps of half a
  metre from 2 to 16 m, level with its beginning, and its label reads "Glijbaan · 10,5 m · 26 duiten
  / klik waar hij eindigt · muiswiel: hoger of lager" (20 duiten for 8 m, by its length; the hand
  panel shows the same price, "eind", "hoger of lager" and "terug"). The mouse wheel moves the far
  end up or down half a metre a notch, at most 4 m, no steeper than 30 degrees and never lower
  than standing on the ground. Right mouse steps back to the first click. Under the click that sets
  its beginning the ghost stays as it was: it turns or grows only once the aim is 2 m away.
  Snapshot: `ghost_step` (1 or 2), `ghost_ok`, `ghost_reason`, `ghost_cost`, `ghost_length`,
  `ghost_joins`, `ghost_turn`, `ghost_end`, and `structure_spans` (`glijbaan:10.5>19.0,2.5,15.0`:
  its length and where its far end is). Proven by `scenarios/glijbaan_trekken.txt`.
- `piece-draw-bend`: a glijbaan that begins on an edge or an end stays flush against it. Aimed
  aside it heads off, in steps of 3.75 degrees up to 7.5, and its far face is turned twice as far
  (`ghost_turn` 15), so the next one, begun on that face, carries on along the bend: a line of them
  curves, kinking at most 15 degrees at a joint, like the bocht. The joints are closed on both
  sides: its planks are sawn askew at the far end. Proven by `scenarios/glijbaan_bouwen.txt`, which
  also rides the bent line to its end.
- `piece-draw-join`: by a free end or edge (under the aim seen from above, or passed by the look)
  the far end joins it: the label adds "· sluit aan", both sockets light up and `ghost_joins`
  counts them. A glijbaan that began on an edge leans up to 20 degrees to get there and turns its
  far face to lie flush; one that began on the ground turns whole to lie flush and leans. Of edges
  above each other (a stack) it takes the one level with it, or the one the wheel is nearest. An
  edge so low that it would stand in the ground there is passed over.
- `piece-draw-ground`: on open ground it begins on the 2 m grid, heading where the player looks
  in steps of 15 degrees, and the second click turns it about its beginning to where it is aimed.
- `piece-draw-low`: on the edge of a stack under three high its ghost is red: "Te laag: een glijbaan
  is 2,5 m hoog", and the click is refused. When the look only passes such an edge on its way to
  ground more than 1.5 m beyond it (out over a single deck), it begins on that ground instead.
  Both proven by `scenarios/glijbaan_grond.txt`.
- `piece-drop`: Afdaling (glijbanen, 25) is a glijbaan whose ridge drops 2 m over its 8 m: from
  4.5 m to 2.5 m, the faces as steep, its end faces upright. Joined by its low end to a ridge it
  rises away from it (a ramp to fly off) and stands on the ground with its high end on stilts;
  the mouse wheel turns it so it drops, which on a ridge on the ground is refused ("Daar staat iets in
  de weg": it would sink 2 m into the ground). Hung by its high end from a raised ridge (an aanloop
  on a stack five high) it brings the line down to the ground. A glijbaan on its high end stands
  2 m up.
- `piece-bend`: Bocht (glijbanen, 20) bends the line 45 degrees in three straight parts of 15
  degrees, along an arc 8 m around a point 8 m to one side. Joined by one end it bends one way,
  by the other the other way (the mouse wheel flips). The face on the inside of the bend is the one to
  surf: it leans into the turn.
- `piece-run-up`: Aanloop (glijbanen, 15) takes a kolver from a deck onto a ridge: a flat top 2 m
  wide at the deck end (2.5 m up, level with the top of a stack three high) that narrows over 4 m
  to a ridge point, so a kolver running along it runs out onto a face. Aimed at a deck's edge its
  wide end joins (the mouse wheel offers the narrow end there too); its point takes a glijbaan.
- `piece-over-road`: a piece may cross a road when every solid part of it over the road is at least
  `road_clearance` (3 m) above it: a deck level with the fourth of a stack, top 3.5 m. On the road the
  ghost says "Niet op de weg", from one level up "Te laag boven de weg". A glijbaan's feet hang 2.5 m
  under its ridge, so beside the road it may join the bridge, over the road it is too low there.
- `piece-refuse`: red ghost with a reason: "Niet op de weg", "Te laag boven de weg", "Hier mag niet gebouwd worden" (only
  in a no-build circle with `forbids_pieces` on; oefenspel has none), "Daar staat iets in de weg",
  "Er staat iemand in de weg", "Je staat er zelf op: stap opzij", "Te ver weg", "Te weinig duiten",
  "Nog op slot". Off a socket, with rings in sight, the reason adds "· richt op een gele ring".
- `piece-zipline`: Tokkelbaan takes two clicks, one per pole; the rope shows between them; "Te
  kort", "Te lang", "Lijn geblokkeerd"; right mouse after the first pole steps back to it.
- `piece-remove`: X on a piece removes it and refunds half; "Er staat iets op" when a piece or a
  tower stands on it. On a deck against a tower only the deck's label shows, and X takes the deck.
- `tower-joins-deck`: the other way round, see `toren-bouwen.md`.
- `piece-walk`: decks carry a kolver; it walks onto one from the square and wades back onto one out
  of the bog without a jump (its top is 0.5 m up).
- `piece-ride`: jumping under a zipline's rope (from a deck; the bog allows no jump) catches it; the
  rider hangs 2.5 m below it, the left hand on a grip under a wheel that runs on the rope, which
  their weight pulls tight. They keep all of their incoming speed, also from aside, push off from
  standing still to where they look, slide downhill and fly on past the far pole; Space hops off with
  all speed ahead (and aside with A/D), Ctrl lets go; the hint line says "Spring om de kabel te
  grijpen" under a rope and the keys while riding. With "tokkel.haak" W/S drive along it.
- `piece-launch`: walking or running into a launcher throws the kolver about 6 m up; under a rope it
  catches the rope on the way up. The board squashes and springs back; a dust puff and a boing.
- `piece-stairs`: Trap (6 duiten) is 2 x 2 m and rises one deck level, from 0.5 m at its low end to
  1.5 m at its high end. Aimed at a deck's edge it joins with its low end and rises away from the
  deck; the mouse wheel's next way turns it to go down from the edge. Aimed at its high end the next trap
  continues the staircase, and a deck joins there one level up. A kolver walks up and down it
  without a jump and without leaving the ground.
- `piece-ladder`: Ladder (4 duiten a metre), 1 m wide, hangs from the edge of a deck, the top of a
  tower or the foot of another ladder, and reaches down to what is under that by itself: from 0.7 to
  8 m. Look at the edge or at anything under it, such as a tower's side. Its label tells the length
  and the price: "Ladder · 3,5 m · 14 duiten". With nothing to hang from, or nothing under it:
  "Hang hem aan een rand waar genoeg onder is". Walking toward
  it (from the bog too), or pushing at it when you already stand against the deck, takes hold: the line under the crosshair reads "W: omhoog · S: omlaag ·
  Spatie: afspringen · Ctrl: loslaten". W climbs about as fast as a kolver runs, S goes down to the ground, Space lets go with a
  jump to where the player looks, Ctrl drops; gravity does not pull while holding on. The kolver faces the ladder and climbs with hands
  and feet, wherever the camera looks. Ladders one under the other climb as
  one, and at the top W runs on over the edge with the speed of the climb: let go of W to stay on a small deck. Stepping backward (S) off the deck's edge takes hold
  to climb down. X on a ladder removes it.

## How to get to it (user POV)

- In oefenspel, after picking a class, hold `Q`, steer down right to Basis and let go (or tap `Q` once
  and press `1`): Vlonder, 5 coins. Decks may stand
  anywhere on the square; the road refuses them until they cross high above it.
- Out of the square: look at a yellow ring at the west edge, click left, then look past the deck's
  far edge over the brook and click again.
- Look at a piece (outside build mode) and press `X`.

## Driving it with drive.slarp

Riding and launching: `scenarios/tokkelen_en_springen.txt`, which runs with `--bouwsels-unlocked`
from its `# args:` line (the guild unlocks the zipline and the launcher only after a wave; the flag
opens every piece). It takes its pieces from the build wheel with the mouse. It
builds a deck, a zipline from the deck's top 14 to 16 m into the bog and a launcher against the
deck's north edge, runs from the deck into the launcher, rides the rope past the far pole, then
catches the rope again with a jump from a second deck. `riding` in a snapshot is the zipline the
kolver hangs from, or -1.

Preconditions:

- An oefenspel run with 150 coins and a class chosen (`tap 1`).
- Proven scenarios: `scenarios/uitbouwen.txt` (out of the square, over the brook, into the bog and
  back, a tower from the end of the row), `scenarios/vlonder_rekken.txt` (a row toward a turned tower
  off the grid, closed by a stretched deck, walked over), `scenarios/vlonder_in_gat.txt` (a tower put
  down 0.6 m past a row's end, the gap closed by a deck a plank long), `scenarios/vlonder_aan_toren.txt` (a deck flush against a
  tower's side, walked onto), `scenarios/vlonders_bouwen.txt` (row and stack on the
  square) and `scenarios/glijbaan_bouwen.txt` (a stack three high at the square's west edge, a
  staircase up to it, a glijbaan drawn 8 m from its top edge over the brook, a second one from the
  first one's end that heads off 7.5 degrees and a third straight on from that, then the ride:
  `expect ... structure_spots has glijbaan@25.5,0.0,15.0`, `ghost_turn == 15`,
  `structure_spans has glijbaan:7.5>14.1,2.5,16.0`), `scenarios/glijbaan_trekken.txt` (the two
  clicks, the label, the price, the wheel) and `scenarios/glijbaan_grond.txt` (too low on a single
  deck, a beginning on open ground beyond it, a second one whose far end joins the first).
- The newer pieces: `scenarios/trap_en_ladder.txt` (stairs and a ladder, three levels up),
  `scenarios/stok_en_ladder.txt` (on the test range: up three ladders within a second and on, a vault
  with the pole from the side, and with E held in the air over a gap of 8 metres),
  `scenarios/surflijn_bouwen.txt` (all four glijbaan kinds in one line, ridden to its end) and
  `scenarios/toren_aan_vlonder.txt` (a deck at a front door, a tower against a row of decks).

Stairs and a ladder (`trap_en_ladder.txt`), on the firm square, 30 duiten:

- **Stairs.** `walkto 31.8 14.2`, a Vlonder at `aim 34 0 14`, two steps of `hold Q 0.05` to
  Navigatie, `tap 3` (Trap), `aim 35.6 0.3 14`, `click left`: `trap@36.0,0.0,14.0`, rising east.
- **Level two.** A Vlonder at `aim 37.6 1.3 14`, past the stair's high end: `vlonder@38.0,1.0,14.0`.
  `walkto 34 14`, `walkto 38.3 14` walks up the stair: `kolver_y` 1.5 without a jump.
- **Level three.** From up there, `aim 39.6 1.3 14` lays the next deck level and `aim 40 1.5 14`
  stacks one on it: `vlonder@40.0,2.0,14.0`. Not from the first deck: a look that low crosses the
  level-two deck and stacks there.
- **Ladder.** `hold W 0.8` up against the high deck, `tap 4` in Navigatie (Ladder),
  `aim 39 2.42 14`, `click left`: `ladder@38.9,1.5,14.0`. `click right`, then `down W`: the hint
  line names the climbing keys, and `until kolver_x > 39.3` ends on the third deck, `kolver_y` 2.5.

A surf line (`surflijn_bouwen.txt`), 109 duiten, 100 s:

- **Up.** Four Trappen in a row from the ring at (30.5, 15) over the brook, `aim` at each one's
  high end, and a Vlonder on top: 4.5 m up at x 22.5. The line needs that height: the afdaling
  takes 2 m and the last pieces stand on the ground with their ridge at 2.5 m.
- **Aanloop.** In Glijbanen `tap 4`, `aim 20.8 4.3 15`, past the deck's far edge: its flat end lies
  flush with the deck, `glijbaan_aanloop@19.5,2.0,15.0`.
- **Afdaling.** `tap 2`, `aim 16.8 4.2 15`, past the aanloop's point. The ghost rises; `wheel up`
  turns it to drop: `glijbaan_afdaling@13.5,0.0,15.0`.
- **Bocht and glijbaan.** From the ground at (9, 11): `tap 3`, `aim 9.8 1.5 14.2` at the afdaling's low
  end; `wheel up` flips the bend south and a second notch north again. `tap 1`, `aim 4.6 1.75 12.6`
  at the bocht's far end and `click left`: the glijbaan begins there. `aim -1.9 0 6.9`, 8 m on along
  the bend's heading, and `click left` again: `glijbaan@1.0,0.0,9.8`.
- **One line.** From (13, 6) the ridge shows from the side: no gap or step at the joints.
- **The ride.** Line up 0.7 m beside the ridge with two `walkto` along z 14.3 and `face 0 14.3`.
  `down W`, `until kolver_x < 17.3` (past the aanloop's point), `until kolver_ground == ramp`,
  `up W`, `surf A 8`. The kolver flies off the far end at 10 to 12 m/s; it ran onto it at 7.

A tower against decks and a deck at a door (`toren_aan_vlonder.txt`):

- **Door.** `walkto 33.5 4`, a Vlonder at `aim 33 0.6 -0.1`: `world_joins` 1. The stall's awning is in
  the picture from there; from (31.8, 4.8) the deck shows.
- **Row and tower.** Four decks from the ring at (30.5, 5), `walkto 27.5 5`, the pijltoren from the build wheel,
  `tap 1`, `aim 23.5 0.45 5` at the row's free edge: the ghost stands square with the row.
  `click left`, `wait 5`: `towers` 1, `world_joins` 3 (door, ring, tower's side).
- **X at the last deck.** `aim 24.2 0.5 5.6`, `tap X`: `structures` one less, `towers` still 1.

A row closed by a stretched deck (`vlonder_rekken.txt`):

- **Tower off the grid.** `walkto 32.2 7.6`, `face 20 5`, the pijltoren from the build wheel, `aim 20.1 0 5`
  three times, `click left`: the tower stands in the meadow, about 12 degrees turned to face the
  builder. Further out than x 20 at z 5 keeps its corners off the road.
- **The row.** `hold Q 0.05`, `tap 1` (Vlonder), the ring at (30.5, 5) and three decks over the brook
  as in `uitbouwen.txt`: the row ends at x 23.5, 2.4 m short of the tower's side.
- **The stretched deck.** `walkto 27.5 5` (a deck back, so the kolver does not hide the ghost),
  `aim 22.9 0.3 5` twice: the ghost reaches the tower, "op maat gemaakt". `click left`:
  `structure_stretched` 1, `world_joins` 2 (the ring and the tower's side). `walkto 22.2 5` walks over
  it at `kolver_y` 0.5. From the meadow at (24.2, 8), east of the lamp
  post, it shows from the side.

A gap under a metre (`vlonder_in_gat.txt`):

- **Tower past the row.** The row of `uitbouwen.txt` to x 23.5, `walkto 24.9 5` on its last deck, the
  pijltoren from the build wheel, `aim 21.9 0 5.3` twice, `click left`: 1.7 m past the row's edge is
  out of `snap_radius`, so the tower stands apart (`world_joins` stays 1), its side 0.6 m off the
  row's end. Aimed nearer than 1.5 m from the edge's middle it would join the row instead.
- **The plank.** The vlonder from the build wheel, `aim 23.1 0.3 5` twice: a short green ghost between
  the row and the tower, "op maat gemaakt". `click left`: `structure_stretched` 1, `world_joins` 2.
  `click right`, `aim 23.2 0.5 5`: the planks between the row's end and the tower's legs.
- Below 0.25 m the gap stays: the ghost is a whole deck in the tower, "Daar staat iets in de weg".

A deck against a tower (`vlonder_aan_toren.txt`):

- **Tower.** `walkto 33.5 1.6`, `walkto 44.5 1.6`, `walkto 44.5 2.7`, `tap 1`, `aim 48 0 3.5`
  (twice), `click left`, `wait 5`: `towers` 1, `world_joins` 0. The tower turns to face the builder,
  so its sides are a little off the axes.
- **Lit sides.** `walkto 44.5 1.6` (out from under the stall's awning, which the camera hits),
  the vlonder from the build wheel: the tower's free west side shows a yellow bar along its plinth at deck height.
- **Deck.** `aim 48 0.3 2.2` (twice; low on the tower's north side), `click left`: `structures` 1,
  `world_joins` 1, the deck at about (48.6, 0, 1.8).
- **On it.** `click right`, `walkto 45.5 1.0` (round the lamp post), `walkto 48 1.5`: `kolver_y` 0.5;
  `aim 48 0.5 3.2` shows the planks meeting the tower.

A line of three glijbanen that bends, from a stack (`glijbaan_bouwen.txt`), 195 s:

- **Up a staircase.** Columns one, two and three decks high in a row: walk onto the low one,
  `face` the next, `hold W 0.8` into its planks (they stop you 1 m above your feet), then
  `down W`, `tap SPACE`, `wait 0.6`, `up W`. From the top of the low column the middle of a stack
  two high is in view, so the third deck goes on from there.
- **The first.** On the top deck, in Glijbanen `tap 1`, `aim 24 0 15` out past the deck's west
  edge and `click left`: it begins on that edge. `aim 21.4 0 15`, `click left`: 8 m, 20 duiten.
- **The second, bent.** A piece must begin within reach (7 m), so walk to the road west of the
  bridge (22, 10.5). `aim 21.7 2.1 14.6` at the first one's face near its far end, `click left`;
  `aim 14 0 16`, a little south of straight on: `ghost_turn` 15, `ghost_length` 7.5,
  `ghost_end` 14.1,2.5,16.0. `click left`.
- **The third.** From (16, 10.5): `aim 14.3 2.1 15.4`, `click left`, `aim 8.2 0 17.6` (straight on
  along the bend), `click left`: `structure_spans has glijbaan:6.0>8.3,2.5,17.5`.
- **The ride.** Back up the staircase, `walkto 31.2 14.3`, `face 0 14.3`, `down W`,
  `until kolver_ground == ramp`, `up W`, `surf A 8`: the kolver leaves the faces past the third
  one's far end (`kolver_x < 9`, and `kolver_z > 15.2`: it followed the bend).

Glijbanen on open ground (`glijbaan_grond.txt`), 60 s:

- **Too low.** From the road at (15, 11.5) a Vlonder at `aim 13.8 0 13.7`. In Glijbanen `tap 1`,
  `aim 14 0.5 14.6` at its planks by the south edge: `ghost_ok` false, `ghost_reason` "Te laag: een
  glijbaan is 2,5 m hoog"; `click left` builds nothing.
- **On the ground beyond it.** `aim 14.2 0 17.8`: the look passes out over the deck's edge, and the
  ghost stands on the ground at (14, 18), green. `click left`, and `ghost_end` is as before the
  click. `aim 9.9 0 18`, `click left`: `glijbaan:4.0>10.0,2.5,18.0`.
- **Joined.** From (21, 10.5): `aim 20.2 0 16.2`, `click left`, `aim 14.1 0 18` under the first
  one's near end: `ghost_joins` 1, `ghost_length` 6.32, the label ends "· sluit aan".
  Mind the lamp post at (18, 12): a look that crosses it ends on it.

Out of the square (`uitbouwen.txt`):

- **Rings.** `walkto 32.2 7.6`, `face 20 5`, `hold Q 0.05`, `tap 1`, `shot 01_ringen`: yellow rings along the edge.
- **First deck.** `aim 30.5 0 5`, `state gekozen`, `shot 02_ghost_aan_rand`, `click left`: the deck
  stands at (30.5, 0, 5), its west edge on the square's edge at x 29.5.
- **Over the brook.** `walkto 30.5 5` (onto the deck, `kolver_y` 0.5), `face 20 5`, `aim 27.5 0 5`,
  `click left`, `aim 25.5 0 5`, `click left`, `aim 23.5 0 5`, `click left`, `walkto 26.5 5`,
  `aim 21.5 0 5`, `click left`: decks at x 28.5, 26.5, 24.5, 22.5, all at y 0
  (`structure_top_y` 0).
- **Bog and back.** `click right`, `walkto 22.5 5`, `walkto 19.5 5 8` (`kolver_y` below 0.2, the bog
  hint shows), `walkto 22.5 5 8` (`kolver_y` 0.5 again).
- **Tower from the row.** `face 10.5 9.5`, three times `hold Q 0.05` (Basis on round to Torens),
  `tap 1`, `aim 10.5 0 9.5`, `click left`, `wait 5`:
  `towers` 1. The spot is 21 m from the square's edge; tower reach is 14 m.

A bridge over the road (`brug_over_weg.txt`), 112 duiten:

- **Refused.** From a deck at (32, 0, 14) `aim 32 0.4 12.4`: "Niet op de weg". From the third level,
  on (34, 2, 14), `aim 34 2.4 12.4`: "Te laag boven de weg".
- **Up.** Columns one to four decks high at x 38, 36, 34 and 32, z 14, each climbed with a jump.
  Stack the farthest column first: a nearer one, once higher, hides the others.
- **Across.** From (32, 3, 14), `aim 32 3.4 12.4`, `click left` and on: decks at z 12, 10, 8 and 6,
  all at y 3. `kolver_y` stays 3.5 on the way over.
- **Neighbours.** Three Trappen from the far deck's east edge to the ground (`wheel down` turns the
  first one to go down), a Ladder at its north edge, a Glijbaan off the stack's west edge at y 1; the
  same Glijbaan aimed off the bridge's side over the road is refused.
- **Spirits.** `tap G` halfway up: the first ones pass under the bridge about 73 s of game time later,
  after it is done. `until lives < 20` tells that one has gone through.

A row and a stack on the square (`vlonders_bouwen.txt`):

- **Select.** `walkto 31.8 14.2`, `face 44 14`, with the build wheel: `down Q`, `look 118 162`
  (Basis), `up Q`; then `aim 34 0 14`: green ghost on the grid
  cell at (34, 14).
- **A row.** `click left`, `aim 35.6 0.3 14`, `click left`, `aim 37.6 0.3 14`, `click left`:
  `structures` 3, `structure_top_y` 0.
- **A stack.** `aim 36 0.5 14`, `click left`: `structures` 4, `structure_top_y` 1, still in build
  mode.
- **Leave and stand on it.** `click right`, `walkto 34 14`: `kolver_y` 0.5.

## Gotchas

- The order of the kinds in a group, and so their number keys, follows
  `wereld/waarden/bouwsels.slarp`. A new piece in Glijbanen or Navigatie can move the keys of the others.
- The posts under a trap and a glijbaan are looks only and reach 1.5 to 4 m below its foot; those of a
  deck reach the ground, but over a road they are as short. Spirits and kolvers go through all of them.
- Raised pieces float: a glijbaan piece's collision never reaches below its 2.5 m cross-section, so
  one joined 2 m up (on an afdaling's high end, or an aanloop on a stack five high) has nothing
  under it but the model's posts, which have no collision. A kolver can walk under it.
- The aanloop's two ends are both `rand` sockets and it looks the same to the sockets turned
  around, so pieces joined in one spot count as the same only when their collision corners land on
  each other too (`points` in slarp/bouwsels/passen.slarp); otherwise the mouse wheel would offer one of its two ends only.
- Surfing the line (`slarp/partij/glijbanen_test.slarp`): where a level ridge tips into an afdaling a fast
  kolver leaves the face for 4 to 7 ticks and lands back on it. The bocht's joints each cost about
  3 J/kg (0.25 m/s at 12 m/s) and the afdaling-to-bocht joint about 4.5; nothing snags.
- That same joint turns the dive into a climb of about 2.5 m/s up the face. A surfer who does not
  steer down (the strafe key away from the ridge) coasts onto the ridge, 2.5 m up, and stops there.
- The zipline's second pole joins a deck its look passes over, also when you point far beyond it
  ("Te kort"). Stand where the look to the far pole passes beside the first pole's deck.
- Raised pieces are walked under, not around: a `walkto` through the line gets stuck under the low
  end of the afdaling. Give waypoints north of it.

- One `aim` puts the crosshair on its point (older scenarios aim twice; that does no harm). The ghost still goes no further than the 7 m build
  reach: aim at a spot within it, or the piece lands short along the aim. `aim_hit` in a snapshot
  says where the build aim meets the world.
- From a 1.5 m eye the ground just past a deck is out of sight: an aim there lands on the deck's
  near edge. Place a piece beyond a deck from the other side, or from on top of the deck.
- The bog holds a kolver to about 0.5 m/s and allows no jump. Give `walkto` across the meadow
  30 s or more, and jump from a deck.

- Aim with `aim X Y Z`, not with `look`: `walkto` stops up to 0.3 m off, and a ghost on a 2 m
  grid then lands a whole cell elsewhere.
- Aiming at the middle of a deck stacks; within about 0.4 m of its middle the top socket is the
  nearest. From a low camera a look "just past the edge" grazes the deck's top: aim at a point
  0.3 m up and 0.6 m past the edge.
- Placing does not leave build mode (unlike towers). Right mouse or the same key leaves it; until
  then left mouse keeps building and X does nothing.
- The no-build circle (within 10.5 m of (38, 11)) refuses towers only; the road refuses towers at any
  height and pieces below 3 m above it.
- The square's cobbles reach over the brook's bank at its west edge (x 29.5 to 31 at z 1 to 7 and
  13 to 21): the ground under the paint dips up to 1.1 m. That is why the edge spots lie 1 m inside
  the edge (`spot_inset`): a deck flush outside the edge would leave a hidden ditch between it and
  firm ground.
- The bog holds a kolver at about 0.56 m/s and the jump does nothing there; give `walkto` in the
  bog a time limit (`walkto 19.5 5 8`) and short distances.
- The tower spot at (48, 3.5) is in a narrow alley: next to the stall the third-person camera
  can end up under the awning or low behind it, and a shot shows cloth. Stand in the alley
  (z 1.6) before a shot.
- Only the sockets where a deck may stand light up, but an aim within `snap_radius` (1.5 m) of
  any free socket (a tower's side, a house's door) takes that socket, even where the deck is
  blocked there and the grid cell beside it was free: the ghost turns red. Aim further away.
- Tokkelbaan and Springplank show a lock on the build wheel until bought.
- Coin amounts follow the documents (`cost` on each piece, `refund` on `bouwsels`). Compare with
  another snapshot, not fixed numbers.
- A ladder has no solid collision: the ball and the build aim go through it, and only X (which
  looks for areas too) and climbing notice its `Klim` area, 0.6 m deep in front of it and 2 m high.
  You take hold by walking or pushing toward the ladder; walking past it or away from it does
  nothing.
- A ladder hung from the edge of the middle deck of a stack leads under the top deck, where a
  kolver does not fit. Hang ladders from each deck of a stack in one column: they climb as one, to
  the top deck.
- A ladder takes the whole edge it hangs from: no deck joins that edge any more.
