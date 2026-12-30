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
#       game time), 3 the driver or another module does not load (see godot.log
#       for SCRIPT ERROR), 124 not done after VERIFY_LIMIT (default 600) seconds
#       on the wall clock, other = crash.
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
# proof. It draws only for the shots, so a minute of game time takes a few
# seconds; --drive-tekent=alles draws every frame.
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
STEP=(--fixed-fps 60 --audio-driver Dummy)
SEED=(--seed=1 --drive-tekent=foto)
if [[ "${VERIFY_REALTIME:-0}" == 1 ]]; then
	STEP=()
	SEED=()
else
	cd "$REPO" && . tests/thuis.sh && cd - >/dev/null || exit 1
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

RUN=(timeout -k 5 "${VERIFY_LIMIT:-600}" "$REPO/tools/met_scherm.sh" "$SIZE" "${CMD[@]}")
printf '%q ' "${RUN[@]}" > "$OUT/command"
echo >> "$OUT/command"

# timeout puts itself in a process group of its own, so cleanup.sh can stop exactly
# this run (the virtual screen and Godot).
"${RUN[@]}" > "$OUT/godot.log" 2>&1 &
PG=$!
echo $PG > "$OUT/pgid"
wait $PG
CODE=$?
echo "$CODE" > "$OUT/exit_code"
rm -f "$OUT/pgid"
grep -E '^\[drive\] (PASS|FAIL)' "$OUT/godot.log" || echo "[drive.sh] no verdict, exit $CODE; see $OUT/godot.log"
grep -E 'SCRIPT ERROR|ERROR:' "$OUT/godot.log" | head -5
echo "evidence: $OUT"
exit "$CODE"
