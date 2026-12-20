#!/usr/bin/env bash
# A host and a client each run, jump, wind up and strike, and each must see
# the other's figure do it. See tests/figuur_net_module.gd.
#
#   GODOT=/path/to/godot tests/figuur_net.sh
set -u

GODOT="${GODOT:-godot}"
PORT="${PORT:-24616}"
cd "$(dirname "$0")/.." || exit 1
LOGS="$(mktemp -d)"
COMMON=(--level=res://tests/kaasmarkt_baan.tscn --with=figuurnet:res://tests/figuur_net_module.gd)

timeout 90 "$GODOT" --headless --path . -- --host --port="$PORT" "${COMMON[@]}" --figuur-net=mepper >"$LOGS/host.log" 2>&1 &
HOST_PID=$!
sleep 2
timeout 90 "$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "${COMMON[@]}" --figuur-net=bouwkundige >"$LOGS/client.log" 2>&1
CLIENT=$?
wait "$HOST_PID"
HOST=$?

for name in host client; do
	echo "--- $name"
	grep -E "^\[figuurnet\]|^FIGUUR|SCRIPT ERROR|Parse Error" "$LOGS/$name.log" | head -20
done
echo "--- exit codes: host=$HOST client=$CLIENT (logs in $LOGS)"
[ "$HOST" -eq 0 ] && [ "$CLIENT" -eq 0 ]
