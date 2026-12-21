#!/usr/bin/env bash
# End-to-end smoke test: a headless host, a client that strikes a ball and
# blast-jumps, and a client that joins late. Passes when all three agree.
# It plays on tests/smoke_baan.tscn, a frozen copy of the first test course,
# so that the real levels can change freely.
#
#   GODOT=/path/to/godot tests/smoke.sh
set -u
. "$(dirname "$0")/net.sh"
WITH="--with=smoke:res://tests/smoke_module.gd"

host striker@120,late@striker --ruleset=speelgoed --level=res://tests/smoke_baan.tscn "$WITH" --smoke-reports=2 --quit-after=110
join striker "$WITH" --smoke=striker --quit-after=90
join late "$WITH" --smoke=late --quit-after=15
finish "^\[smoke\]|^SMOKE"
