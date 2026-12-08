#!/usr/bin/env python3
"""Deterministic, idempotent portrait-synchronized Heavenly Tribulation VFX & SFX stamper.

Stamps all 15 Act XI Heavenly Tribulation (Thien Kiep) bosses and 5 lifecycle
transition cues into:
  - assets/data/vfx_recipes.json (`tribulation_bosses` + `special.tribulation_strike` shared prop refs)
  - assets/data/sfx_recipes.json (`tribulation_bosses` + 5 lifecycle cues under `special`)

Preserves 100% of existing top-level sections (`archetypes`, `arts`, `wards`, `special`,
`companions`, `talismans`) and verifies every referenced `.webp` and `.ogg` asset
(plus all 30 P1/P2 portraits) exists on disk before writing.

Usage (from repo root):
  python -I tools/asset-pipeline/vfx/stamp_tribulation_recipes.py
  python -I tools/asset-pipeline/vfx/stamp_tribulation_recipes.py --check
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
DATA_DIR = REPO_ROOT / "assets" / "data"
VFX_RECIPES_PATH = DATA_DIR / "vfx_recipes.json"
SFX_RECIPES_PATH = DATA_DIR / "sfx_recipes.json"
TRIBULATION_BOSSES_PATH = DATA_DIR / "tribulation_bosses.json"

SHARED_VORTEX_TEX = "res://assets/vfx/tribulation/trib_sky_vortex_halo.webp"
SHARED_SEAL_TEX = "res://assets/vfx/tribulation/trib_phase2_seal_burst.webp"
SHARED_PILLAR_TEX = "res://assets/vfx/tribulation/trib_heaven_bolt_pillar.webp"

HEX_RE = re.compile(r"^#[0-9A-Fa-f]{6}$")


def _proj(stem: str) -> str:
    return f"res://assets/vfx/projectiles/{stem}.webp"


def _flipbook(boss_id: str) -> str:
    return f"res://assets/vfx/flipbooks/trib_{boss_id}.webp"


def _res_to_path(res_uri: str) -> Path:
    if not res_uri.startswith("res://"):
        raise ValueError(f"Expected res:// URI, got {res_uri!r}")
    return REPO_ROOT / res_uri[len("res://"):]


# Curated portrait-synchronized VFX palettes, projectiles, and sacred mandalas
# derived directly from all 30 Phase 1 & Phase 2 painted portraits in
# `assets/portraits/tribulation/<boss_id>{,__p2}.webp`.
BOSS_VFX_SPECS: dict[str, dict[str, Any]] = {
    "tk_na_canh_loi_chuy": {
        "primary": "#DFB95A",
        "core": "#FFF4D2",
        "shadow": "#2B2114",
        "backdrop_primary": "#6F5D3D",
        "backdrop_shadow": "#27231E",
        "element": "metal",
        "projectile_sprite": _proj("proj_earth_meteor"),
        "secondary_projectile": _proj("proj_lightning_fork"),
        "mandala": {"sides": 8, "inner_motif": 4, "outer_band": 2, "rings": 3, "stages": 2},
    },
    "tk_na_xich_phong_tuy": {
        "primary": "#D94B2B",
        "core": "#FFB484",
        "shadow": "#35130B",
        "backdrop_primary": "#7F2213",
        "backdrop_shadow": "#3B120B",
        "element": "wind",
        "projectile_sprite": _proj("proj_wind_crescent"),
        "secondary_projectile": _proj("proj_blood_sickle"),
        "mandala": {"sides": 6, "inner_motif": 3, "outer_band": 4, "rings": 3, "stages": 2},
    },
    "tk_na_thanh_loi_kiet": {
        "primary": "#2CDAD9",
        "core": "#C2FFFF",
        "shadow": "#0A2830",
        "backdrop_primary": "#115D73",
        "backdrop_shadow": "#062633",
        "element": "thunder",
        "projectile_sprite": _proj("proj_lightning_fork"),
        "secondary_projectile": _proj("proj_needle_stream"),
        "mandala": {"sides": 8, "inner_motif": 2, "outer_band": 1, "rings": 3, "stages": 2},
    },
    "tk_na_cuu_viem_hoa": {
        "primary": "#F07B18",
        "core": "#FFE474",
        "shadow": "#3D1606",
        "backdrop_primary": "#892F05",
        "backdrop_shadow": "#2E1107",
        "element": "fire",
        "projectile_sprite": _proj("proj_fire_phoenix"),
        "secondary_projectile": _proj("proj_star_comet"),
        "mandala": {"sides": 9, "inner_motif": 6, "outer_band": 3, "rings": 3, "stages": 2},
    },
    "tk_na_tam_ma_dao_anh": {
        "primary": "#9B72E6",
        "core": "#E5D8FF",
        "shadow": "#120C1F",
        "backdrop_primary": "#342D47",
        "backdrop_shadow": "#0B0A0F",
        "element": "soul",
        "projectile_sprite": _proj("proj_soul_wisp_skull"),
        "secondary_projectile": _proj("proj_eclipse_orb"),
        "mandala": {"sides": 7, "inner_motif": 5, "outer_band": 5, "rings": 3, "stages": 2},
    },
    "tk_na_am_phong_hon": {
        "primary": "#5BC4AE",
        "core": "#D6FAF0",
        "shadow": "#142B2D",
        "backdrop_primary": "#40565C",
        "backdrop_shadow": "#162024",
        "element": "soul",
        "projectile_sprite": _proj("proj_guqin_wave"),
        "secondary_projectile": _proj("proj_soul_wisp_skull"),
        "mandala": {"sides": 6, "inner_motif": 7, "outer_band": 4, "rings": 3, "stages": 2},
    },
    "tk_kim_loi_ton": {
        "primary": "#A852EB",
        "core": "#FFE094",
        "shadow": "#1C0C2A",
        "backdrop_primary": "#532E50",
        "backdrop_shadow": "#191022",
        "element": "thunder",
        "projectile_sprite": _proj("proj_lightning_fork"),
        "secondary_projectile": _proj("proj_golden_palm"),
        "mandala": {"sides": 9, "inner_motif": 1, "outer_band": 0, "rings": 4, "stages": 3},
    },
    "tk_cuu_tieu_hinh": {
        "primary": "#9ABCE0",
        "core": "#EEF7FF",
        "shadow": "#111926",
        "backdrop_primary": "#3A4655",
        "backdrop_shadow": "#12171C",
        "element": "metal",
        "projectile_sprite": _proj("proj_heavy_cleaver"),
        "secondary_projectile": _proj("proj_spirit_sword"),
        "mandala": {"sides": 8, "inner_motif": 4, "outer_band": 2, "rings": 3, "stages": 2},
    },
    "tk_huyen_nhac_loi": {
        "primary": "#D4962A",
        "core": "#FFE6A3",
        "shadow": "#1E1508",
        "backdrop_primary": "#38240A",
        "backdrop_shadow": "#130D02",
        "element": "earth",
        "projectile_sprite": _proj("proj_earth_meteor"),
        "secondary_projectile": _proj("proj_golden_palm"),
        "mandala": {"sides": 4, "inner_motif": 0, "outer_band": 2, "rings": 3, "stages": 2},
    },
    "tk_thien_hoa_kiem": {
        "primary": "#E83E26",
        "core": "#FFD4A6",
        "shadow": "#2D0E09",
        "backdrop_primary": "#831F17",
        "backdrop_shadow": "#300C05",
        "element": "fire",
        "projectile_sprite": _proj("proj_fire_phoenix"),
        "secondary_projectile": _proj("proj_lightning_fork"),
        "mandala": {"sides": 8, "inner_motif": 6, "outer_band": 3, "rings": 3, "stages": 2},
    },
    "tk_huyen_bang_loi": {
        "primary": "#3C88FF",
        "core": "#D8F0FF",
        "shadow": "#0D1E47",
        "backdrop_primary": "#274D8D",
        "backdrop_shadow": "#061638",
        "element": "ice",
        "projectile_sprite": _proj("proj_ice_lance"),
        "secondary_projectile": _proj("proj_lightning_fork"),
        "mandala": {"sides": 6, "inner_motif": 2, "outer_band": 1, "rings": 3, "stages": 2},
    },
    "tk_ngu_hanh_loi": {
        "primary": "#E8D27A",
        "core": "#FFF8E2",
        "shadow": "#1C1D2E",
        "backdrop_primary": "#4E5765",
        "backdrop_shadow": "#1A1924",
        "element": "chaos",
        "projectile_sprite": _proj("proj_eclipse_orb"),
        "secondary_projectile": _proj("proj_star_comet"),
        "mandala": {"sides": 5, "inner_motif": 1, "outer_band": 0, "rings": 4, "stages": 3},
    },
    "tk_tam_ma_loi_anh": {
        "primary": "#8D64F2",
        "core": "#E4D8FF",
        "shadow": "#130E29",
        "backdrop_primary": "#44396A",
        "backdrop_shadow": "#19182A",
        "element": "soul",
        "projectile_sprite": _proj("proj_eclipse_orb"),
        "secondary_projectile": _proj("proj_star_comet"),
        "mandala": {"sides": 8, "inner_motif": 5, "outer_band": 5, "rings": 3, "stages": 2},
    },
    "tk_u_minh_than_kiep": {
        "primary": "#B2C4D6",
        "core": "#F2F8FF",
        "shadow": "#171C24",
        "backdrop_primary": "#393D43",
        "backdrop_shadow": "#0E1114",
        "element": "soul",
        "projectile_sprite": _proj("proj_spear_lance"),
        "secondary_projectile": _proj("proj_needle_stream"),
        "mandala": {"sides": 7, "inner_motif": 7, "outer_band": 4, "rings": 3, "stages": 2},
    },
    "tk_nghiep_hoa_loi_kiep": {
        "primary": "#DC2D3E",
        "core": "#FFA3AC",
        "shadow": "#24080A",
        "backdrop_primary": "#3D0D0F",
        "backdrop_shadow": "#130504",
        "element": "blood",
        "projectile_sprite": _proj("proj_blood_sickle"),
        "secondary_projectile": _proj("proj_talisman_dart"),
        "mandala": {"sides": 9, "inner_motif": 5, "outer_band": 3, "rings": 4, "stages": 3},
    },
}

LIFECYCLE_SFX_CUES: dict[str, dict[str, Any]] = {
    "trib_phase2_manifest": {
        "stem": "combat/tribulation/trib_phase2_manifest",
        "gain_db": 1.0,
        "music_duck_db": -5.5,
        "music_duck_ms": 1500,
    },
    "trib_wave_reveal": {
        "stem": "combat/tribulation/trib_wave_reveal",
        "gain_db": 0.0,
        "music_duck_db": -2.0,
        "music_duck_ms": 900,
    },
    "trib_cloud_strike_impact": {
        "stem": "combat/tribulation/trib_cloud_strike_impact",
        "gain_db": 0.5,
        "music_duck_db": -3.5,
        "music_duck_ms": 1000,
    },
    "trib_survived_ascend": {
        "stem": "combat/tribulation/trib_survived_ascend",
        "gain_db": 0.5,
        "music_duck_db": -3.5,
        "music_duck_ms": 1800,
    },
    "trib_death_fall": {
        "stem": "combat/tribulation/trib_death_fall",
        "gain_db": 0.5,
        "music_duck_db": -4.0,
        "music_duck_ms": 1600,
    },
}


def _sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def _load_json_with_eol(path: Path) -> tuple[dict[str, Any], str]:
    raw = path.read_bytes()
    eol = "\r\n" if b"\r\n" in raw else "\n"
    return json.loads(raw.decode("utf-8")), eol


def _serialize_json(doc: dict[str, Any], eol: str) -> bytes:
    text = json.dumps(doc, indent=2, ensure_ascii=False) + "\n"
    if eol == "\r\n":
        text = text.replace("\n", "\r\n")
    return text.encode("utf-8")


def _build_boss_vfx_entry(boss_id: str, spec: dict[str, Any]) -> dict[str, Any]:
    return {
        "primary": spec["primary"],
        "core": spec["core"],
        "shadow": spec["shadow"],
        "backdrop_primary": spec["backdrop_primary"],
        "backdrop_shadow": spec["backdrop_shadow"],
        "element": spec["element"],
        "flipbook": _flipbook(boss_id),
        "vortex_tex": SHARED_VORTEX_TEX,
        "seal_tex": SHARED_SEAL_TEX,
        "pillar_tex": SHARED_PILLAR_TEX,
        "projectile_sprite": spec["projectile_sprite"],
        "secondary_projectile": spec["secondary_projectile"],
        "mandala": dict(spec["mandala"]),
    }


def _build_boss_sfx_entry(boss_id: str) -> dict[str, Any]:
    return {
        "stem": f"combat/tribulation/boss_{boss_id}",
        "gain_db": 0.5,
        "music_duck_db": -4.5,
        "music_duck_ms": 1200,
    }


def _verify_assets_and_specs(
    boss_order: list[str],
    tribulation_bosses_vfx: dict[str, dict[str, Any]],
    tribulation_bosses_sfx: dict[str, dict[str, Any]],
) -> tuple[list[Path], list[Path]]:
    assert set(boss_order) == set(BOSS_VFX_SPECS.keys()), (
        f"Mismatch between tribulation_bosses.json ({len(boss_order)}) and BOSS_VFX_SPECS ({len(BOSS_VFX_SPECS)})"
    )
    assert len(boss_order) == 15, f"Expected 15 bosses, got {len(boss_order)}"

    verified_webp: list[Path] = []
    verified_ogg: list[Path] = []
    seen_webp: set[Path] = set()
    seen_ogg: set[Path] = set()

    def _assert_webp(res_uri: str, label: str) -> None:
        p = _res_to_path(res_uri)
        if not p.is_file():
            raise FileNotFoundError(f"Missing .webp asset for {label}: {p}")
        if p not in seen_webp:
            seen_webp.add(p)
            verified_webp.append(p)

    def _assert_ogg(stem: str, label: str) -> None:
        p = REPO_ROOT / "assets" / "audio" / "sfx" / f"{stem}.ogg"
        if not p.is_file():
            raise FileNotFoundError(f"Missing .ogg asset for {label}: {p}")
        if p not in seen_ogg:
            seen_ogg.add(p)
            verified_ogg.append(p)

    for res_uri in (SHARED_VORTEX_TEX, SHARED_SEAL_TEX, SHARED_PILLAR_TEX):
        _assert_webp(res_uri, "shared tribulation prop")

    for bid in boss_order:
        v = tribulation_bosses_vfx[bid]
        for color_key in ("primary", "core", "shadow", "backdrop_primary", "backdrop_shadow"):
            assert HEX_RE.match(v[color_key]), f"{bid}.{color_key} invalid hex: {v[color_key]}"

        m = v["mandala"]
        assert 4 <= m["sides"] <= 9, f"{bid}: invalid mandala sides {m['sides']}"
        assert 0 <= m["inner_motif"] <= 7, f"{bid}: invalid inner_motif {m['inner_motif']}"
        assert 0 <= m["outer_band"] <= 5, f"{bid}: invalid outer_band {m['outer_band']}"
        assert m["rings"] in (3, 4), f"{bid}: invalid rings {m['rings']}"
        assert m["stages"] in (2, 3), f"{bid}: invalid stages {m['stages']}"

        _assert_webp(v["flipbook"], f"{bid}.flipbook")
        _assert_webp(v["vortex_tex"], f"{bid}.vortex_tex")
        _assert_webp(v["seal_tex"], f"{bid}.seal_tex")
        _assert_webp(v["pillar_tex"], f"{bid}.pillar_tex")
        _assert_webp(v["projectile_sprite"], f"{bid}.projectile_sprite")
        _assert_webp(v["secondary_projectile"], f"{bid}.secondary_projectile")
        _assert_webp(f"res://assets/portraits/tribulation/{bid}.webp", f"{bid} P1 portrait")
        _assert_webp(f"res://assets/portraits/tribulation/{bid}__p2.webp", f"{bid} P2 portrait")

        s = tribulation_bosses_sfx[bid]
        _assert_ogg(s["stem"], f"sfx.tribulation_bosses.{bid}")

    for cue_id, cue in LIFECYCLE_SFX_CUES.items():
        _assert_ogg(cue["stem"], f"sfx.special.{cue_id}")

    return verified_webp, verified_ogg


def main() -> int:
    parser = argparse.ArgumentParser(description="Stamp portrait-synchronized Tribulation VFX & SFX recipes.")
    parser.add_argument("--check", action="store_true", help="Verify assets and changes without writing files.")
    args = parser.parse_args()

    bosses_doc = json.loads(TRIBULATION_BOSSES_PATH.read_text(encoding="utf-8"))
    boss_order = [str(b["id"]) for b in bosses_doc.get("bosses", [])]

    vfx_doc, vfx_eol = _load_json_with_eol(VFX_RECIPES_PATH)
    sfx_doc, sfx_eol = _load_json_with_eol(SFX_RECIPES_PATH)

    # Snapshot preserved keys/counts before mutation
    orig_vfx_arts_len = len(vfx_doc.get("arts", {}))
    orig_vfx_wards_len = len(vfx_doc.get("wards", {}))
    orig_vfx_tals_len = len(vfx_doc.get("talismans", {}))
    orig_vfx_arch_len = len(vfx_doc.get("archetypes", []))
    orig_sfx_arts_len = len(sfx_doc.get("arts", {}))
    orig_sfx_wards_len = len(sfx_doc.get("wards", {}))
    orig_sfx_comps_len = len(sfx_doc.get("companions", {}))
    orig_sfx_tals_len = len(sfx_doc.get("talismans", {}))

    # Build tribulation_bosses dictionaries in canonical boss order
    trib_vfx: dict[str, dict[str, Any]] = {
        bid: _build_boss_vfx_entry(bid, BOSS_VFX_SPECS[bid]) for bid in boss_order
    }
    trib_sfx: dict[str, dict[str, Any]] = {
        bid: _build_boss_sfx_entry(bid) for bid in boss_order
    }

    # Verify every referenced .webp and .ogg asset exists on disk
    verified_webp, verified_ogg = _verify_assets_and_specs(boss_order, trib_vfx, trib_sfx)

    # Stamp vfx_recipes.json (preserving all existing sections)
    vfx_special = vfx_doc.setdefault("special", {})
    assert "tribulation_strike" in vfx_special, "Expected special.tribulation_strike in vfx_recipes.json"
    strike = vfx_special["tribulation_strike"]
    strike["vortex_tex"] = SHARED_VORTEX_TEX
    strike["seal_tex"] = SHARED_SEAL_TEX
    strike["pillar_tex"] = SHARED_PILLAR_TEX
    vfx_doc["tribulation_bosses"] = trib_vfx

    # Stamp sfx_recipes.json (preserving all existing sections + special entries)
    sfx_special = sfx_doc.setdefault("special", {})
    for required_existing in ("tribulation_strike", "pb_start", "pb_interrupt"):
        assert required_existing in sfx_special, f"Expected special.{required_existing} in sfx_recipes.json"
    for cue_id, cue_spec in LIFECYCLE_SFX_CUES.items():
        sfx_special[cue_id] = dict(cue_spec)
    sfx_doc["tribulation_bosses"] = trib_sfx

    # Sanity-check zero loss of existing sections
    assert len(vfx_doc["arts"]) == orig_vfx_arts_len
    assert len(vfx_doc["wards"]) == orig_vfx_wards_len
    assert len(vfx_doc["talismans"]) == orig_vfx_tals_len
    assert len(vfx_doc["archetypes"]) == orig_vfx_arch_len
    assert len(sfx_doc["arts"]) == orig_sfx_arts_len
    assert len(sfx_doc["wards"]) == orig_sfx_wards_len
    assert len(sfx_doc["companions"]) == orig_sfx_comps_len
    assert len(sfx_doc["talismans"]) == orig_sfx_tals_len

    vfx_bytes = _serialize_json(vfx_doc, vfx_eol)
    sfx_bytes = _serialize_json(sfx_doc, sfx_eol)

    if not args.check:
        VFX_RECIPES_PATH.write_bytes(vfx_bytes)
        SFX_RECIPES_PATH.write_bytes(sfx_bytes)

    print(
        f"Verified {len(trib_vfx)}/15 tribulation bosses (VFX+SFX), "
        f"{len(LIFECYCLE_SFX_CUES)}/5 lifecycle cues, "
        f"{len(verified_webp)} unique .webp files, {len(verified_ogg)} unique .ogg files."
    )
    print(f"vfx_recipes.json SHA-256 ({'check' if args.check else 'written'}): {_sha256_bytes(vfx_bytes)}")
    print(f"sfx_recipes.json SHA-256 ({'check' if args.check else 'written'}): {_sha256_bytes(sfx_bytes)}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
