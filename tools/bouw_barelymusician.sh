#!/usr/bin/env bash
# Builds the Linux library of the music engine (addons/barelymusician) from
# its source, with our patch, and puts it in the addon.
#
#   tools/bouw_barelymusician.sh            # clone, patch, build, install
#   BARELY_WORK=/some/dir tools/bouw_barelymusician.sh   # keep the work there
#
# Why we build it ourselves: the Linux library of release v0.8.5 crashes the
# game when it exits after having played a note (see
# tools/barelymusician/afsluiten.patch for the cause and the cure). The
# Windows and macOS libraries in the addon are the ones from the release,
# not patched: build them on those systems with the same patch when they
# show the same crash.
#
# Needs git, cmake, ninja and a C++20 compiler. It downloads the engine and
# godot-cpp from GitHub. Takes a few minutes.
set -euo pipefail

TAG="v0.8.5"
REPO="https://github.com/anokta/barelymusician.git"

cd "$(dirname "$0")/.."
ROOT="$PWD"
PATCH="$ROOT/tools/barelymusician/afsluiten.patch"
OUT="$ROOT/addons/barelymusician/bin/linux/libbarelymusiciangodot.so"
WORK="${BARELY_WORK:-$(mktemp -d)}"

for tool in git cmake ninja; do
	command -v "$tool" >/dev/null || { echo "missing: $tool" >&2; exit 2; }
done

if [ ! -d "$WORK/src/.git" ]; then
	git clone --depth 1 --branch "$TAG" "$REPO" "$WORK/src"
	git -C "$WORK/src" apply "$PATCH"
fi
cmake -S "$WORK/src" -B "$WORK/build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
	-DENABLE_GODOT=ON -DENABLE_EXAMPLES=OFF -DENABLE_TESTS=OFF -DENABLE_BENCHMARKS=OFF \
	-DENABLE_UNITY=OFF -DENABLE_VST=OFF -DENABLE_WEB=OFF -DENABLE_DAISY=OFF
cmake --build "$WORK/build" --target barelymusiciangodot
BUILT="$(find "$WORK/build" -name 'libbarelymusiciangodot.so' | head -n 1)"
[ -n "$BUILT" ] || { echo "the build made no libbarelymusiciangodot.so" >&2; exit 1; }
# Put in place in one step: a game that runs keeps the library it loaded.
strip --strip-unneeded -o "$OUT.nieuw" "$BUILT"
mv "$OUT.nieuw" "$OUT"
echo "installed $OUT ($(stat -c %s "$OUT") bytes) from $TAG with $(basename "$PATCH")"
echo "work kept in $WORK"
