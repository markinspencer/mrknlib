import argparse
import json
from pathlib import Path
import shutil
import struct

from package import FORMATS, POWERSHELL, command, require
from truetype_reference import FONT_PATH, LABEL, Reference, save_as_opentype


ROOT = Path(__file__).resolve().parents[1]
WIDTH, HEIGHT = 256, 128
PIXEL_TOLERANCE = 20
COVERAGE_ERROR_FRACTION = 0.025
CONTROL_GLYPHS = {174: (0, 0xFC, 0x84, 0x84, 0xFC, 0x84, 0x84, 0x84, 0, 0),
                  198: (0, 0, 0x20, 0x50, 0x88, 0x88, 0x88, 0xF8, 0x88, 0x88, 0x88, 0, 0)}
CAPTURES = {"before": 64, "held": 96, "labels": 128, "queued": 160, "reloaded": 192, "opentype": 208}


def build(library, caller, backend, output, log):
    args = [*POWERSHELL, library / "tools/build-project.ps1", "-Source", "truetype.jai",
            "-Backend", backend, "-OutputDirectory", output]
    command(args, cwd=caller, log=log)


def verify_metrics(program, launch, logs, backend, reference):
    output = command([program], cwd=launch, log=logs / f"{backend}-headless.log")
    actual = [tuple(map(int, line.split()[1:])) for line in output.splitlines() if line.startswith("METRIC ")]
    require(actual == reference.metrics(), f"{backend} metrics differ from fontTools: {actual}")
    require("PASS TrueType headless" in output, f"{backend} headless diagnostics incomplete")


def render_reference(reference, marker, labels, baseline_offset=0):
    pixels = [(0, 0, 0)] * (WIDTH * HEIGHT)
    outline_pixels = set()

    def put(x, y, rgb):
        if 0 <= x < WIDTH and 0 <= y < HEIGHT:
            pixels[y * WIDTH + x] = rgb

    for x, rows in CONTROL_GLYPHS.items():
        for row, mask in enumerate(rows):
            for column in range(6):
                if mask & (0x80 >> column):
                    put(x + column, 78 + row, (255, 255, 255))
    put(WIDTH - 1, HEIGHT - 1, (marker, 27, 59))

    if labels:
        for size, origin_x, origin_y, guides in ((18, 18, 12, True), (31, 78, 12, True),
                                                 (18, -8, 94, False), (31, 224, -19, False)):
            baseline, line_height = reference.vertical(size)
            if guides:
                width = max(sum(reference.advance(scalar, size) for scalar in line) for line in LABEL.split("\n"))
                for x in range(origin_x, origin_x + width):
                    put(x, origin_y - 3, (29, 132, 71))
            for line_number, line in enumerate(LABEL.split("\n")):
                y = origin_y + baseline + line_height * line_number
                if guides:
                    for x in (origin_x - 4, origin_x - 3):
                        put(x, y, (129, 99, 59))
                pen = origin_x
                for scalar in line:
                    for (left, top), alpha in reference.coverage(scalar, size).items():
                        shift = baseline_offset if origin_x == 18 else 0
                        px, py = pen + left, y + top + shift
                        if alpha and 0 <= px < WIDTH and 0 <= py < HEIGHT:
                            prior = pixels[py * WIDTH + px][0]
                            covered = alpha + round(prior * (255 - alpha) / 255)
                            put(px, py, (covered, covered, covered))
                            outline_pixels.add((px, py))
                    pen += reference.advance(scalar, size)
    return pixels, outline_pixels


def read_capture(path):
    bmp = path.read_bytes()
    kind, _, offset = struct.unpack_from("<2sI4xI", bmp)
    width, height, planes, depth, compression = struct.unpack_from("<iiHHI", bmp, 18)
    require((kind, width, height, planes, depth, compression) == (b"BM", WIDTH, -HEIGHT, 1, 32, 0),
            f"unexpected client bitmap format in {path}")
    require(len(bmp) == offset + WIDTH * HEIGHT * 4, f"wrong client bitmap length in {path}")
    return [(r, g, b) for b, g, r, _ in struct.iter_unpack("BBBB", bmp[offset:])]


def verify_capture(path, expected, outline_pixels):
    actual = read_capture(path)
    edges = {(x + dx, y + dy) for x, y in outline_pixels for dx in (-1, 0, 1) for dy in (-1, 0, 1)}
    total_error = max_error = coverage = 0
    for index, (seen, wanted) in enumerate(zip(actual, expected, strict=True)):
        point = index % WIDTH, index // WIDTH
        if point not in edges:
            require(seen == wanted, f"{path.name} pixel {point}: expected {wanted}, got {seen}")
            continue
        require(seen[0] == seen[1] == seen[2], f"{path.name} pixel {point}: colored fringe {seen}")
        difference = abs(seen[0] - wanted[0])
        require(difference <= PIXEL_TOLERANCE, f"{path.name} pixel {point}: deviation {difference}")
        total_error += difference
        max_error = max(max_error, difference)
        coverage += wanted[0]
    relative = total_error / coverage if coverage else 0
    require(relative <= COVERAGE_ERROR_FRACTION, f"{path.name} coverage error {relative:.2%}")
    print(f"{path.name} matched {WIDTH * HEIGHT} pixels, max coverage deviation {max_error}, total {relative:.2%}")
    return actual[:-1]


def verify_frames(program, launch, logs, backend, reference):
    captures = logs / backend
    captures.mkdir()
    output = command([program, captures], cwd=launch, log=logs / f"{backend}-frames.log")
    require(f"PASS TrueType {backend.upper()}" in output, f"{backend} frame diagnostics incomplete")
    images = {}
    for name, marker in CAPTURES.items():
        expected, outline_pixels = render_reference(reference, marker, labels=name not in ("before", "held"))
        images[name] = verify_capture(captures / f"{name}.bmp", expected, outline_pixels)
    require(images["before"] == images["held"], f"{backend} bad inputs disturbed existing fonts")
    require(images["labels"] == images["queued"] == images["reloaded"],
            f"{backend} changed the label across repeat, release or reload")
    shifted = captures / "shifted.bmp"
    expected, outline_pixels = render_reference(reference, 224, labels=True, baseline_offset=1)
    verify_capture(shifted, expected, outline_pixels)
    expected, outline_pixels = render_reference(reference, 224, labels=True)
    try:
        verify_capture(shifted, expected, outline_pixels)
    except RuntimeError as error:
        print(f"Detected deliberately shifted baseline: {error}")
    else:
        raise RuntimeError(f"{backend} accepted a one-pixel baseline error")
    return images


def scenario(output, build_only):
    reference = Reference()
    caller = output / "Separate Caller"
    launch = output / "Unrelated Launch"
    moved = output / "Moved Applications"
    logs = output / "evidence"
    for directory in (caller, launch, moved, logs):
        directory.mkdir(parents=True)
    library = output / "Separate Library"
    for directory in ("modules", "shaders", "tools"):
        shutil.copytree(ROOT / directory, library / directory)
    fixtures = ROOT / "verification/fixtures"
    for name in ("truetype.jai", "renderer_check.jai"):
        shutil.copyfile(fixtures / name, caller / name)
    shutil.copytree(fixtures / "truetype", caller / "truetype")
    fonts = caller / "assets"
    shutil.copytree(FONT_PATH.parent, fonts / "noto-sans")
    shutil.copyfile(ROOT / "assets/fonts/6x13.bdf", fonts / "6x13.bdf")
    (fonts / "damaged.ttf").write_bytes(FONT_PATH.read_bytes()[:24])
    save_as_opentype(reference.font, fonts / "outlines.otf")
    (launch / "assets/noto-sans").mkdir(parents=True)
    (launch / "assets/noto-sans" / FONT_PATH.name).write_bytes(b"Wrong font in the working directory.")
    (logs / "expected-metrics.json").write_text(json.dumps(reference.metrics(), indent=2) + "\n", encoding="utf-8")

    all_images = []
    for backend in FORMATS:
        package = caller / (backend + " Package")
        build(library, caller, backend, package, logs / f"{backend}-build.log")
        relocated = moved / package.name
        package.rename(relocated)
        program = relocated / "truetype.exe"
        notice = (relocated / "FreeType-NOTICE.txt").read_text()
        require("work of the FreeType Team" in notice, "missing FreeType attribution")
        require((relocated / "assets/noto-sans/OFL.txt").read_bytes() == FONT_PATH.with_name("OFL.txt").read_bytes(),
                "font notice changed during packaging")
        dependencies = command(["dumpbin.exe", "/dependents", program], cwd=launch,
                               log=logs / f"{backend}-dependencies.log")
        require("freetype.dll" not in dependencies.lower() and not (relocated / "freetype.dll").exists(),
                "relocated package requires a FreeType DLL")
        verify_metrics(program, launch, logs, backend, reference)
        if not build_only:
            all_images.append(verify_frames(program, launch, logs, backend, reference))
    if not build_only:
        require(all_images[0] == all_images[1], "Vulkan and Direct3D 12 produced different client pixels")
        print("PASS Vulkan and Direct3D 12 produced identical text frames")
    print(f"PASS relocated packages and independent metrics. Evidence in {logs}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Check TrueType text with the same relocated caller on both renderers")
    parser.add_argument("--out", type=Path, required=True, help="new directory for disposable inputs and evidence")
    parser.add_argument("--build-only", action="store_true", help="build and check CPU metrics without opening a window")
    args = parser.parse_args()
    require(not args.out.exists(), f"evidence directory already exists: {args.out}")
    scenario(args.out.resolve(), args.build_only)
