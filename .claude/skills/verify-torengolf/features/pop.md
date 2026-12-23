# The doll that takes shape

Every kolver is a wooden doll with its player's hat on. A new player's doll is
a blank: bare wood, no face, only the tool of its class in its hand. With each
level it takes shape: eyes, a nose and skin at level 2, a mouth, brows and the
class's coat at 3, trousers and shoes at 4, ears and hair at 5, and on through
collar, buttons, moustache and belt to epaulettes at 12 and a medal at 15.
From level 1 to 10 its build goes from the blank everybody starts as to its
own: no two faces give the same doll. In play the player sees their doll from
behind; the hat rack (K) turns it round and lights its face.

## Sub-features

- `doll-blank`: a new player's doll is bare wood without a face, with hat and tool.
- `doll-grow`: a level gained in play brings what that level holds, popping in.
- `doll-dress`: a doll far along wears the class's coat and kit, hair and trimmings.
- `doll-face`: "Ander gezicht" in the hat rack makes it another doll in the same coat and hat.
- `doll-icon`: the class's picture on the HUD and in the book is a doll in full dress.

## How to get to it (user POV)

- Play: every stroke that hurts a spirit, every tower and piece built, every coin picked up and
  every wave beaten brings experience; the bar at the top right says the level.
- Press `K` to see the doll from the front.

## Driving it with drive.sh

Preconditions:

- A ruleset with the aanwas and hoeden modules (kaasmarkt, warande and proefbaan).

Proven scenarios: `scenarios/pop_groeit.txt` (real strokes, to level 2) and
`scenarios/pop_gekleed.txt` (a stand-in gives the experience of level 15).

- **Blank.** In proefbaan `click left`, `tap K`, `wait 1.2`, `shot 01_blanco`: bare wood, no face,
  the first hat on. `level` is 1.
- **Grow.** `walkto 0 -6`, `face 0 -30`, `tap R`, then six times `mouse left down`,
  `until stroke_charge >= 0.3 5`, `mouse left up`, `wait 1.5`, `until stroke_cooldown == 0 6`:
  each Boogslag among the kaasdieven does about 75 damage. `until level >= 2 20`, `tap K`,
  `shot 02_gegroeid`: eyes and a nose, the head has its skin.
- **Dressed.** `drive.sh pop_gekleed`: `01_van_achter` shows the Mepper's red coat in play and the
  doll on the class panel, `02_rek` its face, collar, epaulettes and apron in the hat rack.
- **Another face.** `point control AnderGezicht`, `click left`: `face` changes and `03_ander_gezicht`
  shows another head on the same coat.

## Gotchas

- Real play is slow to level: about five Boogslagen for level 2, sixteen for level 3. For a doll
  further along use the stand-in `groei_nep.gd` (`# args: --with=groei:... --groei-niveau=N`) and
  say so: the experience is not earned then, only the doll is real.
- From behind a doll shows no face; only the hat rack shows it. Its strip covers the doll below the
  chest.
- The levels above are those of `modules/kolvers/figuren/pop.tscn` and the class scenes
  (`appears_at`, `kit`, `painted_at`, `own_shape_level`). `tests/alles.sh pop` checks a doll
  against them at every step; `figuren/pop_proef.tscn` shows every class at every level.
- Which hat and face other players' dolls show is checked over the network by
  `tests/alles.sh hoeden_net hoeden_reis_net`, not by a solo run.
