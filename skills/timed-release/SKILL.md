---
name: timed-release
description: >-
  Turn an owner's one-line deadline ("feature stop at 9:45, release before 10") into a schedule that
  an orchestrator session and one or more builder sessions all follow, without anyone going idle.
  Builders keep building until the stop time. What is pushed and green at the stop ships, and the
  rest moves to the next version. Times are worked backwards from the release target using measured
  CI time. Release prep runs in parallel before the stop. Nobody reviews their own work. Use when the
  owner says "feature stop at", "release before", "ship by", "timed release", "code freeze at", or
  gives any clock time for a cut. Project-agnostic: needs only git, a CI that builds per branch, and a
  tag-triggered release. Ships timeline.py (works the clock backwards) + tests.
allowed-tools: Read, Write, Edit, Bash, Grep, Glob
argument-hint: "\"<owner's sentence>\" [--ci <min>] [--tests <min>] [--publish <min>]"
---

# timed-release

An owner gives one sentence with two clock times. The orchestrator turns it into exact times,
one message to each builder, and a ship-or-park call at the stop. Each rule below exists
because a real run broke it: a builder was told to freeze too early and sat idle for an hour,
and then the release was late anyway.

## When to use

- The owner says "feature stop at HH:MM", "release before HH:MM", "ship by", "timed release",
  "code freeze at", "cut at", or "tag it by".
- Several sessions (an orchestrator plus builders) are working toward a version and the owner
  sets a clock time.
- The owner moves a time ("make that 10:15"). Re-run the timeline and send the shifted times at
  once.
- Not for releases without an owner's clock time: never invent a due time. Use the headline
  release list in the releasing skill (one headline that must ship, two tries for the rest).

## The rules

1. **Read the sentence literally and restate it once.** Name three things: the stop time, the
   release target (published, not merely tagged), and the time zone. If a later message moves
   "that" time, it moves the **stop** time unless the owner says otherwise. Post your reading in
   one line, such as `Reading: feature stop 09:45 ET, published by 10:00 ET.`, and carry on. Do
   not stop to ask.
2. **A feature stop is not a freeze that starts now.** Until the stop time every session keeps
   building new features in priority order. Never tell a builder "start nothing new" before the
   stop. A builder that is waiting before the stop time means the orchestrator's message was
   wrong.
3. **Ship or park.** Whatever is pushed and green at the stop ships, and whatever is not finished
   moves to the next version. Build each feature on its own side branch, and merge it to the
   release branch only when it passes. That way the release branch tip can be released at any
   moment, and half-done work never sits on it.
4. **Work backwards from the release target.** First measure today's CI time: ask the builder,
   or read the last runs (`gh run list --limit 5 --json name,createdAt,updatedAt`). Then set the
   times for each step: stop, full test run on the tip, release PR opened, review verdict, merge,
   tag, published. If CI time makes the target impossible, say so at once and give the earliest
   possible time. `scripts/timeline.py` does the arithmetic.
5. **Prepare the release in parallel, before the stop.** Anything that does not depend on the
   last features gets done early: release notes, a README pass, screenshots, the version bump on
   a prep branch, and the independent review of everything already pushed. After the stop, only
   the delta is reviewed.
6. **Nobody reviews or closes their own work.** The builder reviews the orchestrator's commits,
   and the orchestrator reviews the builder's. Each review is one line per commit: `PASS`, or
   what is wrong. A FAIL that cannot be fixed in five minutes is reverted, not shipped.
7. **Send each builder one message** (template below). It quotes the owner's words and gives:
   - the ordered feature list to keep building
   - the ship-or-park rule
   - the exact clock times
   - who does which release step
   - what to report back

   If the owner changes a time, send the shifted times at once.
8. **At the stop, run the release steps in order:**
   1. Full tests on the tip.
   2. Open the release PR and get a review PASS.
   3. Wait for a green check, then merge. Pass the owner's noreply author email to the merge
      command. Never use an admin override.
   4. Tag with exactly the version in the version file.
   5. Confirm the published assets.
   6. Update the owner's own install.
9. **Tell the owner in short lines:** what ships, what moved to the next version, and the actual
   publish time. Record the moved items in the tracker within the hour.

## Timeline template (one screen, worked backwards)

Fill it from the bottom up: start at the target, subtract each measured step, and stop at the
feature stop. Or run
`python scripts/timeline.py --release 10:00 --stop 09:45 --ci 6 --tests 4 --publish 3`.

```
Owner: "feature stop at 9:45, release before 10"   (read as: stop 09:45 ET, published by 10:00 ET)
Measured: CI 6 min (last 5 runs), full tests 4 min, release build 3 min, merge+tag 1 min

  now  .. 09:45  BUILD   builders keep shipping features in priority order (side branch -> green -> merge)
                 PREP    in parallel: notes, README pass, screenshots, version bump, review of pushed work
  09:45          STOP    whatever is on the release branch and green ships; the rest is parked
  09:45 .. 09:49 TESTS   full test run on the release branch tip
  09:49          PR      release PR opened (version bump + notes); CI starts
  09:49 .. 09:55 CI      release PR check; reviewer checks ONLY the delta since the early review
  09:54          VERDICT review PASS/FAIL per commit (FAIL not fixable in 5 min -> revert)
  09:55          MERGE   green check + PASS -> merge with the noreply author email
  09:56          TAG     tag vX.Y.Z == version file -> release workflow
  09:59          PUBLISH assets confirmed on the release page; owner's install updated
  10:00          TARGET  (slack: 1 min)
```

If the latest workable stop is earlier than the owner's stop, the target cannot be met. Say so
in the first message: `Release before 10:00 is not possible with 15 min CI: earliest publish
10:08. Keeping stop 09:45 unless you say otherwise.`

## Builder message template

```
Owner, quoted: "<the owner's exact words>"
My reading: feature stop <HH:MM TZ>, published by <HH:MM TZ>. Not a freeze now: keep building.

Keep building, in this order (one side branch each, merge to <release-branch> only when green):
  1. <feature>   2. <feature>   3. <feature>   ...

Ship or park: what is merged and green on <release-branch> at <stop> ships. Anything unfinished
moves to <next version>. Do not push half-done work to <release-branch>.

Clock (worked back from the target, CI measured at <N> min):
  <stop>     stop        <tests>  full tests on tip (you)    <pr>      release PR opened (you)
  <verdict>  review (me) <merge>  merge, noreply email (you) <tag>     tag = version file (you)
  <publish>  assets confirmed (you), owner install updated (me)

Before the stop, in parallel: <who> writes notes, <who> README pass + screenshots, <who> bumps
the version on a prep branch. I review everything already pushed now and only the delta after
the stop. You review my commits: one line each, PASS or what is wrong.

Report back now: what is in progress, whether each item will make <stop>, today's CI time.
```

## Ship-or-park checklist (at the stop)

- [ ] Stop time reached. List what is on the release branch and what is still on side branches.
- [ ] Every side branch not merged and green is parked: named in the tracker for the next version,
      branch kept, nothing reverted on the release branch for it.
- [ ] Full tests on the release branch tip pass, from a fresh run stamped with that commit.
- [ ] Every commit since the early review has one review line from someone who did not write it.
      FAIL not fixable in 5 min -> reverted.
- [ ] Release PR opened. The version file is bumped and the notes list only what ships.
- [ ] Check green and review PASS, then merged with the owner's noreply author email (no admin
      override).
- [ ] Tag equals the version file. The release workflow ran and the published assets are the
      expected ones.
- [ ] Owner's own install updated to the new version.
- [ ] Owner told what shipped, what moved, and the actual publish time. Moved items recorded in
      the tracker within the hour.

## Mistakes this prevents

- **Freezing early.** "Feature stop at 9:45" read as "freeze now", so a builder idles for an hour
  of build time. The stop is a time, not a mood.
- **Half-done work on the release branch.** It forces a scramble or revert at the stop. Side
  branches plus merge-on-green keep the tip releasable at every moment.
- **README and notes left for after the stop.** They then consume the whole buffer. Prepare them
  in parallel before the stop.
- **Self-review.** The author passes their own commit, and the bug ships. Cross-review, one line
  per commit.
- **Discovering CI time too late.** The target was impossible from the start, and nobody said so.
  Measure CI first, and report the earliest possible time at once.
- **Admin-merging past a red or missing check.** This breaks the release branch at the worst
  moment. Wait for green, or park the feature.
- **Times drifting between sessions.** When the owner moves the time, every builder gets the
  shifted clock in one message, at once.
- **A cadence clock that starts at the cut.** With a repeating cadence ("a release every 2 hours"),
  the next list's clock starts when the previous release is **published**, not when its cut
  started. A release step (build, proof, install) can take most of the interval, and the owner's
  words were "the timer should start after the last release has finished". The previous clock
  started at the cut, so it was already near zero when the next list opened.
- **A due time computed from the list's size.** Dividing the open pieces by a rate made one list due
  11 hours out, while the orchestrator was telling the owner "the next cut is at 21:00". A cadence
  list is due *cadence minutes* after it opens, whatever its size. Whatever has merged by then ships.
- **A cut at an odd minute.** When the owner names a clock time ("make the cut at a clean 19:00"),
  set the due time to exactly that instant in UTC. Do not leave it at the computed 18:47.

## timeline.py

`scripts/timeline.py` is stdlib-only and ASCII. It works the clock backwards from the release
target:

```
python scripts/timeline.py --release 10:00 --stop 09:45 --ci 6 --tests 4 --publish 3 [--merge 1] [--review 5]
```

It prints every step time, the latest workable stop, and the slack. If the owner's stop is too
late, it prints `IMPOSSIBLE` and the earliest publish time, and exits with code 2. Without
`--stop`, it prints the latest stop that still meets the target. Tests:
`python -m pytest scripts/test_timeline.py`.
