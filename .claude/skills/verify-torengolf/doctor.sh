#!/usr/bin/env bash
# Read-only: is this machine and checkout ready to drive torengolf?
#   .claude/skills/verify-torengolf/doctor.sh
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../../.." && pwd)"
GODOT="${GODOT:-$(command -v godot)}"
bad=0
ok()   { echo "ok    $*"; }
fail() { echo "FAIL  $*"; bad=1; }
if [[ -x "$GODOT" ]]; then
	v="$("$GODOT" --version 2>/dev/null | head -1)"
	[[ "$v" == 4.8* ]] && ok "godot $v ($GODOT)" || fail "godot is '$v', project needs 4.8 ($GODOT)"
else
	fail "no godot at $GODOT; set GODOT=/path/to/godot"
fi
if [[ "$(uname -s)" == Darwin ]]; then
	command -v clang >/dev/null && ok "clang, for the virtual screen" || fail "clang missing (xcode-select --install)"
	((BASH_VERSINFO[0] >= 5)) && ok "bash $BASH_VERSION" || fail "bash is $BASH_VERSION, needs 5 (brew install bash)"
	command -v timeout >/dev/null && command -v flock >/dev/null && ok "timeout and flock" || fail "timeout or flock missing (brew install coreutils flock)"
else
	command -v Xvfb >/dev/null && ok "Xvfb" || fail "Xvfb missing (install xorg-server-xvfb)"
fi
[[ -f "$REPO/.godot/global_script_class_cache.cfg" ]] && ok "project imported" \
	|| echo "warn  project not imported yet; drive.sh imports it on first run"
ok "checkout $(git -C "$REPO" rev-parse --short HEAD) on $(git -C "$REPO" branch --show-current), $(git -C "$REPO" status --porcelain | wc -l | tr -d ' ') changed files"
running=0
for f in "$REPO"/.verify/*/pgid; do
	[[ -f "$f" ]] || continue
	if kill -0 "$(cat "$f")" 2>/dev/null; then echo "warn  run still going: $(dirname "$f")"; running=1; fi
done
[[ $running == 0 ]] && ok "no verification runs left running"
exit $bad
