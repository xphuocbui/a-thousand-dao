# Review Log — NPC Build Generation (`design/gdd/npc-builds.md`)

## Review — 2026-11-29 — Verdict: NEEDS REVISION
Review mode: full · Workflow: standard
Scope signal: XL
Specialists: game-designer, systems-designer, qa-lead, economy-designer, godot-specialist, performance-analyst, creative-director
Blocking items: 9 | Recommended: 7
Summary: Strong Pillar 1/3 alignment and accurate Part A audit, blocked by WorldBuilder `good_building` wipe, `c.to_dict()` float `linh_thach` truncation, F5 Natal pause/Cap #3 doubling, 7x Elo range contradiction, live schema/ordering mismatches, unquantified ACs, and underspecified standalone `is_beast` `FighterCompiler` formulas (plus Author Ruling A1 on `is_beast` template & `bound` breakthrough manuals).
Prior verdict resolved: First review
Findings:
- [BLOCKING] `WorldBuilder` `good_building` wipe on NPC build generation.
- [BLOCKING] `c.to_dict()` float `linh_thach` truncation breaking integer spirit-stone conservation.
- [BLOCKING] Formulas F5 Natal pause / Cap #3 doubling defect.
- [BLOCKING] 7x Elo range contradiction against `#44` Power Rankings calibration.
- [BLOCKING] Live schema and step-ordering mismatches between Part A/Part B specs and codebase.
- [BLOCKING] Unquantified Acceptance Criteria lacking deterministic thresholds/tolerances.
- [BLOCKING] Underspecified standalone `is_beast` `FighterCompiler` formulas.
- [BLOCKING] Author Ruling A1 required on standalone `is_beast` template design and `bound` breakthrough manual semantics.
- [BLOCKING] Cross-system alignment and boundary gaps flagged during Round 1 review.
- [RECOMMENDED] 7 non-blocking recommendations logged for Phase B1–B4 hardening and clarity.

## Review — 2026-11-29 — Verdict: APPROVED
Review mode: full · Workflow: standard
Scope signal: XL
Specialists: game-designer, systems-designer, qa-lead, economy-designer, godot-specialist, performance-analyst, creative-director
Blocking items: 0 | Recommended: 3
Summary: All 9 Round 1 blockers — 8 mechanical defects plus Locked Author Ruling A1 Option A (uniform `sqrt(1.1)` `is_beast` template with 2 family strike arts & canonical tags + `bound: true` breakthrough manuals) — are verified fixed with 0 remaining blockers. Three non-blocking Phase B1/B2 implementation notes are retained for downstream build stories.
Prior verdict resolved: Yes (9/9 R1 blockers + Locked Author Ruling A1 Option A uniform `sqrt(1.1)` `is_beast` template with 2 family strike arts & canonical tags + `bound: true` breakthrough manuals verified fixed; 0 remaining blockers)
Findings:
- [RECOMMENDED] Phase B1/B2 note: Turn-0 region population `count_people` split.
- [RECOMMENDED] Phase B1/B2 note: Formulas F8 table `30.8..84.1` parenthetical clarification.
- [RECOMMENDED] Phase B1/B2 note: Legacy `karmic_rules.gd:370` trait reader cleanup.
Reviewed-Content-Hash: design/gdd/npc-builds.md becfdc8ea287834422cca3fccb47dc3a36f4b235
Reviewed-Content-Hash: design/registry/entities.yaml 95652070e36af78616b6614d114a9167be4a44ac
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md a97e820b576005d9fa1460cc568a4e26dd33da88
Reviewed-Content-Hash: design/gdd/game-concept.md d39bc9929ec06ded8d07b85f41d0a1ec35de6c45
Reviewed-Content-Hash: design/gdd/artifact-refining.md 3f66c5b2e5cb6a1fe1237e062d1c1b55e7ba1bc1
Reviewed-Content-Hash: design/gdd/save-load.md 1dc26bea31066439f9253cea00c7c5ddc74159aa
Reviewed-Content-Hash: design/gdd/item-database.md eb466fce62271c80c860e8221c3975d9d04a3c1e
Reviewed-Content-Hash: design/gdd/power-rankings.md 02b1a043717ac229fc9e24989200384724cf29a0
Reviewed-Content-Hash: design/gdd/spirit-beasts.md f44d8185e2091ba00f71ff71bf672b66dd5a5d9c
Reviewed-Content-Hash: design/gdd/formations.md 1f63c113d268aa8453b19ae18522798bade4e80d
Reviewed-Content-Hash: design/gdd/effects.md 26e0c5158879b418c95daf549a4877d87b00d9cd
Reviewed-Content-Hash: design/gdd/travel-map.md 328a77d94738c66c116d858b2244ff19c424b955
