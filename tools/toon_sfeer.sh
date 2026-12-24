#!/usr/bin/env bash
# Photographs the levels as the game shows them, to judge the look by eye
# against docs/stijl/ (docs/design.md, "Before you say it is done"):
#
#   tools/toon_sfeer.sh [OUT_DIR]        # default /tmp/sfeer
#
# It writes OUT_DIR/LEVEL/SHOT.png and one sheet of all of them,
# OUT_DIR/sfeer.jpg. Open the sheet, and the pictures for detail.
#
#   UUR=nacht tools/toon_sfeer.sh /tmp/nacht   every level in sfeer/nacht.tscn,
#                                              to judge an hour before a level
#                                              uses it
#   LENS=uit tools/toon_sfeer.sh               the bare picture, without the lens
#
# A new level gets a line in LEVELS: its ruleset and the shots of
# tests/baan_shot_module.gd that show it well.
# GODOT is the Godot binary (default: godot). Needs xvfb-run and ImageMagick.
set -euo pipefail

OUT="$(realpath -m "${1:-/tmp/sfeer}")"
cd "$(dirname "$0")/.."

# RULESET:SHOT,SHOT,...
LEVELS=(
	"kaasmarkt:markt,beek,poort"
	"warande:markt,veld"
	"proefbaan:hof"
)

EXTRA=()
if [[ -n "${UUR:-}" || -n "${LENS:-}" ]]; then
	EXTRA+=("--with=uur:res://tests/uur_module.gd")
	[[ -n "${UUR:-}" ]] && EXTRA+=("--uur=$UUR")
	[[ -n "${LENS:-}" ]] && EXTRA+=("--lens=$LENS")
fi

pictures=()
failed=0
for entry in "${LEVELS[@]}"; do
	level="${entry%%:*}"
	shots="${entry#*:}"
	mkdir -p "$OUT/$level"
	# One run after another: two virtual displays at once can take each other's number.
	timeout 180 xvfb-run -a -s "-screen 0 1600x900x24" "${GODOT:-godot}" --path . --resolution 1600x900 -- \
		--solo "--ruleset=$level" --veldtocht-bestand=geen --hoeden-bestand=geen \
		--with=baanfoto:res://tests/baan_shot_module.gd "--baan-dir=$OUT/$level" "--baan-shots=$shots" \
		"${EXTRA[@]}" >"$OUT/$level/godot.log" 2>&1 || true
	if grep -E "SHADER ERROR|SCRIPT ERROR|Parse Error" "$OUT/$level/godot.log" | head -5; then
		failed=1
	fi
	for shot in ${shots//,/ }; do
		if [[ -f "$OUT/$level/$shot.png" ]]; then
			pictures+=("$OUT/$level/$shot.png")
			echo "-> $OUT/$level/$shot.png"
		else
			echo "missing: $OUT/$level/$shot.png (see $OUT/$level/godot.log)" >&2
			failed=1
		fi
	done
done

if [[ ${#pictures[@]} -gt 0 ]]; then
	montage "${pictures[@]}" -resize 800x450 -tile 2x -geometry +3+3 -background black "$OUT/sfeer.jpg"
	echo "-> $OUT/sfeer.jpg   compare with docs/stijl/"
fi
exit "$failed"
