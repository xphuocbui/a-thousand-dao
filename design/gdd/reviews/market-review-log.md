# Review Log — Market & Spirit Stone Economy (`design/gdd/market.md`)

> **Historical rounds archived losslessly:** 5 prior section(s) archived verbatim in [`historical-reviews.bundle.json`](historical-reviews.bundle.json) under `files["prior-rounds/market-review-log.md"]` (SHA-256 `7239e4a1a543`).

## Prior Rounds Index
- `Review — 2026-11-29 — Verdict: MAJOR REVISION NEEDED`
- `Round 2 (full) — 2026-11-29 — Verdict: MAJOR REVISION NEEDED`
- `Round 3 (full) — 2026-11-29 — Verdict: NEEDS REVISION`
- `Round 4 (full) — 2026-11-29 — Verdict: NEEDS REVISION`
- `Round 5 (full) — 2026-11-29 — Verdict: NEEDS REVISION`

## Round 6 (full) — 2026-11-29 — Verdict: APPROVED
Review mode: full · Workflow: standard Workflow tier: standard Scope signal: XL (producer should verify before sprint planning — 27 system dependencies, 8 formulas, cross-cutting economy/crafting/combat-worker/UI/save-load integration; preserve the Phase C1 [Tier-1 + Option A `#13` `grade.value_mult` + Pavilion Desk + `BarterWindow`] vs. Phase C2 [Staggered Auctions + `SeasonBatch` `"m"` opcode + Place Claim Box] delivery split, dedicated pre-coding ADR, `/ux-design` specs, and the two Hard Prerequisites [`#13` Option A + `WorldEconomy._calibrate()`, `#15` repeatable `T2–T4` pill recipes]) Specialists: economy-designer, game-designer, systems-designer, ux-designer, godot-specialist, qa-lead, creative-director Re-review: Yes — prior verdict was NEEDS REVISION on 2026-11-29 (Round 5: 1 Blocking, 4 Recommended, 6 Nice-to-Have) Blocking items: 0 | Recommended: 0 | Nice-to-Have: 7 Summary: Unanimous **APPROVED** across all `6/6` specialists (`economy-designer`, `game-designer`, `systems-designer`, `ux-designer`, `godot-specialist`, `qa-lead`) and `creative-director` (`0` Blocking, `0` Recommended, `0` Disagreements). The sole Round 5 Blocking defect (`R5-B1`), all `4/4` Recommended revisions (`R5-R1..R4`), and all `6/6` Nice-to-Have items (`R5-N1..N6`, with `entities.yaml:3317` & `:3361` already applied on disk) are cleanly resolved. All `8/8` formulas PASS boundary/degeneracy checks, all `30/30` ACs (`4/4` Part A + `26/26` Part B) PASS QA audit, `python -I` property checks record `0` failures across `100,000` F1/haggle cases, `1,000` F8 multi-lot conservation trials, all `22` live artifact bases under Option A, F5 Z1 exact integer-tenths formatting, and the `R5-B1` broke-collector-Elder crowd-out counterexample; `7` minor non-blocking housekeeping/citation notes (`R6-N1..N7`) remain for opportunistic cleanup during OQ #2 / Phase C1. Prior verdict resolved: Yes (`1/1` Round 5 Blocking, `4/4` Recommended, and `6/6` Nice-to-Have items resolved)

### Completeness: 6/6 REQUIRED sections present (`standard` tier; 8/8 total including 2 advisory)
Deterministic `gdd-structure-check.sh` output: `PRESENT: Overview,Player Fantasy,Detailed Rules,Formulas,Edge Cases,Dependencies,Tuning Knobs,Acceptance Criteria` (`0` absent, `0` placeholders).
- **REQUIRED at `standard` (6/6 present):** Overview, Detailed Rules (`## Detailed Design`), Formulas (required because numeric rules exist), Edge Cases, Dependencies, Acceptance Criteria.
- **ADVISORY at `standard` (2/2 present):** Player Fantasy, Tuning Knobs.

### Dependency Graph
Every system listed in `## Dependencies` (`market.md:613–630`) and `## Cross-References` (`:707–722`) verified on disk under `design/gdd/`:
- ✓ `regional-economy-trade.md` (`#43`), `trade-goods.md` (`#45`), `world-database.md` (`#3`), `save-load.md` (`#5`), `item-database.md` (`#13`), `time-and-turn.md` (`#4`), `sects.md` (`#26`), `modifiers.md` (`#40`), `character-stats.md` (`#7`), `combat.md` (`#21`), `power-rankings.md` (`#44`), `npc-interaction-dialogue.md` (`#30`), `npc-traits.md` (`#42`), `npc-relationships.md` (`#46`), `cong-phap.md` (`#9`), `canh-gioi.md` (`#8`), `alchemy.md` (`#15`), `artifact-refining.md` (`#16`), `formations.md` (`#17`), `talismans.md` (`#18`), `spirit-beasts.md` (`#19`, `APPROVED` — verified synced), `spirit-herbs.md`, `codex-karmic-carryover.md` (`#12`), `event-engine.md` (`#23`), `travel-map.md` (`#25`), `world-generation.md` (`#27`) — all exist on disk (`26/27`).
- ✗ `npc-builds.md` (`#24`) — **NOT FOUND** (explicitly flagged `Not Started` at `:626`; soft Tier-2 dependency for NPC surplus seeding).

### Registry Values
`bash .agents/scripts/registry.sh validate`: clean (`572` entity entries, `0` errors, `0` duplicates). Whole-document case-insensitive regex search against all `572` entry names in `design/registry/entities.yaml` (`_`/` ` normalized): **60 lines matched** in `design/gdd/market.md`.
- **Resolved from Round 5 (`0` conflicts):** `entities.yaml:3317` (`decompose_lt` notes: `52 px` compact `ResourceBox` text budget) and `:3361` (`npc_item_wtp` notes: `sect_support_est` scoped strictly to `T−2` Stage-2A with `floor(0.90 * max(lot.reserve, floor(0.55 * V_appraised)))` floor; Stage-2B fire-time sequential `g_eval > 0.0 AND fit_raw >= 0.0`-gated `sect_support_2b` over live `cash_max` & `sect_auction_budget_rem[sid]`; `Diagrams.panel_payload()` & `_cancelled`), plus `:237` deprecated `presence_price` and all `#20` formula/constant entries (`:3252–3381`, `:7519–7564`) verified synced with `design/gdd/market.md`.
- **Minor Registry Housekeeping (`R6-N4`, non-blocking):** `entities.yaml:3301` (`phu_bao_collector_payout` `output_range`) lists Branch 3's `pool_balance`-capped upper bound while omitting Branch 1 off-continent's uncapped `[1, max(1, floor(0.60 * value_of))]` (already present in `:3302` `expression` and `market.md:381`).

### Round 5 Verification Summary (`1` Blocking · `4` Recommended · `6` Nice-to-Have)
#### Round 5 Blocking Items (`1 / 1` RESOLVED)
|R5 ID|R6 Status|Verification Summary|
|---|---|---|
|`R5-B1`|**RESOLVED**|`market.md:5, :187–188, :490, :493, :516–518, :534–536, :756 (AC-MK-13a (6)–(7)(d)), :770 (OQ #3j)` and `entities.yaml:3361` strictly scope un-gated `sect_support_est` to `T−2` Stage-2A pre-filtering before mirror duels run, while Stage-2B executes `O(1)` at fire time `T` sequentially per Lot `i` using exact `g_eval > 0.0 AND fit_raw >= 0.0`-gated `sect_support_2b` over live `cash_max` and `sect_auction_budget_rem[sid]` (algebraically identical to F7 `:517–518`: `min(V_npc, cash_max + B) == min(V_npc, cash_max + min(B, max(0, V_npc - cash_max)))` for all `V_npc >= 1, cash_max >= 0, B >= 0`). Verified in `python -I` on the Round 5 counterexample (`V_appraised = 10,000, reserve = 5,500, upgrade_cap = 0.79`): all `8` broke `g_eval == 0` collector Elders evaluate `sect_support_2b = 0 -> WTP_eff = 0 < 5,500` and are excluded cleanly while the `2` wealthy genuine buyers (`7,606`) clear the lot. Regression case `(d)` verified in `AC-MK-13a (7)` (`:756`).|

#### Round 5 Recommended Items (`4 / 4` RESOLVED)
|R5 ID|R6 Status|Verification Summary|
|---|---|---|
|`R5-R1`|**RESOLVED**|Stage-2A pre-filter affordability floor `floor(0.90 × max(lot.reserve, floor(0.55 × V_appraised)))` wired consistently across `market.md:187, :491, :756 (AC-MK-13a (6)–(7)(c)), :770 (OQ #3j)` and `entities.yaml:3361`; safe down to `V_appraised = 1` and closes `0.02×` no-reserve crowd-out without creating any player trap.|
|`R5-R2`|**RESOLVED**|`market.md:688`, `AC-MK-11a` (`:751`), and OQ #3(g) (`:770`) updated to live `src/ui/windows/game_window.gd:99–100` (toggled in `show_view()` `:124–138`), keeping header `HSeparator` at `:51` untouched and reclaiming `~16 px` (`6 + 4 + 6`). Verified against live `map_screen.gd:1061–1065`, `rosewood_theme.gd:593–594`, and `window_host.gd:45–74`: leaves `~295–300 px` scrollable row viewport (`+35–40 px` over `>= 260 px` floor; even conservative `370 - 110 = 260 px` holds).|
|`R5-R3`|**RESOLVED**|`market.md:417` and OQ #3(g) (`:770`) queue syncing live `assets/data/ui_hud.json:7` `"resource_box_width_compact": 100 → 112` (`hud.md:277`) with `resource_box.gd:32–34, 100–106` baseline citations and `60 / 52 px` compact chrome/text override (`+10 px` clear of worst-case `<= 42 px` VI `"9,9Th"`/`"999C"`). Verified Z1 top-bar total horizontal fit at `1280×720` (`~1,185–1,215 px <= 1,228 px`).|
|`R5-R4`|**RESOLVED**|`market.md:5, :194–195, :756 (AC-MK-13a (2)), :770 (OQ #3j)` and `entities.yaml:3361` specify attaching `Diagrams.panel_payload()` (`rating_service.gd:693–695`) to clone `B`'s `build["diagram"]` and checking `_cancelled` inside `_run_mirrors`, verified against live `rating_service.gd:692–695` and `season_batch.gd:84, 98, 194, 221, 255, 262`.|

#### Round 5 Nice-to-Have Items (`6 / 6` RESOLVED)
- **`R5-N1` RESOLVED:** `WorldEconomy._sync_regions()` refresh + `Market.restock_raw()` lazy fallback cleanly added (`:59, :770`; minor `gd` parameter implementation note in `R6-N7`).
- **`R5-N2` RESOLVED (minor OQ wording nit in `R6-N1`):** `entities.yaml:3317` (`52 px`) and `:3361` (`R5-B1`/`R5-R1`/`R5-R4`) are already applied on disk; OQ #2(j) (`:769`) just still labels the completed Round 5 delta `"pending"`.
- **`R5-N3` RESOLVED:** F7 Variables table rows (`sect_auction_budget_rem`, `sect_support_est`, `sect_support` [`sect_support_2b`]) added at `:534–536`; `(hammer if player won)` added at `:570`; `"shortest Euclidean distance to m.hub_tile"` standardized at `:59, :738, :770`.
- **`R5-N4` RESOLVED:** Shifted line citations verified exact against live code (`ui_windows.json:35`, `inventory_window.gd:168–170, 188–189`, `game_window.gd:219–226`, `game_session.gd:702`).
- **`R5-N5` RESOLVED:** `/ux-design` `GameWindow.use_side(290)` responsive carry-forward note added at `:688`.
- **`R5-N6` RESOLVED:** `AC-MK-05b` (`:738`) explicitly splits Sub-case (a)/(b); `AC-MK-08a` (`:743`), `AC-MK-08c` (`:745`), `AC-MK-08d` (`:746`), and `AC-MK-11a` (`:751`) carry `[Phase C1/C2]` tags.

### Quantitative & Audit Checks (Round 6)
- **Formulas (`8 / 8` PASS, `[systems-designer]`):** F1–F8 all verified free of division-by-zero, negative/infinite degeneracy, rounding drift, and `fee_eff > hammer` inversion (`player_reserve >= listing_fee` guarantees `seller_net >= 0`, `gap == 0` at every boundary).
- **Property Tests (`python -I`):** F1 (`100,000` random cases incl. `#30` `haggle_prices` clamp) = `0` arbitrage fails, `0` `0.792` breaches; F8 (`1,000` randomized multi-lot trials incl. adversarial All-In-Lot-1 + Unsold-Lot-2 spend-and-default) = `0` conservation fails, `0` negative balances; Option A `grade.value_mult` across all `22` live bases in `assets/data/items_artifacts.json` = `0` G2→G3 or cross-tier inversions; F5 Z1 Compact Graded exact integer tenths (`<= 5` chars VI / `<= 4` chars EN); `R5-B1` Stage-2B counterexample = `0` broke-Elder crowd-out.
- **Acceptance Criteria (`30 / 30` PASS, `[qa-lead]`):** `4/4` Part A (`AC-MK-01..04`) + `26/26` Part B (`AC-MK-05a..15`) verified deterministic, measurable, properly typed, phase-tagged, and aligned with live tests/code.

### Findings
#### Blocking Issues (Required Before Implementation — 0 Items)
- none

#### Recommended Revisions (0 Items)
- none

#### Specialist Disagreements
- none (`6 / 6` specialists and `creative-director` unanimously `APPROVED` with `0` Blocking and `0` Recommended items)

#### Nice-to-Have / Housekeeping Notes (7 Items — Non-Blocking, Fold into OQ #2 / Phase C1)
- **[NICE-TO-HAVE] `R6-N1` — `market.md:769` (OQ #2(j)):** Flip `"serial Round 5 delta pending (R5-B1, R5-R1, R5-N2)"` to `"Round 3–5 sync DONE"` since `design/registry/entities.yaml:3317` (`52 px`) and `:3361` (`sect_support_2b`, `0.55×` Stage-2A floor, `Diagrams.panel_payload()`, `_cancelled`) are already updated on disk `[economy-designer, game-designer, systems-designer, qa-lead]`.
- **[NICE-TO-HAVE] `R6-N2` — `market.md:629` (Dependencies table):** Update Spirit Beasts (`#19`) status from `Designed (#19)` to `Approved (#19)` (`Approved (#16, #17, #18, #19)`) `[game-designer]`.
- **[NICE-TO-HAVE] `R6-N3` — `market.md:155` (Rule 10 Ch. 2A Pavilion Pawn):** Split parenthetical wording to `"recycled by the Pavilion / absorbed by black-market brokers (respectively), both marked destroyed_year = year"` so `T2 grade <= 1` junk is not grouped under black-market brokers `[game-designer]`.
- **[NICE-TO-HAVE] `R6-N4` — `design/registry/entities.yaml:3301` (`phu_bao_collector_payout` `output_range`):** Include Branch 1 off-continent uncapped `[1, max(1, floor(0.60 * value_of))]` alongside Branch 3's `pool_balance`-capped bound (matching `:3302` `expression` and `market.md:381`) `[systems-designer]`.
- **[NICE-TO-HAVE] `R6-N5` — `market.md:417` (Formula F5):** Note compact `ResourceBox` uses Z1 HUD threshold `compact_below: [1600, 900]` (`assets/data/ui_hud.json:38–41`, `map_screen.gd:1380–1383`), distinct from Z6's `compact_width: 1500` (`ui_windows.json:7`) `[ux-designer]`.
- **[NICE-TO-HAVE] `R6-N6` — `market.md:682, :689` (UI Requirements):** Update `window_host.gd:222` → `window_host.gd:267–272` (`_step()` stale-history `{"gone": true}` handler; `:222` is `current()`) `[ux-designer, godot-specialist]`.
- **[NICE-TO-HAVE] `R6-N7` — `market.md:59, :770` (OQ #3(a)):** Note passing `gd: GameData` into `WorldEconomy._sync_regions(gd, db)` (`src/gameplay/economy/world_economy.gd:552`) when refreshing `m.primary_market_place_id` so it can read `cfg.shop.w_place` `[godot-specialist]`.

### Senior Verdict `[creative-director]`
I agree fully with all `6/6` specialists (`0` Blocking, `0` Recommended, `0` Disagreements). Every Round 5 finding (`R5-B1`, `R5-R1..R4`, `R5-N1..N6`) is cleanly resolved, `8/8` formulas and `30/30` ACs pass rigorous verification, and `design/gdd/market.md` strongly delivers its xianxia Two-Tier Market player fantasy and all 5 Game Pillars without arbitrage, conservation leaks, or UI/engine contradictions. None of the `7` minor housekeeping/citation notes (`R6-N1..N7`) warrant promotion. Preserve the XL Phase C1 / Phase C2 delivery split, the pre-coding ADR and `/ux-design` specs, and the `#13` Option A + `#15` repeatable `T2–T4` pill Hard Prerequisites before coding. **Final Senior Verdict: APPROVED.**

### Verdict: APPROVED
Reviewed-Content-Hash: design/gdd/market.md 1a92f51f36e449c14a7212324f9b7253f9fcb5a8 Reviewed-Content-Hash: design/registry/entities.yaml 1bafc2dd46d04652e2f3c4935d5b0df434b3f4fa Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md 0d5c4dcc483b33644f5b56cdab81c88107bf843c Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320 Reviewed-Content-Hash: design/gdd/spirit-beasts.md fc37bd896defd12e1681bddaf7aaf2838901e892
