# Phase 0 Blind Cold-Eyes Audit — Living World (`#50` / `#51` / UX / `ADR-0017` / Master Plan)

- **Reviewer:** Claude Opus 5.5 (high), independent blind review sub-agent
- **Date:** 2026-12-14
- **Blindness:** I did not open, read or list anything under `design/gdd/reviews/` or `production/session-state/`, and I ran no `git log` / `git diff` / `git show`. Every finding comes from the current documents checked against the live code (`src/`), data (`assets/data/`), tests (`tests/`) and `design/art/art-bible.md`.
  - *Disclosure:* one early recursive `grep -l PackedInt16Array design docs production` printed some file **names** under `design/gdd/reviews/` incidentally. I opened none of them, and P1-4 rests only on the evidence cited below.
- **Method:** I read the Core Rules, Formulas, Edge Cases and ACs of both GDDs in full. I read ADR-0017 Decisions 1–6. I read the UX spec's layout, input, drawer and modal sections, and the master plan's §1–§3. For the other files I grepped the 2026-12-14 amendments. Each code claim below was checked by opening the cited function. I ran `bash .agents/scripts/registry.sh validate` (result: `duplicate 0 / tr_unknown 0 / path_missing 0 / status 0 / layout 0`, 750 entities).

## Executive Summary

| Track | Scope | Verdict | P0 | P1 | P2 | P3 |
|---|---|---|---:|---:|---:|---:|
| **1** | GDD `#50` Observer & God Mode | **CONCERNS / NEEDS REVISION** | 0 | 3 | 1 | 4 |
| **2** | GDD `#51` All-Agent NPC Agency & Arcs | **CONCERNS / NEEDS REVISION** | 0 | 2 | 2 | 2 |
| **3** | UX specs (`observer-and-chronicle.md` + HUD/sheet/person/province/fight sections) | **PASS / APPROVED** | 0 | 0 | 0 | 2 |
| **4** | `ADR-0017`, ADR-0007/0011/0014 amendments, `architecture.md`, Master Plan | **CONCERNS / NEEDS REVISION** | 0 | 1 | 3 | 1 |
| **5** | Cross-doc consistency, upstream GDDs, registry, systems index | **CONCERNS / NEEDS REVISION** | 0 | 1 | 1 | 0 |
| **Total** | | | **0** | **7** | **7** | **9** |

**P0: 0 | P1: 7 | P2: 7 | P3: 9 (Total: 23)**

**What holds up well (verified, not assumed):**
- **AC traceability:** `AC-OG-01..26` and `AC-NA-01..17` (43 ACs) appear 1:1 in the GDDs, the ADR-0017 table and the plan's §8 matrix.
- **Code references:**
  - The `MoneyLedger` equation (`money_ledger.gd:477-489`) and `PLAYER = "player"`.
  - Whole-stone flooring whenever the player is a side (`money_ledger.gd:72`, `:265`, `:297`).
  - `_mark_prior_player` → `_record_prior_player` at `session_succession.gd:685`, and the `end_life()` Continue hold at `:203-206`.
  - `_promote_heir_purse` at `:1132-1152` and `advance_world_only` at `:1788`.
  - `Ties.set_master(gd, db, disciple_id, master_id, season)` at `ties.gd:596`.
  - `DAO_LU_MIN_AGE = 18.0`, `DAO_LU_VOW_BLOCKS`, and the 7 `DAO_LU_CELIBATE_ELDER_RANKS` (+ `chan_truyen` / `chap_su` = 9).
  - `MAX_NPC_ITEMS = 64`, `TalentPlace.invalidate_place_q`, `talent_place.gd:6` (`max(q_i, 0.1)`) and `world_ticker_pruning.gd:89-111`.
  - The S8 → natal-sync → S8b ordering in `world_ticker.gd:1197-1274` (there is room to insert S8.3 before the natal-sync block).
- **Data counts:** 246 featured cast and 154 scenarios. 1,011 events, 50 + 11 sects, 34 legendary items and 2,014 people. 1,494 places and 670 routes touching exactly 654 places. Flight speeds 135/200/290/400 and road/wild 54/18 (`travel-map.md`). `friendly` = 30 in `ui_hud.json`.
- **Formula arithmetic:** AC-OG-06, AC-OG-13, Formula D (both `#50` and `#51`), the `#51` B/E/F/H ranges and every worked example recompute exactly.
- **UX layout math:** All 8 rows of the 1280×720 / 1920×1080 budget table recompute exactly (790/458, 1,194/54, 914/334, 404/844, 808/440 and 948/300, 1,588/300, banner 691/780, modal x = 370..910 / 690..1230).
- **Art Bible contrast:** bone on cinnabar 7.03:1, ink on parchment 10.72 / 9.45:1, bone on rosewood 11.97 / 9.69:1, and brass on parchment 1.62:1 (correctly banned).

---

## Detailed Findings

### P0 (Blocker)

None.

### P1 (Must-Fix before Phase 1 coding)

#### P1-1 — Detach `copy_purse := false` contradicts itself; one reading duplicates the whole purse (Track 1; also ADR-0017, plan)

**Where:**
- `design/gdd/observer-god-mode.md:44`, `:146`, `:236`
- `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md:114`, `:125`
- `production/plans/living-world-observer-god-mode.md:25`

**The text says two different things.** Step 2 "sets `old_rec["linh_thach"] = 0.0` … via `_mark_prior_player(s, prev_id, false, copy_purse := false)` (… so it does **not** overwrite `old_rec["linh_thach"]` with `0` or duplicate `player_lt`)". ADR:114 gives the reason as "so it does NOT overwrite `old_rec["linh_thach"]` with post-transfer `0`". At step 2 the transfer has not happened yet, so that reason does not hold. The text never says whether `copy_purse = false` means *write 0.0* or *skip the purse write*.

**Code facts:**
- Step 1 `sync_player()` rebuilds the row from `player.to_dict()`, which includes `"linh_thach": linh_thach` (`character.gd:390`; `sync_player` stores the rebuilt row with `db.put("people", rec)` at `game_session.gd:688`). After step 1 the record therefore holds `player_lt`.
- Shipped `_mark_prior_player` then copies `s.player.linh_thach` into the record (`session_succession.gd:679-680`).

**What goes wrong.** If `copy_purse = false` is read as "skip the purse write", the record keeps `player_lt` from step 1. It joins `M` once `is_player = false` (`money_ledger.gd:424`, `:444`). Step 3's `transfer(PLAYER, "npc:"…, player_lt)` then credits it again. The record ends at `2·player_lt`, the player at `0`, and `gap = +player_lt`. The "zero" reading is correct, but it is written as a side remark while the stated reason points the other way.

**Fix:**
- State the contract once, in imperative form: "`_mark_prior_player(..., zero_purse = true)` MUST set `old_rec["linh_thach"] = 0.0` (never copy the player purse); the subsequent `"detach"` transfer is the only credit."
- Delete the "does not overwrite with 0" wording in all six places.
- Add a unit test to AC-OG-03/14 that fails when the parameter is a no-op.

#### P1-2 — Formula B's "intervention conservation window" mixes a window-scoped `M_start` with season-cumulative books (Track 1; also ADR-0017 §2.4)

**Where:**
- `observer-god-mode.md:218`, `:232`
- `adr-0017…md:159`
- AC-OG-10 (`observer-god-mode.md:386`)

**What the spec says.** `M_start = money_in_world()` before the op, then assert `gap = (M_now − M_start) − (Σminted − Σburned − player_net)`.

**What the code does.** In shipped `MoneyLedger`, `minted` / `burned` / `player_net` are cleared only in `open_season()` (`money_ledger.gd:457-466`). They hold the whole season so far: mine mint, works and fees burns, auction `player_net`, and so on. A between-tick God op is booked into the books of the last ticked season.

**What goes wrong.** Example: the season already minted 1,000 `"mine"`. The window opens after that and the op mints 50,000 `"divine"`. Then `gap = 50,000 − (51,000 − …) = −1,000`. A correct op fails its own assertion. The worked example (`:239`) only works because it silently assumes empty books.

**Fix (either one):**
- Snapshot the books at window open and assert on deltas: `gap_w = ΔM − (Δminted − Δburned − Δplayer_net)`.
- Or assert that `season_check().gap` is unchanged across the op (`|gap_after − gap_before| < 1e-5`).

Update Formula B, ADR-0017 §2.4, `regional-economy-trade.md` Formula H's sandbox note, and AC-OG-10.

#### P1-3 — Option A "apply at X + stride" delivers `T-2` auction mirror results after the auction fires (Track 1; also ADR-0017 §3.3, `time-and-turn.md`)

**Where:**
- `observer-god-mode.md:58`, `:264-265`
- AC-OG-07 (`:383`)
- `adr-0017…md:180-181`

**The rule.** A batch planned on scheduled season `X` applies at `X + observer_rating_stride` (`X + 4`).

**Code facts:**
- `plan_season` always plans the auction mirror wave into the same batch (`rating_service.gd:951-953`).
- `plan_batch_mirrors` targets auctions with `fire_season == batch.season + 2` (`market_auctions_bidding.gd:413-421`).
- Mirrors are applied only inside `apply_batch` (`rating_service.gd:990-991`).
- In the shipped one-season lag (`game_session.gd:12874-12880`) they land at `X + 1`, which is before the fire at `X + 2`.

**What goes wrong:**
- Under Option A, any auction whose `T-2` falls on a stride season gets its mirrors at `X + 4`, after it fired at `X + 2`. That is the `eval_cache` starvation Option A claims to prevent, and it contradicts the "`eval_cache` stays identical to mortal play" claim (`:265`).
- The apply season of the "mirror-only batches" on non-stride seasons is never specified.
- The shipped two-slot holder (`_rating_prev` / `_rating_batch`) cannot hold a stride-4 rating batch plus up to three mirror-only batches. The spec has no queue model.

**Fix:**
- Split the timing: mirrors (rating batch or mirror-only) always apply at `planned_season + 1`. Ladder panels and pairs apply at `X + stride`.
- Or extract mirror planning into its own per-season batch.
- Specify the persisted pending-batch queue (the `rating_cursor` alone does not hold the batch).
- Amend AC-OG-07 to assert `eval_cache` is populated before `fire_season` on a stride-aligned `T-2`.

#### P1-4 — `PackedInt16Array` does not exist in Godot 4.x; the travel-routing schema and RAM budget rest on it (Track 2; also ADR-0017 §5.3, plan, ADR-0014, registry)

**Where:**
- `npc-agency-and-arcs.md:60`, `:210`
- AC-NA-04 (`:452`)
- `adr-0017…md:223`
- plan `:29`, `:75`

**Facts.** Godot 4's packed types are Byte / Int32 / Int64 / Float32 / Float64 / String / Vector2 / Vector3 / Vector4 / Color. The pinned engine API dump `native/godot-cpp/gdextension/extension_api-4-7.json` (godot-cpp 10.0.0-stable, `api_version=4.7`) has **0** occurrences of `PackedInt16Array`. Its builtin packed classes are exactly Byte, Int32, Int64, Float32, Float64, String, Vector2, Vector3, Vector4 and Color. No `src/` or `native/` code defines one either. The `0.81 MiB` next-hop figure and the `~2.5 MiB` total depend on 2-byte entries.

**Fix (pick one):**
- `PackedInt32Array` (`1.63 MiB`, total ≈ `3.3 MiB`).
- `PackedByteArray` with `encode_s16` / `decode_s16` (keeps `0.81 MiB`, adds per-lookup decode cost).
- A native `world_core` buffer.

Then update every byte budget, the AC-NA-04 wording and the registry entry.

#### P1-5 — Possession hydration never sets `new_p.is_player = true`; `sync_player()` then writes an NPC row and conservation fails (Track 4; also `#50` Rule 8, AC-OG-14)

**Where:**
- `adr-0017…md:119-122`
- `observer-god-mode.md:136-142`, `:235`

**Code facts:**
- `Character.from_dict` sets `is_player` from the row (`character.gd:1421`). At hydration the row still has `is_player == false` (the spec requires this until step 4).
- `Character.to_dict()` branches on the in-memory `is_player` (`character.gd:345-355` vs NPC branch `:494`, `:506`).
- Shipped `succeed_heir` explicitly sets `new_p.is_player = true` before `_promote_heir_purse` (`session_succession.gd:751-752`). The spec cites this pattern but leaves that line out.

**What goes wrong.** Flipping only `rec["is_player"] = true` and then calling `sync_player()` rebuilds the row with `"is_player": false`. `WorldDB.put` rebinds `_player_id` only when the stored row has `is_player && alive` (`world_db.gd:1728-1731`; the same rule in the dirty-record path at `:1296-1300`), so it never rebinds. `money_in_world()` (non-dirty path with `player_id() == ""`, `money_ledger.gd:441-448`) then counts the host's whole-stone purse inside `M` while `player_net` already carries it. The result is `gap = +whole`, so AC-OG-14 fails.

Neither `#50` Rule 8 nor ADR-0017 §1.3 steps 1–4 contains any step that sets the in-memory `new_p.is_player` (grep: every `is_player` mention there refers to `rec[...]` / `old_rec[...]`).

**Fix.** Make `hydrate_player_from_record()` (or `possess_npc` step 1) set `new_p.is_player = true` and `new_p.alive = true` explicitly. Assert `db.player_id() == pid` after step 4.

#### P1-6 — `power-rankings.md` is not amended although `#50` changes its batch cadence and apply rule; the registry claims it is (Track 5)

**Where:**
- `design/gdd/power-rankings.md` has 0 occurrences of `observer_rating_stride`, `observer-god-mode` or `#50`.
- `design/registry/entities.yaml:9876-9884` lists `power-rankings.md` under `observer_rating_stride.referenced_by`.

**Why it matters.** Option A redefines Power Rankings rule 13 in Observer Mode: stride 4, apply at `X + stride`, mirror-only batches, and a display-only pause refresh with `peek_*` over a cloned table. That GDD owns the contract. It still describes only the shipped one-season lag, so the doc that owns the rating contract disagrees with `#50` / `time-and-turn.md` / ADR-0017. `regional-economy-trade.md` / `market` (which owns the `T-2` mirror timing) is not reconciled either (see P1-3).

**Fix.** Amend `power-rankings.md` rule 13 + Formula I + Edge Cases for observer cadence, and add `#50` to its Dependencies. Reconcile the market / auction mirror-timing rule. Re-run the registry content check (P2-7).

#### P1-7 — `#51` requires a compaction-invariant `person_slot` but sources it from `WorldDB.person_slots_view()`, whose shipped slots shift between a live session and a reload once S11 compaction removes anyone (Track 2; also ADR-0017 §5, plan Story 3.1)

**Where:** `npc-agency-and-arcs.md:162` ("Immutable creation-order / deterministic hash slot from `WorldDB.person_slots_view()` — completely invariant under S11 compaction"); `:155`; AC-NA-01, AC-NA-14; `adr-0017…md:218-219`, `:231`, `:541`; plan `:141`, `:288`, `:296`.

**Code facts:**
- `ensure_person_slots()` (`world_db.gd:182-206`) clears and re-enumerates `_tables.people` densely, in dictionary order, whenever `_slots_on` is false (fresh load).
- New people append in `_note_person` (`:1676-1683`).
- In a live session, `WorldDB.remove("people", id)` leaves a **hole**: `_slot_recs[sl] = null`, `_slot_ids[sl] = ""`, and the slot is not reused (`:2073-2085`).
- Shipped S11 `compact_dead_strangers` removes people records.

**What goes wrong.** After any compaction, a live session keeps every later agent's slot, but saving and reloading re-densifies them, shifting each later agent's slot down by the number of holes. Formula A's phase `(abs_season + person_slot) % cadence` then differs between "continue playing" and "save, reload, continue". AC-NA-14 (save/reload bit-identity) and the `sim_projection_hash` non-perturbation proof cannot both pass against the shipped slot source. Retaining versus compacting a watched dead record changes later slots too, which breaks the "completely invariant under S11 compaction" claim the GDD makes.

**Fix.** Define the cadence phase as `RngUtils.stable_hash("agency_phase:" + pid) % cadence[tier]`, or persist a monotonic `creation_seq`. Do not source the phase from `person_slots_view()`; the SoA can still use the dense slot for storage.

### P2 (Should-Fix)

#### P2-1 — Contracts name APIs that do not exist and are not declared as new (Track 4; also `#50`, plan, codex / achievements)

**`s.money` / `s.money.player`.** Used in every Possession / Detach step (`observer-god-mode.md:45-46`, `:140-148`; `adr-0017…md:112-125`). `GameSession` has no `MoneyLedger` member (`game_session.gd` declares none). Shipped code creates ledgers ad hoc with `MoneyLedger.new(db, player)` (`game_session.gd:1472`, `:10322…`; `_promote_heir_purse` at `session_succession.gd:1139`). Either declare a new `GameSession.money` member with its lifetime and re-binding rules, or rewrite the steps against `MoneyLedger.new(s.db, s.player)`. "Null `s.money.player`" is otherwise a no-op on a member that does not exist.

**`KarmicRules.karma_for_life(...)`.** Used in `observer-god-mode.md:51`, AC-OG-05, `adr-0017…md:93`, plan `:25`, `:62`. No such function exists. The shipped API is `KarmicRules.karma_earned(...)` (`karmic_rules.gd:31`).

**`WorldMoney.settle_death` named as the Continue-mode "end-playthrough settlement helper".** Used in `observer-god-mode.md:39`, `adr-0017…md:112`. It is the NPC purse settler (`world_money.gd:2055`). The shipped end-playthrough cleanup is a different set: `end_playthrough()` → `_ruin_escrowed_abode`, `_clear_ascension_heirlooms`, `_clear_pre_death_map`, `_settle_held_estate_standard`, `_release_dead_player_companions` (`session_succession.gd:999-1016`). Name that set (or call a refactored shared helper) so "Keep Watching World" cannot miss escrow or heirloom cleanup.

#### P2-2 — Formula C's `hub_cost_matrix` has no units; route `cost` is terrain-weighted tiles, not seasons (Track 2)

**Where:** `npc-agency-and-arcs.md:196`, `:202`, `:210`.

**The issue.** `raw_seasons = ceil(base_cost / travel_mult)` treats `base_cost` as seasons. The source data has `routes[].cost` (for example `tiles 9.657`, `cost 12.248` for `rt_thuy_vi_co_dao` in `world_continent.json`), which is a terrain-weighted tile cost. `feeder_cost` is "priced at wilderness terrain cost". The divisors by `v_road = 54` and `v_wild = 18` tiles/season (`travel-map.md` Formula D) never appear. If the divisor is left out, a 100-cost route becomes 100 seasons and almost every foot trip is disqualified at the 12-season cap.

**Fix.** State `hub_cost_matrix[i][j] = Σ route_cost / v_road` (seasons) and `feeder_cost = wild_tile_cost / v_wild`. Add a worked foot example to Formula C and AC-NA-04.

#### P2-3 — AC-NA-07 requires live arcs to "remain inside [60, 80]", which is a stochastic count and contradicts the spec's own dips (Track 2)

**Where:** `npc-agency-and-arcs.md:455` vs Edge Case `:380` (mass closure takes `active < 55`) and Formula D (`:225`, automatic seeding tops out at `min(arc_target, arc_hard_max) = 70`, bounded by eligible-actor availability).

**The issue.** Natural closures run at about 4–5 per season against at most 6 admissions. A strict-bounds AC on 800-season soaks across seeds will flake.

**Fix.** Restate it as "steady-state (post-warm-up) p5 ≥ 60, max ≤ 80, recovery to ≥ 60 within N seasons after a ≥ 15-arc mass closure".

#### P2-4 — Possessed-host death on a Continue-mode save only names purse settlement; `end_life()`'s Continue branch also snapshots or defers other state (Track 1; also ADR-0017 §1.4)

**Where:** `observer-god-mode.md:41`, `:299`; AC-OG-02(c).

**Code facts.** With `playthrough_mode == MODE_CONTINUE`, `end_life()` also:
- snapshots and clears the natal beast (`session_succession.gd:203`);
- defers `items_on_death` (it only runs in `_settle_held_estate_standard`, `:1238-1244`);
- snapshots the pre-death map;
- creates abode escrow (`:217-232`).

The GDD lists only "`_settle_player_purse()` BEFORE `_mark_prior_player`". The ADR adds "estate/abode/companions/auctions" but not the natal-beast or pre-death-map snapshots.

**What goes wrong.** Implemented literally, the dead host keeps equipped items, escrow records stay orphaned, and `w_*` pre-death snapshots stay in the save.

**Fix.** Make the sandbox-death path call the same helper set as `end_playthrough()` (see P2-1), or bypass `end_life()`'s Continue branch entirely when `sandbox_latched`. Extend AC-OG-02(c) to assert no escrow, pre-death map or held-item residue.

#### P2-5 — The plan adds a `tier_offset {0, 1, 4}` term that Formula A in `#51` / ADR-0017 does not have (Track 4)

**Where:**
- plan `:29` ("offsets `{0, 1, 4}`") and `:75` (`npc_agency.json` `tier_offset`)
- vs `npc-agency-and-arcs.md:155` and `adr-0017…md:219`, where `should_eval_agent` has no offset.

**Fix.** Either add `tier_offset[tier]` to Formula A everywhere (GDD, ADR, AC-NA-01, registry), or delete it from the plan's data contract.

#### P2-6 — Sandbox-latch trigger and karma predicate differ between `#50` and ADR-0017 (Track 4)

**Latch trigger:**
- `adr-0017…md:85-86` lets `OBSERVER_READONLY` / `POST_DEATH_OBSERVER` → `OBSERVER_GOD` happen via "`enable_sandbox_mode()` **or first `god_mode_op()`**".
- `#50` Rule 3 (`observer-god-mode.md:49`) requires explicit consent through `enable_sandbox_mode()` (Accept on the warning) or a validated `possess_npc()`.
- An implicit latch on the first op contradicts the consent contract and the UX gating modal (`observer-and-chronicle.md` §1.3).

**Karma predicate:**
- ADR §1.2 (`:93`): `karma_for_life == 0` only when `is_sandbox_mode()`.
- `#50` Rule 3 (`:51`): when `sandbox_mode OR cheated OR observer_mode`.

**Fix.** Align on one predicate set. Have `god_mode_op()` reject with `needs_sandbox_consent` when `sandbox_latched == false`.

#### P2-7 — Dependencies are not bidirectional and the registry `referenced_by` claims are unverified (Track 5)

**Back-links.** These upstream GDDs that `#50` / `#51` depend on contain zero mentions of either system:
`travel-map.md`, `provinces.md`, `sects.md`, `npc-traits.md`, `npc-relationships.md`, `event-engine.md`, `world-generation.md`, `combat.md`, `power-rankings.md`, `item-database.md`, `world-database.md`, `localization.md`.

In addition, `regional-economy-trade.md` does not mention `#51`, although `#51` sends auction bids and loot through it. This breaks `.claude/rules/design-docs.md` ("Dependencies must be bidirectional").

**Registry content.** Of the 41 entities added or revised on 2026-12-14 in `entities.yaml`, 60 `referenced_by` entries point at files that do not contain the entity name. Examples:
- `w_world_ledgers` → `sects.md`, `item-database.md`, `world-generation.md`
- `artifact_provenance_max_entries` → `item-database.md` (0 hits)
- `observer_rating_stride` → `power-rankings.md` (see P1-6)

`registry.sh validate` passes because it checks paths, not content.

**Fix.** Add one-line Dependencies back-links. Protected GDDs (`sects.md`, `combat.md`) need their own re-review per project policy. Remove false `referenced_by` entries, or add the references.

### P3 (Minor polish)

#### P3-1 — `copy_purse := false` is not valid GDScript call syntax (Track 1)

GDScript has no named arguments, and `:=` inside a call does not parse. This affects every occurrence across `#50` / ADR / plan / ACs. Use a positional boolean with a documented name (see P1-1).

#### P3-2 — The GDD's Detach sequence omits re-binding `ticker.player` (Track 1)

`observer-god-mode.md:46`, `:148` null only `s.player` and `s.money.player`. `WorldTicker.tick()` builds `MoneyLedger.new(_db, player)` from `ticker.player` (`world_ticker.gd:28-32`, `:284`). ADR-0017 `:108` / `:125` and the plan `:99` do re-bind it. Add "set `ticker.player = null`" to GDD Rule 2 step 4 and Rule 8 step 4 for parity.

#### P3-3 — Formula D says `place_base_density` comes "from `world_continent.json`" but never names the field (Track 1)

The field is `places[].density` (and Formula B layer D4 in `LandQi.stacked_density(..., d4, ...)`, `land_qi.gd:193-224`). Name the field and state that `qi_mult_divine` scales D4 only.

#### P3-4 — The 10× throughput claim "~6–8 seasons/s at 110–165 ms ticks + 16 ms" is slightly optimistic (Track 1)

`1000 / (165 + 16) ≈ 5.5/s`, and the figure leaves out stride-season batch completion (`_complete_batch` waits). Say "~5.5–8 seasons/s (native, ratings off)".

#### P3-5 — Observer autosave cadence is worded three different ways (Track 3)

- `observer-god-mode.md:59` and `observer-and-chronicle.md` §2.3 item 5: "600 s plus on manual Pause".
- `save-load.md:12`, `:249` and `adr-0017…md:193`: "600 s + manual Pause **after ≥ 20 seasons** since last autosave".

The 20-season guard matters, because otherwise every pause writes 21+ MiB. Copy it into the GDD and UX.

#### P3-6 — HUD fit arithmetic uses 72 px for wiki + menu; the UX top-bar row uses 76 px (Track 3)

`hud.md:767` ("wiki and menu 72") vs `observer-and-chronicle.md:100` ("?/≡(76)"). The 1,142 / 1,194 totals depend on the HUD figure. Unify them. (The UX free-space claims still hold either way.)

#### P3-7 — The 60-arc Y1200 bootstrap exceeds the per-season admission cap with no stated exemption (Track 2)

Formula D caps admissions at `arc_warmup_cap = 10` per season, while the bootstrap seeds 60 "at Year 1200 Spring" (`npc-agency-and-arcs.md:69`, `:284`). State that the worldgen bootstrap runs before the first tick and does not increment `season_admitted`. Also state which season `season_admitted` belongs to for between-tick `seed_arc_for()` calls; the schema stores no season key.

#### P3-8 — "O(1) bounded work even with 5,000 arrivals" overstates the co-location cost (Track 2)

`npc-agency-and-arcs.md:323`, `:377`. The shortlist cap bounds evaluation, but building `compatible_pairs(arrivals × (arrivals ∪ residents))` before `top_k` is O(A·(A+R)) per place. Specify the hook-keyed join (per `(place, active_hook)` bucket, partial top-k) and say "bounded by shortlist after indexed join".

#### P3-9 — ADR-0017 §5.1 and the plan describe raised CastLifeEngine caps as already shipped (Track 4)

`adr-0017…md:212` says "raised to 4 / 2 in both code & `cast_life_events.json`", and plan `:32` says "raised ... caps in both code and json". Shipped values are `max_scenarios_per_season: 2` and `max_courtships_per_season: 1` (`cast_life_events.json`; `cast_life_engine.gd:29`, `:31`). `living-world-tick.md:134`, `:158` correctly call 4 / 2 a Phase 4 target. Use "to be raised (Story 4.1)".

---

## Track Notes (non-findings)

**Track 3 UX:**
- The `_input()` interception of `Space` before `Control._gui_input()` is correct for the Godot 4 input pipeline.
- Z7 modals keep `[Cancel]` as initial focus, so Space-activating inside modals is safe.
- Cinnabar use matches Art Bible §4 ("cinnabar for commit buttons only").
- The double focus ring matches Art Bible §7.12 (bone outside, ink inside; the inner ring supplies ≥ 3:1 on parchment where bone alone is 1.05:1).
- The rate limiter (≤ 2/s, ≥ 500 ms) is stricter than the Art Bible's 3/s.
- Hotkeys `O` / `L` / `G` do not collide with the shipped window keys.

**Track 4 budget honesty:** The ADR-0014 baselines (87.55 / 110.03 / 149.84 ms) match `adr-0014…md:387-389`. The S8.3 ≤ 15 ms + native path keeps the native mean within 150 ms. The forced-GDScript oracle is honestly scoped to ≤ 185 ms.

**Non-perturbation:** Dead people's `ratings` rows are excluded from the active set via `state != GONE` (`rating_service.gd:510-515`). That means retaining watched-dead records does not obviously feed rating sampling. The P1-7 slot issue is the real risk to the non-perturbation proof.

---

## Phase 0 Readiness Verdict

**HOLD**

There are no P0s. However, 7 P1s remain open:
- 3 in `#50` / Formula B / C: the Detach purse-zero ambiguity, the intervention-window equation, and Option A mirror-apply timing.
- 2 in `#51`: the `PackedInt16Array` engine-API schema defect, and the `person_slot` phase source, which is not compaction-invariant across save and reload.
- 1 Possession hydration omission in ADR-0017: `is_player`.
- 1 contract-owner GDD left un-amended: `power-rankings.md`.

The plan's own Gate 0.4 requires `0 P0 / 0 P1` before `/architecture-decision accept ADR-0017`. Each P1 has a contained fix (wording or formula, plus one AC assertion each). A focused alignment pass followed by a re-check should be enough to clear the gate.
