# RC_04: Consolidated Root-Cause Plan — sim-story
RAW_INPUT: P0=13 P1=54 P2=37 P3=18
ROOT_CAUSES: P0=13 P1=36 P2=19 P3=8 FALSE_POSITIVES=0 DUPLICATES_MERGED=46

**Lane:** RC_04 (`v2/crates/sim-story` — Events, Scripted, Cast-Life, Quests, Interaction Verbs, Agency, Dynamic Ages, Evergreen, Succession)
**Sources Interrogated (122 raw findings, 100% mapped):**
- `R4_N09.md` (`P0=2, P1=20, P2=11, P3=3` = 36)
- `R4_H09.md` (`P0=0, P1=7, P2=9, P3=6` = 22)
- `R4_N10.md` (`P0=7, P1=16, P2=8, P3=3` = 34)
- `R4_H10.md` (`P0=3, P1=8, P2=6, P3=4` = 21)
- `R4_C03.md` (`sim-story` items only: `P0=1 [P0-2], P1=3 [P1-8, P1-11, P1-17], P2=3 [P2-12, P2-17, P2-20], P3=2 [P3-1, P3-4]` = 9)

**Severity Reclassifications During Interrogation:**
- **Upgraded P1 -> P0:** `N10:P1-11` -> `RC04-P0-13` (oracle `world_builder.gd:1708` & `session_persistence.gd:1367` prove every normal NPC in v1 saves carries `"romance_open": false`; v2's `unwrap_or(true)` across 4 sites blocks 100% of romance, `dao_lu`, courtships, and marriages on imported v1 saves).
- **Downgraded P1 -> P2:** `N10:P1-4` -> `RC04-P2-14` (live `assets/data/quest_templates.json` has only 2 `reach` stages, both supplying `target_level`, making the dynamic `actor.realm_index + 1` bug latent in current data).
- **Extra Root-Cause Defect Exposed During Interrogation:** In `RC04-P2-04` (`events/conditions_custom.rs:614-634` `missing_breakthrough_herb` + `events/effects_items.rs:94-99` `resolve_plan_herb`), live `items_recipes.json` stores breakthrough main herbs under `extra["herb"]` with `usual == ""`, so `missing_breakthrough_herb` never checks or returns the main herb!
- **Clippy & LOC Guardrails (`<= 780` LOC, LF-only, zero `unwrap`/`expect`/`panic!`/`HashMap`/`HashSet`/`sort_unstable`/`swap_remove`/`IndexMap::remove`/non-`gmath` transcendentals/`#[allow(clippy::...)]`):**
  Files currently near or over the 780-LOC ceiling that MUST extract helpers when edited:
  - `v2/crates/sim-story/tests/story_engine.rs` (**860 LOC** — OVER CAP, split in `RC04-P3-01`)
  - `v2/crates/sim-story/src/events/convert.rs` (776 LOC -> extract `convert_effects.rs` before adding lines)
  - `v2/crates/sim-story/src/scripted/extra_mutations.rs` (775 LOC -> extract `scripted/diplomacy.rs` / `scripted/world_ops.rs`)
  - `v2/crates/sim-story/src/agency/dynamic_ages.rs` (770 LOC -> extract GP promote/demote into `dynamic_ages_gp.rs`)
  - `v2/crates/sim-story/src/cast_life/arrivals.rs` (751 LOC -> extract `convert_cast_life` into `cast_life/convert.rs`)
  - `v2/crates/sim-story/src/events/conditions_custom.rs` (747 LOC -> keep edits concise or extract item/herb checks)
  - `v2/crates/sim-story/src/agency/arcs.rs` (741 LOC -> extract `arcs_duel.rs` / stage-4 family resolution)
  - `v2/crates/sim-story/src/cast_life/courtship.rs` (735 LOC -> keep edits concise or extract `courtship_ops.rs`)
  - `v2/crates/sim-story/src/events/effects_apply.rs` (732 LOC -> extract `effects_world.rs` for `ascend`/`unseal`/`dao_glimpse`)
  - `v2/crates/sim-story/src/agency/mod.rs` (726 LOC) & `v2/crates/sim-story/src/events/resolver.rs` (701 LOC)

---

## P0 Root Causes

### RC04-P0-01: Hard Rust compile error (`E0308`) in `agency/mod.rs` (`other_endpoint` returns `Option<PersonId>`)
- **Sources:** `N10:P0-1` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/agency/mod.rs:669,684` (callee `v2/crates/sim-world/src/ties/ties_ops.rs:39`)
- **Verified Root Cause:** `sim_world::ties::ties_ops::other_endpoint(tie, pl_pid)` returns `Option<PersonId>`, not `PersonId`. Line 669 binds `let other = ...;` and line 684 passes `Option<PersonId>` into `out: sim_core::OrdMap<PersonId, ()>`, breaking `sim-story` compilation.
- **Root-Cause Fix Spec:** Replace `agency/mod.rs:669` with `let Some(other) = sim_world::ties::ties_ops::other_endpoint(tie, pl_pid) else { continue; };`. Net +2 LOC (`728 <= 780`).

### RC04-P0-02: Hard Rust compile error (`cannot find macro json`) in `cast_life/scenarios.rs`
- **Sources:** `N09:P0-1` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/cast_life/scenarios.rs:13,165,179`
- **Verified Root Cause:** Line 13 imports `use serde_json::Value;` without `json`, while lines 165 and 179 invoke unqualified `json!(...)`, causing hard `rustc` compile failure.
- **Root-Cause Fix Spec:** Change `cast_life/scenarios.rs:13` to `use serde_json::{Value, json};`. Net 0 LOC (`617 <= 780`).

### RC04-P0-03: Hard Rust compile error (`E0609`: nonexistent `PersonRecord.former_sect_id`) at 4 sites
- **Sources:** `N09:P0-2` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/events/gates.rs:370`, `v2/crates/sim-story/src/cast_life/courtship.rs:123,134,473` (struct: `v2/crates/sim-data/src/records_entities.rs:374`)
- **Verified Root Cause:** `PersonRecord` defines `pub last_sect_id: Option<String>` and `pub last_sect_rank: Option<String>` (never `former_sect_id`). Note also `sim-world/src/sects/politics.rs:328` writes `"former_sect_id"` into `p.extras` on loyalist drift.
- **Root-Cause Fix Spec:**
  1. Add a shared helper `former_sect_of(p: &PersonRecord) -> Option<&str>` returning `p.last_sect_id.as_deref().filter(|s| !s.is_empty()).or_else(|| p.extras.get("former_sect_id").and_then(Value::as_str).filter(|s| !s.is_empty()))`.
  2. Use it at `events/gates.rs:370` and `cast_life/courtship.rs:123,134`.
  3. At `cast_life/courtship.rs:473`, write `p.last_sect_id = Some(prev_sid);` (and preserve `p.last_sect_rank = prev_rank;`) inside `RC04-P0-04`'s index-safe sect detach.

### RC04-P0-04: Direct `p.sect_id.take()` in `cast_life/courtship.rs` corrupts `WorldDb::by_sect` index
- **Sources:** `C03:P0-2` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/cast_life/courtship.rs:471-485`
- **v1 / Invariant Proof:** `WorldDb::audit()` (`v2/crates/sim-state/src/world_db/indices.rs:49-53`) strictly checks `by_sect` parity against `PersonRecord.sect_id`; v1 `world_db.gd` routes sect changes through indexed helpers. Mutating `p.sect_id.take()` directly leaves a dangling `PersonId` in `WorldDb::by_sect`, failing `WorldDb::audit()` and skewing sect queries/stipends until reload.
- **Root-Cause Fix Spec:** In `apply_courtship_leave_sect` (`courtship.rs:466-486`), snapshot `prev_sid = p.sect_id.clone()` and `prev_rank = p.sect_rank.clone()`, call `let _ = db.set_person_sect(pid, None);` FIRST, then update `p.last_sect_id`, `p.last_sect_rank`, `p.sect_rank = None`, clear `s.leader_id` if matching `pid_s` (see `RC04-P2-08`), remove from `s.members`, and call `db.mark_hook_dirty(pid)`.

### RC04-P0-05: `DialogueOverlays` dead across workspace + `dialogue_voice.rs:191` `target_cast_key` self-bug breaks 100% of `bond_lines` & `_married:<spouse>` lines
- **Sources:** `N10:P0-2`, `H09:P1-01` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/data_cache.rs:63-95,166`; `v2/crates/sim-story/src/interaction/dialogue_voice.rs:99-103,191,298-304`; `v2/crates/sim-rules/src/text/bilingual.rs:367-368,413-416`
- **v1 Parity Proof:** `dialogue_voice.gd:431-433` uses `spouse_ctx.get("spouse_cast_key")` for `"{result}_married:{sp_ck}"` (confirmed 20 `_married` keys in `assets/data/npc_dialogue_lines.json`, e.g. `accept_married:lieu_tay_sa`), and `dialogue_voice.gd:688` uses `locale_opts.get("target_cast_key", "")` as an optional filter (empty on `greet`, specific cast key only on `about`). In v2:
  1. Workspace-wide scan confirms **0 callers** of `install_dialogue_overlays` / `load_and_install_dialogue_overlays`, so `en`/`zh_CN` overlays (`1.1 MB` + `256 KB` on disk) are never loaded; plus `dialogue_voice.rs:100-103,297-302` fall back to `DialogueOverlays::default()` instead of `data_cache::get_dialogue_overlays()` when `cached` is `None`.
  2. `bilingual.rs` overloads `extras.target_cast_key` for BOTH `_married:{key}` (`:368`) and `bond_lines` filtering (`:416`), AND `dialogue_voice.rs:191` passes `input.speaker.cast_key` into `target_cast_key`, creating the tautology `target == req.cast_key || target != req.cast_key` that rejects **100%** of `bond_lines` and never matches spouse pair lines.
- **Root-Cause Fix Spec:**
  1. (**Cross-crate `sim-rules`:**) Add `pub spouse_cast_key: &'a str` to `DialogueExtras` in `v2/crates/sim-rules/src/text/bilingual.rs`; use `extras.spouse_cast_key` at `:367-368` (`"{}_married:{}"`) and keep `extras.target_cast_key` exclusively as the optional gossip target filter at `:416` (`""` when matching all `listener_ties`).
  2. (`sim-story/src/interaction/dialogue_voice.rs`:) Compute `spouse_cast_key` from `speaker.spouse_id` -> `db.people.get(sp_pid).cast_key`; set `target_cast_key` to the optional `"about"` target's cast key (or `""` otherwise, NEVER `speaker.cast_key`); when `get_cached_story_data()` is `None`, read `data_cache::get_dialogue_overlays()`.
  3. (**Cross-crate `sim-session` / hosts:**) Call `sim_story::data_cache::load_and_install_dialogue_overlays(asset_source)` during `GameData`/host initialization.

### RC04-P0-06: Interaction season buffs written to unread `extras["active_buffs"]` and never expired
- **Sources:** `N10:P0-3` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/interaction/verb_loans.rs:12-33`, `verb_effects.rs:223,450`, `interaction/service.rs:80-95`
- **v1 / Cross-Crate Proof:** `StatSheet` (`v2/crates/sim-rules/src/character/stat_sheet_phases.rs:382-397`), `turn_cult_treasures.rs:441` (`{"source", "stat", "value", "expires_season"}`), and sparse saves (`save_sparse_people.rs:179`) read typed `person.interaction_buffs`. Workspace scan shows **0 readers** of `extras["active_buffs"]`, rendering `teach`, `propose_dual_cultivation`, `play_go`, and `counsel_deviation` buffs completely non-functional. Furthermore, `tick_s8_interaction` never prunes expired entries from `person.interaction_buffs`.
- **Root-Cause Fix Spec:**
  1. Rewrite `record_active_buff` (`verb_loans.rs:12-33`) to append `json!({ "source": source_label, "stat": stat, "value": value, "expires_season": expires })` onto `p.interaction_buffs.get_or_insert_with(|| Value::Array(Vec::new()))` (matching `stat_sheet_phases.rs:382` and `turn_cult_treasures.rs:441`), refreshing/replacing duplicate `(source, stat)` entries or capping duplicates per v1.
  2. In `tick_s8_interaction` (`interaction/service.rs:80-95`), retain only entries in `person.interaction_buffs` where `expires_season < 0 || expires_season > ctx.abs_season` (and migrate/drain any legacy `extras["active_buffs"]`).

### RC04-P0-07: All 19 trait-locked interaction verbs have zero `trait_hook` / `source_trait` / `side` enforcement
- **Sources:** `N10:P0-4` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/interaction/verbs.rs:147-170`, `interaction/reqs.rs:17-390`
- **v1 / Data Proof:** `assets/data/npc_interactions.json` defines **19** trait-gated verbs (`invoke_clan`, `command_mortals`, `haggle`, `charm`, `tempt`, `exhort`, `propose_dual_cultivation`, `challenge`, `take_disciple`, `counsel`, `counsel_deviation`, `ask_history`, `share_tea`, `exchange_poems`, `play_for`, `play_go`, `trade_curio`, `wager`, `drink_with`). v1 `interaction_rules.gd:514` (`check_trait_side`) requires a held trait opening `verb:<trait_hook>` (or matching `source_trait`) on `actor` (`side == "self"`), `npc` (`side == "other"`), or either (`side == "either"`). v2 never reads `vdef.trait_hook`, `vdef.source_trait`, or `vdef.side`.
- **Root-Cause Fix Spec:** Port `check_trait_side(facts, actor, npc, vdef) -> bool` into `interaction/reqs.rs` (checking `held_trait_ids(p)` against `facts.rules.traits` `opens` entries `verb:<trait_hook>` and `vdef.source_trait` according to `vdef.side`), and invoke it in `exec_verb_from_data` (`verbs.rs:147`) right before `check_requirements`, returning `refuse("missing_trait")` when unmet.

### RC04-P0-08: Quest `on_defeat_npc` is unwired outside `sim-story/src/quests/` (135/225 templates unreachable)
- **Sources:** `H10:P0-1` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/quests/stages.rs:477` (re-exported `quests/service.rs:18`, `quests/mod.rs:19`); callers in `v2/crates/sim-session/`
- **Data Proof:** Workspace scan confirms **0 callers** of `on_defeat_npc` outside `sim-story/src/quests/`. Live `assets/data/quest_templates.json` has **135/225** templates (and **10/54** board-allowed templates) with a `defeat` stage. Players cannot complete defeat quests via combat victory; they only pass accidentally if the target dies independently (see `RC04-P1-24`).
- **Root-Cause Fix Spec:** (**Cross-crate `sim-session` + `sim-story`:**) Wire `sim_story::quests::on_defeat_npc(db, player_pid, defeated_npc_pid)` into every player combat/duel victory path in `sim-session` (real fight resolution, provoke/bounty duel victory, and event combat check victory when `event.npc_id` is defeated). Keep `on_defeat_npc` in `stages.rs` setting the stage progress flag and advancing active matching `defeat` stages.

### RC04-P0-09: Death Karma returns `0` for all v2 runs (`playthrough_mode == "mortal"` vs `"continue"`), `heir_baselines["start_realm"]` unwired, & caller hardcodes `known_per_karma: 10`
- **Sources:** `N10:P0-5`, `H10:P0-2`, `C03:P1-11` (2 duplicates merged)
- **Location:** `v2/crates/sim-story/src/succession.rs:20,58-76,314`; callers `v2/crates/sim-session/src/worldgen.rs:247`, `actions/story_life.rs:251,268-277`, `ticker/helpers.rs:580-608`
- **v1 / Data Proof:**
  1. `succession.rs:60` returns `0` whenever `req.playthrough_mode != "continue"`. Yet `worldgen.rs:247` sets `playthrough_mode = "mortal"`, `story_life.rs:251` resets `playthrough_mode = "mortal"`, and **0 sites in `v2/crates/` ever set `"continue"`**, so every Gen 1 and Gen 2+ mortal death/ascension earns **0 Karma**.
  2. `helpers.rs:586-590` reads `session.heir_baselines.get("start_realm")` (`unwrap_or(0)`), which `story_life.rs:268-277` never writes (`succession.rs:314` writes `heir.extras["start_realm_this_life"]`, and `session.start_realm_this_life` is never set), enabling Gen 2+ realm-4 heirs to farm full Karma on instant death.
  3. `helpers.rs:599` hardcodes `known_per_karma: 10` and `fresh_bonus: 0`, overriding `DEFAULT_KNOWN_PER_KARMA = 6` (`assets/data/meta_codex.json:5`).
- **Root-Cause Fix Spec:**
  1. In `succession.rs:60`, accept `matches!(req.playthrough_mode, "continue" | "mortal")` while rejecting `"one_life"`, `"sandbox"`, `"observer"` (or migrate `worldgen.rs:247` + `story_life.rs:251` to canonical `"continue"` while preserving `"sandbox"` latch per `C03:P0-4`).
  2. (**Cross-crate `sim-session`:**) In `story_life.rs:251,268-277`, guard `if ctx.session.playthrough_mode != "sandbox"`, set `ctx.session.start_realm_this_life = heir_realm`, and insert `("start_realm", json!(heir_realm))` into `heir_baselines`. In `helpers.rs:586-604`, read `session.start_realm_this_life` (falling back to `heir_baselines["start_realm"]`) and pass `gd.meta_codex.known_per_karma` (default `DEFAULT_KNOWN_PER_KARMA = 6`) + computed `fresh_bonus`.

### RC04-P0-10: `is_eligible_heir` ignores `cand.past_su_do` — all disciples become ineligible once `S8b_ties` cleans up player death
- **Sources:** `N10:P0-6` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/succession.rs:94-116` (tie cleanup: `v2/crates/sim-world/src/ties/ties_pin.rs:264-275,345-354`)
- **v1 Parity Proof:** `karmic_rules.gd:398-445` accepts `pre_death_disciples` captured before `TieTick` ends the dead player's ties. In v2, `ties_pin::end_record` removes the tie record AND calls `clear_master_field` (`ties_pin.rs:345-354`), setting `cand.master_id = None` and pushing `{"master_id": dead_s, "reason": "partner_died"}` to `cand.past_su_do`. `is_eligible_heir` checks ONLY live `master_id` and live `pin["su_do"]`, rejecting 100% of disciples post-death.
- **Root-Cause Fix Spec:** In `succession.rs:94-116`, check `cand.past_su_do` for any entry where `e.get("master_id").and_then(Value::as_str) == Some(dead_str.as_str())` and `!matches!(e.get("reason").and_then(Value::as_str).unwrap_or(""), "betrayed" | "expelled" | "parted" | "severed")`. Also add `is_eligible_heir_with_disciples(..., pre_death_disciples: &[PersonId])` for callers capturing disciples pre-cleanup.

### RC04-P0-11: `is_breakthrough_item` leaks all 4 breakthrough main herbs during heir inheritance + dead-player excess items/equipped & abode place owner desync
- **Sources:** `H10:P0-3`, `N10:P1-16` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/succession.rs:241-251,356-411,431-458`
- **v1 / Data Proof:** `session_succession.gd:1512-1513,1535,1679-1684,1850-1910` and `market.gd:173-189` (`breakthrough_main_herbs`) exclude the main herb (`max(qty * min_age)`) of every `effect.type == "breakthrough"` recipe (`items_recipes.json`: `hoang_tinh_sam`, `kim_tuy_qua`, `anh_tam_lien`, `hoa_than_qua`), dispose non-inherited predecessor items (`items_on_death`) + clear `old.equipped` / `old.equip_slots`, and update `places[home_id].qi["abode"]` (`owner = new_pid`, `grade = inherited`). In v2, `succession.rs:357` returns `false` for `kind == "herb"`, `settle_heir_estate` leaves excess dead-player items & `old.equipped` intact, and `inherit_abode` never updates `db.places[home_id].qi["abode"]`.
- **Root-Cause Fix Spec:**
  1. In `is_breakthrough_item` (`succession.rs:356`), handle `kind == "herb"` by checking `tpl` against dynamically computed `breakthrough_main_herbs(&cached.facts.rules)` (main herb of every `effect.type == "breakthrough"` recipe via `ing.extra.get("herb")`, with fallback constant `["hoang_tinh_sam", "kim_tuy_qua", "anh_tam_lien", "hoa_than_qua"]`).
  2. In `settle_heir_estate`, clear `old.equipped = None; old.equip_slots = None;` and remove/mark lost all non-inherited predecessor items (mirroring `items_on_death` without leaking orphan owned rows on the dead player).
  3. In `inherit_abode`, resolve `prev_home` via `parse_place_id_any` and update `pl.qi["abode"]["owner"] = new_pid.to_string()` and `pl.qi["abode"]["grade"] = inherited` (and clear predecessor's `home_id`/abode owner ref).

### RC04-P0-12: Evergreen v1 save load ignores `last_year` schema (hallucinating `next_year`), causing 4-cycle simultaneous burst on reload & wiping v1 keys
- **Sources:** `N10:P0-7` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/evergreen/state.rs:47-96`, `evergreen/mod.rs:161-190`
- **v1 Parity Proof:** Direct check of `evergreen_world_cycles.gd:477,507,771,1016` confirms v1 persists `cycles[cid].last_year`, `last_idx`, `count`, `fired`, `open_tournament`, `pending_auction`, `previous_winner`, `previous_site_id` — **there is NO `next_year` field in v1**. Because `hydrate_v1_cycles` (`state.rs:65-86`) looks only for `next_year`, `st.next_years` stays empty on every loaded v1 save; on the first Spring tick (`evergreen/mod.rs:161-174`), all 4 cycles initialize `next_y = start_year + init_offset` (`<= Y1306`), which is `< ctx.year` on late saves -> **all 4 continental cycles fire simultaneously on reload**. Then `save_state` (`state.rs:89-96`) replaces the entire `w_evergreen_cycles` map with `{"id", "state"}`, erasing v1 `cycles`, `forced_overrides`, `open_tournament`, and `pending_auction`.
- **Root-Cause Fix Spec:**
  1. In `hydrate_v1_cycles`, when `entry.get("next_year")` is absent and `entry.get("last_year")` (`ly > 0`) is present, compute `next_year = ly + mid_gap` (or deterministic `ly + lrng.randi_range(sched.min_gap, sched.max_gap)` seeded on `(seed, cid, ly)` from `CYCLE_SCHEDULES`), and hydrate `last_champion_id` from `previous_winner`.
  2. In `save_state`, preserve existing unknown top-level keys (or explicitly migrate `forced_overrides`, `open_tournament`, `pending_auction`) instead of overwriting `w_evergreen_cycles` from a blank `OrdMap`.

### RC04-P0-13: Inverted `romance_open` default (`unwrap_or(true)` vs v1 `false` opt-in override) blocks 100% of romance, `dao_lu`, courtships, and marriages on imported v1 saves (+ `dual_cultivation_eligible` checks actor's sect instead of target's)
- **Sources:** `N10:P1-11` (upgraded P1 -> P0; 0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/interaction/reqs.rs:194-195,215-225`; `v2/crates/sim-story/src/events/materialize.rs:28`; `v2/crates/sim-story/src/cast_life/marriages.rs:146,304`
- **v1 Parity Proof:** Verified directly in `world_builder.gd:1707-1708`, `session_persistence.gd:1365-1367`, and `interaction_rules.gd:31-32,752,820,845,876,900,910`:
  - `world_builder.gd:1708` sets `rec["romance_open"] = false` on **every** normal NPC (`world_history.json` only sets `romance_open: true` on 26 special high-rank/celibate NPCs!).
  - `romance_open == true` is an **opt-in override** that *lifts* `CLOSED_HIGH_RANKS` (`thai_thuong`, `retired_head`, `tong_chu`), `celibate_strict`/`celibate_elders`, and high-realm age parity — `romance_open == false` NEVER blocks ordinary single NPCs!
  - In v2, all 4 sites (`reqs.rs:194-195`, `materialize.rs:28`, `marriages.rs:146,304`) reject whenever `romance_open == Some(false)`, breaking 100% of NPC marriages, courtships, royal marriages, event `dao_lu`, and romance verbs on every imported v1 save!
  - Additionally, `reqs.rs:215-225` checks `actor`'s sect for `marriage_policy == "dual_cultivation"` instead of `npc`'s sect (`interaction_rules.gd:849`: `target_policy == "dual_cultivation"`).
- **Root-Cause Fix Spec:**
  1. Remove `!p.romance_open.unwrap_or(true)` as a blanket block in `materialize.rs:28`, `marriages.rs:146,304`, and `reqs.rs:194-195`.
  2. Implement v1's exact semantics in a shared helper: `romance_open == Some(true)` overrides `is_celibate_blocked(db, target)` and `CLOSED_HIGH_RANKS` (`thai_thuong`, `retired_head`, `tong_chu`) on `target`; without `romance_open == Some(true)`, `CLOSED_HIGH_RANKS` and celibate policies block romance/courtship (and check `is_elderly_visage` / realm parity per `interaction_rules.gd:789-915`).
  3. In `reqs.rs:215-225`, check `npc.parsed_sect_id()` (not `actor`) for `marriage_policy == "dual_cultivation"`.

---

## P1 Root Causes

### RC04-P1-01: Global root-less `QueuedEvent` hijacks NPC follow-ups/stories into player UI; `"story"` drain & `start_story` stage-0 omit `dao_lu`/living-scope/template guards
- **Sources:** `N09:P1-1`, `H09:P1-07` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/events/validator.rs:16-36`, `events/housekeeping.rs:73-84,184-196,248-261`, `events/engine.rs:155-245`, `events/pulse.rs:474-540,627-633`
- **v1 Parity Proof:** `tick_s8_event_engine` (`pulse.rs:627-633`) calls `on_season_start` for every NPC and player root, pushing all due items into one `QueuedEvent` list with no `root_id`. `drain_queue(db, player_id, ...)` pops `items.remove(0)` without checking `root_id`, delivering NPC follow-ups/stories to the player and burning player seasonal quota. Additionally, the `"story"` branch of `drain_queue` (`engine.rs:194-243`) omits living-scope and `template_offers_dao_lu` checks, and `raise_hook_with_engine` (`pulse.rs:474-540`) commits `start_story` before verifying stage-0 template/conditions/wait_seasons/`dao_lu`, leaving orphan active stories on miss.
- **Root-Cause Fix Spec:**
  1. Add `#[serde(default)] pub root_id: String` to `QueuedEvent` (`validator.rs:16`) and populate it in `housekeeping.rs:73,184,248`.
  2. In `drain_queue`, iterate indices matching `entry.root_id.is_empty() || entry.root_id == root_id` (and verify `fu.root_id == root_id` / `srec.root_id == root_id`), removing only processed entries for `root_id` and leaving other roots' items intact; persist queue once after the loop (also fixing `RC04-P3-04`).
  3. In `drain_queue` `"story"`, re-verify `required_living_scopes` and `if template_offers_dao_lu(&tpl) && !can_pair_dao_lu(db, &srec.root_id, &other_id) { continue; }` before materializing.
  4. In `raise_hook_with_engine` (`pulse.rs:474-540`), validate stage 0 (`find_stage`, `get_event`, `wait_seasons == 0`, `stg.conditions`, `template_offers_dao_lu`) before committing or clean up/mark failed if stage 0 cannot materialize.

### RC04-P1-02: `raise_hook_with_engine` double-counts `note_season_event` on hook follow-ups
- **Sources:** `N09:P1-5`, `H09:P1-05` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/events/pulse.rs:384-389` vs `events/engine.rs:191,240,272`
- **Verified Root Cause:** `EventEngine::drain_queue` already calls `note_season_event(db, root_id, abs_season)` on every returned event; `raise_hook_with_engine` calls `note_season_event` a second time at `pulse.rs:388`, instantly exhausting `player_events_per_season_max = 2` on 1 follow-up.
- **Root-Cause Fix Spec:** Delete the duplicate `note_season_event(db, root_id, ctx.abs_season);` call at `events/pulse.rs:388`.

### RC04-P1-03: `housekeeping.rs` + `advance_story` treat `on_scope_death: {"other": "fail"}` as a stage ID instead of failing the story
- **Sources:** `N09:P1-2` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/events/housekeeping.rs:123-139`, `events/engine.rs:536-546`
- **Data Proof:** Live `assets/data/events_stories.json` has **6 stories** (`story_a8o_01`..`story_a8o_06`) with `on_scope_death: {"other": "fail"}` and **zero** stages named `"fail"`. Worse than initially reported: `engine.advance_story` (`engine.rs:536-546`) does not even validate stage existence, so it returns `true` and sets `rec.stage = "fail"`, zombifying the story until timeout and permanently occupying 1 of 3 player story slots.
- **Root-Cause Fix Spec:** In `housekeeping.rs:123-139`, treat `ds == "fail" || ds == "failed" || find_stage(&st_def, ds).is_none()` as immediate failure via `engine.end_story(db, &srec.id, "failed", year, season, abs_season)` (`scope_dead = true; stories_closed += 1;`), only calling `advance_story` when `ds` resolves to a real stage in `st_def.stages`.

### RC04-P1-04: Story `variables` `{init, min, max}` dict rendered raw in `{var:k}` prose and overwritten with bare `Number` on first write (breaking clamps on 290/290 variables)
- **Sources:** `N09:P1-3`, `H09:P1-02` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/events/story_helpers.rs:84-114`, `events/materialize.rs:343-348`, `events/resolver.rs:479-515`, `events/effects_apply.rs:136-163`
- **v1 / Data Proof:** All **290/290** story variables in `events_stories.json` are `{"init", "min", "max"}` dicts (with 2,226 `var_add` and 7 `var_set` ops). `event_resolver.gd:3726-3739` (`_var_bounds`) reads `[min, max]` from the immutable story template (`event_engine.gd:1082-1086` stores `(val, min, max)` in `EventStore` and numeric init values in `srec.variables`). In v2, `seed_story_vars` writes the raw dict into `srec.variables` (rendering `{"init":0,"max":5,"min":0}` in `{var:k}` prose), then the first `AddVar`/`var_set` overwrites `srec.variables[k]` with `Value::Number`, erasing `min`/`max` for every subsequent write; `var_set` never clamps at all.
- **Root-Cause Fix Spec:**
  1. In `seed_story_vars` (`story_helpers.rs:84-114`), persist `lo` and `hi` on `EventFlagRecord` (or keep `{init, min, max}` spec immutable in `srec.variables` / look up bounds from `TemplateLibrary::get_story` & `EventFlagRecord.{lo, hi}`).
  2. In `materialize.rs:343-348`, resolve `{var:k}` from `db.event_store.get_flag(&format!("var:{story_instance_id}|{k}"))` falling back to `v.get("init").and_then(json_i64)` or `json_i64(v)` — never raw JSON dict `.to_string()`.
  3. In `resolver.rs:479-515` (`AddVar`) and `effects_apply.rs:136-163` (`var_set`), read `(spec_min, spec_max)` without overwriting `{init, min, max}` spec objects (or store live numeric values in `srec.variables` while reading bounds from `EventFlagRecord.{lo, hi}` + template), clamping both `AddVar` and `var_set` to `[spec_min, spec_max]`.

### RC04-P1-05: Hook/`story_start` hijacks `scopes["other"]` over authored `cast_key` anchors (311 stories); `resolve_scope` mismatches `conditions::scope_id`
- **Sources:** `N09:P1-4` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/events/pulse.rs:474-478,505`, `events/engine.rs:348-352`, `events/story_helpers.rs:35-37`, `events/resolver.rs:692-700`, `events/effects_apply.rs:724-732`, `events/convert.rs:155-165`
- **Verified Root Cause:**
  1. `pulse.rs:474-478` and `engine.rs:348-352` unconditionally pre-fill `scopes["other"] = npc_id`, causing `resolve_story_scopes` (`story_helpers.rs:35-37`) to skip resolving `scope_specs["other"]` (`mode: "cast_key"`, used by 311 stories), and `pulse.rs:505` overrides `anchor_other` with incidental `npc_id`.
  2. `resolve_scope` in `resolver.rs:692-700` and `effects_apply.rs:724-732` omits `"place"`, `"sect"`, and `"npc"` (writing literal `"place"`/`"sect"`/`"npc"` keys) and writes literal `"story"` when `story_instance_id` is empty, mismatching `conditions::scope_id` (`conditions.rs:225-241`).
  3. `convert.rs:155-165` only inherits `name`/`gender` from `e.npc` when `scopes.other` has `mode == "new"`.
- **Root-Cause Fix Spec:**
  1. In `pulse.rs:474-478` and `engine.rs:348-352`, only pre-fill `scopes["other"] = npc_id` when `st_def.scope_specs.get("other")` is NOT `mode: "cast_key"` (or when `npc_id`'s `cast_key` matches `key`), and in `pulse.rs:505` prefer `anchor_other` over incidental `npc_id`.
  2. Extract a single shared `resolve_event_scope(scope: &str, event: &LiveEvent) -> String` used by both `resolver.rs` and `effects_apply.rs` mapping `"place" => event.place_id`, `"sect" => event.sect_id`, `"npc" => event.npc_id`, `"other" => event.npc_id`, `"story" => event.story_instance_id` (returning `""` if empty so callers skip rather than writing literal `"story"`).
  3. Inherit missing `name`/`gender` from `e.npc` in `convert.rs:155-165` regardless of `mode`.

### RC04-P1-06: `dao_lu` / marriage synchronization & eligibility defects across all 4 marriage paths
- **Sources:** `N09:P1-6`, `H09:P1-03`, `H10:P1-5` (2 duplicates merged)
- **Location:** `v2/crates/sim-story/src/events/stories.rs:539-552`, `events/convert.rs:626-628`, `events/materialize.rs:24-116`, `events/resolver.rs:640-663`, `cast_life/marriages.rs:17-24,138-226,399-413`, `cast_life/courtship.rs:195-204`, `scripted/extra_mutations.rs:584-593`, `interaction/verb_effects.rs:124-135`, `interaction/reqs.rs:199-246` (cross-checked against `sim-world/src/ties/ties_pin.rs:14-27,74-82`)
- **v1 Parity Proof:**
  1. All 4 marriage sites (`resolver.rs:640`, `marriages.rs:399`, `courtship.rs:195`, `extra_mutations.rs:584`, plus `verb_effects.rs:124`) synchronously mutate `spouse_id` + `marital_status = "married"` BEFORE `S8b_ties` runs `pin_dao_lu`. Yet `pin_dao_lu` (`ties_pin.rs:14-27,74-82`) rejects `past_spouses` remarriage and celibacy/vow traits in `p.traits` (`"vowed"|"vowed_widow"|"solitary"|"celibate_strict"|"celibate_elders"`), and `can_pair_dao_lu_db` ignores pending `w_tie_queue` ops — causing `S8b_ties` to silently drop the pin while both NPCs remain stuck married with no `dao_lu` tie.
  2. `choice_offers_dao_lu` (`stories.rs:539-552`) omits `choice.always` (v1 `event_template_source.gd:921`).
  3. `convert.rs:626-628` lowers `tie_strengthen(kind: "dao_lu")` (`events_stories.json:st_h2_tcl_2`) into `OfferDaoLu`, and `can_pair_dao_lu_db` rejects `already_spouses`, blocking `st_h2_tcl_2` and idempotent story oath stages (v1 `interaction_rules.gd:1004-1014` permits `already_spouses` on story stages).
  4. `CELIBATE_ELDER_RANKS` (`marriages.rs:17-24`) omits `"pho_tong_chu"` and `"khach_khanh"` (`interaction_rules.gd:34-42`), `reqs.rs:199-246` omits `is_elderly_visage`/`realm_parity`/`sect_restricted` (`+10` attitude), non-story `OfferDaoLu` (`ev_ov_r12`) omits attainability gates, and `resolver.rs:640-663` omits `db.mark_hook_dirty`.
- **Root-Cause Fix Spec:**
  1. Add `"pho_tong_chu"` and `"khach_khanh"` to `CELIBATE_ELDER_RANKS` (`marriages.rs:17-24`).
  2. Unify `can_pair_dao_lu_db` & `can_pair_marry_ex` to enforce `pin_dao_lu`'s exact checks (`past_spouses`, vow/celibacy traits in `p.traits`, AND pending `w_tie_queue` pins/exclusions), OR execute `sim_world::ties::ties_pin::pin_dao_lu` atomically on marriage commit (and call `db.mark_hook_dirty(a); db.mark_hook_dirty(b);` everywhere).
  3. Include `choice.always` in `choice_offers_dao_lu` (`stories.rs:539`).
  4. Allow `already_spouses` when `event.source == "story"` or for `tie_strengthen(kind == "dao_lu")` (keep `tie_strengthen(dao_lu)` distinct from new marriage); enforce `is_elderly_visage`, `realm_parity`, and `sect_restricted` (`+10` attitude) in `reqs.rs` and non-story `OfferDaoLu` gates.

### RC04-P1-07: Negative `budget_frac` & spirit-stone event economy defects (2× loss cap, dropped `sect`/payee routing, missing `c_kv` & `free_exit_choice`)
- **Sources:** `N09:P1-7`, `H09:P1-06` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/events/materialize.rs:239-262`, `events/effects_apply.rs:53-78`, `events/convert.rs:326-341,568-580`, `events/resolver.rs:193`
- **v1 / Data Proof:** Live `events_*.json` has **64** negative `budget_frac` effects (53 `always`, 6 `failure`, 5 `success`) and **36** `linh_thach` effects with `"sect"`. `events_budgets.json` sets `linh_thach_loss_max = 0.50 * linh_thach_max` across all 5 realms (`40/80 .. 150_000/300_000`), and `linh_thach_loss_max` has **0 callers** in `v2/crates/`. Both `materialize.rs:241-244` and `effects_apply.rs:55,63` multiply negative `budget_frac` by `linh_thach_max` (2× v1 cap), omit `khi_van` ceiling `c_kv` (`event_budget.gd:8-21`), drop `"source"` / `"sect"` when extracting `stone_cost` (`convert.rs:326-341`, `convert.rs:574-578`, `materialize.rs:261`) burning stones under `"event_cost"` instead of transferring via `MoneyLedger` to payee/sect/pool, charge worst-case `(-lo).max(-hi)` instead of rolling `[lo, hi]`, and never inject `events_budgets.free_exit_choice` when every choice is unaffordable. *(Note: `N09:P1-7`'s sub-claim that fixed negative `linh_thach` in `always` is ignored is rejected in `## Rejected False Positives` — `convert.rs:326-341` already extracts the first one.)*
- **Root-Cause Fix Spec:**
  1. Preserve `"sect"` and `"source"` on both `convert_effect` (`convert.rs:568-580`) and extracted `stone_cost` metadata (`stone_cost_source`, `stone_cost_sect` on `EventChoice`).
  2. Scale/clamp negative `budget_frac` against `linh_thach_loss_max` (not `linh_thach_max`) in both `materialize.rs` and `effects_apply.rs`, apply `c_kv = 0.75 + 0.005 * khi_van` for positive reward ceilings (`event_budget.gd:10-21`), and use deterministic keyed rolls for `[lo, hi]` ranges.
  3. In `resolver.rs:193` and `effects_apply.rs:64-73`, transfer deducted stones via `MoneyLedger::transfer` to `Holder::Npc(other)` (`other_purse`), `Holder::Sect(sid)` (`sect`), or regional `Holder::Pool` (`commons`) when specified instead of burning.
  4. In `materialize.rs`, if all unlocked choices have `stone_cost > env.root_stones`, append `events_budgets.free_exit_choice` so broke players never softlock. *(Extract `convert_effects.rs` from `convert.rs` first to stay `<= 780` LOC.)*

### RC04-P1-08: `dao_glimpse` hard-gates on `preferred_ways`, rejecting 796/864 live glimpse effects
- **Sources:** `N09:P1-8` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/events/effects_apply.rs:450-455`
- **v1 / Data Proof:** Verified **796/864** live `dao_glimpse` effects specify `preferred_ways`. In v1 (`event_resolver.gd:2710-2726`, `dao_way.gd:2353`), `preferred_ways` is a soft ranking preference passed to `DaoWay.roll_glimpse_offer` that falls back to ANY eligible Way for the cultivator's root. v2's `effects_apply.rs:450-455` hard-gates `pref_ways.iter().any(|w| facts.can_glimpse_way(p, w, cat))`, emitting `"dao_glimpse:empty"` whenever the player's spiritual root differs from `preferred_ways`.
- **Root-Cause Fix Spec:** Change `effects_apply.rs:450-455` to check `facts.can_glimpse_way(p, way, cat) || (!cat.is_empty() && facts.can_glimpse_way(p, way, ""))` (passing `way` which is `""` when unspecified), keeping `preferred_ways` strictly in the staged `pending_dao_glimpse` payload for offer ranking.

### RC04-P1-09: Broken event gameplay contracts (`spend_co_duyen` dead, `khi_huyet_loss_pct` non-lethal floor, `ascend_upper_realm` stub, `unseal_*` dummy flag, `quest_boon` infinite `tree_points`, `insight` realm gate)
- **Sources:** `N09:P1-9` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/events/gates.rs:192`, `events/effects_apply.rs:101,342,550-564,668-690`
- **v1 Parity Proof:**
  1. `gates.rs:192` (`spend_co_duyen`) has **0 callers** in `v2/crates/` -> fortuitous encounters never decrement `co_duyen_left`/`co_duyen_used`.
  2. `effects_apply.rs:101` (`khi_huyet_loss_pct`) clamps vitality to `(0.05, 1.0)` vs v1 `event_resolver.gd:2123` allowing `<= 0.0` death.
  3. `effects_apply.rs:342` (`insight`) gates `realm >= 3` vs v1 `event_resolver.gd:2200` requiring `realm == 3 && !has_insight`.
  4. `effects_apply.rs:550-564` (`quest_boon`) lacks `quest_id` deduplication (`event_resolver.gd:2641-2660`), granting infinite `tree_points` on revisits.
  5. `effects_apply.rs:668-676` (`ascend_upper_realm`) adds `+500.0` lifespan instead of triggering ascension/tribulation request & `player_milestones["ascended_upper_realm"]` (`event_resolver.gd:37-39,2779-2860`).
  6. `effects_apply.rs:678-690` (`unseal_sealed`/`unseal_open`) writes a dummy world flag instead of unsealing a cluster (`event_resolver.gd:14-15,2206`).
- **Root-Cause Fix Spec:** Extract `events/effects_world.rs` (keeping `effects_apply.rs <= 780` LOC) and:
  1. Call `spend_co_duyen(db, &event.root_id)` when resolving any `co_duyen` effect listed in `events_budgets.json["co_duyen_effects"]`.
  2. Remove the `0.05` floor in `khi_huyet_loss_pct` (clamp `(0.0, 1.0)`) and flag lethal vitality `<= 0.0` on `ResolveOutcome` / trigger death handling.
  3. Gate `insight` on `realm == 3 && !p.has_insight.unwrap_or(false)`.
  4. Deduplicate `quest_boon` by `quest_id` (`payload.get("quest_id").or(event.story_id)`) before adding `tree_points` or pushing to `p.quest_boons`.
  5. Surface structured `pending_ascension: bool` & `pending_unseal: Option<String>` signals on `ResolveOutcome` (plus `player_milestones["ascended_upper_realm"]`) for `sim-session` to execute `attempt_ascension` and cluster unsealing.

### RC04-P1-10: `expires_seasons: -1` (permanent sentinel) computes `abs_season - 1`, expiring flags immediately at 3 sites
- **Sources:** `N09:P1-10` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/events/resolver.rs:457`, `events/effects_apply.rs:297,583`
- **Verified Root Cause:** All 3 sites compute `abs_season + ttl` when `ttl == -1`, yielding `abs_season - 1 >= 0`, which `has_flag_active` (`conditions.rs:207-211`) immediately treats as expired and `expire_flags` deletes. (Contrast `interaction/verb_effects.rs:351` which correctly writes `if ttl >= 0 { abs_season + ttl } else { -1 }`.)
- **Root-Cause Fix Spec:** Replace all 3 expressions with `ttl.map_or(-1, |t| if t >= 0 { abs_season + t } else { -1 })` (helper `resolve_expiry(abs_season: i64, ttl: Option<i64>) -> i64`).

### RC04-P1-11: `cast_life/courtship.rs` inverts `requires_sect_war: false` into "forbids war", softlocking all 12 courtships during sect war
- **Sources:** `N09:P1-11` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/cast_life/courtship.rs:387-391`
- **v1 / Data Proof:** Verified `cast_life_engine.gd:1102-1104`: `if bool(rsw) and not sects_at_war: continue`. Live `cast_life_events.json` has **60** branches with `"requires_sect_war": false` (including every Stage-1 `spark_default` and every player-blessed Stage-2/3 branch) and **24** with `true`. v2's `req_war != at_war` blocks every `false` branch during war, softlocking all 12 arcs.
- **Root-Cause Fix Spec:** Change `courtship.rs:387-391` to `if br.get("requires_sect_war").and_then(Value::as_bool) == Some(true) && !at_war { continue; }`.

### RC04-P1-12: `is_player_courting` passes `abs_season = 0` (keeping expired claim flags active forever) + `arrivals.rs:386` / `materialize.rs:148-151` drop `{"value": N}` attitude shape
- **Sources:** `H09:P1-04`, `N09:P2-1` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/cast_life/arrivals.rs:365-367,386`, `cast_life/marriages.rs:175`, `events/materialize.rs:148-151`
- **Verified Root Cause:**
  1. `is_player_courting` calls `is_player_courting_ex(..., 0)`, so `has_flag_active`'s `exp <= abs_season` (`exp <= 0`) treats every positive-expiry claim flag (`ov_her_*_bonded`, `story_seed2_*_dao_lu`, `cl_player_claimed_*`) as permanently active, permanently blocking NPC & royal marriages.
  2. `arrivals.rs:386` (`Value::as_i64`) and `materialize.rs:148-151` (`json_i64`) both return `0` for object-shaped `{"value": N}` attitudes (`story_facts.rs:429` does not read `"value"`).
- **Root-Cause Fix Spec:**
  1. Derive `abs_season` from `db.world.w_clock` (`year * 4 + season`, falling back to `i64::from(db.world.year) * 4 + i64::from(db.world.season)`) inside `is_player_courting` / `can_pair_marry_ex` (or pass `abs_season` explicitly).
  2. Replace both raw attitude reads with `crate::events::conditions_custom::attitude_of(npc)`.

### RC04-P1-13: `cast_life/arrivals.rs` breaks `or_pool_refill_below`, maps `home` as raw `l{cid}`, invents `target_year` delay, drops stage `set_world_flags`, and clamps `max_courtships_per_season.max(1)`
- **Sources:** `N09:P1-12` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/cast_life/arrivals.rs:228,340,463-499,716`
- **v1 Parity Proof:** Verified `cast_life_engine.gd:570-589`:
  1. `or_pool_refill_below` counts unattached female **featured cast** (`_featured_roster`), NOT all ~1,000 young females in the 5,000-NPC world; refill bypasses `requires_flags` and enforces `year >= max(1208, year_min - 6)`.
  2. `arrivals.rs:228` builds `format!("l{cid}")` directly (broken on imported v1 saves where `PlaceId` is sequential `l1..l254` while `continent_id` is sparse `1..1494`, and misses sect `hq_place_id` fallback).
  3. `arrivals.rs:480-487` invents a hashed `target_year` delay inside `year_min..=year_max` (absent in v1); `:340` hardcodes `set_world_flags: Vec::new()`; `:716` clamps `max_courtships_per_season.max(1)` preventing `0`.
- **Root-Cause Fix Spec:** Extract `cast_life/convert.rs` (keeping `arrivals.rs <= 780` LOC), then: (a) count only living unattached female featured-cast (`cast_key.is_some()`) for `unattached_young_female`, enforce `ctx.year >= (arr.year - 6).max(1208)`, and evaluate `requires_flags` only on `normal_ok` (keeping `forbidden_flags` on both); (b) store `home_continent_id: Option<i64>` and resolve via `pl.continent_id == Some(cid)` with `l{cid}` and sect `hq_place_id` fallbacks; (c) remove the invented `target_year` hash (`ctx.year >= arr.year && ctx.year <= eff_max`); (d) populate `CourtshipStageRuntime.set_world_flags`; (e) honor `max_courtships_per_season == 0`.

### RC04-P1-14: `cast_life/scenarios.rs` adds invented 65% drop gate, breaks `scenario_history` schema (`count` vs `fires`) & `pairs_done`, clamps `max_per_season`, & leaves `ties_add` unguarded
- **Sources:** `N09:P1-13` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/cast_life/scenarios.rs:34,81,105,179,475-476`, `cast_life/scenario_effects.rs:109-120`
- **v1 Parity Proof:** Verified `cast_life_engine.gd:378,1191,1322-1326`:
  1. `scenarios.rs:105` `if lrng.randf() >= 0.35 { continue; }` is absent from v1, dropping 65% of eligible scenarios.
  2. `scenarios.rs:81,179` persists `"count"` instead of v1's `"fires"` and omits `"pairs_done"`, allowing identical cast pairs to repeat scenarios indefinitely and breaking v1 save history.
  3. `scenarios.rs:34` clamps `max_per_season.max(1)` (cannot disable with `0`).
  4. `scenarios.rs:475-476` strips `'r'` from `RegionId` instead of checking `reg.continent_id` first (note: `sc.regions` IS 1-indexed `[1..=20]`, matching v2 `r1..r20`, so NOT off-by-one on v2 worlds, only fragile on imported v1 saves — see `## Rejected False Positives`).
  5. `scenario_effects.rs:109-120` enqueues `ties_add` without `dao_lu`/`su_do`/`ket_nghia` guards.
- **Root-Cause Fix Spec:** Remove the `0.35` gate; read `"fires".or("count")` and write `"fires"` + `"pairs_done"` (blocking already-done ordered pair keys); allow `max_per_season == 0`; resolve region via `db.regions` `continent_id` with `strip_prefix('r')` fallback; guard `dao_lu`/`ket_nghia`/`su_do` in `scenario_effects.rs` with `can_pair_marry_ex` / mutual-exclusion checks.

### RC04-P1-15: `scripted/mutations.rs` turns 87 optional-cast world/arc events into hard `requires_alive`
- **Sources:** `N09:P1-14` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/scripted/mutations.rs:31-37`
- **v1 / Data Proof:** Verified **87 events** in live `assets/data/world_scripted_events.json` have `cast_key != ""` with `requires_alive: []`. v1 (`scripted_world_events.gd:416-439`) treats only `requires_alive` as mandatory, firing world/sect/market/flag mutations even if optional `cast_key` died. v2 fabricates `required_cast = vec![e.cast_key.clone()]`, permanently marking those 87 events `skipped_dead` on cast death.
- **Root-Cause Fix Spec:** Change `mutations.rs:31-37` to `let required_cast = e.requires_alive.clone();` (`scripted/mod.rs:444-448` already optionally resolves `def.cast_key` into `actor_map` if alive!).

### RC04-P1-16: Scripted royal-marriage `pact_fallback` schema mismatch (`bool` vs object), missing branch-selection eligibility check, & war/pact mutations applied on blocked marriage
- **Sources:** `N09:P1-15`, `H09:P2-06` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/scripted/mod.rs:178-181,232-275,352-356`, `scripted/extra_mutations.rs:577-641`, `scripted/mutations.rs:420-442`
- **v1 / Data Proof:** Verified all **12** `pact_fallback` fields in `assets/data/world_scripted_events.json` are `bool` (`true`) on separate sibling fallback branches (`pact_brokered`/`pact_default`), NOT nested objects on the marriage branch! v1 (`scripted_world_events.gd:592-685`) runs `_branch_marriages_eligible` (checking `can_pair_marry` + `is_actor_claimed` on `spouse_a`/`spouse_b` and `ties_add[kind=="dao_lu"]`) **during branch selection**, falling through to the `pact_fallback: true` sibling branch when blocked. v2 always selects the marriage branch, then reads `.get("set_world_flags")`/`.get("headline_en")` on `None`, dropping fallback flags, emitting fake wedding chronicles, AND still ending wars/setting pacts/grudge at `extra_mutations.rs:596-641` when marriage is blocked without fallback. Also `apply_ties_add` (`mutations.rs:420-442`) lacks `can_pair_marry` guards for `dao_lu`.
- **Root-Cause Fix Spec:**
  1. Port `_branch_marriages_eligible` into `scripted/mod.rs` and invoke it during branch selection (`:178-181`), checking `can_pair_marry_ex` (with current `abs_season`) + `claims.is_claimed` on both `royal_marriage` spouses and `ties_add[kind=="dao_lu"]` pairs; defer blocked marriage branches so sibling `pact_fallback == Some(Value::Bool(true))` branches win naturally.
  2. When a marriage branch still blocks without a fallback, skip war-end/pact/grudge mutations at `extra_mutations.rs:596-641`, fall back to spouses' `sect_id` when `sect_a`/`sect_b` are omitted, and guard `dao_lu` in `apply_ties_add` (`mutations.rs:420-442`).

### RC04-P1-17: `SectRecord.truce` written as `abs_season + truce_s` (~1,221-year truce) & `sect_war_end` leaves stale `SectRecord.wars`
- **Sources:** `N09:P1-16` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/scripted/extra_mutations.rs:277-329,545,635`
- **Verified Root Cause:** `sim-world/src/sects/politics_war_ai.rs:42` decrements `SectRecord.truce[other_sid]` by `1` per season (remaining seasons, not absolute season). `extra_mutations.rs:545` (`sect_diplomacy`) and `:635` (`royal_marriage`) pass `abs_season + truce_s` (~4,884 seasons!), contradicting `:327` (`sect_war_end` passes `ts`). Meanwhile `apply_sect_war_end` (`:301-306`) removes the war from `db.world.w_wars["wars"]` without removing each sect from the other's `SectRecord.wars`, leaving `sect_at_war` returning `true`.
- **Root-Cause Fix Spec:** Pass `truce_s` (not `abs_season + truce_s`) at `extra_mutations.rs:545,635`; in `apply_sect_war_end` (`:310-329`), also remove `dst` from `s.wars` (handling both `Value::Array` and `Value::Object`).

### RC04-P1-18: `apply_market_shock_val` shocks EVERY market worldwide when an explicit `sect` fails lookup
- **Sources:** `N09:P1-17` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/scripted/extra_mutations.rs:116-132,175-185`
- **v1 Parity Proof:** `scripted_world_events.gd:1105-1107,1132-1134` skips the shock when `"sect"` is provided and resolves to no market. In v2, failed sect/market lookup yields `target_mk = None`, causing `apply_price_shock_to_markets` (`:175-185`) to shock every `mk:*` market on the continent.
- **Root-Cause Fix Spec:** Check `let sect_spec = obj.get("sect").and_then(Value::as_str).filter(|s| !s.is_empty());` — if `sect_spec.is_some()` and lookup returns `None`, `continue;` instead of passing `only_mk: None`.

### RC04-P1-19: `sect_war_start`, `place_scar`, & `great_project_start` map `continent_id` to raw `l{cid}`, AND `great_project_start` spawns broken stage-0 state
- **Sources:** `N09:P1-18` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/scripted/extra_mutations.rs:252,386,409,426-446`
- **Verified Root Cause:** All 3 sites construct `format!("l{cid}")` directly (broken on v1 saves where `PlaceId` is sequential while `continent_id` is sparse `1..1494`). Furthermore, `apply_great_project_start` (`:426-446`) inserts `stage: 0` with `standing_state: "intact"`, `work_mode: ""`, and `target_cost: 0.0` (mismatching `sim-world/src/provinces/great_projects_sim.rs:384-396` which expects `standing_state: "unbuilt"`, `work_mode: "stage"`, and stage-1 `target_cost`).
- **Root-Cause Fix Spec:** Extract `resolve_place_by_cid(db, cid)` matching `pl.continent_id == Some(cid)` with `l{cid}` fallback and use it at all 3 sites; initialize stage-0 `GreatProjectRecord` via canonical `sim-world` constructor / `standing_state: "unbuilt"`, `work_mode: "stage"`, stage-1 `target_cost`. *(Extract `scripted/world_ops.rs` from `extra_mutations.rs` to stay `<= 780` LOC.)*

### RC04-P1-20: Scripted `add_tech` & `technique_dissemination` write `PersonTechRecord.level` leaving `layer: None` + dissemination selection/layer bugs
- **Sources:** `N09:P1-19` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/scripted/mutations.rs:227-237`, `scripted/extra_mutations.rs:647-703`
- **Verified Root Cause:** Cultivation (`cong_phap_progress.rs:135,199,226`) and side-tree (`side_tree.rs:278`) read `PersonTechRecord.layer` (never `.level`). Both `add_tech` and `technique_dissemination` set `level: Some(layer)` leaving `layer: None` and skip upgrading when `tid` is already owned. `technique_dissemination` also counts the inventor inside `max_rec` (default `5` instead of v1's `4`), grants disciples full `layer` instead of `(layer - 1).max(1)`, iterates in `PersonId` order instead of `(realm_index desc, pid asc)`, wastes slots on NPCs who already know `tid`, and omits inventor's `sect_id` fallback when `sect` is absent.
- **Root-Cause Fix Spec:** Write both `layer: Some(l)` and `level: Some(l)` (upgrading `layer`/`level` if existing `< new`); separate inventor (full `layer`) from disciples (`max_rec` default `4`, `(layer - 1).max(1)`), filter `!p.techniques.contains_key(tid)`, sort disciples by `(realm_index desc, pid asc)`, and fall back to inventor's `sect_id`.

### RC04-P1-21: `cast_life/living_era.rs` writes `RegionId` into `EventRecord.places` and logs to `w_world_ledgers["living_eras"]` instead of `["eras"]`
- **Sources:** `N09:P1-20` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/cast_life/living_era.rs:144-151,321`
- **v1 Parity Proof:** Verified `world_ticker.gd:1895-1900` calls `WorldLedgers.record_era` writing to `w_world_ledgers["eras"]` (consumed by `import_tables.rs:597` and `observer_god.rs:177-180`), and `build_frontier_omen` selects a visible place inside `reg` for `EventRecord.places` rather than inserting a `RegionId` `"r*"`.
- **Root-Cause Fix Spec:** In `build_frontier_omen`, pick a visible place in `reg` (lexicographically sorted by `id`, hashed with `"{seed}:era_omen_pl:{era_idx}"`, also fixing `RC04-P2-09`) for `places`; append canonical `{source_id, era_id, kind, year, era_index}` entries to `w_world_ledgers["eras"]`.

### RC04-P1-22: `evergreen/state.rs` corrupts base `place.danger` on v1 `beast_tide` expiry & omits `"demonic_incursion"` cleanup / forced cycles
- **Sources:** `N10:P1-1` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/evergreen/state.rs:166-198,272-281`
- **v1 Parity Proof:** Verified `evergreen_world_cycles.gd:552-554,627,1482-1508`: v1 never mutates base `place.danger` (so v1 `beast_tide` entries have no `danger_added_by_place`), and `"demonic_incursion"` is a first-class crisis kind under `CYCLE_BEAST_TIDE`. On expiry in v2, `state.rs:177-184` falls into the `else` branch and permanently subtracts `danger_bonus` from base `pl.danger`; lines `:166,186` and `:272-281` omit `"demonic_incursion"`.
- **Root-Cause Fix Spec:** Remove the `else` base-danger subtraction at `state.rs:177-184` (only revert when `danger_added_by_place` is explicitly present); match `CYCLE_BEAST_TIDE | "demonic_incursion"` in both `expire_active_cycles` (`:166,186`) and `is_evergreen_cycle_id` (`:272-281`).

### RC04-P1-23: Evergreen Beast Tide defense bounty schema/ID mismatch & unwired `record_defense_bounty_completed` payoff
- **Sources:** `N10:P1-2`, `H10:P1-2` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/quests/board.rs:133-169`, `quests/service.rs:583-664`
- **v1 Parity Proof:** Verified `quest_generator.gd:8` (`BEAST_TIDE_DEFENSE_TEMPLATE_ID := "evergreen_beast_tide_defense"`) and `evergreen_world_cycles.gd:2827-2841` (`record_defense_bounty_completed` trims crisis `expires_season` by 1 season, floor `abs_season + 1`, plus `+6.0` standing & `+35` contribution). In v2, `board.rs` emits `"evergreen_defense_bounty"` with empty `stages`, `sect_id: ""`, and no `evergreen_defense_quest`/`crisis_region_id` metadata; `record_defense_bounty_completed` has **0 occurrences** in `v2/`.
- **Root-Cause Fix Spec:**
  1. In `board.rs:133-169`, emit `template_id: "evergreen_beast_tide_defense"`, populate real `[visit, mission]` stages, set `sect_id` from the place's holding sect, and attach `evergreen_defense_quest: true` & `crisis_region_id: reg_id` metadata on `QuestOffer`/`QuestRecord`.
  2. Implement `crate::evergreen::record_defense_bounty_completed(db, region_id, abs_season)` trimming both `reg.extras["crisis_pressure"]["expires_season"]` and `st.active_cycles` + world flag expiry by 1 season (floor `abs_season + 1`), and call it in `deliver_quest` (`service.rs:583-664`) along with `+6.0` standing and `+35.0` contribution.

### RC04-P1-24: Quest acceptance/completion lifecycle gaps (missing `spent_pairs` & cooldown persistence, Formula E reactions/outcomes, `hoa_than` rarity-6 cap, direct-accept validation, overdue penalty dodge, & natural-death `"defeat"` false completion)
- **Sources:** `H10:P1-7`, `N10:P2-6` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/quests/board.rs:116-123`, `quests/service.rs:153-163,515-525,583-664`, `quests/stages.rs:316-329`
- **v1 / Data Proof:**
  1. `board.rs:116-123` treats `spent_pairs` keys as bare `template_id` (v1 `quest_board.gd:173` stores `"<tpl_id>|<fact_id>"`), and **0 sites** write `spent_pairs` or `w_quest_meta` cooldowns on completion.
  2. `service.rs:153-163` accepts direct `"offered"` quests without checking issuer liveness or hostility (`att <= -30`).
  3. `service.rs:515-525` marks overdue quests `"expired"` without calling `apply_quest_failure_penalty` (`-8`), dodging `check_quest_deadlines`.
  4. `stages.rs:316-329` completes `"defeat"` whenever `!p.alive`, letting natural old-age death satisfy defeat quests instead of triggering `if_target_lost` (`drop`/`orphan`/`skip`).
  5. `service.rs:583-664` omits Formula E relationship reactions, template `outcomes` (wealth/injury/rank/warscore), `quest_boon`/`tree_point`, and clamps `hoa_than` legendary rarity to `5` instead of `quest_rules.json` `realm_rarity_cap.hoa_than = 6`.
- **Root-Cause Fix Spec:**
  1. Parse `k.split('|').next()` from `spent_pairs` in `board.rs` and write `"<tpl_id>|<fact_id>": true` onto the originating board's `spent_pairs` on `deliver_quest` (plus per-issuer/template cooldowns in `w_quest_meta`).
  2. Validate issuer alive & `attitude > -30` on direct `"offered"` accept (`service.rs:153`).
  3. Call `apply_quest_failure_penalty` in `deliver_quest` (`:519`) when expiring overdue non-board quests.
  4. In `stages.rs:316-329`, require the stage progress flag (from `on_defeat_npc`) for `"defeat"` completion; handle `!p.alive` without progress flag via `if_target_lost` during deadline/stage checks.
  5. In `deliver_quest`, apply Formula E issuer/adversary attitude reactions, execute authored `outcomes`, and read `realm_rarity_cap` from `cached.quest_rules` (`hoa_than = 6`).

### RC04-P1-25: `on_item_crafted` double-claims two crafted items for a single `"craft"` stage
- **Sources:** `N10:P1-3` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/quests/stages.rs:588-600`, `quests/service.rs:341-350`
- **Verified Root Cause:** `on_item_crafted` stamps `quest_craft_claimed_by = qid` onto `item_id`, sets the stage progress flag, and calls `advance_quest_stage`. Inside `advance_quest_stage` (`service.rs:341-350`), the `st_kind == "craft"` branch has no stage-flag guard, so `find_matching_item` skips the already-claimed `item_id` and stamps `quest_craft_claimed_by = qid` onto a **second** unrelated crafted item!
- **Root-Cause Fix Spec:** Guard `service.rs:341` by checking `db.event_store.get_flag(&format!("flag:{actor_id}|quest_stage_{quest_id}_{cur}")).is_none()` before claiming another item, and in `on_item_crafted` only stamp `quest_craft_claimed_by` when `advance_quest_stage` succeeds (also resolving `H10:P3-3`'s ordering note).

### RC04-P1-26: Quest stone economy/conservation bugs (minor-sect `place.holder` phantom pool, arbitrary world market fallback, un-debited `linh_thach` deliver, empty `actor_loc` bypass)
- **Sources:** `N10:P1-5`, `H10:P1-6`, `C03:P1-17`, `C03:P2-17` (3 duplicates merged)
- **Location:** `v2/crates/sim-story/src/quests/stages.rs:181-196,244-256`, `quests/service.rs:450-487,545`
- **v1 Parity Proof:**
  1. `deliver_recipient_holder` (`stages.rs:195`) and `pay_quest_reward_conserved` (`service.rs:450-476`) treat any non-empty `place.holder` as a `MarketKey` without checking `db.markets.contains_key("mk:<holder>")`, stranding delivered stones in phantom minor-sect pools and paying `0` on board quests at minor-sect places; when `holder` is empty, both fall back to `db.markets.iter().find_map(...)` (first arbitrary market in the world).
  2. `consume_deliver_requirement` (`stages.rs:244-256`) ignores the `transfer` `Result` (`let _ =`) and skips debit entirely when `deliver_recipient_holder` returns `None` while `!db.markets.is_empty()` -> free delivery completion!
  3. `deliver_quest` (`service.rs:545`) checks `!req_place.is_empty() && !actor_loc.is_empty() && actor_loc != req_place`, allowing delivery from nowhere when `actor_loc` is empty.
- **Root-Cause Fix Spec:**
  1. Add a shared `resolve_market_sect_for_place(db, place_id) -> Option<String>` matching v1 `MoneyLedger.market_sect_of`: check `mk:{holder}` active & non-detached -> region's active market (`sim_world::economy::world_economy::market_of_region`) -> owning lord's active market; never create phantom minor-sect pools or drain unrelated continents.
  2. In `stages.rs:244-256`, check `transfer` `Result` (returning `Some("transfer_failed")` on `Err`), and if `deliver_recipient_holder` is still `None`, burn explicitly so `linh_thach` delivery never completes for free.
  3. In `service.rs:545`, change condition to `if !req_place.is_empty() && actor_loc != req_place { return refuse("wrong_place", quest_id); }`.

### RC04-P1-27: `quests/generator.rs` allows boards to roll `major`/`legendary`, skips `legendary_min_realm = 2`, picks issuer as own target, & collapses all stage places/targets
- **Sources:** `N10:P1-6`, `H10:P1-8` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/quests/generator.rs:418-540`
- **v1 / Data Proof:** `quest_rules.json` sets `legendary_min_realm: "ket_dan"` (`2`), and `quest_templates.json` marks only `errand` (20) & `ordinary` (34) as board-allowed. `generator.rs:446` (`filter(false, false)`) drops `offer_kinds` and `place_kinds` entirely, never enforces `board_allowed` or `legendary_min_realm`, selects `target_id` across all world NPCs without excluding `params.issuer_id` or scoping to region/calling, unconditionally sets `s.place_id = params.place_id.to_owned()` (breaking all `target_place` travel stages), and assigns `target_id` even when `target_slot == "offerer"`.
- **Root-Cause Fix Spec:**
  1. Always enforce `!(params.source == "board" && !t.offer_kinds.iter().any(|k| k == "board"))` and `!(t.kind == "legendary" && params.applicant_realm < 2)` across ALL fallback passes (never relax in `filter(false, false)`).
  2. Exclude `params.issuer_id` from `target_id` candidates and prefer candidates in the same region/matching calling before widening.
  3. Bind `target_slot == "offerer"` to `params.issuer_id`, and resolve `place_slot == "target_place"` to the target NPC's `location_id` (or a distinct regional place) instead of overwriting every stage with `params.place_id`.

### RC04-P1-28: Quest `"mission"` instant-complete spam (0 season time) + `on_event_resolved(..., None)` advances all active `"event"` quests
- **Sources:** `C03:P1-8` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/quests/stages.rs:497-509,607-669`, `quests/board.rs:148`; caller `v2/crates/sim-session/src/actions/story.rs:151,451-452`
- **v1 Parity Proof:** `quest_service.gd` advances `"mission"` stages strictly on season-spending turns (at most once per season) and binds `"event"` stages to matching event IDs/tags. In v2, `on_mission_tick` has no per-season stamp (`last_mission_season`) or season-turn budget check (allowing `QuestAction { action: "mission" }` to instant-complete multi-season missions in 0 seasons), and `story.rs:151` calls `on_event_resolved(ctx.db, pid, None)`, letting any unrelated event complete every active `"event"` quest.
- **Root-Cause Fix Spec:**
  1. In `quests/stages.rs:607-669`, require `abs_season: i64` on `on_mission_tick`, enforce `st.last_mission_season < abs_season`, and record `last_mission_season = abs_season` so a mission stage advances at most 1 tick per elapsed season.
  2. In `on_event_resolved(db, actor_id, event_template_id: Option<&str>, story_id: Option<&str>)`, match against the stage's expected `event_id`/`event_tag` (refusing `None` wildcard advancement unless explicitly matched).
  3. (**Cross-crate `sim-session`:**) Route `"mission"` quest work through a season-spending turn verb in `actions/story.rs:451` and pass `Some(&live.template_id)` at `actions/story.rs:151`.

### RC04-P1-29: `"never"` trait still accepts when `accept_score >= 0` & `threaten` wrongly gated behind acceptance score + missing Formula E & invalid `"win"`/`"lose"` result keys
- **Sources:** `N10:P1-7` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/interaction/verbs.rs:225-272`, `interaction/verb_effects.rs:285-343`
- **v1 / Data Proof:** Verified `interaction_rules.gd:260`: `"accept": (not is_never) and total >= 0.0`. In v2, `verbs.rs:269-272` checks only `accept_score >= 0.0`, letting high attitude/standing/presence overcome `never_pen = -100.0`. Furthermore, `threaten` has `always_accept: false` in `npc_interactions.json`, so cold/hostile NPCs refuse before `run_threat` ever executes; and `run_threat` omits Formula E (`k_th * log2(M_cautious)`, `[threat_p_min, threat_p_max]`, `W_r` loot cap) and emits `result_override = Some("win" | "lose")`, which do not exist in `npc_dialogue_lines.json` (`required_results: ["accept", "refuse", "ambush"]`).
- **Root-Cause Fix Spec:**
  1. Return `(tr_term, never_pen, is_never)` in `verbs.rs:225-272` and gate `accepted = vdef.always_accept || cid == "threaten" || (!is_never && accept_score >= 0.0)`.
  2. In `run_threat` (`verb_effects.rs:285-343`), implement Formula E (`k_th`, `M_cautious`, `[threat_p_min, threat_p_max]`, `W_r * yield_share` loot cap) and emit canonical result keys `"accept"`, `"refuse"`, or `"ambush"` (triggering `threat_ambush` when ambush weight triggers).

### RC04-P1-30: `teach` Formula C halved, `copy_manual` leaks sect-only techniques (AC-NI-14) & writes hollow stub manual, `can_teach` allows lower-realm / non-teaching teachers
- **Sources:** `N10:P1-8`, `H10:P1-4` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/interaction/verb_effects.rs:201-265`, `interaction/reqs.rs:288-297`
- **v1 Parity Proof:** Verified `interaction_rules.gd:313`: `100.0 * ins_base * (1.0 + max(0, teacher_realm - student_realm))` (`10 + 10 * gap`, uncapped; `ins_base = 0.10`), and `teachable_manuals` (`:331-354`) requires unlearned, `CongPhap.usable`, and matching sect for sect-exclusive techniques (AC-NI-14). v2 computes `(10.0 + 5.0 * gap).min(30.0)`, `copy_manual` skips sect-only / root / already-known checks and creates a stub `ItemRecord` (`value: 100.0`, no `bonuses`/`passives`/`effects`/`abilities`/`layers`/`tech_kind`), and `can_teach` (`reqs.rs:293`) passes strictly lower-realm NPCs who hold any technique.
- **Root-Cause Fix Spec:**
  1. Read `ins_base` from `req.interactions.knobs` (`0.10` default) and compute `100.0 * ins_base * (1.0 + gap)` (uncapped) in `grant_insight`.
  2. Add helper `teachable_manuals(db, facts, actor, npc) -> Vec<&str>` enforcing `!actor.techniques.contains_key(tid)`, root compatibility, and AC-NI-14 sect secrecy (sect-owned technique requires `actor.sect_id == npc.sect_id`).
  3. In `can_teach` (`reqs.rs:293`), require `npc.realm_index > actor.realm_index || (npc.realm_index == actor.realm_index && !teachable_manuals(...).is_empty())`.
  4. In `copy_manual`, validate `tid` is in `teachable_manuals(...)` and clone full technique metadata (`tech_kind`, `tier`, `layers`, `bonuses`, `passives`, `effects`, `abilities`, real appraised `value`) from `npc.techniques[tid].def` / `facts.rules.items_cong_phap`.

### RC04-P1-31: Loan principal/stacking exploits, unconditional lender flag clearing, remote overdue repay blocked, & `has_open_obligation` empty-debt false positive
- **Sources:** `N10:P1-9`, `H10:P1-3` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/interaction/verb_loans.rs:53-126,182-183,218-219`, `interaction/reqs.rs:298-333`, `interaction/verbs.rs:116-122`
- **v1 Parity Proof:** Verified `interaction_rules.gd:375-381` (`min(floor(loan_share * W_r), purse)`), `interaction_service.gd:457-460` (remote repayment of overdue loans), `:1087-1102` (`max_active_loans = 2`, `already_owes_lender`), and `:3739-3752` (`_refresh_loan_flags`). In v2: `apply_loan_issue` has no `W_r` cap, no `max_active_loans` cap, no per-lender duplicate lock, and ignores custom `req.param` amount; `apply_loan_repay` unconditionally clears `owes_loan` and `owes_loan_overdue` even when other loans to that lender remain open/overdue; `verbs.rs:116-122` blocks remote `repay`; and `reqs.rs:300-309` treats `debt: Some({})` (`debtor == ""`) as owed by actor while ignoring decayed `debt_s <= 0` and sworn `favour` obligations.
- **Root-Cause Fix Spec:**
  1. In `apply_loan_issue`, return `Some("max_loans_reached")` if open/overdue loans for `actor >= 2`, `Some("already_owes_lender")` if an open/overdue loan with `npc` exists, cap principal at `min(floor(loan_share * W_r(npc.realm_index)), avail)` (honoring `req.param` custom amount clamped to cap), and apply overdue-debt acceptance penalty (`-30`) in `verbs.rs`.
  2. Replace unconditional flag clearing in `apply_loan_repay` with `refresh_lender_loan_flags(db, actor_id, npc_id)` scanning remaining `w_loans` for `(actor, npc)`.
  3. In `verbs.rs:116-122`, exempt `cid == "repay"` from co-location when an `"overdue"` loan exists between `(actor, npc)`.
  4. In `reqs.rs:300-309` (`has_open_obligation`), require `!debtor.is_empty() && debtor == actor.id && debt_s(&cfg, t, abs_season) > 0`, and check sworn `favour` obligations (and clear `favour` in `apply_loan_repay`).

### RC04-P1-32: `declare_enmity` applies double attitude penalty (`-55` instead of `-30`) & one-way enmity
- **Sources:** `N10:P1-10` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/interaction/verb_effects.rs:181-193`
- **v1 / Data Proof:** Verified `assets/data/npc_interactions.json`: `declare_enmity.accept_effects` contains BOTH `{"type": "declare_enmity", "strength": 30}` AND `{"type": "attitude", "amount": -30}`. `verb_effects.rs:192` subtracts an extra `*delta_att -= 25;` (unclamped because `verbs.rs:338` exempts `declare_enmity`), applying `-55` total, and only enqueues one-way `soft_enmity(actor -> npc)`.
- **Root-Cause Fix Spec:** Delete `*delta_att -= 25;` at `verb_effects.rs:192` and enqueue `soft_enmity` symmetrically for both `(actor_id, npc_id)` and `(npc_id, actor_id)`.

### RC04-P1-33: v1 Ruin `stash:` prefix mismatch permanently traps all v1 ruin funds + `ruin_id` collision, per-place priority inversion, & missing HT estate fallback/cleanup
- **Sources:** `N10:P1-12`, `H10:P2-1` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/agency/dynamic_ages_ruins.rs:88-106,165-177,252-265`, `agency/dynamic_ages.rs:230-285`
- **v1 / Cross-Crate Proof:** Verified `sim-state/src/import_tables.rs:58-61` strips `"stash:"` when seeding `MoneyLedger` (`Holder::Stash(MarketKey("ruin:<id>"))`), whereas v1 `w_world_ledgers["ruins"][i]["stash_acct"]` stores `"stash:ruin:<id>"`. `resolve_ruin_delve` (`:252-265`) passes raw `stash_acct` without stripping `"stash:"`, querying `0.0` on every v1 ruin delve and permanently trapping diverted estates! Additionally: `ruin_id` uses `ruins.len() + 1` (colliding once `ruin_ledger_cap` drops archived ruins, and dropped ruins leak stash balances); per-place cap evicts high-priority `sect_fall` ruins when a low-priority `mega_battle` arrives instead of merging/deepening; `resolve_ruin_delve` omits `place_id` fallback lookup; and `collect_season_stats_and_ht_falls` (`dynamic_ages.rs:255-285`) omits `Holder::Npc(pid)` balance fallback when `_ht_heirless_estate` is absent, never removes `_ht_heirless_estate`, and omits `people[p0].realm_index` fallback for `tick_breakthrough`.
- **Root-Cause Fix Spec:**
  1. In `resolve_ruin_delve`, strip optional `"stash:"` prefix (`stash_key.strip_prefix("stash:").unwrap_or(&stash_key)`) and allow fallback lookup by `place_id` when no exact `ruin_id` matches.
  2. Persist monotonic `ruin_seq` in `w_world_ledgers` for unique `ruin_id`s; when `active_here.len() >= per_place_cap` and `ruin_priority(kind) <= lowest_prio`, merge/deepen into the existing ruin instead of evicting a higher-priority ruin; sweep any remaining stash balance to regional pool/commons before dropping ledger-capped ruins; protect active sect HQs / last continental market and sync `place.status`.
  3. In `collect_season_stats_and_ht_falls`, fall back to `db.ledger.balance(&Holder::Npc(pid))` if `_ht_heirless_estate` is absent, remove `_ht_heirless_estate` after consuming, and fall back to `db.people.get(p0).realm_index` for `tick_breakthrough`.

### RC04-P1-34: Dynamic Eras permanent deadlock when `active_era_start_year` is absent + fabricated 50-year invalid ruins + missing Evergreen crises & v1 `dynamic_eras` history
- **Sources:** `N10:P1-13` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/agency/dynamic_ages.rs:558-564,584,647-668,716-739`
- **v1 Parity Proof:**
  1. `dynamic_ages.rs:558-564` defaults missing `active_era_start_year` to `year` without writing it back unless `age_years >= 30` (always `0 >= 30 == false`) -> **permanent era deadlock**.
  2. `dynamic_ages.rs:716-739` fabricates 50-year ruins with non-v1 kinds `"calamity"` and `"ancient_battlefield"` (`dynamic_ages_engine.gd:30` `VALID_RUIN_KINDS = ["sect_fall", "ht_fall", "mega_battle", "god_shatter"]`), ignoring protected hubs and the last continental market.
  3. `dynamic_ages.rs:647` sets `active_crises: collapsing_sects.min(2)` (ignoring active Evergreen `beast_tide`/`demonic_incursion` crises), and `:584,658` read v2-only `prev_closed_era_id`/`visited_era_counts` instead of deriving them from `ledgers["dynamic_eras"]` (breaking repeat-era damping on loaded v1 saves).
- **Root-Cause Fix Spec:**
  1. When `active_era_start_year` (or `active_era_id`) is missing, immediately persist `"active_era_id": "great_compact"` and `"active_era_start_year": year` into `ledgers` (mirroring v1 `dynamic_ages_engine.gd:614-629`).
  2. Delete the fabricated 50-year `"calamity"`/`"ancient_battlefield"` ruin block (`dynamic_ages.rs:716-739`).
  3. Count active Evergreen crises (`beast_tide` / `demonic_incursion` in `w_evergreen_cycles` or `region.extras["crisis_pressure"]`) in `active_crises`.
  4. Derive `prev_closed` and per-archetype occurrence counts directly from `ledgers["dynamic_eras"]` (with fallback to `visited_era_counts`).

### RC04-P1-35: `active_era_modifier` hardcodes only 15/38 non-1.0 modifiers from `dynamic_ages.json` + missing Storyteller steering, stripped Formula B `compute_power_score`, default config in `collect_season_stats`, & incomplete GP promote/demote
- **Sources:** `N10:P1-14`, `H10:P1-1` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/agency/dynamic_ages_score.rs:11-34,36-138,175-196`, `agency/dynamic_ages.rs:268,464-518`, `agency/config_loader.rs:150-260`
- **v1 / Data Proof:** Verified live `assets/data/dynamic_ages.json` has **38** non-1.0 modifiers across 6 archetypes; `active_era_modifier` hardcodes only 15 pairs and silently returns `1.0` for 23 modifiers (including `crisis_mult` in `warring_sects`, `golden_trade`, `waning_qi`; `secret_realm_mult`; `auction_mult`; `hazard_mult`; `ruin_pilgrimage_mult`; `great_project_mult`; `arc_martial_mult`; `trade_mult` in 4 eras; `qi_mult` in `demon_tide`). In addition: `evaluate_era_scores` drops Storyteller preset steering & `era_seed_primary`/`secondary`; `compute_power_score_with_regs` drops `0.25 * loyal_vassal_realms`, `active_sites * 45`, `completed_gp * 180`, `30 * track_sum`, `50 * war_wins`, and `0.5 * dyn_renown`; `collect_season_stats_and_ht_falls` hardcodes `DynamicAgesConfig::default()`; and GP promote/demote only flip `sect.kind` without updating `lord_id`, `loyalty_state`, seat region, wars, or vassals.
- **Root-Cause Fix Spec:**
  1. Load `archetypes[*].modifiers` into `DynamicAgesConfig.era_modifiers: OrdMap<String, OrdMap<String, f64>>` in `config_loader.rs` (with canonical 38-entry fallback when default), and read `cfg.era_modifiers` in `active_era_modifier`.
  2. Pass `&DynamicAgesConfig` into `collect_season_stats_and_ht_falls` (keeping a default wrapper if needed for existing callers).
  3. Port full Formula B terms into `compute_power_score_with_regs` and Storyteller preset steering (`w_storyteller_rules`) + `era_seed_primary`/`secondary` into `evaluate_era_scores`.
  4. Extract `agency/dynamic_ages_gp.rs` (keeping `dynamic_ages.rs <= 780` LOC) and on GP promotion clear `lord_id`, set `loyalty_state = "independent"`, and assign seat region; on GP demotion release vassals, settle active hegemony wars, and assign a regional lord when applicable.

### RC04-P1-36: `forbidden_bond` forces Stage-4 duel instead of `dao_lu`, arcs/colocations fail to protect `dao_lu`/`kin`/`su_do` from hostile arcs & lethal duels, & `colocation.rs:78` ignores `per_place_cap`
- **Sources:** `N10:P1-15` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/agency/arcs.rs:240-310,615-637`, `agency/colocation.rs:78,118-125`
- **v1 / Data Proof:** Verified `assets/data/npc_emergent_arcs.json` (`forbidden_bond` stage 4 has `has_duel: false, tie_effect: "dao_lu"`) and `npc_agency.json` (`max_coloc_encounters_per_place: 3`). `arcs.rs:240-310` unconditionally runs `resolve_arc_duel` for all 8 families and never applies stage-4 `tie_effect`; `arcs.rs:615-637` and `colocation.rs:118-125` only guard `ket_nghia`, leaving `dao_lu` spouses, `kin`, and `su_do` vulnerable to hostile arcs and lethal co-location duels (and allowing ineligible pairs into `forbidden_bond`); `colocation.rs:78` binds `let _per_place_limit = per_place_cap;` and samples only 1 pair/place.
- **Root-Cause Fix Spec:**
  1. Add `is_protected_close_bond_pair(db, a, b)` checking `is_protected_sworn_sibling_pair`, `dao_lu`/spouse, `shares_kin_relation`, and `shares_su_do_relation`; use it to block hostile arc seeding, lethal arc duels, and lethal colocation duels (and validate `can_pair_marry_ex` for `forbidden_bond`).
  2. Extract stage-4 family resolution into `agency/arcs_climax.rs` (keeping `arcs.rs <= 780` LOC): skip duel when `has_duel == false` (`forbidden_bond`) and apply per-family `tie_effect` (`dao_lu` via `pin_dao_lu`/checked guard, `feud`, `betrayal`, etc.).
  3. In `colocation.rs:78`, loop `for _slot in 0..per_place_cap` sampling disjoint pairs per place until `res.encounters >= max_encounters` or fewer than 2 unused occupants remain.

---

## P2 Root Causes

### RC04-P2-01: `roll_npc_events` draws from `session.rng`, leaks raw `chosen.id` into EN world news, & floors cap at 40
- **Sources:** `N09:P2-2`, `H09:P2-08` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/events/validator.rs:366,379,419,479,508`
- **Verified Root Cause:** Draws directly from caller's `rng` (`session.rng`), breaking v1 zero-`session.rng` isolation; interpolates raw template ID `({chosen.id})` into EN news (`:508`) instead of `title_clean`/`live.log`; computes `engine.config.npc_events_per_season_max.max(cfg_cap)` (`:366`), preventing caps `< 40`.
- **Root-Cause Fix Spec:** Key a local `GodotPcg32::keyed(ctx.seed, &format!("npc_ev:{}:{}", ctx.abs_season, pid))` per sampled NPC; format `line_en` with `title_clean` / `live.log` (never `chosen.id`); honor `engine.config.npc_events_per_season_max.min(cfg_cap)` (or explicit config value).

### RC04-P2-02: Pulse/hook weighting & binding gaps (`pulse_realm_weight_multiplier` & `can_bind_ex` dead, `roll_player_pulse` zeros `explore_bonus`/`co_duyen_pct`, `raise_hook` burns slots on 0-choice events)
- **Sources:** `N09:P2-3`, `H09:P2-04` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/events/engine.rs:82`, `events/binding.rs:116`, `events/pulse.rs:181,195,281,351`, `events/validator.rs:405`
- **v1 Parity Proof:** Verified `event_engine.gd:1676` multiplies by `pulse_realm_weight_multiplier` on player pulses, and `event_engine.gd:109` passes `co_duyen_pct` + `explore_bonus`. `can_bind_ex` has 0 callers outside `can_bind`, blocking `allow_dead_other: true` bound templates; `raise_hook` (`pulse.rs:351`) marks templates fired without checking `!ev.choices.is_empty()` (unlike `roll_player_pulse:222`).
- **Root-Cause Fix Spec:** Read `co_duyen_pct` from `root.extras` (and accept optional `explore_bonus`) in `roll_player_pulse`; call `can_bind_ex(..., tpl.allow_dead_other)` at `pulse.rs:195,281` and `validator.rs:405`; skip `if ev.choices.is_empty() { continue; }` in `raise_hook:351`; decide explicitly whether `pulse_realm_weight_multiplier` stacks with `realm_relevance_mult` (matching `event_engine.gd:1676`) or remove the dead method.

### RC04-P2-03: `events/effects_items.rs` artifact grade-0 underflow, `tu_vi` zero-frac `+1.0`, `build_piece` ignoring `"pool"`, & `grant_event_item` omitting `named`/`unique`
- **Sources:** `N09:P2-4`, `C03:P2-20` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/events/effects_items.rs:28-33,140-145,205-254`
- **Data Proof:** `events_budgets.json` sets `luyen_khi.artifact_grade_max = 2` (grades are `1..=4`), so `cuop_tu_chan_duong` (`grade_offset: -1`) at realm 0 should yield grade `1`, not `0`. `tu_vi_budget_amount` returns `gain.max(1.0)` when `frac == 0.0` (and omits `c_kv`). `grant_build_piece` ignores `"pool"` (`named`/`set_piece`/`cong_phap`/`diagram_manual`). `grant_event_item` leaves `named: None, unique: None` when minting a catalogue `NamedItemDef`, enabling duplicate unique relics and bypassing `db.items_by_named`.
- **Root-Cause Fix Spec:** Compute artifact grade from `lookup_budget(gd, realm, "artifact_grade_max") as i64 + off` clamped to `1..=4`; return `0.0` when `frac.abs() < 1e-9` in `tu_vi_budget_amount`; read `payload.get("pool")` in `grant_build_piece`; in `grant_event_item`, detect `data.named_items.get_by_key(&template_id)` — skip/reroll if `unique` and already in `db.items_by_named`, else populate `named: Some(n.id)` and `unique: Some(n.unique)`.

### RC04-P2-04: Event condition evaluator gaps (`part_biome`, `eval_event_logged` default scope, `missing_breakthrough_herb` main-herb/`age`/`qty`, `scan_cond_realm_min`, `secret_realm_ok`, `dao_lu_fits`)
- **Sources:** `N09:P2-5`, `H09:P2-02`, `H09:P2-03` (2 duplicates merged)
- **Location:** `v2/crates/sim-story/src/events/conditions_custom.rs:109-123,587-635,684-696`, `events/conditions.rs:156-171`, `events/gates.rs:292-305,378-395`, `events/effects_items.rs:94-99`
- **v1 / Data Proof:**
  1. `place_biome` omits `place.qi.get("part_biome")` (`event_conditions.gd:259`).
  2. `eval_event_logged` maps empty `scope` to `""` (matching any person) instead of `env.root_id` (`event_conditions.gd:310`).
  3. **Interrogation discovery:** In `items_recipes.json` + `ingest_items.rs:245-246`, breakthrough main herbs live in `ing.extra["herb"]` with `ing.usual == ""` and `min_age`/`qty`, so `missing_breakthrough_herb` (`conditions_custom.rs:587-635`) and `resolve_plan_herb` (`effects_items.rs:94-99`) BOTH completely miss main herbs AND ignore `age >= min_age` and `qty >= ing.qty`!
  4. `scan_cond_realm_min` (`conditions.rs:156-171`) zeroes `MinRealm` inside `Any` (`event_engine.gd:447-463` returns `min` across `Any` branches) and misses `Condition::Custom { cond_type: "realm_min" }`.
  5. `secret_realm_ok` (`gates.rs:378-395`) uses `.get_flag(...).is_some()` instead of `has_flag_active` (ignoring expiry & `Bool(false)`).
  6. `dao_lu_fits` (`gates.rs:292-305`) fails open when `tpl.gates.npc.mode == "cast_key"` resolves to `None`.
- **Root-Cause Fix Spec:** Check `part_biome` in `place_biome`; default empty `scope` in `eval_event_logged` to `env.root_id.as_str()`; read `ing.extra.get("herb").or(usual)` + validate `age >= min_age` and summed `qty >= ing.qty` in `missing_breakthrough_herb` and `resolve_plan_herb`; remove `if !in_any` guard and handle `Custom("realm_min")` in `scan_cond_realm_min`; use `has_flag_active` in `secret_realm_ok`; reject `matches!(tpl.gates.npc.mode.as_str(), "bound" | "cast_key")` on `None` in `dao_lu_fits`.

### RC04-P2-05: `events/effects_apply.rs` & `resolver.rs` secondary handler gaps (`npc_traits`, `sect_loyalty`, `scar`, `reveal_place`, `:empty` semantics, composite `player_only_effects`)
- **Sources:** `N09:P2-6`, `H09:P2-05`, `H09:P3-03` (2 duplicates merged)
- **Location:** `v2/crates/sim-story/src/events/effects_apply.rs:43-50,110-135,241-258,384-423`, `events/resolver.rs:256-265`
- **v1 / Data Proof:** `remove_trait` strips only flat `p.traits`, leaving `p.npc_traits` (`health`/`gained`/`personality`/`coping`) untouched (`event_resolver.gd:2496`); both `grant_trait`/`remove_trait` ignore `payload["scope"]`. `sect_loyalty` omits `s.loyalty_state` recomputation. `scar` ignores `"place_id"`; `reveal_place` ignores `"slot"`. `resolver.rs:256-260` uses `.any(|l| l.ends_with(":empty"))` instead of checking whether all promised grants came out empty, and `effects_apply.rs:45` omits composite `player_only_effects` keys (`events_budgets.json` contains `"talisman:pha_canh"`).
- **Root-Cause Fix Spec:** Clear matching trait IDs from all `p.npc_traits` buckets and resolve `payload["scope"]`; recompute `s.loyalty_state` in `sect_loyalty`; accept `"place_id"` in `scar` and `"slot"` in `reveal_place`; check composite `format!("{effect_type}:{sub}")` against `player_only_effects`; track promised vs empty grants accurately for `success_empty_text` / `failure_empty_text`.

### RC04-P2-06: `events/engine.rs` & `resolver.rs` lifecycle gaps (`ScheduleFollowup` `"npc"`/scopes, `drain_queue` `story_instance_id`, post-advance `end_status` check, unconditional `news: Some(true)`)
- **Sources:** `N09:P2-7`, `H09:P2-01`, `H09:P2-07` (2 duplicates merged)
- **Location:** `v2/crates/sim-story/src/events/resolver.rs:580-618`, `events/engine.rs:189,334,367-397`
- **Verified Root Cause:** `ScheduleFollowup` ignores `target_root == "npc"` and drops `sect`/`place`/`other2` scopes; `drain_queue` passes `""` for `story_instance_id` on story-chained follow-ups; `resolve_event_with_gd` checks `find_stage(&st_def, &event.story_stage).end_status` AFTER advancing `srec.stage` (latent bug if any stage combines `end` + `story_stage`) and unconditionally sets `news: Some(true)` ignoring `event.newsworthy`.
- **Root-Cause Fix Spec:** Match `matches!(spec.target_root.as_str(), "other" | "npc")` and copy parent story scopes onto `EventFollowupRecord`; resolve `story_instance_id` from `fu.chain_id` when draining follow-ups; skip the pre-advance `end_status` auto-close whenever `!out.advance_stages.is_empty()`; set `news: Some(event.newsworthy)`.

### RC04-P2-07: Scripted fallback-actor & persistence defects (`widow` post-death, `dao_lu` alias, `elder` ranks, `:legacy` text/suffix, `rank`/`vassal_loyalty` guards, `w_scripted_events` compat)
- **Sources:** `N09:P2-8`, `N09:P2-9` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/scripted/mod.rs:352-360,384-455,502-562,603-630`, `scripted/mutations.rs:57-66,205-218`, `scripted/extra_mutations.rs:337-363`
- **v1 Parity Proof:** `apply_widow_transition` clears `spouse_id` and removes the `dao_lu` tie on spouse death, moving the late spouse into `late_spouse`/`late_dao_lu`/`past_spouses`, so `scripted/mod.rs:502-514` can never find a surviving widow and omits `"dao_lu"` alias (`scripted_world_events.gd:374`). `"elder"` checks only 3 ranks (v1 checks 6 + member fallback). `resolve_required_actors` drops `is_legacy`, never appends `:legacy` to `fired[id]`, and never substitutes `legacy_title_*` / `{fallback_actor}` / `{original_actor}`. `mutations.rs:205-218` writes `sect_rank` when `sect_id` is empty; `extra_mutations.rs:337-363` mutates fallen sects & omits `loyalty_state`; `read_fired_map` ignores `Value::Bool(true)` and `write_fired_map` leaves stale `db.world.extras["w_scripted_events"]`.
- **Root-Cause Fix Spec:** Scan living NPCs' `late_spouse`/`late_dao_lu`/`past_spouses` matching `dead_id` for `"widow" | "spouse" | "dao_lu"`; expand `"elder"` ranks; return `is_legacy: bool` from `resolve_required_actors`, apply `legacy_title_*` + token substitution, and append `:legacy` to `fired[id]`; guard `rank` on non-empty `sect_id`; skip fallen sects & update `loyalty_state` in `apply_vassal_loyalty`; coerce `Bool(true)` in `read_fired_map` and call `db.world.extras.shift_remove(WORLD_STATE_KEY)` in `write_fired_map`.

### RC04-P2-08: `cast_life/courtship.rs` & `marriages.rs` secondary defects (`sect_a`/`sect_b` fallback, `max_year`, ghost `leader_id`, asymmetric `are_sects_at_war`, claim leak, case-sensitive `marital_status`)
- **Sources:** `N09:P2-10`, `H09:P3-04` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/cast_life/arrivals.rs:348-356`, `cast_life/courtship.rs:189-191,307-369,471-525`, `cast_life/marriages.rs:306`
- **Verified Root Cause:** `arrivals.rs` drops `sect_a`/`sect_b` fallbacks; `stage_gates_pass` never enforces `max_year`; `courtship.rs:189-191` returns `continue` without releasing prior-stage claims on late `can_pair_marry_ex` refusal; `apply_courtship_leave_sect` omits clearing `s.leader_id` when leaving actor was leader and omits `db.mark_hook_dirty(pid)`; `are_sects_at_war` only inspects `sa` (not `sb`) and ignores `status != "active"`; `tick_s8_marriages:306` compares `marital_status` case-sensitively.
- **Root-Cause Fix Spec:** Preserve `sect_a`/`sect_b` and `max_year` on `CourtshipArcDef`/`CourtshipStageRuntime`; release claims on late refusal at `courtship.rs:191`; clear `s.leader_id` + call `force_succession` / `mark_hook_dirty` in `apply_courtship_leave_sect`; check both `sa` & `sb` and `status == "active"` in `are_sects_at_war`; normalize `marital_status` with `to_ascii_lowercase()` in `marriages.rs:306`.

### RC04-P2-09: `cast_life/living_era.rs` place/region selection order & hash key divergence from v1
- **Sources:** `N09:P2-11` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/cast_life/living_era.rs:285-311`
- **v1 Parity Proof:** Verified `world_ticker.gd:2022-2023`: v1 sorts candidate places/regions lexicographically by `id` and hashes `"{seed}:era_vein:{era_idx}"`, `"{seed}:era_omen:{era_idx}"`, `"{seed}:era_omen_pl:{era_idx}"`. v2 uses numeric table order with `"vein_surge"` / `"frontier_omen"`.
- **Root-Cause Fix Spec:** Sort candidates lexicographically by `id` and match v1's exact hash keys (`era_vein`, `era_omen`, `era_omen_pl`).

### RC04-P2-10: `dialogue_voice.rs` secondary defects (expired/`false` `world_flags`, listener lookup by name, `select_greeting_line` raw `sect_id` & hardcoded `"en"`)
- **Sources:** `N10:P2-5`, `H09:P2-09` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/interaction/dialogue_voice.rs:106-119,248-256,313-345`
- **Verified Root Cause:** `world_flags` (`:248-256`) includes expired flags and `Value::Bool(false)`; listener lookup (`:106-119`) matches by `p.name` (collision risk); `select_greeting_line` (`:318-342`) passes raw `speaker.sect_id` instead of `sect.key`, hardcodes `player_name: "Fellow Cultivator"`, and hardcodes locale `"en"` (breaking Vietnamese callers in `interaction/service.rs`).
- **Root-Cause Fix Spec:** Filter `world_flags` through `has_flag_active(db, "world", &f.name, abs_season)`; add optional `listener_id: Option<PersonId>` to `BilingualLineInput`; resolve `sect.key` and pass active `locale` into `select_greeting_line` (via `select_greeting_line_ex`).

### RC04-P2-11: Interaction flag/attitude/dialogue state defects (`invoke_clan`, `haggle_flag`, `provoke` cap, `greet`/social decay, stale dialogue context, `f7_trait_conflict`, empty-cache fallback)
- **Sources:** `N10:P2-1`, `N10:P2-3` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/interaction/verb_effects.rs:510-527`, `interaction/verbs.rs:212-238,307-340,394-410`, `interaction/service.rs:286-298,368`
- **v1 / Data Proof:**
  1. `verb_effects.rs:510-516` merges `"clan_invoke_bonus"` into `"sect_intro"`, corrupting sect standing (+5) & attitude (+4 on top of JSON +8) without setting `npc.interaction_flags["clan_invoked"]`.
  2. `verb_effects.rs:517-527` writes `haggle_flag` into `event_store` instead of `npc.interaction_flags["haggled_season"] = json!(req.abs_season)`.
  3. `verbs.rs:337-339` clamps `provoke` (`-20` in JSON) down to `-10`; `:307-317` gives flat `+2` to `social` verbs (`news`, `about`, `work`) and `greet` without `0.5^n_greet` diminishing returns; `:394-410` passes pre-mutation `npc_snap`/`bond_ties` and post-greet `new_att` to dialogue.
  4. `verbs.rs` omits `f7_trait_conflict` heart-demon (`tam_ma`) cost; `service.rs:286-298` grants `+2` on empty-cache `Named` fallback and `:368` `RequestSpar` sets no `pending_spar` flag.
- **Root-Cause Fix Spec:** Split `"clan_invoke_bonus"` (set `clan_invoked` expiry only, 0 standing/extra att) and `"haggle_flag"` (`npc.interaction_flags["haggled_season"]`); exempt `"provoke"` from `att_cap`; apply `0.5^n_greet` decay on `greet` and `0` default att on `news`/`about`/`work`; re-read `npc` + `bond_ties` (passing `cur_att` on repeat greets) before rendering dialogue; port `f7_trait_conflict` `tam_ma` check and `RequestSpar` flag.

### RC04-P2-12: Interaction verb formula & item guard gaps (`give_gift` Formula B & item gifting, `trade_curio` computed rarity & exclusions, `propose_dual_cultivation` synergy/scandal, `wager_stones`)
- **Sources:** `N10:P2-2`, `H10:P2-4` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/interaction/verb_effects.rs:61-82,344-390,440-460,528-578`, `interaction/reqs.rs:357-379`
- **v1 Parity Proof:** `give_gift` ignores item IDs in `req.param` (defaulting to `10.0` stones) and uses linear `paid / 25.0` instead of Formula B (`W_r`, `greedy`, `0.5^n_gift`). `trade_curio` uses raw `it.rarity.unwrap_or(1)` (rejecting/undervaluing items with `rarity: None` derived from `tier`/template), hard-blocks natal items instead of `confirm_natal`, and omits `reserved`, `shelf_protected`, depleted `is_phu_bao` (`charges <= 0`), and planted herbs (`plot >= 0`). `grant_season_buff` ignores `synergy_value: 20.0` and `dual_cultivation_scandal_standing: -8.0`. `wager_stones` uses flat `15.0` & 50-50 hash instead of `wager_cap` and `khi_van` odds.
- **Root-Cause Fix Spec:** Implement item gifting when `req.param` parses as `ItemId` + Formula B `gift_delta`; compute effective item rarity from `rarity.or(tier)`/catalogue and enforce full v1 `_pick_curio` exclusions (with natal confirmation flag); apply dual-cultivation `synergy_value` / scandal standing delta; scale `wager_stones` by `wager_cap` and `khi_van`.

### RC04-P2-13: Overdue loan tick never enqueues `loan_collection` follow-up or logs `loan_overdue` event (and sets flag on NPC-to-NPC loans)
- **Sources:** `N10:P2-4` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/interaction/service.rs:157-186`
- **v1 Parity Proof:** `interaction_service.gd:1555-1605` schedules a `loan_collection` follow-up and logs a `loan_overdue` chronicle event on open->overdue transitions, and only marks player-debtor loans on `lender.interaction_flags["owes_loan_overdue"]`.
- **Root-Cause Fix Spec:** Guard `owes_loan_overdue` behind `debtor_is_player`, append a `loan_collection` follow-up record (`event_store.set_followup` / `w_followups`), and upsert a `loan_overdue` `EventRecord` when transitioning open->overdue.

### RC04-P2-14: `"reach"` quest stages dynamically recompute `actor.realm_index + 1` when `target_level`/`target_realm` absent (latent unsatisfiable stage)
- **Sources:** `N10:P1-4` (downgraded P1 -> P2; 0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/quests/stages.rs:376-381`, `quests/generator.rs:248-252`
- **Data Proof:** Both live `reach` templates (`qt_ordinary_cultivation_vow`, `qt_major_trial_ascent`) specify `target_level`, so no live quest currently hits the fallback. However, `convert_template` drops `target_stage`/`target_stat`/`target_value`, and any `reach` stage lacking `target_level`/`target_realm` recomputes `actor.realm_index + 1` on every check (`>=` always `false`).
- **Root-Cause Fix Spec:** Freeze concrete `target_realm = Some(applicant_realm + 1)` onto `reach` stages lacking `target_level`/`target_realm` at offer generation time (`generator.rs`), and carry `target_stage`/`target_stat` from `QuestTemplateDef`.

### RC04-P2-15: Evergreen cycle parity gaps & `open_tournament_expires` vs `open_tournament_until` key split
- **Sources:** `N10:P2-7`, `H10:P2-5`, `C03:P2-12`, `H10:P3-1` (3 duplicates merged)
- **Location:** `v2/crates/sim-story/src/evergreen/mod.rs:146-196,228,308,334,368-373`, `evergreen/state.rs:65-83,201-263`; cross-crate `sim-session/src/ticker/{helpers.rs:341,345, helpers_cycles.rs:87}`
- **v1 Parity Proof:**
  1. Verified `evergreen_world_cycles.gd:1668`: `(count % 2) == 0` -> Grand Auction, odd -> Great Sect Tournament. `evergreen/mod.rs:368` is inverted (`count.is_multiple_of(2)` -> tournament).
  2. `evergreen/mod.rs:373` & `state.rs:263` write/read `"open_tournament_expires"` while `sim-session` writes/expires `"open_tournament_until"`.
  3. Hardcodes `DynamicAgesConfig::default()`, omits `StorytellerRules.crisis_freq_mult` & `secret_realm_mult`, lacks `"demonic_incursion"` (`1.65`) variant & tournament bracket/champion rewards, passes `&ActorClaims` (never claiming promoted prodigies), writes bare `Bool(true)` into `evergreen_defense_quest_region_<rid>` instead of `{tag, kind, expires_season}`, and drops `open_tournament`/`previous_winner`/`forced_*` on v1 import.
- **Root-Cause Fix Spec:** Flip `mod.rs:368` to `!count.is_multiple_of(2)`; export shared `pub const OPEN_TOURNAMENT_UNTIL_KEY: &str = "open_tournament_until";` and use it in both `sim-story` and `sim-session`; load `DynamicAgesConfig` + Storyteller multipliers (`crisis_freq_mult`, `secret_realm_mult`); support `demonic_incursion` mode & tournament bracket/prize rewards; take `claims: &mut ActorClaims` to claim prodigies; write structured `{tag, kind, expires_season}` to defense flag.

### RC04-P2-16: `agency/config_loader.rs` & `colocation.rs` flatten per-stage arc advance rates, mortality rates, & co-location encounter weights
- **Sources:** `H10:P2-2` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/agency/config_loader.rs:54-70`, `agency/colocation.rs:79-125`
- **Data Proof:** Verified `npc_emergent_arcs.json["config"]["base_advance"] = {"1": 0.45, "2": 0.40, "3": 0.35, "4": 0.60}` and `mortality.base_fatal = {"duel": 0.12, "vendetta_ambush": 0.28, "secret_realm_trap": 0.18, "war_front": 0.15, "extreme_execution": 0.50}` (plus `realm_escape`, talisman/trait bonuses, `cast_early_buffer`). Verified `npc_agency.json` sets `coloc_encounter_chance: 0.4`, `coloc_outcome_weights: {lethal: 0.12, spar: 0.34, bond: 0.28, trade: 0.26}`. `config_loader.rs` collapses all stages to `"4"` (`0.60`) and all families to `vendetta_ambush` (`0.28`); `colocation.rs` hardcodes `0.12 / 0.08 / 0.45 / 0.80`.
- **Root-Cause Fix Spec:** Load `[f64; 4]` per-stage `base_advance`, `OrdMap<String, f64>` per-kind `base_fatal` + `realm_escape` / early-buffer tuning into `AgencyConfig`, and load `coloc_encounter_chance` + `coloc_outcome_weights` into `resolve_colocations_with_cap`.

### RC04-P2-17: `agency/ambition.rs` ignores `person.npc_traits.personality`
- **Sources:** `H10:P2-3` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/agency/ambition.rs:483,517,529,548`
- **Verified Root Cause:** All 4 trait-reading helpers iterate only `&person.traits`, skipping `person.npc_traits.personality` (unlike `story_facts::held_trait_ids`), giving typed-trait NPCs `0.0` bias and `1.0` mobility.
- **Root-Cause Fix Spec:** Replace `&person.traits` iteration in `TraitBiases::from_person`, `authored_trait_bias`, `compute_trait_bias`, and `mobility_trait_mult` with `crate::story_facts::held_trait_ids(person)` (or a zero-alloc trait iterator over `traits` + `npc_traits.personality`).

### RC04-P2-18: `downsample_annual_series` folds mixed-resolution buckets + `arcs.rs` aborts player-forced arcs & omits `"ops"` queue key
- **Sources:** `N10:P2-8` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/agency/dynamic_ages_ruins.rs:300-317`, `agency/arcs.rs:212,577`
- **v1 Parity Proof:** `dynamic_ages_engine.gd:1726-1731` verifies all 5 consecutive elements `[first..first+5]` have `resolution_years == 1` before folding. In `arcs.rs:212`, `!p.is_player` aborts god-mode player-forced arcs (`helpers_cycles.rs:170`) immediately to `FALLBACK_RESOLVED`; and `:577` scans only `"queue"`/`"items"`, missing `"ops"` checked by `verb_loans.rs:269`.
- **Root-Cause Fix Spec:** Verify `(first..first + 5).all(|i| res_arr[i].as_i64().unwrap_or(1) == 1)` in `downsample_annual_series`; include `"ops"` in `has_pending_ket_nghia_tie` (`arcs.rs:577`); reject player targets at forced-arc creation in `sim-session/helpers_cycles.rs:170` (or guard forced player arcs cleanly).

### RC04-P2-19: `succession.rs` estate-tax circulation & inheritance parity gaps
- **Sources:** `H10:P2-6` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/succession.rs:249,429-459`
- **v1 Parity Proof:** `session_succession.gd` routes excess estate tax back into the enclosing market pool/commons (`WorldMoney.settle_death`) instead of parking it permanently in `Holder::Stash("estate_tax")` outside circulation, charges the 1-season abode re-attunement fee (`abode_reattune_fee`), transfers planted herb escrow, preserves `ascension_heirlooms` pool & `pre_death_map`, and handles beast/companion inheritance.
- **Root-Cause Fix Spec:** Route `tax_excess` into the predecessor's enclosing regional market pool (falling back to `Holder::Stash("estate_tax")` only if no active market exists); add abode re-attunement flag/fee, planted-herb escrow transfer, and companion/beast ownership transfer helpers.

---

## P3 Root Causes

### RC04-P3-01: `sim-story/tests/story_engine.rs` exceeds `<= 780` LOC cap (860 LOC)
- **Sources:** `C03:P3-1` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/tests/story_engine.rs` (860 LOC)
- **Root-Cause Fix Spec:** Split `tests/story_engine.rs` into two focused integration test binaries (`story_engine_events.rs` and `story_engine_stories.rs`), each `<= 500` LOC.

### RC04-P3-02: Stack-split helpers decrement `it.qty` before validating `ItemId::from_raw(db.alloc_id("items"))`
- **Sources:** `C03:P3-4` (0 duplicates merged)
- **Location:** `v2/crates/sim-story/src/interaction/verb_effects.rs:557-566`, `v2/crates/sim-story/src/quests/stages.rs:274-285`
- **Root-Cause Fix Spec:** Allocate and validate `let Some(new_iid) = ItemId::from_raw(db.alloc_id("items")) else { return ...; };` BEFORE decrementing `it.qty` on the source stack.

### RC04-P3-03: `events/convert.rs` & `binding.rs` minor parsing gaps (`parse_frac_range`, `has_flag`/`linh_thach_min`, `move_to` place ID)
- **Sources:** `N09:P3-1`, `H09:P3-01`, `H09:P3-02` (2 duplicates merged)
- **Location:** `v2/crates/sim-story/src/events/convert.rs:521-530,733-741`, `events/binding.rs:157`
- **Root-Cause Fix Spec:** Return `(lo.min(hi), lo.max(hi))` in `parse_frac_range`; fall back to `Condition::Custom` when `has_flag` has `value == Some(false)` or `linh_thach_min` has a non-root `scope`; use `crate::data_cache::parse_place_id_any(place)` in `binding::move_to`.

### RC04-P3-04: `events/` minor hygiene & NPC-story gaps (`abs_season`, `save_queue` in loop, `on_scope_death` break, `validate_library`, `npc_capable`, `start_stories`)
- **Sources:** `H09:P3-05`, `H09:P3-06` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/events/engine.rs:137,165`, `events/housekeeping.rs:138`, `events/validator.rs:307,480`, `events/pulse.rs:432`
- **Root-Cause Fix Spec:** Delete dead `let _ = abs_season;` (`engine.rs:137`); move `save_queue` outside the `while` loop (`engine.rs:165`); evaluate all `required_living_scopes` instead of breaking early on a stage-jump (`housekeeping.rs:138`); flag negative `cooldown_seasons` & cross-pool duplicate IDs in `validate_library`; filter `s.npc_capable` for non-player roots in `raise_hook_with_engine`; process `out.start_stories` in `roll_npc_events` (filtering `npc_capable`).

### RC04-P3-05: `cast_life/` minor metadata & cleanup (`grant_traits` typed bucket, `state["arrivals"]`, `natal_sync` `is_item_equipped`/`equip_slots`)
- **Sources:** `N09:P3-2`, `N09:P3-3` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/cast_life/scenario_effects.rs:31-54`, `cast_life/arrivals.rs:462-565`, `cast_life/natal_sync.rs:84-93`
- **Root-Cause Fix Spec:** Mirror granted scenario traits into `p.npc_traits.gained` (`expires: -1, authored: true`); record `state["arrivals"][cast_key] = {year, season, person_id}` on timed spawn; replace inline match in `natal_sync.rs:84-93` with a direct call to `is_item_equipped`, extending `is_item_equipped` to also check `person.equip_slots`.

### RC04-P3-06: `evergreen/state.rs` defensive per-field load & v1-compatible flat save layout
- **Sources:** `N10:P3-1`, `H10:P3-2` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/evergreen/state.rs:51,60,91`
- **Root-Cause Fix Spec:** Parse each `EvergreenState` field individually (`next_years`, `counts`, `active_cycles`, `last_champion_id`, `active_prodigy_ids`, `prodigy_expires_season`) so one unexpected field type never resets unrelated cycle state; write flat top-level keys (or dual-write `"cycles"` alongside `"state"`) for round-trip compatibility.

### RC04-P3-07: `quests/` & `interaction/` minor cleanup (ended wars in `has_war`, dead overwrite in `set_flag`, `on_item_crafted` ordering, generic `rumor_leads`, `submit_deliver` guard)
- **Sources:** `N10:P3-2`, `H10:P3-3` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/quests/generator.rs:413-415`, `interaction/verb_effects.rs:365-372`, `quests/stages.rs:574-580`, `quests/board.rs:180-194`
- **Root-Cause Fix Spec:** Filter out `status` in `"ended"|"peace"|"closed"|"resolved"` in `generator.rs:413-415`; simplify `set_flag` (`verb_effects.rs:365-372`) to a single `if f == "clan_invoked" { json!(exp) } else { Value::Bool(true) }` insert; add explicit `cur >= total` guard in `submit_deliver`; populate `rumor_leads` from regional `major` quest contacts when available; stamp `quest_craft_claimed_by` only on successful stage advance (co-fixed in `RC04-P1-25`).

### RC04-P3-08: `agency/dynamic_ages` GP metadata schema (`gp_exit_season`, `ranked`/`rank1_id`/`history`) & unused-binding hygiene
- **Sources:** `N10:P3-3`, `H10:P3-4` (1 duplicate merged)
- **Location:** `v2/crates/sim-story/src/agency/dynamic_ages.rs:433-444,540-555`, `agency/dynamic_ages_score.rs:148`, `agency/dynamic_ages_telemetry.rs:233`
- **Root-Cause Fix Spec:** Populate v1 `great_powers` keys (`ranked`, `rank1_id`, `rank1_tenure_years`, `overext_tenure_years`, `gp_exit_season`, `history`) during Spring GP pass; remove dead `let _ = ARCHETYPE_IDS;` (`dynamic_ages_score.rs:148`) and unused `age_years` parameter (`dynamic_ages_telemetry.rs:233`).

---

## Cross-Crate Handoffs

Items rooted in `sim-story` that require coordinated edits in sibling crates (plus `R4_C03` `sim-session` findings touching `sim-story` boundaries):

1. **`sim-rules` (`v2/crates/sim-rules/src/text/bilingual.rs`) — for `RC04-P0-05`:** Split `DialogueExtras.target_cast_key` into `spouse_cast_key: &'a str` (used at `:367-368` for `"{result}_married:{spouse_cast_key}"`) and `target_cast_key: &'a str` (optional gossip filter at `:416`).
2. **`sim-session` / host bootstrap — for `RC04-P0-05`:** Call `sim_story::data_cache::load_and_install_dialogue_overlays(asset_source)` once on `GameData`/host initialization so `l10n/{en,zh_CN}/npc_dialogue_lines.json` overlays load.
3. **`sim-session` combat victory hooks — for `RC04-P0-08`:** Invoke `sim_story::quests::on_defeat_npc(db, player_pid, defeated_pid)` on every player duel/combat victory path.
4. **`sim-session` succession & Karma (`worldgen.rs:247`, `actions/story_life.rs:251,268-277`, `ticker/helpers.rs:580-608`) — for `RC04-P0-09` & `C03:P0-4`:** Preserve irreversible `"sandbox"` latch (`if ctx.session.playthrough_mode != "sandbox"`), align `"continue"`/`"mortal"` mode, write `ctx.session.start_realm_this_life = heir_realm` + `heir_baselines["start_realm"]`, and pass `meta_codex.known_per_karma` (`6`) + `fresh_bonus` instead of hardcoded `10`/`0`.
5. **`sim-session` quest commands (`actions/story.rs:151,451-452`) — for `RC04-P1-28`:** Pass `Some(&live.template_id)` into `on_event_resolved` and gate `"mission"` quest progression behind season-spending `TurnVerb::Mission` / `abs_season` stamp.
6. **`sim-session` event chaining (`actions/story.rs:224-226`, `C03:P2-13`):** Call `sim_story::events::pulse::store_pending_event(ctx.db, &next_live)` alongside `ctx.session.pending_event = ...` on chained story stage advances.
7. **`sim-session` tournament key (`ticker/helpers.rs:341,345`, `helpers_cycles.rs:87`) — for `RC04-P2-15`:** Import shared `sim_story::evergreen::OPEN_TOURNAMENT_UNTIL_KEY` so both crates read/write the same `"open_tournament_until"` ledger key.
8. **`sim-session` ticker telemetry (`ticker/mod.rs:467,521`, `C03:P2-18`):** Pass real `S3` war casualties (`war_deaths`) into `S10b_dynamic_ages::collect_season_stats_and_ht_falls` instead of hardcoded `0`, and pass loaded `DynamicAgesConfig` (`RC04-P1-35`).
9. **`sim-session` ascension / unseal callbacks (`ResolveOutcome`) — for `RC04-P1-09`:** Consume `pending_ascension` and `pending_unseal` signals returned from `EventEngine::resolve_event_with_gd`.
10. **`sim-world` (`ties/ties_pin.rs` & `provinces/great_projects_sim.rs`) — for `RC04-P1-06` & `RC04-P1-19`:** Expose/reuse atomic `pin_dao_lu` check & canonical stage-0 `GreatProjectRecord` constructor so `sim-story` never drifts from `sim-world` invariants.

---

## Rejected False Positives

**Whole Raw Findings Rejected:** `0` (`FALSE_POSITIVES=0`). Every raw finding across all 5 audit reports pointed to a real defect in code or data, though 3 sub-claims and 1 checklist verdict were **refuted** by direct code/data/oracle interrogation:

1. **Refuted Sub-Claim in `N09:P1-7` (`events/materialize.rs:226-258` vs `events/convert.rs:326-341`):** `N09:P1-7` claimed `materialize.rs` ignores fixed-amount negative `linh_thach` in `always` (letting 0-stone players pick paid choices for free). **Refuted:** `convert_choice` (`events/convert.rs:326-341`) ALREADY extracts the first fixed-amount negative `linh_thach` in `always` into `ch.stone_cost` and removes it from `always` (and live JSON has `0` choices with >1 fixed negative `linh_thach`). The remaining parts of `N09:P1-7` (`linh_thach_loss_max`, dropped `sect`/`source` payee routing, `free_exit_choice`, `c_kv`) remain real (`RC04-P1-07`).
2. **Refuted Sub-Claim in `N09:P1-13` (`cast_life/scenarios.rs:475-476` "0-indexed `continent_id` off-by-one"):** `N09:P1-13` claimed `sc.regions` is 0-indexed `continent_id` causing an off-by-one mismatch against 1-indexed `"r1"..="rN"`. **Refuted:** Live `assets/data/cast_life_events.json` `scenario.regions` values are **1-indexed `[1..=20]`**, `assets/data/world_continent.json` regions are **1-indexed `1..=20`**, and `worldgen_topo.rs:245-256` creates `r1..r20` with `continent_id = 1..=20`. Matching `reg.continent_id` is still cleaner for imported v1 saves, but there is no off-by-one on v2 worlds (`RC04-P1-14`).
3. **Refuted Severity in `N10:P1-4` (`quests/stages.rs:376-381` `"reach"` stages):** Verified live `assets/data/quest_templates.json` has only 2 `reach` templates (`qt_ordinary_cultivation_vow`, `qt_major_trial_ascent`), BOTH specifying `target_level` (`5` and `8`). Downgraded from P1 to latent P2 (`RC04-P2-14`).
4. **Refuted Clean Verdict in `H10` Checklist #11 ("Evergreen v1 load: PASS — reads `cycles.<cid>.{next_year, count}`"):** Verified directly in `my-game-oracle/src/.../evergreen_world_cycles.gd:477,507,771,1016` that v1 writes `last_year` and NEVER writes `next_year`. `evergreen/state.rs`'s doc comment and `H10`'s checklist both hallucinated `next_year`; confirmed real **P0** (`RC04-P0-12`).

---

## Raw-Input Traceability Matrix (All 122 Findings Accounted For)

| Source | Raw IDs -> Consolidated RC04 ID |
|---|---|
| `R4_N09` (36) | `P0-1`→`P0-02`, `P0-2`→`P0-03`; `P1-1`→`P1-01`, `P1-2`→`P1-03`, `P1-3`→`P1-04`, `P1-4`→`P1-05`, `P1-5`→`P1-02`, `P1-6`→`P1-06`, `P1-7`→`P1-07`, `P1-8`→`P1-08`, `P1-9`→`P1-09`, `P1-10`→`P1-10`, `P1-11`→`P1-11`, `P1-12`→`P1-13`, `P1-13`→`P1-14`, `P1-14`→`P1-15`, `P1-15`→`P1-16`, `P1-16`→`P1-17`, `P1-17`→`P1-18`, `P1-18`→`P1-19`, `P1-19`→`P1-20`, `P1-20`→`P1-21`; `P2-1`→`P1-12`, `P2-2`→`P2-01`, `P2-3`→`P2-02`, `P2-4`→`P2-03`, `P2-5`→`P2-04`, `P2-6`→`P2-05`, `P2-7`→`P2-06`, `P2-8`→`P2-07`, `P2-9`→`P2-07`, `P2-10`→`P2-08`, `P2-11`→`P2-09`; `P3-1`→`P3-03`, `P3-2`→`P3-05`, `P3-3`→`P3-05` |
| `R4_H09` (22) | `P1-01`→`P0-05`, `P1-02`→`P1-04`, `P1-03`→`P1-06`, `P1-04`→`P1-12`, `P1-05`→`P1-02`, `P1-06`→`P1-07`, `P1-07`→`P1-01`; `P2-01`→`P2-06`, `P2-02`→`P2-04`, `P2-03`→`P2-04`, `P2-04`→`P2-02`, `P2-05`→`P2-05`, `P2-06`→`P1-16`, `P2-07`→`P2-06`, `P2-08`→`P2-01`, `P2-09`→`P2-10`; `P3-01`→`P3-03`, `P3-02`→`P3-03`, `P3-03`→`P2-05`, `P3-04`→`P2-08`, `P3-05`→`P3-04`, `P3-06`→`P3-04` |
| `R4_N10` (34) | `P0-1`→`P0-01`, `P0-2`→`P0-05`, `P0-3`→`P0-06`, `P0-4`→`P0-07`, `P0-5`→`P0-09`, `P0-6`→`P0-10`, `P0-7`→`P0-12`; `P1-1`→`P1-22`, `P1-2`→`P1-23`, `P1-3`→`P1-25`, `P1-4`→`P2-14`, `P1-5`→`P1-26`, `P1-6`→`P1-27`, `P1-7`→`P1-29`, `P1-8`→`P1-30`, `P1-9`→`P1-31`, `P1-10`→`P1-32`, `P1-11`→`P0-13`, `P1-12`→`P1-33`, `P1-13`→`P1-34`, `P1-14`→`P1-35`, `P1-15`→`P1-36`, `P1-16`→`P0-11`; `P2-1`→`P2-11`, `P2-2`→`P2-12`, `P2-3`→`P2-11`, `P2-4`→`P2-13`, `P2-5`→`P2-10`, `P2-6`→`P1-24`, `P2-7`→`P2-15`, `P2-8`→`P2-18`; `P3-1`→`P3-06`, `P3-2`→`P3-07`, `P3-3`→`P3-08` |
| `R4_H10` (21) | `P0-1`→`P0-08`, `P0-2`→`P0-09`, `P0-3`→`P0-11`; `P1-1`→`P1-35`, `P1-2`→`P1-23`, `P1-3`→`P1-31`, `P1-4`→`P1-30`, `P1-5`→`P1-06`, `P1-6`→`P1-26`, `P1-7`→`P1-24`, `P1-8`→`P1-27`; `P2-1`→`P1-33`, `P2-2`→`P2-16`, `P2-3`→`P2-17`, `P2-4`→`P2-12`, `P2-5`→`P2-15`, `P2-6`→`P2-19`; `P3-1`→`P2-15`, `P3-2`→`P3-06`, `P3-3`→`P3-07`, `P3-4`→`P3-08` |
| `R4_C03` (9) | `P0-2`→`P0-04`; `P1-8`→`P1-28`, `P1-11`→`P0-09`, `P1-17`→`P1-26`; `P2-12`→`P2-15`, `P2-17`→`P1-26`, `P2-20`→`P2-03`; `P3-1`→`P3-01`, `P3-4`→`P3-02` |
