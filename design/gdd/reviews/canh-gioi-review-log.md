# Review Log: Realms & Bottlenecks (Cảnh Giới & Bình Cảnh)
Earlier review: a `/design-review` was requested in an earlier session, but its log was never written to disk. No earlier entry could be reconstructed; the first entry below is the first one on record.


> **Historical rounds archived losslessly:** 22 prior section(s) archived verbatim in [`historical-reviews.bundle.json`](historical-reviews.bundle.json) under `files["prior-rounds/canh-gioi-review-log.md"]` (SHA-256 `0e4005b3ec93`).

## Prior Rounds Index
- `Review — 2026-11-03 — Verdict: NEEDS REVISION`
- `Review — 2026-11-03 (second pass) — Verdict: NEEDS REVISION`
- `Review — 2026-11-03 (third pass) — Verdict: APPROVED`
- `Cleanup — 2026-11-04 (no new review)`
- `Review — 2026-11-04 (fourth pass) — Verdict: NEEDS REVISION`
- `Review — 2026-11-04 (fifth pass) — Verdict: APPROVED`
- `Review — 2026-11-04 (sixth pass) — Verdict: NEEDS REVISION`
- `Review — 2026-11-04 (seventh pass) — Verdict: APPROVED`
- `Cleanup — 2026-11-04 (no new review)`
- `Revision — 2026-11-04 (after cross-GDD review 04e, no new review)`
- `Revision — 2026-11-04 (after cross-GDD review 04f, no new review)`
- `Review — 2026-11-04 (eighth pass) — Verdict: NEEDS REVISION`
- `Revision — 2026-11-04 (after the eighth pass, no new review)`
- `Revision — 2026-11-04 (fields as a build, Time factor; no new review)`
- `Cleanup — 2026-11-04 (cross-GDD review 04g fixes; no new review)`
- `Revision — 2026-11-04 (after cross-GDD review 04g; no new review)`
- `Revision — 2026-11-04 (Spiritual Roots redesign; no new review)`
- `Review — 2026-11-05 — Verdict: NEEDS REVISION`
- `Revision — 2026-11-05 (NPC odds and world size; no new review)`
- `Review — 2026-11-05 (second independent review) — Verdict: NEEDS REVISION`
- `Review — 2026-11-05 (independent, ahead of the cross-GDD pass) — Verdict: NEEDS REVISION`
- `Review — 2026-11-10 (report only, ahead of the no-caps revision) — Verdict: NEEDS REVISION`

## Review — 2026-11-10 (confirming re-review) — Verdict: NEEDS REVISION
Review mode: lean · Workflow: standard Scope signal: XL Specialists: none Blocking items: 1 | Recommended: 4 Summary: The 2026-11-10 answers and fixes are present and the lifespan-curve and p_brew arithmetic re-derives. One acceptance criterion (the p_brew 0.895 example) still uses the old additive `alchemy_success`, and a few clamp/ceiling descriptions are stale. Full report: reviews/canh-gioi-rereview-2026-11-10.md. Prior verdict resolved: Mostly (CG-01 to CG-14 applied; CG-11 partial) Findings:
- [BLOCKING] Formulas D acceptance: p_brew example 0.895 should be 0.869 under the dampened formula
- [RECOMMENDED] AC-CG-68 / Formulas C output range: q_min now applies before f
- [RECOMMENDED] Builds table heading: still defines the ceiling run by the old ceilings
- [RECOMMENDED] Open Question 21: answered but still listed open
- [RECOMMENDED] Registry lifespan_cap notes: still say "ceilinged bonus" Reviewed-Content-Hash: design/gdd/canh-gioi.md 4d3a98fb4eb2f588d26095ed91c8e6e2457b20e8 Reviewed-Content-Hash: design/registry/entities.yaml e39b9de2e2ec2a87abf7165ff67417d06385d5bc Reviewed-Content-Hash: .claude/skills/design-review/SKILL.md a63d8fba9b7142eeb43791f061e2e1533c429b43 Reviewed-Content-Hash: design/gdd/character-stats.md 5e365f68fb3fbe54cf8eb0935fb9a6be461055e0 Reviewed-Content-Hash: design/gdd/linh-can.md 1de5075a08701c52dc4ec238fdcd106c8de56e57 Reviewed-Content-Hash: design/gdd/kinh-mach-do.md d229603fe4fae7df7ceae1dac3c5b98a67f156b2 Reviewed-Content-Hash: design/gdd/dao.md 43e23bfbdc06222d4b7dba2fe9d281f714d04304 Reviewed-Content-Hash: design/gdd/cong-phap.md eebee87a8b02af50a2a516427e20594814e983bc Reviewed-Content-Hash: design/gdd/effects.md cea9de5c3da6afad036851ee9a9e6e6da2624e1f Reviewed-Content-Hash: design/gdd/modifiers.md af999b8be75e7b06c29806ee2f57cfca85d3cf9a Reviewed-Content-Hash: design/gdd/combat.md 82808aa10ffa17d0e7d2c4d4939c1899c509aa28
