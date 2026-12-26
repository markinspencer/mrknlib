from array import array
from contextlib import nullcontext
from hashlib import sha256
import json
from pathlib import Path
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from compare.evidence import Case, Launch, Measurement, launches
from compare.redraw import check_launch, check_record, redrawing
from compare.runner import confirmation_plan, replay
import test_focused
from test_startup import save_builds, save_json


REFRESH = 20_000_000
STARTED = 10**12
DISPLAY = {"name": "Test display", "area": [0, 0, 1080, 1920], "work_area": [0, 0, 1080, 1872], "width": 1080, "height": 1920,
           "refresh_hz": 50, "orientation": 1, "bits_per_pixel": 32}
READY = {"rectangle": [10, 1762, 110, 1862], "colors": [1, 2], "display": DISPLAY}


class RedrawRuleTest(unittest.TestCase):
    launch = Launch("comparison", "vulkan", "normal", 1, "candidate", "distinct")
    window = [140, 605, 940, 1237]

    def check(self, gaps, uncovered_start=0, uncovered_end=0, window=window, process=42):
        ticks = array("q", [STARTED + REFRESH])
        for gap in gaps:
            ticks.append(ticks[-1] + round(gap * REFRESH))
        rows = [{"started": ticks[0] + 5 - uncovered_start, "finished": ticks[0] + 10},
                {"started": ticks[0] + 10, "finished": ticks[-1] - 5 + uncovered_end}]
        measurement = Measurement(("Test GPU", "sync-1", "3", "1", "1000000000", "1", "50/1"), 10**9, (), (), {"scene": Case("", rows, 0, 0)})
        receipt = {"pid": 42, "started_ns": STARTED, "finished_ns": ticks[-1] + REFRESH}
        entry = {"log": self.launch.log, "process": process, "ticks": len(ticks), "benchmark_window": window}
        check_launch(READY, entry, ticks, self.launch, receipt, measurement)

    def test_redraws_at_nearly_every_refresh_are_accepted(self):
        for name, gaps in (("every refresh", [1] * 100), ("uneven wakeups", [0.6, 1.4] * 50), ("pause of four refreshes", [*[1] * 99, 4]),
                           ("three single misses", [1, 2, 1] * 3), ("ten misses in a thousand", [*[1] * 990, *[2] * 10])):
            with self.subTest(name):
                self.check(gaps)

    def test_missing_late_or_foreign_redraws_are_rejected(self):
        steady = [1] * 100
        for name, gaps, changes, message in (
            ("first frame uncovered", steady, {"uncovered_start": 10}, "from before the first measured frame"),
            ("last frame uncovered", steady, {"uncovered_end": 10}, "until after the last one"),
            ("steady but too slow", [1.44] * 100, {}, "missed 44 redraws"),
            ("pause of five refreshes", [*[1] * 999, 5], {}, "not redrawn for 5.0 refreshes"),
            ("four single misses", [1, 2, 1] * 4, {}, "missed 4 redraws"),
            ("eleven misses in a thousand", [*[1] * 989, *[2] * 11], {}, "missed 11 redraws"),
            ("benchmark window over the rectangle", steady, {"window": [0, 1000, 1080, 1800]}, "covered the redrawn rectangle"),
            ("benchmark window on another display", steady, {"window": [1140, 605, 1940, 1237]}, "on another display"),
            ("another process", steady, {"process": 43}, "followed another launch"),
        ):
            with self.subTest(name), self.assertRaisesRegex(ValueError, message):
                self.check(gaps, **changes)


class HelperEndTest(unittest.TestCase):
    def test_a_run_counts_only_if_its_helper_ends_cleanly(self):
        helper = f"""
import json, sys, time
say = lambda event, **fields: print(json.dumps({{"event": event, **fields}}), flush=True)
open(sys.argv[1], "xb").close()
say("ready", **{READY!r})
sys.stdin.readline()
say("stopped", ticks=0, sha256={sha256().hexdigest()!r})
"""
        self.addCleanup(patch.stopall)
        for name, ending, limit, code, reason in (
            ("clean exit", "", 15, 0, None),
            ("error exit", "sys.exit(3)", 15, 3, "the process ended with exit 3"),
            ("late failure", 'say("failed", reason="cannot close the log")', 15, 0, "cannot close the log"),
            ("no end", "time.sleep(60)", 1, 1, "no answer within 1 seconds"),
        ):
            with self.subTest(name), TemporaryDirectory() as folder:
                root, script, plan = Path(folder), Path(folder, "helper.py"), {"run_id": "c" * 32}
                script.write_text(helper + ending, encoding="utf-8")
                with patch("compare.redraw.HELPER", script):
                    with self.assertRaisesRegex(ValueError, reason) if reason else nullcontext():
                        with redrawing(root, plan) as desktop:
                            patch("compare.redraw.ANSWER_SECONDS", limit).start()
                    record = json.loads((root / "redraw.json").read_text(encoding="utf-8"))
                    self.assertEqual((desktop.process.poll(), record["exit"], record["error"]), (code, code, reason))
                    with self.assertRaisesRegex(ValueError, reason) if reason else nullcontext():
                        check_record(root, plan, [], {})


class SavedRedrawTest(unittest.TestCase):
    def save_run(self, plan, **options):
        run = test_focused.SavedRunTest()
        run.root = Path(self.enterContext(TemporaryDirectory())).resolve() / "original"
        builds = save_builds(run.root, plan)
        run.save_run(plan, builds, launches(plan), **options)
        return run, builds

    def test_a_confirmation_redraws_the_same_corner_of_the_same_display(self):
        slower = lambda launch: (0.02, 0.2 + 0.1 * (
            (launch.block, launch.side, launch.mode, launch.selection) == ("repeat", "candidate", "normal", "caller-scene-white")))
        run, builds = self.save_run(test_focused.CALLERS, cost=slower)
        root = run.root / "confirmations/d3d12-normal"
        root.mkdir(parents=True)
        original = json.loads((run.root / "plan.json").read_text(encoding="utf-8"))
        plan = confirmation_plan(run.root, original, "d3d12", "normal", "f" * 32, "Repeat the uncertain mode")
        run.save_run(plan, builds, launches(plan), root, begin=10**13)
        self.assertEqual(replay(root)["confirmation"]["shows"], "pass")
        run.edit(root / "redraw.json", lambda record: record["ready"].update(rectangle=[970, 1762, 1070, 1862]))
        with self.assertRaisesRegex(ValueError, "on another display or in another corner"):
            replay(root)

    def test_a_run_needs_its_own_complete_redraw_record(self):
        plan = test_focused.smoke(test_focused.CALLERS)
        root = self.save_run(plan)[0].root
        self.assertEqual(replay(root)["verdict"], "pass")
        saved, ticks = json.loads((root / "redraw.json").read_text(encoding="utf-8")), array("q", (root / "redraw.ticks").read_bytes())
        last = saved["launches"][-1]

        def rejects(message, drawn=ticks, sha=None, **changes):
            (root / "redraw.ticks").write_bytes(drawn.tobytes())
            stopped = {"ticks": len(drawn), "sha256": sha or sha256(drawn.tobytes()).hexdigest()}
            save_json(root / "redraw.json", {**saved, "stopped": stopped, **changes})
            with self.subTest(message), self.assertRaisesRegex(ValueError, message):
                replay(root)

        rejects("belongs to another run", run_id="d" * 32)
        rejects("redraw helper: a window of process 7 covers the rectangle", error="a window of process 7 covers the rectangle")
        rejects("did not start and stop in order", stopped=None)
        rejects("did not start and stop in order", exit=1)
        rejects("the redraw helper is not the one of this runner", helper_sha256="0" * 64)
        for fault, ready in (("another size", {"rectangle": [10, 1762, 111, 1862]}), ("empty", {"rectangle": [10, 1762, 10, 1762]}),
                             ("under the taskbar", {"rectangle": [10, 1800, 110, 1900]}), ("off the screen", {"rectangle": [-110, 1762, -10, 1862]})):
            with self.subTest(fault):
                rejects("another size or lies outside the work area", ready={**saved["ready"], **ready})
        display = saved["ready"]["display"]
        rejects("different refresh rates", ready={**saved["ready"], "display": {**display, "refresh_hz": 59}})
        rejects("on another display", launches=[*saved["launches"][:-1], {**last, "benchmark_window": [1080, 500, 2160, 1300]}])
        rejects("covered the redrawn rectangle", launches=[*saved["launches"][:-1], {**last, "benchmark_window": [0, 1000, 1080, 1800]}])
        rejects("incomplete redraw condition", ready={**saved["ready"], "display": {"refresh_hz": 60}})
        rejects("incomplete redraw record", launches=[*saved["launches"][:-1], {"log": last["log"]}])
        rejects("changed or incomplete redraw ticks", ticks[:-1], saved["stopped"]["sha256"])
        rejects("does not hold exactly the normal launches", ticks[:-last["ticks"]], launches=saved["launches"][:-1])
        rejects("not redrawn from before the first measured frame", ticks[:-last["ticks"]],
                launches=[*saved["launches"][:-1], {**last, "ticks": 0}])
        rejects("out of order or outside this launch", array("q", [*ticks[:-2], ticks[-1], ticks[-2]]))
        rejects("out of order or outside this launch", array("q", [*ticks[:-1], ticks[-1] + 2 * 10**9]))
        (root / "redraw.json").unlink()
        with self.assertRaisesRegex(ValueError, "missing redraw record"):
            replay(root)


if __name__ == "__main__":
    unittest.main()
