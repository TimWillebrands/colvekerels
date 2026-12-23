# De Warande, the park level

Chapter 2. The player starts on the forecourt of a lit pavilion at dusk, the cheeses before its
cellar door. One pale lane winds from the spirit gate in the north-west over the lawn, back and
forth, and over the stream three times, to the pavilion in the south-east.

## Sub-features

- `warande-start`: six start spots on the forecourt, facing north up the lane; 400 coins, 3 points,
  2 guild points, 8 waves.
- `warande-between`: a tower on the lawn between two stretches of the lane covers both.
- `warande-table`: the guild table left of the start; the gate back beside the pavilion.
- `warande-refuse`: no tower on the lane, on the forecourt, by the gate or in the guild's corner.
- `warande-water`: bridges, a footbridge, and a stream one can wade through.
- `warande-bog`: two patches of bog; the rest of the park is firm.

## How to get to it (user POV)

- `--ruleset=warande`, or F6 on `levels/warande.tscn` or `rulesets/warande.tscn`.

## Driving it with drive.sh

Preconditions: a run with `--ruleset=warande` (the scenarios carry it) and a class chosen (`tap 1`).

- **Tower and wave.** `scenarios/warande.txt`: refused on the lane, built between two stretches,
  wave 1 met by the first bend, one strike.
- **On foot.** `scenarios/warande_rondje.txt`: the pavilion's terrace, the footbridge, down into
  the stream and out, a deck on the bank.
- **The bog.** `scenarios/warande_moeras.txt`: along the lane to the reed land, and stuck in it.
- **Pictures without a player.** `tests/baan_shot_module.gd` with `--baan-shots=boven` from above,
  or `--baan-cam=x,y,z:tx,ty,tz`.

Known coordinates (x east, z south):

| Place | Where |
| --- | --- |
| Start | (27, 16.4), looking north and a little west |
| Cheeses, pavilion | (30, 18), (30, 25); its stair rises from (22.4, 25), its terrace is 1.5 m up |
| Lane | gate (-37, -27), east to (-8, -27), bend, west along z = -15, bend, (-19, -3), south along x = -13, east along z = 21, north along x = 15, bend at (21.5, -25.5), south along x = 28, end (30, 15.5) |
| Bridges in the lane | (-13, 9), (15, -8), (28, -11); the footbridge (21.5, -9.4) runs north-south, its middle about 0.7 m up |
| Towers between two stretches | (-10, -21), (-26.5, -9), (21.5, -20), (23.6, -4.5), (22.2, 2.6) |
| No tower | within 8.5 m of (30, 19), 5 m of the gate, 4.5 m of (18.5, 28), 3 m of (37.2, 29) |
| Bog | x -38 to -18, z 8 to 26 outside the water; round the pond's banks |
| Guild table | (21.2, 15.4), read from (22.6, 16.4); the book opens within 2.4 m |
| Gate to the Gildehof | (37.2, 29), reached by (36.8, 17) |

## Gotchas

- Tree crowns begin about 2 m up: a tower wants some 4 m from a trunk ("Daar staat iets in de weg").
- Towers shoot through trees; balls do not fly through them.
- The bridge railings and the hedges stop a rolling ball.
- The statue's hedges stand between the forecourt and the lawn: go round by x = 17.6 or up the lane.
