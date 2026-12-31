#!/bin/bash
# Two simulated iPhones play each other. Usage: ios/rehearse.sh path/to/WinkDuel.app out-folder
HERE=$(cd "$(dirname "$0")" && pwd); APP=$1; mkdir -p "$2"; OUT=$(cd "$2" && pwd); ID=com.trifmihai.winkduel
RT=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and "iOS" in r["name"]][-1])')
type(){ xcrun simctl list devicetypes -j | python3 -c 'import json,re,sys;print(max((int(m[1]),d["identifier"]) for d in json.load(sys.stdin)["devicetypes"] if (m:=re.fullmatch(sys.argv[1],d["name"])))[1])' "$1"; }
sim(){ n=$1; shift; perl -e 'alarm shift; exec @ARGV' "$n" xcrun simctl "$@"; }      # with a time limit in seconds
say(){ echo "$(date +%T) $*" | tee -a "$OUT/steps.txt"; }
on(){ L=$(( $(date +%s) + 900 )); while [ $(date +%s) -lt $L ]; do sim 20 bootstatus "$1" >/dev/null 2>&1 && { say "$2 is on"; return 0; }; sleep 2; done; say "$2 did not start in 15 minutes"; return 1; }
if [ "$APP" = boot ]; then      # called first, so the phone starts while the app is being built
  A=$(xcrun simctl create wink-a "$(type 'iPhone (\d+) Pro')" "$RT"); B=$(xcrun simctl create wink-b "$(type 'iPhone SE \((\d)rd generation\)')" "$RT")
  echo "$A $B" > "$OUT/phones"; say "$RT, starting the ${3:-first} phone"; xcrun simctl boot "$([ "$3" = monsters ] && echo "$B" || echo "$A")"; say "asked it to start"; exit 0
fi
ready(){ on "$1" "$2" || return 1; sim 240 install "$1" "$APP" || sim 240 install "$1" "$APP" || { say "$2: the app could not be installed"; return 1; }; say "$2 has the app"; sim 60 privacy "$1" grant camera $ID 2>/dev/null; sim 60 privacy "$1" grant motion $ID 2>/dev/null; true; }
play(){      # play <folder> <seconds> <minutes, 0: first to 3> <phone:role>...: runs the app on each phone, takes the pictures it asks for, and waits for the end
  O="$OUT/$1"; mkdir -p "$O"; T=$(mktemp -d /tmp/wink.XXXX); chmod 777 "$T"; SECS=$2; MIN=$3; PAGE=$4; LAB=$5; shift 5; seen=""; extra=""; [ $# = 1 ] && extra="-partner 1"
  for x in "$@"; do sim 60 terminate "${x%:*}" $ID 2>/dev/null; sim 120 launch "${x%:*}" $ID -rehearse "${x#*:}" -folder "$T" -minutes $MIN -page "$PAGE" ${LAB:+-lab $LAB} $extra $MORE; done
  sleep 6; for x in "$@"; do sim 20 io "${x%:*}" screenshot "$O/${x#*:}-home.png" >/dev/null 2>&1; done; touch "$T/go"; say "$O: go, load $(sysctl -n vm.loadavg)"
  END=$(( $(date +%s) + SECS )); while [ $(date +%s) -lt $END ]; do
    for x in "$@"; do w=${x#*:}; while read -r line; do k="$w $line"; case "$seen" in *"|$k|"*) continue;; esac; seen="$seen|$k|"
      case "$line" in SHOT*) sim 20 io "${x%:*}" screenshot "$O/$w-${line#SHOT }.png" >/dev/null 2>&1; touch "$T/got-$w-${line#SHOT }";; esac; say "$w: $line"; done < <(cat "$T/notes-$w" 2>/dev/null); done
    [ "$(cat "$T"/notes-* 2>/dev/null | grep -c '^DONE')" = $# ] && break; sleep 0.3; done
  for x in "$@"; do sim 20 io "${x%:*}" screenshot "$O/${x#*:}-last.png" >/dev/null 2>&1; done
  for x in "$@"; do w=${x#*:}; while read -r line; do case "$seen" in *"|$w $line|"*) ;; *) say "$w, read at the end: $line";; esac; done < <(cat "$T/notes-$w" 2>/dev/null); done
  for x in "$@"; do sim 60 terminate "${x%:*}" $ID 2>/dev/null; done      # all simulated phones share one network: an app left open would still offer its old match
  cp "$T"/log-* "$O"/ 2>/dev/null
  grep -qs "^NUMBERS" "$T"/notes-* || { for x in "$@"; do say "${x#*:} stopped after: $(tail -1 "$T/notes-${x#*:}" 2>/dev/null)"; done; say "FAIL the match never came to an end"; return 1; }
  # Both players must end with the same numbers: knockouts/hits/misses.
  say "final numbers, knockouts/hits/misses: $(cat "$T"/notes-* | grep '^NUMBERS' | tr '\n' ' ')"
  [ "$(cat "$T"/notes-* | grep -c '^NUMBERS')" = 2 ] && [ "$(cat "$T"/notes-* | grep '^NUMBERS' | sort -u | wc -l | tr -d ' ')" = 1 ] || { say "FAIL the numbers differ"; return 1; }
  ! cat "$T"/notes-* | grep -q FAIL && [ "$(cat "$T"/notes-* | grep -c '^DONE')" = $# ]
}
read -r A B < "$OUT/phones"
# New simulated phones are busy with themselves for minutes: wait for calm before a match, or it says nothing about the game.
load(){ sysctl -n vm.loadavg | tr -d '{}' | awk '{print int($1)}'; }
calm(){ L=$(( $(date +%s) + $1 )); while [ $(date +%s) -lt $L ] && [ "$(load)" -ge $(( $(sysctl -n hw.ncpu) * 2 )) ]; do sleep 10; done; say "the Mac's load is $(load) on $(sysctl -n hw.ncpu) processors"; }
if [ "$3" = one ]; then
  say "app is ready, waiting for the first phone"; ready "$A" a
  MORE="-try last=1"; play one 300 2 New "" "$A:a"; R=$?; MORE="-try miss=1"; say "one phone, a 2-minute match with a simulated opponent: $([ $R = 0 ] && echo PASSED || echo FAILED)"
  # Many choices of the Lab at once, to see that they work together.
  play lab 300 0 "Look and feel" end=3,hits=1,bullets=1,reload=2,middle=1,help=1,life=2,heal=1,prize=2,proof=2,early=1,sun=2,speed=2,smooth=2,eyes=1,hold=1,ring=2,dot=2,view=2,dead=1,text=1,voice=2 "$A:a"; Q=$?; say "one phone with many choices changed: $([ $Q = 0 ] && echo PASSED || echo FAILED)"
  # "One more?", "Last fall", phones that go silent, the X on the result, and a log without a shot.
  MORE="-story result"; play story 480 0 Home end=0,more=1,fall=1 "$A:a"; W=$?; say "one phone, the ends of two matches: $([ $W = 0 ] && echo PASSED || echo FAILED)"
  # The three new moves of the Lab, each case with a known right answer.
  MORE="-story new"; play new 330 0 Safety end=6,life=0,loud=1,clear=1,cat=1 "$A:a"; N=$?; say "one phone, the new moves: $([ $N = 0 ] && echo PASSED || echo FAILED)"
  # Tank, Assassin and Soldier, each rule with a known right answer.
  MORE="-story classes -kinds 1,2"; play classes 330 0 Classes "" "$A:a"; C=$?; say "one phone, the classes: $([ $C = 0 ] && echo PASSED || echo FAILED)"
  MORE=""
  # The licence, three results in a row, "One more?" and an ad between two matches.
  MORE="-story evening -kinds 0,0"; play evening 420 0 Home end=0 "$A:a"; E=$?; say "one phone, a whole evening: $([ $E = 0 ] && echo PASSED || echo FAILED)"
  # Every reason for a tap to fire nothing has to be on the screen within 0.1 seconds.
  MORE="-story taps"; play taps 700 0 Settings fall=1,kinds=1 "$A:a"; K=$?; say "one phone, every reason a tap can do nothing: $([ $K = 0 ] && echo PASSED || echo FAILED)"
  MORE=""
  exit $(( R + Q + W + N + C + K + E ))
elif [ "$3" = monsters ]; then      # the small phone alone on its own Mac, so that the five monsters get a fair match
  ready "$B" a || exit 1; sim 240 launch "$B" $ID >/dev/null 2>&1; sleep 8; sim 60 terminate "$B" $ID >/dev/null 2>&1
  MORE="-dark 1 -hide 1"      # as dark as a home in the evening, and nobody in sight for a while
  for n in 1 2; do
    calm 900; play small 300 2 Sounds bullets=0,monster=1 "$B:a"; R=$?; say "small phone, all five monsters, try $n: $([ $R = 0 ] && echo PASSED || echo FAILED)"
    # Only a match that never began, because the Mac was too busy, is played again.
    [ $R = 0 ] || ! grep -q "counted 0 hits and 0 misses" "$OUT/steps.txt" && break
  done
  exit $R
else
  ready "$A" a; sim 60 boot "$B" 2>/dev/null; ready "$B" b || { say "FAIL no second phone, so the small phone and the two-phone match were not tested"; exit 1; }
  # Both phones share one Mac: open the app once on each, then wait for calm.
  for x in "$A" "$B"; do sim 240 launch "$x" $ID >/dev/null 2>&1; sleep 8; sim 60 terminate "$x" $ID >/dev/null 2>&1; done
  calm 600
  # The most important match first, and results are kept after each, because a slow Mac may not get to the end.
  keep(){ [ -z "$KEEP" ] || "$HERE/keep.sh" "$KEEP" shots="$OUT" >/dev/null 2>&1 || echo "results not kept"; }
  MORE="-day 1"; play two 330 2 Match "" "$A:a" "$B:b"; Q=$?; say "two phones: $([ $Q = 0 ] && echo PASSED || echo FAILED)"; keep
  calm 300; MORE="-kinds 0,2"; play classes 330 2 Classes "" "$A:a" "$B:b"; C=$?; say "two phones, Soldier against Assassin: $([ $C = 0 ] && echo PASSED || echo FAILED)"; keep
  calm 300; MORE="-partner 1 -story away"; play away 260 0 Home end=6 "$A:a" "$B:b"; W=$?; say "three players, one loses the host and comes back: $([ $W = 0 ] && echo PASSED || echo FAILED)"; keep
  calm 300; MORE="-try cat=1"; play moves 330 2 New loud=1,clear=1,cat=1 "$A:a" "$B:b"; N=$?
  # Both logs tell of the same uses, seen from both sides, and every hit has to follow from the rules.
  python3 "$HERE/tests/uses.py" "$OUT/moves/log-a.txt" "$OUT/moves/log-b.txt" > "$OUT/moves/uses.txt" 2>&1 || N=1; while read -r line; do say "$line"; done < "$OUT/moves/uses.txt"
  say "two phones, the new moves on: $([ $N = 0 ] && echo PASSED || echo FAILED)"; keep
  exit $(( Q + W + N + C ))
fi
