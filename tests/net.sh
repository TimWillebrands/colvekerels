# Sourced by the network tests. It starts the peers of one session, each its
# own headless process, in lockstep at a fixed 60 frames per second (see
# core/net/lockstep.gd). Nothing waits for the wall clock, so a test takes
# the time its frames take to compute, and it plays the same way every run.
#
#   . "$(dirname "$0")/net.sh"
#   host client@120,late@client --ruleset=speelgoed --quit-after=60
#   join client --quit-after=50
#   join late --quit-after=40
#   finish "^\[smoke\]"
#
# `host ROSTER ARGS` starts the host; ROSTER says who joins and when, as
# --lockstep takes it. `join NAME ARGS` starts the client with that name on
# the roster. Start them all at once; the roster does the waiting. Each
# peer writes $LOGS/NAME.log. `finish PATTERN` waits for everyone, shows the
# log lines that match PATTERN and exits 0 when every peer exited 0. A test
# with its own verdict calls `wait_peers` and reads ${EXIT[NAME]}.
#
# A campaign (modules/veldtocht) brings nobody back to the hub and keeps no
# file, unless ARGS say otherwise: the last argument of a name counts.
#
# PORT picks the port; by default it is one that no other test holds, so
# tests can run side by side. LOGS picks the folder of the logs. NET_LIMIT is the
# seconds a peer may take on the wall clock.

GODOT="${GODOT:-godot}"
if [ -z "${PORT:-}" ]; then
	PORT=$((20000 + $$ % 12000))
	# The lock is free again once this script and its peers have ended.
	while exec {PORT_LOCK}>"${TMPDIR:-/tmp}/colvekerels-poort-$PORT" && ! flock -n "$PORT_LOCK"; do
		exec {PORT_LOCK}>&-
		PORT=$((20000 + (PORT - 20000 + 1) % 12000))
	done
fi
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 1
# The settings for test runs: tests/thuis/godot/app_userdata/*/override.cfg.
export XDG_DATA_HOME="$PWD/tests/thuis"
LOGS="${LOGS:-$(mktemp -d)}"
mkdir -p "$LOGS"
NAMES=()
PIDS=()
declare -A EXIT

host() {
	local roster="$1"
	shift
	_peer host --host --port="$PORT" --lockstep="$roster" "$@"
}

join() {
	local name="$1"
	shift
	_peer "$name" --join="127.0.0.1:$PORT" --lockstep="$name" "$@"
}

_peer() {
	local name="$1" seed_no_other_peer_has=$((${#NAMES[@]} + 1))
	shift
	timeout --foreground "${NET_LIMIT:-120}" "$GODOT" --headless --fixed-fps 60 --path . -- \
		--seed="$seed_no_other_peer_has" --veldtocht-terug=0 --veldtocht-bestand=geen --hoeden-bestand=geen "$@" >"$LOGS/$name.log" 2>&1 &
	NAMES+=("$name")
	PIDS+=("$!")
}

wait_peers() {
	local index
	for index in "${!NAMES[@]}"; do
		wait "${PIDS[$index]}"
		EXIT[${NAMES[$index]}]=$?
	done
}

finish() {
	local pattern="$1" name codes="" failed=0
	wait_peers
	for name in "${NAMES[@]}"; do
		echo "--- $name"
		grep -E "$pattern|^\[boot\]|ERROR|WARNING|Parse Error|at: " "$LOGS/$name.log" | head -40
		codes="$codes $name=${EXIT[$name]}"
		[ "${EXIT[$name]}" -eq 0 ] || failed=1
	done
	echo "--- exit codes:$codes (logs in $LOGS)"
	exit "$failed"
}
