import argparse
from math import hypot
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


def texel_shaded(cosine):
    return tuple(round(c * (0.25 + 0.75 * max(0, cosine))) for c in TINTED_TEXEL)


def strip_shaded(column, x0, x1, d0, d1, n0, n1):
    ray = (column + 0.5 - 128) / 128
    fraction = (ray * d0 - x0) / ((x1 - x0) - ray * (d1 - d0))
    nx = (1 - fraction) * n0[0] + fraction * n1[0]
    nz = (1 - fraction) * n0[1] + fraction * n1[1]
    return texel_shaded(nz / hypot(nx, nz))


def without_marker(frame):
    rows = [frame[i:i + SIZE * 4] for i in range(0, len(frame), SIZE * 4)]
    return b"".join(rows[:-4] + [row[:-16] for row in rows[-4:]])


def validate_vulkan(path):
    cases = {
        "scalar": [
            (48, 111, TINTED_TEXEL, 1),
            (96, 128, texel_shaded(-1), 1),
            (141, 126, texel_shaded(0.8), 1),
            (178, 128, strip_shaded(178, 1.25, 2, 4, 4.125, (0, 1), (0.6, 0.8)), 1),
            (198, 128, strip_shaded(198, 2, 2.75, 4.125, 4.5, (0.6, 0.8), (0.8, 0.6)), 1),
            (128, 192, BACKGROUND, 0),
            (48, 90, (181, 80, 240), 0),
            (92, 115, (255, 90, 210), 0),
            (146, 126, (19, 255, 160), 0),
            (100, 70, (80, 180, 220), 1),
            (164, 185, (80, 180, 220), 1),
        ],
        "unlit": [(x, 128, TINTED_TEXEL, 1) for x in (48, 96, 141, 178, 198)]
                 + [(128, 192, BACKGROUND, 0)],
        "camera": [(64, 128, TINTED_TEXEL, 1), (102, 128, texel_shaded(-1), 1),
                   (141, 128, texel_shaded(0.8), 1)],
        "rotated-scaled": [(55, 128, texel_shaded(0.8), 1), (105, 128, texel_shaded(-1), 1),
                           (138, 128, texel_shaded(1.1 / hypot(1.2, 1.1)), 1)],
        "reflected": [(208, 128, BACKGROUND, 0), (160, 128, BACKGROUND, 0),
                      (112, 128, BACKGROUND, 0), (128, 192, TINTED_TEXEL, 1)],
        "split": [(48, 128, TINTED_TEXEL, 1), (100, 70, (63, 85, 69), 1)],
        "defaults": [(48, 128, (255, 255, 255), 1), (96, 128, (51, 51, 51), 1),
                     (141, 128, (214, 214, 214), 1)],
    }
    order = ("scalar", "grouped", "culled", "unlit", "camera", "rotated-scaled", "reflected",
             "split", "split-culled-released", "defaults")
    frames = {name: read_frame(path / f"{name}.bmp") for name in order}
    for marker, name in enumerate(order, 11):
        check(frames[name], name, 253, 253, (marker, 93, 221))
        for x, y, expected, tolerance in cases.get(name, ()):
            check(frames[name], name, x, y, expected, tolerance)
    for reference, equivalent in (("scalar", "grouped"), ("scalar", "culled"), ("split", "split-culled-released")):
        if without_marker(frames[reference]) != without_marker(frames[equivalent]):
            raise ValueError(f"{equivalent} differs from {reference} outside the 4 by 4 frame marker")
        print(f"{equivalent} matches {reference} at every pixel outside the frame marker")


def validate_d3d12(path):
    frame = read_frame(path / "unsupported.bmp")
    check(frame, "unsupported", 253, 253, (11, 93, 221))
    first = bytes((*reversed(BACKGROUND), 0))
    pixels = without_marker(frame)
    if any(pixels[i:i + 3] != first[:3] for i in range(0, len(pixels), 4)):
        raise ValueError("unsupported lighting produced visible geometry")
    print("unsupported frame matches the background outside the frame marker")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("backend", choices=("vulkan", "d3d12"))
    parser.add_argument("captures", type=Path)
    args = parser.parse_args()
    try:
        if args.backend == "vulkan":
            validate_vulkan(args.captures)
        else:
            validate_d3d12(args.captures)
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
