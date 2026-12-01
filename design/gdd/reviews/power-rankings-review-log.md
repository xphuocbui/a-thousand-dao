# Power Rankings: Review Log

## Review — 2026-11-14 — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 5 | Recommended: 6
Summary: All six required sections are present and every formula example and AC number checks out by hand. The blockers were gaps in the rules: a conflict with Combat rule 17 on NPC duels, a season budget that ignored the ~64,000-fight world-generation panel backlog and steady-state panel demand, a States table that disagreed with the breakthrough and data-version edge cases, an ambiguous "rated", and a seed key without the fight index. All five were resolved in the same session (user decisions: world-generation panels at load, `panel_budget_share` 0.5, "rated" = any state, the Combat rule 17 amendment noted here and owed by combat.md); a fresh re-review decides Approved.
Prior verdict resolved: First review
Findings:
- [BLOCKING] Core Rules 11 / Dependencies: world fights by rating roll contradict Combat rule 17 and the registry's `rating_clash` note (NPC duels run the full fight); only `display_power` was listed as owed. Resolved: rule 17 added to the owed Combat amendment.
- [BLOCKING] Formulas, Season budget / rule 14: world generation leaves ~64,000 panel fights (6–7 seasons of budget, no matchmaking meanwhile); ~110 panels a season was an unstated 2 % build-change rate. Resolved: rule 16 (panels at load), `panel_budget_share` 0.5, stated assumed rate, Kết Đan round robin moved after matchmaking.
- [BLOCKING] States and Transitions: breakthrough → Provisional, old save → Provisional, and data-version change on Provisional fighters missing; rule 5 listed realm change as Stale. Resolved.
- [BLOCKING] Core Rules 8, 9, Edge Cases: "rated" ambiguous between the Rated state and any rating. Resolved: any state.
- [BLOCKING] Core Rules 13: seed key lacked the fight index (ADR-0003 decision 4 has it), so repeated fights of one pair in a season shared a seed. Resolved; AC-PR-23 extended.
- [RECOMMENDED] Dependencies: bidirectional notes (Combat, Realms, Sects, Living World Tick), registry entries for this GDD's formulas, `display_power` deprecation. Systems index row added (#44).
- [RECOMMENDED] Tuning Knobs: section absent (advisory at standard); constants and safe ranges scattered in Formulas tables.
- [RECOMMENDED] Formulas G: rationale said 131 and "within 4"; 400·log10(1.45²) is 129, 45/stage is within 6. Fixed.
- [RECOMMENDED] Season budget: population figures (28 top fighters, 200 Kết Đan) did not match world_generation.json weights (~30, ~190). Fixed.
- [RECOMMENDED] Edge Cases: world fights ignore injury (the old duel's `injured_power_floor`); state whether an injured NPC fights at full rating.
- [RECOMMENDED] Acceptance Criteria: add a minimum spread of panel base ratings per realm on a generated world (Open Question 1: Luyện Khí panels saturate near 760).
Follow-up: ADR-0003 needs a short amendment for rule 16 (panels at load) and `panel_budget_share`.
Reviewed-Content-Hash: design/gdd/power-rankings.md c31ffa950e6f8bc1baab18ead8cf443ebf3a9921
Reviewed-Content-Hash: design/registry/entities.yaml 8b69ba1acdd496e1dd852edcdb95bed4ba7903b5
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/combat.md 16f6c74f5052fba36d5d31a7bfaf34afa96697d3
Reviewed-Content-Hash: design/gdd/systems-index.md a82ace6d07fefa9092f1e1257b3f5856951d9b1b
Reviewed-Content-Hash: assets/data/world_generation.json 040a8757ebf71a85c03c9d77378017171d65e7d0
Reviewed-Content-Hash: assets/data/combat_rules.json 4c701ffe5141439b8630a1bf9a83216a6de7b00e
Reviewed-Content-Hash: docs/architecture/adr-0003-fight-based-power-ratings.md b30db2db16fddede47802be41831042410b6e707

## Review — 2026-11-14 — Verdict: APPROVED
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 0 | Recommended: 7
Summary: Re-review after the first review's five blockers were resolved. All formula examples and AC numbers check by hand, registry values match, and Combat (rule 17, Formulas K, AC-CB-65) and ADR-0003 (decisions 9-11) carry their amendments. Remaining items are stale tracking notes and small text fixes.
Prior verdict resolved: Yes
Findings:
- [RECOMMENDED] Dependencies: Combat row still said an amendment was owed; combat.md is amended. Fixed.
- [RECOMMENDED] systems-index #44: same stale note. Fixed with the status change to Approved.
- [RECOMMENDED] Formulas D: `n ← n + 1` after each fight was never stated (AC-PR-21 relies on it). Fixed.
- [RECOMMENDED] Formulas F example: E 0.3995 should be 0.4000 (AC-PR-34a already 0.400). Fixed.
- [RECOMMENDED] Registry: K_0, K_min, n_half, prior_games, calibration_fights, match_fights, match_window have no constant entries; add with combat_rankings.json.
- [RECOMMENDED] Open Question 1: Luyện Khí panels saturate; keep AC-PR-54 a hard gate before the flag is switched on.
- [RECOMMENDED] Player Fantasy: no own section (advisory at standard).
Reviewed-Content-Hash: design/gdd/power-rankings.md 08b62ef0aeb43a7decad3c7cbbd1725ed4db587d
Reviewed-Content-Hash: design/registry/entities.yaml 897f3b862f76cabafe28ebe395bd68a938e4c068
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/combat.md 2f65070a8b08768605352ae3a41836cc934b5e5d
Reviewed-Content-Hash: design/gdd/systems-index.md 7c9f758dd4c649fcb721d766697faed2722f7c24
Reviewed-Content-Hash: assets/data/world_generation.json 040a8757ebf71a85c03c9d77378017171d65e7d0
Reviewed-Content-Hash: assets/data/combat_rules.json 4c701ffe5141439b8630a1bf9a83216a6de7b00e
Reviewed-Content-Hash: docs/architecture/adr-0003-fight-based-power-ratings.md 22879fbc9c947417c066118df93304a02d03e02b

## Review — 2026-11-14 — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 1 | Recommended: 8
Summary: Re-review of the same-day ladder revision (measured anchors, ladder panel, coarse panels at load). Every worked example and AC number checks by hand and the budget arithmetic reconciles. The one blocker was that rule 13 and ADR-0003 decision 4 keyed seeds on fighter pairs only, so ladder-panel fights (a rung, not a second fighter) had no defined seed. Fixed in the same session; the GDD changed after this review, so a fresh re-review decides Approved.
Prior verdict resolved: Yes (prior APPROVED covered the pre-ladder text)
Findings:
- [BLOCKING] Core Rules 13 / ADR-0003 decision 4: no seed key for panel fights. Resolved: keyed on game seed, season, fighter id, realm, rung, fight index (season 0 at world generation); AC-PR-23 extended; ADR amended.
- [RECOMMENDED] Tuning Knobs: rung_div and k_max tuned independently; reach could drop to x8. Resolved: k_max / rung_div >= 6, AC-PR-56.
- [RECOMMENDED] Edge Cases, beasts: stale "12 fights". Resolved.
- [RECOMMENDED] Formulas C example: odds 3.420 should be 3.431. Resolved.
- [RECOMMENDED] AC-PR-15: "id band" undefined. Resolved (tenth of the realm in id order).
- [RECOMMENDED] Formulas C compute cost mixed fight.py and Godot figures. Resolved.
- [RECOMMENDED] UI example 819 Trúc Cơ vs 835. Resolved.
- [RECOMMENDED] Registry: K_0, K_min, n_half, prior_games, calibration_fights, match_fights, match_window still have no constant entries; add with combat_rankings.json. Open.
- [RECOMMENDED] AC and Open Question numbering out of sequence (53 before 52, 54/55 among Formulas, OQ 6 after 8). Open, cosmetic.
Reviewed-Content-Hash: design/gdd/power-rankings.md b12793a007ae16a1b78ad9c7f3e62be1dfa8675d
Reviewed-Content-Hash: design/registry/entities.yaml d9a8f57cf6626230081b6c247368dd4942fafd94
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/combat.md 72b483c4ca7795f7be805af929dc2983d454547f
Reviewed-Content-Hash: design/gdd/systems-index.md 5d6c63dc878577f79c1c56ede12af4692e6db9b4
Reviewed-Content-Hash: assets/data/world_generation.json 040a8757ebf71a85c03c9d77378017171d65e7d0
Reviewed-Content-Hash: assets/data/combat_rules.json 4c701ffe5141439b8630a1bf9a83216a6de7b00e
Reviewed-Content-Hash: docs/architecture/adr-0003-fight-based-power-ratings.md 58104e301fe7c3fb2c20d1e8d473e37cfbe913a3

## Review — 2026-11-14 — Verdict: APPROVED
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 0 | Recommended: 6
Summary: Re-review of the ladder revision after the previous entry's one blocker (no seed key for panel fights) was fixed: rule 13, AC-PR-23 and ADR-0003 decision 4 now key panel fights on game seed, season, fighter, realm, rung and fight index. Every worked example and AC number, the search traces (AC-PR-06, AC-PR-29) and the season-budget arithmetic check by hand; all 22 registry constants match, including the ones earlier reviews found missing. Remaining items are a tuning risk and small text fixes.
Prior verdict resolved: Yes
Findings:
- [RECOMMENDED] Formulas A / Season budget: the refinement drain (~80,000 fights against ~1,800-5,000 a season, higher realms first) can leave Luyện Khí on coarse bases (±3 rungs, ~720 Elo, beyond offset_cap) for years; state the expected early ordering accuracy or give Luyện Khí a minimum panel share.
- [RECOMMENDED] Status header and systems-index #44 still said re-review pending. Fixed with this approval.
- [RECOMMENDED] Formulas A: realm_step "about 4,400" vs 4,100 for A_4 - A_3 in the illustrative anchors; say 4,100 to 4,400.
- [RECOMMENDED] Dependencies: bidirectional note cites ADR-0003 decisions 9-11; the ladder revision's decision 12 supersedes parts of them; cite 9-12.
- [RECOMMENDED] Registry: no entries for health_elo or v_c.
- [RECOMMENDED] Tuning Knobs: safe ranges of k_max and rung_div allow a pair (24 / 8) that AC-PR-56 refuses; state the pair constraint there.
Reviewed-Content-Hash: design/gdd/power-rankings.md 18710f326f7d01e740afe52d265389e6222253d5
Reviewed-Content-Hash: design/registry/entities.yaml 4e3aa15522ae3f2341b11d6717256ac3d9f23a0a
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/combat.md 72b483c4ca7795f7be805af929dc2983d454547f
Reviewed-Content-Hash: design/gdd/systems-index.md 06a0048cac063dbaf726c1616bbe42859e83d979
Reviewed-Content-Hash: assets/data/world_generation.json 040a8757ebf71a85c03c9d77378017171d65e7d0
Reviewed-Content-Hash: assets/data/combat_rules.json 4c701ffe5141439b8630a1bf9a83216a6de7b00e
Reviewed-Content-Hash: docs/architecture/adr-0003-fight-based-power-ratings.md 58104e301fe7c3fb2c20d1e8d473e37cfbe913a3

## Review — 2026-12-01 — Verdict: NEEDS REVISION
Review mode: full · Workflow: standard
Scope signal: L
Specialists: systems-designer, gameplay-programmer, performance-analyst, qa-lead, game-designer, creative-director (in-session full-depth; nested subagents prohibited by headless runner)
Blocking items: 4 | Recommended: 5
Summary: Full-depth re-review following the 2026-11-22 one-season-late/ADR-0006 changes, 2026-11-28/30 A4 Option B & rule 16a precompute, and 2026-12-01 ADR-0015 OQ3 Option A fight-budget upgrades. All 6/6 required sections (8/8 total) are present, all 7 Option A knobs (`probe_fights` 8, `coarse_probe_fights` 4, `match_fights` [2,4,4,0,0], `season_fight_budget` 60,000, `worldgen_fight_budget` 60,000, `calibration_fights` 800, `calibration_probe_fights` 80) align exactly across `power-rankings.md`, `entities.yaml`, and `combat_rankings.json`, and all worked examples check out by hand. Four blocking documentation defects require surgical fixes before approval: (1) live shipped calibration figures still cite the superseded 2026-11-30 snapshot (`a66febe64e386d70`, `health_elo` 2,123.349) rather than the shipped 2026-12-01 `combat_rankings.json` (`e7b92e27924224a1`, `health_elo` 2,089.448) and `cast_ratings.json` (`993efc41c256efdd`); (2) Formulas B, Season budget, and Edge Cases carry over `rung_div = 4` probe counts (`3-4` warm / `5-8` cold -> `24-32` / `40-64` fights) that are impossible on the live `rung_div = 32` ladder (`>= 6` warm probes = `48+` fights, `8-10` cold = `64-80` fights) and contradict L480's `~126,000` cast fights; (3) Core Rules rule 14 (L142-143) directly contradicts rule 13's one-season-late batch application (L127-132); and (4) `AC-PR-06` (L671) asserts `rung_div = 4` probe traces against default `combat_rankings.json`, `AC-PR-25` (L690) cites the retired ADR-0006-forbidden `"on-open panel"`, and neither the one-season lag nor multi-season budget split has an AC.
Prior verdict resolved: Yes (prior APPROVED 2026-11-14 covered pre-Option-A / pre-rule-16a / pre-one-season-lag text)
Findings:
- [BLOCKING] Header, Formulas A/B/C/F, Tuning Knobs, Open Questions #10 (L5, L242, L282, L321, L323-341, L422, L599, L755): `[systems-designer]` Labels superseded 2026-11-30 snapshot (`data_version = "a66febe64e386d70"`, `health_elo = 2123.349`, anchors `[1000.0, 21324.495, 43303.673, 65475.097, 87646.024]`, `asset_digest = d342e015864dcedc`) as `"live shipped data"`, contradicting shipped 2026-12-01 `combat_rankings.json` (`e7b92e27924224a1`, `health_elo = 2089.448`, anchors `[1000.0, 21378.797, 43346.86, 65443.402, 87781.361]`, spans `-27,185.2..28,074.9` to `64,055.5..109,683.6`) and `cast_ratings.json` (`asset_digest = 993efc41c256efdd`, `thoi_khinh_hong 108,949.9`, `mac_quy_khu 101,854.5`, `cu_thuy_bach 85,223.5`, plus 3 R2 off-bottom entries at `19,075.8`).
- [BLOCKING] Formulas B, Season budget, Edge Cases (L292-293, L472, L527): `[systems-designer] / [performance-analyst]` Live probe/fight counts (`3-4` warm = `24-32` fights, `5-8` cold = `40-64` fights, steady-state `6,400` panel fights) carry over `rung_div = 4` probe counts; on live `rung_div = 32, warm_step = 16, cold_step = 64, probe_fights = 8`, interior warm searches take `6-8` probes (`48-64` fights, min `48`, max `96`), cold searches take `8-10` probes (`64-80` fights; `cast_ratings.json` measured mean `72.5`, matching L480's `~126,000` and contradicting L293/L472), steady-state panels are `~9,300-12,300` fights, and player sync panel latency is `~14-23 ms` (up to `~28 ms`), not `~10-20 ms` (L502, L624).
- [BLOCKING] Core Rules 13 vs 14 (L127-132 vs L142-143): `[gameplay-programmer]` Direct rule contradiction — rule 13 (2026-11-22) applies season N's batch at the end of season N+1 (before season N+2), while rule 14 L142-143 still states `"A season's batch always completes before the next season begins"`.
- [BLOCKING] Acceptance Criteria (L4, L671, L690): `[qa-lead]` `AC-PR-06` (L671) asserts `rung_div = 4` probe traces (`0, 8, 4, 6, 5` at 4 fights; coarse at 2 fights) without specifying the illustrative test ladder/knobs, failing against default `combat_rankings.json`; `AC-PR-25` (L690) cites `"the player's on-open panel"` directly contradicting Edge Cases (L503-505), `ADR-0006` D1, and `AC-PR-39` (L716); and neither Rule 13's one-season-late batch lag (claimed tested by `AC-PR-25` in L4) nor Rule 14's multi-season budget split has an AC.
- [RECOMMENDED] Formulas A, C, D, E, F, G, Edge Cases (L243, L319, L374, L397, L421, L426-427, L448, L450, L546-547, L556): `[systems-designer]` Update or explicitly label stale illustrative-ladder ranges (`R_a/R_b` `-7,000..26,000` vs live `-27,185..109,684`; `gap` `200-280` vs live `21.3-348.4`; `offset_cap` `"under one rung"` / `4,400` vs live `~1.5-3` rungs / `~22,000`; Formulas F injury at live `health_elo 2,089.448` gives `-831.5` at `v_c = 0.4` and `-629.0` / `E = 0.026` at `v = 0.5`, not `-1,194` / `-903` floor; Formulas G stage 3 live `A_r + 3,108..3,914`; farming cap live `x1.021`).
- [RECOMMENDED] Dependencies, Cross-References, Registry & Upstream Sync (L465-468, L564, L573, L582, L646-656): `[main-review]` Sync stale registry entries (`entities.yaml` `block_unit` `6.883` vs `48.181`, `rating_scale` 2026-11-30, `ladder_calibration` & `npc_rating_backed_world_duel` 2026-11-28), align Season budget weights with `world_generation.json` (`3,936/844/191/27/3`), update Dependencies statuses (`Game UI` built, `Realms` waived) and Cross-References (`ADR-0003`, `ADR-0006`, `ADR-0011`, `ADR-0012`, `ADR-0015`, `npc-builds.md`, `spirit-beasts.md`, `market.md`, `guidance-layer.md`, `design/ux/rankings.md`).
- [RECOMMENDED] Acceptance Criteria (L693, L700, L706, L738): `[qa-lead]` Remove stale `"the flag stays off until this passes"` in `AC-PR-54` (flag enabled since 2026-11-15); state an explicit wall-clock pass/fail ceiling for the 60,000-fight season batch in `AC-PR-51`; name the seed-101 probe script and clarify off-bottom vs off-top clipping in `AC-PR-59`; explicitly state `calibration_fights = 400` in `AC-PR-30`.
- [RECOMMENDED] Core Rules 14/16, Tuning Knobs (L139, L159, L596, L604): `[performance-analyst]` Define a fallback budget cap when `FightBackend` falls back to GDScript (`~42.5 ms/fight`), where `60,000` fights would take `~2,550 CPU-s` (`~6-7 min` on workers, violating `AC-PR-51`'s `120 s` worldgen limit).
- [RECOMMENDED] Header, Season budget, Visual/Audio, Open Questions (L3, L485, L610, L752): `[creative-director] / [game-designer]` Mark OQ 9 resolved by `ADR-0015` (native C++ integer-keyed hot loop), clean up stale 2026-11-14/lean-mode status banner lines (L3, L610), and note in Season budget that `60,000` fights/season now clears the ~3,230 non-cast Provisional tail in ~8 seasons (~2 years) instead of 8-10+ years.
Reviewed-Content-Hash: design/gdd/power-rankings.md 78a11a9ac1e95564bef48a2f7bbfb5a1b0d94a08
Reviewed-Content-Hash: design/registry/entities.yaml 57a34de07e0d4223b974225f4e76388f04e9246b
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md a97e820b576005d9fa1460cc568a4e26dd33da88
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md 4dcc8b81162613c757144532f1b72708ab3ba27f
Reviewed-Content-Hash: design/gdd/game-concept.md d39bc9929ec06ded8d07b85f41d0a1ec35de6c45
Reviewed-Content-Hash: design/gdd/combat.md a389ae6a64c8e59dd7d43e8be003d0eea5216a0e
Reviewed-Content-Hash: design/gdd/systems-index.md c7b9c94ccdca92a58d52803214f54c60fee7c4fd
Reviewed-Content-Hash: assets/data/combat_rankings.json e3c0c8bce2bcfd588d3e0d749c730e4b7267ac06
Reviewed-Content-Hash: assets/data/cast_ratings.json 4746f6ee92984b0f1d539c416d777de9aa6edcaf
Reviewed-Content-Hash: assets/data/world_generation.json 01225dff3071b4fd5fb4f07f55185cf0508b0310
Reviewed-Content-Hash: assets/data/combat_rules.json 18ca2431a1761ed411b0683f4c058c8d2e7e022a
Reviewed-Content-Hash: docs/architecture/adr-0003-fight-based-power-ratings.md 66f580acfe9dcc44b083287e529d1511122319e3
Reviewed-Content-Hash: docs/architecture/adr-0015-native-fight-core.md 199cdac3a0075d84afd79962298cf5efe6e80559

## Review — 2026-12-01 (Round 2) — Verdict: APPROVED
Review mode: full · Workflow: standard
Scope signal: L
Specialists: systems-designer, gameplay-programmer, performance-analyst, qa-lead, game-designer, creative-director (in-session full-depth; nested subagents prohibited by headless runner)
Blocking items: 0 | Recommended: 0 | Minor: 3
Summary: Full-depth Round 2 re-review verifying resolution of all 4 Round 1 blocking findings and all 5 Round 1 recommendations with zero regressions. All 6/6 required sections (8/8 total) are present, all 31 referenced GDD/UX/ADR/tool/evidence paths exist, `registry.sh validate` reports 0 errors across 689 entities, and every calibrated figure, knob, ladder span, cast rating, injury/provisional/budget formula, and acceptance criterion (`AC-PR-01`..`AC-PR-60`) aligns cleanly across `power-rankings.md`, `entities.yaml`, `combat_rankings.json` (`e7b92e27924224a1`), `cast_ratings.json` (`30aafe32abc10e53`), `combat_engine.json`, `combat_reference_fighters.json`, `world_generation.json`, and `combat_rules.json`. Three non-blocking minor notes remain (including downstream `systems-index.md` #44 status-row housekeeping).
Prior verdict resolved: Yes (all 4 Round 1 blockers and all 5 Round 1 recommended items cleanly resolved)
Findings:
- [MINOR] Downstream `design/gdd/systems-index.md` (L98, L309, L494): housekeeping sync owed for `#44` status row (still cites 2026-11-14 approval, pending A4 calibration, and open OQ 9 after this Round 2 approval).
- [MINOR] Tuning Knobs (L607): `rung_div` parenthetical still says `"about 120 Elo a rung at 32, measured"` (2026-11-14 baseline) rather than the 2026-12-01 measured `56.0–149.1` Elo near typical (already accurate in Formulas B/C and `entities.yaml` L6938).
- [MINOR] Formulas B (L299): `"up to 12 probes = 96 fights across the full interior"` holds when starting from rung `0` (or typical interior shifts); a hypothetical extreme boundary-to-boundary warm jump (`−256` to `+255`) can take up to 14 probes (`112` fights).
Reviewed-Content-Hash: design/gdd/power-rankings.md ab4b35c9365977533292380a635304fa41db2d56
Reviewed-Content-Hash: design/registry/entities.yaml 842706a6684cdc58b733465cada730a7d9f53624
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md a97e820b576005d9fa1460cc568a4e26dd33da88
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md 4dcc8b81162613c757144532f1b72708ab3ba27f
Reviewed-Content-Hash: design/gdd/game-concept.md d39bc9929ec06ded8d07b85f41d0a1ec35de6c45
Reviewed-Content-Hash: design/gdd/combat.md a389ae6a64c8e59dd7d43e8be003d0eea5216a0e
Reviewed-Content-Hash: design/gdd/systems-index.md c7b9c94ccdca92a58d52803214f54c60fee7c4fd
Reviewed-Content-Hash: assets/data/combat_rankings.json e3c0c8bce2bcfd588d3e0d749c730e4b7267ac06
Reviewed-Content-Hash: assets/data/cast_ratings.json a3bf9a5cbd3b2565d2fb020ff5dfb0cb9ba5f74e
Reviewed-Content-Hash: assets/data/world_generation.json 01225dff3071b4fd5fb4f07f55185cf0508b0310
Reviewed-Content-Hash: assets/data/combat_rules.json 18ca2431a1761ed411b0683f4c058c8d2e7e022a
Reviewed-Content-Hash: assets/data/combat_engine.json d21d972e9f39066314c0507a2deb0ce8a8fa7158
Reviewed-Content-Hash: assets/data/combat_reference_fighters.json 60cff6a4a3c2e430b35514105fbe9ecda5f9bc8b
Reviewed-Content-Hash: docs/architecture/adr-0003-fight-based-power-ratings.md 66f580acfe9dcc44b083287e529d1511122319e3
Reviewed-Content-Hash: docs/architecture/adr-0015-native-fight-core.md 199cdac3a0075d84afd79962298cf5efe6e80559
