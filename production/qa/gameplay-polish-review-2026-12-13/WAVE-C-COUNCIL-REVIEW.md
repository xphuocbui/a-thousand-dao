# Post-Wave C Council Review — Final Wave (`WAVE-C-COUNCIL-REVIEW.md`)

**Game:** *Ten Thousand Daos* (*Vạn Đạo Trường Sinh* — Godot 4.7.1)  
**Review Date:** 2026-12-13 (live working tree vs base `424313c4d`, clean-room Swarm Council review)  
**Scope:** Full **Code, Gameplay, UI, and Content/L10n** audit of Wave C (Lanes C1, C2, C3a, C3b, C4a, C4b + Z4 adaptive toolbar fix; `run_l10n_ci.py` PASS `+514` keys `C_ui=1.0000`, `crawl_ui.gd` PASS `675` screens at 1080p/720p EN+VI with `0` runtime/orphan/Wave-C layout findings, all 5 Wave C UI suites green).  
**Council Roster:**
- `@council-chair` — Chair, Adversarial Moderator & Live End-to-End Working-Tree Verifier
- `@playtester-battler` — Lane C1 (`src/ui/fight/**`) + C4a Fight Prep & Duel Wiring
- `@playtester-rpg` — Lane C2 (`src/ui/dao_do/**`, `formation_board`, `character_window`, `item_card_view`, `build_preflight_strip`, `perk_picker_overlay`) + `set_art_guard`/`reorder_plain_art` + C4a Buildcraft Router
- `@senior-designer` — Lane C3a (`map_screen`, `turn_controller`, `map_view`, `focus_comparison`, `places_panel`) + Z4 Toolbar + EN/VI `.po` Copy Quality
- `@playtester-xianxia` — Lane C3b (`tribulation_screen`, `succession_screen`, `relationships_window`) + C4a Lv-110 / Succession Router
- `@playtester-gsg` — Lane C3b (`sect_window`, `economy_window`, `market_window`, `auction_house`, `quests_window`) + C4a Sect/Economy/Quests Router

*Verification Legend:* `✔` = Directly verified on disk in the live working tree by `@council-chair`.

---

## 1. Overall Verdict & Summary Counts

### Verdict: **`NEEDS FIXES`** *(Fast Wave C.5 Pre-Ship Polish Pass — Not `BLOCKED`)*

**Rationale (Unanimous 5–0 Council Consensus):**  
Wave C delivered an impressive, visually disciplined UI/HUD integration: 720p/1080p layout stability (`crawl_ui` 675/675 screens clean, Z4 adaptive toolbar solid), 100% EN/VI `.po` catalog key coverage (`523` keys, 0 token mismatches, 0 tofu/clipping), native `LK_RHYTHM` Composed/Pressing crests, Auto-Pace `2.5× -> 1.0×`, `DaoDoScreen` pre-commit Δ / Benchmark / Subtree & Way leaf respec, `SuccessionScreen` Cave Abode escrow & Priority Picker, and all 40 GSG window action bindings cleanly wired through `MapWindowRouter`.

However, live end-to-end inspection uncovered **2 genuine P0 wiring defects** that isolated widget tests missed — (1) player-configured Formation Guards/Gambits & Plain-Row Priority (`set_art_guard`/`reorder_plain_art`) are **never read by `FighterCompiler` / `BuildFileCompiler` / `Diagrams`** (100% cosmetic in combat), and (2) clicking ANY formation in the Foreseen War Room emits `{"preset_id": pid}` while `MapScreen` reads `"diagram_id"`, **silently wiping the player's formation to Plain Row** — plus **14 surgical `XS–S` P1 bugs** across combat autopsy splits (`body_sh`/`ward_drain`, `2×` `ward_qi_spent`), modal preflight guards (`"brew"` vs `"craft"`), Diplomatic/War lens (`"score"` vs `"ws"`), `AuctionHouse` watch toggle, VI locale leaks on `TribulationScreen`, `SuccessionScreen` `reattune_fee_lt`, Lv-110 event-hook Ascension replay skip, and unwired build-aware `ItemCard` context. A single fast **Wave C.5 stabilization pass** clears all 2 P0 + 14 P1s cleanly for release!

| Severity | Total | Code | Gameplay | UI | Content-L10n | Gate Policy |
|---|---:|---:|---:|---:|---:|---|
| **P0** | **2** | 2 | 0 | 0 | 0 | **Must fix before release** |
| **P1** | **14** | 5 | 3 | 4 | 2 | **Fix in Wave C.5 stabilization pass** |
| **P2** | **11** | 2 | 2 | 4 | 3 | Fix `XS` items in Wave C.5; remainder post-C.5 polish |
| **P3** | **2** | 1 | 0 | 0 | 1 | Wave C.5 regression tests & terminology hygiene |
| **Total** | **29** | **10** | **5** | **8** | **6** | — |

---

## 2. What Wave C Already Nailed (Verified Strengths — Preserve)

1. **Combat Replay, Pacing & War Room Secrecy (`@playtester-battler`):** Native `LK_RHYTHM` Composed/Pressing crests track engine logs strictly with zero guessed-timer drift; Auto-Pace cruises `2.5× -> 1.0×` and yields cleanly to manual speed buttons; 2-Tab Autopsy Scorecard & Missed-Cast seek stay scroll-safe at 720p/1080p; `challenge_for_sect_head` & `enter_evergreen_tournament` duels launch `FightScreen` replay cleanly; secret/tribulation/blind bosses stay 100% veiled; companion War Room toggles wire end-to-end with live odds recompute.
2. **Buildcraft & Respec Ergonomics (`@playtester-rpg`):** `DaoDoScreen` pre-commit Δ, Build Seeds, Benchmark Panel (`win_pct`/`draw_pct`/`score_pct`/`ci_half`), scaled `1..3× Tẩy Mạch Đan` subtree respec, Mastery unallocation, `WayGraphView` leaf respec + `not_run` badges, `SideTreeView` Active/Dormant/preserved-ranks banner, `CharacterWindow` Sustain Telemetry, `FormationBoard` real `formation_power_pct` + warnings, and `BuildPreflightStrip`/`PerkPickerOverlay` C¹ soft-knee copy all align with engine math.
3. **Core Loop, Lenses & Z4 Layout (`@senior-designer`):** `TurnController` `way_glimpse` labels & `travel_safe_roads` passthrough, `ClosedDoor` gross vs retained Tu Vi + 6-stream Projected Upkeep + live `retreat_wake_prefs`, `Z4` 1-row ↔ 2-row adaptive toolbar, Discovery Corroborate/Discard clues, Fastest vs Safest Roads comparison, and idiomatic EN/VI xianxia `.po` coverage (`523` keys, 0 token mismatches).
4. **Xianxia Climax & GSG Windows (`@playtester-xianxia`, `@playtester-gsg`):** Lv 110 Ascension Ritual vs Peaceful Retirement from HUD/`TribulationScreen`, `SuccessionScreen` Priority Picker & Cave Abode escrow, `RelationshipsWindow` `Adopt as Child`, all 40 Sect/Economy/Market/Auction/Quest router actions, `SectWindow` free `"press"` vs priced `"soothe"` levers + Enforcement Hall + Scripture Pavilion + Top 5 `SectWorks`, and Realized Net Arbitrage vs hypothetical routes.

---

## 3. Master Wave C Findings (Categorized by Severity & Dimension)

### P0 — Ship-Blocking Live Wiring Defects (2 Items: 2 Code)

#### [WC-P0-01] `Code` (Lane C2 / Combat) — Pre-Committed Formation Guard/Gambit & Plain-Row Priority (`set_art_guard` / `reorder_plain_art`) Are 100% Cosmetic in Combat `✔`
- **Source:** `@playtester-rpg` (#39)
- **Verified Evidence:**
  - `src/gameplay/session/game_session.gd:6911-6991` persists `player.interaction_flags["art_guards"]` and `["plain_order"]`, and `MapWindowRouter` (`L124-125`) + `CharacterWindow` (`L4459-4518`) display and edit them cleanly.
  - Repo-wide scan `✔` confirms **`src/gameplay/combat/` (`fighter_compiler.gd`, `build_file_compiler.gd`) and `src/gameplay/crafting/diagrams.gd` have `0` references to `art_guards` or `plain_order`**. Player-configured Gambit/Guard triggers (`has_user_guard = true`) and Plain-Row art priority order never reach `FighterProfile` or `FightCore`.
- **Concrete Fix (`S`):** Read `c.interaction_flags.get("art_guards", {})` inside `FighterCompiler` to attach user `guard` + `has_user_guard = true` onto matching regular arts (replacing the default `0.4` AI guard via Wave A's native path), and apply `c.interaction_flags.get("plain_order", [])` to regular art slot ordering for Plain-Row execution. Add a FightCore integration test verifying live combat behavior changes.

#### [WC-P0-02] `Code` (Lane C1 / C4a) — Foreseen War Room Formation Switcher ALWAYS Wipes Formation to Plain Row `✔`
- **Source:** `@playtester-battler` (#41)
- **Verified Evidence:**
  - `src/ui/fight/fight_screen.gd:2709` `✔` emits `fight_prep_changed.emit("set_diagram_preset", {"preset_id": pid})`.
  - `src/ui/greybox/map_screen.gd:5716` `✔` reads `diag_id = str(dp.get("diagram_id", dp.get("id", "")))` — completely ignoring `"preset_id"`. Clicking ANY known Combat Formation in the Foreseen War Room passes `""` to `session.set_diagram_preset("foreseen", "", null)`, silently clearing the player's formation to Plain Row!
- **Concrete Fix (`XS`):** Read `dp.get("preset_id", dp.get("diagram_id", dp.get("id", "")))` at `map_screen.gd:5716` and add a live `FightScreen -> MapScreen` wiring test.

---

### P1 — Must-Fix in Wave C.5 Stabilization Pass (14 Items: 5 Code, 3 Gameplay, 4 UI, 2 Content-L10n)

#### A. Code P1s (5)

1. **[WC-P1-01] `Code` (C1) — `HitBreakdown` Reads Wrong Autopsy Keys (`"body"`/`"drain"` Instead of `"body_sh"`/`"ward_drain"`) `✔`**
   - **Evidence:** `src/ui/fight/fight_screen.gd:8262-8268` `✔` reads `r.get("body", 0.0)` and `r.get("drain", 0.0)` (`has_drain = is_defend or r.has("drain")`), whereas `game_query.gd:5540-5543` serializes `body_sh`, `ward_drain`, and `is_crit`. Body Shield soak always shows `−0` and Ward Drain Qi never renders on live FightCore hits.
   - **Fix (`XS`):** Read `r.get("body_sh", r.get("body", 0.0))` and `r.get("ward_drain", r.get("drain", 0.0))` and include `body_sh`/`ward_drain` in `has_shields`/`has_drain`.

2. **[WC-P1-02] `Code` (C1) — `ward_qi_spent` Is Double-Counted (`2×`) on Both Autopsy Scorecard Tabs `✔`**
   - **Evidence:** `fight_screen.gd:7203-7209` `✔` and `fight_playback.gd:511-518` `✔` sum `ward_paid + ward_drain`, whereas `native/fight_core/src/defence_path.hpp:252-255` `✔` accumulates the exact same `paid` value into both `dfn.ward_paid` and `tel->ward_drain`. Every drain-ward build sees `2×` inflated Ward Qi Spent.
   - **Fix (`XS`):** Use `maxf(ward_paid, ward_drain)` in both files.

3. **[WC-P1-03] `Code` (C3a / C4a) — Modal Pre-Flight Guard Uses Dead Action `"brew"` Instead of `"craft"` & Omits 9 Live Time-Advancing Actions `✔`**
   - **Evidence:** `src/ui/greybox/map_screen.gd:6683-6707` `✔` checks `"brew"` (never emitted; Alchemy routes `"craft"` at `map_window_router.gd:73`) and omits 9 live 1–4 season modal actions: `"craft"`, `"build_work"`, `"raise_abode"`, `"claim_abode"`, `"formation_build"`, `"abode_sleep"`, `"quest_mission"`, `"quest_start_stage"`, and `"seal_phu_bao"`.
   - **Fix (`XS`):** Replace `"brew"` with `"craft"` and add all 9 remaining season-advancing modal actions to `L6686-6699`.

4. **[WC-P1-04] `Code` (C3a) — `modal_action_preflight("travel")` Drops `safe_roads` Passed by `MapScreen` `✔`**
   - **Evidence:** `map_screen.gd:5476` passes `"safe_roads": turn.travel_safe_roads`, but `src/gameplay/session/game_query.gd:10233-10235` `✔` calls `Travel.estimate_journey_risk(..., {"current_abs_season": now_s}, ...)` without forwarding `"safe_roads"`, causing longer Safest-Roads routes to miss threatened quest deadlines and watched auctions.
   - **Fix (`XS`):** Forward `"safe_roads": bool(opts.get("safe_roads", false))` into `Travel.estimate_journey_risk()`.

5. **[WC-P1-05] `Code` (C3b / C4a) — `AuctionHouse` Header Watch Toggle Permanently Broken (`auction_view` Omits `"watched"`) `✔`**
   - **Evidence:** `auction_house.gd:666-683` reads `bool(v.get("watched", false))` and emits `watch_auction([_auction_id, not is_watched])`, but `src/gameplay/session/query_market.gd:847-878` `✔` never populates `"watched"` in `auction_view()`. Clicking Watch sets `watched = true` in DB, stays stuck on `"Watch Auction"`, and can never toggle off.
   - **Fix (`XS`):** Add `"watched": bool(auc.get("watched", false))` to `QueryMarket.auction_view()`.

#### B. Gameplay P1s (3)

6. **[WC-P1-06] `Gameplay` (C1 / C4a) — Foreseen War Room Shows `"Unknown Opponent"` (Ambush Fallback) in Every NPC Challenge & Quest Combat Stage `✔`**
   - **Evidence:** `src/ui/greybox/map_screen.gd:5050-5051,5749-5752,6648-6653` `✔` call `GameQuery.fight_prep_context(session, -1, "foreseen", odds_d)` with `choice_index = -1` and no pending event, so `_enemy_intel_summary(s, "", ...)` returns `available: false` before `prep_ctx["enemy_id"]` is patched afterward (`L6650` also omits `"enemy_id"` from `_pending_prep_action`). Every NPC Challenge and Quest Combat War Room shows *"Unknown Opponent — Ambush"*.
   - **Fix (`XS`):** Add optional `enemy_id_override: String = ""` to `GameQuery.fight_prep_context(...)`, store `"enemy_id"` on `_pending_prep_action`, and pass it at all 3 call sites.

7. **[WC-P1-07] `Gameplay` (C2 / C4a) — Build-Aware `ItemCard` (`Matches N active arts` + `Δ Power`) Never Activates in Live Inventory, Market, Auction, or Barter Views `✔`**
   - **Evidence:** `ItemCard._build_compare()` (`item_card.gd:1076-1085`) requires `player`, `active_art_tags`, `delta_power`, or `build_delta` in `ctx`. Neither `GameQuery._build_item_card()` (`src/gameplay/session/game_query.gd:61-78` `✔`) nor `QueryMarket._market_card_ctx()` (`src/gameplay/session/query_market.gd:1132-1146` `✔`) passes any of them — so `CompareMatchedArtsBadge` and `CompareDeltaPowerBadge` never render in live inventory or shop views.
   - **Fix (`S`):** Precompute `active_art_tags` once per query in `GameQuery.inventory()` and `QueryMarket._equip_ctx()`, and pass `active_art_tags` + `player`/`db`/`tree`/`sheet` into `ctx` whenever `compare_against` is set.

8. **[WC-P1-08] `Gameplay` (C3b / C4a) — Triggering Ascension From Lv-110 Event Hooks (`choose`) Skips the 4-Wave `TribulationScreen` Replay `✔`**
   - **Evidence:** `src/ui/greybox/map_screen.gd:7004-7031` `✔` only opens `_open_full("tribulation", "result")` when `done_action == "attempt_ascension"`. Choosing Ascension inside `ev_hook_pinnacle_hoa_than_110` or `ev_hook_pinnacle_ascend_revisit` runs `done_action == "choose"`, skips `L7004`, hits `L7028-7031`, and jumps straight to `SuccessionScreen` without playing the 4-wave Tribulation replay!
   - **Fix (`XS`):** Extend `map_screen.gd:7004-7013` to also open `_open_full("tribulation", "result")` when `done_action == "choose"` and `bool(result.get("ascension_routed", false))` with non-bypassed `result.tribulation.waves`.

#### C. UI P1s (4)

9. **[WC-P1-09] `UI` (C3a) — Diplomatic/War Strategic Map Lens Reads Wrong Key `"score"` Instead of `"ws"` & Omits Ended-War Filter `✔`**
   - **Evidence:** `src/ui/greybox/map_screen.gd:4428-4445` `✔` reads `int(wd.get("score", 0))` (real key is `wd["ws"]`) and never filters `ended == true` / `status != "active"` — displaying `(score 0)` forever for every war and leaving ended wars painted active.
   - **Fix (`XS`):** Read `int(wd.get("ws", 0))` and skip rows where `ended == true` or `status != "active"`.

10. **[WC-P1-10] `UI` (C2) — `WayGlimpseModal` Shows ZERO `not_run` Badges When Offering Permanent Ways With Restored Out-of-Fight Capstones `✔`**
    - **Evidence:** `src/ui/dao_do/way_glimpse_modal.gd` `✔` has `0` references to `not_run`. Players commit a permanent 1-of-4 Dao Way slot inside `WayGlimpseModal` with no warning that its signature capstone is currently `not_run: true` (`WayGraphView` only warns *after* commitment). Also `map_screen.gd:6404` omits `_dao_do_screen.way_effect_not_run`.
    - **Fix (`XS`):** Pass `effect_not_run` into `WayGlimpseModal.build_view()`, render a compact `ui.way.not_run_badge` pill on any `not_run` capstone offer card, and set `_dao_do_screen.way_effect_not_run` directly in `map_screen.gd:6404`.

11. **[WC-P1-11] `UI` (C3b) — `SuccessionScreen` Re-Attune Fee Is ALWAYS `0` (Never Populated) + Zero Affordability Warning `✔`**
    - **Evidence:** Repo-wide scan `✔` confirms **`0` code in `src/gameplay/` populates `reattune_fee_lt` or `abode_reattune_fee_lt`** read by `succession_screen.gd:1643-1728`. `AbodeEscrowModeReattune` never shows the actual LT fee or warns when the heir cannot afford it (silently downgrading `-1 grade` on commit).
    - **Fix (`XS`):** Compute `reattune_fee_lt` (via `SessionSuccession.abode_reattune_fee(...)`) and `reattune_affordable` in `SessionSuccession.preview_heir_estate()`, and disable/warn on `AbodeEscrowModeReattune` when unaffordable.

12. **[WC-P1-12] `UI` (C3b) — Unreachable Continental Auctions Print `"Arrival: -1s (Too late)"` in `MarketWindow` & `AuctionHouse` `✔`**
    - **Evidence:** `src/ui/windows/market_window.gd:2691-2699` `✔` omits the `ca_arr < 0` check, and `src/ui/windows/auction_house.gd:1911-1915` `✔` omits BOTH `is_here` and `ca_arr < 0` — printing `"Arrival: -1s (Too late)"` / `"Di chuyển: -1 mùa (Không kịp)"` for unreachable venues (and `"Arrival: 0s (In time)"` locally in `AuctionHouse`), unlike `economy_window.gd:2954-2965`.
    - **Fix (`XS`):** Mirror `EconomyWindow`'s 4-branch `is_here` / `ca_arr < 0` / `ca_in_time` / `too_far` logic in both `MarketWindow` and `AuctionHouse`.

#### D. Content-L10n P1s (2)

13. **[WC-P1-13] `Content-L10n` (C3b) — Vietnamese (`vi`) Locale Renders Raw English Across the Entire `TribulationScreen` Pre-Flight Panel `✔`**
    - **Evidence:** `src/ui/windows/tribulation_screen.gd:1470-1484` `✔` `_suppressed_category_label()` matches `"regen"`/`"leech"`/`"pill"`, missing `TribulationRules.inspect_loadout_warnings()`'s actual keys (`"health_regen"`, `"life_leech"`, `"pill_heal"`, `"healing_bonus"`). Additionally, `inspect_loadout_warnings()` always populates `hp_carry_note.text`, `qi_recovery_note.text`, `dao_tam_readiness.summary`, `wave_domains[*].label`, and `checks[*].{label,detail}` with hardcoded English — making `tribulation_screen.gd`'s VI fallbacks 100% dead code in VI locale!
    - **Fix (`S`):** Match the real category keys in `_suppressed_category_label()` and format `hp_carry_note`, `qi_recovery_note`, `dao_tam_readiness`, `wave_domains`, and `omen_checklist.checks` through localized `_t(...)` keys driven by structured fields.

14. **[WC-P1-14] `Content-L10n` (C3b) — `QuestsWindow` Still Labels 0-Season `quest_deliver` as `"(1 season)"` / `"(1 mùa)"` `✔`**
    - **Evidence:** `src/ui/windows/quests_window.gd:714` `✔` still renders `"ui.quests.giao_nop_vat_pham_1_mua"` (*"Deliver items (1 season)"* / *"Giao nộp vật phẩm (1 mùa)"*) even though Wave B made `quest_deliver` 0 seasons (`seasons_spent == 0`).
    - **Fix (`XS`):** Update button key/strings to *"Deliver items (0 seasons)"* / *"Giao nộp vật phẩm (0 mùa)"* (or drop the 1-season suffix).

---

### P2 — Polish & Edge Cases (11 Items: 2 Code, 2 Gameplay, 4 UI, 3 Content-L10n)

1. **[WC-P2-01] `Code` (C2) — `CharacterWindow` Formation Guard/Order Local Caches Never Reset & Mix Non-Regular Arts (`character_window.gd:238-239,4461-4516`):** Clear `_art_guard_presets`/`_plain_row_order` on `reset_session()`, always hydrate from `f["plain_order"]`/`f["art_guards"]`, and restrict `_plain_row_order` to regular arts (`XS`).
2. **[WC-P2-02] `Code` (C1) — `Ward Broken` Act Ribbon Cannot Reconstruct on Scrub/Seek or Slow Auto-Pace (`fight_hud_telegraphs.gd:166`, `fight_playback.gd:103`):** Derive ward-shatter timestamps from shield depletion in `derive_act_transitions()`/`from_fight()` (`S`).
3. **[WC-P2-03] `Gameplay` (C3a) — `modal_action_preflight` Still Omits Partial-Season Waste (`season_time_used > 0`) Warning (`game_query.gd:10255-10360`):** Append a `partial_season_lost` warning for full-season modal actions when `s.season_time_used > 0.0` (`XS`).
4. **[WC-P2-04] `Gameplay` (C3b) — `RelationshipsWindow` `Adopt as Child` Unreachable for Unparented Orphans Without Existing Ties (`relationships_window.gd:251-258,936-965`):** Add a compact `"Adoptable Candidates"` strip (or expose in `PersonPanel`) so unparented local orphans without prior ties can actually be adopted (`S`).
5. **[WC-P2-05] `UI` (C3a) — Travel Card Utility-Talisman Block Uses Stale Fastest-Only `rec` Stats (`map_screen.gd:5318-5330`):** Source `travel_talismans` base stats from live `travel_eg` so Safest Roads & Beast Tides don't desync (`XS`).
6. **[WC-P2-06] `UI` (C3b) — `QuestsWindow` Mission Stages Omit `presence: "field"` vs `"remote"` Badge & Off-Site Disable (`quests_window.gd:638-722`):** Show presence badge and disable off-site `"field"` mission button with location hint (`XS`).
7. **[WC-P2-07] `UI` (C3b) — Prematurely Enabled `CommitButton`s (`EconomyWindow` Tournament, `SectWindow` Rule 28) + Missing Travel Button on `WonderRow_` (`economy_window.gd:3109-3228`, `sect_window.gd:3124,3160`):** Disable Tournament button when `tr_s > 0.0`, gate Rule 28 buttons on `can_challenge_for_head()` reasons, and add a quick `"Travel"` button on `WonderRow_` (`XS`).
8. **[WC-P2-08] `UI` (C3b) — Minor `SuccessionScreen` / `TribulationScreen` Polish (`succession_screen.gd:471`, `tribulation_screen.gd:826-838,2487`):** Localize `"(Plot %d)"`, surface `fresh_karma_breakdown` in Karma summary, fix `_infer_step_realms` `hoa_than_to_ascension` → `Vector2i(4, 4)`, and update Ascension survival `ContinueAfterTribulation` tooltip (`XS`).
9. **[WC-P2-09] `Content-L10n` (C1) — Unlocalized `"Fatigue"`/`"Ward"` Breakdown Labels & Missing `"sealed_qi"`/`"pool_empty"` Hold Tags (`fight_playback.gd:493,520`, `fight_hud_telegraphs.gd:1066-1136`):** Localize `"fatigue"`/`"__ward__"` labels in `fight_screen.gd:7458` and add `"sealed_qi"`/`"pool_empty"` EN/VI cases to `classify_hold_reason()` (`XS`).
10. **[WC-P2-10] `Content-L10n` (C2) — Vietnamese `"Δ Chiến lực"` Bleeds Into English Locale (`en.po:17452,18076`) + `PerkPickerOverlay` Fallback (`perk_picker_overlay.gd:405`):** Change EN strings to `"Δ Combat Power"` and route `perk_picker_overlay.gd:405` through `Loc` (`XS`).
11. **[WC-P2-11] `Content-L10n` (C3b) — Hardcoded English & Raw Snake-Case Codes in VI Locale (`sect_window.gd:2739,2891,3242`, `quests_window.gd:1378`):** Localize vassal states (`Loyal`/`Restless`/`Defiant`), CP/LT tooltip facts, and unreachable reason codes (`place_closed`, `missing_place`, `unreachable`) (`XS`).

---

### P3 — Terminology Hygiene & Wave C.5 Regression Tests (2 Items: 1 Code, 1 Content-L10n)

1. **[WC-P3-01] `Content-L10n` (C3a) — Minor Terminology Polish (`assets/l10n/ui/{en,vi}.po`):** Replace `"Arena Benchmark"`/`"Pure-arena"` → `"Duel Benchmark"`/`"Pure-duel"` (Ruling #5 spatial hygiene), `"logarithmic"`/`"logarit"` → `"diminishing"`/`"giảm dần"`, and `"Secret Domain"` → `"Secret Realm"` (`XS`).
2. **[WC-P3-02] `Code` (C1–C4a) — Wave C.5 End-to-End Integration Tests:** Add focused GdUnit4 tests verifying: (a) live `FighterCompiler` execution of `art_guards`/`plain_order`, (b) `FightScreen -> MapScreen` `set_diagram_preset` (`"preset_id"`), (c) `HitBreakdown` `body_sh`/`ward_drain` & non-doubled `ward_qi_spent`, (d) `AuctionHouse` `watched` toggle round-trip, (e) `choose()` Lv-110 Ascension opening `TribulationScreen` result, and (f) build-aware `ItemCard` in `GameQuery.inventory()` / `QueryMarket`.

---

## 4. Recommended Wave C.5 Stabilization Split (3 Tiny Parallel Lanes)

All **2 P0 + 14 P1s** (plus quick `XS` P2s) fit into **3 clean non-overlapping lanes**:
- **Lane C5-Combat & Buildcraft:** `WC-P0-01` (wire `art_guards`/`plain_order` in `FighterCompiler`), `WC-P0-02` (`map_screen.gd:5716` `"preset_id"`), `WC-P1-01` (`HitBreakdown` `body_sh`/`ward_drain`), `WC-P1-02` (`maxf` `ward_qi_spent`), `WC-P1-06` (`fight_prep_context` `enemy_id_override`), `WC-P1-07` (`inventory`/`market` `active_art_tags` + `ItemCard` compare ctx), `WC-P1-10` (`WayGlimpseModal` `not_run` pill), `WC-P2-01`, `WC-P2-02`, `WC-P2-09`, `WC-P2-10`.
- **Lane C5-Map, Preflight & GSG Windows:** `WC-P1-03` (`"craft"` + 9 modal preflight actions), `WC-P1-04` (`modal_action_preflight` `safe_roads`), `WC-P1-05` (`auction_view` `"watched"`), `WC-P1-09` (Diplo/War lens `"ws"` + active-war filter), `WC-P1-12` (`MarketWindow`/`AuctionHouse` `ca_arr < 0` + `is_here`), `WC-P1-14` (`QuestsWindow` 0-season `quest_deliver`), `WC-P2-03`, `WC-P2-05..07`, `WC-P2-11`, `WC-P3-01`.
- **Lane C5-Tribulation, Succession & Relationships:** `WC-P1-08` (`choose()` Lv-110 `ascension_routed` → `TribulationScreen` replay), `WC-P1-11` (`preview_heir_estate` `reattune_fee_lt` + affordability), `WC-P1-13` (`TribulationScreen` VI localization for categories + pre-flight/omen text), `WC-P2-04`, `WC-P2-08`.
