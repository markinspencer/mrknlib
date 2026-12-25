from dataclasses import dataclass
from hashlib import sha256
from math import ceil

from large_mesh import GRIDS
from lighting import shaded

from .evidence import require, rgb_digest


WIDTH, HEIGHT = 1280, 720
FOCAL_PIXELS = HEIGHT / 2
TEXELS = ((221, 65, 46), (28, 175, 117), (44, 105, 231), (67, 46, 98), (253, 205, 54), (31, 194, 205))
SURFACE_COSINE, AMBIENT, INTENSITY = 0.8, 0.25, 0.7
FRAME_BACKGROUNDS = {1: (12, 93, 221), 16: (13, 93, 221)}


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
BURST = tuple(Pose(2 / 9, 320 * column - 480, 180 - 360 * row, -280) for row in range(2) for column in range(4))


@dataclass(frozen=True)
class Scene:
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

    def image(self, background):
        rows = [bytearray(bytes(background) * WIDTH) for _ in range(HEIGHT)]
        for pose in self.poses:
            for surface in GRID_SURFACES:
                pixels = FOCAL_PIXELS / -(pose.scale * surface.z + pose.z)
                left, right = (ceil(WIDTH / 2 + pixels * (pose.scale * x + pose.x) - 0.5)
                               for x in (surface.left, surface.right))
                top, bottom = (ceil(HEIGHT / 2 - pixels * (pose.scale * y + pose.y) - 0.5)
                               for y in (surface.top, surface.bottom))
                color = TEXELS[surface.texel]
                if self.lit:
                    color = shaded(color, SURFACE_COSINE, AMBIENT, INTENSITY)
                for row in rows[top:bottom]:
                    row[3 * left:3 * right] = bytes(color) * (right - left)
        return b"".join(rows)


STARTUP_SCENES = {
    f"{name}-{kind}": Scene(grid, poses, kind == "lit")
    for name, grid, poses in (("burst", "small", BURST), ("small", "small", SINGLE), ("large", "large", SINGLE))
    for kind in ("unlit", "lit")
}


def check_startup_images(directory, name):
    for frame, background in FRAME_BACKGROUNDS.items():
        path = directory / f"{name}-{frame}.bmp"
        expected = sha256(STARTUP_SCENES[name].image(background)).hexdigest()
        require(rgb_digest(path, (WIDTH, HEIGHT)) == expected, f"{path.name} differs from the expected scene")
