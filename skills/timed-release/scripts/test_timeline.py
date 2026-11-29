import timeline as t


def hm(s):
    return t.parse_hhmm(s)


def test_template_example_fits_with_one_minute_slack():
    p = t.plan(hm("10:00"), ci=6, tests=4, publish=3, merge=1, review=5, stop=hm("09:45"))
    assert t.fmt(p["pr_opened"]) == "09:49"
    assert t.fmt(p["verdict"]) == "09:54"
    assert t.fmt(p["merged"]) == "09:55"
    assert t.fmt(p["tag"]) == "09:56"
    assert t.fmt(p["published"]) == "09:59"
    assert t.fmt(p["latest_stop"]) == "09:46"
    assert p["possible"] and p["slack"] == 1


def test_slow_ci_makes_target_impossible_and_reports_earliest():
    p = t.plan(hm("10:00"), ci=15, tests=4, publish=3, stop=hm("09:45"))
    assert not p["possible"]
    assert t.fmt(p["published"]) == "10:08"
    assert p["slack"] == -8
    assert "IMPOSSIBLE" in t.render(p)


def test_slow_review_gates_merge_instead_of_ci():
    p = t.plan(hm("10:00"), ci=2, tests=0, publish=0, merge=0, review=10, stop=hm("09:45"))
    assert t.fmt(p["ci_green"]) == "09:47"
    assert t.fmt(p["merged"]) == "09:55"


def test_no_stop_returns_latest_workable_stop_with_zero_slack():
    p = t.plan(hm("10:00"), ci=6, tests=4, publish=3)
    assert t.fmt(p["stop"]) == "09:46"
    assert p["slack"] == 0 and p["possible"]


def test_release_after_midnight():
    p = t.plan(hm("00:10"), ci=5, tests=5, publish=5, merge=0, review=0, stop=hm("23:50"))
    assert p["possible"] and p["slack"] == 5


def test_main_exit_codes(capsys):
    assert t.main(["--release", "10:00", "--stop", "09:45", "--ci", "6", "--tests", "4", "--publish", "3"]) == 0
    assert t.main(["--release", "10:00", "--stop", "09:45", "--ci", "30", "--tests", "4", "--publish", "3"]) == 2
    out = capsys.readouterr().out
    out.encode("ascii")  # output stays ASCII


def test_script_is_ascii():
    import os
    with open(os.path.join(os.path.dirname(__file__), "timeline.py"), "rb") as f:
        f.read().decode("ascii")
