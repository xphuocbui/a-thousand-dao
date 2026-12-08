#!/usr/bin/env python3
"""ElevenLabs Music API Great Sect Instrumental Themes Generator & Normalizer.

Generates, caches, normalizes (2-pass EBU R128 `loudnorm` to `-18 LUFS` / `-1.5 dBTP` /
`LRA=11`, `libvorbis -q:a 5`, `44.1 kHz`, stereo), installs, and verifies 8 full-length
(~2:30, 150,000 ms) instrumental Great Sect soundtrack themes via the ElevenLabs Music API
(`POST https://api.elevenlabs.io/v1/music?output_format=mp3_44100_192`):
  - 2 distinctly Imperial themes for Thiên Xu Tông (`thien_xu`)
  - 1 flagship theme for each of the other 6 Great Sects (`tung_dao`, `lac_ha`,
    `thinh_vu`, `bang_tam`, `thuy_vi`, `phuong_minh`)

Safety & Credit Guardrails:
  - Reads `ELEVENLABS_API_KEY` from `os.environ` with Windows `HKCU\\Environment` /
    `HKLM` registry fallback and NEVER prints or logs the key value.
  - Queries `GET /v1/user/subscription` before generation, after every newly generated
    track, and after a 25-second settle pause at the end.
  - Sequential generation with strict credit safety cap: aborts before generating
    remaining tracks if projected total spend exceeds `HARD_CREDIT_CAP` (`22,000`)
    or remaining balance would drop below `MIN_REMAINING_FLOOR` (`85,000`).
  - Stops immediately without retrying on HTTP 402/403 (plan/billing) or 400/422
    (parameter validation), logging the exact error body.
  - Caches every raw MP3 under `prototypes/audio/elevenlabs/<spec_id>.mp3` so
    retries or re-normalizations never double-bill.
  - Records full provenance and ready-to-merge metadata in
    `prototypes/audio/elevenlabs/elevenlabs_sect_music_manifest.json`.

Usage (from repo root):
  python -I tools/asset-pipeline/sfx/gen_sect_music_elevenlabs.py --plan
  python -I tools/asset-pipeline/sfx/gen_sect_music_elevenlabs.py --confirm-spend
  python -I tools/asset-pipeline/sfx/gen_sect_music_elevenlabs.py --confirm-spend --only el_sect_thien_xu_imperial_mandate
  python -I tools/asset-pipeline/sfx/gen_sect_music_elevenlabs.py --verify-only
"""

from __future__ import annotations

import argparse
import datetime as dt
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
INSTALL_AUDIO_PY = REPO_ROOT / "tools" / "audio" / "install_audio.py"
CACHE_DIR = REPO_ROOT / "prototypes" / "audio" / "elevenlabs"
MUSIC_ROOT = REPO_ROOT / "assets" / "audio" / "music"

ELEVENLABS_MUSIC_ENDPOINT = "https://api.elevenlabs.io/v1/music"
ELEVENLABS_SUBSCRIPTION_ENDPOINT = "https://api.elevenlabs.io/v1/user/subscription"
ELEVENLABS_MODEL_ID = "music_v1"
ELEVENLABS_OUTPUT_FORMAT = "mp3_44100_192"

TARGET_LUFS = -18.0
TARGET_TRUE_PEAK_DBTP = -1.5
TARGET_LRA = 11.0
TARGET_VORBIS_QUALITY = 5.0
TARGET_SAMPLE_RATE = 44100
TARGET_CHANNELS = 2

HARD_CREDIT_CAP = 22_000
MIN_REMAINING_FLOOR = 85_000
ESTIMATED_CREDITS_PER_TRACK = 2_100.0
FINAL_SETTLE_WAIT_SEC = 25.0


class FatalApiError(RuntimeError):
    """Non-retryable ElevenLabs API error (400/402/403/422)."""

    def __init__(self, status_code: int, message: str) -> None:
        super().__init__(message)
        self.status_code = status_code


@dataclass(frozen=True)
class SectMusicTrackSpec:
    """Single ElevenLabs full-length instrumental Great Sect theme specification."""

    spec_id: str  # e.g. el_sect_thien_xu_imperial_mandate (cache stem & --only key)
    track_id: str  # e.g. mandate_of_the_heavenly_pivot (installed .ogg stem & audio_config id)
    sect_key: str  # e.g. thien_xu
    sect_name: str  # e.g. Thiên Xu
    review_id: str  # e.g. el-05
    title: str
    bpm: int
    musical_key: str
    music_length_ms: int
    prompt: str
    idea: str

    @property
    def pool(self) -> str:
        return "sect_theme"

    @property
    def raw_mp3_path(self) -> Path:
        return CACHE_DIR / f"{self.spec_id}.mp3"

    @property
    def staged_ogg_path(self) -> Path:
        return CACHE_DIR / "normalized" / f"{self.track_id}.ogg"

    @property
    def target_ogg_path(self) -> Path:
        return MUSIC_ROOT / "sects" / self.sect_key / f"{self.track_id}.ogg"

    @property
    def res_path(self) -> str:
        return f"res://assets/audio/music/sects/{self.sect_key}/{self.track_id}.ogg"


TRACK_SPECS: tuple[SectMusicTrackSpec, ...] = (
    SectMusicTrackSpec(
        spec_id="el_sect_thien_xu_imperial_mandate",
        track_id="mandate_of_the_heavenly_pivot",
        sect_key="thien_xu",
        sect_name="Thiên Xu",
        review_id="el-05",
        title="Mandate of the Heavenly Pivot",
        bpm=86,
        musical_key="D minor -> F major",
        music_length_ms=150_000,
        prompt=(
            "Imperial Chinese xianxia celestial court symphonic score, 86 BPM, D minor rising to F major. "
            "Opens with majestic ceremonial bianzhong bronze chime bells, deep palace taiko drums, and solemn low brass, "
            "then swells into towering imperial orchestral strings, commanding regal French horn fanfare, stately guzheng "
            "chords, and a sovereign, awe-inspiring erhu and dizi royal theme. Imperial, august, supreme celestial mandate."
        ),
        idea=(
            "Great Sect Thiên Xu (thien_xu) imperial theme 1: bianzhong bronze chimes, palace taiko & low brass -> "
            "towering imperial strings, French horn fanfare, guzheng, sovereign erhu & dizi"
        ),
    ),
    SectMusicTrackSpec(
        spec_id="el_sect_thien_xu_sovereign_court",
        track_id="edict_of_the_jade_throne",
        sect_key="thien_xu",
        sect_name="Thiên Xu",
        review_id="el-06",
        title="Edict of the Jade Throne",
        bpm=98,
        musical_key="C minor -> D minor",
        music_length_ms=150_000,
        prompt=(
            "Grand imperial modern Chinese xianxia symphonic hybrid anthem, 98 BPM, C minor lifting to D minor. "
            "Opens authoritative with resonant temple gongs, stately ceremonial brass chorale, and crisp marching court drums, "
            "building into monumental sweeping orchestral strings, gleaming hammered yangqin and guzheng, bold brass fanfares, "
            "and a proud commanding erhu melody. Regal, unshakeable, imperial palace splendor."
        ),
        idea=(
            "Great Sect Thiên Xu (thien_xu) imperial theme 2: temple gongs, brass chorale & marching court drums -> "
            "monumental strings, hammered yangqin & guzheng, bold brass fanfares & commanding erhu"
        ),
    ),
    SectMusicTrackSpec(
        spec_id="el_sect_tung_dao_immortal_pines",
        track_id="song_of_the_immortal_pines",
        sect_key="tung_dao",
        sect_name="Tùng Đào",
        review_id="el-07",
        title="Song of the Immortal Pines",
        bpm=84,
        musical_key="E minor -> G major",
        music_length_ms=150_000,
        prompt=(
            "Sweeping modern Chinese xianxia symphonic hybrid film score, 84 BPM, E minor lifting to G major. "
            "Opens serene with breathy xiao flute, sunlit shimmering ambient pad, and cascading guzheng like mountain pine wind, "
            "then swells into lush widescreen orchestral strings, noble warm French horns, flowing harp, and an unforgettable "
            "soaring melody traded by bright dizi and singing erhu. Righteous, boundless, cloud-sea grandeur."
        ),
        idea=(
            "Great Sect Tùng Đào (tung_dao) flagship theme: breathy xiao, sunlit pad & pine-wind guzheng -> "
            "widescreen strings, warm French horns, harp, soaring bright dizi & singing erhu"
        ),
    ),
    SectMusicTrackSpec(
        spec_id="el_sect_lac_ha_crimson_horizon",
        track_id="pavilion_of_the_crimson_horizon",
        sect_key="lac_ha",
        sect_name="Lạc Hà",
        review_id="el-08",
        title="Pavilion of the Crimson Horizon",
        bpm=80,
        musical_key="A minor -> C major",
        music_length_ms=150_000,
        prompt=(
            "Luminous modern East Asian xianxia symphonic hybrid film score, 80 BPM, A minor rising to C major. "
            "Opens warm and amber-lit with tender solo piano, resonant cello, and golden rippling guzheng over a glowing dusk "
            "ambient pad, expanding into sweeping lyrical orchestral strings, warm French horn harmonies, and a deeply poignant "
            "singing erhu and flute duet. Golden twilight, nostalgic, timeless beauty."
        ),
        idea=(
            "Great Sect Lạc Hà (lac_ha) flagship theme: amber-lit solo piano, cello & dusk guzheng -> "
            "lyrical strings, warm horn harmonies & poignant singing erhu and flute duet"
        ),
    ),
    SectMusicTrackSpec(
        spec_id="el_sect_thinh_vu_crimson_rain",
        track_id="sword_oath_in_crimson_rain",
        sect_key="thinh_vu",
        sect_name="Thính Vũ",
        review_id="el-09",
        title="Sword Oath in Crimson Rain",
        bpm=120,
        musical_key="B minor",
        music_length_ms=150_000,
        prompt=(
            "Fierce modern Chinese guofeng symphonic rock instrumental anthem, 120 BPM, B minor. "
            "Opens cold and atmospheric with rain-drop piano, brooding low cellos, and sharp plucked guqin, then erupts into "
            "an explosive defiant chorus of heavy distorted electric guitar riffs, punchy rock drums, blazing virtuosic pipa "
            "tremolos, dark symphonic strings, and a razor-sharp crying erhu lead. Stormy, proud, lethal cinema clarity."
        ),
        idea=(
            "Great Sect Thính Vũ (thinh_vu) flagship theme: rain-drop piano, low cellos & guqin -> "
            "defiant distorted electric guitar, rock drums, blazing pipa tremolos, dark strings & crying erhu"
        ),
    ),
    SectMusicTrackSpec(
        spec_id="el_sect_bang_tam_jade_glacier",
        track_id="lotus_on_the_jade_glacier",
        sect_key="bang_tam",
        sect_name="Băng Tâm",
        review_id="el-10",
        title="Lotus on the Jade Glacier",
        bpm=82,
        musical_key="F# minor",
        music_length_ms=150_000,
        prompt=(
            "Crystalline modern Chinese xianxia symphonic hybrid film score, 82 BPM, F-sharp minor. "
            "Opens pure and wintry with sparkling high piano, frosty shimmering ethereal synth pad, and clear solo xiao flute, "
            "rising into sweeping silvery orchestral strings, delicate harp and icy guzheng flourishes, subtle deep sub-bass, "
            "and a poised, soaring solo erhu sword-melody. Glacial, untarnished, breathtaking clarity."
        ),
        idea=(
            "Great Sect Băng Tâm (bang_tam) flagship theme: sparkling high piano, frosty pad & solo xiao -> "
            "silvery strings, harp, icy guzheng, subtle sub-bass & poised soaring solo erhu"
        ),
    ),
    SectMusicTrackSpec(
        spec_id="el_sect_thuy_vi_emerald_cauldron",
        track_id="spring_of_the_emerald_cauldron",
        sect_key="thuy_vi",
        sect_name="Thúy Vi",
        review_id="el-11",
        title="Spring of the Emerald Cauldron",
        bpm=78,
        musical_key="D Dorian",
        music_length_ms=150_000,
        prompt=(
            "Lyrical modern East Asian xianxia symphonic hybrid film score, 78 BPM, D Dorian. "
            "Opens peaceful with warm clay xun ocarina, flowing acoustic guzheng, and soft emerald ambient shimmer, "
            "blooming into velvety lush orchestral strings, tender cello countermelody, gentle woodwinds, and an enchanting, "
            "restorative melody shared by warm bamboo dizi and expressive singing erhu. Verdant, serene, glowing studio warmth."
        ),
        idea=(
            "Great Sect Thúy Vi (thuy_vi) flagship theme: clay xun ocarina, flowing guzheng & emerald shimmer -> "
            "velvety strings, cello countermelody, gentle woodwinds, warm bamboo dizi & expressive erhu"
        ),
    ),
    SectMusicTrackSpec(
        spec_id="el_sect_phuong_minh_solar_crest",
        track_id="feathers_of_the_solar_crest",
        sect_key="phuong_minh",
        sect_name="Phượng Minh",
        review_id="el-12",
        title="Feathers of the Solar Crest",
        bpm=112,
        musical_key="G minor -> A minor",
        music_length_ms=150_000,
        prompt=(
            "Triumphant modern Chinese guofeng symphonic rock and orchestral anthem, 112 BPM, G minor lifting to A minor. "
            "Opens radiant with sparkling guzheng cascades, soaring bright dizi flute, and warm brass swells, then ignites "
            "into a glorious heroic chorus of soaring electric guitar chords, driving cinematic drums, monumental orchestral "
            "strings, noble horns, and a blazing singable erhu melody. Fiery, majestic, exhilarating splendor."
        ),
        idea=(
            "Great Sect Phượng Minh (phuong_minh) flagship theme: guzheng cascades, bright dizi & brass swells -> "
            "soaring electric guitar chords, cinematic drums, monumental strings, noble horns & blazing erhu"
        ),
    ),
)


# =============================================================================
# Helpers: API Key, Subscription, ElevenLabs Music API, 2-Pass Normalization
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
    """Import `tools/audio/install_audio.py` dynamically to reuse ffmpeg/ffprobe discovery."""
    spec = importlib.util.spec_from_file_location("install_audio_mod", str(INSTALL_AUDIO_PY))
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load {INSTALL_AUDIO_PY}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def call_elevenlabs_music(spec: SectMusicTrackSpec, api_key: str) -> tuple[bytes, dict[str, str]]:
    """Call `POST /v1/music?output_format=mp3_44100_192` and return `(audio_bytes, meta_headers)`.

    Never retries HTTP 400, 402, 403, or 422; retries only transient 429/5xx.
    """
    payload: dict[str, Any] = {
        "prompt": spec.prompt,
        "music_length_ms": int(spec.music_length_ms),
        "model_id": ELEVENLABS_MODEL_ID,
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
                audio_bytes = resp.read()
                meta_headers: dict[str, str] = {}
                for hkey in (
                    "content-type",
                    "request-id",
                    "character-cost",
                    "x-character-count",
                    "x-character-cost",
                    "x-credits-used",
                ):
                    val = resp.headers.get(hkey)
                    if val is not None:
                        meta_headers[hkey] = str(val)
                return audio_bytes, meta_headers
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace")[:2000]
            msg = f"ElevenLabs Music HTTP {exc.code}: {err_body}"
            if exc.code in (400, 402, 403, 422):
                raise FatalApiError(exc.code, msg) from exc
            last_err = msg
            if exc.code in (429, 500, 502, 503, 504) and attempt < 3:
                retry_after = exc.headers.get("Retry-After") if exc.headers else None
                try:
                    wait_s = max(float(retry_after), 6.0 * (2**attempt)) if retry_after else 6.0 * (2**attempt)
                except ValueError:
                    wait_s = 6.0 * (2**attempt)
                print(
                    f"  [Retry {attempt + 1}/3] {spec.spec_id}: HTTP {exc.code}, sleeping {min(60.0, wait_s):.1f}s...",
                    flush=True,
                )
                time.sleep(min(60.0, wait_s))
                continue
            raise RuntimeError(msg) from exc
        except Exception as exc:
            last_err = f"ElevenLabs Music network error: {exc}"
            if attempt < 3:
                wait_s = min(45.0, 6.0 * (2**attempt))
                print(
                    f"  [Retry {attempt + 1}/3] {spec.spec_id}: {exc}, sleeping {wait_s:.1f}s...",
                    flush=True,
                )
                time.sleep(wait_s)
                continue
            raise RuntimeError(last_err) from exc

    raise RuntimeError(last_err or "ElevenLabs Music unknown error")


def _extract_loudnorm_json(stderr_text: str) -> dict[str, Any] | None:
    """Extract the JSON measurement block emitted by `ffmpeg -af loudnorm=...:print_format=json`."""
    matches = re.findall(r"\{[^{}]*\"input_i\"[^{}]*\}", stderr_text, flags=re.DOTALL)
    if not matches:
        return None
    try:
        parsed = json.loads(matches[-1])
        return parsed if isinstance(parsed, dict) else None
    except json.JSONDecodeError:
        return None


def _is_finite_float_str(val: Any) -> bool:
    try:
        num = float(str(val))
        return num == num and abs(num) < 1e6
    except (TypeError, ValueError):
        return False


def normalize_music_two_pass(
    raw_src: Path,
    dst_ogg: Path,
    *,
    ffmpeg_exe: str,
    overwrite: bool = True,
) -> dict[str, Any]:
    """Normalize music track via 2-pass `ffmpeg` `loudnorm` (`-18 LUFS` / `-1.5 dBTP` / `LRA=11`, `libvorbis -q:a 5`, `44.1 kHz`, stereo)."""
    if not raw_src.is_file() or raw_src.stat().st_size == 0:
        raise FileNotFoundError(f"Raw MP3 missing or empty: {raw_src}")

    dst_ogg.parent.mkdir(parents=True, exist_ok=True)
    tmp_ogg = dst_ogg.with_suffix(".tmp.ogg")

    p1_filter = f"loudnorm=I={TARGET_LUFS}:TP={TARGET_TRUE_PEAK_DBTP}:LRA={TARGET_LRA}:print_format=json"
    p1_cmd = [
        ffmpeg_exe,
        "-hide_banner",
        "-i",
        str(raw_src),
        "-vn",
        "-af",
        p1_filter,
        "-f",
        "null",
        os.devnull,
    ]
    p1 = subprocess.run(p1_cmd, capture_output=True, text=True, check=False, timeout=180)
    stats = _extract_loudnorm_json(p1.stderr) if p1.returncode == 0 else None

    use_two_pass = (
        stats is not None
        and all(
            _is_finite_float_str(stats.get(k))
            for k in ("input_i", "input_tp", "input_lra", "input_thresh", "target_offset")
        )
    )

    if use_two_pass and stats is not None:
        p2_filter = (
            f"loudnorm=I={TARGET_LUFS}:TP={TARGET_TRUE_PEAK_DBTP}:LRA={TARGET_LRA}:"
            f"measured_I={stats['input_i']}:"
            f"measured_TP={stats['input_tp']}:"
            f"measured_LRA={stats['input_lra']}:"
            f"measured_thresh={stats['input_thresh']}:"
            f"offset={stats['target_offset']}:"
            f"linear=true:print_format=summary"
        )
        mode = "2-pass-linear"
    else:
        p2_filter = f"loudnorm=I={TARGET_LUFS}:TP={TARGET_TRUE_PEAK_DBTP}:LRA={TARGET_LRA}"
        mode = "1-pass-fallback"

    p2_cmd = [
        ffmpeg_exe,
        "-hide_banner",
        "-loglevel",
        "error",
        "-y" if overwrite else "-n",
        "-i",
        str(raw_src),
        "-vn",
        "-af",
        p2_filter,
        "-ar",
        str(TARGET_SAMPLE_RATE),
        "-ac",
        str(TARGET_CHANNELS),
        "-c:a",
        "libvorbis",
        "-q:a",
        str(int(TARGET_VORBIS_QUALITY)),
        str(tmp_ogg),
    ]
    p2 = subprocess.run(p2_cmd, capture_output=True, text=True, check=False, timeout=240)
    if p2.returncode != 0 or not tmp_ogg.is_file() or tmp_ogg.stat().st_size == 0:
        if tmp_ogg.exists():
            tmp_ogg.unlink(missing_ok=True)
        raise RuntimeError(f"ffmpeg normalization failed for {raw_src}: {p2.stderr.strip()}")

    tmp_ogg.replace(dst_ogg)
    return {
        "mode": mode,
        "measured_input_i": stats.get("input_i") if stats else None,
        "measured_input_tp": stats.get("input_tp") if stats else None,
        "measured_input_lra": stats.get("input_lra") if stats else None,
    }


def probe_music_ogg(
    ogg_path: Path,
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
    expected_sec: float = 150.0,
) -> dict[str, Any]:
    """Verify OGG Vorbis 44.1 kHz stereo stream, duration, loudness (`-18 LUFS` / `-1.5 dBTP`), and non-silence."""
    if not ogg_path.is_file() or ogg_path.stat().st_size == 0:
        return {"ok": False, "reason": "missing_or_empty"}

    codec = ""
    sample_rate = 0
    channels = 0
    bit_rate = 0
    duration = 0.0

    if ffprobe_exe:
        cmd = [
            ffprobe_exe,
            "-v",
            "error",
            "-select_streams",
            "a:0",
            "-show_entries",
            "stream=codec_name,sample_rate,channels,bit_rate:format=duration,bit_rate",
            "-of",
            "json",
            str(ogg_path),
        ]
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False, timeout=30)
        if proc.returncode != 0:
            return {"ok": False, "reason": f"ffprobe_error: {proc.stderr.strip()[:200]}"}
        info = json.loads(proc.stdout)
        streams = info.get("streams") or []
        if not streams:
            return {"ok": False, "reason": "no_audio_stream"}
        st0 = streams[0]
        fmt = info.get("format") or {}
        codec = str(st0.get("codec_name") or "")
        sample_rate = int(st0.get("sample_rate") or 0)
        channels = int(st0.get("channels") or 0)
        bit_rate = int(st0.get("bit_rate") or fmt.get("bit_rate") or 0)
        duration = float(fmt.get("duration") or 0.0)
        if codec != "vorbis":
            return {"ok": False, "reason": f"unexpected_codec:{codec}"}
        if sample_rate != TARGET_SAMPLE_RATE:
            return {"ok": False, "reason": f"unexpected_sample_rate:{sample_rate}"}
        if channels != TARGET_CHANNELS:
            return {"ok": False, "reason": f"unexpected_channels:{channels}"}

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
    vproc = subprocess.run(vcmd, capture_output=True, text=True, check=False, timeout=90)
    stderr_txt = vproc.stderr
    mean_match = re.search(r"mean_volume:\s*(-?\d+(?:\.\d+)?)\s*dB", stderr_txt)
    max_match = re.search(r"max_volume:\s*(-?\d+(?:\.\d+)?)\s*dB", stderr_txt)
    lufs_matches = re.findall(r"^\s*I:\s*(-?\d+(?:\.\d+)?)\s*LUFS", stderr_txt, flags=re.MULTILINE)
    lra_matches = re.findall(r"^\s*LRA:\s*(-?\d+(?:\.\d+)?)\s*LU", stderr_txt, flags=re.MULTILINE)
    peak_matches = re.findall(r"^\s*Peak:\s*(-?\d+(?:\.\d+)?)\s*dBFS", stderr_txt, flags=re.MULTILINE)

    mean_db = float(mean_match.group(1)) if mean_match else -99.0
    max_db = float(max_match.group(1)) if max_match else -99.0
    integrated_lufs = float(lufs_matches[-1]) if lufs_matches else None
    lra_lu = float(lra_matches[-1]) if lra_matches else None
    true_peak_dbtp = float(peak_matches[-1]) if peak_matches else None

    min_dur = max(30.0, expected_sec * 0.60)
    max_dur = expected_sec * 1.40 + 10.0
    dur_ok = min_dur <= duration <= max_dur
    vol_ok = mean_db > -45.0 and max_db > -25.0
    lufs_ok = True if integrated_lufs is None else (-19.8 <= integrated_lufs <= -16.2)
    peak_ok = True if true_peak_dbtp is None else (true_peak_dbtp <= -0.5)

    ok = dur_ok and vol_ok and lufs_ok and peak_ok
    if ok:
        reason = "ok"
    elif not dur_ok:
        reason = f"duration_out_of_range(dur={duration:.2f}s,expected~{expected_sec:.0f}s)"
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
        "bit_rate_kbps": round(bit_rate / 1000.0, 1) if bit_rate else None,
        "duration_sec": round(duration, 3),
        "integrated_lufs": round(integrated_lufs, 2) if integrated_lufs is not None else None,
        "lra_lu": round(lra_lu, 2) if lra_lu is not None else None,
        "true_peak_dbtp": round(true_peak_dbtp, 2) if true_peak_dbtp is not None else None,
        "mean_volume_db": round(mean_db, 2),
        "max_volume_db": round(max_db, 2),
        "bytes": ogg_path.stat().st_size,
        "mb": round(ogg_path.stat().st_size / (1024.0 * 1024.0), 2),
    }


def _build_audio_config_entry(spec: SectMusicTrackSpec, gen_date: str) -> dict[str, Any]:
    """Build a ready-to-merge `assets/data/audio_config.json` sect_theme track entry."""
    return {
        "id": spec.track_id,
        "title": spec.title,
        "file": spec.res_path,
        "pools": [spec.pool],
        "sect_key": spec.sect_key,
        "weight": 1.0,
        "source": "elevenlabs-music-v1",
        "generated": gen_date,
    }


def _normalize_only_token(token: str) -> str:
    cleaned = token.strip().replace("\\", "/")
    if "/" in cleaned:
        cleaned = cleaned.rsplit("/", 1)[-1]
    for ext in (".ogg", ".mp3"):
        if cleaned.endswith(ext):
            cleaned = cleaned[: -len(ext)]
    return cleaned


def _query_subscription_settled(
    api_key: str,
    prev_count: int,
    *,
    initial_wait: float = 3.0,
    retry_wait: float = 4.0,
) -> dict[str, Any]:
    """Query subscription after a short pause, retrying once if count hasn't budged yet."""
    time.sleep(initial_wait)
    sub = query_subscription(api_key)
    if sub["character_count"] == prev_count and retry_wait > 0:
        time.sleep(retry_wait)
        sub = query_subscription(api_key)
    return sub


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    ap = argparse.ArgumentParser(
        description="ElevenLabs Music API Full-Length Great Sect Themes Generator.",
    )
    ap.add_argument(
        "--plan",
        action="store_true",
        help="Dry-run plan: show tracks, cache status, and credit safety caps (0 API calls).",
    )
    ap.add_argument(
        "--confirm-spend",
        action="store_true",
        help="Required to execute live ElevenLabs Music API calls and normalize/install tracks.",
    )
    ap.add_argument(
        "--only",
        default="",
        help="Optional comma-separated spec_id(s), track_id(s), or review_id(s) (e.g. el_sect_thien_xu_imperial_mandate).",
    )
    ap.add_argument(
        "--verify-only",
        action="store_true",
        help="Skip API calls; run ffprobe + volumedetect + ebur128 verification on installed OGGs.",
    )
    ap.add_argument(
        "--force",
        action="store_true",
        help="Regenerate raw MP3 even if already cached under prototypes/audio/elevenlabs/.",
    )
    ap.add_argument(
        "--no-install",
        action="store_true",
        help="Stage normalized OGGs under prototypes/audio/elevenlabs/normalized/ without installing to assets/audio/music/sects/.",
    )
    ap.add_argument(
        "--ffmpeg",
        default=None,
        help="Optional explicit path to ffmpeg executable.",
    )
    return ap.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    all_specs = list(TRACK_SPECS)
    specs = list(all_specs)

    if args.only.strip():
        wanted = {_normalize_only_token(t) for t in args.only.split(",") if t.strip()}
        matched = [
            s
            for s in all_specs
            if s.spec_id in wanted or s.track_id in wanted or s.review_id in wanted
        ]
        matched_tokens = (
            {s.spec_id for s in matched}
            | {s.track_id for s in matched}
            | {s.review_id for s in matched}
        )
        unknown = sorted(t for t in wanted if t not in matched_tokens)
        if unknown:
            valid = ", ".join(s.spec_id for s in all_specs)
            print(f"Error: unknown --only target(s): {', '.join(unknown)}", file=sys.stderr)
            print(f"Valid spec IDs: {valid}", file=sys.stderr)
            return 1
        specs = matched

    install_mod = _load_install_audio_module()
    ffmpeg_exe = install_mod.resolve_ffmpeg(args.ffmpeg)
    ffprobe_exe = install_mod.resolve_ffprobe(ffmpeg_exe)

    if args.verify_only:
        if not ffmpeg_exe:
            print(install_mod.missing_ffmpeg_message(), file=sys.stderr)
            return 1
        reports: list[dict[str, Any]] = []
        all_ok = True
        for sp in specs:
            health = probe_music_ogg(
                sp.target_ogg_path,
                ffmpeg_exe,
                ffprobe_exe,
                expected_sec=sp.music_length_ms / 1000.0,
            )
            if not health.get("ok"):
                all_ok = False
            reports.append(
                {
                    "spec_id": sp.spec_id,
                    "track_id": sp.track_id,
                    "review_id": sp.review_id,
                    "sect_key": sp.sect_key,
                    "pool": sp.pool,
                    "title": sp.title,
                    "target_ogg": str(sp.target_ogg_path.relative_to(REPO_ROOT).as_posix()),
                    **health,
                }
            )
        print(json.dumps({"all_ok": all_ok, "tracks": reports}, indent=2, ensure_ascii=False))
        return 0 if all_ok else 1

    uncached = [
        s for s in specs if args.force or not s.raw_mp3_path.is_file() or s.raw_mp3_path.stat().st_size == 0
    ]

    if args.plan or not args.confirm_spend:
        print("=== ElevenLabs Music API Great Sect Themes Plan (Dry Run — 0 API Calls) ===")
        print(f"Endpoint:          POST {ELEVENLABS_MUSIC_ENDPOINT}?output_format={ELEVENLABS_OUTPUT_FORMAT}")
        print(f"Model:             {ELEVENLABS_MODEL_ID} (force_instrumental=true)")
        print(f"Selected tracks:   {len(specs)} total ({len(specs) - len(uncached)} cached, {len(uncached)} to generate)")
        print(f"Hard credit cap:   <= {HARD_CREDIT_CAP:,} credits (leave >= {MIN_REMAINING_FLOOR:,} credits remaining)")
        print(f"Raw MP3 cache:     {CACHE_DIR}")
        print(
            f"Loudness target:   {TARGET_LUFS} LUFS / {TARGET_TRUE_PEAK_DBTP} dBTP / LRA={TARGET_LRA} "
            f"(2-pass libvorbis -q:a {int(TARGET_VORBIS_QUALITY)}, {TARGET_SAMPLE_RATE} Hz, {TARGET_CHANNELS} ch)"
        )
        print(f"ffmpeg:            {ffmpeg_exe if ffmpeg_exe else 'NOT FOUND'}")
        print(f"ffprobe:           {ffprobe_exe if ffprobe_exe else 'NOT FOUND'}")
        print()
        for idx, sp in enumerate(specs, start=1):
            cached = sp.raw_mp3_path.is_file() and sp.raw_mp3_path.stat().st_size > 0 and not args.force
            tag = "CACHED" if cached else "NEW"
            word_count = len(sp.prompt.split())
            print(
                f"  {idx}. [{tag:<6}] ({sp.review_id}) {sp.spec_id:<35} -> "
                f"assets/audio/music/sects/{sp.sect_key}/{sp.track_id}.ogg "
                f"({sp.music_length_ms // 1000}s, {word_count}w) | \"{sp.title}\""
            )
        if not args.plan:
            print("\nNo API calls made. Pass `--confirm-spend` to execute live generation.")
        return 0

    if not ffmpeg_exe:
        print(install_mod.missing_ffmpeg_message(), file=sys.stderr)
        return 1

    api_key = resolve_elevenlabs_api_key()
    sub_before = query_subscription(api_key)
    print(
        f"[Subscription BEFORE] tier={sub_before['tier']} status={sub_before['status']} "
        f"used={sub_before['character_count']:,} / {sub_before['character_limit']:,} "
        f"(remaining={sub_before['remaining']:,})",
        flush=True,
    )
    if uncached and sub_before["remaining"] <= MIN_REMAINING_FLOOR:
        print(
            f"ABORT: Remaining credits ({sub_before['remaining']:,}) already at or below safety floor "
            f"({MIN_REMAINING_FLOOR:,}).",
            file=sys.stderr,
        )
        return 1

    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    (CACHE_DIR / "normalized").mkdir(parents=True, exist_ok=True)

    today_str = dt.date.today().isoformat()
    results: list[dict[str, Any]] = []
    errors: list[dict[str, Any]] = []
    aborted_reason: str | None = None

    prev_sub = sub_before
    generated_count = 0
    header_cost_total = 0

    for idx, sp in enumerate(specs):
        raw_mp3 = sp.raw_mp3_path
        staged_ogg = sp.staged_ogg_path
        target_ogg = sp.target_ogg_path
        need_api = args.force or not raw_mp3.is_file() or raw_mp3.stat().st_size == 0

        meta_headers: dict[str, str] = {}
        track_credit_delta = 0
        sub_after_track: dict[str, Any] | None = None
        gen_elapsed_sec = 0.0

        if need_api:
            print(
                f"\n[{idx + 1}/{len(specs)}] Generating {sp.spec_id} ({sp.review_id}, {sp.music_length_ms // 1000}s, "
                f"sect={sp.sect_key}, title=\"{sp.title}\")...",
                flush=True,
            )
            t0 = time.monotonic()
            try:
                audio_bytes, meta_headers = call_elevenlabs_music(sp, api_key)
            except FatalApiError as exc:
                print(f"FATAL API ERROR ({exc.status_code}) on {sp.spec_id}: {exc}", file=sys.stderr, flush=True)
                errors.append({"spec_id": sp.spec_id, "status_code": exc.status_code, "error": str(exc)})
                aborted_reason = f"fatal_api_http_{exc.status_code}"
                break
            except Exception as exc:
                print(f"ERROR generating {sp.spec_id}: {exc}", file=sys.stderr, flush=True)
                errors.append({"spec_id": sp.spec_id, "error": str(exc)})
                aborted_reason = f"generation_error_{sp.spec_id}"
                break

            gen_elapsed_sec = round(time.monotonic() - t0, 2)
            if len(audio_bytes) < 16_384:
                err_msg = f"Unexpectedly small audio payload ({len(audio_bytes)} bytes) for {sp.spec_id}"
                print(f"ERROR: {err_msg}", file=sys.stderr, flush=True)
                errors.append({"spec_id": sp.spec_id, "error": err_msg})
                aborted_reason = f"tiny_payload_{sp.spec_id}"
                break

            tmp_mp3 = raw_mp3.with_suffix(".tmp.mp3")
            tmp_mp3.write_bytes(audio_bytes)
            tmp_mp3.replace(raw_mp3)
            generated_count += 1

            sub_after_track = _query_subscription_settled(api_key, prev_sub["character_count"])
            track_credit_delta = sub_after_track["character_count"] - prev_sub["character_count"]
            spent_so_far = sub_after_track["character_count"] - sub_before["character_count"]

            hdr_cost = 0
            for hk in ("character-cost", "x-character-cost", "x-credits-used"):
                if hk in meta_headers:
                    try:
                        hdr_cost = max(hdr_cost, int(float(meta_headers[hk])))
                    except ValueError:
                        pass
            header_cost_total += hdr_cost

            print(
                f"  [Cached Raw MP3] {raw_mp3.relative_to(REPO_ROOT).as_posix()} "
                f"({len(audio_bytes) / (1024 * 1024):.2f} MB in {gen_elapsed_sec:.1f}s) | "
                f"headers={meta_headers}",
                flush=True,
            )
            print(
                f"  [Credits Check]  track_delta={track_credit_delta:,} | total_spent={spent_so_far:,} | "
                f"remaining={sub_after_track['remaining']:,}",
                flush=True,
            )
            prev_sub = sub_after_track
        else:
            print(
                f"\n[{idx + 1}/{len(specs)}] Using CACHED raw MP3 for {sp.spec_id}: "
                f"{raw_mp3.relative_to(REPO_ROOT).as_posix()}",
                flush=True,
            )

        # Normalize raw MP3 -> OGG Vorbis -18 LUFS / -1.5 dBTP / 44.1 kHz / stereo
        try:
            norm_info = normalize_music_two_pass(
                raw_mp3,
                staged_ogg,
                ffmpeg_exe=ffmpeg_exe,
                overwrite=True,
            )
            health = probe_music_ogg(
                staged_ogg,
                ffmpeg_exe,
                ffprobe_exe,
                expected_sec=sp.music_length_ms / 1000.0,
            )
        except Exception as exc:
            print(f"ERROR normalizing {sp.spec_id}: {exc}", file=sys.stderr, flush=True)
            errors.append({"spec_id": sp.spec_id, "error": f"normalize: {exc}"})
            continue

        installed = False
        if not args.no_install and health.get("ok"):
            target_ogg.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(staged_ogg, target_ogg)
            installed = True
            health = probe_music_ogg(
                target_ogg,
                ffmpeg_exe,
                ffprobe_exe,
                expected_sec=sp.music_length_ms / 1000.0,
            )

        lufs_s = f"{health['integrated_lufs']:.2f} LUFS" if health.get("integrated_lufs") is not None else "n/a"
        tp_s = f"{health['true_peak_dbtp']:.2f} dBTP" if health.get("true_peak_dbtp") is not None else "n/a"
        print(
            f"  [Normalized OGG] {'INSTALLED' if installed else 'STAGED'} -> "
            f"{(target_ogg if installed else staged_ogg).relative_to(REPO_ROOT).as_posix()} | "
            f"mode={norm_info['mode']} dur={health.get('duration_sec', 0):.2f}s "
            f"I={lufs_s} TP={tp_s} ch={health.get('channels', 0)} sr={health.get('sample_rate', 0)} "
            f"size={health.get('mb', 0):.2f} MB ok={health.get('ok')} ({health.get('reason')})",
            flush=True,
        )

        results.append(
            {
                "spec_id": sp.spec_id,
                "track_id": sp.track_id,
                "review_id": sp.review_id,
                "sect_key": sp.sect_key,
                "sect_name": sp.sect_name,
                "pool": sp.pool,
                "title": sp.title,
                "bpm": sp.bpm,
                "musical_key": sp.musical_key,
                "music_length_ms": sp.music_length_ms,
                "prompt": sp.prompt,
                "idea": sp.idea,
                "generated_this_run": need_api,
                "gen_elapsed_sec": gen_elapsed_sec,
                "track_credit_delta": track_credit_delta,
                "response_headers": meta_headers,
                "raw_mp3": str(raw_mp3.relative_to(REPO_ROOT).as_posix()),
                "raw_mp3_bytes": raw_mp3.stat().st_size,
                "staged_ogg": str(staged_ogg.relative_to(REPO_ROOT).as_posix()),
                "target_ogg": str(target_ogg.relative_to(REPO_ROOT).as_posix()),
                "installed": installed,
                "normalization": norm_info,
                "health": health,
                "audio_config_entry": _build_audio_config_entry(sp, today_str),
            }
        )

        # Safety cap check BEFORE moving to next uncached track (explicitly gates after every track).
        remaining_uncached = [
            rem
            for rem in specs[idx + 1 :]
            if args.force or not rem.raw_mp3_path.is_file() or rem.raw_mp3_path.stat().st_size == 0
        ]
        if need_api and remaining_uncached:
            effective_spent = max(prev_sub["character_count"] - sub_before["character_count"], header_cost_total)
            avg_cost = effective_spent / max(1, generated_count)
            # ElevenLabs occasionally batches multiple delayed track deductions into a single
            # subscription jump, so use the observed run average with a conservative per-track floor
            # rather than raw single-step delta.
            per_track_est = max(avg_cost, ESTIMATED_CREDITS_PER_TRACK)
            projected_total_spend = max(effective_spent, generated_count * ESTIMATED_CREDITS_PER_TRACK) + per_track_est * len(remaining_uncached)
            projected_remaining = prev_sub["remaining"] - per_track_est * len(remaining_uncached)

            print(
                f"  [Safety Gate]    generated={generated_count}, remaining_uncached={len(remaining_uncached)}, "
                f"est_per_track={per_track_est:,.0f}, projected_total_spend={projected_total_spend:,.0f} "
                f"(cap={HARD_CREDIT_CAP:,}), projected_remaining={projected_remaining:,.0f} "
                f"(floor={MIN_REMAINING_FLOOR:,})",
                flush=True,
            )
            if (
                projected_total_spend > HARD_CREDIT_CAP
                or projected_remaining < MIN_REMAINING_FLOOR
                or prev_sub["remaining"] < MIN_REMAINING_FLOOR
            ):
                aborted_reason = (
                    f"safety_cap_exceeded(projected_total={projected_total_spend:.0f},"
                    f"projected_remaining={projected_remaining:.0f})"
                )
                print(
                    f"\nSAFETY CAP ABORT before track {idx + 2}: {aborted_reason}",
                    file=sys.stderr,
                    flush=True,
                )
                break

    # Final settled subscription check (~25s settle window for ElevenLabs billing ledger).
    if generated_count > 0:
        print(f"\nWaiting {FINAL_SETTLE_WAIT_SEC:.0f}s for ElevenLabs credit accounting to settle...", flush=True)
        time.sleep(FINAL_SETTLE_WAIT_SEC)
    sub_after = query_subscription(api_key)
    total_credits_delta = sub_after["character_count"] - sub_before["character_count"]
    print(
        f"[Subscription AFTER (settled)] tier={sub_after['tier']} used={sub_after['character_count']:,} / "
        f"{sub_after['character_limit']:,} (remaining={sub_after['remaining']:,}) | "
        f"total_delta={total_credits_delta:,} credits across {generated_count} newly generated track(s)",
        flush=True,
    )

    manifest = {
        "generated_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "endpoint": f"{ELEVENLABS_MUSIC_ENDPOINT}?output_format={ELEVENLABS_OUTPUT_FORMAT}",
        "model_id": ELEVENLABS_MODEL_ID,
        "output_format": ELEVENLABS_OUTPUT_FORMAT,
        "safety_caps": {
            "hard_credit_cap": HARD_CREDIT_CAP,
            "min_remaining_floor": MIN_REMAINING_FLOOR,
        },
        "subscription_before": sub_before,
        "subscription_after": sub_after,
        "total_credits_spent_this_run": total_credits_delta,
        "generated_tracks_this_run": generated_count,
        "aborted_reason": aborted_reason,
        "errors": errors,
        "tracks": results,
        "audio_config_entries": [r["audio_config_entry"] for r in results if r.get("installed")],
    }
    manifest_path = CACHE_DIR / "elevenlabs_sect_music_manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Manifest written: {manifest_path}", flush=True)

    unhealthy = [r["spec_id"] for r in results if not r["health"].get("ok")]
    if aborted_reason or errors or unhealthy or len(results) != len(specs):
        print(
            f"INCOMPLETE/FAILED: completed={len(results)}/{len(specs)}, errors={len(errors)}, "
            f"unhealthy={len(unhealthy)}, aborted={aborted_reason}",
            file=sys.stderr,
        )
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
