# The campaign: korpshuis, map table, chapters, end tally

The game starts in the korpshuis, the hub. The map table in the hall opens the map of the campaign;
"Vertrek" takes everyone to the first chapter of Wiron. A chapter opens with its intro and the book,
where each player takes a class. After a win the end tally tells the outro and counts down to the
next chapter; after a loss or the last chapter it brings everyone back to the korpshuis.

## Sub-features

- VT1: the map table opens the map when somebody walks up to it, and M closes it.
- VT2: "Vertrek" takes everyone to De duinen van Kinhem.
- VT3: arriving in a chapter: its intro, the book in choose mode in the first one, the class you had
  in the ones after it.
- VT4: the end tally tells the outro and counts down to the next chapter.
- VT5: after a loss or the last chapter everyone is back in the korpshuis.
- VT6: what was won in a run (levels, points, both trees) lasts until the run ends.
- VT7: the agenda of the first chapter: camp by camp, with its hints.
- VT8: another campaign is chosen at the map table (up and down, or a click), and `Vertrek` leads to its first chapter.
- VT9: De Hellingproef: surf with A and D, T or a fall puts back on the last deck, holding T leads to the start, and the bell wins the chapter.
- VT10: a campaign that stays (`stays`, De Hellingproef): the end tally counts nothing down but has buttons for once more (also T), the next chapter and
  the korpshuis, and `Toch blijven` while the countdown runs.

## How to get to it (user POV)

- Start the game and choose solo or host: you stand in the front house of the korpshuis. Go through
  the round hole in the wall to the hall; the map table is at its south end.
- Win or lose a chapter for the end tally.

## Driving it with drive.slarp

Preconditions: `drive.slarp` starts in oefenspel and gives `--veldtocht-terug=0` and
`--veldtocht-bestand=geen` (nobody brought back, nothing saved). A campaign scenario sets
`--ruleset=korpshuis` or `--veldtocht-terug=1` on its `# args:` line; the last one counts.

- The way in: `drive.slarp veldtocht_begin` walks from the front house to the map table, presses
  "Vertrek" and arrives in the dunes (VT1, VT2, VT3).
- The first chapter: `drive.slarp duinen_agenda` plays the first points of the agenda (VT7).
- The end of a chapter: `drive.slarp veldtocht_einde` wins Stroe with one spirit
  (its `# in veldtochten/wiron/stroe:` line gives that level a single wave), looks at the end tally and arrives in Wiron
  (VT3, VT4).
- Another campaign: `drive.slarp hellingproef` chooses De Hellingproef at the map table, surfs its first ramp with the keys and asks to be put back with T
  (VT8, VT9). `drive.slarp hellingproef_einde` hangs the bell beside the start and wins with it: the end tally with the times, once more with T, and on to
  the next chapter with its button (VT10).
  `slarp/partij/hellingproef_test.slarp` surfs all three levels from start to bell, along both routes.
- Snapshot keys: `ruleset`, `campaign` (its id), `campaign_at` (`hub` or the chapter), `campaign_to`,
  `campaign_seconds`, `campaign_won`, `campaign_story` (the sheet is up),
  `campaign_stays` (won, and nobody travels by themselves), `map_open`.
- Not driven with real input: VT5 and VT6. `slarp/partij/veldtocht_test.slarp` covers them.

## Gotchas

- A scenario goes on after a journey, with the step it was at. Snapshots of both matches land in
  the same folder.
- After arriving, wait with `until ruleset == NAME SECONDS`, then `wait 1`, before the next step.
- The book holds the time of the story; the sheet starts to count when the book closes.
- In the korpshuis the book opens at the guild table only.
- The hall lies behind steps and a sill: copy the waypoints of `veldtocht_begin.txt`.
