from array import array
from functools import cache
from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path, PureWindowsPath
import re
import shutil
import struct
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
from zipfile import ZipFile

from compare.driver import reconstruct
from compare.instrument import FRAME_OWNER_SIGNATURES, FRAME_SOURCE, digest
from compare.evidence import (Case, Launch, Measurement, distribution, launches, pinned_metrics, read_launch, summarize,
                              workloads)
from compare.metadata import build_artifacts, build_commands, build_side, launch_command, validate_build_metadata
from compare.report import calibrate, confirmation_report, contrast_limits, grade
from compare.runner import (archive_shader_manifests, checked_launch, confirmation_plan, prepared_sources, read_builds,
                            replay, validate_host, validate_plan, verify_build, written_report)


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


WORKSPACE = Path(__file__).resolve().parents[1]
BUILDER = "tools/build-shaders.ps1"
ORDINARY_STAGES = (
    "rectangle.vert", "rectangle.frag", "sprite.vert", "sprite.frag", "triangle.vert", "triangle.frag",
    "mesh.vert", "instances.vert", "mesh.frag", "rectangle.effect.frag", "sprite.effect.frag",
)
LIT_STAGES = ("lit_mesh.vert", "lit_mesh.frag")
FILTERED_STAGES = ("mesh.filtered.frag",)
LIT_FILTERED_STAGES = (*FILTERED_STAGES, "lit_mesh.filtered.frag")
COLORED_STAGES = ("colored_mesh.vert", "colored_instances.vert", "colored_mesh.frag", "colored_mesh.filtered.frag")


OWNER_RELEASE = "da7f3580a7845a3ec272eab1534f3bdbcb2cd65f"
LIT_MESH_RELEASE = "4cf4e7fbc1a572a5b3a7765800b8624676728253"


@cache
def released_sources(revision=OWNER_RELEASE):
    archived = subprocess.check_output(["git", "-c", "core.autocrlf=false", "archive", "--format=zip", revision,
                                        "modules/mrknlib", "verification/fixtures", "verification/compare"], cwd=WORKSPACE)
    with ZipFile(BytesIO(archived)) as archive:
        return {name: archive.read(name).decode() for name in archive.namelist()
                if name.endswith(".jai") and "/legacy/" not in name}


def spirv_files(stages, *manifests):
    return {*(f"build/shaders/{stage}.spv" for stage in stages), *(f"build/shaders/{name}.sha256" for name in manifests)}


def dxil_files(stages, *manifests):
    return {*(f"build/dxil/{stage}.dxil" for stage in stages), *(f"build/dxil/{name}.sha256" for name in manifests)}


FILTERED_SPIRV = spirv_files(ORDINARY_STAGES + LIT_STAGES + LIT_FILTERED_STAGES, "defaults", "effects", "lighting", "filtering")
FILTERED_DXIL = dxil_files(ORDINARY_STAGES + LIT_STAGES + LIT_FILTERED_STAGES, "defaults", "effects", "lighting", "filtering")
COMPLETE_SHADERS = {
    "vulkan": spirv_files(ORDINARY_STAGES + FILTERED_STAGES + COLORED_STAGES, "defaults", "effects", "filtering", "vertex-colors"),
    "d3d12": dxil_files(ORDINARY_STAGES + FILTERED_STAGES + COLORED_STAGES, "defaults", "effects", "filtering", "vertex-colors"),
}
ORDINARY_DXIL = dxil_files(ORDINARY_STAGES, "defaults", "effects")


REFRESH_NS = 10**9 // 60
ORDINARY_CASES = {
    *(f"quad-{count}-{view}-{path}" for count in (100, 1000, 10000) for view in ("full", "sparse")
      for path in ("reference", "instanced", "culled")),
    *(f"quad-{count}-full-{path}" for count in (1023, 1024, 1025) for path in ("instanced", "culled")),
    "small", "large", "upload",
}
DISTINCT_CASES = {f"distinct-{count}-{direction}" for count in (1, 100, 1000) for direction in ("forward", "reverse")}
PINNED_FILE = Path(__file__).resolve().with_name("compare") / "m12-metrics.tsv"
M12_PLAN = {"schema": 4, "run_id": "c" * 32, "baseline": "a" * 40, "candidate": "b" * 40,
            "backends": ["vulkan", "d3d12"], "smoke": False, "pairs": 10, "warmup": 15, "samples": 100,
            "full_reason": "Release check",
            "metrics_sha256": "e14c8e339ea50fbbaeee92ff84d5fb1d5a501a3ae4634091ef4b8d4b4d911c1d"}


def build_files(backend, shaders, drivers=("quad", "grid")):
    return {"build/SDL3.dll", *(f"build/{driver}-{backend}.exe" for driver in drivers), *shaders}


def complete_files(*drivers):
    return {backend: build_files(backend, shaders, drivers) for backend, shaders in COMPLETE_SHADERS.items()}


def current_sources():
    names = (*BenchmarkAdapterTest.bundle, BUILDER, "shaders/tint.hlsl",
             "verification/fixtures/compare_distinct.jai", "verification/compare/distinct_probe.jai",
             *(path.relative_to(WORKSPACE).as_posix() for path in (WORKSPACE / "modules/mrknlib").rglob("*.jai")))
    return {name: (WORKSPACE / name).read_text(encoding="utf-8") for name in sorted(names)}


def save_sources(root, side, plan, identity, sources):
    stage = root / side / "source"
    stage.mkdir(parents=True)
    archived = stage.parent / "source.zip"
    with ZipFile(archived, "w") as archive:
        archive.comment = plan[side].encode()
        for name, source in sources.items():
            archive.writestr(name, source)
    with ZipFile(archived) as archive:
        prepared = prepared_sources(archive, plan, side, identity)
        archive.extractall(stage)
    for name, contents in (prepared.patched | prepared.drivers).items():
        path = stage / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(contents)
    return stage, prepared


def save_build(root, side, plan, identity, sources, artifacts):
    stage, prepared = save_sources(root, side, plan, identity, sources)
    for name in set().union(*artifacts.values()):
        path = stage / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(f"built {name}".encode())
    commands = build_commands(plan["backends"], plan["schema"], plan.get("profile", "common"))
    for name in commands:
        (root / side / name).write_text(f"log {name}", encoding="utf-8")
    record = {
        "identity": identity, "revision": plan[side], "commands": commands,
        "archive_sha256": digest(root / side / "source.zip"), "driver_origin": prepared.origin,
        "sources": {"before": prepared.before, "after": {name: digest(stage / name) for name in prepared.patched}},
        "drivers": {name: digest(stage / name) for name in prepared.drivers},
        "build_logs": {name: digest(root / side / name) for name in commands},
        "artifacts": {backend: {name: digest(stage / name) for name in names} for backend, names in artifacts.items()},
        **({"placement": plan["placement"][side]} if "placement" in plan else {}),
    }
    (root / side / "build.json").write_text(json.dumps(record), encoding="utf-8")
    return stage, record


def save_redraw(root, plan):
    receipts = map(json.loads, (root / "launches.jsonl").read_text(encoding="utf-8").splitlines())
    ticks, entries = array("q"), []
    for receipt in (receipt for receipt in receipts if "/normal/" in receipt["log"]):
        drawn_at = range(receipt["started_ns"] + 1, receipt["finished_ns"], REFRESH_NS)
        ticks.extend(drawn_at)
        entries.append({"log": receipt["log"], "process": receipt["pid"], "ticks": len(drawn_at), "benchmark_window": [0, 500, 1080, 1300]})
    (root / "redraw.ticks").write_bytes(ticks.tobytes())
    helper = (Path(__file__).parent / "compare/redraw_window.py").read_text(encoding="utf-8")
    ready = {"rectangle": [10, 1762, 110, 1862], "colors": [0x202020, 0x222222], "display": {
        "name": "Test display", "area": [0, 0, 1080, 1920], "work_area": [0, 0, 1080, 1872], "width": 1080, "height": 1920,
        "refresh_hz": 60, "orientation": 1, "bits_per_pixel": 32}}
    (root / "redraw.json").write_text(json.dumps({
        "run_id": plan["run_id"], "helper_sha256": sha256(helper.encode()).hexdigest(), "python": "3.12", "ready": ready, "launches": entries,
        "stopped": {"ticks": len(ticks), "sha256": sha256(ticks.tobytes()).hexdigest()}, "exit": 0, "error": None}), encoding="utf-8")


class BenchmarkCommandTest(unittest.TestCase):
    no_queue = {"workloads": [], "left_out": [
        "vulkan/shapes", "vulkan/text", "vulkan/sprites", "vulkan/sun-1000", "vulkan/sun-10000", "vulkan/sun-copies-10000",
        "d3d12/shapes", "d3d12/text", "d3d12/sprites", "d3d12/sun-1000", "d3d12/sun-10000", "d3d12/sun-copies-10000",
    ]}

    script = Path(__file__).resolve().with_name("benchmark.py")

    def setUp(self):
        self.checkout = Path(self.enterContext(TemporaryDirectory()))
        self.output = self.checkout / "result"
        self.git("init", "-q")
        self.git("commit", "--allow-empty", "-qm", "base")
        self.baseline = self.git("rev-parse", "HEAD")

    def git(self, *args):
        return subprocess.check_output(
            ["git", "-c", "user.name=Test", "-c", "user.email=test@example.invalid", *args],
            cwd=self.checkout, text=True,
        ).strip()

    def commit(self, *paths):
        for name in paths:
            fixture = self.checkout / name
            fixture.parent.mkdir(parents=True, exist_ok=True)
            fixture.write_text(f"Update {name}", encoding="utf-8")
        self.git("add", "--", *paths)
        self.git("commit", "-qm", "change")
        return self.git("rev-parse", "HEAD")

    def compare(self, *flags, baseline=None, candidate="HEAD"):
        return subprocess.run(
            [sys.executable, "-B", self.script, "compare", baseline or self.baseline, candidate, self.output, *flags],
            cwd=self.checkout, text=True, capture_output=True,
        )

    def assert_not_confirmed(self, reason, *flags):
        result = subprocess.run(
            [sys.executable, "-B", self.script, "compare", "--confirm", self.output, "--backend", "d3d12",
             "--mode", "normal", "--full-reason", "Repeat the uncertain blocks", *flags],
            cwd=self.checkout, text=True, capture_output=True)
        self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
        self.assertIn(reason, result.stdout)

    def preview(self, *flags, baseline=None):
        result = self.compare("--dry-run", *flags, baseline=baseline)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertFalse(self.output.exists())
        return json.loads(result.stdout)

    def test_compare_accepts_both_revisions_and_an_output_operand(self):
        self.output.mkdir()
        for flags in (("--smoke",), ("--smoke", "--dry-run")):
            with self.subTest(flags=flags):
                result = self.compare(*flags)
                self.assertEqual(result.returncode, 2)
                self.assertIn("output directory already exists", result.stdout)

    def test_automatic_skip_writes_only_a_skip_report_and_preview_writes_nothing(self):
        docs = self.commit(
            "README.md", "shaders/README.md", "verification/compare/README.md", "modules/mrknlib/events.md",
        )
        events = self.commit("modules/mrknlib/input.jai", "modules/mrknlib/sdl_events/module.jai")
        audio = self.commit("modules/mrknlib/audio.jai", "modules/mrknlib/wave/module.jai")
        for baseline in (self.baseline, docs, events, audio):
            with self.subTest(baseline=baseline):
                preview = self.preview("--renderer-change", baseline=baseline)
                self.assertEqual(preview["decision"], "skip")
                self.assertEqual((preview["baseline"], preview["candidate"]), (baseline, audio))
                self.assertIn("No renderer or benchmark input changed", preview["reason"])
        result = self.compare("--renderer-change")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        report = json.loads((self.output / "report.json").read_text(encoding="utf-8"))
        self.assertEqual(report["verdict"], "skipped")
        self.assertEqual(report["reason"], preview["reason"])
        self.assertEqual(report["plan"]["schema"], 5)
        self.assertEqual({path.name for path in self.output.iterdir()}, {"report.json", "report.md"})

    def test_the_current_revision_runs_every_queue_row_on_both_renderers(self):
        result = subprocess.check_output(
            [sys.executable, "-B", self.script, "compare", "HEAD", "HEAD", self.output, "--smoke", "--dry-run"],
            cwd=WORKSPACE, text=True)
        self.assertEqual(json.loads(result)["left_out"], [])

    def test_v060_keeps_the_sun_rows_only_on_vulkan(self):
        result = subprocess.check_output(
            [sys.executable, "-B", self.script, "compare", LIT_MESH_RELEASE, "HEAD", self.output, "--renderer-change", "--dry-run"],
            cwd=WORKSPACE, text=True)
        preview = json.loads(result)
        self.assertEqual(preview["left_out"], ["d3d12/sun-1000", "d3d12/sun-10000", "d3d12/sun-copies-10000"])
        self.assertEqual(preview["workloads"], [
            "vulkan/shapes", "vulkan/text", "vulkan/sprites", "vulkan/sun-1000", "vulkan/sun-10000", "vulkan/sun-copies-10000",
            "d3d12/shapes", "d3d12/text", "d3d12/sprites",
        ])

        report = written_report({"plan": {**preview, "smoke": True}, "left_out": preview["left_out"],
                                 "verdict": "pass", "decisions": [], "missing_intervals": {}})
        for row in preview["left_out"]:
            self.assertIn(f"Left out {row}. At least one revision lacks support for mesh draws with a custom shader "
                          "on this renderer.", report)

    def test_automatic_smoke_checks_benchmark_renderer_build_and_mixed_edits(self):
        baseline = self.baseline
        for paths in (
            ("verification/large_mesh.py",),
            ("verification/lighting.py",),
            ("verification/filtering.py",),
            ("assets/fonts/6x13.bdf",),
            ("verification/fixtures/lighting/module.jai",),
            ("verification/fixtures/lighting_scene.jai",),
            ("verification/fixtures/mesh_shared.jai",),
            ("verification/fixtures/sunlight.jai",),
            ("verification/fixtures/compare_distinct.jai",),
            ("verification/fixtures/compare_queue.jai",),
            ("verification/fixtures/compare_sun.jai",),
            ("assets/shaders/sun.vs",),
            ("assets/shaders/sun.fs",),
            ("modules/mrknlib/new/nested/module.jai",),
            ("modules/mrknlib/window.jai",),
            ("modules/mrknlib/platform/module.jai",),
            ("modules/mrknlib/d3d12/mesh.hlsli",),
            ("modules/mrknlib/vulkan/.config",),
            ("shaders/instances.vert.hlsl",),
            ("tools/build-shaders.ps1",),
            ("tools/build-project.ps1",),
            ("README.md", "modules/mrknlib/sdl_events/module.jai", "modules/mrknlib/frame.jai"),
        ):
            with self.subTest(paths=paths):
                candidate = self.commit(*paths)
                self.assertEqual(self.preview("--renderer-change", baseline=baseline), {
                    "decision": "smoke", "reason": "Renderer or benchmark input changed.",
                    "baseline": baseline, "candidate": candidate, "backends": ["vulkan", "d3d12"],
                    "pairs": 5, "warmup": 2, "samples": 3, **self.no_queue,
                })
            baseline = candidate

    def test_shared_window_and_platform_changes_with_event_edits_select_smoke(self):
        self.commit(
            "modules/mrknlib/input.jai", "modules/mrknlib/sdl_events/module.jai",
            "modules/mrknlib/window.jai", "modules/mrknlib/platform/module.jai",
        )
        self.assertEqual(self.preview("--renderer-change")["decision"], "smoke")

    def test_removing_a_benchmark_input_selects_smoke(self):
        path = "verification/fixtures/benchmark_scene.jai"
        baseline = self.commit(path)
        self.git("rm", "--", path)
        self.git("commit", "-qm", "remove benchmark scene")
        self.assertEqual(self.preview("--renderer-change", baseline=baseline)["decision"], "smoke")

    def test_renaming_relevant_code_into_an_excluded_path_selects_smoke(self):
        baseline = self.commit("modules/mrknlib/frame.jai")
        self.git("mv", "modules/mrknlib/frame.jai", "modules/mrknlib/input.jai")
        self.git("commit", "-qm", "rename")
        self.assertEqual(self.preview("--renderer-change", baseline=baseline)["decision"], "smoke")

    def test_explicit_smoke_controls_with_and_without_the_path_gate(self):
        baseline = self.commit("modules/mrknlib/frame.jai")
        options = ("--smoke", "--backend", "d3d12", "--pairs", "6", "--samples", "4", "--warmup", "3")
        self.assertEqual(self.preview("--renderer-change", *options, baseline=baseline)["decision"], "skip")
        for flags in (options, ("--renderer-change", *options)):
            with self.subTest(flags=flags):
                preview = self.preview(*flags)
                self.assertEqual(preview["decision"], "smoke")
                self.assertEqual(preview["backends"], ["d3d12"])
                self.assertEqual((preview["pairs"], preview["warmup"], preview["samples"]), (6, 3, 4))

    def test_full_comparison_uses_explicit_reason_even_for_excluded_or_identical_revisions(self):
        candidate = self.commit("README.md")
        reason = "Measure same-revision control variance for the release review."
        for baseline in (self.baseline, candidate):
            with self.subTest(baseline=baseline):
                self.assertEqual(self.preview("--full-reason", reason, baseline=baseline), {
                    "decision": "full", "reason": reason, "baseline": baseline, "candidate": candidate,
                    "backends": ["vulkan", "d3d12"], "pairs": 5, "warmup": 15, "samples": 100, **self.no_queue,
                })

    def test_ten_pair_full_runs_use_the_m12_profile_and_identical_revisions_qualify_the_method(self):
        candidate = self.commit("modules/mrknlib/frame.jai")
        reason = "Compare the storage reference."
        for baseline, profile in ((self.baseline, "M12 comparison"), (candidate, "M12 qualification")):
            with self.subTest(profile=profile):
                self.assertEqual(self.preview("--full-reason", reason, "--pairs", "10", baseline=baseline), {
                    "decision": "full", "reason": reason, "baseline": baseline, "candidate": candidate,
                    "backends": ["vulkan", "d3d12"], "pairs": 10, "warmup": 15, "samples": 100, "profile": profile,
                    **self.no_queue,
                })

    def test_a_startup_run_states_its_approved_and_proposed_limits_before_it_starts(self):
        lit_mesh_shader = "shaders/lit_mesh.vert.hlsl"
        baseline = self.commit(lit_mesh_shader)
        candidate = self.commit("modules/mrknlib/frame.jai")
        startup = "--profile", "startup"
        workloads = ["burst-unlit", "burst-lit", "small-unlit", "small-lit", "large-unlit", "large-lit"]
        common = {"baseline": baseline, "candidate": candidate, "profile": "startup", "pairs": 20, "warmup": 1,
                  "samples": 16, "limits": {"burst": 1.0}, "outside_load": {"cores": 2.0, "launches": 10}}
        full = (*startup, "--full-reason", "Check startup", "--proposed-limit", "small=0.5", "--proposed-limit", "large=16.7")
        control = *startup, "--smoke", "--control", "mapped-mesh", "--backend", "d3d12"
        full_plan = {
            **common, "decision": "full", "reason": "Check startup", "full_reason": "Check startup", "smoke": False,
            "backends": ["vulkan", "d3d12"], "workloads": workloads, "proposed_limits": {"small": 0.5, "large": 16.7}}
        control_plan = {
            **common, "decision": "control", "reason": "Check that the mapped-mesh control is found.", "smoke": True,
            "control": "mapped-mesh", "backends": ["d3d12"], "workloads": workloads[:2], "proposed_limits": {}}
        self.assertEqual(self.preview(*full, baseline=baseline), full_plan)
        self.assertEqual(self.preview(*control, baseline=baseline), control_plan)

        self.git("rm", "--", lit_mesh_shader)
        self.git("commit", "-qm", "remove the calls for lit meshes")
        without_calls = {"candidate": self.git("rev-parse", "HEAD")}
        self.assertEqual(self.preview(*full, baseline=baseline),
                         {**full_plan, **without_calls, "workloads": ["burst-unlit", "small-unlit", "large-unlit"]})
        self.assertEqual(self.preview(*control, baseline=baseline),
                         {**control_plan, **without_calls, "workloads": ["burst-unlit"]})

    def test_invalid_startup_options_fail_before_preview_or_execution(self):
        limits = "--proposed-limit", "small=0.5", "--proposed-limit", "large=16.7"
        full = "--profile", "startup", "--full-reason", "Check startup"
        for flags, message in (
            (("--smoke", "--proposed-limit", "small=0.5"), "need --profile startup"),
            (("--smoke", "--control", "late-mesh"), "need --profile startup"),
            ((*full, *limits, "--approved-limit", "burst=2"), "unrecognized arguments: --approved-limit"),
            ((*full, *limits, "--proposed-limit", "burst=2"), "the burst limit is approved and cannot be proposed again"),
            ((*full, *limits, "--proposed-limit", "small=2"), "more than one limit for small"),
            ((*full, *limits[:2]), "exactly one limit for each of burst, large, small"),
            ((*full, *limits[:2], "--proposed-limit", "large=nan"), "exactly one limit for each of burst, large, small"),
            ((*full, *limits, "--pairs", "19"), "exactly 20 pairs"),
            ((*full, *limits, "--backend", "vulkan"), "needs both backends"),
            ((*full, "--control", "late-mesh"), "needs --smoke"),
            (("--profile", "startup", "--smoke", "--control", "late-mesh", "--backend", "vulkan", *limits[:2]),
             "exactly one limit for each of burst. Only"),
            (("--profile", "startup", "--smoke", *limits), "Only a control uses --smoke"),
            (("--profile", "startup", "--renderer-change", *limits), "no automatic selection"),
        ):
            with self.subTest(flags=flags):
                result = self.compare(*flags)
                self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                self.assertIn(message, result.stdout + result.stderr)
                self.assertFalse(self.output.exists())

    def test_only_one_confirmation_per_backend_and_mode_can_start(self):
        (self.output / "confirmations/d3d12-normal").mkdir(parents=True)
        for extra in ((), ("--dry-run",)):
            self.assert_not_confirmed("d3d12 normal already has its one confirmation", *extra)

    def test_a_same_revision_run_is_refused_as_not_comparing_two_revisions(self):
        self.output.mkdir()
        plan = {**M12_PLAN, "candidate": M12_PLAN["baseline"]}
        (self.output / "plan.json").write_text(json.dumps(plan), encoding="utf-8")
        self.assert_not_confirmed("needs the original complete M12 comparison of two revisions", "--dry-run")

    def test_invalid_launch_options_fail_before_preview_or_execution(self):
        self.commit("modules/mrknlib/frame.jai")
        for flags, message in (
            ((), "full comparisons now require --full-reason TEXT"),
            (("--full-reason", "  "), "--full-reason needs a meaningful reason"),
            (("--full-reason", "..."), "--full-reason needs a meaningful reason"),
            (("--full-reason", " <reason> "), "--full-reason needs a meaningful reason"),
            (("--full-reason", "Reason\nsecond line"), "--full-reason needs a meaningful reason on one line"),
            (("--smoke", "--full-reason", "Release check"), "not allowed with argument"),
            (("--renderer-change", "--full-reason", "Release check"), "cannot combine"),
            (("--full-reason", "Release check", "--samples", "99"), "at least 100 samples"),
            (("--full-reason", "Release check", "--warmup", "14"), "at least 15 warmups"),
            (("--full-reason", "Release check", "--backend", "vulkan"), "needs both backends"),
            (("--full-reason", "Release check", "--pairs", "10", "--backend", "vulkan"), "needs both backends"),
            (("--full-reason", "Release check", "--pairs", "10", "--samples", "101"), "exactly 10 pairs"),
            (("--full-reason", "Release check", "--pairs", "10", "--warmup", "16"), "exactly 10 pairs"),
            (("--full-reason", "Release check", "--pairs", "10", "--mode", "normal"), "--mode needs --confirm"),
            (("--full-reason", "Release check", "--confirm", "earlier"), "--confirm RUN takes"),
            (("--smoke", "--samples", "0"), "out-of-range plan samples"),
            (("--renderer-change", "--pairs", "6"), "automatic smoke is limited"),
            (("--renderer-change", "--samples", "100", "--warmup", "15"), "automatic smoke is limited"),
            (("--smoke", "--samples", "100", "--warmup", "15"), "full sample settings require --full-reason"),
            (("--smoke", "--samples", "2000"), "full sample settings require --full-reason"),
            (("--smoke", "--warmup", "1000"), "full sample settings require --full-reason"),
            (("--smoke", "--pairs", "20", "--samples", "25"), "full sample settings require --full-reason"),
            (("--renderer-change", "--smoke", "--samples", "100", "--warmup", "15"),
             "full sample settings require --full-reason"),
        ):
            with self.subTest(flags=flags):
                for preview in ((), ("--dry-run",)):
                    result = self.compare(*preview, *flags)
                    self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                    self.assertIn(message, result.stdout + result.stderr)
                    self.assertFalse(self.output.exists())


class BenchmarkAdapterTest(unittest.TestCase):
    workspace = Path(__file__).resolve().parents[1]
    revision = "a" * 40
    identity = revision + "-" + "b" * 32
    quad = "verification/fixtures/benchmark.jai"
    grid = "verification/fixtures/large_mesh.jai"
    shared = "verification/fixtures/mesh_shared.jai"
    probe = "verification/compare/probe.jai"
    bundle = (
        quad, grid, shared, probe,
        "verification/fixtures/benchmark_scene.jai", "verification/fixtures/large_mesh_scene.jai",
        "verification/fixtures/renderer_check.jai", "verification/fixtures/capture/module.jai",
        "verification/fixtures/compare_quad.jai", "verification/fixtures/compare_grid.jai",
        "verification/fixtures/compare_driver.jai",
    )

    def contents(self, profile="current"):
        if profile == "current":
            module_files = sorted((self.workspace / "modules/mrknlib").rglob("*.jai"))
            names = (*self.bundle, *(file.relative_to(self.workspace).as_posix() for file in module_files))
            return {name: (self.workspace / name).read_text(encoding="utf-8") for name in names}
        release = released_sources(LIT_MESH_RELEASE) if profile == "lit mesh calls" else released_sources()
        contents = {name: source for name, source in release.items()
                    if name in self.bundle or name.startswith("modules/")}
        if profile in ("released", "lit mesh calls"):
            return contents
        for previous, current in FRAME_OWNER_SIGNATURES.items():
            contents[FRAME_SOURCE] = contents[FRAME_SOURCE].replace(current, previous)
        if profile == "legacy":
            for source in (self.workspace / "verification/compare/legacy").glob("*.jai"):
                name = "verification/fixtures/" + source.name
                if name in contents:
                    contents[name] = source.read_text(encoding="utf-8")
        else:
            for name, owner in ((self.quad, "owner"), (self.grid, "frame")):
                contents[name] = self.with_boolean_begin(contents[name], owner)
        return contents

    @staticmethod
    def with_boolean_begin(source, owner):
        return (source.replace(f"{owner}, error := mrknlib.begin_frame", "ok, error := mrknlib.begin_frame")
                .replace(f"{owner}.status == .READY", "ok")
                .replace(f"{owner}.status != .READY", "!ok")
                .replace("    ok: bool;\n", "")
                .replace(f"mrknlib.end_frame({owner})", "mrknlib.end_frame()"))

    def archive(self, path, contents):
        with ZipFile(path, "w") as archive:
            archive.comment = self.revision.encode()
            for name, source in contents.items():
                archive.writestr(name, source)

    def test_supported_driver_bundles_require_the_reviewed_smoke_profile(self):
        original = self.contents("legacy")
        named = {**original, self.grid: original[self.grid].replace(
            "mrknlib.draw_mesh(mesh, texture)", "mrknlib.draw_mesh(mesh = mesh, texture = texture)")}
        delayed = {**named, self.grid: named[self.grid].replace(
            "    ok, error = mrknlib.end_3d();", "    Win.Sleep(12);\n    ok, error = mrknlib.end_3d();")}
        legacy = {name: source for name, source in original.items()
                  if name != self.probe and "/compare_" not in name}
        with TemporaryDirectory() as directory:
            path = Path(directory) / "source.zip"
            for expected, contents in (("positional", original), ("legacy", legacy), ("named", named),
                                       ("delayed smoke control", delayed), ("typed renderer", self.contents("typed")),
                                       ("frame owner", self.contents("released")),
                                       ("raylib calls", self.contents("lit mesh calls")),
                                       ("light by shader", self.contents())):
                with self.subTest(adapter=expected):
                    self.archive(path, contents)
                    with ZipFile(path) as archive:
                        prepared = reconstruct(archive, self.workspace, self.revision, self.identity, smoke=True)
                        self.assertEqual(prepared.adapter, expected)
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
                ("full view bypass", "cull = path == .CULLED", "cull = path == .CULLED && visible != objects.transforms.count"),
                ("prefiltered instances", "objects.transforms, objects.tints, cull = path == .CULLED",
                 "objects.transforms[0:visible], objects.tints[0:visible], cull = false"),
            ):
                with self.subTest(change=change):
                    changed = contents[self.quad].replace(before, after)
                    self.assertNotEqual(changed, contents[self.quad])
                    self.archive(path, {**contents, self.quad: changed})
                    with ZipFile(path) as archive, self.assertRaisesRegex(ValueError, "unreviewed.*benchmark.jai"):
                        reconstruct(archive, self.workspace, self.revision, self.identity, smoke=True)
            repeated = contents[self.shared].replace("set_texture_wrap(texture, .CLAMP)", "set_texture_wrap(texture, .REPEAT)")
            self.assertNotEqual(repeated, contents[self.shared])
            missing = {name: source for name, source in contents.items() if name != self.shared}
            for change, changed in (("repeated texture", {**contents, self.shared: repeated}), ("no shared meshes", missing)):
                with self.subTest(change=change):
                    self.archive(path, changed)
                    with ZipFile(path) as archive, self.assertRaisesRegex(ValueError, "unreviewed.*files: mesh_shared.jai"):
                        reconstruct(archive, self.workspace, self.revision, self.identity, smoke=True)

    def test_staged_driver_and_probe_must_match_reviewed_sources(self):
        with TemporaryDirectory() as directory:
            plan = {"candidate": self.revision, "smoke": False, "schema": 1}
            stage, prepared = save_sources(Path(directory), "candidate", plan, self.identity, self.contents())
            for name, mutate in (
                (self.quad, lambda source: source.replace(
                    b"cull = path == .CULLED", b"cull = path == .CULLED && visible != objects.transforms.count", 1)),
                (self.probe, lambda source: source.replace(b"if bench.trace_draws", b"if !bench.trace_draws", 1)),
                ("modules/mrknlib/render_state/module.jai", lambda source: source + b"\n"),
            ):
                with self.subTest(file=name):
                    prepared.verify(stage)
                    file = stage / name
                    original = file.read_bytes()
                    changed = mutate(original)
                    self.assertNotEqual(changed, original)
                    try:
                        file.write_bytes(changed)
                        with self.assertRaisesRegex(ValueError, "staged source differs.*" + name):
                            prepared.verify(stage)
                    finally:
                        file.write_bytes(original)
            prepared.verify(stage)

    def test_saved_build_must_match_the_profile_and_mesh_placement_of_its_plan(self):
        plan = {"candidate": self.revision, "backends": [*COMPLETE_SHADERS], "smoke": False, "schema": 4, "profile": "focused",
                "placement": {"baseline": "host", "candidate": "device"}}
        with TemporaryDirectory() as directory:
            root = Path(directory)
            _, record = save_build(root, "candidate", plan, self.identity, current_sources(), complete_files("focused"))
            verify_build(root, "candidate", plan, record)
            for fault, change in (("host placement", {"placement": {"candidate": "host"}}), ("common profile", {"profile": "common"})):
                with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, "staged source differs"):
                    verify_build(root, "candidate", {**plan, **change}, record)
            del record["artifacts"]["vulkan"]["build/focused-vulkan.exe"]
            with self.assertRaisesRegex(ValueError, "missing build artifacts: build/focused-vulkan.exe"):
                verify_build(root, "candidate", plan, record)

    def test_saved_build_rejects_missing_or_altered_filtering_files(self):
        plan = {"candidate": self.revision, "backends": [*COMPLETE_SHADERS], "smoke": False, "schema": 1}
        sources = self.contents() | {name: (self.workspace / name).read_text(encoding="utf-8")
                                     for name in (BUILDER, "shaders/tint.hlsl")}
        with TemporaryDirectory() as directory:
            root = Path(directory)
            stage, record = save_build(root, "candidate", plan, self.identity, sources, complete_files("quad", "grid"))

            def verify():
                verify_build(root, "candidate", plan, record)

            verify()
            for name in sorted(spirv_files(FILTERED_STAGES, "filtering") | dxil_files(FILTERED_STAGES, "filtering")):
                with self.subTest(file=name):
                    original = (stage / name).read_bytes()
                    (stage / name).write_bytes(original[:-1] + b"!")
                    with self.assertRaisesRegex(ValueError, f"stale artifact {re.escape(name)}$"):
                        verify()
                    (stage / name).unlink()
                    with self.assertRaises(FileNotFoundError):
                        verify()
                    (stage / name).write_bytes(original)
            verify()

    def test_a_new_comparison_cannot_replay_without_available_queue_rows(self):
        plan = {**M12_PLAN, "schema": 6, "workloads": [],
                "driver_adapters": {"baseline": "light by shader", "candidate": "light by shader"}}
        with TemporaryDirectory() as directory:
            root = Path(directory)
            for side in ("baseline", "candidate"):
                identity = f"{plan[side]}-{'1' * 32}"
                save_build(root, side, plan, identity, current_sources(), complete_files("quad", "grid", "distinct"))
            with self.assertRaisesRegex(ValueError, "queue workloads"):
                read_builds(root, plan)

    def test_an_m12_run_needs_two_independent_builds(self):
        plan = {**M12_PLAN, "baseline": self.revision, "candidate": self.revision,
                "driver_adapters": {"baseline": "light by shader", "candidate": "light by shader"}}
        identities = {side: f"{self.revision}-{digit * 32}" for side, digit in (("baseline", "1"), ("candidate", "2"))}
        with TemporaryDirectory() as directory:
            root = Path(directory)
            for side, identity in identities.items():
                save_build(root, side, plan, identity, current_sources(), complete_files("quad", "grid", "distinct"))
            self.assertEqual({side: build["identity"] for side, build in read_builds(root, plan).items()}, identities)
            shutil.rmtree(root / "candidate")
            shutil.copytree(root / "baseline", root / "candidate")
            with self.assertRaisesRegex(ValueError, "both sides use one build"):
                read_builds(root, plan)

    def test_distinct_workload_rejects_downgrading_or_changing_the_probe(self):
        driver_path = "verification/fixtures/compare_distinct.jai"
        probe_path = "verification/compare/distinct_probe.jai"
        original = self.contents("legacy")
        detail = (self.workspace / probe_path).read_text(encoding="utf-8")
        legacy_driver = (self.workspace / "verification/compare/legacy/compare_distinct.jai").read_text(encoding="utf-8")
        archived_legacy = {**original, driver_path: legacy_driver, probe_path: detail}
        typed = self.contents("typed")
        owner_driver = released_sources()[driver_path]
        typed_driver = self.with_boolean_begin(owner_driver, "owner")
        typed_sources = {**typed, driver_path: typed_driver, probe_path: detail}
        owner_sources = {**self.contents("released"), driver_path: owner_driver, probe_path: detail}
        raylib_driver = released_sources(LIT_MESH_RELEASE)[driver_path]
        raylib_sources = {**self.contents("lit mesh calls"), driver_path: raylib_driver, probe_path: detail}
        shaded_driver = (self.workspace / driver_path).read_text(encoding="utf-8")
        shaded_sources = {**self.contents(), driver_path: shaded_driver, probe_path: detail}
        with TemporaryDirectory() as directory:
            path = Path(directory) / "source.zip"
            self.archive(path, original)
            with ZipFile(path) as archive:
                old = reconstruct(archive, self.workspace, self.revision, self.identity, smoke=False, schema=2)
            self.archive(path, archived_legacy)
            with ZipFile(path) as archive:
                legacy = reconstruct(archive, self.workspace, self.revision, self.identity, smoke=False, schema=2)
            self.assertEqual(old.drivers, legacy.drivers)
            self.assertEqual(old.patched, legacy.patched)
            self.assertEqual(old.distinct_origin, "reviewed schema 2 adapter")
            self.assertEqual(legacy.distinct_origin, "revision")
            self.archive(path, typed_sources)
            with ZipFile(path) as archive:
                new = reconstruct(archive, self.workspace, self.revision, self.identity, smoke=False, schema=2)
                self.assertEqual(new.drivers[driver_path], typed_driver.encode())
                self.assertEqual(new.distinct_origin, "revision")
                with self.assertRaisesRegex(ValueError, "require comparison schema 2 or later"):
                    reconstruct(archive, self.workspace, self.revision, self.identity, smoke=False, schema=1)
            self.archive(path, typed)
            with ZipFile(path) as archive, self.assertRaisesRegex(ValueError, "incomplete distinct workload"):
                reconstruct(archive, self.workspace, self.revision, self.identity, smoke=False, schema=2)
            for sources, driver in ((owner_sources, owner_driver), (raylib_sources, raylib_driver),
                                    (shaded_sources, shaded_driver)):
                self.archive(path, sources)
                with ZipFile(path) as archive:
                    prepared = reconstruct(archive, self.workspace, self.revision, self.identity, smoke=False, schema=2)
                    self.assertEqual(prepared.drivers[driver_path], driver.encode())
                    self.assertEqual(prepared.distinct_origin, "revision")
            for sources, stale_driver in ((typed_sources, legacy_driver), (owner_sources, typed_driver),
                                          (raylib_sources, owner_driver), (shaded_sources, raylib_driver)):
                for changed in ({**sources, driver_path: stale_driver},
                                {**sources, probe_path: detail.replace("= id;", "= 1;")}):
                    self.archive(path, changed)
                    with ZipFile(path) as archive, self.assertRaisesRegex(ValueError, "unreviewed distinct workload source"):
                        reconstruct(archive, self.workspace, self.revision, self.identity, smoke=False, schema=2)

    def test_schema_3_requires_the_same_reviewed_distinct_driver_as_schema_2(self):
        paths = ("verification/fixtures/compare_distinct.jai", "verification/compare/distinct_probe.jai")
        current = {**self.contents(), **{name: (self.workspace / name).read_text(encoding="utf-8") for name in paths}}
        older = self.contents("legacy")
        with TemporaryDirectory() as directory:
            path = Path(directory) / "source.zip"
            for origin, sources in (("revision", current), ("reviewed schema 2 adapter", older)):
                with self.subTest(origin=origin):
                    self.archive(path, sources)
                    with ZipFile(path) as archive:
                        previous, prepared = (reconstruct(archive, self.workspace, self.revision, self.identity,
                                                          smoke=False, schema=schema) for schema in (2, 3))
                    self.assertEqual(prepared, previous)
                    self.assertEqual(prepared.distinct_origin, origin)
                    self.assertIn(paths[0], prepared.drivers)
            for missing in paths:
                with self.subTest(missing=missing):
                    self.archive(path, {name: source for name, source in current.items() if name != missing})
                    with ZipFile(path) as archive, self.assertRaisesRegex(ValueError, "incomplete distinct workload"):
                        reconstruct(archive, self.workspace, self.revision, self.identity, smoke=False, schema=3)

    def test_rejects_mixed_frame_owner_bundles(self):
        typed = self.contents("typed")
        owned = self.contents("released")
        raylib = self.contents("lit mesh calls")
        shaded = self.contents()
        with TemporaryDirectory() as directory:
            path = Path(directory) / "source.zip"
            for mixed in ({**typed, self.quad: owned[self.quad]}, {**owned, self.grid: typed[self.grid]},
                          {**owned, self.quad: raylib[self.quad]}, {**raylib, self.grid: owned[self.grid]},
                          {**shaded, self.quad: raylib[self.quad]}):
                self.archive(path, mixed)
                with ZipFile(path) as archive, self.assertRaisesRegex(ValueError, "unreviewed workload driver files"):
                    reconstruct(archive, self.workspace, self.revision, self.identity, smoke=True)
            for mixed in ({**typed, FRAME_SOURCE: owned[FRAME_SOURCE]}, {**owned, FRAME_SOURCE: typed[FRAME_SOURCE]},
                          {**raylib, FRAME_SOURCE: owned[FRAME_SOURCE]}, {**shaded, FRAME_SOURCE: owned[FRAME_SOURCE]}):
                self.archive(path, mixed)
                with ZipFile(path) as archive, self.assertRaisesRegex(ValueError, "expected one measurement anchor"):
                    reconstruct(archive, self.workspace, self.revision, self.identity, smoke=True)


class BenchmarkPlanTest(unittest.TestCase):
    plan = {"run_id": "c" * 32, "baseline": "a" * 40, "candidate": "b" * 40, "backends": ["vulkan", "d3d12"],
            "smoke": True, "pairs": 5, "warmup": 2, "samples": 3}

    def test_only_recognized_schema_versions_are_accepted(self):
        for schema in (1, 2, 3):
            validate_plan({**self.plan, "schema": schema})
        validate_plan(M12_PLAN)
        validate_plan({**self.plan, "schema": 5, "workloads": []})
        validate_plan({**M12_PLAN, "schema": 6, "workloads": []})
        for schema in (0, 7, "3", 3.0, True, None):
            with self.subTest(schema=schema), self.assertRaisesRegex(ValueError, "unrecognized comparison plan"):
                validate_plan({**self.plan, "schema": schema})
        with self.assertRaisesRegex(ValueError, "unrecognized comparison plan"):
            validate_plan({**M12_PLAN, "profile": "unknown"})

    def test_a_profile_runs_only_its_workloads_with_its_own_driver(self):
        plan = {**M12_PLAN, "backends": ["vulkan"], "profile": "focused", "workloads": ["grid-lit", "grid-unlit"]}
        scheduled = [*launches(plan)]
        self.assertEqual({(launch.backend, launch.selection) for launch in scheduled},
                         {("vulkan", "grid-lit"), ("vulkan", "grid-unlit")})
        self.assertEqual(len(scheduled), 2 * 2 + 3 * 3 * 10 * 2 * 2)
        binaries = {Path(launch_command(Path("run"), plan, launch, "")[0]).name for launch in scheduled}
        self.assertEqual(binaries, {"focused-vulkan.exe"})

    def test_m12_plans_reject_other_sampling_a_missing_key_list_and_unscoped_confirmations(self):
        link = {"run_id": "d" * 32, "mode": "normal", "sha256": {}}
        validate_plan({**M12_PLAN, "backends": ["d3d12"], "confirms": link})
        for fault, change in (
            ("five pairs", {"pairs": 5}), ("eleven pairs", {"pairs": 11}), ("more samples", {"samples": 200}),
            ("longer warmup", {"warmup": 30}), ("smoke", {"smoke": True}), ("one backend", {"backends": ["vulkan"]}),
            ("other keys", {"metrics_sha256": "0" * 64}), ("no keys", {"metrics_sha256": None}),
            ("confirmation of both backends", {"confirms": link}),
            ("confirmation of no known mode", {"backends": ["d3d12"], "confirms": {**link, "mode": "check"}}),
            ("confirmation with five pairs", {"backends": ["d3d12"], "confirms": link, "pairs": 5}),
        ):
            with self.subTest(fault=fault), self.assertRaises(ValueError):
                validate_plan({**M12_PLAN, **change})
        with self.assertRaises(ValueError):
            validate_plan({name: value for name, value in M12_PLAN.items() if name != "full_reason"})

    def test_an_m12_plan_cannot_pass_as_an_older_schema(self):
        unmarked = {name: value for name, value in M12_PLAN.items() if name != "metrics_sha256"}
        for schema in (1, 2, 3):
            validate_plan({**unmarked, "schema": schema})
            for field, value in (("metrics_sha256", M12_PLAN["metrics_sha256"]), ("confirms", {"mode": "normal"})):
                with self.subTest(schema=schema, field=field), self.assertRaisesRegex(ValueError, "need schema 4 or 6"):
                    validate_plan({**unmarked, "schema": schema, field: value})

    def test_m12_blocks_run_ten_alternating_pairs_with_the_order_reversed_in_the_repeat(self):
        first_side = {}
        for launch in launches(M12_PLAN):
            if launch.block != "checks" and launch.selection == "small":
                first_side.setdefault((launch.block, launch.backend, launch.mode), {}).setdefault(launch.pair, launch.side)
        alternating = {"calibration": ["baseline", "calibration"], "comparison": ["baseline", "candidate"],
                       "repeat": ["candidate", "baseline"]}
        self.assertEqual(len(first_side), 3 * 2 * 3)
        for (block, backend, mode), sides in first_side.items():
            self.assertEqual([sides[pair] for pair in range(1, 11)], alternating[block] * 5, (block, backend, mode))

    def test_schema_1_runs_only_the_original_27_workloads_on_both_backends(self):
        scheduled = {}
        for launch in launches({**self.plan, "schema": 1}):
            key = launch.backend, launch.mode, launch.block, launch.pair, launch.side
            scheduled.setdefault(key, []).extend(workloads(launch.selection, launch.reverse, launch.mode == "check"))
        self.assertEqual(len(scheduled), 2 * 2 + 2 * 3 * 3 * 5 * 2)
        for key, names in scheduled.items():
            self.assertEqual((len(names), set(names)), (27, ORDINARY_CASES), key)

    def test_schema_3_runs_all_33_workloads_in_every_timed_mode_on_both_backends(self):
        measured = {}
        for launch in launches({**self.plan, "schema": 3}):
            if launch.mode != "check":
                key = launch.backend, launch.mode, launch.block, launch.pair, launch.side
                measured.setdefault(key, []).extend(workloads(launch.selection, launch.reverse))
        self.assertEqual(len(measured), 2 * 3 * 3 * 5 * 2)
        for key, names in measured.items():
            self.assertEqual((len(names), len(set(names))), (33, 33), key)
            self.assertEqual({name for name in names if name.startswith("distinct-")}, DISTINCT_CASES, key)

    def test_schema_3_requires_a_distinct_build_for_each_backend(self):
        backends = self.plan["backends"]
        commands = build_commands(backends, 3)
        artifacts = {backend: dict.fromkeys(build_artifacts(backend, 3), "recorded hash") for backend in backends}
        record = {"commands": commands, "build_logs": dict.fromkeys(commands, "recorded hash"), "artifacts": artifacts}
        validate_build_metadata("candidate", record, backends, 3)
        for backend in backends:
            with self.subTest(backend=backend):
                unbuilt = {name: args for name, args in commands.items() if name != f"distinct-{backend}.log"}
                with self.assertRaisesRegex(ValueError, "missing or extra build commands"):
                    validate_build_metadata("candidate", {**record, "commands": unbuilt}, backends, 3)
                binary = f"build/distinct-{backend}.exe"
                incomplete = {name: value for name, value in artifacts[backend].items() if name != binary}
                with self.assertRaisesRegex(ValueError, f"missing build artifacts: {binary}"):
                    validate_build_metadata(
                        "candidate", {**record, "artifacts": {**artifacts, backend: incomplete}}, backends, 3)


class BenchmarkMetadataTest(unittest.TestCase):
    def test_build_metadata_requires_flags_and_a_complete_artifact_inventory(self):
        backends = ["vulkan", "d3d12"]
        commands = build_commands(backends)
        artifacts = {backend: dict.fromkeys(build_artifacts(backend), "recorded hash") for backend in backends}
        record = {"commands": commands, "build_logs": dict.fromkeys(commands, "recorded hash"), "artifacts": artifacts}
        validate_build_metadata("candidate", record, backends)

        wrong = {**commands, "grid-vulkan.log": [arg for arg in commands["grid-vulkan.log"] if arg != "-o"]}
        with self.assertRaisesRegex(ValueError, "wrong build command or flags for grid-vulkan.log"):
            validate_build_metadata("candidate", {**record, "commands": wrong}, backends)
        wrong = {**commands, "shaders-d3d12.log": ["powershell.exe"]}
        with self.assertRaisesRegex(ValueError, "wrong build command or flags for shaders-d3d12.log"):
            validate_build_metadata("candidate", {**record, "commands": wrong}, backends)

        for backend, name in (("vulkan", "build/SDL3.dll"), ("d3d12", "build/dxil/mesh.vert.dxil"),
                              ("vulkan", "build/shaders/effects.sha256"),
                              ("vulkan", "build/shaders/defaults.sha256")):
            with self.subTest(artifact=name):
                incomplete = {**artifacts, backend: {**artifacts[backend]}}
                del incomplete[backend][name]
                with self.assertRaisesRegex(ValueError, "missing build artifacts: " + name):
                    validate_build_metadata("candidate", {**record, "artifacts": incomplete}, backends)

    def assert_exact_shader_inventory(self, archive_path, expected):
        with ZipFile(archive_path) as archive:
            manifests = archive_shader_manifests(archive)
        backends = [*expected]
        commands = build_commands(backends)
        artifacts = {backend: dict.fromkeys(build_files(backend, shaders), "recorded hash")
                     for backend, shaders in expected.items()}
        record = {"commands": commands, "build_logs": dict.fromkeys(commands, "recorded hash"), "artifacts": artifacts}
        validate_build_metadata("candidate", record, backends, shader_manifests=manifests)
        for backend, shaders in expected.items():
            for name in sorted(COMPLETE_SHADERS[backend]):
                changed = artifacts[backend].copy()
                if name in shaders:
                    del changed[name]
                    failure = "missing"
                else:
                    changed[name] = "recorded hash"
                    failure = "unexpected"
                with self.subTest(file=name), self.assertRaisesRegex(
                        ValueError, f"candidate {backend}: {failure} build artifacts: {re.escape(name)}$"):
                    validate_build_metadata("candidate", {**record, "artifacts": {**artifacts, backend: changed}},
                                            backends, shader_manifests=manifests)

    def test_archived_builders_keep_their_original_shader_inventories(self):
        fixtures = Path(__file__).resolve().parent / "fixtures/package"
        for name, spirv, dxil in (
            ("legacy-shader-builder.zip", spirv_files(ORDINARY_STAGES, "effects"), ORDINARY_DXIL),
            ("shader-builder-e6fe86e.zip", spirv_files(ORDINARY_STAGES, "defaults", "effects"), ORDINARY_DXIL),
            ("shader-builder-8e16e60.zip", spirv_files(ORDINARY_STAGES, "defaults", "effects"), ORDINARY_DXIL),
            ("shader-builder-2e5afce.zip", spirv_files(ORDINARY_STAGES + LIT_STAGES, "defaults", "effects", "lighting"), ORDINARY_DXIL),
            ("shader-builder-2da82f6.zip", FILTERED_SPIRV, ORDINARY_DXIL),
            ("shader-builder-c75667d.zip", FILTERED_SPIRV, FILTERED_DXIL),
            ("shader-builder-f3f2c39.zip", FILTERED_SPIRV, FILTERED_DXIL),
            ("shader-builder-624af98.zip", FILTERED_SPIRV | spirv_files(COLORED_STAGES, "vertex-colors"),
             FILTERED_DXIL | dxil_files(COLORED_STAGES, "vertex-colors")),
        ):
            with self.subTest(builder=name):
                self.assert_exact_shader_inventory(fixtures / name, {"vulkan": spirv, "d3d12": dxil})

    def test_current_and_unrecognized_builders_require_every_shader_file_on_both_backends(self):
        verification = Path(__file__).resolve().parent
        with ZipFile(verification / "fixtures/package/shader-builder-2da82f6.zip") as archive:
            reviewed = archive.read(BUILDER)
        with TemporaryDirectory() as directory:
            path = Path(directory) / "source.zip"
            for builder, script, expected in (
                ("current", (verification.parent / BUILDER).read_bytes(), COMPLETE_SHADERS),
                ("edited #82 builder", reviewed + b"Write-Output 'edited'\n", COMPLETE_SHADERS),
                ("#82 builder with Windows line endings", reviewed.replace(b"\n", b"\r\n"),
                 {"vulkan": FILTERED_SPIRV, "d3d12": ORDINARY_DXIL}),
            ):
                with self.subTest(builder=builder):
                    with ZipFile(path, "w") as archive:
                        archive.writestr(BUILDER, script)
                    self.assert_exact_shader_inventory(path, expected)

    def test_host_snapshots_allow_variable_load_and_inactive_gpu_but_require_complete_metadata(self):
        os = {"Version": "10.0.26200", "OSArchitecture": "64-bit"}
        cpu = {"Name": "CPU", "NumberOfCores": 8, "NumberOfLogicalProcessors": 16, "LoadPercentage": 15}
        inactive = {"Name": "Inactive GPU", "DriverVersion": "1.2.3", "CurrentHorizontalResolution": None}
        active = {"Name": "Active GPU", "DriverVersion": "4.5.6", "CurrentHorizontalResolution": 1920,
                  "CurrentVerticalResolution": 1080, "CurrentRefreshRate": 60}
        power = "Power Scheme GUID: 381b4222-f694-41f0-9685-ff5bb260df2e  (Balanced)"
        host = {"os": os, "cpu": [cpu, cpu], "gpu": [inactive, active], "power": power}
        plan = {"run_id": "same-run"}
        utc = "2026-12-01T13:00:00+00:00"
        with TemporaryDirectory() as directory:
            root = Path(directory)
            initial = {**plan, "python": "Python 3.12", "jacket": "jaic 0.47.0", "started": utc,
                       "initial": host, "timing_environment": {"VK_LOADER_LAYERS_DISABLE": "~all~"}}
            (root / "host.json").write_text(json.dumps(initial), encoding="utf-8")
            for number, phase in enumerate(("checks", "calibration", "comparison", "repeat", "finish"), 1):
                snapshot = {**plan, "utc": utc, "monotonic_ns": number,
                            "host": {**host, "cpu": [cpu, {**cpu, "LoadPercentage": 100}]}}
                (root / f"{phase}-host.json").write_text(json.dumps(snapshot), encoding="utf-8")
            self.assertEqual(validate_host(root, plan)["finish"], 5)
            finish = root / "finish-host.json"
            for changed, reason in (
                ({"cpu": [cpu, {**cpu, "LoadPercentage": True}]}, "CPU 2.*load percentage"),
                ({"cpu": [cpu, {**cpu, "LoadPercentage": 101}]}, "CPU 2.*load percentage"),
                ({"gpu": [inactive, {**active, "DriverVersion": ""}]}, "GPU 2.*driver version"),
                ({"gpu": [inactive, {**active, "CurrentRefreshRate": None}]}, "GPU 2.*display settings"),
                ({"gpu": [inactive]}, "missing an active display"),
                ({"power": "unknown"}, "missing active power scheme"),
            ):
                with self.subTest(changed=changed):
                    finish.write_text(json.dumps({**snapshot, "host": {**snapshot["host"], **changed}}), encoding="utf-8")
                    with self.assertRaisesRegex(ValueError, "finish: " + reason):
                        validate_host(root, plan)

    def test_moved_run_accepts_original_argv_and_rejects_changed_receipt_commands(self):
        launch = Launch("calibration", "d3d12", "throughput", 2, "calibration", "small")
        nonce = "a9" * 16
        original = PureWindowsPath(r"E:\Timed runs\prior")
        binary = str(original / "baseline/source/build/grid-d3d12.exe")
        output = str(original / "images/calibration/d3d12")
        argv = [binary, "throughput", "2", "2", nonce, output, "small", "reverse"]
        build = {"identity": "clean-build", "artifacts": {"d3d12": {"build/grid-d3d12.exe": "recorded hash"}}}
        plan = {"warmup": 2, "samples": 2}
        receipt = {"log": launch.log, "pid": 42, "nonce": nonce, "exit": 0, "binary_sha256": "recorded hash",
                   "started_ns": 700_000, "finished_ns": 1_350_000, "command": argv}
        with TemporaryDirectory() as directory:
            root = Path(directory)
            log = root / launch.log
            log.parent.mkdir(parents=True)
            log.write_text(THROUGHPUT.replace("\ta9\t", f"\t{nonce}\t"), encoding="utf-8")
            self.assertEqual(checked_launch(root, plan, launch, receipt, build, {}, original).cases["small"].total, 350)
            for index, value, reason in (
                (0, binary.replace("baseline", "candidate"), "wrong launch executable"),
                (0, binary.replace("grid-d3d12", "grid-vulkan"), "wrong launch executable"),
                (1, "serialized", "wrong launch command mode"),
                (2, "3", "wrong launch command mode"),
                (3, "1", "wrong launch command mode"),
                (4, "b" * 32, "wrong launch command mode"),
                (5, output.replace("calibration", "candidate"), "wrong launch output"),
                (6, "large", "wrong launch command mode"),
                (7, "forward", "wrong launch command mode"),
            ):
                with self.subTest(arg=index):
                    changed = argv.copy()
                    changed[index] = value
                    with self.assertRaisesRegex(ValueError, reason):
                        checked_launch(root, plan, launch, {**receipt, "command": changed}, build, {}, original)
            moved = ["F:" + arg[2:] if index in (0, 5) else arg for index, arg in enumerate(argv)]
            with self.assertRaisesRegex(ValueError, "different original run directory"):
                checked_launch(root, plan, launch, {**receipt, "command": moved}, build, {}, original)


class BenchmarkEvidenceTest(unittest.TestCase):
    def parse(self, text, mode="throughput", selection="small", samples=2, bounds=(700_000, 1_350_000),
              digest_required=False, log_sha256=None):
        plan = {"warmup": 2, "samples": samples}
        receipt = {"pid": 42, "nonce": "a9"}
        if digest_required:
            plan["driver_adapters"] = {"baseline": "positional", "candidate": "positional"}
        if log_sha256 is not None:
            receipt["log_sha256"] = log_sha256
        if bounds is not None:
            receipt["started_ns"], receipt["finished_ns"] = bounds
        build = {"identity": "clean-build"}
        launch = Launch("comparison", "d3d12", mode, 1, "baseline", selection)
        with TemporaryDirectory() as tmp:
            log = Path(tmp, launch.log)
            log.parent.mkdir(parents=True)
            log.write_bytes(text.encode("utf-8"))
            return read_launch(tmp, plan, launch, receipt, build, {})

    def test_queue_check_rejects_a_changed_picture_fingerprint_or_draw_count(self):
        launch = Launch("checks", "d3d12", "check", 1, "baseline", "queue")
        plan = {"schema": 5, "workloads": ["d3d12/sprites"], "warmup": 2, "samples": 1}
        receipt = {"pid": 42, "nonce": "a9", "started_ns": 700_000, "finished_ns": 1_350_000}
        text = """RUN\t3\tclean-build\ta9\tcheck\t2\t1\t42
DEVICE\tDirect3D 12 Test GPU RGBA8_UNORM 800x600\tsync-1\t2\t1\t1000000\t1\t60/1
SETUP\t0\t20\t35\t10\t0\t0
CASE\tsprites\t100:100:3224605009356350677:11573569732163983077\t1
FRAME\t1\t40\t8\t1\t0\t-1\t3\t4\t4\t{draws}\t1\t0\t590682968308805178\t1\t1\t1\tfalse
CLOCK\t1005\t1007\t1015\t1045\t1046\t1050
API\t1005\t1007\t0\t0\t1015\t1045\t11573569732163983077
END\t60\t0\t1\t1\t1\t1000\t1060\t0\t0
MEMORY\t200\t300
PASS
"""
        with TemporaryDirectory() as tmp:
            log = Path(tmp, launch.log)
            image = Path(tmp, launch.images, "sprites.bmp")
            log.parent.mkdir(parents=True)
            image.parent.mkdir(parents=True)
            picture = bytearray(DistinctClockTest.bmp(800, 600, (19, 93, 221)))
            for y in range(4):
                sprite = b"".join(bytes((203, 120 + 30 * y, 30 + 35 * x, 255)) for x in range(5))
                row = (sprite + bytes((221, 93, 19, 255)) * 3) * 100
                for line in range(y, 600, 6):
                    start = 54 + line * len(row)
                    picture[start:start + len(row)] = row
            image.write_bytes(picture)

            def read(contents=text, draws=1):
                log.write_bytes(contents.format(draws=draws).encode())
                return read_launch(tmp, plan, launch, receipt, {"identity": "clean-build"}, {})

            self.assertIn("sprites", read().cases)
            with self.assertRaisesRegex(ValueError, "changed scene inputs"):
                read(text.replace("100:100:", "99:100:"))
            with self.assertRaisesRegex(ValueError, "wrong native"):
                read(draws=2)
            picture[54] ^= 1
            image.write_bytes(picture)
            with self.assertRaisesRegex(ValueError, "wrong image"):
                read()

    def quad_timing(self, second_start):
        cases = []
        for objects, sparse, full_batches in ((100, 10, 1), (1000, 100, 1), (10000, 1000, 10)):
            for view, visible in (("full", objects), ("sparse", sparse)):
                cases.extend([
                    (f"quad-{objects}-{view}-reference", objects, objects, view),
                    (f"quad-{objects}-{view}-instanced", full_batches, objects, view),
                    (f"quad-{objects}-{view}-culled", full_batches if view == "full" else 1, visible, view),
                ])
        for objects, batches in ((1023, 1), (1024, 1), (1025, 2)):
            cases.extend((f"quad-{objects}-full-{path}", batches, objects, "full") for path in ("instanced", "culled"))

        rows = [
            "RUN\t3\tclean-build\ta9\tnormal\t2\t1\t42",
            "DEVICE\tDirect3D 12 Test GPU DXGI_FORMAT_R8G8B8A8_UNORM 800x600\tsync-1\t2\t1\t1000000\t1\t60/1",
            "SETUP\t0\t20\t35\t10\t1\t104",
        ]
        cameras = {"full": 2187787880115451023, "sparse": 7316689863972460639}
        for number, (name, draws, instances, view) in enumerate(cases, 1):
            start = second_start if number == 2 else 1000 * number
            camera = cameras[view]
            rows.extend([
                f"CASE\t{name}\t173:{camera}:1:2:3:4\t0",
                "\t".join(map(str, ("FRAME", 1, 100, 10, 1, 0, -1, 5, 10, 0, draws, instances, 6 * instances,
                                     14695981039346656037, 3 * number, 3 * number - 1, 2 * number - 1, "true"))),
                f"CLOCK\t{start + 5}\t{start + 15}\t{start + 25}\t{start + 105}\t0\t0",
                f"API\t{start + 6}\t{start + 10}\t{start + 16}\t{start + 24}\t{start + 26}\t{start + 104}\t{camera}",
                f"END\t120\t0\t{3 * number}\t{3 * number}\t{2 * number}\t{start}\t{start + 120}\t{start + 125}\t{start + 145}",
            ])
        return "\n".join([*rows, "MEMORY\t200\t300", "PASS", ""])

    def test_normal_cases_can_share_the_boundary_after_outside_completion(self):
        measured = self.parse(self.quad_timing(1145), "normal", "quads", 1, (900_000, 24_145_000))
        self.assertEqual(len(measured.cases), 24)
        self.assertEqual(measured.cases["quad-100-full-instanced"].total, 120)

    def test_normal_cases_cannot_reuse_time_or_start_during_the_previous_wait(self):
        for second_start in (1000, 1130):
            with self.subTest(second_start=second_start):
                with self.assertRaisesRegex(ValueError, "quad-100-full-instanced: measured block overlaps"):
                    self.parse(self.quad_timing(second_start), "normal", "quads", 1, (900_000, 24_145_000))

    def test_normal_wait_must_finish_inside_the_launch_receipt(self):
        with self.assertRaisesRegex(ValueError, "quad-1025-full-culled: .*outside launch receipt QPC bounds"):
            self.parse(self.quad_timing(1145), "normal", "quads", 1, (900_000, 24_140_000))

    def test_matching_header_does_not_authorize_timings_from_another_launch(self):
        for bounds in ((1_400_000, 2_000_000), (500_000, 900_000)):
            with self.subTest(bounds=bounds):
                with self.assertRaisesRegex(ValueError, "small: .*outside launch receipt QPC bounds"):
                    self.parse(THROUGHPUT, bounds=bounds)

    def test_missing_or_invalid_receipt_clock_bounds_are_rejected(self):
        for bounds in (None, (None, 1_350_000), (1_000_000, "1350000"), (True, 1_350_000),
                       (1_350_000, 1_000_000), (0, 1_350_000)):
            with self.subTest(bounds=bounds):
                with self.assertRaisesRegex(ValueError, "missing or invalid launch receipt clock bounds"):
                    self.parse(THROUGHPUT, bounds=bounds)

    def test_all_setup_intervals_must_fit_before_the_first_case(self):
        bounds = (705_000, 1_350_000)
        measured = self.parse(THROUGHPUT, bounds=bounds)
        self.assertEqual(measured.setup, (100, 20, 35, 140, 1, 1071036))
        for generation, window, texture, upload in ((101, 20, 35, 140), (100, 21, 35, 140),
                                                     (100, 20, 36, 140), (100, 20, 35, 141)):
            with self.subTest(generation=generation, window=window, texture=texture, upload=upload):
                wrong = THROUGHPUT.replace("SETUP\t100\t20\t35\t140",
                                           f"SETUP\t{generation}\t{window}\t{texture}\t{upload}")
                with self.assertRaisesRegex(ValueError, "setup durations exceed time before the first case"):
                    self.parse(wrong, bounds=bounds)

    def test_reviewed_driver_plan_requires_the_digest_of_the_original_log_bytes(self):
        log_sha256 = sha256(THROUGHPUT.encode("utf-8")).hexdigest()
        original = self.parse(THROUGHPUT, digest_required=True, log_sha256=log_sha256)
        self.assertEqual(original.setup[3], 140)
        with self.assertRaisesRegex(ValueError, "missing or mismatched launch log digest"):
            self.parse(THROUGHPUT, digest_required=True)
        valid_edit = THROUGHPUT.replace("SETUP\t100\t20\t35\t140", "SETUP\t100\t20\t35\t141")
        self.assertEqual(self.parse(valid_edit).setup[3], 141)
        for changed in (valid_edit, THROUGHPUT.replace("\n", "\r\n")):
            with self.subTest(same_data=changed.splitlines() == THROUGHPUT.splitlines()):
                with self.assertRaisesRegex(ValueError, "missing or mismatched launch log digest"):
                    self.parse(changed, digest_required=True, log_sha256=log_sha256)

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
        run = self.parse(text, "serialized", bounds=(700_000, 1_370_000))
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


class DistinctClockTest(unittest.TestCase):
    clear = (231, 43, 197)
    background = (17, 24, 39)
    reference = (10, 20, 30)
    signatures = {0: 14695981039346656037, 1: 588769818076096488, 1000: 8382582183451559445}
    slots = {1: [500], 100: [*range(5, 496, 10), *range(506, 997, 10)], 1000: [*range(1, 1001)]}
    schedules = [(count, direction) for direction in ("forward", "reverse") for count in (1, 100, 1000)]
    debug_start = ("Direct3D 12 debug layer enabled.",
                   "Direct3D 12 Test GPU RGBA8_UNORM 800x600 buffers 2, RTV stride 32, completed fence 0")
    debug_shutdown = "Direct3D 12 shutdown fence 17/17, device references 0"
    messages = ("Direct3D 12 shutdown fence 2/3, device references 1",
                "Direct3D 12 WARNING 820 The clear values do not match those passed to resource creation.",
                "Direct3D 12 debug layer unavailable (DXGI_ERROR_SDK_COMPONENT_MISSING 0x887A002D).")

    @classmethod
    def setUpClass(cls):
        cls.root = Path(cls.enterClassContext(TemporaryDirectory()))
        cls.oracle = {"1000-full.bmp": sha256(bytes(cls.reference) * (800 * 600)).hexdigest(),
                      "small-1.bmp": sha256(bytes(cls.reference) * (1280 * 720)).hexdigest(),
                      "small-9.bmp": sha256(bytes(cls.background) * (1280 * 720)).hexdigest()}
        solid = {color: cls.bmp(800, 600, color) for color in (cls.clear, cls.background, cls.reference)}
        replacement = cls.replacement()
        names = [f"distinct-{count}-{direction}" for count, direction in cls.schedules]
        for backend in ("vulkan", "d3d12"):
            images = cls.root / "images/baseline" / backend
            images.mkdir(parents=True)
            (images / "small-1.bmp").write_bytes(cls.bmp(1280, 720, cls.reference))
            (images / "small-2.bmp").write_bytes(cls.bmp(1280, 720, cls.background))
            for name in (*names, "distinct-pending", "distinct-replacement"):
                (images / f"{name}-clear.bmp").write_bytes(solid[cls.clear])
                (images / f"{name}.bmp").write_bytes(
                    replacement if name == "distinct-replacement" else solid[cls.reference])

    @staticmethod
    def bmp(width, height, color):
        header = struct.pack("<2sIIIIiiHHIIiiII", b"BM", 54 + width * height * 4, 0, 54, 40, width, -height, 1, 32,
                             0, 0, 0, 0, 0, 0)
        return header + bytes((*reversed(color), 255)) * (width * height)

    @classmethod
    def replacement(cls):
        image = bytearray(cls.bmp(800, 600, cls.background))
        for y in range(9, 15):
            for x in range(7, 13):
                color = (((0, 116, 161), (156, 116, 0)), ((156, 116, 161), (156, 0, 161)))[y >= 12][x >= 10]
                at = 54 + (y * 800 + x) * 4
                image[at:at + 3] = bytes(reversed(color))
        return bytes(image)

    def grid_check(self, backend):
        renderer, presentation, acquire = {
            "vulkan": ("Vulkan Test GPU B8G8R8A8_UNORM", "fifo", 2),
            "d3d12": ("Direct3D 12 Test GPU DXGI_FORMAT_R8G8B8A8_UNORM", "sync-1", -1),
        }[backend]
        camera = 11512339679188433520
        rows = [("RUN", 3, "clean-build", "a9", "check", 2, 1, 42),
                ("DEVICE", f"{renderer} 1280x720", presentation, 2, 1, 1_000_000, 1, "60/1"),
                ("SETUP", 10, 20, 30, 40, 1, 1071036),
                ("CASE", "small", f"11447545346148435492:13672306412581278472:12706534349578957382:{camera}", 2)]
        rows += [(f"{self.root / 'images/baseline' / backend}/small-{image}.bmp 1280x720 all 921600 pixels matched",)
                 for image in (1, 2)]
        for number, start in ((1, 1000), (2, 2000)):
            rows += [("FRAME", number, 40, 8, 1, 0, acquire, 3, 4, 4, 1, 1, 145164, 668255687143691230,
                      number, number, number, "false"),
                     ("CLOCK", start + 5, start + 7, start + 15, start + 45, start + 46, start + 50),
                     ("API", start + 5, start + 7, start + 7, start + 15, start + 15, start + 45, camera)]
        rows += [("END", 1060, 0, 2, 2, 2, 1000, 2060, 0, 0), ("MEMORY", 200, 300), ("PASS",)]
        return ["\t".join(map(str, row)) for row in rows]

    def log(self, backend, mode):
        checking, paced = mode == "check", mode in ("check", "normal")
        waits_per_frame = mode in ("check", "serialized")
        renderer, presentation = {
            "vulkan": ("Vulkan Test GPU B8G8R8A8_UNORM", "fifo" if paced else "immediate"),
            "d3d12": ("Direct3D 12 Test GPU DXGI_FORMAT_R8G8B8A8_UNORM", "sync-1" if paced else "sync-0-tearing"),
        }[backend]
        cases = []
        for count, direction in self.schedules:
            cycle = self.slots[count] if direction == "forward" else self.slots[count][::-1]
            cases.append((f"distinct-{count}-{direction}", cycle * (1000 // count)))
        rows = [("RUN", 3, "clean-build", "a9", mode, 2, 1, 42),
                ("DEVICE", f"{renderer} 800x600", presentation, 2, 1, 1_000_000, 1, "60/1"),
                ("SETUP", 10, 20, 30, 40, 1000, 104000)]
        if checking:
            rows.append(("ALLOCATED", *range(1, 1001)))
            cases += [("distinct-pending", self.slots[1000]), ("distinct-replacement", [1001])]
            cases = [case for name, ids in cases for case in ((f"{name}-clear", []), (name, ids))]
        camera = 2187787880115451023
        inputs = f"173:{camera}:12977681969228753573:13120006017505028837:16112794849697168423:16951739866333807324"
        submitted = drains = 0
        for number, (name, ids) in enumerate(cases, 1):
            start = 1000 * number
            submitted += 1 if checking else 3
            drains += {"check": 1, "serialized": 3}.get(mode, 1)
            draws, acquire = len(ids), 2 if backend == "vulkan" else -1
            waited = (start + 46, start + 50) if waits_per_frame else (0, 0)
            rows += [
                ("CASE", name, inputs, int(checking)),
                ("FRAME", 1, 40, 8, 1, 0, acquire, 3, 4, waited[1] - waited[0], draws, draws, 6 * draws,
                 self.signatures[draws if checking else 0], submitted, submitted if waits_per_frame else submitted - 1,
                 drains, "true"),
                ("CLOCK", start + 5, start + 7, start + 15, start + 45, *waited),
                ("API", start + 5, start + 7, start + 7, start + 15, start + 15, start + 45, camera),
            ]
            drains += not waits_per_frame
            drain, *final_wait = {"normal": (0, start + 61, start + 70),
                                  "throughput": (5, start + 50, start + 55)}.get(mode, (0, 0, 0))
            rows += [("END", 60, drain, submitted, submitted, drains, start, start + 60, *final_wait),
                     ("ENCODE", start + 16, start + 17, start + 21, start + 35)]
            if checking:
                rows.append(("MESHES", *ids))
                if name == "distinct-pending":
                    rows.append(("RETIRED", 1, 1001))
                image = f"{self.root / 'images/baseline' / backend}/{name}.bmp"
                rows.append((f"{image} 800x600 all 480000 pixels matched",))
        rows += [("MEMORY", 200, 300), ("PASS",)]
        return ["\t".join(map(str, row)) for row in rows]

    @staticmethod
    def edit(log, case, label, change):
        start = next(i for i, row in enumerate(log) if row.startswith(f"CASE\t{case}\t"))
        index = next(i for i in range(start, len(log)) if log[i].split("\t")[0] == label)
        fields = change(log[index].split("\t")[1:])
        return [*log[:index], "\t".join([label, *map(str, fields)]), *log[index + 1:]]

    def tie_validation(self, log, case):
        return self.edit(log, case, "ENCODE", lambda ticks: [ticks[0], ticks[0], *ticks[2:]])

    def read(self, log, backend, mode, schema, selection="distinct", finished=20_000_000):
        block = "checks" if mode == "check" else "comparison"
        launch = Launch(block, backend, mode, 1, "baseline", selection)
        plan = {"schema": schema, "backends": ("vulkan", "d3d12"), "pairs": 1, "warmup": 2, "samples": 1}
        self.assertIn(launch, launches(plan), f"schema {schema} never schedules this launch")
        path = self.root / launch.log
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("\n".join([*log, ""]), encoding="utf-8")
        receipt = {"pid": 42, "nonce": "a9", "started_ns": 500_000, "finished_ns": finished}
        return read_launch(self.root, plan, launch, receipt, {"identity": "clean-build"}, self.oracle)

    def test_only_schema_3_accepts_equal_validation_ticks_in_untimed_checks(self):
        for backend in ("vulkan", "d3d12"):
            log = self.log(backend, "check")
            for case in ("distinct-1000-forward", "distinct-replacement"):
                tied = self.tie_validation(log, case)
                with self.subTest(backend=backend, case=case):
                    measured = self.read(tied, backend, "check", 3).cases
                    self.assertEqual(len(measured), 16)
                    self.assertEqual(measured[case].rows[0]["mesh_validation"], 0)
                    self.assertEqual(len(self.read(log, backend, "check", 2).cases), 16)
                    with self.assertRaisesRegex(ValueError, f"{case} frame 1: invalid native clock boundaries"):
                        self.read(tied, backend, "check", 2)

    def test_schema_4_rejects_missing_samples_and_changed_work_in_timed_launches(self):
        for backend in ("vulkan", "d3d12"):
            log = self.log(backend, "serialized")
            self.assertEqual(len(self.read(log, backend, "serialized", 4).cases), 6)
            frame = next(i for i, row in enumerate(log) if row.startswith("FRAME\t"))
            fewer_indices = self.edit(log, "distinct-100-forward", "FRAME",
                                      lambda fields: [*fields[:11], int(fields[11]) - 6, *fields[12:]])
            for fault, changed, reason in (
                ("missing sample", log[:frame] + log[frame + 1:], "expected FRAME"),
                ("changed work", fewer_indices, "distinct-100-forward frame 1: wrong native indexed work"),
            ):
                with self.subTest(backend=backend, fault=fault), self.assertRaisesRegex(ValueError, reason):
                    self.read(changed, backend, "serialized", 4)

    def test_timed_modes_reject_equal_validation_ticks_in_schemas_2_and_3(self):
        for backend in ("vulkan", "d3d12"):
            for mode in ("normal", "serialized", "throughput"):
                log = self.log(backend, mode)
                tied = self.tie_validation(log, "distinct-100-reverse")
                for schema in (2, 3):
                    with self.subTest(backend=backend, mode=mode, schema=schema):
                        self.assertEqual(len(self.read(log, backend, mode, schema).cases), 6)
                        with self.assertRaisesRegex(
                                ValueError, "distinct-100-reverse frame 1: invalid native clock boundaries"):
                            self.read(tied, backend, mode, schema)

    def test_schema_3_checks_still_reject_bad_clocks_and_wrong_work(self):
        clocks = "distinct-replacement frame 1: invalid native clock boundaries"
        for backend in ("vulkan", "d3d12"):
            tied = self.tie_validation(self.log(backend, "check"), "distinct-replacement")
            self.read(tied, backend, "check", 3)
            omitted = next(i for i, row in enumerate(tied) if row.startswith("CASE\tdistinct-100-reverse\t"))
            following = next(i for i in range(omitted + 1, len(tied)) if tied[i].startswith("CASE\t"))
            for fault, log, reason in (
                ("reversed validation", self.edit(tied, "distinct-replacement", "ENCODE",
                                                  lambda ticks: [int(ticks[0]) + 1, *ticks[1:]]), clocks),
                ("collapsed recording", self.edit(tied, "distinct-replacement", "ENCODE",
                                                  lambda ticks: [*ticks[:3], ticks[2]]), clocks),
                ("validation before presentation", self.edit(tied, "distinct-replacement", "ENCODE",
                                                             lambda ticks: [int(ticks[0]) - 2, *ticks[1:]]), clocks),
                ("retired mesh drawn again", self.edit(tied, "distinct-replacement", "MESHES", lambda ids: [1]),
                 "distinct-replacement: wrong native mesh IDs"),
                ("one handle repeated", self.edit(tied, "distinct-1000-forward", "MESHES", lambda ids: [*ids[:-1], 1]),
                 "distinct-1000-forward: wrong native mesh IDs"),
                ("wrong mesh retired", self.edit(tied, "distinct-pending", "RETIRED", lambda ids: [2, 1001]),
                 "first queued mesh to retire"),
                ("omitted case", tied[:omitted] + tied[following:],
                 "wrong workload or image count for distinct-100-reverse"),
            ):
                with self.subTest(backend=backend, fault=fault), self.assertRaisesRegex(ValueError, reason):
                    self.read(log, backend, "check", 3)
            with self.subTest(backend=backend, fault="out of receipt"):
                with self.assertRaisesRegex(ValueError, "distinct-replacement: .*outside launch receipt QPC bounds"):
                    self.read(tied, backend, "check", 3, finished=16_059_000)
            image = self.root / "images/baseline" / backend / "distinct-replacement.bmp"
            original = image.read_bytes()
            changed = bytearray(original)
            changed[54 + (9 * 800 + 7) * 4] ^= 1
            try:
                image.write_bytes(changed)
                with self.subTest(backend=backend, fault="altered pixel"):
                    with self.assertRaisesRegex(ValueError, "wrong image distinct-replacement.bmp"):
                        self.read(tied, backend, "check", 3)
            finally:
                image.write_bytes(original)

    def with_debug_layer(self, log, extent="800x600", fence="17/17"):
        enabled, adapter = self.debug_start
        return [log[0], enabled, adapter.replace("800x600", extent), *log[1:-1],
                self.debug_shutdown.replace("17/17", fence), log[-1]]

    def test_schema_3_accepts_active_direct3d12_diagnostics_in_untimed_checks(self):
        plain = self.tie_validation(self.log("d3d12", "check"), "distinct-replacement")
        expected = self.read(plain, "d3d12", "check", 3)
        measured = self.read(self.with_debug_layer(plain), "d3d12", "check", 3)
        self.assertEqual(len(measured.cases), 16)
        self.assertEqual(measured, expected)

    def test_direct3d12_diagnostics_must_be_complete_ordered_and_match_the_launch(self):
        plain = self.log("d3d12", "check")
        run, device, *work, memory, passed = plain
        enabled, adapter = self.debug_start
        shutdown = self.debug_shutdown
        valid = self.with_debug_layer(plain)
        self.read(valid, "d3d12", "check", 3)
        following = next(i for i, row in enumerate(valid) if row.startswith("CASE\tdistinct-100-forward\t"))
        _, warning, unavailable = self.messages
        error = "Direct3D 12 ERROR 921 An object was deleted while still in use."
        end = [*work, memory, shutdown, passed]

        def changed(row, before, after):
            self.assertIn(before, row)
            return [row.replace(before, after) if entry == row else entry for entry in valid]

        not_adapter = "expected the Direct3D 12 debug adapter"
        wrong_adapter = "debug adapter.*DEVICE"
        wrong_shutdown = "expected 'Direct3D 12 shutdown fence 17/17, device references 0'"
        for fault, log, reason in (
            ("missing layer record", [run, adapter, device, *end], "expected DEVICE"),
            ("unavailable layer", [run, unavailable, adapter, device, *end], "expected DEVICE"),
            ("missing adapter", [run, enabled, device, *end], not_adapter),
            ("missing shutdown", [*valid[:-2], passed], wrong_shutdown),
            ("log ends after the layer record", [run, enabled], not_adapter),
            ("log ends after memory", valid[:-2], wrong_shutdown),
            ("layer record before RUN", [enabled, run, adapter, device, *end], "expected RUN"),
            ("adapter before layer", [run, adapter, enabled, device, *end], "expected DEVICE"),
            ("adapter after DEVICE", [run, enabled, device, adapter, *end], not_adapter),
            ("layer after DEVICE", [run, device, enabled, adapter, *end], "expected SETUP"),
            ("shutdown before MEMORY", [*valid[:-3], shutdown, memory, passed], "expected MEMORY"),
            ("shutdown after PASS", [*valid[:-2], passed, shutdown], wrong_shutdown),
            ("repeated layer record", [run, enabled, enabled, adapter, device, *end], not_adapter),
            ("repeated adapter", [run, enabled, adapter, adapter, device, *end], "expected DEVICE"),
            ("repeated shutdown", [*valid[:-1], shutdown, passed], "expected PASS"),
            ("different adapter", changed(adapter, "Test GPU", "Other GPU"), wrong_adapter),
            ("different format", changed(adapter, "RGBA8_UNORM", "BGRA8_UNORM"), not_adapter),
            ("different extent", changed(adapter, "800x600", "1280x720"), wrong_adapter),
            ("different buffer count", changed(adapter, "buffers 2", "buffers 3"), wrong_adapter),
            ("zero descriptor stride", changed(adapter, "stride 32", "stride 0"), not_adapter),
            ("truncated adapter", changed(adapter, ", completed fence 0", ""), not_adapter),
            ("text after adapter", changed(adapter, "completed fence 0", "completed fence 0 device removed"), not_adapter),
            ("submission before startup", changed(adapter, "completed fence 0", "completed fence 1"), not_adapter),
            ("incomplete shutdown fence", changed(shutdown, "17/17", "16/17"), wrong_shutdown),
            ("missing submission", changed(shutdown, "17/17", "16/16"), wrong_shutdown),
            ("extra submission", changed(shutdown, "17/17", "18/18"), wrong_shutdown),
            ("live device reference", changed(shutdown, "references 0", "references 1"), wrong_shutdown),
            ("truncated shutdown", changed(shutdown, ", device references 0", ""), wrong_shutdown),
            ("warning before DEVICE", [*valid[:3], warning, *valid[3:]], "expected DEVICE"),
            ("error between cases", [*valid[:following], error, *valid[following:]], "expected CASE"),
            ("warning that ends like an image record",
             [*valid[:following], f"{warning} 0 pixels matched", *valid[following:]], "expected CASE"),
            ("warning before shutdown", [*valid[:-2], warning, shutdown, passed], wrong_shutdown),
            ("error after shutdown", [*valid[:-1], error, passed], "expected PASS"),
            ("wrong native work", self.edit(valid, "distinct-replacement", "MESHES", lambda ids: [1]),
             "distinct-replacement: wrong native mesh IDs"),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, reason):
                self.read(log, "d3d12", "check", 3)

    def test_schema_3_checks_without_the_layer_record_reject_every_direct3d12_message(self):
        for backend in ("vulkan", "d3d12"):
            *body, passed = self.grid_check(backend)
            self.assertEqual(len(self.read([*body, passed], backend, "check", 3, "small").cases["small"].rows), 2)
            for message in self.messages:
                for row in (message, f"{message} 0 pixels matched"):
                    with self.subTest(backend=backend, row=row):
                        with self.assertRaisesRegex(ValueError, "expected PASS with 0 fields, got Direct3D 12 "):
                            self.read([*body, row, passed], backend, "check", 3, "small")

    def test_schemas_1_and_2_keep_their_verdicts_on_direct3d12_messages(self):
        for backend in ("vulkan", "d3d12"):
            *body, passed = self.grid_check(backend)
            for schema in (1, 2):
                original = self.read([*body, passed], backend, "check", schema, "small")
                self.assertEqual(len(original.cases["small"].rows), 2)
                for message in self.messages:
                    with self.subTest(backend=backend, schema=schema, message=message):
                        ending = f"{message} 0 pixels matched"
                        self.assertEqual(self.read([*body, ending, passed], backend, "check", schema, "small"), original)
                        with self.assertRaisesRegex(ValueError, "expected PASS with 0 fields, got Direct3D 12 "):
                            self.read([*body, message, passed], backend, "check", schema, "small")

    def test_only_schema_3_accepts_the_layer_records_of_a_direct3d12_grid_check(self):
        plain = self.grid_check("d3d12")
        debug = self.with_debug_layer(plain, "1280x720", "3/3")
        expected = self.read(plain, "d3d12", "check", 3, "small")
        self.assertEqual(self.read(debug, "d3d12", "check", 3, "small"), expected)
        for schema in (1, 2):
            with self.subTest(schema=schema):
                self.assertEqual(self.read(plain, "d3d12", "check", schema, "small"), expected)
                with self.assertRaisesRegex(ValueError, "expected DEVICE with 7 fields, got Direct3D 12 debug layer"):
                    self.read(debug, "d3d12", "check", schema, "small")

    def test_direct3d12_diagnostics_are_rejected_outside_schema_3_direct3d12_checks(self):
        for backend, mode, schema in (("d3d12", "check", 2), ("vulkan", "check", 3),
                                      ("d3d12", "normal", 3), ("d3d12", "serialized", 3), ("d3d12", "throughput", 3)):
            plain = self.log(backend, mode)
            with self.subTest(backend=backend, mode=mode, schema=schema):
                self.read(plain, backend, mode, schema)
                with self.assertRaisesRegex(ValueError, "expected DEVICE"):
                    self.read(self.with_debug_layer(plain), backend, mode, schema)
                with self.assertRaisesRegex(ValueError, "expected PASS"):
                    self.read([*plain[:-1], self.debug_shutdown, plain[-1]], backend, mode, schema)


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


def statistics_of(*intervals):
    return {f"{interval}.{stat}" for interval in intervals for stat in ("median", "p95", "p99")}


def m12_keys():
    metrics = {"normal": statistics_of("cpu", "frame"), "serialized": statistics_of("cpu", "completed_frame"),
               "throughput": statistics_of("cpu") | {"completed_ms_per_frame"}}
    uncertainty = {"normal": {"frame.p95", "frame.p99"}, "serialized": {"completed_frame.median", "cpu.median"},
                   "throughput": {"completed_ms_per_frame"}}
    keys = {f"{backend}/{mode}/{case}/{metric}": metric in uncertainty[mode]
            for backend in ("vulkan", "d3d12") for mode in metrics for case in ORDINARY_CASES | DISTINCT_CASES
            for metric in metrics[mode]}
    for backend in ("vulkan", "d3d12"):
        keys[f"{backend}/normal/upload/upload_ms"] = False
        for mode in metrics:
            for case in DISTINCT_CASES:
                for metric in statistics_of("mesh_validation", "recording"):
                    keys[f"{backend}/{mode}/{case}/{metric}"] = (mode, metric) == ("serialized", "recording.median")
    return keys


class PinnedMetricsTest(unittest.TestCase):
    def test_the_pinned_file_holds_the_approved_1274_metrics_and_342_uncertainty_checks(self):
        keys = m12_keys()
        self.assertEqual((len(keys), sum(keys.values())), (1274, 342))
        self.assertEqual({mode: sum(blocks for key, blocks in keys.items() if f"/{mode}/" in key)
                          for mode in ("normal", "serialized", "throughput")},
                         {"normal": 132, "serialized": 144, "throughput": 66})
        self.assertEqual(pinned_metrics(PINNED_FILE), keys)

    def test_an_edited_key_list_is_rejected(self):
        lines = PINNED_FILE.read_text(encoding="utf-8").splitlines()
        with TemporaryDirectory() as directory:
            path = Path(directory) / "metrics.tsv"
            for fault, changed in (
                ("added", [*lines, "vulkan/normal/new/cpu.median\treported"]), ("missing", lines[1:]),
                ("substituted", ["vulkan/normal/new/cpu.median\treported", *lines[1:]]),
                ("duplicate", [lines[0], *lines]),
                ("other role", [line.replace("\tblocks", "\treported") for line in lines]),
            ):
                path.write_text("\n".join([*changed, ""]), encoding="utf-8")
                with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, "changed M12 metric keys"):
                    pinned_metrics(path)


class M12VerdictTest(unittest.TestCase):
    blocks = ("comparison", "repeat")
    every_frame = range(100)

    def evidence(self, scope, *changes, refresh="60/1"):
        runs, unchanged = {}, {}
        for launch in launches(M12_PLAN):
            if launch.mode == "check" or not f"{launch.backend}/{launch.mode}/".startswith(scope):
                continue
            cases = {}
            for name in workloads(launch.selection, launch.reverse):
                wanted = [(interval, ms, frames) for where, interval, ms, frames in changes if where(launch, name)]
                kind = launch.backend, launch.mode, launch.selection == "distinct"
                if wanted or kind not in unchanged:
                    case = self.case(*kind, wanted)
                    if not wanted:
                        unchanged[kind] = case
                cases[name] = case if wanted else unchanged[kind]
            runs[launch] = Measurement(("Test GPU", "", "2", "1", "1000000", "1", refresh), 1_000_000,
                                       (0, 0, 0, 500), (200, 300), cases)
        return runs

    @staticmethod
    def case(backend, mode, distinct, changes):
        rows = []
        for number in range(100):
            row = {"cpu": 1000, "slot": 10, "blocked": 0, "acquire": -1 if backend == "d3d12" else 20, "submit": 50,
                   "present": 300, "drain": 40, "foreground": True, "frame": 16_667 if mode == "normal" else 3000}
            if distinct:
                row.update(mesh_validation=100, recording=200)
            for interval, ms, frames in changes:
                if number in frames:
                    row[interval] += round(ms * 1000)
                    if mode != "normal" and interval != "frame":
                        row["frame"] += round(ms * 1000)
            row["completed_frame"] = row["frame"] + row["drain"]
            rows.append(row)
        return Case("fixed", rows, sum(row["frame"] for row in rows) + 40, 40)

    @staticmethod
    def on(case, side="candidate", blocks=blocks, pairs=range(1, 11)):
        return lambda launch, name: (name == case and launch.side == side and launch.pair in pairs
                                     and launch.block in (("calibration",) if side == "calibration" else blocks))

    def graded(self, scope, *changes, refresh="60/1", same_revision=False, edit=None):
        runs = self.evidence(scope, *changes, refresh=refresh)
        if edit:
            edit(runs)
        pinned = {key: blocks for key, blocks in pinned_metrics(PINNED_FILE).items() if key.startswith(scope)}
        return grade(runs, calibrate(runs), allow_gain=not same_revision, same_revision=same_revision, pinned=pinned)

    def assert_blocked(self, report, verdict, expected):
        self.assertEqual(report["verdict"], verdict)
        self.assertEqual({(row["backend"], row["mode"], row["case"], row["metric"]): row["result"]
                          for row in report["blocking"]}, expected)

    def results(self, report, case):
        return {row["metric"]: row["result"] for row in report["decisions"] if row["case"] == case}

    def test_unchanged_work_passes_every_metric_on_both_backends(self):
        report = self.graded("")
        self.assert_blocked(report, "pass", {})
        self.assertEqual({"/".join(row[field] for field in ("backend", "mode", "case", "metric")): row["result"]
                          for row in report["decisions"]}, dict.fromkeys(m12_keys(), "within-band"))

    def test_a_cpu_delay_hidden_by_paced_frames_is_a_regression(self):
        report = self.graded("vulkan/normal/", (lambda launch, name: launch.side == "candidate", "cpu", 3,
                                                self.every_frame))
        self.assert_blocked(report, "regression", {
            ("vulkan", "normal", case, metric): "regression"
            for case in ORDINARY_CASES | DISTINCT_CASES for metric in statistics_of("cpu")})
        self.assertEqual({m12_keys()["/".join(list(row.values())[:4])] for row in report["blocking"]}, {False})

    def test_a_delay_in_the_slowest_serialized_frames_is_a_regression(self):
        report = self.graded("d3d12/serialized/", (self.on("small"), "cpu", 5, range(90, 100)))
        self.assert_blocked(report, "regression", {
            ("d3d12", "serialized", "small", metric): "regression"
            for metric in ("cpu.p95", "cpu.p99", "completed_frame.p95", "completed_frame.p99")})

    def test_one_long_frame_per_launch_blocks_although_every_metric_stays_within_its_band(self):
        slow = (self.on("large"), "frame", 10, [50])
        report = self.graded("d3d12/normal/", slow)
        self.assert_blocked(report, "regression", {("d3d12", "normal", "large", "long_frames"): "regression"})
        self.assertEqual({row["result"] for row in report["decisions"]}, {"within-band"})
        frames = next(row["frames"] for row in report["long_frames"] if row["case"] == "large")
        self.assertEqual((frames["comparison/baseline"], frames["comparison/candidate"], frames["repeat/candidate"]),
                         (0, 10, 10))
        one_block = (self.on("large", blocks=("repeat",), pairs=[4]), "frame", 10, [50])
        self.assert_blocked(self.graded("d3d12/normal/", one_block), "inconclusive",
                            {("d3d12", "normal", "large", "long_frames"): "inconclusive"})
        as_slow_before = (self.on("large", side="baseline"), "frame", 10, [50])
        self.assert_blocked(self.graded("d3d12/normal/", slow, as_slow_before), "pass", {})
        fewer = self.graded("d3d12/normal/", as_slow_before)
        self.assert_blocked(fewer, "pass", {})
        self.assertEqual({row["result"] for row in fewer["long_frames"]}, {"within-band"})

    def test_same_source_controls_reject_more_long_frames_in_either_build(self):
        def slow(side, blocks=self.blocks):
            return self.on("large", side=side, blocks=blocks), "frame", 10, [50]

        for fault, changes, result in (
            ("second build", [slow("candidate")], "repeated-difference"),
            ("first build", [slow("baseline")], "repeated-difference"),
            ("second build in one block", [slow("candidate", ("comparison",))], "inconclusive"),
            ("first build in one block", [slow("baseline", ("repeat",))], "inconclusive"),
            ("each build in one block", [slow("candidate", ("comparison",)), slow("baseline", ("repeat",))], "inconclusive"),
        ):
            with self.subTest(fault=fault):
                self.assert_blocked(self.graded("d3d12/normal/", *changes, same_revision=True), "rejected",
                                    {("d3d12", "normal", "large", "long_frames"): result})
        both = self.graded("d3d12/normal/", slow("candidate"), slow("baseline"), same_revision=True)
        self.assert_blocked(both, "pass", {})

    def test_long_frames_exceed_one_and_a_half_refresh_periods_at_the_recorded_rate(self):
        for refresh, added_ms, verdict in (
            ("60/1", 25 - 16.667, "pass"), ("60/1", 25.001 - 16.667, "regression"),
            ("50/1", 30 - 16.667, "pass"), ("50/1", 30.001 - 16.667, "regression"),
            ("60000/1001", 25.025 - 16.667, "pass"), ("60000/1001", 25.026 - 16.667, "regression"),
        ):
            with self.subTest(refresh=refresh, added_ms=added_ms):
                report = self.graded("vulkan/normal/", (self.on("small"), "frame", added_ms, [0]), refresh=refresh)
                self.assertEqual(report["verdict"], verdict)

    def test_a_repeated_slowdown_outside_the_uncertainty_checks_blocks_despite_an_unstable_control(self):
        report = self.graded("d3d12/throughput/",
                             (self.on("distinct-100-forward", side="calibration"), "recording", 2, range(97, 100)),
                             (self.on("distinct-100-forward"), "recording", 4, range(97, 100)))
        slow = next(row for row in report["decisions"]
                    if (row["case"], row["metric"]) == ("distinct-100-forward", "recording.p99"))
        self.assertTrue(slow["calibration_unstable"])
        self.assert_blocked(report, "regression",
                            {("d3d12", "throughput", "distinct-100-forward", "recording.p99"): "regression"})

    def test_a_slowdown_repeats_when_eight_of_ten_pairs_exceed_the_limit_in_both_blocks(self):
        medians = {("vulkan", "serialized", "small", metric): "inconclusive"
                   for metric in ("cpu.median", "completed_frame.median")}
        for pairs, verdict, blocking in (
            (range(1, 9), "regression", {("vulkan", "serialized", "small", metric): "regression"
                                         for metric in statistics_of("cpu", "completed_frame")}),
            (range(1, 8), "inconclusive", medians),
        ):
            with self.subTest(pairs=len(pairs)):
                report = self.graded("vulkan/serialized/", (self.on("small", pairs=pairs), "cpu", 1, self.every_frame))
                self.assert_blocked(report, verdict, blocking)

    def test_an_unstable_control_blocks_only_the_uncertainty_checks(self):
        report = self.graded("vulkan/serialized/", (self.on("small", side="calibration"), "cpu", 2, self.every_frame))
        self.assertEqual(self.results(report, "small"),
                         dict.fromkeys(statistics_of("cpu", "completed_frame"), "inconclusive"))
        self.assert_blocked(report, "inconclusive", {("vulkan", "serialized", "small", metric): "inconclusive"
                                                     for metric in ("cpu.median", "completed_frame.median")})

    def test_uncertainty_elsewhere_is_reported_without_blocking_or_claiming_a_gain(self):
        report = self.graded("vulkan/normal/",
                             (self.on("small", side="calibration", pairs=(1, 2, 3)), "cpu", 2, self.every_frame),
                             (self.on("small"), "cpu", -0.9, self.every_frame),
                             (self.on("large", blocks=("repeat",)), "cpu", 1, self.every_frame))
        self.assert_blocked(report, "pass", {})
        for case in ("small", "large"):
            results = self.results(report, case)
            self.assertEqual({results[metric] for metric in statistics_of("cpu")}, {"inconclusive"})

    def test_an_uneven_gain_shows_no_slowdown_only_with_a_stable_control_and_a_gain_in_every_pair(self):
        key = ("d3d12", "throughput", "small", "completed_ms_per_frame")
        steady = [(self.on("small"), "frame", -1, self.every_frame)]
        uneven = [(self.on("small", pairs=[pair]), "frame", -0.24 * pair, self.every_frame) for pair in range(1, 11)]
        small_gain = [(self.on("small", pairs=[1]), "frame", -0.05, self.every_frame), *uneven[1:]]
        contradictory = [(self.on("small", pairs=range(1, 10)), "frame", -1, self.every_frame),
                         (self.on("small", pairs=[10]), "frame", 0.05, self.every_frame)]
        unstable = [(self.on("small", side="calibration"), "frame", 0.7, self.every_frame),
                    (self.on("small", side="baseline"), "frame", 10, self.every_frame),
                    *((self.on("small", pairs=[pair]), "frame", 10 - 0.9 * pair, self.every_frame) for pair in range(1, 11))]
        for case, changes, result, verdict in (
            ("steady gain", steady, "improvement", "pass"), ("uneven gain", uneven, "no-slowdown", "pass"),
            ("slower pair", contradictory, "inconclusive", "inconclusive"),
            ("pair faster by less than the limit", small_gain, "inconclusive", "inconclusive"),
            ("unstable control", unstable, "inconclusive", "inconclusive"),
        ):
            with self.subTest(case=case):
                report = self.graded("d3d12/throughput/", *changes)
                self.assertEqual(self.results(report, "small")["completed_ms_per_frame"], result)
                self.assert_blocked(report, verdict, {key: result} if verdict != "pass" else {})

    def test_same_source_controls_reject_differences_in_either_direction(self):
        everywhere = statistics_of("cpu", "completed_frame")
        medians = ("cpu.median", "completed_frame.median")
        for fault, changes, expected in (
            ("candidate build slower", [(self.on("small"), "cpu", 1, self.every_frame)],
             dict.fromkeys(everywhere, "repeated-difference")),
            ("candidate build faster", [(self.on("small"), "cpu", -0.5, self.every_frame)],
             dict.fromkeys(everywhere, "repeated-difference")),
            ("candidate build faster only in the tail",
             [(lambda launch, name: name == "small" and launch.side != "candidate", "cpu", 1, range(90, 100))],
             dict.fromkeys(everywhere - set(medians), "repeated-difference")),
            ("one block below its band", [(self.on("small", blocks=("repeat",)), "cpu", -0.5, self.every_frame)],
             dict.fromkeys(medians, "inconclusive")),
            ("one block above its band", [(self.on("small", blocks=("comparison",)), "cpu", 0.5, self.every_frame)],
             dict.fromkeys(medians, "inconclusive")),
            ("unstable control", [(self.on("small", side="calibration"), "cpu", 2, self.every_frame)],
             dict.fromkeys(medians, "inconclusive")),
        ):
            with self.subTest(fault=fault):
                report = self.graded("d3d12/serialized/", *changes, same_revision=True)
                self.assert_blocked(report, "rejected", {("d3d12", "serialized", "small", metric): result
                                                         for metric, result in expected.items()})
        accepted = self.graded("d3d12/serialized/", same_revision=True)
        self.assert_blocked(accepted, "pass", {})

    def test_changed_metric_keys_are_rejected(self):
        def rename(run, old, new):
            run.cases[new] = run.cases.pop(old)

        def each(selection, change):
            def edit(runs):
                for launch, run in runs.items():
                    if launch.selection == selection:
                        change(run)
            return edit

        for fault, edit, reason in (
            ("missing", each("small", lambda run: run.cases.clear()), "6 missing metric keys"),
            ("added", each("small", lambda run: run.cases.update(tiny=run.cases["small"])), "6 unexpected metric keys"),
            ("substituted", each("small", lambda run: rename(run, "small", "tiny")), "6 missing metric keys"),
            ("duplicate", each("large", lambda run: run.cases.update(small=run.cases["large"])),
             "duplicate metric key vulkan/serialized/small/cpu.median"),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, reason):
                self.graded("vulkan/serialized/", edit=edit)

    def test_a_confirmation_never_clears_the_original_uncertainty(self):
        findings = [{"backend": "vulkan", "mode": "normal", "case": case, "metric": metric, "result": "inconclusive"}
                    for case, metric in (("small", "frame.p99"), ("large", "long_frames"))]
        faster = (self.on("small"), "frame", -3, self.every_frame)
        slower = (self.on("small"), "frame", 3, self.every_frame)
        for changes, shows, verdict, frame in (((faster,), "pass", "inconclusive", "faster-in-both-blocks"),
                                               ((slower,), "regression", "regression", "regression")):
            with self.subTest(shows=shows):
                report = confirmation_report(self.graded("vulkan/normal/", *changes), "d" * 32, findings)
                self.assertEqual((report["verdict"], report["confirmation"]["shows"]), (verdict, shows))
                self.assertEqual([(row["case"], row["metric"], row["original"], row["confirmation"])
                                  for row in report["confirmation"]["findings"]],
                                 [("small", "frame.p99", "inconclusive", frame),
                                  ("large", "long_frames", "inconclusive", "within-band")])
                self.assertNotIn("improvement", json.dumps(report))


def drawn_meshes(name):
    if name.endswith("-clear"):
        return []
    if name == "distinct-replacement":
        return [1001]
    if name == "distinct-pending":
        return [*range(1, 1001)]
    _, count, direction = name.split("-")
    slots = DistinctClockTest.slots[int(count)]
    return (slots if direction == "forward" else slots[::-1]) * (1000 // int(count))


def saved_log(launch, identity, nonce, tick, cpu, refresh):
    checking, waits = launch.mode == "check", launch.mode in ("check", "serialized")
    paced, distinct = launch.mode in ("check", "normal"), launch.selection == "distinct"
    renderer, presentations, acquire = {
        "vulkan": ("Vulkan Test GPU B8G8R8A8_UNORM", ("immediate", "fifo"), 2),
        "d3d12": ("Direct3D 12 Test GPU DXGI_FORMAT_R8G8B8A8_UNORM", ("sync-0-tearing", "sync-1"), -1),
    }[launch.backend]
    uploads = {"distinct": 1000, "upload": 8}.get(launch.selection, 1)
    mesh_bytes = {"small": 1071036, "large": 68175780, "upload": 1071036}.get(launch.selection, 104)
    cases = workloads(launch.selection, launch.reverse, checking)
    width, height = next(iter(cases.values())).size
    rows = [("RUN", 3, identity, nonce, launch.mode, 15, 1, 42),
            ("DEVICE", f"{renderer} {width}x{height}", presentations[paced], 2, 1, 1_000_000, 1, refresh),
            ("SETUP", 10, 20, 30, 40, uploads, mesh_bytes * uploads)]
    if distinct and checking:
        rows.append(("ALLOCATED", *range(1, 1001)))
    submitted = drains = 0
    for name, work in cases.items():
        view = 7316689863972460639 if "-sparse-" in name else 2187787880115451023
        inputs = work.fingerprint or f"173:{view}:1:2:3:4"
        camera = inputs.split(":")[1 if launch.selection in ("quads", "distinct") else 3]
        images = len(work.images) if checking else 0
        draws, instances = len(work.instance_batches), sum(work.instance_batches)
        rows.append(("CASE", name, inputs, images))
        if not checking:
            submitted += 15
            drains += 15 if waits else 1
        began, encoded = tick, []
        for number in range(1, (images or 1) + 1):
            submitted += 1
            drains += waits
            start, queued = tick + 10, tick + 10 + cpu
            shown = start + 16_667 if paced else queued + 2000
            waited = (shown + 1, shown + 41) if waits else (0, 0)
            rows += [
                ("FRAME", number, shown - start, cpu, 1, 0, acquire, 3, 4, waited[1] - waited[0], draws, instances,
                 work.indices * instances, work.signature if checking else 14695981039346656037, submitted,
                 submitted if waits else submitted - 1, drains, "true"),
                ("CLOCK", start, start, queued, shown, *waited),
                ("API", start, start, start, queued, queued, shown, camera),
            ]
            encoded.append(("ENCODE", queued + 10, queued + 110, queued + 200, queued + 400))
            tick = max(shown, waited[1]) + 10
        drains += not waits
        ended, drain, *final_wait = {"normal": (tick, 0, tick + 1, tick + 9),
                                     "throughput": (tick + 40, 40, tick, tick + 40)}.get(launch.mode, (tick, 0, 0, 0))
        rows.append(("END", ended - began, drain, submitted, submitted, drains, began, ended, *final_wait))
        if distinct:
            rows += encoded
            if checking:
                rows.append(("MESHES", *drawn_meshes(name)))
            if name == "distinct-pending":
                rows.append(("RETIRED", 1, 1001))
        tick = ended + 20
    rows += [("MEMORY", 200, 300), ("PASS",)]
    return "".join("\t".join(map(str, row)) + "\n" for row in rows)


class ConfirmationEvidenceTest(unittest.TestCase):
    host = {"os": {"Version": "10.0.26200", "OSArchitecture": "64-bit"},
            "cpu": [{"Name": "CPU", "NumberOfCores": 8, "NumberOfLogicalProcessors": 8, "LoadPercentage": 5}],
            "gpu": [{"Name": "GPU", "DriverVersion": "1.2", "CurrentHorizontalResolution": 1920,
                     "CurrentVerticalResolution": 1080, "CurrentRefreshRate": 60}],
            "power": "Power Scheme GUID: 381b4222-f694-41f0-9685-ff5bb260df2e  (Balanced)"}

    @classmethod
    def setUpClass(cls):
        directory = Path(cls.enterClassContext(TemporaryDirectory())).resolve()
        cls.original = directory / "original"
        cls.confirmation = cls.original / "confirmations/d3d12-serialized"
        support = directory / "support"
        shutil.copytree(WORKSPACE / "verification/compare", support / "verification/compare",
                        ignore=shutil.ignore_patterns("__pycache__"))
        cls.enterClassContext(patch("compare.runner.SUPPORT", support))
        for settings in ("M12_SETTINGS", "FULL_SETTINGS"):
            cls.enterClassContext(patch.dict(f"compare.runner.{settings}", samples=1))
        oracle = cls.save_images(directory)
        for owner in (cls.original, support / "verification/compare"):
            cls.write(owner / "rgb-hashes.json", oracle)
        sources, files = current_sources(), complete_files("quad", "grid", "distinct")
        cls.builds = {side: save_build(cls.original, side, M12_PLAN, f"{M12_PLAN[side]}-{digit * 32}", sources, files)[1]
                      for side, digit in (("baseline", "1"), ("candidate", "2"))}
        cls.plan = {**M12_PLAN, "samples": 1, "driver_adapters": {"baseline": "light by shader", "candidate": "light by shader"}}
        cls.save_run(cls.original, cls.plan, 1, "2026-12-01T10:00:00+00:00", "2026-12-01T14:00:00+00:00")
        cls.confirm("d3d12", "serialized", 3000)

    @staticmethod
    def write(path, value):
        path.write_text(json.dumps(value), encoding="utf-8")

    @classmethod
    def save_images(cls, directory):
        color = DistinctClockTest.reference
        pictures = {"clear": DistinctClockTest.bmp(800, 600, DistinctClockTest.clear),
                    "replacement": DistinctClockTest.replacement(),
                    (800, 600): DistinctClockTest.bmp(800, 600, color), (1280, 720): DistinctClockTest.bmp(1280, 720, color)}
        for number, (kind, contents) in enumerate(pictures.items()):
            pictures[kind] = directory / f"{number}.bmp"
            pictures[kind].write_bytes(contents)
        hashes = {size: sha256(bytes(color) * (size[0] * size[1])).hexdigest() for size in ((800, 600), (1280, 720))}
        oracle = {}
        for launch in launches(M12_PLAN):
            if launch.mode != "check":
                continue
            images = cls.original / launch.images
            images.mkdir(parents=True, exist_ok=True)
            for work in workloads(launch.selection, launch.reverse, True).values():
                for file, expected in work.images:
                    kind = {"clear.bmp": "clear", "replacement.bmp": "replacement"}.get(file.split("-")[-1], work.size)
                    (images / file).hardlink_to(pictures[kind])
                    if expected.endswith(".bmp"):
                        oracle[expected] = hashes[work.size]
        return oracle

    @classmethod
    def confirm(cls, backend, mode, clock, refresh="60/1"):
        plan = confirmation_plan(cls.original, cls.plan, backend, mode, f"{clock:032x}", "Repeat the blocks")
        root = cls.original / "confirmations" / f"{backend}-{mode}"
        cls.save_run(root, plan, clock, "2026-12-02T09:00:00+00:00", "2026-12-02T10:00:00+00:00", refresh)
        return root

    @classmethod
    def save_run(cls, root, plan, clock, started, finished, refresh="60/1"):
        root.mkdir(parents=True, exist_ok=True)
        run = {"run_id": plan["run_id"]}
        cls.write(root / "plan.json", plan)
        cls.write(root / "host.json", {**run, "python": "3.12", "jacket": "0.47.0", "started": started, "initial": cls.host,
                                       "timing_environment": {"VK_LOADER_LAYERS_DISABLE": "~all~"}})

        def snapshot(phase):
            cls.write(root / f"{phase}-host.json",
                      {**run, "utc": finished, "host": cls.host, "monotonic_ns": clock * 1_000_000_000})

        receipts, controls, block = [], {}, None
        for launch in launches(plan):
            if launch.block != block:
                if block == "calibration":
                    cls.write(root / "calibration.json", {
                        **run, "published_ns": clock * 1_000_000_000, "limits": calibrate(controls),
                        "distinct_limits": contrast_limits(controls)})
                    clock += 1
                block = launch.block
                snapshot(block)
                clock += 1
            build, nonce = cls.builds[build_side(launch)], f"{clock:032x}"
            slower = "confirms" not in plan and (launch.block, launch.mode, launch.side, launch.selection) == (
                "repeat", "serialized", "candidate", "small")
            log = saved_log(launch, build["identity"], nonce, clock * 1_000_000 + 1000, 2000 if slower else 1000, refresh)
            path = root / launch.log
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(log.encode())
            receipt = {
                "log": launch.log, "pid": 42, "nonce": nonce, "exit": 0, "log_sha256": digest(path),
                "binary_sha256": build["artifacts"][launch.backend][f"build/{launch.driver}-{launch.backend}.exe"],
                "started_ns": clock * 1_000_000_000, "finished_ns": clock * 1_000_000_000 + 900_000_000,
                "command": launch_command(cls.original, plan, launch, nonce),
            }
            if block == "calibration":
                controls[launch] = read_launch(root, plan, launch, receipt, build, {})
            receipts.append(json.dumps(receipt))
            clock += 1
        snapshot("finish")
        (root / "launches.jsonl").write_text("\n".join([*receipts, ""]), encoding="utf-8", newline="\n")
        if "confirms" not in plan or plan["confirms"]["mode"] == "normal":
            save_redraw(root, plan)

    def swap(self, before, after):
        def change(text):
            self.assertIn(before, text)
            return text.replace(before, after, 1)
        return change

    def assert_rejected(self, reason, changes):
        saved = {path: path.read_bytes() for path in changes}
        try:
            for path, change in changes.items():
                path.write_bytes(change(saved[path].decode()).encode())
            with self.assertRaisesRegex(ValueError, reason):
                replay(self.confirmation)
        finally:
            for path, contents in saved.items():
                path.write_bytes(contents)

    def test_a_clean_confirmation_shows_a_pass_and_stays_inconclusive(self):
        report = replay(self.confirmation)
        self.assertEqual((report["verdict"], report["launches"]), ("inconclusive", 300))
        confirmation = report["confirmation"]
        self.assertEqual([confirmation[field] for field in ("original_run", "backend", "mode", "shows")],
                         [self.plan["run_id"], "d3d12", "serialized", "pass"])
        self.assertCountEqual(confirmation["findings"], [
            {"case": "small", "metric": metric, "original": "inconclusive", "confirmation": "within-band"}
            for metric in ("cpu.median", "completed_frame.median")])

    def test_partial_chosen_and_reused_launches_are_rejected(self):
        receipts = self.confirmation / "launches.jsonl"
        original = (self.original / "launches.jsonl").read_text(encoding="utf-8").splitlines(keepends=True)
        first = next(line for line in original if '"logs/calibration/d3d12/serialized/1-baseline-quads.tsv"' in line)
        for fault, change, reason in (
            ("last launch missing", lambda lines: lines[:-1], "expected 300, got 299"),
            ("second pair in place of the first", lambda lines: [*lines[10:20], *lines[10:]],
             "missing or out-of-order launch receipt"),
            ("launch of the original run", lambda lines: [first, *lines[1:]], "reuses launches of its original run"),
        ):
            with self.subTest(fault=fault):
                self.assert_rejected(reason, {receipts: lambda text: "".join(change(text.splitlines(keepends=True)))})

    def test_a_confirmation_stays_linked_to_the_unchanged_original_run(self):
        baseline, candidate = (self.original / side for side in ("baseline", "candidate"))
        log, shader, edited = "shaders-vulkan.log", "build/shaders/mesh.vert.spv", sha256(b"edited").hexdigest()
        for fault, changes in (
            ("another candidate", {self.confirmation / "plan.json": self.swap("b" * 40, "9" * 40)}),
            ("another compiler", {self.original / "host.json": self.swap("0.47.0", "0.48.0")}),
            ("another redraw record", {self.original / "redraw.json": self.swap('"refresh_hz": 60', '"refresh_hz": 60.5')}),
            *((f"another {phase} time", {self.original / f"{phase}-host.json": self.swap("T14:00", "T15:00")})
              for phase in ("checks", "calibration", "comparison", "repeat", "finish")),
            ("another build log of the baseline", {
                baseline / log: lambda _: "edited",
                baseline / "build.json": self.swap(self.builds["baseline"]["build_logs"][log], edited)}),
            ("another shader of the candidate", {
                candidate / "source" / shader: lambda _: "edited",
                candidate / "build.json": self.swap(self.builds["candidate"]["artifacts"]["vulkan"][shader], edited)}),
        ):
            with self.subTest(fault=fault):
                self.assert_rejected("does not match the evidence, revisions, inputs or rules", changes)

    def test_a_confirmation_follows_its_original_run_on_the_same_host_and_device(self):
        phases = ("host", "calibration-host", "comparison-host", "repeat-host", "finish-host")
        self.assert_rejected("different host or display setup", {
            self.confirmation / f"{phase}.json": self.swap('"DriverVersion": "1.2"', '"DriverVersion": "1.3"')
            for phase in phases})
        self.assert_rejected("started before its original run finished",
                             {self.confirmation / "host.json": self.swap("2026-12-02T09", "2026-12-01T13")})
        root = self.confirm("vulkan", "serialized", 9000, refresh="59/1")
        self.addCleanup(shutil.rmtree, root)
        with self.assertRaisesRegex(ValueError, "device, display or presentation settings changed"):
            replay(root)

    def test_a_run_with_a_repeated_slowdown_cannot_be_confirmed(self):
        receipts, changes = self.original / "launches.jsonl", {}
        slowed = receipts.read_text(encoding="utf-8")
        for launch, line in zip(launches(self.plan), slowed.splitlines()):
            if (launch.block, launch.backend, launch.mode, launch.side, launch.selection) == (
                    "comparison", "vulkan", "serialized", "candidate", "small"):
                receipt = json.loads(line)
                log = saved_log(launch, self.builds["candidate"]["identity"], receipt["nonce"],
                                receipt["started_ns"] // 1000 + 1000, 2000, "60/1")
                slowed = slowed.replace(receipt["log_sha256"], sha256(log.encode()).hexdigest())
                changes[self.original / launch.log] = lambda _, log=log: log
        self.assert_rejected("the original comparison is regression", {
            **changes, receipts: lambda _: slowed,
            self.confirmation / "plan.json": self.swap(digest(receipts), sha256(slowed.encode()).hexdigest())})

    def test_a_file_among_the_confirmations_is_rejected(self):
        stray = self.confirmation.with_name("vulkan-normal")
        stray.touch()
        self.addCleanup(stray.unlink)
        with self.assertRaisesRegex(ValueError, "unexpected entries in confirmations: vulkan-normal"):
            replay(self.confirmation)

    def test_only_one_confirmation_of_a_blocking_uncertainty_counts(self):
        second = self.confirmation.with_name("d3d12-serialized-2")
        shutil.copytree(self.confirmation, second)
        try:
            for root, reason in ((second, "confirmations/d3d12-serialized, once per API and mode"),
                                 (self.confirmation, "unexpected entries in confirmations: d3d12-serialized-2")):
                with self.subTest(root=root.name), self.assertRaisesRegex(ValueError, reason):
                    replay(root)
        finally:
            shutil.rmtree(second)
        certain = self.confirm("d3d12", "normal", 9000)
        self.addCleanup(shutil.rmtree, certain)
        with self.assertRaisesRegex(ValueError, "d3d12 normal has no blocking uncertainty to confirm"):
            replay(certain)

    def test_ambiguous_json_is_rejected(self):
        plan, calibration = self.confirmation / "plan.json", self.confirmation / "calibration.json"
        for fault, changes, reason in (
            ("repeated plan field", {plan: self.swap('"pairs": 10', '"pairs": 5, "pairs": 10')}, "duplicate names"),
            ("repeated limits", {calibration: self.swap('"limits": {', '"limits": {}, "limits": {')}, "duplicate names"),
            ("number as a flag", {calibration: self.swap('"calibration_unstable": false', '"calibration_unstable": 0')},
             "calibration bands differ from the saved controls"),
            ("flag as a limit", {calibration: self.swap('"noise_ms": 0.0', '"noise_ms": false')},
             "calibration bands differ from the saved controls"),
            ("flag as a distinct limit", {calibration: self.swap('"p80_ms": 0.0', '"p80_ms": false')},
             "distinct calibration bands differ from the saved controls"),
        ):
            with self.subTest(fault=fault):
                self.assert_rejected(reason, changes)


if __name__ == "__main__":
    unittest.main()
