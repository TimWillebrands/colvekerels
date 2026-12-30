# GodotSteam

The bridge to Steam: lobbies, invites and connections over Valve's relays.

- Source: https://codeberg.org/godotsteam/godotsteam, release **v4.24-gde**
  (GDExtension, Steamworks SDK 1.65), file
  `godotsteam-4.24-gdextension-plugin-4.4.zip`, SHA-256
  `d4358888959a03f4df0c71aafbcdca8f34b8cb9d4522aa5c8454f0e9e3debbf7`.
- Licence: MIT, see `LICENSE.md`. `libsteam_api` and `steam_api64.dll` are
  Valve's, under the Steamworks SDK Access Agreement.
- Only `core/net/steam_room.gd` and `core/net/steam_transport.gd` talk to it.

Valve's three files are not in git: its agreement lets us ship them with the
game and does not mention a public repository. `tools/haal_steam.slarp` fetches
them from the release above.

The libraries are unchanged. Left out: Android, ARM and 32-bit, and the editor
plugin, which only looks for updates. The paths in `godotsteam.gdextension` are
ours. To update, unpack a newer release over `bin/` and change
this file and `tools/haal_steam.slarp`.
