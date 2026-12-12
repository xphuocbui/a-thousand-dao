# Final Review Round 2 — Clean-Room Technical vs. Game-Understanding Audit

- **Date:** 2026-12-11
- **Scope:** Uncommitted polish working tree (`git diff HEAD`) of *Ten Thousand Daos* (*Vạn Đạo Trường Sinh*)
- **Audit Protocol:** Clean-room cold audit (board messages `#1`–`#120` unread; 100% blind to earlier implementation/review chatter)
- **Benches:**
  - **Technical Bench (`@r2-tech-auditor`):** Principal Engine, UI State-Machine & Release QA Engineer (7/7 Python CI gates PASS)
  - **Game-Understanding Bench (`@r2-game-advocate`):** Principal Xianxia Game Designer & Player Experience Director
- **Out of Scope (per brief):** Parallel-session portrait deletions (`assets/portraits/cast/*__p1/p2.webp`), bulk `zh_CN` translation, `SB-06` permanent Dao Way nodes (`ADR-0016`).

---

## Verdict: `FIX SMALL ITEMS THEN SHIP`

**0 P0 blockers · 3 Confirmed P1 Must-Fix Items · 5 Optional P2 Polish Items**

The polish working tree is remarkably strong across core gameplay, combat feel, economy safety, HiDPI rendering, accessibility, and Xianxia Hán-Việt immersion. No P0 crashes, data-loss bugs, or core-loop regressions remain. Three small, surgical **P1** defects (each a 1–8 line fix) were confirmed by both benches and should be landed before tagging `1.0.0`.

---

## Confirmed Must-Fix Items (P0 / P1)

*0 P0 blockers remain. 3 surgical P1 items confirmed by both benches:*

### P1-1 — Web Planner Side-Tree Technique Lookup Broken for 257/269 Công Pháp (Joint Finding)
- **Location:** `site/planner/engine.js:1186-1197` (parity target: `src/gameplay/dao_do/side_tree.gd:50-59`)
- **Defect:** `resolveSideTreeTemplate("tech", ...)` checks scalar `tdef.element`, which is absent (`undefined`) on **all 269/269** cultivation techniques in `site/data/codex.data.js` (the exported schema uses `elements: [...]` array on 231/269 and `tech_kind: "body"` on body arts). It also omits `tech_body` and `tech_general` fallbacks. As a result, **257/269 techniques (95.5%) silently return `null`** (only the 12 explicit `tech_bindings` resolve), silently dropping all technique Side-Tree modifiers in `evaluate()` (`engine.js:2155-2164`). *(Note: 743/743 named items resolve cleanly with 0 mismatches.)*
- **Fix (~8 lines):** Mirror `side_tree.gd:50-59` in `resolveSideTreeTemplate("tech", ...)`:
  1. Check `tdef.tech_kind === "body"` -> `"tech_body"`.
  2. Iterate `tdef.elements` (and fallback `tdef.names` / `tdef.element`) for `tech_<el>` present in `st.templatesById`.
  3. Fall back to `st.templatesById.get("tech_general") || null`.

### P1-2 — Shipped Release Version Mismatch (`0.9.0` Displayed Inside `1.0.0` Build)
- **Location:** `project.godot:11` vs `tools/build/export_presets.template.cfg:66-67`, `export_presets.cfg:66-67`, `src/ui/windows/game_menu.gd:493, 2264`
- **Defect:** Release export presets and `package_windows_release.py` stamp `1.0.0` / `1.0.0.0`, while `project.godot:11` still reads `config/version="0.9.0"`. Both the Title Screen version tag (`game_menu.gd:493`) and the Credits & Licenses page (`game_menu.gd:2264`) display **`v0.9.0`** inside the shipped `1.0.0` build.
- **Fix (1 line):** Bump `config/version="1.0.0"` in `project.godot:11` (and update the fallback literal `"0.9.0"` in `game_menu.gd:2264` if desired).

### P1-3 — `FullScreenHost.close_screen()` Leaves Stale `_current` & Can Double-Emit `closed`
- **Location:** `src/ui/windows/full_screen_host.gd:485-496, 643-644, 687-733`
- **Defect:** Normal close — both instant (`:712-715`) and animated (`_finish_exit_fade`, `:485-496`) — hides the host without clearing `_current`, `_subject`, `_context_explicit`, or the active child screen's visibility. Consequently, `has_suspended_screen()` (`:643-644`) remains `true` after a normal close, and any subsequent hidden `close_screen()` call (e.g. via `_close_full()`) enters `:689-702` and re-emits `closed(prev_kind)`, risking duplicate close SFX or state-machine side effects.
- **Fix (~4 lines):** Clear `_current = null`, `_subject = ""`, `_context_explicit = false`, and hide child screens in both the instant close path (`:712-715`) and `_finish_exit_fade()` (`:485-496`) (preserving `prev_kind` for the single `closed.emit(prev_kind)`).

---

## Optional P2 Polish

1. **Web Planner `normalizeBuild()` drops `free_slot_kind`** (`site/planner/engine.js:1324` vs `:3822`): `arts.map((a) => ({ id, enabled }))` omits `free_slot_kind` (making `:3822` unreachable for normalized builds). Zero live player breakage today because `site/planner/index.html` has no `free_slot_kind` picker, `encodeBuild()` (`:1663`) doesn't serialize it, and `:3833-3838` already auto-claims overflow free slots honoring `free_slots_min_cd`. Trivial 1-line preservation to bundle while fixing P1-1.
2. **Multi-slot Combat Belt single-stack UI gap** (`src/ui/fight/fight_screen.gd:1910-1967` vs `src/gameplay/combat/fight/fighter_compiler.gd:730-744`): With `slot_cap >= 2` (Pill Belt / Nine Furnaces), each held pill stack renders as a single ON/OFF toggle and sends a 1-element `combat_belt_pills` array, bypassing `fighter_compiler.gd:741-743` spare-unit fill. Arming 2+ distinct belt pill types works cleanly, but an alchemist carrying one stack (`qty >= 2`) of Hồi Xuân Đan cannot arm 2 copies from that stack.
3. **`FirstStepsCard` live colourblind refresh** (`src/ui/greybox/map_screen.gd:6886-6983`): `_apply_accessibility()` refreshes windows, panels, alerts, toasts, and hints, but omits `_refresh_first_steps_card()`, leaving completed FirstStepsCard checkmarks in the pre-toggle jade/cobalt hue until the next map refresh.
4. **`call_favour` minor copy & EN buff title polish** (`assets/l10n/ui/en.po:16469`, `assets/l10n/ui/vi.po:16469`, `src/gameplay/interaction/interaction_service.gd:376, 1868, 1873`): Double-plus typo `"+ +10"` in `boon_trade_boon` (`discount + +10 Help/Trade` / `giảm giá + +10 Trợ Giúp/Giao Dịch`), and `_exec_call_favour` stamps Vietnamese `"Đòi ân tình: %s"` as the timed buff name even in English locale.
5. **`ExitFadeInputBlocker` docstring clarity** (`src/ui/windows/window_host.gd:459-463`, `src/ui/windows/full_screen_host.gd:717-722`): Behavior is right (`MOUSE_FILTER_STOP` safely blocks ghost clicks on fading buttons during the 0.10 s fade), but the "non-blocking" docstring wording is slightly misleading.

---

## Verified Clean Audit Summary

| Domain | Audited Systems & Files | Status |
|---|---|---|
| **Combat & Buildcraft** | Multi-pill Combat Belt prep (`fight_screen.gd:1886-1968`, `game_session.gd:4154-4216`), `soul_shield_pct` slot 0..N inline parity (`fighter_compiler.gd:660-690`, `engine.js:1250-1281`), 12 new staff/spear/bow/hammer weapons & `through-the-mountain` `bow` tag (`combat_library.json`, `items_named.json`), `free_slots_min_cd` vs `artsById.cooldown` (668/668), 743/743 named-item Side-Trees, `assign_build_levels.py` artisan classification + `test_v3_build_scoring.py`, Fight KO `0.85 s` `Enter`/`Esc` two-press climax (`fight_screen.gd:2822-2886`) | **CLEAN** *(except P1-1 tech Side-Trees & P2-1/P2-2)* |
| **Core Loop & Economy Safety** | Market T1 surplus protection for `pill`, `material`, and armed belt pills (`market_window.gd:2078-2164`, `query_market.gd:357-404`), Closed-Door modal draft pills (`map_screen.gd:4626-4640` — `Cancel`/`Esc` never mutates `turn`), Auction `Skip to Starred` cancellation on every manual bid/pass (`auction_house.gd:1035-1129`), Alchemy `×3`/`×5` clamp to `max_craftable` (`abode_screen.gd:2291-2320`), post-commit harvest/hatch VFX diffing (`abode_screen.gd:946-951`, `beasts_window.gd:330-368`) | **CLEAN** |
| **Immersion, L10n, HiDPI & Audio** | `call_favour` EN/VI Hán-Việt strings (`character_window.gd:1930-2002`, `en.po`/`vi.po:16456-16484`), HiDPI `2×` `HiDpiNineSliceStyleBox` & ribbon legibility (`rosewood_theme.gd`, `ui_theme_assets.gd`, `illustrated.gd:271`), CB helpers (`GameMenu`, Compendium `dao-do` & `places` live `onCbChange`), `MusicDirector` crossfade pause-duck reconciliation (`music_director.gd:683-695`) | **CLEAN** *(except P1-2 version tag & P2-3/P2-4)* |
| **World Sim & CI** | `world_ticker_demographics.gd`, `cast_life_engine.gd`, `.github/workflows/tests.yml`, 7/7 Python CI gates | **CLEAN** *(except P1-3 `FullScreenHost` close state)* |

---

## Round 2 Tech vs. Game Debate Ledger

| Item | Round 1 Opening (`#123` / `#124`) | Round 2 Cross-Examination (`#125` / `#126`) | Final Consensus |
|---|---|---|---|
| **Web Planner Tech Side-Tree Lookup** (`engine.js:1186-1197`) | **Joint P1** — both benches independently proved `tdef.element` is absent on 269/269 techniques, leaving 257/269 returning `null`. | Uncontested — major buildcraft honesty & GDScript parity bug. | **Confirmed P1 (P1-1)** |
| **Version Mismatch `0.9.0` vs `1.0.0`** (`project.godot:11`) | **Tech P1** (`#124`). | **Game conceded P1** (`#125`): Title Screen & Credits showing `v0.9.0` in a `1.0.0` release is an embarrassing day-1 polish blemish for a 1-line fix. | **Confirmed P1 (P1-2)** |
| **`FullScreenHost.close_screen()` Stale `_current`** (`full_screen_host.gd:485-496, 712-715`) | **Tech P1** (`#124`). | **Game conceded P1** (`#125`): stale `_current` risks spurious `closed(prev_kind)` audio/state side effects on later `_close_full()` calls; trivial 4-line state cleanup. | **Confirmed P1 (P1-3)** |
| **`normalizeBuild()` Strips `free_slot_kind`** (`engine.js:1324`) | **Tech P1** (`#124`). | **Game challenged -> P2** (`#125`): no UI sets it, `encodeBuild()` (`:1663`) doesn't serialize it, and `:3833-3838` already auto-claims overflow free slots honoring `free_slots_min_cd`. **Tech verified live and conceded P1 → P2** (`#126`). | **Downgraded to P2 (P2-1)** |
| **Single-Stack Multi-Slot Belt** (`fight_screen.gd:1910-1967`) | **Joint P2** (`#123` & `#124`) — independently spotted by both benches. | Agreed P2 (distinct belt pills work cleanly up to `slot_cap`). | **Optional P2 (P2-2)** |
| **`FirstStepsCard` Live CB Refresh** (`map_screen.gd:6886-6983`) | **Game P2** (`#123`). | **Tech verified exact lines** (`#126`); agreed P2. | **Optional P2 (P2-3)** |
| **`call_favour` `"+ +10"` Typo & EN Buff Title** (`en.po`/`vi.po:16469`, `interaction_service.gd:1868,1873`) | **Game P2** (`#123`). | **Tech verified exact lines** (`#126`); agreed P2. | **Optional P2 (P2-4)** |
| **`ExitFadeInputBlocker` Docstring** (`window_host.gd:459-463`, `full_screen_host.gd:717-722`) | **Tech P2** (`#124`). | Agreed cosmetic P2. | **Optional P2 (P2-5)** |
