#!/usr/bin/env bash
# Runs every test in tests/ and prints one line per test: PASS or FAIL, the
# seconds it took and where its log is. Exits 0 when all passed.
#
#   GODOT=/path/to/godot tests/alles.sh            # everything
#   GODOT=/path/to/godot tests/alles.sh loop torens # only the tests named
#   tests/alles.sh --lijst                          # the names
#
# It first lets Godot import new and changed assets, because a sound or model
# that is not imported yet fails a test for the wrong reason. ALLES_IMPORT=0
# skips that.
#
# A test is one line in the table below: a name, then the command. A module
# test is a headless solo match with the test added with --with; a net test is
# its own script. Add a line when you add a test.
set -u

GODOT="${GODOT:-godot}"
export GODOT
cd "$(dirname "$0")/.." || exit 1
LOGS="${ALLES_LOGS:-$(mktemp -d)}"
mkdir -p "$LOGS"
LIMIT="${ALLES_LIMIT:-240}"

KAAL="--ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn"
SOLO="$GODOT --headless --path . -- --solo"

TESTS=(
	"loop|$SOLO --ruleset=speelgoed --with=loop:res://tests/loop_module.gd"
	"dras|$SOLO --ruleset=speelgoed --with=dras:res://tests/dras_module.gd"
	"veennevel|$SOLO --ruleset=speelgoed --with=veennevel:res://tests/veennevel_module.gd"
	"opstap|$SOLO --ruleset=speelgoed --with=opstap:res://tests/opstap_module.gd"
	"surf|$GODOT --headless --fixed-fps 60 --path . -- --solo --ruleset=speelgoed --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=surf:res://tests/surf_module.gd"
	"glijbanen|$GODOT --headless --fixed-fps 60 --path . -- --solo $KAAL --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/glijbanen_module.gd"
	"baan|$SOLO --level=res://levels/kaasmarkt.tscn --with=baan:res://tests/baan_module.gd"
	"figuur|$SOLO --level=res://tests/kaasmarkt_baan.tscn --with=figuur:res://tests/figuur_module.gd"
	"geesten|$SOLO $KAAL --with=geesten:res://modules/geesten/geesten.tscn --with=test:res://tests/geesten_module.gd"
	"inslag|$SOLO $KAAL --with=geesten:res://modules/geesten/geesten.tscn --with=test:res://tests/inslag_module.gd"
	"golven|$SOLO $KAAL --with=schatkist:res://modules/schatkist/schatkist.tscn --with=golven:res://modules/golven/golven.tscn --with=test:res://tests/golven_module.gd"
	"schatkist|$SOLO $KAAL --with=schatkist:res://modules/schatkist/schatkist.tscn --with=test:res://tests/schatkist_module.gd"
	"torens|$SOLO $KAAL --with=torens:res://modules/torens/torens.tscn --with=test:res://tests/torens_module.gd"
	"ambachten|$SOLO $KAAL --with=ambachten:res://modules/ambachten/ambachten.tscn --with=test:res://tests/ambachten_module.gd"
	"aanwas|$SOLO $KAAL --with=ambachten:res://modules/ambachten/ambachten.tscn --with=aanwas:res://modules/aanwas/aanwas.tscn --with=test:res://tests/aanwas_module.gd"
	"aanwas_boog|$SOLO $KAAL --with=test:res://tests/aanwas_boog_module.gd"
	"effecten|$SOLO $KAAL --with=effecten:res://modules/effecten/effecten.tscn --with=test:res://tests/effecten_module.gd"
	"bouwsels|$SOLO $KAAL --with=torens:res://modules/torens/torens.tscn --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/bouwsels_module.gd"
	"ritten|$SOLO $KAAL --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/ritten_module.gd"
	"navigatie|$GODOT --headless --fixed-fps 60 --path . -- --solo --ruleset=speelgoed --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=navigatie:res://tests/navigatie_module.gd"
	"bouwmenu|$SOLO $KAAL --with=torens:res://modules/torens/torens.tscn --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=bouwmenu:res://modules/bouwmenu/bouwmenu.tscn --with=test:res://tests/bouwmenu_module.gd"
	"smoke|tests/smoke.sh"
	"geesten_net|tests/geesten_net.sh"
	"golven_net|tests/golven_net.sh"
	"torens_net|tests/torens_net.sh"
	"bouwsels_net|tests/bouwsels_net.sh"
	"ritten_net|tests/ritten_net.sh"
	"aanwas_net|tests/aanwas_net.sh"
	"figuur_net|tests/figuur_net.sh"
	"kaasmarkt_net|tests/kaasmarkt_net.sh"
	"speel|$SOLO --ruleset=kaasmarkt --with=speel:res://tests/speel_module.gd --speel-tempo=8"
)

if [ "${1:-}" = "--lijst" ]; then
	for entry in "${TESTS[@]}"; do echo "${entry%%|*}"; done
	exit 0
fi

if [ "${ALLES_IMPORT:-1}" != "0" ]; then
	timeout 600 "$GODOT" --headless --path . --import >"$LOGS/import.log" 2>&1 \
		|| echo "WARN import exited $? (see $LOGS/import.log)"
fi

failed=0
ran=0
for entry in "${TESTS[@]}"; do
	name="${entry%%|*}"
	command="${entry#*|}"
	if [ "$#" -gt 0 ]; then
		wanted=0
		for pick in "$@"; do [ "$pick" = "$name" ] && wanted=1; done
		[ "$wanted" -eq 1 ] || continue
	fi
	ran=$((ran + 1))
	started=$(date +%s)
	# shellcheck disable=SC2086
	timeout "$LIMIT" $command >"$LOGS/$name.log" 2>&1
	code=$?
	took=$(( $(date +%s) - started ))
	verdict=PASS
	if [ "$code" -ne 0 ]; then
		verdict=FAIL
		failed=$((failed + 1))
	fi
	printf '%-4s %-14s %4ss  exit %-3s %s\n' "$verdict" "$name" "$took" "$code" "$LOGS/$name.log"
done
echo "--- $((ran - failed)) of $ran passed (logs in $LOGS)"
[ "$failed" -eq 0 ] && [ "$ran" -gt 0 ]
