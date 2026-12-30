#!/usr/bin/env bash
# Tests slarp/ and builds the library that Godot loads, for macOS, Linux and
# Windows. Run it after a change in slarp/ and commit addons/slarp/bin/.
#
#   tools/bouw_slarp.sh
#   tools/bouw_slarp.sh --zo-nodig    # only when slarp/ changed since the last build
#   tools/bouw_slarp.sh --toets       # only the tests
#
# tools/haal_slarp.sh gets the compiler. Nothing else is needed.
set -euo pipefail

cd "$(dirname "$0")/.."
bin=addons/slarp/bin
# The sources and the compiler that the libraries in $bin were built from. The renderer
# in slarp/toverlantaarn/ is a library of its own: tools/bouw_toverlantaarn.sh.
made_from="$bin/gebouwd_van"
sources="$(find slarp -name '*.slarp' -not -path 'slarp/toverlantaarn/*' | LC_ALL=C sort | xargs cat tools/haal_slarp.sh tools/snoei_jolt.py tools/bouw_slarp.sh | git hash-object --stdin)"
if [ "${1:-}" = --zo-nodig ] && [ "$(cat "$made_from" 2>/dev/null)" = "$sources" ]; then
	exit 0
fi

slarp="$(tools/haal_slarp.sh)"
for file in $(find slarp -name '*_test.slarp' | LC_ALL=C sort); do
	"$slarp" test "$file"
done
[ "${1:-}" = --toets ] && exit 0

make() {
	mkdir -p "$(dirname "$bin/$2")"
	# Not over the old file: a running Godot may have it open.
	"$slarp" com slarp/spel.slarp --library --target "$1" -o "$bin/$2.new"
	chmod 755 "$bin/$2.new"
	mv "$bin/$2.new" "$bin/$2"
}
make macos-universal macos/libcolvekerels.dylib
make linux-x64 linux/libcolvekerels.so
make linux linux/libcolvekerels.arm64.so
make windows-x64 windows/colvekerels.dll
echo "$sources" >"$made_from"
echo "bouw_slarp: done"
