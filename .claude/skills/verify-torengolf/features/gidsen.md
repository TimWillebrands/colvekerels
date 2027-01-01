# A talk with a guide

In the korpshuis and in every level of the two campaigns villagers and monks
stand about who tell how the game works. Near one a sign says "F", the name of
the guide and "Praten". F begins the talk: the view goes to a fixed frame, the
kolver walks to its place in it, and the picture becomes a painting, an old
miniature in a carved frame, with a disc of gold behind the head of who
speaks. What is said appears on a sheet over the lower rail as the voice says
it, and the faces change as pictures on the wood. Then the sheet lists what one
can ask; what was asked before is grey. Nothing of the match stands on the
screen meanwhile, but the match goes on.

## Sub-features

- `guide-hail`: a guide that our player never talked with calls out when they come near; its words hang over its head.
- `guide-sign`: within reach, and looking toward it, the key, the name and "Praten" stand over its head ([Something to use](./gebruik.md)).
- `guide-talk`: the frame, the painting, the sheet and the voice; it greets another way the second time.
- `guide-skip`: a press shows the whole line at once, the next press goes on.
- `guide-ask`: choose a question by arrow, mouse, wheel, digit or stick; our kolver asks it, the guide answers.
- `guide-leave`: Esc, the last line of the list, or walking on for a moment ends it; the view and the picture come back.
- `guide-thrown`: a daze, a push out of the frame or the start of another match ends it too.
- `guide-together`: two players talk with one guide, each in a frame of their own; the others hear it and read it over its head.

## How to get to it (user POV)

- Walk up to the guide and press `F`; on a controller the button that the sign shows (`X`).
- In the korpshuis: Machteld by the door, De notulist by the table of maps, Evert outside on the practice range.
- In Wiron: Jorrit in the dunes, Sicke in Stroe, Wibrand in the town. In De Hellingproef: Meester Dodo on the slipway, Broeder Ansfried on the
  roofs, De kluizenaar on the wave.

## Driving it with drive.slarp

Preconditions:

- A level that has a guide: `# args: --ruleset=korpshuis`. In oefenspel there is none.
- The way to the guide is free: `walkto` a point within its `reach`, 2.6 m.

Proven scenario: `scenarios/gids_praten.txt`, by keys and by controller.

- **Come near.** `walkto -21.4 4.4`, `face -20.2 3.4`, `state near`. `near.use_near` has the name, `near.use_does` is `gids`, `near.painting` is 0.
- **Begin.** `tap F`, `wait 2.5`, `state groet`. `talk_with` has the name, `painting` is 1, `talk_text` has what is said.
- **Go on.** `tap F` for each line. After the last one `talk` is `kiest` and `talk_choices` counts the questions and the line to leave.
- **Ask.** `tap S` moves the pointer (`talk_pick`, from 1); `tap 2` asks the second. `talk` is `vraagt`, then `talk_text` has the answer.
- **Leave.** `tap ESC`, `wait 1.2`. `talk_with` is empty and `painting` is 0. `hold S 1.2` in a talk does the same.
- **Proof.** Those expects, and the screenshots of the painting: no rule can say whether it is a good one.

Two players: `tests/samen/gidsen.slarp`. On the screen: a hidden game with `--host --port=N` and another with `--join=127.0.0.1:N`,
each with a `--robot` of its own.

## Gotchas

- `drive.slarp` plays without sound. Then a line stands there whole at once, and one press goes on. With sound the first press only shows the line.
- `talk_with` holds spaces, so compare it with `has` and a word of it.
- What was asked is remembered as long as the game runs, so a second talk greets with another line and begins at the first question that is not grey.
- The painting takes about a second to be there (`paint_seconds`): a `shot` before that is half a painting.
