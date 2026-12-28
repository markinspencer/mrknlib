from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory
import unittest

from compare.native import check_startup_draws, check_startup_work
from compare.scenes import STARTUP_SCENES
from test_startup import D3D12, ROOT, VULKAN, checkout_sources, draw_rows, native_rows, staged


class CoveredSourceTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.sources = checkout_sources()

    def added(self, files, loader=VULKAN, line=""):
        return {**self.sources, **files, loader: f"{line}\n{self.sources[loader]}"}

    def test_an_upload_helper_beside_the_library_stops_every_native_build(self):
        for loader, helper, call, name in (
            (VULKAN, "modules/upload_vulkan.jai", "vkMapMemory(device, memory, 0, size, 0, *mapped);", "vkMapMemory"),
            (D3D12, "modules/upload_d3d12.jai", "ID3D12Resource_Map(storage, 0, *empty, *mapped);", "ID3D12Resource_Map"),
        ):
            files = {helper: f"upload :: () {{ {call} }}\n"}
            sources = self.added(files, loader, f'#load "../../{helper.removeprefix("modules/")}";')
            for profile, placement in (("startup", "host"), ("focused", "host"), ("placement", "host"), ("placement", "device")):
                with self.subTest(helper=helper, profile=profile, placement=placement):
                    with self.assertRaisesRegex(ValueError, f"{helper}: unreviewed native calls: {name}\\."):
                        staged(sources, profile="focused" if profile == "placement" else profile, placement=placement)

    @unittest.skipUnless(shutil.which("jaic"), "needs the Jai interpreter")
    def test_an_upload_in_a_new_file_of_a_backend_reaches_its_counters(self):
        for backend, loader, calls, upload in (
            ("vulkan", VULKAN, ("vkMapMemory", "vkCmdCopyBuffer"),
             "region := VkBufferCopy.{size = 64}; vkMapMemory(null, null, 0, 64, 0, *mapped); vkCmdCopyBuffer(null, null, null, 1, *region);"),
            ("d3d12", D3D12, ("ID3D12Resource_Map", "ID3D12GraphicsCommandList_CopyBufferRegion"),
             "ID3D12Resource_Map(null, 0, null, *mapped); ID3D12GraphicsCommandList_CopyBufferRegion(null, null, 0, null, 0, 64);"),
        ):
            path = f"modules/mrknlib/{backend}/staging/ring.jai"
            prepared = staged(self.added({path: f"upload :: () {{ mapped: *void; {upload} }}\n"}, loader, '#load "staging/ring.jai";'))
            wrappers = prepared.patched[f"verification/compare/native_{backend}.jai"].decode()
            with self.subTest(backend=backend), TemporaryDirectory() as directory:
                simulation = Path(directory, "simulation.jai")
                shutil.copyfile(ROOT / f"verification/fixtures/native_simulation/{backend}.jai", simulation)
                simulation.with_name("native_probe.jai").write_bytes(prepared.patched["verification/compare/native_probe.jai"])
                simulation.with_name("upload.jai").write_bytes(prepared.patched[path])
                simulation.with_name("counters.jai").write_text("\n".join(
                    re.search(rf"^counted_{call} ::.*?^}}$", wrappers, re.MULTILINE | re.DOTALL)[0] for call in calls), encoding="utf-8")
                result = subprocess.run(["jaic", "-interp", simulation], text=True, capture_output=True)
                self.assertIn("1 maps, 1 copies, 64 bytes\n", result.stdout, result.stderr)

    @unittest.skipUnless(shutil.which("jaic"), "needs the Jai interpreter")
    def test_a_measured_frame_of_a_window_that_nobody_sees_is_an_error(self):
        source = staged(self.sources).patched[D3D12].decode()
        before_the_frame = re.search(r"^present ::.*?(?=^    error := prepare_frame\()", source, re.MULTILINE | re.DOTALL)[0]
        with TemporaryDirectory() as directory:
            simulation = Path(directory, "simulation.jai")
            shutil.copyfile(ROOT / "verification/fixtures/native_simulation/shown_window.jai", simulation)
            simulation.with_name("present.jai").write_text(before_the_frame + '    return true, "", 0;\n}\n', encoding="utf-8")
            result = subprocess.run(["jaic", "-interp", simulation], text=True, capture_output=True)
        unseen = "false Direct3D 12 comparison window is minimized, hidden or occluded."
        for line in ("RESIZABLE true ", f"MINIMIZED {unseen}", f"OCCLUDED {unseen}", f"HIDDEN {unseen}"):
            self.assertIn(line + "\n", result.stdout, result.stderr)

    def test_a_source_that_is_not_scanned_stops_the_build(self):
        for line, name in (
            ('#load "../../../verification/upload.jai";', "../../../verification/upload.jai"),
            ('#load "C:/upload.jai";', "C:/upload.jai"),
            ('#load "upload.txt";', "upload.txt"),
            ('#load("upload.txt");', "upload.txt"),
            ('#import,file "../../../upload.jai";', "../../../upload.jai"),
            ('#import,dir "../../../upload";', "../../../upload"),
            ('Upload :: #import "../verification/upload";', "../verification/upload"),
            ('#load\n    "../../../verification/upload.jai";', "../../../verification/upload.jai"),
            ('#load(\n    "../../../verification/upload.jai");', "../../../verification/upload.jai"),
            ('#import,file\n\n\t"../../../upload.jai";', "../../../upload.jai"),
        ):
            with self.subTest(line=line):
                message = f"{VULKAN}: loads {name}, which the native counters do not cover"
                with self.assertRaisesRegex(ValueError, re.escape(message)):
                    staged(self.added({"modules/mrknlib/vulkan/upload.txt": "upload :: () {}\n"}, line=line))

    def test_helpers_without_native_calls_and_compiler_modules_are_accepted(self):
        path = "modules/shapes/module.jai"
        for line in ('#import "shapes";', '#import,dir "../../shapes";', 'Math :: #import "Math";'):
            with self.subTest(line=line):
                prepared = staged(self.added({path: "area :: (w: int, h: int) -> int { return w * h; }\n"}, line=line))
                self.assertIn(path, prepared.unchanged)


class StartupRecordTest(unittest.TestCase):
    size = 1071036

    def rejects_work(self, message, changes, backend="vulkan"):
        with self.assertRaisesRegex(ValueError, message):
            check_startup_work(native_rows("small-unlit", backend, changes), STARTUP_SCENES["small-unlit"], backend)

    def test_copy_counts_and_bytes_must_agree_in_every_frame(self):
        copied = dict(copies=1, copied_buffer_bytes=self.size)
        for fault, changes, message in (
            ("texture copied in frame 1 after the mesh", {"created": copied, "1": dict(copies=1, copied_image_bytes=24)}, "frame 1: 1 native copies"),
            ("texture copied with the mesh", {"1": copied | dict(copied_image_bytes=24)}, "frame 1: 1 native copies"),
            ("bytes without a copy in frame 2", {"2": dict(copied_buffer_bytes=self.size)}, "frame 2: 0 native copies"),
            ("bytes without a copy in frame 1", {"1": dict(copied_buffer_bytes=self.size)}, "frame 1: native counts and bytes contradict"),
            ("mesh copied in frame 16", {"16": copied}, "frame 16: 1 native copies"),
            ("copied once and taken back", {"1": copied, "2": {field: -value for field, value in copied.items()}}, "frame 2: -1 native copies"),
        ):
            with self.subTest(fault=fault):
                self.rejects_work(message, changes)

    def test_allocations_bytes_bindings_and_draws_must_agree(self):
        for fault, changes, message in (
            ("bytes without an allocation", {"3": dict(allocated_bytes=64)}, "frame 3: native counts and bytes contradict"),
            ("bindings go back", {"3": dict(index_bindings=-2)}, "frame 3: a native counter went back"),
            ("no vertices bound", {"3": dict(vertex_bindings=-1)}, "frame 3: indexed draws without bound vertices and indices"),
            ("no indices bound", {"16": dict(index_bindings=-1)}, "frame 16: indexed draws without bound vertices and indices"),
        ):
            with self.subTest(fault=fault):
                self.rejects_work(message, changes)

    def test_a_draw_must_name_one_allocation_with_fixed_memory_and_index_data_after_the_vertices(self):
        def edited(number, **fields):
            columns = ("frame", "vertices", "indices", "offset", "count", "instances", "mapped", "kind", "device_local", "bytes")
            rows = draw_rows()
            for row in rows if number is None else rows[number:number + 1]:
                for field, value in fields.items():
                    row[columns.index(field)] = str(value)
            return rows

        shared = draw_rows()
        for row in shared:
            if row[1] == "12":
                row[1:3], row[7] = ["5", "5"], "4"
        for fault, rows, message in (
            ("two meshes share an allocation with two kinds", shared, "frame 1: allocation 5 changed its memory kind or size"),
            ("another kind from frame 2 on", edited(8, kind=4), "frame 2: allocation 5 changed its memory kind or size"),
            ("another size in frame 16", edited(120, bytes=1071044), "frame 16: allocation 5 changed its memory kind or size"),
            ("indices at the start", edited(None, offset=0), "frame 1: index data starts inside the vertex data"),
            ("indices before the memory", edited(None, offset=-1), "frame 1: index data starts inside the vertex data"),
            ("indices one byte early", edited(9, offset=490379), "frame 2: index data starts inside the vertex data"),
            ("eighth draw incomplete", edited(7, count=145161), "frame 1: drew 145161 indices and 1 instances"),
        ):
            with self.subTest(fault=fault), self.assertRaisesRegex(ValueError, message):
                check_startup_draws(rows, STARTUP_SCENES["burst-unlit"], 13)


if __name__ == "__main__":
    unittest.main()
