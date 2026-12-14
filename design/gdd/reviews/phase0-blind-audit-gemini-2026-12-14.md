# Phase 0 Living World Design Package — Independent Blind Cold-Eyes Audit

> **Auditor:** Independent Cold-Eyes Review Sub-Agent (Gemini 4 Neon — High)
> **Date:** 2026-12-14
> **Method:** First-principles, code-verified blind audit against shipped GDScript (`src/`), live JSON data (`assets/data/`), automated tests (`tests/`), Art Bible (`design/art/art-bible.md`), Godot 4.7.1 reference (`docs/engine-reference/godot/`), and registry validation (`bash .agents/scripts/registry.sh validate`). Zero prior review logs, session-state files, or git history inspected.

---

## Executive Summary

| Track | Scope | Verdict | P0 | P1 | P2 | P3 | Total |
|---|---|---|---:|---:|---:|---:|---:|
| **Track 1** | GDD `#50` — Observer Mode & God Mode (`design/gdd/observer-god-mode.md`) | **FAIL / BLOCKED** | 2 | 1 | 0 | 1 | 4 |
| **Track 2** | GDD `#51` — All-Agent NPC Agency & Emergent Arcs (`design/gdd/npc-agency-and-arcs.md`) | **FAIL / BLOCKED** | 1 | 1 | 1 | 0 | 3 |
| **Track 3** | UX Specs & Art Bible Compliance (`design/ux/observer-and-chronicle.md`, `hud.md`, `person.md`, `character-sheet.md`, `province-panel.md`, `fight-screen.md`, `art-bible.md`) | **CONCERNS / NEEDS REVISION** | 0 | 3 | 2 | 0 | 5 |
| **Track 4** | Architecture & Master Plan (`adr-0017`, `adr-0007`, `adr-0011`, `adr-0014`, `architecture.md`, `production/plans/living-world-observer-god-mode.md`) | **FAIL / BLOCKED** | 1 | 1 | 1 | 0 | 3 |
| **Track 5** | Cross-Doc Consistency, Upstream GDDs & Registry (`living-world-tick.md`, `time-and-turn.md`, `save-load.md`, `regional-economy-trade.md`, `achievements.md`, `codex-karmic-carryover.md`, `game-concept.md`, `entities.yaml`, `systems-index.md`) | **CONCERNS / NEEDS REVISION** | 0 | 1 | 0 | 2 | 3 |
| **Total** | **All 5 Tracks (Primary-Track Attribution; Zero Double-Counting)** | **HOLD** | **4** | **7** | **4** | **3** | **18** |

`P0: 4 | P1: 7 | P2: 4 | P3: 3 (Total: 18)`

**Phase 0 Readiness Verdict:** **HOLD**

### Verified-Sound Foundations (Confirmed Against Live Code & Data)
The package already shows strong architectural engineering on several hard invariants that passed code verification cleanly:
- **Registry Integrity:** `bash .agents/scripts/registry.sh validate` exits `0` (`entities.yaml`: 750, `tr-registry.yaml`: 34, `architecture.yaml`: 52, `production/epics`: 108, 0 errors).
- **Live Data Counts in `#51`:** Verified against `assets/data/world_continent.json` (`1,494` places, `654` on-network, `840` off-network, `670` routes), `assets/data/cast_life_events.json` (`246` `featured_cast`, `154` scenarios, `12` courtships, `16` arrivals, baseline caps `2` / `1`), `assets/data/world_history.json` (`2,014` people, `1,851` living, `1,011` events, `50` active + `11` fallen sects, `34` legendary items), and `assets/data/traits.json` (`151` traits).
- **Core Domain Seams:** `MoneyLedger` equation (`money_ledger.gd:477-489`), `SessionSuccession._mark_prior_player()` + `_record_prior_player()` (`session_succession.gd:670-685`), `_promote_heir_purse()` (`session_succession.gd:1132-1153`), `CastLifeEngine.is_player_courting()` (`cast_life_engine.gd:115-143`, properly guarding `player_id != ""`), `SectPolitics.open_scripted_war()` / `close_scripted_war()` (`sect_politics.gd:1594-1710`), `TalentPlace` `qi_base_floor = 0.1` & `invalidate_place_q()` (`talent_place.gd:6, 71`), `GameQuery.person_detail()` null-player crash surface (`game_query.gd:1982-1985`), `WorldTicker` S8 → `S8_natal_sync` → `S8b_ties` ordering (`world_ticker.gd:1219-1279`), `InputGuards.is_text_input_active()` `SpinBox` coverage (`input_guards.gd:66`), `1280×720` / `1920×1080` horizontal layout pixel arithmetic (`observer-and-chronicle.md:98-107`), and `AC-OG-01..26` / `AC-NA-01..17` traceability parity are verified solid.

---

## Detailed Findings

### P0 — Blockers

#### P0-01 [Track 1 | Also Impacts Tracks 4, 5] — Option A Rating Stride Apply Timing Contradicts Shipped 2-Slot `_roll_ratings()` Pipeline & Drops/Starves `T-2` Market Auction Mirror Duels
- **Locations:**
  - `design/gdd/observer-god-mode.md:264-265, 269, 383` (Formula C, `AC-OG-07`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:180-181, 184`
  - `design/registry/entities.yaml:4262` (`run_ratings_this_season`)
  - `production/plans/living-world-observer-god-mode.md:78, 161`
- **Code Evidence:**
  - `src/gameplay/session/game_session.gd:1538, 1636, 12874-12880`: In shipped mortal play, `_start_ratings()` runs at season `X` end (`L1636`) into `_rating_batch`. At season `X + 1` start (`L1538`), `_roll_ratings()` shifts `_rating_batch` → `_rating_prev` without applying it yet (`L12875-12879`). At season `X + 2` start (`L1538`), `_roll_ratings()` applies `_rating_prev` (`batch(X)`). Shipped mortal lag is therefore **`X + 2`**, **not** `X + 1`.
  - `src/gameplay/economy/market_auctions.gd:404-406` and `src/gameplay/economy/market_auctions_bidding.gd:412-421, 495-522`: `plan_batch_mirrors` queues `"m"` mirror duels for `"announced"` auctions with `fire_season == batch.season + 2`, explicitly relying on `_roll_ratings()` shifting at `T - 1` and applying `apply_batch_mirrors` at the start of `fire_season == T` before `auto_resolve_open_auctions` clears the auction at the end of `T` (`game_session.gd:1471-1475`).
- **Defect:**
  1. The spec states *"a batch planned on scheduled season `X` is applied strictly on the next scheduled tick (`X + observer_rating_stride` in Observer Mode, or `X + 1` in Mortal Play, matching `_roll_ratings` on stride ticks)"*. Running the 2-slot `_roll_ratings()` only on stride ticks delays `batch(X)` by **two strides (`X + 2 * stride = X + 8`)**, not `X + 4` — and misstates mortal lag as `X + 1`.
  2. Worse, when a non-stride intervening tick `T - 2` plans a mirror-only batch (`budget = 0`, `"m"` wave) into `_rating_batch`, skipping `_roll_ratings()` on intervening ticks means (a) a second auction's `T - 2` mirror batch on the next non-stride season **overwrites `_rating_batch` and destroys the first auction's mirrors**, and (b) mirrors for any auction whose `fire_season == T` is not a stride tick **fail to apply before `T` clears**, leaving `eval_cache` empty and diverging auction winners from mortal play.
- **Concrete Fix:** Keep `_roll_ratings()` executing on **every** season tick inside `_pass_world_only_season()` (preserving the exact shipped 2-season lag `X → X + 2`, 100% invariant to UI clock speed `Step/1x/4x/10x`, pauses, and save/load):
  - On stride ticks `(abs_season - observer_rating_anchor) % observer_rating_stride == 0`, `_start_ratings()` plans a full rating batch (panels + pairs + any `T-2` mirrors).
  - On non-stride ticks, `_start_ratings()` plans a mirror-only batch (`budget = 0`, `mirrors` only) if any `"announced"` auction has `fire_season == abs_season + 2`, otherwise sets `_rating_batch = null`.
  - On every season start, `_roll_ratings()` shifts `_rating_batch → _rating_prev` and applies non-null `_rating_prev` (`X + 2` lag for both full batches and `T-2` auction mirrors, with zero overwrites and zero starvation). Update `#50` Formula C, `ADR-0017` §3.3, `time-and-turn.md` Rule 13b, `entities.yaml:4262`, and Master Plan `AC-OG-07`.

---

#### P0-02 [Track 4 | Also Impacts Tracks 1, 5] — `GameSession` Has NO `s.money` Member — Prescribed Possess/Detach Purse Handoff References a Non-Existent Property
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:112-114, 119-121, 125`
  - `design/gdd/observer-god-mode.md:45-46, 140-141, 147-148, 235-236, 379, 390`
  - `design/gdd/regional-economy-trade.md:615`
  - `production/plans/living-world-observer-god-mode.md:118, 235-236`
- **Code Evidence:**
  - Full search of `src/gameplay/session/game_session.gd` confirms **`GameSession` declares NO `var money: MoneyLedger` member**.
  - Every shipped call site instantiates an ephemeral `MoneyLedger.new(db, player)` bound to `WorldDB`'s persistent `"money"` table (`m_books`): `src/gameplay/session/session_succession.gd:1139` (`var ledger := MoneyLedger.new(s.db, new_p)`), `src/gameplay/session/game_session.gd:1472` (`var auc_money := MoneyLedger.new(db, player)`), and `src/gameplay/world/world_ticker.gd:284` (`money = MoneyLedger.new(_db, player)`).
- **Defect:** Specifying `s.money.player = new_p`, `s.money.transfer(...)`, and `s.money.player = null` targets a non-existent `GameSession` member. If an implementer naively adds a cached `s.money` without unifying `WorldTicker` and `GameSession` auction ledgers, separate `MoneyLedger` instances risk stale `player` bindings or mismatched conservation windows.
- **Concrete Fix:** Replace all `s.money` / `s.money.player` directives across `ADR-0017`, `#50`, `regional-economy-trade.md`, and the Master Plan with the shipped ephemeral pattern (`var ledger := MoneyLedger.new(s.db, s.player)` after binding `s.player = new_p` on Possess, and while `s.player` is still bound before `s.player = null` on Detach; likewise inside `GodModeOps`), reading/writing the single persistent `WorldDB` `"money"` table (`m_books`).

---

#### P0-03 [Track 1 | Also Impacts Track 4] — `POSSESSED_SANDBOX` Host Death in `SessionSuccession.end_life()` Misses Three Additional Continue-Mode Escrow Branches + `Codex.record_life()` + `STATUS_SUCCESSION`
- **Locations:**
  - `design/gdd/observer-god-mode.md:41, 299, 378` (`AC-OG-02`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:88, 113, 400, 480`
  - `production/plans/living-world-observer-god-mode.md:25, 131, 140, 237, 389`
- **Code Evidence:**
  - The docs specifically call out bypassing `end_life()`'s Continue-mode `_last_death_estate_held` purse hold at `src/gameplay/session/session_succession.gd:203-206`.
  - Direct inspection of `src/gameplay/session/session_succession.gd:200-405` reveals that `is_continue` (`s.playthrough_mode == KarmicRules.MODE_CONTINUE`) ALSO gates **three more holding branches** plus profile/status mutations:
    1. `L219-231`: `_snapshot_abode_escrow(s, home_d)` creates `w_succession_escrow` instead of ruining the Cave Abode.
    2. `L294-297`: `if not is_continue or killer_id != "": s.db.items_on_death(...)` — when `killer_id == ""` (old age, tribulation, divine lifespan death), **all player items remain un-settled on the dead record**.
    3. `L298-299`: `if not is_continue: _release_dead_player_companions(s, s.player.id)` — **all beasts and insect colonies remain held instead of being released**.
    4. `L339-340`: `if s.codex != null: s.codex.record_life(s, cause)` executes unconditionally (`src/gameplay/meta/codex.gd:79-126` writes `Lives` even when `s.cheated == true`), polluting `user://codex.json`.
    5. `L345-401`: sets `s.playthrough_status = KarmicRules.STATUS_SUCCESSION` and runs Continue karma/stele awards.
- **Defect:** Bypassing only `L203-206` leaves orphaned items, held companions, `w_succession_escrow`, and polluted `CodexStore` `Lives` entries whenever a `POSSESSED_SANDBOX` host dies on a save that originated in Continue mode, directly breaking `AC-OG-02` and `AC-OG-05`.
- **Concrete Fix:** Specify in `#50` Rule 2, `ADR-0017` §1.4, and Story 2.2 that inside `SessionSuccession.end_life()`:
  - Compute `var is_continue: bool = (s.playthrough_mode == KarmicRules.MODE_CONTINUE) and not s.is_sandbox_mode()` so **all four** Continue-mode holding branches (purse, abode escrow, items, companions) settle unconditionally when `is_sandbox_mode() == true`.
  - Guard `s.codex.record_life(s, cause)` (both at `session_succession.gd:339` and defensively inside `Codex.record_life()` at `codex.gd:82`) with `not s.is_sandbox_mode() and not s.is_observer_mode()`.
  - Short-circuit post-settlement sandbox death directly to `OBSERVER_GOD` (`playthrough_status = "observer"`, `life_over = false`, `player = null`, skipping `STATUS_SUCCESSION` and karma/stele logic).

---

#### P0-04 [Track 2 | Also Impacts Tracks 4, 5] — S11 Routine `type: "npc_agency"` Event Pruning Fails Against Shipped `world_ticker_pruning.gd:328-329` (Featured-Cast Blanket Exemption) & `world_ticker.gd:1313` (`news_keep_years = 50`)
- **Locations:**
  - `design/gdd/npc-agency-and-arcs.md:92-103, 460` (`AC-NA-12`)
  - `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:402`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:230-232`
  - `design/gdd/living-world-tick.md:150`
- **Code Evidence:**
  - The docs correctly checked `_has_chronicle_or_biography_event()` (`src/gameplay/world/world_ticker_pruning.gd:89-111`) for dead-person compaction and rely on `prune_old_events()` to prune routine `type: "npc_agency"` events so S8.3 event storage stays within `0.55 MiB` at Y1400 (`800` seasons) and `<= 25.00 MiB` total.
  - However, direct inspection of `src/gameplay/world/world_ticker_pruning.gd:311-337` (`prune_old_events()`) proves:
    1. **`L328-329`:** Any event whose `people` array contains a person with `str(prec.get("cast_key", "")) != ""` OR `bool(prec.get("fixed", false)) == true` is marked **`exempt = true` and NEVER pruned**. Because Tier 0 & Tier 1 consist heavily of the `246` `featured_cast` + `2,014` `world_history` `fixed`/`cast_key` NPCs, **zero** routine `type: "npc_agency"` events involving any named cast member will ever be pruned!
    2. **`src/gameplay/world/world_ticker.gd:1313`:** `prune_old_events()` passes `int(cfg.get("news_keep_years", 50))` (and `assets/data/world_generation.json` omits `news_keep_years`), making the live retention window **`50` years (`200` seasons)** rather than `10` years.
- **Defect:** Over 200-year (`Y1400` CI gate) and 800-year (`Y2000` projection) Observer runs, routine `npc_agency` events involving `cast_key`/`fixed` NPCs accumulate monotonically forever without pruning, invalidating the byte-budget model (`npc-agency-and-arcs.md:95-103`) and jeopardizing the `<= 25 MiB` `SAVE_VERSION = 3` cap (`AC-NA-12`).
- **Concrete Fix:** Add an explicit `type == "npc_agency"` pruning rule in `WorldTickerPruning.prune_old_events()` (and document it in `#51` Rule 7, `ADR-0014`, `ADR-0017`, and Story 3.0): non-news/non-chronicle/non-milestone `type: "npc_agency"` events older than a dedicated data knob `npc_agency_keep_years` (default `10` years = `40` seasons) are pruned **regardless of `cast_key` or `fixed` on participants**, exempting only events referenced by `_collect_tie_cause_events(db)`, active `w_npc_arcs`, or `observer_watched` / `prior_player` / `divine: true` records.

---

### P1 — Must-Fix

#### P1-01 [Track 1 | Also Impacts Track 4] — Non-Existent Method `KarmicRules.karma_for_life(...)` Cited Across `#50`, `ADR-0017`, and Master Plan
- **Locations:**
  - `design/gdd/observer-god-mode.md:51, 381` (`AC-OG-05`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:93`
  - `production/plans/living-world-observer-god-mode.md:25, 62, 239, 242`
- **Code Evidence:** Recursive search across `src/**/*.gd` and `tests/**/*.gd` confirms `karma_for_life` does not exist. Shipped `src/gameplay/meta/karmic_rules.gd` implements **`KarmicRules.karma_earned(...)`** (`L31-60`) and **`KarmicRules.fresh_achievement_karma(...)`** (`L75-173`), while `src/gameplay/session/session_succession.gd:346, 356, 367, 381` also gates `ASCENSION_KARMA_BONUS` and `dao_stele_karma_boons` directly on `not s.cheated`.
- **Concrete Fix:** Replace all `KarmicRules.karma_for_life(...)` references with `KarmicRules.karma_earned(...)` / `fresh_achievement_karma(...)`, and specify passing `s.cheated or s.is_sandbox_mode() or s.is_observer_mode()` at `session_succession.gd:346, 356, 367, 381` (plus `Achievements.check()` at `achievements.gd:90` and `Codex.can_write()` / `Codex.record_life()` at `codex.gd:54, 79`).

---

#### P1-02 [Track 4 | Also Impacts Track 5] — Shipped `GameSession.validate_frontend_block()` & `clear_frontend_life_block()` Omitted From 8-Key `"frontend"` Contract
- **Locations:**
  - `docs/architecture/adr-0007-frontend-block-in-saves.md:125-168` (`L160`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:100, 326`
  - `production/plans/living-world-observer-god-mode.md:142, 413`
- **Code Evidence:** `src/gameplay/session/game_session.gd:718-766` ships `static func validate_frontend_block(block)` and `static func clear_frontend_life_block(block)` (tested in `tests/unit/session/guidance_focus_and_onboarding_test.gd:171-198`), which hardcode only the 4 mortal keys (`outliner_pins`, `focus_baselines`, `once_per_bottleneck`, `once_per_lifespan`) and **silently drop** all other keys. Calling `clear_frontend_life_block()` on Continue-mode succession wipes the 4 new Observer `"frontend"` keys. Meanwhile `ADR-0007:160` asserts *"GameSession never reads, writes, or hashes 'frontend'"* without accounting for these shipped static helpers.
- **Concrete Fix:** Update `ADR-0007`, `ADR-0017`, and Story 1.0 to unify the 8-key schema across `MapSaveCoordinator.parse_frontend_block()` and `GameSession.validate_frontend_block()` / `clear_frontend_life_block()` (preserving all 4 Observer keys across Continue-mode succession, or moving validation cleanly into `MapSaveCoordinator` and delegating from `GameSession`).

---

#### P1-03 [Track 3 | Also Impacts Track 4] — `Esc` Priority Ladder Contradicts Between Master Plan (`4a / 5a`), `hud.md:845-853` (`5..8`), and Existing `hud.md:1194` AC
- **Locations:**
  - `production/plans/living-world-observer-god-mode.md:64, 191`
  - `design/ux/hud.md:845-853, 1194`
  - `design/ux/observer-and-chronicle.md:265-273`
- **Evidence:**
  1. Master Plan (`L64, 191`) specifies `Esc` steps **`4a` pause observer clock** BEFORE **`5a` dismiss pause banner**.
  2. `hud.md:845-853` and `observer-and-chronicle.md:265-273` place Step **5** Close God-Mode Drawer → Step **6** Dismiss Pause Banner / Recap → Step **7** Close Watchlist / Cluster Picker Popover → Step **8** Pause running Observer Clock (inverted order).
  3. Furthermore, `hud.md:847-848` places Step 3 (*Close top locked tooltip*) BEFORE Step 4 (*Cancel armed "Confirm end turn"*), directly contradicting `hud.md`'s existing acceptance criterion at **`hud.md:1194`** (*"an armed 'Confirm end turn' with a pointer-locked tooltip open: the first Esc cancels the confirm, the second closes the tooltip"*).
- **Concrete Fix:** Restore *"Cancel armed Confirm end turn / close active blocking modal or inline confirm"* above *"Close top locked tooltip"* in `hud.md:847-848` and `observer-and-chronicle.md:267-268` (preserving `hud.md:1194`), and update Master Plan `L64, 191` to match the canonical Observer overlay unwind sequence (`God Drawer → Pause Banner / Recap → Watchlist / Cluster Popover → Pause Clock → GameMenu`).

---

#### P1-04 [Track 3 | Also Impacts Tracks 1, 2] — Art Bible §7.17 Bans Raw Unicode Geometric/Dingbat Glyphs in UI Chrome, Conflicting With `observer-and-chronicle.md`, `#50`, and `#51`
- **Locations:**
  - `design/art/art-bible.md:638-648` (§7.17) & `781-790` (§8.7)
  - `design/ux/observer-and-chronicle.md:38-48` (and icon references across §§2-7)
  - `design/gdd/observer-god-mode.md:337`
  - `design/gdd/npc-agency-and-arcs.md:412`
- **Evidence:**
  - `design/art/art-bible.md:638-648` (§7.17) explicitly prohibits *"Raw Unicode geometric/dingbat glyphs (`◆`, `◈`, `✦`, `●`, `◇`, `★`, `▸`) in UI chrome"* and mandates painted `128×128` RGBA textures under `assets/icons/ui/` following §8.7's `badge_*` / `seal_*` / `medal_*` naming conventions.
  - `observer-and-chronicle.md:38-48` (mirrored in `#50:337` and `#51:412`) explicitly allows *"verified `Literata` / `< 50 KB` symbol-fallback glyphs"* for UI chrome (`◈`, `✦`, `★`, `▸`, `❖`, `⛨`, `⏭`, `📜`, `⌖`, `📄`), uses raw emoji (`📜`, `📄`, `🔍`, `⚡`) in wireframes/labels that render as tofu in bundled `Literata` without a painted texture, and introduces filenames (`obs_*.png`, `cat_*.png`, `ui_*.png`, `memorial_tablet.png`, `clock_pause.png`) outside §8.7's prefix conventions.
- **Concrete Fix:** Remove the `Literata`/symbol-font UI-chrome fallback from `observer-and-chronicle.md:38-48`, `#50:337`, and `#51:412`; require painted `128×128` RGBA `assets/icons/ui/` textures for every UI button/pill/badge/chronicle icon (either adopting §8.7 `badge_*`/`seal_*`/`medal_*` names or formally adding `obs_*`/`cat_*` to Art Bible §8.7), restricting plain text fallbacks strictly to headless terminal output and AccessKit `accessibility_name`.

---

#### P1-05 [Track 3] — Incomplete Sync in `design/ux/person.md` (Still Declares `5 Tabs`, Omits `Biography` in Wireframe & 11 Body Sections, Calls Player Sheet `4 Tabs`)
- **Locations:** `design/ux/person.md:14, 43, 103, 117, 164, 169, 181, 203, 215-217, 225, 229, 233, 247, 357, 447` (vs updated header at `L6, 57`).
- **Evidence:** While `person.md:6` and `L57` were updated to `6` mortal tabs / `5` observer tabs including `Biography`, Scope (`L14`), Player Context (`L43`), the ASCII tab-bar wireframe (`L103`: `[Interact*] [Overview] [Combat] [Equipment] [Fate & life]`), `RECENT HISTORY (last 5)` (`L117`, missing the `"Full Biography →"` jump link), and 10+ body sections (`L164-447`) still hardcode `5 tabs` / omit `Biography`, and `L229` still describes the player sheet as `4 tabs` (contradicting `character-sheet.md`'s 5th `Biography` tab).
- **Concrete Fix:** Sync all remaining `5-tab` / `4-tab` references, Scope, Player Context, and ASCII wireframes in `design/ux/person.md` to the 6-tab mortal / 5-tab Observer layout with the `"Full Biography →"` link in `Overview`.

---

#### P1-06 [Track 2 | Also Impacts Track 4] — `WorldDB.person_slots_view()` Returns `{}` Before `ensure_person_slots()`, Threatening Formula A Determinism on Load / Small Worlds / Forced-GDScript Oracle
- **Locations:**
  - `design/gdd/npc-agency-and-arcs.md:27, 200-205` (Formula A)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:218`
  - `src/gameplay/world/world_db.gd:182-206, 281-283, 2074-2089, 3144-3208`
- **Code Evidence:**
  - `world_db.gd:281-283`: `func person_slots_view() -> Dictionary: return _person_slot` does **not** call `ensure_person_slots()`.
  - `world_db.gd:3144-3208`: `WorldDB.from_dict()` resets `_slots_on = false` and `_person_slot = {}`. On small test worlds (`people <= 256`, where `WorldTicker.warm_world_caches()` skips) or under `WORLD_SIM_FORCE_GDSCRIPT=1` (where native S2 SoA is skipped), `person_slots_view()` returns `{}` — causing every cultivator's slot to fall back to `0` and breaking Formula A stagger parity between native and GDScript runs (`AC-NA-01`, `AC-NA-14`).
  - Additionally, while production code compacts dead people in-place and currently never calls `db.remove("people", ...)`, `world_db.gd:2074-2089` leaves holes in `_slot_recs` that collapse densely on save/load (`from_dict()`), which would shift `person_slot` in any test or future code calling `db.remove("people", ...)`.
- **Concrete Fix:** Either **(Recommended)** derive Formula A's immutable integer slot directly from the person's permanent numeric ID (`int(pid.substr(1))`, e.g., `"p412" → 412`, fallback `RngUtils.stable_hash(pid)`), which is 100% invariant across `from_dict()`, `remove()`, compaction, native/GDScript modes, and requires zero `WorldDB` index warmup — OR require `NpcAgencyEngine.tick_season()` to call `db.ensure_person_slots()` before `db.person_slots_view()` and codify an append-only prohibition on `db.remove("people", ...)`.

---

#### P1-07 [Track 5 | Also Impacts Track 2] — Verified Live Data Count Contradictions Across `world_history.json`, `cast_life_events.json`, `#51`, `living-world-tick.md`, and `systems-index.md`
- **Locations:**
  - `design/gdd/npc-agency-and-arcs.md:88` (claims `31` authored headship records)
  - `design/gdd/living-world-tick.md:132` (claims `66` starting stars in `featured_cast`)
  - `design/gdd/systems-index.md:335` (claims `1,993` authored people, `1,832` living, `1,009` events, `2,396` ties, `60` `CastLifeEngine` scenarios)
- **Code/Data Evidence (verified directly via `python -I` against live JSON):**
  - `assets/data/world_history.json`: **`50` of `50`** active sects have a non-empty `leader` (not `31`), **`2,014`** people (**`1,851`** living), **`1,011`** events, **`2,517`** ties, **`11`** fallen sects, **`34`** legendary items.
  - `assets/data/cast_life_events.json`: **`246`** `featured_cast` (not `66`), **`154`** scenarios (not `60`), **`12`** courtship arcs, **`16`** timed arrivals.
- **Concrete Fix:** Update `npc-agency-and-arcs.md:88` (`31` → `50` authored current headships across the 50 active sects), `living-world-tick.md:132` (`66` → `246` `featured_cast`), and `systems-index.md:335` (`2,014` people / `1,851` living / `1,011` events / `2,517` ties / `246` featured cast / `154` scenarios) to match live data.

---

### P2 — Should-Fix / Improvements

#### P2-01 [Track 3] — `observer-and-chronicle.md:281` Tab-Count Mismatch (`5 Tabs` vs `6`) & `character-sheet.md` Partial Sync
- **Locations:**
  - `design/ux/observer-and-chronicle.md:281, 286-287`
  - `design/ux/character-sheet.md:196, 229, 358`
- **Evidence:** `observer-and-chronicle.md:281` titles Surface 3.1 `Watchlist Popover Wireframe (5 Tabs)` while lines `286-287` render **6** tabs (`Cultivators`, `Sects`, `Live Dramas`, `Ones to Watch`, `Memorials`, `Auto-Pause`). In `character-sheet.md`, the NPC Action Bar (`L229`) omits the contextual Observer/Sandbox buttons (`[★ Watch]`, `[✦ Intervene]`, `[⚡ Possess]`) added to the Component Inventory (`L196`), and `L358` still cites the retired `>= 16 px` minimum font-size floor instead of Art Bible §7.11 (`hud.md:826`).
- **Concrete Fix:** Update `observer-and-chronicle.md:281` to `(6 Tabs)` and sync `character-sheet.md:229, 358`.

---

#### P2-02 [Track 3] — Global `_input()` `Space` Intercept Over Non-Modal `Z6` & God-Mode Drawer Conflicts With Standard Keyboard Toggle Activation
- **Locations:** `design/ux/observer-and-chronicle.md:252-257`; `design/ux/hud.md:836`.
- **Evidence:** Intercepting `Space` in `_input()` prevents accidental activation of cinnabar God-Mode commit buttons (a valuable safety guard), and `src/ui/input/input_guards.gd:66` already guards `LineEdit`/`TextEdit`/`SpinBox`. However, unconditionally consuming `Space` whenever any non-modal `Z6` panel or God-Mode Drawer is open also prevents keyboard-only and screen-reader users from toggling `CheckBox`, `CheckButton`, or `FoldableContainer` headers with `Space` (standard desktop/WCAG keyboard expectation).
- **Concrete Fix:** Either allow `Space` on non-destructive toggle controls (`CheckBox`, `CheckButton`, `FoldableContainer`) while continuing to intercept `Space` on `Button`/map/Z1, OR explicitly require and verify in the Story 2.3 Godot 4.7.1 API probe that `Enter` cleanly toggles every `CheckBox`/`CheckButton`/`FoldableContainer` in Observer Mode and document that in Accessibility.

---

#### P2-03 [Track 4 | Also Impacts Tracks 1, 2] — Between-Tick `MoneyLedger` Initialization on Marketless/Pre-Tick Worlds & Dead Tier-2 Tie Compaction Check
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:118-125, 153-159`
  - `src/gameplay/world/world_ticker.gd:283-285`
  - `src/gameplay/world/world_ticker_pruning.gd:182`
- **Code Evidence:**
  - `world_ticker.gd:283-285` only initializes `MoneyLedger` (`m_books` with `M_start`) when `db.count(WorldEconomy.TABLE) > 0` and on the first `open_season()`. When `GodModeOps`, `possess_npc`, or `detach_to_observer` run before the first tick (e.g., Year 1200 Spring immediately after `new_game`) or in minimal unit-test fixtures without markets, `season_check()` will see an uninitialized `M_start == 0.0` unless the intervention window checks/initializes `m_books` first.
  - `world_ticker_pruning.gd:182` exempts any dead person with `not db.ties_of_any(pid).is_empty()` from compaction. While `TieTick._inherit()` (`tie_tick.gd:530-560`) cleans up ties on S8b, between-tick `GodModeOps` deaths must still enqueue `TieTick` death settlement so dead Tier-2 strangers who ran `Form Local Rivalry/Bond` do not remain uncompacted.
- **Concrete Fix:** Specify in `ADR-0017` §2.4 that between-tick intervention windows guard `if db.count(WorldEconomy.TABLE) > 0` (ensuring `m_books` is opened if absent before computing `M_before`) and that between-tick `GodModeOps` deaths always invoke `WorldTicker.npc_death()` (which enqueues S8b tie cleanup).

---

#### P2-04 [Track 2 | Also Impacts Tracks 1, 4] — Setting `observer_watched` Must Avoid `WorldDB.get_record("people", pid)` S2 Write-Barrier Side Effects
- **Locations:**
  - `design/gdd/npc-agency-and-arcs.md:27, 462`
  - `design/gdd/observer-god-mode.md:58, 383`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:182, 218`
- **Code Evidence:** `src/gameplay/world/world_db.gd` flushes deferred `_s2_age` writeback and triggers S2 write barriers when callers use `db.get_record("people", pid)` or `db.put("people", rec)`, whereas `db.peek_record("people", pid)` is zero-flush.
- **Concrete Fix:** Add an explicit implementation rule in `ADR-0017` §4 / `#50` Rule 5 that toggling `observer_watched` on a living NPC updates the flag in-place on `db.peek_record("people", pid)` (never calling `db.get_record("people", pid)` or `db.mark_s2_dirty()` / `db.mark_hook_dirty()`), guaranteeing zero 1-ULP age-flush drift in `WorldTicker.sim_projection_hash(db)`.

---

### P3 — Minor Polish / Nits

#### P3-01 [Track 1] — Stale Line Citation in `observer-god-mode.md:409`
- **Location:** `design/gdd/observer-god-mode.md:409` cites `ADR-0017:366` for `seed_arc_for`; the actual line in `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` is **`L375`**.

#### P3-02 [Track 5] — `save-load.md:291` Load Pipeline Diagram Omits the 4 New Observer `"frontend"` Keys
- **Location:** `design/gdd/save-load.md:291` lists only the 4 mortal `"frontend"` keys (`OutlinerPins + focus_baselines + once_per_bottleneck + once_per_lifespan`), whereas `L312` and `L404` document all 8 keys including `observer_last_run_speed`, `observer_auto_pause`, `observer_drawer_open`, and `map_traveler_filter`.

#### P3-03 [Track 5] — Unshipped Shorthand `s.ruleset == "fated"` in `achievements.md:308`
- **Location:** `design/gdd/achievements.md:308` includes a parenthetical shorthand `s.ruleset == "fated"` alongside shipped `s.player.birth_mode == "thien_dinh"`. Clarify it is prose notation only so implementers do not expect a `ruleset` field on `GameSession`.

---

## Phase 0 Readiness Verdict

**HOLD** — Resolve the **4 `P0` blockers** (`P0-01` Option A rating stride / `T-2` mirror pipeline, `P0-02` non-existent `s.money` member, `P0-03` incomplete Continue-mode `end_life()` bypass & `Codex.record_life()` leak, `P0-04` S11 `cast_key`/`fixed` blanket exemption & `news_keep_years = 50` defeating `npc_agency` pruning) and the **7 `P1` must-fixes** (`P1-01..P1-07`) across `#50`, `#51`, `ADR-0017`, `ADR-0007`, `ADR-0014`, Master Plan, and the UX/upstream docs before accepting `ADR-0017` and starting Phase 1 implementation.
