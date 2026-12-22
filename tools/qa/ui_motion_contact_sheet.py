"""Contact sheets for the UI motion run-and-observe frames (tools/qa/capture_ui_motion_evidence.gd).

Usage (repo root):
    python -I tools/qa/ui_motion_contact_sheet.py production/qa/evidence/ui-motion-implementation-2026-12-19

Reads <dir>/raw/<tag>_<ms>ms.png, crops each tag to the region that changes across its frames (plus padding), and
writes <dir>/<tag>.png: the frames side by side, labelled with the milliseconds since the trigger.
"""
import re
import sys
from collections import defaultdict
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

PAD = 24
MAX_COLS = 8
CELL_MAX_W = 420
# Fixed crops (x0, y0, x1, y1) in the 1920x1080 capture: the living map animates, so a diff box would be the screen.
CROPS = {
    "01-popover-open": (0, 70, 520, 720),
    "02-window-reopen": (0, 70, 1120, 520),
    "03-button-press": (1796, 8, 1912, 88),
    "04-button-release": (1796, 8, 1912, 88),
}


def font(size: int, bold: bool = False):
    try:
        return ImageFont.truetype("C:/Windows/Fonts/" + ("segoeuib.ttf" if bold else "segoeui.ttf"), size)
    except OSError:
        return ImageFont.load_default()


def changed_bbox(frames):
    base = frames[0][1].convert("RGB")
    box = None
    for _, img in frames[1:]:
        diff = ImageChops.difference(base, img.convert("RGB")).convert("L").point(lambda v: 255 if v > 12 else 0)
        b = diff.getbbox()
        if b is None:
            continue
        box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    w, h = base.size
    if box is None:
        return (0, 0, w, h)
    return (max(0, box[0] - PAD), max(0, box[1] - PAD), min(w, box[2] + PAD), min(h, box[3] + PAD))


def pick(frames, n):
    if len(frames) <= n:
        return frames
    step = (len(frames) - 1) / (n - 1)
    return [frames[round(i * step)] for i in range(n)]


def main() -> None:
    out = Path(sys.argv[1])
    groups = defaultdict(list)
    for p in sorted((out / "raw").glob("*.png")):
        m = re.match(r"(.+)_(\d+)ms\.png$", p.name)
        if m:
            groups[m.group(1)].append((int(m.group(2)), Image.open(p)))
    for tag, frames in groups.items():
        frames.sort(key=lambda f: f[0])
        box = CROPS.get(tag) or changed_bbox(frames)
        shown = pick(frames, MAX_COLS)
        cw, ch = box[2] - box[0], box[3] - box[1]
        scale = min(4.0, CELL_MAX_W / max(1, cw)) if cw < 200 else min(1.0, CELL_MAX_W / max(1, cw))
        cell = (max(1, int(cw * scale)), max(1, int(ch * scale)))
        gap, top = 8, 64
        sheet = Image.new("RGB", (len(shown) * (cell[0] + gap) + gap, top + cell[1] + gap), (27, 21, 16))
        d = ImageDraw.Draw(sheet)
        d.text((gap, 6), tag, fill=(239, 227, 200), font=font(22, True))
        for i, (ms, img) in enumerate(shown):
            x = gap + i * (cell[0] + gap)
            d.text((x, 38), f"{ms} ms", fill=(205, 184, 148), font=font(15))
            sheet.paste(img.convert("RGB").crop(box).resize(cell, Image.LANCZOS), (x, top))
        sheet.save(out / f"{tag}.png", optimize=True)
        print(tag, len(frames), "frames, crop", box)


if __name__ == "__main__":
    main()
