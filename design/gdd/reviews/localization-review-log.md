# Review Log — Localization & Hán-Việt Glossary (`design/gdd/localization.md`)

## Review — 2026-11-29 — Verdict: NEEDS REVISION
Review mode: full · Workflow: standard
Scope signal: XL
Specialists: game-designer, narrative-director, localization-lead, ux-designer, ui-programmer, systems-designer, qa-lead, godot-specialist, creative-director
Blocking items: 11 | Recommended: 6
Summary: Strong 5-tier glossary and Pillar 1–5 alignment, blocked by Literata `1.485x` line-height vs `<= 1.40`, BBCode/tofu-breaking `en_PSEUDO` wrapper, 24 uncovered `src/ui/` symbols, F2 ZH `short_number` `10x`/`100x` math, unreachable F1 `[MISSING:...]` branch, C9 banning valid `'tu vi'`, Rule 13 token parity vs EN `{vocative_lead}`, `PlayerSettings._clamp()` SSOT split, F5 `saves.name_max` 48 vs 64 & `RESERVED` bypass, IME `ime_get_text()`, baseline `83a50f64` drift, and Author Ruling A4.
Prior verdict resolved: First review
Findings:
- [BLOCKING] Typography: Literata `1.485x` line-height exceeds `<= 1.40` gate.
- [BLOCKING] Pseudo-localization: BBCode/tofu-breaking `en_PSEUDO` wrapper.
- [BLOCKING] Coverage (`src/ui/`): 24 uncovered `src/ui/` symbols outside `Loc.t()`/`Loc.tn()`.
- [BLOCKING] Formulas (F2): ZH `short_number` `10x`/`100x` math error.
- [BLOCKING] Formulas (F1): Unreachable `[MISSING:...]` fallback branch.
- [BLOCKING] Glossary / C9 Gate: C9 gate banning valid `'tu vi'`.
- [BLOCKING] Detailed Design (Rule 13): Token parity violation vs EN `{vocative_lead}`.
- [BLOCKING] Config / Settings SSOT: `PlayerSettings._clamp()` SSOT split.
- [BLOCKING] Formulas (F5) / Save Hygiene: `saves.name_max` 48 vs 64 contradiction and `RESERVED` bypass.
- [BLOCKING] Input / Accessibility: IME `ime_get_text()` handling defect.
- [BLOCKING] Baseline Audit & Author Ruling A4: Baseline `83a50f64` drift plus Author Ruling A4 required on `src/ui/` externalization scope & Phase L4 `world_history` `text_en` Tier-2 English realm rewrite.
- [RECOMMENDED] 6 non-blocking recommendations logged for glossary, formatting, and pipeline polish.

## Review — 2026-11-29 — Verdict: APPROVED
Review mode: full · Workflow: standard
Scope signal: XL
Specialists: game-designer, narrative-director, localization-lead, ux-designer, ui-programmer, systems-designer, qa-lead, godot-specialist, creative-director
Blocking items: 0 | Recommended: 3
Summary: All 11 Round 1 blockers and Locked Author Ruling A4 Option A (100% `Loc.t()`/`Loc.tn()` in `src/ui/` & Phase L4 `world_history` `text_en` Tier-2 English realm rewrite) are verified fixed with 0 remaining blockers. Three minor recommended polish notes remain for implementation.
Prior verdict resolved: Yes (11/11 R1 blockers + Locked Author Ruling A4 Option A 100% `Loc.t()`/`Loc.tn()` in `src/ui/` & Phase L4 `world_history` `text_en` Tier-2 English realm rewrite verified fixed; 0 remaining blockers)
Findings:
- [RECOMMENDED] Prose count update (`10 -> 12`).
- [RECOMMENDED] `-0.5` `short_number` guard note.
- [RECOMMENDED] Legacy `variant_idx` compatibility note.
Reviewed-Content-Hash: design/gdd/localization.md 236cd5365bf21a7ef54bbd07833813b9d178a492
Reviewed-Content-Hash: design/registry/entities.yaml 95652070e36af78616b6614d114a9167be4a44ac
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md a97e820b576005d9fa1460cc568a4e26dd33da88
Reviewed-Content-Hash: design/gdd/game-concept.md d39bc9929ec06ded8d07b85f41d0a1ec35de6c45
Reviewed-Content-Hash: design/glossary.md 254c3f0d9661bdb41f09e589733a2a41a561e197
Reviewed-Content-Hash: design/gdd/data-driven-config.md ca9aac92b0ec6606b433dd260015b210388d363b
Reviewed-Content-Hash: design/gdd/deterministic-sim-core.md c80345c96fb136adb3031bcf7d0803c28def0d8f
Reviewed-Content-Hash: design/gdd/world-database.md d8b0e7418c61605883f9f174d1a550ef9672c4f3
Reviewed-Content-Hash: design/gdd/save-load.md 1dc26bea31066439f9253cea00c7c5ddc74159aa
Reviewed-Content-Hash: design/gdd/artifact-refining.md 3f66c5b2e5cb6a1fe1237e062d1c1b55e7ba1bc1
Reviewed-Content-Hash: design/gdd/market.md df1c5ccf3102fbb41285dd258031491d59b75865
Reviewed-Content-Hash: design/gdd/npc-interaction-dialogue.md 6f84c32e5434eb9ad2a54bdea213497eb590c541
Reviewed-Content-Hash: design/gdd/quests.md b529b7dd7679eaf940447d57ec5c1b84365b7d46
Reviewed-Content-Hash: design/gdd/achievements.md f9ea63f568ad6c41bf8fd9bb98baeefe5e3a11e7
Reviewed-Content-Hash: design/gdd/guidance-layer.md aebe8f33c2631bc8cbcd001194b750292f4a1cc9
Reviewed-Content-Hash: design/ux/hud.md a73538c324d1a6b573490e8149984b4d11ff6156
Reviewed-Content-Hash: design/ux/person.md e2b88cae1f20724af8ae77117f02c923af81ce08
Reviewed-Content-Hash: design/ux/game-menu.md f269df497c3057f74953a7cc812b8f15b278544e
