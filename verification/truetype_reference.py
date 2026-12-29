from hashlib import sha256
from math import ceil, floor
from pathlib import Path

import fontTools
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.basePen import BasePen
from fontTools.pens.t2CharStringPen import T2CharStringPen
from fontTools.ttLib import TTFont


FONT_PATH = Path(__file__).resolve().parents[1] / "assets/fonts/noto-sans/NotoSans-Regular.ttf"
FONT_HASH = "478c558ea716033cd60c03438f628dfa75694dcf6b5f6d505a2f05fd2b4f3823"
FONTTOOLS_VERSION = "4.69.1"
LABEL = "A é☃\ng W"
SIZES = (18, 31)
METRIC_STRINGS = ("A", " ", "é", "?", "☃", "g", "W", LABEL, "A  ")
LINE_SPACING = 2
SUPERSAMPLE = 64
CURVE_SEGMENTS = 24


def save_as_opentype(font, path):
    glyphs = font.getGlyphSet()
    outlines = {}
    for name in font.getGlyphOrder():
        pen = T2CharStringPen(glyphs[name].width, glyphs)
        glyphs[name].draw(pen)
        outlines[name] = pen.getCharString()
    lines = font["hhea"]
    builder = FontBuilder(font["head"].unitsPerEm, isTTF=False)
    builder.setupGlyphOrder(font.getGlyphOrder())
    builder.setupCharacterMap(font.getBestCmap())
    builder.setupCFF("Outlines", {"FullName": "Outlines"}, outlines, {})
    builder.setupHorizontalMetrics(dict(font["hmtx"].metrics))
    builder.setupHorizontalHeader(ascent=lines.ascent, descent=lines.descent)
    builder.setupNameTable({"familyName": "Outlines", "styleName": "Regular"})
    builder.setupOS2()
    builder.setupPost()
    builder.save(path)


class Outline(BasePen):
    def __init__(self, glyphs):
        super().__init__(glyphs)
        self.edges = []

    def _moveTo(self, point):
        self.start = self.last = point

    def _lineTo(self, point):
        if self.last[1] != point[1]:
            self.edges.append((self.last, point))
        self.last = point

    def _qCurveToOne(self, control, end):
        first_x, first_y = self.last
        for step in range(1, CURVE_SEGMENTS + 1):
            t = step / CURVE_SEGMENTS
            u = 1 - t
            self._lineTo((u * u * first_x + 2 * u * t * control[0] + t * t * end[0],
                          u * u * first_y + 2 * u * t * control[1] + t * t * end[1]))

    def _closePath(self):
        self._lineTo(self.start)


class Reference:
    def __init__(self):
        if fontTools.__version__ != FONTTOOLS_VERSION:
            raise ValueError(f"Use fontTools {FONTTOOLS_VERSION}, got {fontTools.__version__}")
        if sha256(FONT_PATH.read_bytes()).hexdigest() != FONT_HASH:
            raise ValueError("incorrect Noto Sans reference input")
        self.font = TTFont(FONT_PATH)
        self.cmap = self.font.getBestCmap()
        self.ascent = self.font["hhea"].ascent
        self.height = self.ascent - self.font["hhea"].descent
        self.glyphs = self.font.getGlyphSet()
        self.cache = {}

    def glyph_name(self, scalar):
        return self.cmap.get(ord(scalar), self.cmap[ord("?")])

    def advance(self, scalar, size):
        design_advance, _ = self.font["hmtx"][self.glyph_name(scalar)]
        return design_advance * size // self.height

    def vertical(self, size):
        return self.ascent * size // self.height, size + LINE_SPACING

    def metrics(self):
        rows = []
        for size in SIZES:
            baseline, line_height = self.vertical(size)
            for index, text in enumerate(METRIC_STRINGS):
                widths = [sum(self.advance(scalar, size) for scalar in line) for line in text.split("\n")]
                fallbacks = sum(ord(scalar) not in self.cmap for scalar in text if scalar != "\n")
                rows.append((size, index, max(widths), size + (len(widths) - 1) * line_height, baseline,
                             line_height, len(widths), fallbacks))
        return rows

    def coverage(self, scalar, size):
        name = self.glyph_name(scalar)
        key = name, size
        if key not in self.cache:
            pen = Outline(self.glyphs)
            self.glyphs[name].draw(pen)
            scale = size / self.height
            edges = [((x0 * scale, -y0 * scale), (x1 * scale, -y1 * scale))
                     for (x0, y0), (x1, y1) in pen.edges]
            self.cache[key] = raster(edges)
        return self.cache[key]


def raster(edges):
    if not edges:
        return {}
    points = [point for edge in edges for point in edge]
    left = floor(min(x for x, _ in points))
    right = ceil(max(x for x, _ in points))
    top = floor(min(y for _, y in points))
    bottom = ceil(max(y for _, y in points))
    counts = {}
    for row in range(top, bottom):
        for sub_y in range(SUPERSAMPLE):
            y = row + (sub_y + 0.5) / SUPERSAMPLE
            crossings = sorted((x0 + (y - y0) * (x1 - x0) / (y1 - y0), 1 if y0 < y1 else -1)
                               for (x0, y0), (x1, y1) in edges if min(y0, y1) <= y < max(y0, y1))
            winding = crossing = 0
            for sub_x in range(left * SUPERSAMPLE, right * SUPERSAMPLE):
                x = (sub_x + 0.5) / SUPERSAMPLE
                while crossing < len(crossings) and crossings[crossing][0] <= x:
                    winding += crossings[crossing][1]
                    crossing += 1
                if winding:
                    pixel = sub_x // SUPERSAMPLE, row
                    counts[pixel] = counts.get(pixel, 0) + 1
    return {pixel: round(count * 255 / SUPERSAMPLE**2) for pixel, count in counts.items()}
