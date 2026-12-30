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
| `linux/libbarelymusiciangodot.so` | Built here from v0.8.5 **with our patch**, by `tools/bouw_barelymusician.slarp`. |
| `windows/barelymusiciangodot.dll` | From the release archive of v0.8.5, unchanged. Tried under wine only: plays, and closes without a crash. |
| `macos/libbarelymusiciangodot.dylib` | Built from v0.8.5 with the same patch for arm64 and x86_64 by `tools/bouw_barelymusician.slarp macos`. |

The release also has libraries for Android, iOS and the web; they are left
out, and so are the addon's demo scenes.

## The patch

`tools/barelymusician/afsluiten.patch`, three lines. The Linux library of
the release crashes the game (segmentation fault, exit code 139) when it
exits after a note has played: the extension keeps its audio playback in a
static variable, which C++ destroys during `exit()`, after Godot has taken
its classes down. The patch lets go of it when Godot unloads the extension.

On Apple Silicon the upstream library crashed on exit even during
`godot --headless --import`. Under wine 11.23 the Windows one does not show it: the game played
music and closed with exit code 0, time after time. That is no proof for a
real Windows. If the game crashes on exit there, run
`tools/bouw_barelymusician.slarp windows`: it builds the library with the patch,
in docker, with MinGW-w64. That build passed the same runs under wine. It
links the MinGW-w64 runtime in, so ship that licence with it
(`/usr/share/doc/mingw-w64-common/copyright` in the image).

Known and harmless: Godot prints `1 ObjectDB instance was leaked at exit`
(the engine's singleton, which the extension never frees).
