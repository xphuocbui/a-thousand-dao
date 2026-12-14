# Phase 0 Tri-Review — Observer & God Mode (#50), All-Agent NPC Agency (#51), UX Spec, ADR-0017

> **Reviewer**: Claude (Opus 5.5), independent headless review (`/design-review` + `/ux-review` + UX improvement pass + `/architecture-review` + `/consistency-check`)
> **Date**: 2026-12-14
> **Scope read in full**: `design/gdd/observer-god-mode.md`, `design/gdd/npc-agency-and-arcs.md`, `design/ux/observer-and-chronicle.md`, `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md`, `production/plans/living-world-observer-god-mode.md`, ADR-0011 amendment (L382–406), ADR-0014 amendment (L393–416).
> **Spot-checked**: the 2026-12-14 amendments in `living-world-tick.md`, `time-and-turn.md`, `save-load.md`, `regional-economy-trade.md`, `achievements.md`, `codex-karmic-carryover.md`, `game-concept.md`, `systems-index.md`; `design/registry/entities.yaml` (Observer/Agency formulas and constants); `design/ux/hud.md` (Layout Zones, keyboard and Esc rules); `design/gdd/travel-map.md` (speeds); `design/art/art-bible.md` (the palette hex codes only); `assets/data/world_history.json` and `assets/data/cast_life_events.json` (counts and schema).
> **Code checked**: `src/gameplay/session/game_session.gd`, `session_persistence.gd`, `session_succession.gd`, `game_query.gd`, `src/gameplay/world/world_ticker.gd`, `cast_life_engine.gd`, `src/gameplay/economy/money_ledger.gd`, `src/gameplay/combat/ranking/rating_service.gd`, `src/gameplay/sects/sect_politics.gd`, `src/gameplay/world/evergreen_world_cycles.gd`, `src/ui/greybox/map_save_coordinator.gd`, plus grep counts over `src/gameplay/session/` and `src/ui/`.
> **Code-claim labels**: **[V]** = verified by reading the code at the cited line. **[NV]** = not verified (inferred, or not read line by line).

---

## Verdicts

| Track | Verdict | One-line reason |
|---|---|---|
| **GDD #50 Observer & God Mode** | **NEEDS REVISION (major)** | Four things sit on code contracts that do not exist or behave differently: spectator replays, the money formula, Possession hydration, and the observer season path. Watching at fast speed would also change the world's history. |
| **GDD #51 All-Agent NPC Agency** | **NEEDS REVISION** | The core concept is sound, but several things it needs are undefined: arc seeding and advancement, encounter rolls, and the actor lock. NPC travel speeds contradict Travel & Map, the "60–80 arcs" band cannot be reached, and the tick and save budgets are not backed by worst-case arithmetic. |
| **UX Spec `observer-and-chronicle.md`** | **NEEDS REVISION** | Strong structure and accessibility work. But the layout does not fit at 1280×720 (no room left for the map corridor or the banner), `Space` and `Esc` collide with existing input rules, its `save["frontend"]` keys disagree with ADR-0011 and save-load, and the "inspect while running at 10×" promise cannot hold under ADR-0006 D6. Art Bible compliance was checked for the palette only; §§1–4 rules beyond the palette were **not assessed**. |
| **ADR-0017 / Architecture (incl. ADR-0011/0014 amendments, Master Plan)** | **FAIL — do not accept yet** | Six blockers (below). The `player == null` work is badly underestimated, mode state is stored in three places, the stated tick headroom ignores the measured GDScript oracle, and the plan has no stories for the riskiest work. |
| **Cross-Doc Consistency** | **FAIL** | 22 concrete drifts in key names, schemas, signatures, APIs, paths and phase order (§D table). |

**Finding counts:** **P0 = 6**, **P1 = 39**, **P2 = 16**, **P3 = 17** (total 78). P1-39 is filed under §B, just before P1-20.

---

## P0 — Blockers (must be fixed before ADR-0017 acceptance and before Phase 1 code)

### P0-1 · A spectator replay can contradict recorded history
- **Where:** `observer-god-mode.md` Rule 6 and AC-OG-09; `adr-0017` §4 (L137–146) and Risk 1 (L347–348); `adr-0014` amendment §2 (L406); UX §4.2 `[Spectate ⚔]`.
- **Problem:** World duels in S5 are **not** fights. They are one closed-form roll: `ratings.world_fight(a, b, rng)` at `world_ticker.gd:1005` returns `{win: rng.randf() < chance}` (`rating_service.gd:1175-1195`) **[V]**. These duels have no `fight_seed`, and `CombatService` never runs. ADR-0014's amendment also requires S8.3 arc and co-location duels to stay closed-form (`world_fight`). ADR-0017 §4 then "replays" these duels by compiling both fighters and running `CombatService.resolve()` with a `fight_seed`. That is a different fight model, so the replay's winner can differ from the recorded `winner_id`. A watched NPC who died in the world could win their own replay.
  - After a lethal duel the loser is recompiled from their **post-death** record, with the estate already settled and items moved, so even the fighters shown are wrong.
  - AC-OG-09 only checks that two replays match each other, which hides the bug.
  - Risk 1 treats this as minor "post-fight stat drift". It is a model mismatch.
- **Fix:**
  1. The descriptor stores the outcome **and** a compact pre-fight build fingerprint for both sides. That is a compiled-fighter snapshot or build hash, kept in a bounded transient cache, plus `chance` and `roll`.
  2. `replay_spectator_fight()` becomes an **outcome-conditioned reenactment**. Iterate `k = 0..K` (`K = replay_seed_search_max`, for example 32) over `RngUtils.stable_hash([fight_seed, k])` until `CombatService.resolve().winner == winner_id`, so the result is deterministic and matches history. If no seed matches, play the best match and label it "Reenactment".
  3. Derive `fight_seed` from a keyed stream for S5, CastLifeEngine and S8.3 duels. Never draw it from `session.rng`.
  4. Rewrite AC-OG-09: the replay winner `== winner_id`, both fighters use their pre-duel builds, and the replay stays deterministic across two runs.

### P0-2 · `rating_stride` makes world history depend on viewing speed (ADR-0002 break)
- **Where:** `observer-god-mode.md` Rule 4 and Formula C, AC-OG-07; `adr-0017` §3.3 (L127–131); `adr-0014` amendment §4 (L411–413); `time-and-turn.md` 13b.
- **Problem:**
  - `world_fight` reads each NPC's rating record `base` and `offset` (`rating_service.gd:595-610`, `peek_person`) **[V]**.
  - Those records are updated when rating batches are applied: `_roll_ratings()` → `_apply_batch()` → `ratings.apply_batch(b)` → `_set_base(rec, p.result.base, …)` (`game_session.gd:12874-12880`; `rating_service.gd` `apply_batch`) **[V]**.
  - S5 takes the `world_fight` path whenever `ratings.enabled()` is true (`world_ticker.gd:1004-1006`); otherwise it falls back to `CombatPower.duel` **[V]**.
  - Formula C skips batches at 4×/10× (stride 4 or 12), so ratings go stale and **S5 duel outcomes, and every death, inheritance and war that follows, change with the clock speed the player picked**. The same seed watched at 1× and at 10× gives two different worlds. Observer play also diverges from mortal play.
  - This breaks the ADR-0002 determinism rule (TR-sim-001) and quietly undermines *A World That Remembers*.
- **Fix:** Choose one and lock it in ADR-0017 §3.
  - **(a)** Throttle only the *display* of ratings, never when they are *applied*. Every season still plans and applies its batch, and the stride limits only UI ranking refresh and `ratings_stale` toasts.
  - **(b)** If CPU forces throttling, make the stride a **world-state constant fixed per save**, independent of speed, so every speed produces the same history.
  - Add an AC: the same seed run 40 seasons at `1x` and at `10x` (and in mortal play with an identical idle player) yields an identical world `state_hash`.

### P0-3 · The `player == null` contract is wrong in specifics and badly underestimated
- **Where:** `adr-0017` §1.2 (L81–84) and §3.1 (L120); `observer-god-mode.md` Rule 1; plan Story 1.1 (L83–99); `living-world-tick.md` Rule 2.
- **Problem:**
  - **Save crashes.** `session_persistence.gd:43` writes `"player_id": s.player.id` unconditionally **[V]**, so every detached save would crash. ADR-0011's amendment only covers `load_dict`.
  - **Load refuses.** `session_persistence.gd:176` refuses an empty `player_id` **[V]**.
  - **`_yearly()` is player-only.** ADR-0017 §3.1 has `_pass_observer_season()` call `_yearly()` on Spring, but `_yearly()` (`game_session.gd:1653-1681`) handles only the player: stipend via `player.sect_id`, `formations.pay_upkeep(player)`, `db.get_record("people", player.id)` **[V]**. It would crash, and it contradicts GDD Rule 1 ("skips player focus").
  - **Ratings never start.** `_start_ratings()` returns early on `life_over` and passes `player` and `sheet()` to `ratings.plan_season(...)` (`game_session.gd:12829-12841`) **[V]**.
  - **The cited biography block dereferences the player.** The exact block the docs cite (`game_query.gd:1982`) does `str(s.player.id)` **[V]**.
  - **Blast radius.** Counts of `player.` references: `game_session.gd` 940, `session_succession.gd` 221, `game_query.gd` 188, `session_multi_runner.gd` 114, `advisor.gd` 42. `map_screen.gd` mentions `player` 119 times, and 63 files under `src/ui/` mention `player` **[V, grep counts]**.
  - **No plan coverage.** The plan has no story or estimate for this audit, and its risk register has no entry for it.
- **Fix:**
  1. Do **not** bolt guards onto `_pass_season`. Build a separate `_pass_world_only_season()` on top of the existing precedent `SessionSuccession.advance_world_only()` (`session_succession.gd:1788-1801`) **[V]**, which already ticks the world with no active player. Add only the world-side yearly work, never `_yearly()`.
  2. Make `to_dict` and `load_dict` mode-aware: write `player_id = ""` only when `w_observer_state.session_mode` is an observer state.
  3. Add **Story 1.0 "Null-player audit"** before Story 1.1. Cover every `## Read-only.` / `## Action.` method in `GameSession`, `GameQuery`, `Advisor` and `StateSnapshot`, plus the UI refresh paths in `map_screen.gd`. Gate it with a test that drives each allowlisted read in `OBSERVER_READONLY` and asserts no error.
  4. Add this to the plan's risk register as High/High.

### P0-4 · Session mode has three sources of truth, and post-death keeps `life_over = true`
- **Where:** `adr-0017` §1 (L69–96) and §6.1 (L178); `adr-0011` amendment §2 (L391–393); `save-load.md:224`; UX §1.1 (1C, 1F, 1G).
- **Problem:**
  - **Three stores.** Mode lives in `w_observer_state.observer_mode` and `sandbox_mode`, in `playthrough_status == "observer"`, **and** in `player == null`.
  - **Only one entry path sets the status.** Only `enter_observer_mode("post_death")` sets `playthrough_status = "observer"`. New-game observer, mid-run detach and detach from possession never set it, and `POSSESSED_SANDBOX`'s status is unspecified.
  - **Shipped code branches on the status.** It checks `playthrough_status != STATUS_ACTIVE` and `== STATUS_SUCCESSION` in many places (e.g. `game_session.gd:4607, 4639, 4795, 6135, 9476, 9694`) **[V]**. The real constants are `active | succession | ended` (`karmic_rules.gd:8-10`) **[V]**, and ADR-0017 L178 forgets `"succession"`.
  - **Post-death keeps `life_over`.** `enter_observer_mode("post_death")` *requires* `life_over == true` and never clears it. As a result:
    - `is_life_over()` stays true and `pending_blocker()` returns `{kind: "life_over"}` (`game_session.gd:808-817`) **[V]**.
    - Shipped gates refuse actions on the `"life_over"` blocker kind (`game_session.gd:4643, 4849`) **[V]**. Any session action that `POST_DEATH_OBSERVER` reuses, such as Possession hydration or a future God op routed through an existing action, inherits that refusal unless the observer path bypasses it explicitly.
    - Ratings never start, because `_start_ratings()` returns on `life_over` (`game_session.gd:12830`) **[V]**; see also P0-3.
  - **Continue mode is unanswered.** After *Keep Watching World* in Continue mode (`STATUS_SUCCESSION`), can the player still choose an heir later? Nothing says.
- **Fix:**
  1. Persist **one** canonical `session_mode` enum (the 5 states) in `w_observer_state`. Derive `observer_mode` and `sandbox_mode` from it, and keep `sandbox_latched` as a separate monotonic bit.
  2. Define `playthrough_status` for each state:
     - `OBSERVER_*` → `"observer"`;
     - `POSSESSED_SANDBOX` → `"active"`;
     - post-death → `"observer"`, with `_last_death_*` archived and `life_over` reset to `false`.
  3. Rewrite `pending_blocker()` to return `"none"` in observer states.
  4. Rule on Continue-mode heirs explicitly. Recommendation: Keep Watching **forfeits** the pending succession, with a confirm modal that says so, so karma cannot be banked twice.

### P0-5 · The Possession "SessionSuccession hydration path" does not exist as claimed; prior-host state duplicates shipped code
- **Where:** `observer-god-mode.md` Rule 8 and AC-OG-14; `adr-0017` §1.3 (L90–93); `codex-karmic-carryover.md:69` amendment; plan Story 2.2.
- **Problem:**
  - **`Character.from_world_record` does not exist.** Only `Character.from_dict` exists (`character.gd:1411`) **[V]**.
  - **`succeed_heir` cannot be reused.** It requires `MODE_CONTINUE` and `STATUS_SUCCESSION` and spends karma (`session_succession.gd:691-700`). Through `_reset_successor_session` it also increments `continue_generation` and `fated_continue_generation`, resets `k_new_this_life` and `recognition_used`, and installs `pending_perk_offer` (L636-662) **[V]**. Reusing this path for Possession would corrupt karmic and generation counters and offer perks.
  - **Prior-host state already exists in code.** `_mark_prior_player()` sets `prior_player = true` and `is_player = false`, syncs the purse, and calls `_record_prior_player()`. That function writes `w_meta.prior_player_ids` and `ticker.protected_person_ids` (S11 protection) (`session_succession.gd:670-688, 1774-1785`) **[V]**. The docs invent a parallel `prior_observed_host` flag and `w_observer_state.prior_hosts` list, which will drift from it.
- **Fix:**
  1. Extract a side-effect-free `SessionSuccession.hydrate_player_from_record(s, pid) -> Character`, with no karma, perk, generation or estate steps. Possession and heir succession both call it.
  2. Detach and possession reuse `_mark_prior_player` / `_record_prior_player`.
  3. Either delete `prior_observed_host` and `prior_hosts`, or define them as documented aliases of `prior_player` and `prior_player_ids`.
  4. Fix `codex-karmic-carryover.md:69` ("reuses this SessionSuccession heir hydration path").

### P0-6 · The MoneyLedger contract does not match the code, and the AC passes without testing anything
- **Where:** `observer-god-mode.md` Formula B (L122–142) and AC-OG-10; `adr-0017` §2.3 (L107–110) and Key Interfaces (L272–274); `regional-economy-trade.md` amendment (L8, L565, L615); `entities.yaml` `divine_ledger_gap` (L4157–4172); plan Story 2.1.
- **Problem:**
  - **Different formula.** The shipped ledger computes `gap = (M_now − M_start) − (minted − burned − player_net)` over cause-keyed `minted{}` and `burned{}` dicts (`money_ledger.gd:477-489`) **[V]**. Formula B uses buckets that exist in neither the code nor Formula H (`mine`, `auction_net`, `burn_upkeep`, `burn_dead`) and **drops `player_net`**.
  - **Invented API.** ADR-0017 invents `divine_grant(target_kind, target_id, amount)`. The code already supports `mint(holder, n, "divine")` and `burn(holder, n, "divine")` with holder strings **[V]**.
  - **Interventions fall outside any audited window.** God ops run *between* ticks, but `open_season()` resets the books and re-measures M at the next tick's S1 (`money_ledger.gd:457-466`; called at `world_ticker.gd:284-285`) **[V]**. AC-OG-10's "`|gap| < 1e-5` across 20 seasons" therefore passes even if divine booking were wrong.
  - **No runtime check.** `season_check()` has **zero callers in `src/`** **[V, grep]**, so conservation is only checked by tests.
  - **Unbooked purse moves.** The player purse is **outside** M (`money_ledger.gd:11-15`) **[V]**. Possession turns an NPC purse (inside M) into a player purse (outside M), and detach reverses it. Neither move is booked, so M jumps by the purse.
- **Fix:**
  1. Replace Formula B with `divine grant = mint(holder, n, "divine")` and `divine drain = burn(holder, n, "divine")`. That needs no new fields; the "zero-default buckets" become `minted["divine"]` and `burned["divine"]`.
  2. `GodModeOps` opens its own **intervention window**: measure `M_before` with `money_in_world()`, apply the op, then assert `gap == 0` over that window.
  3. Possession books the purse as a `transfer(npc_holder, "player", purse, "possess")`, which moves `player_net`; detach books the reverse.
  4. Rewrite AC-OG-10 to assert the gap over the op window **and** over the next tick.
  5. Fix `regional-economy-trade.md`, `entities.yaml` and ADR-0014 amendment §5 to match.

---

## P1 — Concerns, Inconsistencies & Code-Contract Gaps

### A. GDD #50 (Observer & God Mode)

**P1-1 · No canonical list of auto-pause trigger keys.**
- **Where:** Rule 5 (L40–44); Formula D example (L180); ADR-0017 L135; UX §3.1 and §4.2.
- **Problem:** Rule 5 lists 13 triggers, but the priority order names only 8 keys. Not in the order: war ended, succession, vassal rebellion, sect fall/founding, beast tide, arc stage. The `save["frontend"]` dictionary, the GDD priority list and the UX checkboxes have no shared enum.
- **Fix:** Add a table to #50 with these columns: `trigger_key`, `scope` (`npc`, `sect` or `world`), `priority`, `default_on`, source system and event kind. Reference it from ADR-0017, the UX spec and `observer_mode.json`.

**P1-2 · Formula D's land-Qi clamp is incomplete.**
- **Where:** Formula D (L162–180); AC-OG-13.
- **Problems:**
  - The `target_mult` range `0.25–5.0` contradicts the AC requests of `0.0×` and `10.0×`.
  - `banner_rows` is given as `0..8`, but the knob range is `1–16`.
  - The cited floor source `world_ticker.gd:562` is the sect-seat Qi floor inside the tick (`sect_seat_q ... if qf > 0.1 else 0.1`) **[V]**, not TalentPlace.
  - The formula does not say **where the divine multiplier is stored**, or whether LandQi recomputation or S-steps overwrite it.
- **Fix:**
  - Set the `target_mult` domain to `[0, ∞)` with the clamp shown.
  - Store `qi_mult_divine` on the place record and read it in the LandQi and TalentPlace composition.
  - Cite the real TalentPlace floor.

**P1-3 · God Drawer use during `POSSESSED_SANDBOX` is unspecified.**
- **Where:** Rule 8; States table row `POSSESSED_SANDBOX` ("optional God Drawer").
- **Problem:** Nothing says whether ops may run with a pending event, card or mercy; what targeting the possessed player does (player purse is outside M: P0-6; player `Character` vs WorldDB record sync); or whether ops refresh `StatSheet` and power.
- **Fix:** Ops in `POSSESSED_SANDBOX` require `pending_blocker().kind == "none"`. An op on the player targets the live `Character` and calls `sync_player()`. Add an AC.

**P1-4 · Several edge cases are missing.**
- **Where:** Edge Cases section.
- **Missing cases:**
  - **Who can be possessed:**
    - a Sect Master;
    - a member of the featured cast in an active CastLifeEngine courtship or scenario;
    - an NPC in seclusion or mid-tribulation.
  - **What happens to the possessed body:**
    - an NPC in `agent.travel`: the player's travel model differs, so state which wins;
    - death of the possessed body: is it One Life or Continue rules, and does *Keep Watching* apply?
  - **Results of God ops:**
    - a negative `lifespan_bonus` that ends a life immediately (death cause `"divine"`, estate, succession);
    - relocating an NPC to a hidden or undiscovered site, or across water;
    - an op that targets the dead.
  - **Old saves:** an observer save that was a One Life `"ended"` playthrough.
- **Fix:** Add each case with an explicit outcome.

**P1-5 · `observer_watched` is set on every God-edited NPC, with no cap and no way to clear it.**
- **Where:** Rule 5; ADR-0017 §2.4 (L113).
- **Problem:** The flag gives permanent S11 exemption **and** Tier-0 promotion (#51). A long sandbox session with hundreds of edits creates hundreds of permanent Tier-0 agents (S8.3 cost) and uncompactable records (save size). The 32-slot cap applies only to the watchlist array, not the flag.
- **Fix:** Split the flag in two:
  - `divine_touched`: S11 exemption only, and only while the person has `divine: true` events;
  - `observer_watched`: exactly the members of `watchlist_npcs`, capped at 32, cleared on unpin.

**P1-6 · Acceptance criteria are missing.**
- **Where:** AC list.
- **No AC exists for:** `edit_tie`, `trigger_event` / `trigger_arc`, `trigger_world_cycle`, `edit_trait`, `adjust_lifespan`-induced death, `trigger_tribulation`, `edit_sect_treasury`, vassal loyalty, rebellion, forced succession, the `"divine_intervention"` event and its S11 exemption, `intervention_count`, Keep Watching in Continue mode, the Pause-overshoot promise in Game Feel, priority ordering for the triggers outside the 8-key list, or the frontend-key typed guards.
- **AC-OG-05:** it needs a named API to test "zero karma" against (`KarmicRules.karma_for_life(...) == 0` for sandbox).
- **Fix:** Add one AC per op family plus the items above.

**P1-7 · Stale dependency statuses.**
- **Where:** Dependencies (L203–209, L214); Cross-References (L253, L255); Overview (L18).
- **Problem:** #51 is listed as "Undesigned — next `/design-system` target", the UX spec as "owed", ADR-0017 as "planned", and the six upstream docs as "amendment owed". All of them now exist.
- **Fix:** Update all of these.

**P1-8 · The replay descriptor's `situation` field is undefined.**
- **Where:** Rule 6.
- **Problem:** `situation` has no enum, and `place_id` has no role, since fights are non-spatial (no-spatial-fight rule).
- **Fix:** Define the `situation` enum (`world_duel | cast_scenario | arc | coloc | forced_spar | forced_lethal`) and the fields P0-1 needs (`chance`, `roll`, `build_fp_a`, `build_fp_b`, `lethal`).

### B. GDD #51 (All-Agent NPC Agency)

**P1-9 · Tier membership and demotion rules contradict each other.**
- **Where:** Rule 1 vs Rule 2 and Formula E.
- **Problem:** Tier 1 *includes* anyone who holds a strong tie, and Tier 0 includes active Prodigies. Formula E demotes on idleness and ignores ties and prodigy status. So a feud holder is demoted while still meeting the Tier-1 definition, and only event-driven promotion can bring them back, so they never return. It is unclear whether a tier is derived or sticky.
- **Fix:** Define `tier = min(derived_floor(p), sticky_tier)`:
  - `derived_floor` comes from realm, rank, cast, watched, arc, ties and prodigy status;
  - `sticky_tier` comes from promotions and decays under Formula E;
  - demotion never goes below `derived_floor`.

**P1-10 · "Player-pinned" NPCs feed Tier 0, so world history depends on UI choices, and the "read-only observer" changes the world.**
- **Where:** Rule 1 (Tier 0), Rule 2; #50 Rule 5b.
- **Problems:**
  - **Pins are UI-only.** Mortal outliner pins live in `save["frontend"]`, which is UI-owned and never read by the simulation (ADR-0007). Simulation code cannot read them without breaking ADR-0007.
  - **Watching changes fates.** Watching promotes an NPC to Tier 0, which means evaluation every season, more ambitions and more arcs. That raises their mortality, so **watching changes their fate**. Two read-only observers with different watchlists get different histories, which contradicts "`OBSERVER_READONLY` … without altering simulation integrity" (#50 Overview).
- **Fix:** Drop "player-pinned" from the Tier-0 rule. Then choose and document one:
  - **(a)** Watching affects only *reporting* fidelity (replay descriptors, auto-pause); agency tier stays world-derived. **Recommended.**
  - **(b)** Accept the observer effect explicitly and label it in the UX ("Watched cultivators live more eventful lives").

**P1-11 · NPC travel speeds contradict Travel & Map, and the 12-season clamp teleports NPCs.**
- **Where:** Formula C (L144–159).
- **Problem:**
  - **The values disagree with Travel & Map.** #51 uses `350/700/1400/2800/5000 km/season` by realm. Travel & Map defines `v_mode` in tiles per season with 25 km tiles (`travel-map.md:219, 737`): road 54 tiles (~1,350 km), wilderness 18 tiles (~450 km), and flight FE/CF/NS/DT at 135/200/290/400 tiles, which is **3,375 / 5,000 / 7,250 / 10,000 km** **[V]**.
  - **NPCs are slower than the player.** A Trúc Cơ NPC (700 km) moves about 5× slower than a Trúc Cơ player flying (3,375 km).
  - **The continent is 13,300 × 8,900 km.** A Luyện Khí NPC crossing it at 350 km/season needs about 38 seasons, but `max_npc_travel_seasons = 12` makes the remaining ~26 seasons of distance vanish.
- **Fix:** Precompute a place-pair travel-cost matrix from Travel & Map Formula D for each mode band: on foot (road or wilderness) below Trúc Cơ, flight from Trúc Cơ up. 254 places give about 64.5k pairs; as PackedFloat32 per mode band that is about 0.25 MiB in memory, not saved. Drop the invented km speeds. Raise the clamp to a "route too long → disqualify" rule instead of truncating.

**P1-12 · The "60–80 concurrent arcs" band cannot be reached, and AC-NA-07 fails during warm-up.**
- **Where:** Rule 5; Formula D; AC-NA-07; ADR-0017 §5.3.
- **Problem:**
  - **The ceiling is 70.** `arc_slots_open = clamp(arc_target_max − active, 0, 6)` with `arc_target_max = 70` means 80 is never reached.
  - **Warm-up takes 10 seasons.** From an empty `w_npc_arcs` at Y1200, the system needs at least 10 seasons (60 ÷ 6) before it reaches 60, so "stays within 60–80" fails in Y1200–1202.
  - **No closing rate.** The arc resolution rate is unspecified, so the steady state is unproven.
  - **No timeout.** Arcs have no maximum duration, so stuck arcs hold slots forever.
- **Fix:**
  - Rename to `arc_target = 70` with a measured band.
  - Warm-start by seeding about 60 arcs at world generation, or measure the AC after `warmup_seasons`.
  - Add `stage_max_seasons` (timeout leads to `FALLBACK_RESOLVED`) and an expected arc lifetime formula.

**P1-13 · Many formulas the system depends on are missing.**
- **Where:** Rules 3–5; Formulas.
- **Missing:**
  - arc seeding eligibility and actor selection per family;
  - stage-advance conditions and cooldowns;
  - co-location encounter probability and how the encounter type is chosen;
  - the "upset duel" threshold (`duel_is_underdog`, e.g. `chance < 0.4`);
  - ambition completion, expiry and duration;
  - how migration targets are chosen;
  - success of sect admission and rank competition;
  - how NPC auction bids enter existing `MarketAuctions` clearing (economy coupling);
  - the source of "unclaimed lost named artifacts".
- **Consequence:** Without these, AC-NA-06 and AC-NA-07 cannot be tested.
- **Fix:** Add Formulas F–K, or move them to a data contract with defined variables.

**P1-14 · The claimed actor lock does not exist, and a same-season lock is not enough.**
- **Where:** #51 Dependencies (Event Engine row); ADR-0017 §5.1 (L152); plan R6 and Story 4.1.
- **Problem:**
  - **No lock in shipped code.** `CastLifeEngine.tick_season(...)` returns only event ids (`world_ticker.gd:1219`) **[V]**. No `acted_ids` / `player_courting` lock set exists.
  - **Multi-season conflicts.** CastLifeEngine courtships run 3 stages over several seasons, so an arc can bind the same NPC into `forbidden_bond` in another season. A per-season lock cannot prevent that.
- **Fix:** Add a persisted `actor_claims` map `{pid: {owner: "cast_life"|"arc:<id>", until_season}}`. Both engines check it, and it is released on resolve or death. Add an AC.

**P1-15 · No check that population, the realm pyramid, or scripted-event cast survive the new mortality.**
- **Where:** Rule 6; Formula D; AC list.
- **Problem:** The project's macro targets (≥5,000 cultivators, ~27 Nguyên Anh, ~3 Hóa Thần) and `ScriptedWorldEvents` (168 events, Y1204–1346, that reference featured cast; `living-world-tick.md:5`) could be broken by vendetta, ambush and war-front deaths at up to 65% lethality, plus 4 scenarios per season.
- **Fix:** Add AC-NA-17: a soak census over Y1200–1260 and Y1350–1400 stays within ±5% of the baseline population and realm-pyramid counts. Scripted events whose cast member has died take their existing fallback branch, with no ghost text. Report extra deaths per year attributable to S8.3.

**P1-16 · S8.3 runs in mortal play too, and its balance impact is unstated.**
- **Where:** Rule 1 ("every living cultivator"); Overview.
- **Problem:** NPC relocation, auction bidding, sect-admission travel and arc deaths will change ordinary mortal runs:
  - quest givers and mentors leave their places;
  - sect members leave their seat;
  - outliner pins point at moved NPCs;
  - market prices shift;
  - the memory-recorded difficulty targets (edge 0.70/0.70/0.30/0.20; NPCs 1 in 8/12/15/20) drift.
- **Fix:** State the mortal-play contract explicitly:
  - NPCs bound to an open quest, story or player tie are pinned or exempt from relocation ambitions;
  - add a mortal balance regression gate (existing balance KPIs before and after);
  - consider a `npc_agency.mortal_scale` knob.

**P1-17 · The S8.3 budget arithmetic is not credible, and the claimed headroom is wrong.**
- **Where:** AC-NA-15; ADR-0017 Performance (L393) and §5.4 (L165); ADR-0014 amendment §3 (L409).
- **Problem:**
  - **Per-evaluation cost.** 15 ms over ~1,287 evaluations is about **11.6 µs** per evaluation in GDScript. That evaluation has to score 9 ambitions with trait, tie and world-pull lookups over Dictionaries. A realistic GDScript cost is 30–60 µs *(reviewer estimate, not measured)*, which puts S8.3 at about **40–75 ms**.
  - **Headroom.** ADR-0017 claims more than 60 ms of headroom from the 87.55 ms native baseline with ratings on. But ADR-0014 L387–388 records **110.03 ms** (native, ratings off) and **149.84 ms** (forced GDScript oracle) as the mean tick **[V]**. Those figures are `editor_debug` measurements, while AC-NA-15 states its budget for a release build, so release headroom is somewhat larger but **unmeasured**. The GDScript oracle path that `WORLD_SIM_FORCE_GDSCRIPT=1` parity CI depends on is already at the 150 ms ceiling **before** S8.3 and the raised CastLifeEngine caps.
- **Fix:**
  - Budget against the worst required configuration.
  - Make native Tier 1/2 scoring the plan of record, with GDScript as the oracle only.
  - Or relax the oracle budget explicitly in ADR-0014.
  - Prototype a microbenchmark of 1,287 evaluations before Phase 3.

**P1-18 · Save-size growth is unquantified.**
- **Where:** Rule 7; AC-NA-12; ADR-0017 Performance (L395).
- **Problem:** Headroom is about 3.8 MiB (21.21 MiB baseline).
  - **Agent dicts.** About 2,000 Tier 0/1 agents almost always have an ambition or travel entry, at roughly 150 B each as JSON: about **0.3 MiB**.
  - **Travel events.** If travels are logged as biography events (the UX shows a Travel filter), about 300 departures per season at about 250 B is roughly **0.3 MiB per year**. Over 50 years before `news_keep_years` pruning that is about **15 MiB**.
  - **Ledgers.** Wars, ledgers and protected biographies add on top.
- **Fix:**
  - Log travel events only for Tier 0, watched or arc agents. Store everyone else's travel as transient agent state only.
  - Add a size model table to #51.
  - Assert 100-year and 200-year size in AC-NA-12.

**P1-19 · `has_ledger_or_biography_milestone` is undefined.**
- **Where:** Edge Cases (L211); ADR-0017 §6.3; plan L75 (stored as a bool).
- **Problem:** Nothing says whether it is a computed predicate or a stored flag, or what its exact members are.
- **Fix:** Define it as a stored bit set on write by the ledger and milestone hooks, which is cheap for S11. List its members.

**P1-39 · Formula D's lethality bounds are partly unreachable, so AC-NA-09 passes without testing them.**
- **Where:** #51 Formula D (L161–183); AC-NA-09; plan R5.
- **Problem:**
  - **`fatal_cap` can never bind.** `base_fatal` tops out at `0.50` (its stated range `0.05–0.50`; the authored maximum is `0.28`), and `escape_mitigation` is clamped at `0.0` or above. So `p_arc_fatal <= 0.50`, and the `fatal_cap = 0.65` clause is dead code.
  - **"Reckless" can be cancelled out.** At realm 0 with no talisman and after Y1230, `escape_mitigation = clamp(0.0 + 0 − 0.15 + 0, 0, 0.85) = 0`. The Reckless penalty is swallowed, so recklessness adds no risk for the weakest cultivators, the ones most likely to die.
  - **The AC proves nothing.** AC-NA-09's "every output lies in `[0.02, 0.65]`" passes trivially, and never checks that the cap actually binds.
- **Fix:**
  - Either let mitigation go negative (`escape_mitigation ∈ [−0.3, 0.85]`), so a reckless fighter's risk rises above `base_fatal`, and keep `fatal_cap` as a real bound; or drop `fatal_cap` and state the true maximum of `0.50`.
  - Add AC rows for the boundaries that actually bind: floor binding, cap binding (if kept), and Reckless vs Cautious at realm 0.

**P1-20 · Arc and agency state is missing fields.**
- **Where:** Rule 1 `agent` block; States tables.
- **Problem:**
  - The `agent` block has no lifecycle `state` field (`IDLE_CULTIVATING` and the rest).
  - Arcs have no `SEEDED → ABORTED` path for when actors cannot be bound.
  - Arc records have no schema (actors, roles, stage, `stage_entered_season`, family).
- **Fix:** Add a schema table, and align it with the ADR-0017 `w_npc_arcs` schema (see §D).

### C. UX Spec (`observer-and-chronicle.md`)

**P1-21 · The layout does not fit at 1280×720.**
- **Where:** Navigation diagram; §5 (drawer "never overlapping Z6"); §4.2 banner width.
- **Problem:** The Z6 panel at 62% is 794 px. Add the 300 px drawer, the Z2 column (~72 px, *reviewer estimate; hud.md gives no number*) and two 16 px margins and you reach about 1,198 px, which leaves a map corridor of about **82 px**.
  - The banner width `min(780, corridor − 32)` comes out at about **50 px**.
  - "Drawer never overlaps Z6" is geometrically impossible at that width.
  - The Z7 modals (540 px), which must sit "right of Z6", do not fit either.
  - `hud.md` sizes Z6 at about ⅓; 62% is the illustrated wide variant.
- **Fix:**
  - At `compact_below`, the God Drawer and Z6 are **mutually exclusive**: opening one docks the other as a tab or collapses it. Alternatively, Z6 falls back to the ⅓ width while the drawer is open.
  - When the corridor is under 480 px, the banner spans the full width under Z1.
  - Add the fit arithmetic for each state at 1280×720.

**P1-22 · The `POSSESSED_SANDBOX` top bar has no fit math.**
- **Where:** Zone table, Z1 column `POSSESSED_SANDBOX`.
- **Problem:** The mortal top bar already holds 6 resource boxes, the date, `W` and `≡`. This state adds Sandbox, `[Detach]`, `[Thiên Đạo]` and `Legends`, and nothing shows that they fit at 1280.
- **Fix:** Add a compact rule: Detach, Thiên Đạo and Legends fold into one `✦` menu button.

**P1-23 · `Space` and `Esc` collide with existing input rules.**
- **Where:** §2.2 OC1 and OC9; §2.3 L177; §4.2 footer; `hud.md:842-853`.
- **Problems:**
  - **`Space` triggers focused buttons.** In Godot, `Space` is `ui_accept`, which activates the focused `Button` **[NV — Godot default InputMap]**. Pressing `Space` while a cinnabar God-Mode commit has focus could commit it instead of pausing.
  - **`Esc` has no observer entries.** The Esc ranked list in `hud.md:842-853` has no observer steps. UX OC9 ("Esc opens GameMenu and pauses") contradicts §4.2 ("Esc dismisses the banner when focus is on the map").
  - **`Enter` is undefined.** In observer mode `Enter` (end turn in mortal play) is not defined.
  - **The hotkey setting is undefined.** Behaviour of the "single-letter hotkeys off" setting for `G`, `W` and `L` is not stated.
- **Fix:**
  - Handle `observer_pause_toggle` in `_input()` before GUI focus dispatch, or exclude `Space` from `ui_accept` while the observer clock is visible.
  - Add Esc steps "4a. pause a running observer clock" and "5a. dismiss the Season Pause Banner" to the ranked list.
  - Map `Enter` to Step.
  - `G`, `W` and `L` obey the single-letter setting; `Space`, `.` and `1/2/3` stay on.

**P1-24 · Reads are blocked for about 86% of wall time at 10×, so "inspect while running" fails.**
- **Where:** §2.3; ADR-0017 §3.2 (L126); #50 Game Feel.
- **Problem:** ADR-0006 D6 blocks every session read while a job runs (`TooltipLayer.busy`). At 10×, jobs of about 100–165 ms are separated by a 16 ms gap, so reads are blocked about 86–91% of the time. A biography or Legends read (up to 33 ms) cannot fit in a 16 ms gap. Tooltips, hovers and window opens will stutter or show "busy" constantly. The UX and Game Feel sections promise live inspection.
- **Fix:**
  - The worker returns an immutable **`ObserverFrameSnapshot`** in `result`: date, watchlist rows, traveler overlay and banner payload. The UI renders from it with no session reads.
  - Any pending `GameQuery` request defers the next dispatch until the read completes, extending the gap.
  - Opening a full window while at 10× drops the speed to 1× or Pause (choose one, and say so in the UX).

**P1-25 · The `save["frontend"]` keys drift, and the shipped coordinator has a fixed key count.**
- **Where:** UX §3.2 and the AC (L245, L512); ADR-0017 §6.2 (L180–184) vs ADR-0011 amendment §3 (L394–397) and `save-load.md:12, 228, 248, 402`.
- **Problem:**
  - **Different key names.** The UX and ADR-0017 use `observer_auto_pause`; ADR-0011 and save-load use `observer_autopause_prefs`.
  - **Different value sets.** ADR-0017 allows `observer_clock_speed ∈ {pause, 1x, 4x, 10x}` with default `pause`; ADR-0011 allows `{1x, 4x, 10x}`.
  - **Missing keys.** ADR-0017 and the UX add `observer_drawer_open` and `map_traveler_filter`, which ADR-0011 and save-load lack.
  - **The coordinator is hard-coded.** `map_save_coordinator.gd:187-189` "validates all 4 ADR-0007 frontend keys" **[V]** and must be extended.
  - **The speed key is pointless as specified.** UX 1G always loads paused, so persisting `observer_clock_speed` does nothing.
- **Fix:** Use these canonical keys:
  - `observer_last_run_speed ∈ {1x, 4x, 10x}`, used by Resume, while the speed on load is always pause;
  - `observer_auto_pause` (Dictionary keyed by the P1-1 enum);
  - `observer_drawer_open`;
  - `map_traveler_filter` with a per-mode default (stored per mode, or as `{mortal, observer}`).
  - Update ADR-0007, ADR-0011, save-load, ADR-0017 and the UX together.

**P1-26 · The UX presents an open question as decided.**
- **Where:** UX §6.3 vs #51 OQ1 and plan OQ3.
- **Problem:** The UX locks the mortal-play ambition reveal (`attitude >= 20`, pinned, or "recently used Ask Rumour") while #51 OQ1 is still open. "Recently" needs a stored knowledge flag and a duration that no system owns.
- **Fix:** Mark it as a proposal pending a user ruling, and specify the knowledge record (`knowledge.rumour_seen[pid] = abs_season`, `rumour_window_seasons`).

**P1-27 · Wireframe emoji may render as tofu (missing glyphs).**
- **Where:** All wireframes and §8.1 colourblind backups.
- **Problem:** The UI-label glyphs are 📜 ⛨ ⌖ 📄 ☠ ♥ ✦ ◈ ❖ ║ ▸|. Labels go through font subsets (`build_font_subsets.py`, `font_check.gd` `G_tofu == 0`), so emoji will render as missing-glyph boxes. The art bible uses painted icons and "dark disc with a glyph" grammar (`art-bible.md:113, 307`) **[V for those lines]**.
- **Fix:** State that the emoji are wireframe placeholders. List the painted or Literata-subset glyphs each one maps to, and add them to the font-subset manifest.

**P1-28 · Fallen memorial rows count against the watchlist cap.**
- **Where:** §3.2; #50 Edge Cases (L192).
- **Problem:** `[Fallen]` memorial rows persist "until manually unpinned" and count toward the 32-slot cap. Over centuries the watchlist fills with the dead.
- **Fix:** Either fallen rows do not count toward the cap (move them to a "Memorials" tab, capped at 32 with FIFO), or offer an "Archive fallen" bulk action.

### D. ADR-0017, ADR-0011/0014 amendments & Master Plan

**P1-29 · ADR signatures are inconsistent and missing.**
- **Where:** ADR-0017 L120, L134, L242; UX §2.2 OC2.
- **Problems:**
  - **`observer_step` has three arities.** It is `observer_step()` at L120, `observer_step(auto_pause_prefs)` at L134, and `observer_step(speed_id, prefs)` at L242. The UX calls `observer_step("1x", prefs)`.
  - **`enable_sandbox_mode()` is missing.** It is used in §1 and UX 1D but absent from Key Interfaces.
  - **The replay is mislabelled.** `replay_spectator_fight()` is labelled `## Read-only.` but runs a full `CombatService` fight. That breaks the "reads < 33 ms" rule and blocks the main thread.
- **Fix:** Use a single signature, add `enable_sandbox_mode()`, and make the replay a `## Job.` that runs via BackgroundCall.

**P1-30 · Most of the domain APIs `GodModeOps` would call do not exist yet.**
- **Where:** ADR-0017 §2.2 (L103–106); #50 Rule 7 and Interactions ("existing canonical APIs").
- **Problem:**
  - **SectPolitics.** Its only public mutators relevant here are `open_scripted_war` / `close_scripted_war` and `lever_vassal_decree` (L4815; whether it can set loyalty directly is **[NV]**). Relation, rebellion, succession and leader grant are private: `_set_relation` (L1712), `_maybe_rebel` (L3572), `_collapse_successor_for_place` (L3236), `_grant_leader` (L2640) **[V, full function list]**.
  - **EvergreenWorldCycles.** Its public functions are `state`, `get_active_cycles`, `beast_tide_modifiers_for_region`, `cycle_index_for_year`, `next_cycle_year`, `tick_season`, and the tournament helpers. There is **no** trigger API, because cycles are seed-scheduled **[V, full function list]**. "Trigger now" needs a new persisted override record, or the next-cycle computation will fight it.
  - **NPC tribulation.** An NPC path in `TribulationRunner` is **[NV]**.
- **Fix:** List the new public APIs in ADR-0017 Key Interfaces with owners, and add them as plan stories:
  - `SectPolitics.force_succession`, `.set_relation`, `.force_rebellion`, `.set_vassal_loyalty`;
  - `EvergreenWorldCycles.force_cycle(db, gd, cycle_id, region, abs_season)` with an override record;
  - `TribulationRunner.npc_run`.

**P1-31 · The in-flight mutation gate is assigned to the wrong layer.**
- **Where:** plan Story 2.1 (L151); ADR-0017 §3.2.
- **Problem:** Plan Story 2.1 says `GodModeOps` "auto-pauses & rejects mutations if an off-thread BackgroundCall tick is in flight". Gameplay code cannot see the UI's `BackgroundCall`, and ADR-0006 forbids it. The ADR's "queue 1 click" also needs **re-validation**: a queued lethal duel or possession may target someone who died in the tick that just finished.
- **Fix:**
  - The gate lives only in `TurnController`.
  - Queued ops carry `expected_state_revision`, and `GodModeOps` rejects with `stale_target` if the target's validity changed.
  - Recommend blocking over queueing for cinnabar (irreversible) ops.

**P1-32 · Rolling autosave at fast speed is unaddressed.**
- **Where:** ADR-0017; `save-load.md:73` (rolling autosave every N seasons); `map_save_coordinator.gd` (autosave ring) **[V for its existence]**.
- **Problem:** At 10× (about 6–8 seasons per second), a per-N-seasons autosave of a 21 MiB save (about 1.3 s or more off-thread, with the session blocked) would fire every few seconds and stall the clock.
- **Fix:** Use a wall-time observer autosave cadence (e.g. every 10 real minutes, or on pause) and specify it in ADR-0017 and save-load.

**P1-33 · The plan does not cover the riskiest work.**
- **Where:** `production/plans/living-world-observer-god-mode.md` §§4–7 and §9.
- **No stories for:**
  - the null-player audit (P0-3);
  - mode and `life_over` semantics (P0-4);
  - the hydration refactor (P0-5);
  - ledger windowing (P0-6);
  - replay reenactment (P0-1);
  - ratings determinism (P0-2);
  - the new SectPolitics, Evergreen and Tribulation APIs (P1-30);
  - input and Esc integration (P1-23);
  - the read snapshot (P1-24);
  - observer autosave (P1-32).
- **Fix:**
  - Add Stories 1.0, 1.1b, 2.0 and 3.0.
  - Add risks R9–R13.
  - Re-estimate Phase 1; its current scope understates the work by about 2×.

**P1-34 · The plan contradicts ADR-0017.**
- **Where:** see each item.
- **Contradictions:**
  - **Method names.** Plan Story 1.1 (L87) uses `detach_to_observer()` for mid-run detach and `enter_post_death_observer()`; ADR-0017 uses `enter_observer_mode(reason)`.
  - **Arc seeding method.** Plan L234 has `NpcArcEngine.seed_scripted_arc()`; ADR L268 has `NpcAgencyEngine.seed_arc_for()`.
  - **Arc record fields.** Plan L74 lists `{active_arcs[], resolved_summary[], next_arc_seq}`; ADR L174 lists `{next_arc_seq, active, recent_closed_ids}`.
  - **Phase order.** The plan puts replays and ledgers in Phase 1 (Stories 1.2 and 1.3); ADR Migration Plan L401–403 puts replays in Phase 2 and ledgers in Phase 3.
  - **Frontend persistence.** Plan Story 1.3 (L120) persists `save["frontend"]` in `session_persistence.gd`, which contradicts ADR-0007: the owner is the UI-side `map_save_coordinator.gd:187-189` **[V]**.
- **Fix:** Make the plan follow ADR-0017, or amend the ADR, for each item.

**P1-35 · ADR-0011 and ADR-0017 disagree on schemas.**
- **Where:** ADR-0011 L390, L405; ADR-0017 L176, L178; plan L75.
- **Disagreements:**
  - ADR-0011 nests `observer_watched` and `prior_observed_host` **inside** `agent`, while ADR-0017 and plan L75 make them **top-level** person fields.
  - ADR-0011 L405 introduces the alias `artifact_provenance_max_entries`.
  - ADR-0017 L178 lists `playthrough_status` values `"active"/"ended"` and omits `"succession"`.
- **Fix:** Make the fields top level, because S11 and the watchlist read them without an agent dict. Use a single name, `max_provenance_per_item`. List all four status values.

**P1-36 · Two sources disagree on how S8.3 resolves duels.**
- **Where:** #51 Interactions and Dependencies (L98, L226); plan Story 3.2 (L205); ADR-0014 amendment §2 (L406).
- **Problem:** #51 and the plan say duels resolve via `RatingService.world_fight() / CombatService`. ADR-0014 says "never calling full `CombatService.resolve()` inside the tick".
- **Fix:** In the tick, use `world_fight` only. `CombatService` runs only for replay reenactment (P0-1) and God-Mode forced duels, which happen outside the tick.

**P1-37 · Upstream amendments were transcribed without checking them.**
- **Where:** `regional-economy-trade.md:8, 565, 615`; `codex-karmic-carryover.md:69`; `living-world-tick.md:31`.
- **Problem:**
  - `regional-economy-trade.md` copies the invalid Formula B (P0-6).
  - `codex-karmic-carryover.md:69` promises reuse of the heir hydration path (P0-5).
  - `living-world-tick.md:31` cites `world_ticker.gd:64–86` for the `player_id` hoist, but the hoist is already at about L287 (`var player_id: String = _db.player_id()`) **[V]**.
- **Fix:** Re-amend these after the P0 decisions, through the normal re-review, which protects the `Reviewed-Content-Hash` receipts.

**P1-38 · Plan AC traceability errors and a wrong path.**
- **Where:** plan §8 (L273–317), L17, L48, L94.
- **Problems:**
  - **Test type and file disagree.** AC-OG-15 is Logic but lives in an integration file. AC-OG-17 is Integration but lives in a unit file. AC-NA-04 and AC-NA-08 have the same problem.
  - **Wrong registry path.** Plan L17 cites `design/entities.yaml`; the real file is `design/registry/entities.yaml` **[V]**.
  - **Wrong ADR file name.** Plan L48 names `adr-0017-observer-god-mode-and-npc-agency.md`; the real file is `adr-0017-observer-mode-and-sandbox-interventions.md`.
  - **Wrong condition.** Plan L94 checks `pending_event != null`, but `pending_event` is a Dictionary that is empty when nothing is pending (`session_persistence.gd:45`) **[V]**. Use `has_pending_event()`.
- **Fix:** Correct each item.

---

## P2 — High-ROI Design, Simulation & UX Improvements

Each item is scoped so that it can be added without breaking the existing contracts.

1. **"Run until…" clock targets.**
   - The Observer Clock gets a dropdown: *next watched event*, *next arc climax*, *year N*, *until [NPC] breaks through or dies*, *next era*.
   - It reuses the auto-pause coalescer with a single extra predicate.
   - This turns fast-forward from babysitting into intent. It is the most-requested control in strategy and simulation spectating.

2. **Fast-forward recap ("While you watched…").**
   - After any span of 4× or faster lasting at least one year, and on load, show a short parchment digest.
   - Content: the top 10 events of the span, ranked by watchlist relevance, P1-1 priority and arc climaxes, with jump links.
   - The coalesced banner shows only one season at a time; the recap is what makes centuries legible.

3. **Discovering who to watch ("Fate Threads" / *Ones to Watch*).**
   - Among 5,000 NPCs the hardest UX problem is *who to watch*.
   - An auto-curated list: recent tier promotions, new arc protagonists, upset winners, prodigies, relic claimants, and successors in waiting, each with a one-click ★ Watch.
   - Feed it from S8.3 promotion events, which are already being generated.

4. **The Arc Board, with arcs as watch targets.**
   - A Legends tab or popover listing the 60–80 live arcs: family, stage k/4, participants, place, and expected next beat.
   - **"Watch arc"** pins an arc rather than people, with auto-pause on stage changes and climax.
   - Arcs are the product's drama, so making them first-class watch targets is high payoff for little code.

5. **Follow-cam and watched-NPC cycling.**
   - Lock the camera on a watched NPC or arc lead; it glides along their travel route.
   - `Tab` or `]` cycles through watched NPCs; follow-cam snaps under reduced motion.
   - Very cheap, and it makes 1× watching feel alive.

6. **Divine Ripple tracking (consequence links).**
   - Each intervention gets an `intervention_id`. Events it causes downstream carry `cause_ref` in their event data: an arc it seeded, a death from a forced duel, a war it started, a vendetta that followed.
   - The Drawer gains an **Intervention Log** tab with "what happened since".
   - Biography and Legends rows show a small `✦ caused by your hand` link.
   - This makes God Mode *feel* consequential and serves *A World That Remembers*.

7. **Bounded odds preview before an irreversible commit.**
   - Before a forced duel or tribulation, show `world_fight` win chance and `p_arc_fatal`, or the tribulation success estimate.
   - Embodies *Every Number Is Bounded and Visible*, and makes forced duels a deliberate choice rather than a gamble.

8. **Automatic divine checkpoints (resolves #50 OQ2 without breaking append-only history).**
   - Before the first sandbox commit and before each cinnabar commit, write a rolling `divine_checkpoint_1..3` save slot, off-thread and wall-time throttled.
   - History stays append-only; "undo" is reloading a checkpoint.

9. **Auto-pause presets and per-NPC star levels.**
   - Presets *Quiet / Story / Everything* replace 13 checkboxes for most players.
   - Per watched NPC: ★ = notify only (toast), ★★ = pause.
   - Cuts popup fatigue far more than coalescing alone.

10. **Keeping and controlling replays.**
    - *Keep this fight* pins up to 8 descriptors outside the 32-entry ring buffer.
    - Spectator `FightScreen` gets a *skip to result* button and a "Reenactment" header (P0-1).
    - Pinned replays become collectible moments in a long run.

11. **Biography as chapters and a lineage tree.**
    - Group a biography into life chapters (Youth, Sect, Rise, Bonds, Fall), using realm and rank changes as chapter breaks.
    - Add a two-generation lineage or disciple tree view.
    - Turns a 300-event list into a story readers will actually open.

12. **Borders over the centuries (map time-lapse).**
    - A Legends scrubber replays territory flips from `w_world_ledgers.wars.transferred_places` on the map as a read-only overlay.
    - Signature "watch history unfold" moment; it needs no simulation, only ledger reads.

13. **Comparing bodies before Possession.**
    - Show "what you inherit" (realm, roots, items, ties, enemies, active arc) beside the current host.
    - Add a *Return to previous host* shortcut, provided that host is alive and unpossessed, and keep a possession history.
    - Makes hopping between bodies an explorable game loop.

14. **A sandbox-only journal of optional challenges, kept apart from Fated achievements.**
    - Optional *Thiên Đạo Journal* challenges, e.g. "Raise a Luyện Khí orphan to Hóa Thần", "End a 3-generation vendetta", "Make a minor sect a Great Sect".
    - Stored in a separate sandbox badge file so it never touches `AchievementStore`.
    - Gives God Mode direction and retention without polluting Fated play.

15. **Seeding the ledgers honestly from authored data.**
    - `world_history.json` sects hold only the current `leader`, there are just 31 `headship` events, and legendary items hold `made_by`, `made_year` and `holder` **[V]**.
    - Seed Dynasties as "Founder (if known) … current leader" with an explicit *"earlier lineage lost to history"* row.
    - Seed Provenance as forged → current holder, and author a small set of extra headship and provenance beats for the 50 sects and 34 relics.
    - This avoids an empty-looking Legends window at Y1200.

16. **Pre-computed travel cost matrix as the S8.3 foundation.**
    - A 254² place-pair cost per mode band (P1-11), built once at load as PackedFloat32 and kept transient.
    - It makes Formula C O(1), keeps travel consistent with Travel & Map, and is reused by the traveler overlay and the "Route" readout.

### Where each P2 lands

| P2 | Doc and section to amend |
|---|---|
| 1 Run until | `observer-god-mode.md` Rule 4 and UI Requirements; UX §2.2 (new OC10); ADR-0017 §3.1 (`observer_step` stop predicate) |
| 2 Recap digest | `observer-god-mode.md` Rule 5 and Game Feel; UX new §4.3; `GameQuery` (ADR-0017 Key Interfaces) |
| 3 Fate Threads | `npc-agency-and-arcs.md` Rule 2 (promotion events); UX §3 (new Watchlist tab) |
| 4 Arc Board | `npc-agency-and-arcs.md` Rule 5 and UI Requirements; `observer-god-mode.md` Rule 5 (arc as a watch kind); UX §7.1 |
| 5 Follow-cam | UX §3.2 and §7.2; `observer-god-mode.md` UI Requirements |
| 6 Divine Ripples | `observer-god-mode.md` Rule 7 (audit) and Formulas; ADR-0017 §2.4 (`cause_ref`); UX §5 and §6.2 |
| 7 Odds preview | `observer-god-mode.md` Rule 7b; UX §5.2 (Force Duel, Tribulation rows) |
| 8 Divine checkpoints | `observer-god-mode.md` Open Question 2; `save-load.md` Rule 2; ADR-0017 §6 |
| 9 Pause presets | `observer-god-mode.md` Rule 5; UX §3.1 Tab 3; `observer_mode.json` |
| 10 Replay pinning | `observer-god-mode.md` Rule 6; ADR-0017 §4; UX §4.2 |
| 11 Biography chapters | `npc-agency-and-arcs.md` Rule 7; UX §6.2 |
| 12 Borders time-lapse | `npc-agency-and-arcs.md` Rule 7 (Wars ledger); UX §7.1 (new tab or control) |
| 13 Possession compare | `observer-god-mode.md` Rule 8; UX §1.1 (1E) and §5.2 (Incarnate) |
| 14 Thiên Đạo Journal | `observer-god-mode.md` Rule 3; `achievements.md` (explicit non-overlap note) |
| 15 Honest ledger seeding | `npc-agency-and-arcs.md` Rule 7 and Dependencies (`#27` row); UX §7.1 empty states |
| 16 Travel cost matrix | `npc-agency-and-arcs.md` Formula C; ADR-0017 §5.3 |

---

## P3 — Minor Polish & Recommendations

1. **#51 Formula C, lower bound.** `clamp(..., 1, max)` contradicts the output range "same place returns 0". Copy the registry form `0 if route_dist_km <= 0 else clamp(...)` (`entities.yaml:4269`) into the GDD.
2. **#51 Formula B, redundancy and selection.** The outer `max(0.0, ...)` is redundant. The selection method is unstated: weighted roulette or argmax? State "weighted draw over `goal_score` with keyed stream".
3. **#51 Formula E, retention.** It computes only a count. Express the retention rule as `keep = [origin] + last(max−1)`.
4. **#51 Overview vs Summary.** The Overview says "Tier 1 `2–4`, Tier 2 `8–12`" while the Summary fixes 3 and 10. Say "default 3 (range 2–4)".
5. **#50 Rule 4 and ADR, frame rate.** "60 FPS (`<= 33 ms`)" is wrong: 60 FPS is 16.7 ms, and 33 ms is 30 FPS. Pick one target.
6. **Throughput claims.** ADR-0017 L308 says "~8–10 seasons/s at 10x", and UX OC3's tooltip says "~10 seasons/s". With 110–165 ms ticks plus a 16 ms gap, real throughput is about **6–8 seasons/s**, so a century takes about 50–65 s. Fix the text.
7. **AC-OG-13 and the Qi slider.** AC-OG-13 requests "`0.0×`", while UX §5.2 clamps the slider at 0.25. Rephrase the AC as testing the API clamp, not the UI.
8. **Wiki label vs watchlist hotkey.** The UX wireframe labels the Wiki button `[W]` (which is F1) while `W` opens the watchlist. Relabel it `[?]` or `[F1]`.
9. **Era Jump buckets.** "Y0–500 Ancient / Y501–1199 Pre-History" are invented. Use the authored era boundaries from `world_eras` / `world_history.json`.
10. **`living-world-tick.md` Rule 2 line references.** They are stale (`world_ticker.gd:64–86`, L67). Refresh them.
11. **AccessKit constant names.** `AccessibilityServer.LIVE_POLITE` / `LIVE_ASSERTIVE`: the engine reference confirms only the *enum* `AccessibilityServer.AccessibilityLiveMode` (`deprecated-apis.md:39`, `breaking-changes.md:21`). The constant names are **[NV]**; verify them with the 4.7.1 probe.
12. **`DisplayServer.accessibility_should_reduce_animation()`.** UX §8.1 relies on it, but it is not in `docs/engine-reference/godot/` **[NV]**. Add it to the Risk 5 probe.
13. **#50 Rule 7c, relation enum.** `peace | pact | feud` should be checked against the shipped `_set_relation` values (`sect_politics.gd:1712`) **[NV for the enum]**.
14. **Possessable record states.** #50 and the UX say "compacted stub" while ADR-0017 checks `compacted == true`. Confirm the S11 stub field name **[NV]**.
15. **UX §6.1 tab order.** It adds `Biography` to the mortal NPC sheet. Confirm `design/ux/character-sheet.md` is amended with it; that file was not touched in the 2026-12-14 backfill set.
16. **Art Bible palette.** All UX hex codes (`#2A1A12`, `#C9A25A`, `#E3D4AE`, `#2B2118`, `#84191B`, `#E8D9B5`, `#5E4316`, `#E88A78`, `#1E2227`) appear in `art-bible.md` **[V]**. The contrast ratios cited were not recomputed **[NV]**. Recommend recording them in the art bible §4 table rather than restating them in the UX.
17. **Counts check out, but the source is missing.** #51's count claims match the data: `featured_cast = 246` (`cast_life_events.json`) **[V]**; 1,011 events, 50 + 11 sects, 34 legendary items and 2,014 people in `world_history.json` **[V]** (the GDD says "1,993+"). Add the source paths so these stay checkable.

---

## §D — Consistency Drift Table (key and constant level)

| # | Item | Doc A | Doc B | Recommended canonical |
|---|---|---|---|---|
| 1 | Auto-pause frontend key | `observer_auto_pause` (ADR-0017 L182, UX L214/245/512) | `observer_autopause_prefs` (ADR-0011 L397, save-load L12/228/248/402) | `observer_auto_pause` |
| 2 | Clock speed key and domain | `{pause,1x,4x,10x}`, default `pause` (ADR-0017 L181) | `{1x,4x,10x}` (ADR-0011 L396) | `observer_last_run_speed ∈ {1x,4x,10x}` (P1-25) |
| 3 | Frontend key set | 4 keys (ADR-0017, UX) | 2 keys (ADR-0011, save-load); shipped parser validates 4 *mortal* keys (`map_save_coordinator.gd:187`) | 4 observer keys plus the 4 existing ones |
| 4 | `map_traveler_filter` default | `"watched"` (ADR-0017 L184) | `"watched"` in observer / `"off"` in mortal (UX §7.2) | Per-mode default |
| 5 | `observer_watched`, `prior_observed_host` location | Top-level person fields (ADR-0017 L176, plan L75) | Inside `agent` (ADR-0011 L390) | Top-level, aliased to the shipped `prior_player` (P0-5) |
| 6 | Prior-host list | `w_observer_state.prior_hosts` (all docs) | Shipped `w_meta.prior_player_ids` and `ticker.protected_person_ids` | Reuse the shipped fields |
| 7 | `w_npc_arcs` schema | `{next_arc_seq, active, recent_closed_ids}` (ADR-0017 L174) | `{active_arcs[], resolved_summary[], next_arc_seq}` (plan L74) | Pick one; add `actor_claims` (P1-14) |
| 8 | `playthrough_status` values | `active/ended/observer` (ADR-0017 L178) | `active/succession/ended/observer` (ADR-0011 L392, save-load L224, `karmic_rules.gd:8-10`) | All four, with a per-state mapping (P0-4) |
| 9 | Provenance cap name | `max_provenance_per_item` (#51, ADR-0017, plan, registry) | `artifact_provenance_max_entries` (ADR-0011 L405) | `max_provenance_per_item` |
| 10 | `observer_step` signature | `()` (ADR-0017 L120); `(prefs)` (L134) | `(speed_id, prefs)` (L242); `("1x", prefs)` (UX OC2) | `(speed_id: String, auto_pause: Dictionary)` |
| 11 | Detach and post-death APIs | `enter_observer_mode(reason)` (ADR-0017, UX) | `detach_to_observer()` for mid-run, `enter_post_death_observer()` (plan L87) | ADR form |
| 12 | Arc seeding API | `NpcAgencyEngine.seed_arc_for()` (ADR-0017 L268) | `NpcArcEngine.seed_scripted_arc()` (plan L234) | One engine, one name |
| 13 | S8.3 duel resolver | `world_fight` only (ADR-0014 L406) | `world_fight() / CombatService` (#51 L98/L226, plan L205) | `world_fight` in the tick |
| 14 | Divine money buckets | `divine_faucet/divine_sink` float fields (#50, ADR-0017, ADR-0014, RET, registry) | Shipped cause-keyed `minted{}`/`burned{}` + `player_net` | `minted["divine"]`, `burned["divine"]` (P0-6) |
| 15 | `MoneyLedger` API | `divine_grant(target_kind, target_id, amount)` (ADR-0017 L273) | Shipped `mint(holder, amount, cause)` / `burn(holder, amount, cause)` | Shipped API |
| 16 | Hydration API | `Character.from_world_record` (ADR-0017 L92) | Does not exist; `Character.from_dict` (`character.gd:1411`) | New `SessionSuccession.hydrate_player_from_record` |
| 17 | NPC travel speed | `350…5000 km/season` (#51 Formula C, plan, registry) | Travel & Map `v_mode` 450–10,000 km/season by mode (`travel-map.md:737`) | Travel & Map Formula D cost |
| 18 | Arc concurrency | "60–80 band" (#51, ADR-0017, ADR-0014, ADR-0011, plan) | Formula D ceiling is 70 | `arc_target = 70` plus a measured band |
| 19 | ADR-0017 filename | `adr-0017-observer-god-mode-and-npc-agency.md` (plan L48) | `adr-0017-observer-mode-and-sandbox-interventions.md` (actual) | Actual |
| 20 | Registry path | `design/entities.yaml` (plan L17) | `design/registry/entities.yaml` (actual) | Actual |
| 21 | Delivery phase of replays and ledgers | Phase 1 (plan Stories 1.2, 1.3) | Phase 2 and Phase 3 (ADR-0017 Migration Plan) | Plan form (ledgers early), with the ADR amended |
| 22 | Dependency statuses in #50 | "Undesigned", "owed", "planned" (#50 L203–255) | Docs exist | Refresh |

---

## Recommended Exit Sequence for Phase 0

1. Resolve P0-1…P0-6 in ADR-0017 first. Each is an architecture decision, not GDD wording:
   - replay reenactment;
   - rating determinism;
   - the world-only season path and mode enum;
   - the hydration extraction;
   - ledger windowing.
2. Revise #50 and #51 against those decisions, together with P1-1…P1-20, and re-run `/design-review` per GDD. Per project practice, run the full review for rounds 1–4.
3. Revise the UX spec for P1-21…P1-28, then run `/ux-review`.
4. Re-issue the upstream amendments (P1-37) through re-review so the `Reviewed-Content-Hash` receipts stay valid. Then run `/consistency-check` against the §D table until no drifts remain.
5. Update the plan (P1-33, P1-34, P1-38) and re-estimate Phase 1 before `/architecture-decision accept ADR-0017`.
