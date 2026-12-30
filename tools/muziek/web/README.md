# Muziekkamer in a browser

Open `build/muziekkamer/index.html` in a recent Chromium browser. It works
over file URLs, offline, with no server. To share it, copy that single file.
Its sources and license notices are under **Over dit stuk & bronnen**.

## Build from the repository root

1. Run `tools/muziek/build.sh` to make and verify all five scores and the
   Slarp WebAssembly module. See [the player instructions](../README.md).
   Skip this step if `build/muziek` already contains the current verified bundle.
2. Run `node tools/muziek/web/build.mjs` with Godot and FFmpeg on PATH.
   The build uses Node built-ins. Godot reads the instrument settings,
   labels and match curves from this project. FFmpeg encodes a selection
   of the samples, unpacked from their banks, as mono MP3 at 24 kHz. The files under
   `build/muziek-checks/bank` cache these conversions.
3. Open the resulting HTML and press **Speel**. Change **Druk**, **Rust**
   and **Voortgang** while listening. The conductor reads them on the
   next bar line. **Speelhand** goes from a machine (0) to players twice as
   loose as the track means them. Phrase and act changes follow the score's own timing.
   Check the other tracks, pause and resume, and stop to return to
   the opening preview. On **Klavier**, use the letter keys or tap the piano.
   **Partijen** mutes individual layers. **Gebeurtenissen** triggers a
   musical response on the next beat or starts an ending. **Wedstrijd**
   follows a match automatically. Moving a slider returns to manual control.

## Scope

The Web Audio player uses the audio clock for scheduling and the screen
refresh for the cursor. It decodes samples on demand, transposes the nearest
available recording and applies envelopes, filtering, panning, delay and
reverb. Instruments without samples use oscillators. A browser without MP3
support gets simpler synthesised voices. If the audio clock stays at zero,
the room labels its silent score mode.

The canvas is a two-staff reduction. It groups close attacks, folds extreme
octaves and shows the outer voices of dense chords. The audio keeps the
original pitches and timing. The match replay samples the game's curves at
bar boundaries. It approximates the game's live event processing, and the
browser mix omits the native engine's distortion, bit crushing and sidechain
processing. Godot and the browser share the Slarp conductor. The game plays the notes through barelymusician.
