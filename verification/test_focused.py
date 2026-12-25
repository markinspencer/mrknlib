from itertools import product
from pathlib import Path
import struct
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

from compare.metadata import build_commands
from compare.scenes import FOCUSED_SCENES, check_focused_images, detail_range


FIRST, SECOND = (12, 93, 221), (13, 93, 221)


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


class FocusedDriverTest(unittest.TestCase):
    def test_the_focused_profile_builds_one_driver_for_each_backend(self):
        self.assertEqual(set(build_commands(["vulkan", "d3d12"], 3, "focused")),
                         {"shaders-vulkan.log", "focused-vulkan.log", "shaders-d3d12.log", "focused-d3d12.log"})


if __name__ == "__main__":
    unittest.main()
