#!/usr/bin/env bash
# Towers over the network: a headless host and a client each build a tower;
# a second client joins late. Every client reports the towers it sees and
# whether it saw them shoot; the host compares. See tests/torens_module.gd.
#
#   GODOT=/path/to/godot tests/torens_net.sh
set -u

GODOT="${GODOT:-godot}"
PORT="${PORT:-24613}"
cd "$(dirname "$0")/.." || exit 1
LOGS="$(mktemp -d)"
COMMON=(--ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn
	--with=torens:res://modules/torens/torens.tscn --with=test:res://tests/torens_module.gd)

"$GODOT" --headless --path . -- --host --port="$PORT" "${COMMON[@]}" --torens-net=host --torens-reports=2 --quit-after=60 >"$LOGS/host.log" 2>&1 &
HOST_PID=$!
sleep 2
"$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "${COMMON[@]}" --torens-net=client --quit-after=40 >"$LOGS/client.log" 2>&1
CLIENT=$?
"$GODOT" --headless --path . -- --join="127.0.0.1:$PORT" "${COMMON[@]}" --torens-net=late --quit-after=30 >"$LOGS/late.log" 2>&1
LATE=$?
wait "$HOST_PID"
HOST=$?

for name in host client late; do
	echo "--- $name"
	grep -E "^\[torens\]|^TORENS|SCRIPT ERROR|Parse Error|ERROR: \[" "$LOGS/$name.log" | head -40
done
echo "--- exit codes: host=$HOST client=$CLIENT late=$LATE (logs in $LOGS)"
[ "$HOST" -eq 0 ] && [ "$CLIENT" -eq 0 ] && [ "$LATE" -eq 0 ]
