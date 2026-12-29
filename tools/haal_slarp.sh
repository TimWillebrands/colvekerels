#!/usr/bin/env bash
# Prints the path of the Slarp compiler for slarp/. Fetches and builds it in
# build/ when it is not there. Slarp changes often, so COMMIT pins one version.
#
#   tools/haal_slarp.sh
#   SLARP=../slarp/slarp tools/haal_slarp.sh    # uses that compiler instead
#
# For a newer Slarp: change COMMIT, then run tools/bouw_slarp.sh and all tests.
# Needs git, and macOS with Apple silicon or Linux.
set -euo pipefail

COMMIT=9276d3201e8e6d8c361ab636be8a4cb2475001e2
SOURCE="https://github.com/TimWillebrands/slarp.git"

if [ -n "${SLARP:-}" ]; then
	command -v "$SLARP" || { echo "haal_slarp: no compiler at SLARP=$SLARP" >&2; exit 1; }
	exit 0
fi

cd "$(dirname "$0")/.."
into="$PWD/build/slarp-$COMMIT"
if [ ! -x "$into/slarp" ]; then
	case "$(uname -s)-$(uname -m)" in
		Darwin-arm64) first=slarp-macos ;;
		Linux-x86_64) first=slarp-linux-x64 ;;
		Linux-aarch64) first=slarp-linux ;;
		*) echo "haal_slarp: Slarp does not run on $(uname -s) $(uname -m)" >&2; exit 1 ;;
	esac
	mkdir -p build
	work="$(mktemp -d "$PWD/build/slarp.XXXXXX")"
	trap 'rm -rf "$work"' EXIT
	{
		git -C "$work" init -q
		git -C "$work" fetch -q --depth 1 "$SOURCE" "$COMMIT"
		git -C "$work" checkout -q FETCH_HEAD
		(cd "$work" && cp "bootstrap/$first" slarp && ./nob.slarp)
	} >&2
	touch "$work/.gdignore"   # its fonts and pictures are not the game's
	rm -rf "$into"
	mv "$work" "$into"
	trap - EXIT
fi
echo "$into/slarp"
