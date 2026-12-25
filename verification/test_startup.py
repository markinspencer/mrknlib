from hashlib import sha256
import json
from pathlib import Path
import struct
from tempfile import TemporaryDirectory
import unittest

from compare.scenes import STARTUP_SCENES, check_startup_images


ROOT = Path(__file__).resolve().parents[1]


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
