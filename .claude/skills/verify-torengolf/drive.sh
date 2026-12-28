#!/usr/bin/env bash
# Drives torengolf with a scenario through real input, in a virtual display.
#
#   .claude/skills/verify-torengolf/drive.sh SCENARIO [GAME_ARG ...]
#
# SCENARIO   a file in scenarios/ (name or path); steps are documented in drive_module.gd
# GAME_ARG   extra game arguments, e.g. --ruleset=speelgoed --level=proefbaan
#
# Writes evidence to .verify/<scenario>-<timestamp>/ in the repo (kept by cleanup):
#   log.txt (every step and check), godot.log, *.png, *.json, exit_code, command
# Exit: 0 PASS, 1 a check failed, 2 timed out (VERIFY_TIMEOUT, default 120 s of
#       game time),
#       143/137 driver never got ready (see godot.log for SCRIPT ERROR), other = crash.
# A scenario may name game arguments of its own on lines "# args: ARG ...", such
# as a stand-in module to add; they come before the ones on the command line.
# When neither names a --ruleset, it plays tests/oefenspel.tscn, not the hub the game itself
# starts in. The campaign keeps no save file and brings nobody back to the hub after
# a win, unless they say otherwise (--veldtocht-terug=1): the last one counts.
# GODOT overrides the binary. VERIFY_SIZE (default 1600x900) is the size of the
# window and of the virtual screen. The game runs solo: no port, no shared data.
#
# A run plays at a fixed 60 frames per second with a fixed seed, on the game's
# own clock and with the settings of the tests (tests/thuis): it plays the same
# way every time, however busy the machine is. So runs may go side by side
# (alles.sh beside this file runs every scenario that way) and one run is
# proof. Drawing a frame takes longer than the 1/60 s it stands for, so game
# time passes slower than the wall clock.
# VERIFY_READY (default 60) is how many seconds the game gets to start; give
# it more on a machine that is busy with something else.
# VERIFY_REALTIME=1 plays on the wall clock, as on a player's machine. Such a
# run depends on how busy the machine is, so it waits until it runs alone.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../../.." && pwd)"
GODOT="${GODOT:-$(command -v godot)}"
SIZE="${VERIFY_SIZE:-1600x900}"
SCENARIO="${1:-}"
if [[ -z "$SCENARIO" ]]; then
	echo "usage: drive.sh SCENARIO [GAME_ARG ...]; scenarios: $(ls "$HERE/scenarios")" >&2
	exit 64
fi
shift
[[ -f "$SCENARIO" ]] || SCENARIO="$HERE/scenarios/${SCENARIO%.txt}.txt"
SCENARIO="$(realpath "$SCENARIO")"
NAME="$(basename "$SCENARIO" .txt)"
OUT="$REPO/.verify/$NAME-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"
# In a worktree .git is a file; git knows where the list is.
EXCLUDE="$(git -C "$REPO" rev-parse --path-format=absolute --git-path info/exclude)"
grep -qxF '/.verify/' "$EXCLUDE" 2>/dev/null || echo '/.verify/' >> "$EXCLUDE"

if [[ ! -f "$REPO/.godot/global_script_class_cache.cfg" ]]; then
	echo "[drive.sh] first run: importing the project" >&2
	"$GODOT" --headless --path "$REPO" --import > "$OUT/import.log" 2>&1
fi

read -r -a OWN <<< "$(sed -n 's/^# args: //p' "$SCENARIO" | tr '\n' ' ')"
RULESET=(--ruleset=res://tests/oefenspel.tscn)
for arg in "${OWN[@]}" "$@"; do
	[[ "$arg" == --ruleset=* ]] && RULESET=()
done
STEP=(--fixed-fps 60)
SEED=(--seed=1)
if [[ "${VERIFY_REALTIME:-0}" == 1 ]]; then
	STEP=()
	SEED=()
else
	export XDG_DATA_HOME="$REPO/tests/thuis"
fi
CMD=("$GODOT" "${STEP[@]}" --path "$REPO" --resolution "$SIZE" --
	--solo "${SEED[@]}" "--with=drive:res://.claude/skills/verify-torengolf/drive_module.gd"
	"--drive=$SCENARIO" "--drive-out=$OUT" "--quit-after=${VERIFY_TIMEOUT:-120}"
	--veldtocht-terug=0 --veldtocht-bestand=geen --hoeden-bestand=geen "${RULESET[@]}" "${OWN[@]}" "$@")
git -C "$REPO" rev-parse --short HEAD > "$OUT/revision" 2>/dev/null
git -C "$REPO" status --porcelain >> "$OUT/revision" 2>/dev/null

# Runs at a fixed step share the machine; a run on the wall clock, and any
# run of a drive.sh from before the fixed step (it takes this lock alone),
# waits for them and they wait for it.
exec 9>"${TMPDIR:-/tmp}/torengolf-drive.lock"
if [[ "${VERIFY_REALTIME:-0}" == 1 ]]; then flock 9; else flock -s 9; fi

# A virtual screen of its own. xvfb-run -a lets two runs that start together
# pick the same number, and then they fight over the mouse ("NO GRAB").
DISPLAY_NR=""
for nr in $(seq 60 98); do
	exec 8>"${TMPDIR:-/tmp}/torengolf-display-$nr.lock"
	if flock -n 8 && [[ ! -e "/tmp/.X$nr-lock" ]]; then
		DISPLAY_NR=$nr
		break
	fi
done
if [[ -z "$DISPLAY_NR" ]]; then
	echo "[drive.sh] no free virtual screen between :60 and :98" >&2
	exit 69
fi
XVFB=(xvfb-run -n "$DISPLAY_NR" -s "-screen 0 ${SIZE}x24")
printf '%q ' "${XVFB[@]}" "${CMD[@]}" > "$OUT/command"
echo >> "$OUT/command"

# Own process group, so cleanup.sh can stop exactly this run (xvfb-run, Xvfb, Godot).
setsid "${XVFB[@]}" "${CMD[@]}" > "$OUT/godot.log" 2>&1 &
PG=$!
echo $PG > "$OUT/pgid"
READY="${VERIFY_READY:-60}"
# A driver that never starts (parse error, missing class) would otherwise sit until the timeout.
for _ in $(seq "$READY"); do
	grep -q '^\[drive\] ready' "$OUT/godot.log" 2>/dev/null && break
	kill -0 $PG 2>/dev/null || break
	sleep 1
done
if ! grep -q '^\[drive\] ready' "$OUT/godot.log" && kill -0 $PG 2>/dev/null; then
	echo "[drive.sh] driver never became ready in $READY s; stopping" >&2
	kill -TERM -- "-$PG" 2>/dev/null; sleep 1; kill -KILL -- "-$PG" 2>/dev/null
fi
wait $PG
CODE=$?
echo "$CODE" > "$OUT/exit_code"
rm -f "$OUT/pgid"
grep -E '^\[drive\] (PASS|FAIL)' "$OUT/godot.log" || echo "[drive.sh] no verdict, exit $CODE; see $OUT/godot.log"
grep -E 'SCRIPT ERROR|ERROR:' "$OUT/godot.log" | head -5
echo "evidence: $OUT"
exit "$CODE"
