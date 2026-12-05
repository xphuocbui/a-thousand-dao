# Review Log — Combat Defence & Healing (`design/gdd/combat-defence.md`)

## Review — 2026-11-08 — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 2 | Recommended: 9
Summary: First independent review (overnight, autonomous). All 6 required sections are present and every worked example and fixture recomputes: Formulas A–I examples, the 14-ward catalogue's price-check ratios and limits, the block_unit table and all of AC-CD-06 to AC-CD-58. All 23 registry constants owned by this GDD match. Two gaps block: the registry's `defence_shield` output range says 1.0 × health_max, while Formulas B allows 2.0 × (ward plus body), and Formulas C bills drain only for resistance payloads, although rule 8 lets any non-shield ward be drain-paid and Formulas G already assumes a drain-paid block bill.
Prior verdict resolved: First review
Findings:
- [BLOCKING] Formulas B / registry: `defence_shield` output_range "0 to 1.0 x health_max per side" contradicts Formulas B's "at most 2 × health_max" (1 × ward shields, 1 × body shield). Registry needs the fix; the GDD is the newer, consistent source.
- [BLOCKING] Formulas C / rule 8: drain billing is defined only as `prevented_w = D · r_eff · r_w / R_pos` (resistance). No bill is given for a drain-paid block, evade, status or soul payload, yet Formulas G uses `rate_w · B_w / D_ref` for drain-paid block. A programmer must guess.
- [RECOMMENDED] Rule 9 / Edge Cases: `shield_total_cap` clipping is not stated as applying to maximum sizes at compile or to live totals (a cast shield refiring while others are full).
- [RECOMMENDED] Formulas E stall check: the floor-0.25 counterfactual "41 s" recomputes to about 43.8 s in a continuous model (the 0.10 case, 37.6 s, recomputes to about 37.4 s). The conclusion (a stall) holds; confirm the figure with the harness.
- [RECOMMENDED] Dependencies: bidirectional mentions still missing in combat.md (#43 revision), character-stats.md (Parameter keys), thien-kiep.md rule 7 (`no_heal`) and item-database.md (body-gear mapping). All planned.
- [RECOMMENDED] Open Questions 10 and 14: the registry already holds the listed entities (resist_cap … defence_lambda_min, defence_block) and marks body guard and the old ward superseded; close or narrow them.
- [RECOMMENDED] Open Question 1 and Formulas I say "when the Modifier System resumes"; modifiers.md is now designed and its Stat List carries `resist_pen_pct`, `block_rating`, `body_shield_pct`, `bonus_ward_slots`. Narrow OQ 1 to the price check of its existing defence rows.
- [RECOMMENDED] Header status line still says "pending an independent /design-review"; update once revisions land.
- [RECOMMENDED] AC numbering: AC-CD-53 to 58 sit between 46 and 47. Renumbering would break OQ references, so it is left as is.
- [ADVISORY] Player Fantasy section absent (advisory at `standard`).
- [ADVISORY] Tuning Knobs section absent (advisory at `standard`); knobs are spread over the Formulas variable tables with no safe-range column.
Safe fixes applied after this review (overnight pass 1): 14 wording, stale-term and cross-reference fixes; see `overnight-2026-11-08-decisions.md`. The hash below is the content as reviewed, before those fixes, so the next run re-reviews in full.
Reviewed-Content-Hash: design/gdd/combat-defence.md 977bb0e3cfcab21eb81ba1592a9f9c1652b1c2ea
Reviewed-Content-Hash: design/registry/entities.yaml 2a6b2ae68032b4be62cb3dc4bc366bccda6b3530
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/combat.md 1bb3c01f55e9047849d0eb7d565c94695474adba
Reviewed-Content-Hash: design/gdd/combat-damage-types.md 43ca9e14491a915cc99402f4dab0c197c2d0482c
Reviewed-Content-Hash: design/gdd/modifiers.md 06a71d2cd7d4cb3b4f5cd8ddb580ca7e22e92dfd
Reviewed-Content-Hash: design/gdd/effects.md 5c4b4d985ea4cfffaf39c34a862bdc2244dfb066
Reviewed-Content-Hash: design/gdd/thien-kiep.md 48cf4978cc8de61a69ef33edc82e66d0c1b2ee58
Reviewed-Content-Hash: design/gdd/game-concept.md 0430e49dd96dd3f455d70f249ec1f6c7f76823bc

## Review — 2026-11-08 — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 2 | Recommended: 9
Summary: Re-review (overnight pass 2). Since pass 1 the GDD changed only by that pass's 14 safe fixes, so both pass-1 blockers still stand. One new defect joins blocker 2: the drain bill turns negative (a refund) when penetration pushes r_eff below 0, which contradicts Formulas C's output range "every payment ≥ 0". All worked examples, catalogue ratios and AC-CD-01 to 58 were recomputed again. One prose figure was wrong (the fast kit against block builds, ×0.66 should be ×0.57) and was fixed. All six required sections are present, and every dependency GDD file exists.
Prior verdict resolved: No (the pass-1 blockers are not addressed; nothing but safe fixes has been applied)
Findings:
- [BLOCKING] Formulas B / registry: `defence_shield` output_range "0 to 1.0 x health_max per side" contradicts Formulas B's 2 × health_max (separate ward and body caps). Rule 9's wording ("a side's shields together") also read as one cap. That wording was fixed tonight; the registry still needs its fix.
- [BLOCKING] Formulas C / rule 8: drain billing is defined only for resistance payloads (no bill for drain-paid block, evade, status or soul, though Formulas G assumes one for block). `prevented_w = D · r_eff · r_w / R_pos` goes negative when r_eff < 0 and is undefined at R_pos = 0.
- [RECOMMENDED] Rule 9 / Edge Cases: `shield_total_cap` clipping timing (maximum sizes at compile, or live totals) is still unstated.
- [RECOMMENDED] Formulas E stall check: the "41 s" floor-0.25 counterfactual recomputes to about 43.8 s in a continuous model; confirm it with the harness.
- [RECOMMENDED] Dependencies: bidirectional mentions are still missing in combat.md (#43), character-stats.md, thien-kiep.md rule 7, item-database.md, cong-phap.md and dao.md.
- [RECOMMENDED] Open Questions 10 and 14: the registry already holds most of the listed entities; close or narrow them.
- [RECOMMENDED] Open Question 1 / Formulas I: "when the Modifier System resumes" is stale; modifiers.md is designed and carries the keys.
- [RECOMMENDED] AC order: AC-CD-53 to 58 sit between 46 and 47.
- [RECOMMENDED] Thể tu fixture (Formulas G, AC fixtures): R_Physical 0.30, but the listed sources give only 0.20 (Iron Body tier 3). The other 0.10 (presumably an armour affix) is unnamed.
- [RECOMMENDED] Formulas A2 fast-kit table: the thể tu fast hit reads 4.33, and D 24.8 recomputes to 4.35. That is within tolerance, but the table implies D ≈ 24.75; state the exact D.
- [RECOMMENDED] Formulas C: penetration can push r_eff to the floor while a drain ward still "prevents" nothing. Say whether a drain ward bills 0 or stays Up at no cost in that case (covered by blocker 2's fix).
- [ADVISORY] Player Fantasy section absent (advisory at `standard`).
- [ADVISORY] Tuning Knobs section absent (advisory at `standard`).
Safe fixes applied after this review (overnight pass 2): 11; see `overnight-2026-11-08-decisions.md`. The hash below is the content after those fixes.
Reviewed-Content-Hash: design/gdd/combat-defence.md 43bcf8a6b1b100813f43a6ef087c050b738a84c2
Reviewed-Content-Hash: design/registry/entities.yaml 2a6b2ae68032b4be62cb3dc4bc366bccda6b3530
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/combat.md 1bb3c01f55e9047849d0eb7d565c94695474adba
Reviewed-Content-Hash: design/gdd/combat-damage-types.md 2d2064c3bb057e4f76c9c44822fdd443cd510298
Reviewed-Content-Hash: design/gdd/modifiers.md f98f94566e196d300bbdf2d0ab8b5124f5b02a1f
Reviewed-Content-Hash: design/gdd/effects.md 38e5f9d742333c563889f44184c008f8877886ce
Reviewed-Content-Hash: design/gdd/thien-kiep.md 48cf4978cc8de61a69ef33edc82e66d0c1b2ee58
Reviewed-Content-Hash: design/gdd/game-concept.md 0430e49dd96dd3f455d70f249ec1f6c7f76823bc

## Review — 2026-11-08 — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 2 | Recommended: 9
Summary: Re-review (overnight pass 3). The freshness check found this GDD, the registry and the skill byte-identical to pass 2; only combat-damage-types.md, modifiers.md and effects.md had changed. Following the skill, the prior verdict stands except for cross-document facts, which were re-checked against those diffs: status lines, a 15.90→15.91 rounding in AC-DT-19 (not restated here), linh-can rule renumbering (not cited here), the both-saved wording in Effects, and modifiers rule 6 wording. Every rule number this GDD cites in those files (Damage Types rules 2, 4–7, 14; Modifier System rule 13; `bonus_ward_slots`) still matches. No conflict, so both pass-2 blockers and all recommendations carry over unchanged.
Prior verdict resolved: No (the blockers need user decisions; only safe fixes have been applied)
Findings:
- [BLOCKING] Formulas B / registry: `defence_shield` output_range "0 to 1.0 x health_max per side" contradicts Formulas B's 2 × health_max (separate ward and body caps). Carried from passes 1–2.
- [BLOCKING] Formulas C / rule 8: drain billing defined only for resistance payloads; `prevented_w` goes negative when r_eff < 0 and is undefined at R_pos = 0. Carried.
- [RECOMMENDED] Rule 9 / Edge Cases: `shield_total_cap` clipping timing unstated. Carried.
- [RECOMMENDED] Formulas E stall check: "41 s" recomputes to about 43.8 s continuous. Carried.
- [RECOMMENDED] Dependencies: bidirectional mentions missing in combat.md, character-stats.md, thien-kiep.md, item-database.md, cong-phap.md, dao.md. Carried.
- [RECOMMENDED] Open Questions 10 and 14: mostly done in the registry; close or narrow. Carried.
- [RECOMMENDED] Open Question 1: scope should narrow to checking modifiers.md's defence prices (its stale timing wording fixed this pass). Carried in part.
- [RECOMMENDED] AC order: AC-CD-53 to 58 sit between 46 and 47. Carried.
- [RECOMMENDED] Thể tu fixture: R_Physical 0.30 but named sources give 0.20. Carried.
- [RECOMMENDED] Formulas A2 fast kit: state the exact D (24.75 vs 24.8). Carried.
- [RECOMMENDED] Formulas C: drain ward billing when penetration floors r_eff (part of blocker 2's fix). Carried.
- [ADVISORY] Player Fantasy and Tuning Knobs sections absent (advisory at `standard`).
Safe fixes applied after this review (overnight pass 3): 3 (Formulas I "when it resumes" wording, OQ 1 timing cell, header status pass count); see `overnight-2026-11-08-decisions.md`. The hash below is the content after those fixes.
Reviewed-Content-Hash: design/gdd/combat-defence.md c6eed88fdf2385044541ac202edfcbbc620b3905
Reviewed-Content-Hash: design/registry/entities.yaml 2a6b2ae68032b4be62cb3dc4bc366bccda6b3530
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/combat.md 1bb3c01f55e9047849d0eb7d565c94695474adba
Reviewed-Content-Hash: design/gdd/combat-damage-types.md 523651072ba2500c0683fb98a7973567b961c1f8
Reviewed-Content-Hash: design/gdd/modifiers.md e24ada0e3825948d7f0413534d47c90ef78aa462
Reviewed-Content-Hash: design/gdd/effects.md c08c8a88fd73e52dc363b53a2b5264e32a04f351
Reviewed-Content-Hash: design/gdd/thien-kiep.md 48cf4978cc8de61a69ef33edc82e66d0c1b2ee58
Reviewed-Content-Hash: design/gdd/game-concept.md 0430e49dd96dd3f455d70f249ec1f6c7f76823bc

## Review — 2026-11-08 — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 2 | Recommended: 9
Summary: Re-review (overnight pass 4). The freshness check found this GDD, the registry, the skill, combat.md, thien-kiep.md and game-concept.md byte-identical to pass 3. Only combat-damage-types.md, modifiers.md and effects.md had changed, and per the pass-3 decision log each change was its own header status line ("three passes" / "passes 1–3"). No rule, value or rule number this GDD cites moved, so the prior verdict stands and every finding carries over.
Prior verdict resolved: No (the blockers need user decisions; only safe fixes have been applied)
Findings:
- [BLOCKING] Formulas B / registry: `defence_shield` output_range "0 to 1.0 x health_max per side" contradicts Formulas B's 2 × health_max (separate ward and body caps). Carried from passes 1–3.
- [BLOCKING] Formulas C / rule 8: drain billing is defined only for resistance payloads; `prevented_w` goes negative when r_eff < 0 and is undefined at R_pos = 0. Carried.
- [RECOMMENDED] Rule 9 / Edge Cases: `shield_total_cap` clipping timing unstated. Carried.
- [RECOMMENDED] Formulas E stall check: "41 s" recomputes to about 43.8 s continuous. Carried.
- [RECOMMENDED] Dependencies: bidirectional mentions missing in combat.md, character-stats.md, thien-kiep.md, item-database.md, cong-phap.md and dao.md. Carried.
- [RECOMMENDED] Open Questions 10 and 14: mostly done in the registry; close or narrow them. Carried.
- [RECOMMENDED] Open Question 1: narrow it to checking modifiers.md's defence prices. Carried.
- [RECOMMENDED] AC order: AC-CD-53 to 58 sit between 46 and 47. Carried.
- [RECOMMENDED] Thể tu fixture: R_Physical 0.30, but the named sources give 0.20. Carried.
- [RECOMMENDED] Formulas A2 fast kit: state the exact D (24.75 vs 24.8). Carried.
- [RECOMMENDED] Formulas C: drain ward billing when penetration floors r_eff (part of blocker 2's fix). Carried.
- [ADVISORY] Player Fantasy and Tuning Knobs sections absent (advisory at `standard`).
Safe fixes applied after this review (overnight pass 4): 1 (header status "three passes" became "four passes"); see `overnight-2026-11-08-decisions.md`. The hash below is the content after that fix.
Reviewed-Content-Hash: design/gdd/combat-defence.md 5cc84b8b2fdf8472501e12f7a16ed75b66e7848d
Reviewed-Content-Hash: design/registry/entities.yaml 2a6b2ae68032b4be62cb3dc4bc366bccda6b3530
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/combat.md 1bb3c01f55e9047849d0eb7d565c94695474adba
Reviewed-Content-Hash: design/gdd/combat-damage-types.md 19ff78c01791abc93f0b908ca250d0ef59f53c51
Reviewed-Content-Hash: design/gdd/modifiers.md 20ff37b70820cf176aa8afd907f61c1732c33093
Reviewed-Content-Hash: design/gdd/effects.md 380b5401e2e4a4654cd4f2e5629faa4d2d14be85
Reviewed-Content-Hash: design/gdd/thien-kiep.md 48cf4978cc8de61a69ef33edc82e66d0c1b2ee58
Reviewed-Content-Hash: design/gdd/game-concept.md 0430e49dd96dd3f455d70f249ec1f6c7f76823bc

## Review — 2026-11-08 — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 4 | Recommended: 13
Summary: Daytime re-review after the user's answers; a full fresh review, not a carried verdict. Both overnight blockers are resolved: the registry's `defence_shield` now describes uncapped shields, and Formulas C, rule 8, AC-CD-60 and the registry's `ward_payment` agree on drain billing. Four new blockers: the soul shield has no formula (and ward strength can scale it past 100 %), `ws`, `we`, `a_w` and `a_b` lose their definition if Combat Formulas D is deleted as rule 1 says, the new drain billing does not cover shared block or a short pool's order, and AC-CD-59 cannot pass as written because its FX-U attacker is fully blocked by the kit under test. All worked numbers were recomputed by hand (a scratch script could not run unattended, because its permission prompt had no one to answer it); 7 small mismatches were fixed.
Prior verdict resolved: Yes (both prior blockers resolved; the fourth new blocker's kit and the third's billing come from those fixes)
Findings:
- [BLOCKING] Rules 6, 9, 14 / Formulas H: the soul shield has no formula. Rule 9 calls a shield a pool, while rule 6 and Soul-Guarding Lamp give a share; rule 6 scales it by ws, so 50 % reaches 100 % at ws 100 and 250 % at ws 400. Combat rule 24 and E2 also say soul hits ignore every ward.
- [BLOCKING] Rule 1 / Dependencies / OQ 2 / Formulas A, A2, B: rule 1 and Dependencies replace "all of Combat Formulas D", OQ 2 says "the ward half". Formulas A gives ws's source as `defense_pct` only, but ws 30.8 needs D's gear term; `we`, `ward_floor`, `a_w` and `a_b` are defined only in D.
- [BLOCKING] Formulas C / rule 8: `blk_w` has no attribution when block comes from several sources (flesh, gear, wards), and no rule says whether a short pool's leak happens before block and shields or what a short pool does to a drain-paid block. AC-CD-22 and AC-CD-60 test neither.
- [BLOCKING] AC-CD-59: against FX-U the kit cannot fall. FX-U's basic hit is 6.31, and the kit's block is about 4.95 rating-derived points (flesh 4.4 + a_b 2.0 gear 24 + tier 5 50) before Physical resistance, so every hit deals 0. Restoring a cap knob cannot fix this, though the AC names that as the remedy. Slow hitters are also untested: at we 400, Mountain Screen recharges 291 per second after its delay.
- [RECOMMENDED] Rule 8 / States / Edge Cases: the cast row "Its duration lasts, or its shield holds" and the Edge Case "until its duration ends or its shield breaks" conflict with States (non-shield payloads stay up on a broken shield).
- [RECOMMENDED] Rules 7–9: unstated whether a standing shield starts full, and what an unpaid upkeep ward's shield does while Down (keeps its value, soaks, recharges).
- [RECOMMENDED] Formulas G: `x = Q_use / b` divides by 0 for reserved-only sides (b = 0).
- [RECOMMENDED] Rule 11: a status-only or soul-only ward switches off the default ward's 0.30 against every other hit, a likely trap with Clear Heart Ward, Soul-Guarding Lamp and Iron Shirt.
- [RECOMMENDED] Formulas B: a_b's range is "0–1.0 at top end", but Output Range, AC-CD-30 and AC-CD-59 use a_b 2.0.
- [RECOMMENDED] Formulas A2: `a_w` reads "ward-role" defence, while Combat D, Item DB and the 0.85 anchor count all non-body defence (consistency N1).
- [RECOMMENDED] Rules 5, 11: effects.md Open Question 3 and AC-EF-40 wait on two No Ward flags ("cannot slot wards", "no default ward") this GDD does not have.
- [RECOMMENDED] Formulas A, A2, B: modifiers.md Pending rows cite this GDD for typed block, foe-scoped resistance and a body shield I op; no rule here defines them yet.
- [RECOMMENDED] Registry: `defence_ehp` output range ">= H" contradicts the floor (P / 1.5), `default_resist`'s note still says "general resistance", and `dot_pool_cap` is unregistered. Out of scope for this pass.
- [RECOMMENDED] Tuning Knobs: `ward_resist_max`, σ max, `ward_block_max`, `ward_cap`, `hregen_cap`, α_m and `T_ref` are missing.
- [RECOMMENDED] Cross-References: no row for effects.md or Modifier System rule 13, though rules 5, 10 and 16 cite them.
- [RECOMMENDED] Dependencies: back-references are still missing in the planned #43 sweep's GDDs. Carried.
- [RECOMMENDED] Formulas E: the "continuous model" note covers both figures, but 37.6 s recomputes to 37.4 s continuous. Confirm through AC-CD-45.
- [ADVISORY] Player Fantasy section absent (advisory at `standard`; Game Feel covers it).
Safe fixes applied after this review (re-review pass 1): 11; see `rereview-2026-11-08-decisions.md`. The hash below is the content after those fixes.
Reviewed-Content-Hash: design/gdd/combat-defence.md da752666e06252aa2820e7c2eeba06b43f561af3
Reviewed-Content-Hash: design/registry/entities.yaml 8a5e49fd2189be5cd8723a1a3c8808f8f72ce67a
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/combat.md 1bb3c01f55e9047849d0eb7d565c94695474adba
Reviewed-Content-Hash: design/gdd/combat-damage-types.md 4d296d462001e758228e3a892bc6e77188e6c352
Reviewed-Content-Hash: design/gdd/modifiers.md 4e716c015150db487659925dd70c5dfa4f196613
Reviewed-Content-Hash: design/gdd/effects.md 675919fd8277f2b82b09c81014e8ecce480cfbce
Reviewed-Content-Hash: design/gdd/thien-kiep.md 48cf4978cc8de61a69ef33edc82e66d0c1b2ee58
Reviewed-Content-Hash: design/gdd/game-concept.md 0430e49dd96dd3f455d70f249ec1f6c7f76823bc

## Review — 2026-11-08 — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 4 | Recommended: 14
Summary: Daytime re-review, pass 2. The freshness check found this GDD, the registry and the skill unchanged since pass 1; only combat-damage-types.md, modifiers.md and effects.md had changed (their own pass 1 safe fixes). Their diffs moved no value or rule this GDD depends on, so pass 1's verdict stands and its four blockers carry over. The whole GDD was also re-read and its worked numbers recomputed by hand (an inline script again needed a permission prompt no one could answer); that found 7 safe fixes and one new cross-document recommendation. Not recomputed, because they need realm or harness data: AC-CD-46's other-realm mirrors, the "446 against top-end hits" figure, and the other realms' typical-block shares.
Prior verdict resolved: No (the blockers need user decisions; only safe fixes applied)
Findings:
- [BLOCKING] Rules 6, 9, 14 / Formulas H: the soul shield has no formula, and ws can scale its share past 100 %. Carried.
- [BLOCKING] Rule 1 / Dependencies / OQ 2 / Formulas A, A2, B: `ws`, `we`, `a_w` and `a_b` lose their definition if all of Combat Formulas D is removed. Carried.
- [BLOCKING] Formulas C / rule 8: drain billing for shared block and a short pool is undefined. Carried.
- [BLOCKING] AC-CD-59: the kit fully blocks FX-U, so the criterion cannot pass, and a shield cap cannot fix it. Carried.
- [RECOMMENDED] Rule 8 / States / Edge Cases: wording on a cast ward with a broken shield conflicts. States' Up row ("or shield broken") is part of the same conflict. Carried, extended.
- [RECOMMENDED] Rules 7–9: a standing shield's start value and an unpaid ward's shield behaviour are unstated. Carried.
- [RECOMMENDED] Formulas G: `x = Q_use / b` divides by 0 for reserved-only sides. Carried.
- [RECOMMENDED] Rule 11: a status-only or soul-only ward switches off the default ward. Carried.
- [RECOMMENDED] Formulas B: a_b's range against the a_b 2.0 cases. Carried.
- [RECOMMENDED] Formulas A2: `a_w` "ward-role" against all non-body defence. Carried.
- [RECOMMENDED] Rules 5, 11: effects.md OQ 3 and AC-EF-40 wait on two No Ward flags. Carried.
- [RECOMMENDED] Formulas A, A2, B / rule 7: modifiers.md Pending rows cite this GDD for rules it does not define. Carried, extended (modifiers.md OQ 4 also names recharge delay, cast ward duration and the [body_shield] scope, and its row says a cast ward's duration stays below its cooldown, a limit this GDD does not state).
- [RECOMMENDED] Registry: `defence_ehp` range, `default_resist` note, `dot_pool_cap` unregistered. Carried; out of scope for this pass.
- [RECOMMENDED] Tuning Knobs: seven values missing. Carried.
- [RECOMMENDED] Cross-References: no row for effects.md or Modifier System rule 13. Carried.
- [RECOMMENDED] Dependencies: back-references missing in the #43 sweep's GDDs. Carried.
- [RECOMMENDED] Formulas E: the "continuous model" label on 37.6 s. Carried.
- [RECOMMENDED] Formulas B, I / modifiers.md: modifiers.md's artifact defence row says "about 0.35 on body gear", which looks stale against the raised body-gear mapping and the 0.648 parity here (AC-CD-57). New; the owner is modifiers.md.
- [ADVISORY] Player Fantasy section absent (advisory at `standard`; Game Feel covers it).
Safe fixes applied after this review (re-review pass 2): 7; see `rereview-2026-11-08-decisions.md`. The hash below is the content after those fixes.
Reviewed-Content-Hash: design/gdd/combat-defence.md e4325d2daf244efd0e86973067b480177d2c412e
Reviewed-Content-Hash: design/registry/entities.yaml 8a5e49fd2189be5cd8723a1a3c8808f8f72ce67a
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/combat.md 1bb3c01f55e9047849d0eb7d565c94695474adba
Reviewed-Content-Hash: design/gdd/combat-damage-types.md d5a09b75ed4ddb6bd15ccb5988e5a6edcbb9c5af
Reviewed-Content-Hash: design/gdd/modifiers.md 83069a628589d674abcd5fa8162f183cd948b2be
Reviewed-Content-Hash: design/gdd/effects.md d0c1c3d6a61d4dfe7c34dbdbb9b977ae941ebe6d
Reviewed-Content-Hash: design/gdd/thien-kiep.md 48cf4978cc8de61a69ef33edc82e66d0c1b2ee58
Reviewed-Content-Hash: design/gdd/character-stats.md 9a1732061df85886a4bfa92f3119d502fd8c1743
Reviewed-Content-Hash: design/gdd/game-concept.md 0430e49dd96dd3f455d70f249ec1f6c7f76823bc

## Review — 2026-11-08 — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 5 | Recommended: 18
Summary: Daytime re-review, pass 3. The freshness check found this GDD, the registry and the skill unchanged since pass 2; only combat-damage-types.md, modifiers.md and effects.md had changed (their own pass 2 safe fixes), and none moved a value or rule this GDD depends on. The GDD was re-read in full and its numbers recomputed by hand (a scratch script again needed a permission prompt no one could answer). That reading found one new blocker: Formulas F's V for a cast resistance ward uses the whole T, under which Black Tortoise Shell scores 3.72 and fails, while the catalogue's 0.930 uses its 2 s up time, so AC-CD-41 cannot pass as written. It also found 4 new recommendations and 3 safe fixes. Not recomputed, because they need realm or harness data: AC-CD-46's other-realm mirrors, the "446 against top-end hits" figure, and the other realms' typical-block shares. The stall and upkeep timings were not re-derived this pass.
Prior verdict resolved: No (the blockers need user decisions; only safe fixes applied)
Findings:
- [BLOCKING] Rules 6, 9, 14 / Formulas H: the soul shield has no formula, and ws can scale its share past 100 %. Carried.
- [BLOCKING] Rule 1 / Dependencies / OQ 2 / Formulas A, A2, B: `ws`, `we`, `a_w` and `a_b` lose their definition if all of Combat Formulas D is removed. Carried.
- [BLOCKING] Formulas C / rule 8: drain billing for shared block and a short pool is undefined. Carried.
- [BLOCKING] AC-CD-59: the kit fully blocks FX-U, so the criterion cannot pass, and a shield cap cannot fix it. Carried.
- [BLOCKING] Formulas F / H / AC-CD-41: V for cast wards with resistance, block or evade payloads uses the full T, so Black Tortoise Shell computes V 96.4 against C 25.9 (3.72, fail) while the catalogue lists 0.930, which needs r · I · 2 s. New.
- [RECOMMENDED] Rule 8 / States / Edge Cases: wording on a cast ward with a broken shield conflicts. Carried.
- [RECOMMENDED] Rules 7–9: a standing shield's start value and an unpaid ward's shield behaviour are unstated. Carried.
- [RECOMMENDED] Formulas G: `x = Q_use / b` divides by 0 for reserved-only sides. Carried.
- [RECOMMENDED] Rule 11: a status-only or soul-only ward switches off the default ward. Carried.
- [RECOMMENDED] Formulas B: a_b's range against the a_b 2.0 cases. Carried.
- [RECOMMENDED] Formulas A2: `a_w` "ward-role" against all non-body defence. Carried.
- [RECOMMENDED] Rules 5, 11: effects.md OQ 3 and AC-EF-40 wait on two No Ward flags. Carried.
- [RECOMMENDED] Formulas A, A2, B / rule 7: modifiers.md Pending rows cite this GDD for rules it does not define. Carried.
- [RECOMMENDED] Registry: `defence_ehp` range, `default_resist` note, `dot_pool_cap` unregistered. Carried; out of scope for this pass.
- [RECOMMENDED] Tuning Knobs: seven values missing. Carried.
- [RECOMMENDED] Cross-References: no row for effects.md or Modifier System rule 13. Carried.
- [RECOMMENDED] Dependencies: back-references missing in the #43 sweep's GDDs. Carried.
- [RECOMMENDED] Formulas E: the "continuous model" label on 37.6 s. Carried.
- [RECOMMENDED] Formulas B, I / modifiers.md: artifact defence "about 0.35 on body gear" looks stale. Carried; the owner is modifiers.md.
- [RECOMMENDED] Edge Cases (Compile) / rule 3 / Interactions: "every defence sum is compiled once" conflicts with curses that lower resistance mid-fight and effects.md's "raise or lower a ward ... while a condition holds" action. New.
- [RECOMMENDED] Rule 19 / Edge Cases: "the defeat check is final" does not mention Effects' Down step, whose refusal sets health to 1, and nothing says whether a refusal counts as healing under `no_heal` or the heal cap. The registry's `down_step` lists this GDD as a reference, but it never mentions it. New.
- [RECOMMENDED] Rule 7 / States / AC-CD-17 / Formulas F: between firings a cast ward is "down" in rule 7, AC-CD-17 and Formulas F, but "Expired" in States, and States has no state before a cast ward's first firing. New.
- [RECOMMENDED] Formulas I: the `[fire, over_time]` resistance row has no rule behind it; rule 3 and modifiers.md's incoming-hit scope match resistance on the final damage type only. New.
- [ADVISORY] Player Fantasy section absent (advisory at `standard`; Game Feel covers it).
Safe fixes applied after this review (re-review pass 3): 3; see `rereview-2026-11-08-decisions.md`. The hash below is the content after those fixes.
Reviewed-Content-Hash: design/gdd/combat-defence.md df399caecd2077ce49634e2a0660af1b1623b26a
Reviewed-Content-Hash: design/registry/entities.yaml 8a5e49fd2189be5cd8723a1a3c8808f8f72ce67a
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/combat.md 1bb3c01f55e9047849d0eb7d565c94695474adba
Reviewed-Content-Hash: design/gdd/combat-damage-types.md e9ff439387a6274e53c8244d31d9e2164f8209be
Reviewed-Content-Hash: design/gdd/modifiers.md 1c088bc23c1bf8767f0d0309f106d034133b7732
Reviewed-Content-Hash: design/gdd/effects.md 1a4a6f1d16dda2da7b6408f4fad1e8f2e46d8cc3
Reviewed-Content-Hash: design/gdd/thien-kiep.md 48cf4978cc8de61a69ef33edc82e66d0c1b2ee58
Reviewed-Content-Hash: design/gdd/character-stats.md 9a1732061df85886a4bfa92f3119d502fd8c1743
Reviewed-Content-Hash: design/gdd/game-concept.md 0430e49dd96dd3f455d70f249ec1f6c7f76823bc

## Review — 2026-11-08b (second re-review, fresh session) — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard · Reviewed at: commit 9400de1 (no content receipts: the document changed the same day)
Scope signal: L
Specialists: none (lean mode)
Blocking items: 2 | Recommended: 7 | Nits: 7 (15 safe, 1 decision)
Summary: The 23 answers from the first re-review were applied correctly, apart from two slips: Formulas A0 capped `a_w` at 1 for ws and we (Combat Formulas D never did), and the cast cost still counted firings inside the up time `T`. Full report: `rereview-2026-11-08b/combat-defence.md`.
Prior verdict resolved: Yes (the first re-review's 5 blockers are closed)
Findings:
- [BLOCKING] CD-01 Formulas A0: `min(a_w, 1)` on ws and we cuts top-end ward gear from +150 to +30. Fixed: the cap is on gear block only.
- [BLOCKING] CD-02 Formulas F: the cast cost used `T` (up time). Fixed: `T_up` for the payloads, `floor(T_ref / cooldown)` for the cost; AC-CD-69 added.
- [RECOMMENDED] CD-04 (decision) A drain ward makes a linh lực tick cost more (13.0 against 10). User decision 2026-11-08b: keep it and document it as a known weakness; AC-CD-68 added.
- [RECOMMENDED] CD-03, CD-05 to CD-09 and nits CD-10 to CD-16: all applied (the qi-tick path row, drain billed in two steps, AC fixes, AC-CD-66 and AC-CD-67, the Combat #43 list).
Applied: 2026-11-08, all 16 findings. Next: a fresh re-review.

## Applied 2026-11-08 (round 3 fixes)
Source: `rereview-2026-11-08c/` (combat-defence.md, combat-damage-types.md, effects.md). Unattended run; no commit.
Applied to `combat-defence.md`: CD-01 (drain split is one `pay_frac` over the wards billed together; rule 8, Formulas C, AC-CD-22 worked 15 / 20 / 10 = 10 and 5), CD-02 (qi-tick table row indented; same as DT-09), CD-03 (header lines), CD-04 (AC-CD-68 fixture, "bill first, then the tick lands", Edge Cases pointer), CD-05 (cast firing convention in the `V_w` row), DT-02 (rule 9: a tick on linh lực passes every shield).
Applied to `entities.yaml`: CD-06 (`ward_payment`, `ward_price_check`; `revised: 2026-11-08`), DT-11 (`damage_parts` notes).
Skipped, fix lands in a file this run does not own: DT-01 and EF-01 of the Defence report, and the Damage Types and Effects findings (DT-03 to DT-08, DT-10, DT-12, EF-01 to EF-04, EF-06 to EF-09, EF-11, EF-12). DT-09 duplicates CD-02 (applied once).
Skipped, not safe to do blind: EF-10 (new `qi_burn_cap` registry constant; Combat Formulas F owns the number and was not re-checked here).
Not applied, DECISION (open for the user): Damage Types DT-01 (host order), DT-04 (per-part scaling), Effects EF-05 (Chaos conversion stacking).

## Review — 2026-11-08c pass 1 (fresh session) — Verdict: APPROVED
Review mode: lean · Workflow: standard · Reviewed at: working tree after the round-3 fixes (uncommitted)
Scope signal: L
Specialists: none (lean mode)
Blocking items: 0 | Recommended: 0 | Nits: 4 (4 safe, 0 decision)
Summary: Round 3's Defence fixes are all in and correct. All ward ratios, block, shield, payment, healing and ehp figures recompute. Four wording nits were applied. Full report: `rereview-2026-11-08c/pass1-combat-defence.md`.
Prior verdict resolved: Yes (round 3's recommended items are closed)
Findings:
- [NIT] Header: did not record round 3. Applied.
- [NIT] Formulas C: `pay_frac` undefined when the billed sum is 0. Applied (1 when the sum is 0).
- [NIT] AC-CD-04: "resistance 0" tick needs `no_default_ward`. Applied.
- [NIT] AC-CD-43: `regen_cap` named as linh lực regeneration, not `hregen_cap`. Applied.
Reviewed-Content-Hash: design/gdd/combat-defence.md a5c5733f2387ea36e542c95ad24629d72284914c
Reviewed-Content-Hash: design/registry/entities.yaml 48bbe72491b4b946bf142f04a796faa379c15d9c
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/combat.md 1bb3c01f55e9047849d0eb7d565c94695474adba
Reviewed-Content-Hash: design/gdd/combat-damage-types.md d6c9766e39edbe5e55b75fc16409df9e35dc0c87
Reviewed-Content-Hash: design/gdd/modifiers.md e0830493051ab814876c309da6a76af47b1c84c3
Reviewed-Content-Hash: design/gdd/effects.md 8a08cd8e9bd8d26e3a9c9599541a71bfb6a6c801
Reviewed-Content-Hash: design/gdd/thien-kiep.md 48cf4978cc8de61a69ef33edc82e66d0c1b2ee58
Reviewed-Content-Hash: design/gdd/game-concept.md 0430e49dd96dd3f455d70f249ec1f6c7f76823bc
Reviewed-Content-Hash: design/gdd/character-stats.md 27472baa013800bfd1910fdede1a3e253e4d4342

## Review — 2026-12-01 — Verdict: NEEDS REVISION
Review mode: full (single-session headless specialist synthesis) · Workflow: standard
Scope signal: L
Specialists: systems-designer, gameplay-programmer, game-designer, qa-lead, creative-director (direct single-session pass per headless instruction)
Blocking items: 7 | Recommended: 8 | Minor/Advisory: 3
Summary: Full-depth re-review after the 2026-12-01 Option B amendments (and intervening 2026-11-10 to 2026-11-13 revisions). All 6 required sections at `standard` tier are present (Player Fantasy is advisory), all 13 non-† starter wards in Formulas H recompute cleanly against Formulas F, and no stale "when applied" tick wording remains anywhere in the document. However, seven blocking defects must be resolved before re-approval: AC-CD-40 still tests pre-2026-11-13 Golden Bell values and fails against α_m 4.5; Formulas G defines `b` using pre-points `r_w` (off by ×548); Formulas B/C parameter ranges for `ρ`, `φ`, and `κ` reject 5 of the 14 starter wards; AC-CD-74 slots the same ward id twice in violation of AC-CD-27; AC-CD-16 and Formulas A L511 contradict Formulas A0 on `ws` vs `ws_base` floor; the 2026-12-01 header mis-cites rule 6 instead of rule 8 and omits the normative read-at-tick rule from Core Rules (rule 1 / rule 4); and four active formulas in `design/registry/entities.yaml` (`soul_shield`, `ward_payment`, `defence_block`, `ward_slots`) directly contradict the GDD.
Prior verdict resolved: Yes (prior 2026-11-08c pass 1 was APPROVED; new findings stem from post-2026-11-08c revisions and the 2026-12-01 Option B amendment)
Findings:
- [BLOCKING] Acceptance Criteria (AC-CD-40, L1220) [qa-lead/systems-designer]: Still asserts pre-2026-11-13 Golden Bell values (C 272.1, ratio 3.019; φ 0.034 ratio 3.107 fails), contradicting Formulas F (L778, L807) and H (L868) where α_m = 4.5, φ = 0.0078, C = 60.6, ratio = 13.54 / 13.73, and φ = 0.034 passes.
- [BLOCKING] Formulas G (L822) [systems-designer]: `b` writes `Σ drain rate_w · r_w` where `r_w` is resistance points (e.g. 448) instead of `rate_w · max(0, r_all) · r_w / R_pos`, omits `pay_mult` on per-hit `φQ / D_ref`, and leaves drain-block unclamped when `B_hit > D_ref`.
- [BLOCKING] Formulas B & C (L619, L670, L672, L680) [systems-designer/gameplay-programmer]: Stated ward record bounds (`ρ 0.05–0.90`, `φ 0.02–0.20`, `κ 0.04–0.25`) reject 5 starter wards in Formulas H (`Thousand-Layer Cloud` 0.044, `Golden Bell` 0.0078, `Surging Tide` 0.0058, `Golden Light Shield` 0.024, `Black Tortoise Shell` 0.037).
- [BLOCKING] Acceptance Criteria (AC-CD-74, L1267) [qa-lead/gameplay-programmer]: Slots `Black Tortoise Shell` in both an art slot and a ward slot on the same side, directly violating Edge Cases (L938) and AC-CD-27 (L1195) duplicate-ward compile rejection.
- [BLOCKING] Formulas A (L511) & AC-CD-16 (L1181) [systems-designer/qa-lead]: State `ws` has floor −90 (`defense_pct −500` gives `ws = −90` and `1 + ws/100 = 0.10`), contradicting Formulas A0 (L425, L432, L485) where `ws_base` floors at −90 while `ws` falls to −96.1 (`0.039`) without ward layers.
- [BLOCKING] Header (L7) & Core Rules (L64–95, L118–121, L191–192) [gameplay-programmer/qa-lead]: 2026-12-01 Option B header mis-cites `(rule 6)` instead of `(rule 8)` for the merged Burn/Poison per-hit fee, and cites `(rule 1, AC-CD-71)` for tick penetration read-at-tick even though that normative rule appears only in Overview (L33–34) and is absent from Rule 1 and Rule 4.
- [BLOCKING] Registry (`design/registry/entities.yaml`: L1258, L1278, L1347, L1369) [systems-designer]: Four active owned formulas contradict the GDD — `soul_shield` uses `ws` instead of `ws_base` (25.9× error at top-end), `ward_payment` omits `· d_r` (2.74× at DT) and says "Five payment models", `defence_block` omits `· bs_mult` on `a_b`/`b_src` (70× at top-end), and `ward_slots` says `1 to 5 plus bonuses` omitting the 2026-11-10 realm-slot raise and 2026-11-13 armour slots.
- [RECOMMENDED] Acceptance Criteria (AC-CD-21 L1189, AC-CD-71 L1264) [qa-lead]: No AC tests the 2026-12-01 Option B merged Burn/Poison per-hit ward fee (Rule 8 L191–192); AC-CD-71 omits `no_default_ward`, without which default ward `R_all 60` turns `R 10` into `R 70`.
- [RECOMMENDED] Rule 9 (L221–224) & AC-CD-82 (L1279) [gameplay-programmer/qa-lead]: Multi-piece shield rules (`pieces`) leave partial-piece soak/recharge and multi-part hit behaviour ambiguous; AC-CD-82's "three parts of 80" conflicts with "one hit breaks at most one piece" unless specified as three separate hits and clarified on partial pieces.
- [RECOMMENDED] Edge Cases (L967) & Formulas A2 [systems-designer/gameplay-programmer]: Edge Cases L967 unconditionally says "Ticks never meet block", contradicting Rule 1 L71 ("unless an Effect lets a share meet them"), and neither documents Option B ruling #2 that `tick_block` meets each applier's merged Burn/Poison tick once per pulse.
- [RECOMMENDED] Formulas E (L732–743) & Rule 1 (L82–85) [systems-designer]: Missing `max(0, 1 + taken_pct/100)` clamp against negative healing; missing Darkness Shadow Erosion (`effects.md:322,338`) healing dampen and Chaos/Soul damage taken; `health_regen_inc_pct`, `bs_mult`, and `D_stag` used on L732 are missing from the Formulas E variable table.
- [RECOMMENDED] Formulas A2 (L546), C (L662), G (L848) & Edge Cases (L974–978) [systems-designer/gameplay-programmer]: Missing zero-denominator guards (`Σ a_i = 0`, `B_hit = 0`, `t_w` denominator ≤ 0); unstated stacking (additive vs multiplicative) and tick scope for `ward_bill_pct` / `Leaking Ward` / `Absolute Zero`; unstated whether per-hit and cast ward payments read start or live `qi_max` under Water stacks.
- [RECOMMENDED] Formulas B (L617), I (L908), Tuning Knobs (L1113), OQ 16 (L1305) [systems-designer]: Still claim `0.648 W/pt` body-gear parity with ward gear, contradicting Formulas H (L885) and AC-CD-57 (L1249) (~35 W / ~0.35 W/pt, parity dropped 2026-11-10 per re-review Q8).
- [RECOMMENDED] Acceptance Criteria (AC-CD-45 L1228, AC-CD-51 L1240, AC-CD-57 L1249, AC-CD-59 L1252, AC-CD-78 L1272) [qa-lead]: Tighten loose wording ("about 66 s", "about 35 W") to explicit tolerances, separate tuning notes ("Record the value chosen") from pass/fail assertions, and add realm soul-defence table (OQ 12) for AC-CD-51.
- [RECOMMENDED] Registry & Housekeeping (L1005, L1012, L1291; `entities.yaml`) [systems-designer]: Register 14 missing active Tuning Knobs in `entities.yaml` and sync `combat_healing` regen term; update stale "Not yet" back-links in Dependencies (`character-stats.md`, `cong-phap.md`, `dao.md`) and close past-tense OQ 2 (Combat #43 done).
- [ADVISORY] Completeness (`Player Fantasy` section absent; advisory at `standard` tier — `Game Feel` covers experiential intent).
- [MINOR] Header `Last Updated` (L5) still reads `2026-11-13` despite 2026-12-01 amendment; stale Lean-mode banners at L60, L912, L1025; minor notation nits at L172 (`ws` vs `ws_base`), L399 (`0.30 / 2.0`), L621 (omits `β`), L773 (`r` vs `s`), L774 (`cooldown > T_ref` guard).
Reviewed-Content-Hash: design/gdd/combat-defence.md 4a9d82e4fa5d5297a791adc7b0cc7ee6db70e06
Reviewed-Content-Hash: design/registry/entities.yaml b82f5a9134f681f5e491e91ef8e23ab7c2391afe
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md a97e820b576005d9fa1460cc568a4e26dd33da88
Reviewed-Content-Hash: design/gdd/combat.md 2e4abd6815f7a561582fb5510fa279b278b697f4
Reviewed-Content-Hash: design/gdd/combat-damage-types.md 3ffa7155480537a532063a7fa86bdfdf0b841587
Reviewed-Content-Hash: design/gdd/modifiers.md e536c5b1d11937a5679539d3e6a6a709e37b1f5b
Reviewed-Content-Hash: design/gdd/effects.md efdac0a7ea002c3f9a5a26665592b41fce2ed803
Reviewed-Content-Hash: design/gdd/thien-kiep.md f9a27ed1377f8af418f166fa2e95a60ce283d1c0
Reviewed-Content-Hash: design/gdd/game-concept.md d39bc9929ec06ded8d07b85f41d0a1ec35de6c45
Reviewed-Content-Hash: design/gdd/character-stats.md 5f203605a70adb47435f4c066d3f5107b128271a
Reviewed-Content-Hash: design/gdd/cong-phap.md 09613cb4a7a51fb6f2200a0aaceef88cc35f2c65
Reviewed-Content-Hash: design/gdd/dao.md b3e1b6d30f9d47b298289e20d405cbc434dc5418
Reviewed-Content-Hash: design/gdd/item-database.md 553f1e9901d47a561582fb5510fa279b278b697f4

## Review — 2026-12-01 (Round 2) — Verdict: APPROVED
Review mode: full · Workflow: standard
Scope signal: L
Specialists: systems-designer, gameplay-programmer, game-designer, qa-lead, creative-director (direct full-depth multi-perspective review; nested subagents disallowed by headless task)
Blocking items: 0 | Recommended: 5 | Minor/Advisory: 4
Summary: Full-depth Round 2 re-review confirms all 7 Round 1 blocking findings and all 8 Round 1 recommended findings are cleanly resolved with zero regressions across `combat-defence.md`, `design/registry/entities.yaml`, `combat.md`, and `effects.md`. Completeness passes 6/6 required sections at `standard` (Tuning Knobs also present; Player Fantasy absent, advisory), 18/18 named dependency GDD files exist on disk (Game UI #37 correctly marked Not started), all 50 owned and 61 referenced registry entries cross-check with 0 conflicts (`registry.sh validate`: 688 entries, 0 errors), all 14 starter wards satisfy stated record bounds and all 13 non-† wards recompute within ±0.005 against Formulas F, all FX-T/FX-U/Thể tu formulas and boundary guards verify, and all 86 ACs (`AC-CD-01`–`85` incl. `14b`, 0 duplicates) are clear and testable. Five non-blocking recommendations (including live R4 `BLOCK_UNIT[4]` note and two minor live-code parity notes) and four minor/advisory polish items remain for future housekeeping.
Prior verdict resolved: Yes (all 7 Round 1 blocking findings resolved cleanly: AC-CD-40 Golden Bell α_m 4.5, Formulas G `b` formula/guards, Formulas B/C `ρ`/`φ`/`κ` bounds, AC-CD-74 two-side split, Formulas A/AC-CD-16 `ws` vs `ws_base` floor, Header/Rules 1/4/8 Option B citations & normative read-at-tick rule, and `entities.yaml` `soul_shield`/`ward_payment`/`defence_block`/`ward_slots`/`combat_healing` + 14 Tuning Knobs)
Findings:
- [RECOMMENDED] Formulas A2 (`L558`), Tuning Knobs (`L1124`), AC-CD-54 (`L1259`) `[systems-designer/qa-lead]`: Document the 2026-11-30 Locked Ruling A4 Option B dual-table note for Hóa Thần (`block_unit[4]` baseline `6.883` vs. live `combat_engine.json` `×7.0 = 48.181`), mirroring `combat.md:664–670` and `AC-CB-08` so tests against live `combat_engine.json` do not misread R4.
- [RECOMMENDED] Rule 9 (`L228–229`) vs. Formulas B (`L616`) & live `fight.gd:732` `[gameplay-programmer]`: Rule 9 `pieces` recharge writes `shield_recharge · S_w` per pulse, omitting Formulas B / AC-CD-28's `· (1 + we/100)` factor; align Rule 9 wording with Formulas B and track live `fight.gd:732` (which currently omits `we`) as a code-parity item.
- [RECOMMENDED] Formulas E (`L739`, `L747`), AC-CD-37 (`L1227`) vs. live `fight.gd:1103` `[gameplay-programmer]`: GDD Formulas E, Edge Cases (`L1003`), and AC-CD-37 consistently allow non-curse `taken_pct = −100` to reach 0 heal (`max(0, 1 + taken_pct/100)`), whereas live `fight.gd:1103` floors `heal_taken` at `1.0 - curse_heal_taken_max` (`0.5`); track as a code-parity ticket (no GDD defect).
- [RECOMMENDED] Acceptance Criteria (`AC-CD-85` `L1295`, `AC-CD-51` `L1253` / OQ 12 `L1315`) `[qa-lead]`: Add a dedicated AC clause for Option B ruling #2 (`tick_block` meeting each applier's merged Burn/Poison tick once per pulse, Edge Cases `L976–978`, Formulas A2 `L569–571`); carried OQ 12 realm soul-defence table for `AC-CD-51` remains tracked in Remaining Gaps (`L1298`).
- [RECOMMENDED] Formulas E (`L739`, `L750`) `[systems-designer]`: Add explicit `max(0, 1 + health_regen_inc_pct/100)` floor to the inline formula on `L739` so it matches the variable table's `(or any; multiplier floored at 0)` note on `L750`.
- [ADVISORY] Completeness `[game-designer]`: `Player Fantasy` section is absent (advisory at `standard` tier; `Overview` and `Game Feel` cover experiential intent).
- [MINOR] Header (`L3`, `L6`, `L7`) `[creative-director]`: `Status` (`L3`) and `Last Verified` (`L6`) still cite `2026-11-10` and `L7` still says `Needs a /design-review re-review`; refresh during continuity sync upon approval.
- [MINOR] Dependencies (`L1028–1029`) & Visual/Audio (`L1038`) `[gameplay-programmer]`: Dependencies still list `Spirit Beasts (#19)` and `NPC Builds (#24)` as `Designed` (both are now Approved), and Visual/Audio (`L1038`) retains a legacy `Lean mode` note.
- [MINOR] Formulas A (`L407`) `[systems-designer]`: Historical 2026-11-07 consultation note still mentions pre-#44 `health 109.9` without an inline `(pre-#44)` tag (superseded explicitly at `L422`).
Reviewed-Content-Hash: design/gdd/combat-defence.md 8fb09b31467c79b7162ac5806514d7cd89590f35
Reviewed-Content-Hash: design/registry/entities.yaml d5a164177408eb6a239f121067b6ec6e3fa6e5de
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md a97e820b576005d9fa1460cc568a4e26dd33da88
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md 4dcc8b81162613c757144532f1b72708ab3ba27f
Reviewed-Content-Hash: design/gdd/combat.md a389ae6a64c8e59dd7d43e8be003d0eea5216a0e
Reviewed-Content-Hash: design/gdd/combat-damage-types.md 3ffa7155480537a532063a7fa86bdfdf0b841587
Reviewed-Content-Hash: design/gdd/modifiers.md e536c5b1d11937a5679539d3e6a6a709e37b1f5b
Reviewed-Content-Hash: design/gdd/effects.md 348e62674e30c98de76f88cbf4a53325a7b21229
Reviewed-Content-Hash: design/gdd/thien-kiep.md f9a27ed1377f8af418f166fa2e95a60ce283d1c0
Reviewed-Content-Hash: design/gdd/game-concept.md d39bc9929ec06ded8d07b85f41d0a1ec35de6c45
Reviewed-Content-Hash: design/gdd/character-stats.md 5f203605a70adb47435f4c066d3f5107b128271a
Reviewed-Content-Hash: design/gdd/cong-phap.md 09613cb4a7a51fb6f2200a0aaceef88cc35f2c65
Reviewed-Content-Hash: design/gdd/dao.md b3e1b6d30f9d47b298289e20d405cbc434dc5418
Reviewed-Content-Hash: design/gdd/item-database.md 553f1e9901d414cf3d5b4a05d173562d7c2c2f0a
