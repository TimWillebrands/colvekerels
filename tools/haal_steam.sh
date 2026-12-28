#!/usr/bin/env bash
# Puts Valve's Steam library where addons/godotsteam looks for it. Valve lets us
# ship it with the game, but says nothing about a public repository, so git
# ignores it. Run this once after a clone; tools/maak_installer.sh does it too.
#
#   tools/haal_steam.sh
#
# It takes the three files from the GodotSteam release that the other libraries
# in addons/godotsteam/bin come from, and checks that release's SHA-256. When
# the files are there it downloads nothing. Needs curl and unzip.
set -euo pipefail

cd "$(dirname "$0")/../addons/godotsteam/bin"
SOURCE="https://codeberg.org/godotsteam/godotsteam/releases/download/v4.24-gde/godotsteam-4.24-gdextension-plugin-4.4.zip"
SUM=d4358888959a03f4df0c71aafbcdca8f34b8cb9d4522aa5c8454f0e9e3debbf7
FILES=(linux64/libsteam_api.so:linux osx/libsteam_api.dylib:macos win64/steam_api64.dll:windows)

missing=0
for file in "${FILES[@]}"; do
	name="${file%%:*}"
	[ -s "${file##*:}/${name##*/}" ] || missing=1
done
if [ "$missing" = 0 ]; then
	echo "haal_steam: already there"
	exit 0
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
curl -fL --retry 3 -sS -o "$work/steam.zip" "$SOURCE" || { echo "haal_steam: cannot download $SOURCE" >&2; exit 1; }
if command -v sha256sum >/dev/null; then found="$(sha256sum "$work/steam.zip")"; else found="$(shasum -a 256 "$work/steam.zip")"; fi
[ "${found%% *}" = "$SUM" ] || { echo "haal_steam: the download does not have the expected SHA-256" >&2; exit 1; }
for file in "${FILES[@]}"; do
	unzip -qjo "$work/steam.zip" "addons/godotsteam/${file%%:*}" -d "$work/uit"
	name="${file%%:*}"
	mkdir -p "${file##*:}"
	mv "$work/uit/${name##*/}" "${file##*:}/"
done
echo "haal_steam: done"
