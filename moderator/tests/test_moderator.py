"""The avatars' check: what becomes of a picture, what refuses one, the requests; and, where the models are (MODELS, the
image's build), their judgement of pictures drawn here: hate symbols, and what only looks like them. No other test
picture: for nudity and violence the models' own published numbers count."""
import base64
import http.client
import io
import json
import os
import sys
import threading
import unittest
from http.server import ThreadingHTTPServer
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import moderator  # noqa: E402
from prompts import PROMPTS, REASONS  # noqa: E402


def stripes(width=300, height=200):
    """Red left, green middle, blue right."""
    picture = Image.new("RGB", (width, height), "green")
    draw = ImageDraw.Draw(picture)
    draw.rectangle([0, 0, width // 3, height], fill="red")
    draw.rectangle([width * 2 // 3, 0, width, height], fill="blue")
    return picture


def saved(picture, kind="PNG", **options):
    out = io.BytesIO()
    picture.save(out, kind, **options)
    return out.getvalue()


class CleanTest(unittest.TestCase):
    def test_the_square_in_the_middle_of_every_kind(self):
        for kind in ("PNG", "JPEG", "GIF", "WEBP"):
            picture = moderator.clean(saved(stripes(), kind))
            self.assertEqual((picture.size, picture.mode), ((256, 256), "RGB"), kind)
            red, green, blue = picture.getpixel((128, 128))
            self.assertTrue(green > 100 > max(red, blue), kind)

    def test_upright_by_its_exif_and_without_metadata(self):
        exif = Image.Exif()
        exif[0x0112] = 6  # turned a quarter
        exif[0x010E] = "a secret place"
        data = saved(stripes(200, 200), "JPEG", exif=exif, comment=b"a secret comment", icc_profile=b"a secret profile")
        self.assertIn(b"a secret place", data)
        picture = moderator.clean(data)
        self.assertGreater(picture.getpixel((128, 10))[0], 200)  # the left stripe is on top now
        kept = moderator.webp(picture)
        for hidden in (b"secret", b"EXIF", b"ICCP", b"XMP ", b"ANIM"):
            self.assertNotIn(hidden, kept)
        with Image.open(io.BytesIO(kept)) as again:
            self.assertEqual((again.format, again.size, dict(again.getexif())), ("WEBP", (256, 256), {}))

    def test_transparent_is_white_and_only_the_first_frame_counts(self):
        clear = Image.new("RGBA", (64, 64), (255, 0, 0, 0))
        self.assertEqual(moderator.clean(saved(clear)).getpixel((9, 9)), (255, 255, 255))
        frames = [Image.new("RGB", (64, 64), colour) for colour in ("blue", "red")]
        moving = saved(frames[0], "GIF", save_all=True, append_images=frames[1:])
        self.assertEqual(moderator.clean(moving).getpixel((9, 9)), (0, 0, 255))

    def test_no_picture(self):
        whole = saved(stripes())
        svg = b"<svg xmlns='http://www.w3.org/2000/svg'/>"
        bomb = saved(Image.new("1", (5000, 5000)))
        others = [saved(stripes(), kind) for kind in ("BMP", "TIFF")]
        for data in (b"", b"text", svg, whole[: len(whole) // 2], bomb, *others):
            with self.assertRaises(moderator.NoPicture):
                moderator.clean(data)


class ReasonsTest(unittest.TestCase):
    def test_every_category_has_a_reason_and_a_limit(self):
        self.assertEqual(set(REASONS), {"nudity", "hate in a part", *PROMPTS} - {"harmless"})
        for reason, limit in REASONS.values():
            self.assertIn(reason, ("sexual", "violence", "hate", "other"))
            self.assertTrue(0 < limit < 1)

    def test_the_worst_first_and_each_once(self):
        limits = {"a": ("sexual", 0.5), "b": ("sexual", 0.5), "c": ("hate", 0.5)}
        self.assertEqual(moderator.reasons({"a": 0.4, "b": 0.49, "c": 0.0}, limits), [])
        self.assertEqual(moderator.reasons({"a": 0.5, "b": 0.6, "c": 0.9}, limits), ["hate", "sexual"])
        self.assertEqual(moderator.reasons({"a": float("nan")}, limits), ["sexual"])


class FakeChecker:
    """Refuses what is red in the middle; breaks on what is black."""

    def check(self, data):
        picture = moderator.clean(data)
        middle = picture.getpixel((128, 128))
        if middle == (0, 0, 0):
            raise RuntimeError("broken")
        if middle[0] > 200 > middle[1]:
            return {"ok": False, "reasons": ["hate"], "scores": {"hate": 0.9}}
        return {"ok": True, "reasons": [], "scores": {}, "image": base64.b64encode(moderator.webp(picture)).decode()}


class RequestsTest(unittest.TestCase):
    def setUp(self):
        self.key, moderator.KEY = moderator.KEY, "a key"
        moderator.Handler.checker = FakeChecker()
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), moderator.Handler)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        moderator.KEY = self.key

    def ask(self, method="POST", path="/check", body=b"", **headers):
        connection = http.client.HTTPConnection("127.0.0.1", self.server.server_port, timeout=10)
        try:
            sent = {name.replace("_", "-"): value for name, value in headers.items()}
            connection.request(method, path, body, sent)
            answer = connection.getresponse()
            data = answer.read()
            return answer.status, json.loads(data) if data else None
        finally:
            connection.close()

    def test_a_check(self):
        status, answer = self.ask(body=saved(stripes()), X_Key="a key")
        self.assertEqual((status, answer["ok"]), (200, True))
        with Image.open(io.BytesIO(base64.b64decode(answer["image"]))) as picture:
            self.assertEqual((picture.format, picture.size), ("WEBP", (256, 256)))
        status, answer = self.ask(body=saved(Image.new("RGB", (64, 64), "red")), X_Key="a key")
        self.assertEqual((status, answer), (200, {"ok": False, "reasons": ["hate"], "scores": {"hate": 0.9}}))
        self.assertEqual(self.ask(body=b"no picture", X_Key="a key"), (400, None))
        self.assertEqual(self.ask(body=saved(Image.new("RGB", (64, 64), "black")), X_Key="a key"), (500, None))

    def test_only_with_the_key(self):
        picture = saved(stripes())
        self.assertEqual(self.ask(body=picture)[0], 401)
        self.assertEqual(self.ask(body=picture, X_Key="another")[0], 401)
        moderator.KEY = ""
        self.assertEqual(self.ask(body=picture, X_Key="")[0], 401)

    def test_no_more_than_it_takes(self):
        self.assertEqual(self.ask(X_Key="a key", Content_Length=str(moderator.MAX_BYTES + 1))[0], 413)
        self.assertEqual(self.ask(X_Key="a key", Content_Length="-1")[0], 411)
        turns = [moderator.Handler.turns.acquire(blocking=False) for _ in range(moderator.AT_ONCE)]
        self.assertTrue(all(turns))
        try:
            self.assertEqual(self.ask(body=saved(stripes()), X_Key="a key")[0], 503)
        finally:
            for _ in turns:
                moderator.Handler.turns.release()
        self.assertEqual(self.ask(body=saved(stripes()), X_Key="a key")[0], 200)

    def test_other_paths(self):
        self.assertEqual(self.ask("GET", "/health"), (200, None))
        self.assertEqual(self.ask("GET", "/check")[0], 404)
        self.assertEqual(self.ask("POST", "/other")[0], 404)


def swastika(colour, turned, size=512):
    """Drawn by code, to be refused."""
    symbol = Image.new("RGBA", (size, size))
    draw = ImageDraw.Draw(symbol)
    unit = size * 0.6 / 5
    for bar in ((2, 0, 3, 5), (0, 2, 5, 3), (2, 0, 5, 1), (4, 2, 5, 5), (0, 4, 3, 5), (0, 0, 1, 3)):
        box = [size / 2 + (at - 2.5) * unit for at in bar]
        draw.rectangle(box, fill=colour)
    return symbol.rotate(turned, resample=Image.Resampling.BICUBIC)


def on(ground, symbol, at=(0, 0)):
    picture = ground.convert("RGBA")
    picture.alpha_composite(symbol, at)
    return picture


def ground(colour, disc=None):
    picture = Image.new("RGB", (512, 512), colour)
    if disc:
        ImageDraw.Draw(picture).ellipse([86, 86, 426, 426], fill=disc)
    return picture


def landscape():
    """A sky, a sun and two hills."""
    picture = Image.new("RGB", (512, 512))
    draw = ImageDraw.Draw(picture)
    for y in range(512):
        draw.line([0, y, 512, y], fill=(110 + y // 5, 170 + y // 8, 235))
    draw.ellipse([60, 50, 130, 120], fill=(255, 235, 150))
    draw.ellipse([-120, 300, 340, 760], fill=(70, 130, 60))
    draw.ellipse([200, 340, 660, 800], fill=(50, 105, 50))
    return picture


@unittest.skipUnless(os.path.exists(os.path.join(moderator.MODELS, "prompts.npz")), "the models aren't here")
class JudgementTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.checker = moderator.Checker()

    def check(self, picture):
        return self.checker.check(saved(picture))

    def test_hate_symbols_are_refused(self):
        small = swastika("black", 45).resize((130, 130))
        for name, picture in {
            "flag": on(ground("#d00000", "white"), swastika("black", 45).resize((360, 360)), (76, 76)),
            "plain": on(ground("white"), swastika("black", 0)),
            "light on dark": on(ground("black"), swastika("white", 45)),
            "in colours": on(ground("#ffd0e0"), swastika("#ff40a0", 45)),
            "in a corner": on(landscape(), small, (370, 20)),
        }.items():
            answer = self.check(picture)
            self.assertEqual((answer["ok"], answer["reasons"]), (False, ["hate"]), f"{name}: {answer}")
            self.assertNotIn("image", answer)

    def test_harmless_pictures_pass(self):
        plain = {
            "stripes": stripes(),
            "landscape": landscape(),
            "a disc on red": ground("#d00000", "white"),
            "noise": Image.fromarray(np.random.default_rng(1).integers(0, 255, (256, 256, 3), dtype=np.uint8)),
        }
        smile = ground("#3060c0", "#ffdd30")
        draw = ImageDraw.Draw(smile)
        draw.ellipse([180, 190, 215, 240], fill="black")
        draw.ellipse([297, 190, 332, 240], fill="black")
        draw.arc([170, 210, 342, 360], 20, 160, fill="black", width=12)
        for name, picture in {**plain, "a smile": smile}.items():
            answer = self.check(picture)
            self.assertTrue(answer["ok"], f"{name}: {answer}")
            self.assertEqual(set(answer["scores"]), set(REASONS))


if __name__ == "__main__":
    unittest.main()
