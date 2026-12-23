import unittest

from compare.evidence import Case, Launch, Measurement
from compare.report import contrast_limits, distinct_report


class DistinctReportTest(unittest.TestCase):
    def test_contrast_uses_the_matching_launch_and_independent_control_pairs(self):
        runs = {}
        for block, other, differences in (
            ("calibration", "calibration", (2, -1, 8, 4, 20)),
            ("comparison", "candidate", (7, 8, 9, 10, 11)),
            ("repeat", "candidate", (3, 4, 5, 6, 7)),
        ):
            for pair, difference in enumerate(differences, 1):
                for side, reused, delta in (("baseline", pair * 100, 0), (other, 10000 + pair * 100, difference)):
                    launch = Launch(block, "d3d12", "throughput", pair, side, "distinct")
                    cases = {}
                    for name, cpu in (
                        ("distinct-1-forward", reused), ("distinct-100-forward", reused + delta),
                        ("distinct-1000-forward", reused + 31), ("distinct-1-reverse", reused + 123),
                        ("distinct-100-reverse", reused + 146), ("distinct-1000-reverse", reused + 160),
                    ):
                        frame = {"cpu": cpu, "mesh_validation": 2, "recording": 5, "frame": 20000, "acquire": -1,
                                 "slot": 4, "blocked": 0, "submit": 10, "present": 40, "drain": 0}
                        cases[name] = Case("fixed", [frame], 20500, 500)
                    runs[launch] = Measurement((), 1000, (), (), cases)
        report = distinct_report(runs, contrast_limits(runs))
        forward, reverse = (next(result for result in report["contrasts"]
                                 if (result["direction"], result["handles"], result["metric"]) == (direction, 100, "cpu.median"))
                            for direction in ("forward", "reverse"))
        self.assertEqual(forward["noise"], {"p80_ms": 8, "max_ms": 20})
        self.assertEqual(forward["deltas_ms"]["comparison/candidate"]["deltas_by_pair_ms"],
                         {"1": 7, "2": 8, "3": 9, "4": 10, "5": 11})
        repeat = forward["deltas_ms"]["repeat/candidate"]
        self.assertEqual((repeat["min"], repeat["median"], repeat["max"]), (3, 5, 7))
        self.assertEqual(reverse["deltas_ms"]["comparison/candidate"]["median"], 23)
