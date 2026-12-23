# The campaign: gates, countdown, journey, return

The game starts in the proefbaan, the hub of the campaign. A gate there leads to each chapter; a
ball through it, or standing still in it, sends everyone off after a countdown on screen. On
arrival a sheet tells the chapter's story. After a win or a loss the end tally counts down and
everyone is back in the hub, where the gate's sign shows the result.

## Sub-features

- VT1: the prologue on a sheet, and on the board (`Kroniek`) in the hub.
- VT2: a ball through a gate starts the countdown.
- VT3: standing in a gate starts the countdown.
- VT4: a gate used while a countdown runs calls it off.
- VT5: a shut gate answers why.
- VT6: arriving in the chapter: its story, the class you had, no book.
- VT7: the gate in the chapter leads back.
- VT8: the end tally tells the outro and brings everyone back; the gate shows the result.

## How to get to it (user POV)

- Start the game and choose solo or host: you stand in the proefbaan (the Gildehof), the story board
  and the guild table before you, a gate on either side.
- In the cheese market, turn to the gate at the south side of the square for the way back.
- Win or lose the chapter for the way back by the end tally.

## Driving it with drive.sh

Preconditions: `drive.sh` starts in kaasmarkt and gives `--veldtocht-terug=0` and
`--veldtocht-bestand=geen` (nobody brought back, nothing saved). A campaign scenario sets
`--ruleset=proefbaan` or `--veldtocht-terug=1` on its `# args:` line; the last one counts.

- The whole evening: `VERIFY_TIMEOUT=300 drive.sh veldtocht_avond` goes from the board and the table in the hub through
  the market (a point spent, the chapter won) and back, through the second gate into the Warande, and
  out by its gate (VT1, VT2, VT3, VT6, VT7, VT8).
- By ball: `drive.sh veldtocht_bal` strikes through the gate, checks the countdown
  (`campaign_to == kaasmarkt`), calls it off with a second ball, asks again and arrives with the class kept
  (VT1, VT2, VT6).
- On foot: `drive.sh veldtocht_lopen` walks into the shut gate, into the open one and, in the
  market, into the gate back (VT3, VT5, VT6, VT7).
- The end: `drive.sh veldtocht_einde` wins the market with one spirit
  (`tests/veldtocht_kort.gd` shortens the waves), looks at the end tally and at the hub after it
  (VT8, and the board of VT1).
- Snapshot keys: `ruleset`, `campaign_at` (`hub` or the chapter), `campaign_to`,
  `campaign_seconds`, `campaign_gates`, `campaign_won`, `campaign_story` (the sheet is up).

## Gotchas

- A scenario goes on after a journey, with the step it was at. Snapshots of both matches land in
  the same folder.
- After arriving, wait with `until ruleset == NAME SECONDS`, then `wait 1`, before the next step.
- `tap` of the class you already have does not close the book. Take another one.
- The book holds the time of the story; the sheet starts to count when the book closes.
- A gate rests 1.5 s after use, so a second ball right behind the first does nothing. The club rests
  longer: `until stroke_cooldown == 0 5` before the next ball.
- In the hub the book opens at the guild table only: `walkto 5.3 -3.8`, and `tap C` there for a class.
- Known coordinates in the hub: start (-1, 3); gates (-12.1, -5.3) and (12.1, -5.3), struck at from
  (-7.8, -1) and (7.8, -1); table (6.2, -5.7); board (-6.2, -4.8), read from (-5, -1.8). Go by
  (0, 0) between them. In the market the gate back is at (39.5, 20), in the Warande at (37.2, 29).
