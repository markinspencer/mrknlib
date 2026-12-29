from fractions import Fraction
from hashlib import sha256
from io import BytesIO
from itertools import pairwise
import json
from pathlib import Path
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
from compare.evidence import Launch
from compare.instrument import digest
from compare.metadata import build_artifacts, build_commands, build_side, launch_binary, launch_command
from compare.native import check_startup_draws, check_startup_work
from compare.report import readable_report
from compare.runner import confirmation_plan, prepared_sources, replay, validate_plan
from compare.scenes import STARTUP_SCENES, check_startup_images
from compare.startup import (APPROVED_LIMITS, Startup, read_startup_launch, require_quiet, startup_bands, startup_launches,
                             startup_report)
from fixtures.startup_controls import CONTROLS, DRIVER
from test_comparison import LIT_MESH_RELEASE, released_sources, save_build


ROOT = Path(__file__).resolve().parents[1]
REVISION = "a" * 40
VULKAN = "modules/mrknlib/vulkan/module.jai"
D3D12 = "modules/mrknlib/d3d12/module.jai"
D3D12_MESHES = "modules/mrknlib/d3d12/meshes.jai"
STARTUP_FILES = {
    "verification/compare/native_probe.jai", "verification/compare/native_vulkan.jai",
    "verification/compare/native_d3d12.jai", "verification/fixtures/compare_scene.jai",
    "verification/fixtures/compare_settle.jai", "verification/fixtures/compare_startup.jai",
}
PROFILE_FILES = {profile: [f"verification/fixtures/{name}.jai" for name in names] for profile, names in {
    "startup": ("compare_scene", "compare_settle", "compare_startup"),
    "focused": ("compare_scene", "compare_focused", "lighting_scene"),
}.items()}


def checkout_sources():
    files = (path for folder in ("modules/mrknlib", "verification/compare", "verification/fixtures")
             for path in (ROOT / folder).rglob("*.jai") if "legacy" not in path.parts)
    return {path.relative_to(ROOT).as_posix(): path.read_text(encoding="utf-8") for path in files}


def staged(sources, support=ROOT, profile="startup", placement="host"):
    data = BytesIO()
    with ZipFile(data, "w") as archive:
        archive.comment = REVISION.encode()
        for name, source in sources.items():
            archive.writestr(name, source)
        return reconstruct(archive, support, REVISION, f"{REVISION}-{'b' * 32}", False, 3, profile, placement)


class NativeCallTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sources = checkout_sources()

    def test_an_uncounted_native_call_stops_the_build_and_is_named(self):
        for path, line, name in (
            (VULKAN, "vkCmdCopyBuffer2(commands, *copy);", "vkCmdCopyBuffer2"),
            (VULKAN, "vkFlushMappedMemoryRanges(device, 1, *range);", "vkFlushMappedMemoryRanges"),
            (VULKAN, "copy: PFN_vkCmdCopyBuffer;", "PFN_vkCmdCopyBuffer"),
            (VULKAN, "copy :: (list: *void) #foreign vulkan;", "copy"),
            (D3D12, "ID3D12GraphicsCommandList_CopyTiles(commands, image);", "ID3D12GraphicsCommandList_CopyTiles"),
            (D3D12, "upload := ID3D12GraphicsCommandList_CopyResource;", "ID3D12GraphicsCommandList_CopyResource"),
            (D3D12, "list.vtable.CopyResource(list, target, source);", ".vtable.CopyResource"),
            (D3D12, "CopyResource: #type (*List, *void, *void) #cpp_method;", "CopyResource"),
            ("modules/mrknlib/vulkan/staging.jai", "vkCmdCopyImage(commands, *copy);", "vkCmdCopyImage"),
            (VULKAN, "vkCmdCopyImage(commands, *copy);", "vkCmdCopyImage"),
            (VULKAN, "vkCmdResolveImage(commands, *resolve);", "vkCmdResolveImage"),
            ("modules/mrknlib/draw_data.jai", "vkCmdCopyBuffer(commands, a, b, 1, *region);", "vkCmdCopyBuffer"),
        ):
            with self.subTest(call=line):
                changed = {**self.sources, path: f"{self.sources.get(path, '')}\n{line}\n"}
                with self.assertRaisesRegex(ValueError, f"{path}: unreviewed native calls: {re.escape(name)}\\."):
                    staged(changed)

    def test_changed_counters_or_startup_drivers_are_rejected(self):
        with TemporaryDirectory() as directory:
            support = Path(directory)
            for name, source in self.sources.items():
                (support / name).parent.mkdir(parents=True, exist_ok=True)
                (support / name).write_text(source, encoding="utf-8")
            older = {name: source for name, source in self.sources.items() if name not in STARTUP_FILES}
            staged(older, support)
            for name in sorted(STARTUP_FILES):
                changed = self.sources[name] + "\n"
                with self.subTest(changed_in="runner", file=name):
                    (support / name).write_text(changed, encoding="utf-8")
                    with self.assertRaisesRegex(ValueError, f"unreviewed runner source: {name}"):
                        staged(older, support)
                    (support / name).write_text(self.sources[name], encoding="utf-8")
                with self.subTest(changed_in="revision", file=name):
                    with self.assertRaisesRegex(ValueError, f"source archive differs from the runner: {name}"):
                        staged({**self.sources, name: changed})

    def test_an_older_revision_runs_the_same_startup_drivers_and_counters(self):
        older = {name: source for name, source in self.sources.items() if name not in STARTUP_FILES}
        self.assertEqual(staged(older), staged(self.sources))

    def test_a_release_before_the_raylib_calls_keeps_its_own_startup_and_focused_drivers(self):
        released = released_sources()
        for profile, files in PROFILE_FILES.items():
            with self.subTest(profile=profile):
                without_drivers = {name: source for name, source in released.items() if name not in files}
                prepared = staged(without_drivers, profile=profile)
                self.assertEqual(prepared.adapter, "frame owner")
                self.assertEqual({name: prepared.drivers[name].decode() for name in files},
                                 {name: released[name] for name in files})
                self.assertEqual(prepared, staged(released, profile=profile))

    def test_a_release_with_the_lit_mesh_calls_runs_only_its_own_startup_and_focused_drivers(self):
        released = released_sources(LIT_MESH_RELEASE)
        for profile, files in PROFILE_FILES.items():
            prepared = staged(released, profile=profile)
            self.assertEqual(prepared.adapter, "raylib calls")
            for name in files:
                with self.subTest(profile=profile, file=name):
                    self.assertEqual(prepared.drivers[name].decode(), released[name])
                    with self.assertRaisesRegex(ValueError, f"unreviewed workload driver: {name}"):
                        staged({**released, name: released[name] + "\n"}, profile=profile)

    def test_no_native_profile_copies_a_window_picture_without_counting_it(self):
        for command in ("vkCmdCopyImage(", "vkCmdResolveImage("):
            self.assertIn(command, self.sources[VULKAN])
            for profile in PROFILE_FILES:
                with self.subTest(command=command, profile=profile):
                    self.assertNotIn(command.encode(), staged(self.sources, profile=profile).patched[VULKAN])

    def test_common_profile_measures_the_same_sources_with_and_without_startup_files(self):
        older = {name: source for name, source in self.sources.items() if name not in STARTUP_FILES}
        common = staged(self.sources, profile="common")
        self.assertEqual(common, staged(older, profile="common"))
        for name, data in (common.patched | common.drivers).items():
            with self.subTest(file=name):
                self.assertNotIn(name, STARTUP_FILES)
                self.assertNotRegex(data.decode(), r"counted_|native_probe")

    def test_startup_profile_builds_its_own_driver_for_each_backend(self):
        commands = build_commands(["vulkan", "d3d12"], 3, "startup")
        self.assertEqual(set(commands), {"shaders-vulkan.log", "startup-vulkan.log", "shaders-d3d12.log", "startup-d3d12.log"})
        for backend in ("vulkan", "d3d12"):
            self.assertEqual(commands[f"startup-{backend}.log"], [
                "jaic", "verification/fixtures/compare_startup.jai", "-import_dir", "modules", "-o", "-exe",
                f"build/startup-{backend}.exe", "-", f"mrkn_backend={backend}"])


def write_bmp(path, image, size=(1280, 720)):
    width, height = size
    pixels = bytearray(width * height * 4)
    pixels[0::4], pixels[1::4], pixels[2::4] = image[2::3], image[1::3], image[0::3]
    header = struct.pack("<2sIHHI", b"BM", 54 + len(pixels), 0, 0, 54)
    path.write_bytes(header + struct.pack("<IiiHHIIiiII", 40, width, -height, 1, 32, 0, len(pixels), 0, 0, 0, 0) + pixels)


class StartupSceneTest(unittest.TestCase):
    first, last = (12, 93, 221), (13, 93, 221)
    unlit = ((221, 65, 46), (28, 175, 117), (44, 105, 231), (67, 46, 98), (253, 205, 54), (31, 194, 205))
    lit = ((179, 53, 37), (23, 142, 95), (36, 85, 187), (54, 37, 79), (205, 166, 44), (25, 157, 166))
    ambient_only = ((55, 16, 12), (7, 44, 29), (11, 26, 58), (17, 12, 25), (63, 51, 14), (8, 49, 51))

    @staticmethod
    def pixel(image, x, y):
        return tuple(image[3 * (y * 1280 + x):][:3])

    write_bmp = staticmethod(write_bmp)

    def test_burst_fills_eight_separate_regions_with_the_texture_and_marker(self):
        for name, colors in (("burst-unlit", self.unlit), ("burst-lit", self.lit)):
            image = STARTUP_SCENES[name].image(self.first)
            covered = 0
            for index in range(8):
                x, y = 32 + 320 * (index % 4), 110 + 360 * (index // 4)
                with self.subTest(scene=name, region=index):
                    corners = [(x, y), (x + 255, y), (x, y + 139), (x + 255, y + 139)]
                    self.assertEqual([self.pixel(image, *corner) for corner in corners],
                                     [colors[0], colors[2], colors[3], colors[5]])
                    outside = [(x - 1, y), (x, y - 1), (x + 256, y + 139), (x + 255, y + 140)]
                    self.assertEqual([self.pixel(image, *point) for point in outside], [self.first] * 4)
                    self.assertEqual([self.pixel(image, x + 150, y + dy) for dy in (69, 70)], [colors[1], colors[4]])
                covered += 256 * 140
            background = sum(image[i:i + 3] == bytes(self.first) for i in range(0, len(image), 3))
            self.assertEqual(background, 1280 * 720 - covered)
            marker = [self.pixel(image, *point) for point in ((38, 129), (57, 148), (37, 129), (38, 128), (58, 148))]
            self.assertEqual(marker, [colors[4], colors[4], colors[0], colors[0], colors[0]])

    def test_single_grids_match_the_reviewed_large_mesh_captures(self):
        reviewed = json.loads((ROOT / "verification/compare/rgb-hashes.json").read_text(encoding="utf-8"))
        for name, grid in (("small-unlit", "small"), ("large-unlit", "large")):
            for background, capture in (((17, 24, 39), 1), ((39, 17, 24), 9)):
                with self.subTest(scene=name, capture=capture):
                    self.assertEqual(sha256(STARTUP_SCENES[name].image(background)).hexdigest(),
                                     reviewed[f"{grid}-{capture}.bmp"])

    def test_captures_reject_one_wrong_pixel_a_stale_frame_a_missing_mesh_and_lost_normals(self):
        scene = STARTUP_SCENES["burst-lit"]
        good = scene.image(self.first)
        one_pixel = good[:-1] + bytes([good[-1] ^ 1])
        missing = bytearray(good)
        for y in range(470, 610):
            missing[3 * (y * 1280 + 992):3 * (y * 1280 + 1248)] = bytes(self.first) * 256
        flat = bytearray(good)
        for color, ambient in zip(self.lit, self.ambient_only):
            flat = flat.replace(bytes(color), bytes(ambient))
        with TemporaryDirectory() as directory:
            path = Path(directory)
            self.write_bmp(path / "burst-lit-1.bmp", good)
            self.write_bmp(path / "burst-lit-16.bmp", scene.image(self.last))
            check_startup_images(path, "burst-lit")
            for fault, image in (("one pixel", one_pixel), ("eighth mesh missing", missing), ("normals lost", flat)):
                with self.subTest(fault=fault):
                    self.write_bmp(path / "burst-lit-1.bmp", image)
                    with self.assertRaisesRegex(ValueError, "burst-lit-1.bmp differs"):
                        check_startup_images(path, "burst-lit")
            self.write_bmp(path / "burst-lit-1.bmp", good)
            self.write_bmp(path / "burst-lit-16.bmp", good)
            with self.subTest(fault="stale last frame"), self.assertRaisesRegex(ValueError, "burst-lit-16.bmp differs"):
                check_startup_images(path, "burst-lit")


NATIVE_FIELDS = (
    "allocations", "allocated_bytes", "frees", "live_bytes", "peak_bytes", "maps", "unmaps", "copies",
    "copied_buffer_bytes", "copied_image_bytes", "pipelines", "vertex_bindings", "index_bindings", "indexed_draws", "plain_draws",
)
MESH_BYTES = {"small-unlit": 1071036, "small-lit": 1365264, "burst-unlit": 1071036, "burst-lit": 1365264,
              "large-unlit": 68175780, "large-lit": 86785872}


def native_rows(name, backend, changes=None):
    meshes = 8 if name.startswith("burst") else 1
    memory = meshes * (MESH_BYTES[name] + 4096)
    frame_maps = int(name.endswith("-lit") and backend == "d3d12")
    added = {"primed": dict(allocations=5, allocated_bytes=9_000_000, live_bytes=8_000_000, peak_bytes=8_500_000,
                            frees=1, maps=3, unmaps=2, copies=1, pipelines=1, indexed_draws=meshes),
             "created": dict(allocations=meshes, allocated_bytes=memory, live_bytes=memory, maps=meshes, unmaps=meshes)}
    for frame in range(1, 17):
        added[str(frame)] = dict(maps=frame_maps, unmaps=frame_maps, indexed_draws=meshes,
                                 vertex_bindings=meshes, index_bindings=meshes)
    for stage, extra in (changes or {}).items():
        for field, value in extra.items():
            added[stage][field] = added[stage].get(field, 0) + value
    totals, rows = dict.fromkeys(NATIVE_FIELDS, 0), []
    for stage, extra in added.items():
        for field, value in extra.items():
            totals[field] += value
        totals["peak_bytes"] = max(totals["peak_bytes"], totals["live_bytes"])
        rows.append([stage, *(str(totals[field]) for field in NATIVE_FIELDS)])
    return rows


class StartupWorkTest(unittest.TestCase):
    mesh_bytes = MESH_BYTES
    rows = staticmethod(native_rows)

    def check(self, rows, name="burst-unlit", backend="vulkan"):
        check_startup_work(rows, STARTUP_SCENES[name], backend)

    def test_one_allocation_per_mesh_and_no_later_uploads_is_accepted(self):
        for name in self.mesh_bytes:
            for backend in ("vulkan", "d3d12"):
                with self.subTest(scene=name, backend=backend):
                    self.check(self.rows(name, backend), name, backend)

    def test_missing_work_and_hidden_uploads_are_rejected_with_their_frame(self):
        size = self.mesh_bytes["burst-unlit"]
        for fault, changes, message in (
            ("seven meshes created", {"created": dict(allocations=-1, maps=-1, unmaps=-1)}, "creation: 7 native allocations, expected 8"),
            ("undersized memory", {"created": dict(allocated_bytes=-50_000, live_bytes=-50_000)}, "creation: .* live bytes"),
            ("mesh never written", {"created": dict(maps=-1, unmaps=-1)}, "creation: 7 maps and 7 unmaps"),
            ("mesh left mapped", {"created": dict(unmaps=-1)}, "creation: 8 maps and 7 unmaps"),
            ("pipeline built after the primer", {"1": dict(pipelines=1)}, "frame 1: 1 native pipelines, expected 0"),
            ("seven draws", {"2": dict(indexed_draws=-1)}, "frame 2: 7 native indexed_draws, expected 8"),
            ("unexpected plain draw", {"4": dict(plain_draws=1)}, "frame 4: 1 native plain_draws, expected 0"),
            ("new buffer in frame 2", {"2": dict(allocations=1)}, "frame 2: 1 native allocations, expected 0"),
            ("mesh freed in frame 5", {"5": dict(frees=1, live_bytes=-size)}, "frame 5: 1 native frees, expected 0"),
            ("mapped upload in frame 3", {"3": dict(maps=1, unmaps=1)}, "frame 3: 1 native maps, expected 0"),
            ("copied upload in frame 3", {"3": dict(copies=1, copied_buffer_bytes=size)}, "frame 3: 1 native copies"),
            ("copied upload in frame 16", {"16": dict(copies=1, copied_buffer_bytes=size)}, "frame 16: 1 native copies"),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, message):
                self.check(self.rows("burst-unlit", "vulkan", changes))

    def test_a_storage_change_may_copy_the_mesh_bytes_once_before_frame_1_is_submitted(self):
        size = 8 * self.mesh_bytes["burst-unlit"]
        for stage in ("created", "1"):
            with self.subTest(copied_in=stage):
                self.check(self.rows("burst-unlit", "vulkan", {stage: dict(copies=8, copied_buffer_bytes=size)}))
        for fault, changes, message in (
            ("part of the bytes", {"1": dict(copies=7, copied_buffer_bytes=size * 7 // 8)}, "frame 1: 7 native copies"),
            ("copied twice", {stage: dict(copies=8, copied_buffer_bytes=size) for stage in ("created", "1")}, "frame 1: 8 native"),
            ("deferred to frame 2", {"2": dict(copies=8, copied_buffer_bytes=size)}, "frame 2: 8 native copies"),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, message):
                self.check(self.rows("burst-unlit", "vulkan", changes))

    def test_incomplete_or_reordered_stages_are_rejected(self):
        rows = self.rows("burst-unlit", "vulkan")
        for fault, changed in (("frame 16 missing", rows[:-1]), ("primer missing", rows[1:]), ("frames swapped", [*rows[:-2], rows[-1], rows[-2]])):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, "native work stages"):
                self.check(changed)


def draw_rows(meshes=8, offset=490380, indices=145164, size=1071040):
    return [[str(value) for value in (frame, 5 + mesh, 5 + mesh, offset, indices, 1, "false", 3, "false", size)]
            for frame in range(1, 17) for mesh in range(meshes)]


class StartupDrawTest(unittest.TestCase):
    rows = staticmethod(draw_rows)

    def test_eight_meshes_drawn_from_their_own_memory_in_every_frame_are_accepted(self):
        check_startup_draws(self.rows(), STARTUP_SCENES["burst-unlit"], 13)

    def test_wrong_mesh_identity_or_memory_state_is_rejected(self):
        frame_3 = 2 * 8

        def edit(row, **fields):
            columns = ("frame", "vertices", "indices", "offset", "count", "instances", "mapped", "kind", "device_local",
                       "bytes")
            rows = self.rows()
            for field, value in fields.items():
                rows[row][columns.index(field)] = str(value)
            return rows

        for fault, rows, message in (
            ("mesh missing", self.rows()[:7] + self.rows()[8:], "frame 1: 7 draws, expected 8"),
            ("first mesh drawn twice", edit(7, vertices=5, indices=5), "frame 1: 7 different mesh allocations"),
            ("mesh replaced in frame 3", edit(frame_3, vertices=4, indices=4), "frame 3: mesh allocations changed"),
            ("memory the launch never allocated", edit(7, vertices=13, indices=13), "frame 1: vertices from allocation 13 .* one of the 13 allocations"),
            ("index data elsewhere", edit(0, indices=6), "frame 1: vertices from allocation 5 and indices from allocation 6"),
            ("released memory", edit(0, vertices=-1, indices=-1), "frame 1: vertices from allocation -1"),
            ("mapped while drawn", edit(frame_3, mapped="true"), "frame 3: allocation 5 is mapped"),
            ("part of the first mesh", edit(0, count=145161), "frame 1: drew 145161 indices"),
            ("part of the eighth mesh", edit(7, count=145161), "frame 1: drew 145161 indices"),
            ("index data past the end", edit(0, offset=490384 + 4), "frame 1: mesh data exceeds its allocation"),
            ("frame 16 missing", self.rows()[:-8], "missing or reordered native draw frames"),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, message):
                check_startup_draws(rows, STARTUP_SCENES["burst-unlit"], 13)


WORKLOADS = ["burst-unlit", "burst-lit", "small-unlit", "small-lit", "large-unlit", "large-lit"]
BURST, SMALL_AND_LARGE = {"burst": 1.0}, {"small": 0.5, "large": 16.7}
PLAN = {"schema": 4, "profile": "startup", "run_id": "c" * 32, "baseline": "a" * 40, "candidate": "b" * 40,
        "backends": ["vulkan", "d3d12"], "smoke": False, "full_reason": "Check startup", "pairs": 20, "warmup": 1,
        "samples": 16, "workloads": WORKLOADS, "limits": BURST, "proposed_limits": SMALL_AND_LARGE,
        "outside_load": {"cores": 2.0, "launches": 10}}
APPROVED_PLAN = {**PLAN, "limits": BURST | SMALL_AND_LARGE, "proposed_limits": {}}
CONTROL_PLAN = {**{name: value for name, value in PLAN.items() if name != "full_reason"}, "smoke": True,
                "backends": ["vulkan"], "workloads": ["burst-unlit", "burst-lit"], "proposed_limits": {},
                "control": "frame-2-delay"}
INPUTS = "{}:12706534349578957382:11512339679188433520"
GRIDS = {"small": (24519, 145164, INPUTS.format("11447545346148435492:13672306412581278472")),
         "large": (1550841, 9289740, INPUTS.format("18358945340558575469:11685777228899089250"))}
DEVICES = {"vulkan": ("Vulkan Test GPU B8G8R8A8_UNORM 1280x720", "immediate"),
           "d3d12": ("Direct3D 12 Test GPU DXGI_FORMAT_R8G8B8A8_UNORM 1280x720", "sync-0-tearing")}
SECOND = 10_000_000
MILLISECOND = SECOND // 1000
EVEN_FRAMES = (1.0,) * 16


def draw_signature(indices, meshes):
    value = 14695981039346656037
    for number in (indices, 1) * meshes:
        value = (value ^ number) * 1099511628211 % 2**64
    return value


def startup_rows(launch, identity, nonce, start, frame_ms=EVEN_FRAMES, changes=None, creation=2 * MILLISECOND):
    name, inspecting = launch.selection, launch.mode == "check"
    vertices, indices, inputs = GRIDS["large" if name.startswith("large") else "small"]
    meshes, primers = 8 if name.startswith("burst") else 1, 700
    renderer, presentation = DEVICES[launch.backend]
    signature = draw_signature(indices, meshes) if inspecting else 14695981039346656037
    created = start + creation
    rows = [["RUN", 3, identity, nonce, launch.mode, 1, 16, 42],
            ["DEVICE", renderer, presentation, 3, 1, SECOND, 1, "60/1"],
            ["SETTLE", start - SECOND, start - 5 * MILLISECOND, start - 2, primers, 1000, 320, 180, 1600, 900],
            ["START", start, created],
            ["CASE", name, inputs, 2 if inspecting else 0]]
    clock, sent = created, 1 + primers
    for number, duration in enumerate(frame_ms, 1):
        first, clock, sent = clock, clock + round(duration * MILLISECOND), sent + 1
        rows += [["FRAME", number, 50, 20, 1, 0, 0 if launch.backend == "vulkan" else -1, 5, 10, clock - first - 50,
                  meshes, meshes, meshes * indices, signature, sent, sent, sent, "false"],
                 ["CLOCK", first, first + 10, first + 30, first + 50, first + 50, clock],
                 ["API", first + 1, first + 9, first + 11, first + 29, first + 31, first + 49, inputs.split(":")[3]]]
    rows.append(["END", clock - start, 0, sent, sent, sent, start, clock, 0, 0])
    rows += [["NATIVE", *row] for row in native_rows(name, launch.backend, changes)]
    if inspecting:
        size = MESH_BYTES[name]
        rows += [["DRAW", *row] for row in draw_rows(meshes, size - 4 * indices, indices, size)]
    return [*rows, ["MEMORY", 200, 300], ["PASS"]]


def save_images(directory, name):
    directory.mkdir(parents=True, exist_ok=True)
    for frame, background in ((1, (12, 93, 221)), (16, (13, 93, 221))):
        write_bmp(directory / f"{name}-{frame}.bmp", STARTUP_SCENES[name].image(background))


def save_launch(root, plan, launch, rows, started):
    path = root / launch.log
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("".join("\t".join(map(str, row)) + "\n" for row in rows), encoding="utf-8")
    nonce = rows[0][3]
    return {"log": launch.log, "pid": 42, "nonce": nonce, "exit": 0, "binary_sha256": "built",
            "started_ns": started, "finished_ns": started + 1_500_000_000, "log_sha256": digest(path),
            "command": launch_command(root, plan, launch, nonce), "cpu_100ns": {"busy": 2 * SECOND, "own": SECOND // 2}}


class StartupLogTest(unittest.TestCase):
    timed = Launch("comparison", "vulkan", "serialized", 3, "candidate", "burst-unlit")
    check = Launch("checks", "d3d12", "check", 1, "candidate", "burst-lit")
    started = 10**12
    start = started // 100 + 12 * SECOND // 10

    def setUp(self):
        self.root = Path(self.enterContext(TemporaryDirectory()))

    def rows(self, launch=timed, **options):
        return startup_rows(launch, "clean-build", "a9", self.start, **options)

    def read(self, rows, launch=timed, **receipt):
        saved = {**save_launch(self.root, PLAN, launch, rows, self.started), **receipt}
        return read_startup_launch(self.root, PLAN, launch, saved, {"identity": "clean-build"}, {})

    @staticmethod
    def edited(rows, label, column, value, number=1):
        position = [index for index, row in enumerate(rows) if row[0] == label][number - 1]
        changed = [[*row] for row in rows]
        changed[position][column] = value
        return changed

    def test_every_interval_starts_at_the_first_creation_call(self):
        run = self.read(self.rows(frame_ms=(1.5, 3.0, *(1.0,) * 14)))
        self.assertEqual(run.intervals, {"creation": 2.0, "frame_1": 3.5, "frame_16": 20.5})
        self.assertEqual([round(value, 6) for value in run.frames], [1.5, 3.0, *(1.0,) * 14])
        self.assertAlmostEqual(run.outside_cores, 1.0)

    def test_one_clock_tick_decides_at_the_limit_of_every_interval(self):
        read = {ticks: self.read(self.rows(creation=20_008 + ticks)) for ticks in (0, 9_999, 10_000, 10_001)}
        for side, pairs, ticks, result in (
            ("candidate", 20, 10_000, "within-budget"), ("candidate", 20, 10_001, "over-budget"),
            ("calibration", 5, 9_999, "within-budget"), ("calibration", 5, 10_000, "unresolved"),
        ):
            with self.subTest(slower=side, pairs=pairs, ticks=ticks):
                runs = {launch: read[ticks if launch.side == side and launch.pair <= pairs else 0]
                        for launch in startup_launches(CONTROL_PLAN)}
                report = startup_report(CONTROL_PLAN, runs, startup_bands(CONTROL_PLAN, runs))
                self.assertEqual({row["metric"]: row["result"] for row in report["decisions"] if row["case"] == "burst-lit"},
                                 {"creation": result, "frame_1": result, "frame_16": result})

    def test_memory_and_transfers_after_the_primer_are_reported(self):
        size = 8 * 1071036
        resident = size + 8 * 4096
        copied = {"created": dict(peak_bytes=resident + 500_000, copies=8, copied_buffer_bytes=size)}
        for changes, temporary, copies, transferred in ((None, 0, 0, 0), (copied, 1_000_000, 8, size)):
            with self.subTest(copies=copies):
                self.assertEqual(self.read(self.rows(changes=changes)).storage, {
                    "mesh_bytes": size, "resident_bytes": resident, "temporary_bytes": temporary, "copies": copies,
                    "copied_bytes": transferred})

    def test_incomplete_or_misplaced_startup_evidence_is_rejected(self):
        rows = self.rows()
        frame_16 = [index for index, row in enumerate(rows) if row[0] == "FRAME"][15]
        created = rows[3][2]
        for fault, changed, message in (
            ("frame 16 missing", rows[:frame_16] + rows[frame_16 + 3:], "expected FRAME with 17 fields, got END"),
            ("creation takes no time", self.edited(rows, "START", 2, self.start), "creation call did not return after the start"),
            ("creation returns before the start", self.edited(rows, "START", 2, self.start - 1), "creation call did not return after the start"),
            ("creation returns after frame 1 starts", self.edited(rows, "START", 2, created + 1), "frame 1 started before the last creation call"),
            ("creation starts inside the block", self.edited(rows, "START", 1, self.start + 10), "does not span the first creation call"),
            ("primer ends after the start", self.edited(rows, "SETTLE", 2, self.start + 1), "did not follow the settled primer frames"),
            ("start before it is due", self.edited(rows, "SETTLE", 3, self.start + 1), "did not follow the settled primer frames"),
            ("no primer frames", self.edited(rows, "SETTLE", 4, 0), "did not follow the settled primer frames"),
            ("settled before the process started", self.edited(rows, "SETTLE", 1, self.started // 100 - 1), "did not follow the settled primer frames"),
            ("primer frame not counted", self.edited(rows, "SETTLE", 4, 699), "missing or unexpected native submission"),
            ("native work of frame 7 missing", [row for row in rows if row[:2] != ["NATIVE", "7"]], "native work stages"),
            ("texture copied in frame 3", self.rows(changes={"3": dict(copies=1, copied_image_bytes=24)}), "frame 3: 1 native copies"),
            ("seven draws in frame 2", self.rows(changes={"2": dict(indexed_draws=-1)}), "frame 2: 7 native indexed_draws, expected 8"),
            ("other mesh", self.edited(rows, "CASE", 2, GRIDS["large"][2]), "changed scene inputs or camera"),
            ("paced presentation", self.edited(rows, "DEVICE", 2, "fifo"), "wrong presentation mode"),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, message):
                self.read(changed)

    def test_timings_and_processor_times_belong_to_the_receipt_of_the_launch(self):
        with self.assertRaisesRegex(ValueError, "outside launch receipt QPC bounds"):
            self.read(self.rows(), finished_ns=self.started + 1_215_000_000)
        for times in (None, {"busy": 5}, {"busy": 5, "own": -1}, {"busy": 5.0, "own": 1}):
            with self.subTest(times=times), self.assertRaisesRegex(ValueError, "missing or invalid processor times"):
                self.read(self.rows(), cpu_100ns=times)

    def test_a_launch_busier_than_the_system_counts_as_no_outside_load_within_one_clock_step(self):
        for excess in (0, 156_250):
            with self.subTest(excess=excess):
                run = self.read(self.rows(), cpu_100ns={"busy": SECOND - excess, "own": SECOND})
                self.assertEqual(run.outside_cores, 0)
        for times in ({"busy": SECOND - 2 * 156_250, "own": SECOND}, {"busy": 0, "own": 3 * SECOND}):
            with self.subTest(times=times), self.assertRaisesRegex(ValueError, "more processor time than the whole system"):
                self.read(self.rows(), cpu_100ns=times)

    def test_the_untimed_check_names_every_failed_check_and_no_passing_one(self):
        images = self.root / self.check.images
        save_images(images, "burst-lit")
        rows = self.rows(self.check)
        self.read(rows, self.check)

        eighth = [index for index, row in enumerate(rows) if row[0] == "DRAW"][7]
        repeated = [[*row] for row in rows]
        repeated[eighth][2:4] = repeated[eighth - 7][2:4]
        with self.assertRaisesRegex(ValueError, "^frame 1: 7 different mesh allocations, expected 8$"):
            self.read(repeated, self.check)
        mapped = [[*row] for row in rows]
        mapped[eighth][7] = "true"
        with self.assertRaisesRegex(ValueError, "^frame 1: allocation 12 is mapped while drawn$"):
            self.read(mapped, self.check)

        late = self.rows(self.check, changes={"1": dict(indexed_draws=-1)})
        write_bmp(images / "burst-lit-1.bmp", STARTUP_SCENES["burst-lit"].image((13, 93, 221)))
        with self.assertRaisesRegex(ValueError, "7 native indexed_draws.*7 draws, expected 8.*burst-lit-1.bmp differs"):
            self.read(late[:eighth] + late[eighth + 1:], self.check)


class StartupPlanTest(unittest.TestCase):
    def test_a_run_needs_the_exact_samples_every_limit_and_the_load_rule(self):
        validate_plan(PLAN)
        validate_plan(CONTROL_PLAN)
        validate_plan({**PLAN, "workloads": ["burst-unlit", "small-unlit", "large-unlit"]})
        validate_plan({**CONTROL_PLAN, "workloads": ["burst-unlit"]})
        for fault, plan in (
            ("19 pairs", {**PLAN, "pairs": 19}), ("15 frames", {**PLAN, "samples": 15}), ("2 warmups", {**PLAN, "warmup": 2}),
            ("one backend", {**PLAN, "backends": ["vulkan"]}), ("no reason", {**PLAN, "full_reason": " "}),
            ("smoke without a control", {**PLAN, "smoke": True}), ("five workloads", {**PLAN, "workloads": WORKLOADS[:5]}),
            ("no limit for large", {**PLAN, "proposed_limits": {"small": 0.5}}),
            ("no proposed limits", {name: value for name, value in PLAN.items() if name != "proposed_limits"}),
            ("zero limit", {**PLAN, "proposed_limits": {"small": 0.0, "large": 16.7}}),
            ("endless limit", {**PLAN, "proposed_limits": {"small": float("inf"), "large": 16.7}}),
            ("limit as text", {**PLAN, "proposed_limits": {"small": "0.5", "large": 16.7}}),
            ("higher load limit", {**PLAN, "outside_load": {"cores": 4.0, "launches": 10}}),
            ("no load limit", {name: value for name, value in PLAN.items() if name != "outside_load"}),
            ("schema 3", {**PLAN, "schema": 3}),
            ("unknown control", {**CONTROL_PLAN, "control": "none"}), ("control as a full run", {**CONTROL_PLAN, "smoke": False}),
            ("control with a release reason", {**CONTROL_PLAN, "full_reason": "Release check"}),
            ("control on every size", {**CONTROL_PLAN, "workloads": WORKLOADS, "proposed_limits": SMALL_AND_LARGE}),
            ("limit of an unused size", {**CONTROL_PLAN, "proposed_limits": {"small": 0.5}}),
        ):
            with self.subTest(fault=fault), self.assertRaises(ValueError):
                validate_plan(plan)

    def test_only_the_source_approves_a_limit(self):
        for fault, limits, proposed in (
            ("2 ms burst", {"burst": 2.0}, SMALL_AND_LARGE), ("true as 1 ms", {"burst": True}, SMALL_AND_LARGE),
            ("proposed burst", {}, {"burst": 1.0, **SMALL_AND_LARGE}), ("burst in both", BURST, {"burst": 1.0, **SMALL_AND_LARGE}),
            ("claimed approval of small", {**BURST, "small": 0.5}, {"large": 16.7}),
            ("claimed approval beside the proposal", {**BURST, "small": 0.5}, SMALL_AND_LARGE),
            ("approval flag", {"burst": {"ms": 1.0, "approved": True}}, SMALL_AND_LARGE),
        ):
            with self.subTest(fault=fault), self.assertRaises(ValueError):
                validate_plan({**PLAN, "limits": limits, "proposed_limits": proposed})

    def test_an_approval_in_the_source_accepts_new_plans_and_keeps_older_proposals_unapproved(self):
        with self.assertRaises(ValueError):
            validate_plan(APPROVED_PLAN)
        with patch.dict(APPROVED_LIMITS, SMALL_AND_LARGE):
            validate_plan(APPROVED_PLAN)
            validate_plan(PLAN)
            with self.assertRaises(ValueError):
                validate_plan({**APPROVED_PLAN, "proposed_limits": {"small": 0.5}})

    def test_twenty_pairs_of_a_workload_run_together_with_the_order_reversed_in_the_repeat(self):
        schedule = [*startup_launches(PLAN)]
        self.assertEqual(len(schedule), 1464)
        self.assertEqual([launch.mode for launch in schedule[:24]], ["check"] * 24)
        first = {"calibration": ["baseline", "calibration"], "comparison": ["baseline", "candidate"], "repeat": ["candidate", "baseline"]}
        groups = [schedule[start:start + 40] for start in range(24, 1464, 40)]
        self.assertEqual([(group[0].block, group[0].backend, group[0].selection) for group in groups],
                         [(block, backend, name) for block in first for backend in ("vulkan", "d3d12") for name in WORKLOADS])
        for group in groups:
            with self.subTest(block=group[0].block, workload=group[0].selection):
                self.assertEqual({(launch.block, launch.backend, launch.mode, launch.selection) for launch in group},
                                 {(group[0].block, group[0].backend, "serialized", group[0].selection)})
                self.assertEqual([launch.pair for launch in group[::2]], [*range(1, 21)])
                self.assertEqual([launch.side for launch in group[::2]], first[group[0].block] * 10)
                self.assertEqual([launch.side for launch in group[1::2]], first[group[0].block][::-1] * 10)


class StartupVerdictTest(unittest.TestCase):
    cost = {"creation": 8, "frame_1": 16, "frame_16": 64}

    def graded(self, plan=APPROVED_PLAN, load=lambda launch: 0.5, **added):
        runs = {}
        for launch in startup_launches(plan):
            extra = added.get(f"{launch.block}_{launch.side}", lambda launch, interval: 0)
            intervals = {name: value + Fraction(str(extra(launch, name))) for name, value in self.cost.items()}
            runs[launch] = Startup((), SECOND, (), (200, 300), {}, intervals, [1.0] * 16, {"copies": 0}, 700, 1000, load(launch))
        return startup_report(plan, runs, startup_bands(plan, runs)), runs

    @staticmethod
    def on(case, interval, *deltas):
        ordered = [delta for count, delta in deltas for _ in range(count)]
        return lambda launch, name: ordered[launch.pair - 1] if (launch.selection, name) == (case, interval) else 0

    def result(self, report, case, interval, backend="vulkan"):
        (row,) = [row for row in report["decisions"] if (row["backend"], row["case"], row["metric"]) == (backend, case, interval)]
        return row["result"]

    def test_unchanged_startup_passes_all_36_decisions_and_keeps_every_frame_time(self):
        report, _ = self.graded()
        self.assertEqual(report["verdict"], "pass")
        self.assertEqual({(row["backend"], row["case"], row["metric"]) for row in report["decisions"]},
                         {(backend, name, interval) for backend in ("vulkan", "d3d12") for name in WORKLOADS for interval in self.cost})
        self.assertEqual([row["result"] for row in report["decisions"]], ["within-budget"] * 36)
        self.assertEqual({len(row["completed_frame_ms"]) for row in report["launch_statistics"]}, {16})
        self.assertEqual(len(report["launch_statistics"]), 1440)

    def test_a_control_resolves_up_to_a_quarter_of_the_limit_and_below_it_in_16_of_20_pairs(self):
        for fault, deltas, resolves in (
            ("median at a quarter", ((20, 0.25),), True), ("median above a quarter", ((20, 0.26),), False),
            ("faster than a quarter", ((20, -0.26),), False),
            ("four outliers", ((16, 0), (4, 5)), True), ("fifth difference at the limit", ((15, 0), (5, 1)), False),
            ("fifth difference below the limit", ((15, 0), (5, -0.99)), True),
        ):
            with self.subTest(control=fault):
                report, _ = self.graded(calibration_calibration=self.on("burst-lit", "frame_16", *deltas))
                self.assertEqual(self.result(report, "burst-lit", "frame_16"), "within-budget" if resolves else "unresolved")
                self.assertEqual(report["verdict"], "pass" if resolves else "inconclusive")

    def test_a_block_passes_with_its_median_and_16_of_20_increases_within_the_limit(self):
        for fault, deltas, passes in (
            ("exactly at the limit", ((20, 1),), True), ("above the limit", ((20, 1.01),), False),
            ("four slow pairs", ((16, 0), (4, 9)), True), ("five slow pairs", ((15, 0), (5, 9)), False),
            ("faster", ((20, -9),), True),
        ):
            block = self.on("burst-unlit", "creation", *deltas)
            with self.subTest(block=fault):
                both, _ = self.graded(comparison_candidate=block, repeat_candidate=block)
                self.assertEqual((self.result(both, "burst-unlit", "creation"), both["verdict"]),
                                 ("within-budget", "pass") if passes else ("over-budget", "regression"))
                one, _ = self.graded(repeat_candidate=block)
                self.assertEqual((self.result(one, "burst-unlit", "creation"), one["verdict"]),
                                 ("within-budget", "pass") if passes else ("inconclusive", "inconclusive"))

    def test_each_mesh_size_passes_at_its_own_limit_and_fails_one_clock_tick_above(self):
        for slowest, result in (({"burst": 1, "small": 0.5, "large": 16.7}, "within-budget"),
                                ({"burst": 1.0001, "small": 0.5001, "large": 16.7001}, "over-budget")):
            def slower(launch, name):
                return slowest[launch.selection.split("-")[0]]

            with self.subTest(slower=slowest):
                report, _ = self.graded(comparison_candidate=slower, repeat_candidate=slower)
                self.assertEqual([row["result"] for row in report["decisions"]], [result] * 36)

    def test_a_cost_hidden_behind_a_fast_first_frame_fails_at_frame_16(self):
        def slower(launch, name):
            return 1.5 * (name == "frame_16" and launch.selection == "burst-unlit")

        report, _ = self.graded(comparison_candidate=slower, repeat_candidate=slower)
        self.assertEqual([self.result(report, "burst-unlit", interval) for interval in self.cost],
                         ["within-budget", "within-budget", "over-budget"])
        self.assertEqual(report["verdict"], "regression")

    def test_results_under_a_proposed_limit_are_never_accepted(self):
        def slower(launch, name):
            return 0.75

        for added, small, large in (({}, "within-proposed-limit", "within-proposed-limit"),
                                    (dict(comparison_candidate=slower, repeat_candidate=slower), "over-proposed-limit", "within-proposed-limit")):
            with self.subTest(small=small):
                report, _ = self.graded(PLAN, **added)
                self.assertEqual({(row["case"].split("-")[0], row["result"], row["blocks"]) for row in report["decisions"]},
                                 {("burst", "within-budget", False), ("small", small, True), ("large", large, True)})
                self.assertEqual((report["verdict"], len(report["blocking"])), ("unapproved", 24))

    def test_a_proposed_limit_changed_after_the_run_is_rejected(self):
        _, runs = self.graded(PLAN)
        changed = {**PLAN, "proposed_limits": {**SMALL_AND_LARGE, "small": 5.0}}
        with self.assertRaisesRegex(ValueError, "the published controls differ from the saved launches"):
            startup_report(changed, runs, startup_bands(PLAN, runs))

    def test_two_builds_of_one_revision_are_rejected_instead_of_called_slower(self):
        slow = self.on("burst-lit", "frame_1", (20, 2))
        report, _ = self.graded({**APPROVED_PLAN, "candidate": PLAN["baseline"]}, comparison_candidate=slow, repeat_candidate=slow)
        self.assertEqual(report["verdict"], "rejected")

    def test_a_control_that_finds_nothing_never_passes(self):
        report, _ = self.graded(CONTROL_PLAN)
        self.assertEqual({row["result"] for row in report["decisions"]}, {"within-budget"})
        self.assertEqual(report["verdict"], "undetected")

    def test_other_processes_invalidate_the_whole_run_at_two_cores_over_ten_launches(self):
        def busy(cores, pairs):
            block = "repeat", "d3d12", "small-lit"
            return lambda launch: cores * ((launch.block, launch.backend, launch.selection) == block and launch.pair in pairs)

        for fault, load in (("two very busy launches", busy(9.9, (4,))), ("just below", busy(1.99, range(1, 21))),
                            ("only during untimed checks", lambda launch: 8 * (launch.mode == "check"))):
            with self.subTest(load=fault):
                require_quiet(PLAN, self.graded(load=load)[1])
        with self.assertRaisesRegex(ValueError, "2.00 cores on average over 10 launches in a row.*The whole run is invalid"):
            require_quiet(PLAN, self.graded(load=busy(2.0, range(4, 9)))[1])


HOST = {"os": {"Version": "10.0.26200", "OSArchitecture": "64-bit"},
        "cpu": [{"Name": "CPU", "NumberOfCores": 8, "NumberOfLogicalProcessors": 8, "LoadPercentage": 5}],
        "gpu": [{"Name": "GPU", "DriverVersion": "1.2", "CurrentHorizontalResolution": 1920,
                 "CurrentVerticalResolution": 1080, "CurrentRefreshRate": 60}],
        "power": "Power Scheme GUID: 381b4222-f694-41f0-9685-ff5bb260df2e  (Balanced)"}


def save_json(path, value):
    path.write_text(json.dumps(value), encoding="utf-8")


def save_builds(root, plan, lit_calls=()):
    sources = {**checkout_sources(), "tools/build-shaders.ps1": "shader build", "shaders/mesh.hlsl": "shader"}
    artifacts = {backend: build_artifacts(backend, 4, profile=plan["profile"]) for backend in plan["backends"]}
    lit = {"shaders/lit_mesh.vert.hlsl": "shader"}
    return {side: save_build(root, side, plan, f"{plan[side]}-{number * 32}", sources | (lit if side in lit_calls else {}), artifacts)[1]
            for side, number in (("baseline", "0"), ("candidate", "1"))}


def save_run(root, source, plan, builds, slots, save, published, begin=10**12, stopped=False):
    plan = {**plan, "driver_adapters": {"baseline": "light by shader", "candidate": "light by shader"}}
    save_json(root / "plan.json", plan)
    shutil.copyfile(ROOT / "verification/compare/rgb-hashes.json", root / "rgb-hashes.json")
    run, utc = {"run_id": plan["run_id"]}, "2026-12-01T13:00:00+00:00"
    save_json(root / "host.json", {**run, "python": "3.12", "jacket": "0.47.0", "started": utc, "initial": HOST,
                                   "timing_environment": {"VK_LOADER_LAYERS_DISABLE": "~all~"}})
    receipts, phases = [], {}
    for number, launch in enumerate(slots):
        started = begin + number * 2 * 10**9
        phases.setdefault(launch.block, started - 1000)
        build, nonce = builds[build_side(launch)], f"{started:032x}"
        receipts.append({**save(plan, launch, build["identity"], nonce, started),
                         "binary_sha256": build["artifacts"][launch.backend][launch_binary(plan, launch)],
                         "command": launch_command(source, plan, launch, nonce)})
    (root / "launches.jsonl").write_text("".join(json.dumps(receipt) + "\n" for receipt in receipts), encoding="utf-8")
    if stopped:
        return
    phases["finish"] = begin + len(receipts) * 2 * 10**9
    for phase, taken in phases.items():
        save_json(root / f"{phase}-host.json", {**run, "utc": utc, "host": HOST, "monotonic_ns": taken})
    save_json(root / "calibration.json", {**run, "published_ns": phases["comparison"], **published})


class StartupRunTest(unittest.TestCase):
    delay = (1.0, 2.5, *(1.0,) * 14)

    def setUp(self):
        self.root = Path(self.enterContext(TemporaryDirectory())).resolve() / "original"

    def save_run(self, plan, builds, root=None, begin=10**12, frame_ms=lambda launch: EVEN_FRAMES, stop=None):
        root = root or self.root

        def save(plan, launch, identity, nonce, started):
            lost = {"1": dict(indexed_draws=-1)} if launch.mode == "check" and launch.side == "candidate" and stop else None
            rows = startup_rows(launch, identity, nonce, started // 100 + 12 * SECOND // 10, frame_ms(launch), lost)
            if launch.mode == "check" and not (root / launch.images / f"{launch.selection}-1.bmp").is_file():
                save_images(root / launch.images, launch.selection)
            return save_launch(root, plan, launch, rows, started)

        limits = plan["limits"] | plan["proposed_limits"]
        save_run(root, self.root, plan, builds, [*startup_launches(plan)][:stop], save, {"controls": {
            f"{backend}/{name}/{interval}": {"limit_ms": limits[name.split("-")[0]], "approved": name.startswith("burst"),
                                             "median_ms": 0.0, "p80_ms": 0.0, "resolves": True}
            for backend in plan["backends"] for name in plan["workloads"]
            for interval in ("creation", "frame_1", "frame_16")}}, begin, stopped=stop is not None)

    def test_a_delay_control_is_found_in_a_moved_copy_and_never_counts_as_a_release_run(self):
        self.save_run(CONTROL_PLAN, save_builds(self.root, CONTROL_PLAN),
                      frame_ms=lambda launch: self.delay if launch.side == "candidate" else EVEN_FRAMES)
        report = replay(self.root)
        self.assertEqual((report["verdict"], report["launches"]), ("regression", 244))
        self.assertEqual({(row["metric"], row["result"]) for row in report["decisions"]},
                         {("creation", "within-budget"), ("frame_1", "within-budget"), ("frame_16", "over-budget")})
        self.assertIn("The candidate contains the frame-2-delay fault. This run is never release evidence.", readable_report(report))

        moved = self.root.rename(self.root.with_name("moved"))
        self.assertEqual(replay(moved), report)

        plan = json.loads((moved / "plan.json").read_text(encoding="utf-8"))
        save_json(moved / "plan.json", {**plan, "control": "missing-mesh"})
        with self.assertRaisesRegex(ValueError, "candidate: staged source differs"):
            replay(moved)
        save_json(moved / "plan.json", {**plan, "limits": {"burst": 2.0}})
        with self.assertRaisesRegex(ValueError, "the plan claims other approved limits than the source"):
            replay(moved)
        save_json(moved / "plan.json", {name: value for name, value in plan.items() if name != "control"})
        with self.assertRaisesRegex(ValueError, "Only a control uses --smoke"):
            replay(moved)

    def test_a_changed_control_and_a_busy_computer_invalidate_a_complete_run(self):
        self.save_run(CONTROL_PLAN, save_builds(self.root, CONTROL_PLAN))
        published = json.loads((self.root / "calibration.json").read_text(encoding="utf-8"))
        for field in ("resolves", "median_ms"):
            changed = json.loads(json.dumps(published))
            changed["controls"]["vulkan/burst-lit/frame_16"][field] = False
            save_json(self.root / "calibration.json", changed)
            with self.subTest(field=field), self.assertRaisesRegex(ValueError, "the published controls differ from the saved launches"):
                replay(self.root)
        save_json(self.root / "calibration.json", published)

        path = self.root / "launches.jsonl"
        receipts = path.read_text(encoding="utf-8")
        path.write_text(receipts.replace(f'"busy": {2 * SECOND}', f'"busy": {4 * SECOND}'), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "other processes used 2.33 cores .* The whole run is invalid"):
            replay(self.root)

        masked = [json.loads(line) for line in receipts.splitlines()]
        timed = [receipt for receipt in masked if "/serialized/" in receipt["log"]]
        for receipt in timed[:9]:
            receipt["cpu_100ns"] = {"busy": 39_500_000, "own": 5_000_000}
        timed[9]["cpu_100ns"] = {"busy": 0, "own": 30_000_000}
        path.write_text("".join(json.dumps(receipt) + "\n" for receipt in masked), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "more processor time than the whole system"):
            replay(self.root)

    def test_lit_rows_may_be_missing_only_if_an_archived_revision_cannot_draw_them(self):
        plan = {**CONTROL_PLAN, "workloads": ["burst-unlit"]}
        notice = "Left out burst-lit. Both sides must draw each row, and at least one of the two revisions has no calls for lit meshes."
        self.save_run(plan, save_builds(self.root, plan, lit_calls=("baseline",)))
        result = subprocess.run([sys.executable, "-B", ROOT / "verification/benchmark.py", "compare", "--replay", self.root],
                                text=True, capture_output=True)
        self.assertIn(notice, result.stdout.splitlines())
        self.assertIn(notice, readable_report(replay(self.root)).splitlines())

        self.root = self.root.with_name("both-lit")
        self.save_run(plan, save_builds(self.root, plan, lit_calls=("baseline", "candidate")))
        with self.assertRaisesRegex(ValueError, "the plan leaves out burst-lit, but both revisions have the calls for lit meshes"):
            replay(self.root)

    def test_a_missed_fault_and_unapproved_limits_never_exit_as_a_pass(self):
        for number, (plan, verdict) in enumerate(((CONTROL_PLAN, "undetected"), (PLAN, "unapproved"))):
            with self.subTest(verdict=verdict):
                self.root = self.root.with_name(f"run-{number}")
                self.save_run(plan, save_builds(self.root, plan))
                result = subprocess.run([sys.executable, "-B", ROOT / "verification/benchmark.py", "compare", "--replay", self.root],
                                        text=True, capture_output=True)
                self.assertEqual(result.returncode, 3, result.stdout[-2000:] + result.stderr)
                self.assertTrue(result.stdout.startswith(f"{verdict.upper()}: "), result.stdout[:200])

        with patch.dict(APPROVED_LIMITS, SMALL_AND_LARGE):
            self.assertEqual(replay(self.root)["verdict"], "unapproved")
            saved = json.loads((self.root / "plan.json").read_text(encoding="utf-8"))
            save_json(self.root / "plan.json", {**saved, "limits": BURST | SMALL_AND_LARGE, "proposed_limits": {}})
            with self.assertRaisesRegex(ValueError, "the published controls differ from the saved launches"):
                replay(self.root)

    def test_a_stopped_run_replays_to_the_launch_that_stopped_it(self):
        builds = save_builds(self.root, CONTROL_PLAN)
        self.save_run(CONTROL_PLAN, builds, stop=3)
        with self.assertRaisesRegex(ValueError, "logs/checks/vulkan/check/1-candidate-burst-unlit.tsv: frame 1: 7 native indexed_draws"):
            replay(self.root)
        self.save_run(CONTROL_PLAN, builds, stop=2)
        with self.assertRaisesRegex(ValueError, "the run stopped after 2 of 244 launches"):
            replay(self.root)

    def test_one_failed_block_can_be_confirmed_once_for_all_workloads_of_that_backend(self):
        builds = save_builds(self.root, PLAN)

        def slow_in_one_block(launch):
            slow = (launch.block, launch.backend, launch.side, launch.selection) == ("repeat", "d3d12", "candidate", "burst-lit")
            return self.delay if slow else EVEN_FRAMES

        self.save_run(PLAN, builds, frame_ms=slow_in_one_block)
        report = replay(self.root)
        self.assertEqual((report["verdict"], report["launches"]), ("inconclusive", 1464))
        self.assertEqual([row for row in report["blocking"] if row["result"] != "within-proposed-limit"], [
            {"backend": "d3d12", "mode": "startup", "case": "burst-lit", "metric": "frame_16", "result": "inconclusive"}])

        original = json.loads((self.root / "plan.json").read_text(encoding="utf-8"))
        root = self.root / "confirmations/d3d12-startup"
        root.mkdir(parents=True)
        plan = confirmation_plan(self.root, original, "d3d12", "startup", "f" * 32, "Repeat the uncertain block")
        self.save_run(plan, builds, root, begin=10**13)
        confirmed = replay(root)
        self.assertEqual((confirmed["verdict"], confirmed["launches"]), ("inconclusive", 720))
        self.assertEqual(confirmed["confirmation"]["shows"], "unapproved")
        self.assertEqual(confirmed["confirmation"]["findings"], [
            {"case": "burst-lit", "metric": "frame_16", "original": "inconclusive", "confirmation": "within-budget"}])

        root.with_name("d3d12-serialized").mkdir()
        with self.assertRaisesRegex(ValueError, "unexpected entries in confirmations: d3d12-serialized"):
            replay(root)


class SimulatedLaunch:
    def __init__(self, prepared):
        with TemporaryDirectory() as directory:
            folder = Path(directory, "simulation")
            shutil.copytree(ROOT / "verification/fixtures/startup_simulation", folder)
            shutil.copy(ROOT / "verification/compare/native_probe.jai", folder)
            driver = folder / "compare_startup.jai"
            driver.write_bytes(prepared.drivers[DRIVER])
            result = subprocess.run(["jaic", "-interp", driver, "--", "burst-unlit"], text=True, capture_output=True)
        if not result.stdout.endswith("PASS\n"):
            raise AssertionError(result.stdout[-2000:] + result.stderr)
        self.rows = {"FRAME": [], "NATIVE": [], "DRAW": []}
        for label, *fields in (line.split("\t") for line in result.stdout.splitlines()):
            self.rows.get(label, []).append(fields)

    def check(self):
        scene = STARTUP_SCENES["burst-unlit"]
        check_startup_work(self.rows["NATIVE"], scene, "vulkan")
        check_startup_draws(self.rows["DRAW"], scene, int(self.rows["NATIVE"][-1][1]))

    @property
    def allocations_per_frame(self):
        return [work[NATIVE_FIELDS.index("allocations")] for _, work, _ in self.frames]

    @property
    def frame_ticks(self):
        return [int(finish) - int(start) for start, finish in self.rows["FRAME"]]

    @property
    def frames(self):
        totals = [[*map(int, values)] for _, *values in self.rows["NATIVE"]]
        work = [[after - before for before, after in zip(*pair)] for pair in pairwise(totals[1:])]
        draws = [[draw for frame, *draw in self.rows["DRAW"] if int(frame) == number] for number in range(1, 17)]
        return [*zip(self.frame_ticks, work, draws, strict=True)]


class StartupControlTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        plan, identity = {**PLAN, "baseline": REVISION, "candidate": REVISION}, f"{REVISION}-{'b' * 32}"
        with ZipFile(BytesIO(), "w") as archive:
            archive.comment = REVISION.encode()
            for name, source in checkout_sources().items():
                archive.writestr(name, source)
            cls.clean = prepared_sources(archive, plan, "candidate", identity)
            cls.baseline, cls.candidate = ({
                name: prepared_sources(archive, {**plan, "control": name}, side, identity) for name in CONTROLS
            } for side in ("baseline", "candidate"))

    def test_a_fault_reaches_the_candidate_and_never_the_baseline(self):
        for name in CONTROLS:
            with self.subTest(control=name):
                self.assertEqual(self.baseline[name], self.clean)
                self.assertNotEqual(self.candidate[name], self.clean)

    @unittest.skipUnless(shutil.which("jaic"), "needs the Jai interpreter")
    def test_the_delay_adds_1_5_ms_to_frame_2_and_passes_the_untimed_checks(self):
        clean, delayed = SimulatedLaunch(self.clean), SimulatedLaunch(self.candidate["frame-2-delay"])
        clean.check()
        delayed.check()
        added = [after - before for before, after in zip(clean.frame_ticks, delayed.frame_ticks, strict=True)]
        self.assertEqual(added, [0, 1.5 * MILLISECOND, *(0,) * 14])

    @unittest.skipUnless(shutil.which("jaic"), "needs the Jai interpreter")
    def test_each_other_fault_changes_its_frames_and_is_rejected_for_them(self):
        clean = SimulatedLaunch(self.clean)
        for name, affected, reason in (
            ("missing-mesh", range(1, 17), "frame 1: 7 native indexed_draws, expected 8"),
            ("repeated-mesh", range(1, 17), "frame 1: 7 different mesh allocations, expected 8"),
            ("late-mesh", (1,), "frame 1: 7 native indexed_draws, expected 8"),
            ("recurring-upload", range(2, 17), "frame 2: 1 native allocations, expected 0"),
            ("late-upload", (3,), "frame 3: 1 native copies with 0 buffer bytes"),
        ):
            with self.subTest(control=name):
                faulty = SimulatedLaunch(self.candidate[name])
                differ = [number for number, (before, after) in enumerate(zip(clean.frames, faulty.frames, strict=True), 1)
                          if before != after]
                self.assertEqual(differ, [*affected])
                self.assertEqual(faulty.allocations_per_frame, [0] + [int(name == "recurring-upload")] * 15)
                with self.assertRaisesRegex(ValueError, f"^{reason}$"):
                    faulty.check()


if __name__ == "__main__":
    unittest.main()
