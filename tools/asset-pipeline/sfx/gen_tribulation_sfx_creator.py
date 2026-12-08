#!/usr/bin/env python3
"""Phase 1B — Creator Pack (192 kbps) Heavenly Tribulation Boss & Transition SFX Generator.

Generates, normalizes (`-16 LUFS` / `-1.5 dBTP`, `libvorbis -q:a 5`, `44.1 kHz`, silence trim
+ `10 ms` micro-fades), installs, and verifies 20 bespoke Creator-grade (`mp3_44100_192`)
Heavenly Tribulation (Thiên Kiếp) SFX clips under `assets/audio/sfx/combat/tribulation/`:

  1. 15 Unique Per-Boss Calamity Signatures (`boss_<boss_id>.ogg`, 1.85–2.10 s)
     cross-verified against `assets/data/tribulation_bosses.json`.
  2.  5 Dedicated Tribulation Lifecycle & Transition Cues (`trib_*.ogg`, 1.60–2.30 s).

Safety & Credit Guardrails:
  - Always requests `eleven_text_to_sound_v2` with `output_format=mp3_44100_192` + explicit `duration_seconds`.
  - Enforces HARD_CREDIT_CAP <= 6,000 credits (checked before live spend).
  - Caches every raw `.mp3` under gitignored `build/vfx-sfx-staging/sfx_tribulation/raw/`
    before normalizing so retries/resumes never double-bill.
  - Queries `GET /v1/user/subscription` before & after live spend.
  - Reads `ELEVENLABS_API_KEY` from `os.environ` with Windows `HKCU\\Environment` fallback
    and NEVER prints or logs the key value.
  - Uses `ThreadPoolExecutor(max_workers=4)` with exponential backoff on HTTP 429 / 5xx.

Usage (from repo root):
  python -I tools/asset-pipeline/sfx/gen_tribulation_sfx_creator.py --plan
  python -I tools/asset-pipeline/sfx/gen_tribulation_sfx_creator.py --confirm-spend --workers 4
  python -I tools/asset-pipeline/sfx/gen_tribulation_sfx_creator.py --confirm-spend --only boss_tk_kim_loi_ton
  python -I tools/asset-pipeline/sfx/gen_tribulation_sfx_creator.py --verify-only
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
TRIBULATION_BOSSES_JSON = REPO_ROOT / "assets" / "data" / "tribulation_bosses.json"
INSTALL_AUDIO_PY = REPO_ROOT / "tools" / "audio" / "install_audio.py"
DEFAULT_STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "sfx_tribulation"
TRIBULATION_SFX_DIR = REPO_ROOT / "assets" / "audio" / "sfx" / "combat" / "tribulation"

ELEVENLABS_SFX_ENDPOINT = "https://api.elevenlabs.io/v1/sound-generation"
ELEVENLABS_SUBSCRIPTION_ENDPOINT = "https://api.elevenlabs.io/v1/user/subscription"
ELEVENLABS_MODEL_ID = "eleven_text_to_sound_v2"
ELEVENLABS_OUTPUT_FORMAT = "mp3_44100_192"

# ElevenLabs Sound Effects v2 conservative billing cap & observed Creator rate.
CONSERVATIVE_CREDITS_PER_SEC = 40.0
OBSERVED_CREATOR_CREDITS_PER_SEC = 11.0
HARD_CREDIT_CAP = 6000


@dataclass(frozen=True)
class TribulationSfxSpec:
    """Single Heavenly Tribulation Creator-pack (192 kbps) SFX specification."""

    stem: str  # filename stem under assets/audio/sfx/combat/tribulation/, e.g. boss_tk_kim_loi_ton
    category: str  # tribulation_boss | tribulation_lifecycle
    duration_sec: float
    prompt_influence: float
    prompt: str
    boss_id: str | None = None


# =============================================================================
# 1. All 15 Unique Per-Boss Calamity Signatures (`boss_<boss_id>.ogg`)
#    Mapped directly to `assets/data/tribulation_bosses.json` boss IDs.
# =============================================================================
BOSS_SIGNATURE_SPECS: dict[str, tuple[float, str]] = {
    "tk_na_canh_loi_chuy": (
        1.90,
        "White-gold metal thunder-maul crashing down like a celestial forging hammer: sharp metallic lightning crack, resounding bronze anvil strike splitting stone, and vibrating steel thunder roll, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_na_xich_phong_tuy": (
        1.85,
        "Fierce crimson iron-sand gale flaying through armor: howling desert cyclone wind, scouring metallic grit hiss, and razor-sharp slashing wind-blade gusts, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_na_thanh_loi_kiet": (
        1.85,
        "Rapid cascading volley of blue-green forked lightning: crisp staccato multi-bolt electric cracks, bright high-voltage plasma arcs, and snappy echoing thunder snaps, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_na_cuu_viem_hoa": (
        1.95,
        "Nine descending curtains of molten heavenly fire: roaring furnace inferno ignition, sweeping curtains of roaring crimson celestial flames, and scorching ember crackle, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_na_tam_ma_dao_anh": (
        1.95,
        "Haunting pale-lightning heart-demon manifestation: eerie whispered phantom chord, shivering glassy mirror crackle, and hollow psychic thunder pulse echoing into the mind, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_na_am_phong_hon": (
        1.90,
        "Colorless chill ghost-fire draft seeping into the soul: spectral icy wind whistle, eerie flickering ghost-flame crackle, and chilling deep spirit chime resonance, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_kim_loi_ton": (
        2.10,
        "Imperial purple-gold sovereign thunderbolt descending from high heaven: majestic gathering sky rumble, colossal royal lightning pillar detonation, and resonant sacred bronze temple gong overtone, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_cuu_tieu_hinh": (
        1.95,
        "Ninth-Heaven iron-thunder execution blades falling from parted clouds: razor-sharp descending guillotine steel-lightning slices, cold metallic shock ring, and crisp authoritative thunder snap, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_huyen_nhac_loi": (
        2.05,
        "Mountain-weight black earth-thunder slam: cavernous tectonic gravity rumble, colossal stone-and-thunder impact crash pinning bedrock, and deep subsiding seismic tremor, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_thien_hoa_kiem": (
        2.00,
        "Scarlet heavenly-kiln fire-lightning sealing the air: closing alchemical furnace roar, crackling solar-plasma thunderbolt strike, and resonant incandescent bronze cauldron ring, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_huyen_bang_loi": (
        2.00,
        "Deep-blue yin frost lightning dragging bone-numbing cold: brittle sub-zero thunder crack, rapid crystallizing glacier freeze crunch, and shimmering razor ice-shard shatter, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_ngu_hanh_loi": (
        2.10,
        "Five-elements braided prismatic heavenly lightning: layered metallic clang, rushing water torrent, roaring fire surge, deep seismic rumble, and unified celestial thunderburst climax, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_tam_ma_loi_anh": (
        2.00,
        "Still lightning mirror reflecting a century of obsessions: crystalline ringing glass-mirror hum, sudden blinding electric fracture crack, and echoing spectral chime shards, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_u_minh_than_kiep": (
        2.00,
        "Soundless ash-gray nether soul-severing thunder from the underworld verge: eerie vacuum-drop silence pull, deep hollow underworld sub-bass rift tear, and ghostly soul-bell resonance, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
    "tk_nghiep_hoa_loi_kiep": (
        2.10,
        "Crimson-black karmic retribution sky-thunder carrying heaven's ledger: ominous rattling celestial iron chains, solemn deep bronze verdict toll, and catastrophic crimson thunderbolt crash, cinematic xianxia heavenly tribulation SFX, clean studio mix, no music",
    ),
}

# =============================================================================
# 2. All 5 Dedicated Tribulation Lifecycle & Transition Cues (`trib_*.ogg`)
# =============================================================================
LIFECYCLE_SPECS: list[tuple[str, float, str]] = [
    (
        "trib_phase2_manifest",
        2.10,
        "Heavenly Tribulation boss Phase 1 to Phase 2 awakening: sky-splitting thunderclap, booming ancient Daoist bronze temple bell strike, and surging celestial storm-avatar power hum, cinematic xianxia SFX, clean studio mix, no music",
    ),
    (
        "trib_wave_reveal",
        1.60,
        "Next Heavenly Tribulation wave herald: ominous gathering storm cloud rumble building swiftly into a sharp resonant celestial jade-and-bronze chime warning, cinematic xianxia SFX, clean studio mix, no music",
    ),
    (
        "trib_cloud_strike_impact",
        1.75,
        "Heavy direct Heavenly Tribulation cloud-strike impact: piercing overhead sky-lightning crack, immediate earth-shaking sub-bass thunder detonation, and sizzling high-voltage electric tail, cinematic xianxia SFX, clean studio mix, no music",
    ),
    (
        "trib_survived_ascend",
        2.30,
        "Surviving the Heavenly Tribulation and Realm Ascension: clearing storm winds giving way to radiant golden Daoist temple bells, uplifting crystalline jade chime arpeggio, and warm harmonic ascension glow, cinematic xianxia SFX, clean studio mix, no music",
    ),
    (
        "trib_death_fall",
        2.10,
        "Fallen under Heavenly Tribulation: crushing final thunder verdict, shattering spiritual jade core, and somber fading cold wind with a low distant temple toll, cinematic xianxia SFX, clean studio mix, no music",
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
    """Import `tools/audio/install_audio.py` dynamically to reuse its LUFS ffmpeg pipeline."""
    spec = importlib.util.spec_from_file_location("install_audio_mod", str(INSTALL_AUDIO_PY))
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load {INSTALL_AUDIO_PY}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def build_all_specs() -> list[TribulationSfxSpec]:
    """Build and cross-verify all 20 Heavenly Tribulation Creator SFX specs against tribulation_bosses.json."""
    boss_data = json.loads(TRIBULATION_BOSSES_JSON.read_text(encoding="utf-8"))
    boss_entries = boss_data.get("bosses") or []
    live_boss_ids = [str(b.get("id", "")).strip() for b in boss_entries if str(b.get("id", "")).strip()]

    missing_bosses = sorted(set(live_boss_ids) - set(BOSS_SIGNATURE_SPECS.keys()))
    extra_bosses = sorted(set(BOSS_SIGNATURE_SPECS.keys()) - set(live_boss_ids))
    if missing_bosses or extra_bosses:
        raise ValueError(
            f"Tribulation boss mismatch vs {TRIBULATION_BOSSES_JSON.name}: "
            f"missing={missing_bosses}, extra={extra_bosses}"
        )

    specs: list[TribulationSfxSpec] = []
    for boss_id in live_boss_ids:
        dur, prompt = BOSS_SIGNATURE_SPECS[boss_id]
        specs.append(
            TribulationSfxSpec(
                stem=f"boss_{boss_id}",
                category="tribulation_boss",
                duration_sec=dur,
                prompt_influence=0.48,
                prompt=prompt,
                boss_id=boss_id,
            )
        )

    for stem, dur, prompt in LIFECYCLE_SPECS:
        specs.append(
            TribulationSfxSpec(
                stem=stem,
                category="tribulation_lifecycle",
                duration_sec=dur,
                prompt_influence=0.48,
                prompt=prompt,
                boss_id=None,
            )
        )

    seen: set[str] = set()
    for sp in specs:
        if sp.stem in seen:
            raise ValueError(f"Duplicate stem in Tribulation SFX manifest: {sp.stem}")
        seen.add(sp.stem)
    return specs


def call_elevenlabs_sfx(spec: TribulationSfxSpec, api_key: str) -> bytes:
    """Call ElevenLabs Sound Effects v2 API (`mp3_44100_192`, explicit duration) with 429/5xx backoff."""
    payload: dict[str, Any] = {
        "text": spec.prompt,
        "duration_seconds": round(float(spec.duration_sec), 2),
        "prompt_influence": round(float(spec.prompt_influence), 2),
        "model_id": ELEVENLABS_MODEL_ID,
    }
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


def probe_ogg_health(
    ogg_path: Path,
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
    requested_sec: float | None = None,
) -> dict[str, Any]:
    """Verify valid Ogg Vorbis 44.1 kHz stream, duration, loudness (LUFS/dBTP), and non-silent RMS."""
    if not ogg_path.is_file() or ogg_path.stat().st_size == 0:
        return {"ok": False, "reason": "missing_or_empty"}

    codec = ""
    duration = 0.0
    sample_rate = 0
    if ffprobe_exe:
        cmd = [
            ffprobe_exe,
            "-v",
            "error",
            "-select_streams",
            "a:0",
            "-show_entries",
            "stream=codec_name,sample_rate:format=duration",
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
        duration = float((info.get("format") or {}).get("duration") or 0.0)
        if codec != "vorbis":
            return {"ok": False, "reason": f"unexpected_codec:{codec}"}
        if sample_rate != 44100:
            return {"ok": False, "reason": f"unexpected_sample_rate:{sample_rate}"}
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
    vproc = subprocess.run(vcmd, capture_output=True, text=True, check=False, timeout=20)
    stderr_txt = vproc.stderr
    mean_match = re.search(r"mean_volume:\s*(-?\d+(?:\.\d+)?)\s*dB", stderr_txt)
    max_match = re.search(r"max_volume:\s*(-?\d+(?:\.\d+)?)\s*dB", stderr_txt)
    lufs_matches = re.findall(r"^\s*I:\s*(-?\d+(?:\.\d+)?)\s*LUFS", stderr_txt, flags=re.MULTILINE)
    peak_matches = re.findall(r"^\s*Peak:\s*(-?\d+(?:\.\d+)?)\s*dBFS", stderr_txt, flags=re.MULTILINE)

    mean_db = float(mean_match.group(1)) if mean_match else -99.0
    max_db = float(max_match.group(1)) if max_match else -99.0
    integrated_lufs = float(lufs_matches[-1]) if lufs_matches else None
    true_peak_dbtp = float(peak_matches[-1]) if peak_matches else None

    min_dur = max(0.5, requested_sec * 0.45) if requested_sec else 0.05
    max_dur = (requested_sec * 1.50 + 0.5) if requested_sec else 30.0
    dur_ok = min_dur <= duration <= max_dur
    vol_ok = mean_db > -55.0 and max_db > -35.0
    # One-pass loudnorm (-16 LUFS / -1.5 dBTP) on short ~1.6-2.3s transient SFX typically lands
    # within -24..-10 LUFS under EBU R128 gating, with true peak <= 0.0 dBFS.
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
        reason = f"true_peak_clipping(TP={true_peak_dbtp}dBTP)"

    return {
        "ok": ok,
        "reason": reason,
        "codec": codec,
        "sample_rate": sample_rate,
        "duration_sec": round(duration, 3),
        "integrated_lufs": round(integrated_lufs, 2) if integrated_lufs is not None else None,
        "true_peak_dbtp": round(true_peak_dbtp, 2) if true_peak_dbtp is not None else None,
        "mean_volume_db": round(mean_db, 2),
        "max_volume_db": round(max_db, 2),
        "bytes": ogg_path.stat().st_size,
    }


def normalize_spec_to_ogg(
    install_mod: Any,
    spec: TribulationSfxSpec,
    raw_src: Path,
    dst_ogg: Path,
    *,
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
    overwrite: bool = True,
) -> dict[str, Any]:
    """Normalize raw 192 kbps MP3 to `-16 LUFS` / `-1.5 dBTP` `.ogg` (`libvorbis -q:a 5`, `44.1 kHz`)."""
    lufs = float(install_mod.DEFAULT_LUFS["sfx"])
    fade_ms = float(install_mod.DEFAULT_SFX_FADE_MS)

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
            lufs=lufs,
            true_peak=install_mod.DEFAULT_TRUE_PEAK_DBTP,
            lra=install_mod.DEFAULT_LRA,
            vorbis_quality=install_mod.DEFAULT_VORBIS_QUALITY,
            loop_fade_sec=0.0,
            trim_silence=use_trim,
            fade_ms=fade_ms,
            overwrite=overwrite,
            ffprobe_exe=ffprobe_exe,
        )
        if "-c:a" in cmd and "-ar" not in cmd:
            ca_idx = cmd.index("-c:a")
            cmd[ca_idx:ca_idx] = ["-ar", "44100"]
        dst_ogg.parent.mkdir(parents=True, exist_ok=True)
        proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
        if proc.returncode != 0 or not dst_ogg.is_file() or dst_ogg.stat().st_size == 0:
            raise RuntimeError(f"ffmpeg normalization failed for {raw_src}: {proc.stderr.strip()}")

    _run_norm(True)
    health = probe_ogg_health(dst_ogg, ffmpeg_exe, ffprobe_exe, requested_sec=spec.duration_sec)
    # Safeguard: if silence trim failed health OR truncated >55% of the clip
    # (e.g. vacuum-drop silence pull or soft atmospheric intro), retry without silence trim.
    min_expected_dur = max(0.50, spec.duration_sec * 0.45)
    if not health["ok"] or float(health.get("duration_sec", 0.0)) < min_expected_dur:
        _run_norm(False)
        health = probe_ogg_health(dst_ogg, ffmpeg_exe, ffprobe_exe, requested_sec=spec.duration_sec)
    return health


def verify_all_installed(
    specs: list[TribulationSfxSpec],
    ffmpeg_exe: str,
    ffprobe_exe: str | None,
    workers: int = 4,
) -> dict[str, Any]:
    """Verify 100% of installed Heavenly Tribulation `.ogg` files via ffprobe + volumedetect + ebur128."""
    cat_stats: dict[str, dict[str, Any]] = {}
    failed_clips: list[dict[str, Any]] = []
    clip_reports: list[dict[str, Any]] = []

    def _check_one(spec: TribulationSfxSpec) -> tuple[TribulationSfxSpec, dict[str, Any]]:
        ogg_path = TRIBULATION_SFX_DIR / f"{spec.stem}.ogg"
        return spec, probe_ogg_health(ogg_path, ffmpeg_exe, ffprobe_exe, requested_sec=spec.duration_sec)

    with ThreadPoolExecutor(max_workers=max(1, min(workers, 8))) as pool:
        for spec, health in pool.map(_check_one, specs):
            st = cat_stats.setdefault(spec.category, {"count": 0, "ok": 0, "bytes": 0, "total_sec": 0.0})
            st["count"] += 1
            entry = {
                "stem": spec.stem,
                "category": spec.category,
                "path": str((TRIBULATION_SFX_DIR / f"{spec.stem}.ogg").relative_to(REPO_ROOT).as_posix()),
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
        description="Phase 1B Creator Pack (192 kbps) Heavenly Tribulation Boss & Transition SFX Generator.",
    )
    ap.add_argument(
        "--plan",
        action="store_true",
        help="Dry-run plan: validate all 20 specs and print duration/credit estimates (0 API calls).",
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
        help="Optional stem or comma-separated list of stems to process (e.g. boss_tk_kim_loi_ton,trib_phase2_manifest).",
    )
    ap.add_argument(
        "--verify-only",
        action="store_true",
        help="Skip API calls; run full ffprobe/volumedetect/ebur128 verification on installed OGG files.",
    )
    ap.add_argument(
        "--out",
        default=str(DEFAULT_STAGING_DIR.relative_to(REPO_ROOT).as_posix()),
        help="Staging directory (default: build/vfx-sfx-staging/sfx_tribulation).",
    )
    ap.add_argument(
        "--no-install",
        action="store_true",
        help="Stage normalized OGGs under --out/normalized/ without copying into assets/audio/sfx/combat/tribulation/.",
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
        ("tribulation_boss", "Per-Boss Calamity Signatures"),
        ("tribulation_lifecycle", "Lifecycle & Transition Cues"),
    ]
    total_sec = sum(s.duration_sec for s in specs)
    uncached = [s for s in specs if args.force or not (raw_dir / f"{s.stem}.mp3").is_file()]
    uncached_sec = sum(s.duration_sec for s in uncached)
    est_worst_credits = uncached_sec * CONSERVATIVE_CREDITS_PER_SEC
    est_creator_credits = uncached_sec * OBSERVED_CREATOR_CREDITS_PER_SEC

    if args.plan or not args.confirm_spend:
        print("=== Phase 1B Heavenly Tribulation Creator SFX Plan (Dry Run — 0 API Calls) ===")
        print(f"Model:             {ELEVENLABS_MODEL_ID} ({ELEVENLABS_OUTPUT_FORMAT})")
        print(f"Selected clips:    {len(specs)} total ({len(specs) - len(uncached)} cached, {len(uncached)} to generate)")
        print(f"Total duration:    {total_sec:.2f}s (uncached: {uncached_sec:.2f}s)")
        print(
            f"Est. credits:      ~{est_creator_credits:,.0f} expected (@{OBSERVED_CREATOR_CREDITS_PER_SEC:.0f} cr/s) | "
            f"~{est_worst_credits:,.0f} worst-case (@{CONSERVATIVE_CREDITS_PER_SEC:.0f} cr/s)"
        )
        print(f"Hard credit cap:   <= {HARD_CREDIT_CAP:,} credits")
        print(f"Install dir:       {TRIBULATION_SFX_DIR}")
        print(f"Staging dir:       {out_dir}")
        print(f"ffmpeg:            {ffmpeg_exe if ffmpeg_exe else 'NOT FOUND'}")
        print(f"ffprobe:           {ffprobe_exe if ffprobe_exe else 'NOT FOUND'}")
        print()
        print(f"  {'Category':<30}  {'Count':>5}  {'Duration':>9}  {'Exp. Cr':>9}  {'Max Cr':>9}")
        print(f"  {'-' * 30}  {'-' * 5}  {'-' * 9}  {'-' * 9}  {'-' * 9}")
        for ck, label in cat_order:
            grp = [s for s in specs if s.category == ck]
            if not grp:
                continue
            gsec = sum(s.duration_sec for s in grp)
            print(
                f"  {label:<30}  {len(grp):5d}  {gsec:8.2f}s  "
                f"{gsec * OBSERVED_CREATOR_CREDITS_PER_SEC:9.0f}  {gsec * CONSERVATIVE_CREDITS_PER_SEC:9.0f}"
            )
        print(f"  {'-' * 30}  {'-' * 5}  {'-' * 9}  {'-' * 9}  {'-' * 9}")
        print(
            f"  {'TOTAL':<30}  {len(specs):5d}  {total_sec:8.2f}s  "
            f"{total_sec * OBSERVED_CREATOR_CREDITS_PER_SEC:9.0f}  {total_sec * CONSERVATIVE_CREDITS_PER_SEC:9.0f}"
        )
        print()
        for idx, sp in enumerate(specs, start=1):
            cached_tag = "CACHED" if (raw_dir / f"{sp.stem}.mp3").is_file() and not args.force else "NEW"
            print(f"  {idx:02d}. [{cached_tag:<6}] {sp.stem:<28} ({sp.duration_sec:4.2f}s) [{sp.category}]")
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

    def _process_one(spec: TribulationSfxSpec) -> dict[str, Any]:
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
            print(
                f"[{progress['done']:02d}/{len(specs):02d}] {tag:<10} {spec.stem:<28} "
                f"dur={health.get('duration_sec', 0):.2f}s {lufs_s} bytes={health.get('bytes', 0)}",
                flush=True,
            )

        return {
            "stem": spec.stem,
            "category": spec.category,
            "boss_id": spec.boss_id,
            "requested_sec": spec.duration_sec,
            "prompt": spec.prompt,
            "generated_this_run": did_generate,
            "retried": retried,
            "raw_mp3": str(raw_mp3.relative_to(REPO_ROOT).as_posix()),
            "staged_ogg": str(staged_ogg.relative_to(REPO_ROOT).as_posix()),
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
        TRIBULATION_SFX_DIR.mkdir(parents=True, exist_ok=True)
        for sp in specs:
            staged_ogg = norm_dir / f"{sp.stem}.ogg"
            dest_ogg = TRIBULATION_SFX_DIR / f"{sp.stem}.ogg"
            shutil.copy2(staged_ogg, dest_ogg)
            installed_count += 1
        print(
            f"[Install] Installed {installed_count} Creator-master OGG files into "
            f"{TRIBULATION_SFX_DIR.relative_to(REPO_ROOT).as_posix()}/",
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
    manifest_path = out_dir / "sfx_tribulation_manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Manifest written: {manifest_path}", flush=True)

    if errors or unhealthy or (verify_report is not None and not verify_report["all_ok"]):
        print(f"FAILED: {len(errors)} error(s), {len(unhealthy)} unhealthy clip(s).", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
