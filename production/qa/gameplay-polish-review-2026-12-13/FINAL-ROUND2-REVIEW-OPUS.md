# Final Round 2 Review: Code, Gameplay, UI, Content and L10n (Opus, clean room)

- **Scope:** the live working tree against `HEAD 424313c4d`, after Wave C.5 and the final full-suite fixes.
- **Clean room:** I did not read `FINAL-ROUND2-COUNCIL-REVIEW.md` or `FINAL-ROUND2-REVIEW-CODEX.md`. Disclosure: one early repo-wide `grep` for `art_guards` printed 5 lines of the older `WAVE-C-COUNCIL-REVIEW.md`, which named the same P1 I had already found. My inputs were:
  - `git diff HEAD` and the live tree;
  - `ui-crawl-wave-c.json` and `world-sim-60y-seed11.md`;
  - my own `WAVE-C-REVIEW-OPUS.md`, for the closure baseline.
- **Read-only:** I changed no game code, data, test or `.po` file and committed nothing. This report is the only file I wrote.

## Overall verdict: **PASS within the audited scope** (no blockers; one P2 and seven P3 polish items)

| Severity | Count |
|---|---|
| **P0** | **0** |
| **P1** | **0** |
| **P2** | **1** |
| **P3** | **7** |

Wave C.5 closed both of my prior P1s cleanly:
- **P1-1 (inert guards):** per-art guards and Plain-Row priority now reach every fight path through one shared compile pass. A seeded test shows a guarded art casting later than the unguarded baseline, with the same result on a repeat run.
- **P1-2 (one-click retirement):** Peaceful Retirement is now an armed two-step on both surfaces.

All six prior P2s are closed or reduced to residual wording.

The one new P2 is a Vietnamese leak in the discovery-clue toasts: English text, raw ids and raw reason codes. The P3s are mostly:
- residual jargon;
- a latent schema-parity gap in the build-file compilers;
- hardcoded tuning numbers;
- three carried-over P3s: guard and order result text never rendered from its key, inline Vietnamese fallbacks, and UI crawl coverage.

**Gates I ran myself:** `python -I tools/run-tests-balanced.py` on 7 units (`wave_a1_telemetry_parity_truth_test`, `wave_b1_session_integration_test`, `wave_b2_query_and_delta_test`, `wave_c2_buildcraft_ui_test`, `wave_c3b_domain_windows_test`, `wave_c4a_live_router_wiring_test`, `tests/integration/ui/ui_frontend_rule_test`) gave **PASS: 65 cases** (jobs=4, wall 69.3 s). I also ran a Python scan comparing `en.po`/`vi.po` against HEAD.

**Gates not re-run (taken as reported):**
- the full 438-unit / 3,371-case sweep;
- `verify_wasm.cjs` and `export_cast_ratings --check`;
- `run_l10n_ci.py` and `crawl_ui.gd`;
- `world_sim.gd` (I read the committed report only).

---

## Part 1: Closure of my Wave C findings

| ID | Finding | Status | Evidence |
|---|---|---|---|
| **P1-1** | Per-art guards and Plain-Row order saved but never used in a fight | **Closed** | See "P1-1 closure detail" below. |
| **P1-2** | Peaceful Retirement in one click | **Closed** | `tribulation_screen.gd:2071-2131` `_build_retire_control`: the first press only arms (`:2122-2124`). The armed row shows "This permanently ends this life. Confirm?" plus Confirm and Cancel (`:2075-2118`). It is used by both the Ascension bar (`:2023`) and the embedded panel (`:2239`), both with the ADR-0005 tip (`_peaceful_retirement_tip`, `:2041-2051`). `_armed_retire` resets on a new view (`:295`) and on reset (`:271`, `:279-280`). Remaining polish: P3-3. |
| **P2-1** | R-12 raw `LT`/`CP` and designer math | **Mostly closed** | My scan of the 671 new or changed `msgstr`s finds 0 `LT`/`CP`, 0 emoji, 0 `{x}s` used for seasons, 0 `executable`/`hypothetical`, 0 `logarithm`/`soft-knee` in `msgstr`. What remains is P3-1. |
| **P2-2** | 3 missing `ui.trib.ascension_*` keys | **Closed** | All 3 keys, plus the 5 new retire keys, are in both `en.po` and `vi.po`. `ascension_alert_title` is now "Lv {req} …" and the caller passes `{"req": req_lv}` (`map_screen.gd:12980`). Parity: `en.po` and `vi.po` each hold 6,421 `msgid` lines (6,420 entries plus the header), 0 keys only in EN, 0 only in VI, 0 placeholder mismatches. |
| **P2-3** | Diagram node warnings in English with raw tags | **Closed** | `formation_board.gd:315-337` builds the text through `ui.formation.warn_scope_mismatch[_generic]` / `warn_adj_tag_unmet[_generic]` (present at `en.po:18930-18957`). The English strings at `game_query.gd:6880/6903` remain only as the DTO's `message` fallback. |
| **P2-4** | Subtree respec stops growing at 10 marks and 3 pills | **Closed** (ruling satisfied) | `dao_do_tree.gd:972-994` is linear to the knee, then `knee + 3.6·ln(1+extra/4) + 0.05·extra`, strictly increasing with no ceiling. Pills: 3 for 9–22 marks, 4 for 23–50, 5 for 51–126, and growing beyond. "(capped)" is gone from the copy. The curve is very flat (a 100-mark prune costs about 26 units against 100 leaf by leaf), but that is a tuning matter, not a cap. Its coefficients are hardcoded (P3-4). |
| **P2-5** | 48-fight benchmark run synchronously on the UI thread | **Closed** | `map_screen.gd:5747-5760` runs it through `_job.start(GameQuery.benchmark_vs_reference)`. Both readers return `{"_async": true}` (`:1933-1937`, `:2163-2167`). The result routes back through `_on_benchmark_done` (`:1129`, `:5763-5776`), and the button shows "Running benchmark..." and is disabled while busy (`dao_do_screen.gd:1949-1967`). The off-thread `cache_put` (`game_query.gd:9900`) follows the same pattern as existing `session.run` jobs. Unproven residual: if a reader is hit while `_busy()` (for example while `turn.resolving`), it returns `{}`, which `run_benchmark` passes to `show_benchmark_result({})` (`dao_do_screen.gd:1100-1107`, `character_window.gd:690-697`) and an empty panel is drawn. I did not show this is reachable from the UI. |
| **P2-6** | Several cinnabar `CommitButton`s in SectWindow | **Closed** | Per-card, lever, Atone and Claim/Challenge buttons no longer use `CommitButton`. What remains is the armed confirms (`sect_window.gd:2017, 2132, 2258, 2410`; only one is armed at a time) and the eligible Promote button (`:897`), which predates this work (HEAD `:811`). |
| P3-1 | `way_effect_not_run` never injected; badge reads `Loc._gd` | **Closed** | `GameQuery.way_effect_not_run_map(session)` is assigned at `map_screen.gd:1162, 2147, 6561, 9264`. |
| P3-2 | Guard and order result lines in English | **Open** | `game_session.gd:6978` and `:7029` now return `text_key`, but no UI code renders an action's `text_key`. The only `text_key` readers in `src/ui` are history-event paths (`map_screen.gd:14649`, `loc.gd:604`). Players still see `lines`: "Updated guard condition for %s." (`:6984`) and "Updated Plain-Row priority order for %s." (`:7031`), in English with the raw art id. Carried as P3-7. |
| P3-3 | "Lv 110" hardcoded in copy | **Closed** | `retire_peacefully_tip_lv` / `attempt_ascension_tip_lv` / `ascension_alert_title` take `{req}`. |
| P3-4 | `SAFE_ROADS_HAZARD_WEIGHT` hardcoded | **Closed** | `travel.gd:31-38` reads `safe_roads_hazard_weight` from `travel_rules.json`. |
| P3-5 | Missed-Cast rows: raw brackets, mouse-only wording, id-based names | **Closed** | `fight_screen.gd:7359-7400`: coloured reason pill, localized art name first, heading "select to seek" (`en.po:17695`). One nit remains: the fight-log "holds" line still wraps the localized tag in literal brackets (`fight_screen.gd:7761`). |
| P3-6 | Inline Vietnamese fallbacks duplicate `.po` text | **Open, grew** | Carried as P3-5. |
| P3-7 | Crawl skipped the Ascension screen and the Lenses | **Open** | Carried as P3-6. |

### P1-1 closure detail

**One shared compile pass:**
- `FighterCompiler.apply_art_guards_and_plain_order_to_build` (`fighter_compiler.gd:1228-1306`) is called from three places:
  - `character_build_file` (`:1121`, the last step, after the Track C alt/jade art swaps at `:1118`);
  - `_compile_swap_variant` (`:2034`);
  - `BuildFileCompiler` for top-level keys (`build_file_compiler.gd:661-674`).
- Guards are validated through `EffectCompiler.compile_conds` (`:1130-1199`), allow at most 2 conditions, and accept `fight.time` as an alias of `time`.
- Guards are **appended** to library guards, and `has_user_guard = true` is set (`:1255-1266`).
- The order is a stable sort over regular arts only. Talisman, free-slot and unlisted arts keep their place (`:1268-1304`).

**Every regular art is covered:** every art entry that `character_build_file` emits is `{"lib": id}` (`:352-418, 843-849, 1021-1030, 1388-1424, 1948-1957`). `_art_entry_id` resolves it, so rolled, technique-granted and alt arts are all matched, not only hand-picked library arts.

**Diagrams do not undo it:**
- A diagram `gate` node **appends** its guard (`diagrams.gd:726-728`).
- `_copy` keeps `has_user_guard` (`:791-799`).
- Node placement goes by art **id**, not array index (`:620-646`), so the reorder cannot move node bonuses onto the wrong art.

**Native engine:**
- C++ honours `has_user_guard` by skipping the built-in 0.4 AI guard (`fight_engine.hpp:2849-2850`).
- It accepts `guards` / `has_user_guard` on art entries (`build_compiler.hpp:341-346, 2331, 4082, 4132`).
- Every native `compile_build_file` caller is fed by a dict that already has the guards folded into its art entries:
  - `rating_service.gd` (`character_build_file` at `:602/800/1346`, compiled at `:1295`);
  - `rating_worker.gd:215` (the batch's `builds` are filled from those same dicts, `rating_service.gd:1380-1385`);
  - `market_eval.gd` and `market_auctions_bidding.gd` (`build_swap_baseline` / `character_build_file_with_item_swap` / `character_build_file`; `market_eval.gd:421, 1192`, `market_auctions_bidding.gd:140-182`).
  
  So Power Rankings, live fights and the benchmark all see the same guarded build.

**Cache and tests:**
- The benchmark cache key includes both flags (`game_query.gd:9839-9856`), asserted in `wave_b2_query_and_delta_test.gd:1759-1770`.
- The seeded live fight test is `wave_a1_telemetry_parity_truth_test.gd:640-795` (it passed in my run). It covers:
  - the guarded cast coming later (`:740`);
  - the same result on a repeat run (`:741-742`);
  - the miss reason being `guard` (`:737`);
  - the reorder changing the first cast (`:771`);
  - the swap baseline (`:776-779`);
  - the BuildFileCompiler top-level keys (`:781-794`).

### Seams named in the brief

- **`preview_heir_estate`:**
  - `game_query.gd:10347-10352` calls `session_succession.gd:1225-1304`.
  - It uses only `peek_record` / `peek_purse`, plus a `Character.from_dict` clone for the re-attune fee.
  - It shares `_plan_continue_heir_estate` with the real settlement.
  - Preview and settlement compute affordability the same way: settlement calls `sync_purse(heir)` before `from_dict` (`:749-751`) and then charges `new_p.linh_thach` (`:2137-2141`).
- **ADR-0006 purity:** I scanned every added line of `game_query.gd`, `query_market.gd` and `query_great_projects.gd` for `db.put`, `get_record`, `sync_player`, `_bump_state_revision` and assignments to purse or player fields. The only hits are mutations of local clones (`game_query.gd` displaced-slot simulation on `clone_c`) and local ctx dicts (`query_market.gd`). `ui_frontend_rule_test` passes.
- **`set_diagram_preset`:** accepts `preset_id` / `diagram_id` / `id` (`map_screen.gd:5673-5693`).
- **Async fight-prep clear:** `_clear_fight_prep_async` and the `_flush_deferred_async_jobs` queue (`map_screen.gd:5733-5788`) serialize against `_job` and `_job_kind`.

---

## Part 2: New findings

### P2-1 · L10n (R-12) · Discovery-clue toasts are English with raw ids and raw reason codes · Confirmed

**Evidence:**
- `game_session.gd:2495`: `"Cannot corroborate clue '%s': %s." % [clue_id, rsn]`, where `rsn` is a raw code such as `contact_not_local`, `contact_hostile`, `repeat_witness` or `insufficient_linh_thach` (`discovery.gd:342-388`).
- `game_session.gd:2514/2518`: `"Cannot discard clue '%s': %s."` and `"Discarded discovery clue '%s'."`, where the clue id can be the raw `slot|region` form (`discovery.gd:438-450`).
- The success lines are English prose: `discovery.gd:420` "… shakes their head—that rumour does not match local records; you mark it false." and `:433` "… confirms the local rumour and narrows your search area."
- MapScreen shows `lines[0]` directly as a toast (`map_screen.gd:3592-3596`), with no `text_key` path.

**Why this matters:** this action is new in this cycle, and it is the main feedback for the corroborate and discard buttons. A Vietnamese player sees English plus snake_case codes, the R-12 failure that P2-3 fixed for diagram warnings.

**Fix:**
- Return `text_key` + `params` from `corroborate_clue` / `discard_clue`. Use `ui.discovery.corroborated_true` / `_false` with `{npc}`, and one key per refusal reason.
- Show the localized clue label (region name plus place kind), never the id.
- Have `_on_clue_action_done` render `text_key` first. No action path does this yet (see P3-7), so add one shared helper for both.
- Why P2 and not P3 like P3-7: these toasts show raw snake_case reason codes and raw `slot|region` ids, not just English prose.

### P3-1 · L10n/Content · Residual review jargon in player copy (rest of old P2-1) · Confirmed

**Evidence** (new or changed `msgstr`s; the same line numbers in `vi.po`):
- `ui.char.sustain_capped_tag` "CAP" (`en.po:17373`).
- `ui.dao_do.benchmark_bucket_detail` "… OOM {oom}%" (`:17397`). "OOM" is engineering shorthand; Vietnamese correctly writes "Cạn khí".
- `ui.item_card.matching_mods_label` "Matching mods" (`:18090`) and `ui.side_tree.preserved_r` "Preserved (R{rank}, dormant): {mods}" (`:18597`).
- The breakthrough-extras family keeps "pp" and "(uncapped)":
  - `ui.preflight.bt_overflow_backlash_rule` (`:18261`), `bt_overflow_backlash_active`;
  - `bt_soft_knee_current` (`:18264`), `bt_soft_knee_pill[_overflow]`;
  - `ui.perk.note.dao_cot.1_soft_knee` (`:18195`), `co_ngoc_tan_hon.0_soft_knee`.
- `vi.po` keeps "pp" verbatim, for example "1:1 tới 6.0 pp". A Vietnamese player does not read "pp" as percentage points.

**Fix:**
- Write "%" or "điểm %" in player copy.
- Replace "CAP" with a word such as "Ceiling" / "Trần" or an icon.
- Replace "OOM" with "Ran dry".
- Replace "mods" with "modifiers" / "lines".
- Drop "(uncapped)": the absence of a ceiling needs no label.
- Scope: my scan covered only new or changed entries, so keys from before this work were not checked.

### P3-2 · Native parity / tests · The build-file schema now differs between GDScript and the C++ and Python compilers · Confirmed (latent)

**Evidence:**
- `build_file_compiler.gd:49-50, 154-155` accepts top-level `art_guards` / `plain_order`.
- C++ `is_allowed_build_key` (`build_compiler.hpp:299-306`) does not include them, and the strict check at `:4503-4511` refuses any unknown key ("field art_guards is not compiled for a Character"), even though its own comment claims "strict parity with BuildFileCompiler._KEYS_SET".
- The Python key set (`tools/design/combat_sim/fight.py:171`) lacks them too.
- `tests/parity/compile/compile_cases.json` has 0 guard cases.
- The live test compiles the profile in GDScript and then runs it through `FightBackend.run`; the test itself never asserts that native is available. Native compile of a user guard (`guards` + `has_user_guard` on a `lib` entry) is never exercised.

**Why only P3:** no shipped path hands a top-level-key build to the native compiler today, because every caller passes the already-folded `character_build_file` output (see the P1-1 closure detail). It breaks as soon as a saved, exported or site build carries those keys.

**Fix:**
- Either add both keys to C++ `is_allowed_build_key` and `fight.py` with the same fold, or drop them from the GDScript top-level schema and keep the fold internal.
- Add a `compile_cases.json` case with a `foe.hp_share` user guard plus a reorder, so the GDScript, native and Python compilers are checked against each other.

### P3-3 · UI (R-3, gamepad) · The armed Peaceful Retirement row has two cinnabar commits and no focus target · Confirmed / Plausible

**Evidence:**
- When the Ascension bar is armed, Confirm Retirement is a `CommitButton` (`tribulation_screen.gd:2099`), next to Attempt Ascension, also a `CommitButton` (`:2032`). The embedded panel shows the same pair (Confirm `:2099` via `:2239`, `a_btn` `CommitButton` `:2240-2251`). That breaks R-3's limit of at most one per window. The embedded panel sits on the breakthrough confirm screen, whose own confirm (`:1469`) is a third primary action there.
- Arming calls `_rebuild_inplace()` (`:286-289`), which frees the pressed button. Unlike SectWindow's armed rows (`focus_later(ca_b)`, `sect_window.gd:2020, 2135`), nothing focuses Cancel or Confirm afterwards. `first_focus()` returns `_primary_focus`, which is Attempt Ascension (`:2038`), so a keyboard or gamepad user can lose focus or land on the other commit. **Plausible**: I did not run this at runtime.

**Fix:**
- While retirement is armed, render Attempt Ascension with the default style, or disable it.
- `focus_later(cancel_btn)` in the armed branch, so a stray confirm press backs out safely.

### P3-4 · Code (data-driven rule) · New tuning numbers in gameplay code have no data override · Confirmed

**Evidence:**
- `discovery.gd`:
  - `CORROBORATE_LT_COST := 5` (`:28`; only an `opts` override, `:384`) is a flat 5 Spirit Stones at every realm.
  - `CORROBORATE_FRIENDLY_THRESHOLD`/`HOSTILE` ±30 (`:29-30`).
  - `DEBUNK_COVERAGE_THRESHOLD 0.85` (`:24`).
  - `MIN_COVERAGE_PER_SEARCH 0.40` (`:26`) with a literal `0.54` upper bound (`:170`).
- `families.gd:209` `PLAYER_CHILD_MIN_AGE_GAP := 12.0`.
- `event_engine.gd:19` `REALM_MATCHED_PULSE_WEIGHT_MULT := 3.0` (returned directly, `:405`).
- `dao_do_tree.gd:984-994`: the subtree-respec coefficients `3.6`, `4.0`, `0.05` and the pill curve `12`/`6`. Only the knee is data (`respec_subtree_cap_mult`).

**Compare:** the same wave moved `safe_roads_hazard_weight`, `overflow_mitigation_k`, `q_extras_soft_knee_frac` and the post-seclusion and heart-demon thresholds into JSON with a constant fallback. These were missed.

**Fix:** use the same `cfg.get(key, CONST)` pattern, with the keys placed in `discovery` / `session_actions` / `dao_do_side_trees.json`. Consider scaling the corroborate fee with realm (or with `respec_cost_lt`), so it is not trivially cheap late in the game.

### P3-5 · L10n debt · Inline Vietnamese fallbacks keep growing (carried from old P3-6) · Confirmed

**Evidence:** `_t_or(key, en, vi)` calls number 86 in `sect_window.gd` (71 at Wave C, 0 at HEAD), 75 in `tribulation_screen.gd` and 47 in `succession_screen.gd`. Every key exists in `vi.po`, so the inline Vietnamese text is dead and will drift. `zh_CN.po` holds 5,013 `msgid`s against 6,421, so for keys it lacks, zh_CN falls back to the inline English literal.

**Fix:** collapse these to `_t(key)` and run the routine zh_CN incremental sync (`translate_zh_batch.py plan --changed-only`) when the user asks.

### P3-6 · QA coverage · The UI crawl still covers neither the Ascension screen nor the Retire confirm row (carried from old P3-7) · Confirmed

**Evidence:**
- `ui-crawl-wave-c.json` has `screens_visited_count` 675 and `layout_findings_count` 5, the same counts as at Wave C, with 0 `ascension`, 0 `lens` and 0 `retire` contexts.
- The Wave C.5 changes to these surfaces (the armed retire row at 200–210 px button widths in an `hflow`, plus the Vietnamese prompt "Điều này sẽ kết thúc vĩnh viễn kiếp này. Xác nhận?") are therefore unchecked for layout at 1280×720.

**Fix:** add `TribulationScreen.MODE_ASCENSION` (with `_armed_retire` on and off) and each Strategic Lens toggle to `crawl_ui.gd`. Keep the retained screenshot in `production/qa/evidence/`, which the coding standards require.

---

### P3-7 · L10n/Code · Guard and order result text is returned as a key but never shown from it (old P3-2, still open) · Confirmed

**Evidence:**
- `set_art_guard` / `reorder_plain_art` return `text_key` (`game_session.gd:6978, 7029`).
- No action-result path in `src/ui` reads `text_key`. The only readers are history events (`map_screen.gd:14649`, `loc.gd:604`). The English `lines` with raw art ids (`:6984`, `:7031`) are what reaches the player.

**Fix:** add one shared action-result renderer that prefers `text_key` + `params` (with the localized art name) over `lines`, and use it for these two actions and the clue actions in P2-1.

## Observations (not counted; outside this wave)

- **World-sim macro drift, already present before this work** (`world-sim-60y-seed11.md`, year 1260, against targets 3,882 / 844 / 220 / 50 / 4):
  - the census is 3,562 / 1,090 / 294 / 51 / 3, so Trúc Cơ is +29 %, Kết Đan +34 % and Hóa Thần is 3 against 4;
  - one price band sits at `P_max` for 236 seasons in a row, and the pill and special world means (1.79 / 1.60) are above the 0.9–1.15 band.
  
  Earlier runs show the same middle-realm surplus: `production/qa/evidence/provinces-runtime/stage9/sim-11/12/13.md` (Trúc Cơ 1,026–1,181 against 844) and `world-economy/sim-101.md` (1,055 / 280, and the same 236-season streak). So this is not a C.5 regression. Those runs use other seeds or other target tables, so I do not compare them number for number.
  
  Under the "hold the macro targets" ruling, this deserves its own balance pass. Other measures are within their bands: money growth −0.2 %/yr, ledger |gap| 2.45e-07, living population 4,999–5,000.
- **Clue corroboration is a sure oracle:** any neutral local contact reveals with certainty whether a clue is true, in 0 seasons, for 5 Spirit Stones or free (`discovery.gd:383-433`). The design (Council P1-8) intends this, so I do not file it. It does make "always corroborate before searching" the dominant play, which removes most of the uncertainty that false clues create. The user may want the contact's reliability to depend on relationship or realm.

## Not audited (time-boxed)

- The 284-line `fight_engine.hpp` diff, `fight_wasm_api.cpp`, `verify_wasm.cjs`, and the regenerated `tests/parity/expected/t*.json` and `cast_ratings.json`. I checked only the `has_user_guard` and guard seams above. **Native/WASM parity beyond those seams is not verified by this review.**
- Wave C1 act-transition ribbons and hold badges, Build Seeds, Lenses data, `formation_power_pct` math, Sustain Telemetry numbers.
- Wave C3b Great Wonders, Evergreen Cycles/Tournament and Continental Auctions logic beyond signatures.
- Most of the 727-line `event_resolver.gd` diff. I re-checked only that the Wave B.5 seams are still present: the `ascension_requires_tribulation` flag (`:707, 934`) and the `quest_boons` `already_held` dedupe (`:2537-2553`).
- Runtime and visual checks of any screen: no Godot window was launched for screenshots.

## Tally

| Severity | IDs | Count |
|---|---|---|
| P0 | — | 0 |
| P1 | — | 0 |
| P2 | P2-1 | 1 |
| P3 | P3-1 … P3-7 | 7 |
