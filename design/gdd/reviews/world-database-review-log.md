# Review Log — World Database (`design/gdd/world-database.md`)

## Review — 2026-11-28 — Verdict: NEEDS REVISION
Review mode: full · Workflow: standard
Scope signal: L
Specialists: systems-designer, godot-specialist, qa-lead, performance-analyst, creative-director
Blocking items: 13 | Recommended: 9
Summary: `design/gdd/world-database.md` has solid `standard`-tier structure, clear Pillar 2/5 framing, and well-scoped `INTENT UNKNOWN` markers, but requires targeted factual, contract, and testability revisions before approval. Blocking defects include a live-dict `put()` index-corruption trap in Rule 14, `_hook_dirty`/`_build_tie_index()` lifecycle misstatements in Rule 9, factual misstatements in `items_of()`, `alive` defaults, `log_event()`, the 20-table schema, and stale Save/Load & Debug Terminal GDD links, ADR-0006 contradictions on UI `WorldDB.fold()` calls and cross-thread signal safety, persistence reality gaps (Godot 4.7 JSON float widening, `w_meta` load-refusal bugs, `TR-save-003` conflict), and eight defective Acceptance Criteria (including `AC-WD-17`'s false performance claims and wrong `[Config/Data]` tag). Shipped code optimizations (`living()` allocations, empty-bucket pruning, delta saves) are tracked as Recommended/Follow-Up work rather than blocking this reverse-documented GDD.
Prior verdict resolved: First review
Findings:
- [BLOCKING] Detailed Design (Rule 14, L149-157; Unhandled Gaps, L276-281): Live-dict `put("items", ...)` and `put("ties", ...)` mutate `_tables[table][rid]` before `_ix_drop()`/`_tie_drop()` read prior values, causing stale `_owner_ix` entries and permanent non-self-healing ghost ties in `_tie_ix`/`_tie_pair`; must forbid in-place indexed-field mutation before `put()`, specify safe shipped paths (`set_owner()` or `.duplicate()`), and log defensive hardening.
- [BLOCKING] Detailed Design (Rule 9, L123; Derived State, L223; OQ #5, L397-400): `_tie_set()`/`_tie_drop()` are gated on `_tie_on == true`; hook-tie removal/unpin while `_tie_on == false` silently drops `_hook_dirty` marks (permanent phantom `tie_rows` buffs), while first tie read after `from_dict()` runs `_build_tie_index()` -> `_tie_set()` on all ties, marking every hook endpoint in the world dirty on read.
- [BLOCKING] Detailed Design (Rule 6, L103; Edge Cases, L263): Falsely states `items_of()` "retries once via recursion"; `world_db.gd:212-214` has no retry guard and can infinitely recurse if a table key ever disagrees with `str(r.id)`.
- [BLOCKING] Detailed Design (Rule 5, L91 vs. Rule 10, L133; Edge Cases, L268): Undocumented `alive` default contradiction — `living()` defaults omitted `alive` to `true` (`world_db.gd:123, 130`), whereas `children_of()` defaults omitted `alive` to `false` (`world_db.gd:328`).
- [BLOCKING] Detailed Design (Rule 11, L136-138; Unhandled Gaps, L281): `log_event()` stores `data` by live reference (not duplicated — Pillar 5 mutable-history hazard), does not deduplicate or skip `""` entity refs in `_event_index` (`events_of()` returns duplicate events), and omits that `WorldBuilder._step_history()` stores `sect_id`s in `events.people`.
- [BLOCKING] Detailed Design (Registered Tables, L175-196): Factual key-format errors — `people` uses auto `p<N>` for authored cast & beasts (`cast_key` field, not primary key); `money` uses `pool:<sect_id>`, `stash:<sect_id>`, `m_books`, `m_stipends` (not `lost_stash`); `markets` also holds `mk_links`, `mk_calibration`, `mk_world_shares`; `provinces` always uses pre-assigned `v<N>` (`_next_id` stays `1`); `quests` uses `q_<seq>` (`table_of()` always No); `event_flags` is always composite (`No`); `event_followups`/`event_stories` always auto `u<N>`/`a<N>`.
- [BLOCKING] Dependencies (Downstream, L312, L335): Stale doc statuses — `Save / Load (#5)` (`design/gdd/save-load.md`) is listed as Undocumented and `Debug Terminal (#36)` (`design/gdd/debug-terminal.md`) is listed as "(no GDD)" though both GDDs exist on disk.
- [BLOCKING] Detailed Design (Rule 4, L88; OQ #5, L397-400): Unilaterally adopts Option A declaring 7 UI scripts / 18 `WorldDB.fold()` calls an "accepted utility call", directly contradicting ADR-0006 Decision 4 ("no `WorldDB` or service object" in `src/ui/`); must record as open ADR-0006 drift requiring an ADR amendment or extraction to `src/core/` plus updating `ui_frontend_rule_test.gd`.
- [BLOCKING] Detailed Design (Rule 12, L140-142; API Surface, L233-234): Omits ADR-0006 Decisions 6-7 threading & cross-thread signal safety contract — `WorldDB` has no `Mutex`, emits `record_added`/`event_logged` synchronously on `BackgroundCall` worker threads, shipped UI (`src/ui/`) must not connect to them, and 0 callers currently connect.
- [BLOCKING] Detailed Design (Rule 13, L144-147; Edge Cases, L270, L286; AC-WD-13 L365; AC-WD-15 L367): Persistence reality gaps — Godot 4.7 JSON `int -> float` widening breaks `TR-save-001` `==` / `recursive_equal()` (`from_dict()` only casts `_next_id` to `int`, and aliases `tables.get(t, {})`); `GameSession.load_dict()` skips all `w_meta` version checks when `w_meta` is missing and mutates `seed_value`/`rng`/`year`/`season` before refusal; full-heap `to_dict()` conflicts with `TR-save-003` (seed+delta) without flagging it.
- [BLOCKING] Acceptance Criteria (AC-WD-02 L354, AC-WD-15 L367, AC-WD-16 L368): Mixes built behavior with unbuilt target contracts and uncatchable GDScript `assert()` — split built vs. `[Target / Unbuilt]` ACs (`AC-WD-02` / `02b`, `AC-WD-15a` / `15b`, `AC-WD-16a` / `16b`) with explicit testable error contracts and black-box assertions.
- [BLOCKING] Acceptance Criteria (AC-WD-04 L356, AC-WD-06 L358, AC-WD-10 L362, AC-WD-11 L363): Underspecified, factually inaccurate, non-deterministic, or private-state-dependent ACs — test all 67 lowercase + 67 uppercase Vietnamese chars & `""`/`"P1"` in `AC-WD-04`, fix `items_of` self-healing asymmetry & add fixed seed in `AC-WD-06`, replace private `_tie_on`/`_kids_on` preconditions with public API sequences in `AC-WD-10`/`11`.
- [BLOCKING] Acceptance Criteria (AC-WD-17, L351, L369): Misuses `[Config/Data]` tag (`AGENTS.md` violation), contradicts `ADR-0008` ~459 ms measured tick vs. provisional 150 ms `TR-world-002`, makes false "no full-table scan" claim, and lacks measurable pass/fail thresholds, seed, build mode, and sample count.
- [RECOMMENDED] Edge Cases / Flagged Follow-Up Work: Document Known Scaling Hazards (`living()` 50-100x/tick 5k-array allocs + `all("people")` bypasses in `RatingService`/`EventEngine`/`GameQuery`; `ItemRarity.decay_lost()` 200k-item `find()` scan; `recent_events(n)` O(E) copy; `to_dict()` >=2x RAM copy & `world_generator.gd:412-415` misuse; `from_dict()` eager event scan before `w_meta` check; S11 dead stubbing + universal `news: true`; unpruned empty buckets in `_owner_ix`/`_tie_ix`/`_kids_ix`).
- [RECOMMENDED] Edge Cases / Flagged Follow-Up Work (L286, L404): Record empirical Godot 4.7.1 + `deprecated-apis.md:33` verification that `duplicate_deep()` is scoped to nested `Resource` trees and `Dictionary.duplicate(true)` safely deep-copies JSON-only `WorldDB` Dictionaries/Arrays.
- [RECOMMENDED] Detailed Design / Edge Cases (Rule 3, L80-83, L173, L282): Document `table_of()` signed/zero-padded integer false positives (`"p-1"`, `"p+1"`, `"p007"`) and the 20/26 1-char ASCII prefix ceiling (6 prefixes remaining: `c, j, n, o, x, z`).
- [RECOMMENDED] Edge Cases (L274): List all 7 unguarded `dict.id` dot-property crash sites in `world_db.gd` (not only `put()`), plus `items_on_death()` returning raw Variant `item.id` and the hard `r.id == table_key` invariant.
- [RECOMMENDED] Detailed Design / Edge Cases (Rules 7-8, L105-116, L265-266, L284): Document `items_on_death()`/`give_item()` boundaries (self-killer/self-heir, dead taker, `place_id == ""`, `give_item` onto place does not set `lost`, `give_item` does not enforce `bound`/`reserved` or log events).
- [RECOMMENDED] Edge Cases (L279, L283): Document unchecked `_tables.ties[rid]` & unstable non-numeric tie sort, `remove("people")` `_kids_ix` leak & stale reparenting, `from_dict()` dropping unknown tables, `recent_events(n <= 0)` returning `[]`, NFD combining marks not folded, and ADR-0008 `schema_version` vs. `provinces_version` drift.
- [RECOMMENDED] Acceptance Criteria (AC-WD-01, 03, 05, 07, 08, 09, 12, 14): Replace private-field assertions in `AC-WD-01`, add missing lookup cases in `AC-WD-03`, fix seed in `AC-WD-05`, decouple sequential GIVEN states in `AC-WD-07`/`08`, add multi-digit tie IDs (`t2`/`t10`) in `AC-WD-09`, fix `clampi(n, 0, count)` + actual `remove("events")` in `AC-WD-12`, and assert non-vacuous signal count in `AC-WD-14`.
- [RECOMMENDED] Acceptance Criteria: Add `AC-WD-18` (live-dict `put()` write-through hazard) and `AC-WD-19` (pre-assigned numeric ID collision with `_next_id`).
- [RECOMMENDED] Flagged Follow-Up Work (L407): Track sibling-doc sync for `design/gdd/save-load.md:213` (still lists `World Database (#3)` as "Built, no GDD") alongside `systems-index.md`, `architecture.md:80`, and `world_db.gd` header comments.
Reviewed-Content-Hash: design/gdd/world-database.md 341c60f71038ebb85a0d8966e1f0aa200ce583dc
Reviewed-Content-Hash: design/registry/entities.yaml ac202b48fab3468565790c9d69ba522b729874f8
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/systems-index.md 41c9613a1e530d9fd746222c8978e21b80c6b731
Reviewed-Content-Hash: design/gdd/save-load.md 8d7ae8aa0743e6970f4ea242abae91247f31a456
Reviewed-Content-Hash: design/gdd/debug-terminal.md ba940067d8585e45ca174dd9661b494d9775c0c3
Reviewed-Content-Hash: design/gdd/cong-phap.md 3d612c96519e35cf5d52bec0fb420d88d8b78c32
Reviewed-Content-Hash: design/gdd/living-world-tick.md a6c2b97ddd3c929c680ff3e07257cc16de3131d3
Reviewed-Content-Hash: design/gdd/item-database.md deecc2e2f9d9cc9e3d07ff0f5ee2b62af610bb42
Reviewed-Content-Hash: design/gdd/npc-relationships.md 9435213d901475bfad35f8df3bbeb1fa61f53b95
Reviewed-Content-Hash: docs/architecture/architecture.md 13ff6e31898963dfbf6ebf54bb83e21fde91bacb
Reviewed-Content-Hash: docs/architecture/adr-0006-game-session-facade.md 8c515a8911a34eaff03c8871d8e5e71e6f74c81f
Reviewed-Content-Hash: docs/architecture/adr-0008-provinces-as-world-records.md d7eb93bcd1be57516592f703b2e2491e728fb9b2
Reviewed-Content-Hash: docs/architecture/adr-0009-world-depth-export.md bcad6d75ecde3e449c6d053f4c5450e354ea7d4d
Reviewed-Content-Hash: docs/architecture/tr-registry.yaml b6c1a64839b1dec59002904c0a712c20225e4a6e

---

## Review Round 2 — 2026-11-28 — Verdict: NEEDS REVISION
Review mode: full · Workflow: standard
Scope signal: L
Specialists: systems-designer, godot-specialist, performance-analyst, qa-lead, creative-director
Blocking items: 1 | Recommended: 8 (6 in-file + 2 sibling save-load.md sync)
Summary: Fix Wave 1 cleanly resolved 12 of 13 Round 1 blocking findings (`R1-B1`–`R1-B12`) and all 9 Round 1 recommended items, earning `APPROVED` from `systems-designer`, `godot-specialist`, and `qa-lead` on schema accuracy, Godot 4.7.1 / ADR honesty, and Baseline-vs-Target AC partitioning. The lone remaining blocker is `AC-WD-17` (L417, partial carry-over of `R1-B13`), whose Part A Baseline benchmark contract cites `Rule 5` (`living()`) without testing its `O(L)` dead-record invariance, leaves per-entity fan-out `k` unpinned, omits `O(k)` complexity, and asserts an unmeasured `<= 0.05 ms` ceiling with unbatched microsecond timing prone to false failures at `1f0a5fda`. One surgical Fix Wave 2 edit to `AC-WD-17` (bundling the 6 minor in-file Recommended sweeps and noting the 2 sibling `save-load.md` tensions under Cross-Doc Sync) will bring `design/gdd/world-database.md` cleanly to `APPROVED`.
Prior verdict resolved: No

### Round 1 Blocker Verification Table

| R1 # | Round 1 Blocking Finding | Resolved? | Round 2 Verification Evidence (`1f0a5fda`) |
|---|---|---|---|
| R1-B1 | Rule 14 live-dict `put()` aliasing corruption (`items`/`ties`) | **Yes** | `L169-176, 255, 294`, `AC-WD-18a/18b` (`L418, 430`), OQ #3 (`L449-452`), Follow-Up (`L478`) forbid in-place indexed-field mutation before `put()`, enumerate safe shipped paths, and track inverse-map hardening. |
| R1-B2 | Rule 9 `_tie_on`-gating `_hook_dirty` drop & `_build_tie_index()` dirty-all storm | **Yes** | `L128-131, 241-242, 295`, `AC-WD-10a/10b` (`L410, 423`), OQ #5 (`L459-462`), Follow-Up (`L477`) match `world_db.gd:80-82, 95-97, 194-195, 378-411` and `tie_tick.gd:432-454`. |
| R1-B3 | Rule 6 `items_of()` false "retries once" claim (unbounded recursion) | **Yes** | `L105-106, 262, 296, 303`, `AC-WD-06` (`L406`), Follow-Up (`L479`) remove the false claim and document unbounded recursion on `key != r.id` plus asymmetric self-healing. |
| R1-B4 | Rule 5 vs. Rule 10 `alive` default contradiction (`living()` vs. `children_of()`) | **Yes** | `L92, 137-138, 261, 268, 297`, `AC-WD-05/11a/11b` (`L405, 411, 424`), Follow-Up (`L480`) document `true` vs. `false` defaults and safe `not p.is_empty() and bool(p.get("alive", true))` target. |
| R1-B5 | Rule 11 `log_event()` shallow `data` aliasing, dup/empty `_event_index`, `sect_id`s in `events.people` | **Yes** | `L142-145, 269, 298, 367`, `AC-WD-12a/12b` (`L412, 425`), Follow-Up (`L481`) match `world_db.gd:421, 424-425, 469-472` and `world_builder.gd:269-271`. |
| R1-B6 | Registered Tables (20 tables) & `world` singleton schema errors | **Yes** | All 20 table rows (`L194-215`), 9 active `w_*` singletons (`L221-231`), and 7 legacy fallback keys (`L233`) verified accurately against `1f0a5fda`. |
| R1-B7 | Stale Save/Load (`#5`) & Debug Terminal (`#36`) dependency links | **Yes** | `L351, 375` link `design/gdd/save-load.md` and `design/gdd/debug-terminal.md` (and sibling back-links confirmed). |
| R1-B8 | Rule 4 unilateral override of ADR-0006 Decision 4 on UI `WorldDB.fold()` calls | **Yes** | `L89, 317, 355, 376`, OQ #6 (`L464-467`), Follow-Up (`L482`) record open ADR-0006 drift honestly without ratifying an exception and note `ui_frontend_rule_test.gd:9`. |
| R1-B9 | Rule 12 missing ADR-0006 Decisions 6–7 threading & cross-thread signal safety | **Yes** | `L149-155, 252-253` document no `Mutex`, synchronous worker-thread emit, `CONNECT_DEFERRED` `NOT SOURCEABLE`, `src/ui/` non-connection rule, and 0 connected callers. |
| R1-B10 | Rule 13 persistence reality gaps (JSON float widening, `w_meta` refusal bugs, `TR-save-003`) | **Yes** | `L157-165, 270, 289, 311-316`, `AC-WD-13/13b/15a/15c`, OQ #7 (`L469-472`) match `world_db.gd:449-466`, `game_session.gd:3774-3795`, `tr-registry.yaml:75`, and Godot 4.7.1. |
| R1-B11 | Split built vs. `[Target / Unbuilt]` ACs; remove uncatchable `assert()` | **Yes** | Clean Part A (`L399-418`, 18 Baseline ACs) vs. Part B (`L420-431`, 10 `[Target / Unbuilt]` ACs); zero `assert()` in Part A pass criteria; testable `push_error()` / `ok == false` contracts in Part B. |
| R1-B12 | Fix `AC-WD-04`, `06`, `10`, `11` (67+67 Vietnamese chars, fixed seeds, public warm-up) | **Yes** | Programmatically verified 67 lower + 67 upper Vietnamese chars in `AC-WD-04`, fixed `seed = 4242` & asymmetric self-heal in `AC-WD-06`, public API warm-up in `AC-WD-10a`/`11a`. |
| R1-B13 | Fix `AC-WD-17` tag (`[Integration]`), `ADR-0008` ~459 ms honesty, measurable benchmark | **No (Partial)** | Tag (`[Integration]`), `ADR-0008` ~459 ms honesty, `seed = 7`, release export, and `N = 1,000` fixed — **but** rewritten `AC-WD-17` (`L417`) introduced 4 benchmark/spec defects in Part A Baseline (see `[BLOCKING]` below). |

*(All 9 Round 1 Recommended Revisions — scaling hazards, `.duplicate(true)`, `table_of()` quirks & 20/26 prefix ceiling, 7 `.id` crash sites, Rules 7–8 boundaries, misc edge cases, AC-WD-01/03/05/07/08/09/12/14 polish, `AC-WD-18`/`19`, and sibling sync tracking — were verified Resolved.)*

### Specialist Disagreements
- **Disagreement 1 (`AC-WD-17`, L417 — Blocking vs. Approved):** `systems-designer`, `godot-specialist`, and `qa-lead` voted `APPROVED` (with `qa-lead` noting unpinned per-entity fan-out `k` in `AC-WD-17` as Nice-to-Have), whereas `performance-analyst` voted `NEEDS REVISION` because `AC-WD-17` is a Part A Baseline `[Integration]` AC that (a) cites `Rule 5` without testing `living()`, (b) omits constant per-entity fan-out `k`, (c) omits `O(k)` complexity, and (d) asserts an unmeasured `<= 0.05 ms` ceiling with unbatched microsecond timing. **Creative Director adjudication:** Upheld `performance-analyst` (`[BLOCKING]`, `NEEDS REVISION`) — a broken benchmark contract authored inside Part A Baseline of the GDD itself is a genuine AC defect under the Reverse-Doc Approval Standard and Pillar 2.
- **Disagreement 2 (`Known Scaling Hazards` L324 & Downstream `#4`/`#33` L22, L349–384):** Kept `[RECOMMENDED]` (non-blocking on their own), bundled into Fix Wave 2 while `world-database.md` is open for `AC-WD-17`.

Findings:
- [BLOCKING] [performance-analyst, creative-director] Acceptance Criteria (`AC-WD-17`, L417): Part A Baseline `[Integration]` AC cites `Rule 5` (`living()`) without exercising its `O(L)` dead-record invariance (`D = 0` vs. `D = 45,000` dead at fixed `L = 5,000`), fails to pin constant per-entity fan-out `k` across 1×/10× worlds, omits `O(k)` complexity for `children_of()`/`events_of()`, and asserts an unmeasured `<= 0.05 ms` hard baseline ceiling with unbatched `1 µs`-quantized single-call timing; fix with batched timing (`R >= 7` batches of `N = 1,000`), explicit constant `k`, explicit `Rule 5` dead-bloat check (or drop `Rule 5`), `O(k)` complexity, normative `< 2.5×` scaling ratio, and `<= 0.05 ms` marked provisional pending first release-export calibration.
- [RECOMMENDED] [systems-designer, creative-director] Dependencies (Quick Reference L22, Downstream Table L349–384): Add missing `#4 Time & Turn Structure` (`design/gdd/time-and-turn.md:13, 609` declares `#3 World DB` as a Hard upstream dependency) and correct `#33 Balance Harness` (`L373`) to cite `tools/balance/` CLI scripts (`autoplay.gd`, `npc_cohort.gd`, `world_census.gd`, `world_sim.gd`) rather than `tests/performance/world/` probes.
- [RECOMMENDED] [performance-analyst, creative-director] Edge Cases — Known Scaling Hazards (L324): Split true `living()` bypasses (`rating_service.gd:364, 492, 536, 613`, `game_query.gd:1217`) from full-table scans that intentionally read dead records (`event_engine.gd:1010` `cast_key` lookup, `game_query.gd:760` deceased acquaintances in `known_people()`, `rating_service.gd:190` transitioning newly-dead fighters to `GONE`).
- [RECOMMENDED] [performance-analyst, creative-director] Open Questions (OQ #7, L471): Update stale `~35 s` worldgen replay figure to post-Stage-8 (`bfc48f75`) measured `~15.2–15.3 s` (still >7.5× slower than Save/Load's `<= 2.0 s` p95 load budget).
- [RECOMMENDED] [performance-analyst, creative-director] Acceptance Criteria & Follow-Up (`AC-WD-13b`, L426, L481): Note the `>= 2×` peak load-RAM / latency trade-off of unconditional `from_dict()` deep-copying when `SaveStore.read()` already supplies freshly parsed JSON (consider optional `copy_tables := true` parameter).
- [RECOMMENDED] [godot-specialist, creative-director] Detailed Design & OQ #6 (L89, L317, L376, L465, L467): Clarify `src/ui/` `WorldDB.fold()` usage across 7 scripts as "18 lines (19 call expressions; `relationships_window.gd:160` invokes `WorldDB.fold()` twice on one line)".
- [RECOMMENDED] [qa-lead, creative-director] Acceptance Criteria (`AC-WD-15b` L416, `AC-WD-18a` L418, `AC-WD-11b` L424): Seed non-empty `pending_event`, `people_met_at`, and `Advisor.best_pill()` fixtures in `AC-WD-15b` GIVEN; drain `take_hook_dirty()` right after warm-up in `AC-WD-18a` GIVEN; replace private `_kids_ix` in `AC-WD-11b` THEN with black-box `children_of()` / reparent-API contract wording.
- [RECOMMENDED] [systems-designer, godot-specialist, creative-director] Cross-Doc Sync (`design/gdd/save-load.md:72, 277, 384, 448` — outside this file, note in L494): Sibling `save-load.md` prescribes adding a new `src/ui/` `WorldDB.fold()` call in `GameMenu.slot_name()`, conflicting with ADR-0006 Decision 4 and `world-database.md` OQ #6 Option B; route `save-load.md` to the extracted `src/core/` folding helper.
- [RECOMMENDED] [godot-specialist, creative-director] Cross-Doc Sync (`design/gdd/save-load.md:97, 224` — outside this file, note in L494): Sibling `save-load.md` frames `_build_tie_index()`'s post-load `_hook_dirty` storm as expected lifecycle behavior instead of the `1f0a5fda` defect fixed under `AC-WD-10b`.
- [NICE-TO-HAVE] [godot-specialist, systems-designer, qa-lead, performance-analyst] Polish return-type/fixture wording in `AC-WD-04/05/11a/13/16b/18b`, annotate partial coverage in `world_db_index_test.gd` & `session_reads_test.gd` (L396), note secondary `_ord[a]` crash path on live-dict `put("items")` + `remove("items")`, note `"parent_id": null` -> `"<null>"` quirk, note GDScript lambda int value-capture for `AC-WD-14`, note `WorldGenerator._sort_events_by_time()` (L327) is legacy fallback only, and enrich `#12` Codex/Karmic row (L356).

Reviewed-Content-Hash: design/gdd/world-database.md a3dac1b2cfa10d5173cf99ff9b85b1fdc41be1f2
Reviewed-Content-Hash: design/registry/entities.yaml ac202b48fab3468565790c9d69ba522b729874f8
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/systems-index.md 41c9613a1e530d9fd746222c8978e21b80c6b731
Reviewed-Content-Hash: design/gdd/save-load.md 25288c602eed8b8fba1bf8815d45f0c7e429e835
Reviewed-Content-Hash: design/gdd/debug-terminal.md b6f0a9319394d7ba569aa035286bde2db4368b14
Reviewed-Content-Hash: design/gdd/time-and-turn.md af01d4ba1f21c22fff0269b10ee4067608d7cc64
Reviewed-Content-Hash: design/gdd/balance-harness.md 5ec4d5950c6d67299616c17d3d3fc1152e9b23a1
Reviewed-Content-Hash: design/gdd/data-driven-config.md 10605319f875dec29f42ee77c739b39195d06e98
Reviewed-Content-Hash: design/gdd/cong-phap.md 3d612c96519e35cf5d52bec0fb420d88d8b78c32
Reviewed-Content-Hash: design/gdd/living-world-tick.md a6c2b97ddd3c929c680ff3e07257cc16de3131d3
Reviewed-Content-Hash: design/gdd/item-database.md deecc2e2f9d9cc9e3d07ff0f5ee2b62af610bb42
Reviewed-Content-Hash: design/gdd/npc-relationships.md 9435213d901475bfad35f8df3bbeb1fa61f53b95
Reviewed-Content-Hash: docs/architecture/architecture.md 13ff6e31898963dfbf6ebf54bb83e21fde91bacb
Reviewed-Content-Hash: docs/architecture/adr-0006-game-session-facade.md 8c515a8911a34eaff03c8871d8e5e71e6f74c81f
Reviewed-Content-Hash: docs/architecture/adr-0008-provinces-as-world-records.md d7eb93bcd1be57516592f703b2e2491e728fb9b2
Reviewed-Content-Hash: docs/architecture/adr-0009-world-depth-export.md bcad6d75ecde3e449c6d053f4c5450e354ea7d4d
Reviewed-Content-Hash: docs/architecture/tr-registry.yaml b6c1a64839b1dec59002904c0a712c20225e4a6e
Reviewed-Content-Hash: docs/engine-reference/godot/VERSION.md ba0a8a691aebdaf86d4b75284ecc602ff6a7951f
Reviewed-Content-Hash: docs/engine-reference/godot/deprecated-apis.md 6a1353983e1db0d7bc0cc41a568b039495b5413c

---

## Review Round 3 — 2026-11-28 — Verdict: APPROVED
Review mode: full · Workflow: standard
Scope signal: L
Specialists: systems-designer, godot-specialist, performance-analyst, qa-lead, creative-director
Blocking items: 0 | Recommended: 2 (1 optional in-file precision note + 1 sibling `save-load.md` timing note; post-approval follow-up only)
Summary: Unanimous 5/5 `APPROVED` (`systems-designer`, `godot-specialist`, `performance-analyst`, `qa-lead`, `creative-director`) with zero blocking issues and zero specialist disagreements. Fix Wave 2 cleanly resolved the lone Round 2 blocker (`AC-WD-17`, L420–423) and 100% of Round 2's 8 Recommended items (6 in-file + 2 sibling `save-load.md` syncs) and Nice-to-Have sweeps without introducing any regressions at commit `1f0a5fda`. The document upholds Pillar 2 (*Every Number Is Bounded and Visible*) and Pillar 5 (*A World That Remembers*), satisfies `standard`-tier structural completeness (`5/5` required sections, valid `## Formulas` omission), verifies `33/33` linked dependency specs on disk, and cleanly partitions 18 passing Part A Baseline ACs from 10 Part B Target/Follow-Up ACs while leaving OQ-1–OQ-7 honestly marked `INTENT UNKNOWN` for author ratification.
Prior verdict resolved: Yes

### Completeness, Dependencies & Registry Verification (`1f0a5fda`)
- **Completeness (`modes.workflow: standard`):** `5/5` required sections present (`Overview`, `Detailed Rules` via `## Detailed Design`, `Edge Cases`, `Dependencies`, `Acceptance Criteria`; `0` `PLACEHOLDER`s). `Player Fantasy` and `Tuning Knobs` are advisory at `standard`; `Formulas` is intentionally omitted with documented rationale (`L53–55`, zero gameplay balance formulas).
- **Dependency Graph:** All `33/33` linked GDDs and quick-specs in `## Dependencies` (`design/gdd/` and `design/quick-specs/`) verified present on disk, including newly added `#4 Time & Turn Structure` (`design/gdd/time-and-turn.md`) and corrected `#33 Balance Simulation Harness` (`design/gdd/balance-harness.md` / `tools/balance/`).
- **Registry Values:** `design/registry/entities.yaml` currently has `0` entries referencing `world-database.md`; cross-checked all numeric invariants, version stamps, and TRs directly against `design/gdd/save-load.md`, `design/gdd/time-and-turn.md`, `design/gdd/balance-harness.md`, `docs/architecture/tr-registry.yaml`, `docs/architecture/adr-0006/0008/0009`, and `src/gameplay/world/world_db.gd` (`484 lines, 40 methods`) with zero blocking conflicts.

### Round 2 Resolution Verification Table

| R2 # | Round 2 Finding | Severity | Resolved? | Round 3 Verification Evidence (`1f0a5fda`) |
|---|---|---|---|---|
| R2-B1 | `AC-WD-17` Part A Baseline benchmark contract (missing `Rule 5` dead-bloat, unpinned `k`, missing `O(k)`, unbatched timing, unmeasured `<= 0.05 ms` ceiling) | `[BLOCKING]` | **Yes** | `L420–423`: Split into Sub-check A (`500`/`20k` vs `5,000`/`200k` with pinned constant `k = 40` items, `20` ties, `20` living children, `20` events, `1` pair; verified `O(k log k)`/`O(k)`/`O(1)` against `world_db.gd`) and Sub-check B (`Rule 5` `living()` `O(L)` at fixed `L = 5,000`, `D = 0` vs `D = 45,000` dead records after warm-up). Batched timing (`R >= 7`, `N = 1,000` / `N = 100`, median / `N`) eliminates `1–3 µs` quantization; `"Windows Combat Bench"` verified in `export_presets.cfg:3` (`tests/*` not excluded); `< 2.5×` normative gate is empirically passable; `<= 0.05 ms` cleanly marked **provisional** pending calibration (`L423, 493`). |
| R2-R1 | Dependencies: add `#4 Time & Turn Structure`, fix `#33 Balance Harness` (`tools/balance/`) & enrich `#12 Codex` | `[RECOMMENDED]` | **Yes** | `L22, 351, 357, 374, 500`: `#4` added matching `time-and-turn.md:13, 630`; `#33` cites exact 4 `tools/balance/` scripts (`autoplay.gd`, `npc_cohort.gd`, `world_census.gd`, `world_sim.gd`); `#12` cites exact `codex.gd:117` & `karmic_rules.gd:310-366` calls. |
| R2-R2 | Known Scaling Hazards: split genuine `living()` bypasses from intentional dead-record scans | `[RECOMMENDED]` | **Yes** | `L324, 496`: Verified exact lines — genuine bypasses (`rating_service.gd:364, 492, 536, 613`, `game_query.gd:1217`) cleanly separated from intentional dead scans (`event_engine.gd:1010`, `game_query.gd:760`, `rating_service.gd:190`). |
| R2-R3 | OQ #7: update stale `~35 s` worldgen replay timing to post-Stage-8 (`bfc48f75`) `~15.2–15.3 s` | `[RECOMMENDED]` | **Yes** | `L477`: Updated to `~15.2–15.3 s` (verified against `git log -1 bfc48f75`: `5k world build ~15.2 s`, `> 7.5×` slower than `save-load.md`'s `<= 2.0 s` p95 load budget). |
| R2-R4 | `AC-WD-13b` & Follow-Up: note `>= 2×` peak load-RAM / latency trade-off (`copy_tables: bool = true`) | `[RECOMMENDED]` | **Yes** | `L162, 432, 487`: Documents `>= 2×` peak load-RAM/latency trade-off and specifies optional `copy_tables: bool = true` so `SaveStore.read()` can opt out while direct callers default to safe isolation (aligned with `save-load.md` `AC-SL-28`). |
| R2-R5 | Clarify `src/ui/` `WorldDB.fold()` usage as 18 lines / 19 call expressions (`relationships_window.gd:160` twice) | `[RECOMMENDED]` | **Yes** | `L89, 317, 377, 471, 473, 488`: Programmatically verified **7 scripts, 18 lines, 19 call expressions** (`relationships_window.gd:160` twice), 0 other `WorldDB` refs in `src/ui/`; ADR-0006 Decision 4 drift honestly retained in OQ #6. |
| R2-R6 | Tighten `AC-WD-15b` fixtures, `AC-WD-18a` warm-up drain, and `AC-WD-11b` black-box THEN | `[RECOMMENDED]` | **Yes** | `L419, 424, 430`: `AC-WD-15b` seeds non-empty `pending_event`, `people_met_at`, and `Advisor.best_pill()`; `AC-WD-18a` drains `take_hook_dirty()` right after warm-up; `AC-WD-11b` replaces private `_kids_ix` with black-box `children_of()` / reparent-API contract. |
| R2-R7 | Cross-Doc Sync (`save-load.md`): route `GameMenu.slot_name()` to neutral `src/core/` helper (no new `src/ui/` `WorldDB.fold()`) | `[RECOMMENDED]` | **Yes** | Verified landed in `design/gdd/save-load.md:72, 282, 323, 391, 444, 458` and cross-referenced in `world-database.md:473, 500`. |
| R2-R8 | Cross-Doc Sync (`save-load.md`): frame `_build_tie_index()` post-load `_hook_dirty` storm as `1f0a5fda` defect (`AC-WD-10b`) | `[RECOMMENDED]` | **Yes** | Verified landed in `design/gdd/save-load.md:101, 229, 323` and cross-referenced in `world-database.md:500`. |
| R2-NTH | AC polish (`AC-WD-04/05/11a/13/14/16b/18b`), partial coverage map (`L396–400`), `_ord[a]` crash path, `"parent_id": null` -> `"<null>"`, lambda capture note, legacy `WorldGenerator` note | `[NICE-TO-HAVE]` | **Yes** | All verified accurate against `1f0a5fda` and Godot 4.7.1 (`L169, 294, 304, 327, 396–400, 407–408, 414, 417, 435–436, 484, 486, 493, 497`). All 18 Part A Baseline ACs (`14 [Logic]` + `4 [Integration]`, `12` uncovered `[Logic]`) verified passing at `1f0a5fda`; all 10 Part B Target ACs (`7 [Logic]` + `3 [Integration]`) verified black-box testable. |

### Specialist Disagreements
None — unanimous **5/5 `APPROVED`** (`systems-designer`, `godot-specialist`, `performance-analyst`, `qa-lead`, `creative-director`).

### Senior Verdict [creative-director]
`APPROVED`. Fix Wave 2 closed the lone Round 2 blocker (`AC-WD-17`) and all 8 Round 2 recommended items cleanly with zero regressions. Pillar 2 (*Every Number Is Bounded and Visible*), Pillar 5 (*A World That Remembers*), the anti-pillar guardrail, and the Reverse-Doc Approval Standard are fully satisfied. OQ-1–OQ-7 remain queued for author ratification during `/review-all-gdds`; the minor notes below are post-approval polish / test-authoring / sibling-doc items that do not warrant another edit cycle.

Findings:
- [RECOMMENDED] [systems-designer, godot-specialist, creative-director] Detailed Design / Acceptance Criteria (`Rule 13` L161, `AC-WD-13` L416 — optional next-touch polish): Optionally add a brief parenthetical cross-reference to `design/gdd/save-load.md:102` noting Godot `JSON.parse()` 1–2 ULP non-integral float drift across 7/20 tables (requiring relative tolerance `<= 1e-12 * max(1.0, |a|)` in addition to `RatingService._norm()`, which already suffices for `AC-WD-13`'s int/string/bool fixture).
- [RECOMMENDED] [systems-designer, performance-analyst, creative-director] Sibling Doc Sync (outside this file — `design/gdd/save-load.md:71, 430`): Update stale pre-Stage-8 `~35 s` worldgen replay timing in `save-load.md` to post-Stage-8 (`bfc48f75`) `~15.2–15.3 s` matching `world-database.md:477`.
- [NICE-TO-HAVE] [systems-designer, performance-analyst, qa-lead, godot-specialist, creative-director] Post-approval / test-authoring notes (no re-edit required): (1) When authoring the `AC-WD-17` probe under `tests/performance/world/`, scale background `ties` and `events` 10× alongside `people`/`items` and apply the provisional `<= 0.05 ms` ceiling strictly to Sub-check A per-entity lookups (not Sub-check B's 5,000-element `living()` array build); (2) in `/qa-plan`, log that `AC-WD-15a` has distributed coverage (`discovery_test.gd:110`, `provinces_test.gd:120`, `world_depth_export_test.gd:64`), `AC-WD-14` has 0 coverage, `session_reads_test.gd:484-535` tests top-level `pending_event.title` mutation, and `AC-WD-15b` needs a matching `effect.tag` for `Advisor.best_pill(s, tag)`; (3) on any future touch to `world-database.md`, update `L500` tense (*"was updated in Fix Wave 2"* now that `save-load.md` Fix Wave 2 landed), replace colloquial `"KeyError"` (`L169, 436, 484`) with GDScript 4's missing-key Dictionary access wording, and note `export_presets.cfg` (`L420`) is currently untracked locally.

Reviewed-Content-Hash: design/gdd/world-database.md 26d70d8b3186f2d95d56caacbc69b674f5cdebb4
Reviewed-Content-Hash: design/registry/entities.yaml ac202b48fab3468565790c9d69ba522b729874f8
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/systems-index.md 41c9613a1e530d9fd746222c8978e21b80c6b731
Reviewed-Content-Hash: design/gdd/save-load.md 36011bf613be9ad1766a1252e2c44cdec98a6adc
Reviewed-Content-Hash: design/gdd/debug-terminal.md b6f0a9319394d7ba569aa035286bde2db4368b14
Reviewed-Content-Hash: design/gdd/time-and-turn.md a872b5506d5afd0dd92da88a2b6c6483c7948cdc
Reviewed-Content-Hash: design/gdd/balance-harness.md 5ec4d5950c6d67299616c17d3d3fc1152e9b23a1
Reviewed-Content-Hash: design/gdd/data-driven-config.md 10605319f875dec29f42ee77c739b39195d06e98
Reviewed-Content-Hash: design/gdd/cong-phap.md 3d612c96519e35cf5d52bec0fb420d88d8b78c32
Reviewed-Content-Hash: design/gdd/living-world-tick.md a6c2b97ddd3c929c680ff3e07257cc16de3131d3
Reviewed-Content-Hash: design/gdd/item-database.md deecc2e2f9d9cc9e3d07ff0f5ee2b62af610bb42
Reviewed-Content-Hash: design/gdd/npc-relationships.md 9435213d901475bfad35f8df3bbeb1fa61f53b95
Reviewed-Content-Hash: docs/architecture/architecture.md 13ff6e31898963dfbf6ebf54bb83e21fde91bacb
Reviewed-Content-Hash: docs/architecture/adr-0006-game-session-facade.md 8c515a8911a34eaff03c8871d8e5e71e6f74c81f
Reviewed-Content-Hash: docs/architecture/adr-0008-provinces-as-world-records.md d7eb93bcd1be57516592f703b2e2491e728fb9b2
Reviewed-Content-Hash: docs/architecture/adr-0009-world-depth-export.md bcad6d75ecde3e449c6d053f4c5450e354ea7d4d
Reviewed-Content-Hash: docs/architecture/tr-registry.yaml b6c1a64839b1dec59002904c0a712c20225e4a6e
Reviewed-Content-Hash: docs/engine-reference/godot/VERSION.md ba0a8a691aebdaf86d4b75284ecc602ff6a7951f
Reviewed-Content-Hash: docs/engine-reference/godot/deprecated-apis.md 6a1353983e1db0d7bc0cc41a568b039495b5413c
