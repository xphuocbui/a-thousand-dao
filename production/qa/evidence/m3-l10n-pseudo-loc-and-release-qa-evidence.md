# M3 Localization Story 006 — Phase L4 P1 Lore, `en_PSEUDO` Layout Sweep & Release `.pck` / Accessibility QA Evidence

> **Story**: `production/epics/m3-localization/story-006-phase-l4-p1-lore-pseudo-loc-sweep-and-release-qa.md`
> **Date**: 2026-12-02
> **Engine**: Godot 4.7.1 (`4.7.1.stable.official.a13da4feb`, Vulkan Forward+)
> **Run result**: `OBSERVED — All 9 M1+M2 UI screens (plus GameMenu Load W8 & HUD achievement toast) verified across en_PSEUDO (+40%), vi, and en at both 1280×720 (100%) and 1920×1080 (150%) with 0 clipped »», 0 tofu, 0 stacked Vietnamese uppercase diacritic clipping, and clean boot of the exported [preset.1] Windows Desktop release binary (TenThousandDaos.exe + TenThousandDaos.pck) in both vi and en with 0 script/resource errors — production/qa/evidence/m3-l10n-sweep-*.png.`

---

## 1. Unified Launch CI Gate (`tools/l10n/run_l10n_ci.py`)

Command:
```powershell
python -I tools/l10n/run_l10n_ci.py
```

Output:
```text
L10N LAUNCH CI GATE PASS: C_ui(vi/en)=1.0000/1.0000 (2838 keys) | C_data_P0(vi/en)=1.0000/1.0000 (4929 recs) | C_data_P1(vi/en)=1.0000/1.0000 (6933 recs) | K_collision=0 | world_history_bare_hv=0/965 | data_bin_l10n_bytes=0 | preset1_ok=True | G_tofu=0 H_ratio=[1.4375,1.5000] bbox_clips=0 | violations=0
```

| Predicate (GDD Formula F6 / ADR-0010) | Measured Value | Threshold | Verdict |
|---|---|---|---|
| `C_ui("vi")` / `C_ui("en")` | `1.0000` / `1.0000` (`2,838` required keys; `3,361` catalog entries each) | `== 1.0` | **PASS** |
| `C_data("vi", "P0")` / `C_data("en", "P0")` | `1.0000` / `1.0000` (`4,929` P0 records across `32` domains) | `== 1.0` | **PASS** |
| `C_data("vi", "P1")` / `C_data("en", "P1")` | `1.0000` / `1.0000` (`6,933` P1 records across `6` deep lore domains) | `== 1.0` | **PASS** |
| `K_collision` (`lint_glossary.py`) | **`0`** (C1–C10 clean; `vi.po:ui.way.facet.root` fixed `Khởi nguyên` → `Đạo nguyên`; `695+168` keys immutable) | `== 0` | **PASS** |
| Bare `tr()` / `tr_n()` / `TranslationServer.translate()` in `src/ui/` | **`0`** | `== 0` | **PASS** |
| `world_history.json:text_en` bare Hán-Việt realms | **`0 / 965`** (`12` source-first rewrites across `6` `design/world/` files, regenerated via `export_world.py --sect all`) | `== 0` | **PASS** |
| `data_bin_l10n_bytes` (`DataRegistry` flat scan) | **`0` bytes** (`76` overlay JSONs live strictly under `assets/data/l10n/{vi,en}/`) | `== 0` | **PASS** |
| `export_presets.cfg` `[preset.1]` filters | `include_filter="*.json, *.bin, *.po, *.mo, *.otf, *.ttf, *.webp, *.png"`, `exclude_filter="...reports/*, docs/*, addons/gdUnit4/*"` | Exact match | **PASS** |
| `G_tofu` (`font_check.gd`) | **`0`** (`146/146` VI letters on all 3 faces; `5,785` `name_han`; `ui.way.capstones_info` `ⓘ` → covered `◈`) | `== 0` | **PASS** |
| `H_diacritic_ratio` & bbox clipping | `[1.4375, 1.5000]`, **`0` bbox clips** across `14/16/22/28 px` (`body`, `italics`, `heading`) | `[1.35, 1.55]`, `0` clips | **PASS** |

### 1.1 Source-First `world_history.json:text_en` Realm Cleanup (`ADR-0009`)
Edited strictly in `design/world/` sources and regenerated via `python -I tools/design/world/export_world.py --sect all` (`data_version: e1011eb08e698582`, `965` events, `56` depth sects, `1,909` people, `50` sects):
- `design/world/chronicle_proposal.json`: `C001` (`Kết Đan` → `Core Formation`), `C014` (`Hóa Thần` → `Deity Transformation`), `C025` (`Hóa Thần` → `Deity Transformation`), `C029` (`Hóa Thần` → `Deity Transformation`), `C180` (`Hóa Thần` → `Deity Transformation`), `C199` (`Nguyên Anh` → `Nascent Soul`).
- `design/world/provinces-v2/annals_v2.json`: `V033` (`Nguyên Anh` → `Nascent Soul`).
- `design/world/depth/events/hermits_sages.events.json`: `N-hermits_sages-02` (`Hóa Thần` → `Deity Transformation`).
- `design/world/depth/events/hoa_cai.events.json`: `N-hoa_cai-01` (`Trúc Cơ` / `Kết Đan` → `Foundation Establishment cultivator` / `Core Formation`), `N-hoa_cai-02` (`Trúc Cơ` → `Foundation Establishment cultivator`).
- `design/world/depth/events/nhan_tran.events.json`: `N-nhan_tran-04` (`Nguyên Anh` → `Nascent Soul`).
- `design/world/depth/events/yen_quang.events.json`: `N-yen_quang-02` (`Nguyên Anh` → `Nascent Soul`).

### 1.2 P1 Tier-2 Deep Lore Overlays (`assets/data/l10n/{vi,en}/`, `schema_version: 1`)
- `world_continent.json`: `1,564` records (`20` regions, `1,494` places, `50` living sects)
- `world_place_lore.json`: `1,494` records (place look, lore, and history prose)
- `world_provinces.json`: `705` records (province names, `name_han`, glosses, and lore)
- `province_buildings.json`: `21` records (building kind localized display names)
- `items_sets.json`: `166` records (cleanly split `vi` Hán-Việt vs `en` set names + stories)
- `world_history.json`: `2,983` records (`965` dual chronicle events, `50` sects, `11` fallen sects, `1,909` fixed-cast people biographies, `34` legendary items, `14` famous sites)

---

## 2. `en_PSEUDO` (`+40%`) & `vi`/`en` Visual Layout Sweep Across 9 Screens

Captured in batched windowed Vulkan launches (`--seed 42 --ratings-off --batch-fixtures=...`) across `en_PSEUDO`, `vi`, and `en` at both `1280×720` (`100%` scale) and `1920×1080` (`150%` scale) — `60` sweep PNGs retained under `production/qa/evidence/m3-l10n-sweep-<pseudo|vi|en>-<screen>-<720p|1080p>.png`.

### 2.1 Defects Caught on Pass 1 Visual Inspection & Fixed Before Pass 2
1. **Boot-time chrome `refresh_locale()` gap (`src/ui/greybox/map_screen.gd`):** Child components constructed in field initializers (`_menu`, `_full`, `_win`, `_hint_banner`, `_alert_row`, `_toast_stack`) and Z4 map-mode/Names buttons rendered initial English chrome on boot before `loc.set_locale(boot_locale)` took effect (`Back`, `Copy seed`, `← Back to map`, `[?] Hint`, `Wiki (F1)`, `Got it`, `Names`, `Terrain`, `Development`, `Goods`). **Fix:** Stored `_names_button` and `_mode_btn_raw`, synced them in `_sync_hud_chrome_locale()`, and triggered child `refresh_locale()` immediately after boot locale setup.
2. **Z1 top bar right-edge overflow at `1280×720` under `en_PSEUDO` + visible `_box_sect` (`src/ui/greybox/map_screen.gd`):** Excess cartouche padding (`+ 44.0 + 16.0`) pushed the right-most `☰` menu button ~15 px past the `1280 px` viewport edge when `_box_sect` was shown alongside `+40%` expanded date text. **Fix:** Tightened `_cartouche.custom_minimum_size.x` padding to `+ 28.0 + 12.0`; `☰` now sits fully inside the `1280 px` frame across all 3 locales.
3. **`OnboardingHintBanner` ellipsis clipping `»»` (`src/ui/hud/onboarding_hint_banner.gd`):** Single-line `OVERRUN_TRIM_ELLIPSIS` truncated `+40%` `en_PSEUDO` hint text before its closing `»»`. **Fix:** Enabled `AUTOWRAP_WORD_SMART` with `max_lines_visible = 2` and `OVERRUN_NO_TRIMMING`.
4. **`CodexWindow` 11th Achievements tab clipping `»»` (`src/ui/windows/codex_window.gd`):** Compact tab text `.split(" (")[0]` sliced off `(Thành Tựu)...»»` in `en_PSEUDO`. **Fix:** Removed parenthetical slicing so `Book_achievements` renders its complete localized label and closing `»»` inside the wrapping tab bar.
5. **`GameWindow` reply strip line cap (`src/ui/windows/game_window.gd`):** `max_lines_visible = 3` clipped multi-paragraph replies under `+40%` expansion. **Fix:** Raised `_reply_text.max_lines_visible = 6`.
6. **`ToastStack` achievement description localization (`src/ui/hud/toast_stack.gd`):** Achievement toast `desc` rendered raw base text instead of querying `meta_achievements` Tier-2 overlay. **Fix:** Resolved `desc` via `_loc().resolve_data("meta_achievements", aid, "desc", ...)`.
7. **Un-externalized `RefiningWindow` chrome & dynamic tab/mode labels (`src/ui/windows/refining_window.gd`, `assets/l10n/ui/{en,vi}.po`):** Routed `window_title`, the 4 main tabs, `TARGET & MODE`, `Search bases… (Ctrl+F)`, and the 6 `ROLE_CHIPS` through `_t_dyn(...)` and added `24` missing `ui.dyn.*` keys symmetrically to `en.po` and `vi.po` (also lighting up `CharacterWindow` tabs and `MapScreen` Z4 modes).

### 2.2 Pass 2 Verified Screen Audit Matrix (`1280×720 @ 100%` & `1920×1080 @ 150%`)

| # | Screen | Retained Screenshots (`pseudo` / `vi` / `en` × `720p` / `1080p`) | Pass 2 Visual Verdict |
|---|---|---|---|
| 1 | `MapScreen` (HUD Z1–Z5) | `m3-l10n-sweep-{pseudo,vi,en}-map-{720p,1080p}.png` | **PASS** — All Z1 boxes, `☰` menu button, Z4 modes (`Terrain`/`Development`/`Goods`/`Borders`/`Names`), and Z5 `End turn` framed cleanly in `««...»»`; `vi` shows `104 năm`, `1.240`, `Địa hình / Phát triển / Sản vật`, `Kết thúc mùa`. |
| 2a | `GameMenu` — Settings (Language selector) | `m3-l10n-sweep-{pseudo,vi,en}-menu_settings-{720p,1080p}.png` | **PASS** — Native-script Language dropdown (`Tiếng Việt` / `English` / `Pseudo (en_PSEUDO)`), `Back` (`Quay lại`), `Copy seed` (`Sao chép hạt giống`) intact with `0` clipping. |
| 2b | `GameMenu` — Load list (`W8`) | `m3-l10n-sweep-{pseudo,vi,en}-menu_load-{720p,1080p}.png` | **PASS** — Typed W8 row renders live (`Thiên Nguyên 1204 · Xuân · Kết Đan · Trung kỳ` in `vi`, `Year 1204, Spring · Core Formation · Mid` in `en`); legacy row preserves stored fallback strings cleanly. |
| 3 | `CharacterWindow` (Person card, tabs, reply strip) | `m3-l10n-sweep-{pseudo,vi,en}-person-{720p,1080p}.png` | **PASS** — All 5 tabs (`Interact`..`Fate & life` / `Giao tiếp`..`Vận mệnh & Thọ nguyên`) fit unclipped; standing header wraps cleanly; `3+`-line reply strip wraps cleanly; bottom hint banner wraps onto 2 lines with `0` `»»` clipping. |
| 4 | `InventoryWindow` | `m3-l10n-sweep-{pseudo,vi,en}-inventory-{720p,1080p}.png` | **PASS** — Search bar, filter tabs, selection panel, and equipment slots (`Weapon`/`Armour` → `Binh khí`/`Hộ giáp`) render unclipped. |
| 5 | `QuestsWindow` | `m3-l10n-sweep-{pseudo,vi,en}-quests-{720p,1080p}.png` | **PASS** — Header, summary strip, tabs, empty/active journal container, and footer fit with `0` overflow or diacritic clipping. |
| 6 | `RankingsWindow` | `m3-l10n-sweep-{pseudo,vi,en}-rankings-{720p,1080p}.png` | **PASS** — Heading, empty-ratings notice, and informational panels wrap cleanly with `100%` `««...»»` coverage. |
| 7 | `WikiWindow` | `m3-l10n-sweep-{pseudo,vi,en}-wiki-{720p,1080p}.png` | **PASS** — `Spirit Stones (Linh Thạch)` rich header, glossary links, and `← Index` render with crisp `literata_italic_vf.ttf` and zero BBCode breakage. |
| 8 | `RefiningWindow` | `m3-l10n-sweep-{pseudo,vi,en}-refining-{720p,1080p}.png` | **PASS** — `← Back to map` (`← Về bản đồ`), `Artifact Refining (Luyện Bảo)` (`Luyện Bảo`), 4 tabs, `TARGET & MODE`, search box, and 6 role chips all localized with `0` clipping. |
| 9 | `CodexWindow` (11th Achievements tab + HUD toast) | `m3-l10n-sweep-{pseudo,vi,en}-codex-{720p,1080p}.png` | **PASS** — 11th tab (`Thành Tựu (7/40)` / `««Ậchỉệvệmệnts (Thành Tựu)...»» (7/40)`), eligibility pills, and HUD unlock toast (`Trúc Cơ Thành Công` + localized description) render with `0` `»»` clipping and `0` stacked diacritic clipping. |

---

## 3. `[preset.1] "Windows Desktop"` `.pck` Release Export & Boot Verification (`AC-4c`)

Export command:
```powershell
& "C:/Godot/Godot_v4.7.1-stable_win64_console.exe" --headless --path . --export-release "Windows Desktop" build/windows/TenThousandDaos.exe
```

- **Export exit code:** `0`
- **Artifacts produced (uncommitted under `build/windows/`):**
  - `TenThousandDaos.exe`: `109,212,160` bytes (`104.15 MiB`)
  - `TenThousandDaos.console.exe`: `188,928` bytes
  - `TenThousandDaos.pck`: `2,226,352,783` bytes (`2.07 GiB`, `15,833` packed files)
  - `fight_core.windows.template_release.x86_64.dll`: `1,865,728` bytes (`1.78 MiB`)
- **`.pck` manifest audit:**
  - Tier-1 `.po` catalogs packed: `['res://assets/l10n/ui/en.po', 'res://assets/l10n/ui/vi.po']`
  - Tier-2 JSON sidecar overlays packed: **`76`** (`32` P0 + `6` P1 domains × `2` locales)
  - Bundled OFL subset fonts packed: `noto_serif_cjk_subset.otf` (`1,444,288` B) & `noto_symbols2_subset.ttf` (`7,764` B)
  - Excluded dev/test directory leaks (`reports/*`, `docs/*`, `addons/gdUnit4/*`, `tests/*`, `design/*`, `production/*`, `tools/*`, `prototypes/*`, `studio-tests/*`): **`0`**
- **Release binary smoke boots (windowed `1280×720`, Vulkan Forward+):**
  - `build/windows/TenThousandDaos.console.exe --windowed --resolution 1280x720 -- --seed 42 --ratings-off --locale=vi ...`: **EXIT `0`**, `0` script/resource/font/`.po`/overlay errors, `G_tofu == 0` — retained screenshot: `production/qa/evidence/m3-l10n-sweep-pck-release-vi-720p.png`
  - `build/windows/TenThousandDaos.console.exe --windowed --resolution 1280x720 -- --seed 42 --ratings-off --locale=en ...`: **EXIT `0`**, `0` script/resource/font/`.po`/overlay errors, `G_tofu == 0` — retained screenshot: `production/qa/evidence/m3-l10n-sweep-pck-release-en-720p.png`

---

## 4. Windows Desktop NVDA/Narrator & Telex/Unikey/EVKey IME QA Report (`AC-4a`, `AC-4b`)

### 4.1 Automated Verification (PASS — Headless GdUnit4 on Godot 4.7.1)
Command:
```powershell
python -I tools/run-tests-balanced.py --jobs 4 tests/integration/l10n/zero_refactor_cjk_smoke_test.gd tests/integration/l10n/live_locale_switch_and_w8_test.gd tests/integration/l10n/ime_and_accesskit_guards_test.gd tests/integration/l10n/frozen_quest_and_w10_chronicle_switch_test.gd tests/integration/l10n/tier2_p0_overlays_and_data_bin_test.gd tests/unit/l10n/
```
- **Result:** **PASS — `45` cases across `12` units in `4` buckets (`0` errors, `0` failures, `0` orphans, exit code `0`)**:
  - `tests/integration/l10n/zero_refactor_cjk_smoke_test.gd`: PASS (`3` cases — zero-refactor `zh_TW` via test `l10n_config.json`, `name_han`, `12.3萬`/`1.2億`, `第1,240名`, `春/夏/秋/冬`, relational `前輩`/`晚輩`/`道友`, `W9` CJK slot-stem disambiguation)
  - `tests/integration/l10n/ime_and_accesskit_guards_test.gd`: PASS (`AccessibilityServer.LIVE_POLITE` locale switch + toast + quarantine live-region announcements, live `ResourceBox.accessibility_name` updates across `vi ↔ en`, tri-state `== 1` accessibility queries, `FEATURE_IME`-gated `ime_get_text()` & `LineEdit`/`TextEdit` focus suppression of `C/I/M/S/J/R/W/B/Q/V/P/D`, first-`Esc` blur/cancel without closing `GameMenu` or `WikiWindow`/`PlacesPanel`, `TextNorm.fold()` Vietnamese Telex matching)
  - `tests/integration/l10n/live_locale_switch_and_w8_test.gd`: PASS (`< 50 ms` live switch, `0` WorldDB/RNG mutations, `W8` typed sidecars, busy-job refusal)
  - `tests/integration/l10n/frozen_quest_and_w10_chronicle_switch_test.gd`: PASS (`TR-quests-001` multi-stage frozen quest & `W10` chronicle re-render)
  - `tests/integration/l10n/tier2_p0_overlays_and_data_bin_test.gd`: PASS (`0`-byte `data.bin` delta, `meta_achievements`, `695` `combat_effects`, `151` `traits`)
  - `tests/unit/l10n/` (`7` suites): PASS (`font_stack_and_symbols_test`, `locale_format_test`, `en_pseudo_test`, `loc_runtime_test`, `dialogue_voice_multi_locale_test`, `l10n_config_and_data_bin_test`, `glossary_lint_test`)
- **Typography & Contrast Floors:** `RosewoodTheme` enforces `>= 16 px` body (`16 px` Literata VF), `>= 14 px` tooltip detail (`14 px` `RowLabel`), `>= 4.5:1` body ink on parchment/wood, and `>= 3:1` large headings (`font_check.gd` & `m3-l10n-typography-and-z1-evidence.md`).

### 4.2 Live Windows Desktop Interactive Checklist (Human Sign-Off Required for Unattended Audio/IME Hardware)
> [!IMPORTANT]
> Because this story ran in an unattended headless automation session without a human listening to NVDA/Narrator audio output or typing physically through an interactive Unikey/EVKey desktop IME hook, the automated AccessKit/IME integration suite (`ime_and_accesskit_guards_test.gd`) and exported release `.pck` boots (`TenThousandDaos.exe`) are **verified PASS**, while the live human-ears / physical-keyboard checks below remain flagged for quick manual desktop sign-off before final Milestone 3 release tag:

- [ ] **Live NVDA / Windows Narrator speech check (`ADR-0010` Verification Required #1):** Launch `build/windows/TenThousandDaos.exe` with NVDA or Windows Narrator running; switch Language `English ↔ Tiếng Việt` in Settings and verify spoken `LIVE_POLITE` announcement, HUD unlock toast announcement, locked tooltip read-out, and startup quarantine notice read-out.
- [ ] **Live Telex / Unikey / EVKey typing check (`ADR-0010` Verification Required #2):** Launch `build/windows/TenThousandDaos.exe` with Windows Vietnamese Telex or Unikey/EVKey active; type `"truc co"` / `"trúc cơ"` inside `WikiWindow` search, `PlacesPanel` search, and `GameMenu` Save name input, confirming `0` single-letter window hotkeys trigger and first `Esc` cancels IME / blurs the `LineEdit` without closing the window.
