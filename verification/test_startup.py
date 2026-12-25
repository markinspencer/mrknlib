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
    VULKAN: ("vkAllocateMemory", "vkFreeMemory", "vkMapMemory", "vkUnmapMemory", "vkBindBufferMemory",
             "vkCmdCopyBufferToImage", "vkCmdCopyImageToBuffer", "vkCreateGraphicsPipelines",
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


def staged(sources, support=ROOT, profile="startup"):
    data = BytesIO()
    with ZipFile(data, "w") as archive:
        archive.comment = REVISION.encode()
        for name, source in sources.items():
            archive.writestr(name, source)
        return reconstruct(archive, support, REVISION, f"{REVISION}-{'b' * 32}", False, 3, profile)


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


if __name__ == "__main__":
    unittest.main()
