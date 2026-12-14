# Phase 0 Independent Tri-Review: Living World — Observer Mode, God Mode & All-Agent NPC Agency

> **Date:** 2026-12-14  
> **Reviewer:** Independent Principal Game Designer, UX Director & Systems Architect (Gemini 4 Neon)  
> **Scope:** Combined `/design-review` (`#50`, `#51`) + `/ux-review` & UX Improvement Pass (`observer-and-chronicle.md`) + `/architecture-review` (`ADR-0017`, `ADR-0011`, `ADR-0014`, Master Plan) + `/consistency-check` (7 upstream GDD amendments, `entities.yaml`, `art-bible.md` §§1–4, and live shipped GDScript contracts)  
> **Status:** Read-only audit report — zero source, GDD, ADR, UX, plan, or registry files modified.

---

## Executive Verdicts

| Review Track | Target Artifact(s) | Verdict | Blocking Summary |
|---|---|---|---|
| **GDD `#50`** | `design/gdd/observer-god-mode.md` | **NEEDS REVISION (FAIL / BLOCKED)** | Formula B invents non-existent `MoneyLedger` buckets & misses `POSSESSED_SANDBOX` player-target accounting; Formula C (`rating_stride`) breaks `ADR-0002` speed-invariance determinism & starves `T-2` auction mirrors; lethal-duel replay descriptors drift after `npc_death()` strips loser gear. |
| **GDD `#51`** | `design/gdd/npc-agency-and-arcs.md` | **NEEDS REVISION (CONCERNS / BLOCKED)** | `S8.3` biography/travel events risk tripping `WorldTickerPruning._has_chronicle_or_biography_event()` (blowing `25 MiB` save cap); Formula D `escape_mitigation` clamps at `0.0` (nullifying Reckless `-0.15` for Luyện Khí & making `fatal_cap = 0.65` unreachable); Formula C `route_dist_km` / `route_step_id` mismatched with `world_continent.json` integer IDs & `Travel` graph; `CastLifeEngine` actor-lock & `4/2` caps unsynced with `living-world-tick.md`. |
| **UX Spec** | `design/ux/observer-and-chronicle.md` | **NEEDS REVISION (CONCERNS + HIGH-ROI UX UPGRADES)** | Hard `1280×720` horizontal collision when `Z6 (62% = 794 px)` + `God Drawer (300 px)` + `Z2 (~104 px)` + `Z1a Pause Banner` open together; `save["frontend"]` key/enum mismatch vs `ADR-0011` & `save-load.md`; `W` hotkey clashes with `[W]` Wiki label & `Space`/`1`/`2`/`3` blocked by `_is_map_clear_for_hotkeys()` when `Z6` is open. Strong Art Bible compliance & accessibility discipline. |
| **ADR-0017 / Architecture & Plan** | `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md`, `adr-0011` (`L382–407`), `adr-0014` (`L393–417`), `production/plans/living-world-observer-god-mode.md` | **CONCERNS (HOLD `ADR-0017` ACCEPTANCE)** | Shipped `session_persistence.gd`, `game_session.gd`, and `game_query.gd` have hard `player == null` crash/refusal sites, `sync_player()` destroys cast/agency fields on possessed NPCs, `POST_DEATH_OBSERVER` breaks `_start_ratings()` & leaves Continue-mode `STATUS_SUCCESSION` escrow unsettled, `enable_sandbox_mode()` is missing from `ADR-0017` allowlist, and `ADR-0017` vs Master Plan disagree on Phase 1–3 sequencing. |
| **Cross-Doc Consistency** | All Phase 0 docs + 7 upstream GDDs + `entities.yaml` | **FAIL (10+ CONTRACT DRIFTS)** | Key-name drifts (`observer_auto_pause` vs `observer_autopause_prefs`; `active` vs `active_arcs`; `observer_watched` top-level vs nested in `agent`), missing Formula H equation update in `regional-economy-trade.md:543`, stale `2/1` caps in `living-world-tick.md:158-159`, broken file paths in Master Plan & `ADR-0017`, and constant-name aliases vs `entities.yaml`. |

### Finding Count Summary

| Tier | Count | Definition |
|---|---:|---|
| **`P0`** | **7** | Release/Phase-0 exit blockers: simulation corruption, determinism break, save-cap explosion, hard runtime crashes on `player == null`, schema conflicts, and `1280×720` layout collapse. |
| **`P1`** | **9** | Contract gaps, allowlist/hotkey/formula bugs, and cross-document inconsistencies that will cause CI failures or implementation rework if left unfixed. |
| **`P2`** | **8** | High-ROI game-design, simulation-pacing, and UX/game-feel improvements that make Observer Mode, World History, and God Mode genuinely compelling to play. |
| **`P3`** | **6** | Minor polish, stale Open Questions, icon/font hygiene, and test-folder alignment. |

---

## P0 — Blockers (Must Fix Before Accepting `ADR-0017` or Starting Phase 1)

### P0-01: `MoneyLedger` Formula B vs. Formula H & `money_ledger.gd` Contract Mismatch + `POSSESSED_SANDBOX` Player-Purse Conservation Bug
- **Locations:**
  - `design/gdd/observer-god-mode.md` §Formulas B (`L122–142`)
  - `design/gdd/regional-economy-trade.md` §Formulas H (`L543`, `L565`, `L615`)
  - `design/registry/entities.yaml` (`L4157–4173`)
  - `src/gameplay/economy/money_ledger.gd` (`L261–309`, `L422–489`)
- **Problem:**
  1. **Broken Formula B equation:** `observer-god-mode.md:130` and `entities.yaml:4171` write:
     `divine_ledger_gap = (W_end - W_start) - (mine + auction_net - burn_upkeep - burn_craft - burn_dead + divine_faucet - divine_sink)`.
     Neither `regional-economy-trade.md:543` nor `src/gameplay/economy/money_ledger.gd:477–489` has `W_start`, `W_end`, `auction_net`, `burn_upkeep`, or `burn_dead` (auctions are transfers, not a faucet; upkeep is `burn_works`; heirless loss is `burn_heirless`). It also drops `burn_stone`, `burn_fees`, `burn_formation`, `burn_abode`, `burn_great_project`, and `player_net`.
  2. **Incomplete Formula H amendment:** `regional-economy-trade.md` added `divine_faucet`/`divine_sink` to the Variables table (`L565`) and prose (`L615`), **but never added `+ divine_faucet − divine_sink` to the actual Formula H `money_balance` expression at `L543`**.
  3. **`POSSESSED_SANDBOX` player-target conservation bug:** In `src/gameplay/economy/money_ledger.gd:424, 444`, `money_in_world()` excludes `is_player` records from `M`, while `mint("player", n, cause)` and `burn("player", n, cause)` update `player.linh_thach` AND `b.player_net` together (`L278–280, L306–308`) so `gap == 0`. If `GodModeOps.grant_stones()` / `drain_stones()` targets the currently possessed player (`player != null and target_id == player.id`) via `"npc:" + pid`, it mutates `db.people[pid]` (which `sync_player()` immediately overwrites!) and breaks `season_check().gap`.
  4. **Between-tick ledger lifecycle:** `WorldTicker.tick()` calls `money.open_season()` at S1 (`src/gameplay/world/world_ticker.gd:285`), wiping `m_books`. Because God-Mode edits happen **between ticks** while paused, `GodModeOps` must book into the active `m_books` (via `mint(..., "divine_faucet")` / `burn(..., "divine_sink")`) so immediate `season_check()` holds `|gap| < 1e-5` AND the next S1 `open_season()` snapshots the updated `M` cleanly.
- **Recommended Fix:**
  - Rewrite `observer-god-mode.md:130` and `entities.yaml:4171` to match `regional-economy-trade.md` Formula H and `money_ledger.gd:488` verbatim:
    `divine_ledger_gap = (M' - M) - (minted_total - burned_total - player_net)` where `minted_total = F_mine + divine_faucet` and `burned_total = burn_works + burn_stone + burn_fees + burn_formation + burn_abode + burn_craft + burn_great_project + burn_heirless + divine_sink` (with `divine_faucet = 0.0`, `divine_sink = 0.0` in all non-sandbox play).
  - Add `+ divine_faucet − divine_sink` to `regional-economy-trade.md:543`.
  - Specify in `ADR-0017` §2 and `observer-god-mode.md` Rule 7a that `MoneyLedger.divine_grant` / `divine_drain` routes through `MoneyLedger.PLAYER` (`"player"`) whenever `session.player != null and target_id == session.player.id`, and through `"npc:" + pid` / `"sect:" + sid` otherwise, using `mint(..., "divine_faucet")` / `burn(..., "divine_sink")` with `min(max(0.0, available_lt), clamp(drain_lt, 0, max_divine_stones_per_op))` so fractional float purses never go negative.

---

### P0-02: `rating_stride` Breaks `ADR-0002` Playback-Speed Determinism, Starves `T-2` Auction Mirrors, and `POST_DEATH_OBSERVER` Silently Freezes Ratings Forever
- **Locations:**
  - `design/gdd/observer-god-mode.md` Rule 4 (`L36`), Formula C (`L144–160`), `AC-OG-07` (`L265`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` §3 (`L127–131`)
  - `docs/architecture/adr-0014-world-scale-and-simulation-budget.md` (`L411–413`)
  - `src/gameplay/session/game_session.gd` (`L74–75`, `L12829–12880`)
  - `src/gameplay/world/world_ticker.gd` (`L1004–1006`)
  - `design/gdd/living-world-tick.md` Rule 21 (`L65`, `L86`)
- **Problem:**
  1. **Playback speed changes world history (violates `TR-sim-001` / `ADR-0002`):** `WorldTicker` S5 duels (`world_ticker.gd:1004–1006`), `CastLifeEngine`, and `S8.3` `NpcAgencyEngine` call `ratings.world_fight()` and `ratings.rating_of()`. If `1x` updates `ratings` every season (`stride = 1`), `4x` every `4` seasons, and `10x` every `12` seasons, then running the **exact same seed** at `1x` vs. `4x` vs. `10x` yields different `ratings`, different duel winners, different deaths, and divergent multi-century histories — violating `game_session.gd:74–75` (*"results do not depend on how fast the season was played"*).
  2. **`MarketAuctions` `T-2` `"m"` mirror starvation:** `living-world-tick.md:65` piggybacks auction mirror-duel evaluation onto `SeasonBatch` on season `T-2`. Skipping `_start_ratings()` at `4x`/`10x` skips `T-2`, leaving Great-Seat auction `eval_cache` empty or inconsistent.
  3. **`POST_DEATH_OBSERVER` silent freeze:** Shipped `game_session.gd:12830` begins `_start_ratings()` with `if not ratings_on() or life_over: return`. Because `enter_observer_mode("post_death")` requires `life_over == true` (`ADR-0017:88`) and never clears it, ratings **never run again** in `POST_DEATH_OBSERVER`.
  4. **One-season lag on catch-up refresh:** `_roll_ratings()` (`game_session.gd:12874–12880`) applies `_rating_prev` one season late. Calling `_start_ratings()` inside `observer_refresh_ratings()` when paused only populates `_rating_batch` — it will **not** apply to `WorldDB` until two more seasons pass unless `_finish_ratings(true)` drains and applies it immediately.
- **Recommended Fix:**
  - Make an explicit architectural ruling in `#50` Formula C and `ADR-0017` §3:
    - **Option A (Recommended — Speed-Invariant Determinism):** Use a **fixed Observer cadence** independent of UI clock speed (e.g., `observer_rating_stride = 4` seasons in all Observer speeds, or reuse `_bulk_begin` budget scaling) **OR** explicitly document and accept in `ADR-0017` & `#50` that `rating_stride` trades `1x`/`4x`/`10x` bit-equality for `10x` throughput (with `AC-NA-14` determinism defined at fixed speed).
    - **Mandatory regardless of Option A/B:** (i) Force-run `MarketAuctions` `T-2` `"m"` mirror waves even on strided seasons (zero-panel/zero-pair mirror-only batch); (ii) update `game_session.gd:12830` to `if not ratings_on() or (life_over and not is_observer_mode()): return`; (iii) specify that `observer_refresh_ratings()` calls `_finish_ratings(true)` (draining `_rating_prev` + planning and immediately applying a fresh batch when `abs_season > last_rating_season`) so rankings are genuinely fresh while paused.

---

### P0-03: Lethal-Duel Spectator Replay Drift (Loser Dies & Loses Equipment Before `[Spectate ⚔]` Runs)
- **Locations:**
  - `design/gdd/observer-god-mode.md` Rule 6 (`L45–47`), `AC-OG-09` (`L267`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` §4 (`L137–146`), Risk 1 (`L347–348`)
- **Problem:**
  - `ADR-0017` Risk 1 assumes post-fight stat drift only affects *multi-year-old* buffered replays and claims *"immediate replay from the Season Pause Banner compiles exact same-season builds"*.
  - **That is false for every lethal duel** (`S5`, `S8.3` vendetta/arc duels, and `GodModeOps.force_duel(..., lethal=true)`): `WorldTicker.npc_death()` executes **during the tick / before the Season Pause Banner appears**, setting `loser.alive = false`, transferring all of the loser's weapons/treasures/talismans to heirs or killers, releasing their Spirit Beasts, and clearing their natal item!
  - When the player immediately clicks **`[Spectate ⚔]`** on the Pause Banner, compiling `b_id` from live `WorldDB` builds a **dead, naked, unarmed fighter** (or fails `FighterCompiler` alive checks), producing a completely different fight and winner than the duel that just happened — directly violating `AC-OG-09`.
- **Recommended Fix:**
  - Capture a lightweight pre-settlement fighter snapshot (`build_a`, `build_b` from `FighterCompiler` — `~2–4 KiB` per duel, `< 128 KiB` total for 32 entries, negligible inside the `25 MiB` budget) **before** `WorldTicker.npc_death()` settles the outcome (at minimum in an in-session `_replay_build_cache` AND optionally embedded compactly in `replay_descriptors` for the latest `32` descriptors, falling back cleanly to live compile only if absent). That guarantees 100% bit-identical playback for both lethal duels and older buffered replays.

---

### P0-04: Uninventoried `player == null` Crash/Refusal Sites, `sync_player()` Cast-Data Destruction, and Unsettled Continue-Mode Succession Escrow
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` §1 (`L81–96`), §6 (`L178`)
  - `design/gdd/codex-karmic-carryover.md` Rule 3–4 (`L54–69`)
  - Shipped code:
    - `src/gameplay/session/session_persistence.gd` (`L43`, `L122`, `L176–180`, `L247–253`, `L316–354`)
    - `src/gameplay/session/game_session.gd` (`L663–675`, `L771–772`, `L808–817`, `L12830–12841`; `937` total `player.*` refs)
    - `src/gameplay/session/game_query.gd` (`L1982`; `52` total `s.player.*` refs)
    - `src/gameplay/session/advisor.gd` (`12` total `player.*` refs)
- **Problem:**
  1. **Save/Load hard crashes & refusals when `player == null`:**
     - `session_persistence.gd:43` unconditionally reads `s.player.id` (null crash in `to_dict()`).
     - `session_persistence.gd:122` returns `ERR_INVALID_PARAMETER` whenever `s.player == null` — **saving is completely broken in Observer Mode**.
     - `session_persistence.gd:176` rejects `player_id == ""`, `L248–253` requires `raw_people_v.has(pid)` and `Character.validate_dict(raw_player_rec)`, and `L329–354` rejects `playthrough_status == "observer"` and asserts `player_alive`.
  2. **Immediate `CharacterWindow` crash in Observer Mode:** `game_query.gd:1982` executes `(mine if partner == str(s.player.id) else other).append(row)` — opening **any** character sheet when `s.player == null` throws a null-instance crash!
  3. **`sheet()` & `pending_blocker()` traps:** `game_session.gd:772` calls `StatSheet.build(player, gd, db, tree)` unguarded (called by `_start_ratings()` at `L12841`). Meanwhile `is_life_over()` (`L809`) returns `true` when `life_over == true`, which makes `pending_blocker()` (`L816`) return `{"kind": "life_over"}` in `POST_DEATH_OBSERVER` — blocking UI actions that check `pending_blocker().kind != "none"`.
  4. **`sync_player()` silently destroys possessed NPC metadata (`game_session.gd:663–675`):** When the player possesses an authored cast member or notable NPC (`POSSESSED_SANDBOX`), `sync_player()` rebuilds `rec = player.to_dict()` and hardcodes `rec["created_by"] = "player"` (`L664`), **erasing `created_by` (`"cast"`/`"history"`), `fixed`, `fates`, `agent`, `observer_watched`, `prior_observed_host`, and `has_ledger_or_biography_milestone`**!
  5. **Continue-mode `STATUS_SUCCESSION` escrow orphan leak:** When a Continue-mode player dies, `_end_life()` holds their purse, items, abode escrow, and companions intact on `last_death.player_id` / `w_succession_escrow` (`codex-karmic-carryover.md:61–69`, `session_succession.gd:15–36`) until an heir or rebirth is chosen. If the player instead clicks **"Keep Watching World"** (`enter_observer_mode("post_death")`), neither `#50`, `codex-karmic-carryover.md`, nor `ADR-0017` settles that held estate (`WorldMoney.settle_death` / `estate_at_death` / beast release / clearing `w_succession_escrow`), permanently trapping stones and items outside the world economy!
- **Recommended Fix:**
  - Add an explicit **`player == null` & Possession Preservation Checklist** to `ADR-0017` §1 & Master Plan Story 1.1 / 2.2 covering every site above (`session_persistence.gd:43,122,176,248,316–354`; `game_session.gd:663–675,771,808,815,12830–12841`; `game_query.gd:1982` + all 52 `s.player.*` sites; `advisor.gd` 12 sites).
  - Preserve `old["created_by"]` (when non-empty), `fixed`, `fates`, `agent`, `observer_watched`, `prior_observed_host`, and `has_ledger_or_biography_milestone` inside `GameSession.sync_player()` (`L663–675`).
  - Specify in `observer-god-mode.md` Rule 2, `codex-karmic-carryover.md` Rule 4, and `ADR-0017` §1 that `enter_observer_mode("post_death")` from Continue `STATUS_SUCCESSION` settles any held `estate_held` / `w_succession_escrow` via normal death settlement (`WorldMoney.settle_death` + companion release) so zero stones/items/beasts remain orphaned.

---

### P0-05: `save["frontend"]` Key-Name, Allowed-Values & Scope Contradictions Across 4 Authoritative Docs
- **Locations:**
  - `design/ux/observer-and-chronicle.md` (`L214`, `L245`, `L447`, `L512`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (`L181–184`, `L292`)
  - `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md` (`L394–398`)
  - `design/gdd/save-load.md` (`L228`, `L248`)
- **Problem:** Four Phase 0 documents disagree on the exact `save["frontend"]` schema that `MapSaveCoordinator.parse_frontend_block()` (`src/ui/greybox/map_save_coordinator.gd`) must parse:
  | Field | `ADR-0017` & UX Spec | `ADR-0011` (`L394–398`) & `save-load.md` (`L228, 248`) |
  |---|---|---|
  | Auto-pause map key | **`observer_auto_pause`** | **`observer_autopause_prefs`** *(different key!)* |
  | `observer_clock_speed` enum | `{"pause", "1x", "4x", "10x"}` (default `"pause"`) | `{"1x", "4x", "10x"}` *(omits `"pause"`!)* |
  | `observer_drawer_open` | Present (`bool`, default `false`) | **Omitted** |
  | `map_traveler_filter` | Present (`{"off","watched","arc_leads","elites"}`) | **Omitted** |
- **Recommended Fix:**
  - Lock **one** canonical 4-key schema across `ADR-0011`, `ADR-0017`, `save-load.md`, and `observer-and-chronicle.md`:
    1. `observer_clock_speed`: `String` in `{"pause", "1x", "4x", "10x"}` (default `"pause"`; on load, UI always starts paused for safety per UX Spec `1G`, using saved value only as "last running speed" for `Space` resume — or store `observer_last_speed` in `{"1x", "4x", "10x"}` so semantics are unambiguous!).
    2. `observer_auto_pause`: `Dictionary` of `trigger_key -> bool` (replace `observer_autopause_prefs` in `ADR-0011` & `save-load.md`).
    3. `observer_drawer_open`: `bool` (default `false`).
    4. `map_traveler_filter`: `String` in `{"off", "watched", "arc_leads", "elites"}` (default `"watched"` in Observer Mode, `"off"` in Mortal Play).

---

### P0-06: `WorldDB` Schema Conflicts & S11 Compaction Exemption Trap Threatening the `25 MiB` Save Cap
- **Locations:**
  - `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md` (`L386–390`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (`L173–176`, `L187`)
  - `production/plans/living-world-observer-god-mode.md` (`L72–75`)
  - `design/gdd/npc-agency-and-arcs.md` (`L24`, `L70`, `L211`)
  - `src/gameplay/world/world_ticker_pruning.gd` (`L89–111`, `L177–185`)
- **Problem:**
  1. **Conflicting field placement (`observer_watched` & `prior_observed_host`):** `ADR-0011:390` nests `observer_watched` and `prior_observed_host` **inside** `people[pid].agent`, whereas `ADR-0017:176`, `Master Plan:75`, `save-load.md:249`, and `#50:28, 39` place them as **top-level optional booleans on `people[pid]`**. Nesting them inside `agent` breaks Phase 1 (before `agent` exists) and breaks compact omission of idle `agent` dicts.
  2. **Conflicting `world:w_npc_arcs` field names:** `ADR-0017:174` uses `{id, next_arc_seq, active, recent_closed_ids}`; `Master Plan:74` uses `{active_arcs, resolved_summary, next_arc_seq}`.
  3. **S11 compaction trap (`world_ticker_pruning.gd:89–111`):** Shipped `_has_chronicle_or_biography_event()` exempts **any** dead person who has an event with `ev_type == "biography"` **or** `data.has("tier")` **or** `data.has("id")`. With `21.21 MiB` baseline save size (`ADR-0014:364`) leaving only `~3.79 MiB` of headroom under `25 MiB`, if `S8.3` logs routine travel/intent events on Tier-2 NPCs with `type == "biography"` or `data.tier` / `data.id`, S11 will silently stop compacting dead Tier-2 strangers across 100-year runs and **breach `AC-NA-12` / `AC-SL-26` (`<= 25 MiB`)**.
- **Recommended Fix:**
  - Amend `ADR-0011:390` so `observer_watched`, `prior_observed_host`, and `has_ledger_or_biography_milestone` are **top-level optional booleans on `people[pid]`** (omitted when `false`), keeping `agent` strictly `{tier, ambitions, travel, last_notable_season, arc_id}` (omitted when default Tier-2 idle).
  - Unify `world:w_npc_arcs` schema in `Master Plan:74` to match `ADR-0017:174` (`{id: "w_npc_arcs", next_arc_seq, active, recent_closed_ids}`).
  - Add an explicit event-type rule in `#51` Rule 7, `ADR-0017` §6, and `world_ticker_pruning.gd`: routine S8.3 Tier-2 intent/travel logs use non-news `type: "npc_agency"` (without `data.tier` or `data.id` keys) so they remain eligible for S11 pruning/compaction unless the cultivator earns `has_ledger_or_biography_milestone == true`, `observer_watched == true`, `prior_observed_host == true`, or cast status.

---

### P0-07: `1280×720` Horizontal Layout Collision (`Z6 + God Drawer + Z2 + Z1a Pause Banner`)
- **Locations:**
  - `design/ux/observer-and-chronicle.md` Navigation Layout (`L36–69`), Surface 4 (`L274`), Surface 5 (`L295`), Surface 7 (`L411`)
- **Problem:**
  - At `1280×720` (`1,248 px` usable width inside `16 px` margins):
    - `Z6` Side Panel (`CharacterWindow`, `SectWindow`, `WorldLegendsWindow`) = `62%` × `1280` = **`794 px`**.
    - `God-Mode Drawer` = **`300 px`** (docked immediately left of `Z2`).
    - `Z2` Right Column (6 world buttons + Watch Dock) = **`~88–104 px`** (+ spacing).
    - Sum = **`1,182–1,198 px`**, leaving only **`50–66 px`** of map corridor!
  - This is not an edge case — it is the **primary God-Mode interaction** (clicking `[✦ Intervene]` on `CharacterWindow` opens the God-Mode Drawer while keeping `CharacterWindow` open so the user sees immediate stat/biography feedback).
  - Worse, `Surface 4` (`L274`) defines the Season Pause Banner width as `min(780, available_corridor_w - 32)`: when `Z6` and the Drawer are open, `available_corridor_w - 32 = 18 px`, causing catastrophic text wrapping / overlap and failing `crawl_ui.gd` (`AC-OG-18`).
- **Recommended Fix:**
  - Add an explicit **Responsive Layout Arbitration Rule** to `design/ux/observer-and-chronicle.md` Navigation & Surface 5:
    1. When viewport width `< 1600 px` and the God-Mode Drawer opens: (a) auto-collapse `Z2` Watch Dock to the slim icon rail (`52 px`), and (b) clamp `Z6` panel width dynamically to `min(floor(viewport_w * 0.62), viewport_w - drawer_w - z2_rail_w - 48)` (`~880 px` if Drawer closed, **`<= 580–620 px`** when Drawer is open at `1280×720`, or allow Drawer to overlay the right edge with an explicit `"Side-by-Side / Compact"` rule leaving a clean `>= 260 px` map strip).
    2. Anchor `Z1a` Season Pause Banner directly below `Z1` centered over the **full viewport width** (`width = clamp(viewport_w * 0.54, 480, 780)`) with a clean z-order above `Z6` (and an auto-collapse/dock pill `[⏸ 8 triggers ▾]` when the player clicks into `Z6` to inspect a character, so it never obscures `Z6` headers or collapses to `18 px`).

---

## P1 — Concerns, Inconsistencies & Code-Contract Gaps

### P1-01: `ADR-0017` Allowlist Missing `enable_sandbox_mode()`, Method-Name Drift vs. Master Plan, and Wrong `ui_frontend_rule_test.gd` Path
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (`L63`, `L74–75`, `L102`, `L238–257`, `L407`)
  - `design/ux/observer-and-chronicle.md` (`L84`)
  - `production/plans/living-world-observer-god-mode.md` (`L87`, `L152`)
  - `tests/unit/ui/ui_frontend_rule_test.gd` (`L70–83`)
- **Problem:**
  1. `ADR-0017` Table 1 (`L74–75`) and UX Spec (`L84`) call `GameSession.enable_sandbox_mode()`, **but `ADR-0017` Key Interfaces (`L238–257`) omits `enable_sandbox_mode()`**. Because `ui_frontend_rule_test.gd:70–83` derives the frontend allowlist strictly from `## Action.` / `## Job.` / `## Read-only.` doc comments in `game_session.gd`, calling an omitted method from `src/ui/` fails CI.
  2. `Master Plan:87` names `enter_post_death_observer()` and `L152` names `god_mode_ops()`, whereas `ADR-0017:240, 246` names `enter_observer_mode(reason)` and `god_mode_op(op, params)`.
  3. `ADR-0017:63, 102, 407` cites `tests/integration/ui/ui_frontend_rule_test.gd`; the real path is **`tests/unit/ui/ui_frontend_rule_test.gd`**.
- **Recommended Fix:** Add `## Action. func enable_sandbox_mode() -> Dictionary` to `ADR-0017` Key Interfaces, align `Master Plan:87, 152` method names to `ADR-0017`, and fix the test path to `tests/unit/ui/ui_frontend_rule_test.gd`.

---

### P1-02: UX Hotkey Collisions (`W` vs. `[W]` Wiki) & `_is_map_clear_for_hotkeys()` Blocking Observer Clock When `Z6` Is Open
- **Locations:**
  - `design/ux/observer-and-chronicle.md` (`L149`, `L166–174`, `L180`)
  - `src/ui/greybox/map_screen.gd` (`L7536`, `L11133–11151`, `L11248`, `L11283–11296`)
- **Problem:**
  1. **`W` visual & mental clash:** On the very same Z1 bar (`observer-and-chronicle.md:148–149`), `OC4` binds **`W`** to Watchlist while `OC9` displays **`[W]`** for Wiki (`F1`)! Meanwhile, mortal Outliner already uses **`O`** (`map_screen.gd:7536`).
  2. **`Space`, `.`, `1`, `2`, `3` blocked when reading Biography / World Legends:** `map_screen.gd:11133–11151` (`_is_map_clear_for_hotkeys()`) returns `false` whenever `_win.visible` (`Z6` panel) is open! In Observer Mode, players constantly inspect a cultivator's live Biography or World Legends while running `1x`/`4x` and tapping `Space` to pause on a milestone.
  3. **`Space` & `Enter` conflict in `POSSESSED_SANDBOX`:** `map_screen.gd:11283–11296` binds `Space` to `_toggle_multi_stepper_pause()` and `Enter` to `_try_end_turn()`.
- **Recommended Fix:**
  - Rebind `OC4` (Watchlist Popover) from `W` to **`O`** (matching the mortal Outliner's `O` muscle memory and removing the `[W]` Wiki collision).
  - Explicitly state in `observer-and-chronicle.md` §2.2–2.3 that when `observer_mode == true`, clock hotkeys (`Space`, `.`, `1`, `2`, `3`) remain active even while non-modal `Z6` panels (`CharacterWindow`, `WorldLegendsWindow`, `SectWindow`) or the God-Mode Drawer are open, suppressing **only** on `InputGuards.is_text_input_active()`, Z7 modals, `GameMenu`, or `FightScreen`; when `observer_mode == false` (`POSSESSED_SANDBOX`), `Space` and `Enter` revert cleanly to mortal behavior.

---

### P1-03: `CastLifeEngine` Raised Caps (`4/2`) & Shared Actor-Lock Missing from `living-world-tick.md` and `cast_life_engine.gd`
- **Locations:**
  - `design/gdd/npc-agency-and-arcs.md` (`L49`, `L228`)
  - `design/gdd/living-world-tick.md` (`L158–159`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (`L152`, `L343`)
  - `src/gameplay/world/cast_life_engine.gd` (`L29–31`, `L48–105`)
  - `src/gameplay/world/world_ticker.gd` (`L1219–1271`)
- **Problem:**
  1. `living-world-tick.md:158–159` still specifies `max_scenarios_per_season = 2` and `max_courtships_per_season = 1`, contradicting `#51:49`, `ADR-0017:152`, and `Master Plan:30` (`4` scenarios / `2` courtships).
  2. Shipped `CastLifeEngine.tick_season()` (`cast_life_engine.gd:48–105`) only returns `logged_ids: Array` and has no `acted_ids` out-parameter. Also `world_ticker.gd:1249–1266` runs `S8_natal_sync` (`BuildGenerator.sync_natal_pause`) over `s8_events` at the end of `S8` — if `S8.3` runs after `S8_interact_events` without feeding its event IDs into `S8_natal_sync`, CF+ NPCs whose traits/items change in `S8.3` will skip Natal pause sync!
- **Recommended Fix:** Update `living-world-tick.md:158–159` to `4` / `2`, specify the exact actor-lock handoff in `ADR-0017` §5 (pass a shared `acted_ids: Dictionary` populated from `CastLifeEngine` + `ScriptedWorldEvents` + `EvergreenWorldCycles` into `NpcAgencyEngine.tick_season()`), and append `S8.3` event IDs into the `BuildGenerator.sync_natal_pause` pass (or run `S8_natal_sync` immediately after `S8.3` and before `S8b_ties`).

---

### P1-04: `#51` Formula D `escape_mitigation` Floor Bug (`0.0`) Nullifies `Reckless` for Luyện Khí & Makes `fatal_cap = 0.65` Unreachable
- **Locations:**
  - `design/gdd/npc-agency-and-arcs.md` §Formulas D (`L166–183`)
  - `design/registry/entities.yaml` (`L4288–4306`)
- **Problem:**
  - Formula D defines:
    `escape_mitigation = clamp(realm_escape[r] + talisman_bonus + cautious_bonus + cast_early_buffer(year, is_cast), 0.0, escape_cap)`
    `p_arc_fatal = clamp(base_fatal[cause] * (1.0 - escape_mitigation), fatal_floor, fatal_cap)`
  - Because `escape_mitigation` clamps below at **`0.0`**, a `Reckless`/`Bloodthirsty` (`cautious_bonus = -0.15`) Luyện Khí (`r = 0`, `realm_escape = 0.0`, no talisman, non-cast) cultivator clamps to `0.0` — getting **zero lethal-risk penalty** from being Reckless!
  - Furthermore, because `max(base_fatal) = 0.50` and `1.0 - escape_mitigation <= 1.0`, `p_arc_fatal` can never exceed `0.50`, rendering `fatal_cap = 0.65` mathematically dead.
- **Recommended Fix:** Change the lower clamp of `escape_mitigation` from `0.0` to **`-0.30`** (configurable `escape_floor = -0.30` in `npc_emergent_arcs.json`) so Reckless/Bloodthirsty Luyện Khí cultivators genuinely suffer `+15%` higher relative mortality (`0.50 * 1.15 = 0.575`, up to `0.65` with stacked reckless traits/wounds), and sync `entities.yaml:4304`.

---

### P1-05: `#51` Formula C `route_dist_km`, `route_step_id`, & Place-ID Mapping Underspecified Against `world_continent.json` / `Travel`
- **Locations:**
  - `design/gdd/npc-agency-and-arcs.md` Rule 4 (`L44–46`), Formula C (`L144–160`)
  - `design/registry/entities.yaml` (`L4257–4271`)
  - `src/gameplay/world/continent_data.gd` (`L66–85`), `src/gameplay/world/travel.gd` (`L46–165`)
- **Problem:**
  1. `world_continent.json` / `ContinentData` uses **integer place IDs** (`1..254`), while `WorldDB` `"places"` uses **string IDs** (`"l..."`) and may hold dynamically revealed/hidden places. The exact `place_id -> continent_int_id` lookup and fallback for non-continent places are unspecified.
  2. `agent.travel` persists `route_step_id` (`#51:45`, `ADR-0011:390`, `Master Plan:75`), **yet neither Rule 4 nor Formula C defines how `route_step_id` advances each season** (whether the NPC hops intermediate waypoints season-by-season or stays at origin until `eta_seasons == 0`). Without defining `route_step_id` updates (plus `origin_id` and `total_seasons`), `MapView` Traveler Overlay (`observer-and-chronicle.md:454–455`) cannot compute an accurate mid-transit map position!
  3. Formula line `#51:148` omits the `route_dist_km <= 0 -> 0` guard that `entities.yaml:4269` includes (`0 if route_dist_km <= 0 else clamp(...)`).
- **Recommended Fix:**
  - Align `#51:148` with `entities.yaml:4269` (`0 if route_dist_km <= 0 else clamp(...)`).
  - Specify `travel = {origin_id, dest_id, route_step_id, eta_seasons, total_seasons}` where `NpcTravelResolver` resolves shortest-path waypoints via `WorldDB` place `continent_id` (falling back to `Travel.quickest()` `seasons` when a place lacks a `continent_id`), updating `route_step_id` along the waypoint path proportional to `(total_seasons - eta_seasons) / total_seasons` so `MapView` renders believable mid-continent movement!

---

### P1-06: `WorldDB.set_owner()` Layer Inversion & `WorldLedgers` Module Boundary
- **Locations:**
  - `design/gdd/npc-agency-and-arcs.md` (`L99`, `L227`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (`L385`)
  - `production/plans/living-world-observer-god-mode.md` (`L107`)
  - `docs/architecture/adr-0014-world-scale-and-simulation-budget.md` (`L378–380`)
- **Problem:** Hooking Artifact Provenance directly inside `WorldDB.set_owner()` violates `ADR-0014`'s 2026-12-04 dependency-inversion rule (keeping `WorldDB` free of upward gameplay imports) — and `WorldDB.set_owner()` lacks semantic context (`year`, `kind: forged|claimed|inherited|looted|lost|transferred`, `place_id`).
- **Recommended Fix:** Introduce **`src/gameplay/world/world_ledgers.gd` (`WorldLedgers`)** as a dedicated headless RefCounted service owning `w_world_ledgers` mutations (`record_era`, `record_war`, `record_succession`, `record_artifact_event` enforcing `max_provenance_per_item = 32`), invoked explicitly from `ItemFactory`, `WorldTicker.npc_death()`, `MarketAuctions`, `GodModeOps`, and `NpcAgencyEngine`.

---

### P1-07: In-Flight God-Mode Click Queueing Contradicts `ADR-0006` / `hud.md` ("Refused, Never Queued")
- **Locations:**
  - `design/gdd/observer-god-mode.md` Edge Cases (`L184`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` §3 (`L125`)
  - `design/ux/observer-and-chronicle.md` §5.1 (`L323`)
- **Problem:** Allowing the UI to *"queue at most 1 mutating click to fire strictly after `BackgroundCall.finish()`"* creates a stale-target hazard: if the target NPC dies, changes sect, or moves during the in-flight season, firing a queued divine mutation silently acts on changed world state (violating `hud.md:548–549`: *"refused, never queued"*).
- **Recommended Fix:** Remove the "or queue 1 click" option across all three docs. While `TurnController.resolving == true`, clicking any God-Mode control **immediately latches `speed_id = "pause"` (`<= 16 ms`)**, disables mutating commit buttons (`focus_behavior_recursive` / button disable), and shows `"Finishing current season…"` in the Reply Strip; once `BackgroundCall.finish()` completes (`~70–100 ms`), controls re-enable against the fresh post-tick snapshot.

---

### P1-08: Omniscient Read-Only Observer Mode Can Pollute Profile `CodexStore` & `Lives` Policy Ambiguity
- **Locations:**
  - `design/gdd/codex-karmic-carryover.md` Rule 9 (`L200–202`)
  - `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md` (`L399–401`)
  - `design/gdd/observer-god-mode.md` Rule 3 (`L29–32`)
- **Problem:**
  1. `codex-karmic-carryover.md:200` gates Codex writes on `sandbox_mode == false` and `cheated == false`, **but does NOT exclude `observer_mode == true`**! Because `OBSERVER_READONLY` grants full omniscience over hidden sites, legendary relics, and techniques at Year 1200 Spring, inspecting them could silently unlock profile-global Codex entries without ever playing a mortal run.
  2. `codex-karmic-carryover.md:201–202` says *"A life's Lives entry is written at its death in either mode"*, contradicting `ADR-0011:400` (*"CodexStore must reject all writes"* whenever `sandbox_mode == true`) when a `POSSESSED_SANDBOX` host dies.
- **Recommended Fix:** Amend `codex-karmic-carryover.md:200–202` and `observer-god-mode.md:30–32` so **both** `observer_mode == true` AND `sandbox_mode == true` block all `CodexStore` discovery and `Lives` writes (only a pre-death normal mortal life writes its `Lives` record *before* entering `POST_DEATH_OBSERVER`).

---

### P1-09: Master Plan vs. `ADR-0017` Phase Sequencing, Broken Paths, Constant-Name Aliases, & `should_demote` Rank Coverage
- **Locations:**
  - `production/plans/living-world-observer-god-mode.md` (`L17`, `L48`, `L79–258`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (`L339`, `L399–405`)
  - `design/gdd/npc-agency-and-arcs.md` (`L189`), `design/registry/entities.yaml` (`L4323`, `L9724–9788`)
  - `src/gameplay/relationships/ties.gd` (`L30–38`)
- **Problem:**
  1. **Broken doc paths:** `Master Plan:17` cites `design/entities.yaml` (actual: `design/registry/entities.yaml`); `Master Plan:48` cites `docs/architecture/adr-0017-observer-god-mode-and-npc-agency.md` (actual: `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md`); `ADR-0017:339, 400` lists 6 upstream GDDs instead of all 7 (omitting `game-concept.md`).
  2. **Phase sequencing mismatch:** `ADR-0017` Migration Plan (`L401–404`) places `MoneyLedger` divine buckets and `possess_npc()` in Phase 1 and `WorldLedgers` in Phase 3, whereas `Master Plan` (`L101–172`) places `WorldLedgers` in Phase 1 (Story 1.2) and `MoneyLedger` + `possess_npc()` in Phase 2 (Stories 2.1–2.2).
  3. **Constant-name drift vs. `entities.yaml`:** `#51` uses `arc_target_max`, `max_npc_travel_seasons`, `demote_idle_seasons`, `max_provenance_per_item`, `tier_cadence`; `entities.yaml:9735–9788` registers them as `npc_emergent_arc_target_max`, `npc_max_travel_seasons`, `npc_demote_idle_seasons`, `artifact_provenance_max_entries`, `npc_agent_tier_cadences` (and `qi_mult_min`/`qi_mult_max` as `divine_qi_mult_bounds`).
  4. **Incomplete senior-rank exemption in Formula E (`should_demote`):** `#51:189` and `entities.yaml:4323` only exempt `sect_rank not in {"truong_lao", "tong_chu"}`, omitting shipped senior ranks from `src/gameplay/relationships/ties.gd:30–38` (`"thai_thuong"`, `"pho_tong"`, `"pho_tong_chu"`, `"retired_head"`, `"khach_khanh"`).
  5. **No repeat-ambition cooldown in `#51` Formula B (`L130`):** Without a short per-cycle/per-goal cooldown (`visited_cycle_ids` or `goal_cooldowns`), a Tier-0 cultivator who finishes exploring a still-open Secret Realm can re-select the identical goal on consecutive seasons.
- **Recommended Fix:** Fix all 3 paths; align `ADR-0017` Migration Plan to `Master Plan`'s cleaner Phase 1 (pure Read-Only Observer + Ledgers) / Phase 2 (God Mode + `MoneyLedger` + Possession) boundary; add a `JSON key ↔ Registry constant` mapping note in `#50`/`#51`; expand `should_demote`'s exempt rank set to `Ties.DAO_LU_CELIBATE_ELDER_RANKS`; add a lightweight per-cycle/goal repeat guard in `#51` Rule 3; and wire `S8.3` profiling telemetry into both `tools/balance/world_sim.gd` AND `tools/perf/world_ticker_profiler.gd`.

---

## P2 — High-ROI Design, Simulation & UX Improvements

These upgrades stay 100% inside the Rosewood Campaign Table aesthetic, `ADR-0006` read-only `GameQuery` boundary, and `SAVE_VERSION = 3` budget while dramatically increasing the joy of watching cast lives, exploring continent history, and playing God Mode:

### P2-01: "Spotlight Follow Camera" & Bottom-Left Watched Strip (Reclaiming Empty `Z3`)
- **Opportunity (`design/ux/observer-and-chronicle.md` `L65`, `L201–208`):** In Observer Mode, `Z3` (bottom-left player portrait) is hidden (`0 px`). Leaving it empty wastes the most natural focal anchor on screen!
- **Proposal:** Add an optional collapsible **Spotlight Strip** in `Z3` showing up to `4` starred "Featured Watched" cultivator medallions (`Portrait + Realm + Status/Travel icon`). Clicking a medallion selects them; toggling a small **`[⌖ Follow]`** brass pin smoothly tracks that cultivator across the map as they travel between sects, Secret Realms, and war fronts (auto-releasing cleanly the moment the player manually pans the map, and snapping cleanly under `reduced_motion`). Watching a favored disciple travel across the continent to avenge their master becomes genuinely cinematic.

### P2-02: "Active Dramas (Hot Arcs)" Discovery Tab in Watchlist / World Legends
- **Opportunity (`design/gdd/npc-agency-and-arcs.md` Rule 5; `observer-and-chronicle.md` Surface 3 & 7):** With `60–80` concurrent emergent arcs across 5,000 cultivators, players have no easy way to *discover* the juiciest ongoing stories without randomly clicking dozens of NPCs.
- **Proposal:** Add a **"Live Dramas"** tab (either in the Watchlist Popover alongside Cultivators/Sects or as a sub-view in `WorldLegendsWindow`) listing active `w_npc_arcs` sortable by family (*Blood Vendetta*, *Forbidden Bond*, *Relic Scramble*, *Sect Schism*, *Prodigy Rivalry*) and stage (`Stage 3/4 — Climax Imminent`), with clickable participants and a one-click **`[★ Watch All Leads]`** button. Turns the continent into a browsable wuxia anthology guide.

### P2-03: "Skip to Next Trigger" (`⏭`) Smart Fast-Forward on Observer Clock
- **Opportunity (`design/ux/observer-and-chronicle.md` Surface 2 `OC3`):** Between major eras or while waiting for a watched prodigy to reach Core Formation, even `4x` can feel slow and `10x` requires hovering over `Space`.
- **Proposal:** Add a single compact **`[⏭ Next Event]`** mode (or `Shift+Space`) beside `10x` that runs at `10x` automatically until **any** enabled Auto-Pause trigger matches (or a safety cap of `40` seasons / `10` years elapses), then halts cleanly on the Coalesced Season Pause Banner. Zero new simulation code — pure `ObserverClockController` convenience!

### P2-04: Pre-Duel Matchup & Win-Odds Preview Inside God-Mode *Force Duel*
- **Opportunity (`design/ux/observer-and-chronicle.md` §5.2 Tab 2 *Force Duel*):** Crafting dream matchups (*e.g.*, pitting a Sect Master against a wandering Demonic prodigy) is one of God Mode's peak moments, yet currently the UI only shows two blind dropdown pickers.
- **Proposal:** Display a compact side-by-side parchment **Matchup Card** inside *Force Duel* powered by read-only `RatingService.peek_person()` / `CombatPower` (`Realm`, `Rating`, `Estimated Win %`, `Existing Tie`, `Wielded Relic`, plus a `[★ Watch Both]` checkbox). Players immediately feel the tension of an underdog upset before pulling the cinnabar trigger.

### P2-05: 1-Click "Snapshot Save" in God-Mode Drawer Header + Iconic Sandbox Story Presets
- **Opportunity (`design/gdd/observer-god-mode.md` OQ #2; `observer-and-chronicle.md` Surface 5):** Rather than building fragile multi-system Undo (`#50` OQ #2 — which conflicts with *A World That Remembers*), give players effortless experimentation safety and creative spark:
  1. Place a compact **`[⚑ Quick-Branch Save]`** button right in the God-Mode Drawer header (`sandbox_branch_<Y><S>`) so players can bookmark the continent before unleashing a continental war or tribulation storm.
  2. Add a small collapsed **`▸ Story Seeds (1-Click Presets)`** `FoldableContainer` in Tab 2/3 that composes existing `GodModeOps` calls into classic xianxia setups (e.g., *"Anoint an Underdog"* [bless a random Tier-2 mortal with a relic + spirit stones + watch], *"Spark Great Sect War"*, *"Awaken Rival Prodigies"*).

### P2-06: Interactive Century Sparkline in `WorldLegendsWindow` & Realm-Grouped `CharacterWindow` Biographies
- **Opportunity (`design/ux/observer-and-chronicle.md` Surfaces 6 & 7):**
  1. In `WorldLegendsWindow` Tab I (*Era Timeline*), add a thin horizontal **Century Density Strip** (`Y0..Y1200..Present`) drawn with plain brass/ink tick-marks showing clusters of wars, Hóa Thần ascensions, and divine interventions; clicking any era span jumps the pagination directly there so 500 years of history feels tangible at a glance.
  2. In `CharacterWindow` `Biography`, insert subtle parchment **Realm Divider Headers** (*"Core Formation Years (Y1228–Y1264)"*) and, for dead legends, a solemn top epitaph summary (*Lifespan · Peak Realm · Cause of Death · Killer Link · Relics Held*) so reading a fallen ancestor reads like an authored *Sử Ký* chronicle.

### P2-07: Early-Campaign (`Y1200–Y1249`) `world_pull` Vitality Before `EvergreenWorldCycles` Starts
- **Opportunity (`design/gdd/npc-agency-and-arcs.md` Rule 3 & Formula B; `src/gameplay/world/evergreen_world_cycles.gd:50–78`):**
  - Shipped `EvergreenWorldCycles` sets `start_year: 1250` for `secret_realm`, `beast_tide`, and `grand_gathering` (and `1295` for `prodigy_wave`). During the first **50 years (`Y1200–Y1249`)** of a fresh Observer start, `EvergreenWorldCycles` emits zero cycles!
- **Proposal:** Explicitly feed **live `MarketAuctions` scheduled venues**, **active `SectPolitics` wars**, **unclaimed lost relics**, and **`ScriptedWorldEvents` regional hubs** into `world_pull(p, g)` from Year `1200` onward so the very first decade of an Observer playthrough is visibly alive with traveling elders, auction bidders, and war deployments.

### P2-08: Place Panel "Incoming Travelers (`N`)" Readout in Observer Mode
- **Opportunity (`design/ux/observer-and-chronicle.md` Surface 5.3 & 7.2):** Watching convergence drama build *before* a clash is half the fun of grand-strategy observation.
- **Proposal:** When opening `PlacePanel` / `ProvinceWindow` in Observer Mode (powered by `GameQuery.active_travelers(s, "all_to_place", place_id)`), display a compact **`Incoming Travelers (N)`** collapsible list showing who is heading to that Secret Realm, Grand Auction, or war front and their ETAs (`"3 cultivators converging — ETA 1–2 seasons"`).

---

## P3 — Minor Polish & Recommendations

1. **P3-01 (`observer-god-mode.md:276`, `npc-agency-and-arcs.md:291`):** Add `en_PSEUDO (+40%)` and `reduced_motion` explicitly into `AC-OG-18` and `AC-NA-16` so the GDD ACs match UX Spec Section 8.3 verbatim.
2. **P3-02 (`observer-god-mode.md:278–282`, `npc-agency-and-arcs.md:293–297`):** Close/update resolved Open Questions before Phase 0 exit (`#50` Q1 resolved by UX Spec §7.1 conditional `[✦ Divine]` pill; `#50` Q3 locked by `#51` 8-family arc contract; `#51` Q2 locked by `ADR-0014`/`ADR-0017` GDScript-first + native escape hatch; `#50` Q2 lock to append-only + Quick-Branch Save per `P2-05`).
3. **P3-03 (`observer-and-chronicle.md:39, 148, 390, 424–428`):** Explicitly mark wireframe emojis (`📜`, `🔍`, `✈`, `⛨`, `⚡`, `📄`, `⚠`, `✿`) as ASCII-wireframe placeholders that **must** render via crisp monochrome/brass UI texture icons (`assets/icons/ui/`) or verified font glyphs — never OS colour-emoji fallback on the Rosewood Campaign Table.
4. **P3-04 (`observer-god-mode.md:57`, `observer-and-chronicle.md:339`, `src/gameplay/relationships/ties.gd:7–38`):** Document exact `Ties` API mapping for `GodModeOps.edit_tie`: `master`/`disciple` maps to `Ties.set_master(gd, db, disciple_id, master_id, season_now)` (`pin.su_do`), `feud`/`enmity` are directional (`holder_id`), and `dao_lu` should note whether God Mode honors or explicitly overrides `Ties.DAO_LU_MIN_AGE` (`18.0`) / `DAO_LU_VOW_BLOCKS`.
5. **P3-05 (`observer-and-chronicle.md:323`, `adr-0017:27`):** Name the exact Godot 4.5+ recursive input-disable property (`Control.focus_behavior_recursive` / `Control.mouse_behavior_recursive`) and include it in the Phase 2 Godot 4.7.1 API probe alongside `FoldableContainer` and Dual-focus styling.
6. **P3-06 (`production/plans/living-world-observer-god-mode.md:305, 309`):** `AC-NA-04` and `AC-NA-08` are typed `Integration` in the traceability table while mapped to `tests/unit/world/...` files; move those integration checks to `tests/integration/world/` (or reclassify `AC-NA-08` unit-level guardrail checks cleanly) to align with `AGENTS.md` Testing Standards.

---

## Recommended Phase 0 Remediation Order (Before Accepting `ADR-0017`)

1. **Resolve P0 Simulation & Persistence Contracts (`P0-01`..`P0-06`):** Patch Formula B/H (`observer-god-mode.md`, `regional-economy-trade.md`, `entities.yaml`), lock the `rating_stride` determinism + `T-2` mirror + `POST_DEATH_OBSERVER` `life_over` rule (`#50`, `ADR-0017`, `ADR-0014`), add pre-settlement fighter snapshots for lethal replays (`#50`, `ADR-0017`), unify the 4-key `save["frontend"]` contract (`ADR-0011`, `ADR-0017`, `save-load.md`, UX Spec), unify top-level `observer_watched`/`prior_observed_host` & `w_npc_arcs` keys + S11 routine-agency pruning safety (`ADR-0011`, `ADR-0017`, `#51`, Master Plan), and document the full `player == null` / `sync_player()` / Continue-escrow settlement contract.
2. **Resolve P0/P1 UX & Spec Gaps (`P0-07`, `P1-01`..`P1-09`):** Add the `1280×720` responsive `Z6`/Drawer/`Z1a` arbitration rule, rebind Watchlist hotkey `W → O` and exempt Observer Clock keys from `_win.visible` blocking, fix Formula D `escape_mitigation` lower clamp (`-0.30`) and Formula C waypoint stepping (`route_step_id`), add `enable_sandbox_mode()` to `ADR-0017` allowlist, sync `living-world-tick.md` `4/2` caps, close the `CodexStore` `observer_mode` loophole, and fix broken file paths & Phase 1–3 sequencing between `ADR-0017` and Master Plan.
3. **Adopt High-ROI `P2` Upgrades (`P2-01`..`P2-08`)** selectively into `observer-and-chronicle.md` and `npc-agency-and-arcs.md`, then re-run `.agents/scripts/registry.sh validate` and formally accept `ADR-0017` before starting Story 1.1.
