# The Way (Đạo) — Wave Module Contract (`tools/design/dao/waves/` & `waves_data/`)

Canonical wave data is stored as compact declarative JSON in `tools/design/dao/waves_data/` (`waves.json.gz`, `l10n_waves.json.gz`) and loaded via `tools/design/dao/wave_loader.py` (with planar patterns in `tools/design/dao/patterns/patterns.json.gz`).

Additional ad-hoc wave modules (`wave*.py`) placed in `tools/design/dao/waves/` are also auto-discovered in **sorted filename order** alongside `waves_data/` by:
- `tools/design/dao/export_dao.py` (compiles `WAYS`, `RIVAL_PAIRS`, `CAPSTONE_TAGS`, `STAT_PRICES_EXTRA`, `TIER_EXTRA`, `SILHOUETTES` into `assets/data/dao.json`)
- `tools/design/dao/merge_waves.py` (validates and deterministically merges `EFFECTS` into `assets/data/combat_effects.json`, updates `tools/l10n/lint_glossary.py`, and merges `L10N_*` dicts into `assets/data/l10n/{vi,en}/{dao,combat_effects}.json`)

Optional l10n-only overlay modules named `l10n_*.py` are also auto-discovered by `merge_waves.py`.

## Module Exports (all optional)

| Export | Type | Purpose |
|---|---|---|
| `WAYS` | `list[dict]` | Way specifications using the exact `export_dao.WAY_SPECS` format (or `silhouette_archetype` / `SILHOUETTES` below). |
| `RIVAL_PAIRS` | `list[tuple]` | Symmetric capstone rival pairs. Canonical form: `(("way_a", "Effect A"), ("way_b", "Effect B"))`. Shorthand `("way_a:Effect A", "way_b:Effect B")` or unique `("Effect A", "Effect B")` is also accepted. |
| `CAPSTONE_TAGS` | `dict` | Cross-Way semantic contradiction tags. Canonical form: `{("way_id", "Effect"): (["closes_tag"], ["requires_tag"])}`. Also accepts `"way_id:Effect"` or unique `"Effect"` keys with `(closes, requires)`, `{"closes": [...], "requires": [...]}`, or `["closes_tag"]`. |
| `STAT_PRICES_EXTRA` | `dict[str, tuple[float, float, int, str \| None]]` | Optional additive `(price_per_unit, grid, direction, implied_tag)` entries merged into `export_dao.STAT_PRICES` (cannot conflict with existing entries). |
| `TIER_EXTRA` | `dict[str, str]` | Optional additive `tag -> tier` (`universal`/`broad`/`family`/`narrow`/`pinpoint`) entries merged into `export_dao.TIER`. |
| `SILHOUETTES` | `dict[str, Callable]` | Custom planar silhouette generators keyed by unique `silhouette` name. Signature `fn(spec)` or `fn(spec, helpers)` returning either a layout dict (`origin`, `j1_r`, `j2_r`, `j2_bend`, `ring_bridge`, `facet_angles`, `facet_shapes`, optional `r1_per_facet`, `r2_per_facet`, `outer_stems`) or a full Way dict with `nodes` and `edges`. |
| `EFFECTS` | `dict[str, dict]` | New `combat_effects.json` entries (`rule`, `source: "The Way"`, `hosts: ["dao"]`, `host_dao: [...]`, `records: [...]`, etc.). Keys must NEVER collide with any of the 914 baseline keys or another wave module. |
| `L10N_VI_DAO` | `dict[str, dict]` | Vietnamese `assets/data/l10n/vi/dao.json` records: `{way_id: {"name", "title", "gloss", "summary"}}`. |
| `L10N_EN_DAO` | `dict[str, dict]` | English `assets/data/l10n/en/dao.json` records: `{way_id: {"name", "title", "gloss", "summary"}}`. |
| `L10N_VI_EFFECTS` | `dict[str, dict]` | Vietnamese `assets/data/l10n/vi/combat_effects.json` records: `{effect_key: {"name", "summary"}}`. |
| `L10N_EN_EFFECTS` | `dict[str, dict]` | English `assets/data/l10n/en/combat_effects.json` records: `{effect_key: {"name", "summary"}}`. |

## Way Spec & Requirements (`req`)

Each Way dict in `WAYS` follows `export_dao.WAY_SPECS`:
- Required metadata: `id`, `name`, `title`, `gloss`, `summary`, `category`, `accent`, `req`, `silhouette`, `road_name`, `road_spec`, `start_name`, `theme_stats`, `facets` (exactly 5), `capstones` (2–6).
- Supported `req` keys (empty `{}` = open Way; all purity thresholds must be `>= 30`):
  - `{"elements": {"kim": 30}}` — all listed base elements at purity >= threshold
  - `{"elements_any": {"moc": 30, "hoa": 30}}` — at least one listed element at purity >= threshold
  - `{"elements_at_least": {"count": 3, "purity": 30}}` — at least `count` of the 5 base elements (`kim`/`moc`/`thuy`/`hoa`/`tho`) at purity >= `purity`
  - `{"variants": {"phong": 30}}` (or `"bang"`, `"loi"`, `"hon_don"`; alias `"variant"` also accepted) — owned variant root at purity >= threshold
  - `{"min_base_elements": 3}` — legacy count check at `dao_req_purity_min`
  - `{"tech_kinds": [...]}` — matching cultivated technique kind

## Silhouettes (`tools/design/dao/silhouette_lib.py`)

Every Way must declare a globally unique `silhouette` string (`dao.md` Rule 1). Instead of hand-tuning raw coordinates, a Way spec can attach `silhouette_archetype`:

```python
from export_dao import eff, cap

WAYS = [
    {
        "id": "phong",
        "silhouette": "gale_pinwheel",
        "silhouette_archetype": {
            "archetype": "radial_swirl",
            "rotate_deg": 18.0,
            "mirror_x": False,
            "r_scale": 1.04,
            "bend_delta": 3.0,
            "shape_variant": 2,
        },
        ...
    }
]
```

Built-in planar archetypes (`silhouette_lib.list_archetypes()`):
`asymmetric_claw`, `bastion_arch`, `canopy_tree`, `cauldron_tripod`, `compass_cross`,
`counter_swirl`, `crescent_east`, `crescent_west`, `downward_cascade`, `gourd_vessel`,
`halberd_sweep`, `hourglass_split`, `lantern_halo`, `lotus_bloom`, `pagoda_tiers`,
`radial_pentagon`, `radial_swirl`, `scales_balance`, `serpent_coil`, `trident_lance`,
`twin_wings`, `upward_crown`.

## Parallel Authoring & Validation Workflow

```bash
# 1. Self-validate a single wave module (dry-run geometry + W budget + planarity + effect keys; writes nothing)
python -I tools/design/dao/export_dao.py --only-module wave3_elements

# 2. Check / apply combat_effects.json, lint_glossary.py baseline hash, and vi/en l10n merges
python -I tools/design/dao/merge_waves.py --check
python -I tools/design/dao/merge_waves.py --apply

# 3. Export & verify full assets/data/dao.json
python -I tools/design/dao/export_dao.py
python -I tools/design/dao/lint_dao.py --check --selftest
```
