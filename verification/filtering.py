import argparse
from pathlib import Path
import struct


BACKGROUND = (17, 24, 39)
LEFT = (0, 16, 40)
RIGHT = (240, 16, 40)
HALF = (120, 16, 40)
LIT_HALF = (60, 8, 20)
LIT_RIGHT = (120, 8, 20)
RECOVERY = {"package": ("nearest-only", "nearest-again"), "upload": ()}


class Frame:
    def __init__(self, folder, name, width=384, height=256):
        self.name = name
        self.width = width
        path = folder / f"{name}.bmp"
        if not path.is_file():
            raise ValueError(f"missing frame {name}")
        data = path.read_bytes()
        offset, = struct.unpack_from("<I", data, 10)
        header = struct.unpack_from("<iiHHI", data, 18)
        if data[:2] != b"BM" or header != (width, -height, 1, 32, 0):
            raise ValueError(f"{name} must be a {width} by {height} top-down BGRA bitmap")
        self.data = data[offset:]
        if len(self.data) != width * height * 4:
            raise ValueError(f"incomplete frame {name}")

    def pixel(self, x, y):
        offset = 4 * (y * self.width + x)
        b, g, r = self.data[offset:offset + 3]
        return r, g, b

    def expect(self, x, y, expected, tolerance=0):
        actual = self.pixel(x, y)
        if any(abs(a - b) > tolerance for a, b in zip(actual, expected)):
            raise ValueError(f"{self.name} ({x}, {y}) {actual}, expected {expected} +/- {tolerance}")
        print(f"{self.name} ({x}, {y}) {actual}, expected {expected} +/- {tolerance}")


def red_band(frame, center, y, mode):
    red = {frame.pixel(x, y)[0] for x in range(center - 4, center + 5)}
    if mode == "nearest":
        valid = red == {0, 240}
    elif mode == "linear":
        valid = len(red) > 1 and any(0 < r < 240 for r in red)
    else:
        valid = all(abs(r - 120) <= 1 for r in red)
    if not valid:
        raise ValueError(f"{frame.name} {mode} strip at {center}, {y} gave red values {sorted(red)}")
    print(f"{frame.name} {mode} strip at {center}, {y} red values {sorted(red)}")


def check_scene(frame, alternate):
    for x in (32, 88, 144, 200):
        frame.expect(x - 4, 55, LEFT, 1 if x in (144, 200) else 0)
        frame.expect(x + 4, 55, RIGHT, 1 if x in (144, 200) else 0)
    frame.expect(32, 55, RIGHT)
    frame.expect(88, 55, HALF if alternate else RIGHT, 1 if alternate else 0)
    frame.expect(144, 55, RIGHT if alternate else HALF, 0 if alternate else 1)
    frame.expect(200, 55, HALF, 1)
    for x in (256, 312):
        frame.expect(x, 55, LIT_HALF, 1)
    frame.expect(350, 55, (120, 0, 120), 1)
    for x in (32, 88, 144, 200):
        frame.expect(x, 90, HALF, 1)
    for x in (256, 312, 350):
        frame.expect(x, 90, LIT_HALF, 1)
    frame.expect(350, 102, BACKGROUND)

    for x, y, rgb in (
        (24, 16, LEFT), (35, 16, LEFT), (36, 16, RIGHT), (47, 16, RIGHT),
        (48, 16, BACKGROUND), (24, 28, (240, 16, 64)), (47, 39, (0, 16, 64)),
        (60, 16, (240, 0, 0)), (71, 16, (240, 0, 0)), (72, 16, (0, 0, 240)),
        (112, 20, (255, 255, 255)), (111, 20, BACKGROUND), (114, 20, BACKGROUND),
    ):
        frame.expect(x, y, rgb)
    for center, mode in zip((72, 192, 312), ("nearest", "linear", "trilinear")):
        red_band(frame, center, 154, mode)


def check_variants(frame):
    colors = {"nearest": (0, 48, 88), "linear": (60, 48, 82), "trilinear": (120, 48, 82)}
    lit = {"nearest": (0, 24, 44), "linear": (30, 24, 41), "trilinear": (60, 24, 41)}
    order = "nearest", "trilinear", "linear", "trilinear", "nearest", "linear"
    for row in range(5):
        for column, mode in enumerate(order):
            smooth = row > 2 or mode != "nearest"
            frame.expect(40 + 40 * column, 40 + 24 * row, (lit if row > 2 else colors)[mode], int(smooth))
    for x, y, rgb, tolerance in (
        (300, 40, (90, 60, 30), 0), (340, 40, colors["trilinear"], 1), (305, 93, (0, 16, 40), 0),
        (305, 94, (240, 16, 112), 0), (320, 93, (240, 112, 40), 0), (321, 93, BACKGROUND, 0),
    ):
        frame.expect(x, y, rgb, tolerance)


def check_captures(folder, workloads=False):
    check_scene(Frame(folder, "first"), alternate=False)
    check_scene(Frame(folder, "alternate"), alternate=True)
    check_variants(Frame(folder, "variants"))
    frame = Frame(folder, "levels")
    for x, y, rgb, tolerance in (
        (28, 46, (120, 16, 52), 1), (60, 46, (120, 24, 64), 3), (92, 46, (120, 32, 76), 1),
        (124, 46, (24, 80, 10), 1), (156, 46, (114, 80, 50), 1), (188, 46, (19, 83, 211), 1),
        (220, 46, (240, 16, 208), 1), (252, 46, (120, 0, 120), 1), (280, 46, (0, 0, 240), 0),
        (312, 46, HALF, 1), (340, 46, BACKGROUND, 0), (124, 78, (204, 80, 90), 1), (156, 78, (114, 80, 50), 1),
    ):
        frame.expect(x, y, rgb, tolerance)
    for mode in ("nearest", "linear", "trilinear"):
        frame = Frame(folder, mode)
        for center in (80, 192, 304):
            red_band(frame, center, 154, mode)
        if workloads:
            standalone = Frame(folder / mode, mode)
            for y in range(256):
                start = y * 384 * 4
                end = start + (384 if y < 252 else 380) * 4
                if frame.data[start:end] != standalone.data[start:end]:
                    raise ValueError(f"standalone {mode} scene differs at row {y}")
    Frame(folder, "resized", 320, 192).expect(88, 55, HALF, 1)
    Frame(folder, "restarted").expect(88, 55, (203, 71, 31), 1)


def expect_copies(frame, color, shown, empty):
    for x in shown:
        frame.expect(x, 90, color, 1)
    for x in empty:
        frame.expect(x, 90, BACKGROUND)


def check_recovery(folder, probe):
    for name in RECOVERY[probe]:
        frame = Frame(folder, name)
        frame.expect(84, 55, LEFT)
        frame.expect(88, 55, RIGHT)
        frame.expect(256, 55, BACKGROUND)
        expect_copies(frame, LIT_RIGHT, (88, 144), (200, 256))
    frame = Frame(folder, "recovered")
    frame.expect(84, 55, LEFT, 1)
    frame.expect(88, 55, HALF, 1)
    frame.expect(256, 55, LIT_HALF, 1)
    expect_copies(frame, LIT_HALF, (200, 256), (88, 144))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Check mesh filtering captures from either Windows renderer.")
    parser.add_argument("folder", type=Path)
    parser.add_argument("--workloads", action="store_true", help="also compare the standalone scenes")
    parser.add_argument("--recovery", choices=RECOVERY, help="check the frames of a recovery run instead")
    args = parser.parse_args()
    if args.recovery:
        check_recovery(args.folder, args.recovery)
    else:
        check_captures(args.folder, args.workloads)
    print("PASS mesh filtering captures")
