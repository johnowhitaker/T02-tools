import unittest
from PIL import Image
from raster import encode


class RasterTests(unittest.TestCase):
    def test_one_row(self):
        image = Image.new("L", (384, 1), 255)
        for x in (0, 7, 8):
            image.putpixel((x, 0), 0)
        header = bytes.fromhex("1b 40 1b 61 01 1d 76 30 00 30 00 01 00")
        self.assertEqual(encode(image), header + b"\x81\x80" + bytes(46) + b"\x1bd\x03")

    def test_partial_band_and_transparency(self):
        job = encode(Image.new("RGBA", (384, 193)))
        self.assertEqual(job[11:13], b"\xc0\x00")
        self.assertEqual(job[13:13+192*48], bytes(192*48))
        self.assertEqual(job[-59:-51], bytes.fromhex("1d 76 30 00 30 00 01 00"))
        self.assertEqual(job[-51:-3], bytes(48))
