#!/usr/bin/env bash
# Spirits over the network: a headless host spawns a mixed wave, hurts and
# pushes some, a client watches from the start and another joins late. Passes
# when both clients see the same spirits as the host, in about the same place,
# with the same health, and the same impacts of struck balls dropped among
# them afterwards.
#
#   GODOT=/path/to/godot tests/geesten_net.sh
set -u

GODOT="${GODOT:-godot}"
PORT="${PORT:-24611}"
cd "$(dirname "$0")/.." || exit 1
LOGS="$(mktemp -d)"
COMMON=(--ruleset=res://tests/kaasmarkt_kaal.tscn --with=geesten:res://modules/geesten/geesten.tscn --with=test:res://tests/geesten_module.gd)

timeout 90 "$GODOT" --headless --path . -- --host --port="$PORT" --level=res://tests/kaasmarkt_baan.tscn "${COMMON[@]}" --geesten=host --quit-after=60 >"$LOGS/host.log" 2>&1 &
HOST_PID=$!
sleep 2
timeout 90 "$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "${COMMON[@]}" --geesten=client --quit-after=50 >"$LOGS/client.log" 2>&1 &
CLIENT_PID=$!
sleep 6
timeout 90 "$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "${COMMON[@]}" --geesten=late --quit-after=40 >"$LOGS/late.log" 2>&1 &
LATE_PID=$!
wait "$HOST_PID"; HOST=$?
wait "$CLIENT_PID"; CLIENT=$?
wait "$LATE_PID"; LATE=$?

for name in host client late; do
	echo "--- $name"
	grep -E "^\[geesten\]|^\[boot\]|^GEESTEN|ERROR|WARNING|Parse Error|at: " "$LOGS/$name.log" | head -40
done
echo "--- exit codes: host=$HOST client=$CLIENT late=$LATE (logs in $LOGS)"
[ "$HOST" -eq 0 ] && [ "$CLIENT" -eq 0 ] && [ "$LATE" -eq 0 ]
