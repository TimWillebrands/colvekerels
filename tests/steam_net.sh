#!/usr/bin/env bash
# Plays a Steam game between processes without Steam: tests/steam_net_boot.gd
# puts a stand-in under core/boot.gd and lets the peers meet over loopback. The
# friend plays along, the stranger is turned away.
. "$(dirname "$0")/net.sh"

peer() {
	local name="$1"
	timeout --foreground 60 "$GODOT" --headless --fixed-fps 60 --path . --script res://tests/steam_net_boot.gd -- \
		--rol="$name" --port="$PORT" --solo --ruleset=speelgoed --level=res://tests/smoke_baan.tscn \
		--quit-after=40 >"$LOGS/$name.log" 2>&1 &
	NAMES+=("$name")
	PIDS+=("$!")
}
peer waard
peer vriend
peer vreemde
finish "^\[steam_net\]|^\[net\]"
