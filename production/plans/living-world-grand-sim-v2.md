# Living World Grand-Sim v2 — Worktree Thread Handoff & Master Plan

- **Prepared:** `2026-12-16`
- **Target Branch:** New T3 Worktree branch (e.g. `t3/living-world-grand-sim-depth`) created from `origin/main` (`bc3ccf12a`)
- **Critical Isolation Rule:** Another thread is actively working on `main` (`C:\Users\xphuo\IdeaProjects\my-game`). **NEVER write to or commit on `main`.** First verify `git branch --show-current` is NOT `main` and that your working directory is the isolated T3 worktree.
- **Autonomy Grant:** The user is asleep and granted full overnight autonomy for this branch (waiving ask-first file-write prompts for this campaign; commit clean Conventional Commit slices on the worktree branch; **do NOT push to remote**). Follow `use-the-full-time-budget.md` — never stop early on a `"not yet"` verdict.

---

## 1. User Mandate & Target Bar

> *"I want to have a detail world simulation. Such that even a special cast character's life is interesting. The history of the world is also interesting. The player could go into observer mode, give events, resource and influence the world as god mode, and still have fun with the simulation, the world still goes on."*
>
> *"Learn from games like CK2, CK3, Victoria 3, EU4, EU5, etc. to really make the world feels nice to watch. Derive a plan, split into stories, do them in a proper process with reviews after each, and report back in the morning. Keep iterating: when finished, spawn a fresh clean-room subagent asking the initial question again (what % are we at per criterion, what is missing, what to add) and repeat until we reach that level."*

### Starting Baseline on `origin/main` (`bc3ccf12a`) — **76% Blended Overall**
| Criterion | Baseline % | Key Verified Gaps |
|---|---:|---|
| **1. Detailed World Simulation** | **88%** | `0.43%` commons-pool reserve dips (`pool_min_seasons_cover = 0.000s`); Seed 23 `HT` tail `6–7`; thin clan/bloodline lineages; minor sects don't rise into Great Sects. |
| **2. Special Cast Character's Life** | **72%** | Bursty pacing (`0.75y` median during arcs vs `18.5y` `p95` / `36.25y` `p99` lulls; `27%` arc timeouts); only `32` arc variants (`~141×` repetition over 200y); no structured Memories, trait evolution, or non-arc personal milestones. |
| **3. World History** | **78%** | `Y0–1350` is `~90%`, but `Y1350+` is `~60%` (cyclical, flat eras, no Dynamic Named Ages, no Great Power/Hegemony shifts, no permanent Ruins/Battlefields from fallen Great Sects or mega-battles, no Historical Ledger graphs). |
| **4. Observer Mode** | **80%** | Feature-complete (`~92%`) but slow (`~55%`): `10×` ratings-ON release throughput `~1.58–2.26 s/s` vs `>= 4.0–4.5 s/s`; no CK3 Character Finder; missing Political Realms / Live Dramas / Titans & Relics / Legacy & Ruins map lenses. |
| **5. God Mode (Events, Resources, Influence)** | **76%** | 19 precision ops + 5 Story Seeds + Possess/Detach (`~90%`), but lacks Storyteller world-rule dials (`~45%`), Create-a-Cultivator, map-drop relic lures, Found/Shatter Sect, and Bless Bloodline. |
| **6. Fun & Replayability While World Goes On** | **65%** | Proven 200y stability + post-1349 generation handoff, but needs grand-strategy watchability, anti-repetition prose, speed, and iterative clean-room re-audits. |

---

## 2. Worktree Bootstrap & Standing Studio Rules

1. **Read First (Every Session):**
   - `C:\Users\xphuo\.claude\projects\C--Users-xphuo-IdeaProjects-my-game\memory\MEMORY.md` (especially `use-the-full-time-budget.md`, `han-viet-terminology.md`, `llm-parked.md`, `fixed-world.md`, `map-centric-ui.md`, `placeholder-for-missing-art.md`).
   - `production/session-state/active.md` (tail lines `1450–1549`).
   - `.agents/rules/subagent-routing.md`, `.agents/rules/test-runner.md`, `.agents/rules/ui-code.md`.
2. **Worktree Native DLL Check:**
   - `bin/windows/fight_core*.dll` and `bin/windows/world_core*.dll` are gitignored (only `bin/*.gdextension` are tracked).
   - Before running any Godot tests or soaks in the new worktree, check if `bin/windows/*.dll` exist; if missing, copy them **read-only** from `C:\Users\xphuo\IdeaProjects\my-game\bin\windows\` into `<worktree>/bin/windows/`.
   - Copy this handoff's Master Plan into `<worktree>/production/plans/living-world-grand-sim-v2.md` as your tracked plan record on the branch.
3. **Orchestrator & Model Routing:**
   - Parent thread = **Orchestrator only** (delegation, gating, verification summaries, commits). Call `orchestrator_capabilities` once at thread start.
   - **Substantive work (design, coding, UI, fixing):** `delegate_task` on `antigravity` / `gemini-4-neon` with `options: {"thought_level": "high"}` (note: check quota via `swarm(action="models")` — Gemini 4 Neon was at `20%` as of `2026-12-16 00:45`; keep lanes crisp and avoid wasted retries).
   - **Mechanical / sync / small housekeeping:** `antigravity` / `gemini-4-hydrogen` (`"medium"` or `"high"`, never `"low"`).
   - **Independent blind reviews & Clean-Room Re-Audits:** `claudeAgent` / `claude-opus-5-5` (`effort: "high"`). **Never use Claude for code/fixing unless the user explicitly overrides that rule.**
4. **Hard Technical Guardrails:**
   - `ADR-0002` (determinism: zero `session.rng` draws — domain-prefixed `RngUtils.stable_hash` streams only).
   - `ADR-0006` (`GameQuery` deep-copy reads + allowlisted `GameSession` mutations; `"WorldDB"` banned in `src/ui/`).
   - `ADR-0010` (100% EN/VI L10n; `run_l10n_ci.py` + `check_player_prose_tokens.py` = 0 errors; `TextNorm.fold()` search).
   - `ADR-0011` (`SAVE_VERSION = 3` backward-compatible additive defaults; zero new `WorldDB` tables; `< 250 KiB` gz added).
   - Rosewood & Brass Art Bible (`1280×720` & `1920×1080`, `>= 300 px` map corridor, `TooltipLayer` only, **zero raw Unicode emojis/dingbats** — reuse `assets/icons/ui/badge_*.png` + `Control._draw()` charts/trees).
   - **Windows PowerShell hygiene:** Never run bare `grep` or `bash -c 'grep'` via `run_command`; use PowerShell `Select-String`, `python -I`, or `read_file`.
   - **Default GdUnit4 runner:** `python -I tools/run-tests-balanced.py <paths...> --jobs 8` (never call `GdUnitCmdTool.gd` directly).

---

## 3. Unanimous 6/6 Swarm Council Architecture, UX & Economy Lock

All 6 seats (`@game-designer`, `@grand-strat-tester`, `@ux-designer`, `@lead-programmer`, `@economy-sim-tester`, `@qa-lead`) converged **6/6** on the exact contracts below:

### 3.1 Persistence & Schema (`SAVE_VERSION = 3`, `0` New Tables, `< 250 KiB` gz Added)
- **`world:w_storyteller_rules`:** Clamped scalar dials (`0.5×–2.0×` mortality, breakthrough, Qi, war; `0.5×–2.5×` arc tempo, crisis frequency) + 3 presets (*Peaceful Dao*, *Turbulent Jianghu*, *Cataclysmic Chaos*). S4 `~5k` living anchor + asymptotic `HT >= 5` dampener stay active unless explicit sandbox `bypass_caps` latches `sandbox_latched = true`. Mutated exclusively through `GodModeOps` (`state_revision` bump).
- **`people[pid]["memories"]` (cap `16`):** Compact `{yr, s, kind, ref_id, key, params}` tuples (betrayals, duel wins, tribulation scars, relic claims, sect falls, forged arts/clans); S11-stripped on dead strangers. Bounded trait evolution (`<= 1` shift per `15y` per NPC) biases `Formula B` ambitions.
- **Lull-Breaker 2-Beat Personal Milestones (`S8.3`):** Track `seasons_since_life_beat` on Tier-0/1/watched NPCs; after `12s` (`3y`) quiet, ramp up (near-certain by `28s`/`7y`) a lightweight **2-beat mini-scheme (`Intent -> Outcome`, 3–6 seasons)** inside `S8.3` (zero arc-slot contention): *Forge Signature Art/Relic*, *Take Protégé*, *Usurp Elder Seat*, *Found Branch Clan*, *Seclusion Trial*, *Ruin Pilgrimage*. Caps: `<= 1` forged art/relic/clan per NPC (`<= 128` dynamic techniques globally), cost burned via `MoneyLedger.burn(..., "milestone_forge")`, cultivation bonus `<= +8%`.
- **Lazy Compositional Prose (`src/gameplay/world/prose_composer.gd`):** Pure stateless resolver. Persist only compact `{comp_id, slots}` (`family, beat, motive, trait_tag, place_id, relic_id, mem_kind, realm, sect_id`); expand EN/VI at `GameQuery` time via `Loc` (zero save bloat, live EN↔VI switching).
- **`world:w_world_ledgers` Additive Extensions:**
  - `eras`: 6 Dynamic Named Age archetypes (*Warring Sects*, *Immortal Ascendance*, *Golden Trade*, *Demon Tide*, *Waning Qi*, *Great Compact*), `35–75y` cadence (`min 30y`), mild `±10–20%` world modifiers.
  - `great_powers`: Top-6 ranked Great Sects (promotion/demotion cap `<= 9` Great Sects globally; coalition friction when `#1 > 1.5× #2`).
  - `ruins`: Permanent map Landmarks/Ruins from fallen Great Sects, mega-battles, and Hóa Thần falls (cap `64` map / `128` ledger, `places[id]["status"] = "ruined"`, detached from active markets/links, delve payouts strictly from enclosing `stash:` or floored `pool:`).
  - `dao_lineages`: Blood & Master-Disciple (*Sư Môn*) lineages (cap `<= 128`, modest inheritable bonus `<= +8%` cult / `+3%` breakthrough, Dynasty Renown).
  - `annual_series`: Columnar Spring time-series (`<= 500` pts, `< 25 KiB` gz, downsample oldest to 5y if `> 500y`): Global (`year`, `living_pop`, `realm_counts[5]`, `births`, `deaths_nat`, `deaths_viol`, `money_supply`, `gdp_turnover`, `avg_price_idx`, `commons_min_cover`, `auction_vol`, `active_wars`, `active_arcs`, `era_id`) + Top-8 Sects/yr (`[sect_id, treasury, members, power_score, regions]`).
- **`save["frontend"].observer_auto_pause` (`ADR-0007`):** Add `era_shift` and `great_power_shift` toggles inside existing Z1 Auto-Pause popover (`0 px` extra Z1 width).

### 3.2 `GameQuery` Read Contracts (`ADR-0006`)
- `GameQuery.find_characters(s, filters, sort, page)` — `< 8 ms` (`< 6 ms` cold / `< 0.5 ms` cached via per-`state_revision` flat index + `TextNorm.fold()`, `50`-row page).
- `GameQuery.world_ledgers(s, {"tab": "ledger"})` — `< 3 ms` (serves `annual_series` + Top-8 Sects + Great Powers + active Era in one call).
- `GameQuery.map_lens_data(s, lens_id)` — `< 5 ms` (cached `{place_id -> {tint, score, pin_kind, ref_id}}` for all 4 new lenses).

### 3.3 Economy & Conservation Guardrails (`|gap| < 1e-5`, `pool_min_seasons_cover >= 2.0s`)
- **3-Part Commons-Pool Fix (`S0.2`):**
  1. Persist `m["pool_reserve_floor"] = reserve_mult * maxf(comm_actual, comm_pre_est)` in `WorldMoney.season()`.
  2. Raise `WorldEconomy._flows()` (`world_economy.gd:2388-2389`) reserve floor to `(reserve_mult_f + 1.0) * maxf(comm_est, m.last_comm_paid)` (`3.02×`) so imports don't leave pools right on `2.02×` before `1.0×` commons payouts hit.
  3. Route `EventResolver` (`event_resolver.gd:2101, 3426`) and `QuestService` (`quest_service.gd:2064, 2093`) `pool:` debits through `MoneyLedger.transfer_above_floor()` (overflow -> `stash:` or truncate; `|gap| == 0`).
- **HT Pyramid Guard (`S0.2`):** Gentle asymptotic NPC breakthrough dampener when `living_ht >= 5` (`0.35×` at `5`, `0.10×` at `6`; **excludes player mortal breakthrough** so `ape5` Gate 3 is untouched; bypassed only under explicit sandbox `bypass_caps`).
- **6 New `GodModeOps` (+ `5 -> 10` Story Seeds incl. *Spark Coalition*):**
  1. `set_storyteller_rules` (clamped dials, `sandbox_latched`)
  2. `create_cultivator` (cap `<= 32`, `MoneyLedger.mint("npc:<id>", amt, "god_spawn")` `<= 1e6`, `sync_purse`/`sync_age`, stamps `born_year`)
  3. `drop_relic_lure` (cap `<= 64` unowned map relics, zero cash minted, `divine_touched`, `WorldLedgers` provenance, excluded from market basket supply)
  4. `found_sect` (`MoneyLedger.mint`/`transfer`, attaches to enclosing market or rebuilds `mk_links`)
  5. `shatter_sect` (settle/refund auction escrows `reserved_listing_fee`, atomically sweep `sect:`/`pool:`/`stash:` to conqueror or nearest active `pool:` else `MoneyLedger.burn(..., "sect_shatter")`, migrate regions, stamp permanent Ruin, enforce `>= 1` active market)
  6. `bless_bloodline` (zero cash minted, clamped `<= +8%` cult / `+3%` bt)

### 3.4 UI/UX Surfaces, Windows & 4 New Map Modes (`1280×720` & `1920×1080`, `>= 300 px` Map Corridor)
- **Zero new large painted art required:** reuse `assets/icons/ui/badge_*.png`, procedural `Control._draw()` Okabe-Ito colorblind-safe charts & lineage trees, and `MapView.set_strategic_lens()`.
- **New/Upgraded Windows:**
  1. `CharacterFinderWindow` (hotkey `F`, Z1 search icon + Z2 `Fd` slot): Living sorted by Realm/Power desc, 4 Quick Preset Chips (*Top Titans*, *Rising Prodigies*, *In Active Drama*, *Free Agents / Unmarried*), columns (Name, Realm, Sect, Age/Lifespan, Arc/Ambition, Memories, `[Watch/Locate/Intervene]`), `< 1600 px` clamp/tab-swap beside Drawer.
  2. `WorldLegendsWindow` Tab 6 `"ledger"` + Z1 **Dynamic Era Pill** (`<= 140 px`; Z1 Observer `720p` total `994 px <= 1,228 px`, `234 px` free): procedural multi-series charts (Realm Pyramid/Pop, Top-8 Sect Power/Territory, Spirit-Stone Economy) + Great Powers table.
  3. `CharacterWindow` Biography Upgrade: Memories timeline (`<= 16`), live **2-beat Ambition strip** (`"Ambition: Forging Signature Art (2/4)"`) with God-Mode meddle link, clickable `Control._draw()` **3-Gen Lineage / Master-Disciple Tree**.
  4. `GodModeDrawer` Tab 6 (`Rules & Forge`): 3 Storyteller presets, 6 clamped dials, Forge forms + map-click cursor mode (`pick_on_map_requested("province" | "tile_drop" | "sect")` with `36 px` Z1a pill, `Esc` cancels, `expected_state_revision` guard; cinnabar `#84191B` strictly on final irreversible commits).
- **4 New Map Lenses (10 Total, `Z4 <= 480 px` at `720p`):**
  - Z4 switches to **4 pinned buttons + `64 px` `[Lenses]` popover** (hotkeys `1–0`).
  - Observer Mode default launch lens: **`sect_realms`**. Pinned in Observer: `sect_realms | live_dramas | titans_relics | terrain`; popover adds `legacy_ruins` + existing 5 (`development`, `goods`, `diplomatic_war`, `market_auctions`, `qi_danger`).

---

## 4. Phased Story Plan & Hard Verification Gates

### Pre-Code Design Slice (Phase D0)
- Author new lean GDD `#52` (`design/gdd/dynamic-ages-and-lineages.md`); amend GDDs `#50`, `#51`, `#26`, `#28`; amend ADRs `ADR-0017`, `ADR-0014`, `ADR-0011`, `ADR-0007`; amend UX `design/ux/observer-and-chronicle.md`; update `design/registry/entities.yaml` (`registry.sh validate` = `0` errors) and `design/gdd/systems-index.md`.
- Quick independent review + commit cleanly on worktree branch.

### Phase 0 — Speed, Economy Invariants & Save Compaction
- **Story S0.1 (`10×` Observer Throughput):** Dirty-invalidated `FighterCompiler` profile cache across stride-4 batches, off-main-thread panel/pair planning, `AC-OG-25 >= 42/50` verification if `observer_season_fight_budget` tunes (`6000 -> 4000`), plus `S2_people` / `S7b_auctions` / `S8b_ties` / `S8.3` native wins.
  - *Hard Gate:* Uncontended release `10×` Observer `ratings=on` **`>= 4.0 s/s`** (stretch `4.5`), `WorldTicker.tick() <= 165 ms` mean / `<= 250 ms` p99, `S8.3 <= 15.0 ms`, `AC-OG-25 >= 42/50`, bit-identical native↔GDScript parity.
- **Story S0.2 (Pool Floor, HT Dampener & Y1400 Compaction):** Ship 3-part commons-pool fix + `HT >= 5` asymptotic NPC dampener (player-exempt) + slim dead stubs/non-news events + fix `tools/qa/phase4_gate2_soak.gd:691` `arc_climax` direct counter.
  - *Hard Gate:* `pool_min_seasons_cover >= 2.0s` (**0 dips**), `HT 2–5` on both S11 & S23, `MoneyLedger |gap| < 1e-5`, Y1400 `.sav <= 12 MiB` gz / `<= 45 MiB` UTF-8 / release load `<= 2.0 s`, `SAVE_VERSION = 3` legacy roundtrip PASS.
- **Phase 0 Gate:** Targeted GdUnit4 + 200y S11/S23 soak + **Claude Opus 5.5 blind review** -> fix P0/P1 on Gemini 4 Neon -> commit.

### Phase 1 — Cast Life Depth, Memories, 2-Beat Milestones & Anti-Repetition Prose
- **Story S1.1 (Storyteller Rules & Arc Pacing):** `world:w_storyteller_rules` (clamped dials + presets) + arc pacing tuning (`stage_cooldowns [3,4,4,3]`, `base_advance [0.30, 0.30, 0.28, 0.45]`, `stage_max_seasons = 16`, soft-pivot local resolution at season 10).
- **Story S1.2 (Memories, Trait Drift, 2-Beat Milestones & Dao Lineages):** `people[pid].memories` (`<= 16`, S11 dead-stranger pruned), bounded trait drift (`<= 1/15y`), `S8.3` lull-breaker 2-beat mini-schemes (`Intent -> Outcome`, 3–6s, `MoneyLedger.burn`), named Blood/*Sư Môn* `dao_lineages`.
- **Story S1.3 (Lazy `ProseComposer` EN/VI):** Stateless `src/gameplay/world/prose_composer.gd` expanding `{comp_id, slots}` at `GameQuery` time across EN & VI (`assets/data/l10n/{en,vi}/...`).
- **Phase 1 Gate:** 200y S11/S23 soak verifying watched-cast **`p50` `3.0–6.0 yr`**, **`p95 <= 14.0 yr`**, arc timeout `< 10%`, `>= 6` distinct memories per `>= 100y` cast NPC, headline **Shannon entropy `>= 0.85`**, top-10 stem share `<= 8%`, exact dupes `<= 1.5%`, live EN↔VI switch, `run_l10n_ci.py` + `check_player_prose_tokens.py` = `0` errors + **Claude Opus 5.5 blind review** -> fix P0/P1 -> commit.

### Phase 2 — Post-1350 Dynamic History, Eras, Great Powers, Ruins & Ledger Data
- **Story S2.1 (Dynamic Ages, Great Powers & Permanent Ruins):** 6 Named Age archetypes (`35–75y`, `min 30y`), Top-6/cap-9 Great Powers with coalition friction, permanent Ruins/Landmarks (`<= 64` map / `<= 128` ledger, `status="ruined"`, market-detached, floored delve payouts).
- **Story S2.2 (`annual_series`, `GameQuery` DTOs & Smart Auto-Pause):** Columnar `annual_series` inside `world:w_world_ledgers`, cached `GameQuery.find_characters` (`< 8 ms`), `world_ledgers(tab="ledger")` (`< 3 ms`), `map_lens_data` (`< 5 ms`), plus `era_shift` & `great_power_shift` auto-pause triggers.
- **Phase 2 Gate:** 200y soak verifying `>= 3` Dynamic Eras (`>= 1` post-Y1350), `>= 2` Great Power shifts, `>= 2` permanent Ruins, `GameQuery` latency tests, Smart Auto-Pause deterministic tests + **Claude Opus 5.5 blind review** -> fix P0/P1 -> commit.

### Phase 3 — God-Mode Storyteller & Creative Toy Box
- **Story S3.1 (6 New `GodModeOps` & 10 Story Seeds):** Implement `set_storyteller_rules`, `create_cultivator`, `drop_relic_lure`, `found_sect`, `shatter_sect`, `bless_bloodline`, and expand Story Seeds `5 -> 10` (incl. *Spark Coalition*). Conservation + 20-season post-op fuzz test (`|gap| < 1e-5`).
- **Story S3.2 (`GodModeDrawer` Tab 6 `Rules & Forge` & Map-Click Tools):** Implement Drawer Tab 6, map-click cursor mode (`province`/`tile_drop`/`sect` + Z1a `36 px` pill, `Esc` cancel, `expected_state_revision`), EN/VI L10n, `crawl_ui.gd` (`god_mode_drawer:tab_rules_forge`, `map_click_target_banner`), live Vulkan screenshots (`1080p`/`720p`, EN+VI).
- **Phase 3 Gate:** Conservation fuzz + `crawl_ui.gd` + Vulkan screenshots + L10n CI + **Claude Opus 5.5 blind review** -> fix P0/P1 -> commit.

### Phase 4 — Grand-Strategy Windows, 4 New Map Lenses & Full Release Gate
- **Story S4.1 (`CharacterFinderWindow` `F`):** Z6 panel, Z1/Z2 launch, 4 Quick Preset Chips, `TextNorm.fold()` search, `< 1600 px` clamp/tab-swap arbitration.
- **Story S4.2 (Historical Ledger Graphs, Z1 Era Pill & Biography Upgrade):** `WorldLegendsWindow` Tab 6 `"ledger"` procedural `Control._draw()` charts + Great Powers table, Z1 Dynamic Era Pill, `CharacterWindow` Memories + 2-Beat Ambition strip + clickable 3-Gen Lineage Tree.
- **Story S4.3 (4 New Map Lenses & Z4 Popover):** `sect_realms` (Observer launch default), `live_dramas`, `titans_relics`, `legacy_ruins`, Z4 4-pinned + `[Lenses]` popover (`<= 480 px` at `720p`, hotkeys `1–0`).
- **Phase 4 Final Gate:**
  - Extended `crawl_ui.gd` covering all 11 new P3/P4 screen & lens states (`1080p` + `720p`, EN + VI, `0/0/0/0`).
  - Live Vulkan Forward+ evidence bundle in `production/qa/evidence/grand-sim-v2/`.
  - Full GdUnit4 (`python -I tools/run-tests-balanced.py --all --jobs 8`), `run_l10n_ci.py`, `check_player_prose_tokens.py`, `registry.sh validate`.
  - Full 200y Observer + Mortal S11/S23 soak + `ape5` (`±5 pp`) + **Claude Opus 5.5 blind review** -> fix P0/P1 -> commit.

---

## 5. Clean-Room Blind Re-Audit Loop (Iterate Until All 6 Criteria `>= 92%`)

After Cycle 1 passes Phase 4 Final Gate, spawn a **fresh zero-context read-only blind auditor** (`claudeAgent` / `claude-opus-5-5`, `effort: "high"`) with NO prior framing, instructing it to inspect HEAD, raw 200y dumps (50 random Y1350–1400 headlines + 3 full cast biographies), `crawl_ui.gd` JSON, live Vulkan screenshots, and the end-to-end follow loop (`sect_realms` default -> `live_dramas` hotspot -> click -> Watch -> live Ambition/Memories progression in `CharacterWindow`), and answer:
1. *"Is our game at the level of a detailed world simulation where even a special cast character's life is interesting, world history is interesting, and the player can go into observer/god mode, give events/resources/influence, and still have fun while the world goes on?"*
2. *"Criterion by criterion, what % are we at now?"* (Anti-inflation rules: evidence-cited only; **hard `<= 75%` cap** on any conservation breach, `crawl_ui` P0, or `p50 < 2.0y`; any score `>= 90%` must explicitly name remaining flaws.)
3. *"What are we still missing, and what concrete items should Cycle N+1 add?"*

**Loop Rule:** If ANY of the 6 criteria scores `< 92%` (or real high-impact gaps remain), run **Cycle 2+** (Swarm Council delta -> bounded stories -> implement on Gemini 4 Neon High -> verify -> blind review -> commit -> fresh blind re-audit) until all 6 criteria clear `>= 92%` or time runs out. Update `production/session-state/active.md` and present a concise morning report with before-vs-after scores, commits, screenshots, and receipts.
