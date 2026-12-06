#!/usr/bin/env python3
"""Drop-in audio coverage, ffmpeg normalization/installer, and Lyria staging CLI.

Reads `assets/data/audio_config.json` dynamically so pool names, cue IDs, folders,
and supported extensions stay synchronized with `AudioCatalog` (System #38 Audio,
`assets/audio/README.md`).

Subcommands:
    status          Scan `assets/audio/` against `audio_config.json` and print a
                    coverage table for Music (incl. `sects/<sect_key>/`), Ambience,
                    Gameplay SFX, and UI cues.
    install         Normalize (via `ffmpeg` -> `.ogg` libvorbis `-q:a 5`) or copy
                    audio files into `assets/audio/` with loudness targets matching
                    `assets/audio/README.md`.
    generate-lyria  Optional headless Gemini Lyria API generator (`lyria-3.5` or
                    `lyria-3-clip-preview`) writing to gitignored
                    `build/audio-staging/<pool>/` with mandatory `--confirm-spend`
                    cost guard.

Runs with pure Python 3 stdlib under `python -I` (`google.genai` and
`imageio_ffmpeg` are imported lazily only when needed).
"""

from __future__ import annotations

import argparse
import base64
import datetime as dt
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any

# Supported raw input extensions when transcoding through ffmpeg.
TRANSCODE_INPUT_EXTENSIONS: frozenset[str] = frozenset(
    {
        ".ogg",
        ".mp3",
        ".wav",
        ".flac",
        ".m4a",
        ".aac",
        ".opus",
        ".aif",
        ".aiff",
        ".wma",
    }
)

# Default integrated loudness targets (LUFS) by audio kind.
DEFAULT_LUFS: dict[str, float] = {
    "music": -18.0,
    "ambience": -20.0,
    "sfx": -16.0,
    "ui": -16.0,
}

DEFAULT_TRUE_PEAK_DBTP: float = -1.5
DEFAULT_LRA: float = 11.0
DEFAULT_VORBIS_QUALITY: float = 5.0
DEFAULT_LOOP_FADE_SEC: float = 0.5
DEFAULT_SFX_FADE_MS: float = 10.0

# Estimated per-generation cost in USD for Gemini Lyria models.
LYRIA_MODEL_COSTS_USD: dict[str, float] = {
    "lyria-3.5": 0.08,
    "lyria-3-pro-preview": 0.08,
    "lyria-3-clip-preview": 0.04,
}
DEFAULT_LYRIA_MODEL: str = "lyria-3.5"

SECT_KEY_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_-]*$")

MIME_TO_EXT: dict[str, str] = {
    "audio/mpeg": ".mp3",
    "audio/mp3": ".mp3",
    "audio/ogg": ".ogg",
    "audio/wav": ".wav",
    "audio/x-wav": ".wav",
    "audio/flac": ".flac",
    "audio/aac": ".aac",
    "audio/mp4": ".m4a",
}


@dataclass(frozen=True)
class InstallJob:
    """Single planned audio install operation."""

    kind: str
    target: str
    src: Path
    dst: Path


def default_repo_root() -> Path:
    """Return the repository root inferred from `tools/audio/install_audio.py`."""
    return Path(__file__).resolve().parents[2]


def load_audio_config(repo_root: Path, config_path: Path | None = None) -> dict[str, Any]:
    """Load and return `assets/data/audio_config.json`."""
    cfg_file = config_path if config_path is not None else repo_root / "assets" / "data" / "audio_config.json"
    if not cfg_file.is_file():
        raise FileNotFoundError(f"Audio config not found: {cfg_file}")
    with cfg_file.open("r", encoding="utf-8") as fh:
        data = json.load(fh)
    if not isinstance(data, dict):
        raise ValueError(f"Invalid audio config root type in {cfg_file}")
    return data


def resolve_res_path(repo_root: Path, res_path: str) -> Path:
    """Convert a Godot `res://...` path to a local filesystem Path under `repo_root`."""
    cleaned = res_path.strip()
    if cleaned.startswith("res://"):
        rel = cleaned[len("res://") :].lstrip("/")
        return repo_root / Path(rel)
    return repo_root / Path(cleaned)


def get_supported_extensions(cfg: dict[str, Any]) -> tuple[str, ...]:
    """Return normalized runtime-supported audio extensions from config."""
    raw = cfg.get("supported_extensions", [".ogg", ".mp3", ".wav"])
    exts: list[str] = []
    if isinstance(raw, list):
        for item in raw:
            ext = str(item).strip().lower()
            if not ext:
                continue
            if not ext.startswith("."):
                ext = "." + ext
            if ext not in exts:
                exts.append(ext)
    return tuple(exts) if exts else (".ogg", ".mp3", ".wav")


def list_audio_files(folder: Path, extensions: tuple[str, ...]) -> list[Path]:
    """Return sorted audio files directly inside `folder` matching `extensions`."""
    if not folder.is_dir():
        return []
    ext_set = {e.lower() for e in extensions}
    files = [
        p
        for p in folder.iterdir()
        if p.is_file() and not p.name.startswith(".") and p.suffix.lower() in ext_set
    ]
    files.sort(key=lambda p: p.name.lower())
    return files


def list_subdirs(folder: Path) -> list[Path]:
    """Return sorted non-hidden subdirectories directly inside `folder`."""
    if not folder.is_dir():
        return []
    dirs = [p for p in folder.iterdir() if p.is_dir() and not p.name.startswith(".")]
    dirs.sort(key=lambda p: p.name.lower())
    return dirs


def scan_cues(
    folder: Path,
    configured_cues: dict[str, Any],
    extensions: tuple[str, ...],
) -> tuple[dict[str, dict[str, Any]], dict[str, list[Path]]]:
    """Scan a cue folder (`sfx` or `ui`) for single `<cue>.<ext>` and `<cue>/*.<ext>` variants.

    Returns:
        `(configured_results, unconfigured_extras)` where `configured_results` preserves
        config key order and contains `single_files`, `variant_files`, `all_files`,
        `mode`, and `meta`.
    """
    single_by_cue: dict[str, list[Path]] = {}
    variant_by_cue: dict[str, list[Path]] = {}

    for fp in list_audio_files(folder, extensions):
        single_by_cue.setdefault(fp.stem, []).append(fp)

    for sub in list_subdirs(folder):
        sub_files = list_audio_files(sub, extensions)
        if sub_files:
            variant_by_cue[sub.name] = sub_files

    configured_results: dict[str, dict[str, Any]] = {}
    for cue_id, raw_meta in configured_cues.items():
        singles = single_by_cue.get(cue_id, [])
        variants = variant_by_cue.get(cue_id, [])
        all_files = sorted(singles + variants, key=lambda p: str(p).lower())
        if singles and variants:
            mode = "mixed"
        elif variants:
            mode = "variants"
        elif singles:
            mode = "single"
        else:
            mode = "-"
        meta = raw_meta if isinstance(raw_meta, dict) else {}
        configured_results[cue_id] = {
            "single_files": singles,
            "variant_files": variants,
            "all_files": all_files,
            "mode": mode,
            "meta": meta,
        }

    extras: dict[str, list[Path]] = {}
    discovered_keys = sorted(set(single_by_cue.keys()) | set(variant_by_cue.keys()))
    for cue_id in discovered_keys:
        if cue_id not in configured_cues:
            extras[cue_id] = sorted(
                single_by_cue.get(cue_id, []) + variant_by_cue.get(cue_id, []),
                key=lambda p: str(p).lower(),
            )

    return configured_results, extras


def resolve_ffmpeg(explicit_path: str | None = None) -> str | None:
    """Resolve `ffmpeg` via explicit path, PATH (`shutil.which`), or `imageio_ffmpeg`."""
    if explicit_path:
        candidate = Path(explicit_path).expanduser()
        if candidate.is_file():
            return str(candidate)
        found = shutil.which(explicit_path)
        if found:
            return found
        raise FileNotFoundError(
            f"Explicit --ffmpeg executable not found: {explicit_path!r}"
        )

    which_ffmpeg = shutil.which("ffmpeg")
    if which_ffmpeg:
        return which_ffmpeg

    try:
        import imageio_ffmpeg  # type: ignore[import-not-found]

        exe = imageio_ffmpeg.get_ffmpeg_exe()
        if exe and Path(exe).is_file():
            return str(exe)
    except Exception:
        pass

    return None


def resolve_ffprobe(ffmpeg_exe: str | None) -> str | None:
    """Resolve `ffprobe` next to `ffmpeg_exe` or on PATH."""
    if ffmpeg_exe:
        ffmpeg_path = Path(ffmpeg_exe)
        suffix = ffmpeg_path.suffix
        sibling = ffmpeg_path.with_name(f"ffprobe{suffix}")
        if sibling.is_file():
            return str(sibling)
    return shutil.which("ffprobe")


def probe_duration_sec(src: Path, ffprobe_exe: str | None) -> float | None:
    """Return audio duration in seconds via `ffprobe`, or `None` if unavailable."""
    if not ffprobe_exe or not src.is_file():
        return None
    cmd = [
        ffprobe_exe,
        "-v",
        "error",
        "-show_entries",
        "format=duration",
        "-of",
        "default=noprint_wrappers=1:nokey=1",
        str(src),
    ]
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=15)
        if proc.returncode == 0:
            val = proc.stdout.strip()
            if val:
                dur = float(val)
                if dur > 0.0:
                    return dur
    except (OSError, ValueError, subprocess.SubprocessError):
        return None
    return None


def missing_ffmpeg_message() -> str:
    """Return an actionable installation message when `ffmpeg` cannot be found."""
    return (
        "ffmpeg was not found on PATH (and `imageio_ffmpeg` is not installed).\n"
        "Install ffmpeg on Windows via:\n"
        "    winget install Gyan.FFmpeg\n"
        "(then reopen your terminal, or pass `--ffmpeg <path-to-ffmpeg.exe>`).\n"
        "To copy already-normalized .ogg/.mp3/.wav files without transcoding, pass `--copy-only`."
    )


def format_table(headers: list[str], rows: list[list[str]], right_align: set[int] | None = None) -> str:
    """Render an ASCII table with aligned columns."""
    align_right = right_align or set()
    widths = [len(h) for h in headers]
    for row in rows:
        for i, cell in enumerate(row):
            if len(cell) > widths[i]:
                widths[i] = len(cell)

    def _fmt_row(cells: list[str]) -> str:
        parts = []
        for i, cell in enumerate(cells):
            if i in align_right:
                parts.append(cell.rjust(widths[i]))
            else:
                parts.append(cell.ljust(widths[i]))
        return "  ".join(parts).rstrip()

    lines = [_fmt_row(headers), "  ".join("-" * w for w in widths)]
    for row in rows:
        lines.append(_fmt_row(row))
    return "\n".join(lines)


def _format_num(value: float) -> str:
    """Format floats cleanly without trailing `.0` when integer-valued."""
    if abs(value - round(value)) < 1e-6:
        return str(int(round(value)))
    return f"{value:.3f}".rstrip("0").rstrip(".")


def validate_and_resolve_target(
    cfg: dict[str, Any],
    repo_root: Path,
    kind: str,
    target: str,
) -> tuple[str, Path]:
    """Validate `(kind, target)` against `audio_config.json` and return `(normalized_target, dest_dir)`.

    For `music`, `target` may be a configured pool key (other than bare `sect_theme`)
    or `sects/<sect_key>`.
    For `ambience`, `target` must be a configured ambience pool key.
    For `sfx` and `ui`, `target` must be a configured cue ID.
    """
    cleaned = target.strip().replace("\\", "/").strip("/")
    if not cleaned:
        raise ValueError(f"Empty --target for kind {kind!r}.")

    if kind == "music":
        music_cfg = cfg.get("music", {})
        pools = music_cfg.get("pools", {}) if isinstance(music_cfg, dict) else {}
        sect_root_res = str(music_cfg.get("sect_folder_root", "res://assets/audio/music/sects"))
        sect_root = resolve_res_path(repo_root, sect_root_res)

        if cleaned == "sect_theme":
            raise ValueError(
                "Target 'sect_theme' requires a sect subfolder: use `--target sects/<sect_key>`."
            )
        if cleaned.startswith("sects/"):
            sect_key = cleaned[len("sects/") :]
            if not sect_key or "/" in sect_key or not SECT_KEY_RE.match(sect_key):
                raise ValueError(
                    f"Invalid sect key {sect_key!r} in target {cleaned!r}. "
                    "Use alphanumeric, underscore, or hyphen characters (e.g. `sects/thanh_van_tong`)."
                )
            return f"sects/{sect_key}", sect_root / sect_key

        if cleaned not in pools:
            valid = sorted(k for k in pools.keys() if k != "sect_theme") + ["sects/<sect_key>"]
            raise ValueError(
                f"Unknown music pool {cleaned!r}. Valid targets: {', '.join(valid)}"
            )
        pool_def = pools[cleaned]
        folder_res = str(pool_def.get("folder", f"res://assets/audio/music/{cleaned}"))
        return cleaned, resolve_res_path(repo_root, folder_res)

    if kind == "ambience":
        amb_cfg = cfg.get("ambience", {})
        pools = amb_cfg.get("pools", {}) if isinstance(amb_cfg, dict) else {}
        if cleaned not in pools:
            valid = sorted(pools.keys())
            raise ValueError(
                f"Unknown ambience pool {cleaned!r}. Valid targets: {', '.join(valid)}"
            )
        pool_def = pools[cleaned]
        folder_res = str(pool_def.get("folder", f"res://assets/audio/ambience/{cleaned}"))
        return cleaned, resolve_res_path(repo_root, folder_res)

    if kind in ("sfx", "ui"):
        sec_cfg = cfg.get(kind, {})
        cues = sec_cfg.get("cues", {}) if isinstance(sec_cfg, dict) else {}
        if cleaned not in cues:
            valid = sorted(cues.keys())
            raise ValueError(
                f"Unknown {kind} cue {cleaned!r}. Valid cues ({len(valid)}): {', '.join(valid)}"
            )
        folder_res = str(sec_cfg.get("folder", f"res://assets/audio/{kind}"))
        return cleaned, resolve_res_path(repo_root, folder_res) / cleaned

    raise ValueError(f"Unsupported audio kind: {kind!r}")


def _collect_input_files(path: Path, copy_only: bool, runtime_exts: tuple[str, ...]) -> list[Path]:
    """Collect input audio files from a single file or flat directory."""
    allowed = {e.lower() for e in runtime_exts} if copy_only else TRANSCODE_INPUT_EXTENSIONS
    if path.is_file():
        if path.suffix.lower() not in allowed:
            mode = "copy-only runtime formats" if copy_only else "supported audio formats"
            raise ValueError(
                f"Unsupported file extension {path.suffix!r} for {path} ({mode}: {sorted(allowed)})"
            )
        return [path]
    if path.is_dir():
        files = [
            p
            for p in path.iterdir()
            if p.is_file() and not p.name.startswith(".") and p.suffix.lower() in allowed
        ]
        files.sort(key=lambda p: p.name.lower())
        return files
    raise FileNotFoundError(f"Source path does not exist: {path}")


def _dest_filename(src: Path, copy_only: bool) -> str:
    """Return target filename (preserving extension for `--copy-only`, else `.ogg`)."""
    return src.name if copy_only else f"{src.stem}.ogg"


def collect_structured_jobs(
    src_root: Path,
    cfg: dict[str, Any],
    repo_root: Path,
    copy_only: bool,
    runtime_exts: tuple[str, ...],
) -> list[InstallJob]:
    """Discover install jobs from a structured directory mirroring `assets/audio/`."""
    if not src_root.is_dir():
        raise ValueError(
            f"Structured install expects a directory at --src ({src_root}), "
            "or specify `--kind` and `--target` for a single file."
        )

    effective_root = src_root
    top_kinds = {"music", "ambience", "sfx", "ui"}
    present = {d.name for d in list_subdirs(effective_root) if d.name in top_kinds}
    if not present and (src_root / "assets" / "audio").is_dir():
        candidate = src_root / "assets" / "audio"
        present = {d.name for d in list_subdirs(candidate) if d.name in top_kinds}
        if present:
            effective_root = candidate

    if not present:
        raise ValueError(
            f"Directory {src_root} contains none of {sorted(top_kinds)}. "
            "Provide a structured directory mirroring `music/`, `ambience/`, `sfx/`, `ui/`, "
            "or pass `--kind <kind> --target <pool_or_cue_id>`."
        )

    jobs: list[InstallJob] = []

    # 1. Music pools (including music/sects/<sect_key>/)
    music_dir = effective_root / "music"
    if music_dir.is_dir():
        for sub in list_subdirs(music_dir):
            if sub.name == "sects":
                for sect_dir in list_subdirs(sub):
                    norm_target, dst_dir = validate_and_resolve_target(
                        cfg, repo_root, "music", f"sects/{sect_dir.name}"
                    )
                    for fp in _collect_input_files(sect_dir, copy_only, runtime_exts):
                        jobs.append(
                            InstallJob(
                                kind="music",
                                target=norm_target,
                                src=fp,
                                dst=dst_dir / _dest_filename(fp, copy_only),
                            )
                        )
            else:
                norm_target, dst_dir = validate_and_resolve_target(cfg, repo_root, "music", sub.name)
                for fp in _collect_input_files(sub, copy_only, runtime_exts):
                    jobs.append(
                        InstallJob(
                            kind="music",
                            target=norm_target,
                            src=fp,
                            dst=dst_dir / _dest_filename(fp, copy_only),
                        )
                    )

    # 2. Ambience pools
    amb_dir = effective_root / "ambience"
    if amb_dir.is_dir():
        for sub in list_subdirs(amb_dir):
            norm_target, dst_dir = validate_and_resolve_target(cfg, repo_root, "ambience", sub.name)
            for fp in _collect_input_files(sub, copy_only, runtime_exts):
                jobs.append(
                    InstallJob(
                        kind="ambience",
                        target=norm_target,
                        src=fp,
                        dst=dst_dir / _dest_filename(fp, copy_only),
                    )
                )

    # 3. SFX & UI cues (supports both <kind>/<cue_id>/* and single <kind>/<cue_id>.<ext>)
    for kind in ("sfx", "ui"):
        kind_dir = effective_root / kind
        if not kind_dir.is_dir():
            continue
        sec_cfg = cfg.get(kind, {})
        base_dst = resolve_res_path(repo_root, str(sec_cfg.get("folder", f"res://assets/audio/{kind}")))

        for fp in _collect_input_files(kind_dir, copy_only, runtime_exts):
            norm_target, _ = validate_and_resolve_target(cfg, repo_root, kind, fp.stem)
            dst_name = fp.name if copy_only else f"{norm_target}.ogg"
            jobs.append(InstallJob(kind=kind, target=norm_target, src=fp, dst=base_dst / dst_name))

        for sub in list_subdirs(kind_dir):
            norm_target, dst_dir = validate_and_resolve_target(cfg, repo_root, kind, sub.name)
            for fp in _collect_input_files(sub, copy_only, runtime_exts):
                jobs.append(
                    InstallJob(
                        kind=kind,
                        target=norm_target,
                        src=fp,
                        dst=dst_dir / _dest_filename(fp, copy_only),
                    )
                )

    return jobs


def collect_targeted_jobs(
    src_path: Path,
    kind: str,
    target: str,
    cfg: dict[str, Any],
    repo_root: Path,
    copy_only: bool,
    runtime_exts: tuple[str, ...],
    single_file: bool,
) -> list[InstallJob]:
    """Build install jobs for `--kind <kind> --target <target> --src <file_or_dir>`."""
    norm_target, dst_dir = validate_and_resolve_target(cfg, repo_root, kind, target)
    inputs = _collect_input_files(src_path, copy_only, runtime_exts)
    if not inputs:
        return []

    if single_file and kind in ("sfx", "ui"):
        if len(inputs) != 1:
            raise ValueError("--single-file can only be used when --src resolves to exactly 1 audio file.")
        fp = inputs[0]
        ext = fp.suffix.lower() if copy_only else ".ogg"
        return [InstallJob(kind=kind, target=norm_target, src=fp, dst=dst_dir.parent / f"{norm_target}{ext}")]

    return [
        InstallJob(kind=kind, target=norm_target, src=fp, dst=dst_dir / _dest_filename(fp, copy_only))
        for fp in inputs
    ]


def build_ffmpeg_command(
    ffmpeg_exe: str,
    job: InstallJob,
    *,
    lufs: float,
    true_peak: float,
    lra: float,
    vorbis_quality: float,
    loop_fade_sec: float,
    trim_silence: bool,
    fade_ms: float,
    overwrite: bool,
    ffprobe_exe: str | None,
) -> list[str]:
    """Construct the exact `ffmpeg` normalization command for an `InstallJob`."""
    loudnorm = f"loudnorm=I={_format_num(lufs)}:TP={_format_num(true_peak)}:LRA={_format_num(lra)}"
    cmd: list[str] = [
        ffmpeg_exe,
        "-hide_banner",
        "-loglevel",
        "error",
        "-y" if overwrite else "-n",
        "-i",
        str(job.src),
        "-vn",
    ]

    if job.kind == "ambience" and loop_fade_sec > 0.0:
        dur = probe_duration_sec(job.src, ffprobe_exe)
        if dur is not None and dur > loop_fade_sec * 2.5:
            split_at = dur - loop_fade_sec
            fg = (
                f"[0:a]asplit=2[a][b];"
                f"[a]atrim=start={split_at:.4f}:end={dur:.4f},asetpts=PTS-STARTPTS[tail];"
                f"[b]atrim=start=0:end={split_at:.4f},asetpts=PTS-STARTPTS[body];"
                f"[tail][body]acrossfade=d={loop_fade_sec:.4f}:c1=tri:c2=tri,"
                f"{loudnorm}[out]"
            )
            cmd.extend(["-filter_complex", fg, "-map", "[out]"])
        else:
            # Safe fallback when duration is unavailable or clip is short.
            fade_d = min(loop_fade_sec, (dur / 4.0) if dur else loop_fade_sec)
            af = (
                f"afade=t=in:st=0:d={fade_d:.4f},"
                f"areverse,afade=t=in:st=0:d={fade_d:.4f},areverse,"
                f"{loudnorm}"
            )
            cmd.extend(["-af", af])
    else:
        filters: list[str] = []
        if trim_silence:
            # Trim leading and trailing silence below -50 dB while preserving 10 ms attack/tail margin.
            trim = "silenceremove=start_periods=1:start_silence=0.01:start_threshold=-50dB"
            filters.extend([trim, "areverse", trim, "areverse"])
        if job.kind in ("sfx", "ui") and fade_ms > 0.0:
            fade_s = fade_ms / 1000.0
            filters.extend(
                [
                    f"afade=t=in:st=0:d={fade_s:.4f}",
                    "areverse",
                    f"afade=t=in:st=0:d={fade_s:.4f}",
                    "areverse",
                ]
            )
        filters.append(loudnorm)
        cmd.extend(["-af", ",".join(filters)])

    cmd.extend(["-c:a", "libvorbis", "-q:a", _format_num(vorbis_quality), str(job.dst)])
    return cmd


def cmd_status(args: argparse.Namespace) -> int:
    """Execute the `status` subcommand and print audio coverage tables."""
    repo_root = Path(args.repo_root).resolve() if args.repo_root else default_repo_root()
    cfg_path = Path(args.config).resolve() if args.config else None
    cfg = load_audio_config(repo_root, cfg_path)
    exts = get_supported_extensions(cfg)

    # --- Music ---
    music_cfg = cfg.get("music", {}) if isinstance(cfg.get("music"), dict) else {}
    music_pools_cfg = music_cfg.get("pools", {}) if isinstance(music_cfg.get("pools"), dict) else {}
    sect_root = resolve_res_path(
        repo_root, str(music_cfg.get("sect_folder_root", "res://assets/audio/music/sects"))
    )

    sorted_music_pools = sorted(
        music_pools_cfg.items(),
        key=lambda kv: (-int(kv[1].get("priority", 0)) if isinstance(kv[1], dict) else 0, kv[0]),
    )

    music_rows: list[list[str]] = []
    music_json: dict[str, Any] = {}
    music_populated = 0
    music_total_tracks = 0
    sect_subfolders_populated = 0

    for pool_id, raw_def in sorted_music_pools:
        pdef = raw_def if isinstance(raw_def, dict) else {}
        priority = str(pdef.get("priority", 0))
        interrupts = "yes" if pdef.get("interrupts", False) else "no"
        folder_res = str(pdef.get("folder", f"res://assets/audio/music/{pool_id}"))
        folder = resolve_res_path(repo_root, folder_res)

        if pool_id == "sect_theme":
            sect_dirs = list_subdirs(sect_root)
            sect_map: dict[str, list[Path]] = {}
            sect_total = 0
            for sdir in sect_dirs:
                sfiles = list_audio_files(sdir, exts)
                sect_map[sdir.name] = sfiles
                sect_total += len(sfiles)
                if sfiles:
                    sect_subfolders_populated += 1
            if sect_total > 0:
                music_populated += 1
            music_total_tracks += sect_total
            status_str = f"OK ({sect_subfolders_populated} sects)" if sect_total > 0 else "EMPTY"
            music_rows.append(
                [pool_id, priority, interrupts, str(sect_total), status_str, folder_res + "/<sect_key>/"]
            )
            for skey, sfiles in sect_map.items():
                music_rows.append(
                    [
                        f"  sects/{skey}",
                        priority,
                        interrupts,
                        str(len(sfiles)),
                        "OK" if sfiles else "EMPTY",
                        f"res://assets/audio/music/sects/{skey}",
                    ]
                )
            music_json[pool_id] = {
                "priority": int(pdef.get("priority", 0)),
                "interrupts": bool(pdef.get("interrupts", False)),
                "folder": folder_res,
                "count": sect_total,
                "sects": {k: [f.name for f in v] for k, v in sect_map.items()},
            }
        else:
            files = list_audio_files(folder, exts)
            if files:
                music_populated += 1
            music_total_tracks += len(files)
            music_rows.append(
                [pool_id, priority, interrupts, str(len(files)), "OK" if files else "EMPTY", folder_res]
            )
            if args.verbose and files:
                for f in files:
                    music_rows.append([f"    {f.name}", "", "", "", "", ""])
            music_json[pool_id] = {
                "priority": int(pdef.get("priority", 0)),
                "interrupts": bool(pdef.get("interrupts", False)),
                "folder": folder_res,
                "count": len(files),
                "files": [f.name for f in files],
            }

    # --- Ambience ---
    amb_cfg = cfg.get("ambience", {}) if isinstance(cfg.get("ambience"), dict) else {}
    amb_pools_cfg = amb_cfg.get("pools", {}) if isinstance(amb_cfg.get("pools"), dict) else {}
    amb_rows: list[list[str]] = []
    amb_json: dict[str, Any] = {}
    amb_populated = 0
    amb_total_files = 0

    for pool_id, raw_def in amb_pools_cfg.items():
        pdef = raw_def if isinstance(raw_def, dict) else {}
        folder_res = str(pdef.get("folder", f"res://assets/audio/ambience/{pool_id}"))
        folder = resolve_res_path(repo_root, folder_res)
        files = list_audio_files(folder, exts)
        if files:
            amb_populated += 1
        amb_total_files += len(files)
        amb_rows.append([pool_id, str(len(files)), "OK" if files else "EMPTY", folder_res])
        if args.verbose and files:
            for f in files:
                amb_rows.append([f"    {f.name}", "", "", ""])
        amb_json[pool_id] = {
            "folder": folder_res,
            "count": len(files),
            "files": [f.name for f in files],
        }

    # --- Gameplay SFX & UI ---
    def _build_cue_section(section_key: str) -> tuple[list[list[str]], dict[str, Any], int, int, int]:
        sec_cfg = cfg.get(section_key, {}) if isinstance(cfg.get(section_key), dict) else {}
        folder_res = str(sec_cfg.get("folder", f"res://assets/audio/{section_key}"))
        folder = resolve_res_path(repo_root, folder_res)
        cues_cfg = sec_cfg.get("cues", {}) if isinstance(sec_cfg.get("cues"), dict) else {}
        results, extras = scan_cues(folder, cues_cfg, exts)

        rows: list[list[str]] = []
        json_out: dict[str, Any] = {"folder": folder_res, "cues": {}, "unconfigured": {}}
        covered = 0
        total_files = 0
        for cue_id, info in results.items():
            count = len(info["all_files"])
            if count > 0:
                covered += 1
            total_files += count
            meta = info["meta"]
            vol = float(meta.get("volume_db", 0.0))
            jitter = float(meta.get("pitch_jitter", 0.0))
            rows.append(
                [
                    cue_id,
                    info["mode"],
                    str(count),
                    f"{vol:+.1f} dB",
                    f"{jitter:.2f}",
                    "OK" if count > 0 else "MISSING",
                ]
            )
            if args.verbose and info["all_files"]:
                for fp in info["all_files"]:
                    rel = fp.relative_to(folder).as_posix()
                    rows.append([f"    {rel}", "", "", "", "", ""])
            json_out["cues"][cue_id] = {
                "mode": info["mode"],
                "count": count,
                "volume_db": vol,
                "pitch_jitter": jitter,
                "files": [fp.relative_to(folder).as_posix() for fp in info["all_files"]],
            }
        for extra_id, files in extras.items():
            rows.append(
                [
                    f"{extra_id}*",
                    "extra",
                    str(len(files)),
                    "-",
                    "-",
                    "UNCONFIGURED",
                ]
            )
            json_out["unconfigured"][extra_id] = [fp.relative_to(folder).as_posix() for fp in files]
        return rows, json_out, covered, len(results), total_files

    sfx_rows, sfx_json, sfx_covered, sfx_total, sfx_files = _build_cue_section("sfx")
    ui_rows, ui_json, ui_covered, ui_total, ui_files = _build_cue_section("ui")

    ffmpeg_exe = resolve_ffmpeg(args.ffmpeg) if hasattr(args, "ffmpeg") else resolve_ffmpeg(None)

    if args.json:
        payload = {
            "config": str((cfg_path or (repo_root / "assets" / "data" / "audio_config.json")).as_posix()),
            "supported_extensions": list(exts),
            "ffmpeg": ffmpeg_exe,
            "summary": {
                "music_pools_populated": music_populated,
                "music_pools_total": len(sorted_music_pools),
                "music_tracks": music_total_tracks,
                "sect_themes_populated": sect_subfolders_populated,
                "ambience_pools_populated": amb_populated,
                "ambience_pools_total": len(amb_pools_cfg),
                "ambience_files": amb_total_files,
                "sfx_cues_covered": sfx_covered,
                "sfx_cues_total": sfx_total,
                "sfx_files": sfx_files,
                "ui_cues_covered": ui_covered,
                "ui_cues_total": ui_total,
                "ui_files": ui_files,
            },
            "music": music_json,
            "ambience": amb_json,
            "sfx": sfx_json,
            "ui": ui_json,
        }
        print(json.dumps(payload, indent=2))
        return 0

    print("=== Audio Coverage Report ===")
    print(f"Config:     {(cfg_path or (repo_root / 'assets' / 'data' / 'audio_config.json'))}")
    print(f"Extensions: {', '.join(exts)}")
    print(f"ffmpeg:     {ffmpeg_exe if ffmpeg_exe else 'NOT FOUND (install via: winget install Gyan.FFmpeg)'}")
    print()

    print(f"[Music Pools] ({music_populated}/{len(sorted_music_pools)} pools populated, {music_total_tracks} tracks)")
    print(
        format_table(
            ["Pool", "Prio", "Int", "Files", "Status", "Folder"],
            music_rows,
            right_align={1, 3},
        )
    )
    print()

    print(f"[Ambience Pools] ({amb_populated}/{len(amb_pools_cfg)} pools populated, {amb_total_files} files)")
    print(format_table(["Pool", "Files", "Status", "Folder"], amb_rows, right_align={1}))
    print()

    print(f"[Gameplay SFX Cues] ({sfx_covered}/{sfx_total} cues covered, {sfx_files} files)")
    print(
        format_table(
            ["Cue ID", "Layout", "Files", "Vol", "Jitter", "Status"],
            sfx_rows,
            right_align={2, 3, 4},
        )
    )
    print()

    print(f"[UI Cues] ({ui_covered}/{ui_total} cues covered, {ui_files} files)")
    print(
        format_table(
            ["Cue ID", "Layout", "Files", "Vol", "Jitter", "Status"],
            ui_rows,
            right_align={2, 3, 4},
        )
    )
    return 0


def cmd_install(args: argparse.Namespace) -> int:
    """Execute the `install` subcommand to normalize or copy audio assets into `assets/audio/`."""
    repo_root = Path(args.repo_root).resolve() if args.repo_root else default_repo_root()
    cfg_path = Path(args.config).resolve() if args.config else None
    cfg = load_audio_config(repo_root, cfg_path)
    runtime_exts = get_supported_extensions(cfg)

    src_path = Path(args.src).expanduser().resolve()
    if bool(args.kind) != bool(args.target):
        raise ValueError("`--kind` and `--target` must be provided together (or both omitted for structured mode).")

    if args.kind:
        jobs = collect_targeted_jobs(
            src_path=src_path,
            kind=args.kind,
            target=args.target,
            cfg=cfg,
            repo_root=repo_root,
            copy_only=args.copy_only,
            runtime_exts=runtime_exts,
            single_file=args.single_file,
        )
    else:
        if args.single_file:
            raise ValueError("`--single-file` requires `--kind sfx|ui --target <cue_id>`.")
        jobs = collect_structured_jobs(
            src_root=src_path,
            cfg=cfg,
            repo_root=repo_root,
            copy_only=args.copy_only,
            runtime_exts=runtime_exts,
        )

    if not jobs:
        print(f"No matching audio files found under {src_path}.")
        return 0

    ffmpeg_exe: str | None = None
    ffprobe_exe: str | None = None
    if not args.copy_only:
        ffmpeg_exe = resolve_ffmpeg(args.ffmpeg)
        if not ffmpeg_exe:
            if args.dry_run:
                print(f"[WARN] {missing_ffmpeg_message()}\n")
                ffmpeg_exe = "ffmpeg"
            else:
                print(f"Error: {missing_ffmpeg_message()}", file=sys.stderr)
                return 2
        else:
            ffprobe_exe = resolve_ffprobe(ffmpeg_exe)

    installed = 0
    skipped = 0
    failed = 0

    for job in jobs:
        exists = job.dst.exists()
        if exists and not args.overwrite:
            print(f"[SKIP] Exists (pass --overwrite to replace): {job.dst}")
            skipped += 1
            continue

        lufs = args.lufs if args.lufs is not None else DEFAULT_LUFS[job.kind]
        trim_silence = (
            args.trim_silence
            if args.trim_silence is not None
            else (job.kind in ("sfx", "ui"))
        )

        if args.copy_only:
            action = "DRY-RUN COPY" if args.dry_run else "COPY"
            print(f"[{action}] ({job.kind}/{job.target}) {job.src} -> {job.dst}")
            if not args.dry_run:
                job.dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(job.src, job.dst)
            installed += 1
            continue

        assert ffmpeg_exe is not None
        cmd = build_ffmpeg_command(
            ffmpeg_exe=ffmpeg_exe,
            job=job,
            lufs=lufs,
            true_peak=args.true_peak,
            lra=args.lra,
            vorbis_quality=args.vorbis_quality,
            loop_fade_sec=args.loop_fade_sec,
            trim_silence=trim_silence,
            fade_ms=args.fade_ms,
            overwrite=args.overwrite,
            ffprobe_exe=ffprobe_exe,
        )

        if args.dry_run:
            print(f"[DRY-RUN] ({job.kind}/{job.target}) {job.src} -> {job.dst}")
            print("  " + " ".join(shlex.quote(part) for part in cmd))
            installed += 1
            continue

        job.dst.parent.mkdir(parents=True, exist_ok=True)
        # Write via a temporary sibling file so a failed ffmpeg run never leaves a corrupt destination
        # or deletes an existing file prematurely.
        tmp_dst = job.dst.with_name(f".{job.dst.stem}.tmp{job.dst.suffix}")
        run_cmd = cmd[:-1] + [str(tmp_dst)]
        if "-n" in run_cmd:
            run_cmd[run_cmd.index("-n")] = "-y"

        print(f"[INSTALL] ({job.kind}/{job.target}) {job.src.name} -> {job.dst}")
        try:
            proc = subprocess.run(run_cmd, capture_output=True, text=True, check=False)
            if proc.returncode != 0 or not tmp_dst.is_file() or tmp_dst.stat().st_size == 0:
                if tmp_dst.exists():
                    tmp_dst.unlink(missing_ok=True)
                err_msg = proc.stderr.strip() or f"ffmpeg exited with code {proc.returncode}"
                print(f"[FAIL] {job.src}: {err_msg}", file=sys.stderr)
                failed += 1
                continue
            if args.overwrite:
                tmp_dst.replace(job.dst)
            else:
                if job.dst.exists():
                    tmp_dst.unlink(missing_ok=True)
                    print(f"[SKIP] Destination appeared concurrently: {job.dst}")
                    skipped += 1
                    continue
                tmp_dst.rename(job.dst)
            installed += 1
        except OSError as exc:
            tmp_dst.unlink(missing_ok=True)
            print(f"[FAIL] {job.src}: {exc}", file=sys.stderr)
            failed += 1

    mode_label = "Dry-run complete" if args.dry_run else "Install complete"
    print(f"\n{mode_label}: {installed} planned/installed, {skipped} skipped, {failed} failed.")
    return 1 if failed > 0 else 0


def resolve_gemini_api_key() -> str:
    """Resolve `GEMINI_API_KEY` from `os.environ` or Windows registry (`HKCU\\Environment`)."""
    env_val = os.environ.get("GEMINI_API_KEY", "").strip()
    if env_val:
        return env_val

    try:
        import winreg  # type: ignore[import-not-found]

        hives = (
            (winreg.HKEY_CURRENT_USER, r"Environment"),
            (winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
        )
        for hive, subkey in hives:
            try:
                with winreg.OpenKey(hive, subkey) as kh:
                    val, _ = winreg.QueryValueEx(kh, "GEMINI_API_KEY")
                    if isinstance(val, str) and val.strip():
                        return val.strip()
            except OSError:
                continue
    except ImportError:
        pass

    raise RuntimeError(
        "GEMINI_API_KEY was not found in environment variables or Windows HKCU\\Environment."
    )


def _extract_interaction_audio(interaction: Any) -> tuple[bytes, str, str]:
    """Extract `(audio_bytes, mime_type, text_notes)` from a Gemini Lyria interaction response."""
    text_parts: list[str] = []
    out_text = getattr(interaction, "output_text", None)
    if isinstance(out_text, str) and out_text.strip():
        text_parts.append(out_text.strip())

    # Preferred SDK accessor: `interaction.output_audio`
    out_audio = getattr(interaction, "output_audio", None)
    if out_audio is not None:
        raw_data = getattr(out_audio, "data", None)
        mime = str(getattr(out_audio, "mime_type", None) or "audio/mpeg")
        if isinstance(raw_data, (bytes, bytearray)) and raw_data:
            return bytes(raw_data), mime, "\n".join(text_parts)
        if isinstance(raw_data, str) and raw_data.strip():
            return base64.b64decode(raw_data), mime, "\n".join(text_parts)

    # Fallback: scan `interaction.outputs` blocks
    outputs = getattr(interaction, "outputs", None) or []
    audio_bytes: bytes | None = None
    audio_mime = "audio/mpeg"
    for item in outputs:
        itype = str(getattr(item, "type", "")).lower()
        mime = str(getattr(item, "mime_type", "") or "")
        text = getattr(item, "text", None)
        if isinstance(text, str) and text.strip() and text.strip() not in text_parts:
            text_parts.append(text.strip())
        if audio_bytes is None and (itype == "audio" or mime.startswith("audio/")):
            raw_data = getattr(item, "data", None)
            if isinstance(raw_data, (bytes, bytearray)) and raw_data:
                audio_bytes = bytes(raw_data)
                audio_mime = mime or "audio/mpeg"
            elif isinstance(raw_data, str) and raw_data.strip():
                audio_bytes = base64.b64decode(raw_data)
                audio_mime = mime or "audio/mpeg"

    if audio_bytes is None:
        raise RuntimeError(
            "Gemini Lyria interaction returned no audio payload. "
            f"Outputs received: {type(outputs).__name__} (len={len(outputs) if hasattr(outputs, '__len__') else 'n/a'})."
        )

    return audio_bytes, audio_mime, "\n".join(text_parts)


def cmd_generate_lyria(args: argparse.Namespace) -> int:
    """Execute `generate-lyria` with mandatory `--confirm-spend` guard and staging-only output."""
    repo_root = Path(args.repo_root).resolve() if args.repo_root else default_repo_root()
    cfg_path = Path(args.config).resolve() if args.config else None
    cfg = load_audio_config(repo_root, cfg_path)

    norm_pool, _ = validate_and_resolve_target(cfg, repo_root, "music", args.pool)

    count = int(args.count)
    if count < 1:
        raise ValueError("--count must be >= 1.")

    model = args.model.strip()
    unit_cost = LYRIA_MODEL_COSTS_USD.get(model, 0.08)
    est_total = unit_cost * count

    staging_base = (
        Path(args.staging_dir).expanduser().resolve()
        if args.staging_dir
        else repo_root / "build" / "audio-staging"
    )
    staging_pool_dir = staging_base / Path(norm_pool)

    # Hard safety invariant: generate-lyria must NEVER write directly into assets/audio/.
    assets_audio_dir = (repo_root / "assets" / "audio").resolve()
    try:
        staging_pool_dir.resolve().relative_to(assets_audio_dir)
        raise ValueError(
            f"Refusing to write Lyria staging output inside assets/audio/: {staging_pool_dir}"
        )
    except ValueError as exc:
        if "Refusing to write" in str(exc):
            raise

    if not args.confirm_spend:
        print("=== Lyria API Cost Guard (Dry Check — 0 API Calls Made) ===")
        print(f"Model:          {model} (~${unit_cost:.2f}/track)")
        print(f"Tracks:         {count}")
        print(f"Estimated cost: ~${est_total:.2f} USD")
        print(f"Pool:           {norm_pool}")
        print(f"Staging dir:    {staging_pool_dir}")
        print(f"Prompt:         {args.prompt}")
        print()
        print("No API call was made. Re-run with `--confirm-spend` to generate into staging.")
        return 0

    api_key = resolve_gemini_api_key()
    try:
        from google import genai  # type: ignore[import-not-found]
    except ImportError as exc:
        raise RuntimeError(
            "The `google-genai` package is required for `generate-lyria`. "
            "Install it with: pip install google-genai"
        ) from exc

    staging_pool_dir.mkdir(parents=True, exist_ok=True)
    client = genai.Client(api_key=api_key)

    slug_base = args.name.strip() if args.name else norm_pool.replace("/", "_")
    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%d_%H%M%S")

    for idx in range(1, count + 1):
        print(f"[LYRIA {idx}/{count}] Calling {model} for pool `{norm_pool}` (~${unit_cost:.2f})...")
        interaction = client.interactions.create(
            model=model,
            input=args.prompt,
        )
        audio_bytes, mime_type, text_notes = _extract_interaction_audio(interaction)
        ext = MIME_TO_EXT.get(mime_type.lower().split(";")[0].strip(), ".mp3")
        stem = f"{slug_base}_{stamp}_{idx:02d}"
        audio_path = staging_pool_dir / f"{stem}{ext}"
        meta_path = staging_pool_dir / f"{stem}.json"

        audio_path.write_bytes(audio_bytes)
        metadata = {
            "pool": norm_pool,
            "model": model,
            "prompt": args.prompt,
            "estimated_cost_usd": unit_cost,
            "generated_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
            "interaction_id": str(getattr(interaction, "id", "") or ""),
            "mime_type": mime_type,
            "file": audio_path.name,
            "bytes": len(audio_bytes),
            "output_text": text_notes,
            "install_hint": (
                f"python -I tools/audio/install_audio.py install "
                f"--kind music --target {norm_pool} --src {audio_path}"
            ),
        }
        meta_path.write_text(json.dumps(metadata, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"  Saved audio:    {audio_path} ({len(audio_bytes):,} bytes)")
        print(f"  Saved metadata: {meta_path}")
        if text_notes:
            first_line = text_notes.splitlines()[0][:120]
            print(f"  Output text:    {first_line}")

    print(
        "\nStaging complete. Review the files above, then promote approved tracks via:\n"
        f"  python -I tools/audio/install_audio.py install --kind music --target {norm_pool} --src <approved_file>"
    )
    return 0


def build_parser() -> argparse.ArgumentParser:
    """Create the CLI argument parser for `install_audio.py`."""
    parser = argparse.ArgumentParser(
        prog="install_audio.py",
        description="Inspect, normalize/install, and optionally stage Lyria audio for Ten Thousand Daos.",
    )
    parser.add_argument(
        "--repo-root",
        default=None,
        help="Override repository root (defaults to two directories above this script).",
    )
    parser.add_argument(
        "--config",
        default=None,
        help="Override path to `assets/data/audio_config.json`.",
    )

    subparsers = parser.add_subparsers(dest="command", required=True)

    # --- status ---
    p_status = subparsers.add_parser(
        "status",
        help="Scan assets/audio/ against audio_config.json and print coverage tables.",
    )
    p_status.add_argument(
        "--json",
        action="store_true",
        help="Emit machine-readable JSON instead of ASCII tables.",
    )
    p_status.add_argument(
        "-v",
        "--verbose",
        action="store_true",
        help="List individual audio files beneath populated pools/cues.",
    )
    p_status.add_argument(
        "--ffmpeg",
        default=None,
        help="Explicit ffmpeg executable path to check.",
    )
    p_status.set_defaults(func=cmd_status)

    # --- install ---
    p_install = subparsers.add_parser(
        "install",
        help="Normalize (ffmpeg -> .ogg libvorbis -q:a 5) or copy audio files into assets/audio/.",
    )
    p_install.add_argument(
        "--src",
        required=True,
        help="Structured folder mirroring music/ambience/sfx/ui, OR a file/folder with --kind and --target.",
    )
    p_install.add_argument(
        "--kind",
        choices=("music", "ambience", "sfx", "ui"),
        default=None,
        help="Audio category (required with --target for single-file/folder installs).",
    )
    p_install.add_argument(
        "--target",
        default=None,
        help="Pool ID (e.g. map_peace, sects/<sect_key>, map_default) or cue ID (e.g. combat_hit).",
    )
    p_install.add_argument(
        "--single-file",
        action="store_true",
        help="For targeted sfx/ui single-file installs, write `<cue_id>.ogg` instead of `<cue_id>/<stem>.ogg`.",
    )
    p_install.add_argument(
        "--lufs",
        type=float,
        default=None,
        help="Override integrated loudness target in LUFS (defaults: music -18, ambience -20, sfx/ui -16).",
    )
    p_install.add_argument(
        "--true-peak",
        type=float,
        default=DEFAULT_TRUE_PEAK_DBTP,
        help=f"True-peak ceiling in dBTP (default: {DEFAULT_TRUE_PEAK_DBTP}).",
    )
    p_install.add_argument(
        "--lra",
        type=float,
        default=DEFAULT_LRA,
        help=f"Loudness range target for loudnorm (default: {DEFAULT_LRA}).",
    )
    p_install.add_argument(
        "--vorbis-quality",
        type=float,
        default=DEFAULT_VORBIS_QUALITY,
        help=f"libvorbis -q:a quality (default: {DEFAULT_VORBIS_QUALITY}).",
    )
    p_install.add_argument(
        "--loop-fade-sec",
        type=float,
        default=DEFAULT_LOOP_FADE_SEC,
        help=f"Ambience seamless loop crossfade duration in seconds; 0 disables (default: {DEFAULT_LOOP_FADE_SEC}).",
    )
    trim_group = p_install.add_mutually_exclusive_group()
    trim_group.add_argument(
        "--trim-silence",
        dest="trim_silence",
        action="store_true",
        default=None,
        help="Force leading/trailing silence trimming via silenceremove (default: on for sfx/ui, off for music/ambience).",
    )
    trim_group.add_argument(
        "--no-trim-silence",
        dest="trim_silence",
        action="store_false",
        help="Disable silence trimming even for sfx/ui.",
    )
    p_install.add_argument(
        "--fade-ms",
        type=float,
        default=DEFAULT_SFX_FADE_MS,
        help=f"Micro fade-in/out duration in milliseconds for sfx/ui click prevention; 0 disables (default: {DEFAULT_SFX_FADE_MS}).",
    )
    p_install.add_argument(
        "--dry-run",
        action="store_true",
        help="Print planned destinations and ffmpeg commands without touching disk.",
    )
    p_install.add_argument(
        "--copy-only",
        action="store_true",
        help="Copy files directly without calling ffmpeg.",
    )
    p_install.add_argument(
        "--overwrite",
        action="store_true",
        help="Overwrite existing destination files (default: skip existing files safely).",
    )
    p_install.add_argument(
        "--ffmpeg",
        default=None,
        help="Explicit path to ffmpeg executable.",
    )
    p_install.set_defaults(func=cmd_install)

    # --- generate-lyria ---
    p_lyria = subparsers.add_parser(
        "generate-lyria",
        help="Headless Gemini Lyria API fallback writing to gitignored build/audio-staging/<pool>/.",
    )
    p_lyria.add_argument(
        "--pool",
        required=True,
        help="Target music pool ID (e.g. map_peace, war, sects/<sect_key>).",
    )
    p_lyria.add_argument(
        "--prompt",
        required=True,
        help="Text prompt describing the instrumental piece.",
    )
    p_lyria.add_argument(
        "--model",
        default=DEFAULT_LYRIA_MODEL,
        help=f"Lyria model ID (default: {DEFAULT_LYRIA_MODEL}, ~$0.08/track; or lyria-3-clip-preview, ~$0.04/clip).",
    )
    p_lyria.add_argument(
        "--count",
        type=int,
        default=1,
        help="Number of tracks to generate (default: 1).",
    )
    p_lyria.add_argument(
        "--name",
        default=None,
        help="Optional filename prefix inside staging folder.",
    )
    p_lyria.add_argument(
        "--staging-dir",
        default=None,
        help="Override staging directory (default: build/audio-staging; never inside assets/audio/).",
    )
    p_lyria.add_argument(
        "--confirm-spend",
        action="store_true",
        help="Required to actually invoke the paid Gemini Lyria API. Without it, prints cost estimate and exits 0.",
    )
    p_lyria.set_defaults(func=cmd_generate_lyria)

    return parser


def main(argv: list[str] | None = None) -> int:
    """CLI entry point."""
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        return int(args.func(args))
    except (FileNotFoundError, ValueError, RuntimeError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
