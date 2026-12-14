# Post-Fix Review: 2026-12-14 Gameplay & Game Feel Polish Campaign (working tree vs `64b8fa496`)

## 1. Verdict

**SHIP WITH POLISH**: 0 P0 / 0 P1 / 5 P2 / 7 P3.

All 12 of my prior findings are dealt with: 10 Closed, 1 Partial (P1-4) and 1 Accepted (P3-2). The campaign's own report, the code paths I checked and the UI crawl (714 screens, 0 findings, orphan delta 0) agree. Every new issue is a defect with an XS–S fix. Two of them are caused by the P1-4 fix itself.

## 2. Closure of my 12 prior findings

| ID | Status | Evidence |
|---|---|---|
| P1-1 Auto-Pace default and saving | **Closed** | `fight_screen.gd:298` defaults to `true`. `set_settings()` restores it (`3551-3562`) and `set_auto_pace()` saves it (`3616-3630`). `ui_windows.json:36` has `"fight_auto_pace": {"default": true}`, with a back-fill at `player_settings.gd:31-32`. |
| P1-2 Hit-stop gate and pace constants | **Closed** | The hit-stop gate now uses the live speed, `effective_playback_speed() >= 3.5` (`fight_screen.gd:3419`). The pace constants moved to `ui_hud.json:395` `auto_pace`. Quiet speed is `maxf(cfg_quiet, _speed)` (`3587-3597`). |
| P1-3 Autopsy → loadout | **Closed** (one P3 below) | `signal loadout_edit_requested` (`fight_screen.gd:62`) fires from a per-row button (`7980-8001`). It is routed at `map_screen.gd:2406-2407` and `6278-6287` to `focus_art_guard()` (`character_window.gd:881-920`). The target nodes exist (`ArtSlotBox_` at `4901`, `GuardInspectorPanel` at `5597`). |
| P1-4 Traits collapse to "Grieving" | **Partial** | The intended fixes are all in: grieving no longer evicts live traits and falls back to a coping trait (`npc_traits.gd:1817-1843`); seed traits are permanent (`1995-2020`, `traits.json` `seed_fade_mult: -1`); underdog winners get `renowned` (`world_ticker.gd:1020`); killed NPCs' close ties get `grudge` (`world_ticker_demographics.gd:276`); war survivors get `scarred` (`sect_politics.gd:2182-2192`). The campaign's 60-year report shows all 16 trait kinds alive. But the permanence change introduced **new P2-1 and P2-2**. |
| P1-5 Chronic price ceilings | **Closed** | `_track_chronic_shortages` (`world_economy.gd:1972-2047`) runs once per tick path (`1256` and `1916` are separate paths), with config at `economy.json:237-238`. The live badge is fed by `query_economy.gd:1392-1404` → `market_window.gd:1619-1620, 2659-2666`. The shortage plan step is at `craft_economy.gd:1303/1343`. The new chronicle text is not localized (**P2-5**). |
| P1-6 Endless re-declared war | **Closed** (core; naming is P3-2) | Per-pair `war_count`, `truce_count` and odds exhaustion (`sect_politics.gd:1653, 1700-1730, 1892-1904`), goal escalation (`1959`, `1969`) and cold-peace drift (`2479-2503`) are all wired. New config keys are at `sects_members.json:508-509`. |
| P2-1 Alchemy fail/crit audio | **Closed** | `audio_cue_router.gd:523-529` (`_ALCHEMY_ACTIONS`), `720-760` (fail, crit and quality tier) and `1093-1105`. |
| P2-2 Mismatched cues | **Closed** | `equip`/`unequip` → `tab_switch` (`862-863`). `learn*` and `formation_build` → `sfx_way_unlock_guqin` (`820-826`). Pitch variants at `408-414`. All 26 new cue ids resolve to config or asset files. |
| P2-3 Stories start mostly on arrive/talk | **Closed** | 28 stories gained `secondary_hooks` (84 entries: `on_year_start` 41, `on_breakthrough` 20, `on_realm_enter` 12, `on_rank_change` 11). These are consumed at `event_engine.gd:1803-1805` and the emergence hooks were widened (`327-330`). Primary hooks are unchanged (239 / 90). |
| P3-1 Quiet-season substring detector | **Closed** | Structured `line_meta` and `events` kinds now cover `minor_stage_up`, `wound` (`game_session.gd:2276-2283`) and `lifespan`. All of them are in `NOTABLE_META_KINDS` (`turn_controller.gd:113-125`). The substring check remains only as a fallback (`160-168`). One residual: the `lifespan` kind is itself chosen by matching `"Thọ nguyên"` in `death_cause` (`game_session.gd:1937`). It works because that is an internal string. |
| P3-2 Census drift | **Accepted** | Your ruling stands. The campaign's sim reports 51/4 and 53/5 at Y1260. |
| P3-3 Auction sell-through | **Closed** | The campaign's sim reports 63.2% and 72.4%. Spite-bid WTP is clamped to the bidder's purse (`market_auctions_bidding.gd`, `compute_feud_spite_wtp`). |

## 3. New in-scope findings

### P2

**P2-1: Runtime cast-life events now hand out permanent, non-evictable traits**
- **Where:** `cast_life_engine.gd:2006-2007`.
- **What changed:** `_apply_grant_traits` runs on every runtime scenario outcome (`1689`), not just at world seeding. It now calls `grant_authored`, which sets `expires = -1` and `authored = true`.
- **Scale:** I counted 104 such grants in `cast_life_events.json`, including transient ones: `shaken` ×2, `humbled` ×3, `grudge` ×1, `battle_hardened` ×27 and `enlightened` ×49.
- **Impact:**
  - A cast member who gets two of these holds them for life.
  - `grant()` skips permanent slots (`npc_traits.gd:1827-1828`), so after that every later gained trait (duel `renowned`, war `scarred`, `grieving`) is refused or pushed to the coping fallback.
  - It also drops the `db` argument, so `_maybe_sync_natal` is skipped, and it sets `changed = true` even when the grant is refused.
  - The Y1260 trait counts in the sim are partly inflated by these permanent traits.
- **Fix (XS):** Restore `NpcTraits.grant(gd, prec, tid, abs_season, "", db)` for runtime outcomes. Keep `grant_authored` only for the world-seed path, or add an opt-in `"permanent": true` flag per outcome.

**P2-2: Refreshing a trait wipes its authored permanence**
- **Where:** `npc_traits.gd:1797-1800`.
- **What happens:** The refresh branch sets `e["expires"] = now + fade_s` without checking `expires < 0` or `authored`. `fade()` only looks at `expires`.
- **Impact:** A famous cast member with seeded *Renowned* who wins an underdog duel (`world_ticker.gd:1020`) gets the trait re-granted, and it now fades after 40 seasons. That is exactly the decay P1-4 was meant to stop, and the same diff added the trigger.
- **Fix (XS):** `if int(e.get("expires", 0)) >= 0 and not bool(e.get("authored", false)): e["expires"] = now + fade_s`.

**P2-3: The Rankings Hegemony war tooltip lists blank opponents**
- **Where:** `game_query.gd:12553-12561`.
- **What happens:** It reads `a`, `b` and `war_ordinal` from rows returned by `SectPolitics.active_wars_for()`. Those rows only carry `opponent_id`, `opponent_name`, `warscore` and similar fields (`sect_politics.gd:3571-3583`). So `opp_id` is always `""`, `opponent_name` is `""` and `war_ordinal` is always 1.
- **Impact:** The tooltip at `rankings_window.gd:1647-1659` shows "Wars: , ". The war count is still right.
- **Fix (XS):** Use `wd.opponent_id` / `wd.opponent_name`. Add `war_ordinal` to the `active_wars_for` output.

**P2-4: Hắc Thị `thien_xu_heat` is wiped after every Shadow Desk action**
- **Where:** `market.gd:2762-2764`.
- **What happens:** The heat is written onto the player's `people` record by mutating it in place. Both `fence_shadow_item` and `buy_shadow_lot` then call `_finish_market_result` → `sync_player()` (`game_session.gd:663-684`). That rebuilds the record from `player.to_dict()` and keeps only a fixed list of extra keys, and `thien_xu_heat` is not on it.
- **Impact:** Heat never builds up past the current bust. The Shadow Desk readouts (`query_market.gd:839-840` → `market_window.gd:2780, 2966`) always show 0. The escalation feature is dead.
- **Fix (XS):** Either add `thien_xu_heat` to `Character` (`to_dict`/`from_dict`), or preserve it in `sync_player()` the way `clan_id` and `former_sect_id` are.

**P2-5: Two new chronicle events have no `text_key` and show raw English**
- **Where:**
  - `world_economy.gd:2024-2030`: "Chronic %s shortage grips %s…", which also inserts the raw class id, e.g. `pill3`.
  - `market.gd:2776-2781`: "%s was spotted trading contraband…", which uses the hub's `name_en`.
- **Impact:** `Loc.render_chronicle` (`loc.gd:599-605`) falls back to `event.text` verbatim. Vietnamese players see English and raw ids in place, person and chronicle history. This is an R-12 violation.
- **Fix (S):** Add `text_key` and `text_params` (class via `good_name`, place id), plus EN/VI `.po` entries.

### P3

1. **The autopsy jump opens a tab that doesn't exist.** `map_screen.gd:6285` calls `open_tab("fight")`, but `TABS` has no `"fight"` key (`character_window.gd:38-44`). `focus_art_guard` rescues it by forcing `"combat"`. An empty `art_id` would leave the window on a non-existent tab with an empty body, and the window rebuilds twice. **Fix (XS):** use `"combat"`.
2. **The numbered war name never reaches the player.** `war_ordinal` and `war_ordinal_label` are logged, but `history.sect_war_declared` doesn't use them (`en.po` / `vi.po:16130`). `_ordinal_word` (`sect_politics.gd:1657`) is English-only, so it would leak into Vietnamese if wired up. **Fix (S):** localized ordinal templates.
3. **Hard-coded "LT" outside the l10n system (R-12).** `rankings_window.gd:1657`, `character_window.gd:3060` and `places_panel.gd:1147/1212/1261` build `"%d LT"` / `"%s LT"` by concatenation. The inline `_t_or` fallbacks containing "LT" are not reached: all 525 new keys resolve in both `.po` files, which say "linh thạch". **Fix (XS):** use the stones-format key.
4. **The burn-life combined chance overstates the odds.** `advisor.gd:2242` computes `odds + (1-odds)·retry`. But execution skips the retry when the first failure kills (`game_session.gd:8095`, `not res.died`). It should be `odds + (1-odds-lethal_chance)·retry`. It also uses the pre-burn age, which execution doesn't. **Fix (XS).**
5. **Hard-coded tuning in new gameplay code.** The Hắc Thị bust uses −15 / −10 standing (`market.gd:2750, 2758`). The disciple errand uses a 2-season cooldown, a 0.6 herb roll, an age range of `[10,40]` and a `budget*0.25` tu vi gain (`ties.gd:1074, 1090, 1098`). **Fix (XS):** move these to `economy.json` / `sects_members.json`.
6. **Raw Unicode glyphs in new copy (R-2).** "▸" in `ui.fight.autopsy_edit_loadout` and "✦" in `ui.trib.heavenly_gate_banner`, in both EN and VI. **Fix (XS).**
7. **Plan-apply failures can show console text in a toast.** `game_session.gd:9157-9164` puts the reason string from `DaoDoTree.can_allocate` into the failure line, e.g. "not connected… (use 'tree go N')". It is only reachable if the planner stages an invalid plan. **Fix (XS):** map reason codes to `ui.dao_do.*` keys.

### Checked and clean
- **New EN/VI content data:** capstones, affixes, manuals and masteries have identical key sets in both locales (12,105 / 212 / 69 / 615 entries), with no EN text left in VI and no snake_case.
- **`.po` files:** all 494 new entries have matching placeholders and contain no "LT" or "CP".
- **Plan allocation:** `allocate_dao_do_plan` dry-runs on a cloned character and then commits once.
- **Re-attune gates:** owned, non-named, Grade 3+, realm and skill checks, fuel and materials all hold.
- **Money paths:** Shadow Desk buy and fence, disciple errands, sworn-sibling aid, witness fees and spite-bids all go through `MoneyLedger`.
- **ADR-0006:** Shadow Desk and fence previews use scratch WorldDBs.
- **Native engine:** the `fight_engine.hpp` diff is log-only and gated by `log_enabled`; the parity goldens gained 284 rows and lost none.
- **Toasts:** the `ToastStack` trickle logic is sound, and the new eyebrow keys exist in `vi.po`.

## 4. Scope limits

- I ran nothing: no GdUnit4, no Godot launch, no world-sim re-run. Closures of P1-4, P1-5, P1-6 and P3-3 rest on the code paths I traced plus the campaign's own `world-sim-60y-post-fix.md`. I did not compare `ledger_digest` myself. The UI evidence is `ui-crawl-post-fix.json`.
- The `bin/` native DLLs are untracked, so I could not confirm that the desktop runtime was rebuilt to match `fight_engine.hpp`. `fight_core.wasm` was rebuilt.
- I read these only where cited, not in full: `map_screen.gd` (+1,474), `game_query.gd` (+2,104), War Room 2-column layout and debounce, Map Lenses v2, `item_factory.gd` affix pools, the 19 capstones and 19 masteries as content, the Thiên-tier manuals, the auction clearing math, Great Projects un-stall, `cave_abode.gd`, `discovery.gd` `corroborate_clue` logic, and the `beasts`, `abode`, `sect` and `economy` windows beyond grep.
- Not counted as findings:
  - Shadow Desk and sovereign-lever English result strings. They follow the existing pattern where `_finish_market_result` passes `message` through to the result lines.
  - The deferred items you excluded.
- Nothing in the repo was written or modified. The only files I wrote were temporary diff dumps in `%TEMP%`.
