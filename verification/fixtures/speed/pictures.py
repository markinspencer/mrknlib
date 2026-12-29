from pathlib import Path
import struct
import zlib


WIDTH, HEIGHT = 1280, 720
BACKGROUND = bytes((17, 24, 39, 255))
PIXELS = WIDTH * HEIGHT


def png(path, data, width=WIDTH, height=HEIGHT):
    def chunk(tag, payload):
        return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", zlib.crc32(tag + payload))

    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    rows = b"".join(b"\0" + data[i:i+4*width] for i in range(0, len(data), 4*width))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def pictures(folder):
    files = sorted(folder.glob("*.rgba"))
    if len(files) != 19:
        raise ValueError(f"Expected 19 captures in {folder}, found {len(files)}")
    for file in files:
        data = file.read_bytes()
        if len(data) != PIXELS * 4:
            raise ValueError(file)
        png(file.with_suffix(".png"), data)
    return [file.name for file in files]


def compare(folder):
    names = pictures(folder / "raylib")
    lines = ["scene,foreground,vulkan_different,d3d12_different"]
    for backend in ("vulkan", "d3d12"):
        if pictures(folder / backend) != names:
            raise ValueError(f"Scenes differ on {backend}")
    failed = []
    for name in names:
        expected = (folder / "raylib" / name).read_bytes()
        foreground = PIXELS - expected.count(BACKGROUND)
        if (foreground == 0) != name.startswith("empty-"):
            raise ValueError(f"Unexpected foreground in {name}")
        row = [Path(name).stem, foreground]
        for backend in ("vulkan", "d3d12"):
            data = (folder / backend / name).read_bytes()
            difference = 0
            if data != expected:
                difference = sum(a != b for a, b in zip(memoryview(data).cast("I"), memoryview(expected).cast("I")))
            row.append(difference)
            if difference:
                failed.append((name, backend, difference))
        lines.append(",".join(map(str, row)))
    (folder / "pixels.csv").write_text("\n".join(lines) + "\n")
    if failed:
        raise ValueError(f"Inspect differing pictures: {failed}")
