from hashlib import sha256
from io import BytesIO
import json
from pathlib import Path
import re
import struct
from tempfile import TemporaryDirectory
import unittest
from zipfile import ZipFile

from compare.driver import reconstruct
from compare.metadata import build_commands
from compare.native import check_startup_draws, check_startup_work
from compare.scenes import STARTUP_SCENES, check_startup_images


ROOT = Path(__file__).resolve().parents[1]
REVISION = "a" * 40
VULKAN = "modules/mrknlib/vulkan/module.jai"
D3D12 = "modules/mrknlib/d3d12/module.jai"
STARTUP_FILES = {
    "verification/compare/native_probe.jai", "verification/compare/native_vulkan.jai",
    "verification/compare/native_d3d12.jai", "verification/fixtures/compare_scene.jai",
    "verification/fixtures/compare_startup.jai",
}
COUNTED = {
    VULKAN: ("vkGetPhysicalDeviceMemoryProperties", "vkAllocateMemory", "vkFreeMemory", "vkMapMemory", "vkUnmapMemory",
             "vkBindBufferMemory", "vkCmdCopyBufferToImage", "vkCmdCopyImageToBuffer", "vkCreateGraphicsPipelines",
             "vkCmdBindVertexBuffers", "vkCmdBindIndexBuffer", "vkCmdDraw", "vkCmdDrawIndexed"),
    D3D12: ("ID3D12Device_CreateCommittedResource", "IUnknown_Release", "ID3D12Resource_Map", "ID3D12Resource_Unmap",
            "ID3D12GraphicsCommandList_CopyTextureRegion", "ID3D12Device_CreateGraphicsPipelineState",
            "ID3D12GraphicsCommandList_IASetVertexBuffers", "ID3D12GraphicsCommandList_IASetIndexBuffer",
            "ID3D12GraphicsCommandList_DrawInstanced", "ID3D12GraphicsCommandList_DrawIndexedInstanced"),
}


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
            ("modules/mrknlib/draw_data.jai", "vkCmdCopyBuffer(commands, a, b, 1, *region);", "vkCmdCopyBuffer"),
        ):
            with self.subTest(call=line):
                changed = {**self.sources, path: f"{self.sources.get(path, '')}\n{line}\n"}
                with self.assertRaisesRegex(ValueError, f"{path}: unreviewed native calls: {re.escape(name)}\\."):
                    staged(changed)

    def test_no_memory_copy_pipeline_binding_or_draw_call_bypasses_its_counter(self):
        prepared = staged(self.sources)
        for path, names in COUNTED.items():
            source = prepared.patched[path].decode()
            for name in names:
                with self.subTest(call=name):
                    self.assertIn(f"counted_{name}(", source)
                    self.assertNotRegex(source, rf"\b{name}\b")

    def test_an_added_buffer_copy_is_counted_wherever_it_is_called(self):
        for path, name in ((VULKAN, "vkCmdCopyBuffer"), (D3D12, "ID3D12GraphicsCommandList_CopyBufferRegion")):
            with self.subTest(call=name):
                new = path.replace("module.jai", "staging.jai")
                prepared = staged({**self.sources, new: f"copy := {name};\n{name}(commands);\n"})
                self.assertEqual(prepared.patched[new].decode(), f"copy := counted_{name};\ncounted_{name}(commands);\n")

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


class StartupSceneTest(unittest.TestCase):
    first, last = (12, 93, 221), (13, 93, 221)
    unlit = ((221, 65, 46), (28, 175, 117), (44, 105, 231), (67, 46, 98), (253, 205, 54), (31, 194, 205))
    lit = ((179, 53, 37), (23, 142, 95), (36, 85, 187), (54, 37, 79), (205, 166, 44), (25, 157, 166))
    ambient_only = ((55, 16, 12), (7, 44, 29), (11, 26, 58), (17, 12, 25), (63, 51, 14), (8, 49, 51))

    @staticmethod
    def pixel(image, x, y):
        return tuple(image[3 * (y * 1280 + x):][:3])

    @staticmethod
    def write_bmp(path, image):
        pixels = bytearray(1280 * 720 * 4)
        pixels[0::4], pixels[1::4], pixels[2::4] = image[2::3], image[1::3], image[0::3]
        header = struct.pack("<2sIHHI", b"BM", 54 + len(pixels), 0, 0, 54)
        path.write_bytes(header + struct.pack("<IiiHHIIiiII", 40, 1280, -720, 1, 32, 0, len(pixels), 0, 0, 0, 0) + pixels)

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


class StartupWorkTest(unittest.TestCase):
    fields = ("allocations", "allocated_bytes", "frees", "live_bytes", "peak_bytes", "maps", "unmaps", "copies",
              "copied_buffer_bytes", "copied_image_bytes", "pipelines", "vertex_bindings", "index_bindings", "indexed_draws",
              "plain_draws")
    mesh_bytes = {"small-unlit": 1071036, "small-lit": 1365264, "burst-unlit": 1071036, "burst-lit": 1365264,
                  "large-unlit": 68175780, "large-lit": 86785872}

    def rows(self, name, backend, changes=None):
        meshes = 8 if name.startswith("burst") else 1
        memory = meshes * (self.mesh_bytes[name] + 4096)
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
        totals, rows = dict.fromkeys(self.fields, 0), []
        for stage, extra in added.items():
            for field, value in extra.items():
                totals[field] += value
            totals["peak_bytes"] = max(totals["peak_bytes"], totals["live_bytes"])
            rows.append([stage, *(str(totals[field]) for field in self.fields)])
        return rows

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


class StartupDrawTest(unittest.TestCase):
    @staticmethod
    def rows():
        return [[str(value) for value in (frame, 5 + mesh, 5 + mesh, 490380, 145164, 1, "false", 3, "false", 1071040)]
                for frame in range(1, 17) for mesh in range(8)]

    def test_eight_meshes_drawn_from_their_own_memory_in_every_frame_are_accepted(self):
        check_startup_draws(self.rows(), STARTUP_SCENES["burst-unlit"])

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
            ("mesh replaced in frame 3", edit(frame_3, vertices=20, indices=20), "frame 3: mesh allocations changed"),
            ("index data elsewhere", edit(0, indices=6), "frame 1: vertices from allocation 5 and indices from allocation 6"),
            ("released memory", edit(0, vertices=-1, indices=-1), "frame 1: vertices from allocation -1"),
            ("mapped while drawn", edit(frame_3, mapped="true"), "frame 3: allocation 5 is mapped"),
            ("part of the mesh", edit(0, count=145161), "frame 1: drew 145161 indices"),
            ("index data past the end", edit(0, offset=490384 + 4), "frame 1: mesh data exceeds its allocation"),
            ("frame 16 missing", self.rows()[:-8], "missing or reordered native draw frames"),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, message):
                check_startup_draws(rows, STARTUP_SCENES["burst-unlit"])


if __name__ == "__main__":
    unittest.main()
