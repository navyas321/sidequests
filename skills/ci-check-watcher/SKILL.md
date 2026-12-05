---
name: ci-check-watcher
description: >-
  Let many agents wait for GitHub PR checks without exhausting the API rate limit: ONE shared watcher
  reads every open PR's check state in a single call a minute and writes one small file per PR; agents
  wait on that file locally and make no GitHub calls of their own. Use when several agents or sessions
  wait on CI, when `gh` starts failing with HTTP 403 rate-limit errors, when someone reaches for
  `gh run watch` / `gh pr checks --watch` in a loop, or when deciding between polling and webhooks.
---

# CI check watcher: one poller, many waiters

## The failure it prevents

Every agent that waits for CI tends to write its own loop: `gh run watch` (polls every 3 s),
`gh pr checks --watch`, or `until gh run list ...; do sleep 5; done`. Six agents doing that spend the
whole 5,000-call hourly REST budget in well under an hour. Then every `gh` call fails with HTTP 403,
including the release script that needed it. Worse, a loop that waits for a run on a specific tip
never ends once a newer push supersedes that tip. It polls every few seconds for hours.

## The pattern

1. **One watcher, run by the orchestrator, in the background:**

   ```bash
   # checks-watch.sh: one call a minute covers ALL open PRs
   OUT=reports/checks; mkdir -p "$OUT"
   while true; do
     gh pr list --repo "$REPO" --state open --limit 100 \
       --json number,headRefOid,statusCheckRollup \
       --jq '.[] | "\(.number) \(.headRefOid[0:7]) \(([.statusCheckRollup[]? | select(.name=="'"$JOB"'")
             | (if (.conclusion // "") == "" then .status else .conclusion end)] | first) // "NONE")"' \
     | while read -r n tip state; do printf '%s %s\n' "$tip" "$state" > "$OUT/$n.tmp" && mv -f "$OUT/$n.tmp" "$OUT/$n.txt"; done
     sleep 60
   done
   ```

   A pending check has an empty `conclusion`, not null, so fall back to `status` when it is `""`.
   Otherwise every pending check reads as blank.

2. **Waiters read the file, never GitHub**, in the background:

   ```bash
   until grep -qE "^<tip7> (SUCCESS|FAILURE|CANCELLED)" reports/checks/<pr>.txt; do sleep 20; done
   ```

   Because the wait matches on the tip, it can't be fooled by an older run. Give it a bound
   (e.g. 90 min), or have the health check flag shells older than a few hours.

3. **One rule in the builder rules:** "no GitHub calls to wait for a check; wait on the file. Read a
   failed run's log with one call."

Cost: 60 calls an hour for any number of PRs and agents. A result is seen within a minute of the
check finishing.

## Polling vs webhooks (what GitHub recommends)

- GitHub's docs prefer webhooks over polling for integrations, because polling uses up the rate
  limit. Where you must poll, they say to poll serially and use conditional requests (ETag). An
  answer of 304 Not Modified does not count against the primary limit.
- Webhooks need an HTTPS endpoint GitHub can reach, such as a tunnel or a public host, plus a
  receiver that verifies the signature. That is a new internet-facing service.
- `gh webhook forward` (the cli/gh-webhook extension) avoids the public endpoint, but GitHub
  documents it for testing and development only, not for production use.
- For a handful of PRs whose checks run for tens of minutes, one serial poll a minute is the cheap,
  boring answer. Move to webhooks only when you need results within seconds.

## Checklist

- [ ] Exactly one process calls GitHub for check state; it is visible in the background task list.
- [ ] Builder briefs say "wait on reports/checks/<pr>.txt", and never mention `gh run watch`.
- [ ] Waits match on the tip SHA and have a bound.
- [ ] The health check lists background shells older than a few hours, and stale ones are stopped by
      process tree.
- [ ] `gh api rate_limit` is read when anything 403s. The `reset` time says when calls work again.
