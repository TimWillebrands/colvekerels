# Friendly fire

What flies against a kolver pushes them, and nobody is hurt: the ball of a friend,
the impact of a Boogslag (also their own), the darts and stones of a tower, the
gust of a windmolen. Who is pushed loses their footing for a moment and slides on.

## Sub-features

- `push-impact`: an impact near a kolver throws them away from its middle.
- `push-gust`: the gust of a windmolen takes along who stands among the spirits.
- `push-shot`: a dart or stone that crosses a kolver pushes them and flies on
  (`slarp/partij/stoot_test.slarp`).
- `push-ball`: the ball of another player (`tests/samen/stoot.slarp`, over the network).

## How to get to it (user POV)

- Strike a Boogslag nearly straight up and run under it, or stand in front of a tower.

## Driving it with drive.slarp

Preconditions:

- `drive.slarp stoot` (its `# args:` line picks the proefbaan).

- **Impact.** `tap 2`, `look 0 -520`, a wind-up of 0.2, `hold W 0.7`, `until pushed > 0 9`:
  `pushed_by` is `inslag`, `kolver_ground` is `air`.
- **Gust.** `tap G`, a windmolen (key 2) at (38, -4.5), `walkto 40.5 -6.6`,
  `until pushed_by == toren.windmolen 40`: `pushed` went up.
- **Proof.** `01_inslag`, `03_vlaag`, and the `expect` lines.

## Gotchas

- The bullebakken on the lane throw a kolver as well. That is a trick of theirs and does not count
  in `pushed`.
- A Boogslag struck at one's feet still lands some 7 m ahead: the stroke has loft.
- `expect NAME KEY == a.b` compares with snapshot `a` when there is one. Name no snapshot `toren` when
  you wait for `toren.windmolen`.
- One player cannot drive the ball of a friend. The network test does that.
