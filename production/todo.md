# To do (as of 2026-12-02)

The working list. Tick items off or delete them; newest decisions go in `production/session-logs/decision-log.md`.
Sources: `production/session-state/active.md`, `design/gdd/systems-index.md`,
`production/qa/evidence/world-depth-stage11/stage11-balance-and-review.md`,
`production/gate-checks/gate-systems-design-2026-11-15.md`.

## 1. Waiting on you (decisions only you can make)

- [x] **Tree Effects engine choices**: accepted 2026-11-21 at `65ec2bca` (`production/session-logs/decision-log.md`;
      `design/dao-do/tree-effects-engine.md`). Both fight engines run on them now; only the 4 out-of-fight tree
      Effects remain Pending non-combat hosts (tracked under Section 6 Phase C).
- [x] **Đạo Đồ content review**: approved 2026-11-28 (`design/dao-do/content-decisions.md` #1–35, 7,289 Dao marks on live
      v5 export).
- [x] **Đạo Đồ node icons**: committed (`10f7509f`). Polish deferred to release (user 2026-11-20), listed in art
      bible 7.9 "Deferred to release": brightness, crafts vs fortune, F8 fight icons, per-icon pass, engine wiring.
- [x] **Map / art style**: decided 2026-11-22 — carved hardwood & brass illustrated windows + painted far paper
      campaign map + painted near diorama terrain, installed across the Godot UI.
- [x] **Small tree & modifier calls**:
  - [x] Metal holds 6 of the 200 breakthrough notables (Wood 49): kept sparse on purpose (2026-11-28,
        `content-decisions.md` #35 — Metal is the combat/refining land and travels or uses pills for breakthroughs).
  - [x] 38 scoped tree lines applying to every hit (`33 × linh_luc_on_hit_pct`, `5 × leech_linh_luc_pct`): ruled
        "keep them broad" on 2026-11-21 (`production/session-logs/decision-log.md`).
  - [x] 2 remaining non-Darkness unscoped modifier lines in `depth_gap.py`: `red-debt-rite` rescoped to
        `attack_pct 10 [bleed]` and `lone-branch-sword` unscoped to `pierce_pct 4 []` (2026-11-28).
- [x] **Power Rankings calibration (Track 1 complete, `31cd736e`)**: refreshed `combat_reference_fighters.json` &
      `t6` mirrors to `POST_DAO_DO_TYPICAL`, recalibrated `combat_rankings.json` (`data_version 6c829cf0107774f4`,
      `k_max = 256`, 0 saturation errors across 2,560 rung gaps, 0/2 Hóa Thần & 0/27 Nguyên Anh clipping), precomputed
      `assets/data/cast_ratings.json` via `tools/design/ranking/export_cast_ratings.gd` (1,748 living cast + 21 beasts
      = 1,769 entries), wired `RatingService` digest validation & Rule 16 fallback, and synced
      `design/gdd/power-rankings.md` & `docs/data-schemas.md`.

## 2. GDD sync

- [x] **Đạo Đồ GDD (`design/gdd/dao-do.md`)**: rewrote Known gaps for the shipped v5 map loader (`dao_do_map.json`,
      `DaoDoTree.load_map()`, 55 tree Effects, optimized NPC allocator, `DaoDoScreen` UI), synced stale tool/file
      references, and added frozen v5 map measurements alongside `AC-KMD-60` (`84bc1692`, 2026-11-28).
- [x] **Reconciled ACs**: Realms `AC-CG-19`, `AC-CG-25`, `AC-CG-68` synced to the live Đạo Đồ breakthrough curve &
      `cultivation_rules.gd` pill floor; Character Stats `AC-CS-56` & rule 14 reconciled against the v5 tree's 158
      filled (131 post-#34 small/notable + 1 keystone `Sun That Never Sets`) `lifespan_pct` lines (`84bc1692`,
      2026-11-28).
- [x] **Realms Open Question 23 (`design/gdd/canh-gioi.md`)**: recorded both the v5 loader baseline (`77 / 73 / 37 / 20 %`)
      and Stage 11B re-validation under land roll + Traits v2 (`70% / 72% / 28% / 19%`, confirming no Realms retune
      needed; `84bc1692`, 2026-11-28).
- [x] **`design/gdd/game-concept.md`**: synced from the old one-province LLM loop to the shipped fixed-continent
      non-LLM authored engine, Đạo Đồ v5, and Godot HUD & illustrated UI while preserving all 5 pillars (`84bc1692`,
      2026-11-28).
- [x] **`design/gdd/systems-index.md`**: synced system statuses, Overview, Progress Tracker and Next Steps to the
      shipped 2026-11-28 codebase (`84bc1692` + post-Track 1 wrap-up).
- [x] **Darkness (`am`) combat GDD sync (`design/gdd/effects.md`, `design/gdd/combat-damage-types.md`)**: synced for
      `Shadow Veil` + `Shadow Erosion` stacks (`3941106f`, 2026-11-28).
- [x] **Power Rankings GDD (`design/gdd/power-rankings.md`)**: synced Core Rule 16a, `AC-PR-58/59`, and
      `docs/data-schemas.md` alongside post-Đạo-Đồ `combat_reference_fighters.json` & 1,769-entry offline
      `cast_ratings.json` precompute (`31cd736e`, 2026-11-28).

## 3. Still to design (your plan: all GDDs first, then one review pass)

- [x] `#46` NPC Relationships (Approved 2026-11-21 & implemented).
- [x] `#12` Codex & Karmic Carryover (Approved 2026-11-21 & implemented, `5804f812`).
- [x] World Generation authoring: shipped in World Depth Stage 8 (`bfc48f75`, `world_history.json`: 50 active / 11
      fallen sects, 56 depth owners, 1,909 authored people, 965 events, 2,054 ties, 21 beasts).
- [x] **Core/plumbing reverse-doc + full `/design-review` GDDs (`#1–5`, `#33`, `#36`):** all 7 `APPROVED` (2026-11-28/29;
      R3/R4 `full` review, `0` blocking items — `data-driven-config.md`, `deterministic-sim-core.md`,
      `world-database.md`, `time-and-turn.md`, `save-load.md`, `balance-harness.md`, `debug-terminal.md`). See
      `production/session-logs/decision-log.md` for the 36 `INTENT UNKNOWN` OQs awaiting author ratification and each
      GDD's Follow-Up Work (plus `decision-log.md`) for surfaced P0/P1 shipped code defects & ADR gaps.
- [x] **Craft redesign GDDs (`#16`, `#18`):** `#16` Artifact Refining (`design/gdd/artifact-refining.md`, R4 `full`, `0` blocking, 1 non-blocking OQ #4 rec, 20/20 ACs PASS) & `#18` Talismans (`design/gdd/talismans.md`, R5 `lean`, `0` blocking, `0` recommended, 19/19 ACs PASS) `APPROVED` 2026-11-29.
- [x] **Companion & Market GDDs (`#19`, `#20`):** `#19` Spirit Beasts & Spirit Insects (`design/gdd/spirit-beasts.md`, R5 `full` `APPROVED` 2026-11-29, `0B / 6R / 11N`, `28/28` ACs PASS, UX flag `design/ux/beasts-window.md`) & `#20` Market & Spirit Stone Economy (`design/gdd/market.md`, reverse-doc + half-redesign, R6 `full` `APPROVED` 2026-11-29, `0B / 0R / 7N`, `30/30` ACs PASS, UX flag `design/ux/market-window.md`), pending commit.
- [x] **`#24` NPC Build Generation (`design/gdd/npc-builds.md`):** Hybrid Reverse-Doc + Targeted Redesign (Part A `d154b047` baseline + Part B Phases B1–B4, `R1 -> Fix -> R2` `full` `/design-review` `APPROVED` 2026-11-29 with Locked Author Ruling A1 Option A & `0` blocking items, review log `design/gdd/reviews/npc-builds-review-log.md` hashed).
- [x] **`#11` Progression Edges (`design/gdd/progression-edges.md`):** Hybrid Reverse-Doc + Targeted Redesign (Part A `e609396a` baseline + Part B Phases B1–B3, Q1–Q4 rulings, `PE-B01..PE-B07`, `R1 -> Fix -> R2` `full` `/design-review` `APPROVED` 2026-11-29 with `0` blocking items, UX flag `design/ux/birth-creation.md`, review log `design/gdd/reviews/progression-edges-review-log.md` hashed).
- [x] **`#32` Achievements (`design/gdd/achievements.md`):** Hybrid Reverse-Doc + Targeted Redesign (Part A `e05ec249` baseline + Part B Phases B1–B3, Q1–Q2 rulings, `AC-B01..AC-B09`, retiring `design/quick-specs/phu-luc-linh-thu-thanh-tuu.md`, `R1 -> Fix -> R2` `full` `/design-review` `APPROVED` 2026-11-29 with Locked Author Ruling A2 Option A & `0` blocking items, UX flag `design/ux/codex-achievements-book.md`, review log `design/gdd/reviews/achievements-review-log.md` hashed).
- [x] **`#35` Guidance Layer (`design/gdd/guidance-layer.md`):** Hybrid Reverse-Doc + Targeted Redesign (Part A `e05ec249` baseline + Part B Phases B1–B4, Q3–Q4 rulings, `GL-B01..GL-B09`, closing `combat.md` OQ `#7`, `formations.md` OQ `#8`, `debug-terminal.md` OQ `#2`, queuing `game-concept.md:276` onboarding amendment, `R1 -> Fix -> R2` `full` `/design-review` `APPROVED` 2026-11-29 with Locked Author Ruling A3 Option A & `0` blocking items, review log `design/gdd/reviews/guidance-layer-review-log.md` hashed).
- [x] **`#34` Localization & Hán-Việt Glossary (`design/gdd/localization.md`):** Greenfield + Baseline-Grounded at `83a50f64` (`R1 -> Fix -> R2` `full` `/design-review` `APPROVED` 2026-11-29 with Locked Author Ruling A4 Option A & `0` blocking items, review log `design/gdd/reviews/localization-review-log.md` hashed, pending Required ADR `#9` / `ADR-0010` & commit; closes `world-database.md` OQ `#6` Option B, `data-driven-config.md` OQ `#4` display helpers, `save-load.md` `AC-SL-03b`/`22` `TextNorm`, and `hud.md:875`/`person.md:477` `+40%` expansion budget; **all 5 Phase B GDDs now `APPROVED`! `0` remaining built or Alpha systems without full GDDs**).
- [x] **Author ratification of the 36 `INTENT UNKNOWN` OQs across `#1–5`, `#33`, `#36` & P0/P1 triage:** all 36 ratified 2026-11-29 (`production/session-logs/decision-log.md`); P0 fixes + Required ADRs `#1`/`#5`/`ADR-0010` + `ADR-0002/5/6/7/8` amendments scheduled as **Phase C Milestone 0**.
- [x] **Group-2 backfill, independent 5-GDD `/design-review` loop & serial post-barrier sync:** 43 GDDs across 6 parallel lanes, 5/5 independent `R1 -> Fix -> R2` `/design-review` passes (`#24`, `#11`, `#32`, `#35`, `#34` all `APPROVED` 2026-11-29, `0` blockers remaining, review logs hashed), and serial post-barrier sync (`entities.yaml` [671 entries, 0 errors], `systems-index.md`, companion stamps) complete 2026-11-29; ready for final `/consistency-check` + `/review-all-gdds` + `/gate-check`.
- [x] **One review pass over all GDDs (`/review-all-gdds` Round 1 + Round 2 complete; `c89b0b2b`, 0 blockers):** `design/gdd/gdd-cross-review-2026-11-29.md` (`47/47` GDDs, **0 blockers** across Round 1 [`44d95183`, 28/28 R1 blockers] and Round 2 [`c89b0b2b`, 5/5 ripple blockers `R2-1..R2-5` + `W-R2-1..5`], **Verdict: CONCERNS**; `entities.yaml` [`674` entries, `0` errors]; Phase C Milestone 0 & pre-implementation warnings tracked).
- [x] **Final re-verification & Systems Design gate (`/consistency-check` PASS + `/gate-check` complete, 2026-11-29):** `production/gate-checks/gate-technical-setup-2026-11-29.md` (`Systems Design -> Technical Setup`, **Verdict: CONCERNS**, `0` blockers; user accepted all 4 tracked risks on 2026-11-29 to advance to **Technical Setup**).

## 4. Build items (shipped & remaining)

- [x] **Game UI in Godot (`#37`)**: map-centric HUD, carved hardwood & brass illustrated windows (`CharacterWindow`
      with C3 talent grades & live `Interact` tab, `SectWindow`, `ProvinceWindow`, `InventoryWindow`, `QuestsWindow`,
      `RankingsWindow`, `RelationshipsWindow`, `NewsWindow`, `CodexWindow`, `WikiWindow`, `GameMenu`), full-screen
      `DaoDoScreen`, `AbodeScreen`, `TribulationScreen`, `SuccessionScreen`, and B2 fight screen.
- [x] **Fixed continent (`#25` Travel & Map, `#27` World Gen, `#48` Provinces)**: `world_continent.json` (705
      provinces, painted far/near map), `world_history.json` (56 depth owners, 1,909 people, 965 events, 2,054 ties, 21
      beasts, `bfc48f75`), province land-roll births & F20/F21 sect admission (`c75beac2`).
- [x] **Sects (`#26`), Regional Economy & Trade (`#43`), Trade Goods (`#45`), Cave Abode (`#47`), NPC Relationships (`#46`)**.
- [x] **Event Engine (`#23`, `facc5a41`), Template Quests (`#31`, `facc5a41`), NPC Interaction & Dialogue (`#30`,
      `86fac3cd`), NPC Traits v2 (`#42`, `c5e2ecec`)**.
- [x] **Heavenly Tribulation (`#22`, `5804f812`, default-on playthrough toggle in `GameMenu` `3941106f`) & Codex / Karmic Carryover
      (`#12`, `5804f812`)**.
- [x] **Sect war attrition retune** (Track 2 W1-A, `3941106f`, 2026-11-28): `sects_members.json` + `sect_politics.gd`
      weariness knobs; 3-seed 50y probe (`production/qa/evidence/sect-war-retune/probe-50y-seeds.txt`) passed all 6
      acceptance bands.
- [x] **Combat & Formations quick wins** (Track 2 W1-B/W1-C, `3941106f`, 2026-11-28): real-fight-only
      `save_fight_meters` writeback, `diagram_always` (`mf-carried-array` / `Diagrams`), and `curse_reflect`
      (`A Fair Copy`, `thien_xu`, `t34_curse_reflect_exact`).
- [x] **Darkness (`am`) element stacks** (Track 3, `3941106f`, 2026-11-28): `Shadow Veil` buff + `Shadow Erosion`
      debuff (`equalfit --dark` `+0.000`), `The Banner Is Raised` + all 9 `attack_pct [am]` lines wired,
      `t35_darkness_erosion_exact` parity green.
- [x] **Power Rankings offline precompute** (Track 1, `31cd736e`, 2026-11-28): `POST_DAO_DO_TYPICAL`
      `combat_reference_fighters.json` & `t6` mirrors, `combat_rankings.json` recalibration (`data_version
      6c829cf0107774f4`, `k_max = 256`, 0 saturation errors across 2,560 rung gaps, 0/2 Hóa Thần & 0/27 Nguyên Anh
      clipping), offline `export_cast_ratings.gd` -> `assets/data/cast_ratings.json` (1,748 living cast + 21 beasts =
      1,769 entries), `RatingService` digest validation & Rule 16 fallback, and `design/gdd/power-rankings.md` /
      `docs/data-schemas.md` sync.
- [x] **Track 4 GDD sync** (`84bc1692`, 2026-11-28): `dao-do.md`, `canh-gioi.md`, `character-stats.md`,
      `systems-index.md`, `game-concept.md`, and `production/todo.md`.
- [x] **M3 in-repo systems (`#34` Localization & `#39` The Way Alpha — `10/10` Done, 100% COMPLETE 2026-12-02):** `m3-localization` (`6/6` Done, `817c2ba04`) & `m3-the-way-alpha` (`4/4` Done, `ae49508fb`). Remaining: `#38` Audio (`m3-audio-integration`, decoupled M3b external handoff).
- [x] **M1 craft & market UX specs (`#16`, `#18`, `#19`, `#20`)**: `design/ux/refining-window.md`, `design/ux/talisman-screen.md`, `design/ux/beasts-window.md`, and `design/ux/market-window.md` authored & Round 1 + Round 2 `/ux-review` `APPROVED` (`aec78613`, `4/4 APPROVED`, `0` blockers).
- [x] **Approved craft, companion & market builds (`#16`, `#18`, `#19`, `#20`)**: full M1 implementation (`35/35 Done`, 100% COMPLETE 2026-12-01) — `#16` Artifact Refining (`8/8`), `#18` Talismans (`8/8`), `#19` Spirit Beasts & Spirit Insects (`9/9`), and `#20` Two-Tier Market, Periodic Auctions & Locked Ruling A3 Macro Sink Calibration (`10/10`, `4effd8930`).
- [ ] **Deferred combat records**: 31 multi-fighter / ally-counting records remain parked in
      `design/world/depth/builds/postponed-2026-11-26.json` until multi-fighter combat is built.
- [ ] **Art backlog (parallel art session — do not touch here)**: 21 Spirit Beast portraits remaining (rendered cleanly
      with `PlaceholderArt`); the 80 v2 trait medallions + full OpenAI icon set & 63 sect silhouettes merged to `main`
      in `ea068afd`.
- [x] **Non-blocking Stage 11 minor advisories**: resolved 2026-11-28 — removed legacy `"still"` tag on `the-pivot-does-not-turn`, added 2 place-catalogue `levels` each for moved seats `214` (Băng Tâm Các), `184` (Lê Hoa Am), and `193` (Lễ Tuyền Phái), and confirmed the 12 unmoved minor seats were already fixed in `cc1a2233`.

## 5. Housekeeping

- [x] `production/session-state/active.md` rotated (1,475 lines -> `production/session-logs/session-state-2026-11-28.md`,
      2026-11-28).
- [x] **Trim unused `art_*@256.png` copies (`assets/icons/arts/`)**: removed 615 PNGs (77.88 MiB) + 615 `.png.import` sidecars (0 runtime refs; `1024×1024` masters preserved in `tools/asset-pipeline/icons/ai/openai/art/`).
- [ ] **Remove merged worktree & push when ready**: `feat/ui-art-and-polish` is merged into `main` at `ea068afd`
      (gitignored `1024×1024` OpenAI masters and QC grids already copied into `C:\Users\xphuo\IdeaProjects\my-game\`);
      delete the T3 worktree/branch and `git push` whenever convenient.

## 6. Next Session Continuity Plan (Start Here)

- **Phase A — User reviews & small calls (COMPLETE 2026-11-28; start at Phase B)**
  - [x] Đạo Đồ v5 filled content review (`design/dao-do/content-decisions.md` #1–35, approved; Metal 6/200 breakthrough notables intentionally kept sparse).
  - [x] Rule on the 2 remaining non-Darkness unscoped modifier lines (`red-debt-rite` -> `attack_pct 10 [bleed]`, `lone-branch-sword` -> `pierce_pct 4 []`).
  - [x] Resolve Stage 11 minor advisories (`the-pivot-does-not-turn` legacy `"still"` tag removed; 2 `levels` added for seats 214/184/193; 12 minor seats confirmed fixed in `cc1a2233`).
- **Phase B — Complete GDD coverage & single holistic review gate (start here next session)**
  - [x] Reverse-document & `full` `/design-review` the 7 core/plumbing systems (`#1–5`, `#33`, `#36` — all 7 `APPROVED` R3/R4, `0` blocking, 2026-11-28/29; see `production/session-logs/decision-log.md` for the 36 `INTENT UNKNOWN` OQs awaiting author ratification and consolidated P0/P1 code-defect / ADR backlog).
  - [x] Redesign & `APPROVED` `#16` Artifact Refining (R4 `full`, `0` blocking) & `#18` Talismans (R5 `lean`, `0` blocking) — 2026-11-29 (commit `7b8db322`).
  - [x] **`#19` Spirit Beasts & Spirit Insects (*Linh Thú & Linh Trùng*)** — **DONE (committed 1e650a32):** `design/gdd/spirit-beasts.md` unanimous R5 `full` `APPROVED` (2026-11-29, `0B / 6R / 11N`, `28/28` ACs PASS, `design/gdd/reviews/spirit-beasts-review-log.md`; UX flag `design/ux/beasts-window.md`).
  - [x] **`#20` Market & Spirit Stone Economy** — **DONE (committed 1e650a32):** `design/gdd/market.md` (reverse-doc + half-redesign) unanimous R6 `full` `APPROVED` (2026-11-29, `0B / 0R / 7N`, `30/30` ACs PASS, `design/gdd/reviews/market-review-log.md`; UX flag `design/ux/market-window.md`; closes provisional `#16`/`#18`/`#19` market links, `Công Pháp` Rule 18, `modifiers.md` `buy_price_pct`/`sell_price_pct`, and `#43` OQ 3).
  - [x] **Group-1 backfill of #16/#18/#19/#20 into 9 In-Review/Designed GDDs** (`#7`, `#9`, `#10`, `#13`, `#15`, `#23`, `#25`, `#28`, `#30`) — **UNCOMMITTED (ready to commit first next session):** 11 tracked files (`#7`, `#9`, `#10`, `#13`, `#15`, `#23`, `#25`, `#28`, `#30`, `design/registry/entities.yaml`, `production/todo.md`) + 3 updated routing-rule files (`GEMINI.md`, `.agents/rules/subagent-routing.md`, `.claude/rules/subagent-routing.md`) via `git commit -- <own paths>` (excluding art/audio/`.import` files).
  - **Remaining Phase B execution order:**
    1. **Commit pending Group-1 backfill + routing rules** (14 tracked own paths above).
    2. **[DONE 2026-11-29] Independent `/design-review` on all 5 Phase B GDDs (`#24`, `#11`, `#32`, `#35`, `#34`):** all 5 passed independent `R1 -> Fix -> R2` `full` `/design-review` with `Verdict: APPROVED` (`0` blocking items remaining, Locked Author Rulings `A1–A4` Option A verified, all 5 `design/gdd/reviews/*-review-log.md` logs written and hashed).
    3. **[DONE 2026-11-29] Ratify 36 `INTENT UNKNOWN` OQs + triage P0/P1 code defects/ADRs** (`production/session-logs/decision-log.md`; P0 fixes + Required ADRs scheduled as **Phase C Milestone 0**).
    4. **[DONE 2026-11-29] Single Group-2 backfill pass & serial post-barrier sync:** 43 GDDs across 6 parallel lanes + serial post-barrier sync (`entities.yaml` [671 entries, 0 errors], `systems-index.md`, companion stamps) complete 2026-11-29; ready for final `/consistency-check` + `/review-all-gdds` + `/gate-check`. (Backfilled `#24` `npc-builds.md` 10 cross-GDD back-links; `#11` `progression-edges.md` 10 back-links; `#32` `achievements.md` back-links retiring `design/quick-specs/phu-luc-linh-thu-thanh-tuu.md` and annotating `design/builds/by-root/missing-pieces.md:151` Legacy Rejected; `#35` `guidance-layer.md` back-links; `#34` `localization.md` 8 back-link bundles; plus `entities.yaml` [671 entries, 0 errors] and `systems-index.md` dependency/status sync.)
    5. **[DONE 2026-11-29] `/review-all-gdds` Round 1 & Round 2 + Holistic Fix Pass & Registry Sync:** `design/gdd/gdd-cross-review-2026-11-29.md` (`47/47` GDDs, **0 blockers** across R1 `44d95183` & R2 `c89b0b2b`, **Verdict: CONCERNS**; Locked Rulings A1–A4 applied, 28 R1 blockers + 5 R2 ripple blockers `R2-1..R2-5` + `W-R2-1..5` + 15 stale `entities.yaml` entries fixed [`674` entries, `0` errors], `luyen-khi-and-tran-phap.md` stamped superseded; Phase C Milestone 0 calibration & non-blocking warnings tracked).
    6. **[DONE 2026-11-29] Final `/consistency-check` PASS + `/gate-check` (`Systems Design -> Technical Setup`):** `production/gate-checks/gate-technical-setup-2026-11-29.md` (**Verdict: CONCERNS**, `0` blockers; user accepted all 4 tracked risks on 2026-11-29 to advance to **Technical Setup**).
  - [x] **`#24` NPC Build Generation (`design/gdd/npc-builds.md`)** — Hybrid Reverse-Doc + Targeted Redesign authored (`R1 -> Fix -> R2` `full` `/design-review` `APPROVED` 2026-11-29, Locked Author Ruling A1 Option A, `0` blocking, `design/gdd/reviews/npc-builds-review-log.md` hashed).
    - [x] **Implement `#24` Phases B1–B4 + regenerate `cast_ratings.json` (`1,769 / 1,769` hits, `AC-PR-58`) — COMPLETE (`6/6 Done`, `2d200e98c`, 2026-12-01):** `001` (`a9e13119b`), `002` (`295bfe2b7`), `003` (`4178844f7`), `004` (`bc391bb24`), `005` (`313e335e6`), `006` (`2d200e98c`).
  - [x] **`#11` Progression Edges (`design/gdd/progression-edges.md`)** — Hybrid Reverse-Doc + Targeted Redesign authored (`R1 -> Fix -> R2` `full` `/design-review` `APPROVED` 2026-11-29, `0` blocking, UX flag `design/ux/birth-creation.md`, `design/gdd/reviews/progression-edges-review-log.md` hashed).
    - [x] **Author `design/ux/birth-creation.md` & implement `#11` Phases B1–B3 (`PE-B01..PE-B07` + Q1–Q4) — COMPLETE (`6/6 Done`, `baabcf945` / `6809e7c73`, 2026-12-01):** `001` (`ca3ce7e2e`), `002` (`3e57179f0`), `003` (`3507ebdbc`), `004` (`9c48d074b`), `005` (`baabcf945`), `006` (`6809e7c73`).
  - [x] **`#32` Achievements (*Thành Tựu*) (`design/gdd/achievements.md`)** — Hybrid Reverse-Doc + Targeted Redesign authored (retiring `design/quick-specs/phu-luc-linh-thu-thanh-tuu.md`; `R1 -> Fix -> R2` `full` `/design-review` `APPROVED` 2026-11-29, Locked Author Ruling A2 Option A, `0` blocking, UX flag `design/ux/codex-achievements-book.md`, `design/gdd/reviews/achievements-review-log.md` hashed).
    - [x] **Author `design/ux/codex-achievements-book.md` & implement `#32` Phases B1–B3 (`AC-B01..AC-B09` + Q1–Q2) — COMPLETE (`5/5 Done`, `10d2097d1`, 2026-12-01):** `m2-ach-001` (`9f3c72730`), `m2-ach-002` (`501d0ce28`), `m2-ach-003` (`f5837ace3`), `m2-ach-004` (`c803470b9`), `m2-ach-005` (`10d2097d1`: `design/ux/codex-achievements-book.md`, 11th `CodexWindow` tab, HUD `ToastStack`, startup quarantine banner + retained dual-res screenshots).
  - [x] **`#35` Guidance Layer (`design/gdd/guidance-layer.md`)** — Hybrid Reverse-Doc + Targeted Redesign authored (`R1 -> Fix -> R2` `full` `/design-review` `APPROVED` 2026-11-29, Locked Author Ruling A3 Option A, `0` blocking; closes `combat.md` OQ `#7`, `formations.md` OQ `#8`, `debug-terminal.md` OQ `#2`; queues `game-concept.md:276` onboarding amendment, `design/gdd/reviews/guidance-layer-review-log.md` hashed).
    - [x] **Implement `#35` Phases B1–B4 (`GL-B01..GL-B09` + Q3–Q4), `#10` out-of-fight tree effects & Side-Tree tab, and UX spec updates — COMPLETE (`7/7 Done`, `c60ed0070`, 2026-12-01):** `001` (`9b37360a3`), `002` (`e2c72dcf6`), `003` (`040667156`), `004` (`4d5a8b077`), `005` (`4acb60e87`), `006` (`1fcbbe69d`), `007` (`c60ed0070`).
  - [x] **`#34` Localization & Hán-Việt Glossary (`design/gdd/localization.md`)** — Greenfield + Baseline-Grounded authored at `83a50f64` (`R1 -> Fix -> R2` `full` `/design-review` `APPROVED` 2026-11-29, Locked Author Ruling A4 Option A, `0` blocking, `L10N-Q1..Q4`, 6 formulas + 3 constants; closes `#3` OQ `#6` Option B, `#1` OQ `#4` display helpers, `#5` `AC-SL-03b`/`22` `TextNorm`, and `hud.md:875`/`person.md:477` `+40%` expansion budget; `design/gdd/reviews/localization-review-log.md` hashed, pending Required ADR `#9` & commit).
    - [x] **Author Required ADR `#9` (`docs/architecture/adr-0010-string-externalization.md`, `TR-ui-001`) & implement `#34` Phases L1–L4 — COMPLETE (`6/6 Done`, `817c2ba04`, 2026-12-02):** `001` (`52fd9fb6d`), `002` (`d26a1ab66`), `003` (`c2015938c`), `004` (`e26dc9382`), `005` (`96385996c`), `006` (`817c2ba04`).
  - [x] *(Optional)* **Great Projects** GDD (`design/gdd/great-projects.md`, System `#49`; `CD-GDD-ALIGN APPROVED 2026-12-02`; R2 `full` `/design-review` `APPROVED` 2026-12-02, `0B / 3R`, `28/28` ACs, `design/gdd/reviews/great-projects-review-log.md` hashed; ready for Phase D UX amendments, Required Amendments backfill, & epic planning, replacing `production/plans/handoff-great-projects.md`).
  - [x] **Author ratification of the 36 `INTENT UNKNOWN` OQs** across `#1–5`, `#33`, `#36` + triage of surfaced P0/P1 shipped code defects & ADR gaps (all 36 ratified 2026-11-29 in `production/session-logs/decision-log.md`; P0 fixes + `Required ADR #1`, `Required ADR #5`, `Required ADR #9` / `ADR-0010`, and `ADR-0002/5/6/7/8` amendments scheduled as **Phase C Milestone 0**).
  - [x] **Group-2 backfill & serial post-barrier sync:** 43 GDDs across 6 parallel lanes + serial post-barrier sync (`entities.yaml` [671 entries, 0 errors], `systems-index.md`, companion stamps) complete 2026-11-29; ready for final `/consistency-check` + `/review-all-gdds` + `/gate-check`.
  - [x] **Single end-of-design review gate (`/review-all-gdds` Round 1 + Round 2 complete; `c89b0b2b`, 0 blockers):** `design/gdd/gdd-cross-review-2026-11-29.md` across all 47 GDDs (`0` blockers across R1 `44d95183` + R2 `c89b0b2b`, **Verdict: CONCERNS**; Locked Rulings A1–A4 + Holistic Fix Pass + `entities.yaml` [`674` entries, `0` errors] complete).
  - [x] **Final `/consistency-check` PASS + `/gate-check` (`Systems Design -> Technical Setup`):** `production/gate-checks/gate-technical-setup-2026-11-29.md` (**Verdict: CONCERNS**, `0` blockers; user accepted all 4 tracked risks on 2026-11-29 to advance to **Technical Setup**).
- **Phase C — Technical Setup (Milestone 0), Pre-Production Part 4A, staged feature milestones (M1–M3), & perf**
  - [x] **Phase C Milestone 0 — Technical Setup, Core/Plumbing P0 Code Fixes, ADR Ratification & Profiling Gate (complete 2026-11-30):**
    - [x] **Architecture & ADRs (Complete 2026-11-29 — uncommitted pending user commit go):** authored **5 new Accepted ADRs** (`ADR-0010` Localization & `TextNorm`, `ADR-0011` Save/Load & `WorldDB` Persistence, `ADR-0012` Data-Driven Config & Registry, `ADR-0013` `StatSheet` & Provider Interface, `ADR-0014` World Scale & Simulation Budget) + amended **6 ADRs** (`ADR-0002`, `ADR-0003` incl. D13a release-export bootstrap fix, `ADR-0005`, `ADR-0006`, `ADR-0007`, `ADR-0008`), all **`14/14` Accepted, `0` cycles**; refreshed `docs/architecture/architecture.md` to v2 (`47` GDDs / `67` JSONs / `14` ADRs); configured & verified `export_presets.cfg` `[preset.1] "Windows Desktop"` + `project.godot` `run/main_scene` + `project.yaml` `commands.build` (`2.06 GB` `.pck`, `exit 0`) and empirical Godot 4.7.1 probes (`production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md`, `export-probe-2026-11-29.md`); completed independent `/architecture-review` (`docs/architecture/architecture-review-2026-11-29.md`: **`CONCERNS` (`0` blockers**, `30/32` active TRs = `93.8%`, `100%` critical TRs, `tr-registry.yaml` `34` TRs, `docs/registry/architecture.yaml` `45` stances, `registry.sh validate` `0` errors)) and `/create-control-manifest` (`docs/architecture/control-manifest.md`, `Manifest Version: 2026-11-29`, `14/14` Accepted ADRs).
    - [x] **Track 2A DONE (2026-11-30, 1,697/1,697 GdUnit4 + Python parity green — uncommitted pending user commit go):** `src/core/text_norm.gd` (`TextNorm`), `#1` Config (`DataRegistry`/`GameData` `ADR-0012` hardening + `schema_version` on `combat_effects.json`/`ui_terms.json` + atomic `data.bin`), `#2` Sim Core (`RngUtils`/`Breakdown`/3 `game_seed` streams/`9/14` `% N` cleanup), and `#3` `WorldDB` (8 P0 fixes + `prune_events()` + `WorldDB.fold() -> TextNorm.fold()`).
    - [x] **Track 2B DONE (2026-11-30, 1,749/1,749 GdUnit4 across 184 processes, `JOBS=8` — uncommitted pending user commit go):** `ADR-0003` D13a release-export worker bootstrap (`src/app/bootstrap.tscn`/`.gd`, `-- --rating-worker`, `TTD_RATING_WORKER=1`, verified release export ratings-ON headless smoke exit `0` in `38.23 s`, `0` leftover procs); `#5` Save/Load hardening (`AtomicFileStore` `<dst>.swap`, `.corrupt.<ts>.bak` + `take_notice()`, `SaveStore.delete()`, `64 MiB` cap, pre-mutation `version`/`w_meta` gates, 64-bit string seeds/RNG, mid-season `rating_current`, OS-entropy `playthrough_id`, `"ended"` read-only mode, `ADR-0007` 4-key `"frontend"` off-thread save & `old.shutdown()` reaping, rolling autosave `autosave_1..K`, unified `_is_test_run()`); and `ADR-0006`/`ADR-0012` UI compliance (`8` UI scripts -> `TextNorm.fold()`, `"WorldDB"`/`"TerminalApp"` banned in `ui_frontend_rule_test.gd`, `GameQuery` reverse-call cleanup + `:185` crash fix, `game_menu.gd`/`character_window.gd` `FileAccess` bypasses removed, `MapScreen` fail-fast `gd.registry.errors` guard + `gd.freeze()`, `TurnController` hardening).
    - [x] **Track 2C DONE (2026-11-30, 1,774/1,774 GdUnit4 across 187 processes, `JOBS=8` — uncommitted pending user commit go):** `#4` Time & Turn P0 fixes (Step 17 fresh `sheet()`, Cap #8/Formula E double-cultivation fix, upfront residence rent, `out.news` preservation, atomic `craft(r1, r2)` Cap #10 fix, teleport focus/remainder/beast relocation, 4 unguarded actions + `has_pending_mercy()`, `_gather_herbs` keyed RNG); `#33` Balance Harness Option B (`npc_cohort`/`autoplay`/`world_sim`/`world_census` P0 fixes, `--ratings off` + `shutdown()`, `--json`/`--tsv`, `--tribulation on|off`, `event_engine` wiring, `MoneyLedger` `.gap`/`.burned`, `seasons_per_year`, `--out` mkdir, 9 unit tests); and `#36` Debug Terminal Option C+A (modal-state precedence + `mercy`, `session.shutdown()`, `TerminalViews` read-only purity, `work`/`mission` unshadowing, strict numeric-arg validation, 8 unit tests).
    - [x] **Track 2D (`WorldTicker` profiling gate) DONE (2026-11-30, `1,779/1,779` GdUnit4 + Python parity `0 failed` — uncommitted pending user commit go):** repeatable 5,000+ cultivator 24-season profiler (`tools/perf/world_ticker_profile.gd`), canonical `S1–S11` alignment (`ADR-0014`, incl. S11 Spring `WorldDB.prune_events()` & S5 `RatingService.world_fight()`), **6.89× speedup** from baseline `1,027.9 ms` mean / `1,245.9 ms` p99 down to **`149.1 ms` mean / `235.0 ms` p99** (`PASS <= 150 / 250 ms` even in debug console binary; `S3`/`S6_provinces`/`S6_TOTAL`/`S8b`/`S9` all PASS; `S7` down `24.8×` from `285.5 -> 11.5 ms`; bit-exact 8-season determinism & save/load cache isolation), evidence report `production/qa/evidence/tech-setup/world-ticker-profile-2026-11-30.md`, unit suite `tests/unit/world/world_ticker_s11_and_order_test.gd` (5/5), and 3-seed 5-year census (`5,000` living, `28-34` NA, `3-4` HT).
    - [x] **Track 3 DONE (2026-11-30, `1,779/1,779` GdUnit4 across 188 processes, `JOBS=8`, Python `test_engine.py` `0 failed`, `registry.sh validate` `0` errors — uncommitted pending user commit go):** Locked Ruling A4 calibration (Option B real `×7.0` Hóa Thần ascension scaling `U[4]=1758.33`, `BLOCK_UNIT[4]=48.181`, truthful `POST_DAO_DO_TYPICAL[4]`, `combat_rankings.json` `data_version=a66febe64e386d70`, `ΔA=20.3k/22.0k/22.2k/22.2k`, `cast_ratings.json` `1,769/1,769`, `tribulation_bosses.json` recalibrated; `production/qa/evidence/tech-setup/a4-calibration-2026-11-30.md`), `W1–W10` `10/10` owned, `design/gdd/systems-index.md` Priority Tiers + 12 reciprocal echoes synced, 3 `architecture-review` doc-hygiene fixes (`docs/architecture/architecture.md:23`, `design/gdd/living-world-tick.md:415`, `design/gdd/travel-map.md:1846`), and `.github/workflows/tests.yml` CI workflow.
    - [x] **Track 3 Staging & `/gate-check` DONE (2026-11-30):** bounded M1–M3 staging plan `production/plans/phase-c-milestones.md` and `/gate-check` (`production/gate-checks/gate-pre-production-2026-11-30.md`, Verdict `CONCERNS`, `0` blockers; User accepted concerns and advanced `project.stage` to `Pre-Production` (2026-11-30)), verified **`1,779/1,779` GdUnit4** across 188 processes (`JOBS=8`), Python `test_engine.py` `0 failed`, `registry.sh validate` `0` errors.
  - [x] **Pre-Production Part 4A — UX Reviews, M1–M3 Epics/Stories, Release-Export Profiling & Report-Only Production Gate (complete 2026-11-30):**
    - [x] **Slice 1 (`aec78613`, 4 M1 UX Specs):** Authored and independently Round 1 + Round 2 `/ux-review` approved (`4/4 APPROVED`, `0` blockers) `design/ux/refining-window.md` (`#16`), `design/ux/talisman-screen.md` (`#18`), `design/ux/beasts-window.md` (`#19`), and `design/ux/market-window.md` (`#20`).
    - [x] **Slice 2 (`b5bf44f6`, `/create-epics` M1–M3 & `/create-stories` M1):** Created `11` bounded Phase C epics (`M1–M3`) + `production/epics/index.md` (`31` unique `active` TR-IDs, `TR-dao-001` cleanly flagged as pre-code M3 ADR blocker), and decomposed all `4` M1 epics into `35` stories (`33 Ready`, `2 Blocked` on cross-GDD `thien_hoa_tinh` `160 (guess)` in `artifact-refining.md:258` vs. `220` calibrated in `spirit-beasts.md:138`, `0 Needs Work`, `0` `story-facts.sh` lint findings, `registry.sh validate` `47` files / `0` errors).
    - [x] **Slice 3a (`4b947230`, 14 Existing UX Specs):** Completed independent Round 1 + Fix + Round 2 `/ux-review` across all `14` `In Review`/`DRAFT` UX docs (`abode-screen`, `character-sheet`, `dao-do-view`, `fight-screen`, `game-menu`, `interaction-patterns` [expanded to `74/74` patterns + Animation/Sound Standards + all M1 patterns], `inventory`, `outliner`, `person` [re-scoped to `CharacterWindow` NPC Subject Mode], `province-panel` [expanded from `5/15` DRAFT to `15/15`], `rankings`, `relationships-page`, `sect-window`, `wiki`). All `14/14 APPROVED` (`0` blockers; `19/19` total UX docs approved including `hud.md` + 4 M1 specs; plus `diagram-editor.md` Built).
    - [x] **Slice 3b (`a387c6a0`, M0 Gate Concern #1 Closed — Release-Export `WorldTicker`):** Extracted shared pure `RefCounted` `src/core/perf/world_ticker_profiler.gd` with zero-overhead dynamic-`load()` `AppBootstrap` `-- --world-ticker-profile` hook (`src/app/bootstrap.gd`), rebuilt Windows release export (`commands.build`, `exit 0`), and verified **`134.678 ms` mean / `210.519 ms` p99** (`PASS <= 150 / 250 ms`, `7.63x` vs baseline, `10/11` `ADR-0014` checks PASS, bit-identical hashes `2176926404` / `3835807300`, `S7` `10.015 ms` delta documented in `production/qa/evidence/tech-setup/world-ticker-profile-2026-11-30.md` §5, `11/11` targeted GdUnit4 tests PASS, release ratings-ON boot smoke exit `0` with `0` leftover procs).
    - [x] **Report-Only `/gate-check` (`Pre-Production -> Production`):** Published `production/gate-checks/gate-production-2026-11-30.md` (`project.stage` remains `Pre-Production` — NOT flipped). Verdict: **`FAIL` (`1` Blocker, `8` Non-Blocking Concerns)**. Sole Blocker: missing first sprint plan (`production/sprints/sprint-*.md`, required at `workflow: standard`).
  - [x] **Immediate Next Steps to Flip `Pre-Production -> Production` & Start M1 Implementation (COMPLETE 2026-11-30, `472f425a`):**
    1. [x] **User 1-line ruling on cross-GDD `thien_hoa_tinh` value:** **`220`** confirmed (`spirit-beasts.md:138`, syncing `artifact-refining.md:258`), unblocking `35/35 Ready`.
    2. [x] **Run `/sprint-plan new`:** created `production/sprints/sprint-001.md` & `production/sprint-status.yaml`.
    3. [x] **Flip `project.stage` to `Production` (`472f425a`):** `project.yaml` + `production/stage.txt` -> `Production`.
  - [x] **Phase C M1 — Craft/Economy UX specs, approved craft builds & A3 Sink Calibration (`35/35 Done` — 100% COMPLETE 2026-12-01, closed by `4effd8930`):**
    - [x] **Phase 4 `/ux-design` specs** for the two newly approved workshops: `design/ux/refining-window.md` (`#16`) and `design/ux/talisman-screen.md` (`#18`), plus companion/market UX (`design/ux/beasts-window.md`, `design/ux/market-window.md`) — all `4/4 APPROVED` (`aec78613`).
    - [x] **`m1-artifact-refining` (`8/8` Done):** `001`..`007` (`fd0f52de`..`c94549f7`) + `008` Art Bible visual/colourblind/reduced-motion polish (`8db98f4cf`).
    - [x] **`m1-talismans` (`8/8` Done):** `001` (`671c75273`), `002` (`f06c60993`), `003` (`f9b95889e`), `004` (`d8b3afb03`), `005` (`c80a55104`), `006` (`369b82083`), `007` (`31be1eabc`), `008` (`4cf59f33e`).
    - [x] **`m1-spirit-beasts` (`9/9` Done):** `001` (`d2176e2a`), `002` (`8f46ef21`), `003` (`f191a27b`), `004` (`fba3ef217`), `005` (`5dfa3b54`), `006` (`be749d0c`), `007` (`916b27e83`), `008` (`abbb3e2f5`), `009` (`9dc59cd57`).
    - [x] **`m1-market-economy` (`10/10` Done):** `001` (`20531d32`), `002` (`a60b4fc60`), `003` (`c45ab4cef`), `004` (`50feb47ec`), `005` (`d0f1e2e9b`), `006` (`3d437a630`), `007` (`8177ef5fc`), `008` (`4effd8930` — Locked Ruling A3 `economy.json` calibration & 200-season solvency report `production/qa/evidence/balance/m1-macro-sink-calibration.md`), `009` (`4112c02f5`), `010` (`e3e80b104`).
    - [x] **M1 Exit Housekeeping:** aligned legacy pre-M1 test expectations (`refining_session_economy_save_test.gd`, `breakthrough_flow_test.gd`, `linh_thu_test.gd`, `turn_controller_hardening_test.gd`; verified `herb_rework_test.gd`). Remaining post-M1 follow-ups tracked below: (a) final `cast_ratings.json` refresh in `m2-nb-006` (already refreshed once on C++17 collapse in `e18b7e3b9`); (b) upstream `_HOUSE_CATS` weight balance in `market_auctions.gd` & headless `S7_money` / M2 `S2_people` tick perf noted in `m1-macro-sink-calibration.md`; (c) painted icons for new materials in Phase D art pipeline.
  - [x] **Combat Single-Engine C++17 Collapse (`0f21e384d`, `b61821534`, `e18b7e3b9`, `e763347ea`, `a62766221`):** Full C++17 GDExtension fight core (`native/fight_core/src/`, `0.2931 ms/fight` = `805×` over baseline) + Godot-free Python C ABI (`ctypes`), ADR-0015 OQ3 Option A budgets (`60,000` fights), GDScript & Python fight hot loops retired.
  - [x] **Phase C M2 — Progression, NPC Builds, Achievements & Guidance (`24/24 Done` — 100% COMPLETE 2026-12-01, closed by `2d200e98c`):**
    - [x] **`m2-achievements` (`#32`, `5/5` Done):** `001` (`9f3c72730`), `002` (`501d0ce28`), `003` (`f5837ace3`), `004` (`c803470b9`), `005` (`10d2097d1`).
    - [x] **`m2-progression-edges` (`#11`, `6/6` Done):** `001` (`ca3ce7e2e`), `002` (`3e57179f0`), `003` (`3507ebdbc`), `004` (`9c48d074b`), `005` (`baabcf945`), `006` (`6809e7c73`).
    - [x] **`m2-npc-builds` (`#24`, `6/6` Done):** `001` (`a9e13119b`), `002` (`295bfe2b7`), `003` (`4178844f7`), `004` (`bc391bb24`), `005` (`313e335e6`), `006` (`2d200e98c` — selective cast digest, 5k-NPC census gates, `cast_ratings.json` `1,769/1,769`, perf gate).
    - [x] **`m2-guidance-and-dao-do` (`#35` & `#10`, `7/7` Done):** `001` (`9b37360a3`), `002` (`e2c72dcf6`), `003` (`040667156`), `004` (`4d5a8b077`), `005` (`4acb60e87`), `006` (`1fcbbe69d`), `007` (`c60ed0070`).
  - [x] **Phase C M3 — Localization & Scoped `#39` The Way (`10/10 Done` — 100% of in-repo M1–M3 scope COMPLETE 2026-12-02; `69/69` Phase C stories):**
    - [x] **`m3-localization` (`#34`, `6/6` Done):** `001` (`52fd9fb6d`), `002` (`d26a1ab66`), `003` (`c2015938c`), `004` (`e26dc9382`), `005` (`96385996c`), `006` (`817c2ba04` — `run_l10n_ci.py` PASS, `45/45` l10n GdUnit4 cases, `62` retained screenshots, `[preset.1]` release `.pck` verified in `vi`/`en`).
    - [x] **`m3-the-way-alpha` (`#39`, `4/4` Done):** `ADR-0016` (`390e7b6d9`, closing `TR-dao-001`, flagged for morning user review), `001` (`9eea5aa42`), `002` (`1b0f82686`), `003` (`127e3c6ba`), `004` (`ae49508fb` — `DaoDoScreen` 3rd `D1` `The Way` tab, `WayGlimpseModal`, `25/25` UI cases PASS, `4` retained windowed screenshots).
  - [ ] **Post-M3 / Phase D Open Follow-Ups:**
    - [ ] **`m3-audio-integration` (`#38` Audio):** Decoupled M3b external audio handoff (pending user track verdicts in `prototypes/audio/review/`).
    - [x] **Morning user review/sign-off on ADR-0016 (TR-dao-001)**: ratified by user 2026-12-02 (`docs/architecture/adr-0016-the-way-94-way-graph-loader.md`, `390e7b6d9`).
    - [x] **`WorldTicker` perf optimization pass (Tier 2A/2B/2C + M3 runtime polish — `285267069`, `9a1aad907`, `6ace75e51`):** `WorldTicker` `78.8 ms` mean (`ratings=on`) / `119.8 ms` (`ratings=off`), 5k worldgen `3.89 s`, 400s century `31.59 s`, 5k save `21.21 MiB`, full suite `224.5 s` (`2,337/2,337` green).
      - [x] **Post-M2/M3 macro balance check & `_HOUSE_CATS` weight balance** in `market_auctions.gd`: completed balance check & P1-1..P1-4 tuning (`production/qa/evidence/balance/post-m3-balance-check-2026-12-02.md`: upgraded `NEEDS TUNING -> WATCH`; P1-1 Great-Seat T2-T3 `>=2` `39.2% -> 51.7%` PASS, P1-4 Day-1 cast Ways `0/202 -> 103/202` PASS with `dao` in `CAST_ASSET_FILES`, P1-2 Stage-3 monoculture broken, P1-3 `special` relieved; remaining `P2` watch items tracked in the report).
    - [ ] **Optional live Windows desktop NVDA/Narrator & Telex/Unikey/EVKey eyes-on check:** Human-sign-off checklist in `production/qa/evidence/m3-l10n-pseudo-loc-and-release-qa-evidence.md`.
  - [ ] *(Optional)* Integer-keyed combat hot loop (`design/gdd/power-rankings.md` OQ 9).
  - [ ] *(Optional / Future)* **Đạo Đồ Cluster Mastery / Amplification Points:** PoE1 Mastery-style secondary point currency letting cultivators amplify chosen Đạo Đồ clusters (with Hóa Thần earning significantly more to counter late-game build compression; `production/session-logs/decision-log.md`, `2026-11-30`).
- **Phase D — Art integration & release polish**
  - [ ] Verify and wire the remaining 21 Spirit Beast portraits once finished by the parallel art session (**do NOT edit `assets/portraits/` outside the art session**; the 80 v2 trait medallions + OpenAI icons & 63 sect silhouettes are already wired and merged in `ea068afd`).
  - [ ] *(Optional)* Multi-fighter combat for the 31 parked records (`design/world/depth/builds/postponed-2026-11-26.json`).
  - [ ] Pre-release checklists (`/release-checklist`, `/launch-checklist`, art bible 7.9 deferred icon polish).
