#!/bin/bash
# Keeps the measurements, full size and uncompressed, on a branch of their own. keep.sh <branch> <folder>
D=$(mktemp -d); cp -R "$2"/. "$D"; cd "$D" && echo "Measured from $GITHUB_SHA. Made automatically." > README.md && git init -q -b keep && git add -A && git -c user.name=github-actions -c user.email=actions@users.noreply.github.com commit -qm "Measurements"
git push -qf "https://x-access-token:$GH_TOKEN@github.com/$GITHUB_REPOSITORY" keep:"$1" && echo "kept in $1"
