# Design Review Log: Data-Driven Config (`design/gdd/data-driven-config.md`)

## Review — 2026-11-28 — Verdict: NEEDS REVISION
Review mode: full · Workflow: standard
Scope signal: M
Specialists: systems-designer, godot-specialist, lead-programmer, qa-lead, creative-director
Blocking items: 10 | Recommended: 7
Summary: `design/gdd/data-driven-config.md` establishes a sound Foundation-layer boundary, passes all 5 required `standard`-workflow sections with valid `Formulas` omission, aligns with Pillar 2, and has zero conflicts against `design/registry/entities.yaml`. However, it needs revision before implementation or Required ADR #5 authoring due to factual/code-contract inaccuracies (silent `null`-root JSON skip, `DataRegistry.errors` clearing claim, 15 unsafe GDScript dot-access sites and `load_from()` failure cascade), missing multi-thread immutability and `store_var` serialization invariants, stale/incorrect Dependencies, and contradictory, vacuous, or untestable Acceptance Criteria. No conceptual redesign is needed; one focused revision pass (`M`) will bring the spec to `APPROVED`.
Prior verdict resolved: First review
Findings:
- [BLOCKING] Detailed Design / Edge Cases / Acceptance Criteria (`AC-DC-02`): `DataRegistry.load_dir()` silently skips `null`-root JSON files (`data_registry.gd:34-35`) before the `TYPE_DICTIONARY` check and returns `true`; document gap, specify rejection, and add `null`-root case to `AC-DC-02`.
- [BLOCKING] Detailed Design / Edge Cases / Acceptance Criteria (`AC-DC-08`): Empty-array spec omits `stage_count()` (`game_data.gd:91`), `realm_budget()` (`game_data.gd:402`), both `realm_label()` dereferences, 15 unsafe GDScript 2.0 `Dictionary` dot-access sites across 11 methods, and `GameData.load_from()` unconditionally running `setup()` on failed loads (`game_data.gd:32-37`).
- [BLOCKING] Detailed Design / Data & State / Open Questions (Rule 10, OQ #3): Post-handoff immutability must be elevated to a hard multi-thread concurrency invariant across `BackgroundCall` (ADR-0006), `WorkerThreadPool` (ADR-0003), main UI thread, and `RatingWorkerPool._prepare()`; add missing mutators (`map_screen.gd:156-159`, `test_fixtures.gd:19-24`), specify post-`--set` `setup()` call site, and include recursive `make_read_only()` in OQ #3.
- [BLOCKING] Detailed Design / Edge Cases / Acceptance Criteria (Rule 9, `AC-DC-05`): Document JSON-only (no `Object`) invariant for `get_var(false)` (`allow_objects=false`) security and flag `RatingWorkerPool._prepare()` discarding Godot 4.4+ `FileAccess.store_var()`'s `bool` return (`breaking-changes.md:90`) and lacking atomic `.tmp` + rename.
- [BLOCKING] Detailed Design / Acceptance Criteria (Rule 6, `AC-DC-01`, `AC-DC-02`, `AC-DC-12`): Core Rule 6 target runtime `schema_version` validation contradicts `AC-DC-01`/`AC-DC-02` fixtures (which omit `schema_version`), lacks exact type/range (`>= 1` integer), error format, and `set_file()` exemption, and has no `[Logic]` rejection AC.
- [BLOCKING] API Surface / Edge Cases (`data-driven-config.md:137, 169`): `DataRegistry.errors` wrongly claims `load_json_file()` clears/sets `errors` (it only appends); CLI `--set` typo protection overstates safety (no value-type validation so `enabled=flase` assigns truthy `"flase"`, and uses `gd.file()` instead of `has_file()`).
- [BLOCKING] Dependencies / Detailed Design (`data-driven-config.md:99, 127, 196, 206, 226, 231-233, 240, 242, 289`): 6 sibling GDDs marked "not yet on disk" (`#2`, `#3`, `#4`, `#5`, `#33`, `#36`) now exist; `#3 WorldDB` and `#2 Sim Core` are wrongly listed as Config consumers; `#5 Save/Load`'s Hard Config reads are omitted; `file("sects")` does not exist (`sects_members.json`, `sects_teaching.json`); `gd.file()` count is 46 (21 wrapped), not 26+; soft-coupling list (`:196`) and ADR ref (`:127`) are inaccurate.
- [BLOCKING] Acceptance Criteria (`AC-DC-04`, `05`, `08`, `09`, `10`, `12`): Fix vague warning & missing `has_file`/overwrite in `AC-DC-04`; mandate temp-file `store_var`/`get_var` on isolated fixture (`[Logic]`) in `AC-DC-05`; expand `AC-DC-08`; fix GIVEN/WHEN contradiction (`"flat": 0.5` vs absent) & precedence in `AC-DC-09`; remove `"..."` placeholders and add negative/`0.0`/`stat_name` overlap cases in `AC-DC-10` (noting Godot 4.7.1 `sprintf` half-away-from-zero rounds `1.25` -> `"+1.3"`); replace brittle hardcoded `67` with dynamic `DirAccess` `*.json` count match (> 0) and `schema_version >= 1` in `AC-DC-12`.
- [BLOCKING] Acceptance Criteria (`AC-DC-13`, `14`, `15`): Add injectable `--data-dir`/dir seam, concrete unthemed Game UI halt behavior (if `ui_hud.json` failed), and `[UI]` screenshot in `AC-DC-13`; fix vacuous no-op `enabled=true` (already `true` on disk), `exit 1` misattribution, split current vs target, and re-tag `[Logic]` in `AC-DC-14`; clarify `map_screen.gd:616-621` mtime scan, 6 non-`assets/data/` UI JSON readers, `DEFAULT_PATH` indirection, 24 test callers of `CombatConstants.load_file()`, and re-tag automated `[Logic]` in `AC-DC-15`.
- [BLOCKING] Edge Cases / Acceptance Criteria (`data-driven-config.md:180-183, 301`): Four Follow-Up/Edge-Case gaps (`load_dir()` `_files.clear()`, non-JSON-only directory, `_index()` duplicate/missing `id`, `cong_phap_tier_rank()` unknown `0` sentinel collision) lack target contracts and `[Logic]` ACs.
- [RECOMMENDED] Edge Cases (`data-driven-config.md:101-115, 171-186`): Document degenerate numeric/formatting bugs (`_signed()` `is_equal_approx` drops decimals for `|v| > 50,000` and overflows `INF`/`1e20` to `INT64_MIN`; `grade_name(NAN)` -> `"Thiên"`, `99.01` -> `"Thiên"`; `stat_precision()` lacks `> 0` invariant & drifts vs `character-stats.md`; `element_label()` `"Hỏa [Hỏa]"` duplicate and eager `e.name`).
- [RECOMMENDED] Data & State / Edge Cases (`data-driven-config.md:68, 126, 163`): Note `.pck` export packaging risk (`export_presets.cfg` untracked, `combat_bench.pck` holds 47 stale JSONs), non-deterministic unsorted `DirAccess.get_files_at()` error order, and `map_screen.gd:621` `get_modified_time()` returning `0` in `.pck`.
- [RECOMMENDED] Detailed Design / Edge Cases: Document positional coupling (`artifact_tier` vs `realms`), `_realm_index` loop missing/dup `id` hazard, `from_files()` outer-map aliasing & untyped values, explicit JSON `null` chaining hazard, `2^53` IEEE-754 integer precision ceiling, and the offline-vs-runtime schema-trust boundary.
- [RECOMMENDED] Overview / Detailed Design (Rule 12): Document the `DataRegistry` (`src/core/data/`, pure Foundation) vs `GameData` (`src/gameplay/`, multi-domain facade with hardcoded English `"%s years %s"`) layer split.
- [RECOMMENDED] Edge Cases / Acceptance Criteria (`game_data.gd:43-54`): Document `GameData.setup()` emitting 10 spurious `push_warning`s on minimal fixtures (`world_generation` fetched twice) and whether `setup()` should check `has_file()`.
- [RECOMMENDED] Acceptance Criteria (`AC-DC-01`, `02`, `06`, `07`, `11`): Add subdirectory non-traversal/content/error-clear/cleanup to `AC-DC-01`, public-API/scalar-root/unopenable-file to `AC-DC-02`, `int` wording in `AC-DC-06`, `>= 2` entries & both `realm_label` args in `AC-DC-07`, split/fixture-base `AC-DC-11` (`element_name` + `grade_name`), and add ACs for `realm_index_by_name`, `treasure`, and `capability` (Rule 7 float-to-int).
- [RECOMMENDED] Edge Cases / Follow-Up Work (`terminal_main.gd:27-32, 82-103`): Record trailing `--set` without value, `gd.file()` vs `has_file()`, and missing value-type check for `apply_override()`.
Reviewed-Content-Hash: design/gdd/data-driven-config.md ff5c1a26f83e547c716a46e5bec2320538f7a8c4
Reviewed-Content-Hash: design/registry/entities.yaml ac202b48fab3468565790c9d69ba522b729874f8
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/systems-index.md 41c9613a1e530d9fd746222c8978e21b80c6b731
Reviewed-Content-Hash: design/gdd/time-and-turn.md bbddcefe092a86dad4eaa868cc4187ad9a4e8d58
Reviewed-Content-Hash: design/gdd/world-database.md 341c60f71038ebb85a0d8966e1f0aa200ce583dc
Reviewed-Content-Hash: design/gdd/deterministic-sim-core.md 65adb8b545b1b5b2b2e490e2328330ad343fbf84
Reviewed-Content-Hash: design/gdd/save-load.md 8d7ae8aa0743e6970f4ea242abae91247f31a456
Reviewed-Content-Hash: design/gdd/balance-harness.md 6df271aa1c5afbc64eace095a016eae019cedc90
Reviewed-Content-Hash: design/gdd/debug-terminal.md ba940067d8585e45ca174dd9661b494d9775c0c3
Reviewed-Content-Hash: docs/data-schemas.md 7b229a5f0dc624c3815e9aa2a9d2c010d2908ef
Reviewed-Content-Hash: docs/architecture/architecture.md 13ff6e31898963dfbf6ebf54bb83e21fde91bacb
Reviewed-Content-Hash: docs/architecture/adr-0003-fight-based-power-ratings.md 8fe31847e7be38e8e9d40033109870ca95ee48db
Reviewed-Content-Hash: docs/architecture/adr-0006-game-session-facade.md 8c515a8911a34eaff03c8871d8e5e71e6f74c81f

---

## Review Round 2 — 2026-11-28 — Verdict: APPROVED
Review mode: full · Workflow: standard
Scope signal: M
Specialists: systems-designer, godot-specialist, qa-lead, creative-director
Blocking items: 0 | Recommended: 7
Summary: `design/gdd/data-driven-config.md` (Fix Wave 1 at commit `1f0a5fda`) resolves all 10 Round 1 Blocking items and all 7 Round 1 Recommended items, passes all 5 required `standard`-workflow sections (`0` placeholders, valid `Formulas` omission), aligns with Pillar 2 ("Every Number Is Bounded and Visible"), has `0` conflicts across 522 `design/registry/entities.yaml` entries, achieves full bidirectional alignment with all 6 sibling reverse-doc GDDs (`#2`, `#3`, `#4`, `#5`, `#33`, `#36`) and all 38 referenced GDDs + 3 quick-specs, and verifies 14/14 Baseline ACs as truthful against live `1f0a5fda` code. Unfixed `1f0a5fda` defects and unratified `INTENT UNKNOWN` choices (OQ #1–#5) are transparently documented and partitioned into Target/Follow-Up ACs, leaving zero blockers to approval. Seven non-blocking Recommended polish items (led by clarifying Godot 4.7.1 `store_var(..., false)` `EncodedObjectAsID` silent corruption at `:228` for Required ADR #5, fixing the `AC-DC-18` index `2` vs. `0` slip, tightening `AC-DC-08` fixture/14-method traceability, and adding 4 `tools/balance/` pre-session mutators) can be folded into a quick doc polish pass or carried into Required ADR #5 and hardening stories.
Prior verdict resolved: Yes

### Round 1 Blocker Verification

| R1 Item | Resolved? | Fix Wave 1 Verification (`1f0a5fda`) |
|---|---|---|
| **B1** (`null`-root JSON silent skip; `AC-DC-02`) | **Yes** | Documented as `1f0a5fda` defect in Core Rule 3 (`:81–82`) and Edge Cases (`:205, 213`); target rejection specified and tested in Target `[Logic]` `AC-DC-02b` (`:340`). |
| **B2** (Empty-array crashes, unsafe dot-access, `load_from()` failure cascade; `AC-DC-08`) | **Yes** | Core Rules 5 & 13 (`:85–86, 136–137`) and Edge Cases (`:214–217`) cover all 7 clamped/inherited accessors, all 14 unguarded dot-access methods in `game_data.gd` (exact lines verified), and `load_from()` short-circuit; partitioned into Target `AC-DC-08` (`:341`). |
| **B3** (Multi-thread immutability, mutator inventory, post-`--set` `setup()`, `make_read_only()`) | **Yes** | Hard multi-thread invariant across `BackgroundCall` (ADR-0006), `WorkerThreadPool` (ADR-0003), main UI thread, and `RatingWorkerPool._prepare()` added (`:100–108`); `map_screen.gd:156–159` and `test_fixtures.gd:19–24` inventoried; post-`--set` `setup()` + `_realm_index.clear()` in `AC-DC-14b` (`:345`); recursive `make_read_only()` in OQ #3 (`:371`). *(4 `tools/balance/` offline scripts noted as Recommended.)* |
| **B4** (`get_var(false)` JSON-only security, Godot 4.4+ `store_var()` `bool` return, atomic `.tmp` write) | **Yes** | Core Rule 9 (`:96–99`), Baseline `AC-DC-05` (`:321`), and Target `AC-DC-20` (`:351`) document JSON-only invariant, `breaking-changes.md:90` `store_var() -> bool`, and atomic `.tmp` + `DirAccess.rename_absolute()`. *(Silent `EncodedObjectAsID` nuance at `:228` noted as Recommended.)* |
| **B5** (Rule 6 `schema_version` vs `AC-DC-01/02/12`, type/range, error format, `set_file()` exemption) | **Yes** | Core Rule 6 (`:87–90`) defines finite whole-number `>= 1` predicate, exact error format, and `set_file()` exemption; `AC-DC-01`/`02` fixtures carry `"schema_version": 1`; split into Baseline `AC-DC-12a` (`:335`) and Target `AC-DC-12b`/`12c` (`:342–343`). |
| **B6** (`DataRegistry.errors` append-only in `load_json_file()`; CLI `--set` safety overstatement) | **Yes** | Core Rule 4 (`:83`), API Surface (`:177, 179`), and `AC-DC-02` (`:318`) separate `load_dir()` clear vs. `load_json_file()` append; Edge Cases (`:209, 239–242`) record `--set` lacking value-type validation (`enabled=flase` -> `"flase"`), `gd.file()` vs. `has_file()`, and trailing `--set`. |
| **B7** (Dependencies: 6 sibling GDDs, `#2`/`#3`, `#5`, `file("sects")`, `gd.file()` count, soft-coupling, ADR ref) | **Yes** | All 6 sibling GDDs (`#2`, `#3`, `#4`, `#5`, `#33`, `#36`) linked on disk (`0` stale labels); `#2`/`#3` marked zero-Config peers correcting `architecture.md:80` (`:256–258`); `#5` Hard reads synced (`:284`); `sects_members`/`sects_teaching` fixed (`:292`); `61` methods, `21` wrapped / `46` `gd.file()` verified; ADR #5 (`architecture.md:278`) consistent. *(`session()` raw-wrapper classification noted as Recommended.)* |
| **B8** (`AC-DC-04, 05, 08, 09, 10, 12` defects) | **Yes** | Exact warning + `has_file`/overwrite (`AC-DC-04`); isolated temp-file `store_var`/`get_var(false)` `[Logic]` (`AC-DC-05`); expanded `AC-DC-08`; Fixture A/B split (`AC-DC-09`); concrete `AC-DC-10` values (`1.25 -> "+1.3%"` verified on Godot 4.7.1); dynamic `DirAccess` `*.json` count `> 0` (`AC-DC-12a`). |
| **B9** (`AC-DC-13, 14, 15` defects) | **Yes** | `--data-dir` seam + unthemed `ui_hud.json`-safe fallback + `[UI]` screenshot (`AC-DC-13`); non-vacuous `combat_rules.fight_engine.enabled=false` + `terminal_main.run()` `exit 1` attribution + Baseline/Target `[Logic]` split (`AC-DC-14a`/`14b`); automated `[Logic]` static scan with explicit `map_screen.gd:616–621` mtime & 5-script/7-site UI manifest exclusions, `DEFAULT_PATH`, and `24` test callers across `6` files (`AC-DC-15`). |
| **B10** (4 edge-case gaps lacking target contracts & `[Logic]` ACs) | **Yes** | Added Target contracts and `[Logic]` ACs `AC-DC-16` (`_files.clear()`), `AC-DC-17` (zero-JSON dir), `AC-DC-18` (malformed/duplicate `id`), and `AC-DC-19` (`cong_phap_tier_rank()` `-1` sentinel + `game_session.gd:382, 4301`). |
| **R11–R17** (All 7 Round 1 Recommended items) | **Yes** | All 7 resolved cleanly: numeric/formatting bugs & `character-stats.md` Rule 15 drift (`:233–238, 390, 397`), `.pck`/unsorted scan/`mtime==0` (`:78, 165, 229–230`), positional coupling/`from_files()` aliasing/JSON `null`/`2^53`/schema-trust boundary (`:88, 91, 136, 184, 225, 243`), `DataRegistry`/`GameData` layer split (`:29–34`), `setup()` minimal-fixture `push_warning` trap (`:244, 389`), `AC-DC-01/02/06/07/11a/11b/11c` expansions (`:317–334`), and `--set` CLI gaps (`:239–242, 393`). |

Findings:
- [RECOMMENDED] Edge Cases / Core Rule 9 (`data-driven-config.md:98, 228`) `[godot-specialist]` `[creative-director]`: Clarify Godot 4.7.1 serialization failure mode for Required ADR #5 — under `store_var(..., false)` (default in `RatingWorkerPool._prepare()`), an injected `Object` does not fail `get_var(false)` but silently deserializes as a dangling `<EncodedObjectAsID#...>` in the worker process (`get_var(false)` fails with `ERR_UNAUTHORIZED` only if `full_objects = true`).
- [RECOMMENDED] Acceptance Criteria (`AC-DC-18`, `data-driven-config.md:349`) `[qa-lead]` `[systems-designer]` `[creative-director]`: Fix off-by-two array index in THEN clause — given `[non-Dictionary, missing-"id" Dictionary, {"id":"dup","v":1}, {"id":"dup","v":2}]`, the first `"dup"` entry sits at array index `2` (not `0`); rewrite to *"the array index of the first `'dup'` entry (index `2` in the GIVEN fixture) for `_realm_index`"*.
- [RECOMMENDED] Acceptance Criteria (`AC-DC-08`, `data-driven-config.md:137, 341, 388`) `[qa-lead]` `[systems-designer]` `[godot-specialist]` `[creative-director]`: Disambiguate fixture (a) vs. fixture (b) return values (`realm(0)` returns `{}` on empty array (a), not partial record (b)) and add missing-key checks for `setup(null)` plus the 9 remaining dot-access methods to match Core Rule 13's 14-method traceability.
- [RECOMMENDED] Detailed Design / Dependencies / Open Questions (`data-driven-config.md:45, 103-107, 293, 370`) `[systems-designer]` `[creative-director]`: Add the 4 offline Balance Simulation Harness (`#33`) pre-session mutators (`tools/balance/autoplay.gd:53, 56-57`, `npc_cohort.gd:15-16`, `world_census.gd:18-19`, `world_sim.gd:28`) to Rule 10's mutator inventory and `#33` Downstream bullet so ADR #5's `make_read_only()` freeze accounts for them.
- [RECOMMENDED] Acceptance Criteria (`AC-DC-04`, `data-driven-config.md:320`) `[qa-lead]` `[godot-specialist]`: Include coroutine `await` and `Callable` syntax in the gdUnit4 hint (`await assert_error(func(): reg.get_file("missing")).is_push_warning(...)`), plus optional Target AC coverage for sorted `load_dir()` error order (Core Rule 1), OQ #3 recursive `make_read_only()`, and `AC-DC-20` `.tmp` cleanup / failure-injection seam.
- [RECOMMENDED] Data & State / Edge Cases (`data-driven-config.md:167, 234, 379, 384, 390`) `[godot-specialist]`: Use consistent binary `MiB` (`12.35 MiB` / `15.78 MiB`) or decimal `MB` (`12.95 MB` / `16.55 MB`) for snapshot footprint, and refine `_signed(v)` decimal-drop threshold note (`|v| >= 10,000` drops `.1`, `|v| >= 1,000` drops `.01`, `|v| >= 50,000` drops all decimals).
- [RECOMMENDED] Dependencies / Follow-Up Work (`data-driven-config.md:260-261, 398`) `[systems-designer]` `[creative-director]`: Move `GameData.session()` (`game_data.gd:391-392`) from *Schema-coupled helpers* to *Pure raw-file passthrough wrappers*, and optionally clarify `docs/data-schemas.md` gap (`26` completely absent from the doc; `30` absent from its summary table).
Reviewed-Content-Hash: design/gdd/data-driven-config.md 10605319f875dec29f42ee77c739b39195d06e98
Reviewed-Content-Hash: design/registry/entities.yaml ac202b48fab3468565790c9d69ba522b729874f8
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/systems-index.md 41c9613a1e530d9fd746222c8978e21b80c6b731
Reviewed-Content-Hash: design/gdd/time-and-turn.md af01d4ba1f21c22fff0269b10ee4067608d7cc64
Reviewed-Content-Hash: design/gdd/world-database.md a3dac1b2cfa10d5173cf99ff9b85b1fdc41be1f2
Reviewed-Content-Hash: design/gdd/deterministic-sim-core.md d41aa70b8b3186ee13c1856dd4fcef8809f72697
Reviewed-Content-Hash: design/gdd/save-load.md 25288c602eed8b8fba1bf8815d45f0c7e429e835
Reviewed-Content-Hash: design/gdd/balance-harness.md 5ec4d5950c6d67299616c17d3d3fc1152e9b23a1
Reviewed-Content-Hash: design/gdd/debug-terminal.md b6f0a9319394d7ba569aa035286bde2db4368b14
Reviewed-Content-Hash: design/gdd/character-stats.md 4495f351685bb12a91025c1cf8eeb056b6d06d7e
Reviewed-Content-Hash: docs/data-schemas.md 7b229a5f0dc624c3815e9aa2a9d82c010d2908ef
Reviewed-Content-Hash: docs/architecture/architecture.md 13ff6e31898963dfbf6ebf54bb83e21fde91bacb
Reviewed-Content-Hash: docs/architecture/adr-0003-fight-based-power-ratings.md 8fe31847e7be38e8e9d40033109870ca95ee48db
Reviewed-Content-Hash: docs/architecture/adr-0006-game-session-facade.md 8c515a8911a34eaff03c8871d8e5e71e6f74c81f
Reviewed-Content-Hash: docs/engine-reference/godot/VERSION.md ba0a8a691aebdaf86d4b75284ecc602ff6a7951f
Reviewed-Content-Hash: docs/engine-reference/godot/breaking-changes.md c01fad937ab444eeb872a94549355eeb4f4ee216

---

## Review Round 3 — 2026-11-28 — Verdict: APPROVED
Review mode: full · Workflow: standard
Scope signal: M
Specialists: systems-designer, godot-specialist, qa-lead, creative-director
Blocking items: 0 | Recommended: 3
Summary: `design/gdd/data-driven-config.md` (Round 2 polish pass at commit `1f0a5fda`) is `APPROVED`. All 7 Round 2 recommendations are cleanly and empirically verified against live `1f0a5fda` source code and Godot `4.7.1.stable`, all 5 required `standard`-workflow sections pass (`0` placeholders, valid `Formulas` omission), `design/registry/entities.yaml` shows `0` conflicts across `522` entries, all `6` sibling GDDs changed since Round 2 (`#2`, `#3`, `#4`, `#5`, `#33`, `#36`) remain bidirectionally aligned with zero contradictions, and all `26` ACs (`14/14` Baseline PASS on `1f0a5fda`, `12/12` Target cleanly partitioned) are testable and traceable. Three minor non-blocking Recommended polish items remain (enumerating the 5 omitted pure passthrough wrappers at `:262`, adding 4 `tests/performance/` in-place mutators to Rule 10's inventory at `:103-108`, and correcting `LlmClient` -> `LlmService` at `:135`).
Prior verdict resolved: Yes

### Round 2 Recommendation & Cross-Doc Verification

| R2 Item / Audit Area | Resolved? | Round 3 Verification (`1f0a5fda` & Godot `4.7.1.stable`) |
|---|---|---|
| **R2-1** (`store_var(..., false)` `EncodedObjectAsID` nuance; `:98, 229, 380, 385`) | **Yes** | Empirically verified on Godot 4.7.1: `store_var(..., false)` -> `get_var(false)` returns dangling `<EncodedObjectAsID#...>` with no error; `full_objects=true` -> `get_var(false)` fails with `ERR_UNAUTHORIZED`. |
| **R2-2** (`AC-DC-18` index `2` vs. `0`; `:350`) | **Yes** | Fixture `[non-Dict, missing-"id" Dict, {"id":"dup","v":1}, {"id":"dup","v":2}]` accurately asserts index `2` for `_realm_index`. |
| **R2-3** (`AC-DC-08` fixtures (a)/(b)/(c), `setup(null)`, 14 dot-access methods; `:217, 342`) | **Yes** | Fixtures (a) empty arrays, (b) partial records across all `7` files / `14` unguarded dot-access methods (all 14 line numbers verified; `stat_precision:103` confirmed guarded by `.has(stat)`), and (c) `setup(null)` + `load_from()` short-circuit cleanly separated. |
| **R2-4** (4 `tools/balance/` pre-session mutators; `:45, 108, 294, 371, 385`) | **Yes** | `autoplay.gd:53, 56-57`, `npc_cohort.gd:15-16`, `world_census.gd:18-19`, and `world_sim.gd:28` verified exact (`export_cast_ratings.gd:52-58` confirmed non-mutating copy). *(4 `tests/performance/` mutators noted as Recommended #2.)* |
| **R2-5** (`AC-DC-04` gdUnit4 syntax, `AC-DC-12b` sorted order, `AC-DC-20` `.tmp` cleanup/seam; `:321, 343, 352`) | **Yes** | `await assert_error(func(): reg.get_file("missing")).is_push_warning(...)` verified against `addons/gdUnit4/`; `AC-DC-12b` ASCII order (`frac_sv`, `missing_sv`, `str_sv`, `zero_sv`) exact; `AC-DC-20` `.tmp` cleanup, `_data_file == ""`, and failure seam complete. |
| **R2-6** (Unified `MB`/`MiB` footprint & `_signed(v)` thresholds; `:168, 235, 380, 385, 391`) | **Yes** | Verified live on Godot 4.7.1: `67` JSONs = `12.95 MB` (`12.35 MiB`), `store_var()` snapshot = `16.55 MB` (`15.78 MiB`); `_signed(v)` drops `.01` at `|v| >= 1,000`, `.1` at `>= 10,000`, all decimals at `>= 50,000`, and overflows `INF`/`1e20` to `INT64_MIN`. |
| **R2-7** (`session()` passthrough & `docs/data-schemas.md` 26/30 counts; `:262, 399`) | **Yes** | `session()` (`game_data.gd:391-392`) moved to pure passthrough wrappers; `docs/data-schemas.md` `26` absent / `30` missing-from-table counts verified (`67` total). *(5 remaining pure passthrough wrappers noted as Recommended #1.)* |
| **Changed Sibling GDDs & Registry** (`#2`, `#3`, `#4`, `#5`, `#33`, `#36`, `entities.yaml`) | **Clean** | Zero contradictions across all 6 sibling GDDs updated since R2 (`time-and-turn.md`, `world-database.md`, `deterministic-sim-core.md`, `save-load.md`, `balance-harness.md`, `debug-terminal.md`), `architecture.md`, and all `522` `entities.yaml` entries (`0` hits). |

### Specialist Disagreements
None — unanimous `APPROVED` across `systems-designer`, `godot-specialist`, `qa-lead`, and `creative-director` (`creative-director` promoted `godot-specialist`'s `LlmClient` -> `LlmService` typo to Recommended #3).

Findings:
- [RECOMMENDED] Dependencies (`data-driven-config.md:262`) `[systems-designer]` `[creative-director]`: Add the 5 omitted pure raw-file passthrough wrappers (`attributes()`, `elements_file()`, `artifacts_file()`, `cong_phap_file()`, `budgets()`) to the *Pure raw-file passthrough wrappers* list so all `14` zero-key-inspection wrappers are enumerated consistently.
- [RECOMMENDED] Detailed Design — Core Rule 10 (`data-driven-config.md:103-108`) `[systems-designer]` `[creative-director]`: Add a 6th bullet for the 4 performance-benchmark scripts under `tests/performance/` (`ratings_world_run.gd:31`, `process_workers_probe.gd:38`, `fight_rate_probe.gd:10`, `tie_cost_bench.gd:7`) that mutate `gd.file("combat_rankings")["enabled"]` in place after `GameData.load_from()`, keeping the pre-session mutator inventory strictly complete for Required ADR #5's handoff freeze.
- [RECOMMENDED] Detailed Design — Core Rule 12 (`data-driven-config.md:135`) `[godot-specialist]` `[creative-director]`: Replace `LlmClient` with `LlmService` (`src/gameplay/narrative/llm_service.gd:33, 143, 161`), as `src/core/llm/llm_client.gd` performs zero `FileAccess` / `user://` I/O.
- [NICE-TO-HAVE] Follow-Up Work / ACs (`data-driven-config.md:321, 337, 342, 345, 399`) `[systems-designer]` `[qa-lead]`: Note `24` completely unmentioned vs. `26` `.json`-absent files in `docs/data-schemas.md:241`; add `preload("res://src/debug_terminal/terminal_main.gd")` hint in `AC-DC-13`/`14a`; note `setup()` `void` return wording and GDScript lambda capture boxing in `AC-DC-08`/`AC-DC-04`; add a post-OQ #3 / ADR #5 Target AC for recursive `make_read_only()` write rejection once ratified.
Reviewed-Content-Hash: design/gdd/data-driven-config.md e70a4f5d94f8b091348024073f4fccae86b9ef15
Reviewed-Content-Hash: design/registry/entities.yaml ac202b48fab3468565790c9d69ba522b729874f8
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/systems-index.md 41c9613a1e530d9fd746222c8978e21b80c6b731
Reviewed-Content-Hash: design/gdd/time-and-turn.md a872b5506d5afd0dd92da88a2b6c6483c7948cdc
Reviewed-Content-Hash: design/gdd/world-database.md 26d70d8b3186f2d95d56caacbc69b674f5cdebb4
Reviewed-Content-Hash: design/gdd/deterministic-sim-core.md d3a070b3a9036c542b9d7116573f32f457f06b75
Reviewed-Content-Hash: design/gdd/save-load.md bd47b8d27bdf64999f3eed10edda7b1e867390de
Reviewed-Content-Hash: design/gdd/balance-harness.md dd1e3287404637765cea6812aa46cf67ed269244
Reviewed-Content-Hash: design/gdd/debug-terminal.md dbd0db72331f8734883913066a619d556fa9c5a7
Reviewed-Content-Hash: design/gdd/character-stats.md 4495f351685bb12a91025c1cf8eeb056b6d06d7e
Reviewed-Content-Hash: docs/data-schemas.md 7b229a5f0dc624c3815e9aa2a9d82c010d2908ef
Reviewed-Content-Hash: docs/architecture/architecture.md 13ff6e31898963dfbf6ebf54bb83e21fde91bacb
Reviewed-Content-Hash: docs/architecture/adr-0003-fight-based-power-ratings.md 8fe31847e7be38e8e9d40033109870ca95ee48db
Reviewed-Content-Hash: docs/architecture/adr-0006-game-session-facade.md 8c515a8911a34eaff03c8871d8e5e71e6f74c81f
Reviewed-Content-Hash: docs/engine-reference/godot/VERSION.md ba0a8a691aebdaf86d4b75284ecc602ff6a7951f
Reviewed-Content-Hash: docs/engine-reference/godot/breaking-changes.md c01fad937ab444eeb872a94549355eeb4f4ee216
