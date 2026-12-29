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
#   ALLEEN=duinen tools/toon_sfeer.sh          only this ruleset
#   BEELD=lantaarn tools/toon_sfeer.sh         drawn by the lantern, our own renderer
#                                              (default hoog; sfeer/beeld/beeld.gd)
#
# A new level gets a line in LEVELS: its ruleset, the shots that show it well,
# and which module knows those shots: baan (tests/baan_shot_module.gd) or, for a
# level with hills, landschap (tests/landschap_shot_module.gd).
# GODOT is the Godot binary (default: godot). Needs xvfb-run and ImageMagick.
set -euo pipefail

OUT="$(realpath -m "${1:-/tmp/sfeer}")"
cd "$(dirname "$0")/.."

# RULESET:SHOT,SHOT,...[:MODULE]
LEVELS=(
	"korpshuis:zaal,erf,huis"
	"proefbaan:hof"
	"duinen:wagen,bos,kamp,vallei:landschap"
	"stroe:kerk,dijk,hoeve:landschap"
	"wiron:steiger,kerkplein,straat,daken:landschap"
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
	IFS=: read -r level shots module <<<"$entry"
	[[ -z "${ALLEEN:-}" || "$ALLEEN" == "$level" ]] || continue
	if [[ "${module:-baan}" == landschap ]]; then
		photo=(--with=foto:res://tests/landschap_shot_module.gd "--foto-dir=$OUT/$level" "--foto-shots=$shots")
	else
		photo=(--with=baanfoto:res://tests/baan_shot_module.gd "--baan-dir=$OUT/$level" "--baan-shots=$shots")
	fi
	mkdir -p "$OUT/$level"
	# One run after another: two virtual displays at once can take each other's number.
	timeout 180 xvfb-run -a -s "-screen 0 1600x900x24" "${GODOT:-godot}" --path . --resolution 1600x900 -- \
		--solo "--beeld=${BEELD:-hoog}" "--ruleset=$level" --veldtocht-bestand=geen --hoeden-bestand=geen \
		"${photo[@]}" \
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
