# Phase 0 Blind Audit #4 — Observer & God Mode (#50) + All-Agent NPC Agency (#51)

- **Reviewer:** Claude (Opus 5.5), cold-eyes headless review sub-agent
- **Date:** 2026-12-14
- **Blindness:** I did not read, list or grep `design/gdd/reviews/` or `production/session-state/`, and ran no `git log/diff/show/blame`. Every verdict below comes from the live files on disk and the live code in `src/` and `assets/data/`.
- **Scope audited:** `design/gdd/observer-god-mode.md`, `design/gdd/npc-agency-and-arcs.md`, `docs/architecture/adr-0017-…md` (Status: `Proposed`), the 2026-12-14 amendments to ADR-0007, ADR-0011 and ADR-0014, `docs/architecture/architecture.md`, `design/ux/observer-and-chronicle.md` plus the synced `hud.md`, `production/plans/living-world-observer-god-mode.md`, `design/registry/entities.yaml`, `design/gdd/systems-index.md`, the upstream amendments (`power-rankings.md`, `save-load.md`, `time-and-turn.md`, `living-world-tick.md`, `regional-economy-trade.md`; see the scope note in §3), `design/art/art-bible.md`, and `docs/engine-reference/godot/`.

---

## 1. Executive Verdict

**Verdict: `NEEDS REVISION`.** The revision needed is small and targeted, not a redesign.

The package is unusually rigorous. Formulas, worked examples, registry values and most code citations check out against the live code (see §3). One finding blocks ADR-0017 acceptance: the `sync_player()` "non-clobbering carry-forward" contract that ADR-0017 §1.3 item 7 requires. As written, it would corrupt **ordinary mortal-play saves**, because the player is restored from the WorldDB record on load (P0-1). Four P1 contract gaps should also close before Phase 1 code starts. Once P0-1 and the P1s are fixed, I expect a re-check to return `READY FOR ADR-0017 ACCEPTANCE`.

| P0 | P1 | P2 | P3 | Total |
|---:|---:|---:|---:|---:|
| 1 | 4 | 6 | 6 | **17** |

---

## 2. Findings

### P0 — Critical / Blocker

#### P0-1 — `sync_player()` "copy forward every key `k` from `old` where `not rec.has(k)`" resurrects cleared `Character` fields and corrupts mortal saves

- **Where:** `design/gdd/observer-god-mode.md:142` (Rule 8, *Non-clobbering metadata carry-forward*) and `:402` (AC-OG-14); `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:108` (Decision 1.3 item 7, a binding MUST); `production/plans/living-world-observer-god-mode.md:103` (Story 1.0 work item).
- **Live-code evidence:**
  - `src/gameplay/session/game_session.gd:641-692`: `sync_player()` rebuilds the row as `rec = player.to_dict()` and carries forward only a few named keys (`death_year`, `cast_key`, `thien_xu_heat`, …). Today, a key that `to_dict()` leaves out really is dropped from the row.
  - `src/gameplay/character/character.gd`: `Character.to_dict()` **leaves fields out when they are empty or zero**. Examples: `gp_access_toggles` (`:451`, `:714`), `traits` (`:538`), `tie_rows` (`:540`), `sealing_exhaustion_seasons > 0` (`:565`), plus `dao_do_masteries`, `scripted_dao`, `prep_choice_presets`, `stored_jade_art`, `si_chosen_tag`, `former_sect_id`, `marital_status`, `known_diagrams`, `known_blueprints`, `attempt_log`, and others. The header comments at `character.gd:125-155` say so ("omitted from `to_dict()` when empty").
  - `src/gameplay/session/session_persistence.gd:486`: `s.player = Character.from_dict(s.db.get_record("people", pid))`. **The live player is restored from the WorldDB row on load**, so a stale key in that row comes back to life after a reload.
- **Impact (deterministic, in every mode, MORTAL_PLAY included):**
  - Once such a field becomes empty or zero, it can never be cleared again. Examples:
    - Sealing Exhaustion decrements to `0` (`game_session.gd:1504`); `to_dict()` drops the key; carry-forward copies back the old `1`. After a reload the player is exhausted again.
    - God-Mode `edit_trait` removing a possessed host's last trait (AC-OG-19 / AC-OG-24) reverts silently.
    - A Great Project access toggle cleared to `{}` keeps billing.
  - This is a save-corruption and regression path in shipped mortal play, introduced only to keep NPC metadata through Possession.
  - The proviso "`Character.to_dict()` stays authoritative for Character-owned fields" cannot be implemented as written. A missing key cannot be told apart from "Character-owned but empty" without a list of the fields `Character` owns.
- **Recommended fix:** In GDD Rule 8, AC-OG-14, ADR-0017 §1.3 item 7 and the plan's Story 1.0, replace "copy forward every key `k` from `old` where `not rec.has(k)`" with an **explicit allowlist** of world/NPC-owned metadata keys. Use exactly the 19 keys already listed:
  - `created_by`, `cast_key`, `fixed`, `fates`, `born_year`, `visual_age_band`, `birthplace`, `family_id`, `role`, `authored_rank`, `romance_open`, `abode_slot`, `served_under`, `joined_year`, `agent`, `observer_watched`, `divine_touched`, `prior_player`, `has_ledger_or_biography_milestone`.

  Copy a key forward only when it is on that list and missing from `rec`. Add a guard that no allowlisted key may also be a key that `Character.to_dict()` can emit. Add a regression test to AC-OG-14: a mortal player whose `sealing_exhaustion_seasons` goes `1 → 0` and whose `traits` goes `[x] → []` keeps both cleared values across `sync_player()` and a save/load round-trip.

### P1 — Major (fix before implementation)

#### P1-1 — The 13-key Auto-Pause catalog matches event kinds the live simulation never emits, and there is no mapping or new-emit contract

- **Where:** `design/gdd/observer-god-mode.md:85-99` (the "Matched Event Kind(s)" column); the mirrored catalog in `design/ux/observer-and-chronicle.md` §3.2 (`:338+`); ADR-0017 Decision 3 (trigger catalog); AC-OG-08 (`:396`).
- **Live-code evidence:** A repo-wide search for each listed kind as a string literal in `src/` returned:
  - **Zero hits:** `world_duel`, `cast_duel`, `divine_death`, `hoa_than_ascension`, `sect_war_declared`, `sect_war_ended`, `sect_treaty_signed`, `sect_fell`, `secret_realm_open`, `dao_lu_formed`, `ket_nghia_formed`, `blood_feud_sworn`, `su_do_formed`, `artifact_forged`, `artifact_claimed`, `artifact_looted`.
  - **What world events are actually typed as:** the `text_id` passed to `WorldTickerDemographics.log_event(year, season, type, …)` (`world_ticker_demographics.gd:235, 252, 1269`), giving `tick_death`, `tick_duel`, `tick_duel_kill`, `tick_breakthrough`, `tick_succession`, `tick_npc_marriage`. Elsewhere the code uses `sect_war`, `war`, `npc_breakthrough`, `old_age_death` (`session_multi_runner.gd:2430-2440`), `realm_breakthrough`, `sect_fallen` (`world_ticker_pruning.gd:375-385`), and `era_*` (`world_ticker.gd`, the only exact matches).
  - **A third naming scheme:** the `#51` Rule 6 / S8.3 death path routes through `WorldTicker.npc_death()`, which logs `tick_*` text ids — not the catalog's `npc_death`.
- **Impact:**
  - AC-OG-08 ("11 enabled triggers fire … pauses once") cannot be met by matching the documented kinds against live event `type`s. An implementer would match almost nothing.
  - The "Source System" column suggests that existing systems already emit these kinds; they do not.
- **Recommended fix:** Add a canonical **trigger-key ↔ shipped event type** mapping table, owned by ADR-0017 Decision 3 and mirrored once in UX §3.2. Use the real `type` strings (`tick_death`, `tick_duel`/`tick_duel_kill`, `tick_breakthrough` + `realm_index` filter, `tick_succession`, `sect_war`/`war`, `sect_fallen`, `era_*`, …). Explicitly mark which kinds are **new emits** (for example `#51` arc stage, climax and duel events, `divine_intervention`, and tie-formation events if `TieTick` does not emit them today), and name the emitter and story for each.

#### P1-2 — Memorial retention is defined in ADR-0017 but missing from both GDDs, and the `observer_watched` lifecycle at death is undefined

- **Where:**
  - ADR-0017 `:273` says Spring S11 preserves "`memorials` targets".
  - `design/gdd/observer-god-mode.md` Rule 5 (`:73`, `:76`) defines `observer_watched` as tracking "exact membership in `watchlist_npcs` (… cleared on unpin)", and says dead watched NPCs "move automatically into `memorials`". The S11 exemption lists at `:183` and `:332`, and `npc-agency-and-arcs.md` Rule 1 and Rule 7 (`:27`, `:92`), list only `observer_watched`, `divine_touched`, `prior_player` and `has_ledger_or_biography_milestone`. None of them lists memorials.
  - Both GDDs and AC-NA-01 define the `sim_projection_hash` exclusion only for "dead records/events retained solely for `observer_watched`".
- **Live-code evidence:** S11 protection today is driven by person-record flags in `world_ticker_pruning.gd:43-58` (`_get_s11_protected_entities`) and `:320-331` (the `prune_old_events` per-person exemption). A memorial that is no longer `observer_watched` has no flag, so it would be compacted.
- **Impact:**
  - If moving to `memorials` removes the NPC from `watchlist_npcs` (as written), the flag is cleared. The record and its biography events then compact at the next Spring S11, and the Memorials tab points at stubs.
  - If the flag is kept instead, the record is no longer "membership in `watchlist_npcs`", which contradicts Rule 5.
  - Either way, the non-perturbation hash contract and AC-OG-08 / AC-NA-01 are under-specified for memorialised records.
- **Recommended fix:** Pick one rule and write it in GDD #50 Rule 5, GDD #51 Rule 7, `living-world-tick.md` S11 and ADR-0017 §6. Either:
  - (a) memorialised dead keep `observer_watched = true` (redefine it as "watchlist **or** memorials membership"), or
  - (b) add a separate retention source derived from `w_observer_state.memorials`.

  Then extend the `sim_projection_hash` exclusion and AC-OG-08 to cover memorial-retained records, including FIFO eviction from `64` releasing retention.

#### P1-3 — `Control.focus_behavior_recursive` is specified as the way to "disable mutating controls", but it only removes focus

- **Where:** `design/gdd/observer-god-mode.md:62` (Rule 4 In-Flight Guard) and `:308` (Edge Cases); the matching UX §5.1 zero-queue lock.
- **Evidence:**
  - `focus_behavior_recursive` governs **keyboard focus** only; it does not block mouse clicks on `Button`s.
  - Neither it nor its mouse counterpart, `mouse_behavior_recursive`, appears anywhere in the pinned reference (`docs/engine-reference/godot/modules/ui.md`, `breaking-changes.md`, `current-best-practices.md`), so the 4.5+ API claim is not verified locally (VERSION.md "Knowledge Gap Warning").
  - Art Bible §7.12 (`design/art/art-bible.md:573`) requires that a disabled control look disabled ("dimmed, no rim") and that "its hover always says why". Removing focus does neither.
- **Impact:**
  - Mouse clicks still reach the commit buttons. Server-side refusal stops the mutation, but players get no feedback, which breaks the Art Bible disabled-state contract and the UX promise "disables mutating controls … displays *Finishing current season…*".
  - It also creates an engine-API claim that has not been verified against the pin.
- **Recommended fix:** Specify `BaseButton.disabled = true` on the mutating controls, with a tooltip reason through the existing disabled-hover pattern. Optionally add `mouse_behavior_recursive = MOUSE_BEHAVIOR_DISABLED` on the Drawer root, and keep `focus_behavior_recursive` only for focus. Add both recursive-behaviour properties, with their 4.5 introduction note, to `docs/engine-reference/godot/modules/ui.md` before Story 1.4 / 2.3 rely on them.

#### P1-4 — The Detach "replacement picker at 32 … Cancel aborts with zero state change" contradicts the canonical Detach order

- **Where:** `design/gdd/observer-god-mode.md:51` (Mid-Run Detach step 4), `:154` (Possessed Detach step 4), `:320` (Edge Cases); AC-OG-03 (`:391`, "triggers replacement picker if at 32"); ADR-0017 §1.4 "single canonical 4-step detach sequence".
- **Evidence:** In the canonical sequence, steps 1–3 already change state:
  1. `sync_player()`
  2. `_mark_prior_player(…, false, true)`, which flips `is_player` and appends to `w_meta.prior_player_ids` and `ticker.protected_person_ids` (see `_record_prior_player`, `session_succession.gd:1774-1785`)
  3. the `MoneyLedger` `"detach"` transfer

  The watchlist-capacity prompt only comes at step 4. A modal prompt cannot run inside a single `## Action.` call (ADR-0006), and "Cancel" after step 3 cannot give "zero state change".
- **Impact:** This is not implementable as written. Either Cancel leaves a half-detached session (a body released, a purse moved), or the implementer improvises.
- **Recommended fix:** Move the capacity check before the action. The UI resolves the replacement choice first, then calls `detach_to_observer(replace_pid: String = "")`, which validates capacity **before step 1** and rejects with zero mutation if full and no `replace_pid` was given. Update Rule 2, Rule 8, Edge Cases, AC-OG-03, ADR-0017 §1.4 and the Key Interfaces signature.

### P2 — Moderate

#### P2-1 — New contracts are presented as if they had shipped

- **Where:** GDD #50 `:49`, `:142-146`, `:152`, `:244` and ADR-0017 Key Interfaces `:373-375`.
- **Evidence:**
  - `_mark_prior_player(s, prev_id, false, true)` is described with "`zero_purse: bool = false` defaults to `false`". Shipped is `_mark_prior_player(s, dead_id, clear_containers)` (`session_succession.gd:670`), with **no** `zero_purse` and no default on `clear_containers`. It copies `s.player.linh_thach` into the row (`:679-680`), which is exactly the double-count the GDD guards against.
  - The five-parameter `_promote_heir_purse` is new; shipped has three parameters and hard-coded causes (`:1132`, `:1144-1152`).
  - The `Codex.can_write()` gating on `observer_mode OR sandbox_mode` (Rule 3, `:55`) cannot work on the shipped static `can_write(c: Character, cheated: bool)` (`codex.gd:54`), which has no session context. Sandbox is covered through `cheated`; read-only observer is not.
  - ADR Key Interfaces marks `plan_mirror_only_batch`, `set_person_flag_raw`, the `SectPolitics` mutators and others as `NEW`, but leaves these unmarked.
- **Fix:** Mark these four as **NEW/UPDATED (signature change)** in GDD Rules 2, 3 and 8 and in ADR Key Interfaces. Specify the new `Codex.can_write` signature, for example `can_write(c, cheated, observer_or_sandbox: bool)`, or a session-level wrapper, and list its 5 call sites.

#### P2-2 — The `observer_season_fight_budget` safe range (`2,000–20,000`) breaks the 10x / overlap-window guarantee it is sized for

- **Where:** GDD #50 `:265`; `power-rankings.md:471, 530`; `entities.yaml` `observer_season_fight_budget`.
- **Evidence:** The package's own rate is `0.293 ms/fight` on 8 workers. At that rate, 20,000 fights ≈ 5.9 CPU-s ≈ 730 ms wall, against a 2-tick window of ≈ 270–400 ms at 10x (5.0–7.5 seasons/s). Only about ≤ 7–9k fits.
- **Fix:** Narrow the documented safe range to about `2,000–8,000`, or state that values above about 8k degrade 10x throughput while staying deterministic. Add the bound to Tuning Knobs.

#### P2-3 — Wall-time autosave runs at speed-dependent seasons, and the determinism AC does not cover it

- **Where:** GDD #50 Rule 4 `:64` (autosave every `600 s` wall-time), AC-OG-07 `:395`, AC-OG-25.
- **Evidence:**
  - The season at which an autosave fires depends on the UI speed.
  - The save path drains rating batches (`session_persistence.gd:58-59` `_drain_batch`).
  - `WorldDB.all("people")` and save serialisation flush deferred S2 ages, the same side effect P0-sensitive `set_person_flag_raw` is designed to avoid.
  - AC-OG-07 lists Step, 1x, 4x, 10x, manual pauses, auto-pauses and reload-mid-stride, but not "autosave at different seasons".
- **Fix:** Add to AC-OG-07: the same seed with autosave forced at different seasons (and none) gives a bit-identical `state_hash`.

#### P2-4 — `#51` Formula C header contradicts its own formula on track speed

- **Where:** `design/gdd/npc-agency-and-arcs.md:192`: "wilderness/track `v_wild = 18`".
- **Evidence:** `:197` and `:213` correctly price `"trunk"`/`"road"`/`"track"` at `v_road = 54`, matching `ContinentData.trip_seasons()`, which uses road speed for every non-`lane` route (`continent_data.gd:104-109`; `travel_rules.json` `speed.road = 54`, `wilderness = 18`).
- **Impact:** 394 of the 670 continent routes are `track` (`world_continent.json`). Following the header would price them 3× slower.
- **Fix:** Change `:192` to "wilderness (off-network feeder) `v_wild = 18`; tracks ride `v_road = 54`".

#### P2-5 — The observer Z2 window-button mapping omits shipped windows and is out of date with the shipped button count

- **Where:** `design/ux/observer-and-chronicle.md:90` (Z2 row: "10 mortal window buttons"; observer shows 6 world windows, hides 4) and `design/ux/hud.md:214, 769`.
- **Evidence:** `assets/data/ui_windows.json:83-93` ships **12** built buttons: C, I, R, S, **V Province**, **J Quests**, K, N, P, D, A, **X Codex**. The observer mapping never says what happens to Province (V), Quests (J) or Codex (X). The `104 px` Z2 budget and the "10 buttons fit at 1280×720" arithmetic rest on the old count.
- **Fix:** Classify all 12. Suggested: Province shown (world window), Quests hidden (player-only), Codex shown read-only or hidden, consistent with Rule 3's profile write gate. Then re-check the Z2 pixel budget.

#### P2-6 — The AC-OG-25 ranking-parity reference run is ill-defined

- **Where:** GDD #50 `:413`; `power-rankings.md:538`.
- **Evidence:** It compares Observer top-50 against "a mortal-density reference run". A mortal run has a player, player-only RNG draws and player-driven world effects, so its world diverges from the detached Observer world, and top-50 overlap then measures world divergence, not rating quality.
- **Fix:** Define the reference as the **same detached Observer world and seed** run at `observer_rating_stride = 1`, `season_fight_budget = 60,000`.

### P3 — Minor

1. **Line-citation drift:**
   - `Codex.record_life` is at `session_succession.gd:340`, not `:339` (GDD #50 `:45`, `:311`).
   - `RatingService.apply_batch` is at `rating_service.gd:959`, not `:960` (GDD #50 `:63`, `:274`; ADR Key Interfaces).
   - The ADR-0014 baselines sit at `:387-389`; `87.55 ms` is on `:389` (GDD #51 `:106` cites `:387-388`).
   - ADR-0017 `:374` cites `_promote_heir_purse` causes at `session_succession.gd:1146,1149,1152`; the first is `:1144`.
2. **POSSESSED_SANDBOX compact top bar:** `observer-and-chronicle.md:89` lists a `⛨` badge in Z1, but the 1280×720 sum at `:101` (`1,142 + 44 + 8 = 1,194 px`, "54 px free") leaves it out. If the badge is separate, the free space is ≈ 10 px. State that the badge folds into the `✦` button, or correct the arithmetic.
3. **Ambiguous wording:** "4 Observer Keys Added to the 8-Key `save["frontend"]` Block" (GDD #50 `:102`, `:375`, `:414`) can be read as 12 keys. The ADR-0007 amendment means 4 shipped + 4 observer = 8 (`map_save_coordinator.gd:189-216` and `game_session.gd:712-753` ship 4 today). Reword to "extends the shipped 4-key block to 8 keys".
4. **Transitions table mismatch:** ADR-0017 `:84` lists `MORTAL_PLAY → OBSERVER_GOD` (detach + enable) as a composite transition. The GDD #50 States table (`:165`) lists only `→ POST_DEATH_OBSERVER` and `→ OBSERVER_READONLY`. Add a note on the composite to the GDD table, or drop it from the ADR.
5. **Rankings change column:** With the `snapshot_prev()` guard and stride-4 batches, the leaderboard change column in Observer Mode measures change since the last full batch (about 4 seasons), not "change since last season" (`rating_service.gd:995` comment and `design/ux/rankings.md`). Relabel the column in Observer Mode.
6. **`_pass_world_only_season()` skip list:** GDD #50 Rule 1 (`:33-36`) lists what runs but not what is skipped from `_pass_season()` beyond `_yearly()`. In `game_session.gd:1505-1640` these also do not run: `event_engine.on_season_start`, `_check_secret_realm_transitions`, `market.check_par_manuals_season`, `_ensure_market_and_pavilion`, `GreatProjects.bill_player_access_toggles`, `_MarketAuctions.reconcile_player_refunds`, quests, companions, `beasts.player_season`. All are player-anchored, so skipping them is correct. Listing them prevents an implementer from "helpfully" porting one.

### Scope note (not a finding)

The brief names four upstream GDDs that do not exist on disk: `reincarnation-karma.md`, `endgame-and-victory.md`, `player-character-and-stats.md` and `social-world-chronicle.md`. No live package document references those paths. The real backfill manifest is `production/plans/living-world-observer-god-mode.md` Gate 0.3: `living-world-tick`, `time-and-turn`, `save-load`, `regional-economy-trade`, `achievements`, `codex-karmic-carryover`, `game-concept`, `power-rankings`. I audited that set.

---

## 3. Verification Summary — Invariants Checked and Confirmed Clean

**Session lifecycle and succession (`session_succession.gd`, `game_session.gd`)**

- `_mark_prior_player` calls `_record_prior_player` at `:685` (citation correct). `_record_prior_player` (`:1774`) updates `w_meta.prior_player_ids` and `ticker.protected_person_ids` idempotently.
- The `end_playthrough()` helper set at `:999-1016` is exactly `_ruin_escrowed_abode`, `_clear_ascension_heirlooms`, `_clear_pre_death_map`, `_settle_held_estate_standard`, `_release_dead_player_companions`. `_settle_held_estate_standard` (`:1227`) routes the purse through `_settle_player_purse`, so the post-death `_mark_prior_player(…, false)` copies a zeroed purse and Continue-mode "Keep Watching" is conserved.
- `end_life()`:
  - keeps `life_over = true` and a non-null dead `s.player`;
  - the One-Life branch settles purse, items and companions unconditionally (`:207-210`, `:294-299`);
  - `is_continue` is computed at `:200`;
  - karma award lines are `:346/356/367/381` (correct).
- `pending_blocker()` / `is_life_over()` (`game_session.gd:808-850`) return `none` for `player == null`, `life_over == false`, status `"observer"`.
- `advance_world_only()` exists (`:1788`).
- `_pass_season()` order is auto-resolve (`:1471`) → `season += 1` → `expire_flags` → `end_of_season_cleanup` → `_yearly` → … → `_roll_ratings` (`:1538`) → `ticker.tick` → `tick_manual_leaks` (`:1608`) → `_start_ratings` (`:1636`). This matches GDD Rule 1.
- `_MarketAuctions.auto_resolve_open_auctions(..., player = null)` is null-safe (`market_auctions.gd:474-490`). `RatingService.plan_season` / `worldgen` accept `player == null`.

**`MoneyLedger` conservation (`money_ledger.gd`)**

- `MoneyLedger.new(world, who)`, `transfer` (floors when the player is a side, updates `player_net`), `mint(to, n, cause)`, `burn(from, n, cause)`, `PLAYER = "player"`, the `"money"` / `m_books` table, and `season_check()` (`:477-489`) all match Formula B verbatim.
- `money_in_world()` excludes `is_player` rows. The Detach leg (zero row, then `PLAYER → npc:` transfer) and the Possession leg (`npc: → PLAYER` while `is_player == false`, then flip) both give ΔM = −Δ(−player_net), so `gap_w = 0`, provided P2-1's `zero_purse` is implemented.
- The Formula B worked example recomputes exactly (`gap_w = 0`).

**Ratings pipeline (2-slot, X → X + 2)**

- `_roll_ratings()` shifts and applies every season (`game_session.gd:12874-12881`). The save path persists both slots (`session_persistence.gd:58-59`, `:593-596`), which supports reload-mid-stride.
- `apply_batch` calls `snapshot_prev()` unconditionally today (`rating_service.gd:959-960`), which is the change the spec correctly marks `UPDATED`.
- `plan_batch_mirrors` (`market_auctions.gd:405`) plans T-2 `"m"` mirrors, and they apply at X + 2 before the T auto-resolve.
- `season_fight_budget = 60000` (`combat_rankings.json:3417`).
- `6,000 × 0.293 ms / 8 ≈ 220–250 ms` (arithmetic confirmed).

**Engine primitives and APIs**

- `FoldableContainer` is in the pinned reference (`ui.md:26`).
- Confirmed as existing: `TurnController.resolving` (`turn_controller.gd:55`), `BackgroundCall.finish()` (`background_call.gd:51`), `RngUtils.stable_hash` (`rng_utils.gd:108`), `Ties.set_master` (`ties.gd:596`), `DAO_LU_MIN_AGE = 18.0`, `DAO_LU_VOW_BLOCKS`, `DAO_LU_CELIBATE_ELDER_RANKS` (`ties.gd:28-30`), `TieTick.run(gd, db, season)` (`tie_tick.gd:37`), `TalentPlace.invalidate_place_q` (`talent_place.gd:71`), `SectPolitics.open/close_scripted_war` (`sect_politics.gd:1594/1664`), `MAX_NPC_ITEMS = 64` (`cast_life_engine.gd:27`), `CastLifeEngine.is_player_courting` (`:115`), `BuildGenerator.on_breakthrough` (`build_generator.gd:3867`), `LandQi.stacked_density` (`land_qi.gd:193`), `WorldTicker.npc_death` (`world_ticker.gd:1644`; null-player safe through `MoneyLedger.new(_db, player)`), `_tick_living_era_chronicle` / `w_living_eras`, the S8 order `S8_scripted → S8_cast_life → era → S8_evergreen → S8_natal_sync → S8b_ties` (`world_ticker.gd:1215-1278`), `_has_chronicle_or_biography_event` at `world_ticker_pruning.gd:89`, and the cast/fixed exemption at `:325-329`.
- Every API marked `NEW` (`set_person_flag_raw`, `sim_projection_hash`, `plan_mirror_only_batch`, `effective_base_density`, the `SectPolitics` mutators, `force_cycle`, `npc_run`, `WorldLedgers`, `hydrate_player_from_record`) is correctly absent from `src/`.
- The `WorldDB` put/remove slot logic (`world_db.gd:1663-1773`, `remove()`) never reuses slots, which supports the hash-phase invariance argument.

**Data counts (`assets/data/`)**

- `cast_life_events.json`: `246` featured cast, `154` scenarios, current caps `2/1`.
- `world_continent.json`: `1,494` places, `670` routes (`394` track, `192` road, `48` trunk, `36` lane), `654` route-touched places. `654² × 4 B = 1.63 MiB`.
- `travel_rules.json` speeds: road `54`, wilderness `18`, sea `90`, flight `135/200/290/400`, `travel_speed_floor = 0.25`.
- `ui_hud.json` Friendly band `30..59`.

**Formulas recomputed**

- #50: A (all 12 AC-OG-06 outputs), B, C (stride/mirror schedule example), D (`0.30` / `6.0`).
- #51: A (`≈ 1,287` evals/season), B (max `85`, example `6.0`), C (`2.50 → 3 → 4`; `702 / 54 = 13 → -1`; flight `2.0 → 3`), D (`0.322 / 0.238 / 0.65 / 0.02`), G lifetime (`70 / ~16 ≈ 4.4` closures/season), and the save-budget table sums (`21.65 / 23.46 / 24.52 MiB`).

**Cross-document numerics**

A scan across both GDDs, ADR-0007/0011/0014/0017, `architecture.md`, every `design/ux/*.md`, the plan, the systems index and the amended upstream GDDs found **zero drift** for `observer_season_fight_budget (6,000)`, `observer_rating_stride (4)`, `max_coloc_shortlist (16)`, `arc_target (70)`, `observer_replay_cap (32)`, `npc_agency_keep_years (10)`, `observer_autosave_interval_sec (600)`, `demote_idle_seasons (80)`, `escape_floor (-0.30)` and `fatal_cap (0.65)`. `entities.yaml` matches every `#50`/`#51` cap and knob. Its achievements `E_base` predicate includes `sandbox_mode` and `observer_mode`.

**Traceability**

- All 43 ACs (`AC-OG-01..26`, `AC-NA-01..17`) appear in the plan's traceability matrix.
- ADR-0017 is `Proposed`.
- `systems-index.md` registers `#50`/`#51` as Designed.

**Save compatibility**

- `SAVE_VERSION = 3` holds; every new state is optional or additive.
- The legacy default `MORTAL_PLAY` is specified (AC-OG-17).
- The shipped frontend validators are 4-key today (`game_session.gd:712-753`, `map_save_coordinator.gd:189-216`); the ADR-0007 amendment correctly schedules both for 8 keys.

**UX against Art Bible and shipped layout**

- `map_screen.gd:14557` (`alert_row offset_top = BAR_TOP + _bar_h + alert_row_gap = 16 + 56 + 6 = 78`) and `:9074` (`cartouche_overhang + 6` → 90 px fallback) are cited correctly. `BAR_TOP = 16.0` (`:338`), `top_bar_height = 56` (`:339`, `:2837`).
- The Art Bible §7.17 ban on raw Unicode glyphs is honoured through the 128×128 `badge_*` / `seal_*` / `medal_*` registry with the `PlaceholderArt` fallback. The §7.12 double focus ring and the 3-flashes/s ceiling (UX uses ≤ 2/s) are respected.
- The new hotkeys `O`, `L`, `G`, `]` and `.` do not collide with the shipped letter hotkeys (`ui_windows.json`) or the `Ctrl+L` load binding (`map_screen.gd:11248`).
- The Esc ladder is synced verbatim between `hud.md:844-855` and UX §2.4.
- The null-player GameQuery hazard (`game_query.gd:1982` `s.player.id`) is explicitly covered by ADR-0017 Story 1.0.
