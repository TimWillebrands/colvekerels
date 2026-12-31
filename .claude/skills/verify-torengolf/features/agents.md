# Agents in the game

An agent on this computer can come into the game, when the player lets it: it goes into a level the way of the start menu, looks at what is on
the screen and hears what went wrong. The button `Agents: aan` or `Agents: uit` in the corner of the start menu says whether it may; turned on, the
note under the menu says that the line for Claude Code is on the clipboard. The game says on a slip of paper who came in and who opened a level.

## Sub-features

- AG1: the switch in the start menu, that is kept, and is the same as `Agents may join` in the editor.
- AG2: `play`, `stop`, `state`, `see`, `picture` and `levels` in the start menu and in a match.
- AG3: an agent does not end a match that a person began, or one of somebody else.
- AG4: without a game that lets agents in, the same tools work in one that nobody sees.
- AG5: an installed game brings the server, `colvekerels-mcp`, that works in the folder of the player.

## How to get to it (user POV)

- The start menu, bottom right. In the editor: the coloured initials at the top right.
- The agent itself comes in with `claude mcp add ...` (`docs/werkplaats.md`, "Agents in the game").

## Driving it with drive.slarp

Preconditions: a robot's game has no door for agents outside the editor, unless `--agenten` stands on its `# args:` line.

- The switch: `drive.slarp agents_schakelaar` turns it off and on, with `agents` in the snapshot (AG1).
- An agent cannot be played by the robot. `tests/alles.slarp werkbank/agent` has AG1 to AG3 without a screen, and `tests/werkplaats_mcp.slarp` AG4, also without
  one. For pictures, start a hidden game yourself and talk to the server: `build/dev/colvekerels --verborgen --agenten --map=FOLDER --robot=FILE`, where the
  file has `wait 60`, and `tools/werkplaats_mcp.slarp --eigen=FOLDER/wereld`.
- AG5: `tools/bouw_spel.slarp linux-x64 FOLDER`, then `FOLDER/colvekerels-mcp` with `XDG_DATA_HOME` set to a folder of your own.

## Gotchas

- Without `XDG_DATA_HOME`, or `--eigen=FOLDER`, the server writes in the folder of whoever is at this computer.
- The door is a file, `.werkplaats/deur.json` beside the `wereld/` that is played. Of two games on one folder the last one has it.
