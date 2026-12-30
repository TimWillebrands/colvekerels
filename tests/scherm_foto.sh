#!/usr/bin/env bash
# Photographs the screens (tests/scherm_foto.gd) into a folder:
#   tests/scherm_foto.sh [folder]
set -euo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-/tmp/foto}"
m() { echo "--with=$1:res://modules/$1/$1.tscn"; }
tools/met_scherm.sh 1920x1080 "${GODOT:-godot}" --audio-driver Dummy --path . --resolution 1920x1080 -- --solo \
	--ruleset=res://tests/oefenkaal.tscn --level="${LEVEL:-res://tests/bestorming_baan.tscn}" \
	$(for name in waarden ambachten aanwas schatkist torens aanvoer geesten bestorming bouwmenu; do m $name; done) \
	"--with=foto:res://tests/scherm_foto.gd" "$(m scherm)" "--foto-map=$OUT" --quit-after=90
