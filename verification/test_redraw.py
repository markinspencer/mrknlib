from array import array
from hashlib import sha256
import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from compare.evidence import Case, Launch, Measurement, launches
from compare.redraw import check_launch
from compare.runner import replay
import test_focused
from test_startup import save_builds, save_json


REFRESH = 20_000_000
STARTED = 10**12


class RedrawRuleTest(unittest.TestCase):
    launch = Launch("comparison", "vulkan", "normal", 1, "candidate", "distinct")
    window, corner = [140, 605, 940, 1237], [10, 1762, 110, 1862]

    def check(self, gaps, uncovered_start=0, uncovered_end=0, window=window, process=42):
        ticks = array("q", [STARTED + REFRESH])
        for gap in gaps:
            ticks.append(ticks[-1] + round(gap * REFRESH))
        rows = [{"started": ticks[0] + 5 - uncovered_start, "finished": ticks[0] + 10},
                {"started": ticks[0] + 10, "finished": ticks[-1] - 5 + uncovered_end}]
        measurement = Measurement(("Test GPU", "sync-1", "3", "1", "1000000000", "1", "50/1"), 10**9, (), (), {"scene": Case("", rows, 0, 0)})
        receipt = {"pid": 42, "started_ns": STARTED, "finished_ns": ticks[-1] + REFRESH}
        entry = {"log": self.launch.log, "process": process, "ticks": len(ticks), "benchmark_window": window}
        check_launch({"rectangle": self.corner, "display": {"refresh_hz": 50}}, entry, ticks, self.launch, receipt, measurement)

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
            ("another process", steady, {"process": 43}, "followed another launch"),
        ):
            with self.subTest(name), self.assertRaisesRegex(ValueError, message):
                self.check(gaps, **changes)


class SavedRedrawTest(unittest.TestCase):
    def test_a_run_needs_its_own_complete_redraw_record(self):
        run = test_focused.SavedRunTest()
        run.root = root = Path(self.enterContext(TemporaryDirectory())).resolve()
        plan = test_focused.smoke(test_focused.CALLERS)
        run.save_run(plan, save_builds(root, plan), launches(plan))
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
