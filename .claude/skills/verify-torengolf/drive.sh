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
# Exit: 0 PASS, 1 a check failed, 2 timed out (VERIFY_TIMEOUT, default 120 s),
#       143/137 driver never got ready (see godot.log for SCRIPT ERROR), other = crash.
# A scenario may name game arguments of its own on lines "# args: ARG ...", such
# as a stand-in module to add; they come before the ones on the command line.
# GODOT overrides the binary. VERIFY_SIZE (default 1600x900) is the size of the
# window and of the virtual screen. The game runs solo: no port, no shared data.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../../.." && pwd)"
GODOT="${GODOT:-$HOME/Downloads/Godot_v4.8-stable_linux.x86_64/Godot_v4.8-stable_linux.x86_64}"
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
grep -qxF '/.verify/' "$REPO/.git/info/exclude" 2>/dev/null || echo '/.verify/' >> "$REPO/.git/info/exclude"

if [[ ! -f "$REPO/.godot/global_script_class_cache.cfg" ]]; then
	echo "[drive.sh] first run: importing the project" >&2
	"$GODOT" --headless --path "$REPO" --import > "$OUT/import.log" 2>&1
fi

read -r -a OWN <<< "$(sed -n 's/^# args: //p' "$SCENARIO" | tr '\n' ' ')"
CMD=("$GODOT" --path "$REPO" --resolution "$SIZE" --
	--solo "--with=drive:res://.claude/skills/verify-torengolf/drive_module.gd"
	"--drive=$SCENARIO" "--drive-out=$OUT" "--quit-after=${VERIFY_TIMEOUT:-120}" "${OWN[@]}" "$@")
printf '%q ' xvfb-run -a -s "-screen 0 ${SIZE}x24" "${CMD[@]}" > "$OUT/command"
echo >> "$OUT/command"
git -C "$REPO" rev-parse --short HEAD > "$OUT/revision" 2>/dev/null
git -C "$REPO" status --porcelain >> "$OUT/revision" 2>/dev/null

# One run at a time on this machine, also from other checkouts: two runs side
# by side lose the mouse grab ("NO GRAB") and one of them ends early.
exec 9>"${TMPDIR:-/tmp}/torengolf-drive.lock"
flock 9

# Own process group, so cleanup.sh can stop exactly this run (xvfb-run, Xvfb, Godot).
setsid xvfb-run -a -s "-screen 0 ${SIZE}x24" "${CMD[@]}" > "$OUT/godot.log" 2>&1 &
PG=$!
echo $PG > "$OUT/pgid"
# A driver that never starts (parse error, missing class) would otherwise sit until the timeout.
for _ in $(seq 60); do
	grep -q '^\[drive\] ready' "$OUT/godot.log" 2>/dev/null && break
	kill -0 $PG 2>/dev/null || break
	sleep 1
done
if ! grep -q '^\[drive\] ready' "$OUT/godot.log" && kill -0 $PG 2>/dev/null; then
	echo "[drive.sh] driver never became ready in 60 s; stopping" >&2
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
