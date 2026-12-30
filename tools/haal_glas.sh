#!/usr/bin/env bash
# Prints the path of a folder with glslc and spirv-cross, which tools/bouw_glas.py makes
# the shaders of the lantern with. What this computer has already is used (packages shaderc
# and spirv-cross). What is missing is fetched and built in build/, at the versions below.
#
#   tools/haal_glas.sh
#
# Building needs git, cmake, python3 and a C++ compiler.
set -euo pipefail

SHADERC=v2026.5
CROSS=vulkan-sdk-1.4.370.0

cd "$(dirname "$0")/.."
into="$PWD/build/glas-$SHADERC-$CROSS"
mkdir -p "$into"
touch "$into/.gdignore"

# fetched NAME ADDRESS VERSION: its sources, in $work.
work=""
trap '[ -z "$work" ] || rm -rf "$work"' EXIT
fetched() {
	work="$(mktemp -d "$PWD/build/$1.XXXXXX")"
	touch "$work/.gdignore"
	git -c advice.detachedHead=false clone -q --depth 1 -b "$3" "$2" "$work/bron"
}
# built PROGRAM TARGET OPTIONS...: makes it and puts it in $into.
built() {
	local program="$1" target="$2"
	shift 2
	cmake -S "$work/bron" -B "$work/bouw" -DCMAKE_BUILD_TYPE=Release "$@"
	cmake --build "$work/bouw" --parallel --target "$target"
	mv "$(find "$work/bouw" -type f -name "$program" -perm -u+x | head -1)" "$into/$program"
	rm -rf "$work"
	work=""
}
{
	if [ ! -x "$into/glslc" ]; then
		if own="$(command -v glslc)"; then
			ln -sf "$own" "$into/glslc"
		else
			fetched shaderc https://github.com/google/shaderc.git "$SHADERC"
			(cd "$work/bron" && ./utils/git-sync-deps)
			built glslc glslc_exe -DSHADERC_SKIP_TESTS=ON -DSHADERC_SKIP_EXAMPLES=ON -DSHADERC_SKIP_COPYRIGHT_CHECK=ON
		fi
	fi
	if [ ! -x "$into/spirv-cross" ]; then
		if own="$(command -v spirv-cross)"; then
			ln -sf "$own" "$into/spirv-cross"
		else
			fetched spirv-cross https://github.com/KhronosGroup/SPIRV-Cross.git "$CROSS"
			built spirv-cross spirv-cross -DSPIRV_CROSS_ENABLE_TESTS=OFF
		fi
	fi
} >&2
echo "$into"
