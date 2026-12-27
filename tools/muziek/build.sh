#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
source_dir=tools/muziek/slarp
compiler=${SLARP:-slarp}
if [ -z "${SLARP:-}" ] && ! command -v slarp >/dev/null; then
    compiler=../worktrees/slarp-wasm/slarp
fi
godot=${GODOT:-godot}
out="$PWD/build/muziek"
checks="$PWD/build/muziek-checks"
mkdir -p "$out" "$checks"
"$compiler" com "$source_dir/player.slarp" -o "$out/music.wasm" --target wasm

cp "$out/music.wasm" modules/muziek/music.wasm
chmod 644 "$out/music.wasm" modules/muziek/music.wasm
cp tools/muziek/player.mjs tools/muziek/README.md "$out/"
cp LICENSE.md "$out/Colvekerels-LICENSE.md"
cp "$source_dir/LICENSE" "$out/Slarp-LICENSE"
for id in gildehof zomeravond windeken dwaallicht; do
    "$godot" --headless --path . --log-file "$checks/$id.log" \
        --script tools/muziek/exporteer.gd -- "$id" "$out/$id.json"
done
for mode in live straight; do
    "$godot" --headless --path . --log-file "$checks/$mode.log" \
        --script tools/muziek/referentie.gd -- "$checks" "$mode"
done
node tools/muziek/check.mjs "$out" "$checks"
printf 'Verified %s\n' "$out"
