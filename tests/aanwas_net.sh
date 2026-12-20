#!/usr/bin/env bash
# Host, client and a late joiner agree on classes, levels, steps and team
# nodes (modules ambachten and aanwas). See tests/aanwas_net_module.gd.
#
#   GODOT=/path/to/godot tests/aanwas_net.sh
set -u

GODOT="${GODOT:-godot}"
PORT="${PORT:-24614}"
cd "$(dirname "$0")/.." || exit 1
LOGS="$(mktemp -d)"
COMMON=(--ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn
	--with=ambachten:res://modules/ambachten/ambachten.tscn
	--with=aanwas:res://modules/aanwas/aanwas.tscn
	--with=aanwasnet:res://tests/aanwas_net_module.gd)

timeout 100 "$GODOT" --headless --path . -- --host --port="$PORT" "${COMMON[@]}" --aanwas-net=host --quit-after=80 >"$LOGS/host.log" 2>&1 &
HOST_PID=$!
sleep 2
timeout 100 "$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "${COMMON[@]}" --aanwas-net=client --quit-after=80 >"$LOGS/client.log" 2>&1 &
CLIENT_PID=$!
for _ in $(seq 1 120); do
	grep -q "REPORTED" "$LOGS/client.log" && break
	sleep 0.5
done
timeout 100 "$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "${COMMON[@]}" --aanwas-net=late --quit-after=60 >"$LOGS/late.log" 2>&1
LATE=$?
wait "$CLIENT_PID"
CLIENT=$?
wait "$HOST_PID"
HOST=$?

for name in host client late; do
	echo "--- $name"
	grep -E "^\[aanwasnet\]|^AANWAS|ERROR|WARNING|Parse Error|at: " "$LOGS/$name.log" | head -40
done
echo "--- exit codes: host=$HOST client=$CLIENT late=$LATE (logs in $LOGS)"
[ "$HOST" -eq 0 ] && [ "$CLIENT" -eq 0 ] && [ "$LATE" -eq 0 ]
