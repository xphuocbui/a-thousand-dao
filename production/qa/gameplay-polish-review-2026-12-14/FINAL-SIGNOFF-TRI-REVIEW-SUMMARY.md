# Final Pre-Commit Sign-Off Tri-Review — 2026-12-14 Gameplay & Game Feel Polish Campaign

**Target Audited:** Post-Remediation Pass `R1–R5` live uncommitted working tree (vs. `64b8fa496` / `7ba54bce1`)  
**Automated Gates Verified Before Review:** Full GdUnit4 `3,659/3,659` (`0/0/0`), UI Crawl `714/714` (`0/0/0/0`), 60-Year World Sim Seeds 11 & 23, L10n CI `7,028` keys (`0` violations), `test_engine.py` `576/576`, `verify_wasm.cjs` `62/62`, `verify_site.py` `33/33`, Site JS `16/16`, Python Tools `93/93` (`0` warnings).

---

## 1. Combined Verdict: **0 P0 Blockers — Hold Commit for 1 Fast Final Micro-Patch (`6` Deduplicated P1s)**

| Stream | Verdict | P0 | P1 | P2 | P3 | Prior Closure |
|---|---|---:|---:|---:|---:|---|
| **7-Seat Gemini Debate Swarm Council** | **`SHIP WITH POLISH`** (`3 SHIP / 3 SWP / 0 NF`) | **0** | **4** (`XS`) | **3** (`XS`) | **6** | **8/8 P0** core-closed · **15/16 P1** · **6/7 P2** |
| **Codex Astra 6.3 (High)** | **`NEEDS FIXES`** | **0** | **3** | **7** | **3** | **16/24 Closed** · **8/24 Partial** · **0/24 Open** |
| **Claude Opus 5.5 (High)** | **`SHIP WITH POLISH`** | **0** | **0** | **0** | **6** | **9/13 Closed** · **4/13 Partial** (all P3) · **0/13 Open** |

> [!IMPORTANT]
> Running the Final Sign-Off Tri-Review caught **6 real, surgical P1 defects** (zero P0s left!) — including **Begin Fight getting stuck disabled** after toggling a Combat Belt pill / Talisman / Phù Bảo in the War Room (`Codex NEW-P1-01`), **Treasury Co-Pay silently dropped** on all 3 Strategic Levers (`Swarm NEW P1-2` + `Codex NEW-P1-02`), **blank body + nonexistent `"than_phap"`** on Blood-Feud Ambush (`Swarm NEW P1-1` + `Codex NEW-P2-09`), **literal `{set} ({piece})` placeholders** in Set Rumor replies (`Swarm NEW P1-3`), **read-only `fence_quote` mutating `thien_xu_heat` + dual-key decay + understated Showcase risk** (3-way convergence: `Swarm NEW P1-4` + `Codex R5-P2-02` + `Opus N1`), and **breakthrough backlash roll order + retry `attempt_log`** (`Codex P1-04`).

---

## 2. Deduplicated Master Fix Ledger (All Remaining P1–P3 Items)

### A. P1 Pre-Commit Fixes (`6` Deduplicated Items)

| # | Streams | Location & Defect | Concrete Fix |
|---|---|---|---|
| **F-P1-1** | Codex `NEW-P1-01` | **War Room Begin Fight stuck disabled on ordinary prep edits:** `map_screen.gd:6426-6435, 8291-8325` sets `_fight_prep_edits_in_flight = true`, but Combat Belt / Talisman / Phù Bảo / Dao prep fall through `_on_window_action`, never clearing the flag and checking deferred confirm before draining the queue. | Route ALL `_FIGHT_PREP_ACTIONS` completions through one unified queue-draining handler; clear `_fight_prep_edits_in_flight` on success/refusal/cancel, drain queue, then dispatch deferred confirm; preserve `pure_arena` on every refresh. |
| **F-P1-2** | Swarm `NEW P1-2` + Codex `NEW-P1-02` | **Treasury Co-Pay dropped on Strategic Levers & affordability requires full personal cost:** `map_window_router.gd:25, 79, 97` strips trailing `{"use_treasury_copay": true}` on all 3 levers (`use_sect_lever_vassal/dial/petition_thien_xu`); `game_query.gd:10914-10969` & `sect_politics.gd:4006-4112` check full personal Spirit Stones instead of the player's half when co-pay is active. | Move all 3 levers into `map_window_router.gd` `match action:` unpacking `use_treasury_copay`; consolidate co-pay affordability & split payment cleanly between `sect_politics.gd`, `game_query.gd`, `game_session.gd`, and `sect_window.gd` so eligible players with only their 50% share can execute diplomacy/levers when Co-Pay is checked. |
| **F-P1-3** | Codex `P1-04` | **Breakthrough backlash & retry `attempt_log` parity:** `cultivation_rules.gd:655-673` rolls backlash before `game_session.gd:8269` applies protector mitigation (so intermediate reduced odds don't save marginal rolls), and `advisor.gd:2123-2126` omits appending the 1st-attempt chance into projected `attempt_log` for retry `guard_success`. | Pass optional `protector_mitigation` into `CultivationRules.attempt_breakthrough()` (applying mitigated `tam_ma_gain` before the backlash draw while preserving deterministic RNG draw order!) and append first-attempt `chance` into projected `attempt_log` in `Advisor.project_breakthrough_failure_state()`. |
| **F-P1-4** | Swarm `NEW P1-1` + Codex `NEW-P2-09` | **Blood-Feud Ambush blank card, `"than_phap"` bug & starter-preset auto-foil:** `game_session.gd:2690-2740` writes `"body"` instead of `"text"`, checks nonexistent `"than_phap"` (`1 vs 55`), and uses EN-only prose; `game_session.gd:2599-2604` treats the starter Ambush preset as always-defensive (`ties.gd:1457`), auto-foiling every ambush, and `ties.gd:1451` burns cooldown before confirming scheduling; `game_query.gd:12935` omits `player` in `has_alarm_array`; companion road-protection multiplier missing from travel stretch roll. | Rename `"body"`→`"text"`, use real `thien_phu` stat (`than_hon`), localize title/body/choices/outcomes via `HudReadouts.t_fmt()`, separate Ambush preset availability from early detection (requiring active Alarm Array, escort/companion awareness, or high perception), commit cooldown only after scheduling/genuine foil, pass `player` at `game_query.gd:12935`, and wire companion road-risk multiplier in travel preview + execution. |
| **F-P1-5** | Swarm `NEW P1-3` | **Set Rumor replies print literal `{set} ({piece})` / `{holder_kind}` placeholders:** `discovery.gd:1012-1013` returns `"text_params"` without `"params"`, so `game_session.gd:2990-2996` fills `"params"` with legacy keys (`set_name`/`piece_id`). | Return `"params": text_params` in `discovery.gd:1013` and prefer `res.get("text_params")` in `game_session.gd:2990`. |
| **F-P1-6** | **3-Way:** Swarm `NEW P1-4` + Codex `R5-P2-02` + Opus `N1` | ***Hắc Thị* `thien_xu_heat` read-only mutation (ADR-0006), dual decay keys & understated Showcase risk:** `market.gd:2751` mutates live `WorldDB` during read-only `fence_quote()`; `game_session.gd:671-674, 1681-1688` uses `thien_xu_heat_year` (`-1/yr`) while `market.gd:2718-2733` & `world_economy.gd:1992-2000` use `thien_xu_heat_last_decay_year`; Showcase lots (`market.gd:3056, 3097`) show unadjusted base risk while purchase rolls heat-adjusted risk. | Consolidate onto ONE persisted key (`thien_xu_heat_last_decay_year`, preserved in `sync_player()`, single yearly decay in `world_economy.gd`), remove the extra `-1` in `game_session.gd:1681-1688`, compute effective decayed heat purely (no mutation via `peek_record`) in `effective_black_market_scandal_risk()`, and feed that same heat-adjusted risk to Showcase quotes, Fence quotes, and Shadow Desk UI readout. |

---

### B. Remaining P2 Fixes (`8` Deduplicated Items)

1. **FIFO Shield Drain Parity (`Codex NEW-P2-01`):** Change `FightHudTelegraphs.ward_tracker_drain()` (`fight_hud_telegraphs.gd:1303-1316`) from LIFO to FIFO insertion order (matching `defence_path.hpp:347-388`, standing before cast) — and verify with a real native-produced overlapping-shield fixture in `combat_feel_and_autopsy_test.gd`!
2. **Pure-Arena Suppresses Dao Prep (`Codex R5-P2-01` + `Codex R5-P3-01` + `Swarm P3-1`):** Add explicit `exclude_dao_prep` / `pure_arena` policy in `fighter_compiler.gd:1344-1352` (suppressing persistent preset fallback when pure arena is active), share between preview & execution, AND fix `map_screen.gd:5576-5580` to iterate `formation_presets` as an `Array` (normalizing fuel to `0` & `lay = false` in pure arenas).
3. **Tentative Corroboration L10n Keys (`Codex R5-P2-03`):** Return separate tentative-positive / tentative-negative `text_key`s (`ui.discovery.corroborate_tentative_true`, `ui.discovery.corroborate_tentative_false`) in `discovery.gd:657, 690` with confidence % and remaining witness count instead of reusing definitive confirmation/debunk keys.
4. **Ambush vs. Foreseen Formation Guard Map (`Codex P2-04`):** Build independent gate maps for Foreseen and Ambush presets in `game_query.gd:7211-7270` and switch `diagram_guard`/`node_gate` in `character_window.gd:4893-4896` when toggling presets.
5. **Refining Mode-A & Grade-Elevation Ribbon Honesty + Unbound Eligibility (`Codex NEW-P2-05` + `Codex R5-P3-02`):** Suppress exact delta on random `temper_a` rerolls (`refining_window.gd:2183` / `game_query.gd:10282`), label grade-elevation base-stat delta accurately, and unify `reattune_art` binding eligibility between `query_refining.gd:248`, `refining_window.gd:3181`, and `refinery.gd:2952`.
6. **Fence Cap Visibility (`Swarm P2-1`):** Preserve `fq_reason == "fence_season_cap"` in `query_market.gd:967` (1 line) so items stay visible disabled with the broker's cap notice.
7. **Beast Tide VI Quest Reader (`Swarm P2-2`):** Read `name_key`/`stake_text_key`/`offer_text_key` (with `params`) in `quests_window.gd` for localized Beast Tide defense bounties.
8. **R-12 Unreachable Fallbacks (`Swarm P2-3` + `Swarm P3-2, P3-6`):** Scrub the remaining 7 unreachable `"Att"`/`"LT"` fallback literals in `places_panel.gd:1158-1363`, `"Tier 3-4 arts"` in `fight_screen.gd:3906`, and `"LT"` in `map_screen.gd:15234`.

---

### C. Remaining P3 Polish (`10` Deduplicated Items)

1. **`Opus N2` (Chronicle & Hub VI Locale):** Resolve `class_key` in `loc.gd` `_enrich_chronicle_params()`, pass `hub_id` for `name_vi`/`name_en` in `market.gd:2851, 2934`, and format decimals via `LocaleFormat` (`places_panel.gd:1350, 1357`).
2. **`Opus N3` (Permanent Trait Opposite Replacement):** Guard `npc_traits.gd:1802-1811` so opposite traits (`shaken` vs `battle_hardened`) do not overwrite `authored == true` or `expires < 0` permanent seeded traits.
3. **`Opus N4` (Errand Config Read):** Read `disciple_errand` block first in `ties.gd:1054-1069` (matching `sects_members.json:672+`).
4. **`Opus N5` (World-Sim Trait-Count Verification):** Check `sim-11.md` vs `sim-23.md` raw trait counts (`world_sim.gd:416-428`) to confirm why 15/16 counts matched (deterministic world-seed baseline vs copy error) and record the exact verified counts in `world-sim-60y-post-fix.md`.
5. **`Opus N6` (Mastery Failure Branch L10n):** Map `dao_do_mastery.gd` failure reasons in `game_session.gd:9433-9443` to `ui.dao_do.err_*` keys.
6. **`Codex NEW-P3-02` (First-Snapshot Hegemony Delta):** Leave `prev_hegemony_rank = 0` on the first snapshot (`sect_politics.gd:885-890`) so `rank_delta_available` is `false` until a genuine prior snapshot exists.
7. **`Swarm P3-3` (`scavenge_ruin` Stage-Up Toast):** Forward `minor_stage_up` / `_on_pinnacle_reached()` events in `game_session.gd:3605-3620`.
8. **`Swarm P3-4` (`hint_seclusion_wake_toggles`):** Allow `hint_seclusion_wake_toggles` when `_comparison.visible` (`map_screen.gd:14752, 14832`).
9. **`Swarm P3-5` (Live Locale Refresh on Intervention Card):** Re-translate `_multi_intervention_view_btn` & `_multi_intervention_meditate_btn` inside `_apply_locale()` (`map_screen.gd`).

---

## 3. Recommended Fast Closing Plan (2 Disjoint Lanes + Quick Final Verification)

All `6` P1s + `8` P2s + `9` P3s fit cleanly into **2 disjoint parallel engineering lanes** + **1 `.po`/verification lane** (~10–15 minutes total), after which the working tree will be clean for `git commit` with **0 P0 / 0 P1 / 0 P2**.
