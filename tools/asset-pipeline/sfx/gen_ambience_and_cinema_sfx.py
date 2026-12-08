#!/usr/bin/env python3
"""Map Ambience Loops & Combat Cinematography / Material Ward SFX Generator (ElevenLabs Creator).

Generates, normalizes, installs, and verifies 15 Creator-grade (`eleven_text_to_sound_v2`,
`mp3_44100_192`) audio assets:

  1. 5 Seamless Map Ambience Loops (`assets/audio/ambience/map_default/*.ogg`):
     - Requested with `duration_seconds=22.0`, `loop=true`, `prompt_influence=0.35`.
     - Normalized to `-26 LUFS` integrated, `-2.0 dBTP` true peak, `LRA=7`, `44.1 kHz` stereo
       OGG Vorbis (`libvorbis -q:a 5`) with a `35 ms` wrap-around crossfade seam polish and
       NO silence trimming.
  2. 10 Combat Cinematography & Material Ward SFX (`assets/audio/sfx/combat/cinema/*.ogg`):
     - Requested with explicit `duration_seconds` (`1.3–2.4 s`), `prompt_influence=0.45`.
     - Normalized to `-16 LUFS` integrated, `-1.5 dBTP` true peak, `44.1 kHz` OGG Vorbis
       (`libvorbis -q:a 5`) with silence trim + `10 ms` micro-fades (matching
       `gen_tribulation_sfx_creator.py`).

Safety & Credit Guardrails:
  - Enforces HARD_CREDIT_CAP <= 8,000 credits (checked before live spend).
  - Caches every raw `.mp3` under gitignored `build/vfx-sfx-staging/sfx_cinema_ambience/raw/`
    before normalizing so retries/resumes never double-bill.
  - Queries `GET /v1/user/subscription` before & after live spend.
  - Reads `ELEVENLABS_API_KEY` from `os.environ` with Windows `HKCU\\Environment` fallback
    and NEVER prints or logs the key value.
  - Uses `ThreadPoolExecutor(max_workers=4)` with exponential backoff on HTTP 429 / 5xx.

Usage (from repo root):
  python -I tools/asset-pipeline/sfx/gen_ambience_and_cinema_sfx.py --plan
  python -I tools/asset-pipeline/sfx/gen_ambience_and_cinema_sfx.py --confirm-spend --workers 4
  python -I tools/asset-pipeline/sfx/gen_ambience_and_cinema_sfx.py --confirm-spend --only amb_misty_mountain_wind
  python -I tools/asset-pipeline/sfx/gen_ambience_and_cinema_sfx.py --verify-only
"""

from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import datetime as dt
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
INSTALL_AUDIO_PY = REPO_ROOT / "tools" / "audio" / "install_audio.py"
DEFAULT_STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "sfx_cinema_ambience"
AMBIENCE_INSTALL_DIR = REPO_ROOT / "assets" / "audio" / "ambience" / "map_default"
CINEMA_SFX_INSTALL_DIR = REPO_ROOT / "assets" / "audio" / "sfx" / "combat" / "cinema"

ELEVENLABS_SFX_ENDPOINT = "https://api.elevenlabs.io/v1/sound-generation"
ELEVENLABS_SUBSCRIPTION_ENDPOINT = "https://api.elevenlabs.io/v1/user/subscription"
ELEVENLABS_MODEL_ID = "eleven_text_to_sound_v2"
ELEVENLABS_OUTPUT_FORMAT = "mp3_44100_192"

# ElevenLabs Sound Effects v2 conservative billing cap & observed Creator rate.
CONSERVATIVE_CREDITS_PER_SEC = 40.0
OBSERVED_CREATOR_CREDITS_PER_SEC = 11.0
HARD_CREDIT_CAP = 8000

# Normalization targets.
AMBIENCE_LUFS = -26.0
AMBIENCE_TRUE_PEAK_DBTP = -2.0
AMBIENCE_LRA = 7.0
AMBIENCE_LOOP_CROSSFADE_SEC = 0.035  # 35 ms wrap-around loop-seam smoothing

SFX_LUFS = -16.0
SFX_TRUE_PEAK_DBTP = -1.5
SFX_LRA = 11.0
SFX_FADE_MS = 10.0


@dataclass(frozen=True)
class AudioAssetSpec:
    """Single ElevenLabs Creator audio specification (map ambience loop or combat cinema SFX)."""

    stem: str
    kind: str  # "ambience" | "sfx"
    category: str  # "map_ambience" | "ward_sfx" | "cinema_sfx"
    install_dir: Path
    duration_sec: float
    prompt_influence: float
    loop: bool
    prompt: str


# =============================================================================
# Part 1 — 5 Seamless Map Ambience Loops (`assets/audio/ambience/map_default/`)
# =============================================================================
MAP_AMBIENCE_SPECS: list[tuple[str, str]] = [
    (
        "amb_misty_mountain_wind",
        "Peaceful high-altitude misty mountain wind gently sighing through ancient pines, subtle airy mountain valley expanse, very faint distant bronze Daoist temple bell resonance once in the distance, seamless natural ambient loop, no music, no voices.",
    ),
    (
        "amb_bamboo_grove_stream",
        "Tranquil bamboo grove leaves rustling softly in a gentle breeze alongside a calm shallow mountain stream trickling over smooth stones, peaceful East Asian highland nature ambience, seamless natural loop, no music, no voices.",
    ),
    (
        "amb_cloud_pavilion_chimes",
        "High mountain cloud-sea breeze flowing past a stone Daoist pavilion with very sparse, delicate distant jade wind-chimes and soft fluttering silk banners, serene airy atmosphere, seamless ambient loop, no music, no voices.",
    ),
    (
        "amb_courtyard_rain_eaves",
        "Calm light autumn rain falling gently onto traditional ceramic roof tiles and a stone courtyard basin, peaceful meditative rain ambience, warm soft texture, seamless ambient loop, no thunder, no music, no voices.",
    ),
    (
        "amb_twilight_valley_stillness",
        "Quiet dusk mountain valley air with soft gentle evening breeze, faint distant summer crickets, and serene nocturnal mountain stillness, restful background ambience, seamless natural loop, no music, no voices.",
    ),
]

# =============================================================================
# Part 2 — 10 Combat Cinematography & Material Ward SFX (`assets/audio/sfx/combat/cinema/`)
# =============================================================================
COMBAT_CINEMA_SPECS: list[tuple[str, str, float, str]] = [
    (
        "ward_raise_bell",
        "ward_sfx",
        1.5,
        "Resonant golden bronze Daoist temple-bell dome barrier materializing with warm harmonic shimmer and firm metallic hum, xianxia combat SFX, no music.",
    ),
    (
        "ward_raise_sword_ring",
        "ward_sfx",
        1.4,
        "Ring of orbiting spirit-swords unsheathing and locking into a humming crystalline sword-array barrier, crisp metallic whistle and energy chime, xianxia combat SFX, no music.",
    ),
    (
        "ward_raise_frost",
        "ward_sfx",
        1.4,
        "Rapid crystalline glacier-ice barrier freezing into existence with sparkling frost crackle and cold resonant shimmer, xianxia combat SFX, no music.",
    ),
    (
        "ward_raise_talisman",
        "ward_sfx",
        1.3,
        "Crisp Daoist paper talisman snap igniting into a radiant golden Vajra protective seal barrier with bright calligraphic energy hum, xianxia combat SFX, no music.",
    ),
    (
        "ward_shatter_bell",
        "ward_sfx",
        1.7,
        "Cracked golden bronze temple bell ward shattering under heavy force: loud stressed metallic gong fracture, ringing bronze fragments scattering, and dissipating energy, xianxia combat SFX, no music.",
    ),
    (
        "ward_shatter_crystal",
        "ward_sfx",
        1.6,
        "Crystalline glacier-ice and jade spirit barrier fracturing and bursting into sparkling razor glass-ice shards with crisp high-frequency shimmer, xianxia combat SFX, no music.",
    ),
    (
        "ward_shatter_seal",
        "ward_sfx",
        1.6,
        "Golden Daoist talisman barrier snapping apart with a bright electric seal-rip, crackling ember burst, and swift paper-ash whoosh, xianxia combat SFX, no music.",
    ),
    (
        "cinema_t3_clash_boom",
        "cinema_sfx",
        2.2,
        "Colossal mid-air xianxia ultimate technique clash: fierce converging energy whip, titanic sub-bass shockwave detonation, and crisp ringing bronze harmonic tail, clean studio SFX, no music.",
    ),
    (
        "cinema_ko_finisher_gong",
        "cinema_sfx",
        2.4,
        "Dramatic duel knockout finishing blow: devastating crisp impact crack followed immediately by a solemn deep resonant temple gong strike and sweeping wind-fade tail, cinematic xianxia SFX, no music.",
    ),
    (
        "cinema_climax_tension_pulse",
        "cinema_sfx",
        1.8,
        "Low-HP duel climax omen: deep tense double taiko heartbeat thump paired with a subtle rising low-wind spiritual pressure swell, dark atmospheric combat SFX, no music.",
    ),
]


# =============================================================================
# Helpers: API Key, Subscription, Manifest, ElevenLabs Call, LUFS Normalization
# =============================================================================
def resolve_elevenlabs_api_key() -> str:
    """Resolve `ELEVENLABS_API_KEY` from `os.environ` or Windows registry (`HKCU\\Environment`).

    Never prints or logs the key value.
    """
    env_val = os.environ.get("ELEVENLABS_API_KEY", "").strip()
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
                    val, _ = winreg.QueryValueEx(kh, "ELEVENLABS_API_KEY")
                    if isinstance(val, str) and val.strip():
                        return val.strip()
            except OSError:
                continue
    except ImportError:
        pass
    raise RuntimeError(
        "ELEVENLABS_API_KEY was not found in environment variables or Windows HKCU\\Environment."
    )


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
    """Import `tools/audio/install_audio.py` dynamically to reuse ffmpeg resolution and helpers."""
    spec = importlib.util.spec_from_file_location("install_audio_mod", str(INSTALL_AUDIO_PY))
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load {INSTALL_AUDIO_PY}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def build_all_specs() -> list[AudioAssetSpec]:
    """Build all 15 audio specs (5 map ambience loops + 10 combat ward/cinema SFX)."""
    specs: list[AudioAssetSpec] = []
    for stem, prompt in MAP_AMBIENCE_SPECS:
        specs.append(
            AudioAssetSpec(
                stem=stem,
                kind="ambience",
                category="map_ambience",
                install_dir=AMBIENCE_INSTALL_DIR,
                duration_sec=22.0,
                prompt_influence=0.35,
                loop=True,
                prompt=prompt,
            )
        )
    for stem, category, dur, prompt in COMBAT_CINEMA_SPECS:
        specs.append(
            AudioAssetSpec(
                stem=stem,
                kind="sfx",
                category=category,
                install_dir=CINEMA_SFX_INSTALL_DIR,
                duration_sec=dur,
                prompt_influence=0.45,
                loop=False,
                prompt=prompt,
            )
        )
    seen: set[str] = set()
    for sp in specs:
        if sp.stem in seen:
            raise ValueError(f"Duplicate stem in manifest: {sp.stem}")
        seen.add(sp.stem)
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
    """Extract the JSON statistics block emitted by ffmpeg `loudnorm=print_format=json`."""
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
    requested_sec: float | None = None,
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
        if duration < 0.05:
            return {"ok": False, "reason": f"too_short:{duration:.3f}s", "duration_sec": duration}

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
        min_dur = max(15.0, (requested_sec - 2.5)) if requested_sec else 15.0
        max_dur = (requested_sec + 2.5) if requested_sec else 35.0
        dur_ok = min_dur <= duration <= max_dur
        vol_ok = mean_db > -55.0 and max_db > -35.0
        # Target is -26 LUFS / -2.0 dBTP; tolerate +-2.5 LU integrated and <= -1.0 dBTP true peak.
        lufs_ok = True if integrated_lufs is None else (-28.5 <= integrated_lufs <= -23.5)
        peak_ok = True if true_peak_dbtp is None else (true_peak_dbtp <= -1.0)
    else:
        min_dur = max(0.5, requested_sec * 0.45) if requested_sec else 0.05
        max_dur = (requested_sec * 1.50 + 0.5) if requested_sec else 30.0
        dur_ok = min_dur <= duration <= max_dur
        vol_ok = mean_db > -55.0 and max_db > -35.0
        # Short 1.3-2.4s transient SFX at -16 LUFS / -1.5 dBTP under EBU R128 gating.
        lufs_ok = True if integrated_lufs is None else (-26.0 <= integrated_lufs <= -9.0)
        peak_ok = True if true_peak_dbtp is None else (true_peak_dbtp <= 0.5)

    ok = dur_ok and vol_ok and lufs_ok and peak_ok
    if ok:
        reason = "ok"
    elif not dur_ok:
        reason = f"duration_out_of_range(dur={duration:.3f}s,expected~{requested_sec}s)"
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
    overwrite: bool = True,
) -> dict[str, Any]:
    """Normalize raw 22s ambience loop to `-26 LUFS` / `-2.0 dBTP` / `LRA=7`, `44.1 kHz` stereo OGG.

    Uses a 35 ms wrap-around crossfade to guarantee a click-free loop seam, NEVER silence-trims,
    and runs two-pass linear `loudnorm` so gain stays constant across the loop boundary.
    """
    dur = install_mod.probe_duration_sec(raw_src, ffprobe_exe)
    seam = AMBIENCE_LOOP_CROSSFADE_SEC
    use_wrap = dur is not None and dur > seam * 4.0

    def _build_loop_prefix() -> str:
        assert dur is not None
        split_at = dur - seam
        return (
            f"[0:a]aformat=sample_rates=44100:channel_layouts=stereo,asplit=2[a][b];"
            f"[a]atrim=start={split_at:.4f}:end={dur:.4f},asetpts=PTS-STARTPTS[tail];"
            f"[b]atrim=start=0:end={split_at:.4f},asetpts=PTS-STARTPTS[body];"
            f"[tail][body]acrossfade=d={seam:.4f}:c1=tri:c2=tri"
        )

    base_loudnorm = (
        f"loudnorm=I={install_mod._format_num(AMBIENCE_LUFS)}"
        f":TP={install_mod._format_num(AMBIENCE_TRUE_PEAK_DBTP)}"
        f":LRA={install_mod._format_num(AMBIENCE_LRA)}"
    )

    # Pass 1: measure loudness on the loop-smoothed stereo signal.
    if use_wrap:
        fg1 = f"{_build_loop_prefix()},{base_loudnorm}:print_format=json[out]"
        pass1_cmd = [
            ffmpeg_exe,
            "-hide_banner",
            "-i",
            str(raw_src),
            "-vn",
            "-filter_complex",
            fg1,
            "-map",
            "[out]",
            "-f",
            "null",
            os.devnull,
        ]
    else:
        pass1_cmd = [
            ffmpeg_exe,
            "-hide_banner",
            "-i",
            str(raw_src),
            "-vn",
            "-af",
            f"aformat=sample_rates=44100:channel_layouts=stereo,{base_loudnorm}:print_format=json",
            "-f",
            "null",
            os.devnull,
        ]

    p1 = subprocess.run(pass1_cmd, capture_output=True, text=True, check=False, timeout=60)
    stats = _extract_loudnorm_json(p1.stderr) if p1.returncode == 0 else None

    if stats and all(
        k in stats and str(stats[k]) not in ("-inf", "inf", "nan")
        for k in ("input_i", "input_lra", "input_tp", "input_thresh", "target_offset")
    ):
        pass2_ln = (
            f"{base_loudnorm}"
            f":measured_I={stats['input_i']}"
            f":measured_LRA={stats['input_lra']}"
            f":measured_TP={stats['input_tp']}"
            f":measured_thresh={stats['input_thresh']}"
            f":offset={stats['target_offset']}"
            f":linear=true"
        )
    else:
        pass2_ln = base_loudnorm

    dst_ogg.parent.mkdir(parents=True, exist_ok=True)
    cmd: list[str] = [
        ffmpeg_exe,
        "-hide_banner",
        "-loglevel",
        "error",
        "-y" if overwrite else "-n",
        "-i",
        str(raw_src),
        "-vn",
    ]
    if use_wrap:
        fg2 = f"{_build_loop_prefix()},{pass2_ln}[out]"
        cmd.extend(["-filter_complex", fg2, "-map", "[out]"])
    else:
        cmd.extend(["-af", f"aformat=sample_rates=44100:channel_layouts=stereo,{pass2_ln}"])

    cmd.extend(
        [
            "-ar",
            "44100",
            "-ac",
            "2",
            "-c:a",
            "libvorbis",
            "-q:a",
            install_mod._format_num(install_mod.DEFAULT_VORBIS_QUALITY),
            str(dst_ogg),
        ]
    )
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=60)
    if proc.returncode != 0 or not dst_ogg.is_file() or dst_ogg.stat().st_size == 0:
        raise RuntimeError(f"ffmpeg ambience normalization failed for {raw_src}: {proc.stderr.strip()}")

    return probe_ogg_health(
        dst_ogg,
        ffmpeg_exe,
        ffprobe_exe,
        kind="ambience",
        requested_sec=spec.duration_sec,
    )


def normalize_sfx_to_ogg(
    install_mod: Any,
    spec: AudioAssetSpec,
    raw_src: Path,
    dst_ogg: Path,
    *,
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
    overwrite: bool = True,
) -> dict[str, Any]:
    """Normalize raw 192 kbps MP3 SFX to `-16 LUFS` / `-1.5 dBTP` `.ogg` (`libvorbis -q:a 5`, `44.1 kHz`)."""

    def _run_norm(use_trim: bool) -> None:
        job = install_mod.InstallJob(
            kind="sfx",
            target=dst_ogg.stem,
            src=raw_src,
            dst=dst_ogg,
        )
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
            overwrite=overwrite,
            ffprobe_exe=ffprobe_exe,
        )
        if "-c:a" in cmd and "-ar" not in cmd:
            ca_idx = cmd.index("-c:a")
            cmd[ca_idx:ca_idx] = ["-ar", "44100"]
        dst_ogg.parent.mkdir(parents=True, exist_ok=True)
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=60)
        if proc.returncode != 0 or not dst_ogg.is_file() or dst_ogg.stat().st_size == 0:
            raise RuntimeError(f"ffmpeg SFX normalization failed for {raw_src}: {proc.stderr.strip()}")

    _run_norm(True)
    health = probe_ogg_health(
        dst_ogg,
        ffmpeg_exe,
        ffprobe_exe,
        kind="sfx",
        requested_sec=spec.duration_sec,
    )
    min_expected_dur = max(0.50, spec.duration_sec * 0.45)
    if not health["ok"] or float(health.get("duration_sec", 0.0)) < min_expected_dur:
        _run_norm(False)
        health = probe_ogg_health(
            dst_ogg,
            ffmpeg_exe,
            ffprobe_exe,
            kind="sfx",
            requested_sec=spec.duration_sec,
        )
    return health


def normalize_spec_to_ogg(
    install_mod: Any,
    spec: AudioAssetSpec,
    raw_src: Path,
    dst_ogg: Path,
    *,
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
    overwrite: bool = True,
) -> dict[str, Any]:
    """Dispatch normalization for ambience loop vs combat SFX."""
    if spec.kind == "ambience":
        return normalize_ambience_to_ogg(
            install_mod,
            spec,
            raw_src,
            dst_ogg,
            ffmpeg_exe=ffmpeg_exe,
            ffprobe_exe=ffprobe_exe,
            overwrite=overwrite,
        )
    return normalize_sfx_to_ogg(
        install_mod,
        spec,
        raw_src,
        dst_ogg,
        ffmpeg_exe=ffmpeg_exe,
        ffprobe_exe=ffprobe_exe,
        overwrite=overwrite,
    )


def verify_all_installed(
    specs: list[AudioAssetSpec],
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
    workers: int = 4,
) -> dict[str, Any]:
    """Verify 100% of installed ambience & cinema SFX `.ogg` files via ffprobe + volumedetect + ebur128."""
    cat_stats: dict[str, dict[str, Any]] = {}
    failed_clips: list[dict[str, Any]] = []
    clip_reports: list[dict[str, Any]] = []

    def _check_one(spec: AudioAssetSpec) -> tuple[AudioAssetSpec, dict[str, Any]]:
        ogg_path = spec.install_dir / f"{spec.stem}.ogg"
        return spec, probe_ogg_health(
            ogg_path,
            ffmpeg_exe,
            ffprobe_exe,
            kind=spec.kind,
            requested_sec=spec.duration_sec,
        )

    with ThreadPoolExecutor(max_workers=max(1, min(workers, 8))) as pool:
        for spec, health in pool.map(_check_one, specs):
            st = cat_stats.setdefault(spec.category, {"count": 0, "ok": 0, "bytes": 0, "total_sec": 0.0})
            st["count"] += 1
            entry = {
                "stem": spec.stem,
                "kind": spec.kind,
                "category": spec.category,
                "path": str((spec.install_dir / f"{spec.stem}.ogg").relative_to(REPO_ROOT).as_posix()),
                "requested_sec": spec.duration_sec,
                **health,
            }
            clip_reports.append(entry)
            if health.get("ok"):
                st["ok"] += 1
                st["bytes"] += int(health.get("bytes", 0))
                st["total_sec"] += float(health.get("duration_sec", 0.0))
            else:
                failed_clips.append(entry)

    total_bytes = 0
    total_sec = 0.0
    for st in cat_stats.values():
        total_bytes += int(st["bytes"])
        total_sec += float(st["total_sec"])
        st["kb"] = round(st["bytes"] / 1024.0, 2)
        st["total_sec"] = round(st["total_sec"], 3)

    return {
        "specs_total": len(specs),
        "specs_ok": len(specs) - len(failed_clips),
        "total_bytes": total_bytes,
        "total_kb": round(total_bytes / 1024.0, 2),
        "total_duration_sec": round(total_sec, 3),
        "by_category": cat_stats,
        "failed_clips": failed_clips,
        "clips": clip_reports,
        "all_ok": len(failed_clips) == 0,
    }


def _normalize_only_token(token: str) -> str:
    """Normalize a `--only` filter token to bare stem name."""
    cleaned = token.strip().replace("\\", "/")
    if cleaned.endswith(".ogg"):
        cleaned = cleaned[:-4]
    if "/" in cleaned:
        cleaned = cleaned.rsplit("/", 1)[-1]
    return cleaned


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    ap = argparse.ArgumentParser(
        description="Creator Pack (192 kbps) Map Ambience Loops & Combat Cinematography/Ward SFX Generator.",
    )
    ap.add_argument(
        "--plan",
        action="store_true",
        help="Dry-run plan: validate all 15 specs and print duration/credit estimates (0 API calls).",
    )
    ap.add_argument(
        "--confirm-spend",
        action="store_true",
        help="Required to invoke live ElevenLabs Sound Effects v2 API calls (also normalizes & installs OGGs).",
    )
    ap.add_argument(
        "--workers",
        type=int,
        default=4,
        help="Concurrent worker threads (1..4, default: 4).",
    )
    ap.add_argument(
        "--only",
        default="",
        help="Optional stem or comma-separated list of stems to process (e.g. amb_misty_mountain_wind,ward_raise_bell).",
    )
    ap.add_argument(
        "--verify-only",
        action="store_true",
        help="Skip API calls; run full ffprobe/volumedetect/ebur128 verification on installed OGG files.",
    )
    ap.add_argument(
        "--out",
        default=str(DEFAULT_STAGING_DIR.relative_to(REPO_ROOT).as_posix()),
        help="Staging directory (default: build/vfx-sfx-staging/sfx_cinema_ambience).",
    )
    ap.add_argument(
        "--no-install",
        action="store_true",
        help="Stage normalized OGGs under --out/normalized/ without copying into assets/audio/.",
    )
    ap.add_argument(
        "--force",
        action="store_true",
        help="Regenerate raw MP3 even if cached under staging raw/.",
    )
    ap.add_argument(
        "--ffmpeg",
        default=None,
        help="Optional explicit path to ffmpeg executable.",
    )
    return ap.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    all_specs = build_all_specs()
    specs = list(all_specs)

    if args.only.strip():
        wanted = {_normalize_only_token(t) for t in args.only.split(",") if t.strip()}
        known = {s.stem for s in all_specs}
        unknown = sorted(wanted - known)
        if unknown:
            print(f"Error: unknown --only stem(s): {', '.join(unknown)}", file=sys.stderr)
            print(f"Valid stems ({len(known)}): {', '.join(sorted(known))}", file=sys.stderr)
            return 1
        specs = [s for s in all_specs if s.stem in wanted]

    out_dir = Path(args.out)
    if not out_dir.is_absolute():
        out_dir = (REPO_ROOT / out_dir).resolve()
    raw_dir = out_dir / "raw"
    norm_dir = out_dir / "normalized"

    install_mod = _load_install_audio_module()
    ffmpeg_exe = install_mod.resolve_ffmpeg(args.ffmpeg)
    ffprobe_exe = install_mod.resolve_ffprobe(ffmpeg_exe)

    if args.verify_only:
        if not ffmpeg_exe:
            print(install_mod.missing_ffmpeg_message(), file=sys.stderr)
            return 1
        vrep = verify_all_installed(specs, ffmpeg_exe, ffprobe_exe, workers=args.workers)
        print(json.dumps(vrep, indent=2))
        return 0 if vrep["all_ok"] else 1

    cat_order = [
        ("map_ambience", "Map Ambience Loops (-26 LUFS)"),
        ("ward_sfx", "Material Ward SFX (-16 LUFS)"),
        ("cinema_sfx", "Combat Cinema SFX (-16 LUFS)"),
    ]
    total_sec = sum(s.duration_sec for s in specs)
    uncached = [s for s in specs if args.force or not (raw_dir / f"{s.stem}.mp3").is_file()]
    uncached_sec = sum(s.duration_sec for s in uncached)
    est_worst_credits = uncached_sec * CONSERVATIVE_CREDITS_PER_SEC
    est_creator_credits = uncached_sec * OBSERVED_CREATOR_CREDITS_PER_SEC

    if args.plan or not args.confirm_spend:
        print("=== Map Ambience & Combat Cinema Creator Audio Plan (Dry Run — 0 API Calls) ===")
        print(f"Model:             {ELEVENLABS_MODEL_ID} ({ELEVENLABS_OUTPUT_FORMAT})")
        print(f"Selected clips:    {len(specs)} total ({len(specs) - len(uncached)} cached, {len(uncached)} to generate)")
        print(f"Total duration:    {total_sec:.2f}s (uncached: {uncached_sec:.2f}s)")
        print(
            f"Est. credits:      ~{est_creator_credits:,.0f} expected (@{OBSERVED_CREATOR_CREDITS_PER_SEC:.0f} cr/s) | "
            f"~{est_worst_credits:,.0f} worst-case (@{CONSERVATIVE_CREDITS_PER_SEC:.0f} cr/s)"
        )
        print(f"Hard credit cap:   <= {HARD_CREDIT_CAP:,} credits")
        print(f"Ambience dir:      {AMBIENCE_INSTALL_DIR}")
        print(f"Cinema SFX dir:    {CINEMA_SFX_INSTALL_DIR}")
        print(f"Staging dir:       {out_dir}")
        print(f"ffmpeg:            {ffmpeg_exe if ffmpeg_exe else 'NOT FOUND'}")
        print(f"ffprobe:           {ffprobe_exe if ffprobe_exe else 'NOT FOUND'}")
        print()
        print(f"  {'Category':<32}  {'Count':>5}  {'Duration':>9}  {'Exp. Cr':>9}  {'Max Cr':>9}")
        print(f"  {'-' * 32}  {'-' * 5}  {'-' * 9}  {'-' * 9}  {'-' * 9}")
        for ck, label in cat_order:
            grp = [s for s in specs if s.category == ck]
            if not grp:
                continue
            gsec = sum(s.duration_sec for s in grp)
            print(
                f"  {label:<32}  {len(grp):5d}  {gsec:8.2f}s  "
                f"{gsec * OBSERVED_CREATOR_CREDITS_PER_SEC:9.0f}  {gsec * CONSERVATIVE_CREDITS_PER_SEC:9.0f}"
            )
        print(f"  {'-' * 32}  {'-' * 5}  {'-' * 9}  {'-' * 9}  {'-' * 9}")
        print(
            f"  {'TOTAL':<32}  {len(specs):5d}  {total_sec:8.2f}s  "
            f"{total_sec * OBSERVED_CREATOR_CREDITS_PER_SEC:9.0f}  {total_sec * CONSERVATIVE_CREDITS_PER_SEC:9.0f}"
        )
        print()
        for idx, sp in enumerate(specs, start=1):
            cached_tag = "CACHED" if (raw_dir / f"{sp.stem}.mp3").is_file() and not args.force else "NEW"
            loop_tag = "loop" if sp.loop else "1shot"
            print(f"  {idx:02d}. [{cached_tag:<6}] {sp.stem:<30} ({sp.duration_sec:5.2f}s, {loop_tag:<5}) [{sp.category}]")
        if est_worst_credits > HARD_CREDIT_CAP:
            print(
                f"\nERROR: Worst-case credits ({est_worst_credits:.0f}) exceed HARD_CREDIT_CAP ({HARD_CREDIT_CAP})!",
                file=sys.stderr,
            )
            return 2
        if not args.plan:
            print("\nNo API calls made. Pass `--confirm-spend` to execute live generation.")
        return 0

    if not ffmpeg_exe:
        print(install_mod.missing_ffmpeg_message(), file=sys.stderr)
        return 1

    if est_worst_credits > HARD_CREDIT_CAP:
        print(
            f"Error: worst-case uncached spend ({est_worst_credits:.0f} credits) exceeds HARD_CREDIT_CAP ({HARD_CREDIT_CAP}).",
            file=sys.stderr,
        )
        return 1

    api_key = resolve_elevenlabs_api_key()
    sub_before = query_subscription(api_key)
    print(
        f"[Subscription BEFORE] tier={sub_before['tier']} used={sub_before['character_count']:,} / "
        f"{sub_before['character_limit']:,} (remaining={sub_before['remaining']:,})",
        flush=True,
    )
    if est_worst_credits > sub_before["remaining"]:
        print(
            f"Error: worst-case uncached spend ({est_worst_credits:.0f}) exceeds remaining credits ({sub_before['remaining']}).",
            file=sys.stderr,
        )
        return 1

    raw_dir.mkdir(parents=True, exist_ok=True)
    norm_dir.mkdir(parents=True, exist_ok=True)

    lock = threading.Lock()
    progress = {"done": 0, "generated": 0, "cached": 0, "retried": 0, "failed": 0}

    def _process_one(spec: AudioAssetSpec) -> dict[str, Any]:
        raw_mp3 = raw_dir / f"{spec.stem}.mp3"
        staged_ogg = norm_dir / f"{spec.stem}.ogg"
        raw_mp3.parent.mkdir(parents=True, exist_ok=True)

        did_generate = False
        retried = False
        health: dict[str, Any] = {"ok": False}

        for attempt in range(2):
            need_api = args.force or not raw_mp3.is_file() or raw_mp3.stat().st_size == 0 or attempt > 0
            if need_api:
                audio_bytes = call_elevenlabs_sfx(spec, api_key)
                if len(audio_bytes) < 512:
                    raise RuntimeError(f"Tiny ElevenLabs payload ({len(audio_bytes)} bytes) for {spec.stem}")
                raw_mp3.write_bytes(audio_bytes)
                did_generate = True
                if attempt > 0:
                    retried = True

            health = normalize_spec_to_ogg(
                install_mod,
                spec,
                raw_mp3,
                staged_ogg,
                ffmpeg_exe=ffmpeg_exe,
                ffprobe_exe=ffprobe_exe,
                overwrite=True,
            )
            if health["ok"]:
                break

        with lock:
            progress["done"] += 1
            if did_generate:
                progress["generated"] += 1
            else:
                progress["cached"] += 1
            if retried:
                progress["retried"] += 1
            if not health["ok"]:
                progress["failed"] += 1
            tag = "GEN" if did_generate else "CACHE"
            if retried:
                tag += "+RETRY"
            if not health["ok"]:
                tag = f"FAIL({health.get('reason')})"
            lufs_s = f"{health['integrated_lufs']:.1f}LUFS" if health.get("integrated_lufs") is not None else "n/a"
            tp_s = f"{health['true_peak_dbtp']:.1f}dBTP" if health.get("true_peak_dbtp") is not None else "n/a"
            print(
                f"[{progress['done']:02d}/{len(specs):02d}] {tag:<10} {spec.stem:<30} "
                f"dur={health.get('duration_sec', 0):5.2f}s {lufs_s:>9} {tp_s:>9} bytes={health.get('bytes', 0)}",
                flush=True,
            )

        return {
            "stem": spec.stem,
            "kind": spec.kind,
            "category": spec.category,
            "requested_sec": spec.duration_sec,
            "loop": spec.loop,
            "prompt_influence": spec.prompt_influence,
            "prompt": spec.prompt,
            "generated_this_run": did_generate,
            "retried": retried,
            "raw_mp3": str(raw_mp3.relative_to(REPO_ROOT).as_posix()),
            "staged_ogg": str(staged_ogg.relative_to(REPO_ROOT).as_posix()),
            "install_ogg": str((spec.install_dir / f"{spec.stem}.ogg").relative_to(REPO_ROOT).as_posix()),
            "health": health,
        }

    workers = max(1, min(int(args.workers), 4))
    results_by_stem: dict[str, dict[str, Any]] = {}
    errors: list[tuple[str, str]] = []

    with ThreadPoolExecutor(max_workers=workers) as pool:
        futs = {pool.submit(_process_one, sp): sp for sp in specs}
        for fut in as_completed(futs):
            sp = futs[fut]
            try:
                results_by_stem[sp.stem] = fut.result()
            except Exception as exc:
                errors.append((sp.stem, str(exc)))
                with lock:
                    progress["done"] += 1
                    progress["failed"] += 1
                    print(f"[{progress['done']:02d}/{len(specs):02d}] ERROR      {sp.stem}: {exc}", flush=True)

    sub_after = query_subscription(api_key)
    credits_delta = sub_after["character_count"] - sub_before["character_count"]
    gen_sec = sum(
        s.duration_sec for s in specs if results_by_stem.get(s.stem, {}).get("generated_this_run")
    )
    actual_cr_per_sec = (credits_delta / gen_sec) if gen_sec > 0 else 0.0
    print(
        f"\n[Subscription AFTER]  tier={sub_after['tier']} used={sub_after['character_count']:,} / "
        f"{sub_after['character_limit']:,} (remaining={sub_after['remaining']:,}) | "
        f"delta={credits_delta:,} credits ({actual_cr_per_sec:.2f} cr/s over {gen_sec:.2f}s generated)",
        flush=True,
    )

    ordered_entries = [results_by_stem[s.stem] for s in specs if s.stem in results_by_stem]
    unhealthy = [e["stem"] for e in ordered_entries if not e["health"].get("ok")]

    installed_count = 0
    if not args.no_install and not errors and not unhealthy:
        for sp in specs:
            sp.install_dir.mkdir(parents=True, exist_ok=True)
            staged_ogg = norm_dir / f"{sp.stem}.ogg"
            dest_ogg = sp.install_dir / f"{sp.stem}.ogg"
            shutil.copy2(staged_ogg, dest_ogg)
            installed_count += 1
        print(
            f"[Install] Installed {installed_count} Creator-master OGG files into "
            f"{AMBIENCE_INSTALL_DIR.relative_to(REPO_ROOT).as_posix()}/ and "
            f"{CINEMA_SFX_INSTALL_DIR.relative_to(REPO_ROOT).as_posix()}/",
            flush=True,
        )

    verify_report: dict[str, Any] | None = None
    if not args.no_install and not errors and not unhealthy:
        verify_report = verify_all_installed(specs, ffmpeg_exe, ffprobe_exe, workers=workers)
        print(
            f"[Verify] ok={verify_report['specs_ok']}/{verify_report['specs_total']} | "
            f"total_kb={verify_report['total_kb']} KB | total_dur={verify_report['total_duration_sec']}s",
            flush=True,
        )

    manifest = {
        "generated_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "model_id": ELEVENLABS_MODEL_ID,
        "output_format": ELEVENLABS_OUTPUT_FORMAT,
        "subscription_before": sub_before,
        "subscription_after": sub_after,
        "credits_spent_this_run": credits_delta,
        "generated_sec_this_run": round(gen_sec, 2),
        "actual_credits_per_sec": round(actual_cr_per_sec, 2),
        "summary": progress,
        "installed_count": installed_count,
        "verify_report": verify_report,
        "errors": [{"stem": st, "error": err} for st, err in errors],
        "unhealthy": unhealthy,
        "stems": ordered_entries,
    }
    manifest_path = out_dir / "sfx_cinema_ambience_manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Manifest written: {manifest_path}", flush=True)

    if errors or unhealthy or (verify_report is not None and not verify_report["all_ok"]):
        print(f"FAILED: {len(errors)} error(s), {len(unhealthy)} unhealthy clip(s).", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
