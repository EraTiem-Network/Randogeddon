"""Looks at an uploaded avatar before anyone sees it, and makes the small picture that is kept.

Usage: python moderator.py (its own service and image: no way out to any network, no secret but MODERATOR_KEY, which it
shares with the tracker). MODELS is the folder with the models and the prompts' embeddings (embed_prompts.py).

    POST /check    the picture's bytes, with `X-Key: <MODERATOR_KEY>`:
                   {"ok": bool, "reasons": ["sexual"|"violence"|"hate"|"other"], "scores": {...}, "image": <base64>}
                   `image` only for one taken: a WebP of EDGE px each way, without metadata. 400: no picture it reads
    GET  /health   200 once it takes checks

What is looked at is exactly the picture that is kept (made first, then checked): by a nudity model and by SigLIP 2,
which weighs it against prompts (prompts.py), as a whole and in parts, so a symbol in a corner counts too. One check
at a time, a few waiting; more are told to come again (503). Nothing of a picture is kept or logged.
"""
import base64
import hmac
import io
import json
import os
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import numpy as np
import onnxruntime
from PIL import Image, ImageOps, UnidentifiedImageError

from prompts import REASONS

# Without it every check is refused
KEY = os.environ.get("MODERATOR_KEY", "").strip()
MODELS = os.environ.get("MODELS", "/app/models")
PORT = int(os.environ.get("MODERATOR_PORT", "8003"))
THREADS = int(os.environ.get("MODERATOR_THREADS", "2"))

# The kept picture's edge, and the parts of it looked at on their own (left, top, right, bottom)
EDGE = 256
PARTS = [(0, 0, 144, 144), (112, 0, 256, 144), (0, 112, 144, 256), (112, 112, 256, 256)]

# The most a request brings, and the most pixels a picture unpacks to (a small file can hold a huge one)
MAX_BYTES = 4 * 1024 * 1024
MAX_PIXELS = 4096 * 4096
FORMATS = ["PNG", "JPEG", "GIF", "WEBP"]

# Checks at once, the running one with those waiting; how long a silent connection is kept
AT_ONCE = 4
SILENT_SECONDS = 10

# Both models take pixels from -1 to 1 (their preprocessor_config.json: mean and deviation 0.5, bilinear)
NUDITY_EDGE = 384
SIGLIP_EDGE = 224


class NoPicture(Exception):
    """The bytes are no picture that is read here."""


def clean(data):
    """The picture that is kept, made of `data`: its first frame, upright, the square in its middle, on white."""
    try:
        with Image.open(io.BytesIO(data), formats=FORMATS) as picture:
            if picture.width * picture.height > MAX_PIXELS:
                raise NoPicture("too many pixels")
            picture.seek(0)
            upright = ImageOps.exif_transpose(picture).convert("RGBA")
    except NoPicture:
        raise
    except (UnidentifiedImageError, OSError, ValueError, SyntaxError, EOFError, Image.DecompressionBombError) as why:
        raise NoPicture(str(why)) from why
    square = ImageOps.fit(upright, (EDGE, EDGE), Image.Resampling.LANCZOS)
    ground = Image.new("RGBA", square.size, "white")
    ground.alpha_composite(square)
    return ground.convert("RGB")


def webp(picture):
    """`picture` as a new WebP: its pixels, nothing else."""
    out = io.BytesIO()
    # Pixels alone: no `info` of the upload goes along
    Image.frombytes("RGB", picture.size, picture.tobytes()).save(out, "WEBP", quality=88, method=4)
    return out.getvalue()


def pixels(picture, edge):
    """`picture` at `edge` px as both models take it: channels first, from -1 to 1."""
    small = np.asarray(picture.resize((edge, edge), Image.Resampling.BILINEAR), dtype=np.float32)
    return (small / 127.5 - 1).transpose(2, 0, 1)


def softmax(values):
    e = np.exp(values - values.max(-1, keepdims=True))
    return e / e.sum(-1, keepdims=True)


def reasons(scores, limits=REASONS):
    """Why a picture with these `scores` is refused, from the worst on; none: it is taken."""
    over = {}
    for name, score in scores.items():
        reason, limit = limits[name]
        if not score < limit:  # also a score that is no number
            over[reason] = max(over.get(reason, 0), score / limit)
    return sorted(over, key=over.get, reverse=True)


class Checker:
    """The two models, loaded once."""

    def __init__(self, folder=MODELS):
        onnxruntime.disable_telemetry_events()
        self.nudity = self._session(os.path.join(folder, "nudity.onnx"))
        self.siglip = self._session(os.path.join(folder, "siglip-vision.onnx"))
        with np.load(os.path.join(folder, "prompts.npz"), allow_pickle=False) as prompts:
            self.prompts = prompts["embeddings"]
            self.categories = prompts["categories"].astype(str)
            self.scale = float(prompts["scale"])

    @staticmethod
    def _session(path):
        options = onnxruntime.SessionOptions()
        options.intra_op_num_threads = THREADS
        # The memory between two checks is given back
        options.enable_cpu_mem_arena = False
        return onnxruntime.InferenceSession(path, options, providers=["CPUExecutionProvider"])

    def scores(self, picture):
        """How much of each of prompts.REASONS (0 to 1) `picture` shows."""
        parts = [self._categories(picture.crop(part))["hate"] for part in PARTS]
        return {"nudity": self._nudity(picture), **self._categories(picture), "hate in a part": max(parts)}

    def _nudity(self, picture):
        [logits] = self.nudity.run(["logits"], {"pixel_values": pixels(picture, NUDITY_EDGE)[None]})
        return float(softmax(logits[0])[1])

    def _categories(self, view):
        [found] = self.siglip.run(["pooler_output"], {"pixel_values": pixels(view, SIGLIP_EDGE)[None]})
        embedding = found[0] / np.linalg.norm(found[0])
        shares = softmax(self.scale * (self.prompts @ embedding))
        return {
            category: float(shares[self.categories == category].sum())
            for category in np.unique(self.categories)
            if category != "harmless"
        }

    def check(self, data):
        """The answer to a check of `data`; NoPicture for what isn't one."""
        picture = clean(data)
        scores = self.scores(picture)
        why = reasons(scores)
        answer = {"ok": not why, "reasons": why, "scores": {name: round(score, 3) for name, score in scores.items()}}
        if not why:
            answer["image"] = base64.b64encode(webp(picture)).decode()
        return answer


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    timeout = SILENT_SECONDS
    checker = None
    turns = threading.BoundedSemaphore(AT_ONCE)
    running = threading.Lock()

    def do_GET(self):
        self._answer(200 if self.path == "/health" else 404)

    def do_POST(self):
        # The body stays unread on a refusal: the connection ends with it
        if self.path != "/check":
            return self._answer(404, close=True)
        if not KEY or not hmac.compare_digest(self.headers.get("X-Key", "").encode(), KEY.encode()):
            return self._answer(401, close=True)
        length = self.headers.get("Content-Length", "")
        if not length.isascii() or not length.isdigit():
            return self._answer(411, close=True)
        if int(length) > MAX_BYTES:
            return self._answer(413, close=True)
        if not self.turns.acquire(blocking=False):
            return self._answer(503, close=True)
        try:
            data = self.rfile.read(int(length))
            with self.running:
                answer = self.checker.check(data)
        except NoPicture:
            return self._answer(400)
        except TimeoutError:
            self.close_connection = True
            return None
        except Exception as problem:  # whatever it is, the picture isn't taken
            print(f"A check failed: {type(problem).__name__}: {problem}", flush=True)
            return self._answer(500)
        finally:
            self.turns.release()
        print("taken" if answer["ok"] else f"refused: {', '.join(answer['reasons'])}", flush=True)
        return self._answer(200, answer)

    def _answer(self, status, body=None, close=False):
        data = b"" if body is None else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        if close:
            self.send_header("Connection", "close")
        self.end_headers()
        self.wfile.write(data)

    def version_string(self):
        return "moderator"

    def log_message(self, *_args):
        """No line per request (the healthcheck's)."""


def main():
    if not KEY:
        print("No MODERATOR_KEY: every check is refused", flush=True)
    Handler.checker = Checker()
    print(f"Ready on port {PORT}", flush=True)
    server = ThreadingHTTPServer(("", PORT), Handler)
    server.daemon_threads = True
    server.serve_forever()


if __name__ == "__main__":
    main()
