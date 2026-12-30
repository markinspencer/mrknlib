from fractions import Fraction

EDGE = 4
BRIGHTNESS = [(2, 8), (5, 17), (9, 29), (13, 42), (18, 60), (24, 80), (33, 106), (47, 183)]
DISTANCES = [3, 6, 11, 16, 23, 32, 41, 64]
ALPHA_STEPS = [
    (3, 6, 9, 15), (3, 7, 10, 13), (2, 5, 8, 13), (2, 4, 6, 13), (3, 6, 8, 12), (3, 7, 9, 11), (4, 7, 8, 11), (3, 5, 8, 11),
    (2, 6, 8, 10), (2, 5, 8, 10), (2, 4, 8, 10), (2, 5, 7, 10), (3, 4, 7, 10), (1, 2, 3, 10), (4, 6, 8, 9), (3, 5, 7, 9),
]
ETC_FIELDS = {
    "separate": ["63-60 55-52 47-44", "59-56 51-48 43-40"],
    "difference": ["63-59 55-51 47-43", "58-56 50-48 42-40"],
    "T": ["60-59,57-56 55-52 51-48", "47-44 43-40 39-36"],
    "H": ["62-59 58-56,52 51,49-47", "46-43 42-39 38-35"],
    "planar": ["62-57 56,54-49 48,44-43,41-39", "38-34,32 31-25 24-19", "18-13 12-6 5-0"],
}


def nearest(value):
    return int(value + Fraction(1, 2))


def limited(value):
    return max(0, min(255, value))


def blend(first, second, share, highest):
    return nearest((first * (1 - share) + second * share) * 255 / highest)


def dxt_colors(block, always_four):
    ends = [int.from_bytes(block[at:at + 2], "little") for at in (0, 2)]
    fields = [[(end >> 11, 31), (end >> 5 & 63, 63), (end & 31, 31)] for end in ends]
    has_four = always_four or ends[0] > ends[1]
    shares = [Fraction(share) for share in ((0, 1, "1/3", "2/3") if has_four else (0, 1, "1/2"))]
    palette = [tuple(blend(a, b, share, highest) for (a, highest), (b, _) in zip(*fields)) + (255,) for share in shares]
    palette += [(0, 0, 0, 0)] * (4 - len(palette))
    indices = int.from_bytes(block[4:], "little")
    return [palette[indices >> 2 * at & 3] for at in range(16)], "four" if has_four else "three"


def dxt5_alphas(block):
    first, second = block[:2]
    steps = 7 if first > second else 5
    palette = [first, second] + [blend(first, second, Fraction(at, steps), 255) for at in range(1, steps)]
    palette += [0, 255][:8 - len(palette)]
    indices = int.from_bytes(block[2:], "little")
    return [palette[indices >> 3 * at & 7] for at in range(16)]


def etc_bits(text, positions):
    value, count = 0, 0
    for part in positions.split(","):
        highest, _, lowest = part.partition("-")
        chosen = text[63 - int(highest):64 - int(lowest or highest)]
        value, count = value << len(chosen) | int(chosen, 2), count + len(chosen)
    return value, count


def etc_color(text, positions):
    channels = []
    for part in positions.split():
        value, count = etc_bits(text, part)
        channels.append(int((format(value, f"0{count}b") * 3)[:8], 2))
    return channels


def etc_mode(text):
    if text[63 - 33] == "0":
        return "separate"
    for mode, base, change in (("T", "63-59", "58-56"), ("H", "55-51", "50-48"), ("planar", "47-43", "42-40")):
        if not 0 <= etc_bits(text, base)[0] + signed(etc_bits(text, change)[0]) <= 31:
            return mode
    return "difference"


def signed(value):
    return value - 8 if value > 3 else value


def etc_colors(block):
    text = format(int.from_bytes(block, "big"), "064b")
    mode = etc_mode(text)
    pixels = {}
    for at in range(16):
        x, y = at // EDGE, at % EDGE
        index = int(text[63 - 16 - at]) * 2 + int(text[63 - at])
        pixels[x, y] = etc_pixel(text, mode, x, y, index)
    return [tuple(limited(value) for value in pixels[x, y]) + (255,) for y in range(EDGE) for x in range(EDGE)], mode


def etc_pixel(text, mode, x, y, index):
    if mode == "planar":
        origin, right, below = (etc_color(text, field) for field in ETC_FIELDS[mode])
        return [(x * (b - a) + y * (c - a) + 4 * a + 2) // 4 for a, b, c in zip(origin, right, below)]
    if mode in "TH":
        first, second = (etc_color(text, field) for field in ETC_FIELDS[mode])
        choice = etc_bits(text, "35-34,32" if mode == "T" else "34,32")[0]
        if mode == "H":
            choice = choice * 2 + (first >= second)
        distance = DISTANCES[choice]
        color, change = (((first, 0), (second, 1), (second, 0), (second, -1)) if mode == "T" else
                         ((first, 1), (first, -1), (second, 1), (second, -1)))[index]
        return [value + change * distance for value in color]
    is_second = (y if text[63 - 32] == "1" else x) >= 2
    if mode == "separate":
        color = etc_color(text, ETC_FIELDS[mode][is_second])
    else:
        base, change = ([etc_bits(text, part)[0] for part in field.split()] for field in ETC_FIELDS[mode])
        fives = [value + signed(step) * is_second for value, step in zip(base, change)]
        color = [value << 3 | value >> 2 for value in fives]
    small, large = BRIGHTNESS[etc_bits(text, "36-34" if is_second else "39-37")[0]]
    return [value + (small, large, -small, -large)[index] for value in color]


def eac_alphas(block):
    base, multiplier, table = block[0], block[1] >> 4, ALPHA_STEPS[block[1] & 15]
    changes = [-step for step in table] + [step - 1 for step in table]
    indices = format(int.from_bytes(block[2:], "big"), "048b")
    columns = [limited(base + changes[int(indices[3 * at:3 * at + 3], 2)] * multiplier) for at in range(16)]
    return [columns[x * EDGE + y] for y in range(EDGE) for x in range(EDGE)]


def unpack_block(pixel_format, block):
    if pixel_format.startswith("DXT"):
        colors, mode = dxt_colors(block[-8:], always_four=len(block) == 16)
        if pixel_format == "DXT1_RGBA":
            return colors, mode
        alphas = [255] * 16
        if pixel_format == "DXT3_RGBA":
            alphas = [nibble * 17 for byte in block[:8] for nibble in (byte & 15, byte >> 4)]
        if pixel_format == "DXT5_RGBA":
            alphas = dxt5_alphas(block[:8])
            mode += " with eight alphas" if block[0] > block[1] else " with six alphas"
    else:
        colors, mode = etc_colors(block[-8:])
        alphas = eac_alphas(block[:8]) if len(block) == 16 else [255] * 16
    return [(*color[:3], alpha) for color, alpha in zip(colors, alphas)], mode


def unpack(pixel_format, block_bytes, width, height, blocks):
    columns = (width + EDGE - 1) // EDGE
    unpacked = [unpack_block(pixel_format, blocks[at:at + block_bytes])[0] for at in range(0, len(blocks), block_bytes)]
    return bytes(value for y in range(height) for x in range(width)
                 for value in unpacked[y // EDGE * columns + x // EDGE][y % EDGE * EDGE + x % EDGE])
