#!/usr/bin/env bash
# A guest with another version of the game is sent back with a clear word; one
# with the same version plays.
. "$(dirname "$0")/net.sh"

GAME=(--ruleset=speelgoed --level=res://tests/smoke_baan.tscn)
host zelfde,oud "${GAME[@]}" --quit-after=12
join zelfde --quit-after=6
join oud --versie=0.0.1 --quit-after=6
wait_peers

failed=0
check() {
	if grep -q "$3" "$LOGS/$2.log"; then echo "ok   $1"; else echo "FAIL $1"; failed=1; fi
}
check "the same version plays" zelfde "match 'speelgoed' started as client"
check "another version is told" oud "De waard speelt versie .*, jij 0.0.1"
if grep -q "started as client" "$LOGS/oud.log"; then echo "FAIL another version still plays"; failed=1; fi
[ "${EXIT[oud]}" -eq 3 ] || { echo "FAIL exit code ${EXIT[oud]}, expected 3"; failed=1; }
echo "--- logs in $LOGS"
exit "$failed"
