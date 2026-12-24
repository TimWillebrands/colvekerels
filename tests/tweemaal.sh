#!/usr/bin/env bash
# Runs the tests twice and compares the logs. A test that plays the same way
# every time writes the same log twice, except for the port and the ids of
# the clients, which differ per run and are taken out first. Prints SAME or
# DIFFERS per test. Exits 0 when every test passed twice and wrote the same.
#
# One warning is taken out too: Jolt says so when its one worker thread falls
# behind on a busy machine. It then waits, and the physics come out the same.
#
# muziek_net has to pass twice but is not compared: it plays real music on the
# wall clock and logs the bars it got to.
#
#   GODOT=/path/to/godot tests/tweemaal.sh             # everything
#   GODOT=/path/to/godot tests/tweemaal.sh smoke loop   # only the tests named
#
# The logs stay in TWEEMAAL_LOGS (default: a new temporary folder): 1/ and 2/
# as the runs wrote them, n1/ and n2/ as they were compared.
set -u

cd "$(dirname "$0")/.." || exit 1
LOGS="${TWEEMAAL_LOGS:-$(mktemp -d)}"
mkdir -p "$LOGS"
JOLT_FELL_BEHIND="Jolt Physics job system exceeded the maximum number of jobs"

normalise() {
	local dir="$LOGS/$1" out="$LOGS/n$1" log id test_name peer
	rm -rf "$out"
	cp -r "$dir" "$out"
	find "$out" -name '*.exit' -delete
	rm -f "$out/import.log"
	find "$out" -name '*.log' -exec sed -i -E \
		"/$JOLT_FELL_BEHIND/,+1d; s#$dir#LOGS#g; s/port [0-9]+/port P/g; s/127\.0\.0\.1:[0-9]+/127.0.0.1:P/g" {} +
	for log in "$out"/*/*.log; do
		[ -e "$log" ] || continue
		id="$(sed -n -E 's/.*started as client, id ([0-9]+).*/\1/p' "$log" | head -1)"
		[ -n "$id" ] || continue
		test_name="$(basename "$(dirname "$log")")"
		peer="$(basename "$log" .log)"
		sed -i -E "s/\b$id\b/<$peer>/g" "$out/$test_name.log" "$out/$test_name"/*.log
	done
}

passed=0
for run in 1 2; do
	ALLES_LOGS="$LOGS/$run" tests/alles.sh "$@" >"$LOGS/$run.txt" || passed=1
	tail -1 "$LOGS/$run.txt"
	grep "^FAIL" "$LOGS/$run.txt"
	normalise "$run"
done

same=0
differs=0
while read -r _ name _; do
	if [ "$name" = muziek_net ]; then
		echo "SKIPPED $name  (runs on the wall clock)"
	elif diff -r "$LOGS/n1/$name.log" "$LOGS/n2/$name.log" >"$LOGS/$name.diff" \
		&& { [ ! -d "$LOGS/n1/$name" ] || diff -r "$LOGS/n1/$name" "$LOGS/n2/$name" >>"$LOGS/$name.diff"; }; then
		same=$((same + 1))
		echo "SAME    $name"
	else
		differs=$((differs + 1))
		echo "DIFFERS $name  (see $LOGS/$name.diff)"
		head -6 "$LOGS/$name.diff"
	fi
done < <(grep -E "^(PASS|FAIL) " "$LOGS/1.txt")
echo "--- $same of $((same + differs)) wrote the same logs twice (logs in $LOGS)"
[ "$passed" -eq 0 ] && [ "$differs" -eq 0 ] && [ "$same" -gt 0 ]
