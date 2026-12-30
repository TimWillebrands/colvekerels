# The workshop

For who builds or changes the environment in which Colvekerels is made: levels, prefabs, music and
rules, by people and agents together, in the game itself. It takes the place of Godot's editor. This
is the contract between its parts; when a part needs something else than what stands here, change it
here first.

## What it is

- **One document.** All levels, prefabs, tracks, rules and notes are one shared document. The host of
  a session owns it. Everybody asks it things and changes it with the same requests: the screen of a
  person, a friend over the network, an agent over MCP, a test.
- **A mode of the game.** The workshop is a ruleset. "Try it" takes everyone to the match and back.
- **Text files in git.** The document is the folder `wereld/`. A line that nobody changed stays as it
  was, to the byte, with its comments.
- **Code is written outside**, in the editor of your choice, and loads again when it is saved.
- **Who is in a session may do everything.** A session of the workshop is by invitation; who joins a
  match does not get these rights.

Not in it: loops and conditions in a prefab, inheritance, changing something inside a prefab from
outside it, and an editor for code.

## The folder

```
wereld/
  soorten.slarp                     every kind of thing, with its numbers
  notities.slarp                    the notes
  thuis/      korpshuis  proefbaan  muziekkamer
  kist/       the prefabs that everything may use
  stukken/    the tracks
  veldtochten/wiron/                veldtocht  duinen  stroe  wiron, and what only this campaign uses
```

A thing lives in one place. The name of a file is its path in `wereld/` without `.slarp`:
`veldtochten/wiron/stroe`.

## How a file is written

It is Slarp's own notation, so a macro can compile it as it stands, and a program can read and change
it as data. There is one rule for everything:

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
  (lamp "Bij de deur"  at [5 0 8]  strength strength)
  (lamp                at [-5 0 8]))
```

- **A name** is optional, and unique among its neighbours. A thing that gets a note gets a name.
- **Where it stands**: `at [x y z]` in metres, `yaw` in degrees, `turn [x y z]` in degrees when it
  leans as well (then without `yaw`; the order is that of Godot, YXZ), `scale` a number or `[x y z]`,
  and `basis [9 numbers]` only when nothing else can say it. What is not there is zero, or 1 for
  `scale`. No kind has a number of its own with one of these names.
- **A line** is `way [[x y z] ...]`: a smooth line through these points, with the handles that
  `levels/duinen/bouwkist.slarp` gives them. `curve [[x y z, in, out] ...]`, nine numbers a point,
  is for a line with handles of its own.
- **A key that is not there** has the value that its kind gives it. Do not write a default out.
- **A word** as a value is a choice or the name of something: a model, a track, a spirit. The name of
  a model or scene is its file name without folder and ending. When the prefab around it has a number
  with that name, the word stands for that number.

### Prefabs

1. One file is one prefab: its named numbers on top, its parts below. It may hold other prefabs, as
   deep as you like. One that holds itself is refused.
2. From outside only its named numbers can be set, and where it stands. Need more? Give it a number,
   or make a copy.
3. A level is a prefab too, with waves, a track and a story.
4. Its name is a kind like any other: `(yard at [40 0 10] strength 7.0)`.

### A level

```clojure
(level stroe
  (story  title "Stroe"  place "Een terp op het eiland Wiron" ...)
  (rules                                 ; the modules of the match, in their order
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

`map` is a folder: a thing without anything of its own. A place may have more or less inside; the
kinds decide what may be in what.

### Kinds

`wereld/soorten.slarp` is the one list of them. The inspector, the check of a file and the tools of an
agent all come from it.

```clojure
(kind dijk  group grond  help "A dike along a line, with a flat crest."
            shell "res://bouwdoos/dijk.gd"  node "Path3D"  line true
  (number crest  default 5.0  from 0.5  to 40.0  step 0.1  unit "m"  help "How wide the top is.")
  (switch firm   default false  help "...")
  (choice meets  default highest  of [add highest level]  help "...")
  (text label    default "")
  (ref model     to model)
  (list points   of number))
```

`shell` and `node` tell the Godot shell what to make; they go when Godot goes. As long as the numbers
of a piece are exports of a GDScript, `tools/schrijf_soorten` writes this file from them, and a test
fails when the two differ. A kind that has no GDScript is written by hand, in the same file.

A file whose name begins with `soorten` is a list of kinds too, such as `stukken/soorten_stukken`.
`in [...]` says in which kinds or groups a kind may stand; without it, anywhere.

## Requests

A request is one JSON object, the answer is one too. Who asks is not in the request: whoever passes it
on says so (`SlarpWorkshop.answer(who, request)`), so that nobody can pose as somebody else.

Every answer has `"ok"`, `"rev"` (the number of the last change), and `"why"` when `ok` is false.

| Request | Gives |
| --- | --- |
| `{"do":"look"}` | `files`: path, kind and name of each file |
| `{"do":"look","at":A,"deep":N}` | `thing`: `{"id","kind","name","at","keys":{...},"parts":[...]}`; `deep` is how many levels of parts, 0 for none, all if left out |
| `{"do":"text","at":A}` | `text`: as it stands in the file, `from` and `to`: its place in there. With `"loose":true` the text as if it began its line, to put it somewhere else |
| `{"do":"made","at":A}` | `thing`, with prefabs filled in: every prefab that is used has the parts it makes, and every word that stood for a number is that number |
| `{"do":"kinds"}`, `{"do":"kinds","kind":K}` | `kinds`: as in `soorten.slarp`, and the prefabs with their numbers |
| `{"do":"uses","of":NAME}` | `places`: every thing that uses this prefab, model or track |
| `{"do":"change","on":REV,"note":N,"why":"...","ops":[...]}` | `set`: its number, `ids`: of what it made |
| `{"do":"undo"}`, `{"do":"undo","set":N}`, `{"do":"undo","note":N}` | `set`: undo is a change too |
| `{"do":"redo"}` | `set`: puts back what you took back last. Refused, like undo, when somebody changed the same since, and when you changed something else after your undo |
| `{"do":"undone","sets":[N,...]}` | `undone`: which of these changes are taken back now, by whoever did it |
| `{"do":"since","rev":R}` | `sets`: number, who, note, why, and `touched`: the ids and files of what is new or other, and `gone` |
| `{"do":"notes","state":S}` | `notes` |
| `{"do":"note","at":A,"text":"...","strokes":[[x,y,z,r],...],"bars":[from,to],"parts":[...],"key":K}` | `note`: its number |
| `{"do":"reply","note":N,"text":"...","state":S}` | |

**An address** (`A`) is `"veldtochten/wiron/stroe:place/Land/Westdonk"`: a file, and the names (or, for
what has no name, the kind and its number among its neighbours of that kind, `heuvel.2`) on the way to
it. Or it is an id: a number. An id belongs to one thing for as long as the document is open, whatever
happens around it, and is never used again.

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

- **All or nothing.** One op that is refused refuses the change, and says why: an unknown kind or key,
  a value outside `from` and `to` or of the wrong sort, a name that is taken, a word that nothing is
  called, a prefab in itself.
- **For people the last one wins**, per key. `on` is for agents: when something that the change touches
  is newer than that revision, it is refused, and the agent looks again.
- **Undo** takes back a whole change, or all changes of a note from the last to the first. When
  somebody else has changed the same key since, it is refused and names them.
- **From outside.** A file that was changed on disk comes in as a change by `file`. What is the same
  thing keeps its id.
- **The same requests in the same order give the same document**, ids too. So a peer that has the
  document at a revision follows by doing the same requests.

## Notes

A note is work for someone, at a place: on a thing, on one of its numbers (`key`), on a painted
stroke (`strokes`, points with a radius, in the world), or on bars and parts of a track. Its state is
`open`, `taken`, `done` or `closed`; it has replies. A change that carries its number belongs to it:
you see all of it at once, and undo it at once.

## The screen

A tool, not a page of the game: calm, and no more on it than you need at that moment.

- **Words are English, the ones every editor uses**: Undo, Play, Search, Inspector, Notes, Timeline,
  Position, Rotation, Scale. No translations, no puns. A number is called what it is called in its
  kind, with a capital and spaces. Names in the document are data and stay as they are.
- **The world, or the sheet of a track, fills the window.** All else floats over it as frosted glass
  and is no larger than what is in it, so what you make stays in the middle.
- **At the top left** where you are (Campaigns / Wiron / Stroe) and the sign of the tree; **at the top
  right** who is there, Undo, the signs that show or hide a pane, and Play. **Left** the tree with a search
  field and the plus of Add: Home, Campaigns, Library, Tracks. **Right** one pane with three tabs, Inspector,
  Notes and Agent. **Below** one bar with the tools for the world, or what plays the track. The timeline is only
  for a file with waves, and hidden until you ask for it.
- **What is not needed is not there.** Groups of numbers that are all at their default are folded. A
  field to write in appears when you ask for it. Help, reset and keys show on hover. A refusal is one
  short message that goes away.
- **It looks like Slarp OS**, not like the game: the paper theme with its old letters is for players.
  How that looks, and what makes it, is a toolkit of its own that any program in Slarp can use:
  [The toolkit](ui.md). The panels have their own state and their own keys, and draw with its layers
  (`looks.slarp`, `sheet.slarp`, `motion.slarp`, `typing.slarp`).
- **Bright colours are for few things.** Koi is where you change something: the field you are in, and
  a dot at each number that is not its default. Gold is what you hold, and the keys. Lily is what does
  something: Play, Add. Sky is a word from a list. All the rest is water.
- **Keys**: Ctrl or Cmd with B, R and J for the tree, the right pane and the timeline, with F to search,
  with L to ask the agent and with Z to undo.
  Those that make things are below. In the world W, E and R move, turn and scale, F frames what is chosen, G drops it
  on the ground, and with the right button held you fly.
- **An area for a note**: Add note, then Paint area, and drag over the ground. The stroke goes with the
  note as `strokes`, so an agent knows where you mean. A note without a choice is about the file.

## Making things

What a person can do with the mouse and the keys. All of it is one change each, by the requests
above, so an agent and a friend can do and see the same.

- **Choose** one thing, or more: Shift in the tree takes all in between, Ctrl or Cmd one more or one
  less, and Shift in the world one more. With more than one chosen the
  inspector shows the numbers that they have together, a dash where they differ, and a change goes to all of them. What is
  chosen last is the one that the camera and the handles look at.
- **Add** (the plus in the bar, or `A` in the world) opens one list with a search field: the kinds and
  prefabs that may stand in the chosen part, the models and the spirits, each with its line of help
  and, for what has a shape, a small picture. What stands in the world hangs on the pointer until you
  put it down, and Shift goes on with another. What has no place (a wave, a rule, an act) is made at
  once and chosen.
- **Duplicate** Ctrl/Cmd+D, **Copy, Cut, Paste** Ctrl/Cmd+C, X, V (as text in the notation, so it can go to
  another file or a chat), **Delete** Delete or Backspace, **Group** Ctrl/Cmd+G, **Make prefab** in the
  menu. **Undo** Ctrl/Cmd+Z, **Redo** Ctrl/Cmd+Shift+Z.
- **Drag in the tree** puts a thing in another part or in another order. A place that the kind does not
  allow does not light up.
- **A menu** on the right button, in the tree and in the world, has what can be done with what is under
  it. Nothing is only there: it is a shorter way.
- **Files**: New (level, prefab, track, campaign) in a folder of the tree, Rename, Duplicate, Delete.
  A new level is not empty: it has an hour, ground, a path, one gate and one wave, so that Play works
  at once. A new track has one act, one phrase and two parts, and sounds at once.
- **The world** has a small bar below: Move, Rotate, Scale, and the grid with its step.

## Gameplay

The timeline shows the waves of a level, one after the other, with the groups in them on rows, a row
for each lane. Choose one to see its numbers in the inspector.

- Drag a group to another moment, another lane or another wave.
- Drag the end of a group for how many come, with Shift for how far apart.
- Drag a wave to put it behind another one.
- **Add group** puts one behind the last of the chosen wave, **Add wave** a wave behind the chosen one,
  as tough as that. Both begin with the spirit that was there.

Nothing changes until you let go, and then it is one step for Undo; Escape leaves it as it was. The head
counts from the document: how many spirits come for one player, and how long it takes at the least.
Under the waves are the acts of the track that belongs to the level, on the same line of time, so that
you see which music a wave gets.

`rules` in the tree holds the modules of the match. They are added, ordered and changed like any other
thing. Play goes to the match with everybody, F8 comes back to the same file and the same place. Not there
yet: the numbers of a match that was tried, next to the plan (which wave was lost, and where the spirits
came through).

## The music sheet

A track opens in place of the world, on dark water; the tree, the inspector, notes and undo are the same
ones. The bar below plays it: Play, Loop and three sliders.

- **On top** the acts with their phrases as blocks. Choose one to see it below.
- **The phrase**: bars from left to right, with their chords over them; the lines and the parts that
  play them from top to bottom. A part shows its notes on a grid of pitch and time; a drum shows hits.
- **Notes**: click to add one, drag to move it in time or pitch, drag its end to make it longer, Delete
  to take it away. The sheet changes the text of that bar and nothing else (`slarp/notatie/`). What a
  pattern makes (`x(3,8)`, `<5 6>`) is changed through its word, and the sheet says so. The text of a bar
  can also be typed.
- **Sound**: Space plays from the chosen bar and stops. It plays with the instruments and the conductor
  of the game, so what you hear is what a match gives; a line runs along. Three sliders are the three
  numbers of the match (progress, pressure, rest). Loop goes round in the chosen bars. A part has mute
  and solo; they are for this person and not in the document. A change is heard at the next bar.
- **A note for an agent**: choose bars and parts, then Add note. It goes with `bars` and `parts`.

## Agents in the game

An agent works with the same requests, on the files or in a game that runs. With a game that has the
same folder open, `tools/werkplaats_mcp.slarp` passes the requests on to it (`.werkplaats/deur.json`), and
its changes are live and one for the undo of everybody. Some tools only work then:

| Tool | Gives |
| --- | --- |
| `picture` | a picture of the open file, from a place that the agent says: around a thing (`at`), from above, or from `eye` to `look`; also of the painted area of a note. No panels, no handles |
| `see` | what the person has open and chosen, and where they look |
| `play`, `stop` | the match from a level, for everybody, and back |
| `state` | of a match that runs: wave, lives, what came through, errors since it began, and how long a frame takes |

What the server promises, so that an agent does not go wrong by guessing:

- An argument that a tool does not have is refused, and then nothing was done.
- Every tool says whether it only reads, and whether it can take something away.
- A change of several ops is one change: all of it or none, and refused when somebody else was newer.
- After a change an agent looks: `look` for the numbers, `picture` for how it stands.
- What is long is short first (`kinds`), and whole when one of it is asked.

**Agents may join** is one switch, in the list of who is here. Off means that the game has no live
door: the agents that are in go out, and the four tools above do not work. It is on when the editor
begins and is not kept. It does not guard the folder: who may write the files can still do that
without the game, and that is not live.

## An agent beside you

The third tab at the right is a conversation with an agent. You ask, it works in the open document with
the tools above, and you see each change where it lands. Notes stay the way to leave work at a place;
this is for work that you want to talk about while it is done.

- **It is your own Claude Code**, with your own account: the game starts the `claude` that is on this
  computer and knows no key or password. So it is there for who has the session open, in the project of
  the game (an exported game does not have the tools), and not on Windows yet. If something is
  missing, the pane says what.
- **It can do what the tools can, and no more.** It has no terminal and no files, does not read the
  settings, skills or servers that you have for other work, and cannot wait for notes. The switch
  "Agents may join" holds for it too, and ends its program.
- **It works in your game or not at all.** Its server gets the `document` of the door that it belongs
  to. When that game is gone, or a second game opened the same folder, its requests are refused: on
  the files, or in the other game, the same number is another change, and Undo would take back the wrong
  one. In the second case, switch "Agents may join" off and on to have the door again.
- **It knows what you have open and chosen**, and which of its changes were taken back: that goes along
  with each question, so "make this higher" works. The question itself is shown as you typed it.
- **What it did is one small line each**, in the words of its change, with **Undo** beside it. That is
  the undo of the document: when somebody else takes it back, or puts it back, the line follows. A
  refusal says why under the pointer.
- **Ask agent** on an open note gives it that note. It never takes one by itself.
- **Stop** ends its program at once. A line that had no answer yet then says that it may have happened,
  for nobody knows. The next question goes on in the same conversation; **New chat** begins another.
- Nothing is asked again by itself. After an error there is **Try again**, and you press it.

The conversation belongs to the session and not to the screen: it goes on while a match runs, and is
gone when the game ends. The document is what is kept.

The exports `agent_model` and `agent_program` of the workshop (`modules/werkplaats/werkplaats.gd`)
choose another model or another path to the program; `--agent=PATH` does the last from the command line.

## Who may come in

The editor is on the start menu of the game. There you open your own (`wereld/`), or go to that of a
friend with an invitation. A session of the editor is another sort of room than a match: a friend sees
in the invitation that it is the editor, and who joins a match never comes in it. Everybody in it may
do everything.

A game that was installed cannot write in its own `wereld/`. The first time that somebody opens the
editor there, it copies all of it to `user://wereld`, the folder of that person, and from then on the
editor saves there and matches are played from there (`modules/werkplaats/wereldboek.gd`). An update of
the game brings new files, and leaves those that the person changed, made or took away. A level that
cannot be read any more is that of the game again. Take the folder `wereld` away to begin anew.

A press on the coloured initials at the top right shows who is here. Who has the session open can also
invite a friend there (it puts the invitation on the clipboard) and put one out; the old invitation
stops working then.

## Between the panels and the middle

`modules/werkplaats/werkbank.gd` joins them. The panels do not know the world, and the other way round.

| From the panels (`wish`) | Goes to |
| --- | --- |
| `{"wish":"choose","ids":[...]}` | `choose(ids)` of the world and the sheet |
| `{"wish":"place","kind":K,"keys":{...}}` | `world.place(K, keys)`: it hangs on the pointer |
| `{"wish":"mode","mode":0}`, `{"wish":"grid","metres":0.5,"degrees":15}` | `world.set_mode`, `world.set_grid` |
| `{"wish":"middle","box":[x,y,w,h]}`, when it is another | `set_middle(Rect2)` of the world and the sheet |
| `{"wish":"invite"}`, `{"wish":"out","peer":7}` | the room: an invitation on the clipboard, or that friend goes out |
| `{"wish":"agents","on":false}` | `let_agents(on)` of the workshop, which opens or shuts the live door |
| `{"wish":"say","text":"...","about":"..."}`, `{"wish":"halt"}`, `{"wish":"new_chat"}` | `ask_agent(words, about)` of the workshop, and its `conversation()` |

| From the middle | Goes to |
| --- | --- |
| `chosen_changed(ids)` | `screen.choose(ids)` |
| `mode_changed(mode)` | `screen.mode(mode)`: which button is down |
| `painted(stroke)` of the world, `area_wanted(bars, parts)` of the sheet | `screen.about({"strokes":...})`, `screen.about({"bars":...,"parts":...})`: begins a note about it |
| `menu_wanted(ids, at)` of either | `screen.menu(ids, at)`: the menu of the right button |
| `refused(why)` | `screen.say(why, true)` |
| `workshop.talk` on the bus: there is something new in the conversation | `screen.talk(rows)` |

`screen.people(who, invites, agents, lacks)` says who is here: a row of `{"name", "colour", "tag", "peer", "out"}`,
whether this person may invite, `agents()` of the workshop: 1 they may join, 0 they may not, -1
there is no switch here, and `agent_lacks()`: why there is no agent to ask on this computer, or "".

`modules/werkplaats/agentgesprek.gd` starts the program of the agent, passes lines on and stops it.
What the lines mean is in `slarp/werkplaats/scherm/gesprek.slarp`, a class of its own because it has to
outlive the screen.

`core/ui/drawer.gd` draws what a core lays out, so the sheet looks like the panels.
`world.pictures` (`modules/werkplaats/wereld_plaatje.gd`) makes the small pictures for the list of Add. What
is framed stands in the middle of the part that the panels leave free, so the camera is shifted: ask
`world.eye.towards(pixel)` for the direction of a pixel, and not `project_ray_normal`. The service
`workshop_view` says what this person has open and holds the world and the sheet.

## Where the code is

| Folder | Holds | Library, class |
| --- | --- | --- |
| `slarp/werkplaats/` | The document: reading, changing, undoing, notes, the requests | `addons/werkplaats/`, `SlarpWorkshop` |
| `slarp/werkplaats/scherm/` | The screen: panels, fields, tree, time line. Input in, a list to draw and requests out. The conversation with an agent | a second library beside it, `SlarpWorkshopScreen` and `SlarpWorkshopTalk` |
| `slarp/werkplaats/muziek/` | The music sheet: the same way as the screen | a third library beside those two, `SlarpWorkshopSheet` |
| `slarp/notatie/` | The notation of music: reading, changing a bar, the notes that it gives | in the sheet; later the core too |
| `modules/werkplaats/` | The shell: nodes of the document, handles in the world, drawing the list, the network | |
| `tools/werkplaats_mcp.slarp` | The server for agents | |
| `wereld/` | The document | |

The workshop is a library of its own, next to the core and the lantern: it is all about text, which
the core does not know, and the tables of the compiler are per library. It does not include the core,
and the core does not include it. The rules of `docs/kern.md` hold: numbers and bytes in and out, it
never calls out, the same calls give the same answers, one door per part (`deur.slarp`), and each part
has its `*_test.slarp`. The panels and the world together are played with real mouse and keys, in a
window, by `tests/werkbank_heel.slarp`. `tests/werkbank_agent.slarp` does that for the conversation, with
a stand-in for the agent; `tests/werkbank_agent.slarp DIR echt` asks the real one, on your account.
