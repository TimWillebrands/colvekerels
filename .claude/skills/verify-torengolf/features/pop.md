# The doll that takes shape

Every kolver is a wooden doll with its player's hat on. A new player's doll is
a blank: bare wood, no face, only the tool of its class in its hand. A level
gained changes nothing; every node taken on the growth web does. How many
nodes shapes it: eyes, a nose and skin at the first, a mouth, brows and the
class's coat at 2, trousers and shoes at 3, ears and hair at 4, collar and
buttons at 6, a moustache (some faces) at 8, and at 9 its build is wholly its
own: no two faces give the same doll. Which nodes dresses it: every big node
has a trimming of its own (Stoommoker a boiler on the back, Kanonskogel a
bandolier, Volle zwaai epaulettes, Elfstedenbenen skates and a medal,
Kermisvlucht wings, Wadloper mud boots, Meesterhand a chain of office,
Koopmansgeest a purse, Lange arm a surveyor's rod), small ones give an apron,
a belt, a scarf or a plan roll, or thicker arms and leaner legs. In play the
player sees their doll from behind; the hat rack (K) turns it round and lights
its face.

## Sub-features

- `doll-blank`: a new player's doll is bare wood without a face, with hat and tool.
- `doll-level`: a level gained and not spent leaves the doll alone.
- `doll-grow`: a node taken brings what that number of nodes holds, popping in.
- `doll-dress`: which nodes were taken decides trimmings and limbs.
- `doll-back`: another class gives the points back and makes it a blank again.
- `doll-face`: "Ander gezicht" in the hat rack makes it another doll in the same dress and hat.
- `doll-icon`: the class's picture on the HUD and in the book is a doll with its whole arm taken.

## How to get to it (user POV)

- Play brings experience, a level brings a point, and the book (Tab, at the guild table when the
  level has one) spends it: click a glowing node.
- Press `K` to see the doll from the front.

## Driving it with drive.slarp

Preconditions:

- A ruleset with the aanwas and hoeden modules (every one but speelgoed).

Proven scenarios: `scenarios/pop_groeit.txt` (real strokes, to level 2: the doll stays a blank)
and `scenarios/pop_gekleed.txt` (a stand-in gives the experience of level 15; the nodes are
taken in the book with real clicks).

- **Blank.** In proefbaan `click left`, `tap K`, `wait 1.2`, `shot 01_blanco`: bare wood, no face,
  the first hat on. `level` is 1.
- **A level alone.** `walkto 0 -6`, `face 0 -30`, `tap R`, then six times `mouse left down`,
  `until stroke_charge >= 0.3 5`, `mouse left up`, `wait 1.5`, `until stroke_cooldown == 0 6`.
  `until level >= 2 20`: `doll_taken` stays 0, `doll_parts` stays as it was, and
  `02_niveau_zonder_knoop` shows the same blank.
- **Dress.** `drive.slarp pop_gekleed`: at level 15 a blank; `tap TAB`, `point web vaste_hand`,
  `click left` and `doll_taken` is 1; on along the web to Stoommoker and `doll_parts` has `Ketel`.
  `03_ketel_achter` shows it in play, `04_rek` from the front.
- **Another face.** `point control AnderGezicht`, `click left`: `face` changes and the doll has
  another head and the same dress.

## Gotchas

- Real play is slow to level: about five Boogslagen for level 2, sixteen for level 3. For a doll
  further along use the stand-in `groei_nep.gd` (`# args: --with=groei:... --groei-niveau=N`) and
  say so: the experience is not earned then. It takes no nodes: click those in the book.
- `point web ID` needs the node on the page: near the middle of the web it is, further out drag or
  zoom first (`wheel down`).
- From behind a doll shows no face; only the hat rack shows it. Its strip covers the doll below the
  chest.
- The numbers above are those of `modules/kolvers/figuren/pop.tscn` (`appears_at`, `painted_at`,
  `own_shape_at`), the dress is `shows` on the nodes of `modules/aanwas/groeiweb.tres`.
  `tests/alles.slarp pop` checks a doll against both; `figuren/pop_proef.tscn` shows every class with
  each big node.
- Which hat and face other players' dolls show is checked over the network by
  `tests/alles.slarp hoeden_net hoeden_reis_net`, not by a solo run.
