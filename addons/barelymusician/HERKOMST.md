# barelymusician

The engine that plays the adaptive music (`modules/muziek`): a real-time
music engine in C++ with a Godot extension, by Alper Gungormusler.

- Source: https://github.com/anokta/barelymusician, release **v0.8.5**
  (commit `0f8c7ffce1dc777f869117910ad7fb0eaddd0531`).
- Licence: MIT, see `LICENSE.md`.
- Only `modules/muziek/orkest.gd` talks to it.

## What is in `bin/`

| File | Where it comes from |
|---|---|
| `linux/libbarelymusiciangodot.so` | Built here from v0.8.5 **with our patch**, by `tools/bouw_barelymusician.sh`. |
| `windows/barelymusiciangodot.dll` | From the release archive of v0.8.5, unchanged. Not tried here. |
| `macos/libbarelymusiciangodot.dylib` | From the release archive of v0.8.5, unchanged. Not tried here. |

The release also has libraries for Android, iOS and the web; they are left
out, and so are the addon's demo scenes.

## The patch

`tools/barelymusician/afsluiten.patch`, three lines. The Linux library of
the release crashes the game (segmentation fault, exit code 139) when it
exits after a note has played: the extension keeps its audio playback in a
static variable, which C++ destroys during `exit()`, after Godot has taken
its classes down. The patch lets go of it when Godot unloads the extension.

The Windows and macOS libraries have the same code and probably the same
fault. If the game crashes on exit there, build with the patch on that
system.

Known and harmless: Godot prints `1 ObjectDB instance was leaked at exit`
(the engine's singleton, which the extension never frees).
