## Final pre-commit sign-off review (Opus, clean-room, read-only)

**Verdict: SHIP WITH POLISH.** Open issues: **0 P0 / 0 P1 / 0 P2 / 6 P3**. Of my 13 earlier findings, **9 are Closed, 4 are Partial and none are Still Open**. Every P2 is either closed or down to a P3 remainder. Nothing open breaks money conservation or game state, and each fix is XS to S.

**Two things to know first:**
- **The base commit moved.** `HEAD` is now `7ba54bce1`, one commit after `64b8fa496`. That commit only changed `game_session.gd` (breakthrough perk-fee gating) and `map_screen.gd` (`_init`). I diffed the working tree against `7ba54bce1` and did not review that commit.
- **The trait numbers for the two seeds are almost identical.** In `world-sim-60y-post-fix.md`, the year-1260 trait breakdowns at line 41 (seed 11) and line 56 (seed 23) match in 15 of 16 kinds (grieving 348, renowned 75, battle_hardened 31, and so on). Only grudge differs (20 vs 16), while census, prices and wars differ between the seeds. Nothing in the trait counting (`tools/balance/world_sim.gd:416-428`) explains that. Two different seeds landing on the same numbers is very unlikely, so it may be a copy error. This is why P1-4 stays Partial.

### 1. Closure audit

| ID | Status | Evidence |
|---|---|---|
| **P1-4** Trait permanence and diversity | **Partial** | All the code paths are in place: `npc_traits.gd:1817-1849`, `world_ticker.gd:1018-1020`, and violent-death grudge in `world_ticker_demographics.gd` `_bereave`. The near-identical seed numbers above stop me confirming the result. One gap is new: see N3. |
| **P2-1** Runtime events give permanent traits | **Closed** | `cast_life_engine.gd:1689-1690, 2001-2014`. Runtime outcomes now go through `NpcTraits.grant(..., db)` and only count as a change when the grant isn't refused. Permanence needs an explicit `"permanent"` flag, and no entry in `cast_life_events.json` sets it. `grant_authored` is now used only by world seeding (`:759`). |
| **P2-2** Refreshing a trait wipes its permanence | **Closed** | `npc_traits.gd:1799-1800`: the refresh only resets the timer when `expires >= 0` and the trait is not authored. |
| **P2-3** Blank opponents in the Hegemony war tooltip | **Closed** | `sect_politics.gd:3683-3697` and `3708-3722` return `opponent_id`, `opponent_name` and `war_ordinal`. They are used at `game_query.gd:12743-12762` and `rankings_window.gd:1651-1664`. |
| **P2-4** Heat wiped after each Shadow Desk action | **Closed** (leftovers in N1) | `game_session.gd:671-672` now keeps `thien_xu_heat` when the player record is resynced. |
| **P2-5** Chronicle events in raw English | **Partial** | The `text_key` values `history.chronic_shortage` (`world_economy.gd:2075`) and `history.black_market_scandal` (`market.gd:2866`) now exist in both EN and VI. But some inserted words are still fixed in English: see N2. |
| **P3-1** Autopsy opens a tab that doesn't exist | **Closed** | `map_screen.gd:6342`: `open_tab("combat")`. |
| **P3-2** Numbered war name not shown | **Closed** | `war_ordinal` is in the war-declared event's text parameters (`sect_politics.gd:2016`). The EN and VI `.po` line 16130 shows it as a number, so the English-only `_ordinal_word` never reaches the player. |
| **P3-3** Hard-coded "LT" | **Closed** | New "LT" text appears only in `_t_or` fallbacks whose keys exist in both `.po` files (for example `places_panel.gd:1346-1365`, `map_screen.gd:15234`). The "LT" at `character_window.gd:1861/2310` was already in HEAD. The only "LT" left in either `.po` is the gamepad LT/RT trigger. |
| **P3-4** Burn-life odds overstated | **Closed** | `advisor.gd:2341-2376`: `odds + (1-odds)(1-lethal)·retry`, computed on the age after the burn. |
| **P3-5** Hard-coded tuning | **Partial** | The Hắc Thị standing hits now come from `economy.json` (`market.gd:2817-2818`). The errand values are still not read from config: see N4. |
| **P3-6** Raw ▸ / ✦ glyphs | **Closed** | Both strings in EN and VI are clean. Added source lines contain no ▸ ✦ ◆ glyph outside comments. |
| **P3-7** Console text in plan-apply toasts | **Partial** | Node failures now map to reason codes (`game_session.gd:9325-9429`), and all 10 `ui.dao_do.err_*` keys exist in EN and VI. The mastery failure branch (`9433-9443`) still puts raw English from `dao_do_mastery.gd` in `lines`, for example "Cluster Mastery reallocation is disabled." |

### 2. New findings (all P3)

**N1. Shadow Desk heat decays through three different paths that use different year keys**
- **Where:**
  - `game_session.gd:1681-1688`: takes off a fixed `-1` each year (ignoring the `thien_xu_heat_decay_per_year` setting) and stamps `thien_xu_heat_year`.
  - `world_economy.gd:1992-2000` and `market.gd:2707-2734`: decay using `thien_xu_heat_last_decay_year`.
  - `game_session.gd:673-674`: when the player record is resynced, only `thien_xu_heat_year` is kept, so `_last_decay_year` is dropped. `market.gd:2719-2721` then re-stamps it with no decay.
- **Impact:**
  - Heat loses 1 per year, or 2 in a year with no resync. So the rate depends on how often the player acts.
  - `fence_quote` (`market.gd:2943`), a read-only quote, mutates the live record through `get_record` (`:2746-2751`). That breaks ADR-0006 if it runs on the live database.
  - The desk shows the raw heat (`query_market.gd:839-840`), but the scandal risk uses the decayed value, so the two can disagree.
- **Fix (XS):**
  - Keep one decay path, the configured `world_economy` one, and remove the yearly `-1` in `game_session`.
  - Keep `thien_xu_heat_last_decay_year` when resyncing the player record.
  - In the risk query, compute the decay on a copy.

**N2. The localized chronicle templates still insert English words (rule R-12)**
- **Where:**
  - `world_economy.gd:2077`: `"class"` is filled with `_shortage_class_label()` (`:1974-1988`), which returns hard-coded English such as "Tier 3 Pills". The `class_key` passed alongside it is never read. `loc.gd:1250-1323` doesn't resolve it, though `ui.economy.class.pill3` already exists in VI.
  - `"price": "%.2f"` uses a decimal point instead of the Vietnamese comma. The same happens in `places_panel.gd:1350/1357`, which shows "0.15 mùa".
  - `market.gd:2851`: the hub name comes from `name_en`, even though the data has `name_vi`. Line 2934 does the same for the quote's `hub_name`.
- **Impact:** Vietnamese chronicle lines read like "Thiếu hụt Tier 3 Pills…" or "…tại Night Rain Black Market".
- **Fix (S):**
  - Resolve `class_key` in `_enrich_chronicle_params`.
  - Pass `hub_id` and pick `name_vi` or `name_en` by locale.
  - Format numbers through `LocaleFormat`.

**N3. A permanent seeded trait can still be replaced by its opposite**
- **Where:** `npc_traits.gd:1802-1811`. This replacement branch has no check for permanent traits, unlike the eviction loop at `:1823-1829`.
- **Impact:** War losers are given `shaken` (`sect_politics.gd:2528`, `:2553`), and it silently replaces an authored permanent `battle_hardened`. The same could happen to `renowned` if anything grants `disgraced`.
- **Fix:** Decide whether that is intended. If it isn't, skip the replacement when the existing trait is authored or has `expires < 0`.

**N4. The errand tuning in config is never read**
- **Where:** `ties.gd:1054-1069` reads `masters.*` and then the top level of `sects_members.json`. The keys actually sit under `disciple_errand` (`sects_members.json:672+`).
- **Impact:** The game always uses the in-code defaults. They happen to match the JSON values, which hides the problem until someone retunes the file.
- **Fix (XS):** Read the `disciple_errand` block.

**N5. Trait-count evidence anomaly.** This is the near-identical seed data described at the top. **Fix:** re-run both seeds, or regenerate the report from the raw world-sim output.

**N6. The mastery failure branch still shows raw English.** This is the P3-7 remainder in the table above. **Fix (XS):** map the reasons from `dao_do_mastery.gd` to keys.

### 3. Checked and clean
- **Native engine:** the `fight_engine.hpp` change is log-only. The new miss-tracking and ward-row code is inside `log_enabled` (`:2023`, `:3138`, `:6051`), so bulk sims don't pay for it. The DLLs (built 13:26–13:27) and `fight_core.wasm` (13:43) are newer than the `.hpp` (13:26:07), so the "can't confirm the rebuild" caveat from my last review no longer applies.
- **Ward feedback in fights:** the visual and sound effects only play on a fresh shield raise (`fight_screen.gd:5616`). Recharge ticks only add a "recharges" log line, at most about 4 per refill (`shield_recharge` is 0.25). The HUD tracks standing and `sh:` bars by `bar_key` without them overwriting each other (`fight_hud_telegraphs.gd:1349-1471`).
- **Sect diplomacy co-pay:** money moves through `MoneyLedger` or the ledger transfer. When the destination is the player's own sect, it is rerouted to the pool, so the co-pay can't be a free self-payment.
- **Demographics:** `grant()` now calls `sync_purse` and `put` (`world_ticker_demographics.gd:281-287`). The grudge goes to the killer, and a grudge followed by grieving can't evict a live trait.
- **`.po` files:** EN and VI have the same key set. There are no placeholder mismatches apart from one false hit from my parser on a multi-line VI entry.

### 4. Scope limits
- I ran nothing. Closures rest on the code I traced and on the two evidence files.
- I only spot-checked `sect_window.gd`, `tribulation_screen.gd`, `character_window.gd`, `cave_abode.gd` and most of the `map_screen.gd` and `game_query.gd` additions, so I'm not calling them clean.
- I wrote nothing to the repo. The only file I created is a temporary diff dump in `%TEMP%`.
