#!/usr/bin/env bash
# Riding over the network: a headless host builds a zipline and a launcher;
# a client joins; host and client each catch the rope, jump off and bounce on
# the launcher once. Each must see the other's structure.grabbed,
# structure.released and structure.launched on its bus. See
# tests/ritten_module.gd.
#
#   GODOT=/path/to/godot tests/ritten_net.sh
set -u

GODOT="${GODOT:-godot}"
PORT="${PORT:-24720}"
cd "$(dirname "$0")/.." || exit 1
LOGS="$(mktemp -d)"
COMMON=(--ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn
	--with=bouwsels:res://modules/bouwsels/bouwsels.tscn --with=test:res://tests/ritten_module.gd)

"$GODOT" --headless --path . -- --host --port="$PORT" "${COMMON[@]}" --ritten-net=host --quit-after=40 >"$LOGS/host.log" 2>&1 &
HOST_PID=$!
sleep 2
"$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "${COMMON[@]}" --ritten-net=client --quit-after=30 >"$LOGS/client.log" 2>&1
CLIENT=$?
wait "$HOST_PID"
HOST=$?

for name in host client; do
	echo "--- $name"
	grep -E "^\[ritten\]|^RITTEN|SCRIPT ERROR|Parse Error|ERROR: \[" "$LOGS/$name.log" | head -40
done
echo "--- exit codes: host=$HOST client=$CLIENT (logs in $LOGS)"
[ "$HOST" -eq 0 ] && [ "$CLIENT" -eq 0 ]
