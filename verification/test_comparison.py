from hashlib import sha256
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
from zipfile import ZipFile

from compare.driver import reconstruct
from compare.evidence import Case, Launch, Measurement, distribution, read_launch, summarize
from compare.report import calibrate, grade
from compare.runner import verify_build


THROUGHPUT = """RUN\t3\tclean-build\ta9\tthroughput\t2\t2\t42
DEVICE\tDirect3D 12 Test GPU DXGI_FORMAT_R8G8B8A8_UNORM 1280x720\tsync-0-tearing\t2\t1\t1000000\t1\t60/1
SETUP\t100\t20\t35\t140\t1\t1071036
CASE\tsmall\t11447545346148435492:13672306412581278472:12706534349578957382:11512339679188433520\t0
FRAME\t1\t100\t20\t1\t0\t-1\t5\t15\t0\t1\t1\t145164\t14695981039346656037\t3\t2\t1\tfalse
CLOCK\t1010\t1020\t1040\t1110\t0\t0
API\t1011\t1019\t1021\t1039\t1041\t1109\t11512339679188433520
FRAME\t2\t200\t25\t2\t0\t-1\t4\t20\t0\t1\t1\t145164\t14695981039346656037\t4\t3\t1\tfalse
CLOCK\t1110\t1120\t1145\t1310\t0\t0
API\t1111\t1118\t1121\t1144\t1150\t1309\t11512339679188433520
END\t350\t40\t4\t4\t2\t1000\t1350\t1310\t1350
MEMORY\t200\t300
PASS
"""


class BenchmarkCommandTest(unittest.TestCase):
    def test_compare_accepts_both_revisions_and_an_output_operand(self):
        script = Path(__file__).with_name("benchmark.py")
        with TemporaryDirectory() as output:
            result = subprocess.run([sys.executable, "-B", script, "compare", "HEAD", "HEAD", output],
                                    text=True, capture_output=True, check=False)
        self.assertEqual(result.returncode, 2)
        self.assertIn("output directory already exists", result.stdout)


    def test_grid_expectations_trigger_renderer_comparison(self):
        script = Path(__file__).resolve().with_name("benchmark.py")
        with TemporaryDirectory() as directory:
            checkout = Path(directory)

            def git(*args):
                return subprocess.check_output(
                    ["git", "-C", checkout, "-c", "user.name=Test", "-c", "user.email=test@example.invalid", *args],
                    text=True,
                ).strip()

            git("init", "-q")
            fixture = checkout / "verification/large_mesh.py"
            fixture.parent.mkdir()
            for value in ("first", "changed"):
                fixture.write_text(value, encoding="utf-8")
                git("add", "verification/large_mesh.py")
                git("commit", "-qm", value)
            baseline = git("rev-parse", "HEAD^")
            for candidate, wanted_code, message in (
                (baseline, 0, "No renderer or benchmark input changed"),
                ("HEAD", 2, "at least 100 samples"),
            ):
                with self.subTest(candidate=candidate):
                    result = subprocess.run(
                        [sys.executable, "-B", script, "compare", baseline, candidate, checkout / candidate,
                         "--renderer-change", "--samples", "1"],
                        cwd=checkout, text=True, capture_output=True, check=False,
                    )
                    self.assertEqual(result.returncode, wanted_code)
                    self.assertIn(message, result.stdout)


class BenchmarkAdapterTest(unittest.TestCase):
    workspace = Path(__file__).resolve().parents[1]
    revision = "a" * 40
    identity = revision + "-" + "b" * 32
    quad = "verification/fixtures/benchmark.jai"
    grid = "verification/fixtures/large_mesh.jai"
    probe = "verification/compare/probe.jai"
    bundle = (
        quad, grid, probe,
        "verification/fixtures/benchmark_scene.jai", "verification/fixtures/large_mesh_scene.jai",
        "verification/fixtures/renderer_check.jai", "verification/fixtures/capture/module.jai",
        "verification/fixtures/compare_quad.jai", "verification/fixtures/compare_grid.jai",
        "verification/fixtures/compare_driver.jai",
        "modules/mrknlib/window.jai", "modules/mrknlib/vulkan/module.jai", "modules/mrknlib/d3d12/module.jai",
    )

    def contents(self):
        return {name: (self.workspace / name).read_text(encoding="utf-8") for name in self.bundle}

    def archive(self, path, contents):
        with ZipFile(path, "w") as archive:
            archive.comment = self.revision.encode()
            for name, source in contents.items():
                archive.writestr(name, source)

    def test_supported_driver_bundles_require_the_reviewed_smoke_profile(self):
        original = self.contents()
        named = {**original, self.grid: original[self.grid].replace(
            "mrknlib.draw_mesh(mesh, texture)", "mrknlib.draw_mesh(mesh = mesh, texture = texture)")}
        delayed = {**named, self.grid: named[self.grid].replace(
            "    ok, error = mrknlib.end_3d();", "    Win.Sleep(12);\n    ok, error = mrknlib.end_3d();")}
        legacy = {name: source for name, source in original.items()
                  if name != self.probe and "/compare_" not in name}
        with TemporaryDirectory() as directory:
            path = Path(directory) / "source.zip"
            for expected, contents in (("positional", original), ("legacy", legacy), ("named", named),
                                       ("delayed smoke control", delayed)):
                with self.subTest(adapter=expected):
                    self.archive(path, contents)
                    with ZipFile(path) as archive:
                        prepared = reconstruct(archive, self.workspace, self.revision, self.identity, smoke=True)
                        self.assertEqual(prepared.adapter, expected)
                        self.assertIn(b"legacy_main ::", prepared.drivers[self.quad])
                        if expected == "delayed smoke control":
                            with self.assertRaisesRegex(ValueError, "delayed driver is a smoke control"):
                                reconstruct(archive, self.workspace, self.revision, self.identity, smoke=False)
                        else:
                            self.assertEqual(reconstruct(archive, self.workspace, self.revision, self.identity,
                                                         smoke=False).adapter, expected)

    def test_source_archive_rejects_changed_dispatch_before_materializing(self):
        contents = self.contents()
        with TemporaryDirectory() as directory:
            path = Path(directory) / "source.zip"
            for change, before, after in (
                ("full view bypass", "if path == .CULLED {", "if path == .CULLED && visible != objects.count {"),
                ("prefiltered instances", "draw_mesh_instances_in_view(mesh, texture, objects)",
                 "draw_mesh_instances(mesh, texture, objects[0:visible])"),
            ):
                with self.subTest(change=change):
                    changed = contents[self.quad].replace(before, after)
                    self.assertNotEqual(changed, contents[self.quad])
                    self.archive(path, {**contents, self.quad: changed})
                    with ZipFile(path) as archive, self.assertRaisesRegex(ValueError, "unreviewed.*benchmark.jai"):
                        reconstruct(archive, self.workspace, self.revision, self.identity, smoke=True)

    def test_replay_rejects_a_staged_driver_or_probe_even_with_recomputed_hashes(self):
        with TemporaryDirectory() as directory:
            root = Path(directory)
            stage = root / "candidate/source"
            stage.mkdir(parents=True)
            archived = stage.parent / "source.zip"
            self.archive(archived, self.contents())
            with ZipFile(archived) as archive:
                prepared = reconstruct(archive, self.workspace, self.revision, self.identity, smoke=False)
            for name, contents in (prepared.patched | prepared.drivers).items():
                path = stage / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(contents)
            record = {
                "revision": self.revision,
                "identity": self.identity,
                "archive_sha256": sha256(archived.read_bytes()).hexdigest(),
                "sources": {"before": prepared.before,
                            "after": {name: sha256(contents).hexdigest() for name, contents in prepared.patched.items()}},
                "drivers": {name: sha256(contents).hexdigest() for name, contents in prepared.drivers.items()},
            }
            for name, old, new in (
                (self.quad, b"if path == .CULLED {", b"if path == .CULLED && visible != objects.count {"),
                (self.probe, b"if bench.trace_draws", b"if !bench.trace_draws"),
            ):
                with self.subTest(file=name):
                    file = stage / name
                    original = file.read_bytes()
                    changed = original.replace(old, new, 1)
                    self.assertNotEqual(changed, original)
                    file.write_bytes(changed)
                    updated_hash = sha256(changed).hexdigest()
                    record["sources"]["after"][name] = updated_hash
                    if name in record["drivers"]:
                        record["drivers"][name] = updated_hash
                    with self.assertRaisesRegex(ValueError, "staged source differs.*" + name):
                        verify_build(root, "candidate", self.revision, record, ["vulkan"])
                    file.write_bytes(original)


class BenchmarkEvidenceTest(unittest.TestCase):
    def parse(self, text, mode="throughput"):
        plan = {"warmup": 2, "samples": 2}
        receipt = {"pid": 42, "nonce": "a9"}
        build = {"identity": "clean-build"}
        launch = Launch("comparison", "d3d12", mode, 1, "baseline", "small")
        with TemporaryDirectory() as tmp:
            log = Path(tmp, launch.log)
            log.parent.mkdir(parents=True)
            log.write_text(text, encoding="utf-8")
            return read_launch(tmp, plan, launch, receipt, build, {})

    def test_distributions_keep_outliers(self):
        data = list(range(1, 100)) + [500]
        self.assertEqual(distribution(data),
                         {"median": 50.5, "p95": 95, "p99": 99, "min": 1, "max": 500, "spread": 499, "count": 100})

    def test_throughput_retains_distinct_frame_and_drain_values(self):
        case = self.parse(THROUGHPUT).cases["small"]
        self.assertEqual([row["frame"] for row in case.rows], [100, 200])
        self.assertEqual([row["acquire"] for row in case.rows], [-1, -1])
        self.assertEqual(case.total, 350)
        self.assertEqual(case.final_drain, 40)

    def test_serialized_elapsed_includes_time_between_present_and_wait(self):
        text = THROUGHPUT.replace("\tthroughput\t", "\tserialized\t")
        text = text.replace("\t15\t0\t1\t", "\t15\t10\t1\t")
        text = text.replace("\t20\t0\t1\t", "\t20\t20\t1\t")
        text = text.replace("\t3\t2\t1\tfalse", "\t3\t3\t3\tfalse")
        text = text.replace("\t4\t3\t1\tfalse", "\t4\t4\t4\tfalse")
        text = text.replace("1110\t0\t0", "1110\t1120\t1130")
        text = text.replace("1110\t1120\t1145\t1310\t0\t0", "1140\t1160\t1185\t1340\t1350\t1370")
        text = text.replace("1111\t1118\t1121\t1144\t1150\t1309", "1141\t1148\t1161\t1184\t1190\t1339")
        text = text.replace("350\t40\t4\t4\t2\t1000\t1350\t1310\t1350", "370\t0\t4\t4\t4\t1000\t1370\t0\t0")
        run = self.parse(text, "serialized")
        measured = summarize(run, "serialized", run.cases["small"])
        self.assertAlmostEqual(measured["completed_frame"]["median"], 0.175)
        self.assertAlmostEqual(measured["frame"]["median"], 0.150)
        self.assertAlmostEqual(measured["drain"]["median"], 0.015)

    def test_throughput_rejects_dropped_frame_and_drain(self):
        with self.assertRaisesRegex(ValueError, "expected FRAME"):
            self.parse("".join(line for line in THROUGHPUT.splitlines(keepends=True)
                               if not line.startswith("FRAME\t2")))
        with self.assertRaisesRegex(ValueError, "final completion wait"):
            self.parse(THROUGHPUT.replace("END\t350\t40\t4\t4\t2", "END\t310\t0\t4\t3\t1"))

    def test_throughput_requires_the_drain_inside_the_elapsed_interval(self):
        with self.assertRaisesRegex(ValueError, "measured block disagrees with clock boundaries"):
            self.parse(THROUGHPUT.replace("END\t350", "END\t310"))

    def test_rejects_a_reported_cpu_interval_shorter_than_its_clock_interval(self):
        with self.assertRaisesRegex(ValueError, "CPU submission or frame interval disagrees"):
            self.parse(THROUGHPUT.replace("FRAME\t1\t100\t20", "FRAME\t1\t100\t10"))

    def test_caller_cpu_clock_must_enclose_the_actual_3d_scope_only(self):
        for start, finish in ((1030, 1040), (1015, 1040), (1020, 1035), (1020, 1050)):
            with self.subTest(start=start, finish=finish):
                wrong = THROUGHPUT.replace("FRAME\t1\t100\t20", f"FRAME\t1\t100\t{finish - start}")
                wrong = wrong.replace("CLOCK\t1010\t1020\t1040", f"CLOCK\t1010\t{start}\t{finish}")
                with self.assertRaisesRegex(ValueError, "public API clock bounds"):
                    self.parse(wrong)

    def test_a_camera_change_only_in_a_rendered_frame_is_invalid(self):
        wrong = THROUGHPUT.replace("1109\t11512339679188433520", "1109\t1", 1)
        with self.assertRaisesRegex(ValueError, "changed active camera"):
            self.parse(wrong)

    def test_rejects_a_draw_with_fewer_indices(self):
        with self.assertRaisesRegex(ValueError, "wrong native indexed work"):
            self.parse(THROUGHPUT.replace("\t145164\t", "\t145161\t", 1))

    def test_rejects_absent_values_outside_dxgi_acquire(self):
        with self.assertRaisesRegex(ValueError, "invalid timing boundaries"):
            self.parse(THROUGHPUT.replace("\t20\t1\t0\t-1", "\t20\t-1\t0\t-1", 1))


class BenchmarkVerdictTest(unittest.TestCase):
    def verdict(self, candidates, calibration=(0,) * 5):
        runs = {}
        for block, side in (("calibration", "calibration"), ("comparison", "candidate"), ("repeat", "candidate")):
            deltas = calibration if block == "calibration" else candidates[block]
            for pair, delta in enumerate(deltas, 1):
                for arm, difference in (("baseline", 0), (side, delta)):
                    launch = Launch(block, "d3d12", "throughput", pair, arm, "small")
                    frame = {"cpu": 100 + difference, "frame": 1000 + difference, "acquire": -1,
                             "slot": 4, "blocked": 0, "submit": 10, "present": 40,
                             "drain": 0, "foreground": False}
                    case = Case("fixed", [frame] * 100, 101_000 + difference * 100, 1000)
                    runs[launch] = Measurement((), 1000, (), (), {"small": case})
        return grade(runs, calibrate(runs), allow_gain=True)

    def test_a_repeated_slowdown_is_a_regression(self):
        report = self.verdict({"comparison": [20] * 5, "repeat": [20] * 5})
        self.assertEqual(report["verdict"], "regression")

    def test_a_repeated_slowdown_beyond_an_unstable_band_is_a_regression(self):
        report = self.verdict({"comparison": [1000] * 5, "repeat": [1000] * 5}, calibration=(500, 500, 0, 0, 500))
        cpu = next(row for row in report["decisions"] if row["metric"] == "cpu.median")
        self.assertTrue(cpu["calibration_unstable"])
        self.assertEqual(cpu["result"], "regression")
        self.assertEqual(report["verdict"], "regression")

    def test_a_slowdown_in_one_block_is_inconclusive(self):
        report = self.verdict({"comparison": [20] * 5, "repeat": [0] * 5})
        self.assertEqual(report["verdict"], "inconclusive")

    def test_a_contradictory_outlier_blocks_a_gain(self):
        block = [-20, -20, -20, -20, 300]
        report = self.verdict({"comparison": block, "repeat": block})
        self.assertEqual(report["verdict"], "inconclusive")
        self.assertNotIn("improvement", {result["result"] for result in report["decisions"]})


if __name__ == "__main__":
    unittest.main()
