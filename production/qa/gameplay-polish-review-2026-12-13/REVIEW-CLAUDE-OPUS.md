# Gameplay Polish Review: Claude Opus (clean-room)

> Live `HEAD` `424313c4d` · 2026-12-13 · reviewer: Claude Opus 5.5 · read-only.
> **Clean room:** no other file in this folder was opened. Recent `production/session-state/active.md` and
> `production/todo.md` entries were not read. Evidence comes from `src/`, `assets/data/`, `design/gdd/`
> and `native/fight_core/` at `HEAD` only.
> **Scope:** gameplay (decisions, agency, pacing, buildcraft, combat feel, economy, living world).
> UI is covered only where it hides information a gameplay decision needs.
> **Rulings respected:** every fix below was checked against the 8 standing rulings. None proposes new
> caps, nerfs, start buffs, positions, terrain/weather conditions, pause/play, or an LLM dependency.
> **Method:** JSON values were measured with `python -I -X utf8 -c …` on live data. Code anchors were read
> in place. No Godot launch, no autoplay or test runs. No fights were simulated, so there are no
> fight-length claims. Section 5 lists what was **not** audited.

---

## 1. Executive Verdict & Strengths

**Verdict: no P0.** No core agency loop is broken. The game already has unusual systemic depth, honest
event odds, good long-run automation and a huge authored content pool. The highest-leverage polish is
**feedback and closure**:

- **Pre-commit outcome feedback:** a Đạo Đồ plan or gear swap shows stat sums, not what it does to fights.
- **Seclusion guards:** planned seclusion (bế quan) can outrun quest deadlines without a warning.
- **Endgame ceiling:** the sect ladder tops out at Elder (trưởng lão), short of the approved head seat
  and sect founding.
- **Build seeding:** build concepts are seeded by very little in-game guidance.

### Strengths to protect (do not break)

| # | Strength | Evidence |
|---|---|---|
| S1 | **Honest, stable combat odds.** Event-card odds come from 24 real fights on a keyed stream (no session RNG drift). The seed is keyed on the prep preset, so changing prep moves the odds. A Wilson interval is shown, not a false-precision %. | `src/gameplay/events/event_resolver.gd:1605-1650` (`preset_override`, `build_preset_key`, `ci_half_width`, `wilson_floor_pct`); `assets/data/combat_rules.json:28` |
| S2 | **Every combat event has a way out.** All 77 pulse templates with a combat choice also offer a non-combat choice. Every failure branch costs khí huyết (`khi_huyet_loss_pct` 77/77), and none carries a direct death effect. | Measured over `assets/data/events_templates.json` (224 templates; 639 choices = 284 none / 278 stat / 77 combat) |
| S3 | **Seasonal turn with real opportunity cost.** One focus per season. Free actions are taxed through `focus_yield_share`. Closed door trades a 1.2× rate for no events. | `src/ui/turn/turn_controller.gd:19-25,471-485`; `game_session.gd:1896-1898`; `cultivation_realms.json` `closed_door_efficiency 1.2` |
| S4 | **Stepped multi-season runs with sane auto-stops** (event, fight, breakthrough, edge-triggered bottleneck, lifespan, health < 50 %, player stop, companion alerts). A Check-focus gate escalates ignored urgent alerts before End turn. | `session_multi_runner.gd:486-509,697`; GUI path `map_screen.gd:4877-4879,12510-12521`; `map_screen.gd:11954-11970` |
| S5 | **Scarce, meaningful points.** About 566 points at the Hóa Thần peak (level 110) for 8,066 nodes (≈7 %). 11 starts; 58 keystones that each `closes` something (bounded by tier and closes, not caps). | `src/gameplay/cultivation/ladder.gd:118-133` + `cultivation_realms.json` `ladder`; `dao_do_map.json` kinds: small 5,487 / notable 1,759 / road 751 / keystone 58 / start 11 |
| S6 | **Plan-then-commit Đạo Đồ** (Plan / Apply / Reset, search, 9-point start previews, mastery staging, a raw→curved breakthrough-curve line). A **Build Pre-Flight strip** flags dead scoped mods (`matched_art_count`), stripped arts and win-condition gaps. | `src/ui/dao_do/dao_do_screen.gd:3-15,1010-1025`; `game_query.gd:4498-4503`; `build_preflight_analyzer.gd:3-15,347` |
| S7 | **Huge authored, LLM-free content.** 269 công pháp, 754 named items, 173 sets, 301 Ways, 668 arts, 50 diagrams, 224 pulse + 915 hook templates, 342 stories / 1,112 story events, 225 quest templates, 256 scripted world events, 36 NPC verbs. Per-template event cooldowns. | Counts from the named JSONs; `event_engine.gd:1450`; `events_budgets.json:19` (`default_cooldown_seasons 8`) |
| S8 | **Advisor as mentor, not autopilot**: dangers, the concrete next-breakthrough path, idle resources, plant plans, quest goals with seasons left and a "Tight deadline!" flag. A one-click prep preset. | `advisor.gd:1-17,1704-1760`; `advisor_plant_plan.gd`; `game_session.gd:4599` |
| S9 | **Sustain-first fight engine as ruled.** Fatigue from 60 s, 300 s limit → draw, Composed/Pressing readables, flight endings. | `combat_engine.json` `K.fatigue_start 60`, `K.time_limit 300`, `K.composed_after 2.0`, `K.pressing_after 1.0`; `fight_engine.hpp:334-347` |
| S10 | **Readable high-stakes moments.** Tribulation has a read-only preview (boss pool with weights, setup, escape-art warning) and a post-clear reward *choice*. Periodic auctions are announced 4 seasons ahead. | `game_session.gd:6840-6870,6940-6990` (doc comments of `tribulation_preview` / `claim_tribulation_reward`); `economy.json` `auction.auction_period_years 4`, `auction_announce_seasons 4` |

---

## 2. Top 10 Highest-ROI Gameplay Polish Wins

| Rank | ID | Title | Pillar | Player impact | Effort |
|---|---|---|---|---|---|
| 1 | **GP-02** | Project quest deadlines against the **planned** seclusion run (picker warning + `quest_deadline` auto-stop) | 1 · 5 | High: no surprise −8 lapses; keeps "snap awake when it matters" | S |
| 2 | **GP-01** | **Pre-commit outcome preview** for the Đạo Đồ plan and gear swaps (Δ Chiến lực), plus an on-demand **Benchmark** vs realm reference fighters | 2 · 3 | Very high: closes the PoE theorycraft loop | M |
| 3 | **GP-05** | Show the **shared 10 pp breakthrough-extras pool** in node cards and the plan (232 tree nodes feed it) | 2 | High: exposes a silent dead-stat trap on ~12 % of notables | S |
| 4 | **GP-04** | **Build Seeds**: an authored, linh-căn-keyed concept book plus a "toward this keystone" highlight | 1 · 2 | High for new players | M |
| 5 | **GP-07** | A **build-piece reward lane** for combat wins (today 12 of 454 combat successes pay an artifact or treasure; 0 pay công pháp, named or set pieces) | 3 · 2 | Medium-high: fights start feeding builds | M (data) |
| 6 | **GP-03a** | **Head seat** (tông chủ) by vacancy or trial (sects.md rule 28) | 4 · 5 | High endgame agency | M |
| 7 | **GP-09** | Hand **notable-homogeneity** data (594 `attack_pct` notables, 66 % unscoped) to the pending one-time content review | 2 | Medium: paths steer concepts | M |
| 8 | **GP-06** | Separate the respec pill from the purity pill (`tay_mach_dan` exists in no data) | 2 | Medium at Nguyên Anh+ | XS |
| 9 | **GP-10** | Differentiate **market stock by place kind** (5 kinds collapse to 2 profiles) | 5 | Low-medium: shopping trips become decisions | XS |
| 10 | **GP-08** | Make the quick **Mission** focus less flat and give the stipend meaning past Luyện Khí | 1 · 4 | Low-medium | S-M |

(GP-03b, founding a sect under rule 29, is effort L and sits behind Q3.)

---

## 3. Deep Gameplay Polish Findings

> Severity: **P0** = an agency or core loop is broken (none found). **P1** = high-leverage gap in a core
> pillar. **P2** = clear decision-quality or buildcraft friction. **P3** = small or quick polish.

### P1

#### GP-01 · No pre-commit outcome preview for tree plans and gear; one-sample practice (Pillars 2 · 3), P1, effort M

- **Player experience problem.**
  - A PoE-style player wants to see a planned change's effect *before* committing.
  - **Đạo Đồ plan:** shows only summed modifier lines and purity.
  - **Item compare:** shows ATK, DEF and a raw **modifier count**, so a swap that adds three scoped
    mods for your element reads the same as three dead mods.
  - Power (Chiến lực / rating) moves only *after* the commit, when the build re-rates.
  - **Practice Fight:** one fight per opponent per season on a fixed seed, so it is one sample, not a
    win-rate.
  - Prep presets are already well served (see S1); this gap is tree and gear.
- **Verified evidence.**
  - `src/gameplay/session/game_query.gd:4696-4737`: `dao_do_plan_summary` aggregates mod values and
    purity only.
  - `src/gameplay/items/item_card.gd:1067-1083`: `_build_compare` rows are
    `ATK`, `DEF` and `Modifiers` (count, via `_modifier_count` at `:1086-1091`). Rendered by
    `item_card_view.gd:653-700`.
  - `game_session.gd:9295-9301`: `_sync_and_rate` refreshes the rating after an action, i.e. post-commit
    only.
  - `game_query.gd:5228-5240`: `practice_fight` is "keyed on the two ids and the season, so it is the
    same every time". It is opened per NPC from the person card (`text_panel.gd:1465-1481`).
  - Reusable pieces already exist:
    - `CombatPower.compute` (`game_session.gd:9285-9289`).
    - The 24-sample keyed odds runner with Wilson CI (`event_resolver.gd:1584-1650`).
    - `combat_reference_fighters.json` (typical / top_end / top_end_the_tu by realm), already read by
      `fighter_compiler.gd:6` and `rating_ladder.gd:6`.
- **Root cause.** The fight read-models are wired to events and ratings, not to the build-editing
  surfaces on a *hypothetical* build.
- **Concrete polish fix (rulings-safe).**
  1. Add a pure-peek `GameQuery.build_delta(s, change)`. `change` is `{pending_nodes}` or
     `{equip: item_id, slot}`. It clones the player, applies the change, and returns Chiến lực before
     and after, plus per-mod `matched_art_count` (reusing Pre-Flight E9).
  2. Show the Δ in the plan Points tooltip and the compare strip. Replace the raw "Modifiers" count with
     "N mods matching your arts".
  3. Add an on-demand **Benchmark** button (Character window and Đạo Đồ): 24 keyed fights each vs
     `typical` and `top_end` at the player's realm. Show win % ± CI and median seconds, which gives
     sustain-is-king feedback (e.g. "wins, but at 140 s, deep in fatigue").
  4. Display only: no caps, no balance change.
- **Effort & risk.** M. CPU per click, so cache by `(build hash, season)` and keep Benchmark manual.
  Keep the clone pure (an ADR-0006 pure-peek test).

#### GP-02 · Seclusion can outrun quest deadlines without warning or stop (Pillars 1 · 5), P1, effort S

- **Player experience problem.**
  - The Time & Turn fantasy promises you can "snap awake the instant danger, an event, a ripe herb, or
    your own dwindling lifespan demands your hand" (`design/gdd/time-and-turn.md:61`).
  - A player with a comfortable quest (say 8 seasons left, so not "tight") who picks Bế quan for 5 years
    (the default, 20 seasons) gets no warning at commit and no stop during the run. They wake to a
    **lapsed** quest and a relationship hit.
- **Verified evidence.**
  - Stop set: `session_multi_runner.gd:486-509` (blocking event, fight, breakthrough, bottleneck,
    lifespan, health, player stop) plus `:697` (companion alert). There is no quest read.
  - Lapse: `quest_service.gd:1043-1050` (`season_idx >= dl_season` → `"lapsed"`). Penalty:
    `quest_rules.json:117` `fail_relationship_lapsed: -8`.
  - The Advisor's quest goal flags "Tight deadline!" only when the remaining stage seasons exceed the
    seasons left **now** (`advisor.gd:1721-1729`). The Check-focus escalation fires on those alerts
    (`map_screen.gd:11961-11966`). Neither compares against the *planned run length*.
  - The closed-door picker and `focus_comparison.gd` have no quest or deadline read (grep).
  - Default run length: `turn_controller.gd` `closed_door_years = 5`.
- **Root cause.** The ratified 9-value stop enum (`time-and-turn.md:153-162`) predates the quest
  deadline model. Only companions were retro-fitted as a stop source.
- **Concrete polish fix.**
  1. **Pre-commit:** in the Bế quan / Retreat picker, list active quests whose `deadline_season` falls
     inside the planned run ("Quest X lapses in 6 seasons, −8 with Y").
  2. **In-run:** add an edge-triggered `quest_deadline` stop at `deadline_season − (remaining stage
     seasons)`, suppressible per run like `lifespan_warning`.
  3. Optional opt-in watchlist (see Q4): sect war, a tied person's death, an announced auction.
  4. Stops stay at season boundaries, so there is no pause/play.
- **Effort & risk.** S. Requires amending the 9-value enum in `time-and-turn.md` / `hud.md`; a
  protected-review receipt may need a re-review.

#### GP-03 · The sect ladder ends at Elder; head seat and founding are unbuilt (Pillars 4 · 5), P1, effort M (a) / L (b)

- **Player experience problem.**
  - Sect politics (dials, wars, territory) is mostly *watched*. The player's promotion stops at Elder.
  - The refusal text promises the head seat "opens on the head's death or retreat, or by a trial", but
    no player path exists.
  - Founding a sect, the natural capstone of Cave Abode, Great Projects and disciples, is likewise
    absent. Late-game sect agency is three war-front verbs.
- **Verified evidence.**
  - `assets/data/sects_members.json:271`: `promotion` gates only `noi_mon` and `truong_lao`.
  - `src/gameplay/sects/sect_members.gd:449-455`: refusal text for the head seat.
  - `quest_service.gd:2059-2070`: quest rank changes refuse to reach `head_rank`.
  - Player diplomacy is `TRUCE | RALLY | ENVOY` only (`game_session.gd:9011-9019`).
  - No player-facing found-sect action exists (no `found_*` in `src/gameplay`). Only a `founder_id` read
    (`game_session.gd:9719`) and an `is_founded_sect_seat` flag (`query_great_projects.gd:471`) anticipate
    it.
  - Approved design: `design/gdd/sects.md:329-334` (rules 28-29).
- **Root cause.** Deferred scope. The prerequisites (sect treasuries paying missions at
  `game_session.gd:1900-1907`, pacts via `send_pact_envoy`, province buildings) now exist.
- **Concrete polish fix (phased).**
  1. **(a) Head seat, M:** when the head dies or retires and the player is an eligible Elder, raise a
     succession event. Contenders are the existing Elders, decided by standing plus a trial fight (GP-01's
     odds apply). Winning makes the player `tong_chu` and unlocks the dials as a season-costing "Sect
     Council" focus, per rule 28.
  2. **(b) Founding, L:** use rule 29's gates (realm, active-work abode density, stones, disciples) to
     create a vassal minor sect run by the existing NPC-sect sim. The fixed world is added to, never
     replaced.
- **Effort & risk.** `sects.md` is protected: build to the approved text and queue a re-review.

#### GP-04 · Little in-game seeding of build concepts (Pillars 1 · 2), P1, effort M

- **Player experience problem.**
  - "Builds are the game" needs an early *concept* (a scaling engine plus enablers). The tree has 8,066
    nodes, and there are 301 Ways and 269 công pháp.
  - In-game guidance is 8 one-shot contextual hints plus a 4-step First Steps checklist (focus, abode,
    market, practice). Neither explains build engines.
  - The start chooser lists the starts a root may use, with no concept or keystone pointer.
- **Verified evidence.**
  - `advisor_focus.gd:13+`: `ONBOARDING_HINTS` holds 8 hints. `session_advisor.json`
    `onboarding.hint_max_shows 3`.
  - `map_screen.gd:11608` area: the First Steps rows `focus / abode / market / practice`.
  - `game_session.gd:7351-7356`: `tree_starts` returns `{id, key, name, current}` only.
  - Design-side material exists but never reaches players: `design/builds/by-root/` has 41 root-keyed
    build files plus a README (e.g. `dual-earth-metal.md`: "The Iron Mountain", "The Ore Vein", …). No
    `src/` or `assets/data/` reference to them. `meta_codex.json` has 10 books, none on builds.
- **Root cause.** The build catalogue is a design staging artefact by decision ("builds separate from
  Đạo"). No player-facing distillation was authored.
- **Concrete polish fix (authored, no LLM).**
  1. Add a codex book **"Build Seeds" (Đạo Chủng)**: 2-4 seeds per linh căn. Each seed is
     `{name, engine idea, keystone id(s), 3-5 notable clusters, công pháp tags, set ids, upgrades to
     look for}`, distilled from `by-root/`.
  2. A "Seed" toggle in the start chooser and Đạo Đồ highlights the route to the seed's keystone. It is
     guidance only and never auto-allocates.
  3. One Advisor goal fires when a seed's enabler becomes obtainable (a showcase item, a quest reward).
  4. The weak tán tu (rogue cultivator) start is unchanged; seeds show routes, not power.
- **Effort & risk.** M (authoring plus a highlight layer). Keep seeds as *concepts* so they don't harden
  into "the" builds.

### P2

#### GP-05 · Tree breakthrough nodes saturate a shared pool the UI doesn't show (Pillar 2), P2, effort S

- **Player experience problem.**
  - 232 tree nodes (208 notables ≈ 12 %, plus 24 smalls) carry `breakthrough_chance`.
  - The Points tooltip shows the tree's own raw→curved value. It does **not** show that the curved value
    then competes in one **10 pp pool** with pill quality, ngộ tính, đạo tâm, items/events and the
    Tĩnh Thất pavilion.
  - With a good pill, the breakthrough half of most such notables adds nothing. Their other mod still
    works.
- **Verified evidence.**
  - `cultivation_rules.gd:264-289`: the pill-attempt extras are summed and clamped by
    `q_extras_ceiling_pp` (`cultivation_realms.json:192`, `= 10`).
  - Bare attempts skip all extras (`:260-263`), so tree breakthrough matters only on pill attempts.
  - Tree curve: `stat_sheet.gd:1263-1268` (`k·ln(1+S/k)`, `dao_do_tree.json:7` `k = 8`). The tooltip
    shows raw and curved only (`dao_do_screen.gd:1010-1025`; `game_query.gd:4498-4503`).
  - Measured node values: 201 notables at 0.8 pp, 6 at 0.6, 1 at 0.4; 24 smalls at 0.2.
  - Typical pre-tree fill:
    - Pill rank ≤ 3 (`items_recipes.json:13`) × 1.5 pp (`cultivation_realms.json:189`) = 4.5 pp.
    - Ngộ tính ~45-50 × 0.05 pp (`:190`) ≈ 2.3-2.5 pp.
    - Đạo tâm ~45-50 × 0.025 pp ≈ 1.1-1.25 pp.
    - Total ≈ 8 pp, leaving ≈ 2 pp of headroom, which three tree notables fill (2.4 raw → 2.1 pp).
- **Root cause.** Two stacked bounds (the curve and the shared pool). The pool is the user's balance
  choice and is not challenged here; the problem is that it is invisible where points are spent.
- **Concrete polish fix.**
  1. The node card and Points tooltip read the live pill-attempt Breakdown: "Breakthrough extras
     8.3 / 10 pp. This node: +0.6 raw → +0.0 with your best pill."
  2. Add the same flag to the Pre-Flight strip, which already flags dead scoped mods.
  3. The design choice is Q2.
- **Effort & risk.** S, display only.

#### GP-07 · Combat victories rarely pay build pieces (Pillars 3 · 2), P2, effort M (data)

- **Player experience problem.** "Every system serves builds", but a won event fight mostly pays generic
  currency, so fights feel like a toll rather than a hunt for the next piece.
- **Verified evidence.** Measured success effects over **all 454 combat choices**:

  | Source | Combat choices | Build-piece rewards | Generic rewards |
  |---|---|---|---|
  | `events_templates.json` | 77 | artifact 3, treasure 2, talisman 10, dao_glimpse 9 | tu_vi 35, material 32, linh_thạch 18 |
  | `events_hooks.json` | 90 | artifact 5, treasure 1, talisman 11, dao_glimpse 8, tree_point 1 | tu_vi 48, material 28 |
  | `events_stories.json` | 287 | treasure 1, talisman 3, pill 3, dao_glimpse 52 (stories lean on glimpses and progression) | tu_vi 156 |

  - Across all three: **artifact 8, treasure 4**. Công pháp, named item and set piece: **0**.
  - Not audited: whether killing via Mercy or dying NPCs' "Lost" items (`world_db.gd:2426`, found again
    through Explore, `game_session.gd:1970-1990`) give an indirect build-loot channel.
- **Concrete polish fix.**
  1. Add a `build_piece` effect: `{pool: named | set_piece | cong_phap | diagram_manual, tag_bias,
     rarity_offset}`. It draws from catalogue items whose tags overlap the winner's top scoped tags
     (`StatSheet.scoped_lines()`).
  2. Retrofit it to the ~20 highest-danger pulse combats and the `on_fight_end` hooks (71 templates).
  3. Bound it by rarity tier and template weight, never by a player cap.
- **Effort & risk.** M. Watch the item faucet through the existing W pricing.

#### GP-09 · Notable homogeneity (Pillar 2), P2, effort M

- **Player experience problem.** Long walks read as "more attack %" rather than steering a concept.
- **Verified evidence** (`dao_do_map.json`):
  - 1,735 / 1,759 notables carry exactly 2 mods.
  - `attack_pct` is on **594** notables (34 %), then `khi_huyet_pct` 255, `breakthrough_chance` 208,
    `crit_chance_pct` 191.
  - Only **1,170 / 3,492** notable mods are tag-scoped (≈ 34 %).
  - Effects live on 12 notables plus 58 keystones.
- **Root cause.** v5 content was filled to per-point W targets (`dao_do_tree.json:10` `w_target 2.58`), where a
  global `attack_pct` is the easiest way to meet the value budget.
- **Rulings check.** Modifiers stay plain numbers; no new Effects; no caps.
- **Fix.** Feed this measurement into the **pending one-time Đạo Đồ content review** (by ruling, content
  is reviewed once at the end) as a target: re-scope ~30-40 % of global `attack_pct` notables to their
  cluster's tags at equal W. Do not rewrite v5 now. Layout hashes stay; only `content_sha256` changes.
- **Effort & risk.** M (authoring).

### P3

#### GP-06 · The respec pill is the purity pill (Pillar 2), P3, effort XS

- **Evidence.**
  - `dao_do_tree.gd:28-32`: `RESPEC_PILL_IDS := ["tay_tuy_dan", "tay_mach_dan"]`, and
    `_consume_respec_pill` (`:818-836`) takes the first match.
  - `tay_mach_dan` exists in **no** `assets/data/*.json`. `tay_tuy_dan` is
    `{"type": "purity", "value": 6, "max_uses": 3}`, price 430 (`items_recipes.json`).
  - The UI names the pill ("Use 1× Tẩy Tủy Đan", `assets/l10n/ui/en.po:15841`) but not its purity role
    or the uses left.
  - Stone respec costs `[20, 120, 800, 5000, 30000]` by realm (`dao_do_side_trees.json`), so the pill
    path matters at Nguyên Anh and Hóa Thần, where purity pills are precious.
- **Root cause.** The dedicated pill id was reserved in code but never authored.
- **Fix.** Author `tay_mach_dan` (recipe plus rarity) and drop `tay_tuy_dan` from `RESPEC_PILL_IDS`. Or
  add "(purity pill · N uses left this life)" to the button tip.

#### GP-08 · The quick Mission focus is flat; the stipend fades (Pillars 1 · 4), P3, effort S-M

- **Evidence.**
  - `game_session.gd:1874-1934`: `mission()` pays base × realm scale × multiplier × focus share, with
    `injury_chance 0.1` and no choice. Richer work exists elsewhere (the quest board and
    `quest_mission`, `game_session.gd:8444`, `quests_window.gd:704`), but the season-focus button stays
    a flat grind.
  - Stipend vs mission: `session_actions.json:17-23` × `sect_base_income 10` gives 10 / 80 / 600 /
    4,000 / 30,000 LT per season. `:241-247` stipend gives 12 / 80 / 200 / 1,300 / 10,000 per **year**,
    i.e. 30 % / 25 % / 8 % / 8 % / 8 % of one season's mission.
- **Root cause.** The focus predates the quest system and was never re-pointed at it. The stipend is
  per realm, not per rank.
- **Fix.**
  1. At a sect HQ, the Mission focus offers 1-2 short sect quests from the existing `offer_from_sect`
     next to "Quick mission".
  2. Scale the stipend by rank, or pay part of it as contribution, so promotion has a felt passive
     reward.

#### GP-10 · Market stock by place kind collapses to 2 profiles (Pillar 5), P3, effort XS

- **Evidence.** `session_actions.json:69-183`: by measured dict compare, `town`, `sect_hall` and
  `minor_seat` are identical, and `market` and `city` are identical. Only `village` and `great_seat`
  differ.
- **Root cause.** The rows were copied as placeholders.
- **Fix.** Give each kind a lean, using tiers and weights only:
  - Sect halls: diagrams, manuals and talisman patterns.
  - Minor seats: storage and pills.
  - Cities: blueprints and eggs.
  - Markets: consumables and materials.

#### GP-11 · Sect diplomacy costs are hard-coded and flat (Pillar 4), P3, effort XS

- **Evidence.**
  - `sect_politics.gd:47-54`: `_TRUCE_CONTRIB_COST 200`, `_TRUCE_STONE_COST 300`, `_RALLY_STONE_COST 120`,
    `_ENVOY_CONTRIB_COST 150`, `_ENVOY_STONE_COST 200`.
  - Rally needs inner-disciple (nội môn) rank or higher (`:43`, `:3330-3335`). At Nguyên Anh (mission ≈ 4,000
    LT/season) these costs are trivial, so the verbs carry no economic weight late.
  - Breaks `.claude/rules/gameplay-code.md` (data-driven values).
- **Root cause.** Prototype constants never migrated to data.
- **Fix.** Move them to `sects_members.json` `politics`, scaled by realm or rank.

---

## 4. Strategic Open Questions for the Game Director

1. **Mid-fight agency or deeper pre-fight prep?** Fights are fully pre-resolved playback
   (`src/ui/fight/fight_screen.gd:10-11`: "The outcome is fixed before playback"). Phù Bảo guards are
   already conditional, pre-committed triggers. Pick one:
   - **(a)** Keep the pure autobattler. Invest in GP-01 feedback and richer prep.
   - **(b)** Extend the guard grammar from talismans to a few *arts* ("hold art X until foe Pressing and
     own linh lực < 40 %"). It stays pre-committed, so seeded odds survive.
   - **(c)** True mid-fight input. It breaks stable odds (S1) and the playback model.

   Recommendation: (a) now, (b) as an experiment.
2. **Shared breakthrough pool vs tree nodes (GP-05).** Pick one:
   - Move the tree term outside the 10 pp extras pool (its log curve stays the bound). The macro targets
     0.70/0.70/0.30/0.20 must be re-checked.
   - Keep it inside and re-scope most of those 208 notables in the content review.
   - Keep both and ship only the diagnostics.
3. **Endgame identity.** Sect Head and Founder (GP-03, a season-costing management layer), or perpetual
   wanderer whose capstones are Great Projects, auctions and tribulations? The answer decides how much of
   the sect sim the player ever touches in a 1,000-2,000-year life.
4. **How interruptible should seclusion be?** Beyond the quest stop (GP-02), each soft stop protects
   agency but erodes "let years sweep by". Pick one:
   - Opt-in watchlist.
   - A fixed short list.
   - No more stops, plus a richer post-run digest of what was missed.

---

## 5. Coverage & Limits

| Area | Depth | Notes |
|---|---|---|
| Season loop, focuses, multi-run stops, Advisor, Check-focus | **Read** | `game_session.gd` actions, `turn_controller.gd`, `session_multi_runner.gd`, `advisor.gd` quest goals, `map_screen.gd` gate |
| Đạo Đồ data, points, respec, plan tooltip, breakthrough formula | **Read + measured** | `dao_do_map.json` full scan; `cultivation_rules.gd`, `stat_sheet.gd`, `ladder.gd`, `dao_do_tree.gd` |
| Events (pulse / hooks / stories) combat choices, odds | **Measured** | Success/failure effect counts; `event_resolver.gd` odds and resolve |
| Quests deadlines / lapse | **Read** | `quest_service.gd` season end, `quest_rules.json` |
| Sects promotion / diplomacy | **Read** | `sect_members.gd`, `sect_politics.gd` diplomacy, `sects.md` rules 28-29 |
| Fight engine | **Constants + loop entry only** | No fights simulated; no fight-length or balance claims |
| Fight screen / prep | **Header + playback model only** | Mid-fight agency raised as Q1, not as a defect |
| Tribulation, auctions, Great Projects, economy | **Data shape + doc comments only** | Listed as strengths S10; decision functions not audited |
| Cave abode, alchemy, herb fields, formations / diagrams, talismans, beasts / insects, pill effects | **Not audited** | Only counts (`crafting_diagrams.json` 50 diagrams, `cost_lt [80…220000]`, growth 1.8) |
| World ticker, provinces, travel / discovery, relationships, succession / karma | **Not audited** | Headers only |
| Tooling note (not a gameplay finding) | | Sim-level `cultivate(n)` / `closed_door(y)` (`game_session.gd:1765-1777,1829-1840`) have no bottleneck break. The GUI uses the stepped runner, but `debug_console.gd:1290` and `autoplay.gd:424` call them directly, so balance probes may waste post-bottleneck seasons. |
