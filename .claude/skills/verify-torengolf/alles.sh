#!/usr/bin/env bash
# Drives every scenario in scenarios/ (or only the ones named), side by side,
# and prints one line per scenario: PASS or FAIL, the seconds it took and
# where its evidence is. Exits 0 when all passed.
#
#   .claude/skills/verify-torengolf/alles.sh                  # every scenario
#   .claude/skills/verify-torengolf/alles.sh boek bouwwiel     # only these
#
# VERIFY_JOBS runs that many at a time. A run takes over a gigabyte of video
# memory, so without it there run as many as fit beside what the desktop holds
# and a little more, six at most: then the video card has its hands full. Each
# run is drive.sh at its fixed step, so the verdicts do not depend on how many
# run together. GODOT and VERIFY_SIZE are passed on.
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
fitting() {
	local free
	free="$(nvidia-smi --query-gpu=memory.free --format=csv,noheader,nounits 2>/dev/null | head -1)"
	[[ "$free" =~ ^[0-9]+$ ]] || { echo 4; return; }
	local jobs=$(( (free - 2000) / 1300 ))
	echo $(( jobs < 1 ? 1 : jobs > 6 ? 6 : jobs ))
}
JOBS="${VERIFY_JOBS:-$(fitting)}"
LOGS="$(mktemp -d)"
if [[ $# -gt 0 ]]; then
	NAMES=("$@")
else
	NAMES=()
	# The longest first, so that none runs on by itself at the end.
	while read -r _ file; do
		NAMES+=("$(basename "$file" .txt)")
	done < <(cd "$HERE/scenarios" && wc -l -- *.txt | grep '\.txt$' | sort -rn)
fi

one() {
	local name="$1" start code
	start=$(date +%s)
	"$HERE/drive.sh" "$name" > "$LOGS/$name.out" 2>&1
	code=$?
	printf '%s %-24s %4ds  exit %d   %s\n' "$([[ $code -eq 0 ]] && echo PASS || echo FAIL)" \
		"$name" "$(( $(date +%s) - start ))" "$code" "$(sed -n 's/^evidence: //p' "$LOGS/$name.out")"
	[[ $code -eq 0 ]] || grep -E '^\[drive\] FAIL' "$LOGS/$name.out" | cut -c1-400
	return $code
}

START=$(date +%s)
failed=0
running=0
for name in "${NAMES[@]}"; do
	one "$name" &
	running=$((running + 1))
	if [[ $running -ge $JOBS ]]; then
		wait -n || failed=$((failed + 1))
		running=$((running - 1))
	fi
done
while [[ $running -gt 0 ]]; do
	wait -n || failed=$((failed + 1))
	running=$((running - 1))
done
echo "--- $(( ${#NAMES[@]} - failed )) of ${#NAMES[@]} passed in $(( $(date +%s) - START )) s"
[[ $failed -eq 0 ]]
