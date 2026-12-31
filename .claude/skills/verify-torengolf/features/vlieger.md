# The plane on a sling

The Vlieger is a tower: a wooden sling with a small plane on it and a firebox at the
back. A player who strikes a ball of turf against it flies the plane: the view is
behind it, the mouse steers, a panel shows the pellets, the fuel and the keys. The
left button fires hail, and what the plane runs into it bursts on. Then the view is
back in the kolver, and a bar over the sling shows how far it has wound back.

## Sub-features

- `plane-build`: key 8 of the group Torens; it points away from who builds it.
- `plane-launch`: a struck ball of turf launches it. Clay, a ball that nobody struck and a ball
  that a mill passed on do not (`slarp/partij/vlieger_test.slarp`).
- `plane-fly`: it follows the mouse, dives faster and climbs slower.
- `plane-hail`: 26 pellets, one every 0.12 s.
- `plane-crash`: it bursts on a spirit, a wall or the ground, or with the right button.
- `plane-rewind`: 22 s before the next one.

## How to get to it (user POV)

- Proefbaan: everything is unlocked, and peat lies at (36, 3) beside the tower lane.
- In a match: buy windmolen and vuurbaak, then the Vlieger, in the guild tree; it costs 220 duiten.

## Driving it with drive.slarp

Preconditions:

- `drive.slarp vlieger` (its `# args:` line picks the proefbaan).

- **Build.** `tap G` (the spirits come), walk round the feast table to (36, 7), `down Q`,
  `look 0 -150`, `tap 8`, `up Q`, `aim 36 0 -3.4`, `click left`, `wait 5`: `towers` is 1.
- **Launch.** `walkto 36 4.4`, `walkto 36.1 2.1`, `face 36 -3.4`, `tap 3` and a stroke of 0.5: `mind` is `Vlieger`,
  `mind_shots` 26, `plane_speed` above 12.
- **Hail and crash.** `look -90 95` (along the far leg of the lane), `mouse left down`,
  `until plane_crashes == 1 14`: `mind_shots` fell, `plane_damage` 264 when proven.
- **Back.** `until mind == "" 4`: no panel, `sling_wait` above 5, `strokes` still 1.
- **Proof.** `04_weg` to `08_terug`, and the `expect` lines.

## Gotchas

- `aim mob` counts from the kolver's own eyes. In the plane steer with `look`.
- The straight way from the start to the lane runs into the feast table at (9, 2).
