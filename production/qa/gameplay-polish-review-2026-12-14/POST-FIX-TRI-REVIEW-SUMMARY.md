# Post-Fix Tri-Review Synthesis — 2026-12-14 Gameplay & Game Feel Polish Campaign

**Target Audited:** Live uncommitted working tree vs. `HEAD` `64b8fa496` (`157` modified + `14` new files, Waves 1–4 remediation)  
**Review Date:** 2026-12-14 (3 independent clean-room streams, strictly read-only)

---

## 1. Combined Verdict: **`NEEDS FIXES` (Hold Commit for 1 Surgical Pre-Commit Remediation Pass)**

| Stream | Verdict | P0 | P1 | P2 | P3 | Prior Findings Closure |
|---|---|---:|---:|---:|---:|---|
| **7-Seat Gemini Debate Swarm Council** | **`NEEDS FIXES`** (6–0) | **8** | **16** | **7** | **0** | Major structural wins verified; caught 8 `XS–S` runtime blockers |
| **Codex Astra 6.3 (High)** | **`NEEDS FIXES`** | **0** | **5** | **15** | **4** | **13/19 Closed**, **6/19 Partial**, **0/19 Still Open** |
| **Claude Opus 5.5 (High)** | **`SHIP WITH POLISH`** | **0** | **0** | **5** | **7** | **10/12 Closed**, **1/12 Partial** (`P1-4`), **1/12 Accepted** (`P3-2`) |

> [!IMPORTANT]
> Running the 3-provider post-fix review paid huge dividends: **none of the findings require architectural rework** — virtually every single blocker is an `XS` or `S` wiring/key-name/bounds/multiplier bug that unit tests with synthetic mocks missed (`"named"` vs `"named_id"`, `0..4` vs `-2..+2`, `100×` double-percent conversion, `sync_player()` dropping `thien_xu_heat`, `seasons_until_deadline` vs `seasons_left`, etc.). All of them cluster cleanly into **4 disjoint lanes** for a single fast stabilization pass before committing.

---

## 2. Highest-Confidence Multi-Stream Convergences (Caught by 2+ Independent Streams)

| # | Converged Defect | Streams | Verified Evidence & Fix |
|---|---|---|---|
| **M1** | **Standalone `Authorize Treasury Co-Pay` shreds 400 LT with zero diplomacy** | Swarm `P0-2` + Codex `NEW-P1-02` | `sect_window.gd:3405`, `game_session.gd:11321-11351`, `sect_politics.gd:5184`. **Fix (`S`):** Remove standalone button; bind opt-in 50% treasury co-pay toggle directly onto `propose_truce` / `send_pact_envoy` / `rally_war_banner` / `lever_*`. |
| **M2** | **Inverted `favour` ownership in `Ties.call_sworn_sibling_help()` (infinite Spirit Stones + free favour)** | Swarm `P0-4` + Codex `NEW-P1-03` | `ties.gd:1185, 1215`, `game_query.gd:12838`. **Fix (`XS`):** Store `player.id` (not `sibling_id`), sync purse, enforce cooldown. |
| **M3** | **Breakthrough confirmation diverges from execution (`protector` timing, `burn_life` lethal/retry odds)** | Codex `P1-04` + Opus `P3-4` | `advisor.gd:2189-2242`, `game_session.gd:7895-7914, 8078-8111`. **Fix (`S–M`):** Share one pure failure-state projection between quote and resolution (`odds + (1 - odds - lethal_chance) * retry`). |
| **M4** | **17–18 activated `K` Way capstones retain contradictory legacy `closes` text in `dao.json`** | Swarm `P1-6` + Codex `NEW-P2-03` | `assets/data/dao.json` col 5 vs `assets/data/combat_effects.json`. **Fix (`XS`):** Sync col 5 `closes` text to implemented effects & rebuild `site/data/dao.data.js`. |
| **M5** | **`RefiningWindow` Tab 2/3 `build_delta` evaluates wrong op / prints `+0.0%`** | Swarm `P1-5` + Codex `NEW-P2-05` | `refining_window.gd:2037, 2169`, `game_query.gd:10155-10291`. **Fix (`S`):** Project synthetic `named_id + tier` (Tab 2) and cloned `tier+1`/`grade+1` (Tab 3) cleanly. |
| **M6** | **`pinned_work_key` Sovereign Pin has 0 consumers in `sect_works.gd`** | Swarm `P1-2` + Codex `NEW-P2-06` | `sect_politics.gd:5068`, `sect_works.gd:837-859`. **Fix (`XS`):** Prioritize eligible `pinned_work_key` in construction & savings selection. |
| **M7** | **Watch Sample Spar `"Practice Prep Mode"` omits equipped Combat Belt pills & burn** | Swarm `P1-13` + Codex `NEW-P2-11` | `game_query.gd:12059-12068, 12186-12192`. **Fix (`XS`):** Seed `prep` from detached `s._effective_fight_prep(sit_s)` and match `"combat_belt:"`. |
| **M8** | **`feud_vendetta_ambush` consumes cooldown & prints prose without spawning a real ambush encounter** | Swarm `P1-16` + Codex `NEW-P2-09` | `ties.gd:1301-1317`, `game_session.gd:2584-2619, 3020-3051`. **Fix (`S`):** Route undetected intrusions into a real 2-choice Ambush event (Ambush Preset / Slip Away); keep Alarm-detected intrusions as foiled toasts. |
| **M9** | **`corroborate_clue` bypasses seasonal time cap (`enforce_season_cap: false`) & 1-witness doubt sets `debunked`** | Swarm `P1-1` + Codex `NEW-P2-10` | `game_session.gd:2782`, `discovery.gd:548, 632`. **Fix (`XS`):** Enforce remaining seasonal budget in query & action; set `debunked = true` ONLY when `is_certain == true`. |
| **M10** | **Autopsy `"Set guard / reorder ▸"` calls invalid `CharacterWindow.open_tab("fight")`** | Swarm `P1-15` + Opus `P3-1` | `map_screen.gd:6285`, `character_window.gd:38-44`. **Fix (`XS`):** Normalize `tab_of(key)` in `open_tab()` and pass `"combat"`. |
| **M11** | ***Hắc Thị* `thien_xu_heat` wiped on `sync_player()` + EN-only scandal chronicle** | Swarm `P2-7` + Opus `P2-4, P2-5` | `market.gd:2762, 2776`, `game_session.gd:663-684`. **Fix (`XS`):** Persist `thien_xu_heat` across `sync_player()`, wire into `scandal_risk`, localize chronicle `text_key`. |
| **M12** | **Residual hardcoded `"LT"` / R-12 leaks outside `.po` catalogs** | Swarm `P2-2` + Opus `P3-3, P3-6` | `rankings_window.gd:1657`, `character_window.gd:3060`, `places_panel.gd:1147/1212/1261`, inline fallbacks, `▸`/`✦` glyphs. **Fix (`XS`).** |

---

## 3. Critical & High-Priority Unique Catches (Deduplicated)

### Must-Fix Blockers (Swarm P0s & Codex P1s not in §2)
1. **`SectWindow` Stance Dial bounds `-2..+2` vs engine `0..4`** (`Swarm P0-1`, `XS`) — `sect_window.gd:3900-3908` disables every `+1` button at neutral `2`. Align to `0..4` (and `0..1` on Compact Keeper `expansion`) + `.po` copy.
2. **Set Rumor Tracking 100% dead on real Named Artifacts** (`Swarm P0-3`, `XS`) — `item_factory.gd:770` stores `"named"`, `discovery.gd:706,774,837,856` reads `"named_id"` and `lot.get("item")` instead of `lot["item_id"]`.
3. **`CaveAbode.scavenge_ruin()` direct `player.tu_vi +=` + 4 mismatched `GameQuery` keys** (`Swarm P0-5`, `XS`) — `cave_abode.gd:1083` bypasses `CultivationRules.add_tu_vi()`; `game_query.gd:13330-13338` reads wrong `ruin_cache` keys.
4. ***Hắc Thị* `fence_quote`/`fence_item` missing 5 outbound guards** (`Swarm P0-6`, `S`) — `market.gd:2797-2889` allows Tier-1 commodity arb, deletes quest tokens & slotted `Phù Bảo`, and can drain `100%` of `pool:<sect_id>` in 1 season.
5. **Climax War Room silently strips prep & lies on odds** (`Swarm P0-7`, `XS`) — `map_screen.gd:7767-7810` vs `game_session.gd:11958, 11966` (`exclude_consumables: true, lay: false`). Pass `pure_arena: true` into War Room UI & odds preview (6–0 Council Q1).
6. **Golden Dao-Lotus celebration VFX & triumphant stinger fire on FAILED breakthroughs** (`Swarm P0-8`, `XS`) — `map_screen.gd:8268, 10226` check `ok_r` without `and bool(result.get("success", false))`.
7. **War Room confirmation can discard queued rapid toggle changes** (`Codex NEW-P1-01`, `S`) — `map_screen.gd:6576-6591, 6985-7008` dispatches deferred confirm before draining queued toggles.
8. **Mode-A Masterwork Art re-attunement unreachable in live `RefiningWindow` + `100×` odds bug & dropped materials** (`Codex NEW-P1-04` + `NEW-P2-04`, `S`) — `query_refining.gd:258-298` omits `arts`/`can_reattune_art`, `game_query.gd:9101` multiplies percentage by `100×`, and `refining_window.gd:3274` omits selected materials.

### High-Value Unique P1 / P2 Fixes
- **Dual-Furnace Alchemy odds inflated `100×` (`78% → 7,800%`)** (`Codex Partial P2-07`, `XS`, `game_query.gd:12291, 12314`)!
- **Seclusion `wake_detail` key mismatch** (`Codex Partial P2-05`, `XS`, `map_screen.gd:15003-15032`: `seasons_until_deadline` vs `seasons_left`, `place_id` vs `venue`, `due_lt`/`have_lt` vs `projected_lt`/`shortfall_lt`)!
- **Runtime `cast_life_engine.gd:2006` grants permanent traits + `npc_traits.gd:1797` wipes authored permanence on refresh** (`Opus P2-1, P2-2`, `XS`)!
- **Rankings Hegemony war tooltip shows blank opponents (`"Wars: , "`)** (`Opus P2-3`, `XS`, `game_query.gd:12553-12561`)!
- **Chronic shortage chronicle event unlocalized with raw class id (`pill3`)** (`Opus P2-5`, `XS`, `world_economy.gd:2024-2030`)!
- **`SectEconomy.treasury_stock_for(..., db)` missing 4th `db` arg at both callers** (`Swarm P1-4`, `XS`, `game_query.gd:10561`, `game_session.gd:11552`)!
- **Evergreen Grand Auctions bypass `specialty_categories`** (`Swarm P1-9`, `XS`, `evergreen_world_cycles.gd:1259`)!
- **`Ties.dispatch_disciple_errand()` herb-value clamp is a no-op** (`Swarm P1-10`, `XS`, `ties.gd:1089-1092`)!
- **Dead `artifact_attack_pct` in `metal_forge_craft` Cluster Mastery** (`Swarm P1-7`, `XS`, `dao_do_masteries.json:686` → `attack_pct`)!
- **`not_run` badges missing in Market/Auction/Barter (`ItemCard.build()`)** (`Swarm P1-8`, `XS`, `src/gameplay/items/item_card.gd`)!
- **5/6 new onboarding hints unreachable + double-fired `minor_stage_up` SFX + 60 FPS `_sync_auto_pace_ui()` churn** (`Swarm P1-11, P1-12, P1-14`, `XS` each)!
- **Hardcoded VI Beast Tide bounties + raw `warning_reason` (`"keeper_strained"`)** (`Swarm P1-3`, `S`)!
- **`has_alarm_array()`, `evaluate_gratitude_aid()`, `meditate_heart_demon` abode grade, & `Z5MultiInterventionCard` 1-click Meditate CTA** (`Swarm P1-16`, `S`)!
- **2 capstones (`Wanderer of Heaven and Earth`, `Heaven's Secret`) opening haste fires after `open()`** (`Codex NEW-P2-02`, `S`)!
- **Ward bar ID reconstruction (`fight_engine.hpp:4864` / `fight_screen.gd:4908` / `fight_hud_telegraphs.gd:1233`)**, **Formation guard layers in `game_query.gd:7220`**, **Nonlocal `Travel.split()` for Auction/Tournament window**, **Beast eligibility ranking in `game_query.gd:13045`**, **Prepaid beast feed in `session_multi_runner.gd:764`**, **Outbid proxy `"Active"` badge**, **Hegemony `prev_hegemony_rank` snapshot**, **Rejected `set_diagram_preset` mutation**, **Shortage ceiling label**, **AliveLayer Grand Auction classification**, **14 affix fallback names**, **Auto-Pace basic-crit yo-yo & stale War Room scroll** (`XS–S` each).

---

## 4. Recommended Pre-Commit Remediation Plan (4 Disjoint Parallel Lanes + Quick Re-Gate)

All findings above collapse cleanly into **4 zero-overlap lanes** + 1 fast `.po`/site/parity/GdUnit4 verification pass:
1. **Lane R1 (Economy, Sects, Discovery & World):** `market.gd`, `market_auctions_clearing.gd`, `world_economy.gd`, `discovery.gd`, `sect_economy.gd`, `sect_works.gd`, `sect_politics.gd`, `sect_window.gd`, `evergreen_world_cycles.gd`, `quest_generator.gd`, `cast_life_engine.gd`, `npc_traits.gd`.
2. **Lane R2 (Ties, Abode, Refining, Queries & Buildcraft Data):** `ties.gd`, `cave_abode.gd`, `item_card.gd`, `refinery.gd`, `query_refining.gd`, `query_market.gd`, `query_economy.gd`, `advisor.gd`, `game_query.gd`, `dao.json`, `dao_do_masteries.json`, `combat_effects.json`, `refining_window.gd`, `abode_screen.gd`, `auction_house.gd`, `economy_window.gd`, `places_panel.gd`, `rankings_window.gd`, `relationships_window.gd`, `beasts_window.gd`.
3. **Lane R3 (Combat Core, Playback, War Room & CharacterWindow):** `native/fight_core/src/fight_engine.hpp`, `fight_screen.gd`, `fight_playback.gd`, `fight_hud_telegraphs.gd`, `character_window.gd`, `tribulation_screen.gd`.
4. **Lane R4 (Session, MultiRunner, AdvisorFocus & MapScreen):** `game_session.gd`, `session_multi_runner.gd`, `advisor_focus.gd`, `map_screen.gd`.
5. **Post-Fix Final Sync:** `.po` L10n sync + R-12 scrub + rebuild `fight_core` DLL/WASM + `dao.data.js` + `cast_ratings.json` (if digest changes) + targeted/full GdUnit4 + `crawl_ui.gd` + `run_l10n_ci.py`.

---

## 5. Source Reports
- **Swarm Council Post-Fix Report:** [POST-FIX-COUNCIL-REVIEW.md](./POST-FIX-COUNCIL-REVIEW.md)
- **Codex Astra 6.3 High Post-Fix Report:** [POST-FIX-REVIEW-CODEX.md](./POST-FIX-REVIEW-CODEX.md)
- **Claude Opus 5.5 High Post-Fix Report:** [POST-FIX-REVIEW-OPUS.md](./POST-FIX-REVIEW-OPUS.md)
