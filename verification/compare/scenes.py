from collections.abc import Callable
from dataclasses import dataclass
from hashlib import sha256
from itertools import pairwise
from math import ceil, floor, hypot, log2, pi, sqrt, tan
from pathlib import Path

from filtering import Frame
from large_mesh import GRIDS
from lighting import TINTED_TEXEL, shaded

from .evidence import require, rgb_digest


WIDTH, HEIGHT = 1280, 720
FOCAL_PIXELS = HEIGHT / 2
FONT = Path(__file__).resolve().parents[2] / "assets/fonts/6x13.bdf"
TEXELS = ((221, 65, 46), (28, 175, 117), (44, 105, 231), (67, 46, 98), (253, 205, 54), (31, 194, 205))
SURFACE_COSINE, AMBIENT, INTENSITY = 0.8, 0.25, 0.7
FRAME_BACKGROUNDS = {1: (12, 93, 221), 16: (13, 93, 221)}


class Exact:
    def image(self, background):
        return filled(self.size, background, self.rectangles())

    def check(self, path, background):
        expected = sha256(self.image(background)).hexdigest()
        require(rgb_digest(path, self.size) == expected, f"{path.name} differs from the expected scene")


def filled(size, background, rectangles):
    width, height = size
    rows = [bytearray(bytes(background) * width) for _ in range(height)]
    for *edges, color in rectangles:
        left, right, top, bottom = (ceil(edge - 0.5) for edge in edges)
        for row in rows[top:bottom]:
            row[3 * left:3 * right] = bytes(color) * (right - left)
    return b"".join(rows)


@dataclass(frozen=True)
class Surface:
    left: float
    right: float
    top: float
    bottom: float
    z: float
    texel: int


GRID_SURFACES = (
    *(Surface(-576 + 384 * column, -192 + 384 * column, 315 - 315 * row, -315 * row, -360, 3 * row + column)
      for row in range(2) for column in range(3)),
    Surface(-248, -168, 115, 35, -180, 4),
)


@dataclass(frozen=True)
class Pose:
    scale: float = 1
    x: float = 0
    y: float = 0
    z: float = 0


SINGLE = (Pose(),)
TILES = tuple(Pose(1 / 8, 160 * column - 560, 315 - 90 * row, -315) for row in range(8) for column in range(8))
BURST = tuple(Pose(2 / 9, 320 * column - 480, 180 - 360 * row, -280) for row in range(2) for column in range(4))


@dataclass(frozen=True)
class Scene(Exact):
    size = WIDTH, HEIGHT
    grid: str
    poses: tuple[Pose, ...]
    lit: bool

    @property
    def meshes(self):
        return len(self.poses)

    @property
    def indices(self):
        return GRIDS[self.grid].indices

    @property
    def mesh_bytes(self):
        return GRIDS[self.grid].vertices * (32 if self.lit else 20) + 4 * self.indices

    def rectangles(self):
        for pose in self.poses:
            for surface in GRID_SURFACES:
                pixels = FOCAL_PIXELS / -(pose.scale * surface.z + pose.z)
                color = TEXELS[surface.texel]
                if self.lit:
                    color = shaded(color, SURFACE_COSINE, AMBIENT, INTENSITY)
                yield (*(WIDTH / 2 + pixels * (pose.scale * x + pose.x) for x in (surface.left, surface.right)),
                       *(HEIGHT / 2 - pixels * (pose.scale * y + pose.y) for y in (surface.top, surface.bottom)), color)


STARTUP_SCENES = {
    f"{name}-{kind}": Scene(grid, poses, kind == "lit")
    for name, grid, poses in (("burst", "small", BURST), ("small", "small", SINGLE), ("large", "large", SINGLE))
    for kind in ("unlit", "lit")
}


def without_lit(workloads):
    return [name for name in workloads if not name.endswith("-lit")]


def check_startup_images(directory, name):
    for frame, background in FRAME_BACKGROUNDS.items():
        STARTUP_SCENES[name].check(directory / f"{name}-{frame}.bmp", background)


@dataclass(frozen=True)
class Caller(Exact):
    size: tuple[int, int]
    rectangles: Callable


def text_rectangles(text, left, top, scale, color):
    glyphs = {}
    for block in FONT.read_text(encoding="utf-8").split("STARTCHAR")[1:]:
        fields, _, bitmap = block.partition("BITMAP\n")
        glyphs[int(fields.partition("ENCODING ")[2].split()[0])] = [int(row, 16) for row in bitmap.split()[:13]]
    return tuple((x, x + scale, y, y + scale, color)
                 for index, character in enumerate(text) for row, bits in enumerate(glyphs[ord(character)])
                 for column in range(6) if bits & 0x80 >> column
                 for x, y in [(left + scale * (6 * index + column), top + scale * row)])


MOSAIC_PIXELS = 180 / tan(pi / 6) / 5
MINT = (65, 211, 175)
TILE = ((255, 229, 148), (251, 113, 101)), ((65, 139, 213), (65, 211, 175))


def mosaic_quad(x, y, scale, texels):
    half, cells = 0.75 * scale, len(texels)
    left, top, step = x - half, y + half, 2 * half / cells
    return tuple((320 + MOSAIC_PIXELS * (left + step * column), 320 + MOSAIC_PIXELS * (left + step * (column + 1)),
                  180 - MOSAIC_PIXELS * (top - step * row), 180 - MOSAIC_PIXELS * (top - step * (row + 1)), color)
                 for row, colors in enumerate(texels) for column, color in enumerate(colors))


MOTION = Caller((320, 144), lambda: ((20, 32, 75, 87, (255, 203, 0)), *text_rectangles("30 FPS", 16, 16, 2, (245, 245, 245))))
MOSAIC = Caller((640, 360), lambda: (
    *mosaic_quad(-2, 0, 1, ((MINT,),)), *mosaic_quad(0, 0, 1, TILE),
    *(rectangle for y in (0.4, -0.4) for x in (1.6, 2.4) for rectangle in mosaic_quad(x, y, 0.44, TILE)),
    *text_rectangles("Scroll to zoom", 236, 16, 2, (255, 255, 255))))

SNAPPED = 1 / 256
SAMPLES = (0, 0), *((x, y) for x in (-SNAPPED, SNAPPED) for y in (-SNAPPED, SNAPPED))


@dataclass(frozen=True)
class Sampled:
    size: tuple[int, int]
    sample: Callable

    def check(self, path, background):
        frame = Frame(path.parent, path.stem, *self.size)
        width, height = self.size
        for y in range(height):
            for x in range(width):
                color = frame.pixel(x, y)
                require(any(blends(color, *blend) for blend in self.accepted(x, y, background)),
                        f"{path.name} differs from the expected scene at ({x}, {y}), {color}")

    def accepted(self, x, y, background):
        for dx, dy in SAMPLES:
            yield from self.sample(x + 0.5 + dx, y + 0.5 + dy) or (within(background, 0),)


def within(color, tolerance):
    return color, color, tolerance


def blends(color, start, end, tolerance):
    lowest, highest = 0, 1
    for channel, first, last in zip(color, start, end):
        if first == last:
            if abs(channel - first) > tolerance:
                return False
        else:
            weights = sorted((channel + error - first) / (last - first) for error in (-tolerance, tolerance))
            lowest, highest = max(lowest, weights[0]), min(highest, weights[1])
    return lowest <= highest


@dataclass(frozen=True)
class Strip:
    left: float
    right: float
    near: float
    far: float
    normals: tuple[tuple[float, float], tuple[float, float]]


COPY_PIXELS = 300 / tan(pi / 6)
FACING, AWAY, OBLIQUE, STEEP = (0, 1), (0, -1), (0.6, 0.8), (0.8, 0.6)
STRIPS = (Strip(-3, -2, 0, 0, (FACING, FACING)), Strip(-1.5, -0.5, 0, 0, (AWAY, AWAY)),
          Strip(0, 1, 0, 0, (OBLIQUE, OBLIQUE)), Strip(1.25, 2, 0, -0.125, (FACING, OBLIQUE)),
          Strip(2, 2.75, -0.125, -0.5, (OBLIQUE, STEEP)))


def matched_copies(lit):
    def sample(x, y):
        ray_x, ray_y = (x - 400) / COPY_PIXELS, (300 - y) / COPY_PIXELS
        column, row = round(110 * ray_x / 7), round(110 * ray_y / 5)
        if abs(column) > 20 or abs(row) > 12:
            return None
        for strip in STRIPS:
            left, right = 7 * column + strip.left, 7 * column + strip.right
            near, far = 110 - strip.near, 110 - strip.far
            along = (ray_x * near - left) / (right - left - ray_x * (far - near))
            if 0 <= along <= 1 and abs(ray_y * (near + along * (far - near)) - 5 * row) <= 1:
                if not lit:
                    return within(TINTED_TEXEL, 0),
                across, toward = ((1 - along) * a + along * b for a, b in zip(*strip.normals))
                return within(shaded(TINTED_TEXEL, toward / hypot(across, toward)), 1),
        return None
    return Sampled((800, 600), sample)


def checker_level():
    return [[(240 * ((x + y) % 2), (16, 48, 112, 208)[x // 2 % 4], 40 + y % 8 * 24) for x in range(64)] for y in range(64)]


def halved(level):
    size = len(level) // 2
    return [[tuple((sum(channel) + 2) // 4 for channel in zip(*(level[2 * y + dy][2 * x + dx] for dy in (0, 1) for dx in (0, 1))))
             for x in range(size)] for y in range(size)]


LEVELS = [checker_level()]
while len(LEVELS[-1]) > 1:
    LEVELS.append(halved(LEVELS[-1]))
FLOOR_COPIES = (72, 192, 312)
WEIGHT_ERROR = 2


def floor_texel(x, y, center):
    depth = 2.5 * 128 / (y - 128)
    z = 1 - depth
    return 32 * ((x - 192) / 128 * depth - (192 - center) / 128 * z + 1), 64 * (z + 16) / 12


def smooth_texel(level, u, v):
    size = len(LEVELS[level])
    column, row = (texel * size / 64 - 0.5 for texel in (u, v))
    x, y = floor(column), floor(row)
    corners = [(LEVELS[level][min(max(y + dy, 0), size - 1)][min(max(x + dx, 0), size - 1)],
                (column - x if dx else 1 - column + x) * (row - y if dy else 1 - row + y)) for dy in (0, 1) for dx in (0, 1)]
    return tuple(sum(texel[channel] * weight for texel, weight in corners) for channel in range(3))


def detail_range(x, y, center):
    left, top = floor(x) // 2 * 2 + 0.5, floor(y) // 2 * 2 + 0.5
    (a, b), (c, d) = ([floor_texel(left + column, top + row, center) for column in (0, 1)] for row in (0, 1))
    across, down = ([[abs(after - before) for before, after in zip(*edge)] for edge in edges]
                    for edges in (((a, b), (c, d)), ((a, c), (b, d))))
    smallest = max(min(map(max, across)), min(map(max, down)))
    largest = sqrt(2) * max(map(sum, across + down))
    return (min(max(log2(scale), 0), len(LEVELS) - 1) for scale in (smallest, largest))


def trilinear_texel(detail, u, v):
    level = min(floor(detail), len(LEVELS) - 2)
    near, far = smooth_texel(level, u, v), smooth_texel(level + 1, u, v)
    return tuple(a + (b - a) * (detail - level) for a, b in zip(near, far))


def trilinear_blends(x, y, center, u, v):
    lowest, highest = detail_range(x, y, center)
    details = sorted({lowest, highest, *range(ceil(lowest), floor(highest) + 1)})
    colors = [trilinear_texel(detail, u, v) for detail in details]
    return [(start, end, WEIGHT_ERROR) for start, end in pairwise(colors)] or [within(colors[0], WEIGHT_ERROR)]


def filtered_floor(mode):
    def sample(x, y):
        if not 128 + 320 / 17 <= y <= 192:
            return None
        for center in FLOOR_COPIES:
            u, v = floor_texel(x, y, center)
            if not 0 <= u <= 64:
                continue
            if mode == "nearest":
                return within(LEVELS[0][min(max(floor(v), 0), 63)][min(floor(u), 63)], 0),
            return [within(smooth_texel(0, u, v), WEIGHT_ERROR)] if mode == "linear" else trilinear_blends(x, y, center, u, v)
        return None
    return Sampled((384, 256), sample)


FOCUSED_SCENES = {
    "caller-motion": MOTION, "caller-scene": MOSAIC, "caller-scene-white": MOSAIC,
    "matched-lit": matched_copies(lit=True), "matched-unlit": matched_copies(lit=False),
    "nearest": filtered_floor("nearest"), "linear": filtered_floor("linear"), "trilinear": filtered_floor("trilinear"),
    "grid-lit": Scene("large", SINGLE, lit=True), "grid-unlit": Scene("large", SINGLE, lit=False),
    "grid-tiled": Scene("small", TILES, lit=False),
}
FOCUSED_BACKGROUNDS = {1: (12, 93, 221), 2: (13, 93, 221)}


def check_focused_images(directory, name):
    for frame, background in FOCUSED_BACKGROUNDS.items():
        FOCUSED_SCENES[name].check(directory / f"{name}-{frame}.bmp", background)
