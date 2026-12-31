# Libraries of others

What the game loads beside its own programs, a folder for each system. The systems are named as Slarp names them; `linux` is Linux on ARM.
`tools/bouw_spel.slarp` puts them beside the game, and `licenties/` has their licences, which go with it.

| Library | For | Version | Where it comes from |
|---|---|---|---|
| `joltc` | the bodies that fall and roll, `slarp/natuur/` | JoltC `add2fad` with Jolt Physics 5.7.0 | built by `tools/bouw_jolt.slarp` |
| `barelymusician` | the notes and the voices, `slarp/geluid/`, `slarp/muziek/` | v0.8.5 | built by `tools/bouw_barelymusician.slarp` |
| `SDL3` | the window, the hands, the sound card, `slarp/gastheer/sdl.slarp` | 3.4.22 | the release of SDL, by `tools/haal_bibliotheken.slarp` |
| `steam_api` | playing with friends, `slarp/gastheer/steam.slarp` | Steamworks SDK 1.65 | Valve's, by `tools/haal_bibliotheken.slarp` |

- The first two are ours to build, for all systems on any of them; nothing in their source is changed.
- SDL is that of the system on Linux, so it is not here for that. There the game wants SDL 3.2 or newer.
- **Valve's library is not in git**: its agreement lets us ship it with the game and does not mention a public repository. Run
  `tools/haal_bibliotheken.slarp steam` once after a clone. Without it the game runs, and only playing over Steam is missing.
- Every download is checked against a sum that stands in the script.
