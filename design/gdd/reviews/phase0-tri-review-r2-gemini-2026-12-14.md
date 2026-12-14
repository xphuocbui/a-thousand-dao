# Phase 0 Independent Round 2 Re-Review: Living World — Observer Mode, God Mode & All-Agent NPC Agency

> **Date:** 2026-12-14  
> **Reviewer:** Independent Principal Game Designer, UX Director & Systems Architect (Gemini 4 Neon — High)  
> **Scope:** Fresh, code-verified Round 2 audit across all 5 tracks: (1) GDD `#50` (`observer-god-mode.md`), (2) GDD `#51` (`npc-agency-and-arcs.md`), (3) UX Specs (`observer-and-chronicle.md` + synced `hud.md`, `character-sheet.md`, `person.md`, `province-panel.md`, `fight-screen.md`, `art-bible.md`), (4) Architecture & Master Plan (`ADR-0017` `Proposed`, `2026-12-14` amendments in `ADR-0007`, `ADR-0011`, `ADR-0014`, `architecture.md`, and `production/plans/living-world-observer-god-mode.md`), and (5) Cross-Doc Consistency & Registry (7 upstream GDDs, `design/registry/entities.yaml`, `design/gdd/systems-index.md`) verified directly against shipped GDScript & JSON data.  
> **Status:** Read-only audit report — zero non-report files modified; zero commits.

---

## Exact Finding Counts

`P0: 3 | P1: 5 | P2: 2 | P3: 3 (Total: 13)`

---

## Executive Summary Table (Round 1 → Round 2 Delta)

| Track | Artifact(s) | Round 1 Verdict (Gemini R1) | Round 2 Verdict | Delta & Deciding Residual Issue(s) |
|---|---|---|---|---|
| **1. GDD `#50`** | `design/gdd/observer-god-mode.md` | FAIL / BLOCKED | **CONCERNS / NEEDS REVISION** | Massive progress: 6/7 R1 blockers closed (`MoneyLedger` Formula B/H aligned, Option A speed-invariant `observer_rating_stride = 4` + `T-2` mirrors, pre-settlement replay snapshots + outcome-conditioned reenactment, single-source `session_mode`, 13-key catalog, `26/26` ACs). Remaining: **`P0-03`** code-verified `MoneyLedger` conservation failure on `possess_npc` fractional remainder (`-0.75` gap) & Detach ordering against `_mark_prior_player()`; minor `P1-04` `seed_arc_for` OQ3 signature drift. |
| **2. GDD `#51`** | `design/gdd/npc-agency-and-arcs.md` | CONCERNS / BLOCKED | **CONCERNS / NEEDS REVISION** | Massive progress: Formula D `escape_floor = -0.30`, Formula E `derived_floor`/`sticky_tier`, Formulas F–K, S11 `type: "npc_agency"` hygiene, 800-season byte budget, `WorldLedgers` service, `actor_claims`, `17/17` ACs. Remaining: **`P0-02`** `watched` inside Formula H / `AC-NA-06` shortlist priority contradicts Option A non-perturbing determinism (`AC-NA-01`); **`P1-03`** `1,494² × 5` `route_cost_matrix` RAM math (`42.57 MiB` vs claimed `0.25–1.5 MiB`) & precomputed string path table; `P3-02` 800-season vs 800-year caption clarity. |
| **3. UX Specs & Design Quality** | `design/ux/observer-and-chronicle.md` + synced `hud.md`, `character-sheet.md`, `person.md`, `province-panel.md`, `fight-screen.md` | NEEDS REVISION | **CONCERNS / NEEDS REVISION** | Strongest remediation across the package: `1280×720` explicit pixel budgets + responsive arbitration, `POSSESSED_SANDBOX` compact `✦` fold, Art Bible §4 surface-matched focus rings (`#1E1915` on parchment / `#C9A25A` on wood) & cinnabar restricted to final irreversible commits, `G_tofu == 0` icon registry, `ObserverFrameSnapshot`, and all high-ROI P2 UX upgrades integrated cleanly. Remaining: **`P1-01`** `Space` pre-`ui_accept` interception specified in `_unhandled_input` (runs *after* GUI `ui_accept` in Godot 4.x); **`P1-02`** `Esc` ladder tooltip-vs-modal reversal vs `hud.md`; **`P1-04`** `province-panel.md:433` `active_travelers` vs `incoming_travelers` & unregistered `spoiler_safe_duels` key. |
| **4. Architecture & Master Plan** | `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md`, `adr-0007` / `adr-0011` / `adr-0014` amendments, `production/plans/living-world-observer-god-mode.md` | FAIL / HOLD | **FAIL / BLOCKED (Hold `ADR-0017`)** | Excellent structural alignment (`43/43` ACs mapped 1:1, Stories `1.0` / `1.1b` / `2.0` / `3.0` added, `R1–R13` risk register, `1:1` phase sequencing, native `world_core` PoR, `tests/unit/ui/ui_frontend_rule_test.gd` fixed). Hold acceptance strictly until the 3 targeted P0s close: **`P0-01`** `ADR-0007` 13-key `observer_auto_pause` catalog completely contradicts `#50`/`UX`/`ADR-0017`/`Master Plan`; **`P0-02`** `watched` shortlist priority in `ADR-0017:218` & `Master Plan:301, 306`; **`P0-03`** Possess/Detach `MoneyLedger` transaction ordering; plus `P1-03`, `P1-04`, `P1-05`. |
| **5. Cross-Doc Consistency & Registry** | 7 upstream GDDs (`#1`, `#4`, `#5`, `#12`, `#28`, `#32`, `#43`), `design/registry/entities.yaml`, `design/gdd/systems-index.md` | FAIL (10+ Drifts) | **CONCERNS / NEEDS REVISION** | Major cleanup verified: `.agents/scripts/registry.sh validate` passes **`750` entries / `0` errors**; all `43/43` ACs (`AC-OG-01..26` + `AC-NA-01..17`) match 1:1 across `#50`, `#51`, `ADR-0017`, and `Master Plan`; all 7 upstream GDDs cleanly synced (Formula H equation fixed at `regional-economy-trade.md:543`, `4/2` cast caps in `living-world-tick.md:158-159`, `CodexStore` `observer_mode` block in `codex-karmic-carryover.md:200-201`, 4-value `playthrough_status`). Remaining: **`P0-01`** `ADR-0007` trigger-key divergence, **`P1-04`** residual signature/schema field drifts, **`P1-05`** `ADR-0014:400` Tier-1 rank omissions, and `P3-03` stale `60` vs `154` scenario count. |

**Overall Phase 0 Delta:** Round 1 (`23 P0 · 73 P1 · 32 P2 · 27 P3 = 155` raw; Gemini R1 alone `7 P0 · 9 P1 · 8 P2 · 6 P3 = 30`) → Round 2 (**`3 P0 · 5 P1 · 2 P2 · 3 P3 = 13`**). The design is now ~95% implementation-ready; closing the **3 P0** and **5 P1** surgical fixes below will bring all 5 tracks cleanly to `PASS / APPROVED` and unlock `/architecture-decision accept ADR-0017`.

---

## Round 1 Closure Verification Summary

- **Closed Cleanly (Verified Across Docs + Code + Registry):**
  1. **`MoneyLedger` Formula B/H & `POSSESSED_SANDBOX` Player Routing:** `regional-economy-trade.md:543`, `observer-god-mode.md:202-229`, `entities.yaml:4222-4243`, and `ADR-0017:149-155` now match shipped `src/gameplay/economy/money_ledger.gd:477-489` verbatim (`mint/burn(..., "divine")`, `player_net`, explicit between-tick intervention conservation window, and `MoneyLedger.PLAYER` routing). *(Residual sub-issue on Possess/Detach purse handoff filed as `P0-03`.)*
  2. **Speed-Invariant Rating Determinism (Option A) & `T-2` Auction Mirrors:** Fixed `observer_rating_stride = 4` independent of UI clock speed (`Step / 1x / 4x / 10x`), forced `T-2` `"m"` auction mirror waves, `game_session.gd:12830` `life_over` observer fix, persisted `rating_cursor`, and synchronous `_finish_ratings(true)` catch-up on Pause are uniformly locked across `#50`, `ADR-0017`, `ADR-0014`, `time-and-turn.md`, `entities.yaml`, and `Master Plan`.
  3. **History-Faithful Spectator Fight Replays:** Pre-settlement `FighterCompiler` snapshots captured before `WorldTicker.npc_death()`, `"authoritative"` exact playback vs. `"reenactment"` outcome-conditioned `k = 0..31` seed search (+ Duel Summary fallback), `## Job.` off-thread execution, `32` ring + `8` pinned replays, and `fight-screen.md` badge/Skip sync are cleanly unified.
  4. **Detached `player == null` Foundation, Single-Source `session_mode`, Continue Escrow & Neutral Hydration:** `_pass_world_only_season()` built on `SessionSuccession.advance_world_only()` (never `_yearly()`), Story 1.0 Null-Player Audit, single-source `session_mode` + 4-value `playthrough_status`, `life_over = false` + `pending_blocker().kind == "none"` on post-death entry, Continue-mode `w_succession_escrow` settlement + forfeit modal, `POSSESSED_SANDBOX` death → `OBSERVER_GOD`, extracted `SessionSuccession.hydrate_player_from_record()` (`Character.from_dict()`), `sync_player()` 8-field metadata preservation, shipped `prior_player` reuse, and `CodexStore` / `AchievementStore` / `KarmicRules` barriers for both `observer_mode` and `sandbox_mode` are all closed.
  5. **S11 Compaction Safety, `WorldLedgers` Layering, Formula D Mortality & Formulas F–K:** Routine Tier-2 S8.3 events locked to `type: "npc_agency"` (no `biography`/`data.tier`/`data.id`, verified against `world_ticker_pruning.gd:89-111`), dedicated `WorldLedgers` service removes upward `WorldDB.set_owner()` coupling, `escape_floor = -0.30` makes Reckless Luyện Khí penalty and `fatal_cap = 0.65` reachable, `tier = min(derived_floor, sticky_tier)` resolves tier/demotion contradictions, `S8.3` executes before `S8_natal_sync` & `S8b_ties`, `CastLifeEngine` `4/2` caps synced in `living-world-tick.md:158-159`, and Formulas F–K + `800`-season byte budget + `AC-NA-17` soak census are authored.
  6. **UX `1280×720` Layout Arbitration, Art Bible §4, Zero-Queue In-Flight Guard & P2 Upgrades:** Complete `1280×720` / `1920×1080` pixel arithmetic, `Z2` slim rail + `Z6` clamp/tab-swap + `Z1a` auto-dock pill, `POSSESSED_SANDBOX` `✦` fold, `O` Watchlist / `[?]` (`F1`) Wiki rebind, `#1E1915` dark ink focus on parchment, cinnabar confined to final irreversible commits, `G_tofu == 0` icon registry, `ObserverFrameSnapshot` + zero-queue refusal, and high-ROI P2 features (`Z3` Spotlight Strip, `Run Until…`, Fast-Forward Recap, Ones to Watch, Live Dramas Arc Board, Matchup/Odds Previews, Ripples, Quick-Branch Save, Century Sparkline, Borders Time-Lapse, Incoming Travelers) are all integrated.
  7. **43/43 AC Traceability & Registry Validation:** All `26` `AC-OG` + `17` `AC-NA` IDs are present and aligned across `#50`, `#51`, `ADR-0017`, and `Master Plan`, and `.agents/scripts/registry.sh validate` passes (`750` entities, `0` errors).

- **Partially Closed / New Regressions Found in Round 2:**
  - `save["frontend"]` 4-key unification closed the top-level key names (`observer_last_run_speed`, `observer_auto_pause`, `observer_drawer_open`, `map_traveler_filter`), **but `ADR-0007`'s newly added 13-key inner catalog inside `observer_auto_pause` contradicts `#50`/`UX`/`ADR-0017`/`Master Plan`** (`P0-01`).
  - Option A Non-Perturbing Observer closed `derived_floor` and tier promotion, **but left `watched` as top sort priority in S8.3 co-location shortlists** (`P0-02`).
  - Possession/Detach purse handoff closed unbooked `M` jumps conceptually, **but checking live `money_ledger.gd:424` and `session_succession.gd:679, 1132` proves the specified `0.75` remainder retention and Detach call order still break `|gap| < 1e-5`** (`P0-03`).

---

## Remaining Findings

### P0 — Blockers (Must Fix Before Accepting `ADR-0017` or Starting Phase 1)

#### P0-01: `ADR-0007` 13-Key `observer_auto_pause` Allowlist Completely Contradicts `#50`, `observer-and-chronicle.md`, `ADR-0017`, and `Master Plan` (+ Unregistered `spoiler_safe_duels` / `preset` Keys)
- **Locations:**
  - `docs/architecture/adr-0007-frontend-block-in-saves.md` (`L116–130`, `L139`, `L145`)
  - `design/gdd/observer-god-mode.md` (`L80–94`, `L99`)
  - `design/ux/observer-and-chronicle.md` (`L335–349`, `L370`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (`L184`, `L237`)
  - `production/plans/living-world-observer-god-mode.md` (`L170`)
- **Defect:**
  - `ADR-0007:116–130, 139` defines `save["frontend"].observer_auto_pause` with 13 trigger keys that do **not** match the canonical 13-key catalog in `#50`, `observer-and-chronicle.md`, `ADR-0017`, and `Master Plan` — differing in **every single key name** and in category partitioning:
    - **`ADR-0007` keys:** `pinned_death`, `pinned_duel`, `hoa_than_ascension`, `sect_war`, `sect_succession`, `vassal_rebellion`, `sect_fall_founding`, `secret_realm`, `beast_tide_incursion`, `pinned_arc_stage`, `pinned_breakthrough`, `pinned_bond`, `era_milestone` (+ optional `"preset"` string).
    - **Canonical `#50` / UX / `ADR-0017` / Plan keys:** `watched_npc_death`, `watched_npc_duel`, `world_realm_ascension_hoa_than_plus`, `watched_sect_war_or_treaty`, `watched_sect_succession_or_rebellion`, `world_catastrophe_or_cycle`, `watched_npc_arc_climax`, `watched_npc_realm_breakthrough`, `watched_npc_major_bond`, `watched_arc_stage_advance`, `world_artifact_forged_or_claimed`, `world_era_change`, `run_until_target_reached`.
  - Because `ADR-0007:145` mandates that `MapSaveCoordinator.parse_frontend_block()` *"copies only allowlisted trigger keys whose values pass `is bool`"*, an implementer enforcing `ADR-0007` will silently discard all 13 keys emitted by `#50` / UX Spec on every load.
  - Additionally, `observer-and-chronicle.md:370` stores `"spoiler_safe_duels": bool` inside `observer_auto_pause`, while `ADR-0007:139` stores optional `"preset": String` — neither extra UI key is registered symmetrically across `ADR-0007`, `ADR-0011`, `ADR-0017`, `save-load.md`, and `entities.yaml`.
- **Recommended Fix:**
  - Update `docs/architecture/adr-0007-frontend-block-in-saves.md:116–130, 139` verbatim to the canonical 13-key catalog from `observer-god-mode.md:80–94` (`watched_npc_death` .. `run_until_target_reached`).
  - Explicitly register the two optional UI-only sub-keys inside `observer_auto_pause` across `ADR-0007`, `ADR-0011`, `ADR-0017`, `observer-and-chronicle.md`, and `entities.yaml:167` — `"preset"` (`"quiet" | "story" | "everything" | "custom"`, default `"story"`) and `"spoiler_safe_duels"` (`bool`, default `true`) — so `MapSaveCoordinator.parse_frontend_block()` validates all 15 allowlisted sub-keys cleanly.

---

#### P0-02: S8.3 Co-Location Shortlist Prioritizes `watched` (`observer_watched`), Breaking Option A Non-Perturbing Read-Only Observer Determinism & Making `AC-NA-01` vs. `AC-NA-06` Mutually Unsatisfiable
- **Locations:**
  - `design/gdd/npc-agency-and-arcs.md` Formula H (`L313`) & `AC-NA-06` (`L448`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` §5.3 (`L218`)
  - `production/plans/living-world-observer-god-mode.md` Story 3.2 (`L301`, `L306`)
  - *Contradicts:* `design/gdd/npc-agency-and-arcs.md` Rule 1 (`L27`) & `AC-NA-01` (`L443`), `design/gdd/observer-god-mode.md` Rule 5 (`L71`), `ADR-0017` (`L54`, `L213`), `ADR-0014` (`L399`), `observer-and-chronicle.md` (`L34`, `L660`), `Master Plan` (`L27`, `L137`).
- **Defect:**
  - All Phase 0 docs lock **Option A (Non-Perturbing Read-Only Observer)**: `observer_watched` affects *only* reporting, replay capture, S11 retention, and auto-pause, and `AC-NA-01` explicitly requires that *"changing `observer_watched` pins in Read-Only Observer Mode yields a bit-identical world `state_hash`."*
  - Yet Formula H (`#51:313`), `AC-NA-06` (`#51:448`), `ADR-0017:218`, and `Master Plan:301, 306` sort the co-location encounter shortlist (`max_coloc_shortlist = 16`, `max_coloc_encounters_per_place = 3`) with **`watched` as the #1 sort key** (`watched > active_arc > feud/war > canonical (pid_a, pid_b)`).
  - Whenever `> 3` compatible pairs (or `> 16` candidates) converge at a Grand Auction, Secret Realm, or war front, pinning a different NPC in Read-Only Observer Mode alters which pairs enter the shortlist and which encounters commit — changing duel winners, deaths, loot, ties, and world `state_hash`. **`AC-NA-01` and `AC-NA-06` cannot both pass as currently written.**
- **Recommended Fix:**
  - Remove `watched` from the S8.3 co-location shortlist sort order across `npc-agency-and-arcs.md:313, 448`, `ADR-0017:218`, and `Master Plan:301, 306`.
  - Replace it with a purely world-derived deterministic priority order: **`active_arc > tier_0_spotlight > blood_feud / war_enemy > canonical (pid_a, pid_b)`** (`observer_watched` is consulted *after* an encounter commits strictly to decide whether to capture a pre-settlement `#50` replay descriptor and emit an Auto-Pause match).

---

#### P0-03: Code-Verified `MoneyLedger` Conservation Failure on Both `possess_npc` Fractional Remainder (`gap = -0.75`) and `detach` Transaction Ordering Against Shipped `_mark_prior_player()`
- **Locations:**
  - `design/gdd/observer-god-mode.md` Rule 8 (`L138`, `L140`), Formula B (`L226`), `AC-OG-14` (`L377`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` §1.4 (`L113`, `L118`, `L121`)
  - `production/plans/living-world-observer-god-mode.md` Story 1.1 (`L118`), Story 2.2 (`L235–236`)
  - *Live Code Verified:* `src/gameplay/economy/money_ledger.gd` (`L56–92`, `L424`, `L444`) and `src/gameplay/session/session_succession.gd` (`L670–685`, `L1128–1153`).
- **Defect:**
  1. **Possession fractional-purse conservation break (`|gap| = 0.75 >> 1e-5`):** `#50:138, 226, 377 (AC-OG-14)` and `ADR-0017:118` specify transferring `floor(npc_purse)` (`123`) via `MoneyLedger.transfer("npc:" + pid, "player", 123, "possess")` while **"leaving `0.75` on `"npc:" + N.id`"** before marking `is_player = true`. In shipped `src/gameplay/economy/money_ledger.gd:424, 444`, `money_in_world()` **skips every person with `p.get("is_player") == true`**. The moment `is_player` flips to `true`, the `0.75` left on `"npc:" + N.id` vanishes from `M` unbooked (`ΔM = -123.75`, `-player_net = -123.0` → **`gap = -0.75`**), failing `AC-OG-14`'s own `123.75` test fixture — and `sync_player()` (`game_session.gd:663`) overwrites `rec["linh_thach"]` with integer `player.linh_thach` anyway! Shipped `SessionSuccession._promote_heir_purse()` (`session_succession.gd:1128–1153`) exists precisely to prevent this: it initializes `new_p.linh_thach = 0` (preventing double-crediting when `transfer()` adds `player.linh_thach += int(n)` at `money_ledger.gd:82`), transfers the integer part via `MoneyLedger`, and routes the `< 1.0` fractional remainder to `"pool:" + market_sect` (or burns `"possess_rounding"` if no market exists) so `npc:<pid>` hits `0.0` before `is_player = true`.
  2. **Detach double-count & purse-wipe bug against `_mark_prior_player()`:** `ADR-0017:113, 121` and `Master Plan:236` specify calling `sync_player()` → `MoneyLedger.transfer("player", "npc:" + prev_id, player_lt, "detach")` → `_mark_prior_player()`. Because `sync_player()` writes `old_rec["linh_thach"] = player_lt`, `transfer()` (`money_ledger.gd:84`) adds `+player_lt` on top (`2 * player_lt`) while decrementing `player.linh_thach` to `0`; then shipped `_mark_prior_player()` (`session_succession.gd:679–680`) executes `old_rec["linh_thach"] = s.player.linh_thach` (`0`), **destroying the detached NPC's entire purse** and creating **`gap = -player_lt`**!
- **Recommended Fix:**
  - **Possession (`possess_npc`):** Reuse the exact `SessionSuccession._promote_heir_purse()` pattern (parameterized by cause `"possess"` / `"possess_rounding"`): hydrate `new_p = hydrate_player_from_record(s, pid)` with `new_p.linh_thach = 0`, rebind `s.player = new_p` and `s.money.player = new_p`, run `transfer("npc:" + pid, MoneyLedger.PLAYER, npc_bal, "possess")` + route any `< 1.0` fractional dust to `"pool:" + market_sect` (or `burn(..., "possess_rounding")` if no market) so `npc:<pid>` reaches `0.0`, and **only then** flip `rec["is_player"] = true` and call `sync_player()`. Update `AC-OG-14` (`observer-god-mode.md:377`) so `123` moves to `"player"` and `0.75` routes to the local market commons pool (`"possess_rounding"`) with `|gap| < 1e-5`.
  - **Detach (`enter_observer_mode("detach")` / `detach_to_observer()`):** Call `sync_player()` (saving all non-purse fields while `is_player == true`), set `old_rec["linh_thach"] = 0.0`, `old_rec["is_player"] = false`, `old_rec["prior_player"] = true` (do **not** let `_mark_prior_player` overwrite `old_rec["linh_thach"]` with post-transfer `0`), then call `s.money.transfer(MoneyLedger.PLAYER, "npc:" + prev_id, float(player_lt), "detach")` (which cleanly debits `player.linh_thach` `player_lt → 0`, credits `old_rec["linh_thach"]` `0 → player_lt`, and moves `player_net -= player_lt`, yielding exact `gap == 0.0`), then call `_record_prior_player(s, prev_id)` and null `s.player = null` / `s.money.player = null`.

---

### P1 — Concerns, Contract & Code-Alignment Gaps (Must Resolve Before Phase 0 Exit)

#### P1-01: `Space` Pre-`ui_accept` Interception Specified in `_unhandled_input` — Wrong Godot 4.x Input Stage
- **Locations:**
  - `design/ux/observer-and-chronicle.md` §2.3 (`L250`)
  - `design/ux/hud.md` (`L836`)
  - *Contradicts:* `production/plans/living-world-observer-god-mode.md` (`L191`, which correctly specifies `_input()`).
- **Defect:** Both `observer-and-chronicle.md:250` and `hud.md:836` direct implementers to intercept `Space` *"in `_unhandled_input` / clock pre-handler BEFORE `ui_accept`"*. In Godot 4.x's `Viewport` input pipeline, `Control._gui_input()` (where focused `Button`s consume `ui_accept` / `Space`) runs **before** `_shortcut_input()` and `_unhandled_input()` (`_input` → `_gui_input` → `_shortcut_input` → `_unhandled_input`). Placing the guard in `_unhandled_input` allows pressing `Space` while focused on a cinnabar God-Mode commit button to execute the destructive decree instead of pausing the clock — failing the safety AC at `observer-and-chronicle.md:659`.
- **Recommended Fix:** Replace `_unhandled_input` with **`_input()`** (consuming the event via `get_viewport().set_input_as_handled()` when `observer_mode == true`, `!InputGuards.is_text_input_active(get_viewport())`, and no blocking modal / `GameMenu` / `FightScreen` is active) in both `observer-and-chronicle.md:250` and `hud.md:836`.

---

#### P1-02: `Esc` Priority Ladder Reverses Tooltip vs. Blocking Modal Between `hud.md` and `observer-and-chronicle.md`
- **Locations:**
  - `design/ux/observer-and-chronicle.md` §2.4 (`L262–270`)
  - `design/ux/hud.md` (`L844–854`)
- **Defect:** `observer-and-chronicle.md:262` states *"Synced verbatim with `design/ux/hud.md`"*, yet the two ladders invert Steps 2 and 3 and differ on Step 1:
  - `observer-and-chronicle.md:263–265`: `1. Cancel IME / blur text` → **`2. Close top locked tooltip`** → **`3. Close active Blocking Modal / Inline Confirm`**.
  - `hud.md:845–847`: `1. Skip breakthrough banner` → **`2. Cancel armed Confirm end turn / close active blocking modal`** → **`3. Close top tooltip`**.
- **Recommended Fix:** Unify both ladders verbatim so closing a locked tooltip opened inside a confirmation modal always precedes dismissing the modal: `1. Cancel active IME / blur focused text input` → `2. Skip breakthrough banner` → `3. Close top locked tooltip` → `4. Cancel armed "Confirm end turn" / close active blocking modal or inline confirm` → `5. Stop multi-season command / close God-Mode Drawer` → `6. Close non-blocking Z7 window / dismiss Coalesced Season Pause Banner or Fast-Forward Recap` → `7. Close Watchlist or Map Cluster Picker Popover / minimize mortal blocking event card` → `8. Pause running Observer Clock (if running & no Z6 focused) or close open Z6 panel / leave full screen` → `9. Open GameMenu (latches Observer Pause)`.

---

#### P1-03: `route_cost_matrix` & Precomputed `path` Memory/Load-Time Arithmetic Error Across `1,494` Places (`42.57 MiB` vs. Claimed `0.25–1.5 MiB`)
- **Locations:**
  - `design/gdd/npc-agency-and-arcs.md` Rule 4 (`L59`), Formula C (`L191`, `L200`, `L209`)
  - `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` §5.3 (`L217`), Performance (`L509`)
  - `production/plans/living-world-observer-god-mode.md` Story 3.0 (`L271`)
  - *Verified Data:* `assets/data/world_continent.json` (`1,494` places, `670` routes touching `654` on-network places, `840` off-network places).
- **Defect:**
  - `#51:59` claims *"precomputes a transient place-pair travel-cost matrix (`route_cost_matrix`, `PackedFloat32Array` per mode band ... `0..4`) ... Transient RAM footprint `~0.25–1.5 MiB`"* (and `ADR-0017:509` claims `~0.25–0.5 MiB`). That estimate came from an outdated `254²` assumption: for `1,494` places (`2,232,036` pairs), **one** dense `PackedFloat32Array` is **`8.51 MiB`**, and **`5` dense mode bands cost `42.57 MiB`**.
  - Worse, `#51:200, 209` references `path: Array[String]` from a *"precomputed route table"*: storing `2.23M` string path arrays would require hundreds of MiB and blow `ADR-0011`'s `<= 2.0 s` p95 load budget.
- **Recommended Fix:** Replace the `5`-band dense `1,494²` matrix + string path table with a compact, exact O(1)-lookup design in `#51` Rule 4 / Formula C, `ADR-0017:217, 509`, and `Master Plan:271`:
  - **Foot/Road (`mode_band = 0`, Luyện Khí):** Precompute a single `654 × 654` on-network hub `PackedFloat32Array` (**`1.63 MiB`**) + `PackedInt16Array` next-hop table (**`0.81 MiB`**) + `840` compact feeder-hub records `{nearest_hub_idx, feeder_cost}` (`< 32 KiB`), reconstructing waypoint lists on demand strictly for departing travelers.
  - **Flight (`mode_band = 1..4`, Trúc Cơ..Hóa Thần):** Compute `base_cost = tile_dist(origin, dest) / v_fly[r]` in O(1) directly from place coordinates (zero matrix RAM!) and sample intermediate map waypoints along the flight line/nearest places — holding total transient RAM to **`~2.5 MiB`** and load build time to `< 30 ms`.

---

#### P1-04: Residual Cross-Doc Facade Signature, `GameQuery` DTO & Schema Field Drifts
- **Locations:** `ADR-0017`, `Master Plan`, `observer-and-chronicle.md`, `province-panel.md`, `#50`, `ADR-0011`, `ADR-0014`, `save-load.md`.
- **Defect:** Eight concrete API/schema mismatches remain between documents that implementers read side by side:
  1. **`observer_set_watch` 4th arg:** `ADR-0017:323` & `observer-and-chronicle.md:367` declare `(kind: String, entity_id: String, watched: bool, star_level: int = 2)`, while `Master Plan:169` declares `(kind: String, entity_id: String, watched: bool, opts: Dictionary = {})`.
  2. **`possess_npc` 2nd arg:** `ADR-0017:114, 319` declares `possess_npc(pid: String, confirm_sandbox: bool = false)`, while `Master Plan:235` and `observer-and-chronicle.md:123` omit `confirm_sandbox`.
  3. **`observer_step` 3rd arg:** `ADR-0017:166, 313` & `ADR-0007:150` declare 3-arg `observer_step(speed_id, auto_pause_prefs, run_until)`, while `Master Plan:164` & `observer-and-chronicle.md:238` show 2-arg `observer_step(speed_id, auto_pause_prefs)`.
  4. **`NpcAgencyEngine.seed_arc_for`:** `ADR-0017:366` & `Master Plan:37` declare `(db: WorldDB, gd: GameData, abs_season: int, game_seed: int, params: Dictionary)`, while `observer-god-mode.md:396` (OQ3) writes `(s, family_id, role_map, cause_ref)`.
  5. **`GameQuery` & allowlist omissions:** `Master Plan:237` calls `GameQuery.possession_compare(s, pid)` (absent from `ADR-0017:370–380` & `observer-and-chronicle.md:33`); `design/ux/province-panel.md:433` cites `GameQuery.active_travelers` instead of `GameQuery.incoming_travelers(s, place_id)` (`observer-and-chronicle.md:484, 601`, `ADR-0017:376`, `Master Plan:311`); and `GameSession.observer_pin_replay(replay_id, pinned)` (`ADR-0017:325`, `observer-and-chronicle.md:367`) is missing from the allowlist summaries in `observer-and-chronicle.md:33` and `Master Plan:210`.
  6. **`replay_descriptors` kind key:** `ADR-0011:394` writes `kind: "authoritative" | "reenactment"`, while `#50:106`, `ADR-0017:196`, and `Master Plan:171` write `replay_kind`.
  7. **`actor_claims` entry shape:** `ADR-0011:399` & `ADR-0014:405` write `{owner, arc_or_event_id, until_season}`, while `#51:70`, `ADR-0017:210, 229`, and `Master Plan:80, 272` write `{owner: "cast_life"|"scripted"|"evergreen"|"arc:<id>", until_season}`.
  8. **`people[pid].agent` persisted keys:** `ADR-0011:408` omits `last_eval_season` (required by Formula A `overdue`), and `save-load.md:250` omits `state`, `sticky_tier`, `last_eval_season`, and `goal_cooldowns` relative to `#51:25` and `ADR-0017:232`.
- **Recommended Fix:** Treat `ADR-0017` Key Interfaces as canonical (adding `GameQuery.possession_compare(s, pid)` to `ADR-0017:370–380` & `observer-and-chronicle.md:33`, adding `observer_pin_replay` to `observer-and-chronicle.md:33` & `Master Plan:210`, fixing `province-panel.md:433` to `GameQuery.incoming_travelers`), and align the 8 exact signatures/field lists across `Master Plan`, `#50:396`, `ADR-0011`, `ADR-0014`, and `save-load.md`.

---

#### P1-05: `ADR-0014` Amendment Tier-1 Eligibility & Senior Rank List Out of Sync with `#51` Formula E & `ADR-0017`
- **Locations:**
  - `docs/architecture/adr-0014-world-scale-and-simulation-budget.md` (`L400`)
  - *Contradicts:* `design/gdd/npc-agency-and-arcs.md` Rule 1 (`L32`) & Formula E (`L247`, `L256`), `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` (`L212`), `production/plans/living-world-observer-god-mode.md` (`L31`, `L289`).
- **Defect:** `ADR-0014:400` lists only the 6 `Ties.DAO_LU_CELIBATE_ELDER_RANKS` (`truong_lao`, `thai_thuong`, `pho_tong`, `pho_tong_chu`, `retired_head`, `khach_khanh`), omitting `chan_truyen` and `chap_su` (part of the 9 `SENIOR_AND_CORE_RANKS`), omitting `rating_rank <= 50` and `holds_unique_relic`, and retaining `"promising Trúc Cơ talents"` (which `#51` Formula E removed from `derived_floor = 1`).
- **Recommended Fix:** Sync `ADR-0014:400` verbatim to `#51` Formula E (`is_cast`, `realm_index >= 2`, `SENIOR_AND_CORE_RANKS` [all 9 ranks incl. `chan_truyen`, `chap_su`], `rating_rank <= 50`, `holds_unique_relic`, `has_strong_tie`, `has_strong_mortal_player_tie`, and promoted Tier-2 risers).

---

### P2 — High-Value Improvements

#### P2-01: Sync `docs/architecture/architecture.md` Ahead of Gate 0.5 & Fix Its Stale `ui_frontend_rule_test.gd` Path
- **Locations:** `docs/architecture/architecture.md` (`L5–10`, `L50–105`, `L139`, `L190–212`); `production/plans/living-world-observer-god-mode.md` (`L64`).
- **Opportunity:** `Master Plan:64` listed `docs/architecture/architecture.md` in Gate 0.3, yet `architecture.md` remains at `2026-12-02` (47 system GDDs, 16 ADRs, no `S8.3` / `WorldLedgers` / observer job boundary, and stale `tests/integration/ui/ui_frontend_rule_test.gd` at `L212`). Updating `architecture.md` as part of Gate 0.5 (when `ADR-0017` is accepted and `control-manifest.md` refreshes) keeps the master architecture map 100% current.

#### P2-02: Clarify `WorldLedgers.wars` Boundary Against Shipped `SectPolitics` `world:w_wars`
- **Locations:** `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` §6.1 (`L230`); `production/plans/living-world-observer-god-mode.md` Story 1.2 (`L145–147`); live code `src/gameplay/sects/sect_politics.gd:16, 24` (`const WARS := "w_wars"`).
- **Opportunity:** Shipped `SectPolitics` already persists active war state in `world:w_wars`. Explicitly documenting in `ADR-0017` §6.1 and Story 1.2 that `w_wars` remains the sole operational war state owned by `SectPolitics`, while `WorldLedgers.record_war()` maintains the append-only historical archive in `w_world_ledgers.wars` (and seeds any in-progress wars on legacy v3 load from `w_wars`), prevents split-brain war state during Story 1.2.

---

### P3 — Minor Polish

1. **P3-01 (`production/plans/living-world-observer-god-mode.md:245`):** Update the Story 2.3 heading from `4-Tab Drawer` to **`5-Tab Drawer`** to match its own body (`L248`: *Sculpt NPC, Weave Fate, World & Sects, Incarnate, Intervention Log*) and `observer-and-chronicle.md:419, 426, 457`.
2. **P3-02 (`design/gdd/npc-agency-and-arcs.md:93, 101, 454`):** Clarify the `800-Season` (`200`-year, `Y1200–Y1400`) vs. `800-Year` (`3,200`-season, `Y1200–Y2000`) labels in the Save-Size Byte Budget table and `AC-NA-12` so CI gate horizon (`200y / 800s`) and long-soak stress projection (`800y / 3,200s`) are unmistakably distinct.
3. **P3-03 (`design/gdd/living-world-tick.md:142`):** Refresh the stale `CastLifeEngine` scenario count (`60` → **`154`** matching live `assets/data/cast_life_events.json` and `npc-agency-and-arcs.md:68`).

---

## Recommended Closure Path to `0 P0 · 0 P1` & `ADR-0017` Acceptance

1. **Patch the 3 P0s (~15 min):**
   - Sync `ADR-0007:116–130, 139` to the canonical 13-key catalog (+ `"preset"` and `"spoiler_safe_duels"`) (`P0-01`).
   - Remove `watched` from S8.3 co-location shortlist sort order in `#51:313, 448`, `ADR-0017:218`, and `Master Plan:301, 306` (`P0-02`).
   - Lock the code-verified `_promote_heir_purse`-style Possess (`"possess"` / `"possess_rounding"`) and zero-before-transfer Detach purse transactions in `#50:138, 140, 226, 377`, `ADR-0017:113, 118, 121`, and `Master Plan:118, 235–236` (`P0-03`).
2. **Patch the 5 P1s (~15 min):** Fix `_unhandled_input` → `_input()` (`P1-01`), unify the `Esc` ladder across `hud.md` & `observer-and-chronicle.md` (`P1-02`), adopt the compact `~2.5 MiB` `654×654` road-hub + O(1) flight `route_cost_matrix` design (`P1-03`), align the 8 residual signature/DTO/schema fields (`P1-04`), and sync `ADR-0014:400` Tier-1 ranks (`P1-05`).
3. Re-run `.agents/scripts/registry.sh validate` (`0` errors) and accept `ADR-0017` (Gate 0.5, updating `architecture.md` & `control-manifest.md`).
