# Approved Post-Sprint-1 Buildcraft Triage Plan (`86 / 86` Resolved)

**Status:** LOCKED (User approved all Studio recommendations + 2-vs-1 Studio Majority on all 5 split votes)  
**Source Cards:** `design/builds/cast-reviews/v2/FINAL-TRIAGE-DECISION-CARDS.md` (`86` cards across Batches A–E)

## Summary Totals (`86 / 86`)
- **Approved Build-Enablers:** `68` (`44` Pack 1 Data-Only + `16` Pack 2 Engine-Hook + `8` Pack 3 Tier 4 UI/HUD)
- **Unanimous Merges Absorbed:** `2` (`B5 -> B14`, `C12 -> C11`)
- **Deferred (`12`):** `A16, B8, B11, C15, C22, D6, D7, D13, E2, E3, E11, E13`
- **Cut (`4`):** `C1, C18, C19, C20`

## Split Votes Resolved (2-vs-1 Studio Majority)
- **`A12` = YES** — Light/Oath Sanctuary Ward (Data-Only)
- **`A14` = YES** — Thính Vũ Thunder Ward (Data-Only; **hard guardrail: NO `Glass Meridians` downside bypass!**)
- **`C16` = YES** — Untaught Variant-Root Surge Keystone (shares `stat_and_stack_inherit`)
- **`D2` = YES** — Heroine Signature Relic Wave 2 (completes ALL `22/22` Heroines, Data-Only)
- **`E2` = DEFER** — Non-Lethal/Outlast Win Modes (60m Med C++; `C8` bridges Sprint 2)

---

## Execution Queue (4 Clean Sprints)

### 1. Sprint 2 — Pack 1: Data-Only JSON Pack (`44` items, ZERO C++)
- [ ] **2A — Wards, Beasts, Blank Relics & Last 2 P0s (`19` items):**
  - [ ] `A1–A15` (15 Wards & Reserve Arts; `A14` with NO `Glass Meridians` downside bypass)
  - [ ] `D3` (10 Missing Spirit Beasts)
  - [ ] `D4` (27 Blank Named Relics + `7790`)
  - [ ] `E4` (`bind-the-flame` Wall/Fuse — kills last 2 live `P0 ENGINE_SYSTEM_GAP`s)
  - [ ] `E6` (44 false-clean mods)
- [ ] **2B — Active Arts, Keystones & Artisan Bases (`19` items):**
  - [ ] `B1–B4, B6–B7, B9–B10, B12–B18` (15 Active Art suites incl. `B5 -> B14` absorbed)
  - [ ] `C3` (`crit: -999`, NEVER `crit_cap_to: 0`)
  - [ ] `C6`
  - [ ] `C8` (bridges `E2` for Sprint 2)
  - [ ] `D9` (Humble Artisan Weapon Bases)
- [ ] **2C — All 22/22 Heroine Relics, Sect De-Cloning Sets & Combat Pills (`6` items):**
  - [ ] `D1 + D2` (22/22 Heroine Signature Relics)
  - [ ] `D10–D12` (`la_trung_tin` + Thiên Xu / Lạc Hà / Thính Vũ / Phượng Minh / Musical sets)
  - [ ] `D14` (Bespoke Combat Pills & Poultices)

### 2. Sprint 3 — Pack 2: Engine-Hook Pack (`16` items on `8` deduplicated Small C++ hooks)
- **8 Deduplicated Small C++ Hooks:**
  1. `compile_counts_and_life_bridge`
  2. `stat_and_stack_inherit`
  3. `overcap_and_flood_pool` (**strip infinite-duration retention from `E1`!**)
  4. `multi_stance_policy`
  5. `incomplete_set_count`
  6. `counter_reset_guard`
  7. `damage_stagger`
  8. `trigger_can_crit`
- **16 Items:**
  - [ ] `E1`, `E5`
  - [ ] `C2, C4, C5, C7, C9, C10, C11 (incl. C12), C13, C14, C16, C17, C21`
  - [ ] `D5`, `D8` (strict opt-in unique-slot gating)

### 3. Sprint 4 — Path B: Unified NPC `BUILD_AUTHOR_BUG` Cleanup Pass
- [ ] Fix remaining `512` `P0` author bugs across `world_history.json` in one single pass using the complete Sprint 2 + 3 toolkit
- [ ] Re-sim `cast_ratings.json` & re-export Compendium

### 4. Sprint 5 — Pack 3 / Path C: Tier 4 In-Game Godot UI/HUD (`8` items)
- [ ] Pre-Flight Sheet (`E7–E10`)
- [ ] Live Combat HUD (`E12, E14–E16`)
- [ ] Headless screenshot QA
