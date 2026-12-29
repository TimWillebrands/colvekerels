#!/usr/bin/env bash
# Tests slarp/ and builds the library that Godot loads, for macOS, Linux and
# Windows. Run it after a change in slarp/ and commit addons/slarp/bin/.
#
#   tools/bouw_slarp.sh
#
# tools/haal_slarp.sh gets the compiler. Nothing else is needed.
set -euo pipefail

cd "$(dirname "$0")/.."
slarp="$(tools/haal_slarp.sh)"
bin=addons/slarp/bin
mkdir -p "$bin"/{macos,linux,windows}

for file in $(find slarp -name '*_test.slarp' | sort); do
	"$slarp" test "$file"
done

make() {
	# Not over the old file: a running Godot may have it open.
	"$slarp" com slarp/spel.slarp --library --target "$1" -o "$bin/$2.new"
	chmod 755 "$bin/$2.new"
	mv "$bin/$2.new" "$bin/$2"
}
make macos-universal macos/libcolvekerels.dylib
make linux-x64 linux/libcolvekerels.so
make windows-x64 windows/colvekerels.dll
echo "bouw_slarp: done"
