# ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract

## Status
Accepted (2026-11-29, user ruling A2; TD-ADR & godot-specialist validated 2026-11-29)

## Date
2026-11-29

## Last Verified
2026-11-29

## Decision Makers
Lead Architect (drafted for user review to close `docs/architecture/architecture-review-2026-11-22.md` Blocking Issue #2 and `docs/architecture/architecture.md` Required ADR #4), grounded in ratified GDD contracts (`character-stats.md`, `modifiers.md`, `canh-gioi.md`, `deterministic-sim-core.md`, `progression-edges.md`, `time-and-turn.md`).

## Summary
About 20 gameplay and presentation systems depend on character stats, modifier stacking, and realm-ladder boundaries, yet no ADR formally governs the Core aggregation boundary, explainable `Breakdown` contract, rebuild lifecycle, or realm data ownership. This ADR establishes `StatSheet` as the single unidirectional Core modifier-provider hub, mandates presentation-agnostic `Breakdown` explainability with structured `to_dict().steps` metadata, requires ephemeral per-use `StatSheet` rebuilds with zero cross-thread sharing, and pins `assets/data/cultivation_realms.json` (via `GameData` and `Ladder`) as the sole authoritative realm ladder contract (`TR-stats-001`, `TR-modifiers-001`, `TR-realms-001`).

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.7 (4.7.1 installed) |
| **Domain** | Core (pure `RefCounted` GDScript rules kernel, stat aggregation, explainable arithmetic) |
| **Layer** | Core (`docs/architecture/architecture.md` System Layer Map: `#7` Character Stats, `#40` Modifiers, `#8` Realms sit in Core; `#2` `Breakdown` sits in Foundation) |
| **Knowledge Risk** | LOW for plain `RefCounted` GDScript, `Dictionary`, `Array`, `PackedStringArray`, `Callable`, scalar math, and `Array.duplicate(true)` nested-copy semantics in `Breakdown.to_dict()` (empirically verified on Godot 4.7.1 via `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md` Probe #1, matching `ADR-0006:39`); MEDIUM only for GDScript 4.7's typed-return override rule if any future provider uses inheritance |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`, `docs/engine-reference/godot/breaking-changes.md`, `docs/engine-reference/godot/deprecated-apis.md`, `docs/engine-reference/godot/current-best-practices.md`, `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md` (Probe #1) |
| **Post-Cutoff APIs Used** | None (uses standard Godot 4 `RefCounted`, `Dictionary`, `Array`, `PackedStringArray`, `Callable`, `clampf`/`clampi`/`floorf`/`roundf`/`log`; no `@abstract`, no variadic args, no `Resource.duplicate_deep()`, no typed `Dictionary[K, V]`) |
| **Verification Required** | (1) **RESOLVED / VERIFIED 2026-11-29 on Godot 4.7.1 (`production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md`, Probe #1, matching `ADR-0006:39`):** `Array.duplicate(true)` / `Dictionary.duplicate(true)` cleanly deep-copy nested JSON structures without mutating the source (equivalent to `duplicate_deep(Resource.DEEP_DUPLICATE_NONE)`), retiring the prior `NOT SOURCEABLE` risk; retain a regression test in `tests/unit/math/breakdown_test.gd`. (2) Integer-grid quantization (`StatSheet._quantize` / `_sum`) verified across all 85 keys and 51 `precision_overrides` in `assets/data/character_stat_labels.json`. (3) Fresh `StatSheet` rebuild at `_pass_season` Step 17 and worker-isolated `FighterCompiler.character_build_file()` verified headless on 4.7.1. |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | `ADR-0001` (The Combat Engine in Godot — Accepted: combat consumes compiled immutable `FighterProfile`s built from `StatSheet` + `Effects`), `ADR-0012` (`docs/architecture/adr-0012-data-driven-config-and-registry.md`, Data Loading & `GameData` Configuration Ownership — Accepted: owns `assets/data/*.json` loading, schema validation, and typed accessors). Coordinates with `ADR-0004` (Đạo Đồ from the Drawn Map — Accepted: `KIND_TREE`, scoped lines, and static tree Effect lines). |
| **Enables** | `ADR-0005` (Tooltip Layer — Proposed: renders structured `Breakdown.to_dict().steps` metadata), `ADR-0006` (GameSession Facade and Frontend Rule — Proposed: exposes read-only ephemeral `GameSession.sheet()`), `ADR-0014` (`docs/architecture/adr-0014-world-scale-and-simulation-budget.md`, World Scale & Simulation Budget — Accepted: `WorldTicker` reads realm data via `GameData`/`Ladder` and lightweight NPC perk helpers without per-NPC `StatSheet` construction). |
| **Blocks** | Closing 2026-11-22 Architecture Review Blocking Issue #2 (`TR-stats-001`, `TR-modifiers-001`, `TR-realms-001`); Progression Edges Phase B1 (`StatSheet.build()` unification & itemized `KIND_PERK` Breakdown); Sim Core OQ-2 structured `Breakdown` UI migration; Time & Turn Step 17 P0 old-age `StatSheet` rebuild fix. |
| **Ordering Note** | Fulfills Required ADR #4 (`docs/architecture/architecture.md`). Accepted alongside `ADR-0012` and before Production epics that extend modifier providers or migrate UI tooltips to structured `Breakdown` steps. |

## Context

### Problem Statement
`docs/architecture/architecture-review-2026-11-22.md` issued a `FAIL` verdict with Blocking Issue #2: `TR-stats-001`, `TR-modifiers-001`, and `TR-realms-001` have no governing ADR. Inspecting the live codebase (`src/`) and ratified GDDs reveals four architectural risks that must be locked down before further Feature and UI work builds on top of Core:

1. **High fan-in stability risk (`TR-stats-001`, `TR-modifiers-001`):** `StatSheet` (`src/gameplay/character/stat_sheet.gd`) is the single stability hub of Core, with ~20 upstream providers and downstream consumers. Today `StatSheet.build()` omits the protagonist gate bonus (`ProgressionEdges.add_protagonist_mods` is appended separately inside `GameSession.sheet()` at `src/gameplay/session/game_session.gd:449-453`), causing direct `StatSheet.build()` callers to disagree with `GameSession.sheet()`, while `Talismans.apply_for_check()` (`src/gameplay/crafting/talismans.gd:114-127`) retains an orphaned `"breakthrough"` path that injects `pha_canh` into `other_breakthrough()` instead of the dedicated `talisman_used` breakthrough channel.
2. **Incomplete Pillar 2 explainability (`Breakdown` & UI drift):** `Breakdown` (`src/core/math/breakdown.gd`) currently bakes English strings (`"(+12.0%)"`, `"clamp [0..inf]"`) into `steps`, uses relative `is_equal_approx` in `clamp_to()` (which silently elides real clamps at magnitudes `>= 10^5`), has 0 callers for `to_dict()`, and is bypassed by live Game UI calls to private `Breakdown._fmt` (`src/ui/greybox/map_screen.gd:3535`, `src/ui/windows/game_window.gd:401`) and string-scraping of `Breakdown.lines()` (`src/ui/windows/character_window.gd:2546`, `parse_breakdown_line` on current HEAD). Meanwhile `CultivationRules.breakthrough_chance()` (`src/gameplay/cultivation/cultivation_rules.gd:222-224`) collapses all `KIND_PERK` modifiers into one opaque `"Thiên mệnh"` row.
3. **Stale sheet lifecycle & concurrency hazards:** In `GameSession._pass_season()`, `sh` is built once at season start (`game_session.gd:662`) and reused at Step 17's old-age death check (`game_session.gd:741`) without rebuilding after technique mastery ticks, Cap `#8` stage-ups, `interaction_buffs` expiry, `tie_rows` updates, or quest boons (`time-and-turn.md` P0 bug). Separately, `ADR-0003` (worker processes for rating batches) and `ADR-0006` (worker thread for session jobs) require an explicit rule prohibiting shared or cached `StatSheet` instances across threads or processes.
4. **Unformalized realm ladder contract (`TR-realms-001`):** `assets/data/cultivation_realms.json` and `Ladder` (`src/gameplay/cultivation/ladder.gd`) already implement the 5-realm, 110-level ladder, but no ADR binds consumers to read realm counts, level bands, lifespans, stage multipliers, and breakthrough thresholds exclusively from `GameData` / `Ladder` without hardcoding realm indices or bounds.

### Constraints
- **Headless, pure `RefCounted` Core:** No `Node`, `SceneTree`, autoload singleton, or global mutable state in `src/core/` or `src/gameplay/` (`AGENTS.md`, `architecture.md` Principle 1, `TR-combat-001`).
- **Deterministic exact arithmetic:** All modifier sums must be reproducible across runs and platforms without floating-point accumulation drift (`TR-sim-001`, `character-stats.md` Formulas I).
- **Data-driven balance:** All stat keys, precision grids, bonus curves, realm bands, lifespans, and breakthrough thresholds live in `assets/data/*.json` via `GameData` (`ADR-0012`).
- **Pillar 2 (Every Number Is Bounded and Visible):** Zero silent hidden multipliers or unrecorded clamps in any player-observable calculation.
- **World-scale performance budget:** 5,000+ simulated cultivators in `WorldTicker.tick()` within `<= 150 ms` mean / `<= 250 ms` p99 (`TR-world-001`, `TR-world-002`, `ADR-0014`).

### Requirements
- **TR-stats-001:** Character Stats' provider interface (`StatSheet`) is the single Core stability point (~20 dependents) with unidirectional dependencies and no cross-system record scraping.
- **TR-modifiers-001:** Every stat total comes from one uniform modifier-provider interface that returns or feeds an explainable `Breakdown`, keeping plain `Modifier` records distinct from unpriced `Effect` records.
- **TR-realms-001:** The realm ladder (`assets/data/cultivation_realms.json` via `GameData` and `Ladder`) is a single authoritative data contract owned by Realms; no consumer hardcodes realm counts, level bands, or realm-index bounds.
- **Concurrency & Turn Correctness:** `StatSheet` is ephemeral, read-only toward world state, rebuilt fresh whenever inputs change (including Step 17 old-age checks), and never shared across threads or worker processes.

## Decision

### 1. Single Provider Interface & Unidirectional Core Boundary (`TR-stats-001`, `TR-modifiers-001`)

`StatSheet` (`src/gameplay/character/stat_sheet.gd`, `class_name StatSheet extends RefCounted`) is the **sole** Core stat-aggregation hub. Every system that contributes character stats feeds `StatSheet.build(c: Character, gd: GameData, db: WorldDB, tree: DaoDoTree)` through one uniform modifier-entry contract (`add_mod(source, stat, value, kind, scope)`). No system may compute another system's stat total by reading its records directly.

**Uniform Modifier Record vs. Effect Separation (`design/gdd/modifiers.md` Rules 1–12):**
- **Modifiers are plain numbers:** Each entry carries `{source: String, stat: String, value: float, kind: String, scope: Array}`. Operations follow `modifiers.md` Rules 4–6a:
  - `flat` (`+X` in the key's native unit, including talents, integer slots, and flat rates),
  - `increased` (`_pct` keys summed additively and applied once via `mult(stat) = maxf(0.0, 1.0 + total(stat) / 100.0)`),
  - `more` (damage/defence layer points `damage_more` / `ward_more` / `body_more` into `L2`/`L4`, `W2`/`W4`, `B2`/`B4`; `L5`/`W5`/`B5` exist only in Effect payloads),
  - `dampened` (`D` keys such as `alchemy_success`, `refining_success`, `talisman_success`, `taming_chance`: failure chance or rate divided by `1 + max(0, total) / 100`, floored at `0`),
  - plus the two ratified plain-modifier exceptions (`convert_pct` with `from`/`to` damage types, and the `#44` B3 sustain-on-event keys `linh_luc_on_hit_pct`, `linh_luc_on_crit_pct`, `linh_luc_on_kill_pct`, `leech_linh_luc_pct`, `leech_health_pct`).
- **Effects stay separate and unpriced (`TR-effects-001`, `ADR-0001`):** Conditional rules, triggers, scaling counters, keystones, and combat enablers are `Effect` records in validated JSON (`combat_effects.json`, technique/item/Way records) interpreted by the Combat `EffectRunner`. `StatSheet` never evaluates combat triggers or conditions; only static/plain Effect `"lines"` and post-pass `"sheet_from"` conversions enter `StatSheet` (`ADR-0004` Decision 3).
- **Single-Entry Integer-Grid Quantization:** Every modifier is quantized **once on entry** in `add_mod()` to its key's precision grid from `GameData.stat_precision(stat)` (`assets/data/character_stat_labels.json` `precision_by_unit` + `precision_overrides`): `floorf(value * units + 1e-6) / units`. `_sum()` accumulates in integer grid units (`int(roundf(float(m.value) * units))`) and divides back by `units` so modifier totals are exact and order-independent.
- **Scoped vs. Unscoped & Local Exclusions:**
  - Any modifier with non-empty `scope` (`<= 2` tags from the shared Combat tag vocabulary) is stored apart in `_scoped` (queried via `scoped_lines()` / `scoped(stat)`) and never pollutes character-wide `total(stat)` (`ADR-0004` Decision 4).
  - `ARTIFACT_LOCAL_STATS` (`["artifact_attack_pct", "artifact_defense_pct", "element_affinity_pct", "artifact_slots"]`) and `fight_only` keys (marked in `character_stat_labels.json`) are excluded from character-wide worn-item sheet totals; artifact-local stats are applied by `CombatPower` / `EquipSlots`, and fight-only / scoped item affixes enter combat via `FighterCompiler.character_build_file()`.
- **Kind Partitioning & Curves (`character-stats.md` Rule 14, Formulas I):**
  - Modifier kinds are explicit constants on `StatSheet`: `KIND_TREE` (`"tree"`), `KIND_PERK` (`"perk"`), `KIND_ITEM` (`"item"`), `KIND_TIE` (`"tie"`), `KIND_INTERACTION` (`"interaction"`), `KIND_TRIBULATION` (`"tribulation"`), `KIND_QUEST_BOON` (`"quest_boon"`).
  - `breakthrough_chance` partitions into `tree_breakthrough()` (curved via `k * log(1.0 + raw / k)` with `tree_breakthrough_k`), `other_breakthrough()` (subject to Realms' `q_extras_ceiling_pp`), and `perk_breakthrough()` (`KIND_PERK`, outside `q_extras_ceiling_pp`).
  - Character-wide curved stats (`herb_growth_pct` via `bonus_curves`, `lifespan_years` via `CultivationRules.lifespan_bonus_curved`) bend only the positive sum `Σ⁺` and add negative modifiers `Σ⁻` *after* the curve (`curve(Σ⁺) + Σ⁻`).

**Deterministic Acyclic Build Order in `StatSheet.build(c, gd, db, tree)`:**
Because three downstream providers read intermediate sheet values (`CongPhap` reads effective `can_cot`/`ngo_tinh`; `Formations` reads `formation_power_pct`; `CombatPower.controlled` reads effective `than_thuc`; `_add_tree_effect_from` reads finalized totals), `StatSheet.build()` enforces a strict acyclic phase order:

| Phase | Provider System(s) | Live Entrypoint / Target Contract | Kind / Notes |
|---|---|---|---|
| **1. Innate Root & Tree** | Spiritual Roots (`#6`), Đạo Đồ (`#10`) | `c.linh_can.generating_pairs(gd)`, `c.linh_can.variant_lines(gd, id)`; `tree.collect_mods(c, gd)`, `_add_tree_effect_lines(c, tree)` | Plain / `KIND_TREE` (preserves `scope`) |
| **2. Progression Edges** | Progression Edges (`#11`) | `ProgressionEdges.add_perk_mods(c, gd, sheet)` + **[Target Phase B1]** `ProgressionEdges.add_protagonist_mods(c, gd, sheet)` when `c.has_edge` (guarded `c.realm_index >= 0`) | `KIND_PERK`; eliminates `StatSheet.build()` vs `GameSession.sheet()` split |
| **3. Abode & Formations** | Formations (`#17`), Cave Abode (`#47`) | `Formations.add_mods(c, gd, sheet, db)` (applies `CaveAbode.eff_level(...)` & reads `formation_power_pct`) | Plain; home arrays require location or Cap `#14` |
| **4. Traits & Tribulation** | NPC Traits (`#42`), Heavenly Tribulation (`#22`) | `_add_trait_mods(c)` (`NpcTraits.stat_rows`), `_add_tribulation_mods(c)` (`c.tribulation_buffs`) | Plain (preserves `scope`) / `KIND_TRIBULATION` |
| **5. Techniques** | Cultivation Techniques (`#9`) | `CongPhap.bonus_lines(c, gd, sheet.effective("can_cot", c), sheet.effective("ngo_tinh", c))` | Runs **after** all talent-raising sources above |
| **6. Capabilities, Ties, Quests, Interactions, Sects** | Capabilities (`#10`/`#7`), NPC Relationships (`#46`), Quests (`#31`), NPC Interaction (`#30`), Sects/Halls (`#26`/`#48`) | `_add_capability_mods(c)` (Caps `#2`, `#4`, `#25`, `#17`), `_add_tie_mods(c)`, `_add_quest_boon_mods(c)`, `_add_interaction_buff_mods(c)`, `_add_hall_mods(c, db)` (`ProvinceBuildings.kind`) | Plain / `KIND_TIE` / `KIND_QUEST_BOON` / `KIND_INTERACTION` |
| **7. Worn Artifacts & Sets** | Item DB (`#13`), Artifact Refining (`#16`) | `CombatPower.controlled(c, gd, db, sheet).used` → `_add_set_lines(gd, db, used, labels)` + `ItemStats.lines(art)` | `KIND_ITEM`; runs **after** all `than_thuc` sources; **invariant:** no item affix modifies `than_thuc` or `than_thuc_pct` |
| **8. Post-Pass Derived & Future Providers** | Đạo Đồ `sheet_from`, The Way (`#39`), Spirit Beasts/Insects (`#19`), Talismans (`#18`) | `_add_tree_effect_from(c, tree)` (`combat_effects.json` `"sheet_from"`); future `#39` Dao lines & `#19` companion/slot providers join via `add_mod()`; ephemeral combat/evade talismans apply via `Talismans.apply_for_check()` on a throwaway check sheet (retiring `"breakthrough"` per `PE-B06`) | `KIND_TREE` / plain (Way `breakthrough_chance` outside `KIND_TREE` curve) |

---

### 2. Explainable-Number `Breakdown` Invariant (Pillar 2 & OQ-2 Option A)

Every derived character or cultivation number shown to the player or used in core rules (`CharacterRules.than_thuc`, `khi_huyet_max`, `linh_luc`, `herb_growth`, `field_plots`, `dan_doc_decay`, `mission_income`; `CultivationRules.rate_per_season`, `lifespan`, `breakthrough_chance`, `backlash_chance`; `StatSheet.explain_thien_phu`; `ProgressionEdges.npc_edge_score`, `npc_step_chance`) **must** be computed through `Breakdown` (`src/core/math/breakdown.gd`), recording every contributing term and clamp with zero silent multipliers.

- **Itemized `KIND_PERK` Breakdown (`progression-edges.md` Rule 8, F2):** `CultivationRules.breakthrough_chance()` must emit one `Breakdown` line per `KIND_PERK` source in `sheet.sources("breakthrough_chance")` (e.g., `"Thiên mệnh: Đạo Cốt Thiên Sinh"` and `"Thiên mệnh: nhân vật chính"`) instead of collapsing them into a single `"Thiên mệnh"` sum.
- **Structured `Breakdown.to_dict().steps` Target Contract (`deterministic-sim-core.md` OQ-2 Option A, Ratified 2026-11-29):**
  - Base step shape remains `{"label": String, "op": String, "value": float, "after": float}` with **unpolluted** `label` (no pre-baked `"(+12.0%)"` or `"[0..inf]"` suffixes).
  - `add_pct(step_label, pct)` keeps `"op": "x"` (`value = 1.0 + pct / 100.0`) and attaches `"pct": float` (raw percentage points). Zero elision (`is_zero_approx(pct)`) stays in place.
  - `clamp_to(lo, hi, step_label = "clamp")` hoists a pre-`clampf` guard: if `is_nan(total)` or `not (lo < INF and hi > -INF and lo <= hi)`, return immediately with `total` unchanged and `0` steps appended (rejecting `NAN`, inverted bounds, and `[+INF, +INF]`/`[-INF, -INF]` while preserving valid one-sided `±INF` clamps). When valid, record `"op": "clamp"` iff `absf(before - total) > 1e-6` (fixed absolute epsilon, closing the `>= 10^5` relative-epsilon silent-elision defect), with `"lo": float`, `"hi": float`, `"bound_kind": "floor" | "ceil" | "range"`, and `"clamped_side": "floor" | "ceil"`. When `step.label != "clamp"`, custom `step_label` takes precedence over localized default `"Minimum"`/`"Maximum"` in UI.
- **Presentation-Agnostic Boundary:**
  - `Breakdown.lines()` and public `Breakdown.fmt(v)` (promoted from `_fmt()` with fixed `1e-6` epsilon, symmetric zero normalization so `fmt(-0.001) == "0.00"` and `fmt(-1e-6) == "0"`, explicit `op == "+"` sign handling, and `%+.2f%%` fallback for `0.005 <= absf(pct) < 0.05`) are **strictly** for plain-text consumers (Debug Terminal `explain <stat>`, headless logs, tests).
  - Game UI readouts and `ADR-0005` tooltips **must** consume structured `to_dict().steps` (delivered through `GameQuery` with per-turn/hover caching) and format all numbers through `LocaleFormat` (`design/gdd/localization.md` Rule 11). Game UI must never call `Breakdown._fmt()` or `Breakdown.fmt()`.
  - `Breakdown` owns only structural metadata (`"clamp"`, `bound_kind`, `clamped_side`, raw `pct`/`lo`/`hi`); localizing caller-supplied step labels belongs to the owning gameplay/UI/localization systems (`#7`, `#8`, `#34`, `#37`).
  - Post-baseline optional helper `Breakdown.dampened(step_label, d_pct)` is reserved for `D` modifier formulas (`value ÷ (1 + max(0, d_pct) / 100)`).

---

### 3. Ephemeral Rebuild & Concurrency Safety

- **Pure Ephemeral Value Object:** `StatSheet` is a `RefCounted` value object constructed on demand via `StatSheet.build()` (or `GameSession.sheet()` for the player). Neither `StatSheet.build()` nor any `StatSheet` query mutates `Character`, `WorldDB`, `GameData`, or `DaoDoTree` (`ADR-0006` Decision 1).
- **Never Cached Across Turns or Jobs:** `StatSheet` is never stored on `Character`, never serialized to saves, and never retained across a `GameSession` action or worker job (`ADR-0006` Decision 2). A UI screen calls `session.sheet()` (or `GameQuery`) at most once per refresh cycle, never once per individual label or hover frame.
- **Fresh Rebuild at `_pass_season` Step 17 (`time-and-turn.md` P0 fix, `AC-TT-22`):** Inside `GameSession._pass_season()`, `sh` **must** be rebuilt via `sh = sheet()` immediately before Step 17's old-age death check (`if not life_over and player.age >= CultivationRules.lifespan(player, gd, sh).total`), and after any mid-season build/buff/lease mutation before reading dependent rates, so technique layer-ups, Cap `#8` stage-ups, expiring `interaction_buffs`, updated `tie_rows`, and `quest_boons` always take effect accurately in the same season.
- **Zero Cross-Thread / Cross-Process Sheet Sharing:**
  - `FighterCompiler.character_build_file(c, gd, db, sheet)` (`ADR-0001`, `ADR-0003` Decision 13) reads an ephemeral `StatSheet` on the owning thread and emits a plain, serializable build-file `Dictionary`, which `FighterCompiler.from_build_file()` compiles into an immutable `FighterProfile`. Rating worker processes (`ADR-0003`) receive only serialized build-file Dictionaries — live `StatSheet` instances never cross thread or process boundaries.
  - Under `ADR-0006` Decision 6, the UI runs at most one session job on its worker thread and performs zero reads (`session.sheet()`, `GameQuery.breakdown()`) while a job is active (`TooltipLayer.busy`).
- **World-Scale Exemption (`ADR-0014`, `TR-world-002`):** `WorldTicker.tick()` runs across 5,000+ living NPCs per season and **must not** instantiate `Character` + `StatSheet` inside its per-NPC tick loop. It reads realm bases via `GameData.realm(realm_index)` / `Ladder` and lightweight `O(1)` record helpers (including `ProgressionEdges.npc_perk_lifespan_pct(p, gd)` per `PE-B07`). Full `StatSheet.build()` for NPCs runs only on demand when compiling combat/rating builds (`RatingService`, `BuildGenerator`, `CastBuilds`) or inspecting an individual NPC.

---

### 4. Realm Ladder Data Contract (`TR-realms-001`)

`assets/data/cultivation_realms.json` (loaded and validated once by `GameData`, `ADR-0012`) together with the pure static functions of `Ladder` (`src/gameplay/cultivation/ladder.gd`) and `GameData`'s realm accessors (`src/gameplay/game_data.gd`) form the **single authoritative contract** for the cultivation ladder:

- **Owned Data (`cultivation_realms.json`, `schema_version: 2`):**
  - `realms[]` (`0..4`: `luyen_khi` `[1,10]`, `truc_co` `[11,40]`, `ket_dan` `[41,80]`, `nguyen_anh` `[81,100]`, `hoa_than` `[101,110]`): `id`, `name`, `stage_names` (4 stages: `Sơ kỳ`, `Trung kỳ`, `Hậu kỳ`, `Đại viên mãn`), `levels`, `climb_total`, `climb_growth`, `bottleneck_bar`, `stage_curve_groups`, `lifespan`, `base_rate`, `power_base`, `than_thuc_mult`, `khi_huyet_mult`, `linh_luc_base`, `entry_requirement` (`item_tag`, `base_chance`, `pill_chance`, `condition`, `gate_factor`).
  - `ladder`: `level_cap` (`110`), `stage_power_step` (`0.15`), `bare_attempt_cap` (`3`), `pts_birth` (`2`), `great_breakthrough_bonus`, `small_breakthrough_bonus`, and `legacy_tu_vi_required` (migration-only).
  - `cultivation`, `breakthrough`, and `guard` parameter blocks.
- **No Hardcoded Realm Geometry:** No gameplay, combat, world, or UI script may hardcode realm count (`5`), max realm index (`4`), `level_cap` (`110`), level-to-realm boundaries, or per-realm lifespan/power tables. All realm lookups must route through `GameData` (`realms()`, `realm(index)`, `realm_index(id)`, `stage_count(realm_idx)`, `realm_label(realm_idx, stage)`), all level/stage/cost/point arithmetic through `Ladder`, and all upper-bound checks against `gd.realms().size() - 1` (with explicit `0 <= r and r < arr.size()` guards on gate-indexed arrays such as `breakthrough_bonus_by_gate` and `co_duyen_per_realm`, returning `0` out of range rather than silently clamping the top realm to gate 3).

---

### Architecture Diagram

```text
  Presentation (Game UI / ADR-0005 Tooltips / Debug Terminal)
       │  structured to_dict().steps + LocaleFormat (Game UI)
       │  plain-text lines() / fmt() (Debug Terminal only)
       ▼
  Application Facade (GameSession / GameQuery — ADR-0006)
       │  ephemeral sheet() per refresh/action; fresh rebuild at Step 17
       │  never shared across worker thread or rating worker processes
       ▼
  ┌─────────────────────────────────────────────────────────────────────┐
  │                       CORE RULES KERNEL                             │
  │                                                                     │
  │  Providers (unidirectional IN via StatSheet.add_mod)                │
  │   Roots(#6) · Đạo Đồ(#10) · Edges(#11) · Formations(#17)/Abode(#47) │
  │   Traits(#42) · Tribulation(#22) · Techniques(#9) · Ties(#46)       │
  │   Quests(#31) · Interactions(#30) · Sect Halls(#26/#48)             │
  │   Items/Sets(#13/#16) · Way(#39) · Beasts(#19) · Talismans(#18)     │
  │                             │                                       │
  │                             ▼                                       │
  │                 ┌───────────────────────┐     ┌──────────────────┐  │
  │                 │   StatSheet (Core)    │◄────┤  Ladder (Core)   │  │
  │                 │  _mods (int-grid sum) │     │  1..110 bands,   │  │
  │                 │  _scoped (tag-scoped) │     │  stages, costs,  │  │
  │                 └───────────┬───────────┘     │  Đạo Đồ points   │  │
  │                             │                 └────────▲─────────┘  │
  │                             ▼                          │            │
  │        ┌───────────────────────────────────────────────┼──────┐     │
  │        │ Consumers (read-only OUT)                     │      │     │
  │        │  CharacterRules · CultivationRules ───────────┘      │     │
  │        │  FighterCompiler (ADR-0001 -> immutable build dict)  │     │
  │        │  CombatPower · EquipSlots · EventEngine · Market     │     │
  │        └────────────────────┬─────────────────────────────────┘     │
  └─────────────────────────────┼───────────────────────────────────────┘
                                │ emits Breakdown / reads GameData
                                ▼
  Foundation:  Breakdown (#2 Sim Core)   ·   GameData (#1 Config, ADR-0012)
               assets/data/cultivation_realms.json · character_stat_labels.json
```

### Key Interfaces

Verified against live `src/` (items marked `[Target]` represent ratified Phase B1 / OQ-2 / Step 17 contracts to land under Migration Plan):

```gdscript
# --- src/gameplay/character/stat_sheet.gd (Core) ---
class_name StatSheet extends RefCounted
const ARTIFACT_LOCAL_STATS := ["artifact_attack_pct", "artifact_defense_pct", "element_affinity_pct", "artifact_slots"]
const KIND_TREE := "tree"
const KIND_PERK := "perk"
const KIND_ITEM := "item"
const KIND_TIE := "tie"
const KIND_INTERACTION := "interaction"
const KIND_TRIBULATION := "tribulation"
const KIND_QUEST_BOON := "quest_boon"

static func build(c: Character, gd: GameData, db: WorldDB, tree: DaoDoTree) -> StatSheet
# [Target Phase B1]: internally invokes ProgressionEdges.add_protagonist_mods(c, gd, sheet) when c.has_edge

func add_mod(source: String, stat: String, value: float, kind: String = "", scope: Array = []) -> void
func total(stat: String) -> float
func mult(stat: String) -> float
func total_except_kind(stat: String, kind: String) -> float
func positive(stat: String) -> float
func negative(stat: String) -> float
func tree_breakthrough() -> float
func tree_breakthrough_raw() -> float
func perk_breakthrough() -> float
func other_breakthrough() -> float
func scoped_lines() -> Array
func scoped(stat: String) -> Array
func sources(stat: String) -> Array
func has_flag(stat: String) -> bool
func stat_keys() -> Array
func effective(thien_phu_id: String, c: Character) -> float
func explain_thien_phu(thien_phu_id: String, c: Character, label: String) -> Breakdown
func clamp_note(stat: String) -> String

# --- src/core/math/breakdown.gd (Foundation) ---
class_name Breakdown extends RefCounted
var label: String
var total: float
var steps: Array   # [{label, op, value, after, ...}]
func base(step_label: String, value: float) -> Breakdown
func add(step_label: String, value: float) -> Breakdown
func mul(step_label: String, factor: float) -> Breakdown
func add_pct(step_label: String, pct: float) -> Breakdown         # [Target OQ-2]: raw label + "pct": float
func clamp_to(lo: float, hi: float, step_label: String = "clamp") -> Breakdown
# [Target OQ-2]: hoisted pre-clampf guard, fixed 1e-6 eps, raw "lo"/"hi"/"bound_kind"/"clamped_side"
func lines() -> PackedStringArray                                  # plain-text / Debug Terminal only
func to_dict() -> Dictionary                                       # structured export for Game UI / ADR-0005
static func fmt(v: float) -> String                                # [Target OQ-2]: promoted from _fmt(), plain-text only

# --- src/gameplay/cultivation/ladder.gd (Core) ---
class_name Ladder extends RefCounted
const GREAT_PERFECTION := 3
static func band(gd: GameData, realm_idx: int) -> Array
static func realm_of_level(gd: GameData, level: int) -> int
static func clamp_level(gd: GameData, level: int) -> int
static func stage_starts(gd: GameData, realm_idx: int) -> Array
static func stage_of_level(gd: GameData, level: int) -> int
static func stage_first_level(gd: GameData, realm_idx: int, stage: int) -> int
static func stage_mult(gd: GameData, stage: int) -> float
static func layer_of_level(gd: GameData, level: int) -> int
static func level_cost(gd: GameData, level: int) -> float
static func bar_cost(gd: GameData, realm_idx: int) -> float
static func stage_total_cost(gd: GameData, realm_idx: int, stage: int) -> float
static func points_total(gd: GameData, level: int) -> int
static func migrate_record(rec: Dictionary, gd: GameData) -> Dictionary

# --- src/gameplay/game_data.gd (Realm & Stat Accessors, ADR-0012) ---
func realms() -> Array
func realm(index: int) -> Dictionary                               # guards empty realms array -> {}, then clamps via clampi(index, 0, all.size() - 1) (ADR-0012:177)
func realm_index(realm_id: String) -> int
func realm_index_by_name(realm_name: String) -> int
func stage_count(realm_idx: int) -> int
func ladder() -> Dictionary
func realm_label(realm_idx: int, stage: int) -> String
func cultivation_rules() -> Dictionary
func breakthrough_rules() -> Dictionary
func stat_precision(stat: String) -> float

# --- src/gameplay/session/game_session.gd & src/gameplay/combat/fight/fighter_compiler.gd ---
func sheet() -> StatSheet                                          # Read-only; fresh ephemeral rebuild per call
static func character_build_file(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, report: Array = []) -> Dictionary
static func compile(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, report: Array = [], errors: Array = []) -> FighterProfile
```

### Implementation Guidelines
1. **Must route all character stat modifiers through `StatSheet.add_mod()`:** New stat providers (The Way `#39`, Spirit Beasts `#19`, new buffs/boons) must plug into `StatSheet.build()` at the appropriate acyclic phase and must never be summed ad-hoc by downstream callers.
2. **Must never read another system's records to compute a stat:** Consumers must query `StatSheet` (`total`, `mult`, `has_flag`, `effective`, `sources`, `scoped_lines`) or the owning Rules class (`CharacterRules`, `CultivationRules`).
3. **Must never add a `than_thuc` / `than_thuc_pct` affix to worn items:** Phase 7 (`CombatPower.controlled`) depends on `than_thuc` from Phases 1–6; an item affix modifying `than_thuc` would break acyclicity (`item-database.md` Rule 11).
4. **Must keep `Modifier` and `Effect` distinct:** Plain numbers enter `StatSheet` (or `FighterCompiler` build-file `modifiers`); conditional/triggered/scaling logic stays in validated `Effect` records (`TR-effects-001`).
5. **Must never introduce silent multipliers:** Every player-observable derived stat must return a `Breakdown` recording every step and active clamp, and `CultivationRules.breakthrough_chance()` must itemize every `KIND_PERK` source individually.
6. **Must keep `Breakdown` presentation-agnostic:** Game UI code must never call `Breakdown._fmt()` or `Breakdown.fmt()`; UI tooltips and readouts must format structured `to_dict().steps` values via `LocaleFormat` (`design/gdd/localization.md` Rule 11).
7. **Must never cache `StatSheet` across a turn, action, or worker job, nor share one across threads/processes:** Rebuild `sh = sheet()` fresh whenever character/world state changes (mandatorily before `_pass_season` Step 17 old-age checks). Pass only serialized build-file Dictionaries (`FighterCompiler.character_build_file`) to worker processes (`ADR-0003`).
8. **Must never call `StatSheet.build()` inside `WorldTicker.tick()`'s per-NPC loop:** Use `GameData.realm()`, `Ladder`, and allocation-free record helpers (`ProgressionEdges.npc_perk_lifespan_pct`) to protect the 150 ms world-tick budget (`ADR-0014`).
9. **Must never hardcode realm counts, max realm index, level cap, or level bands:** Always query `GameData.realms().size() - 1`, `GameData.realm()`, and `Ladder.*`, and bounds-check gate-indexed arrays with `0 <= r and r < arr.size()`.
10. **Must keep `StatSheet` and `Ladder` pure `RefCounted`:** Never reference `Node`, `SceneTree`, autoloads, or wall-clock time.

## Alternatives Considered

### Alternative 1: Mutable Cached `StatSheet` on `Character` with Dirty-Flag Invalidation
- **Description**: Store a persistent `_cached_sheet: StatSheet` on `Character` and invalidate it whenever equipment, traits, tree nodes, buffs, ties, sect halls, or location change.
- **Pros**: Avoids rebuilding `StatSheet` on repeated reads within the same turn.
- **Cons**: ~15 distinct subsystems mutate inputs that feed `StatSheet` (including remote records in `WorldDB` such as sect hall upgrades, location changes affecting home arrays/seat stats, and `tie_rows` recalculations). Missing a single invalidation site produces silent stat drift and non-reproducible saves; holding a mutable cached object on `Character` also introduces data-race hazards under `ADR-0006` worker jobs.
- **Rejection Reason**: Ephemeral rebuild is sub-millisecond for a single character and already handles UI reads cleanly via once-per-refresh snapshots (`GameQuery`), whereas dirty-flag bugs violate Pillar 2 and `TR-sim-001`.

### Alternative 2: Distributed Per-System Stat Queries (No Central `StatSheet`)
- **Description**: Let each consumer (`CultivationRules`, `CharacterRules`, `FighterCompiler`, `Alchemy`, `Market`) directly iterate over `LinhCan`, `DaoDoTree`, `CongPhap`, `WorldDB` items, `NpcTraits`, `Formations`, and `Character` buffs to sum the keys it cares about.
- **Pros**: Eliminates one central file.
- **Cons**: Duplicates quantization, bonus curves (`herb_growth_pct`, `lifespan_years`), `KIND_TREE` / `KIND_PERK` partitioning, and `CombatPower.controlled` slot filtering across ~20 consumers; makes `explain <stat>` and unified tooltips impossible to keep consistent; violates `TR-stats-001` and `TR-modifiers-001`.
- **Rejection Reason**: Directly causes N×M coupling and inconsistent stat totals across UI, cultivation, and combat.

### Alternative 3: Dynamic Polymorphic `@abstract StatProvider` Registry
- **Description**: Define a Godot 4.5+ `@abstract class StatProvider` base class and let every Feature system dynamically register provider instances into a runtime list held by `StatSheet`.
- **Pros**: Open/closed registration without editing `stat_sheet.gd`.
- **Cons**: Obscures the mandatory acyclic build order (talents → techniques → `than_thuc` → worn items → `sheet_from`), forces priority-number sorting that breaks subtly when two providers share a rank, introduces Godot 4.5+ `@abstract` and 4.7 typed-return override risk, and requires stateful singleton/registry wiring across headless tests and worker processes.
- **Rejection Reason**: Explicit, statically readable phase ordering inside `StatSheet.build()` is simpler, zero-allocation, deterministic, and immediately auditable for acyclicity.

### Alternative 4: Hardcoded GDScript `enum Realm` and Static Constant Tables
- **Description**: Define `enum Realm { LUYEN_KHI, TRUC_CO, KET_DAN, NGUYEN_ANH, HOA_THAN }` and level-band / lifespan arrays in GDScript constants instead of reading `assets/data/cultivation_realms.json`.
- **Pros**: Slightly faster constant lookups without dictionary access.
- **Cons**: Violates `TR-realms-001` and the studio's data-driven balance rule (`AGENTS.md`); prevents balance harness tuning (`#33`) or future post-DT realm extensions without recompiling code across dozens of files.
- **Rejection Reason**: Breaks data-driven configuration (`ADR-0012`) and creates brittle magic-number coupling.

## Consequences

### Positive
- **Single source of truth for ~20 dependents:** Every gameplay and UI consumer reads identical quantized totals, curves, and flags from one pure `RefCounted` interface.
- **Guaranteed Pillar 2 auditability:** Every player-facing number and clamp traces back to named sources in `Breakdown`, with clean separation between plain-text terminal rendering and locale-aware Game UI tooltips.
- **Eliminates stale-sheet and concurrency classes of bugs:** Fresh Step 17 rebuilds and serialized build-file handoffs prevent silent lifespan errors and worker-thread races.
- **Data-driven realm extensibility:** Adjusting realm curves, lifespans, or even adding a realm requires data changes in `cultivation_realms.json` rather than hunting hardcoded constants across `src/`.

### Negative
- **Centralized registration touchpoint:** Adding a new stat-contributing system requires adding one phase call in `StatSheet.build()` and verifying its phase position against talent/`than_thuc` dependencies.
- **Per-call rebuild cost if misused:** Callers that invoke `GameSession.sheet()` or `GameQuery.breakdown()` inside tight per-frame or per-NPC loops will waste CPU; callers must respect the once-per-refresh and `WorldTicker` exemption rules.
- **Dual-path maintenance for `KIND_ITEM` in Combat:** `FighterCompiler` strips `KIND_ITEM` from `StatSheet` totals (`total_except_kind(..., StatSheet.KIND_ITEM)`) and re-ingests named items and rolled affixes with scopes so item Effects and scoped affixes work without double-counting.

## Risks
- **Risk 1 — Build-phase cycle introduced by a future provider:** A new item affix modifying `than_thuc` or a technique bonus modifying `can_cot`/`ngo_tinh` could create an implicit cycle in `StatSheet.build()`.
  - *Mitigation:* Enforce Phase 5/7 invariants in data validation tests (`tests/unit/character/stat_keys_test.gd` rejects `than_thuc`/`than_thuc_pct` on item affixes) and document the phase table in `stat_sheet.gd`.
- **Risk 2 — Hover-frame rebuild churn in Game UI tooltips:** `GameQuery.breakdown()` currently rebuilds `StatSheet` + `Breakdown` inside Callable tips on hover.
  - *Mitigation:* Cache structured breakdown dictionaries per turn/panel refresh in `GameQuery` (`ADR-0005` / `ADR-0006` amendment, `deterministic-sim-core.md` OQ-2).
- **Risk 3 — Accidental `StatSheet.build()` regression in `WorldTicker.tick()`:** Calling `StatSheet.build()` for 5,000 NPCs every season would breach the 150 ms `TR-world-002` budget.
  - *Mitigation:* Enforce the `WorldTicker` exemption in code review and verify via the 5,000-cultivator tick benchmark (`ADR-0014`).
- **Risk 4 — `Array.duplicate(true)` behavior on Godot 4.7 (RESOLVED 2026-11-29):** Empirically verified on Godot 4.7.1 (`production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md`, Probe #1, matching `ADR-0006:39`): `Array.duplicate(true)` cleanly deep-copies nested Dictionaries/Arrays with zero source mutation for JSON-only `Breakdown.to_dict()` steps (retiring the prior `NOT SOURCEABLE` risk).
  - *Mitigation:* Retain an explicit nested-mutation regression test in `tests/unit/math/breakdown_test.gd` executed on Godot 4.7.1.
- **Risk 5 — Double-counting combat modifiers between `StatSheet` and `FighterCompiler`:** Named items or tree Effects could be counted both on `StatSheet` and in `BuildFileCompiler`.
  - *Mitigation:* Preserve `total_except_kind(key, StatSheet.KIND_ITEM)` and `tree_lines_on_sheet = true` flags in `FighterCompiler.character_build_file()`, guarded by parity tests (`ADR-0001`).

## GDD Requirements Addressed

| GDD System | Requirement | How This ADR Addresses It |
|------------|-------------|--------------------------|
| `character-stats.md` | `TR-stats-001`: Single provider interface (~20 dependents), Rules 12–19, Formulas I (integer-grid quantization, bonus curves `k·ln(1 + Σ⁺/k) + Σ⁻`, `ARTIFACT_LOCAL_STATS`) | Locks `StatSheet` as the sole Core aggregation hub with explicit acyclic phase order, single-entry floor quantization, integer-grid summation, and positive-only curve application. |
| `modifiers.md` | `TR-modifiers-001`: Plain `Modifier` records (`flat`, `increased`, `more`, `dampened`, `convert_pct`, B3 sustain) separated from unpriced `Effect` records; `<= 2` tag scopes | Enforces uniform `add_mod()` / `_scoped` separation, excludes combat `Effect` logic from `StatSheet`, and routes scoped combat modifiers to `FighterCompiler` with scopes intact. |
| `canh-gioi.md` | `TR-realms-001`: 5-realm, 110-level ladder data contract, 4 stages/realm, `q_extras_ceiling_pp`, `KIND_TREE` curve vs `KIND_PERK` exclusion, lifespan formula | Pins `assets/data/cultivation_realms.json` + `GameData` + `Ladder` as the sole authoritative realm contract and bans hardcoded realm counts/bounds. |
| `deterministic-sim-core.md` | Pillar 2 `Breakdown` contract & ratified OQ-2 Option A: structured `to_dict().steps` (`lo`, `hi`, `bound_kind`, `clamped_side`, `pct`), fixed-epsilon `clamp_to` & `fmt()`, UI `LocaleFormat` boundary | Codifies structured `Breakdown` metadata for Game UI / `ADR-0005`, retains `lines()`/`fmt()` strictly for plain text, and closes the `>= 10^5` silent clamp-elision defect. |
| `progression-edges.md` | Part 4 unified `StatSheet.build()` (`Character.has_edge` + `add_protagonist_mods`), itemized `KIND_PERK` Breakdown, `PE-B06` talisman cleanup, `PE-B07` lightweight NPC perk lifespan | Moves protagonist gate bonus into `StatSheet.build()`, requires per-source `KIND_PERK` lines in `breakthrough_chance()`, retires `Talismans.apply_for_check("breakthrough")`, and keeps `WorldTicker` allocation-free. |
| `time-and-turn.md` | Step 17 P0 old-age check (`AC-TT-22`): rebuild `StatSheet` fresh before evaluating `player.age >= lifespan.total` | Mandates ephemeral rebuild before Step 17 and after mid-season build/buff/lease mutations, never reusing a stale Step-1 sheet. |
| `dao-do.md` / `ADR-0004` | `KIND_TREE` curve (`tree_breakthrough_k = 8`), scoped tree modifiers, static tree Effect `"lines"` and `"sheet_from"` | Preserves `KIND_TREE` partitioning, `_scoped` pass-through, and Phase 1 / Phase 8 ordering in `StatSheet.build()`. |
| `localization.md` | Rule 11: unified `LocaleFormat` for all Game UI numbers | Prohibits Game UI calls to `Breakdown._fmt()`/`fmt()`, routing structured `Breakdown` values through `LocaleFormat`. |

## Performance Implications
- **CPU**: Single-character `StatSheet.build()` performs linear scans over a character's roots, open tree nodes (typically `<= 150` allocated), perks (`<= 8`), traits, formations, slotted techniques (`<= 4`), and controlled worn items (`<= 12`) — `< 0.5 ms` per build in GDScript. Excluding `StatSheet.build()` from `WorldTicker.tick()`'s 5,000-NPC loop keeps seasonal world ticks well inside the `150 ms` mean / `250 ms` p99 budget (`TR-world-002`). Per-turn/refresh caching in `GameQuery` eliminates per-hover-frame rebuilds in the Game UI.
- **Memory**: `StatSheet` and `Breakdown` are short-lived `RefCounted` objects reclaimed immediately when out of scope (`0` persistent memory overhead per NPC, `0` save-file bloat).
- **Load Time**: Zero additional load cost beyond `GameData.load_from()` (`ADR-0012`), which already parses `cultivation_realms.json` and `character_stat_labels.json` once at startup.
- **Network**: None (offline single-player simulation).

## Migration Plan
Most of this ADR formalizes code already live in `src/`; five targeted deltas bring the codebase into 100% compliance:

1. **Step 17 Fresh `StatSheet` Rebuild (`time-and-turn.md` P0, `AC-TT-22`):** In `src/gameplay/session/game_session.gd`, rebuild `sh = sheet()` immediately before Step 17's old-age death check (guarded by `not life_over`) and after any mid-season build/lease change before dependent calculations.
2. **Progression Edges Phase B1 Unification (`progression-edges.md` Rule 8, `PE-B06`):**
   - Add `has_edge: bool = false` on `Character` (`src/gameplay/character/character.gd`, synced from `GameSession.edge` on `new_game`, `succeed_heir`, `succeed_rebirth`, `load_dict`).
   - Invoke `ProgressionEdges.add_protagonist_mods(c, gd, sheet)` inside `StatSheet.build()` when `c.has_edge` (with `0 <= c.realm_index and c.realm_index < by_gate.size()` guard) and remove the duplicate append from `GameSession.sheet()`.
   - Update `CultivationRules.breakthrough_chance()` (`src/gameplay/cultivation/cultivation_rules.gd:222-224`) to emit one `Breakdown` row per `KIND_PERK` modifier in `sheet.sources("breakthrough_chance")`.
   - Remove `"breakthrough"` from `Talismans.apply_for_check()` (`src/gameplay/crafting/talismans.gd:115`).
3. **Sim Core OQ-2 `Breakdown` Structured Contract (`AC-SC-10T`, `AC-SC-11T`, `AC-SC-17`):**
   - Update `src/core/math/breakdown.gd`: hoist the pre-`clampf` guard and switch to fixed `1e-6` epsilon in `clamp_to()`; populate raw `lo`, `hi`, `bound_kind`, `clamped_side`, and `pct` in `steps`/`to_dict()` without polluting `step.label`; promote `_fmt()` to public `fmt()` with fixed `1e-6` epsilon, symmetric zero normalization, and explicit `lines()` `op == "+"` sign handling.
   - Migrate Game UI callers (`src/ui/greybox/map_screen.gd:3535`, `src/ui/windows/game_window.gd:401`, and `src/ui/windows/character_window.gd:2546` `parse_breakdown_line` on current HEAD) and tooltip rendering off `Breakdown._fmt` / `Breakdown.lines()` string scraping onto `LocaleFormat` + structured `to_dict().steps`, adding per-turn/hover caching in `GameQuery.breakdown()` (coordinated amendment to `ADR-0005` and `ADR-0006`).
4. **World-Tick NPC Perk Lifespan & Gate Bounds (`PE-B07`, `TR-realms-001`):**
   - Add allocation-free `ProgressionEdges.npc_perk_lifespan_pct(p, gd)` and apply it in `WorldTicker.tick()` (`src/gameplay/world/world_ticker.gd:78`).
   - Audit `src/` for hardcoded realm counts/indices (such as `co_duyen_limit()` out-of-range clamp) and enforce `gd.realms().size() - 1` / explicit bounds checks.
5. **Control Manifest & Registry Sync:** Once Accepted, register `StatSheet`, `Breakdown`, and `Ladder` stances in `docs/registry/architecture.yaml` and `docs/architecture/control-manifest.md`, and mark `TR-stats-001`, `TR-modifiers-001`, and `TR-realms-001` Covered in `docs/architecture/requirements-traceability.md`.

## Validation Criteria
- **Existing Core Unit Suites Pass Headless on Godot 4.7.1:**
  - `tests/unit/character/character_stats_test.gd` (quantization, curves, negative-after-curve, effective talents, capabilities)
  - `tests/unit/character/stat_keys_test.gd` (every key in `character_stat_labels.json` validated; zero `than_thuc` affixes on items)
  - `tests/unit/cultivation/progression_edges_test.gd` & `tests/unit/session/edge_bonus_test.gd` (protagonist gate bonus, itemized `KIND_PERK` Breakdown, `StatSheet.build()` parity with `GameSession.sheet()`)
- **Target `Breakdown` & Step 17 Tests Pass:**
  - `tests/unit/math/breakdown_test.gd`: verifies `AC-SC-10T` (`1000005.0 -> 1000000.0` recorded, `NAN`/inverted/degenerate `±INF` early-return, `lo`/`hi`/`bound_kind`/`clamped_side`), `AC-SC-11T` (fixed-epsilon `fmt()`, symmetric zero, `add_pct` `"pct"` field), and `to_dict()` nested deep-copy isolation on Godot 4.7.1.
  - `AC-TT-22` test: verifies fresh `StatSheet` rebuild at `_pass_season` Step 17 both saves a player who gained lifespan mid-season and kills a player whose lifespan buff expired mid-season.
- **Realm Data Contract & Concurrency Checks:**
  - Parameterized test with a synthetic 6-realm `cultivation_realms` fixture confirms `Ladder` and `GameData` compute bands, stages, costs, and `realm_count - 1` bounds without hardcoded `5`/`4`/`110` assumptions.
  - Existing `ADR-0003` worker-process rating test and `tests/integration/ui/ui_frontend_rule_test.gd` confirm zero cross-thread `StatSheet` sharing and read-only purity of `GameSession.sheet()`.
  - UI tooltip screenshots (`AC-SC-17` in `en` and `vi`) confirm zero `"clamp [0..inf]"` or `Breakdown._fmt` leakage in Game UI.

## Related
- [ADR-0001: The Combat Engine in Godot](adr-0001-combat-engine-in-godot.md) (depends on: compiled `FighterProfile` consumption)
- [ADR-0003: Fight-Based Power Ratings](adr-0003-fight-based-power-ratings.md) (relates to: serialized build-file handoff to worker processes)
- [ADR-0004: Đạo Đồ from the Drawn Map](adr-0004-dao-do-from-the-drawn-map.md) (coordinates with: `KIND_TREE`, scoped lines, tree Effects)
- [ADR-0005: Tooltip Layer](adr-0005-tooltip-layer.md) (enables: structured `Breakdown` tooltip rendering)
- [ADR-0006: GameSession Facade and Frontend Rule](adr-0006-game-session-facade.md) (enables: ephemeral read-only `GameSession.sheet()` & `GameQuery.breakdown()`)
- [ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract](adr-0012-data-driven-config-and-registry.md) (depends on: `GameData` configuration ownership — Accepted)
- [ADR-0014: World Scale, Tick Order, and Simulation Budget](adr-0014-world-scale-and-simulation-budget.md) (enables: world scale & `WorldTicker` simulation budget — Accepted)
- [architecture-review-2026-11-22.md](architecture-review-2026-11-22.md) (Blocking Issue #2)
- [tr-registry.yaml](tr-registry.yaml) (`TR-stats-001`, `TR-modifiers-001`, `TR-realms-001`)
- Design documents: [character-stats.md](../../design/gdd/character-stats.md), [modifiers.md](../../design/gdd/modifiers.md), [canh-gioi.md](../../design/gdd/canh-gioi.md), [deterministic-sim-core.md](../../design/gdd/deterministic-sim-core.md), [progression-edges.md](../../design/gdd/progression-edges.md), [time-and-turn.md](../../design/gdd/time-and-turn.md), [localization.md](../../design/gdd/localization.md)
