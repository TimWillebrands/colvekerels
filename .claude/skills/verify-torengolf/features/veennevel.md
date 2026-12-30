# The mist on the bog

A low, lilac-grey mist lies on the bog outside the market square, so a player sees at a glance
where walking is slow. It is one even sheet of thin veils that drift over each other and glow
faintly; it stops where the ground turns firm (the square, a firm road) and over open water, and
thins close to the camera. Where a kolver wades, on every peer, the veils twist, part and light
up, and close again behind it.

## Sub-features

- `mist-bog`: mist over the bog, none on the square or over the brook's water. In oefenspel the
  road is not firm (its `Straat` has `firm` off), so it is bog and carries mist too; its cobbles
  show through.
- `mist-edge`: from the square's west edge the mist comes up softly at the bog, not on the cobbles.
- `mist-planks`: decks over the bog stand out of the mist, which fades softly into the planks.
- `mist-near`: a kolver standing in the bog does not have its view blocked: the mist thins within
  `mist_clear_near` of the camera.
- `mist-stir`: round a wading kolver the mist opens, with a swirl and a wake; none on the square
  or a deck.

## How to get to it (user POV)

- In oefenspel, after picking a class, look west from the square's west edge.
- Build decks over the brook and walk to the far end; step off into the bog.

## Driving it with drive.slarp

Preconditions:

- An oefenspel run with 150 coins and a class chosen (`tap 1`).
- Proven scenario: `scenarios/veennevel.txt` (the deck row is the one from `uitbouwen.txt`).

- **From the square.** `walkto 32.2 7.6`, `face 20 5`, `wait 1.5`, `shot 01_rand_van_plein`: mist
  lies beyond the brook and on the road west of the square; the cobbles are clear.
- **From a deck.** Build five decks to x 22.5 as in `uitbouwen.txt`, `click right`,
  `walkto 22.5 5`, `face 10 5`, `shot 02_vanaf_vlonder`: the meadow is under mist, the deck is
  clear. `expect vlonder kolver_y >= 0.45`.
- **In the bog.** `walkto 19.5 5 8`, `face 10 8`, `wait 2`, `shot 03_in_dras`: mist all round, open
  round the feet, the view not blocked. `expect dras kolver_y < 0.2`.
- **Wading.** `hold W 2`, `shot 04_wadend`: the mist parts round the legs and trails behind.
- **The edge.** `face 36 10`, `shot 05_terug_naar_plein`: the mist stops at the square and the
  brook's water.
- **Proof.** The mist is in no snapshot key: open the screenshots.

## Gotchas

- The mist opens in half a second and takes `mist_stir_settle` seconds to close.
- A headless run builds no mist; the module test `veennevel` checks where it may lie, and lays the
  sheet by hand to check that a kolver's place reaches the shader.
- The look is the Mist group on the `Veld` in `tests/oefenmarkt.tscn`.
- Its cost is its own GPU time: compare with `mist` off in the same view, not whole frames.
