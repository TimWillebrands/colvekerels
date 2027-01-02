# Storks that bring the balls

An ooievaarsnest is a pole with a stork nest on it, in the group Aanvoer of the build wheel. Two
storks live on it. They fetch the balls that lie ready at the veins in its ring, and out of barns,
and bring each in a cloth to the tower there that has least. Nobody has to strike, and nothing has to
be set.

## Sub-features

- `nest-ring`: with the nest in hand a ring shows how far its storks go (36 m), and the ghost's label
  counts what is in it: "In de ring: 2 aders en 1 toren". The same is above a nest that stands.
- `nest-fetch`: a stork without work flies to a ball that lies still and brings it to the emptiest
  tower that eats it. It leaves a ball alone while a kolver stands within 2.5 m.
- `nest-barn`: with no tower in need it fills a barn in the ring, and takes from there later.
- `nest-rest`: with nothing to do both stand on the nest.
- `nest-sell`: X sells the nest, the storks go, and what one carried falls.
- `nest-guild`: in the guild tree one of two: Kroostrijk (a third stork) or Wijde vlucht (faster, a
  wider ring).

## How to get to it (user POV)

- After picking a class, hold `Q`, steer up and to the right to Aanvoer and press `2`. It is for sale
  from the start (120 duiten).

## Driving it with drive.slarp

Preconditions:

- `# args: --ruleset=duinen`, a class chosen, and coins (`coins 500`).
- Proven scenario: `scenarios/ooievaarsnest.txt`.

- **A hungry tower.** `tower pijltoren 49.2 0.9 -6.7`: the first tower of this level starts empty,
  `towers_hungry` 1.
- **The nest.** `aim 44.6 0.9 -6`, `down Q`, `look 150 -50`, `tap 2`, `up Q`, `shot 01_ring`, `click left`.
- **They fly.** `until storks == 2 10` (its scaffold goes), `until storks_carrying > 0 20`, `until towers_hungry == 0 20`.
- **They rest.** When no ball fits any more: `storks_home` 2 and `storks_carrying` 0.
- **Sold.** `aim` at the nest, `tap X`: `storks` 0.

## Gotchas

- `storks` is 0 until the scaffold of the nest is gone.
- What a stork brings is one plain ball, however far it came.
- A kolver of the scenario who stands at the vein keeps the storks away from it.
- A tower is full when less than half a ball fits: its load stays below its `balls_max`.
