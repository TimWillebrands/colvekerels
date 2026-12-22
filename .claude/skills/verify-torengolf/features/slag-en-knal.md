# Strike, change stroke, blast

The player holds left mouse to wind up (a bar fills and the ball's path is
drawn) and lets go to strike a ball. R or the mouse wheel changes the stroke
(Drijfslag, Boogslag, ...), named under the crosshair. Right mouse sets off a
blast that pushes balls and, aimed at the feet, launches the kolver upward.

## Sub-features

- `strike-windup`: holding left mouse shows the wind-up bar and the path.
- `strike-release`: letting go strikes; a ball appears and flies.
- `stroke-cycle`: R or the mouse wheel changes the stroke.
- `blast-jump`: right mouse at your feet launches you.
- `pins-reset`: T stands the pins up again (speelgoed).

## How to get to it (user POV)

- In speelgoed (`--ruleset=speelgoed`), click once to capture the mouse, then hold and release
  left mouse.
- In kaasmarkt the same keys work once a class is chosen.

## Driving it with drive.sh

Preconditions:

- A speelgoed run: `drive.sh slag_en_knal` (its `# args:` line says `--ruleset=speelgoed`).
- Proven scenario: `scenarios/slag_en_knal.txt`.

- **Capture.** `click left`, `wait 0.5`, `state start`: `mouse_captured` is `true`, `balls` is `0`.
- **Wind up and strike.** `mouse left down`, `wait 0.8`, `shot 01_windup`, `mouse left up`,
  `wait 2`, `state struck`, `shot 02_struck`. `struck.balls` is above 0.
- **Change stroke.** `tap R`, `wait 0.3`, `state cycled`: `cycled.stroke` differs from
  `start.stroke` (`drijf` to `boog`).
- **Blast-jump.** `look 0 900`, `wait 0.2`, `click right`, `wait 0.3`, `state blasted`,
  `shot 03_blast`: `blasted.kolver_y` is above `start.kolver_y` (5.7 against 2.0 when proven).
- **Pins.** `tap T`, `wait 1`, `state reset`: `pins_standing` is back at its start value. Not yet run.
- **Proof.** The three screenshots and the `expect` lines.

## Gotchas

- The first click with a free mouse only captures it; it does not strike.
- A wind-up shorter than about 0.3 s is a weak strike. Use `wait 0.8` or more.
- The kolver's height after a blast peaks and falls; take `state` about 0.3 s after the click.
- In kaasmarkt a strike also hits spirits. Use speelgoed to test the stroke on its own.
