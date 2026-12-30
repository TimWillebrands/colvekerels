#!/usr/bin/env bash
# Runs a command on a virtual screen of its own and gives back its exit code.
#
#   tools/met_scherm.sh 1600x900 COMMAND [ARG ...]
#
# This is what xvfb-run does, but that sleeps three seconds before it starts
# the command, and two that start together may take the same screen. Here Xvfb
# picks a free one itself and the command starts as soon as it is there.
set -u

SIZE="$1"
shift
exec {number}< <(exec Xvfb -displayfd 1 -screen 0 "${SIZE}x24" -nolisten tcp 2>/dev/null)
XVFB=$!
trap 'kill "$XVFB" 2>/dev/null' EXIT
if ! read -r -t 20 -u "$number" screen; then
	echo "no virtual screen: Xvfb does not start" >&2
	exit 69
fi
DISPLAY=":$screen" "$@"
