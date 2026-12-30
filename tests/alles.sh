#!/usr/bin/env bash
# Runs every test in tests/ and prints one line per test: PASS or FAIL, the
# seconds it took and where its log is. Exits 0 when all passed.
#
#   GODOT=/path/to/godot tests/alles.sh            # everything
#   GODOT=/path/to/godot tests/alles.sh loop torens # only the tests named
#   tests/alles.sh --lijst                          # the names
#
# A test whose log has a script error fails with exit 70, whatever the test
# itself concluded: Godot runs on past a script that does not compile. A test
# that was killed before it could say how it ended fails with exit 71.
#
# The tests run side by side, ALLES_JOBS at a time (default: one per core).
# Each runs at a fixed 60 frames per second with a fixed seed, so it does not
# wait for the wall clock and plays the same way every time, however busy the
# machine is. tests/tweemaal.sh checks that. Three tests are the exception:
# muziekkamer, muziek_net and babbel_klank play real music, which runs on the
# clock of the sound card, so they take the seconds they take and are not the
# same twice.
# effecten has the music playing too, but looks only at what the game's own
# clock decides.
#
# It first builds the Slarp core when slarp/ changed since the last build, and
# stops when the core's own tests fail.
#
# Then it lets Godot import new and changed assets, because a sound or model
# that is not imported yet fails a test for the wrong reason. It skips that
# when no file changed since the last time. ALLES_IMPORT=0 always skips it,
# ALLES_IMPORT=1 never does.
#
# A test is one line in the table below: a name, then the command. A module
# test is a headless solo match with the test added with --with; a net test is
# its own script, built on tests/net.sh. Add a line when you add a test. They
# start in this order: the longest first, so that none runs on by itself at the
# end. The lines come out as the tests end.
set -u

GODOT="${GODOT:-godot}"
export GODOT
cd "$(dirname "$0")/.." || exit 1
LOGS="${ALLES_LOGS:-$(mktemp -d)}"
mkdir -p "$LOGS"
if [ "${1:-}" != "--lijst" ] && ! tools/bouw_slarp.sh --zo-nodig >"$LOGS/slarp.log" 2>&1; then
	cat "$LOGS/slarp.log"
	exit 1
fi
. tests/thuis.sh
LIMIT="${ALLES_LIMIT:-240}"
SCRIPT_ERROR=70
NO_VERDICT=71
JOBS="${ALLES_JOBS:-$(nproc)}"

KAAL="--ruleset=res://tests/oefenkaal.tscn --level=res://tests/oefenbaan.tscn"
# A campaign must not take a test elsewhere when it wins, nor remember it.
SOLO="$GODOT --headless --fixed-fps 60 --path . -- --solo --seed=1 --veldtocht-terug=0 --veldtocht-bestand=geen --hoeden-bestand=geen"
# The toy on a frozen level, so the real levels can change freely.
SPEELGOED="--ruleset=speelgoed --level=res://tests/smoke_baan.tscn"

TESTS=(
	"muziekkamer|$SOLO --ruleset=muziekkamer --muziek-zonder-beeld --with=test:res://tests/muziekkamer_module.gd"
	"muziekkamer_stil|$SOLO --ruleset=muziekkamer --muziekkamer-stil --with=test:res://tests/muziekkamer_module.gd"
	"muziekkamer_zonder|$SOLO $KAAL --muziekkamer-zonder --with=muziekkamer:res://modules/muziekkamer/muziekkamer.tscn --with=test:res://tests/muziekkamer_module.gd"
	"muziek_net|tests/muziek_net.sh"
	"wiron_spel|$SOLO --ruleset=wiron --with=wiron:res://tests/wiron_module.gd"
	"korpshuis_terug|$SOLO --ruleset=korpshuis --with=test:res://tests/korpshuis_module.gd --korpshuis-alleen=terug"
	"duinen_net|tests/duinen_net.sh"
	"spel_net|tests/spel_net.sh"
	"parcours_net|tests/parcours_net.sh"
	"steam_net|tests/steam_net.sh"
	"korpshuis|$SOLO --ruleset=korpshuis --with=test:res://tests/korpshuis_module.gd --korpshuis-zonder=terug"
	"surf|$SOLO $SPEELGOED --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=surf:res://tests/surf_module.gd"
	"muziek|$SOLO $KAAL --with=muziek:res://modules/muziek/muziek.tscn --with=test:res://tests/muziek_module.gd"
	"babbel_klank|$SOLO $KAAL --with=muziek:res://modules/muziek/muziek.tscn --muziek-zonder-beeld --with=test:res://tests/babbel_module.gd"
	"babbel|$SOLO $KAAL --with=muziek:res://modules/muziek/muziek.tscn --with=test:res://tests/babbel_module.gd"
	"smoke|tests/smoke.sh"
	"start|$SOLO --ruleset=proefbaan --with=test:res://tests/start_module.gd"
	"loop|$SOLO $SPEELGOED --with=loop:res://tests/loop_module.gd"
	"dras|$SOLO $SPEELGOED --with=dras:res://tests/dras_module.gd"
	"veennevel|$SOLO $SPEELGOED --with=veennevel:res://tests/veennevel_module.gd"
	"opstap|$SOLO $SPEELGOED --with=opstap:res://tests/opstap_module.gd"
	"kijker|$SOLO $SPEELGOED --with=kijker:res://tests/kijker_module.gd"
	"glijbanen|$SOLO $KAAL --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/glijbanen_module.gd"
	"figuur|$SOLO --ruleset=res://tests/oefenspel.tscn --level=res://tests/oefenbaan.tscn --with=figuur:res://tests/figuur_module.gd"
	"geesten|$SOLO $KAAL --with=geesten:res://modules/geesten/geesten.tscn --with=test:res://tests/geesten_module.gd"
	"streken|$SOLO $KAAL --with=geesten:res://modules/geesten/geesten.tscn --with=streken:res://modules/streken/streken.tscn --with=test:res://tests/streken_module.gd"
	"inslag|$SOLO $KAAL --with=geesten:res://modules/geesten/geesten.tscn --with=test:res://tests/inslag_module.gd"
	"slag|$SOLO $KAAL --with=geesten:res://modules/geesten/geesten.tscn --with=test:res://tests/slag_module.gd"
	"aanvoer|$SOLO --ruleset=res://tests/oefenkaal.tscn --level=res://tests/aanvoer_baan.tscn --with=torens:res://modules/torens/torens.tscn --with=aanvoer:res://modules/aanvoer/aanvoer.tscn --with=test:res://tests/aanvoer_module.gd"
	"bestorming|$SOLO --ruleset=res://tests/oefenkaal.tscn --level=res://tests/bestorming_baan.tscn --with=geesten:res://modules/geesten/geesten.tscn --with=bestorming:res://modules/bestorming/bestorming.tscn --with=test:res://tests/bestorming_module.gd"
	"agenda|$SOLO --ruleset=duinen --with=test:res://tests/agenda_module.gd"
	"golven|$SOLO $KAAL --with=schatkist:res://modules/schatkist/schatkist.tscn --with=golven:res://modules/golven/golven.tscn --with=test:res://tests/golven_module.gd"
	"schatkist|$SOLO $KAAL --with=schatkist:res://modules/schatkist/schatkist.tscn --with=test:res://tests/schatkist_module.gd"
	"torens|$SOLO $KAAL --with=torens:res://modules/torens/torens.tscn --with=test:res://tests/torens_module.gd"
	"ambachten|$SOLO $KAAL --with=ambachten:res://modules/ambachten/ambachten.tscn --with=test:res://tests/ambachten_module.gd"
	"aanwas|$SOLO $KAAL --with=ambachten:res://modules/ambachten/ambachten.tscn --with=aanwas:res://modules/aanwas/aanwas.tscn --with=test:res://tests/aanwas_module.gd"
	"web|$SOLO $KAAL --with=test:res://tests/web_module.gd"
	"kunsten|$SOLO $KAAL --with=kunsten:res://modules/kunsten/kunsten.tscn --with=test:res://tests/kunsten_module.gd"
	"knal|$SOLO $KAAL --with=test:res://tests/knal_module.gd"
	"landschap|$SOLO --ruleset=res://tests/oefenkaal.tscn --level=res://tests/landschap_baan.tscn --with=geesten:res://modules/geesten/geesten.tscn --with=torens:res://modules/torens/torens.tscn --with=test:res://tests/landschap_module.gd"
	"duinen|$SOLO --ruleset=res://tests/oefenkaal.tscn --level=res://levels/duinen.tscn --with=geesten:res://modules/geesten/geesten.tscn --with=torens:res://modules/torens/torens.tscn --with=duinen:res://tests/duinen_module.gd"
	"stroe|$SOLO --ruleset=res://tests/oefenkaal.tscn --level=res://levels/stroe.tscn --with=geesten:res://modules/geesten/geesten.tscn --with=torens:res://modules/torens/torens.tscn --with=stroe:res://tests/stroe_module.gd"
	"wiron|$SOLO --ruleset=res://tests/oefenkaal.tscn --level=res://levels/wiron.tscn --with=geesten:res://modules/geesten/geesten.tscn --with=torens:res://modules/torens/torens.tscn --with=wiron:res://tests/wiron_module.gd"
	"pop|$SOLO $KAAL --with=ambachten:res://modules/ambachten/ambachten.tscn --with=aanwas:res://modules/aanwas/aanwas.tscn --with=hoeden:res://modules/hoeden/hoeden.tscn --with=test:res://tests/pop_module.gd"
	"aanwas_boog|$SOLO $KAAL --with=test:res://tests/aanwas_boog_module.gd"
	"pers|$SOLO $KAAL --with=test:res://tests/pers_module.gd"
	"effecten|$SOLO $KAAL --with=effecten:res://modules/effecten/effecten.tscn --with=muziek:res://modules/muziek/muziek.tscn --muziek-zonder-beeld --with=test:res://tests/effecten_module.gd"
	"bouwsels|$SOLO $KAAL --with=torens:res://modules/torens/torens.tscn --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/bouwsels_module.gd"
	"ritten|$SOLO $KAAL --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/ritten_module.gd"
	"navigatie|$SOLO $SPEELGOED --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=navigatie:res://tests/navigatie_module.gd"
	"bouwmenu|$SOLO $KAAL --with=torens:res://modules/torens/torens.tscn --with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=bouwmenu:res://modules/bouwmenu/bouwmenu.tscn --with=test:res://tests/bouwmenu_module.gd"
	"scherm|$SOLO $KAAL --with=bouwmenu:res://modules/bouwmenu/bouwmenu.tscn --with=nep:res://tests/scherm_nep.gd"
	"gildetafel|$SOLO --ruleset=res://tests/oefenkaal.tscn --level=res://tests/gildetafel_baan.tscn --with=test:res://tests/gildetafel_module.gd"
	"parcours|$SOLO --ruleset=korpshuis --with=test:res://tests/parcours_module.gd --parcours-bestand=user://parcours-toets.json"
	"geesten_net|tests/geesten_net.sh"
	"geesten_streken_net|tests/geesten_streken_net.sh"
	"kunsten_net|tests/kunsten_net.sh"
	"golven_net|tests/golven_net.sh"
	"torens_net|tests/torens_net.sh"
	"bouwsels_net|tests/bouwsels_net.sh"
	"ritten_net|tests/ritten_net.sh"
	"aanwas_net|tests/aanwas_net.sh"
	"figuur_net|tests/figuur_net.sh"
	"hoeden_net|tests/hoeden_net.sh"
	"hoeden_reis_net|tests/hoeden_reis_net.sh"
	"speel|$SOLO --ruleset=res://tests/oefenspel.tscn --with=speel:res://tests/speel_module.gd --speel-tempo=8"
	"reis_net|tests/reis_net.sh"
	"versie_net|tests/versie_net.sh"
	"steam_kamer|$GODOT --headless --path . --script res://tests/steam_kamer.gd"
	"veldtocht_net|tests/veldtocht_net.sh"
	"veldtocht|$SOLO --ruleset=res://tests/veldtocht_hub.tscn --with=test:res://tests/veldtocht_module.gd --veldtocht-terug=1 --veldtocht-bestand=user://veldtocht-toets.json"
	"schriften|$GODOT --headless --path . --script res://tests/schriften.gd"
	"naden|python3 tools/keur_naden.py"
)

if [ "${1:-}" = "--lijst" ]; then
	for entry in "${TESTS[@]}"; do echo "${entry%%|*}"; done
	exit 0
fi

STAMP=.godot/alles_import
# What an import depends on: the Godot that does it, the assets with their size
# and change time (which also moves when a file is put back with an old date),
# and which scenes, scripts and classes there are. Godot reads what is in a
# scene or a script when it runs, so a change in one needs no import.
fingerprint() {
	local elsewhere=(\( -path './.*' -o -path ./build -o -path ./docs -o -path ./slarp -o -path ./tests/thuis \) -prune)
	{
		command -v "$GODOT"
		find . "${elsewhere[@]}" \
			-o -type f \( -name '*.gd' -o -name '*.tscn' -o -name '*.tres' -o -name '*.gdshader' \) -printf '%p\n' \
			-o -type f ! -name '*.sh' ! -name '*.py' ! -name '*.md' -printf '%p %s %C@\n' | sort
		find . "${elsewhere[@]}" -o -type f -name '*.gd' -print0 | sort -z | xargs -0 grep -HE '^(class_name|extends|@icon)'
	} | sha256sum
}
FOUND="$(fingerprint)"
changed_since_last_import() {
	[ "$(cat "$STAMP" 2>/dev/null)" != "$FOUND" ]
}
case "${ALLES_IMPORT:-}" in
	0) import=no ;;
	1) import=yes ;;
	*) import=no; changed_since_last_import && import=yes ;;
esac
if [ "$import" = yes ]; then
	if timeout 600 "$GODOT" --headless --path . --import >"$LOGS/import.log" 2>&1; then
		echo "$FOUND" >"$STAMP"
	else
		echo "WARN import exited $? (see $LOGS/import.log)"
	fi
fi

# Milliseconds; EPOCHREALTIME would follow the locale's decimal comma.
now_ms() {
	echo $(($(date +%s%N) / 1000000))
}

run_test() {
	local name="$1" command="$2" started code took
	started="$(now_ms)"
	# shellcheck disable=SC2086
	LOGS="$LOGS/$name" timeout "$LIMIT" $command >"$LOGS/$name.log" 2>&1
	code=$?
	if [ "$code" -eq 0 ] && grep -rqs "SCRIPT ERROR\|Parse Error" "$LOGS/$name.log" "$LOGS/$name"; then
		code=$SCRIPT_ERROR
	fi
	took=$(($(now_ms) - started))
	echo "$code $took" >"$LOGS/$name.exit"
	report "$name" "$code" "$took"
}

report() {
	local name="$1" code="$2" took="$3" verdict=PASS
	[ "$code" -eq 0 ] || verdict=FAIL
	printf '%-4s %-19s %3d.%ds  exit %-3s %s\n' "$verdict" "$name" "$((took / 1000))" "$((took % 1000 / 100))" "$code" "$LOGS/$name.log"
}

names=()
suite_started="$(now_ms)"
for entry in "${TESTS[@]}"; do
	name="${entry%%|*}"
	if [ "$#" -gt 0 ]; then
		wanted=0
		for pick in "$@"; do [ "$pick" = "$name" ] && wanted=1; done
		[ "$wanted" -eq 1 ] || continue
	fi
	while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do wait -n; done
	run_test "$name" "${entry#*|}" &
	names+=("$name")
done
wait

failed=0
for name in "${names[@]}"; do
	if [ ! -f "$LOGS/$name.exit" ]; then
		report "$name" "$NO_VERDICT" 0
		failed=$((failed + 1))
	elif read -r code _ <"$LOGS/$name.exit" && [ "$code" -ne 0 ]; then
		failed=$((failed + 1))
	fi
done
ran=${#names[@]}
took=$(($(now_ms) - suite_started))
printf -- '--- %d of %d passed in %d.%d s (logs in %s)\n' "$((ran - failed))" "$ran" "$((took / 1000))" "$((took % 1000 / 100))" "$LOGS"
[ "$failed" -eq 0 ] && [ "$ran" -gt 0 ]
