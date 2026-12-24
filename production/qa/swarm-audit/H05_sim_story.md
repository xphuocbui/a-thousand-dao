# H05 — Regression Hunter Audit: `sim-story`, `sim-rules/src/text`, `sim-session` Story Actions & Views

**Audit Date:** 2026-12-24  
**Auditor Role:** Read-Only Regression Hunter (`H05`)  
**Repo HEAD:** `57d19570b` (`feat(v2): Wave 7 deep sim/data/audio/VFX/UI parity remediation checkpoint`)  
**Oracle (READ-ONLY):** `C:\Users\xphuo\IdeaProjects\my-game-oracle\src\`  
**Scope:**
- `v2/crates/sim-story/**`
- `v2/crates/sim-rules/src/text/**`
- `v2/crates/sim-session/src/actions/story.rs`
- `v2/crates/sim-session/src/views/story.rs`
- Cross-checked call-site seams (read-only): `v2/crates/sim-session/src/ticker/mod.rs`, `v2/crates/sim-session/src/ticker/helpers.rs`, `v2/crates/sim-session/src/views/lifecycle.rs`, `v2/crates/sim-session/src/actions/world_misc.rs`, `v2/crates/sim-world/src/ties/{tie_tick,ties_ops,mod}.rs`, `v2/crates/sim-data/src/{ingest_story,ingest_social,defs_story,l10n}.rs`, and live `assets/data/**/*.json`.

**Status Summary:**
- **Clippy (`-p sim-story --all-targets -- -D warnings`):** **0 errors / 0 warnings inside `sim-story`** at HEAD `57d19570b` (see §1).
- **Critical (P0):** **9** silent total-failure / data-corruption / gameplay-breaking bugs.
- **High (P1):** **10** major parity / incomplete-execution gaps across events, scripted, cast_life, quests, interactions, bilingual dialogue, travel, dynamic ages, evergreen, and wiki.
- **Medium (P2):** **7** hygiene, raw-key prose, metadata-drop, and test-isolation gaps.

---

## 1. Clippy Audit (`cargo clippy --manifest-path v2/Cargo.toml -p sim-story --all-targets -- -D warnings`)

**Observed Result on HEAD `57d19570b`:** **EXIT CODE `0` — 0 clippy errors in `sim-story`.**

The 9 previously reported `sim-story` clippy errors are **no longer present** on HEAD `57d19570b` (consistent with the Wave 7 remediation commit touching 32 files / +5,846 lines in this scope, and zero `#[allow(clippy::...)]` suppressions exist anywhere under `v2/crates/sim-story/src/**` or `v2/crates/sim-story/tests/**`).

Only the following **non-`sim-story` workspace/upstream warnings** were emitted (none caused `-D warnings` to fail under `--no-deps` or full check):

| # | Severity | File:Line | Diagnostic | Clean Fix Plan |
|---|---|---|---|---|
| C1 | P2 | `v2/Cargo.toml:29` | `warning: unused workspace dependency 'rustc-hash'` (`rustc-hash = "=2.1.5"`) | Remove `rustc-hash` from `[workspace.dependencies]` (or add it to the crate that intends to use it). |
| C2 | P2 | `v2/Cargo.toml:36` | `warning: unused workspace dependency 'smallvec'` (`smallvec = "=1.16.7"`) | Remove `smallvec` from `[workspace.dependencies]` (or consume it explicitly). |
| C3 | P2 | `sim-api` (during `-p sim-rules -p sim-session`) | `warning: failed to parse serde attribute` (`alias = "map_lens"`, `transparent`) emitted by `ts-rs` | Out of `sim-story` scope; adjust `#[ts(...)]` overrides on the offending `sim-api` DTOs. |

> **Note on PowerShell stderr:** Running `cargo clippy ... 2>&1 | Out-String` in Windows PowerShell 5.1 returns `$LASTEXITCODE=1` wrapper noise solely because Cargo writes `warning:`/`Checking` lines to stderr (`NativeCommandError`). Invoking `cargo clippy --manifest-path v2/Cargo.toml -p sim-story --all-targets -- -D warnings` with separated stdout/stderr confirmed **`EXIT_STORY=0`** (and `EXIT_RULES_SESSION=0` for `sim-rules` + `sim-session`). No `file:line` clippy errors currently exist in `sim-story`.

---

## 2. P0 — Critical Silent Failures & Data-Corruption Bugs

### P0-1: ALL 10 `enqueue_tie_op` call sites in `sim-story` are 100% silently dropped by `S8b_ties`
- **Severity:** **P0** (breaks every Dao Lu oath, sworn brotherhood, master-disciple bond, enmity, scripted tie, courtship bond, marriage tie, scenario tie, event tie, and co-location bond!)
- **Proof (`sim-world` parser):** `v2/crates/sim-world/src/ties/tie_tick.rs:640-709` (`parse_tie_op`) accepts **only** `kind`/`op` values `"death"`, `"betrayal"`, `"end"`, `"repay"`, `"notability"`, `"soft"`, `"debt"`, `"pinned"` and silently returns `None` (`_ => None` at line 708) for everything else. It also reads `"sk"` and `"delta"` (not `"s"`).
- **Proof (ALL 10 broken call sites in `sim-story`):**
  1. `v2/crates/sim-story/src/events/resolver.rs:493` (from `events/convert.rs:486-499`) — enqueues `"pin_ket_nghia"` or `format!("soft_{kind}")` (`"soft_friend"`, `"soft_rival"`, `"soft_enmity"`, `"soft_debt"`) with payload `{"s": strength, "season": abs_season}`.
  2. `v2/crates/sim-story/src/events/resolver.rs:585` — enqueues `"pin_dao_lu"` with `{"pk": "dao_lu", "season": abs_season}`.
  3. `v2/crates/sim-story/src/interaction/service.rs:307` — enqueues `"pin_ket_nghia"` with `{"pk": "ket_nghia", "season": abs_season}`.
  4. `v2/crates/sim-story/src/interaction/verbs.rs:363` — enqueues `"pin_dao_lu"`, `"pin_ket_nghia"`, `"pin_su_do"`, or `"soft_friend"`.
  5. `v2/crates/sim-story/src/interaction/verbs.rs:385` — enqueues `"soft_enmity"` with `{"s": strength, "season": abs_season}`.
  6. `v2/crates/sim-story/src/scripted/mutations.rs:400` — enqueues `"pin_dao_lu"`, `"pin_ket_nghia"`, `"pin_su_do"`, or `format!("soft_{other}")` with `{"s": delta, "season": abs_season}`.
  7. `v2/crates/sim-story/src/cast_life/arrivals.rs:325` — enqueues `"pin_dao_lu"`.
  8. `v2/crates/sim-story/src/cast_life/marriages.rs:127` — enqueues `"pin_dao_lu"`.
  9. `v2/crates/sim-story/src/cast_life/scenarios.rs:290` — enqueues `"pin_dao_lu"` or `format!("soft_{kind}")` with `{"s": delta, "season": abs_season}`.
  10. `v2/crates/sim-story/src/agency/colocation.rs:143` — enqueues `"soft_bond"` with `{"s": 10, "season": abs_season}`.
- **Fix:** Normalize all 10 call sites to the exact `parse_tie_op` wire format:
  - Pinned bonds: `op = "pinned"`, `payload = {"a": a_str, "b": b_str, "pk": "dao_lu"|"ket_nghia"|"su_do"|"companion", "allow_taboo": false}`.
  - Soft ties: `op = "soft"`, `payload = {"holder": a_str, "other": b_str, "sk": "friend"|"rival"|"enmity", "delta": strength, "cause": {"kind": ...}}` (map `"bond"` -> `"friend"`).
  - Debts: `op = "debt"`, `payload = {"debtor": ..., "creditor": ..., "delta": strength, "cause": {"kind": ...}}`.
  - Keep `agency/arcs.rs:425` checking `pk == "ket_nghia"` (works seamlessly once `"op": "pinned"` is used). Add a round-trip unit test that runs `enqueue_tie_op` -> `run_s8b_ties` and asserts the `TieRecord` actually exists in `db.ties`.

---

### P0-2: Live `WorldTicker` disables ALL 154 `cast_life_events.json` scenarios and `max_courtships_per_season`
- **Severity:** **P0** (100% of `cast_life_events.json` autonomous scenarios are dead in production!)
- **Proof:**
  - `v2/crates/sim-session/src/ticker/mod.rs:124-130` populates non-empty `rt.cached_cast_arrivals` (16 entries) and `rt.cached_cast_courtships` (12 entries).
  - `v2/crates/sim-session/src/ticker/mod.rs:537-543` calls `tick_s8_cast_life(db, &rt.cached_cast_arrivals, &rt.cached_cast_courtships, &mut rt.claims, ctx)`.
  - `v2/crates/sim-story/src/cast_life/arrivals.rs:170-185`: `if arrivals.is_empty() && courtships.is_empty()` is **`false`** when the ticker passes the cached slices, so execution falls through to line 184:
    `run_cast_life(db, arrivals, courtships, None, claims, ctx)` — passing **`raw_cast_life = None`**!
  - Because `raw_cast_life` is `None`, `arrivals.rs:348` (`if let Some(cl) = raw_cast_life { tick_scenarios(...) }`) is **never executed** during live gameplay, and `max_courtships_per_season` falls back to hardcoded `2` (`arrivals.rs:281`).
- **Fix:** Pass `gd.map(|g| &g.cast_life_events)` (or call `tick_s8_cast_life_from_gd` / pass cached `Arc<CachedStoryData>`) from `ticker/mod.rs:537`, or fall back to `get_cached_story_data().map(|c| &c.cast_life)` whenever `raw_cast_life` is `None`. Add a live ticker test verifying at least one `cast_life_scenario` event fires with populated `GameData`.

---

### P0-3: `world_scripted_events.json` (256 events) mutation schema mismatches cause silent no-ops and global world corruption
- **Severity:** **P0** (corrupts all place densities globally; silently drops wars, peace, vassal loyalty, market shocks, and sect attitudes!)
- **Live JSON proof vs `v2/crates/sim-story/src/scripted/mutations.rs` & v1 `scripted_world_events.gd`:**

| Mutation Key (corpus count) | Live JSON Shape in `assets/data/world_scripted_events.json` | Actual v2 Code & Defect | v1 Oracle Reference |
|---|---|---|---|
| `region_qi_shift` (**174**) | **Array:** `[{"region_id": 4, "d_density": 0.11, "push": {"moc": 12.0}, "max_places": 6, "cause": "..."}]` | `mutations.rs:290-300` reads `.get("mult")` and `.get("region_id")` directly on the JSON **Array** -> both `None` -> defaults to `mult = 1.1` and `reg_cid = None` -> **multiplies every place in the entire world by `1.1x` density!** | `scripted_world_events.gd:1456-1512`: iterates array, filters by `region_id`, sorts top `max_places`, calls `MapChange.scar(d_density, push)`. |
| `market_shock` (**296**) | **Array:** `[{"sect": "thien_xu", "good_kind": "talisman", "delta": 0.14, "duration_seasons": 4}, ...]` | `mutations.rs:228-243` calls `s_val.as_object_mut()` on a **JSON Array** (silent no-op) and pushes the entire array as one nested element into `w_market_shocks.items` with **no `expires_season`**. | `scripted_world_events.gd:1116` (`_apply_market_shocks`): iterates array, resolves market from `sect`, applies bounded shock + duration. |
| `sect_relations` (**251**) | **Array:** `[{"a": "thien_xu", "b": "lac_ha", "delta": 10}, ...]` | `mutations.rs:404-436` reads `state`/`relation` (absent!) and defaults to `"pact"` — **completely ignoring `delta`**, turning every attitude shift into a `"pact"` string! | `scripted_world_events.gd:1007-1031`: reads `delta`, clamps `sect.attitude[other_id]` symmetrically in `[-100, 100]`. |
| `sect_war_start` (**10**) | **Array:** `[{"attacker": "lac_ha", "defender": "thinh_vu", "goal_kind": "border_clash", "place": 207}]` | `mutations.rs:253-273` calls `.get("a")` / `.get("b")` directly on a **JSON Array** with wrong keys -> **100% silent no-op.** | `scripted_world_events.gd:1195` (`_apply_sect_war_start`): iterates array, reads `attacker`, `defender`, `goal_kind`, `place`. |
| `sect_war_end` (**14**) | **Array:** `[{"a": "thien_xu", "b": "phuong_minh"}, ...]` | `mutations.rs:274-289` calls `.get("a")` / `.get("b")` directly on a **JSON Array** -> **100% silent no-op.** | `scripted_world_events.gd:1221` (`_apply_sect_war_end`): iterates array, removes matching wars and updates pair relation. |
| `vassal_loyalty` (**153**) | **Array:** `[{"delta": -6, "vassal": "thien_bao"}, ...]` | `mutations.rs:301-309` calls `.and_then(Value::as_f64)` on a **JSON Array** -> **100% silent no-op.** | `scripted_world_events.gd:1342` (`_apply_vassal_loyalty`): iterates array, resolves `vassal` sect, applies `delta`. |
| `home` (**38**) | Integer place canonical ID: `2, 3, 5, 20, 42, 50, 209, 214, 558, 1393` | `mutations.rs:209-218` searches `pl.continent_id == Some(home_cid as i64)` instead of place ID (`l{cid}` / `place_by_cid`) -> teleports cast members to random/wrong places or drops move! | `scripted_world_events.gd:809,1653`: resolves via `place_by_cid[int(home_val)]`. |

- **Fix:** Parse every array-typed mutation (`region_qi_shift`, `market_shock`, `sect_relations`, `sect_war_start`, `sect_war_end`, `vassal_loyalty`) by iterating `Value::as_array()` (handling single-object fallback cleanly); match `attacker`/`defender` + `goal_kind`/`place` on `sect_war_start`; apply symmetric `attitude` `delta` in `[-100, 100]` on `sect_relations`; apply `d_density` + `push` + `max_places` scoped to `region_id` on `region_qi_shift`; resolve `home` via `PlaceId` (`l{home_cid}`) / `place_by_cid` (never `continent_id`). Add a corpus test running `apply_branch_mutations` over real entries of `world_scripted_events.json`.

---

### P0-4: `build_relationships` reads wrong `TieRecord` fields, miscounts pins, and hardcodes wrong cap semantics
- **Severity:** **P0** (Relationships UI shows `affinity: 0.0`, `feud_score: 0.0`, `debt_lt: 0.0` for EVERY real tie in the game!)
- **Proof (`v2/crates/sim-session/src/views/story.rs:131-248` vs `ties_ops.rs:274-305`, `tie_tick.rs:519`, `ties.gd:8-11`, `npc_relationships.json`):**
  - `views/story.rs:202-206`: reads `tie.soft.get("affinity").or_else("score")` — actual schema in `TieRecord.soft` (`ties_ops.rs:284`, `tie_tick.rs:519`) is `{"kind": "friend"|"rival"|"enmity", "s": <0..10000>, "set": <season>, "cause": ...}` (or `dir.<holder>.s` for enmity per `ties.gd:9`). Result: **always `0.0`**.
  - `views/story.rs:208-212`: reads `tie.feud.get("score").or_else("intensity")` — actual schema (`ties.gd:8`, `ties_ops.rs:280`) is `{"<holder_id>": {"inherited", "generation", "cause"}}`. Result: **always `0.0`**.
  - `views/story.rs:214-218`: reads `tie.debt.get("amount").or_else("lt")` — actual schema (`ties_ops.rs:291`) is `{"debtor": "<pid>", "s": <0..10000>, "set": <season>, "cause": ...}`. Result: **always `0.0`**.
  - `views/story.rs:159`: `let pinned = tie.pin.is_some();` counts empty `{}` or all-`false` pin maps as pinned.
  - `views/story.rs:140-141, 238-240`: hardcodes `pinned_cap: 6, soft_cap: 16` for every actor. Per `assets/data/npc_relationships.json` (`cap_ordinary: 6, cap_notable: 16`) and `ties_ops.rs:64-65`, those numbers are **ordinary vs notable total caps**, not `pinned_cap` vs `soft_cap`!
- **Fix:** Compute real values using `sim_world::ties::{soft_s, debt_s, tie_value, enmity_value, notable, soft_limit}`; check pin non-emptiness (`m.values().any(|v| !matches!(v, Value::Bool(false) | Value::Null))`); set cap from `TiesConfig` (`cap_notable` vs `cap_ordinary` depending on `notable(db, pid)`).

---

### P0-5: `build_quests_state` always reports `stage: "0"` and `reward_lt: 0.0`
- **Severity:** **P0** (Quests window never reflects progress or board reward!)
- **Proof:**
  - `v2/crates/sim-session/src/views/story.rs:34-38` reads `rec.fields.get("stage").and_then(Value::as_str).unwrap_or("0")`.
  - `v2/crates/sim-story/src/quests/service.rs:167` & `225` store `"stage"` as **`Value::Number`** (`Value::Number(0.into())`, `Value::Number(u64::from(next).into())`). `Value::as_str()` always returns `None` -> **`stage` is always `"0"`**.
  - `v2/crates/sim-session/src/views/story.rs:62` reads `slot.get("reward_lt").and_then(Value::as_f64).unwrap_or(0.0)`.
  - `v2/crates/sim-story/src/quests/generator.rs:88` serializes `QuestOffer.reward_stones` (JSON key **`"reward_stones"`**, NOT `"reward_lt"`). Result: **`reward_lt` is always `0.0`**.
- **Fix:** Format numeric or string `"stage"` (`as_u64().map(|n| n.to_string()).or_else(|| as_str().map(str::to_owned))`), and read `slot.get("reward_stones").or_else(|| slot.get("reward_lt"))`.

---

### P0-6: `pending_event` / `pending_mercy` / `pending_perk_offer` DTO mismatch causes EVERY choice on chained events to resolve choice `0`
- **Severity:** **P0** (breaks player choice agency in every multi-stage story event, mercy prompt, and perk offer!)
- **Proof:**
  - `v2/crates/sim-session/src/actions/story.rs:169` writes serialized `LiveEvent` (`template_id`, `choices: [EventChoice { label, ... }]` — **no `"id"` field on event or choices**) into `session.pending_event`.
  - `v2/crates/sim-session/src/views/lifecycle.rs:489-515` reads `ev_obj.get("id")` (falls back to `"pending"`) and `choice.get("id")` (falls back to **`"c0"`, `"c1"`, `"c2"`, ...**).
  - When the UI sends `"c1"` / `"c2"` / `"c3"` back to `resolve_event_choice_cmd`, `actions/story.rs:273-292` (`match_choice_index`) checks:
    1. `choice_id.parse::<usize>()` (`"c1"` -> `Err`)
    2. `choice_id.strip_prefix("choice_")` (`"c1"` -> `None`)
    3. `c.label.eq_ignore_ascii_case("c1")` (`false`)
    4. **Falls through to `return 0;`!** Every single choice click silently executes **choice `0`**!
  - Same mismatch on mercy (`actions/story.rs:90` writes `MercyChoice { reason, cost_stones, root_id, npc_id }`; `views/lifecycle.rs:535-541` reads `fight_id`, `opponent_id`, `opponent_name` -> always shows `"fight_0"`, `""`, `"Defeated Foe"`).
  - Same mismatch on perks (`actions/story.rs:95` pushes `PerkOffer { offer_id, options: Vec<String>, root_id }`; `views/lifecycle.rs:549-560` reads each element as `{ id, title, rarity, summary }` -> always shows `"perk_0"`, `"Destiny Perk 1"`, `"common"`, `""`).
- **Fix:** Support `strip_prefix('c')` (and `choice_id` matching `"template_id"`) in `match_choice_index`; serialize a unified pending payload schema (or read `template_id`, `label`, `npc_id`, `reason`, and unpack `PerkOffer.options` against `GameData` perk definitions in `views/lifecycle.rs`).

---

### P0-7: Condition engine breaks ALL `player_has_way` (704), `sect_rank_min` (18), `attitude_min` (8), `person_alive` (59), and defaults 11 authored condition types to `true`
- **Severity:** **P0** (invalidates gating across `events_stories`, `events_hooks`, and `events_templates`!)
- **Live JSON proof vs `sim-story/src/events/{conditions,convert,stories}.rs`:**
  1. **`player_has_way` (704 occurrences: 330 story, 348 hook, 26 template):** JSON uses `{"type": "player_has_way", "category": "arms"}` or `{"type": "player_has_way", "way_id": "am"}`. `conditions.rs:311-325` only reads `payload.get("way").or_else(|| payload.get("value"))` -> empty string `""` -> **ALWAYS `false`!**
  2. **`sect_rank_min` (18 occurrences: 14 story, 4 hook):** JSON uses string rank `{"type": "sect_rank_min", "value": "noi_mon"}`. `conditions.rs:172-180` calls `.and_then(Value::as_u64).unwrap_or(0)` -> **ALWAYS evaluates `>= 0` (ALWAYS `true`!)**.
  3. **`attitude_min` (8 occurrences in hooks):** `stories.rs:485` (`build_env`) **hardcodes `attitude: 0`** instead of reading counterpart attitude from `db.people`. All `attitude_min` checks test `0 >= value`.
  4. **`person_alive` (59 occurrences: 6 story, 53 hook):** JSON uses `{"type": "person_alive", "cast_key": "sam_man_dang", "value": true}`. `convert.rs:382` discards `cast_key` and `value` and emits `Condition::OtherAlive`.
  5. **11 unhandled condition types fall through to `_ => true` (`conditions.rs:337`):**
     - `player_can_glimpse_way` (**320** total: 13 story, 305 hook, 1 template, 1 cultivation)
     - `has_event_hook` (**108** hook)
     - `npc_has_scripted_dao` (**69** story)
     - `place_owner` (**47** hook)
     - `biome` (**10** hook)
     - `travel_mode` (**6** hook)
     - `at_bottleneck` (**4** template)
     - `tam_ma_min` (**4** template)
     - `has_want` (**2** hook)
     - `has_secret` (**2** hook)
     - `needs_breakthrough_herb` (**1** template)
- **Fix:** Implement `player_has_way` for both `"way_id"` and `"category"`; parse string ranks in `sect_rank_min` via `rank_order(s)` (matching `sim_world::sects::members::rank_order`); populate real `attitude` in `build_env`; preserve `cast_key` + `value` in a `Condition::Custom` or dedicated `PersonAlive` variant; implement the 11 missing condition arms and change unknown conditions to fail-closed (or log validation warnings in `validate_library`).

---

### P0-8: `succeed_life_cmd` completely omits Karma spend, estate tax, purse caps, heirloom/misc caps, eligibility validation, and predecessor cleanup
- **Severity:** **P0** (breaks core Continue-mode economy, balance, and lineage integrity!)
- **Proof (`v2/crates/sim-session/src/actions/story.rs:611-756` vs v1 `session_succession.gd:767-905, 1422-1666`):**
  - **No Karma spend or affordability check:** `session_succession.gd:787-796` calls `KarmicRules.validate_spend(...)` and deducts Karma. `actions/story.rs:692` *adds* Karma (`prev_realm * 5 + 5`) during succession instead of crediting Karma on `end_life` and spending it on `succeed_life`!
  - **No estate tax or purse cap:** `actions/story.rs:704` calls `ctx.db.ledger.migrate_player(old_pid, Some(new_pid))`, handing over **100%** of stones. v1 (`session_succession.gd:1451-1467`) applies `estate_tax_rate = 0.50` and caps by `heir_purse_cap_by_realm = [200, 1200, 10000, 80000, 300000]`.
  - **No item caps or exclusions:** `actions/story.rs:644-662` transfers **every** non-bound item. v1 (`session_succession.gd:1453-1522`) enforces `heir_heirloom_max = 3`, `heir_misc_item_cap = 5`, excludes breakthrough pills/talismans/herbs, excludes planted herbs outside escrow, and excludes `cong_phap`/`manual` with `tier > r_heir + 1`.
  - **Unsafe heir selection / validation:** `actions/story.rs:617-633` accepts *any* living `heir_id` (even an enemy or beast!) and falls back to `ctx.db.living().iter().copied().find(...)` — which can turn the player into a random beast or rival!
  - **Predecessor stays `is_player = true`:** `actions/story.rs:642-709` never clears `old.is_player` or marks `prior_player` (v1 `_mark_prior_player` at `session_succession.gd:821`).
  - **Missing lineage transfers:** no abode re-attune fee option (`abode_reattune_fee`), no escrowed planted-herb transfer, no beasts/colonies/natal-beast inheritance, no `MapKnowledge` lineage seed, no great-project patronage inheritance, no `perk_extra` / successor perk offer, no `edge`/`breakthrough_ages`/`hoa_than_root_tier`/`player_milestones` reset.
- **Fix:** Port `KarmicRules.heir_candidates` eligibility filter, `validate_spend` Karma deduction, `estate_tax_rate` + `heir_purse_cap_by_realm` settlement (routing taxed excess to a sink/market pool via `MoneyLedger`), heirloom/misc caps and exclusions, `_mark_prior_player` clearing `old.is_player = false`, and staged lineage transfers (abode re-attune, herbs, beasts/colonies, map knowledge, patronage, successor perks).

---

### P0-9: `tick_s8_event_engine` discards player choice events, skips pulses/hooks, omits `GameData`, and `roll_npc_events` only ever visits the first 8 NPCs
- **Severity:** **P0** (the player never receives seasonal pulse events, hook events, or queued interactive story events during ticks; off-screen world events ignore 99% of NPCs!)
- **Proof:**
  - `v2/crates/sim-story/src/events/engine.rs:760-768`: `drain_queue` pops a player `LiveEvent`, and if `!ev.choices.is_empty()`, **drops `ev` entirely** and only appends `ev.title` to `ctx.news` — never writes `session.pending_event`!
  - `v2/crates/sim-story/src/events/engine.rs:732-757`: `on_season_start` only runs for `root_id`s already having a followup or active story. Player seasonal pulse (`pulse_chance`) and hook dispatch (`events_hooks`, 915 templates) are never triggered anywhere in `sim-session` (only `god_mode/ops_world.rs:87` reads `gd.events_templates`).
  - `v2/crates/sim-story/src/events/engine.rs:468`: `EventEngine::resolve_event` calls `resolve_choice` (passing `gd = None`) instead of `resolve_choice_with_gd`, bypassing `GameData` per-realm budgets and item catalogues.
  - `v2/crates/sim-story/src/events/validator.rs:351`: `roll_npc_events` iterates `living_npcs.iter().take(living_npcs.len().min(cap * 2))` (with default `cap = 4`, **only the first 8 lowest-ID NPCs in the world forever!**), ignores `npc_capable`, `conditions`, `cooldown_seasons`, `once_per_world`, `once_per_life`, `place_kinds`, and never executes any choice/effects — it only logs `"{person_name}: {chosen.title}"`.
- **Fix:** Expose an out-parameter on `tick_s8_event_engine` (returning `Option<LiveEvent>` so `sim-session` populates `session.pending_event` when idle); wire seasonal player pulse rolls (`pulse_chance` + `events_templates` + `events_cultivation`) and gameplay hook triggers (`events_hooks`); pass `Option<&GameData>` into `resolve_event`; sample `roll_npc_events` deterministically across all eligible `npc_capable` living NPCs (rotating/shuffling by FNV-1a keyed cursor per season) and evaluate `tpl.conditions`.

---

## 3. P1 — High-Severity Parity & Logic Gaps

### P1-1: `events_stories` / `events_hooks` / `events_templates` incomplete effect & choice resolution in `resolve_event_choice_cmd`, `convert.rs`, `effects_apply.rs`, `resolver.rs`
- `v2/crates/sim-session/src/actions/story.rs:139-170`:
  - **`out.start_stories` is completely ignored** (stories triggered by `story_start` never start via `resolve_event_choice_cmd`).
  - **`out.advance_stages` only reads `.first()`**, and only updates `rec.stage` when `stg.event_id` is non-empty and found in `tlib` (so terminal or eventless stages silently stall!).
  - **`show_conditions` is never evaluated** before offering or executing choices (neither in `materialize_event`, `resolve_choice`, nor `actions/story.rs`).
- `v2/crates/sim-story/src/events/convert.rs:465-483`:
  - `schedule_followup`: live `events_hooks.json` has `"delay_seasons": [2, 4]` (list) and `"target_root": "other"`. `as_i64()` returns `None` -> always defaults to `1` and drops `target_root`.
- `v2/crates/sim-story/src/events/convert.rs:486-499`:
  - `tie_add` / `tie_strengthen`: live JSON uses `"npc": "event_npc"` (and `kind: "debt"`, 22 occurrences), NOT `"npc_id"`. `opt_str_field(map, "npc_id")` is always empty; `kind: "debt"` is mapped to `"soft_debt"` instead of `TieOp::Debt`.
- `v2/crates/sim-story/src/events/effects_apply.rs`:
  - Line 145 (`sect_standing`): ignores `payload.get("sect")` (present in `events_stories.json`).
  - Line 157 (`sect_attitude` / `sect_loyalty`): ignores `payload.get("other_sect")` and writes a non-standard `s.extras["event_attitude"]` scalar instead of updating pairwise `sect.attitude[other_id]`.
  - Line 238 (`clue`, `reveal_place`, `scar`, `dao_glimpse`, `npc_dao_awaken`, `quest_boon`, `ascend_upper_realm`): all stubbed to a single dummy flag `ev_{effect_type}_{template_id}` (no actual place reveal, land qi scar, Dao glimpse offer, NPC Dao awakening, quest boon stats, or upper-realm ascension!).
  - Line 263 (`other => out.lines.push(format!("{other}:applied"))`): silently drops **`unseal_sealed`** (1), **`unseal_open`** (1), **`plan_herb`** (2), **`breakthrough_pill`** (2).
- `v2/crates/sim-story/src/events/resolver.rs:367-369`: `EventCheck::Combat` uses a flat RNG roll `base_prob` (`0.55`) instead of actor combat rating/power comparison.
- **Fix:** Start all `out.start_stories` via `EventEngine::start_story`; advance stage unconditionally and only materialize `next_live` when `stg.event_id` is non-empty; filter/lock choices by `show_conditions`; parse `[lo, hi]` ranges and `target_root` in `schedule_followup`; handle `npc` and `kind == "debt"`; implement `sect_standing` target sect, symmetric pairwise `sect_attitude`, real `dao_glimpse`/`npc_dao_awaken`/`reveal_place`/`scar`/`quest_boon`/`ascend_upper_realm`, and the 4 dropped template effects.

---

### P1-2: `scripted/mutations.rs` drops 7 remaining mutation keys & single-actor-only mutation bug
- `v2/crates/sim-story/src/scripted/mutations.rs:311-333`: **`place_scar` (44), `great_project_start` (33), `trade_partnership` (109), `royal_marriage` (12), `technique_dissemination` (51), `sect_diplomacy` (153)** all write a single dummy world flag `flag:world|scripted_{meta_key}_{year}` — colliding and overwriting each other whenever two scripted events share a year, with zero mutation to places, great projects, trade, marriages, techniques, or diplomacy!
- **`person` (1)** (`swe_cr_1345_continental_golden_tide`) is completely ignored.
- `v2/crates/sim-story/src/scripted/mod.rs:178`: `apply_branch_mutations` passes only `actors.first().copied()`, ignoring additional actors in multi-actor scripted events.
- `v2/crates/sim-story/src/scripted/mutations.rs:34-43` (`convert_one`): drops `fallback_actor`, `chronicle`, `pact_fallback`, and `legacy_summary_en`/`legacy_summary_vi` (all preserved in `sim_data::ScriptedEventDef`).
- **Fix:** Route `place_scar` -> place qi/density scar, `great_project_start` -> `sim_world::provinces::great_projects`, `trade_partnership` -> market/trade pact state, `royal_marriage` -> spouse+eligibility+`pinned` `dao_lu` (respecting `respect_player_guardrail`), `technique_dissemination` -> grant tech to sect recipients, `sect_diplomacy` -> pairwise relation/attitude; key any audit flags by `{ev_id}` instead of `{year}`; support `fallback_actor` & multi-actor resolution.

---

### P1-3: `cast_life` (`arrivals.rs`, `scenarios.rs`, `marriages.rs`) drops authored triggers, profiles, protections, and marriage taboos
- `v2/crates/sim-story/src/cast_life/arrivals.rs:73-100`: `convert_cast_life` ignores `trigger.year_max`, `trigger.requires_flags`, `trigger.forbidden_flags`, `trigger.or_pool_refill_below`, `gender`, `romanceable`, `stage`, `rank`, `thien_phu`, `personality`, `canonical_dao`, `dao_facet`, `bio_vi`/`bio_en`, `ties_add`, `set_world_flags`, `headline_vi`/`headline_en`, `text_vi`/`text_en`. All 16 arrivals spawn as bare age-20 skeletons with default stats and no ties/flags.
- `v2/crates/sim-story/src/cast_life/arrivals.rs:281-315`: courtship arcs ignore `protected_romance_flags` (present in `cast_life_events.json` and `sim_data::CourtshipArcDef`), `min_friend`, `min_seasons_since_prev`, and stage-level `requires_flags`/`forbidden_flags`.
- `v2/crates/sim-story/src/cast_life/scenarios.rs:193-221`: `resolve_scenario_actors` ignores `sc.same_region` and `sc.regions`, and lets 2-actor scenarios fire with only 1 resolved actor (silently skipping `ties_add`!).
- `v2/crates/sim-story/src/cast_life/scenarios.rs:254-349`: `grant_gear` drops `base`/`element`/`grade`/`name_vi`/`name_en`; `market_shock` ignores `sect`; `sect_relations` ignores `delta` and writes `"pact"` **asymmetrically** onto `a` only.
- `v2/crates/sim-story/src/cast_life/marriages.rs:58-95`: no kin/family or `su_do` (master-disciple) taboo check, no `is_player_courting` check (unlike `arrivals.rs:300`), and no `ActorClaims` check!
- `featured_cast` (246 keys in `cast_life_events.json`): never referenced anywhere in `sim-story` (confirmed via `Select-String`).
- **Fix:** Hydrate full `TimedArrivalDef` profiles & triggers; enforce `protected_romance_flags` and stage flags on courtships; enforce `same_region`, `regions`, and `actors.len() == sc.actors.len()` in `tick_scenarios`; apply symmetric `sect_relations` `delta` and full `grant_gear` metadata; add kin/`su_do`/`is_player_courting`/`ActorClaims` guards to `tick_s8_marriages`.

---

### P1-4: `quests` lifecycle ignores `quest_rules.json`, stage objectives, failed outcomes, and `world_misc.rs` bypasses `ask_work`
- `v2/crates/sim-story/src/quests/service.rs:16`: hardcodes `MAX_ACTIVE_QUESTS = 6`, whereas `assets/data/quest_rules.json` specifies **`active_cap = 3`**. `CachedStoryData.quest_rules` (`data_cache.rs:36`) is **never read anywhere in `sim-story`**.
- `v2/crates/sim-session/src/actions/world_misc.rs:738-776`: `quest_ask_work` does **not** call `sim_story::quests::service::ask_work`! It picks the first matching template (`realm_min <= n_realm + 1` — always the same quest) and pushes a stub dict into `session.knowledge["offered_quests"]`. Meanwhile, `quests/service.rs:79-128` (`ask_work`) immediately **auto-accepts** the quest without offering it for player confirmation.
- `v2/crates/sim-story/src/quests/service.rs:188-235` & `238-385`: `advance_quest_stage` blindly increments `stage + 1` with zero verification of any of the 7 `stage_kinds` (`event` 269, `visit` 169, `defeat` 135, `mission` 133, `craft` 89, `deliver` 56, `reach` 2). `deliver_quest` creates a generic `"Quest Reward: {title}"` (`service.rs:362`) instead of the authored `rare_reward` (`quest_boon` stat mods), never updates `war_quest_warscore_shift`, and completely ignores all **244 `failed` outcomes** (`injury` 69, `death` 5, `fail_relationship_failed = -15`, `fail_relationship_lapsed = -8`).
- `v2/crates/sim-story/src/quests/board.rs:15-35, 51, 98`: `has_board` omits `great_seat`, `minor_seat`, `thanh`, `tran`, `phuong_thi` from `quest_rules.board_place_kinds`; `refresh_place_board` rotates slot 0 every season instead of respecting `offer_seasons = 4`; `rumor_leads` is never populated (`list_rumor_leads` always empty unless pre-seeded); `ticker/helpers.rs:456` hardcodes `board_size = 3`.
- `v2/crates/sim-story/src/quests/generator.rs:281-315`: `generate_offer` ignores `place_kinds`, `offer_text`, and `stake_text`.
- **Fix:** Drive `active_cap`, `board_size`, `offer_seasons`, `board_place_kinds`, and failure penalties from `quest_rules.json`; wire `world_misc.rs:quest_ask_work` through `quests::service::ask_work` (returning an offer instead of auto-accepting); validate stage objectives before advancing; apply `failed` outcomes on expiry/abandon and authored `rare_reward` mods on delivery.

---

### P1-5: `interaction` 36-verb engine silently skips 8/16 requirements, 17/27 effects, and formula/eligibility checks
- `v2/crates/sim-story/src/interaction/verbs.rs:254-301` (`check_requirements`): **8 of 16** authored requirement types silently pass (fall through to `None`):
  `ties_enabled` (6), `target_no_living_master` (2), `notable_either` (2), `has_known_other` (1), `can_teach` (1), `has_open_obligation` (1), `settled_place` (1), `player_has_giftable` (1).
- `v2/crates/sim-story/src/interaction/verbs.rs:316-436` (`apply_interaction_effect`): **17 of 27** authored `accept_effects` are silently no-ops:
  `log_deed` (17), `grant_season_buff` (3), `share_news` (2), `describe_person` (1), `ask_work` (1), `copy_manual` (1), `loan_issue` (1), `guide_place` (1), `sect_intro` (1), `open_trade` (1), `open_provoke` (1), `loan_repay` (1), `clan_invoke_bonus` (1), `haggle_flag` (1), `ask_history_lore` (1), `trade_curio_debt` (1), `drink_rumour` (1).
- **Specific logic bugs in handled verbs:**
  - `verbs.rs:321-329`: `"charm_tier"` formula (`charm` verb) is unmatched (code checks `"charm"`), falling back to flat `+2` instead of `base + per_tier * tier`. `"gift"` formula is also unmatched, adding an extra flat `+2` on top of `give_gift`'s scaled gain!
  - `verbs.rs:321-329`: `refuse_effects` ignores `"when_hostile_only": true` (on `teach` and `help`), penalizing non-hostile players when refused.
  - `verbs.rs:142` + `sim-data/src/ingest_social.rs:140`: `sub_b_v` on `help` (`{'loan': -20, 'guide': -5, 'introduction': -15}`) is flattened to `0.0` by `opt_f64` during ingestion.
  - `verbs.rs:272-289, 352-378`: `neither_has_dao_lu`, `romance_eligible`, and `form_bond("dao_lu")` do not enforce `vowed`/`vowed_widow`/`solitary` vows or `is_dao_lu_eligible_for_template`.
  - `verbs.rs:420-432`: `set_flag` ignores TTL/scope and always writes `expires_season = abs_season + 8` under `"{f}_{npc_id}"`.
  - `interaction/service.rs:205`: `InteractionVerb::Named` hardcodes `locale: "en"`, ignoring session locale.
  - `interaction/service.rs:300-355` vs `actions/story.rs:495-507`: `co_reside_dao_lu(enable=false)` sets `sp.extras["co_residing"] = false`, while `enable=true` never sets `co_residing = true`.
  - `actions/story.rs:522`: `call_sworn_sibling_help_cmd` hardcodes `stipend_aid: 0.0` (never transfers aid).
- **Fix:** Implement the 8 missing requirement checks and 17 missing effect handlers (reusing `sim_story::quests`, `sim_world::ties`, `sim_world::loans`/ledger, buffs); fix `charm_tier`, `gift`, `when_hostile_only`, Dao Lu vow checks, and `set_flag` TTL; preserve `sub_b_v` map in `sim-data`; propagate `locale` & `co_residing` & `stipend_aid`.

---

### P1-6: `bilingual.rs` completely ignores the 1.1 MB EN & 256 KB `zh_CN` `npc_dialogue_lines.json` overlays
- **Severity:** **P1** (EN players receive 1-line synthetic boilerplate instead of the 569 authored character voices, 200 bond lines, 346 world-flag lines, and 254 regional rumours that already exist on disk!)
- **Proof:**
  - `assets/data/l10n/en/npc_dialogue_lines.json` (`1,102,892` bytes) and `assets/data/l10n/zh_CN/npc_dialogue_lines.json` (`256,093` bytes; 90 `person_lines`, 36 `lines`) exist in the repo.
  - `v2/crates/sim-rules/src/text/bilingual.rs:226-238` + `415-525` (`compose_dialogue_en`): completely ignores all authored EN tables and emits synthetic generic English templates.
  - `bilingual.rs:268-290`: `bond_lines` filter omits `target_cast_key` matching (so specific-partner lines like `bl_01_tham_chieu_anh_dao_lu` match wrong partners!).
  - `bilingual.rs:221-224`: hardcodes static Vietnamese placeholders for `history`, `lesson`, `spouse`, `late_spouse` (and line 220 `item`), even when the speaker actually has a spouse/late spouse/item/lesson.
  - `bilingual.rs:166`: `pick_regional_rumour` executes unconditionally on every interaction verb (even `greet`), though `rumour` is only needed for rumour-bearing verbs (`news`, `drink_with`, etc.) or templates referencing `{rumour}`.
- **Fix:** Load `l10n/{en,vi,zh_CN}/npc_dialogue_lines.json` into `sim-data`/`GameData` (or `Tier2Renderer`) and run the exact same tiered lookup (`person_lines` -> `bond_lines` -> `world_flag_lines` -> `lines`) for EN and `zh_CN` (with `en` fallback), adding `target_cast_key` filtering and real dynamic tokens for `spouse`/`late_spouse`/`item`/`lesson`/`history`.

---

### P1-7: `agency/travel.rs` teleports NPCs across the continent in 1 season when ETA exceeds `max_seasons`
- **Proof:** `v2/crates/sim-story/src/agency/travel.rs:79-83` returns `None` when `raw_seasons > max_seasons` (12) or coords are missing, and `launch_travel` at lines `109-112` does:
  `let eta = matrix.eta_seasons(...).unwrap_or(1).clamp(1, max_seasons.max(1));`
- **Impact:** Unreachable or >12-season trips silently **succeed in 1 season** instead of being refused!
- **Fix:** Return `false` (`let Some(eta) = matrix.eta_seasons(...) else { return false; };`) when `eta_seasons` returns `None`, matching the doc comment on `launch_travel` ("refusing trips longer than `max_seasons`").

---

### P1-8: `agency/dynamic_ages.rs` overrides `era_max_years`, zeroes economy telemetry, and hardcodes ruin years
- `v2/crates/sim-story/src/agency/dynamic_ages.rs:804-805`: `age_years >= 52 || age_years >= cfg.era_max_years` — since `cfg.era_max_years` defaults to `75`, the hardcoded `52` makes `era_max_years` dead config!
- `v2/crates/sim-story/src/agency/dynamic_ages.rs:429-431`: `collect_season_stats_and_ht_falls` hardcodes `gdp_turnover: 0.0`, `auction_vol: 0.0`, `commons_min_cover: 2.0`, blinding `golden_trade` and `great_compact` commons-cover scoring.
- `v2/crates/sim-story/src/agency/dynamic_ages.rs:861`: `if matches!(year, 1245 | 1295 | 1345 | 1385)` hardcodes organic ruin years and stops forever after 1385.
- **Fix:** Remove the hardcoded `age_years >= 52` check; feed real economy turnover, auction volume, and commons cover into `DynamicAgesSeasonStats`; replace fixed years with a recurring modular/threshold rule based on world age & ruin count.

---

### P1-9: `evergreen/mod.rs` tournament & beast-tide parity gaps
- `v2/crates/sim-story/src/evergreen/mod.rs:341-377`: `sect_tournament` picks a random champion from the top-8 living NPCs sorted by `realm_index` only (never runs actual combat/rating, never lets the player participate despite setting `open_tournament = true`).
- `v2/crates/sim-story/src/evergreen/mod.rs:306-339`: `beast_tide` updates `pl.danger` and `w_evergreen_cycles.active_cycles` without setting `regions[reg_id].crisis_pressure` (which v1 `evergreen_world_cycles.gd:173` also reads and clears), and never reverts `pl.danger` when the tide expires!
- **Fix:** Wire `open_tournament` to player/rating resolution and store reversible `crisis_pressure` with `expires_season` (or compute danger bonus dynamically while active).

---

### P1-10: `build_wiki_index` misses v1 categories, hardcodes Dao Do fallback counts, ignores `zh_CN`, and truncates at 500
- **Proof (`v2/crates/sim-session/src/views/story.rs:260-458` vs v1 `wiki_data.gd:556-770`):**
  - Missing v1 categories: `formations` (`crafting_diagrams.json`), `elements` (`character_elements`), `ties` (`ui_windows.tie_kinds`), `guides` (`ui_terms.wiki` + `SUPPLEMENTAL_GUIDES`), `ui_terms.terms`, plus item sub-catalogs (`herbs`, `recipes`/pills, `materials`, `treasures`, `talismans`, `cong_phap`).
  - Lines `293-309`: hardcoded fallback counts (`8_066`, `8_933`, `301`, `44_599`) when `dao_do_map` / `dao_ways` are empty.
  - Lines `319-323` vs `340-446`: `zh_CN` locale is only handled on `glossary`; `realms`, `traits`, `arts`, `items`, `sects` ignore `zh_CN`.
  - Line `450`: silently calls `entries.truncate(500)` on unfiltered browsing with no `offset`/`limit` pagination API.
- **Fix:** Add missing v1 categories and `zh_CN` overlay lookup via `Tier2Renderer`; remove hardcoded Dao Do counts (use `0` or omit sentence when unloaded); add explicit `offset`/`limit` pagination fields to `ViewReq::WikiIndex`.

---

## 4. P2 — Medium Gaps, Hygiene & Raw-Key Prose

| # | File:Line | Issue | Fix |
|---|---|---|---|
| M1 | `v2/crates/sim-story/src/events/validator.rs:303-312` | `validate_library` only validates `lib.events`, skipping `hook_events` (915), `pulse_events` (224), and `cultivation_events` (1). | Chain all 4 pools in `validate_library`. |
| M2 | `v2/crates/sim-story/src/events/convert.rs:112-239`, `stories.rs:237-305` | Drops `cooldown_seasons`, `once`, `once_per_life`, `once_per_world`, `npc_capable`, `place_kinds`, `place_types`, `weight_mods`, `extra_requires`, `mercy_choice`, `tags`, `cast_keys`, `situation`, `visible_when_locked`, `lock_hint_vi/en`, `trait_badge`, `personality_tags`, `StoryDef.{budget_mult, items_max, scopes, variables, start}`, `StoryStageDef.wait_seasons`, and `events_templates.random_event_chance`. | Extend `EventTemplate`/`EventChoice`/`StoryTemplate`/`StoryStage` and enforce cooldown/once/place/weight gates during selection. |
| M3 | `v2/crates/sim-story/src/agency/arcs.rs:456-462` | `pick_new_arc_pair` excludes sworn siblings (`ket_nghia`) from only 4 of 8 arc families (`blood_vendetta`, `forbidden_bond`, `mentor_betrayal`, `prodigy_rivalry`); `resolve_arc_duel` still prevents fatality on the other 4. | Apply sworn-sibling exclusion consistently to any hostile/rival picker per v1 `1fc51d585`. |
| M4 | `v2/crates/sim-story/src/interaction/service.rs:146-156`, `agency/colocation.rs:153`, `agency/dynamic_ages_ruins.rs:58`, `agency/dynamic_ages.rs:617,647` | Raw internal key strings emitted directly as `EventRecord.text` / `NewsEntry.text_markup` (`"loan_writeoff:{debtor}:{lender}"`, `"coloc_{outcome}:{a}:{b}"`, `"ruin_formed:{ruin_id}:{place_id}"`, `"sect_promoted:{sk}"`, `"sect_demoted:{sk}"`). | Route through `ProseComposer` VI/EN templates. |
| M5 | `v2/crates/sim-story/src/data_cache.rs:54-75` | Process-global `OnceLock<RwLock<Option<Arc<CachedStoryData>>>>` persists across tests; empty `GameData::empty()` never clears it, so parallel tests can observe stale snapshots from another test. | Prefer explicit `&GameData` / `&CachedStoryData` threading in public APIs and keep global cache strictly for legacy shims. |
| M6 | `v2/crates/sim-story/src/cast_life/marriages.rs:157-166` | Procedural marriages log `news: Some(false)` yet still push to `ctx.news`. | Align `EventRecord.news` and `ctx.news` emission with v1 `world_ticker.gd`. |
| M7 | `v2/Cargo.toml:29,36` | Unused workspace deps `rustc-hash` and `smallvec` emit manifest warnings on every cargo invocation. | Remove or consume them. |

---

## 5. Recommended Remediation Order

1. **Wave A (Unblock silently dead core links — P0-1, P0-2, P0-5, P0-6):**
   - Fix all 10 `enqueue_tie_op` call sites to emit `pinned`/`soft`/`debt` matching `sim-world::ties::tie_tick::parse_tie_op`.
   - Pass live `cast_life_events` into `tick_s8_cast_life` from `ticker/mod.rs:537`.
   - Fix `build_quests_state` (`stage` number -> string, `reward_stones` key).
   - Align `pending_event`/`pending_mercy`/`pending_perk_offer` DTOs between `actions/story.rs` and `views/lifecycle.rs`, and fix `match_choice_index` for `"c{idx}"`.
2. **Wave B (Data-corruption & gameplay gating — P0-3, P0-4, P0-7, P0-8, P0-9):**
   - Fix all 7 array/key mismatches in `scripted/mutations.rs` (starting with `region_qi_shift` global `1.1x` corruption!).
   - Fix `build_relationships` to read `soft.s`, `debt.s`, `feud.<holder>`, true pin presence, and `cap_ordinary`/`cap_notable`.
   - Fix `conditions.rs`/`convert.rs`/`stories.rs` (`player_has_way`, `sect_rank_min`, `attitude_min`, `person_alive`, + 11 unhandled condition types).
   - Implement full `succeed_life_cmd` rules (Karma spend, 50% estate tax, realm purse cap, heirloom/misc caps, eligibility, `prior_player`).
   - Wire `tick_s8_event_engine` pending event output, player pulses/hooks, `resolve_choice_with_gd`, and fair `roll_npc_events` sampling.
3. **Wave C (Content & UX parity — P1-1..P1-10):**
   - Complete remaining event effects, scripted mutations, `cast_life` profiles/flags/marriages, `quest_rules.json` + `ask_work` + objectives/outcomes, 36-verb interactions (8 reqs + 17 effects + `sub_b_v` + formulas), EN/`zh_CN` `npc_dialogue_lines.json` overlay loading, `launch_travel` refusal fix, `dynamic_ages` `era_max_years`/telemetry, `evergreen` tournament/tide reversion, and `build_wiki_index` completeness.
4. **Wave D (Polish — M1..M7):**
   - `validate_library` all pools, template metadata retention, raw-key prose cleanup, and `v2/Cargo.toml` unused workspace deps.
