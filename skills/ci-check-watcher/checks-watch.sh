#!/usr/bin/env bash
# One shared watcher for every open PR's checks: one GitHub call a minute, one file per PR.
# usage: REPO=owner/name JOB=build OUT=reports/checks bash checks-watch.sh
# Waiters: until grep -qE "^<tip7> (SUCCESS|FAILURE|CANCELLED)" "$OUT/<pr>.txt"; do sleep 20; done
: "${REPO:?set REPO=owner/name}" "${JOB:?set JOB to the check name to follow}"
OUT=${OUT:-reports/checks}
mkdir -p "$OUT"
while true; do
  gh pr list --repo "$REPO" --state open --limit 100 --json number,headRefOid,statusCheckRollup \
    --jq '.[] | "\(.number) \(.headRefOid[0:7]) \(([.statusCheckRollup[]? | select(.name=="'"$JOB"'")
          | (if (.conclusion // "") == "" then .status else .conclusion end)] | first) // "NONE")"' 2>/dev/null |
  while read -r n tip state; do
    printf '%s %s\n' "$tip" "$state" > "$OUT/$n.tmp" && mv -f "$OUT/$n.tmp" "$OUT/$n.txt"
  done
  sleep 60
done
