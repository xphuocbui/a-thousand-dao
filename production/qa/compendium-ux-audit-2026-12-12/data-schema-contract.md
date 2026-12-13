# Compendium Data Schema Contract — Wave 1A (Data Pipeline Cleanup)

**Date:** 2026-12-12
**Scope:** `site/data/*` as produced by `python -I tools/site/build_site.py` after Wave 1A.
**Source:** `deprecation-audit.md` §2 (A1), §4, §5. User-approved cuts: all `?dev=1` QA and 5-Advisor Panel data are removed from `site/` and from `--dist`.
**Readers:** Wave 2 frontend agents (`site/**/index.html`, `site/assets/*`).

> **Merge order (blocking).** `site/characters/index.html` still reads the old `traits` and `realm` shapes, so it **fails at runtime** on this data until Wave 2 updates it (§2.6). `.github/workflows/site-pages.yml` deploys `site/**` on push, so do not push this data without the Wave 2 characters page. Every other page is unaffected: only fields with no reader were dropped, and the history page's old Codex matcher still works because `codex.data.js` is unchanged.

---

## 1. Bundle sizes, before and after

Bytes on disk, with MiB in brackets (the audit's "MB" figures are MiB). The "before" files were snapshotted from `site/data/` before any edit.

| File | Before | After | Delta |
|---|---:|---:|---:|
| `build_reviews_v2.data.js` | 9,703,417 (9.25 MiB) | **deleted** | −9,703,417 (−9.25 MiB) |
| `characters.data.js` | 17,802,092 (16.98 MiB) | 6,306,730 (6.01 MiB) | −11,495,362 (−10.96 MiB, −64.6 %) |
| `wasm_lib.json` | 3,511,196 (3.35 MiB) | 2,416,327 (2.30 MiB) | −1,094,869 (−1.04 MiB, −31.2 %) |
| `dao.data.js` | 3,871,791 (3.69 MiB) | 3,811,446 (3.63 MiB) | −60,345 |
| `codex.data.js` | 3,378,472 (3.22 MiB) | 3,368,956 (3.21 MiB) | −9,516 |
| `places.data.js` | 3,807,350 (3.63 MiB) | 3,805,032 (3.63 MiB) | −2,318 |
| `history.data.js` | 935,556 (0.89 MiB) | 934,145 (0.89 MiB) | −1,411 (34 `codex_id` strings added) |
| `planner.data.js` | 1,796,100 | 1,796,100 | 0 |
| `dao_do.data.js` | 850,653 | 850,653 | 0 |
| `map_geo.data.js` | 84,179 | 84,179 | 0 |
| `site_meta.js` | 1,061,835 | 1,061,835 | 0 (byte-identical) |
| **Total `site/data/`** | **46,802,641 (44.63 MiB)** | **24,435,403 (23.30 MiB)** | **−22,367,238 (−21.33 MiB, −47.8 %)** |

Inside `characters.data.js`, all characters' `traits` now total 145,792 bytes (was 1,099,093) and all `realm` objects total 75,983 bytes (was 449,588).

Page-load effect, with no HTML changes yet: the characters page's first load falls from 18,863,927 to 7,368,565 bytes (`site_meta.js` + `characters.data.js`). The Wave 2 lazy-load work in `deprecation-audit.md` §4 C2 comes on top of that.

---

## 2. `characters.data.js` — `window.CHARACTERS_DATA` (schema_version **3**)

### 2.1 Top level

```text
{
  schema_version: 3,                 // was 2
  generated_from: { world_data_version, world_history_version, ratings_data_version,
                    ratings_asset_digest, start_year, k_max },     // unchanged
  counts:  { ... },                  // §2.4
  lookups: { realms, elements, attributes, sects, traits, dao_ways, arts },   // §2.2, §2.3
  characters: [ ... ]                // 2,038 entries, canonical order unchanged (§2.5)
}
```

### 2.2 `lookups.traits`: the canonical trait dictionary, keyed by trait id

**The key is `lookups.traits`, not `traits_by_id`.** It was already a dictionary keyed by trait id. Keeping the old name means `site/assets/entity_tooltip.js` (its `lk.traits` trait-tooltip fallback, which accepts a dictionary or an array) needs no change, and that file belongs to the other Wave 1 agent.

151 entries. Every field from before is kept. The only addition is `tier_names` / `tier_names_vi` on the 12 tiered traits.

```text
lookups.traits[id] = {
  id:          "comely",
  name:        "Comely / Beautiful / Peerless",   // EN generic name (cap_tiers)
  name_vi:     "Thanh tú / Mỹ mạo / Khuynh thành",
  kind:        "talent",        // = the trait's bucket/category (one of the 10 below)
  meaning:     "Charm (mị lực) gift.",
  summary_en:  "...",  summary_vi: "...",
  effects:     [ { en, vi }, ... ],
  icon:        { has_file: bool, path: "icons/traits/comely.png" | "" },
  // ONLY on tiered traits (12: comely, frail_frame, homely, keen_soul, lucky, quick_minded,
  // restless_heart, slow_witted, steady_heart, sturdy_frame, thin_soul, unlucky):
  tier_names:    ["Comely", "Beautiful", "Peerless"],
  tier_names_vi: ["Thanh tú", "Mỹ mạo", "Khuynh thành"]
}
```

`kind` takes one of 10 bucket ids. This is the old bucket order, `TRAIT_BUCKET_KEYS` in the exporter: `personality`, `calling`, `fate_given`, `gained`, `upbringing`, `talent`, `path`, `lifestyle`, `health`, `coping`. Trait ids are unique across buckets, which was checked against `assets/data/traits.json`.

### 2.3 `lookups.realms`: the canonical realm table, indexed by realm index

**The key is `lookups.realms`, not `realms_by_id`.** It is an array where `lookups.realms[i].index === i`, for 5 realms. Characters carry `realm.index`, so `lookups.realms[c.realm.index]` is a direct O(1) lookup. To look up by id, build `Object.fromEntries(lookups.realms.map(r => [r.id, r]))` once. The fields are unchanged:

```text
lookups.realms[i] = {
  index: 4, id: "hoa_than",
  name: "Hóa Thần",               // VI
  name_en: "Deity Transformation",
  stage_names:    ["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Đại viên mãn"],   // VI
  stage_names_en: ["Early", "Mid", "Late", "Peak"],
  power_base: 1000000
}
```

There are no `short`, `color` or `rank` fields. Realm colours stay in CSS (`.realm-<index>`) and `SiteShell`, as before.

### 2.4 `counts`

```text
counts = { total: 2038, living_cast: 1833, dead_cast: 161, beasts: 44, rated: 1877,
           with_portrait: 2038, heroines: 22, romanceable: 1795, multi_portrait: 395,
           timed_arrivals: 16 }
```

Removed: `unauthored_procedural`, `unauthored_by_realm`, `by_content_level`, `by_build_level`, `by_mimic_rating`, `by_stature`, `by_role`, `preflight_warnings`, `panel_reviewed`, `panel_wishlist_pitches`, `panel_waves`, `by_panel_grade`.

`unauthored_by_realm` was not on the brief's list. It is derived from the removed `unauthored_procedural`, and its only reader was the unreachable `renderDepthOverview()`. `timed_arrivals` is kept; it is a world fact.

Removed lookups: `content_levels`, `build_levels`, `content_gates`, `build_gates`, `content_axes`, `build_axes`, `build_scoring`, `mimic_ratings`, `stature_badges`, `role_tags`, `dev_badges`, `panel_advisors`, `panel_grades`, `panel_summary`.

### 2.5 `characters[]`

The key order is uniform. Shapes are unchanged except where marked.

```text
{ id, kind: "cast"|"beast", alive, status: "living"|"dead"|"beast",
  tier: "A"|"B"|"C"|"beast"|"",     // KEPT: authoring prominence (filter sheet "Prominence", Q2=A)
  heroine, romanceable, romance_status,
  name, name_han, gloss, gloss_vi, sex, born, died, age, cause_of_death,
  sect: { id, name, fallen }, owner, species, loyalty, rank_title, role, role_vi,
  realm:  { id, index, stage },                                         // CHANGED, §2.5.1
  rating: { global_rank, sub_rank, power, elo, fights } | null,         // `sig` removed
  portrait: { has_file, path }, portraits: [ { path, phase, label_en, label_vi } ],
  location: { home_id, home_name, region_name, birthplace_id, birthplace_name },  // `region_id` removed
  master, beasts,
  traits: [ "id" | { id, tier } , ... ],                                // CHANGED, §2.5.2
  build, narrative, ties, events }
```

Removed per character: `build_audit`, `content_audit`, `panel_review`, `content_level`, `build_level`, `rating.sig`, `location.region_id`.

#### 2.5.1 `c.realm = { id, index, stage }`

| Field | Type | Meaning |
|---|---|---|
| `id` | string | realm id, e.g. `"hoa_than"` (= `lookups.realms[index].id`) |
| `index` | int 0–4 | index into `lookups.realms`; also the CSS class `realm-<index>` |
| `stage` | int 0–3 \| `null` | stage index into `stage_names[_en]`. **`null` means a deceased cultivator's peak realm**. It occurs on exactly the 161 `status === "dead"` characters, never on any other. |

`is_peak`, `name`, `name_en`, `stage_name`, `stage_name_en`, `label` and `label_en` are gone. Derive them as follows. These are the exact old strings: all 2,038 rebuilt objects equal the old ones byte for byte.

```js
const R = DATA.lookups.realms[c.realm.index];
const isPeak = c.realm.stage === null;
// VI label (old `label`)
const labelVi = isPeak ? `${R.name} (Đỉnh phong)` : `${R.name} ${R.stage_names[c.realm.stage]}`;
// EN label (old `label_en`) — note the middle dot " · "
const labelEn = isPeak ? `${R.name_en} (Peak)` : `${R.name_en} · ${R.stage_names_en[c.realm.stage]}`;
// Short realm name (old realmShortName): VI → R.name, EN → R.name_en
// Stage name (old stage_name / stage_name_en): R.stage_names[stage] / R.stage_names_en[stage] ("" when peak)
```

`site/assets/entity_tooltip.js` already reads only `ch.realm.id`, `.index` and `.stage` (in its CHARACTERS_DATA indexer and the `char` renderer's `realmBadgeHtml(...)` call), so it needs no change.

#### 2.5.2 `c.traits`: a flat list of trait refs

- **Ref shape:** a bare string `"patient"` when the character's trait has no tier. `{ "id": "keen_soul", "tier": 3 }` when it has one: 690 of the 11,110 refs, on 12 traits. A trait's tier varies between characters for 7 of them, for example `keen_soul` and `lucky`. This is the same `"id" | {id, tier}` convention the planner uses (`planner/index.html:1928`, `:2165`).
- **Bucket:** `DATA.lookups.traits[id].kind`. The list runs in the old bucket order (personality → calling → fate_given → gained → upbringing → talent → path → lifestyle → health → coping) and keeps the old order within each bucket. There are no duplicates.
- **Display name:** this is the old per-character `name` / `name_vi`:

```js
function traitRef(ref) {                       // → { id, tier, meta, name, name_vi }
  const id = typeof ref === "string" ? ref : ref.id;
  const tier = typeof ref === "string" ? null : ref.tier;
  const meta = DATA.lookups.traits[id];
  let name = meta.name, name_vi = meta.name_vi;
  if (tier != null && meta.tier_names) {
    const i = Math.max(0, Math.min(meta.tier_names.length - 1, tier - 1));
    name = meta.tier_names[i]; name_vi = meta.tier_names_vi[i];
  }
  return { id, tier, cat: meta.kind, meta, name, name_vi };
}
// Old c.traits[cat] buckets, if a renderer still wants them:
const byCat = {}; for (const r of c.traits.map(traitRef)) (byCat[r.cat] ||= []).push(r);
```

The "T3" tier pill keeps using `tier`, which is non-null only on tiered refs. All 2,038 characters rebuilt with this function equal their old `traits` buckets exactly.

### 2.6 `site/characters/index.html`: where it reads the old shapes, for Wave 2

These are line numbers in the current file, before Wave 2.

| Old read | Lines | Replace with |
|---|---|---|
| `c.traits[cat]` / `Object.keys(c.traits)` / `tr.name`, `tr.name_vi`, `tr.tier` | 3288–3310 (`collectCharTraits`, `hasTraitId`), 3428–3432 (search haystack), 3780–3790 (trait filter counts), 6115–6135 (`renderDossierTraits`), 3246–3259 (`traitDisplayName` / `traitAltName` / tier label) | `c.traits.map(traitRef)` (§2.5.2) |
| `realmObj.label`, `.label_en`, `.name`, `.name_en` | 2752–2759 (`realmLabel`, `realmShortName`), 3364 (search haystack); callers at 4694, 4753, 4896, 5067, 5197 | derive from `lookups.realms[c.realm.index]` (§2.5.1) |
| `c.realm.index`, `.id`, `.stage` | 3610, 4381, 4456, 4468–4469, badge classes | unchanged; these still work |
| `DATA.lookups.{content_levels, build_levels, content_axes, build_axes, content_gates, build_gates, mimic_ratings, stature_badges, role_tags, dev_badges, panel_advisors, panel_grades, panel_summary}`, `DATA.counts.{by_*, panel_*, preflight_warnings, unauthored_*}`, `c.build_audit`, `c.content_audit`, `c.panel_review`, `c.content_level`, `c.build_level` | the `IS_DEV_MODE` / dead code listed in `deprecation-audit.md` §2 A1 | delete with the dev UI |
| `ensureBuildReviewsV2()` → `../data/build_reviews_v2.data.js` | 2528–2542 | delete. The file no longer exists, so `?dev=1` would 404. |
| `#btnCopyJson` | 5209, 5246–5248 | delete (A1) |

---

## 3. `history.data.js` — `window.HISTORY_DATA`

### 3.1 `legendary_items[key].codex_id` (new)

```text
legendary_items["bac_than_an"] = { key, name, name_han, gloss_en, gloss_vi, kind, element, made_by,
                                   made_year, status, story_en, story_vi,
                                   codex_id: "..." }   // NEW: Codex Named Item id, or "" when none
```

- All 34 relics carry a string `codex_id`. **23 resolve** to a Codex Named Item. **11 are `""`** and have no Codex entry: `tuyen_co_nghi`, `tram_sa_kich`, `phu_tang_chi`, `huyet_mac_but`, `xuan_loi_co`, `tan_hong`, `vien_anh_cham`, `doc_dieu_can`, `phi_tuyet`, `kinh_nha`, `van_mon_khanh`. Render those without a Codex link, as the page does today.
- `export_history.py` resolves the id from source data (`items_named.json` + l10n), using the same rules and order as the old JS matcher at `site/history/index.html:1964-1998`. There is no build-order dependency on `codex.data.js`. **Parity check:** the old JS matcher was run in Node on the pre-change `codex.data.js` and `history.data.js` and compared with the new field. All 34 match, with 0 mismatches.
- **Wave 2:** replace `LEGENDARY_TO_CODEX_ID` / `resolveCodexItemId(hk)` with `D.legendary_items[hk].codex_id`, then drop `<script src="../data/codex.data.js">` (~3.2 MiB) from `history/index.html`. Codex deep links are `codex/index.html#tab=items&id=<codex_id>`, unchanged.

### 3.2 Removed (no reader in `site/`)

`sects[].leader_id`, `sects[].treasury`, `events[].famous`. `sects[].top_leaders` still carries the leader, and the event title still names the famous site.

---

## 4. Other bundles: fields removed (no reader in `site/` or `tools/site/`, re-grepped)

| Bundle | Removed |
|---|---|
| `dao.data.js` | `ways[].themeStats`, `ways[].reqElements`, top-level `baseline` |
| `codex.data.js` | `tabs.arts[].has_ward`, `.has_empower`, `.has_stance`, `.soul_part`; `tabs.traits.list[].opens`, `.likes`, `.dislikes`, `.direction` |
| `places.data.js` | `regions[].centre_tile`, `.landmass`, `.special_count`, `.seat_count`; `great_projects[].stage_costs`, `.maintenance`, `.host_region_id` (`host_region_name` kept) |

A deep diff of each bundle before and after shows only these keys removed. Nothing else was added or changed, apart from the history `codex_id`s.

## 5. `wasm_lib.json` (planner, lazy-loaded): prose stripped by path, fight output identical

`export_planner.py` (`_strip_wasm_nonruntime`) strips these top-level keys:
- **`library.combat_effects.effects.*`:** `rule`, `source`, `host_dao`, `hosts`, `host`, `approx`, `engine_choice`
- **`library.combat_library.arts.*`:** `rule`, `source`

**Kept, which differs from the audit:** `combat_effects.effects.*.not_run` and `.lines` are parsed by `native/fight_core/src/build_compiler.hpp:3149` and `:3161`. Stripping them would change combat. Nested runtime `filter.source` / `records[].filter.source`, ward `not_run`, and `items.*.reserve_arts[].rule` are left untouched.

The keys are stripped only at the top level of each art or effect. Every C++ read of `"source"` was classified: art-effect key allow-list (`build_compiler.hpp:353`), filter keys (`pack_common.hpp:656`, `:1156`), runtime context (`pack_common.hpp:987`), and the Godot probe binding (`fight_probe.cpp:130`). None of them reads a top-level art or effect `source`.

**Parity check:** all 1,833 cast presets × 2 target profiles (`typical`, `top_end`) = 3,666 `WasmBenchmark.runBenchmark` runs (8 fights each, with Formula E rating), once on the old lib and once on the new. All results are identical apart from the `*_ms` timing fields. `node native/fight_core/wasm/verify_wasm.cjs` passes; note that it loads the library from `assets/data`, not from `wasm_lib.json`.

## 6. `build_site.py`, `verify_site.py` and the exporters

- `export_characters.py` no longer computes or imports the authoring metrics (`assign_content_levels` / `assign_build_levels`) and no longer writes `build_reviews_v2.data.js`. **The cross-check of `world_history.json` `content_level` / `build_level` against the computed metrics therefore no longer runs during site export, and no CI job runs `assign_content_levels.py` / `assign_build_levels.py`. That check now has no automated gate.** Run those tools by hand after authoring changes if the levels still matter. `export_characters.py --selftest` now runs in about 1.2 s.
- `build_site.py` resolves featured-card and search-index realm names through `lookups.realms`. `site_meta.js` stays byte-identical. `package_dist()` also excludes `build_reviews_v2.{data.js,json}` explicitly, in case a stale local copy turns up. The `sections[].status: "live" | "coming"` readiness flag is kept because `shell.js` still reads it. All 7 sections are live and `verify_site.py` enforces that.
- `verify_site.py`:
  - `CHARACTERS_DATA_MAX_BYTES = 8_000_000`; `BUILD_REVIEWS_V2_MAX_BYTES` is removed.
  - `ALLOWED_HASH_PARAMS["characters/index.html"]` drops `cl`, `bl`, `mimic`, `stature`, `panel`.
  - The 0–10 depth, v3.1 scoring and 5-Advisor panel checks are replaced by one **normalized data contract** check. It covers: schema v3; no dev keys, lookups or counts; no dev-only bundle files; the shapes of trait and realm refs and that they resolve; `peak ⇔ dead`; and history `codex_id` being a string that resolves to a Codex Named Item.
  - The char → trait cross-link audit reads the flat refs.
  - A new check, **search data reachable**, passes when each page has either a static `site_meta.js` `<script>` tag or `shell.js` has a real loader: a `.src = …site_meta.js` assignment, not a comment or message. HEAD's `shell.js` would not count as a loader. The current `shell.js` (`SiteShell.ensureSiteMeta()`) does.
  - The EntityTooltip VM check now also loads `characters.data.js` and renders three characters from it: the top-ranked living character, a deceased one (`realm.stage === null`) and a spirit beast. A separate probe loaded **only** `characters.data.js`, with no Codex. Traits (`keen_soul` and `comely`, which are tiered, and `patient`) and the same three characters resolved and rendered in EN and VI with no `undefined`, `NaN` or `[object Object]`. That run exercised the `lk.traits` fallback in `entity_tooltip.js`.
- **Result:** `python -I tools/site/verify_site.py` gives **33/33 PASS** on the final files. It was 34/34 before: three dev-QA checks were removed and two contract checks added. The verifier's HTML checks are generic: `node --check` on inline scripts, relative `src`/`href` existence, no CDNs, hash-param allow-lists for search-index URLs, and the search-data path above. None of them pins the old characters/history markup, so Wave 2's planned edits should not trip them. Nothing in `verify_site.py` executes `characters/index.html` at runtime, so the runtime break in §2.6 is **not** caught by the verifier. Wave 2 must verify that page in a browser.
- `docs/data-schemas.md` describes the legacy `docs/characters/characters.data.js` viewer, which `tools/design/world/export_characters_viewer.py` generates. It does not cover `site/data/`, so this change does not make it stale.
