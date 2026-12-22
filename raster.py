"""Encode one image for a 384-dot Phomemo T02."""
import argparse
import struct
from pathlib import Path

from PIL import Image, ImageOps


def encode(image, dither=False):
    rgba = ImageOps.exif_transpose(image).convert("RGBA")
    paper = Image.new("RGB", rgba.size, "white")
    paper.paste(rgba, mask=rgba.getchannel("A"))
    height = max(1, round(384 * paper.height / paper.width))
    if height > 4096:
        raise ValueError("Split long images into jobs of at most 4096 scaled rows")
    gray = paper.convert("L").resize((384, height), Image.Resampling.LANCZOS)
    ink = (ImageOps.invert(gray).convert("1") if dither else
           gray.point(lambda value: 255 if value < 150 else 0, "1"))
    job = bytearray.fromhex("1b 40 1b 61 01")
    for y in range(0, height, 192):
        rows = min(192, height - y)
        job.extend(struct.pack("<4sHH", b"\x1dv0\0", 48, rows))
        job.extend(ink.crop((0, y, 384, y + rows)).tobytes())
    job.extend(bytes.fromhex("1b 64 03"))
    return bytes(job)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image")
    parser.add_argument("output", type=Path)
    parser.add_argument("--dither", action="store_true", help="for photographs")
    args = parser.parse_args()
    with Image.open(args.image) as source:
        args.output.write_bytes(encode(source, args.dither))
