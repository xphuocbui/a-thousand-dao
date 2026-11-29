# Achievements (Thành Tựu)

> **Reverse-documented & Targeted Redesign** — reverse-documented from `src/gameplay/meta/achievements.gd`, `src/gameplay/meta/achievement_store.gd`, `assets/data/meta_achievements.json`, `src/gameplay/meta/codex_store.gd`, `src/gameplay/session/game_session.gd`, `src/gameplay/session/game_query.gd`, `src/gameplay/character/character.gd`, `src/ui/greybox/map_screen.gd`, `src/ui/windows/codex_window.gd`, `src/debug_terminal/terminal_main.gd`, `src/debug_terminal/terminal_app.gd`, and `src/debug_terminal/terminal_views.gd` on `2026-11-29` at baseline commit `e05ec249`, **fully superseding the remaining Achievements section of `design/quick-specs/phu-luc-linh-thu-thanh-tuu.md`** (retiring that quick-spec completely after `#6`, `#18`, and `#19` superseded its earlier sections), and extended with user-ratified redesign rulings (**Q1–Q2**) and **5 bundled Part B hardening & bug-fix packages** resolving **`9` surfaced baseline defects (`AC-B01..AC-B09`)**.
> **Status**: Designed (Hybrid Reverse-Doc + Targeted Redesign — fully supersedes `design/quick-specs/phu-luc-linh-thu-thanh-tuu.md`; ready for `/design-review`)
> **Creative Director Review (CD-GDD-ALIGN)**: APPROVED (Self-Check) 2026-11-29 — verified on disk across all 8 sections against `game-concept.md` Pillars 1–5 & Anti-Pillars: every Player Fantasy moment is backed by concrete rules (strictly badge-only zero-stat / zero-Karma reward model explicitly rejecting `missing-pieces.md:151` Legacy meta-power protects Pillar 3 and `#12` Rule 11; 40-badge 6-category roster celebrates diverse roots, crafts, Đạo Đồ, combat, world politics, and 5-tier Deity Transformation mastery without class locks; Continue-heir baseline gates, OS-entropy `playthrough_id`, Tribulation OFF gating, and CLI `--set` cheat flagging keep every badge genuinely earned under visible deterministic rules; 11th *Thiên Thư* scroll, HUD toasts, and atomic `<dst>.swap` / `.corrupt.<ts>.bak` persistence honor Pillar 2 and Pillar 5)
> **Author**: user + agents (game-designer, systems-designer, lead-programmer, qa-lead, creative-director)
> **Last Updated**: 2026-11-29
> **Last Verified**: 2026-11-29
> **Implements Pillar**: Pillar 1 (Your Dao, Your Name), Pillar 2 (Every Number Is Bounded and Visible), Pillar 3 (Power Is Built, Not Given), Pillar 4 (Every Season Counts), Pillar 5 (A World That Remembers)

## Summary

Achievements (*Thành Tựu*, `#32`) is the profile-wide milestone ledger that commemorates a player's cultivation feats across every life and playthrough without ever granting mechanical power. Stored outside individual save slots in `user://achievements.json` (never rolled back on save reload), every achievement is **strictly badge-only** — awarding **zero** combat stats, **zero** cultivation bonuses, **zero** starting items, and **zero** Karma (*nghiệp duyên*), explicitly rejecting the `design/builds/by-root/missing-pieces.md:151` Legacy (*Di Sản*) meta-power proposal to protect Pillar 3 (*Power Is Built, Not Given*) and Codex & Karmic Carryover (`#12`) Rule 11. This Hybrid GDD pairs the **Part A Live Baseline (`e05ec249`)** — cataloging **`9` surfaced defects (`AC-B01..AC-B09`)**, led by the CRITICAL omission of `AchievementStore` from `GameSession` and Game UI (`MapScreen`) — with a **Part B Targeted Redesign (Phases B1–B3)** incorporating all user-ratified rulings (**Q1–Q2**) and **5 bundled hardening packages**: **(Q1)** expanding the live `18`-badge stub into a curated **`40`-badge roster across `6` clean categories** (preserving all `18` existing IDs verbatim for 100% backward compatibility with existing `user://achievements.json` files, adding the missing normal `hoa_than` badge, adding `song_di_can` while keeping `di_linh_can` as a rare chase badge, covering `#10` Đạo Đồ, `#12` Continue generations, `#13` Item Sets, `#16` Artifact Refining, `#17` Formations, `#18` Talismans, `#19` Spirit Beasts & Spirit Insects, `#20` Market Auctions, `#21` Cross-Realm Combat, `#22` Heavenly Tribulation, `#26` Sects, `#31` Legendary Quests, `#44` Power Rankings, `#46` Ties, `#47` Grade-5 Cave Abode, and `game-concept.md`'s 5-root-tier Deity Transformation mastery), strictly badge-only, surfaced in Game UI as the **11th book/tab inside `CodexWindow` (*Thiên Thư*, hotkey `X`)** plus bottom-centre HUD unlock toasts (`design/ux/hud.md:263, 731`, echoed in Season Summary) driven by `newly_earned_achievements` in `ADR-0006` return payloads and a non-auto-dismissing startup quarantine banner (`save-load.md` `AC-SL-25b`); **(Q2)** tightening integrity gates so Heavenly Tribulation OFF (`tribulation_enabled == false`) blocks `one_life_hoa_than` and all Tribulation-specific achievements while allowing other normal and lower One Life badges, Continue-mode heir inheritance requires **player-earned progression** (mirroring `#12` Formula A `start_realm_this_life` plus `heir_baselines` and durable `player_milestones` so inheriting an already-accomplished NPC never pops badges on Turn 0), CLI `--set` runtime data overrides set `session.cheated = true`, and condition semantics are clarified for `tan_tu_ket_dan` (sectless all life via `ever_joined_sect`), `tran_dao` (any combat formation diagram in `known_diagrams` OR standing home array in `c.formations` at level `>= 5`), and `thieu_nien_truc_co` (`breakthrough_ages[1] <= 45.0` exact inclusive boundary); and **(Bundled Hardening `1–5`)** wiring `AchievementStore` + `Achievements` into `GameSession` & `MapScreen` (`--achievements-file`, `--windowed-run` isolation, `GameQuery.achievements_view()`, post-action/post-turn/post-lifecycle evaluation), minting OS-entropy `playthrough_id` and denying One Life prestige on `playthrough_id == ""`, persisting exact float `breakthrough_ages[realm]` + durable player milestone flags on `Character` immune to S11 pruning and Capability `#23` age burn, upgrading `AchievementStore` to `save-load.md` Rule 3 `<dst>.swap` atomic writes + `<dst>.corrupt.<ts>.bak` quarantine + `is Dictionary` validation + `take_notice()`, guarding unknown `realm_index == -1 -> false`, validating `debug`/`buildgen` before setting `cheated` (`AC-DBG-T06`), fixing `meta_achievements.json` `_doc`, and upgrading the Debug Terminal `achievements` command (start-menu access + full status warnings).

> **Quick reference** — Layer: `Polish (Meta)` · Priority: `Vertical Slice` · Key deps: `Data-Driven Config (#1), Deterministic Simulation Core (#2), World Database (#3), Time & Turn Structure (#4), Save/Load (#5), Spiritual Roots (#6), Character Stats (#7), Realms & Bottlenecks (#8), Đạo Đồ (#10), Codex & Karmic Carryover (#12), Item Database (#13), Artifact Refining (#16), Formations (#17), Talismans (#18), Spirit Beasts & Spirit Insects (#19), Market & Spirit Stone Economy (#20), Combat (#21), Heavenly Tribulation (#22), Sects & Missions (#26), Living World Tick (#28), Quests (#31), Guidance Layer (#35), Debug Terminal (#36), Game UI (#37), Power Rankings (#44), NPC Relationships (#46), Cave Abode (#47)`

## Overview

In *Ten Thousand Daos*, every cultivator's life is finite and shaped by the hand heaven deals them: a single-element speedster racing to Foundation Establishment (*Trúc Cơ*) before forty-five, a five-element craftsman surviving the lean decades to forge a Tier-4 Divine Treasure (*Thần Bảo*), a sectless loose cultivator (*tán tu*) forming a Golden Core (*Kết Đan*) alone, or an unbroken One Life (*Nhất Sinh*) sage standing through three waves of Heavenly Tribulation (*Thiên Kiếp*) to ascend to Deity Transformation (*Hóa Thần*). **Achievements (*Thành Tựu*, `#32`)** records these cross-life milestones permanently on the player's profile (`user://achievements.json`), serving the Achiever and Explorer motivations (`game-concept.md:267–268`) without ever bending the rules of cultivation.

Achievements sits strictly in the **Polish / Meta** layer beside Codex & Karmic Carryover (`#12`):
- **Strictly Badge-Only (Zero Mechanical Power):** Earning an achievement records `{life, year, age}` in `AchievementStore` and renders a commemorative badge, HUD toast, and *Thiên Thư* entry. It grants **zero** stats, **zero** starting items, **zero** Đạo Đồ points, and **zero** Karma (*nghiệp duyên*). The `design/builds/by-root/missing-pieces.md:151` Legacy (*Di Sản*) proposal — carrying a Đạo glimpse across lives via Meta Achievements — is **explicitly rejected** because it violates Pillar 3 (*Power Is Built, Not Given*) and `#12` Rule 11.
- **Shared Integrity Gate with Codex (`#12` Rule 9 & Rule 11):** Only uncheated Fated-birth (*Thiên Định*) lives earn achievements. Self-made (*Tự Định*) lives, lives touched by validated `debug` / `buildgen` commands, and runs launched with CLI `--set` runtime data overrides earn **none**. Both One Life (*Nhất Sinh*) and Continue (*Luân Hồi Kế Thừa*) modes earn normal achievements; One Life prestige achievements (`one_life: true`) additionally require `playthrough_mode == "one_life"`, `death_reloaded == false`, and a non-empty OS-entropy `playthrough_id`; Tribulation-gated achievements (`requires_tribulation: true`) additionally require `tribulation_enabled == true`.
- **Profile Persistence Outside Save Slots (`save-load.md` Rule 3 & Rule 10):** Once earned, an achievement is written atomically via `<dst>.swap` to `user://achievements.json` and is **never** rolled back by loading an older save. Automated/test runs (`--commands`, `--demo`, `--shot-and-quit`, `--windowed-run`) isolate strictly to in-memory `""` unless overridden by `--achievements-file <path>`.

This GDD uses a **Hybrid Reverse-Document + Targeted Redesign** structure:
- **Part A — Live Baseline (`e05ec249`):** Documents exact shipped behavior across `Achievements` (`achievements.gd`), `AchievementStore` (`achievement_store.gd`), `assets/data/meta_achievements.json`, `GameSession` (`game_session.gd`), `MapScreen` (`map_screen.gd`), `TerminalMain` (`terminal_main.gd`), `TerminalApp` (`terminal_app.gd`), and `TerminalViews` (`terminal_views.gd`), cataloging **`9` surfaced baseline defects (`AC-B01..AC-B09`)**.
- **Part B — Targeted Redesign (Phases B1–B3):** Delivers all user-ratified rulings (**Q1–Q2**) and **5 bundled hardening packages**:
  - **Phase B1 (Session/GUI Wiring, Crash-Safe Store, OS-Entropy `playthrough_id`, & Integrity Fixes):** Wire `AchievementStore` + `Achievements` into `GameSession` and `MapScreen` (`--achievements-file`, `--windowed-run` isolation, `newly_earned_achievements` in `run()` & lifecycle payloads, `GameQuery.achievements_view()`), upgrade `AchievementStore` to `<dst>.swap` atomic writes + `<dst>.corrupt.<ts>.bak` quarantine + `is Dictionary` validation + `take_notice()`, mint OS-entropy `playthrough_id` and deny One Life prestige when `playthrough_id == ""`, add `breakthrough_ages` / `ever_joined_sect` / `player_milestones` / `heir_baselines` persistence on `Character` / `GameSession`, guard unknown `realm_index == -1 -> false`, enforce `tribulation_enabled` gate, set `cheated = true` on CLI `--set`, fix `debug`/`buildgen` pre-validation cheat tainting (`AC-DBG-T06`), and upgrade Debug Terminal `achievements` command.
  - **Phase B2 (Curated 40-Badge Roster, Continue-Heir Anti-Exploit, & Cross-System Milestone Hooks):** Expand `assets/data/meta_achievements.json` to the full **`40`-badge, `6`-category roster** (preserving all `18` existing IDs verbatim and fixing `_doc`), implement all condition evaluators and Continue-heir baseline gates (`F2`–`F3`), add cross-life `hoa_than_root_tiers` profile tracking in `AchievementStore.meta`, and wire milestone recording hooks at breakthrough, sect join/promotion/founding, root change, refining/natal, *Phù Bảo* sealing, beast/colony/Blood-Soul bonding, Auction win, cross-realm duel win, Tribulation survival, Legendary Quest completion, Power Rankings refresh, Đạo Đồ keystone/Chaos allocation, Cave Abode Grade 5, and Continue succession.
  - **Phase B3 (Game UI 11th *Thiên Thư* Book, HUD Unlock Toasts, & Startup Quarantine Banner):** Add the 11th *Achievements (Thành Tựu)* tab inside `CodexWindow` (hotkey `X`, `counts_for_karma: false`), wire bottom-centre HUD unlock toasts (`hud.md:263, 731`) and Season Summary echoes from `newly_earned_achievements`, drain `_codex_store.take_notice()` and `_achievement_store.take_notice()` into a non-auto-dismissing startup banner (`save-load.md` `AC-SL-25b`), and hand off dedicated UX spec **`design/ux/codex-achievements-book.md`**.

## Player Fantasy

You sit at the end of a tense, ninety-year life — a sectless loose cultivator (*tán tu*) who started with a sluggish five-element Spiritual Root (*linh căn*), patiently aged forty-year spirit herbs (*linh thảo*) in a wilderness Cave Abode (*động phủ*), sealed a Treasure Talisman (*Phù Bảo*), and finally broke through to Core Formation (*Kết Đan*) without ever kneeling to a sect. A quiet ink-and-gold toast unfurls above the map bar — *★ Unbound Golden Core (Tán Tu Thành Đan)* and *★ Five-Element Core (Ngũ Hành Viên Mãn)* — and when you press `X` to open *Thiên Thư* (the Codex) and turn to its eleventh scroll, **Achievements (*Thành Tựu*)**, both seals are inked beside your cultivator's name, the calendar year, and the exact age you stood when heaven yielded (Pillar 1, Pillar 5). Nothing in that scroll hands your next life a free stat point or a shortcut; the prestige of *One Life Deity Transformation (Nhất Sinh Hóa Thần)* or *Five-Tier Sovereign (Ngũ Phẩm Hóa Thần)* gleams precisely because every rule was harsh, visible, uncheated, and earned season by season (Pillar 2, Pillar 3, Pillar 4).

## Detailed Design

### Core Rules

1. **Scope, Layer Boundary, & Strictly Badge-Only Reward Model (Q1b).**
   - This GDD owns: the profile-wide achievement catalogue schema (`assets/data/meta_achievements.json`), the eligibility & integrity gate evaluator (`Achievements.enabled_for`, `one_life_eligible`, `should_mark_death_reloaded`, `tribulation_eligible`, `check`, `met`), Continue-heir anti-exploit baseline gating (`heir_baselines`, `player_milestones`), durable character milestone tracking (`breakthrough_ages`, `ever_joined_sect`, `player_milestones`), the crash-safe profile store (`AchievementStore` at `user://achievements.json`, `<dst>.swap` writes, `<dst>.corrupt.<ts>.bak` quarantine, `meta.hoa_than_root_tiers`, `take_notice()`), `GameSession` post-action/post-lifecycle evaluation and `newly_earned_achievements` `ADR-0006` event payload emission, `GameQuery.achievements_view()`, Debug Terminal `achievements`/`thanhtuu` view rules, and the functional requirements for the 11th *Thiên Thư* tab and HUD unlock toasts.
   - This GDD does **not** own: Codex knowledge books, Karma (*nghiệp duyên*) earning/spending, or succession heir/rebirth rules (`codex-karmic-carryover.md` `#12`); general save-slot format, `SaveStore`, or `w_meta` refusal gates (`save-load.md` `#5`); base cultivation/breakthrough/lifespan math (`canh-gioi.md` `#8`); Heavenly Tribulation combat wave execution (`thien-kiep.md` `#22`); visual layout pixel specs of `CodexWindow` or HUD toasts (`design/ux/hud.md`, queued `design/ux/codex-achievements-book.md`); or any gameplay stat/modifier/effect (`modifiers.md` `#40`, `effects.md` `#41`).
   - **Strictly Badge-Only Contract (Q1b):** Earning an achievement **NEVER** grants gameplay stats, cultivation speed, breakthrough odds, Karma (`#12` `counts_for_karma: false`), starting items, Đạo Đồ points, or unlocked mechanical perks. The Legacy (*Di Sản*) proposal in `design/builds/by-root/missing-pieces.md:151` ("next life starts with one Đạo glimpse already open via Meta Achievements") is **formally rejected** under Pillar 3 (*Power Is Built, Not Given*) and `#12` Rule 11.

2. **Base Eligibility Gate & Cheat Disqualification (Q2c, Bundled `#5`, `#12` Rule 9 & Rule 11).**
   - An active session may earn achievements **if and only if**:
     1. `session != null` and `session.player != null`;
     2. `session.player.birth_mode == "thien_dinh"` (Fated birth, rolled); Self-made (`"tu_dinh"`) lives earn **zero** achievements;
     3. `session.cheated == false`.
   - **What Sets `session.cheated = true`:**
     - Any validated mutating `debug` subcommand (`event`, `tuvi`, `lt`, `herb`, `material`, `tp`, `heal`, `item`) in Debug Terminal (`#36`). Bare `debug`, read-only `debug templates`, unknown `debug` subcommands, or failed `debug item named <bad>` validation **MUST NOT** set `cheated = true` (fixing `AC-B08`, aligned with `debug-terminal.md` `AC-DBG-T06`).
     - Any validated `buildgen <archetype> [realm]` invocation whose archetype exists in `world_generation.json`. Invalid/unknown `buildgen` archetypes print usage and **MUST NOT** set `cheated = true` (`AC-DBG-T06`).
     - **CLI `--set` Runtime Data Overrides (Q2c, fixing `AC-B06`):** Launching `terminal_main.gd` with one or more `--set file.key.path=value` arguments records `app.data_overridden = true` on `TerminalApp` (and propagates `cheated = true` onto every `GameSession` created or loaded in that process, including `new`, `new quick`, and `load`), closing the `terminal_main.gd:27–32` loophole where runtime rule edits could farm legitimate or One Life badges. *(In-memory test harnesses that call `apply_override()` directly without launching `TerminalApp` stay unaffected unless they pass the flag.)*
   - **Continue-Mode Persistence of `cheated` (`#12` Rule 5 & Rule 11):** `session.cheated` is a playthrough-level flag persisted in `GameSession.to_dict()`. Once `true`, it remains `true` across Continue-mode heir and rebirth successions for the rest of that playthrough (`succeed_heir()` and `succeed_rebirth()` NEVER reset `cheated = false`), matching `codex-karmic-carryover.md:82`. Starting a brand-new playthrough (`new_game`) resets `cheated = false` unless the process was launched with `--set`.
   - **Retroactive Non-Revocation:** Setting `cheated = true` blocks all *future* achievement checks for that playthrough; badges already earned before cheating stay in `user://achievements.json`.

3. **One Life Prestige Gate, OS-Entropy `playthrough_id`, & `death_reloaded` Latch (Bundled `#2`, `save-load.md` Rule 10, `#12` Rule 11).**
   - Achievements tagged `"one_life": true` (`one_life_truc_co`, `one_life_ket_dan`, `one_life_nguyen_anh`, `one_life_hoa_than`) require the base gate (Rule 2) **AND** `Achievements.one_life_eligible(session) == true`:
     - `session.playthrough_mode == "one_life"`;
     - `session.death_reloaded == false`;
     - **`session.playthrough_id != ""`** (closing the `AC-B02` empty-ID bypass: a legacy or hand-edited One Life save with an empty `playthrough_id` is denied `one_life` prestige eligibility rather than bypassing reload detection, while still able to earn normal non-`one_life` badges).
   - **OS-Entropy `playthrough_id` Generation (Bundled `#2`, fixing `AC-B02`):** In `GameSession.new_game()`, when `spec.get("playthrough_id", "")` is not explicitly supplied (tests may still inject an explicit `spec.playthrough_id` for deterministic assertions), mint `playthrough_id` strictly from **wall-clock + OS cryptographic entropy** (e.g., `"pt_%d_%s" % [Time.get_unix_time_from_system(), Crypto.new().generate_random_bytes(8).hex_encode()]`), consuming **`0` draws from `session.rng`** (`ADR-0002` invariance). Two separate One Life playthroughs started with identical `(seed, name, origin)` therefore receive distinct `playthrough_id` values and never falsely trigger `death_reloaded = true` on each other.
   - **`death_reloaded` Latch on Load (`#12` Rule 11, `AC-CK-21`):** When `GameSession.load_dict()` loads an active (`not life_over`) One Life save, it checks `Achievements.should_mark_death_reloaded(playthrough_mode, playthrough_id, codex_store)`. If `codex_store.has_life_for_playthrough(playthrough_id)` is `true`, `death_reloaded` latches permanently to `true` and is saved on all subsequent saves of that playthrough, blocking all `one_life` prestige badges while allowing normal badges.

4. **Heavenly Tribulation Eligibility Gate (`requires_tribulation`, Q2a).**
   - Every playthrough fixes `session.tribulation_enabled: bool` at `new_game()` (default `true` from `tribulation_rules.json`, persisted in `to_dict()` / `load_dict()`, immutable mid-playthrough per `thien-kiep.md` and `save-load.md`).
   - Achievements tagged **`"requires_tribulation": true`** in `meta_achievements.json` — specifically **`one_life_hoa_than`** and all Tribulation-specific achievements (**`do_kiep_thanh_cong`**) — are **blocked** whenever `session.tribulation_enabled == false`.
   - When `session.tribulation_enabled == false`, all **other** normal achievements (including normal `hoa_than` and `ngu_can_hoa_than`) and all lower-realm One Life prestige badges (`one_life_truc_co`, `one_life_ket_dan`, `one_life_nguyen_anh`) remain fully earnable.

5. **Continue-Mode Heir Inheritance Anti-Exploit Gate (Q2b).**
   - When a Continue-mode playthrough continues via **Rebirth** (`succeed_rebirth()`), the successor is a brand-new age-16 Qi Refining cultivator (`is_heir_life = false`, `start_realm_this_life = 0`), so all conditions evaluate cleanly as a fresh life (while incrementing `session.continue_generation += 1`).
   - When a Continue-mode playthrough continues via **Heir Succession** (`succeed_heir()`), the player takes over an existing living NPC who may already hold high realm, NPC-trained craft skills, formations, beasts, variant roots, an abode, or a top ranking. Mirroring `codex-karmic-carryover.md` Formula A (`start_realm_this_life`), **inheriting an already-accomplished NPC MUST NEVER trigger Turn-0 achievement pops**:
     1. **Snapshot at Succession (`session.heir_baselines`, persisted in `to_dict()`):** At the moment `succeed_heir()` transfers control to the heir (strictly *before* post-succession `achievements.check()`), `GameSession` captures an immutable baseline dictionary `heir_baselines` for that heir life:
        - `start_realm_this_life = player.realm_index` (already tracked by `#12`);
        - `skills`: `{skill_id: int(level)}` for all `6` craft skills;
        - `max_formation_level`: `int` max across `player.formations` and `player.known_diagrams`;
        - `beasts`: `player.beasts.size()`;
        - `insect_colonies`: count of owned Spirit Insect Colonies;
        - `variants`: `player.linh_can.variants.size()`;
        - `age`: `float(player.age)`;
        - `dao_do_nodes`: `player.tree_nodes.size()`;
        - `dao_do_keystones`: count of opened Keystone nodes;
        - `abode_grade`: current owned Cave Abode grade (`0` if none);
        - `van_dinh_rank`: current rated *Vấn Đỉnh Bảng* rank (`0` if unranked/provisional);
        - `equipped_full_set`: `bool` whether a full artifact set is already worn;
        - `sect_joined`: `bool(player.sect_id != "")` (initializing `player.ever_joined_sect = (player.sect_id != "")`).
     2. **Player-Earned Progression Requirement (`F2`):** While `session.is_heir_life == true`:
        - *Realm badges* (`truc_co`, `ket_dan`, `nguyen_anh`, `hoa_than`, `ngu_hanh_ket_dan`, `tan_tu_ket_dan`, `thieu_nien_truc_co`, `ngu_can_hoa_than`): target realm `r` qualifies **only if** `r > start_realm_this_life` OR `player.breakthrough_ages.has(r)` (recorded while player-controlled).
        - *Metric badges* (`skill`, `formation`, `beasts`, `insect_colonies`, `bien_di`, `age`, `dao_do`, `abode_grade`, `ranking`): qualify **only if** the threshold was **NOT already met** in `heir_baselines` (i.e., `baseline < req`, or for rank `baseline == 0 or baseline > req`), OR the player explicitly achieved a fresh player-controlled increment flagged in `player.player_milestones` (e.g., taming a new beast while player-controlled, completing a set after succession, or winning a rated match to earn/hold `#1`).
        - *Event / Milestone badges* (`thay_can`, `ban_menh_phap_bao`, `than_bao_xuat_lo`, `phu_bao_phong_an`, `huyet_khe_ban_menh`, `vuot_cap_chien_thang`, `do_kiep_thanh_cong`, `tong_chu_chi_vi`, `dau_gia_doat_bao`, `truyen_thuyet_ky_duyen`, `hong_tran_huu_ban`, `pha_cua_hon_don`): read strictly from `player.player_milestones`, which is **empty (`{}`) on every NPC** and written **only** when `player.is_player == true` performs the feat!

6. **Durable Character Milestone Fields & Exact Breakthrough Age (Q2d, Bundled `#3`, fixing `AC-B03` & `AC-B09`).**
   - Add three persisted fields to `Character` (`src/gameplay/character/character.gd`, serialized with deep copies in `to_dict()` / `from_dict()`):
     1. **`breakthrough_ages: Dictionary = {}`** (`int realm_index -> float exact_age`): Written directly inside `GameSession` at the exact instant a player breakthrough enters realm `r` (both normal breakthrough at `game_session.gd:2297` and post-Tribulation survival at `game_session.gd:2496`, **before** `_pass_season()` runs and unaffected by any later Capability `#23` *Thiêu Thọ Phá Cảnh* age burn at `game_session.gd:2284` or S11 WorldDB event pruning). Integer keys are normalized (`int(k) -> float(v)`) on `Character.from_dict()`.
     2. **`ever_joined_sect: bool = false`**: Initialized to `true` at `new_game()` / `succeed_rebirth()` / `succeed_heir()` whenever `player.sect_id != ""` (e.g., `tong_mon` origin, sect lineage rebirth, or sect-member heir), and latched permanently to `true` inside `GameSession.join_sect()` (`:3550`) and any event/quest/founding path that sets `player.sect_id != ""`. Leaving or deserting a sect (`leave_sect()`) **never** clears `ever_joined_sect`.
     3. **`player_milestones: Dictionary = {}`** (`milestone_id: String -> true`): Durable set of player-performed milestone flags recorded at the moment the player executes each feat (e.g., `player_linh_can_changed`, `natal_attuned`, `refined_t4_artifact`, `phu_bao_sealed`, `natal_beast_bound`, `cross_realm_win`, `player_tribulation_survived`, `sect_leader_or_founded`, `auction_lot_won`, `legendary_quest_completed`, `bond_companion_or_disciple`, `dao_do_chaos_opened`, `beasts`, `insect_colonies`, `equipped_full_set`). Immune to S11 WorldDB event pruning!
   - Add two persisted playthrough fields to `GameSession` (`to_dict()` / `load_dict()`):
     - **`continue_generation: int = 1`**: Starts at `1` in `new_game()`; increments by `+1` on each `succeed_heir()` or `succeed_rebirth()` in Continue mode (legacy saves default to `1`).
     - **`heir_baselines: Dictionary = {}`**: Populated on `succeed_heir()`, cleared to `{}` on `new_game()` and `succeed_rebirth()`.
   - **Clarified Condition Semantics (Q2d):**
     - **`thieu_nien_truc_co`:** Exact boundary is **`age_bt(c, 1) <= 45.0`** (inclusive — reaching Foundation Establishment at age `45.00` earns it; `45.25` does not). Description updated to `"Reach Foundation Establishment (Trúc Cơ) by age 45."` (`"Đạt Trúc Cơ trước hoặc đúng 45 tuổi."`).
     - **`tan_tu_ket_dan`:** Earned when reaching Core Formation (`ket_dan`) while **`c.sect_id == ""` AND `c.ever_joined_sect == false`** (removing the legacy `origin == "tan_tu"` check so a loose cultivator who joins a sect and later deserts cannot cheese it, while a sectless Continue-mode heir who advances to Core Formation while remaining sectless cleanly qualifies!).
     - **`tran_dao`:** Earned when **ANY** standing home array in `c.formations` (`level >= 5`) **OR** **ANY** combat formation diagram in `c.known_diagrams` (`int(d.get("level", 0)) >= 5`) reaches level `5` (honoring `#17` `formations.md` dual formation design).
     - **Unknown Realm Guard (Bundled `#5`, fixing `AC-B07`):** In `Achievements.met()`, whenever `cond.type == "realm"` resolves `target = _gd.realm_index(str(cond.get("realm", "")))`, if **`target < 0`**, immediately return **`false`** (never allowing `c.realm_index >= -1` to auto-award!).

7. **Cross-Life 5-Root-Tier Deity Transformation Mastery (`ngu_can_hoa_than`, Q1a & `game-concept.md:314`).**
   - `AchievementStore` maintains a persisted top-level metadata block **`"meta": {"hoa_than_root_tiers": []}`** alongside `"schema_version": 1` and `"earned": {}` (fully backward-compatible: existing `achievements.json` files lacking `"meta"` default cleanly to `{"hoa_than_root_tiers": []}`).
   - Whenever an eligible life (`E_base(s) == true` and player-earned Deity Transformation `H_realm(s, 4) == true`) holds `c.realm_index >= 4`, `Achievements.check()` computes the character's base element tier **`tier = clampi(c.linh_can.base_count(), 1, 5)`** (`1` Single, `2` Dual, `3` Triple, `4` Quadruple, `5` Five-element) and records `tier` into `store.meta.hoa_than_root_tiers` (sorted unique integer array, persisted atomically on change).
   - **`ngu_can_hoa_than`** unlocks automatically the moment `store.meta.hoa_than_root_tiers` contains all five tiers `[1, 2, 3, 4, 5]`. Progress (`X / 5` tiers completed, listing which tiers remain) is surfaced in `GameQuery.achievements_view()` and the 11th *Thiên Thư* tab!

8. **`GameSession` Wiring, Evaluation Timing, & `ADR-0006` Payload Contract (Bundled `#1`, fixing `AC-B01`).**
   - **Dependency Injection on `GameSession._init()`:** Extend `GameSession._init(game_data, llm_service, dao_do_tree = null, codex_inst = null, achievements_inst = null)`:
     - Accepts `Achievements`, `AchievementStore`, or `null` (defaulting to pure in-memory `AchievementStore.new("")` so unit tests and headless scripts never touch `user://achievements.json`).
     - Mirrors `codex` / `codex_store` (`game_session.gd:186–194`) with zero cyclic back-references.
   - **Authoritative Post-Action & Post-Lifecycle Evaluation:** `GameSession` owns evaluation — frontends NEVER duplicate `achievements.check()` rules:
     - `GameSession.run(action)` (`game_session.gd:3483–3489`) calls `_check_achievements()` immediately after `action.call()` completes (before returning `out`), appending any newly earned badge summaries `{id, name, desc, category, one_life, requires_tribulation, life, year, age}` into **`out["newly_earned_achievements"]`** (always present as an `Array`, `[]` when none) and into `_events` as `{"kind": "achievement", "achievement": summary}` (`ADR-0006` Decision 7).
     - Lifecycle methods that run outside `run()` — `new_game()`, `load_dict()`, `succeed_heir()`, `succeed_rebirth()` — ALSO call `_check_achievements()` at completion and return `"newly_earned_achievements": Array` in their result dictionaries (so starting a Fated life with 2+ innate variants or loading a qualifying pre-Phase-B1 save evaluates immediately, fixing `AC-B08(c)` while honoring Rule 5's heir anti-exploit guard!).
     - Debug Terminal (`TerminalApp`) passes its `achievements` instance into `GameSession.new(..., codex_store, achievements)` and renders `newly_earned_achievements` from action/lifecycle returns (falling back cleanly if `session.check_achievements()` is called after direct terminal actions).
   - **Read-Only `GameQuery.achievements_view(s: GameSession, book: Achievements = null) -> Dictionary` (`ADR-0006` Decision 1 & 3):**
     - Returns a deep-copied, strictly read-only snapshot (`0` mutations to `WorldDB`, `rng`, or `AchievementStore`):
       - `total: int`, `earned_count: int`, `pct: float` (Formula F5);
       - `categories: Array` of `{id, name, earned_count, total, entries: [{id, name, desc, category, one_life, requires_tribulation, earned, life, year, age, progress_text}]}`;
       - `eligibility: {can_earn_normal: bool, can_earn_one_life: bool, can_earn_tribulation: bool, birth_mode: String, cheated: bool, playthrough_mode: String, death_reloaded: bool, tribulation_enabled: bool, reasons: Array[String]}`;
       - `hoa_than_root_tiers: Array[int]` (sorted `[1..5]` progress for `ngu_can_hoa_than`);
       - `notice: String` (non-destructive peek of `store.load_notice`, matching `GameQuery.codex_view()`).
     - Accepts `s == null` when an explicit `book` is passed (supporting start-menu inspection before any life starts).

9. **Crash-Safe `AchievementStore` Persistence, Quarantine, & Test Isolation (Bundled `#1` & `#4`, `save-load.md` Rules 2, 3, 10).**
   - **Atomic Write & Quarantine Parity (`save-load.md` Rule 3, `AC-SL-04`, `AC-SL-25a`):** Upgrade `AchievementStore` (`src/gameplay/meta/achievement_store.gd`) to exact parity with target `CodexStore`:
     - Reset `earned = {}`, `meta = {"hoa_than_root_tiers": []}`, `load_notice = ""`, `backup_path = ""` at the top of `load_file()`.
     - Validate loaded JSON strictly: root `is Dictionary`, `earned` (if present) `is Dictionary` with every entry value `is Dictionary`, `meta` (if present) `is Dictionary` with `hoa_than_root_tiers` (if present) `is Array` of ints in `1..5`.
     - **Swap recovery vs. corrupt quarantine:** If `path` is missing while `path + ".swap"` exists (interrupted write-swap), recover from `path + ".swap"`. If `path` exists and cannot be opened, parsed, or validated, quarantine it to **`<dst>.corrupt.<ts>.bak`** (adding `.<n>` disambiguator if needed — strictly distinct from `<dst>.swap` so it is never auto-recovered and never deleted by subsequent saves), reset to empty in-memory state, and set one-time `load_notice` retrievable via **`take_notice() -> String`**.
     - **Windows-safe atomic `save()`:** Ensure parent directory exists (`DirAccess.make_dir_recursive_absolute`); write full JSON (`{"schema_version": 1, "earned": earned, "meta": meta}`) to `<dst>.tmp`; verify `store_string() == true`; call `flush()`; check `get_error() == OK`; `close()`; clear stale `<dst>.swap` (abort cleanly on failure, leaving `<dst>` untouched); rename `<dst> -> <dst>.swap`; rename `<dst>.tmp -> <dst>` (on failure, **never delete `<dst>.tmp`**, attempt restoring `<dst>.swap -> <dst>`); best-effort delete `<dst>.swap`. Provide an injectable file-ops fault-injection seam for deterministic unit testing (`AC-SL-04`, `AC-SL-25a`).
   - **Unified Test-Run Isolation (`MapScreen` & `TerminalMain`, `AC-SL-25b`, `AC-SL-27`):**
     - `MapScreen._achievements_path()`: `--achievements-file <path>` wins; else if `_is_test_run()` (`--demo`, `--shot-and-quit`, or `--windowed-run`), returns `""` (pure in-memory); else returns `"user://achievements.json"`.
     - `TerminalMain`: `--achievements-file <path>` wins; else if `--commands` is present, returns `""`; else returns `"user://achievements.json"`.
     - Guard `--achievements-file` / `--codex-file` against quarantining non-store arbitrary directories/missing parent paths safely.

10. **Game UI & Debug Terminal Surfaces (Q1c & Bundled `#5`, `hud.md:263, 731`, `save-load.md` `AC-SL-25b`).**
    - **11th Book in `CodexWindow` (*Thiên Thư*, Hotkey `X`):**
      - `CodexWindow` (`src/ui/windows/codex_window.gd`) adds **`"achievements"`** (*Thành Tựu*) as the **11th tab/book** in the left navigation rail (updating the nav heading from *Ten Books (Thập Quyển)* to *Thiên Thư* / *Eleven Scrolls (Thập Nhất Quyển)*), keeping `counts_for_karma: false` in `meta_codex.json` so achievements never contribute to `#12` Karma.
      - Displays: (a) profile completion header (`X / 40 earned · Y%`), (b) active-life eligibility banner (showing Fated vs. Self-made, `cheated` warning, One Life intact vs. `death_reloaded` / Continue status, and `tribulation_enabled` OFF warning), (c) `6` grouped category sections with full-ink earned badges (`★`, cultivator name, year, age) and faint-ink locked badges (`·`, condition description, plus `[One Life]` / `[Tribulation]` ribbons and live `X / 5` tier pips on `ngu_can_hoa_than`), and (d) existing `CodexWindow` `Ctrl+F` search filter across badge names, descriptions, and categories.
      - **UX Spec Handoff:** Author **`design/ux/codex-achievements-book.md`** before Phase B3 implementation to cover exact Rosewood ink styling, category filter chips, accessibility/NVDA live announcements, and `1280×720` compact layout.
    - **HUD Unlock Toasts & Season Summary Echo (`design/ux/hud.md:263, 731`):**
      - Whenever `GameSession.run()` (or a lifecycle job) returns non-empty `newly_earned_achievements`, `MapScreen` pushes one toast per newly earned badge into the existing bottom-centre **Toast stack (above Z4)** (`hud.md:263, 731`: `★ Thành tựu: <name> — <desc>`, max `3` stacked, `toast_seconds = 3 s`) and appends the same entries to the current turn's **Season Summary** under `"This season"` so players never miss an unlock during multi-season seclusion or after a breakthrough banner. During a fight or tribulation, toasts queue and display immediately afterward per `hud.md:747`.
    - **Startup Quarantine Notice Banner (`save-load.md` `AC-SL-25b`):**
      - On `MapScreen` startup, drain **both** `_codex_store.take_notice()` and `_achievement_store.take_notice()`. If either is non-empty, present the notice(s) in a **non-auto-dismissing** banner/dialog (never a `3 s` auto-dismissing toast) with an explicit `Dismiss` button so a player whose profile file was quarantined never misses the backup path.
    - **Debug Terminal (`#36`) Parity (Bundled `#5`):**
      - Move `"achievements", "thanhtuu"` into `_dispatch()` (`terminal_app.gd:178`) right beside `"codex", "thienthu"` so players can inspect earned achievements from the start menu before creating/loading a life.
      - Update `TerminalViews.achievements()` (`terminal_views.gd:492–507`) to render: (1) `earned / total` grouped by the `6` categories, (2) earned `life`, `năm <year>`, and `tuổi <age>`, (3) `[One Life]` and `[Tribulation]` tags on gated badges, (4) explicit yellow warnings when `not enabled_for` (`Tự Định`), `cheated` (debug / `buildgen` / `--set`), `death_reloaded` (One Life prestige blocked), `playthrough_mode == "continue"` (One Life prestige unavailable), or `tribulation_enabled == false` (Tribulation & One Life Deity Transformation blocked), and (5) any `store.take_notice()` quarantine warning.

---

### Part A — Live Baseline Inventory & 9 Surfaced Bugs (`e05ec249`)

Verified directly against live source and data files at commit `e05ec249`:

| ID | Severity | File & Line Citation | Observed Part A Live Behavior | Defect / Gap | Resolved By |
|---|---|---|---|---|---|
| **AC-B01** | **CRITICAL** | `src/gameplay/session/game_session.gd:182–195, 3483–3489`, `src/ui/greybox/map_screen.gd:175, 611–655`, `src/gameplay/session/game_query.gd` | `Achievements` and `AchievementStore` exist ONLY inside `TerminalApp` (`terminal_main.gd:52–56`, `terminal_app.gd:89, 108, 462`). `GameSession`, `GameQuery`, `MapScreen`, and `CodexWindow` never reference `Achievements` or `AchievementStore`. | GUI players earn **0** achievements, have no `--achievements-file` / `--windowed-run` isolation, no unlock toasts, and no UI window to view badges. | **Phase B1** (Rule 8–9) & **Phase B3** (Rule 10) |
| **AC-B02** | **HIGH** | `src/gameplay/session/game_session.gd:240`, `src/gameplay/meta/achievements.gd:37–67` | `playthrough_id` hashes only `(name, seed_v, playthrough_mode, origin)` with no unique nonce; `should_mark_death_reloaded()` returns `false` on `playthrough_id == ""` while `one_life_eligible()` ignores `playthrough_id`. | Replaying the same seed/name/origin in One Life after a death falsely latches `death_reloaded = true`; conversely, empty `playthrough_id == ""` silently bypasses One Life reload protection (`save-load.md` Rule 10). | **Phase B1** (Rule 3, F1) |
| **AC-B03** | **HIGH** | `src/gameplay/meta/achievements.gd:123–131`, `src/gameplay/session/game_session.gd:2284, 2297, 2496` | `_age_reached()` scans `db.events_of(c.id)` for `"player_breakthrough"` and computes `c.age - float(s.year - int(e.year))`. | Integer-year subtraction ignores `season` (`±0.75 y` drift); Capability `#23` age burn (`c.age += burn`) corrupts historical breakthrough ages retroactively; S11 WorldDB event pruning (`world-database.md` Rule 16) wipes the event and falls back to current `c.age`. | **Phase B1** (Rule 6, F2) |
| **AC-B04** | **HIGH** | `src/gameplay/meta/achievement_store.gd:36–54` | `save()` overwrites `path` directly without parent-dir creation, `.tmp`/`.swap`, `flush()`, `get_error()`, or `close()`; `load_file()` skips resetting `earned`, skips `is Dictionary` validation on `d.get("earned")`, silently discards corrupt JSON without backup, and has no `take_notice()`. | Crash mid-write truncates `user://achievements.json`; corrupt JSON is silently lost with no backup or player notice (`save-load.md` Rules 3 & 10, `AC-SL-04`, `AC-SL-25a/b`). | **Phase B1** (Rule 9, F4) |
| **AC-B05** | **HIGH** | `src/gameplay/meta/achievements.gd:73–120`, `src/gameplay/session/game_session.gd:3293–3338` | `met()` checks raw absolute `c.realm_index`, `c.skills`, `c.formations`, `c.beasts`, `c.linh_can.variants`, and `c.age` with zero comparison against `start_realm_this_life` or pre-succession NPC state. | Inheriting an already-accomplished NPC heir in Continue mode immediately pops high-realm, craft, formation, beast, variant, and age achievements on Turn 0 without player effort (Q2b). | **Phase B1–B2** (Rule 5, F2–F3) |
| **AC-B06** | **MEDIUM** | `src/debug_terminal/terminal_main.gd:27–32` | CLI `--set file.key.path=value` mutates live in-memory `GameData` without flagging `session.cheated = true`. | A player can launch with `--set` overrides (e.g., 95% breakthrough odds or free crafting) and earn legitimate normal and One Life prestige achievements (Q2c). | **Phase B1** (Rule 2, F1) |
| **AC-B07** | **MEDIUM** | `src/gameplay/meta/achievements.gd:95–98`, `src/gameplay/game_data.gd:76–77` | `var target = _gd.realm_index(str(cond.realm))` returns `-1` for any unknown/misspelled realm ID; `if c.realm_index < target:` evaluates `0 < -1` (`false`), returning `true`. | Any misspelled realm ID in `meta_achievements.json` auto-awards the achievement on Turn 0. | **Phase B1** (Rule 6, F3) |
| **AC-B08** | **MEDIUM** | `src/debug_terminal/terminal_app.gd:178–185, 416–423, 456–463`, `src/debug_terminal/terminal_views.gd:492–507` | (1) `s.cheated = true` executes before `debug`/`buildgen` subcommand validation; (2) `achievements` cannot run at the start menu; (3) `_after()` skips `achievements.check()` when `session != before_session`; (4) `TerminalViews.achievements()` omits `age`, `one_life`/`tribulation` tags, `death_reloaded` warning, and `tribulation_enabled == false` warning. | Violates `AC-DBG-T06`, blocks start-menu viewing, misses initial-state / load checks, and hides why One Life or Tribulation badges are locked. | **Phase B1** (Rules 2, 8, 10) |
| **AC-B09** | **LOW** | `assets/data/meta_achievements.json:3, 8, 9, 14, 18–22`, `src/gameplay/meta/achievements.gd:100–118` | `_doc` says `event {type}` instead of `event {event}`; normal `hoa_than` is missing; `tan_tu_ket_dan` checks only `origin == "tan_tu"` (allowing sect join/desertion while blocking sectless heirs); `tran_dao` ignores combat `known_diagrams`; `thieu_nien_truc_co` desc says `"before age 45"` while code checks `<= 45.0`. | Data-doc typo, missing core milestone, semantic loopholes on `tan_tu_ket_dan` and `tran_dao`, and off-by-1 wording ambiguity on `thieu_nien_truc_co` (Q1a, Q2d). | **Phase B2** (Rules 6–7, Curated Roster) |

---

### Part B — Targeted Redesign Implementation Phases (B1–B3)

| Phase | Scope & Deliverables | Files Touched (at Implementation Time) | Bugs Closed |
|---|---|---|---|
| **Phase B1** — *Wiring, Store Hardening & Integrity Gates* | Inject `AchievementStore` + `Achievements` into `GameSession` (`_init`, `run()` `newly_earned_achievements` + `_events`, lifecycle checks in `new_game`/`load_dict`/`succeed_heir`/`succeed_rebirth`) and `MapScreen` (`_achievements_path()` with `--achievements-file` & `--windowed-run` isolation); add `GameQuery.achievements_view()`; upgrade `AchievementStore` to Rule 3 `<dst>.swap` atomic writes, parent-dir creation, `is Dictionary` validation, reset-on-reload, `<dst>.corrupt.<ts>.bak` quarantine, `take_notice()`, and `meta.hoa_than_root_tiers`; mint OS-entropy `playthrough_id` (`0` RNG draws) and block `one_life` when `playthrough_id == ""`; add `breakthrough_ages`, `ever_joined_sect`, `player_milestones` to `Character` and `continue_generation`, `heir_baselines` to `GameSession`; enforce `tribulation_enabled` gate and `target < 0 -> false` guard; set `cheated = true` on `--set`; validate `debug`/`buildgen` before setting `cheated` (`AC-DBG-T06`); move `achievements`/`thanhtuu` to start menu and upgrade `TerminalViews.achievements()`. | `achievement_store.gd`, `achievements.gd`, `character.gd`, `game_session.gd`, `game_query.gd`, `map_screen.gd`, `terminal_main.gd`, `terminal_app.gd`, `terminal_views.gd` | `AC-B01` (core), `AC-B02`, `AC-B03`, `AC-B04`, `AC-B05` (infra), `AC-B06`, `AC-B07`, `AC-B08` |
| **Phase B2** — *Curated 40-Badge Roster & Cross-System Milestone Hooks* | Expand `assets/data/meta_achievements.json` to the `40`-badge, `6`-category roster (preserving all `18` legacy IDs verbatim; fixing `_doc`, `thieu_nien_truc_co`, `tan_tu_ket_dan`, `tran_dao`); implement all `13` condition evaluators + Continue-heir `heir_baselines` gate (`F2`–`F3`) + cross-life `hoa_than_root_tiers` tracker; wire player milestone writers in `GameSession` (breakthroughs, root change, refining/Natal/T4, *Phù Bảo* seal, beast/colony/Blood-Soul, Auction win, cross-realm win, Tribulation survival, sect head/founding, Legendary Quest completion, companion/disciple bond, Đạo Đồ keystone/Chaos, Cave Abode Grade 5, full artifact set, Vấn Đỉnh Bảng rank). | `assets/data/meta_achievements.json`, `achievements.gd`, `game_session.gd`, peer service hooks (`#10`, `#16`, `#18`, `#19`, `#20`, `#21`, `#26`, `#31`, `#44`, `#46`, `#47`) | `AC-B05` (full), `AC-B09` |
| **Phase B3** — *Game UI 11th Thiên Thư Book, Unlock Toasts, & Quarantine Banner* | Author UX spec `design/ux/codex-achievements-book.md`; add 11th `achievements` tab to `CodexWindow` (hotkey `X`, `counts_for_karma: false`, category grouping, eligibility banner, `ngu_can_hoa_than` 5-tier progress pips); wire bottom-centre HUD unlock toast stack (`hud.md:263, 731`) and Season Summary `"This season"` echo from `newly_earned_achievements`; drain `_codex_store.take_notice()` and `_achievement_store.take_notice()` into a non-auto-dismissing startup banner (`AC-SL-25b`); capture retained screenshots in `production/qa/evidence/`. | `design/ux/codex-achievements-book.md`, `codex_window.gd`, `map_screen.gd`, `meta_codex.json` (if 11th book metadata registered there with `counts_for_karma: false`), HUD toast/summary views | `AC-B01` (UI), `AC-SL-25b` |

---

### Curated Achievement Roster (40 Badges across 6 Categories, Q1a)

All **`18` existing IDs** from `assets/data/meta_achievements.json` (`e05ec249`) are preserved verbatim (marked **`[Legacy]`**) for 100% backward compatibility with existing `user://achievements.json` profile files; **`22` new badges** (marked **`[New]`**) extend coverage across every major pillar and system. Flags default to `one_life: false`, `requires_tribulation: false` unless explicitly marked.

#### Category 1: Realms & Roots (*Cảnh Giới & Linh Căn*, `realms_roots`) — 11 Badges

| # | Stable ID | Origin | Hán-Việt Name (English Title) | Unlock Condition (`meta_achievements.json`) | Flags / Cross-System Source |
|---|---|---|---|---|---|
| 1 | `truc_co` | `[Legacy]` | *Trúc Cơ Thành Công* (Foundation Established) | `{"type": "realm", "realm": "truc_co"}` | `#8` Realms |
| 2 | `ket_dan` | `[Legacy]` | *Kết Thành Kim Đan* (Golden Core Formed) | `{"type": "realm", "realm": "ket_dan"}` | `#8` Realms |
| 3 | `nguyen_anh` | `[Legacy]` | *Nguyên Anh Xuất Thế* (Nascent Soul Awakened) | `{"type": "realm", "realm": "nguyen_anh"}` | `#8` Realms |
| 4 | `hoa_than` | `[New]` | *Hóa Thần Đăng Đỉnh* (Deity Transformation Ascent) | `{"type": "realm", "realm": "hoa_than"}` | `#8` Realms *(normal; allowed with Tribulation OFF)* |
| 5 | `thieu_nien_truc_co` | `[Legacy]` | *Thiếu Niên Trúc Cơ* (Youthful Foundation) | `{"type": "realm", "realm": "truc_co", "max_age": 45}` | `#8` Realms (`age_bt(c, 1) <= 45.0`, Q2d) |
| 6 | `ngu_hanh_ket_dan` | `[Legacy]` | *Ngũ Hành Viên Mãn* (Five-Element Core) | `{"type": "realm", "realm": "ket_dan", "min_elements": 5}` | `#6` Roots + `#8` Realms |
| 7 | `truong_tho` | `[Legacy]` | *Trường Thọ* (Three Centuries of Dao) | `{"type": "age", "age": 300}` | `#8` Realms (`c.age >= 300.0`, heir baseline guarded) |
| 8 | `song_di_can` | `[New]` | *Song Dị Linh Căn* (Twin Variant Roots) | `{"type": "bien_di", "count": 2}` | `#6` Roots *(2-variant milestone)* |
| 9 | `di_linh_can` | `[Legacy]` | *Dị Linh Căn* (Triple Variant Prodigy) | `{"type": "bien_di", "count": 3}` | `#6` Roots *(rare 3-variant chase badge)* |
| 10 | `thay_can` | `[Legacy]` | *Thay Căn Đổi Cốt* (Marrow & Root Transformed) | `{"type": "milestone", "milestone": "player_linh_can_changed"}` | `#6` Roots (*Linh Căn Quả* / *Tẩy Tủy Đan*) |
| 11 | `ngu_can_hoa_than` | `[New]` | *Ngũ Phẩm Hóa Thần* (Five-Tier Sovereign) | `{"type": "root_tier_mastery", "realm": "hoa_than", "tiers": [1, 2, 3, 4, 5]}` | `game-concept.md:314` *(cross-life `meta.hoa_than_root_tiers`)* |

#### Category 2: Crafts & Cave Abode (*Đạo Nghệ & Động Phủ*, `crafts_abode`) — 11 Badges

| # | Stable ID | Origin | Hán-Việt Name (English Title) | Unlock Condition (`meta_achievements.json`) | Flags / Cross-System Source |
|---|---|---|---|---|---|
| 12 | `dan_su` | `[Legacy]` | *Đan Sư* (Master Alchemist) | `{"type": "skill", "skill": "dan_dao", "level": 6}` | `#15` Alchemy |
| 13 | `luyen_khi_su` | `[Legacy]` | *Luyện Khí Sư* (Master Refiner) | `{"type": "skill", "skill": "luyen_khi", "level": 5}` | `#16` Artifact Refining |
| 14 | `phu_su` | `[Legacy]` | *Phù Sư* (Talisman Master) | `{"type": "skill", "skill": "phu_luc", "level": 5}` | `#18` Talismans |
| 15 | `tran_dao` | `[Legacy]` | *Trận Đạo Đại Sư* (Formation Grandmaster) | `{"type": "formation", "level": 5}` | `#17` Formations *(ANY combat diagram in `known_diagrams` OR home array in `c.formations` lv `>= 5`, Q2d)* |
| 16 | `ngu_thu` | `[Legacy]` | *Ngự Thú Sư* (Beast Tamer) | `{"type": "beasts", "count": 1}` | `#19` Spirit Beasts (`beasts.size() >= 1`) |
| 17 | `ban_menh_phap_bao` | `[New]` | *Bản Mệnh Pháp Bảo* (Natal Treasure Attuned) | `{"type": "milestone", "milestone": "natal_attuned"}` | `#16` Artifact Refining (`natal_item_id`) |
| 18 | `than_bao_xuat_lo` | `[New]` | *Thần Bảo Xuất Lò* (Divine Treasure Forged) | `{"type": "milestone", "milestone": "refined_t4_artifact"}` | `#16` Artifact Refining *(forge or tier-raise a Tier-4 artifact)* |
| 19 | `phu_bao_phong_an` | `[New]` | *Phù Bảo Phong Ấn* (Sealed Treasure Talisman) | `{"type": "milestone", "milestone": "phu_bao_sealed"}` | `#18` Talismans *(seal a Phù Bảo)* |
| 20 | `linh_trung_dan` | `[New]` | *Ngự Trùng Sư* (Insect Swarm Master) | `{"type": "insect_colonies", "count": 1}` | `#19` Spirit Insects *(own a bred Spirit Insect Colony)* |
| 21 | `huyet_khe_ban_menh` | `[New]` | *Huyết Khế Bản Mệnh* (Blood-Soul Bond) | `{"type": "milestone", "milestone": "natal_beast_bound"}` | `#19` Spirit Beasts *(Blood-Soul Contract Natal Beast)* |
| 22 | `thien_phu_ngu_giai` | `[New]` | *Ngũ Giai Động Phủ* (Fifth-Grade Cave Abode) | `{"type": "abode_grade", "grade": 5}` | `#47` Cave Abode *(raise/hold Grade-5 Cave Abode)* |

#### Category 3: Combat, Tribulation & Power Rankings (*Chiến Đấu, Thiên Kiếp & Bảng Xếp Hạng*, `combat_rankings`) — 4 Badges

| # | Stable ID | Origin | Hán-Việt Name (English Title) | Unlock Condition (`meta_achievements.json`) | Flags / Cross-System Source |
|---|---|---|---|---|---|
| 23 | `vuot_cap_chien_thang` | `[New]` | *Vượt Cấp Nghịch Chiến* (Cross-Realm Victor) | `{"type": "milestone", "milestone": "cross_realm_win"}` | `#21` Combat *(win a real fight vs. opponent `>= +1` major realm)* |
| 24 | `do_kiep_thanh_cong` | `[New]` | *Độ Kiếp Thành Công* (Tribulation Survivor) | `{"type": "milestone", "milestone": "player_tribulation_survived"}` | **`requires_tribulation: true`**, `#22` Heavenly Tribulation |
| 25 | `van_dinh_thap_cuong` | `[New]` | *Vấn Đỉnh Thập Cường* (Top Ten Under Heaven) | `{"type": "ranking", "list": "van_dinh", "max_rank": 10}` | `#44` Power Rankings *(rated Top 10 on Vấn Đỉnh Bảng)* |
| 26 | `van_dinh_de_nhat` | `[New]` | *Thiên Hạ Đệ Nhất* (First Under Heaven) | `{"type": "ranking", "list": "van_dinh", "max_rank": 1}` | `#44` Power Rankings *(rated Rank `#1` on Vấn Đỉnh Bảng)* |

#### Category 4: World, Sects, Quests & Ties (*Thế Giới, Tông Môn, Nhiệm Vụ & Nhân Duyên*, `world_ties`) — 6 Badges

| # | Stable ID | Origin | Hán-Việt Name (English Title) | Unlock Condition (`meta_achievements.json`) | Flags / Cross-System Source |
|---|---|---|---|---|---|
| 27 | `tan_tu_ket_dan` | `[Legacy]` | *Tán Tu Thành Đan* (Unbound Golden Core) | `{"type": "realm", "realm": "ket_dan", "sectless_life": true}` | `#8` Realms + `#26` Sects (`sect_id == ""` & `!ever_joined_sect`, Q2d) |
| 28 | `tong_chu_chi_vi` | `[New]` | *Nhất Tông Chi Chủ* (Sect Sovereign) | `{"type": "milestone", "milestone": "sect_leader_or_founded"}` | `#26` Sects *(become `tong_chu` Sect Head OR found a sect)* |
| 29 | `dau_gia_doat_bao` | `[New]` | *Đấu Giá Đoạt Bảo* (Auction Victor) | `{"type": "milestone", "milestone": "auction_lot_won"}` | `#20` Market *(win a Great Seat Auction lot)* |
| 30 | `truyen_thuyet_ky_duyen` | `[New]` | *Truyền Thuyết Lưu Danh* (Legend Completed) | `{"type": "milestone", "milestone": "legendary_quest_completed"}` | `#31` Quests *(complete a Legendary Quest)* |
| 31 | `ke_thua_tam_dai` | `[New]` | *Tam Thế Truyền Thừa* (Three Generations of Karma) | `{"type": "continue_generation", "min_gen": 3}` | `#12` Continue mode *(reach 3rd generation in one Continue playthrough)* |
| 32 | `hong_tran_huu_ban` | `[New]` | *Hồng Trần Hữu Bạn* (Bonds of the Mortal World) | `{"type": "milestone", "milestone": "bond_companion_or_disciple"}` | `#46` Ties *(form a Dao Companion or take a personal disciple)* |

#### Category 5: Đạo Đồ & Builds (*Đạo Đồ & Kết Cấu*, `dao_do_builds`) — 4 Badges

| # | Stable ID | Origin | Hán-Việt Name (English Title) | Unlock Condition (`meta_achievements.json`) | Flags / Cross-System Source |
|---|---|---|---|---|---|
| 33 | `khai_mo_dao_an` | `[New]` | *Khai Mở Đạo Ấn* (Keystone Awakened) | `{"type": "dao_do", "keystones": 1}` | `#10` Đạo Đồ *(open any Keystone node)* |
| 34 | `pha_cua_hon_don` | `[New]` | *Khởi Nguyên Hỗn Độn* (Chaos Gate Breached) | `{"type": "milestone", "milestone": "dao_do_chaos_opened"}` | `#10` Đạo Đồ *(open the Chaos Gate and allocate a Chaos-land Dao mark)* |
| 35 | `bach_van_dao_do` | `[New]` | *Bách Văn Đạo Đồ* (Hundred Marks Inscribed) | `{"type": "dao_do", "nodes": 100}` | `#10` Đạo Đồ *(open `>= 100` Dao marks in one life)* |
| 36 | `bo_phap_bao_hoan_chinh` | `[New]` | *Đồng Bộ Pháp Bảo* (Complete Artifact Set) | `{"type": "milestone", "milestone": "equipped_full_set"}` | `#13` Item Database *(equip all pieces of a multi-piece Artifact Set)* |

#### Category 6: One Life Prestige (*Nhất Sinh Vinh Dự*, `one_life_prestige`) — 4 Badges

| # | Stable ID | Origin | Hán-Việt Name (English Title) | Unlock Condition (`meta_achievements.json`) | Flags / Cross-System Source |
|---|---|---|---|---|---|
| 37 | `one_life_truc_co` | `[Legacy]` | *Nhất Sinh Trúc Cơ* (One Life Foundation) | `{"type": "realm", "realm": "truc_co"}` | **`one_life: true`**, `#12` Rule 11 |
| 38 | `one_life_ket_dan` | `[Legacy]` | *Nhất Sinh Kết Đan* (One Life Golden Core) | `{"type": "realm", "realm": "ket_dan"}` | **`one_life: true`**, `#12` Rule 11 |
| 39 | `one_life_nguyen_anh` | `[Legacy]` | *Nhất Sinh Nguyên Anh* (One Life Nascent Soul) | `{"type": "realm", "realm": "nguyen_anh"}` | **`one_life: true`**, `#12` Rule 11 |
| 40 | `one_life_hoa_than` | `[Legacy]` | *Nhất Sinh Hóa Thần* (One Life Deity Transformation) | `{"type": "realm", "realm": "hoa_than"}` | **`one_life: true`**, **`requires_tribulation: true`**, Q2a & `#12` Rule 11 |

*(Implementation Staging Note: Badges tied to not-yet-shipped Part B mechanics in sibling GDDs — `linh_trung_dan` & `huyet_khe_ban_menh` [`#19`], `phu_bao_phong_an` [`#18`], `than_bao_xuat_lo` [`#16`], `dau_gia_doat_bao` [`#20`] — are defined in `meta_achievements.json` in Phase B2 and remain cleanly unreachable (`met() == false`) until their owning system's Phase B milestone hook lands; zero crashes or dangling references occur while those hooks are absent.)*

---

### States & Transitions

**Playthrough Achievement Eligibility State:**

| State | Condition | Normal Badges | `requires_tribulation` Badges | `one_life` Prestige Badges | Transitions |
|---|---|---|---|---|---|
| **Full Eligible (Unbroken One Life + Tribulation ON)** | `birth_mode == "thien_dinh"`, `!cheated`, `mode == "one_life"`, `!death_reloaded`, `playthrough_id != ""`, `tribulation_enabled == true` | Eligible | Eligible | Eligible | → **Reload-Tainted** (loading pre-death save after Codex Lives entry for `playthrough_id`); → **Disqualified** (validated `debug`/`buildgen` or `--set`) |
| **One Life (Tribulation OFF)** | Same as above except `tribulation_enabled == false` | Eligible | **Blocked** | Lower `3` (`truc_co`, `ket_dan`, `nguyen_anh`) Eligible; `one_life_hoa_than` **Blocked** | → **Reload-Tainted**; → **Disqualified** |
| **Reload-Tainted One Life** | `birth_mode == "thien_dinh"`, `!cheated`, `mode == "one_life"`, (`death_reloaded == true` OR `playthrough_id == ""`) | Eligible | Eligible iff `tribulation_enabled` | **Blocked** (permanent latch) | → **Disqualified** |
| **Continue Mode (Fresh / Rebirth / Heir)** | `birth_mode == "thien_dinh"`, `!cheated`, `mode == "continue"` | Eligible *(Heir subject to Rule 5 `heir_baselines`)* | Eligible iff `tribulation_enabled` | **Blocked** | → **Disqualified** (persists across all subsequent lives of playthrough) |
| **Disqualified** | `birth_mode == "tu_dinh"` OR `cheated == true` | **Blocked** | **Blocked** | **Blocked** | Terminal for this playthrough (`new_game` without `--set` starts fresh) |

**Per-Badge Store State:**

| State | Condition | Transitions |
|---|---|---|
| **Locked** | `not store.has(id)` | → **Earned** (first `check()` where `E_ach(s, a) ∧ met(s, a)` holds; records `{life, year, age}` and persists atomically) |
| **Earned** | `store.has(id)` | **Terminal** (first earning wins; never overwritten, never rolled back by loading an older save) |

## Formulas

*(Every formula below uses deterministic boolean, integer, or exact float arithmetic with zero `session.rng` draws (`ADR-0002`). System `#32` defines zero gameplay combat/economy balance curves; all numeric parameters below govern eligibility, milestone thresholds, store integrity, and profile completion display.)*

### F1. Multi-Gate Achievement Eligibility Predicate (`E_ach`, Rules 2–4 & Q2a–c)

For any session `s` and achievement definition `a ∈ A`:
- `E_base(s) = (s != null) ∧ (s.player != null) ∧ (s.player.birth_mode == "thien_dinh") ∧ (¬s.cheated)`
- `E_one_life(s) = (s.playthrough_mode == "one_life") ∧ (¬s.death_reloaded) ∧ (s.playthrough_id != "")`
- `E_trib(s, a) = (¬a.requires_tribulation) ∨ s.tribulation_enabled`
- `E_ach(s, a) = E_base(s) ∧ ((¬a.one_life) ∨ E_one_life(s)) ∧ E_trib(s, a)`
- **Load-time `death_reloaded` Latch:**
  `L_reload(mode, pt_id, codex) = (mode == "one_life") ∧ (pt_id != "") ∧ (codex != null) ∧ codex.has_life_for_playthrough(pt_id)`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `s.player.birth_mode` | String | `"thien_dinh"` \| `"tu_dinh"` | save (`Character`, `#6`/`#7`) | Birth mode; only `"thien_dinh"` earns achievements |
| `s.cheated` | bool | `{false, true}` | save (`GameSession`, Rule 2) | Latched `true` by validated `debug`, `buildgen`, or CLI `--set`; persists across Continue lives |
| `s.playthrough_mode` | String | `"one_life"` \| `"continue"` | save (`GameSession`, `#12`) | Playthrough mode fixed at `new_game` |
| `s.death_reloaded` | bool | `{false, true}` | save (`GameSession`, `#12` Rule 11) | Latched `true` by `L_reload` on loading a pre-death One Life save |
| `s.playthrough_id` | String | `""` or OS-entropy `"pt_<ts>_<hex>"` | save (`GameSession`, Rule 3) | Unique per-playthrough identifier; `""` denies `one_life` prestige |
| `s.tribulation_enabled` | bool | `{false, true}` | save (`GameSession`, `#22`) | Playthrough Heavenly Tribulation toggle fixed at `new_game` |
| `a.one_life` | bool | `{false, true}` | data file (`meta_achievements.json`) | Whether badge requires unbroken One Life |
| `a.requires_tribulation` | bool | `{false, true}` | data file (`meta_achievements.json`) | Whether badge requires `tribulation_enabled == true` |

**Output Range:** `{false, true}` (`bool`).
**Boundary Check:**
- `s == null` or `s.player == null` → `E_base = false` → `E_ach = false` (safe, zero crash).
- `playthrough_id == ""` in One Life with `death_reloaded == false` → `E_one_life = false` → normal badges (`a.one_life == false`) still eligible, `one_life` badges blocked (`AC-B02` closed).
- `tribulation_enabled == false` in unbroken One Life → `E_ach(s, one_life_nguyen_anh) = true`, `E_ach(s, hoa_than) = true`, `E_ach(s, do_kiep_thanh_cong) = false`, `E_ach(s, one_life_hoa_than) = false` (Q2a exact).
- `s.cheated == true` or `birth_mode == "tu_dinh"` → `E_ach = false` for all `40` badges unconditionally.
**Example:** An unbroken One Life Fated session (`playthrough_id = "pt_1795880000_a4f9c201e3b8d105"`, `cheated = false`, `death_reloaded = false`, `tribulation_enabled = false`) reaches Deity Transformation (`r = 4`). `E_ach` evaluates `true` for `hoa_than` and `one_life_nguyen_anh`, and `false` for `do_kiep_thanh_cong` and `one_life_hoa_than`.

---

### F2. Exact Breakthrough Age & Continue-Heir Anti-Exploit Gate (`age_bt`, `H_earned`, Rules 5–6 & Q2b, Q2d)

- **Exact Recorded Breakthrough Age (`age_bt(s, c, r)`):**
  - If `r <= 0`: `age_bt = 0.0`.
  - Else if `c.breakthrough_ages.has(r)`: `age_bt = float(c.breakthrough_ages[r])` *(recorded at the exact moment `enter_next_realm()` completes — immune to `_pass_season()` `+0.25 y`, Cap `#23` age burn, and S11 event pruning)*.
  - Else *(legacy pre-Phase-B1 save fallback only)*: search `db.events_of(c.id)` for the first `player_breakthrough` matching `_gd.realm(r).name`: if found, `age_bt = c.age - ((s.year - e.year) + (s.season - e.season) / float(seasons_per_year))`; else if `not s.is_heir_life` and `c.realm_index >= r`, `age_bt = c.age`; else `age_bt = +∞`.
- **Youthful Foundation Boundary (`thieu_nien_truc_co`):**
  `youthful_ok = (age_bt(s, c, 1) <= float(cond.max_age))` *(default `max_age = 45.0`, inclusive)*.
- **Continue-Heir Player-Earned Gates (when `s.is_heir_life == true`):**
  - *Realm gate:* `H_realm(s, c, target) = (target >= 0) ∧ (c.realm_index >= target) ∧ ((¬s.is_heir_life) ∨ (target > s.start_realm_this_life) ∨ c.breakthrough_ages.has(target))`
  - *Monotonic-upward metric gate (`>= req`):* `H_up(s, c, key, val, req) = (val >= req) ∧ ((¬s.is_heir_life) ∨ (heir_baselines.get(key, 0) < req) ∨ c.player_milestones.has(key))`
  - *Rank metric gate (`1 <= rank <= max_rank`, lower is better):* `H_rank(s, c, key, rank, max_rank) = (rank >= 1) ∧ (rank <= max_rank) ∧ ((¬s.is_heir_life) ∨ (heir_baselines.get(key, 0) == 0) ∨ (heir_baselines.get(key, 0) > max_rank) ∨ c.player_milestones.has(key))`
  - *Event/milestone gate:* `H_mile(c, id) = c.player_milestones.has(id)` *(always `false` on inherited NPC state until performed by the player)*.

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `c.breakthrough_ages[r]` | float dict | `r ∈ {1..4} -> [16.0, ∞)` | save (`Character`, Rule 6) | Exact `c.age` captured at realm `r` entry before season tick or Cap `#23` burn |
| `cond.max_age` | float | `45.0` (`30–65`) | data file (`meta_achievements.json:thieu_nien_truc_co`) | Inclusive age ceiling for Youthful Foundation |
| `s.is_heir_life` | bool | `{false, true}` | save (`GameSession`, `#12`) | `true` iff current life began via `succeed_heir()` |
| `s.start_realm_this_life` | int | `0..4` | save (`GameSession`, `#12` Formula A) | Heir's realm index at succession (`0` for new/reborn) |
| `s.heir_baselines` | Dictionary | per-key baselines | save (`GameSession`, Rule 5) | Pre-succession NPC snapshot captured inside `succeed_heir()` |
| `c.player_milestones` | Dictionary | `{milestone_id: true}` | save (`Character`, Rule 6) | Feats performed while `c.is_player == true` |
| `seasons_per_year` | int | `4` | upstream (`cultivation_realms.json`, `#4`) | Seasons per year (used only in legacy fallback; guarded `maxi(1, seasons_per_year)`) |

**Output Range:** `age_bt ∈ [0.0, ∞]`; `H_* ∈ {false, true}`.
**Boundary Check:**
- `age_bt == 45.0` with `max_age = 45` → `45.0 <= 45.0` (`true`); `age_bt == 45.25` → `false`.
- Player enters `truc_co` at age `44.75` (`breakthrough_ages[1] = 44.75`), later burns `20` years with Capability `#23` at Core Formation (`c.age = 85.0`) and S11 prunes the `player_breakthrough` event: `age_bt(s, c, 1)` still returns `44.75 <= 45.0` (`true`).
- Heir inherited at Core Formation (`start_realm_this_life = 2`, `heir_baselines.skills.dan_dao = 6`, `heir_baselines.age = 310.0`): on Turn 0, `H_realm(2) = false`, `H_up("skill:dan_dao", 6, 6) = false`, `H_up("age", 310.0, 300.0) = false` (`0` Turn-0 pops!). When that heir later advances to Nascent Soul (`r = 3 > 2`, `breakthrough_ages[3]` set), `H_realm(3) = true` earns `nguyen_anh`.
- Heir inherited at Qi Refining (`start_realm_this_life = 0`, `heir_baselines.skills.dan_dao = 4`): later trains `dan_dao` to `6` → `4 < 6` → `H_up = true` earns `dan_su`.
**Example:** A player breaks through to Foundation Establishment in Autumn of Year `1229` at exact age `45.0` (`breakthrough_ages[1] = 45.0`). Even after `_pass_season()` increments `c.age` to `45.25` before `run()` calls `_check_achievements()`, `age_bt(s, c, 1)` reads `45.0 <= 45.0` and cleanly awards `thieu_nien_truc_co` (fixing live `AC-B03`'s off-by-1 season bug!).

---

### F3. Deterministic Condition Evaluator Contract (`met(s, cond)`, Rules 5–7 & Bundled `#5`)

For every `cond: Dictionary` in `meta_achievements.json`, `Achievements.met(s, cond)` evaluates purely without mutating `WorldDB`, `Character`, or `rng`:

| `cond.type` | Exact Evaluation Predicate | Notes & Guards |
|---|---|---|
| `"realm"` | `target = _gd.realm_index(cond.realm)`; if `target < 0`: `false`; else `H_realm(s, c, target)` ∧ `(not cond.has("max_age") or age_bt(s, c, target) <= cond.max_age)` ∧ `(not cond.has("min_elements") or c.linh_can.base_count() >= cond.min_elements)` ∧ `(not cond.has("sectless_life") or (c.sect_id == "" and not c.ever_joined_sect))` ∧ `(not cond.has("origin") or c.origin == cond.origin)` | `target < 0 → false` fixes `AC-B07`; `sectless_life` supersedes `origin == "tan_tu"` on `tan_tu_ket_dan` (Q2d) |
| `"skill"` | `H_up(s, c, "skill:" + cond.skill, c.skill_level(cond.skill), int(cond.level))` | Covers all `6` craft skills (`dan_dao`, `luyen_khi`, `phu_luc`, `tran_phap`, `linh_thuc`, `ngu_thu`) |
| `"formation"` | `lv_max = max(max_or_0(c.formations.values()), max_or_0([d.level for d in c.known_diagrams]))`; `H_up(s, c, "max_formation_level", lv_max, int(cond.level))` | Unified standing array OR combat diagram check (Q2d, `#17`) |
| `"beasts"` | `H_up(s, c, "beasts", c.beasts.size(), int(cond.count))` | Living owned Spirit Beasts (`#19`; milestone `"beasts"` set on player tame) |
| `"insect_colonies"` | `H_up(s, c, "insect_colonies", colony_count(s, c), int(cond.count))` | Owned bred Spirit Insect Colonies (`#19`; returns `0` cleanly while unbuilt) |
| `"bien_di"` | `H_up(s, c, "variants", c.linh_can.variants.size(), int(cond.count))` | Distinct owned variant roots (`#6`) |
| `"age"` | `H_up(s, c, "age", c.age, float(cond.age))` | Current exact age in years |
| `"milestone"` *(alias `"event"`)* | `mid = str(cond.get("milestone", cond.get("event", "")))`; `mid != "" and (H_mile(c, mid) or (not s.is_heir_life and legacy_event_logged(s, c, mid)))` | Reads durable `c.player_milestones` first; legacy `events_of` fallback only for non-heir pre-Phase-B1 saves |
| `"dao_do"` | If `cond.has("keystones")`: `H_up(s, c, "dao_do_keystones", open_keystone_count(s, c), int(cond.keystones))`; if `cond.has("nodes")`: `H_up(s, c, "dao_do_nodes", c.tree_nodes.size(), int(cond.nodes))` | Both clauses ANDed when both present; `s.tree == null → false` |
| `"abode_grade"` | `H_up(s, c, "abode_grade", owned_abode_grade(s, c), int(cond.grade))` | Reads `home.qi.abode.grade` when `abode.owner == c.id` and `abode.state == "open"` (`#47`; `0` if none) |
| `"ranking"` | When `s.ratings_on()` and player rating `state == RATED`: `rk = van_dinh_rank(s, c.id)` (`1`-based among `TOP_REALMS` rated entries); `H_rank(s, c, "van_dinh_rank", rk, int(cond.max_rank))`; else `false` | Provisional ratings NEVER unlock `#44` badges; `ratings_on() == false → false` |
| `"continue_generation"` | `s.playthrough_mode == "continue" and s.continue_generation >= int(cond.min_gen)` | Tracks generations (`1 + successions`) within one Continue playthrough (`#12`) |
| `"root_tier_mastery"` | `tiers = store.meta.get("hoa_than_root_tiers", [])`; returns `true` iff every `t ∈ cond.tiers` (`[1, 2, 3, 4, 5]`) is present in `tiers` | Updated immediately before evaluation whenever `H_realm(s, c, _gd.realm_index(cond.realm))` holds |

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `cond` | Dictionary | schema per table above | data file (`meta_achievements.json`) | Condition block of one achievement |
| `target` | int | `-1` or `0..4` | calculated (`GameData.realm_index`) | Resolved realm index (`< 0` fails closed) |
| `lv_max` | int | `0..∞` | calculated (`c.formations`, `c.known_diagrams`) | Highest level across home arrays and combat formation diagrams |
| `rk` | int | `0` (unranked) or `1..N` | calculated (`RatingService`, `#44`) | `1`-based rank on *Vấn Đỉnh Bảng* (strictly `RATED` fighters only) |
| `continue_generation` | int | `>= 1` | save (`GameSession`, Rule 6) | Generation count in current Continue playthrough |

**Output Range:** `{false, true}`.
**Boundary Check:** Unknown `cond.type` → `false`; unknown `cond.realm` (`target == -1`) → `false`; empty `c.formations` AND empty `c.known_diagrams` → `lv_max = 0 < 5` (`false`); `s.ratings_on() == false` or `state == PROVISIONAL` → `false`; unbuilt `#19` insect colonies → `colony_count = 0` (`false`, zero crash); `cond.tiers` empty → rejected (`not cond.tiers.is_empty()`).
**Example:** A player knows `c.formations = {"tu_linh": 3}` and `c.known_diagrams = [{"id": "bat_quai_tran", "level": 5}]`. Live `e05ec249` only checked `c.formations` (`3 < 5 → false`), whereas F3 computes `lv_max = max(3, 5) = 5 >= 5 → true`, awarding `tran_dao`.

---

### F4. Atomic Store Write & Quarantine State Machine (`AchievementStore`, Rule 9 & `save-load.md` Rule 3)

Let `dst = path`, `tmp = path + ".tmp"`, `swap = path + ".swap"`, and `bak = "%s.corrupt.%d.bak" % [path, unix_ts]` (or `".%d.bak"` disambiguated if existing):
- **Write (`save() -> bool`):**
  1. If `dst == ""`: return `true` (`0` filesystem calls).
  2. Ensure `dirname(dst)` exists (`DirAccess.make_dir_recursive_absolute`); return `false` on error.
  3. Write `payload = JSON.stringify({"schema_version": 1, "earned": earned, "meta": meta}, "  ")` to `tmp`: check `f.store_string(payload) == true`, call `f.flush()`, check `f.get_error() == OK`, `f.close()`. On any failure: delete `tmp` only, return `false` (`dst` untouched).
  4. If `exists(dst)`: if `exists(swap)` and `remove(swap) != OK`, delete `tmp` and return `false` (`dst` untouched); then `rename(dst, swap)` — if `!= OK`, delete `tmp` and return `false` (`dst` untouched).
  5. `rename(tmp, dst)`:
     - On `OK`: best-effort `remove(swap)`, return `true`.
     - On failure: **NEVER delete `tmp`**; attempt best-effort `rename(swap, dst)` restore; preserve remaining `.swap`/`.tmp` files on disk and return `false`.
- **Load (`load_file()`):**
  1. Reset `earned = {}`, `meta = {"hoa_than_root_tiers": []}`, `load_notice = ""`, `backup_path = ""`.
  2. If `dst == ""`: return.
  3. If `not exists(dst)` and `exists(swap)`: recover via `rename(swap, dst)` (or read `swap` if rename fails). If neither exists: return.
  4. Parse & validate payload (`d is Dictionary`, `earned is Dictionary` with all values `is Dictionary`, `meta is Dictionary` with `hoa_than_root_tiers` valid array of ints `1..5`).
  5. On open/parse/validation failure: quarantine `dst` → `bak` (rename, else copy-bytes fallback), set `backup_path = bak`, set one-time `load_notice`, leave `earned = {}` & `meta = {"hoa_than_root_tiers": []}`.
- **Monotonic Earning (`earn(id, info)`):** First earning wins (`if not earned.has(id): earned[id] = info.duplicate(true)`).

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `SCHEMA_VERSION` | int | `1` | constant (`AchievementStore`) | Profile JSON schema version |
| `path` | String | `""` or file path | injected (`MapScreen` / `TerminalMain`) | Empty string = pure in-memory mode |
| `earned` | Dictionary | `{id: {life, year, age}}` | profile JSON (`user://achievements.json`) | Permanently earned badges (first earning wins) |
| `meta.hoa_than_root_tiers` | Array[int] | subset of `[1, 2, 3, 4, 5]` | profile JSON (`user://achievements.json`) | Root tiers that have achieved player-earned Deity Transformation |
| `load_notice` | String | `""` or warning text | runtime (`take_notice()` clears) | One-time corruption quarantine notice |

**Output Range:** `save() ∈ {false, true}`; `earned.size() >= 0`; `meta.hoa_than_root_tiers.size() ∈ [0, 5]`.
**Boundary Check:**
- `path == ""` (unit tests / `--commands` / `--demo` / `--shot-and-quit` / `--windowed-run`): `load_file()` resets memory cleanly and `save()` returns `true` with `0` disk writes.
- Existing pre-Phase-B1 `user://achievements.json` with `{"schema_version": 1, "earned": {"truc_co": {"life": "Lâm", "year": 312, "age": 38}}}` and NO `"meta"` key: validates cleanly (`meta` defaults to `{"hoa_than_root_tiers": []}`), preserving all prior unlocks 100%.
- Corrupt JSON (`"{bad"`) or mistyped `"earned": [1, 2]` or `"earned": {"truc_co": 42}`: quarantined to `<dst>.corrupt.<ts>.bak`, `take_notice()` returns non-empty notice once and `""` on second call; subsequent `save()` never touches `.corrupt.<ts>.bak`.
- Interrupted write-swap (`dst` absent, `dst.swap` intact): `load_file()` recovers prior committed `earned` automatically.
**Example:** A write fails during Step 5 (`rename(tmp, dst)` locked by antivirus on Windows). Neither `achievements.json.swap` nor `achievements.json.tmp` is deleted; Step 5 restores `.swap -> achievements.json` (or if still locked, next startup's Step 3 recovers `.swap`), ensuring zero profile loss.

---

### F5. Profile Completion Progress & Category Rollup (`GameQuery.achievements_view()`, Rule 8 & Q1c)

Let `A` be the active catalogue from `meta_achievements.json` (`|A| = 40`) and `C` be the ordered `6` categories:
- `N_total = |A|`
- `N_earned = |{a ∈ A : store.has(a.id)}|` *(intersected with `A` so unknown/orphaned IDs in `store.earned` never push `N_earned > N_total` while remaining preserved on disk!)*
- `P_pct = 0.0` if `N_total == 0` else `100.0 × float(N_earned) / float(N_total)`
- For each category `c ∈ C`:
  - `N_cat(c) = |{a ∈ A : a.category == c}|`
  - `E_cat(c) = |{a ∈ A : a.category == c ∧ store.has(a.id)}|`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `N_total` | int | `>= 0` (`40` in standard catalogue) | data file (`meta_achievements.json`) | Total defined achievements |
| `N_earned` | int | `0..N_total` | calculated (`A ∩ store.earned`) | Earned achievements matching current catalogue |
| `P_pct` | float | `[0.0, 100.0]` | calculated | Profile completion percentage |
| `N_cat(c)`, `E_cat(c)` | int | `0..N_total`, `0..N_cat(c)` | calculated | Per-category totals (`11, 11, 4, 6, 4, 4`) |

**Output Range:** `0 <= N_earned <= N_total`, `P_pct ∈ [0.0, 100.0]`, `Σ_c N_cat(c) == N_total`, `Σ_c E_cat(c) == N_earned`.
**Boundary Check:**
- Empty catalogue (`N_total = 0`): `P_pct = 0.0` (no divide-by-zero).
- `store.earned` contains `40` valid IDs + `2` unknown legacy/modded IDs: `N_earned = 40`, `P_pct = 100.0%` (never `105.0%`), and the `2` unknown IDs remain preserved in `store.earned` when saved.
- `store.earned` empty: `N_earned = 0`, `P_pct = 0.0%`.
**Example:** A profile has earned `10` badges across the `6` categories (`4` Realms & Roots, `3` Crafts & Cave Abode, `1` Combat/Rankings, `1` World/Ties, `0` Đạo Đồ & Builds, `1` One Life Prestige): `N_earned = 10`, `N_total = 40`, `P_pct = 25.0%`.

---

### Feedback Loops & Damping

- **Zero Mechanical Feedback Loops (Q1b):** Because Achievements is **strictly badge-only** (zero stats, zero items, zero Karma, zero mechanical unlocks), it introduces **zero** gameplay power feedback loops into any run or across Continue generations.
- **Motivational Loop (Intended, Self-Bounded):** Earning early milestones (*Trúc Cơ*, *Đan Sư*, *Ngự Thú Sư*) encourages players to explore different roots, crafts, and Đạo Đồ keystones in subsequent lives (*Ngũ Hành Viên Mãn*, *Ngũ Phẩm Hóa Thần*, *Nhất Sinh Hóa Thần*), naturally bounded by the finite `40`-badge catalogue.

---

### ADR-0002 & ADR-0006 Contracts (System `#32`)

- **`ADR-0002` (Deterministic Simulation Core):**
  - `Achievements.check()`, `met()`, `one_life_eligible()`, and `GameQuery.achievements_view()` consume **`0` RNG draws** from `session.rng` or any world stream.
  - `playthrough_id` generation in `new_game()` uses OS/wall-clock entropy (`Time` + `Crypto`), NEVER `session.rng`, so two runs with the same seed play identically even while receiving distinct `playthrough_id` values.
- **`ADR-0006` (GameSession Facade & Worker Jobs):**
  - `GameSession` owns `achievements` and `achievement_store` and evaluates unlocks inside `run()` and lifecycle jobs (off the main thread in Game UI).
  - `MapScreen` and `CodexWindow` NEVER call `Achievements.check()` directly and NEVER read `AchievementStore` directly during gameplay; they read `out["newly_earned_achievements"]` from `run()` / job returns and `GameQuery.achievements_view(session)` for display (only draining `_achievement_store.take_notice()` once at startup before any worker job starts, matching `_codex_store`).

## Edge Cases

- **If a player has an existing `user://achievements.json` from before this GDD (containing any subset of the 18 legacy IDs and no `"meta"` key):** `AchievementStore.load_file()` accepts the file with zero migration errors, defaults `meta = {"hoa_than_root_tiers": []}`, and preserves every earned badge under its unchanged ID (`truc_co`, `ket_dan`, `nguyen_anh`, `thieu_nien_truc_co`, `tan_tu_ket_dan`, `ngu_hanh_ket_dan`, `dan_su`, `luyen_khi_su`, `phu_su`, `tran_dao`, `ngu_thu`, `di_linh_can`, `truong_tho`, `thay_can`, `one_life_truc_co`, `one_life_ket_dan`, `one_life_nguyen_anh`, `one_life_hoa_than`).
- **If `user://achievements.json` is truncated, corrupt JSON, or has a non-Dictionary `"earned"` / entry value:** `AchievementStore.load_file()` quarantines the bad file to `<dst>.corrupt.<ts>.bak` (never `.swap`), resets to empty in-memory state, records a one-time notice via `take_notice()`, and lets the game continue without blocking; `MapScreen` displays the notice in a non-auto-dismissing startup banner (`AC-SL-25b`).
- **If a crash interrupts `AchievementStore.save()` after moving `achievements.json -> achievements.json.swap` and before completing `rename(.tmp -> achievements.json)`:** `.tmp` is never deleted once `dst` moved, and the next startup's `load_file()` detects missing `dst` with present `.swap` and recovers the prior committed file automatically (`AC-SL-04`).
- **If the player loads an older save after earning an achievement:** `AchievementStore` lives outside save slots and is **never** rolled back; the earned badge stays permanently recorded.
- **If a One Life player dies (writing a Codex Lives entry with `playthrough_id`), then reloads a pre-death save of that same playthrough:** `load_dict()` detects `codex_store.has_life_for_playthrough(playthrough_id)` and permanently latches `death_reloaded = true` (persisted on subsequent saves). Normal achievements remain earnable; all `4` `one_life` prestige badges are permanently blocked for that playthrough (`#12` Rule 11, `AC-CK-21`).
- **If two separate One Life playthroughs start with identical `(seed, name, origin)` and Playthrough 1 dies:** Playthrough 2 minted a distinct OS-entropy `playthrough_id`, so saving and reloading Playthrough 2 does **NOT** trigger `death_reloaded = true` (`AC-B02` fixed).
- **If a legacy or hand-edited One Life save has `playthrough_id == ""`:** `one_life_eligible()` returns `false` (blocking all `4` `one_life` prestige badges so empty ID cannot bypass reload checks), while normal badges remain earnable.
- **If a playthrough starts with `tribulation_enabled == false`:** `one_life_hoa_than` and `do_kiep_thanh_cong` (all `requires_tribulation: true` badges) are blocked; normal `hoa_than`, `ngu_can_hoa_than`, and lower One Life prestige badges (`one_life_truc_co`, `one_life_ket_dan`, `one_life_nguyen_anh`) remain earnable (Q2a).
- **If a Continue-mode player inherits a Nascent Soul NPC heir (`start_realm_this_life = 3`) who already has `dan_dao = 7`, a level-5 array, 2 beasts, 2 variants, and age 350:** Turn-0 `achievements.check()` awards **0** badges (`heir_baselines` blocks every pre-existing threshold, and `player_milestones` is empty). If that heir then trains `luyen_khi` from `3 → 5`, tames a new beast, or breaks through to Deity Transformation (`r = 4 > 3`), each player-earned feat cleanly awards its badge (Q2b).
- **If a Continue-mode player cheats (`debug` / `buildgen` / `--set`) during Life 1, then dies and continues as an Heir or Reborn in Life 2:** `session.cheated` stays `true` across succession (`#12` Rule 5 & Rule 11), so Life 2+ in that playthrough also earns **0** achievements.
- **If a player runs bare `debug`, `debug templates`, `debug badcmd`, `debug item named nonexistent`, or `buildgen bad_arch`:** Command validation fails/exits without mutating gameplay state, and `session.cheated` remains `false` (`AC-DBG-T06`, `AC-B08`).
- **If a player launches `terminal_main.gd` with `--set cultivation_realms.breakthrough.chance_min=0.95`:** `TerminalApp` marks `data_overridden = true` and forces `session.cheated = true` on every session created or loaded in that run (Q2c, `AC-B06`).
- **If a player reaches Foundation Establishment (`r = 1`) at exact `age == 45.0`, then `_pass_season()` ticks `age` to `45.25`, and decades later Capability `#23` burns `20` years and S11 prunes old events:** `breakthrough_ages[1]` holds `45.0 <= 45.0`, awarding `thieu_nien_truc_co` reliably with zero drift (`AC-B03`, Q2d).
- **If a player reaches Foundation Establishment at `age == 45.25`:** `45.25 <= 45.0` is `false`; `thieu_nien_truc_co` is not earned.
- **If a `tan_tu` origin player joins a sect, later leaves/deserts it (`sect_id == ""`), and then reaches Core Formation:** `ever_joined_sect == true`, so `tan_tu_ket_dan` is **NOT** earned. Conversely, if a sectless Continue-mode heir (`sect_id == ""`, `ever_joined_sect == false`) advances from Foundation Establishment to Core Formation without ever joining a sect, `tan_tu_ket_dan` **IS** earned (Q2d).
- **If a player raises a combat formation diagram (`known_diagrams`) to level `5` while all standing home arrays (`c.formations`) are level `0` (or vice versa):** `lv_max = 5 >= 5`, so `tran_dao` is earned cleanly (Q2d).
- **If `meta_achievements.json` contains a typo in `cond.realm` (e.g., `"truc_coo"`):** `_gd.realm_index()` returns `-1`; the `target < 0` guard returns `false` immediately (never auto-awarding, `AC-B07`).
- **If a player earns `hoa_than` with a 3-element root in Life 1 (One Life) and later with a 5-element root in Life 2 (Continue):** `store.meta.hoa_than_root_tiers` accumulates `[3]` then `[3, 5]`; once all five tiers `[1, 2, 3, 4, 5]` are recorded across eligible lives, `ngu_can_hoa_than` unlocks automatically. If a Self-made (`tu_dinh`) or `cheated` life reaches `hoa_than`, `E_base == false` so `hoa_than_root_tiers` is NOT updated.
- **If Power Rankings (`combat_rankings.json:enabled`) is `false`, or the player's rating is still `PROVISIONAL`:** `van_dinh_thap_cuong` and `van_dinh_de_nhat` evaluate `false` (provisional estimates never award rankings badges).
- **If an achievement unlocks during a Heavenly Tribulation or Combat fight:** `newly_earned_achievements` is returned with the completed action and `MapScreen` queues the HUD toast until after the fight/tribulation screen closes, while echoing it in the Season Summary (`hud.md:747`).
- **If a modded or future `achievements.json` contains extra unknown earned IDs:** `AchievementStore` preserves them untouched on save, and `GameQuery.achievements_view()` intersects `earned` with the active catalogue `A` so `N_earned <= N_total` and `P_pct <= 100.0%` always hold (F5).

## Dependencies

### Bidirectional Dependency Contract Matrix

| System | Direction | Coupling | Interface / Data Exchanged | Status / Alignment |
|---|---|---|---|---|
| **Data-Driven Config (`#1`) & Sim Core (`#2`)** | Upstream | Hard | `assets/data/meta_achievements.json` (`DataRegistry` load & lint); `ADR-0002` zero-RNG invariant (`playthrough_id` uses OS entropy, never `session.rng`) | Approved (`#1`, `#2`) |
| **World Database (`#3`) & Time & Turn (`#4`)** | Upstream | Hard | `GameSession.run()` post-action evaluation & `ADR-0006` `newly_earned_achievements` / `_events`; `Character` durable milestone fields immune to S11 pruning (`world-database.md` Rule 16) | Approved (`#3`, `#4`) |
| **Save/Load (`#5`)** | Bidirectional | Hard | Persists `cheated`, `playthrough_mode`, `playthrough_id`, `death_reloaded`, `tribulation_enabled`, `continue_generation`, `heir_baselines`, `Character.breakthrough_ages`, `ever_joined_sect`, `player_milestones`; `AchievementStore` implements Rule 3 `<dst>.swap` + `<dst>.corrupt.<ts>.bak` + `take_notice()` (`AC-SL-04`, `AC-SL-25a/b`, `AC-SL-27`) | Approved (`save-load.md`) |
| **Spiritual Roots (`#6`), Character Stats (`#7`), Realms (`#8`)** | Upstream | Hard | `birth_mode`, `linh_can.base_count()`, `linh_can.variants`, `player_linh_can_changed`, `skills`, `realm_index`, `age`, `breakthrough_ages[r]` | In Review (`#6`, `#7`, `#8`) |
| **Đạo Đồ (`#10`) & Item Database (`#13`)** | Upstream | Soft | `tree_nodes`, open Keystones (`khai_mo_dao_an`), Chaos gate allocation (`pha_cua_hon_don`), full equipped Artifact Set (`bo_phap_bao_hoan_chinh`) | In Review (`#10`, `#13`) |
| **Codex & Karmic Carryover (`#12`)** | Bidirectional | Hard | Shared Fated + uncheated gate (Rule 9 & 11); `CodexStore.has_life_for_playthrough()` drives `death_reloaded` (`AC-CK-21`); `start_realm_this_life` & `is_heir_life` anchor Rule 5 heir anti-exploit; `continue_generation`; `CodexWindow` hosts 11th *Achievements* tab (`counts_for_karma: false`) | Approved (`codex-karmic-carryover.md`) |
| **Crafting & Asset Systems (`#15`, `#16`, `#17`, `#18`, `#19`, `#47`)** | Upstream | Soft | Skill levels (`dan_dao`, `luyen_khi`, `phu_luc`), formations (`c.formations` OR `c.known_diagrams` lv `5`), Natal Treasure & T4 refine (`#16`), *Phù Bảo* sealed (`#18`), Spirit Beasts / Insect Colonies / Blood-Soul Contract (`#19`), Grade-5 Cave Abode (`#47`) | Designed (`#15`) / Approved (`#16`, `#17`, `#18`, `#19`, `#47`) |
| **Market (`#20`), Combat (`#21`), Tribulation (`#22`), Sects (`#26`), Quests (`#31`), Rankings (`#44`), Ties (`#46`)** | Upstream | Soft | Auction win (`#20`), cross-realm duel win (`#21`), `tribulation_enabled` & `player_tribulation_survived` (`#22`), `sect_id`/`sect_rank`/`ever_joined_sect`/sect founding (`#26`), Legendary Quest completion (`#31`), rated *Vấn Đỉnh Bảng* rank (`#44`), Dao Companion/disciple bond (`#46`) | Approved (`#20`, `#21`, `#22`, `#26`, `#31`, `#44`, `#46`) |
| **Guidance Layer (`#35`), Debug Terminal (`#36`), Game UI (`#37`)** | Downstream | Hard | `GameQuery.achievements_view()`; `TerminalMain` `--achievements-file` / `--set` cheat tainting; `TerminalApp` start-menu `achievements`/`thanhtuu` & `AC-DBG-T06`; `MapScreen` `--achievements-file`, `--windowed-run` isolation, HUD toasts (`hud.md:263, 731`), Season Summary echo, startup quarantine banner (`AC-SL-25b`); `CodexWindow` 11th tab (`design/ux/codex-achievements-book.md`) | Designed (`guidance-layer.md`) / Approved (`#36`) / Built (`#37`) |

### Closed Cross-System Open Questions

| Upstream Doc | Closed OQ / Proposal | Resolution Ratified in This GDD |
|---|---|---|
| `design/builds/by-root/missing-pieces.md` | **`:151` Legacy (*Di Sản*) meta-power proposal** | **Explicitly rejected (Q1b):** Achievements are strictly badge-only (zero stats, zero Đạo glimpses, zero Karma), preserving Pillar 3 (*Power Is Built, Not Given*) and `#12` Rule 11. |
| `design/gdd/save-load.md` (`#5`) | **Rule 10 `MapScreen` `AchievementStore` wiring, OS-entropy `playthrough_id`, & Rule 3 `<dst>.swap` / `.corrupt.<ts>.bak` parity** | **Adopted in full (Bundled `#1`, `#2`, `#4`):** `GameSession` & `MapScreen` wire `AchievementStore` with `--achievements-file` and `--windowed-run` isolation, OS-entropy `playthrough_id`, empty-ID denial, Rule 3 atomic writes, `<dst>.corrupt.<ts>.bak` quarantine, and startup `take_notice()` banner (`AC-SL-04`, `AC-SL-25a/b`, `AC-SL-27`). |
| `design/gdd/debug-terminal.md` (`#36`) | **`AC-DBG-T06` pre-validation cheat tainting & `--set` loophole** | **Adopted in full (Q2c, Bundled `#5`):** CLI `--set` flags `cheated = true` on all sessions in the run; `debug`/`buildgen` validate subcommands/archetypes before setting `cheated = true`; `achievements` opens at start menu. |
| `design/quick-specs/phu-luc-linh-thu-thanh-tuu.md` | **Last remaining quick-spec section (Achievements)** | **Fully superseded & retired:** All four original topics of `phu-luc-linh-thu-thanh-tuu.md` (`#6` root changes, `#18` Talismans, `#19` Spirit Beasts, and `#32` Achievements) now have full system GDDs in `design/gdd/`. |

### Group-2 Cross-GDD Back-Links Owed (Queued for Continuity / Holistic Sync Pass)

1. **`save-load.md` (`#5`):** Update `:335, :353` `#32` references from `design/quick-specs/phu-luc-linh-thu-thanh-tuu.md` to `design/gdd/achievements.md`; add `continue_generation`, `heir_baselines`, and `Character.breakthrough_ages`/`ever_joined_sect`/`player_milestones` to persisted session/character fields.
2. **`codex-karmic-carryover.md` (`#12`):** Cross-link `achievements.md` Rule 5 (Continue-heir anti-exploit mirroring Formula A `start_realm_this_life`), Rule 10 (11th *Thiên Thư* tab with `counts_for_karma: false`), and OS-entropy `playthrough_id` + empty-ID denial.
3. **`debug-terminal.md` (`#36`):** Update `:302` `#32` ref from `phu-luc-linh-thu-thanh-tuu.md` to `design/gdd/achievements.md`; note start-menu `achievements`/`thanhtuu` access and CLI `--set` setting `cheated = true` (Q2c).
4. **`world-database.md` (`#3`) & `canh-gioi.md` (`#8`):** Update `world-database.md:373` `#32` ref from `phu-luc-linh-thu-thanh-tuu.md` to `design/gdd/achievements.md`; note `Character.breakthrough_ages[r]` recorded at `enter_next_realm()` immune to S11 pruning and Cap `#23` age burn.
5. **`linh-can.md` (`#6`) & `regional-economy-trade.md` (`#43`) & `time-and-turn.md` (`#4`):** Clean up remaining historical quick-spec citations to `design/quick-specs/phu-luc-linh-thu-thanh-tuu.md` (migrating `#6` root changes, `#18` Talismans, `#19` Spirit Beasts, and `#32` Achievements to their canonical GDDs).
6. **`design/ux/hud.md` (`:263, :731`):** Note achievement unlock toasts (`★ Thành tựu: <name> — <desc>`) in the Toast stack (above Z4) & Season Summary `"This season"` echo, and startup profile-store quarantine banner (`AC-SL-25b`).
7. **`design/builds/by-root/missing-pieces.md` (`:151`):** Annotate the Legacy (*Di Sản*) row as **Rejected** per `design/gdd/achievements.md` Rule 1 (Q1b).

## Tuning Knobs

*(All mechanical thresholds owned by upstream GDDs — realm ladder ages/lifespans `#8`, craft skill max levels `#15`–`#19`, formation levels `#17`, Cave Abode grades `#47`, Đạo Đồ node counts `#10`, Vấn Đỉnh Bảng realms `#44`, and `tribulation_enabled` default `#22` — are referenced from their owning GDD without duplication.)*

| Knob | Category | File | Default | Safe Range | Too High Breaks | Too Low Breaks | Interacts With |
|---|---|---|---|---|---|---|---|
| `thieu_nien_truc_co.condition.max_age` | Challenge | `meta_achievements.json` | `45` y | `35–55` y | Becomes trivial (nearly every Foundation Establishment life earns it automatically) | Impossible for non-single-element or unlucky Qi Refining rolls | `#8` QR climb curve, `#6` element count curve (F2) |
| `truong_tho.condition.age` | Milestone | `meta_achievements.json` | `300` y | `250–400` y | Requires Nascent Soul rather than Core Formation longevity | Triggered routinely in Foundation Establishment with lifespan pills | `#8` realm base lifespans (`200 / 500`), `#11` `tho_nguyen` (F3) |
| `dan_su.condition.level` | Craft | `meta_achievements.json` | `6` | `5–7` | Demands late-game grind beyond Core Formation pill tiers | Popped trivially in early Qi Refining | `#15` Alchemy XP curve & recipe min levels (F3) |
| `luyen_khi_su` / `phu_su` / `tran_dao` `level` | Craft | `meta_achievements.json` | `5` / `5` / `5` | `4–6` | Excessively slow relative to `#16`–`#18` skill XP curves | No sense of specialist craft mastery | `#16`–`#18` XP curves, `#47` abode work costs (F3) |
| `song_di_can` / `di_linh_can` `count` | Collection | `meta_achievements.json` | `2` / `3` | `2` / `3` *(fixed milestones)* | `>= 4` variants is near-unreachable in normal Fated play | `1` variant happens in ~12.5% of births without effort | `#6` variant root birth/transmutation odds (F3) |
| `bach_van_dao_do.condition.nodes` | Build | `meta_achievements.json` | `100` | `80–150` | Only reachable in late Nascent Soul / Deity Transformation | Popped in mid Foundation Establishment | `#10` Đạo Đồ 110-level point ladder (F3) |
| `van_dinh_thap_cuong.condition.max_rank` | Competition | `meta_achievements.json` | `10` | `5–15` | Loses prestige among `~30` Nascent Soul + Deity Transformation cultivators | Overlaps too closely with `van_dinh_de_nhat` (`#1`) | `#44` `TOP_REALMS` population (`~27` NS + `~3` DT) (F3) |
| `ke_thua_tam_dai.condition.min_gen` | Meta | `meta_achievements.json` | `3` | `2–5` | Feels tedious if a single life lasts 60–120 minutes | `2` triggers on the very first Continue succession | `#12` Continue succession flow (F3) |
| `requires_tribulation` per badge | Integrity | `meta_achievements.json` | `true` on `do_kiep_thanh_cong`, `one_life_hoa_than` | Explicit per-badge flag | Blocking unrelated non-tribulation badges when Tribulation is OFF | Allowing Tribulation-OFF runs to earn `one_life_hoa_than` or Tribulation survival badges | `#22` `tribulation_enabled` (F1) |

## Acceptance Criteria

*(Split cleanly into verified **Part A Live Baseline ACs** observed on `e05ec249` and phase-tagged **Part B Targeted Redesign ACs** covering every Core Rule `1–10`, Formula `F1–F5`, Q1–Q2 ruling, and all `9` surfaced defects `AC-B01..AC-B09`. All automated tests use pure in-memory `""` or temporary directories — never real `user://achievements.json`.)*

### Part A — Live Baseline ACs (Observed on `e05ec249`)

- **AC-AC-01** `[Logic]` Baseline Fated Earning & First-Earning-Wins *(verified passing in `tests/unit/meta/achievements_test.gd:20–28`)*. **GIVEN** a Fated-birth (`thien_dinh`) uncheated `GameSession` with an in-memory `AchievementStore.new("")`, **WHEN** `player.realm_index` rises to `1` and `book.check(s)` runs twice, **THEN** the first call returns `"truc_co"` and stores `{life, year, age}` in `book.store.earned`, and the second call returns `[]` without overwriting the first record.
- **AC-AC-02** `[Logic]` Baseline Self-Made & Cheated Disqualification *(verified passing in `tests/unit/meta/achievements_test.gd:30–36` & `tests/unit/codex/one_life_achievements_test.gd:79–90`)*. **GIVEN** (a) a Self-made (`tu_dinh`) session and (b) a Fated session with `cheated == true`, both set to `realm_index = 4`, **WHEN** `book.check(s)` runs, **THEN** both return `[]` and record `0` normal or `one_life` achievements.
- **AC-AC-03** `[Integration]` Baseline One Life vs. Continue & `death_reloaded` Latch *(verified passing in `tests/unit/codex/one_life_achievements_test.gd:20–77` & `tests/integration/codex/one_life_reload_integration_test.gd`)*. **GIVEN** (a) an unbroken One Life save, (b) a One Life pre-death save reloaded after a Codex Lives death entry for the same `playthrough_id`, and (c) a Continue save, **WHEN** each reaches `realm_index >= 1` and `check()` runs, **THEN** (a) earns both normal and `one_life` badges, while (b) latches `death_reloaded == true` and (b)/(c) earn normal badges only and `0` `one_life` prestige badges.

### Part B — Targeted Redesign ACs (Phases B1–B3)

- **AC-AC-04** `[Integration · BLOCKING · Phase B1]` Rule 8, `AC-B01` (`GameSession` Wiring & `ADR-0006` `newly_earned_achievements`). **GIVEN** a `GameSession` constructed with an injected `AchievementStore` (temp path) and a Fated-birth player, **WHEN** an action runs through `session.run(action)` that satisfies an unearned achievement (and when `new_game`/`load_dict`/`succeed_heir`/`succeed_rebirth` run), **THEN** `GameSession` evaluates `achievements.check()` automatically, returns the newly earned badge summary inside `out["newly_earned_achievements"]` (and `_events`), persists it to the injected store, and consumes `0` draws from `session.rng` (`ADR-0002`).
- **AC-AC-05** `[Integration · BLOCKING · Phase B1]` Rule 9, `AC-B01`, `AC-SL-25b`, `AC-SL-27` (`MapScreen` Isolation & `--achievements-file`). **GIVEN** `MapScreen` launched (a) with `--windowed-run`, `--demo`, or `--shot-and-quit=<p>` and no `--achievements-file`, (b) with `--achievements-file <tmp>/ach.json`, and (c) in normal play without test flags, **WHEN** `_achievements_path()` resolves, **THEN** (a) returns `""` (zero `user://achievements.json` writes), (b) returns `<tmp>/ach.json`, and (c) returns `"user://achievements.json"`.
- **AC-AC-06** `[Logic · BLOCKING · Phase B1]` Rule 3, F1, `AC-B02` (OS-Entropy `playthrough_id` & Empty-ID One Life Denial). **GIVEN** (a) two separate One Life sessions created via `new_game(42, {"name": "Lâm", "origin": "tan_tu", "playthrough_mode": "one_life"})` without an explicit `spec.playthrough_id`, and (b) a One Life session whose `playthrough_id == ""` and `death_reloaded == false`, **WHEN** checked, **THEN** in (a) both sessions have distinct non-empty `playthrough_id` strings while having identical `rng.seed`/`rng.state` (`0` RNG draws consumed), so Run 1's death in `CodexStore` does NOT latch `death_reloaded` on Run 2; and in (b) `Achievements.one_life_eligible(s) == false` (blocking all `one_life` badges while allowing normal `truc_co`).
- **AC-AC-07** `[Logic · BLOCKING · Phase B1]` Rule 4, F1, Q2a (Heavenly Tribulation OFF Gate). **GIVEN** an unbroken One Life Fated session (`playthrough_id != ""`, `death_reloaded == false`, `cheated == false`) started with `tribulation_enabled == false`, **WHEN** the player advances through realms `1..4` and triggers `player_tribulation_survived`, **THEN** `truc_co`, `ket_dan`, `nguyen_anh`, `hoa_than`, `one_life_truc_co`, `one_life_ket_dan`, and `one_life_nguyen_anh` ALL unlock, while **`one_life_hoa_than`** and **`do_kiep_thanh_cong`** (`requires_tribulation == true`) remain locked; **AND GIVEN** an identical session with `tribulation_enabled == true`, **THEN** both `one_life_hoa_than` and `do_kiep_thanh_cong` unlock cleanly.
- **AC-AC-08** `[Logic · BLOCKING · Phase B1]` Rule 6, F2, `AC-B03`, Q2d (Exact `breakthrough_ages[r]` & `<= 45.0` Boundary). **GIVEN** two Fated lives entering Foundation Establishment (`r = 1`): Life A at exact `age == 45.0` (followed by `_pass_season()` raising `age` to `45.25`, Capability `#23` adding `+20.0` years to `age`, and deleting all `player_breakthrough` events from `WorldDB`), and Life B at `age == 45.25`, **WHEN** `achievements.check()` runs, **THEN** Life A has `player.breakthrough_ages[1] == 45.0` (surviving save/load) and earns `thieu_nien_truc_co`, while Life B has `player.breakthrough_ages[1] == 45.25` and does **NOT** earn `thieu_nien_truc_co`.
- **AC-AC-09** `[Logic · BLOCKING · Phase B1]` Rule 9, F4, `AC-B04`, `AC-SL-04`, `AC-SL-25a` (`AchievementStore` Atomic `<dst>.swap` Write & Quarantine). **GIVEN** an `AchievementStore` on a temp path with an injectable file-ops fault seam: (a) a valid store experiencing injected failures at `store_string()`, clearing stale `.swap`, `rename(dst, swap)`, and `rename(tmp, dst)`; (b) a missing `dst` with an orphaned valid `dst.swap`; (c) corrupt JSON (`"{bad"`) and mistyped payloads (`"earned": [1, 2]` or `"earned": {"truc_co": 42}`); and (d) a legacy pre-Phase-B1 file lacking `"meta"`, **WHEN** `save()` and `load_file()` execute, **THEN** in (a) no committed data is double-deleted (`dst` stays intact or recoverable from `.swap`), in (b) `load_file()` recovers `earned` from `.swap`, in (c) the bad file is quarantined to `<dst>.corrupt.<ts>.bak` (distinct from `.swap` and untouched by later `save()`), `earned` resets to `{}`, and `take_notice()` returns a non-empty notice once and `""` thereafter, and in (d) legacy unlocks load verbatim with `meta.hoa_than_root_tiers == []`.
- **AC-AC-10** `[Logic · BLOCKING · Phase B1]` Rule 6, F3, `AC-B07` (Unknown Realm Fail-Closed Guard). **GIVEN** a condition `{"type": "realm", "realm": "nonexistent_realm"}` where `gd.realm_index("nonexistent_realm") == -1`, **WHEN** `book.met(s, cond)` runs on a `realm_index == 0` player, **THEN** it returns `false` (never auto-awarding).
- **AC-AC-11** `[Integration · BLOCKING · Phase B1]` Rule 2, `AC-B06`, `AC-B08`, `AC-DBG-T06` (`--set` Cheat Flag, Validated `debug`/`buildgen`, & Terminal Parity). **GIVEN** `TerminalMain` / `TerminalApp`: (a) launched with `--set cultivation_realms.breakthrough.chance_min=0.95`; (b) a clean Fated session running bare `debug`, `debug templates`, `debug nope`, `debug item named bad_id`, and `buildgen bad_arch`; (c) running `achievements` / `thanhtuu` at the start menu with `session == null`; and (d) an active session with `death_reloaded == true` or `tribulation_enabled == false`, **THEN** (a) marks every created/loaded session `cheated == true` (`0` achievements earned), (b) leaves `session.cheated == false`, (c) prints profile progress cleanly without `"No life in progress"`, and (d) `TerminalViews.achievements()` displays earned `age`, `[One Life]`/`[Tribulation]` tags, and explicit yellow warnings for `death_reloaded` and `tribulation_enabled == false`.
- **AC-AC-12** `[Integration · BLOCKING · Phase B1]` Rule 2 (`cheated` Persistence Across Continue Succession). **GIVEN** a Continue-mode Fated playthrough where `session.cheated` becomes `true` in Life 1, **WHEN** the player dies and succeeds via `succeed_heir()` or `succeed_rebirth()` into Life 2 and reaches Foundation Establishment, **THEN** `session.cheated` remains `true` in Life 2 and `achievements.check()` returns `[]`.
- **AC-AC-13** `[Integration · BLOCKING · Phase B2]` Rule 5, F2, `AC-B05`, Q2b (Continue-Heir Anti-Exploit Gate). **GIVEN** a Continue-mode death where the player succeeds via `succeed_heir()` into a Nascent Soul (`r = 3`) NPC heir who already holds `dan_dao = 6`, `luyen_khi = 3`, a level-5 home array, `1` beast, `2` variant roots, `105` Đạo Đồ nodes, and age `310.0`, **WHEN** `succeed_heir()` finishes and `achievements.check()` runs on Turn 0, **THEN** `0` achievements pop (`newly_earned_achievements == []`); **AND WHEN** that player-controlled heir later trains `luyen_khi` from `3 → 5`, tames a new beast (`player_milestones.beasts = true`), or breaks through to Deity Transformation (`r = 4 > 3`, `breakthrough_ages[4]` recorded), **THEN** `luyen_khi_su`, `ngu_thu`, and `hoa_than` each unlock cleanly.
- **AC-AC-14** `[Logic · BLOCKING · Phase B2]` Rule 6, F3, `AC-B09`, Q2d (`tan_tu_ket_dan` & `tran_dao` Clarified Semantics). **GIVEN** (a) a `tan_tu` origin player who calls `join_sect()`, later calls `leave_sect(false)` (`sect_id == ""`), and reaches Core Formation (`ket_dan`), (b) a sectless Continue heir (`sect_id == ""`, `ever_joined_sect == false`, `start_realm_this_life = 1`) who reaches Core Formation without joining a sect, and (c) a player with `c.formations == {}` and `c.known_diagrams == [{"id": "bat_quai_tran", "level": 5}]` (plus a second player with `c.formations == {"tu_linh": 5}` and `known_diagrams == []`), **WHEN** `met()` evaluates, **THEN** (a) fails `tan_tu_ket_dan` (`ever_joined_sect == true`), (b) earns `tan_tu_ket_dan`, and both players in (c) earn `tran_dao`.
- **AC-AC-15** `[Config/Data · BLOCKING · Phase B2]` Rule 1 & Roster, `AC-B09` (Catalogue Integrity & 18-ID Backward Compatibility). **GIVEN** `assets/data/meta_achievements.json`, **THEN** it contains `40` achievements across the `6` canonical categories (`11 / 11 / 4 / 6 / 4 / 4`), preserves all `18` legacy IDs verbatim, has unique IDs, every `realm` condition references a valid `GameData.realm_index(id) >= 0`, every `skill` references a valid craft skill ID, `_doc` matches the live condition schema (no stale `event {type}` typo), and **zero** entries contain any stat/item/karma reward field.
- **AC-AC-16** `[Logic · BLOCKING · Phase B2]` Rule 7, F3 (`ngu_can_hoa_than` Cross-Life 5-Root-Tier Mastery & `song_di_can` / `di_linh_can`). **GIVEN** an `AchievementStore` across `5` separate Fated uncheated lives (mix of One Life and Continue) reaching player-earned `hoa_than` with `base_count` `1`, `2`, `3`, `4`, and `5` respectively (plus a `tu_dinh` life reaching `hoa_than` with tier `5` tested first), **THEN** the `tu_dinh` life adds nothing to `store.meta.hoa_than_root_tiers`, the first `4` eligible lives record `[1, 2, 3, 4]` without unlocking `ngu_can_hoa_than`, and the 5th eligible life records `[1, 2, 3, 4, 5]` and unlocks `ngu_can_hoa_than`; **AND GIVEN** a player owning `2` then `3` variant roots, **THEN** `2` unlocks `song_di_can` only and `3` unlocks `di_linh_can`.
- **AC-AC-17** `[Integration · BLOCKING · Phase B2]` Rule 6, F3 (Expanded System Milestone Conditions). **GIVEN** eligible Fated sessions performing each milestone while player-controlled: (a) Đạo Đồ keystone (`khai_mo_dao_an`), Chaos-land Dao mark (`pha_cua_hon_don`), `100` nodes (`bach_van_dao_do`), full artifact set (`bo_phap_bao_hoan_chinh`); (b) Natal Treasure (`ban_menh_phap_bao`), Tier-4 refine (`than_bao_xuat_lo`), *Phù Bảo* seal (`phu_bao_phong_an`), insect colony (`linh_trung_dan`), Blood-Soul Natal Beast (`huyet_khe_ban_menh`), Grade-5 Cave Abode (`thien_phu_ngu_giai`); (c) cross-realm win (`vuot_cap_chien_thang`), rated *Vấn Đỉnh Bảng* Top 10 (`van_dinh_thap_cuong`) & `#1` (`van_dinh_de_nhat`, verifying `PROVISIONAL` and `ratings_on() == false` return `false`); (d) Sect Head / founded sect (`tong_chu_chi_vi`), Auction win (`dau_gia_doat_bao`), Legendary Quest (`truyen_thuyet_ky_duyen`), Continue generation `>= 3` (`ke_thua_tam_dai`), Dao Companion/disciple bond (`hong_tran_huu_ban`), **THEN** each unlocks its exact badge once and records it in `AchievementStore`.
- **AC-AC-18** `[Logic · BLOCKING · Phase B1]` Rule 8, F5 (`GameQuery.achievements_view()` Read-Only & Orphan-ID Bounds). **GIVEN** a `GameSession` with `store.earned` holding `3` valid IDs + `2` unknown legacy/modded IDs, **WHEN** `GameQuery.achievements_view(session)` runs, **THEN** `session.to_dict()` and `rng.state` are identical before and after (`ADR-0006` Decision 1), `total == 40`, `earned_count == 3`, `pct == 7.5`, category totals sum to `40` and earned counts sum to `3`, `eligibility` reports exact booleans and human reasons, and the `2` unknown IDs remain preserved in `store.earned` on subsequent `save()`.
- **AC-AC-19** `[Logic · BLOCKING · Phase B3]` Rule 10 (`CodexWindow` 11th Tab Zero-Karma Invariant). **GIVEN** a Continue-mode Fated life that unlocks `5` achievements and `0` Codex knowledge entries before dying, **WHEN** `KarmicRules.karma_earned()` runs at death, **THEN** `k_new_this_life == 0` and achievements add **`0`** Karma (`counts_for_karma == false` on the 11th *Thiên Thư* tab).
- **AC-AC-20** `[UI · BLOCKING · Phase B3]` Rule 10 (`CodexWindow` 11th Tab, HUD Unlock Toast, Season Summary Echo, & Startup Quarantine Banner). **GIVEN** Game UI (`MapScreen`) at `1280×720` with (a) a newly earned achievement triggering from `session.run()`, (b) `CodexWindow` opened (hotkey `X`) on the 11th *Achievements (Thành Tựu)* tab showing both earned and locked badges across categories, an active eligibility warning ribbon, and `ngu_can_hoa_than` tier pips, and (c) a corrupt temp `--achievements-file` quarantined at startup, **WHEN** rendered and captured, **THEN** (a) a bottom-centre unlock toast (`★ Thành tựu: ...`) displays above Z4 and echoes inside Season Summary `"This season"`, (b) the 11th *Thiên Thư* tab renders cleanly with zero clipping and `Ctrl+F` search filtering, and (c) the startup quarantine notice displays in a non-auto-dismissing banner (`AC-SL-25b`). Retained screenshots: `production/qa/evidence/achievements-codex-tab.png`, `production/qa/evidence/achievements-hud-toast.png`, `production/qa/evidence/achievements-quarantine-banner.png`.

## Open Questions & Follow-Up Work

| # | Item | Owner | Target Resolution |
|---|---|---|---|
| 1 | **UX Spec `design/ux/codex-achievements-book.md`:** Author the dedicated UX specification for the 11th *Achievements (Thành Tựu)* tab inside `CodexWindow` (hotkey `X`), category headers, `[One Life]`/`[Tribulation]` ribbons, active-life eligibility status banner, `ngu_can_hoa_than` 5-tier progress pips, HUD unlock toast styling (`hud.md:263, 731`), non-auto-dismissing startup quarantine banner (`AC-SL-25b`), and `1280×720` compact/NVDA accessibility rules before Phase B3 implementation. | `ux-designer`, `ui-programmer` | Phase B3 pre-implementation |
| 2 | **Sibling Phase B Milestone Hook Staging:** Five of the `40` badges (`linh_trung_dan` & `huyet_khe_ban_menh` [`#19`], `phu_bao_phong_an` [`#18`], `than_bao_xuat_lo` [`#16`], `dau_gia_doat_bao` [`#20`]) depend on Phase B gameplay features whose GDDs are approved but not yet coded. Wire each milestone flag (`player_milestones[id] = true`) inside its owning system's Phase B implementation PR (the catalogue entries stay inert `false` with zero errors until those hooks land). | `gameplay-programmer` | Owning systems' Phase B PRs (`#16`, `#18`, `#19`, `#20`) |
| 3 | **Group-2 Cross-GDD Back-Link Sweep & Quick-Spec Retirement:** Apply the `7` back-link updates listed under *Dependencies → Group-2 Cross-GDD Back-Links Owed* (updating `save-load.md`, `codex-karmic-carryover.md`, `debug-terminal.md`, `world-database.md`, `canh-gioi.md`, `linh-can.md`, `regional-economy-trade.md`, `time-and-turn.md`, `design/ux/hud.md`, and marking `design/builds/by-root/missing-pieces.md:151` Rejected), and stamp `design/quick-specs/phu-luc-linh-thu-thanh-tuu.md` as fully superseded across all four sections. | `game-designer` | Continuity / holistic `/review-all-gdds` pass |
| 4 | **Steam / Epic Platform Achievement Bridge (Deferred to Release):** Keep `AchievementStore` (`user://achievements.json`) strictly engine-local and offline for Alpha/Beta; if Steamworks / Epic Achievements are added for Full Vision (`#38`/Release), map the `40` stable snake_case IDs 1:1 in a thin platform-sync adapter subscribed to `AchievementStore.earn()` without touching gameplay rules. | `release-manager`, `lead-programmer` | Full Vision / Release |
