# Gate Check: Technical Setup → Pre-Production

**Date**: 2026-11-30  
**Checked by**: `/gate-check` skill (Phase C Milestone 0 — Track 3 Lane D, report-only)  
**Verified Base Commit**: `11d0c624` (Milestone 0 Track 1 `64cecf85`, Track 2A `c7beb4c7`, Track 2B `23859484`, Track 2C `207efe29`, Track 2D `11d0c624`) + uncommitted Track 3 Lanes A/B/C on disk  
**Resolved Config** (`yaml-helper.sh resolve_config`): `workflow: standard` (`modes.rigor: standard`), `modes.automation: guided`, `qa.level: standard` (`rigor: standard`), `review_mode: full` (`project.local.yaml`), `team.size: individual` (`rigor: standard`), `testing.strict: default` (`logic=true`, `integration=true`), `performance.enforce: warn` (default), `system_overrides: none`, `engine: Godot 4.7.1 / GDScript`  
**Stage Write Status**: **`project.stage` remains `Technical Setup` in both `project.yaml` and `production/stage.txt` pending explicit user sign-off on the Accepted Risks below and confirmation of the concurrent Track 3 full GdUnit4 run.**

---

## Verdict: CONCERNS

**0 Blockers.** **0 required checks are `NOT ASSESSED`.**  
All core Technical Setup deliverables — Godot 4.7.1 engine pin and empirical API/export probes, `14/14` Accepted ADRs with `0` dependency cycles, `architecture.md` v2, `/architecture-review` (`Mode: full`, `0` Foundation/Core/Application/Presentation gaps, `0` deprecated APIs), `control-manifest.md`, `185` GdUnit4 test files + `.github/workflows/tests.yml`, `art-bible.md` §§1–4 (plus §§6–8), committed `accessibility-requirements.md`, `interaction-patterns.md`, `hud.md` (Approved), Tracks 2A–2D Foundation/Save/Bootstrap/Perf hardening, Option B A4 calibration, and the M0–M3 staging plan — are present and verified on disk.

The verdict is **CONCERNS** (not `PASS`) because **6 concrete, non-blocking items** remain for user review and Pre-Production tracking (none blocks entering Pre-Production once explicitly accepted by the user):
1. **Debug-binary `WorldTicker` profile vs. release-export budget & evidence discrepancy** (`ADR-0014`, `performance.enforce: warn`).
2. **Missing `performance:` block in `project.yaml`** (and unpopulated legacy `.agents/docs/technical-preferences.md`).
3. **Concurrent full post-Track-3 `JOBS=8` GdUnit4 run still in progress** in the parent orchestrator (targeted Track 3 `188/188` + Track 2D `1,779/1,779` green; full Track 3 green + clean Track 3 commit required before stage advance).
4. **Deferred manual visible-window `ADR-0005` desktop tooltip demo & NVDA/Narrator check** (overnight headless-only policy; Pre-Production QA gate).
5. **Upstream `/architecture-review` (`CONCERNS`) & ADR/UX/Art Bible housekeeping** (`TR-dao-001` M3 gap, `TR-travel-001` partial, `ADR-0007` missing `## GDD Requirements Addressed`, stale `(Proposed)` prose labels, `art-bible.md` §§5 & 9 / §8 map-place standards, 10+ UX specs still `In Review`).
6. **First-push CI verification of `.github/workflows/tests.yml`** (confirm `actions/checkout@v7` / `actions/upload-artifact@v7` tags and Linux headless Godot 4.7.1 runner on first remote push).

---

## 1. Prior Gate Continuity (`gate-technical-setup-2026-11-29.md`)

All four accepted risks carried into Technical Setup on `2026-11-29` were audited against disk:

| Prior Risk (`2026-11-29`) | Closure Status | Verified Evidence on Disk |
|---|---|---|
| **Risk #1:** 10 MVP + 2 VS GDD waiver, minor doc-hygiene & `systems-index.md` Priority Tiers / reciprocal echoes | **CLOSED** | `design/gdd/systems-index.md` synced (`50/50` systems, Priority Tiers & 12 reciprocal echoes); `architecture.md:23` (Vulkan default / D3D12 opt-in), `living-world-tick.md:415` & `OQ 6`, `travel-map.md:1846` fixed in Track 3 Lane A. |
| **Risk #2:** `WorldTicker` `~459 ms → <= 150 ms`, `commands.build`, Godot 4.7.1 probes & release export | **SUBSTANTIALLY CLOSED (CONCERN carried)** | `commands.build` configured in `project.yaml`; `[preset.1] "Windows Desktop"` rebuilt with `ADR-0003` D13a `src/app/bootstrap.tscn` passing ratings-ON headless smoke (`38.23 s`, `0` leftover procs); `godot-471-api-probes-2026-11-29.md` & `export-probe-2026-11-29.md` retained; `WorldTicker` cut `6.70×–6.89×`. Carry-forward: headless **release-export** `WorldTicker` profile + manual visible-window `ADR-0005` demo. |
| **Risk #3:** `architecture.md` refresh, ADRs, `/architecture-review`, `/create-control-manifest`, P0 baseline code fixes, A4 calibration, `W1–W10` owners | **CLOSED** | `architecture.md` v2; `14/14` Accepted ADRs; `architecture-review-2026-11-29.md` (`Mode: full`, `CONCERNS`, `0` blockers); `control-manifest.md` (`2026-11-29`); Tracks 2A/2B/2C/2D P0s landed; Option B A4 calibration & Tribulation lints green (`a4-calibration-2026-11-30.md`); `W1–W10` `10/10` owned in `gdd-cross-review-2026-11-29.md`. |
| **Risk #4:** Post-M0 Phase C bounded staging & `#39` The Way scoping | **CLOSED** | `production/plans/phase-c-milestones.md` defines bounded `M0 → M1 → M2 → M3` + Phase D deferrals, scoping M3 `#39` Alpha to 10–15 flagship Ways behind a pre-code `TR-dao-001` ADR. |

---

## 2. Checklist Against `gate-pre-production.md` (`workflow: standard`)

### Deterministic Tool Summary
- `bash .agents/scripts/artifact-check.sh --phase technical-setup`: **`7/7` `PRESENT`**, **`0` `NO_CHECK`**, **`0` `ABSENT`** (`create-architecture=1`, `architecture-decision=14 [min=3]`, `architecture-review=2`, `control-manifest=1`, `accessibility-doc=1`, `interaction-patterns=1`, `test-setup=1`).
- `bash .agents/scripts/adr-dep-graph.sh docs/architecture`: **`14` ADRs**, **`0` `CYCLE`**, **`0` `BLOCKED_BY_CYCLE`**, **`0` `NO_DEPS_SECTION`**, **`0` `UNFILLED_DEPS`**. Topological `ORDER`: `adr-0001, adr-0002, adr-0003, adr-0004, adr-0012, adr-0010, adr-0013, adr-0006, adr-0005, adr-0008, adr-0009, adr-0011, adr-0007, adr-0014`.
- `bash .agents/scripts/adr-status.sh docs/architecture/adr-*.md`: **`14` Accepted**, `0` Proposed, `0` Deprecated, `0` Superseded, `0` Unfilled (`ADR-0004` missing `Performance Implications`; `ADR-0007` missing `Risks`, `GDD Requirements Addressed`, `Performance Implications`, `Migration Plan`).
- `bash .agents/scripts/registry.sh validate`: **PASS** (`674` entities, `34` TRs, `45` architecture stances, `0` duplicate, `0` `tr_unknown`, `0` `path_missing`, `0` status/layout errors).
- `docs/consistency-failures.md`: `8` historical entries (all GDD domain, all `Resolved`), `0` Architecture/Engine conflicts.

### Required & Recommended Artifacts (`13/13` present — `1` partial config gap)

| # | Gate Item (`gate-pre-production.md`) | Tier Requirement (`standard`) | Status | Verified Evidence |
|---|---|---|---|---|
| 1 | Engine chosen (`AGENTS.md` Technology Stack not `[CHOOSE]`) | **Required** | **PASS** | `AGENTS.md`: `Godot 4.7.1 / GDScript`; `project.yaml` `engine:` populated; `project.godot` `config/features=PackedStringArray("4.7", "Forward Plus")`. |
| 2 | Project config populated (`project.yaml` engine/naming/performance, or legacy `technical-preferences.md`) | **Required** | **CONCERNS (Partial)** | `project.yaml` populates `engine`, `specialists`, `naming`, `modes`, and `commands` (`build`, `test`, `run`, `smoke`), **but omits `performance:`** and `.agents/docs/technical-preferences.md` remains `[TO BE CONFIGURED]`. Normative budgets are defined in `ADR-0001`–`0014` & `control-manifest.md`, so this is a config-sync gap rather than missing budgets. |
| 3 | Art bible at `design/art/art-bible.md` with at least §§1–4 | **Required** *(visual-asset stories exist)* | **PASS** | `design/art/art-bible.md` (`760` lines): §§1–4, §6, §7.1–7.16, and §8 (icons + 8.7 UI furniture/fonts) approved (`2026-11-12`–`23`). §§5 & 9 remain `[To be designed]` (not required until Production gate). |
| 4 | At least 3 ADRs covering Foundation-layer systems (scene mgmt, event arch, save/load) | **Required** *(Foundation/critical)* | **PASS** | `14/14` Accepted ADRs (`ADR-0001`–`0014`), covering Foundation/Core/Application/Presentation (`ADR-0002`, `0003` D13a bootstrap, `0006` facade/`result.events`/`BackgroundCall`, `0010` `TextNorm`/l10n, `0011` Save/`WorldDB`/profiles, `0012` Config, `0013` `StatSheet`/Ladder, `0014` World Scale/Tick). |
| 5 | Engine reference docs in `docs/engine-reference/godot/` | **Required** | **PASS** | `12` reference docs (`VERSION.md`, `breaking-changes.md`, `current-best-practices.md`, `deprecated-apis.md`, `8` `modules/*.md`) + empirical 4.7.1 API & export probes (`2026-11-29`). |
| 6 | Test framework initialized (`tests/unit/` & `tests/integration/`) | **Required** | **PASS** | `tests/unit/` (`165` `*_test.gd`), `tests/integration/` (`18` `*_test.gd`), `tests/parity/` (`2` `*_test.gd`), `tests/performance/` (`40` `.gd`), `addons/gdUnit4/` committed, `tools/run-tests-parallel.sh`, `project.yaml` `commands.test`. |
| 7 | CI/CD test workflow at `.github/workflows/tests.yml` | **Required** | **PASS (with CI check note)** | `.github/workflows/tests.yml` (`120` lines, Track 3 Lane B) runs `registry.sh validate`, Python `test_engine.py`, Godot `4.7.1-stable` `--import`, `export_cast_ratings.gd --check`, and `tools/run-tests-parallel.sh`. Verify `actions/checkout@v7` & `actions/upload-artifact@v7` on first push. |
| 8 | At least one example test file confirms framework functional | **Required** | **PASS (concurrent full-suite note)** | `185` GdUnit4 test files + Python suite; `1,779/1,779` GdUnit4 green in Track 2D; `188/188` targeted GdUnit4 + Python `0 failed` + `46/46` parity green in Track 3 Lane C (`a4-calibration-2026-11-30.md`); full Track 3 `JOBS=8` run executing concurrently in parent orchestrator. |
| 9 | Master architecture doc at `docs/architecture/architecture.md` | **Required** | **PASS** | Version 2 (`317` lines, updated `2026-11-30`), covers `50/50` systems (`47` GDDs + `#29`/`#37`/`#38`), `67` JSONs, `14/14` ADRs, `34` TRs, fixed Vulkan default (`:23`), Concurrency Model, Data Flows, 9 API Boundaries. |
| 10 | Architecture traceability index at `docs/architecture/requirements-traceability.md` | Recommended | **PASS** | `77` lines (`2026-11-29`), `34` TRs (`30/32` active = `93.8%` covered; `100%` critical TRs covered; `0` Proposed; `1` Feature Partial `TR-travel-001`; `1` Feature Gap `TR-dao-001` M3; `2` Parked). |
| 11 | `/architecture-review` run (`Mode: full`) | **Required** | **PASS** | `docs/architecture/architecture-review-2026-11-29.md` (`Mode: full`, `Workflow: standard`, Verdict **`CONCERNS`**, `0` blockers) satisfies all 3 mode-table checks. |
| 12 | `design/accessibility-requirements.md` with tier committed | Recommended | **PASS** | `285` lines, Status: **Committed** (`2026-11-22`), Target Tier: **Standard** (+ reduced motion, AccessKit menus/panels, tooltip timing). |
| 13 | `design/ux/interaction-patterns.md` initialized | Recommended | **PASS** | `749` lines (v2, `2026-11-24`), 40+ documented interaction patterns mapped to screens and code. |
| *Extra* | `docs/architecture/control-manifest.md` (`workflow-catalog.yaml`) | Catalog Step | **PASS** | `231` lines (`Manifest Version: 2026-11-29`), extracts Must-Do / Never-Do rules and guardrails from `14/14` Accepted ADRs. |

### Quality Checks, Engine Validation & Performance (`10/12` clean PASS, `2` CONCERNS, `0` FAIL)

| # | Check | Status | Verified Details |
|---|---|---|---|
| Q1 | Architecture covers core systems (rendering, input, state management) | **PASS** | Rendering/scale (`architecture.md:23`, `UiScale`), input/focus/tooltips/IME (`ADR-0005`, `ADR-0010`), state management (`ADR-0006`, `ADR-0011`, `ADR-0012`, `ADR-0013`). |
| Q2 | Technical preferences have naming conventions and performance budgets set | **CONCERNS** | Naming conventions set in `project.yaml`; performance budgets ratified in ADRs & `control-manifest.md` but **missing as a `performance:` block in `project.yaml`** (legacy `technical-preferences.md` still `[TO BE CONFIGURED]`). |
| Q3 | Accessibility tier defined and documented | **PASS** | `Standard` (+ reduced motion & AccessKit menu/panel screen reader) committed in `design/accessibility-requirements.md`. |
| Q4 | At least one screen's UX spec started | **PASS** | `16` files in `design/ux/`, including `hud.md` (**Approved** through lean round 20, `133 KB`); `10+` additional specs drafted (`In Review`). |
| Q5 | All ADRs have `## Engine Compatibility` stamped with engine version | **PASS** | `14/14` ADRs carry `## Engine Compatibility` stamped Godot `4.7` / `4.7.1`. |
| Q6 | All ADRs have `## GDD Requirements Addressed` with explicit GDD linkage | **CONCERNS** | `13/14` ADRs carry `## GDD Requirements Addressed` (`100%` of Foundation/Core ADRs). Presentation-layer `ADR-0007` omits the heading (links GDDs under `## Related` / `## Context` instead). |
| Q7 | No ADR references deprecated APIs (`deprecated-apis.md`) | **PASS** | Verified by `architecture-review-2026-11-29.md` (`Mode: full`) + direct scan across all 14 ADRs. Mentions of `DisplayServer.AccessibilityLiveMode` (`ADR-0005`, `0010`) and `OS.get_ticks_msec()` (`ADR-0014`) are explicit prohibitions. |
| Q8 | All HIGH RISK engine domains (`VERSION.md`) addressed or flagged | **PASS** | `architecture.md:13–29` addresses GDScript 4.7, UI/AccessKit/IME 4.5–4.7, Localization 4.7, Containers/IPC, Concurrency/Release Export (`-s` strip closed by D13a bootstrap), backed by empirical 4.7.1 probes; unused 3D domains marked LOW/unused. |
| Q9 | Traceability matrix has **zero Foundation layer gaps** | **PASS** | `0` Foundation, Core, Application, or Presentation gaps (`architecture-review-2026-11-29.md`, `requirements-traceability.md`). |
| Q10 | ADR Circular Dependency Check (`adr-dep-graph.sh`) | **PASS** | `0` `CYCLE`, `0` `BLOCKED_BY_CYCLE`, `0` `NO_DEPS_SECTION`, `0` `UNFILLED_DEPS`. |
| Q11 | Engine Validation (`Knowledge Risk` tags, no stale versions) | **PASS** | All `14/14` ADRs carry `Knowledge Risk` tags and agree on Godot `4.7` / `4.7.1`. |
| Q12 | Performance check (`performance.enforce: warn`) | **CONCERNS** | `world-ticker-profile-2026-11-30.md` (debug console binary) shows `6.70×` speedup (`1,027.935 → 153.461 ms` mean; `p50 = 149.658 ms`, `p99 = 247.410 ms <= 250 ms` PASS; `S3`/`S6_provinces`/`S6_TOTAL`/`S8b`/`S9` PASS; `S7_TOTAL` `285.54 → 11.539 ms` [`24.75×`, `+3.54 ms` debug]; `S8` `31.882 ms` vs provisional `<= 10 ms`). Note: commit `11d0c624`/`active.md` cite `149.1 ms` mean / `235.0 ms` p99 (`6.89×`) while the retained file records `153.461 / 247.410 ms`, and **headless release-export profiling (`TenThousandDaos.console.exe`) has not yet been captured**. |

---

## 3. Multi-Perspective Director Assessment

> **Panel Scope Note (`workflow: standard`):** Under `workflow: standard`, the formal gate panel consists of **2 of 4 directors** (`technical-director` and `producer`). Because this gate ran in an isolated delegated child thread (no nested subagents spawned), all assessments below were performed inline against the gate rubrics in `.agents/docs/director-gates/`. Creative Director and Art Director perspectives are included as supplementary advisory checks; raise `modes.rigor` to `full` for a formal 4-director spawned panel.

### Technical Director (`TD-PHASE-GATE`) — **CONCERNS**
- **Strengths:** Foundation architecture is exceptionally thorough for entering Pre-Production: `14/14` Accepted ADRs with `0` dependency cycles, `100%` critical TR coverage (`30/32` active TRs), empirical Godot 4.7.1 probe evidence closing four real engine gotchas (shallow `make_read_only()`, silent `store_var(false)` `EncodedObjectAsID`, tri-state `int` AccessKit / `FEATURE_IME`, `OptimizedTranslation` dropping `msgctxt`, and release-template `-s` stripping), working `ADR-0003` D13a release-export worker bootstrap (`build/windows/TenThousandDaos.console.exe` ratings-ON smoke exit `0` in `38.23 s`, `0` leftover procs), hardened `SaveStore`/profile stores, enforced `ADR-0006` UI frontend rule (`ui_frontend_rule_test.gd`), and a `6.7×` `WorldTicker` optimization pass preserving bit-exact 8-season determinism and save/load cache parity.
- **Concerns:**
  1. **`WorldTicker` release-export verification & report sync (`ADR-0014` §3):** Reconcile the minor metric mismatch between `world-ticker-profile-2026-11-30.md` (`153.461 ms` mean / `247.410 ms` p99) and commit `11d0c624` (`149.1 ms` / `235.0 ms`), and capture a **headless release-export** profile (`TenThousandDaos.console.exe` — verifying `TOTAL <= 150 ms`, `S7 <= 8 ms`, and baselining `S8`) before M1 begins so `S7`/`S8` headroom is known before M1 adds `#19`/`#20` tick work.
  2. **Machine-readable `project.yaml` `performance:` block:** Mirror the ADR performance budgets (`target_framerate: 60`, `frame_budget_ms: 16.7`, draw-call & memory ceilings) into `project.yaml` so `/perf-profile` and future `/gate-check` runs read real configured limits.
  3. **ADR & CI hygiene:** Add the missing `## GDD Requirements Addressed` (and `Risks`/`Performance Implications`/`Migration Plan`) sections to `ADR-0007`, `## Performance Implications` to `ADR-0004`, clean up stale `(Proposed)` prose labels and `8,057 → 8,051` node-count notes, and confirm `.github/workflows/tests.yml` passes cleanly on its first remote GitHub Actions push (checking `actions/checkout@v7` & `actions/upload-artifact@v7` tags).
  4. **Pre-Production runtime QA gates:** Run the manual visible-window `ADR-0005` desktop tooltip demo (`1280×720` & `1920×1080`) and NVDA/Narrator check, plus confirm the concurrent full post-Track-3 `JOBS=8` GdUnit4 run finishes `100%` green.
  5. **Tracked M3 / Advisory TRs:** Author `/architecture-decision the-way-94-way-graph-loader` (`TR-dao-001`) before M3 `#39` code; keep `TR-travel-001` advisory unless the continent pipeline changes.

### Producer (`PR-PHASE-GATE`) — **CONCERNS**
- **Strengths:** All 4 accepted risks from the `2026-11-29` gate were systematically executed in Milestone 0. `production/plans/phase-c-milestones.md` establishes realistic, dependency-ordered milestones (`M0 → M1 → M2 → M3` + Phase D deferrals), assigns explicit owners and verification hooks to `10/10` Scenario Warnings (`W1–W10`), and scopes `#39` The Way to `10–15` flagship Ways for Alpha so a small/solo team is not blocked on authoring ~14,000 nodes upfront. `0` blocked stories (`production/epics/` and `production/sprints/` are not expected before Pre-Production).
- **Concerns:**
  1. **Track 3 closeout hygiene:** Uncommitted Track 3 Lanes A/B/C changes plus ~2,000+ modified `.import` metadata files sit in the working tree; commit strictly Track 3's own paths (`git commit -- <paths>`) after the concurrent full `JOBS=8` GdUnit4 run confirms green, and keep `team.size` alignment clear (`resolve_config` resolves `team.size: individual` from `rigor: standard`, whereas `phase-c-milestones.md` plans against `small` — verify sprint capacity fits actual solo/agent velocity when running `/create-epics`).
  2. **UX spec review backlog before M1/M2 implementation:** 10 illustrated-window UX specs plus `person.md`, `fight-screen.md`, and `interaction-patterns.md` are still `In Review`, and 4 new M1 craft/market UX specs (`refining-window.md`, `talisman-screen.md`, `beasts-window.md`, `market-window.md`) are scheduled at M1 entry — budget explicit `/ux-review` passes so UI stories do not stall.
  3. **External thread dependencies:** `#38` Audio and Phase D Spirit Beast portraits live on separate threads; `phase-c-milestones.md` rightly decouples M3b audio handoff so M1/M2 are never blocked.

### Creative Director (`CD-PHASE-GATE`, supplementary advisory) — **READY**
- **Assessment:** Game pillars (build-driven self-expression, bounded inspectable numbers via `Breakdown`, cross-realm power earned through crafting/Đạo Đồ engines, fixed continent with recorded history, 100% offline authored play with `#29` LLM parked) are faithfully preserved across `architecture.md`, `14/14` ADRs, and Track 3 Lane C's Option B Hóa Thần (R4) `×7.0` ascension calibration (`a4-calibration-2026-11-30.md`: authored R4 `102.5k–105.9k` decisively beats top R3 `84.8k` 100% in 1v1 while preserving `30–60 s` mirror fights and `TribulationHarness` pass targets).
- **Advisory:** Re-validate player onboarding feel (contextual `new_player_hints`, `hud.md` / `guidance-layer.md`) and macro progression curves during Pre-Production playtesting before entering Production.

### Art Director (`AD-PHASE-GATE`, supplementary advisory) — **CONCERNS**
- **Strengths:** Visual identity (**Rosewood Campaign Table**: *"The world is painted, the furniture is carved, the numbers are printed"*) is firmly established and user-approved across `art-bible.md` §§1–4, §6, §7.1–7.16, and §8 (icons + 8.7 UI furniture/fonts), with colorblind backups and WCAG contrast tables defined and `PlaceholderArt` rules enforced for missing portraits/paintings.
- **Concerns:** `design/art/art-bible.md` **Section 5 (*Character Design Direction*)**, **Section 9 (*Reference Direction*)**, and **map-texture / unique-place asset standards in Section 8** remain unwritten (`[To be designed]`), and the real-screenshot contrast check noted in §4 plus the technical-artist feasibility/flash check (`<= 3 flashes/sec`) noted in §2 remain pending. None blocks Technical Setup → Pre-Production, but §§5, 8 (map/place), and 9 must be completed before Production portrait/place asset briefs are issued (required for Pre-Production → Production).

---

## 4. Recommendations (Priority Order)

1. **Confirm concurrent Track 3 full `JOBS=8` GdUnit4 suite is `100%` green** and commit Track 3 own paths cleanly (excluding unrelated `.import` noise).
2. **Morning user manual checks & sign-off:**
   - Run the visible-window `ADR-0005` desktop tooltip demo (`build/windows/TenThousandDaos.console.exe --windowed --resolution 1280x720` and `1920x1080` with `-- --demo --shot-dir ...`).
   - Review the **Accepted Risks** list below and explicitly confirm advancing `project.stage` from `Technical Setup` to `Pre-Production`.
3. **Quick Pre-Production entry hygiene (15–30 min):**
   - Populate `performance:` budgets in `project.yaml` (via `/project-settings`).
   - Capture a headless **release-export** `WorldTicker` profile (or reconcile `world-ticker-profile-2026-11-30.md` vs. commit `11d0c624`) so `S7`/`S8` release numbers are baselined ahead of M1.
   - Verify `.github/workflows/tests.yml` passes on first push to GitHub.
   - Add missing headings to `ADR-0007` (`## GDD Requirements Addressed`, etc.) & `ADR-0004` (`## Performance Implications`) and clean up stale `(Proposed)` prose labels.
4. **Proceed into Pre-Production:** Validate playable Vertical Slice & playtest (`/playtest-report`), close `art-bible.md` §§5/8/9 & pending `/ux-review` approvals, and then run `/create-epics` along `production/plans/phase-c-milestones.md` (`EPIC-M1-*`, `EPIC-M2-*`, `EPIC-M3-*`).

---

## 5. Chain-of-Verification (Section 5a)

1. **Could any listed CONCERN be elevated to a blocker given current state?** Checked against `gate-pre-production.md` (`workflow: standard`), `2b-workflow-tier.md`, and `3-run-gate-check.md`: `performance.enforce` is `warn` (not `block`), `ADR-0007` is non-Foundation (Foundation ADRs are `100%` complete), performance budgets exist in ADRs/`control-manifest.md` (only missing in `project.yaml`), and `ADR-0005` desktop QA is a Pre-Production gate. None is a Technical Setup blocker.
2. **Is every concern resolvable within Pre-Production without compounding?** Yes — each is bounded (config sync, morning desktop demo, release-export re-profile, doc headings, M3 `TR-dao-001` ADR gate).
3. **[TOOL ACTION] Did we soften any FAIL condition into a CONCERN?** Re-read `docs/architecture/adr-0014-world-scale-and-simulation-budget.md:120–175` (confirming §3 targets headless release export and names fallback options), `docs/architecture/architecture-review-2026-11-29.md` (`Mode: full`, `CONCERNS`, `0` blockers), and re-checked `adr-dep-graph.sh` (`0` cycles) & `registry.sh validate` (`0` errors). Zero FAIL conditions exist.
4. **[TOOL ACTION] Were any critical artifacts left unchecked that could hide blockers?** Directly read `docs/registry/architecture.yaml:1–45` (`45` stances, `last_updated: "2026-11-29"`), `tests/unit/world/world_ticker_s11_and_order_test.gd:1–50`, `tests/integration/ui/ui_frontend_rule_test.gd:1–50`, `src/app/bootstrap.gd:1–51`, `project.godot:1–18`, `production/qa/evidence/tech-setup/world-ticker-profile-2026-11-30.md`, and `a4-calibration-2026-11-30.md`. Reading `world-ticker-profile-2026-11-30.md` directly caught the `153.461 ms` vs. `149.1 ms` discrepancy and debug-binary caveat, keeping the verdict honestly at `CONCERNS`.
5. **Do the concerns combine into a blocking problem?** No — Foundation architecture, empirical 4.7.1 validation, release-export worker bootstrap, A4 Option B calibration, CI workflow, and M1–M3 staging are all verified and green.

`Chain-of-Verification: 5 questions checked (4+ direct tool reads/scripts on adr-0014, architecture.yaml, world-ticker-profile-2026-11-30.md, a4-calibration-2026-11-30.md, ui_frontend_rule_test.gd, world_ticker_s11_and_order_test.gd, bootstrap.gd, project.godot, adr-dep-graph.sh, registry.sh) — verdict unchanged (CONCERNS, 0 blockers).`

---

## 6. Pending User Sign-Off & Accepted Risks (Awaiting Explicit User Approval)

> **Stage Not Yet Updated:** Per report-only guardrails and `/gate-check` Section 6, **`project.yaml` (`project.stage: Technical Setup`) and `production/stage.txt` (`Technical Setup`) were NOT modified.** To advance `project.stage` from **Technical Setup** to **Pre-Production**, the user must explicitly confirm acceptance of the risks below (once the concurrent Track 3 full `JOBS=8` GdUnit4 run completes green):

1. **`WorldTicker` release-export re-measurement & evidence reconciliation (`ADR-0014`):** Debug-binary profile in `world-ticker-profile-2026-11-30.md` sits at `153.461 ms` mean / `149.658 ms` p50 / `247.410 ms` p99 (`S7 11.539 ms` vs. `<= 8 ms`; `S8 31.882 ms` vs. provisional `<= 10 ms`; commit `11d0c624` cites `149.1 / 235.0 ms`); re-measure in the headless release export build (`TenThousandDaos.console.exe`) and reconcile the evidence file before M1.
2. **Manual visible-window `ADR-0005` desktop tooltip demo & NVDA/Narrator check:** Deferred from the headless overnight run to the user's morning desktop check (`1280×720` & `1920×1080` release export) + Pre-Production accessibility QA.
3. **Config & CI housekeeping (`project.yaml` `performance:` block & `.github/workflows/tests.yml`):** Mirror ADR performance budgets into `project.yaml` (`performance:`) ahead of `/perf-profile`, and verify `.github/workflows/tests.yml` (`actions/checkout@v7`, `actions/upload-artifact@v7`, Godot 4.7.1 Linux runner) passes on first GitHub push.
4. **Tracked non-critical Architecture, ADR, UX & Art Bible items:**
   - Feature-layer `TR-dao-001` (`#39` The Way ADR before M3 code) & `TR-travel-001` (advisory partial).
   - `ADR-0007` missing `## GDD Requirements Addressed` (+ 3 template sections), `ADR-0004` missing `## Performance Implications`, and minor stale `(Proposed)` / `8,057` prose wording.
   - `art-bible.md` §§5 & 9 + §8 map/place standards owed before Production asset briefs; `10+` `In Review` UX specs owed `/ux-review` sign-off during Pre-Production.
5. **Concurrent Track 3 verification & commit:** Confirm the parent orchestrator's full post-Track-3 `JOBS=8` GdUnit4 suite completes `100%` green and Track 3 commits cleanly before flipping `project.stage` to `Pre-Production`.
   - **Post-run confirmation (2026-11-30):** Full post-Track-3 `JOBS=8` GdUnit4 suite completed **`1,779/1,779` PASS** (`188/188` processes, `0` failures, `exit 0`, `889 s`).
