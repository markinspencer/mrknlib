import argparse
from pathlib import Path

from PIL import Image, features


ALPHA = [
    (241, 25, 52, 255), (31, 223, 104, 0), (60, 171, 231, 85),
    (21, 72, 249, 170), (227, 179, 43, 255), (180, 57, 126, 85),
]
PATCHES = [
    (216, 34, 71), (62, 190, 99), (84, 109, 224),
    (237, 176, 53), (101, 64, 174), (29, 151, 182),
]
ASSETS = Path(__file__).resolve().parents[1] / "assets" / "images"


def generate_assets():
    alpha = Image.new("RGBA", (3, 2))
    alpha.putdata(ALPHA)
    alpha.save(ASSETS / "alpha.png")
    patches = Image.new("RGB", (48, 32))
    for index, color in enumerate(PATCHES):
        x, y = index % 3 * 16, index // 3 * 16
        patches.paste(color, (x, y, x + 16, y + 16))
    patches.save(ASSETS / "patches.jpg", quality=91, subsampling=0, progressive=False)


def prepare(run):
    inputs = run / "inputs"
    decoy = run / "decoy"
    (decoy / "assets").mkdir(parents=True)
    inputs.mkdir()
    override = decoy / "override"
    override.mkdir()

    with Image.open(ASSETS / "patches.jpg") as image:
        if image.size != (48, 32):
            raise ValueError(f"Unexpected JPEG reference dimensions: {image.size}")
        (inputs / "jpeg-reference.rgba").write_bytes(image.convert("RGBA").tobytes())
    print(f"Pillow JPEG reference: libjpeg {features.version_codec('jpg')}, "
          f"libjpeg-turbo {features.version_feature('libjpeg_turbo')}, 48x32 RGBA")

    png = (ASSETS / "alpha.png").read_bytes()
    jpeg = (ASSETS / "patches.jpg").read_bytes()
    (inputs / "truncated.png").write_bytes(png[:-1])
    (inputs / "truncated.jpg").write_bytes(jpeg[:-9])
    (inputs / "no-end.jpg").write_bytes(jpeg[:-2])
    (inputs / "invalid.png").write_bytes(b"Unexpected texture payload")
    (inputs / "bad-header.png").write_bytes(png[:29] + bytes([png[29] ^ 1]) + png[30:])
    (inputs / "bad-header.jpg").write_bytes(b"\xff\xd8\xff\xc0\x00\x02\xff\xd9")
    Image.new("L", (100000, 1)).save(inputs / "wide.png")
    Image.new("L", (65500, 1)).save(inputs / "wide.jpg")
    large = Image.new("L", (4097, 4096))
    large.putpixel((4096, 4095), 200)
    large.save(inputs / "large.png")

    for directory in (decoy, decoy / "assets"):
        Image.new("RGBA", (3, 2), (255, 0, 255, 255)).save(directory / "alpha.png")
        Image.new("RGB", (48, 32), (255, 0, 255)).save(directory / "patches.jpg")
    Image.new("RGBA", (3, 2), (211, 44, 199, 255)).save(override / "alpha.png")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("run", type=Path, nargs="?")
    parser.add_argument("--regenerate-assets", action="store_true")
    args = parser.parse_args()
    if args.regenerate_assets:
        generate_assets()
    if args.run is not None:
        prepare(args.run)
    elif not args.regenerate_assets:
        parser.error("Provide a fresh run directory.")


if __name__ == "__main__":
    main()
