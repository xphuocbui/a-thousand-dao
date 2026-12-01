# Story 003: Phù Bảo Stepped Sealing, Non-Cancelling `sealing_job`, W1 Death Escrow & Save/Load

> **Epic**: Talismans (Phù Lục / Phù Đạo)
> **Status**: Done
> **Layer**: Feature
> **Type**: Integration
> **Estimate**: L
> **Manifest Version**: 2026-11-29
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/talismans.md` (`#18`, Core Rule 2, 5d, 6; Formula F5; States Table 1; Edge Cases; `AC-TL-12a`, `AC-TL-12b`, `AC-TL-18`) + Owned Scenario Warning **W1** (`EPIC.md`)
**Requirement**: `TR-sim-001`, `TR-save-001`, `TR-save-002`, `TR-world-003`, `TR-session-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0014: World Scale, Tick Order & Simulation Budget`, `ADR-0002: Random Streams`
**ADR Decision Summary**: `SAVE_VERSION = 3` persists the complete 8-field `sealing_job`, `reserved_ink`, `reserved_items`, *Phù Bảo* instances, `Sealing Exhaustion`, and additive idempotent migrations without cancelling `sealing_job` in `to_dict()`/`shutdown()`/`multi_end()` (`ADR-0011`); stepped `seal_phu_bao` actions run through `GameSession` `## Action.` preserving Formula I bulk rating budgets and `S0` rollover ordering (`ADR-0006`, `ADR-0014`).
**ADR Version**: 2026-11-29 (`ADR-0011`: 2026-11-29; `ADR-0006`: 2026-11-29; `ADR-0014`: 2026-11-29; `ADR-0002`: 2026-11-29)

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `ADR-0011` & `ADR-0006` (MEDIUM risk): JSON save round-trips serialize via `JSON.stringify(data, "", false, true)` (`full_precision = true`) with JSON-normalized structural equality; integer fields/keys cast back to `int` on load; `BackgroundCall` off-thread save snapshots avoid main-thread mutations. `ADR-0014` (MEDIUM risk): stepped multi-season jobs preserve `_bulk_begin`/`_bulk_end` Formula I rating budgets (`<= 10,000` fights) and cancel/finish pending rating batches before early-abort replanning.

**Control Manifest Rules (this layer)**:
- Required: Call `multi_end()` in `to_dict()`/`shutdown()` without cancelling persisted `seal_phu_bao` `sealing_job`; keep `SAVE_VERSION = 3` with additive idempotent load-time migrations; maintain exact `S0` rollover ordering and Formula I bulk budget preservation; keep `Market.sell` refusing `reserved: true` records (`ADR-0011`, `ADR-0014`, `ADR-0006`).
- Forbidden: Never bump `SAVE_VERSION` to `4` for additive talisman fields; never cancel persisted `sealing_job` during `to_dict()`/`shutdown()`; never mutate `owner_id` in place on live `WorldDB` item records before `put()`; never execute `MoneyLedger` burn before `Drawn` or leak `reserved_ink` during estate settlement (`ADR-0011`, `ADR-0014`).
- Guardrail: `SaveStore` save/load stays `<= 2.0 s` p95 off main thread (`<= 25 MiB` snapshot); `seal_phu_bao` stepped ticks preserve `WorldTicker.tick()` `<= 150 ms` mean and `<= 10,000`-fight bulk rating budget (`ADR-0011`, `ADR-0014`).

---

## Acceptance Criteria

*From GDD `design/gdd/talismans.md` and `EPIC.md` W1, scoped to this story:*

- [x] **AC-1 (Multi-Season `seal_phu_bao`, Partial-Stack `reserved: true` Splitting, Atomic Escrow, Live `Drawn` Stats, & `Sealing Exhaustion` — `AC-TL-12a`)**: Starting `multi_begin("seal_phu_bao", params)` as a Core Formation+ player (`tier in [2, c.realm_index]`, `L >= max(5, min_level_by_tier[tier])`, known *Phù Bảo* pattern, no `Sealing Exhaustion`, `focus_yield_share >= 0.50`, whitelisted direct-hit `source == "art"` ability) splits exact submitted structural (`V_pb = 4 * V_mat_talisman[tier]`, `rarity >= min_rarity[tier]`) + catalyst quantities out of larger stacks into dedicated `reserved: true` item records (`Market.sell` refuses `reserved == true`) stored in 8-field `sealing_job = {tier, sealed_art_id, sealed_element, pattern_id, seasons_remaining, reserved_ink, reserved_items, pending_resolution}` and deducts `ink_pb = ceil(1.25 * pb_unit_value * 3 - 1e-6)` (`7,875 / 45,000 / 270,000`, `ink_cut`-exempt) from `c.linh_thach` into `sealing_job.reserved_ink` (`ΔM == 0`, immune to auto-upkeep). Across `2 / 3 / 4` seasons (`tier 2 / 3 / 4`), mutating `talisman_power_pct` from `+20` to `+40` between Tick 1 and Tick 2 causes `Drawn` to read **live** sealer stats (`sealer_l4_raw = 22 -> sealed_l4_pts = round_half_up(40 * 22 / 50) = 18`, NOT `15`), restore `reserved_ink` to `c.linh_thach` FIRST, burn `ink_net` ONCE via `MoneyLedger.player_pay(db, c, "", ink_net, "burn_craft")`, clear `sealing_job = null`, and apply `Sealing Exhaustion` (`-30%` `cultivation_speed_pct`, sealing locked) with exact **`4` full seasons** remaining on success (creating 1 non-merging `rarity = tier + 2`, `3/3` charges, `V_q0 = 6,300` *Phù Bảo*, leaving `2,125` LT from `10,000` start) or **`2` full seasons** on failure (`calligrapher` fail burns `3,938` LT once, leaving **`6,062` LT** in purse, awarding `75` XP).
- [x] **AC-2 (Excluded-Art Whitelist Enforcement, Final-Tick `pending_resolution`, & Voluntary Cancel — `AC-TL-12b`)**: Attempting to seal any excluded art — pure `over_time`, standing `Corpse Rot`, `Qi Disruption`, pure-curse, `soul` (primary or added-Soul part), `basic`, `source: talisman`, `source: artifact`, `source: formation`, `source: companion`, `escape`, `heal`, `ward`, `suite`/second-pool, `body_cost_share > 0`, or self-sacrifice Effects — or starting while exhausted, below Core Formation, below L5, or without a known pattern is refused with `0` spend and `0` seasons. On intermediate boundary pauses (`seasons_remaining = 1`), `multi_continue()` resumes with `seasons_remaining = 1`. When the final (`seasons_remaining == 1`) tick completes, `seasons_remaining = 0` and `pending_resolution = true` are set BEFORE boundary trigger checks so `Continue` after a final-tick non-fatal event transitions directly to `Drawn` in `0` extra seasons (`2` total elapsed for T2). Explicit cancel (`multi_end({cancel_sealing: true})` while attached, OR `cancel_sealing_job()` post-reload when detached) transitions to `Cancelled` BEFORE `Drawn`, restoring `reserved_ink` onto both `p_rec["linh_thach"]` and live `player.linh_thach`, unflagging `reserved: false` and re-merging `reserved_items` by `stack_key` (e.g., `20 + 10 -> 30`), burning `0` ink, clearing `sealing_job = null`, and applying `0` `Sealing Exhaustion`.
- [x] **AC-3 (`W1` Root Death-Cleanup Hook Before `_settle_player_purse` & `db.items_on_death` — `AC-TL-12b`, `EPIC.md` W1)**: On ANY player death while `sealing_job != null` (mid-season tick, final-tick boundary, or inside blocking-event `choose()`), `GameSession._end_life()` invokes the talisman root death-cleanup hook strictly **BEFORE** `_settle_player_purse(estate_heir)` (`game_session.gd:3288`) and `db.items_on_death(...)` (`game_session.gd:3310`). The hook transitions `sealing_job` to `Cancelled` BEFORE `Drawn`, atomically restores `reserved_ink` onto **both** `p_rec["linh_thach"]` and live `player.linh_thach` so estate settlement sees the full restored purse (`ΔM == 0, gap == 0`), unflags `reserved: false` and re-merges `reserved_items` by `stack_key` before `items_on_death` runs, clears `sealing_job = null`, and applies `0` `Sealing Exhaustion`.
- [x] **AC-4 (`SAVE_VERSION = 3` Round-Trip, Non-Cancelling `to_dict()`/`multi_end()`, Load-Time Orphan Sanitizer, & Legacy Migration — `AC-TL-18`)**: Saving via `to_dict()` (calling `multi_end()` to release transient `_bulk_left`/`_rating_batch` handles without cancelling `sealing_job`) and reloading via `load_dict()` preserves all 8 `sealing_job` fields, `known_talisman_patterns`, `2/3`-charge *Phù Bảo* (`sealed_l4_pts`, `blind_auto_arm = true`), `Sealing Exhaustion`, and `talisman_altar` deep-equally under JSON-normalized equality — both when paused mid-sealing (`seasons_remaining: 1, pending_resolution: false`) and at final boundary (`seasons_remaining: 0, pending_resolution: true`), allowing post-reload `Continue` to finish in `0` extra seasons or resume remaining seasons. Loading a save where `sealing_job == null` alongside stray talisman `reserved: true` items and stray `reserved_ink = 500` runs the load-time orphan sanitizer to unflag/re-merge items and restore `500` LT to `player.linh_thach` and `p_rec["linh_thach"]` (`gap == 0`). Loading a pre-redesign legacy `SAVE_VERSION = 3` save lacking new keys defaults cleanly (`[]` / `null` / `false` / `0`), preserves `owned_qty`, migrates scaled stacks (`hoa_cau`, `kim_cuong`) to `tier = 0`, fixed-tier stacks (`than_hanh -> 1`, `pha_canh -> 2`), and migrated/looted *Phù Bảo* to `blind_auto_arm = true` with zero errors.

---

## Implementation Notes

*Derived from `ADR-0011`, `ADR-0006`, & `ADR-0014` Implementation Guidelines:*

1. **8-Field `sealing_job` & `Sealing Exhaustion` (`src/gameplay/character/character.gd`, `src/gameplay/crafting/talismans.gd`):**
   - Persist `sealing_job: Variant = null` (8-field `Dictionary` when active) and `sealing_exhaustion_seasons: int = 0` (or timed Effect entry in character timed-effects list applying `-30%` `cultivation_speed_pct` in `StatSheet.build()` Phase 4/8) on `Character` with integer-cast deserialization in `from_dict()`.
   - Add `Talismans.is_sealable_art(art_def)` enforcing the exact direct-hit whitelist and exclusion rules (returning `{ok, reason_key}` so UI Tab 3 Excluded Arts uses the same SSOT).
   - Implement partial-stack splitting in `Talismans.begin_sealing(...)`: split exact submitted quantities into new `WorldDB` item records flagged `reserved: true`, `reserved_reason: "talisman_sealing"`, and ensure `Market.sell()` refuses any item with `bool(it.get("reserved", false)) == true`.
2. **Stepped Multi-Season `seal_phu_bao` Protocol (`src/gameplay/session/game_session.gd`):**
   - Implement `## Action.` `multi_begin("seal_phu_bao", params)`, `multi_step()`, `multi_continue()`, `multi_end(opts = {})`, and `cancel_sealing_job()` (for post-reload cancellation when `_multi_run` is detached).
   - Keep `to_dict()` and `shutdown()` calling `multi_end()` with default non-cancelling behavior so persisted `sealing_job` survives save/reload while paused (`ADR-0011` Section 4).
   - On final tick (`seasons_remaining == 1`): advance the season first, set `seasons_remaining = 0` and `pending_resolution = true` BEFORE checking the 7 `hud.md` boundary triggers, then transition to `Drawn` immediately if no trigger paused (or on `Continue` with `0` extra seasons). Apply `Sealing Exhaustion` (`4` or `2` seasons) AFTER the final season tick has already completed so it does not lose a tick on the completion season.
3. **W1 Death-Cleanup Hook (`src/gameplay/session/game_session.gd:3283–3311`):**
   - Immediately after `sync_player()` and `var p_rec: Dictionary = db.get_record("people", player.id)` — and strictly **BEFORE** `_settle_player_purse(estate_heir)` and `db.items_on_death(...)` — invoke `_cancel_sealing_job_on_death(p_rec)`.
   - Inside `_cancel_sealing_job_on_death(p_rec)`, restore `reserved_ink` onto **both** `player.linh_thach += reserved_ink` AND `p_rec["linh_thach"] = int(p_rec.get("linh_thach", 0)) + reserved_ink` (or mutate `player.linh_thach` and re-sync `p_rec["linh_thach"]` explicitly before `_settle_player_purse` reads it), unflag `reserved = false` and re-merge `reserved_items` by `stack_key`, set `sealing_job = null`, and write `p_rec["sealing_job"] = null`.
4. **Load-Time Orphan Sanitizer & Legacy Migration (`src/gameplay/session/game_session.gd` `load_dict()`):**
   - Keep `SAVE_VERSION = 3` (no version bump). Add an ordered idempotent migration step in `load_dict()` for legacy talisman stacks (`hoa_cau`/`kim_cuong -> tier 0`, `than_hanh -> tier 1`, `pha_canh -> tier 2`), missing `known_talisman_patterns`/`sealing_job`/`blind_auto_arm`, and the orphan sanitizer healing stray `reserved_reason == "talisman_sealing"` items or stray `reserved_ink > 0` when `sealing_job == null`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- `production/epics/m1-talismans/story-004-combat-pouch-and-dual-engine-parity.md`: Slotting and firing a *Phù Bảo* in combat (Safety Latch, `pb_windup`, blood-essence ignition, GDScript/Python parity).
- `production/epics/m1-talismans/story-005-tribulation-multiwave-and-economy.md`: *Phù Bảo* 3-branch collector resale in `Market.sell()` and multi-wave Tribulation `run_pb_charges` death handling.
- `production/epics/m1-talismans/story-007-talisman-screen-workshop-ui.md`: Z7 `Confirm Seal` modal, Tab 3 Active Sealing Job panel, and Z5 sealing progress strip.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/crafting/talismans.gd`
- `src/gameplay/character/character.gd`
- `src/gameplay/character/stat_sheet.gd`
- `src/gameplay/economy/market.gd`
- `src/gameplay/session/game_session.gd`
- `tests/integration/crafting/phu_bao_sealing_and_save_test.gd` (new)

---

## QA Test Cases

*Written by `qa-lead` at story creation (`review_mode: full`). Implement in `tests/integration/crafting/phu_bao_sealing_and_save_test.gd`.*

- **AC-1**: Multi-season `seal_phu_bao` escrow, live `Drawn` stats, purse math, & `Sealing Exhaustion`
  - Given: Core Formation (`tier 2, L = 6`) player with `10,000` LT, `talisman_power_pct = +20`, a 30-unit R3 material stack (`60` LT each), known T2 *Phù Bảo* pattern, and a direct-hit Fire sword art (`c_art = 3.5`).
  - When: Starting `multi_begin("seal_phu_bao", ...)`, stepping Tick 1, mutating `talisman_power_pct` to `+40`, and stepping Tick 2 to completion (tested on both forced-success and forced-fail `calligrapher` seeds).
  - Then: Start splits `20` units (`reserved: true`) leaving `10` free; `c.linh_thach` drops `10,000 -> 2,125` with `reserved_ink = 7,875` (`ΔM == 0`); Tick 2 resolves with live `sealed_l4_pts == 18`; success leaves `2,125` LT, creates 1 non-merging `rarity 4, 3/3, V_q0 6,300` *Phù Bảo*, and sets `Sealing Exhaustion = 4` full seasons (`-30%` `cultivation_speed_pct`); `calligrapher` failure burns `3,938` LT once, leaves `6,062` LT, awards `75` XP, and sets `Sealing Exhaustion = 2` full seasons.
  - Edge cases: Auto-upkeep during Tick 1 cannot dip into `reserved_ink`; attempting a second seal while `Sealing Exhaustion > 0` is refused.

- **AC-2**: Excluded-art whitelist, final-tick `pending_resolution` `Continue`, & voluntary cancel
  - Given: Player attempting to seal each excluded art category (pure `over_time`, `soul`, `ward`, `heal`, `escape`, `body_cost_share > 0`, `source: talisman`, etc.), plus an active T2 sealing paused by a non-fatal blocking event at the final tick (`seasons_remaining = 0, pending_resolution = true`).
  - When: Testing every excluded art refusal, then testing both `Continue` and `Cancel Sealing` (both attached `multi_end({cancel_sealing: true})` and detached post-reload `cancel_sealing_job()`).
  - Then: Every excluded art is refused (`0` spend/seasons); `Market.sell` refuses the `reserved: true` 20-unit record while allowing sale of the `10` free units; `Continue` at `pending_resolution == true` resolves `Drawn` with `0` extra seasons (`2` total); `Cancel` restores `7,875` LT onto both `p_rec["linh_thach"]` and `player.linh_thach`, re-merges `20 + 10 -> 30`, clears `sealing_job = null`, burns `0` ink, and adds `0` exhaustion.
  - Edge cases: Cancelling on `pending_resolution == true` aborts BEFORE `Drawn` so no *Phù Bảo* is produced and `0` ink burns.

- **AC-3**: `W1` root death-cleanup hook ordering before `_settle_player_purse` & `db.items_on_death`
  - Given: Active T2 sealing (`2,125` unescrowed LT, `reserved_ink = 7,875`, `20` reserved R3 units + `10` free R3 units) with a designated estate heir.
  - When: Triggering player death across all three death paths: (a) mid-season death, (b) final-tick boundary death (`pending_resolution == true`), and (c) death inside a blocking event `choose()`.
  - Then: On every path, `reserved_ink` (`7,875`) restores onto BOTH `p_rec["linh_thach"]` and live `player.linh_thach` strictly BEFORE `_settle_player_purse` runs (estate purse settlement observes full `10,000` LT, `ΔM == 0, gap == 0`), `reserved_items` unflag and re-merge (`qty = 30`) strictly BEFORE `db.items_on_death` runs, `sealing_job == null`, `0` ink burned, and `0` `Sealing Exhaustion`.
  - Edge cases: Death with no estate heir (commons/killer settlement) still preserves Formula H `gap == 0` with zero leaked `reserved_ink`.

- **AC-4**: `SAVE_VERSION = 3` round-trip, non-cancelling `to_dict()`, orphan sanitizer, & legacy migration
  - Given: (a) Paused `sealing_job` (`seasons_remaining = 1, pending_resolution = false`), (b) final-boundary paused `sealing_job` (`seasons_remaining = 0, pending_resolution = true`), (c) corrupted save with `sealing_job = null`, stray `reserved: true` item, and stray `reserved_ink = 500`, and (d) legacy pre-redesign save with `hoa_cau (4)`, `kim_cuong (3)`, `than_hanh (2)`, `pha_canh (1)`.
  - When: Round-tripping through `to_dict()` -> `JSON.stringify(..., true)` -> `load_dict()`, then resuming `Continue` on (a) and (b).
  - Then: (a) and (b) retain all 8 `sealing_job` fields intact across `to_dict()`/`multi_end()` and resume/finish cleanly (`0` extra seasons on (b)); (c) orphan sanitizer restores `500` LT (`gap == 0`) and unflags/re-merges stray reserved items; (d) migrates `hoa_cau`/`kim_cuong` to `tier 0`, `than_hanh` to `tier 1`, `pha_canh` to `tier 2`, defaults missing keys, and preserves exact `owned_qty`.
  - Edge cases: `SAVE_VERSION` remains `3`; saving does not mutate live `sealing_job` or `rng.state`.

---

## Test Evidence

**Story Type**: Integration
**Required evidence**:
- Integration: `tests/integration/crafting/phu_bao_sealing_and_save_test.gd` — must exist and pass under gdUnit4.

**Status**: [x] Verified under GdUnit4 (Godot 4.7.1, 2026-12-01 — 35/35 tests passing, 0 errors, 0 failures, 0 orphans across all 5 targeted suites):
- `tests/integration/crafting/phu_bao_sealing_and_save_test.gd`: **4/4 PASSED** (0 errors, 0 failures, 0 orphans)
- `tests/unit/crafting/talisman_crafting_engine_test.gd`: **8/8 PASSED** (0 errors, 0 failures, 0 orphans)
- `tests/unit/session/save_load_hardening_test.gd`: **9/9 PASSED** (0 errors, 0 failures, 0 orphans)
- `tests/integration/beasts/succession_and_save_roundtrip_test.gd`: **6/6 PASSED** (0 errors, 0 failures, 0 orphans)
- `tests/unit/economy/market_shop_test.gd`: **8/8 PASSED** (0 errors, 0 failures, 0 orphans)

---

## Dependencies

- Depends on: `production/epics/m1-talismans/story-002-slip-crafting-engine-and-ledger.md`
- Unlocks: `production/epics/m1-talismans/story-005-tribulation-multiwave-and-economy.md`, `production/epics/m1-talismans/story-007-talisman-screen-workshop-ui.md`
