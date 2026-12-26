#!/bin/bash
# Two simulated iPhones play each other. Usage: ios/rehearse.sh path/to/WinkDuel.app out-folder
APP=$1; mkdir -p "$2"; OUT=$(cd "$2" && pwd); ID=com.trifmihai.winkduel; T=$(mktemp -d /tmp/wink.XXXX); chmod 777 "$T"
RT=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and "iOS" in r["name"]][-1])')
type(){ xcrun simctl list devicetypes -j | python3 -c 'import json,re,sys;print(max((int(m[1]),d["identifier"]) for d in json.load(sys.stdin)["devicetypes"] if (m:=re.fullmatch(sys.argv[1],d["name"])))[1])' "$1"; }
sim(){ n=$1; shift; perl -e 'alarm shift; exec @ARGV' "$n" xcrun simctl "$@"; }      # with a time limit in seconds
say(){ echo "$(date +%T) $*" | tee -a "$OUT/steps.txt"; }
on(){ for i in $(seq 120); do sim 20 bootstatus "$1" >/dev/null 2>&1 && { say "$2 is on"; return; }; sleep 2; done; say "$2 did not start"; }
if [ "$APP" = boot ]; then      # called first, so the phones start while the app is being built: a new iPhone Pro and a small iPhone SE
  A=$(xcrun simctl create wink-a "$(type 'iPhone (\d+) Pro')" "$RT"); B=$(xcrun simctl create wink-b "$(type 'iPhone SE \((\d)rd generation\)')" "$RT")
  echo "$A $B" > "$OUT/phones"; say "$RT, starting two phones"; xcrun simctl boot "$A"; xcrun simctl boot "$B"; say "asked both to start"; exit 0
fi
read -r A B < "$OUT/phones"; say "app is ready, waiting for the phones"; on "$A" a; on "$B" b
for D in "$A" "$B"; do sim 60 install "$D" "$APP"; sim 20 privacy "$D" grant camera $ID 2>/dev/null; sim 20 privacy "$D" grant motion $ID 2>/dev/null; done
say starting; sim 60 launch --stderr="$OUT/err-a.txt" --stdout="$OUT/out-a.txt" "$A" $ID -rehearse a -folder "$T"
sim 60 launch --stderr="$OUT/err-b.txt" --stdout="$OUT/out-b.txt" "$B" $ID -rehearse b -folder "$T"
sleep 6; sim 15 io "$A" screenshot "$OUT/a-home.png" >/dev/null 2>&1; touch "$T/go"; say go
seen=""
shots(){ for w in a b; do D=$A; [ $w = b ] && D=$B; while read -r line; do k="$w $line"; case "$seen" in *"|$k|"*) continue;; esac; seen="$seen|$k|"
  case "$line" in SHOT*) sim 15 io "$D" screenshot "$OUT/$w-${line#SHOT }.png" >/dev/null 2>&1;; esac; say "$w: $line"; done < <(cat "$T/notes-$w" 2>/dev/null); done; }
END=$(( $(date +%s) + 300 )); while [ $(date +%s) -lt $END ]; do shots; grep -q DONE "$T/notes-a" 2>/dev/null && grep -q DONE "$T/notes-b" 2>/dev/null && break; sleep 0.4; done
shots; sim 15 io "$A" screenshot "$OUT/a-last.png" >/dev/null 2>&1; sim 15 io "$B" screenshot "$OUT/b-last.png" >/dev/null 2>&1
cp "$T"/log-* "$OUT"/ 2>/dev/null
for w in a b; do echo "--- $w"; grep -hiE "LENS|error|fatal" "$OUT/err-$w.txt" "$OUT/out-$w.txt" 2>/dev/null | head -12; done
! cat "$T"/notes-* | grep -q FAIL && [ "$(cat "$T"/notes-* | grep -c '^DONE')" = 2 ]
