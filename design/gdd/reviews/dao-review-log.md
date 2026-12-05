# Review Log: The Way (Đạo) — design/gdd/dao.md

## Review — 2026-11-06 — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 3 | Recommended: 7
Summary: The design was coherent at the reviewed text (D1 arithmetic, D2 shuffle and D3 formula re-derived and held at defaults). Blockers were a data-lint invariant that broke at the stated knob ranges, an NPC multiplier range sentence citing a total (164) that is not in the Meridian Map ladder, and missing reverse dependencies. The reviewed text was the 2026-11-05 version; D1 (flat 3-point nodes, 20 nodes, dao_premium 2) and D3 (premium in power_mult) were rewritten on 2026-11-06 while the review ran, so the D1/D3 findings and the trap-choice recommendation were not checked against the new text.
Prior verdict resolved: First review
Findings:
- [BLOCKING] Formulas D2 / Tuning Knobs: dao_open_min ≥ offer size + 3 holds only at defaults; ranges for glimpses per realm (1–2) and offer size (2–4) break it. Fixed: invariant dao_open_min ≥ dao_offer_size + 4·dao_glimpses_per_realm − 1, linted in AC-DAO-01, ranges narrowed.
- [BLOCKING] Formulas D3: "164 points" is not a Meridian Map total, and level 54 (179 points) falls outside the stated plateau. Level 87 = 304 was verified (278 + 6 + 20). Fixed in the Output Range text.
- [BLOCKING] Dependencies: cong-phap.md and canh-gioi.md did not list the Way. Fixed: rows added to both.
- [RECOMMENDED] Rule 10: a Dao priced to the map mean loses to best-first map play (trap choice). Likely answered by the 2026-11-06 premium; re-check.
- [RECOMMENDED] D3: the linear-power assumption (points_total ÷ map_points) likely over-compensates; the premium makes this larger. Bot run needed (Open Question 5).
- [RECOMMENDED] Rule 11: an NPC Dao is only a multiplier, with no world presence (Pillar 5).
- [RECOMMENDED] Edge Cases: a glimpsed Dao deleted from the catalogue, or its requirement changed.
- [RECOMMENDED] Acceptance Criteria: split AC-DAO-01, give AC-DAO-15 measurable fields, fix numbering order.
- [RECOMMENDED] Registry: add w_target (2.07); align W_n with W(n); check the entries for the new dao_node_cost, dao_premium and dao_node_count.
- [RECOMMENDED] Player Fantasy section absent (advisory at standard).
Receipt: none stamped. The document changed during the review, so a hash would falsely mark the new D1/D3 as reviewed. Re-review from scratch.

## Review — 2026-11-06 (second pass) — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 2 | Recommended: 9
Summary: A full read of the current text (flat 3-point nodes, dao_premium 2, premium in D3) found the D1, D2 and D3 arithmetic correct and the registry values consistent. The two blockers were specification gaps: the cap a Dao's breakthrough chance falls under, and a value lint that only held the whole-tree mean. All blockers and 8 of 9 recommendations were fixed in the same session; the revised text has not been re-reviewed.
Prior verdict resolved: Yes (the three blockers of the first pass held; the prior recommendations on the premium and trap choice, reverse dependencies and the registry were closed or re-raised below)
Findings:
- [BLOCKING] Rule 4 / AC-DAO-18: the Dao's breakthrough chance was tested against "the tree's 8 pp cap", which belongs to the Meridian Map tree. Fixed: counts under the 10 pp q-extras ceiling only; Realms lists the Way as a q-extras source (user decision).
- [BLOCKING] Formulas D1: the lint held only the whole-tree mean, so one branch or the keystone route could be a trap or a jackpot. Fixed: per-branch ±20 % (dao_branch_tol) and keystone route ≥ 0.9 x V̄ (dao_route_floor), in AC-DAO-01 and the example.
- [RECOMMENDED] D1 Output Range: "+40 %" was the Deity Transformation figure; restated per realm (+37 % one Dao at Core Formation entry, +56 % two at its end, +40 % four at the top). Fixed.
- [RECOMMENDED] Rule 1 vs the N lint: branches of 6 or 7 give 19-22 nodes, not 18-22. Fixed: 19-22, C_dao 57-66.
- [RECOMMENDED] Registry: w_target not registered, C_dao named differently from dao_full_points. Fixed; dao_branch_tol and dao_route_floor added.
- [RECOMMENDED] Edge Cases: nodes added to a Mastered Dao, a deleted glimpsed Dao, a changed requirement. Fixed (AC-DAO-24).
- [RECOMMENDED] Glimpse timing: the player cannot know a glimpse is coming. Fixed: Advisor heads-up (user decision), UI Requirements and AC-DAO-15.
- [RECOMMENDED] Pillar 5: an NPC's Dao had no world presence. Fixed: stored on the record and written to the World Database (AC-DAO-25).
- [RECOMMENDED] Acceptance Criteria: AC-DAO-01 split (01, 21, 22, 23), AC-DAO-10 fixtures named, AC-DAO-20 threshold, AC-DAO-15 reordered. Fixed.
- [RECOMMENDED] Tuning Knobs: glimpses 2 with offer 4 needs dao_open_min 11, above the range. Fixed in the knob note.
- [RECOMMENDED] Pillar 3: with arts on hold and half the nodes stat lines, "a specialisation, not a bonus" is weak. Open (creative call; Open Question 8). Player Fantasy section still absent (advisory at standard).
Files changed in this session: design/gdd/dao.md, design/gdd/canh-gioi.md (q-extras list), design/registry/entities.yaml.
Receipt: none stamped. The revised text has not been reviewed, so a hash would falsely mark it as reviewed. Re-review from scratch.

## Review — 2026-11-06 (third pass) — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 1 | Recommended: 7
Summary: A full read found the D1, D2 and D3 arithmetic and the registry values correct, and the reverse dependencies in place. The one blocker was that the node-value lint priced stat lines unclamped, so craft Daos (alchemy_success capped at 3 pp, herb_growth_pct at 10) could be built from dead nodes, and cultivation_speed_pct (no ceiling) could reach about +125 % in one tree. The blocker and three recommendations were fixed in the same session; the revised text has not been re-reviewed.
Prior verdict resolved: Yes (both second-pass blockers held)
Findings:
- [BLOCKING] Formulas D1 / rules 4, 10, 12: no key-headroom lint. Fixed: part 4 of the lint (ceiling x F1 weight per key; cultivation speed capped by new knob dao_rate_cap_pct 10 %, user decision), AC-DAO-26, AC-DAO-10 fixtures exempted, registry entry added.
- [RECOMMENDED] Formulas / AC-DAO-01 / Tuning Knobs: bands and ranges only valid at cost 3, premium 2. Fixed: marked "at defaults", credits rescale with the premium.
- [RECOMMENDED] D2 and registry: hard-coded min(3, |E|). Fixed: dao_offer_size.
- [RECOMMENDED] Edge Cases / States: "Keystoned or Glimpsed" after nodes are added. Fixed: Keystoned.
- [RECOMMENDED] Dependencies: Progression Edges "#21" collided with Combat. Fixed: system 11, design order #10.
- [RECOMMENDED] AC-DAO-10: [Bot] tag not in the evidence table. Fixed: [Integration, Bot].
- [RECOMMENDED] Player Fantasy section absent (advisory at standard); Open Question 8 (specialisation vs bonus with arts on hold) still open.
- [RECOMMENDED] Open Questions 4 and 5: premium uplift and linear-power assumption await a bot run.
Files changed in this session: design/gdd/dao.md, design/registry/entities.yaml, design/gdd/systems-index.md.
Receipt: none stamped. The revised text has not been reviewed, so a hash would falsely mark it as reviewed. Re-review from scratch.

## Review — 2026-11-06 (fourth pass) — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 1 | Recommended: 7
Summary: A full read found the D1, D2 and D3 arithmetic, the registry values and the reverse dependencies correct. The one blocker was a knob range that broke the lint: V̄ moves with cost and premium, but the ability credits rescaled with premium only, so `dao_node_cost` 5 could not meet the bands. The blocker and four recommendations were fixed in the same session; the revised text has not been re-reviewed.
Prior verdict resolved: Yes (the third-pass blocker held)
Findings:
- [BLOCKING] Formulas D1 / Tuning Knobs: ability credits did not scale with `dao_node_cost` (range 3–5). Fixed: the lint uses credit(T) × premium × cost ÷ 6, and a passive's parameters are retuned with it; knob rows and AC-DAO-01 updated.
- [RECOMMENDED] Rule 6 / UI Requirements / Edge Cases: "three" hard-coded against the `dao_offer_size` knob. Fixed.
- [RECOMMENDED] AC-DAO-11: no boundary fixtures for the D3 plateau and cap. Fixed: 216, 240 and 566 points.
- [RECOMMENDED] Edge Cases, NPCs: an NPC that qualifies for no Dao was unstated. Fixed: the roll counts as failed (AC-DAO-12).
- [RECOMMENDED] AC-DAO-20: a human judgement tagged as Config/Data alone. Fixed: human sign-off.
- [RECOMMENDED] Open Questions 4 and 5: settle the player and NPC uplift in one bot run against the difficulty targets. Open.
- [RECOMMENDED] Pillar 3: stat-line share with arts on hold; record the call under Open Question 8. Open.
- [RECOMMENDED] Player Fantasy section absent (advisory at standard). Open.
Files changed in this session: design/gdd/dao.md, design/gdd/systems-index.md.
Receipt: none stamped. The revised text has not been reviewed, so a hash would falsely mark it as reviewed. Re-review from scratch.

## Review — 2026-11-06 (fifth pass) — Verdict: APPROVED
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 0 | Recommended: 7
Summary: A full read found no blocker. D1, D2 and D3 arithmetic was re-derived and held (V̄ 12.42, the 236 W example, credit rescaling at premium 3 and cost 5, power_mult at 161/179/216/240/304/566 points). Registry values and the cross-document numbers (2.07 W per point, 566 points, 10.6 %, 8 pp and 10 pp caps, F1 weights, ceilings) are consistent, and all five related GDDs list the Way. Lean mode: no specialist or creative-director sign-off.
Prior verdict resolved: Yes (the fourth-pass credit-scaling blocker held)
Findings:
- [RECOMMENDED] Formulas D1 part 4: `lifespan_years` headroom is "likewise"; it derives to 45 W (15 % x L_r x 300 / L_r), and the shared pill-years term is unstated.
- [RECOMMENDED] Registry: `q_extras_ceiling_pp` note omits the Way's node breakthrough chance, which canh-gioi.md counts there.
- [RECOMMENDED] Overview vs rule 10: "a specialisation, not a bonus" against "extra power by design"; reword or record under Open Question 8.
- [RECOMMENDED] Tuning Knobs: at `dao_node_cost` 5 or `dao_premium` 3 the key-headroom limits do not scale, so a craft Dao may be unreachable.
- [RECOMMENDED] Open Questions 4 and 5: one bot run for the premium uplift and the linear-power assumption.
- [RECOMMENDED] Rule 9: "four Daos" restates the realm count; derive it.
- [RECOMMENDED] Player Fantasy section absent (advisory at standard).
Gate to build: Open Question 1 (`dao_glimpse` contract with the implemented Event Engine) before any Dao is playable.
Files changed in this session: design/gdd/systems-index.md (row 39 status), this log.
Post-review edits, not re-reviewed: dao.md status line, the Overview wording and rule 9 (recommendations 3 and 6), and the q_extras_ceiling_pp registry note (recommendation 2). The hashes below are the reviewed content, so a later check reads these two files as changed.
Reviewed-Content-Hash: design/gdd/dao.md 1fa01ca75ee6ee76a85021cb5de12c16b5ca5b0c
Reviewed-Content-Hash: design/registry/entities.yaml e3c9846191bfa5abd35ed2ea21d3cc999bea9bd5
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/kinh-mach-do.md 83b03b9cc2641b59073b2163fa10f007a3278a57
Reviewed-Content-Hash: design/gdd/linh-can.md ecd0d4f0318e99185b0048dfad44e0f48ca56987
Reviewed-Content-Hash: design/gdd/cong-phap.md 3208073198959665fb0efc24c66532fb4fedb15e
Reviewed-Content-Hash: design/gdd/canh-gioi.md 794d7b9a67b2a8fe8c18feb0848b55d25e07904c
Reviewed-Content-Hash: design/gdd/character-stats.md 8215f27f8abd2f984675f96d69ddceb554dc8464
Reviewed-Content-Hash: design/gdd/game-concept.md 101b72ed58c6e165c881f3027e65e0cc8ed8f043

## Review — 2026-11-10 (sixth pass, graph-Ways rewrite) — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 1 | Recommended: 12
Summary: A full read of the 2026-11-10 rewrite found the D1-D3 arithmetic, the registry values and the Sword pilot data consistent. The one blocker is that the key-headroom lint still models Character Stats ceilings that rule 14 replaced with curves on the same day. Recommended items cover the NPC premium against the pilot's measured value, Catalogue facets that need allies and troops Combat lacks, Effect uniqueness at scale, breakthrough-touching Effects, and the D3 point totals. Full report: design/gdd/reviews/dao-review-2026-11-10.md (report-only; no GDD edited).
Prior verdict resolved: First review of the rewritten design (the 2026-11-06 fifth-pass approval predates it)
Findings:
- [BLOCKING] Formulas D1 part 5 / rules 4, 10, 12 / AC-DAO-09, AC-DAO-26: headroom lint and clamp tests built on removed ceilings (D-01)
- [RECOMMENDED] D1/D3: NPC premium 2.0x vs pilot stat value 1.63x (D-02)
- [RECOMMENDED] Catalogue: facets need allies, mounts, troops, disciples (D-03)
- [RECOMMENDED] Rule 12: Effect uniqueness vs about 1,900 Effects and consumed starters (D-04)
- [RECOMMENDED] Rule 4 / AC-DAO-10, 22: breakthrough and heart-demon Effects uncovered (D-05)
- [RECOMMENDED] D3 / AC-DAO-11: totals 179, 240, 304 not on the Meridian Map table (D-06)
- [RECOMMENDED] Catalogue: Stars seed mapping vs Tinh Đạo (D-07)
- [RECOMMENDED] Dependencies: Thiên Kiếp, Quests, Item Database missing (D-08)
- [RECOMMENDED] Rule 3 / AC-DAO-28: enabler and cross-Dao rivalry (D-09)
- [RECOMMENDED] Player Fantasy absent (D-10)
- [RECOMMENDED] Rule 4: cultivation speed cap per Dao only (D-11)
- [RECOMMENDED] Rule 5: no purity threshold (D-12)
- [RECOMMENDED] AC-DAO-10: procedure cannot run as written (D-13)
- [MINOR] 4 judgement items and 10 mechanical fixes (D-14 to D-27)
Files changed in this session: design/gdd/reviews/dao-review-2026-11-10.md and this log only.
Reviewed-Content-Hash: design/gdd/dao.md c2951336024a0cd8817dd5cdcd695522c93ac57e
Reviewed-Content-Hash: design/registry/entities.yaml f2ad99700589a66dd1722e04802f3b3e58f1dd66
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/kinh-mach-do.md b92f9946089a4d7e2d58062b33d1a328f2cda751
Reviewed-Content-Hash: design/gdd/linh-can.md bc26ba79399663c249c2488bf79f97487b1598c3
Reviewed-Content-Hash: design/gdd/cong-phap.md 747c3aa1bab3b24cbb70f4803581b3622a42c44d
Reviewed-Content-Hash: design/gdd/canh-gioi.md e905183a564a46d236b23cfb5758ef5cac358ff8
Reviewed-Content-Hash: design/gdd/character-stats.md a909d5d7a93bb21705a6c1cebcbc71db34062651
Reviewed-Content-Hash: design/gdd/effects.md fd3ef44e00d66b19d2e9d5824835f9a8e848861f
Reviewed-Content-Hash: design/gdd/modifiers.md 3f29eaaa9182b127e2f067e4921d84de403a4c3b
Reviewed-Content-Hash: design/gdd/combat.md b09a57de902251f6dc1c9b07f4f3767c1a211414
Reviewed-Content-Hash: design/gdd/systems-index.md 0c622ddc1431192f45cc3ed7a9842b795bbbd013

## Review — 2026-11-10 (confirming re-review) — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard
Scope signal: L
Specialists: none (lean)
Blocking items: 1 | Recommended: 3
Summary: All seven user answers and the applied fixes are present and the numbers re-derive. The D-05 fix left rule 4, line 214 and AC-DAO-22 contradicting AC-DAO-29. The shared-minor pool is unspecified for duplicate buys and has no cap. Full report: dao-rereview-2026-11-10.md.
Prior verdict resolved: Yes (the earlier blocker D-01); one new blocker
Findings:
- [BLOCKING] Rule 4 / AC-DAO-22: "no ceiling raise" for every node contradicts Effects beyond the ceiling (AC-DAO-29)
- [RECOMMENDED] Dependencies: Quests, Heavenly Tribulation and Item Database GDDs do not list the Way
- [RECOMMENDED] Rules 3/12, Edge Cases: the same shared minor bought through two Daos is unspecified
- [RECOMMENDED] Rules 3/12, D1 part 4: no cap on shared minors per Dao
Reviewed-Content-Hash: design/gdd/dao.md 43e23bfbdc06222d4b7dba2fe9d281f714d04304
Reviewed-Content-Hash: design/registry/entities.yaml e39b9de2e2ec2a87abf7165ff67417d06385d5bc
Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43
Reviewed-Content-Hash: design/gdd/kinh-mach-do.md d229603fe4fae7df7ceae1dac3c5b98a67f156b2
Reviewed-Content-Hash: design/gdd/linh-can.md 1de5075a08701c52dc4ec238fdcd106c8de56e57
Reviewed-Content-Hash: design/gdd/cong-phap.md eebee87a8b02af50a2a516427e20594814e983bc
Reviewed-Content-Hash: design/gdd/canh-gioi.md 4d3a98fb4eb2f588d26095ed91c8e6e2457b20e8
Reviewed-Content-Hash: design/gdd/character-stats.md 5e365f68fb3fbe54cf8eb0935fb9a6be461055e0
Reviewed-Content-Hash: design/gdd/game-concept.md 88eba239210164e778fac6959cb6ee24da039f6d
Reviewed-Content-Hash: design/gdd/effects.md cea9de5c3da6afad036851ee9a9e6e6da2624e1f
Reviewed-Content-Hash: design/gdd/modifiers.md af999b8be75e7b06c29806ee2f57cfca85d3cf9a
Reviewed-Content-Hash: design/gdd/combat.md 82808aa10ffa17d0e7d2c4d4939c1899c509aa28
Reviewed-Content-Hash: design/gdd/systems-index.md 4c0969df2f860ee954d2a0bfb86b6fc53ee965e9
Reviewed-Content-Hash: design/gdd/quests.md df3978acd491043ff60eaf54122c419b7076bf19
Reviewed-Content-Hash: design/gdd/thien-kiep.md 9658b64a90c33ca9bc5a7c73c0fa4025fdb44f3f
Reviewed-Content-Hash: design/gdd/item-database.md e2cbf6a1a3c0b0fb03f8ccc91c72a5dd1ce2ad58


## Review — 2026-12-03 (eighth pass, independent full review of shipped 93-Way + Track B/C + World Content sync) — Verdict: NEEDS REVISION
Review mode: full (independent single-session multi-domain pass; no child subagents spawned) · Workflow: standard (all 8 full-tier sections verified)
Scope signal: XL (93 Ways, 13,817 nodes, 1,722 unique Effects, Track B/C FightCore hooks, 10 lineage stories, 93 trials, 69 cast awakenings, Dao Slips, R15b 5th Dao, DaoDoScreen Tab 3; governed by ADR-0016)
Specialists: game-designer, systems-designer, economy-designer, qa-lead, godot-specialist, narrative-director, ux-designer, creative-director (synthesized directly in single independent review session)
Completeness: 8/8 sections present (Overview, Player Fantasy, Detailed Design [satisfies Detailed Rules], Formulas, Edge Cases, Dependencies, Tuning Knobs, Acceptance Criteria — 0 missing, 0 placeholders)
Blocking items: 3 | Recommended: 7 | Nice-to-Have: 3
Summary: Comprehensive sync of design/gdd/dao.md against the shipped 93-Way catalogue (assets/data/dao.json passes lint_dao.py --check with 0 errors: 93 Ways, 78 open, 13,817 nodes, 16,935 edges, 330 capstones, 1,722 unique Effects across 1,724 Effect/capstone nodes, 1 rare Way Art, priced mean 1.9465–1.9975 W/pt, max cultivation_speed_pct 7.20%, capstone depths 11–14), Track B/C ops, 202 Year-0 cast elders (133 Held + 69 Scripted), and all 36 matched design/registry/entities.yaml values (0 numeric registry conflicts). Formulas D1–D3 arithmetic re-derived cleanly (including kiem 158 nodes / 314 pts / 529.46 W / 1.9465 W/pt and D3 stage totals 161/216/278/458/566 -> 1.331/1.333/1.330/1.331/1.332). Three blocking spec-vs-data/code contradictions prevent APPROVED: (1) Rule 3 L48 vs AC-DAO-28 L637 vs assets/data/combat_effects.json (1,714 Dao-hosted vs 1,722 unique Effect names; 9 Wave-1 Effects lack hosts/host_dao in combat_effects.json), (2) Interactions L194 falsely claiming RatingService.build_sig(p) fingerprints avatar_way_id and NPC Way multiplier when rating_service.gd:261-278 fingerprints only ways_unlocked and way_nodes_open, and (3) World Content L150 & Dao Slips L158-162 / AC-DAO-33 L733 misstating Lineage Story slip checks as ngo_tinh-only (5/10 use than_hon, dao_tam, or can_cot) and omitting the shipped unattuned dao_slip path granted by all 10 Lineage Heritage Stories (TreasureEffects._use_dao_slip L137-144).
Prior verdict resolved: Yes (the 2026-11-10 seventh-pass blocker on Rule 4 / AC-DAO-22 vs AC-DAO-29 and all three recommendations on shared-minor deduplication, dao_shared_minor_max = 4, and Quests/Thiên Kiếp/Item DB back-links are resolved); three new blockers surfaced from the 2026-12-03 sync against live data/code.
Dependency Graph:
- Exists (all 26 referenced GDD/UX/ADR files present on disk): data-driven-config.md, deterministic-sim-core.md, linh-can.md, character-stats.md, modifiers.md, effects.md, dao-do.md, event-engine.md, cong-phap.md, canh-gioi.md, combat.md, combat-damage-types.md, combat-defence.md, item-database.md, thien-kiep.md, quests.md, npc-builds.md, living-world-tick.md, progression-edges.md, localization.md, guidance-layer.md, debug-terminal.md, save-load.md, world-database.md, power-rankings.md, design/ux/dao-do-view.md, docs/architecture/adr-0016-the-way-94-way-graph-loader.md.
- Missing test path cited in AC header (L620): tests/unit/ui/ui_the_way_test.gd NOT FOUND (actual path: tests/integration/ui/ui_the_way_test.gd).
Registry Values:
- Searched all 703 entries in design/registry/entities.yaml against design/gdd/dao.md; 36 active entries matched across 140+ lines (dao_node_cost=2, dao_premium=1.0, dao_node_count=150, dao_full_points=298, dao_node_tol=0.2, dao_capstone_depth=10, dao_keystone_count=5, dao_art_share_max=0.2, dao_two_art_max=2, dao_shared_minor_max=4, dao_req_purity_min=30, dao_rate_cap_pct=10, dao_glimpses_per_realm=1, dao_glimpse_realm_min=1, dao_offer_size=3, dao_open_min=6, npc_dao_chance=0.5, npc_dao_share=0.25, w_target=2.58, grade_small=1.2, grade_notable=8, q_extras_ceiling_pp=10, tree_breakthrough_k=8, SAVE_VERSION=3, cultivation_speed_pct weight=2.2, etc.). Conflicts: 0.
Findings:
- [BLOCKING] [systems-designer / qa-lead] Rule 3 (L48) & AC-DAO-28 (L637): L48 states combat_effects.json has 1,714 Dao-hosted entries beside 1,722 unique Way Effect names in dao.json, while AC-DAO-28 (L637) asserts "Every Effect a Dao holds lists 'dao' in hosts and its hosting Way(s) in host_dao." Live assets/data/combat_effects.json omits hosts and host_dao on 9 Wave-1 Effects placed in dao.json (Blood Drinker, Called Blow, Echo, Flowing Water, Heaven's Verdict, Nirvana, Opening Cut, Steady Breath, Wildfire), while Way Art Song of Heaven's Pipes carries them (1,722 - 9 + 1 = 1,714); lint_dao.py and DaoWay.validate_catalog() only validate synthesized hosts/host_dao on unpacked dao.json nodes. Fix: either backfill hosts/host_dao on those 9 combat_effects.json entries and update L48, or explicitly scope L48 and AC-DAO-28 L637 to unpacked dao.json node records and document the 9 legacy combat_effects.json records.
- [BLOCKING] [godot-specialist / systems-designer] Interactions with Other Systems (L194): Power Ratings row claims "RatingService.build_sig(p) fingerprints ways_unlocked, way_nodes_open, avatar_way_id, and NPC Way multiplier". Live src/gameplay/combat/ranking/rating_service.gd:261-278 fingerprints only ways_unlocked and way_nodes_open (omitting avatar_way_id and any explicit NPC Way multiplier). Fix: either add avatar_way_id to RatingService.build_sig(p) and clarify NPC Way scaling is captured indirectly via ways_unlocked + level, or correct L194 to match live code and track the avatar_way_id cache-key gap explicitly.
- [BLOCKING] [game-designer / qa-lead] Player-Facing Dao World Content (L150), Dao Slips (L158-162) & AC-DAO-33 (L733): L150 claims all 10 Lineage Heritage Stories transcribe a dao_slip via an ngo_tinh check, and L158-162 / AC-DAO-33 specify only Way-attuned (way_id-bearing) slips. Live assets/data/events_stories.json checks category-matched stats across the 10 stories (ngo_tinh x5, than_hon x2, dao_tam x2, can_cot x1) and grants unattuned dao_slip items (way_id == ""), which execute an undocumented generic-glimpse branch in TreasureEffects._use_dao_slip() (src/gameplay/items/treasure_effects.gd:137-144). Fix: update L150 to name the 4 category-matched stat checks and unattuned slip reward, document unattuned dao_slip behavior in L158-162, and add unattuned slip coverage to AC-DAO-33 (L733).
- [RECOMMENDED] [qa-lead] Acceptance Criteria Evidence header (L620): cites non-existent tests/unit/ui/ui_the_way_test.gd; correct to tests/integration/ui/ui_the_way_test.gd.
- [RECOMMENDED] [systems-designer] Formulas D2 / Tuning Knobs / AC-DAO-21 (L425, L574, L642): invariant dao_open_min >= dao_offer_size + 4*dao_glimpses_per_realm - 1 (= 6) covers 4 base realms at 3 cards, whereas R15b 5th Dao (4 Ways held) + Lineage offer_bonus (+1) requires >= 8 open Ways for a full 4-card offer (78 live open Ways satisfy both; note the R15b/offer_bonus boundary explicitly).
- [RECOMMENDED] [qa-lead] AC-DAO-10 (L678) & AC-DAO-32 (L732): tools/balance/autoplay.gd does not yet implement --dao <id> (note as Phase D balance-harness prerequisite linked to OQ 4), and tighten AC-DAO-32's "evaluate accurately" to explicit true/false condition matrix assertions (way_id, category, min_count, state, value: false).
- [RECOMMENDED] [godot-specialist] ADR-0016 alignment: docs/architecture/adr-0016-the-way-94-way-graph-loader.md (2026-12-02) still documents pre-Wave-3 12-Way Alpha scope (unpacked nodes/edges, 4-Way cap without avatar_way_id, generic glimpse only); refresh ADR-0016 in a follow-up amendment to match shipped packed format, R15b, themed glimpses, and dao_slip.
- [RECOMMENDED] [systems-designer] Registry sync follow-up: design/registry/entities.yaml dao_offer (L366) still predates themed pinning/offer_bonus (output_range [1, 3]), and AVATAR_MAX_WAYS (5), AVATAR_STAT_SCALE (0.5), dao_slip resonance constants, and dao_keystone_min/max are not yet registered.
- [RECOMMENDED] [game-designer] Bidirectional cross-GDD back-links: seven referenced sibling GDDs (event-engine.md, npc-builds.md, living-world-tick.md, save-load.md, world-database.md, power-rankings.md, progression-edges.md) lack reverse documentation of #39 hooks (dao_glimpse, npc_dao_awaken, SAVE_VERSION = 3 Way fields, WorldDB event types, build_sig, NPC/cast Way rules).
- [RECOMMENDED] [game-designer] Organic Glimpse Pulses (L145): assets/data/events_cultivation.json ev_dao_glimpse_insight gates only on realm_min: 1 rather than player_can_glimpse_way (unlike ev_dao_glimpse_natural_pulse); EventValidator drops its dao_glimpse effect once the realm's allowance is spent, so adding player_can_glimpse_way would avoid dead seclusion pulse draws.
- [NICE-TO-HAVE] [godot-specialist] States & Interactions (L178, L197): name exact WorldDB capstone event type "dao_capstone" (dao_way.gd:1820) alongside "dao_glimpse", "dao_glimpse_slip", "dao_slip_resonance", and "npc_dao_way".
- [NICE-TO-HAVE] [godot-specialist] Code hygiene (dao_way.gd:59-69, lint_dao.py:43-51): status_stack_cap appears in both _RARE_STATS and _FORBIDDEN_EXACT (harmless because _FORBIDDEN_EXACT takes precedence, but redundant).
- [NICE-TO-HAVE] [qa-lead] Acceptance Criteria (L624-735): all 35 ACs (AC-DAO-01..35) are present with 0 gaps/duplicates, grouped topically rather than sequentially; consider an index or sequential numbering pass.
Senior Verdict [creative-director]: The synced 93-Way GDD is remarkably solid in core design, player fantasy, numerical integrity, and shipped data coverage (all 8 sections complete, 0 registry value conflicts, all D1-D3 formulas and 93-Way dao.json metrics verified to the digit). However, three factual/contract contradictions between dao.md and live data/code (1,714 vs 1,722 combat_effects.json hosts/host_dao against AC-DAO-28; RatingService.build_sig avatar_way_id/NPC multiplier claim; and Lineage Story stat checks + undocumented unattuned dao_slip path) require a focused targeted revision before sign-off. Verdict: NEEDS REVISION.
Files changed in this session: design/gdd/reviews/dao-review-log.md only (independent read-only audit of dao.md, ADR-0016, entities.yaml, data, and code).
Reviewed-SHA256: design/gdd/dao.md 18563795d213dbf39c66bfca139017e323a47aa409d3e866d24b31c08583a9c9
Reviewed-SHA256: design/registry/entities.yaml 5fcf4a7420b1a27f1da06958f6704c1b0db9bca08af8125d1f9d82af7fa55f33
Reviewed-SHA256: docs/architecture/adr-0016-the-way-94-way-graph-loader.md 7b26bc65f2234ff94dc11c8d1d84a7128e4abe2a73f6b5cbc48f9ae40b177356
Reviewed-Content-Hash: design/gdd/dao.md 430e091871f9e022849b52ec9c1ee6d5ce960511
Reviewed-Content-Hash: design/registry/entities.yaml 29495412b9b69273ea24133d887707258c9a3963
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: docs/architecture/adr-0016-the-way-94-way-graph-loader.md 75fdc18f4684bc19663e1b0430a9b87b2ffe7801
Reviewed-Content-Hash: design/gdd/dao-do.md 53825073ebc4ec0eece6b3cb8b83ec89795c8a99
Reviewed-Content-Hash: design/gdd/linh-can.md 03bd58f201c147f074e03580fa02e040470aeddc
Reviewed-Content-Hash: design/gdd/cong-phap.md a78f48f778f01daec1ea347279423c5c2d83ae5d
Reviewed-Content-Hash: design/gdd/canh-gioi.md 6e215001c313faf90df4dba920e0ad3c780d5e99
Reviewed-Content-Hash: design/gdd/character-stats.md 5f203605a70adb47435f4c066d3f5107b128271a
Reviewed-Content-Hash: design/gdd/effects.md 9e3410c754e20df648360d8e7f2e61c1b9cb2e7e
Reviewed-Content-Hash: design/gdd/modifiers.md e536c5b1d11937a5679539d3e6a6a709e37b1f5b
Reviewed-Content-Hash: design/gdd/combat.md bba26462685bc698ff23b3732e897faa3522b80f
Reviewed-Content-Hash: design/gdd/event-engine.md 24a4ccb9f89257798d34595c929dad3fe47c48fe
Reviewed-Content-Hash: design/gdd/item-database.md 553f1e9901d414cf3d5b4a05d173562d7c2c2f0a
Reviewed-Content-Hash: design/gdd/thien-kiep.md e2d5dee5a8410c833bb69e3a65431d1810e03e8e
Reviewed-Content-Hash: design/gdd/quests.md c97f105e9e9949a3f800ab6df128d8e4cfcf1884
Reviewed-Content-Hash: design/gdd/guidance-layer.md 16021cd1eb8c8bf75b32c2a9db6d7def2222af7e
Reviewed-Content-Hash: design/gdd/systems-index.md 41c0bc683f2f3990e89848a0a86447fefc74807f
Reviewed-Content-Hash: design/gdd/game-concept.md d39bc9929ec06ded8d07b85f41d0a1ec35de6c45
Reviewed-Content-Hash: design/ux/dao-do-view.md 8a3fe5fb570e6c6f3610b950995951f5258ea4f5

## Review — 2026-12-03 (ninth pass, confirming R2 independent full review) — Verdict: APPROVED
Review mode: full (independent single-session multi-domain confirming pass; no child subagents spawned) · Workflow: standard (all 8 full-tier sections verified)
Scope signal: XL (93 Ways, 13,817 nodes, 16,935 edges, 330 capstones, 1,722 unique Effects, Track B/C FightCore hooks, 10 lineage stories, 93 trials, 69 cast awakenings, Way-attuned & unattuned Dao Slips, R15b 5th Dao, DaoDoScreen Tab 3; governed by ADR-0016)
Specialists: game-designer, systems-designer, economy-designer, qa-lead, godot-specialist, narrative-director, ux-designer, creative-director (synthesized directly in independent R2 confirming session)
Completeness: 8/8 sections present (Overview, Player Fantasy, Detailed Design [satisfies Detailed Rules], Formulas, Edge Cases, Dependencies, Tuning Knobs, Acceptance Criteria — 0 missing, 0 placeholders)
Blocking items: 0 | Recommended: 5 | Nice-to-Have: 3
Summary: Independent full confirming R2 read of design/gdd/dao.md verified all three R1 blocking fixes (B1: Rule 3 L48 & AC-DAO-28 L638 reconciled against assets/data/combat_effects.json 1,714 = 1,722 - 9 legacy Wave-1 entries + 1 Way Art rider and scoped to unpacked dao.json node records synthesized in DaoWay._decode_packed_way(); B2: Interactions L195 corrected to match RatingService.build_sig(p) at rating_service.gd:261-278 with avatar_way_id tracked as a cache-key follow-up; B3: L150, L158-163, Edge Cases L468, and AC-DAO-33 L734 corrected for the 4 category-matched Lineage Story stat checks [ngo_tinh x5, than_hon x2, dao_tam x2, can_cot x1] and the unattuned dao_slip path in TreasureEffects._use_dao_slip() and GameSession._use_dao_glimpse_slip()) plus all applied R1 recommendations and N1 (R1: tests/integration/ui/ui_the_way_test.gd path at L621; R2: R15b + Lineage offer_bonus >= 8 open-Way boundary at L426, L575, L643; R3: autoplay.gd --dao prerequisite note at AC-DAO-10 L679 and explicit true/false condition matrix in AC-DAO-32 L733; N1: exact "dao_capstone" WorldDB event type at L179, L198, L699-700). Re-ran live validators (lint_dao.py --check --selftest PASS: 93 Ways, 78 open, 13,817 nodes, 330 capstones, 0 errors, 29/29 selftest fixtures; sync_cast_dao.py --check OK: 202/202 canonical, 133 held + 69 scripted, 0 fallbacks), re-derived Formulas D1-D3, and cross-checked all 703 design/registry/entities.yaml entries (36 matched, 0 conflicts). Zero blocking items or blocking edit ripples remain.
Prior verdict resolved: Yes (R1 2026-12-03 blockers B1, B2, B3 and applied items R1, R2, R3, N1 all verified resolved against live data and code)
Dependency Graph:
- Exists (all 27 referenced GDD/UX/ADR files present on disk): data-driven-config.md, deterministic-sim-core.md, linh-can.md, character-stats.md, modifiers.md, effects.md, dao-do.md, event-engine.md, cong-phap.md, canh-gioi.md, combat.md, combat-damage-types.md, combat-defence.md, item-database.md, thien-kiep.md, quests.md, npc-builds.md, living-world-tick.md, progression-edges.md, localization.md, guidance-layer.md, debug-terminal.md, save-load.md, world-database.md, power-rankings.md, design/ux/dao-do-view.md, docs/architecture/adr-0016-the-way-94-way-graph-loader.md.
- Cited UI test file verified on disk: tests/integration/ui/ui_the_way_test.gd (R1 resolved).
Registry Values:
- Searched all 703 entries in design/registry/entities.yaml against design/gdd/dao.md (25 owned + 16 cross-referenced/matched); 0 numeric or rule conflicts.
R1 Blocker & Applied-Item Disposition:
- B1 (Rule 3 L48 & AC-DAO-28 L638 vs combat_effects.json 1,714 vs 1,722): RESOLVED — exact 9 legacy Wave-1 names, Song of Heaven's Pipes rider, and DaoWay._decode_packed_way() unpacked-node validation scope verified against assets/data/combat_effects.json and src/gameplay/dao/dao_way.gd:3092-3095.
- B2 (Interactions L195 RatingService.build_sig): RESOLVED — verified exact match with src/gameplay/combat/ranking/rating_service.gd:261-278 (`["ways", norm_ways_u, norm_way_nodes]`), indirect NPC Way invalidation, and tracked avatar_way_id cache-key follow-up.
- B3 (L150, L158-163, L468, AC-DAO-33 L734 Lineage checks & unattuned dao_slip): RESOLVED — verified exact 10-story stat check counts (`ngo_tinh` x5, `than_hon` x2, `dao_tam` x2, `can_cot` x1) and unattuned `dao_slip` reward in assets/data/events_stories.json, plus all 4 slip paths, `source_event` strings, WorldDB event types, and 5 refusal reasons against src/gameplay/items/treasure_effects.gd:59-156 and src/gameplay/session/game_session.gd:6814-6860.
- R1 (L621 UI test path): RESOLVED — corrected to tests/integration/ui/ui_the_way_test.gd (exists on disk).
- R2 (L426, L575, L643 R15b + Lineage offer_bonus boundary): RESOLVED — explicit >= 8 open-Way boundary documented alongside base 4-realm invariant (>= 6), both satisfied by 78 live open Ways.
- R3 (L679 AC-DAO-10 & L733 AC-DAO-32): RESOLVED — autoplay.gd --dao prerequisite note added (linked to OQ 4), and AC-DAO-32 tightened to explicit true/false condition matrix matching src/gameplay/events/event_conditions.gd:394-444.
- N1 (L179, L198, L699-700 "dao_capstone" event type): RESOLVED — verified exact match with src/gameplay/dao/dao_way.gd:1820.
Findings:
- [RECOMMENDED] [godot-specialist] ADR-0016 follow-up (carried from R1): docs/architecture/adr-0016-the-way-94-way-graph-loader.md still reflects pre-Wave-3 12-Way Alpha scope; amend in a follow-up to match shipped packed 93-Way format, R15b, themed glimpses, and Way-attuned/unattuned dao_slip.
- [RECOMMENDED] [systems-designer] Registry sync follow-up (carried from R1): design/registry/entities.yaml dao_offer predates themed pinning/offer_bonus, and AVATAR_MAX_WAYS (5), AVATAR_STAT_SCALE (0.5), dao_slip resonance constants, and dao_keystone_min/max are not yet registered.
- [RECOMMENDED] [game-designer] Cross-GDD back-links (carried from R1): seven referenced sibling GDDs (event-engine.md, npc-builds.md, living-world-tick.md, save-load.md, world-database.md, power-rankings.md, progression-edges.md) still lack reverse documentation of #39 hooks.
- [RECOMMENDED] [game-designer] Organic cultivation glimpse gate (carried from R1): assets/data/events_cultivation.json ev_dao_glimpse_insight gates only on realm_min: 1 rather than player_can_glimpse_way.
- [RECOMMENDED] [godot-specialist] RatingService cache-key follow-up (tracked in L195): add avatar_way_id to RatingService.build_sig(p) (rating_service.gd:261-278) so R15b 5th-Way stat scaling invalidates cached ratings directly.
- [NICE-TO-HAVE] [game-designer] Editorial dao_slip wording ripple (new R2 observation): Summary L11, Overview L17, Player Fantasy L25, Rule 6 L65, Interactions L193, Dependencies L527, and Game Feel L588 still refer casually to "Way-attuned dao_slip" (or Card #1 pinning); optionally broaden to "Way-attuned or unattuned dao_slip" for full prose alignment with L150, L158-163, L468, and AC-DAO-33 L734.
- [NICE-TO-HAVE] [godot-specialist] Code hygiene (carried from R1): status_stack_cap appears in both _RARE_STATS and _FORBIDDEN_EXACT in dao_way.gd:59-69 and lint_dao.py:43-51 (harmless, redundant).
- [NICE-TO-HAVE] [qa-lead] Acceptance Criteria ordering (carried from R1): all 35 ACs (AC-DAO-01..35) are present with 0 gaps/duplicates, grouped topically rather than sequentially.
Senior Verdict [creative-director]: All three R1 spec-vs-data/code blockers (B1-B3) and all applied recommendations (R1-R3, N1) have been cleanly resolved and independently verified against live data, linters, and GDScript implementations with zero blocking regressions. The 5 remaining recommended items are external follow-ups (ADR-0016 amendment, registry additions, sibling GDD back-links, events_cultivation.json condition tightening, and RatingService avatar_way_id cache key) that do not block GDD approval. Verdict: APPROVED.
Files changed in this session: design/gdd/reviews/dao-review-log.md only (independent read-only confirming R2 audit).
Reviewed-SHA256: design/gdd/dao.md 853c7baf1ec692e964599aa3b60f8627a81dde42f6c1586cfec50dce94799673
Reviewed-SHA256: design/registry/entities.yaml 5fcf4a7420b1a27f1da06958f6704c1b0db9bca08af8125d1f9d82af7fa55f33
Reviewed-SHA256: docs/architecture/adr-0016-the-way-94-way-graph-loader.md 7b26bc65f2234ff94dc11c8d1d84a7128e4abe2a73f6b5cbc48f9ae40b177356
Reviewed-Content-Hash: design/gdd/dao.md 79add0deb876a9fced8a84af3bef929df5645d8d
Reviewed-Content-Hash: design/registry/entities.yaml 29495412b9b69273ea24133d887707258c9a3963
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c
Reviewed-Content-Hash: docs/architecture/adr-0016-the-way-94-way-graph-loader.md 75fdc18f4684bc19663e1b0430a9b87b2ffe7801
Reviewed-Content-Hash: design/gdd/dao-do.md 53825073ebc4ec0eece6b3cb8b83ec89795c8a99
Reviewed-Content-Hash: design/gdd/linh-can.md 03bd58f201c147f074e03580fa02e040470aeddc
Reviewed-Content-Hash: design/gdd/cong-phap.md a78f48f778f01daec1ea347279423c5c2d83ae5d
Reviewed-Content-Hash: design/gdd/canh-gioi.md 6e215001c313faf90df4dba920e0ad3c780d5e99
Reviewed-Content-Hash: design/gdd/character-stats.md 5f203605a70adb47435f4c066d3f5107b128271a
Reviewed-Content-Hash: design/gdd/effects.md 9e3410c754e20df648360d8e7f2e61c1b9cb2e7e
Reviewed-Content-Hash: design/gdd/modifiers.md e536c5b1d11937a5679539d3e6a6a709e37b1f5b
Reviewed-Content-Hash: design/gdd/combat.md bba26462685bc698ff23b3732e897faa3522b80f
Reviewed-Content-Hash: design/gdd/event-engine.md 24a4ccb9f89257798d34595c929dad3fe47c48fe
Reviewed-Content-Hash: design/gdd/item-database.md 553f1e9901d414cf3d5b4a05d173562d7c2c2f0a
Reviewed-Content-Hash: design/gdd/thien-kiep.md e2d5dee5a8410c833bb69e3a65431d8e8410e03e8e
Reviewed-Content-Hash: design/gdd/quests.md c97f105e9e9949a3f800ab6df128d8e4cfcf1884
Reviewed-Content-Hash: design/gdd/guidance-layer.md 16021cd1eb8c8bf75b32c2a9db6d7def2222af7e
Reviewed-Content-Hash: design/gdd/systems-index.md 41c0bc683f2f3990e89848a0a86447fefc74807f
Reviewed-Content-Hash: design/gdd/game-concept.md d39bc9929ec06ded8d07b85f41d0a1ec35de6c45
Reviewed-Content-Hash: design/ux/dao-do-view.md 8a3fe5fb570e6c6f3610b950995951f5258ea4f5
