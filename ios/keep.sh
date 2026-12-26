#!/bin/bash
# Keeps test results where they can be read: a branch of its own that is replaced every time. Usage: ios/keep.sh branch name=path ...
B=$1; shift; N=$(cat "$(dirname "$0")/version.txt"); D=${RUNNER_TEMP:-/tmp}/keep; mkdir -p "$D"
for a in "$@"; do p=${a#*=}; [ -e "$p" ] || continue; rm -rf "$D/${a%%=*}"; cp -R "$p" "$D/${a%%=*}"; done
cd "$D" && rm -rf .git && echo "Build $N (run $GITHUB_RUN_NUMBER) of $GITHUB_SHA. Made automatically, for checking only." > README.md
find . -name "*.png" | while read -r f; do sips -s format jpeg -Z 1400 "$f" --out "${f%.png}.jpg" >/dev/null 2>&1 && rm "$f"; done
git init -q -b keep && git add -A && git -c user.name=github-actions -c user.email=actions@users.noreply.github.com commit -qm "Results of build $N"
git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY" keep:"$B" && echo "kept in $B"
