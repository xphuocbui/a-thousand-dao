# Wave 22 Rust Fix Plan (`PLAN_W22_RUST`)

`VERIFIED_RUST: P0=2 P1=38 DROPPED=6 LANES=6` *(plus all `46` P2s in `R22_CODE_RUST.md` dropped per zero-P2/P3 mandate)*

- **Inputs Interrogated:**
  - `production/qa/live-play-r22/R22_CODE_RUST.md` (`2` P0 + `40` P1 interrogated; `46` P2 dropped)
  - `production/qa/live-play-r22/R22_LP01.md` (`P1-2` deduped to `P1-S3`; `P1-3` proven Web-only)
  - `production/qa/live-play-r22/R22_LP02.md` (`P1-2` deduped to `P1-S4`; `P1-3` & `P1-4` proven Web-only)
  - `production/qa/live-play-r22/R22_LP04.md` (`P1-3` Barter default partner split -> new Rust `P1-S5` + Web seam)
- **Hard Guardrails:**
  - **Strictly P0 + P1 only** — zero P2/P3 scope creep.
  - **Zero `sim-api` wire changes** — all 6 lanes live strictly inside `sim-session`, `sim-world`, and `sim-story`.
  - **Zero overlapping writable files across all 6 lanes** (never touch shared `mod.rs` / `lib.rs`; any helper split uses `#[path = "..."]` declared inside the lane's own owned `.rs` file).
  - **Strict `<= 780` prod LOC ceiling** (`python -I v2/tools/v2_check.py --only sizes,banned`) and **strict LF (`0` CR bytes)** across all edited/created `.rs` files.
  - **Every P0/P1 gets a dedicated unit regression test** in its lane's new `tests/wave22_*_regressions.rs` file.

---

## 1. Lane Summary Table (6 Strictly Disjoint Lanes)

| Lane ID | Crate / Domain | Bugs Owned | Counts | Dedicated Test File | `>= 750` LOC Watchlist (Split / Compact Rule) |
| --- | --- | --- | --- | --- | --- |
| `w22-r1-session-views-actions` | `sim-session` views & actions | `P1-S1`, `P1-S2`, `P1-S3` (`LP01 P1-2`), `P1-S4` (`LP02 P1-2`), `P1-S5` (`LP04 P1-3` Rust half), `P1-ST27` (FoW session sync half) | `0 P0, 5 P1 (+ST27 FoW)` | `v2/crates/sim-session/tests/wave22_session_regressions.rs` | `world_market.rs` (`770`), `host_views.rs` (`767`), `story_ops.rs` (`762`) |
| `w22-r2-world-sim-econ` | `sim-world` demographics, provinces, sects, economy | `P1-W1`, `P1-W2`, `P1-W3`, `P1-W4`, `P1-W5`, `P1-W6` | `0 P0, 6 P1` | `v2/crates/sim-world/tests/wave22_world_regressions.rs` | `wars_resolve.rs` (`771`), `politics_war_ai.rs` (`769`) |
| `w22-r3-story-events-l10n` | `sim-story` events, scripted & quest-event l10n | `P0-2`, `P1-ST01`, `P1-ST03`, `P1-ST04`, `P1-ST05`, `P1-ST06`, `P1-ST08`, `P1-ST09`, `P1-ST10` | `1 P0, 8 P1` | `v2/crates/sim-story/tests/wave22_events_l10n_regressions.rs` | `events/pulse.rs` (`774`), `quests/l10n_overlay.rs` (`773`), `quests/stage_events.rs` (`767`), `events/l10n_overlay.rs` (`761`) |
| `w22-r4-story-quests` | `sim-story` quests rewards, slots & lifecycle | `P1-ST12`, `P1-ST13`, `P1-ST14`, `P1-ST15`, `P1-ST16`, `P1-ST17` | `0 P0, 6 P1` | `v2/crates/sim-story/tests/wave22_quests_regressions.rs` | `quests/service_deadlines.rs` (`763`) |
| `w22-r5-story-agency` | `sim-story` dynamic ages, arcs & dao lineages | `P0-1`, `P1-ST18`, `P1-ST19`, `P1-ST20`, `P1-ST21`, `P1-ST22`, `P1-ST23`, `P1-ST24` | `1 P0, 7 P1` | `v2/crates/sim-story/tests/wave22_agency_regressions.rs` | `agency/dynamic_ages_score.rs` (`751`) |
| `w22-r6-story-interaction` | `sim-story` NPC interaction verbs, loans & lore | `P1-ST25`, `P1-ST26`, `P1-ST27` (core), `P1-ST28`, `P1-ST29`, `P1-ST30` | `0 P0, 6 P1` | `v2/crates/sim-story/tests/wave22_interaction_regressions.rs` | `interaction/dialogue_voice.rs` (`770`), `interaction/verbs.rs` (`767`) |

---

## 2. Dropped Candidates & Rust/Web Coordination Seams (`DROPPED=6` P0/P1 + `46` P2)

### 2A. Dropped Rust Code P1s from `R22_CODE_RUST.md` (`3`)

| ID | Source Location | Verdict | Concrete Interrogation Proof (`file:line` / live data) |
| --- | --- | --- | --- |
| `P1-ST02` | `sim-story/src/events/effects_budget.rs:629-639` (`trait_trigger` coping branch) | **DROP — Unreachable in live game data** | Full scan of all JSON under `assets/data/**` shows **0** event, story, or quest templates ever emit `"type": "trait_trigger"`. The single match in `assets/data/` is a schema/doc reference in `assets/data/events_budgets.json`. |
| `P1-ST07` | `sim-story/src/events/effects_apply.rs:672-720` (`plan_herb`, `breakthrough_pill`, `talisman:pha_canh` `co_duyen` gate) | **DROP — Already guarded upstream on all live occurrences** | All 6 authored occurrences in `assets/data/**` reside strictly on `co_duyen_chi_diem`, `co_duyen_linh_duoc`, and `co_duyen_di_dan` in `assets/data/events_templates.json`. Every one carries `requires_edge: true` + `requires_bottleneck: true`, grants at most 1 item per choice (`ch[0]` = 1 grant, `ch[1]` = `[]`), and is gated upstream by `sim-story/src/events/gates.rs:601-603` (`!(g.requires_edge && !(env.edge && env.co_duyen_left > 0))` and `!(g.requires_bottleneck && !at_bottleneck(root, env))`). While the modal is pending, `guards.rs` blocks `AttemptBreakthrough` and competing turns. Random talisman drops leaking `pha_canh` are separately fixed in `P1-ST03` (`effects_artifact.rs:583-588`). |
| `P1-ST11` | `sim-story/src/events/convert_effects.rs:140-146` & `effects_apply.rs:274-286` (`var_add`/`var_set` default scope) | **DROP — Unreachable in live game data** | Full scan of all JSON under `assets/data/**` found **2,233 / 2,233** `var_add`/`var_set` effects declare an explicit `"scope"` field (`0` omit `"scope"`), and `convert_effects.rs` maps no alias to `EventEffect::AddVar`. |

### 2B. Live-Play P1s Routed to Web (`PLAN_W22_WEB.md`) vs Shared Seams (`3` Dropped from Rust, `1` Shared Rust+Web Seam)

| Live-Play ID | Symptom | Owner | Interrogation Proof & Coordination Seam |
| --- | --- | --- | --- |
| `R22_LP01 P1-3` | `stat-year-season` stayed `"Spring, year 1202"` after Turn 1 mutated cultivation (`90% -> 2%`) and lifespan (`102y -> 101y`) | **Web ONLY** (`DROPPED` from Rust) | **Not a Rust bug and NOT expected pause behavior.** In `sim-session/src/ticker/mod.rs:138-222`, `mortal_pre_tick` and `*req.season = req.season.saturating_add(1)` run unconditionally in the same non-branching `execute_season`; `host_dispatch.rs:123` emits `year: self.year, season: self.season`. Direct live probe against the exact `17,550,149`-byte `v2/edge/sim-wasm/pkg/sim_wasm_bg.wasm` (identical to `v2/apps/web/dist/assets/sim_wasm_bg-BHKKGhF0.wasm`) confirmed `import_godot_json(y200_prestate.json)` -> `run_turn_verb(cultivate, 1)` returns `SeasonReport { year: 1202, season: 1, blocker: event }`, `world_summary` returns `{ year: 1202, season: 1 }` (`Summer, year 1202`), and `character_detail` returns `{ age: 18.25, level: 3, tu_vi: 1.759 }`. The browser freeze happens in Web `useView` (`v2/apps/web/src/client/use_view.ts:223-265` + `use_world_session.ts:263, 547` + `web_autosave_helpers.ts:196`): `world_summary` caches a transient error in `errorByKey` (pinning `needsFetch = false` on stale `lastGood` `season: 0`), while `SeasonReport`'s `year`/`season` is only copied to `summaryMetaRef` and subsequent `event_waiting` clicks throw without bumping revision. |
| `R22_LP02 P1-3` | Đạo Đồ node tooltips show `Dao Do Cluster (El Tho)` / `(El Thuy)`, raw lowercase `ailment curse (5)`, and duplicate `Health Regen %` | **Web ONLY** (`DROPPED` from Rust) | Live Đạo Đồ star-map tooltips are constructed client-side in `v2/apps/web/src/ui/windows/dao_do/dao_filters.ts:158-163` (maps BOTH `health_regen_pct` and `health_regen_inc_pct` to `"Health Regen %"`, and `linh_luc_regen_pct`/`linh_luc_regen_inc_pct` to `"Qi Regen %"`), `dao_filters.ts:323-333` (passes raw `source_key: area` `"el:tho"`/`"el:thuy"` into breakdown instead of `formatDaoAreaSlug(area, locale)`), and `MasteryPopover.tsx:114` (`{g.id.replace(/_/g, " ")}` -> `"ailment curse (5)"`). Rust's server-side `views/tooltips.rs:444-456` (`dao_node:<id>`) is not invoked by Đạo Đồ hover tooltips and is dropped as P2. |
| `R22_LP02 P1-4` | Talismans Draw shows `EST. INK COST: 5 LT` + vague substrate text, then fails with `"Need materials worth 10 LT (rarity >= 1)."` and leaves red banner pinned across tabs | **Web ONLY** (`DROPPED` from Rust) | Both costs are distinct, intentional v1 rules from `assets/data/crafting_talismans.json`: Tier-1 requires `V_mat_talisman[0] = 10` LT of structural materials (`rarity >= 1`) **plus** `ink_frac = 0.44` -> `ceil(10 * 0.44) = 5` LT cinnabar ink stones. Rust `sim-session/src/ticker/talisman_inputs.rs:322` is 100% accurate. Web `TalismanDrawCanvas.tsx:284-345` + `talisman_logic.ts:95-120` omits the `10 LT (rarity >= 1)` material floor from the preview (Web already parses `V_mat_talisman` in `talisman_helpers.ts:116`), and `talismans/route.tsx` retains `cmdStatus` across tab switches. Zero `sim-api` wire change needed. |
| `R22_LP04 P1-3` | Barter opens on `Tier-1 Spare Goods` with Tier-2-only `Sài Thanh Phong` (`p581`), refuses live offer, auto-switches partner while retaining stale red banner | **SHARED SEAM** (`P1-S5` Rust + Web) | **Rust half (`w22-r1-session-views-actions`, `views/craft_abode_extra.rs`, zero `sim-api` wire change):** At starting place `l51`, `p581` only holds equipped named Tier-2 artifacts (`s2c-d11-ferry-current-pole`, `s2c-d11-ferry-current-cloak`), whereas colocated peers like `p909` (`Mạc Tiểu Triện`, unequipped Tier-0 `doc_sat_phu` talisman) pass `op_barter_tier1`. Ranking non-hostile Tier-1-capable peers first in `build_barter_detail_for` when `requested_partner_id.is_none()` makes default open land on a working Tier-1 partner. **Web half (`PLAN_W22_WEB.md`):** Clear `cmdStatus` on partner switch (`barter/route.tsx`) and fix misleading `btn-barter-tier1` tooltip wording (`BarterFooterBar.tsx:130`). |
| `R22_LP01 P1-2` / `R22_LP02 P1-2` | Raw `"event_waiting"` and `"breakthrough: enabled=true"` banners | **Rust ONLY** (deduped -> `P1-S3`, `P1-S4`) | Owned by `w22-r1-session-views-actions`. Web needs zero changes to render the improved Rust `WireError.message` / `ActionAck.message`. |

### 2C. Special Interrogation Rulings (Kept After Oracle & Parity Verification)

- **`P1-W6` (`sim-world/src/economy/world_economy_craft_inputs.rs:465-513`) — KEPT:** Confirmed shared verbatim with v1 `src/gameplay/economy/craft_economy.gd:883-970`, where unscaled `rem_ak` / `short_rem` causes a gross non-monotonic 1,059x `fill_now` collapse whenever `0 < sub_av < short_rem`. **Parity test check PASSED:** `v2/tests/sim-oracle-tests/tests/` (`dag_purity.rs`, `spike_s4.rs`), `v2/crates/sim-session/tests/step_replay_oracle.rs` (asserts determinism, 32-hook order, audit, and `max_abs_money_gap < 1e-5` — not golden v1 numbers), and `v2/crates/sim-world/tests/world_econ_w16.rs:233-336` (`rc16_3a_p1_02` tests `cov_sub == 1.0`, where fixed == unfixed!) have **zero** assertions that break when fixing the `0 < cov_sub < 1.0` collapse.
- **`P0-2` (`sim-story/src/events/materialize.rs:486-521`) — KEPT:** Confirmed 0 / 655 current live JSON templates with `visible_when_locked` omit an unconditional choice, **but** `materialize.rs:486` (`if unlocked_any && ...`) directly violates v1 `src/gameplay/events/event_validator.gd:195` (`if not free_exists:`) and diverges from Rust's own NPC guards (`validator.rs:432`, `pulse_hooks.rs:498`), causing a permanent unrecoverable modal softlock reproducible in a real Rust unit test. The fix is a 1-line guard (`!unlocked_any || ...`) plus delivery-gate alignment.
- **`P1-ST16` (`sim-story/src/quests/service_deadlines.rs:102-111`) — KEPT WITH EXACT V1 ORACLE PRECISION:** Verified v1 `src/gameplay/quests/quest_service.gd:481, 495` (`end_opts["skip_failed_outcomes"] = int(quest.get("stage", 1)) <= 1`): abandoning an active quest at stage `0` (v1 stage `1`) skips `"failed"` **world outcomes** (`apply_quest_outcomes`) while **retaining** the relationship penalty and 16-season failure cooldown (preserving existing abandon-penalty tests).
- **All `46` P2s in `R22_CODE_RUST.md`:** Explicitly **DROPPED** per user mandate (P0/P1 only).

---

## 3. Detailed Lane Specifications (Strictly Disjoint Writable Paths)

### Lane 1: `w22-r1-session-views-actions` (`sim-session` — `0 P0, 5 P1` + `P1-ST27` FoW Sync)

- **Writable Production Files (strictly disjoint):**
  - `v2/crates/sim-session/src/views/world_market.rs` (`770` LOC — **NEAR CAP**: place new filter/helper logic in `world_market_shadow.rs` (`338` LOC) so `world_market.rs` stays `<= 774` LOC!)
  - `v2/crates/sim-session/src/views/world_market_shadow.rs` (`338` LOC)
  - `v2/crates/sim-session/src/views/craft_abode_extra.rs` (`458` LOC)
  - `v2/crates/sim-session/src/host_views.rs` (`767` LOC — **NEAR CAP**: delegate seatless province `qi` / `has_mkt` aggregation to a helper in `views/map_snapshot.rs` (`727` LOC) so `host_views.rs` stays `<= 770` LOC!)
  - `v2/crates/sim-session/src/views/map_snapshot.rs` (`727` LOC)
  - `v2/crates/sim-session/src/views/mod.rs` (`742` LOC)
  - `v2/crates/sim-session/src/actions/guards.rs` (`291` LOC)
  - `v2/crates/sim-session/src/actions/economy.rs` (`731` LOC)
  - `v2/crates/sim-session/src/actions/sects.rs` (`720` LOC)
  - `v2/crates/sim-session/src/actions/refining_talisman_guards.rs` (`695` LOC)
  - `v2/crates/sim-session/src/actions/turn_cult.rs` (`619` tot LOC)
  - `v2/crates/sim-session/src/actions/turn_cult_bt.rs` (`632` LOC)
  - `v2/crates/sim-session/src/actions/turn_cult_trib.rs` (`743` LOC)
  - `v2/crates/sim-session/src/actions/story_ops.rs` (`762` LOC — **NEAR CAP**: keep delta `<= 8` LOC via helper call!)
- **Dedicated Regression Test File:** `v2/crates/sim-session/tests/wave22_session_regressions.rs`
- **Fixes Required:**
  1. **`P1-S1` (`views/world_market.rs:365-391`):** Skip breakthrough main herbs (`sim_world::economy::goods::goods_catalogue().is_some_and(|c| c.is_breakthrough_main_herb(gid))`, matching `market_ops.rs:627` & v1 `market.gd:173-187`) when collecting buyable pool entries in `collect_market_prices`, so `mk:s3` (and all 10 live markets) never advertise unbuyable `anh_tam_lien`/`hoa_than_qua`/`hoang_tinh_sam`/`kim_tuy_qua` rows.
  2. **`P1-S2` (`host_views.rs:479-486, 498, 536` -> helper in `views/map_snapshot.rs`):** Aggregate `qi` as max `land_density`/`density` across `prov.places` (seeded with `seat`) and `has_mkt` as `seat.market == Some(true) || prov.places.iter().any(|p| p.market == Some(true))`, matching v1 `map_screen.gd:6163-6180, 6351-6364` so all 528 seatless live Y200 provinces render real `qi_density` and all 295 seatless market provinces receive `+0.15` `trade_routes` uplift.
  3. **`P1-S3` (`actions/guards.rs:116` + `economy.rs:606`, `sects.rs:59`, `refining_talisman_guards.rs:534`, `turn_cult.rs:494`, `turn_cult_bt.rs:133`, `turn_cult_trib.rs:683`):** Keep wire code `"event_waiting"`, replace raw message `"event_waiting"` with clear player-facing prose (e.g., `"Resolve the waiting event before taking another action."`) matching sibling `ModalKind` arms in `modal_blocker_code_msg` and `turn_cult_items.rs:483`.
  4. **`P1-S4` (`actions/refining_talisman_guards.rs:545, 642-645, 694`):** Replace raw debug ack strings (`"{context}: enabled=true/false"`, `"{key}={val}"`) with readable player-facing copy (e.g., `"Breakthrough utility talisman set to Active."` / `"Standby."`, `"Phù Bảo blind auto-arm enabled/disabled."`, `"Phù Bảo safety latch enabled/disabled."`).
  5. **`P1-S5` (`R22_LP04 P1-3` Rust half, `views/craft_abode_extra.rs:34-68`):** In `build_barter_detail_for`, when `requested_partner_id.is_none()`, stably partition/sort `partner_ids` so colocated living non-hostile (`attitude >= -20`) peers carrying `>= 1` Tier-1 fungible item (exact predicate from `world_misc_auction.rs:71-97`: not bound/reserved/consigned/lost/planted/destroyed/protected, `qty > 0`, `!is_non_fungible`, `!is_item_unique`, `named` empty, `tier <= 1`) rank ahead of Tier-2-only/empty peers (preserving `PersonId` order within each tier). Zero `sim-api` wire change.
  6. **`P1-ST27` FoW sync half (`actions/story_ops.rs` + `views/mod.rs:455-464`):** Sync newly revealed places from `player.extras["revealed_places"]` into `session.knowledge` after `interact_npc` / `call_favour` succeeds, and recognize non-hidden `player.extras["revealed_places"]` entries inside `is_place_visible`.

---

### Lane 2: `w22-r2-world-sim-econ` (`sim-world` — `0 P0, 6 P1`)

- **Writable Production Files (strictly disjoint):**
  - `v2/crates/sim-world/src/demographics/beasts_upkeep.rs` (`230` LOC)
  - `v2/crates/sim-world/src/provinces/great_projects_elig.rs` (`374` LOC)
  - `v2/crates/sim-world/src/demographics/s2_bt_helpers.rs` (`524` LOC)
  - `v2/crates/sim-world/src/sects/wars_resolve.rs` (`771` LOC — **NEAR CAP**: zero-net-LOC inline fix at L53-57!)
  - `v2/crates/sim-world/src/sects/politics_war_ai.rs` (`769` LOC — **NEAR CAP**: audit-only / zero-net-LOC if caller untouched!)
  - `v2/crates/sim-world/src/economy/world_economy_calibrate.rs` (`453` LOC)
  - `v2/crates/sim-world/src/economy/world_economy_craft_inputs.rs` (`565` LOC)
- **Dedicated Regression Test File:** `v2/crates/sim-world/tests/wave22_world_regressions.rs`
- **Fixes Required:**
  1. **`P1-W1` (`demographics/beasts_upkeep.rs:186-225`):** Compute disposable stones above reserve BEFORE burning. If `avail >= due`, burn `due` and succeed; else if `mode == "breed"` and `avail >= maint_due`, burn ONLY `maint_due` and downgrade `mode` to `"maintain"` (`(false, false)`); else burn **0** stones, set `mode = "dormant"`, `dormant = true`, and clamp culled `next_pop` to `.max(1)` (never extinguishing 1-pop colonies to `0`, matching `insect_colony_keeper.gd:941-971, 1044-1064` & `beasts.rs:549`).
  2. **`P1-W2` (`provinces/great_projects_elig.rs:173-224`):** Resolve static geography from `GameData` (`gd.places` / `world_continent` for `biome`, `elevation_km`; `gd.provinces` / `world_provinces` for `"land"` map and `elev_max`) with fallback to `extras` (checking `"land"` before `"land_biomes"`/`"biome_shares"`), matching v1 `great_projects_catalog.gd:475-535, 1280-1305` so `thien_the`, `linh_dien`, and `tinh_that` evaluate live continent geography accurately.
  3. **`P1-W3` (`demographics/s2_bt_helpers.rs:265-338`):** Apply `dynamic_ages.json` `npc_gate_base_mult[gi]` to `lo` (`(base * bm.max(0.1)).clamp(0.001, hi)`), apply `macro_mult` to `[lo, hi]` FIRST (`lo = (lo * macro_mult).clamp(0.001, 1.0)`, `hi = (hi * macro_mult).clamp(lo, 1.0)`), remove the extra `floor_boost` (`4.0`/`2.0`) stacked atop `ht_floor_gate_mult(ctx.snap_ht)`, add `capability_step_add + s2_lineage_bt_bonus + sect_meditation_chamber_bonus`, then clamp final `step_p` to `[lo, hi]` before `bt_mult`, matching v1 `world_ticker_s2.gd:358-466`.
  4. **`P1-W4` (`sects/wars_resolve.rs:52-57` & `politics_war_ai.rs:324, 649`):** Change `is_seat` to `goal == "region" && target_id.is_some_and(|tid| !tid.is_empty() && tid == seat_region)` matching v1 `sect_politics.gd:3078`, removing bogus `DEF_SEAT (1.20x)` on `"rebellion"`, `"compact_enforce"`, and `"border_clash"` wars.
  5. **`P1-W5` (`economy/world_economy_calibrate.rs:384-397`):** Always write `c_obj.insert("s".to_owned(), json!(stock))` alongside `pool`/`stock_sh`/`cover`/`supply_last` (removing the `cur_s` guard at L392-396 that left stale seasonal supply in `s` after clearing `is_legacy_v1`).
  6. **`P1-W6` (`economy/world_economy_craft_inputs.rs:465-513`):** When `0 < cov_sub < 1.0`, scale the per-unit-fill spec for `(rcid, av)` and `(sub_k, sub_av)` by `1.0 / f_local` (or store exact `req_at_floc = (av, sub_av)` so `want_by_rc` adds `av` and `sub_av` rather than `short_rem * f_clamped`, and `drawn = req_at_floc * sc`), eliminating the 1,059x `fill_now` collapse and starvation of other workshops while preserving exact mass conservation `drawn_exact + drawn_sub * macro_sub_eff == out / ps`.

---

### Lane 3: `w22-r3-story-events-l10n` (`sim-story` Events, Scripted & Quest-Event L10n — `1 P0, 8 P1`)

- **Writable Production Files (strictly disjoint):**
  - `v2/crates/sim-story/src/events/materialize.rs` (`726` LOC)
  - `v2/crates/sim-story/src/events/pulse.rs` (`774` LOC — **NEAR CAP**: keep delta `<= 4` LOC or move helper into `pulse_hooks.rs` (`555` LOC) / `materialize.rs` (`726` LOC)!)
  - `v2/crates/sim-story/src/events/pulse_hooks.rs` (`555` LOC)
  - `v2/crates/sim-story/src/events/engine.rs` (`695` LOC)
  - `v2/crates/sim-story/src/events/engine_queue.rs` (`371` LOC)
  - `v2/crates/sim-story/src/events/resolver.rs` (`716` LOC)
  - `v2/crates/sim-story/src/events/effects_apply.rs` (`727` LOC)
  - `v2/crates/sim-story/src/events/effects_items.rs` (`748` LOC — keep compact `<= 765` LOC)
  - `v2/crates/sim-story/src/events/effects_artifact.rs` (`697` LOC)
  - `v2/crates/sim-story/src/events/claims.rs` (`364` LOC)
  - `v2/crates/sim-story/src/events/l10n_overlay.rs` (`761` LOC — **NEAR CAP**: keep delta compact or split helper via `#[path]` inside `l10n_overlay.rs`!)
  - `v2/crates/sim-story/src/events/l10n_chronicle.rs` (`307` LOC)
  - `v2/crates/sim-story/src/scripted/extra_mutations.rs` (`657` LOC)
  - `v2/crates/sim-story/src/quests/l10n_overlay.rs` (`773` LOC — **NEAR CAP**: 2-line insert into `subs` map inside `stamp_quest_event_subs` -> stays `<= 776` LOC!)
  - `v2/crates/sim-story/src/quests/stage_events.rs` (`767` LOC — **NEAR CAP**: preserve authored template's `source_domain` or stamp `quest_template_id` cleanly in `<= 4` LOC!)
- **Dedicated Regression Test File:** `v2/crates/sim-story/tests/wave22_events_l10n_regressions.rs`
- **Fixes Required:**
  1. **`P0-2` (`events/materialize.rs:486-521`, `pulse.rs:265, 386`, `engine_queue.rs:131, 259, 314`, `pulse_hooks.rs:132`):** In `materialize.rs:486`, append `free_exit` whenever `!unlocked_any || choices.iter().filter(|c| !c.locked).all(|c| c.stone_cost > env.root_stones + 1e-9)` (matching v1 `event_validator.gd:195`), and align player delivery gates to check `ev.choices.iter().any(|c| !c.locked)` (matching NPC drain guards in `validator.rs:432` & `pulse_hooks.rs:498`).
  2. **`P1-ST01` (`scripted/extra_mutations.rs:544-556` & `events/effects_apply.rs:460-472`):** Compute `has_lord = s.lord_id.as_deref().is_some_and(|l| !l.trim().is_empty())` and set `s.loyalty_state = Some(Value::String(sim_world::sects::loyalty_state(next, has_lord).to_owned()))` (`"independent"`/`"loyal"`/`"restless"`/`"defiant"`), replacing invalid `"wavering"`/`"disloyal"`.
  3. **`P1-ST03` (`events/effects_items.rs:390-414` & `events/effects_artifact.rs:583-588`):** For `kind == "talisman"`, default `tier` to `tdef.fixed_tier` when `tier_mode == "fixed"`, else 0-indexed `realm.clamp(0, 4)` (never 1-indexed artifact `grade.clamp(1, 5)`). In `effects_artifact.rs:583-588` random talisman pool, filter out `pha_canh` (`co_duyen`-only) and filter by `max_rarity` / `min_tier <= realm`.
  4. **`P1-ST04` (`events/resolver.rs:373-385`):** Gate `out.mercy_offer` on `matches!(&choice.check, EventCheck::Combat { .. })` when `event.mercy_choice` is true (matching v1 `event_resolver.gd:906`), preventing non-combat choices (like walking away in `provoke_duel`) from opening `spare`/`rob`/`execute`.
  5. **`P1-ST05` (`events/l10n_overlay.rs:444-500, 620-656` + `quests/l10n_overlay.rs:684-716` + `quests/stage_events.rs:171-238`):**
     - (A) For authored quest event templates (`!template_id.starts_with("qev_")` / resolved in `lookup_event_records`), do NOT overwrite `title`/`text` and early-return before `lookup_event_records`; let authored choices, hints, and outcomes localize via `lookup_event_records`!
     - (B) For synthetic `qev_*` stages, stamp `quest_template_id` and `stage_idx` INSIDE `subs` (as well as top-level JSON) in `quests/l10n_overlay.rs::stamp_quest_event_subs` so `LiveEvent` deserialization preserves them for resolution toasts and chronicles.
  6. **`P1-ST06` (`events/l10n_chronicle.rs:209-215, 265-285`):** Remove `"text"` from `pick_record_text` fallback list (use `[field, "log", "title"]`, preferring `"en"`'s `"log"` before `"title"` when `zh_CN` omits `"log"`), preventing multi-paragraph 2nd-person modal prompts (`st_lang_dao_1`, `st_mqk_1`) from leaking into chronicles/news.
  7. **`P1-ST08` (`events/engine.rs:688` & `events/pulse_hooks.rs:533-535`):** In `engine.rs:688`, emit `event_type: Some(if event.source == "npc" { "npc_event".to_owned() } else { "story".to_owned() })` so off-screen NPC events don't leak into the player's `"personal"` news tab. In `pulse_hooks.rs:533-535`, only stamp `rec.stage_fired = stage` BEFORE `resolve_event_with_gd` (or only when `rec.status == "active" && rec.stage == stage`) so `advance_story`/`end_story` isn't clobbered.
  8. **`P1-ST09` (`events/claims.rs:133-136, 190-194`):** Coerce float-int `until_season` (`v.as_i64().or_else(|| v.as_f64().filter(|f| f.is_finite()).map(|f| f as i64))`) in both `cleanup_stale_actor_claims` and `is_persisted_claim_active`.
  9. **`P1-ST10` (`events/pulse.rs:291-298`):** Salt `raise_hook_with_payload`'s RNG key with a per-season attempt counter (or place + monotonic hook attempt count stored in `event_store` flags) so repeated same-season `on_arrive` / `on_talk` / `on_fight_end` / `on_known_death` hooks roll independent probabilities.

---

### Lane 4: `w22-r4-story-quests` (`sim-story` Quests — `0 P0, 6 P1`)

- **Writable Production Files (strictly disjoint):**
  - `v2/crates/sim-story/src/quests/rewards_items.rs` (`399` LOC)
  - `v2/crates/sim-story/src/quests/generator_slots.rs` (`669` LOC)
  - `v2/crates/sim-story/src/quests/rewards.rs` (`724` LOC)
  - `v2/crates/sim-story/src/quests/service_deadlines.rs` (`763` LOC — **NEAR CAP**: compact 3-line check `cur_stage > 0` keeps it `<= 768` LOC!)
  - `v2/crates/sim-story/src/quests/service_offers.rs` (`657` LOC)
- **Dedicated Regression Test File:** `v2/crates/sim-story/tests/wave22_quests_regressions.rs`
- **Fixes Required:**
  1. **`P1-ST12` (`quests/rewards_items.rs:76-78, 108-111`):** Remove `it.extras.insert("quest_id", ...)` from `mint_stage_artifact_item` and `mint_above_cap_artifact_item` (matching v1 `quest_service.gd:1718-1763`), so reward artifacts are never misclassified as undiscardable `"quest_token"`s in `turn_cult_manuals.rs:101-109`.
  2. **`P1-ST13` (`quests/rewards_items.rs:170-194, 235`):** Change `target_tier` to 0-indexed `req.realm.clamp(0, 3) as u32` (matching `items_cong_phap.json` tiers `0..=3`), and set `tier: Some(i64::from(tpl.tier))` without `.max(1)` so Tier-0 manuals preserve `tier = 0`.
  3. **`P1-ST14` (`quests/generator_slots.rs:201-322`):** When filling adversary / `"defeat"` target slots in `find_nearest_living_calling`, `find_sect_mate`, and `find_by_archetype`, enforce `attitude <= adversary_attitude_max (30)` and exclude close bonds (`has_close_bond`: spouse, sworn sibling, kin, master/disciple).
  4. **`P1-ST15` (`quests/rewards.rs:433-436`):** Replace `er_cap = floor(eff_share * budget.e_r)` with `budget.cash_max` (`(eff_share * budget.b + 1e-6).floor().min(budget.cash_max).max(0.0)`), matching v1 `quest_generator.gd:1440` so `major` (2x) and `legendary` (3x) cash rewards scale properly.
  5. **`P1-ST16` (`quests/service_deadlines.rs:102-111`):** Check `cur_stage > 0` (v1 stage `> 1`) before calling `apply_quest_outcomes(..., "abandoned", ...)` so abandoning at stage `0` skips `"failed"` world outcomes (preventing offerer injury/wealth griefing) while retaining relationship loss & 16-season failure cooldown per v1 `quest_service.gd:481, 495`.
  6. **`P1-ST17` (`quests/service_offers.rs:534-614`):** Restrict the early `return paid;` (skipping `Pool`/`Stash` fallback) strictly to `is_orphaned && source != "board"` (matching v1 `quest_service.gd:2045-2104`) so active non-orphaned `"person"`/`"sect"` quests fall back to local `Pool`/`Stash` when the issuer/sect is illiquid.

---

### Lane 5: `w22-r5-story-agency` (`sim-story` Agency — `1 P0, 7 P1`)

- **Writable Production Files (strictly disjoint):**
  - `v2/crates/sim-story/src/agency/dynamic_ages_gp_ops.rs` (`491` LOC)
  - `v2/crates/sim-story/src/agency/dynamic_ages_telemetry.rs` (`703` LOC)
  - `v2/crates/sim-story/src/agency/dynamic_ages_score.rs` (`751` LOC — **NEAR CAP**: keep edits compact `<= 765` LOC!)
  - `v2/crates/sim-story/src/agency/dynamic_ages_metrics.rs` (`326` LOC)
  - `v2/crates/sim-story/src/agency/arcs_store.rs` (`648` LOC)
  - `v2/crates/sim-story/src/agency/arcs_seed.rs` (`415` LOC)
  - `v2/crates/sim-story/src/agency/dao_lineages.rs` (`714` LOC)
- **Dedicated Regression Test File:** `v2/crates/sim-story/tests/wave22_agency_regressions.rs`
- **Fixes Required:**
  1. **`P0-1` (`agency/dynamic_ages_gp_ops.rs:260-362`):**
     - Handle BOTH `Value::Object` (preserving region values/`acc`) and `Value::Array` `regions` schemas when migrating `own_mk.regions` -> `dst_mk.regions` without wiping existing `dst_mk.regions` or orphaning unmoved regions.
     - Remove `own_mid` (`mk:<sk>`) from `db.markets` and strip `own_mid` links from `mk_links` (matching v1 `dynamic_ages_engine.gd:3539-3553`) instead of leaving a ghost `detached: true` market draining stock into stranded LT.
     - Cancel active `"announced"`/`"open"` auctions belonging to `sk` or `hq_id` via `sim_world::auctions::cancel_auction(db, &aid, "sect_fallen")` (matching v1 `dynamic_ages_engine.gd:3515-3536`).
  2. **`P1-ST18` (`agency/dynamic_ages_telemetry.rs:606-635`):** Recognize auctions settled during `S0_auctions` or player attendance (`settled_s == Some(cur_abs_season - 1)` as well as `Some(cur_abs_season)`, guarded against double-counting across ticks via a clean window `[cur_abs_season - 1, cur_abs_season]` vs `seen_auction_ids` or strictly `cur_abs_season - 1` when `settled_s` was stamped pre-rollover!) — specifically verify `S0_auctions` runs at `s_abs_before = cur_abs_season - 1` (`ticker/mod.rs:157, 211`) and `S7b_auctions` never settles open auctions in the same tick (`clearing.rs` only runs in `S0_auctions`, `bidding_lots.rs` runs during player turn at `s_abs_before`), so `settled_s == Some(cur_abs_season - 1)` captures every auction settled since the previous `S10b` tick with zero double-counting! (Keep `Some(cur_abs_season)` fallback only for direct unit tests invoking `S10b` at the exact settlement season, guarded by `counted_in_s10b` or checking `(cur_abs_season - 1)` first.)
  3. **`P1-ST19` (`agency/dynamic_ages_score.rs:475-494`):** In `active_sites`, require `pl.site.as_ref().and_then(Value::as_object).is_some_and(|m| !m.is_empty())` and `pl.hidden != Some(true)` (matching v1 `dynamic_ages_engine.gd:2837-2846`); in `completed_gp`, compare `sim_world::provinces::paying_sect(db, gp).as_deref() == Some(sect_str.as_str())` instead of `gp.founder_sect_id`.
  4. **`P1-ST20` (`agency/arcs_store.rs:564-603`):** Execute `claim_clears` BEFORE `claim_writes` in `apply_arc_updates` so same-season arc close -> forced arc seed persists the new `actor_claims` entry.
  5. **`P1-ST21` (`agency/arcs_seed.rs:48-68`):** Check BOTH `format!("{a}|{b}")` and `format!("{b}|{a}")` in `is_pair_on_cooldown` (instead of `pair_cooldown_key(a, b)` + `format!("{b}|{a}")`, which were identical 50% of the time).
  6. **`P1-ST22` (`agency/dynamic_ages_metrics.rs:36-46, 275-282`):** Add `"d"` to `demon_keys` and to `war_winner_sect_id` defender keys (`"defender_won" | "defender_win" | "failed"`), matching `wars.rs:116` `"a"`/`"d"` schema.
  7. **`P1-ST23` (`agency/dao_lineages.rs:608-713`):** In `apply_milestone_lineage_hook("take_protege")`, verify `sumon_id` still exists in `dao_lineages` before reusing it; in `pick_protege_for_lineage`, exclude spouses/sworn siblings/kin/feuds, walk the full `master_id` ancestor chain to prevent cycles, and require `c.realm_index <= m_realm` across ALL candidate tiers (not just `tier == 0`).
  8. **`P1-ST24` (`agency/dynamic_ages_telemetry.rs:316-322, 650`):** When counting `agency_event_kills`, skip `"npc_agency_death"` events where `data.get("cause").and_then(Value::as_str) == Some("war")` so Hóa Thần war casualties emitted by `wars_resolve.rs:574-612` aren't double-counted alongside `input.war_deaths`.

---

### Lane 6: `w22-r6-story-interaction` (`sim-story` Interaction — `0 P0, 6 P1`)

- **Writable Production Files (strictly disjoint):**
  - `v2/crates/sim-story/src/interaction/verbs.rs` (`767` LOC — **NEAR CAP**: extract lore-append / F7 helpers into `verb_lore.rs` (`547` LOC) / `verb_prevalidate.rs` (`723` LOC) so `verbs.rs` stays `<= 770` LOC!)
  - `v2/crates/sim-story/src/interaction/dialogue_voice.rs` (`770` LOC — **NEAR CAP**: if adding `{rumour}` substitution parameter, split helper via `#[path = "dialogue_voice_helpers.rs"]` declared inside `dialogue_voice.rs` so it stays `<= 775` LOC!)
  - `v2/crates/sim-story/src/interaction/verb_loans.rs` (`721` LOC)
  - `v2/crates/sim-story/src/interaction/verb_effects.rs` (`748` LOC)
  - `v2/crates/sim-story/src/interaction/verb_effects_ext.rs` (`559` LOC)
  - `v2/crates/sim-story/src/interaction/verb_prevalidate.rs` (`723` LOC)
  - `v2/crates/sim-story/src/interaction/verb_favour.rs` (`191` LOC)
  - `v2/crates/sim-story/src/interaction/verb_lore.rs` (`547` LOC)
- **Dedicated Regression Test File:** `v2/crates/sim-story/tests/wave22_interaction_regressions.rs`
- **Fixes Required:**
  1. **`P1-ST25` (`interaction/verbs.rs:448-475, 517, 742`):** Remove unauthored `f7.standing_pen` deduction from off-trait social verbs (matching v1 `interaction_service.gd:564-570` & `npc-traits.md` F7 / AC-NT-10), and gate `f7_raw_tm` application on `!is_nothing_new` so repeating `news`/`ask_history` on `nothing_new` never farms `tam_ma` in 0 time.
  2. **`P1-ST26` (`interaction/verb_loans.rs:334-382, 478-560`):** Update `check_loan_repay_precond` to parse `req.param` identically to `apply_loan_repay` (`"debt"`/`"tie_debt"`, `"favour"`, specific loan ID, or `"loan:<id>"` after stripping `"loan:"` prefix in BOTH precond and `apply_loan_repay`), preventing false prevalidation failures or mid-effect aborts.
  3. **`P1-ST27` core (`interaction/verb_effects_ext.rs:423-479` & `verb_prevalidate.rs:675-689`):** Remove the `.or_else(|| db.places.iter().find(|(_, pl)| eligible(pl, true)))` fallback in `reveal_unknown_place_for_actor` so `hidden: true` secret realms are never leaked and `apply_favour_boon("guide")` properly awards its `+10% cultivation_speed_pct` fallback buff when all non-hidden places in the region are already revealed. *(FoW `session.knowledge` sync is handled disjointly in Lane 1.)*
  4. **`P1-ST28` (`interaction/verb_favour.rs:157`):** Pass `verb: "help"` to `select_dialogue_line_bilingual_with_history` (matching v1 `interaction_service.gd:632` and `assets/data/npc_dialogue_lines.json`).
  5. **`P1-ST29` (`interaction/verb_lore.rs:57-70, 248-259, 533-537`, `interaction/verbs.rs:607-662`, `interaction/dialogue_voice.rs`):** Add `text_zh` resolution (`resolve_event_l10n_text(..., "zh_CN")` + `overlays.zh_cn` in `pull_unseen_news` + locale-aware `history_text` in `apply_ask_history_lore` + `zh_CN` selection in `verbs.rs:650-654`), and wire `lore_snippet` localized text into `{rumour}` interpolation when rendering `news`/`ask_history`/`command_mortals`/`drink_with` lines so bogus/duplicate rumours are never emitted.
  6. **`P1-ST30` (`interaction/verb_effects_ext.rs:549` & `interaction/verb_effects.rs:247`):** Call `sim_world::economy::outbound::release_outbound_refs(req.db, req.actor_id, iid)` and `sim_world::economy::outbound::refund_departed_item_tree(req.db, req.actor_id, iid)` before transferring whole-item ownership (`qty <= 1.0 + 1e-6`) in `apply_trade_curio_debt` (confirmed Natal Treasure) and `apply_gift` (side-tree-invested item).

---

## 4. Verification & Gate Plan (Post-Lane Merge)

1. Per-lane targeted checks (parallel-safe):
   - Lane 1: `cargo test -p sim-session --test wave22_session_regressions`
   - Lane 2: `cargo test -p sim-world --test wave22_world_regressions`
   - Lane 3: `cargo test -p sim-story --test wave22_events_l10n_regressions`
   - Lane 4: `cargo test -p sim-story --test wave22_quests_regressions`
   - Lane 5: `cargo test -p sim-story --test wave22_agency_regressions`
   - Lane 6: `cargo test -p sim-story --test wave22_interaction_regressions`
2. Serial post-merge workspace gate:
   - `python -I v2/tools/v2_check.py --only sizes,banned` (`0` files `> 780` prod LOC, `0` CR bytes, `0` unapproved allows)
   - `cargo test --workspace --manifest-path v2/Cargo.toml` (including `step_replay_oracle`, `world_econ_w16`, `story_quests_w17/w18`, `world_sects_ties_w16`)
   - Rebuild `v2/edge/sim-wasm/pkg` after all 6 lanes land before Web live-play re-verification.
