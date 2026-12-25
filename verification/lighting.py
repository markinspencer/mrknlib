import argparse
from math import cos, hypot, radians, sin
from pathlib import Path
import struct


SIZE = 256
BACKGROUND = (17, 24, 39)
TINTED_TEXEL = (200, 80, 80)


def read_frame(path):
    data = path.read_bytes()
    offset, = struct.unpack_from("<I", data, 10)
    width, height, planes, depth, compression = struct.unpack_from("<iiHHI", data, 18)
    if data[:2] != b"BM" or (width, height, planes, depth, compression) != (SIZE, -SIZE, 1, 32, 0):
        raise ValueError(f"{path} is not a {SIZE} by {SIZE} top-down BGRA bitmap")
    pixels = data[offset:]
    if len(pixels) != SIZE * SIZE * 4:
        raise ValueError(f"incomplete frame {path}")
    return pixels


def pixel(frame, x, y):
    offset = 4 * (y * SIZE + x)
    blue, green, red = frame[offset:offset + 3]
    return red, green, blue


def check(frame, name, x, y, expected, tolerance=0):
    actual = pixel(frame, x, y)
    if any(abs(a - b) > tolerance for a, b in zip(actual, expected)):
        raise ValueError(f"{name} pixel ({x}, {y}) {actual}, expected {expected} +/- {tolerance}")
    print(f"{name} pixel ({x}, {y}) {actual}, expected {expected} +/- {tolerance}")


def shaded(color, cosine, ambient=0.25, intensity=0.75):
    return tuple(round(c * (ambient + intensity * max(0, cosine))) for c in color)


def texel_shaded(cosine):
    return shaded(TINTED_TEXEL, cosine)


def strip_shaded(column, x0, x1, d0, d1, n0, n1):
    ray = (column + 0.5 - 128) / 128
    fraction = (ray * d0 - x0) / ((x1 - x0) - ray * (d1 - d0))
    nx = (1 - fraction) * n0[0] + fraction * n1[0]
    nz = (1 - fraction) * n0[1] + fraction * n1[1]
    return texel_shaded(nz / hypot(nx, nz))


def banked_samples(x, y, degrees, color, tolerance):
    column, row = round(24 * cos(radians(degrees))), round(24 * sin(radians(degrees)))
    inside = (0, 0), (column, -row), (-column, row)
    outside = (column, row), (-column, -row)
    return ([(x + dx, y + dy, color, tolerance) for dx, dy in inside]
            + [(x + dx, y + dy, BACKGROUND, 0) for dx, dy in outside])


STRIP = [
    (178, 128, strip_shaded(178, 1.25, 2, 4, 4.125, (0, 1), (0.6, 0.8)), 1),
    (198, 128, strip_shaded(198, 2, 2.75, 4.125, 4.5, (0.6, 0.8), (0.8, 0.6)), 1),
]
UNLIT = [(x, 128, TINTED_TEXEL, 1) for x in (48, 96, 141, 178, 198)] + [(128, 192, BACKGROUND, 0)]
RECOVERED = [
    (48, 128, TINTED_TEXEL, 1), (96, 128, texel_shaded(-1), 1), (141, 128, texel_shaded(0.8), 1),
    *STRIP, (128, 192, BACKGROUND, 0),
]
FRAMES = {
    "scalar": [
        (48, 104, TINTED_TEXEL, 1),
        (48, 111, TINTED_TEXEL, 1),
        (96, 128, texel_shaded(-1), 1),
        (141, 126, texel_shaded(0.8), 1),
        *STRIP,
        (128, 192, BACKGROUND, 0),
        (48, 90, (181, 80, 240), 0),
        (92, 115, (255, 90, 210), 0),
        (146, 126, (19, 255, 160), 0),
        (100, 70, (80, 180, 220), 1),
        (164, 185, (80, 180, 220), 1),
    ],
    "grouped": [],
    "culled": [],
    "unlit": UNLIT,
    "camera": [(64, 128, TINTED_TEXEL, 1), (102, 128, texel_shaded(-1), 1),
               (141, 128, texel_shaded(0.8), 1)],
    "rotated-scaled": [(55, 128, texel_shaded(0.8), 1), (105, 128, texel_shaded(-1), 1),
                       (138, 128, texel_shaded(1.1 / hypot(1.2, 1.1)), 1)],
    "reflected": [(208, 128, BACKGROUND, 0), (160, 128, BACKGROUND, 0),
                  (112, 128, BACKGROUND, 0), (128, 192, TINTED_TEXEL, 1)],
    "split": [(48, 128, TINTED_TEXEL, 1), (100, 70, (63, 85, 69), 1)],
    "split-culled-released": [],
    "defaults": [(48, 128, (255, 255, 255), 1), (96, 128, (51, 51, 51), 1),
                 (141, 128, (214, 214, 214), 1)],
    "banked": [*banked_samples(64, 80, 30, (103, 41, 41), 1), *banked_samples(192, 80, -30, (167, 67, 67), 1),
               *banked_samples(64, 176, 30, BACKGROUND, 0), *banked_samples(192, 176, -30, BACKGROUND, 0)],
    "shadow": [(48, 128, (203, 203, 203), 1), (96, 128, (61, 61, 61), 1),
               (141, 128, shaded((203, 203, 203), 0.8, 0.3, 0.7), 1)],
    "interleaved": [
        (x + offset, y, shaded(tint, cosine) if lit else tint, 1)
        for x, y, tint, lit in ((64, 48, (240, 80, 80), False), (192, 48, (80, 240, 80), False),
                                (64, 96, (80, 80, 240), True), (192, 96, (240, 240, 80), True),
                                (64, 144, (80, 240, 240), False), (192, 144, (240, 80, 240), True))
        for offset, cosine in ((-28, 1), (-11, -1), (5, 0.8 / hypot(0.6 / 0.35, 0.8)))
    ],
    "recovered": RECOVERED,
}
MATCHES = ("scalar", "grouped"), ("scalar", "culled"), ("split", "split-culled-released")
RECOVERY = {"unlit-only": UNLIT, "recovered": RECOVERED}


def without_marker(frame):
    rows = [frame[i:i + SIZE * 4] for i in range(0, len(frame), SIZE * 4)]
    return b"".join(rows[:-4] + [row[:-16] for row in rows[-4:]])


def validate(path, cases):
    frames = {name: read_frame(path / f"{name}.bmp") for name in cases}
    for marker, (name, samples) in enumerate(cases.items(), 11):
        check(frames[name], name, 253, 253, (marker, 93, 221))
        for x, y, expected, tolerance in samples:
            check(frames[name], name, x, y, expected, tolerance)
    return frames


def main():
    parser = argparse.ArgumentParser(description="Check lighting captures from either Windows renderer.")
    parser.add_argument("captures", type=Path)
    parser.add_argument("--recovery", choices=("package", "upload"), help="check the frames after an injected failure")
    args = parser.parse_args()
    try:
        if args.recovery:
            cases = dict(RECOVERY)
            if args.recovery == "upload":
                del cases["unlit-only"]
            validate(args.captures, cases)
            return
        frames = validate(args.captures, FRAMES)
        for reference, equivalent in MATCHES:
            if without_marker(frames[reference]) != without_marker(frames[equivalent]):
                raise ValueError(f"{equivalent} differs from {reference} outside the 4 by 4 frame marker")
            print(f"{equivalent} matches {reference} at every pixel outside the frame marker")
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
