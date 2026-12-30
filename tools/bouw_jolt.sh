#!/usr/bin/env bash
# Builds Jolt Physics with the C functions that the core calls (JoltC), for
# macOS, Linux and Windows, and puts it in addons/slarp/bin/ beside the core.
# Run it when a COMMIT below changes, and commit the libraries.
#
#   tools/bouw_jolt.sh                   # all of them
#   tools/bouw_jolt.sh macos linux       # only these
#   JOLT_WORK=/some/dir tools/bouw_jolt.sh   # keep the work there
#
# The commits are those of jolt/build.slarp in the Slarp of
# tools/haal_slarp.sh: jolt/jolt.slarp there knows only that version.
#
# macOS needs git, cmake and a Mac. Linux and Windows need git and docker; the
# compilers come from the pinned images in tools/installer/Dockerfile.
set -euo pipefail

JOLTC=add2fadd57f06468c1a5f70d0833ad6cf669a95d
JOLT=cf16769bb0ede9c45d57d06068ff0689e9702f5c

cd "$(dirname "$0")/.."
ROOT="$PWD"
BIN="$ROOT/addons/slarp/bin"
WORK="${JOLT_WORK:-$(mktemp -d)}"
[ $# -gt 0 ] || set -- macos linux linux-arm64 windows

used="$(cat "$(dirname "$(tools/haal_slarp.sh)")/jolt/build.slarp")"
for commit in "$JOLTC" "$JOLT"; do
	case "$used" in
		*"$commit"*) ;;
		*) echo "bouw_jolt: jolt/build.slarp of this Slarp does not use $commit" >&2; exit 1 ;;
	esac
done

fetch() {   # URL COMMIT DIR
	[ "$(git -C "$WORK/$3" rev-parse HEAD 2>/dev/null)" = "$2" ] && return
	rm -rf "${WORK:?}/$3"
	git init -q "$WORK/$3"
	git -C "$WORK/$3" fetch -q --depth 1 "$1" "$2"
	git -C "$WORK/$3" checkout -q FETCH_HEAD
}
mkdir -p "$WORK"
fetch https://github.com/amerkoleci/joltc.git "$JOLTC" joltc
fetch https://github.com/jrouwe/JoltPhysics.git "$JOLT" JoltPhysics

# Deterministic: the same numbers on every processor. An x86-64 of ten years ago
# may have no AVX, and Godot does not ask for it either. The last three options
# are for hair on the graphics card.
OPTIONS=(-DCMAKE_BUILD_TYPE=Distribution -DJPH_BUILD_SHARED=ON -DJPH_SAMPLES=OFF -DJPH_TESTS=OFF
	-DCROSS_PLATFORM_DETERMINISTIC=ON
	-DUSE_AVX=OFF -DUSE_AVX2=OFF -DUSE_LZCNT=OFF -DUSE_TZCNT=OFF -DUSE_F16C=OFF -DUSE_FMADD=OFF
	-DJPH_USE_DX12=OFF -DJPH_USE_VK=OFF -DJPH_USE_MTL=OFF)

build() {   # SYSTEM IMAGE OPTION...: "" as IMAGE builds on this machine
	local system="$1" image="$2" dir="$WORK" run=(env)
	shift 2
	if [ -n "$image" ]; then
		docker build --target "$image" -t "colvekerels-installer:$image" - <"$ROOT/tools/installer/Dockerfile"
		dir=/werk
		run=(docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$WORK:/werk" "colvekerels-installer:$image")
	fi
	"${run[@]}" cmake -S "$dir/joltc" -B "$dir/bouw-$system" "${OPTIONS[@]}" "$@"
	"${run[@]}" cmake --build "$dir/bouw-$system" --parallel 8
}

place() {   # BUILT OUT: in one step, for a running game keeps the file it loaded
	mkdir -p "$(dirname "$BIN/$2")"
	install -m 755 "$1" "$BIN/$2.new"
	mv "$BIN/$2.new" "$BIN/$2"
	echo "bouw_jolt: $2, $(wc -c <"$BIN/$2" | tr -d ' ') bytes"
}

for system in "$@"; do
	case "$system" in
		macos)
			build macos "" "-DCMAKE_OSX_ARCHITECTURES=arm64;x86_64"
			lipo "$WORK/bouw-macos/lib/libjoltc.dylib" -verify_arch arm64 x86_64
			place "$WORK/bouw-macos/lib/libjoltc.dylib" macos/libjoltc.dylib ;;
		linux)
			build linux linux -G Ninja -DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR=x86_64 \
				-DCMAKE_C_COMPILER=x86_64-linux-gnu-gcc -DCMAKE_CXX_COMPILER=x86_64-linux-gnu-g++ \
				"-DCMAKE_SHARED_LINKER_FLAGS=-static-libstdc++ -static-libgcc -s"
			place "$WORK/bouw-linux/lib/libjoltc.so" linux/libjoltc.so ;;
		linux-arm64)
			build linux-arm64 linux -G Ninja -DCMAKE_SYSTEM_NAME=Linux -DCMAKE_SYSTEM_PROCESSOR=aarch64 \
				-DCMAKE_C_COMPILER=aarch64-linux-gnu-gcc -DCMAKE_CXX_COMPILER=aarch64-linux-gnu-g++ \
				"-DCMAKE_SHARED_LINKER_FLAGS=-static-libstdc++ -static-libgcc -s"
			place "$WORK/bouw-linux-arm64/lib/libjoltc.so" linux/libjoltc.arm64.so ;;
		windows)
			# joltc.h marks what it offers in the way of Linux, which this compiler
			# does not heed: then the linker offers all of Jolt, and stumbles.
			build windows mingw -G Ninja -DCMAKE_SYSTEM_NAME=Windows -DCMAKE_SYSTEM_PROCESSOR=x86_64 \
				-DCMAKE_C_COMPILER=x86_64-w64-mingw32-gcc-posix -DCMAKE_CXX_COMPILER=x86_64-w64-mingw32-g++-posix \
				-DCMAKE_RC_COMPILER=x86_64-w64-mingw32-windres "-DCMAKE_CXX_FLAGS=-Dvisibility\(x\)=dllexport" \
				"-DCMAKE_SHARED_LINKER_FLAGS=-static -s -Wl,--no-insert-timestamp"
			place "$(find "$WORK/bouw-windows" -name '*joltc.dll' | head -n 1)" windows/joltc.dll ;;
		*) echo "usage: $0 [macos] [linux] [linux-arm64] [windows]" >&2; exit 2 ;;
	esac
done
[ -n "${JOLT_WORK:-}" ] || rm -rf "${WORK:?}"
