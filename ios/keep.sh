#!/bin/bash
# Keeps files in a draft release that only the owner sees. Usage: ios/keep.sh name=path ...
R=repos/$GITHUB_REPOSITORY/releases
id=$(gh api "$R?per_page=30" --jq '[.[]|select(.draft and .name=="Checks")][0].id // empty')
[ -n "$id" ] || id=$(gh api "$R" -f tag_name=checks -f name=Checks -F draft=true --jq .id)
for a in "$@"; do f=${a#*=}; [ -s "$f" ] || continue
  curl -sS -o /dev/null -w "${a%%=*} %{http_code}\n" -H "Authorization: Bearer $GH_TOKEN" -H "Content-Type: application/octet-stream" --data-binary @"$f" "https://uploads.github.com/$R/$id/assets?name=$GITHUB_RUN_NUMBER-${a%%=*}"
done
