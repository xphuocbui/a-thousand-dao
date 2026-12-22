"""PROTOTYPE - NOT FOR PRODUCTION.

Cuts the Movie Maker frame dump of the UI motion demo into per-case MP4 + GIF clips and labelled key-frame strips.

Usage (repo root):
    python -I prototypes/ui-motion-demo/encode.py <frames_dir> <out_dir>
<frames_dir> holds frame00000000.png ... and log.txt (the demo's stdout with its CASE lines).
"""
import re
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

FPS = 60
# Seconds of animation time per case: duration and the strip's sample times (real-speed pass).
CASES = {
    "01-window-close-easing": (1.3, [0.75 + k / 60 for k in range(9)]),
    "02-reopen-while-closing": (2.1, [0.717 + k / 60 for k in range(9)]),
    "03-tooltip-scan": (2.4, [0.45, 0.75, 1.0, 1.25, 1.5, 1.8]),
    "04-workbench-entrance": (1.5, [0.10 + k / 60 for k in range(9)]),
    "05-button-press": (2.3, [0.833, 0.867, 0.90, 0.933, 1.0, 1.30, 1.333, 1.367, 1.40, 1.50], (190, 262, 470, 423)),
    "06-popover-origin": (2.4, [0.25 + k / 60 for k in (0, 1, 2, 3, 4, 6, 8, 10)], (60, 172, 400, 368)),
}
# Stage and plot rectangles in the 1280x720 frame (see demo_main.gd _build_chrome).
STAGE_L = (50, 162, 610, 484)
STAGE_R = (670, 162, 1230, 484)
PLOT_L = (50, 514, 610, 662)
PLOT_R = (670, 514, 1230, 662)
HEADER = (0, 0, 1280, 100)


def frame_for(start: int, t: float) -> int:
    # Frame f shows animation time (f - start + 1) / FPS (checked against the on-screen clock).
    return start + round(t * FPS) - 1


def font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    name = "segoeuib.ttf" if bold else "segoeui.ttf"
    try:
        return ImageFont.truetype(f"C:/Windows/Fonts/{name}", size)
    except OSError:
        return ImageFont.load_default()


def run(cmd: list) -> None:
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)


def encode_clips(frames: Path, out: Path, cid: str, start: int, end: int) -> None:
    n = end - start
    src = ["-framerate", str(FPS), "-start_number", str(start), "-i", str(frames / "frame%08d.png"), "-frames:v", str(n)]
    run(["ffmpeg", "-y", "-hide_banner", *src, "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18",
         "-preset", "slow", "-movflags", "+faststart", str(out / f"{cid}.mp4")])
    vf = ("fps=30,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=128:stats_mode=diff[p];"
          "[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle")
    run(["ffmpeg", "-y", "-hide_banner", *src, "-filter_complex", vf, "-loop", "0", str(out / f"{cid}.gif")])


def build_strip(frames: Path, out: Path, cid: str, start: int, dur: float, times: list, crop: tuple = STAGE_L) -> None:
    cell_w, cell_h = 280, 161
    gap, margin_l, top = 6, 118, 126
    cols = len(times)
    plot_h = 150
    width = margin_l + cols * (cell_w + gap) + 10
    height = top + 2 * (cell_h + gap) + 28 + plot_h + 16
    sheet = Image.new("RGB", (width, height), (27, 21, 16))
    d = ImageDraw.Draw(sheet)
    first = Image.open(frames / f"frame{frame_for(start, times[0]):08d}.png").convert("RGB")
    title = first.crop(HEADER)
    if width >= 1280:
        sheet.paste(title, (0, 0))
    else:
        sheet.paste(title.resize((width, int(100 * width / 1280))), (0, 0))
    crop_r = (crop[0] + 620, crop[1], crop[2] + 620, crop[3])
    for c, t in enumerate(times):
        f = frame_for(start, t)
        img = Image.open(frames / f"frame{f:08d}.png").convert("RGB")
        x = margin_l + c * (cell_w + gap)
        d.text((x + 4, top - 22), f"t = {t:.3f} s  (frame {f - start + 1})", fill=(205, 184, 148), font=font(13))
        for r, box in enumerate((crop, crop_r)):
            cell = img.crop(box).resize((cell_w, cell_h), Image.LANCZOS)
            sheet.paste(cell, (x, top + r * (cell_h + gap)))
    d.text((10, top + cell_h // 2 - 10), "BEFORE", fill=(232, 138, 111), font=font(18, True))
    d.text((10, top + cell_h + gap + cell_h // 2 - 10), "SUGGESTED", fill=(143, 203, 146), font=font(18, True))
    # Plots after the real-speed pass (curve of the animated value over the whole case).
    pf = Image.open(frames / f"frame{frame_for(start, dur) + 12:08d}.png").convert("RGB")
    py = top + 2 * (cell_h + gap) + 24
    pw = (width - margin_l - 20) // 2
    for i, box in enumerate((PLOT_L, PLOT_R)):
        p = pf.crop(box)
        p = p.resize((pw, int(p.height * pw / p.width)), Image.LANCZOS)
        if p.height > plot_h:
            p = p.resize((int(p.width * plot_h / p.height), plot_h), Image.LANCZOS)
        sheet.paste(p, (margin_l + i * (pw + 10), py))
    d.text((10, py + 4), "curve\n(real\nspeed)", fill=(205, 184, 148), font=font(14))
    sheet.save(out / f"{cid}-frames.png", optimize=True)


def main() -> None:
    frames, out = Path(sys.argv[1]), Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    raw = (frames / "log.txt").read_bytes()
    # PowerShell 5 Tee-Object writes UTF-16 LE with a BOM.
    log = raw.decode("utf-16") if raw[:2] in (b"\xff\xfe", b"\xfe\xff") else raw.decode("utf-8", errors="replace")
    for m in re.finditer(r"^CASE (\S+) (\d+) (\d+)", log, re.M):
        cid, start, end = m.group(1), int(m.group(2)), int(m.group(3))
        spec = CASES[cid]
        encode_clips(frames, out, cid, start, end)
        build_strip(frames, out, cid, start, *spec)
        print(cid, "ok", end - start, "frames")


if __name__ == "__main__":
    main()
