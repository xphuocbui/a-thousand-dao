# Final Adversarial Review Council — *Ten Thousand Daos* (`Vạn Đạo Trường Sinh`)

**Date:** 2026-12-11
**Scope:** Full uncommitted polish changeset (`git diff HEAD`: 158 modified + 26 new files)
**Protocol:** Clean-room 4-seat Technical vs. Game-Understanding Adversarial Review Council (zero prior-thread bias, independent Round 1 audits `#101`–`#104`, live cross-examination `#105`–`#108`)

- **Technical Bench:** `@tech-systems-architect` (Engine, C++17/WASM/Python/GDScript Parity, World Sim, Save/CI/Release), `@tech-ui-qa-engineer` (UI State Machines, Audio/VFX Lifecycle, Input Routing, Runtime QA)
- **Game-Understanding Bench:** `@game-xianxia-designer` (Xianxia Systems, Buildcraft, Economy, World Feel), `@game-player-advocate` (First-10-Min & 50-Hour UX, Hán-Việt Immersion, Sensory Payoff, Accessibility & Synthesizer)

---

## Council Verdict: **`BLOCK — MUST FIX`**

> **4-Seat Alignment:** `@tech-ui-qa-engineer` and `@game-player-advocate` vote **`BLOCK — MUST FIX`**; `@tech-systems-architect` and `@game-xianxia-designer` vote **`FIX SMALL ITEMS THEN SHIP` (explicitly blocked on the P0 CI failure + converged P1 list)**. All 4 seats are **unanimous** on two points:
> 1. **Do not commit/ship as-is:** CI is red on a P0 build-scoring gate, and 12 surgical P1 bugs affect 4K readability, player inventory safety, build/planner parity, combat climax feel, auction safety, and Vietnamese localization.
> 2. **Zero architectural redesigns needed:** Every confirmed blocker is a small, localized fix. Once the 1 P0 + 12 P1 items below are patched and CI is green, this changeset is ready to ship.

---

## Verified Airtight Subsystems (Clean-Room Pass)

Both benches independently verified the following areas as ship-ready with zero defects:

- **Core Simulation, Parity Tooling & CI Linters:** C++17 `FightCore` DLLs rebuilt post-edit; `test_engine.py`, `parity_export.py --check --quick`, `export_combat_library.py --check`, `check_event_hooks.py` (15 hooks / 0 orphan), `check_world_flags.py` (1,266 refs / 0 err), `lint_strings.py` (0 violations), and `verify_site.py` (34/34) all PASS.
- **ADR-0006 Boundary & Save Safety:** Zero direct `WorldDB`/state mutations in `src/ui/` diffs. `SaveStore` (`src/core/save/save_store.gd:10-21,62-135`) split 64 MiB compressed / 256 MiB decompressed caps + 128 MiB write warning + gzip/plain backward compatibility are clean.
- **Audio & Boot Foundation:** `default_bus_layout.tres` `AudioEffectHardLimiter` + SFX compressor, all 58 `CombatSfxMixer` stems on disk, `AudioCueRouter` O(1) Dict binder + LRU cap, `MusicDirector` priority-tie stickiness + silence-gap re-roll across 23 peaceful map tracks, cold-boot deferred splash, `Alt+F4` autosave re-entrancy guard (`src/ui/greybox/map_screen.gd:8586-8602`), and `Loc` `zh_CN` per-entry dialogue merge are solid.
- **First-10-Minute Onboarding & Hán-Việt Immersion:** Zero dev jargon (`W1`–`W12`, `FP-`, `SJ-`, `buildgen`, `--set`) in `en.po` / `vi.po`; 100% pure Hán-Việt across 2,536 `vi` item/art/hook names (zero English leaks); `Continue` default + rolled `Linh Căn`/`Thiên Phú` strip + Birth Chronicle preservation + `F1` Wiki suspend/restore + Tribulation `step_mode` → `after_the_tribulation_rain` calm transition + `FirstSteps` Practice Fight safely picking the lowest-realm local NPC; 10 Way rewrites honor `no-environment-conditions`, 8 lore relics honestly marked `lore_only`, 50/50 diagrams & 32/32 side-trees complete.

---

## Confirmed Must-Fix Items (1 P0 + 12 P1)

### P0 — Hard CI Ship Blocker

#### 1. CI Red: `test_v3_build_scoring.py` Fails 2/33 Tests (Zero-Trap Gate Regression)
- **Location:** `tests/unit/tools/test_v3_build_scoring.py:454,534` (run in `.github/workflows/tests.yml:128`)
- **Owner / Domain:** Buildcraft Data & Combat Sim (`tools/design/combat_sim/`, `assets/data/`)
- **Why Both Benches Agree:**
  - *Technical:* Blocks CI merge/release gate outright.
  - *Game:* Two authored builds regressed (`co_ky_am`: `high/HONEST` → `partial/UNDERSTATURED`, craft `7.78`, syn `8.43`; `uy_thanh_diem`: regressed to `trap/UNDERSTATURED`, craft `7.44`, syn `10.0`), breaking the `n=502` zero-trap guarantee that backs `builds-are-the-game`.
- **Concrete Fix:** Diagnose the stat/tag/item delta that dropped `co_ky_am` and `uy_thanh_diem` under the threshold (coordinate with P1 #9 weapon tag fix), restore both to honest passing scores, and verify `python -I -m pytest tests/unit/tools/test_v3_build_scoring.py` passes 33/33.

---

### P1 — Confirmed Must-Fix Before Ship

#### 2. HiDPI `2×` Breaks `StyleBoxTexture` Type Guards → Untinted White-on-Bone Rarity Ribbons
- **Location:** `src/ui/theme/rosewood_theme.gd:490` (`rarity_ribbon_stylebox`), `src/ui/theme/illustrated.gd:269`, `src/ui/windows/window_host.gd:88`, `src/ui/greybox/map_screen.gd:839-862` (`_apply_scale`)
- **Owner / Domain:** UI Theme & Scaling (`src/ui/theme/`, `src/ui/greybox/`)
- **Why Both Benches Agree:**
  - *Technical:* `HiDpiNineSliceStyleBox` extends `StyleBox` (not `StyleBoxTexture`), so `is StyleBoxTexture` evaluates `false` whenever `scale_factor >= 1.5` (4K monitors or 1440p at 150% UI scale). Both `2×` masters (`rarity_ribbon_mask.png`, `header_ribbon_wood.png`) exist on disk, so live 4K users hit this path immediately. Additionally, `_apply_scale()` never rebuilds `RosewoodTheme` when `ui_scale` crosses `1.5×` live.
  - *Game:* Every rarity ribbon drops its `modulate_color` tint and renders untinted white behind bone `#F5ECD6` text — completely illegible on high-DPI displays.
- **Concrete Fix:** Accept `sb is StyleBoxTexture or sb is UiThemeAssets.HiDpiNineSliceStyleBox` (matching `rosewood_theme.gd:745`) in all three call sites to apply `modulate_color` and `content_margin_*`, and rebuild/reapply the theme when `UiScale` crosses the `1.5×` HiDPI threshold.

#### 3. Safe T1 Surplus Bulk-Sell Liquidates Combat Belt Pills & Refining Materials
- **Location:** `src/ui/windows/market_window.gd:2078-2170` (`collect_common_t1_surplus`, `EXCLUDED_KINDS` at `:2092`), `src/gameplay/session/query_market.gd:366-386`
- **Owner / Domain:** Economy / Market UI (`src/ui/windows/market_window.gd`, `src/gameplay/session/query_market.gd`)
- **Why Both Benches Agree:**
  - *Technical:* `EXCLUDED_KINDS` omits `"pill"` and `"material"`, and `query_market.gd:366-386` never marks armed Combat Belt pills as reserved/kept.
  - *Game:* One click on `"Sell common T1 surplus"` wipes ordinary T1 combat pills (`hoi_xuan_dan`, `tu_khi_dan`, `thanh_doc_dan`, `tinh_tam_dan` — including the player's armed Combat Belt pill!) and T1 refining materials, directly contradicting the reassuring tooltip (`en.po:16400`).
- **Concrete Fix:** Add `"pill"` and `"material"` to `EXCLUDED_KINDS` in `market_window.gd:2092` (and mark armed Combat Belt pills in `query_market.gd`), plus add a unit test verifying T1 combat pills and refining materials are preserved.

#### 4. 348-Item Side-Tree Parity Divergence Between Godot & Web Planner
- **Location:** `site/planner/engine.js:331-338` vs. `src/gameplay/dao_do/side_tree.gd:89-99`
- **Owner / Domain:** Compendium Web Planner (`site/planner/engine.js`)
- **Why Both Benches Agree:**
  - *Technical:* Godot resolves `item_base_templates` (`item_blade`/`item_defence`) *before* `item_family_templates`; the Web Planner checks `itemFamilyTemplates` first, causing **348/743 named items** (e.g., `blade-edge-hiding-robe`, `body-bone-cleaver`, `bt-fisher-sword`) to map to the wrong Side-Tree.
  - *Game:* Players theorycrafting builds in the Compendium get a different tree than what Godot gives in-game, violating `builds-are-the-game` trust.
- **Concrete Fix:** Reorder the lookup in `site/planner/engine.js:331-338` to match `side_tree.gd:89-99` (`itemBaseTemplates` first, then `itemFamilyTemplates`) and re-run `verify_site.py`.

#### 5. `free_slots_min_cd` Engine Parity Gap (Godot vs. Python Sim & Web Planner)
- **Location:** `src/gameplay/combat/fight/build_file_compiler.gd:1059,1425-1450`, `src/gameplay/combat/fight/fighter_compiler.gd:251` vs. `tools/design/combat_sim/fight.py`, `tools/site/export_planner.py`, `site/planner/engine.js`
- **Owner / Domain:** Combat Sim & Web Planner Parity (`tools/design/combat_sim/`, `tools/site/`, `site/planner/`)
- **Why Both Benches Agree:**
  - *Technical:* Godot enforces `free_slots_min_cd` (e.g., *Hundred Weapons Answer* `>= 10 s` cooldown gate), while Python `fight.py` and Web Planner ignore it — accepting illegal builds that Godot rejects.
  - *Game:* Breaks build-planner honesty and combat-sim parity for one of the flagship `free_slots` Way nodes.
- **Concrete Fix:** Export `free_slots_min_cd` in `export_planner.py` and enforce the same minimum-cooldown filter in `tools/design/combat_sim/fight.py` and `site/planner/engine.js`.

#### 6. Closed-Door Retreat Pills Mutate `turn` Before Confirm & Drift Across Seasons
- **Location:** `src/ui/greybox/map_screen.gd:4515,4604-4608,12232,12252-12281`
- **Owner / Domain:** Turn / Focus UI (`src/ui/greybox/map_screen.gd`)
- **Why Both Benches Agree:**
  - *Technical:* Clicking duration/`To Bottleneck` pills mutates `turn.closed_door_years` and `_closed_door_until_bottleneck` immediately; Cancel/`Esc` (`:4604-4608`) never reverts them. On subsequent seasons, `_open_comparison` (`:4515`) reuses the stale `turn.closed_door_years` while `_attach_closed_door_duration_picker` (`:12232`) recomputes `bn_years`, producing a mismatched `"To Bottleneck"` title with no active pill.
  - *Game:* Inspecting a 25y/50y retreat and cancelling silently corrupts the player's next retreat duration and misleads them about how many years of lifespan (`thọ nguyên`) they will spend.
- **Concrete Fix:** Hold pill selection in modal-local draft state (`_draft_closed_door_years`, `_draft_until_bottleneck`), commit to `turn` only in `_on_comparison_confirmed()`, and recompute `bn_years` before building the Closed-Door card in `_open_comparison()`.

#### 7. Window / Full-Screen Exit-Fade (`0.10 s`) Input & `F1` Suspend Races
- **Location:** `src/ui/windows/window_host.gd:426,487`, `src/ui/windows/full_screen_host.gd:660,671`, `src/ui/greybox/map_screen.gd:5322,8537`
- **Owner / Domain:** Window Hosts & MapScreen Navigation (`src/ui/windows/`, `src/ui/greybox/`)
- **Why Both Benches Agree:**
  - *Technical:* (a) `window_host.gd:487` omits `or _exiting`, so mouse XButton1/2 or `Alt+Left/Right` mid-fade runs `_step()` without `_stop_exit_fade()`, then `_finish_exit_fade()` hides the stepped window; (b) `mouse_filter = MOUSE_FILTER_IGNORE` on host containers does not stop clicks on `MOUSE_FILTER_STOP` child `Button`s mid-fade; (c) when `F1` suspends `_full` (`map_screen.gd:8537`) and a non-Wiki window opens (`:5322`), `FullScreenHost.close_screen()` (`:660`) returns early because `not visible`, skipping `closed` and leaving `_full._current` stale.
  - *Game:* Fast keyboard/mouse players experience phantom hidden windows, accidental double-clicks during fades, or stuck workshop state after checking Wiki (`F1`).
- **Concrete Fix:** Guard `window_host.gd:487` with `or _exiting` (and call `_stop_exit_fade()` in `_step()`); block input to fading children (e.g., transparent click-through or disable interaction / guard action emit while `_exiting`); allow `FullScreenHost.close_screen()` to clear a suspended `_current` even when `not visible`.

#### 8. Fight KO `0.85 s` Climax Cut Short by `Enter` / `Esc` + Audio Sting Collision
- **Location:** `src/ui/fight/fight_screen.gd:2459,2781-2793,2821`
- **Owner / Domain:** Combat Presentation (`src/ui/fight/fight_screen.gd`)
- **Why Both Benches Agree:**
  - *Technical:* During the `0.85 s` post-KO hold (`is_verdict_pending()`), `ended()` is already `true`, so pressing `Enter` (`:2786`) or `Esc` (`:2821`) invokes `close_screen()`, which triggers the emergency `_emit_verdict_shown_once()` (`:2459`) on the exact same frame as `window_close`.
  - *Game:* Dismisses the fight screen before the player ever sees the verdict banner and recreates the `combat_win`/`window_close` audio collision that FP-06 was explicitly designed to eliminate.
- **Concrete Fix:** In `_input()` for both `KEY_ENTER`/`KEY_KP_ENTER` and `KEY_ESCAPE`, when `is_verdict_pending()` is true, call `_cancel_verdict_delay(); _render_result_overlay()` and consume the input so the first press reveals the verdict cleanly and a second press closes the screen.

#### 9. New Named Bow `metal-ridge-piercer-bow` Tag Mismatch Breaks Self-Synergy
- **Location:** `assets/data/items_named.json` (`metal-ridge-piercer-bow`), `assets/data/combat_library.json` (`through-the-mountain`)
- **Owner / Domain:** Item & Combat Library Data (`assets/data/`, `tools/design/combat_sim/export_combat_library.py`)
- **Why Both Benches Agree:**
  - *Technical:* Confirmed by both benches: `metal-ridge-piercer-bow` (`base: cung`) grants `+19% attack_pct` scoped to `["bow"]`, while its own signature art `through-the-mountain` is tagged `["metal", "sword", "heavy", "pierce"]` — `"sword"` instead of `"bow"`. (The other 3 new weapons — `fire-cinnabar-flame-lance`, `earth-quarry-maul-hammer`, `metal-sunder-anvil-hammer` — already self-buff via `fire`/`physical`, though adding `"spear"`/`"hammer"` tags is clean hygiene.)
  - *Game:* A Grade-3 named bow's primary stat literally fails to buff its own signature art.
- **Concrete Fix:** Change `"sword"` → `"bow"` on `through-the-mountain` (and add `"spear"`/`"hammer"` hygiene tags to the other 3 weapon arts if consistent with build scoring), sync `items_named.json` + `combat_library.json`, and re-run `export_combat_library.py --check` + `test_v3_build_scoring.py`.

#### 10. Multi-Pill Combat Belt Fight Prep Hardcodes `"max 1"` & Slot 2..N `soul_shield_pct` Mismatch
- **Location:** `src/ui/fight/fight_screen.gd:1859-1925` (`_prep_belt_pill`), `src/gameplay/combat/fight/fighter_compiler.gd:666-740`
- **Owner / Domain:** Combat Belt UI & Compiler (`src/ui/fight/`, `src/gameplay/combat/fight/`)
- **Why Both Benches Agree:**
  - *Technical:* Backend `compile_combat_belt_pills` already supports multi-slot arrays with zero C++ churn, but `fight_screen.gd:1859` hardcodes a single toggle (`"max 1"`). Additionally, `fighter_compiler.gd` handles `soul_shield_pct` differently on slots 2..N (stat mod) vs. slot 0 (`soul_bar_share` restore).
  - *Game:* Cultivators investing in *Nine Furnaces* / *Pill Belt* / *Thrown Pill* (2–4 belt slots) are forced to silently clone one pill instead of mixing Heal/Qi/Cleanse pills, and get inconsistent Soul Shield recovery across slots.
- **Concrete Fix:** Update Fight Prep (`fight_screen.gd:1859-1925`) to allow bounded multi-toggle selection up to `combat_belt_slot_cap` (no drag/reorder UI needed), and unify `soul_shield_pct` compilation between slot 0 and slots 2..N in `fighter_compiler.gd`. *(Per Technical Bench ruling, keep `EV_PILL_BURNED` pill-smoke-only; see Debate Ledger.)*

#### 11. Auction House `Skip to Starred` Auto-Passes After Manual Bid
- **Location:** `src/ui/windows/auction_house.gd:341-346,379,1093`
- **Owner / Domain:** Auction UI (`src/ui/windows/auction_house.gd`)
- **Why Both Benches Agree:**
  - *Technical:* Placing a manual Bid does not clear `_skipping_to_starred`, so the very next `on_step_result` tick auto-passes the lot the player just bid on. Also `Skip to Starred` stays enabled when already on a starred lot (no-op double rebuild).
  - *Game:* At a once-per-decade Đấu Giá Hội, losing a watched treasure because the skip state machine auto-passed your active bid is devastating.
- **Concrete Fix:** Clear `_skipping_to_starred = false` on any manual Bid / Pass / interaction, and disable `Skip to Starred` when the current lot is already starred or no upcoming starred lot exists.

#### 12. Raw English `call_favour` Buttons Leaking Into Vietnamese UI
- **Location:** `src/ui/windows/character_window.gd:1930-1973` (specifically `:1938,1948-1955,1973`), `assets/l10n/ui/en.po`, `assets/l10n/ui/vi.po`
- **Owner / Domain:** Localization & Character UI (`src/ui/windows/character_window.gd`, `assets/l10n/ui/`)
- **Why Both Benches Agree:**
  - *Technical:* Option labels in the new `call_favour` picker are hardcoded English strings absent from `vi.po`.
  - *Game:* Breaks full Vietnamese immersion in one of the centerpiece new relationship features (`Đòi ân tình`).
- **Concrete Fix:** Wrap all `call_favour` picker labels/tooltips in `_t("ui.char.call_favour.*")`, add matching EN + Hán-Việt VI entries to `en.po` / `vi.po`, and re-run `lint_strings.py`.

#### 13. Compendium `CB` (Colourblind) Toggle Dead Live on Đạo Đồ & Places Pages
- **Location:** `site/dao-do/index.html:2561,4505,5096`, `site/places/index.html:2786,4434`
- **Owner / Domain:** Compendium Web (`site/`)
- **Why Both Benches Agree:**
  - *Technical:* Both pages color elements via `S.elementColor()` (which swaps Wood/Fire/Blood under `red_green`), yet neither subscribes to `S.onCbChange(...)` (unlike `site/characters/index.html` and `site/codex/index.html`).
  - *Game:* Clicking the global `CB` button in the nav bar lights it ON (`Red-Green ON`) while the 7,276-node Đạo Đồ canvas and spirit-vein bars remain stuck in default red/green until manual page refresh.
- **Concrete Fix:** Add `if (typeof S.onCbChange === "function") S.onCbChange(() => render...())` right beside `S.onThemeChange` in both `site/dao-do/index.html` and `site/places/index.html` (4 lines total) and re-run `verify_site.py`.

*(Pre-tag Release Hygiene Note — 2-line ship check: update `export_presets.cfg` and `tools/build/export_presets.template.cfg` from `0.9.0.0` to `1.0.0.0` to match `docs/architecture/save-compatibility-1.0.md`, and add `test_package_windows_release.py` to `.github/workflows/tests.yml`.)*

---

## Optional Post-Ship / Nice-to-Have (P2)

1. **Optimistic Non-Combat Celebration VFX (`beasts_window.gd:2538-2544`, `abode_screen.gd:1749,1851`):** Move harvest/hatch/evolution celebration bursts to post-commit view diffing (like `dao_do_screen.gd:557`) so a refused action never plays gold lotus over a refusal banner.
2. **Colourblind Helpers on New Secondary Badges (`map_screen.gd:11138,11140`, `game_menu.gd:1206,1590`):** Swap hardcoded `#88D4A2`/`#4E7D5E` (`FirstStepsCard`) and `Illustrated.CINNABAR` (`NewOriginTag_tan_tu`, `OneLifeLoadWarning`) to `RosewoodTheme.semantic_*` helpers.
3. **Music Crossfade Completion Ease (`music_director.gd:684`):** If `Esc` is toggled mid-crossfade, ease `_player.volume_db` into `_pause_duck_db` over `0.15 s` at `_on_crossfade_complete()` instead of stepping directly.
4. **Fight Log Background Hotkeys (`fight_screen.gd:2765-2816`):** Block `S`, `.`/`,`, and `1`–`4` playback keys while `_log_open` is true.
5. **Alchemy Batch Button Clamp (`abode_screen.gd:268`):** Clamp `×3`/`×5` batch button labels/counts to `max_brews`.
6. **WASM Bundle Size (`site/assets/wasm/fight_core.wasm`):** Investigate why the 15-line C++ diff doubled the `.wasm` from `489 KB` → `1,038 KB` (check `-Os` / `wasm-opt` flags).
7. **World Sim Determinism & Cache Hardening:** Persist `_wild_beasts_dirty` and mix world seed into `brng.seed` (`world_ticker_demographics.gd:38,159,560,587`); guard `sect`/`place`/`region` sub-caches with `is_same(ppl_tbl_ref)` (`cast_life_engine.gd:271-295`).
8. **Xianxia Narrative / Pacing Polish:** Wire `reached_pinnacle` (`cultivation_rules.gd:149`) for immediate Lv 110 `Hóa Thần` celebration instead of `0.25`-chance seasonal delay; adjust `call_favour` spared-enemy clan ripple (`interaction_service.gd:726-727`) from `+6` to neutral/negative face dynamics; optionally revisit `EV_PILL_BURNED` / Alchemist belt synergy in a future combat-sim pass.
9. **New Game Default Origin (`game_menu.gd:280-283`):** User/designer call — currently stays `tan_tu` per `weak-start-intended.md` (with explicit red `"Hardest · Rogue underdog"` tag).

---

## Tech vs. Game Adversarial Debate Ledger

### Where Technical Bench Overruled Game Bench
1. **`MusicDirector` Pause-Duck vs. Crossfade (`music_director.gd:131-147,655,684`):**
   - *Game Bench (`#101`) claimed:* Pressing `Esc` during a `2.2 s` crossfade spawns `_pause_duck_tween` concurrently with `_fade_tween`, slamming `-40 dB → -4 dB` in `0.25 s` (P1).
   - *Technical Bench (`#107`) proved:* Line `655` sets `_fading_out = true` during crossfades and line `138` guards `if _fading_out or _player == null or not _is_playing(): return` — the two tweens never fight. **Ruling:** Downgraded to **P2** (minor step at `_on_crossfade_complete()` line `684`).
2. **Wiring `EV_PILL_BURNED` on Combat Belt Pills (`effect_runner.hpp:2777-2801`):**
   - *Game Bench (`#103`/`#106`) pushed:* Belt pills should fire `EV_PILL_BURNED` so 19 Alchemist effects don't stay stranded (P1).
   - *Technical Bench (`#108`) proved:* `EV_PILL_BURNED` requires pill-smoke fields (`pill_smoke_el`, `pill_grade`, `success`), forcing a C++/DLL/WASM/Python rebuild, risking `t18_pill_smoke_exact` parity, and letting Alchemist synergies free-proc off cheap heal pills. **Ruling:** Keep `EV_PILL_BURNED` pill-smoke-only (**P2**).
3. **Keeping `tan_tu` as Default New-Game Origin (`game_menu.gd:280-283`):**
   - *Game Bench (`#101`/`#106`) floated:* Flip default origin to `tong_mon` ("Guided") to match the new `Continue` ("Recommended") default.
   - *Technical Bench (`#107`/`#108`) + `@game-player-advocate` (`#105`) overruled:* `Continue` default already removes the permadeath trap, `tan_tu` now carries an explicit `"Hardest · Rogue underdog"` tag, and flipping defaults contradicts `weak-start-intended.md` and churns New Game tests. **Ruling:** Keep `tan_tu` default (**P2** user call only).

### Where Game Bench Overruled Technical Bench
1. **`MarketWindow` T1 Surplus Bulk-Sell Filter (`market_window.gd:2092-2170`, `query_market.gd:366-386`):**
   - *Technical Bench (`#104`) initially called:* "`MarketWindow` T1 surplus guards... are sound" (because queue termination and unit tests passed).
   - *Game Bench (`#103`/`#105`/`#106`) proved:* `EXCLUDED_KINDS` omits `"pill"` and `"material"` and armed Combat Belt pills aren't reserved — one click wipes a player's fight belt and refining mats while the tooltip promises essentials are protected. **Ruling:** Technical Bench conceded (`#107`/`#108`) → **Confirmed P1**.
2. **Elevating `call_favour` Raw English & Auction `Skip to Starred` Bid Auto-Pass (`character_window.gd:1938-1973`, `auction_house.gd:1093`):**
   - *Technical Bench (`#104`) filed both as:* P2 edge cases.
   - *Game Bench (`#105`) pushed back:* Raw English buttons inside a Vietnamese playthrough break L10n parity, and auto-passing a lot right after a manual Bid costs a once-per-decade auction treasure. **Ruling:** Technical Bench endorsed (`#108`) → **Both elevated to P1**.
3. **New Named Weapon Tag Mismatch Scope (`items_named.json` / `combat_library.json`):**
   - *Game Bench (`#103`) flagged:* 4 new named weapons with missing weapon-class tags on signature arts as P1.
   - *Technical Bench (`#108`) narrowed with proof:* `metal-ridge-piercer-bow` (`through-the-mountain` tagged `"sword"` instead of `"bow"`) genuinely breaks its `+19% attack_pct [bow]` stat (**Confirmed P1**); the other 3 already self-buff via `fire`/`physical` (rolled into the same data patch as clean hygiene).

### Where Both Benches Converged on a Sharper Compromise
1. **Fight KO `0.85 s` Hold Key Handling (`fight_screen.gd:2781-2793,2821`):** Game Bench caught `Enter` cutting the KO hold (`#101`); Technical Bench checked adjacent handlers and caught `Esc` (`:2821`) doing the exact same thing (`#107`). Converged fix: **both `Enter` and `Esc`** reveal the verdict on first press during `is_verdict_pending()`, closing only on second press.
2. **Multi-Pill Combat Belt Scope (`fight_screen.gd:1859-1925`, `fighter_compiler.gd:666-740`):** Technical Bench rejected C++ `EV_PILL_BURNED` churn and over-engineered drag/reorder UI, while conceding the Fight Prep `"max 1"` cap and `soul_shield_pct` mismatch. Converged **P1**: bounded multi-toggle up to `combat_belt_slot_cap` in GDScript + unified `soul_shield_pct`, zero C++ rebuilds.
3. **Release Hygiene vs. Perf Scope (`export_presets*`, `fight_core.wasm`, `_idx_cache`):** Both benches agreed not to block ship on WASM size (`+550 KB`) or `_idx_cache` (both **P2**), while aligning `export_presets*.cfg` from `0.9.0.0` → `1.0.0.0` before tagging 1.0.
