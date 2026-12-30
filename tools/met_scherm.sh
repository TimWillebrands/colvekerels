#!/usr/bin/env bash
# Runs a command on a virtual screen of its own and gives back its exit code.
#
#   tools/met_scherm.sh 1600x900 COMMAND [ARG ...]
#
# This is what xvfb-run does, but that sleeps three seconds before it starts
# the command, and two that start together may take the same screen. Here Xvfb
# picks a free one itself and the command starts as soon as it is there.
#
# A Mac has no Xvfb. There tools/met_scherm.m is loaded into the command, which
# keeps its windows off the screen and its hands off the focus and the mouse. The
# command must be a program that lets itself be loaded into, as Godot does. It
# needs clang, of the command line tools that also have git.
set -u

SIZE="$1"
shift

if [ "$(uname -s)" = Darwin ]; then
	source="$(cd "$(dirname "$0")" && pwd)/met_scherm.m"
	folder="$(dirname "$source")/../build"
	hidden="$folder/met_scherm-$(git hash-object "$source").dylib"
	if [ ! -f "$hidden" ]; then
		mkdir -p "$folder"
		# Two may build it at once: each its own file, and the last one stays.
		if ! clang -dynamiclib -O1 -fobjc-arc -Wall -o "$hidden.$$" "$source" \
			-framework AppKit -framework CoreGraphics -framework ApplicationServices; then
			echo "no virtual screen: tools/met_scherm.m does not build" >&2
			exit 69
		fi
		mv "$hidden.$$" "$hidden"
	fi
	ready="$(mktemp -d)/klaar"
	trap 'rm -rf "$(dirname "$ready")"' EXIT
	DYLD_INSERT_LIBRARIES="$hidden" MET_SCHERM_KLAAR="$ready" "$@" &
	command=$!
	trap 'kill "$command" 2>/dev/null' TERM INT
	# A command that did not load it would come on the real screen: then rather not at all.
	for _ in {1..200}; do
		[ -e "$ready" ] && break
		kill -0 "$command" 2>/dev/null || break
		sleep 0.01
	done
	if [ ! -e "$ready" ] && kill "$command" 2>/dev/null; then
		echo "no virtual screen: $1 does not load tools/met_scherm.m" >&2
		exit 69
	fi
	wait "$command"
	exit
fi

exec {number}< <(exec Xvfb -displayfd 1 -screen 0 "${SIZE}x24" -nolisten tcp 2>/dev/null)
XVFB=$!
trap 'kill "$XVFB" 2>/dev/null' EXIT
if ! read -r -t 20 -u "$number" screen; then
	echo "no virtual screen: Xvfb does not start" >&2
	exit 69
fi
DISPLAY=":$screen" "$@"
