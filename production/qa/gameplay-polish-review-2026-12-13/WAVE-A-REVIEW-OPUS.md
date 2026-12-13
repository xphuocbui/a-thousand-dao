# Post-Wave A Review — Content, Gameplay & Code (Opus, clean-room)

- **Date:** 2026-12-13
- **Scope:** every uncommitted Wave-A change in the working tree against `HEAD` `424313c4d` (116 tracked files, +68,835 / −57,824; 8 new untracked test files). Lanes A1–A5.
- **Reviewer:** Claude Opus 5.5 (main) plus five read-only lane sub-reviewers (one per lane, Opus). Every finding a sub-reviewer cited was re-checked against the working tree by the main reviewer. A script checked each cited `path:line` against the file, and the live-path P1s were read by hand.

## Overall verdict: **NEEDS FIXES**

| Severity | Count |
|---|---|
| **P0** | 0 |
| **P1** | 11 |
| **P2** | 33 |
| **P3** | 20 |

**No P0.** Nothing mints or destroys spirit stones, the new tests found no save break, and turning on the fight log never changes a fight result.

**Why Wave A still needs fixes:**
1. **It breaks the existing test suite.** Three existing test files fail (6 cases). CI is a merge gate, so this blocks the merge on its own.
2. **Much of the feature set is unreachable.** Several things the brief calls "live" either have no caller at all (about 30 new public APIs) or no code path at all (the rank-scaled stipend, the Beast Tide encounter multiplier, the side-tree refunds).
3. **Three live-path bugs ship today, whatever happens with wiring:**
   - the breakthrough backlash cut leaves out pill grade;
   - the side-tree control gate is judged on a half-built StatSheet;
   - the Python design compiler never sets the new Heaven's Rule keys.
4. **Re-exporting will undo work.** Three generated data files were edited by hand, and the next export will revert them.

---

## 1. Method and coverage

### Clean-room
- **Not read:** no `WAVE-A-*` file, `REVIEW-CLAUDE-OPUS.md`, `REVIEW-CODEX-ASTRA.md` or `council-0*.md` was opened.
- **Read, for scope only:** `COUNCIL-SYNTHESIS.md` (not a Wave-A file), to see what each lane was asked to wire. A repo-wide `grep -l` listed two `WAVE-A-*` file *names* in its output; their contents were not read.

### Tests run (headless, `tools/run-tests-balanced.py`; no GUI window opened)
- **Wave-A tests:** the 8 new files plus the 9 touched files: **PASS, 138 cases / 17 units.**
- **Regression probe:** 3 existing files: **FAIL, 6 failures + 1 error.** See P1-01.
- **Full suite (`--all --jobs 6`):** see §5.

### Static checks run
- `tools/design/world/spatial_words_check.py`:
  - run through a wrapper on `tribulation_bosses.json` and `tribulation_rules.json`: **0 records hit in rule fields**;
  - `--shipped` hits on Heaven's Rule records all already existed (not from Wave A).
- `tools/design/world/merge_act11_tribulation.py --check`: **PASS, but `changed=True`** for `tribulation_bosses.json`, `tribulation_rules.json` and the en/vi boss overlays. See P1-10.
- `compile_cases.json` compared with HEAD, cases matched by `input`: **only 13 of 160/164 cases match**, because the item deal moved. Of those 13, one changed, and only in `unmodelled`. Real compile drift in the other 147 regenerated cases **cannot be checked** from this diff.
- `dao_do_map.json` content hash recomputed from `design/dao-do/content/` by the A2 sub-reviewer: it reproduces the *old* hash, not the new `719be464…`.

### Thin or no coverage
- `cast_ratings.json` (324-line diff) and `items_artifacts.json` (6 lines): sampled only.
- DLL, Python `.so`/`.dll` and `fight_core.wasm` freshness against the C++ source: not rebuilt. The WASM diff was trusted, but see P2-33 on `site/data/wasm_lib.json`.
- The money-ledger invariant was read statically. The `money_conservation_test` integration suite runs inside the full suite (§5).
- `native/fight_core/wasm/verify_wasm.cjs` was not run.
- The new `SectMembers.expel_member` was not compared with the existing leave and desertion cleanup (master/disciple ties, quests, residence).

---

## 2. Findings

Format: **ID · Severity · Category · Lane**, then evidence, root cause and fix.

### P1 — Must fix before merge

**P1-01 · P1 · Code/QA · A3+A5 — Wave A breaks existing tests (CI merge gate)**
- **Evidence (headless run):**
  - `tests/integration/tribulation/tribulation_run_test.gd:416`: `15 live tribulation bosses: expected <15> got <23>`.
  - `tests/unit/fight/vfx_sfx_recipe_test.gd:3181`: expects 15 bosses.
  - `tests/unit/fight/vfx_sfx_recipe_test.gd:3203`: `vfx_recipes`/`sfx_recipes` lack `tk_asc_kim_cuong_thien_hinh`.
  - `tests/unit/fight/vfx_sfx_recipe_test.gd:3206`: the `Invalid access to property or key 'tk_asc_kim_cuong_thien_hinh'` error.
  - `tests/integration/quests/quest_session_dialogue_test.gd:183` (AC-QS-154): `no_work` expected, `accept` returned, because `assets/data/quest_rules.json:102` raised `offers_per_season` from 1 to 3.
  - `tools/site/export_codex.py:2902` also hard-requires exactly 2 tribulation steps and 15 bosses.
- **Root cause:** 8 bosses and a 3rd step were added, and the offer limit tripled, without updating the tests, the VFX/SFX recipe tables or the codex exporter that depend on them.
- **Fix:**
  - Add VFX/SFX recipe entries for the 8 `tk_asc_*` bosses.
  - Make the boss-count tests data-driven, for example "every boss has a recipe", rather than `== 15`.
  - Update `export_codex.py` for 3 steps.
  - Decide AC-QS-154: either update the test and `design/gdd/quests.md:499` to 3, or revert to 1.

**P1-02 · P1 · Gameplay/Code · A3 — Live breakthrough backlash cut leaves out pill grade, while the player is shown the full figure**
- **Evidence:** `src/gameplay/session/game_session.gd:6760` and `:6781` (Thiêu Thọ retry) call `CultivationRules.resolve_attempt(...)` without `pill_rank`. The default -1 becomes `maxi(0, pill_rank)` = 0 at `src/gameplay/cultivation/cultivation_rules.gd:622`. Meanwhile `breakthrough_chance` builds its displayed lines with the real `rank`. The doc comment at `cultivation_rules.gd:573` ("defaults remain 100% compatible") is wrong.
- **Root cause:** the new `pill_rank` parameter is optional, and the only live caller was not updated.
- **Effect:**
  - Pill quality (1.5 pp per grade, up to 7.5 pp) is left out of `overflow_pp`. That is usually the largest single extra.
  - The player is told a larger "-X % backlash" than the one applied.
  - The Wave-A tests always pass `pill_rank = 5`, so they hide this.
- **Fix:**
  - Pass `pill_rank = rank` at both call sites.
  - Make `pill_rank` required when `is_pill`.
  - Add a test through the session path, or through the default argument.

**P1-03 · P1 · Code · A2 — Item side-tree control gate runs on a half-built StatSheet**
- **Evidence:**
  - `src/gameplay/character/stat_sheet.gd:520` calls `SideTree.add_mods_to_sheet` in Phase 1. The control cache is only set in Phase 7 (`:603`, `:650`).
  - With no cache, `src/gameplay/dao_do/side_tree.gd:258` calls `CombatPower.controlled(c, gd, db, sheet)` on the partial sheet.
  - `EquipSlots.extra_limit` (`src/gameplay/items/equip_slots.gd:297-304`) reads `sheet.total("artifact_slots")` and `than_thuc_pct`, which later phases add (masteries, Ways, công pháp, traits, tribulation).
  - The UI path `src/gameplay/session/game_query.gd:4763` calls `trees_for` with no sheet, so control is judged on a blank `StatSheet.new()` (`side_tree.gd:260`).
- **Root cause:** a gate that depends on the final control set is evaluated before that control set exists.
- **Effect:**
  - An item that Phase 7 controls can be judged "overflow". Its side-tree stats then silently drop out, and the Đạo Đồ UI can show it as dormant.
  - There is also a loop: side trees can grant `artifact_slots`.
  - The tests only use a fully built sheet or no sheet at all.
- **Fix:**
  - Apply item side-tree mods after Phase 7 using the cached control, or compute control once with the final capacity.
  - Use `has_valid_cached_control(c)` instead of "cache not empty".
  - Have `trees_for`/`game_query` pass the built player sheet.

**P1-04 · P1 · Code (parity) · A1 — The Python build compiler never sets the new Heaven's Rule `first.`/`second.` keys**
- **Evidence:**
  - `assets/data/combat_effects.json:68169` (and siblings) now read `own.life.prep.thien_dao_rule.first.*`; `:95836` and siblings read `.second.*`.
  - `tools/design/combat_sim/fight.py:809` (`_apply_prep_choices`) is unchanged. It writes only `prep.thien_dao_rule.<opt>` and `.count` (`:827-844`, `:846-852`).
  - C++ (`build_compiler.hpp`) and GDScript (`build_file_compiler.gd`) were both updated and agree with each other.
- **Root cause:** the change reached two of the three compilers. No `compile_cases` entry uses `thien_dao_rule`, so the parity suite cannot catch it.
- **Effect:** every build compiled by fight.py (design sim, round robin, `export_reference_fighters`) loses Heaven's Rule entirely. The "no rule picked" fallback does not fire either, because `prep.thien_dao_rule` = 1.
- **Fix:** port the `first.`/`second.` lines (with the same dedupe/first-seen order) into fight.py's string and list branches, and add a compile parity case with one pick and one with two.

**P1-05 · P1 · Code/Integration · A2/A3/A4/A5 — 25 new public entry points are not reachable from any session, UI or tick path**
For each function below, `grep -rn "<fn>(" src/ assets/data/session_actions.json` (`.gd`/`.json`/`.tscn`, `func` lines excluded) finds either nothing or only calls inside the same uncalled chain. Examples of such internal calls:
- `resolve_head_trial → promote_to_head`
- `resolve_player_tournament_challenge → can_enter_tournament`
- `ascension_preview → inspect_loadout_warnings`
- `estimate_journey_risk → beast_tide_modifiers_for_region → get_active_cycles`

`tribulation_rules.gd:633` says outright that the preview is meant for a "Wave B `GameQuery.ascension_preview()`", so the wiring is evidently planned for Wave B.

| A2 | `DaoDoTree.respec_subtree` (`dao_do_tree.gd:1039`), `DaoDoMastery.unallocate_mastery` (`dao_do_mastery.gd:976`), `DaoWay.unallocate_way_node` (`dao_way.gd:2987`) | The `tay_mach_dan` pill is advertised for 5 respec kinds that the player cannot reach. `ui.dao_do.way_nodes_permanent_note` (`dao_way.gd:1254`) still says Way nodes "cannot be unallocated". |
| A3 | `TribulationRunner.run_ascension`, `ascension_preview`, `should_trigger_ascension`, `TribulationRules.inspect_loadout_warnings`, `CultivationRules.breakthrough_preview` | No Ascension tribulation and no omen checklist in play. `game_session.gd:6594`'s preview never shows the mitigation lines. |
| A4 | `lever_vassal_decree` (`sect_politics.gd:4144`), `lever_nudge_dial` (`:4282`), `lever_petition_thien_xu` (`:4394`), `evaluate_enforcement` (`sect_members.gd:392`), `atone_expulsion` (`:549`), `promote_to_head` (`:1004`), `resolve_head_trial` (`:1101`), `pavilion_manuals_for` (`:1165`), `SectEconomy.treasury_stock_for` (`sect_economy.gd:608`) | Expulsion never fires. Rule 28's `pending_head_succession` is written but never read. There is no purchase path for the pavilion or the treasury. |
| A5 | `EvergreenWorldCycles.can_enter_tournament` (`evergreen_world_cycles.gd:1683`), `resolve_player_tournament_challenge` (`:1762`), `get_active_cycles` (`:99`), `Travel.estimate_journey_risk` (`travel.gd:978`), `QuestRules.estimate_remaining_seasons` (`quest_rules.gd:224`), `Discovery.corroborate_clue` (`discovery.gd:292`), `discard_clue` (`:391`), `QuestService.board_rumor_leads`; `safe_roads` is never set by any caller | Every tournament settles on its own. Risk, ETA and clue tools never appear. |

- **Root cause:** the lanes shipped the domain layer only. `COUNCIL-SYNTHESIS.md` framed GP-03/06/09/10 and D4 as "wire into live gameplay", and no session action or UI hook was added.
- **Fix:** either land the `GameSession` actions, `GameQuery` reads and season-tick hooks in Wave B, and rate the latent P2s below at that point, or re-label these items in the tracker as "API only, not shipped". The latent findings below become live the moment wiring lands.

**P1-06 · P1 · Gameplay · A5 — Rank-scaled stipend and market material weighting are config only (claimed, not built)**
- **Evidence:**
  - `assets/data/session_actions.json:249` (`stipend_rank_mult`, `stipend_contribution_per_year_by_rank`) and `:146` (`material_weight_mult`) have **zero readers** in `src/`.
  - `src/gameplay/session/game_session.gd:1584` still pays `stipend_per_year_by_realm` only.
  - The rank table covers 5 of the 10 ranks in `sects_members.json`.
  - The only test (`tests/unit/world/lane_a5_world_polish_test.gd:337-341`) asserts the JSON values, not the payout.
- **Fix:** multiply the stipend by `stipend_rank_mult[canonical rank]` (default 1.0), read `material_weight_mult` in `market.gd`, complete the rank table, and test the payout.

**P1-07 · P1 · Gameplay · A5 — The Beast Tide hazard never touches the real encounter roll**
- **Evidence:**
  - `hazard_mult` is applied only inside the uncalled `Travel.estimate_journey_risk` (`src/gameplay/world/travel.gd:1082-1094`).
  - The real roll is `game_session.gd:2138` (`rng.randf() < float(stretches[i].chance)`), with no multiplier.
  - `danger_bonus` (`evergreen_world_cycles.gd:897`), `province.beast_tide_hazard` and the regional defence-quest flag have no readers.
  - `current_abs_season` defaults to -1 (`travel.gd:1084`). Through `beast_tide_modifiers_for_region` (`evergreen_world_cycles.gd:155`, `current_abs_season < 0 →` active), that makes any tide that was never cleared count as permanent.
- **Fix:** apply the multiplier to stretch hazards inside `Travel.plan`, so the estimate and the roll share one number. Always pass the current absolute season. Expire `crisis_pressure`.

**P1-08 · P1 · Gameplay · A2 — Item side-tree refund and reconcile are never invoked**
- **Evidence:** `SideTree.refund_item_tree` (`src/gameplay/dao_do/side_tree.gd:782`) and `reconcile_orphaned_item_trees` (`:799`) are correct and idempotent, but nothing calls them: not sale, barter, gift, destruction, succession nor `Character.from_dict`.
- **Effect:**
  - Points spent in a lost treasure's tree stay counted by `shared_point_budget`, so they are locked forever.
  - If the item is bought back, the old ranks quietly come back.
- **Fix:**
  - Call `reconcile_orphaned_item_trees(player, db)` once after loading a save.
  - Call `refund_item_tree` from every path that permanently transfers or destroys an item.
  - Add an integration test that sells the item and then checks the budget.

**P1-09 · P1 · Gameplay · A4 — `lever_nudge_dial` is undone by the next season tick**
- **Evidence:**
  - `src/gameplay/sects/sect_politics.gd:4344` writes `dials[dial_key] = nv`.
  - Every season, `:796` calls `_set_dials`. At `:1050-1072` it recomputes a target from needs, traits and fickleness, and steps each dial toward it by up to `max_step`. The player's sect is not exempt.
  - `_set_dials` runs before the war/stance code that reads the dials.
- **Effect:** the player pays 150+ stones, contribution and a 4-season cooldown for a nudge that is usually gone before anything reads it. The test (`sect_politics_rule28_pavilion_enforcement_test.gd:301-302`) never advances a season.
- **Fix:** store a player bias, `dial_bias[dial] = ±1` with `expires_season`, and add it into `pull` in `_set_dials`. Then test that the dial still holds after one tick.

**P1-10 · P1 · Content/Pipeline · A1/A2/A3 — Generated data files were hand-edited, so the next export reverts Wave-A content**
- **Evidence:**
  - **`assets/data/dao_do_map.json:9`:** `content_sha256` is now `719be464…`. Its `_doc` says "Do not edit by hand: re-export" (`export_game.py`).
    - Recomputing the hash from `design/dao-do/content/*.json` gives the *old* `5ed09a1c…`.
    - The sources still hold the `pending` entries, for example `design/dao-do/content/fire.json:5138-5143` (`"pending": [["pill_quality_chance", "", 3]]`) and `earth.json:2451`, `:4888`.
    - HEAD's map had 11 `"pending"` keys; the working tree has 0. Re-exporting restores all 11.
  - **`assets/data/combat_library.json:63182`:** the Ember Lantern rule and grants were changed only in the generated library. `design/items/catalogue-fire.json:766` and `assets/data/items_named.json:6553` still say "the first Burn batch … never expires". `export_combat_library.py` rebuilds from the catalogue.
  - **(PLAUSIBLE) `assets/data/tribulation_bosses.json` / `tribulation_rules.json`:** `merge_act11_tribulation.py --check` reports `changed=True`. Its output would be 47,972 B, against 79,251 B in the working tree, so the 8 `tk_asc_*` bosses and the ascension step are not in its staging packs. This applies **only if the merger is ever re-run with `--write`**. The merger was already out of step at HEAD (48,980 B, and the en/vi overlays that Wave A did not touch also report `changed=True`), and the file's `_doc` calls the pool "hand-crafted". So the merger may be retired: either retire it formally or add the Ascension pack.
- **Fix:**
  - Move each change into its source: `design/dao-do/content/*.json`, `design/items/catalogue-fire.json` (plus `items_named.json`) and the Act XI staging packs.
  - Re-run each exporter, and confirm that a check-mode run shows no diff.

**P1-11 · P1 · Content · A1/A3 — Player-facing text and assets are missing or contradict the engine**
- **Ember Lantern:** `src/gameplay/items/item_card.gd:861-881` prefers `items_named` text. The tooltip therefore promises "first Burn batch never expires", while the engine runs +45 % Burn duration, +25 % health regen and +100 Fire resist (`combat_library.json:63182`).
- **Ascension bosses:**
  - `python -I tools/l10n/lint_strings.py --json` reports "Missing P0 record" for all 8 `tk_asc_*` bosses and for `hoa_than_to_ascension` in `en` and `vi`. `assets/data/l10n/{en,vi}/tribulation_bosses.json` contain 0 `tk_asc` keys.
  - No VFX/SFX recipe, portrait (or `PlaceholderArt` hookup), flipbook or boss `.ogg`. Every existing boss has all of these.
  - The `_doc` at `tribulation_bosses.json:3` still says "6 + 9 bosses".
- **Fix:**
  - Sync the lantern text in the catalogue and in `items_named`. The effect-to-modifier swap also needs a ruling (§3).
  - Add en/vi records and recipe entries for the bosses, and use `PlaceholderArt` until the portraits are painted.

---

### P2 — Should fix (edge cases, latent bugs that go live once wired, content defects, weak tests)

**A1 — Combat**

**P2-01 · P2 · Code · A1 — The preflight swarm count never uses the real calculation**
- **Evidence:** `src/gameplay/combat/fight/build_preflight_analyzer.gd:807` checks `gd.registry.has_file("insect_colonies")`. No such data file exists; the keeper reads `creatures_linh_trung`.
- **Effect:** `evaluate_swarm_combat_metrics` is dead code here. The rough fallback always runs and ignores the overload trim.
- **Fix:** check for `creatures_linh_trung` instead.

**P2-02 · P2 · Gameplay · A1 — Root-gate purity threshold differs between player and NPC tools**
- **Evidence:** the preflight now unlocks at purity `> 0` (`build_preflight_analyzer.gd:98`, `_VARIANT_ROOT_MIN_PURITY = 0.0`). That matches the engine's `_root_gate`. NPC selection still requires `< 40.0` (`src/gameplay/build/build_generator.gd:4723`), and so does the linter (`tools/design/world/lint_compiled_builds.py:1340`).
- **Fix:** pick one threshold, put it in data, and apply it everywhere.

**P2-03 · P2 · Code · A1 — Rhythm log timestamps lag the real change by up to one pulse (log only)**
- **Evidence:** `native/fight_core/src/fight_engine.hpp:5971` (`maybe_log_rhythm`) samples the state after the pulse and act steps. Composed is time-based, so the row records the *next sample's* time. In `t1_stall`, B became Composed at 4025 and the row says 5000.
- **Fix:** log `max(t_act,0)+composed_after_ms` or `t_move+pressing_after_ms` as the change time. This is logged only, so outcomes cannot change.

**P2-04 · P2 · Gameplay/Code · A1 — `has_user_guard` is never set in production, has two sources, and fight.py lacks the key**
- **Evidence:** only readers exist. `native/native_pack.gd:1445` reads both the property and a `set_meta` flag. `tools/design/combat_sim/fight.py:177` (`ART_KEYS`) does not list `has_user_guard`, so Python would refuse such a build file.
- **Note:** old saves and NPC builds default to false, so this is backward-compatible.
- **Fix:** drop the meta fallback, add the key to fight.py, and add an authoring path (build file → compiler).

**P2-05 · P2 · Test · A1 — Weak Wave-A1 assertions**
- **Evidence:**
  - `tests/unit/combat/wave_a1_telemetry_parity_truth_test.gd:373/376` exercise only the integer comparison in `can_set`.
  - `:226` sets the guard through `set_meta`, not the real property.
  - The HIT autopsy fields are checked as "present at least once", not as values.
- **Fix:** test the end-to-end fallback when too many arts are placed, use the real `ArtDef.has_user_guard`, and pin HIT values on a golden.

**A2 — Buildcraft**

**P2-06 · P2 · Gameplay · A2 — `tay_mach_dan` makes the realm-scaled respec fee irrelevant (ruling in §3)**
- **Evidence:**
  - `assets/data/items_recipes.json:1043` sets a flat 450 LT value, with no toxicity and no `max_uses`.
  - `src/gameplay/economy/market.gd:68` lets it into random stock.
  - One pill pays for a whole `respec_subtree` of any size (`dao_do_tree.gd:1062`, `paid_with_pill = true`), including auto-removing orphaned Masteries.
  - The stone path bills at most 10 nodes, and its `respec_subtree_cap_mult` is absent from `dao_do_side_trees.json`, so the hard-coded fallback applies.
  - The Way fee `* 2` is hard-coded (`dao_way.gd:2888`).
- **Fix:** scale the pill's cover with node count or realm, or keep it out of market stock. Put both multipliers in data.

**P2-07 · P2 · Code · A2 — The main glimpse path ignores gear signals**
- **Evidence:** `src/gameplay/events/event_resolver.gd:2538` calls `DaoWay.roll_glimpse_offer` without `_db`, so `_extract_build_signals` skips equipped gear. The reroll at `game_session.gd:7548` does pass `db`.
- **Fix:** pass `_db`.

**P2-08 · P2 · Code/UX · A2 — The pill preview shows the respec pill as usable**
- **Evidence:** `src/gameplay/session/advisor.gd:1495` refuses `breakthrough` pills but not `respec` ones. `PillEffects.consume` then refuses it. No item is lost, but the preview is misleading.
- **Fix:** add a `respec` refusal mirroring the breakthrough one.

**A3 — Cultivation and Tribulation**

**P2-09 · P2 · Code · A3 — Other code still says extras are clamped at 10 pp**
- **Evidence:**
  - `src/gameplay/session/advisor.gd:1385-1390` and `:1447` still compute the marginal as `ceiling − cur` and warn "excess … will be clamped".
  - `src/gameplay/world/great_projects_perks.gd:1564` still labels a "10 pp cap".
  - `src/ui/windows/perk_picker_overlay.gd:69` still mentions the "10 pp extras ceiling".
- **Fix:** have all three use `CultivationRules.soft_knee_extras_pp` deltas and update the text.

**P2-10 · P2 · Gameplay (PLAUSIBLE) · A3 — The soft knee moves player breakthrough odds and nothing re-measures them (ruling in §3)**
- **Evidence:** player-only path; NPCs use the `world_ticker` aggregate.
  - Between 6 and about 11.7 pp of raw extras, the curve is **lower** than the old 1:1 clamp: raw 8 → 7.73, raw 10 → 9.06.
  - Above that it is **higher** than the old cap and keeps rising: 31.25 → 15.9.
  - The mitigation removes 80 % of losses at +40 pp of overflow.
- **Fix:** run the autoplay player-edge harness, targets 0.70/0.70/0.30/0.20, before merging.

**P2-11 · P2 · Content · A3 — Six of the 8 Ascension bosses reuse existing boss rules; rewards are reused too (ruling in §3)**
- **Evidence:** the A3 sub-reviewer compared trigger, condition source and action shapes:
  - **Same shape as an existing boss:**
    - `kim_cuong` ≙ `tk_na_canh_loi_chuy`
    - `thai_son` ≙ `tk_huyen_nhac_loi`; it also shares 3 of 4 arts
    - `cuu_tieu_loi_bao` ≙ `tk_na_thanh_loi_kiet`
    - `thai_duong` ≙ `tk_thien_hoa_kiem`
    - `van_dao_tam_ma` ≙ `tk_na_tam_ma_dao_anh`
    - `khong_gian_liet_kiep` (`tribulation_bosses.json:2881`) ≙ `tk_ngu_hanh_loi`
  - **Close, but not the same shape:** `thai_hu` and `cuu_thien_pha_gioi`.
  - Rewards reuse the step 1-2 templates (`thai_at_tinh_can_lien`, `thai_hu_khong_tinh`).
- **Effect:** the apex fight adds numbers, not new build pressure.
- **Fix:** give each wave one new rule that tests a build axis (sustain throughput, soul defence, art-tempo denial), using existing triggers.

**P2-12 · P2 · Content · A3 — Wave-4 boss's low-HP bonus is effectively always on**
- **Evidence:** `tk_asc_cuu_thien_pha_gioi` gains +28 L5 / +18 pen while `foe.hp_share <= 0.5` (`tribulation_bosses.json:3089`). With `no_heal` and HP carried over three waves, the player usually enters wave 4 below 50 %. Its tactical note says "Vitality", but the rule reads HP share.
- **Fix:** read a per-wave fraction, for example damage taken this wave, or lower the threshold.

**P2-13 · P2 · Gameplay (PLAUSIBLE) · A3 — Boss strength was set to pass lint, not measured**
- **Evidence:** all 8 land at r_b of about 0.20 against hand-set round `off_estimate`/`ehp_estimate`. The new reference is about 28× step 2 on offence and 69× on EHP, with no measured Lv 110 reference build. The `p_t_edge` 0.85 / `p_t_base` 0.45 targets have no harness run; only one seed with `top_end` is tested.
- **Fix:** measure against reference Lv 110 builds, with a multi-seed run.

**P2-14 · P2 · Code · A3 — Float flooring drops Sanctuary rest pulses**
- **Evidence:** `src/gameplay/tribulation/tribulation_runner.gd:87` uses `int(floor((s-1.0)*10.0))`, so 1.2 → 1 pulse instead of 2 and 1.4 → 3 instead of 4. The `×10` and the 0.5 floor at `:210` are hard-coded.
- **Note:** latent, because nothing passes `sanctuary_prep_mult` yet.
- **Fix:** `floori((s-1.0)*k + 1e-9)`, with `k` and the floor read from `tribulation_rules.json`.

**P2-15 · P2 · Gameplay · A3 — `run_ascension` grants the full buff when tribulation is off**
- **Evidence:** `tribulation_runner.gd:475` returns `tempered_buff` even when `tribulation_enabled == false`. Steps 1-2 give no buff when off. Latent.
- **Fix:** match steps 1-2, or document the asymmetry for Wave B.

**P2-16 · P2 · Test · A3 — The mitigation and soft-knee tests hide bugs**
- **Evidence:**
  - `tests/unit/cultivation/cultivation_overflow_mitigation_test.gd` always passes `pill_rank` 5, so it hides P1-02. Its "npc" case only flips `is_player`; real NPCs never reach `resolve_attempt`.
  - `tests/unit/cultivation/progression_edges_stat_sheet_test.gd` computes expected values with `soft_knee_extras_pp` itself, which is tautological. `great_projects_perks_and_bounds_test.gd` likewise.
- **Fix:** pin literal expected numbers, and add a default-argument case.

**A4 — Sects**

**P2-17 · P2 · Gameplay · A4 — Rule 28 can leave a sect leaderless indefinitely, and its opportunity never expires**
- **Evidence:**
  - `src/gameplay/world/inheritance.gd:355` sets `leader_id = ""` when there is no NPC heir and an eligible player exists. That branch runs in normal play.
  - The claim path (`promote_to_head`) has no caller (P1-05).
  - The three `settle_sect_leader` callers (`sect_politics.gd:2077`, `quest_service.gd:2540`, `world_ticker_demographics.gd:299`) never pass `season_idx`, so `expires_season` is always -1 (`inheritance.gd:319`). Nothing reads it anyway.
- **Fix:** pass the absolute season, expire the opportunity in the season tick, and install an NPC caretaker when it lapses.

**P2-18 · P2 · Gameplay (latent) · A4 — Expelling a player who is Sect Head leaves the seat empty**
- **Evidence:** `src/gameplay/sects/sect_members.gd:453` sets `leader_id = ""`. `settle_sect_leader` runs only on death.
- **Fix:** run NPC succession after the seat is cleared, or refuse to expel the head.

**P2-19 · P2 · Gameplay (latent) · A4 — The head trial can be retried for free, and the seat can be taken without a trial**
- **Evidence:**
  - `resolve_head_trial(won=false)` (`sect_members.gd:1101`) only clears the opportunity: no cost, no cooldown.
  - `promote_to_head` (`:1004`) never checks for an open succession, so a living NPC head can be deposed for 1,500 contribution.
- **Fix:** charge part of the cost or set a cooldown on a loss, and require an open opportunity or an explicit challenge flow.

**P2-20 · P2 · Gameplay (latent) · A4 — Atonement does not let the player rejoin**
- **Evidence:** standing resets to -20 (`sect_members.gd:580`). The recruit line is `20 − 10×Recruitment dial`, which is 0 at the default dial, so `can_join` still refuses after the 8-season wait and 500–8,000 stones.
- **Fix:** reset to at least `recruit_line(sect)`, or rejoin the player at `ngoai_mon`.

**P2-21 · P2 · Gameplay (latent) · A4 — Petitioning against a minor sect costs money and does nothing**
- **Evidence:** `lever_petition_thien_xu` (`sect_politics.gd:4394`) has no great-sect check, but `_maybe_compact_enforce` (`:1674`) acts only on great sects. `enforcement_primed` reports true even when Thiên Xu is at war or truce with the target, so it will not intervene.
- **Fix:** require `kind == "great"`, and compute "primed" with the same skip rules as `_maybe_compact_enforce`.

**P2-22 · P2 · Content · A4+A5 — New chronicle events have no English text**
- **Evidence:**
  - `history.sect_expulsion`, `history.sect_atonement`, `history.sect_head_ascended` (events at `sect_members.gd:482`, `:587`, `:1065`), `history.evergreen_sect_tournament_settled` (`evergreen_world_cycles.gd:1862`) and `history.evergreen_regional_relic_rumour` (`:568`) all have **0 entries** in `assets/l10n/ui/en.po` and `vi.po` (grepped).
  - The four lever events in `sect_politics.gd` carry no `text_key`, so the chronicle shows raw Vietnamese.
  - The English `history.evergreen_sect_tournament` still says "{winner} claimed top honors" when the window opens.
- **Fix:** add `text_key`/`text_params` to the lever events, add the `.po` entries in en and vi (zh_CN through the batch sync), and fix the announcement text.

**P2-23 · P2 · Test · A4 — The sect money tests never touch the ledger**
- **Evidence:** `_make_world` in `sect_politics_rule28_pavilion_enforcement_test.gd` seeds no `WorldEconomy` rows. So `MoneyLedger.player_pay` takes the purse-only branch, and treasury credits and `season_check().gap == 0` are never checked.
- **Fix:** seed the economy, assert the treasury deltas and a zero gap, and assert `can_join` after atonement.

**P2-24 · P2 · Code · A4/A5 — The war-quest warscore copy can shift the wrong war, and its shifts are hard-coded**
- **Evidence:**
  - `src/gameplay/quests/quest_service.gd:1233-1300` re-implements `SectPolitics.apply_war_quest_warscore`.
  - When the named opponent's war has ended, the `fallback_row` (`:1292`) shifts the first unrelated active war of the sect.
  - The +3/+5/+8 values are hard-coded (`:1249-1256`).
  - It is not double-applied: `SectPolitics.apply_war_quest_warscore` is used only by the rally action.
- **Fix:** delegate to `SectPolitics.apply_war_quest_warscore` with `war_id` (from `source_fact.data.war_id`) and the opponent, do nothing when there is no match, and move the shifts to `quest_rules.json`.

**A5 — World, quests and travel**

**P2-25 · P2 · Gameplay (PLAUSIBLE) · A5 — "Field" missions can become impossible to complete**
- **Evidence:**
  - `quest_service.gd:668` now refuses mission work away from `place_id` for 84 stages.
  - `QuestGenerator._find_region_place` does not filter hidden places.
  - Accepting a quest does not reveal its target place, and `game_session.gd:2099` refuses travel to unknown places.
- **Fix:** exclude unknown places when binding `target_place`, or reveal the place on accept.

**P2-26 · P2 · Code · A5 — Routes over the place-link graph now roll encounters (new draws on the shared session RNG)**
- **Evidence:** the diff removed `lres["stretches"] = []` from the link-route branch of `Travel.plan`, around `src/gameplay/world/travel.gd:951`. Commit 369b82083 had added that line on purpose. `_quickest_legs` (`:577`) now uses real danger and mode.
- **Effect:** these trips now consume `rng.randf()` at `game_session.gd:2138`, which shifts every later draw in a session. The change was not in the brief.
- **Fix:** keep stretches only in the estimate path, or record the decision and re-baseline the seeded tests.

**P2-27 · P2 · Gameplay (PLAUSIBLE) · A5 — The 100-year Secret Realm event will rarely land on the three canon realms**
- **Evidence:** the open-schedule filter is at `evergreen_world_cycles.gd:668`. Thiết Mã, Phù Tang and Đào Nguyên are open 4/120, 3/60 and 2/80 seasons, so the event falls through to fallen-sect ruins.
- **Fix:** move the fire season to the realm's next open window, or have the event count as an opening.

**P2-28 · P2 · Gameplay · A5 — Debunked clues still offer Search, and corroboration repeats and leaks the truth**
- **Evidence:**
  - `src/gameplay/session/game_query.gd:4333` (`has_clues_in_current_region`) counts debunked clues, so Search spends a season finding nothing.
  - `discovery.gd:376` has no guard on an already "verified" clue, so the +0.15 quality bonus stacks up to 1.25, above the configured `rumour_quality` maximum of 1.0.
  - The 0.40 coverage floor (`:226`) makes every false clue debunk on exactly the 4th search, so surviving 4 searches proves a clue true.
- **Fix:** skip debunked clues, guard repeat corroboration, and add per-clue noise to the coverage step.

**P2-29 · P2 · Code · A5 — The tournament win reward is lost**
- **Evidence:** `evergreen_world_cycles.gd:1834` writes `prec["reputation"] += 35` to a field that `Character` doesn't have. `sync_player()` rebuilds the row from `player.to_dict()`, so the value is wiped.
- **Fix:** route the reward through the existing standing or renown API on `Character`.

**P2-30 · P2 · Content · A5 — Field/remote tags follow the place slot, not the meaning**
- **Evidence:** all 133 mission stages are tagged (84 `field`, 49 `remote`), but every `field` stage is a `target_place` and every `remote` stage an `offer_place`. Physical tasks therefore became doable from anywhere, for example "Áp tải dọc đường" (`quest_templates.json:844`) and "Bố trí trận nhãn" (`:1608`). The test only asserts `tagged_count >= 100` (`lane_a5_quest_polish_test.gd:187`).
- **Fix:** tag by meaning (physical work at the offer place → `field`), and assert `== 133`.

**P2-31 · P2 · Gameplay · A5 — The major rumor lead turns over every season and scans every NPC**
- **Evidence:** `quest_board.gd:135` drops the lead each season. The search scans every living NPC, and the template is never checked as one that contact can offer.
- **Fix:** keep a lead for N seasons, use an index, and check that the contact can offer it.

**P2-32 · P2 · Content/Design · A5 — `offers_per_season` contradicts the GDD**
- **Evidence:** `quest_rules.json:102` is 3; `design/gdd/quests.md:499` says 1. Together with the major lead, potential quest reward intake triples, bounded only by `active_cap`.
- **Fix:** user ruling, then sync the GDD and AC-QS-154 (P1-01).

**P2-34 · P2 · Code · A5 — The Grand Auction's announced featured lot can name one item and point at another**
- **Evidence:** `evergreen_world_cycles.gd:1422-1424`: `lot_name` is the name of a lost relic local to the site (`_pick_local_site_relic`) when one exists. Otherwise it falls back to the live auction's featured lot.
- **The mismatch:** the event data and the cycle state record `featured_lot: lot_name` alongside `featured_lot_id: live_feat_id` (`:1467-1468`, `:1519-1520`). So whenever a local relic exists, the chronicle advertises the relic, but the id points at a different lot. The relic itself is never put into the auction.
- **Fix:** put the relic into `MarketAuctions` as a lot and use its id, or announce the live featured lot's own name.
- **Not confirmed:** the lane's "prestige lots only added on reuse" sub-claim.

**Cross-lane**

**P2-33 · P2 · Code · A1 — The site WASM library is stale against the rebuilt `fight_core.wasm`**
- **Evidence:** `site/data/wasm_lib.json` (tracked, unchanged) still reads `thien_dao_rule.no_mending` (0 `first.` keys), while `site/assets/wasm/fight_core.wasm` was rebuilt.
- **Effect:** Heaven's Rule picks do nothing on the web sim.
- **Fix:** regenerate `wasm_lib.json` with its exporter in the same change.

---

### P3 — Nits

- **P3-01 · Code · A1** — The new `can_set` parameter defaults to 0 (`src/gameplay/crafting/diagrams.gd:262`), so callers that don't pass it skip the slot check: `build_generator.gd:5926`, `advisor.gd:3457/3527`, `game_session.gd:6428`. NPC diagram choice is looser than before; the world-sim effect is not measured. Use -1 for "unchecked", or make the parameter required.
- **P3-02 · Code · A1** — `placed_count` (`diagrams.gd:245`): `str(null)` is `"<null>"` and would count as a placed art. Current load paths store `""`.
- **P3-03 · Code · A1** — Duplicate Heaven's Rule picks (`["no_mending","no_mending"]`) give `count = 2` with no `.second`, so neither the foe rule nor its fallback fires. Both compilers do the same, so this is not a parity break.
- **P3-04 · Code · A1** — `record_art_miss(s, base_art, "oom")` (`fight_engine.hpp:2990`) keys by `base_art` while the other reasons key by `slot_art`, so one slot's misses can be split across two ids.
- **P3-05 · Process · A1** — `compile_cases.json` was regenerated wholesale (160 → 164 cases). Cases shift whenever the library gains items, so real compile drift is invisible in the diff (§1). Seed case selection by stable ids.
- **P3-06 · Gameplay · A2** — Respec loops of a Way capstone log a new `dao_capstone` world event on each re-buy.
- **P3-07 · Content · A2** — There is no `assets/icons/items/pill_tay_mach_dan.png`; the wiki reuses the `tay_tuy_dan` icon.
- **P3-08 · Content · A2** — The VI description uses "Đạo Lộ" (`l10n/vi/items_recipes.json:178`), which appears nowhere in `vi.po`; the UI term is "Đại Đạo". VI and zh list 4 respec targets where EN lists 5.
- **P3-09 · Code · A2** — `dao_way.gd` hard-codes about 100 affinity weights, the 0.60 band floor and the top-band size of 12, against the data-driven rule. The comparator uses `is_equal_approx`, which is not transitive (`dao_way.gd:2017`, `:2060`).
- **P3-10 · Content · A2** — The Drifting Boat notable (4996) lost its `travelling` scope, so the cultivation line is now unconditional at the same W. `refine_grade_chance`, `talisman_power_pct` and `taming_chance` have no peer notables to compare value-per-W against.
- **P3-11 · Code · A3** — `OVERFLOW_MITIGATION_K` (`cultivation_rules.gd:240`), `EXTRAS_SOFT_KNEE_FRAC` (`:242`) and `tm_warn * 1.6` (`tribulation_rules.gd:531`) are hard-coded; move them to `cultivation_realms.json` / `tribulation_rules.json`.
- **P3-12 · Code · A3** — `soft_knee_extras_pp` returns NaN for NaN input, and with `ceiling_pp <= 0` it passes extras through 1:1 with no cap (the old code clamped to 0). Only bad data reaches either case.
- **P3-13 · Content · A3** — The `spatial_rift` domain key and its "Spatial-Rift" labels (`tribulation_bosses.json:2890`) are imagery only; the spatial checker finds 0 rule hits. A neutral key such as `realm_breach` would stop future authors reading it as a positional mechanic.
- **P3-14 · Code · A4** — `check_own_ground_eligibility` (`great_projects_sim.gd:893-908`) still accepts a Sect Head's own seat, which Rule 28 can make reachable, even though the "founded minor sect seat" copy was stripped. Its doc comment (`game_session.gd:1270`) still describes it.
- **P3-15 · Code · A4** — Rank checks compare raw `sect_rank` in `find_eligible_player_successor` (`inheritance.gd:282`) and the rally/truce helpers, while the levers use `canonical_ladder_rank`. `thai_thuong` and `khach_khanh` Elders miss out.
- **P3-16 · Code · A4** — The levers default `year = 0, season_i = 0`, so a caller that forgets the date leaves the lever on permanent cooldown. `_lever_loyalty_state` duplicates `SectPolitics.loyalty_state`.
- **P3-17 · Code · A4** — Atonement is free if the sect record is gone (`sect_members.gd:574`): 0 stones move but the expulsion is lifted. Check the amount actually paid.
- **P3-18 · Code · A5** — `_skip_talisman_ownership_check` (`travel.gd:832`) is honoured by `_plan_between`, which real departures also use, so concealment works without holding the talisman. Honour it only in the estimate path.
- **P3-19 · Test · A5** — The tournament win test injects `{"result":"knockout"}`, so the fallback power roll is untested. The travel tests use only the link graph, so the safe-roads grid A* path is untested.
- **P3-20 · Code · A5** — `region.crisis_pressure` and `province.beast_tide_hazard` are never cleared, so saves grow. `w_meta.previous_winner` is stale during the 4-season challenge window.

---

## 3. Needs a user ruling

These are design questions, not bugs.

1. **Ember Lantern: Effect → Modifiers (A1).** A hand-designed Effect ("first Burn batch never expires") became three plain Modifiers. Under the Modifier vs Effect and "effects hand-designed" rulings, that is the user's call (P1-10/P1-11).
2. **Respec pricing (A2).**
   - Should one `tay_mach_dan` cover a respec of any size?
   - Is a 10-node billing cap acceptable under "scale without caps; cost is the bound"?
   - Related: P2-06.
3. **Ascension content against the Thiên Kiếp deferral (A3).** The standing note says boss fights wait for designed builds, and rewards wait for more items. Step 3 ships 8 bosses on reused rule shapes with step 1-2 rewards (P2-11). Accept as a placeholder, or hold?
4. **Soft-knee curve (A3).** It is user-ruled, but it lowers the odds for mid-range extras and raises them above about 11.7 pp. Rerun the player-edge autoplay before merging (P2-10).
5. **`offers_per_season` 1 → 3 (A5).** This contradicts the GDD and AC-QS-154 (P2-32).
6. **Encounter rolls on link-graph routes (A5).** This was not in the brief and changes RNG consumption (P2-26).

---

## 3b. Wave B integration traps

These are defaults and assumptions in the Wave-A APIs that will bite whoever wires them:

1. **`CultivationRules.resolve_attempt`:** always pass `pill_rank` (P1-02).
2. **Sect levers:** `year`/`season_i` default to 0, which means a permanent cooldown if left out (P3-16).
3. **`Inheritance.settle_sect_leader`:** pass `season_idx`, or the Rule 28 opportunity never expires (P2-17).
4. **`Travel.estimate_journey_risk` / `beast_tide_modifiers_for_region`:** pass `current_abs_season`. The default -1 makes every tide permanent (P1-07).
5. **`SideTree.trees_for` / `is_tree_active`:** pass the built player sheet, not null (P1-03).
6. **`TribulationRunner.run_ascension`:** it grants `tempered_buff` even when tribulation is off (P2-15).
7. **`sanctuary_prep_mult`:** the pulse flooring drops pulses at 1.2 and 1.4 (P2-14).
8. **`Diagrams.can_set`:** new callers must pass `placed_arts_count`, or the slot check is skipped (P3-01).
9. **Promote and trial flows:** gate them behind an open `pending_head_succession` (P2-19).
10. **Item transfer and destroy paths:** call `SideTree.refund_item_tree`, and call `reconcile_orphaned_item_trees` on load (P1-08).

---

## 4. Checked and clean

- **Determinism (A1):**
  - Every new telemetry path (`record_art_miss`, `maybe_log_rhythm`, LK_FATIGUE/EVADE rows, `HitDefendTelemetry`, `hit_tel.body_sh`) returns early unless `log_enabled` and draws no RNG.
  - The 49 golden JSONs only gain rows (0 deletions).
  - In the `t1_stall` sample, no winner, time, HP or linh lực value changed.
- **Packing and parity (A1):**
  - `has_user_guard` is wired with a false default through `types.hpp`, `pack_common.hpp`, `build_compiler.hpp`, `fight_core.cpp`, the WASM normalizer, `native_pack`, `fighter_profile_loader` and `art_def.gd`.
  - The log-kind tables agree across C++, the C API, WASM and `fight_log_row.gd`.
  - The 2nd Heaven's Rule logic is identical in C++ and GDScript.
- **Content (A1):** `exclude_roles` is honoured (`item_factory.gd`, `refinery.gd`). The Lantern's grant keys are valid.
- **Refunds (A2):** `respec_subtree`, `unallocate_way_node` and `unallocate_mastery` refund exactly what was spent and keep the graph connected. A failed respec never consumes the pill. Mastery keys are normalised to String.
- **Data (A2):**
  - `tay_tuy_dan` no longer does respec anywhere in `src`.
  - The recipe herbs exist.
  - EN/VI/zh key pattern matches the neighbouring entries.
  - `dao_do_map.json` parses with 0 `pending`; all new stats have engine readers; no environment conditions.
- **Math (A3):**
  - The soft knee is continuous with matching slope at the knee, strictly increasing and uncapped; below the knee it is identity.
  - The mitigation stays in [0,1) and is applied as `1 − frac`, so it never goes negative or increases backlash.
  - Nothing new is persisted, so old saves are unaffected.
- **Tribulation (A3):**
  - `step_for` skips the ascension step, so steps 1-2 trigger as before.
  - `no_heal` is set on every wave, and the loadout inspector has no side effects.
  - All boss art ids exist in `combat_library.json`; triggers, conditions and statuses are already in use; names are proper Hán-Việt.
  - The spatial-words checker finds **0** hits in the new boss and rule records.
- **Money (A4/A5):**
  - Every new stone movement goes through `MoneyLedger.player_pay` or `transfer`, after a purse check, and the vassal "press" goes treasury-to-treasury. There is no minting or silent burn.
  - Corroboration is paid to the NPC through the ledger.
  - The Grand Auction creates items only and mints no stones.
- **Saves (A4/A5):** every new field (`expelled_from_sect`, `enforcement_warning`, `pending_head_succession`, `player_diplo_cd`, `gp_patron_*`, clue fields) is read with a default.
- **Seeded randomness (A4/A5):** every new random draw is seeded from stable hashes, and lists are sorted before picks. The one exception is P2-26.
- **Patronage (A4):** standing from pledges now adds up within a season, capped at 10 per sect per season. The test does a real save and reload.
- **Opt-in tournament (A5):** strictly opt-in, one challenge per tournament, no way to force the player in.
- **Risk math (A5):** `1−Π(1−p_i)` clamps each `p_i` and the result to [0,1]. `estimate_remaining_seasons` rejects negative, NaN and infinite legs.
- **No fight-rule environment conditions (A5):** nothing in A5 touches fight rules, so the "no environment conditions in fights" ruling holds.

---

## 5. Full-suite result

_(Filled in below once `python -I tools/run-tests-balanced.py --all --jobs 6` finishes.)_
