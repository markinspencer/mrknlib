import random
import struct
import sys
from pathlib import Path

import decoder
import raylib_files

FORMATS = [
    "UNCOMPRESSED_GRAYSCALE", "UNCOMPRESSED_GRAY_ALPHA", "UNCOMPRESSED_R5G6B5", "UNCOMPRESSED_R8G8B8",
    "UNCOMPRESSED_R5G5B5A1", "UNCOMPRESSED_R4G4B4A4", "UNCOMPRESSED_R8G8B8A8", "UNCOMPRESSED_R32", "UNCOMPRESSED_R32G32B32",
    "UNCOMPRESSED_R32G32B32A32", "UNCOMPRESSED_R16", "UNCOMPRESSED_R16G16B16", "UNCOMPRESSED_R16G16B16A16",
    "COMPRESSED_DXT1_RGB", "COMPRESSED_DXT1_RGBA", "COMPRESSED_DXT3_RGBA", "COMPRESSED_DXT5_RGBA", "COMPRESSED_ETC1_RGB",
    "COMPRESSED_ETC2_RGB", "COMPRESSED_ETC2_EAC_RGBA", "COMPRESSED_PVRT_RGB", "COMPRESSED_PVRT_RGBA",
    "COMPRESSED_ASTC_4x4_RGBA", "COMPRESSED_ASTC_8x8_RGBA",
]
PIXEL_BYTES = dict(zip(FORMATS, (1, 2, 2, 3, 2, 2, 4, 4, 12, 16, 2, 6, 8)))
BLOCKS = dict(zip(FORMATS[13:], ((4, 8), (4, 8), (4, 16), (4, 16), (4, 8), (4, 8), (4, 16), (4, 8), (4, 8), (4, 16), (8, 16))))
UNPACKED = ["DXT1_RGB", "DXT1_RGBA", "DXT3_RGBA", "DXT5_RGBA", "ETC1_RGB", "ETC2_RGB", "ETC2_EAC_RGBA"]
LOST_IN_RAYLIB = 4
BYTE, FLOAT, HALF = 0x1401, 0x1406, 0x140B
KTX_CODES = {
    "UNCOMPRESSED_GRAYSCALE": (BYTE, 1, 0x1903, 0x8229), "UNCOMPRESSED_GRAY_ALPHA": (BYTE, 1, 0x8227, 0x822B),
    "UNCOMPRESSED_R5G6B5": (0x8363, 2, 0x1907, 0x8D62), "UNCOMPRESSED_R8G8B8": (BYTE, 1, 0x1907, 0x8051),
    "UNCOMPRESSED_R5G5B5A1": (0x8034, 2, 0x1908, 0x8057), "UNCOMPRESSED_R4G4B4A4": (0x8033, 2, 0x1908, 0x8056),
    "UNCOMPRESSED_R8G8B8A8": (BYTE, 1, 0x1908, 0x8058), "UNCOMPRESSED_R32": (FLOAT, 4, 0x1903, 0x822E),
    "UNCOMPRESSED_R32G32B32": (FLOAT, 4, 0x1907, 0x8815), "UNCOMPRESSED_R32G32B32A32": (FLOAT, 4, 0x1908, 0x8814),
    "UNCOMPRESSED_R16": (HALF, 2, 0x1903, 0x822D), "UNCOMPRESSED_R16G16B16": (HALF, 2, 0x1907, 0x881B),
    "UNCOMPRESSED_R16G16B16A16": (HALF, 2, 0x1908, 0x881A), "COMPRESSED_DXT1_RGB": (0, 1, 0x1907, 0x83F0),
    "COMPRESSED_DXT1_RGBA": (0, 1, 0x1908, 0x83F1), "COMPRESSED_DXT3_RGBA": (0, 1, 0x1908, 0x83F2),
    "COMPRESSED_DXT5_RGBA": (0, 1, 0x1908, 0x83F3), "COMPRESSED_ETC1_RGB": (0, 1, 0x1907, 0x8D64),
    "COMPRESSED_ETC2_RGB": (0, 1, 0x1907, 0x9274), "COMPRESSED_ETC2_EAC_RGBA": (0, 1, 0x1908, 0x9278),
    "COMPRESSED_PVRT_RGB": (0, 1, 0x1907, 0x8C00), "COMPRESSED_PVRT_RGBA": (0, 1, 0x1908, 0x8C02),
    "COMPRESSED_ASTC_4x4_RGBA": (0, 1, 0x1908, 0x93B0), "COMPRESSED_ASTC_8x8_RGBA": (0, 1, 0x1908, 0x93B7),
}
SRGB_CODES = {
    "COMPRESSED_DXT1_RGB": 0x8C4C, "COMPRESSED_DXT1_RGBA": 0x8C4D, "COMPRESSED_DXT3_RGBA": 0x8C4E, "COMPRESSED_DXT5_RGBA": 0x8C4F,
    "COMPRESSED_ETC2_RGB": 0x9275, "COMPRESSED_ETC2_EAC_RGBA": 0x9279, "COMPRESSED_ASTC_4x4_RGBA": 0x93D0,
    "COMPRESSED_ASTC_8x8_RGBA": 0x93D7,
}
PVR_CODES = {
    "COMPRESSED_PVRT_RGB": 2, "COMPRESSED_PVRT_RGBA": 3, "COMPRESSED_ETC1_RGB": 6, "COMPRESSED_DXT1_RGBA": 7,
    "COMPRESSED_DXT3_RGBA": 9, "COMPRESSED_DXT5_RGBA": 11, "COMPRESSED_ETC2_RGB": 22, "COMPRESSED_ETC2_EAC_RGBA": 23,
    "COMPRESSED_ASTC_4x4_RGBA": 27, "COMPRESSED_ASTC_8x8_RGBA": 34,
    "UNCOMPRESSED_GRAYSCALE": (b"l\0\0\0", 8, 0, 0, 0), "UNCOMPRESSED_GRAY_ALPHA": (b"la\0\0", 8, 8, 0, 0),
    "UNCOMPRESSED_R5G6B5": (b"rgb\0", 5, 6, 5, 0), "UNCOMPRESSED_R8G8B8": (b"rgb\0", 8, 8, 8, 0),
    "UNCOMPRESSED_R5G5B5A1": (b"rgba", 5, 5, 5, 1), "UNCOMPRESSED_R4G4B4A4": (b"rgba", 4, 4, 4, 4),
    "UNCOMPRESSED_R8G8B8A8": (b"rgba", 8, 8, 8, 8),
}
NOISE = random.Random(142)
SAMPLES, COLORS = [], []


def level_sizes(width, height, levels):
    return [(max(width >> level, 1), max(height >> level, 1)) for level in range(levels)]


def row_layout(pixel_format, width, height):
    if pixel_format in PIXEL_BYTES:
        return width * PIXEL_BYTES[pixel_format], height
    edge, size = BLOCKS[pixel_format]
    least = 2 if "PVRT" in pixel_format else 1
    return max(-(-width // edge), least) * size, max(-(-height // edge), least)


def noise_levels(pixel_format, width, height, levels):
    layouts = [row_layout(pixel_format, *size) for size in level_sizes(width, height, levels)]
    return [NOISE.randbytes(row * rows) for row, rows in layouts]


def add(name, file_type, size, pixel_format, data, levels):
    SAMPLES.append((name, file_type, *size, pixel_format, data, b"".join(levels), len(levels)))


def ktx(pixel_format, size, levels, note=b"", padded=True, codes=None):
    kind, kind_size, channels, internal = codes or KTX_CODES[pixel_format]
    header = b"\xabKTX 11\xbb\r\n\x1a\n" + struct.pack(
        "<13I", 0x04030201, kind, kind_size, channels if kind else 0, internal, channels, *size, 0, 0, 1, len(levels), len(note))
    body = note
    for level, level_size in zip(levels, level_sizes(*size, len(levels))):
        row, rows = row_layout(pixel_format, *level_size)
        stored = b"".join(level[at * row:(at + 1) * row] + bytes(-row % 4 if padded else 0) for at in range(rows))
        body += bytes(-len(body) % 4) + struct.pack("<I", len(stored)) + stored
    return header + body


def ktx_samples():
    size = (7, 5)
    for pixel_format in FORMATS:
        levels = noise_levels(pixel_format, *size, 3)
        add(f"ktx {pixel_format}", "ktx", size, pixel_format, ktx(pixel_format, size, levels), levels)
    levels = noise_levels("UNCOMPRESSED_R8G8B8", *size, 2)
    add("ktx with rows side by side", "ktx", size, "UNCOMPRESSED_R8G8B8", ktx("UNCOMPRESSED_R8G8B8", size, levels, padded=False), levels)
    add("ktx with a note", "ktx", size, "UNCOMPRESSED_R8G8B8",
        ktx("UNCOMPRESSED_R8G8B8", size, levels, note=struct.pack("<I", 13) + b"KTXauthor\0me\0\0\0\0"), levels)
    for name, kind, channels in ("UNCOMPRESSED_GRAYSCALE", "luminance", 0x1909), ("UNCOMPRESSED_GRAY_ALPHA", "luminance alpha", 0x190A):
        levels = noise_levels(name, *size, 1)
        add(f"ktx {kind}", "ktx", size, name, ktx(name, size, levels, codes=(BYTE, 1, channels, channels)), levels)
    for pixel_format, code in SRGB_CODES.items():
        levels = noise_levels(pixel_format, *size, 1)
        add(f"ktx sRGB {pixel_format}", "ktx", size, pixel_format,
            ktx(pixel_format, size, levels, codes=(0, 1, KTX_CODES[pixel_format][2], code)), levels)
    for name, width, height, number, data, pixels in raylib_files.KTX:
        add(f"ktx {name} from raylib", "ktx", (width, height), FORMATS[number - 1], bytes.fromhex(data), [bytes.fromhex(pixels)[:-LOST_IN_RAYLIB] + bytes(LOST_IN_RAYLIB)])


def pkm_samples():
    size = (7, 5)
    for pixel_format, version, code in (("COMPRESSED_ETC1_RGB", b"10", 0), ("COMPRESSED_ETC2_RGB", b"20", 1),
                                        ("COMPRESSED_ETC2_EAC_RGBA", b"20", 3)):
        levels = noise_levels(pixel_format, *size, 1)
        add(f"pkm {pixel_format}", "pkm", size, pixel_format,
            b"PKM " + version + struct.pack(">5H", code, 8, 8, *size) + levels[0], levels)


def pvr(pixel_format, size, levels, note=b""):
    code = PVR_CODES[pixel_format]
    named = struct.pack("<Q", code) if isinstance(code, int) else struct.pack("<4s4B", *code)
    return b"PVR\3" + struct.pack("<I", 0) + named + struct.pack("<9I", 0, 0, size[1], size[0], 1, 1, 1, len(levels), len(note)) \
        + note + b"".join(levels)


def pvr_samples():
    size = (9, 6)
    for pixel_format in PVR_CODES:
        levels = noise_levels(pixel_format, *size, 3)
        add(f"pvr {pixel_format}", "pvr", size, pixel_format, pvr(pixel_format, size, levels), levels)
    levels = noise_levels("COMPRESSED_ETC1_RGB", *size, 1)
    note = b"PVR\3" + struct.pack("<II", 3, 3) + b"\0\0\0"
    add("pvr with a note", "pvr", size, "COMPRESSED_ETC1_RGB", pvr("COMPRESSED_ETC1_RGB", size, levels, note), levels)


def astc_samples():
    size = (10, 6)
    for pixel_format, edge in ("COMPRESSED_ASTC_4x4_RGBA", 4), ("COMPRESSED_ASTC_8x8_RGBA", 8):
        levels = noise_levels(pixel_format, *size, 1)
        sizes = b"".join(value.to_bytes(3, "little") for value in (*size, 1))
        add(f"astc {edge}x{edge}", "astc", size, pixel_format, bytes((0x13, 0xAB, 0xA1, 0x5C, edge, edge, 1)) + sizes + levels[0], levels)


def pep_samples():
    for name, width, height, data, pixels in raylib_files.PEP:
        add(f"pep {name}", "pep", (width, height), "UNCOMPRESSED_R8G8B8A8", bytes.fromhex(data), [bytes.fromhex(pixels)])


def wanted_modes(pixel_format):
    if pixel_format == "DXT5_RGBA":
        return [f"four with {count} alphas" for count in ("six", "eight")]
    if pixel_format.startswith("DXT"):
        return ["four", "three"] if "DXT1" in pixel_format else ["four"]
    return ["separate", "difference"] + ["T", "H", "planar"] * (pixel_format != "ETC1_RGB")


def blocks_of_every_mode(pixel_format, count):
    size = BLOCKS[f"COMPRESSED_{pixel_format}"][1]
    modes, blocks = wanted_modes(pixel_format), []
    while len(blocks) < count:
        block = NOISE.randbytes(size)
        if decoder.unpack_block(pixel_format, block)[1] == modes[len(blocks) % len(modes)]:
            blocks.append(block)
    return blocks


def with_rare_blocks(pixel_format, blocks):
    if pixel_format.startswith("DXT"):
        blocks[0] = blocks[0][:-8] + b"\x34\x12\x34\x12" + blocks[0][-4:]
    if pixel_format == "DXT5_RGBA":
        blocks[1] = b"\x55\x55" + blocks[1][2:]
    if pixel_format == "ETC2_EAC_RGBA":
        blocks[0] = b"\x55\x0d" + blocks[0][2:]
    if pixel_format.startswith("ETC2"):
        paired = wanted_modes(pixel_format).index("H")
        blocks[paired] = with_equal_pair(blocks[paired])
    return blocks


def with_equal_pair(block):
    text = format(int.from_bytes(block[-8:], "big"), "064b")
    first = "".join(text[63 - at] for at in (62, 61, 60, 59, 58, 57, 56, 52, 51, 49, 48, 47))
    return block[:-8] + int(text[:63 - 46] + first + text[63 - 34:], 2).to_bytes(8, "big")


def unpacked_samples():
    for pixel_format in UNPACKED:
        for size, count in ((32, 32), 1), ((13, 7), 4), ((2, 9), 2):
            sizes = level_sizes(*size, count)
            layouts = [row_layout(f"COMPRESSED_{pixel_format}", *level) for level in sizes]
            block_bytes = BLOCKS[f"COMPRESSED_{pixel_format}"][1]
            levels = [b"".join(with_rare_blocks(pixel_format, blocks_of_every_mode(pixel_format, row * rows // block_bytes)))
                      if row * rows > 4 * block_bytes else NOISE.randbytes(row * rows) for row, rows in layouts]
            colors = b"".join(decoder.unpack(pixel_format, block_bytes, *level_size, level) for level_size, level in zip(sizes, levels))
            COLORS.append((pixel_format, *size, count, b"".join(levels), colors))


def write_jai(path):
    lines = ["TEXTURE_SAMPLES :: Image_Sample.["]
    for name, file_type, width, height, pixel_format, data, pixels, levels in SAMPLES:
        lines.append(f'    .{{"{name}", "{file_type}", {width}, {height}, .{pixel_format}, 0, {levels}, 1, .[],\n'
                     f'        "{data.hex()}",\n        "{pixels.hex()}"}},')
    lines.append("];\n\nUNPACKED_SAMPLES :: Unpacked_Sample.[")
    for pixel_format, width, height, levels, blocks, colors in COLORS:
        lines.append(f'    .{{.COMPRESSED_{pixel_format}, {width}, {height}, {levels},\n'
                     f'        "{blocks.hex()}",\n        "{colors.hex()}"}},')
    path.write_text("\n".join(lines) + "\n];\n", newline="\n")


def write_files(folder):
    folder.mkdir(parents=True, exist_ok=True)
    index = []
    for number, (name, file_type, width, height, pixel_format, data, pixels, levels) in enumerate(SAMPLES):
        (folder / f"{number}.{file_type}").write_bytes(data)
        (folder / f"{number}.pixels").write_bytes(pixels)
        index.append(f"{number} {file_type} {FORMATS.index(pixel_format) + 1} {width} {height} {levels} {name}\n")
    (folder / "index.txt").write_text("".join(index), newline="\n")


ktx_samples()
pkm_samples()
pvr_samples()
astc_samples()
pep_samples()
unpacked_samples()
write_jai(Path(__file__).with_name("samples.jai"))
if len(sys.argv) > 1:
    write_files(Path(sys.argv[1]))
print(f"PASS {len(SAMPLES)} files, {len(COLORS)} unpacked pictures")
