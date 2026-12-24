#!/usr/bin/env bash
# Host + client + late joiner with the real music engine, in two sessions
# side by side: one whose host hears the music and one whose host is silent
# (--muziek=uit) and only conducts. The host's match goes from a lull into a
# hard third wave that only the host hears of. Passes when every bar a guest
# played is the bar the host played: the same phrase, tempo and parts. A bar
# that came too late over the network is a guess, and counted apart.
#
# Music runs on the wall clock, so this test takes the seconds it takes, and
# the peers run beside each other instead of in lockstep.
#
#   GODOT=/path/to/godot tests/muziek_net.sh
set -u

session() (
	WHAT="$1"
	shift
	unset PORT LOGS
	. "$(dirname "$0")/net.sh"
	WITH=(--with=muziek:res://modules/muziek/muziek.tscn --with=test:res://tests/muziek_net_module.gd)

	# A peer of net.sh without the lockstep and the fixed frames.
	real() {
		local name="$1"
		shift
		timeout --foreground 60 "$GODOT" --headless --max-fps 60 --path . -- --port="$PORT" --veldtocht-terug=0 \
			--veldtocht-bestand=geen --hoeden-bestand=geen "${WITH[@]}" "$@" >"$LOGS/$name.log" 2>&1 &
		NAMES+=("$name")
		PIDS+=("$!")
	}
	real host --host --ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn --muziek-net=27 "$@"
	sleep 2
	real client --join="127.0.0.1:$PORT" --muziek-zonder-beeld --muziek-net=22
	sleep 6
	real late --join="127.0.0.1:$PORT" --muziek-zonder-beeld --muziek-net=12
	wait_peers

	FAILED=0
	for name in "${NAMES[@]}"; do
		grep -E "^MUZIEK-NET|ERROR|WARNING|at: " "$LOGS/$name.log" | head -10
		[ "${EXIT[$name]}" -eq 0 ] || { echo "[muziek_net] $WHAT: $name exit ${EXIT[$name]}"; FAILED=1; }
		grep "^MNET" "$LOGS/$name.log" | sort -u >"$LOGS/$name.bars"
	done
	for name in client late; do
		SAME=$(comm -12 "$LOGS/host.bars" "$LOGS/$name.bars" | wc -l)
		OTHER=$(comm -13 "$LOGS/host.bars" "$LOGS/$name.bars" | wc -l)
		GUESSED=$(grep -c "^GUESSED" "$LOGS/$name.log")
		echo "[muziek_net] $WHAT, $name: $SAME bars as the host, $OTHER other, $GUESSED guessed"
		[ "$SAME" -ge 3 ] && [ "$SAME" -gt "$GUESSED" ] && [ "$OTHER" -eq 0 ] || FAILED=1
	done
	[ "$(cut -d' ' -f4 "$LOGS/client.bars" | sort -u | wc -l)" -ge 2 ] \
		|| { echo "[muziek_net] $WHAT: the client never saw an act change"; FAILED=1; }
	echo "[muziek_net] $WHAT: logs in $LOGS"
	exit $FAILED
)

session "host hears it" --muziek-zonder-beeld &
HEARS=$!
session "host is silent" --muziek=uit &
SILENT=$!
FAILED=0
wait "$HEARS" || FAILED=1
wait "$SILENT" || FAILED=1
exit $FAILED
