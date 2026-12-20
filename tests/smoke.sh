#!/usr/bin/env bash
# End-to-end smoke test: a headless host, a client that strikes a ball and
# blast-jumps, and a client that joins late. Passes when all three agree.
# It plays on tests/smoke_baan.tscn, a frozen copy of the first test course,
# so that the real levels can change freely.
#
#   GODOT=/path/to/godot tests/smoke.sh
set -u

GODOT="${GODOT:-godot}"
PORT="${PORT:-24599}"
cd "$(dirname "$0")/.." || exit 1
LOGS="$(mktemp -d)"
WITH="--with=smoke:res://tests/smoke_module.gd"

"$GODOT" --headless --path . -- --host --port="$PORT" --ruleset=speelgoed --level=res://tests/smoke_baan.tscn "$WITH" --smoke-reports=2 --quit-after=110 >"$LOGS/host.log" 2>&1 &
HOST_PID=$!
sleep 2

"$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "$WITH" --smoke=striker --quit-after=90 >"$LOGS/striker.log" 2>&1
STRIKER=$?
"$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "$WITH" --smoke=late --quit-after=15 >"$LOGS/late.log" 2>&1
LATE=$?
wait "$HOST_PID"
HOST=$?

for name in host striker late; do
	echo "--- $name"
	grep -E "^\[smoke\]|^\[boot\]|^SMOKE|ERROR|WARNING|Parse Error|at: " "$LOGS/$name.log" | head -40
done
echo "--- exit codes: host=$HOST striker=$STRIKER late=$LATE (logs in $LOGS)"
[ "$HOST" -eq 0 ] && [ "$STRIKER" -eq 0 ] && [ "$LATE" -eq 0 ]
