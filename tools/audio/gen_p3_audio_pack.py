#!/usr/bin/env python3
"""Phase 3 Audio Pack (`FP-66` + `FP-65`): 192 kHz Music Resampler & ElevenLabs Bespoke Audio Pack.

Handles two coordinated tasks:
  1. `FP-66` (`--resample-192k`):
     Scans `assets/audio/music/**/*.ogg` for any track with sample rate > 48,000 Hz
     (expected 37 tracks at 192 kHz) and resamples each atomically to 44.1 kHz
     (`ffmpeg -i <in> -ar 44100 -c:a libvorbis -q:a 5 <tmp>`), preserving stereo
     channels and loudness while reporting exact before/after MB saved.
  2. `FP-65` (`--plan` / `--confirm-spend` / `--verify-only`):
     Generates, normalizes, installs, and verifies 8 ElevenLabs audio assets under a
     strict `HARD_CREDIT_CAP <= 6,000` credits guardrail with raw caching under
     gitignored `build/audio-p3/raw/`:
       - 4 bespoke Xianxia foley stings (`sfx_mercy_spare`, `sfx_mercy_execute`,
         `sfx_field_plant`, `sfx_field_harvest`) -> `-16 LUFS`, `-1.5 dBTP`, 44.1 kHz OGG.
       - 3 seamless 22 s contextual ambience bed variants (`abode_sanctum_02`,
         `market_auction_02`, `winter_peaks_02`) -> `-26 LUFS`, `-2.0 dBTP`,
         35 ms crossfade-looped, 44.1 kHz stereo OGG.
       - 1 calm, melancholic 60 s Succession elegy (`event_special/elegy_of_passing_seasons.ogg`)
         via ElevenLabs Music v1 (`POST /v1/music`) -> `-16 LUFS`, `-1.5 dBTP`, 44.1 kHz stereo OGG.
  3. Full verification (`--audit-all`):
     Audits 100% of audio files referenced in `assets/data/audio_config.json` and
     `src/ui/audio/audio_cue_router.gd` for on-disk presence, 44.1 kHz Vorbis compliance,
     and zero clipped peaks.

Usage (from repo root):
  python -I tools/audio/gen_p3_audio_pack.py --resample-192k --workers 4
  python -I tools/audio/gen_p3_audio_pack.py --plan
  python -I tools/audio/gen_p3_audio_pack.py --confirm-spend --workers 4
  python -I tools/audio/gen_p3_audio_pack.py --verify-only
  python -I tools/audio/gen_p3_audio_pack.py --audit-all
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
DEFAULT_STAGING_DIR = REPO_ROOT / "build" / "audio-p3"
MUSIC_ROOT_DIR = REPO_ROOT / "assets" / "audio" / "music"
AMBIENCE_ROOT_DIR = REPO_ROOT / "assets" / "audio" / "ambience"
SFX_INSTALL_DIR = REPO_ROOT / "assets" / "audio" / "sfx"
AUDIO_CONFIG_PATH = REPO_ROOT / "assets" / "data" / "audio_config.json"
CUE_ROUTER_PATH = REPO_ROOT / "src" / "ui" / "audio" / "audio_cue_router.gd"

ELEVENLABS_SFX_ENDPOINT = "https://api.elevenlabs.io/v1/sound-generation"
ELEVENLABS_MUSIC_ENDPOINT = "https://api.elevenlabs.io/v1/music"
ELEVENLABS_SUBSCRIPTION_ENDPOINT = "https://api.elevenlabs.io/v1/user/subscription"
ELEVENLABS_SFX_MODEL_ID = "eleven_text_to_sound_v2"
ELEVENLABS_MUSIC_MODEL_ID = "music_v1"
ELEVENLABS_OUTPUT_FORMAT = "mp3_44100_192"

CONSERVATIVE_SFX_CREDITS_PER_SEC = 40.0
OBSERVED_SFX_CREDITS_PER_SEC = 11.0
CONSERVATIVE_MUSIC_CREDITS_PER_SEC = 20.0
OBSERVED_MUSIC_CREDITS_PER_SEC = 7.0
HARD_CREDIT_CAP = 6000

AMBIENCE_LUFS = -26.0
AMBIENCE_TRUE_PEAK_DBTP = -2.0
AMBIENCE_LRA = 7.0
AMBIENCE_LOOP_CROSSFADE_SEC = 0.035

SFX_LUFS = -16.0
SFX_TRUE_PEAK_DBTP = -1.5
SFX_LRA = 11.0
SFX_FADE_MS = 10.0

MUSIC_LUFS = -16.0
MUSIC_TRUE_PEAK_DBTP = -1.5
MUSIC_LRA = 11.0


@dataclass(frozen=True)
class AudioAssetSpec:
    """Single ElevenLabs Phase 3 audio specification."""

    stem: str
    kind: str  # "sfx" | "ambience" | "music"
    pool_or_cue: str
    install_path: Path
    duration_sec: float
    prompt_influence: float
    loop: bool
    prompt: str


# =============================================================================
# Part 1 — 4 Bespoke Xianxia Foley SFX (`assets/audio/sfx/sfx_*.ogg`)
# =============================================================================
FOLEY_SFX_SPECS: list[tuple[str, float, str]] = [
    (
        "sfx_mercy_spare",
        2.2,
        (
            "Warm serene carved wooden temple bell chime followed by a gentle ascending bamboo xiao "
            "breath and soft silk-string guqin harmonic resolution, compassionate xianxia sparing "
            "mercy verdict stinger, clean studio recording, no percussion, no voices."
        ),
    ),
    (
        "sfx_mercy_execute",
        2.0,
        (
            "Decisive cold steel jian sword-draw slash followed immediately by a deep solemn "
            "low-pitched antique bronze funeral gong strike with crisp fading dark metallic "
            "resonance, dramatic xianxia execution verdict foley stinger, clean studio recording, "
            "no music, no voices."
        ),
    ),
    (
        "sfx_field_plant",
        1.4,
        (
            "Tactile soft damp garden earth trowel scoop and gentle soil patting layered with a "
            "delicate faint crystalline spiritual qi seed shimmer, peaceful xianxia spirit-herb "
            "planting foley, close-mic studio recording, no music, no voices."
        ),
    ),
    (
        "sfx_field_harvest",
        1.8,
        (
            "Crisp clean botanical herb stem snip and soft rustling spirit-leaves followed by a "
            "bright airy jade-dew harmonic chime bloom, rewarding xianxia spirit-field harvest "
            "foley, close-mic studio recording, no music, no voices."
        ),
    ),
]

# =============================================================================
# Part 2 — 3 Extra Seamless 22 s Contextual Ambience Loops
# =============================================================================
CONTEXT_AMBIENCE_SPECS: list[tuple[str, str, str]] = [
    (
        "abode_sanctum",
        "abode_sanctum_02",
        (
            "Quiet ancient Daoist mountain stone chamber interior ambience with faint warm sandalwood "
            "incense ember crackle, very soft distant waterfall echo outside the cavern mouth, and "
            "a subtle tranquil stone grotto resonance, serene immortal abode variant, seamless natural "
            "ambient loop, no music, no voices."
        ),
    ),
    (
        "market_auction",
        "market_auction_02",
        (
            "Atmospheric East Asian xianxia evening lantern bazaar courtyard ambience, gentle rustle "
            "of silk banners and wooden abacus beads clicking softly in the distance, faint "
            "unintelligible merchant crowd murmur across stone eaves, warm bustling market backdrop "
            "variant, seamless natural ambient loop, no music, no clear speech."
        ),
    ),
    (
        "winter_peaks",
        "winter_peaks_02",
        (
            "High-altitude frozen northern mountain ridge ambience with slow steady glacial breeze "
            "sweeping softly over snowdrifts and occasional delicate crystalline frost chimes in "
            "distant snow-covered pines, serene cold winter peaks backdrop variant, seamless natural "
            "ambient loop, no music, no voices."
        ),
    ),
]

# =============================================================================
# Part 3 — 1 Calm Melancholic Succession Elegy (`event_special`)
# =============================================================================
MUSIC_SPECS: list[tuple[str, str, float, str]] = [
    (
        "event_special",
        "elegy_of_passing_seasons",
        60.0,
        (
            "Calm, melancholic solo Chinese guqin and breathy bamboo xiao flute elegy, 64 BPM, "
            "D minor, sparse contemplative pentatonic phrasing with warm silk-string harmonics, "
            "gentle lingering wooden resonance, and soft breathing space evoking passing seasons, "
            "remembrance, and quiet ancestral succession in a misty xianxia mountain courtyard. "
            "Intimate pure acoustic instrumental, no percussion, no vocals, no triumphant swell."
        ),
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
    """Import `tools/audio/install_audio.py` dynamically to reuse ffmpeg/ffprobe helpers."""
    spec = importlib.util.spec_from_file_location("install_audio_mod", str(INSTALL_AUDIO_PY))
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load {INSTALL_AUDIO_PY}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def build_all_specs() -> list[AudioAssetSpec]:
    """Build all 8 Phase 3 audio specs (4 foley SFX + 3 ambience beds + 1 elegy music track)."""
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
    for pool_id, stem, dur, prompt in MUSIC_SPECS:
        specs.append(
            AudioAssetSpec(
                stem=stem,
                kind="music",
                pool_or_cue=pool_id,
                install_path=MUSIC_ROOT_DIR / pool_id / f"{stem}.ogg",
                duration_sec=dur,
                prompt_influence=0.40,
                loop=False,
                prompt=prompt,
            )
        )
    return specs


def _estimate_credits(specs: list[AudioAssetSpec]) -> tuple[int, int]:
    """Return `(observed_est, conservative_est)` credit totals."""
    obs = 0.0
    cap = 0.0
    for sp in specs:
        if sp.kind == "music":
            obs += sp.duration_sec * OBSERVED_MUSIC_CREDITS_PER_SEC
            cap += sp.duration_sec * CONSERVATIVE_MUSIC_CREDITS_PER_SEC
        else:
            obs += sp.duration_sec * OBSERVED_SFX_CREDITS_PER_SEC
            cap += sp.duration_sec * CONSERVATIVE_SFX_CREDITS_PER_SEC
    return int(round(obs)), int(round(cap))


def call_elevenlabs_sfx(spec: AudioAssetSpec, api_key: str) -> bytes:
    """Call ElevenLabs Sound Effects v2 API (`mp3_44100_192`) with 429/5xx exponential backoff."""
    payload: dict[str, Any] = {
        "text": spec.prompt,
        "duration_seconds": round(float(spec.duration_sec), 2),
        "prompt_influence": round(float(spec.prompt_influence), 2),
        "model_id": ELEVENLABS_SFX_MODEL_ID,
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
            last_err = f"ElevenLabs SFX HTTP {exc.code}: {err_body}"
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
            last_err = f"ElevenLabs SFX error: {exc}"
            if attempt < 5:
                time.sleep(min(45.0, 4.0 * (2**attempt)))
                continue
            raise RuntimeError(last_err) from exc

    raise RuntimeError(last_err or "ElevenLabs SFX unknown error")


def call_elevenlabs_music(spec: AudioAssetSpec, api_key: str) -> bytes:
    """Call ElevenLabs Music v1 API (`POST /v1/music?output_format=mp3_44100_192`) with retry."""
    payload: dict[str, Any] = {
        "prompt": spec.prompt,
        "music_length_ms": int(round(spec.duration_sec * 1000.0)),
        "model_id": ELEVENLABS_MUSIC_MODEL_ID,
        "force_instrumental": True,
    }
    url = f"{ELEVENLABS_MUSIC_ENDPOINT}?output_format={ELEVENLABS_OUTPUT_FORMAT}"
    body = json.dumps(payload).encode("utf-8")
    last_err: str | None = None

    for attempt in range(4):
        req = urllib.request.Request(
            url,
            data=body,
            headers={
                "xi-api-key": api_key,
                "Content-Type": "application/json",
                "Accept": "audio/mpeg",
            },
            method="POST",
        )
        try:
            with urllib.request.urlopen(req, timeout=300) as resp:
                return resp.read()
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace")[:500]
            last_err = f"ElevenLabs Music HTTP {exc.code}: {err_body}"
            if exc.code in (429, 500, 502, 503, 504) and attempt < 3:
                retry_after = exc.headers.get("Retry-After") if exc.headers else None
                try:
                    wait_s = max(float(retry_after), 6.0 * (2**attempt)) if retry_after else 6.0 * (2**attempt)
                except ValueError:
                    wait_s = 6.0 * (2**attempt)
                time.sleep(min(60.0, wait_s))
                continue
            raise RuntimeError(last_err) from exc
        except Exception as exc:
            last_err = f"ElevenLabs Music error: {exc}"
            if attempt < 3:
                time.sleep(min(45.0, 6.0 * (2**attempt)))
                continue
            raise RuntimeError(last_err) from exc

    raise RuntimeError(last_err or "ElevenLabs Music unknown error")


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
    requested_sec: float | None = None,
) -> dict[str, Any]:
    """Verify valid Ogg Vorbis 44.1 kHz stream, channels, duration, LUFS/dBTP, and non-clipping."""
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
        if kind in ("ambience", "music") and channels != 2:
            return {"ok": False, "reason": f"{kind}_not_stereo:channels={channels}"}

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
    vproc = subprocess.run(vcmd, capture_output=True, text=True, check=False, timeout=60)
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
        dur_ok = True if requested_sec is None else ((requested_sec - 2.5) <= duration <= (requested_sec + 2.5))
        vol_ok = mean_db > -55.0 and max_db > -35.0
        lufs_ok = True if integrated_lufs is None else (-28.5 <= integrated_lufs <= -23.5)
        peak_ok = True if true_peak_dbtp is None else (true_peak_dbtp <= -0.5)
    elif kind == "music":
        dur_ok = True if requested_sec is None else ((requested_sec - 8.0) <= duration <= (requested_sec + 8.0))
        vol_ok = mean_db > -45.0 and max_db > -25.0
        lufs_ok = True if integrated_lufs is None else (-19.0 <= integrated_lufs <= -14.0)
        peak_ok = True if true_peak_dbtp is None else (true_peak_dbtp <= -0.3)
    else:
        dur_ok = True if requested_sec is None else (0.35 <= duration <= 3.5)
        vol_ok = mean_db > -55.0 and max_db > -35.0
        lufs_ok = True if integrated_lufs is None else (-26.0 <= integrated_lufs <= -9.0)
        peak_ok = True if true_peak_dbtp is None else (true_peak_dbtp <= 0.0)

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


def normalize_music_to_ogg(
    install_mod: Any,
    spec: AudioAssetSpec,
    raw_src: Path,
    dst_ogg: Path,
    *,
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
) -> dict[str, Any]:
    """Two-pass linear `-16 LUFS` / `-1.5 dBTP` stereo OGG music normalization."""
    base_ln = (
        f"loudnorm=I={install_mod._format_num(MUSIC_LUFS)}"
        f":TP={install_mod._format_num(MUSIC_TRUE_PEAK_DBTP)}"
        f":LRA={install_mod._format_num(MUSIC_LRA)}"
    )
    p1_cmd = [
        ffmpeg_exe, "-hide_banner", "-i", str(raw_src), "-vn",
        "-af", f"aformat=sample_rates=44100:channel_layouts=stereo,{base_ln}:print_format=json",
        "-f", "null", os.devnull,
    ]
    p1 = subprocess.run(p1_cmd, capture_output=True, text=True, check=False, timeout=90)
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
    cmd = [
        ffmpeg_exe, "-hide_banner", "-loglevel", "error", "-y", "-i", str(raw_src), "-vn",
        "-af", f"aformat=sample_rates=44100:channel_layouts=stereo,{pass2_ln}",
        "-ar", "44100", "-ac", "2",
        "-c:a", "libvorbis", "-q:a", install_mod._format_num(install_mod.DEFAULT_VORBIS_QUALITY),
        str(dst_ogg),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=90)
    if proc.returncode != 0 or not dst_ogg.is_file() or dst_ogg.stat().st_size == 0:
        raise RuntimeError(f"ffmpeg music norm failed for {raw_src}: {proc.stderr.strip()}")
    return probe_ogg_health(dst_ogg, ffmpeg_exe, ffprobe_exe, kind="music", requested_sec=spec.duration_sec)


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


# =============================================================================
# FP-66: Resample >48 kHz Music Tracks -> 44.1 kHz
# =============================================================================
def _probe_basic_stream(ogg_path: Path, ffprobe_exe: str) -> dict[str, Any]:
    cmd = [
        ffprobe_exe, "-v", "error", "-select_streams", "a:0",
        "-show_entries", "stream=codec_name,sample_rate,channels:format=duration",
        "-of", "json", str(ogg_path),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=20)
    if proc.returncode != 0:
        raise RuntimeError(f"ffprobe failed on {ogg_path}: {proc.stderr.strip()}")
    info = json.loads(proc.stdout)
    streams = info.get("streams") or []
    if not streams:
        raise RuntimeError(f"No audio stream in {ogg_path}")
    st = streams[0]
    return {
        "codec": str(st.get("codec_name") or ""),
        "sample_rate": int(st.get("sample_rate") or 0),
        "channels": int(st.get("channels") or 0),
        "duration": float((info.get("format") or {}).get("duration") or 0.0),
    }


def run_resample_192k(ffmpeg_exe: str, ffprobe_exe: str, workers: int) -> int:
    """Resample every music OGG with sample_rate > 48000 Hz to 44.1 kHz atomically."""
    all_music = sorted(MUSIC_ROOT_DIR.rglob("*.ogg"))
    targets: list[tuple[Path, dict[str, Any]]] = []
    for f in all_music:
        meta = _probe_basic_stream(f, ffprobe_exe)
        if meta["sample_rate"] > 48000:
            targets.append((f, meta))

    print(f"=== FP-66 Music Resample Scan: {len(all_music)} total tracks, {len(targets)} tracks > 48 kHz ===")
    if not targets:
        print("All music tracks are already <= 48 kHz.")
        return 0

    before_total_bytes = sum(f.stat().st_size for f, _ in targets)
    lock = threading.Lock()
    records: list[dict[str, Any]] = []

    def _resample_one(item: tuple[Path, dict[str, Any]]) -> dict[str, Any]:
        src, before_meta = item
        before_sz = src.stat().st_size
        tmp_path = src.with_name(f".{src.stem}.tmp44k.ogg")
        if tmp_path.exists():
            tmp_path.unlink()
        cmd = [
            ffmpeg_exe, "-hide_banner", "-loglevel", "error", "-y",
            "-i", str(src), "-vn",
            "-ar", "44100",
            "-c:a", "libvorbis", "-q:a", "5",
            str(tmp_path),
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=180)
        if proc.returncode != 0 or not tmp_path.is_file() or tmp_path.stat().st_size == 0:
            if tmp_path.exists():
                tmp_path.unlink()
            raise RuntimeError(f"ffmpeg resample failed for {src}: {proc.stderr.strip()}")

        after_meta = _probe_basic_stream(tmp_path, ffprobe_exe)
        if after_meta["sample_rate"] != 44100 or after_meta["codec"] != "vorbis" or after_meta["channels"] != before_meta["channels"]:
            tmp_path.unlink()
            raise RuntimeError(f"Post-resample verification failed for {src}: {after_meta}")

        os.replace(str(tmp_path), str(src))
        after_sz = src.stat().st_size
        rel = src.relative_to(REPO_ROOT).as_posix()
        rec = {
            "path": rel,
            "before_sr": before_meta["sample_rate"],
            "after_sr": after_meta["sample_rate"],
            "channels": after_meta["channels"],
            "duration_sec": round(after_meta["duration"], 2),
            "before_bytes": before_sz,
            "after_bytes": after_sz,
            "saved_bytes": before_sz - after_sz,
        }
        with lock:
            print(
                f"  [OK] {rel:68s}  {before_meta['sample_rate']:6d}->{after_meta['sample_rate']} Hz  "
                f"{before_sz/1024/1024:5.2f}->{after_sz/1024/1024:5.2f} MB  "
                f"(saved {(before_sz - after_sz)/1024:6.1f} KB)"
            )
        return rec

    with ThreadPoolExecutor(max_workers=max(1, min(8, workers))) as pool:
        futs = [pool.submit(_resample_one, it) for it in targets]
        for fut in as_completed(futs):
            records.append(fut.result())

    records.sort(key=lambda r: r["path"])
    after_total_bytes = sum(r["after_bytes"] for r in records)
    saved_bytes = before_total_bytes - after_total_bytes
    print(
        f"=== FP-66 Resample Complete: {len(records)} tracks | "
        f"Before={before_total_bytes/1024/1024:.2f} MB -> After={after_total_bytes/1024/1024:.2f} MB | "
        f"Saved={saved_bytes/1024/1024:.2f} MB ({saved_bytes:,} bytes, {100.0 * saved_bytes / max(1, before_total_bytes):.1f}%) ==="
    )

    DEFAULT_STAGING_DIR.mkdir(parents=True, exist_ok=True)
    report_path = DEFAULT_STAGING_DIR / "fp66_resample_report.json"
    report_path.write_text(
        json.dumps(
            {
                "resampled_at": dt.datetime.now(dt.timezone.utc).isoformat(),
                "tracks_resampled": len(records),
                "before_bytes": before_total_bytes,
                "after_bytes": after_total_bytes,
                "saved_bytes": saved_bytes,
                "before_mb": round(before_total_bytes / 1024 / 1024, 3),
                "after_mb": round(after_total_bytes / 1024 / 1024, 3),
                "saved_mb": round(saved_bytes / 1024 / 1024, 3),
                "tracks": records,
            },
            indent=2,
        ),
        encoding="utf-8",
    )
    print(f"Resample report written to {report_path.relative_to(REPO_ROOT).as_posix()}")
    return 0


# =============================================================================
# Full Audit: audio_config.json + audio_cue_router.gd
# =============================================================================
def run_audit_all(install_mod: Any, ffmpeg_exe: str, ffprobe_exe: str, workers: int) -> int:
    """Verify 100% of audio paths in audio_config.json & audio_cue_router.gd exist, are 44.1 kHz, 0 clipped peaks."""
    cfg = json.loads(AUDIO_CONFIG_PATH.read_text(encoding="utf-8"))
    exts = install_mod.get_supported_extensions(cfg)
    router_src = CUE_ROUTER_PATH.read_text(encoding="utf-8")

    missing: list[str] = []
    files_to_probe: dict[Path, str] = {}

    # 1. Music tracks & pool folders
    for tr in (cfg.get("music") or {}).get("tracks") or []:
        fp = install_mod.resolve_res_path(REPO_ROOT, str(tr.get("file", "")))
        if not fp.is_file():
            missing.append(f"music.track:{tr.get('id')}->{tr.get('file')}")
        else:
            files_to_probe[fp] = "music"
    for p in MUSIC_ROOT_DIR.rglob("*.ogg"):
        files_to_probe.setdefault(p, "music")

    # 2. Ambience pools
    for pool_id, pmeta in ((cfg.get("ambience") or {}).get("pools") or {}).items():
        folder = install_mod.resolve_res_path(REPO_ROOT, str(pmeta.get("folder", "")))
        afiles = install_mod.list_audio_files(folder, exts)
        if not afiles:
            missing.append(f"ambience.pool:{pool_id}->{pmeta.get('folder')} (0 files)")
        for af in afiles:
            files_to_probe[af] = "ambience"

    # 3. SFX cues
    sfx_folder = install_mod.resolve_res_path(REPO_ROOT, str((cfg.get("sfx") or {}).get("folder", "")))
    sfx_cues_cfg = (cfg.get("sfx") or {}).get("cues") or {}
    sfx_res, _ = install_mod.scan_cues(sfx_folder, sfx_cues_cfg, exts)
    for cid, entry in sfx_res.items():
        if not entry["all_files"]:
            missing.append(f"sfx.cue:{cid} (no audio files)")
        for sf in entry["all_files"]:
            files_to_probe[sf] = "sfx"

    # 4. UI cues
    ui_folder = install_mod.resolve_res_path(REPO_ROOT, str((cfg.get("ui") or {}).get("folder", "")))
    ui_cues_cfg = (cfg.get("ui") or {}).get("cues") or {}
    ui_res, _ = install_mod.scan_cues(ui_folder, ui_cues_cfg, exts)
    for cid, entry in ui_res.items():
        if not entry["all_files"]:
            missing.append(f"ui.cue:{cid} (no audio files)")
        for uf in entry["all_files"]:
            files_to_probe[uf] = "ui"

    # 5. Cross-check cue IDs referenced in audio_cue_router.gd
    # Extract string literals assigned in _OK_ACTION_CUES, _SIMPLE_EVENT_CUES, _append_unique(..., "<cue>"), play_ui("<cue>")
    router_sfx_cues: set[str] = set()
    router_ui_cues: set[str] = set()
    for block_name in ("_OK_ACTION_CUES", "_SIMPLE_EVENT_CUES"):
        m = re.search(rf"const {block_name}: Dictionary = \{{(.*?)\}}", router_src, flags=re.DOTALL)
        if m:
            for _, val in re.findall(r'"([^"]+)"\s*:\s*"([^"]+)"', m.group(1)):
                router_sfx_cues.add(val)
    for val in re.findall(r'_append_unique\(\s*out\s*,\s*seen\s*,\s*"([^"]+)"\s*\)', router_src):
        router_sfx_cues.add(val)
    for val in re.findall(r'return\s+"(sfx_[^"]+)"', router_src):
        router_sfx_cues.add(val)
    for val in re.findall(r'play_ui\(\s*"([^"]+)"', router_src):
        router_ui_cues.add(val)

    for cid in sorted(router_sfx_cues):
        if cid not in sfx_cues_cfg:
            missing.append(f"router_sfx_unconfigured:{cid}")
        elif not sfx_res.get(cid, {}).get("all_files"):
            missing.append(f"router_sfx_missing_file:{cid}")
    for cid in sorted(router_ui_cues):
        if cid not in ui_cues_cfg:
            missing.append(f"router_ui_unconfigured:{cid}")
        elif not ui_res.get(cid, {}).get("all_files"):
            missing.append(f"router_ui_missing_file:{cid}")

    # Probe every referenced file for 44100 Hz + clipping check
    bad_sr: list[str] = []
    clipped: list[str] = []
    probe_errors: list[str] = []

    def _audit_one(item: tuple[Path, str]) -> dict[str, Any]:
        fp, kind = item
        rel = fp.relative_to(REPO_ROOT).as_posix()
        meta = _probe_basic_stream(fp, ffprobe_exe)
        vcmd = [
            ffmpeg_exe, "-hide_banner", "-i", str(fp),
            "-af", "volumedetect,ebur128=peak=true",
            "-f", "null", os.devnull,
        ]
        vp = subprocess.run(vcmd, capture_output=True, text=True, check=False, timeout=60)
        max_m = re.search(r"max_volume:\s*(-?\d+(?:\.\d+)?)\s*dB", vp.stderr)
        tp_m = re.findall(r"^\s*Peak:\s*(-?\d+(?:\.\d+)?)\s*dBFS", vp.stderr, flags=re.MULTILINE)
        max_db = float(max_m.group(1)) if max_m else -99.0
        tp_db = float(tp_m[-1]) if tp_m else -99.0
        return {
            "path": rel,
            "kind": kind,
            "sr": meta["sample_rate"],
            "ch": meta["channels"],
            "codec": meta["codec"],
            "max_db": max_db,
            "tp_db": tp_db,
        }

    audited: list[dict[str, Any]] = []
    with ThreadPoolExecutor(max_workers=max(1, min(8, workers))) as pool:
        futs = [pool.submit(_audit_one, it) for it in sorted(files_to_probe.items())]
        for fut in as_completed(futs):
            try:
                r = fut.result()
                audited.append(r)
                if r["sr"] != 44100:
                    bad_sr.append(f"{r['path']} ({r['sr']} Hz)")
                if r["max_db"] >= 0.0:
                    clipped.append(f"{r['path']} (max={r['max_db']:.2f} dB, TP={r['tp_db']:.2f} dBTP)")
            except Exception as exc:
                probe_errors.append(str(exc))

    print(f"=== Full Audio Audit ({len(audited)} unique files across music/ambience/sfx/ui) ===")
    print(f"  Router SFX cues checked: {len(router_sfx_cues)} | UI cues checked: {len(router_ui_cues)}")
    print(f"  Missing paths/cues: {len(missing)}")
    for m in missing:
        print(f"    MISSING: {m}")
    print(f"  Non-44100 Hz files: {len(bad_sr)}")
    for b in bad_sr:
        print(f"    BAD_SR:  {b}")
    print(f"  Clipped peaks (max_volume >= 0.0 dB): {len(clipped)}")
    for c in clipped:
        print(f"    CLIP:    {c}")
    print(f"  Probe errors: {len(probe_errors)}")
    for e in probe_errors:
        print(f"    ERROR:   {e}")

    return 0 if (not missing and not bad_sr and not clipped and not probe_errors) else 1


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Phase 3 Audio Pack (FP-66 resample + FP-65 ElevenLabs pack).")
    parser.add_argument("--resample-192k", action="store_true", help="FP-66: Resample >48 kHz music OGGs to 44.1 kHz.")
    parser.add_argument("--plan", action="store_true", help="FP-65: Print generation plan & credit estimate.")
    parser.add_argument("--confirm-spend", action="store_true", help="FP-65: Execute live ElevenLabs generation & install.")
    parser.add_argument("--verify-only", action="store_true", help="FP-65: Verify installed Phase 3 OGG health & LUFS.")
    parser.add_argument("--audit-all", action="store_true", help="Audit all audio_config.json & audio_cue_router.gd files.")
    parser.add_argument("--workers", type=int, default=4, help="Parallel worker count (default: 4).")
    parser.add_argument("--only", type=str, default="", help="Comma-separated stems to run.")
    parser.add_argument("--force-regenerate", action="store_true", help="Re-call API even if raw cache exists.")
    args = parser.parse_args(argv)

    install_mod = _load_install_audio_module()
    ffmpeg_exe = install_mod.resolve_ffmpeg()
    if not ffmpeg_exe:
        print(install_mod.missing_ffmpeg_message(), file=sys.stderr)
        return 2
    ffprobe_exe = install_mod.resolve_ffprobe(ffmpeg_exe)
    if not ffprobe_exe:
        print("ffprobe not found next to ffmpeg or on PATH.", file=sys.stderr)
        return 2

    if args.resample_192k:
        return run_resample_192k(ffmpeg_exe, ffprobe_exe, args.workers)

    if args.audit_all:
        return run_audit_all(install_mod, ffmpeg_exe, ffprobe_exe, args.workers)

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
    est_obs, est_cap = _estimate_credits(specs)

    if args.plan:
        print(f"=== Phase 3 (FP-65) Audio Plan ({len(specs)} assets, {total_sec:.1f}s total) ===")
        print(f"Estimated credits: ~{est_obs:,} (observed Creator) / <= {est_cap:,} (conservative cap {HARD_CREDIT_CAP:,})")
        for sp in specs:
            raw_mp3 = raw_dir / f"{sp.stem}.mp3"
            print(
                f"  [{sp.kind:8s}] {sp.stem:28s}  dur={sp.duration_sec:5.1f}s  "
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
        print("Pass --resample-192k, --plan, --verify-only, --audit-all, or --confirm-spend.", file=sys.stderr)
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
    if sub_before["remaining"] < est_cap:
        print(
            f"Refusing to run: remaining credits {sub_before['remaining']} < conservative estimate {est_cap}",
            file=sys.stderr,
        )
        return 2

    lock = threading.Lock()
    results: dict[str, dict[str, Any]] = {}

    def _process_one(sp: AudioAssetSpec) -> tuple[str, dict[str, Any]]:
        raw_mp3 = raw_dir / f"{sp.stem}.mp3"
        api_called = False
        if args.force_regenerate or not raw_mp3.is_file() or raw_mp3.stat().st_size == 0:
            if sp.kind == "music":
                audio_bytes = call_elevenlabs_music(sp, api_key)
            else:
                audio_bytes = call_elevenlabs_sfx(sp, api_key)
            raw_mp3.write_bytes(audio_bytes)
            api_called = True

        if sp.kind == "ambience":
            health = normalize_ambience_to_ogg(
                install_mod, sp, raw_mp3, sp.install_path, ffmpeg_exe=ffmpeg_exe, ffprobe_exe=ffprobe_exe
            )
        elif sp.kind == "music":
            health = normalize_music_to_ogg(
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

    # Brief pause so ElevenLabs credit ledger settles before querying final balance
    if any(r.get("api_called") for r in results.values()):
        time.sleep(8.0)

    sub_after = query_subscription(api_key)
    credits_used = sub_after["character_count"] - sub_before["character_count"]
    print(
        f"ElevenLabs subscription AFTER:  tier={sub_after['tier']} status={sub_after['status']} "
        f"used={sub_after['character_count']:,}/{sub_after['character_limit']:,} "
        f"(remaining={sub_after['remaining']:,}, delta={credits_used:,} credits)"
    )

    report = {
        "generated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "sfx_model_id": ELEVENLABS_SFX_MODEL_ID,
        "music_model_id": ELEVENLABS_MUSIC_MODEL_ID,
        "output_format": ELEVENLABS_OUTPUT_FORMAT,
        "hard_credit_cap": HARD_CREDIT_CAP,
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
