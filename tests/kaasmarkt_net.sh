#!/usr/bin/env bash
# The whole cheese market over the network: a headless host on which a bot
# plays (tests/speel_module.gd), a client that joins at once and picks the
# other class, and a client that joins late. Passes when nobody has script
# errors and, at the same ticks of the host, all three see the same wave,
# phase, cheeses, coins, towers, spirits and classes.
#
#   GODOT=/path/to/godot tests/kaasmarkt_net.sh
set -u
. "$(dirname "$0")/net.sh"
KIJK="--with=kijk:res://tests/kijk_module.gd"

host client@180,late@2880 --ruleset=kaasmarkt \
	--with=speel:res://tests/speel_module.gd --speel-tempo=1 --speel-ritme=3 --speel-rapen=4 \
	"$KIJK" --quit-after=100
join client "$KIJK" --kijk-ambacht=bouwkundige --quit-after=92
join late "$KIJK" --quit-after=45
wait_peers

FAIL=0
for name in host client late; do
	errors=$(grep -c "SCRIPT ERROR\|Parse Error" "$LOGS/$name.log")
	looks=$(grep -c "^KIJK" "$LOGS/$name.log")
	echo "--- $name: $errors script errors, $looks looks"
	grep -B1 -A4 "SCRIPT ERROR\|Parse Error" "$LOGS/$name.log" | head -20
	[ "$errors" -eq 0 ] && [ "$looks" -gt 2 ] || FAIL=1
done
# Compare what was seen at the same second of the host. In lockstep a client
# looks with exactly what the host had at that tick, so every look must agree.
same=0; differ=0
while read -r line; do
	t=$(echo "$line" | sed -E 's/.* t=([0-9]+) .*/\1/')
	want=$(echo "$line" | sed -E 's/^KIJK t=[0-9]+ //')
	for name in client late; do
		got=$(grep "^KIJK t=$t " "$LOGS/$name.log" | head -1 | sed -E 's/^KIJK t=[0-9]+ //')
		[ -z "$got" ] && continue
		if [ "$got" = "$want" ]; then same=$((same + 1)); else differ=$((differ + 1)); echo "    t=$t host: $want"; echo "    t=$t $name: $got"; fi
	done
done < <(grep "^KIJK" "$LOGS/host.log")
echo "--- same host second, same view: $same; different: $differ"
grep "^KIJK" "$LOGS/host.log" | tail -2
grep "^KIJK" "$LOGS/client.log" | tail -2
grep "^KIJK" "$LOGS/late.log" | tail -2
[ "$same" -ge 6 ] && [ "$differ" -eq 0 ] || FAIL=1
if [ "$FAIL" -eq 0 ]; then echo "KAASMARKT NET PASS (logs in $LOGS)"; else echo "KAASMARKT NET FAIL (logs in $LOGS)"; fi
exit "$FAIL"
