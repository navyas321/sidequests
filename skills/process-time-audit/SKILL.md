---
name: process-time-audit
description: >-
  Find where a project's time actually went and turn it into fixes: categorize the whole timeline
  (planning, designing, implementing, testing, releasing, waiting, fixing), take the top 3 categories,
  break each into its own top 3 causes, and finish with 9 major fixes plus a list of minor ones, each
  applied, not just written down. Use when the owner says the project feels slow, "where did the time
  go", "find the inefficiencies", "audit our process", or after a release that took far longer than its
  work did.
---

# Process time audit: 3 x 3 = 9 fixes

The method, as the owner asked for it: scan the timeline from the project's first day. Categorize
where the time went and pick the top 3. Go one level deeper inside each of those three and pick its
top 3. That gives 9 major fixes. Then collect the smaller ones and apply them all.

## 1. Gather facts from records, not memory

Use a facts helper (a cheaper model) to read and count. Analysing the counts is the lead's job.

| Source | What it gives |
|---|---|
| Session transcripts (JSONL) | wall-clock per turn, tool calls, waits (`sleep`, polling loops), agent spawns, failed commands |
| `git log --all --format='%h %ad %s' --date=iso` | when work landed, fix-up commits, reverts, merge commits per release |
| `gh run list --json conclusion,createdAt,updatedAt,headBranch` | CI minutes, failed/cancelled share, runs per PR |
| `gh pr list --state all --json createdAt,mergedAt,number` | open-to-merge time, PRs per release |
| Long-run logs (proofs, installs, builds) | duration per run, passes vs void runs |
| Release notes / tags | release dates, which releases slipped and why |

Express every number as hours, or as a share of the hours, with its source. A guessed category is
labelled as a guess.

## 2. Level 1: categorize the whole timeline

Bucket every block of time into: planning, designing, implementing, testing (local + CI), releasing
(proofs, packaging, installs), waiting (slots, checks, rate limits, idle), and rework (fixing what a
test, a review or the owner sent back). Waiting and rework are usually the biggest buckets, and
nobody thinks of them as time. Take the **top 3**.

## 3. Level 2: three causes inside each of the top 3

For each top category, ask "what inside this took the time?", and count again. Examples seen in practice:

- **Testing**: whole proof re-runs for a docs-only change; the same suite run locally, in CI and
  again at release; red runs from a compile error a quick `check` would have caught first.
- **Releasing**: a proof and then a second, separate install of the same artifact; recipes or count
  tests that conflict when release branches fold; releases that are ready together but cut one at a time.
- **Waiting**: CI that runs the full release profile on every PR; agents polling the API until it
  rate-limits; build-slot queues fed by more builders than the machine can run.
- **Rework**: new worktrees missing generated data or reference files; tests that hardcode counts,
  which another PR's data then breaks; stale background shells holding locks.

Take the **top 3 causes per category**. That makes 9.

## What a real audit found (one week, one game project, 178 builder agents)

Of 502 agent-hours, 122 hours were wall-clock time:

| Category | Share of agent-hours | Top causes inside it |
|---|---|---|
| waiting | 59% | builders polling whole-game runs in ~3-minute slices (82 h); waiting on CI (59 h); PC lock queue (42 h) |
| implementing | 18% | reading code and logs (46 h); writing code, ~100 throwaway patch scripts (28 h); git/PR plumbing (10 h) |
| testing | 9% (32% counting the waits on tests) | picture tours (30 h); whole-game runs (96 h); unit-test reruns (30 h) |

Planning was 0.3% and releasing 2%. The time the team worried about was not where the time went.
Other numbers worth collecting the same way:
- CI: 26% of runs failed or were cancelled, costing 50 h.
- Merge conflicts: 478 hand-resolved merges, concentrated in 5 big files.
- PR rounds: 157 of 468 branches needed 3 or more CI runs.

How to measure, so you can repeat it:
- **Agent-hours vs wall-clock.** Sum every thread's busy time for agent-hours. Count an hour of
  wall-clock when at least one thread was busy, and split it across categories in proportion to
  the threads active in each.
- **Waits from transcripts.** A wait is a gap after a `sleep`, a poll command or a background-job
  check. Attribute it to the last job that thread started.
- **Categories by keyword rules.** Record the rules in the report and treat shares as rough.

## 4. Write the 9 major fixes, plus the minor ones

Each fix names: the cause, the hours it cost (with its source), the change, and the check that
proves the change worked. Prefer fixes that **remove** a step or merge two steps over fixes that add
a rule. A fix that adds a gate needs a number showing the gate saves more than it costs.

Minor fixes are the long tail: a missing flag, a doc line, a tool default. List them in one table
and apply them in one pass.

## 5. Apply, then measure once

- Apply the fixes, not just the report: open the PRs, change the scripts, update the builder rules.
- Record the baseline numbers next to each fix, and re-measure after the next release or two.
- Drop a fix that did not move its number. Never keep a rule because it sounds safe.

## Output

One report (`reports/timeline-audit-<date>.md`) holding a level-1 table, three level-2 tables, the 9
fixes with their numbers, and the minor list. Give the owner a short summary: the top 3 sinks in hours,
and what was changed.
