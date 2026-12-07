#!/usr/bin/env python3
"""Prototype B Video -> Flipbook WebP Converter (ffmpeg CLI).

Converts any AI-generated or hand-rendered VFX video clip (`.mp4`, `.mov`, `.webm`, `.gif`)
into a crisp `cols x rows` sprite-sheet `.webp` ready for immediate live audition inside
`FightVfxLayer.play_flipbook_test()` and DebugConsole `vfx_flipbook <path> [cols] [rows]`.

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/video_to_flipbook.py input.mp4 assets/vfx/flipbooks/slash_test.webp
  python -I tools/asset-pipeline/vfx/video_to_flipbook.py input.mp4 out.webp --cols 5 --rows 4 --tile-size 256
  python -I tools/asset-pipeline/vfx/video_to_flipbook.py input.mp4 out.webp --start 0.1 --duration 1.2
"""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import sys
from pathlib import Path


def probe_duration_sec(video_path: Path) -> float:
    """Query video duration in seconds via ffprobe."""
    ffprobe = shutil.which("ffprobe")
    if not ffprobe:
        raise RuntimeError("ffprobe was not found on PATH.")
    cmd = [
        ffprobe,
        "-v",
        "error",
        "-show_entries",
        "format=duration",
        "-of",
        "json",
        str(video_path),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, check=True)
    data = json.loads(res.stdout or "{}")
    dur = float(data.get("format", {}).get("duration", 0.0) or 0.0)
    if dur <= 0.0:
        raise RuntimeError(f"Could not determine duration for {video_path}")
    return dur


def convert_video_to_flipbook(
    input_path: Path,
    output_path: Path,
    cols: int = 4,
    rows: int = 4,
    tile_size: int = 256,
    start_sec: float = 0.0,
    duration_sec: float | None = None,
    quality: int = 88,
) -> dict[str, object]:
    """Extract evenly spaced frames from `input_path` and tile them into a WebP flipbook."""
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise RuntimeError("ffmpeg was not found on PATH.")
    if not input_path.exists():
        raise FileNotFoundError(f"Input video not found: {input_path}")

    cols = max(1, int(cols))
    rows = max(1, int(rows))
    tile_size = max(32, int(tile_size))
    total_frames = cols * rows

    full_dur = probe_duration_sec(input_path)
    eff_start = max(0.0, min(start_sec, max(0.0, full_dur - 0.05)))
    avail_dur = max(0.05, full_dur - eff_start)
    eff_dur = min(avail_dur, duration_sec) if (duration_sec is not None and duration_sec > 0.0) else avail_dur
    target_fps = total_frames / eff_dur

    output_path.parent.mkdir(parents=True, exist_ok=True)
    # Center-crop to square, scale smoothly with Lanczos, tile cleanly into cols x rows.
    vf = (
        f"fps={target_fps:.6f},"
        f"crop=min(iw\\,ih):min(iw\\,ih),"
        f"scale={tile_size}:{tile_size}:flags=lanczos,"
        f"tile={cols}x{rows}:nb_frames={total_frames}:padding=0:margin=0"
    )

    cmd = [
        ffmpeg,
        "-y",
        "-v",
        "error",
        "-ss",
        f"{eff_start:.4f}",
        "-t",
        f"{eff_dur:.4f}",
        "-i",
        str(input_path),
        "-vf",
        vf,
        "-frames:v",
        "1",
        "-c:v",
        "libwebp",
        "-quality",
        str(max(1, min(100, quality))),
        "-compression_level",
        "6",
        str(output_path),
    ]
    subprocess.run(cmd, check=True)

    size_kb = round(output_path.stat().st_size / 1024.0, 2)
    return {
        "input": str(input_path),
        "output": str(output_path),
        "cols": cols,
        "rows": rows,
        "frames": total_frames,
        "sheet_size": [cols * tile_size, rows * tile_size],
        "source_duration_sec": round(eff_dur, 3),
        "size_kb": size_kb,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Convert a video clip into a Godot VFX WebP flipbook sprite sheet.")
    parser.add_argument("input", type=Path, help="Source video file (.mp4, .mov, .webm, .gif)")
    parser.add_argument("output", type=Path, help="Output .webp sprite sheet path")
    parser.add_argument("--cols", type=int, default=4, help="Grid columns (default: 4)")
    parser.add_argument("--rows", type=int, default=4, help="Grid rows (default: 4)")
    parser.add_argument("--tile-size", type=int, default=256, help="Square pixel size of each tile (default: 256)")
    parser.add_argument("--start", type=float, default=0.0, help="Start offset in seconds (default: 0.0)")
    parser.add_argument("--duration", type=float, default=None, help="Clip span in seconds (default: full video)")
    parser.add_argument("--quality", type=int, default=88, help="WebP quality 1..100 (default: 88)")
    args = parser.parse_args()

    info = convert_video_to_flipbook(
        input_path=args.input,
        output_path=args.output,
        cols=args.cols,
        rows=args.rows,
        tile_size=args.tile_size,
        start_sec=args.start,
        duration_sec=args.duration,
        quality=args.quality,
    )
    print(
        f"Flipbook written: {info['output']} "
        f"({info['cols']}x{info['rows']} = {info['frames']} frames, "
        f"{info['sheet_size'][0]}x{info['sheet_size'][1]} px, {info['size_kb']} KB)"
    )
    print(f"Audition in FightScreen console: vfx_flipbook {args.output.as_posix()} {info['cols']} {info['rows']}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
