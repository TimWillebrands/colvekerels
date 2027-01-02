![Five wooden dolls with golf clubs around a fire on a beach at night. Behind them a row of dark ships lies under the moon.](docs/kop.jpg)

# Colvekerels

**Golf balls at ghosts.** A free game for one to six players on the same side:
part golf, part tower defence, in the Low Countries of the year 1038.

Two hundred years ago the Doggerbanken rose out of the North Sea with a
mountain of ice on them, and magic came into the world. The Low Countries grew
rich on it: every mill and every crossbow has a spirit bound inside. In spring
a settlement on the new land stopped sending ships home. Now it is autumn,
villages in the north are found empty, and the count of West-Frisia sends his
*korps* to look into it.

You are in the korps: a *colvekerel*, a wooden doll with a club, a coat and a
silly hat, sworn to a brotherhood that turned an old ball game into a way of
fighting spirits. The korps has never been wrong and is usually late.

## What you do

- **Strike.** Drive a ball flat and hard, lob one over a dune that explodes
  where it lands, or roll one that gets hotter as it goes and ploughs through a
  whole file of spirits.
- **Build and feed.** Towers shoot, burn, freeze and blow spirits back, but
  only when they are fed. What they eat are balls of iron, peat and amber, and
  you play those over the battlefield yourself. The farther the shot, the more
  it counts. Later you build mills that pass the balls on.
- **Move.** Vault with a pole, blast yourself into the air, surf slopes, hop to
  keep your speed, and build slides, ziplines and launchers to get across.
- **Grow.** Your web has 228 nodes and six classes that start in different
  places on it. The team picks one path through the guild's tree of towers. You
  cannot have everything, and both trees start empty in every campaign.

Your doll shows what you learned, so no two look alike after an hour.

The first campaign, **Wiron**, has three chapters, played in one evening:

1. **The dunes of Kinhem.** A bright morning. Spirits have made a camp on the
   beach, and you clear it out. This chapter teaches the game while you play it.
2. **Stroe.** Night in the bog. Hold a village against six waves that come over
   a dike, a plank road and a causeway.
3. **Wiron.** Spring tide. Ships without lights sail in, and the town has to
   keep its lanterns burning.

You start in the korpshuis in Medemblik, a crooked gothic house with a map
table, a practice yard and a race up to the bell in its tower.

The music is written while you play and follows how the fight is going. The game
itself speaks Dutch.

## Get the game

**[Download the latest version](https://github.com/TimWillebrands/colvekerels/releases/latest)**
and take the file for your computer. On Windows and Linux you need a graphics
card with Vulkan 1.3. One that traces rays in hardware draws the finest picture;
one that does not draws the same world, with more work.

- **Windows 10 or later:** the file that ends in `setup.exe`. The program is
  not signed, so Windows warns about an unknown publisher: choose "More info",
  then "Run anyway". It has only been tried under Wine so far. If something
  breaks on your PC, [tell us](https://github.com/TimWillebrands/colvekerels/issues).
- **Arch Linux:** the file that ends in `.pkg.tar.zst`. Install it with
  `sudo pacman -U FILE`.
- **macOS 15 or later, on a Mac with an M3 or newer:** the file that ends in
  `.dmg`. This version was never tried on a Mac yet. Open it and drag
  Colvekerels to Applications. Apple does not know us, so your Mac stops the
  game the first time: close the message, open System Settings, go to Privacy &
  Security, and choose "Open Anyway" at the bottom.

Choose **Alleen spelen** to play alone. To play together, everyone needs the
same version.

- **Over the internet, with Steam.** Everyone starts Steam first and then the
  game. One of you chooses **Met vrienden spelen** and presses `I` to invite;
  the others accept while the game is open. If Steam's list does not appear:
  `I` also copies a code, which your friend pastes in the start menu before
  choosing **Meedoen** (join). Only Steam friends get in, and nobody has to
  open a port. Steam says you are playing *Spacewar*, its test game.
- **By address.** One of you chooses **Spel hosten** (host); the others fill in
  that player's address and choose **Meedoen**. The host's firewall must let
  UDP port 24565 through. Over the internet the router must forward it too, or
  you all use a VPN.

If the game runs slowly, click **Beeld** in the corner of the start menu until
it says *Laag*. On a fast graphics card, *Hoog* looks best.

New here? Talk with Machteld, who stands by the door where you begin. In the house and in every level of
both campaigns somebody of the place tells you how things work.

To begin the campaign, walk to the map table in the great hall. `F` opens the
map: pick a difficulty and press **Vertrek**. **Kies een veld** in the start
menu goes straight into a level, alone or with friends.

## Make your own levels

**Editor** on the start menu opens the levels, prefabs and music of the game. Change something and press
*Play* to try it; `F8` goes back. Friends can come in with an invitation: press the coloured initials at
the top right.

What you make is saved in a folder of your own, `wereld`. It has only what is yours: a level of the game that
you changed, or one that you made. Take a file away to have that of the game again:

- **Windows:** `%APPDATA%\Colvekerels\wereld`
- **Linux:** `~/.local/share/Colvekerels/wereld`
- **macOS:** `~/Library/Application Support/Colvekerels/wereld`

A campaign that you or a friend made is a folder with text files. Put it in `wereld/veldtochten/` there and
open the map table, or **Kies een veld** in the start menu: it stands beside the others, without starting the
game again. What you made has a quill and the words *zelf gemaakt*. Who plays with you needs nothing: they get
it from you. [A level of your own](docs/maken.md#a-level-of-your-own) shows how one is written.

Beside `wereld` is a folder `logboek`. After each match the game notes there how it went: how long it took, what
came and what stopped it. That helps to make the game less hard or harder. It stays on your computer, has no names in
it, and never takes more than 5 MB.

An agent such as Claude Code can make levels too, look at them and try them. Click **Agents** in the corner of
the start menu off and on again, and paste what is on your clipboard then in a terminal. It can also open
what it made in your game, and never ends a match that you began. Leave **Agents** on *uit* when you do not
want that. This does not work on Windows yet.
[Agents in the game](docs/werkplaats.md#agents-in-the-game) says more.

What you made with version 0.5.1 or before comes along the first time that you
start a newer one.

## Keys

| Key | What it does |
| --- | --- |
| `W` `A` `S` `D`, `Space` | Move, jump. Hold `Space` to keep your speed from hop to hop. |
| `Shift`, `Ctrl` | Sprint, crouch |
| Left mouse | Hold: a ball drops, and you wind up when it lies. Release to strike. In the air the ball falls away from you, and on a slope it rolls off. The Ratelslag strikes for as long as you hold it. |
| `1` `2` `3` (`4`) | Choose a stroke. `R` or the mouse wheel takes the next one. |
| Right mouse | Blast. Aim at the ground to jump with it. |
| `F` | Use what you stand at and look toward; a sign over it says what. Talk with somebody of the place, open the map or the book on its table, take a hat from the rack. Once more closes what it opened, and in a talk goes on. |
| `E` | Pole vault, off the ground, an edge or a wall. Hold it in the air to plant the pole as soon as it reaches something. |
| `Q` | Hold for the build wheel; tap to put away what is in hand |
| `X` | Sell the tower, or remove the piece, you look at |
| `G` | Begin, or call the next wave early for a bonus |
| `I` | In a Steam game: invite a friend, and copy the code. |
| `Tab`, `C` | The book with both trees; change class. At the guild table. |
| `M`, `K` | The map at the map table; the hat rack |
| `N` | Skip a point of the lesson in the first chapter |
| `F1` | The controls: change any key or button of these tables. Also **Besturing** in the start menu and in the menu. |
| `Esc` | The menu: go on, the controls, the picture, the sound, the hat rack, and the ways out. It also closes what is open. |
| `F11`, `Alt` `Enter` | The whole screen, or a window |

Who plays alone stops the game with the menu. It also comes by itself then when you go to another window, or when your
controller loses its connection. With others the game goes on behind it.

## With a controller

Pick one up and press a button: the hints on screen change to its buttons, and
back when you touch the keyboard or mouse. PlayStation controllers get their own
names. A hard blow and a blast near you shake it; **Trillen** on the page **Besturing** turns that off.

| Button | What it does |
| --- | --- |
| Left stick | Move. Click it to sprint until you stop. |
| Right stick | Look |
| `A` or `LB` | Jump. `LB` leaves your thumb on the stick, for hopping and surfing. |
| `B` | Crouch |
| `RT` | Hold to drop a ball and wind up, release to strike. With something in hand: build it. |
| `LT` | Blast. With something in hand: one step back, or put it away. |
| `RB` | Hold for the build wheel, point with the right stick, let go to take |
| D-pad left, right | Change stroke. With a piece in hand: what the mouse wheel does. |
| `X` | Sell or remove what you look at. With a piece in hand: turn it. Where a sign has it: what `F` does on the keys. |
| `Y` | Begin the attack, or call the next wave |
| `Start` | The menu, as `Esc` on the keys. The hat rack and the controls are in it. |
| `Back`, D-pad up | Open the guild's book, or the map on its table; D-pad up changes class |
| `R3` | Pole vault |
| D-pad down | Stand the pins up again |

In a
screen the left stick or D-pad moves, `A` takes and `B` closes. In the book `LB`
and `RB` change page, `LT` and `RT` zoom, and `Y` changes class. Joining a game
still takes a keyboard, for the address, and so do skipping a point of the
lesson (`N`) and the map away from its table (`M`).

## How it works

### The strokes

A new ball takes its time, and changing stroke does not get around that. A ball
that lies there can be struck at once. Tap to lay one down, up to three, and
then strike them one right after the other.

- **Drijfslag:** flat and fast. It hits one spirit, harder the farther the ball
  has flown.
- **Boogslag:** high. It explodes at the first thing it touches, pulls the
  spirits around it together and hurts them all.
- **Rolslag:** bowls over a whole group. The ball grows as it rolls: it colours,
  glows, then throws sparks, hits harder and wider, and goes on through what it
  hits. So strike from some way off, along the file. When it slows down it cools.
- **Ratelslag:** only the Ratelaar has it. Hold the button and a stream of
  marbles flies out, five a second, straight away and never quite straight. It
  sweeps up thieves and wisps without much aiming. A marble does little, so
  it takes long over a Bullebak, and the Ratelaar's other strokes hit 20% softer.

### Feeding towers

Every tower eats one kind of ball. Iron, peat and amber lie at *veins* in the
level; strike a ball from there and any tower of that kind that it comes near
catches it. From 30 metres a ball counts twice, from 60 metres three times. A
ball that hits spirits on its way still hurts them. A tower without food does
nothing at all.

A **kolfmolen** catches balls in its reach and strikes them on to a hungry
tower, or to the next mill. On an **ooievaarsnest** live two storks: they fetch
balls from the veins in its ring and bring them to the tower that has least,
over the houses. By the third chapter nobody can feed everything by hand.

### Building

Hold `Q` and steer to a group; its towers or pieces fan out. Let go on the one
you want, then click where it should stand. The text beside the wheel says what
it costs and, in red, why you cannot have it yet.

Towers stand anywhere beside the roads. Decks, stairs, ladders, slides,
ziplines and launchers snap to each other's edges: `R` turns a piece, the mouse
wheel tries the other ways it fits, and right mouse steps back. Nothing stands
on a road, but you can build over it.

Go up as well. A ladder hangs from the top of any tower, or from any deck, and
reaches the ground by itself. Decks go from tower to tower, and the last one is
cut to fit, however askew the tower stands. And a tower may stand on a deck.

### Points

Spirits drop coins: walk over them. Coins buy towers. Fighting, feeding and
building earn experience, and every level gives a point for your own web. The
team gets points for the guild's tree. The book with both lies on the guild
table in each chapter.

### Hats

Players tell each other apart by their hats. `K` opens the hat rack. Nobody may
wear the same one as you. The game remembers your hat and your face.

## Changing the game

The game is written in [Slarp](https://github.com/TimWillebrands/slarp), all of
it: the rules, the renderer, the sound, the screens, the editor and the tools.
There is no engine to install. On Linux, with SDL 3 and Node.js 22 or later installed, from a clone:

```sh
tools/bouw_spel.slarp                           # builds the game, in build/dev/
build/dev/colvekerels                           # the start menu
build/dev/colvekerels --solo                    # straight into the korpshuis
build/dev/colvekerels --solo --ruleset=stroe    # straight into a chapter
tests/alles.slarp                               # the tests
tools/maak_installer.slarp                      # the installers
```

The first command fetches the compiler too, and makes it with Node.js. On Windows this works in Git Bash: [On Windows](docs/maken.md#on-windows).

| Read | For |
| --- | --- |
| [docs/maken.md](docs/maken.md) | Where to change what, how the code fits together, tests, installers |
| [docs/regels.md](docs/regels.md) | The rules of the game, in words |
| [docs/kern.md](docs/kern.md) | How the rules are built, and what belongs in the core |
| [docs/spelontwerp.md](docs/spelontwerp.md) | What the game wants to be: the evening, the trees, the levels |
| [docs/design.md](docs/design.md) | The art direction. Read it before you change anything a player sees. |
| [docs/wereld.md](docs/wereld.md) | The world, its korpsen and its spirits |
| [docs/werkplaats.md](docs/werkplaats.md) | The editor in the game, and its files |

Levels, waves, towers, classes, both trees, the lesson, the campaign and the
music are documents in `wereld/`: text that the editor in the game opens, and
that reads well in any other. Most changes need no code.

What is missing: there is one campaign, playing through Steam is new and hardly
tried, and when the host leaves the session ends. The full list is in [docs/maken.md](docs/maken.md#not-there-yet).

## Licence

De Twaalf Werken Licentie, in [LICENSE.md](LICENSE.md). Playing is free;
copying and changing the game has conditions. The work of others in here keeps
its own licence.
