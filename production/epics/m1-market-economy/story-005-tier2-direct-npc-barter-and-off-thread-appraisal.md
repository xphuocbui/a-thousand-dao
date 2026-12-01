# Story 005: Tier-2 Direct NPC Barter (*Dĩ Vật Dịch Vật*) & Off-Thread `GameQuery.appraise_barter`

> **Epic**: Two-Tier Market, Periodic Auctions & Macro Economy Sinks (`m1-market-economy`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/market.md` (Rules 10 Ch. 2B, Rule 11, Formulas F7, `AC-MK-13a` [Barter & Funnel], `AC-MK-13b`, `AC-MK-14`)
**Requirement**: `TR-sim-001`, `TR-session-001`, `TR-combat-001`, `TR-combat-002`, `TR-power-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0001: Combat Engine in Godot`, `ADR-0002: Random Streams`, `ADR-0003: Fight-Based Power Ratings`, `ADR-0013: StatSheet, Provider Interface & Realm Ladder Contract`
**ADR Decision Summary**: Evaluates NPC item upgrades through the 2-Stage Build-Upgrade Funnel (`O(1)` Stage-1 filter + Stage-2A `N_mirror = 6` `ADR-0001` mirror duels on immutable `Character.from_dict` clones or Stage-2B deterministic domain-fit dispatch), executes Barter appraisal off-thread via `BackgroundCall` behind `ADR-0006`'s one-job guard with non-serialized `GameSession._read_cache` memoization, and enforces the monotone 5-band no-flip ladder and `#30` Rule 9 equipped-item ban.
**ADR Version**: `2026-11-29` (`ADR-0006`, `ADR-0002`, `ADR-0003`, `ADR-0013`), `2026-11-13` (`ADR-0001`)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `BackgroundCall` (`Thread`, `ADR-0006` D6) runs one job at a time with zero concurrent session reads; `Fight` is pure headless `RefCounted` (`ADR-0001`); `Dictionary.duplicate(true)` is verified clean on 4.7.1 for pure-JSON `GameQuery` copies.

**Control Manifest Rules (this layer)**:
- Required: Run mirror duels strictly on immutable `Character.from_dict(npc)` clones with fresh `StatSheet.build()` (`ADR-0006`, `ADR-0013`) seeded by `RngUtils.stable_hash("mkt_eval:%d:%s:%s:%d" % [game_seed, npc_id, item_id, duel_idx])` (`ADR-0002`); run `GameQuery.appraise_barter` off-thread via `BackgroundCall` under the one-job guard and memoize strictly inside non-serialized `GameSession._read_cache` (`ADR-0006`).
- Forbidden: Never mutate live `WorldDB` NPC records during appraisal (`ADR-0006`); never add `static var` caches to `GameQuery` (`ADR-0006`); never share a live `StatSheet` across threads (`ADR-0013`); never offer or sell NPC equipped items (`#30` Rule 9).
- Guardrail: Single `ADR-0001` fight `< 50 ms` headless (`TR-combat-002`); 6-duel Barter appraisal `~74–140 ms` off-thread with main-thread UI frame time `<= 16.7 ms` (never `> 33 ms`) (`ADR-0003`, `ADR-0006`).

---

## Acceptance Criteria

*From GDD `design/gdd/market.md` (Rules 10 Ch. 2B, 11, F7, `AC-MK-13a` [Barter/Funnel], `AC-MK-13b`), scoped to this story:*

- [x] **AC-1 (2-Stage Build-Upgrade Funnel — Stage-1 Filter, Stage-2A Immutable Mirror Duels, & Stage-2B Domain Dispatch — `AC-MK-13a`):** `MarketEval` implements Stage-1 live-schema usability gates for all 10 Tier-2 kinds (`artifact`, `cong_phap` with `origin == "authored"` & `cp.names == []` `elem_match == 0.0`, `diagram_manual` `npc.skills["tran_phap"].level` & `unlock <= 1` vs `npc_slot_count` + normalized `fit(d)`, `artifact_blueprint` `blueprint_min_tier[grade] <= r + 1`, `talisman_pattern` `Talismans.def_of`/`tier_hint`, *Phù Bảo* `r <= tier <= r + 2` & `elem_match >= 0.0`, `storage` ring capacity gain, `beast_egg` `egg.realm_index <= r` & free slot, `insect_brood` `tier <= r` & free slot & non-duplicate `species_id`, companion tags when `ngu_thu > 0`, `max_uses` pill & `rarity >= 3` `treasure` with `elem_match >= 0.0`), Stage-1 slot-swap protecting Natal/unique/set-completing gear, Stage-2A `N_mirror = 6` seeded `ADR-0001` mirror duels (`mkt_eval:%d:%s:%s:%d` with `game_seed`, swapping sides on odd `duel_idx`) on immutable `Character.from_dict(npc)` clones via fresh `builds.sheet_of()`, Stage-2B `O(1)` domain-fit dispatch, off-screen/disabled proxy `clamp(fit_raw × 0.50, 0.0, 0.70)`, and smooth continuous `WTP_mult` (`0` cliff at `g_eval = 0`; `(fit_raw < 0, g_eval > 0)` still yields `fodder_mult` with `0` equip; `collector_or_heir_fit` via `NpcTraits.held(npc)` raises `fodder_mult` to `0.80`). Live `WorldDB` NPC records are bit-identical before and after evaluation.
- [x] **AC-2 (Direct NPC Barter Gates, Bidirectional Boot, & `#30` Rule 9 — `AC-MK-13b`):** Direct Tier-2 Barter opens unequipped non-unique surplus at `warm` (`att >= 10`) and named/unique unequipped surplus at `friendly` (`att >= 30`), refuses NPC equipped items (`#30` Rule 9), evaluates pure item-for-item trades via `V_npc >= 1` even when `cash_max == 0` (capping NPC boot at `0`), supports bidirectional boot (`player_boot ∈ [0, c.linh_thach]` OR `npc_boot ∈ [0, min(cash_max, floor(0.30 × V_npc_received))]`), settles atomically via `MoneyLedger` (`gap == 0`) with `qty == 1` splitting, enforces `AC-TG-45` cargo cap, preserves `origin_market` on all bartered items, stamps `market_bought: true` on any `cong_phap` received by the player, equips won artifacts on the NPC iff `g_eval > 0.0 and fit_raw >= 0.0`, and arms `sects.md` F16 `-40` standing leak on outside-territory *chân truyền* Barter transfers.
- [x] **AC-3 (5-Band Anti-Flip Hierarchy, `0.79` `max_uses` Cap, & Provenance Caps — `AC-MK-13b`):** NPC unequipped surplus asks `1.25× V_appraised` (preserving strict monotone `0.55 < 1.15 < 1.215 < 1.25 < 1.80` with zero positive-EV flip across any channel pair). Permanent `max_uses > 0` pills clamp `WTP_mult <= 0.79` on BOTH `if` and `else` branches in Barter even for `collector` NPCs (`0.80` clamps to `0.79`). `shelf_origin: true` (Tier-1/Sect-Library) and `market_bought: true` (`cong_phap`) items clamp `WTP_mult = 0.55` (while looted duplicate `artifact_blueprint`s keep full valuation). `auction_bought_s` clamps Barter `WTP_mult <= 0.80` while `S_abs - auction_bought_s < 4` seasons and expires cleanly at `>= 4` seasons.
- [x] **AC-4 (Stateless `GameQuery.appraise_barter`, `BackgroundCall` One-Job Guard, & Performance Budget — `AC-MK-13a`):** `GameQuery.appraise_barter(s, npc_id, player_ids, npc_ids)` is pure (`to_dict()` and `session.rng` identical before/after), returns deep copies including structured `Breakdown.to_dict()` payloads, memoizes strictly inside non-serialized `GameSession._read_cache` keyed by `(state_revision, npc_id, item_id, build_sig)`, and executes off-thread via `BackgroundCall` under `ADR-0006`'s one-job guard (keeping main-thread frame time `<= 16.7 ms` and each mirror fight `< 50 ms` headless).

---

## Implementation Notes

*Derived from ADR-0006, ADR-0001, ADR-0002, ADR-0003, ADR-0013, and `design/gdd/market.md` Rules 10 Ch. 2B, 11 & F7:*

- **2-Stage Evaluator (`src/gameplay/economy/market_eval.gd`):** Implement shared pure `RefCounted` `MarketEval`:
  - `stage1_usability_and_fit(gd, db, npc, item) -> Dictionary` (`eligible`, `fit_raw`, `target_slot`, `displaced_id`, `elem_match`, `tag_overlap`, `set_gain`), honoring `CombatPower.controlled` (`single_artifact` 1-extra-slot rule), `slots_by_realm = [3, 4, 5, 6, 7]`, and companion tags when `npc.skills["ngu_thu"].level > 0` or owns companions.
  - `eval_mirror_duels(gd, db, npc, item, game_seed, target_slot) -> Dictionary` (`g_eval`, `wins_b`, `wins_a`, `mean_hp_margin`) cloning `Character.from_dict(npc)`, attaching `item` on clone `B`, compiling via `builds.sheet_of(clone)` + `FighterCompiler`, and attaching `Diagrams.panel_payload()` to `build["diagram"]`.
  - `eval_stage2b(gd, db, npc, item, fit_raw) -> float` implementing every Rule 11 Stage-2B formula.
  - `compute_wtp(gd, db, npc, item, channel, s_abs, g_eval, fit_raw, consignor_id) -> Dictionary` (`wtp_mult`, `v_npc`, `breakdown`) enforcing continuous `u = (1 + eval_half) * g_eval / (g_eval + eval_half)`, `0.79` `max_uses` cap on both branches for Barter & player-consign, and provenance caps (`0.55` / `0.80`).
- **Barter Service (`src/gameplay/economy/market_barter.gd`) & Integration (`interaction_service.gd`, `game_session.gd`, `game_query.gd`):** Implement `GameQuery.barter_view(s, npc_id)` and `GameQuery.appraise_barter(s, npc_id, player_ids, npc_ids)` caching inside `s._read_cache` (never serialized in `to_dict()`, invalidated on `state_revision` increment). Add `GameSession.commit_barter(npc_id, player_ids, npc_ids, boot_dir, boot_amt, confirmed)` behind `_guard_mutating()`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 006: Periodic Auctions `T−2` `SeasonBatch` `"m"` mirror wave, affordability-filtered `K_bidders = 8` truncation, and sequential Auction settlement.
- Story 010: `BarterWindow` Z6 UI, recessed-trough Fairness Meter, and `"Appraising…"` UI wiring.
- M2 (`m2-npc-builds`): Unified `BuildGenerator.try_equip_acquired` NPC surplus-swap integration (`#24` Phase B3).

---

## Files

*The code and test files created or modified by this story:*

- `src/gameplay/economy/market_eval.gd` (new)
- `src/gameplay/economy/market_barter.gd` (new)
- `src/gameplay/interaction/interaction_service.gd` (modified)
- `src/gameplay/session/game_query.gd` (modified)
- `src/gameplay/session/game_session.gd` (modified)
- `tests/integration/economy/market_barter_and_appraisal_test.gd` (new)

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: 2-Stage Build-Upgrade Funnel (`fit_raw`, Stage-2A mirror duels, Stage-2B domain dispatch, smooth `WTP_mult`, clone purity)
  - Given: Unique `T2 G4` Metal *Phi Kiếm* (`V_appraised = 6,960`) evaluated by Core Formation Sword Elder (`fit_raw = +0.75`) and Alchemist Elder (`fit_raw = -0.35`), plus fixtures for all non-artifact Tier-2 kinds (incl. `cp.names == []` Body manual, `diagram_manual` with `tran_phap` & `unlock <= 1`, `artifact_blueprint`, `talisman_pattern`, *Phù Bảo*, `storage` ring, `beast_egg`, `insect_brood` duplicate species ban, `max_uses` pill, `treasure`)
  - When: Running `MarketEval` with `N_mirror = 6` across two distinct `game_seed` values and with `combat_rankings.enabled == false`
  - Then: Live `WorldDB` NPC record is bit-identical before/after; Stage-1 protects equipped Natal/unique/set pieces; Sword Elder yields `g_eval > 0` (`WTP_mult ∈ (0.55, 1.15]`), Alchemist yields `fodder_mult = 0.55` (`0` equip); `WTP_mult` is continuous at `g_eval = 0`; `collector` trait raises `fodder_mult` to `0.80`; `combat_rankings.enabled == false` uses `clamp(fit_raw * 0.50, 0.0, 0.70)`; every Stage-2B kind enforces its exact schema gates
  - Edge cases: `(fit_raw = -0.10, g_eval = +0.50)` stays at `fodder_mult` with `0` equip; `insect_brood` matching an already-owned `species_id` returns `g_eval == 0.0`

- **AC-2**: Direct NPC Barter gates, bidirectional boot, `#30` Rule 9, and `0`-cash NPC support
  - Given: Co-located NPCs at `att = 5` (neutral), `att = 15` (warm, `cash_max = 0` and `cash_max = 4,000`), and `att = 35` (friendly) holding equipped + unequipped non-unique and unique Tier-2 items
  - When: Executing `commit_barter` with item-for-item trades, `player_boot`, and `npc_boot`
  - Then: Tier-2 non-unique opens at `att >= 10`, unique at `att >= 30`; equipped NPC items are refused (`#30` Rule 9); `0`-cash NPC evaluates `V_npc >= 1` and accepts pure item-for-item swaps with `boot_max == 0`; bidirectional boot settles via `MoneyLedger` (`gap == 0`); `origin_market` preserved; received `cong_phap` gains `market_bought: true`; NPC equips won artifact iff `g_eval > 0 and fit_raw >= 0`; outside-territory *chân truyền* arms F16
  - Edge cases: `npc_boot > floor(0.30 * V_npc_received)` refused cleanly; over-cargo Barter returns `cargo_full` atomically

- **AC-3**: 5-band anti-flip hierarchy, `0.79` `max_uses` cap on both branches, and provenance caps
  - Given: `collector` NPC (`fodder_mult = 0.80`), permanent `max_uses` pill (`tay_tuy_dan`), `shelf_origin: true` blueprint, looted duplicate blueprint, `market_bought: true` `cong_phap`, and an item with `auction_bought_s = S_abs - 2` vs `S_abs - 4`
  - When: Computing Barter `V_npc` and `V_npc_ask`
  - Then: `V_npc_ask == ceil(1.25 * V_appraised - 1e-6)`; `max_uses` pill clamps `WTP_mult <= 0.79` on BOTH `if` and `else` branches even for `collector`; `shelf_origin` and `market_bought` `cong_phap` clamp to `0.55`; looted duplicate blueprint keeps full valuation; `auction_bought_s` clamps to `0.80` at delta `2` and uncaps at delta `4`
  - Edge cases: Stacked `qty = 3` `max_uses` pill splits `qty == 1` cleanly on commit

- **AC-4**: Pure `GameQuery.appraise_barter`, `BackgroundCall` off-thread execution, `_read_cache`, and performance budget
  - Given: A live `GameSession` with a co-located `warm` Sword Elder and Unique `T2 G4` *Phi Kiếm*
  - When: Running `GameQuery.appraise_barter` twice via `BackgroundCall` before and after incrementing `state_revision`
  - Then: `to_dict()` and `session.rng` are bit-identical before/after; second call hits `s._read_cache` in `< 1 ms`; `state_revision` bump invalidates cache; `_read_cache` is absent from `to_dict()`; each mirror fight resolves `< 50 ms` headless and main thread experiences `0` frames `> 16.7 ms`
  - Edge cases: Concurrent `BackgroundCall` attempt while appraisal runs is rejected cleanly by the one-job guard

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/economy/market_barter_and_appraisal_test.gd` — created and passed

**Status**: [x] Verified (2026-12-01, GdUnit4 4.7.1 headless, exit code `0`, `0` errors, `0` failures, `0` orphans):
- `tests/integration/economy/market_barter_and_appraisal_test.gd`: **5/5 PASSED** (`0` errors, `0` failures, `0` orphans) — 6 off-thread mirror duels via `BackgroundCall`: `12.11 ms` total (max single fight `1.30 ms`, well within `< 50 ms` guardrail); `_read_cache` hit: `0.296 ms` (`< 1 ms`).
- `tests/unit/economy/market_pavilion_desk_test.gd`: **3/3 PASSED** (`0` errors, `0` failures, `0` orphans).
- `tests/unit/economy/market_tier1_pricing_and_guards_test.gd`: **8/8 PASSED** (`0` errors, `0` failures, `0` orphans).
- `tests/unit/interaction/interaction_session_test.gd`: **17/17 PASSED** (`0` errors, `0` failures, `0` orphans).
- `tests/integration/economy/money_conservation_test.gd`: **1/1 PASSED** (`0` errors, `0` failures, `0` orphans).
- **Combined targeted batch**: **34/34 PASSED** (`5/5` suites).

---

## Dependencies

- Depends on: `production/epics/m1-market-economy/story-004-treasure-pavilion-desk-pawn-showcase-and-vault.md`
- Unlocks: `production/epics/m1-market-economy/story-006-periodic-auctions-mirror-wave-and-settlement.md`
