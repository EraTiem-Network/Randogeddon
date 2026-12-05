"""Put a tracker pack's item images on a few PNG sheets, each image made smaller where it is larger than it is shown.

Usage: python pack_sprites.py <job.json> <out dir>
The job (written by the gateway): {"zip": the pack's zip, "images": [{"key": the image's key, "member": its entry in
the zip, "box": [width, height] of the largest cell it is shown in, or null}, ...]}. Writes into the out dir (made where
it isn't) sheet-<n>.png and sprites.json: {"sheets": [{"file", "width", "height"}], "sprites": {key: {"sheet", "x",
"y", "width", "height", "fullWidth", "fullHeight"}}, "notes": [what was left out, and why]}.

The zip is an Administrator's upload: its entries are read as data, straight from the zip (never unpacked), each up to
MAX_MEMBER bytes and MAX_PIXELS pixels, only PNG, GIF, JPEG and WebP (Pillow's own check of the bytes, not the name).
Its names are never paths here: only this script's own file names are written. An image that can't be taken is noted
and left out; the script ends with 0 and its answer all the same. Standard library and Pillow only.
"""
import io
import json
import os
import sys
import warnings
import zipfile

from PIL import Image, ImageChops

# The largest entry read and the most pixels an image may have (a larger one is left out)
MAX_MEMBER = 8 * 1024 * 1024
MAX_PIXELS = 16_000_000
# The formats taken, by Pillow's look at the bytes
FORMATS = ["PNG", "GIF", "JPEG", "WEBP"]
# A sheet's largest edge, the most sheets, and the space between two images on one
SHEET_EDGE = 2048
MAX_SHEETS = 8
GAP = 1
# An image is shown at most at its box's size: it is kept at twice that (a sharper picture on a dense screen); one
# without a box at most at 128 x 128, and a box under 32 counts as 32
NO_BOX = (64, 64)
MIN_BOX = 32
# How many notes name their image (the rest are counted)
MAX_NAMED_NOTES = 40

Image.MAX_IMAGE_PIXELS = MAX_PIXELS
MAGENTA = (255, 0, 255, 255)


def keyed(image: Image.Image) -> Image.Image:
    """An RGBA image with a corner pixel of opaque #ff00ff: that colour made transparent (as PopTracker shows it)."""
    w, h = image.size
    corners = [image.getpixel((0, 0)), image.getpixel((w - 1, 0)), image.getpixel((0, h - 1)), image.getpixel((w - 1, h - 1))]
    if MAGENTA not in corners:
        return image
    r, g, b, a = image.split()
    # 255 where the pixel is opaque magenta, else 0
    mask = ImageChops.multiply(
        ImageChops.multiply(r.point(lambda v: 255 if v == 255 else 0), g.point(lambda v: 255 if v == 0 else 0)),
        ImageChops.multiply(b.point(lambda v: 255 if v == 255 else 0), a.point(lambda v: 255 if v == 255 else 0)),
    )
    image.putalpha(ImageChops.subtract(a, mask))
    return image


def limit(box) -> tuple:
    """The largest size an image shown in [box] is kept at."""
    w, h = box if box else NO_BOX
    return min(SHEET_EDGE, 2 * max(MIN_BOX, w)), min(SHEET_EDGE, 2 * max(MIN_BOX, h))


def load(archive: zipfile.ZipFile, entry: zipfile.ZipInfo, box) -> tuple:
    """The image of [entry] as RGBA, keyed and made smaller to fit its [limit], and its own size; or (None, why)."""
    if entry.file_size > MAX_MEMBER:
        return None, f"larger than {MAX_MEMBER // 1024 // 1024} MB"
    with archive.open(entry) as f:
        data = f.read(MAX_MEMBER + 1)
    if len(data) > MAX_MEMBER:
        return None, f"larger than {MAX_MEMBER // 1024 // 1024} MB"
    too_many = f"more than {MAX_PIXELS // 1_000_000} megapixels"
    try:
        with warnings.catch_warnings():
            # Over MAX_PIXELS Pillow warns (refused below, by its size), at twice as many it refuses itself
            warnings.simplefilter("ignore", Image.DecompressionBombWarning)
            with Image.open(io.BytesIO(data), formats=FORMATS) as opened:
                full = opened.size
                if full[0] < 1 or full[1] < 1 or full[0] * full[1] > MAX_PIXELS:
                    return None, f"{full[0]} x {full[1]}, {too_many}"
                # An animation's first frame
                opened.seek(0)
                image = opened.convert("RGBA")
    except Image.DecompressionBombError:
        return None, too_many
    except Exception as e:  # noqa: BLE001 - anything of a broken image is a note
        return None, f"not taken ({type(e).__name__})"
    image = keyed(image)
    most = limit(box)
    scale = min(1.0, most[0] / full[0], most[1] / full[1])
    if scale < 1.0:
        size = (max(1, round(full[0] * scale)), max(1, round(full[1] * scale)))
        image = image.resize(size, Image.Resampling.LANCZOS)
    return (image, full), None


def pack(sizes: list) -> list:
    """Shelf packing: each (width, height) its (sheet, x, y) or None where MAX_SHEETS are full; tallest first."""
    order = sorted(range(len(sizes)), key=lambda i: (-sizes[i][1], -sizes[i][0], i))
    places = [None] * len(sizes)
    sheet, x, y, shelf = 0, 0, 0, 0
    for i in order:
        w, h = sizes[i]
        if x > 0 and x + w > SHEET_EDGE:
            # The next shelf
            x, y, shelf = 0, y + shelf + GAP, 0
        if y + h > SHEET_EDGE:
            # The next sheet
            sheet, x, y, shelf = sheet + 1, 0, 0, 0
        if sheet >= MAX_SHEETS:
            continue
        places[i] = (sheet, x, y)
        x += w + GAP
        shelf = max(shelf, h)
    return places


def bake(job: dict, out: str) -> dict:
    """The sheets of the job's images, written into [out]; the answer (sprites.json's content)."""
    notes = []
    left_out = 0

    def note(text: str) -> None:
        nonlocal left_out
        left_out += 1
        if len(notes) < MAX_NAMED_NOTES:
            notes.append(text)

    loaded = []
    try:
        archive = zipfile.ZipFile(job["zip"])
    except (OSError, zipfile.BadZipFile) as e:
        return {"sheets": [], "sprites": {}, "notes": [f"The pack's zip can't be read ({type(e).__name__})"]}
    with archive:
        # By the entry's name with "/" between folders (as the gateway names them), the first of a name
        entries = {}
        for entry in archive.infolist():
            if not entry.is_dir():
                entries.setdefault(entry.filename.replace("\\", "/"), entry)
        seen = set()
        for wanted in job.get("images", []):
            key, member = str(wanted.get("key", "")), str(wanted.get("member", ""))
            if not key or key in seen:
                continue
            seen.add(key)
            box = wanted.get("box")
            box = (int(box[0]), int(box[1])) if isinstance(box, list) and len(box) == 2 else None
            entry = entries.get(member)
            if entry is None:
                note(f"{member}: not in the pack")
                continue
            result, why = load(archive, entry, box)
            if result is None:
                note(f"{member}: {why}")
                continue
            loaded.append((key, result[0], result[1]))

    places = pack([image.size for _, image, _ in loaded])
    used = {}
    for (key, image, _), place in zip(loaded, places):
        if place is not None:
            sheet, x, y = place
            w, h = used.get(sheet, (0, 0))
            used[sheet] = (max(w, x + image.size[0]), max(h, y + image.size[1]))
    over = sum(1 for place in places if place is None)
    os.makedirs(out, exist_ok=True)
    sheets = []
    canvases = {n: Image.new("RGBA", used[n], (0, 0, 0, 0)) for n in sorted(used)}
    sprites = {}
    for (key, image, full), place in zip(loaded, places):
        if place is None:
            continue
        sheet, x, y = place
        canvases[sheet].paste(image, (x, y))
        sprites[key] = {
            "sheet": sheet, "x": x, "y": y, "width": image.size[0], "height": image.size[1],
            "fullWidth": full[0], "fullHeight": full[1],
        }
    for n in sorted(canvases):
        name = f"sheet-{n}.png"
        canvases[n].save(os.path.join(out, name), format="PNG")
        sheets.append({"file": name, "width": canvases[n].size[0], "height": canvases[n].size[1]})
    if left_out > MAX_NAMED_NOTES:
        notes.append(f"... and {left_out - MAX_NAMED_NOTES} more images left out")
    if over:
        notes.append(f"{over} images left out: more than {MAX_SHEETS} sheets")
    return {"sheets": sheets, "sprites": sprites, "notes": notes}


def main(argv: list) -> int:
    if len(argv) != 3:
        print("Usage: python pack_sprites.py <job.json> <out dir>", file=sys.stderr)
        return 2
    with open(argv[1], encoding="utf-8") as f:
        job = json.load(f)
    answer = bake(job, argv[2])
    os.makedirs(argv[2], exist_ok=True)
    with open(os.path.join(argv[2], "sprites.json"), "w", encoding="utf-8") as f:
        json.dump(answer, f)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
