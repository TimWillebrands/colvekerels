#!/usr/bin/env bash
# Makes the Windows installer, from a clean clone to one file:
#
#   tools/maak_installer.sh      # build/Colvekerels-VERSION-setup.exe
#
# The version is `config/version` in project.godot. The export itself is the
# preset "Windows" in export_presets.cfg, the setup program is
# tools/installer/colvekerels.nsi.
#
# Needs Godot (GODOT=/path/to/godot for another than the one on PATH), curl,
# unzip, and makensis 3 or docker: without makensis it runs the one in the
# pinned image of tools/installer/Dockerfile.
#
# The first time it downloads the official export templates of this Godot
# (1.3 GB), checks them against the published SHA512 sums, and keeps the one
# for Windows (100 MB) in COLVEKERELS_CACHE, by default
# ~/.cache/colvekerels-installer. Godot runs with that as its home, so your
# own editor settings and templates are neither used nor touched.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$PWD"
GODOT="${GODOT:-godot}"
CACHE="${COLVEKERELS_CACHE:-${XDG_CACHE_HOME:-$HOME/.cache}/colvekerels-installer}"
BUILD="$ROOT/build"
GAME="$BUILD/windows"
EXTRA="$BUILD/bijlagen"
IMAGE="colvekerels-installer:nsis"
TEMPLATE="windows_release_x86_64.exe"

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
if command -v makensis >/dev/null; then
	NSIS=local
	case "$(makensis -VERSION)" in
		v3.*) ;;
		*) die "makensis is $(makensis -VERSION), need version 3" ;;
	esac
elif command -v docker >/dev/null; then
	NSIS=docker
	docker info >/dev/null 2>&1 || die "no makensis, and docker does not answer (is the daemon running, may you use it?)"
else
	die "missing: makensis (package nsis), or docker to run it in"
fi

VERSION="$(sed -n 's/^config\/version="\(.*\)"$/\1/p' project.godot)"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] \
	|| die "config/version in project.godot is '$VERSION', expected something like 1.2.3"
# On (Godot's default), the export empties packed arrays of our resources: see
# "The Windows installer" in README.md.
grep -qx 'export/convert_text_resources_to_binary=false' project.godot \
	|| die "editor/export/convert_text_resources_to_binary must be off in project.godot"
WANTED="$(sed -n 's/^config\/features=PackedStringArray("\([0-9.]*\)".*/\1/p' project.godot)"
# "4.8.stable.official.6b1d9928d" -> 4.8.stable, the name of its templates.
FOUND="$("$GODOT" --version | tail -n 1)"
[[ "$FOUND" =~ ^([0-9.]+)\.(stable)\.official ]] \
	|| die "Godot is '$FOUND'; the official templates only fit an official stable Godot"
NUMBER="${BASH_REMATCH[1]}"
[[ "$NUMBER" = "$WANTED" || "$NUMBER" = "$WANTED".* ]] || die "Godot is $NUMBER, the project needs $WANTED"

# --- the export template ----------------------------------------------------

export XDG_DATA_HOME="$CACHE/godot-home/data" XDG_CONFIG_HOME="$CACHE/godot-home/config"
TEMPLATES="$XDG_DATA_HOME/godot/export_templates/$NUMBER.stable"

fetch_template() {
	local source="https://github.com/godotengine/godot-builds/releases/download/$NUMBER-stable"
	local archive="Godot_v$NUMBER-stable_export_templates.tpz" sum meter=-sS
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
	unzip -p "$WORK/$archive" "templates/$TEMPLATE" >"$WORK/$TEMPLATE" \
		|| die "$archive has no $TEMPLATE"
	(cd "$WORK" && sha256sum "$TEMPLATE" >"$TEMPLATE.sha256")
	mkdir -p "$TEMPLATES"
	mv "$WORK/$TEMPLATE.sha256" "$WORK/$TEMPLATE" "$TEMPLATES/"
	rm -rf "$WORK"
	trap - EXIT
}
mkdir -p "$CACHE"
(cd "$TEMPLATES" 2>/dev/null && sha256sum -c --status "$TEMPLATE.sha256" 2>/dev/null) || fetch_template
step "template: $TEMPLATES/$TEMPLATE"

# --- the game ---------------------------------------------------------------

# Godot must not import what is made here.
mkdir -p "$BUILD"
touch "$BUILD/.gdignore"
rm -rf "$GAME" "$EXTRA"
mkdir -p "$GAME" "$EXTRA"

# godot_run NAME ARGS... : Godot goes on after many a mistake and still exits
# 0, so its log decides too.
godot_run() {
	local log="$BUILD/$1.log" code=0
	shift
	"$GODOT" --headless --path "$ROOT" "$@" >"$log" 2>&1 || code=$?
	if [ "$code" -ne 0 ] || grep -qE '^(SCRIPT ERROR|ERROR|Parse Error)' "$log"; then
		grep -E -A2 'ERROR|Parse Error' "$log" | head -n 20 >&2 || true
		die "Godot failed (exit $code), see $log"
	fi
}
step "importing"
godot_run import --import
step "exporting version $VERSION"
godot_run export --export-release Windows "$GAME/Colvekerels.exe"
for file in Colvekerels.exe Colvekerels.pck barelymusiciangodot.dll; do
	[ -s "$GAME/$file" ] || die "the export made no $file, see $BUILD/export.log"
done
godot_run bijlagen --script res://tools/installer/bijlagen.gd -- "$EXTRA"
mv "$EXTRA/licenties" "$GAME/licenties"

# --- the setup program ------------------------------------------------------

# What the uninstaller takes away: every file, then every folder, deepest first.
(
	cd "$GAME"
	find . -type f -printf '%P\n' | LC_ALL=C sort | sed 's|/|\\|g; s|.*|Delete "$INSTDIR\\&"|'
	find . -mindepth 1 -type d -printf '%P\n' | LC_ALL=C sort -r | sed 's|/|\\|g; s|.*|RMDir "$INSTDIR\\&"|'
) >"$EXTRA/bestanden.nsh"

SETUP="$BUILD/Colvekerels-$VERSION-setup.exe"
rm -f "$SETUP"
nsis() {
	if [ "$NSIS" = local ]; then
		makensis "$@"
	else
		docker build -q --target nsis -t "$IMAGE" - <"$ROOT/tools/installer/Dockerfile" >/dev/null \
			|| die "cannot build the docker image with makensis"
		docker run --rm --network none -u "$(id -u):$(id -g)" -e HOME=/tmp \
			-v "$ROOT/tools/installer:$ROOT/tools/installer:ro" -v "$BUILD:$BUILD" "$IMAGE" makensis "$@"
	fi
}
step "packing with makensis ($NSIS)"
nsis -V2 -WX "-DVERSIE=$VERSION" "-DSPEL=$GAME" "-DLIJST=$EXTRA" "-DICOON=$EXTRA/colvekerels.ico" \
	"-DUIT=$SETUP" "$ROOT/tools/installer/colvekerels.nsi" || die "makensis failed"
[ -s "$SETUP" ] || die "makensis made no $SETUP"

step "done"
ls -l "$SETUP" | awk '{ print $5 " bytes" }'
sha256sum "$SETUP"
