#!/usr/bin/env python3
r"""Shared helpers for all player-facing static compendium site exporters.

API Contract (for Wave 1 & Wave 2 exporters under tools/site/):
  Paths:
    REPO_ROOT      : Path -> repository root
    SITE_DIR       : Path -> <repo>/site
    SITE_DATA_DIR  : Path -> <repo>/site/data
    ASSETS_DIR     : Path -> <repo>/assets
    DATA_DIR       : Path -> <repo>/assets/data  (alias: ASSETS_DATA)
    L10N_EN        : Path -> <repo>/assets/data/l10n/en
    L10N_VI        : Path -> <repo>/assets/data/l10n/vi

  Data & L10n Loading:
    load_json(path) -> Any
    load_data(filename) -> Any
    load_l10n(filename) -> tuple[dict[str, Any], dict[str, Any]]
        Returns (en_records, vi_records), unwrapping the top-level "records"
        mapping automatically. Missing files return {}.

  Bilingual Helpers:
    bilingual(en, vi="") -> str | dict[str, str]
        Returns compact {"en": ..., "vi": ...}, or a plain string if identical.
    bilingual_dict(en, vi="") -> dict[str, str]
        Always returns {"en": ..., "vi": ...}.
    l10n_pair(en_map, vi_map, key, field, fallback="") -> tuple[str, str]
    l10n_field(en_map, vi_map, key, field, fallback="") -> str | dict[str, str]

  Bundle Writing & Drift Check:
    render_data_bundle_bytes(var_name, payload) -> bytes
    render_json_bytes(payload, compact=True) -> bytes
    write_data_bundle(name, var_name, payload, write_json=False, check=False) -> list[str]
        Writes site/data/<name>.data.js as UTF-8 `window.<var_name> = ...;`
        with `</` escaped to `<\/` (and optionally site/data/<name>.json).
        When check=True, compares against on-disk bytes and returns drift errors.

  Rating / Formula E Helpers:
    gd_round(x) -> int
    round_3sf(x) -> float
    power_number(rating, anchors, power_bases) -> int

  Asset & Search Utilities:
    asset_rel(rel_from_assets) -> tuple[bool, str]
    norm_search(text) -> str
    cap_first(text) -> str
    cap_tiers(text) -> str
"""

from __future__ import annotations

import argparse
import json
import math
import sys
import unicodedata
from pathlib import Path
from typing import Any, Callable

REPO_ROOT: Path = Path(__file__).resolve().parents[2]
SITE_DIR: Path = REPO_ROOT / "site"
SITE_DATA_DIR: Path = SITE_DIR / "data"
ASSETS_DIR: Path = REPO_ROOT / "assets"
DATA_DIR: Path = ASSETS_DIR / "data"
ASSETS_DATA: Path = DATA_DIR
L10N_EN: Path = DATA_DIR / "l10n" / "en"
L10N_VI: Path = DATA_DIR / "l10n" / "vi"

# Canonical heraldry palette for the 7 Great Sects (harmonized with dark hardwood & parchment themes)
GREAT_SECT_COLORS: dict[str, str] = {
    "thien_xu": "#d5a356",    # Imperial Burnished Gold (Kim / Thổ)
    "tung_dao": "#4fa37a",    # Deep Pine Jade (Mộc / Thủy)
    "lac_ha": "#d17652",      # Sunset Cinnabar (Thổ / Mộc)
    "thinh_vu": "#9f6ee0",    # Storm-Thunder Amethyst (Kim / Lôi)
    "bang_tam": "#68b8db",    # Glacial Cerulean (Thủy / Băng)
    "thuy_vi": "#6eb874",     # Verdant Emerald Mist (Mộc / Thổ)
    "phuong_minh": "#d9564c", # Phoenix Vermilion (Hỏa / Mộc)
}

ELEMENT_FALLBACK_COLORS: dict[str, str] = {
    "kim": "#d6b85a",
    "moc": "#58a86a",
    "thuy": "#4d8fd6",
    "hoa": "#d66045",
    "tho": "#b58b52",
    "phong": "#6ac4b1",
    "huyet": "#c44454",
    "hu_khong": "#8c6cd6",
    "loi": "#a474e8",
    "am": "#7c82a6",
    "hon_don": "#c06eb8",
    "quang": "#e8cf72",
    "bang": "#7ec8e8",
}

THIEN_PHU_ORDER: tuple[str, ...] = (
    "ngo_tinh",
    "can_cot",
    "than_hon",
    "khi_van",
    "dao_tam",
    "mi_luc",
)

REALM_INDEX: dict[str, int] = {
    "luyen_khi": 0,
    "truc_co": 1,
    "ket_dan": 2,
    "nguyen_anh": 3,
    "hoa_than": 4,
}


def load_json(path: Path | str) -> Any:
    """Read and parse a UTF-8 JSON file."""
    p = Path(path)
    with p.open("r", encoding="utf-8") as fh:
        return json.load(fh)


def load_data(filename: str) -> Any:
    """Load a JSON file from assets/data/<filename>."""
    return load_json(DATA_DIR / filename)


def _extract_l10n_records(raw: Any) -> dict[str, Any]:
    if not isinstance(raw, dict):
        return {}
    recs = raw.get("records")
    if isinstance(recs, dict):
        return recs
    return raw


def load_l10n(filename: str) -> tuple[dict[str, Any], dict[str, Any]]:
    """Load (en_records, vi_records) from assets/data/l10n/{en,vi}/<filename>."""
    en_path = L10N_EN / filename
    vi_path = L10N_VI / filename
    en_dict = _extract_l10n_records(load_json(en_path)) if en_path.is_file() else {}
    vi_dict = _extract_l10n_records(load_json(vi_path)) if vi_path.is_file() else {}
    return en_dict, vi_dict


def _clean_str(val: Any) -> str:
    if val is None:
        return ""
    return str(val).strip()


def bilingual(en: Any, vi: Any = "") -> dict[str, str] | str:
    """Return compact bilingual value: single string if en == vi, else {'en', 'vi'}."""
    en_s = _clean_str(en)
    vi_s = _clean_str(vi)
    if not en_s and not vi_s:
        return ""
    if not en_s:
        en_s = vi_s
    if not vi_s:
        vi_s = en_s
    if en_s == vi_s:
        return en_s
    return {"en": en_s, "vi": vi_s}


def bilingual_dict(en: Any, vi: Any = "") -> dict[str, str]:
    """Always return {'en': ..., 'vi': ...} with fallback filling."""
    en_s = _clean_str(en)
    vi_s = _clean_str(vi)
    if not en_s:
        en_s = vi_s
    if not vi_s:
        vi_s = en_s
    return {"en": en_s, "vi": vi_s}


def l10n_pair(
    en_map: dict[str, Any],
    vi_map: dict[str, Any],
    key: str,
    field: str,
    fallback: Any = "",
) -> tuple[str, str]:
    """Resolve (en_str, vi_str) from l10n record maps with graceful fallback."""
    fb = _clean_str(fallback)
    en_rec = en_map.get(key)
    vi_rec = vi_map.get(key)
    en_val = _clean_str(en_rec.get(field)) if isinstance(en_rec, dict) else ""
    vi_val = _clean_str(vi_rec.get(field)) if isinstance(vi_rec, dict) else ""
    if not en_val:
        en_val = fb or vi_val
    if not vi_val:
        vi_val = fb or en_val
    return en_val, vi_val


def l10n_field(
    en_map: dict[str, Any],
    vi_map: dict[str, Any],
    key: str,
    field: str,
    fallback: Any = "",
) -> dict[str, str] | str:
    """Resolve a compact bilingual value from l10n record maps."""
    en_val, vi_val = l10n_pair(en_map, vi_map, key, field, fallback)
    return bilingual(en_val, vi_val)


def gd_round(x: float) -> int:
    """Match Godot's roundf/roundi (round half away from zero)."""
    return math.floor(x + 0.5) if x >= 0.0 else math.ceil(x - 0.5)


def round_3sf(x: float) -> float:
    """Match RatingLadder.round_3sf() in src/gameplay/combat/ranking/rating_ladder.gd."""
    if x <= 0.0:
        return 0.0
    e = math.floor(math.log(x) / math.log(10.0))
    scale = 10.0 ** float(e - 2)
    return float(gd_round(x / scale)) * scale


def power_number(rating: float, anchors: list[float], power_bases: list[float]) -> int:
    """Exact Formula E matching RatingLadder.power_number()."""
    n = len(anchors)
    rs = 0
    for r in range(min(n - 2, 3), -1, -1):
        if anchors[r] <= rating:
            rs = r
            break
    raw = power_bases[rs] * (10.0 ** ((rating - anchors[rs]) / (anchors[rs + 1] - anchors[rs])))
    return max(1, int(gd_round(round_3sf(raw))))


def render_data_bundle_bytes(var_name: str, payload: Any) -> bytes:
    """Serialize payload as single-line UTF-8 `window.<var_name> = ...;` safe for inline <script>."""
    encoded = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).replace("</", "<\\/")
    return f"window.{var_name} = {encoded};\n".encode("utf-8")


def render_json_bytes(payload: Any, compact: bool = True) -> bytes:
    """Serialize payload as UTF-8 JSON bytes."""
    if compact:
        text = json.dumps(payload, ensure_ascii=False, separators=(",", ":")) + "\n"
    else:
        text = json.dumps(payload, ensure_ascii=False, indent=2) + "\n"
    return text.encode("utf-8")


def check_files_match(expected_files: dict[Path, bytes]) -> list[str]:
    """Compare on-disk bytes against expected bytes (normalizing CRLF/LF); returns list of drift descriptions."""
    diffs: list[str] = []
    for path, expected in expected_files.items():
        if not path.is_file():
            diffs.append(f"MISSING: {path.relative_to(REPO_ROOT)}")
            continue
        actual = path.read_bytes()
        if actual.replace(b"\r\n", b"\n") != expected.replace(b"\r\n", b"\n"):
            diffs.append(
                f"DRIFT: {path.relative_to(REPO_ROOT)} "
                f"(on-disk {len(actual):,} bytes != generated {len(expected):,} bytes)"
            )
    return diffs


def write_data_bundle(
    name: str,
    var_name: str,
    payload: Any,
    write_json: bool = False,
    check: bool = False,
    filename: str | None = None,
) -> list[str]:
    """Write `site/data/<name>.data.js` (and optional `.json`), or check for drift.

    Returns an empty list on success; when `check=True`, returns a list of
    missing/drift messages if files differ from generated bytes.
    """
    js_name = filename if filename else f"{name}.data.js"
    expected: dict[Path, bytes] = {
        SITE_DATA_DIR / js_name: render_data_bundle_bytes(var_name, payload),
    }
    if write_json:
        expected[SITE_DATA_DIR / f"{name}.json"] = render_json_bytes(payload, compact=True)

    if check:
        return check_files_match(expected)

    SITE_DATA_DIR.mkdir(parents=True, exist_ok=True)
    for path, content in expected.items():
        path.write_bytes(content)
    return []


def asset_rel(rel_from_assets: str, repo_root: Path = REPO_ROOT) -> tuple[bool, str]:
    """Check whether `assets/<rel_from_assets>` exists on disk.

    Returns (exists, normalized_rel_from_assets_or_empty).
    """
    clean = rel_from_assets.lstrip("/").replace("\\", "/")
    if clean.startswith("assets/"):
        clean = clean[len("assets/"):]
    exists = (repo_root / "assets" / clean).is_file()
    return exists, (clean if exists else "")


def norm_search(text: str) -> str:
    """Normalize Vietnamese/Unicode text for diacritic-insensitive search."""
    if not text:
        return ""
    decomposed = unicodedata.normalize("NFD", str(text))
    stripped = "".join(ch for ch in decomposed if unicodedata.category(ch) != "Mn")
    return stripped.replace("đ", "d").replace("Đ", "d").lower()


def cap_first(text: Any) -> str:
    """Uppercase the first alphabetic character without altering the rest of the string.

    Preserves leading whitespace/punctuation and handles Unicode/Vietnamese letters
    cleanly (e.g., 'đan sư' -> 'Đan sư', 'ế' -> 'Ế', 'the Cliff Hall' -> 'The Cliff Hall').
    """
    if text is None:
        return ""
    s = str(text)
    for idx, ch in enumerate(s):
        if ch.isalpha():
            return s[:idx] + ch.upper() + s[idx + 1:]
    return s


def cap_tiers(text: Any) -> str:
    """Apply cap_first() to each `' / '`-delimited segment (e.g., tiered trait names)."""
    if text is None:
        return ""
    s = str(text)
    if " / " not in s:
        return cap_first(s)
    return " / ".join(cap_first(part) for part in s.split(" / "))


def run_exporter_cli(
    *,
    description: str,
    bundle_name: str,
    var_name: str,
    build_fn: Callable[[], Any],
    selftest_fn: Callable[[Any], Any],
    selftest_ok_msg: Callable[[Any], str] | None = None,
    wrote_msg: Callable[[Any, Path], str] | None = None,
    allow_json: bool = True,
    extra_files_fn: Callable[[Any], dict[Path, bytes]] | None = None,
    selftest_err_limit: int | None = None,
    argv: list[str] | None = None,
) -> int:
    """Shared CLI driver for static compendium site exporters (--check, --selftest, --json)."""
    parser = argparse.ArgumentParser(description=description)
    if allow_json:
        parser.add_argument("--json", action="store_true", help=f"Also write compact site/data/{bundle_name}.json.")
    parser.add_argument("--check", action="store_true", help=f"Verify site/data/{bundle_name}.data.js matches generated bytes.")
    parser.add_argument("--selftest", action="store_true", help="Run dataset integrity checks without writing.")
    args = parser.parse_args(argv)
    write_json = bool(getattr(args, "json", False))

    payload = build_fn()
    if args.selftest:
        res = selftest_fn(payload)
        if isinstance(res, int):
            if res != 0:
                return res
        elif res:
            shown = res[:selftest_err_limit] if selftest_err_limit else res
            for err in shown:
                print(f"SELFTEST FAIL: {err}", file=sys.stderr)
            return 1
        elif selftest_ok_msg:
            print(selftest_ok_msg(payload))
        if not args.check:
            return 0

    extra_files = extra_files_fn(payload) if extra_files_fn else {}
    diffs = write_data_bundle(bundle_name, var_name, payload, write_json=write_json, check=args.check)
    if args.check:
        if extra_files:
            diffs.extend(check_files_match(extra_files))
        if diffs:
            for d in diffs:
                print(d, file=sys.stderr)
            return 1
        print(f"CHECK OK: site/data/{bundle_name}.data.js matches generated bytes.")
        return 0

    if extra_files:
        SITE_DATA_DIR.mkdir(parents=True, exist_ok=True)
        for path, content in extra_files.items():
            path.write_bytes(content)

    out_path = SITE_DATA_DIR / f"{bundle_name}.data.js"
    if wrote_msg:
        print(wrote_msg(payload, out_path))
    else:
        print(f"Wrote {out_path.relative_to(REPO_ROOT)} ({out_path.stat().st_size:,} bytes)")
    return 0
