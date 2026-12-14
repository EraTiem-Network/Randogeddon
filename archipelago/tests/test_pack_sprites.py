"""pack_sprites.py on a made-up pack: a zip built here with images Pillow draws, the sheets and sprites it makes, its
limits and its notes.

Run from the repository: python -m unittest discover -s archipelago/tests
"""
import io
import json
import os
import sys
import tempfile
import unittest
import zipfile
from unittest import mock

from PIL import Image

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))

import pack_sprites  # noqa: E402


def encoded(image: Image.Image, kind: str = "PNG", **options) -> bytes:
    out = io.BytesIO()
    image.save(out, format=kind, **options)
    return out.getvalue()


def solid(width: int, height: int, colour=(10, 120, 200, 255)) -> Image.Image:
    return Image.new("RGBA", (width, height), colour)


def keyed_image() -> Image.Image:
    """16 x 16: opaque magenta all round, a green square of 8 x 8 in the middle."""
    image = solid(16, 16, (255, 0, 255, 255))
    image.paste(solid(8, 8, (0, 200, 0, 255)), (4, 4))
    return image


def gif() -> bytes:
    """An animated GIF of 20 x 10 in two frames: red, then blue."""
    frames = [Image.new("RGB", (20, 10), (255, 0, 0)).convert("P"), Image.new("RGB", (20, 10), (0, 0, 255)).convert("P")]
    out = io.BytesIO()
    frames[0].save(out, format="GIF", save_all=True, append_images=frames[1:], duration=100, loop=0)
    return out.getvalue()


class PackSpritesTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        self.out = os.path.join(self.dir.name, "out")

    def pack(self, files: dict) -> str:
        path = os.path.join(self.dir.name, "pack.zip")
        with zipfile.ZipFile(path, "w") as archive:
            for name, data in files.items():
                archive.writestr(name, data)
        return path

    def run_job(self, zip_path: str, images: list) -> dict:
        job = os.path.join(self.dir.name, "job.json")
        with open(job, "w", encoding="utf-8") as f:
            json.dump({"zip": zip_path, "images": images}, f)
        self.assertEqual(0, pack_sprites.main(["pack_sprites.py", job, self.out]))
        with open(os.path.join(self.out, "sprites.json"), encoding="utf-8") as f:
            return json.load(f)

    def sheet(self, n: int) -> Image.Image:
        return Image.open(os.path.join(self.out, f"sheet-{n}.png"))

    def test_images_are_made_smaller_to_twice_their_box_keyed_and_packed_without_overlap(self):
        zip_path = self.pack({
            "Meadow/images/banner.png": encoded(solid(600, 300)),
            "Meadow/images/keyed.png": encoded(keyed_image()),
            "Meadow/images/small.png": encoded(solid(20, 30, (200, 50, 50, 255))),
            "Meadow/images/lantern.gif": gif(),
            "Meadow/images/broken.png": b"not an image at all",
            "Meadow/images/big.jpg": encoded(solid(400, 400).convert("RGB"), "JPEG"),
        })
        answer = self.run_job(zip_path, [
            {"key": "images/banner.png", "member": "Meadow/images/banner.png", "box": [32, 32]},
            {"key": "images/keyed.png", "member": "Meadow/images/keyed.png", "box": [16, 16]},
            {"key": "images/small.png", "member": "Meadow/images/small.png", "box": [100, 100]},
            {"key": "images/lantern.gif", "member": "Meadow/images/lantern.gif", "box": None},
            {"key": "images/broken.png", "member": "Meadow/images/broken.png", "box": [32, 32]},
            {"key": "images/gone.png", "member": "Meadow/images/gone.png", "box": [32, 32]},
            {"key": "images/big.jpg", "member": "Meadow/images/big.jpg", "box": None},
            # The same key again: once
            {"key": "images/small.png", "member": "Meadow/images/small.png", "box": [8, 8]},
        ])
        sprites = answer["sprites"]
        self.assertEqual({"images/banner.png", "images/keyed.png", "images/small.png", "images/lantern.gif", "images/big.jpg"}, set(sprites))
        # Twice its box of 32: 64 wide, its aspect kept; its own size kept apart
        banner = sprites["images/banner.png"]
        self.assertEqual((64, 32, 600, 300), (banner["width"], banner["height"], banner["fullWidth"], banner["fullHeight"]))
        # Never larger than it is; a box under 32 counts as 32
        small = sprites["images/small.png"]
        self.assertEqual((20, 30), (small["width"], small["height"]))
        keyed = sprites["images/keyed.png"]
        self.assertEqual((16, 16), (keyed["width"], keyed["height"]))
        # Without a box: at most 128 x 128
        big = sprites["images/big.jpg"]
        self.assertEqual((128, 128, 400, 400), (big["width"], big["height"], big["fullWidth"], big["fullHeight"]))
        lantern = sprites["images/lantern.gif"]
        self.assertEqual((20, 10), (lantern["width"], lantern["height"]))
        # One sheet, as large as what is on it
        self.assertEqual(1, len(answer["sheets"]))
        listed = answer["sheets"][0]
        self.assertEqual("sheet-0.png", listed["file"])
        sheet = self.sheet(0).convert("RGBA")
        self.assertEqual((listed["width"], listed["height"]), sheet.size)
        rectangles = []
        for sprite in sprites.values():
            self.assertEqual(0, sprite["sheet"])
            self.assertLessEqual(sprite["x"] + sprite["width"], sheet.size[0])
            self.assertLessEqual(sprite["y"] + sprite["height"], sheet.size[1])
            rectangles.append((sprite["x"], sprite["y"], sprite["x"] + sprite["width"], sprite["y"] + sprite["height"]))
        for i, a in enumerate(rectangles):
            for b in rectangles[i + 1:]:
                self.assertTrue(a[2] < b[0] + 1 or b[2] < a[0] + 1 or a[3] < b[1] + 1 or b[3] < a[1] + 1, (a, b))
        # The magenta made transparent, the green kept
        self.assertEqual(0, sheet.getpixel((keyed["x"], keyed["y"]))[3])
        self.assertEqual((0, 200, 0, 255), sheet.getpixel((keyed["x"] + 8, keyed["y"] + 8)))
        # The GIF's first frame
        self.assertEqual((255, 0, 0, 255), sheet.getpixel((lantern["x"] + 5, lantern["y"] + 5)))
        self.assertEqual((200, 50, 50, 255), sheet.getpixel((small["x"] + 1, small["y"] + 1)))
        notes = " | ".join(answer["notes"])
        self.assertIn("Meadow/images/broken.png: not taken", notes)
        self.assertIn("Meadow/images/gone.png: not in the pack", notes)
        # Only its own files
        self.assertEqual(["sheet-0.png", "sprites.json"], sorted(os.listdir(self.out)))

    def test_an_image_without_magenta_corners_keeps_its_magenta(self):
        image = solid(10, 10, (0, 0, 0, 255))
        image.putpixel((5, 5), (255, 0, 255, 255))
        answer = self.run_job(self.pack({"a.png": encoded(image)}), [{"key": "a.png", "member": "a.png", "box": None}])
        sprite = answer["sprites"]["a.png"]
        self.assertEqual((255, 0, 255, 255), self.sheet(0).convert("RGBA").getpixel((sprite["x"] + 5, sprite["y"] + 5)))

    def test_too_large_entries_and_images_and_other_kinds_are_left_out_with_a_note(self):
        bmp = encoded(solid(4, 4).convert("RGB"), "BMP")
        # Over 16 megapixels (a one-bit image packs small)
        huge = encoded(Image.new("1", (4100, 4000)))
        zip_path = self.pack({
            "big.bin": os.urandom(pack_sprites.MAX_MEMBER + 10),
            "huge.png": huge,
            "plain.bmp": bmp,
            "ok.png": encoded(solid(4, 4)),
        })
        answer = self.run_job(zip_path, [
            {"key": "big.png", "member": "big.bin", "box": None},
            {"key": "huge.png", "member": "huge.png", "box": None},
            {"key": "plain.bmp", "member": "plain.bmp", "box": None},
            {"key": "ok.png", "member": "ok.png", "box": [4, 4]},
        ])
        self.assertEqual(["ok.png"], list(answer["sprites"]))
        notes = " | ".join(answer["notes"])
        self.assertIn("big.bin: larger than 8 MB", notes)
        self.assertIn("huge.png: 4100 x 4000, more than 16 megapixels", notes)
        self.assertIn("plain.bmp: not taken", notes)

    def test_sprites_go_onto_further_sheets_and_beyond_the_last_are_left_out(self):
        files = {f"i{n}.png": encoded(solid(40, 40)) for n in range(12)}
        images = [{"key": name, "member": name, "box": [40, 40]} for name in files]
        with mock.patch.object(pack_sprites, "SHEET_EDGE", 100), mock.patch.object(pack_sprites, "MAX_SHEETS", 2):
            answer = self.run_job(self.pack(files), images)
        # 2 x 2 of 40 (and a pixel between) on a sheet of 100: four a sheet, two sheets, four left out
        self.assertEqual(8, len(answer["sprites"]))
        self.assertEqual([0, 1], sorted({s["sheet"] for s in answer["sprites"].values()}))
        self.assertEqual(["sheet-0.png", "sheet-1.png"], [s["file"] for s in answer["sheets"]])
        self.assertEqual((81, 81), (answer["sheets"][0]["width"], answer["sheets"][0]["height"]))
        self.assertIn("4 images left out: more than 2 sheets", answer["notes"])

    def test_a_zip_that_cant_be_read_is_an_answer_too(self):
        broken = os.path.join(self.dir.name, "broken.zip")
        with open(broken, "wb") as f:
            f.write(b"no zip")
        answer = self.run_job(broken, [{"key": "a.png", "member": "a.png", "box": None}])
        self.assertEqual({}, answer["sprites"])
        self.assertEqual([], answer["sheets"])
        self.assertIn("can't be read", answer["notes"][0])

    def test_names_in_the_zip_are_never_paths_of_the_output(self):
        zip_path = self.pack({"../../evil.png": encoded(solid(4, 4)), "dir\\back.png": encoded(solid(4, 4))})
        answer = self.run_job(zip_path, [
            {"key": "../../evil.png", "member": "../../evil.png", "box": None},
            {"key": "dir/back.png", "member": "dir/back.png", "box": None},
        ])
        self.assertEqual({"../../evil.png", "dir/back.png"}, set(answer["sprites"]))
        self.assertEqual(["sheet-0.png", "sprites.json"], sorted(os.listdir(self.out)))
        self.assertEqual(["job.json", "out", "pack.zip"], sorted(os.listdir(self.dir.name)))

    def test_the_limit_of_a_box(self):
        self.assertEqual((128, 128), pack_sprites.limit(None))
        self.assertEqual((64, 64), pack_sprites.limit((8, 16)))
        self.assertEqual((200, 96), pack_sprites.limit((100, 48)))
        self.assertEqual((2048, 64), pack_sprites.limit((1700, 20)))


if __name__ == "__main__":
    unittest.main()
