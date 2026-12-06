# Act IX Staging Pack Schema (`PACK_SCHEMA.md`)

- **Owner**: `@a9-lore-merger`
- **Target Scope**: `1,569` provenance lore entries across 3 Tier-2 L10n overlay domains:
  - `items_named`: `666` records (`assets/data/items_named.json:named[].id`)
  - `items_cong_phap`: `269` technique templates (`assets/data/items_cong_phap.json:templates[].id`; the `4` `tier.*` records in the overlay are preserved untouched and MUST NOT appear in staging packs)
  - `combat_library`: `634` arts (`assets/data/combat_library.json:arts` keys)
- **Merge Target (L10n-Only — Zero Digest / Zero `data.bin` Impact)**:
  - `merge_act9_lore.py` writes **ONLY** `assets/data/l10n/{vi,en}/{items_named,items_cong_phap,combat_library}.json`, inserting/updating `"lore"` alongside every existing `"name"` (and preserving `tier.*` records verbatim).
  - Base `assets/data/{items_named,items_cong_phap,combat_library}.json` is **NEVER** modified, guaranteeing `RatingService.cast_asset_digest()` stays bit-identical and `data_bin_l10n_bytes == 0`.

---

## 1. File Naming & Staging Path

All staging packs live in `design/world/depth/act9_provenance_lore/` and match:

```text
pack_act9_<author_slug>_<wave>.json
```

| Author Handle | `author_slug` | Domain | Waves |
|---|---|---|---|
| `@a9-gear-1` | `gear1` | `items_named` | `pilot`, `b1`, `b2` |
| `@a9-gear-2` | `gear2` | `items_named` | `pilot`, `b1`, `b2` |
| `@a9-tech` | `tech` | `items_cong_phap` | `pilot`, `b1`, `b2` |
| `@a9-arts-1` | `arts1` | `combat_library` | `pilot`, `b1`, `b2` |
| `@a9-arts-2` | `arts2` | `combat_library` | `pilot`, `b1`, `b2` |

Encoding: **UTF-8 (no BOM)**, **Unicode NFC**, **LF (`\n`)** line endings, valid JSON.

---

## 2. Pack JSON Structure

```json
{
  "schema_version": 1,
  "pack_id": "pack_act9_gear1_pilot",
  "owner": "@a9-gear-1",
  "domain": "items_named",
  "wave": "pilot",
  "entries": [
    {
      "id": "blade-edge-hiding-robe",
      "angle": "maker_quirk",
      "lore_vi": "Thợ may phường áo xám ở Bạch Lộ khâu lót gấu bằng sợi gai dầu đun nước chát để mũi kiếm lướt qua không kêu.",
      "lore_en": "A grey-cloth tailor in White Dew lined the hem with persimmon-boiled hemp thread so a glancing blade passes without a whisper."
    }
  ]
}
```

### Top-Level Fields (Exact)
| Field | Type | Required | Allowed Values |
|---|---|---|---|
| `schema_version` | `int` | Yes | `1` |
| `pack_id` | `string` | Yes | Must match filename stem (e.g. `"pack_act9_gear1_pilot"`) |
| `owner` | `string` | Yes | `"@a9-gear-1"` \| `"@a9-gear-2"` \| `"@a9-tech"` \| `"@a9-arts-1"` \| `"@a9-arts-2"` |
| `domain` | `string` | Yes | `"items_named"` \| `"items_cong_phap"` \| `"combat_library"` |
| `wave` | `string` | Yes | `"pilot"` \| `"b1"` \| `"b2"` |
| `entries` | `array<object>` | Yes | Non-empty list of entry objects |

### Entry Fields (Exact — No Unknown Keys)
| Field | Type | Required | Constraints |
|---|---|---|---|
| `id` | `string` | Yes | Must exist in live `assets/data/<domain>.json`, belong to `owner` (and `wave`) in `PROVENANCE_INDEX.json` when present, and never duplicate within or across packs |
| `angle` | `string` | Yes | One of the 7 canonical angles below |
| `lore_vi` | `string` | Yes | Plain Vietnamese provenance text (`45 <= len <= 260`) |
| `lore_en` | `string` | Yes | Plain English provenance text (`45 <= len <= 260`), must differ from `lore_vi` |

### Valid `angle` Enum (7 Angles)
1. `"maker_quirk"` — workshop habit, flawed batch, recycled material, eccentric smith/copyist
2. `"historical_scar"` — war aftermath, fallen sect salvage, chronicle wound
3. `"side_effect"` — quiet, tactile physical/mental price of use
4. `"sect_ledger"` — institutional issue, confiscation, pawning, archive entry
5. `"mortal_origin"` — rustic working-world craft/stance adapted by cultivators
6. `"lineage_dispute"` — schism, sealed stanza, feuding branches, quiet abandonment
7. `"field_test"` — veteran rule of thumb, counterfeit tell, survival trick

---

## 3. Hard Validator Rules (`check_act9_lore.py`)

Every pack MUST exit `0` under `python -I tools/design/world/check_act9_lore.py <pack.json>`:

1. **ID & Shard Ownership**:
   - Every `id` exists in live `assets/data/<domain>.json` (never a `tier.*` key in `items_cong_phap`).
   - Zero duplicate IDs within a pack or across packs.
   - When `PROVENANCE_INDEX.json` exists, every `id` matches the pack's `owner`, `domain`, and `wave`.
   - With `--all` (optionally `--wave pilot|b1|b2`), verifies 100% coverage of the requested wave or all `1,569` IDs.
2. **Length & Text Hygiene**:
   - `45 <= len(lore_vi) <= 260` and `45 <= len(lore_en) <= 260` (no leading/trailing whitespace, no embedded newlines/tabs).
   - `lore_vi != lore_en`.
   - UTF-8 NFC normalized.
   - Zero CJK/Hanzi (`U+4E00..U+9FFF`).
   - Zero positional printf specifiers (`%s`, `%d`, `%f`, `%.1f`, etc.).
   - Zero exclamation marks (`!`).
   - Zero `{tokens}` or brace placeholders (plain provenance prose only).
3. **Zero Stat-Parroting**:
   - Bans stat-sheet strings (`+10%`, `-5%`, `cooldown`, `DPS`, `HP`, `ATK`, `DEF`, `crit`, `buff`, `debuff`, raw stat keys like `evade_pct`, `khi_huyet_pct`, `linh_luc_pct`).
4. **Glossary C1–C10 & Currency Rules**:
   - Runs `tools/l10n/lint_glossary.py:check_text_rules()` (C1–C5, C7, C9, C10) plus extended VI C1 (`chợ/lò/phường/tiệm/xưởng/thợ/nghề luyện khí`, `luyện khí sư/thuật/...`; exempts `luyện khí phòng`), C2 (`Kim Đan` / `Kim Dan`), C4 (`Đan Điền`, `Dao Origin`), C5 (`secret realm`).
   - Bans bare Hán-Việt realm names in `lore_en` (`Luyện Khí`, `Trúc Cơ`, `Kết Đan`, `Kim Đan`, `Nguyên Anh`, `Hóa Thần`).
   - Bans `"silver"` as currency in `lore_en` (`taels of silver`, `silver coins/ingots/fee/pay`, `paid silver`, etc.) and `lạng bạc` / `bạc nén` / `đồng bạc` in `lore_vi`.
5. **Modernism & Cliché Bans**:
   - EN bans: `acid`, `calibrat*`, `pressure`, `checkpoint`, `pharmacy`, `whistleblower`, `credit line`, `censor-agent`, `jade slip`, `nods warmly`.
   - VI bans: `tụt áp`, `sụt áp`, `áp lực`, `công nghiệp`, `hóa chất` / `hoá chất`, `axit`, `hóa đơn` / `hoá đơn`, `về hưu`, `kiểm toán`, `tích điện`, `van ` (mechanical valve), `ngọc giản`, `khẽ gật đầu`, `cười lạnh`, `khóe môi`.
6. **Angle Distribution**:
   - Packs with `>= 5` entries MUST use at least `5` of the `7` angles.
   - Packs with `>= 10` entries MUST have no single angle exceeding `35%` of pack entries.
7. **Opener Diversity & Anti-Snowclone Jaccard**:
   - Normalized 3-word opener cap: `< 5` occurrences of any identical 3-word opener per `150` entries (checked separately on `lore_vi` and `lore_en`).
   - Cross-entry token Jaccard (excluding stopwords): `< 0.60` for any pair within a pack, and `< 0.65` for any pair across all packs (checked separately on `lore_vi` and `lore_en`).

---

## 4. Validator & Merger CLI

```bash
# Self-test validator & merger (Wave 0 gate)
python -I tools/design/world/check_act9_lore.py --self-test
python -I tools/design/world/merge_act9_lore.py --self-test

# Validate one pack, one wave, or all packs
python -I tools/design/world/check_act9_lore.py design/world/depth/act9_provenance_lore/pack_act9_gear1_pilot.json
python -I tools/design/world/check_act9_lore.py --all --wave pilot
python -I tools/design/world/check_act9_lore.py --all --json

# Dry-run & apply L10n-only merge (Wave 4 ONLY, after @coordinator authorization)
python -I tools/design/world/merge_act9_lore.py --all --dry-run
python -I tools/design/world/merge_act9_lore.py --all
```

---

## 5. `PROVENANCE_INDEX.json` Interop Contract

`check_act9_lore.py` automatically loads `design/world/depth/act9_provenance_lore/PROVENANCE_INDEX.json` when present. Supported top-level shapes include an `"entries"` list or dict keyed by ID (each record carrying `"id"`, `"domain"`, `"owner"`, and optional `"wave"`), or `"shards"` / `"domains"` maps. When present, shard ownership and wave completeness are strictly enforced.
