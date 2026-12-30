#!/usr/bin/env bash
# Makes what players install, from a clean clone:
#
#   tools/maak_installer.sh            # both
#   tools/maak_installer.sh windows    # build/Colvekerels-VERSION-setup.exe
#   tools/maak_installer.sh arch       # build/colvekerels-VERSION-1-x86_64.pkg.tar.zst
#
# The version is `config/version` in project.godot. The exports themselves are
# the presets "Windows" and "Linux" in export_presets.cfg, the setup program is
# tools/installer/colvekerels.nsi, the package tools/installer/arch/PKGBUILD.
#
# Needs Godot (GODOT=/path/to/godot for another than the one on PATH), curl,
# unzip and docker. For Windows a makensis 3 on PATH does instead of docker.
# The package is always made in the pinned image of tools/installer/Dockerfile:
# makepkg writes down what is installed where it runs. On a Mac it also needs
# GNU find and coreutils on PATH: see "Tests" in docs/maken.md for the two lines.
#
# The first time it downloads the official export templates of this Godot
# (1.3 GB), checks them against the published SHA512 sums, and keeps the two
# it needs (180 MB) in COLVEKERELS_CACHE, by default
# ~/.cache/colvekerels-installer. Godot runs with that as its home, so your
# own editor settings and templates are neither used nor touched.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
GODOT="${GODOT:-godot}"
CACHE="${COLVEKERELS_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/colvekerels-installer}"
BUILD="$ROOT/build"
EXTRA="$BUILD/bijlagen"
TEMPLATE_FILES=(windows_release_x86_64.exe linux_release.x86_64)

WINDOWS=0 ARCH=0
[ $# -gt 0 ] || set -- windows arch
for target in "$@"; do
	case "$target" in
		windows) WINDOWS=1 ;;
		arch) ARCH=1 ;;
		*) echo "usage: $0 [windows] [arch]" >&2; exit 2 ;;
	esac
done

die() {
	echo "maak_installer: $*" >&2
	exit 1
}
step() { echo "== $*"; }

# --- what must be there -----------------------------------------------------

command -v "$GODOT" >/dev/null || die "no Godot: '$GODOT' not found (set GODOT=/path/to/godot)"
for tool in curl unzip sha512sum sha256sum; do
	command -v "$tool" >/dev/null || die "missing: $tool"
done
find "$0" -maxdepth 0 -printf '' 2>/dev/null && stat -c %s "$0" >/dev/null 2>&1 \
	|| die "needs GNU find and stat (on a Mac: brew install findutils coreutils, and put both gnubin folders first on PATH)"
NSIS=docker
if [ "$WINDOWS" = 1 ] && command -v makensis >/dev/null; then
	NSIS=local
	case "$(makensis -VERSION)" in
		v3.*) ;;
		*) die "makensis is $(makensis -VERSION), need version 3" ;;
	esac
fi
if [ "$ARCH" = 1 ] || [ "$NSIS" = docker ]; then
	command -v docker >/dev/null || die "missing: docker (for Windows alone, makensis does too: package nsis)"
	docker info >/dev/null 2>&1 || die "docker does not answer (is the daemon running, may you use it?)"
fi

VERSION="$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot)"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] \
	|| die "config/version in project.godot is '$VERSION', expected something like 1.2.3"
# On (Godot's default), the export empties packed arrays of our resources: see
# "The installers" in docs/maken.md.
grep -qx 'export/convert_text_resources_to_binary=false' project.godot \
	|| die "editor/export/convert_text_resources_to_binary must be off in project.godot"
WANTED="$(sed -n 's/^config\/features=PackedStringArray("\([0-9.]*\)".*/\1/p' project.godot)"
# "4.8.stable.official.6b1d9928d" -> 4.8.stable, the name of its templates.
FOUND="$("$GODOT" --version | tail -n 1)"
[[ "$FOUND" =~ ^([0-9.]+)\.(stable)\.official ]] \
	|| die "Godot is '$FOUND'; the official templates only fit an official stable Godot"
NUMBER="${BASH_REMATCH[1]}"
[[ "$NUMBER" = "$WANTED" || "$NUMBER" = "$WANTED".* ]] || die "Godot is $NUMBER, the project needs $WANTED"

# --- the export templates ---------------------------------------------------

export XDG_DATA_HOME="$CACHE/godot-home/data" XDG_CONFIG_HOME="$CACHE/godot-home/config"
TEMPLATES="$XDG_DATA_HOME/godot/export_templates/$NUMBER.stable"
GODOT_HOME="$HOME"
# On a Mac Godot does not look at XDG_*, only at HOME. Docker needs the real one.
if [ "$(uname)" = Darwin ]; then
	GODOT_HOME="$CACHE/godot-home"
	TEMPLATES="$GODOT_HOME/Library/Application Support/Godot/export_templates/$NUMBER.stable"
fi

fetch_templates() {
	local source="https://github.com/godotengine/godot-builds/releases/download/$NUMBER-stable"
	local archive="Godot_v$NUMBER-stable_export_templates.tpz" sum meter=-sS file
	[ -t 2 ] && meter=--progress-bar
	WORK="$(mktemp -d "$CACHE/haalt.XXXXXX")"
	trap 'rm -rf "$WORK"' EXIT
	step "downloading the export templates of Godot $NUMBER (1.3 GB, once)"
	curl -fL --retry 3 -sS -o "$WORK/SHA512-SUMS.txt" "$source/SHA512-SUMS.txt" \
		|| die "cannot download $source/SHA512-SUMS.txt"
	sum="$(awk -v file="$archive" '$2 == file { print $1 }' "$WORK/SHA512-SUMS.txt")"
	[ -n "$sum" ] || die "the published sums do not name $archive"
	curl -fL --retry 3 "$meter" -o "$WORK/$archive" "$source/$archive" \
		|| die "cannot download $source/$archive"
	echo "$sum  $WORK/$archive" | sha512sum -c --quiet - \
		|| die "$archive does not have the published SHA512 sum"
	mkdir -p "$TEMPLATES"
	for file in "${TEMPLATE_FILES[@]}"; do
		unzip -p "$WORK/$archive" "templates/$file" >"$WORK/$file" || die "$archive has no $file"
		(cd "$WORK" && sha256sum "$file" >"$file.sha256")
		mv "$WORK/$file.sha256" "$WORK/$file" "$TEMPLATES/"
	done
	rm -rf "$WORK"
	trap - EXIT
}
mkdir -p "$CACHE"
(cd "$TEMPLATES" 2>/dev/null && sha256sum -c --status "${TEMPLATE_FILES[@]/%/.sha256}" 2>/dev/null) || fetch_templates
step "templates: $TEMPLATES"

# --- the game ---------------------------------------------------------------

# Godot must not import what is made here.
mkdir -p "$BUILD"
touch "$BUILD/.gdignore"
rm -rf "$EXTRA"
mkdir -p "$EXTRA"

# godot_run NAME ARGS... : Godot goes on after many a mistake and still exits
# 0, so its log decides too.
godot_run() {
	local log="$BUILD/$1.log" code=0
	shift
	HOME="$GODOT_HOME" "$GODOT" --headless --path "$ROOT" "$@" >"$log" 2>&1 || code=$?
	if [ "$code" -ne 0 ] || grep -qE '^(SCRIPT ERROR|ERROR|Parse Error)' "$log"; then
		grep -E -A2 'ERROR|Parse Error' "$log" | head -n 20 >&2 || true
		die "Godot failed (exit $code), see $log"
	fi
}
step "the Steam library"
"$ROOT/tools/haal_steam.sh" || die "no Steam library"
step "importing"
godot_run import --import
godot_run bijlagen --script res://tools/installer/bijlagen.gd -- "$EXTRA"

# in_image NAME ARGS... : runs a program in that image of the Dockerfile,
# as you and without a network, with the recipes and build/ where they are here.
# build/ is also at /colvekerels, for a program that writes down where it ran.
in_image() {
	local image="colvekerels-installer:$1"
	docker build -q --target "$1" -t "$image" - <"$ROOT/tools/installer/Dockerfile" >/dev/null \
		|| die "cannot make the docker image $image"
	shift
	docker run --rm --network none -u "$(id -u):$(id -g)" -e HOME=/tmp \
		-v "$ROOT/tools/installer:$ROOT/tools/installer:ro" -v "$BUILD:$BUILD" -v "$BUILD:/colvekerels" "$image" "$@"
}

# export_game PRESET FOLDER PROGRAM LIBRARY...
export_game() {
	local preset="$1" name="$2" program="$3" folder="$BUILD/$2" file
	shift 3
	rm -rf "$folder"
	mkdir -p "$folder"
	step "exporting version $VERSION for $preset"
	godot_run "export-$name" --export-release "$preset" "$folder/$program"
	for file in "$program" Colvekerels.pck "$@"; do
		[ -s "$folder/$file" ] || die "the export made no $file, see $BUILD/export-$name.log"
	done
	cp -r "$EXTRA/licenties" "$folder/licenties"
}

MADE=()

# --- Windows: the setup program ---------------------------------------------

make_windows() {
	local game="$BUILD/windows" setup="$BUILD/Colvekerels-$VERSION-setup.exe" nsis=(makensis)
	export_game Windows windows Colvekerels.exe barelymusiciangodot.dll colvekerels.dll joltc.dll toverlantaarn.dll \
		libgodotsteam.windows.template_release.x86_64.dll steam_api64.dll
	# What the uninstaller takes away: every file, then every folder, deepest first.
	(
		cd "$game"
		find . -type f -printf '%P\n' | LC_ALL=C sort | sed 's|/|\\|g; s|.*|Delete "$INSTDIR\\&"|'
		find . -mindepth 1 -type d -printf '%P\n' | LC_ALL=C sort -r | sed 's|/|\\|g; s|.*|RMDir "$INSTDIR\\&"|'
	) >"$EXTRA/bestanden.nsh"
	rm -f "$setup"
	[ "$NSIS" = local ] || nsis=(in_image nsis makensis)
	step "packing with makensis ($NSIS)"
	"${nsis[@]}" -V2 -WX "-DVERSIE=$VERSION" "-DSPEL=$game" "-DLIJST=$EXTRA" "-DICOON=$EXTRA/colvekerels.ico" \
		"-DUIT=$setup" "$ROOT/tools/installer/colvekerels.nsi" || die "makensis failed"
	[ -s "$setup" ] || die "makensis made no $setup"
	MADE+=("$setup")
}

# --- Arch Linux: the package ------------------------------------------------

make_arch() {
	local file game="$BUILD/linux" work="$BUILD/arch" package="$BUILD/colvekerels-$VERSION-1-x86_64.pkg.tar.zst"
	export_game Linux linux Colvekerels.x86_64 libbarelymusiciangodot.so libcolvekerels.so libjoltc.so libtoverlantaarn.so \
		libgodotsteam.linux.template_release.x86_64.so libsteam_api.so
	for file in "$game"/licenties/*; do
		tr -d '\r' <"$file" >"$work.txt"
		mv "$work.txt" "$file"
	done
	rm -rf "$work" "$package"
	mkdir -p "$work"
	cp "$ROOT"/tools/installer/arch/* "$ROOT/icon.svg" "$work/"
	step "packing with makepkg"
	# --nodeps: it only packs, so what the game needs to run need not be there.
	in_image arch env "VERSIE=$VERSION" SPEL=/colvekerels/linux ICOON=/colvekerels/arch/icon.svg \
		PKGDEST=/colvekerels PACKAGER=Colvekerels PKGEXT=.pkg.tar.zst \
		bash -c 'cd /colvekerels/arch && makepkg --nodeps --force' >"$BUILD/makepkg.log" 2>&1 \
		|| { tail -n 20 "$BUILD/makepkg.log" >&2; die "makepkg failed, see $BUILD/makepkg.log"; }
	[ -s "$package" ] || die "makepkg made no $package"
	MADE+=("$package")
}

[ "$WINDOWS" = 0 ] || make_windows
[ "$ARCH" = 0 ] || make_arch

step "done"
for file in "${MADE[@]}"; do
	echo "$(stat -c %s "$file") bytes"
	sha256sum "$file"
done
