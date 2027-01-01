# The mind that leaves at the top of a lob

Whoever has taken Uittreding on the web (in the Bezweerder's sector, beside the Mepper's) and strikes a
high Boogslag sees the hand panel say "Slagvaardig, met uittreding". At the top of
the ball's curve the view leaves the kolver, hangs there and looks down on the
map. A panel at the bottom shows eight shots, the time left and the keys. The left
button, held, throws small bolts that burst where they land. When they are gone,
the time is over or the right button is pressed, the view is back in the kolver,
who knelt all that time. After that the panel counts down until the mind has
rested.

## Sub-features

- `ascent-learn`: clicking the node Uittreding in the book teaches it.
- `ascent-leave`: a lob of 6 m or higher takes the view along; a low one does not.
- `ascent-bolts`: the left button throws bolts, one every 0.19 s; each is an impact.
- `ascent-home`: the right button goes home and sets off no blast.
- `ascent-rest`: after a bolt it rests 12 s; without a bolt it does not.
- `ascent-hands`: the button that throws bolts swings no club afterwards.

## How to get to it (user POV)

- In any level: spend six points from the Mepper's start (`aanloop`, `gloeiende_moker`, `kaarslicht`,
  `hoog_in_de_bol`, `weerhaak`, `uittreding`), or the last four from the Bezweerder's, take the Boogslag (2) and strike up.
- The proefbaan gives 30 points, at the guild table right of the start.

## Driving it with drive.slarp

Preconditions:

- `drive.slarp uittreding` (its `# args:` line picks the proefbaan).

- **Learn.** `walkto 5.4 -4.2`, `until book_open == true 3`, then `point web ID` and `click left` for
  the six nodes: `ascent_taught` is `true`.
- **Leave.** `tap 2`, `look 0 -120`, a wind-up to 0.75, `until mind == Uittreding 6`: `mind_panel`
  is `true`, `mind_shots` 8, `camera_y` 20.9 and `camera_pitch` -72 when proven.
- **Bolts.** `look 0 95` (down on the dummies), `mouse left down`, `until mind_shots == 0 5`:
  `impacts` 9 (the ball and eight bolts), `range_damage` above 0.
- **Home.** `until mind == "" 4`: `strokes` is still 1, `ascent_rest` above 5. The second time
  `click right` brings it back at once with the same `blast_charges`.
- **Proof.** `04_boven` to `08_terug`, and the `expect` lines.

## Gotchas

- The book opens by itself at the table. A `tap TAB` there closes it.
- `aim` and `face` count from the kolver's own eyes. While the mind is away use `look`.
