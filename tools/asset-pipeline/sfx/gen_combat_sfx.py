#!/usr/bin/env python3
"""Combat SFX Generator (ElevenLabs Sound Effects v2) + `-16 LUFS` OGG Normalizer.

Generates combat atomic stems, Tier-3 ultimate hero SFX clips, and Ward shatter SFX
via ElevenLabs Sound Effects v2 (`POST /v1/sound-generation`), staging raw audio under
gitignored `build/vfx-sfx-staging/sfx-pilot/` and normalizing to `-16 LUFS` `.ogg`
(libvorbis `-q:a 5`) using the exact `ffmpeg` loudness pipeline from
`tools/audio/install_audio.py`.

Reads `ELEVENLABS_API_KEY` from `os.environ` with Windows `HKCU\\Environment` fallback
(never logs or prints key values). Requires `--confirm-spend` for any live API call.

Usage (from repo root):
  python -I tools/asset-pipeline/sfx/gen_combat_sfx.py --plan
  python -I tools/asset-pipeline/sfx/gen_combat_sfx.py --pilot --confirm-spend
  python -I tools/asset-pipeline/sfx/gen_combat_sfx.py --pilot --confirm-spend --install
"""

from __future__ import annotations

import argparse
import datetime as dt
import importlib.util
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request
from dataclasses import dataclass
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
SFX_RECIPES_JSON = REPO_ROOT / "assets" / "data" / "sfx_recipes.json"
INSTALL_AUDIO_PY = REPO_ROOT / "tools" / "audio" / "install_audio.py"
DEFAULT_STAGING_DIR = REPO_ROOT / "build" / "vfx-sfx-staging" / "sfx-pilot"
ASSETS_SFX_DIR = REPO_ROOT / "assets" / "audio" / "sfx"

ELEVENLABS_SFX_ENDPOINT = "https://api.elevenlabs.io/v1/sound-generation"
ELEVENLABS_MODEL_ID = "eleven_text_to_sound_v2"
# ElevenLabs Sound Effects v2 pricing guide: ~40 credits/sec (~$0.008–$0.012 per clip on Starter/Creator tiers)
EST_CREDITS_PER_SEC = 40.0
EST_USD_PER_1K_CREDITS = 0.24  # Creator-tier approximate USD per 1,000 credits
MAX_PILOT_SPEND_USD = 2.50


@dataclass(frozen=True)
class SfxStemSpec:
    """Single ElevenLabs combat SFX generation specification."""

    stem: str  # Relative to assets/audio/sfx/, matching assets/data/sfx_recipes.json
    category: str  # "atomic_cast" | "atomic_elem" | "atomic_impact" | "atomic_resonance" | "hero_t3" | "ward_shatter"
    duration_sec: float
    prompt_influence: float
    prompt: str


# Exact 12 Phase-3 Pilot Stems (7 atomic combat stems + 3 Tier-3 hero clips + 2 ward shatters)
# Every stem path is verified verbatim against `assets/data/sfx_recipes.json`.
PILOT_STEMS: tuple[SfxStemSpec, ...] = (
    # --- 7 Atomic Combat Stems ---
    SfxStemSpec(
        stem="combat/cast/qi_channel",
        category="atomic_cast",
        duration_sec=0.65,
        prompt_influence=0.45,
        prompt=(
            "Short crisp martial arts qi energy gathering whoosh, subtle crystalline wind chime harmonic rise, "
            "focused spiritual power draw for a Chinese xianxia RPG combat cast, clean studio SFX, no music, no voice"
        ),
    ),
    SfxStemSpec(
        stem="combat/cast/blade_draw",
        category="atomic_cast",
        duration_sec=0.55,
        prompt_influence=0.5,
        prompt=(
            "Sharp resonant Chinese jian sword unsheathing ring, crisp cold steel shimmer with swift air slice, "
            "clean fantasy combat foley SFX, dry tight tail, no music, no voice"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/fire_flare",
        category="atomic_elem",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "Fierce surging flame burst whoosh with crisp crackling embers and hot air ignition, "
            "focused xianxia fire technique elemental layer SFX, clean punchy mix, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/elem/lightning_crackle",
        category="atomic_elem",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "High-voltage electric lightning arc snapping and crackling through humid storm air, "
            "sharp static sizzle with bright plasma discharge, clean game combat SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/slash_cut",
        category="atomic_impact",
        duration_sec=0.60,
        prompt_influence=0.5,
        prompt=(
            "Razor-sharp sword-qi air cleave and crisp kinetic impact slice, tight metallic edge flash "
            "with punchy sub-bass thump, Chinese martial arts combat hit SFX, no music, no gore"
        ),
    ),
    SfxStemSpec(
        stem="combat/impact/ice_shatter",
        category="atomic_impact",
        duration_sec=0.80,
        prompt_influence=0.45,
        prompt=(
            "Crystalline frost lance impact shattering into sparkling sharp ice shards with cold resonant glass chime, "
            "clean punchy fantasy combat SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/resonance/bronze_gong",
        category="atomic_resonance",
        duration_sec=1.60,
        prompt_influence=0.45,
        prompt=(
            "Deep ceremonial ancient Chinese bronze temple gong strike with warm dark metallic shimmer and controlled decay, "
            "epic cultivation technique resonance accent SFX, clean studio recording"
        ),
    ),
    # --- 3 Tier-3 Ultimate Hero Clips ---
    SfxStemSpec(
        stem="combat/hero/tribulation_strike",
        category="hero_t3",
        duration_sec=2.20,
        prompt_influence=0.45,
        prompt=(
            "Apocalyptic heavenly tribulation thunderbolt descending from storm clouds: rising ominous electric pressure, "
            "blinding colossal lightning crack impact, and deep rolling mountain thunder rumble, epic xianxia ultimate SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/hero/corona-lance-of-totality",
        category="hero_t3",
        duration_sec=2.00,
        prompt_influence=0.45,
        prompt=(
            "Mythic eclipsed-sun solar corona lance ultimate attack: eerie gravity-hush inhale followed by a blazing "
            "celestial beam pierce, resonant bronze-bell shockwave, and swirling cosmic flame tail, xianxia RPG hero SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/hero/blade-thousand-cut-return",
        category="hero_t3",
        duration_sec=2.00,
        prompt_influence=0.45,
        prompt=(
            "Legendary sea of flying spirit-swords ultimate attack: shimmering chorus of dozens of ringing steel blades "
            "converging into a rapid cascading flurry of razor sword-qi slashes ending in one crisp resonant blade ring, no music"
        ),
    ),
    # --- 2 Ward Shatters ---
    SfxStemSpec(
        stem="combat/ward/shatter_bell_metal",
        category="ward_shatter",
        duration_sec=1.10,
        prompt_influence=0.45,
        prompt=(
            "Protective golden bronze bell energy shield cracking and shattering explosively into ringing metallic fragments "
            "and dispersing shimmering qi sparks, crisp game combat SFX, no music"
        ),
    ),
    SfxStemSpec(
        stem="combat/ward/shatter_shell_ice",
        category="ward_shatter",
        duration_sec=1.10,
        prompt_influence=0.45,
        prompt=(
            "Protective crystalline frost lotus ward barrier fracturing with tense glass crackle then shattering into "
            "cascading icy crystal shards and cold wind burst, crisp fantasy combat SFX, no music"
        ),
    ),
)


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


def _load_install_audio_module() -> Any:
    """Import `tools/audio/install_audio.py` dynamically to reuse its `-16 LUFS` ffmpeg pipeline."""
    spec = importlib.util.spec_from_file_location("install_audio_mod", str(INSTALL_AUDIO_PY))
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Unable to load {INSTALL_AUDIO_PY}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


def verify_pilot_stems_against_recipes(specs: list[SfxStemSpec]) -> tuple[set[str], list[str]]:
    """Verify every stem in `specs` exists in `assets/data/sfx_recipes.json`."""
    data = json.loads(SFX_RECIPES_JSON.read_text(encoding="utf-8"))
    referenced: set[str] = set()
    for rec in (data.get("arts") or {}).values():
        hc = str(rec.get("hero_clip", "") or "").strip()
        if hc:
            referenced.add(hc)
        for lyr in rec.get("layers") or []:
            st = str(lyr.get("stem", "") or "").strip()
            if st:
                referenced.add(st)
    for wdef in (data.get("wards") or {}).values():
        for key in ("raise_stem", "absorb_stem", "shatter_stem"):
            st = str(wdef.get(key, "") or "").strip()
            if st:
                referenced.add(st)
    for rec in (data.get("special") or {}).values():
        hc = str(rec.get("hero_clip", "") or "").strip()
        if hc:
            referenced.add(hc)
        for lyr in rec.get("layers") or []:
            st = str(lyr.get("stem", "") or "").strip()
            if st:
                referenced.add(st)

    missing = [s.stem for s in specs if s.stem not in referenced]
    return referenced, missing


def call_elevenlabs_sfx(spec: SfxStemSpec, api_key: str) -> bytes:
    """Call ElevenLabs Sound Effects v2 API and return raw MP3 audio bytes."""
    payload = {
        "text": spec.prompt,
        "duration_seconds": spec.duration_sec,
        "prompt_influence": spec.prompt_influence,
        "model_id": ELEVENLABS_MODEL_ID,
    }
    url = f"{ELEVENLABS_SFX_ENDPOINT}?output_format=mp3_44100_128"
    last_err: str | None = None

    for attempt in range(4):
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
            err_body = exc.read().decode("utf-8", errors="replace")[:400]
            last_err = f"ElevenLabs HTTP {exc.code}: {err_body}"
            if exc.code in (429, 500, 502, 503) and attempt < 3:
                time.sleep(8 * (attempt + 1))
                continue
            raise RuntimeError(last_err) from exc
        except Exception as exc:
            last_err = f"ElevenLabs error: {exc}"
            if attempt < 3:
                time.sleep(6 * (attempt + 1))
                continue
            raise RuntimeError(last_err) from exc

    raise RuntimeError(last_err or "ElevenLabs unknown error")


def normalize_to_ogg_lufs(
    install_mod: Any,
    raw_src: Path,
    dst_ogg: Path,
    *,
    lufs: float = -16.0,
    overwrite: bool = True,
    ffmpeg_path: str | None = None,
) -> None:
    """Normalize raw SFX audio to `-16 LUFS` `.ogg` (`libvorbis -q:a 5`) via `install_audio.py`."""
    ffmpeg_exe = install_mod.resolve_ffmpeg(ffmpeg_path)
    if not ffmpeg_exe:
        raise RuntimeError(install_mod.missing_ffmpeg_message())
    ffprobe_exe = install_mod.resolve_ffprobe(ffmpeg_exe)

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
        trim_silence=True,
        fade_ms=install_mod.DEFAULT_SFX_FADE_MS,
        overwrite=overwrite,
        ffprobe_exe=ffprobe_exe,
    )
    dst_ogg.parent.mkdir(parents=True, exist_ok=True)
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if proc.returncode != 0 or not dst_ogg.is_file() or dst_ogg.stat().st_size == 0:
        raise RuntimeError(f"ffmpeg normalization failed for {raw_src}: {proc.stderr.strip()}")


def parse_args(argv: list[str] | None = None) -> argparse.Namespace:
    ap = argparse.ArgumentParser(
        description="Scaffolded ElevenLabs Sound Effects v2 combat SFX generator & -16 LUFS .ogg normalizer.",
    )
    ap.add_argument(
        "--pilot",
        action="store_true",
        default=True,
        help="Select the 12 Phase-3 pilot stems (7 atomic + 3 Tier-3 hero + 2 ward shatters; default).",
    )
    ap.add_argument(
        "--plan",
        action="store_true",
        help="Dry-run plan: verify 12 pilot stems against sfx_recipes.json and print cost estimate (0 API calls).",
    )
    ap.add_argument(
        "--confirm-spend",
        action="store_true",
        help="Required to invoke live ElevenLabs Sound Effects v2 API calls.",
    )
    ap.add_argument(
        "--out",
        default=str(DEFAULT_STAGING_DIR.relative_to(REPO_ROOT).as_posix()),
        help="Staging directory for raw MP3 and normalized -16 LUFS OGG outputs.",
    )
    ap.add_argument(
        "--install",
        action="store_true",
        help="Also copy/normalize approved pilot OGG clips into assets/audio/sfx/<stem>.ogg (requires Gate 3 approval).",
    )
    ap.add_argument(
        "--only",
        default="",
        help="Comma-separated subset of stem paths (e.g. combat/cast/qi_channel,combat/impact/slash_cut).",
    )
    ap.add_argument(
        "--force",
        action="store_true",
        help="Regenerate raw files even if already staged.",
    )
    ap.add_argument(
        "--ffmpeg",
        default=None,
        help="Optional explicit path to ffmpeg executable.",
    )
    return ap.parse_args(argv)


def main(argv: list[str] | None = None) -> int:
    args = parse_args(argv)
    specs = list(PILOT_STEMS)
    if args.only.strip():
        wanted = [s.strip() for s in args.only.split(",") if s.strip()]
        by_stem = {s.stem: s for s in specs}
        unknown = [w for w in wanted if w not in by_stem]
        if unknown:
            print(f"Error: unknown stem(s) in --only: {unknown}", file=sys.stderr)
            return 1
        specs = [by_stem[w] for w in wanted]

    _, missing_from_recipes = verify_pilot_stems_against_recipes(specs)
    if missing_from_recipes:
        print(
            f"Error: pilot stem(s) not referenced in assets/data/sfx_recipes.json: {missing_from_recipes}",
            file=sys.stderr,
        )
        return 1

    out_dir = Path(args.out)
    if not out_dir.is_absolute():
        out_dir = (REPO_ROOT / out_dir).resolve()

    install_mod = _load_install_audio_module()
    ffmpeg_exe = install_mod.resolve_ffmpeg(args.ffmpeg)

    total_sec = sum(s.duration_sec for s in specs)
    est_credits = total_sec * EST_CREDITS_PER_SEC
    est_usd = (est_credits / 1000.0) * EST_USD_PER_1K_CREDITS

    counts_by_group = {
        "atomic": sum(1 for s in specs if s.category.startswith("atomic_")),
        "hero_t3": sum(1 for s in specs if s.category == "hero_t3"),
        "ward_shatter": sum(1 for s in specs if s.category == "ward_shatter"),
    }

    if args.plan or not args.confirm_spend:
        print("=== ElevenLabs Combat SFX Pilot Plan (Dry Run — 0 API Calls) ===")
        print(f"Model:           {ELEVENLABS_MODEL_ID} ({ELEVENLABS_SFX_ENDPOINT})")
        print(
            f"Pilot stems:     {len(specs)} total "
            f"({counts_by_group['atomic']} atomic + {counts_by_group['hero_t3']} Tier-3 hero + {counts_by_group['ward_shatter']} ward shatters)"
        )
        print(f"Recipe check:    PASS ({len(specs)}/{len(specs)} verified in assets/data/sfx_recipes.json)")
        print(f"Total duration:  {total_sec:.2f}s")
        print(f"Est. credits:    ~{est_credits:.0f} credits (~${est_usd:.3f} USD; cap ${MAX_PILOT_SPEND_USD:.2f})")
        print(f"Loudness hook:   tools/audio/install_audio.py (-16 LUFS, -1.5 dBTP, libvorbis -q:a 5)")
        print(f"ffmpeg status:   {ffmpeg_exe if ffmpeg_exe else 'NOT FOUND (install via winget install Gyan.FFmpeg)'}")
        print(f"Staging dir:     {out_dir}")
        print()
        print(f"  {'#':>2}  {'Category':<17}  {'Dur':>5}  {'Stem Path':<40}  Target OGG")
        print(f"  {'--':>2}  {'-' * 17}  {'-' * 5}  {'-' * 40}  {'-' * 36}")
        for idx, s in enumerate(specs, 1):
            print(
                f"  {idx:2d}  {s.category:<17}  {s.duration_sec:4.2f}s  {s.stem:<40}  assets/audio/sfx/{s.stem}.ogg"
            )
        if not args.plan:
            print("\nNo API calls made. Set ELEVENLABS_API_KEY and pass `--pilot --confirm-spend` to generate.")
        return 0

    if est_usd > MAX_PILOT_SPEND_USD:
        print(f"Error: estimated spend ${est_usd:.3f} exceeds cap ${MAX_PILOT_SPEND_USD:.2f}.", file=sys.stderr)
        return 1

    api_key = resolve_elevenlabs_api_key()
    raw_dir = out_dir / "raw_mp3"
    norm_dir = out_dir / "normalized_ogg"
    raw_dir.mkdir(parents=True, exist_ok=True)
    norm_dir.mkdir(parents=True, exist_ok=True)

    manifest_entries: list[dict[str, Any]] = []
    generated = 0
    for idx, spec in enumerate(specs, 1):
        raw_mp3 = raw_dir / f"{spec.stem}.mp3"
        staged_ogg = norm_dir / f"{spec.stem}.ogg"
        raw_mp3.parent.mkdir(parents=True, exist_ok=True)

        if args.force or not raw_mp3.is_file():
            print(f"[{idx:02d}/{len(specs):02d}] Generating {spec.stem} ({spec.duration_sec:.2f}s)...", flush=True)
            audio_bytes = call_elevenlabs_sfx(spec, api_key)
            raw_mp3.write_bytes(audio_bytes)
            generated += 1
        else:
            print(f"[{idx:02d}/{len(specs):02d}] Cached raw {spec.stem}", flush=True)

        normalize_to_ogg_lufs(
            install_mod,
            raw_mp3,
            staged_ogg,
            lufs=install_mod.DEFAULT_LUFS["sfx"],
            overwrite=True,
            ffmpeg_path=args.ffmpeg,
        )

        installed_path: str | None = None
        if args.install:
            dest_ogg = ASSETS_SFX_DIR / f"{spec.stem}.ogg"
            normalize_to_ogg_lufs(
                install_mod,
                raw_mp3,
                dest_ogg,
                lufs=install_mod.DEFAULT_LUFS["sfx"],
                overwrite=True,
                ffmpeg_path=args.ffmpeg,
            )
            installed_path = str(dest_ogg.relative_to(REPO_ROOT).as_posix())

        manifest_entries.append(
            {
                "stem": spec.stem,
                "category": spec.category,
                "duration_sec": spec.duration_sec,
                "prompt": spec.prompt,
                "raw_mp3": str(raw_mp3.relative_to(REPO_ROOT).as_posix()),
                "staged_ogg": str(staged_ogg.relative_to(REPO_ROOT).as_posix()),
                "installed_ogg": installed_path,
                "lufs_target": install_mod.DEFAULT_LUFS["sfx"],
            }
        )

    manifest = {
        "generated_utc": dt.datetime.now(dt.timezone.utc).isoformat(),
        "model_id": ELEVENLABS_MODEL_ID,
        "generated_this_run": generated,
        "est_credits": round(est_credits, 1),
        "est_usd": round(est_usd, 4),
        "stems": manifest_entries,
    }
    manifest_path = out_dir / "sfx_pilot_manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"\nDone. Generated {generated} clips, normalized {len(specs)} OGGs (-16 LUFS). Manifest: {manifest_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
