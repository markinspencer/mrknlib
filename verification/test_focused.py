from dataclasses import replace
from hashlib import sha256
from itertools import product
import json
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory
from threading import Event
import unittest
from unittest.mock import patch

from compare.bus import Bus, bus_log, read_bus, record_bus
from compare.evidence import Case, Launch, launches
from compare.focused import (RUNS, WORKLOADS, FocusedLaunch, focused_bands, focused_report, focused_section, launch_costs,
                             opt_in_costs, pinned_metrics, plan_metrics, read_focused_launch)
from compare.metadata import build_commands, build_side
from compare.native import mesh_draws
from compare.placement import (PlacementLaunch, check_placement, placement_launches, placement_report, placement_section)
from compare.runner import confirmation_plan, replay, validate_plan, written_report
from compare.scenes import FOCUSED_SCENES, check_focused_images, detail_range
from test_comparison import save_redraw
from test_startup import (D3D12, D3D12_MESHES, MILLISECOND, ROOT, SECOND, VULKAN, checkout_sources, save_builds, save_json,
                          save_launch, save_run, staged, write_bmp)


FIRST, LATER = (12, 93, 221), (13, 93, 221)
PLAN = {"schema": 4, "profile": "focused", "run_id": "c" * 32, "baseline": "5f35e98644538c5605a997f8dac5d232e8dcb4ba",
        "candidate": "b" * 40, "backends": ["vulkan"], "smoke": False, "full_reason": "Check the features", "pairs": 10,
        "warmup": 15, "samples": 100, "run": "F1", "metrics_sha256": "7ef1917b5c7b1586117d18bf88a92cfb924b7cb2f1d6a2c495218bc6fa3c9254",
        "workloads": ["caller-motion", "caller-scene", "matched-lit", "matched-unlit", "nearest", "linear", "trilinear",
                      "grid-lit", "grid-unlit"]}
CALLERS = {**PLAN, "run": "F3", "backends": ["d3d12"], "workloads": ["caller-motion", "caller-scene-white"]}
PLACEMENT = {**{name: value for name, value in PLAN.items() if name != "run"}, "profile": "placement", "baseline": "b" * 40,
             "backends": ["vulkan", "d3d12"], "workloads": ["grid-unlit", "grid-tiled"],
             "placement": {"baseline": "host", "candidate": "device"}, "bus": {"samples": 1500}}


def smoke(plan):
    return {**{name: value for name, value in plan.items() if name != "full_reason"}, "smoke": True,
            "pairs": 5, "warmup": 2, "samples": 3}


class MetricListTest(unittest.TestCase):
    metrics = {
        "normal": ("cpu.median", "cpu.p95", "cpu.p99", "frame.median", "frame.p95", "frame.p99"),
        "serialized": ("cpu.median", "cpu.p95", "cpu.p99",
                       "completed_frame.median", "completed_frame.p95", "completed_frame.p99"),
        "throughput": ("cpu.median", "cpu.p95", "cpu.p99", "completed_ms_per_frame"),
    }
    blocking = {("normal", "frame.p95"), ("normal", "frame.p99"), ("serialized", "cpu.median"),
                ("serialized", "completed_frame.median"), ("throughput", "completed_ms_per_frame")}
    features = {"caller-motion", "caller-scene", "matched-lit", "matched-unlit", "nearest", "linear", "trilinear",
                "grid-lit", "grid-unlit"}

    def test_the_placement_experiment_lists_two_grids_without_normal_mode_on_both_backends(self):
        self.assertEqual(pinned_metrics("placement"), {
            f"{backend}/{mode}/{name}/{metric}": (mode, metric) in self.blocking
            for backend in ("vulkan", "d3d12") for mode in ("serialized", "throughput")
            for name in ("grid-unlit", "grid-tiled") for metric in self.metrics[mode]})
        self.assertEqual(sum(pinned_metrics("placement").values()), 12)

    def test_a_run_without_lit_rows_keeps_every_metric_of_the_other_workloads(self):
        plan = {**PLAN, "workloads": ["caller-motion", "caller-scene", "matched-unlit", "nearest", "linear", "trilinear",
                                      "grid-unlit"]}
        validate_plan(plan)
        self.assertEqual(plan_metrics(plan), {key: blocks for key, blocks in plan_metrics(PLAN).items() if "-lit/" not in key})

    def test_each_run_lists_every_metric_of_its_workloads_and_blocks_on_five(self):
        for run, backend, names, total, blocked in (
            ("F1", "vulkan", self.features, 144, 45), ("F2", "d3d12", self.features, 144, 45),
            ("F3", "d3d12", {"caller-motion", "caller-scene-white"}, 32, 10),
        ):
            with self.subTest(run=run):
                expected = {f"{backend}/{mode}/{name}/{metric}": (mode, metric) in self.blocking
                            for mode, metrics in self.metrics.items() for name, metric in product(names, metrics)}
                self.assertEqual(pinned_metrics(run), expected)
                self.assertEqual((len(expected), sum(expected.values())), (total, blocked))
                self.assertEqual((RUNS[run].backend, set(RUNS[run].workloads)), (backend, names))


class FocusedSceneTest(unittest.TestCase):
    base, ambient_only = (200, 80, 80), (50, 20, 20)

    @staticmethod
    def write_bmp(path, name, colors):
        write_bmp(path, b"".join(map(bytes, colors)), FOCUSED_SCENES[name].size)

    @staticmethod
    def drawn(name):
        width, height = FOCUSED_SCENES[name].size
        samples = [FOCUSED_SCENES[name].sample(x + 0.5, y + 0.5) for y in range(height) for x in range(width)]
        middles = [blends and tuple(round((start + end) / 2) for start, end in zip(*blends[0][:2])) for blends in samples]
        return [[color or background for color in middles] for background in (FIRST, LATER)]

    def exact(self, name, points, background=FIRST):
        width, height = FOCUSED_SCENES[name].size
        image = FOCUSED_SCENES[name].image(background)
        self.assertEqual(len(image), 3 * width * height)
        for (x, y), expected in points.items():
            with self.subTest(scene=name, x=x, y=y):
                self.assertEqual(tuple(image[3 * (y * width + x):][:3]), expected)

    def test_motion_caller_shows_its_sprite_and_text(self):
        gold, ink = (255, 203, 0), (245, 245, 245)
        self.exact("caller-motion", {
            (20, 75): gold, (31, 86): gold, (19, 75): FIRST, (32, 86): FIRST, (20, 74): FIRST, (31, 87): FIRST,
            (52, 20): ink, (61, 21): ink, (62, 20): FIRST, (52, 37): ink, (54, 37): FIRST, (59, 28): ink, (60, 28): FIRST,
            (16, 20): ink, (25, 21): ink, (16, 22): FIRST, (24, 22): ink, (52, 19): FIRST, (52, 38): FIRST})

    def test_scene_caller_shows_the_solid_quad_the_tile_and_four_copies(self):
        mint, tile = (65, 211, 175), ((255, 229, 148), (251, 113, 101), (65, 139, 213), (65, 211, 175))
        points = {(149, 134): mint, (241, 226): mint, (148, 180): FIRST, (242, 180): FIRST, (195, 132): FIRST, (195, 227): FIRST}
        for left, top, right, bottom in ((273, 133, 366, 226), (399, 134, 439, 175), (449, 134, 489, 175),
                                         (399, 184, 439, 225), (449, 184, 489, 225)):
            points |= dict(zip(((left, top), (right, top), (left, bottom), (right, bottom)), tile))
            points |= {(left - 1, top): FIRST, (right + 1, top): FIRST, (left, top - 1): FIRST, (left, bottom + 1): FIRST}
        for name in ("caller-scene", "caller-scene-white"):
            self.exact(name, points)

    def test_grids_keep_their_geometry_and_the_lit_grid_its_shading(self):
        atlas = ((221, 65, 46), (28, 175, 117), (44, 105, 231), (67, 46, 98), (253, 205, 54), (31, 194, 205))
        shaded = ((179, 53, 37), (23, 142, 95), (36, 85, 187), (54, 37, 79), (205, 166, 44), (25, 157, 166))
        places = (64, 45), (640, 45), (1215, 45), (64, 674), (640, 674), (1215, 674)
        for name, colors in (("grid-unlit", atlas), ("grid-lit", shaded)):
            self.exact(name, dict(zip(places, colors)) | {(63, 45): FIRST, (1216, 45): FIRST, (64, 44): FIRST, (64, 675): FIRST})
        tiles = {}
        for x, y in product(range(0, 1280, 160), range(0, 720, 90)):
            tiles |= {(x + 8, y + 6): atlas[0], (x + 151, y + 6): atlas[2],
                      (x + 8, y + 83): atlas[3], (x + 151, y + 83): atlas[5],
                      (x + 7, y + 6): FIRST, (x + 152, y + 6): FIRST, (x + 8, y + 5): FIRST, (x + 8, y + 84): FIRST}
        self.exact("grid-tiled", tiles)

    def test_matched_copies_follow_the_lighting_formula_and_cull_the_strip_that_faces_away(self):
        lit, unlit = FOCUSED_SCENES["matched-lit"], FOCUSED_SCENES["matched-unlit"]
        for x, cosine in ((388, 1), (395, 0), (402, 0.8)):
            level = 0.25 + 0.75 * cosine
            expected = tuple(round(channel * level) for channel in self.base)
            with self.subTest(x=x):
                self.assertEqual([*lit.sample(x + 0.5, 300.5)], [(expected, expected, 1)])
                self.assertEqual([*unlit.sample(x + 0.5, 300.5)], [(self.base, self.base, 0)])
        for x, y in ((400, 309), (391, 300), (0, 10), (799, 589)):
            self.assertIsNone(lit.sample(x + 0.5, y + 0.5))

    def test_filters_match_their_definition_where_the_checker_shrinks(self):
        for center in (82, 192, 302):
            red = {mode: [color[0] for x in range(center - 4, center + 5)
                          for *ends, _ in FOCUSED_SCENES[mode].sample(x + 0.5, 154.5) for color in ends]
                   for mode in ("nearest", "linear", "trilinear")}
            self.assertEqual({*red["nearest"]}, {0, 240})
            self.assertTrue(any(2 < value < 238 for value in red["linear"]))
            self.assertTrue(all(119 < value < 121 for value in red["trilinear"]))

    def test_one_blend_of_two_mipmaps_must_explain_all_channels(self):
        image, _ = self.drawn("trilinear")
        place = 176 * 384 + 196
        with TemporaryDirectory() as directory:
            path = Path(directory) / "trilinear-1.bmp"
            for color, accepted in (((94, 179, 174), True), ((89, 154, 155), False), ((117, 179, 175), False)):
                self.write_bmp(path, "trilinear", [*image[:place], color, *image[place + 1:]])
                with self.subTest(color=color):
                    if accepted:
                        FOCUSED_SCENES["trilinear"].check(path, FIRST)
                    else:
                        with self.assertRaisesRegex(ValueError, r"trilinear-1.bmp differs from the expected scene at \(196, 176\)"):
                            FOCUSED_SCENES["trilinear"].check(path, FIRST)

    def test_each_filter_rejects_the_images_of_the_other_two(self):
        images = {mode: self.drawn(mode) for mode in ("nearest", "linear", "trilinear")}
        with TemporaryDirectory() as directory:
            path = Path(directory)
            for drawn, case in product(images, images):
                for frame, image in enumerate(images[drawn], 1):
                    self.write_bmp(path / f"{case}-{frame}.bmp", case, image)
                with self.subTest(drawn=drawn, case=case):
                    if drawn == case:
                        check_focused_images(path, case)
                    else:
                        with self.assertRaisesRegex(ValueError, f"{case}-1.bmp differs from the expected scene"):
                            check_focused_images(path, case)

    def test_mipmaps_one_level_too_coarse_are_rejected(self):
        with patch("compare.scenes.detail_range", lambda *pixel: (level + 1 for level in detail_range(*pixel))):
            image, _ = self.drawn("trilinear")
        with TemporaryDirectory() as directory:
            path = Path(directory) / "trilinear-1.bmp"
            self.write_bmp(path, "trilinear", image)
            with self.assertRaisesRegex(ValueError, "trilinear-1.bmp differs from the expected scene"):
                FOCUSED_SCENES["trilinear"].check(path, FIRST)

    def test_lost_normals_a_missing_copy_and_a_stale_frame_are_rejected(self):
        good, later = self.drawn("matched-lit")
        dark = [color if color == FIRST else self.ambient_only for color in good]
        missing = [FIRST if 383 <= i % 800 < 416 and 288 <= i // 800 < 312 else color for i, color in enumerate(good)]
        with TemporaryDirectory() as directory:
            path = Path(directory)
            first, second = path / "matched-lit-1.bmp", path / "matched-lit-2.bmp"
            self.write_bmp(second, "matched-lit", later)
            self.write_bmp(first, "matched-lit", good)
            check_focused_images(path, "matched-lit")
            for fault, image in (("normals lost", dark), ("one copy missing", missing)):
                with self.subTest(fault=fault):
                    self.write_bmp(first, "matched-lit", image)
                    with self.assertRaisesRegex(ValueError, "matched-lit-1.bmp differs"):
                        check_focused_images(path, "matched-lit")
            self.write_bmp(first, "matched-lit", good)
            self.write_bmp(second, "matched-lit", good)
            with self.subTest(fault="stale second frame"), self.assertRaisesRegex(ValueError, "matched-lit-2.bmp differs"):
                check_focused_images(path, "matched-lit")


LIT_GRID, GRID = 86785872, 68175780
SCENES = {
    "caller-motion": ("320x144", 0, (), 2, 0, 1), "caller-scene": ("640x360", 6, (1, 1, 4), 1, 104, 1),
    "caller-scene-white": ("640x360", 6, (1, 1, 4), 1, 104, 1), "matched-lit": ("800x600", 36, (1024, 1), 0, 848, 1),
    "matched-unlit": ("800x600", 36, (1024, 1), 0, 584, 1), "nearest": ("384x256", 6, (3,), 0, 104, 1),
    "linear": ("384x256", 6, (3,), 0, 104, 1), "trilinear": ("384x256", 6, (3,), 0, 104, 1),
    "grid-lit": ("1280x720", 9289740, (1,), 0, LIT_GRID, 1), "grid-unlit": ("1280x720", 9289740, (1,), 0, GRID, 0),
    "grid-tiled": ("1280x720", 145164, (64,), 0, 1071036, 1),
}
WORK = ("allocations", "allocated_bytes", "frees", "live_bytes", "peak_bytes", "maps", "unmaps", "copies",
        "copied_buffer_bytes", "copied_image_bytes", "pipelines", "vertex_bindings", "index_bindings", "indexed_draws", "plain_draws")
EMPTY_HASH = 14695981039346656037


TEXTURES = {"caller-scene": (1, 16), "caller-scene-white": (1, 16), "nearest": (1, 16_384), "linear": (1, 16_384),
            "trilinear": (7, 21_844), "grid-lit": (1, 24), "grid-unlit": (1, 24), "grid-tiled": (1, 24)}
FILTERS = ("nearest", "linear", "trilinear")
WARM_UP = {
    "caller-motion": dict(allocations=3, frees=1, maps=(2, 1), copies=1, copied_image_bytes=34_944),
    "caller-scene": dict(allocations=6, frees=2, maps=(3, 2), copies=2, copied_image_bytes=34_948),
    "caller-scene-white": dict(allocations=4, frees=1, maps=(2, 1), copies=1, copied_image_bytes=34_944),
    "grid-unlit": dict(allocations=1, maps=(0, 0)),
}
FINGERPRINTS = {
    "caller-motion": "14695981039346656037:14695981039346656037:5029019287359347734:11573569732163983077:14695981039346656037:15633443997133789019",
    "caller-scene": "49195470569060965:16112794849697168423:4799636711859583870:18366599519270895379:1401758886085342077:15633443997133789019",
    "caller-scene-white": "49195470569060965:16112794849697168423:4799636711859583870:18366599519270895379:1401758886085342077:15633443997133789019",
    "matched-lit": "12739978059703238604:3176039697334075277:1838177847698775285:4544311560480648454:3446600717115005845:9713174640155239666",
    "matched-unlit": "12943992339681834520:3176039697334075277:1838177847698775285:4544311560480648454:3446600717115005845:9713174640155239666",
    **dict.fromkeys(FILTERS, "15353713418824209749:16112794849697168423:13780361195829568293:16157540036692939359:15945428268011294596:15633443997133789019"),
    "grid-lit": "7714451786437396004:11685777228899089250:12706534349578957382:11512339679188433520:14695981039346656037:9866944709001416874",
    "grid-unlit": "18358945340558575469:11685777228899089250:12706534349578957382:11512339679188433520:14695981039346656037:9866944709001416874",
    "grid-tiled": "11447545346148435492:13672306412581278472:12706534349578957382:11512339679188433520:171667911391378829:9866944709001416874",
}
PAGE = 65_536


def native_totals(name, backend, warmup, frames, changes=None, checking=False):
    _, _, batches, plain, mesh_bytes, frame_maps = SCENES[name]
    d3d12, mesh, (levels, texture_bytes) = backend == "d3d12", int(mesh_bytes > 0), TEXTURES.get(name, (1, 4))
    warm = dict(WARM_UP.get(name, dict(allocations=2, maps=(1, 0))))
    warm["maps"] = warm["maps"][d3d12] + warmup * frame_maps * d3d12
    added = {
        "ready": dict(allocations=5, frees=3, maps=2, copies=8 if d3d12 else 2, copied_image_bytes=21_848)
                 if checking and name in FILTERS else dict(allocations=3, frees=2, maps=1, copies=1, copied_image_bytes=4),
        "textured": dict(allocations=3, frees=2, maps=1, copies=levels if d3d12 else 1, copied_image_bytes=texture_bytes),
        "uploaded": dict(allocations=mesh, allocated_bytes=mesh_bytes, live_bytes=mesh_bytes, maps=mesh, unmaps=mesh),
        "warm": warm | dict(pipelines=1),
        "measured": dict(maps=frames * frame_maps * d3d12),
    }
    for stage, count in (("warm", warmup), ("measured", frames)):
        added[stage] |= dict(vertex_bindings=count, index_bindings=count * mesh, indexed_draws=count * len(batches), plain_draws=count * plain)
    for work in added.values():
        work.setdefault("allocated_bytes", PAGE * work.get("allocations", 0))
        work.setdefault("live_bytes", PAGE * (work.get("allocations", 0) - work.get("frees", 0)))
        if d3d12:
            work["unmaps"] = work["maps"]
    for stage, extra in (changes or {}).items():
        for field, value in extra.items():
            added[stage][field] = added[stage].get(field, 0) + value
    totals, stages = dict.fromkeys(WORK, 0), {}
    for stage, extra in added.items():
        totals = {field: value + extra.get(field, 0) for field, value in totals.items()}
        stages[stage] = totals = totals | {"peak_bytes": totals["allocated_bytes"]}
    return stages


def copied(mesh_bytes, **changes):
    return dict(allocations=1, allocated_bytes=mesh_bytes, frees=1, copies=1, copied_buffer_bytes=mesh_bytes) | changes


def deferred(mesh_bytes):
    return (dict(allocations=1, allocated_bytes=mesh_bytes, live_bytes=mesh_bytes),
            dict(frees=1, live_bytes=-mesh_bytes, copies=1, copied_buffer_bytes=mesh_bytes))


def drawn(frame, count, instances, size, allocation=3, device_local="false", kind=3):
    return ["DRAW", frame, allocation, allocation, size - 4 * count, count, instances, "false", kind, device_local, size]


def focused_rows(plan, launch, identity, nonce, start, cost=(0.02, 0.2), changes=None, draws=None, device_local="false", fence=None):
    extent, indices, batches, plain, mesh_bytes, _ = SCENES[launch.selection]
    checking, bus = launch.mode == "check", launch.mode == "bus"
    mode, samples = ("throughput", 1500) if bus else (launch.mode, plan["samples"])
    serial, frames, fingerprint = mode in ("check", "serialized"), 2 if checking else samples, FINGERPRINTS[launch.selection]
    signature = EMPTY_HASH
    for number in (number for instances in batches * checking for number in (indices, instances)):
        signature = (signature ^ number) * 1099511628211 % 2**64
    renderer, presentation = {"vulkan": ("Vulkan Test GPU B8G8R8A8_UNORM", ("immediate", "fifo")),
                              "d3d12": ("Direct3D 12 Test GPU DXGI_FORMAT_R8G8B8A8_UNORM", ("sync-0-tearing", "sync-1"))}[launch.backend]
    rows = [["RUN", 3, identity, nonce, mode, plan["warmup"], samples, 42],
            ["DEVICE", f"{renderer} {extent}", presentation[mode in ("check", "normal")], 3, 1, SECOND, 1, "60/1"],
            ["SETUP", 5, 5, 1000, 2000, int(mesh_bytes > 0), mesh_bytes],
            ["CASE", launch.selection, fingerprint, 2 if checking else 0]]
    cpu, length = (round(milliseconds * MILLISECOND) for milliseconds in cost)
    clock, sent = start, plan["warmup"]
    for number in range(1, frames + 1):
        first, clock, sent = clock, clock + length, sent + 1
        last, submitted = clock - 100 * serial, first + 10 + cpu
        view = (first + 11, submitted - 1) if mesh_bytes else (0, 0)
        rows += [["FRAME", number, last - first, cpu, 1, 0, 0 if launch.backend == "vulkan" else -1, 5, 10, clock - last,
                  len(batches), sum(batches), indices * sum(batches), signature, sent, sent if serial else sent - 1,
                  sent if serial else 1, "true"],
                 ["CLOCK", first, first + 10, submitted, last, *((last, clock) if serial else (0, 0))],
                 ["API", first + 1, first + 9, *view, submitted + 1, last - 1, fingerprint.split(":")[3]]]
    drained = clock + 100 * (mode == "throughput")
    waited = (0, 0) if serial else (clock, clock + 100)
    rows.append(["END", drained - start, drained - clock, sent, sent, sent if serial else 2, start, drained, *waited])
    rows += [["NATIVE", stage, *work.values()]
             for stage, work in native_totals(launch.selection, launch.backend, plan["warmup"], frames, changes, checking).items()]
    if draws is None:
        kind = {"vulkan": (3, 1), "d3d12": (2, 1)}[launch.backend][device_local == "true"]
        draws = [drawn(frame, indices, instances, mesh_bytes, device_local=device_local, kind=kind)
                 for frame in range(1, 2 + checking) for instances in batches]
    if fence:
        rows[1:1] = [["Direct3D 12 debug layer enabled."],
                     [f"Direct3D 12 Test GPU RGBA8_UNORM {extent} buffers 3, RTV stride 32, completed fence 0"]]
    shutdown = [[f"Direct3D 12 shutdown fence {fence}, device references 0"]] if fence else []
    return [*rows, *draws, ["MEMORY", 200, 300], *shutdown, ["PASS"]]


def save_scene(directory, name):
    directory.mkdir(parents=True, exist_ok=True)
    for frame, background in enumerate((FIRST, LATER), 1):
        write_bmp(directory / f"{name}-{frame}.bmp", FOCUSED_SCENES[name].image(background), FOCUSED_SCENES[name].size)


class FocusedReaderTest(unittest.TestCase):
    started, plan = 10**12, smoke(PLAN)
    timed = Launch("comparison", "vulkan", "serialized", 3, "candidate", "grid-lit")
    checked = Launch("checks", "vulkan", "check", 1, "candidate", "grid-lit")

    def setUp(self):
        self.root = Path(self.enterContext(TemporaryDirectory()))

    def rows(self, launch=timed, **options):
        return focused_rows(self.plan, launch, "clean-build", "a9", self.started // 100 + 12 * SECOND // 10, **options)

    def read(self, rows, launch=timed):
        receipt = save_launch(self.root, self.plan, launch, rows, self.started)
        return read_focused_launch(self.root, self.plan, launch, receipt, {"identity": "clean-build"}, {})

    def rejects(self, message, rows, launch=timed):
        with self.assertRaisesRegex(ValueError, message):
            self.read(rows, launch)

    def test_every_workload_is_read_in_every_timed_mode(self):
        self.assertEqual(SCENES.keys(), WORKLOADS.keys())
        for name, backend, (mode, interval) in product(SCENES, ("vulkan", "d3d12"), (
                ("normal", "frame"), ("serialized", "completed_frame"), ("throughput", "frame"))):
            with self.subTest(workload=name, backend=backend, mode=mode):
                launch = Launch("comparison", backend, mode, 3, "candidate", name)
                run = self.read(self.rows(launch, cost=(0.05, 0.3)), launch)
                self.assertEqual([(frame["cpu"], frame[interval]) for frame in run.cases[name].rows], [(500, 3000)] * 3)

    def test_a_check_needs_its_draws_and_both_images(self):
        launch = replace(self.checked, selection="caller-scene-white")
        images = self.root / launch.images
        save_scene(images, launch.selection)
        rows = self.rows(launch)
        self.read(rows, launch)
        self.rejects("expected MEMORY with 2 fields, got DRAW", [*rows[:-2], rows[-3], *rows[-2:]], launch)
        (images / "caller-scene-white-2.bmp").write_bytes((images / "caller-scene-white-1.bmp").read_bytes())
        self.rejects("caller-scene-white-2.bmp differs from the expected scene", rows, launch)

    def test_a_filter_check_uploads_a_second_checker_with_mipmaps(self):
        for backend in ("vulkan", "d3d12"):
            launch = replace(self.checked, backend=backend, selection="nearest")
            for frame, image in enumerate(FocusedSceneTest.drawn("nearest"), 1):
                path = self.root / launch.images / f"nearest-{frame}.bmp"
                path.parent.mkdir(parents=True, exist_ok=True)
                FocusedSceneTest.write_bmp(path, "nearest", image)
            with self.subTest(backend=backend):
                self.read(self.rows(launch), launch)
                self.rejects("setup: 21844 native copied_image_bytes, expected 21848",
                             self.rows(launch, changes={"ready": dict(copied_image_bytes=-4)}), launch)

    def test_a_debug_check_ends_at_the_fence_of_its_frames_and_uploads(self):
        for name, changes, fence in (("caller-scene-white", None, 7), ("caller-motion", None, 7), ("caller-scene", None, 8),
                                     ("caller-scene-white", {"uploaded": copied(104)}, 8)):
            launch = replace(self.checked, backend="d3d12", selection=name)
            save_scene(self.root / launch.images, name)
            with self.subTest(workload=name, copied=bool(changes)):
                self.read(self.rows(launch, changes=changes, fence=f"{fence}/{fence}"), launch)
                for reached in ("0/0", "bogus/bogus", f"{fence - 1}/{fence}", f"{fence + 1}/{fence + 1}"):
                    self.rejects(f"expected .*shutdown fence {fence}/{fence}, .* got .*fence {reached}",
                                 self.rows(launch, changes=changes, fence=reached), launch)

    def test_wrong_draws_are_rejected_in_checks_and_timed_launches(self):
        copies = lambda count, rest: [drawn(frame, 36, n, 848) for frame in (1, 2) for n in (count, rest)]
        grid = lambda frame, **options: drawn(frame, 9289740, size=LIT_GRID, **{"instances": 1, **options})
        moved = grid(1)
        moved[4] -= 4
        for fault, launch, name, draws, message in (
            ("one copy lost", self.checked, "matched-lit", copies(1023, 1), r"frame 1: drew \[\(36, 1023\), \(36, 1\)\]"),
            ("all copies in one batch", self.checked, "matched-lit", copies(1024, 0), r"frame 1: drew \[\(36, 1024\), \(36, 0\)\]"),
            ("grid drawn twice as instances", self.checked, "grid-lit", [grid(1, instances=2), grid(2)], r"frame 1: drew \[\(9289740, 2\)\]"),
            ("second frame not traced", self.checked, "grid-lit", [grid(1)], "expected DRAW with 10 fields, got MEMORY"),
            ("grid moved in frame 2", self.checked, "grid-lit", [grid(1), grid(2, allocation=8)], "the mesh moved to another allocation"),
            ("memory the launch never allocated", self.timed, "grid-lit", [grid(1, allocation=9)],
             "frame 1: vertices from allocation 9 .* one of the 9 allocations"),
            ("nothing traced", self.timed, "grid-lit", [], "expected DRAW with 10 fields, got MEMORY"),
            ("two frames traced", self.timed, "grid-lit", [grid(1), grid(2)], "expected MEMORY with 2 fields, got DRAW"),
            ("another frame traced", self.timed, "grid-lit", [grid(2)], "missing or extra native draw frames"),
            ("indices overlap the vertices", self.timed, "grid-lit", [moved], "frame 1: index data starts inside the vertex data"),
        ):
            launch = replace(launch, selection=name)
            with self.subTest(fault=fault):
                self.rejects(message, self.rows(launch, draws=draws), launch)

    def test_an_upload_missing_from_or_added_to_any_stage_is_rejected(self):
        upload = dict(allocations=1, allocated_bytes=LIT_GRID, live_bytes=LIT_GRID, maps=1, unmaps=1)
        write, texture = dict(maps=1, unmaps=1), dict(copies=1, copied_image_bytes=24)
        waiting, arrived = deferred(LIT_GRID)
        for fault, changes, message in (
            ("white texture lost", {"ready": dict(copies=-1, copied_image_bytes=-4)}, "setup: 0 native copies, expected 1"),
            ("extra texture in the setup", {"ready": texture}, "setup: 2 native copies, expected 1"),
            ("texture lost", {"textured": dict(copies=-1, copied_image_bytes=-24)}, "texture: 0 native copies, expected 1"),
            ("half of the texture", {"textured": dict(copied_image_bytes=-12)}, "texture: 12 native copied_image_bytes, expected 24"),
            ("grid uploaded twice", {"uploaded": upload}, "creation: 2 native allocations, expected 1"),
            ("grid written twice", {"uploaded": write}, "creation: 2 native maps, expected 1"),
            ("texture copied with the grid", {"uploaded": texture}, "creation: 1 native copies, expected 0"),
            ("unlit grid created", {"uploaded": dict(allocated_bytes=GRID - LIT_GRID, live_bytes=GRID - LIT_GRID)}, "creation: 68175780 live bytes"),
            ("grid written in both warmup frames", {"warm": dict(maps=2, unmaps=2)}, "warm-up: 4 native maps, expected 2"),
            ("grid uploaded in the warmup", {"warm": upload}, "warm-up: 4 native allocations, expected 3"),
            ("grid copied in both warmup frames", {"uploaded": waiting, "warm": arrived | dict(copies=2, copied_buffer_bytes=2 * LIT_GRID)},
             "warm-up: 2 native copies, expected 1"),
            ("grid copied at creation and in the warmup", {stage: copied(LIT_GRID) for stage in ("uploaded", "warm")},
             "warm-up: 5 native allocations, expected 4"),
            ("half of the grid copied", {"uploaded": copied(LIT_GRID, copied_buffer_bytes=LIT_GRID // 2)}, "creation: 43392936 native copied_buffer_bytes"),
            ("texture copied in the warmup", {"warm": texture}, "warm-up: 1 native copies, expected 0"),
            ("bytes without a copy in the warmup", {"warm": dict(copied_image_bytes=24)}, "warm-up: 24 native copied_image_bytes, expected 0"),
            ("grid bound twice in one warmup frame", {"warm": dict(index_bindings=1)}, "warm-up: 3 native index_bindings in 2 frames"),
            ("grid uploaded while measuring", {"measured": upload}, "frames: 1 native allocations, expected 0"),
            ("grid rewritten while measuring", {"measured": write}, "frames: 1 native maps, expected 0"),
            ("grid copied while measuring", {"measured": dict(copies=1, copied_buffer_bytes=LIT_GRID)}, "frames: 1 native copies, expected 0"),
            ("bytes without a copy while measuring", {"measured": dict(copied_buffer_bytes=104)}, "frames: 104 native copied_buffer_bytes, expected 0"),
            ("pipeline built while measuring", {"measured": dict(pipelines=1)}, "frames: 1 native pipelines, expected 0"),
            ("frame without the grid", {"measured": dict(indexed_draws=-1)}, "frames: 2 native indexed_draws, expected 3"),
            ("extra text", {"measured": dict(plain_draws=1)}, "frames: 1 native plain_draws, expected 0"),
            ("grid never bound", {stage: dict(vertex_bindings=-count, index_bindings=-count) for stage, count in (("warm", 2), ("measured", 3))},
             "warm-up: indexed draws without bound vertices and indices"),
            ("bytes that vanish after the creation", {stage: dict(allocated_bytes=sign * 10**8, live_bytes=sign * 10**8)
                                                      for stage, sign in (("uploaded", 1), ("warm", -1))},
             "warm-up: a native counter went back"),
        ):
            with self.subTest(fault=fault):
                self.rejects(message, self.rows(changes=changes))

    def test_mipmaps_need_every_level_and_no_later_copies(self):
        for backend, copies in (("vulkan", 1), ("d3d12", 7)):
            launch = replace(self.timed, backend=backend, selection="trilinear")
            for fault, changes, message in (
                ("level zero only", {"textured": dict(copied_image_bytes=16_384 - 21_844)}, "texture: 16384 native copied_image_bytes, expected 21844"),
                ("no copy", {"textured": dict(copies=-copies, copied_image_bytes=-21_844)}, f"texture: 0 native copies, expected {copies}"),
                ("copied again in 15 frames", {"warm": dict(copies=15, copied_image_bytes=15 * 16_384)}, "warm-up: 15 native copies, expected 0"),
            ):
                with self.subTest(backend=backend, fault=fault):
                    self.rejects(message, self.rows(launch, changes=changes), launch)

    def test_one_copy_of_the_mesh_to_other_memory_is_accepted_before_measuring(self):
        size = LIT_GRID
        for backend, (copied_in, changes) in product(("vulkan", "d3d12"), {
            "creation": {"uploaded": copied(size)},
            "creation, released later": {"uploaded": copied(size, frees=0, live_bytes=size), "warm": dict(frees=1, live_bytes=-size)},
            "the first frame": dict(zip(("uploaded", "warm"), deferred(size))),
        }.items()):
            launch = replace(self.timed, backend=backend)
            with self.subTest(backend=backend, copied_in=copied_in):
                self.read(self.rows(launch, changes=changes), launch)

    def test_wrong_records_inputs_and_uploads_are_rejected(self):
        def edited(label, column, value):
            rows = self.rows()
            next(row for row in rows if row[0] == label)[column] = value
            return rows

        rows, inputs = self.rows(), FINGERPRINTS["grid-lit"].split(":")
        for fault, changed, message in (
            ("second upload in the setup", edited("SETUP", 5, 2), "wrong setup or mesh upload count and bytes"),
            ("unlit grid in the setup", edited("SETUP", 6, GRID), "wrong setup or mesh upload count and bytes"),
            *((f"another {part}", edited("CASE", 2, ":".join([*inputs[:i], "1", *inputs[i + 1:]])), "grid-lit: changed scene inputs or camera")
              for i, part in enumerate(("vertex buffer", "index buffer", "texture", "camera", "list of copies", "light"))),
            ("another workload", edited("CASE", 1, "grid-unlit"), "wrong workload"),
            ("two draws in a frame", edited("FRAME", 10, 2), "grid-lit frame 1: wrong native indexed work"),
            ("stage missing", [row for row in rows if row[:2] != ["NATIVE", "warm"]], "expected NATIVE with 16 fields, got DRAW"),
            ("log cut short", rows[:-2], "missing MEMORY record"),
        ):
            with self.subTest(fault=fault):
                self.rejects(message, changed)


class FocusedPlanTest(unittest.TestCase):
    d3d12 = {**PLAN, "run": "F2", "backends": ["d3d12"], "baseline": "f2acce6beb6f5f2b6fe2103635ef2cbc980af16f"}

    def test_each_run_has_one_api_one_baseline_and_its_exact_settings(self):
        for plan in (PLAN, self.d3d12, CALLERS):
            validate_plan(plan)
            validate_plan(smoke(plan))
            validate_plan({**plan, "confirms": {"mode": "serialized"}})
        for fault, plan, message in (
            ("F1 against f2acce6", {**PLAN, "baseline": self.d3d12["baseline"]}, "F1 needs the baseline 5f35e98"),
            ("F2 against 5f35e98", {**self.d3d12, "baseline": PLAN["baseline"]}, "F2 needs the baseline f2acce6"),
            ("F3 against f2acce6", {**CALLERS, "baseline": self.d3d12["baseline"]}, "F3 needs the baseline 5f35e98"),
            ("F3 smoke against f2acce6", {**smoke(CALLERS), "baseline": self.d3d12["baseline"]}, "F3 needs the baseline 5f35e98"),
            ("F1 on Direct3D 12", {**PLAN, "backends": ["d3d12"]}, "F1 runs on vulkan, got d3d12"),
            ("F2 on both", {**self.d3d12, "backends": ["vulkan", "d3d12"]}, "F2 runs on d3d12, got vulkan, d3d12"),
            ("unknown run", {**PLAN, "run": "F4"}, "unknown focused run 'F4'"),
            ("no run", {name: value for name, value in PLAN.items() if name != "run"}, "unknown focused run None"),
            ("no lit grid", {**PLAN, "workloads": [name for name in PLAN["workloads"] if name != "grid-lit"]}, "needs the workloads"),
            ("no reason", {name: value for name, value in PLAN.items() if name != "full_reason"}, "needs --full-reason"),
            ("empty reason", {**PLAN, "full_reason": " "}, "needs --full-reason"),
            ("9 pairs", {**PLAN, "pairs": 9}, "exactly 10 pairs, 15 warmup, 100 samples"),
            ("99 samples", {**PLAN, "samples": 99}, "exactly 10 pairs, 15 warmup, 100 samples"),
            ("long smoke", {**smoke(PLAN), "samples": 100}, "exactly 5 pairs, 2 warmup, 3 samples"),
            ("other metric keys", {**PLAN, "metrics_sha256": "0" * 64}, "does not pin the focused metric keys"),
            ("device memory", {**PLAN, "placement": PLACEMENT["placement"]}, "changes no mesh placement"),
            ("confirmed check", {**PLAN, "confirms": {"mode": "check"}}, "covers one mode"),
            ("schema 3", {**PLAN, "schema": 3}, "unrecognized comparison plan"),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, message):
                validate_plan(plan)

    def test_the_placement_experiment_compares_host_with_device_memory_on_one_revision(self):
        validate_plan(PLACEMENT)
        validate_plan({**smoke(PLACEMENT), "backends": ["d3d12"]})
        for fault, plan, message in (
            ("labels swapped", {**PLACEMENT, "placement": {"baseline": "device", "candidate": "host"}}, "needs a host baseline and a device"),
            ("host on both sides", {**PLACEMENT, "placement": {"baseline": "host", "candidate": "host"}}, "needs a host baseline"),
            ("no labels", {name: value for name, value in PLACEMENT.items() if name != "placement"}, "needs a host baseline"),
            ("two revisions", {**PLACEMENT, "candidate": "a" * 40}, "compares one revision with itself"),
            ("one API", {**PLACEMENT, "backends": ["vulkan"]}, "needs both backends"),
            ("one grid", {**PLACEMENT, "workloads": ["grid-unlit"]}, "draws grid-unlit and grid-tiled"),
            ("short bus runs", {**PLACEMENT, "bus": {"samples": 100}}, "samples the bus over 1500 frames"),
            ("no reason", {name: value for name, value in PLACEMENT.items() if name != "full_reason"}, "needs --full-reason"),
            ("confirmation", {**PLACEMENT, "confirms": {"mode": "serialized"}}, "has no confirmation"),
            ("5 pairs", {**PLACEMENT, "pairs": 5}, "exactly 10 pairs"),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, message):
                validate_plan(plan)

    def test_bus_runs_come_between_the_checks_and_the_timed_launches(self):
        schedule = [*placement_launches(PLACEMENT)]
        self.assertEqual(len(schedule), 496)
        self.assertEqual([(launch.block, launch.mode) for launch in schedule[:16]], [("checks", "check")] * 8 + [("checks", "bus")] * 8)
        self.assertEqual({(launch.backend, launch.side, launch.selection) for launch in schedule[8:16]},
                         {*product(("vulkan", "d3d12"), ("baseline", "candidate"), ("grid-unlit", "grid-tiled"))})
        self.assertEqual({(launch.block, launch.mode) for launch in schedule[16:]},
                         {*product(("calibration", "comparison", "repeat"), ("serialized", "throughput"))})
        self.assertEqual([len([*launches(plan)]) for plan in (PLAN, CALLERS)], [1638, 364])


def measured(launch, cost=(0.02, 0.2)):
    cpu, length = (round(milliseconds * MILLISECOND) for milliseconds in cost)
    serial = launch.mode in ("check", "serialized")
    frame = {"cpu": cpu, "frame": length, "completed_frame": length if serial else None, "acquire": -1, "slot": 0, "blocked": 0,
             "submit": 0, "present": 0, "drain": 0, "foreground": True}
    works = [*native_totals(launch.selection, launch.backend, 2, 3).values()]
    device = ("Test GPU", "mode", "3", "1", "10000000", "1", "60/1")
    return FocusedLaunch(device, SECOND, (0, 0, 1000, 2000), (200, 300), {launch.selection: Case("", [frame] * 3, 3 * length, 0)}, works, {})


def graded(plan, schedule, report, cost=lambda launch: (0.02, 0.2), run=measured):
    runs = {launch: run(launch, cost(launch)) for launch in schedule if launch.mode != "check"}
    published = focused_bands(plan, runs)
    return {**report(plan, runs, json.loads(json.dumps(published))), "plan": plan}


class FocusedVerdictTest(unittest.TestCase):
    def report(self, cost=lambda launch: (0.02, 0.2)):
        return graded(PLAN, launches(PLAN), focused_report, cost)

    def test_expensive_features_alone_never_fail_a_run(self):
        report = self.report(lambda launch: (0.5, 5.0) if launch.selection in ("matched-lit", "grid-lit", "trilinear") else (0.02, 0.2))
        self.assertEqual((report["verdict"], report["blocking"]), ("pass", []))
        self.assertEqual((len(report["decisions"]), {row["result"] for row in report["decisions"]}), (144, {"within-band"}))
        costs = {(row["side"], row["case"]): row["costs"] for row in report["opt_in_costs"]}
        for side, feature in product(("baseline", "candidate"), ("grid-lit minus grid-unlit", "trilinear minus nearest")):
            with self.subTest(side=side, feature=feature):
                self.assertAlmostEqual(costs[side, feature]["serialized_completed_ms"]["median"], 4.8)
                self.assertAlmostEqual(costs[side, feature]["throughput_ms"]["median"], 4.8)
                self.assertAlmostEqual(costs[side, feature]["serialized_cpu_ms"]["median"], 0.48)
        self.assertEqual({side: costs[side, "linear minus nearest"]["throughput_ms"]["count"] for side in ("baseline", "candidate")},
                         {"baseline": 40, "candidate": 20})
        self.assertEqual(costs["candidate", "grid-lit minus grid-unlit"]["mesh_bytes"]["median"], 18610092)
        self.assertEqual(costs["candidate", "linear minus nearest"]["serialized_completed_ms"]["median"], 0)

    def test_the_cost_tables_name_the_api_and_the_revision(self):
        section = focused_section(self.report())
        for side, revision in (("baseline", PLAN["baseline"]), ("candidate", "b" * 40)):
            self.assertIn(f"## Opt-in cost on vulkan, {side} `{revision}`", section)
        self.assertEqual(section.count("| matched-lit minus matched-unlit | 0.0000 | 0.0000 | 0.0000 |"), 2)

    def test_a_repeated_slowdown_names_its_workload_and_metric(self):
        slower = lambda launch: (0.02, 0.2 + 0.1 * (
            (launch.side, launch.mode, launch.selection) == ("candidate", "serialized", "grid-lit")))
        report = self.report(slower)
        self.assertEqual(report["verdict"], "regression")
        self.assertEqual(report["blocking"], [
            {"backend": "vulkan", "mode": "serialized", "case": "grid-lit", "metric": f"completed_frame.{stat}", "result": "regression"}
            for stat in ("median", "p95", "p99")])

    def test_limits_that_differ_from_the_saved_calibration_are_rejected(self):
        runs = {launch: measured(launch) for launch in launches(PLAN) if launch.mode != "check"}
        published = focused_bands(PLAN, runs)
        published["limits"]["vulkan/serialized/grid-lit/completed_frame.median"]["limit_ms"] = 5.0
        with self.assertRaisesRegex(ValueError, "calibration bands differ from the saved controls"):
            focused_report(PLAN, runs, published)

    def test_two_builds_of_one_revision_that_differ_are_rejected(self):
        plan = {**PLAN, "candidate": PLAN["baseline"]}
        report = graded(plan, launches(plan), focused_report, lambda launch: (0.02, 0.2 - 0.1 * (launch.side == "candidate")))
        self.assertEqual((report["verdict"], report["profile"]), ("rejected", "qualification"))

    def test_a_smoke_run_shows_no_improvement(self):
        plan = smoke(PLAN)
        report = graded(plan, launches(plan), focused_report, lambda launch: (0.02, 0.4 - 0.2 * (launch.side == "candidate")))
        self.assertEqual({row["result"] for row in report["decisions"]}, {"within-band", "faster-in-both-blocks"})

    def test_missing_and_extra_metric_keys_are_rejected_before_grading(self):
        schedule = [launch for launch in launches(CALLERS) if launch.mode != "check"]
        lost = [launch for launch in schedule if (launch.mode, launch.selection) != ("throughput", "caller-motion")]
        extra = [*schedule, *(replace(launch, selection="nearest") for launch in schedule if launch.selection == "caller-motion")]
        for changed, message in (
            (lost, "4 missing metric keys, starting with d3d12/throughput/caller-motion/completed_ms_per_frame"),
            (extra, "16 unexpected metric keys, starting with d3d12/normal/nearest/cpu.median"),
        ):
            with self.subTest(message=message), self.assertRaisesRegex(ValueError, message):
                focused_bands(CALLERS, {launch: measured(launch) for launch in changed})


class FocusedCostTest(unittest.TestCase):
    def test_texture_mesh_and_draw_costs_stay_apart(self):
        stages = (dict(live_bytes=1_000, copied_image_bytes=4), dict(live_bytes=24_552, copied_image_bytes=21_848),
                  dict(live_bytes=24_664, copied_image_bytes=21_848),
                  dict(live_bytes=441_184, copied_image_bytes=21_848, copied_buffer_bytes=104, pipelines=1),
                  dict(live_bytes=441_184, copied_image_bytes=21_848, copied_buffer_bytes=104, pipelines=1))
        works = [dict.fromkeys(WORK, 0) | stage for stage in stages]
        frame = {"cpu": 4, "frame": 32, "completed_frame": 40, "acquire": -1, "slot": 2, "blocked": 0, "submit": 2,
                 "present": 6, "drain": 8}
        run = FocusedLaunch((), 2000, (9000, 8000, 60, 14), (), {"trilinear": Case("", [frame] * 2, 20, 0)}, works, {})
        setup = {"texture_ms": 30, "mesh_ms": 7, "texture_bytes": 23_552, "mesh_bytes": 112, "copied_image_bytes": 21_844,
                 "copied_mesh_bytes": 104, "pipelines": 1}
        for mode, draw in (("normal", {}), ("serialized", {"serialized_cpu_ms": 2, "serialized_completed_ms": 20}),
                           ("throughput", {"throughput_ms": 5})):
            with self.subTest(mode=mode):
                self.assertEqual(launch_costs(run, mode, "trilinear"), setup | draw)

    def test_costs_are_differences_within_one_pair_and_side(self):
        base = {("vulkan", "baseline", 1): 10, ("vulkan", "baseline", 2): 20, ("vulkan", "candidate", 1): 100}
        costs = {(*group, name): {"throughput_ms": level + extra, "texture_bytes": 5 * extra}
                 for group, level in base.items()
                 for name, extra in (("nearest", 0), ("linear", 1), ("trilinear", 4), ("matched-lit", 9), ("matched-unlit", 7))}
        report = opt_in_costs(costs)
        self.assertEqual({key: columns["throughput_ms"]["median"] for key, columns in report.items() if "minus" in key[-1]}, {
            ("vulkan", side, row): extra for side in ("baseline", "candidate")
            for row, extra in (("linear minus nearest", 1), ("trilinear minus nearest", 4), ("matched-lit minus matched-unlit", 2))})
        self.assertEqual(report["vulkan", "baseline", "trilinear"]["throughput_ms"]["median"], 19)
        self.assertEqual(report["vulkan", "baseline", "trilinear minus nearest"]["texture_bytes"]["median"], 20)
        self.assertEqual(report["vulkan", "baseline", "trilinear minus nearest"]["texture_bytes"]["count"], 2)

    def test_a_missing_partner_is_reported(self):
        with self.assertRaisesRegex(ValueError, "grid-lit has no grid-unlit launch in pair 1"):
            opt_in_costs({("vulkan", "baseline", 1, "grid-lit"): {"throughput_ms": 1}})


class FocusedDriverTest(unittest.TestCase):
    def test_the_focused_profile_builds_one_driver_for_each_backend(self):
        self.assertEqual(set(build_commands(["vulkan", "d3d12"], 3, "focused")),
                         {"shaders-vulkan.log", "focused-vulkan.log", "shaders-d3d12.log", "focused-d3d12.log"})


class PlacementTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sources = checkout_sources()

    @staticmethod
    def drawn(device_local, kind):
        return mesh_draws([[str(value) for value in (frame, 4, 4, 49626912, 9289740, 1, "false", kind, device_local, 86785872)]
                           for frame in (1, 2)], 86785872, 49626912, 9)

    def test_the_device_side_differs_from_the_host_side_only_in_mesh_placement(self):
        host = staged(self.sources, profile="focused")
        device = staged(self.sources, profile="focused", placement="device")
        self.assertEqual((host.drivers, host.unchanged), (device.drivers, device.unchanged))
        changed = {name for name in host.patched if host.patched[name] != device.patched[name]}
        self.assertEqual(changed, {VULKAN, D3D12, D3D12_MESHES})

    def test_changed_focused_drivers_or_placement_sources_are_rejected(self):
        files = ("verification/fixtures/compare_focused.jai", "verification/fixtures/lighting_scene.jai",
                 "verification/compare/place_vulkan.jai", "verification/compare/place_d3d12.jai")
        older = {name: source for name, source in self.sources.items() if name not in files}
        with TemporaryDirectory() as directory:
            support = Path(directory)
            for name, source in self.sources.items():
                (support / name).parent.mkdir(parents=True, exist_ok=True)
                (support / name).write_text(source, encoding="utf-8")
            staged(older, support, "focused", "device")
            for name in files:
                with self.subTest(file=name):
                    (support / name).write_text(self.sources[name] + "\n", encoding="utf-8")
                    with self.assertRaisesRegex(ValueError, f"unreviewed runner source: {name}"):
                        staged(older, support, "focused", "device")
                    (support / name).write_text(self.sources[name], encoding="utf-8")

    def test_a_moved_upload_stops_the_build(self):
        for path, anchor in ((VULKAN, "    return number_mesh(mesh), \"\";\n"),
                             (D3D12_MESHES, "    ID3D12Resource_Unmap(mesh.storage, 0, null);\n")):
            moved = self.sources[path].replace(anchor, "")
            self.assertNotEqual(moved, self.sources[path])
            with self.subTest(module=path), self.assertRaisesRegex(ValueError, "expected one measurement anchor"):
                staged({**self.sources, path: moved}, profile="focused", placement="device")

    def test_each_side_must_draw_from_its_own_memory_after_its_own_upload(self):
        size = 86785872
        memory = {("vulkan", "host"): ("false", 3), ("vulkan", "device"): ("true", 1), ("d3d12", "host"): ("false", 2), ("d3d12", "device"): ("true", 1)}
        for (backend, placement), record in memory.items():
            check_placement(self.drawn(*record), placement, backend, size * (placement == "device"))
        for backend, placement, draws, moved, message in (
            ("vulkan", "device", self.drawn("false", 3), size, "frame 1: the device side draws from host memory"),
            ("vulkan", "host", self.drawn("true", 1), 0, "frame 1: the host side draws from device memory"),
            ("vulkan", "device", {**self.drawn("true", 1), 2: self.drawn("false", 3)[2]}, size, "frame 2: the device side draws from host memory"),
            ("d3d12", "device", self.drawn("true", 2), size, "frame 1: heap type 2 contradicts device memory"),
            ("d3d12", "host", self.drawn("false", 1), 0, "frame 1: heap type 1 contradicts host memory"),
            ("d3d12", "device", self.drawn("true", 1), 0, "the device side copied 0 mesh bytes"),
            ("vulkan", "host", self.drawn("false", 3), size, "the host side copied 86785872 mesh bytes"),
            ("vulkan", "device", {}, size, "no traced draws"),
        ):
            with self.subTest(backend=backend, message=message), self.assertRaisesRegex(ValueError, message):
                check_placement(draws, placement, backend, moved)

    def report(self, result, host, device, blocked=False, draws=lambda launch: {}):
        slower = {"faster": -0.2, "slower": 0.2, "no difference": 0.0}

        def cost(launch):
            changed = launch.side == "candidate" and launch.selection == "grid-unlit"
            uneven = blocked and launch.backend == "vulkan" and (launch.block, launch.side, launch.selection) == (
                "repeat", "candidate", "grid-tiled")
            return 0.02 + 0.1 * uneven, 0.5 + slower[result] * changed

        def run(launch, cost):
            level = {"baseline": host, "candidate": device}[launch.side] if launch.mode == "bus" else None
            bus = Bus(level, None if level else "nvml.dll is missing", 9, 7) if launch.mode == "bus" else None
            return PlacementLaunch(**vars(measured(launch, cost)) | {"draws": draws(launch)}, bus=bus)

        return graded(PLACEMENT, placement_launches(PLACEMENT), placement_report, cost, run)

    def test_conclusions_need_a_clear_timing_and_the_right_bus_levels(self):
        for result, host, device, words in (
            ("faster", "high", "near idle", "Mesh transfer limits the frame"), ("faster", None, None, "Transfer is the likely cause but"),
            ("faster", "high", None, "Transfer is the likely cause but"), ("faster", "high", "high", "Contradiction"),
            ("faster", "near idle", "near idle", "Contradiction"), ("no difference", "high", "near idle", "does not limit the frame"),
            ("no difference", "near idle", "near idle", "not read again"), ("no difference", None, "near idle", "The bus was not measured"),
            ("slower", "high", "near idle", "Look for the wrong memory"),
        ):
            with self.subTest(result=result, host=host, device=device):
                report = self.report(result, host, device)
                self.assertEqual([(row["backend"], row["device_against_host"]) for row in report["placement"] if "conclusion" in row],
                                 [("vulkan", result), ("d3d12", result)])
                for row in report["placement"]:
                    self.assertIn(words if row["case"] == "grid-unlit" else "", row.get("conclusion", ""))
                self.assertEqual({row["device_against_host"] for row in report["placement"] if row["case"] == "grid-tiled"}, {"no difference"})

    def test_one_memory_type_has_one_flag_in_the_whole_run(self):
        memory = {("vulkan", "baseline"): ("false", 7), ("vulkan", "candidate"): ("true", 2),
                  ("d3d12", "baseline"): ("false", 2), ("d3d12", "candidate"): ("true", 1)}

        def draws(launch, contradicts=lambda launch: False):
            device_local, kind = memory[launch.backend, build_side(launch)]
            return self.drawn(device_local, 7 if contradicts(launch) else kind)

        self.assertEqual(self.report("faster", "high", "near idle", draws=draws)["verdict"], "pass")
        for fault, contradicts in (
            ("every device launch", lambda launch: (launch.backend, launch.side) == ("vulkan", "candidate")),
            ("one bus launch", lambda launch: launch == Launch("checks", "vulkan", "bus", 1, "candidate", "grid-tiled")),
            ("the last pair", lambda launch: launch == Launch("repeat", "vulkan", "throughput", 10, "candidate", "grid-unlit")),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, "memory type 7 is device-local in some draws of the run"):
                self.report("faster", "high", "near idle", draws=lambda launch: draws(launch, contradicts))

    def test_an_unavailable_counter_never_reads_as_an_idle_one(self):
        report = self.report("faster", None, "near idle")
        self.assertEqual({(row["placement"], row["level"], row["reason"]) for row in report["bus"]},
                         {("host", "unavailable", "nvml.dll is missing"), ("device", "near idle", None)})
        section = placement_section(report)
        self.assertEqual(section.count("| unavailable, nvml.dll is missing | near idle, 7 samples |"), 4)
        self.assertNotIn("Mesh transfer limits the frame", section)

    def test_nothing_is_concluded_about_the_bottleneck_while_another_metric_blocks(self):
        report = self.report("faster", "high", "near idle", blocked=True)
        self.assertEqual(report["verdict"], "inconclusive")
        self.assertNotIn("improvement", {row["result"] for row in report["decisions"]})
        self.assertEqual({row["device_against_host"] for row in report["placement"] if row["case"] == "grid-unlit"}, {"undecided"})
        section, blocking = placement_section(report), len(report["blocking"])
        self.assertEqual(section.count(f"No conclusion. The verdict is inconclusive, findings that block: {blocking}. Find the cause."), 2)
        self.assertNotRegex(section, "limits the frame|likely cause|cannot show the gain|Contradiction")


class BusTest(unittest.TestCase):
    launch = Launch("checks", "vulkan", "bus", 1, "baseline", "grid-unlit")
    receipt = {"started_ns": 1000, "finished_ns": 900_000}

    def setUp(self):
        self.root = Path(self.enterContext(TemporaryDirectory()))
        self.path = self.root / bus_log(self.launch)
        self.path.parent.mkdir(parents=True)

    def read(self, samples, gpu="Test GPU", unavailable=None, **receipt):
        save_json(self.path, {"gpu": gpu, "unavailable": unavailable, "samples": samples})
        run = measured(self.launch)
        run.cases["grid-unlit"].rows = [{"started": 1000, "finished": 3000}, {"started": 3000, "finished": 5000}]
        saved = {**self.receipt, "bus_sha256": sha256(self.path.read_bytes()).hexdigest(), **receipt}
        return read_bus(self.root, self.launch, saved, run)

    def test_only_samples_inside_the_measured_frames_count(self):
        before, inside, after = [2_000, 99_000, 5], [100_000, 300_000, 17_000_000], [400_000, 500_001, 5]
        self.assertEqual(self.read([before, inside, after]), Bus("high", None, 3, 1))
        self.assertEqual(self.read([[100_000, 200_000, 67_000], [200_000, 500_000, 15_000]]), Bus("near idle", None, 2, 2))

    def test_the_limit_between_near_idle_and_high_is_one_gigabyte_per_second(self):
        for rate, level in ((999_999, "near idle"), (1_000_000, "high"), (4_294_967_295, "high")):
            with self.subTest(rate=rate):
                self.assertEqual(self.read([[100_000, 300_000, rate]]).level, level)

    def test_the_recorded_rate_is_what_the_gpu_receives(self):
        sampled, received, sent = Event(), 17_000_000, 3

        class Nvml:
            def nvmlInit_v2(self):
                return 0

            nvmlShutdown = nvmlInit_v2

            def nvmlDeviceGetHandleByIndex_v2(self, index, device):
                return 0

            def nvmlDeviceGetName(self, device, name, length):
                name.value = b"Test GPU"
                return 0

            def nvmlDeviceGetPcieThroughput(self, device, counter, rate):
                rate._obj.value = {0: sent, 1: received}[counter]
                sampled.set()
                return 0

        with patch("compare.bus.ctypes.WinDLL", return_value=Nvml()), record_bus(self.path, {}):
            self.assertTrue(sampled.wait(30))
        record = json.loads(self.path.read_text(encoding="utf-8"))
        self.assertEqual((record["gpu"], record["unavailable"], {rate for _, _, rate in record["samples"]}), ("Test GPU", None, {received}))

    def test_a_counter_that_read_nothing_useful_is_unavailable(self):
        inside = [[100_000, 300_000, 15_000]]
        for fault, options, reason in (
            ("library missing", dict(samples=[], gpu=None, unavailable="nvml.dll is missing"), "nvml.dll is missing"),
            ("counter failed later", dict(samples=inside, unavailable="nvmlDeviceGetPcieThroughput returned 3"), "returned 3"),
            ("another GPU", dict(samples=inside, gpu="Other GPU"), "the counter reads Other GPU"),
            ("sampled too early", dict(samples=[[2_000, 99_000, 15_000]]), "no sample falls inside the measured frames"),
        ):
            with self.subTest(fault=fault):
                bus = self.read(**options)
                self.assertIsNone(bus.level)
                self.assertIn(reason, bus.reason)

    def test_changed_or_impossible_samples_are_rejected(self):
        for fault, samples, receipt, message in (
            ("changed later", [[100_000, 300_000, 5]], {"bus_sha256": "0" * 64}, "missing or changed bus samples"),
            ("not in the receipt", [[100_000, 300_000, 5]], {"bus_sha256": None}, "missing or changed bus samples"),
            ("overlapping", [[100_000, 300_000, 5], [200_000, 400_000, 5]], {}, "out of order or outside the launch"),
            ("after the launch", [[100_000, 900_001, 5]], {}, "out of order or outside the launch"),
            *((f"rate {rate}", [[100_000, 300_000, rate]], {}, "not unsigned counter readings")
              for rate in (-1, 4_294_967_296, float("nan"), 0.5, True, None)),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, message):
                self.read(samples, **receipt)

    def test_a_missing_library_is_recorded_with_its_reason(self):
        receipt = {}
        with patch("compare.bus.ctypes.WinDLL", side_effect=FileNotFoundError("Could not find module 'nvml.dll'")):
            with record_bus(self.path, receipt):
                pass
        self.assertEqual(json.loads(self.path.read_text(encoding="utf-8")),
                         {"gpu": None, "unavailable": "Could not find module 'nvml.dll'", "samples": []})
        self.assertEqual(receipt, {"bus_sha256": sha256(self.path.read_bytes()).hexdigest()})


class SavedRunTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(TemporaryDirectory())).resolve() / "original"

    def save_run(self, plan, builds, schedule, root=None, begin=10**12, cost=lambda launch: (0.02, 0.2)):
        root = root or self.root

        def save(plan, launch, identity, nonce, started):
            start = started // 100 + 12 * SECOND // 10
            placement = plan.get("placement", {}).get(build_side(launch))
            moved = copied(SCENES[launch.selection][4])
            rows = focused_rows(plan, launch, identity, nonce, start, (0.02, 0.1) if launch.mode == "bus" else cost(launch),
                                {"uploaded": moved} if placement == "device" else None,
                                device_local="true" if placement == "device" else "false")
            if launch.mode == "check":
                save_scene(root / launch.images, launch.selection)
            receipt = save_launch(root, plan, launch, rows, started)
            if placement:
                receipt["placement"] = placement
            if launch.mode == "bus":
                rate = 18_000_000 if placement == "host" else 15_000
                save_json(root / bus_log(launch), {"gpu": "Test GPU", "unavailable": None,
                                                   "samples": [[start * 100 + 1000, start * 100 + 21_000_000, rate]]})
                receipt["bus_sha256"] = sha256((root / bus_log(launch)).read_bytes()).hexdigest()
            return receipt

        steady = {"noise_ms": 0.0, "max_control_deviation_ms": 0.0, "floor_ms": 0.05, "limit_ms": 0.05, "calibration_unstable": False}
        modes = (plan["confirms"]["mode"],) if "confirms" in plan else [*MetricListTest.metrics][plan["profile"] == "placement":]
        save_run(root, self.root, plan, builds, schedule, save, {"limits": {
            f"{backend}/{mode}/{name}/{metric}": steady for backend in plan["backends"] for mode in modes
            for name in plan["workloads"] for metric in MetricListTest.metrics[mode]}}, begin)
        if "normal" in modes:
            save_redraw(root, plan)

    @staticmethod
    def edit(path, change):
        value = json.loads(path.read_text(encoding="utf-8"))
        change(value)
        save_json(path, value)

    def edit_receipt(self, mode, side, change):
        path = self.root / "launches.jsonl"
        receipts = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()]
        found = next(receipt for receipt in receipts if f"/{mode}/1-{side}-grid-unlit" in receipt["log"])
        change(found)
        path.write_text("".join(json.dumps(receipt) + "\n" for receipt in receipts), encoding="utf-8")
        return self.root / found["log"]

    def rejects(self, message):
        with self.assertRaisesRegex(ValueError, message):
            replay(self.root)

    def test_a_slower_caller_ends_a_moved_run_with_exit_1_and_its_name(self):
        plan = smoke(CALLERS)
        slower = lambda launch: (0.02 + 0.1 * (
            (launch.side, launch.mode, launch.selection) == ("candidate", "serialized", "caller-motion")), 0.2)
        self.save_run(plan, save_builds(self.root, plan), launches(plan), cost=slower)
        report = replay(self.root)
        self.assertEqual((report["verdict"], report["launches"]), ("regression", 184))
        self.assertEqual(report["blocking"], [
            {"backend": "d3d12", "mode": "serialized", "case": "caller-motion", "metric": f"cpu.{stat}", "result": "regression"}
            for stat in ("median", "p95", "p99")])
        moved = self.root.rename(self.root.with_name("moved"))
        result = subprocess.run([sys.executable, "-B", ROOT / "verification/benchmark.py", "compare", "--replay", moved],
                                text=True, capture_output=True)
        self.assertEqual(result.returncode, 1, result.stdout[-2000:] + result.stderr)
        self.assertIn("regression d3d12 serialized caller-motion cpu.median", result.stdout)

    def test_a_flag_in_place_of_a_zero_band_is_rejected(self):
        plan = smoke(CALLERS)
        self.save_run(plan, save_builds(self.root, plan), launches(plan))
        self.assertEqual(replay(self.root)["verdict"], "pass")
        self.edit(self.root / "calibration.json", lambda saved: saved["limits"]["d3d12/normal/caller-motion/cpu.median"].update(
            noise_ms=False))
        self.rejects("calibration bands differ from the saved controls")

    def save_confirmation(self):
        builds = save_builds(self.root, CALLERS)
        slower = lambda launch: (0.02, 0.2 + 0.1 * (
            (launch.block, launch.side, launch.mode, launch.selection) == ("repeat", "candidate", "serialized", "caller-scene-white")))
        self.save_run(CALLERS, builds, launches(CALLERS), cost=slower)
        root = self.root / "confirmations/d3d12-serialized"
        root.mkdir(parents=True)
        original = json.loads((self.root / "plan.json").read_text(encoding="utf-8"))
        plan = confirmation_plan(self.root, original, "d3d12", "serialized", "f" * 32, "Repeat the uncertain mode")
        self.save_run(plan, builds, launches(plan), root, begin=10**13)
        return root

    def test_an_uncertain_mode_can_be_confirmed_once_and_stays_open(self):
        root = self.save_confirmation()
        report = replay(self.root)
        self.assertEqual((report["verdict"], report["launches"]), ("inconclusive", 364))
        self.assertEqual([(row["case"], row["metric"]) for row in report["blocking"]], [("caller-scene-white", "completed_frame.median")])
        confirmed = replay(root)
        self.assertEqual((confirmed["verdict"], confirmed["launches"], confirmed["confirmation"]["shows"]), ("inconclusive", 120, "pass"))

    def test_a_confirmation_belongs_to_its_unchanged_earlier_run_on_the_same_host(self):
        root = self.save_confirmation()
        replay(root)
        another_driver = lambda record: record.get("initial", record.get("host"))["gpu"][0].update(DriverVersion="1.3")
        for fault, changes, reason in (
            ("another compiler", {self.root / "host.json": lambda record: record.update(jacket="0.48.0")},
             "does not match the evidence, revisions, inputs or rules"),
            ("early start", {root / "host.json": lambda record: record.update(started="2026-12-01T12:59:59+00:00")},
             "started before its original run finished"),
            ("another driver", dict.fromkeys(root.glob("*host.json"), another_driver), "different host or display setup"),
        ):
            saved = {path: path.read_bytes() for path in changes}
            for path, change in changes.items():
                self.edit(path, change)
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, reason):
                replay(root)
            for path, contents in saved.items():
                path.write_bytes(contents)
        root.with_name("vulkan-serialized").mkdir()
        with self.assertRaisesRegex(ValueError, "unexpected entries in confirmations: vulkan-serialized"):
            replay(root)

    def test_an_uneven_gain_passes_without_a_conclusion_for_its_api(self):
        def cost(launch):
            if (launch.mode, launch.side, launch.selection) != ("serialized", "candidate", "grid-unlit"):
                return 0.02, 0.6
            return 0.02, 0.15 if (launch.backend, launch.pair) == ("vulkan", 7) else 0.5

        self.save_run(PLACEMENT, save_builds(self.root, PLACEMENT), placement_launches(PLACEMENT), cost=cost)
        result = subprocess.run([sys.executable, "-B", ROOT / "verification/benchmark.py", "compare", "--replay", self.root],
                                text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stdout[-2000:] + result.stderr)
        report = json.loads(result.stdout.splitlines()[-1])
        self.assertEqual((report["verdict"], report["blocking"], report["launches"]), ("pass", [], 496))
        conclusions = {
            "vulkan": "No conclusion. The device side is faster in every pair, but the gain is too uneven to count.",
            "d3d12": "Mesh transfer limits the frame on this API."}
        self.assertEqual({row["backend"]: (row["result"], row["conclusion"]) for row in report["placement"] if "conclusion" in row},
                         {"vulkan": ("no-slowdown", conclusions["vulkan"]), "d3d12": ("improvement", conclusions["d3d12"])})
        readable = written_report(report)
        self.assertTrue(readable.startswith("# Comparison pass\n"))
        self.assertIn("| vulkan | grid-unlit | not slower | high, 1 samples | near idle, 1 samples |", readable)
        for backend, conclusion in conclusions.items():
            self.assertIn(f"\n- {backend}. {conclusion}\n", readable)

    def test_a_placement_run_rejects_every_wrong_label_and_changed_bus_samples(self):
        plan = {**smoke(PLACEMENT), "backends": ["vulkan"]}
        self.save_run(plan, save_builds(self.root, plan), placement_launches(plan))
        report = replay(self.root)
        self.assertEqual((report["verdict"], report["launches"]), ("pass", 128))
        self.assertEqual([(row["case"], row["placement"], row["level"], row["measured_samples"]) for row in report["bus"]], [
            ("grid-unlit", "host", "high", 1), ("grid-tiled", "host", "high", 1),
            ("grid-unlit", "device", "near idle", 1), ("grid-tiled", "device", "near idle", 1)])
        self.assertIn("A smoke run only shows that the experiment works.", placement_section(report))

        build = self.root / "candidate/build.json"
        self.edit(build, lambda record: record.update(placement="host"))
        self.rejects("candidate: the build names a different mesh placement")
        self.edit(build, lambda record: record.update(placement="device"))

        self.edit_receipt("serialized", "candidate", lambda receipt: receipt.update(placement="host"))
        self.rejects("1-candidate-grid-unlit.tsv: the receipt names host memory, expected device")
        self.edit_receipt("serialized", "candidate", lambda receipt: receipt.update(placement="device"))

        log = self.edit_receipt("bus", "baseline", lambda receipt: None)
        samples = log.with_name(log.stem + ".bus.json")
        saved = samples.read_bytes()
        samples.write_bytes(saved.replace(b"18000000", b"15000"))
        self.rejects("1-baseline-grid-unlit.tsv: missing or changed bus samples")
        samples.unlink()
        self.rejects("1-baseline-grid-unlit.tsv: .*bus.json")
        samples.write_bytes(saved)

        for mode in ("check", "serialized", "throughput", "bus"):
            log = self.edit_receipt(mode, "candidate", lambda receipt: None)
            saved = log.read_text(encoding="utf-8")
            for old, new, message in (
                ("\t1\ttrue\t68175780", "\t3\tfalse\t68175780", "frame 1: the device side draws from host memory"),
                ("\t68175780\t", "\t0\t", "creation: 2 native allocations, expected 1"),
            ):
                self.assertIn(old, saved)
                log.write_text(saved.replace(old, new), encoding="utf-8")
                self.edit_receipt(mode, "candidate", lambda receipt: receipt.update(log_sha256=sha256(log.read_bytes()).hexdigest()))
                with self.subTest(mode=mode, message=message):
                    self.rejects(f"1-candidate-grid-unlit.tsv: .*{message}")
            log.write_text(saved, encoding="utf-8")
            self.edit_receipt(mode, "candidate", lambda receipt: receipt.update(log_sha256=sha256(log.read_bytes()).hexdigest()))


class StandaloneTest(unittest.TestCase):
    def test_the_command_explains_itself_in_a_copy_with_only_the_verification_folder(self):
        with TemporaryDirectory() as directory:
            copy = Path(directory) / "verification"
            for folder in ("compare", "fixtures"):
                shutil.copytree(ROOT / "verification" / folder, copy / folder, ignore=shutil.ignore_patterns("__pycache__", ".build"))
            for path in (ROOT / "verification").glob("*.py"):
                shutil.copyfile(path, copy / path.name)
            result = subprocess.run([sys.executable, "-B", copy / "benchmark.py", "compare", "--help"], text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr[-2000:])
        self.assertIn("--profile", result.stdout)


if __name__ == "__main__":
    unittest.main()
