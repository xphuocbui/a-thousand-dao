# Guidance Layer (Tầng Chỉ Dẫn — Cố Vấn, Biến Động & Truy Vấn)

> **Reverse-documented & Targeted Redesign** — reverse-documented from `src/gameplay/session/advisor.gd`, `src/gameplay/session/state_snapshot.gd`, `src/gameplay/session/game_query.gd`, `src/gameplay/events/event_resolver.gd`, `src/ui/greybox/map_screen.gd`, `assets/data/session_advisor.json`, `assets/data/ui_hud.json`, `docs/architecture/adr-0006-game-session-facade.md`, `design/ux/hud.md`, and `design/ux/interaction-patterns.md` on `2026-11-29` at baseline commit `e05ec249`, and extended with user-ratified redesign rulings (**Q3–Q4**) and **7 bundled Part B bug-fix & contract alignments** closing `combat.md` OQ `#7`, `formations.md` OQ `#8`, `debug-terminal.md` OQ `#2`, and queuing the onboarding amendment to `game-concept.md:276`.
> **Status**: Designed (Hybrid Reverse-Doc + Targeted Redesign — ready for `/design-review`)
> **Creative Director Review (CD-GDD-ALIGN)**: APPROVED (Self-Check) 2026-11-29 — verified on disk across all 8 sections against `game-concept.md` Pillars 1–5 & Anti-Pillars: every Player Fantasy moment is backed by concrete Part B rules (strictly read-only Guidance & Query Layer keeping all numbers bounded and transparent; full live `B_remaining` & staggered Plant Plan with delegated one-click Apply Plan turning lifespan scarcity into legible planning; Foreseen trial-fight odds vs. Ambush/Blind qualitative rating bands preserving preparation tension without spoilers; dual Foreseen/Ambush formation diagram presets serving build expression; Paradox/PoE "teach where it is used" contextual hints honoring unrigged lives; zero hidden-knowledge leaks; zero state or RNG side effects)
> **Author**: user + agents (game-designer, systems-designer, lead-programmer, ux-designer, qa-lead, creative-director)
> **Last Updated**: 2026-11-29
> **Last Verified**: 2026-11-29
> **Implements Pillar**: Pillar 1 (Your Dao, Your Name), Pillar 2 (Every Number Is Bounded and Visible), Pillar 3 (Power Is Built, Not Given), Pillar 4 (Every Season Counts), Pillar 5 (A World That Remembers)

## Summary

The Guidance Layer (*Tầng Chỉ Dẫn*, `#35`) is the **ADR-0006 three-module read-only presentation boundary** — **`Advisor`**, **`StateSnapshot`**, and **`GameQuery`** (`src/gameplay/session/`) — that translates live headless simulation state into actionable alerts, deterministic forecasts, clean state deltas, and deep-copied screen views for both the Godot 2D Game UI (`#37`) and the Debug Terminal (`#36`), while also serving as the policy oracle for the Balance Simulation Harness (`#33` `autoplay.gd`). Every function in `#35` is strictly **read-only**: it never mutates `WorldDB`, never alters `GameSession.to_dict()`, never advances `session.rng`, and never returns a live `WorldDB` record. This Hybrid GDD pairs the **Part A Live Baseline (`e05ec249`)** — cataloging **`9` surfaced defects (`GL-B01..GL-B09`)**, including a critical GUI event-card crash (`game_query.gd:185`), four reverse `GameQuery -> TerminalViews` layer violations, live-record leaks, herb-planning double-counting, and stale v1 system calls — with a **Part B Targeted Redesign (Phases B1–B4)** incorporating all user-ratified rulings (**Q3–Q4**) and **7 bundled contract alignments**: **(Q3a)** locking `#35` as the complete ADR-0006 3-module read-only Guidance & Query Layer owning structured localizable Alerts/Warnings/Opportunities (HUD Z1a Alert Row, Z5 End-Turn reminder/Check-Focus escalation, Terminal `goals`/`menu`), deterministic Focus Previews & Risk Bands (`hud.md:573–625`), Decision/Action Previews, and unified `StateSnapshot` Deltas (Terminal `Δ`, GUI resource boxes, toasts, Season Summary), while `#37` Game UI owns layout, snooze/mute persistence (`ADR-0007`), toast animation, and window routing; **(Q3b)** Paradox/PoE contextual *"teach where it is used"* onboarding hints linking into the in-game Wiki (`F1`/`W`) under a profile **`new_player_hints`** toggle (ON on Life 1, OFF by default on Life 2+), with **NO forced tutorial scenario and NO rigged first-life spiritual-root roll** (queuing amendment to `game-concept.md:276`); **(Q3c)** the full Realms (`#8`) Plant Plan computing live `B_remaining` (live planted plots + held ripe/young herbs + Formula B companions without multi-element or main-herb double-counting), optimal staggered multi-plot schedule, manual-sow downgrade warning, `+1` plot delta preview, next `herb_growth_pct` step hint, `h <= 0` guard, and a read-only plan payload executed via a delegated `GameSession` one-click Apply Plan action / optional Field Automation toggle; **(Q4a)** closing `combat.md` OQ `#7` & `AC-CB-64` by keeping keyed deterministic trial fights (`odds_samples = 24`, cached once per card, passing `situation`, `ground_tags`, and Alarm Array step-up) with `%` + confidence band for **Foreseen** fights, showing **Qualitative `#44` Rating Comparison Bands ONLY** (`Overwhelming / Favored / Even / Risky / Deadly`, zero trial-fight spoilers, zero main-thread fight sim) for **Ambush/Blind** fights, and deleting the retired `CombatPower.duel` / `ratio_exponent` fallback completely; **(Q4b)** closing `formations.md` OQ `#8` with separate `Character` default active combat formation diagram (*trận đồ*) presets for Foreseen vs. Ambush/Blind fights; plus unifying lifespan warnings (`0.10` warn / `0.03` or `<= 5y` urgent), cutting all `4` `GameQuery -> TerminalViews` calls (closing `#36` OQ `#2`), migrating `Advisor` across all approved modern systems (`#7`, `#11`, `#16`, `#18`, `#19`, `#20`, `#21`, `#22`, `#25`, `#26`, `#39`, `#47`), fixing all `9` baseline bugs, and preparing structured localization keys for `#34` while preserving 100% backward compatibility for `#33` `autoplay.gd` and `#36` Terminal.

> **Quick reference** — Layer: `Presentation` · Category: `UI` · Priority: `Vertical Slice` · Key deps: `Data-Driven Config (#1), Deterministic Simulation Core (#2), World Database (#3), Time & Turn (#4), Save/Load (#5), Character Stats (#7), Realms & Bottlenecks (#8), Đạo Đồ (#10), Progression Edges (#11), Codex & Karmic Carryover (#12), Spirit Herbs & Spirit Fields (#14), Alchemy (#15), Artifact Refining (#16), Formations (#17), Talismans (#18), Spirit Beasts & Spirit Insects (#19), Market & Spirit Stone Economy (#20), Combat (#21, #21a), Heavenly Tribulation (#22), Event Engine (#23), Travel & Map (#25), Sects & Missions (#26), NPC Interaction & Dialogue (#30), Quests (#31), Balance Simulation Harness (#33), Localization (#34), Debug Terminal (#36), Game UI (#37), The Way (#39), Power Rankings (#44), Cave Abode (#47)`

## Overview

In *Ten Thousand Daos*, mastery comes from understanding how dozens of interlocking systems — spiritual root (*linh căn*) purities, Spirit Field (*Linh Điền*) aging schedules, alchemy (*luyện đan*) odds, Cave Abode (*Động Phủ*) slot upkeep, combat formation diagrams (*trận đồ*), Spirit Beasts (*Linh Thú*) and Spirit Insects (*Linh Trùng*), regional Market (*Phường Thị*) auctions, and Heavenly Tribulation (*Thiên Kiếp*) waves — compound under finite lifespan (*thọ nguyên*). A system that hides its math breaks Pillar 2 (*Every Number Is Bounded and Visible*); a system that plays the game for the player breaks Pillar 3 (*Power Is Built, Not Given*).

**The Guidance Layer (`#35`)** solves this tension cleanly through three strictly read-only `RefCounted` modules sitting directly beside `GameSession` (`docs/architecture/adr-0006-game-session-facade.md`):

1. **`Advisor` (`src/gameplay/session/advisor.gd`):** Evaluates the current `GameSession` and emits prioritized, structured Alerts/Warnings/Opportunities, deterministic Decision/Action Previews (full Realms `#8` Plant Plan & `B_remaining`, breakthrough/lifespan/pill/Đạo marginal-gain previews, Foreseen trial-fight odds vs. Ambush/Blind qualitative rating bands, Formation Diagram preset notices), deterministic Focus Previews & Risk Bands (`hud.md:573–625`), knowledge-filtered navigation helpers, and contextual first-use onboarding hints.
2. **`StateSnapshot` (`src/gameplay/session/state_snapshot.gd`):** Captures a lightweight, deep-copied before/after snapshot of player-facing state and computes flicker-free, structured state deltas (`StateSnapshot.diff`) powering the Debug Terminal `Δ` change-line, Game UI top-bar seasonal resource arrows (`▲/▼`), free-action toasts, and the Season Summary diff block.
3. **`GameQuery` (`src/gameplay/session/game_query.gd`):** Provides the sole ADR-0006 read facade for every shipped screen in `src/ui/`, returning deep copies built for each window (places, characters, inventory, markets, sects, abode, Đạo Đồ [the skill tree], formations, quests, tribulation, codex, succession, pending events, and focus previews) with zero direct `WorldDB` or `TerminalViews` coupling.

**Clear Separation from Game UI (`#37`):** System `#35` computes *what is true, what changed, what matters, what it predicts, and which wiki/window target it concerns*. System `#37` (`src/ui/`) owns *how it is rendered* (HUD zones, alert icon layout, snooze/mute persistence under `ADR-0007`, toast animation timing, panel history, and window routing).

This GDD uses a **Hybrid Reverse-Document + Targeted Redesign** structure:
- **Part A — Live Baseline (`e05ec249`):** Documents shipped behavior across `advisor.gd` (`776` lines), `state_snapshot.gd` (`124` lines), `game_query.gd` (`2,428` lines), `event_resolver.gd` (`fight_odds`), `map_screen.gd` (`_refresh_boxes` & `--menu-roundtrip`), `session_advisor.json`, and `ui_hud.json`, cataloging **`9` verified defects (`GL-B01..GL-B09`)**.
- **Part B — Targeted Redesign (Phases B1–B4):**
  - **Phase B1 (Critical Crash, ADR-0006 Purity, & Boundary Hardening):** Fix `GL-B01` (`game_query.gd:185` nonexistent `combat_odds` crash via unified choice preview helper), remove all `4` `GameQuery -> TerminalViews` reverse calls (`GL-B06`, closing `#36` OQ `#2`), fix `GL-B02` (`have = 0`), `GL-B03` (away-from-home harvest/plant + `#33` Formula 3 reserve fix), `GL-B04` (multi-element/main-herb double-count + alchemy cauldron fuel check), `GL-B05` (deep-copy `herb_ground_for` + `MapKnowledge`/`TravelGrid` navigation), `GL-B07` (enemy guard, delete `CombatPower.duel` fallback per `AC-CB-64`, fix `mercy` CLI & `life_over` Continue-mode succession routing), `GL-B08` (`MapScreen` `-1` unrated power delta spike + `"name"` check), and unify lifespan thresholds (`0.10` warn / `0.03` or `<= 5y` urgent).
  - **Phase B2 (Structured Localization Schema, Full Realms `#8` Plant Plan, & Q4 Combat Odds / Formation Presets):** Introduce structured localizable Alert/Delta records (preserving 100% `#33`/`#36` backward compatibility); implement live `B_remaining`, staggered multi-plot Plant Plan, manual-sow downgrade warning, `+1` plot delta, next `herb_growth_pct` step hint, `h <= 0` guard, and read-only plan payload + delegated `GameSession.apply_plant_plan()` action; ship Q4 Foreseen (`odds_samples = 24`, cached once per card, full `situation`/`ground_tags`/Alarm Array parity) vs. Ambush/Blind Qualitative `#44` Rating Band (`Overwhelming / Favored / Even / Risky / Deadly`) and separate Foreseen vs. Ambush/Blind Formation Diagram presets on `Character` (closing `combat.md` OQ `#7` & `formations.md` OQ `#8`).
  - **Phase B3 (Modern System Migrations & Extended `StateSnapshot`):** Migrate `Advisor` across `#20` Market (ban Tier-1 breakthrough scans, add `T−4..T` Auction & Claim Box alerts, fix regional `market_price_estimate`), `#19` Spirit Beasts & Spirit Insects (remove v1 `feed_cost`, add Overload/Injured/Unfed/Advance/Evolve alerts), `#11` Progression Edges (`{use_talisman, burn_life}`, Cap `#22`/`#23`, `co_duyen_left`), `#22` Tribulation (readiness & escape-art warning), `#7` (`AC-CS-50` per-pill toxicity, talent refusal, pre-NS `tam_ma > 20`), `#21` (`advisor_min_ehp_ratio = 1.25` zero-qi eHP warning), `#39` The Way (unused glimpse, curved marginal gain, shared-minor dead end), `#47` Cave Abode (unpaid upkeep, fading works, pending raise, `max_grade`, `MapWorks`, Cap `#14` remote arrays/fields), `#16`/`#18` Refining/Natal/Talismans, and `#26` Sects offers/threats; extend `StateSnapshot` with `age` burn detection, sect contribution/standing, abode/beast changes, and localized skill keys.
  - **Phase B4 (Focus Previews, Risk Bands, Check-Focus Escalation, & Contextual Onboarding Hints):** Implement deterministic `hud.md:573–625` Focus Previews, 5-tier Risk Bands, `Check focus` escalation (`reminder_escalate_seasons = 2`), and the Paradox/PoE `"teach where it is used"` contextual onboarding hint engine (`new_player_hints` ON Life 1, OFF by default Life 2+, linking directly to Wiki `F1`/`W`).

## Player Fantasy

You open your Spirit Field (*Linh Điền*) in the first spring of Foundation Establishment (*Trúc Cơ*) with a hundred years left on the clock: the Guidance Layer does not play for you, nor does it bury you in guesswork — it lays out the staggered three-plot Plant Plan (`K-K-C / K-C-K / C-K-K`), shows `B_remaining = 3` brews before your lifespan (*thọ nguyên*) expires, warns you before you manually sow a layout that would yield `0` pills instead of `2`, and shows that `+4%` herb growth unlocks a fourth brew, letting you click **Apply Plan** or adjust every plot yourself (Pillar 2, Pillar 3, Pillar 4). Seasons later, when you challenge a Core Formation (*Kết Đan*) rival in a **Foreseen** duel, the event card displays your exact `71% (±18%)` trial-fight odds with your Foreseen combat formation diagram (*trận đồ*) preset armed; when raiders spring a midnight **Ambush** on the road, the card refuses to spoil the fight and instead flashes a cold *Risky* qualitative danger band while silently snapping to your carried Ambush diagram preset — unless your Cave Abode's active Alarm Array (*Cảnh Giới Trận*) catches them at the gate and turns their ambush into a Foreseen fight (Pillar 1, Pillar 2). Every End Turn settles with a crisp, flicker-free change-line (`Δ`) and Z1a alert icons catching fading abode upkeep, a Great-Seat Auction opening in four seasons, or a heart demon (*tâm ma*) level one failure away from blocking Nascent Soul (*Nguyên Anh*) — and on your very first unrigged mortal life, unobtrusive one-line hints appear only at the exact moment you first meet tooltip pinning, a bottleneck (*bình cảnh*), or Đạo Đồ (the skill tree), linking straight into the Wiki (`F1`/`W`) and stepping quietly out of the way on Life 2 (Pillar 2, Pillar 5).

## Detailed Design

### Core Rules

1. **Scope, Layer Boundary, & ADR-0006 Read-Only Purity Contract (Q3a, Bundled `#3`).**
   - **Module Ownership (`src/gameplay/session/`):** System `#35` owns all three read-only modules beside `GameSession`:
     - `Advisor` (`advisor.gd`): structured Alerts/Warnings/Opportunities, Decision & Action Previews (Plant Plan, `B_remaining`, breakthrough/lifespan/pill/Đạo previews, unified event choice odds & qualitative combat bands, Formation Diagram preset notices), Focus Previews & Risk Bands, knowledge-filtered navigation helpers, and contextual onboarding hint triggers.
     - `StateSnapshot` (`state_snapshot.gd`): immutable state capture (`take`) and structured flicker-free diffs (`diff`) feeding Terminal `Δ`, HUD top-bar deltas, free-action toasts, and Season Summary.
     - `GameQuery` (`game_query.gd`): deep-copy read facade for every shipped screen in `src/ui/` (including `pending_event`, `resources`, `focus_previews`, `plant_plan`, and window views).
   - **Boundary with Game UI (`#37`):** `#35` produces pure, locale-keyed data payloads. `#37` (`src/ui/`) owns all visual layout, widget rendering, snooze/mute state persistence (`ADR-0007` `"frontend"` save block / ConfigFile), toast fade timing, focus-baseline UI state display, and window navigation routing.
   - **Boundary with Debug Terminal (`#36`):** `#36` retains its `ADR-0006` Decision 5 raw-access exemption for dev/cheat commands, while consuming `Advisor.goals()`, `Advisor.actions()`, `Advisor.choice_odds()`, `Advisor.breakthrough_odds()`, and `StateSnapshot.take()/diff()`. Conversely, **no file in `src/gameplay/` (including `GameQuery`, `Advisor`, and `StateSnapshot`) may reference `TerminalViews`, `TerminalIO`, `TerminalApp`, or any `Node`/UI class** (closing `debug-terminal.md` OQ `#2`, fixing `GL-B06`).
   - **Absolute Read-Only Purity (`ADR-0006` Decisions 1, 3, & 6):**
     1. Calling ANY function on `Advisor`, `StateSnapshot`, or `GameQuery` MUST leave `session.to_dict()` and `session.rng.state` **bitwise identical** before and after the call (`tests/unit/session/session_reads_test.gd`).
     2. Every returned Dictionary or Array MUST be a **deep copy** (`duplicate(true)` or freshly constructed) — NEVER a live `WorldDB` record (`db.get_record`), `Character` reference, or live service object (fixing `herb_ground_for` in `GL-B05`).
     3. Never call `RatingService.ensure()` or `RatingService.refresh_person()` inside `#35`; always peek stored ratings (`RatingService.peek_person` / `db.get_record(RatingService.TABLE, id)`).
     4. Frontends MUST NOT call any `#35` read while a `BackgroundCall` session job is active (`ADR-0006` Decision 6; HUD inert + `TooltipLayer.busy`).

2. **Structured Localizable Alert & Delta Schema + `#33`/`#36` Backward Compatibility (Bundled `#4`).**
   - **Canonical Structured Alert Record (`Advisor.alerts(s)` & `Advisor.goals(s)`):** Every alert/goal emitted by `Advisor` carries the full structured schema ready for Localization (`#34`) and HUD Z1a (`#37`), alongside backward-compatible fields for `#36` Debug Terminal and `#33` Balance Harness:

     | Field | Type | Values / Format | Consumer |
     |---|---|---|---|
     | `id` | `String` | Stable unique key (e.g. `"lifespan"`, `"event"`, `"mercy"`, `"auction_soon:<place_id>"`, `"swarm_overload"`, `"pre_ns_tam_ma"`) | HUD snooze/mute, Terminal, Tests |
     | `kind` | `String` | Alert family for `"mute this kind"` (`interaction-patterns.md:319`), e.g. `"lifespan"`, `"health"`, `"toxicity"`, `"heart_demon"`, `"breakthrough"`, `"field"`, `"alchemy"`, `"abode"`, `"market_auction"`, `"claim_box"`, `"companion"`, `"formation"`, `"dao"`, `"tribulation"`, `"sect"`, `"quest"`, `"gear"`, `"money"` | HUD Notification Settings (`#37`) |
     | `group` | `String` | `"blocking"` \| `"warning"` \| `"opportunity"` (`interaction-patterns.md:316`) | HUD Z1a grouping & sorting (F1) |
     | `severity` | `String` | `"urgent"` \| `"warn"` \| `"goal"` \| `"tip"` | Terminal styling, HUD critical pulse, F1 sort |
     | `title_key` | `String` | Stable localization key (`"alert.lifespan.title"`, etc.) | Localization (`#34`), Game UI (`#37`) |
     | `body_key` | `String` | Stable localization template key (`"alert.lifespan.body"`) | Localization (`#34`), Game UI (`#37`) |
     | `params` | `Dictionary` | Typed scalar interpolation map (`{"left_y": 8.5, "cap_y": 100}`) — never pre-baked prose | Localization (`#34`), Breakdown tooltips |
     | `icon_key` | `String` | Semantic icon ID mapped in `ui_hud.json` (`"hourglass"`, `"alert_event"`, `"cauldron"`, `"auction_gavel"`, `"beast_paw"`, etc.) | HUD Z1a Alert Row |
     | `target_window` | `String` | Canonical window/screen route (`"character"`, `"abode"`, `"alchemy"`, `"field"`, `"dao_do"`, `"dao"`, `"beasts"`, `"market"`, `"formations"`, `"sect"`, `"quests"`, `"inventory"`, `"event"`, `"tribulation"`, `"succession"`, `""`) | HUD click routing (`#37`) |
     | `target_subject` | `String` | Subject ID (place ID, beast ID, quest ID, recipe ID, tab key, or `""`) | HUD click routing (`#37`) |
     | `snoozable` | `bool` | `false` for `group == "blocking"` (and `lifespan` urgent); `true` otherwise | HUD Z1a right-click/Delete snooze |
     | `escalate_seasons` | `int` | `0` (never escalates) or `>= 1` (default `reminder_escalate_seasons = 2` for cost-growing ignored alerts) | HUD Z5 `Check focus` escalation (F1) |
     | `cli_command` | `String` | Debug Terminal command (e.g. `"breakthrough"`, `"harvest 0"`, `"mercy"`, `""`) | Debug Terminal (`#36`) |
     | *Compat aliases* | `String` | `text` (rendered fallback string from `body_key` + `params`), `command` (= `cli_command`), `action` (short label) | 100% backward compat for `#36` & existing tests |

   - **Strict `#33` `autoplay.gd` & `#36` Terminal Compatibility Guarantee:** All existing public static signatures consumed by `tools/balance/autoplay.gd` (`recipe_for_tag`, `ingredient_status`, `best_pill`, `next_plant`, `choice_odds`, `can_work_here`, `nearest_work_place`, `next_hop`) and `src/debug_terminal/` (`goals`, `actions`, `progress`, `breakthrough_odds`, `choice_odds`, `StateSnapshot.take`, `StateSnapshot.diff`) remain intact with additive new keys only — never breaking existing field names (`ok`, `chance`, `text`, `command`, `action`, `ready`, `gather_at`, `price`, `b`, `years_first`, `p_brew`).

3. **Unified Lifespan Warning Thresholds, Z1a Alert Grouping, & Z5 Escalation (Q3a, Bundled `#5`).**
   - **Single Lifespan Threshold Contract (Formulas F4):** Retires `session_advisor.json`'s legacy fixed `lifespan_warning_years = 15` (which contradicted `ui_hud.json:4`'s `lifespan_warn_share = 0.10` and warned too late at Nascent Soul / Deity Transformation while firing at 15% of Qi Refining!). Both HUD Z1 Lifespan Box (`map_screen.gd:1308`) and `Advisor` read one unified rule from `session_advisor.json` (mirrored to `ui_hud.json`):
     - **`urgent` (not snoozable, amber-red/urgent alert + Z5 Check-Focus once):** remaining lifespan share `left / L_cap <= lifespan_urgent_share (0.03)` **OR** absolute remaining years `left <= lifespan_urgent_years (5.0)`.
     - **`warn` (snoozable, HUD Z1 hourglass amber mark + Z5 Check-Focus once when first entered):** not `urgent` AND `left / L_cap <= lifespan_warn_share (0.10)`.
   - **Alert Grouping & Overflow Folding (`hud.md:241, 705–712`, Formulas F1):** Alerts sort strictly by `group` (`blocking` → `warning` → `opportunity`), then `severity` (`urgent` → `warn` → `goal` → `tip`), then stable registration order. Blocking alerts (`event`, `mercy`, `perk_pick`, `succession`) are **never** snoozable, **never** mutable, and **never** hidden — overflow blocking alerts fold into their own `"+N !"` blocking chip while non-blocking overflow folds into `"+N"`.
   - **Z5 End-Turn Reminder Pip & `Check focus` Escalation (`hud.md:255, 592–594`, Formulas F1):**
     - Non-escalating reminders (`escalate_seasons = 0`: unspent Đạo Đồ points, unused Dao Glimpse, idle gear, affordable upgrades) show in the Z5 reminder pip without blocking End Turn.
     - Cost-growing ignored alerts (`escalate_seasons = reminder_escalate_seasons = 2`: matured breakthrough herb unharvested, tight quest deadline, unpaid Cave Abode upkeep with `fade_clock >= 1`, unfed Spirit Beast / Insect Colony at unrest risk, Auction opening at `T−1..T` with player consignment/watch) escalate into a Z5 **`Check focus: <reason>`** stop once ignored for `2` consecutive seasons (tracked in `#37` session/frontend state; suppressed if the player explicitly muted that alert `kind`).

4. **Full Realms (`#8`) Plant Plan, Live `B_remaining`, & Read-Only Apply Plan Handoff (Q3c, fixing `GL-B02`, `GL-B03`, `GL-B04`).**
   - **Live `B_remaining` & Staggered Multi-Plot Schedule (`Advisor.plant_plan(s)` — Formulas F2, `canh-gioi.md:627–630, 757–769`):** Replaces the empty-plot-only `brew_plan()` stub with full live plot-state planning for the next breakthrough pill recipe (and generalized for any target recipe):
     1. **Zero-Growth Guard (`canh-gioi.md:617`):** When `h <= 0.0` (`herb_growth_pct <= -100%`), immediately return `b_remaining = 0`, `years_first = INF`, `p_none = 1.0`, `zero_growth = true`, and a clear warning (`"No herb can ripen at current growth (h = 0)"`) with zero division.
     2. **Exact Held & Planted Accounting (Zero Double-Counting, fixing `GL-B02` & `GL-B04a`):**
        - Fix `advisor.gd:546` (`var have: int = int(have_e)` instead of `var have: int = 0`).
        - Count held **ripe** main herbs (`age >= min_age`, `plot < 0`) first and reserve those exact item IDs so they can **never** also count toward any companion element requirement.
        - Count held non-main herbs toward companion element-value entries (`ing.element`, `ing.value`) using **per-instance greedy reservation** (most-constrained / single-element herbs allocated first; each physical herb item ID consumed at most once across all distinct element requirements of a recipe — eliminating multi-element double-counting!).
        - Count **currently planted** herbs (`plot >= 0`, excluding `Frozen` plots per `spirit-herbs.md` Rule 6) at their exact remaining ripening time `max(0.0, target_age - h.age) / h` on their current plot, and count held **young** main herbs (`age < min_age`, `plot < 0`) as priority transplants needing only `min_age - y.age` remaining herb-years once planted!
     3. **Optimal Staggered Multi-Plot Schedule:** Packs all unfulfilled main herbs and Formula B companion tasks (`Alchemy.companion_ages`) across the `n_plots` active plots (starting from each plot's live occupied load) and orders each plot's queue in **staggered rotation** (e.g., `K-K-C / K-C-K / C-K-K` at `FE → CF`) so recipes `1, 2, ..., B_remaining` complete at the earliest possible `T_1, T_2, ..., T_B` under `canh-gioi.md`'s attempt-counting rule (`Y_climb_rem`, `Y_refill`, `L_cap - season_len`).
     4. **Manual-Sow Downgrade Warning (`canh-gioi.md:766–769`):** Expose `Advisor.evaluate_manual_sow(s, plot_index, herb_or_item_id) -> Dictionary` scoring `B_manual` with that manual plot choice fixed against optimal `B_remaining`. Whenever `B_manual < B_remaining`, emit an explicit pre-sow warning (`"This layout brews %d; the plan brews %d (%.0f%% pill failure risk)"`) before committing.
     5. **`+1` Plot Delta Preview & Next `herb_growth_pct` Step Hint (`canh-gioi.md:817–819`):** Compute `plus_one_plot_b = B_remaining(n_plots + 1)` (showing `"+1 plot: +X brew(s)"` when `> B_remaining`) and exact raw `next_growth_step_pct` needed to push `B_remaining → B_remaining + 1` through `#7`'s `k = 10` log curve (showing `"Next brew step: +X% herb growth"` when finite, or `"Attempt-time capped (refill time limits brews)"` when lifespan/refill — not ripening — is the binding constraint).
     6. **One-Click Apply Plan & Optional Automation Toggle (Strictly Read-Only Advisor!):** `Advisor.plant_plan(s)` returns a pure, deep-copied action queue `recommended_steps: [{op: "harvest" | "plant_item" | "plant_seed", plot: int, target_id: String, cost_lt: int}]` plus total `seed_cost_lt` and `can_apply_now` (`at_home or has_cap14`). A separate **`GameSession.apply_plant_plan()` (`## Action.`)** consumes that plan to harvest ripe plan herbs and plant empty plots in one click (and optionally powers a per-field **Automation Toggle** [`interaction-patterns.md:671`] executing at season start within a player-set stone budget, logged in Season Summary). `Advisor` itself performs **zero** writes.

5. **Combat Event Choice Odds (Q4a — closes `combat.md` OQ `#7` & `AC-CB-64`) & Unified Event Choice Preview Helper (Bundled `#1`, fixing `GL-B01`, `GL-B07a`).**
   - **Single Shared Helper (`Advisor.event_choice_preview(s, ev, index)`):** Eliminates the critical crash in `GameQuery.pending_event()` (`game_query.gd:185` calling nonexistent `s.resolver.combat_odds(...)`) and the stat-check drift (`game_query.gd:170` dropping `evade` stealth & non-consuming talisman preview). Both `Advisor.choice_odds(s, index)` and `GameQuery.pending_event(s)` call this exact single helper (`"Compute once, show everywhere"`, `interaction-patterns.md:31`).
   - **Missing / Dead Enemy Guard (`GL-B07a`):** If a `"combat"` choice references an empty, missing, or dead `enemy_id` (`enemy_rec.is_empty()` or `not bool(enemy_rec.get("alive", true))`), return `{ok: false, mode: "unavailable", reason: "Opponent unavailable", chance: -1.0}` without constructing a blank `Character`.
   - **Effective Situation & Alarm Array Step-Up Parity:** Always compute `sits = EventResolver.effective_situations(s.player, s.db, raw_sit, ground_tags, s.player.location_id)` so an active own-abode Alarm Array (`canh_gioi_tran` / `alarm_array`) steps `BLIND → AMBUSH` and `AMBUSH → FORESEEN` identically in previews and real resolution!
   - **Foreseen vs. Ambush/Blind Split (Q4a, Formulas F3):**
     - **When `sits.a == FightRequest.Situation.FORESEEN`:** Run keyed deterministic trial fights via `EventResolver.fight_odds(s.player, sh, enemy, sits.a, ground_tags, preset_for_sit)` (`odds_samples = 24`, deterministic keyed seed isolated from `session.rng`, **cached once per open event card instance** per `ADR-0006` Risks so UI repaints never re-simulate!). Returns `mode: "trial_fights"`, exact `chance ∈ [0.0, 1.0]`, `ci_half_width` (`95%` confidence half-width), `wins`, `samples: 24`, `alarm_stepped: bool`, `preset_used`, and display key `"odds.foreseen.trial"`.
     - **When `sits.a in [FightRequest.Situation.AMBUSH, FightRequest.Situation.BLIND]`:** Run **ZERO** trial fights (`0 ms` main-thread cost, zero fight spoilers!). Compute a fast `O(1)` **Qualitative `#44` Rating Comparison Band** (`Overwhelming / Favored / Even / Risky / Deadly`) from `RatingService.peek_person` stored ratings (falling back to calibrated realm anchor `A_r` if either fighter is unrated — zero writes!), applying situational caution offset (`ΔR_ambush` / `ΔR_blind`, Formulas F3). Returns `mode: "qualitative_band"`, `chance: -1.0` *(with `band_key`, `band_rank`, `estimated_win_hint` for internal `#33` bot use only — never displayed as `%` to the player!)*, `alarm_stepped`, and `preset_used`.
   - **Retire Legacy `CombatPower.duel` Fallback (`AC-CB-64`):** Delete `advisor.gd:366–374` (`CombatPower.compute` / `ratio_exponent` / `duel` math) completely. Even if a headless test toggles `combat_rules.json:fight_engine.enabled = false`, `event_choice_preview` falls back cleanly to the Qualitative `#44` Rating Band (`mode: "qualitative_band"`), leaving **zero** callers of `CombatPower.duel` or `ratio_exponent` in `advisor.gd` or `game_query.gd`.

6. **Separate Foreseen vs. Ambush/Blind Combat Formation Diagram Presets (Q4b — closes `formations.md` OQ `#8`).**
   - **Character Storage & Save Migration:** Extend `Character` (persisted via `#5` `Save/Load`) with two independent preset slots:
     - `diagram_preset_foreseen: Dictionary` (`{id, level, placement, lay: bool}` — default active diagram for `FORESEEN` fights, e.g., a high-fuel laid formation);
     - `diagram_preset_ambush: Dictionary` (`{id, level, placement, lay: false}` — default active diagram for `AMBUSH` and `BLIND` fights, optimized for carried `0.7×/0.5×` share, `0` lay fuel, and lower `reserve_share`).
     - *Save Migration:* Pre-Phase-B2 saves carrying only legacy `c.diagram` initialize both `diagram_preset_foreseen` and `diagram_preset_ambush` from `c.diagram` (`lay: false` on ambush), so existing lives behave seamlessly with zero behavior regression.
   - **Automatic Fight-Entry Selection (Zero Change to `#17` Rules):** When compiling a player's `FighterProfile` for a fight (both real resolution in `EventResolver` and Foreseen preview in `Advisor`), `Diagrams.compile_for` selects `diagram_preset_foreseen` if effective `sits.a == FORESEEN` else `diagram_preset_ambush` (falling back to the `#17` default line when the selected preset is empty, sold, `N > slot_count`, or breaches `reserve_cap`). Per-fight preparation (`Foreseen`/`Ambush`) can still override temporarily without mutating saved presets; `Blind` compiles directly from `diagram_preset_ambush`. All `#17` strength `S`, lay-fuel `F2`, carried `0.7/0.5` share, and reservation `F6` rules remain 100% untouched.
   - **Advisor Diagram Preset Alerts:**
     - `formation_preset_unset` (`tip`, `opportunity`): player knows `>= 1` legal combat diagram (`N <= slot_count`) and either `diagram_preset_foreseen` or `diagram_preset_ambush` is empty.
     - `formation_preset_invalid` (`warn`, `warning`): an active preset now exceeds `slot_count` or combined `reserve_cap` (`0.90`) after a ward/gear change (warning that fights will fall back to the default line).
     - `formation_preset_fuel_short` (`tip`, `warning`): `diagram_preset_foreseen` has `lay == true` and its `F2` lay fuel exceeds `c.linh_thach` (`"Will be carried at 70% until you hold <fuel> LT"`).

7. **Deterministic Focus Previews, 5-Tier Risk Bands, & Knowledge-Filtered Navigation (`hud.md:573–625`, Bundled `#2` & `#6`, fixing `GL-B05`).**
   - **Focus Comparison API (`GameQuery.focus_previews(s)` / `Advisor.focus_preview(s, focus, params)`):** Computes deterministic, cached-by-revision preview rows for every legal season focus (`Cultivate`, `Explore`, `Mission`, `Travel(dest)`, `ClosedDoor(years)`, `Brew(recipe)`, `Refine`, `Talisman`, `Breakthrough`, `RetreatUntilRipe`):
     - `can_do: {ok: bool, reason_key: String, params: Dictionary}`;
     - `expected_gain`: deterministic range or outcome list scaled by `focus_yield_share` (`GameQuery.season_focus_yield`, `#30` Rule 4);
     - `seasons`: integer/float seasons (accounting for shortened Travel seasons per `hud.md:601–603`);
     - `lifespan_years`: exact years consumed;
     - `risk_band`: `"none" | "low" | "medium" | "high" | "can_kill"` (Formulas F4), plus `{danger, encounter_chance, lethal_chance, band_reason_key}`;
     - `bottleneck_after: bool` and `cost: {linh_thach, fuel, materials}`.
   - **Zero Hidden-Knowledge Leakage (`hud.md:619–621`, Formulas F6):**
     - `nearest_work_place(s)`, `next_hop(s, from, to)`, `herb_ground_for(s, herb_id)`, and `focus_preview()` MUST filter every place through `MapKnowledge.knows_place` (and exclude sealed secret realms via `MapChange.realm_state`).
     - On continent worlds (`TravelGrid.of(gd).errors.is_empty()`), route times and nearest-destination selection use **`TravelGrid`** (matching `GameQuery.route_seasons` and `Travel` `#25`) rather than legacy road-only BFS (`advisor.gd:430–466`, kept solely as the off-continent test fallback).
     - `herb_ground_for()` MUST return `best.duplicate(true)` (fixing `GL-B05` live `WorldDB` leak!).
     - Focus previews MUST produce identical outputs whether or not an undiscovered secret tile or hidden place sits along the route.

8. **Modern Cross-System Advisor Coverage (Bundled `#6` — All Approved Systems).**
   Every approved system's Advisor requirements are formally mapped into `Advisor.alerts(s)` and decision previews under the Rule 2 structured schema:

   | System | Alert / Preview ID(s) | Group / Severity | Exact Trigger & Contract |
   |---|---|---|---|
   | **Market (`#20`)** | `auction_soon:<place>`, `auction_open:<place>`, `claim_box:<place>` | `opportunity` / `goal`–`warn` (`escalate: 2` at `T−1..T`) | **Deletes** legacy Tier-1 breakthrough pill (`_market_offer`, `advisor.gd:725–732`) & breakthrough main herb Tier-1 buy scans (`advisor.gd:586–595`). Surfaces announced staggered Great-Seat/City Auctions (`T−4..T` countdown & live Open Auction window) and unclaimed Place Claim Box lots (`claim:<place_id>:<player_id>`). Fixes `market_price_estimate(s, herb_id, place_id = "")` to pass regional `place_id` into `s.market.buy_price()` (nearest known market or current place). |
   | **Spirit Beasts & Insects (`#19`)** | `swarm_overload`, `beast_injured:<id>`, `beast_unfed:<id>`, `beast_advance:<id>`, `colony_evolve:<id>` | Warnings (`warn`, `escalate: 2` on unfed/overload) & Opportunities (`goal`) | **Deletes** v1 `s.beasts.feed_cost(c)` (`advisor.gd:59`, `spirit-beasts.md:53`). Reads `creatures_linh_thu.json` v2 & `Character.insect_colonies`: warns on `Σ load_i > B_swarm` (with trim preview), `injured_seasons > 0`, unpaid upkeep / loyalty `< 60` (`+1` beast) or `< beast_loyalty_warning` (`40`), and surfaces ready-to-advance peak-stage beasts and ready-to-evolve colonies (`N >= evolve_min_count[tier]`). |
   | **Progression Edges (`#11`)** | `breakthrough_odds(..., opts)`, `co_duyen_nudge` | Preview + `opportunity` / `tip` | Extends `breakthrough_odds(s, {use_talisman: bool = true, burn_life: bool = false})` to preview opt-out *Phá Cảnh Phù*, Cap `#22` extra/bonus, and Cap `#23` lifespan-burn retry (`age_cost_years`); emits bottleneck `co_duyen_left` nudge (`"X / Y fortuitous encounters remaining this realm"`) when `edge == true`, `at_bottleneck`, and `co_duyen_left > 0`. |
   | **Heavenly Tribulation (`#22`)** | `tribulation_ready`, `tribulation_escape_art` | `warning` / `warn` (`AC-TK-80`, `AC-TK-81`) | When next breakthrough triggers Heavenly Tribulation, previews `wave_count`, pool threat classes (body/qi/soul), and `no_heal` rule (never disclosing the wave draw!); emits explicit **`tribulation_escape_art` (`warn`)** whenever any slotted art carries the `"escape"` tag (since fleeing fails tribulation and kills the cultivator). |
   | **Character Stats (`#7`, `AC-CS-50`)** | `pill_toxicity_cut`, `talent_pill_refused`, `pre_ns_tam_ma` | Previews + `warning` / `warn` | (1) Pre-use pill preview warns whenever toxicity cuts potency (computed from true `PillEffects` `toxicity_effect_divisor` & `cleanse_potency_floor = 0.25`, honoring `dan_doc_no_penalty`, never raw `int(c.dan_doc)`!); (2) talent-pill refusal preview distinguishes `"Base talent already at 100"` vs. `"Max uses spent this life"`; (3) at Core Formation (`realm_index == 2`, pre-Nascent Soul), emits **`pre_ns_tam_ma` (`warn`)** iff `c.tam_ma + failure_tam_ma_gain × tam_ma_resist_mult > 20.0` (strictly `>`, matching `AC-CS-50`: `9 + 12 = 21` warns, `8 + 12 = 20` does not!). |
   | **Combat (`#21`, `AC-CB-71`)** | `combat_low_zero_qi_ehp` | `warning` / `warn` | Compiles player's Physical effective health at `0` `linh_luc` (`Combat Defence & Healing` Formulas G at `x = 0`); emits `warn` iff `ehp_phys_zero_qi < combat_rules.json:advisor_min_ehp_ratio (1.25) × health_max` (warns typical ward-only builds vulnerable to qi burn; silent on body-cultivator *thể tu* builds). |
   | **The Way (`#39`, `dao.md`)** | `dao_glimpse_unused`, `dao_node_marginal`, `dao_node_dead_end` | `opportunity` / `goal` + Buy Previews | Emits `dao_glimpse_unused` when `realm_index >= 1` and `dao_glimpses_left(r) > 0`; before purchasing any Dao node on a curved stat (`lifespan_years`, `herb_growth_pct`, `alchemy_success`), displays exact post-curve marginal gain; marks any shared `minor` Effect node already held via another Dao with no stat line as a dead end (`dao.md:622–630`). |
   | **Cave Abode (`#47`)** | `abode_upkeep_unpaid`, `abode_work_fading:<id>`, `abode_raise_pending`, `abode_work_suggest`, `abode_raise` | Warnings (`warn`, `escalate: 2`) & Opportunities (`tip`) | Warns on `neglected_seasons > 0` (showing `grade_fade_seasons - neglected_seasons` seasons before grade drop) and any Fading upkept work; surfaces in-progress pending raise completion; clamps grade-raise suggestions to `CaveAbode.top_grade(gd, c.realm_index)` (never recommending grade 4+ below Core Formation); expands `_investment_goals` to affordable `MapWorks` works alongside formations; honors **Capability `#14`** (*Portable Cave Abode*) so Spirit Fields & Formations remain actionable remotely while away from home (fixing `advisor.gd:406, 411, 656, 720`, while keeping `beast_pen` home-bound per `spirit-beasts.md:71`). |
   | **Alchemy (`#15`), Refining (`#16`), Talismans (`#18`)** | `craft_<id>`, `natal_unattuned`, `talisman_low` | `opportunity` / `tip` | `_craft_goals()` checks **both** `find_ingredients(c, r).ok` AND **`c.linh_thach >= s.alchemy.fuel(r)`** (fixing `GL-B04b`); surfaces Natal Treasure attunement eligibility when `realm_index >= 2` and `natal_item_id == ""` (excluding `0/0` jewellery `nhan`/`ngoc_boi` per `artifact-refining.md` Rule 9); surfaces affordable refining/talisman crafting within `invest_affordability_mult`. |
   | **Sects (`#26`, `sects.md:446`)** | `sect_join`, `sect_promote`, `sect_duty`, `sect_threat:<id>` | `opportunity` (`tip`/`goal`) & `warning` (`warn`) | Retains join/promotion notices; adds seasonal duty/stipend reminders for sect members and threat warnings when a sect turns hostile (`standing <= -30`) or declares an Embargo / war affecting the player's current market or abode province. |

9. **Unified `StateSnapshot` Delta Engine & Anti-Flicker Contract (Q3a, Bundled `#2` & `#7`, fixing `GL-B08`).**
   - **Extended Snapshot Fields (`StateSnapshot.take(s)`):** Preserves all existing keys and adds:
     - `player_id: String`, `player_name: String` (and `"name"` alias fixing `map_screen.gd:301`'s no-op check!), `playthrough_status: String`;
     - `age: float` (already stored, now diffed for non-time age burns per F5);
     - `power: int` (`-1` when unrated), `power_rated: bool`, `power_provisional: bool`, `power_label_key: String`;
     - `sect_id: String`, `sect_contribution: int`, `sect_standing: Dictionary` (keyed by known sect IDs with non-zero standing);
     - `abode_grade: int`, `abode_unpaid_seasons: int`, `abode_dormant_count: int`;
     - `beasts_count: int`, `beasts_injured: int`, `colonies_count: int`;
     - `skills: Dictionary` mapping `skill_id -> {level: int, label_key: String}` (displaying localized craft names from `character_stat_labels.json`, e.g., `"Way of Alchemy (Đan Đạo)"`, instead of raw `"dan_dao"`, while keeping an integer `skill_levels` compat map if needed).
   - **Unified Consumer Contract:**
     - **Unrated Power Guard (`GL-B08a`, Formulas F5):** Both `StateSnapshot.diff()` AND `MapScreen._refresh_boxes()` check `a.power >= 0 and b.power >= 0` before computing numeric `b.power - a.power`. When transitioning from unrated (`-1`) to rated (`R`), emit a neutral `"Rated: ~R"` / `"Rated: R"` entry with `delta = 0` — never a bogus `+(R + 1)` spike!
     - **Non-Time Age Burn Surfacing (Formulas F5):** Routine aging (`Δage == Δseasons / seasons_per_year`) is represented solely by the `"time"` delta entry (never cluttering lifespan/age readouts), whereas any extra age jump (`Δage_extra >= 0.05`, e.g., Cap `#23` lifespan burn) emits an explicit `warning`-toned `"age_burn"` delta entry.
     - **Four Surfaces, One Calculation:** Debug Terminal `Δ` change-line, HUD Z1 top-bar seasonal `▲/▼` deltas (frozen across mid-season free actions per `hud.md:279`), free-action Toast stack, and Season Summary diff lines all read `StateSnapshot.diff(before, after, gd)` (with `mode: "turn" | "action"` filtering out `time` on 0-season free actions).

10. **Paradox/PoE Contextual Onboarding Hints ("Teach Where It Is Used", Q3b).**
    - **No Forced Tutorial & No Rigged First Life:** *Ten Thousand Daos* has **NO** scripted tutorial scenario, **NO** forced introductory quest rail, and **NO** rigged first-life spiritual-root roll (queuing amendment to `game-concept.md:276` to remove the early draft `"first life rolls a simple single or dual root and opens with one plot"` text). Life 1 starts on the real continent with an authentic Fated (*Thiên Định*) or Self-made (*Tự Định*) birth.
    - **Profile Setting (`user://profile_settings.json`):** Governed by **`new_player_hints: bool`**, initialized to **`true`** when Codex `lives_completed == 0` (Life 1) and automatically defaulting to **`false`** starting on **Life 2+** unless the player explicitly toggled `new_player_hints_user_override = true` in Settings. Settings includes a `[New Player Hints: ON/OFF]` toggle and `[Reset Seen Hints]` button. Hint tracking lives strictly in profile settings (never in `GameSession.to_dict()` or `session.rng`).
    - **8 Canonical Contextual First-Use Triggers (`interaction-patterns.md:37–38`, Formulas F7):** Each hint displays as a single, unobtrusive 1-line inline footer/banner *inside the exact surface where the concept applies*, carrying a `[Wiki (F1)]` deep-link button and `[Got it]` dismiss button, and auto-retires permanently once dismissed, once the taught action succeeds, or after `hint_max_shows = 3` views:

      | Hint ID | Context Trigger (First Use) | One-Line Contextual Guidance (`title_key` / `body_key`) | Wiki Target (`F1`/`W`) |
      |---|---|---|---|
      | `hint_tooltip_pin` | First `TooltipLayer` hover opens | `"Rest 1s or middle-click to pin a tooltip and follow underlined links (Q from keyboard)."` | `wiki:tooltips` |
      | `hint_first_focus_turn` | Season 1 on the map screen | `"Pick a Season Focus in the bottom-right, do free actions around it, then press End Turn."` | `wiki:seasons` |
      | `hint_first_bottleneck` | First time `at_bottleneck == true` | `"Bottleneck reached: cultivation pauses until you break through (pill or bare attempt)."` | `wiki:breakthroughs` |
      | `hint_first_plant_brew` | First open of Spirit Field or Alchemy | `"Spirit herbs age only while planted; use the Plant Plan to maximize brews before lifespan runs out."` | `wiki:herbs_alchemy` |
      | `hint_first_dao_do_point` | First time `c.tree_points > 0` | `"Spend Đạo Đồ points on connected Dao marks; hover any node to preview its shortest path and stat gain."` | `wiki:dao_do` |
      | `hint_first_fight_formation` | First Foreseen fight or Diagram Editor | `"Set separate Formation Diagrams for Foreseen fights and sudden Ambushes; wards spend linh lực each hit."` | `wiki:combat_formations` |
      | `hint_first_market_auction` | First Market open or `T−4` Auction alert | `"Stalls trade common goods; rare T2+ treasures move via NPC Barter, Pavilion, or quadrennial Auctions."` | `wiki:market_auctions` |
      | `hint_first_abode` | First open of Cave Abode screen | `"Abode grade sets work slots and free levels; unpaid upkeep fades works and eventually lowers grade."` | `wiki:cave_abode` |

11. **Modal Precedence & Terminal/Action Parity (`debug-terminal.md:124–127, 242–243`, fixing `GL-B07b–c`).**
    - `Advisor.goals(s)` and `Advisor.actions(s)` enforce the exact `GameSession._guard()` modal precedence hierarchy:
      1. **`life_over`:** If `s.playthrough_status == KarmicRules.STATUS_SUCCESSION`, `Advisor.actions()` emits Continue-mode succession actions (`succession`, `heir`, `rebirth`, `end_playthrough`) and `Advisor.alerts()` emits a blocking `succession` alert — **never** emitting bare `"new"` (`Begin a new life`) that would discard the Continue playthrough! Only when `playthrough_status != STATUS_SUCCESSION` (One Life death or finished Continue) does `actions()` emit `"new"`.
      2. **`pending_perk_offer` (`progression-edges.md` Rule 4):** Emits a blocking `perk_pick` alert and numbered `commit_perk` actions until the player chooses their Destiny Perk (*Thiên Mệnh*).
      3. **`has_pending_event()`:** Emits the blocking `event` alert and `choose 1..N` actions.
      4. **`has_pending_mercy()`:** Emits the blocking `mercy` alert and explicit `mercy spare` / `mercy kill` actions bound to `GameSession.choose_mercy(false)` / `GameSession.choose_mercy(true)` (closing `GL-B07b` permanent softlock).
      5. **Non-blocking `pending_tribulation_reward`:** Emits an `opportunity` / `goal` alert (`tribulation reward` / `tribulation claim`) without blocking turns or hiding normal actions.

---

### Part A — Live Baseline Inventory & Surfaced Bugs (`e05ec249`)

Verified directly against live source and data files at commit `e05ec249`:

| ID | Severity | File & Line Citation | Observed Part A Live Behavior | Defect / Gap | Resolved By |
|---|---|---|---|---|---|
| **GL-B01** | **CRITICAL** | `src/gameplay/session/game_query.gd:170, 185` | `GameQuery.pending_event()` calls nonexistent `s.resolver.combat_odds(s.player, sh, foe, foe_sh)` (`EventResolver` defines `fight_odds`, not `combat_odds`); stat-check branch (`:170`) omits `evade` stealth and non-consuming talisman preview | **Runtime crash** whenever any GUI event card contains a `"combat"` choice; GUI stat-check odds disagree with Terminal `Advisor.choice_odds()` (`"Compute once, show everywhere"` violation) | **Phase B1** (Rule 5 unified `event_choice_preview`) |
| **GL-B02** | **HIGH** | `src/gameplay/session/advisor.gd:540–556` | Counts held ripe main herbs into `have_e`, then declares `var have: int = 0` at `:546` without assigning `int(have_e)` before testing `have + growing.size() >= qty` at `:556` | Holding `1` ripe main herb + `1` growing herb for a `qty = 2` recipe undercounts held herbs (`0 + 1 < 2`) and tells the player / `autoplay.gd` to plant an unnecessary 3rd seed | **Phase B1** (Rule 4b) |
| **GL-B03** | **HIGH** | `src/gameplay/session/advisor.gd:554, 566–570, 582`; `balance-harness.md:293, 590` | Away from home, ripe planted herbs still return `command = "harvest %d"` (which fails unless Cap `#14` active), while missing plantable seeds return `command = ""` without quoting `seed_price` | Asymmetric away-from-home commands fail on harvest and cause `#33` Formula 3 (`autoplay.gd`) to under-reserve `seed_price + 5` when travelling | **Phase B1** (Rule 4 & F6) |
| **GL-B04** | **HIGH** | `src/gameplay/session/advisor.gd:215–239, 270–313, 602–623, 664–673` | (a) `next_plant()` / `_element_value_owned()` double-counts multi-element herbs across distinct element ingredients, and `_element_status()` (`:607–609`) fails to exclude recipe main herbs; (b) `_craft_goals()` (`:671`) omits `c.linh_thach >= s.alchemy.fuel(r)` check; (c) `brew_plan()` assumes empty plots with no `B_remaining`, staggered schedule, downgrade warning, `+1` plot delta, or growth-step hint | False ingredient readiness, unaffordable craft recommendations, and missing Realms `#8` Plant Plan features | **Phase B1 & B2** (Rule 4, Rule 8, F2) |
| **GL-B05** | **HIGH (ADR-0006)** | `src/gameplay/session/advisor.gd:430–466, 627–643` | `herb_ground_for()` returns the **live uncopied `WorldDB` place Dictionary** (`return best`); `nearest_work_place()` and `next_hop()` run unfiltered road BFS across `s.db` without `MapKnowledge` filtering or continent `TravelGrid` | Violates `ADR-0006` Decision 3 (live record mutation risk), leaks hidden/unknown places, and diverges from continent `TravelGrid` routes | **Phase B1** (Rule 1, Rule 7, F6) |
| **GL-B06** | **HIGH (ADR-0006 / `#36` OQ `#2`)** | `src/gameplay/session/game_query.gd:69, 290, 470, 1518` | Calls `TerminalViews.person_line`, `TerminalViews.stat_block`, `TerminalViews.sheet` + `TerminalIO.new()`, and active `DaoDoScreen` call `TerminalViews.next_points_line` from inside `src/gameplay/` | Reverse architectural coupling from `src/gameplay/` into `src/debug_terminal/` (violates `ADR-0006` Decision 4 & Implementation Guidelines) | **Phase B1** (Rule 1; extract pure helpers to `GameQuery` / `DaoDoTree`) |
| **GL-B07** | **HIGH** | `src/gameplay/session/advisor.gd:36–39, 360–374, 383–384`; `debug-terminal.md:242–243` | (a) `choice_odds()` lacks missing/dead enemy guard, omits `situation`/`ground_tags` on `fight_odds()`, and retains retired `CombatPower.duel`/`ratio_exponent` fallback (`AC-CB-64`); (b) emits unimplemented `"mercy"` CLI command; (c) emits only `"new"` on `life_over == true` | Crashes/blanks on missing enemy, spoils Ambush/Blind fights, violates `AC-CB-64`, causes permanent `pending_mercy` terminal softlock, and bypasses Continue-mode succession | **Phase B1 & B2** (Rules 5 & 11) |
| **GL-B08** | **MEDIUM-HIGH** | `src/ui/greybox/map_screen.gd:300–301, 1269–1325`; `src/gameplay/session/state_snapshot.gd:31–40, 70–76` | (a) `MapScreen._refresh_boxes()` subtracts unrated `-1` from first rating `R`, displaying bogus `+(R + 1)` delta spike; (b) `MapScreen:301` checks `before.get("name") == after.get("name")` on `StateSnapshot` lacking `"name"` (`null == null` no-op); (c) `StateSnapshot.diff()` prints raw skill keys (`dan_dao`) and omits `age` burn, sect contribution/standing, abode, and beast/colony state | Misleading top-bar rating jump, vacuous roundtrip check, and incomplete state deltas across modern systems | **Phase B1 & B3** (Rule 9 & F5) |
| **GL-B09** | **MEDIUM-HIGH** | `src/gameplay/session/advisor.gd:44–46, 57–59, 586–595, 649–651, 725–732`; `assets/data/session_advisor.json:3–4` | (a) Lifespan warning uses fixed `15y`/`5y` vs HUD `lifespan_warn_share = 0.10`; (b) calls deleted v1 `beasts.feed_cost(c)` (`spirit-beasts.md:53`); (c) scans Tier-1 markets for banned breakthrough pills/main herbs (`market.md` Rule 4); (d) `market_price_estimate()` omits regional `place_id`; (e) emits flat unlocalized English+CLI strings | Divergent HUD/Advisor lifespan alerts, crash on v2 Spirit Beasts, obsolete Market hints, inaccurate herb price estimates, and `#34` Localization blocker | **Phase B1, B2, & B3** (Rules 2, 3, & 8) |

---

### Part B — Phased Implementation Roadmap (Phases B1–B4)

| Phase | Scope | Primary Files Touched | Unblocks / Closes |
|---|---|---|---|
| **Phase B1** *(Critical Crash & ADR-0006 Purity)* | Unified `event_choice_preview` fixing `GL-B01`; remove all `4` `GameQuery -> TerminalViews` calls (`GL-B06`); fix `have = 0` (`GL-B02`), away-from-home harvest/plant + `#33` Formula 3 (`GL-B03`), multi-element/main-herb reservation + alchemy fuel check (`GL-B04a–b`), `herb_ground_for` deep copy + `MapKnowledge`/`TravelGrid` nav (`GL-B05`), missing-enemy guard + delete `CombatPower.duel` fallback + `mercy`/Continue `life_over` modal precedence (`GL-B07`), `MapScreen` `-1` power guard & `"name"` fix (`GL-B08a–b`), unified lifespan threshold (`GL-B09a`). | `game_query.gd`, `advisor.gd`, `state_snapshot.gd`, `map_screen.gd`, `session_advisor.json`, `ui_frontend_rule_test.gd` | Fixes GUI combat-event crash, closes `#36` OQ `#2`, satisfies `AC-CB-64` & `ADR-0006` |
| **Phase B2** *(Structured Alerts, Plant Plan, & Q4 Odds/Presets)* | Structured localizable Alert/Delta schema (`title_key`/`body_key`/`params`/`group`/`target_*`) with `#33`/`#36` compat shim; full Realms `#8` `plant_plan(s)` (`B_remaining`, staggered schedule, `evaluate_manual_sow`, `+1` plot delta, next `herb_growth_pct` step, `h <= 0` guard) + delegated `GameSession.apply_plant_plan()` action; Q4 Foreseen (`24` cached trials + CI) vs. Ambush/Blind Qualitative `#44` Rating Band + dual Foreseen/Ambush `Character` Formation Diagram presets + preset alerts. | `advisor.gd`, `event_resolver.gd`, `game_session.gd`, `character.gd`, `diagrams.gd`, `session_advisor.json` | Closes `combat.md` OQ `#7`, `formations.md` OQ `#8`, delivers Realms `#8` Plant Plan & `#34` schema |
| **Phase B3** *(Modern System Migrations & Extended `StateSnapshot`)* | Migrate `Advisor` across `#20` Market, `#19` Spirit Beasts/Insects, `#11` Edges, `#22` Tribulation, `#7` `AC-CS-50`, `#21` `advisor_min_ehp_ratio`, `#39` The Way, `#47` Cave Abode (+ Cap `#14`), `#16`/`#18` Refining/Talismans, and `#26` Sects; extend `StateSnapshot` with `age_burn`, sect contribution/standing, abode/beast summaries, and localized skill keys. | `advisor.gd`, `state_snapshot.gd`, `game_query.gd`, `session_advisor.json` | Full feature parity across all 45+ designed systems |
| **Phase B4** *(Focus Previews, Risk Bands, Escalation, & Contextual Hints)* | Deterministic `GameQuery.focus_previews(s)` / `Advisor.focus_preview()` with 5-tier Risk Bands, `focus_yield_share` scaling, Z5 `Check focus` escalation (`reminder_escalate_seasons = 2`), and Paradox/PoE `"teach where it is used"` profile-stored contextual onboarding hints (`new_player_hints`, 8 triggers, Wiki `F1`/`W` links). | `advisor.gd`, `game_query.gd`, `session_advisor.json`, profile settings store (`#37`) | Completes `hud.md:573–625` session contract & Q3b onboarding model |

---

### States and Transitions

**1. Alert Lifecycle State Machine (per Alert ID, `#35` Evaluation + `#37` Snooze/Mute State):**

| State | Condition | Active Display & Behavior | Transitions |
|---|---|---|---|
| **Inactive** | Condition predicate in `Advisor.alerts(s)` is `false` | Not emitted; `ignored_seasons` resets to `0` | → **Active** (when condition becomes `true`) |
| **Active** | Condition `true`, not snoozed, not muted | Emitted in `Advisor.alerts(s)` in F1 sort order; shown in HUD Z1a (or overflow `+N !`/`+N`) and Terminal `goals` | → **Snoozed** (player snoozes non-blocking alert until next season); → **Muted** (player mutes `alert.kind`); → **Escalated** (if `escalate_seasons > 0` and `ignored_seasons >= escalate_seasons`); → **Inactive** (condition resolved) |
| **Snoozed** | Non-blocking alert right-clicked / `Delete` / gamepad `X` this season | Hidden from Z1a for the current season; automatically wakes on next `End turn` if condition still holds | → **Active** (next season start if still true); → **Inactive** (condition resolved); → **Muted** (player mutes kind in Settings) |
| **Escalated** | Active & `escalate_seasons > 0` & `ignored_seasons >= escalate_seasons` & not muted | Promotes Z5 End Turn to `"Check focus: <reason>"` (`hud.md:592–594`) so one-key routines pause once | → **Active** (player acknowledges in Focus Comparison, resetting `ignored_seasons = 0`); → **Inactive** (condition resolved); → **Muted** (player mutes kind) |
| **Muted** | `alert.kind` muted in Notification Settings (`#37`, never allowed for `group == "blocking"`) | Suppressed from Z1a and Z5 escalation until unmuted; still readable inside its owning panel | → **Active** (player unmutes `alert.kind` in Settings) |

**2. Contextual Onboarding Hint State Machine (per Hint ID `h ∈ H_8`, Profile Store):**

| State | Condition | Active Behavior | Transitions |
|---|---|---|---|
| **Unseen** | `shown_count[h] == 0` and `not dismissed[h]` | Eligible to display when `profile.new_player_hints == true` and `trigger_active(h, state)` | → **Shown** (first trigger occurrence increments `shown_count[h]` to `1`) |
| **Shown** | `1 <= shown_count[h] < hint_max_shows (3)` and `not dismissed[h]` | Displays 1-line inline footer/banner with `[Wiki (F1)]` & `[Got it]` when `trigger_active(h, state)` | → **Retired** (player clicks `[Got it]`, performs the taught action, or `shown_count[h]` reaches `hint_max_shows`); → **Suppressed** (`new_player_hints` toggled `false`) |
| **Suppressed** | `profile.new_player_hints == false` (default on Life 2+) | Zero contextual hints displayed anywhere | → **Unseen / Shown** (if player manually enables `new_player_hints = true` in Settings) |
| **Retired** | `dismissed[h] == true` OR `shown_count[h] >= hint_max_shows` | Never shown again unless player clicks `[Reset Seen Hints]` in Settings | → **Unseen** (`[Reset Seen Hints]` clears `shown_count` and `dismissed`) |

---

## Formulas

*(Every formula below uses strictly deterministic, read-only arithmetic obeying `ADR-0002` and `ADR-0006`. Upstream constants owned by peer GDDs — `k_hgp = 10`, `q_extras_ceiling_pp`, `A_r` Elo anchors, `advisor_min_ehp_ratio = 1.25`, `grade_fade_seasons = 4`, `B_swarm` — are referenced from their owning GDD without duplication.)*

### F1. Alert Priority Sort, Z1a Folding, & Check-Focus Escalation (Rules 2 & 3)

For each active alert `a` emitted by `Advisor.alerts(s)`:
- **Deterministic Sort Key:**
  `sort_key(a) = (G(a.group), S(a.severity), reg_index(a))`
  where `G("blocking") = 0, G("warning") = 1, G("opportunity") = 2` and `S("urgent") = 0, S("warn") = 1, S("goal") = 2, S("tip") = 3`.
- **HUD Z1a Slot Allocation (`hud.md:241, 705–712`):**
  - `slot_cap = min(alerts_shown_max_eff, floor((W_Z1a + alert_row_gap) / (alert_icon_w + alert_row_gap)))`
    where `alerts_shown_max_eff = alerts_shown_max_compact (4)` if compact else `alerts_shown_max (8)`.
  - Partition sorted visible alerts into `B` (`group == "blocking"`) and `N` (`group != "blocking"`):
    - Blocking slots shown: `shown_B = |B|` if `|B| <= slot_cap` else `max(0, slot_cap - 1)` (reserving `1` slot for `"+N_b !"` overflow chip when `|B| > slot_cap`, `N_b = |B| - shown_B`).
    - Remaining slots for non-blocking: `rem = max(0, slot_cap - shown_B - (1 if N_b > 0 else 0))`.
    - Non-blocking shown: `shown_N = |N|` if `|N| <= rem` else `max(0, rem - 1)` (reserving `1` slot for `"+N_nb"` overflow chip when `|N| > rem`, `N_nb = |N| - shown_N`).
- **Check-Focus Escalation Trigger (`hud.md:592–594`):**
  `escalated(a) = (a.escalate_seasons > 0) and (ignored_seasons(a) >= a.escalate_seasons) and (not muted(a.kind))`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `alerts_shown_max`, `alerts_shown_max_compact` | int | `8`, `4` (`2–12`) | upstream (`ui_hud.json:42–43`, `#37`) | Max Z1a alert icons before folding |
| `W_Z1a`, `alert_icon_w`, `alert_row_gap` | float | px (`>= 0`, `40`, `6`) | upstream (`ui_hud.json:14–15`, `#37`) | Available Z1a horizontal width, icon width, and gap |
| `reminder_escalate_seasons` | int | `2` (`1–6`) | data file (`session_advisor.json`, new) | Consecutive ignored seasons before a cost-growing alert triggers Z5 `Check focus` |
| `ignored_seasons(a)` | int | `0+` | frontend session state (`#37`) | Seasons `a` stayed active and unacted without acknowledgement |
| `reg_index(a)` | int | `0+` | calculated (`Advisor.alerts`) | Deterministic registration order preserving tie stability |

**Output Range:** `shown_B + shown_N <= slot_cap`; `N_b >= 0`, `N_nb >= 0`; `escalated(a) ∈ {false, true}`.
**Boundary Check:**
- `|B| = 0, |N| = 0`: `shown_B = 0, shown_N = 0, N_b = 0, N_nb = 0` (empty Z1a, no placeholder).
- `slot_cap = 0` (degenerate narrow viewport): `shown_B = 0`, all blocking alerts fold into `"+|B| !"` (never silently dropped!).
- `|B| = 5, |N| = 3, slot_cap = 4` (compact): `shown_B = 3`, `N_b = 2` (`"+2 !"`), `rem = 0`, `N_nb = 3` (`"+3"`).
- `a.escalate_seasons = 0` (idle Đạo Đồ points): `escalated(a) = false` forever (never interrupts one-key turn flow).
**Example:** At `1920×1080` (`slot_cap = 8`) with `1` blocking event (`|B| = 1`) and `9` non-blocking warnings/opportunities (`|N| = 9`): `shown_B = 1`, `rem = 7`, `shown_N = 6`, `N_nb = 3` (`"+3"`). If `abode_upkeep_unpaid` (`escalate_seasons = 2`) remains unresolved for `2` turns, `escalated = true` and Z5 End Turn switches to `"Check focus: Abode upkeep unpaid"`.

---

### F2. Live `B_remaining`, Staggered Plant Plan, `+1` Plot Delta, & Next `herb_growth_pct` Step (Rule 4, Q3c)

Given target breakthrough recipe `R`, active plot count `n_plots = s.field.plot_count(c, sh)` (`>= 1` if any plot open, else `0`), herb growth factor `h = CharacterRules.herb_growth(c, gd, sh).total`, remaining lifespan window `W_rem = max(0.0, L_cap - age - season_len)`, `season_len = 1.0 / seasons_per_year`:

1. **Zero-Growth / Zero-Plot Boundary:**
   If `R.is_empty()`: return `B_remaining = 0`, `T_1 = ∞`, `P_none = 1.0`, `next_growth_step_pct = ∞`.
   Otherwise, first reserve held ripe herbs (Step 2) to count `B_held` full recipes already craftable with `0` growing time (`T_k = 0.0` for `1 <= k <= B_held`, bounded only by the attempt-timing rule `t_k <= L_cap - season_len`). If `h <= 0.0` or `n_plots <= 0`: no additional herbs can ripen (`T_k = ∞` for all `k > B_held`, zero division performed!), so `B_remaining = B_held` (`0` when no full recipe is already held), `zero_growth = (h <= 0.0)`, `P_none = (1.0 - p_brew)^{B_remaining}`, `plus_one_plot_b = B_held` if `h <= 0.0` else evaluated at `1` plot, and `next_growth_step_pct = ∞`.
2. **Exact Herb Instance Reservation (Zero Double-Counting):**
   - Let `held_main[herb_id]` = count of unplanted (`plot < 0`) herbs with `template == herb_id` and `age >= min_age`. Mark these IDs **reserved** (excluded from all companion pools!).
   - Let `young_main[herb_id]` = unplanted herbs with `template == herb_id` and `age < min_age`, sorted by `age` desc (remaining herb-years `min_age - y.age` once planted!).
   - Let `planted_tasks` = for each non-Frozen plot `p ∈ [0, n_plots - 1]`:
     - If empty: initial plot load `L_0[p] = 0.0`.
     - If holding a plan herb `h_p`: `L_0[p] = max(0.0, target_age(h_p) - h_p.age)` and credit `1` toward that ingredient (main or companion).
     - If holding a non-plan herb `h_p`: `L_0[p] = max(0.0, mature_years(h_p) - h_p.age)` (or `0.0` if player harvests/clears it in Apply Plan mode).
   - For companion element entries `(el, val)` across `k` recipes: reserve non-main held herbs greedily (single-element herbs before multi-element herbs, highest `value_at` first), marking each used physical herb `item_id` consumed so **no multi-element herb can ever satisfy two different element entries**. Any remaining element shortfall `short_el > 0` converts to optimal herb-year tasks via `Alchemy.companion_ages(gd, el, short_el)`.
3. **Live Completion Time `T_k` & Counting Rule (`B_remaining`):**
   - For `k = 1, 2, ...`, pack all unfulfilled herb-year tasks for `k` recipes onto `[L_0[0], ..., L_0[n_plots - 1]]` using LPT (longest-remaining-herb-years-first onto the minimum-load plot) to obtain `C_{k,live} = max_p(load_p)` and `T_k = C_{k,live} / h`.
   - Attempt schedule (`canh-gioi.md` Formulas D):
     - `t_1 = age + max(T_1, Y_climb_rem)`
     - `t_k = max(age + T_k, t_{k-1} + Y_refill + season_len)` for `k >= 2`
     - `B_remaining = max { k >= 0 : t_k <= L_cap - season_len }`
     - `P_none = (1.0 - p_brew)^{B_remaining}`
4. **Staggered Rotation Order:** Assign each plot `p`'s queued tasks in round-robin recipe order (`recipe 1` first, then `recipe 2`, ...) so plot queues interleave main and companion herbs (`K-K-C / K-C-K / C-K-K`), hitting `T_1, ..., T_B` cleanly.
5. **Manual-Sow Downgrade Score & `+1` Plot Delta:**
   - `B_manual(p, item_or_herb)` = recompute Step 3 with `L_0[p]` pinned to the player's proposed manual herb. Warn iff `B_manual < B_remaining`.
   - `ΔB_{+1 plot} = B_remaining(n_plots + 1) - B_remaining(n_plots)`.
6. **Next `herb_growth_pct` Step Hint (Exact Inverse of `#7` Curve):**
   - Let `t_prev_floor = age + Y_climb_rem` if `B_remaining == 0` else `t_{B_remaining} + Y_refill + season_len`.
   - If `t_prev_floor > L_cap - season_len`: attempt refill time (not herb growth) caps `B_remaining` → `next_growth_step_pct = ∞` (`"Attempt-time capped"`).
   - Otherwise, `W_avail = L_cap - season_len - age`. Required growth factor for `B' = B_remaining + 1` is `h_need = C_{B',live} / W_avail`.
   - Since `h = h_wood × max(0.0, 1.0 + hgp_eff / 100.0)` and `hgp_eff = k_hgp × ln(1.0 + Σ⁺ / k_hgp) + Σ⁻` (`k_hgp = 10.0`, `character-stats.md` Formulas I):
     `hgp_need = 100.0 × (h_need / h_wood - 1.0)`
     `ΔΣ⁺_raw = max(0.0, k_hgp × (exp((hgp_need - Σ⁻) / k_hgp) - 1.0) - Σ⁺)` (rounded up to nearest `1%` for display).

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `n_plots` | int | `0+` (typical `3–6`, uncapped) | upstream (`SpiritField.plot_count`, `#14`) | Active non-dormant spirit field plots |
| `h`, `h_wood` | float | `>= 0.0`, `>= 1.0` | upstream (`CharacterRules.herb_growth`, `#7`) | Total herb growth factor and Wood-purity base factor |
| `Σ⁺`, `Σ⁻`, `k_hgp` | float | `>= 0`, `<= 0`, `10.0` | upstream (`StatSheet`, `character_attributes.json`, `#7`) | Positive/negative `herb_growth_pct` sums & diminishing curve scale |
| `L_cap`, `age`, `season_len` | float | years (`100–2000+`, `>= 16`, `0.25`) | upstream (`CultivationRules.lifespan`, `#8`) | Lifespan cap, current age, and 1-season duration |
| `Y_climb_rem`, `Y_refill` | float | `>= 0.0` years | calculated (`Advisor._seasons_to_full_bar`, `#8`) | Remaining years to full bottleneck bar & post-failure refill time |
| `p_brew` | float | `[0.05, 0.95]` | upstream (`Alchemy.success_chance / 100`, `#15`) | Breakthrough pill craft success probability |
| `C_{k,live}`, `T_k` | float | `>= 0.0` herb-y / years | calculated (LPT packing over live plots) | Remaining herb-year capacity & years until `k` recipes are ripe |

**Output Range:** `B_remaining ∈ [0, ∞)` (integer); `P_none ∈ [0.0, 1.0]`; `ΔB_{+1 plot} ∈ [0, ∞)`; `ΔΣ⁺_raw ∈ [0, ∞]` (or `∞` when attempt-capped).
**Boundary Check:**
- `h = 0.0` (e.g., `-100%` growth curse): early exit returns `B_remaining = 0`, `T_1 = ∞`, `P_none = 1.0` — zero divide-by-zero!
- `n_plots = 0` (all plots dormant/locked): `B_remaining = 0` unless held ripe herbs already cover `>= 1` full recipe (in which case `T_1 = 0.0` and `B_remaining >= 1`!).
- `W_rem <= 0.0` (final season before death): `B_remaining = 0` (`t_1 > L_cap - season_len`).
- Multi-element herb (`Wood + Fire`, `value = 15`) when recipe needs `Wood 10` AND `Fire 10`: reserved once for `Wood 10`, leaving `Fire` shortfall `10` (zero double-counting!).
**Example:** Foundation Establishment (`FE → CF`, `L_cap = 200`, `age = 106`, `W_rem = 93.75 y`, `n_plots = 3`, `h = 1.0`, `h_wood = 1.0`, `Σ⁺ = 0`, `Σ⁻ = 0`, `Y_climb_rem = 38 y`, `Y_refill = 3.4 y`, `p_brew = 0.64`). Recipe needs `2 × Kim Tủy Quả (42y)` + `1 × companion (18y)`. All plots empty:
- Optimal staggered `K-K-C / K-C-K / C-K-K` gives `C_{1,live} = 42`, `C_{2,live} = 84`, `C_{3,live} = 102`. Since `106 + 84 = 190 <= 199.75` and `106 + 102 = 208 > 199.75`, **`B_remaining = 2`**, `P_none = 0.36^2 = 13.0%`.
- Manual sow `K-K-C` in every plot leaves `0` companion ripe before `190` (`B_manual = 0 < 2`) → fires downgrade warning: `"This layout brews 0; the plan brews 2 (13% risk)"`.
- `+1` plot (`n_plots = 4`): `C_{3,live} = 84 <= 93.75` → **`plus_one_plot_b = 3` (`+1 brew`)**.
- Next growth step for `B' = 3` on `3` plots: `h_need = 102 / 93.75 = 1.088` → `hgp_need = 8.8%` → `ΔΣ⁺_raw = 10 × (exp(0.88) - 1) = 14.1%` → displays `"+15% raw herb growth (+8.8% curved): +1 brew"`.

---

### F3. Event Choice Odds (Foreseen Trial Fights + Confidence Band) & Ambush/Blind Qualitative `#44` Rating Bands (Rule 5, Q4a)

1. **Stat Check Choice (`check.type == "stat"`):**
   `p_stat = EventResolver.stat_check_chance(c, sh_preview, stat, difficulty, evade).total`
   where `sh_preview` applies non-consuming talisman preview (`Talismans.apply_for_check(..., consume = false)`).
2. **Foreseen Combat Choice (`check.type == "combat"` and effective `sits.a == FORESEEN`):**
   - Keyed seed: `seed_odds = RngUtils.stable_hash("odds:%d:%d:%s:%s:%d:%s" % [world_seed, season_idx, c.id, enemy.id, sits.a, preset_id])` (session RNG untouched; cached per open event card!).
   - Run `N = odds_samples` (`24`) fights via `CombatService.resolve(req)` using `diagram_preset_foreseen` and `ground_tags`:
     `p_hat = wins / N`
     `CI_95 = clamp(1.96 × sqrt(p_hat × (1.0 - p_hat) / N), 0.0, 0.50)`
   - Displayed as `round(p_hat × 100)%` with tooltip confidence band `±round(CI_95 × 100)%` (`N = 24` trials; at `p_hat = 0` or `1`, Wilson continuity floor displays `<4%` / `>96%` in tooltip rather than claiming absolute certainty).
3. **Ambush / Blind Combat Choice (`check.type == "combat"` and effective `sits.a ∈ {AMBUSH, BLIND}`, OR `fight_engine.enabled == false`):**
   - **Zero trial fights executed.** Peek stored ratings `R_p` and `R_e` (falling back to realm anchor `A_r` from `combat_rankings.json` when unrated, with zero DB writes).
   - Apply situational caution shift:
     `ΔR_eff = (R_p - R_e) + (ambush_elo_shift if sits.a == AMBUSH else (blind_elo_shift if sits.a == BLIND else 0.0))`
     `E_qual = 1.0 / (1.0 + 10^(-ΔR_eff / 400.0))`
   - Map `E_qual` to 5 qualitative bands (`session_advisor.json:combat_bands`):

     | Band Key | Display Label (EN / Hán-Việt) | `E_qual` Threshold | Equivalent `ΔR_eff` (Elo) |
     |---|---|---|---|
     | `overwhelming` | Overwhelming (*Áp đảo*) | `E_qual >= 0.85` | `>= +301` |
     | `favored` | Favored (*Chiếm ưu thế*) | `0.62 <= E_qual < 0.85` | `+85 .. +300` |
     | `even` | Even (*Ngang tài ngang sức*) | `0.38 <= E_qual < 0.62` | `-84 .. +84` |
     | `risky` | Risky (*Nguy hiểm*) | `0.15 <= E_qual < 0.38` | `-300 .. -85` |
     | `deadly` | Deadly (*Cửu tử nhất sinh*) | `E_qual < 0.15` | `<= -301` |

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `odds_samples` (`N`) | int | `24` (`12–48`) | upstream (`combat_rules.json:fight_engine.odds_samples`, `#21`) | Number of keyed Foreseen trial fights (cached once per card) |
| `R_p`, `R_e` | float | `−27,266..99,162` | upstream (`RatingService.peek_person` / `combat_rankings.json:anchors`, `#44`) | Stored Elo ratings (read-only peek; anchor fallback if unrated) |
| `ambush_elo_shift` | float | `-120.0` (`-250..0`) | data file (`session_advisor.json:combat_preview`, new) | Qualitative caution offset reflecting Ambush `0.7×` carried diagram & surprise |
| `blind_elo_shift` | float | `-200.0` (`-350..0`) | data file (`session_advisor.json:combat_preview`, new) | Qualitative caution offset reflecting Blind `0.5×` carried diagram & no prep |
| `combat_bands` | float array | `[0.15, 0.38, 0.62, 0.85]` | data file (`session_advisor.json:combat_preview`, new) | Ascending `E_qual` cutoffs separating `deadly / risky / even / favored / overwhelming` |

**Output Range:** Foreseen: `p_hat ∈ [0.0, 1.0]`, `CI_95 ∈ [0.0, 0.20]` (at `N = 24`). Ambush/Blind: `E_qual ∈ (0.0, 1.0)` → one of `5` band keys; player-facing `chance = -1.0` (never shows `%`).
**Boundary Check:**
- `N = 24, wins = 0`: `p_hat = 0.0`, `CI_95 = 0.0` (no NaN; tooltip displays `"<4% (0/24 trials)"`).
- `N = 24, wins = 12`: `p_hat = 0.50`, `CI_95 = 1.96 × sqrt(0.25 / 24) = 0.200` (`50% ± 20%`).
- `ΔR_eff = -20,000` (Qi Refining ambushed by Foundation Establishment): `E_qual ≈ 1e-50 → deadly` (no overflow; clamp exponent `clamp(-ΔR_eff / 400.0, -30.0, 30.0)`!).
- Missing/dead enemy: early guard returns `mode = "unavailable"`, `ok = false` before any lookup.
**Example:** A Foundation Establishment cultivator (`R_p = 21,500`) faces a rival (`R_e = 21,350`, `ΔR = +150`):
- **Foreseen:** runs `24` keyed trials (cached once), winning `17/24` → displays **`71%`** (`±18%`, `17/24` trial fights, Alarm Array not needed).
- **Ambush (away from home):** `0` trials; `ΔR_eff = +150 - 120 = +30` → `E_qual = 1 / (1 + 10^(-0.075)) = 0.543` → displays **`Even (Ngang tài ngang sức)`** (no `%` spoiler).
- **Ambush at own Cave Abode with active Alarm Array:** `effective_situations` steps `AMBUSH → FORESEEN`, triggering Foreseen trial preview with badge `"Alarm Array active: Foreseen"`.

---

### F4. Unified Lifespan Warning Thresholds & Focus Risk Band Classification (Rules 3 & 7)

1. **Unified Lifespan Severity (`Advisor` & HUD Z1):**
   - `left = max(0.0, L_cap - age)` · `share = left / max(1.0, L_cap)`
   - `life_sev = "urgent"` if `(share <= lifespan_urgent_share or left <= lifespan_urgent_years)` else (`"warn"` if `share <= lifespan_warn_share` else `"none"`)
2. **Focus Risk Band (`hud.md:573–575`, `GameQuery.focus_previews`):**
   - `band_danger(d) = 0` if `d <= 0` else (`1` if `d == 1` else (`2` if `d == 2` else `3`))
   - `band_encounter(p_pulse) = 0` if `p_pulse < risk_enc_low` else (`1` if `p_pulse < risk_enc_med` else (`2` if `p_pulse < risk_enc_high` else `3`))
   - `band_lethal(p_death) = 4` if `p_death >= can_kill_min_chance` else `0`
   - `risk_band_rank = max(band_danger(d_eff), band_encounter(p_pulse_eff), band_lethal(p_death_eff))`
   - Maps `{0: "none", 1: "low", 2: "medium", 3: "high", 4: "can_kill"}`. For multi-season commands (closed-door, long travel), `risk_band_rank = max_{step} risk_band_rank(step)` (`hud.md:634`).

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `lifespan_warn_share` | float | `0.10` (`0.05–0.20`) | data file (`session_advisor.json` & `ui_hud.json:4`) | Remaining lifespan fraction triggering `warn` & HUD amber hourglass |
| `lifespan_urgent_share` | float | `0.03` (`0.01–0.08`) | data file (`session_advisor.json`, new) | Remaining lifespan fraction triggering `urgent` alert |
| `lifespan_urgent_years` | float | `5.0` (`2.0–10.0`) | data file (`session_advisor.json:4`) | Absolute remaining-year floor triggering `urgent` alert |
| `risk_enc_low`, `risk_enc_med`, `risk_enc_high` | float | `0.10`, `0.30`, `0.55` | data file (`session_advisor.json:risk_bands`, new) | Encounter probability cutoffs for `low` / `medium` / `high` focus risk |
| `can_kill_min_chance` | float | `0.01` (`0.001–0.05`) | data file (`session_advisor.json:risk_bands`, new) | Minimum known death probability triggering `"can_kill"` band (`hud.md:575`) |

**Output Range:** `life_sev ∈ {"none", "warn", "urgent"}`; `risk_band ∈ {"none", "low", "medium", "high", "can_kill"}`.
**Boundary Check:**
- `L_cap = 100` (QR): `warn <= 10.0 y`, `urgent <= max(3.0, 5.0) = 5.0 y`.
- `L_cap = 1,000` (NS): `warn <= 100.0 y`, `urgent <= max(30.0, 5.0) = 30.0 y`.
- `L_cap = 0.0` (malformed test fixture): `max(1.0, 0.0) = 1.0`, `left = 0.0 → share = 0.0 → urgent` (no divide-by-zero!).
- Cultivating at home (`d = 0`, `p_pulse = 0.12`, `p_death = 0.0`): `band_danger = 0, band_encounter = 1 (low), band_lethal = 0 → low`.
- Attempting a breakthrough at `tam_ma = 80` (`p_death = 0.15 >= 0.01`) or closed-door `10` years with `8` years left (`p_death = 1.0`): `risk_band = "can_kill"`.
**Example:** A Core Formation cultivator (`L_cap = 500`, `age = 455`, `left = 45 y`, `share = 0.09`): `0.09 <= 0.10` and `0.09 > 0.03` and `45 > 5` → `life_sev = "warn"` on BOTH HUD Z1 Lifespan Box AND `Advisor.alerts()`. At `age = 486` (`left = 14 y`, `share = 0.028 <= 0.03`) → escalates to `life_sev = "urgent"`.

---

### F5. `StateSnapshot` Anti-Flicker, Unrated Power Guard, & Non-Time Age Burn Detection (Rule 9, `GL-B08`)

For snapshots `a` (before) and `b` (after):
- **Display-Rounded Anti-Flicker Predicate:** `moved(x, y) = (roundi(float(x)) != roundi(float(y)))`.
- **Unrated Power Delta Guard (`GL-B08a`):**
  - If `int(a.power) < 0` and `int(b.power) >= 0`: emit `{key: "power_rated", from: -1, to: b.power, delta: 0, label_key: "delta.power.rated"}` (and HUD Z1 box shows `b.power` with empty delta `""`, NEVER `+(b.power + 1)`!).
  - Else if `int(a.power) >= 0` and `int(b.power) >= 0` and `moved(a.power, b.power)`: emit `{key: "power", from: a.power, to: b.power, delta: roundi(b.power) - roundi(a.power)}`.
  - Else: emit nothing.
- **Non-Time Age Burn Detection (Cap `#23`):**
  - `Δseasons = (b.year - a.year) × seasons_per_year + (b.season - a.season)`
  - `Δage_expected = float(Δseasons) / float(max(1, seasons_per_year))`
  - `Δage_extra = (float(b.age) - float(a.age)) - Δage_expected`
  - Emit `{key: "age_burn", from: a.age, to: b.age, delta: Δage_extra, tone: "warn"}` **iff** `abs(Δage_extra) >= age_burn_epsilon (0.05)`.

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `a.power`, `b.power` | int | `-1` or `>= 0` | calculated (`StateSnapshot.take`, `#44`) | Stored power number (`-1` when unrated) |
| `seasons_per_year` | int | `4` (`>= 1`) | upstream (`cultivation_realms.json`, `#4`) | Seasons per calendar year |
| `age_burn_epsilon` | float | `0.05` years | constant (`state_snapshot.gd`) | Float tolerance preventing routine `0.25 y` season rounding from firing `age_burn` |

**Output Range:** `delta` integers for whole-number resources; `Δage_extra` float years when `|Δage_extra| >= 0.05`.
**Boundary Check:**
- Unrated `-1` → first rated `1,512`: emits `power_rated` with `delta = 0` (fixes `+1,513` spike!).
- Routine 1-season cultivate (`Δseasons = 1`, `age: 20.0 → 20.25`): `Δage_extra = 0.25 - 0.25 = 0.0 < 0.05` → no `age_burn` line.
- Cap `#23` breakthrough burn (`Δseasons = 1`, `age: 80.0 → 92.25`): `Δage_extra = 12.0 >= 0.05` → emits `"Age burned: +12.0 y"`.
- Same-season `tu_vi` gain `+0.3` (`14.1 → 14.4`): `roundi(14.1) == roundi(14.4) == 14` → suppressed (zero flicker!).
**Example:** A newly created cultivator starts unrated (`a.power = -1`). After End Turn season 1, their rating finishes at `1,040` (`b.power = 1,040`), `linh_thach` moves `25 → 20`, and `dan_dao` rises `0 → 1`: `StateSnapshot.diff()` emits `["1 season passed", "Linh thạch 25 → 20 (-5)", "Rated: 1,040", "Way of Alchemy (Đan Đạo) level 0 → 1"]` — zero `+1,041` spike and localized skill label.

---

### F6. Knowledge-Filtered Navigation & Away-From-Home Reserve Contract (Rules 4 & 7, `GL-B03`, `GL-B05`)

- **Eligible Known Destinations:**
  `K(s) = { p ∈ WorldDB.places : (s.knowledge == null or s.knowledge.knows_place(p.id)) and (not p.has("cycle") or MapChange.realm_state(p, now_s, seed).open) }`
- **Distance Metric `dist(from, to)`:**
  - If `TravelGrid.of(gd).errors.is_empty()` and both places carry `"tile"`: `dist = TravelGrid.trip(from.tile, to.tile, "ground", travel_factor).seasons` (infinite / excluded if unreachable).
  - Else (legacy off-continent test graph): shortest road-BFS hop count restricted strictly to vertices in `K(s)`.
- **Away-From-Home Plant/Harvest Command & Reserve Rule (`GL-B03` / `#33` Formula 3):**
  - `can_tend_field_now = (c.location_id == c.home_id) or c.has_capability(14)`
  - Every unready plantable `ingredient_status` ALWAYS emits `{"herb": herb_id, "seed_price": int(herb.seed_price), "at_home_required": not can_tend_field_now}`, while setting `"command"` (`"harvest <p>"` or `"plant <id>"`) **only when `can_tend_field_now == true`** (and `""` otherwise).

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `s.knowledge` | `MapKnowledge` | nullable | upstream (`travel-map.md`, `#25`) | Player's discovered places & clues |
| `travel_factor` | float | `>= 0.25` | upstream (`Travel.speed_factor`, `#25`) | Speed multiplier from `travel_speed_pct` & mounts |
| `has_cap14` | bool | `{false, true}` | upstream (`Character.has_capability(14)`, `#10`) | *Portable Cave Abode* allowing remote field/formation actions |

**Output Range:** `nearest_work_place`, `next_hop`: known `place_id ∈ K(s)` or `""`; `herb_ground_for`: deep copy of `p ∈ K(s)` or `{}`.
**Boundary Check:**
- Hidden wild herb ground or undiscovered city with bounties: excluded from `K(s)` → never leaked in `herb_ground_for`, `nearest_work_place`, or `next_hop`.
- Sealed secret realm with known herb ground: `realm_state.open == false` → excluded from `K(s)`.
- Away from home without Cap `#14`, holding a ripe planted herb: `ingredient_status` returns `ready: true`, `command: ""`, `at_home_required: true`, `action_key: "field.return_to_harvest"`; with Cap `#14`: returns `command: "harvest <p>"`.
**Example:** Player is in a frontier village (`location_id != home_id`, no Cap `#14`) missing a `15 LT` seed for `hoang_tinh_sam`: `ingredient_status` returns `command: ""`, `seed_price: 15`, `at_home_required: true`, so `#33` Formula 3 still reserves `15 + 5 = 20 LT` and never overspends seed funds while away.

---

### F7. Contextual Onboarding Hint Trigger & Retirement Rule (Rule 10, Q3b)

For each hint `h ∈ H_8` (`|H_8| = 8`):
- **Default `new_player_hints` Resolution:**
  `hints_enabled = profile.new_player_hints` if `profile.new_player_hints_user_override` else `(codex.lives_completed == 0)`
- **Display Gate:**
  `should_show(h) = hints_enabled and (not profile.hint_dismissed.get(h, false)) and (int(profile.hint_shown.get(h, 0)) < hint_max_shows) and trigger_active(h, state)`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `hint_max_shows` | int | `3` (`1–5`) | data file (`session_advisor.json:onboarding`, new) | Auto-retire display cap per contextual hint |
| `codex.lives_completed` | int | `0+` | upstream (`CodexStore`, `#12`) | Completed lives across profile (Life 1 = `0`) |
| `profile.new_player_hints` | bool | `{true, false}` | profile settings (`user://profile_settings.json`) | User toggle for contextual onboarding hints |

**Output Range:** `should_show(h) ∈ {false, true}`; at most `1` contextual hint shown per screen/surface at a time.
**Boundary Check:**
- Life 1 (`lives_completed == 0`, no override): `hints_enabled = true`; after `3` displays or `1` `[Got it]` click, `should_show(h) = false`.
- Life 2 (`lives_completed == 1`, no override): `hints_enabled = false` automatically; if player manually toggles ON (`override = true`), `hints_enabled = true`.
- `hint_max_shows = 1`: every hint shows at most once per profile unless reset.
**Example:** On Life 1, the player reaches their first Qi Refining bottleneck (`at_bottleneck == true`, `hint_shown["hint_first_bottleneck"] == 0`). `should_show` evaluates `true`, rendering the 1-line bottleneck hint with `[Wiki (F1)]` and `[Got it]`. On Life 2, `codex.lives_completed == 1` flips `hints_enabled` to `false` automatically without nagging the returning player.

---

### Feedback Loops & Damping

1. **Optimal Plant Plan → Higher Realized `B_remaining` → Faster Gate Crossing:** Offering a one-click staggered Plant Plan removes sub-optimal sowing traps (`K-K-C` brewing `0` pills at `FE → CF`), lifting real human players to the exact `0.30` baseline / `0.70` protagonist targets calibrated in `canh-gioi.md:762–769`. **Intended & strictly bounded:** `canh-gioi.md`'s targets were explicitly calibrated *assuming* optimal staggered plot play, so the Plant Plan aligns human play with calibrated targets rather than inflating past them.
2. **Foreseen Trial-Fight Preview → Selective Engagement:** Seeing `71% (±18%)` on Foreseen fights lets prepared players walk away from unwinnable duels or invest before committing. **Intended & damped:** (a) Foreseen fights represent situations where the character actually scouted/prepared (`Pillar 3`, `Pillar 4`); (b) Ambush and Blind fights strictly hide trial-fight `%` behind qualitative `#44` rating bands (`Q4a`), preserving real danger and uncertainty whenever the player is caught off-guard; (c) `Advisor` never reveals hidden event outcomes (`ch.hidden == true`) or Tribulation wave draws (`thien-kiep.md` Rule 5).

---

### ADR-0002 & ADR-0006 Purity Contract (System `#35`)

| Operation | RNG / State Impact | Caching & Threading Rule |
|---|---|---|
| `Advisor.alerts` / `goals` / `actions` / `progress` / `breakthrough_odds` / `plant_plan` | **0** `WorldDB` writes · **0** `session.rng` draws · deep copies only | Runs only when no `BackgroundCall` job is active (`ADR-0006` Decision 6) |
| `Advisor.event_choice_preview` — Foreseen combat (`Q4a`) | **0** `WorldDB` writes · **0** `session.rng` draws (isolated keyed RNG stream, `N = 24`) | Computed **once per event card open** and cached for the card's lifetime (`ADR-0006` Risks) |
| `Advisor.event_choice_preview` — Ambush / Blind combat (`Q4a`) | **0** `WorldDB` writes · **0** `session.rng` draws · **0** trial fights (`O(1)` peek) | Safe on main thread (`< 0.1 ms`), zero spoiler leakage |
| `StateSnapshot.take` / `diff` | **0** `WorldDB` writes · **0** `session.rng` draws (peeks stored rating only) | Called before/after actions outside `BackgroundCall` jobs |
| `GameQuery.*` (all views incl. `focus_previews`) | **0** `WorldDB` writes · **0** `session.rng` draws · **deep copies only** · **0** `TerminalViews` calls | `focus_previews` cached per session revision; read-only |
| Contextual Hint store (`profile_settings.json`) | Profile UI store only — **0** writes to `GameSession.to_dict()` or `session.rng` | Isolated from deterministic save replay (`ADR-0002` / `ADR-0007`) |

## Edge Cases

- **If `session == null`, `session.player == null`, or `session.life_over == true`:** `Advisor.alerts()` returns `[]` (except emitting the blocking `succession` alert when `playthrough_status == STATUS_SUCCESSION`); `Advisor.actions()` emits Continue-mode succession actions (`succession`, `heir`, `rebirth`, `end_playthrough`) during `STATUS_SUCCESSION` and `[{"command": "new", ...}]` otherwise (`GL-B07c`); `StateSnapshot.take()` returns `{}`.
- **If `herb_growth` `h <= 0.0` (e.g., `-100%` growth penalty):** `Advisor.plant_plan()` and `brew_plan()` perform zero division and return `b_remaining = 0`, `years_first = INF`, `p_none = 1.0`, `zero_growth = true`, and an explicit warning (`canh-gioi.md:617`).
- **If all Spirit Field plots are Frozen or Dormant (`n_plots == 0`), yet the player already holds all ripe herbs for `1` pill in inventory:** `T_1 = 0.0` (zero planting needed), so `B_remaining = 1` (not `0`), while `plus_one_plot_b` evaluates planting capacity at `1` plot.
- **If an inventory herb carries multiple elements (e.g., `Wood + Fire`) OR is a main herb of the target breakthrough recipe:** Main herbs are reserved for main-herb entries first and excluded from companion pools; multi-element herbs are assigned to at most one element slot per recipe (never double-counted, fixing `GL-B04a`).
- **If a pending event has a `"combat"` choice whose `enemy` ID is missing, empty, or dead:** `Advisor.event_choice_preview()` and `GameQuery.pending_event()` return `{ok: false, mode: "unavailable", chance: -1.0}` cleanly with zero crash (`GL-B01`, `GL-B07a`).
- **If a pending event is an Ambush or Blind fight at the player's own Cave Abode (`ground_tags` includes `"own_abode"` or own laid arrays) with an active Alarm Array (`canh_gioi_tran` / `alarm_array`):** `effective_situations()` steps `BLIND → AMBUSH` (still qualitative rating band, noting `"Alarm Array: Ambush"`) and `AMBUSH → FORESEEN` (unlocks Foreseen `24`-trial odds preview and switches preset to `diagram_preset_foreseen`!).
- **If a player or enemy is unrated (`-1` / no `RatingService` record) during an Ambush/Blind combat choice or top-bar refresh:** Qualitative Rating Band falls back to `combat_rankings.json:anchors[realm_index]` with zero DB writes; `StateSnapshot.diff()` and `MapScreen._refresh_boxes()` suppress numeric delta (`power_rated` neutral badge instead of `+(R + 1)` spike, fixing `GL-B08a`).
- **If `combat_rules.json:fight_engine.enabled == false` (headless test override):** `event_choice_preview()` degrades cleanly to the `#44` Qualitative Rating Band — `CombatPower.duel` and `ratio_exponent` are never called (`AC-CB-64`).
- **If the player sells/unlearns their saved `diagram_preset_foreseen` or `diagram_preset_ambush`, or loses a `bonus_slots` / raises ward reservation past `reserve_cap (0.90)`:** `Diagrams.compile_for` safely falls back to the `#17` default line with zero crash, and `Advisor` emits `formation_preset_invalid` (`warn`) naming the offending preset and cause.
- **If the player is at Core Formation (`r = 2`, pre-Nascent Soul) with `tam_ma_resist_pct = 20%` (`failure_gain = 12`):** at `tam_ma = 9.0`, `9.0 + 12.0 = 21.0 > 20.0` triggers `pre_ns_tam_ma` (`warn`); at `tam_ma = 8.0`, `8.0 + 12.0 = 20.0` does **NOT** trigger (`AC-CS-50` strict `>`).
- **If the player has `dan_doc = 40` and holds `dan_doc_no_penalty`:** per-pill toxicity cut preview reads `0%` penalty and does **NOT** fire `pill_toxicity_cut`; without `dan_doc_no_penalty`, potency cut uses true `PillEffects` divisor and `cleanse_potency_floor = 0.25`.
- **If the player is away from home with Capability `#14` (*Portable Cave Abode*) vs. without it:** With Cap `#14`, Spirit Field `harvest`/`plant`, `apply_plant_plan`, and home Formation actions stay available remotely (`can_tend_field_now == true`), while Cave Abode `beast_pen` remains home-bound (`spirit-beasts.md:71`). Without Cap `#14`, `ingredient_status` still reports `seed_price` (preserving `#33` Formula 3 reserve) while setting `command = ""` and `at_home_required = true` (`GL-B03`).
- **If an undiscovered hidden place or sealed secret realm contains bounties or a wild herb ground:** `MapKnowledge` and `MapChange.realm_state` exclude it from `nearest_work_place`, `next_hop`, `herb_ground_for`, and `focus_previews` — zero information leak (`GL-B05`).
- **If a caller mutates any Dictionary or Array returned by `Advisor.best_pill`, `Advisor.herb_ground_for`, `GameQuery.pending_event`, or `StateSnapshot.take`:** Because all returns are deep copies, the live `WorldDB` record and `GameSession` state remain 100% untouched (`ADR-0006` Decision 3).
- **If a caller attempts a `#35` read while `BackgroundCall` is running a turn job:** Forbidden by `ADR-0006` Decision 6; frontends gate all reads behind `not turn_busy` / `TooltipLayer.busy` and show `"Checking focus…"` until the job completes.
- **If a player finishes Life 1 and starts Life 2 without touching Settings:** `codex.lives_completed >= 1` flips `new_player_hints` to `false` automatically (no repeated Life-1 hint popups), while manually toggling `new_player_hints = true` in Settings overrides that default for returning players who want a refresher.

## Dependencies

### Bidirectional Dependency Contract Matrix

| System | Direction | Coupling | Interface / Data Exchanged | Status / Alignment |
|---|---|---|---|---|
| **Data-Driven Config (`#1`) & Sim Core (`#2`)** | Upstream | Hard | `assets/data/session_advisor.json`, `ui_hud.json`, `RngUtils.stable_hash`, `Breakdown`, `ADR-0002` isolated keyed streams | Approved (`#1`, `#2`) |
| **World Database (`#3`), Time & Turn (`#4`), Save/Load (`#5`)** | Upstream | Hard | Read-only deep-copied DB queries (`ADR-0006`), `seasons_per_year`, `focus_yield_share`, persisted `diagram_preset_foreseen` / `diagram_preset_ambush` (`#5` migration) | Approved (`#3`, `#4`, `#5`) |
| **Character Stats (`#7`)** | Upstream | Hard | `StatSheet`, `CharacterRules.herb_growth`, `PillEffects` toxicity divisor / `dan_doc_no_penalty` / `cleanse_potency_floor`, `AC-CS-50` (`pill_toxicity_cut`, `talent_pill_refused`, `pre_ns_tam_ma`), `character_stat_labels.json` | In Review (`character-stats.md`) |
| **Realms & Bottlenecks (`#8`)** | Bidirectional | Hard | `CultivationRules.lifespan` / `breakthrough_chance` / `at_bottleneck` / `backlash_chance`, `Ladder`, full Formulas D `B_remaining` + staggered Plant Plan + downgrade warning + growth-step hint | In Review (`canh-gioi.md`) |
| **Đạo Đồ (`#10`), Progression Edges (`#11`), Codex (`#12`)** | Bidirectional | Hard | `c.tree_points`, `DaoDoTree` pure `next_points_line` helper (moved out of `TerminalViews`), Cap `#14`/`#22`/`#23` hooks, `breakthrough_odds({use_talisman, burn_life})`, `co_duyen_left`, `pending_perk_offer`, `STATUS_SUCCESSION`, `codex.lives_completed` (Life 1 vs 2+ hints) | In Review (`#10`) / Designed (`#11`) / Approved (`#12`) |
| **Spirit Herbs (`#14`) & Alchemy (`#15`)** | Bidirectional | Hard | `SpiritField.plot_count` / `planted` / `free_plot` / `years_until`, `HerbFit`, `Alchemy.find_ingredients` / `companion_ages` / `value_at` / `fuel` (`GL-B04b`), delegated `GameSession.apply_plant_plan()` action | Approved (`#14`) / Designed (`#15`) |
| **Artifact Refining (`#16`), Formations (`#17`), Talismans (`#18`)** | Bidirectional | Hard | Natal Treasure attunement notices (`0/0` jewellery excluded); **Q4b closes `#17` OQ `#8`** (Foreseen vs. Ambush/Blind diagram presets + preset fuel/slot/reserve alerts); non-consuming `Talismans.apply_for_check(..., false)` in unified `event_choice_preview` | Approved (`#16`, `#17`, `#18`) |
| **Spirit Beasts & Spirit Insects (`#19`)** | Upstream | Hard | Deletes v1 `feed_cost` (`spirit-beasts.md:53`); reads `creatures_linh_thu.json` v2 & `insect_colonies` for Swarm Overload, Injured, Unfed/Unrest, Ready-to-Advance, Ready-to-Evolve alerts & `StateSnapshot` companion summary | Approved (`spirit-beasts.md`) |
| **Market & Spirit Stone Economy (`#20`)** | Upstream | Hard | Deletes banned Tier-1 breakthrough pill/main herb scans; adds `T−4..T` Auction & Claim Box Z1a alerts; passes regional `place_id` to `Market.buy_price` (`market_price_estimate`) | Approved (`market.md`) |
| **Combat (`#21`, `#21a`) & Power Rankings (`#44`)** | Bidirectional | Hard | **Q4a closes `#21` OQ `#7` & `AC-CB-64`** (Foreseen `24`-trial cached odds + Ambush/Blind `#44` Qualitative Rating Bands; deletes `CombatPower.duel` fallback); `advisor_min_ehp_ratio = 1.25` zero-qi Physical eHP warning (`AC-CB-71`); read-only `RatingService.peek_person` | Approved (`#21`, `#21a`, `#44`) |
| **Heavenly Tribulation (`#22`), Event Engine (`#23`), Quests (`#31`)** | Upstream | Hard | Tribulation readiness & slotted escape-art warning (`AC-TK-80`, `AC-TK-81`); `EventResolver.effective_situations` (Alarm Array step-up), `fight_odds`, `stat_check_chance`, `can_choose`, `pending_mercy`; active quest tight-deadline alerts | Approved (`#22`, `#31`) / Designed (`#23`) |
| **Travel & Map (`#25`), Sects (`#26`), Cave Abode (`#47`)** | Upstream | Hard | `MapKnowledge.knows_place`, `MapChange.realm_state`, `TravelGrid` routing (`GL-B05`); Sect offers, promotions, duties, hostile/embargo threats (`sects.md:446`); Cave Abode unpaid upkeep, fading works, pending raise, `top_grade`, `MapWorks`, Cap `#14` | Designed (`#25`) / Approved (`#26`, `#47`) |
| **Balance Harness (`#33`), Localization (`#34`), Debug Terminal (`#36`), Game UI (`#37`), The Way (`#39`)** | Downstream | Hard | Backward-compatible `Advisor` API + Formula 3 reserve fix (`#33`); structured `title_key`/`body_key`/`params` (`#34`); **closes `#36` OQ `#2`** (zero `GameQuery -> TerminalViews` imports) & fixes `mercy`/Continue `life_over`; powers `#37` Z1/Z1a/Z5/Z6/Z7/Tooltips/Onboarding (`hud.md:573–625`, `ADR-0006`); `#39` unused glimpse / marginal-gain / dead-end hints | Approved (`#33`, `#36`) / Designed (`localization.md`) / Built (`#37`) / In Review (`#39`) |

### Closed Cross-System Open Questions

| Upstream GDD | Closed OQ / Gap | Resolution Ratified in This GDD |
|---|---|---|
| `combat.md` (`#21`) | **OQ `#7`** (`:1763` — combat prediction vs. tension) & **`AC-CB-64`** | **Q4a:** Foreseen fights show keyed deterministic trial-fight `%` + confidence band (`odds_samples = 24`, cached once per card, passing `situation`, `ground_tags`, Alarm Array step-up); Ambush/Blind fights show **Qualitative `#44` Rating Band ONLY** (`Overwhelming / Favored / Even / Risky / Deadly`, `0` trial fights, `0` spoilers); legacy `CombatPower.duel`/`ratio_exponent` fallback deleted completely (Rule 5, F3). |
| `formations.md` (`#17`) | **OQ `#8`** (`:373` — separate Ambush/Blind diagram preset) | **Q4b:** Separate `diagram_preset_foreseen` and `diagram_preset_ambush` stored on `Character`, auto-selected on fight entry by effective `situation` without altering `#17` combat rules, with Advisor alerts for unset/invalid/fuel-short presets (Rule 6). |
| `debug-terminal.md` (`#36`) | **OQ `#2`** (`:61, 246` — `GameQuery -> TerminalViews` coupling) | **Bundled `#3`:** Keep `ADR-0006` raw-access exemption for `src/debug_terminal/` AND remove all `4` reverse calls in `game_query.gd:69, 290, 470, 1518` (extracting pure `next_points_line` into `DaoDoTree`/`GameQuery` and retiring stand-in line wrappers; Rule 1, `GL-B06`). |

### Group-2 Cross-GDD Back-Links Owed (Queued for Continuity / Holistic Sync Pass)

1. **`game-concept.md` (`:276`):** Amend Flow State Design → *Onboarding curve* to replace `"the first life rolls a simple single or dual root and opens with one plot, one recipe and one cultivation technique"` with **Q3b**: Paradox/PoE contextual *"teach where it is used"* hints (`new_player_hints` ON Life 1, OFF default Life 2+, Wiki `F1`/`W` links) with NO forced tutorial scenario and NO rigged first-life spiritual-root roll.
2. **`combat.md` (`#21`, `:1763`):** Mark OQ `#7` **Closed 2026-11-29** citing `guidance-layer.md` Rule 5 & F3 (Q4a Foreseen trial fights vs. Ambush/Blind qualitative rating bands; `AC-CB-64` fallback removal).
3. **`formations.md` (`#17`, `:373`):** Mark OQ `#8` **Closed 2026-11-29** citing `guidance-layer.md` Rule 6 (Q4b separate Foreseen vs. Ambush/Blind `Character` presets).
4. **`debug-terminal.md` (`#36`, `:61, 242–243, 246`):** Mark OQ `#2` resolved by `guidance-layer.md` Rule 1 (`GL-B06`) and cross-link `mercy` + `STATUS_SUCCESSION` modal precedence in `guidance-layer.md` Rule 11 (`GL-B07`).
5. **`canh-gioi.md` (`#8`, `:620–630, 762–769, 817–819`):** Cross-link `guidance-layer.md` Rule 4 & F2 for live `B_remaining`, staggered multi-plot Plant Plan, manual-sow downgrade warning, `+1` plot delta, next `herb_growth_pct` step hint, and delegated `GameSession.apply_plant_plan()`.
6. **`design/ux/hud.md` (`:120–126, 250, 573–625`):** Cross-link `guidance-layer.md` Rules 2, 3, 7, 9, & F1/F4/F5 for unified lifespan thresholds (`0.10` warn / `0.03` or `<= 5y` urgent), structured alert schema, Focus Previews & Risk Bands, and `StateSnapshot` unrated-power guard.
7. **`balance-harness.md` (`#33`, `:293, 590`):** Cross-link `guidance-layer.md` Rule 4 & F6 fixing away-from-home `ingredient_status` `seed_price` / `command` asymmetry for Formula 3.
8. **`character-stats.md` (`#7`, `AC-CS-50`), `spirit-beasts.md` (`#19`, `:53, 650–652`), `market.md` (`#20`, `:682, 696`), `dao.md` (`#39`, `:622–630`), `cave-abode.md` (`#47`), `thien-kiep.md` (`#22`, `AC-TK-80/81`), `sects.md` (`#26`, `:446`), `progression-edges.md` (`#11`):** Update `#35` status from undocumented/`Implemented` to `Designed (design/gdd/guidance-layer.md)` and cross-link migrated Advisor hooks.

## Tuning Knobs

*(Knobs owned by upstream GDDs — `odds_samples = 24` [`#21`], `advisor_min_ehp_ratio = 1.25` [`#21`], `alerts_shown_max = 8/4` [`#37`], `k_hgp = 10` [`#7`], `grade_fade_seasons = 4` [`#47`], `auction_announce_seasons = 4` [`#20`], `B_swarm` [`#19`] — are pointed to in their owning GDDs without duplication.)*

| Knob | Category | File | Default | Safe Range | Too High Breaks | Too Low Breaks | Interacts With |
|---|---|---|---|---|---|---|---|
| `lifespan_warn_share` | Threshold | `session_advisor.json` *(synced with `ui_hud.json`)* | `0.10` | `0.05–0.18` | Cries wolf decades too early on Nascent Soul+ lives | Leaves too little time to grow a breakthrough herb cycle | `lifespan_urgent_share`, `L_cap` (F4) |
| `lifespan_urgent_share`, `lifespan_urgent_years` | Threshold | `session_advisor.json` | `0.03`, `5.0` | `0.02–0.06`, `3.0–8.0` | Spams unsnoozable urgent banner while player still has full brew cycles | Fails to warn Qi Refining lives before final breakthrough attempt | `lifespan_warn_share`, Z5 Check-Focus (F4) |
| `khi_huyet_warning_pct` | Threshold | `session_advisor.json` | `50` | `35–65` | Warns after trivial chip damage | Misses wounded combat penalty (`< 40%` floor) | Combat `injured_power_floor` (`0.40`) |
| `dan_doc_warning` | Threshold | `session_advisor.json` | `50` | `30–70` | Hides steep pill potency loss | Clutters Z1a during routine cultivation pill use | `#7` `dan_doc_no_penalty`, per-pill warning |
| `tam_ma_warning` | Threshold | `session_advisor.json` | `40` | `25–55` | Misses mounting Qi Deviation backlash risk | Over-warns early-game cultivators (`pre_ns_tam_ma` handles `> 20` separately) | `#7` `AC-CS-50` `pre_ns_tam_ma`, `dao_tam` |
| `beast_loyalty_warning` | Threshold | `session_advisor.json` | `40` | `30–55` | Misses imminent loyalty decay/desertion | Nags newly tamed beasts (`+1` beasts separately check `< 60`) | `#19` Spirit Beasts loyalty rules |
| `low_linh_thach`, `invest_affordability_mult` | Threshold | `session_advisor.json` | `10`, `2` | `5–50`, `1.5–3.0` | Suppresses useful upgrade hints | Suggests upgrades that bankrupt upkeep reserves | `#47` abode upkeep, `#17` lay fuel |
| `reminder_escalate_seasons` | Pacing | `session_advisor.json` *(new)* | `2` | `1–4` | Lets ignored unpaid upkeep/ripe herbs waste years under one-key turn spam | Interrupts players every single season for minor delays | HUD Z5 `Check focus` (`hud.md:594`, F1) |
| `combat_preview.ambush_elo_shift`, `blind_elo_shift` | Feel | `session_advisor.json` *(new)* | `-120`, `-200` | `-200..-50`, `-300..-100` | Marks winnable ambushes `Deadly` | Understates carried `0.7×/0.5×` diagram & surprise disadvantage | `combat_bands`, `#44` Elo scale (F3) |
| `combat_preview.combat_bands` | Feel | `session_advisor.json` *(new)* | `[0.15, 0.38, 0.62, 0.85]` | `[0.10–0.20, 0.33–0.42, 0.58–0.67, 0.80–0.90]` | Compresses `Even` band or over-calls `Overwhelming` | Turns `Even` into a meaningless catch-all | `ambush_elo_shift`, `blind_elo_shift` (F3) |
| `risk_bands.enc_low / enc_med / enc_high`, `can_kill_min_chance` | Safety | `session_advisor.json` *(new)* | `0.10 / 0.30 / 0.55`, `0.01` | `0.05–0.15 / 0.25–0.35 / 0.50–0.65`, `0.005–0.05` | Misses genuinely lethal focuses or spikes false `Check focus` stops | Triggers `Check focus` on safe routine cultivation | `hud.md:573–588` baseline stop (F4) |
| `onboarding.hint_max_shows` | UX | `session_advisor.json` *(new)* | `3` | `1–5` | Lingers past mastery on Life 1 | Vanishes before a new player notices a subtle power feature | `profile.new_player_hints` (F7) |
| `menu.cultivate_seasons`, `closed_door_years`, `max_goal_entries`, `label_max_chars` | CLI UX | `session_advisor.json:9–14` | `4`, `5`, `4`, `70` | `1–4`, `3–10`, `2–6`, `50–80` | Overflows 24-row Debug Terminal menu | Truncates goal action labels in CLI | `#36` Debug Terminal menu |

## Acceptance Criteria

*(Split cleanly into verified **Part A Live Baseline ACs** observed on `e05ec249` and phase-tagged **Part B Targeted Redesign ACs (`AC-GL-01..AC-GL-28`)** covering every Core Rule `1–11`, Formula `F1–F7`, Q3/Q4 ruling, and all `9` surfaced bugs `GL-B01..GL-B09`.)*

### Part A — Live Baseline ACs (Observed on `e05ec249`)

- **AC-GL-01** `[Logic · Baseline]` Read-Only Session & Deep-Copy Purity *(verified passing in `tests/unit/session/session_reads_test.gd`)*. **GIVEN** an active `GameSession`, **WHEN** `StateSnapshot.take()`, `Advisor.goals()`, `Advisor.actions()`, `Advisor.progress()`, `Advisor.breakthrough_odds()`, `Advisor.brew_plan()`, `Advisor.best_pill()`, and existing `GameQuery.*` helpers are called, **THEN** `session.to_dict()` and `session.rng.state` are identical before and after every call, and mutating returned `Advisor.best_pill()` does not mutate `WorldDB`.
- **AC-GL-02** `[Logic · Baseline]` Baseline Goal Severity Sort & StateSnapshot Diff *(verified in `tests/unit/session/`)*. **GIVEN** a wounded cultivator with unspent Đạo Đồ points and a pending event, **THEN** `Advisor.goals()` places `"urgent"` before `"warn"` before `"goal"` before `"tip"`, and `StateSnapshot.diff()` emits `"time"`, `"tu_vi"`, `"linh_thach"`, and item gain/loss entries in reading order.

### Part B — Targeted Redesign ACs (Phases B1–B4)

#### Phase B1 — Critical Crash, ADR-0006 Purity, & Baseline Defect Fixes

- **AC-GL-03** `[Logic · BLOCKING · Phase B1]` Rule 5 (`GL-B01` Critical GUI Event Card Crash Fix & Single-Calculation Parity). **GIVEN** a pending event containing both a `"stat"` choice (`evade: true`, player holding an evade talisman) and a `"combat"` choice against a live NPC, **WHEN** `GameQuery.pending_event(session)` AND `Advisor.choice_odds(session, i)` are both called, **THEN** neither crashes (no `combat_odds` call), both return identical `chance`/`mode`/`talisman` preview values from the shared `event_choice_preview` helper, `session.to_dict()` and `session.rng.state` remain unchanged, AND when `enemy` ID is missing or dead, both return `ok == false, mode == "unavailable", chance == -1.0`.
- **AC-GL-04** `[Logic · BLOCKING · Phase B1]` Rule 1 (`GL-B06` Zero `GameQuery -> TerminalViews` Coupling, closing `#36` OQ `#2`). **GIVEN** a mechanical scan across all `.gd` files in `src/gameplay/` AND `src/ui/` (extending `tests/integration/ui/ui_frontend_rule_test.gd`), **THEN** zero references to `TerminalViews`, `TerminalIO`, `TerminalApp`, or `terminal_main` exist anywhere in `src/gameplay/` or `src/ui/`, and `GameQuery.dao_do(session).next_points` returns the exact expected string via a pure gameplay helper.
- **AC-GL-05** `[Logic · BLOCKING · Phase B1]` Rule 4b (`GL-B02` Held Ripe Main Herb Count Fix). **GIVEN** a Qi Refining cultivator holding `1` ripe `hoang_tinh_sam` (`>= 40y`, unplanted) and `1` growing `hoang_tinh_sam` (`20y`, planted) for `truc_co_dan` (`qty = 2, min_age = 40`), **WHEN** `Advisor.ingredient_status()` runs, **THEN** `have` equals `1` (not `0`), `have + growing.size() == 2 >= 2`, and the status reports growing ETA with `command == ""` rather than asking to plant a 3rd seed.
- **AC-GL-06** `[Logic · BLOCKING · Phase B1]` Rule 4 & F6 (`GL-B03` Away-From-Home Harvest/Plant Symmetry & `#33` Formula 3 Reserve). **GIVEN** a cultivator away from home (`location_id != home_id`, without Cap `#14`) with `1` ripe planted main herb and `1` unplanted needed seed (`seed_price = 15`), **WHEN** `Advisor.ingredient_status()` runs, **THEN** the ripe planted herb returns `command == ""` and `at_home_required == true` (never emitting an invalid `"harvest 0"` command), AND the missing seed returns `command == ""`, `seed_price == 15`, and `herb == <id>` so `#33` Formula 3 reserves `>= 20 LT`; **AND WHEN** the same cultivator holds Capability `#14` (*Portable Cave Abode*), **THEN** `command == "harvest 0"` / `"plant <id>"` ARE emitted remotely.
- **AC-GL-07** `[Logic · BLOCKING · Phase B1]` Rule 4b & Rule 8 (`GL-B04a–b` Multi-Element / Main-Herb Reservation & Cauldron Fuel Guard). **GIVEN** (a) a cultivator holding `1` dual-element `Wood + Fire` herb (`value = 15`) and a recipe needing `Wood 10` + `Fire 10`, **THEN** `next_plant()` / `plant_plan()` reserves that herb once and still reports a `Fire 10` shortfall; (b) a cultivator holding only the recipe's own main herb (`Wood`), **THEN** `_element_status()` excludes it from companion element totals; and (c) a cultivator holding ingredients for a non-breakthrough recipe whose `s.alchemy.fuel(r) == 25` while `c.linh_thach == 10`, **THEN** `_craft_goals()` omits that recipe (and includes it once `c.linh_thach >= 25`).
- **AC-GL-08** `[Logic · BLOCKING · Phase B1]` Rule 1, Rule 7, & F6 (`GL-B05` Deep Copy & Knowledge-Filtered `TravelGrid` Navigation). **GIVEN** a continent world containing a hidden city with bounties and a hidden wild herb ground (not in `s.knowledge`) plus a known herb ground, **WHEN** `Advisor.nearest_work_place()`, `Advisor.next_hop()`, and `Advisor.herb_ground_for()` run, **THEN** neither hidden place is ever returned or traversed, route choice matches `TravelGrid` travel time, AND mutating a field on the Dictionary returned by `herb_ground_for()` leaves `s.db.get_record("places", id)` completely unchanged.
- **AC-GL-09** `[Logic · BLOCKING · Phase B1]` Rule 5 & Rule 11 (`GL-B07` Delete `CombatPower.duel` Fallback + Modal Precedence). **GIVEN** (a) `src/gameplay/session/advisor.gd` & `game_query.gd`, **THEN** zero references to `CombatPower.duel` or `ratio_exponent` exist (`AC-CB-64`); (b) a session with `has_pending_mercy() == true`, **THEN** `Advisor.alerts()` emits a blocking `mercy` alert and `Advisor.actions()` emits explicit `mercy spare` / `mercy kill` actions; (c) a Continue-mode death (`life_over == true, playthrough_status == STATUS_SUCCESSION`), **THEN** `Advisor.actions()` emits succession commands (`succession`, `heir`, `rebirth`, `end_playthrough`) and NEVER bare `"new"`.
- **AC-GL-10** `[Logic · BLOCKING · Phase B1]` Rule 9 & F5 (`GL-B08a–b` Unrated Power Guard & Snapshot Name). **GIVEN** an unrated player (`power == -1`) who becomes rated at `1,250` on Turn 1, **WHEN** `StateSnapshot.diff(before, after, gd)` AND `MapScreen._refresh_boxes()` run, **THEN** `diff()` emits `"power_rated"` with `delta == 0` (never `+1,251`), the HUD Rating box shows `"1,250"` with empty delta `""`, AND `StateSnapshot.take(s)` carries `"name"` and `"player_name"` equal to `s.player.name`.
- **AC-GL-11** `[Logic · BLOCKING · Phase B1]` Rule 3 & F4 (`GL-B09a` Unified Lifespan Warning Thresholds). **GIVEN** `lifespan_warn_share = 0.10`, `lifespan_urgent_share = 0.03`, `lifespan_urgent_years = 5.0`: (a) Qi Refining `L_cap = 100`: `left = 10.1` → `"none"`, `left = 10.0` → `"warn"`, `left = 5.0` → `"urgent"`; (b) Nascent Soul `L_cap = 1,000`: `left = 101` → `"none"`, `left = 99` → `"warn"`, `left = 30` → `"urgent"`; (c) degenerate `L_cap = 0.0` → `"urgent"` with zero error. Both HUD Z1 Lifespan Box and `Advisor.alerts()` agree on every case.

#### Phase B2 — Structured Localization Schema, Full Plant Plan, & Q4 Odds / Diagram Presets

- **AC-GL-12** `[Logic · BLOCKING · Phase B2]` Rule 2 & F1 (Structured Localizable Alert Schema & Backward Compatibility). **GIVEN** an active `GameSession` with blocking, warning, and opportunity conditions, **WHEN** `Advisor.alerts(s)` and `Advisor.goals(s)` run, **THEN** every entry carries all 13 canonical keys (`id, kind, group, severity, title_key, body_key, params, icon_key, target_window, target_subject, snoozable, escalate_seasons, cli_command`) plus backward-compatible `text`/`command`/`action`, blocking alerts carry `snoozable == false` and sort ahead of warnings and opportunities, and `autoplay.gd` executes a 20-year smoke run with zero errors.
- **AC-GL-13** `[Logic · BLOCKING · Phase B2]` Rule 4 & F2 (Live `B_remaining`, Staggered Schedule, Manual-Sow Warning, `+1` Plot Delta, & Growth Step). **GIVEN** the worked F2 Foundation Establishment fixture (`L_cap = 200, age = 106, n_plots = 3, h = 1.0, p_brew = 0.64`), **WHEN** `Advisor.plant_plan(s)` and `Advisor.evaluate_manual_sow(s, ...)` run, **THEN** `b_remaining == 2`, `p_none` is `0.1296` (`±0.001`), the staggered schedule places `K-K-C / K-C-K / C-K-K`, sowing `K-K-C` in all `3` plots triggers a downgrade warning (`B_manual == 0 < 2`), `plus_one_plot_b == 3` (`+1`), and `next_growth_step_pct` equals `15%` (`ΔΣ⁺_raw = 14.1%` inverted through `k = 10`).
- **AC-GL-14** `[Logic · BLOCKING · Phase B2]` Rule 4 & F2 (`h <= 0` Boundary & Read-Only Apply Plan Handoff). **GIVEN** (a) a player under a `-100%` `herb_growth_pct` penalty (`h == 0.0`), **THEN** `Advisor.plant_plan(s)` returns `b_remaining == 0, years_first == INF, p_none == 1.0, zero_growth == true` with zero divide-by-zero; (b) a normal at-home player with empty plots, **WHEN** `Advisor.plant_plan(s)` is called, **THEN** `session.to_dict()` is unchanged (`100%` read-only), AND **WHEN** `GameSession.apply_plant_plan()` executes, **THEN** plots are planted per `recommended_steps` and stones are deducted via standard field planting rules.
- **AC-GL-15** `[Logic · BLOCKING · Phase B2]` Rule 5 & F3 (Q4a Foreseen Trial Fights vs. Ambush/Blind Qualitative Rating Bands + Alarm Array Step-Up). **GIVEN** a Foundation Establishment player (`R_p = 21,500`) and rival (`R_e = 21,350`): (a) on a **Foreseen** combat choice, `event_choice_preview` runs `24` keyed trial fights (cached once per card), leaves `session.rng.state` untouched, and returns `mode == "trial_fights"`, `chance ∈ [0, 1]`, and `ci_half_width`; (b) on an **Ambush** away from home (`ΔR_eff = +150 - 120 = +30`, `E = 0.543`), `event_choice_preview` executes **`0` trial fights**, leaves `WorldDB` & `session.rng` untouched, and returns `mode == "qualitative_band"`, `chance == -1.0`, and `band_key == "even"`; on a **Blind** fight against an equal rival (`R_p = R_e = 21,350`, `ΔR_eff = -200`, `E = 0.240`), it returns `0` trial fights and `band_key == "risky"` (zero `%` text); (c) on an **Ambush** at own abode with active Alarm Array, `effective_situations` steps to `FORESEEN` and unlocks Foreseen trial preview with `alarm_stepped == true`.
- **AC-GL-16** `[Logic · BLOCKING · Phase B2]` Rule 6 (Q4b Foreseen vs. Ambush/Blind Formation Diagram Presets). **GIVEN** a player who sets Diagram A (`lay: true`, `fuel = 288 LT`) as `diagram_preset_foreseen` and Diagram B (`lay: false`, `fuel = 0 LT`) as `diagram_preset_ambush`: (a) entering a `FORESEEN` fight compiles Diagram A (burning `288 LT` if affordable); (b) entering an `AMBUSH` or `BLIND` fight compiles Diagram B (burning `0 LT`, `0.7×/0.5×` carried share) with zero alteration to `#17` combat formulas; (c) saving and reloading via `to_dict()` / `load_dict()` preserves both presets (and legacy single-`diagram` saves migrate cleanly); (d) when `c.linh_thach < 288`, `Advisor.alerts()` emits `formation_preset_fuel_short`; when a preset exceeds `slot_count` or `reserve_cap`, `Advisor.alerts()` emits `formation_preset_invalid`.

#### Phase B3 — Modern System Migrations & Extended `StateSnapshot`

- **AC-GL-17** `[Logic · BLOCKING · Phase B3]` Rule 8 (`#20` Market Migration & Regional `market_price_estimate`). **GIVEN** a player at a Tier-1 stall, **THEN** `Advisor` NEVER suggests buying a breakthrough pill or breakthrough main herb from Tier-1 shelves; **GIVEN** an announced Great-Seat Auction at `T−4..T` or an unclaimed lot in `claim:<place_id>:<player_id>`, **THEN** `Advisor.alerts()` emits `auction_soon:<place>` / `auction_open:<place>` and `claim_box:<place>` targeting `"market"`; **AND** `Advisor.market_price_estimate(s, herb_id, place_id)` passes `place_id` so two regions with different `p_loc` return distinct regional estimates.
- **AC-GL-18** `[Logic · BLOCKING · Phase B3]` Rule 8 (`#19` Spirit Beasts & Spirit Insects Migration). **GIVEN** `Advisor.goals()` / `alerts()` with v2 Spirit Beasts & Spirit Insects active: (a) zero calls to deleted v1 `feed_cost` exist (`spirit-beasts.md:53`); (b) `Σ load_i > B_swarm` emits `swarm_overload` (`warning`/`warn`); (c) an injured beast (`injured_seasons > 0`), unfed/unrest beast (`loyalty < 60` on `+1` beast or `< 40`), peak-stage advancement-ready beast, and evolution-ready colony (`N >= evolve_min_count[tier]`) each emit their respective structured alert targeting `"beasts"`.
- **AC-GL-19** `[Logic · BLOCKING · Phase B3]` Rule 8 (`#11` Edges, `#22` Tribulation, `#7` `AC-CS-50`, & `#21` `AC-CB-71`). **GIVEN**: (a) `Advisor.breakthrough_odds(s, {"use_talisman": false, "burn_life": true})` previews without *Phá Cảnh Phù* and with Cap `#23` age-burn cost; bottleneck protagonist with `co_duyen_left > 0` emits `co_duyen_nudge`; (b) a player at a Tribulation gate with an `"escape"`-tagged art slotted emits `tribulation_escape_art` (`warn`, `AC-TK-81`) without disclosing the wave draw (`AC-TK-80`); (c) per-pill toxicity warning, talent-pill refusal at `100` vs. max uses spent, and Core Formation (`r = 2`) `tam_ma = 9` (`9 + 12 = 21 > 20` warns) vs. `tam_ma = 8` (`8 + 12 = 20` does not warn, `AC-CS-50`); (d) a typical ward-only build (`ehp_phys_zero_qi = 1.03 × health_max < 1.25`) emits `combat_low_zero_qi_ehp` (`warn`), while a body-cultivator fixture (`3.47 × health_max`) does not (`AC-CB-71`).
- **AC-GL-20** `[Logic · BLOCKING · Phase B3]` Rule 8 (`#39` The Way, `#47` Cave Abode, `#16`/`#18` Refining/Talismans, `#26` Sects). **GIVEN**: (a) a Foundation Establishment+ player with `dao_glimpses_left > 0` emits `dao_glimpse_unused`, buying a curved-stat Dao node previews post-curve marginal gain, and a duplicate shared `minor` node with no stat line is flagged dead-end; (b) a Cave Abode with `neglected_seasons = 2` emits `abode_upkeep_unpaid` (`escalate_seasons = 2`), a Foundation Establishment owner at grade `3` is NOT told to raise to grade `4` (`top_grade` respected), and a Core Formation+ player with `natal_item_id == ""` holding an eligible weapon emits `natal_unattuned`; (c) a hostile sect (`standing <= -30`) or active embargo emits `sect_threat:<id>`.
- **AC-GL-21** `[Logic · BLOCKING · Phase B3]` Rule 9 & F5 (Extended `StateSnapshot` Age Burn, Sect/Abode/Beast Diffs, & Localized Skills). **GIVEN** a turn where the player burns `12.0` years via Cap `#23` (`age: 80.0 → 92.25` in `1` season), gains `+15` sect contribution, loses `1` abode grade, has `1` beast injured, and raises `dan_dao` `0 → 1`, **WHEN** `StateSnapshot.diff()` runs, **THEN** it emits `"age_burn"` (`+12.0 y`, not fired on normal `+0.25 y` season), `"sect_contribution"` (`+15`), `"abode_grade"`, `"beasts_injured"`, and localized skill label key (never raw `"dan_dao"`).

#### Phase B4 — Focus Previews, Risk Bands, Escalation, & Contextual Onboarding Hints

- **AC-GL-22** `[Logic · BLOCKING · Phase B4]` Rule 7 & F4 (Deterministic Focus Previews, `focus_yield_share` Scaling, & Zero Secret Leak). **GIVEN** a player who spent `0.25` season on a lesson (`focus_yield_share = 0.75`), **WHEN** `GameQuery.focus_previews(s)` runs twice and again after equipping and unequipping an item, **THEN** expected Cultivate gain and Travel distance scale by `0.75` (`hud.md:600–603`), all previews are byte-identical on repeat with zero `session.rng` draws, AND placing an undiscovered secret tile on the Travel route produces the **exact same** `focus_preview` output as without it (`hud.md:621`).
- **AC-GL-23** `[Logic · BLOCKING · Phase B4]` Rule 3, Rule 7, F1, & F4 (Risk Band Classification & Z5 `Check focus` Escalation). **GIVEN** focuses spanning danger `0..3`, encounter `0.05..0.60`, and a lethal `tam_ma = 80` breakthrough (`p_death >= 0.01`), **THEN** `risk_band` classifies `none / low / medium / high / can_kill` per F4 thresholds; **AND GIVEN** `abode_upkeep_unpaid` (`escalate_seasons = 2`) active and unaddressed for `2` consecutive seasons, **THEN** `escalated` flips `true` and promotes Z5 End Turn to `"Check focus: <reason>"`, whereas an idle `tree` (`escalate_seasons = 0`) alert never escalates.
- **AC-GL-24** `[Logic · BLOCKING · Phase B4]` Rule 10 & F7 (Q3b Contextual Onboarding Hints — Life 1 ON, Life 2+ OFF, Unrigged Birth). **GIVEN** a fresh profile (`codex.lives_completed == 0`): (a) `new_game()` rolls a normal unrigged spiritual root with zero forced tutorial scenario; (b) triggering each of the `8` canonical first-use events returns `should_show == true` with its valid `wiki:*` target key, retires permanently after `[Got it]` or `hint_max_shows = 3` views, and leaves `session.to_dict()` / `session.rng.state` untouched; (c) once `codex.lives_completed >= 1` (Life 2+) with no manual override, `hints_enabled` defaults to `false` and `should_show` returns `false` for all `8` hints.

#### UI / Visual & Integration Evidence ACs

- **AC-GL-25** `[UI · BLOCKING · Phase B2]` Rule 4 (Plant Plan & Manual-Sow Warning UI). **GIVEN** the Cave Abode / Spirit Field screen at Foundation Establishment with empty plots, **THEN** a retained screenshot in `production/qa/evidence/` shows `B_remaining`, staggered plot preview, `+1` plot / next growth step hint, one-click `[Apply Plan]` button, and a legible non-colour-only manual-sow downgrade warning when picking a sub-optimal herb.
- **AC-GL-26** `[UI · BLOCKING · Phase B2]` Rules 5 & 6 (Foreseen Odds vs. Ambush Qualitative Band & Diagram Preset Switcher). **GIVEN** (a) a Foreseen event card, (b) an Ambush event card, and (c) the Formation Diagram editor, **THEN** retained screenshots in `production/qa/evidence/` confirm Foreseen shows `%` + confidence tooltip, Ambush shows only the qualitative band badge (zero `%` text), and the Diagram editor displays separate Foreseen vs. Ambush/Blind active presets with fuel/slot/reserve notices.
- **AC-GL-27** `[UI · BLOCKING · Phase B4]` Rules 3 & 10 (HUD Z1a Grouped Alerts, Z5 Escalation, & Contextual Hint Footer). **GIVEN** the map screen on Life 1 with active blocking/warning/opportunity alerts and a triggered first-use hint, **THEN** retained screenshots in `production/qa/evidence/` at `1280×720` and `1920×1080` confirm blocking-first Z1a ordering, `+N !` / `+N` overflow folding, Z1 lifespan amber hourglass parity, and the 1-line contextual hint footer with `[Wiki (F1)]` and `[Got it]`.
- **AC-GL-28** `[Integration · BLOCKING · Phase B1–B4]` Full UI-vs-Headless Determinism Parity (`ADR-0006` Validation Criteria 4). **GIVEN** identical world seed and action sequence replayed once via Game UI (`src/ui/`, invoking `GameQuery`, `Advisor`, `StateSnapshot`, and Foreseen/Ambush previews) and once headlessly via `GameSession`, **THEN** `session.to_dict()` is identical at the end of both runs (`0` read-induced drift).

## Open Questions & Follow-Up Work

| # | Item | Owner | Target Resolution |
|---|---|---|---|
| 1 | **UX Spec Updates for New Guidance Surfaces:** Update `design/ux/abode-screen.md` (Plant Plan panel, manual-sow warning, one-click `[Apply Plan]`, optional Field Automation Toggle), `design/ux/fight-preparation.md` / diagram editor spec (Foreseen vs. Ambush/Blind Diagram Preset selector), `design/ux/game-menu.md` (`New Player Hints` toggle & `[Reset Seen Hints]`, Notification Settings mute list), and `design/ux/hud.md` (contextual 1-line hint footer & unified lifespan threshold note). | `ux-designer`, `ui-programmer` | Before Phase B2 / B4 UI stories |
| 2 | **Group-2 Cross-GDD Back-Link Sweep (incl. `game-concept.md:276`):** Apply the `8` back-link updates listed under *Dependencies → Group-2 Cross-GDD Back-Links Owed*, explicitly amending `game-concept.md:276` to remove the early draft rigged first-life onboarding text in favor of Q3b contextual hints. | `game-designer` | Continuity / holistic `/review-all-gdds` pass |
| 3 | **Localization (`#34`) String Table Population:** When System `#34` is authored/implemented, populate English and Vietnamese (`vi`) string tables for all `title_key`, `body_key`, `delta.*`, `odds.*`, and `hint.*` keys defined in Rules 2, 5, 9, and 10 (verifying `40%` Vietnamese text-expansion headroom across Z1a tooltips and Z5 Check-Focus labels). | `localization-lead`, `writer` | System `#34` implementation |
| 4 | **Promote `ADR-0006` (`Proposed` → `Accepted`):** Once Phase B1 resolves `GL-B01`, `GL-B05`, and `GL-B06` (removing the last `4` `GameQuery -> TerminalViews` calls and adding `src/gameplay/` to `ui_frontend_rule_test.gd`) and `AC-GL-28` verifies UI-vs-headless replay parity, promote `docs/architecture/adr-0006-game-session-facade.md` (alongside `ADR-0005`) to `Accepted`. | `technical-director`, `lead-programmer` | End of Phase B1 |
| 5 | **Tuning `ambush_elo_shift` / `blind_elo_shift` & `combat_bands`:** After `#17` Diagrams (`npc_use`) and real Ambush/Blind encounters run through the Balance Harness (`#33`), verify that `-120` / `-200` Elo offsets accurately match empirical carried-diagram win-rate drops and tune `session_advisor.json:combat_preview` if needed without adding trial-fight calls. | `systems-designer`, Balance Harness (`#33`) | Post-Phase B2 harness verification |
