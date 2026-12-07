#!/bin/sh
# Runs headless autopilot duels on many seeds in parallel and prints one line per seed plus a
# tally (docs/ai.md, "Measuring the AI"). Extra arguments go to the game.
#   tools/duel_batch.sh                 # seeds 1-12, 6 at a time, vs the Rival
#   SEEDS=20 JOBS=8 tools/duel_batch.sh --max-time=120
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
rm -rf "$OUT"
