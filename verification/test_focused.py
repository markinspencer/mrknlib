from itertools import product
from pathlib import Path
import struct
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from compare.evidence import Case, Measurement
from compare.focused import RUNS, WORKLOADS, FocusedLaunch, launch_costs, opt_in_costs, pinned_metrics, read_focused
from compare.metadata import build_commands
from compare.native import mesh_draws
from compare.placement import bus_level, check_placement, check_plan, conclusion
from compare.scenes import FOCUSED_SCENES, check_focused_images, detail_range
from test_startup import D3D12, ROOT, VULKAN, checkout_sources, staged


FIRST, SECOND = (12, 93, 221), (13, 93, 221)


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
        width, height = FOCUSED_SCENES[name].size
        pixels = b"".join(bytes((blue, green, red, 0)) for red, green, blue in colors)
        header = struct.pack("<2sIHHI", b"BM", 54 + len(pixels), 0, 0, 54)
        path.write_bytes(header + struct.pack("<IiiHHIIiiII", 40, width, -height, 1, 32, 0, len(pixels), 0, 0, 0, 0) + pixels)

    @staticmethod
    def drawn(name):
        width, height = FOCUSED_SCENES[name].size
        ranges = [FOCUSED_SCENES[name].sample(x + 0.5, y + 0.5) for y in range(height) for x in range(width)]
        middles = [colors and tuple(round((low + high) / 2) for low, high in zip(*colors)) for colors in ranges]
        return [[color or background for color in middles] for background in (FIRST, SECOND)]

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
                self.assertEqual(lit.sample(x + 0.5, 300.5), (tuple(c - 1 for c in expected), tuple(c + 1 for c in expected)))
                self.assertEqual(unlit.sample(x + 0.5, 300.5), (self.base, self.base))
        for x, y in ((400, 309), (391, 300), (0, 10), (799, 589)):
            self.assertIsNone(lit.sample(x + 0.5, y + 0.5))

    def test_filters_match_their_definition_where_the_checker_shrinks(self):
        for center in (82, 192, 302):
            red = {mode: [FOCUSED_SCENES[mode].sample(x + 0.5, 154.5) for x in range(center - 4, center + 5)]
                   for mode in ("nearest", "linear", "trilinear")}
            self.assertEqual({(low[0], high[0]) for low, high in red["nearest"]}, {(0, 0), (240, 240)})
            self.assertTrue(any(0 < low[0] and high[0] < 240 for low, high in red["linear"]))
            self.assertTrue(all(117 < low[0] <= 120 <= high[0] < 123 for low, high in red["trilinear"]))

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


class FocusedReaderTest(unittest.TestCase):
    fields = ("allocations", "allocated_bytes", "frees", "live_bytes", "peak_bytes", "maps", "unmaps", "copies",
              "copied_buffer_bytes", "copied_image_bytes", "pipelines", "vertex_bindings", "index_bindings", "indexed_draws",
              "plain_draws")
    lit_grid = 86785872

    def lines(self, indexed=1, plain=0, mesh_bytes=lit_grid, warmup=1, frames=2, frame_maps=0, changes=None, draws=()):
        mesh = int(mesh_bytes > 0)
        added = {
            "ready": dict(allocations=2, allocated_bytes=70_000, live_bytes=70_000, maps=1, copies=1, copied_image_bytes=4),
            "textured": dict(allocations=1, allocated_bytes=65_536, live_bytes=65_536, copies=1, copied_image_bytes=24),
            "uploaded": dict(allocations=mesh, allocated_bytes=mesh_bytes, live_bytes=mesh_bytes, maps=mesh, unmaps=mesh),
            "warm": dict(allocations=2, allocated_bytes=4_000_000, live_bytes=4_000_000, pipelines=1,
                         indexed_draws=warmup * indexed, plain_draws=warmup * plain),
            "measured": dict(maps=frames * frame_maps, unmaps=frames * frame_maps,
                             indexed_draws=frames * indexed, plain_draws=frames * plain),
        }
        for stage, extra in (changes or {}).items():
            for field, value in extra.items():
                added[stage][field] = added[stage].get(field, 0) + value
        totals, rows = dict.fromkeys(self.fields, 0), []
        for stage, extra in added.items():
            for field, value in extra.items():
                totals[field] += value
            rows.append("\t".join(["NATIVE", stage, *(str(totals[field]) for field in self.fields)]))
        return ["RUN", "FRAME", "END", *rows, *("\t".join(map(str, ("DRAW", *row))) for row in draws), "MEMORY", "PASS"]

    @staticmethod
    def draw(frame, count, instances, allocation=3, size=lit_grid):
        return frame, allocation, allocation, size - 4 * count, count, instances, "false", 3, "false", size

    def read(self, lines, name="grid-lit", backend="vulkan", inspecting=True, warmup=1, samples=1):
        self.common = []
        return read_focused(lines, name, backend, inspecting, warmup, samples,
                            lambda lines, work, frames: self.common.append((lines, work.size, frames)))

    def grid_draws(self, **changes):
        return [self.draw(frame, 9289740, 1, **changes) for frame in (1, 2)]

    def test_native_records_are_read_here_and_all_others_by_the_common_reader(self):
        self.read(self.lines(draws=self.grid_draws()))
        self.assertEqual(self.common, [(["RUN", "FRAME", "END", "MEMORY", "PASS"], (1280, 720), 2)])
        self.read(self.lines(warmup=15, frames=100), inspecting=False, warmup=15, samples=100)
        self.assertEqual(self.common, [(["RUN", "FRAME", "END", "MEMORY", "PASS"], (1280, 720), 100)])

    def test_every_workload_accepts_its_own_calls_and_sizes(self):
        for name, batches, plain, size, mapped in (
            ("caller-motion", (), 2, 0, 1), ("caller-scene", ((6, 1), (6, 1), (6, 4)), 1, 104, 1),
            ("caller-scene-white", ((6, 1), (6, 1), (6, 4)), 1, 104, 1),
            ("matched-lit", ((36, 1024), (36, 1)), 0, 848, 1), ("matched-unlit", ((36, 1024), (36, 1)), 0, 584, 1),
            ("nearest", ((6, 3),), 0, 104, 1), ("linear", ((6, 3),), 0, 104, 1), ("trilinear", ((6, 3),), 0, 104, 1),
            ("grid-lit", ((9289740, 1),), 0, 86785872, 1), ("grid-unlit", ((9289740, 1),), 0, 68175780, 0),
            ("grid-tiled", ((145164, 64),), 0, 1071036, 1),
        ):
            draws = [self.draw(frame, *batch, size=size) for frame in (1, 2) for batch in batches]
            for backend, maps in (("vulkan", 0), ("d3d12", mapped)):
                with self.subTest(workload=name, backend=backend):
                    self.read(self.lines(len(batches), plain, size, frame_maps=maps, draws=draws), name, backend)
        self.assertEqual(len(WORKLOADS), 11)

    def test_wrong_draws_are_rejected(self):
        copies = lambda count, rest: [self.draw(frame, 36, n, size=848) for frame in (1, 2) for n in (count, rest)]
        for fault, name, draws, message in (
            ("one copy lost", "matched-lit", copies(1023, 1), r"frame 1: drew \[\(36, 1023\), \(36, 1\)\]"),
            ("all copies in one batch", "matched-lit", copies(1024, 0), r"frame 1: drew \[\(36, 1024\), \(36, 0\)\]"),
            ("grid drawn twice as instances", "grid-lit", [self.draw(1, 9289740, 2), self.draw(2, 9289740, 1)],
             r"frame 1: drew \[\(9289740, 2\)\]"),
            ("second frame not traced", "grid-lit", [self.draw(1, 9289740, 1)], "missing or extra native draw frames"),
            ("grid moved in frame 2", "grid-lit", [self.draw(1, 9289740, 1), self.draw(2, 9289740, 1, allocation=9)],
             "the mesh moved to another allocation"),
        ):
            indexed, size = (2, 848) if name == "matched-lit" else (1, self.lit_grid)
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, message):
                self.read(self.lines(indexed, mesh_bytes=size, draws=draws), name)

    def test_a_second_upload_or_other_new_work_is_rejected(self):
        size = self.lit_grid
        upload = dict(allocations=1, allocated_bytes=size, live_bytes=size, maps=1, unmaps=1)
        copy = dict(copies=1, copied_buffer_bytes=size)
        for fault, changes, message in (
            ("grid uploaded twice", {"uploaded": upload}, "creation: 2 live mesh allocations, expected 1"),
            ("grid written twice", {"uploaded": dict(maps=1, unmaps=1)}, "creation: 2 native maps, expected 1"),
            ("grid copied again in the warm-up", {"uploaded": copy, "warm": copy}, "creation: 173571744 copied bytes"),
            ("grid uploaded while measuring", {"measured": upload}, "frames: 1 native allocations, expected 0"),
            ("grid rewritten while measuring", {"measured": dict(maps=1, unmaps=1)}, "frames: 1 native maps, expected 0"),
            ("grid copied while measuring", {"measured": copy}, "frames: 1 native copies, expected 0"),
            ("unlit grid created", {"uploaded": dict(live_bytes=68175780 - size)}, "creation: 68175780 live bytes"),
            ("pipeline built while measuring", {"measured": dict(pipelines=1)}, "frames: 1 native pipelines, expected 0"),
            ("frame without the grid", {"measured": dict(indexed_draws=-1)}, "frames: 1 native indexed_draws, expected 2"),
            ("extra text", {"measured": dict(plain_draws=1)}, "frames: 1 native plain_draws, expected 0"),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, message):
                self.read(self.lines(changes=changes, draws=self.grid_draws()))

    def test_one_copy_of_the_mesh_to_other_memory_is_accepted_before_measuring(self):
        moved = dict(allocations=1, frees=1, copies=1, copied_buffer_bytes=self.lit_grid)
        self.read(self.lines(changes={"uploaded": moved}, draws=self.grid_draws()))

    def test_traces_in_timed_launches_and_misplaced_records_are_rejected(self):
        lines = self.lines(draws=self.grid_draws())
        for fault, changed, inspecting, message in (
            ("draws traced while timing", lines, False, "a timed launch traced its native draws"),
            ("stage missing", [line for line in lines if not line.startswith("NATIVE\twarm")], True, "native work stages"),
            ("other record inside", [*lines[:4], "FRAME\t2", *lines[4:]], True, "between END and MEMORY, got FRAME"),
            ("log cut short", lines[:-2], True, "missing END or MEMORY record"),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, message):
                self.read(changed, inspecting=inspecting)


class FocusedCostTest(unittest.TestCase):
    def test_texture_mesh_and_draw_costs_stay_apart(self):
        stages = (dict(live_bytes=1_000, copied_image_bytes=4), dict(live_bytes=24_552, copied_image_bytes=21_848),
                  dict(live_bytes=24_664, copied_image_bytes=21_848),
                  dict(live_bytes=441_184, copied_image_bytes=21_848, copied_buffer_bytes=104, pipelines=1),
                  dict(live_bytes=441_184, copied_image_bytes=21_848, copied_buffer_bytes=104, pipelines=1))
        works = [dict.fromkeys(FocusedReaderTest.fields, 0) | stage for stage in stages]
        frame = {"cpu": 4, "frame": 32, "completed_frame": 40, "acquire": -1, "slot": 2, "blocked": 0, "submit": 2,
                 "present": 6, "drain": 8}
        measurement = Measurement((), 2000, (9000, 8000, 60, 14), (), {"trilinear": Case("", [frame] * 2, 20, 0)})
        setup = {"texture_ms": 30, "mesh_ms": 7, "texture_bytes": 23_552, "mesh_bytes": 112, "copied_image_bytes": 21_844,
                 "copied_mesh_bytes": 104, "live_bytes": 441_184, "pipelines": 1}
        for mode, completed in (("normal", {}), ("serialized", {"draw_completed_ms": 20}), ("throughput", {"draw_completed_ms": 5})):
            with self.subTest(mode=mode):
                self.assertEqual(launch_costs(FocusedLaunch(measurement, works, {}), mode, "trilinear"),
                                 setup | {"draw_cpu_ms": 2, "draw_frame_ms": 16} | completed)

    def test_costs_are_differences_within_one_pair_and_side(self):
        base = {("vulkan", "baseline", 1): 10, ("vulkan", "baseline", 2): 20, ("vulkan", "candidate", 1): 100}
        costs = {(*group, name): {"draw_cpu_ms": level + extra, "texture_bytes": 5 * extra}
                 for group, level in base.items()
                 for name, extra in (("nearest", 0), ("linear", 1), ("trilinear", 4), ("matched-lit", 9), ("matched-unlit", 7))}
        report = opt_in_costs(costs)
        medians = {key: value["median"] for key, value in report.items() if key[-1] == "draw_cpu_ms"}
        self.assertEqual(medians, {(*side, feature, plain, "draw_cpu_ms"): extra
                                   for side in (("vulkan", "baseline"), ("vulkan", "candidate"))
                                   for feature, plain, extra in (("linear", "nearest", 1), ("trilinear", "nearest", 4),
                                                                 ("matched-lit", "matched-unlit", 2))})
        self.assertEqual(report["vulkan", "baseline", "trilinear", "nearest", "texture_bytes"]["median"], 20)
        self.assertEqual(report["vulkan", "baseline", "trilinear", "nearest", "texture_bytes"]["count"], 2)

    def test_a_missing_partner_is_reported(self):
        with self.assertRaisesRegex(ValueError, "grid-lit has no grid-unlit launch in pair 1"):
            opt_in_costs({("vulkan", "baseline", 1, "grid-lit"): {"draw_cpu_ms": 1}})


class FocusedDriverTest(unittest.TestCase):
    def test_the_focused_profile_builds_one_driver_for_each_backend(self):
        self.assertEqual(set(build_commands(["vulkan", "d3d12"], 3, "focused")),
                         {"shaders-vulkan.log", "focused-vulkan.log", "shaders-d3d12.log", "focused-d3d12.log"})


class PlacementTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sources = checkout_sources()

    @staticmethod
    def drawn(device_local):
        return mesh_draws([[str(value) for value in (frame, 4, 4, 49626912, 9289740, 1, "false", 1, device_local, 86785872)]
                           for frame in (1, 2)], 86785872)

    def test_the_device_side_differs_from_the_host_side_only_in_mesh_placement(self):
        host = staged(self.sources, profile="focused")
        device = staged(self.sources, profile="focused", placement="device")
        self.assertEqual((host.drivers, host.unchanged), (device.drivers, device.unchanged))
        changed = {name for name in host.patched if host.patched[name] != device.patched[name]}
        self.assertEqual(changed, {VULKAN, D3D12})
        for path, copy in ((VULKAN, "counted_vkCmdCopyBuffer"), (D3D12, "counted_ID3D12GraphicsCommandList_CopyBufferRegion")):
            before, after = host.patched[path].decode(), device.patched[path].decode()
            with self.subTest(module=path):
                self.assertNotIn("place_mesh", before)
                self.assertEqual(after.count("place_mesh(*mesh.storage)") + after.count("place_mesh(storage, "), 1)
                self.assertEqual(after.count(f"{copy}("), 1)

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
        for path, anchor in ((VULKAN, "    mesh.storage.mapped = null;\n"),
                             (D3D12, "            ID3D12Resource_Unmap(storage, 0, null);\n")):
            with self.subTest(module=path), self.assertRaises(ValueError):
                staged({**self.sources, path: self.sources[path].replace(anchor, "")}, profile="focused", placement="device")

    def test_only_a_host_baseline_and_a_device_candidate_are_compared(self):
        check_plan({"baseline": "host", "candidate": "device"})
        for sides in ({"baseline": "host", "candidate": "host"}, {"baseline": "device", "candidate": "device"},
                      {"baseline": "device", "candidate": "host"}, None):
            with self.subTest(sides=sides), self.assertRaisesRegex(ValueError, "host baseline and a device candidate"):
                check_plan(sides)

    def test_each_side_must_draw_from_its_own_memory(self):
        check_placement(self.drawn("false"), "host")
        check_placement(self.drawn("true"), "device")
        for placement, draws, message in (
            ("device", self.drawn("false"), "frame 1: the device side draws from host memory"),
            ("host", self.drawn("true"), "frame 1: the host side draws from device memory"),
            ("device", {**self.drawn("true"), 2: self.drawn("false")[2]}, "frame 2: the device side draws from host memory"),
            ("device", {}, "no traced draws"),
        ):
            with self.subTest(message=message), self.assertRaisesRegex(ValueError, message):
                check_placement(draws, placement)

    def test_the_bus_counter_only_separates_high_from_idle(self):
        self.assertEqual([bus_level(rates) for rates in ([17.1, 18.4, 20.3], [4.1], [0.015, 0.067, 0.0], [])],
                         ["high", "high", "idle", None])

    def test_conclusions_need_the_right_evidence(self):
        for result, host, device, words in (
            ("faster", "high", "idle", "Mesh transfer limits the frame"), ("faster", None, None, "Placement matters"),
            ("faster", "high", "high", "Contradiction"), ("faster", "idle", "idle", "Contradiction"),
            ("no difference", "high", "idle", "does not limit the frame"), ("no difference", "idle", "idle", "not read again"),
            ("no difference", None, None, "not measured"), ("slower", "high", "idle", "No conclusion"),
        ):
            with self.subTest(result=result, host=host, device=device):
                self.assertIn(words, conclusion(result, host, device))


if __name__ == "__main__":
    unittest.main()
