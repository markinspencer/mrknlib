import io
import itertools
import struct
import sys
import zlib
from pathlib import Path

from PIL import Image, ImageSequence

WIDTH, HEIGHT = 9, 5
SAMPLES = []


def add(name, file_type, size, pixel_format, data, pixels, tolerance=0, pillow=True, frames=1, delays=(), levels=1):
    if pillow:
        check_with_pillow(name, data, size, pixel_format, pixels, tolerance)
    SAMPLES.append((name, file_type, *size, pixel_format, data, bytes(pixels), tolerance, levels, frames, delays))


def check_with_pillow(name, data, size, pixel_format, pixels, tolerance):
    picture = Image.open(io.BytesIO(data))
    mode = {"GRAY8": "L", "GRAY_ALPHA8": "LA", "RGB8": "RGB", "RGBA8": "RGBA"}[pixel_format]
    decoded = b"".join(frame.convert(mode).tobytes() for frame in ImageSequence.Iterator(picture))
    worst = max((abs(a - b) for a, b in zip(decoded, pixels)), default=0)
    if picture.size != size or len(decoded) != len(pixels) or worst > tolerance:
        sys.exit(f"FAIL Pillow reads {name} differently: {picture.size} {picture.mode} off by {worst}")


def picture(width=WIDTH, height=HEIGHT):
    return [
        [((x * 53 + y * 17) % 256, (y * 97 + x * 11) % 256, (200 - x * 31 - y * 23) % 256, (255 - x * 40 - y * 29) % 256)
         for x in range(width)]
        for y in range(height)
    ]


def flat(rows, channels):
    return bytes(value for row in rows for pixel in row for value in pixel[:channels])


def pack_bits(values, depth):
    bits = "".join(format(value, f"0{depth}b") for value in values)
    bits += "0" * (-len(bits) % 8)
    return bytes(int(bits[at:at + 8], 2) for at in range(0, len(bits), 8))


def filtered(rows, step):
    previous, output = bytes(len(rows[0])), b""
    for index, row in enumerate(rows):
        kind = index % 5
        line = bytearray()
        for at, value in enumerate(row):
            left = row[at - step] if at >= step else 0
            above = previous[at]
            corner = previous[at - step] if at >= step else 0
            guess = left + above - corner
            nearest = min((left, above, corner), key=lambda candidate: abs(guess - candidate))
            line.append((value - (0, left, above, (left + above) // 2, nearest)[kind]) % 256)
        output += bytes([kind]) + line
        previous = row
    return output


def chunk(kind, body):
    return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))


def png(samples, depth, color_type, extra=b"", interlaced=False):
    height, width, channels = len(samples), len(samples[0]), len(samples[0][0])
    step = max(depth * channels // 8, 1)
    passes = [(0, 0, 8, 8), (4, 0, 8, 8), (0, 4, 4, 8), (2, 0, 4, 4), (0, 2, 2, 4), (1, 0, 2, 2), (0, 1, 1, 2)]
    scan = b""
    for left, top, across, down in passes if interlaced else [(0, 0, 1, 1)]:
        rows = [pack_bits([value for pixel in samples[y][left::across] for value in pixel], depth)
                for y in range(top, height, down)]
        if rows and rows[0]:
            scan += filtered(rows, step)
    packed = zlib.compress(scan)
    header = struct.pack(">IIBBBBB", width, height, depth, color_type, 0, 0, int(interlaced))
    middle = len(packed) // 2
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + extra + chunk(b"IDAT", packed[:middle])
            + chunk(b"IDAT", packed[middle:]) + chunk(b"IEND", b""))


def png_samples():
    size = (WIDTH, HEIGHT)
    for depth in 1, 2, 4, 8:
        top = 2 ** depth - 1
        levels = [[((x * 3 + y * 5) % (top + 1),) for x in range(WIDTH)] for y in range(HEIGHT)]
        gray = [value * 255 // top for row in levels for (value,) in row]
        add(f"png gray {depth} bit", "png", size, "GRAY8", png(levels, depth, 0, interlaced=depth == 2), gray)
        key = chunk(b"tRNS", struct.pack(">H", 1))
        keyed = [part for row in levels for (value,) in row for part in (value * 255 // top, 0 if value == 1 else 255)]
        add(f"png gray {depth} bit with a clear level", "png", size, "GRAY_ALPHA8", png(levels, depth, 0, key), keyed,
            pillow=depth in (1, 8))

        colors = [((index * 71 + 13) % 256, (index * 29 + 200) % 256, (index * 111 + 5) % 256) for index in range(top + 1)]
        palette = chunk(b"PLTE", bytes(value for color in colors for value in color))
        opaque = [part for row in levels for (index,) in row for part in colors[index]]
        add(f"png palette {depth} bit", "png", size, "RGB8", png(levels, depth, 3, palette, interlaced=depth == 4), opaque)
        alphas = [0, 77]
        clear = chunk(b"tRNS", bytes(alphas))
        mixed = [part for row in levels for (index,) in row
                 for part in (*colors[index], alphas[index] if index < 2 else 255)]
        add(f"png palette {depth} bit with alpha", "png", size, "RGBA8", png(levels, depth, 3, palette + clear), mixed)

    rows = picture()
    for name, color_type, pick, pixel_format in (
        ("gray alpha", 4, lambda pixel: (pixel[0], pixel[3]), "GRAY_ALPHA8"),
        ("rgb", 2, lambda pixel: pixel[:3], "RGB8"),
        ("rgba", 6, lambda pixel: pixel, "RGBA8"),
    ):
        narrow = [[pick(pixel) for pixel in row] for row in rows]
        pixels = [value for row in narrow for pixel in row for value in pixel]
        wide = [[tuple(value * 256 + 201 for value in pixel) for pixel in row] for row in narrow]
        for interlaced in False, True:
            suffix = " interlaced" if interlaced else ""
            add(f"png {name}{suffix}", "png", size, pixel_format, png(narrow, 8, color_type, interlaced=interlaced), pixels)
            add(f"png {name} 16 bit{suffix}", "png", size, pixel_format,
                png(wide, 16, color_type, interlaced=interlaced), pixels, pillow=False)

    wide_gray = [[(pixel[0] * 256 + 201,) for pixel in row] for row in rows]
    add("png gray 16 bit", "png", size, "GRAY8", png(wide_gray, 16, 0), [pixel[0] for row in rows for pixel in row],
        pillow=False)
    key = chunk(b"tRNS", struct.pack(">HHH", *rows[1][2][:3]))
    narrow = [[pixel[:3] for pixel in row] for row in rows]
    keyed = [part for y, row in enumerate(narrow) for x, pixel in enumerate(row)
             for part in (*pixel, 0 if (x, y) == (2, 1) else 255)]
    add("png rgb with a clear color", "png", size, "RGBA8", png(narrow, 8, 2, key), keyed)


def bmp(header, palette, rows, bottom_up=True):
    padded = [row + bytes(-len(row) % 4) for row in rows]
    offset = 14 + len(header) + len(palette)
    body = b"".join(reversed(padded) if bottom_up else padded)
    return struct.pack("<2sIII", b"BM", offset + len(body), 0, offset) + header + palette + body


def bmp_header(width, height, bits, compression=0, colors=0):
    return struct.pack("<IiiHHIIiiII", 40, width, height, 1, bits, compression, 0, 2835, 2835, colors, 0)


def bmp_samples():
    size = (WIDTH, HEIGHT)
    rows = picture()
    bgr = [bytes(value for r, g, b, a in row for value in (b, g, r)) for row in rows]
    bgra = [bytes(value for r, g, b, a in row for value in (b, g, r, a)) for row in rows]
    unused = [bytes(value for r, g, b, a in row for value in (b, g, r, 0)) for row in rows]
    opaque = [value for row in rows for pixel in row for value in (*pixel[:3], 255)]
    add("bmp 24 bit", "bmp", size, "RGB8", bmp(bmp_header(WIDTH, HEIGHT, 24), b"", bgr), flat(rows, 3))
    add("bmp 24 bit from the top", "bmp", size, "RGB8", bmp(bmp_header(WIDTH, -HEIGHT, 24), b"", bgr, False), flat(rows, 3))
    add("bmp 24 bit os2", "bmp", size, "RGB8", bmp(struct.pack("<IHHHH", 12, WIDTH, HEIGHT, 1, 24), b"", bgr), flat(rows, 3))
    add("bmp 32 bit", "bmp", size, "RGBA8", bmp(bmp_header(WIDTH, HEIGHT, 32), b"", bgra), flat(rows, 4), pillow=False)
    add("bmp 32 bit from the top", "bmp", size, "RGBA8", bmp(bmp_header(WIDTH, -HEIGHT, 32), b"", bgra, False), flat(rows, 4),
        pillow=False)
    add("bmp 32 bit without alpha", "bmp", size, "RGBA8", bmp(bmp_header(WIDTH, HEIGHT, 32), b"", unused), opaque)

    masks = struct.pack("<IIII", 0xFF000000, 0x00FF0000, 0x0000FF00, 0x000000FF)
    abgr = [bytes(value for r, g, b, a in row for value in (a, b, g, r)) for row in rows]
    version4 = struct.pack("<I", 108) + bmp_header(WIDTH, HEIGHT, 32, 3)[4:] + masks + b"BGRs" + bytes(48)
    add("bmp 32 bit with masks", "bmp", size, "RGBA8", bmp(version4, b"", abgr), flat(rows, 4))

    fields = [[(pixel[0] >> 3, pixel[1] >> 2, pixel[2] >> 3) for pixel in row] for row in rows]
    packed = [b"".join(struct.pack("<H", r << 11 | g << 5 | b) for r, g, b in row) for row in fields]
    expected = [value for row in fields for r, g, b in row for value in (r * 255 / 31, g * 255 / 63, b * 255 / 31)]
    add("bmp 16 bit 565", "bmp", size, "RGB8",
        bmp(bmp_header(WIDTH, HEIGHT, 16, 3), struct.pack("<III", 0xF800, 0x07E0, 0x001F), packed),
        [int(value + 0.5) for value in expected], tolerance=1)

    for depth in 1, 4, 8:
        colors = [((index * 71 + 13) % 256, (index * 29 + 200) % 256, (index * 111 + 5) % 256) for index in range(2 ** depth)]
        indices = [[(x * 3 + y * 5) % 2 ** depth for x in range(WIDTH)] for y in range(HEIGHT)]
        palette = b"".join(bytes((b, g, r, 0)) for r, g, b in colors)
        add(f"bmp palette {depth} bit", "bmp", size, "RGB8",
            bmp(bmp_header(WIDTH, HEIGHT, depth), palette, [pack_bits(row, depth) for row in indices]),
            [value for row in indices for index in row for value in colors[index]])


def jpeg_samples():
    size = (19, 13)
    source = Image.new("RGB", size)
    source.putdata([(x * 13, 240 - y * 18, 40 + x * 4 + y * 9) for y in range(size[1]) for x in range(size[0])])
    for name, mode, pixel_format, options in (
        ("jpeg color", "RGB", "RGB8", dict(subsampling=0)),
        ("jpeg color with restarts", "RGB", "RGB8", dict(subsampling=0, restart_marker_blocks=2)),
        ("jpeg color with halved chroma", "RGB", "RGB8", dict(subsampling=2)),
        ("jpeg color progressive", "RGB", "RGB8", dict(subsampling=0, progressive=True)),
        ("jpeg gray", "L", "GRAY8", {}),
        ("jpeg gray progressive", "L", "GRAY8", dict(progressive=True)),
    ):
        stream = io.BytesIO()
        original = source.convert(mode)
        original.save(stream, "JPEG", quality=95, **options)
        decoded = Image.open(stream).tobytes()
        loss = max(abs(a - b) for a, b in zip(decoded, original.tobytes()))
        if loss > 12:
            sys.exit(f"FAIL Pillow lost {loss} steps in {name}")
        add(name, "jpg", size, pixel_format, stream.getvalue(), decoded, tolerance=2)


def qoi_samples():
    body = bytes.fromhex("fe0a141e 76 aa5a c2 09 ff01020380 40")
    pixels = [(10, 20, 30, 255), (11, 19, 30, 255), *[(18, 29, 42, 255)] * 4, (10, 20, 30, 255), (1, 2, 3, 128),
              (255, 0, 1, 128)]
    end = bytes(7) + b"\x01"
    add("qoi rgba", "qoi", (3, 3), "RGBA8", b"qoif" + struct.pack(">IIBB", 3, 3, 4, 0) + body + end,
        [value for pixel in pixels for value in pixel])
    body = bytes.fromhex("fe0a141e 76 aa5a c1 09")
    add("qoi rgb", "qoi", (3, 2), "RGB8", b"qoif" + struct.pack(">IIBB", 3, 2, 3, 0) + body + end,
        [10, 20, 30, 11, 19, 30, 18, 29, 42, 18, 29, 42, 18, 29, 42, 10, 20, 30])


def pnm_samples():
    add("pnm gray text", "pgm", (3, 2), "GRAY8", b"P2 # note\n3 2\n255\n0 50 100\n150 200 7 ", [0, 50, 100, 150, 200, 7])
    add("pnm color text", "ppm", (2, 1), "RGB8", b"P3\n2 1\n15\n0 15 3\n1 2 4 ", [0, 255, 51, 17, 34, 68])
    add("pnm gray", "pgm", (3, 2), "GRAY8", b"P5\n3 2\n255\n" + bytes([0, 50, 100, 150, 200, 7]), [0, 50, 100, 150, 200, 7])
    add("pnm color", "ppm", (2, 2), "RGB8", b"P6\n2 2\n255\n" + bytes(range(10, 130, 10)), range(10, 130, 10))
    add("pnm gray 16 bit", "pgm", (2, 1), "GRAY8", b"P5 2 1 65535\n\x80\x80\xff\xff", [128, 255], pillow=False)


GIF_COLORS = {"A": (250, 10, 20, 255), "B": (30, 240, 40, 255), "C": (50, 60, 230, 255), "D": (200, 190, 5, 255),
              ".": (0, 0, 0, 0)}


def gif_blocks(indices):
    CLEAR, END = 4, 5
    codes = []
    for at in range(0, len(indices), 2):
        codes += [CLEAR, *indices[at:at + 2]]
    bits = "".join(format(code, "03b") for code in reversed([*codes, CLEAR, END]))
    packed = int(bits, 2).to_bytes((len(bits) + 7) // 8, "little")
    pieces = [packed[at:at + 5] for at in range(0, len(packed), 5)]
    return b"\x02" + b"".join(bytes([len(piece)]) + piece for piece in pieces) + b"\0"


def gif_frame(left, top, rows, delay=0, disposal=0, clear=None, palette=None, interlaced=False):
    order = list(range(len(rows)))
    if interlaced:
        order = [*order[0::8], *order[4::8], *order[2::4], *order[1::2]]
    letters = "".join(rows[row] for row in order)
    names = palette or "ABCD"
    control = b"\x21\xf9\x04" + struct.pack("<BHBB", disposal << 2 | (clear is not None), delay,
                                              names.index(clear) if clear else 0, 0)
    flags = (0x81 if palette else 0) | (0x40 if interlaced else 0)
    local = bytes(value for name in palette or "" for value in GIF_COLORS[name][:3])
    return (control + struct.pack("<BHHHHB", 0x2C, left, top, len(rows[0]), len(rows), flags) + local
            + gif_blocks([names.index(letter) for letter in letters]))


def gif(size, frames, background=0):
    palette = bytes(value for name in "ABCD" for value in GIF_COLORS[name][:3])
    loop = b"\x21\xff\x0bNETSCAPE2.0\x03\x01\x00\x00\x00"
    note = b"\x21\xfe\x04note\x00"
    return b"GIF89a" + struct.pack("<HHBBB", *size, 0x81, background, 0) + palette + loop + note + b"".join(frames) + b";"


def gif_samples():
    def sample(name, size, frames, screens, delays, background=0, pillow=True):
        pixels = [value for screen in screens for row in screen for letter in row for value in GIF_COLORS[letter]]
        add(name, "gif", size, "RGBA8", gif(size, frames, background), pixels, pillow=pillow, frames=len(screens),
            delays=delays)

    first = ["ABCD", "BBCC", "DCBA"]
    sample("gif kept frames", (4, 3), [
        gif_frame(0, 0, first, delay=5, disposal=1),
        gif_frame(1, 1, ["AD", "DA"], delay=120, disposal=1, clear="D"),
        gif_frame(3, 0, ["B", "B", "C"], delay=0),
    ], [first, ["ABCD", "BACC", "DCAA"], ["ABCB", "BACB", "DCAC"]], [0.05, 1.2, 0])
    sample("gif cleared frames", (4, 3), [
        gif_frame(0, 0, first, delay=10, disposal=1),
        gif_frame(1, 1, ["AD", "DA"], delay=20, disposal=2),
        gif_frame(0, 2, ["BB"], delay=30, disposal=1),
    ], [first, ["ABCD", "BADC", "DDAA"], ["ABCD", "B..C", "BB.A"]], [0.1, 0.2, 0.3], pillow=False)
    sample("gif restored frames", (4, 3), [
        gif_frame(0, 0, first, delay=10, disposal=1),
        gif_frame(1, 1, ["AD", "DA"], delay=20, disposal=3),
        gif_frame(0, 2, ["BB"], delay=30, disposal=1),
    ], [first, ["ABCD", "BADC", "DDAA"], ["ABCD", "BBCC", "BBBA"]], [0.1, 0.2, 0.3])
    sample("gif partial first frame", (4, 3), [
        gif_frame(1, 1, ["AD", "DA"], delay=7, clear="A"),
        gif_frame(2, 2, ["CC"], delay=8),
    ], [["....", "..D.", ".D.."], ["....", "..D.", ".DCC"]], [0.07, 0.08], pillow=False)
    sample("gif frame past the edge", (4, 3), [
        gif_frame(0, 0, first, delay=1), gif_frame(3, 2, ["CD", "BB"], delay=2),
    ], [first, ["ABCD", "BBCC", "DCBC"]], [0.01, 0.02], pillow=False)
    sample("gif background color", (4, 3), [gif_frame(1, 1, ["AD", "DA"])], [["....", ".AD.", ".DA."]], [0],
           background=2, pillow=False)
    rows = ["ABC", "BCD", "CDA", "DAB", "AAB", "BBC", "CCD", "DDA", "ACA", "BDB", "CAC"]
    sample("gif interlaced", (3, 11), [gif_frame(0, 0, rows, palette="DCBA", interlaced=True)], [rows], [0])

    noise = Image.new("P", (48, 40))
    noise.putpalette([value for index in range(16) for value in (index * 16, 255 - index * 9, index * index)])
    seed, indices = 1, []
    for _ in range(48 * 40):
        seed = (seed * 1103515245 + 12345) % 2 ** 31
        indices.append(seed >> 20 & 15)
    noise.putdata(indices)
    stream = io.BytesIO()
    noise.save(stream, "GIF")
    add("gif noise", "gif", noise.size, "RGBA8", stream.getvalue(),
        [value for index in indices for value in (index * 16, 255 - index * 9, index * index, 255)], delays=(0,))


def packets(values, most):
    at = 0
    while at < len(values):
        end = at + 1
        while end < len(values) and values[end] == values[at] and end - at < most:
            end += 1
        if end - at > 1:
            yield True, values[at:end]
            at = end
            continue
        while end < len(values) and end - at < most and (end + 1 == len(values) or values[end] != values[end + 1]):
            end += 1
        yield False, values[at:end]
        at = end


def runs_picture():
    rows = picture()
    return [[rows[y][0 if x < 4 else x if x < 7 else 7] for x in range(WIDTH)] for y in (0, 0, 2, 3, 4)]


def tga(kind, bits, rows, descriptor=0, palette=b"", first=0, entry_bits=0, note=b""):
    height, width = len(rows), len(rows[0])
    entries = len(palette) * 8 // entry_bits if entry_bits else 0
    header = struct.pack("<BBBHHBHHHHBB", len(note), 1 if palette else 0, kind, first, entries, entry_bits, 0, 0, width,
                         height, bits, descriptor)
    if not descriptor & 0x20:
        rows = rows[::-1]
    if descriptor & 0x10:
        rows = [row[::-1] for row in rows]
    values = [value for row in rows for value in row]
    if kind & 8:
        body = b"".join(bytes([127 + len(group)]) + group[0] if run else bytes([len(group) - 1]) + b"".join(group)
                        for run, group in packets(values, 128))
    else:
        body = b"".join(values)
    return header + note + palette + body


def tga_samples():
    size = (WIDTH, HEIGHT)
    BOTTOM, TOP, RIGHT = 0, 0x20, 0x10
    for look, rows, kind in ("", picture(), 0), (" with runs", runs_picture(), 8):
        gray = [[bytes(pixel[:1]) for pixel in row] for row in rows]
        gray_alpha = [[bytes((pixel[0], pixel[3])) for pixel in row] for row in rows]
        bgr = [[bytes(pixel[2::-1]) for pixel in row] for row in rows]
        bgra = [[bytes((*pixel[2::-1], pixel[3])) for pixel in row] for row in rows]
        fields = [[tuple(value >> 3 for value in pixel[:3]) for pixel in row] for row in rows]
        packed = [[struct.pack("<H", r << 10 | g << 5 | b) for r, g, b in row] for row in fields]
        scaled = [value * 255 // 31 for row in fields for pixel in row for value in pixel]
        flat_gray = [pixel[0] for row in rows for pixel in row]
        add(f"tga gray{look}", "tga", size, "GRAY8", tga(3 | kind, 8, gray, BOTTOM, note=b"a note"), flat_gray)
        add(f"tga gray{look} from the top", "tga", size, "GRAY8", tga(3 | kind, 8, gray, TOP), flat_gray)
        add(f"tga gray alpha{look}", "tga", size, "GRAY_ALPHA8", tga(3 | kind, 16, gray_alpha, TOP | 8),
            [value for row in rows for pixel in row for value in (pixel[0], pixel[3])])
        add(f"tga rgb{look}", "tga", size, "RGB8", tga(2 | kind, 24, bgr, BOTTOM), flat(rows, 3))
        add(f"tga rgb{look} from the top", "tga", size, "RGB8", tga(2 | kind, 24, bgr, TOP), flat(rows, 3))
        add(f"tga rgb{look} from the right", "tga", size, "RGB8", tga(2 | kind, 24, bgr, TOP | RIGHT), flat(rows, 3),
            pillow=False)
        add(f"tga rgba{look}", "tga", size, "RGBA8", tga(2 | kind, 32, bgra, BOTTOM | 8), flat(rows, 4))
        add(f"tga rgba{look} from the bottom right", "tga", size, "RGBA8", tga(2 | kind, 32, bgra, RIGHT | 8), flat(rows, 4),
            pillow=False)
        add(f"tga 16 bit{look}", "tga", size, "RGB8", tga(2 | kind, 16, packed, BOTTOM), scaled, pillow=False)

        colors = sorted({pixel for row in rows for pixel in row})
        for suffix, first, index_size in ("", 0, 1), (" that starts at 3", 3, 1), (" and wide indices", 0, 2):
            indices = [[(colors.index(pixel) + first).to_bytes(index_size, "little") for pixel in row] for row in rows]
            palette = b"".join(bytes(color[2::-1]) for color in colors)
            add(f"tga palette{look}{suffix}", "tga", size, "RGB8",
                tga(1 | kind, index_size * 8, indices, TOP, palette, first, 24), flat(rows, 3), pillow=not suffix)
        indices = [[bytes([colors.index(pixel)]) for pixel in row] for row in rows]
        palette = b"".join(bytes((*color[2::-1], color[3])) for color in colors)
        add(f"tga palette with alpha{look}", "tga", size, "RGBA8", tga(1 | kind, 8, indices, TOP, palette, 0, 32),
            flat(rows, 4), pillow=False)


def psd(channels, depth, size, compressed=False):
    width, height = size
    header = b"8BPS" + struct.pack(">H6xHIIHH", 1, len(channels), height, width, depth, 3)
    resource = b"8BIM" + struct.pack(">HHI", 1057, 0, 4) + b"info"
    layers = bytes(8)
    sections = b"".join(struct.pack(">I", len(part)) + part for part in (b"", resource, layers))
    lines = []
    for plane in channels:
        for y in range(height):
            row = plane[y * width:(y + 1) * width]
            lines.append(b"".join(struct.pack(">H", value * 256 + 201) for value in row) if depth == 16 else bytes(row))
    if not compressed:
        return header + sections + b"\0\0" + b"".join(lines)
    coded = [b"".join(bytes([257 - len(group)]) + group[:1] if run else bytes([len(group) - 1]) + group
                      for run, group in packets(line, 128)) for line in lines]
    return header + sections + b"\0\1" + b"".join(struct.pack(">H", len(line)) for line in coded) + b"".join(coded)


def psd_samples():
    size = (WIDTH, HEIGHT)
    for look, rows in ("", picture()), (" with runs", runs_picture()):
        packed = look != ""
        planes = [[pixel[channel] for row in rows for pixel in row] for channel in range(4)]
        opaque = [value for row in rows for pixel in row for value in (*pixel[:3], 255)]
        add(f"psd rgb{look}", "psd", size, "RGBA8", psd(planes[:3], 8, size, packed), opaque)
        add(f"psd rgb 16 bit{look}", "psd", size, "RGBA8", psd(planes[:3], 16, size, packed), opaque, pillow=False)
        on_white = [[round((color * alpha + 255 * (255 - alpha)) / 255) for color, alpha in zip(plane, planes[3])]
                    for plane in planes[:3]]
        expected = []
        for *color, alpha in zip(*on_white, planes[3]):
            restored = [min(max(round(255 + (value - 255) * 255 / alpha), 0), 255) if alpha else value for value in color]
            expected += [*restored, alpha]
        add(f"psd rgba{look} and a mask", "psd", size, "RGBA8", psd([*on_white, planes[3], planes[1]], 8, size, packed),
            expected, tolerance=1, pillow=False)


def hdr(rows, *encoders):
    header = b"#?RADIANCE\n# note\nEXPOSURE=2\nFORMAT=32-bit_rle_rgbe\n\n"
    body = b"".join(encode(row) for row, encode in zip(rows, itertools.cycle(encoders)))
    return header + f"-Y {len(rows)} +X {len(rows[0])}\n".encode() + body


def hdr_flat(row):
    return b"".join(row)


def hdr_runs(row):
    planes = [bytes(pixel[channel] for pixel in row) for channel in range(4)]
    return struct.pack(">HH", 0x0202, len(row)) + b"".join(
        bytes([128 + len(group)]) + group[:1] if run else bytes([len(group)]) + group
        for plane in planes for run, group in packets(plane, 127))


def hdr_samples():
    small = [[bytes((128, 64, 32, 129)), bytes((200, 0, 1, 140)), bytes((9, 9, 9, 0))],
             [bytes((255, 254, 253, 100)), bytes((128, 128, 128, 137)), bytes((1, 2, 3, 136))]]
    wide = [[bytes((255 - x * 9 if x > 3 else 200, y * 50, x * x, 126 + y * 3)) for x in range(WIDTH)] for y in range(HEIGHT)]
    for name, rows, *encoders in (("small", small, hdr_flat), ("flat", wide, hdr_flat), ("with runs", wide, hdr_runs),
                                  ("with runs in some rows", wide, hdr_flat, hdr_runs, hdr_runs)):
        values = [value * 2.0 ** (pixel[3] - 136) if pixel[3] else 0.0 for row in rows for pixel in row for value in pixel[:3]]
        add(f"hdr {name}", "hdr", (len(rows[0]), len(rows)), "RGB32F", hdr(rows, *encoders),
            struct.pack(f"<{len(values)}f", *values), pillow=False)


def pic(rows, channel_packets):
    size = struct.pack(">HH", len(rows[0]), len(rows))
    header = bytes.fromhex("5380f634") + struct.pack(">f", 3.5) + b"note".ljust(80, b"\0") + b"PICT" + size
    header += struct.pack(">fHH", 1, 3, 0)
    for index, (compression, channels) in enumerate(channel_packets):
        header += bytes((index + 1 < len(channel_packets), 8, compression, channels))
    body = b""
    for row in rows:
        for compression, channels in channel_packets:
            values = [bytes(value for at, value in enumerate(pixel) if channels & 0x80 >> at) for pixel in row]
            if compression == 0:
                body += b"".join(values)
            for run, group in packets(values, 128) if compression else ():
                if compression == 1:
                    body += b"".join(b"\1" + value for value in group) if not run else bytes([len(group)]) + group[0]
                elif not run:
                    body += bytes([len(group) - 1]) + b"".join(group)
                elif len(group) > 3:
                    body += b"\x80" + struct.pack(">H", len(group)) + group[0]
                else:
                    body += bytes([127 + len(group)]) + group[0]
    return header + body


def pic_samples():
    size = (WIDTH, HEIGHT)
    rows = runs_picture()
    add("pic rgb", "pic", size, "RGB8", pic(rows, [(0, 0xE0)]), flat(rows, 3), pillow=False)
    add("pic rgb with runs", "pic", size, "RGB8", pic(rows, [(1, 0xE0)]), flat(rows, 3), pillow=False)
    add("pic rgb with mixed runs", "pic", size, "RGB8", pic(rows, [(2, 0xE0)]), flat(rows, 3), pillow=False)
    add("pic rgba in packets", "pic", size, "RGBA8", pic(rows, [(2, 0xC0), (0, 0x20), (1, 0x10)]), flat(rows, 4),
        pillow=False)
    add("pic red and blue", "pic", size, "RGB8", pic(rows, [(0, 0xA0)]),
        [value for row in rows for pixel in row for value in (pixel[0], 255, pixel[2])], pillow=False)


def dds(size, layout, levels, body, caps2=0):
    flags, code, bits, *masks = layout
    header = struct.pack("<7I", 124, 0x21007, size[1], size[0], len(body[0]), 0, levels) + bytes(44)
    header += struct.pack("<II4s5I", 32, flags, code, bits, *masks) + struct.pack("<5I", 0x1000, caps2, 0, 0, 0)
    return b"DDS " + header + b"".join(body)


def dds_samples():
    COLOR, ALPHA, CODE = 0x40, 0x1, 0x4
    sizes = [(6, 4), (3, 2), (1, 1)]
    pictures = [[pixel for row in picture(*size) for pixel in row] for size in sizes]

    def color(name, pixel_format, layout, store, keep, levels=1, pillow=False):
        stored = [b"".join(store(*pixel) for pixel in pixels) for pixels in pictures[:levels]]
        kept = b"".join(keep(*pixel) for pixels in pictures[:levels] for pixel in pixels)
        add(f"dds {name}", "dds", sizes[0], pixel_format, dds(sizes[0], layout, levels, stored), kept, pillow=pillow,
            levels=levels)

    def fields(*parts):
        value = 0
        for part, bits in parts:
            value = value << bits | part >> 8 - bits
        return struct.pack("<H", value)

    color("565", "R5G6B5", (COLOR, b"", 16, 0xF800, 0x7E0, 0x1F, 0),
          lambda r, g, b, a: fields((r, 5), (g, 6), (b, 5)), lambda r, g, b, a: fields((r, 5), (g, 6), (b, 5)), levels=3)
    color("1555", "R5G5B5A1", (COLOR | ALPHA, b"", 16, 0x7C00, 0x3E0, 0x1F, 0x8000),
          lambda r, g, b, a: fields((a, 1), (r, 5), (g, 5), (b, 5)),
          lambda r, g, b, a: fields((r, 5), (g, 5), (b, 5), (a, 1)), levels=3)
    color("555", "R5G5B5A1", (COLOR, b"", 16, 0x7C00, 0x3E0, 0x1F, 0),
          lambda r, g, b, a: fields((0, 1), (r, 5), (g, 5), (b, 5)),
          lambda r, g, b, a: fields((r, 5), (g, 5), (b, 5), (255, 1)))
    color("4444", "R4G4B4A4", (COLOR | ALPHA, b"", 16, 0xF00, 0xF0, 0xF, 0xF000),
          lambda r, g, b, a: fields((a, 4), (r, 4), (g, 4), (b, 4)),
          lambda r, g, b, a: fields((r, 4), (g, 4), (b, 4), (a, 4)))
    red_first, blue_first = (0xFF, 0xFF00, 0xFF0000), (0xFF0000, 0xFF00, 0xFF)
    color("bgr", "RGB8", (COLOR, b"", 24, *blue_first, 0), lambda r, g, b, a: bytes((b, g, r)),
          lambda r, g, b, a: bytes((r, g, b)), pillow=True)
    color("rgb", "RGB8", (COLOR, b"", 24, *red_first, 0), lambda r, g, b, a: bytes((r, g, b)),
          lambda r, g, b, a: bytes((r, g, b)), pillow=True)
    color("bgra", "RGBA8", (COLOR | ALPHA, b"", 32, *blue_first, 0xFF000000), lambda r, g, b, a: bytes((b, g, r, a)),
          lambda r, g, b, a: bytes((r, g, b, a)), levels=3)
    color("bgra without levels", "RGBA8", (COLOR | ALPHA, b"", 32, *blue_first, 0xFF000000),
          lambda r, g, b, a: bytes((b, g, r, a)), lambda r, g, b, a: bytes((r, g, b, a)), pillow=True)
    color("rgba", "RGBA8", (COLOR | ALPHA, b"", 32, *red_first, 0xFF000000), lambda r, g, b, a: bytes((r, g, b, a)),
          lambda r, g, b, a: bytes((r, g, b, a)), pillow=True)
    color("bgrx", "RGBA8", (COLOR, b"", 32, *blue_first, 0), lambda r, g, b, a: bytes((b, g, r, 9)),
          lambda r, g, b, a: bytes((r, g, b, 255)))

    for name, flags, code, block, pixel_format in (
        ("dxt1", CODE, b"DXT1", 8, "DXT1_RGB"), ("dxt1 with alpha", CODE | ALPHA, b"DXT1", 8, "DXT1_RGBA"),
        ("dxt3", CODE, b"DXT3", 16, "DXT3_RGBA"), ("dxt5", CODE, b"DXT5", 16, "DXT5_RGBA"),
    ):
        blocks = [bytes((index * 37 + block + seed) % 256 for index in range(count * block))
                  for seed, count in enumerate((2, 1, 1, 1))]
        for levels in 1, 4:
            add(f"dds {name} with {levels} levels", "dds", (8, 4), pixel_format,
                dds((8, 4), (flags, code, 0, 0, 0, 0, 0), levels, blocks[:levels]), b"".join(blocks[:levels]),
                pillow=False, levels=levels)


def write_jai(path):
    lines = ["IMAGE_SAMPLES :: Image_Sample.["]
    for name, file_type, width, height, pixel_format, data, pixels, tolerance, levels, frames, delays in SAMPLES:
        lines.append(f'    .{{"{name}", "{file_type}", {width}, {height}, .{pixel_format}, {tolerance}, {levels}, {frames}, '
                     f'.[{", ".join(map(str, delays))}],\n        "{data.hex()}",\n        "{pixels.hex()}"}},')
    path.write_text("\n".join(lines) + "\n];\n", newline="\n")


png_samples()
bmp_samples()
jpeg_samples()
qoi_samples()
pnm_samples()
gif_samples()
tga_samples()
psd_samples()
hdr_samples()
pic_samples()
dds_samples()
write_jai(Path(__file__).with_name("samples.jai"))
print(f"PASS {len(SAMPLES)} samples, {sum(len(sample[5]) for sample in SAMPLES)} bytes")
