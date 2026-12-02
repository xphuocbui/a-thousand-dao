# UX Review Log — Great Projects (`#49`) Amended UX Specs

Scope: Independent Round 1 `full` `/ux-review` covering all three UX specs amended for System `#49`: Great Projects (*Đại Công Trình*, `design/gdd/great-projects.md`, R2 `full` APPROVED):
1. `design/ux/province-panel.md` (Phase 3A — UX Spec)
2. `design/ux/hud.md` (Phase 3B — HUD Design)
3. `design/ux/abode-screen.md` (Phase 3A — UX Spec)

---

## Round 1 — 2026-12-02 — Overall Verdict: NEEDS REVISION

- **Review mode:** `full` · **Workflow:** `standard` (resolved from `project.yaml` `modes.rigor: standard`)
- **Reviewer:** Independent `/ux-review` (Phase 2 + Phase 3A + Phase 3B + Cross-Spec Consistency Audit)
- **Platform Target (authoritative):** PC (Steam / Epic); Keyboard/Mouse primary, Gamepad Partial, Touch None (`.claude/docs/technical-preferences.md`; `project.yaml` has no `platform` block and `.agents/docs/technical-preferences.md` still holds placeholders)
- **Committed Accessibility Tier:** Standard + Reduced Motion + AccessKit menu/panel screen-reader support + Tooltip Timing (`design/accessibility-requirements.md`, committed 2026-11-22; 2026-12-01 §7.11 type-scale ruling applied)
- **Player Journey Map:** `design/player-journey.md` not present (optional per Phase 2; context-arrival verified against GDDs and cross-spec entry tables)
- **Blocking items:** `6` unique (`province-panel.md`: 4, `hud.md`: 2, `abode-screen.md`: 5 — several are cross-spec contracts shared by 2–3 files)
- **Recommended items:** `9`
- **Dimensions not assessed:** `0` (`Pattern Library` is `N/A` for `hud.md` per Phase 3B/Phase 4)
- **Prior verdict resolved:** First review

### Summary Table

| Document | Checklist | Completeness | GDD Alignment | Accessibility | Pattern Library | Verdict | Primary Blocking Issue(s) |
|---|---|---|---|---|---|---|---|
| `design/ux/province-panel.md` | 3A (`Template: UX Spec`) | 15/15 | GAPS FOUND | COMPLIANT | CONSISTENT | **NEEDS REVISION** | `start_great_project_work` 3-arg vs 2-arg signature clash (`B1`); own-ground dual-surface `Away` lock & owner Patron/CP/St mismatch (`B2`); `gp.*` vs `ui.gp.*` `loc.t` namespace clash (`B3`); own-ground Chronicle jump routing clash (`B4`) |
| `design/ux/hud.md` | 3B (`Template: HUD Design`) | 9/10 | GAPS FOUND | GAPS | N/A — no pattern library checklist for this document type | **NEEDS REVISION** | Own-ground Chronicle/alert jump routing clash (`B4`); retired `14/16 px` hard font-size floor self-contradiction & conflicting GdUnit ACs + missing elements 36–37 in Information Hierarchy (`B5`) |
| `design/ux/abode-screen.md` | 3A (`Template: UX Spec`) | 15/15 | GAPS FOUND | GAPS | INCONSISTENCIES FOUND | **NEEDS REVISION** | `start_great_project_work` 2-arg vs 3-arg signature clash (`B1`); own-ground dual-surface rule reconciliation (`B2`); `ui.gp.*` vs `gp.*` `loc.t` namespace clash (`B3`); Chronicle jump routing clash (`B4`); raw OS emoji `🔒` violating `interaction-patterns.md` `Look-only lock` & `AC-PP-GP-04` (`B6`) |

### Verified Strengths (Zero-Contradiction Baseline)

- **GDD Rules & Formula Math (`great-projects.md` Rules 1–15, F1–F6):** All 10 canonical project keys, 4 Upkept / 6 Permanent split, 4 Passive / 6 Active Signature Landmark Perks, 8/8 Year-0 landmarks (`continent_id` `5, 39, 21, 12, 34, 33, 47, 181` + Stage-0 examples `145, 4` = 35 sprites verified in `assets/map/places/stages/manifest.json`), orthogonal `standing_state` × `work_phase` × `work_mode` model, `min_pledge = 100` & `rem_lt < 100` clamp, member-only `cp_gain` (`0.5` cp/LT), persisted `gp_st_raw_used / 10` cap, latched Patron `25%` OR `10,000` LT thresholds, `ADR-0008` D4 1-season lag & D7 last-priority upkeep, `ruin_seasons = 4`, F5 4 access gates + zero-debt auto-pause, Phase-2 Grade `≥ 4` + `seat_density ≥ 1.5` (or minor sect seat) + grade-drop parity + move/abandon multi-warning merge, `tu_linh_dai_tran` yearly Layer-1 `× 1/(1 + 0.20(1+R))` (`×0.714` at `R = 1`) cut, Earth-discounted `dan_lo` upkeep (`42` LT Stage 1 / `338` LT Stage 3 at purity `75`), quiet far-map default (`+R` off far map), and near-map non-example fallback pill match `design/gdd/great-projects.md` cleanly.
- **Zone Numbering (`P3 Works` vs `P3 Places`):** Verified consistent across `province-panel.md` and `hud.md` — `P3` is `P3 Body` containing 5 subsections (`P3 Overview`, `P3 Places`, `P3 Economy`, `P3 Works`, `P3 Modifiers`), with Great Project cards in `P3 Works` and Active Signature Landmark Perk Banners in `P3 Places`.
- **Input & Testability Coverage:** All three specs cover Mouse, Keyboard, and Gamepad (Partial, zero analog precision) and supply concrete, self-contained `[GdUnit]` / `[Screenshot]` / `[Manual]` ACs (`AC-PP-GP-01..08`, `AC-HUD-GP-01..06`, `AC-AB-GP-01..07`) with `< 50 ms` / `<= 16.7 ms` performance criteria and `1280×720` + `1920×1080` resolution criteria.

---

### Itemized Findings

#### Blocking Issues (`6` — must be resolved before handoff)

- **[BLOCKING] B1 — Cross-Spec `GameSession` Action Signature Contradiction (`start_great_project_work` & `commission_own_great_project`)**
  - **Where:** `design/ux/province-panel.md` (L59, L301, L467, L572 `AC-PP-GP-04`) vs `design/ux/abode-screen.md` (L257, L286, L288, L363 `AC-AB-GP-03`, L364 `AC-AB-GP-04`) vs `design/gdd/great-projects.md` Rule 15 (L176).
  - **What's wrong:** `province-panel.md` emits `action_requested("start_great_project_work", [place_id, kind, work_mode])` with **3 positional arguments** (and routes Phase-2 own-ground Stage-1 commissioning through `start_great_project_work` when triggered from `ProvinceWindow`), while `abode-screen.md` emits `action_requested("start_great_project_work", [place_id, work_mode])` with **2 positional arguments** (omitting `kind`) and uses `action_requested("commission_own_great_project", [project_kind])` for Stage-1 own-ground commissioning. One `GameSession.run()` facade method cannot accept two incompatible positional signatures without breaking GDScript dispatch or tests.
  - **Recommended fix:** Standardize one canonical `GameSession` signature across both specs — e.g. `start_great_project_work(place_id, work_mode, kind = "")` (with `kind` required only when founding Stage 1 on an unbuilt site, or always passing `[place_id, kind, work_mode]` using `record.kind` on `AbodeScreen`) — and clearly define `commission_own_great_project(project_kind)` as the Phase-2 own-ground Stage-1 facade action (matching `great-projects.md` L176) used exclusively on `AbodeScreen` (or delegated identically from both screens). Update `AC-PP-GP-04` and `AC-AB-GP-04` to assert the exact shared signature.

- **[BLOCKING] B2 — Cross-Spec Dual-Surface Conflict on Phase-2 Own-Ground Monuments (`Away` Lock Bypass & Owner Patron/CP/Standing UI)**
  - **Where:** `design/ux/province-panel.md` (L252, L258–278, L286–301, L432–435) vs `design/ux/abode-screen.md` (L189, L192–193, L209, L226, L364 `AC-AB-GP-04`).
  - **What's wrong:** `abode-screen.md` (L189, L192–193, L209) strictly disables all own-ground Monument mutations (`[Commission Stage 1]`, `[Pledge]`, `[Start Next Stage]`, `[Start Refinement +R]`, `[Open Repair]`) whenever the player is **`Away`** from home (`here == false`: `"You are away: travel home to change it"`). Meanwhile, `province-panel.md` (L295–301) grants the Phase-2 own-ground owner (`gp_holder == "player:" + player.id`) full `[Commission Stage 1]`, `[Pledge]`, and `[Start Work]` actions in `ProvinceWindow` **with zero `here`/away check** (`GameQuery.province_great_projects` DTO at L432–435 does not even include a `here` boolean or `away` refusal reason), allowing players to bypass `AbodeScreen`'s Away lock remotely. Furthermore, `province-panel.md` L258–278 renders sect-patronage UI (`[Patron]` preset chip, `"Patron in: X LT"`, `"0 — non-member"` CP, and Standing gain) whenever `holder_id != ""` without excluding `holder_kind == "player"` (own personal ground where the player is the owner, not a sect patron).
  - **Recommended fix:** Establish ONE explicit dual-surface contract in both `province-panel.md` and `abode-screen.md`:
    - *Option A (Recommended — Single Authoritative Mutator):* When `holder_kind == "player"` (pre-sect Phase-2 own-ground monument), render the card in `ProvinceWindow` `P3 Works` read-only with an **`[Open Abode Monument ›]`** link jumping to `AbodeScreen` (`jump_to("monument")`), keeping all Phase-2 own-ground mutations, `Away` lock, Earth-discounted upkeep, and Grade-Drop Parity in `AbodeScreen`.
    - *Option B (Mirrored Actions):* Add `here: bool`, `away` lock, and `grade_drop_parity_active` banner to `GameQuery.province_great_projects` and `province-panel.md` L286–301 for `holder_kind == "player"`, and hide `[Patron]`/CP/Standing lines whenever `holder_kind == "player"`.

- **[BLOCKING] B3 — Cross-Spec Localization Key Namespace Divergence (`gp.*` vs `ui.gp.*`)**
  - **Where:** `design/ux/province-panel.md` (L530) vs `design/ux/abode-screen.md` (L327) (and `design/ux/hud.md` L573).
  - **What's wrong:** `province-panel.md` L530 puts shared Great Project enum/label keys under `gp.*` (`gp.state.*`, `gp.maintenance.*`, `gp.work.*`, `gp.access.*`, `gp.refusal.*`, `gp.kind.<key>.perk_name`, `gp.kind.<key>.perk_desc`), while `abode-screen.md` L327 puts the exact same shared domain concepts under `ui.gp.*` (`ui.gp.state.*`, `ui.gp.maint.*`, `ui.gp.mode.*`, `ui.gp.access.*`, `ui.gp.err.*`, `gp.kind.<key>.perk`). Under `ADR-0010` (single `.po`/`.mo` catalog + `[MISSING:...]` dev sentinels), divergent prefixes for shared enums will fail key lookups or duplicate translation entries.
  - **Recommended fix:** Standardize one canonical shared namespace across all three UX specs (e.g., `gp.kind.<key>.{name, name_han, stage.<n>, perk_name, perk_desc}`, `gp.state.*`, `gp.work.*`, `gp.maintenance.*`, `gp.access.*`, `gp.refusal.*`, `history.great_project_*`, with screen-only copy under `ui.province.gp.*`, `ui.abode.monument.*`, and `ui.hud.gp.*`).

- **[BLOCKING] B4 — Cross-Spec Chronicle / Alert Jump Routing Contradiction for Phase-2 Own-Ground Monuments**
  - **Where:** `design/ux/hud.md` (L128, L578, L789, L874, L877, L887, L1385 `AC-HUD-GP-05`), `design/ux/province-panel.md` (L43, L84, L394, L573 `AC-PP-GP-05`), and `design/ux/abode-screen.md` (L59, L245).
  - **What's wrong:** `hud.md` (L578, L789, L1385) and `province-panel.md` (L84, L394) specify that clicking **every** `great_project_*` Chronicle/News Log link, news banner, or Z1a alert opens **`ProvinceWindow` scrolled to `P3 Works`**. In contrast, `abode-screen.md` (L59, L245) specifies that clicking a Season Summary / Chronicle **own-ground** Great Project line (`stage done`, `unpaid X/4`, or `setback`) opens **`AbodeScreen` at `Monument` (`jump_to("monument")`)**.
  - **Recommended fix:** Harmonize the jump-routing rule in all three specs: route `great_project_*` Chronicle/Season Summary/Z1a alert jumps to **`AbodeScreen` (`jump_to("monument")`) when `holder_kind == "player"`** (player's Phase-2 own-ground monument), and to **`ProvinceWindow` (`P3 Works`, `focus_place_id`) for all sect-held and unheld landmarks** (matching B2 Option A). Update `hud.md` L578/L789/`AC-HUD-GP-05` and `province-panel.md` L84 accordingly.

- **[BLOCKING] B5 — `hud.md` Internal Typography Floor Contradiction (Retired `14/16 px` Hard Floor vs Art Bible §7.11 & Own `11–13 px` Great Project Pills) + Missing Elements 36–37 in Information Hierarchy**
  - **Where:** `design/ux/hud.md` (L733–738 Information Hierarchy; L827–828 Scaling rule; L916–922 Accessibility Text; L1089–1090 & L1260–1261 Acceptance Criteria).
  - **What's wrong:**
    1. *Typography self-contradiction & retired floor:* `hud.md` L827–828 (`"The text floors (16 px; 14 px for tooltip detail...)"`), L916 (`"The smallest text is 16 px at 1080p and 100 % scale, and 14 px for secondary lines..."`), and `[GdUnit]` ACs at L1089–1090 & L1260–1261 (`"effective font size ... is at least 16 screen pixels (tooltip detail 14)"`) contradict BOTH the 2026-12-01 user ruling retiring the hard floor (`design/art/art-bible.md` §7.11 L11–12 & L544; `design/accessibility-requirements.md` L89–90 & L228) AND `hud.md`'s own new Great Projects sentence immediately below at L918–920 (`"11–13 px at 1×, growing with UiScale"`). Automated GdUnit checks enforcing L1089/L1260 would immediately fail against L919.
    2. *Phase 3B Completeness gap:* `ux-review/SKILL.md` Phase 3B requires the `Information Hierarchy` table to assign a priority tier (`MUST KEEP / SHOULD KEEP / CAN HIDE / ALWAYS HIDE`) to **every** HUD element. Elements **36** (far-map landmark emblem) and **37** (near-map staged miniature & state pill) — plus the Great Project news banner — were added to Information Architecture, Element Specifications, and Visual Budget, but omitted from `Information Hierarchy` (L733–738).
  - **Recommended fix:** (1) Update `hud.md` L827–828, L916–918, L1089–1090, and L1260–1261 to replace the retired hard `14/16 px` floor with the 2026-12-01 committed rule (`design/art/art-bible.md` §7.11 recommended type scale `11–28 px`, body typically `14–16 px`, micro-labels/badges `11–13 px`, governed by `>= 4.5:1` contrast, visual legibility review at `1280×720`/`1920×1080`, and `75–150%` `UiScale` + automatic scaling above `1080p`); (2) Add elements **36** and **37** (and Great Project news banner) to `Information Hierarchy` (L733–738, e.g., `SHOULD KEEP` / `CAN HIDE` with `Places` panel and `ProvinceWindow` `P3 Works` named as fallback carriers).

- **[BLOCKING] B6 — `abode-screen.md` Raw OS Emoji `🔒` Violation of Pattern Library (`Look-only lock` / `GameWindow.lock_badge()`)**
  - **Where:** `design/ux/abode-screen.md` (L176, L189, L192–193, L209, L223, L226, L322, L364 `AC-AB-GP-04`).
  - **What's wrong:** `design/ux/interaction-patterns.md` (`Look-only lock`) and `design/ux/province-panel.md` (L286, L379, L572 `AC-PP-GP-04`, L587) explicitly forbid raw OS emoji `🔒` in built controls, mandating **`GameWindow.lock_badge()`** (carved rosewood `#2A1A12` pill + `#C9A25A` brass border + bone `#E8D9B5` `"Locked"` / theme symbol fallback). `abode-screen.md` instead specifies `disabled with 🔒 (LockBadge)` in 8 places, includes `🔒` in L322's rendered glyph list, and codifies `disable with 🔒 (LockBadge)` in `AC-AB-GP-04` (L364) — creating a direct Pattern Library and cross-spec AC contradiction.
  - **Recommended fix:** Replace all `🔒 (LockBadge)` references in `abode-screen.md` (L176, L189, L192–193, L209, L223, L226, L322, L364 `AC-AB-GP-04`) with themed **`LockBadge` (`GameWindow.lock_badge()`, rosewood `#2A1A12` + brass rim + theme lock glyph / `"Locked"`, zero raw OS emoji `🔒`)**.

---

#### Recommended Issues (`9` — advisory improvements)

- **[RECOMMENDED] R1 (`design/ux/hud.md` L577, L789, L955, L1384 `AC-HUD-GP-05`):** Name the exact Godot 4.7.1 GDScript enum constant **`AccessibilityServer.LIVE_POLITE`** (and warn against removed 4.6 `DisplayServer.AccessibilityLiveMode`, per `docs/engine-reference/godot/breaking-changes.md:21` and `ADR-0010`) instead of prose `"polite"` / `"polite tier"`.
- **[RECOMMENDED] R2 (`design/ux/abode-screen.md` L321, L340):** Retire the stale `"16 px body text floor (14 px tooltip detail)"` wording at L321 in favor of the 2026-12-01 `design/art/art-bible.md` §7.11 recommended type scale + `>= 4.5:1` contrast + `75–150%` `UiScale` phrasing used in `province-panel.md` L509.
- **[RECOMMENDED] R3 (`design/ux/hud.md` L538, L547, L1358 `AC-HUD-GP-02`):** Name the specific pure-peek `GameQuery` method for continent-wide Great Project map overlays (e.g., `GameQuery.map_great_projects(s) -> Array[Dictionary]`, sparse over `db.table("great_projects")` filtered by `MapKnowledge.knows_place`) rather than referring generically to `"pure-peek GameQuery"`.
- **[RECOMMENDED] R4 (`design/ux/province-panel.md` L130, L132):** Correct the illustrative `P3 Places` ASCII wireframe outsider fee for *Tử Điện Thành* (`tu_linh_dai_tran`, `fee_base = 15`, `O2` `×1.5`, `St 0`) from `900 LT` to **`675 LT`** (Core Formation `realm_fee_scale = 30`: `15 × 30 × 1.5 = 675`; `900 LT` corresponds to `fee_base = 20` on `thuong_hoi_quan`/`dan_lo`).
- **[RECOMMENDED] R5 (`design/ux/abode-screen.md` L50, L235, L351, L363):** Split `EscRouter` step 4 (`"Armed Confirm in place or open Inline chooser"`) into explicit ordered sub-steps — `4a. Disarm armed Confirm in place` → `4b. Collapse open Inline chooser` — matching `province-panel.md` L69–70 so pressing `Esc` on an armed confirm inside an inline stepper/picker peels exactly one layer without closing the stepper.
- **[RECOMMENDED] R6 (`design/ux/province-panel.md` L432–435 & `design/ux/abode-screen.md` L255):** Align shared Great Project record DTO field names across `GameQuery.province_great_projects` and `GameQuery.abode_great_project.record` (`max_stages` vs `stages_total`, `holder_id` vs `gp_holder`, `upkeep_breakdown` vs `upkeep_breakdown_steps`, `lever_breakdowns` vs `active_levers`, `perk_*` vs `signature_perk`, `candidate_kinds` vs `candidates`) so `GameQuery` uses one shared projection helper.
- **[RECOMMENDED] R7 (`design/ux/abode-screen.md` L13, L186, L224):** Add `Toggle` and `Button (Primary / Secondary / Destructive / Link)` to L13 `Patterns used` (since L186 uses an opt-in yearly access `Toggle` on `Tụ Linh Trận`), and mirror `province-panel.md` L322's explicit inline zero-debt auto-pause disclosure beneath that toggle so it is not hover-only.
- **[RECOMMENDED] R8 (`design/ux/province-panel.md` L82, L393, L400, L500 vs `design/ux/hud.md` L856, L862, L888):** Clarify explicitly in `province-panel.md` that `V` (keyboard) and `Y` (gamepad) open `ProvinceWindow` **only when map focus is on open land (no focused person, bubble, place, or far-map Great Project emblem)** so `V` on a person keeps person-verbs (`hud.md:856`) and Gamepad `Y` on a focused far-map emblem unambiguously opens its `TooltipLayer` card (`hud.md:888`).
- **[RECOMMENDED] R9 (Housekeeping staleness):**
  - Update `province-panel.md` L589–591 (OQ #3), which still lists `hud.md` and `abode-screen.md` Great Projects amendments as unwritten/out-of-scope.
  - Refresh stale base-HUD notes in `hud.md` L858 (`"Godot cannot detect an IME composing"`, superseded by `ADR-0010` `FEATURE_IME` guard) and L1421/L1424/L1498 (claiming Art Bible §1–4, Time & Turn GDD, and `interaction-patterns.md` do not yet exist).
  - Sync `.agents/docs/technical-preferences.md` `Input & Platform` from `.claude/docs/technical-preferences.md` (or add a `platform:` block to `project.yaml`) so Phase 2 config resolution does not hit `[TO BE CONFIGURED]` placeholders in `.agents/`.

---

### Per-Document Phase 3A / 3B Verdicts

#### 1. `design/ux/province-panel.md` — **NEEDS REVISION** (Phase 3A)
- **Checklist:** `3A` (from `> **Template**: UX Spec (Phase 3A)`)
- **Completeness:** `15/15` required sections present
- **Quality Issues:** `4` Blocking (`B1`, `B2`, `B3`, `B4`), `4` Recommended (`R4`, `R6`, `R8`, `R9`)
- **GDD Alignment:** `GAPS FOUND` — all Rules 1–15 formulas, states, Year-0 landmarks, F5 gates, and UI Requirements align closely with `great-projects.md`, except the cross-spec `start_great_project_work` signature clash (`B1`), Phase-2 own-ground `Away` lock & owner Patron/CP/Standing UI (`B2`), `loc.t` namespace (`B3`), and own-ground Chronicle jump routing (`B4`).
- **Accessibility:** `COMPLIANT` — matches committed Standard + Reduced Motion + AccessKit tier, adopts 2026-12-01 Art Bible §7.11 type scale + `>= 4.5:1` / `>= 3:1` contrast, `AccessibilityServer.LIVE_POLITE`/`LIVE_ASSERTIVE`, `== 1` OS queries, and themed `LockBadge` (zero raw OS emoji `🔒`).
- **Pattern Library:** `CONSISTENT` — all 22 cited patterns exist verbatim in `design/ux/interaction-patterns.md`; zero invented unnamed patterns.

#### 2. `design/ux/hud.md` — **NEEDS REVISION** (Phase 3B)
- **Checklist:** `3B` (from `> **Template**: HUD Design`)
- **Completeness:** `9/10` required sections complete — MISSING: Elements 36 & 37 (and Great Project banner) in `Information Hierarchy` (`B5`).
- **Quality Issues:** `2` Blocking (`B4`, `B5`), `3` Recommended (`R1`, `R3`, `R9`)
- **GDD Alignment:** `GAPS FOUND` — all 8/8 Year-0 landmarks, 35 `manifest.json` sprites, quiet far-map default (`+R` off far map), near-map fallback pill, non-colour state glyphs, Reduced Motion static stage art, and 7 `great_project_*` Chronicle hooks align with `great-projects.md` and `systems-index.md`, except the own-ground Chronicle/alert jump routing conflict (`B4`).
- **Accessibility:** `GAPS` — retired `14/16 px` hard floor at L827–828, L916, L1089–1090, and L1260–1261 self-contradicts L919 (`11–13 px` Great Project pills) and the 2026-12-01 Art Bible §7.11 / `accessibility-requirements.md` ruling (`B5`); `Control.accessibility_live` should name `AccessibilityServer.LIVE_POLITE` explicitly (`R1`).
- **Pattern Library:** `N/A — no pattern library checklist for this document type`

#### 3. `design/ux/abode-screen.md` — **NEEDS REVISION** (Phase 3A)
- **Checklist:** `3A` (from `> **Template**: UX Spec`)
- **Completeness:** `15/15` required sections present
- **Quality Issues:** `5` Blocking (`B1`, `B2`, `B3`, `B4`, `B6`), `4` Recommended (`R2`, `R5`, `R6`, `R7`)
- **GDD Alignment:** `GAPS FOUND` — Phase-2 Grade `≥ 4` + density `≥ 1.5` (or minor sect seat), `free_lvl = g + 2` / `ceil(I / 2)`, Earth-discounted F2 upkeep (`42`/`338` LT), Grade-Drop Parity, Move/Abandon Multi-warning merge, and `Tụ Linh Trận` Layer-1 yearly `× 1/(1 + 0.20(1+R))` (`×0.714`) cut match `great-projects.md` Rules 3, 9, 12 & `AC-GP-19`, blocked by cross-spec `start_great_project_work` signature mismatch (`B1`), dual-surface own-ground coordination with `province-panel.md` (`B2`), `ui.gp.*` vs `gp.*` namespace (`B3`), and Chronicle jump routing (`B4`).
- **Accessibility:** `GAPS` — specifies raw OS emoji `🔒` inside `LockBadge` / `AC-AB-GP-04` (`B6`) and retains retired `"16 px body text floor (14 px tooltip detail)"` wording at L321 (`R2`).
- **Pattern Library:** `INCONSISTENCIES FOUND` — raw OS emoji `🔒` contradicts `interaction-patterns.md` `Look-only lock` (`"zero raw OS emoji 🔒 in built controls"`) (`B6`); `Toggle` used at L186 without listing in `Patterns used` (`R7`).

---

### Review Content-Hash Receipts (Pre-Fix Snapshot)

Reviewed-Content-Hash: design/ux/province-panel.md 07d431783006506112785638e5d5f6232925f010
Reviewed-Content-Hash: design/ux/hud.md daef1f7ee122502cb1373db53188ccddeee249af
Reviewed-Content-Hash: design/ux/abode-screen.md c74ee5671f742e28f42d098b455e5e894bb3ac80
Reviewed-Content-Hash: design/gdd/great-projects.md 0d687a8dfcb863e68f43d9ee191063dae5f6d91b
Reviewed-Content-Hash: design/ux/interaction-patterns.md ca6ecb13beea20cdeab60118d7dd52feadaf36ab
Reviewed-Content-Hash: design/accessibility-requirements.md 760c951fbc093cff26c6c3bf5d1cd36b1ffa6fb7
Reviewed-Content-Hash: .agents/skills/ux-review/SKILL.md edbe4692555554b3c5fc031549783b7b4bf51495


---

## Round 2 — 2026-12-02 — Overall Verdict: APPROVED

- **Review mode:** `full` · **Workflow:** `standard` (resolved from `project.yaml` `modes.rigor: standard`)
- **Reviewer:** Independent `/ux-review` (Phase 2 + Phase 3A + Phase 3B + Cross-Spec Consistency Audit)
- **Platform Target (authoritative):** PC (Steam / Epic); Keyboard/Mouse primary, Gamepad Partial, Touch None (`.claude/docs/technical-preferences.md`; `project.yaml` has no `platform` block and `.agents/docs/technical-preferences.md` still holds placeholders — carried as an out-of-scope housekeeping note)
- **Committed Accessibility Tier:** Standard + Reduced Motion + AccessKit menu/panel screen-reader support + Tooltip Timing (`design/accessibility-requirements.md`, committed 2026-11-22; 2026-12-01 §7.11 type-scale ruling applied)
- **Player Journey Map:** `design/player-journey.md` not present (optional per Phase 2; context-arrival verified against GDDs and cross-spec entry/exit tables)
- **Blocking items:** `0` (`province-panel.md`: 0, `hud.md`: 0, `abode-screen.md`: 0)
- **Advisory / Recommended items:** `4` minor non-blocking notes (`A1`–`A4`, zero blockers, zero regressions)
- **Dimensions not assessed:** `0` (`Pattern Library` is `N/A` for `hud.md` per Phase 3B/Phase 4)
- **Prior verdict resolved:** Round 1 (`NEEDS REVISION`, `6` blocking / `9` recommended) — **`6/6` blocking items verified fixed; `9/9` in-spec recommended items verified addressed** (only the out-of-scope `.agents/docs/technical-preferences.md` placeholder sync remains outside the 3 UX specs)

### Summary Table

| Document | Checklist | Completeness | GDD Alignment | Accessibility | Pattern Library | Verdict | Primary Issue(s) |
|---|---|---|---|---|---|---|---|
| `design/ux/province-panel.md` | 3A (`Template: UX Spec (Phase 3A)`) | 15/15 | ALIGNED | COMPLIANT | CONSISTENT | **APPROVED** | None (1 minor advisory: shifted `hud.md` line citations at L72/L83/L94/L397) |
| `design/ux/hud.md` | 3B (`Template: HUD Design`) | 10/10 | ALIGNED | COMPLIANT | N/A — no pattern library checklist for this document type | **APPROVED** | None (1 minor advisory: 3 legacy pre-amendment OQ/knob notes at L994/L1450/L1501) |
| `design/ux/abode-screen.md` | 3A (`Template: UX Spec`) | 15/15 | ALIGNED | COMPLIANT | CONSISTENT | **APPROVED** | None (1 minor advisory: explicit code→key note `abode_requirements_not_met` → `gp.refusal.grade_or_density_low` + 2 shifted `interaction-patterns.md` line refs at L308/L324) |

### Round 1 Blocker Resolution Audit (`6/6` Verified Fixed)

| ID | Round 1 Blocker | Round 2 Verification | Status |
|---|---|---|---|
| **B1** | Cross-spec `start_great_project_work` (3-arg vs 2-arg) & `commission_own_great_project` signature clash | Standardized canonical 3-arg `start_great_project_work(place_id: String, work_mode: String, kind: String = "")` across `province-panel.md` (L60, L304, L472, L580 `AC-PP-GP-04`) and `abode-screen.md` (L262, L293, L370 `AC-AB-GP-04`), with `commission_own_great_project(project_kind: String)` exclusively scoped to Phase-2 own-ground Stage-1 founding on `AbodeScreen` (L262, L291, L369 `AC-AB-GP-03`, matching `great-projects.md` Rule 15 L176). | **RESOLVED** |
| **B2** | Dual-surface conflict on Phase-2 own-ground monuments (`Away` lock bypass & sect Patron/CP/St UI on own ground) | Option A Single Authoritative Mutator cleanly enforced in both specs: `province-panel.md` (L58–60, L97, L209, L230, L259–263, L266–267, L297–298, L370, L406, L424, L439, L471–473, L580 `AC-PP-GP-04(e)`) renders `holder_kind == "player"` strictly read-only, hides `[Patron]`/`Patron in`/CP/St/NPC pace/mutating buttons, and shows `[Open Abode Monument ›]` (`open_abode_monument_requested()`); `abode-screen.md` (L28, L62, L214, L250) owns all Phase-2 mutations, `Away` lock, Earth-discounted upkeep, and Grade-Drop Parity. | **RESOLVED** |
| **B3** | Cross-spec `loc.t` namespace divergence (`gp.*` vs `ui.gp.*`) | Byte-identical shared domain key list (`gp.kind.<key>.{name, name_han, stage.<n>, perk_name, perk_desc}`, `gp.state.*`, `gp.work.*`, `gp.maintenance.*`, `gp.access.*`, `gp.refusal.*`, `history.great_project_*`) verified across `province-panel.md:537`, `hud.md:573`, and `abode-screen.md:332`; screen-local chrome isolated under `ui.province.gp.*`, `ui.hud.gp.*`, and `ui.abode.monument.*`. Automated regex scan confirms `0` `ui.gp.*` occurrences across all 3 files. | **RESOLVED** |
| **B4** | Chronicle / Season Summary / News Banner / Z1a alert jump routing clash for `holder_kind == "player"` | Unified across all 3 specs (`province-panel.md` L43, L85, L398, L581 `AC-PP-GP-05(d)`; `hud.md` L128, L578, L789, L873–875, L878–881, L890–892, L1401–1404 `AC-HUD-GP-05`; `abode-screen.md` L61, L250): `holder_kind == "player"` opens `AbodeScreen` scrolled to `Monument` (`jump_to("monument")`), while all sect-held and unheld landmarks glide camera to `place_id` (`region_zoom_px`) and open `ProvinceWindow` scrolled to `P3 Works` (`focus_place_id`). | **RESOLVED** |
| **B5** | `hud.md` retired `14/16 px` hard floor self-contradiction + missing Elements 36–37 in `Information Hierarchy` | Replaced retired hard floor cleanly with 2026-12-01 Art Bible §7.11 recommended type scale (`11–28 px`, body `14–16 px`, micro-labels/badges `11–13 px`) + `>= 4.5:1` contrast + `75–150%` `UiScale` across `hud.md` L827, L921–929, L1097–1101, and L1271–1274 (zero AC self-contradictions); added Elements 36 & 37 (`SHOULD KEEP`) and Great Project news banner (`CAN HIDE`) with explicit fallbacks to `Information Hierarchy` (L736–737), achieving `10/10` Phase 3B completeness. | **RESOLVED** |
| **B6** | `abode-screen.md` raw OS lock emoji `🔒` violating `interaction-patterns.md` `Look-only lock` & `AC-PP-GP-04` | Automated scan confirms `0` occurrences of U+1F512 (`🔒`) in `abode-screen.md` (and `0` in `hud.md`; `province-panel.md`'s 4 occurrences are explicit prohibitions). All 9 lock references in `abode-screen.md` (L181, L194, L197, L198, L214, L228, L231, L327, L370 `AC-AB-GP-04`) now mandate themed `LockBadge` (`GameWindow.lock_badge()`, rosewood `#2A1A12` + brass `#C9A25A` + bone `#E8D9B5` theme glyph / `"Locked"`, zero raw OS lock emoji). | **RESOLVED** |

### Round 1 Recommended Items Verification (`R1`–`R9`)

- **R1 (`hud.md` `AccessibilityServer.LIVE_POLITE`):** Verified fixed at L577, L789, L962, and L1400 (`AC-HUD-GP-05`), all explicitly naming `AccessibilityServer.LIVE_POLITE` and warning against removed Godot 4.6 `DisplayServer.AccessibilityLiveMode`.
- **R2 (`abode-screen.md` retired `16 px` floor):** Verified fixed at L326 and L346 (adopts 2026-12-01 Art Bible §7.11 type scale + `>= 4.5:1` contrast + `75–150%` `UiScale`).
- **R3 (`hud.md` pure-peek query name):** Verified fixed at L538, L547, and L1372 (`AC-HUD-GP-02`), naming `GameQuery.map_great_projects(s) -> Array[Dictionary]` (sparse over `db.table("great_projects")`, filtered by `MapKnowledge.knows_place`).
- **R4 (`province-panel.md` `675 LT` wireframe fee):** Verified fixed at L132 and L134 (`675 LT` for `tu_linh_dai_tran` `15 × 30 × 1.5`).
- **R5 (`abode-screen.md` `4a`/`4b` `EscRouter`):** Verified fixed at L51–52, L240, L357, and L369 (`AC-AB-GP-03`), matching `province-panel.md` L70–71.
- **R6 (Shared DTO field names across `province-panel.md` & `abode-screen.md`):** Verified 33/33 shared keys (`max_stages`, `holder_id`, `holder_kind`, `upkeep_breakdown`, `lever_breakdowns`, `perk_name`, `perk_desc`, `perk_breakdown`, `candidate_kinds`, etc.) align 100% between `province-panel.md` L436–440 and `abode-screen.md` L259–260.
- **R7 (`abode-screen.md` `Toggle` + `Button` in `Patterns used` & inline auto-pause disclosure):** Verified fixed at L13 (`Toggle`, `Button (Primary / Secondary / Destructive / Link)`), L102–103 (wireframe), L191, L229, and L371 (`AC-AB-GP-05`).
- **R8 (`province-panel.md` `V`/Gamepad `Y` open-land guard):** Verified fixed at L83, L397, L504, and L506 (explicitly guards open land only; `V` on focused person keeps person-verbs and Gamepad `Y` on focused entity/emblem opens locked `TooltipLayer`).
- **R9 (Housekeeping staleness):** Verified fixed inside all 3 UX specs (`province-panel.md` L597–599 OQ #3 synced; `hud.md` L857–858 `ADR-0010` `FEATURE_IME` guard, L1439 Art Bible resolved, L1442 Time & Turn GDD resolved, L1513 Pattern Library resolved). Out-of-scope repo file `.agents/docs/technical-preferences.md` still retains `[TO BE CONFIGURED]` placeholders (tracked below as `A4`).

---

### Remaining Advisory Notes (`4` — non-blocking, zero handoff blockers)

- **[ADVISORY] A1 (`design/ux/province-panel.md` L72, L83, L94, L397):** Four line-number citations into `hud.md` shifted slightly during Round 1's `hud.md` edits (`hud.md:856` → `hud.md:855` for `V` person-verbs; `hud.md:888` → `hud.md:893` for Gamepad `Y` tooltip; `hud.md:850–853` → `hud.md:851` / `L914–915` for Esc close & focus return). Safe to refresh on next touch.
- **[ADVISORY] A2 (`design/ux/hud.md` L994, L1450, L1501):** Three pre-amendment base-HUD notes remain slightly dated (`ui_hud.json; not yet created` at L994; `"waits on the mood board and the art bible"` at L1450; `"font ... is still to choose"` at L1501). Outside Great Projects scope; safe to clean up during Phase D or next HUD touch.
- **[ADVISORY] A3 (`design/ux/abode-screen.md` L308, L324, L368, L370):** `AC-AB-GP-02` (L368) names backend refusal reason `abode_requirements_not_met` while `AC-AB-GP-04` (L370) names loc key `gp.refusal.grade_or_density_low` — clear 1-to-1 mapping in context (document the backend-reason→loc-key mapping table in implementation); two pre-existing `interaction-patterns.md` line citations at L308/L324 (`:285`, `:556-557`) also predate the 2026-11-30 Pattern Library expansion.
- **[ADVISORY] A4 (Repo housekeeping outside UX specs — `.agents/docs/technical-preferences.md` / `project.yaml`):** Sync `.agents/docs/technical-preferences.md` `## Input & Platform` from `.claude/docs/technical-preferences.md` (or add a `platform:` block to `project.yaml`) so future `/ux-review` Phase 2 lookups do not encounter `[TO BE CONFIGURED]` placeholders in `.agents/`.

---

### Per-Document Phase 3A / 3B Verdicts

#### 1. `design/ux/province-panel.md` — **APPROVED** (Phase 3A)
- **Checklist:** `3A` (from `> **Template**: UX Spec (Phase 3A)`)
- **Completeness:** `15/15` required sections present
- **Quality Issues:** `0` Blocking, `1` Advisory (`A1`)
- **GDD Alignment:** `ALIGNED` — 100% aligned with `great-projects.md` Rules 1–15, F1–F6, UI/Visual/Audio Requirements, `provinces.md`, `hud.md`, and `abode-screen.md`.
- **Accessibility:** `COMPLIANT` — Standard + Reduced Motion + AccessKit, Art Bible §7.11 type scale + `>= 4.5:1` / `>= 3:1` contrast, `AccessibilityServer.LIVE_POLITE`/`LIVE_ASSERTIVE`, `== 1` OS queries, themed `LockBadge` (zero raw OS emoji `🔒`).
- **Pattern Library:** `CONSISTENT` — all 22 cited patterns exist verbatim in `design/ux/interaction-patterns.md`.
- **Handoff:** Ready for `/team-ui` Phase 2 (Visual Design) & Phase D implementation epics.

#### 2. `design/ux/hud.md` — **APPROVED** (Phase 3B)
- **Checklist:** `3B` (from `> **Template**: HUD Design`)
- **Completeness:** `10/10` required sections complete (Elements 36–37 & Great Project news banner added to `Information Hierarchy`)
- **Quality Issues:** `0` Blocking, `1` Advisory (`A2`)
- **GDD Alignment:** `ALIGNED` — all 8/8 Year-0 landmarks, 35 `manifest.json` sprites, quiet far-map default, near-map fallback pill, non-colour state glyphs, Reduced Motion static art, `GameQuery.map_great_projects(s)`, 7 `great_project_*` Chronicle hooks, `gp.*`/`ui.hud.gp.*` namespaces, and `holder_kind` jump routing align cleanly with `great-projects.md` and `systems-index.md`.
- **Accessibility:** `COMPLIANT` — Art Bible §7.11 type scale + `>= 4.5:1` contrast + `75–150%` `UiScale` (zero retired-floor contradictions), `AccessibilityServer.LIVE_POLITE` explicit, non-colour cues, Reduced Motion static art, `Places` panel text parity.
- **Pattern Library:** `N/A — no pattern library checklist for this document type`
- **Handoff:** Ready for `/team-ui` Phase 2 (Visual Design) & Phase D implementation epics.

#### 3. `design/ux/abode-screen.md` — **APPROVED** (Phase 3A)
- **Checklist:** `3A` (from `> **Template**: UX Spec`)
- **Completeness:** `15/15` required sections present
- **Quality Issues:** `0` Blocking, `1` Advisory (`A3`)
- **GDD Alignment:** `ALIGNED` — Phase-2 own-ground slot (Option A single authoritative mutator for `holder_kind == "player"`), Grade `≥ 4` + density `≥ 1.5` (or founded minor sect seat), `commission_own_great_project(project_kind)` + canonical 3-arg `start_great_project_work(place_id, work_mode, kind = "")`, Earth-discounted F2 upkeep (`42`/`338` LT), Grade-Drop Parity, Move/Abandon multi-warning merge, `Tụ Linh Trận` Layer-1 yearly `× 1/(1 + 0.20(1+R))` (`×0.714`) cut + inline auto-pause disclosure, and canonical `gp.*`/`ui.abode.monument.*` namespaces align cleanly with `great-projects.md`, `cave-abode.md`, `province-panel.md`, and `hud.md`.
- **Accessibility:** `COMPLIANT` — Standard + Reduced Motion + AccessKit, Art Bible §7.11 type scale + `>= 4.5:1` / `>= 3:1` contrast, `AccessibilityServer.LIVE_POLITE`/`LIVE_ASSERTIVE`, `== 1` OS queries, decorative Hero, themed `LockBadge` (`GameWindow.lock_badge()`, zero raw OS emoji `🔒`).
- **Pattern Library:** `CONSISTENT` — all 19 cited patterns (including `Toggle` and `Button`) exist verbatim in `design/ux/interaction-patterns.md`; zero `Look-only lock` contradictions.
- **Handoff:** Ready for `/team-ui` Phase 2 (Visual Design) & Phase D implementation epics.

---

### Review Content-Hash Receipts (Round 2 Approved Snapshot)

Reviewed-Content-Hash: design/ux/province-panel.md 7de949999dbfd9cff063222e40aa9367967e228b
Reviewed-Content-Hash: design/ux/hud.md 03c3a899cf2cc0322b7569605e89c0251952a03a
Reviewed-Content-Hash: design/ux/abode-screen.md 66e6b709d63252c2ea3a74e240aeec9b10676731
Reviewed-Content-Hash: design/gdd/great-projects.md 0d687a8dfcb863e68f43d9ee191063dae5f6d91b
Reviewed-Content-Hash: design/ux/interaction-patterns.md ca6ecb13beea20cdeab60118d7dd52feadaf36ab
Reviewed-Content-Hash: design/accessibility-requirements.md 760c951fbc093cff26c6c3bf5d1cd36b1ffa6fb7
Reviewed-Content-Hash: .agents/skills/ux-review/SKILL.md edbe4692555554b3c5fc031549783b7b4bf51495
