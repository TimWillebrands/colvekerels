#!/usr/bin/env bash
# Builds a library of the music engine (addons/barelymusician) from its
# source, with our patch, and puts it in the addon.
#
#   tools/bouw_barelymusician.sh            # the Linux library, on this machine
#   tools/bouw_barelymusician.sh windows    # the Windows library, in docker
#   tools/bouw_barelymusician.sh macos      # universal library, on a Mac
#   BARELY_WORK=/some/dir tools/bouw_barelymusician.sh   # keep the work there
#
# The v0.8.5 libraries crash on exit on Linux after playback and on macOS
# even during import. See tools/barelymusician/afsluiten.patch.
#
# Linux needs git, cmake, ninja and a C++20 compiler. Windows needs git and
# docker: the compiler (MinGW-w64) comes from the pinned image in
# tools/installer/Dockerfile. It downloads the engine and godot-cpp from
# GitHub. Takes a few minutes.
set -euo pipefail

TAG="v0.8.5"
COMMIT="0f8c7ffce1dc777f869117910ad7fb0eaddd0531"
REPO="https://github.com/anokta/barelymusician.git"
IMAGE="colvekerels-installer:mingw"

SYSTEM="${1:-linux}"
cd "$(dirname "$0")/.."
ROOT="$PWD"
PATCH="$ROOT/tools/barelymusician/afsluiten.patch"
BIN="$ROOT/addons/barelymusician/bin"
WORK="${BARELY_WORK:-$(mktemp -d)}"

case "$SYSTEM" in
	linux) needed=(git cmake ninja) OUT="$BIN/linux/libbarelymusiciangodot.so" ;;
	macos) needed=(git cmake make codesign lipo) OUT="$BIN/macos/libbarelymusiciangodot.dylib" ;;
	windows) needed=(git docker) OUT="$BIN/windows/barelymusiciangodot.dll" ;;
	*) echo "usage: $0 [linux|macos|windows]" >&2; exit 2 ;;
esac
for tool in "${needed[@]}"; do
	command -v "$tool" >/dev/null || { echo "missing: $tool" >&2; exit 2; }
done

if [ ! -d "$WORK/src/.git" ]; then
	mkdir -p "$WORK"
	git clone --depth 1 --branch "$TAG" "$REPO" "$WORK/src"
	found="$(git -C "$WORK/src" rev-parse HEAD)"
	[ "$found" = "$COMMIT" ] || { echo "$TAG is now $found, expected $COMMIT" >&2; exit 1; }
	git -C "$WORK/src" apply "$PATCH"
fi

# build DIR PREFIX... : configures and builds in $WORK/build-$SYSTEM. DIR is
# $WORK as the compiler sees it, PREFIX what to run it with.
BUILD="$WORK/build-$SYSTEM"
OPTIONS=(-DCMAKE_BUILD_TYPE=Release
	-DENABLE_GODOT=ON -DENABLE_EXAMPLES=OFF -DENABLE_TESTS=OFF -DENABLE_BENCHMARKS=OFF
	-DENABLE_UNITY=OFF -DENABLE_VST=OFF -DENABLE_WEB=OFF -DENABLE_DAISY=OFF)
if [ "$SYSTEM" = macos ]; then
	export CMAKE_BUILD_PARALLEL_LEVEL="${CMAKE_BUILD_PARALLEL_LEVEL:-$(sysctl -n hw.ncpu)}"
	OPTIONS+=(-G "Unix Makefiles" "-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64")
else
	OPTIONS+=(-G Ninja)
fi
build() {
	local dir="$1"
	shift
	"$@" cmake -S "$dir/src" -B "$dir/build-$SYSTEM" "${OPTIONS[@]}"
	"$@" cmake --build "$dir/build-$SYSTEM" --target barelymusiciangodot
}

if [ "$SYSTEM" != windows ]; then
	build "$WORK" env
else
	docker build --target mingw -t "$IMAGE" - <"$ROOT/tools/installer/Dockerfile"
	# Everything the compiler brings goes into the library (-static), so the
	# game needs no other dll. No time of building in it, and always the same
	# folder name, so the same source gives the same file.
	OPTIONS+=(-DCMAKE_SYSTEM_NAME=Windows -DCMAKE_SYSTEM_PROCESSOR=x86_64
		-DCMAKE_C_COMPILER=x86_64-w64-mingw32-gcc-posix
		-DCMAKE_CXX_COMPILER=x86_64-w64-mingw32-g++-posix
		-DCMAKE_RC_COMPILER=x86_64-w64-mingw32-windres
		"-DCMAKE_SHARED_LINKER_FLAGS=-static -s -Wl,--no-insert-timestamp")
	in_docker() {
		docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp \
			-v "$WORK:/werk" "$IMAGE" "$@"
	}
	build /werk in_docker
fi
if [ "$SYSTEM" = macos ]; then
	BUILT="$WORK/src/platforms/godot/project/addons/barelymusician/bin/macos/${OUT##*/}"
	lipo "$BUILT" -verify_arch arm64 x86_64
	codesign --verify --all-architectures "$BUILT"
else
	BUILT="$(find "$BUILD" -name '*barelymusiciangodot.so' -o -name '*barelymusiciangodot.dll' | head -n 1)"
fi
[ -n "$BUILT" ] || { echo "the build made no library" >&2; exit 1; }
# Put in place in one step: a game that runs keeps the library it loaded.
if [ "$SYSTEM" = linux ]; then
	strip --strip-unneeded -o "$OUT.nieuw" "$BUILT"
else
	install -m 644 "$BUILT" "$OUT.nieuw"
fi
mv "$OUT.nieuw" "$OUT"
echo "installed $OUT ($(wc -c < "$OUT") bytes) from $TAG with $(basename "$PATCH")"
echo "work kept in $WORK"
