#!/bin/bash
# Runs the 1,000 scenes on an old and the present recogniser and prints both side by side. Takes about 4 minutes on 4 cores.
# Usage: ios/tests/scenes.sh [first] [last] [old commit]. Scenes 0 to 799 are for tuning, 800 to 999 are set aside and shown separately.
A=${1:-0}; Z=${2:-999}; OLD=${3:-e5662c8}; cd "$(dirname "$0")"; T=$(mktemp -d); N=$(getconf _NPROCESSORS_ONLN); CC=$(command -v clang || echo cc)
mkdir $T/old; for f in beacon.c beacon.h; do git show $OLD:ios/WinkDuel/Core/$f > $T/old/$f || exit 1; done
$CC -O3 -march=native -w -DOLD -I$T/old -o $T/before scenes.c $T/old/beacon.c -lm && $CC -O3 -march=native -w -I../WinkDuel/Core -o $T/after scenes.c ../WinkDuel/Core/beacon.c -lm || exit 1
for v in before after; do for i in $(seq 0 $((N - 1))); do $T/$v $((A + i)) $Z $N > $T/$v.$i & done; wait; cat $T/$v.* > $T/all-$v; done
show(){ [ $1 -gt $2 ] && return; for v in before after; do awk -v a=$1 -v z=$2 '($1=="S"||$1=="A")&&$2>=a&&$2<=z' $T/all-$v > $T/$v-part; done; echo; echo "$3, $1 to $2"; python3 sum.py before=$T/before-part after=$T/after-part; }
show $A $Z "All scenes"; [ $A -lt 800 ] && [ $Z -ge 800 ] && { show $A 799 "Scenes used for tuning"; show 800 $Z "Scenes set aside"; }
[ -n "$KEEP" ] && cp $T/all-* "$KEEP"; rm -r $T
