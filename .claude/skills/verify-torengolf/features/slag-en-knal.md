# Strike, change stroke, blast

The player holds left mouse: the kluitklauw on the left arm lets a ball fall beside the feet,
and when it lies (about 0.3 s) the club goes back (a bar fills and the ball's path is
drawn). Letting go strikes that ball where it is. After that the stroke has to recover. 1, 2
and 3 choose a stroke, R or the mouse wheel goes to the next; its name is under
the crosshair. The Drijfslag zooms and hits harder from far, the Boogslag
explodes, the Rolslag grows as it rolls and cools when it slows down. Right mouse sets off a
blast that pushes balls and, aimed at the feet, launches the kolver upward.

## Sub-features

- `ball-falls`: holding left mouse lets a ball fall; nothing winds up before it lies. A tap leaves it there.
- `air-drop`: in the air the ball falls there and then. Who does not reach it any more has lost it; nothing says no.
- `slope-counts`: on a slope the ball rolls off, and the panel says "De bal is weggerold" when it is out of reach.
- `strike-windup`: holding left mouse shows the wind-up bar and the path.
- `strike-release`: letting go strikes; a ball appears and flies.
- `ball-cooldown`: a new ball takes its time; the display says how long is left. Who holds on gets it when it is ready.
- `ball-row`: a ball that lies there can be struck at once, also while that time runs. Up to three laid balls stay where they are.
- `club-side`: the ball falls to the right of the feet, in the way of the club.
- `stroke-choose`: 1, 2 or 3 chooses a stroke, with the same cooldown running.
- `drive-snipe`: the Drijfslag zooms the view while winding up and hits harder from farther.
- `roll-grow`: the Rolslag's ball colours, glows, then throws sparks, and goes through a whole file (`duinen_rust.txt`).
- `roll-cool`: below 4 m/s it loses sparks, glow and colour again, in about two seconds, while it still rolls.
- `arc-explode`: only the Boogslag explodes, at its first touch, also on empty ground; the ball is
  gone, spirits around it are pulled together and hurt.
- `stroke-cycle`: R or the mouse wheel changes the stroke.
- `blast-jump`: right mouse at your feet launches you.
- `out-of-the-arm`: the blast leaves the kluitklauw on the left arm, which points at the spot; one of its three runes goes
  dark for each blast. The pole (E) comes out of it as well: it feels about in the air, stands, and slides in again.
- `pins-reset`: T stands the pins up again (test range).
- `pad-strike`: the same with a controller; B, which crouches, does not put a wind-up down.

## How to get to it (user POV)

- On the test range (`--ruleset=proefbaan`) hold and release left mouse.
- In oefenspel the same keys work once a class is chosen.

## Driving it with drive.slarp

Preconditions:

- A run on the test range: `drive.slarp slag_en_knal` (its `# args:` line names it).
- Proven scenarios: `scenarios/slag_en_knal.txt`, `slag_valt.txt` and `slag_helling.txt` for the ball that falls, and `slag_herstel.txt`, `slag_rij.txt`, `slag_drijven.txt`,
  `slag_rollen.txt`, `slag_afkoelen.txt` and `slag_boog.txt` for the strokes, `pad_slag.txt` for the
  controller, `knal_en_stok.txt` for what comes out of the arm.

- **Before.** `wait 3`, `state start`: `mouse_captured` is `true`, `balls` is `0`.
- **Wind up and strike.** `mouse left down`, `wait 0.8`, `shot 01_windup`, `mouse left up`,
  `wait 2`, `state struck`, `shot 02_struck`. `struck.balls` is above 0.
- **The ball falls.** `drive.slarp slag_valt`: `stroke_charge` stays 0 until `stroke_ball` is true, a tap leaves a ball
  (`strokes` unchanged), and in a jump a ball falls too, with `strokes_denied` still 0. `drive.slarp slag_helling`: held too long on 15 degrees,
  `stroke_trouble` is 1 and letting go strikes nothing.
- **Change stroke.** `tap R`, `wait 0.3`, `state cycled`: `cycled.stroke` differs from
  `start.stroke` (`drijf` to `boog`).
- **Cooldown.** `drive.slarp slag_herstel`: `stroke_cooldown` is above 0 after a strike, holding gives no
  `stroke_ball` until it is 0, and `strokes_denied` goes up on letting go, also after choosing another stroke.
- **A row.** `drive.slarp slag_rij`: three taps lay three balls down (`strokes` stays 0); then three strokes in
  a row while `stroke_cooldown` is above 0, and `strokes_denied` stays 0.
- **Drive.** `drive.slarp slag_drijven`: `view_zoom` goes to 2.5 while winding up; `last_hit` is
  higher from 25 m (`last_hit_flown`) than from 7 m, and `impacts` stays 0.
- **Roll.** `drive.slarp slag_rollen`: `ball_heat` climbs through 1, 2 and 3; look at the pictures.
- **Cool.** `drive.slarp slag_afkoelen`: `ball_heat` falls from 3 to 0 while `ball_rolled` still goes
  up; `01_heet` to `04_koud` show the ball blazing, with its last sparks, dark red and pale.
- **Arc.** `drive.slarp slag_boog`: a lob onto empty ground, then one among the kaasdieven. Each adds
  one to `impacts` and leaves `balls` at 0; only the second raises `range_damage`. The shots show
  the blast at the landing with the ring closing in (`02`, `07`), and the burst that ends the pull
  0.3 s later (`04`, `09`).
- **Blast-jump.** `look 0 900`, `wait 0.2`, `click right`, `wait 0.3`, `state blasted`,
  `shot 03_blast`: `blasted.kolver_y` is above `start.kolver_y` (5.7 against 2.0 when proven).
- **Out of the arm.** `drive.slarp knal_en_stok`: `blast_charges` goes down and `01_knal` to `03_arm_terug` show the arm on the
  spot and back; `pole_out`, the metres of the pole that are out, is above 3 with E held high in the air and 0 after it;
  `04_stok_zoekt` to `08_stok_gaat_in` show the pole with its top in the arm.
- **Pins.** `tap T`, `wait 1`, `state reset`: `pins_standing` is back at its start value. Not yet run.
- **Proof.** The three screenshots and the `expect` lines.

## Gotchas

- While the menu or another screen is open the mouse is free, and a click is for that screen; it does not strike. A match begins
  with the mouse caught.
- Without a ball in reach a click within the cooldown (2 to 4 s) gives nothing. Wait, or expect `strokes_denied`.
- A tap with a ball in reach is a weak stroke; to lay a second one down, step aside first (more than `reach`, 2.2 m).
- With the build wheel open the number keys take a building; closed, they choose the stroke.
- The ball falls for about 0.3 s first. Letting go before that is no strike at all, and up to 0.6 s it is a weak one. Use
  `wait 1.1` or more, or `until stroke_charge >= 0.8 5`.
- The kolver's height after a blast peaks and falls; take `state` about 0.3 s after the click.
- In oefenspel a strike also hits spirits. Use the test range to test the stroke on its own.
