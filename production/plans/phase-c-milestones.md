# Phase C Bounded Staging Plan (M0–M3)

> **Status:** Active Staging Plan (closes `production/gate-checks/gate-technical-setup-2026-11-29.md` Risk #4 ahead of `/gate-check` `Technical Setup → Pre-Production` and `/create-epics`)
> **Created:** 2026-11-30
> **Target Team / Cadence:** `team.size: small` · `workflow: standard` · Godot 4.7.1 / GDScript
> **Authoritative Sources:** `production/todo.md`, `production/gate-checks/gate-technical-setup-2026-11-29.md`, `design/gdd/gdd-cross-review-2026-11-29.md`, `docs/architecture/architecture-review-2026-11-29.md`, `docs/architecture/architecture.md`, `docs/architecture/control-manifest.md`

---

## 1. Purpose & Staging Strategy

Following the 2026-11-29 Systems Design closeout (`47/47` system GDDs, `0` cross-GDD blockers, `14/14` Accepted ADRs), the remaining Phase C work spans core hardening, four redesigned craft/economy systems, four major progression/guidance/achievement systems, localization, audio integration, and `#39` The Way (*Đạo*). Executing all of Phase C as a single unbounded sprint would overload a small team and create cross-system churn (e.g., regenerating `cast_ratings.json` or extracting `.po` strings before craft/progression schemas settle).

This plan partitions Phase C into **four strictly bounded milestones (`M0` → `M1` → `M2` → `M3`)** so every milestone has:
1. A clean dependency chain (Foundation & Perf → Crafts/Economy & Macro Sinks → Progression/NPC Builds/Guidance → Localization/Audio/Scoped Alpha `#39`),
2. Explicit ownership of all 10 Scenario Warnings (`W1–W10`) from `design/gdd/gdd-cross-review-2026-11-29.md`,
3. Concrete entry gates, exit criteria, and verification suites (automated tests + headless balance probes + retained UI screenshots per `AGENTS.md`), and
4. Explicit non-goals and Phase D deferrals to prevent scope creep.

### Cross-Milestone Overview

| Milestone | Theme | Primary Systems | Owned `W1–W10` | Target Gate / Outcome |
|---|---|---|---|---|
| **M0** *(closing now)* | Technical Setup, Foundation P0s, Perf & Calibration | `#1–5`, `#22`, `#28`, `#33`, `#36`, `#44`, UI Compliance, CI | `W5`, `W7` | `/gate-check` `Technical Setup → Pre-Production` + `/create-epics` |
| **M1** | Craft & Economy Redesigns + Locked Ruling A3 Sinks | `#16`, `#18`, `#19` (incl. insects), `#20` (21st table), `#43` A3 Sinks + 4 UX specs | `W1`, `W3`, `W4` | All 4 craft/market systems live + `world_sim.gd` inside `AC-RE-37` |
| **M2** | Progression, NPC Builds, Achievements & Guidance | `#24` (B1–B4 + `cast_ratings.json`), `#11`, `#32`, `#35`, side-tree tab, 4 `#10` Effects + UX specs | `W2`, `W6` | Full playable Vertical Slice / Feature-Complete Pre-Alpha (`1,769/1,769` cast hits) |
| **M3** | Localization, Audio & Scoped Alpha `#39` The Way | `#34` (L1–L4), `#38` Audio *(separate thread)*, scoped `#39` The Way (10–15 flagship Ways + `TR-dao-001` ADR) | `W8`, `W9`, `W10` | **Alpha Milestone** (localized `vi`/`en`, audio-wired, end-to-end Way loop proven) |
| **Phase D** *(deferred)* | Art Integration, Post-Alpha Content Waves & Release Polish | Remaining 21 beast portraits, ~79–84 remaining `#39` Ways, `zh_CN`/`zh_TW` passes, optional multi-fighter/hot-loop, release checklists | — | Beta / Release Candidate |

---

## 2. Milestone 0 (M0) — Technical Setup, Core/Plumbing P0s, Perf & Calibration *(Closing Now)*

### Scope & Systems
- **Architecture & Governance *(Done 2026-11-29)*:** 14/14 Accepted ADRs (`ADR-0001`–`0014`, 0 cycles), `architecture.md` v2, `[preset.1] "Windows Desktop"` export (`export_presets.cfg`), empirical Godot 4.7.1 API & release-export probes, `/architecture-review` (`CONCERNS`, 0 blockers, `30/32` active TRs), and `/create-control-manifest` (`control-manifest.md`).
- **Track 2A — Foundation Hardening *(Done 2026-11-30, 1,697 tests)*:** `src/core/text_norm.gd` (`TextNorm`), `#1` Config (`DataRegistry`/`GameData` `ADR-0012` recursive `freeze()`, `schema_version`, atomic `data.bin`), `#2` Sim Core (`RngUtils`/`Breakdown`/string-embedded `game_seed`), and `#3` `WorldDB` (8 P0 fixes, `prune_events()`, `WorldDB.fold() -> TextNorm.fold()`).
- **Track 2B — Export Bootstrap, Save/Load & UI Compliance *(Done 2026-11-30, 1,749 tests)*:** `ADR-0003` D13a release-export worker bootstrap (`src/app/bootstrap.tscn`/`.gd`, `-- --rating-worker`, `TTD_RATING_WORKER=1`), `#5` Save/Load (`AtomicFileStore` `<dst>.swap`, `.corrupt.<ts>.bak` + `take_notice()`, `SaveStore.delete()`, `64 MiB` cap, pre-mutation `w_meta` gates, 64-bit string seeds, mid-season `rating_current`, OS-entropy `playthrough_id`, `"ended"` read-only mode, `ADR-0007` 4-key `"frontend"`, rolling autosave, unified `_is_test_run()`), and `ADR-0006`/`0012` UI compliance (`ui_frontend_rule_test.gd`, `GameQuery` cleanup, `FileAccess` bypass removal, `MapScreen` fail-fast guard, `TurnController` hardening).
- **Track 2C — Time/Turn, Harness & Terminal *(Done 2026-11-30, 1,774 tests)*:** `#4` Time & Turn P0 fixes, `#33` Balance Harness Option B, `#36` Debug Terminal Option C+A.
- **Track 2D & Track 3 *(Closing now)*:**
  - `WorldTicker` profiling & optimization from `~459 ms` baseline down to **`<= 150 ms` mean / `<= 250 ms` p99** at `>= 5,000` cultivators (`ADR-0014`, `TR-world-002`) + S11 compaction & remaining P0 plumbing (`W5`, `W7`).
  - **Locked Ruling A4 Calibration:** `NS → DT` Elo anchor step investigation (`power-rankings.md` OQ 10) + post-Đạo-Đồ Heavenly Tribulation (`#22`) boss/pool lint re-simulation via Balance Harness.
  - **Track 3 Doc Hygiene, `W1–W10` Ownership, `systems-index.md` Sync & M1–M3 Plan *(this plan)*** closing Risks #1 and #4.
  - **CI Setup (`/test-setup`):** `.github/workflows/tests.yml` (required pre-gate item flagged in `architecture-review-2026-11-29.md:250`).

### Pre-Requisites / Entry Gate
- `production/gate-checks/gate-technical-setup-2026-11-29.md` (`Systems Design → Technical Setup`, `CONCERNS`, 0 blockers; Risks #1–#4 accepted by user on `2026-11-29`).

### Key ADRs & GDDs
- **ADRs:** `ADR-0001` through `ADR-0014` + `docs/architecture/control-manifest.md`.
- **GDDs:** `data-driven-config.md` (`#1`), `deterministic-sim-core.md` (`#2`), `world-database.md` (`#3`), `time-and-turn.md` (`#4`), `save-load.md` (`#5`), `thien-kiep.md` (`#22`), `living-world-tick.md` (`#28`), `balance-harness.md` (`#33`), `debug-terminal.md` (`#36`), `power-rankings.md` (`#44`).

### Owned `W1–W10` Warnings Resolved in M0
| ID | Owner | Resolution Scope |
|---|---|---|
| **W5** | `lead-programmer` (+ `economy-designer`) | Document and enforce exact `_yearly()` vs. `MoneyLedger.open_season()` ledger-season boundary (`AC-RE-07` seasonal sink attribution for Spring stipends/formations vs. Step 13b companion tick) before M1 sinks land. |
| **W7** | `gameplay-programmer` | Enforce `event.people.has(player_id)`, prior player life IDs (`Codex` Lives / `last_death`), and `session.past_ties` IDs in S11 compaction / `WorldDB.prune_events()` allow-list across the 16-year rebirth gap. |

### Exit Criteria & Verification Suite
1. **Automated Tests:** Full parallel GdUnit4 suite (`tools/run-tests-parallel.sh`) `100%` passing (`>= 1,774` cases, 0 skipped/disabled) + Python combat/world/lint/parity suite green.
2. **Release Export Smoke:** `[preset.1] "Windows Desktop"` (`build/windows/TenThousandDaos.console.exe`) headless smoke boot with **ratings ON** exits `0` with `0` leftover worker processes (`ADR-0003` D13a).
3. **Performance Gate (`ADR-0014`):** Release-export `WorldTicker.tick()` meets `<= 150 ms` mean / `<= 250 ms` p99 over 400 seasons at `>= 5,000` cultivators (or formal user fallback ruling per `ADR-0014:160`), with retained profile report in `production/qa/evidence/tech-setup/`.
4. **Locked Ruling A4 Evidence:** Retained Balance Harness calibration logs for `NS → DT` Elo anchors and `#22` post-Đạo-Đồ Tribulation boss/pool lints.
5. **Hygiene & CI:** `registry.sh validate` returns `0` errors; `.github/workflows/tests.yml` present and valid; `W1–W10` 100% owned; `systems-index.md` Priority Tiers & reciprocal echoes synced.
6. **Gate Sign-Off:** `/gate-check` (`Technical Setup → Pre-Production`) achieves `PASS` or `CONCERNS` (`0` blockers), unlocking `/create-epics`.

### Explicit Non-Goals / Deferrals from M0
- Do **not** start M1 craft/market gameplay rewrites (`#16`, `#18`, `#19`, `#20`) or M2/M3 feature work before M0 exits.
- Do **not** run Locked Ruling A3 macro `world_sim.gd` sink tuning in M0 (must wait until M1 wires `#16`/`#18`/`#19`/`#20` sinks).
- Do **not** touch `design/audio/`, `prototypes/audio/`, or `assets/portraits/` (owned by separate audio/art threads).

---

## 3. Milestone 1 (M1) — Craft & Economy Redesigns + Locked Ruling A3 Sinks

### Scope & Systems
1. **Phase 4 UX Specs (`/ux-design` + `/ux-review`):**
   - `design/ux/refining-window.md` (`#16` Artifact Refining)
   - `design/ux/talisman-screen.md` (`#18` Talismans)
   - `design/ux/beasts-window.md` (`#19` Spirit Beasts & Spirit Insects)
   - `design/ux/market-window.md` (`#20` Two-Tier Market & Periodic Auctions)
2. **`#16` Artifact Refining (`design/gdd/artifact-refining.md`):**
   - Replace early stub with full forging, upgrading, Natal Treasure attunement & `Step 9b` seasonal nourishment, Master Refiner Commission (including `W4` embargo/hostile-sect refusal gates per `market.md:47`), and Cap `#3` `+1` extra slot keyed on `c.natal_item_id != ""` (`W4`).
   - Route craft fuel/commission burns cleanly through `MoneyLedger.player_pay(..., "burn_craft")`.
3. **`#18` Talismans (`design/gdd/talismans.md`):**
   - Replace 4-entry stub with full slip crafting, *Phù Bảo* stepped sealing (`seal_phu_bao` in `time-and-turn.md` Rules 3 & 7, `to_dict()` non-cancelling `sealing_job` invariant), combat integration, and opt-in travel departure toggles (`suc_dia`, `an_than`).
   - Add the **8 R2–R4 prerequisite materials** to `assets/data/items_materials.json` and `assets/data/map_resources.json` with verified Continent 11 `S_own > 0` regional sourcing.
   - Implement `W1` (`reserved_ink` restoration on death to both `p_rec["linh_thach"]` and live `player.linh_thach` before `_settle_player_purse`; `run_pb_charges` tracking across multi-wave tribulations deducted strictly before `_end_life()` / `db.items_on_death`).
4. **`#19` Spirit Beasts & Spirit Insects (`design/gdd/spirit-beasts.md`):**
   - Complete Spirit Beast v2 runtime (`creatures_linh_thu.json` v2, pre-L67 player-beast skip in `WorldTicker`, `beast_lifespan`, `Step 13b` player companion tick, conserved `BeastKeeper.npc_season()` in S6 after S2 `old_age_death`, `npc_death()` beast release & dead-beast erasure, Continue-mode `"succession"` companion holding per B2).
   - Build **Spirit Insects (*Linh Trùng*)** (`creatures_linh_trung.json`, colonies, upkeep, breeding/swarm combat integration).
5. **`#20` Two-Tier Market & Periodic Auctions (`design/gdd/market.md`):**
   - Add the **21st `WorldDB` table** (`"auctions": "c"`), Great-Seat & regional periodic auctions (`S_abs == fire_season` `"open"` transition, end-of-`T` `GameSession._pass_season` auto-resolve via `MoneyLedger.new(db, player)` strictly before `season += 1`/`ticker.tick()`, `T−4..T−1` Great-Seat `s_spend` saving pause, `T−2` `SeasonBatch` `"m"` mirror wave outside `budget`/`panel_budget`, `MarketAuctions.on_person_death` before `estate_at_death`, Place Claim Box `"claim:<place_id>:<person_id>"`).
   - Implement Tier-2 Barter, Rule 18 `shelf_protected` par manuals, and `w_meta["par_manual_ids"]`.
6. **Locked Ruling A3 Macro Economy Sink Calibration (`regional-economy-trade.md` OQ 19):**
   - Define and wire one unified `_workshop_fuel()` execution order (`W3`, `alchemy → artifact → talisman` or pro-rata burn per `"pool:<sect_id>"`) inside `WorldMoney.season()` after `_baskets`.
   - Run 400-season `tools/balance/world_sim.gd` calibration after `#16`/`#18`/`#19`/`#20`/`#47`/`#48` sinks are wired to bring the empirical `+58k–63k LT/season` surplus inside **`AC-RE-37` (`−2%` to `+5%/year`)** while proving Formula H `|gap| == 0`.

### Pre-Requisites / Entry Gate
- M0 fully closed (`/gate-check` `Technical Setup → Pre-Production` passed; `WorldTicker <= 150 ms`; `W5` ledger boundary & `W7` S11 allow-list in place; `/create-epics` M1 epic decomposed into stories).

### Key ADRs & GDDs
- **ADRs:** `ADR-0001`, `ADR-0002`, `ADR-0003` (`"m"` mirror wave), `ADR-0006`, `ADR-0008`, `ADR-0011` (`SAVE_VERSION = 3` additive defaults & 21st table `"auctions"`), `ADR-0012`, `ADR-0013`, `ADR-0014`.
- **GDDs:** `artifact-refining.md` (`#16`), `talismans.md` (`#18`), `spirit-beasts.md` (`#19`), `market.md` (`#20`), `regional-economy-trade.md` (`#43`), `trade-goods.md` (`#45`), `cave-abode.md` (`#47`), `time-and-turn.md` (`#4`).

### Owned `W1–W10` Warnings Resolved in M1
| ID | Owner | Resolution Scope |
|---|---|---|
| **W1** | `gameplay-programmer` (+ `economy-designer`) | Restore `reserved_ink` onto both `p_rec["linh_thach"]` and live `player.linh_thach` before `_settle_player_purse`, and track `run_pb_charges` across multi-wave tribulations (deducting before `_end_life()` / `db.items_on_death`). |
| **W3** | `economy-designer` & `gameplay-programmer` | Lock and implement one unified `_workshop_fuel()` execution order (`alchemy → artifact → talisman` or pro-rata burn per `"pool:<sect_id>"`) inside `WorldMoney.season()` after `_baskets`. |
| **W4** | `economy-designer` & `gameplay-programmer` | Add `market.md:47` embargo/hostile-sect refusal gates to Master Refiner Commission (`artifact-refining.md:82`), and key Cap `#3` `+1` extra slot strictly on `c.natal_item_id != ""` (never `not c.natal_paused`). |

### Exit Criteria & Verification Suite
1. **UX Sign-Off:** All 4 M1 UX specs (`refining-window.md`, `talisman-screen.md`, `beasts-window.md`, `market-window.md`) achieve `APPROVED` under `/ux-review`.
2. **Feature AC Coverage:** Automated GdUnit4 unit & integration tests passing for `#16` (`20/20` ACs), `#18` (`19/19` ACs + 8 R2–R4 materials `S_own > 0` check), `#19` (`28/28` ACs), and `#20` (`30/30` ACs + 21-table save round-trip under `SAVE_VERSION = 3`).
3. **Economy Conservation & A3 Calibration:** Random property test verifies Formula H `|gap| == 0` across crafts, auctions, upkeep, and deaths (`property-test-conservation-fixes.md`); `world_sim.gd` 400-season probe passes `AC-RE-37` (`−2%` to `+5%/year`) with retained evidence in `production/qa/evidence/balance/`.
4. **Performance Guard:** Release-export `WorldTicker.tick()` re-verified `<= 150 ms` mean / `<= 250 ms` p99 with S6 `BeastKeeper.npc_season()`, S7 auction/workshop sinks, and S10 `"m"` mirror wave active.
5. **Run-and-Observe UI Evidence:** Retained screenshots for Refining, Talisman, Beasts/Insects, and Market/Auction windows in `production/qa/evidence/`.

### Explicit Non-Goals / Deferrals from M1
- NPC combat loadouts (`#17` diagrams, `#18` talisman pouches, `#19` bounded procedural companions `80/40`), NPC lazy Natal (`#24` B2), and `cast_ratings.json` regeneration belong strictly to **M2** so M2 regenerates `cast_ratings.json` once on final schemas.
- `#35` fight-odds talisman caution chip (`W6`) and `#16`/`#19`/`#20` Advisor alerts belong to **M2**.
- Spirit Beast portrait painting stays in **Phase D** (separate art session; UI displays `PlaceholderArt`).
- Full `.po`/overlay localization stays in **M3** (M1 UI uses clean string boundaries ready for M3 extraction).

---

## 4. Milestone 2 (M2) — Progression, NPC Builds, Achievements & Guidance

### Scope & Systems
1. **UX Specs & Updates (`/ux-design` + `/ux-review`):**
   - Author `design/ux/birth-creation.md` (`#11` Destiny Perk selection & birth flow) and `design/ux/codex-achievements-book.md` (`#32` synthetic 11th *Thiên Thư* tab & unlock toasts).
   - Update `design/ux/abode-screen.md`, `design/ux/fight-preparation.md`, `design/ux/game-menu.md`, and `design/ux/hud.md` for `#35` Guidance Layer redesigns.
2. **`#24` NPC Build Generation (Phases B1–B4) + `cast_ratings.json` Regeneration (`design/gdd/npc-builds.md`):**
   - **Phase B1:** tree-before-equip ordering, `1,312` Tier-C `thien_phu` deterministic backfill, `rich_family_upbringings` / `<seed>:cast_fate:<key>`, Chaos/`purity_mult`/step-cap/`npc: false`/Cap `#16/#17` fixes, `on_stage_up` / `on_breakthrough` selective in-place write-back (`#13` OQ `#30` held-gear set equip, OQ `#26` uncapped Rule 11 slots, `bound: true` baseline manuals), `RatingService` world duel F7 routing, `c.traits` retirement, 5 externalized constants.
   - **Phase B2:** two-field lazy Natal (`natal_base_seasons`, `natal_anchor_season`, `BuildGenerator.sync_natal_pause()` on S8/S8b/S9/`try_equip_acquired`), 6-skill `_train_skills()` + `16/16` beast-owner `ngu_thu` backfill, `scripture_pavilion` worldgen & pre-stub `_intake` ordering, `sects.md` Rule 20b `lineage`/`tree_route`, QR 2-piece set 1-worn/2nd-held.
   - **Phase B3:** unified `BuildGenerator.try_equip_acquired` (`#20` Rule 11 swap, `#30` Rule 9 & Rule 18 bans) + Option A standalone `c.is_beast` `FighterCompiler` branch (GDScript/Python parity).
   - **Phase B4:** flag-gated `#17` `person.diagram` (`<= 25%` `diagram_share_max` census gate), `#18` `talisman_pouch` (real fights only), `#19` bounded procedural companions (`80/40`, `npc_companions_enabled`), and offline regeneration of **`assets/data/cast_ratings.json`** (`1,769 / 1,769` hits, `AC-PR-58`).
3. **`#11` Progression Edges (Phases B1–B3, `design/gdd/progression-edges.md`):**
   - `PE-B01..PE-B07` + Q1–Q4: reload-safe `pending_perk_offer` / `commit_perk()` + `pending_blocker()` `"perk_pick"`, unified `StatSheet.build()` protagonist gate bonus + `KIND_PERK` Breakdown, `Talismans.apply_for_check` breakthrough retirement, 3-channel `co_duyen_pct`, grant-time `co_duyen_used`, `2`-season cooldown, `45/40/15` re-weight + `co_duyen_ngo_dao`, authored `p.fates` override, lightweight NPC `tho_nguyen`, consistent `db` passing, Cap `#6 = 0.03`.
4. **`#32` Achievements (Phases B1–B3, `design/gdd/achievements.md`):**
   - `AC-B01..AC-B09` + Q1–Q2: `GameSession` & `MapScreen` `AchievementStore` wiring (`--achievements-file` / `--windowed-run` isolation), `40`-badge `6`-category strict badge-only `meta_achievements.json`, sibling hooks across `#16`/`#18`/`#19`/`#20`, synthetic 11th *Thiên Thư* `CodexWindow` tab, HUD unlock toast (semantic keys & covered badge icon — no literal `★` tofu), Season Summary echo, startup quarantine banner.
5. **`#35` Guidance Layer (Phases B1–B4, `design/gdd/guidance-layer.md`):**
   - `GL-B01..GL-B09` + Q3–Q4: full `#8` Plant Plan (`B_remaining`, staggered schedule, `seed_rarity_by_realm`, open-home-market check, atomic `GameSession.apply_plant_plan()` — **`W2`**); Q4a Foreseen `24`-trial vs. Ambush/Blind `#44` qualitative bands + `EventResolver.fight_odds(..., opts)` + Ambush/Blind *Phù Bảo*/`talisman_pouch` caution chip (**`W6`**) + retire `CombatPower.duel`; Q4b dual Foreseen/Ambush diagram presets; `#16`/`#19`/`#20` Advisor alerts; Focus Previews & Risk Bands; `2`-season Z5 escalation; Q3b Paradox/PoE contextual onboarding hints + `retreat_until_ripe()` & Z1a top-`4` alert cap (addressing Cross-Review Phase 3 Warning #1) + `game-concept.md:276` onboarding amendment.
6. **Remaining `#10` Đạo Đồ & Combat UI Polish:**
   - **Side-tree tab** for cultivation techniques & items.
   - Implement the **4 pending out-of-fight Đạo Đồ Effects** (`effects.md`, `dao-do.md`).

### Pre-Requisites / Entry Gate
- M1 closed (`#16` `natal_item_id`, `#18` talismans/pouch, `#19` `creatures_linh_thu.json` v2 & insects, `#20` Stage-2 Market hooks, and A3 `world_sim.gd` sinks all live and green).

### Key ADRs & GDDs
- **ADRs:** `ADR-0001`, `ADR-0002`, `ADR-0003`, `ADR-0004`, `ADR-0005` (tooltips & AccessKit), `ADR-0006`, `ADR-0007`, `ADR-0011`, `ADR-0013`, `ADR-0014`.
- **GDDs:** `npc-builds.md` (`#24`), `progression-edges.md` (`#11`), `achievements.md` (`#32`), `guidance-layer.md` (`#35`), `dao-do.md` (`#10`), `effects.md` (`#41`), `power-rankings.md` (`#44`), `time-and-turn.md` (`#4`).

### Owned `W1–W10` Warnings Resolved in M2
| ID | Owner | Resolution Scope |
|---|---|---|
| **W2** | `gameplay-programmer` (+ `ux-designer`) | Add `seed_rarity_by_realm` and open-home-market checks to `Advisor.plant_plan()`, and register `GameSession.apply_plant_plan()` in `time-and-turn.md` Rules 2 & 3 with atomic pre-validation before mutating plots. |
| **W6** | `gameplay-programmer` & `ui-programmer` | Extend `EventResolver.fight_odds(..., opts)` to accept optional `prep_offense_id`, `prep_defense_id`, and `phu_bao_armed: bool`, and display a non-spoiler qualitative caution chip on Ambush/Blind previews when an enemy carries a known *Phù Bảo* or `talisman_pouch`. |

### Exit Criteria & Verification Suite
1. **UX Sign-Off:** `birth-creation.md`, `codex-achievements-book.md`, and `#35` spec updates `APPROVED` under `/ux-review`.
2. **Feature AC Coverage:** Automated GdUnit4 + Python parity suites green across `#24` (`AC-NB-01..24`), `#11` (`PE-B01..07`), `#32` (`AC-B01..09`), `#35` (`GL-B01..09`), and the 4 out-of-fight Đạo Đồ Effects.
3. **Cast Ratings & Census Gate:** `export_cast_ratings.gd --check` passes **`1,769 / 1,769` hits** (`AC-PR-58`); Balance Harness census confirms `#17` `diagram_share_max <= 0.25`, `#44` anchor/clipping health, and stratified `n_base = 1..5` `autoplay.gd` macro progression targets (addressing Phase 3 Warning #6).
4. **Desktop Visual & Tooltip Gate (`ADR-0005`):** Visible-window release-export tooltip demo verified at `1280×720` and `1920×1080`, plus retained screenshots for Birth Creation, Codex Achievements tab + HUD toast, Fight Preparation (Foreseen vs. Ambush/Blind caution chip), and Side-Tree tab in `production/qa/evidence/`.
5. **Performance Guard:** `WorldTicker.tick()` remains `<= 150 ms` mean / `<= 250 ms` p99 with `sync_natal_pause()`, dynamic NPC stage-up/breakthrough, and bounded companions enabled.

### Explicit Non-Goals / Deferrals from M2
- Multi-locale `.po` catalogs, Tier-2 overlays, live locale switching (`W8`/`W9`/`W10`), and CJK font subsets stay in **M3** (M2 ensures all new `#32`/`#35` UI uses `Loc.t()`-ready semantic keys and covered badge icons per B12).
- `#38` Audio integration and `#39` The Way stay in **M3**.
- Optional `#47` Cave Abode pre-breakthrough grade-cost cliff / `#15` T2–T4 repeatable pills / `tán tu` niche / veteran `K_new` tuning (Cross-Review Phase 3 Warnings #2–#5) are triaged as low-priority balance polish after M2 macro census data is collected.

---

## 5. Milestone 3 (M3) — Localization, Audio & Scoped Alpha `#39` The Way

### Scope & Systems
1. **`#34` Localization & Hán-Việt Glossary (Phases L1–L4, `design/gdd/localization.md`, `ADR-0010`):**
   - **Phase L1:** `Loc` & `LocaleFormat` root-constructed & DI-injected (zero autoloads), `l10n_config.json` & `glossary.json` SSOT, `#1` OQ `#4` display helpers & `#2` `Breakdown._fmt` migration, `W9` deterministic short-hash suffix in `TextNorm.safe_slot_stem()` when non-ASCII non-Vietnamese text (e.g., CJK) would collapse to `"save"`.
   - **Phase L2:** `ui_hud.json:7` `100 → 112` sync, Tier-1 `.po` UI externalization (raw `.po`/`.mo` loaded via `ResourceLoader.load()`, `TranslationDomain`, `OptimizedTranslation` forbidden per `ADR-0010`), `en_PSEUDO` `+40%` expansion verification, `PlayerSettings.locale` live mid-save switch (`vi ↔ en`), `W8` typed `{year, season, realm_index, stage}` in `meta/<slot>.json` for `GameMenu` Load list re-render, and desktop AccessKit (NVDA/Narrator) + Telex/Unikey/EVKey IME + `Esc` focus checks (`ADR-0005`/`0010`).
   - **Phase L3:** Tier-2 JSON sidecar overlays (`assets/data/l10n/<locale>/`, strictly excluded from `DataRegistry._files` & `data.bin`), `meta_achievements` P0 overlay, `DialogueVoice` `address_table`, `#31` Quests frozen `(template_id, variant_idx, bound_params)`, and `W10` runtime `text_key` + typed `text_params` alongside fallback `text` on `WorldTicker` / `EventResolver` `db.log_event()` calls so `{history}` dialogue re-renders across locale switches.
   - **Phase L4:** `tools/l10n/` CI completeness + glyph/collision `C1–C10` + `1.40` line-height gates; verify `zh_CN`/`zh_TW` pipeline hook & subset CJK serif contract (full `zh` copy translation deferred to post-Alpha localization pass).
2. **`#38` Audio Integration *(External Dependency — Separate Audio Thread)*:**
   - Integrate finalized audio architecture, SFX/music buses, ambient biomes, combat cues, and UI clicks from the separate active audio thread (`design/audio/`, `prototypes/audio/`) once handed off.
   - Persist volume/mute controls in `PlayerSettings` (`user://settings.cfg`) and verify `area_mask` / bus isolation under Godot 4.7.1.
3. **Scoped Alpha Subset of `#39` The Way (*Đạo*, `design/gdd/dao.md`):**
   - **Mandatory Pre-Code ADR:** Author & ratify **`/architecture-decision the-way-94-way-graph-loader`** closing `TR-dao-001` (`architecture-review-2026-11-29.md:128–131, 243`) before writing `#39` code.
   - **Bounded Alpha Content Scope (10–15 Flagship Ways, ~150 nodes each):** Rather than blocking Alpha on authoring all 94 catalogue Ways (~14,000 nodes), M3 implements the complete data-driven loader (`dao.json`), Way selection/unlock UI, shared skill-point pool enforcement (`dao_node_cost = 2`, `dao_premium = 1.0` per Locked Ruling A1), save/load persistence (`SAVE_VERSION = 3` additive fields), and `FighterCompiler` / `RatingService` integration, populated with **10–15 flagship Ways** (the Sword pilot + at least 1 flagship Way per base element [Metal, Wood, Water, Fire, Earth] + key variant/utility/capstone archetypes). This proves the full `#39` mechanics, capstones, and build synergies at Alpha while keeping small-team schedule bounded.

### Pre-Requisites / Entry Gate
- M2 closed (UI layouts, Guidance keys, and `cast_ratings.json` baseline stable so `.po` extraction and Way integration do not churn against shifting schemas).
- Audio handoff ready from the separate audio thread (if audio lags, `#34` and scoped `#39` proceed independently and audio integrates cleanly as M3b).
- `TR-dao-001` ADR Accepted before `#39` code stories begin.

### Key ADRs & GDDs
- **ADRs:** `ADR-0010` (Localization & `TextNorm`), `ADR-0005` (AccessKit), `ADR-0011` (`meta/<slot>.json` & additive Way save fields), `ADR-0012` (Tier-2 overlay exclusion from `data.bin`), `ADR-0004` (Đạo Đồ shared-point contract), plus **NEW M3 ADR (`TR-dao-001`)**.
- **GDDs:** `localization.md` (`#34`), `dao.md` (`#39`), `dao-do.md` (`#10`), `save-load.md` (`#5`), `living-world-tick.md` (`#28`), `event-engine.md` (`#23`), `quests.md` (`#31`).

### Owned `W1–W10` Warnings Resolved in M3
| ID | Owner | Resolution Scope |
|---|---|---|
| **W8** | `gameplay-programmer` & `localization-lead` | Persist raw typed `{year, season, realm_index, stage}` in `meta/<slot>.json` alongside fallback display strings so `GameMenu` Load list re-renders cleanly on mid-save locale switches. |
| **W9** | `localization-lead` & `gameplay-programmer` | Append deterministic short hash suffix in `TextNorm.safe_slot_stem()` when non-ASCII non-Vietnamese text (e.g., CJK) would collapse to `"save"`, preventing `zh_CN`/`zh_TW` slot collisions. |
| **W10** | `gameplay-programmer` & `localization-lead` | Populate `text_key` + typed `text_params` alongside fallback `text` on runtime `WorldTicker` / `EventResolver` `db.log_event()` calls so News logs and `{history}` NPC dialogue re-render cleanly across locale switches. |

### Exit Criteria & Verification Suite
1. **Localization Gate (`#34`):** `tools/l10n/` CI suite passes (`0` missing keys in `vi`/`en`, `0` tofu glyphs, `C1–C10` glossary/collision rules green, `en_PSEUDO` `+40%` expansion screenshot check with `0` clipped labels); mid-save `vi ↔ en` live-switch integration test passes across HUD, `GameMenu` (`W8`), Codex/Achievements, News, Quests, and `{history}` dialogue (`W10`); `TextNorm.safe_slot_stem()` CJK collision test passes (`W9`).
2. **Desktop Accessibility & IME QA (`ADR-0005`/`0010`):** Retained Windows desktop QA evidence for NVDA/Narrator screen-reader announcements (`LIVE_POLITE` toasts + tooltips) and live Telex/Unikey/EVKey IME + `Esc` focus handling.
3. **Audio Gate (`#38`):** Audio integration passes headless + live smoke checks (0 missing audio resource/bus errors; volume & mute settings persist across restarts).
4. **Scoped `#39` The Way Gate:** `TR-dao-001` ADR Accepted; 10–15 flagship Ways pass schema validation, `dao_node_cost = 2` W/pt parity check (Locked Ruling A1), GDScript/Python combat parity for Way capstones, save/load round-trip, and retained UI screenshots.
5. **Alpha Regression & Registry Gate:** Full GdUnit4 + Python parity suites green; `registry.sh validate` returns `0` errors; release export `[preset.1] "Windows Desktop"` boots cleanly with `.po`/`.mo`, Tier-2 overlays, audio, and `dao.json` packaged.

### Explicit Non-Goals / Deferrals from M3 (→ Phase D / Post-Alpha)
- **Remaining ~79–84 of 94 `#39` Ways:** Drawn and added in post-Alpha content expansion waves using the M3 pipeline (never blocking Alpha).
- **Full `zh_CN` / `zh_TW` localization copy & subset CJK serif packaging:** Pipeline and `W9` slot safety verified in M3; full Chinese translation pass executes post-Alpha once English/Vietnamese text freezes.
- **Phase D Art Integration:** Remaining 21 Spirit Beast portraits (owned by parallel art session; never edit `assets/portraits/` outside art session) and art bible 7.9 deferred icon polish.
- **Optional Systems & Optimizations:**
  - Great Projects GDD & build (`production/plans/handoff-great-projects.md`),
  - Integer-keyed combat hot loop (`power-rankings.md` OQ 9) and `ADR-0001` GDExtension fallback (only if post-Effect release bench ever misses `50 ms` p95),
  - Multi-fighter combat for the 31 parked records (`design/world/depth/builds/postponed-2026-11-26.json`),
  - Linux / macOS release export presets,
  - `#29` LLM Game Master (remains **Parked 2026-11-15**),
  - Pre-release certification & store prep (`/release-checklist`, `/launch-checklist`).

---

## 6. Master Scenario Warnings (`W1–W10`) Traceability

Every cross-system Scenario Warning from `design/gdd/gdd-cross-review-2026-11-29.md` is owned and scheduled across M0–M3 (`0` unowned):

| Warning | Primary GDD(s) | Owner Role(s) | Target Milestone | Verification Hook |
|---|---|---|---|---|
| **W1** | `talismans.md` | `gameplay-programmer` (+ `economy-designer`) | **M1** | Unit test: death restores `reserved_ink` before `_settle_player_purse` & deducts `run_pb_charges` before `_end_life()` |
| **W2** | `guidance-layer.md`, `time-and-turn.md` | `gameplay-programmer` (+ `ux-designer`) | **M2** | Unit/integration test: `Advisor.plant_plan()` realm-rarity & open-market gates + atomic `apply_plant_plan()` |
| **W3** | `regional-economy-trade.md` (`#15/#16/#18`) | `economy-designer` & `gameplay-programmer` | **M1** | Deterministic `WorldMoney.season()` `_workshop_fuel()` test + Formula H `|gap| == 0` property test |
| **W4** | `artifact-refining.md` | `economy-designer` & `gameplay-programmer` | **M1** | Unit test: embargo/hostile-sect commission refusal + Cap `#3` keyed on `c.natal_item_id != ""` |
| **W5** | `time-and-turn.md` | `lead-programmer` (+ `economy-designer`) | **M0** | Spec & ledger boundary test verifying `_yearly()` vs. `MoneyLedger.open_season()` (`AC-RE-07`) |
| **W6** | `guidance-layer.md` | `gameplay-programmer` & `ui-programmer` | **M2** | Unit + UI screenshot test: `fight_odds(..., opts)` + Ambush/Blind *Phù Bảo*/pouch caution chip |
| **W7** | `living-world-tick.md`, `world-database.md` | `gameplay-programmer` | **M0** | Integration test: 16-year rebirth gap preserves `event.people.has(player_id)`, prior lives & `past_ties` |
| **W8** | `save-load.md` | `gameplay-programmer` & `localization-lead` | **M3** | Integration test: `meta/<slot>.json` typed `{year, season, realm_index, stage}` re-renders on live locale switch |
| **W9** | `localization.md` | `localization-lead` & `gameplay-programmer` | **M3** | Unit test: distinct CJK slot names produce distinct deterministic hash-suffixed stems in `TextNorm.safe_slot_stem()` |
| **W10** | `living-world-tick.md`, `event-engine.md` | `gameplay-programmer` & `localization-lead` | **M3** | Integration test: runtime `db.log_event()` `text_key`/`text_params` re-render News & `{history}` across `vi ↔ en` |

---

## 7. Gate Progression & `/create-epics` Handoff

1. **Close M0 (Now):** Complete Track 2D (`WorldTicker <= 150 ms` + `W5`/`W7`), Locked Ruling A4 calibration, and `/test-setup` (`.github/workflows/tests.yml`).
2. **Run `/gate-check` (`Technical Setup → Pre-Production`):** Verify all 4 accepted risks from `gate-technical-setup-2026-11-29.md` are closed (Risk #1 hygiene/`systems-index.md`, Risk #2 `WorldTicker` + `commands.build` + 4.7.1 probes, Risk #3 14 ADRs + P0s + A4 + `W1–W10` owners, Risk #4 this M1–M3 staging plan).
3. **Run `/create-epics`:** Partition Pre-Production/Production epics cleanly along this plan's milestone boundaries (`EPIC-M1-*` Craft/Economy + A3 Sinks, `EPIC-M2-*` Progression/NPC Builds/Achievements/Guidance, `EPIC-M3-*` Localization/Audio/Scoped Alpha `#39` The Way) and never pull Phase D deferrals into M1–M3 sprints.
