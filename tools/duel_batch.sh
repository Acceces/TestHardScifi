#!/bin/sh
# Runs headless autopilot duels on many seeds in parallel and prints one line per seed plus a
# tally (docs/ai.md, "Measuring the AI"). Extra arguments go to the game.
#   tools/duel_batch.sh                 # seeds 1-12, 6 at a time, vs the Rival
#   SEEDS=20 JOBS=8 tools/duel_batch.sh --max-time=120
#   STATS=1 tools/duel_batch.sh         # also totals PD kills and damage by weapon
SEEDS=${SEEDS:-12}
JOBS=${JOBS:-6}
DUEL=${DUEL:-rival}
OUT=$(mktemp -d)
cd "$(dirname "$0")/.." || exit 1
seq 1 "$SEEDS" | xargs -P "$JOBS" -I{} sh -c \
	"timeout 300 godot --headless --path . -- --duel=$DUEL --seed={} --autopilot --exit-on-end --max-time=150 $* 2>&1 \
	| grep -E 'Summary\] |SCRIPT ERROR|kit:' > $OUT/{}.txt"
wins=0
for s in $(seq 1 "$SEEDS"); do
	f="$OUT/$s.txt"
	res=$(grep -oE 'result=[a-z]+' "$f" | cut -d= -f2)
	dur=$(grep -oE 'duration=[0-9.]+s' "$f" | cut -d= -f2)
	hp=$(grep -oE '(PLAYER|[A-Z]+-1) (alive|dead) I[0-9]+' "$f" | tr '\n' ' ')
	err=$(grep -c 'SCRIPT ERROR' "$f")
	[ "$res" = "victory" ] && wins=$((wins + 1))
	echo "seed $s: ${res:-none} $dur  $hp$( [ "$err" -gt 0 ] && echo " ERRORS: $err")"
	kit=$(grep -oE 'kit: .*' "$f" | head -1)
	[ -n "$kit" ] && echo "    $kit"
done
echo "player (autopilot) won $wins / $SEEDS"
if [ -n "$STATS" ]; then
	cat "$OUT"/*.txt | python3 -c '
import sys, re, collections
pd = collections.Counter(); dmg = collections.Counter(); hits = collections.Counter(); shots = collections.Counter()
for line in sys.stdin:
	m = re.search(r"pd kills \d+ (\{[^}]*\})", line)
	if m:
		for w, n in re.findall(r"\"(\w+)\": (\d+)", m.group(1)):
			pd[w] += int(n)
	for w, h, s, d in re.findall(r"(\w+) (\d+)/(\d+) (\d+)dmg", line):
		hits[w] += int(h); shots[w] += int(s); dmg[w] += int(d)
print("PD kills (both sides):", dict(pd))
for w in sorted(shots):
	print("  %s: %d/%d hits, %d damage" % (w, hits[w], shots[w], dmg[w]))
'
fi
rm -rf "$OUT"
