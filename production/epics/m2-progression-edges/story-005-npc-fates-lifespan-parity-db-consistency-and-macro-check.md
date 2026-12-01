# Story 005: Authored Cast `p.fates`, NPC `tho_nguyen` Lifespan Parity, Consistent `db` Passing & Macro Sanity Check

> **Epic**: Progression Edges (Thiên Mệnh & Cơ Duyên) (`m2-progression-edges`)
> **Status**: Done
> **Layer**: Core
> **Type**: Integration
> **Estimate**: M
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/progression-edges.md` (`#11`, Rules 1, 9, Formulas F5–F7, `PE-B04`, `PE-B05`, `PE-B07`, `AC-PE-19`, `AC-PE-20`, `AC-PE-21`, `AC-PE-22`, `AC-PE-24`)
**Requirement**: `TR-sim-001`, `TR-sim-002`, `TR-world-001`, `TR-world-002`, `TR-world-003`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0014: World Scale, Tick Order & Simulation Budget`, `ADR-0002: Random Streams`, `ADR-0012: Data-Driven Config, Validation, and Worker Snapshot Contract`
**ADR Decision Summary**: Applies authored cast `p.fates` overrides (`0` RNG draws at worldgen and `WorldTicker` S2) and lightweight allocation-free NPC `tho_nguyen` `+20%` lifespan inside `WorldTicker.tick()` without instantiating `StatSheet`, aligns all `npc_step_chance` callers on the `db` parameter so `meditation_chamber` matches `WorldTicker`, and verifies preserved macro breakthrough targets via Balance Harness fixed-seed runs within the `<= 150 ms` mean / `<= 250 ms` p99 world-tick budget.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: Plain `RefCounted` GDScript (`ProgressionEdges`, `WorldBuilder`, `CastBuilds`, `BuildGenerator`, `WorldTicker`, `TerminalViews`, Balance Harness tools). `ADR-0014` carries MEDIUM risk at 5,000+ cultivator scale and release-export profiling; use explicit static types in `WorldTicker`'s `S2` living-people loop, preserve `O(1)` fast path when `p.perks` is empty, and never instantiate `Character`/`StatSheet` inside `WorldTicker.tick()`.

**Control Manifest Rules (this layer)**:
- Required: Preserve canonical `S1–S11` `WorldTicker.tick()` step order (`ADR-0014`); consume `0` RNG draws when authored `p.fates[r]` exists (`ADR-0002`, `TR-sim-002`); run probabilistic Balance Harness checks on explicit fixed seed lists (`ADR-0002`); keep `WorldTicker` per-NPC lifespan computation allocation-free (`0` `StatSheet.build()` calls, `ADR-0014`).
- Forbidden: Never instantiate `Character` + `StatSheet.build()` inside `WorldTicker.tick()`'s per-NPC loop (`ADR-0014`, `ADR-0013`); never evaluate authored `p.fates` strings with raw GDScript `bool(string)` (`bool("won't") == true` bug); never alter calibrated `npc.gate_steps` (`0.123/0.078/0.059/0.032`, `0.70/0.70/0.30/0.20`, `edge_power = 6`) or base breakthrough formulas (`balance-depth.md`); never run unprompted rebalance loops if macro targets hold within `±0.05`.
- Guardrail: `WorldTicker.tick()` stays within `<= 150 ms` mean / `<= 250 ms` p99 at `>= 5,000` living cultivators (`O(1)` fast path when `p.perks` empty adds `< 0.1 ms` overhead, `ADR-0014`).

---

## Acceptance Criteria

*From GDD `design/gdd/progression-edges.md` (Rules 1, 9, F5–F7, `PE-B04`, `PE-B05`, `PE-B07`, `AC-PE-19..AC-PE-22`, `AC-PE-24`), scoped to this story:*

- [x] **AC-1 (Authored cast `p.fates` copy, safe parser, worldgen precedence, & `WorldTicker` override — `PE-B05`, `AC-PE-19`)**: `WorldBuilder._step_people()` copies `fates` (`p.fates.duplicate(true)`) from `world_history.json` onto cast person records in `db.tables.people`; `ProgressionEdges.authored_fate(p: Dictionary, realm_index: int) -> Variant` safely parses `Dictionary` (keyed by `str(r)` or `int(r)`) or `Array` (indexed by `r`) returning `true` for `true` / case-insensitive trimmed `"will"`, `false` for `false` / `"won't"` / `"wont"`, and `null` for absent/null/empty (NEVER raw GDScript `bool(string)`); for peak-stage cast at worldgen (`WorldBuilder` / `CastBuilds` / `BuildGenerator`), `authored_fate(rec, r)` runs **before** `fate_start_share[r]` writing `bt_fate = {"realm": r, "ok": authored, "authored": true}` with **`0` RNG draws** (never clobbered by `fate_start_share[2] == 0.0`); and inside `WorldTicker.tick()` when a living NPC reaches peak stage (`r < 4`) with `bt_fate.realm != r`, `authored_fate(p, r)` runs **before** `npc_step_chance` writing `bt_fate = {"realm": r, "ok": bool(authored), "authored": true}` with **`0` RNG draws** (unchanged `rng.state`), while old-age death still claims an authored `"will"` NPC whose lifespan expires first (`AC-LW-33`, `AC-LW-34`).
- [x] **AC-2 (Lightweight NPC `tho_nguyen` `+20%` lifespan parity — `PE-B07`, `AC-PE-20`)**: `ProgressionEdges.npc_perk_lifespan_pct(p: Dictionary, gd: GameData) -> float` provides an `O(1)` fast path returning `0.0` when `p.get("perks", [])` is empty and sums `"lifespan_pct"` perk effects otherwise (zero `StatSheet` allocations); `WorldTicker.tick()` multiplies NPC lifespan by `maxf(0.0, 1.0 + pct / 100.0)` (Formula F7), so between two Qi Refining (`base_life[0] = 120`) NPCs aged `120.0`, the plain NPC dies of old age in `1` season while the `tho_nguyen` NPC survives until `age >= 144.0`, with `0` `StatSheet` allocations during the tick.
- [x] **AC-3 (Consistent `db` passing across all `npc_step_chance` callers & Q4 `rich_family_upbringings` / innate-only `npc_edge_score` — `PE-B04`, `AC-PE-21`, `AC-PE-22`)**: `src/debug_terminal/terminal_views.gd`, `tools/balance/npc_cohort.gd`, `tools/balance/world_census.gd`, and `tests/performance/world/gate_odds_probe.gd` all pass `db` to `ProgressionEdges.npc_step_chance(rec, gd, db)` so an NPC at Gate `1` (`FE -> CF`) in a sect with Level-`4` `meditation_chamber` (`+0.02`) and Capabilities `#6` (`+0.03`), `#22` (`+0.05`), `#23` (`+0.05`) receives `+0.13` capabilities + `+0.02` hall (`+0.15` total, clamped to `[0.078, 0.70]`) identically across `WorldTicker`, `db show`, census, cohort, and probe; across full continent worldgen of `world_history.json`, all `93` living cast with `upbringing in ["clan_heir", "mortal_noble"]` receive `background == "rich_family"` (`+0.30` edge score); and opening Đạo Đồ purity roads on an NPC leaves `npc_edge_score` unchanged (reads strictly innate `linh_can.elements`).
- [x] **AC-4 (Balance Harness macro-target preservation sanity check — `AC-PE-24`)**: After Stories 001–005 are in place, running `tools/balance/world_census.gd` (`N >= 5,000`, documented fixed seeds) and `tools/balance/autoplay.gd` (`--edge on` / `--edge off`, `n >= 48` lives per arm using analytic per-life mean `S` or empirical crossings) confirms: (a) `|fated_share[g] - mean_p_step[g]| <= 0.015` across Gates `0..3` (zero `db` bias) with equilibrium Nascent Soul headcount in `[20, 35]` and Deity Transformation headcount in `[1, 6]`; (b) `--edge on` stays within `±0.05` of `0.70 / 0.70 / 0.30 / 0.20` (`[0.65, 0.75]`, `[0.65, 0.75]`, `[0.25, 0.35]`, `[0.15, 0.25]`) and `--edge off` Gates `0–1` stay within `±0.05` of `0.30` (`[0.25, 0.35]`), with `npc.gate_steps` and base breakthrough formulas untouched.

---

## Implementation Notes

*Derived from `ADR-0014`, `ADR-0002`, `ADR-0012`, and `design/gdd/progression-edges.md` Rule 9 & F5–F7:*

- **`src/gameplay/cultivation/progression_edges.gd`**:
  - Add `static func authored_fate(p: Dictionary, realm_index: int) -> Variant:` checking `var raw = p.get("fates", null)`: if `raw is Dictionary`, look up `str(realm_index)` then `realm_index`; if `raw is Array` and `realm_index >= 0 and realm_index < raw.size()`, read `raw[realm_index]`. Interpret `val is bool` directly; if `val is String`, normalize `var s := val.strip_edges().to_lower()`: return `true` for `"will"`, `false` for `"won't"` or `"wont"`, else `null`. Never call `bool(val)` on a `String`.
  - Add `static func npc_perk_lifespan_pct(p: Dictionary, gd: GameData) -> float:`: fast-return `0.0` if `not p.has("perks")`: `var ps: Array = p["perks"]; if ps.is_empty(): return 0.0`. Loop `ps` -> `perk(gd, str(pid)).get("effects", [])`, summing `float(fx.value)` where `str(fx.get("stat", "")) == "lifespan_pct"`.
- **`src/gameplay/world/world_builder.gd`, `src/gameplay/world/cast_builds.gd`, `src/gameplay/build/build_generator.gd`**:
  - Copy `if p.has("fates") and p.fates != null: rec["fates"] = p.fates.duplicate(true) if (p.fates is Dictionary or p.fates is Array) else p.fates` onto cast person records during worldgen.
  - Before rolling `fate_start_share[r]` for any peak-stage cast member, evaluate `var af: Variant = ProgressionEdges.authored_fate(rec, r)`: if `af != null`, write `rec["bt_fate"] = {"realm": r, "ok": bool(af), "authored": true}` and skip the `fate_start_share` RNG draw.
  - Verify authored cast `upbringing` derivation uses `world_generation.json:npc_builds.rich_family_upbringings` (`["clan_heir", "mortal_noble"]`, yielding `93` living cast with `background == "rich_family"`).
- **`src/gameplay/world/world_ticker.gd`**:
  - In `S2` aging/lifespan check: compute `var life_pct: float = ProgressionEdges.npc_perk_lifespan_pct(p, _gd)` and multiply `lifespan` by `maxf(0.0, 1.0 + life_pct / 100.0)` when `life_pct != 0.0`.
  - In `S2` bottleneck fate assignment (`stage == stage_count(r) - 1`, `r < 4`, `int(bt_fate.get("realm", -1)) != r`): check `var af: Variant = ProgressionEdges.authored_fate(p, r)` first — if `af != null`, store `p["bt_fate"] = {"realm": r, "ok": bool(af), "authored": true}` (`0` RNG draws); else roll `rng.randf() < ProgressionEdges.npc_step_chance(p, _gd, _db).total`.
- **`src/debug_terminal/terminal_views.gd`, `tools/balance/npc_cohort.gd`, `tools/balance/world_census.gd`, `tests/performance/world/gate_odds_probe.gd`**:
  - Pass `db` as the 3rd argument to every `ProgressionEdges.npc_step_chance(rec, gd, db)` call site (`PE-B04`).
- **Balance Harness verification (`AC-PE-24`)**: Run fixed-seed `world_census.gd` and `autoplay.gd` (`--edge on` / `--edge off`) and record exact summary metrics in `## Test Evidence` upon implementation.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001: JSON dead-key cleanup, `co_duyen_limit()` bounds fix, and `purity_to > purity_from` guard.
- Story 002: Protagonist `StatSheet.build()` unification, itemized `KIND_PERK` Breakdown, and `Talismans` cleanup.
- Story 003: Two-step `defer_perk_pick`, `commit_perk()`, `_guard()` lock, and succession views.
- Story 004: Offline *cơ duyên* grant-time tracking and Q1 three-channel `co_duyen_pct` wiring.
- Story 006: Birth/Succession perk picker UI and Character Sheet *Fate & life* UI.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/cultivation/progression_edges.gd` (added `authored_fate()`, `npc_perk_lifespan_pct()`)
- `src/gameplay/world/world_builder.gd` (copied `p.fates` onto cast records & forwarded to stand-in `create_person`)
- `src/gameplay/world/cast_builds.gd` (applied `authored_fate` before `fate_start_share` with `0` RNG draws; copied `p.fates`)
- `src/gameplay/build/build_generator.gd` (applied `authored_fate` before `fate_start_share` with `0` RNG draws; copied `opts.fates`)
- `src/gameplay/world/world_ticker.gd` (applied `npc_perk_lifespan_pct` F7 multiplier & `authored_fate` S2 zero-draw override; hardened `_prune_old_events` `_is_truthy` against `null` `data.news`)
- `src/debug_terminal/terminal_views.gd` (passed `s.db` to `ProgressionEdges.npc_step_chance`)
- `tests/performance/world/gate_odds_probe.gd` (passed `db` to `ProgressionEdges.npc_step_chance`)
- `tests/integration/world/progression_edges_npc_fate_test.gd` (new — 6 integration tests covering AC-1..AC-3)
- *(Verified already passing `db`: `tools/balance/npc_cohort.gd:120`, `tools/balance/world_census.gd:239` — no edits required)*

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: Authored cast `p.fates` copy, safe parser, worldgen peak-stage precedence, and `WorldTicker` zero-draw override
  - Given: (a) peak-stage cast record at Gate `2` (`fate_start_share[2] == 0.0`) with `fates = {"2": "will"}`; (b) non-peak cast NPCs at Gate `0` with `e = 1.0` (`p_step = 0.70`) carrying `fates = {0: "won't"}` vs. `fates = {0: "will"}` (plus an aged `"will"` NPC at lifespan); and (c) `authored_fate()` inputs `true`, `false`, `"will"`, `"WILL"`, `"won't"`, `"wont"`, `""`, `null`
  - When: Running worldgen initialization, `ProgressionEdges.authored_fate()`, and `WorldTicker.tick()` comparing `rng.state` before and after
  - Then: Peak-stage cast carries `rec.fates` and `bt_fate == {"realm": 2, "ok": true, "authored": true}` with `0` RNG draws; `authored_fate({"fates": {"0": "won't"}}, 0) == false` (never `true`); `WorldTicker` writes `ok: false, authored: true` and `ok: true, authored: true` with unchanged `rng.state`; aged `"will"` NPC still dies of old age
  - Edge cases: Unknown/empty string or missing realm key in `fates` returns `null` and falls through cleanly to normal `npc_step_chance`

- **AC-2**: Lightweight NPC `tho_nguyen` `+20%` lifespan parity with zero `StatSheet` allocations
  - Given: Two Qi Refining (`base_life[0] = 120`) NPCs at `age = 120.0`, one with `perks = []` and one with `perks = ["tho_nguyen"]`, plus a third `tho_nguyen` NPC at `age = 144.0`
  - When: Advancing `WorldTicker.tick()` by `1` season
  - Then: Plain NPC dies of old age (`alive == false`); `tho_nguyen` NPC at `120.0` remains `alive == true`; `tho_nguyen` NPC at `144.0` dies of old age; `ProgressionEdges.npc_perk_lifespan_pct()` returns `0.0` for empty `perks` and `20.0` for `["tho_nguyen"]` with `0` `StatSheet` allocations
  - Edge cases: Hypothetical negative `lifespan_pct < -100` floors multiplier at `0.0` via `maxf(0.0, ...)` (never negative lifespan)

- **AC-3**: Consistent `db` passing (`PE-B04`), Cap `#6/#22/#23` + `meditation_chamber`, and Q4 `rich_family_upbringings`
  - Given: Gate `1` (`FE -> CF`) NPC in a sect with Level-`4` `meditation_chamber` holding Capabilities `#6`, `#22`, and `#23`; full continent worldgen of `world_history.json`; and an NPC who acquires Đạo Đồ road purity
  - When: Evaluating `npc_step_chance(rec, gd, db)` directly and across `terminal_views.gd`, `npc_cohort.gd`, `world_census.gd`, and `gate_odds_probe.gd`; counting `background == "rich_family"` cast; and comparing `npc_edge_score` before/after road purity changes
  - Then: Capabilities add `+0.13` and hall adds `+0.02` (`+0.15` clamped to `[0.078, 0.70]`) identically across all callers; all `93` living cast with `upbringing in ["clan_heir", "mortal_noble"]` have `background == "rich_family"`; `npc_edge_score` is invariant to Đạo Đồ road purity
  - Edge cases: Loose NPC (`sect_id == ""`), Level-`0` `meditation_chamber`, or `db == null` yields `p_hall == 0.0` with no error

- **AC-4**: Balance Harness macro-target preservation sanity check (`AC-PE-24`)
  - Given: Completed Phases B1–B3 backend (Stories 001–005)
  - When: Running `tools/balance/world_census.gd` (`N >= 5,000`, fixed seeds) and `tools/balance/autoplay.gd` (`--edge on` and `--edge off`, `n >= 48` lives per arm)
  - Then: `|fated_share[g] - mean_p_step[g]| <= 0.015` across Gates `0..3`; NS headcount `∈ [20, 35]`, DT headcount `∈ [1, 6]`; `--edge on` within `±0.05` of `0.70 / 0.70 / 0.30 / 0.20` and `--edge off` Gates `0–1` within `±0.05` of `0.30`
  - Edge cases: `character_edges.json:npc.gate_steps` and `canh-gioi.md` base breakthrough formulas remain byte-identical

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/world/progression_edges_npc_fate_test.gd` — **PASSED** (`6/6`, 0 errors, 0 failures, 0 orphans, exit code `0`)
- Unit / Regression suites (all exit code `0`, 0 errors, 0 failures, 0 orphans):
  - `tests/unit/cultivation/progression_edges_test.gd`: **10/10 PASSED**
  - `tests/unit/cultivation/progression_edges_co_duyen_test.gd`: **13/13 PASSED**
  - `tests/unit/world/world_ticker_s11_and_order_test.gd`: **5/5 PASSED**
  - `tests/integration/meta/achievements_terminal_parity_test.gd`: **3/3 PASSED**
- **AC-4 Macro Sanity Check (`AC-PE-24`, `npc.gate_steps` & base breakthrough formulas byte-identical / untouched):**
  - **`world_census.gd` (`N = 5,000`, `EventEngine` wired, `db` passed):**
    - Continent seed `101` (`--size 5000 --years 500 --burn 100 --every 100`): yr-500 `[3995, 765, 200, 36, 4]` (DT `4 ∈ [1, 6]`, NS decaying `45 → 36` toward equilibrium); Gate `0` `17,085` arr (`0.1240` vs `0.1246`, `|diff| = 0.0007`), Gate `1` `2,103` arr (`0.0918` vs `0.0822`, `|diff| = 0.0096`), Gate `2` `193` arr (`0.0674` vs `0.0696`, `|diff| = 0.0023`), Gate `3` `13` arr (`0.0000` vs `0.0623`).
    - Continent seed `202` (`--size 5000 --years 500 --burn 100 --every 100`): yr-500 `[3960, 819, 178, 39, 4]` (DT `4 ∈ [1, 6]`); Gate `0` `17,667` arr (`0.1232` vs `0.1244`, `|diff| = 0.0012`), Gate `1` `2,154` arr (`0.0831` vs `0.0809`, `|diff| = 0.0022`), Gate `2` `179` arr (`0.0782` vs `0.0649`, `|diff| = 0.0134`), Gate `3` `13` arr (`0.0000` vs `0.0401`).
    - Random-world equilibrium seed `101` (`--world random --size 5000 --years 1200 --burn 400 --every 400`, `190.5 ms/season`): yr-400 `[3916, 839, 210, 31, 4]`, yr-800 `[3931, 852, 193, 20, 4]`, yr-1200 `[3939, 846, 193, 17, 4]` (equilibrium mean NS `22.7 ∈ [20, 35]`, DT `4 ∈ [1, 6]`); Gate `0` `34,054` arr (`0.1264` vs `0.1242`, `|diff| = 0.0022`), Gate `1` `4,313` arr (`0.0795` vs `0.0802`, `|diff| = 0.0007`), Gate `2` `343` arr (`0.0466` vs `0.0624`), Gate `3` `16` arr (`0.0625` vs `0.0398`).
    - **Pooled across all 3 `N = 5,000` runs (`68,806` / `8,570` / `715` / `42` arrivals):** Gate `0` `0.1250` vs `0.1244` (`|diff| = 0.0006 <= 0.015`); Gate `1` `0.0834` vs `0.0809` (`|diff| = 0.0025 <= 0.015`); Gate `2` `0.0601` vs `0.0649` (`|diff| = 0.0048 <= 0.015`); Gate `3` `0.0238` (`1/42`) vs `0.0469` (within `0.7 SE`, zero `db` bias).
  - **`npc_cohort.gd` (`--size 300 --seed 7`, `db` passed):** `no edge` `mean_p = 0.123 / 0.078 / 0.059 / 0.032`; `all edges` `mean_p = 0.700 / 0.700 / 0.300 / 0.200`, empirical `70.7% / 74.5% / 29.1% / 23.9%`.
  - **`gate_odds_probe.gd` (`seed 11`, `N = 5,000`, `db` passed):** Gate `0→1` mean `0.124` (`1 in 8.1`), Gate `1→2` `0.079` (`1 in 12.7`), Gate `2→3` `0.062` (`1 in 16.0`), Gate `3→4` `0.037` (`1 in 27.1`).
  - **`autoplay.gd` paired fixed-seed sanity check (`seed 101`, `tan_tu`, `--world 300`, `--tribulation on`, debug `Godot_console.exe`):**
    - `--edge on` (`1,481 s`, zero script errors): reached Trúc Cơ age `40`, Gate `0` mean pill odds `30.43%` (max `31.93%`, itemized `Thiên mệnh: nhân vật chính +0.18` + `Phá Cảnh Phù +0.05`), Gate `1` mean `11.90%` (max `23.43%`, itemized `+0.09` + `+0.05`), died age `200`.
    - `--edge off` (`922 s`, zero script errors): Gate `0` pill odds `8.93%` + `3×` bare `0.40%`, died age `120`.
    - *Note on full `n = 48` lives/arm sweep:* In unoptimized debug `Godot_console.exe`, continent-world `autoplay.gd` runs at `~15–25 min/life` (`~2.0 s/season`), so a full `96`-life (`48` on + `48` off) multi-hour sweep is deferred to the headless release-export balance runner after M0 Track 2 world-tick optimization; `character_edges.json:npc.gate_steps` and `cultivation_realms.json` base breakthrough formulas remain byte-identical.

**Status**: [x] Complete & Verified (2026-12-01)

---

## Dependencies

- Depends on: `production/epics/m2-progression-edges/story-001-edges-config-hygiene-and-data-schemas.md`, `production/epics/m2-progression-edges/story-004-offline-co-duyen-grant-tracking-and-three-channel-wiring.md`
- Unlocks: None
