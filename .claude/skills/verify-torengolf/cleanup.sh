#!/usr/bin/env bash
# Stops verification runs started by drive.sh, and only those (their process
# groups from .verify/*/pgid). Evidence in .verify/ stays.
#   .claude/skills/verify-torengolf/cleanup.sh
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../../.." && pwd)"
for f in "$REPO"/.verify/*/pgid; do
	[[ -f "$f" ]] || continue
	pg="$(cat "$f")"
	if kill -0 "$pg" 2>/dev/null; then
		kill -TERM -- "-$pg" 2>/dev/null; sleep 1; kill -KILL -- "-$pg" 2>/dev/null
		echo "stopped run $(dirname "$f")"
	fi
	rm -f "$f"
done
echo "evidence kept in $REPO/.verify/"
