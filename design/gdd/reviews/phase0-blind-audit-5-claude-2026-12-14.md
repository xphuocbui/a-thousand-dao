# Phase 0 Blind Audit #5 — Systems #50 (Observer & God Mode) & #51 (All-Agent NPC Agency & Emergent Arcs)

> **Reviewer**: Claude (Opus 5.5), independent cold-eyes review sub-agent
> **Date**: 2026-12-14
> **Method**: Live files on disk only. Nothing under `design/gdd/reviews/` or `production/session-state/` was read, and no git history was inspected. Every code claim was cross-checked by `grep`/`sed` against `src/`, `assets/data/`, and the pinned Godot 4.7 engine reference.
> **Scope**: `observer-god-mode.md`, `npc-agency-and-arcs.md`, ADR-0017 (Proposed), ADR-0007/0011/0014 2026-12-14 amendments, `architecture.md`, `observer-and-chronicle.md` + synced UX specs (hud.md Esc ladder spot-checked), `living-world-observer-god-mode.md`, `entities.yaml` #50/#51 block, `systems-index.md`, and the amended upstream GDDs (power-rankings Formula J and save-load AC-SL-26 spot-checked).

---

## 1. Executive Verdict

**CONDITIONAL (scoped to the audited coverage; see §4)**: ready to accept ADR-0017 once P1-1 and P1-2 are fixed in the docs. Both are Possession/Detach record-handoff gaps: the shipped heir-succession path handles this state and the new possession path does not. I found no P0. The money-conservation, determinism, rating-pipeline, save-compatibility, layout-arithmetic, and engine-API claims all held up against live code.

| P0 | P1 | P2 | P3 | Total |
|---:|---:|---:|---:|---:|
| 0 | 2 | 3 | 5 | **10** |

---

## 2. Findings

### P1 — Must Fix Before Implementation

#### P1-1 — The 19-key `sync_player()` allowlist silently drops world-owned NPC keys (`abode_grade`, `abode_unpaid`) across Possess → Detach

- **Where:** `design/gdd/observer-god-mode.md:146` (Rule 8, "Explicit 19-Key Allowlist Carry-Forward"); `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:392` (Key Interfaces, `sync_player` contract); `production/plans/living-world-observer-god-mode.md:124` (Story 1.0); AC-OG-14 (`observer-god-mode.md`, Acceptance Criteria).
- **Live-code evidence:**
  - The shipped `GameSession.sync_player()` (`src/gameplay/session/game_session.gd:641-692`) **replaces** the people row with `player.to_dict()`. It explicitly carries forward only `death_year`, `cast_key`, `thien_xu_heat`, `thien_xu_heat_last_decay_year`, `clan_id`, `former_sect_id`, `marital_status`, `late_spouse`, and `late_dao_lu` (L663-689).
  - The NPC Cave Abode aggregate writes `abode_grade` and `abode_unpaid` **directly onto living NPC people records** (`src/gameplay/world/cave_abode.gd:645, 649, 718, 722, 775`). It skips `is_player` records (`cave_abode.gd:636-639`), and `Character.to_dict()` emits neither key (verified: no matches in `src/gameplay/character/character.gd`).
  - Neither key is in the 19-key allowlist. No document in the package mentions either key (`grep abode_grade|abode_unpaid` → 0 hits across the #50/#51 GDDs, ADR-0017, and the master plan).
  - The docs also never say whether the 19-key allowlist **replaces** the shipped explicit carry-forwards (L663-689) or **adds to** them. Several of those (`thien_xu_heat*`, `clan_id`, `death_year`) are not in the 19-key list either.
- **Impact:** Possessing an NPC that owns an upgraded cave abode, then detaching, resets the abode to `abode_grade = 1` and wipes its `abode_unpaid` arrears: `cave_abode.gd:642-649` re-defaults absent keys. This is silent world-state corruption in Possession/Detach, a flow designed to be "side-effect-free". If an implementer reads "copies forward ONLY when `k` is in the allowlist" as replacing L663-689, `thien_xu_heat` and `clan_id` are lost as well. AC-OG-14's fixture lists exactly the 19 keys, so it cannot catch this.
- **Recommended fix:**
  1. Restate the contract as: shipped explicit carry-forwards (L663-689) are **kept verbatim**, **plus** the allowlist.
  2. Add `abode_grade` and `abode_unpaid` to the allowlist (it becomes 21 keys). Better, define the allowlist as "every key written onto NPC `people` records by world-side modules that `Character.to_dict()` (player branch) never emits", and back it with a unit test that scans NPC records from a 1,200-season soak for keys outside `to_dict()` ∪ allowlist.
  3. Extend AC-OG-14's fixture with an NPC holding `abode_grade = 3`, `abode_unpaid = 2`, `thien_xu_heat > 0`, and `clan_id`, and assert all four survive Possess → Action → Detach.
  4. Sync the 19 → N count in ADR-0017:392, the plan, and the GDD.

#### P1-2 — Possession hydration omits the shipped natal-treasure state conversion, so a possessed host loses its natal multiplier

- **Where:** `observer-god-mode.md:145` ("`hydrate_player_from_record` performing **ONLY** `Character.from_dict(rec.duplicate(true))`, `new_p.is_player = true`, `new_p.alive = true`") and `:152` (the "5 shipped `succeed_heir()` lifecycle init steps"); `ADR-0017:382, 402`; Formula B Possession leg (`observer-god-mode.md:249`).
- **Live-code evidence:**
  - Shipped `SessionSuccession.succeed_heir()` (`src/gameplay/session/session_succession.gd:758-783`) converts NPC-style lazy natal state into player-style ticked state. It sets `new_p.natal_seasons = BuildGenerator.natal_seasons_eff(heir_rec, s.season_index())` (or `base_s` if paused), validates the natal item's owner/kind/equipped state, then zeroes `natal_base_seasons` / `natal_anchor_season` on both `new_p` and the record.
  - `BuildGenerator.natal_seasons_eff()` (`src/gameplay/build/build_generator.gd:3147-3182`) returns **`ticked` (`natal_seasons`) for players**, but `base_s + (now - anchor)` for NPCs.
  - NPC natal state is lazy: on bonding, `c.natal_seasons = 0` and progress lives in `natal_base_seasons` + `natal_anchor_season` (`build_generator.gd:3294-3310`; pause/resume at 3360-3370). `Character.from_dict()` therefore hydrates `natal_seasons` from the record's stored `0` (`character.gd:1534-1546`), not the effective value.
  - The "5 lifecycle steps" listed in the GDD (home_id fallback, MapKnowledge, residence/market, starter diagram/Đạo Đồ, transient reset) do not include this conversion. A grep for `natal` across ADR-0017 §1.4 / Key Interfaces and plan Story 2.2 finds no mention either.
- **Impact:** Every Core Formation+ NPC with a natal treasure becomes a player with `natal_seasons == 0`. `natal_mult()` collapses to `1.0` the moment the player possesses them, so the host is visibly weaker than the NPC they were, for the whole possession. On Detach, the stale NPC `natal_anchor_season` is written back, so the NPC lazy formula keeps counting through the possessed span and largely recovers. The loss is therefore concentrated in `POSSESSED_SANDBOX` play, and any nourishment ticked into `natal_seasons` while possessed is discarded at Detach. The same gap covers shipped `succeed_heir` per-life resets the GDD does not mention (`ever_joined_sect`, `breakthrough_ages`, `player_milestones`, `_set_start_stage_this_life`). These are less critical because achievements are gated in sandbox mode.
- **Recommended fix:**
  - Extract `succeed_heir` L758-783 into a shared `SessionSuccession._hydrate_natal_from_record(s, new_p, rec)` helper, and list it as an explicit 6th lifecycle step in GDD Rule 8, ADR-0017 §1.4 and Key Interfaces, and plan Story 2.2.
  - Specify the inverse for Detach step 1 (before `_mark_prior_player`): write `natal_base_seasons = natal_seasons`, `natal_anchor_season = s.season_index()` so the NPC lazy formula resumes exactly.
  - Add both to AC-OG-14: a natal-bearing NPC has an identical `BuildGenerator.natal_mult()` before possession, during possession, and after Detach.

### P2 — Moderate / High-ROI Polish

#### P2-1 — The Auto-Pause catalog cites two "Shipped" emitters that are a pruning allowlist, not emitters (`realm_breakthrough`, `sect_founded`)

- **Where:** `observer-god-mode.md:92` (key 3), `:94` (key 5), `:97` (key 8); mirrored in ADR-0017 Decision 3.4 and the plan §3 trigger table.
- **Evidence:**
  - `world_ticker_pruning.gd:377` (`"realm_breakthrough"`) and `:380` (`"sect_founded"`) are entries in the **S11 retention type list** inside `_has_chronicle_or_biography_event()`, not `log_event` calls.
  - `grep '"realm_breakthrough"' src assets/data` finds **only** that list line, so nothing emits this type.
  - `"sect_founded"` is emitted only by `world_generator.gd:202`, which runs during pre-Y1200 worldgen history, never at runtime.
  - All other cited shipped types do exist. 47 line references were checked; most are exact, and the rest point 1–3 lines above the type literal at the `log_event(` call.
- **Impact:** Trigger-matching tests written against these "shipped" types can never fire. A reader may assume that runtime realm breakthroughs or sect foundings are covered by them when they are not (`tick_breakthrough` and `sect_founded_new` are the real runtime types).
- **Fix:** Reclassify both as "retention-list only / worldgen-only (never fires at runtime)", or drop them from the match lists. Keep `tick_breakthrough` and `sect_founded_new` as the runtime sources.

#### P2-2 — Scripted `breakthrough` events carry no `realm_index`, so trigger keys 3 and 8 can never match them

- **Where:** `observer-god-mode.md:92, 97` (filters `int(data.get("realm_index", -1)) >= 4` and `>= 1`).
- **Evidence:**
  - The event type is the authored `chronicle.kind` (`scripted_world_events.gd:1869`: `var kind: String = _str(chron, "kind", "scripted_world_event")`), so 197 scripted events are typed `breakthrough`, the same type as the ticker's.
  - `ScriptedWorldEvents` logs via `db.log_event(..., kind, ..., data)` (`scripted_world_events.gd:1912`). The `data` dict it builds (L1874-1911) holds `id`, place refs, `ripples`, `geopolitics`, `world_eras`, and `legacy` fields, but never `realm_index`.
  - `world_scripted_events.json` has 197 `kind: "breakthrough"` entries and **0** `realm_index` occurrences.
  - The realm mutation path (`scripted_world_events.gd:718-731`) sets `prec["realm_index"]` on the person, not on the event.
- **Impact:** Scripted breakthroughs of watched NPCs, or of Hóa Thần+, silently never auto-pause. AC-OG-08's 13-key coalescing test passes only because it uses ticker events.
- **Fix:** Have `_log_scripted` copy the post-mutation `realm_index` of the primary actor into `data.realm_index`. Story 1.3 owns this, and it can be declared as a NEW emit field in the catalog table. Alternatively, resolve the realm from the event's `people[0]` record at match time.

#### P2-3 — The replay snapshot payload (`build_a`/`build_b`) is under-specified and its "~2–4 KiB" size is unmeasured

- **Where:** `observer-god-mode.md:113-114` (Rule 6, descriptor schema "compiled via `FighterCompiler` … ~2–4 KiB per duel"); `npc-agency-and-arcs.md:101` (save-budget row `w_observer_state` 0.16 MiB, which assumes "~3–4 KiB snapshot each").
- **Evidence:**
  - ADR-0017 §4 (L240-245) types `build_a`/`build_b` as `Dictionary` and caps the 32 + 8 ring at `< 160 KiB`. But both it and the GDD say the snapshots come "from `FighterCompiler`", naming no producer function, and the only compiled output of `FighterCompiler` is a `FighterProfile` `RefCounted` (`fighter_compiler.gd:53, 102`), which is not JSON-serialisable.
  - The serialisable pre-compile input that ratings use is `FighterCompiler.character_build_file(c, gd, db, sheet, [], {"for_ranking": true})`, plus `Diagrams.panel_payload(...)` merged into `bf["diagram"]` (`rating_service.gd:628-631`). Building it needs a live `Character` and `StatSheet.build_combat(...)` (`rating_service.gd:1308-1316`).
  - No measurement of that dict's JSON size is cited anywhere in the package.
- **Impact:**
  - If implementers store the `FighterProfile`, saves break: the object cannot be serialised.
  - If the build-file dict exceeds ~4 KiB (arts, mods, diagram payload, items), 40 descriptors can exceed the 0.16 MiB row, eating into the `<= 25 MiB` gate margin, which is only 1.54 MiB at Y1400.
  - Per-duel capture inside the tick also needs a `Character` + `StatSheet.build_combat` per watched fighter. Its cost is uncounted against `S8.3 <= 15 ms`.
- **Fix:**
  - Specify `build_a/b := FighterCompiler.character_build_file(...)` + diagram payload (JSON dict), replayed via `FighterCompiler.from_build_file()` / `FightBackend.compile_build_file()`.
  - Add a Story 1.3 measurement (p50/p95 bytes per descriptor at Y1200 and Y1400) with a hard per-descriptor cap (for example `observer_replay_bytes_max`).
  - Budget capture time under the watched-duel path in the profiler.

### P3 — Minor / Recommendations

- **P3-1 — The rationale for the allowlist misstates `to_dict()` behaviour.** `observer-god-mode.md:146` says `Character.to_dict()` "omits empty/zero … `sealing_exhaustion_seasons`, `traits`, `tie_rows`". But the **player** branch always emits all three (`character.gd:359, 361, 370`); omission-when-empty applies only to the NPC branch. The real hazard during `sync_player()` is the player branch's *conditionally* emitted keys (`dao_do_masteries`, `canonical_dao`, `dao_facet`, `former_sect_id`, … `character.gd:455-486`). Correct the example list. The contract itself is unaffected.
- **P3-2 — The RNG for `TribulationRunner.npc_run` is under-specified.** ADR-0017 Key Interfaces declares `npc_run(db, gd, pid, rng: RandomNumberGenerator)`, while GDD Rule 7 requires "zero `session.rng` draws" via keyed strings. State that callers must pass `RngUtils.keyed_rng("divine_trib:%d:%d:%d:%s" % [seed, abs_season, intervention_count, pid])` (`rng_utils.gd:130`). Also restate that `npc_run` (a full `CombatService` path, cf. `tribulation_runner.gd:39`) is between-tick only and never called inside `WorldTicker.tick()` (ADR-0014).
- **P3-3 — Line citations point at call starts, not literals.** Many catalog citations name the `log_event(` call line, 1–3 lines above the type literal: `world_ticker.gd:1025`→`1026`, `:796`→`799`; `sect_politics.gd:1905`→`1908`, `2394/2445/2501`→`2397/2448/2504`; `ties.gd:833/881`→`836/884`; `event_resolver.gd:2909`→`2912`; `session_succession.gd:261`→`264`. They are harmless for humans, but any doc-lint keyed on exact `file:line` + literal will fail. Either note "call site" or cite the literal line.
- **P3-4 — The "10x" label overstates relative speed.** It delivers 5.0–7.5 seasons/s against 0.83 at `1x`, i.e. ×6–9. AC-OG-25's floor of `>= 4.5` seasons/s is ×5.4. Consider a tooltip showing actual seasons/s, or relabel it as "Max". This is a UX honesty nit; ADR-0014 §4 already says "honest throughput".
- **P3-5 — The stride knob is described inconsistently.** `observer-god-mode.md:270` documents `observer_rating_stride` as a data knob with range `1–12`, while `ADR-0014` 2026-12-14 §4 calls it a "fixed constant". Align them on "data knob, default 4, clamp 1–12, changed only between saves".

---

## 3. Verification Summary — Invariants Checked and Confirmed Clean

| Area | Claim | Live evidence | Result |
|---|---|---|---|
| Save compat | `SAVE_VERSION = 3`, read set `[3]` | `game_session.gd:25,28`; `session_persistence.gd:6-7` | ✅ |
| Rating persistence | `_rating_prev` / `_rating_batch` persisted as `rating_pending` / `rating_current`; load restarts `_start_ratings()` when current is empty (the ADR-0014 reload-mid-stride guard is needed and correctly targeted) | `session_persistence.gd:58-59, 591-598` | ✅ |
| Rating pipeline | Shipped `_roll_ratings()` shift + apply gives X→X+2; `_start_ratings` guard at L12830; `apply_batch` @959 calls `snapshot_prev()` unconditionally (so the proposed guard is a real, correctly located change); mirrors applied via `_MarketAuctions.apply_batch_mirrors` | `game_session.gd:12829-12882`; `rating_service.gd:959-993`; `market_auctions.gd:404-412` | ✅ |
| Auction timing | Shipped `_pass_season` auto-resolves `"open"` auctions **before** `season += 1` at `s_abs = season_index()`, so a batch planned at X applies at X+2 before the X+2 end-of-season clearing | `game_session.gd:1469-1490` | ✅ |
| World-only season order | expire_flags → end_of_season_cleanup → `_roll_ratings` → `ticker.tick` → `tick_manual_leaks` (LEAK_WORLD_RECORD) → `_start_ratings`; skip list matches the player-anchored hooks in L1490-1652 | `game_session.gd:1490-1652` | ✅ |
| Money conservation | `transfer`/`mint`/`burn` book `player_net` only when the player is a side; `money_in_world` excludes `is_player` purses; Detach (flip `is_player=false`, then `PLAYER→npc:` transfer) and Possess (`npc:→PLAYER` + fractional → `pool:`/burn) both give `gap_w = 0`; Formula B worked example re-derived (`144,499.25`, `gap_w = 0`) | `money_ledger.gd:56-95, 261-311, 396-454, 475-489` | ✅ |
| Purse-dirty hazard | `_note_person` clears `_purse_dirty[sl] = 0` without flush, so the mandatory `sync_purse` pre-write is justified | `world_db.gd:1676-1698, 210-221` | ✅ |
| Player index | `put()` re-points `_player_id` on `is_player` writes, so the post-`sync_player()` assertion `player_id() == pid` is sound | `world_db.gd:1727-1731, 1881-1902` | ✅ |
| Succession refs | `_mark_prior_player` 3-arg @670 (`sync_purse` first, `_record_prior_player` @685); `_record_prior_player` @1774; `_promote_heir_purse` 3-arg @1132; `end_playthrough` cleanup set @999-1016; `advance_world_only` @1788; `end_life` `is_continue` @200, `record_life` @340, karma @346/367, `ASCENSION_KARMA_BONUS` @11; One-Life `_settle_player_purse` zeroes the purse in every branch | `session_succession.gd` | ✅ |
| Codex / karma gates | `Codex.can_write` 2-arg @54; 4 direct call sites (`codex.gd:62,73`; `refinery.gd:1812`; `talismans.gd:1631`) + 6 forwarding sites all exist; `fresh_achievement_karma` returns `{karma:0,…}` @75-86 | `codex.gd`, `karmic_rules.gd`, `refinery.gd`, `talismans.gd`, `beast_keeper.gd:671`, `insect_colony_keeper.gd:449`, `game_session.gd:13154` | ✅ |
| Domain APIs | `Ties.set_master(gd,db,disciple,master,season)` @596; `DAO_LU_*` constants @28-38; `PINNED` includes `kin`/`companion`; `TieTick.run(gd,db,season)` @37; `WorldTicker.npc_death` @1644; `MAX_NPC_ITEMS = 64`; `EvergreenWorldCycles.tick_season` year gate @280, `_min_start_year` @199, `_prune_expired_active_cycles` @2547; `SectPolitics.set_diplomatic_state/open_scripted_war/close_scripted_war` @1524/1594/1664; `TalentPlace.invalidate_place_q` @71, `root_factor` @225; `LandQi.stacked_density` @193; `ContinentData.trip_seasons` @104; `RngUtils.stable_hash/keyed_rng` @108/130; `CastLifeEngine.is_player_courting` @115 | live `src/` | ✅ |
| Tick order | S8 cast_life → evergreen → `S8_natal_sync` → `S8b_ties` (`TieTick.run`) → S11; `news_keep_years` @1313; pruning cast exemption @328-329; `_has_chronicle_or_biography_event` @89 (`data.tier`/`data.id` exemption confirmed) | `world_ticker.gd:1219-1324`; `world_ticker_pruning.gd` | ✅ |
| Event catalog | All 40+ cited shipped ticker/sect/evergreen/era event types exist with the cited filters (`realm_index` present on `tick_breakthrough`). Scripted types (`breakthrough` 197, `omen` 147, `crisis` 117, `tournament` 29, `duel` 21, `war` 9) are emitted as `chronicle.kind` via `scripted_world_events.gd:1869, 1912`. Exceptions: P2-1 and P2-2 | grep of all emitters + `world_scripted_events.json` | ✅ (2 exceptions) |
| Data counts | `featured_cast` 246; history people 2,014 / events 1,011 / sects 50 + 11 fallen / legendary 34; places 1,494; route endpoints 654; routes 670 (36 lanes, 48 trunk, 192 road, 394 track); speeds road 54 / wild 18 / sea 90 / flight 135-200-290-400; Friendly band 30 | `assets/data/*.json` | ✅ |
| Formula arithmetic | `#50` A (AC-OG-06 table), B, C example, D; `#51` A (1,287 evals, phase example), B (85 max, 6.0 example), C (examples, 1.63 MiB / 42.57 MiB), D (0.322 / 0.65 / 0.02), E (demotion example), G (~4–5 closures/season); save-budget column sums (21.65 / 22.50 / 22.94 / 23.46 / 24.52 MiB) | recomputed | ✅ |
| Perf baselines | ADR-0014 measured 87.55 / 110.03 / 149.84 ms present at L387-389 | ADR-0014 | ✅ |
| Godot 4.7 API | `FoldableContainer` (4.5+), `Control.focus_behavior_recursive` / `mouse_behavior_recursive` enums, AccessKit; `focus_behavior_recursive` does not block mouse (the docs correctly pair it with `BaseButton.disabled`) | `docs/engine-reference/godot/modules/ui.md:26-30, 63-111` | ✅ |
| UX layout | All 8 pixel-budget rows re-derived (786 / 1,194 / 917 / 404 / 808 / 948 / 1,588 / 792 px; pill x = 594..834; modal x = 370..910); `map_screen.gd:14557, 14567, 9074, 8922-8925` match; `ui_hud.json` `top_bar_height 56`, `alert_row_gap 6`, `cartouche_overhang 12`, `edge_margin 16`; `ui_windows.json` 12 hotkeys + `compact_width 1500` + `outliner_pins_max 12` | live files | ✅ |
| Hotkeys | New Observer keys (`O`, `L`, `G`, `]`, `.`, `1/2/3`, `Space`) do not collide with greybox map bindings (`F/B/E/M/T`, `Ctrl+S/L`, zoom keys); FightScreen/centre-window uses of `1/2/3/./L` are covered by the stated modal/FightScreen suppression | `map_screen.gd`, `fight_screen.gd`, `centre_window.gd` | ✅ |
| Esc ladder | `observer-and-chronicle.md` §2.4 and `hud.md:843-856` are verbatim-synced | docs | ✅ |
| Frontend block | Two shipped validators exist (`GameSession.validate_frontend_block` @718-757, `MapSaveCoordinator.parse_frontend_block` @189); ADR-0007 amendment updates both; 13 + 2 sub-keys consistent across GDD, ADR-0007, and ADR-0017 | live code + docs | ✅ |
| Traceability (ID / signature / term level) | `AC-OG-01..26` and `AC-NA-01..17` present in GDDs, ADR-0017, and the plan (26/17 each); API signatures (`possess_npc`, `enter_observer_mode`, `detach_to_observer`, `seed_arc_for`, `force_cycle`, `plan_mirror_only_batch`, `set_person_flag_raw`, `biography`, `world_ledgers`, `observer_step`) consistent across the package; all 13 trigger keys present in the #50 GDD, ADR-0017, ADR-0007, ADR-0011, the UX spec, and the plan, with no stray variant keys; the 5 session-mode names, `"observer"` status, the 4 observer frontend keys, and `sandbox_latched` used consistently in save-load, codex-karmic-carryover, time-and-turn, power-rankings, achievements, regional-economy, ADR-0011, and `architecture.md`; S8 → S8.3 → `S8_natal_sync` → S8b ordering identical in living-world-tick, time-and-turn, ADR-0014, ADR-0017, and `architecture.md`; `entities.yaml` knob values match the GDDs. **This is a term/ID sweep, not a full semantic read of every AC body** | grep across package | ✅ (scoped) |
| Art Bible palette | All 13 hex tokens in `observer-and-chronicle.md` (e.g. `#C9A25A` brass, `#84191B` cinnabar, `#E8D9B5` parchment) exist in `art-bible.md`; §7.12 disabled-with-reason hover and double focus ring are the cited contracts | grep | ✅ |
| #51 ACs | AC-NA-01..17 read: each has GIVEN/WHEN/THEN with numeric thresholds (AC-NA-09 values re-derived from Formula D; AC-NA-11 matches `provenance_retain`) | `npc-agency-and-arcs.md:462-480` | ✅ |
| Null-player audit | ADR-0017 §1.3 already enumerates the real crash sites (`game_query.gd:1982` `s.player.id`; `session_persistence.gd:594-606` load summary; `sheet()`; `_start_ratings`); `WorldTicker` keys off `player_id` with no `player.` dereferences | `game_query.gd`, `session_persistence.gd`, `world_ticker.gd` | ✅ |

**Note:** `assets/data/observer_mode.json`, `npc_agency.json` and `npc_emergent_arcs.json` do not exist yet. This is expected at Phase 0; the plan creates them in Stories 1.1, 3.1 and 4.1.

---

## 4. Not Audited / Partially Audited

The verdict covers only what is listed in §3 and the findings. These parts of the package were swept by grep for terms, IDs and signatures, or were not read. A clean result here is **not** a pass:

- **ADR-0017**: read fully only for the headings, §1.3 (L105-110), §4 (L238-250) and Key Interfaces (L395-470). The rest of the §§1–6 body was term-swept only.
- **ADR-0011 amendment body** and **`architecture.md` body**: term-swept only (mode names, S8.3 ordering, `sandbox_latched`). Their save-schema and module-map prose was not read line by line.
- **Upstream GDD amendment blocks** (living-world-tick, power-rankings, time-and-turn, save-load, regional-economy-trade, achievements, codex-karmic-carryover, game-concept): grep-swept for consistency. Only power-rankings Formula J and save-load AC-SL-26 were read in full.
- **`systems-index.md`**: the #50/#51 rows were not checked against the GDD headers.
- **Synced UX docs**: `hud.md` Esc ladder (L838-856) was read. The other 7 synced UX docs were grep-checked only.
- **`observer-and-chronicle.md`**: §2.4 and L55-114 / L255-282 were read. Surfaces 1 and 3–8 and §8 were not read in full.
- **Art Bible**: §7.12 and the hex-token check were done. §4, §7.11 and §7.17 were not read against the UX spec.
- **`#50` GDD**: L330-392 (between Detailed Rules and Tuning Knobs) was not read in full.
- **Plan** (`living-world-observer-god-mode.md`): headings, L124, and AC-ID presence only. Story bodies and the AC → story matrix were not audited.
- **AC bodies**: the AC-NA-01..17 bodies were read. The AC-OG-01..26 bodies were checked for ID presence and for the specific claims cited in the findings (AC-OG-08, AC-OG-14), not each for testability.

A later audit should cover these before ADR-0017 is marked Accepted.
