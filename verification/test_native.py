import re
import unittest

from test_startup import D3D12, VULKAN, checkout_sources, staged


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

    def test_a_new_file_of_a_backend_is_counted_without_a_list(self):
        path = "modules/mrknlib/vulkan/staging/ring.jai"
        prepared = staged(self.added({path: "upload :: () { vkMapMemory(device); }\n"}, line='#load "staging/ring.jai";'))
        self.assertEqual(prepared.patched[path].decode(), "upload :: () { counted_vkMapMemory(device); }\n")

    def test_a_source_that_is_not_scanned_stops_the_build(self):
        for line, name in (
            ('#load "../../../verification/upload.jai";', "../../../verification/upload.jai"),
            ('#load "C:/upload.jai";', "C:/upload.jai"),
            ('#load "upload.txt";', "upload.txt"),
            ('#load("upload.txt");', "upload.txt"),
            ('#import,file "../../../upload.jai";', "../../../upload.jai"),
            ('#import,dir "../../../upload";', "../../../upload"),
            ('Upload :: #import "../verification/upload";', "../verification/upload"),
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


if __name__ == "__main__":
    unittest.main()
