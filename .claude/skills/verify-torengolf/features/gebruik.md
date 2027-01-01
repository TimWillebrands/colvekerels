# Something to use

One key, F, for what stands in a level to be used: somebody to talk with, the map table, the guild table, the hat rack
of the korpshuis. Who stands at one and looks toward it sees a sign over it: the key, what it is ("De kaart"), and
what one does there ("Openen"). The name that hangs over a table gives way to it. F uses it, and closes the screen
that it opened. Nothing opens by itself. On a controller the sign says X.

## Sub-features

- `use-sign`: within `reach`, and looking no more than `look_degrees` beside it, the sign stands there; elsewhere F does nothing.
- `use-look`: with two within reach the key is for the one that one looks toward.
- `use-toggle`: F opens the screen, and F closes it.
- `use-wave`: it works while a wave runs.
- `use-pad`: X does it on a controller, but not with something in hand, nor while one aims at what X sells.
- `use-none`: where the match has no campaign, no web or no hats, there is no sign for it.

## How to get to it (user POV)

- In the korpshuis: the map table and the guild table at the south end of the hall, De notulist beside them, the hat rack at the north end.
- In Wiron: the guild table of each level. In both campaigns: the guides.

## Driving it with drive.slarp

`use_does` in the state is the word of what the key is for (`gids`, `boek`, `kaart`, `kapstok`), `use_near` the title on the sign; both are empty when
there is nothing.

Proven scenario: `scenarios/gebruik.txt`, all four, by keys and by controller. `gildetafel.txt` has the book in a wave, `pad_kaart.txt` the map by X.

- **Look.** `walkto -2.1 11.9` is between the map table and De notulist. `face 0 13` gives `kaart`, `face -3.4 13.8` gives `gids`, `face -2.1 5` nothing.
- **Use.** `tap F`, `wait 0.6`, and `map_open`, `book_open` or `rack_open` is `true`. `tap F` again closes it.
- **Proof.** Those expects, and the screenshots: the sign lies over the thing, whole, and not over another text.

## Gotchas

- `walkto` leaves the player looking the way they walked. Say `face` before you expect a sign.
- The rules under it have a test without a picture: `slarp/partij/gebruik_test.slarp`.
