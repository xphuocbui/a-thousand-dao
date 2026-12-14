# Independent Phase 0 Blind Audit #8 — Systems #50 (Observer & God Mode) and #51 (All-Agent Tiered NPC Agency & Emergent Arcs)

- **Audit Date:** 2026-12-14
- **Audit Scope:** Complete Phase 0 package — Primary GDDs (`#50`, `#51`), Architecture & ADRs (`ADR-0017`, `ADR-0007`, `ADR-0011`, `ADR-0014`, `architecture.md`), UX Specs (`observer-and-chronicle.md` + 8 synced UX specs), Master Implementation Plan (`living-world-observer-god-mode.md`), Entity Registry (`entities.yaml`), Systems Index (`systems-index.md`), and all 8 substantively amended upstream GDDs — audited cold-eyes directly against live `src/`, `assets/data/`, `tests/`, `design/art/art-bible.md`, and pinned Godot 4.7 references (`docs/engine-reference/godot/VERSION.md`, `modules/ui.md`).
- **Isolation Compliance:** Conducted strictly without inspecting `design/gdd/reviews/`, `production/session-state/`, or git history.

---

## 1. Executive Verdict & Summary Table

### **Verdict: `CONDITIONAL`**

The Phase 0 design, architecture, UX, and implementation plan package for Systems `#50` and `#51` is unusually thorough and well-grounded in the real codebase — with **zero `P0` blockers** across determinism, `MoneyLedger` conservation, `SAVE_VERSION = 3` backward compatibility, 2-slot `X → X + 2` rating/auction-mirror pipelining, `ADR-0006` facade isolation, `1280×720` pixel budgets, Art Bible compliance, and Godot 4.7.1 UI APIs.

However, live-code verification surfaced **3 concrete, narrowly scoped `P1` spec-to-code defects** that will cause silent functional bugs if implemented as written (`P1-1` broken `tick_breakthrough` / `ScriptedWorldEvents` Auto-Pause filter; `P1-2` 15-field vs 19-field W8 sidecar schema drift, nonexistent `MapSaveCoordinator._save_rows()`, and detached-Observer `"Qi Refining Layer 1"` misrendering in `GameMenu`; `P1-3` omitted `session_persistence.gd:583-588` guard spuriously latching `death_reloaded = true` on reloading legitimate One-Life `POST_DEATH_OBSERVER` saves). Once these 3 `P1` items (and ideally the 4 high-ROI `P2` hardening items) are patched, the package is **`READY FOR ADR-0017 ACCEPTANCE`**.

| Severity | Count | Gate Impact |
|---|---:|---|
| **P0 (Critical / Blocker)** | **0** | None |
| **P1 (Major / Must Fix Before Implementation)** | **3** | Must fix before accepting `ADR-0017` / starting Story 1.0 |
| **P2 (Moderate / High-ROI Polish)** | **4** | Recommended fix alongside P1s before Phase 1 kickoff |
| **P3 (Minor / Recommendation)** | **2** | Optional cleanup |
| **Total** | **9** | **`CONDITIONAL`** |

---

## 2. Detailed Findings

### P0 — Critical / Blockers

*None (`0` findings).*

---

### P1 — Major / Must Fix Before Implementation

#### `P1-1`: Auto-Pause Breakthrough Trigger Filters Read Nonexistent Top-Level `data["realm_index"]` — Silently Never Firing on Live `WorldTicker` `tick_breakthrough` or `ScriptedWorldEvents` `"breakthrough"` Events
- **Affected Package Files:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:224, 229`
  - `design/ux/observer-and-chronicle.md:348, 353`
  - `production/plans/living-world-observer-god-mode.md:95, 100`
- **Live-Code Evidence:**
  - `src/gameplay/world/world_ticker.gd:796-803` and `src/gameplay/world/world_ticker_s2.gd:289-292` log breakthroughs by passing `{"a": pid_s, "realm": realm_names[new_rl], "realm_index": new_rl}` as the `refs` parameter to `_demographics.log_event(year, season, "tick_breakthrough", texts, refs)`.
  - `src/gameplay/world/world_ticker_demographics.gd:1273-1302` passes `{"refs": refs, "news": ..., "text_key": text_key, "text_params": text_params}` as `data` to `_db.log_event(...)` — placing `realm_index` inside **`data["refs"]["realm_index"]`** and **`data["text_params"]["realm_index"]`**, **NOT** at top-level `data["realm_index"]`.
  - `src/gameplay/world/world_db.gd:3036-3045` persists `rec["data"] = data.duplicate(true)` verbatim without flattening `refs` into `data`.
  - `src/gameplay/world/scripted_world_events.gd:1874-1888` logs `"breakthrough"` chronicle events with `data = {"id", "tier", "authored", "scripted", "chronicle", "newsworthy", "scripted_event_id", "branch_id", "cast_key", "text_vi", "text_en", "headline_vi", "headline_en"}` — containing **zero** `realm_index` key anywhere in `data`.
- **Concrete Impact:** Both default-ON (`story` preset) Auto-Pause filters specified in the canonical 13-key catalog — Row 3 `world_realm_ascension_hoa_than_plus` (`int(data.get("realm_index", -1)) >= 4`) and Row 8 `watched_npc_realm_breakthrough` (`int(data.get("realm_index", 0)) >= 1`) — evaluate to `-1` and `0` respectively on **100% of live `WorldTicker` `tick_breakthrough` and `ScriptedWorldEvents` `"breakthrough"` events**, silently disabling two core Auto-Pause triggers (`AC-OG-08`).
- **Exact Recommended Fix:**
  1. Update Row 3 and Row 8 across `ADR-0017:224,229`, `observer-and-chronicle.md:348,353`, and `Master Plan:95,100` to extract `realm_index` via a canonical helper reading:
     - `data.get("realm_index", null)` (for new emitters), else
     - `data.get("refs", {}).get("realm_index", null)` (or `data.get("text_params", {}).get("realm_index", null)` for shipped `WorldTicker` `tick_breakthrough`), else
     - for `ScriptedWorldEvents` `"breakthrough"` events lacking numeric `realm_index`, `int(db.peek_record("people", str(ev.people[0])).get("realm_index", -1))` when `ev.people` is non-empty.
  2. Add a Story 1.3 GdUnit regression test in `observer_clock_and_pause_test.gd` exercising real `WorldTicker` `tick_breakthrough` events at `realm_index == 4` and `realm_index == 1` to prove both triggers fire.

---

#### `P1-2`: W8 `meta/<slot>.json` Sidecar Schema Contradiction ("15 Typed Fields" Drops 4 Shipped Live i18n Fields), Detached Observer `"Qi Refining Layer 1"` Misrendering in `GameMenu`, and Nonexistent `MapSaveCoordinator._save_rows()`
- **Affected Package Files:**
  - `design/gdd/observer-god-mode.md:197`
  - `design/gdd/save-load.md:184`
  - `design/ux/game-menu.md:109-110, 223, 231, 295`
  - `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:270, 413`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:106, 614, 637`
  - `production/plans/living-world-observer-god-mode.md:120, 130, 226`
- **Live-Code Evidence:**
  - `src/ui/greybox/map_save_coordinator.gd:106-112` and `L308-319` (`sidecar_meta()`) ALREADY write and allowlist **17 shipped typed fields**: `name`, `date`, `realm`, **`year`**, **`season`**, **`realm_index`**, **`stage`**, `time`, `unix`, `playthrough_mode`, `playthrough_status`, `version`, `map_version`, `provinces_version`, `world_data_version`, `save_mtime`, `save_size` (currently lacking only `seed` and `sandbox_mode`). Adding `seed` + `sandbox_mode` produces **19 canonical typed fields**, not 15.
  - `src/ui/windows/game_menu.gd:1750-1772, 1818-1837` actively reads `year`, `season`, `realm_index`, and `stage` in `format_save_row_date()`, `format_save_row_realm()`, `_save_realm_index()`, and `_save_season_sym_id()` for W8 localized save-card rendering.
  - **Active Detached-Observer UI Bug:** `src/ui/greybox/map_save_coordinator.gd:312-316` unconditionally writes `"realm_index": int(snap.get("realm_index", 0)), "stage": int(snap.get("stage", 0))`. When a detached `"observer"` save (`player == null`) has `realm_index: 0, stage: 0` in its sidecar, `src/ui/windows/game_menu.gd:1825-1837` checks `if s.has("realm_index") and s.has("stage"):` **before** checking `s["realm"]` and formats `r_idx == 0` as `"Qi Refining Layer 1"` (`realm.qi_refining_full`), while `_save_realm_index()` (`L1750-1752`) returns `0` so `_add_save_emblem()` (`L1728-1732`) draws the Qi Refining realm crest — completely overriding `"Observer View"`.
  - **Nonexistent Method Name:** `ADR-0011:413`, `ADR-0017:106`, and `Master Plan:120, 130, 226` cite `MapSaveCoordinator._save_rows()`, which does not exist; the live method is **`MapSaveCoordinator.build_save_rows(saves_dir, versions)`** (`src/ui/greybox/map_save_coordinator.gd:54`), wrapped by `MapScreen._save_rows()` (`src/ui/greybox/map_screen.gd:9817`).
- **Concrete Impact:** Following the documented "15 typed fields" allowlist breaks W8 localized date/realm rendering for all mortal saves; keeping shipped `sidecar_meta()` without a detached `realm_index` guard misrenders every Observer save row in `GameMenu` as `"Qi Refining Layer 1"`.
- **Exact Recommended Fix:**
  1. Update all 6 documents to specify the **19 canonical typed fields** (`name, date, realm, year, season, realm_index, stage, time, unix, playthrough_mode, playthrough_status, version, map_version, provinces_version, world_data_version, save_mtime, save_size, seed, sandbox_mode`) and replace `MapSaveCoordinator._save_rows()` with `MapSaveCoordinator.build_save_rows()` (and `MapScreen._save_rows()` where referencing the screen wrapper).
  2. Specify in `ADR-0011`, `game-menu.md`, and Story 1.0/1.4 that for `playthrough_status == "observer"`, `sidecar_meta()` writes `realm_index: -1, stage: -1` (and localized fallback `realm`) AND `GameMenu.format_save_row_realm()` / `_save_realm_index()` checks `str(s.get("playthrough_status", "")) == "observer" or int(s.get("realm_index", -1)) < 0` to display localized `"Observer View"` and an Observer emblem instead of Qi Refining crest `0`.

---

#### `P1-3`: `session_persistence.gd:583-588` Omitted from Null-Player / Observer Load Audit — Spuriously Latches `death_reloaded = true` When Reloading Legitimate One-Life `POST_DEATH_OBSERVER` Saves
- **Affected Package Files:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:614`
  - `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:417`
  - `production/plans/living-world-observer-god-mode.md:119, 166`
- **Live-Code Evidence:**
  - `src/gameplay/session/session_persistence.gd:583-588`:
    ```gdscript
    if not s.life_over and s.playthrough_mode == KarmicRules.MODE_ONE_LIFE:
        if (
            s.playthrough_id == ""
            or Achievements.should_mark_death_reloaded(s.playthrough_mode, s.playthrough_id, s.codex_store)
        ):
            s.death_reloaded = true
    ```
  - When a legitimate `MODE_ONE_LIFE` mortal life ends, `SessionSuccession.end_life()` records that life in `s.codex_store.lives` keyed by `s.playthrough_id`. Selecting *"Keep Watching World"* transitions into `POST_DEATH_OBSERVER`, keeping `s.playthrough_mode == "one_life"` and `s.playthrough_id` while **clearing `s.life_over = false`** (`#50` Rule 2, `ADR-0017` §1).
  - When that `POST_DEATH_OBSERVER` save is later saved and reloaded, `not s.life_over and s.playthrough_mode == KarmicRules.MODE_ONE_LIFE` evaluates to `true`, and `Achievements.should_mark_death_reloaded()` (`src/gameplay/meta/achievements.gd:80-85`) returns `true` because `codex_store.has_life_for_playthrough(playthrough_id)` is `true` — **spuriously mutating `s.death_reloaded = true`**!
  - The explicit Story 1.0 audit line list (`L43, L122, L176, L248, L316-369, L409, L485-486, L500-518, L548-578, L594-606`) skips `L583-588` completely.
- **Concrete Impact:** Corrupts `s.death_reloaded` on every reloaded One-Life `POST_DEATH_OBSERVER` save, falsely branding an honest post-death observer playthrough as save-scummed.
- **Exact Recommended Fix:**
  1. Add `L583–588` to the Story 1.0 `session_persistence.gd` audit list in `ADR-0017:614`, `ADR-0011:417`, and `Master Plan:119`, guarding line 583 as:
     `if not s.life_over and not s.is_observer_mode() and s.playthrough_mode == KarmicRules.MODE_ONE_LIFE:`
  2. Add a One-Life death → `POST_DEATH_OBSERVER` → save → reload assertion in `post_death_escrow_and_modes_test.gd` confirming `s.death_reloaded == false`.

---

### P2 — Moderate / High-ROI Polish

#### `P2-1`: Live `LandQi.stacked_density()` Call-Site Count Is `11` (Not `10`), Plus Minor Line Precision on `game_query.gd:743`
- **Affected Package Files:**
  - `design/gdd/observer-god-mode.md:143, 330, 432`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:16, 172, 448, 576, 621, 637`
  - `production/plans/living-world-observer-god-mode.md:26, 84, 243, 249, 258, 435`
- **Live-Code Evidence:**
  - Full codebase scan of `src/` yields **11** live `LandQi.stacked_density()` call sites (excluding the definition at `src/gameplay/world/land_qi.gd:193`): `src/debug_terminal/terminal_views.gd:1332`, `src/gameplay/cultivation/cultivation_rules.gd:37`, `src/gameplay/session/game_query.gd:864, 944, 4066`, `src/gameplay/session/game_session.gd:3757, 7986, 8010`, `src/gameplay/world/great_projects_sim.gd:1000`, `src/gameplay/world/talent_place.gd:89`, and `src/gameplay/world/world_ticker.gd:231`.
  - `Master Plan:243` literally enumerates all 11 call sites in parentheses while labeling them `"all 10 live call sites"`.
  - Additionally, the remote-place `CultivationRules.rate_per_season(` call in `src/gameplay/session/game_query.gd` begins on line **`743`** (`744` is the argument line).
- **Concrete Impact:** Low implementation risk (Story 2.0 mandates a repo-wide grep/lint check), but miscounting 10 vs 11 invites implementer confusion when auditing call sites manually.
- **Exact Recommended Fix:** Change `"all 10 live"` → `"all 11 live"` across `#50`, `ADR-0017`, and `Master Plan` (explicitly listing all 11 sites where enumerated) and update `game_query.gd:744` → `game_query.gd:743-744`.

---

#### `P2-2`: `design/gdd/save-load.md:193` Post-Load Modal Routing Omits the `"observer"` Branch (Drifts from `design/ux/game-menu.md:72`)
- **Affected Package Files:**
  - `design/gdd/save-load.md:193` (vs `design/ux/game-menu.md:69-74` and `design/gdd/save-load.md:168`)
- **Evidence:** `save-load.md:168` adds `"observer"` to canonical `playthrough_status` and `game-menu.md:72` specifies branch `3. playthrough_status == "observer" → loads MapScreen in the restored Observer Mode strictly paused...`, but `save-load.md:193` (`Post-load UI modal routing (_on_load_done())`) still enumerates only `(a) succession`, `(b) ended`, and `(c) perk_pick`, omitting `"observer"`.
- **Concrete Impact:** Minor spec drift between `#5` Save/Load GDD and `game-menu.md` on `_on_load_done()` routing.
- **Exact Recommended Fix:** Insert `(c) else if playthrough_status == "observer", load MapScreen in the restored Observer Mode strictly paused (queuing save["frontend"].observer_last_run_speed for Resume and opening observer_drawer_open only when sandbox_mode == true)` into `save-load.md:193` and shift `perk_pick` to `(d)`.

---

#### `P2-3`: Explicitly Extend `WorldTickerPruning._is_protected_event_header()` and `_has_chronicle_or_biography_event()` for `divine: true` / `"divine_intervention"` Events
- **Affected Package Files:**
  - `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:435`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:192, 615`
  - `production/plans/living-world-observer-god-mode.md:144`
- **Live-Code Evidence:**
  - `src/gameplay/world/world_ticker_pruning.gd:296, 359-393` (`_is_protected_event_header`) and `L89-111` (`_has_chronicle_or_biography_event`) check `ev_type in ["chronicle", "hidden", "realm_breakthrough", "tribulation", "codex_milestone", "sect_founded", "sect_fallen", "npc_dao_way", "dao_glimpse", "dao_capstone"]` and `data.chronicle / secret / tier / id / milestone / milestone_id / fact`, but do **not** check `data.get("divine", false)` or `ev_type == "divine_intervention"`.
- **Concrete Impact:** Although `ADR-0017:192` marks `"divine_intervention"` with `data.news = true`, protecting `data.get("divine", false)` / `ev_type == "divine_intervention"` directly inside `_is_protected_event_header()` and `_has_chronicle_or_biography_event()` guarantees defense-in-depth so `> 50`-year Divine Ripple anchors (`cause_ref`) and `divine_touched` S11 retention cannot break if any divine event omits `news: true`.
- **Exact Recommended Fix:** Add `_is_truthy(data.get("divine", false)) or ev_type == "divine_intervention"` explicitly to Story 1.1's `world_ticker_pruning.gd` change list (`Master Plan:144`, `ADR-0017:615`).

---

#### `P2-4`: Bare `L` (World Legends) and Observer Shortcut Dispatch Must Guard `not ke.ctrl_pressed` to Protect Shipped `Ctrl+L` (Load Game)
- **Affected Package Files:**
  - `design/ux/observer-and-chronicle.md:249, 258, 635`
  - `production/plans/living-world-observer-god-mode.md:226`
- **Live-Code Evidence:**
  - `src/ui/greybox/map_screen.gd:11248-11250` routes `Ctrl+S` and `Ctrl+L` to `GameMenu` Save/Load inside `_unhandled_input()`, while `L11315-11324` guards window hotkeys with `not ke.alt_pressed and not ke.ctrl_pressed`.
  - Because `observer-and-chronicle.md:258` places Observer shortcuts (`Space`, `.`, `1`, `2`, `3`, `O`, `L`, `G`, `]`) on an Observer controller active over non-modal `Z6` windows (with `Space` intercepted in `_input()`), handling `KEY_L` before `map_screen.gd:11248` without checking `not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed` would hijack `Ctrl+L` into toggling `WorldLegendsWindow`.
- **Concrete Impact:** Risk of breaking `Ctrl+L` (Load Game) in Observer Mode during Story 1.4 implementation.
- **Exact Recommended Fix:** Explicitly state the modifier guard (`not ke.ctrl_pressed and not ke.alt_pressed and not ke.meta_pressed`) for all bare Observer shortcuts (`Space`, `.`, `1`/`2`/`3`, `O`, `L`, `G`, `]`) in `observer-and-chronicle.md:258` and Story 1.4 (`Master Plan:226`), and add a GdUnit regression test verifying `Ctrl+L` still opens `GameMenu("load")` in Observer Mode.

---

### P3 — Minor / Recommendations

#### `P3-1`: `Master Plan:220` Lists Spotlight Cycling as `Tab/]` Instead of `]` / `Shift+]`
- **Affected Package File:** `production/plans/living-world-observer-god-mode.md:220` (vs `design/ux/observer-and-chronicle.md:269, 372`).
- **Evidence:** `observer-and-chronicle.md:269, 372` reserves `Tab` strictly for WCAG keyboard focus traversal and binds Spotlight cycling to **`]` / `Shift+]`**, whereas `Master Plan:220` still says `"cycling with Tab/]"`.
- **Exact Recommended Fix:** Change `"cycling with Tab/]"` to `"cycling with ] / Shift+]"` in `Master Plan:220`.

#### `P3-2`: Specify Canonical Localization Key (`ui.menu.observer_view`) for Detached Save-Row `realm` Fallback
- **Affected Package Files:** `design/ux/game-menu.md:109-110`, `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:413`.
- **Evidence:** `game-menu.md:109-110` renders `"Observer View"` in place of realm on detached save rows, while `ADR-0011` and `Master Plan` do not name the exact `Loc` key (`ui.menu.observer_view`) paired with `P1-2`'s `realm_index: -1` sidecar value.
- **Exact Recommended Fix:** Standardize `ui.menu.observer_view` in `game-menu.md` and Story 1.4 l10n keys alongside `P1-2`.

---

## 3. Verification Summary — Major Invariants Checked and Confirmed Clean

| Domain / Invariant | Live-Code & Reference Verification | Status |
|---|---|---|
| **Determinism & 2-Slot `X → X + 2` Rating / `T-2` Auction Mirror Pipeline** | Verified against `src/gameplay/session/game_session.gd:12829-12920`, `src/gameplay/combat/ranking/rating_service.gd:156, 785-1001`, and `src/gameplay/combat/ranking/season_batch.gd:101-162, 204-366`. Every-season `_roll_ratings()`, stride-4 `observer_season_fight_budget = 6,000` (`~250 ms` on 8 workers), non-stride `plan_mirror_only_batch`, guarded `snapshot_prev()` on `not b.panels.is_empty() or not b.pairs.is_empty()`, and display-only pause refresh match live pipeline mechanics with zero slot overwrites or `eval_cache` starvation. | **CLEAN** |
| **`MoneyLedger` Conservation & Pre-Write `sync_purse()` Contract** | Verified against `src/gameplay/economy/money_ledger.gd:1-60, 456-520`, `src/gameplay/world/world_db.gd:1676-1700`, `src/gameplay/session/session_succession.gd:670-686, 1132-1153`, `src/gameplay/economy/market_auctions_clearing.gd:264-309, 928-948, 1157-1194`, and `src/gameplay/economy/market_auctions_pool.gd:1477-1493`. Exact conservation equation `(now - season_start_m) - (minted - burned - player_net)`, `PLAYER := "player"`, no `s.money` on `GameSession`, mandatory `sync_purse(pid)` before `db.put("people", rec)`, and pre-detach `cleanup_for_detach` + `_mark_prior_player(..., zero_purse = true)` all match live code verbatim. | **CLEAN** |
| **`Character.OWNED_OPTIONAL_KEYS` & Natal Treasure Conversion** | Verified against `src/gameplay/character/character.gd:451-486` (exact 14 conditional `is_player == true` keys), `src/gameplay/session/game_session.gd:641-691` (`sync_player()`), and `src/gameplay/session/session_succession.gd:759-816` (Natal anchor→counter conversion and all 5 `succeed_heir()` lifecycle init steps). | **CLEAN** |
| **Profile Isolation (`CodexStore` / `AchievementStore` / `KarmicRules`)** | Verified against `src/gameplay/meta/codex.gd:54-165` (exact 4 direct `can_write` call sites across `codex.gd:62,73`, `refinery.gd:1812`, `talismans.gd:1631`, plus `game_session.gd:4305` `learn_blueprint` and 4-arg `record_life` at `codex.gd:79`), `src/gameplay/meta/achievements.gd:80-113`, and `src/gameplay/meta/karmic_rules.gd:31-95`. | **CLEAN** |
| **World Scale, Continent Counts & Compact `~3.3 MiB` Hybrid Routing** | Verified against `assets/data/world_continent.json`, `assets/data/map_works.json:199`, `assets/data/cast_life_events.json`, and `src/gameplay/world/continent_data.gd:104-110`: exact counts `1,494` places (`654` on-network hubs + `840` off-network), `670` routes (`36` `"lane"` sea-lane routes), `451` `settled_cap_kinds` settlements (`settled_density_cap = 1.8`), `246` featured cast / `154` scenarios / `12` courtship arcs, and `654² × 4 B × 2 = 3.26 MiB` (`~3.3 MiB` transient RAM). | **CLEAN** |
| **Domain APIs (`WorldTicker`, `SectPolitics`, `EvergreenWorldCycles`, `Ties`/`TieTick`, `Market`, `LandQi`)** | Verified against `world_ticker.gd:221-1615`, `sect_politics.gd:1524-1710`, `sect_members.gd:24-65, 1178-1195`, `evergreen_world_cycles.gd:99-370, 2430-2520`, `ties.gd:25-38, 826-903`, `tie_tick.gd:37-105`, `market.gd:1024-1065`, and `land_qi.gd:193-251`. Pre-1250 `EvergreenWorldCycles.tick_season()` fix (`L280`), `TieTick.run` 3-arg signature, `S8.3` before `S8_natal_sync` & `S8b_ties`, `ui_frontend_rule_test.gd:77` `static func` parser fix, and `WorldDB` 22-table count all match live code. | **CLEAN** |
| **UI Layout Budgets (`1280×720`), Art Bible & Godot 4.7.1 APIs** | Verified against `src/ui/greybox/map_screen.gd:1403-1418, 1780-1788, 2704-2726, 7476-7488, 8913-8950, 9072-9077, 14557-14568`, `src/ui/tooltip/tooltip_layer.gd:360, 429-435`, `assets/data/ui_hud.json`, `assets/data/ui_windows.json`, `design/art/art-bible.md:149-229, 540-620`, and `docs/engine-reference/godot/VERSION.md` & `modules/ui.md`: `1,228 px` usable `Z1` bar width, `Z5` `y = 596..704 px`, `Z2` `52 px` slim rail (`14 × 32 + 13 × 2 = 474 px`, `y = 88..562 px`, `34 px` clear above `Z5`), `Z1a` `y = 78 px` / cartouche fallback `90 px`, Art Bible §4/§7.12 double focus ring (bone outside, ink inside) & no brass-on-parchment / cinnabar-on-wood, and Godot 4.7.1 `FoldableContainer` + per-button `BaseButton.disabled` (no `MOUSE_BEHAVIOR_DISABLED` root lock) + `AccessibilityServer.LIVE_*` + `== 1` OS a11y checks all verified clean. | **CLEAN** |
| **43 Acceptance Criteria & Registry Traceability** | Verified all 26 `AC-OG-01..26` and 17 `AC-NA-01..17` are present and traced 1:1 across `#50`, `#51`, `ADR-0017`, `Master Plan`, `entities.yaml`, `systems-index.md`, and all 8 amended upstream GDDs + 9 UX specs (modulo the 3 `P1`s and 4 `P2`s itemized above). | **CLEAN** |
