---
name: pipeline-fix-verify-loop
description: >-
  Fix a visual or data fault that can only be judged after a slow pipeline (an import, a build of
  generated data, a render run) without burning hours on wrong fixes: name the fault from the shipped
  files first, prove the fix on the smallest case, count how many places the rule reaches across ALL
  the data before building, let the picture or the owner's eyes judge (not a count), and get a second
  reviewer for any wide rule. Use when a fix "looks right in code" but each check takes tens of
  minutes, when a fix turns out to change far more than intended, or when someone says "it still
  looks wrong", "why did it take three tries", or "how many places does this touch".
---

# Pipeline fix-verify loop

## The problem

When the only real check is a slow pipeline plus a look at the result, a wrong fix costs the whole
pipeline time, and it is usually found late: one first fix took 45 minutes to be shown wrong, a second
took 35 minutes from pull request to "11 places missing". Two fixes that were meant for one case
turned out to reach 26 and 45 cases. Judging at the end of the loop is the expensive part.

## The loop

1. **Name the fault from the shipped files.** Open the actual output the user sees (the generated
   data, the exported file, the installed copy), not the source that makes it. Write the fault in one
   sentence with the file and the place. If you cannot, you are not ready to fix.
2. **Compare against what shipped, not a convenient base.** A copy that is hundreds of commits old
   makes a trial mean "old code plus my fix". Name the base (see the stale-baseline rule in
   `fable-fleet-orchestration`).
3. **Prove on the smallest case.** One place, the narrowest run that can show the fault and its fix.
   Time the run by phase (copy, the per-item pass, the all-data passes, the wait for the slot): a
   "named items only" run that still does two passes over everything is the first thing to fix if
   the loop is slow.
4. **Count breadth across all data before building.** Write the rule as a query over the whole data
   set and count what it matches. Expect "1" and be ready for "26". If the count is far above the
   case you meant, either narrow the rule or accept the wider change on purpose and list it.
5. **The picture, or the owner's eyes, is the judge.** A count of triangles, tiles or rows that
   moved is not a verdict. Take the still, look at it at full size, and compare before/after pairs
   that were really re-rendered. Ask for the owner's look early on a short sample, not at the end.
6. **A second reviewer for any wide rule.** A rule that reaches many places gets a reader in a
   different context who is told the count and asked "what did this change that nobody looked at".
7. **Then the big run.** Only after steps 1-6 pay for the full pipeline once.

## Traps

- Judging the fix by its own unit test: the test guards the code, not the look.
- A trial that regenerates every neighbour because its base is stale makes the fix look wider than
  it is, and the real width invisible.
- Partial output of a running pipeline is readable: count the finished items as they land.
- A fifth cause found late is a new item, not a reason to widen the first fix.

## Origin

From an afternoon of fixing generated-map faults behind a slow import step, where the loop's own
design (judge at the end, against an old base, without a breadth count) cost more than the fixes.
