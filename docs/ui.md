# The toolkit

`slarp/ui/` makes screens for tools: panes, buttons, fields, lists, menus. It knows nothing of
the game, so any program in Slarp can use it. The editor does
([The workshop](werkplaats.md)). It is not for the pages that a player sees: those are ink on
paper ([The look](design.md)).

Try it: `gallery.slarp` has all of it on one screen. The head of
`slarp/spel/proefblad.slarp` tells how to start it.

## How it looks

It has the letter and the colours of Slarp OS, and the material is water: frosted glass with a
round edge.

- What you work on fills the whole window. Panes float over it, and are no larger than what
  is in them.
- Glass is only for what floats. It is frosted, so words stay readable and what lies behind
  stays quiet; only the edge bends the picture. What lies on glass is never glass itself: a
  field is sunk and dark, the rest is a breath of light. A list or a word of help lies above
  the panes, and is glass again.
- What you hold is clear glass for as long as you hold it, such as the knob of a slider.
- Corners follow each other: a pane has 20, what lies 8 inside it has 12, a button is round.
- Things move as drops do. A menu grows out of its button. What is chosen glides to the next
  place, and is long while it moves.
- Few bright colours, each for one thing: `LILY` does something, `KOI` is where you type or
  where the keys are, `HELD` is what is chosen.
- One button of a pane is `MAIN`. The others are `PLAIN` or `QUIET`.

## The files

| File | What it does |
| --- | --- |
| `keep.slarp` | holds a core in raw memory, and puts something new in its fields |
| `letters.slarp` | measures text, breaks lines |
| `typing.slarp` | a text with a caret and a selection |
| `colours.slarp` | the names of the colours and the signs |
| `sheet.slarp` | the list of what there is to draw, and the spots for the pointer |
| `motion.slarp` | numbers that move to where they should be |
| `looks.slarp` | how each part looks, and nothing else |
| `ui.slarp` | what the pointer and the keys do, and the parts as you use them |
| `gallery.slarp` | all of them on one screen; also the example |

The lantern draws the list: `slarp/toverlantaarn/vormen.slarp` has the shapes, and
`shaders/shapes.slarp` draws them; `blur-behind!` there is the glass.

## How to use it

Keep a `Ui` in your state. Draw the whole screen from that state when `step!` says that there
is something to draw, and take what somebody did with `next!` and `did`. The head of
`ui.slarp` has a small example. A frame in which nothing moves and nobody does anything draws
nothing.

A spot is named by three numbers of your own: what it is, and which one. Numbers below 0 are
of the toolkit. Use `looks.slarp` by itself when you want the look but do your own thinking: the panels and
the music sheet of the editor do that, because they had their own state and tests first.
