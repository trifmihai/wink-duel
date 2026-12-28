#!/bin/bash
# Every state of the app on one simulated iPhone: where everything is, then full-size pictures. measure.sh <app> <out> <pro|se>
APP=$1; OUT=$2; mkdir -p "$OUT"; ID=com.trifmihai.winkduel
RT=$(xcrun simctl list runtimes -j | python3 -c 'import json,sys;print([r["identifier"] for r in json.load(sys.stdin)["runtimes"] if r["isAvailable"] and "iOS" in r["name"]][-1])')
type(){ xcrun simctl list devicetypes -j | python3 -c 'import json,re,sys;print(max((int(m[1]),d["identifier"]) for d in json.load(sys.stdin)["devicetypes"] if (m:=re.fullmatch(sys.argv[1],d["name"])))[1])' "$1"; }
if [ "$1" = boot ]; then P=$(xcrun simctl create booth "$(type "$([ "$3" = se ] && echo 'iPhone SE \((\d)rd generation\)' || echo 'iPhone (\d+) Pro')")" "$RT"); echo "$P" > "$OUT/phone"; xcrun simctl boot "$P"; exit; fi
P=$(cat "$OUT/phone"); for i in $(seq 60); do perl -e 'alarm shift; exec @ARGV' 20 xcrun simctl bootstatus "$P" >/dev/null 2>&1 && break; sleep 2; done
xcrun simctl install "$P" "$APP" || { sleep 20; xcrun simctl install "$P" "$APP"; }; xcrun simctl privacy "$P" grant camera $ID; xcrun simctl privacy "$P" grant motion $ID
echo "$RT $(xcrun simctl list devices | grep "$P")" | tee "$OUT/phone.txt"
pass(){ T=$(mktemp -d /tmp/booth.XXXX); chmod 777 "$T"; xcrun simctl terminate "$P" $ID 2>/dev/null; xcrun simctl launch "$P" $ID -stage 1 -folder "$T" -probe $1 ${ONLY:+-only $ONLY}; END=$(( $(date +%s) + $2 )); last=""
  while [ $(date +%s) -lt $END ] && ! grep -q "^DONE" "$T/notes" 2>/dev/null; do
    n=$(cat "$T/ask" 2>/dev/null); if [ -n "$n" ] && [ "$n" != "$last" ]; then xcrun simctl io "$P" screenshot --type=png --mask=ignored "$OUT/pictures/$n.png" >/dev/null 2>&1; last=$n; [ "$(cat "$T/ask")" = "$n" ] || { rm -f "$OUT/pictures/$n.png"; echo "FAIL late picture of $n" | tee -a "$OUT/notes.txt"; }; echo "$(date +%T) $n"; printf %s "$n" > "$T/got"; else sleep 0.05; fi; done
  cat "$T/notes" 2>/dev/null | tee -a "$OUT/notes.txt"; grep -q "^DONE" "$T/notes" 2>/dev/null || { echo "never finished, last: $last"; xcrun simctl spawn "$P" log show --last 2m --predicate 'process == "WinkDuel"' 2>/dev/null | tail -40; ls ~/Library/Logs/DiagnosticReports 2>/dev/null | tail -3; for f in $(ls -t ~/Library/Logs/DiagnosticReports/WinkDuel* 2>/dev/null | head -1); do head -c 6000 "$f"; done; }
  [ $1 = 1 ] && { mkdir -p "$OUT/where"; cp "$T"/*.json "$OUT/where/" 2>/dev/null; ls "$OUT/where" | wc -l; }; }
mkdir -p "$OUT/pictures"; pass 1 900; pass 0 4200; ls "$OUT/pictures" | wc -l; du -sh "$OUT"
