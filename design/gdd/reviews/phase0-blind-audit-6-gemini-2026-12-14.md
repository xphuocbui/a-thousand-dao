# Phase 0 Independent Cold-Eyes Live-Code Audit — Systems #50 & #51

> **Audit Date:** 2026-12-14
> **Target Package:** Ten Thousand Daos — System `#50` (Observer Mode & God Mode) + System `#51` (All-Agent Tiered NPC Agency & Emergent Arcs), `ADR-0017` (`Proposed`), `ADR-0007` / `ADR-0011` / `ADR-0014` (`2026-12-14` amendments), `architecture.md`, `design/ux/observer-and-chronicle.md` + 8 synced UX specs, 8 substantively amended upstream GDDs, `production/plans/living-world-observer-god-mode.md`, `design/registry/entities.yaml`, and `design/gdd/systems-index.md`
> **Verification Basis:** Live shipped codebase (`src/`, `assets/data/`, `tests/`), Art Bible (`design/art/art-bible.md`), and pinned Godot 4.7 engine reference (`docs/engine-reference/godot/VERSION.md`, `docs/engine-reference/godot/modules/ui.md`)
> **Isolation:** Strictly blind to prior review logs, session state, and git history.

---

## 1. Executive Verdict & Summary

**Executive Verdict:** **`CONDITIONAL`**

The Phase 0 package is unusually mature and well-integrated against the live codebase: `SAVE_VERSION = 3` backward compatibility, the Option A 2-slot `X → X + 2` rating pipeline with `T-2` auction mirror parity, ephemeral `MoneyLedger.new(s.db, s.player)` booking (including verified `PLAYER` support in `mint()`/`burn()`), `WorldDB` 20/21-table persistence, profile-level Codex/Achievement/Karma isolation, `ADR-0014` S1–S11 tick budgets, and Godot 4.7 API usage (`FoldableContainer`, `AccessibilityServer`, `PackedInt32Array`, `BaseButton.disabled`) all hold up cleanly against live code with **zero P0 blockers**.

However, live-code verification surfaced **7 P1 findings** (real cross-ADR contradictions, spec-to-code API mismatches, missing lifecycle conversions, a proven `1280×720` Z1 horizontal overflow, `settled_density_cap = 1.8` clipping on 451 settlements, and an unimplementable `GameMenu` `Sandbox` sidecar badge AC) that **must be resolved in the Phase 0 documents before accepting `ADR-0017` and opening Phase 1 implementation**.

| Severity | Count | Gate 0.5 Disposition |
|---|---:|---|
| **P0** (Critical / Blocker) | **0** | Clean — no runtime-crash, save-corruption, unresolvable engine-API, or architectural determinism blocker. |
| **P1** (Major / Must Fix Before Implementation) | **7** | **Must fix before `ADR-0017` acceptance** (`P1-1`–`P1-7`). |
| **P2** (Moderate / High-ROI Polish) | **4** | Recommended pre-Phase 1 or Story 1.0/2.0 clarifications (`P2-1`–`P2-4`). |
| **P3** (Minor / Recommendation) | **2** | Low-cost editorial/precision cleanups (`P3-1`–`P3-2`). |
| **Total** | **13** | **`CONDITIONAL` — ready for `ADR-0017` acceptance once `P1-1`–`P1-7` are patched.** |

---

## 2. Detailed Findings

### P0 — Critical / Blocker

*(None.)*

---

### P1 — Major / Must Fix Before Implementation

#### P1-1 — Direct Cross-ADR Contradiction on `observer_rating_anchor` Re-Basing Across Possess → Detach / Death
- **Locations:**
  - `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:396` (`Accepted`, amended `2026-12-14`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:213, 483, 564, 612, 631`
  - `design/gdd/observer-god-mode.md:71, 283, 289, 411`
  - `production/plans/living-world-observer-god-mode.md:80, 190, 279, 429, 492`
- **Live / Document Evidence:**
  - `ADR-0011:396` explicitly states:
    > `observer_rating_anchor` is **"initialized to `abs_season` strictly on a mode transition into an observer state, persisted across save/load, NEVER reset on load or resume, and re-based only on a subsequent mode transition back into an observer state."**
  - Conversely, `ADR-0017:213, 483`, `observer-god-mode.md:289`, and `living-world-observer-god-mode.md:80` explicitly mandate the opposite: `observer_rating_anchor` is **set ONCE on initial Observer entry (or initialized to `season_index()` if absent) and preserved unchanged across load/resume AND subsequent `Possess → Detach` / `Possess → Death` transitions (never re-based)**.
- **Concrete Impact:** `ADR-0011` is already `Accepted` and governs persistence semantics. Two implementers reading `ADR-0011` vs `ADR-0017` will ship mutually incompatible stride schedules after `Possess → Detach` or `finalize_sandbox_death()`, directly breaking `AC-OG-07` and cross-session determinism.
- **Exact Recommended Fix:** Amend `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:396` to match `ADR-0017`, `#50`, and the Master Plan verbatim: `observer_rating_anchor` is initialized once to `season_index()` (`abs_season`) on initial entry into an observer state (or when absent), persisted in `w_observer_state.rating_cursor`, and **never reset or re-based on load, resume, or subsequent `Possess → Detach` / `Possess → Death` transitions**. Also align `design/gdd/power-rankings.md:531` and `design/registry/entities.yaml:4265` wording so "initialized on entry" unambiguously specifies "initial entry only, never re-based".

---

#### P1-2 — `MarketAuctions.cancel_consignment()` Rejects `"open"` Auctions, Breaking Pre-Detach Cleanup Step 1(c) & Threatening `MoneyLedger` Conservation
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:124, 143`
  - `design/gdd/observer-god-mode.md:52, 163, 325, 407, 418`
  - Live code: `src/gameplay/economy/market_auctions_clearing.gd:465-505` (`cancel_consignment`), `market_auctions_clearing.gd:1157-1193` (`on_person_death`), `src/gameplay/economy/market_auctions_pool.gd:1492` (`refund_person_deposit`)
- **Live-Code Evidence:**
  - `ADR-0017:124` and `observer-god-mode.md:163` specify Step 1(c) of Pre-Detach Cleanup as:
    > Cancels/refunds every `"announced"`/`"open"` auction lot with `consignor_id == prev_id` and `reserved_listing_fee > 0` via `MarketAuctions.cancel_consignment(s.db, s.player, auc_id, item_id)` *(or a shared pre-detach refund helper)*.
  - Live `src/gameplay/economy/market_auctions_clearing.gd:471-472` strictly refuses `"open"` auctions:
    ```gdscript
    if str(auc.get("status", "")) != "announced":
        return _fail("auction_already_open", "Cannot cancel once the Auction has opened.")
    ```
  - Meanwhile, live `MarketAuctionsClearing.on_person_death()` (`market_auctions_clearing.gd:1157-1193`) **already** implements the exact pattern needed for both `"announced"` and `"open"` pending lots (iterating `_Pool.active_auctions(db)`, refunding `reserved_listing_fee` onto live `player` + DB, clearing consigned flags, returning items via `db.set_owner(item, person_id)`, setting `lot["status"] = "cancelled"`, and sweeping all `"claim:*:<person_id>"` Claim Box items).
- **Concrete Impact:** Calling `cancel_consignment()` on an `"open"` auction returns `{"ok": false, "reason": "auction_already_open"}`, leaving the pending lot with `reserved_listing_fee > 0` active when the player detaches. On the next world-only season's pre-advance auto-resolve, if that lot goes unsold or cancels, `_Pool.refund_person_deposit()` (`market_auctions_pool.gd:1492`) credits `+reserved_listing_fee` directly onto the now-NPC record off-ledger, **breaking `MoneyLedger` conservation (`|gap| >= 1e-5`)** — the exact leak Step 1(c) was designed to eliminate.
- **Exact Recommended Fix:** Update `ADR-0017:124, 143`, `observer-god-mode.md:52, 163, 325, 407, 418`, and Master Plan Story 1.1b to explicitly state that `MarketAuctions.cancel_consignment()` only supports `"announced"` auctions (`market_auctions_clearing.gd:471`), and mandate extracting/reusing a dedicated `MarketAuctions.cleanup_for_detach(db, player)` helper (sharing the `"announced"` + `"open"` pending-lot cancel/refund + Claim Box sweep implementation with `MarketAuctionsClearing.on_person_death()` at `market_auctions_clearing.gd:1157-1193`), executed strictly after `reconcile_player_refunds()` and `auction_leave()` (if inside an open hall) and strictly before `SessionSuccession._mark_prior_player()` + `"detach"` `MoneyLedger.transfer()`.

---

#### P1-3 — `sync_player()` 33-Key `NPC_METADATA_ALLOWLIST` Overlaps 6 Live `Character.to_dict()` Keys and Omits 20+ Live Non-Beast `people` Keys
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:111-113, 608`
  - `design/gdd/observer-god-mode.md:151`
  - `production/plans/living-world-observer-god-mode.md:124`
  - Live code: `src/gameplay/character/character.gd` (`to_dict()`), `src/gameplay/session/game_session.gd:663-688` (`sync_player()`), `src/gameplay/world/evergreen_world_cycles.gd:1958-1961, 2436`, `src/gameplay/world/world_builder.gd:402, 448, 450, 461, 476, 1787`, `src/gameplay/sects/sect_members.gd:342, 413, 470-477`, `src/gameplay/interaction/interaction_service.gd`
- **Live-Code Evidence:**
  - `ADR-0017:111-113` defines a fixed 33-key `NPC_METADATA_ALLOWLIST` for `sync_player()` to copy forward from `old` onto `rec = player.to_dict()`, claiming *"every key written onto `people` by worldgen/world systems is covered by `Character.to_dict()` or `NPC_METADATA_ALLOWLIST`"* and gating Story 1.0 on a GdUnit reflection test asserting complete coverage.
  - Direct inspection of live `Character.to_dict()` (`104` keys) and live `src/gameplay/` writers proves two simultaneous errors:
    1. **6 keys in the 33-key allowlist ALREADY exist in `Character.to_dict()`:**
       `alive`, `archetype`, `aged_old`, `traits`, `natal_base_seasons`, `natal_anchor_season`.
       Copying `old[k]` onto `rec[k]` *after* `player.to_dict()` for these 6 keys will **silently overwrite live player state** (e.g., reverting `alive`, `traits`, `aged_old`, or zeroed `natal_base_seasons`/`natal_anchor_season` back to stale pre-sync `old` values!).
    2. **20+ real live non-beast `people` record keys are in NEITHER `Character.to_dict()` NOR the 33-key allowlist**, including **4 keys that shipped `game_session.gd:667-677` ALREADY preserves today**:
       - Already preserved in `game_session.gd:664-681`: `thien_xu_heat`, `thien_xu_heat_last_decay_year`, `death_year`, `clan_id`, `former_sect_id`, `created_by`.
       - Written by `evergreen_world_cycles.gd:1959-1961, 2436`: `tournament_champion_title`, `tournament_champion_title_key`, `tournament_champion_title_params`, `evergreen_prodigy`.
       - Written by `sect_members.gd:342, 413, 470-477`: `contribution`, `enforcement_warning`, `enforcement_warning_season`, `expelled_from_sect`, `expulsion_reason`, `expulsion_season`, `atonement_unlock_season`.
       - Written by `world_builder.gd:448-476` / `world_generator.gd:259`: `birthplace`, `born_year`, `fates`, `build_source`, `history_realm`.
       - Written by `interaction_service.gd`: `seen_scenes`, `shared_history_events`, `shared_news_events`, `shared_regional_rumours`, `talk_scene_season`, `favour`, `favour_called_season`, `last_talk_season`, `interact_meta`, `attitude`.
- **Concrete Impact:** (a) Copying the 6 overlapping keys after `player.to_dict()` corrupts live `Character` mutations on every `sync_player()` call; (b) dropping `thien_xu_heat`, `clan_id`, `tournament_champion_title*`, `expelled_from_sect`, `evergreen_prodigy`, and interaction history silently wipes live NPC/player state on Possession and guarantees Story 1.0's reflection test fails on first run.
- **Exact Recommended Fix:**
  1. Remove the 6 `Character.to_dict()`-owned keys (`alive`, `archetype`, `aged_old`, `traits`, `natal_base_seasons`, `natal_anchor_season`) from `NPC_METADATA_ALLOWLIST` and enforce `if not rec.has(k) and old.has(k): rec[k] = old[k]` (strictly non-clobbering: `Character.to_dict()` always wins for every owned field, plus add a disjointness assertion in the reflection test: `to_dict_keys ∩ NPC_METADATA_ALLOWLIST == ∅`).
  2. Expand `NPC_METADATA_ALLOWLIST` to include all live non-beast NPC/worldgen/sect/interaction/tournament metadata keys above (plus the explicit `#50`/`#51` optional flags `prior_player`, `observer_watched`, `divine_touched`, `has_ledger_or_biography_milestone`, and `agent` when non-empty) while preserving `game_session.gd:664-687`'s explicit player-wins logic for `created_by`, `power`, `clan_id`, `former_sect_id`, `marital_status`, `late_spouse`, `late_dao_lu`.

---

#### P1-4 — Possession & Detach Omit Natal Treasure Anchor ↔ Counter Conversion (`natal_base_seasons`/`natal_anchor_season` ↔ `natal_seasons`)
- **Locations:**
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:108-127`
  - `design/gdd/observer-god-mode.md:147-172`
  - `production/plans/living-world-observer-god-mode.md:124, 244, 255`
  - Live code: `src/gameplay/session/session_succession.gd:759-785` (`succeed_heir`), `src/gameplay/build/build_generator.gd:3147-3189` (`natal_seasons_eff`, `natal_mult`)
- **Live-Code Evidence:**
  - Live `BuildGenerator.natal_seasons_eff(rec_or_c, now_season)` (`build_generator.gd:3177-3181`) branches strictly on `is_player`:
    ```gdscript
    if is_player_v:
        return ticked
    if anchor >= 0:
        return base_s + maxi(0, now_season - anchor) * (2 if has_cap3 else 1)
    return ticked if (ticked > 0 and base_s == 0) else 0
    ```
  - Because living Core Formation+ NPCs track Natal Treasure nourishment lazily via `natal_base_seasons` + `natal_anchor_season` (leaving `natal_seasons == 0`), shipped `SessionSuccession.succeed_heir()` (`session_succession.gd:759-785`) explicitly converts the heir's anchor into `new_p.natal_seasons = base_s if new_p.natal_paused else BuildGenerator.natal_seasons_eff(heir_rec, s.season_index())`, validates `natal_item_id`, and zeros `natal_base_seasons = 0` / `natal_anchor_season = -1`.
  - Neither `hydrate_player_from_record()` (`ADR-0017:108-115`, `#50:147-155`) nor `detach_to_observer()` (`ADR-0017:122-127`, `#50:161-172`) includes this bidirectional conversion.
- **Concrete Impact:**
  - **On Possess:** Possessing any Core Formation, Nascent Soul, or Spirit Transformation NPC with an active Natal Treasure immediately drops `natal_seasons_eff()` from decades/centuries of accumulated nourishment to **`0`** (`natal_mult` collapses to `1.0×` and `RatingService.build_sig()` invalidates/drops rating).
  - **On Detach:** Detaching a possessed player back to NPC leaves `natal_base_seasons = 0, natal_anchor_season = -1` (since `Character.to_dict()` emits those zeros), causing `natal_seasons_eff()` to fall through to line `3181` and **permanently freeze** the detached NPC's Natal Treasure nourishment at `ticked` (never accruing seasons again under NPC lazy tracking).
- **Exact Recommended Fix:**
  1. Inside `SessionSuccession.hydrate_player_from_record(s, pid)` (reused by both `succeed_heir()` and `possess_npc()`), perform the exact `session_succession.gd:759-785` Natal Treasure conversion (`new_p.natal_seasons = base_s if new_p.natal_paused else BuildGenerator.natal_seasons_eff(rec, s.season_index())`, validate ownership/equipped `natal_item_id`, zero `natal_base_seasons = 0` and `natal_anchor_season = -1`, `natal_attuned_this_season = false`).
  2. On Detach (immediately after `sync_player()` and flipping `is_player = false`), if `rec.get("natal_item_id", "") != ""`: re-anchor `rec["natal_base_seasons"] = maxi(0, player.natal_seasons)`, `rec["natal_anchor_season"] = -1 if player.natal_paused else s.season_index()`, and `rec["natal_seasons"] = 0` so the returned NPC seamlessly resumes lazy seasonal nourishment with zero loss and bit-consistent `natal_sig_bucket`. Add a round-trip `Possess → Detach` Natal Treasure preservation assertion to `AC-OG-15` / Story 2.2.

---

#### P1-5 — `POSSESSED_SANDBOX` Z1 Top-Bar Horizontal Overflow at `1280×720` (`bar` Usable Width `1,228 px` vs Live `~1,264–1,284 px`)
- **Locations:**
  - `design/ux/observer-and-chronicle.md:228-237`
  - `design/ux/hud.md:767`
  - Live code & data: `assets/data/ui_hud.json:6-12`, `src/ui/greybox/map_screen.gd:1402-1495, 2704-2726, 8508-8518`
- **Live-Code Evidence:**
  - Both `observer-and-chronicle.md:228-237` and `hud.md:767` assert `POSSESSED_SANDBOX` fits at `1280×720` in **`1,194 px` of `1,248 px` (`54 px` free)** by computing:
    `boxes: 4 × 112 + 252 + 112 = 812`, `dividers: 5 × 8 = 40`, `cartouche: 170`, `wiki+menu: 72`, `gaps: 48` = `1,142 px` + `44 px` (`✦` Sandbox button) + `8 px` gap = `1,194 px`.
  - Live shipped code and data contradict **four** of those widths:
    1. `_z1` spans `16..-16` (`1,248 px`), and its inner `bar` HBoxContainer has `offset_left = 12, offset_right = -8` (`map_screen.gd:1417-1418`), giving **`1,228 px` usable width** (not `1,248 px`).
    2. `_box_cult` compact width is **`304 px`** (`assets/data/ui_hud.json:10` & `map_screen.gd:2716`), **not `252 px`** (`+52 px`).
    3. `_box_life` compact width is **`maxf(w, 124.0) = 124 px`** (`map_screen.gd:2712`), **not `112 px`** (`+12 px`).
    4. `wiki` and `menu` icon buttons are **`Vector2(40, 40)` each = `80 px`** (`map_screen.gd:8513`), **not `72 px`** (`+8 px`), while `boxes_icon_below = 0` (`ui_hud.json:11`, never shrinking `_box_power`/`_box_renown`).
    5. `_z1_boxes` (`separation = 3` across 11 children: 6 boxes + 5 dividers) alone is `112 + 124 + 304 + 112 + 112 + 112 + (10 × 3) + (5 × ~4..8)` = **`~926–946 px`**. Adding `_cartouche` (`170 px`) + `cgap` (`6 px`) + `wiki + menu` (`80 px`) + `bar` separations (`5 × 6 = 30 px`) already consumes **`~1,212–1,232 px`** in `MORTAL_PLAY`!
- **Concrete Impact:** Inserting the `44 px` `✦` Sandbox Menu button + `8 px` gap (`+52 px`) in `POSSESSED_SANDBOX` pushes Z1 to **`~1,264–1,284 px` inside a `1,228 px` bar** — causing guaranteed horizontal overflow/clipping of `[≡]` / Date Cartouche at `1280×720` and failing `hud.md` / `AC-OG-20` screenshot gates in both EN and VI.
- **Exact Recommended Fix:** Reconcile `observer-and-chronicle.md:228-237` and `hud.md:767` against the live `1,228 px` `bar` width and live box sizes (`_box_life = 124`, `_box_cult = 304`, `wiki+menu = 80`), and specify an explicit `POSSESSED_SANDBOX` compact drop rule at `< 1600×900` — e.g.:
  - **Option A (cleanest, already supported by shipped `map_screen.gd:2721-2725`):** In `POSSESSED_SANDBOX` at `< 1600×900` (or whenever `vw < 1360`), fold `_box_power` and `_box_renown` to icon-only `48 px` (`resource_box_icon_width`, recovering `2 × 64 = 128 px`!) — bringing `POSSESSED_SANDBOX` Z1 down to **`~1,136–1,156 px <= 1,228 px`** (`~72–92 px` true free margin in both EN and VI); OR
  - **Option B:** Anchor the `44 px` `✦` Sandbox button cleanly in Z2 top-slot (outside Z1) at `< 1600×900` while keeping Z1 pixel-identical to `MORTAL_PLAY`.

---

#### P1-6 — `divine_bless_qi` Silently Clipped by `LandQi.stacked_density()` `settled_density_cap = 1.8` on All 451 Settlements, Plus `MapChange.scar()` Density Mutation & Omitted Callers
- **Locations:**
  - `design/gdd/observer-god-mode.md:143, 300-321, 415` (`AC-OG-13`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:171, 616`
  - `production/plans/living-world-observer-god-mode.md:243`
  - Live code & data: `src/gameplay/world/land_qi.gd:216-238`, `assets/data/map_works.json:199` (`settled_density_cap = 1.8`, `settled_cap_kinds = ["village", "town", "sect_hall", "market", "city"]`), `src/gameplay/world/world_builder.gd:219-221`, `src/gameplay/world/map_change.gd:243-244`, `src/gameplay/world/scripted_world_events.gd:1414`, `src/debug_terminal/terminal_app.gd:1227`, `src/debug_terminal/terminal_views.gd:1258, 1336, 1346, 1394, 1522`
- **Live-Code Evidence:**
  1. **Silent `settled_density_cap = 1.8` clipping on 451 / 1,494 places (`30.2%`):** Live `WorldBuilder` sets `rec.qi["settled"] = true` for every `village` (347), `town` (51), `city` (30), `sect_hall` (13), and `market` (10) (`451` places total). Inside `LandQi.stacked_density()` (`land_qi.gd:216-238`), whenever `qi.get("settled", false)` is true, `total = minf(cap, raw)` where `cap = 1.8 + cap_lift`. If a God-Mode player blesses any city, market, town, or village to `3.0×` or `5.0×`, `LandQi.effective_base_density(place)` returns e.g. `1.0 × 5.0 = 5.0`, and `stacked_density()` **immediately clips `total` back down to `1.8`** (yielding `+0.00` gain on any city already at `1.8` via Layer-2 works!). Neither `#50`, `ADR-0017`, nor `observer-and-chronicle.md` specifies how `qi_mult_divine` interacts with `settled_density_cap`.
  2. **`places[].density` is NOT immutable in live code:** `#50:317` asserts `places[].density` (`place_base_density`) is `"Immutable authored base Qi density"`. In live code, `MapChange.scar()` (`src/gameplay/world/map_change.gd:243-244`) mutates `p["density"] = clampf(float(p.density) + eff_d, 0.3, 2.4)` directly in place.
  3. **Omitted raw `density` callers:** The explicit caller-migration lists in `#50:315`, `ADR-0017:171`, and Master Plan L243 omit live callers `src/gameplay/world/scripted_world_events.gd:1414` (`float(p.get("density", 0.0))`) and `src/debug_terminal/terminal_app.gd:1227` (`float(to.density)`), plus 5 additional lines in `terminal_views.gd` (`1258, 1336, 1346, 1394, 1522`).
- **Concrete Impact:** Players blessing any of the 451 major settlements (cities, markets, towns, villages, sect halls) in God Mode will see their `5.0×` Divine Qi Blessing silently neutered to `1.8` (or `+0.00`), directly violating player expectation and `AC-OG-13` if tested on a settled place.
- **Exact Recommended Fix:**
  1. Explicitly define the `settled_density_cap` interaction in `#50` Formula D, `ADR-0017` Decision 2, and `observer-and-chronicle.md` Surface 4: either scale/raise `cap` inside `LandQi.stacked_density()` when `place.get("qi_mult_divine", 1.0) > 1.0` (e.g., `cap = maxf(cap, effective_base_density(place))` or `cap *= qi_mult_divine` so divine blessings genuinely empower blessed cities while `[Reset to 1.0×]` restores the exact `1.8` cap), **or** intentionally preserve `settled_density_cap` and show the capped effective total in the God-Mode preview + tooltip. (Raising `cap = maxf(cap, d4_eff)` when `qi_mult_divine > 1.0` is cleanest and guarantees `5.0×` works visibly on every place while preserving mortal balance 100%.)
  2. Clarify in `#50:317` that `places[].density` is the place's natural base density (modified only by rare `MapChange.scar()` scars, which compose multiplicatively with `qi_mult_divine` via `effective_base_density(place)`), and add `scripted_world_events.gd:1414` and `terminal_app.gd:1227` (plus all `terminal_views.gd` reads) to the Story 2.0 migration list.

---

#### P1-7 — W8 `meta/<slot>.json` Sidecar Schema Omits `sandbox_mode`, Making `GameMenu` `Sandbox` Badges Unimplementable Without Main-Thread Save Parsing (Plus 13 vs 14 Field Drift)
- **Locations:**
  - `design/ux/game-menu.md:149-150, 223, 295`
  - `design/gdd/save-load.md:184`
  - `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:398-401`
  - `production/plans/living-world-observer-god-mode.md:120`
  - Live code: `src/ui/greybox/map_save_coordinator.gd:80-150, 318-366`
- **Live / Document Evidence:**
  - `design/ux/game-menu.md:149-150, 295` requires Save/Load rows populated from the W8 `meta/<slot>.json` sidecar (`_save_rows()`) to render painted `Observer`, `Sandbox`, and `Divine Checkpoint` badges alongside the single Playthrough Mode badge (`One Life` / `Continue`).
  - However, `playthrough_status` alone **cannot distinguish sandbox saves**:
    - `playthrough_status == "observer"` covers **both** `OBSERVER_READONLY` (`sandbox_mode == false`) and `OBSERVER_GOD` (`sandbox_mode == true`).
    - `playthrough_status == "active"` covers **both** `MORTAL_PLAY` (`sandbox_mode == false`) and `POSSESSED_SANDBOX` (`sandbox_mode == true`).
  - Neither `game-menu.md:223` (`14` fields: `name, date, realm, time, unix, playthrough_mode, playthrough_status, version, map_version, provinces_version, world_data_version, save_mtime, save_size, seed`) nor `save-load.md:184` (`13` fields — also missing `seed`!) nor `ADR-0011:398-401` nor Story 1.0 L120 adds `sandbox_mode: bool` (or `session_mode`) to `meta/<slot>.json` or `MapSaveCoordinator._save_rows()`'s typed allowlist!
- **Concrete Impact:** Under `ADR-0006` (zero multi-MB save parsing on the main thread during Save/Load menu open), `GameMenu` has **no way** to determine whether an `"active"` or `"observer"` slot has `sandbox_mode == true`, making the `Sandbox` badge requirement in `game-menu.md:149-150, 295` and `observer-god-mode.md` Rule 3 unimplementable as written.
- **Exact Recommended Fix:** Add optional boolean `sandbox_mode` (`bool`, default `false` when absent on legacy sidecars, set from `session.is_sandbox_mode()` / `sandbox_latched`) to the W8 `meta/<slot>.json` sidecar schema (`15` typed fields, reconciling `save-load.md:184`'s 13-field list and `game-menu.md:223`'s 14-field list onto the exact same 15-field list including both `seed` and `sandbox_mode`), `ADR-0011:398-401`, and Master Plan Story 1.0 (`map_save_coordinator.gd`).

---

### P2 — Moderate / High-ROI Polish

#### P2-1 — `LandQi.effective_base_density(place)` vs `place.qi.land_density` Precedence & Unintended `MapProduction` Economic Multiplier Ambiguity
- **Locations:**
  - `design/gdd/observer-god-mode.md:315`
  - Live code: `src/gameplay/world/map_production.gd:202, 222, 312, 1169`, `src/gameplay/world/province_buildings.gd:684`, `src/gameplay/world/world_sim_backend.gd:342`, `src/gameplay/session/game_query.gd:842, 927`
- **Evidence & Impact:** Live `MapProduction`, `ProvinceBuildings`, and `WorldSimBackend` read `float(place.get("qi", {}).get("land_density", place.get("density", 1.0)))` (prioritizing `qi.land_density` before `place.density`), whereas `WorldTicker._place_q_cached` (`world_ticker.gd:228`) and `TalentPlace` (`talent_place.gd:86`) read `float(place.get("density", 1.0))`. `#50:315` notes migrating both reads through `LandQi.effective_base_density(place)`, but does not specify (a) whether `effective_base_density(place)` reads `place.get("density")` vs `qi.land_density` first, or (b) whether a `5.0×` Divine Qi Blessing is intentionally meant to 5× regional herb/spirit-mine output in `MapProduction` (which could distort regional markets and `d_scale`) or strictly cultivation/breakthrough Qi density.
- **Recommended Fix:** Define the exact signature and fallback order in `ADR-0017` / `#50:315`: e.g., `LandQi.effective_base_density(place: Dictionary, prefer_land_density: bool = false) -> float` (scaling the resolved base density by `clampf(qi_mult_divine, 0.25, 5.0)` when present), and explicitly confirm whether `MapProduction` / `ProvinceBuildings` / `WorldSimBackend` should intentionally scale output with `qi_mult_divine` (with `WorldSimBackend` native geo cache invalidation when `qi_mult_divine` changes!). **Note:** if `WorldSimBackend` (`world_sim_backend.gd:342`) uses `effective_base_density`, `divine_bless_qi` must ALSO invalidate the baked native geo bundle cache in `WorldSimBackend` (not only `TalentPlace.invalidate_place_q()`), otherwise C++ native `MapProduction` will keep reading the stale pre-blessing `land_d`!

#### P2-2 — `ADR-0006` UI DTO Boundary for Density Readers (`map_screen.gd`, `place_land_plate.gd`, `alive_layer.gd`, `map_view.gd`)
- **Locations:**
  - `design/gdd/observer-god-mode.md:315`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:171`
  - Live code: `src/ui/greybox/map_screen.gd:4503`, `src/ui/windows/place_land_plate.gd:676`, `src/ui/map/alive_layer.gd:2594-2599`, `src/ui/map/map_view.gd:3357-3361`
- **Evidence & Impact:** `#50:315` instructs migrating `map_screen.gd`, `place_land_plate.gd`, `alive_layer.gd`, and `map_view.gd` to `LandQi.effective_base_density(place)`. Under `ADR-0006`, those UI modules consume projected DTO dictionaries from `GameQuery` rather than raw `WorldDB` records. If `GameQuery` omits `"qi_mult_divine"` from place DTOs, calling `LandQi.effective_base_density(dto)` in UI silently falls back to `1.0×`; conversely, if `GameQuery` already pre-applies `effective_base_density()` into `dto["density"]` AND the UI also calls `effective_base_density(dto)` with `qi_mult_divine` present, density gets **double-multiplied (`qi_mult_divine²`)**!
- **Recommended Fix:** Clarify in `ADR-0017` Decision 2 & Story 2.0 that `GameQuery` projects `density_base` (raw) + `density` (`LandQi.effective_base_density(rec)`) + `qi_mult_divine` (optional badge/tooltip value) onto place DTOs, and UI consumers display the pre-computed `density` DTO field directly without re-applying `qi_mult_divine`.

#### P2-3 — Internal Staleness in Amended `ADR-0007` and `ADR-0011` Header / Key-Interfaces Sections
- **Locations:**
  - `docs/architecture/adr-0007-frontend-block-in-saves.md:4-6, 45-68`
  - `docs/architecture/adr-0011-save-format-and-worlddb-persistence.md:265-267`
- **Evidence & Impact:**
  - `ADR-0007` still shows `Last Verified: 2026-11-29` in its header despite its `2026-12-14` 8-key amendment at the bottom.
  - `ADR-0011:265-267` (`Key Interfaces` table) still lists the pre-amendment 4-key `"frontend"` block (`{"outliner_pins", "focus_baselines", "once_per_bottleneck", "once_per_lifespan"}`) and 3-value `playthrough_status`, contradicting its own `2026-12-14` amendment at lines `387-438`.
- **Recommended Fix:** Refresh `ADR-0007`'s `Last Verified` header date to `2026-12-14` (with an inline cross-reference to the 8-key amendment in its `Decision` opening) and update `ADR-0011:265-267` to list the 8-key `"frontend"` block and 4-value `playthrough_status` (`["active", "succession", "ended", "observer"]`).

#### P2-4 — `10x` Ratings-On Contention Note for In-Process `std::thread` Batching (`rating_workers: 0` Default)
- **Locations:**
  - `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:416-430`
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:208-224`
  - `design/gdd/observer-god-mode.md:227, 292-298`
  - Live data: `assets/data/combat_rating_workers.json` (`"rating_workers": 0` default, per `architecture.md:243, 322`)
- **Evidence & Impact:** The docs estimate `observer_season_fight_budget = 6,000` takes `~250 ms` on 8 workers inside the 2-tick `X → X + 2` overlap window (`~260–400 ms` at `5.0–7.5 seasons/s`). In shipped `ADR-0015` Tier 1 (`rating_workers: 0`), `SeasonBatch` runs on a background `Thread` invoking C++17 `std::thread` scoped batching (`~0.293 ms/fight` single-threaded → `~220–300 ms` across 8 cores), which runs concurrently with the next season's `WorldTicker.tick()` (`~66–80 ms` C++ `world_core` + GDScript). On 4–6 core CPUs, spawning full-core `std::thread` rating batches concurrently with `10x` `WorldTicker` ticks can cause CPU oversubscription and increase `WorldTicker` p99 jitter.
- **Recommended Fix:** Add a short operational note in `ADR-0014` / `ADR-0017` Decision 4 & Story 1.3 to cap `SeasonBatch` native worker thread count to `max(1, OS.get_processor_count() - 2)` (reserving 1 core for the main UI thread + 1 core for the `BackgroundCall` `WorldTicker` thread during Observer playback) and verify the `5.0–7.5 seasons/s` target in the Story 1.3 benchmark harness.

---

### P3 — Minor / Recommendation

#### P3-1 — Duplicate Formula Letter `"Formula D"` in `design/registry/entities.yaml` & `observer-god-mode.md`
- **Locations:** `design/registry/entities.yaml:4278, 4295`, `design/gdd/observer-god-mode.md:300`
- **Evidence:** Both `banner_rows` (`entities.yaml:4278`) and `clamped_qi_density` (`entities.yaml:4295`) are labeled `"Observer Mode Formula D"` because `observer-god-mode.md:300` combines Watchlist Coalescing and Divine Land-Qi Bounds under one `### D.` heading.
- **Recommended Fix:** Label them `Formula D1` (`banner_rows`) and `Formula D2` (`clamped_qi_density` / `LandQi.effective_base_density`) in `observer-god-mode.md` and `entities.yaml` for unambiguous citation.

#### P3-2 — Story 1.0 `session_persistence.gd` Line Range Enumeration Clarity
- **Locations:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:608`, `production/plans/living-world-observer-god-mode.md:119`
- **Evidence:** Live `src/gameplay/session/session_persistence.gd` dereferences `s.player` inside the `if not s.life_over and s.player.alive:` block across `L548–578` (`known_diagrams`, `home_id`, `id`, `CaveAbode`, `DaoWay`, `SideTree`, `stage`), while Story 1.0 lists `L548` alone. Guarding `L548` with `if s.player != null and not s.life_over and s.player.alive:` protects the whole block, and listing `L548–578` makes the guard scope unmistakable.
- **Recommended Fix:** Change `L548` to `L548–578` in `ADR-0017:608` and Master Plan L119.

---

## 3. Verification Summary — Major Invariants Checked & Confirmed Clean

The following invariants were cross-checked directly against live `src/`, `assets/data/`, `tests/`, `design/art/art-bible.md`, and `docs/engine-reference/godot/` and **confirmed clean**:

1. **`MoneyLedger` `PLAYER` Support & Conservation Formula (`src/gameplay/economy/money_ledger.gd:261-310, 477-489`):** Confirmed `mint(PLAYER, ...)` and `burn(PLAYER, ...)` natively support `MoneyLedger.PLAYER` (`"player"`), floor to whole stones, book `minted[cause]`/`burned[cause]`, and update `player_net` identically to `#50` Formula B and `regional-economy-trade.md` Formula H.
2. **Option A 2-Slot Rating Pipeline & `snapshot_prev()` Guard (`src/gameplay/session/game_session.gd:12874-12909`, `src/gameplay/combat/ranking/rating_service.gd:785-993`, `src/gameplay/economy/market_auctions_bidding.gd:413-515`):** Confirmed `_roll_ratings()` shifts `_rating_batch → _rating_prev` (`X → X + 2`), `apply_batch()` calls `snapshot_prev()` unconditionally at `rating_service.gd:960` (making the proposed `not b.panels.is_empty() or not b.pairs.is_empty()` guard exact), and `MarketAuctions.plan_batch_mirrors()` cleanly supports `player == null` / `sheet_fn`.
3. **Canonical 13-Key Auto-Pause Event Type Mapping (`production/plans/living-world-observer-god-mode.md:91-106`):** Spot-checked against live `world_ticker.gd`, `world_ticker_s2.gd`, `world_ticker_demographics.gd`, `sect_politics.gd` (`L1016, 1302, 1321, 1905, 1994, 2344, 2394, 2533, 2695, 3038, 3449, 3523, 3552, 3616`), `sect_members.gd:1178`, `evergreen_world_cycles.gd` (`L579, 970, 1484, 1634, 2055, 2272, 2482`), `cast_life_engine.gd` (`L968, 1745`), `ties.gd` (`L833, 881`), `quest_service.gd:2518`, and `event_resolver.gd:2909`. Every single shipped event `type` string and line citation matches live code.
4. **World Scale, Geography & Travel Constants (`assets/data/world_continent.json`, `world_history.json`, `cast_life_events.json`, `travel_rules.json`, `combat_rankings.json`):** Verified exact counts: `1,494` places (`654` on-net, `840` off-net), `670` routes (`36` sea `"lane"`, `48` trunk, `192` road, `394` track), `2,014` history people (`1,851` living), `50` active sects (all with `leader`), `11` fallen sects, `1,011` history events, `34` legendary items, `2,517` ties, `246` featured cast, `154` scenarios (`max_scenarios = 2`, `max_courtships = 1`), travel speeds (`road = 54`, `wild = 18`, `sea = 90`, `flight = 135/200/290/400`), and `combat_rankings.json` (`budget = 60,000`, `panel_share = 0.5`). All `#51` Formula C (`~3.3 MiB` `PackedFloat32Array` + `PackedInt32Array` hub matrix) and `ADR-0014` figures match live data accurately.
5. **`session_persistence.gd` Talisman Migration Under `pid == ""` (`src/gameplay/session/session_persistence.gd:746-787`):** Confirmed `migrate_and_sanitize_talismans()` safely skips player-only branches when `pid == ""` and handles NPC records cleanly without crashing.
6. **Profile Isolation (`Codex` / `Achievements` / `KarmicRules`):** Verified live write paths in `refinery.gd:1812`, `talismans.gd:1631`, `codex.gd`, `karmic_rules.gd`, `achievements.gd`, and `game_session.gd:13339` align with the unified `not observer_mode and not sandbox_mode` gate in `#50` Rule 3 and `achievements.md` / `codex-karmic-carryover.md`.
7. **Godot 4.7 API & Art Bible Compliance (`docs/engine-reference/godot/VERSION.md`, `modules/ui.md`, `design/art/art-bible.md`):** Confirmed `FoldableContainer` (4.5+), `AccessibilityServer.AccessibilityLiveMode` (4.7), `BaseButton.disabled` + static-tip `TooltipLayer` bypass (`tooltip_layer.gd:360, 429-432`), `PackedInt32Array`, painted `128×128` RGBA `assets/icons/ui/` icon policy (§7.17 / §8.7), double focus ring (§7.12), `<= 2 flashes/s` reduced-motion guard, and `EscRouter` precedence are all compliant with Godot 4.7.1 and the Art Bible.
8. **43/43 AC Traceability (`AC-OG-01..26`, `AC-NA-01..17`):** Every acceptance criterion maps cleanly across `#50`, `#51`, `ADR-0017`, `observer-and-chronicle.md`, and `production/plans/living-world-observer-god-mode.md`, with no orphaned or unowned ACs (subject to resolving `P1-1`–`P1-7`).
