RAW_INPUT: P0=45 P1=151 P2=108 P3=50
ROOT_CAUSES: P0=25 P1=55 P2=27 P3=6 FALSE_POSITIVES=2 DUPLICATES_MERGED=239

# Round 6 Root-Cause Consolidation — Lane `RC6_05` (`sim-session`, excl. `save_sparse*.rs` & `save_world.rs`)

**Audit Scope**: `v2/crates/sim-session/src/**` and `v2/crates/sim-session/tests/**` (strictly excluding `src/save_sparse*.rs` and `src/save_world.rs`).  
**Regression Baseline**: Wave 8 checkpoint `HEAD` (`7e97463e8`) vs post-Wave 12 working tree.  
**Oracle & Data Verification**: Every finding was interrogated directly against live `v2/crates/sim-session/`, sibling crates (`sim-api`, `sim-rules`, `sim-combat`, `sim-world`, `sim-story`), live `assets/data/*.json`, and v1 oracle (`C:\Users\xphuo\IdeaProjects\my-game-oracle\src\`).

---

## 1. Executive Summary & Exact Reconciliation

### 1.1 Regression vs Pre-Existing Split by Severity & Disjoint Sub-Lane

| Severity | `[REGRESSION]` | `[PRE-EXISTING]` | Total Root Causes | Sub-Lane `5A` | Sub-Lane `5B` | Sub-Lane `5C` |
|---|---:|---:|---:|---:|---:|---:|
| **P0** | **21** | **4** | **25** | 13 (`10 REG / 3 PRE`) | 3 (`3 REG / 0 PRE`) | 9 (`8 REG / 1 PRE`) |
| **P1** | **25** | **30** | **55** | 25 (`10 REG / 15 PRE`) | 16 (`6 REG / 10 PRE`) | 14 (`9 REG / 5 PRE`) |
| **P2** | **5** | **22** | **27** | 13 (`3 REG / 10 PRE`) | 7 (`1 REG / 6 PRE`) | 7 (`1 REG / 6 PRE`) |
| **P3** | **0** | **6** | **6** | 2 (`0 REG / 2 PRE`) | 2 (`0 REG / 2 PRE`) | 2 (`0 REG / 2 PRE`) |
| **TOTAL** | **51** | **62** | **113** | **53 (`23 REG / 30 PRE`)** | **28 (`10 REG / 18 PRE`)** | **32 (`18 REG / 14 PRE`)** |

**Reconciliation Proof**:
- Total in-scope raw findings across all 17 reports: `45 + 151 + 108 + 50 = 354` (`211` from the 6 primary `sim-session` audits + `143` in-scope `sim-session` slice items from the 11 cross-cutting reports).
- Total dispositioned: `113` verified Root Causes + `2` full False Positives + `239` merged Duplicates = **`354`** (`0` dropped, `0` double-counted).
- In addition, **5 Partial False Positives** (false sub-claims embedded inside otherwise valid findings) were stripped with direct oracle proof (Section 6.2), and all purely non-`sim-session` findings encountered across the 11 cross-cutting reports are routed to **Cross-Crate Handoffs** (Section 8).

### 1.2 Per-Report Raw Input Accounting

| Source Report | Scope | P0 | P1 | P2 | P3 | Total In-Scope |
|---|---|---:|---:|---:|---:|---:|
| `R6_N11.md` | Primary (`5A`) | 9 | 12 | 8 | 3 | 32 |
| `R6_H11.md` | Primary (`5A` + 2 `5B`) | 4 | 17 | 13 | 13 | 47 |
| `R6_N12.md` | Primary (`5B`) | 2 | 11 | 7 | 2 | 22 |
| `R6_H12.md` | Primary (`5B`) | 0 | 11 | 16 | 10 | 37 |
| `R6_N13.md` | Primary (`5C`) | 4 | 12 | 7 | 2 | 25 |
| `R6_H13.md` | Primary (`5C`) | 4 | 11 | 20 | 13 | 48 |
| *Primary Subtotal* | *100% `sim-session`* | *23* | *74* | *71* | *43* | *211* |
| `R6_X02.md` | `sim-session` slice | 4 | 10 | 4 | 0 | 18 |
| `R6_X03.md` | `sim-session` slice | 3 | 10 | 5 | 1 | 19 |
| `R6_X04.md` | `sim-session` slice | 4 | 7 | 4 | 0 | 15 |
| `R6_N01.md` | `sim-session` slice | 1 | 6 | 3 | 0 | 10 |
| `R6_H01.md` | `sim-session` slice | 0 | 3 | 2 | 1 | 6 |
| `R6_N03.md` | `sim-session` slice | 0 | 5 | 3 | 1 | 9 |
| `R6_H03.md` | `sim-session` slice | 0 | 8 | 3 | 2 | 13 |
| `R6_N19.md` | `sim-session` slice | 1 | 8 | 6 | 0 | 15 |
| `R6_H19.md` | `sim-session` slice | 3 | 9 | 1 | 1 | 14 |
| `R6_N20.md` | `sim-session` slice | 4 | 6 | 5 | 1 | 16 |
| `R6_H20.md` | `sim-session` slice | 2 | 5 | 1 | 0 | 8 |
| *Cross-Cutting Subtotal* | *`sim-session` slices* | *22* | *77* | *37* | *7* | *143* |
| **GRAND TOTAL (`RAW_INPUT`)** | **All 17 reports** | **45** | **151** | **108** | **50** | **354** |

### 1.3 Strictly Disjoint Wave 13 Swarm Partition (ZERO Shared Files)

| Sub-Lane | Exclusive File Ownership | Test Placement Rule | Root Causes |
|---|---|---|---|
| **`5A`** | `src/host.rs`, `src/host_commands.rs`, `src/host_frontend.rs`, `src/host_hash.rs`, `src/host_io.rs`, `src/actions/**` | Inline `#[cfg(test)]` or `src/actions/*_tests.rs` submodules (`5A` NEVER edits `tests/**`) | **53** (`13 P0, 25 P1, 13 P2, 2 P3`) |
| **`5B`** | `src/worldgen*.rs`, `src/ticker/**`, `src/lifecycle.rs`, `src/god_mode/**`, `src/soak_runner*.rs`, `src/step_replay.rs`, `src/save.rs`, `tests/**` | Owns all `tests/**` integration tests + `5B` unit tests; integrates cross-lane regression suites | **28** (`3 P0, 16 P1, 7 P2, 2 P3`) |
| **`5C`** | `src/host_dispatch.rs`, `src/host_views.rs`, `src/views/**` | Inline `#[cfg(test)]` or `src/views/*_tests.rs` submodules (`5C` NEVER edits `tests/**`) | **32** (`9 P0, 14 P1, 7 P2, 2 P3`) |
| *Excluded* | `src/save_sparse*.rs`, `src/save_world.rs` | Separate save lane (`0` overlap) | — |

---

## 2. Cross-Worker Swarm Interface Contract Table (`5A` ↔ `5B` ↔ `5C` ↔ `sim-api` ↔ `web`)

Every parallel Wave 13 worker MUST implement against these exact locked wire/storage contracts so `5A`, `5B`, `5C`, `sim-api`, and `web` converge on first integration with zero drift.

| # | Seam / Contract | Canonical Source of Truth (Storage / Formula / DTO) | `5A` Owns | `5B` Owns | `5C` Owns | `sim-api` / `web` Handoff |
|---|---|---|---|---|---|---|
| **IC-01** | **`SetFightPrep`** | Canonical storage on `PersonDiagramRecord.{offense_talisman, defense_talisman}: Option<String>` per active preset (`default`/`foreseen`/`ambush`) mirrored into `person.extras["fight_prep"] = {"offense_prep": item_id, "defense_prep": item_id}` (or read directly from active preset `PersonDiagramRecord` by all consumers — **canonical single path: `active_preset.offense_talisman` & `active_preset.defense_talisman`**, with legacy fallback read of `extras["offense_prep"|"defense_prep"]` only for old saves). Empty/null clears that slot; both-null clears both (`Ok`, never `invalid_kind`). Each non-null item MUST be owned, `kind == "talisman"`, `!is_phu_bao`, `!reserved`, `!consigned`, `destroyed_year == null`, `qty > 0`, `category == "fight_prep"`, matching `use` (`prep_offense` / `prep_defense`), `tier <= person.realm_index`, and if `huyen_thuan_phu` requires active ward gear. | `actions/observer.rs:639-706` (validate, preserve unspecified slot on partial update, allow both-null clear, write `diag.{offense,defense}_talisman`); `actions/turn_cult_trib.rs:402-415` (read & consume from active preset `diag.{offense,defense}_talisman` after tribulation). | `tests/` round-trip integration test (`SetFightPrep` -> `FormationBoard` -> combat compile -> tribulation consume). | `views/fight.rs:155-156` (hydrate `offense_talisman`/`defense_talisman` from `preset_val`); `views/fight_compile_talismans.rs:327-385` (read active preset `diag.{offense,defense}_talisman` first, filter `!reserved && !consigned`, fallback legacy `extras`). | `web`: `FormationBoard.tsx` already reads `offense_talisman`/`defense_talisman` and sends `SetFightPrep`; verify clear button passes `None, None`. |
| **IC-02** | **`AuctionDetailView.player_entered` & `live_active`** | `player_entered = auction.status == "open" && auction.entrants.iter().any(|e| e == player_id)` (checking both `auction.entrants` and `auction.extras["player_entered"]` if persisted). `live_active` / lot `"live"` status ONLY when `auction.status == "open" && player_entered && idx == auction.current_lot_idx`. | `actions/economy.rs` (`enter_auction_cmd` persists `player_id` into `auction.entrants` via `sim-world`). | `tests/` end-to-end auction enter -> view `player_entered == true` -> bid -> settle -> claim. | `views/craft_abode.rs:423-429, 577-581` (compute real `player_entered` from `auction.entrants`; gate `live_active` on `player_entered`). | `web`: `AuctionLiveStage` automatically unlocks once `player_entered == true`; fix `bidDrafts` bleed (`R6_N20-P1-05`) in `web` lane. |
| **IC-03** | **`MarketView` cargo / shadow desk / claim-box** | **Black Market Hub**: true iff `pl.extras["black_market_hub"] == true` OR `pl.continent_id` (or `l<id>` numeric suffix) is in `gd.economy.sections["black_markets"]["hubs"][].place_id` (`42, 35, 1064` in Y200). **Cargo**: compute real `cargo_weight` and `cargo_capacity` via `sim_world::economy::market_eval::{carry_weight, carry_capacity}` (using `item_weight_unit * qty`, NEVER raw `qty`). **Shadow Desk**: read `fence_mult` from `gd.economy.sections["black_markets"]["fence_mult"]` (default `0.70`) and filter `db.world.w_world_ledgers["shadow_lots"]` to `lot.place_id == current_place_id` (and `!sold`). **Claim Box**: query BOTH `claim:{pid}` AND `claim:{current_place_id}:{pid}` for local market count; `collect_claim_box_cmd` with `auction_id: None` collects ONLY `claim:{current_place_id}:{pid}` (never remote places) and checks `item_weight_unit * qty` against `carry_capacity`. | `actions/world_misc_auction_helpers.rs:101-112` (`is_at_black_market` checks `gd.economy.black_markets.hubs`); `actions/world_misc_auction.rs:297-380` (`op_buy_shadow_lot` checks `lot.place_id == loc`); `actions/economy.rs:356-413` (`collect_claim_box_cmd` enforces `place_id == loc` & real weight). | `tests/` Y200 `l35`/`l42`/`l1064` black market view + buy + fence + local claim-box test. | `views/world_market.rs:147-184` (populate real `cargo_weight`, `cargo_capacity`, `has_shadow_desk`, `shadow_fence_mult`, `shadow_lots`, and `claim_box_count` over `claim:{loc}:{pid}` + `claim:{pid}`). | `web`: `MarketDetailPane` stock-vs-price fix (`R6_N20-P1-01`) and Auction Claim button (`R6_N20-P1-04`). |
| **IC-04** | **`DaoSideTreeDto.free_remaining`** | Formula from `sim_rules::dao::side_tree`: for every `TreeDescriptor` returned by `trees_for(gd, &lv)`, compute `free_available = free_pool_for(gd, &desc)` (or `desc.free_points`), `free_spent = free_spent_in(ranks_map)`, and `free_remaining = free_available.saturating_sub(free_spent)`. Persisted-only fallback entries (`seen_ids` miss) compute `free_available` from resolved template/layer or `free_spent` if unslotted. | `actions/dao.rs` (`apply_side_tree_rank` already honors `sim_rules::dao::side_tree` free pool — verify zero divergence). | `tests/` test: player with 0 shared `tree_points` & Lv.3 Cong Phap sees `free_remaining > 0` and allocates rank successfully. | `views/dao.rs:413-414, 473-474` (replace hardcoded `0` / `free_spent` with real `sim_rules::dao::side_tree` free-pool calculation). | `web`: `DaoDo` side-tree button automatically unlocks once `free_remaining > 0`. |
| **IC-05** | **`CharacterView.known_manuals` + 4 Empty Wave 12 Collections** | Populate ALL 5 Wave 12 collections from `WorldDb`: (1) `CharacterView.known_manuals`: all `person.techniques` entries (slotted + unslotted) with `{tech_id, name, layer, tech_kind, elements, slotted, adapted_copy}`; (2) `BarterDetailView.peers`: `BarterPeerSummaryDto` for every colocated living non-beast peer in `partner_ids`, plus real tie-opinion `partner_attitude`; (3) `EconomyDetailView.sect_treasuries`: active sects sorted by `Holder::Sect(sid)` balance desc (and uncap/paginate `spreads`); (4) `WorldLegendsView.wars`: merge `w_world_ledgers["wars"]` + active `w_wars["wars"]`; (5) `WorldLegendsView.relics`: populate from `w_world_ledgers["artifacts"]` / unique named items. | `actions/turn_cult_manuals.rs` (ensure learned manuals always insert into `person.techniques` with typed `adapted_copy`). | `tests/` Y200 view population assertions (all 5 non-empty on Y200 prestate). | `views/character.rs:246`, `views/craft_abode_extra.rs:126-205`, `views/observer_god.rs:285-287`. | `web`: `WorldLegendsTabs.tsx:195` route `s*` `holder_id` to `"sect"` (`R6_N20-P2-02`). |
| **IC-06** | **`co_residing`** | `co_residing == true` iff BOTH: (a) active `dao_lu` pin exists between `subject` and `other` (or `subject.spouse_id == Some(other.id)`), AND (b) `subject.extras["co_residing"].get(&other.id) == Some(Bool(true))` (or reciprocal `other.extras["co_residing"]`), NEVER plain town/home colocation. | `actions/story_life.rs:33-36` (verify `toggle_co_reside` requires `dao_lu` pin and toggles `extras["co_residing"][other_id]` symmetrically on both partners, syncing `home_id` only when moving in). | `tests/` toggle co-reside round-trip (`false` -> `true` -> `false`) while both stay in same town. | `views/character.rs:202-214`, `views/story.rs:635-642` (use shared `is_co_residing(db, subject, other)` checking `dao_lu` + `extras["co_residing"]`). | `web`: `relationships` & `character` buttons automatically align; also disable player-mutating buttons on foreign NPC ties (`R6_H20:P1-7`). |
| **IC-07** | **`MapSnapshot` lens normalization** | Normalize canonical lens aliases in `host_views.rs`: `"geography"|"terrain"|"biome" -> "terrain"`, `"sects"|"political"|"politics" -> "sects"`, `"qi"|"qi_density"|"density" -> "qi"`, `"trade"|"trade_routes"|"economy" -> "trade"`, `"wars"|"diplomatic"|"diplomacy" -> "wars"`, `"danger"|"danger_beasts"|"beasts" -> "danger"`, `"great_projects"|"works"|"projects" -> "great_projects"`, `"calamity"|"calamities"|"era" -> "calamity"`, `"herb"|"herbs"|"resources" -> "resources"`, `"ruins"|"secrets" -> "ruins"`. Share `collect_war_sect_ids` & `is_calamity_active` helpers with `host_dispatch.rs::world_summary()` (honoring active truces, `w_evergreen_cycles`, and `event_store.flags`). Derive `color_slot` from resolved `owner_sect_id` (not `region_holder`). | — | `tests/` assert all 9 Web UI lenses + all 10 v1 oracle lens names produce distinct non-fallback overlays and agree with `world_summary()`. | `host_views.rs:208-388`, `host_dispatch.rs:60-150` (extract shared truce-aware war & calamity helpers). | `web`: 5 previously dead lenses light up immediately without wire break. |
| **IC-08** | **`PendingModalView` & `DaoDoView.glimpse_offers`** | Priority order in `build_pending_modal_with_data`: (1) `session.life_over \|\| !player.alive` -> `LifeOver`, (2) `has_real_pending_event(&session.pending_event)` -> `Event`, (3) non-empty `session.pending_mercy` -> `Mercy`, (4) non-empty `session.pending_tribulation_reward` -> `TribulationReward` (new `sim-api` variant; until `sim-api` lands, `Event` synthetic fallback or coordinate with `sim-api` Wave 13), (5) non-empty `session.pending_way_glimpse` -> `WayGlimpse` (new `sim-api` variant), (6) non-empty `session.pending_perk_offer` -> `PerkPicker`. In `views/dao.rs:672-708`, read `offers` OR legacy `offer` OR `[way_id]`/`[pinned_way_id]` OR `preferred_ways` from `pending_way_glimpse`. | `actions/dao.rs`, `actions/turn_cult_treasures.rs`, `host_commands.rs` (always write canonical `offers` + `way_id` when creating `pending_way_glimpse`). | `tests/` assert `detect_blocker` == `PendingModalView.has_pending` across all 6 blocker states (ZERO invisible blockers!). | `views/lifecycle.rs:582-686`, `views/dao.rs:672-708`. | `sim-api`: add `PendingModalPayload::TribulationReward` & `PendingModalPayload::WayGlimpse`; `web`: render/route both modals (`R6_X04-P0-03`). |
| **IC-09** | **`GodMode` rollback hash** | `host_hash.rs` MUST exclude ephemeral checkpoint metadata keys (`"__divine_checkpoint_id"`, `"__divine_last_op_summary"`) from `session.heir_baselines` hashing so `sim_hash` is process-deterministic and save/load-invariant. `god_mode/mod.rs` MUST compute candidate post-restore hash BEFORE mutating `host` (atomic swap on match), evict the checkpoint only on success, and call `host.share_host_graphs()` on `NewGame`/`LoadTtd2`/`ImportGodotJson`/`RollbackDivineCheckpoint`. | `host_hash.rs:155-161` (skip keys starting with `"__divine_"` in `hash_ord_json`); `host_io.rs:60,88` (call `share_host_graphs()` after load/import). | `god_mode/mod.rs:151-155, 206-247, 300-315, 417-461` (pre-mutation hash check, atomic swap, `share_host_graphs()`). `tests/god_mode_rollback.rs` 2-op consecutive + post-TTD2 rollback test. | — | — |
| **IC-10** | **`combat_rankings` `k=0` midpoint** | `assets/data/combat_rankings.json` defines `k_min = -256`, `k_max = 416`, `rung_div = 32`, `ladders[r].len() = 673`. The `k = 0` anchor index is `(-k_min) as usize` (`256`), NOT `len / 2` (`336`, which is `k = +80`). Read `k_min` and `k_max` from `gd.combat_rankings.config` (default `-256`, `416`), compute `zero_idx = (-k_min).clamp(0, len - 1) as usize`, and map rung `k` to `index = (k - k_min) as usize`. | — | `ticker/gd_bridge.rs:90-104`, `soak_runner_ratings.rs:482-499`. `tests/` golden anchor test (`k=0` -> `anchors[r]`, zero `+6,992..+8,842` shift). | — | — |
| **IC-11** | **`refining_sealing` Phù Bảo** | Exact v1 schema (`item_factory.gd:2102-2127` + `talismans.gd`): `kind: Some("talisman")`, `is_phu_bao: Some(true)`, **`bound: Some(false)`** (tradable/auctionable per `sim-world/economy/outbound.rs:186` & `market_eval.rs:38`), `tier: Some(2..=max_r)`, `rarity: Some(tier + 2)`, `qty: Some(1.0)`, `charges: Some(3.0)`, `max_charges: Some(3.0)`, `v_q0`/`value` via `phu_bao_value`, `default_guard: Some("own_health_pct <= 50")`, `extras["sealed_art_id"]`, `extras["sealed_element"]`, `extras["sealed_l4_pts"]`, `extras["blind_auto_arm"] = true`, typed `maker_id: Some(pid)`. `op_multi_begin` MUST honor `args.item_id` (or art_id + materials per v1), check `sealing_exhaustion_seasons == 0`, pattern ownership, and `tier <= person.realm_index`. `op_multi_end` on active `"seal_phu_bao"` delegates to `cancel_sealing_job_inner`. `turn_cult_trib.rs` aligns armed/latch semantics with `fight_compile_phu_bao.rs` and unslots/deletes 0-charge Phù Bảo after fight. | `actions/refining.rs:133`, `actions/refining_sealing.rs:102-564`, `actions/turn_cult_trib.rs:402-460`. | `tests/` end-to-end seal Phù Bảo -> trade/auction check (`outbound_block == None`) -> combat compile (`collect_phu_bao_json == Some`) -> tribulation fire & 0-charge unslot. | `views/fight_compile_phu_bao.rs:64-79` (add `!pb_item.reserved.unwrap_or(false)` guard; consume `sealed_art_id`/`sealed_element`/`sealed_l4_pts`). | `web`: `RefiningKilnAndNamedTab` `Multi End` works immediately once `op_multi_end` delegates cleanly. |
| **IC-12** | **`turn_cult` breakthrough talisman (`pha_canh`)** | Single-source semantics (`game_session.gd:8515-8560`): remove `util_bt_bonus` completely. `extras["utility_talisman:breakthrough"]` + `extras["utility_talisman_item:breakthrough"]` ONLY supply the default/preferred armed `pha_canh` item when resolving `apply_talisman` (never double-stacked). Validate ownership, `kind == "talisman"`, `template_id == "pha_canh"`, `!is_phu_bao`, `!reserved`, `!consigned`, `destroyed_year == null`, `qty > 0`, `tier >= target_realm` (if required), and `!p.talisman_used`. Apply `breakthrough_talisman_bonus(gd)` (`+0.05`) ONCE in both `breakthrough_chance` AND `resolve_attempt`. Consume via `roll_keep`, latch `p.talisman_used = true`, and clear `utility_talisman:breakthrough` when latched or stack exhausted. | `actions/turn_cult.rs:323-456, 513-517`, `actions/refining_talisman_ops.rs:368-475`. | `tests/` test: armed `pha_canh` gives single `+5pp`, decrements `qty` by 1 (when `!kept`), clears armed flag, and cannot be reused when `talisman_used == true`. | `views/craft_abode_workshop.rs` (`TalismanItemDto` exposes `qty`, `reserved`, `consigned`, `is_phu_bao` so UI `phaCanhCount` counts real usable stacks). | `web`: `tribulation` `phaCanhCount` sums `qty` over `!reserved && !consigned && !is_phu_bao` (`R6_N19-19`, `R6_H19-16`). |
| **IC-13** | **`abode` `open_abode` / `leave_abode` / `qi["abode"]` / `is_rented` / `price_mult`** | **`open_abode`** (`game_session.gd:3594-3665`): cost = `round(linh_thach_max[realm] * abode_cost_frac)` burned via `MoneyCause::Works` (NEVER `grade_cost(1, r).max(1)` = `1 LT`), travel + 1 season; write `place.qi["abode"] = {"owner": pid, "grade": 1, "unpaid": 0, "pending": 0, "state": "open", "order": [], "dormant": []}` (JSON Object, NEVER String); insert via `db.upsert_place` + `region.places` + `place.owner_key = Some(pid)`; source `(region_id, province_id)` from `target_place_opt`; call `leave_abode` & `GreatProjects::on_player_leave_home` on old abode. **`leave_abode`**: support `abode_op: "leave_abode"` calling `sim_world::provinces::cave_abode::leave_abode` (and call it in `op_take_residence_inner` when replacing an owned cave abode). **`abode_formations.rs:245`**: ONLY write `qi["abode"]` on `pl.kind == Some("abode")` using `"owner"` (NEVER `"owner_id"`). **Works**: uncapped (`max_level: 0` sentinel), gated by `at_home`, `abode_grade.is_some()`, `slots(grade)`, `materials_per_level`, and `price_mult(grade, next_lv)` surcharge above `free_level(grade) = grade + 2`. **DTO**: `AbodeDetailView` populates `is_rented: bool` and real `price_mult(grade, next_lv)` on works & formations. | `actions/abode_beasts.rs:425-720` (`open_abode`, `leave_abode`, `take_residence`, `build_work`), `actions/abode_formations.rs:241-254`. | `tests/` open abode -> verify `qi["abode"]` object + real cost + `leave_abode` -> `claim_abode` round-trip. | `views/craft_abode.rs:280-390` (real `price_mult` surcharge, `is_rented`, `saved_lt`, valid fallback work IDs, localized plot label). | `sim-api`: add `is_rented: bool` & `#[serde(default = "default_price_mult")]` (`1.0`) on `AbodeDetailView`; `web`: remove `AbodeDetailViewExt`. |
| **IC-14** | **`RefiningRecipeDto.tier` (0-based `0..=4`)** | V1 oracle `refinery.gd:1849-1854` & `crafting_refining.json`: **0-based `tier` (`0..=4`)** across wire, DTO, `sim-rules`, and actions (`grade` on `items_named.json` stays 1..3 for craftables, indexed directly into `blueprint_min_tier[grade]` / `blueprint_min_level[grade]` matching `refinery.gd:1852`; Grade 4 or `grade + rarity_offset >= unique_rarity_min` is implicitly unique and non-craftable!). | `actions/refining.rs:250-580`, `actions/refining_quotes.rs` (switch `op_custom_forge` / `op_named_forge` to 0-based `tier: 0..=4`, delegate to `sim-rules::crafting::refinery*`, reject implicit-unique Grade 4 + non-craft `sources`, write typed `maker_id`/`reserve_arts`). | `tests/` forge all craftable named blueprints using exact `RefiningRecipeDto.tier` from `RefiningDetailView` -> 0 `invalid_tier` errors; Grade-4 unique rejected. | `views/craft_abode_workshop.rs:274-335` (keep 0-based `tier: 0..=4`, filter implicit-unique Grade 4 out of craftable blueprints). | `web`: display `T${recipe.tier + 1}` in `RefiningRecipesTab` while sending raw 0-based `recipe.tier` (`R6_H19-01`, `R6_X04-P2-07`). |
| **IC-15** | **`TalismanItemDto` & `unslot_talisman` + Utility Contexts** | Add `op: "unslot_talisman"` to `Command::TalismanOp`; make `slot_talisman` unslot Phù Bảo cleanly and preserve `it.template_id`; add `"evade"` & `"conceal"` to `VALID_UTILITY_CONTEXTS`. `TalismanItemDto` emits `qty: f64`, `is_slotted: bool`, `slot_index: Option<u32>`, `reserved: bool`, `consigned: bool`. | `actions/refining.rs:152`, `actions/economy_craft.rs:241-407`, `actions/refining_talisman_ops.rs:425-445`. | `tests/` slot -> view (`is_slotted == true`) -> unslot -> view (`is_slotted == false`) for both combat talisman & Phù Bảo; toggle `"evade"` & `"conceal"`. | `views/craft_abode_workshop.rs` (populate `qty`, `is_slotted`, `slot_index`, `reserved`, `consigned`). | `sim-api`: add `qty`, `is_slotted`, `slot_index`, `reserved`, `consigned` to `TalismanItemDto`; `web`: drop phantom ext casts. |
| **IC-16** | **Dead-Player Purse & Death Settlement** | Shared canonical death settlement (`settle_player_death_world_effects`): (1) sect departure / `force_succession`, (2) beast release (or retain if `continue` heir succession pending), (3) Cave Abode ruin, (4) `GreatProjects::on_player_death`, (5) `S8b_ties` death op + immediate flush, (6) `credit_player_death_karma_with_gd(gd)`, (7) Formula H `settle_death` BEFORE `db.switch_player(None)` whenever detaching/ending/finalizing so `dead_non_player_lt_nz == 0` ALWAYS holds! | `actions/turn_cult_trib.rs:106-164` (`end_player_life`), `actions/observer.rs:70-100` (`set_observer_mode(detach=true)`). | `lifecycle.rs:231-343, 433-460` (`handle_end_playthrough`, `handle_finalize_sandbox_death`), `ticker/helpers_player.rs:413-482` (`finalize_player_old_age_death`). `tests/` assert `dead_non_player_lt_nz == 0` across tribulation death, backlash, retirement, sandbox death, and detach. | — | — |
| **IC-17** | **Sect / Succession / Ties / SaveMeta / Unembodied Guard** | (1) `SectView.diplomacy`: scan active sects with `lord_id == Some(sect.id)`, emit `is_vassal: bool` / `status: "vassal"`; populate `SectView.treasury_shop` via `SectEconomy::treasury_stock_for` (seasonal deterministic stock + non-bound physical items). (2) `SuccessionDetailView`: `can_retire_peacefully` MUST check `realm >= max_realm && level >= level_cap(d) && detect_blocker(...).is_none()`, and emit `playthrough_mode: String`. (3) `TieRowDto`: `debt_lt` = currency LT ONLY (`amount_lt`/`lt`, else `0.0`); `debt_strength` = `debt_s(&tcfg, tie, abs_season) as f64` (`0..=100`). (4) `SaveMeta`: include `#[serde(default)] pub year: i32`. (5) Unembodied `resolve_person_id`: `actions/mod.rs` rejects empty/invalid `player_id` when `!observer_mode`; `views/mod.rs` returns `None` instead of `db.living().first()` when `requested_person_id.is_none()` and `session.player_id` is empty. | `actions/mod.rs:427-450` (remove NPC-hijack fallback), `actions/sects_shop.rs` (sync seasonal shop buy & bind manuals). | `save.rs:38-47` (`SaveMeta.year`), `tests/` covering all 5 contracts. | `views/world.rs:101-147, 219-247`, `views/lifecycle.rs:455-470`, `views/story.rs:621-632`, `views/mod.rs:194-210`. | `sim-api`: add `SectWarDto.is_vassal`, `SuccessionDetailView.playthrough_mode`, `TieRowDto.debt_strength`; `web`/`desktop`: update `TieCard`, `SuccessionActionBar`, save slot header. |

---

## 3. Verified Root Causes by Disjoint Wave 13 Sub-Lane

---

### Sub-Lane `5A` — Host Core, Commands, Frontend, Hash, I/O & Actions
**Exclusive Paths**: `src/host.rs`, `src/host_commands.rs`, `src/host_frontend.rs`, `src/host_hash.rs`, `src/host_io.rs`, `src/actions/**`  
**Counts**: `P0=13` (`10 REG / 3 PRE`), `P1=25` (`10 REG / 15 PRE`), `P2=13` (`3 REG / 10 PRE`), `P3=2` (`0 REG / 2 PRE`) — **53 Root Causes**.

#### `5A` — P0 Root Causes (13)

- **`RC5A-P0-01` `[REGRESSION]` — Level-0 alchemists locked out of all 35 recipes & `economy_craft.rs` bypasses `sim-rules::crafting::alchemy` (`dan_lo` nonexistent `craft_divider_pts`)**
  - **Files**: `actions/economy_craft.rs:69-225`, `actions/refining_quotes.rs:208`
  - **Sources**: `R6_N11:P0-1` (primary); merged `R6_X02:P1-06`, `R6_H11:P1-16`
  - **Proof**: `economy_craft.rs:69` checks `skill_lv < recipe.min_level` instead of v1 `skill_lv + 1 < recipe.min_level` (locking Lv.0 alchemists out of every recipe `min_level: 1..=9`), hardcodes quality margin/XP/cap 10, strips `dan_lo` when `fuel_base == 0`, reads nonexistent `dan_lo.perk["craft_divider_pts"]` (live `great_projects.json` has `alchemy_rho_m`/`alchemy_rho_c`/`grade_heat_m`/`fuel_floor`), and omits yield/crit/Cap #11.
  - **Fix**: Restore `skill_lv + 1 < recipe.min_level`, route `handle_craft` through `sim-rules::crafting::alchemy`, and read actual `dan_lo.perk` fields in `economy_craft.rs` & `refining_quotes.rs`.

- **`RC5A-P0-02` `[REGRESSION]` — Infinite-reuse, unowned, double-stacking breakthrough utility talisman (`pha_canh`) exploit & `resolve_attempt` mismatch**
  - **Files**: `actions/turn_cult.rs:323-456, 513-517`, `actions/refining_talisman_ops.rs:368-475`
  - **Sources**: `R6_N11:P0-2` (primary); merged `R6_H11:P0-1`, `R6_X02:P0-06`, `R6_X03:X03-05`, `R6_N03:P1-1`, `R6_H03:P1-07`
  - **Proof**: `turn_cult.rs:372-412` adds `util_bt_bonus` (`+5pp`) into `breakthrough_chance`'s `tinh_that_pp` simultaneously with `apply_talisman`, omits ownership/lock/destroyed checks, never consumes or clears `utility_talisman:breakthrough` when `use_talisman == false`, and omits `util_bt_bonus` from `resolve_attempt`.
  - **Fix**: Implement **IC-12** — delete `util_bt_bonus`, resolve armed `pha_canh` strictly as default `apply_talisman` candidate, validate item availability, consume on `!roll_keep`, latch `talisman_used`, and clear armed flag.

- **`RC5A-P0-03` `[REGRESSION]` — `op_artifact_upgrade` omits `base_value` in `RefineRequest`, overcharging fuel `4.0x–8.33x` (+ non-atomic `debit_kiln_quote`)**
  - **Files**: `actions/refining_talisman.rs:166-181`, `actions/refining_quotes.rs:85-99`
  - **Sources**: `R6_N11:P0-3` (primary); merged `R6_H11:P2-4`
  - **Proof**: `items_artifacts.json` `bases[].base_value` spans `12..=25`; `op_artifact_upgrade` leaves `base_value` unset (`100.0` default). `debit_kiln_quote` burns `fuel` before `gp_fee`, losing `fuel` if the second burn fails.
  - **Fix**: Resolve real `base_value` from `gd.items_artifacts.bases` into `RefineRequest`; pre-check combined `fuel + gp_fee` balance atomically in `debit_kiln_quote`.

- **`RC5A-P0-04` `[REGRESSION]` — Refining actions bypass `sim-rules::crafting::refinery*` (1-based vs 0-based `tier` breaks 176/176 named blueprints, linear stats/values, grade-0 skip, mass-forging 27 Grade-4 implicit-unique relics)**
  - **Files**: `actions/refining.rs:250-580`, `actions/refining_talisman.rs:556`, `actions/turn_cult_manuals.rs:181`
  - **Sources**: `R6_N11:P0-4` (primary); merged `R6_X02:P1-07`, `R6_H19:H19:01`, `R6_N19:N19:21`, `R6_X04:X04:P2-07`
  - **Proof**: Live `refinery.gd:1849` uses 0-based `tier` (`0..=4`), matching `RefiningRecipeDto.tier`, whereas `op_named_forge`/`op_custom_forge` enforce 1-based `1..=5`, failing 100% (176/176) of Web UI blueprint clicks. Both hardcode broken linear stats/values (`10*tier`, 100x–6,000x off at T4–T5), never roll grade on custom forge, check only `ndef.unique` (missing 27 Grade-4 implicit uniques where `grade + rarity_offset >= unique_rarity_min = 5` & non-craft `sources`), and write `maker_id`/`reserve_arts` into `extras` instead of typed `ItemRecord` fields.
  - **Fix**: Implement **IC-14** — standardize on 0-based `tier: 0..=4`, delegate stat/value/grade/affix generation to `sim-rules::crafting::refinery*`, enforce `is_craftable_named` (blocking `ndef.unique || grade + rarity_offset >= unique_rarity_min || non-craft sources`), and populate typed `ItemRecord.{maker_id, reserve_arts}`.

- **`RC5A-P0-05` `[REGRESSION]` — Action/Tribulation half of 4-way `SetFightPrep` disconnect (unvalidated writes, rejects both-null clear, wipes omitted slot, wrong `turn_cult_trib.rs` read key)**
  - **Files**: `actions/observer.rs:639-706`, `actions/turn_cult_trib.rs:402-415`
  - **Sources**: `R6_N11:P0-5` (primary); merged `R6_X02:P0-01`
  - **Proof**: `observer.rs:639-706` writes `diag.{offense,defense}_talisman` with zero `fight_prep`/`use`/`tier`/`shield_ward` checks, returns `invalid_kind` when both args are `None` (breaking Clear), and overwrites omitted slots. `turn_cult_trib.rs:402-415` reads `extras["fight_prep"]["offense_prep"|"defense_prep"]`, never finding saved prep.
  - **Fix**: Implement **IC-01** (`5A` side) in coordination with `RC5C-P0-02`.

- **`RC5A-P0-06` `[REGRESSION]` — Phù Bảo sealing broken end-to-end (drops `args.item_id`, writes `kind: "phu_bao"` & `bound: Some(true)`, omits exhaustion/pattern/`tier<=realm` & `sealed_*` fields, `op_multi_end` dead-ends)**
  - **Files**: `actions/refining.rs:133`, `actions/refining_sealing.rs:102-564`
  - **Sources**: `R6_N11:P0-6` (primary); merged `R6_N11:P1-6`, `R6_H11:P3-7`, `R6_X02:P0-05` (valid parts; `bound: true` rejected as `PFP-03`), `R6_X04:X04:P1-10`, `R6_N19:N19:09`, `R6_H19:H19:04`
  - **Proof**: V1 `item_factory.gd:2102-2127` sets `kind: "talisman"`, `is_phu_bao: true`, **`bound: false`**, `sealed_art_id`, `sealed_element`, `sealed_l4_pts`, `charges = max_charges = 3`. Live `refining_sealing.rs` drops `args.item_id`, skips exhaustion/pattern/`tier<=realm`, zeroes `talisman_success_total`/`seat_hall_success`, hardcodes XP, mutates stack before `ItemId::from_u32`, emits `kind: "phu_bao"` & `bound: Some(true)` (breaking `outbound_block` & `market_eval`), and `op_multi_end` unconditionally returns `Err("sealing_job_active")`.
  - **Fix**: Implement **IC-11** (`5A` side).

- **`RC5A-P0-07` `[PRE-EXISTING]` — Sect shop mints unbound `diagram_manual` / `cong_phap` items for `0 LT` (contribution-to-LT printing exploit)**
  - **Files**: `actions/sects_shop.rs:208-265, 376-403`
  - **Sources**: `R6_N11:P0-7`
  - **Proof**: Seasonal sect shop issues unbound manuals for contribution (`0 LT`); player walks 1 tile outside sect HQ and fences/pawns for up to `21,600 LT`.
  - **Fix**: Mark contribution-only sect-issued manuals `bound: Some(true)` (or enforce `sect_owner_id` outbound rules + v1 pricing per `sect_economy.gd`).

- **`RC5A-P0-08` `[REGRESSION]` — `collect_claim_box_cmd` with `auction_id: None` globally teleports auction winnings across the continent & uses `it.qty` instead of cargo weight**
  - **Files**: `actions/economy.rs:356-413`
  - **Sources**: `R6_N11:P0-8` (primary); merged `R6_H11:P1-4`, `R6_N20:N20:P1-04`
  - **Proof**: When `auction_id` is `None`, collects every `claim:*:<pid>` regardless of `player.location_id` and sums raw `it.qty` instead of `item_weight_unit * qty`.
  - **Fix**: Implement **IC-03** (`5A` claim-box half): require local `claim:<loc>:<pid>` (plus legacy `claim:<pid>` only at matching place) and enforce `sim_world::economy::market_eval::{carry_weight, carry_capacity}`.

- **`RC5A-P0-09` `[REGRESSION]` — `op_open_abode` charges `1 LT`, writes `qi["abode"] = "<pid>"` string, bypasses `upsert_place`/`region.places`/`owner_key`, copies wrong `(region_id, province_id)`; `abode_formations.rs` corrupts towns with wrong `"owner_id"`; missing `leave_abode` op & `op_take_residence_inner` leaks prior abode**
  - **Files**: `actions/abode_beasts.rs:425-565`, `actions/abode_formations.rs:241-254`
  - **Sources**: `R6_N11:P0-9` (primary); merged `R6_H11:P1-17`, `R6_H11:P3-8`, `R6_X03:X03:06`, `R6_H19:H19:05`
  - **Proof**: `abode_beasts.rs:440` charges `grade_cost(1, r).max(1)` (`1 LT`) instead of `round(linh_thach_max[r] * abode_cost_frac)` (`game_session.gd:3594`); L461 writes `qi["abode"] = "<pid>"` string (breaking `cave_abode::leave_abode` & `claim_abode`), omits `upsert_place`/`region.places`/`owner_key`, copies `(region_id, province_id)` from `p.location_id` instead of `target_place_opt`. `abode_formations.rs:245` writes `qi["abode"]` on non-abode towns using `"owner_id"` instead of `"owner"`. `op_take_residence_inner` overwrites `home_id` without calling `leave_abode`, and `abode_op: "leave_abode"` is unhandled.
  - **Fix**: Implement **IC-13** (`5A` side).

- **`RC5A-P0-10` `[PRE-EXISTING]` — `resolve_person_id` fallback lets `guard_wave3_command` hijack arbitrary living NPCs on 30+ mutating handlers when `player_id` is empty/invalid**
  - **Files**: `actions/mod.rs:427-450`
  - **Sources**: `R6_H11:P0-2`
  - **Proof**: When `!observer_mode` and `session.player_id` is empty or invalid, `guard_wave3_command` passes and downstream mutating handlers call `resolve_person_id(None, ...)` -> `db.living().first()`, silently mutating an arbitrary NPC.
  - **Fix**: Implement **IC-17(5)** (`5A` side): reject any player-mutating command in `guard_wave3_command` unless `session.player_id` parses to a living `PersonId` with `p.is_player`.

- **`RC5A-P0-11` `[PRE-EXISTING]` — Action-side dead-player purse stranded (`dead_non_player_lt_nz > 0`) & incomplete death settlement in `end_player_life` and `set_observer_mode(detach=true)`**
  - **Files**: `actions/turn_cult_trib.rs:106-164`, `actions/observer.rs:70-100`
  - **Sources**: `R6_X03:X03:04` (primary `5A` half; paired with `RC5B-P0-03`)
  - **Proof**: `end_player_life` skips `settle_death`, sect departure/`force_succession`, beast release, Cave Abode ruin, `GreatProjects::on_player_death`, `S8b_ties` death op flush, and drops `gd` on karma credit. `set_observer_mode(detach=true)` calls `switch_player(None)` on a dead player without settling their purse, stranding stones on `Holder::Npc(dead_pid)`.
  - **Fix**: Implement **IC-16** (`5A` side).

- **`RC5A-P0-12` `[REGRESSION]` — `host_hash.rs` hashes process-global `AtomicU64` `__divine_checkpoint_id` & `__divine_last_op_summary` into `sim_hash`, causing 100% God Mode rollback failure & cross-process/TTD2 hash drift**
  - **Files**: `host_hash.rs:155-161`
  - **Sources**: `R6_X03:X03:02` (primary `5A` half; paired with `RC5B-P0-01`)
  - **Proof**: `host_hash.rs:155` hashes all of `s.heir_baselines` verbatim including `"__divine_checkpoint_id"` (process-global `AtomicU64`) and `"__divine_last_op_summary"`, which `god_mode/mod.rs:212-217` and `host_io.rs:100` strip.
  - **Fix**: Implement **IC-09** (`5A` side): skip all keys starting with `"__divine_"` when hashing `s.heir_baselines`, and call `self.share_host_graphs()` in `host_io.rs` after `load_ttd2_bytes` & `import_godot_json_bytes`.

- **`RC5A-P0-13` `[REGRESSION]` — `is_at_black_market` ignores `gd.economy.sections["black_markets"]["hubs"]`, rejecting Shadow Desk operations at all 3 Y200 black market hubs (`l35`, `l42`, `l1064`)**
  - **Files**: `actions/world_misc_auction_helpers.rs:101-112`
  - **Sources**: `R6_N20:N20:P0-02` (primary `5A` half); merged `R6_H20:H20:P0-2` (paired with `RC5C-P0-03`)
  - **Proof**: `is_at_black_market` checks only `pl.extras["black_market_hub"]` / `mk_rec.fields["shadow_desk"]`, ignoring `gd.economy.sections["black_markets"]["hubs"]` (`[42, 35, 1064]` in Y200 where `y200_prestate.json` lacks the `extras` tag).
  - **Fix**: Implement **IC-03** (`5A` black-market half): check `pl.extras["black_market_hub"]` OR `pl.continent_id` / numeric suffix in `gd.economy.sections["black_markets"]["hubs"]`.

#### `5A` — P1 Root Causes (25)

- **`RC5A-P1-01` `[PRE-EXISTING]`** — `TurnVerb::Mission` hard-blocks sectless wanderers from bounty boards, and `handle_run_turn_verb` ignores `season_time_used` allowing double-season AP (`host_commands.rs:516-547, 626`). *(Sources: `R6_N11:P1-1`, `R6_H11:P1-11`, `R6_X03:X03:09`)*
- **`RC5A-P1-02` `[REGRESSION]`** — `pending_breakthrough_followup` orphaned & idle season/story hooks skipped on `"way"` tribulation reward (`host_commands.rs:245-305`, `actions/turn_cult_rewards.rs:88`). *(Sources: `R6_N11:P1-2`, `R6_H11:P1-1`)*
- **`RC5A-P1-03` `[PRE-EXISTING]`** — Partial-season free-action exploit (`spent >= 1.0` instead of `spent + cost > 1.0`) & missing `ctx.session.season_time_used` sync across 13 action paths (`actions/economy_craft.rs`, `actions/refining*.rs`, `actions/world_misc_ops.rs`, `actions/abode_beasts.rs`, `actions/turn_cult.rs`). *(Sources: `R6_N11:P1-3`)*
- **`RC5A-P1-04` `[REGRESSION]`** — Empty/shell `pending_event` gating inconsistency across 6 callsites, `load_ttd2_bytes` leaks `pending_event` onto observer saves, and `import_godot_json_bytes` skips `seed_investment` & `deliver_pending_event` (`host_io.rs:51-112`, `host_commands.rs`, `actions/mod.rs`). *(Sources: `R6_N11:P1-4`, `R6_N11:P2-6`, `R6_X03:X03:18`)*
- **`RC5A-P1-05` `[REGRESSION]`** — `raise_diagram` undercharges `12x–1,100x` & allows Cap #15 to exceed diagram `max_level` (`actions/observer.rs:510-542`). *(Sources: `R6_N11:P1-5`)*
- **`RC5A-P1-06` `[PRE-EXISTING]`** — Spirit Beast & Insect Colony action defects: unlimited hatch, missing `linh_can`, `natal_bond_years` vs `bond_years` split-brain, `feed_beast_core` requires nonexistent `kind == "beast_core"` instead of `resource_kind == "beast"` / elemental herbs (`beast_keeper.gd:246-285`), zero-material 100%-success `evolve_swarm` & hardcoded `advance_beast`, dead beasts toggleable active (`actions/beasts_colonies.rs:193-581`, `actions/abode_beasts.rs:40-170`). *(Sources: `R6_N11:P1-7`, `R6_H11:P1-9`, `R6_H11:P1-10`, `R6_X02:P1-08`)*
- **`RC5A-P1-07` `[PRE-EXISTING]`** — `op_barter_tier1` arbitrary-value arbitrage (`it.value.unwrap_or(10.0)`) & bypasses Tier-2 non-fungible/unique/attitude/markup guards (`actions/world_misc_auction.rs:20-153`). *(Sources: `R6_N11:P1-8`, `R6_H11:P1-15`, `R6_X03:X03:08`)*
- **`RC5A-P1-08` `[REGRESSION]`** — `op_commission_gp` hardcodes 5 bogus project kind IDs & rejects 7 real `great_projects.json` kinds (`actions/world_misc_travel.rs:193-258`). *(Sources: `R6_N11:P1-9`, `R6_H11:P0-4`)*
- **`RC5A-P1-09` `[PRE-EXISTING]`** — `op_toggle_gp_access` implements wrong mechanic, `gp_access_toggles` has zero gameplay readers, and unauthorized `open == false` returns fake `ack` (`actions/world_misc_travel.rs:299-378`). *(Sources: `R6_N11:P1-10`, `R6_N20:N20:P2-06`)*
- **`RC5A-P1-10` `[PRE-EXISTING]`** — `learn_manual_cmd` skips `standing_by_rank` gate & 3.2x underprices Tier-3 Thiên Giai Công Pháp; `world_misc_sect.rs` skips `check_member_standing_ok` (`actions/sects_shop.rs:429-565`, `actions/world_misc_sect.rs:13-165`). *(Sources: `R6_N11:P1-11`, `R6_H11:P1-14`)*
- **`RC5A-P1-11` `[PRE-EXISTING]`** — `barter_commit_cmd` never calls `refund_item_tree`, permanently destroying Đạo Đồ `tree_points` (`actions/economy.rs:189-209`). *(Sources: `R6_N11:P1-12`, `R6_X02:P1-10`)*
- **`RC5A-P1-12` `[REGRESSION]`** — `SetStorytellerRules` unconditionally permits `bypass_caps = true` / dial mutations mid-run in Mortal mode without marking `session.cheated` (`actions/observer.rs:173-218`). *(Sources: `R6_N11:P2-8`, `R6_H11:P0-3`)*
- **`RC5A-P1-13` `[PRE-EXISTING]`** — `challenge_head_cmd` mutates world state before returning `Reply::Error` -> `host_commands.rs:414-422` skips `recompute_sim_hash()`, leaving stale `sim_hash` (`host_commands.rs:414-422`, `actions/sects.rs:464-485`). *(Sources: `R6_H11:P1-2`)*
- **`RC5A-P1-14` `[PRE-EXISTING]`** — `meditate_heart_demon` hijacks `person.heart_demon_used` (F7 interaction cap) & hardcodes `6..10` instead of reading `gd.session_actions` / home abode grade (`actions/turn_cult.rs:615-658`). *(Sources: `R6_N03:P1-3` valid half; "0 seasons" rejected as `PFP-01`)*
- **`RC5A-P1-15` `[PRE-EXISTING]`** — Capabilities #22 (*Hồi Quang Phản Chiếu*) and #23 (*Thiêu Thọ Phá Cảnh*) unwired in `attempt_breakthrough` (`actions/turn_cult.rs:403-485`). *(Sources: `R6_H11:P1-3`, `R6_X02:P1-05`, `R6_N03:P1-5`, `R6_H03:P1-03`)*
- **`RC5A-P1-16` `[REGRESSION]`** — Phù Bảo latch/armed contradiction blocks firing in tribulation, burned 0-charge Phù Bảo left slotted/undeleted, hardcoded `fight_stock_cap = 3`, missing `sanctuary_bonus_rest_pulses`, free sanctuary mitigation (`_gp_fee` discarded), and unstored `trib_*` `replay_fight_id` (`actions/turn_cult_trib.rs:258-505`). *(Sources: `R6_X02:P1-01`, `R6_X02:P1-02`, `R6_H11:P3-10`)*
- **`RC5A-P1-17` `[PRE-EXISTING]`** — `corroborate_clue` & `track_set_rumor` spend 0 LT and 0 seasons (`actions/world_misc_ops.rs:12-100`). *(Sources: `R6_H11:P1-5`)*
- **`RC5A-P1-18` `[REGRESSION]`** — `talisman_op: "unslot_talisman"` missing, `handle_slot_talisman` fails to unslot Phù Bảo & mislabels `template_id`, and `VALID_UTILITY_CONTEXTS` omits `"evade"` & `"conceal"` (`actions/refining.rs:152`, `actions/economy_craft.rs:241-407`, `actions/refining_talisman_ops.rs:425-445`). *(Sources: `R6_H11:P1-8`, `R6_H11:P2-5`, `R6_H11:P2-6`, `R6_N19:N19:18`, `R6_H19:H19:06`, `R6_H19:H19:07`; **IC-15** `5A` half)*
- **`RC5A-P1-19` `[PRE-EXISTING]`** — `diagram` manual learning skips `GameData`/`realm_min`/`skill_min` checks & `turn_cult_manuals.rs` ignores typed `it.adapted_copy` (`actions/turn_cult_manuals.rs:156-168, 274`). *(Sources: `R6_H11:P1-13`)*
- **`RC5A-P1-20` `[REGRESSION]`** — `abode_herbs::pay_seed_cost_local` transfers stones into phantom ledger pool `pool:mk:s*` (double `"mk:"` prefix) & broken region market check (`actions/abode_herbs.rs:106-166`). *(Sources: `R6_X03:X03:07`)*
- **`RC5A-P1-21` `[PRE-EXISTING]`** — `ObserverWatch` & `ObserverPinReplay` disconnected from `WorldDb`, wiped on `TTD2` load breaking save/load `sim_hash`, and `observer_watch` accepts arbitrary unvalidated `watch_kind` with no cap (`actions/observer.rs:111-167`, `host_io.rs`). *(Sources: `R6_X03:X03:10`, `R6_H11:P2-13`)*
- **`RC5A-P1-22` `[PRE-EXISTING]`** — `fated_continue_generation` is never initialized or incremented in `succeed_life_cmd`, making `"continue_generation"` achievement permanently unreachable (`actions/story_life.rs:333`). *(Sources: `R6_X03:X03:15`)*
- **`RC5A-P1-23` `[PRE-EXISTING]`** — `OP_REATTUNE_ART` routed to `OP_TEMPER_A` with hardcoded cost & 0.5 season instead of v1 `reattune_art` (`actions/refining_talisman.rs:350-369`). *(Sources: `R6_H11:P1-7`)*
- **`RC5A-P1-24` `[REGRESSION]`** — `host_frontend.rs` `"quiet"` auto-pause preset unconditionally clobbers explicit user overrides, `outliner_pins`/`focus_baselines` dual-field pin resurrection on empty-list clear, and `"2x"` speed allowlist drift (`host_frontend.rs:176-269`). *(Sources: `R6_N11:P3-1`, `R6_N01:N01:12`, `R6_H01:P1-3`, `R6_H01:P2-1`)*
- **`RC5A-P1-25` `[REGRESSION]`** — `attempt_breakthrough` burns `pavilion_fee` instead of paying holding sect & fails to refund it on tribulation error rollback (`actions/turn_cult.rs:395-401, 464-480`). *(Sources: `R6_N11:P3-3`, `R6_H03:P1-06`, `R6_X02:P2-03` valid half, `R6_X03:X03:24`)*

#### `5A` — P2 & P3 Root Causes (15)

- **`RC5A-P2-01` `[PRE-EXISTING]`** — `op_raise_abode` allows multiple paid raises in one season (`actions/abode_beasts.rs`). *(Sources: `R6_N11:P2-1`)*
- **`RC5A-P2-02` `[PRE-EXISTING]`** — `op_build_work` & `op_fund_building` impose fabricated `max_level = 5` caps (contradicting uncapped `map_works.json` + `price_mult`), and `op_build_work` omits `at_home`, `slots(grade)`, `price_mult`, and `materials` (`actions/abode_beasts.rs:641-720`, `actions/world_misc_travel.rs`). *(Sources: `R6_N11:P2-2`)*
- **`RC5A-P2-03` `[PRE-EXISTING]`** — `economy_herbs.rs` & `abode_herbs.rs` bypass `sim-rules/src/crafting/herbs.rs` (wrong `plot_cap`, hardcoded rarity caps `[3,4,5,6,6]`, float JSON `plot: 0.0` missed by `as_u64()`, missing `qty > 0` & `it.lost != Some(true)` guards across item-use actions) (`actions/economy_herbs.rs`, `actions/abode_herbs.rs`, `actions/turn_cult.rs:44-56`, `actions/world_misc.rs:162`). *(Sources: `R6_N11:P2-3`, `R6_X02:P2-04`, `R6_H11:P2-2`, `R6_H11:P2-3`, `R6_H11:P2-7`, `R6_H11:P3-3`)*
- **`RC5A-P2-04` `[PRE-EXISTING]`** — Unwired/dead-write action state (`op_abode_sleep`, `abode_vein_cores`, `plain_art_order`, `advisor_prep_preset`) + `player_owns_art` diagram-slot fallback retains sold/destroyed artifact arts (`actions/observer.rs:269,393`, `actions/abode_beasts.rs`, `actions/world_misc.rs`). *(Sources: `R6_N11:P2-4`, `R6_H11:P2-9`)*
- **`RC5A-P2-05` `[PRE-EXISTING]`** — `host_hash.rs` omits major mutable sim state (`events`, `ratings`, `quests`, `great_projects`, `auctions`) & `hash_opt_json` omits `None` presence tag (`host_hash.rs:140-288`). *(Sources: `R6_N11:P2-5`, `R6_H11:P3-12`)*
- **`RC5A-P2-06` `[REGRESSION]`** — `TurnVerb::Travel` fires `on_arrive` when blocker already open, `RetreatUntilRipe` burns 1 season when herbs already ripe, and `Command::PassSeason { observer_only }` discards `observer_only` wire field (`host_commands.rs`). *(Sources: `R6_N11:P2-7`, `R6_H01:P2-4`)*
- **`RC5A-P2-07` `[REGRESSION]`** — `actions/dao.rs:620` passes `&manuals.tags` instead of `&manuals.tech_kinds` to `way_meets_requirement_with_techs`, `turn_cult_treasures.rs:627` calls `meets_requirement` with empty `tech_kinds`, and `consume_respec_pills` doesn't sort stacks by `ItemId` (`actions/dao.rs:620`, `actions/dao_helpers.rs:14-48`, `actions/turn_cult_treasures.rs:627`). *(Sources: `R6_X02:P2-01`, `R6_N03:P2-2`, `R6_H03:P2-01`, `R6_H03:P2-03`, `R6_H03:P2-05`)*
- **`RC5A-P2-08` `[REGRESSION]`** — `op_set_talisman_guard` corrupts slot 0's guard when targeting a Phù Bảo or non-zero slot by `item_id` (`actions/refining_talisman_ops.rs`). *(Sources: `R6_X02:P2-02`)*
- **`RC5A-P2-09` `[PRE-EXISTING]`** — Unbounded `f64.floor() as i64` saturation & fractional `< 1.0` `bid_lt` flooring to `0`, plus omitted `auction_proxy_bid` `bid_lt` defaulting to `100` (`actions/economy.rs:195,246,313`, `actions/world_misc.rs:52-63`). *(Sources: `R6_N11:P3-2`, `R6_H11:P2-1`, `R6_H01:P3-5`)*
- **`RC5A-P2-10` `[PRE-EXISTING]`** — `op_buy_shadow_lot` omits hub `place_id == location_id` check & stores `maker_id` in `extras` instead of typed field (`actions/world_misc_auction.rs:297-380`, `actions/world_misc_auction_helpers.rs:45`). *(Sources: `R6_H11:P2-8`)*
- **`RC5A-P2-11` `[PRE-EXISTING]`** — `op_scavenge_ruin` fallback spawns unconstrained high-rarity materials & checks `+1` cargo for `1..=2` drop (`actions/world_misc_ops.rs:186-276`). *(Sources: `R6_H11:P2-10`)*
- **`RC5A-P2-12` `[PRE-EXISTING]`** — Missing location/affiliation gates on `atone_cmd`, `challenge_head_cmd`, and `great_project_action_cmd` (`actions/sects.rs:145,435`, `actions/story_life.rs:71-116`). *(Sources: `R6_H11:P2-11`, `R6_H11:P2-12`)*
- **`RC5A-P2-13` `[PRE-EXISTING]`** — Fresh character's synthesized starter diagram not persisted -> `PlaceDiagramArt` fails before explicit `SelectDiagram` (`actions/observer.rs`). *(Sources: `R6_N19:N19:16`)*
- **`RC5A-P3-01` `[PRE-EXISTING]`** — `host_commands.rs` minor hardening: `WorldMiscOp` match without `.trim()`, `retreat_max_seasons` `u64 as u32` truncation before clamp, unbounded `practice_fights` map (`host_commands.rs:199, 604-608, 702`). *(Sources: `R6_H11:P3-1`, `R6_H11:P3-2`, `R6_H11:P3-11`)*
- **`RC5A-P3-02` `[PRE-EXISTING]`** — Minor action fallback & hygiene items: stale `realm_scale_penalty` (`0.25` vs `0.1`), stale dataless promotion fallback, unconditional `owner_mult` in `op_teleport`, duplicate perk offers in `succeed_life_cmd` (`actions/turn_cult_items.rs:244`, `actions/sects.rs:110-125`, `actions/world_misc_travel.rs:134-143`, `actions/story_life.rs:309`). *(Sources: `R6_H11:P3-4`, `R6_H11:P3-5`, `R6_H11:P3-9`, `R6_H11:P3-13`)*

---

### Sub-Lane `5B` — Worldgen, Ticker, Lifecycle, God Mode, Soak Runner, SaveMeta & Tests
**Exclusive Paths**: `src/worldgen*.rs`, `src/ticker/**`, `src/lifecycle.rs`, `src/god_mode/**`, `src/soak_runner*.rs`, `src/step_replay.rs`, `src/save.rs`, `tests/**`  
**Counts**: `P0=3` (`3 REG / 0 PRE`), `P1=16` (`6 REG / 10 PRE`), `P2=7` (`1 REG / 6 PRE`), `P3=2` (`0 REG / 2 PRE`) — **28 Root Causes**.

#### `5B` — P0 Root Causes (3)

- **`RC5B-P0-01` `[REGRESSION]` — `RollbackDivineCheckpoint` fails 100% with `checkpoint_hash_mismatch` on 2nd+ consecutive God Mode op or post-save/load op, mutates host before verify, leaks slot, and drops `share_host_graphs`**
  - **Files**: `god_mode/mod.rs:151-155, 206-247, 300-315, 417-461`
  - **Sources**: `R6_N12:N12:01` (primary); merged `R6_N12:N12:14`, `R6_H12:P2-01` (paired with `RC5A-P0-12`)
  - **Proof**: `capture_divine_checkpoint` strips `__divine_*` from `clean_session` yet stores `snap.sim_hash = host.sim_hash()` (computed WITH `__divine_*`). `restore_latest_checkpoint` overwrites `host` in-place before comparing hashes, leaves `host` half-mutated on error, never evicts the slot, and fails to re-call `share_host_graphs()`.
  - **Fix**: Implement **IC-09** (`5B` side): verify hash on candidate state before mutating `host` (atomic swap), evict slot on success, and call `host.share_host_graphs()` on restore (and in `NewGame` / `lifecycle.rs`).

- **`RC5B-P0-02` `[REGRESSION]` — Asymmetric `combat_rankings.json` ladder (`k_min = -256`, `k_max = 416`, len `673`) sliced around wrong midpoint `half = 336` instead of `k = 0` at index `256`, shifting all Elo ratings by `+6,992..+8,842`**
  - **Files**: `ticker/gd_bridge.rs:90-104`, `soak_runner_ratings.rs:482-499`
  - **Sources**: `R6_N12:N12:02`
  - **Proof**: Live `assets/data/combat_rankings.json` specifies `k_min = -256`, `k_max = 416`, `rung_div = 32`, `ladders[r].len() = 673` (`index = k - k_min`, so `k = 0` is index `256`). Both files slice around `len / 2 = 336` (`k = +80`), systematically inflating ratings by `+6,992..+8,842` Elo.
  - **Fix**: Implement **IC-10** — read `k_min`/`k_max` from `gd.combat_rankings.config` and center ladders strictly at `zero_idx = (-k_min) as usize`.

- **`RC5B-P0-03` `[REGRESSION]` — `handle_end_playthrough` & `handle_finalize_sandbox_death` skip Formula H `settle_death` & beast release (stranding dead purse `dead_non_player_lt_nz > 0`), detach living hosts on sandbox finalize, and skip `life_over` guard on `retire_peacefully`**
  - **Files**: `lifecycle.rs:231-343, 433-460`, `ticker/helpers_player.rs:413-482`
  - **Sources**: `R6_N12:N12:04` (primary); merged `R6_H12:P1-06`, `R6_H11:P3-6` (paired with `RC5A-P0-11`)
  - **Proof**: Both functions call `db.switch_player(None)` without settling remaining player purse onto `settle_death` or releasing beasts; `handle_finalize_sandbox_death` runs even when the player is still alive (`!p.alive` not checked) and sets `life_over = true` / `"ended"`; `retire_peacefully` lacks a `life_over` guard.
  - **Fix**: Implement **IC-16** (`5B` side): guard `handle_finalize_sandbox_death` on `!p.alive || session.life_over`, guard `retire_peacefully` on `!session.life_over`, and run shared death settlement + `settle_death` before detaching.

#### `5B` — P1 Root Causes (16)

- **`RC5B-P1-01` `[REGRESSION]`** — `S3_sects` `war_deaths` is discarded and hardcoded to `0_u64` into `S10b_dynamic_ages` (`ticker/mod.rs:484-494`). *(Sources: `R6_N12:N12:03`, `R6_H12:P1-02`, `R6_X03:X03:11`)*
- **`RC5B-P1-02` `[PRE-EXISTING]`** — `generate_world` writes `"w_meta"` under `w_world_ledgers` and leaves `db.world.w_meta = None`, collapsing downstream seed resolution (`worldgen.rs:566-578`). *(Sources: `R6_N12:N12:05`)*
- **`RC5B-P1-03` `[PRE-EXISTING]`** — `fill_ordinary_population` spawns ~3,100 ordinary NPCs without builds, `npc_traits`, or real `power`, hardcodes gender, ignores `sect.capacity`, and assigns high-realm elders to minor sects (`worldgen.rs:340-476`). *(Sources: `R6_N12:N12:06`, `R6_H12:P2-04`)*
- **`RC5B-P1-04` `[PRE-EXISTING]`** — `op_edit_sect_politics` & `op_edit_sect_treasury` mutate fallen sects, leave split-brain war/`"peace"` state on truce decline, and duplicate rebellion wars; `op_shatter_sect` checks non-`mk:{sid}`/HQ markets yet only deletes `mk:{sid}` and overwrites dead historical members (`god_mode/ops_world_sects.rs:35-272`, `god_mode/ops_world_shatter.rs:147-162, 251-260, 385-400`). *(Sources: `R6_N12:N12:07`, `R6_H12:P1-09`, `R6_H12:P1-10`, `R6_H12:P3-05`)*
- **`RC5B-P1-05` `[REGRESSION]`** — Dao Do Cap #7 (`0.85` vs `0.75`, missing `cd_warmup`/`at_home`) & Cap #8 (`0.35` vs `0.50`) hardcode wrong constants vs `dao_do_capabilities.json`; missing *Sun That Never Sets* per-season `+1 dao_tam` (`ticker/helpers.rs:177, 224`). *(Sources: `R6_N12:N12:08`, `R6_H12:P1-03`, `R6_N03:P1-4`, `R6_H03:P1-01`, `R6_H03:P1-02`, `R6_H03:P1-04`)*
- **`RC5B-P1-06` `[PRE-EXISTING]`** — Double-counted and location-unbounded home formation density (`tu_linh` summed in `abode_bonus` AND `StatSheet` Phase 3) + hardcoded `land_match_mult = 1.0` in seasonal cultivation (`ticker/helpers_player.rs:31-97`, `ticker/helpers.rs:165-175`). *(Sources: `R6_N03:P1-2`)*
- **`RC5B-P1-07` `[PRE-EXISTING]`** — `starting_herbs` unit mismatch (`age` in years vs `mature_age` in seasons) makes `gia_toc` starting herbs 4x too young & unharvestable; mixed growth units between legacy `herb_plots` and item-backed herbs (`worldgen_player.rs:194-216`, `ticker/helpers_player.rs`). *(Sources: `R6_N12:N12:09`, `R6_H12:P3-09`)*
- **`RC5B-P1-08` `[PRE-EXISTING]`** — `start_travel_turn_verb` turns `flight_drain_per_season` (Qi arrival drain) into a mandatory LT fee, ignores flight speed, silently ignores new destination mid-trip, skips hazard on 1-season trips, and hardcodes `0.08` hazard (`ticker/turn_verbs.rs:58-115, 367-`). *(Sources: `R6_N12:N12:10`, `R6_H12:P2-10`)*
- **`RC5B-P1-09` `[PRE-EXISTING]`** — `exec_draw_talisman_turn_verb` zero-material arbitrage & diverges from `crafting_talismans.json` / `talismans.gd` on cost, odds, tier gate, XP, refund, and cargo (`ticker/turn_verbs.rs:481-575`). *(Sources: `R6_H11:P1-12`, `R6_H12:P1-05`, `R6_N12:N12:19`)*
- **`RC5B-P1-10` `[PRE-EXISTING]`** — Storyteller presets hardcode stale names/values contradicting `observer_mode.json` (`peaceful_dao`, `turbulent_jianghu`, `cataclysmic_chaos`); custom dials use wrong clamps & don't switch preset to `"custom"` (`ticker/helpers_cycles.rs:25-30`, `god_mode/ops_world_sects.rs:274-315`). *(Sources: `R6_N12:N12:11`)*
- **`RC5B-P1-11` `[REGRESSION]`** — `S2_people` invoked with `gd_opt = None`, `S6_beasts` runs on unfiltered `s2_out.npc_beasts` (including player beasts & skipping `S4b_beasts` spawns), and mortal tick omits `step_natal_nourishment`, `beasts.player_season`, and player beast upkeep (`ticker/mod.rs:448, 505-520`, `ticker/helpers.rs`). *(Sources: `R6_N12:N12:12`, `R6_H12:P1-04`, `R6_X03:X03:12`)*
- **`RC5B-P1-12` `[REGRESSION]`** — Worldgen authored cast hydration defects: beast attachment clobbers Dao Do power with graph-less `refresh_power`, `allocate_npc_masteries_scored` omits `focus`/`has_companions`/`existing_masteries`/`peak_realm`, omits leftover `tree_points`/`sense_slots`/`attune_npc_natal`/`populate_npc_talisman_pouch`, overwrites multi-way `ways_unlocked` when `canonical_dao` is set, `cast_tp` RNG omits world `seed`, and `worldgen_history.rs` checks raw `hp.rank == "tong_chu"` (`worldgen_history.rs:482-495, 697`, `worldgen_cast_builds.rs:116-660`). *(Sources: `R6_N12:N12:13`, `R6_H12:P1-01`, `R6_H03:P1-08`, `R6_H12:P2-05`, `R6_H12:P2-06`, `R6_H12:P2-07`, `R6_H12:P2-09`)*
- **`RC5B-P1-13` `[REGRESSION]`** — `SaveMeta` missing `year` causes Desktop manual save slots to display `Y0` on restart (`save.rs:38-47`). *(Sources: `R6_X04:X04:P1-03`; **IC-17(4)**)*
- **`RC5B-P1-14` `[REGRESSION]`** — `SoakGraphCache::build` freezes `way_catalog = None` at Y1200 for the entire soak (`soak_runner_ratings.rs:41-55`). *(Sources: `R6_N12:N12:15`, `R6_H12:P1-11`)*
- **`RC5B-P1-15` `[PRE-EXISTING]`** — `handle_possess_npc` leaves NPC `agent["travel"]`, active `w_npc_arcs`, and `actor_claims` intact (`lifecycle.rs:394-396`). *(Sources: `R6_N12:N12:16`, `R6_H12:P1-07`)*
- **`RC5B-P1-16` `[PRE-EXISTING]`** — God Mode NPC/World verb parity gaps: `op_advance_realm` omits `cong_phap` seed/`build_gen`/`refresh_power_with_graph`/`mark_hook_dirty`/realm-4 milestone/delta `points_total`; `op_trigger_tribulation` bypasses `demographics::npc_death`; `op_transfer_artifact` omits `destroyed_year` & talisman/prep slot cleanup; `op_edit_trait` omits `opposed_v2` & `mark_hook_dirty`; `op_create_cultivator` omits gender/traits/skills/techniques/real `linh_can`; `op_trigger_arc`/`op_trigger_world_cycle`/`consume_forced_world_cycles` write dead schema; `op_force_duel` has zero world impact; `op_trigger_event` fallback synthesizes inert choices (`god_mode/ops_npc.rs:230-355, 647-725`, `god_mode/ops_world.rs:144-455`, `god_mode/ops_world_sects.rs`). *(Sources: `R6_N12:N12:17`, `R6_H12:P1-08`, `R6_H12:P2-02`, `R6_H12:P2-12`, `R6_H12:P2-15`, `R6_H12:P2-16`, `R6_X03:X03:21`)*

#### `5B` — P2 & P3 Root Causes (9)

- **`RC5B-P2-01` `[PRE-EXISTING]`** — Worldgen place, herb-site, relic, fallen-sect, and clock parity drift: merges 5/14 `famous_sites` (`1,531` vs `1,536`), `herb_site` omits `unit_value` division, `worldgen_history_events.rs:494` writes relative `0..=3` into `w_clock["season"]`, `worldgen_topo.rs:214-217` stores fallen sect `cause`/`ruin_slot` in `extras` instead of typed fields, `worldgen_relics.rs:514` skips `resolve_lost_relic_place` for dead-holder non-legendary uniques (`worldgen_history_events.rs:116-148, 491-497`, `worldgen_sites.rs:197-229`, `worldgen_topo.rs:214-217`, `worldgen_relics.rs:514`). *(Sources: `R6_N12:N12:18`, `R6_H12:P2-08`, `R6_X03:X03:20`, `R6_X03:X03:23`)*
- **`RC5B-P2-02` `[PRE-EXISTING]`** — `run_s9_traits` writes `"battle_hardened"` into retired `p.traits` purely from `p.aged_old` (`ticker/helpers.rs`). *(Sources: `R6_N12:N12:20`)*
- **`RC5B-P2-03` `[PRE-EXISTING]`** — `handle_run_story_seed_full` bypasses `detect_blocker` & story seeds report hardcoded step counts when `sect_a == sect_b` (`god_mode/seeds.rs`). *(Sources: `R6_H12:P2-03`, `R6_H12:P3-04`)*
- **`RC5B-P2-04` `[PRE-EXISTING]`** — Legacy public `list_memory_slots(seed)` aggregates save slots across concurrent `SimHost` instances sharing a seed (`lifecycle.rs`). *(Sources: `R6_N12:N12:21`, `R6_H12:P2-11`)*
- **`RC5B-P2-05` `[PRE-EXISTING]`** — `soak_runner` samples `ht_turnover` only once per year (missing intra-year churn), `has_whole_word_ci` is case-sensitive, and byte-metric naming/wrapper under-count (`soak_runner.rs`, `soak_runner_metrics.rs:149, 365-368, 632`). *(Sources: `R6_H12:P2-13`, `R6_H12:P3-07`, `R6_H12:P3-08`)*
- **`RC5B-P2-06` `[PRE-EXISTING]`** — Crate-wide unapproved `#![allow(clippy::disallowed_types, clippy::disallowed_methods)]` in integration tests (`tests/perf_ratchet.rs:9`, `tests/soak_35_checks.rs:3`). *(Sources: `R6_N12:N12:22`, `R6_H12:P2-14`)*
- **`RC5B-P2-07` `[REGRESSION]`** — `TravelCostMatrix` cache signature `(next_id, len)` ignores in-place ruin tile recycling (`ticker/mod.rs:582-586`). *(Sources: `R6_H12:P3-06`, `R6_X03:X03:19`)*
- **`RC5B-P3-01` `[PRE-EXISTING]`** — `worldgen_links.rs` `speed_floor.max(1.0)` turns `travel_speed_floor` into dead code & `wire_sect_hqs_and_markets` may assign duplicate regions to unlanded minor sects (`worldgen_links.rs:84, 210`). *(Sources: `R6_H12:P3-01`, `R6_H12:P3-02`)*
- **`RC5B-P3-02` `[PRE-EXISTING]`** — `spawn_clan_family` omits `parent_id`/`co_parent_id` and player `gender`; `exec_explore_turn_verb` always falls back to first herb in `items_herbs.json` (`worldgen_player.rs`, `ticker/turn_verbs.rs`). *(Sources: `R6_H12:P3-03`, `R6_H12:P3-10`)*

---

### Sub-Lane `5C` — View Dispatch, Map Snapshot, Combat Compiler & All Read Views
**Exclusive Paths**: `src/host_dispatch.rs`, `src/host_views.rs`, `src/views/**`  
**Counts**: `P0=9` (`8 REG / 1 PRE`), `P1=14` (`9 REG / 5 PRE`), `P2=7` (`1 REG / 6 PRE`), `P3=2` (`0 REG / 2 PRE`) — **32 Root Causes**.

#### `5C` — P0 Root Causes (9)

- **`RC5C-P0-01` `[REGRESSION]` — `AuctionDetailView.player_entered` hardcoded `false` permanently locks out all auction bidding/passing in Web UI, and `live_active` marks lot 0 `"live"` before entry**
  - **Files**: `views/craft_abode.rs:423-429, 577-581`
  - **Sources**: `R6_N13:P0-01` (primary); merged `R6_H13:H13:23`, `R6_X04:X04:P0-01`, `R6_N01:N01:01`, `R6_N20:N20:P0-01`, `R6_H20:H20:P0-1`
  - **Proof**: `views/craft_abode.rs:581` hardcodes `player_entered: false` even after `EnterAuction`, and L423 marks lot 0 `"live"` without checking `player_entered`.
  - **Fix**: Implement **IC-02**.

- **`RC5C-P0-02` `[REGRESSION]` — View/Compiler half of 4-way `SetFightPrep` disconnect: `FormationBoardView` hardcodes `offense_talisman: None, defense_talisman: None` and `fight_compile_talismans.rs` reads wrong `extras["offense_prep"|"defense_prep"]` keys & omits `!reserved`**
  - **Files**: `views/fight.rs:155-156`, `views/fight_compile_talismans.rs:327-385`
  - **Sources**: `R6_N13:P0-02` (primary); merged `R6_H13:H13:02`, `R6_H13:H13:03`, `R6_X04:X04:P1-06`, `R6_N01:N01:06`, `R6_N19:N19:04`, `R6_H19:H19:03` (paired with `RC5A-P0-05`)
  - **Proof**: `views/fight.rs:155-156` hardcodes both prep fields `None`; `fight_compile_talismans.rs:334-385` reads `person.extras["offense_prep"|"defense_prep"]` instead of `diag.{offense,defense}_talisman` and omits `!x.reserved.unwrap_or(false)`.
  - **Fix**: Implement **IC-01** (`5C` side).

- **`RC5C-P0-03` `[REGRESSION]` — `MarketView` hardcodes `cargo_weight: 0.0`, `cargo_capacity: 0.0`, `shadow_lots: []`, mis-reads nonexistent `mk_rec.fields["shadow_desk"|"shadow_fence_mult"]`, and `claim_box_count` misses `claim:<place>:<pid>`**
  - **Files**: `views/world_market.rs:147-184`
  - **Sources**: `R6_N13:P0-03` (primary); merged `R6_H13:H13:09`, `R6_H13:H13:10`, `R6_H13:H13:21`, `R6_X03:X03:16`, `R6_X04:X04:P0-05`, `R6_N01:N01:02`, `R6_N20:N20:P0-03`, `R6_N20:N20:P1-02`, `R6_H20:H20:P1-1`, `R6_H20:H20:P1-2` (paired with `RC5A-P0-13`)
  - **Proof**: `world_market.rs:147-184` hardcodes `cargo_weight: 0.0`, `cargo_capacity: 0.0`, `shadow_lots: Vec::new()`, reads nonexistent `shadow_desk`/`shadow_fence_mult` keys on `MarketRecord` (emitting `false`/`0.0` that suppress client fallbacks), and queries only `claim:{pid}` missing place-scoped `claim:<place>:<pid>`.
  - **Fix**: Implement **IC-03** (`5C` side).

- **`RC5C-P0-04` `[REGRESSION]` — Ward Talisman shield HP inflated `2.587x` (`ward_ref` lookup misses `combat_library.constants.w_ref = 2.587`), and slotted/NPC-pouch talismans overflow `art_cap` crashing `sim-combat`, miss `template+tier` multi-stack sums, and omit `!reserved`**
  - **Files**: `views/fight_compile_talismans.rs:107-113, 145-313`, `views/fight_compile_phu_bao.rs:64-79`
  - **Sources**: `R6_N13:P0-04` (primary); merged `R6_X02:P0-04`, `R6_H13:H13:06`, `R6_H13:H13:16`
  - **Proof**: Live `combat_engine.json` has neither `ward_ref` nor `w_ref`; `combat_library.json` has `constants["w_ref"] = 2.587`, so `fight_compile_talismans.rs:107` falls back to `1.0` (2.587x ward shield inflation). `push_art` never enforces `art_cap`, crashing `sim-combat::compile_build_json` when slotted/pouch talismans exceed slot cap; slotted loop ignores multi-stack `(template, tier)` summing and omits `!reserved` (as does `collect_phu_bao_json`).
  - **Fix**: Read `gd.combat_library_meta.constants.get("w_ref")` (fallback `2.587`); thread `art_cap` into `TalismanCompileCtx` and skip non-free talismans at cap; sum all unreserved/unconsigned stacks matching `(template, tier)`; enforce `!reserved` in both talisman & Phù Bảo compilers.

- **`RC5C-P0-05` `[REGRESSION]` — `MapSnapshot` lens ID mismatch breaks 5/9 Web UI lenses and 9/10 v1 lenses; `wars` ignores truces, `calamity` diverges from `world_summary()`, `color_slot` uses `region_holder`, and `game_data` fallback zeroes flags**
  - **Files**: `host_views.rs:208-388`
  - **Sources**: `R6_N13:P1-04` (primary); merged `R6_H13:H13:01`, `R6_H13:H13:14`, `R6_H13:H13:37`, `R6_H01:P1-2`
  - **Proof**: `host_views.rs` rejects/falls through on `"geography"`, `"great_projects"`, `"danger_beasts"`, `"trade_routes"`, `"diplomatic"` and 9/10 v1 lenses; ignores truces in `collect_war_sect_ids`, omits `w_evergreen_cycles` & `event_store.flags` in `calamity`, and derives `color_slot` from `region_holder` instead of `owner_sect_id`.
  - **Fix**: Implement **IC-07**.

- **`RC5C-P0-06` `[REGRESSION]` — `CharacterFinder` paginates (`offset`/`limit`) BEFORE filtering `person_ids` and `location_filter`, dropping matches and corrupting `total` (also mixes 111 Spirit Beasts into cultivator roster)**
  - **Files**: `host_dispatch.rs:536-573`, `views/observer_god.rs:20-97`
  - **Sources**: `R6_N13:P1-01` (primary); merged `R6_H13:H13:04`, `R6_N01:N01:05`, `R6_N20:N20:P3-01`
  - **Proof**: `host_dispatch.rs:536-573` calls `build_character_finder(..., offset, limit)` first, then calls `view.rows.retain(...)` on the already-sliced page and overwrites `view.total = view.rows.len()`. `observer_god.rs` does not exclude `p.is_beast` when listing cultivators (unless explicitly requested via `person_ids`).
  - **Fix**: Pass `person_ids` and `location_filter` directly into `build_character_finder` and filter BEFORE computing `total` and applying `.skip(offset).take(limit)`. Exclude `p.is_beast` by default unless `person_ids` explicitly names a beast.

- **`RC5C-P0-07` `[REGRESSION]` — `co_residing` in `CharacterView` and `RelationshipsView` ignores `extras["co_residing"]` & Dao Lu bond (true for every co-located NPC -> permanent `"Separate"` softlock)**
  - **Files**: `views/character.rs:202-214`, `views/story.rs:635-642`
  - **Sources**: `R6_N13:P1-03` (primary); merged `R6_X04:X04:P0-04`, `R6_N01:N01:04`, `R6_N19:N19:12`, `R6_H19:H19:08`, `R6_N20:N20:P0-04`, `R6_H20:H20:P1-7`
  - **Proof**: Both builders set `co_residing = (home_id == home_id || location_id == location_id)`, completely ignoring `extras["co_residing"]` and active `dao_lu` pin.
  - **Fix**: Implement **IC-06** (`5C` side).

- **`RC5C-P0-08` `[REGRESSION]` — `DaoSideTreeDto.free_remaining` hardcoded `0` and `free_available` hardcoded `free_spent`, locking players out of earned free Technique Mastery ranks**
  - **Files**: `views/dao.rs:413-414, 473-474`
  - **Sources**: `R6_N13:P1-02` (primary); merged `R6_H13:H13:08`, `R6_X02:P1-09`, `R6_N01:N01:03`, `R6_N03:P2-5`, `R6_N19:N19:01`, `R6_H19:H19:11`
  - **Proof**: `views/dao.rs:413-414` & `473-474` emit literal `free_remaining: 0, free_available: free_spent`.
  - **Fix**: Implement **IC-04**.

- **`RC5C-P0-09` `[PRE-EXISTING]` — `PendingModalView` drops `session.pending_tribulation_reward`, `session.pending_way_glimpse`, and alive `session.life_over == true` (invisible-blocker softlock); `build_glimpse_offers` drops legacy `"offer"` / story `"way_id"` / `"preferred_ways"`**
  - **Files**: `views/lifecycle.rs:582-686`, `views/dao.rs:672-708`
  - **Sources**: `R6_H13:H13:13` (primary); merged `R6_H13:H13:28`, `R6_X04:X04:P0-03`, `R6_N19:N19:03`
  - **Proof**: `views/lifecycle.rs:676-686` returns `has_pending: false` while `pending_tribulation_reward` or `pending_way_glimpse` is set (both block `PassSeason`), and L584 gates `LifeOver` only on `!p.alive` missing `session.life_over == true`. `views/dao.rs:672-708` reads only `"offers"`, ignoring `"offer"`, `"way_id"`, `"pinned_way_id"`, and `"preferred_ways"`.
  - **Fix**: Implement **IC-08**.

#### `5C` — P1 Root Causes (14)

- **`RC5C-P1-01` `[REGRESSION]`** — Five Wave 12 collection DTOs hardcoded `Vec::new()` (`CharacterView.known_manuals`, `BarterDetailView.peers`, `EconomyDetailView.sect_treasuries`, `WorldLegendsView.{wars, relics}`) + `partner_attitude` ignores tie opinion + `spreads` truncated silently at 30 (`views/character.rs:246`, `views/craft_abode_extra.rs:126-205`, `views/observer_god.rs:285-287`). *(Sources: `R6_N13:P1-07`, `R6_H13:H13:24`, `R6_H13:H13:25`, `R6_H13:H13:31`, `R6_H13:H13:33`, `R6_X04:X04:P1-05`, `R6_X04:X04:P2-01`, `R6_N01:N01:13`, `R6_N19:N19:11`, `R6_H19:H19:09`, `R6_N20:N20:P2-01`, `R6_N20:N20:P2-02`, `R6_N20:N20:P2-04`; **IC-05**)*
- **`RC5C-P1-02` `[PRE-EXISTING]`** — `views/tooltips.rs` lets `glossary` hijack explicit `stat:`/`realm:`/`way:`/`art:`/`effect:` prefixes (23 collisions), misses artifact bases/combat items on `item:`, and uses inconsistent `vi` locale match (`views/tooltips.rs:122-336`). *(Sources: `R6_N13:P1-05`, `R6_H13:H13:15`, `R6_H13:H13:34`)*
- **`RC5C-P1-03` `[PRE-EXISTING]`** — `slotted_tech_keys` / `compile_slotted_techniques` / `collect_character_art_pool_ids` bypass Cap #6 gating and omit `entry.adapted_copy` (`views/fight_companions.rs`, `views/fight_compile_extra.rs`). *(Sources: `R6_N13:P1-06`)*
- **`RC5C-P1-04` `[REGRESSION]`** — `AbodeDetailView` omits `cave_abode::price_mult` surcharge on formations & works, drops `is_rented`, hardcodes `saved_lt: 0.0`, uses invalid fallback work IDs, and emits hardcoded English `"Empty Plot"` (`views/craft_abode.rs:280-390`). *(Sources: `R6_N13:P1-08`, `R6_H13:H13:11`, `R6_H13:H13:22`, `R6_X04:X04:P2-02`, `R6_N01:N01:11`, `R6_N19:N19:08`, `R6_N19:N19:20`, `R6_H19:H19:13`, `R6_H19:H19:35`; **IC-13** `5C` half)*
- **`RC5C-P1-05` `[REGRESSION]`** — `TribulationDetailView` leaks prior realm's boss/replay across realms, emits unplayable `trib_*` `replay_fight_id`, overflows `target_realm` at max realm, and uses fake linear survival heuristic (`views/lifecycle.rs:473-570`). *(Sources: `R6_N13:P1-09`, `R6_H13:H13:27`, `R6_N19:N19:07`)*
- **`RC5C-P1-06` `[REGRESSION]`** — `append_combat_belt_pills` reads `it.grade` instead of typed `it.quality` (always `0`), drops template-keyed pills, allows duplicate firing of a single stack, computes `multi_slot` before skipping invalid pills, and omits `0..=3` quality clamp (`views/fight_compile_loadout.rs:341-475`). *(Sources: `R6_N13:P1-10`, `R6_H13:H13:05`, `R6_H13:H13:39`, `R6_X02:P1-03`, `R6_X03:X03:13`)*
- **`RC5C-P1-07` `[PRE-EXISTING]`** — `views/map_snapshot.rs` emits stationary NPCs as travelers, bypasses Mortal FoW for non-`places` buckets & in-transit targets, reads wrong `agent.travel` key, drops watched sample name, and treats sectless `"tong_chu"` as active `Elites` (`views/map_snapshot.rs:14-210`). *(Sources: `R6_N13:P1-11`, `R6_H13:H13:35`, `R6_H13:H13:48`)*
- **`RC5C-P1-08` `[REGRESSION]`** — Combat compiler omits effect-granted `FreeSlotTracker` budgets and Track C fields (`carried_ground_share`, held-effect `diagram_always`, `prep_choices`, `alt_arts`, `si_chosen_tag`), and Cap #17 companion truncation leaves orphaned hooks in `out["effects"]` (`views/fight_compile.rs:602-611`, `views/fight_compile_extra.rs`, `views/fight_companions.rs`). *(Sources: `R6_N13:P1-12`, `R6_H13:H13:07`, `R6_X02:P1-04`)*
- **`RC5C-P1-09` `[REGRESSION]`** — `TieRowDto.debt_lt` falls back to non-currency `debt_s / 100.0` favour strength (triple unit/scale mismatch across `sim-api`/`sim-session`/`web`) (`views/story.rs:621-632`). *(Sources: `R6_H13:H13:12`, `R6_N01:N01:09`, `R6_H01:P1-1`, `R6_N20:N20:P1-10`; **IC-17(3)**)*
- **`RC5C-P1-10` `[REGRESSION]`** — `SectView.diplomacy` never scans `lord_id == Some(sect.id)` (hiding all 43 Y200 vassals from Demand Tribute / Reassure) AND `SectView.treasury_shop` is permanently empty across all 50 active Y200 sects (plus exposes bound/reserved/consigned & underquotes `cost_lt` on physical items) (`views/world.rs:101-147, 219-247`). *(Sources: `R6_N13:P2-01`, `R6_X04:X04:P1-08`, `R6_N20:N20:P1-07`, `R6_N20:N20:P1-08`, `R6_H20:H20:P1-9`; **IC-17(1)**)*
- **`RC5C-P1-11` `[REGRESSION]`** — `TalismanDetailView` (`TalismanItemDto`) omits slot status (`is_slotted`, `slot_index`), stack `qty`, `reserved`, and `consigned` — hiding Unslot controls and causing `phaCanhCount` to miscount `charges` over locked/Phù Bảo items (`views/craft_abode_workshop.rs`). *(Sources: `R6_X04:X04:P1-04`, `R6_N19:N19:10`, `R6_N19:N19:19`, `R6_H19:H19:16`, `R6_H19:H19:28`; **IC-15** `5C` half)*
- **`RC5C-P1-12` `[PRE-EXISTING]`** — `BeastsDetailView` leaves locked eggs/broods unfiltered and `feed_item_ids` leaks non-core materials (`views/craft_abode_extra.rs`). *(Sources: `R6_H19:H19:15`)*
- **`RC5C-P1-13` `[REGRESSION]`** — `SuccessionDetailView.can_retire_peacefully` omits `level >= level_cap(d)` and `detect_blocker` checks enforced by `handle_end_playthrough`, and omits `playthrough_mode` (`views/lifecycle.rs:455-470`). *(Sources: `R6_X04:X04:P2-05`, `R6_N20:N20:P1-12`, `R6_H20:H20:P1-10`, `R6_H20:H20:P2-10`; **IC-17(2)**)*
- **`RC5C-P1-14` `[PRE-EXISTING]`** — `fight_compile_sheet.rs` never populates `SheetContext.dormant_formations` (`views/fight_compile_sheet.rs:400-460`). *(Sources: `R6_N13:P2-07`, `R6_N03:P3-2`, `R6_H03:P1-05`)*

#### `5C` — P2 & P3 Root Causes (9)

- **`RC5C-P2-01` `[PRE-EXISTING]`** — `CharacterView` `tu_vi_rate_season` diverges from seasonal cultivation (`abode_works`/`land_match_mult`), `build_tie_summaries` truncates `.take(12)` before prioritizing pinned ties & omits `su_do` master/disciple direction, and multi-pin ties pick arbitrary key order (`views/character.rs:146-150, 367, 540-590`, `views/story.rs:550-610`). *(Sources: `R6_N13:P2-02`, `R6_N13:P2-04`, `R6_H13:H13:26`, `R6_N19:N19:22`)*
- **`RC5C-P2-02` `[PRE-EXISTING]`** — `build_set_bonuses` counts duplicate copies of same named piece & ignores `set_bonus_min_pieces`; `InventoryView.controlled` ignores `reserved`/`consigned` & `material_count` misses material sub-kinds (`views/character_sheet.rs:42-95`, `views/character_inventory.rs:106-188`). *(Sources: `R6_N13:P2-03`, `R6_H13:H13:32`, `R6_N13:P3-01`)*
- **`RC5C-P2-03` `[PRE-EXISTING]`** — `views/portraits.rs` diverges from v1 `query_common.gd` portrait aging (`CANON_OLD_CAST`, base-stage heuristic) (`views/portraits.rs`). *(Sources: `R6_N13:P2-05`)*
- **`RC5C-P2-04` `[PRE-EXISTING]`** — `views/lifecycle_achievements.rs` misses v1 event-history fallbacks (`milestone`/`event`, `realm` `max_age`, owned `abode_grade`) & `O(N_open * 8066)` scan; Codex `cast`/`history` books leak plaintext when `state == "unknown"`, craftable blueprints ignore Grade-4 implicit uniques, and fragile `" [unlocked]"` string suffix (`views/lifecycle_achievements.rs`, `views/lifecycle_codex.rs:265, 340-390`). *(Sources: `R6_N13:P2-06`, `R6_H13:H13:29`, `R6_H13:H13:30`, `R6_H13:H13:44`, `R6_H13:H13:45`)*
- **`RC5C-P2-05` `[PRE-EXISTING]`** — Companion beast hooks omit `fdef["default_element"]` fallback; `combat_env_digest` omits combat-critical fields from cache key (`views/fight_companions.rs`, `views/fight_compile_sheet.rs:70-130`). *(Sources: `R6_H13:H13:17`, `R6_H13:H13:18`)*
- **`RC5C-P2-06` `[PRE-EXISTING]`** — `DaoDoView.build_deltas` drops scoped modifiers & truncates at 24; `build_signals_from_person` floors zero-purity roots to `+0.2` and omits Dao Do tree/companions (`views/dao.rs:630-665`, `views/dao_helpers.rs:140-235`). *(Sources: `R6_H13:H13:19`, `R6_H13:H13:20`, `R6_N03:P2-6`)*
- **`RC5C-P2-07` `[REGRESSION]`** — `QuestsView` remote personal offers emit `board_id: "offered"` instead of `place_id` (making `"Visit Board"` a dead click), `"offered"` `is_local` inconsistency, and `localized_event_text` `"vi"` fallback (`views/story.rs:248-262, 410-445`). *(Sources: `R6_H13:H13:43`, `R6_N20:N20:P2-07`)*
- **`RC5C-P3-01` `[PRE-EXISTING]`** — `build_glimpse_offers` hardcodes `offer_bonus: 0` and derives `DaoWayOfferDto.source` purely by array index (`views/dao.rs:695-728`). *(Sources: `R6_N13:P3-02`, `R6_H13:H13:40`)*
- **`RC5C-P3-02` `[PRE-EXISTING]`** — Minor view hygiene & safety items: `views/mod.rs:194-210` `resolve_person_id` fallback to `db.living().first()` on unembodied state (**IC-17(5)** `5C` side), `compute_player_at_war` skips truce for `w_wars` & duplicated `CompileGraphs` init (`host_dispatch.rs`), `unreachable!` macros (`fight_compile.rs`/`fight_compile_sheet.rs`), `abode_slot` lookup mismatch (`craft_abode.rs`), `build_place_detail` `sect_id` vs `territory` precedence (`craft_abode_extra.rs`), `WorldLegends` sort tie-breaker & `ObserverDashboard` full event copy (`observer_god.rs`), `location_id` empty-string fallback + stale `linh_luc_base` + `LINH_CAN_ROWS` road-only purity (`character.rs`). *(Sources: `R6_H13:H13:36`, `R6_H13:H13:38`, `R6_H13:H13:41`, `R6_H13:H13:42`, `R6_H13:H13:46`, `R6_H13:H13:47`, `R6_H03:P3-01`, `R6_H03:P3-05`)*

---

## 4. Mandatory Regression Test Spec (Every P0 and P1 Root Cause — All 80 Items)

Every Wave 13 sub-lane MUST land its corresponding deterministic regression test(s) before closing. `5A` puts unit tests in `src/actions/*_tests.rs` (or inline `#[cfg(test)]`), `5C` in `src/views/*_tests.rs`, and `5B` in `tests/wave13_rc6_05_*.rs` (integration & cross-lane seams).

### 4.1 Sub-Lane `5A` Mandatory Tests (13 P0 + 25 P1 = 38 Tests)

| RC ID | Mandatory Test Name | Exact Setup & Deterministic Assertion |
|---|---|---|
| `RC5A-P0-01` | `alchemy_lv0_stretch_and_dan_lo_perk_parity` | Seed Lv.0 alchemist with `min_level = 1` recipe + active `dan_lo` GP; craft succeeds (`Ok`), quality/yield match `sim-rules::crafting::alchemy`, and `dan_lo` `alchemy_rho_m` / `fuel_floor` shift quote & odds vs no-kiln baseline. |
| `RC5A-P0-02` | `breakthrough_pha_canh_single_apply_consume_and_clear` | Arm `pha_canh` (`qty = 1`); attempt breakthrough -> assert single `+5pp` (matches both `breakthrough_chance` & `resolve_attempt`), `qty` decremented (or deleted), `utility_talisman:breakthrough` cleared, and second attempt gets `+0pp` when `talisman_used == true`. |
| `RC5A-P0-03` | `artifact_upgrade_uses_real_base_value_and_atomic_debit` | Upgrade `phi_kiem` (`base_value = 12..25`) -> assert fuel equals `RefineRequest { base_value: real_bv }` (NOT `100.0`, 4x–8x lower); verify insufficient combined `fuel + gp_fee` burns `0 LT`. |
| `RC5A-P0-04` | `refining_0based_tier_named_forge_and_unique_block` | Forge Grade-1..3 craftable named blueprints at 0-based `tier: 0..=2` -> all succeed with `sim-rules` stats/values and typed `maker_id`; attempt forging any of the 27 Grade-4 implicit-unique relics -> rejected (`not_craftable`); custom forge rolls non-zero grade & `sim-rules` stats. |
| `RC5A-P0-05` | `set_fight_prep_validates_preserves_clears_and_trib_consumes` | Reject non-`fight_prep` / wrong-`use` / over-tier / wardless `huyen_thuan_phu`; setting offense preserves defense; `(None, None)` returns `Ok` and clears both; tribulation reads & consumes active preset `diag.{offense,defense}_talisman`. |
| `RC5A-P0-06` | `phu_bao_sealing_schema_tradable_and_multi_end_cancel` | Seal with `args.item_id` -> validates exhaustion/pattern/`tier<=realm`, consumes chosen item, emits `kind: "talisman"`, `is_phu_bao: true`, **`bound: false`**, `sealed_art_id`/`sealed_element`/`sealed_l4_pts`, passes `outbound_block == None`; `op_multi_end` cleanly cancels active seal job. |
| `RC5A-P0-07` | `sect_shop_contrib_manuals_bound_against_lt_printing` | Buy `diagram_manual` & `cong_phap` with `0 LT` contribution -> assert `bound == Some(true)` and pawn/fence outside sect HQ returns `Err("bound_item")`. |
| `RC5A-P0-08` | `collect_claim_box_local_only_and_real_cargo_weight` | Seed `claim:<remote>:<pid>` + `claim:<local>:<pid>` heavy item -> `collect_claim_box(None)` collects ONLY local item, leaves remote untouched, and rejects when `item_weight_unit * qty > remaining_capacity`. |
| `RC5A-P0-09` | `open_abode_real_cost_object_schema_and_leave_roundtrip` | `op_open_abode` charges `round(linh_thach_max[r] * abode_cost_frac)` (`> 1 LT`), stores JSON object `qi["abode"]` with `"owner"`/`"state": "open"`, registers via `upsert_place`/`region.places`/`owner_key`, copies target `(region_id, province_id)`; `abode_op: "leave_abode"` transitions to `"left"` and `claim_abode` succeeds; `op_formation_build` on town never creates `qi["abode"]`; `take_residence` leaves prior cave abode. |
| `RC5A-P0-10` | `guard_wave3_blocks_unembodied_empty_player_id` | Clear `session.player_id = ""` with `observer_mode = false`; dispatch mutating commands (`Craft`, `Equip`, `Sell`, `OpenAbode`) -> all return `Err`, zero NPCs in `db.living()` mutated. |
| `RC5A-P0-11` | `end_player_life_and_detach_settle_purse_and_world_state` | Player with 500 LT, sect leadership, spouse, beast, cave abode dies via `end_player_life` (tribulation/backlash) and detaches via `set_observer_mode(detach=true)` -> `dead_non_player_lt_nz == 0`, sect leadership succeeded, spouse cleared, beast released, abode ruined, karma credited via `gd`. |
| `RC5A-P0-12` | `host_hash_ignores_divine_checkpoint_keys` | Insert/mutate `__divine_checkpoint_id` & `__divine_last_op_summary` in `session.heir_baselines` -> `sim_hash()` is bit-identical before & after and across `TTD2` round-trip. |
| `RC5A-P0-13` | `is_at_black_market_recognizes_all_three_y200_hubs` | Place player at Y200 `l35`, `l42`, `l1064` (without `extras["black_market_hub"]`) -> `is_at_black_market` returns `true` and `fence_item`/`buy_shadow_lot` succeed; fails at ordinary market. |
| `RC5A-P1-01` | `mission_verb_allows_sectless_and_enforces_season_time_used` | Sectless player at town bounty board runs `TurnVerb::Mission` -> succeeds; after spending `0.5` season time, running a `1.0`-season turn verb is rejected/capped (no double-season AP). |
| `RC5A-P1-02` | `tribulation_way_reward_runs_breakthrough_followup` | Pick `"way"` tribulation reward -> asserts `pending_breakthrough_followup` cleared and post-breakthrough idle season/story hooks executed. |
| `RC5A-P1-03` | `partial_season_time_rejects_overshoot_and_syncs_session` | Spend `0.6` season time, attempt `0.5` action -> rejected (`insufficient_focus_time`); after valid `0.5` action across all 13 paths, `p.season_time_used == ctx.session.season_time_used`. |
| `RC5A-P1-04` | `shell_pending_event_gating_and_observer_load_hygiene` | Empty `{}` `pending_event` never blocks any of the 6 callsites; loading observer `TTD2` save with leftover world `pending_event` leaves `session.pending_event` empty; `import_godot_json_bytes` seeds investment & normalizes pending event. |
| `RC5A-P1-05` | `raise_diagram_real_cost_and_cap15_max_level_bound` | Raise diagram -> charges exact `crafting_diagrams.json` cost (12x–1,100x above old bug); Cap #15 cannot exceed diagram `max_level`. |
| `RC5A-P1-06` | `beast_colony_hatch_cap_feed_core_evolve_and_dead_guard` | Hatch enforces slot cap & populates `linh_can`; `feed_beast_core` accepts `resource_kind == "beast"` material & matching-element herb; `evolve_swarm`/`advance_beast` consume materials & roll real odds; dead beast cannot toggle active; `bond_years` typed field used. |
| `RC5A-P1-07` | `barter_tier1_rejects_tier2_uniques_and_uses_v_appraised` | `op_barter_tier1` rejects Tier-2/unique items and prices Tier-1 via `v_appraised` + markup (no 10 LT steal exploit). |
| `RC5A-P1-08` | `commission_gp_accepts_all_10_real_kinds_rejects_bogus` | Loop all 10 `great_projects.json` kinds -> accepted (with `at_home`/density checks); old 5 bogus kind IDs rejected. |
| `RC5A-P1-09` | `toggle_gp_access_enforces_auth_symmetrically` | Unauthorized caller passing `open = false` returns `Err("forbidden")` (not fake `ack`); authorized toggle updates real access field read by kiln/pavilion queries. |
| `RC5A-P1-10` | `sect_learn_manual_standing_gate_and_tier3_pricing` | Expelled/low-standing member rejected by `learn_manual_cmd`, `op_learn_sect_diagram`, and `op_buy_sect_starter_companion`; Tier-3 Thiên Giai charges full `sects_teaching.json` cost. |
| `RC5A-P1-11` | `barter_commit_refunds_item_side_tree_points` | Player spends shared `tree_points` on item side-tree, barters item away -> `person.tree_points` restored via `refund_item_tree`. |
| `RC5A-P1-12` | `set_storyteller_rules_blocks_mortal_bypass_caps_or_marks_cheated` | Mortal-mode `SetStorytellerRules { bypass_caps: true }` either rejected (`forbidden_in_mortal`) or sets `session.cheated = true` per v1 rules. |
| `RC5A-P1-13` | `challenge_head_error_keeps_sim_hash_coherent` | Trigger `challenge_head_cmd` error branch -> either zero mutation occurred OR `recompute_sim_hash()` updated hash so `host.sim_hash() == fresh_recompute`. |
| `RC5A-P1-14` | `meditate_heart_demon_uses_config_and_leaves_heart_demon_used_untouched` | Set `person.heart_demon_used = 3.0` (F7 conflict); meditate succeeds, reduces `tam_ma` by `gd.session_actions` formula + home abode grade, advances 1 season, and leaves `heart_demon_used` unchanged. |
| `RC5A-P1-15` | `breakthrough_caps_22_and_23_wired_and_mutually_exclusive` | Test Cap #22 (`lifespan - age < 5y`) lifts odds via `q_desperate` & latches `cap_used["22"]`; test Cap #23 (`burn_life = true`) on failed pill adds `burn_cost` age, latches `cap_used["23"]`, and retries via `q_retry`; neither fires twice in same realm. |
| `RC5A-P1-16` | `tribulation_phu_bao_latch_unslot_stock_cap_and_sanctuary_pulses` | Armed Phù Bảo fires in tribulation, 0-charge Phù Bảo is unslotted/deleted post-fight, `fight_stock_cap` uses sheet `talisman_stock`, `sanctuary_bonus_rest_pulses` applied ONLY when `_gp_fee` is actually paid, and `replay_fight_id` resolves in `FightPlayback` (or is `None`). |
| `RC5A-P1-17` | `corroborate_clue_and_track_set_rumor_spend_lt_and_season` | Both ops deduct configured LT & advance season time (rejecting when unfunded or out of season time). |
| `RC5A-P1-18` | `unslot_talisman_phu_bao_and_utility_contexts_evade_conceal` | Slot combat talisman & Phù Bảo -> `op: "unslot_talisman"` clears both cleanly; `slot_talisman` preserves `it.template_id`; `toggle_utility_talisman` accepts `"evade"` and `"conceal"`. |
| `RC5A-P1-19` | `learn_diagram_enforces_realm_skill_and_reads_typed_adapted_copy` | Reject learning diagram manual below `realm_min`/`skill_min`; learning manual with typed `it.adapted_copy = Some(true)` persists `adapted_copy: Some(true)` on `PersonTechRecord`. |
| `RC5A-P1-20` | `abode_herbs_pay_seed_cost_uses_single_mk_pool_key` | Buy herb seed -> verify `db.ledger` credits `Holder::Pool(MarketKey("s<id>"))` (NOT `"mk:s<id>"`), `ledger_gap() == 0.0`, and zero phantom `pool:mk:s*` keys exist. |
| `RC5A-P1-21` | `observer_watch_pin_persists_ttd2_and_whitelists_kinds` | Reject bogus `watch_kind`; watch valid NPC + pin replay -> `TTD2` save & reload preserves both and maintains identical `sim_hash()`. |
| `RC5A-P1-22` | `succeed_life_increments_fated_continue_generation` | Execute `succeed_life_cmd` twice in `"continue"` mode -> `session.fated_continue_generation` increments `1 -> 2 -> 3` and unlocks `continue_generation` achievement. |
| `RC5A-P1-23` | `reattune_art_uses_reattune_recipe_not_temper_a` | Run `OP_REATTUNE_ART` -> uses `reattune_art_diff_relief`, v1 fuel/material cost, and proper season focus time (distinct from `OP_TEMPER_A`). |
| `RC5A-P1-24` | `frontend_quiet_preset_preserves_overrides_and_empty_pin_clear` | Set `"quiet"` preset with `watched_milestone: true` -> stays `true`; clear final pin `outliner_pins: []` -> stays empty (no resurrection from `outliner_pins_structured`); `"2x"` rejected/normalized. |
| `RC5A-P1-25` | `breakthrough_pavilion_fee_pays_sect_and_refunds_on_rollback` | Breakthrough at sect-held `tinh_that` credits holding sect treasury; induced tribulation compile error refunds `pavilion_fee` (`balance` exact match). |

### 4.2 Sub-Lane `5B` Mandatory Tests (3 P0 + 16 P1 = 19 Tests)

| RC ID | Mandatory Test Name | Exact Setup & Deterministic Assertion |
|---|---|---|
| `RC5B-P0-01` | `god_mode_rollback_2_consecutive_ops_and_post_ttd2_load` | Run God Op #1, God Op #2 -> `RollbackDivineCheckpoint` succeeds (`Ok`, zero `checkpoint_hash_mismatch`), restores exact pre-Op-#2 hash, keeps `share_host_graphs` intact; repeat after `TTD2` save/load. |
| `RC5B-P0-02` | `combat_rankings_ladder_centered_at_k0_index_256` | Build ladder via `ticker/gd_bridge.rs` & `soak_runner_ratings.rs` from live `combat_rankings.json` -> assert `rung_rating(r, 0) == anchors[r]` within `1e-3` across all 5 realms (zero `+6,992..+8,842` offset). |
| `RC5B-P0-03` | `end_playthrough_and_sandbox_death_settle_purse_and_guard_living` | Test `handle_end_playthrough(false)` & `handle_finalize_sandbox_death` on dead player with 1,000 LT -> `dead_non_player_lt_nz == 0` & beasts released; test `handle_finalize_sandbox_death` on living player -> `Err`; test `retire_peacefully` when `life_over == true` -> `Err`. |
| `RC5B-P1-01` | `ticker_forwards_real_s3_war_deaths_to_dynamic_ages` | Run `S3_sects` producing nonzero `war_deaths` -> assert `S10b_dynamic_ages` receives exact count (not `0`). |
| `RC5B-P1-02` | `worldgen_populates_typed_db_world_w_meta` | `generate_world` -> assert `db.world.w_meta.is_some()` with valid seed/start_year (not hidden only inside `w_world_ledgers`). |
| `RC5B-P1-03` | `worldgen_ordinary_population_builds_traits_power_and_sect_caps` | `generate_world` -> assert ordinary NPCs have balanced gender, non-empty `npc_traits`, non-linear real `power`, no sect exceeds `sect.capacity`, and minor sects receive no high-realm elders. |
| `RC5B-P1-04` | `god_mode_sect_ops_reject_fallen_sects_and_clean_all_markets` | `edit_sect_politics`/`edit_sect_treasury` reject fallen sects; truce decline leaves no split-brain `"peace"`/`wars`; `shatter_sect` removes non-`mk:{sid}` & HQ-anchored markets and preserves dead historical members' `former_sect_id`. |
| `RC5B-P1-05` | `mortal_tick_cap7_cap8_data_driven_and_sun_never_sets_dao_tam` | Closed-door Cap #7 ages by `0.75 * season_years` (honoring `cd_warmup`/`at_home`), Cap #8 travel cultivates at `0.50`, and *Sun That Never Sets* grants `+1.0 dao_tam` per season. |
| `RC5B-P1-06` | `mortal_tick_tu_linh_counted_once_gated_at_home_with_land_match` | Player with Lv.5 `tu_linh` gets `tu_linh` density bonus ONCE at home (not 2x), ZERO away from home (without Cap #14), and cultivation rate scales with real `land_match_mult`. |
| `RC5B-P1-07` | `gia_toc_starting_herbs_mature_units_match_harvest` | Generate `gia_toc` player -> assert starting herbs have consistent season/year age units and mature on expected v1 schedule. |
| `RC5B-P1-08` | `travel_turn_verb_flight_qi_drain_no_lt_fee_and_1s_hazard` | Flight travel charges `0 LT` (applies Qi arrival drain instead), uses `flight_speed`, honors destination override mid-trip, and evaluates data-driven hazard on 1-season trips. |
| `RC5B-P1-09` | `draw_talisman_turn_verb_enforces_materials_tier_odds_and_xp` | `TurnVerb::DrawTalisman` consumes real paper/ink/LT per `crafting_talismans.json`, enforces tier/cargo gates, awards `phu_luc` XP, and fails with `0` materials (zero infinite arbitrage). |
| `RC5B-P1-10` | `storyteller_presets_and_clamps_match_observer_mode_json` | Load `peaceful_dao`, `turbulent_jianghu`, `cataclysmic_chaos` -> exact match to `observer_mode.json`; custom dial clamps to `bounds` (`[0.5, 2.0]` / `[0.5, 2.5]`) and switches preset to `"custom"`. |
| `RC5B-P1-11` | `ticker_passes_gd_to_s2_and_runs_player_beast_season_cleanly` | Mortal tick passes `Some(gd)` to `S2_people`, excludes player beasts from NPC-only `S6_beasts`, includes `S4b_beasts` spawns, and executes `step_natal_nourishment` + `beasts.player_season` + upkeep. |
| `RC5B-P1-12` | `worldgen_cast_hydration_graph_power_masteries_ways_and_seed` | Generate world -> beast attachment preserves Dao Do graph power; cast masteries use `focus`/`has_companions`/`peak_realm`; multi-way `ways_unlocked` preserved with `canonical_dao`; `cast_tp` varies across seeds; `sense_slots` applied. |
| `RC5B-P1-13` | `save_meta_persists_year_across_ttd2_roundtrip` | Encode `TTD2` at `year = 1242, season = 2` -> `decode_world_ttd2` returns `meta.year == 1242` (not `0`). |
| `RC5B-P1-14` | `soak_graph_cache_refreshes_way_catalog_when_npcs_open_ways` | Run soak cache on world where NPC opens `way_nodes_open` after Y1200 -> `SoakGraphCache` supplies live `Some(&DaoWayCatalog)` instead of frozen `None`. |
| `RC5B-P1-15` | `possess_npc_clears_travel_arcs_and_actor_claims` | Possess NPC mid-travel with active `w_npc_arcs` claim -> `agent["travel"]` cleared, arc resolved/cancelled, and `actor_claims` stripped. |
| `RC5B-P1-16` | `god_mode_npc_and_world_verbs_parity_invariants` | `advance_realm` seeds `cong_phap`, updates power via graph, awards `points_total` delta & marks dirty; `trigger_tribulation` NPC death routes through `demographics::npc_death`; `transfer_artifact` rejects destroyed items & strips talisman/prep slots; `edit_trait` checks `opposed_v2`; `force_duel` applies fight outcome. |

### 4.3 Sub-Lane `5C` Mandatory Tests (9 P0 + 14 P1 = 23 Tests)

| RC ID | Mandatory Test Name | Exact Setup & Deterministic Assertion |
|---|---|---|
| `RC5C-P0-01` | `auction_detail_player_entered_and_live_active_state` | Open auction before entry -> `player_entered == false`, lot 0 not `"live"`; add player to `auction.entrants` -> `player_entered == true`, lot 0 `"live"`. |
| `RC5C-P0-02` | `formation_board_and_combat_compiler_read_diag_fight_prep` | Set `diag.offense_talisman` & `diag.defense_talisman` -> `FormationBoardView` returns both IDs; `person_to_sim_build_full` emits `prep:*` & `shield_prep_pts`, skipping `reserved: true` items. |
| `RC5C-P0-03` | `market_view_cargo_shadow_desk_and_place_claim_box` | Build `MarketView` at Y200 `l35` with inventory items, shadow lots (`l35` + `l42`), and `claim:l35:<pid>` -> `cargo_weight > 0`, `cargo_capacity > 0`, `has_shadow_desk == true`, `shadow_fence_mult == 0.70`, `shadow_lots` contains ONLY `l35` lots, `claim_box_count == 1`. |
| `RC5C-P0-04` | `talisman_compiler_w_ref_2587_art_cap_and_stack_sum` | Compile fighter with ward talisman -> `talisman_ward_s` divided by `w_ref = 2.587` (not `1.0`); fill arts to `art_cap` + add 2 non-free slotted talismans -> `compile_build_json` returns `Ok` (no overflow crash); 2 unreserved stacks of same `(tpl, tier)` sum `qty` and skip reserved stacks (including Phù Bảo). |
| `RC5C-P0-05` | `map_snapshot_normalizes_all_9_web_and_10_v1_lenses` | Query `MapSnapshot` for every Web UI lens (`geography`, `great_projects`, `danger_beasts`, `trade_routes`, `diplomatic`, etc.) and v1 lens -> distinct non-fallback overlays; `wars` honors truces; `calamity` matches `world_summary().in_calamity`; `color_slot` matches `owner_sect_id`. |
| `RC5C-P0-06` | `character_finder_filters_before_pagination_and_excludes_beasts` | Populate 600 NPCs + 10 beasts; query `location_filter` matching NPC at rank #550 with `offset=0, limit=50` -> returns that NPC with `total == 1`; unfiltered query omits beasts. |
| `RC5C-P0-07` | `co_residing_requires_dao_lu_and_extras_flag_not_colocation` | Two non-spouses in same town -> `co_residing == false` in both `CharacterView` & `RelationshipsView`; Dao Lu with `extras["co_residing"][id] == false` -> `false`; with `true` -> `true`. |
| `RC5C-P0-08` | `dao_side_tree_dto_exposes_real_free_available_and_remaining` | Character with Lv.3 slotted Cong Phap & `0` shared `tree_points`, `1` free rank spent -> `free_available > 1`, `free_spent == 1`, `free_remaining == free_available - 1 > 0`. |
| `RC5C-P0-09` | `pending_modal_covers_all_blockers_and_glimpse_reads_legacy_keys` | Verify `PendingModalView.has_pending == true` for `pending_tribulation_reward`, `pending_way_glimpse`, and alive `session.life_over == true`; verify `DaoDoView.glimpse_offers` reads `"offer"`, `"way_id"`, `"pinned_way_id"`, and `"preferred_ways"`. |
| `RC5C-P1-01` | `wave12_collection_dtos_populated_from_world_db` | On Y200 fixture: assert non-empty `CharacterView.known_manuals`, `BarterDetailView.peers` (with real tie attitude), `EconomyDetailView.sect_treasuries` (and uncapped `spreads`), `WorldLegendsView.wars`, and `WorldLegendsView.relics`. |
| `RC5C-P1-02` | `tooltips_respect_explicit_typed_prefixes_and_item_catalogs` | Query `stat:<collision>`, `realm:<collision>`, `way:<collision>`, `art:<collision>`, `effect:<collision>` -> resolve to target namespace (never hijacked by `glossary`); `item:<base>` & `item:<combat_item>` resolve cleanly; `"vi-VN"` uses `vi` title. |
| `RC5C-P1-03` | `slotted_techniques_enforce_cap6_and_preserve_adapted_copy` | Character without Cap #6 cannot compile `second_tech`; technique with `adapted_copy: Some(true)` emits `adapted_copy: true` and `0.90x` passive scaling. |
| `RC5C-P1-04` | `abode_detail_applies_price_mult_is_rented_and_valid_works` | Grade-1 abode with Lv.4 formation/work -> `AbodeDetailView` reflects `price_mult(1, 5) == 4.0`; rented room sets `is_rented == true`; fallback work IDs exist in `map_works.json`. |
| `RC5C-P1-05` | `tribulation_detail_scoped_to_current_realm_and_valid_replay` | After realm 2->3 breakthrough, realm-3 `TribulationDetailView` hides realm-2 `last_tribulation_result`; max-realm clamps `target_realm`; `replay_fight_id` is `None` unless stored. |
| `RC5C-P1-06` | `combat_belt_pills_read_typed_quality_template_and_dedup_stack` | Pill with `quality: Some(3), grade: Some(0)` scales by `1 + 0.15 * 3 = 1.45` (clamped `0..=3`); same item ID listed twice fires only once; `multi_slot` counted after skipping invalid/reserved pills. |
| `RC5C-P1-07` | `map_travelers_only_in_transit_respects_fow_and_active_elites` | Stationary NPCs excluded from travelers; unknown-place in-transit NPCs hidden under Mortal FoW; watched cluster preserves watched `sample_name`; sectless `"tong_chu"` excluded from `Elites`. |
| `RC5C-P1-08` | `fight_compile_cap17_truncation_prunes_hooks_and_emits_track_c` | Cap #17 with 2 beasts truncates `comps` to 1 AND emits hooks ONLY for kept beast (zero orphaned hooks in `out["effects"]`); emits `carried_ground_share`, held-effect `diagram_always`, and effect-granted `free_slots`. |
| `RC5C-P1-09` | `tie_row_dto_separates_currency_debt_lt_from_debt_strength` | Tie with `debt_s = 60` and no `amount_lt` emits `debt_lt == 0.0` (and `debt_strength == 60.0` once `sim-api` lands); tie with `amount_lt = 250` emits `debt_lt == 250.0`. |
| `RC5C-P1-10` | `sect_view_lists_vassals_and_seasonal_treasury_shop_stock` | Y200 overlord sect (`s1`) emits its vassals in `diplomacy` with `is_vassal` / `"vassal"`; all 50 active Y200 sects emit non-empty `treasury_shop` matching `SectEconomy::treasury_stock_for` with zero bound/reserved items. |
| `RC5C-P1-11` | `talisman_detail_exposes_slot_status_qty_and_locks` | Slotted combat talisman & reserved `pha_canh` stack -> `TalismanDetailView` returns exact `qty`, `is_slotted`, `slot_index`, `reserved`, `consigned`. |
| `RC5C-P1-12` | `beasts_detail_filters_locked_eggs_and_valid_feed_cores` | Reserved/consigned eggs excluded; `feed_item_ids` contains ONLY `resource_kind == "beast"` cores & matching-element unplanted herbs (never iron ore). |
| `RC5C-P1-13` | `succession_detail_can_retire_peacefully_matches_backend_gate` | Realm-4 Lv.100 player -> `can_retire_peacefully == false`; Realm-4 Lv.110 with pending event -> `false`; Realm-4 Lv.110 with no blocker -> `true`; emits `playthrough_mode`. |
| `RC5C-P1-14` | `fight_compile_sheet_populates_dormant_formations` | Dormant abode formation in `place.qi["abode"]["dormant"]` is populated into `SheetContext.dormant_formations` and excluded from active `StatSheet` Phase 3 bonuses. |

---

## 5. Tight-LOC Split Watchlist (`<= 780` Non-Test Rust LOC Hard Cap)

Every Wave 13 worker MUST check this table BEFORE editing any file `>= 600` LOC. If a planned fix would push non-test LOC past `780`, extract a clean helper submodule first (and place new unit tests in `*_tests.rs` submodules).

| Sub-Lane | File Path (`v2/crates/sim-session/`) | Current LOC | Headroom (`780 - LOC`) | Wave 13 RCs Touching File | Mandatory Pre-Split Strategy |
|---|---|---:|---:|---|---|
| **`5C`** | `src/views/lifecycle.rs` | **769** | **11** | `RC5C-P0-09`, `RC5C-P1-05`, `RC5C-P1-13` | **CRITICAL — SPLIT FIRST**: extract `build_pending_modal*` + `expand_perk_offers` into `src/views/lifecycle_modals.rs` (~190 LOC freed). |
| **`5B`** | `tests/wave7a1_combat_trib_dao.rs` | **768** | **12** | Test suite | **DO NOT APPEND**: put Wave 13 regression tests into new `tests/wave13_rc6_05_{5a,5b,5c}.rs`. |
| **`5B`** | `src/ticker/turn_verbs.rs` | **760** | **20** | `RC5B-P1-08`, `RC5B-P1-09`, `RC5B-P3-02` | **CRITICAL — SPLIT FIRST**: extract `exec_draw_talisman_turn_verb` & `exec_explore_turn_verb` into `src/ticker/turn_verbs_craft.rs`. |
| **`5B`** | `src/worldgen_topo.rs` | **758** | **22** | `RC5B-P2-01` | Tight: keep fallen-sect typed field change net `<= +4` LOC, or extract `seed_fallen_sects` into `worldgen_sites.rs`. |
| **`5B`** | `src/god_mode/ops_npc.rs` | **751** | **29** | `RC5B-P1-16` | **SPLIT BEFORE EXPANDING**: extract `op_trigger_tribulation` into `src/god_mode/ops_npc_trib.rs` (~180 LOC freed). |
| **`5A`** | `src/actions/dao.rs` | **743** | **37** | `RC5A-P2-07` | Tiny 1-line fix (`&manuals.tech_kinds`), stays `<= 750` LOC; put unit tests in `actions/dao_helpers.rs` or `actions/dao_tests.rs`. |
| **`5A`** | `src/actions/abode_beasts.rs` | **740** | **40** | `RC5A-P0-09`, `RC5A-P1-06`, `RC5A-P2-01`, `RC5A-P2-02`, `RC5A-P2-04` | **CRITICAL — SPLIT FIRST**: extract `op_open_abode`, `op_leave_abode`, `op_raise_abode`, `op_take_residence_inner`, `op_build_work` into `src/actions/abode_ops.rs` (~320 LOC freed). |
| **`5C`** | `src/views/dao.rs` | **731** | **49** | `RC5C-P0-08`, `RC5C-P0-09`, `RC5C-P2-06`, `RC5C-P3-01` | **SPLIT RECOMMENDED**: move `build_all_side_trees` + `build_glimpse_offers` into `src/views/dao_helpers.rs` (currently 293 LOC!). |
| **`5A`** | `src/actions/turn_cult_trib.rs` | **728** | **52** | `RC5A-P0-05`, `RC5A-P0-11`, `RC5A-P1-16` | **SPLIT FIRST**: extract `end_player_life` + shared `settle_player_death_world_effects` into `src/actions/turn_cult_death.rs` (~160 LOC freed). |
| **`5A`** | `src/actions/observer.rs` | **727** | **53** | `RC5A-P0-05`, `RC5A-P0-11`, `RC5A-P1-05`, `RC5A-P1-12`, `RC5A-P1-21`, `RC5A-P2-04`, `RC5A-P2-13` | **CRITICAL — SPLIT FIRST**: split diagram/fight-prep handlers (`raise_diagram`, `SetFightPrep`, `place_diagram_art`, `player_owns_art`) into `src/actions/observer_diagrams.rs`. |
| **`5A`** | `src/actions/sects.rs` | **727** | **53** | `RC5A-P1-13`, `RC5A-P2-12`, `RC5A-P3-02` | Keep concise (`<= +30` LOC) or move `challenge_head_cmd` + `atone_cmd` into `src/actions/sects_ops.rs`. |
| **`5A`** | `src/host_commands.rs` | **718** | **62** | `RC5A-P1-01`, `RC5A-P1-02`, `RC5A-P1-04`, `RC5A-P1-13`, `RC5A-P2-06`, `RC5A-P3-01` | Extract `handle_run_turn_verb` into `src/host_turn_verbs.rs` if edits exceed +45 LOC. |
| **`5C`** | `src/views/craft_abode.rs` | **715** | **65** | `RC5C-P0-01`, `RC5C-P1-04`, `RC5C-P3-02` | Watch cap: extract `build_auction_detail*` into `src/views/craft_abode_auction.rs` if edits exceed +50 LOC. |
| **`5A`** | `src/actions/beasts_colonies.rs` | **711** | **69** | `RC5A-P1-06` | Extract colony evolution / feeding helpers into `src/actions/beasts_colonies_ops.rs` if edits exceed +50 LOC. |
| **`5B`** | `src/worldgen_cast_builds.rs` | **710** | **70** | `RC5B-P1-12` | Watch cap: move gear/slot & Dao Way hydration helpers into `src/worldgen_cast_helpers.rs`. |
| **`5C`** | `src/views/fight_companions.rs` | **704** | **76** | `RC5C-P1-03`, `RC5C-P1-08`, `RC5C-P2-05` | Watch cap when adding Cap #6 & Track C / Cap #17 hook pruning; move `FreeSlotTracker` if needed. |
| **`5B`** | `tests/god_mode_rollback.rs` | **703** | **77** | `RC5B-P0-01` tests | Keep new rollback regression tests under +60 LOC or place in `tests/wave13_rc6_05_5b.rs`. |
| **`5B`** | `src/ticker/helpers.rs` | **701** | **79** | `RC5B-P1-05`, `RC5B-P1-06`, `RC5B-P1-11`, `RC5B-P2-02` | Watch cap: move player seasonal beast/natal hooks into `src/ticker/helpers_player.rs` (currently ~485 LOC). |
| **`5B`** | `src/worldgen_history.rs` | **701** | **79** | `RC5B-P1-12` | Keep edits surgical (`<= +45` LOC); share helper in `worldgen_cast_helpers.rs`. |
| **`5B`** | `src/soak_runner_metrics.rs` | **698** | **82** | `RC5B-P2-05` | Safe headroom (`<= +20` LOC). |
| **`5A`** | `src/actions/turn_cult.rs` | **690** | **90** | `RC5A-P0-02`, `RC5A-P1-14`, `RC5A-P1-15`, `RC5A-P1-25`, `RC5A-P2-03` | Watch cap: Cap #22/#23 + meditation fix may approach 760 LOC; extract Cap #22/#23 helper into `turn_cult_trib.rs` or `turn_cult_bt.rs`. |
| **`5A`** | `src/actions/turn_cult_treasures.rs` | **675** | **105** | `RC5A-P2-07` | Safe headroom (+5 LOC). |
| **`5B`** | `src/ticker/mod.rs` | **671** | **109** | `RC5B-P1-01`, `RC5B-P1-11`, `RC5B-P2-07` | Safe headroom (+30 LOC). |
| **`5C`** | `src/views/character.rs` | **671** | **109** | `RC5C-P0-07`, `RC5C-P1-01`, `RC5C-P2-01`, `RC5C-P3-02` | Watch cap: move `build_known_manuals` into `src/views/character_sheet.rs` (only 96 LOC!). |
| **`5C`** | `src/views/story.rs` | **670** | **110** | `RC5C-P0-07`, `RC5C-P1-09`, `RC5C-P2-01`, `RC5C-P2-07` | Safe headroom (+50 LOC). |
| **`5C`** | `src/host_dispatch.rs` | **663** | **117** | `RC5C-P0-06`, `RC5C-P0-05`, `RC5C-P3-02` | Safe headroom (+20 LOC). |
| **`5C`** | `src/views/fight_compile_talismans.rs` | **660** | **120** | `RC5C-P0-02`, `RC5C-P0-04` | Safe headroom (+60 LOC). |
| **`5B`** | `src/god_mode/mod.rs` | **646** | **134** | `RC5B-P0-01` | Safe headroom (+40 LOC). |
| **`5C`** | `src/views/fight_compile.rs` | **646** | **134** | `RC5C-P1-08`, `RC5C-P3-02` | Safe headroom (+30 LOC). |
| **`5C`** | `src/views/fight_compile_sheet.rs` | **644** | **136** | `RC5C-P1-14`, `RC5C-P2-05`, `RC5C-P3-02` | Safe headroom (+40 LOC). |
| **`5C`** | `src/views/fight_compile_extra.rs` | **639** | **141** | `RC5C-P1-03`, `RC5C-P1-08` | Safe headroom (+50 LOC). |
| **`5B`** | `src/soak_runner.rs` | **630** | **150** | `RC5B-P2-05` | Safe headroom (+25 LOC). |
| **`5B`** | `src/worldgen_history_events.rs` | **618** | **162** | `RC5B-P2-01` | Safe headroom (+30 LOC). |
| **`5B`** | `src/worldgen.rs` | **606** | **174** | `RC5B-P1-02`, `RC5B-P1-03` | Safe headroom (+60 LOC). |
| **`5A`** | `src/actions/refining_talisman.rs` | **600** | **180** | `RC5A-P0-03`, `RC5A-P0-04`, `RC5A-P1-23` | Safe headroom (+50 LOC). |

---

## 6. Rejected False Positives & Stripped Partial False Positives (With Live Proof)

### 6.1 Full False Positives Rejected (`FALSE_POSITIVES=2`)

1. **`FP-01` — `R6_X04:R6-X04-P1-07` (`ItemCardDto.sealed` for `dao_an` unsealing)**
   - **Live Proof**: `v2/crates/sim-session/src/actions/turn_cult_treasures.rs:58-65` explicitly retires `"unseal_item"` (`"The seal finds nothing to open: the Đạo Đồ has no hidden clusters (rule 6, retired)."`). `sim-session` is intentionally behaving per retired rule 6; only the dead `Unseal` button in `apps/web` needs removal (routed to `Cross-Crate Handoffs -> apps/web`, matching `R6_H19:H19-10`).
2. **`FP-02` — `R6_H11:P1-6` (`actions/refining.rs:390,408` "1-based `ndef.grade` indexed into 0-based `blueprint_min_tier` / `blueprint_min_level` is off-by-one")**
   - **Oracle Proof**: V1 oracle `my-game-oracle/src/gameplay/crafting/refinery.gd:1844-1853` explicitly reads `var grade: int = int(tmpl.get("grade", 1))` and indexes `bp_min_tiers[clampi(grade, 0, bp_min_tiers.size() - 1)]` (and `bp_mins[clampi(grade, 0, 3)]` at L776). Grade 0 is Phàm (ordinary custom), while named blueprints have `grade` 1..3 (Hạ -> min tier 0 / lv 1, Trung -> min tier 1 / lv 3, Thượng -> min tier 2 / lv 5). The real bug on this seam is **0-based vs 1-based `tier`** (`RC5A-P0-04`), NOT `grade` indexing.

### 6.2 Partial False Positives Stripped From Valid Merged Findings (5)

- **`PFP-01` (`R6_N03:P1-3`)**: Claim that `meditate_heart_demon` spends `0` seasons is **FALSE** — `host_commands.rs:176-198` intercepts `Command::MeditateHeartDemon` and calls `self.step_with_observer(false, "", None)` (advances 1 idle season). Companion real defect (`heart_demon_used` F7 hijack & hardcoded `6..10`) is retained in `RC5A-P1-14`.
- **`PFP-02` (`R6_X02:P2-03`)**: Claim that `attempt_ascension_inner` omits pending-event lock is **FALSE** — `Command::AttemptAscension` runs inside `guard_wave3_command` (`actions/mod.rs:461`), which enforces `has_real_pending_event`. Companion real defects (`pavilion_fee` rollback leak + `_gp_fee` free sanctuary mitigation) are retained in `RC5A-P1-25` & `RC5A-P1-16`.
- **`PFP-03` (`R6_X02:P0-05`)**: Sub-claim that Phù Bảo must be created with `bound: true` is **FALSE** — v1 oracle `item_factory.gd:2125` sets `"bound": bool(opts.get("bound", false))`, `sim-world/src/economy/outbound.rs:186` rejects `bound == Some(true)`, and `sim-world/src/economy/market_eval.rs:38` classifies `is_phu_bao` as a tradeable Tier-2 non-fungible. `R6_N11:P0-6` (`bound: Some(false)`) is authoritative (`RC5A-P0-06`).
- **`PFP-04` (`R6_N19-17` / `R6_H19-19`)**: Any attribution to `sim-session` `VALID_COLONY_MODES` is **FALSE** — v1 oracle `insect_colony_keeper.gd:5` defines `const VALID_MODES = ["breed", "maintain", "dormant"]`. `actions/beasts_colonies.rs` is 100% v1-faithful; bug is purely in `apps/web` (`COLONY_MODES`).
- **`PFP-05` (`R6_H19-13` / `R6_N19-20`)**: Claim that abode `map_works` should have a hard `max_level` cap (e.g. `grade.clamp(1, 5)`) is **FALSE** — live `assets/data/map_works.json:3` (`_doc`) & `cave_abode.gd:221-230` confirm layer-1 & layer-2 works have NO hard `max_level` (user decision 2026-11-24; governed by `slots(grade)` & `price_mult(grade, level)` above `free_level = grade + 2`). Companion `price_mult`/`is_rented`/fallback-ID defects are retained in `RC5C-P1-04` & `RC5A-P2-02`.

---

## 7. Deduplication Ledger (`DUPLICATES_MERGED=239`)

Every one of the `239` merged duplicates is traced cleanly to its owning verified Root Cause:

- **`5A` Merges (80)**:
  - `RC5A-P0-01` <- `X02:P1-06`, `H11:P1-16`
  - `RC5A-P0-02` <- `H11:P0-1`, `X02:P0-06`, `X03:05`, `N03:P1-1`, `H03:P1-07`
  - `RC5A-P0-03` <- `H11:P2-4`
  - `RC5A-P0-04` <- `X02:P1-07`, `X04:P2-07`, `N19:21`, `H19:01`
  - `RC5A-P0-05` <- `X02:P0-01`
  - `RC5A-P0-06` <- `N11:P1-6`, `H11:P3-7`, `X02:P0-05`, `X04:P1-10`, `N19:09`, `H19:04`
  - `RC5A-P0-08` <- `H11:P1-4`, `N20:P1-04`
  - `RC5A-P0-09` <- `H11:P1-17`, `H11:P3-8`, `X03:06`, `H19:05`
  - `RC5A-P0-13` <- `H20:P0-2`
  - `RC5A-P1-01` <- `H11:P1-11`, `X03:09`
  - `RC5A-P1-02` <- `H11:P1-1`
  - `RC5A-P1-04` <- `N11:P2-6`, `X03:18`
  - `RC5A-P1-06` <- `H11:P1-9`, `H11:P1-10`, `X02:P1-08`
  - `RC5A-P1-07` <- `H11:P1-15`, `X03:08`
  - `RC5A-P1-08` <- `H11:P0-4`
  - `RC5A-P1-09` <- `N20:P2-06`
  - `RC5A-P1-10` <- `H11:P1-14`
  - `RC5A-P1-11` <- `X02:P1-10`
  - `RC5A-P1-12` <- `H11:P0-3`
  - `RC5A-P1-15` <- `X02:P1-05`, `N03:P1-5`, `H03:P1-03`
  - `RC5A-P1-16` <- `X02:P1-02`, `H11:P3-10`
  - `RC5A-P1-18` <- `H11:P2-5`, `H11:P2-6`, `N19:18`, `H19:06`, `H19:07`
  - `RC5A-P1-21` <- `H11:P2-13`
  - `RC5A-P1-24` <- `N01:12`, `H01:P1-3`, `H01:P2-1`
  - `RC5A-P1-25` <- `X02:P2-03`, `X03:24`, `H03:P1-06`
  - `RC5A-P2-03` <- `H11:P2-2`, `H11:P2-3`, `H11:P2-7`, `H11:P3-3`, `X02:P2-04`
  - `RC5A-P2-04` <- `H11:P2-9`
  - `RC5A-P2-05` <- `H11:P3-12`
  - `RC5A-P2-06` <- `H01:P2-4`
  - `RC5A-P2-07` <- `N03:P2-2`, `H03:P2-01`, `H03:P2-03`, `H03:P2-05`
  - `RC5A-P2-09` <- `H11:P2-1`, `H01:P3-5`
  - `RC5A-P2-12` <- `H11:P2-12`
  - `RC5A-P3-01` <- `H11:P3-2`, `H11:P3-11`
  - `RC5A-P3-02` <- `H11:P3-5`, `H11:P3-9`, `H11:P3-13`
- **`5B` Merges (45)**:
  - `RC5B-P0-01` <- `N12:14`, `H12:P2-01`
  - `RC5B-P0-03` <- `H11:P3-6`, `H12:P1-06`
  - `RC5B-P1-01` <- `H12:P1-02`, `X03:11`
  - `RC5B-P1-03` <- `H12:P2-04`
  - `RC5B-P1-04` <- `H12:P1-09`, `H12:P1-10`, `H12:P3-05`
  - `RC5B-P1-05` <- `H12:P1-03`, `N03:P1-4`, `H03:P1-01`, `H03:P1-02`, `H03:P1-04`
  - `RC5B-P1-07` <- `H12:P3-09`
  - `RC5B-P1-08` <- `H12:P2-10`
  - `RC5B-P1-09` <- `N12:19`, `H12:P1-05`
  - `RC5B-P1-11` <- `H12:P1-04`, `X03:12`
  - `RC5B-P1-12` <- `H12:P1-01`, `H12:P2-05`, `H12:P2-06`, `H12:P2-07`, `H12:P2-09`, `H03:P1-08`
  - `RC5B-P1-14` <- `H12:P1-11`
  - `RC5B-P1-15` <- `H12:P1-07`
  - `RC5B-P1-16` <- `H12:P1-08`, `H12:P2-02`, `H12:P2-12`, `H12:P2-15`, `H12:P2-16`, `X03:21`
  - `RC5B-P2-01` <- `H12:P2-08`, `X03:20`, `X03:23`
  - `RC5B-P2-03` <- `H12:P3-04`
  - `RC5B-P2-04` <- `H12:P2-11`
  - `RC5B-P2-05` <- `H12:P3-07`, `H12:P3-08`
  - `RC5B-P2-06` <- `H12:P2-14`
  - `RC5B-P2-07` <- `X03:19`
  - `RC5B-P3-01` <- `H12:P3-02`
  - `RC5B-P3-02` <- `H12:P3-10`
- **`5C` Merges (114)**:
  - `RC5C-P0-01` <- `H13:23`, `X04:P0-01`, `N01:01`, `N20:P0-01`, `H20:P0-1`
  - `RC5C-P0-02` <- `H13:02`, `H13:03`, `X04:P1-06`, `N01:06`, `N19:04`, `H19:03`
  - `RC5C-P0-03` <- `H13:09`, `H13:10`, `H13:21`, `X03:16`, `X04:P0-05`, `N01:02`, `N20:P0-03`, `N20:P1-02`, `H20:P1-1`, `H20:P1-2`
  - `RC5C-P0-04` <- `H13:06`, `H13:16`, `X02:P0-04`
  - `RC5C-P0-05` <- `H13:01`, `H13:14`, `H13:37`, `H01:P1-2`
  - `RC5C-P0-06` <- `H13:04`, `N01:05`, `N20:P3-01`
  - `RC5C-P0-07` <- `X04:P0-04`, `N01:04`, `N19:12`, `H19:08`, `N20:P0-04`, `H20:P1-7`
  - `RC5C-P0-08` <- `H13:08`, `X02:P1-09`, `N01:03`, `N03:P2-5`, `N19:01`, `H19:11`
  - `RC5C-P0-09` <- `H13:28`, `X04:P0-03`, `N19:03`
  - `RC5C-P1-01` <- `H13:24`, `H13:25`, `H13:31`, `H13:33`, `X04:P1-05`, `X04:P2-01`, `N01:13`, `N19:11`, `H19:09`, `N20:P2-01`, `N20:P2-02`, `N20:P2-04`
  - `RC5C-P1-02` <- `H13:15`, `H13:34`
  - `RC5C-P1-04` <- `H13:11`, `H13:22`, `X04:P2-02`, `N01:11`, `N19:08`, `N19:20`, `H19:13`, `H19:35`
  - `RC5C-P1-05` <- `H13:27`, `N19:07`
  - `RC5C-P1-06` <- `H13:05`, `H13:39`, `X02:P1-03`, `X03:13`
  - `RC5C-P1-07` <- `H13:35`, `H13:48`
  - `RC5C-P1-08` <- `H13:07`, `X02:P1-04`
  - `RC5C-P1-09` <- `N01:09`, `H01:P1-1`, `N20:P1-10`
  - `RC5C-P1-10` <- `X04:P1-08`, `N20:P1-07`, `N20:P1-08`, `H20:P1-9`
  - `RC5C-P1-11` <- `N19:10`, `N19:19`, `H19:16`, `H19:28`
  - `RC5C-P1-13` <- `N20:P1-12`, `H20:P1-10`, `H20:P2-10`
  - `RC5C-P1-14` <- `N03:P3-2`, `H03:P1-05`
  - `RC5C-P2-01` <- `N13:P2-04`, `H13:26`, `N19:22`
  - `RC5C-P2-02` <- `N13:P3-01`, `H13:32`
  - `RC5C-P2-04` <- `H13:29`, `H13:30`, `H13:44`, `H13:45`
  - `RC5C-P2-05` <- `H13:18`
  - `RC5C-P2-06` <- `H13:20`, `N03:P2-6`
  - `RC5C-P2-07` <- `N20:P2-07`
  - `RC5C-P3-01` <- `H13:40`
  - `RC5C-P3-02` <- `H13:38`, `H13:41`, `H13:42`, `H13:46`, `H13:47`, `H03:P3-01`, `H03:P3-05`

---

## 8. Cross-Crate Handoffs (Non-`sim-session` Items Excluded From `RC6_05`)

These items surfaced in the 11 cross-cutting reports and were verified to have their root cause strictly outside `sim-session` (not counted in `RC6_05` `RAW_INPUT` or `ROOT_CAUSES`):

| Target Crate / Lane | Finding IDs | Root Cause Summary & Coordination Seam |
|---|---|---|
| **`sim-story`** | `R6_X03:X03-01` (P0), `R6_X03:X03-03` (P0), `R6_X03:X03-17` (P1) | `abs_season_of_db` doubles `abs_season` (`year*4 + w_clock["season"]`); `settle_heir_estate_ex` mutates `b.location_id` without `set_person_location` (corrupting `by_place`/`by_province`); `arc_tempo_mult` unread by `sim-story`. |
| **`sim-world`** | `R6_N03:P0-1` (P0), `R6_N03:P1-6` (P1), `R6_N03:P2-4` (P2), `R6_N20:P1-06` (P1), `R6_X03:X03-22` (P2) | `build_gen/generator.rs` passes `has_build_arts` into `has_initial_keystone` & omits full `AllocProfile`; `way_points_spent_from_record` counts 1 instead of `dao_node_cost=2`; `sects/members::join_sect` rejects branch halls (`hall_of` / `sect_hall`); `S11_prune` misses `"issuer_id"` & `"player_id"` on active quests; port `SectEconomy::treasury_stock_for` for **IC-17(1)**. |
| **`sim-rules` / `sim-combat`** | `R6_X02:P0-02`, `R6_X02:P0-03`, `R6_X02:P2-05`, `R6_N03:P2-1`, `R6_N03:P2-3`, `R6_H03:P2-02..07`, `R6_H03:P3-02..04` | `sim-combat` / `sim-rules` formula, `classify_cluster_nodes` tie-breaking (`9508`/`9734`), and `LandQi.land_match` helper needed by `RC5B-P1-06` & `RC5C-P2-01`. |
| **`sim-api` / `@ttd/bridge-types`** | `R6_N01:N01-07`, `N01-08`, `N01-14`, `R6_H01:P2-2`, `P2-5`, `P2-7`, `P3-4` | Add `PendingModalPayload::{TribulationReward, WayGlimpse}` (**IC-08**), `AbodeDetailView.{is_rented, default_price_mult=1.0}` (**IC-13**), `TalismanItemDto.{qty, is_slotted, slot_index, reserved, consigned}` (**IC-15**), `SectWarDto.is_vassal`, `SuccessionDetailView.playthrough_mode`, `TieRowDto.debt_strength` (**IC-17**), `#[ts(optional)]` on `BarterCommit` boot fields, and `SettingsView` audio default `80`. |
| **`apps/web` / `apps/desktop`** | `R6_X04:P1-11`, `P1-12`, `P2-04`, `P2-08`; `R6_N01:N01-07`, `N01-10`; `R6_N19:02`, `05`, `06`, `13`, `17`; `R6_H19:02`, `10`, `12`, `14`, `17`, `19..22`, `29`; `R6_N20:P1-01`, `P1-05`, `P1-09`, `P1-11`, `P2-03`, `P2-05`; `R6_H20:P1-4`, `P1-6`, `P2-3`, `P3-8` | Remove `BARTER_BOOT_WIRE_SUPPORTED = false`; wake dormant insect colony via `set_colony_mode` before `set_colony_deploy` & fix `COLONY_MODES` (3 v1 modes: `breed`/`maintain`/`dormant`); remove retired `dao_an` `Unseal` button; fix `InsectsTab` `realm_index !== null` & 5 TS `Extended*` narrowing overrides; fix `RefiningRecipesTab` `T${tier + 1}` label; fix `MarketDetailPane`, `AuctionLiveStage`, `CharacterFinder` stale-world freeze, `WorldLegendsTabs` `s*` routing, `ProvinceWorksTab` 50 LT clamp, `text_norm.ts` non-BMP guard, and `zh_CN` two-arg `uiText`. |
| **`sim-session` Save Lane (Excluded)** | `R6_X03:X03-14` (`save_world.rs` / `save_sparse*.rs`) | Strictly excluded from `RC6_05` per lane charter (`save_sparse*.rs` & `save_world.rs`). |
