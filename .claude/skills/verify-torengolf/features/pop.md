# The doll that takes shape

Every kolver is a wooden doll with its player's hat on. A new player's doll wears
the plain outfit of its class (the start of the class gives it), in faded colours, and
holds the class's tool. A level gained changes nothing; every node taken on the
growth web does. A small node makes the colours stronger and the build more its own, and
lets what is worn grow. A big node adds a trimming of its own (Stoommoker a boiler on the
back, Volle zwaai epaulettes, Elfstedenbenen skates, Winterkoning antlers and a collar of
icicles). Where the nodes lie on the web turns the colour of the coat, and with enough
of them on another class's side the kluitklauw gets the fitting of that class. In play the
player sees their doll from behind; the hat rack (K) turns it round and lights
its face.

## Sub-features

- `doll-plain`: who has no class yet (the hub, the test range) wears a coat of undyed linen and holds a bare club.
- `doll-start`: a new player's doll wears the outfit of its class, with a face, hat and tool.
- `doll-level`: a level gained and not spent leaves the doll alone.
- `doll-grow`: a small node makes the colours, the build and what is worn stronger.
- `doll-coat`: the coat turns to the colour of the side of the web where the nodes lie.
- `doll-dress`: a big node brings a trimming, popping in.
- `doll-back`: another class gives the points back and puts it in that class's first outfit.
- `doll-face`: "Ander gezicht" in the hat rack makes it another doll in the same dress and hat.
- `doll-icon`: the class's picture on the HUD and in the book is a doll that went to one of its meesters.

## How to get to it (user POV)

- Play brings experience, a level brings a point, and the book (Tab, at the guild table when the
  level has one) spends it: click a glowing node.
- Press `K` to see the doll from the front.

## Driving it with drive.slarp

Preconditions:

- A match with growth and hats (every one of the game).

Proven scenarios: `scenarios/zonder_ambacht.txt` (the plain doll in the korpshuis, and the class that it takes at the
guild table), `scenarios/pop_groeit.txt` (real strokes, to level 2: the doll stays as it was)
and `scenarios/pop_gekleed.txt` (its `# in` line gives the player fourteen points to begin with; the
nodes are taken in the book with real clicks).

- **Begin.** In proefbaan `tap K`, `wait 1.2`, `shot 01_begin`: the Mepper's apron and shoulder
  guard, faded, the first hat on. `level` is 1. Nobody has a class there by themselves: the `# in` line gives it.
- **A level alone.** `walkto 0 -6`, `face 0 -30`, `tap R`, then six times `mouse left down`,
  `until stroke_charge >= 0.3 5`, `mouse left up`, `wait 1.5`, `until stroke_cooldown == 0 6`.
  `until level >= 2 20`: `doll_taken` stays 0, `doll_parts` stays as it was, and
  `02_niveau_zonder_knoop` shows the same doll.
- **Dress.** `drive.slarp pop_gekleed`: fourteen points and the first outfit; `tap TAB`, `point web kolenpad`,
  `click left` and `doll_taken` is 1; on along the web to Stoommoker and `doll_parts` has `Ketel`.
  `06_ketel_achter` shows it in play, `07_rek` from the front.
- **Another face.** `point gezicht`, `click left`: `face` changes and the doll has
  another head and the same dress.

## Gotchas

- Real play is slow to level: about five Boogslagen for level 2, sixteen for level 3. For a doll
  further along give the points in the document, `# in oefen/oefenbaan: (aanwas  start_points 14 ...)`, and
  say so: they are not earned then. It takes no nodes: click those in the book.
- `point web ID` needs the node on the page: near the middle of the web it is, further out drag or
  zoom first (`wheel down`).
- From behind a doll shows no face; only the hat rack shows it. Its strip covers the doll below the
  chest.
- How fast a doll grows is in `wereld/waarden/figuren.slarp` (`grown_at`, `own_shape`, `vivid`, `kleurwiel`), the dress is `shows` on the nodes of `wereld/waarden/groeiweb.slarp`.
- Which hat and face the dolls of other players show takes a host and guests (`tests/alles.slarp samen/`),
  not a solo run.
