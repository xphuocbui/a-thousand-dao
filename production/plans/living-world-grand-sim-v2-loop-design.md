# Living World Grand-Sim v2 — Gameplay Loop, Pacing & Replayability Design

- **Owner:** `@helium-loop` (Gameplay Loop & Fun/Replayability Architect)
- **Date:** 2026-12-21
- **Baseline:** Branch `t3/living-world-grand-sim-depth`, HEAD `1669877b6` (Cycle 7c reports in `production/qa/reports/cycle7-*.json`)
- **Constraints:** `ADR-0002` (zero `session.rng`, watchlist invariance — observer state never alters simulation rolls), `ADR-0006` (zero `WorldDB` reads/mutations in `src/ui/`), `ADR-0010` (100% EN/VI localization), `ADR-0011` (`SAVE_VERSION = 3`, zero new tables)
- **Scope:**
  - **Part A (Immediate Cycle 8 Wins):** Exact tuning specifications for `@helium-sim` and `@helium-ui` grounded in Cycle 7 soak telemetry.
  - **Part B (Post-Merge Loop Juice Spec):** Complete, implementable design for Year-1201 Opening Flashpoints, 1-Click *Jump & Follow Drama*, and *Ripple Result* Feedback Cards on God Interventions.

---

## Executive Diagnosis (Grounded in Cycle 7 Telemetry)

Inspecting all 9 fresh Cycle 7c 200-year soaks (`production/qa/reports/cycle7-*.json`) alongside `dynamic_ages_engine.gd`, `game_session.gd`, `observer_mode.json`, `npc_milestones.gd`, and `map_screen.gd` reveals four distinct pacing & replayability problems:

| Dimension | Cycle 7c Evidence | Player-Facing Symptom |
|---|---|---|
| **1. Era Identity & Preset Authority** | `peaceful_dao` (Seed 11) rolled `great_compact → waning_qi (1245) → golden_trade → immortal_ascendance → great_compact`. `turbulent_jianghu` and `cataclysmic_chaos` rolled the **exact same 6-era sequence** (`great_compact → warring_sects → demon_tide → waning_qi → immortal_ascendance → warring_sects`). `seed53` hit the `30y` floor on **4 of 5** closed eras (`[44, 30, 30, 30, 30]`); `cataclysmic_chaos` hit `30y` on **3 of 5** (`[30, 42, 43, 30, 30]`). | Choosing a Storyteller preset feels cosmetic in the Era Banner; worlds march through clockwork 30-year chapters instead of organic multi-decade ages. |
| **2. Front-Loaded `10×` Auto-Pause Storm** | `"story"` preset averaged **117–148 pauses / 200y** (`29.25–37.00 / 50y`), massively front-loaded: `seed11` hit **60 pauses** in `Y1200_1250` vs **9** in `Y1300_1350` and **8** in `Y1350_1400`; `cataclysmic_chaos` hit **57** in `Y1200_1250` vs **17** in `Y1300_1350`. | First 50 years at `10×` feel interruptive and exhausting; final century goes eerily quiet once the opening cohort dies off. |
| **3. Watched-Cast Attrition & Late Silence** | In `cataclysmic_chaos`, `Y1300_1400` recorded **0** watched duels, **0** watched deaths, **0** milestones, **0** betrayals, and **0** arc climaxes. `cataclysmic_chaos` `cast_100y_distinct_kinds_mean = 5.704` (`< 6.0`). `max_watched_gap_years = 63.75y` on both `seed11` and `cataclysmic_chaos`. | Players bond with early-century cast members who vanish too fast or go silent for decades without a clear "pass the torch" follow-up loop. |
| **4. Passive Observation Friction** | Chronicle & pause cards require multiple clicks to follow an NPC across the map. God interventions emit `cause_ref` stamps into `intervention_log` (`god_mode_ops.gd:518-529`), but immediately show only a single text line in `_god_drawer.show_reply()` (`map_screen.gd:22658`). | Players miss emergent dramatic payoffs and lose the emotional cause-and-effect thrill of *Thiên Đạo* decrees. |

---

## Part A — Immediate Cycle 8 Wins (For `@helium-sim` & `@helium-ui`)

### A.1 Genuine World-State Era #2 & Preset Authority (`dynamic_ages_engine.gd`, `assets/data/dynamic_ages.json`)

**Code observations (`HEAD 1669877b6` working tree):**
- `evaluate_era_scores()` (`dynamic_ages_engine.gd:741-759`) now uses a gentle seed tie-breaker (`0.22` exiting `great_compact`, `0.18` otherwise) — good!
- **Remaining gap 1 (`turbulent_jianghu` vs `cataclysmic_chaos` collision):** In `_step_dynamic_age()` (`dynamic_ages_engine.gd:1720-1778`), both presets trigger `chaotic_opening = (chaos_idx >= 1.25)` with `eff_soft_y = clampi(min_y + chaos_off, min_y, min_y + 4)` (`30–34y`) and `eff_cur_score *= 0.55`. Meanwhile, `evaluate_era_scores()` adds `+0.72` to `warring_sects` for turbulent vs `+0.45` for cataclysmic and `+0.68` to `demon_tide` for cataclysmic, which is easily outvoted by early-game `active_wars` + `deaths_viol_4s` so both open `great_compact → warring_sects → demon_tide`.
- **Remaining gap 2 (`peaceful_dao` rolling `waning_qi`):** `waning_qi` receives `+0.44` when `living_ht < 4`, `+0.22` when `living_ht <= 3`, and up to `+0.65` from `qi_tide_ebb` (`dynamic_ages_engine.gd:705-713`). Even with `st_qi = 1.15`, an early Qi-tide ebb + low initial `living_ht` pushes `waning_qi` past `golden_trade` / `immortal_ascendance`.
- **Remaining gap 3 (`30y` floor clustering):** `era_soft_jitter_min: -8` on `era_soft_min_years: 40` lets eras qualify at `32y` and `era_min_years: 30` lets high-fatigue/chaotic eras fire at literally `30y` repeatedly (`seed53`: `[44, 30, 30, 30, 30]`).

**Recommended Cycle 8 Tuning (`@helium-sim`):**
1. **Clean Preset Separation (zero RNG draws, `ADR-0002` safe):**
   - `peaceful_dao` (`st_war <= 0.75 && st_qi >= 1.10`): damp `qi_tide_ebb` contribution to `waning_qi` by `×0.35` and apply a gentle `waning_qi` floor dampener (`-0.35` penalty when `st_qi >= 1.10` and `avg_qi_ratio >= 0.90`). Result: `peaceful_dao` opens into `golden_trade`, `immortal_ascendance`, or renewed `great_compact` — *never* `waning_qi` during an abundant world!
   - `turbulent_jianghu` (`1.25 <= chaos_idx < 1.80`): keep `warring_sects` as the martial signature Era #2 (war-driven martial strife), opening at `32–38y`.
   - `cataclysmic_chaos` (`chaos_idx >= 1.80`): give `demon_tide` real structural lead (`+0.85` bias + `×1.35` weight on `active_crises`/`recent_ruins_10y`/`collapsing_sects`, and damp `warring_sects` slightly by `-0.20` when exiting `great_compact` under `st_crisis >= 1.85`) OR stagger its opening to `30–32y` with `demon_tide` first. Result: `Turbulent` (sect wars & hegemony) and `Cataclysmic` (demonic collapse & crises) produce **unmistakably distinct Era #2 & 5-era arcs** on the same seed.
2. **Eliminate Clockwork `30y` Clustering (`assets/data/dynamic_ages.json`):**
   - Change `era_soft_jitter_min: -8 → -3` and `era_soft_jitter_max: 16 → 18` (with `era_soft_min_years: 40`, yielding `37–58y` soft anchors while keeping `era_min_years: 30` and `era_max_years: 75`).
   - Change `era_late_fatigue_start_years: 46 → 48` and `era_late_fatigue_per_year: 0.06 → 0.05`.
   - Target natural era duration spread: **`34–54y`**, with `<= 1` closed era at `30y` per 200y run and `post_1350 >= 1` preserved across all seeds & presets.
3. **Mid-run Verification Targets (Coordinate with `@helium-balance`):**
   - Ensure `peaceful_dao`, `standard`, `turbulent_jianghu`, and `cataclysmic_chaos` on **Seed 11** produce **at least 3 distinct Era #2 archetypes** (ideally `golden_trade`/`immortal_ascendance`, `waning_qi`/`golden_trade`, `warring_sects`, `demon_tide`), and `turbulent` ≠ `cataclysmic` over the full 200y sequence.

### A.2 Calm `10×` `"story"` Auto-Pause Cadence (`game_session.gd:17095-17135`, `assets/data/observer_mode.json:414`)

**Cycle 7c trigger breakdown (`auto_pause_audit.by_trigger_id`):**
- `watched_npc_duel`: **49–86** matched triggers / 200y (only `per_trig_gap = 8` seasons = `2y`!)
- `watched_npc_death`: **33–49** matched triggers / 200y (currently **bypasses** `min_pause_gap_seasons` entirely at `game_session.gd:17100`!)
- `great_power_shift`: **9–96** matched triggers / 200y (`per_trig_gap = 16` = `4y`, explodes in `turbulent`/`cataclysmic`!)
- `watched_milestone`: **13–34** matched triggers / 200y (`per_trig_gap = 8` = `2y`)
- `watched_betrayal`: **2–10** / 200y (`per_trig_gap = 0`)
- `watched_npc_arc_climax`: **1–9** / 200y (`per_trig_gap = 0`)
- `watched_npc_realm_breakthrough`: **0–3** / 200y (`per_trig_gap = 0`)
- `era_shift`: **4–5** / 200y (exempt — always pause!)

**Recommended Cycle 8 Tuning (`@helium-sim` — `game_session.gd`, plus note for `observer_mode.json`):**
> **Ownership note:** `@helium-sim` owns `src/gameplay/session/game_session.gd` (NOT `assets/data/observer_mode.json`). Enforce floors safely in `game_session.gd:17095-17125` (e.g., `maxi(8, ...)` or via a data-driven follow-up PR bumping `observer_mode.json:414` `"min_pause_gap_seasons": 4 → 8`).

| Knob / Trigger | Cycle 7 | **Cycle 8 Target** | Cooldown Rationale |
|---|---:|---:|---|
| Global `min_pause_gap_seasons` | `4` (`1y`) | **`8` (`2y`)** | Stops back-to-back multi-season pauses during early-century bursts. |
| `great_power_shift` `per_trig_gap` | `16` (`4y`) | **`32` (`8y`)** | In `cataclysmic`/`turbulent`, Top-6 flips every 2–4y; 8y keeps only landmark shifts. |
| `watched_npc_duel` `per_trig_gap` | `8` (`2y`) | **`20` (`5y`)** | Cuts `49–86` duel triggers down to `~12–20` dramatic clashes per 200y. |
| `watched_milestone` `per_trig_gap` | `8` (`2y`) | **`20` (`5y`)** | Keeps signature forging / founding / usurping moments special. |
| `watched_betrayal` `per_trig_gap` | `0` | **`12` (`3y`)** | Prevents consecutive double-pauses around linked betrayal arcs. |
| `watched_npc_arc_climax` `per_trig_gap` | `0` | **`12` (`3y`)** | Gives room to breathe between major arc finales. |
| `watched_npc_realm_breakthrough` `per_trig_gap` | `0` | **`16` (`4y`)** | Non-HT breakthroughs won't chain-pause inside one decade. |
| `watched_npc_death` | Exempt (`0`) | **Keep exempt** *(coalesce same-season deaths into 1 banner; if a watched duel kills them under `spoiler_safe_duels`, it is already 1 pause!)* | Players always want to mourn a watched favorite — just never twice in the same duel. |
| `era_shift` / `world_era_change` / `run_until_target_reached` | Exempt | **Keep exempt** | Rare (`4–5 / 200y`) and essential macro anchors. |

**Projected Cycle 8 Cadence:**
- Standard seeds (`11, 23, 37, 41, 53`): **`~68–88` pauses / 200y (`17–22 / 50y`)** — right in the `16–24 / 50y` calm sweet spot!
- `turbulent_jianghu` / `cataclysmic_chaos`: **`~76–96` pauses / 200y (`19–24 / 50y`)**.
- Early `Y1200_1250` storm drops from `45–60` → **`~20–28`**, feeling purposeful and cinematic instead of noisy.

### A.3 Watched-Cast Survivability & Drama Density (`ADR-0002` Compliant)

1. **Sim-Side (`@helium-sim` — `npc_milestones.gd`, `world_sim_core.cpp`, `npc_agency_engine.gd`):**
   - **Never** read `observer_watched` inside simulation rolls (`ADR-0002`). Instead apply fairness universally to all Special Cast (`_is_special_cast_person`).
   - **Fix `max_watched_gap_years = 63.75y` → `<= 25y`:** Audit why `_cast_quiet_seasons()` / `_milestone_next_wait_season()` (`npc_milestones.gd:480-535`) missed two living cast members on `seed11` and `cataclysmic_chaos` (likely seclusion/captivity/realm-freeze or `wait_buckets` eviction not re-queued on wake). Guarantee every living Special Cast member gets at least 1 permanent `life_ledger` beat every `<= 22y`.
   - **Lift `cataclysmic_chaos` `cast_100y_distinct_kinds_mean` (`5.704 → >= 6.2`):** Expand unseen-kind eligibility for Realm 0–1 cast (allow non-lethal `quest_relic`, `rival_clash`, `mentor_counsel`, or `seclusion_breakthrough` equivalents even before `realm >= 2`) and raise the unseen-kind weight multiplier from `×3.5 → ×4.0` when `distinct_kinds < 6`.
   - **Survivable Cast Depth under Cataclysm:** Slight defensive escape bias for `cautious` / `loyal` low-realm Special Cast facing lethal war battles (data-driven in `npc_agency.json`, preserving organic tragedy while cutting pointless Realm-0 war wipeouts so more cast reach Core Formation / Nascent Soul arcs!).
2. **UI-Side Cycle 8 Quick Win (`@helium-ui` — `season_pause_banner.gd` / `observer_spotlight_strip.gd`):**
   - When a watched NPC dies (`watched_npc_death` row in `SeasonPauseBanner`), display a **1-click `"Follow Heir/Rival"`** chip if the payload includes a living linked kin/disciple/killer ID (zero sim mutation — purely UI watchlist swap via `session.observer_set_watch`). This keeps players emotionally engaged through `Y1300–Y1400` without touching `ADR-0002`!

---

## Part B — Post-Merge Loop Juice Specification

These three features are **scoped strictly post-merge** so Cycle 8 stays focused on clearing `>= 98%` across all auditors. Every feature below respects `ADR-0002`, `ADR-0006`, `ADR-0010`, and `SAVE_VERSION = 3` (zero new `WorldDB` tables).

### B.1 Feature 1 — Year-1201 Opening Flashpoints ("Where to Look First")

**Player Problem:** Opening Observer Mode onto a continent of 5,100 living cultivators and 80+ sects causes immediate *choice paralysis* — the player doesn't know who is interesting until Year 1225.

**Design:**
On the first Observer frame (`Y1200–Y1201`), a pure read-only query (`GameQuery.opening_flashpoints(session)`) surfaces **exactly 3 deterministic, seed-keyed dramatic hotspots** derived strictly from real initial world state (zero `session.rng` draws, zero DB writes):

| Slot | Archetype | Deterministic Selection Rule | Example Player Hook |
|---|---|---|---|
| **1. Powder Keg** | Rivalry / Feud / Border Dispute | Living Special Cast pair with highest mutual enmity/rivalry or bordering sects with highest tension (`relation == "war" \| "feud"`). | *"Two sworn rivals share one province — spark or watch?"* |
| **2. Aging Titan** | Succession Watch | Oldest living `Hóa Thần` / `Nguyên Anh` sect leader (highest remaining lifespan ratio pressure) with `>= 2` high-realm elders. | *"A Great Sect patriarch nears the end of his lifespan."* |
| **3. Rising Star** | Prodigy / Contested Seat | Youngest living Special Cast member (`realm 0–1`, high talent) positioned near an active secret realm, ruin, or high-Qi vein. | *"An ambitious outer disciple stands beside an awakening vein."* |

**UI Integration:**
- Rendered as a compact, dismissible Rosewood **Opening Flashpoints Card** docked cleanly inside the open map corridor right beneath `ObserverClockBar` (auto-collapses after first resume or `Year > 1202`; recallable via a subtle button in `ObserverWatchlistPopover`).
- Each flashpoint card displays:
  - Painted category badge (`badge_cat_duel` / `badge_cat_era` / `badge_cat_realm`) — zero raw Unicode.
  - Localized 1-line hook (`observer_mode.json` / `en.po` + `vi.po`).
  - **2 crisp buttons:**
    1. `[Watch & Jump]` — pins the primary actor(s)/sect (`session.observer_set_watch`), pans the map camera (`_center_camera_on_place`), and switches to the relevant lens (`live_dramas` or `titans_relics`).
    2. `[Nudge]` *(optional, God Mode consent-gated)* — opens `GodModeDrawer` pre-targeted at that entity (`_open_god_drawer(tab, kind, id)`).

**Architecture & Guardrails:**
- Pure query in `src/gameplay/session/query_grand_sim.gd`: `static func opening_flashpoints(session: GameSession) -> Array[Dictionary]`.
- Zero persistence needed — computed deterministically from Y1200 state; hidden once `year > 1202` or dismissed via transient UI flag.
- Zero effect on mortal playthroughs (`MORTAL_PLAY`) or headless soaks.

---

### B.2 Feature 2 — 1-Click *"Jump & Follow Drama"* (Chronicle Headlines & Auto-Pause Banner)

**Player Problem:** Today `SeasonPauseBanner` (`src/ui/hud/season_pause_banner.gd:1032-1120`) emits `entity_clicked(kind, id)` which opens `CharacterWindow` / `SectWindow` / `PlaceDetails` (`map_screen.gd:23391-23421`), and `NewsWindow` (`src/ui/windows/news_window.gd:958-1000`) emits `open_requested` and `strategic_cta_requested`. Neither lets the player **immediately lock camera follow + watch + inspect** in one effortless click when a dramatic headline catches their eye.

**Design — Unified `jump_follow_requested` Action:**
Add a compact secondary painted eye-pin icon button (`[Follow]` / `[Watch & Follow]`, icon `badge_observer_eye`) beside every clickable NPC/place/duel row in:
1. **`SeasonPauseBanner`** (`PauseRow_%d` & Recap rows)
2. **`NewsWindow`** (Chronicle headline cards)
3. **`WorldLegendsWindow`** (`Eras` / `Dramas` event rows)

**Signal & Execution Contract (`ADR-0006` clean):**
```gdscript
# On SeasonPauseBanner, NewsWindow, WorldLegendsWindow:
signal jump_follow_requested(kind: String, entity_id: String, place_id: String)
```
Routed in `map_screen.gd` to a single new coordinator method `_on_observer_jump_follow(kind, entity_id, place_id)`:
1. If `kind == "npc"`:
   - Calls `session.observer_set_watch("npc", entity_id, true, 2)` (idempotent — only adds if not already watched, showing subtle toast if watchlist hits 32-entry cap).
   - Sets `_observer_followed_pid = entity_id` & `_observer_selected_pid = entity_id`.
   - Centers camera via `_center_camera_on_npc(entity_id)` (fallback `_center_camera_on_place(place_id)` if dead/unmapped) with a brief golden-jade sumi-e **focus ripple** on the destination tile (`_map.trigger_travel_ripple(world_pos)`).
   - If the headline is a live drama/war, automatically pulses the map to `live_dramas` lens *or* keeps user's chosen lens if locked explicitly (`_observer_map_lens_explicit`).
   - Refreshes `ObserverSpotlightStrip` immediately so the newly followed cultivator appears in the Z3 strip.
2. If `kind == "sect"`: watches sect + centers on HQ + opens `sect_realms` highlight.
3. If `kind == "place"`: centers on `place_id` + fires focus ripple + opens place plate.
4. **Death-Row Succession Torch Variant:** When a `watched_npc_death` row carries `heir_id` / `disciple_id` / `killer_id`, render a second inline chip (`[Follow Rival]` / `[Follow Disciple]`) invoking the exact same handler!
5. **Keyboard Shortcut:** Press `F` while any row button in `SeasonPauseBanner` / `NewsWindow` has keyboard focus to trigger Jump & Follow instantly.

**L10n Keys (EN / VI):**
- `ui.observer.jump_follow`: `"Follow"` / `"Theo dõi"`
- `ui.observer.jump_follow_tip`: `"Center camera, pin to watchlist, and follow this drama on the map (F)."` / `"Đưa góc nhìn tới vị trí, ghim theo dõi và bám sát diễn biến trên bản đồ (F)."`
- `ui.observer.follow_heir`: `"Follow Heir"` / `"Theo truyền nhân"`
- `ui.observer.follow_killer`: `"Follow Killer"` / `"Theo hung thủ"`
- `ui.observer.watchlist_full`: `"Watchlist full (32/32) — unpin a cultivator to follow."` / `"Danh sách theo dõi đã đầy (32/32) — bỏ ghim một người để tiếp tục."`

---

### B.3 Feature 3 — *"Ripple Result"* Feedback Cards on God Interventions

**Player Problem:** Currently, enacting a divine decree in `GodModeDrawer` (`map_screen.gd:22624-22690`) plays a ripple animation (`NonCombatVfxFx.play_divine_ripple`), chimes the divine bell, and updates a 1-line text reply (`_god_drawer.show_reply(...)`). While `god_mode_ops.gd` *already* writes `intervention_id` (`div:<season>:<count>`) and stamps `event.data["cause_ref"] = intervention_id` (`god_mode_ops.gd:518-529, 660-675`), and `GodModeDrawer` Tab 4 (`Ripples`) *already* supports expandable `"What Happened Since ({n})"` rows (`god_mode_drawer.gd:6875-6919`), **the player does not feel the immediate dramatic payoff or get notified years later when their intervention bears fruit!**

**Two-Beat Design (Zero New WorldDB Tables — Reuses `intervention_log` & `cause_ref`):**

#### Beat 1 — Immediate *Decree Receipt* Card (Before → After Delta)
Right when `_on_god_mode_op_done(res)` returns `{ok: true, noop: false}`:
- Upgrade the `GodModeDrawer` footer reply strip (and/or display a subtle **4.5-second non-blocking Decree Receipt card** right beside the drawer, mirroring the `_gp_banner` style at `map_screen.gd:662-674`!) containing:
  - Painted `seal_thien_dao` icon + Decree Title (`op_label`).
  - **2–3 compact Before → After delta chips** (e.g., `Realm: Foundation → Core Formation`, `Relation: Neutral → War`, `Vein Qi: 1.00× → 3.00×`, `Treasury: 42,000 → 142,000 Spirit Stones`).
  - **Quick Action Row:** `[Jump to Map]` (`_center_camera_on_place` / `_center_camera_on_npc`), `[Watch Target]` (`observer_set_watch`), and `[Inspect Ripples]` (calls `_god_drawer.open_for_ripple(intervention_id)`).
- On Story Seeds (multi-op combos like `spark_coalition` or `shatter_the_hegemon`), coalesce into **one unified Receipt Card** summarizing all 3–5 effects rather than flashing separate lines!

#### Beat 2 — Delayed *"Divine Echo"* Payoff Card (Months / Years Later)
During Observer frame updates (`_on_observer_frame_received` / `map_screen.gd:20680`), inspect the new season's emitted events/recap delta for any event carrying a non-empty `cause_ref` matching an entry in `intervention_log` (already persisted in `SAVE_VERSION = 3`!):
- When a **major** causal echo occurs (breakthrough, duel kill, war victory, sect schism/shatter, ruin formed, artifact claimed), trigger a **golden-accented non-blocking `"Divine Echo"` toast card** (max 1 per 4 seasons to prevent spam, hover-pausable):
  - Header: **`DIVINE ECHO`** / **`DƯ ÂM THIÊN ĐẠO`** + elapsed time (*"11 years after you anointed {target}"*).
  - Body: the actual headline generated by `ProseComposer` (e.g., *"{target} slew the elder of {sect} in revenge."*).
  - CTAs: **`[Trace Decree]`** (calls `open_for_ripple(cause_ref)` in `GodModeDrawer` Tab 4!) + **`[Follow]`** (Jump & Follow handler from B.2!).
- In `SeasonPauseBanner`, tag any row whose `cause_ref != ""` with a subtle `seal_thien_dao` micro-badge + tooltip (*"Ripple of decree div:..."*) so players immediately spot which dramas their own hand set in motion!

**Architecture & Guardrails:**
- **Zero new save schema (`SAVE_VERSION = 3`):** Reads existing `intervention_log` and `event.data["cause_ref"]`.
- **Zero `WorldDB` in `src/ui/` (`ADR-0006`):** Extend the dict returned by `GameSession.god_mode_op()` / `GameQuery.intervention_log()` with optional additive `before_after: Array[Dictionary]` and pass `cause_ref` through observer snapshot `recap_delta` rows.
- **Zero `session.rng` impact (`ADR-0002`):** Purely presentation/telemetry over events that already fired.
- **Strict L10n (`ADR-0010`):** Full EN/VI keys under `ui.god.receipt.*` and `ui.god.echo.*`; zero raw Unicode chrome; zero banned `"LT"` currency abbreviation (`R-12`).

---

## Sequencing & Acceptance Metrics

| Phase | Owner | Deliverable | Measurable Exit Gate |
|---|---|---|---|
| **Cycle 8 (Now)** | `@helium-sim` | Preset authority (`peaceful_dao`, `turbulent_jianghu`, `cataclysmic_chaos`), widened era jitter (`37–58y`), calm `"story"` auto-pause cooldowns, `<= 22y` living cast gap, `cataclysmic` `distinct_kinds >= 6.2` | `>= 3` distinct Era #2s across 4 presets on Seed 11; `turbulent` ≠ `cataclysmic` sequence; `<= 1` closed era at `30y`; `16–24` pauses / `50y`; `max_watched_gap_years <= 25y`; `cataclysmic dk >= 6.0` |
| **Cycle 8 (Optional UI)** | `@helium-ui` | 1-click `[Follow Heir/Rival]` chip on `watched_npc_death` banner rows | `crawl_ui.gd` `0/0/0/0`; clean EN/VI layout at `1280×720` & `1920×1080` |
| **Post-Merge Juice 1** | Sim + UI | `GameQuery.opening_flashpoints()` + corridor card (`Y1200–Y1202`) | 3 deterministic hotspots per seed (`0` RNG draws); `[Watch & Jump]` works in 1 click |
| **Post-Merge Juice 2** | UI | Unified `jump_follow_requested` + `F` hotkey across `SeasonPauseBanner`, `NewsWindow`, `WorldLegendsWindow` | 1 click centers camera, watches entity, focuses spotlight strip |
| **Post-Merge Juice 3** | Sim + UI | Decree Receipt Before→After card + delayed *"Divine Echo"* toast + `seal_thien_dao` badge on pause rows | `cause_ref` trace jumps directly to `GodModeDrawer` Tab 4; `0` new WorldDB tables (`SAVE_VERSION = 3`) |
