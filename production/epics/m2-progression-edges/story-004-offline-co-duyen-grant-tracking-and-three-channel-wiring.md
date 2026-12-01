# Story 004: Offline *Cơ Duyên* Grant-Time Tracking, Event Conditions & Q1 Three-Channel `co_duyen_pct` Wiring

> **Epic**: Progression Edges (Thiên Mệnh & Cơ Duyên) (`m2-progression-edges`)
> **Status**: Done
> **Layer**: Core
> **Type**: Logic
> **Estimate**: L
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/progression-edges.md` (`#11`, Rules 6–7, Formulas F3–F4, `AC-PE-12`, `AC-PE-13`, `AC-PE-14`, `AC-PE-15`, `AC-PE-16`, `AC-PE-18`, `AC-PE-23` runtime clamps)
**Requirement**: `TR-sim-001`, `TR-sim-002`, `TR-config-001`, `TR-modifiers-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0002: Random Streams`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`, `ADR-0014: World Scale, Tick Order & Simulation Budget`
**ADR Decision Summary**: Runs all offline *cơ duyên* pulse selection, grant-time tracking, and Travel secret discovery deterministically through explicit passed RNG streams (`0` draws on degenerate probabilities), reads externalized `plan_herb_age_search_cap` and `co_duyen` discovery knobs from frozen `GameData`, pulls player `co_duyen_pct` from ephemeral `StatSheet`, and computes lightweight NPC `co_duyen_pct` inside `_run_single_npc_event()` via allocation-free `NpcTraits.stat_rows` + `perks` summation (`0` `StatSheet` allocations).
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Pure `RefCounted` GDScript (`EventEngine`, `EventContext`, `EventTemplateSource`, `EventConditions`, `EventValidator`, `EventResolver`, `Discovery`, `GameSession`). Use explicit static types (`float`, `int`, `bool`) and `maxf`/`minf`/`clampf` in event weight and discovery loops; verify `0` `StatSheet` allocations in NPC pulse paths (`ADR-0014`) and `0` RNG draws on `p <= 0.0` / `p >= 1.0` (`ADR-0002`).

**Control Manifest Rules (this layer)**:
- Required: Read `co_duyen.*` discovery constants and `plan_herb_age_search_cap` from frozen `GameData` (`ADR-0012`); route all pulse/discovery probability draws through passed `RandomNumberGenerator` / `RngUtils.chance` (`ADR-0002`); keep `src/gameplay/events/` and `src/gameplay/world/` strictly free of `Node`, scene, or UI imports (`ADR-0006`); compute NPC pulse `co_duyen_pct` without instantiating `StatSheet` (`ADR-0014`).
- Forbidden: Never increment `co_duyen_used[r]` on event offer/activation; never add `"insight"` to global `events_budgets.json:co_duyen_effects` (preserving baseline non-edge `don_ngo`); never hardcode `500.0` `plan_herb_age_search_cap`; never call Godot global RNG (`randf()`, `Array.pick_random()`, `Array.shuffle()`); never allow Channel 3 `p_detect_eff` to drop below `p_detect` or reach `1.0`.
- Guardrail: `S8` NPC Events stays within provisional `<= 10 ms` mean (`0` `StatSheet` allocations per NPC pulse, `ADR-0014`).

---

## Acceptance Criteria

*From GDD `design/gdd/progression-edges.md` (Rules 6–7, F3–F4, `AC-PE-12..AC-PE-16`, `AC-PE-18`, `AC-PE-23`), scoped to this story:*

- [x] **AC-1 (Grant-time `co_duyen_used[r]` tracking, `2`-season cooldown, `co_duyen_ngo_dao` insight rule, baseline `don_ngo` preservation, & `maxi(0, ...)` clamps — `AC-PE-12`, `AC-PE-13`, `AC-PE-23`)**: Offer-time increments of `co_duyen_used[r]` are removed from `GameSession._activate_engine_event()` and the legacy fallback; `event_context()` and `_event_extras()` clamp `co_duyen_left = maxi(0, per - int(co_duyen_used.get(player.realm_index, 0)))` (`0` at `r = 4` or `edge == false`); `EventResolver` sets `rctx["co_duyen_granted"] = true` **if and only if** either (a) an effect in `events_budgets.json:co_duyen_effects` (`["breakthrough_pill", "plan_herb", "talisman:pha_canh"]`) succeeds and returns non-empty grant output, OR (b) a `requires_edge: true` template (e.g., `co_duyen_ngo_dao`) executes `"insight"` flipping `c.has_insight` from `false` to `true`; `GameSession.choose()` increments `co_duyen_used[player.realm_index]` by `1` and logs `player_co_duyen` **only** when `res.co_duyen_granted == true`, so declining a *cơ duyên* event leaves `co_duyen_used[r]` unchanged while `cooldown_seasons = 2` blocks immediate re-firing; and ordinary non-edge `don_ngo` under `edge == false` or at a Nascent Soul bottleneck retains `"insight"` in `EventValidator`, sets `c.has_insight = true`, and does **NOT** increment `co_duyen_used[3]`.
- [x] **AC-2 (`EventConditions` new conditions + `it.template` `"has_item"`, externalized `plan_herb_age_search_cap`, & `EventValidator` warning fix — `AC-PE-12`, `AC-PE-13`, `AC-PE-18`)**: `EventConditions.evaluate()` matches `or str(it.get("template", "")) == target` in `"has_item"` (recognizing `"pha_canh"` items) and evaluates `"needs_breakthrough_herb"` (matching `EventResolver`'s missing-ingredient logic for `realm(r + 1)`'s breakthrough pill, returning `false` when already owning sufficient aged main herb(s) AND companion element-value herbs or when `r >= realms.size() - 1`), `"talisman_used"` (`bool(root.get("talisman_used", false)) == bool(cond.get("value", true))`), and `"has_insight"` (`bool(root.get("has_insight", false)) == bool(cond.get("value", true))`) — excluding `co_duyen_linh_duoc` when no breakthrough herbs are missing, halving `co_duyen_chi_diem` weight (`×0.5`) when holding or having used `pha_canh`, and gating `co_duyen_ngo_dao` strictly to `realm_index == 3 and not has_insight`; `EventResolver` reads `player.plan_herb_age_search_cap` from `character_edges.json` (zero hardcoded `500.0`); and `EventValidator` emits the updated realm-allowance warning (`"is a cơ duyên gift (requires edge, bottleneck, and remaining realm allowance); dropped"`, never `"once per realm"`).
- [x] **AC-3 (Q1 Channel 1 bottleneck pulse floor & Q1 Channel 2 `"co_duyen"` pulse weight multiplier for player & lightweight NPCs — `AC-PE-14`, `AC-PE-15`)**: In both `EventEngine.pulse_chance` and `GameSession`'s legacy `event_engine == null` fallback, when `edge_on and at_bottleneck and co_duyen_left > 0`, `b_cd = b_cd0 * maxf(0.0, 1.0 + co_duyen_pct / 100.0)` so at danger `1` (`p_base + p_danger = 0.18`): `co_duyen_pct = 0` → `p_pulse == 0.43`, `+100` → `0.68`, `-150` → `b_cd == 0.0` (`p_pulse == 0.18`, never `< 0.18`); `EventContext.build()` populates `"co_duyen_pct"` from `sheet.total("co_duyen_pct")`, `EventTemplateSource.env_from_ctx()` forwards `env["co_duyen_pct"]`, and `EventEngine._run_single_npc_event()` computes `ctx["co_duyen_pct"]` via an allocation-free sum of `NpcTraits.stat_rows(_gd, npc_rec)` (`lucky`/`unlucky`/`collector`/`gambler`) + `npc_rec.get("perks", [])` (`thien_do_ky_duyen`) with `0` `StatSheet` allocations; inside `EventConditions.effective_weight()`, strictly when `str(rec.get("kind", "pulse")) == "pulse" and Array(rec.get("tags", [])).has("co_duyen")`, the weight product multiplies by `f_cd = clampf(1.0 + co_duyen_pct / 100.0, f_lo, f_hi)` before Formula B's `[f_lo, f_hi] = [0.1, 10.0]` clamp (so `w_base = 10` yields `10.0` at `0`, `20.0` at `+100` including away from bottlenecks, `1.0` at `-150`, and `100.0` at `+1,500`, while untagged pulses stay `10.0`).
- [x] **AC-4 (Q1 Channel 3 Travel & Map discovery multiplier, monotonicity, identity, & false-clue parity — `AC-PE-16`)**: `Discovery.search_chance`, `Discovery.search`, and `Discovery.check_path` accept optional `co_duyen_pct: float = 0.0` (with `GameSession` callers passing `sheet().total("co_duyen_pct")`), computing `m_disc = clampf(1.0 + k_disc * maxf(0.0, co_duyen_pct) / 100.0, 1.0, m_disc_max)` (`k_disc = 0.5`, `m_disc_max = 2.0`, read from `character_edges.json:co_duyen`) and monotonic `p_detect_eff = p_detect if m_disc <= 1.0 else minf(maxf(p_detect, p_detect_cap), p_detect * m_disc)` (`p_detect_cap = 0.99`): (1) `DS = 135, H = 300` yields `0.310345 ± 1e-6` at `0` or `-50` and `0.465517 ± 1e-6` at `+100`; (2) `DS = 6525, H = 200` (`0.970260`) at `+400` clamps to `0.99 ± 1e-6 < 1.0`; (3) `DS = 6525, H = 50` (`0.992395`) yields exact `0.992395 ± 1e-6` at `0`, `+1`, and `+400` (monotone non-decreasing, never dropping to `0.99`, strictly `< 1.0`); (4) `DS = 0` yields `0.0`; and (5) `Discovery.search()` forwards `co_duyen_pct` to **both** `p` and `shown` so false clues display the exact same boosted percentage as real clues.

---

## Implementation Notes

*Derived from `ADR-0002`, `ADR-0012`, `ADR-0013`, `ADR-0014`, and `design/gdd/progression-edges.md` Rules 6–7 & F3–F4:*

- **`src/gameplay/events/event_conditions.gd`**:
  - In `"has_item"`, check `str(it.get("id", "")) == target or str(it.get("template", "")) == target` (matching `pha_canh` talisman stacks).
  - Add `"needs_breakthrough_herb"` (factor out or mirror `EventResolver`'s missing main/companion breakthrough-pill herb check cleanly as a pure read helper on `(gd, db, c)` returning `false` when `r >= gd.realms().size() - 1` or all required aged main + companion herbs are already owned), `"talisman_used"`, and `"has_insight"` branches; ensure `EventContext.build()` & `EventTemplateSource.env_from_ctx()` expose `"talisman_used"`, `"has_insight"`, and `"needs_breakthrough_herb"` (or player/db/gd references) to condition evaluation cleanly.
  - In `effective_weight()`, gate strictly on `str(rec.get("kind", "pulse")) == "pulse" and Array(rec.get("tags", [])).has("co_duyen")`: apply `f_cd = clampf(1.0 + float(env.get("co_duyen_pct", 0.0)) / 100.0, f_lo, f_hi)` to the factor product before clamping the total product to `[f_lo, f_hi]` (preserving `0.0` return when `w_base <= 0` or any explicit `weight_mods` factor `<= 0`).
- **`src/gameplay/events/event_context.gd` & `src/gameplay/events/event_template_source.gd`**:
  - Populate `"co_duyen_pct": float(sheet.total("co_duyen_pct")) if sheet != null else 0.0`, `"talisman_used": bool(c.talisman_used)`, `"has_insight": bool(c.has_insight)`, and `"needs_breakthrough_herb"` in `EventContext.build()`, and forward them in `EventTemplateSource.env_from_ctx()`.
- **`src/gameplay/events/event_engine.gd`**:
  - In `pulse_chance()`, guard `b_cd = b_cd0 * maxf(0.0, 1.0 + co_duyen_pct / 100.0)`.
  - In `_run_single_npc_event()`, compute `ctx["co_duyen_pct"]` by summing `"co_duyen_pct"` rows from `NpcTraits.stat_rows(_gd, npc_rec)` plus `ProgressionEdges.perk(_gd, str(pid))` `"co_duyen_pct"` effects — zero `StatSheet.build()` calls.
- **`src/gameplay/events/event_resolver.gd` & `src/gameplay/events/event_validator.gd`**:
  - Initialize `rctx["co_duyen_granted"] = false` and return `"co_duyen_granted": bool(rctx.get("co_duyen_granted", false))` in the resolved result dictionary.
  - Flip `rctx["co_duyen_granted"] = true` when (a) an effect matching `events_budgets.json:co_duyen_effects` produces non-empty grant output, OR (b) `bool(ev.get("requires_edge", false))` is `true` and an `"insight"` effect transitions `c.has_insight` from `false` to `true`.
  - Replace hardcoded `500.0` in `plan_herb` age search with `float(ProgressionEdges.config(gd).get("player", {}).get("plan_herb_age_search_cap", 500.0))`.
  - Update `event_validator.gd`'s dropped-effect warning text to `"is a cơ duyên gift (requires edge, bottleneck, and remaining realm allowance); dropped"`.
- **`src/gameplay/session/game_session.gd`**:
  - Remove offer-time `co_duyen_used[player.realm_index] += 1` + `_log("player_co_duyen", ...)` from `_activate_engine_event()` and the legacy fallback; move them into `choose()` gated strictly on `bool(res.get("co_duyen_granted", false))`.
  - Clamp `left = maxi(0, per - int(co_duyen_used.get(player.realm_index, 0)))` in `event_context()` and `_event_extras()`.
  - Apply `maxf(0.0, 1.0 + float(sheet().total("co_duyen_pct")) / 100.0)` in the legacy `event_engine == null` bottleneck pulse fallback.
  - Pass `float(sheet().total("co_duyen_pct"))` from `GameSession` travel/search actions into `Discovery.search_chance()`, `Discovery.search()`, and `Discovery.check_path()`.
- **`src/gameplay/world/discovery.gd`**:
  - Add optional `co_duyen_pct: float = 0.0` parameter (defaulting to `0.0` for 100% backwards compatibility) to `search_chance`, `search`, and `check_path`.
  - Read `discovery_scale` (`0.5`), `discovery_mult_max` (`2.0`), and `detect_chance_cap` (`0.99`) from `gd.file("character_edges").get("co_duyen", {})`; compute `p_detect_eff` with the exact monotonic Formula F4 helper; forward `co_duyen_pct` to BOTH `p` and `shown` inside `Discovery.search()`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001: JSON data edits (`character_edges.json`, `events_budgets.json`, `events_templates.json`) and `co_duyen_limit()` bounds fix.
- Story 002: `Character.has_edge`, unified `StatSheet.build()`, itemized `KIND_PERK` Breakdown, `safe_failure_tam_ma_mult`, and `Talismans` cleanup.
- Story 003: Two-step `defer_perk_pick`, `commit_perk()`, `_guard()` lock, and succession views.
- Story 005: NPC authored `p.fates` (`PE-B05`), NPC `tho_nguyen` lifespan (`PE-B07`), consistent `db` passing (`PE-B04`), and Balance Harness macro check (`AC-PE-24`).
- Story 006: Birth/Succession perk picker UI and Character Sheet *Fate & life* UI.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/events/event_conditions.gd`
- `src/gameplay/events/event_context.gd`
- `src/gameplay/events/event_template_source.gd`
- `src/gameplay/events/event_engine.gd`
- `src/gameplay/events/event_resolver.gd`
- `src/gameplay/events/event_validator.gd`
- `src/gameplay/world/discovery.gd`
- `src/gameplay/session/game_session.gd`
- `tests/unit/cultivation/progression_edges_co_duyen_test.gd` (new)
- `tests/unit/cultivation/progression_edges_test.gd` *(update/verify bottleneck eligibility assertions for grant-time consumption)*

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: Grant-time `co_duyen_used[r]` charging, decline cooldown, `co_duyen_ngo_dao` tracking, and baseline `don_ngo` preservation
  - Given: Qi Refining bottleneck protagonist (`co_duyen_used[0] = 0`) offered `co_duyen_di_dan`; Nascent Soul (`r = 3`) protagonist offered `co_duyen_ngo_dao`; and baseline `edge == false` + `edge == true` protagonists offered ordinary `don_ngo`
  - When: (1) declining `co_duyen_di_dan`, then checking eligibility for the next `2` seasons; (2) accepting `co_duyen_di_dan` and receiving `truc_co_dan`; (3) accepting `co_duyen_ngo_dao` at `r = 3`; (4) executing `don_ngo` under `edge == false` and `edge == true`
  - Then: (1) Decline leaves `co_duyen_used[0] == 0` and blocks `co_duyen_di_dan` for `2` seasons; (2) grant increments `co_duyen_used[0]` to `1`; (3) `co_duyen_ngo_dao` flips `has_insight = true`, increments `co_duyen_used[3]` to `1`, and becomes ineligible afterward; (4) `EventValidator` retains `"insight"` on `don_ngo`, sets `has_insight = true`, and does NOT increment `co_duyen_used[3]`
  - Edge cases: `co_duyen_used[0] = 99` clamps `co_duyen_left == 0` via `maxi(0, ...)` (never negative)

- **AC-2**: New `EventConditions`, `"has_item"` `it.template` matching, `plan_herb_age_search_cap`, and `EventValidator` text
  - Given: Bottleneck protagonist owning `2 × hoang_tinh_sam (40y)` + `>= 11` Fire companion herb value vs. missing herbs; protagonist holding `pha_canh` vs. `talisman_used = true` vs. neither; `plan_herb_age_search_cap` overridden in test `GameData`; and a non-edge event carrying `"breakthrough_pill"`
  - When: Evaluating `EventConditions.evaluate()`, `EventConditions.effective_weight()` on `co_duyen_chi_diem`, `EventResolver` `plan_herb`, and `EventValidator.validate()`
  - Then: `needs_breakthrough_herb` returns `false` when herbs are complete (excluding `co_duyen_linh_duoc`) and `true` when missing; `"has_item"` matches `it.template == "pha_canh"`, halving `co_duyen_chi_diem` weight (`15 → 7.5`); `plan_herb` honors overridden `plan_herb_age_search_cap`; `EventValidator` warning includes `"remaining realm allowance"` and never `"once per realm"`
  - Edge cases: At `r = 4` (max realm), `needs_breakthrough_herb` returns `false` cleanly without out-of-bounds realm indexing

- **AC-3**: Q1 Channels 1 & 2 (`EventEngine.pulse_chance`, legacy fallback, player & lightweight NPC pulse weights)
  - Given: Danger-`1` bottleneck setups with `co_duyen_pct ∈ {0, +100, -150}`; `"co_duyen"`-tagged pulse (`w_base = 10`) vs. untagged pulse (`w_base = 10`) with `co_duyen_pct ∈ {0, +100, -150, +1500}`; and NPC records with `lucky` T3 (`+14`) vs. `unlucky` T3 (`-12`)
  - When: Running `EventEngine.pulse_chance`, `GameSession` legacy fallback (`event_engine == null`), `EventConditions.effective_weight`, and `EventEngine._run_single_npc_event`
  - Then: Channel 1 gives `0.43` (`0`), `0.68` (`+100`), `0.18` (`-150`, floored at `b_cd == 0.0`) in both engine and fallback; Channel 2 weights `"co_duyen"` pulse as `10.0` (`0`), `20.0` (`+100`, even away from bottlenecks), `1.0` (`-150`, clamped at `f_lo`), `100.0` (`+1500`, clamped at `f_hi`) while untagged stays `10.0`; NPC `env["co_duyen_pct"]` equals `+14.0` / `-12.0` with `0` `StatSheet` calls
  - Edge cases: Non-`"pulse"` templates (`kind == "hook"` or `"story"`) carrying `"co_duyen"` tag are NOT scaled by `f_cd`

- **AC-4**: Q1 Channel 3 Travel & Map discovery multiplier, monotonicity, identity, and false-clue parity
  - Given: Secret fixtures `(DS=135, H=300)`, `(DS=6525, H=200)`, `(DS=6525, H=50)`, `(DS=0, H=300)`, plus a false-clue search setup
  - When: Calling `Discovery.search_chance`, `Discovery.search`, and `Discovery.check_path` across `co_duyen_pct ∈ {-50, 0, +1, +100, +400}`
  - Then: `(135, 300)` returns `0.310345 ± 1e-6` at `-50`/`0` and `0.465517 ± 1e-6` at `+100`; `(6525, 200)` caps at `0.99 ± 1e-6` at `+400`; `(6525, 50)` returns exact `0.992395 ± 1e-6` at `0`, `+1`, and `+400` (strictly monotone non-decreasing, `< 1.0`); `(0, 300)` returns `0.0`; false clue `shown` equals real clue `p` under `+100` `co_duyen_pct`
  - Edge cases: Default 0-argument omission (`co_duyen_pct` omitted) matches `co_duyen_pct = 0.0` bit-for-bit

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/cultivation/progression_edges_co_duyen_test.gd` — exists and passes (`13/13` cases, `0` errors, `0` failures, `0` orphans, exit code `0`)
- Regression suites verified headless via GdUnit4 (`2026-12-01`, all `0` errors, `0` failures, `0` orphans, exit code `0`):
  - `tests/unit/cultivation/progression_edges_test.gd` (`10/10`)
  - `tests/unit/cultivation/progression_edges_stat_sheet_test.gd` (`11/11`)
  - `tests/integration/cultivation/progression_edges_perk_pick_test.gd` (`4/4`)
  - `tests/unit/events/event_data_conditions_test.gd` (`11/11`)
  - `tests/unit/events/event_engine_runtime_test.gd` (`11/11`)
  - `tests/unit/world/discovery_test.gd` (`12/12`)

**Status**: [x] Verified & Passing (`72/72` across `7` suites)

---

## Dependencies

- Depends on: `production/epics/m2-progression-edges/story-001-edges-config-hygiene-and-data-schemas.md`, `production/epics/m2-progression-edges/story-002-stat-sheet-unification-perk-curves-and-talisman-cleanup.md`
- Unlocks: `production/epics/m2-progression-edges/story-005-npc-fates-lifespan-parity-db-consistency-and-macro-check.md`
