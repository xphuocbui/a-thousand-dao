# Post-Wave C Review: Code, Gameplay, UI, Content and L10n (Opus, clean room)

- **Scope:** live working tree against `HEAD 424313c4d`: `src/ui/**`, `src/gameplay/**`, `assets/l10n/ui/{en,vi}.po`, plus the data and native seams they touch.
- **Clean room:** I did not read `WAVE-C-COUNCIL-REVIEW.md` or `WAVE-C-REVIEW-CODEX.md`. Inputs were `ui-crawl-wave-c.json`, `git diff HEAD`, and my own `WAVE-B-REVIEW-OPUS.md` (for the severity scale and the B.5 seams).
- **Read-only:** no game code, data, tests or `.po` files were changed. Nothing was committed.

## Overall verdict: **NEEDS FIXES**

_(Counts are final; see the tally at the end.)_

| Severity | Count |
|---|---|
| **P0** | **0** |
| **P1** | **2** |
| **P2** | **6** |
| **P3** | **7** |

Most of Wave C is wired end to end and works:
- heir succession options;
- ascension and peaceful retirement (apart from the missing confirm step, P1-2);
- the Fastest/Safest road posture;
- sect levers, discovery clues, auction Watch, Adopt-as-Child and wake preferences;
- `.first.`/`.second.` prep-pick parity in both compilers;
- the 19 restored capstones' `not_run` state.

The main defect is **P1-1**. The new per-art guard and Plain-Row priority controls in the Formation tab persist and display correctly, but **nothing in combat reads them**. The tooltip promises a combat effect the engine never applies. This is the same class of defect that Wave B rated P1: a control that "never fires in gameplay".

Why the Wave C gates do not catch this:
- `tests/unit/ui/wave_c4a_live_router_wiring_test.gd:160-198` asserts only that the guard is persisted on the player (`:168`) and fed back into the CharacterWindow DTO (`:174-190`). No test compiles a fighter or runs a fight after `set_art_guard`.
- The `crawl_ui` and `run_l10n_ci` checks look at text and layout, not gameplay effect.

**Gate claims I did not re-run:** `124/124` GdUnit4, `verify_wasm.cjs`, `export_cast_ratings --check`, `run_l10n_ci.py` and `crawl_ui.gd`. I took them as reported. My own checks were static: code tracing, `git diff`, and Python scans of `en.po`/`vi.po` and `combat_effects.json`.

---

## P1

### P1-1 · Gameplay/Code · Per-art guards and Plain-Row priority are inert: saved and shown, never used in a fight · Confirmed

**Evidence: the click path works**
1. `formation_board.gd:272-360` `build_art_controls_row` builds the guard `OptionButton` and the ↑/↓ priority buttons.
2. `character_window.gd:4498-4516` emits `action_requested("set_art_guard", [art_id, guard_spec])` and `("reorder_plain_art", [art_id, delta])`.
3. `map_window_router.gd:82` (`_ACT_SI`) and `:471` resolve both to `GameSession`.
4. `game_session.gd:6911-6946` / `:6954-6991` write `player.interaction_flags["art_guards"]` / `["plain_order"]`, then `sync_player()`.
5. `map_window_router.gd:122-126` reads them back into `cv["formations"]` for display.

**Evidence: no consumer**
- `grep -rn "art_guards\|plain_order\|player_art_guards\|player_plain_art_order" src native` finds only the setters, the two read-only getters (`game_session.gd:6887/6897`), the router's DTO enrichment and CharacterWindow.
- `FighterCompiler.compile`, `BuildFileCompiler`, `Diagrams.compile_for` and `native/fight_core` never read either flag.
- The engine does support per-art guards: `ArtDef.guards` (`art_def.gd:61`) and `has_user_guard` (`:95`), packed by `native_pack.gd:1445-1505` and honoured natively through `has_art_guards` (`fight_engine.hpp:308`, `pack_common.hpp:4137`). The only producer of `ArtDef.guards` is a diagram `gate` rule (`diagrams.gd:724-733`).
- `has_user_guard` is only ever *copied* (`diagrams.gd:797-798`, `game_query.gd:5556-5557`, `fighter_profile_loader.gd:567`, `build_file_compiler.gd:1687`). Nothing *sets* it from the player's choice.
- The plain-row fire order follows the compiled pool order. `plain_order` is never applied to it.
- The two FormationBoard signals `art_guard_changed` / `plain_row_reordered` (`formation_board.gd:48,50`) are emitted (`character_window.gd:4504,4514`) but have **no connected listener** anywhere in `src/`.

**Evidence: the copy promises the effect**
- `en.po:18042-18043` `ui.formation.guard_tip_summary`: "Optional condition required before this art fires in combat. Defaults to Always."
- `ui.formation.priority_tip`: "Reorders Plain-Row firing priority."
- Presets such as "Finisher: Foe HP <= 35%" and "Own HP <= 30%" (`en.po:18021-18040`) read as real build tools.

**Why this matters:**
- Builds-first ruling: guards and gambits are exactly the build-expression layer the user wants. A selector that silently does nothing misleads the player about their build.
- The Benchmark (`GameQuery.benchmark_vs_reference`), the Pre-commit Δ Chiến lực and the fight odds also ignore the guards. "Try a gambit, re-benchmark" therefore shows no change, which makes the defect look like a balance result rather than a bug.

**Fix:**
1. In `FighterCompiler.compile` (the shared path for `_diagram_pool`, live fights, tribulation, ascension and benchmark), after the arts are built:
   - for each regular art whose id is in `player.interaction_flags.art_guards`, compile the spec through `EffectCompiler.compile_conds(...)`, append it to `ArtDef.guards`, and set `has_user_guard = true`;
   - reorder the non-node (plain) arts by `plain_order` with a stable sort; unknown ids keep compiled order.
2. Do the same in `BuildFileCompiler` / `character_build_file` and native `build_compiler.hpp`, so the GDScript and native paths and the WASM replay agree. The guard and order must also enter the build hash that `benchmark_vs_reference` keys on (`game_query.gd:9682-9689`).
3. Add a session-level test that fails today: set the `foe_hp_le_35` guard on the opener art, run a seeded foreseen fight, and assert the art's first cast `t_ms` is later than the unguarded baseline. Also assert that `reorder_plain_art` changes the first plain cast. Run the same seed twice for determinism.
4. Until this ships, hide or disable the guard and priority row behind a "coming soon" note, so the UI does not claim an effect it lacks.

---

### P1-2 · UI/UX · Peaceful Retirement ends the life in one click, with no confirmation · Confirmed

**Evidence:**
- `tribulation_screen.gd:1765-1785` (Ascension screen bar) and `:1914-1926` (the embedded panel on the regular breakthrough **confirm** screen): the button callback directly emits `action_requested("retire_peacefully", [])`.
- `_style_peaceful_retirement_btn` (`:1446-1468`) only styles the button. There is no arm, hold or second step.
- MapScreen `_on_window_action` (`map_screen.gd:6591-6730`) has no special case for it.
- `game_session.gd:8047-8090` then immediately calls `_end_life(..., "peaceful_retirement")`.
- The embedded copy at `:1914` passes `null` as its tooltip, so on that surface the player gets no explanation that it ends the life.

**Why this matters:**
- This is an irreversible, life-ending action on the last character of a 100+ hour run.
- It sits beside the ceremonial "Attempt Ascension" commit on the confirm screen, where the player came to break through.
- Other irreversible actions in the codebase use `_confirm_row` (`sect_window.gd:2243`) or an armed two-step.

**Fix:**
- Route both buttons through an armed two-step: the first press arms and shows "This ends this life. Confirm?", the second commits. SectWindow `_arm`/`_confirm_row` is a ready pattern.
- Give the embedded button the same ADR-0005 tooltip as the primary one.
- Optionally remove it from the breakthrough confirm panel and keep it only on the Ascension screen.

---

## P2

### P2-1 · L10n/Content · New player copy leaks dev jargon and raw unit tokens (R-12) · Confirmed

**Evidence:**
- **`LT`/`CP` raw tokens:** in `en.po` they appear in 1 `msgstr` at HEAD (a gamepad hint) and 30 now. R-12 names `200 LT` as a banned raw token. Examples:
  - `ui.sect.lever_vassal_press_btn` "Press (0 LT / 0 CP)" (`en.po:18469`);
  - `ui.sect.lever_vassal_soothe_btn` "Soothe ({cp} CP · {lt} LT)";
  - "Unallocate ({cost} LT)";
  - "Projected Upkeep: {total} LT";
  - "Atone Expulsion ({p0} LT)".
  
  `vi.po` keeps `LT`/`CP` verbatim, e.g. `vi.po:18469` "Ép cống (0 LT / 0 CP)".
- **Designer math in player copy:**
  - `ui.preflight.bt_soft_knee_rule` (`en.po:18274`): "Pill extras use a smooth soft-knee: 1:1 up to {knee} pp, then logarithmic scaling above {knee} pp (no flat wall)." The VI text is a literal calque: "ngưỡng mềm mượt … tăng theo logarit".
  - `ui.perk.note.dao_cot.1_soft_knee` (`en.po:18196`): "… smooth soft-knee (6.0 pp 1:1 → logarithmic above 6.0 pp; >10 pp overflow gives uncapped backlash mitigation) …".
  - Terms like "soft-knee", "logarithmic", "pp", "uncapped" and "no flat wall" are review vocabulary, not in-world copy.
- **Engineering terms:**
  - `ui.economy.arb.hypothetical_heading` (`en.po:17524`): "Blocked / Hypothetical Routes ({n} — Not Currently Executable)";
  - "Realized Net Arbitrage: {exec} executable route(s)";
  - `ui.dao_do.plan_delta_unmatched` (`en.po:17455`): "{n} unmatched mod(s)";
  - `ui.char.sustain_capped_tag` "CAP".
- **Ambiguous `s` for seasons:** `ui.preflight.threatened_quest` (`en.po:18283`) "({seasons}s left)" and `ui.economy.arb.route_detail` "Travel {tr}s" read as seconds in EN. VI correctly says "mùa".

**Fix:**
- Render currency through `HudReadouts` plus the existing Spirit Stone glyph or word (`UiSymbols.tex("sym_stone")` + `{lt}`), and contribution as "Contribution" / "Cống hiến".
- Rewrite the soft-knee lines as player outcomes, for example "Extra pill strength still helps past +6, but less and less; any excess also softens backlash", and move the numbers to the breakdown tooltip.
- Replace "executable / hypothetical / mod(s)" with "ready now / blocked", "routes", "lines".
- Write `seasons` / `mùa` in full in EN.
- Add a `run_l10n_ci` rule that flags `\bLT\b|\bCP\b|soft-knee|logarithm|executable|\bmods?\b` in `msgstr`.

### P2-2 · L10n · Three new ascension strings are missing from `en.po` and `vi.po`, so VI shows English · Confirmed

**Evidence:**
- `map_screen.gd:11196` `_tf("ui.trib.ascension_completed_summary", "You ascended to the Upper Realm.")`.
- `:12811-12812` `ui.trib.ascension_alert_title` / `ui.trib.ascension_alert_summary` ("Lv 110 Ascension Ritual" / "Open the Ascension Crucible…").
- None of the three keys is in either `.po`. MapScreen's `_tf` (`map_screen.gd:208-217`) falls back to the **English** literal in every locale.
- These keys are new in this diff. In the same scan, 40 missing `ui.quests.*` keys are **pre-existing** at HEAD and carry inline VI fallbacks through `_t_or`; they are out of scope here.

**Fix:** add the three keys to both `.po` files. Make `run_l10n_ci` treat `_tf`/`_t_or`/`_trf` literal keys as required catalogue keys, so a fallback cannot hide a missing key.

### P2-3 · L10n/UI · Diagram node warnings are hardcoded English with raw tag ids · Confirmed (new in diff)

**Evidence:**
- `game_query.gd:6724-6727`: `"Node %d: '%s' lacks required tag(s) [%s]; node modifier will not apply."`.
- `:6744-6747`: `"Node %d: no adjacent open node holds a '%s' art; adjacency bonus inactive."`.
- `%s` is the raw tag id. `formation_board.gd:578-583` shows `message` directly as tooltip lines.
- VI players see English and raw ids such as `'fire'`, which breaks R-12.

**Fix:** keep `code` / `missing_tags` / `required_tag` (already present) and build the text in FormationBoard through `loc.t("ui.formation.warn.scope_mismatch", …)` and `ui.formation.warn.adj_tag_unmet`, with tag names resolved through `loc.resolve_data`.

### P2-4 · Gameplay/Rulings · Subtree respec cost stops growing at 10 nodes and 3 pills · Confirmed

**Evidence:**
- `dao_do_tree.gd:967-971`: `subtree_respec_cost_lt = mini(node_count, subtree_respec_cap_mult(gd)) * unit` (default cap 10).
- `:976-979`: `subtree_respec_pill_cost = mini(ceili(pruned/4), 3)`.
- Pruning a 40-mark branch costs the same as a 10-mark branch (or 3 Tẩy Mạch Đan), while leaf-by-leaf respec costs 1 unit per mark. The player-facing copy says "(capped)".

**Why this matters:**
- "Scale without caps … cost growth is the bound" ruling (2026-11-11 / 11-24).
- Dominant pattern: with no growth past the cap, the cheapest respec is always to cut at the deepest root, so a full re-route costs about as much as a small fix.

**Fix:** use a smooth concave curve instead of a ceiling, for example `unit * n^0.8` or `unit * (10 + 4*ln(1+n-10))` past 10, and the same for pills, with the knee in `dao_do_side_trees.json`. Drop "(capped)" from the copy.

### P2-5 · Performance/ADR · The 24-sample Benchmark runs 48 fights synchronously on the UI thread · Plausible (not profiled)

**Evidence:**
- `map_screen.gd:6614-6624`: the `"benchmark_vs_reference"` branch calls `GameQuery.benchmark_vs_reference(session, 24)` inline in `_on_window_action`, not through `_job`.
- `game_query.gd:9671-9731` compiles and runs two buckets of `samples` fights each.
- The cache (`:9691-9696`) helps only on the second click. The first click on any new build blocks the frame.

**Fix:** run it through `_job.start(...)` like other heavy reads, with a busy state on the Benchmark button, and post the result back through `show_benchmark_result`.

### P2-6 · UI craft (R-3) · Several cinnabar `CommitButton`s per window in SectWindow · Confirmed

**Evidence:** `sect_window.gd` styles these as `&"CommitButton"` in the same window when enabled:
- Atone (`:2733-2735`);
- every Treasury card's "Claim Stock" (`:3013-3015`, once per slot);
- "Claim Sect Headship" (`:3112-3114`);
- "Challenge for Sect Head" (`:3147-3149`).

R-3 reserves cinnabar for at most one primary commit per window.

**Fix:** keep `CommitButton` only on the armed confirm (`_confirm_row`, `:2254`). Give the per-card and lever buttons the default brass style.

---

## P3

### P3-1 · Code · `way_effect_not_run` injection is dead, and the badge reaches into `Loc._gd`
- `dao_do_screen.gd:36` declares `way_effect_not_run`, and `:735`/`:1066` pass it to WayGraphView.
- Nothing in `src/` ever assigns it, so `way_graph_view.gd:725-744` always uses the fallback `l.get("_gd")`, a private field of `Loc` (`loc.gd:69`).
- This works today because Loc binds GameData, but it is an encapsulation leak.
- **Fix:** set `way_effect_not_run` from `MapScreen` / `GameQuery.dao_do` (pure peek), or add a public `Loc.game_data()` accessor.

### P3-2 · Code/L10n · Session result lines of the new actions are English with raw art ids
- `game_session.gd:6943-6945` "Updated guard condition for %s." and `:6990` "Updated Plain-Row priority order for %s." use the raw `art_id`, for example `basic_strike`.
- `retire_peacefully` / `attempt_ascension` lines are English too (`:8079-8082`).
- This matches the existing session convention, but these lines reach toasts.
- **Fix:** return `text_key` + params, like `history.player_peaceful_retirement` already does (`:8068-8071`).

### P3-3 · Content · "Lv 110" is hardcoded in copy while the gate is data-driven
- `ui.trib.retire_peacefully_tip`, `attempt_ascension_tip` and `ascension_alert_title` hardcode "Lv 110".
- `TribulationRules.ascension_step(gd).required_level` / `gd.ladder().level_cap` is the source of truth (`game_session.gd:7825-7826`).
- **Fix:** pass `{req}` like `ui.trib.ascension_level_gate` already does (`tribulation_screen.gd:1720-1730`).

### P3-4 · Code (data-driven rule) · `SAFE_ROADS_HAZARD_WEIGHT := 6.0` is hardcoded
- `travel.gd:23-24` is new in this diff.
- **Fix:** move it to `travel_rules.json`, next to `mode_factor`.

### P3-5 · UI/L10n · Missed-Cast rows wrap the hold tag in raw brackets, and the "Seek" copy assumes a mouse
- `fight_screen.gd:7336-7342` builds `"%.1f s · %s · [%s]…"`. R-12 bans raw bracket tokens.
- `ui.fight.autopsy_missed_casts_heading` says "(click to seek)", which assumes a mouse (ui-code rule: gamepad support).
- The art-name fallback is `FightLog.humanize_id(aid)` (`fight_playback.gd:578,595`), an English-ised id.
- **Fix:** use a coloured tag pill (`h_cls.color`) instead of brackets, "select to seek", and the localized art name.

### P3-6 · UI/UX · Inline VI fallbacks duplicate `.po` text
- `sect_window.gd` has 71 `_t_or(key, en, vi)` calls, and tribulation and succession have many more.
- Every Wave C key exists in `vi.po`, so the inline VI literals are dead copies that will drift, and `zh_CN` falls back to English.
- **Fix:** collapse to `_t(key)` once the keys are in the catalogue. Keep the fallback only for genuinely optional keys.

### P3-7 · QA coverage · The Wave C crawl skipped the Ascension mode and the Strategic Lenses
- `ui-crawl-wave-c.json` visited 675 contexts, but **0** contain `ascension` and **0** contain `lens`. Its 5 layout findings are pre-existing `Full:abode:monument` hint-versus-tab overlaps, outside Wave C.
- The "0 Wave-C layout findings" claim therefore does not cover the new Lv 110 screen or the 2-row Z4 lens toolbar at 720p.
- **Fix:** add `TribulationScreen.MODE_ASCENSION` with a pinnacle fixture, plus each lens toggle at `1280x720`, to `crawl_ui.gd`.

---

## Verified as working (compliant)

- **`succeed_heir` options round-trip.** `succession_screen.gd:436-445` emits `[heir_id, {perk_extra, defer_perk_pick, priority_item_ids, inherit_abode_escrow, reattune_abode_escrow}]`. Router `_ACT_SD` (`map_window_router.gd:85`) binds `(str, dict)`. `session_succession.gd:707-718,767-769` uses all three estate options in `_plan_continue_heir_estate` / `settle_continue_heir_estate` / `_apply_abode_escrow_to_heir`. The `heir_chosen` signal has no other listener, so there is no double dispatch.
- **Router allowlist versus signatures.** Every new Wave C action matches its `GameSession` signature and arity: `attempt_ascension(dict)`, `retire_peacefully()`, `set_retreat_wake_prefs(dict)`, `use_sect_lever_vassal(str,str)`, `use_sect_lever_dial(str,int)`, `use_sect_lever_petition_thien_xu(str)`, `buy_sect_treasury_item(int)`, `watch_auction(str,bool)`, `adopt_disciple_as_child(str,bool)`, `unallocate_way_node(str,int,bool)`, `unallocate_mastery(Variant,bool)`, `respec_subtree(int,bool)`, `claim_sect_head_succession()`, `challenge_for_sect_head()`, `enter_evergreen_tournament()`, `atone_sect_expulsion(str)`, `corroborate_discovery_clue(str,str)` and `discard_discovery_clue(str)`. A literal-emit scan found only `inspect`/`pin`/`practice_fight` unrouted, and those belong to the context menu and text panel, not Wave C.
- **Fastest/Safest road posture is real.** `places_panel.gd:771-781` → `map_screen.gd:3623-3627` → `turn.travel_safe_roads` → `turn_controller.gd:524-527` → `GameSession.travel(..., safe_roads=true)` (`game_session.gd:2255-2257`) → `Travel.plan` (`travel.gd:917, 987-988, 1020-1030`), which uses a hazard-weighted grid A* or Dijkstra. The preflight and comparison pass the same flag (`map_screen.gd:3602/3614/5228/5476`).
- **`.first.`/`.second.` prep-pick parity.** The `combat_effects.json` diff renames `thien_dao_rule.*` reads to `.first.` / `.second.`. Both producers emit them: GDScript `build_file_compiler.gd:746,770-772` and native `build_compiler.hpp:5507,5534-5537`.
- **The 19 restored out-of-fight capstones** (Every Pill Is Perfect … Wondrous Hand) are all `"not_run": true` again in `combat_effects.json`. The badge copy `ui.way.not_run_badge` "Out-of-fight rule — not yet active" / "Quy tắc ngoài chiến đấu — chưa kích hoạt" is honest. See P3-1 for how the lookup is wired.
- **Placeholder parity:** of 523 new keys, 0 are missing in VI, 0 have EN/VI placeholder mismatches, and 0 have identical EN/VI text. My caller-parameter scan raised 8 hits; all were ternary-key false positives (`way_graph_view.gd:2028-2035`, `map_screen.gd:4575-4589`, `focus_comparison.gd:978-982`, `tribulation_screen.gd:1720-1730`).
- **ADR-0005:** no added line in `src/ui` or `src/gameplay` sets `tooltip_text`. New tooltips use `TooltipLayer.set_tip` / `_UI.btn` tip dicts.
- **No raw emoji:** no emoji or R-2 glyph in added `src/ui` lines or new `msgstr`s. Only `→`, `↑`, `↓` appear, and the arrow buttons carry an `accessibility_name`.
- **ADR-0006 purity of the new `GameQuery` reads:** no `db.put`, `get_record`, `sync_player`, `_bump_state_revision` or player-field assignment on the added lines of `game_query.gd`, `query_market.gd` or `query_great_projects.gd`. The new reads use `peek_record`.
- **Opponent Intel secrecy:** `_is_secret_enemy` / `_enemy_intel_summary` (`game_query.gd:6006-6170`) blank name, realm, layers and wards for tribulation, hidden and secret bosses, and for Blind fights.
- **Preflight "Proceed Anyway":** `_preflight_bypass_once` is set and cleared around a synchronous re-dispatch (`map_screen.gd:5932-5946`), with no sticky bypass.
- **Discovery clue and wake-pref handlers** are guarded by `_busy()` (`map_screen.gd:3631, 3643, 5755`). They do call `session.run` synchronously on the main thread, which is acceptable because the actions take 0 seasons.
- **Spatial and environment terms:** no new fight rule on terrain, biome or position. "adjacent" refers only to formation diagram node adjacency.
- **`tan_tu`:** no `tan_tu` line changed in `src/` or `assets/data/`.

## Not audited (time-boxed)

- Most of C1: the act-transition ribbons, `LK_RHYTHM` crest, hold badges and companion/swarm toggles' end-to-end effect on the compiled fight.
- Build Seeds, the Strategic Lenses' data, the Formation `formation_power_pct` math, Sustain Telemetry numbers, and ItemCard matched-arts.
- Duel `fight_view` replay (C4a), `full_screen_host.gd`.
- C3b economy: Great Wonders, Evergreen Cycles/Tournament and Continental Auctions, only their signatures were checked.
- Exact refund-versus-cost arithmetic of the leaf, mastery and Way respecs (only the subtree cap in P2-4 was checked).

## Addendum: Wave B.5 regression re-check (no regressions found)

| Wave B finding | Seam re-checked | Status |
|---|---|---|
| P0-1 Lv 110 ascension unreachable with tribulation on | `event_resolver.gd:2641-2680` sets `ascension_requires_tribulation` when a pending event would deadlock `_guard(true)`. `game_session.gd:9224-9240` clears `pending_event` and then calls `attempt_ascension()`, restoring the event on refusal. | **Fixed** |
| P1-1 Post-Seclusion Emergence wrong argument count | All callers go through `session_multi_runner.gd:1024-1058` `maybe_trigger_post_seclusion_emergence`, which calls `trigger_post_seclusion_emergence(player, elapsed, opts)`, matching `event_engine.gd:273-277`. The sync `closed_door` routes there too (`game_session.gd:1986`). | **Fixed** |
| P1-2 Pinnacle "stay" boon faucet | `event_resolver.gd:2500-2518` dedupes `quest_boons` by `quest_id` (`already_held`). | **Fixed** (the boon is deduped; the `tree_points` side was not re-traced) |
| P1-3 Consign-then-cancel free respec | `consign_item` no longer refunds. The lot is flagged `consigned` / `consignor_id` (`market_auctions_clearing.gd:415-416`), and `SideTree.reconcile_orphaned_item_trees` treats that as `in_player_escrow`, not orphaned (`side_tree.gd:821-829`). | **Fixed** |
| P1-4 19 redesigned K capstones | All 19 are `not_run: true` again in `combat_effects.json`. | **Restored** |

## Addendum: other setters checked for the P1-1 defect class (inert control)

| Control | Setter | Real consumer | Status |
|---|---|---|---|
| War Room companion toggle | `set_fight_prep_beast_active` (`map_screen.gd:5691-5698`) | `_fight_prep_talismans.beast_active` → `fight_prep.beast_active` → `FighterCompiler.compile` (e.g. `game_session.gd:7842-7843`) | Live |
| War Room swarm deploy | `set_fight_prep_colony_deploy` (`:5700-5707`) | `deploy_overrides` → `fight_prep` (`:7844-7845`) | Live |
| Foreseen formation preset | `set_diagram_preset` (`:5709-5722`) | `Diagrams.player_foreseen_preset` (`diagrams.gd:836-851, 884, 1132`) | Live |
| Retreat wake preferences | `set_retreat_wake_prefs` (`game_session.gd:8768`) | `session_multi_runner.gd:605-615` `_effective_wake_prefs`; saved in `session_persistence.gd:75, 523-528` | Live and persisted |
| Auction Watch | `watch_auction` | `game_query.gd:10290-10297` modal preflight `watched_auctions` | Live |
| Fastest/Safest roads | `travel_posture_changed` | `Travel.plan` / `quickest` (see "Verified as working") | Live |
| Vassal "Press" lever | `use_sect_lever_vassal(.., "press")` | `sect_politics.gd:4171-4320`: shared lever cooldown (`_set_diplo_cooldown`), a loyalty loss, and a tribute capped by `press_tribute_frac`/`press_tribute_max` that goes into the **sect** treasury, not the player's purse | Live; no farm loop found |
| **Per-art guard / Plain-Row priority** | `set_art_guard` / `reorder_plain_art` | **none** | **Inert: P1-1** |

`attempt_ascension` end to end:
- `game_session.gd:7822-8011` compiles the player with the foreseen prep and runs the waves.
- On survival it escrows Continue-mode rewards before calling `_end_life("ascended")` (`:7960-7975`).
- MapScreen opens the result screen (`map_screen.gd:7004-7012`), and `_on_tribulation_continue` (`:11185-11199`) routes Continue mode to Succession.
- The only defect on this path is the missing VI key (P2-2).

## Tally

| Severity | IDs | Count |
|---|---|---|
| P0 | — | 0 |
| P1 | P1-1, P1-2 | 2 |
| P2 | P2-1 … P2-6 | 6 |
| P3 | P3-1 … P3-7 | 7 |
