## Cross-GDD Review Report
Date: 2026-11-29
GDDs Reviewed: 47 of 47 present (+ [systems-index.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/systems-index.md), [game-concept.md](file:///C:/Users/xphuo/IdeaProjects/my-game/design/gdd/game-concept.md), and [entities.yaml](file:///C:/Users/xphuo/IdeaProjects/my-game/design/registry/entities.yaml))
Not read: none *(excluded 4 non-system files under `design/gdd/`: `game-concept.md` [used as Pillar/Anti-Pillar anchor], `systems-index.md`, `npc-traits-catalogue.md`, `gdd-cross-review-2026-11-05.md`)*
Focus: full (Consistency Check + Phase 2 Cross-Document Consistency 2a–2f + Phase 3 Game Design Holism 3a–3g + Phase 4 5 Cross-System Scenarios + Registry Consistency Check)
Systems Covered: `achievements.md`, `artifact-refining.md`, `alchemy.md`, `balance-harness.md`, `canh-gioi.md`, `cave-abode.md`, `character-stats.md`, `codex-karmic-carryover.md`, `combat-damage-types.md`, `combat-defence.md`, `combat.md`, `cong-phap.md`, `dao-do.md`, `dao.md`, `data-driven-config.md`, `debug-terminal.md`, `deterministic-sim-core.md`, `effects.md`, `event-engine.md`, `formations.md`, `guidance-layer.md`, `item-database.md`, `linh-can.md`, `living-world-tick.md`, `localization.md`, `market.md`, `modifiers.md`, `npc-builds.md`, `npc-interaction-dialogue.md`, `npc-relationships.md`, `npc-traits.md`, `power-rankings.md`, `progression-edges.md`, `provinces.md`, `quests.md`, `regional-economy-trade.md`, `save-load.md`, `sects.md`, `spirit-beasts.md`, `spirit-herbs.md`, `talismans.md`, `thien-kiep.md`, `time-and-turn.md`, `trade-goods.md`, `travel-map.md`, `world-database.md`, `world-generation.md`

> **Post-Fix Status (2026-11-29):** All **28 Blocking findings** surfaced in the initial holistic scan (2 `/consistency-check` conflicts, 9 Phase-2 blockers, 5 Phase-3 blockers resolved via Locked Rulings A1–A4, and 12 Phase-4 scenario blockers B1–B12) plus **15 stale/misfiled `entities.yaml` entries**, the `diagram_fit_score` metadata note, and the `luyen-khi-and-tran-phap.md` supersession banner were **RESOLVED** in the 2026-11-29 5-lane Holistic Fix Pass (across 27 GDDs + quick-spec) and Serial Post-Barrier Registry Sync (`design/registry/entities.yaml`: **674 entries**, `registry.sh validate`: **0 errors**). **0 Blocking issues remain.** Non-blocking warnings below are tracked for Phase C Milestone 0 and pre-implementation polish.
>
> **Round-2 Independent Verification (2026-11-29):** Independent Round-2 ripple verification surfaced and **RESOLVED** all **5 Round-2 ripple blockers** (`R2-1` Continue estate holding window, `R2-2` `burn_craft` unification, `R2-3` `GameSession.multi_begin(kind, params)` / `multi_step()` `lifespan_warn_acknowledged` / `lifespan_warn_triggered` / `lifespan_warn_reset` contract across `guidance-layer.md`, `time-and-turn.md`, and `save-load.md`, `R2-4` `npc-relationships.md` errand escrow, net `burn_fees` via `MoneyLedger.player_pay`, and regional market stock/production sourcing, and `R2-5` `thien-kiep.md` `AC-TK-33` `2,560` starting health at `FX-P` `health_max = 6,400` with exact wave-2 carry-over and no floor) plus all **5 Round-2 warnings (`W-R2-1..5`)** (including `time-and-turn.md` / `living-world-tick.md` S-step label harmonization, `BuildGenerator.sync_natal_pause` notes on `living-world-tick.md` S8/S8b/S9, `canh_gioi_tran` in `cave-abode.md:35`, and `travel-map.md` Heavenly Tribulation laid-formation-only rows). **0 Blocking issues remain across Round 1 and Round 2.**
>
> **Milestone 0 Owner Assignment & Hygiene Sync (2026-11-30):** All 10 cross-system Scenario Warnings (`W1–W10`) now have explicit specialist owners, target milestones (`M0`–`M3`), and verification hooks tracked in both the table below and [phase-c-milestones.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/plans/phase-c-milestones.md) (closing `gate-technical-setup-2026-11-29.md` Risks #1, #3 [owner assignment], and #4). Zero warnings remain unowned.

---

### Consistency Issues

#### Blocking (must resolve before architecture begins)

*None remaining (0 open).* All 2 `/consistency-check` conflicts and 9 Phase-2 blockers discovered during the 2026-11-29 scan were resolved:

1. ✅ **[RESOLVED — `/consistency-check` #1] `bonus_ceilings` / `lifespan_frac` vs. `bonus_curves` (`living-world-tick.md` Formulas E):** Updated `living-world-tick.md:181–196` to use Character Stats' diminishing-returns `bonus_curves` (`CultivationRules.lifespan_bonus_curved` from `character_attributes.json`) with no hard upper cap, and added `living-world-tick.md` to `bonus_curves.referenced_by` in `entities.yaml`.
2. ✅ **[RESOLVED — `/consistency-check` #2] Retired `time_limit` vs. `draw` Scoring (`power-rankings.md` & `AC-PR-40`):** Removed retired `time_limit` references in `power-rankings.md` (`Formulas B`, `Formulas D`, `Edge Cases`, `AC-PR-40`) and aligned 0.5 scoring to `draw` (including mutual fatigue draws per `AC-CB-58`).
3. ✅ **[RESOLVED — Phase 2 #1] Companion Combat Formula Scale & Double Cross-Realm Multiplication (`combat.md` Formulas J & `AC-CB-45`):** Updated `combat.md` Formulas J and `AC-CB-45` to accept dimensionless `c_comp` directly from `spirit-beasts.md` F3/F5 (`companion_hit = U_owner · stage_owner · c_comp · max(0.0, 1.0 + companion_power_pct / 100.0) · M(companion tags) · supp`), removing `/ (B_p · stage_mult)` and updating the worked example to `c_comp = 0.40`.
4. ✅ **[RESOLVED — Phase 2 #2] Cave Abode Work Level Ceiling After Grade Fall (`cave-abode.md` Rules 6 & 9; `spirit-herbs.md` F2):** Removed the stale *"Level ceiling after a fall"* clamp in `cave-abode.md:38, 41` (confirming works above `free_level(g)` count and upkeep at full level while further raises pay F3's `grade_surcharge`) and updated `field_level` in `spirit-herbs.md:114` to `int >= 0` (uncapped; `0` if dormant). Synced `abode_slot_limit` in `entities.yaml`.
5. ✅ **[RESOLVED — Phase 2 #3] Mutually Unsatisfiable Save Versioning Requirement (`item-database.md` `AC-ID-68` & L488 vs. `save-load.md` OQ #3 Option A):** Rewrote `item-database.md:488, 1260` (`AC-ID-68`) to assert `SAVE_VERSION == 3` with fail-closed `w_meta` stamps and idempotent field defaults per ratified `save-load.md` OQ #3 Option A.
6. ✅ **[RESOLVED — Phase 2 #4] Spirit Field Plot Rounding & `field_plots` Integer Alignment (`spirit-herbs.md` Rule 3 & F2 vs. `character-stats.md` L295 & Formulas G):** Aligned `spirit-herbs.md`, `character-stats.md`, and `entities.yaml` (`field_plot_count`) on strictly integer `field_plots` and `plots_per_field_level` (`precision_overrides: 1`, `AC-CS-34`), making `base_plots + floor(tho_purity * 0.04) + total(field_plots)` algebraically identical to a single outer floor.
7. ✅ **[RESOLVED — Phase 2 #5] Single-Season Pipeline `"Step 9b"` Collision (`time-and-turn.md` & `spirit-beasts.md`):** Renamed `#19` Spirit Beasts & Insect Colony post-`WorldTicker` tick from `Step 9b` to **`Step 13b`** across `time-and-turn.md:120`, `spirit-beasts.md:46–55`, and `entities.yaml` (`swarm_combat`), keeping `#16` Natal Treasure nourishment at `Step 9b`.
8. ✅ **[RESOLVED — Phase 2 #6] Retired Combat Caps Still Declared Live in The Way (`dao.md:133`):** Scrubbed retired `resist_cap_pct` and `c_comp_cap` from valid cap-shift targets in `dao.md:133–136`.
9. ✅ **[RESOLVED — Phase 2 #7] Removed Place Ground Tags (`vein`, `own_abode`) (`thien-kiep.md` & `event-engine.md`):** Removed `vein` ground-tag fight rules/assertions in `thien-kiep.md:71, 496` (`AC-TK-23`, retaining `tribulation` + laid formation only) and replaced `"own_abode"` ground tags in `event-engine.md:178, 740` (`AC-EV-29`) and `guidance-layer.md:588` with `player.location_id == player.home_id` + active non-dormant standing abode arrays passed via Side A preparation.
10. ✅ **[RESOLVED — Phase 2 #8] Live `artifact_slots` Key & Combat Duel-Reading Scopes Missing from `modifiers.md`:** Registered `artifact_slots` (`F, rare`, integer, `W = 25`, Live) in `modifiers.md:407`, closed OQ 4, added `[companion]` and `{field, composed, pressing, movement}` to `modifiers.md` Rule 9's scope table, and updated `stat_power_weights` in `entities.yaml` to `Live`.
11. ✅ **[RESOLVED — Phase 2 #9] Missing Extra-Slot Zero-Floor Clamp in `item-database.md:616`:** Wrapped the extra-slot sum in `item-database.md:616` as `5 + max(0, extra_slots_by_realm[r] + floor(than_thuc / (artifact_slot_sense_step · ds_ref[r])) + artifact_slots)` to match `npc-builds.md:255` and `artifact-refining.md:95`.
12. ✅ **[RESOLVED — Registry & Quick-Spec Sync] 15 Stale/Misfiled `entities.yaml` Entries + `diagram_fit_score` Note + `luyen-khi-and-tran-phap.md` Banner:** Synced `combat_pool_max`, `defence_resistance`, `combat_healing`, `defence_ehp`, `ward_epsilon_0` (`3.05`), `soul_shield` (moved from `constants:` to `formulas:`), `rating_scale` (live 2026-11-28 anchors + A4 follow-up), `ladder_calibration`, `rankings_rung_div` (`32`), `rankings_k_max` (`256`), `rankings_warm_step` (`16`), `rankings_cold_step` (`64`), `rankings_coarse_bracket` (`32`), `seat_array_density` (`0 - 0.75 (authored)`), `npc_edge_score` (`e_raw` + `balance-harness.md`), and `diagram_fit_score` note (`npc-builds.md`); stamped `design/quick-specs/luyen-khi-and-tran-phap.md` `100% SUPERSEDED (2026-11-29)` and migrated `formations.md:320, 342` (`AC-FO-13`) + registered `canh_gioi_tran`.

#### Warnings (should resolve, but won't block)

⚠️ **1. [Phase 2 #1] `tribulation_enabled` Default Drift (`thien-kiep.md` vs. `achievements.md` & `systems-index.md`):** `thien-kiep.md:7, 330, 345, 400` still retains legacy *"build on hold"* / `default: false` prose, whereas live `tribulation_rules.json` (`3941106f`), `achievements.md:67`, and `systems-index.md:87` default `tribulation_enabled` to `true`. *(Clean up during Phase C Milestone 0 / `#22` calibration.)*

⚠️ **2. [Phase 2 #2] Retired `display_power` & `chiến lực` / `CombatPower.duel` UI ACs (`combat.md:1527, 1747` & `item-database.md:1261`):** `combat.md` (`AC-CB-71`) and `item-database.md` (`AC-ID-69`) still reference `display_power` / `chiến lực` / `CombatPower.duel`, which `power-rankings.md` (`AC-PR-18`) and `guidance-layer.md` (`AC-GL-09`) superseded.

⚠️ **3. [Phase 2 #4] Banned Synonym `"Kim Đan"` in `achievements.md:209` vs. `localization.md:86` Rule C2:** Confirm whether achievement `#2` (`ket_dan`) title *`Kết Thành Kim Đan`* is an intentional legacy exception or rename to *`Kết Đan Thành Công`* during `#32` Phase B2.

⚠️ **4. [Phase 2 #5–6] Remaining Stale Documentation Hygiene (`"no GDD"`, `Status:` Headers, Back-Link Self-Notes, Missing `## Cross-References` Tables):** 12 GDDs still carry pre-approval header `> **Status**:` tags vs. `systems-index.md`, ~12 GDDs retain `"no GDD"` / `"Quick spec only"` prose for systems that now have Approved GDDs (including `world-generation.md:140` `1,907` vs. `1,909` cast count, `effects.md:165` `heal_cap` mention, `quests.md:652, 721` 3-tuple note), and 14 newer reverse-doc/hybrid GDDs use `### Bidirectional Dependency Contract Matrix` without a separate `## Cross-References` heading. *(Recommended single doc-hygiene cleanup pass.)*

⚠️ **5. [Phase 2 #7–8] Dependency Bidirectionality & Tuning-Knob Ownership Echoes:** 12 domain-to-domain `## Dependencies` tables lack reciprocal rows (e.g., `combat.md` -> `#44`, `travel-map.md` -> `#47`, `npc-relationships.md` -> `#12`, `market.md`/`cave-abode.md`/`event-engine.md` -> `#48`, `spirit-beasts.md` -> `#26`, `alchemy.md` <-> `character-stats.md`, `event-engine.md`/`power-rankings.md` -> `#34`, `npc-builds.md` -> `#21a`, `progression-edges.md` -> `#39`, `dao.md` -> `#16`), and 13 duplicated Tuning Knob rows across GDDs agree numerically (`0` conflicts) but should be tagged as pointer-only in non-owner GDDs.

---

### Game Design Issues

#### Blocking

*None remaining (0 open).* All 5 Phase-3 holistic design blockers were resolved via **Locked Rulings A1–A4** and the 2026-11-29 Holistic Fix Pass:

1. ✅ **[RESOLVED — Locked Ruling A1 (`dao.md` & `dao-do.md`)] Point-Pool Cannibalization Between The Way (`#39`) and Đạo Đồ (`#10`):** Priced Way nodes at **`dao_node_cost = 2` points/node** and **`dao_premium = 1.0`** (`dao_full_points = 298`, `dao_capstone_depth = 10 nodes = 20 pts`, `npc_dao` `output_range: [1.0, 1.333]`), achieving exact `W/pt` parity (`1.2 W/pt` small, `8.0 W/pt` notable) with Đạo Đồ `#10` so Ways compete on unique Effects and capstones rather than `2×` raw flat stats. Synced `dao.md`, `dao-do.md:155–156`, and `entities.yaml`.
2. ✅ **[RESOLVED — Locked Ruling A3 (`quests.md` & `regional-economy-trade.md`)] Economic Conservation (`Formula H` Off-Ledger Minting) & Macro Sink Calibration:**
   - Routed all `quests.md` `outcomes` `wealth` gains strictly through `MoneyLedger.transfer` from real holders (opposing party purse or balance-clamped `"pool:<sect_id>"`, zero off-ledger World DB minting) and constrained `npc-relationships.md` disciple-errand goods inside regional pools/production.
   - Closed `cave-abode.md` Rule 14 conservation (routing abode/non-craft works via `MoneyLedger.player_pay(..., "burn_abode")` and craft works via `"burn_craft"`).
   - Scheduled closing the empirical `+58k–63k` LT/season `world_sim.gd` surplus (`regional-economy-trade.md:578`) inside `AC-RE-37` (`−2%` to `+5%/year`) for **Phase C `world_sim.gd` calibration** once `#16/#18/#19/#47/#48` sinks are wired in code (`regional-economy-trade.md` OQ 19).
3. ✅ **[RESOLVED — Locked Ruling A2 (`codex-karmic-carryover.md`, `alchemy.md`, `living-world-tick.md`, `item-database.md`)] Continue-Mode `0`-Karma QR Heir Estate Bypass:** Added `codex-karmic-carryover.md` Rule 4a (`continue_heir_estate` / `continue_heir_estate_values`): kept `heir_cost[0] = 0` Karma for accessibility, bound player-brewed breakthrough pills (`effect.type == "breakthrough"`) to the brewer on creation, excluded all breakthrough pills and breakthrough main herbs from heir transfer, applied `estate_tax_rate = 0.50` + `heir_purse_cap_by_realm = [200, 1200, 10000, 80000, 300000]` (routing the remainder through Living World Tick Formula F for `|gap| == 0`), and capped transferred heirlooms (`3`) + misc non-breakthrough unbound items (`5`).
4. ✅ **[RESOLVED — Locked Ruling A4 (`thien-kiep.md` & `power-rankings.md`)] Endgame `NS → DT` Scaling & Pre-Đạo-Đồ Tribulation Calibration + Rule 26 Fix:**
   - Removed the retired place/`vein` ground-tag Rule 26 violation in `thien-kiep.md:70–71, 496` (retaining laid formation + `tribulation` tag only) and fixed the `regen_base = 0.035` / `health_max = 6,400` internal contradictions in `thien-kiep.md:207, 505–506`.
   - Scheduled `NS → DT` reference scaling (`−38%` anchor step compression, `cu_thuy_bach 85,122.5` vs `A_4 = 79,232.6`) + `thien-kiep.md` post-Đạo-Đồ boss/pool lint re-simulation (`r_b`, `m_eff`, `tempered_buff_w`) for **Phase C Milestone 0** via `Balance Harness` (`power-rankings.md` OQ 10, `thien-kiep.md` OQ).
5. ✅ **[RESOLVED — Anti-Pillar 6 (`world-database.md:403`)] Novel IP Name Leak:** Replaced `"Hàn Lập Phong"` / `"HAN LAP"` in `world-database.md:403` (`AC-WD-04`) with original test fixture `"Lâm Thanh Phong"` / `"LAM THANH"`.

#### Warnings

⚠️ **1. [3b] Player Attention Budget Overload in Mid-Game (FE/CF: 7–8 Active Systems) & Endgame (NS/DT: 7–9 Active Systems):** Early QR (`3–4`) and Active Combat/Event/Tribulation (`3–4`) fit the `3–4` limit, but FE/CF and NS/DT stack 7–9 active systems (`guidance-layer.md` tracks 30+ alerts). *Tracked for Phase C:* prioritize `retreat_until_ripe()`, the optional Field Automation Toggle, Z1a top-`4` alert cap, and domain mute presets.

⚠️ **2. [3c] Cave Abode Pre-Breakthrough Grade-Cost Cliff (`7.5×–500×`, `cave-abode.md:99`):** `grade_cost(g)` scales by the buyer's *current* realm rather than each grade's fixed tier benchmark, incentivizing pre-buying max abode grade in Qi Refining before breaking through. *Tracked for Phase C balance tuning.*

⚠️ **3. [3c] Universal Alchemy / Spirit-Field Tax & Missing `T2–T4` Repeatable Pills (`alchemy.md`):** Non-Fire/Wood builds cannot outsource breakthrough pills because Market `#20` bans them and Alchemy lacks a Master Alchemist Commission (unlike `#16` Master Refiner Commission); `alchemy.md` OQ #7 also queues `T2–T4` repeatable pills.

⚠️ **4. [3c] Sect Membership Strictly Dominates Loose Cultivator (`Tán Tu`) Play (`sects.md`):** Joining a sect gives stipends, 7 halls, lineage manuals, formations, starter beasts, and teleport discounts vs. a badge-only `tán tu` achievement. Consider documenting `tán tu` explicitly as a challenge path or adding a distinct loose-cultivator niche.

⚠️ **5. [3d] Inverted Veteran Meta-Progression in Continue-Mode Karma (`K_new` Exhaustion, `codex-karmic-carryover.md`):** Counting `K_new` on the never-reset profile Codex drives veteran `K_new → 0`, making CF/NS/DT heirs harder for veterans than first-time players. Consider per-playthrough milestone Karma in Phase C.

⚠️ **6. [3e] Single-Element Root `NS → DT` Lifespan Squeeze & Stale Clamp Text in `canh-gioi.md`:** A single-element root (`n_base = 1`) reaches the `NS → DT` bottleneck around age `850–910 / 1,000` with `200`-year `Hóa Thần Đan` ripening; `canh-gioi.md` Formula D/E prose also still references retired hard ceilings (`character-stats.md` OQs #7–8). *Verify stratified `n_base = 1..5` macro pass in Phase C `autoplay.gd`.*

⚠️ **7. [3c] Narrowed Utility of Presence (`Mị Lực`), Destiny Perk Spread, & Archived `Void`/`Blood` Variants (`character-stats.md`, `progression-edges.md`, `linh-can.md`):** Presence (`mi_luc`) only affects clamped Tier-1 finished retail/haggle; `dan_tam` omits breakthrough pills; archived `Void`/`Blood` remain active in legacy code/ACs (`linh-can.md:11`).

⚠️ **8. [3f / 3g] Anti-Pillar 5 Tick Creep (`~459 ms`/season vs `150 ms` Target), Stale Pre-Park LLM Copy, & Advisory Missing `Player Fantasy` Headings:** Hold a freeze on new per-NPC/per-province seasonal tick passes until `WorldTicker` is profiled `<= 150 ms`; scrub remaining pre-park LLM phrasing in `character-stats.md:75`, `sects.md:147`, `thien-kiep.md:142`, and `npc-relationships.md:95, 313`. *(Advisory at `standard` tier: 17 gameplay GDDs embed fantasy inside `Overview` / `Game Feel` rather than a dedicated `## Player Fantasy` heading.)*

*(Dimension `3g` Player Fantasy Coherence: **PASS** across all 47 systems; dimensions `3a–3f` have **0 remaining Blocking issues** post-fix and carry the Phase C Milestone 0 / tuning Warnings above.)*

---

### Cross-System Scenario Issues

Scenarios walked: **5**
1. **Scenario 1 — Turn-End Breakthrough + Tribulation + Death / Continue-Mode Succession**
2. **Scenario 2 — Core Formation Abode, Crafting, Natal Attunement & Tier-2 Market Cycle**
3. **Scenario 3 — Foreseen vs. Ambush/Blind Event Combat & World Power Simulation**
4. **Scenario 4 — Living World Season Tick & Sect/NPC Economy**
5. **Scenario 5 — Mid-Save Locale Switch (`vi <-> en <-> zh_CN`) & Life-1 Onboarding**

#### Blockers

*None remaining (0 open).* All 12 cross-system scenario blockers (B1–B12) surfaced across Scenarios 1–5 were resolved in the 2026-11-29 5-lane Holistic Fix Pass:

1. ✅ **[RESOLVED — B1] `pending_perk_offer` TurnController & Save/Load Deadlock (`time-and-turn.md`, `save-load.md`, `progression-edges.md`):** Added `"perk_pick"` to `GameSession.pending_blocker()` (`life_over → perk_pick → event → mercy → none`, matching `guidance-layer.md:201–205`) and `TurnController.button_label()`/`gate()`; added `pending_perk_offer` tuple validation and `_on_load_done()` Destiny Perk picker reopening in `save-load.md`; added `_check_achievements()` + `"newly_earned_achievements"` return to `commit_perk()` in `progression-edges.md:88`.
2. ✅ **[RESOLVED — B2] Companion Ownership State During `"succession"` Window (`spirit-beasts.md`, `codex-karmic-carryover.md`):** Added Rule 4b holding surviving beasts (`is_natal = false`, `owner_id == dead_player.id`) and `dead_player.insect_colonies` intact across Continue `"succession"`, transferring eligible companions on `succeed_heir(heir_id)` (overriding `Inheritance.heir_of` intentionally per player choice), and releasing/clearing on `succeed_rebirth()`, `end_playthrough()`, and One-Life `_end_life()`.
3. ✅ **[RESOLVED — B3] Core Formation+ Continue-Mode Heir Natal Tenure Materialization (`npc-builds.md`, `artifact-refining.md`, `codex-karmic-carryover.md`):** Added Rule 4c / `succeed_heir()` materialization setting `heir.natal_seasons = natal_seasons_eff(heir, season_index())` (when `natal_item_id != ""`) and clearing `natal_base_seasons = 0, natal_anchor_season = -1` before player control starts; synced `natal_nourish_mult` & `npc_lazy_natal_nourishment` in `entities.yaml`.
4. ✅ **[RESOLVED — B4] Tribulation Survival Reward Blocking & `thien-kiep.md` Internal Contradictions (`time-and-turn.md`, `thien-kiep.md`):** Kept `claim_tribulation_reward` / `choose_tribulation_reward` non-blocking behind Tribulation Result dismissal before Step 11/14 events present (`time-and-turn.md:95`), removed `vein` ground tags (`thien-kiep.md:71, 496`), and updated `thien-kiep.md:207, 505–506` (`AC-TK-29/30`) to live `regen_base = 0.035` / `health_max = 6,400`.
5. ✅ **[RESOLVED — B5] `cave-abode.md` Rule 14 Formula H Violation (`cave-abode.md:46`, `regional-economy-trade.md:542`, `entities.yaml`):** Rewrote `cave-abode.md:46` Rule 14 so all player abode/non-craft layer-1 payments route via `MoneyLedger.player_pay(db, c, "", cost, "burn_abode")`, craft/companion works (`earth_fire_furnace`, `talisman_altar`, `beast_pen`) route via `"burn_craft"`, and standing arrays route via `"burn_formation"` (matching Formula H `|gap| == 0`).
6. ✅ **[RESOLVED — B6] `seal_phu_bao` Stepped Protocol Registration & `to_dict()` Non-Cancelling Invariant (`time-and-turn.md`, `talismans.md`, `save-load.md`):** Registered `seal_phu_bao` in `time-and-turn.md` Rules 3 & 7, defined `to_dict()` / `shutdown()` / `multi_end()` so saving on a blocking event releases only transient worker/bulk handles without cancelling `sealing_job` (resuming in 0 or remaining seasons on post-reload `multi_continue()`), and synced `phu_bao_sealing` in `entities.yaml`.
7. ✅ **[RESOLVED — B7] Split Formation Presets vs. `RatingService` & `diagram_always` (`formations.md`, `guidance-layer.md`, `power-rankings.md`):** Specified that `Diagrams.panel_payload()` and `RatingService.build_sig(p)` read `diagram_preset_foreseen` for the player (falling back to `c.diagram` for NPCs) and that `diagram_always` selects and lays `diagram_preset_foreseen` at 100% when fuel is affordable.
8. ✅ **[RESOLVED — B8] Retired `"own_abode"` Ground Tag & `canh_gioi_tran` Specification (`formations.md`, `event-engine.md`, `guidance-layer.md`):** Replaced `"own_abode"` checks with `player.location_id == player.home_id` + active non-dormant standing abode arrays passed via Side A preparation, specified `canh_gioi_tran` (1-slot standing array, `cost_lt: 120`, `cost_growth: 2.5`, `upkeep_lt_per_level: 8`, `CaveAbode.eff_level > 0`) in `formations.md` Rule 14, and registered `canh_gioi_tran` in `entities.yaml`.
9. ✅ **[RESOLVED — B9] Authoritative Living World Tick S1–S11 Order (`living-world-tick.md`, `time-and-turn.md`, `spirit-beasts.md`):** Reconciled the authoritative `world_ticker.gd` S1–S11 execution order across `living-world-tick.md`, `time-and-turn.md`, and `spirit-beasts.md` (merging pre-stub sect admission with S3/S5 intake and documenting `BeastKeeper.npc_season()` post-`old_age_death` dead-skip safety).
10. ✅ **[RESOLVED — B10] NPC Lazy Natal Pause/Resume Write Trigger (`npc-builds.md`):** Added targeted `BuildGenerator.sync_natal_pause(db, pid, now_season)` write hook invoked strictly on S8, S8b (`_hook_dirty`), S9, and `try_equip_acquired` `artifact_slots` shifts (preserving 0 full-world tick scans while guaranteeing exact pause/resume parity), and synced `npc_lazy_natal_nourishment` in `entities.yaml`.
11. ✅ **[RESOLVED — B11] ADR-0007 `"frontend"` Save Block Schema & `lifespan_warn_acknowledged` Synchronization (`save-load.md`, `time-and-turn.md`, `guidance-layer.md`):** Expanded `"frontend"` in `save-load.md:174, 177, 220` to `{"outliner_pins": Array, "focus_baselines": Dictionary, "once_per_bottleneck": bool, "once_per_lifespan": bool}` and synchronized `multi_begin` / `multi_step` (`lifespan_warn_triggered` / `lifespan_warn_reset`) in `time-and-turn.md:146–159` with `"frontend".once_per_lifespan`.
12. ✅ **[RESOLVED — B12] Synthetic 11th *Thiên Thư* Tab, Toasts, `meta_achievements` P0 Overlay, & `★` Tofu Glyph (`achievements.md`, `localization.md`, `guidance-layer.md`):** Added `meta_achievements` to `localization.md:123` P0 Tier-2 overlays, migrated `achievements.md:133–163` (`GameQuery.codex_view`, `achievements_view`, HUD Toasts) to `Loc.t()` semantic keys (`ui.codex.book.achievements`, `toast.achievement.unlocked`, `reason_key`/`params`) replacing uncovered literal `★` with a covered badge icon, and specified queued Toast & `_read_cache` locale-change refreshes in `localization.md:147`.

#### Warnings

*Owner & Target Milestone Assignment (`2026-11-30`, tracked in `production/plans/phase-c-milestones.md` — `10/10` owned, `0` unowned):*

| ID | GDD(s) | Owner Role(s) | Target Milestone | Verification Hook |
|---|---|---|---|---|
| **W1** | `talismans.md` | `gameplay-programmer` (+ `economy-designer`) | **M1** | Unit test: death restores `reserved_ink` onto `p_rec` & `player.linh_thach` before `_settle_player_purse`; `run_pb_charges` deducted before `_end_life()` |
| **W2** | `guidance-layer.md`, `time-and-turn.md` | `gameplay-programmer` (+ `ux-designer`) | **M2** | Unit/integration test: `Advisor.plant_plan()` realm-rarity & open-home-market gates + atomic `GameSession.apply_plant_plan()` |
| **W3** | `regional-economy-trade.md` (`#15/#16/#18`) | `economy-designer` & `gameplay-programmer` | **M1** | Deterministic `WorldMoney.season()` `_workshop_fuel()` order test + Formula H `|gap| == 0` property test |
| **W4** | `artifact-refining.md` | `economy-designer` & `gameplay-programmer` | **M1** | Unit test: embargo/hostile-sect refusal gates on Master Refiner Commission + Cap `#3` keyed on `c.natal_item_id != ""` |
| **W5** | `time-and-turn.md` | `lead-programmer` (+ `economy-designer`) | **M0** | Ledger boundary spec & test verifying `_yearly()` vs. `MoneyLedger.open_season()` (`AC-RE-07`) |
| **W6** | `guidance-layer.md` | `gameplay-programmer` & `ui-programmer` | **M2** | Unit + UI screenshot test: `EventResolver.fight_odds(..., opts)` + Ambush/Blind *Phù Bảo*/`talisman_pouch` caution chip |
| **W7** | `living-world-tick.md`, `world-database.md` | `gameplay-programmer` | **M0** | Integration test: 16-year rebirth gap preserves `event.people.has(player_id)`, prior player lives & `past_ties` through S11 |
| **W8** | `save-load.md` | `gameplay-programmer` & `localization-lead` | **M3** | Integration test: `meta/<slot>.json` raw typed `{year, season, realm_index, stage}` re-renders `GameMenu` Load list on live locale switch |
| **W9** | `localization.md` | `localization-lead` & `gameplay-programmer` | **M3** | Unit test: distinct non-ASCII/CJK slot names produce distinct deterministic hash-suffixed stems in `TextNorm.safe_slot_stem()` |
| **W10** | `living-world-tick.md`, `event-engine.md` | `gameplay-programmer` & `localization-lead` | **M3** | Integration test: runtime `db.log_event()` `text_key`/`text_params` re-render News & `{history}` NPC dialogue across `vi ↔ en` |

⚠️ **W1 (`talismans.md`) — Owner: `gameplay-programmer` (+ `economy-designer`) · Target: M1:** Mirror `market.md:167` on death by restoring `reserved_ink` onto both `p_rec["linh_thach"]` and live `player.linh_thach` before `_settle_player_purse`, and track `run_pb_charges` across multi-wave tribulations (deducting spent charges strictly before `_end_life()` / `db.items_on_death`).

⚠️ **W2 (`guidance-layer.md` / `time-and-turn.md`) — Owner: `gameplay-programmer` (+ `ux-designer`) · Target: M2:** Add `seed_rarity_by_realm` and open-home-market checks to `Advisor.plant_plan()`, and register `GameSession.apply_plant_plan()` in `time-and-turn.md` Rules 2 & 3 with atomic pre-validation before mutating plots.

⚠️ **W3 (`regional-economy-trade.md` / `#15/#16/#18`) — Owner: `economy-designer` & `gameplay-programmer` · Target: M1:** Define one unified `_workshop_fuel()` execution order (`alchemy → artifact → talisman` or pro-rata burn per `"pool:<sect_id>"`) inside `WorldMoney.season()` after `_baskets`.

⚠️ **W4 (`artifact-refining.md`) — Owner: `economy-designer` & `gameplay-programmer` · Target: M1:** Add `market.md:47` embargo/hostile-sect refusal gates to Master Refiner Commission (`artifact-refining.md:82`), and ratify Cap `#3`'s `+1` extra slot as keyed on `c.natal_item_id != ""` (never `not c.natal_paused`) to avoid `EquipSlots.assign` circularity.

⚠️ **W5 (`time-and-turn.md`) — Owner: `lead-programmer` (+ `economy-designer`) · Target: M0:** Document the exact `_yearly()` vs. `MoneyLedger.open_season()` ledger-season boundary (`AC-RE-07` seasonal sink attribution for Spring stipends/formations vs. Step 13b companion tick).

⚠️ **W6 (`guidance-layer.md`) — Owner: `gameplay-programmer` & `ui-programmer` · Target: M2:** Extend `EventResolver.fight_odds(..., opts)` to accept optional `prep_offense_id`, `prep_defense_id`, and `phu_bao_armed: bool`, and display a non-spoiler qualitative caution chip on Ambush/Blind previews when an enemy carries a known *Phù Bảo* or `talisman_pouch`.

⚠️ **W7 (`living-world-tick.md` / `world-database.md`) — Owner: `gameplay-programmer` · Target: M0:** Add `event.people.has(player_id)`, prior player life IDs, and `session.past_ties` IDs to the S11 never-prune / never-compact allow-list across the 16-year rebirth gap.

⚠️ **W8 (`save-load.md`) — Owner: `gameplay-programmer` & `localization-lead` · Target: M3:** Persist raw typed `{year, season, realm_index, stage}` in `meta/<slot>.json` alongside fallback display strings so the `GameMenu` Load list re-renders cleanly on mid-save locale switches.

⚠️ **W9 (`localization.md`) — Owner: `localization-lead` & `gameplay-programmer` · Target: M3:** Append a deterministic short hash suffix in `TextNorm.safe_slot_stem()` when non-ASCII non-Vietnamese text (e.g., CJK) would collapse to `"save"`, avoiding `zh_CN`/`zh_TW` filename collisions.

⚠️ **W10 (`living-world-tick.md` / `event-engine.md`) — Owner: `gameplay-programmer` & `localization-lead` · Target: M3:** Populate `text_key` + typed `text_params` alongside fallback `text` on runtime `WorldTicker` / `EventResolver` `db.log_event()` calls so `{history}` NPC dialogue re-renders across locale switches.

#### Info

- **I1 (`achievements.md` / `cave-abode.md`):** `heir_baselines["abode_grade"]` evaluates `0` for non-abode heirs while blocking Turn-0 pops for hermit NPC heirs who already own a Cave Abode.
- **I2 (`power-rankings.md`):** Clarify that `BeastKeeper.power_shares` feeds owners only in `--ratings off` fallback mode; `--ratings on` compiles owned beasts directly into `FighterProfile`.
- **I3 (`npc-builds.md`):** Document defensively that `WorldTicker` (or `on_breakthrough`) calls `db.mark_hook_dirty(pid)` on realm/place shifts so `TieTick` S8b refreshes hooks.
- **I4 (`guidance-layer.md` / `localization.md`):** Ensure `Loc.locale_changed` window rebuilds do not increment `screen_open` (burning `hint_max_shows = 3`) and register all 8 `wiki:*` targets in `WikiData` / `lint_strings.py`.

---

### GDDs Flagged for Revision

| GDD / Artifact | Reason | Type | Status (2026-11-29) |
|---|---|---|---|
| `living-world-tick.md`, `power-rankings.md` | 2 `/consistency-check` conflicts (`bonus_curves`, `draw` vs `time_limit`) | Consistency | **Fixed (2026-11-29)** |
| `combat.md`, `cave-abode.md`, `spirit-herbs.md`, `item-database.md`, `character-stats.md`, `time-and-turn.md`, `spirit-beasts.md`, `dao.md`, `thien-kiep.md`, `event-engine.md`, `modifiers.md`, `formations.md`, `guidance-layer.md` | 9 Phase-2 consistency blockers + `luyen-khi-and-tran-phap.md` supersession | Consistency | **Fixed (2026-11-29)** |
| `dao.md`, `dao-do.md`, `quests.md`, `regional-economy-trade.md`, `codex-karmic-carryover.md`, `alchemy.md`, `thien-kiep.md`, `power-rankings.md`, `world-database.md` | 5 Phase-3 holistic blockers (Locked Rulings A1–A4 + Anti-Pillar 6) | Design Theory | **Fixed (2026-11-29)** |
| `progression-edges.md`, `save-load.md`, `npc-builds.md`, `artifact-refining.md`, `talismans.md`, `achievements.md`, `localization.md` (+ peer Scenario 1–5 GDDs above) | 12 Phase-4 cross-system scenario blockers (B1–B12) | Scenario | **Fixed (2026-11-29)** |
| `design/registry/entities.yaml` & `design/quick-specs/luyen-khi-and-tran-phap.md` | 15 stale/misfiled entries, `diagram_fit_score` note, Lane 1–5 syncs, supersession banner | Registry / Quick-Spec | **Fixed (2026-11-29, 674 entries, 0 errors)** |
| Multiple GDDs (Warnings #1–#5, W1–W10, Phase-3 Warnings #1–#8) | Non-blocking Phase C Milestone 0 calibration (`NS → DT`, Tribulation lint, `world_sim.gd` macro sink, `WorldTicker <= 150 ms`), doc hygiene (`Status:`, `no GDD`, reciprocal rows, knob pointers), & Scenario edge-case hardening | Consistency / Design Theory / Scenario | **Open Warnings (non-blocking; tracked for Phase C)** |

---

### Verdict: **CONCERNS**

**0 Blocking issues remain across Round 1 and Round 2** (Consistency Check, Phase 2 [2a–2f], Phase 3 [3a–3g], Phase 4 [5 end-to-end scenarios], Round-2 Independent Verification [`R2-1..R2-5`, `W-R2-1..5`], and `registry.sh validate` [`674` entries, `0` errors]). All non-blocking Warnings — including Locked Rulings A3/A4 Phase C calibration, Phase-3 attention/economy warnings, Phase-2 doc hygiene/reciprocity, and all 10 Scenario Warnings (`W1–W10`, `10/10` owned across `M0`–`M3`) — are assigned and tracked in `production/plans/phase-c-milestones.md`.
