# The mist on the bog

A low white mist lies on the bog outside the market square, so a player sees at
a glance where walking is slow. It drifts slowly, stops where the ground turns
firm (the square, a firm road) and over open water, and thins close to the
camera. From the square the edge of the bog reads as a line. A kolver that wades
in the bog has a small cloud of mist curling round its feet, on every peer.

## Sub-features

- `mist-bog`: mist over the bog, none on the square or over the brook's water. In kaasmarkt the
  road is not firm (its `Straat` has `firm` off), so it is bog and carries mist too.
- `mist-edge`: from the square's west edge the mist starts at the bog, not on the cobbles.
- `mist-planks`: decks over the bog stand out of the mist; puffs fade softly into planks.
- `mist-near`: a kolver standing in the bog does not have its view blocked: the mist thins within
  `mist_clear_near` of the camera.
- `mist-feet`: in the bog a soft cloud curls round the kolver's feet; none on the square or a deck.

## How to get to it (user POV)

- In kaasmarkt, after picking a class, look west from the square's west edge.
- Build decks over the brook with `4` and walk to the far end; step off into the bog.

## Driving it with drive.sh

Preconditions:

- A kaasmarkt run with 150 coins and a class chosen (`tap 1`).
- Proven scenario: `scenarios/veennevel.txt` (the deck row is the one from `uitbouwen.txt`).

- **From the square.** `walkto 32.2 7.6`, `face 20 5`, `wait 1.5`, `shot 01_rand_van_plein`: mist
  lies beyond the brook and on the road west of the square; the cobbles are clear.
- **From a deck.** Build five decks to x 22.5 as in `uitbouwen.txt`, `click right`,
  `walkto 22.5 5`, `face 10 5`, `shot 02_vanaf_vlonder`: the meadow is under mist, the deck is
  clear, no mist at the kolver's feet. `expect vlonder kolver_y >= 0.45`.
- **In the bog.** `walkto 19.5 5 8`, `face 10 8`, `wait 2`, `shot 03_in_dras`: mist all round,
  a cloud at the feet, the view not blocked. `expect dras kolver_y < 0.2`.
- **The edge.** `face 36 10`, `shot 04_terug_naar_plein`: the mist stops at the square and the
  brook's water.
- **Proof.** The mist is in no snapshot key: open the four screenshots. Compare with a run on a
  commit before `0dccf6c`, where the bog is plain grass.

## Gotchas

- The mist is GPU particles: two runs never place the puffs alike. Judge the picture, not pixels.
- The feet cloud needs a second or two in the bog to build up; `wait 2` before the shot.
- A headless run builds no mist; the module test `veennevel` checks where it rises instead.
- The look is the Mist group on the `Veld` in `levels/kaasmarkt.tscn`; the feet cloud is
  `modules/kolvers/voetnevel.tscn`.
