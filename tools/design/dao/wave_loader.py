#!/usr/bin/env python3
"""Shared loader for compact declarative Dao wave and pattern JSON data.

Loads wave specs, Combat Engine effects, l10n overlays, and planar patterns from:
  - `tools/design/dao/waves_data/waves.json.gz`
  - `tools/design/dao/waves_data/l10n_waves.json.gz`
  - `tools/design/dao/patterns/patterns.json.gz`

Also supports legacy/ad-hoc `.py` modules placed under `tools/design/dao/waves/` or
`tools/design/dao/patterns/` so future wave authoring works seamlessly alongside JSON data.

Standard-library Python 3 only; compatible with `python -I`.
"""
from __future__ import annotations

import glob
import gzip
import importlib.util
import json
import os
import sys
from types import SimpleNamespace
from typing import Any, Callable

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

DEFAULT_WAVES_DIR = os.path.join(HERE, "waves")
DEFAULT_WAVES_DATA_DIR = os.path.join(HERE, "waves_data")
DEFAULT_PATTERNS_DIR = os.path.join(HERE, "patterns")

WAVES_JSON_NAME = "waves.json"
L10N_WAVES_JSON_NAME = "l10n_waves.json"
PATTERNS_JSON_NAME = "patterns.json"

_CACHE: dict[str, Any] = {}


def _resolve_json_path(path: str) -> str | None:
    """Prefer `<path>.gz` if present, else `<path>` (or vice versa if `<path>` ends with `.gz`)."""
    abspath = os.path.abspath(path)
    if abspath.endswith(".gz"):
        cands = (abspath, abspath[:-3])
    else:
        cands = (abspath + ".gz", abspath)
    for cand in cands:
        if os.path.isfile(cand):
            return cand
    return None


def _load_json_cached(path: str) -> dict[str, Any]:
    resolved = _resolve_json_path(path)
    if resolved is None:
        return {}
    mtime = os.path.getmtime(resolved)
    cached = _CACHE.get(resolved)
    if cached is not None and cached[0] == mtime:
        return cached[1]
    if resolved.endswith(".gz"):
        with gzip.open(resolved, "rt", encoding="utf-8") as fh:
            data = json.load(fh)
    else:
        with open(resolved, encoding="utf-8") as fh:
            data = json.load(fh)
    _CACHE[resolved] = (mtime, data)
    return data


def _waves_data_dir_for(waves_dir: str) -> str:
    """Resolve the sibling `waves_data/` dir for a given `waves_dir` (or return it directly if it holds waves.json[.gz])."""
    if _resolve_json_path(os.path.join(waves_dir, WAVES_JSON_NAME)) is not None:
        return os.path.abspath(waves_dir)
    if os.path.abspath(waves_dir) == os.path.abspath(DEFAULT_WAVES_DIR):
        return DEFAULT_WAVES_DATA_DIR
    sibling = os.path.join(os.path.dirname(os.path.abspath(waves_dir)), "waves_data")
    if _resolve_json_path(os.path.join(sibling, WAVES_JSON_NAME)) is not None:
        return sibling
    return os.path.abspath(waves_dir)


def load_pattern_defs(patterns_dir: str = DEFAULT_PATTERNS_DIR) -> dict[str, dict[str, Any]]:
    """Return merged declarative pattern defs from `patterns/patterns.json.gz`."""
    pjson = os.path.join(patterns_dir, PATTERNS_JSON_NAME)
    return dict(_load_json_cached(pjson))


def load_pattern_silhouettes(patterns_dir: str = DEFAULT_PATTERNS_DIR) -> dict[str, Callable[..., dict[str, Any]]]:
    """Return `{sil_name: builder_fn}` from `patterns/patterns.json.gz` plus any `p_*.py` modules."""
    import pattern_lib

    out: dict[str, Callable[..., dict[str, Any]]] = {}
    for sname, pdef in load_pattern_defs(patterns_dir).items():
        out[sname] = pattern_lib.make_pattern_generator(pdef)

    if os.path.isdir(patterns_dir):
        for ppath in sorted(glob.glob(os.path.join(patterns_dir, "p_*.py"))):
            if not os.path.isfile(ppath):
                continue
            pmod = _load_py_module(ppath, "_dao_pat_")
            for sname, sfn in (getattr(pmod, "SILHOUETTES", None) or {}).items():
                if not callable(sfn):
                    raise TypeError(f"{os.path.basename(ppath)}: SILHOUETTES[{sname!r}] must be callable")
                out[sname] = sfn
    return out


def _load_py_module(path: str, prefix: str) -> Any:
    import export_dao

    sys.modules.setdefault("export_dao", export_dao)
    stem = os.path.splitext(os.path.basename(path))[0]
    mod_name = f"{prefix}{stem}"
    spec = importlib.util.spec_from_file_location(mod_name, path)
    if spec is None or spec.loader is None:
        raise ImportError(f"Could not load module spec from {path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _make_archetype_silhouette(archetype: str, kwargs: dict[str, Any]) -> Callable[..., dict[str, Any]]:
    import silhouette_lib

    kw = dict(kwargs)
    if "origin_offset" in kw and isinstance(kw["origin_offset"], list):
        kw["origin_offset"] = tuple(kw["origin_offset"])
    if "bridge_mode" in kw and isinstance(kw["bridge_mode"], list):
        kw["bridge_mode"] = [tuple(p) for p in kw["bridge_mode"]]

    def _gen(_spec: dict[str, Any]) -> dict[str, Any]:
        return silhouette_lib.make_layout(archetype, **kw)

    return _gen


def _decode_effect_def(ek: str, raw: dict[str, Any]) -> dict[str, Any]:
    out: dict[str, Any] = {
        "rule": raw["rule"],
        "source": raw.get("source", "The Way"),
        "hosts": list(raw["hosts"]) if "hosts" in raw else ["dao"],
        "host_dao": list(raw["host_dao"]) if isinstance(raw["host_dao"], list) else [raw["host_dao"]],
    }
    for k, v in raw.items():
        if k in ("rule", "source", "hosts", "host_dao", "records"):
            continue
        out[k] = v
    if "records" in raw:
        recs: list[dict[str, Any]] = []
        for r in raw["records"]:
            if isinstance(r, dict) and "id" not in r:
                rc = {"id": f"eff:{ek}"}
                rc.update(r)
                recs.append(rc)
            else:
                recs.append(r)
        out["records"] = recs
    elif out.get("not_run") is True:
        out["records"] = []
    return out


def _decode_eff_item(arr: Any, default_tier: str, wave_effs: dict[str, dict[str, Any]]) -> dict[str, Any]:
    if isinstance(arr, dict):
        return arr
    name_raw, ek = arr[0], arr[1]
    extra = arr[2] if len(arr) > 2 else {}
    if extra.get("raw_name"):
        name = name_raw
    else:
        name = f"{name_raw} ({ek})"
    return {
        "name": name,
        "effect": ek,
        "tier": extra.get("tier", default_tier),
        "rule": extra["rule"] if "rule" in extra else wave_effs[ek]["rule"],
        "host_dao": extra.get("host_dao", None),
    }


def _decode_cap_item(arr: Any, wave_effs: dict[str, dict[str, Any]]) -> dict[str, Any]:
    if isinstance(arr, dict):
        return arr
    facet, name_raw, ek, tier, closes = arr[0], arr[1], arr[2], arr[3], arr[4]
    extra = arr[5] if len(arr) > 5 else None
    if isinstance(extra, dict):
        raw_name = bool(extra.get("raw_name"))
        rule = extra["rule"] if "rule" in extra else wave_effs[ek]["rule"]
    elif isinstance(extra, str):
        raw_name = False
        rule = extra
    else:
        raw_name = False
        rule = wave_effs[ek]["rule"]
    name = name_raw if raw_name else f"{name_raw} ({ek})"
    return {
        "facet": facet,
        "name": name,
        "effect": ek,
        "tier": tier,
        "rule": rule,
        "closes": closes,
    }


def _extract_way_prefixes(raw_ways: list[dict[str, Any]]) -> dict[str, str]:
    """Return `{effect_key: vi_prefix}` for Way items encoded with `name == f'{prefix} ({ek})'`."""
    prefixes: dict[str, str] = {}
    for w in raw_ways:
        for f in w.get("facets", []):
            for item in [f["major"]] + list(f.get("minors", [])):
                if isinstance(item, list) and len(item) >= 2:
                    extra = item[2] if len(item) > 2 else {}
                    if not (isinstance(extra, dict) and extra.get("raw_name")):
                        prefixes[item[1]] = item[0]
        for c in w.get("capstones", []):
            if isinstance(c, list) and len(c) >= 5:
                extra = c[5] if len(c) > 5 else None
                if not (isinstance(extra, dict) and extra.get("raw_name")):
                    prefixes[c[2]] = c[1]
    return prefixes


def _decode_l10n_entry(
    raw_l10n: dict[str, Any],
    *,
    ways: list[dict[str, Any]],
    effects: dict[str, dict[str, Any]],
    vi_prefixes: dict[str, str],
) -> dict[str, dict[str, Any]]:
    out: dict[str, dict[str, Any]] = {}

    if "L10N_VI_DAO" in raw_l10n:
        out["L10N_VI_DAO"] = dict(raw_l10n["L10N_VI_DAO"])

    if raw_l10n.get("L10N_EN_DAO_FROM_WAYS") or "L10N_EN_DAO" in raw_l10n:
        en_dao: dict[str, Any] = {}
        if raw_l10n.get("L10N_EN_DAO_FROM_WAYS"):
            for w in ways:
                en_dao[w["id"]] = {
                    "name": w["name"],
                    "title": w["title"],
                    "gloss": w["gloss"],
                    "summary": w["summary"],
                }
        for wid, rec in (raw_l10n.get("L10N_EN_DAO") or {}).items():
            en_dao[wid] = rec
        out["L10N_EN_DAO"] = en_dao

    if "L10N_VI_EFFECTS" in raw_l10n:
        vi_eff: dict[str, Any] = {}
        for ek, val in raw_l10n["L10N_VI_EFFECTS"].items():
            if isinstance(val, str):
                vi_eff[ek] = {"name": vi_prefixes[ek], "summary": val}
            elif isinstance(val, list) and len(val) == 2:
                vi_eff[ek] = {"name": val[0], "summary": val[1]}
            else:
                vi_eff[ek] = val
        out["L10N_VI_EFFECTS"] = vi_eff

    if raw_l10n.get("L10N_EN_EFFECTS_FROM_EFFECTS") or "L10N_EN_EFFECTS" in raw_l10n:
        en_eff: dict[str, Any] = {}
        if raw_l10n.get("L10N_EN_EFFECTS_FROM_EFFECTS"):
            for ek, ev in effects.items():
                en_eff[ek] = {"name": ek, "summary": ev["rule"]}
        for ek, val in (raw_l10n.get("L10N_EN_EFFECTS") or {}).items():
            if isinstance(val, str):
                en_eff[ek] = {"name": ek, "summary": val}
            elif isinstance(val, list) and len(val) == 2:
                en_eff[ek] = {"name": val[0], "summary": val[1]}
            else:
                en_eff[ek] = val
        out["L10N_EN_EFFECTS"] = en_eff

    return out


def _build_wave_namespace(
    stem: str,
    raw_wave: dict[str, Any],
    raw_l10n: dict[str, Any] | None,
    *,
    patterns_dir: str = DEFAULT_PATTERNS_DIR,
) -> SimpleNamespace:
    raw_effs = raw_wave.get("EFFECTS") or {}
    effects = {ek: _decode_effect_def(ek, ev) for ek, ev in raw_effs.items()}

    raw_ways = raw_wave.get("WAYS") or []
    vi_prefixes = _extract_way_prefixes(raw_ways)
    ways: list[dict[str, Any]] = []
    for w in raw_ways:
        w2 = dict(w)
        dec_facets: list[dict[str, Any]] = []
        for f in w.get("facets", []):
            f2 = dict(f)
            f2["major"] = _decode_eff_item(f["major"], "major", effects)
            f2["minors"] = [_decode_eff_item(mn, "minor", effects) for mn in f.get("minors", [])]
            dec_facets.append(f2)
        w2["facets"] = dec_facets
        w2["capstones"] = [_decode_cap_item(c, effects) for c in w.get("capstones", [])]
        ways.append(w2)

    silhouettes: dict[str, Callable[..., dict[str, Any]]] = {}
    raw_sils = raw_wave.get("SILHOUETTES") or {}
    if raw_sils:
        pat_defs: dict[str, dict[str, Any]] | None = None
        for sname, sspec in raw_sils.items():
            if isinstance(sspec, dict) and "pattern_ref" in sspec:
                if pat_defs is None:
                    pat_defs = load_pattern_defs(patterns_dir)
                import pattern_lib

                silhouettes[sname] = pattern_lib.make_pattern_generator(pat_defs[sspec["pattern_ref"]])
            elif isinstance(sspec, dict) and "archetype" in sspec:
                silhouettes[sname] = _make_archetype_silhouette(
                    str(sspec["archetype"]),
                    dict(sspec.get("kwargs") or {}),
                )
            else:
                raise ValueError(f"{stem}: unsupported SILHOUETTES[{sname!r}] spec: {sspec!r}")

    ns_dict: dict[str, Any] = {
        "__name__": f"_dao_wave_{stem}",
        "WAYS": ways,
        "EFFECTS": effects,
        "RIVAL_PAIRS": list(raw_wave.get("RIVAL_PAIRS") or []),
        "CAPSTONE_TAGS": dict(raw_wave.get("CAPSTONE_TAGS") or {}),
        "SILHOUETTES": silhouettes,
    }
    if raw_wave.get("STAT_PRICES_EXTRA"):
        ns_dict["STAT_PRICES_EXTRA"] = dict(raw_wave["STAT_PRICES_EXTRA"])
    if raw_wave.get("TIER_EXTRA"):
        ns_dict["TIER_EXTRA"] = dict(raw_wave["TIER_EXTRA"])

    if raw_l10n:
        ns_dict.update(
            _decode_l10n_entry(raw_l10n, ways=ways, effects=effects, vi_prefixes=vi_prefixes)
        )
    return SimpleNamespace(**ns_dict)


def discover_wave_refs(waves_dir: str = DEFAULT_WAVES_DIR) -> list[str]:
    """Return sorted wave identifiers (JSON `json:<dir>:<stem>` or `.py` file paths)."""
    data_dir = _waves_data_dir_for(waves_dir)
    waves_json = os.path.join(data_dir, WAVES_JSON_NAME)
    json_stems = set(_load_json_cached(waves_json).keys())

    by_stem: dict[str, str] = {stem: f"json:{data_dir}:{stem}" for stem in json_stems}
    if os.path.isdir(waves_dir):
        for p in glob.glob(os.path.join(waves_dir, "wave*.py")):
            if os.path.isfile(p):
                stem = os.path.splitext(os.path.basename(p))[0]
                by_stem[stem] = os.path.abspath(p)
    return [by_stem[k] for k in sorted(by_stem.keys())]


def discover_l10n_refs(waves_dir: str = DEFAULT_WAVES_DIR) -> list[str]:
    """Return sorted standalone `l10n_*` module identifiers (JSON or `.py`)."""
    data_dir = _waves_data_dir_for(waves_dir)
    l10n_json = os.path.join(data_dir, L10N_WAVES_JSON_NAME)
    json_stems = {k for k in _load_json_cached(l10n_json).keys() if k.startswith("l10n_")}

    by_stem: dict[str, str] = {stem: f"json-l10n:{data_dir}:{stem}" for stem in json_stems}
    if os.path.isdir(waves_dir):
        for p in glob.glob(os.path.join(waves_dir, "l10n_*.py")):
            if os.path.isfile(p):
                stem = os.path.splitext(os.path.basename(p))[0]
                by_stem[stem] = os.path.abspath(p)
    return [by_stem[k] for k in sorted(by_stem.keys())]


def ref_label(ref: str) -> str:
    """Human-readable label for a wave/l10n ref (e.g. `wave3` or `wave3.py`)."""
    if ref.startswith(("json:", "json-l10n:")):
        return ref.rsplit(":", 1)[1]
    return os.path.basename(ref)


def ref_stem(ref: str) -> str:
    """Module stem for a wave/l10n ref (e.g. `wave3`)."""
    if ref.startswith(("json:", "json-l10n:")):
        return ref.rsplit(":", 1)[1]
    return os.path.splitext(os.path.basename(ref))[0]


def resolve_wave_ref(module_arg: str, waves_dir: str = DEFAULT_WAVES_DIR) -> str:
    """Resolve a wave module name (`wave3`), filename (`wave3.py`), or path to a loadable ref."""
    if module_arg.startswith(("json:", "json-l10n:")):
        return module_arg
    if os.path.isfile(module_arg):
        return os.path.abspath(module_arg)
    cand_py = module_arg if module_arg.endswith(".py") else f"{module_arg}.py"
    in_waves = os.path.join(waves_dir, cand_py)
    if os.path.isfile(in_waves):
        return os.path.abspath(in_waves)

    stem = os.path.splitext(os.path.basename(module_arg))[0]
    data_dir = _waves_data_dir_for(waves_dir)
    waves_data = _load_json_cached(os.path.join(data_dir, WAVES_JSON_NAME))
    if stem in waves_data:
        return f"json:{data_dir}:{stem}"

    raise FileNotFoundError(
        f"Wave module {module_arg!r} not found (checked {module_arg!r}, {in_waves!r}, and {os.path.join(data_dir, WAVES_JSON_NAME)!r})"
    )


def resolve_paired_l10n_ref(wave_ref: str, waves_dir: str = DEFAULT_WAVES_DIR) -> str | None:
    """Return paired `l10n_<stem>` ref if one exists, else `None`."""
    stem = ref_stem(wave_ref)
    if stem.startswith("l10n_"):
        return None
    l10n_stem = f"l10n_{stem}"
    if not wave_ref.startswith(("json:", "json-l10n:")):
        cand = os.path.join(os.path.dirname(wave_ref), f"{l10n_stem}.py")
        if os.path.isfile(cand):
            return os.path.abspath(cand)
    cand_default = os.path.join(waves_dir, f"{l10n_stem}.py")
    if os.path.isfile(cand_default):
        return os.path.abspath(cand_default)

    data_dir = (
        wave_ref[len("json:"):].rsplit(":", 1)[0]
        if wave_ref.startswith("json:")
        else _waves_data_dir_for(waves_dir)
    )
    l10n_data = _load_json_cached(os.path.join(data_dir, L10N_WAVES_JSON_NAME))
    if l10n_stem in l10n_data:
        return f"json-l10n:{data_dir}:{l10n_stem}"
    return None


def load_wave_ref(ref: str, *, patterns_dir: str = DEFAULT_PATTERNS_DIR) -> Any:
    """Load a wave module from either a JSON ref (`json:<dir>:<stem>`) or a `.py` file path."""
    if ref.startswith("json:"):
        data_dir, stem = ref[len("json:"):].rsplit(":", 1)
        waves_data = _load_json_cached(os.path.join(data_dir, WAVES_JSON_NAME))
        l10n_data = _load_json_cached(os.path.join(data_dir, L10N_WAVES_JSON_NAME))
        if stem not in waves_data:
            raise KeyError(f"Wave {stem!r} not found in {os.path.join(data_dir, WAVES_JSON_NAME)}")
        return _build_wave_namespace(stem, waves_data[stem], l10n_data.get(stem), patterns_dir=patterns_dir)
    return _load_py_module(ref, "_dao_wave_")


def load_l10n_ref(ref: str) -> Any:
    """Load a standalone `l10n_*` module from either a JSON ref (`json-l10n:<dir>:<stem>`) or a `.py` file."""
    if ref.startswith("json-l10n:"):
        data_dir, stem = ref[len("json-l10n:"):].rsplit(":", 1)
        l10n_data = _load_json_cached(os.path.join(data_dir, L10N_WAVES_JSON_NAME))
        waves_data = _load_json_cached(os.path.join(data_dir, WAVES_JSON_NAME))
        if stem not in l10n_data:
            raise KeyError(f"L10n module {stem!r} not found in {os.path.join(data_dir, L10N_WAVES_JSON_NAME)}")
        pair_stem = stem[len("l10n_"):] if stem.startswith("l10n_") else ""
        raw_wave = waves_data.get(pair_stem) or {}
        raw_effs = raw_wave.get("EFFECTS") or {}
        effects = {ek: _decode_effect_def(ek, ev) for ek, ev in raw_effs.items()}
        vi_prefixes = _extract_way_prefixes(raw_wave.get("WAYS") or [])
        decoded = _decode_l10n_entry(l10n_data[stem], ways=[], effects=effects, vi_prefixes=vi_prefixes)
        decoded["__name__"] = f"_dao_l10n_{stem}"
        return SimpleNamespace(**decoded)
    return _load_py_module(ref, "_dao_merge_l10n_")
