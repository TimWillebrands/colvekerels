#!/usr/bin/env bash
# Host, client and a late joiner agree on classes, levels, steps and team
# nodes (modules ambachten and aanwas). See tests/aanwas_net_module.gd.
# The client reports at about host tick 165; the late joiner comes at tick
# 300, and the host fails the test when it came before the client reported.
#
#   GODOT=/path/to/godot tests/aanwas_net.sh
set -u
. "$(dirname "$0")/net.sh"
COMMON=(--ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn
	--with=ambachten:res://modules/ambachten/ambachten.tscn
	--with=aanwas:res://modules/aanwas/aanwas.tscn
	--with=aanwasnet:res://tests/aanwas_net_module.gd)

host client@120,late@300 "${COMMON[@]}" --aanwas-net=host --quit-after=80
join client "${COMMON[@]}" --aanwas-net=client --quit-after=80
join late "${COMMON[@]}" --aanwas-net=late --quit-after=60
finish "^\[aanwasnet\]|^AANWAS"
