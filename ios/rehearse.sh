#!/bin/bash
# Two simulated iPhones play each other. Usage: ios/rehearse.sh path/to/WinkDuel.app out-folder
APP=$1; OUT=$2; HERE=$(cd "$(dirname "$0")" && pwd); ID=com.trifmihai.winkduel; mkdir -p "$OUT"; rm -f /tmp/wink-*
RT=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and "iOS" in r["name"]][-1])')
TYPE=$(xcrun simctl list devicetypes -j | python3 -c 'import json,sys;print([d["identifier"] for d in json.load(sys.stdin)["devicetypes"] if d["name"].startswith("iPhone 1") and "Pro" in d["name"] and "Max" not in d["name"]][-1])')
echo "$RT $TYPE"
A=$(xcrun simctl create wink-a "$TYPE" "$RT"); B=$(xcrun simctl create wink-b "$TYPE" "$RT")
xcrun simctl boot "$A"; xcrun simctl boot "$B"; xcrun simctl bootstatus "$A" -b >/dev/null; xcrun simctl bootstatus "$B" -b >/dev/null
xcrun simctl install "$A" "$APP"; xcrun simctl install "$B" "$APP"
sed "1i\\
const ROLE='a',CODE='';
" "$HERE/rehearse.js" > /tmp/wink-a.js
xcrun simctl launch --stderr=/tmp/wink-err-a --stdout=/tmp/wink-out-a "$A" $ID -rehearse a -script /tmp/wink-a.js
seen=""; joined=""
shots(){ for w in a b; do D=$A; [ $w = b ] && D=$B; while read -r line; do k="$w $line"; case "$seen" in *"|$k|"*) continue;; esac; seen="$seen|$k|"
  case "$line" in READY*) xcrun simctl io "$D" screenshot "$OUT/$w-home.png" >/dev/null 2>&1;; SHOT*) xcrun simctl io "$D" screenshot "$OUT/$w-${line#SHOT }.png" >/dev/null 2>&1;; esac; echo "$w: $line"; done < <(cat /tmp/wink-notes-$w 2>/dev/null); done; }
for i in $(seq 260); do
  shots
  CODE=$(sed -n 's/^CODE //p' /tmp/wink-notes-a 2>/dev/null)
  if [ -n "$CODE" ] && [ -z "$joined" ]; then joined=1; sed "1i\\
const ROLE='b',CODE='$CODE';
" "$HERE/rehearse.js" > /tmp/wink-b.js; xcrun simctl launch --stderr=/tmp/wink-err-b --stdout=/tmp/wink-out-b "$B" $ID -rehearse b -script /tmp/wink-b.js; fi
  grep -qE "DONE|STOPPED" /tmp/wink-notes-a 2>/dev/null && grep -qE "DONE|STOPPED" /tmp/wink-notes-b 2>/dev/null && break
  sleep 0.7
done
shots; for w in a b; do echo "--- $w"; grep -iE "LENS|error|fatal" /tmp/wink-err-$w /tmp/wink-out-$w 2>/dev/null | head -15; done
! cat /tmp/wink-notes-* | grep -qE "FAIL|STOPPED" && [ "$(cat /tmp/wink-notes-* | grep -c DONE)" = 2 ]
