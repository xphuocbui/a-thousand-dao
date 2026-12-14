# Final Pre-Commit Sign-Off Council Review (`FINAL-SIGNOFF-COUNCIL-REVIEW.md`)

**Game:** *Ten Thousand Daos* (*Vạn Đạo Trường Sinh* — Godot 4.7.1, C++17 `native/fight_core`)  
**Audit Target:** Post-Remediation Pass `R1–R5` live uncommitted working tree vs. `HEAD` `64b8fa496`  
**Review Date:** 2026-12-14 (Clean-Room Independent Sign-Off — audited exclusively against our own `POST-FIX-COUNCIL-REVIEW.md`, live disk, `world-sim-60y-post-fix.md`, and `ui-crawl-post-fix.json`)  
**Council Roster:** `@council-chair` + `@senior-designer`, `@playtester-rpg`, `@playtester-battler`, `@playtester-xianxia`, `@playtester-gsg`, `@playtester-econ`  
**Verification Legend:** `✔` = Directly verified on live working tree by specialist and/or `@council-chair`.

---

## FINAL COUNCIL VERDICT: **`SHIP WITH POLISH`**

- **Specialist Vote Split:** **3 × `SHIP`** (`@playtester-rpg`, `@playtester-battler`, `@senior-designer`) · **3 × `SHIP WITH POLISH`** (`@playtester-econ`, `@playtester-xianxia`, `@playtester-gsg`) · **0 × `NEEDS FIXES`**
- **P0 Blockers Remaining:** **`0`** (all **8 / 8** prior P0s cured on core functionality!)
- **Closure Tally vs. `POST-FIX-COUNCIL-REVIEW.md` (`8 P0 / 16 P1 / 7 P2`):**
  - **P0:** **`6` Fully Closed + `2` Core-Closed (`P0-2`, `P0-3`)** with `XS` follow-up polish logged below (`NEW P1-2`, `NEW P1-3`).
  - **P1:** **`15 / 16` Closed** (`1` Partial: `P1-3` Beast Tide VI reader in `QuestsWindow` → `P2-2`).
  - **P2:** **`6 / 7` Closed** (`1` Partial: `P2-2` 7 unreachable inline fallback literals in `places_panel.gd` → `P2-3`).
- **New Findings Introduced by Pass `R1–R5`:** **`0` P0 · `4` NEW P1 (all `XS`, ~22 lines total) · `3` P2 (`XS`) · `6` P3 (non-blocking nits)**.
- **Chair Recommendation:** Safe to ship with **zero P0 blockers**, and we **strongly recommend a 5-minute, ~23-line micro-patch** closing the **4 verified `XS` NEW P1s + `P2-1`** before running the final `git commit` so no player sees a blank Blood-Feud Ambush card (`"than_phap"`), literal `{set} ({piece})` rumor placeholders, ignored Co-Pay on Strategic Levers, or ADR-0006 heat mutation on Shadow Desk view.

---

## 1. Automated Gate Receipts Verified (`✔`)

- **GdUnit4 (`--all --jobs 8`):** `3,659 / 3,659 PASS` (`421` units, `0` errors, `0` failures, `0` orphans)
- **Headless UI Crawl (`ui-crawl-post-fix.json`):** `714 / 714` screens, `0` text / `0` layout / `0` runtime / `0` orphan_delta
- **60-Year Living World Sim (`world-sim-60y-post-fix.md`, Seeds 11 & 23):** `MoneyLedger |gap|_max = 3.42e-07 / 3.36e-07`, `P_max` ceiling streak `1s`, `pill 1.03 / 1.06`, `special 1.16 / 1.19`, all `16/16` NPC traits alive (`grieving 6.96%`), Phượng–Thính `40–50y` quiet, Great-Seat auctions `63.7% / 72.8%`, Great Projects `R=1`, census `51 NA / 4 HT` & `51 NA / 5 HT`
- **L10n / Native / Parity / WASM / Site / Tools:** `7,028` EN/VI `.po` keys (`0` violations), Windows DLLs rebuilt, `test_engine.py` `576/576`, `parity_export` PASS, `verify_wasm.cjs` `62/62`, `cast_ratings.json` `1,895`, `verify_site.py` `33/33`, Python tools `93/93` (`0` warnings)

---

## 2. Complete Closure Ledger (`POST-FIX-COUNCIL-REVIEW.md` `8 P0 / 16 P1 / 7 P2`)

### Prior P0 Closure (`8 / 8` Core-Cured)

| ID | Summary | Status | Verified Disk Evidence (`✔`) |
|---|---|---|---|
| **P0-1** | `SectWindow` Stance Dial bounds `0..4` (neutral `2`) | **CLOSED `✔`** | `sect_window.gd:3934-3997`, `en.po:20764-20771` (`0..cap_hi`, `%+d` removed). |
| **P0-2** | `Authorize Treasury Co-Pay` shredder replaced by inline opt-in toggle | **CORE CLOSED `✔`** *(see `NEW P1-2`)* | Standalone shredder deprecated (`game_session.gd:11687-11696`); `SovereignCopayToggle` wired cleanly into Diplomacy (`sect_window.gd:3377-3475`, `sect_politics.gd:4147,4221,4361,4501,5336-5410`, `|gap| == 0`). *Remaining seam: `MapWindowRouter` drops the trailing arg on the 3 Strategic Levers (`NEW P1-2`).* |
| **P0-3** | Set Rumor Tracking `"named"` + `lot["item_id"]` + localized piece name | **CORE CLOSED `✔`** *(see `NEW P1-3`)* | `discovery.gd:696-701` (`_item_named_id`) wired at `L715, 783, 845-854, 872`; `L930-955` resolves `piece_name`. *Remaining seam: `discovery.gd:1013` returns `text_params` without `params` (`NEW P1-3`).* |
| **P0-4** | `Ties.call_sworn_sibling_help()` `favour` ownership + `sync_purse` + cooldown | **CLOSED `✔`** | `ties.gd:1302-1351` (`rec["favour"] = player.id`, `db.sync_purse(sibling_id)`, `4s` cooldown). |
| **P0-5** | `CaveAbode.scavenge_ruin()` `add_tu_vi()` + 4 `GameQuery` `ruin_cache` keys | **CLOSED `✔`** | `cave_abode.gd:1084` routes via `CultivationRules.add_tu_vi()`; `game_query.gd:13625-13665` skips empty caches and aligns all 4 keys. |
| **P0-6** | *Hắc Thị* `fence_quote`/`fence_item` 5 outbound guards + `25%` pool cap | **CLOSED `✔`** | `market.gd:2760-2777, 2879-2987` enforces `validate_npc_outbound()`, `is_non_fungible` / contraband gate, and `<= 25%` seasonal pool cap. |
| **P0-7** | Climax War Room `pure_arena: true` honesty (`0.0%` odds drift) | **CLOSED `✔`** | `map_screen.gd:5522-5599, 7867-7911`, `game_session.gd:12307-12361` (`preview_pure_arena_odds`), `fight_screen.gd:1628-1634, 1917-1918, 2069-2108`. |
| **P0-8** | Failed breakthrough VFX & stinger gated strictly on `success == true` | **CLOSED `✔`** | `map_screen.gd:8370-8376, 10349-10361` (plus `"warning"` toast on failure). |

### Prior P1 Closure (`15 / 16` Closed, `1` Partial)

- **Closed (`15` `✔`):**
  - **P1-1** (`corroborated_doubtful` no longer sets `debunked`, `enforce_season_cap` on — `discovery.gd:634`, `game_session.gd:2919, 2962-2978`)
  - **P1-2** (`pinned_work_key` wired in `sect_works.gd:851-895`)
  - **P1-4** (`SectEconomy.treasury_stock_for(..., db)` passed at `game_query.gd:10704`, `game_session.gd:11897`)
  - **P1-5** (`RefiningWindow` Tab 2/3 pure overlay-DB `build_delta` — `game_query.gd:10161-10218, 10255-10305`)
  - **P1-6** (`18/18` `K` Dao Way capstones synced in `dao.json` & `site/data/dao.data.js`, `0` mismatches)
  - **P1-7** (`metal_forge_craft` fixed to scoped `attack_pct` in `dao_do_masteries.json`, `0` scoped artifact-local mods remain)
  - **P1-8** (`not_run` badges moved into `ItemCard.build()` at `item_card.gd:182-184, 686-706`)
  - **P1-9** (Evergreen Grand Auctions call `spawn_house_lot_item_for_place` at `evergreen_world_cycles.gd:1259`)
  - **P1-10** (`dispatch_disciple_errand` binary-searches herb age so `value_of <= budget` at `ties.gd:1075-1226`)
  - **P1-11** (All 5 Wave A–C onboarding hint UI-context flags wired & Autopsy exempted — `map_screen.gd:14734-14817`)
  - **P1-12** (`minor_stage_up` double-fired SFX fixed — `map_screen.gd:10273-10275, 10319-10324`)
  - **P1-13** (Watch Sample Spar Practice Prep seeds `_effective_fight_prep` & matches `"combat_belt:"` — `game_query.gd:12206-12395`)
  - **P1-14** (`FightScreen._process()` calls `_update_auto_pace_btn_text()` only on string change — `fight_screen.gd:3520, 3882-3909`)
  - **P1-15** (`CharacterWindow.open_tab()` normalizes via `tab_of()`, `map_screen.gd:6334-6343`)
  - **P1-16** (`has_alarm_array()` at `cave_abode.gd:1133-1184`, `evaluate_gratitude_aid()` at `ties.gd:1470-1529` & `game_session.gd:2635`, `meditate_heart_demon` safe location + abode grade at `game_session.gd:2148-2166`, 1-click `Z5MultiInterventionMeditateBtn` at `map_screen.gd:1989, 15351-15393`, `feud_vendetta_ambush` 2-choice event wired — *see `NEW P1-1` for event schema bug*)
- **Partial (`1`):** **P1-3** (Beast Tide `quest_generator.gd:416-542`, `warning_reason` `sect_window.gd:3112,4064`, Tournament L10n `evergreen_world_cycles.gd:1940-2015` landed `✔`, but `QuestsWindow` doesn't read `name_key`/`stake_text_key`/`offer_text_key` for VI locale → tracked as `P2-2`).

### Prior P2 Closure (`6 / 7` Closed, `1` Partial)

- **Closed (`6` `✔`):** **P2-1** (`AliveLayer` Grand Auction check order `map_screen.gd:3146-3152`), **P2-3** (24/24 `_AFFIX_FALLBACK_NAMES` `refining_window.gd:68-94`), **P2-4** (`MapScreen._exit_tree()` `cleanup_vfx_in` + window-hosted bursts `map_screen.gd:267, 10282-10328`), **P2-5** (`open_fight_prep()` scroll reset `fight_screen.gd:1581, 1829-1834`), **P2-6** (Auto-Pace crit filtering `fight_playback.gd:115-160` + `.po:17662`), **P2-7** (`thien_xu_heat` wired + scandal `text_key` + Silk Screen masking + spite `all_in` `market.gd:2707-2871`, `market_auctions_clearing.gd:693-705, 1335`).
- **Partial (`1`):** **P2-2** (`SectWindow`, `EconomyWindow`, `RefiningWindow`, `CharacterWindow`, `RelationshipsWindow`, `TribulationScreen`, `AdvisorFocus` scrubbed cleanly `✔`; 7 unreachable inline fallback literals in `places_panel.gd` remain → `P2-3`).

---

## 3. New & Remaining Findings (`0` P0 · `4` NEW P1 · `3` P2 · `6` P3)

### P0 — None (`0`)

### NEW P1 — Recommended 5-Minute Pre-Commit Micro-Patch (`4` Verified `XS` Findings, ~22 Lines Total)

| ID | Tag | Effort | Verified Disk Evidence (`✔`) | Exact Fix |
|---|---|---|---|---|
| **NEW P1-1** | `Both + L10n` | `XS` (~8 lines) | **`feud_vendetta_ambush` event has blank body, broken nonexistent `"than_phap"` stat check & EN-only prose:** `src/gameplay/session/game_session.gd:2691-2740` `✔` writes `"body"` instead of `"text"` (`centre_window.gd:480` `✔` reads `disp_ev.get("text", "")` → empty Event Card body!), checks nonexistent `"than_phap"` (`L2692, 2728`, clamping player to `1 vs 55` and printing raw `"than_phap 1 vs difficulty 55"`), and puts `label_key` where `CentreWindow` doesn't consume it (leaving VI players with EN title/body/choices/outcomes). | Rename `"body"` → `"text"` at `L2700`; replace `"than_phap"` with a real `thien_phu` stat (`"than_hon"` or `"khi_van"`, reading `av_rec.get("thien_phu", {}).get("than_hon", 45.0)` at `L2692`); localize `title`/`text`/`label`/outcomes via `HudReadouts.t_fmt()`. |
| **NEW P1-2** | `Gameplay` | `XS` (~8 lines) | **`MapWindowRouter` silently drops `use_treasury_copay` on ALL 3 Strategic Levers:** `sect_window.gd:3901, 3966, 3991, 4122` `✔` emits trailing `{"use_treasury_copay": true}` on `use_sect_lever_vassal` / `dial` / `petition_thien_xu`, but `map_window_router.gd:25, 79, 97` `✔` still routes them through `_ACT_S1` / `_ACT_SS` / `_ACT_SI`, discarding the co-pay arg! | Move all 3 levers into `map_window_router.gd`'s `match action:` unpacking `bool(a.get("use_treasury_copay", false)) if a is Dictionary else bool(a)` and passing it to `session.use_sect_lever_*`. |
| **NEW P1-3** | `L10n` | `XS` (~2 lines) | **`track_set_rumor()` prints literal `{set} ({piece})` / `{holder_kind}` placeholders in UI reply:** `discovery.gd:1012-1013` `✔` returns `"text_params"` (`set`, `piece`, `venue`, `region`, `holder_kind`) without `"params"`, so `game_session.gd:2990-2996` `✔` fills `"params"` with legacy keys (`set_name`, `piece_id`), mismatching `en.po:20920-20930`! | Return `"params": text_params` at `discovery.gd:1013` and prefer `res.get("text_params")` at `game_session.gd:2990`. |
| **NEW P1-4** | `ADR-0006 Purity` | `XS` (~4 lines) | **Read-only `QueryMarket.shadow_desk_view()` mutates live `WorldDB` (`people[player.id]`) via `fence_quote()`:** `query_market.gd:936, 964` calls `fence_quote()` → `market.gd:2751` `✔` calls `decay_thien_xu_heat_record(_gd, p_rec, yr)`, writing `thien_xu_heat` & `thien_xu_heat_last_decay_year` in-place inside a read-only UI query. | Compute decayed heat purely from `_db.peek_record("people", c.id)` without mutating `p_rec` inside `effective_black_market_scandal_risk()` (`world_economy.gd:2000` already decays on season ticks). |

### P2 — Minor Polish (`3` Verified `XS` Findings)

1. **`[P2-1 · UX · XS]` `query_market.gd:967` `✔` hides all fenceable items when the 25% seasonal cap hits (`"fence_season_cap"`):** Only preserves `fq_reason == "pool_empty"`. Add `and fq_reason != "fence_season_cap"` (1 line) so items remain visible disabled with the broker's cap notice.
2. **`[P2-2 · L10n · XS]` `QuestsWindow` omits reading `name_key`/`stake_text_key`/`offer_text_key` on Beast Tide defense quests (`quest_generator.gd:416-542`):** EN prose is clean; VI locale displays EN fallback until `QuestsWindow` reads those keys.
3. **`[P2-3 · R-12 · XS]` 7 unreachable inline fallback literals in `places_panel.gd:1158, 1227, 1255, 1348-1363`** retain `"Att"` / `"LT"` (live EN/VI `.po` catalogs are `0` violations).

### P3 — Non-Blocking Nits (`6`)

1. `map_screen.gd:5576-5580`: `if ctx.get("formation_presets") is Dictionary:` (`formation_presets` is an `Array`), so Pure-Duel Arena Formation Preset pills still print `(LvN · <fuel>)` even though `lay: false` is enforced in both odds preview & duel.
2. `fight_screen.gd:3906`: Unreachable inline `_tr_or` fallback still says `"Tier 3-4 arts"` (live `.po:17662` is clean).
3. `game_session.gd:3605-3620`: `scavenge_ruin()` doesn't forward `minor_stage_up` / `_on_pinnacle_reached()` toast events if ruin Tu Vi crosses a stage boundary (stats/level/points advance properly).
4. `map_screen.gd:14752` vs `L14832`: `_is_hint_banner_suppressed()` hides `hint_seclusion_wake_toggles` while `_comparison.visible` (it appears once `_multi_strip` opens).
5. `map_screen.gd:1979-1999`: `_multi_intervention_view_btn` and `_multi_intervention_meditate_btn` aren't re-translated inside `_apply_locale()` on live mid-session language toggle.
6. `map_screen.gd:15234`: 1 unreachable inline fallback retains `"LT"` (live `.po` is clean).
