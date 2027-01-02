# The workshop

For who uses or changes the editor in which Colvekerels is made: levels, prefabs, music and rules, by people and agents together, in the game itself.
This is also the contract between its parts; when a part needs something else than what stands here, change it here first.

## What it is

- **One document.** All levels, prefabs, tracks, rules and notes are one shared document. The host of a session owns it. Everybody asks it things and
  changes it with the same requests: the screen of a person, a friend over the network, an agent over MCP, a test.
- **A mode of the game.** The workshop is a ruleset, `--ruleset=werkplaats`. Play takes everyone to the match and back.
- **Text files in git.** The document is the folder `wereld/`. A line that nobody changed stays as it was, to the byte, with its comments.
- **Code is written outside**, in the editor of your choice.
- **Who is in a session may do everything.** A session of the workshop is by invitation; who joins a match does not get these rights.

Not in it: loops and conditions in a prefab, a thing that inherits from another (only [kinds](#kinds) do), changing something inside a prefab from outside it, and an editor for code.

## The folder

```
wereld/
  soorten.slarp                     every kind of thing, with its numbers
  modellichten.slarp                the lights that come along with a model
  notities.slarp                    the notes; made with the first one
  thuis/      korpshuis  proefbaan  muziekkamer, and the beach behind the menu
  waarden/    what is the same in every level: strokes, balls, towers, spirits, classes, voices
  stukken/    the tracks
  veldtochten/wiron/                veldtocht  duinen  stroe  wiron
```

A thing lives in one place. The name of a file is its path in `wereld/` without `.slarp`: `veldtochten/wiron/stroe`.
[Where to change what](maken.md#where-to-change-what) says what is in which.

## How a file is written

It is Slarp's own notation, so a program can read and change it as data. There is one rule for everything:

```
thing      = ( kind "name"? key value key value ... thing thing ... )
definition = ( prefab|level|track|campaign|kind|note  name  [ key default ... ]?  key value ...  thing ... )
value      = number | true | false | "text" | word | [ value ... ]
```

First the keys, then the things in it. `;` begins a comment, to the end of the line.

```clojure
(prefab yard [strength 3.0]
  (model model boerderij_lang    at [0 0 0])
  (model model boerderij_schuur  at [11 0 4]  yaw 90)   ; the barn looks at the farm
  (vuurlicht "Bij de deur"  at [5 2 8]  light_energy strength)
  (vuurlicht                at [-5 2 8]))
```

- **A name** is optional, and unique among its neighbours. A thing that gets a note gets a name.
- **Where it stands**: `at [x y z]` in metres, `yaw` in degrees, `turn [x y z]` in degrees when it leans as well (then without `yaw`: it turns around Y,
  then X, then Z), `scale` a number or `[x y z]`, and `basis [9 numbers]` only when nothing else can say it. What is not there is zero, or 1 for `scale`.
  No kind has a number of its own with one of these names.
- **A line** is `way [[x y z] ...]`: a smooth line through these points. `curve [[x y z, in, out] ...]`, nine numbers a point, is for a line with handles
  of its own.
- **A key that is not there** has the value that its kind gives it. Do not write a default out.
- **A word** as a value is a choice or the name of something: a model, a track, a spirit. The name of a model is its file name without folder and ending.
  When the prefab around it has a number with that name, the word stands for that number.

### Prefabs

1. One file is one prefab: its named numbers on top, its parts below. It may hold other prefabs, as deep as you like. One that holds itself is refused.
2. From outside only its named numbers can be set, and where it stands. Need more? Give it a number, or make a copy.
3. A level is a prefab too, with rules and a story.
4. Its name is a kind like any other: `(yard at [40 0 10] strength 7.0)`.

### A level

```clojure
(level stroe
  (story  title "Stroe"  place "Een terp op het eiland Wiron" ...)
  (rules                                 ; the modules of the match
    (kolvers)
    (golven  eb_seconds 45.0
      (golf "Geritsel op de dijk"  hp_scale 1.4
        (groep  kind nekker  count 9  interval 1.6)))
    (muziek  track windeken))
  (place                                 ; what stands in the world
    (veennacht)
    (map "Land"
      (heuvel "Westdonk"  at [-46 0 -9]  radius 12.5  height 1.7))))
```

`map` is a folder: a thing without anything of its own. The kinds decide what may be in what.

### Kinds

`wereld/soorten.slarp` is the one list of them. The inspector, the check of a file, the tools of an agent and the defaults of the game all come from it.

```clojure
(kind dijk  group grond  placed true  line true  help "A dike along a line, with a flat crest."
  (number crest  default 5.0  from 0.5  to 40.0  step 0.1  unit "m"  help "How wide the top is.")
  (switch firm   default false  help "...")
  (choice meets  of [add highest level]  default highest  help "...")
  (text label    default "")
  (ref model     to model)
  (list points   of number))
```

`group` says where the editor lists it, `placed` that it stands somewhere, and `line` that it is drawn as one. `named` things are known by their name, as
an entry of `waarden/` is. `in [...]` says in which kinds or groups a kind may stand; without it, anywhere. A `ref` may be the name of any thing of that
kind or a word of the list with that name in the kind `namen`: models, letters, sounds.

`like K` gives a kind the keys of `K` too, a kind that stands above it in the file. It then says only what differs: a key with another default, or keys
that `K` does not have. What a line does not say of a key (`from`, `to`, `step`, `unit`, `help`) comes from the line of `K`. So every hour is `like nacht`
and every tower `like bouwbaar`, and a key that all of them need is one line:

```clojure
(kind ochtend  group uur  like nacht
  (number ambient  default 1.0)
  (list sun_colour  default [0.92 0.88 0.8]))
```

A file whose name begins with `soorten` is a list of kinds too, such as `stukken/soorten_stukken`. A new kind only shows something when the code reads it: see
[Building a level](maken.md#building-a-level) for a piece, and [How to make a new module](maken.md#how-to-make-a-new-module).

## Requests

A request is one JSON object, the answer is one too. Who asks is not in the request: whoever passes it on says so, so that nobody can pose as
somebody else.

Every answer has `"ok"`, `"rev"` (the number of the last change), and `"why"` when `ok` is false.

| Request | Gives |
| --- | --- |
| `{"do":"look"}` | `files`: path, kind and name of each file; `broken`: those that cannot be read; `problems` |
| `{"do":"look","at":A,"deep":N}` | `thing`: `{"id","kind","name","at","keys":{...},"parts":[...]}`; `deep` is how many levels of parts, 0 for none, all if left out |
| `{"do":"text","at":A}` | `text`: as it stands in the file, `from` and `to`: its place in there. With `"loose":true` the text as if it began its line, to put it somewhere else |
| `{"do":"made","at":A}` | `thing`, with prefabs filled in: every prefab that is used has the parts it makes, and every word that stood for a number is that number |
| `{"do":"kinds"}`, `{"do":"kinds","kind":K}` | `kinds`: as in `soorten.slarp`, and the prefabs with their numbers |
| `{"do":"levels","own":[PATH,...],"changed":[PATH,...]}` | What can be played. `campaigns`: each with `name`, `title`, `at` (its file), `source`, its `hub` and its chapters (`levels`); and `levels`: those that are in no campaign. A level has `at`, `called` (what its match is called), `source`, and `ready`, or `why` nobody can play it. `source` is `game`, `own` or `changed`: the document does not know whose a file is, so who asks says it. What is changed is there twice when the game has it [beside its own](#your-own-folder): with the same `at`, and another `called` |
| `{"do":"uses","of":NAME}` | `places`: every thing that uses this prefab, model or track |
| `{"do":"change","on":REV,"note":N,"why":"...","ops":[...]}` | `set`: its number, `ids`: of what it made |
| `{"do":"undo"}`, `{"do":"undo","set":N}`, `{"do":"undo","note":N}` | `set`: undo is a change too |
| `{"do":"redo"}` | `set`: puts back what you took back last. Refused, like undo, when somebody changed the same since, and when you changed something else after your undo |
| `{"do":"undone","sets":[N,...]}` | `undone`: which of these changes are taken back now, by whoever did it |
| `{"do":"since","rev":R}` | `sets`: number, who, note, why, and `touched`: the ids and files of what is new or other, and `gone` |
| `{"do":"notes","state":S}` | `notes` |
| `{"do":"note","at":A,"text":"...","strokes":[[x,y,z,r],...],"bars":[from,to],"parts":[...],"key":K}` | `note`: its number |
| `{"do":"reply","note":N,"text":"...","state":S}` | |

**An address** (`A`) is `"veldtochten/wiron/stroe:place/Land/Westdonk"`: a file, and the names (or, for what has no name, the kind and its number among
its neighbours of that kind, `heuvel.2`) on the way to it. Or it is an id: a number. An id belongs to one thing for as long as the document is open,
whatever happens around it, and is never used again.

**The things that a change can do** (`ops`):

| | |
| --- | --- |
| `{"op":"set","at":A,"key":K,"value":V}` | `null`: back to the default |
| `{"op":"name","at":A,"name":"..."}` | |
| `{"op":"add","in":A,"index":I,"text":"(heuvel ...)"}` | without `index`: at the end |
| `{"op":"remove","at":A}` | |
| `{"op":"move","at":A,"in":B,"index":I}` | |
| `{"op":"copy","at":A,"in":B,"index":I}` | the same thing once more, with all that is in it. Without `in`: right behind it. A name that is taken there gets the next free number: `Westdonk2` |
| `{"op":"copy","path":P,"to":Q}` | a whole file once more, called as its new path says |
| `{"op":"paste","in":A,"index":I,"text":"(heuvel ...) (dijk ...)"}` | one or more things from a text of somebody else. A name that is taken there gets the next free number |
| `{"op":"group","at":[A,...],"kind":K,"name":"..."}` | puts these things, which stand beside each other, in one new thing of kind `K` (`map` when left out), where the first of them stood |
| `{"op":"prefab","at":[A,...],"path":P}` | makes a new prefab file of these things and puts one use of it in their place. The middle of its footprint on the ground is its origin, so nothing moves in the world |
| `{"op":"rename","path":P,"to":Q}` | another path for a file. When the last word of the path is the name of what it defines, that changes too, with every place that uses it |
| `{"op":"file","path":P,"text":"(prefab ...)"}` | a new file, or all of an old one |
| `{"op":"unfile","path":P}` | refused as long as something uses it |

- **All or nothing.** One op that is refused refuses the change, and says why: an unknown kind or key, a value outside `from` and `to` or of the wrong
  sort, a name that is taken, a word that nothing is called, a prefab in itself. A change has at most 10,000 ops.
- **For people the last one wins**, per key. `on` is for agents: when something that the change touches is newer than that revision, it is refused, and the
  agent looks again.
- **Undo** takes back a whole change, or all changes of a note from the last to the first. When somebody else has changed the same key since, it is
  refused and names them.
- **From outside.** A file that was changed on disk comes in as a change by `file`. What is the same thing keeps its id.
- **The same requests in the same order give the same document**, ids too. So a peer that has the document at a revision follows by doing the same
  requests.

## Notes

A note is work for someone, at a place: on a thing, on one of its numbers (`key`), on a painted stroke (`strokes`, points with a radius, in the world), or
on bars and parts of a track. Its state is `open`, `taken`, `done` or `closed`; it has replies. A change that carries its number belongs to it: you see all of
it at once, and undo it at once.

## The screen

A tool, not a page of the game: calm, and no more on it than you need at that moment.

- **Words are English, the ones every editor uses**: Undo, Play, Search, Inspector, Notes, Timeline, Position, Rotation, Scale. No translations, no puns. A
  number is called what it is called in its kind, with a capital and spaces. Names in the document are data and stay as they are.
- **The world, or the sheet of a track, fills the window.** All else floats over it as frosted glass and is no larger than what is in it, so what you
  make stays in the middle.
- **At the top left** where you are (Campaigns / Wiron / Stroe) and the sign of the tree; **at the top right** who is there, Undo, the signs that show or
  hide a pane, and Play, with the difficulty beside it where the campaign has some. **Left** the tree with a search field and the plus of Add: Home,
  Campaigns, Library, Tracks, and Numbers, what is the same in every level: towers, spirits, strokes, classes. **Right** one pane with three tabs,
  Inspector, Notes and Agent. **Below** one bar with the tools for the world, or what plays the track. The timeline is only for a file with waves, and
  hidden until you ask for it.
- **What is not needed is not there.** Groups of numbers that are all at their default are folded. A field to write in appears when you ask for it. Help,
  reset and keys show on hover. A refusal is one short message that goes away.
- **It looks like a tool**, not like the game: the paper with its old letters is for players. How that looks, and what makes it, is a toolkit of its own
  that any program in Slarp can use: [The toolkit](ui.md).
- **Bright colours are for few things.** Koi is where you change something: the field you are in, and a dot at each number that is not its default. Gold is
  what you hold, and the keys. Lily is what does something: Play, Add. Sky is a word from a list. All the rest is water.
- **An area for a note**: Add note, then Paint area, and drag over the ground. The stroke goes with the note as `strokes`, so an agent knows where you
  mean. A note without a choice is about the file.

| Keys | |
| --- | --- |
| Ctrl or Cmd with B, R, J | Show or hide the tree, the right pane, the timeline |
| Ctrl or Cmd with F, L | Search; ask the agent |
| W, E, R | Move, turn, scale |
| F, G | Frame what is chosen; drop it on the ground |
| Right button held | Fly: W A S D, E and Q for up and down, Shift for faster, the wheel for the speed |
| Middle button, or Alt with the left one | Turn around what you look at. The wheel comes nearer |
| F8 | Back from a match that you tried |

## Making things

What a person can do with the mouse and the keys. All of it is one change each, by the requests above, so an agent and a friend can do and see the
same.

- **Choose** one thing, or more: Shift in the tree takes all in between, Ctrl or Cmd one more or one less, and Shift in the world one more. Or drag a box
  in the world. With more than one chosen the inspector shows the numbers that they have together, a dash where they differ, and a change goes to all
  of them. What is chosen last is the one that the camera and the handles look at. A double click on a prefab opens its file.
- **Add** (the plus in the bar, or `A` in the world) opens one list with a search field: the kinds and prefabs that may stand in the chosen part, the
  models and the spirits, each with its line of help and, for what has a shape, a small picture. What stands in the world hangs on the pointer until
  you put it down; R or the wheel turns it, and Shift goes on with another. A line gets a point with each click: Enter ends it, Backspace takes the last
  point away. What has no place (a wave, a rule, an act) is made at once and chosen.
- **Duplicate** Ctrl/Cmd+D, **Copy, Cut, Paste** Ctrl/Cmd+C, X, V (as text in the notation, so it can go to another file or a chat), **Delete** Delete or
  Backspace, **Group** Ctrl/Cmd+G, **Make prefab** in the menu. **Undo** Ctrl/Cmd+Z, **Redo** Ctrl/Cmd+Shift+Z.
- **Drag in the tree** puts a thing in another part or in another order. A place that the kind does not allow does not light up.
- **A menu** on the right button, in the tree and in the world, has what can be done with what is under it. It is a shorter way to the same.
- **Files**: New (level, prefab, track, campaign) in a folder of the tree, Rename, Duplicate, Delete. A new level is not empty: it has an hour, ground, a
  path, one gate and one wave, so that Play works at once. A new track has one act, one phrase and two parts, and sounds at once.
- **The world** has a small bar below: Move, Rotate, Scale, and the grid with its step.

## Gameplay

The timeline shows the waves of a level, one after the other, with the groups in them on rows, a row for each lane, and between them the seconds of rest.
In an attack a wave is what one nest sends, the lightest nest first, and last comes what the end brings. Choose one to see its numbers in the inspector.

- Drag a group to another moment, another lane or another wave.
- Drag the end of a group for how many come, with Shift for how far apart.
- Drag a wave to put it behind another one.
- **Add group** puts one behind the last of the chosen wave, **Add wave** a wave behind the chosen one, as tough as that. Both begin with the spirit
  that was there.

Nothing changes until you let go, and then it is one step for Undo; Escape leaves it as it was. The head counts from the document: how many spirits come
for one player, and how long it takes at the least. Under the waves are the acts of the track that belongs to the level, on the same line of time, so that
you see which music a wave gets.

`rules` in the tree holds the modules of the match. They are added and changed like any other thing. Play goes to the match with everybody, on the
difficulty that is chosen beside it, and F8 comes back to the same file and the same place. From a file of Numbers, Play goes to the level that was open
before it, so a tower can be changed and tried again at once. How to balance with this is in [Balancing](maken.md#balancing). Not there yet: the numbers of a match that was tried, next to the plan (which wave was lost, and where the spirits came
through).

## The music sheet

A track opens in place of the world, on dark water; the tree, the inspector, notes and undo are the same ones. The bar below plays it: Play, Loop and three
sliders. What the parts of a track mean is in [The music](maken.md#the-music).

- **On top** the acts with their phrases as blocks. Choose one to see it below.
- **The phrase**: bars from left to right, with their chords over them; the lines and the parts that play them from top to bottom. A part shows its notes
  on a grid of pitch and time; a drum shows hits.
- **Notes**: click to add one, drag to move it in time or pitch, drag its end to make it longer, Delete to take it away. The sheet changes the text of that
  bar and nothing else (`slarp/notatie/`). What a pattern makes (`x(3,8)`, `<5 6>`) is changed through its word, and the sheet says so. The text of a bar
  can also be typed.
- **Sound**: Space plays from the chosen bar and stops. It plays with the instruments and the conductor of the game, so what you hear is what a match
  gives; a line runs along. Three sliders are the three numbers of the match (progress, pressure, rest). Loop goes round in the chosen bars. A part has mute
  and solo; they are for this person and not in the document. A change is heard at the next bar.
- **A note for an agent**: choose bars and parts, then Add note. It goes with `bars` and `parts`.

## Agents in the game

An agent does what a person does, by the same requests: the panels, the start menu and the tools of an agent all ask the same document and the same game.
It gets them from a server for the Model Context Protocol. An installed game has that beside it, so nobody needs this project:

```sh
claude mcp add colvekerels -- /usr/lib/colvekerels/colvekerels-mcp                                         # Arch Linux
claude mcp add colvekerels -- /Applications/Colvekerels.app/Contents/Resources/colvekerels-mcp             # macOS
```

It works in [your own folder](#your-own-folder), over the levels of the game: what it makes or changes is written there and nowhere else, and the game has
it at once. On Windows there is no server yet. In the project it is a script (`tools/werkplaats_mcp.slarp`), for `wereld/` itself, or with `--eigen` behind it
for your own folder.

**Where a request is done**, as the agent hears in `where`:

| | |
| --- | --- |
| `game`, in the editor | You have the editor open on that folder: every request goes to it, by a door for this computer only (`.werkplaats/deur.json`). A change is live, and one for the undo of everybody |
| `game`, outside it | The game runs, in its start menu or in a match. The document is that of the files then, and the agent can go into a level (`play`), and see what is on your screen |
| `hidden` | No game is open that lets agents in, or the agent says `hidden`: the server starts one that nobody sees, in the editor on the same folder. So an agent can look at its work and play it while you do something else. It keeps nothing, makes no sound, and stops with the agent |
| `files` | All that needs no game |

These tools need a game, and the first two begin a hidden one when there is no other:

| Tool | Gives |
| --- | --- |
| `picture` | a picture from a place that the agent says: around a thing (`at`), from above, or from `eye` to `look`; also of the painted area of a note. No panels, no handles. Without a place it is the open file in the editor, and what is on the screen in a match and in the menu |
| `play`, `stop` | a match of a level, and its end. In the editor everybody goes along; outside it the agent takes the way of **Kies een veld** in the start menu |
| `state` | of a match that runs: who began it, wave, lives, what came through, and how long a frame takes; afterwards how the last one went. `errors`: what went wrong in the game since that match began |
| `see` | what the person has open and chosen, and where they look |

`levels` needs none: it is the list that the start menu has too, with whose each level is and why one cannot be played.

What an agent does not do:

- **It never ends what a person began.** Outside the editor it can stop or replace only a match that an agent began. While you play, or play with somebody
  else, it is refused, and it can go on in a hidden game.
- **It does not come in unasked, and not unseen.** The game says who came in, and who opened a level for you.
- **It writes in one folder**, that of the document. A path or a link that leads out of it is refused.

What the server promises, so that an agent does not go wrong by guessing:

- An argument that a tool does not have is refused, and then nothing was done.
- Every tool says whether it only reads, and whether it can take something away.
- A change of several ops is one change: all of it or none, and refused when somebody else was newer.
- After a change an agent looks: `look` for the numbers, `picture` for how it stands.
- What is long is short first (`kinds`), and whole when one of it is asked.

**One switch says whether agents may join**, for the whole game: `Agents` in the corner of the start menu, and `Agents may join` in the editor, in the list of
who is here. It is on until you turn it off; only a person turns it, and it is kept. Turning it on in the start menu, so off and on again the first time,
puts the line for Claude Code on the clipboard. Off means that the game has no live door: the agents that are in go out, and no other comes in.
`--geen-agenten` and `--agenten` say it for one run, whatever the switch says. A build without `colvekerels-mcp`, as that for Windows, has no switch in its
menu and no door there. It does not guard the folder: who may write the files can still do that
without your game, and in a hidden one of their own.

## An agent beside you

The third tab at the right is a conversation with an agent. You ask, it works in the open document with the tools above, and you see each change where it
lands. Notes stay the way to leave work at a place; this is for work that you want to talk about while it is done.

- **It is your own Claude Code**, with your own account: the game starts the `claude` that is on this computer (`--agent=PATH` takes another) and knows no
  key or password. So it is there for who has the session open, and not on Windows yet. If something is missing, the pane says what.
- **It can do what the tools can, and no more.** It has no terminal and no files, does not read the settings, skills or servers that you have for other
  work, and cannot wait for notes. It has no hidden game: it works where you see it. The switch "Agents may join" holds for it too, and ends its program.
- **It works in your game or not at all.** Its server gets the `document` of the door that it belongs to. When that game is gone, or a second game opened
  the same folder, its requests are refused: on the files, or in the other game, the same number is another change, and Undo would take back the wrong
  one. In the second case, switch "Agents may join" off and on to have the door again.
- **It knows what you have open and chosen**, and which of its changes were taken back: that goes along with each question, so "make this higher" works.
  The question itself is shown as you typed it.
- **What it did is one small line each**, in the words of its change, with **Undo** beside it. That is the undo of the document: when somebody else takes it
  back, or puts it back, the line follows. A refusal says why under the pointer.
- **Ask agent** on an open note gives it that note. It never takes one by itself.
- **Stop** ends its program at once. A line that had no answer yet then says that it may have happened, for nobody knows. The next question goes on in the
  same conversation; **New chat** begins another.
- Nothing is asked again by itself. After an error there is **Try again**, and you press it.

The conversation belongs to the session and not to the screen: it goes on while a match runs, and is gone when the game ends. The document is what is
kept.

## Who may come in

The editor is on the start menu of the game. There you open your own (`wereld/`), or go to that of a friend with an invitation. A session of the editor is
another sort of room than a match: a friend sees in the invitation that it is the editor, and who joins a match never comes in it. Everybody in it may do
everything.

A press on the coloured initials at the top right shows who is here. Who has the session open can also invite a friend there (it puts the invitation on
the clipboard: `editor:KEY@ADDRESS:PORT`, or a code of Steam) and put one out; the old invitation stops working then.

### Your own folder

A game that was installed does not write in its own `wereld/`. It has a second folder over that, `user://wereld/`
([where that is](maken.md#run-and-build-from-source)), with only what is of this person. The editor and every match read the two as one document
(`slarp/boek/wereldboek.slarp`), with one difference: a level or a campaign of the game that you changed does not replace that of the game in a match. Both
can be played, so a level that you changed in an old version stays yours, and the game still has its own:

| In your own folder | Means |
| --- | --- |
| a file with a path that the game does not have | it is added: a level, a prefab, a track, a [campaign](maken.md#a-level-of-your-own) |
| a level or a campaign with the path of one of the game | both are there: **Kies een veld** and the map table have that of the game first, and yours under **Zelf gemaakt**. The editor opens yours |
| any other file with the path of one of the game, such as a track, a prefab or the numbers of a tower | it takes the place of that one, in every level |
| an empty file with the path of one of the game | that one is taken away; a level or a campaign only in the editor |
| a file that cannot be read | is left out, and that of the game counts, if there is one. The map table names it |

The editor saves there, and takes a file away again when it says the same as that of the game. Any program may put files there, also while the game runs.
An update of the game brings all the rest, and never writes there. So a file of the game that you changed stays as you left it, and misses what an update
does to it: take your file away to have the new one in the editor too.

A level that you changed has `eigen/` before its path when it is played: `eigen/veldtochten/wiron/stroe` is yours, and `stroe` that of the game
(`--ruleset`, `called` in an answer to `levels`). Your file has no such folder. Its campaign is there twice as well, as `wiron` and as `eigen/wiron`. The second has
your levels in it and those of the game for the rest, and keeps its own progress. It begins with what you had won in that of the game. Who begins in a hub that
they changed comes back to that one after a chapter; **Alleen spelen** and **Hosten** begin in the hub of the game.

**Whose it is** you can see everywhere: the start menu (**Kies een veld**) and the map table say `van het spel`, `zelf gemaakt` or `zelf veranderd`, and what is
yours has a quill. A campaign of the game counts as changed when you changed one of its files. **Kies een veld** shows only what is yours of it, and the hub to begin in.

**With others** the document of the host counts. A guest gets the campaign, the level, and all else that the host has of their own: tracks, prefabs, kinds,
numbers of a tower (`Wereldboek.pack`). What a guest has in their own folder does not count until they are home again, so nobody plays by other rules than
the rest. The guest reads `van de waard` with what is not of the game. What is no document (a model, a sound) has to be in the game of both.

In the project there is no second folder, and the editor saves in `wereld/`. `--map=FOLDER` names one there too, and `--wereld=FOLDER` plays from exactly
that folder and nothing else.

Versions up to 0.5.1 copied all of `wereld/` to that folder. The first time that a newer one reads it, it takes away what you never changed.

## Between the panels and the middle

`slarp/werkbank/werkbank.slarp` joins them. The panels do not know the world, and the other way round.

| From the panels (`wish`) | Asks |
| --- | --- |
| `{"wish":"choose","ids":[...]}` | the world and the sheet to show these as chosen |
| `{"wish":"place","kind":K,"keys":{...}}` | the world to hang one on the pointer |
| `{"wish":"mode","mode":0}`, `{"wish":"grid","metres":0.5,"degrees":15}` | the world for other handles, or another grid |
| `{"wish":"middle","box":[x,y,w,h]}`, when it is another | the world and the sheet to keep to that part of the window |
| `{"wish":"brush"}`, `{"wish":"area","strokes":[...]}` | the world to let the person paint, or to show what was painted |
| `{"wish":"open","path":P}`, `{"wish":"try"}` | for that file; to play this level, or from a file of Numbers the level before it |
| `{"wish":"peil","name":"stormpeil"}` | to play with that difficulty from now on |
| `{"wish":"invite"}`, `{"wish":"out","peer":7}` | the room: an invitation on the clipboard, or that friend goes out |
| `{"wish":"agents","on":false}` | to open or shut the live door |
| `{"wish":"say","text":"...","about":"..."}`, `{"wish":"halt"}`, `{"wish":"new_chat"}` | the agent something, to stop, or to begin again |

| From the middle | Tells the panels |
| --- | --- |
| `Kamer.chosen!` | what was chosen there |
| `Kamer.mode!` | which handles are out, so which button is down |
| `Kamer.painted!` | the strokes, or the bars and parts: a note about it begins |
| `Kamer.menu!` | the right button was pressed there: the menu |
| `Kamer.refused!` | why something did not happen |

`Panelen.peilen!` says which difficulties there are for the open level, and which one Play takes: `{"peilen":[{"name","label"}],"peil"}`.

`Panelen.people!` says who is here: a row of `{"name", "colour", "tag", "peer", "out"}` for each, whether this person may invite, whether agents may join (1,
0, or -1 where there is no switch), and why there is no agent to ask on this computer, or "".

The conversation is a class of its own, `slarp/werkplaats/scherm/gesprek.slarp`, because it has to outlive the screen. `slarp/werkbank/gesprek.slarp` starts the
program of the agent, passes its lines on and stops it.

What is framed stands in the middle of the part that the panels leave free, so the camera is shifted. Ask the eye of the world
(`slarp/werkbank/oog.slarp`) for the direction of a pixel, and do not work it out from the window.

## Where the code is

| Folder | Holds | Library, class |
| --- | --- | --- |
| `slarp/werkplaats/` | The document: reading, changing, undoing, notes, the requests | `werkplaats`, `SlarpWorkshop` |
| `slarp/werkplaats/scherm/` | The panels: fields, tree, timeline. Input in, a list to draw and requests out. The conversation with an agent | `scherm`, `SlarpWorkshopScreen` and `SlarpWorkshopTalk` |
| `slarp/werkplaats/greep/` | The handles in the world, and the brush | `scherm`, `SlarpWorkshopGrips` |
| `slarp/werkplaats/muziek/` | The music sheet: the same way as the panels | `muziekblad`, `SlarpWorkshopSheet` |
| `slarp/notatie/` | The notation of music: reading, changing a bar, the notes that it gives | in the sheet, and in the core |
| `slarp/ui/` | The toolkit that both draw with | |
| `slarp/werkbank/` | The shell, in the program: the session and the files (`kamer.slarp`), the world with its camera and mouse (`wereld.slarp`), the panels, the sheet, the live door (`agentdeur.slarp`) and what an agent can ask of a game (`agentwerk.slarp`) | |
| `tools/werkplaats_mcp.slarp` | The server for agents, `colvekerels-mcp` in an installed game | |

The libraries do not include the core, and the core does not include them. The rules of [kern.md](kern.md) hold: numbers and bytes in and out, a library never
calls out, the same calls give the same answers, one door per part (`deur.slarp`), and each part has its `*_test.slarp`.

The whole editor is played with real presses on a bench without a window, `slarp/spel/proefbank.slarp`: `tests/alles.slarp werkbank/` runs those tests.
The one for the conversation has a stand-in for the agent (`tests/nep_agent.slarp`). `tests/werkplaats_snelheid.slarp` measures how fast a level opens and
changes.
