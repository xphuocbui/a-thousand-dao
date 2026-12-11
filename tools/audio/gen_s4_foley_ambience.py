#!/usr/bin/env python3
"""Stage 4 Wave 1 (`MP-37` / `SJ-07` + `SJ-11`): Bespoke Xianxia Foley & Contextual Ambience Generator.

Generates, normalizes, installs, and verifies 14 ElevenLabs Creator (`eleven_text_to_sound_v2`,
`mp3_44100_192`) audio assets:

  1. 10 Bespoke Xianxia Foley SFX (`assets/audio/sfx/sfx_*.ogg`):
     - Crisp 1.0–2.4 s clips (`prompt_influence=0.45`).
     - Normalized via `ffmpeg` to `-16 LUFS` integrated, `-1.5 dBTP` true peak, `44.1 kHz`
       OGG Vorbis (`libvorbis -q:a 5`) with gentle silence trim + `10 ms` micro-fades.
  2. 4 Seamless 22 s Contextual Ambience Loops
     (`assets/audio/ambience/{abode_sanctum,market_auction,tribulation_storm,winter_peaks}/*_01.ogg`):
     - Requested with `duration_seconds=22.0`, `loop=true`, `prompt_influence=0.35`.
     - Crossfade-looped (`35 ms` wrap-around seam, NO silence trim) and two-pass linear
       normalized via `ffmpeg` to `-26 LUFS` integrated, `-2.0 dBTP` true peak, `LRA=7`,
       `44.1 kHz` stereo OGG Vorbis (`libvorbis -q:a 5`).

Safety & Credit Guardrails:
  - Enforces HARD_CREDIT_CAP <= 6,000 credits.
  - Caches every raw `.mp3` under gitignored `build/audio-s4-foley/raw/` before normalizing
    so retries/resumes never double-bill.
  - Queries `GET /v1/user/subscription` before & after live spend.
  - Reads `ELEVENLABS_API_KEY` from `os.environ` (with Windows registry fallback) and NEVER
    prints or logs the key.

Usage (from repo root):
  python -I tools/audio/gen_s4_foley_ambience.py --plan
  python -I tools/audio/gen_s4_foley_ambience.py --confirm-spend --workers 4
  python -I tools/audio/gen_s4_foley_ambience.py --verify-only
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import datetime as dt
import importlib.util
import json
import os
import re
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
INSTALL_AUDIO_PY = REPO_ROOT / "tools" / "audio" / "install_audio.py"
DEFAULT_STAGING_DIR = REPO_ROOT / "build" / "audio-s4-foley"
SFX_INSTALL_DIR = REPO_ROOT / "assets" / "audio" / "sfx"
AMBIENCE_ROOT_DIR = REPO_ROOT / "assets" / "audio" / "ambience"

ELEVENLABS_SFX_ENDPOINT = "https://api.elevenlabs.io/v1/sound-generation"
ELEVENLABS_SUBSCRIPTION_ENDPOINT = "https://api.elevenlabs.io/v1/user/subscription"
ELEVENLABS_MODEL_ID = "eleven_text_to_sound_v2"
ELEVENLABS_OUTPUT_FORMAT = "mp3_44100_192"

CONSERVATIVE_CREDITS_PER_SEC = 40.0
OBSERVED_CREATOR_CREDITS_PER_SEC = 11.0
HARD_CREDIT_CAP = 6000

AMBIENCE_LUFS = -26.0
AMBIENCE_TRUE_PEAK_DBTP = -2.0
AMBIENCE_LRA = 7.0
AMBIENCE_LOOP_CROSSFADE_SEC = 0.035

SFX_LUFS = -16.0
SFX_TRUE_PEAK_DBTP = -1.5
SFX_LRA = 11.0
SFX_FADE_MS = 10.0


@dataclass(frozen=True)
class AudioAssetSpec:
    """Single ElevenLabs Creator audio specification."""

    stem: str
    kind: str  # "sfx" | "ambience"
    pool_or_cue: str
    install_path: Path
    duration_sec: float
    prompt_influence: float
    loop: bool
    prompt: str


# =============================================================================
# Part 1 — 10 Bespoke Xianxia Foley SFX (`assets/audio/sfx/sfx_*.ogg`)
# =============================================================================
FOLEY_SFX_SPECS: list[tuple[str, float, str]] = [
    (
        "sfx_daodo_mark_allocate",
        1.0,
        "Single crisp resonant carved jade chime tap with delicate pure crystalline harmonic ping and clean short decay, tactile xianxia skill node allocation foley, clean studio recording, no music, no voices.",
    ),
    (
        "sfx_daodo_notable_unlock",
        1.6,
        "Bright resonant bronze-and-jade harmonic chord chime blooming cleanly with shimmering crystalline overtones, rewarding xianxia notable unlock foley, clean studio recording, no music, no voices.",
    ),
    (
        "sfx_daodo_keystone_awaken",
        2.4,
        "Deep solemn ancient Daoist temple gong strike layered with ascending shimmering jade bell resonance and ethereal harmonic shimmer, monumental xianxia keystone awakening foley, clean studio recording, no music, no voices.",
    ),
    (
        "sfx_way_unlock_guqin",
        2.3,
        "Soaring silk-string Chinese guqin pentatonic harmonic flourish, crisp delicate pluck sliding gracefully upward with pure resonant timber overtones, xianxia enlightenment unlock stinger, solo acoustic instrument, no percussion, no voices.",
    ),
    (
        "sfx_trade_spirit_stones",
        1.1,
        "Crisp crystalline jade spirit-stones clinking brightly inside a soft silk pouch during a quick merchant exchange, clean high-clarity crystal clink foley, close-mic studio recording, no music, no voices.",
    ),
    (
        "sfx_sect_rank_bell",
        2.2,
        "Single solemn antique bronze Daoist sect hall bell strike with warm authoritative low resonance and clean majestic shimmering decay, ceremonial rank promotion foley, clean studio recording, no music, no voices.",
    ),
    (
        "sfx_dao_companion_guzheng",
        2.4,
        "Warm tender harmonic Chinese guzheng duet arpeggio chord, gentle intertwined silk-string pentatonic resonance blooming gracefully, heartfelt xianxia Dao Companion bond foley stinger, solo acoustic strings, no percussion, no voices.",
    ),
    (
        "sfx_refine_crack_fail",
        1.6,
        "Sharp brittle porcelain and jade fracture crack followed immediately by a dying forge ember hiss and dull cooling metal clink, crafting refining failure foley, clean studio recording, no music, no voices.",
    ),
    (
        "sfx_talisman_brush_seal",
        1.4,
        "Swift calligraphic ink-brush stroke sweeping cleanly across crisp rice paper followed by a decisive crimson carved jade seal stamp thud and faint crisp spark crackle, Daoist talisman sealing foley, close-mic studio recording, no music, no voices.",
    ),
    (
        "sfx_respec_meridian_clear",
        2.0,
        "Ethereal delicate glass and jade wind-chime unbinding wash sweeping smoothly upward with airy breathy spiritual qi release, clean meridian clearing respec foley, studio recording, no music, no voices.",
    ),
]

# =============================================================================
# Part 2 — 4 Seamless 22 s Contextual Ambience Loops
# =============================================================================
CONTEXT_AMBIENCE_SPECS: list[tuple[str, str, str]] = [
    (
        "abode_sanctum",
        "abode_sanctum_01",
        "Serene mountain cave sanctum interior ambience with faint gentle underground spirit-spring water trickling softly over smooth stone and a very subtle warm resonant meditative qi hum, peaceful Daoist cultivation grotto, seamless natural ambient loop, no music, no voices.",
    ),
    (
        "market_auction",
        "market_auction_01",
        "Distant atmospheric East Asian xianxia lantern market pavilion murmur, soft indistinct crowd ambience far away, gentle silk banners fluttering in evening breeze, very occasional delicate distant jade clink, warm lively market square backdrop, seamless natural ambient loop, no music, no clear speech.",
    ),
    (
        "tribulation_storm",
        "tribulation_storm_01",
        "Ominous high-altitude rolling thunderclouds and sweeping mountain gale wind with subtle crackling spiritual static electricity in the air, tense dramatic heavenly tribulation storm atmosphere, seamless natural ambient loop, no music, no voices.",
    ),
    (
        "winter_peaks",
        "winter_peaks_01",
        "Crisp cold alpine mountain wind whistling softly through snow-laden ancient pine branches across frozen northern peaks, serene high-altitude winter snow atmosphere, seamless natural ambient loop, no music, no voices.",
    ),
]


def resolve_elevenlabs_api_key() -> str:
    """Resolve `ELEVENLABS_API_KEY` from `os.environ` or Windows registry without ever printing it."""
    env_val = os.environ.get("ELEVENLABS_API_KEY", "").strip()
    if env_val:
        return env_val
    try:
        import winreg  # type: ignore[import-not-found]

        for hive, subkey in (
            (winreg.HKEY_CURRENT_USER, r"Environment"),
            (winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment"),
        ):
            try:
                with winreg.OpenKey(hive, subkey) as kh:
                    val, _ = winreg.QueryValueEx(kh, "ELEVENLABS_API_KEY")
                    if isinstance(val, str) and val.strip():
                        return val.strip()
            except OSError:
                continue
    except ImportError:
        pass
    raise RuntimeError("ELEVENLABS_API_KEY was not found in environment variables or Windows registry.")


def query_subscription(api_key: str) -> dict[str, Any]:
    """Query `GET /v1/user/subscription` for exact credit accounting."""
    req = urllib.request.Request(
        ELEVENLABS_SUBSCRIPTION_ENDPOINT,
        headers={"xi-api-key": api_key, "Accept": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=30) as resp:
        data = json.loads(resp.read().decode("utf-8"))
    count = int(data.get("character_count") or 0)
    limit = int(data.get("character_limit") or 0)
    return {
        "tier": str(data.get("tier") or "unknown"),
        "status": str(data.get("status") or "unknown"),
        "character_count": count,
        "character_limit": limit,
        "remaining": max(0, limit - count),
    }


def _load_install_audio_module() -> Any:
    """Import `tools/audio/install_audio.py` dynamically to reuse ffmpeg helpers."""
    spec = importlib.util.spec_from_file_location("install_audio_mod", str(INSTALL_AUDIO_PY))
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load {INSTALL_AUDIO_PY}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def build_all_specs() -> list[AudioAssetSpec]:
    """Build all 14 Stage 4 audio specs (10 foley SFX + 4 contextual ambience loops)."""
    specs: list[AudioAssetSpec] = []
    for stem, dur, prompt in FOLEY_SFX_SPECS:
        specs.append(
            AudioAssetSpec(
                stem=stem,
                kind="sfx",
                pool_or_cue=stem,
                install_path=SFX_INSTALL_DIR / f"{stem}.ogg",
                duration_sec=dur,
                prompt_influence=0.45,
                loop=False,
                prompt=prompt,
            )
        )
    for pool_id, stem, prompt in CONTEXT_AMBIENCE_SPECS:
        specs.append(
            AudioAssetSpec(
                stem=stem,
                kind="ambience",
                pool_or_cue=pool_id,
                install_path=AMBIENCE_ROOT_DIR / pool_id / f"{stem}.ogg",
                duration_sec=22.0,
                prompt_influence=0.35,
                loop=True,
                prompt=prompt,
            )
        )
    return specs


def call_elevenlabs_sfx(spec: AudioAssetSpec, api_key: str) -> bytes:
    """Call ElevenLabs Sound Effects v2 API (`mp3_44100_192`) with 429/5xx exponential backoff."""
    payload: dict[str, Any] = {
        "text": spec.prompt,
        "duration_seconds": round(float(spec.duration_sec), 2),
        "prompt_influence": round(float(spec.prompt_influence), 2),
        "model_id": ELEVENLABS_MODEL_ID,
    }
    if spec.loop:
        payload["loop"] = True

    url = f"{ELEVENLABS_SFX_ENDPOINT}?output_format={ELEVENLABS_OUTPUT_FORMAT}"
    last_err: str | None = None

    for attempt in range(6):
        req = urllib.request.Request(
            url,
            data=json.dumps(payload).encode("utf-8"),
            headers={
                "xi-api-key": api_key,
                "Content-Type": "application/json",
                "Accept": "audio/mpeg",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=180) as resp:
                return resp.read()
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace")[:500]
            last_err = f"ElevenLabs HTTP {exc.code}: {err_body}"
            if exc.code in (429, 500, 502, 503, 504) and attempt < 5:
                retry_after = exc.headers.get("Retry-After") if exc.headers else None
                try:
                    wait_s = max(float(retry_after), 4.0 * (2**attempt)) if retry_after else 4.0 * (2**attempt)
                except ValueError:
                    wait_s = 4.0 * (2**attempt)
                time.sleep(min(60.0, wait_s))
                continue
            raise RuntimeError(last_err) from exc
        except Exception as exc:
            last_err = f"ElevenLabs error: {exc}"
            if attempt < 5:
                time.sleep(min(45.0, 4.0 * (2**attempt)))
                continue
            raise RuntimeError(last_err) from exc

    raise RuntimeError(last_err or "ElevenLabs unknown error")


def _extract_loudnorm_json(stderr_text: str) -> dict[str, Any] | None:
    matches = re.findall(r"\{[^{}]*\"input_i\"[^{}]*\}", stderr_text, flags=re.DOTALL)
    if not matches:
        return None
    try:
        return json.loads(matches[-1])
    except json.JSONDecodeError:
        return None


def probe_ogg_health(
    ogg_path: Path,
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
    *,
    kind: str,
    requested_sec: float,
) -> dict[str, Any]:
    """Verify valid Ogg Vorbis 44.1 kHz stream, channels, duration, LUFS/dBTP, and non-silent RMS."""
    if not ogg_path.is_file() or ogg_path.stat().st_size == 0:
        return {"ok": False, "reason": "missing_or_empty"}

    codec = ""
    sample_rate = 0
    channels = 0
    duration = 0.0
    if ffprobe_exe:
        cmd = [
            ffprobe_exe,
            "-v",
            "error",
            "-select_streams",
            "a:0",
            "-show_entries",
            "stream=codec_name,sample_rate,channels:format=duration",
            "-of",
            "json",
            str(ogg_path),
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=20)
        if proc.returncode != 0:
            return {"ok": False, "reason": f"ffprobe_error: {proc.stderr.strip()[:160]}"}
        info = json.loads(proc.stdout)
        streams = info.get("streams") or []
        if not streams:
            return {"ok": False, "reason": "no_audio_stream"}
        codec = str(streams[0].get("codec_name") or "")
        sample_rate = int(streams[0].get("sample_rate") or 0)
        channels = int(streams[0].get("channels") or 0)
        duration = float((info.get("format") or {}).get("duration") or 0.0)
        if codec != "vorbis":
            return {"ok": False, "reason": f"unexpected_codec:{codec}"}
        if sample_rate != 44100:
            return {"ok": False, "reason": f"unexpected_sample_rate:{sample_rate}"}
        if kind == "ambience" and channels != 2:
            return {"ok": False, "reason": f"ambience_not_stereo:channels={channels}"}

    vcmd = [
        ffmpeg_exe,
        "-hide_banner",
        "-i",
        str(ogg_path),
        "-af",
        "volumedetect,ebur128=peak=true",
        "-f",
        "null",
        os.devnull,
    ]
    vproc = subprocess.run(vcmd, capture_output=True, text=True, check=False, timeout=30)
    stderr_txt = vproc.stderr
    mean_match = re.search(r"mean_volume:\s*(-?\d+(?:\.\d+)?)\s*dB", stderr_txt)
    max_match = re.search(r"max_volume:\s*(-?\d+(?:\.\d+)?)\s*dB", stderr_txt)
    lufs_matches = re.findall(r"^\s*I:\s*(-?\d+(?:\.\d+)?)\s*LUFS", stderr_txt, flags=re.MULTILINE)
    peak_matches = re.findall(r"^\s*Peak:\s*(-?\d+(?:\.\d+)?)\s*dBFS", stderr_txt, flags=re.MULTILINE)

    mean_db = float(mean_match.group(1)) if mean_match else -99.0
    max_db = float(max_match.group(1)) if max_match else -99.0
    integrated_lufs = float(lufs_matches[-1]) if lufs_matches else None
    true_peak_dbtp = float(peak_matches[-1]) if peak_matches else None

    if kind == "ambience":
        dur_ok = (requested_sec - 2.5) <= duration <= (requested_sec + 2.5)
        vol_ok = mean_db > -55.0 and max_db > -35.0
        lufs_ok = True if integrated_lufs is None else (-28.5 <= integrated_lufs <= -23.5)
        peak_ok = True if true_peak_dbtp is None else (true_peak_dbtp <= -1.0)
    else:
        dur_ok = 0.35 <= duration <= 3.2
        vol_ok = mean_db > -55.0 and max_db > -35.0
        lufs_ok = True if integrated_lufs is None else (-26.0 <= integrated_lufs <= -9.0)
        peak_ok = True if true_peak_dbtp is None else (true_peak_dbtp <= 0.5)

    ok = dur_ok and vol_ok and lufs_ok and peak_ok
    if ok:
        reason = "ok"
    elif not dur_ok:
        reason = f"duration_out_of_range({duration:.3f}s)"
    elif not vol_ok:
        reason = f"silent_or_quiet(mean={mean_db:.1f}dB,max={max_db:.1f}dB)"
    elif not lufs_ok:
        reason = f"lufs_out_of_range(I={integrated_lufs}LUFS)"
    else:
        reason = f"true_peak_high(TP={true_peak_dbtp}dBTP)"

    return {
        "ok": ok,
        "reason": reason,
        "codec": codec,
        "sample_rate": sample_rate,
        "channels": channels,
        "duration_sec": round(duration, 3),
        "integrated_lufs": round(integrated_lufs, 2) if integrated_lufs is not None else None,
        "true_peak_dbtp": round(true_peak_dbtp, 2) if true_peak_dbtp is not None else None,
        "mean_volume_db": round(mean_db, 2),
        "max_volume_db": round(max_db, 2),
        "bytes": ogg_path.stat().st_size,
    }


def normalize_ambience_to_ogg(
    install_mod: Any,
    spec: AudioAssetSpec,
    raw_src: Path,
    dst_ogg: Path,
    *,
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
) -> dict[str, Any]:
    """Two-pass linear `-26 LUFS` stereo OGG normalization with 35 ms wrap-around loop crossfade."""
    dur = install_mod.probe_duration_sec(raw_src, ffprobe_exe)
    seam = AMBIENCE_LOOP_CROSSFADE_SEC
    use_wrap = dur is not None and dur > seam * 4.0

    def _loop_prefix() -> str:
        assert dur is not None
        split_at = dur - seam
        return (
            f"[0:a]aformat=sample_rates=44100:channel_layouts=stereo,asplit=2[a][b];"
            f"[a]atrim=start={split_at:.4f}:end={dur:.4f},asetpts=PTS-STARTPTS[tail];"
            f"[b]atrim=start=0:end={split_at:.4f},asetpts=PTS-STARTPTS[body];"
            f"[tail][body]acrossfade=d={seam:.4f}:c1=tri:c2=tri"
        )

    base_ln = (
        f"loudnorm=I={install_mod._format_num(AMBIENCE_LUFS)}"
        f":TP={install_mod._format_num(AMBIENCE_TRUE_PEAK_DBTP)}"
        f":LRA={install_mod._format_num(AMBIENCE_LRA)}"
    )

    if use_wrap:
        p1_cmd = [
            ffmpeg_exe, "-hide_banner", "-i", str(raw_src), "-vn",
            "-filter_complex", f"{_loop_prefix()},{base_ln}:print_format=json[out]",
            "-map", "[out]", "-f", "null", os.devnull,
        ]
    else:
        p1_cmd = [
            ffmpeg_exe, "-hide_banner", "-i", str(raw_src), "-vn",
            "-af", f"aformat=sample_rates=44100:channel_layouts=stereo,{base_ln}:print_format=json",
            "-f", "null", os.devnull,
        ]

    p1 = subprocess.run(p1_cmd, capture_output=True, text=True, check=False, timeout=60)
    stats = _extract_loudnorm_json(p1.stderr) if p1.returncode == 0 else None
    if stats and all(
        k in stats and str(stats[k]) not in ("-inf", "inf", "nan")
        for k in ("input_i", "input_lra", "input_tp", "input_thresh", "target_offset")
    ):
        pass2_ln = (
            f"{base_ln}"
            f":measured_I={stats['input_i']}"
            f":measured_LRA={stats['input_lra']}"
            f":measured_TP={stats['input_tp']}"
            f":measured_thresh={stats['input_thresh']}"
            f":offset={stats['target_offset']}"
            f":linear=true"
        )
    else:
        pass2_ln = base_ln

    dst_ogg.parent.mkdir(parents=True, exist_ok=True)
    cmd = [ffmpeg_exe, "-hide_banner", "-loglevel", "error", "-y", "-i", str(raw_src), "-vn"]
    if use_wrap:
        cmd.extend(["-filter_complex", f"{_loop_prefix()},{pass2_ln}[out]", "-map", "[out]"])
    else:
        cmd.extend(["-af", f"aformat=sample_rates=44100:channel_layouts=stereo,{pass2_ln}"])
    cmd.extend([
        "-ar", "44100", "-ac", "2",
        "-c:a", "libvorbis", "-q:a", install_mod._format_num(install_mod.DEFAULT_VORBIS_QUALITY),
        str(dst_ogg),
    ])
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=60)
    if proc.returncode != 0 or not dst_ogg.is_file() or dst_ogg.stat().st_size == 0:
        raise RuntimeError(f"ffmpeg ambience norm failed for {raw_src}: {proc.stderr.strip()}")
    return probe_ogg_health(dst_ogg, ffmpeg_exe, ffprobe_exe, kind="ambience", requested_sec=spec.duration_sec)


def normalize_sfx_to_ogg(
    install_mod: Any,
    spec: AudioAssetSpec,
    raw_src: Path,
    dst_ogg: Path,
    *,
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
) -> dict[str, Any]:
    """Normalize SFX to `-16 LUFS` / `-1.5 dBTP` `.ogg` (`libvorbis -q:a 5`, `44.1 kHz`)."""

    def _run(use_trim: bool) -> None:
        job = install_mod.InstallJob(kind="sfx", target=dst_ogg.stem, src=raw_src, dst=dst_ogg)
        cmd = install_mod.build_ffmpeg_command(
            ffmpeg_exe=ffmpeg_exe,
            job=job,
            lufs=SFX_LUFS,
            true_peak=SFX_TRUE_PEAK_DBTP,
            lra=SFX_LRA,
            vorbis_quality=install_mod.DEFAULT_VORBIS_QUALITY,
            loop_fade_sec=0.0,
            trim_silence=use_trim,
            fade_ms=SFX_FADE_MS,
            overwrite=True,
            ffprobe_exe=ffprobe_exe,
        )
        if "-c:a" in cmd and "-ar" not in cmd:
            ca_idx = cmd.index("-c:a")
            cmd[ca_idx:ca_idx] = ["-ar", "44100"]
        dst_ogg.parent.mkdir(parents=True, exist_ok=True)
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=60)
        if proc.returncode != 0 or not dst_ogg.is_file() or dst_ogg.stat().st_size == 0:
            raise RuntimeError(f"ffmpeg SFX norm failed for {raw_src}: {proc.stderr.strip()}")

    _run(True)
    health = probe_ogg_health(dst_ogg, ffmpeg_exe, ffprobe_exe, kind="sfx", requested_sec=spec.duration_sec)
    if not health["ok"] or float(health.get("duration_sec", 0.0)) < max(0.40, spec.duration_sec * 0.40):
        _run(False)
        health = probe_ogg_health(dst_ogg, ffmpeg_exe, ffprobe_exe, kind="sfx", requested_sec=spec.duration_sec)
    return health


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Stage 4 ElevenLabs Xianxia foley & ambience generator.")
    parser.add_argument("--plan", action="store_true", help="Print generation plan & credit estimate without API spend.")
    parser.add_argument("--confirm-spend", action="store_true", help="Execute live ElevenLabs API generation & install.")
    parser.add_argument("--verify-only", action="store_true", help="Verify installed OGG health & LUFS without generating.")
    parser.add_argument("--workers", type=int, default=4, help="Parallel API workers (default: 4).")
    parser.add_argument("--only", type=str, default="", help="Comma-separated stems to run.")
    parser.add_argument("--force-regenerate", action="store_true", help="Re-call API even if cached raw MP3 exists.")
    args = parser.parse_args(argv)

    install_mod = _load_install_audio_module()
    ffmpeg_exe = install_mod.resolve_ffmpeg()
    if not ffmpeg_exe:
        print(install_mod.missing_ffmpeg_message(), file=sys.stderr)
        return 2
    ffprobe_exe = install_mod.resolve_ffprobe(ffmpeg_exe)

    specs = build_all_specs()
    if args.only.strip():
        want = {s.strip() for s in args.only.split(",") if s.strip()}
        specs = [sp for sp in specs if sp.stem in want]
        if not specs:
            print(f"No specs matched --only={args.only!r}", file=sys.stderr)
            return 2

    raw_dir = DEFAULT_STAGING_DIR / "raw"
    raw_dir.mkdir(parents=True, exist_ok=True)

    total_sec = sum(sp.duration_sec for sp in specs)
    est_obs = int(round(total_sec * OBSERVED_CREATOR_CREDITS_PER_SEC))
    est_cap = int(round(total_sec * CONSERVATIVE_CREDITS_PER_SEC))

    if args.plan:
        print(f"=== Stage 4 Audio Plan ({len(specs)} assets, {total_sec:.1f}s total) ===")
        print(f"Estimated credits: ~{est_obs:,} (observed Creator) / <= {est_cap:,} (conservative cap {HARD_CREDIT_CAP:,})")
        for sp in specs:
            raw_mp3 = raw_dir / f"{sp.stem}.mp3"
            print(
                f"  [{sp.kind:8s}] {sp.stem:28s}  dur={sp.duration_sec:4.1f}s  "
                f"raw={'CACHED' if raw_mp3.is_file() else 'MISS  '}  "
                f"dst={sp.install_path.relative_to(REPO_ROOT).as_posix()}"
            )
        return 0

    if args.verify_only:
        all_ok = True
        for sp in specs:
            h = probe_ogg_health(sp.install_path, ffmpeg_exe, ffprobe_exe, kind=sp.kind, requested_sec=sp.duration_sec)
            status = "OK" if h["ok"] else f"FAIL ({h['reason']})"
            print(
                f"  [{sp.kind:8s}] {sp.stem:28s}  {status:10s}  "
                f"dur={h.get('duration_sec')}s  I={h.get('integrated_lufs')} LUFS  "
                f"TP={h.get('true_peak_dbtp')} dBTP  {h.get('bytes', 0):,} B"
            )
            if not h["ok"]:
                all_ok = False
        return 0 if all_ok else 1

    if not args.confirm_spend:
        print("Pass --plan, --verify-only, or --confirm-spend.", file=sys.stderr)
        return 2

    if est_cap > HARD_CREDIT_CAP:
        print(f"Refusing to run: conservative estimate {est_cap} > HARD_CREDIT_CAP {HARD_CREDIT_CAP}", file=sys.stderr)
        return 2

    api_key = resolve_elevenlabs_api_key()
    sub_before = query_subscription(api_key)
    print(
        f"ElevenLabs subscription BEFORE: tier={sub_before['tier']} status={sub_before['status']} "
        f"used={sub_before['character_count']:,}/{sub_before['character_limit']:,} "
        f"(remaining={sub_before['remaining']:,})"
    )

    lock = threading.Lock()
    results: dict[str, dict[str, Any]] = {}

    def _process_one(sp: AudioAssetSpec) -> tuple[str, dict[str, Any]]:
        raw_mp3 = raw_dir / f"{sp.stem}.mp3"
        api_called = False
        if args.force_regenerate or not raw_mp3.is_file() or raw_mp3.stat().st_size == 0:
            audio_bytes = call_elevenlabs_sfx(sp, api_key)
            raw_mp3.write_bytes(audio_bytes)
            api_called = True

        if sp.kind == "ambience":
            health = normalize_ambience_to_ogg(
                install_mod, sp, raw_mp3, sp.install_path, ffmpeg_exe=ffmpeg_exe, ffprobe_exe=ffprobe_exe
            )
        else:
            health = normalize_sfx_to_ogg(
                install_mod, sp, raw_mp3, sp.install_path, ffmpeg_exe=ffmpeg_exe, ffprobe_exe=ffprobe_exe
            )
        entry = {
            "stem": sp.stem,
            "kind": sp.kind,
            "pool_or_cue": sp.pool_or_cue,
            "api_called": api_called,
            "dst": sp.install_path.relative_to(REPO_ROOT).as_posix(),
            "health": health,
        }
        with lock:
            tag = "GEN" if api_called else "CACHE"
            print(
                f"  [{tag:5s}] {sp.stem:28s}  ok={health['ok']}  "
                f"dur={health.get('duration_sec')}s  I={health.get('integrated_lufs')} LUFS  "
                f"TP={health.get('true_peak_dbtp')} dBTP  ({health.get('reason')})"
            )
        return sp.stem, entry

    with ThreadPoolExecutor(max_workers=max(1, min(4, args.workers))) as pool:
        futs = [pool.submit(_process_one, sp) for sp in specs]
        for fut in as_completed(futs):
            stem, entry = fut.result()
            results[stem] = entry

    sub_after = query_subscription(api_key)
    credits_used = sub_after["character_count"] - sub_before["character_count"]
    print(
        f"ElevenLabs subscription AFTER:  tier={sub_after['tier']} status={sub_after['status']} "
        f"used={sub_after['character_count']:,}/{sub_after['character_limit']:,} "
        f"(remaining={sub_after['remaining']:,}, delta={credits_used:,} credits)"
    )

    report = {
        "generated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "model_id": ELEVENLABS_MODEL_ID,
        "output_format": ELEVENLABS_OUTPUT_FORMAT,
        "subscription_before": sub_before,
        "subscription_after": sub_after,
        "credits_used": credits_used,
        "assets": [results[sp.stem] for sp in specs if sp.stem in results],
    }
    report_path = DEFAULT_STAGING_DIR / "manifest_report.json"
    report_path.write_text(json.dumps(report, indent=2), encoding="utf-8")
    print(f"Report written to {report_path.relative_to(REPO_ROOT).as_posix()}")

    failed = [sp.stem for sp in specs if not results.get(sp.stem, {}).get("health", {}).get("ok", False)]
    if failed:
        print(f"FAILED assets ({len(failed)}): {', '.join(failed)}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
