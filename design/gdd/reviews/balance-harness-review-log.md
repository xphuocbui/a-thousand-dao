# Design Review Log — Balance Simulation Harness (`design/gdd/balance-harness.md`)

## Review — 2026-11-28 — Verdict: MAJOR REVISION NEEDED
Review mode: full · Workflow: standard
Scope signal: L
Specialists: systems-designer, game-designer, economy-designer, qa-lead, creative-director
Blocking items: 15 | Recommended: 10
Summary: While `balance-harness.md` satisfies `workflow: standard` structural completeness (6/6 required sections), preserves the sound observation-only contract, and uses `INTENT UNKNOWN` markers properly, it fails the core mandate of a reverse-documented measurement spec: factual accuracy and honest accounting of what the tools actually validate versus where they corrupt or miss data. Blocking defects span every substantive section — 11/14 downstream economy/abode/trait coverage claims are false, 4 formulas carry blocking domain/corruption errors, 6+ fatal runtime/measurement bugs in `tools/balance/*.gd` go unflagged, `#1–#4` dependencies are stale while 6 upstream systems are missing, and all 11 `[Logic]` ACs are structurally untestable on unextracted `SceneTree` scripts with 6 factual contradictions. Requires a comprehensive documentation and audit revision (preserving the commit `1f0a5fda` reverse-doc boundary and capturing required code fixes as follow-up ACs) before re-review.
Prior verdict resolved: First review
Findings:
- [BLOCKING] Dependencies: Line 574 falsely lists 11 of 14 economy/trade/abode/trait ACs (`AC-RE-36, 39, 40, 41, 42, 49`, `AC-TG-37, 38`, `Cave Abode OQ 3, 9`, `AC-NT-36`) as "Directly measured by built probes" while they are 0% implemented or broken, overstates `canh-gioi.md` OQ 22–24, and omits `AC-RE-07, 44, 59–61, 68`, `OQ 14, 19`, `AC-TG-32..36, 41`, and `progression-and-edges.md:144-149`.
- [BLOCKING] Dependencies: Lines 540–543 mark `#1 data-driven-config.md`, `#2 deterministic-sim-core.md`, `#3 world-database.md`, and `#4 time-and-turn.md` as `Undocumented (built)` despite all four existing on disk; omits 6 upstream dependencies (`#18`, `#21`, `#22`, `#45`, `#46`, `#48`); leaves cross-GDD ownership conflict with `design/gdd/debug-terminal.md:248` over `tests/performance/combat/combat_bench.gd` unresolved.
- [BLOCKING] Detailed Design / Edge Cases: Rule 8 (line 103) documents `autoplay.gd:257-262` (`don_ngo.place_types` + `p.get("type")`) as working behavior, missing a fatal runtime crash (`assets/data/events_templates.json:555-652` defines `"place_kinds"`, not `"place_types"`) and Vietnamese/English type mismatch that break Gate-3 `insight` chasing.
- [BLOCKING] Detailed Design / Edge Cases: Rule 7 (line 82) and Edge Cases omit `s.has_pending_mercy()`, missing an infinite zero-season deadlock (`game_session.gd:490-491` blocks all timed actions while `autoplay.gd:117-169` never calls `choose_mercy()`).
- [BLOCKING] Detailed Design / Edge Cases: Line 521 understates `_maybe_technique` (`autoplay.gd:316-335, 580-583`) as mild omniscience, missing a zero-season infinite livelock on continent worlds (`game_session.gd:1046` rejects unknown places, clearing `st.target` and repeating until `MAX_TURNS = 14000`).
- [BLOCKING] Detailed Design / Formulas / Dependencies: Default-on Heavenly Tribulation (`#22`, `tribulation_rules.json:4`, `game_session.gd:238, 2293`) confounds `autoplay.gd` Gate-3 `per gate` rates (`p_breakthrough × p_tribulation` with a non-combat farming bot), yet `#22` is completely absent from the GDD.
- [BLOCKING] Formulas 7 & 9: `world_census.gd:81` and `npc_cohort.gd:53` call `ProgressionEdges.npc_step_chance(..., gd)` without `db`, omitting sect `meditation_chamber` bonuses applied by `world_ticker.gd:104` (systematically biasing `fated_share > mean_p_step`); stated output ranges `[0.0, 1.0]` are also inaccurate (`[0.032, 0.70]`).
- [BLOCKING] Detailed Design / Edge Cases: `world_sim.gd:36` (and `world_census.gd:35`) leaves `ticker.event_engine == null`, skipping all off-screen NPC events (`world_ticker.gd:150`) and disabling the primary `λ ≈ 25/season` Gained Traits faucet while claiming `AC-NT-36` F6 coverage.
- [BLOCKING] Detailed Design / Formulas 11–12 / Edge Cases: `world_sim.gd:53` silently discards `money.season_check().gap`, `.burned`, and `ticker.last_money` (hiding Formula H conservation leaks and dead sinks); Formula 11 decade CAGR masks annual `ΔM/M` swings (`AC-RE-37`) and lacks `m_now < 0 -> NaN` guard on `pow()`; Formula 12 collapses rarity bands and crafted tiers across all markets into 7 coarse `KINDS`, masking `herb3` ceiling pins and per-market drift (`AC-RE-38, 42, 68`).
- [BLOCKING] Formula 1: Lines 185, 189, 192 misstate `nid, n` range (`0..8050` vs actual non-contiguous `0..9016` in `dao_do_map.json`), `node_scale` (`0.0–1.5` vs actual floor `0.25` and uncapped float purity), and output ceiling (`~60.0` vs actual `resist_pct: 750/937` keystones hitting `190.72` / `score ~285`, ~30× progression stats).
- [BLOCKING] Formula 10: Lines 440, 442 misstate `npc_edge_score.total` as `[0.0, 1.0]` and bins as `0..100`, whereas `progression_edges.gd:89-116` is unclamped (`0..1.20` for `new_cultivator()`, `0..1.55+` general -> bins `0..120`/`155+`).
- [BLOCKING] Formula 6 / Edge Cases: Line 522 flags only localization fragility on `"Roll ... vs X%."` scraping, missing active numeric corruption from `game_session.gd:2279, 2292` integer rounding (`%.0f%%` zeroes bare odds `0.3% -> 0.0`, quantizes pill odds to 1% bins under false `%.1f%%` precision, and double-records Cap `#23` retries).
- [BLOCKING] Overview / Detailed Design / Edge Cases: Multiple factual errors and unflagged dead/broken heuristics — line 48 falsely claims `"closed-door cultivation fallback"` (`autoplay.gd:169` only calls open `s.cultivate(1)`); line 64 endorses false `--world 300` isolation rationale (breaks fixed-continent economy/pools); lines 515–516 understate missing `s.shutdown()` process-hang defect (`game_session.gd:3591-3592`); unflagged `_gather()` `st.target` clobber (`autoplay.gd:178-180`), unreachable Cave Abode/grade 4–5 upgrades and omitted residence cost (`autoplay.gd:473-496`), Gate-3 Alchemy reservation deadlock (`hoa_than_dan` vs `ngung_khi_thao`/`tu_khi_dan`), and Formula 2 fixed nominal LT scaling across a 3,750× realm wealth curve.
- [BLOCKING] Acceptance Criteria: All 11 `[Logic]` ACs (`AC-BH-05..12, 15, 19, 20`) are structurally untestable as GdUnit4 unit tests today because all 4 scripts `extends SceneTree` and run CLI batches + `quit()` inside `_init()` with private `_` helpers (0 tests in `tests/`); must reclassify CLI-only checks as `[Integration]` and add a Follow-Up AC for `RefCounted` extraction.
- [BLOCKING] Acceptance Criteria: Six factual/internal contradictions — `AC-BH-10` cites wrong `Rule 10` (`npc_cohort.gd`), `AC-BH-04` says 1 row line vs actual 2 lines, `AC-BH-14` says year 0 prints `ms per season` (prints `generated in %.1f s`), `AC-BH-15` misclassified as `[Logic]`, `AC-BH-16` asserts unconditional decade politics, lines 645 & 647 contradict `AC-BH-18` & `AC-BH-20`, and `AC-BH-19` uses ambiguous `or` in THEN.
- [RECOMMENDED] Overview: Add a concise *Validated Pillars & Blind Spots* subsection mapping Pillars 1 (*Your Dao, Your Name*) and 3 (*Power Is Built, Not Given*) as unmeasured by `#33` (keeping `Player Fantasy` advisory at `standard`) to guard against Goodhart drift.
- [RECOMMENDED] Formulas: Tighten secondary domain/boundary details across F2 (`deadly: true`, negative `tam_ma`/`dan_doc`, all-illegal softlock), F3 (`items_recipes.json:22` 0-fuel breakthrough recipes, away-from-home `money_needed` drop, `st.tech_price` leak, `_at_market_shop` reserve/age/batch flaws), F4 (`left` max `~1300`, non-recipe pill crash), F5 (`[0..539]×[0..359]` domain, unguarded `at.tile`, sealed secret realms), F7 (4,000-season truncation of high-realm NPCs), F8 (`_note_fates` O(N_dead) timing contamination), and F12 (`p_c in [0.5, 4.0]`, active-sect filtering).
- [RECOMMENDED] Acceptance Criteria: Harden `AC-BH-01..17` fixtures, concrete timing-line regex exclusions, positive/negative boundary pairs, and black-box vs white-box splits, and add Follow-Up ACs (`AC-BH-21..25`) for `don_ngo.place_kinds`, `has_pending_mercy()`, `_maybe_technique` livelock, `world_census`/`npc_cohort` `db` + per-gate `mean_p`, `world_sim` `event_engine` + `gap`/`burned`, and `RefCounted` helper extraction.
- [RECOMMENDED] Dependencies: Replace dense Downstream Dependencies prose (`:574-575`) with a structured Verification Traceability Table separating *Verified today*, *Partially/distortedly measured*, *Unbuilt gap*, and *Superseded*, and log a sync item to remove `#33` attribution of `combat_bench.gd` from `design/gdd/debug-terminal.md:248`.
- [RECOMMENDED] Edge Cases: Flag `world_census.gd` default footgun (`--years 200 <= --burn 500` always emits 0 arrivals) and `--edges N` `ngoai_mon`-only rank bias.
- [RECOMMENDED] Edge Cases: Flag `npc_cohort.gd:42, 44, 57` hardcoded `4` seasons/year alongside `world_sim.gd:49`, plus `autoplay.gd:49` `.replace("any", "")` substring bug and empty-arg `_list_arg()[0]` crash.
- [RECOMMENDED] Edge Cases: Document unexercised player economic loops (`s.sell()`, stone cultivation `#43 Formula J`, provision baskets `#43 Formula L2`, `"purity"` pills, `field_plots: 0.0`, blind `phi_kiem` refining spam) so `autoplay.gd`'s `max_lt` is not misread as player-economy health.
- [RECOMMENDED] Acceptance Criteria: Add missing Formula 3 coverage for Cave Abode grade raise, settled residence upgrade, and underfunded mission trigger.
- [RECOMMENDED] Open Questions: Reframe Open Questions 1 & 4 explicitly around `balance-depth.md` (multi-policy presets only for mandated `canh-gioi.md` macro fixtures and `--tribulation off` isolation, not chasing OP build outliers) and add `world_sim.gd` / trader / crafter probe scope.
- [RECOMMENDED] Edge Cases / Dependencies: Note `world_sim.gd:115` beast-filtering inconsistency (`db.living()` vs line 111 non-beast filter) and check whether S11 event-log compaction can invalidate `_events_since(db, seen_events)`.
Reviewed-Content-Hash: design/gdd/balance-harness.md 6df271aa1c5afbc64eace095a016eae019cedc90
Reviewed-Content-Hash: design/registry/entities.yaml ac202b48fab3468565790c9d69ba522b729874f8
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/canh-gioi.md 0895674473ce7c4144af8cd36832e246e0263345
Reviewed-Content-Hash: design/gdd/regional-economy-trade.md 9257bff46dc73ef5a8edc524933e48acffcc42f3
Reviewed-Content-Hash: design/gdd/npc-traits.md a0b8ada2b6921f873c1220a787cd379fc6560eb2
Reviewed-Content-Hash: design/gdd/trade-goods.md 4114de5549c4bfffef3fe811c59a175c6cac4188
Reviewed-Content-Hash: design/gdd/cave-abode.md 778872c293211717a7ebe29e9e4e62de1fa1f5f8
Reviewed-Content-Hash: design/gdd/data-driven-config.md ff5c1a26f83e547c716a46e5bec2320538f7a8c4
Reviewed-Content-Hash: design/gdd/deterministic-sim-core.md 65adb8b545b1b5b2b2e490e2328330ad343fbf84
Reviewed-Content-Hash: design/gdd/world-database.md 341c60f71038ebb85a0d8966e1f0aa200ce583dc
Reviewed-Content-Hash: design/gdd/time-and-turn.md bbddcefe092a86dad4eaa868cc4187ad9a4e8d58
Reviewed-Content-Hash: design/gdd/debug-terminal.md ba940067d8585e45ca174dd9661b494d9775c0c3
Reviewed-Content-Hash: design/gdd/systems-index.md 41c9613a1e530d9fd746222c8978e21b80c6b731
Reviewed-Content-Hash: design/quick-specs/progression-and-edges.md ac7c82e6a0e3bfb382df37a87c62a520ff318ba4
Reviewed-Content-Hash: docs/architecture/architecture.md 13ff6e31898963dfbf6ebf54bb83e21fde91bacb
Reviewed-Content-Hash: docs/architecture/adr-0002-random-streams.md 61b3238ab4b82de62a35fb2d98f29ed011cf4c57
Reviewed-Content-Hash: docs/architecture/adr-0006-game-session-facade.md 8c515a8911a34eaff03c8871d8e5e71e6f74c81f
Reviewed-Content-Hash: docs/debug-terminal.md 93219ab8050999ba39c4a49a2166d3cd410ff29d

---

## Review Round 2 — 2026-11-28 — Verdict: APPROVED
Review mode: full · Workflow: standard
Scope signal: L
Specialists: systems-designer, game-designer, economy-designer, qa-lead, creative-director
Blocking items: 0 | Recommended: 4
Summary: Unanimous panel approval (`systems-designer`, `game-designer`, `economy-designer`, `qa-lead`, `creative-director`) after Fix Wave 1. All 15 Round 1 blocking items and all 10 Round 1 recommended items are cleanly resolved against commit `1f0a5fda` code, JSON data, ADRs, and sibling GDDs (`gdd-structure-check.sh`: 6/6 required sections present, 0 placeholders; all 37 referenced dependency files exist; `combat_bench.gd` ownership synced with `design/gdd/debug-terminal.md:307`). Unfixed `1f0a5fda` script bugs and the 5 unratified `INTENT UNKNOWN` boundaries are transparently documented in *Unhandled Gaps Observed* / *Open Questions and Follow-Up Work* and cleanly partitioned into Baseline (`AC-BH-01..04, 13..17`), `AC-BH-25`-gated `1f0a5fda` `[Logic]` (`AC-BH-05..12`), and Target/Follow-Up (`AC-BH-18..25`) Acceptance Criteria.
Prior verdict resolved: Yes

### Round 1 Blocker Verification Table

| # | Round 1 Blocking Item | Resolved? | Round 2 Verification Evidence (`1f0a5fda`) |
|---|---|---|---|
| 1 | False downstream coverage claims (11/14 economy/trade/abode/trait ACs, `canh-gioi.md` OQ 22–24, omitted ACs & `progression-and-edges.md:144-149`) | **Yes** | Replaced with structured *Downstream Verification Traceability* table (`:648-663`) separating *Verified today*, *Partially/distortedly measured*, *Broken*, *Unbuilt gap (0% measured)*, and *Superseded*; all cited AC/OQ IDs verified by `economy-designer` and `game-designer`. |
| 2 | Stale `#1–#4` `Undocumented (built)` labels, 6 missing upstream deps (`#18, #21, #22, #45, #46, #48`), and `combat_bench.gd` ownership conflict with `debug-terminal.md` | **Yes** | `#1–#4` link to existing GDDs (`:606-609`); all 6 missing upstreams added (`:622, 624, 625, 637, 638, 640`); all 37 referenced files verified present on disk; `combat_bench.gd` assigned to Combat `#21` (`:39, 645`) and synced in `design/gdd/debug-terminal.md:307`. |
| 3 | `don_ngo.place_types` fatal crash & VN/EN type mismatch (`autoplay.gd:257-262`, `events_templates.json:555-652`) | **Yes** | Honestly documented as fatal crash (`"place_kinds"`, not `"place_types"`) + VN/EN mismatch (`:18, 111, 169, 552`) with Follow-Up `AC-BH-21` (`:709, 753`). |
| 4 | Missing `s.has_pending_mercy()` zero-season infinite deadlock (`autoplay.gd:117-169`, `game_session.gd:490-491`) | **Yes** | Flagged in Summary (`:18`), Rule 7 step 1 (`:90`), Unhandled Gaps (`:553`), Dependencies (`:610`), and Follow-Up `AC-BH-22` (`:710, 754`). |
| 5 | `_maybe_technique` continent zero-season infinite livelock (`autoplay.gd:316-335, 580-583`, `game_session.gd:1046`) | **Yes** | Documented as zero-season infinite livelock on unknown markets until `MAX_TURNS = 14000` (`:18, 93, 554`) with `_nearest_market` BFS note and Follow-Up `AC-BH-20(a)` (`:708, 752`). |
| 6 | Default-on Heavenly Tribulation (`#22`) confounding Gate-3 rates (`tribulation_rules.json:4`, `game_session.gd:238, 2293`) | **Yes** | Documented across `:18, 50, 87, 385, 565, 625, 650, 661, 733-740` (`p_breakthrough × p_tribulation` with a non-combat farming bot). |
| 7 | Formulas 7 & 9 omitted `db` argument (`world_census.gd:81`, `npc_cohort.gd:53` vs `world_ticker.gd:104`) & `[0.0, 1.0]` range error | **Yes** | Omitted `db` (`meditation_chamber` `+0.005/lvl`, `progression_edges.gd:136-139`) documented at `:122, 130, 413, 455, 566` with `AC-BH-23` (`:711`); ranges corrected to `[0.032, 0.70]` and per-gate bounds matching `character_edges.json:38-43` (`:415, 457`). |
| 8 | Unwired `ticker.event_engine == null` in `world_sim.gd:36` & `world_census.gd:35` (`world_ticker.gd:150`) breaking `AC-NT-36` | **Yes** | Documented at `:18, 48, 128, 136, 141, 567, 626, 656` with Follow-Up `AC-BH-24` (`:712, 756`). |
| 9 | Discarded `MoneyLedger` `.gap`/`.burned`/`ticker.last_money` (`world_sim.gd:53`), Formula 11 CAGR/NaN/partial-decade defects, Formula 12 coarse 7-`KINDS` collapse | **Yes** | All verified and documented at `:46, 137, 493-494, 502, 515-522, 568-571, 653-654` with Follow-Up `AC-BH-19` & `AC-BH-24` (`:707, 712`). |
| 10 | Formula 1 `nid, n` range, `node_scale` floor/uncapped purity, and `resist_pct: 750/937` keystone ceiling | **Yes** | Corrected to non-contiguous `0..9016` (8,051 nodes), `node_scale >= 0.25` uncapped (`dao_do_tree.gd:478-479`), and `#9014` (`190.72`) / `#9006` (`156.66`) ~30× distortion (`:208-220`). |
| 11 | Formula 10 misstated `[0.0, 1.0]` / `0..100` bins vs unclamped `npc_edge_score.total` (`progression_edges.gd:89-116`) | **Yes** | Corrected to unclamped `[0.0, 1.20]` for `new_cultivator()` (`0..120` bins) and `[0.0, 1.55+]` general (`0..155+` bins; `:473-479, 687`). |
| 12 | Formula 6 active numeric corruption on `"Roll %.0f vs %.0f%%."` scraping (`game_session.gd:2279, 2292`) | **Yes** | Bare-odds zeroing (`0.3%–0.4% -> 0.0`), 1% quantization under `%.1f%%`, Cap `#23` double-recording, and localization fragility all documented (`:46, 114, 386, 396, 572, 708`). |
| 13 | Factual errors & unflagged dead/broken heuristics (`s.cultivate(1)`, `--world 300`, `s.shutdown()` hang, `_gather()` clobber, dead `CaveAbode`/unreachable grades 4–5/omitted cost, Gate-3 Alchemy deadlock, Formula 2 3,750× curve) | **Yes** | Every sub-item resolved accurately against `1f0a5fda` (`:47, 71-72, 96, 101, 103, 106, 240, 282-283, 555, 573, 586-591`) and tracked in `AC-BH-18` / `AC-BH-20` / Follow-Up Work. |
| 14 | All 11 `[Logic]` ACs structurally untestable on `extends SceneTree` scripts (`_init()` + `quit()`, 0 tests) | **Yes** | CLI checks (`AC-BH-15, 19, 20`) reclassified to `[Integration]`; remaining 8 `[Logic]` ACs (`AC-BH-05..12`) partitioned as gated on `AC-BH-25` (`RefCounted` extraction; `:672, 691-702, 713`). |
| 15 | Six AC factual/internal contradictions (`AC-BH-04, 10, 14, 15, 16, 18, 19, 20`) | **Yes** | All 6 resolved and verified by `qa-lead` (plus all 6 `AC-BH-02` timing regexes verified exact against `tools/balance/*.gd`). |
| R1–R10 | All 10 Round 1 Recommended Revisions | **Yes** | *Validated Pillars & Blind Spots* (`:42-50`), F2–F12 boundary tightening, hardened ACs/regexes/`AC-BH-21..25`, Traceability Table, `world_census` default footgun & `ngoai_mon` bias, hardcoded `4` seasons & CLI traps, unexercised economic loops, F3 AC coverage (`AC-BH-08`), `balance-depth.md` OQ framing, and `world_sim.gd:115` beast filter + S11 compaction risk all addressed. |

### Specialist Disagreements
None on verdict or blockers (unanimous `APPROVED`, 0 Blocking). Minor severity calibration on two non-blocking items (`Formula 3 / AC-BH-08` `blocked` precondition and `AC-BH-21` `EventConditions.place_kind_of` helper: `systems-designer` tagged Recommended vs `qa-lead`/`game-designer` Nice-to-Have) adjudicated by `creative-director` as Recommended below.

Findings:
- [RECOMMENDED] Dependencies (`:650-651`) `[game-designer, economy-designer, creative-director]`: Group `canh-gioi.md` `AC-CG-30` and `AC-CG-31` symmetrically in the Downstream Verification Traceability table (both require the same unbuilt gate fixture and rolled-purity `--elements` mode per `canh-gioi.md:1721-1738, 2016` and are approximated today by full-life `autoplay.gd`), and annotate `canh-gioi.md` `OQ 23` as closed for Đạo Đồ v5 + Stage 11B (re-opens only when `#39` The Way's `q_way` ships, per `canh-gioi.md:2046`) to prevent unneeded rebalance loops against `balance-depth.md`.
- [RECOMMENDED] Acceptance Criteria / Follow-Up Work (`:712, 756`) `[economy-designer, creative-director]`: Extend `AC-BH-24` (or OQ 1 Option B follow-up) to schedule per-year `ΔM / M` min/max (`AC-RE-37`) and per-band / per-market `P` & ceiling-streak duration (`AC-RE-38, 42, 68`) reporting in `world_sim.gd` so the follow-up fix closes the Formula 11–12 masking blind spots.
- [RECOMMENDED] Formulas / Acceptance Criteria (`:282-283, 698`) `[systems-designer, qa-lead, creative-director]`: Include the `blocked == true` precondition (`CaveAbode.used >= slots` or an owned formation at `ceiling < fmax`, `autoplay.gd:481-486`) in Formula 3's Cave Abode / settled-residence predicate rows and `AC-BH-08` so post-`AC-BH-25` unit fixtures are self-contained.
- [RECOMMENDED] Acceptance Criteria / Follow-Up Work (`:709, 753`) `[systems-designer, game-designer, qa-lead, creative-director]`: Recommend the canonical `EventConditions.place_kind_of(p, gd)` helper (`src/gameplay/events/event_conditions.gd:325-336`) rather than raw `p.get("kind")` in `AC-BH-21` so Gate-3 `insight` chasing supports both fixed-continent and legacy random worlds.
- [NICE-TO-HAVE] Overview / Formulas / Edge Cases / Acceptance Criteria `[systems-designer, game-designer, economy-designer, qa-lead]`: Clarify `--world 300` fixed-continent population decay (~1,748 living authored cast ≈ 2.9× initial cut decaying toward `300` ≈ 16.7× as cast ages out); note Formula 1 `~285+` is a loose `1.5 × 190.72` theoretical bound (~191–210 actual around `#9014`) and clarify `:758` *"normalize `TREE_WEIGHTS` by stat scale (modifier W-value)"*; note `_at_market_shop:566` secondary non-recipe pill `.effect` crash, `AC-BH-03` `seed %4d` padding (`seed  101 tan_tu`), `AC-BH-19` `ProjectSettings.globalize_path()`, `world_census.gd:35` `event_engine` alignment with `AC-BH-24`, `AC-TG-32b/32c` + secondary downstream OQs, and post-`AC-BH-25` test decomposition (`AC-BH-04` 3-branch coverage, `AC-BH-20` sub-clause tests, stateful policy helpers alongside pure helpers in `AC-BH-25`).
Reviewed-Content-Hash: design/gdd/balance-harness.md 5ec4d5950c6d67299616c17d3d3fc1152e9b23a1
Reviewed-Content-Hash: design/registry/entities.yaml ac202b48fab3468565790c9d69ba522b729874f8
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/canh-gioi.md 0895674473ce7c4144af8cd36832e246e0263345
Reviewed-Content-Hash: design/gdd/regional-economy-trade.md 9257bff46dc73ef5a8edc524933e48acffcc42f3
Reviewed-Content-Hash: design/gdd/npc-traits.md a0b8ada2b6921f873c1220a787cd379fc6560eb2
Reviewed-Content-Hash: design/gdd/trade-goods.md 4114de5549c4bfffef3fe811c59a175c6cac4188
Reviewed-Content-Hash: design/gdd/cave-abode.md 778872c293211717a7ebe29e9e4e62de1fa1f5f8
Reviewed-Content-Hash: design/gdd/data-driven-config.md 10605319f875dec29f42ee77c739b39195d06e98
Reviewed-Content-Hash: design/gdd/deterministic-sim-core.md d41aa70b8b3186ee13c1856dd4fcef8809f72697
Reviewed-Content-Hash: design/gdd/world-database.md a3dac1b2cfa10d5173cf99ff9b85b1fdc41be1f2
Reviewed-Content-Hash: design/gdd/time-and-turn.md af01d4ba1f21c22fff0269b10ee4067608d7cc64
Reviewed-Content-Hash: design/gdd/save-load.md 25288c602eed8b8fba1bf8815d45f0c7e429e835
Reviewed-Content-Hash: design/gdd/debug-terminal.md b6f0a9319394d7ba569aa035286bde2db4368b14
Reviewed-Content-Hash: design/gdd/thien-kiep.md 7db021c51bd40fc8d410bd89dbdf42841001a5d3
Reviewed-Content-Hash: design/gdd/provinces.md 9767e2b53179895bd5cef09a76fabf0b5eb60dd3
Reviewed-Content-Hash: design/gdd/living-world-tick.md a6c2b97ddd3c929c680ff3e07257cc16de3131d3
Reviewed-Content-Hash: design/gdd/systems-index.md 41c9613a1e530d9fd746222c8978e21b80c6b731
Reviewed-Content-Hash: design/quick-specs/progression-and-edges.md ac7c82e6a0e3bfb382df37a87c62a520ff318ba4
Reviewed-Content-Hash: docs/architecture/architecture.md 13ff6e31898963dfbf6ebf54bb83e21fde91bacb
Reviewed-Content-Hash: docs/architecture/adr-0002-random-streams.md 61b3238ab4b82de62a35fb2d98f29ed011cf4c57
Reviewed-Content-Hash: docs/architecture/adr-0006-game-session-facade.md 8c515a8911a34eaff03c8871d8e5e71e6f74c81f
Reviewed-Content-Hash: docs/architecture/adr-0008-provinces-as-world-records.md d7eb93bcd1be57516592f703b2e2491e728fb9b2
Reviewed-Content-Hash: docs/debug-terminal.md 93219ab8050999ba39c4a49a2166d3cd410ff29d

---

## Review Round 3 — 2026-11-28 — Verdict: APPROVED
Review mode: full · Workflow: standard
Scope signal: L
Specialists: systems-designer, game-designer, economy-designer, qa-lead, creative-director
Blocking items: 0 | Recommended: 1
Summary: Unanimous 5-agent panel approval (`systems-designer`, `game-designer`, `economy-designer`, `qa-lead`, `creative-director`) after Fix Wave 2. All 4 Round 2 recommended items and all Round 2 nice-to-have items are cleanly resolved against commit `1f0a5fda` code, JSON data, ADRs, and sibling GDDs (`gdd-structure-check.sh`: 6/6 required `standard`-tier sections present, 0 placeholders; 44/44 referenced files exist; 0 contradictions across all 6 updated sibling GDDs). Pillar alignment and the `balance-depth.md` Goodhart guardrail cleanly protect Pillars 1 & 3 from mono-bot over-tuning while maintaining strict reverse-doc honesty; one non-blocking Recommended precision fix (Formula 1 `:215` parenthetical) and 7 Nice-to-Have polish notes are logged for future follow-up.
Prior verdict resolved: Yes (Prior recommendations verified: Yes)

### Structural, Dependency, Registry & Sibling Checks
- **Completeness (`workflow: standard`):** `6/6` required sections present (`Overview`, `Detailed Rules` via `## Detailed Design`, `Formulas`, `Edge Cases`, `Dependencies`, `Acceptance Criteria`); `0` `PLACEHOLDER`s; `Player Fantasy` and `Tuning Knobs` absent (both advisory at `standard`).
- **Dependency Graph:** `44/44` referenced GDD, quick-spec, ADR, and docs files exist on disk (`0` missing). Bidirectional alignment verified across all 6 sibling GDDs changed since Round 2 (`data-driven-config.md:45, 108, 294, 371`, `deterministic-sim-core.md:46, 648`, `world-database.md:374`, `time-and-turn.md:672`, `debug-terminal.md:307`, `save-load.md`).
- **Registry Values (`design/registry/entities.yaml`):** `0` entries owned by `#33`; whole-doc search across all `522` registry entries yielded `3` hits on `tribulation_enabled` (`:87, 565, 733`). Registry retains stale `2026-11-06` `false` (*"False until the full fight is built"*), whereas `assets/data/tribulation_rules.json:4` at commit `1f0a5fda` is `true` — accurately documented by `balance-harness.md` (`0` GDD conflicts).

### Round 2 Recommendation & Fix Wave 2 Verification Table

| # | Round 2 Item | Verified? | Round 3 Verification Evidence (`1f0a5fda`) |
|---|---|---|---|
| Rec 1 | Symmetrical grouping of `canh-gioi.md` `AC-CG-30`/`AC-CG-31` & `OQ 23` closed-for-v5+Stage11B annotation | **Yes** | `:650-651` groups both `AC-CG-30` and `AC-CG-31` in the unbuilt gate-fixture / rolled-purity row (approximated by full-life `autoplay.gd`, Gate 3 confounded by `#22`) and annotates `OQ 23` closed ON TARGET until `#39` `q_way` ships (`canh-gioi.md:1721-1738, 2016, 2046`). Verified by `game-designer` & `systems-designer`. |
| Rec 2 | Extend `AC-BH-24` & Follow-Up Work with annual `ΔM / M` min/max (`AC-RE-37`) and per-band / per-market `P` & ceiling-streak duration (`AC-RE-38, 42, 68`) | **Yes** | `:712, 756` schedules both annual `ΔM / M` min/max and per-band / per-market `P` + longest `P >= P_max` streak alongside `MoneyLedger` `.gap`/`.burned` and `ticker.event_engine` wiring in both `world_sim.gd` and `world_census.gd`. Verified by `economy-designer`, `systems-designer` & `qa-lead`. |
| Rec 3 | Include `blocked == true` precondition in Formula 3 & `AC-BH-08` for Cave Abode & settled residence upgrades | **Yes** | `:282-283, 698` adds exact `blocked == true` predicate (`CaveAbode.used >= slots` or owned formation at `level >= ceiling` with `ceiling < fmax`) plus `blocked == false` negative checks matching `autoplay.gd:481-495`. Verified by `systems-designer`, `economy-designer` & `qa-lead`. |
| Rec 4 | Recommend canonical `EventConditions.place_kind_of(p, gd)` in `AC-BH-21` | **Yes** | `:709, 753` cites `EventConditions.place_kind_of(p, gd)` (`src/gameplay/events/event_conditions.gd:325-336`), covering fixed-continent `kind` and legacy `type` fallback. Verified by `systems-designer`, `game-designer` & `qa-lead`. |
| NTH | Round 2 Nice-to-Haves (`--world 300` decay, F1 `#9014`/`#5285`/`#9006` + W-value note, `_at_market_shop:566` crash, `AC-BH-03` `seed %4d`, `AC-BH-04` 3-branch stop, `AC-BH-19` `ProjectSettings.globalize_path()`, `AC-BH-24` `world_census` `event_engine`, `AC-BH-25` stateful helpers, `AC-TG-32b/32c` + `OQ 6, 11`) | **Yes** *(1 minor F1 wording note)* | All applied and verified against `1f0a5fda` (`world_history.json` `1,748` living cast, `dao_do_map.json` `#9014 = 190.80` / `#5285 = 95.52` / `#9006 = 156.68`, `autoplay.gd:566, 674`, Godot 4.7 `ProjectSettings.globalize_path` + `DirAccess.make_dir_recursive_absolute`, `trade-goods.md:1005-1073`). Residual F1 `:215` `"at node_scale = 1.5"` parenthetical logged as non-blocking Recommended below. |

### Specialist Disagreements
None. All 4 specialists (`systems-designer`, `game-designer`, `economy-designer`, `qa-lead`) and `creative-director` returned `APPROVED` with `0` Blocking items and disjoint non-blocking notes.

Findings:
- [RECOMMENDED] Formulas (`:215`) `[systems-designer, creative-director]`: Remove *"at `node_scale = 1.5`"* from the Formula 1 `#9014` parenthetical (`"(rising to ~286+ at node_scale = 1.5, or as a loose 1.5 × 190.72 theoretical lookahead bound)"`), because all 23 keystones (`#8994..#9016`, `assets/data/dao_do_map.json:8040-8062`) carry `"area": "exact"` and `DaoDoTree.node_scale()` (`src/gameplay/dao_do/dao_do_tree.gd:433, 440-449`) permanently returns `1.0`; clarify that `1.5 × 190.72 ≈ 286.1` is strictly a loose graph-agnostic theoretical lookahead bound while actual v5 peak score around `#9014` reaches `~190.84` at `purity = 100` (with `#5285` at `95.60`).
- [NICE-TO-HAVE] Overview (`:55`) `[systems-designer]`: Append `(Status: Proposed)` to the `docs/architecture/adr-0006-game-session-facade.md` citation for parity with sibling reverse-documented GDDs (`debug-terminal.md:43`, `world-database.md:50`, `deterministic-sim-core.md:14`).
- [NICE-TO-HAVE] Dependencies (`:662`) `[game-designer]`: In the `dao-do.md` traceability row, add `AC-KMD-50` (`dao-do.md:1127-1132`, partially measured via `npc_cohort.gd`/`autoplay.gd`) and classify `AC-KMD-07` (`dao-do.md:1001-1003`, requires W-power readout not printed by `autoplay.gd`) as an unbuilt reporting gap rather than *"partially exercised"*.
- [NICE-TO-HAVE] Open Questions (`:723, :738`) `[game-designer]`: Update `AC-CG-30` to `AC-CG-30/31` in OQ 1 and OQ 4 parentheticals for symmetry with `:651`.
- [NICE-TO-HAVE] Acceptance Criteria (`:712`) `[economy-designer]`: Implementation note for `AC-BH-24` — read per-cause burn breakdowns (including `burn_abode` and `burn_stone`) from `money.books().burned` (`src/gameplay/economy/money_ledger.gd:157, 180, 258`) rather than `ticker.last_money` (`src/gameplay/economy/world_money.gd:32-44`).
- [NICE-TO-HAVE] Acceptance Criteria (`:713`) `[qa-lead]`: In `AC-BH-25`, add `e.g.,` (or also name `_spend_points`, `_invest`/`_home_up`, `_at_market_shop`) in the stateful policy helpers parenthetical.
- [NICE-TO-HAVE] Acceptance Criteria (`:707`) `[qa-lead]`: Implementation note for `AC-BH-19` — guard empty `parent_dir` (and prefer `ProjectSettings.globalize_path(out_path).get_base_dir()`, matching `src/gameplay/meta/codex_store.gd:74-76`) so bare relative filenames like `--out sim-11.md` work cleanly.
- [NICE-TO-HAVE] Acceptance Criteria (`:700`) `[qa-lead]`: In `AC-BH-10`, add *"with `plan.recipe` not yet craftable (`find_ingredients.ok == false`)"* to the `GIVEN` clause so bypassing `autoplay.gd:420` into the training loop is explicit.
Reviewed-Content-Hash: design/gdd/balance-harness.md dd1e3287404637765cea6812aa46cf67ed269244
Reviewed-Content-Hash: design/registry/entities.yaml ac202b48fab3468565790c9d69ba522b729874f8
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/canh-gioi.md 0895674473ce7c4144af8cd36832e246e0263345
Reviewed-Content-Hash: design/gdd/regional-economy-trade.md 9257bff46dc73ef5a8edc524933e48acffcc42f3
Reviewed-Content-Hash: design/gdd/npc-traits.md a0b8ada2b6921f873c1220a787cd379fc6560eb2
Reviewed-Content-Hash: design/gdd/trade-goods.md 4114de5549c4bfffef3fe811c59a175c6cac4188
Reviewed-Content-Hash: design/gdd/cave-abode.md 778872c293211717a7ebe29e9e4e62de1fa1f5f8
Reviewed-Content-Hash: design/gdd/data-driven-config.md e70a4f5d94f8b091348024073f4fccae86b9ef15
Reviewed-Content-Hash: design/gdd/deterministic-sim-core.md d3a070b3a9036c542b9d7116573f32f457f06b75
Reviewed-Content-Hash: design/gdd/world-database.md 26d70d8b3186f2d95d56caacbc69b674f5cdebb4
Reviewed-Content-Hash: design/gdd/time-and-turn.md a872b5506d5afd0dd92da88a2b6c6483c7948cdc
Reviewed-Content-Hash: design/gdd/save-load.md bd47b8d27bdf64999f3eed10edda7b1e867390de
Reviewed-Content-Hash: design/gdd/debug-terminal.md dbd0db72331f8734883913066a619d556fa9c5a7
Reviewed-Content-Hash: design/gdd/thien-kiep.md 7db021c51bd40fc8d410bd89dbdf42841001a5d3
Reviewed-Content-Hash: design/gdd/provinces.md 9767e2b53179895bd5cef09a76fabf0b5eb60dd3
Reviewed-Content-Hash: design/gdd/living-world-tick.md a6c2b97ddd3c929c680ff3e07257cc16de3131d3
Reviewed-Content-Hash: design/gdd/dao-do.md 21f2f58a64dadc755c3364d46730d2e533317eda
Reviewed-Content-Hash: design/gdd/systems-index.md 41c9613a1e530d9fd746222c8978e21b80c6b731
Reviewed-Content-Hash: design/quick-specs/progression-and-edges.md ac7c82e6a0e3bfb382df37a87c62a520ff318ba4
Reviewed-Content-Hash: docs/architecture/architecture.md 13ff6e31898963dfbf6ebf54bb83e21fde91bacb
Reviewed-Content-Hash: docs/architecture/adr-0002-random-streams.md 61b3238ab4b82de62a35fb2d98f29ed011cf4c57
Reviewed-Content-Hash: docs/architecture/adr-0006-game-session-facade.md 8c515a8911a34eaff03c8871d8e5e71e6f74c81f
Reviewed-Content-Hash: docs/architecture/adr-0008-provinces-as-world-records.md d7eb93bcd1be57516592f703b2e2491e728fb9b2
Reviewed-Content-Hash: docs/debug-terminal.md 93219ab8050999ba39c4a49a2166d3cd410ff29d
