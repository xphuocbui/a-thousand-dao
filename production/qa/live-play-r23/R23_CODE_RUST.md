COUNTS: P0=0 P1=0

# Wave 23 Rust Code-Delta Verification Audit (`R23_CODE_RUST`)

- **Audit Scope:** Blind, read-only code-delta audit of all `55` Wave 22 modified Rust production files across `w22-r1`..`w22-r6` plus `events/materialize.rs` (`w22-final-green-rust`), immediate call sites across `sim-session`, `sim-world`, `sim-story`, `sim-state`, and `sim-data`, live data fixtures (`assets/data/*.json`, `v2/tests/sim-oracle-tests/fixtures/y200_prestate.json`), and the `6` updated legacy test files.
- **Fixes Audited:** `40` active Wave 22 Rust fixes (`2` P0 + `38` P1: `P0-1`, `P0-2`, `P1-S1..S5`, `P1-W1..W6`, `P1-ST01..ST30` excluding the `3` dropped unreachable/pre-guarded Rust items `P1-ST02`, `P1-ST07`, `P1-ST11` and `3` Web-only live-play items).
- **Verdict:** **PASS — `0` reproducible P0 and `0` reproducible P1 bugs remain.** All `40` Wave 22 fixes closed their root causes cleanly without introducing new P0/P1 regressions at their call sites.

---

## 1. Static Hygiene & Regression Suite Inventory

- **`python -I v2/tools/v2_check.py --only sizes,banned`:**
  - `[PASS] sizes (1116 prod file(s) checked, 781 exempt, 0 warning(s), 0 error(s))`
  - `[PASS] banned (1785 file(s) scanned, 0 violation(s))`
- **Line-ending & LOC check across all `55` Wave 22 production files:** `0` CR bytes (`cr_bad=[]`), `0` files over `780` LOC (`over_780=[]`).
- **Dedicated Wave 22 regression test suites (`43` `#[test]` cases, `0` CR bytes):**
  - `v2/crates/sim-session/tests/wave22_session_regressions.rs` (`6` tests)
  - `v2/crates/sim-world/tests/wave22_world_regressions.rs` (`7` tests)
  - `v2/crates/sim-story/tests/wave22_events_l10n_regressions.rs` (`9` tests)
  - `v2/crates/sim-story/tests/wave22_quests_regressions.rs` (`7` tests)
  - `v2/crates/sim-story/tests/wave22_agency_regressions.rs` (`8` tests)
  - `v2/crates/sim-story/tests/wave22_interaction_regressions.rs` (`6` tests)
- **Legacy test updates audited (`w22-final-green-rust`):** Verified `story_agency_w16.rs:970` (`!db.markets.contains_key("mk:s2")` for `P0-1`), `story_lore_quests_w19.rs:690` (`event_type == Some("npc_event")` for `P1-ST08`), `wave14_4b_regressions_is_b.rs:463` (hidden `l3` not leaked for `P1-ST27`), `wave15_4b_quests_inter.rs:418-420` (advances past stage `0` before abandon-outcome test for `P1-ST16`), `wave14_4b_regressions_b.rs`, and `world_sects_ties_w13_sects_ops.rs:88-89` (isolates dome defense without bogus non-region `DEF_SEAT` for `P1-W4`). All updates reflect intentional Wave 22 behavior fixes, not masked regressions.

---

## 2. Full 40-Fix Verification Matrix

### P0 Fixes (`2 / 2` Verified Closed)

| ID | File(s) & Lines | Root-Cause Closure & Call-Site Proof | Verdict |
| --- | --- | --- | --- |
| `P0-1` | `v2/crates/sim-story/src/agency/dynamic_ages_gp_ops.rs` (`detach_demoted_sect_market`) | Cancels active `"announced"`/`"open"` auctions owned by `sk`/`hq_id` via `sim_world::auctions::cancel_auction(db, &aid, "sect_fallen")` (`auctions/mod.rs:375`) BEFORE sweeping `Holder::Pool`/`Holder::Stash`; migrates both `Value::Object` and `Value::Array` `regions` schemas into `dst_mk` without clobbering existing entries or orphaning regions; removes `mk:<sk>` from `db.markets`, strips `mk_links`, and clears `"sig"`. Parity verified against v1 `dynamic_ages_engine.gd:3505-3560`. | **CLOSED** |
| `P0-2` | `v2/crates/sim-story/src/events/materialize.rs:416,486-496`, `pulse.rs:265,386,567,636`, `pulse_hooks.rs:132`, `engine_queue.rs:139,275,344` | `materialize_event` appends `free_exit` when `!choices.is_empty() && ((source != "npc" && !unlocked_any) || (unlocked_any && all_unlocked_unaffordable))`. NPC events (`source == "npc"`) drop failing choices at L416 without synthesizing `free_exit` so all-locked NPC events skip cleanly via `validator.rs:432` / `pulse_hooks.rs:498`. All player delivery gates verify `ev.choices.iter().any(|c| !c.locked)`. | **CLOSED** |

### Lane 1 — `sim-session` Views & Actions (`5 / 5` P1 + `P1-ST27` FoW Verified Closed)

| ID | File(s) & Lines | Root-Cause Closure & Call-Site Proof | Verdict |
| --- | --- | --- | --- |
| `P1-S1` | `v2/crates/sim-session/src/views/world_market_shadow.rs:19-27`, `views/world_market.rs:365` | `is_unbuyable_pool_good` filters `SPIRIT_STONE_ORE` and all breakthrough main herbs (`anh_tam_lien`, `hoa_than_qua`, `hoang_tinh_sam`, `kim_tuy_qua`), matching `market_ops.rs:627-633`. Verified on `y200_prestate.json`: `0` remaining non-catalogue/non-fungible goods across all `10` live market pools; `shared_session.ts:475->562` loads GameData before `import_godot_json`, and `post_load_normalize` (`host_io.rs:116`) -> `hydrate_after_load` (`runtime.rs:194`) -> `ensure_gd_caches` (`runtime.rs:118`) initializes `goods_catalogue()` before Turn 0. | **CLOSED** |
| `P1-S2` | `v2/crates/sim-session/src/views/map_snapshot.rs:671-698`, `host_views.rs:498,596` | `province_qi_and_market` aggregates max finite `land_density`/`density` and any `market == Some(true)` across `seat` plus all `prov.places`, feeding `qi_density` and the `+0.15` `trade_routes` uplift (`host_views.rs:596`) for all seatless provinces. | **CLOSED** |
| `P1-S3` | `v2/crates/sim-session/src/actions/guards.rs:102,174`, `economy.rs:606`, `sects.rs:59`, `refining_talisman_guards.rs:557`, `turn_cult.rs:494`, `turn_cult_bt.rs:133`, `turn_cult_trib.rs:683` | All `event_waiting` error paths keep wire code `"event_waiting"` and emit human-readable prose (`EVENT_WAITING_MSG` or context-specific sentences in `observer.rs:184` / `turn_cult_items.rs:483`). Full `sim-session` scan confirms `0` raw `"event_waiting"` message strings remain. | **CLOSED** |
| `P1-S4` | `v2/crates/sim-session/src/actions/refining_talisman_guards.rs:515-535,568,666,717` | `utility_talisman_ack_msg` and `phu_bao_flag_ack_msg` replace raw `"enabled=true"` / `"{key}={val}"` debug strings with clean player-facing ack messages across all utility contexts and Phù Bảo flags. | **CLOSED** |
| `P1-S5` | `v2/crates/sim-session/src/views/craft_abode_extra.rs:21-52,93-97` | `peer_has_tier1_barter_stock` matches `op_barter_tier1` (`world_misc_auction.rs:42-98`) 1:1 (non-hostile `attitude >= -20`, unequipped/unprotected, non-planted, `!is_non_fungible`, `!is_item_unique`, unnamed, `tier <= 1`). Verified against live `y200_prestate.json` at `l51` (with `hydrate_godot/mod.rs:239-290` `_tref`/`_cp`/`_ad` expansion): all 5 earlier peers (`p581`..`p851`) carry only authored `cong_phap` / equipped gear, so default open cleanly promotes `p909` (`Mạc Tiểu Triện`, Tier-0 `doc_sat_phu`, `v_appraised = 8`) first and `p5350` (`Cao Điệp`) second. | **CLOSED** |
| `P1-ST27` (FoW) | `v2/crates/sim-session/src/actions/guards.rs:108-159`, `actions/story_ops.rs:518`, `views/mod.rs:433-468` | `interact_npc_cmd` (which serves both `interact_npc` and `call_favour`) calls `sync_revealed_places_to_knowledge` after success, skipping `hidden == Some(true)` places and appending to `session.knowledge["places"]` (`y200_prestate.json` holds `673`-entry `list`). `is_place_visible` also honors `player_revealed_place(player, &p.id)` directly while keeping `hidden == Some(true)` strictly hidden. | **CLOSED** |

### Lane 2 — `sim-world` Demographics, Provinces, Sects & Economy (`6 / 6` P1 Verified Closed)

| ID | File(s) & Lines | Root-Cause Closure & Call-Site Proof | Verdict |
| --- | --- | --- | --- |
| `P1-W1` | `v2/crates/sim-world/src/demographics/beasts_upkeep.rs` | Computes `disposable_above_reserve` before burning; downgrades `"breed"` to `"maintain"` burning only `maint_due` if covered; otherwise burns `0`, marks dormant, and clamps `next_pop` to `.max(1.0)` so 1-pop colonies never extinguish. | **CLOSED** |
| `P1-W2` | `v2/crates/sim-world/src/provinces/great_projects_elig.rs`, `provinces/great_projects.rs` | `init_static_geo_from_gd(gd)` runs inside `init_great_project_config_from_gd(gd)` (invoked via `ensure_gd_caches` -> `init_province_configs_from_gd` and `init_starting_projects`); checks `extras["land"]` before `"land_biomes"`/`"biome_shares"` and falls back to static `world_provinces`/`world_continent` caches (`0` key mismatches verified against `y200_prestate.json`). | **CLOSED** |
| `P1-W3` | `v2/crates/sim-world/src/demographics/s2_bt_helpers.rs` | Applies `gd.dynamic_ages.config["npc_gate_base_mult"][gi]` (loaded in `sim-data/src/ingest_social.rs:407-422` from `assets/data/dynamic_ages.json:83`) to `lo`; scales `[lo, hi]` by `macro_mult` first without stacked `4.0`/`2.0` `floor_boost`; adds capability/lineage/meditation bonuses and clamps to `[lo, hi]` before `bt_mult`. | **CLOSED** |
| `P1-W4` | `v2/crates/sim-world/src/sects/wars_resolve.rs:37,52-57,271` (+ callers `politics_war_ai.rs:390,653,658`) | Restricts `is_seat` strictly to `goal == "region" && target_id.is_some_and(|tid| !tid.is_empty() && tid == seat_region)`, removing spurious `DEF_SEAT (1.20x)` on non-region wars (`"rebellion"`, `"compact_enforce"`, `"border_clash"`). | **CLOSED** |
| `P1-W5` | `v2/crates/sim-world/src/economy/world_economy_calibrate.rs:394` | Unconditionally inserts `"s": json!(stock)` alongside `pool`/`stock_sh`/`cover`/`supply_last`, eliminating stale post-calibration `s`. | **CLOSED** |
| `P1-W6` | `v2/crates/sim-world/src/economy/world_economy_craft_inputs.rs` | Uses exact `pre_scaled` `req_at_floc` (`av` primary, `short_rem.min(sub_av)` substitute) so `0 < cov_sub < 1.0` no longer collapses `fill_now` by 1,059x or starves peer workshops, while preserving exact mass conservation `drawn_exact + drawn_sub * macro_sub_eff == out / (ps_at * mu)` and non-overspend for both `sc == 1` and `sc < 1`. | **CLOSED** |

### Lane 3 — `sim-story` Events, Scripted & Quest-Event L10n (`8 / 8` P1 Verified Closed)

| ID | File(s) & Lines | Root-Cause Closure & Call-Site Proof | Verdict |
| --- | --- | --- | --- |
| `P1-ST01` | `v2/crates/sim-story/src/scripted/extra_mutations.rs`, `events/effects_apply.rs` | Both compute `has_lord` and write `sim_world::sects::loyalty_state(next, has_lord)` (`"independent"`/`"loyal"`/`"restless"`/`"defiant"`), replacing invalid `"wavering"`/`"disloyal"`. | **CLOSED** |
| `P1-ST03` | `v2/crates/sim-story/src/events/effects_items.rs`, `events/effects_artifact.rs` | Talismans default `tier` to 0-indexed `realm.clamp(0, 4)` (or `fixed_tier` for `tier_mode == "fixed"`). Random pool excludes `pha_canh` / `category == "breakthrough"` and enforces `min_tier <= max_tier` & `eff_rar <= rar_cap`. Verified against all `12` entries in `crafting_talismans.json` and `148` talisman effects in `events_*.json`. | **CLOSED** |
| `P1-ST04` | `v2/crates/sim-story/src/events/resolver.rs` | Gates `out.mercy_offer` on `combat_mercy || (event.mercy_choice && is_combat_check)` so non-combat choices never trigger mercy prompts. | **CLOSED** |
| `P1-ST05` | `v2/crates/sim-story/src/events/l10n_overlay.rs`, `quests/l10n_overlay.rs`, `quests/stage_events.rs`, `events/engine.rs:656-668` | Authored quest event templates preserve `source_domain` and `template_id` and localize choices/hints/outcomes via `authored_rec`; synthetic `qev_*` stages stamp `quest_template_id` & `stage_idx` inside `subs` and write `zh_CN` chronicles. | **CLOSED** |
| `P1-ST06` | `v2/crates/sim-story/src/events/l10n_chronicle.rs` | `pick_record_keys` excludes `"text"`; `resolve_data_l10n_record` follows `primary [field, "log"] -> en [field, "log"] -> primary ["title"] -> en ["title"]`, preventing modal prompt leaks into chronicles. | **CLOSED** |
| `P1-ST08` | `v2/crates/sim-story/src/events/engine.rs:699-713`, `events/pulse_hooks.rs:514-547` (+ caller `sim-session/src/views/story_news.rs:58-91,175-186`) | `engine.rs:699` emits `event_type = "npc_event"` and `kind = "npc"` for `event.source == "npc"`; `story_news.rs:175-186` classifies `cat = "npc"`, excluding off-screen NPC events from `"personal"` (`story_news.rs:58-68`) while showing them in `"cast"` (`story_news.rs:91`). `pulse_hooks.rs:514-547` stamps `stage_fired` before `resolve_event_with_gd` and restores on `!out.ok`. | **CLOSED** |
| `P1-ST09` | `v2/crates/sim-story/src/events/claims.rs` | `json_season_i64` coerces float-int `until_season` in both `cleanup_stale_actor_claims` and `is_persisted_claim_active`. | **CLOSED** |
| `P1-ST10` | `v2/crates/sim-story/src/events/pulse.rs`, `events/pulse_hooks.rs` | `next_hook_rng_key` salts repeated same-season hook raises with a monotonic per-season counter while preserving the attempt-0 RNG key. | **CLOSED** |

### Lane 4 — `sim-story` Quests (`6 / 6` P1 Verified Closed)

| ID | File(s) & Lines | Root-Cause Closure & Call-Site Proof | Verdict |
| --- | --- | --- | --- |
| `P1-ST12` | `v2/crates/sim-story/src/quests/rewards_items.rs` (+ caller `sim-session/src/actions/turn_cult_manuals.rs:101-109`) | Removed `extras["quest_id"]` from `mint_stage_artifact_item` and `mint_above_cap_artifact_item`. Confirmed `turn_cult_manuals.rs:101-109` only treats `quest_token`/`is_quest_item`/`quest_id` as undiscardable quest tokens, so reward artifacts are discardable. | **CLOSED** |
| `P1-ST13` | `v2/crates/sim-story/src/quests/rewards_items.rs` | `mint_cong_phap_reward_item` uses 0-indexed `target_tier = req.realm.clamp(0, 3) as u32` and `tier: Some(i64::from(tpl.tier))` (preserving Tier-0 manuals). | **CLOSED** |
| `P1-ST14` | `v2/crates/sim-story/src/quests/generator_slots.rs` (+ fallback `generator_helpers.rs:407-460`) | Enforces `AdversaryGuard` (`attitude <= 30`, `!has_close_bond` with player or issuer) across `find_nearest_living_calling`, `find_sect_mate`, `find_by_archetype`, and fallback `unspent_targets_for`. | **CLOSED** |
| `P1-ST15` | `v2/crates/sim-story/src/quests/rewards.rs` | Applies `tier_cap = floor(eff_share * cap_mult * budget.e_r)`, allowing `major` (`2x`) and `legendary` (`3x`) scaling while preserving `cash_share_override` (`0.40` Evergreen bounties). Parity verified against v1 `quest_generator.gd:1438-1455`. | **CLOSED** |
| `P1-ST16` | `v2/crates/sim-story/src/quests/service_deadlines.rs` | Guards `apply_quest_outcomes(..., "abandoned", ...)` on `cur_stage > 0` while retaining relationship penalty and 16-season failure cooldown per v1 `quest_service.gd:481,495`. | **CLOSED** |
| `P1-ST17` | `v2/crates/sim-story/src/quests/service_offers.rs:617` | Restricts early `return paid;` strictly to `if is_orphaned || rem <= 0.0`, allowing active non-orphaned `"person"`/`"sect"` quests to fall back to local `Pool`/`Stash`. | **CLOSED** |

### Lane 5 — `sim-story` Agency (`7 / 7` P1 Verified Closed)

| ID | File(s) & Lines | Root-Cause Closure & Call-Site Proof | Verdict |
| --- | --- | --- | --- |
| `P1-ST18` | `v2/crates/sim-story/src/agency/dynamic_ages_telemetry.rs:417,606-635` | Cross-checked against `sim-session/src/ticker/mod.rs` and `sim-world/src/auctions/{clearing.rs:455,bidding_lots.rs:372}`: mortal worlds settle at `cur_abs_season - 1` (`S0_auctions` / player turn), matched by `settled_s == Some(cur_abs_season - 1)`; observer/God-mode settlements emit `"auction_settled"` deduplicated via `seen_auction_ids` and match `Some(cur_abs_season)`. Zero double-counting. | **CLOSED** |
| `P1-ST19` | `v2/crates/sim-story/src/agency/dynamic_ages_score.rs` | `active_sites` checks `pl.hidden != Some(true)` and non-empty `pl.site` object; `completed_gp` checks `paying_sect(db, gp) == Some(sect_id)`. | **CLOSED** |
| `P1-ST20` | `v2/crates/sim-story/src/agency/arcs_store.rs:569-599` | Executes `claim_clears` before `claim_writes` in `apply_arc_updates`. | **CLOSED** |
| `P1-ST21` | `v2/crates/sim-story/src/agency/arcs_seed.rs` | `is_pair_on_cooldown` checks both `format!("{a}|{b}")` and `format!("{b}|{a}")` with float-int coercion. | **CLOSED** |
| `P1-ST22` | `v2/crates/sim-story/src/agency/dynamic_ages_metrics.rs:45,280` | Added `"d"` to `demon_keys` and `war_winner_sect_id` defender keys, matching `wars.rs:116`. | **CLOSED** |
| `P1-ST23` | `v2/crates/sim-story/src/agency/dao_lineages.rs` | Verifies `sumon_id` exists in `sref(db)` before reuse; `pick_protege_for_lineage` walks up to 64 `master_id` ancestors, enforces `c.realm_index <= m_realm` across all tiers, and excludes spouses/sworn siblings/kin/feuds/pinned close bonds. | **CLOSED** |
| `P1-ST24` | `v2/crates/sim-story/src/agency/dynamic_ages_telemetry.rs` | Skips `"npc_agency_death"` where `data.cause == "war"` (emitted by `wars_resolve.rs:584-614`) when incrementing `agency_event_kills` while preserving `dead_lineage_pids` and `ht_falls`. | **CLOSED** |

### Lane 6 — `sim-story` Interaction (`6 / 6` P1 Verified Closed)

| ID | File(s) & Lines | Root-Cause Closure & Call-Site Proof | Verdict |
| --- | --- | --- | --- |
| `P1-ST25` | `v2/crates/sim-story/src/interaction/verbs.rs` | Removed unauthored `standing_pen` completely; gated `f7_raw_tm` on `!is_nothing_new`. | **CLOSED** |
| `P1-ST26` | `v2/crates/sim-story/src/interaction/verb_loans.rs` | Shared `parse_repay_target` (with `strip_loan_prefix`) and `find_open_loan` used by both `check_loan_repay_precond` and `apply_loan_repay`. | **CLOSED** |
| `P1-ST27` (core) | `v2/crates/sim-story/src/interaction/verb_effects_ext.rs`, `verb_prevalidate.rs` | Removed `hidden: true` fallback in `reveal_unknown_place_for_actor`; `apply_favour_boon("guide")` cleanly awards `+10% cultivation_speed_pct` fallback buff when all non-hidden places are known. | **CLOSED** |
| `P1-ST28` | `v2/crates/sim-story/src/interaction/verb_favour.rs:163` | Passes `verb: "help"` to `select_dialogue_line_bilingual_with_history`, matching `npc_dialogue_lines.json`. | **CLOSED** |
| `P1-ST29` | `v2/crates/sim-story/src/interaction/verb_lore.rs`, `dialogue_voice.rs`, `verbs.rs` | Full `text_zh` support across lore/news/history/about/drink paths; `scope_table_with_rumour` + `render_dialogue_with_lore` verified against `sim-data/src/defs_social.rs:238-257` and `sim-rules/src/text/{bilingual.rs:413-417,bilingual_address.rs:435}` with `contains_snippet` deduplication. | **CLOSED** |
| `P1-ST30` | `v2/crates/sim-story/src/interaction/verb_effects_ext.rs:549-550`, `verb_effects.rs:247-252` | Both `apply_trade_curio_debt` and `give_gift` invoke `release_outbound_refs` and `refund_departed_item_tree` before `set_item_owner`. | **CLOSED** |

---

## 3. Reproducible P0 & P1 Findings

None (`P0=0`, `P1=0`).
