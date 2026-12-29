#!/usr/bin/env bash
# Builds the library of the lantern, the renderer in slarp/toverlantaarn/, and its
# shaders. Run it after a change there and commit addons/toverlantaarn/bin/.
#
#   tools/bouw_toverlantaarn.sh
#   tools/bouw_toverlantaarn.sh --hier    # only for this computer, which is quicker
#
# Needs glslc (package shaderc) for the shaders; tools/haal_slarp.sh gets the rest.
set -euo pipefail

cd "$(dirname "$0")/.."
bin=addons/toverlantaarn/bin
slarp="$(tools/haal_slarp.sh)"
tools/bouw_glas.py --zo-nodig

make() {
	mkdir -p "$(dirname "$bin/$2")"
	# Not over the old file: a running Godot may have it open.
	"$slarp" com slarp/toverlantaarn/lantaarn_godot.slarp --library --target "$1" -o "$bin/$2.new"
	chmod 755 "$bin/$2.new"
	mv "$bin/$2.new" "$bin/$2"
}
if [ "${1:-}" != --hier ] || [ "$(uname)" = Linux ]; then
	make linux-x64 linux/libtoverlantaarn.so
fi
if [ "${1:-}" != --hier ] || [ "$(uname)" = Darwin ]; then
	make macos-universal macos/libtoverlantaarn.dylib
fi
if [ "${1:-}" != --hier ]; then
	make linux linux/libtoverlantaarn.arm64.so
	make windows-x64 windows/toverlantaarn.dll
fi
echo "bouw_toverlantaarn: done"
