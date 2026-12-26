#!/bin/bash
# Close fights (near.c), old recogniser against the present one. Usage: near.sh [first] [last] [old commit]. About a minute for 160 scenes on 4 cores.
A=${1:-0}; Z=${2:-159}; OLD=${3:-e5662c8}; cd "$(dirname "$0")"; T=$(mktemp -d); N=$(getconf _NPROCESSORS_ONLN); CC=$(command -v clang || echo cc)
mkdir $T/old; for f in beacon.c beacon.h; do git show $OLD:ios/WinkDuel/Core/$f > $T/old/$f || exit 1; done
$CC -O3 -w -DOLD -I$T/old -o $T/before near.c $T/old/beacon.c -lm && $CC -O3 -w -I../WinkDuel/Core -o $T/after near.c ../WinkDuel/Core/beacon.c -lm || exit 1
for v in ${ONLY:-before after}; do for i in $(seq 0 $((N - 1))); do $T/$v $((A + i)) $Z $N > $T/$v.$i & done; wait; cat $T/$v.? > $T/all-$v; done
python3 near.py $(for v in ${ONLY:-before after}; do echo $v=$T/all-$v; done); rm -r $T
