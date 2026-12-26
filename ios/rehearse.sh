#!/bin/bash
# Two simulated iPhones play each other. Usage: ios/rehearse.sh path/to/WinkDuel.app out-folder
APP=$1; mkdir -p "$2"; OUT=$(cd "$2" && pwd); ID=com.trifmihai.winkduel
RT=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and "iOS" in r["name"]][-1])')
type(){ xcrun simctl list devicetypes -j | python3 -c 'import json,re,sys;print(max((int(m[1]),d["identifier"]) for d in json.load(sys.stdin)["devicetypes"] if (m:=re.fullmatch(sys.argv[1],d["name"])))[1])' "$1"; }
sim(){ n=$1; shift; perl -e 'alarm shift; exec @ARGV' "$n" xcrun simctl "$@"; }      # with a time limit in seconds
say(){ echo "$(date +%T) $*" | tee -a "$OUT/steps.txt"; }
on(){ for i in $(seq 120); do sim 20 bootstatus "$1" >/dev/null 2>&1 && { say "$2 is on"; return; }; sleep 2; done; say "$2 did not start"; }
if [ "$APP" = boot ]; then      # called first, so the phone starts while the app is being built
  A=$(xcrun simctl create wink-a "$(type 'iPhone (\d+) Pro')" "$RT"); B=$(xcrun simctl create wink-b "$(type 'iPhone SE \((\d)rd generation\)')" "$RT")
  echo "$A $B" > "$OUT/phones"; say "$RT, starting the first phone"; xcrun simctl boot "$A"; say "asked it to start"; exit 0
fi
ready(){ on "$1" "$2"; sim 90 install "$1" "$APP"; sim 20 privacy "$1" grant camera $ID 2>/dev/null; sim 20 privacy "$1" grant motion $ID 2>/dev/null; }
play(){      # play <folder> <seconds> <phone:role>...: runs the app on each phone, takes the pictures it asks for, and waits for the end
  O="$OUT/$1"; mkdir -p "$O"; T=$(mktemp -d /tmp/wink.XXXX); chmod 777 "$T"; SECS=$2; shift 2; seen=""; extra=""; [ $# = 1 ] && extra="-partner 1"
  for x in "$@"; do sim 60 terminate "${x%:*}" $ID 2>/dev/null; sim 120 launch "${x%:*}" $ID -rehearse "${x#*:}" -folder "$T" $extra; done
  sleep 6; sim 20 io "${1%:*}" screenshot "$O/a-home.png" >/dev/null 2>&1; touch "$T/go"; say "$O: go"
  END=$(( $(date +%s) + SECS )); while [ $(date +%s) -lt $END ]; do
    for x in "$@"; do w=${x#*:}; while read -r line; do k="$w $line"; case "$seen" in *"|$k|"*) continue;; esac; seen="$seen|$k|"
      case "$line" in SHOT*) sim 20 io "${x%:*}" screenshot "$O/$w-${line#SHOT }.png" >/dev/null 2>&1;; esac; say "$w: $line"; done < <(cat "$T/notes-$w" 2>/dev/null); done
    [ "$(cat "$T"/notes-* 2>/dev/null | grep -c '^DONE')" = $# ] && break; sleep 0.3; done
  sim 20 io "${1%:*}" screenshot "$O/a-last.png" >/dev/null 2>&1; cp "$T"/log-* "$O"/ 2>/dev/null
  ! cat "$T"/notes-* | grep -q FAIL && [ "$(cat "$T"/notes-* | grep -c '^DONE')" = $# ]
}
read -r A B < "$OUT/phones"; say "app is ready, waiting for the first phone"
ready "$A" a; play one 200 "$A:a"; ONE=$?; say "one phone with a simulated opponent: $([ $ONE = 0 ] && echo PASSED || echo FAILED)"
xcrun simctl spawn "$A" log show --last 6m --style compact --predicate 'process == "WinkDuel" AND messageType >= error' 2>/dev/null | tail -60 > "$OUT/errors.txt" & 
say "starting the second phone"; sim 120 boot "$B"; ready "$B" b
play small 150 "$B:a"; say "small phone with a simulated opponent: $([ $? = 0 ] && echo PASSED || echo FAILED)"
play two 200 "$A:a" "$B:b"; say "two phones: $([ $? = 0 ] && echo PASSED || echo FAILED)"
exit $ONE
