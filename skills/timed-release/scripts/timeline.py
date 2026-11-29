#!/usr/bin/env python3
"""Work a timed-release schedule backwards from the release target.

Model (minutes are measured, not guessed):
  stop -> full tests on tip (--tests) -> release PR opened -> CI on the PR (--ci),
  delta review runs in parallel (--review) -> merge when green AND reviewed
  -> tag (--merge after merge ready) -> published (--publish after tag).

Latest workable stop = release - publish - merge - max(ci, review) - tests.
Exit 0 when the target holds, 2 when it is impossible (prints the earliest publish).
Stdlib only, ASCII only.
"""
import argparse
import datetime as dt
import sys

BASE = dt.date(2000, 1, 1)


def parse_hhmm(s):
    s = s.strip()
    try:
        h, m = s.split(":")
        return dt.datetime.combine(BASE, dt.time(int(h), int(m)))
    except (ValueError, TypeError):
        raise argparse.ArgumentTypeError("time must be HH:MM (24h), got %r" % s)


def fmt(t):
    return t.strftime("%H:%M")


def plan(release, ci, tests, publish, merge=1, review=5, stop=None):
    """Return a dict describing the schedule. Times are datetimes on BASE (or BASE+1 day)."""
    for name, v in (("ci", ci), ("tests", tests), ("publish", publish), ("merge", merge), ("review", review)):
        if v < 0:
            raise ValueError("%s must be >= 0" % name)
    gate = max(ci, review)
    latest_stop = release - dt.timedelta(minutes=publish + merge + gate + tests)
    if stop is None:
        stop = latest_stop
    elif stop > release:
        # a stop later in the clock than the release is read as the previous day's stop
        stop = stop - dt.timedelta(days=1)
    tests_done = stop + dt.timedelta(minutes=tests)
    pr_opened = tests_done
    ci_green = pr_opened + dt.timedelta(minutes=ci)
    verdict = pr_opened + dt.timedelta(minutes=review)
    merged = max(ci_green, verdict)
    tag = merged + dt.timedelta(minutes=merge)
    published = tag + dt.timedelta(minutes=publish)
    slack = int((release - published).total_seconds() // 60)
    return {
        "stop": stop,
        "tests_done": tests_done,
        "pr_opened": pr_opened,
        "ci_green": ci_green,
        "verdict": verdict,
        "merged": merged,
        "tag": tag,
        "published": published,
        "release": release,
        "latest_stop": latest_stop,
        "slack": slack,
        "possible": published <= release,
    }


def render(p):
    lines = [
        "%s  STOP     what is merged and green on the release branch ships; the rest is parked" % fmt(p["stop"]),
        "%s  TESTS    full test run on the tip done" % fmt(p["tests_done"]),
        "%s  PR       release PR opened; CI starts; delta review starts" % fmt(p["pr_opened"]),
        "%s  VERDICT  review PASS/FAIL per commit" % fmt(p["verdict"]),
        "%s  GREEN    release PR check green" % fmt(p["ci_green"]),
        "%s  MERGE    merge with the noreply author email (no admin override)" % fmt(p["merged"]),
        "%s  TAG      tag == version file" % fmt(p["tag"]),
        "%s  PUBLISH  assets confirmed; owner install updated" % fmt(p["published"]),
        "%s  TARGET" % fmt(p["release"]),
        "",
        "latest workable stop: %s" % fmt(p["latest_stop"]),
    ]
    if p["possible"]:
        lines.append("slack: %d min" % p["slack"])
    else:
        lines.append(
            "IMPOSSIBLE: release by %s cannot be met; earliest publish %s (%d min late)"
            % (fmt(p["release"]), fmt(p["published"]), -p["slack"])
        )
    return "\n".join(lines)


def main(argv=None):
    ap = argparse.ArgumentParser(description="Work a timed release backwards from the target.")
    ap.add_argument("--release", required=True, type=parse_hhmm, help="publish target, HH:MM")
    ap.add_argument("--stop", type=parse_hhmm, help="owner's feature stop, HH:MM (omit to get the latest workable stop)")
    ap.add_argument("--ci", required=True, type=int, help="measured CI minutes for the release PR check")
    ap.add_argument("--tests", required=True, type=int, help="full test run minutes on the tip")
    ap.add_argument("--publish", required=True, type=int, help="tag -> published assets minutes")
    ap.add_argument("--merge", type=int, default=1, help="merge -> tag minutes (default 1)")
    ap.add_argument("--review", type=int, default=5, help="delta review minutes, runs parallel to CI (default 5)")
    a = ap.parse_args(argv)
    p = plan(a.release, a.ci, a.tests, a.publish, merge=a.merge, review=a.review, stop=a.stop)
    print(render(p))
    return 0 if p["possible"] else 2


if __name__ == "__main__":
    sys.exit(main())
