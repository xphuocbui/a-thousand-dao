# Final Round 2 Holistic Council Review — Post-Wave C.5 (`FINAL-ROUND2-COUNCIL-REVIEW.md`)

**Game:** *Ten Thousand Daos* (*Vạn Đạo Trường Sinh* — Godot 4.7.1)  
**Review Date:** 2026-12-13 (live working tree vs base `424313c4d`, clean-room Swarm Council review)  
**Strict Scope (per User Ruling #44):** Everything added or changed across **Waves A + A.5 + B + B.5 + C + C.5 + Final Fixes** (`git diff 424313c4d` + new files/tests/assets). Unrelated pre-existing untouched legacy issues are excluded from all counts.  
**Verification Gates Green at Review Time:** Full 438-unit (`3,371`-case) GdUnit4 sweep, `ui_frontend_rule_test.gd` `3/3` PASS (0 ADR-0006 breaches), `run_l10n_ci.py` PASS (`C_ui=1.0000/1.0000`, `6,420` entries, `K_collision=0`, `G_tofu=0`, `0` raw `LT`/`CP`/`no_heal`/emoji tokens), `verify_wasm.cjs` PASS, `export_cast_ratings --check` PASS (`1,895` entries), `world_sim.gd` 60-year PASS (`|gap|_max=2.45e-07`, `5,000` living, `51 NA / 3 HT`, `226 ms/season`), and 9 retained `1280×720` Vulkan screenshots in `production/qa/evidence/gameplay-polish-2026-12-13/`.

**Council Roster:**
- `@council-chair` — Chair, Moderator & Disk Verifier
- `@playtester-battler` — Combat Compilation (`art_guards`/`plain_order`), Foreseen War Room, Autopsy, Playback & `02`/`03` Screenshots
- `@playtester-rpg` — Buildcraft (`DaoDoScreen`, `WayGraphView`, `WayGlimpseModal`, `SideTreeView`, `FormationBoard`, `CharacterWindow`, `ItemCard`, Concave Respec, `tay_mach_dan`) & `04`/`05`/`08` Screenshots
- `@senior-designer` — Core Loop, Turn Clock, Modal Preflight, Seclusion, Strategic Lenses, Z4 720p (`01` Screenshot), Travel, Discovery & EN/VI R-12 `.po`
- `@playtester-xianxia` — Lv 110 Ascension, Peaceful Retirement 2-Step Confirm, `TribulationScreen` VI/EN Pre-Flight (`06`/`07` Screenshots), Continue-Mode Legacy, `RelationshipsWindow` & Hooks
- `@playtester-gsg` — Sect Endgame, Realized Net Arbitrage, Auctions + Watch, Great Wonders, Evergreen Cycles, Quests (`09` Screenshot) & 60y Macro Sim

*Verification Legend:* `✔` = Directly verified on disk in the live working tree by `@council-chair`.

---

## 1. Overall Verdict & Summary Counts

### Verdict: **`SHIP WITH POLISH`** *(0 P0 Blockers — Recommend a 10-Minute ~19-Line Micro-Patch for 4 Verified `XS` P1s Before Tagging)*

**Executive Summary (Unanimous 5–0 Closure Across All Waves A–C.5):**  
The Gameplay Polish Campaign succeeded end-to-end. Every single **P0** defect from Waves A, B, and C (`SideTree` Phase-7 split, Lv-110 Ascension hook routing, `art_guards`/`plain_order` live FightCore compilation, Foreseen War Room `"preset_id"` switching, and `19` restored out-of-fight `K` capstones with honest `not_run` / `out_of_fight_live` badges) is **100% CLOSED with zero regressions**. Both the **Buildcraft (`@playtester-rpg`)** and **Xianxia (`@playtester-xianxia`)** seats returned **zero P0 and zero P1 (`SHIP`)**, the 60-year `world_sim` economy conserved Spirit Stones to `2.45e-07` across 240 seasons, all 670 diff `.po` keys passed R-12 EN/VI hygiene cleanly, and all 9 retained `1280×720` Vulkan screenshots rendered crisply with zero overlap or clipping.

Only **4 tiny `XS` P1 bugs** (~19 total lines across 2 files: `game_query.gd` and `fight_hud_telegraphs.gd`) remain inside the Wave A–C.5 diff — all 4 Chair-verified on disk, all 4 trivially patchable in minutes:
1. A **1-line** omission in `modal_action_preflight` causing a nagging false `partial_season_lost` popup on `End Turn: Cultivate / Explore / Mission` after any timed NPC action.
2. A **5-line** unit-scale bug in Wave C.5's new ward-depletion tracker firing a false `"WARD BROKEN"` ribbon on Hit #1 of every real ward-shield fight.
3. Two tiny `GameQuery` DTO omissions (**3 lines** + **10 lines**) preventing Wave C.5's `QuestsWindow` `"field"` off-site guard and `SectWindow` Rule 28 eligibility guard from firing in live play (they only triggered in mock-dict unit tests).

| Severity | Total | Code | Gameplay | UI | Content-L10n | Action Recommendation |
|---|---:|---:|---:|---:|---:|---|
| **P0** | **0** | 0 | 0 | 0 | 0 | **Zero blockers!** |
| **P1** | **4** | 2 | 1 | 1 | 0 | **Apply ~19-line `XS` micro-patch before final tag** |
| **P2** | **2** | 0 | 0 | 2 | 0 | Optional `XS` polish in same micro-patch (or post-tag) |
| **P3** | **4** | 2 | 0 | 0 | 2 | Optional hygiene / screenshot fixture cleanup |
| **Total** | **10** | **4** | **1** | **3** | **2** | — |

---

## 2. Full Wave C.5 + Final Fixes Closure Verification Matrix (0 Regressions)

| Domain | Wave C / C.5 Fixes Audited | Status | Key Verified Evidence |
|---|---|---|---|
| **Combat Compilation (`WC-P0-01`)** | `art_guards` + `plain_order` live in GDScript & C++ FightCore; `has_user_guard` bypass; default byte-identity | **CLOSED** `✔` | `fighter_compiler.gd:1121,1228-1321,2034`, `build_file_compiler.gd:661-674`, `build_compiler.hpp:4082,4132`, `art_def.gd:95,101-103`, `diagrams.gd:791-799` |
| **War Room & Autopsy (`WC-P0-02`, `WC-P1-01/02/06`)** | `"preset_id"` routing, non-event `enemy_id_override`, `_clear_fight_prep_async` race fix, `HitBreakdown` `body_sh`/`ward_drain`, non-doubled `maxf` `ward_qi_spent`, localized `sealed_qi`/`pool_empty` | **CLOSED** `✔` | `map_screen.gd:4991,5680-5694,5729-5782,6799`, `fight_screen.gd:7243-7245,8316-8321`, `fight_playback.gd:497,517-521`, `fight_hud_telegraphs.gd:1099-1112` |
| **Buildcraft & Respec (`WC-P1-07/10`)** | Build-aware `ItemCard` across Inventory/Market/Auction/Barter; `way_effect_not_run_map()` (`out_of_fight_live` vs `not_run`); smooth concave subtree respec; `pill_tay_mach_dan.png`; Sustain telemetry | **CLOSED** `✔` | `game_query.gd:77-88,9326-9429,11197-11230`, `query_market.gd:56-81,1217-1256`, `dao_do_tree.gd:972-994`, `way_glimpse_modal.gd:210-305`, `04`/`05` screenshots |
| **Core Loop, Lenses & L10n (`WC-P1-03/04/09`)** | ADR-0006 `GameQuery.diplo_war_lens()` signed `ws` + active filter; `"craft"` + 20 guarded modal verbs; Travel `safe_roads`/talisman parity; 7-stream Seclusion upkeep; Z4 720p 2-row toolbar; R-12 EN/VI `.po` | **CLOSED** `✔` | `game_query.gd:10466-10474,10650-10697`, `map_screen.gd:4359-4381,5271-5289,6836-6867`, `session_multi_runner.gd:632-825`, `01-map-hud-720p.png` |
| **Xianxia, Ascension & Succession (`WC-P1-08/11/13`)** | Lv-110 HUD + `choose()` hook both launch 4-wave `TribulationScreen` replay; Ascension heirloom escrow; Peaceful Retirement 2-step confirm; full VI `TribulationScreen` pre-flight; `reattune_fee_lt` via `peek_purse`; `AdoptableCandidatesStrip` | **CLOSED** `✔` | `map_screen.gd:6247-6256,7164-7185`, `game_session.gd:7844`, `tribulation_screen.gd:1496-2185`, `session_succession.gd:1250-1276`, `relationships_window.gd:314-418`, `06`/`07` screenshots |
| **GSG, Economy, Auctions & 60y Macro (`WC-P1-05/12/14`)** | `AuctionHouse` `"watched"` toggle; 4-branch unreachable auction ETA; anti-flip Sect Treasury + breakthrough herb exclusion; 0-season `quest_deliver` copy; `SectWindow` VI L10n; 60y `world_sim` (`|gap|_max=2.45e-07`, `51 NA / 3 HT`) | **CLOSED** `✔` | `query_market.gd:917`, `market_window.gd:2692-2706`, `auction_house.gd:1913-1927`, `sect_economy.gd:517-583`, `quests_window.gd:785,1458-1492`, `09-quests-journal.png`, `world-sim-60y-seed11.md` |

---

## 3. Remaining In-Scope Findings (Waves A–C.5 Diff Only)

### P0 — None (`0`)

No ship-blocking P0 defects remain across any of the five council seats.

---

### P1 — High-ROI `XS` Fixes (~19 Lines Across 2 Files — Fix Before Tag) (4 Items)

#### [FR2-P1-01] `Gameplay` (Core Loop) — False `partial_season_lost` Preflight Popup on Every `End Turn: Cultivate / Explore / Mission` After Any Timed NPC Action `✔`
- **Source:** `@senior-designer` (#46)
- **Verified Evidence:** `src/gameplay/session/game_query.gd:10580-10593` `✔` defines `is_partial_aware_action = aid_l in ["travel", "closed_door", "closeddoor", "retreat_until_ripe", "retreatuntilripe"]` — omitting `"cultivate"`, `"explore"`, and `"mission"`, even though all three scale smoothly by `InteractionRules.focus_yield_share(season_time_used)` (`game_session.gd:1334,1365,2028,2087`) and never forfeit partial-season time. Because `map_screen.gd:5438-5448` runs preflight on `_try_end_turn`, every normal `End Turn` after a timed NPC interaction (`talk`/`spar`/`teach`/`barter`) fires a false *"Time-Advancing Action Warning"* modal requiring an extra *"Proceed Anyway"* click.
- **Concrete Fix (`XS` — 1 line):** Add `"cultivate"`, `"explore"`, `"mission"` to `is_partial_aware_action` at `game_query.gd:10580-10582`.

#### [FR2-P1-02] `UI` (Combat Replay) — `FightHudTelegraphs.derive_act_transitions()` Seeds Fractional Ward Shield Shares (`0.25`) as Raw HP, Firing False `"WARD BROKEN"` on Hit #1 `✔`
- **Source:** `@playtester-battler` (#48)
- **Verified Evidence:** `src/gameplay/session/game_query.gd:5752, 5758` `✔` serializes `w.shield` and `sh.size` as **fractions of `qi_base`** (e.g., `0.25` = 25% of `linh_luc_base`). Wave C.5's ward-depletion tracker (`src/ui/fight/fight_hud_telegraphs.gd:1168-1206` `✔`) initializes `shield_cur[side_s] = maxf(ward_sum, sh_sum)` (`0.25`) without scaling by `qi_base`, then subtracts raw damage `r["ward_sh"]` (e.g., `18.5`) at `L1202` → `0.0` — firing a **false `"WARD BROKEN"` Act-Transition Ribbon** and spurious Auto-Pace slow-down on Hit #1 of every real fight with a ward shield!
- **Concrete Fix (`XS` — 5 lines):** In `fight_hud_telegraphs.gd:1169-1180`, when `0.0 < raw_sh <= 5.0`, multiply by `qi_base` (`float(end_s.get("linh_luc_base", 0.0))`, falling back to max pulse Qi), preserving pre-scaled synthetic unit-test fixtures (`size: 120.0`).

#### [FR2-P1-03] `Code` (Quests Live Wiring) — `QuestsWindow` `"field"` Off-Site Mission Guard Never Fires in Live Play `✔`
- **Source:** `@playtester-gsg` (#49)
- **Verified Evidence:** `src/ui/windows/quests_window.gd:643-656` `✔` only computes `off_site_mission = true` when `cur.has("off_site")`, `cur.has("at_stage_place")`, `q.has("at_stage_place")`, or `view.get("player_place_id", ...)` is non-empty. Live `GameQuery.quests_journal()` (`src/gameplay/session/game_query.gd:8494-8510` `✔`) and `_quest_entry_view()` (`L8690-8715` `✔`) emit none of those keys, so `off_site_mission` is always `false` in live play (leaving `Perform quest task` enabled off-site on `"field"` quests).
- **Concrete Fix (`XS` — 3 lines):** Emit `"player_place_id": c.location_id` in `GameQuery.quests_journal()` (`L8494`) and `"at_stage_place": (cp == "" or cp == s.player.location_id)` on `cur_stage` in `_quest_entry_view()` (`L8693`).

#### [FR2-P1-04] `Code` (Sect Live Wiring) — `SectWindow` Rule 28 `can_claim_head` / `can_challenge_head` Eligibility Guard Never Fires in Live Play `✔`
- **Source:** `@playtester-gsg` (#49)
- **Verified Evidence:** `src/ui/windows/sect_window.gd:3181-3189, 3233-3242` `✔` check `pend_succ.get("can_claim"/"can_challenge")` or `pol.get("can_claim_head"/"can_challenge_head")`, falling back to `is_elder_or_head` when absent. Live `GameQuery.sect_politics_detail()` (`src/gameplay/session/game_query.gd:10287-10308` `✔`) emits none of those eligibility keys, leaving Rule 28 buttons enabled for Elders failing min realm, standing (`60`), contribution (`1500`), root admission, or cooldown.
- **Concrete Fix (`XS` — ~10 lines):** In `GameQuery.sect_politics_detail()`, evaluate pure `SectMembers.can_challenge_for_head(c, srec, gd, db, now_abs, {"allow_challenge_incumbent": true})` (and uncontested vacancy check) and emit `can_claim_head`, `head_claim_reasons`, `can_challenge_head`, and `head_challenge_reasons`.

---

### P2 — Minor Polish (2 Items: 2 UI)

1. **[FR2-P2-01] `UI` (Ascension Climax) — `TribulationScreen._build_survival_outcome()` Shows Realm-Breakthrough Copy on Lv 110 Ascension Victory (`src/ui/windows/tribulation_screen.gd:3025-3092`):** Displays *"cross into the next realm"* and *"active for the rest of this life"* on surviving the 4-wave `hoa_than_to_ascension` Crucible even though the cultivator just ascended and this mortal life is concluding. Branch on `is_asc_result` to show a celebratory Upper-Realm Ascension banner + escrowed heirloom note (`XS`).
2. **[FR2-P2-02] `UI` (Economy Unreachable Edge) — `EconomyWindow` Treats Unreachable (`travel_seasons == -1.0`) Tournament Venues & Great Wonders as Actionable (`src/ui/windows/economy_window.gd:3109, 3248`):** `tr_s > 0.0` is `false` for `-1.0` (leaving `EnterEvergreenTournamentBtn` enabled on unreachable venues), and `not is_zero_approx(tr_w)` renders an enabled `TravelWonder_` button for `-1.0`. Guard Tournament with `not is_zero_approx(tr_s)` + `"Unreachable"` tooltip for `tr_s < 0.0`, and change Wonders to `tr_w > 0.0` (`XS`).

---

### P3 — Hygiene & QA Fixture Notes (4 Items: 2 Code, 2 Content-L10n)

1. **[FR2-P3-01] `Code` (Fallback Parity) — `DaoDoScreen.preview_respec_subtree()` Standalone Fallback (`src/ui/dao_do/dao_do_screen.gd:2335-2336`):** Standalone fallback still uses the old flat cap instead of `DaoDoTree.subtree_respec_cost_lt()`'s concave curve (live play unaffected because `MapScreen` always binds `subtree_respec_reader -> GameQuery.preview_respec_subtree`).
2. **[FR2-P3-02] `Content-L10n` (Inline Fallbacks) — Hardcoded `"(T%d)"` Tier Tag & Inline `no_heal` Fallbacks (`succession_screen.gd:2078`, `tribulation_screen.gd:1519,1727,1785,1869`):** Live `en.po`/`vi.po` catalogs are 100% clean; localize `"(T%d)"` in `SuccessionScreen` Priority Picker and strip `"no_heal"` from `_t_or` fallback literals in `tribulation_screen.gd`.
3. **[FR2-P3-03] `Content-L10n` (Data Config Drift) — Stale `"stone_share": 0.5` in `assets/data/sects_members.json:376`:** Runtime anti-flip is safely enforced by `sect_economy.gd:519-530`, but updating `sects_members.json:376` to `"stone_share": 0.85, "raw_stone_share": 0.95` aligns JSON config with runtime code.
4. **[FR2-P3-04] `Code` (QA Screenshot Fixture Notes):** All 9 retained `1280×720` Vulkan captures rendered cleanly with zero clipping/tofu, though 3 capture fixtures can be tightened on future runs: `08-character-sustain.png` captured the Character Overview tab instead of Combat (`SustainTelemetrySection`), `02-fight-prep-war-room.png` captured the Foreseen event card prior to opening `FightPrepOverlay`, and `06`/`07-tribulation-preflight-*.png` didn't populate `loadout_warnings`.

---

## 4. Micro-Patch Blueprint (~19 Lines Total Before Final Tag)

If executing a quick final polish pass before tagging, only **2 files** are needed to reach **0 P0 / 0 P1** (plus 2 optional `XS` UI files for P2):
- **`src/gameplay/session/game_query.gd`:** `FR2-P1-01` (1 line at `L10580`), `FR2-P1-03` (3 lines at `L8494, 8693`), `FR2-P1-04` (~10 lines at `L10287-10308`).
- **`src/ui/fight/fight_hud_telegraphs.gd`:** `FR2-P1-02` (5 lines at `L1169-1180` scaling fractional ward shields by `qi_base`).
- *(Optional P2 polish):* `src/ui/windows/tribulation_screen.gd:3025-3092` (`FR2-P2-01`) & `src/ui/windows/economy_window.gd:3109, 3248` (`FR2-P2-02`).
