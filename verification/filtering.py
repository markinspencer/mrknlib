import argparse
from pathlib import Path
import re
import struct


BACKGROUND = (17, 24, 39)
LEFT = (0, 16, 40)
RIGHT = (240, 16, 40)
HALF = (120, 16, 40)
LIT_HALF = (60, 8, 20)


class Frame:
    def __init__(self, folder, name, width=384, height=256):
        self.name = name
        self.width = width
        data = (folder / f"{name}.bmp").read_bytes()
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
        (116, 20, (255, 255, 255)), (115, 20, BACKGROUND), (118, 20, BACKGROUND),
    ):
        frame.expect(x, y, rgb)
    for center, mode in zip((72, 192, 312), ("nearest", "linear", "trilinear")):
        red_band(frame, center, 154, mode)


def check_vulkan(folder, workloads=False):
    check_scene(Frame(folder, "first"), alternate=False)
    check_scene(Frame(folder, "alternate"), alternate=True)
    frame = Frame(folder, "levels")
    for x, rgb, tolerance in (
        (28, (120, 16, 52), 1), (60, (120, 24, 64), 3), (92, (120, 32, 76), 1),
        (124, (24, 80, 10), 1), (156, (114, 80, 50), 1), (188, (19, 83, 211), 1),
        (220, (240, 16, 208), 1), (252, (120, 0, 120), 1), (280, (0, 0, 240), 0),
        (312, HALF, 1), (340, BACKGROUND, 0),
    ):
        frame.expect(x, 46, rgb, tolerance)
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


def check_d3d12(folder):
    frame = Frame(folder, "d3d12")
    for x in (32, 88):
        frame.expect(x - 4, 55, LEFT)
        frame.expect(x, 55, RIGHT)
        frame.expect(x + 4, 55, RIGHT)
    frame.expect(144, 55, BACKGROUND)
    frame.expect(200, 55, BACKGROUND)


def values(block, name):
    return re.findall(rf"^\s+{re.escape(name)}:\s+[^=\n]+ = (\S+)", block, re.MULTILINE)


def native_frames(calls):
    primary = [1] * 8 + [2, 2, 2, 1] + [1] * 3
    wanted = [
        ("first", primary, 5), ("alternate", primary, 4), ("levels", [1] * 10, 1),
        ("nearest", [3], 1), ("linear", [3], 1), ("trilinear", [3], 1),
        ("resized", [1], 1), ("restarted", [1], 1),
    ]
    actual = []
    frame = None
    for name, body in calls:
        if name.startswith("BEGIN "):
            if frame is not None:
                raise ValueError(f"missing end marker for {frame}")
            frame = name.removeprefix("BEGIN ")
            indexed, flat, presents = [], 0, 0
        elif name in ("vkCmdDrawIndexed", "vkCmdDraw", "vkQueuePresentKHR"):
            if frame is None:
                raise ValueError(f"unexpected native {name} outside a presented frame")
            if name == "vkCmdDrawIndexed":
                if values(body, "indexCount") != ["6"]:
                    raise ValueError(f"expected a six-index panel in {frame}")
                indexed.append(int(values(body, "instanceCount")[0]))
            flat += name == "vkCmdDraw"
            presents += name == "vkQueuePresentKHR"
        elif name.startswith("END "):
            if presents != 1:
                raise ValueError(f"{frame} presented {presents} times")
            actual.append((frame, indexed, flat))
            frame = None
    if frame is not None or actual != wanted:
        raise ValueError(f"unexpected native draw sequence {actual}")
    print(f"Native draws and presented frames matched {actual}")


def native_uploads(calls):
    wanted = [
        ([(0, 0, 64, 64)], 16384),
        ([(0, 0, 64, 64), (1, 16384, 32, 32), (2, 20480, 16, 16), (3, 21504, 8, 8),
          (4, 21760, 4, 4), (5, 21824, 2, 2), (6, 21840, 1, 1)], 21844),
        ([(0, 0, 5, 3), (1, 60, 2, 1), (2, 68, 1, 1)], 72),
        ([(0, 0, 1, 1)], 4),
        ([(0, 0, 96, 91)], 34944),
        ([(0, 0, 1, 1)], 4),
    ]
    buffers, images, allocations, bound = {}, {}, {}, {}
    actual = []
    for index, (name, body) in enumerate(calls):
        if name == "vkCreateBuffer":
            buffers[values(body, "pBuffer")[0]] = int(values(body, "size")[0])
        elif name == "vkCreateImage":
            images[values(body, "pImage")[0]] = int(values(body, "mipLevels")[0])
        elif name == "vkGetImageMemoryRequirements":
            allocations[values(body, "image")[0]] = int(values(body, "size")[0])
        elif name == "vkBindImageMemory":
            bound[values(body, "image")[0]] = values(body, "memory")[0]
        elif name == "vkCmdCopyBufferToImage":
            image, = values(body, "dstImage")
            buffer, = values(body, "srcBuffer")
            regions = list(zip(*(map(int, values(body, key)) for key in ("mipLevel", "bufferOffset", "width", "height"))))
            size = buffers[buffer]
            if images[image] != len(regions) or allocations[image] < size:
                raise ValueError(f"upload has incomplete image allocation {image}")
            submit = next(body for name, body in calls[index + 1:] if name == "vkQueueSubmit")
            fence, = values(submit, "fence")
            following = calls[index + 1:]
            wait = next(i for i, (name, body) in enumerate(following) if name == "vkWaitForFences" and
                        fence in re.findall(r"pFences\[\d+\]:[^=\n]+ = (\S+)", body))
            destroy = next(i for i, (name, body) in enumerate(following)
                           if name == "vkDestroyImage" and values(body, "image") == [image])
            free = next(i for i, (name, body) in enumerate(following)
                        if name == "vkFreeMemory" and values(body, "memory") == [bound[image]])
            if not wait < destroy < free:
                raise ValueError(f"upload fence or image release out of order for {image}")
            print(f"Upload {regions}, staging {size} bytes, image allocation {allocations[image]} bytes")
            actual.append((regions, size))
    if actual != wanted:
        raise ValueError(f"unexpected native uploads {actual}")


def check_native(path):
    raw = path.read_bytes()
    trace = raw.decode("utf-16" if raw.startswith((b"\xff\xfe", b"\xfe\xff")) else "utf-8-sig")
    trace = trace.replace("\r\n", "\n")
    if any(trace.count(check) != 2 for check in ("  - Synchronization", "  - Object lifetime")):
        raise ValueError("expected validation on both device lifetimes")
    if re.search(r"(?im)^(?:Validation (?:Error|Warning):)|VUID-|SYNC-HAZARD", trace):
        raise ValueError("Vulkan validation reported an error or warning")
    if re.search(r"(?m)^vkCmdBlitImage", trace):
        raise ValueError("unexpected Vulkan blit in the CPU-generated mip uploads")
    calls = re.findall(r"^(vk\w+(?=\()|(?:BEGIN|END) [^\n]+)[^\n]*\n((?:[ \t]+[^\n]*\n)*)", trace, re.MULTILINE)
    if sum(name == "vkDestroyInstance" for name, _ in calls) != 2:
        raise ValueError("expected one instance destruction per lifetime")
    native_frames(calls)
    native_uploads(calls)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("backend", choices=("vulkan", "d3d12"))
    parser.add_argument("folder", type=Path)
    parser.add_argument("--trace", type=Path)
    parser.add_argument("--workloads", action="store_true")
    args = parser.parse_args()
    if args.backend == "vulkan":
        check_vulkan(args.folder, args.workloads)
    else:
        check_d3d12(args.folder)
    if args.trace:
        check_native(args.trace)
