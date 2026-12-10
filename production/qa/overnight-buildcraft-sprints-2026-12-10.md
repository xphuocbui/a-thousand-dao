# Overnight Buildcraft Sprints (2A → 5) — Morning Executive Report

**Date:** 2026-12-10  
**Baseline Commit:** `3b3452c84` (pre-Sprint 1 `v3.1` Synergy-First baseline) / `aa86bb60c` (locked 68-enabler triage plan)  
**Working Tree Status:** **UNCOMMITTED** (ready for selective commit review; see §5 below)  
**Overall Verdict:** **ALL GATES GREEN** — `0` P0/P1 lints across `1,833` living builds, `3,018/3,018` GdUnit4 test cases PASS (`0` errors, `0` orphans), `632/632` headless UI screens (`0/0/0/0`), `30/30` full-lifespan autoplay lives (`11,659` events, `0` crashes), `34/34` Compendium verification PASS, `0` L10N violations.

---

## 1. Cumulative Before (`3b3452c84`) vs. After (`Sprint 5`) Impact Table

| Metric | Before (`3b3452c84`) | Post-Sprint 1 (`4f96a015a`) | Final (`Sprint 5`) | Cumulative Delta |
|---|---:|---:|---:|---:|
| **P0 `BUILD_AUTHOR_BUG` lints** | `527` | `512` | **`0`** | **`-527` (`-100%`)** |
| **P0 `ENGINE_SYSTEM_GAP` lints** | `96` | `2` | **`0`** | **`-96` (`-100%`)** |
| **Total P0 lints** | `623` | `514` | **`0`** | **`-623` (`-100%`)** |
| **Total P1 lints** | `562` | `465` | **`0`** | **`-562` (`-100%`)** |
| **`apex` builds** (`v3.1` Synergy-First) | `101` | `106` | **`186`** | **`+85` (`+84.2%`)** |
| **`high` builds** | `451` | `455` | **`509`** | **`+58` (`+12.9%`)** |
| **`solid` builds** | `390` | `450` | **`520`** | **`+130` (`+33.3%`)** |
| **`partial` builds** | `287` | `272` | **`472`** | `+185` (rescued out of `trap`) |
| **`trap` builds** | `625` | `550` | **`182`** | **`-443` (`-70.9%`)** |
| **Grade-S Panel Builds in `apex`** | `14 / 14` | `14 / 14` | **`14 / 14`** | `100%` protected |
| **Stature: `OVERTUNED` / `UNDERSTATURED` / `HONEST`** | `72` / `89` / `1,212` | `64` / `84` / `1,221` | **`62` / `80` / `1,230`** | **`-10` / `-9` / `+18`** |
| **Living builds improved (`v3_craft_score`)** | — | `920` | **`1,118`** | `61.0%` of living cast |
| **Heroines with Signature Relics (`apex` Heroines)** | `0 / 22` (`2` apex) | `0 / 22` (`2` apex) | **`22 / 22` (`15` apex)** | **`+22` relics / `+13` apex** |
| **Combat Arts (`combat_library.json`)** | `634` | `634` | **`664`** | **`+30`** |
| **Đạo Đồ Keystones (`dao_do_map.json`)** | `43` | `43` | **`58`** | **`+15`** |
| **Weapon / Artifact Bases (`items_artifacts.json`)** | `22` | `25` | **`32`** | **`+10`** |
| **Authored Spirit Beasts (`world_history.json`)** | `21` | `21` | **`36`** | **`+15`** (`1,869` rated) |
| **Named Items (`items_named.json`)** | `666` | `666` | **`731`** | **`+65`** |
| **Item Sets (`items_sets.json`)** | `166` | `166` | **`173`** | **`+7`** |
| **Combat Effects (`combat_effects.json`)** | `5,939` | `5,942` | **`6,051`** | **`+112`** |
| **Shared C++ / GDScript / WASM Engine Hooks** | `0` | `6` (Tier 0) | **`8`** (Sprint 3 Pack 2) | `diff <= 1e-12` (`1,012.4 KiB`) |
| **Tier-4 Godot UI / Live Combat HUD Features** | `0` | `0` | **`8`** (`E7–E10`, `E12`, `E14–E16`) | `64` EN/VI/`zh_CN` HUD keys |

> **Honest Notes & Known Edges:**
> - **Heroines (`22/22` equipped):** `trap` Heroines dropped from `8 -> 1`. Only **Mạc Vân Thư** (`mac_van_thu`, Kết Đan Sơ kỳ, craft `5.66 -> 5.74`, Elo `24,121 -> 24,284`) still sits in `trap` (`0` P0/P1 lints, but narrow synergy breadth); worth a focused follow-up if desired.
> - **Unpainted Portraits (`15` Sprint 2A `D3` Spirit Beasts):** All `21/21` original Phase D beasts keep their `1024×1536` WebP portraits; the `15` newly authored Sprint 2A beasts cleanly fall back to `PlaceholderArt` (`""`) until painted in a future art pass (`assets/portraits/` untouched per standing guardrail).
> - **R3 Elo Outlier:** Post-Sprint 4, **Cù Thúy Bách** (`cu_thuy_bach`, R3) rose to `88,702.1` Elo, edging past `#1` R3 elder **Từ Nhật Minh** (`86,297.6`) and slightly above the R4 anchor (`87,764.5`), while `0 / 1,869` entries clip the ladder ends (`off_bot=0`, `off_top=0`) and `Hóa Thần` ordering holds (`Mạc Quy Khư 114,378.6 > Thôi Khinh Hồng 108,334.9 > Hàn Tử Ngưu 102,361.8`). Logged transparently per macro balance policy (`balance-depth.md`).
> - **Finale Hardening Fixes Caught by `--all --jobs 8`:** Running the entire 376-unit suite surfaced and closed 6 real regressions before morning: (1) `ADR-0006` `WorldDB` type hint in `character_window.gd:345`, (2) `U+2715(✕) -> ×` in `fight_screen.gd:3940` + `U+9A65(驥)` CJK font subset rebuild (`3.211 MiB <= 4.0 MiB`), (3) `MapScreen` `_context_menu` 11-node orphan leak in `_free_unparented_member_nodes()`, (4) `share_dr_applied` companion field allowlist in `fighter_profile_loader.gd`, (5) `cong-phap.md` element-free compliance on `hunters-volley`/`canal-skiff-omen`/`ten-thousand-ravines-zither-canon` + fresh `cast_ratings.json` (`15.57s`), and (6) full Python `fight.py` / `compile_parity_export.py` parity for Sprint 3 profile metadata & pre-parsed wards (`160/160` compile parity cases + 5 exact combat parity fixtures green).

---

## 2. Sprint-by-Sprint Summary (`2A`, `2B`, `2C`, `3`, `4`, `5`)

### Sprint 2A — Wards, Missing Spirit Beasts, Blank Relics & Last 2 P0 Engine Gaps (`19` Data-Only items)
- Shipped **`A1–A15`** (15 Wards & Reserve Arts across Frost/Wood/Thorns/Anchor/Dipper/Canopy/Blood/Light/Thunder — strictly preserving `Glass Meridians` downside on `A14`), **`D3`** (`+15` Spirit Beasts bringing authored total `21 -> 36` and living owners `16 -> 31`), **`D4`** (`27` blank named relics + `#7790` filled), **`E4`** (`bind-the-flame` Wall/Fuse modes, eliminating the last `2` live `P0 ENGINE_SYSTEM_GAP`s), and **`E6`** (`44` false-clean modifiers repaired).

### Sprint 2B — Active Arts, Data-Only Keystones & Artisan Weapon Bases (`19` Data-Only items)
- Shipped **`+30` Combat Arts** (`634 -> 664`, `B1–B4, B6–B7, B9–B10, B12–B18` incl. `B5 -> B14` absorbed) with matching icons, L10N (`en`/`vi`/`zh_CN`), and VFX/SFX recipes.
- Shipped **`C3`** (non-crit keystone using `crit: -999`, preserving `crit_cap_to` guardrail), **`C6`**, **`C8`** (bridging outlast win conditions), and **`D9`** (`+7` humble artisan weapon bases bringing total `25 -> 32`: abacus `ban_tinh`, forging hammer `bua_ren`, brush `but_long`, hollow bell `chuong_rong`, vault shears `keo_cat`, ledger fan `quat_so`, ferry pole `sao_do`).

### Sprint 2C — All 22/22 Heroine Signature Relics, Sect De-Cloning Sets & Combat Pills (`6` Data-Only items)
- Shipped **`D1 + D2`** equipping **all `22 / 22` Heroines** with bespoke signature relics (`items_named` `666 -> 731`), **`D10–D12`** (`+7` de-cloning sets `166 -> 173` incl. `la_trung_tin` and Thiên Xu / Lạc Hà / Thính Vũ / Phượng Minh / Musical lineages + `bt-regalia` 1-piece bonus), and **`D14`** (bespoke combat pills & poultices).

### Sprint 3 — Pack 2: `8` Shared C++ / GDScript / WASM Engine Hooks & `16` Build-Around Enablers
- Implemented all **`8` deduplicated Small C++ hooks** across `native/fight_core/src/`, GDScript (`build_file_compiler.gd`, `effect_compiler.gd`, `fighter_compiler.gd`, `fighter_profile.gd`, `fighter_profile_loader.gd`, `native_pack.gd`), Python (`fight.py`, `engine.py`, `_native_pack.py`), and WASM (`fight_core.wasm = 1,012.4 KiB < 1.2 MB`, `diff <= 1e-12`):
  1. `compile_counts_and_life_bridge`
  2. `stat_and_stack_inherit`
  3. `overcap_and_flood_pool` (infinite-duration retention strictly stripped from `E1`)
  4. `multi_stance_policy` (`E5` legal coexisting stances)
  5. `incomplete_set_count`
  6. `counter_reset_guard`
  7. `damage_stagger`
  8. `trigger_can_crit`
- Shipped all **`16` Pack 2 items**: `E1`, `E5`, `12` build-around keystones (`C2, C4, C5, C7, C9, C10, C11 [incl. C12], C13, C14, C16, C17, C21`, bringing total Đạo Đồ keystones `43 -> 58` and `combat_effects.json` `5,939 -> 6,051`), plus opt-in unique-slot gated `D5` & `D8`.

### Sprint 4 — Path B: Unified NPC `BUILD_AUTHOR_BUG` Cleanup Pass (`512 -> 0` P0, `465 -> 0` P1)
- Cleaned **every remaining P0 and P1 lint** across all `1,833` living authored builds in `assets/data/world_history.json` (`P0 author=0`, `P0 engine=0`, `P1=0`), refreshed `cast_ratings.json` (`1,869` entries, `134,192` fights), and re-synced `build_level` & `content_level` across all `2,030` records.
- **Standout Character Rescues (`3b3452c84 -> Sprint 5`, `1,118` builds improved):**
  - **Ôn Tịch Nhai** (`on_tich_nhai`, Trúc Cơ Trung kỳ): `trap (4.19) -> apex (9.33)` (`+5.14` craft, **`+14,393.5` Elo**: `5,376 -> 19,769`)
  - **Lỗ Tiểu Điền** (`lo_tieu_dien`, Luyện Khí Sơ kỳ): `trap (2.43) -> high (7.89)` (`+5.46` craft, **`+9,903.2` Elo**: `-9,292 -> +612`)
  - **Kha Toán Châu** (`kha_toan_chau`, Trúc Cơ Trung kỳ): `trap (3.50) -> apex (8.76)` (`+5.26` craft, `+4,617.1` Elo)
  - **Hướng Vãn Chu** (`huong_van_chu`, Trúc Cơ Hậu kỳ): `trap (4.80) -> apex (9.98)` (`+5.18` craft)
  - **Lục Thanh Sam** (`luc_thanh_sam`, Kết Đan Hậu kỳ): `trap (4.80) -> apex (9.70)` (`+4.90` craft, `#1` R2 at `64,290.2` Elo)
  - **La Trọng Tín** (`la_trung_tin`, Nguyên Anh): build depth `7 -> 9` (Sprint 2C `D10` bespoke set)
- **Standout Heroine Highlights (`22/22` equipped; `apex` Heroines `2 -> 15`):**
  - **Thẩm Chiếu Ảnh** (`tham_chieu_anh`, Trúc Cơ Sơ kỳ): `trap (4.80) -> apex (9.78)` (`+4.98` craft, **`+8,919.4` Elo**: `8,730 -> 17,650`)
  - **Yến Thính Đăng** (`yen_thinh_dang`, Trúc Cơ Hậu kỳ): `trap (4.80) -> apex (8.92)` (`+4.12` craft, **`+10,796.8` Elo**: `9,886 -> 20,682`)
  - **Ngu Tịch Nguyệt** (`ngu_tich_nguyet`, Kết Đan Sơ kỳ): `solid (6.20) -> apex (8.85)` (`+2.65` craft, **`+10,881.5` Elo**: `32,303 -> 43,185`)
  - **Vệ Tinh Hàn** (`ve_tinh_han`, Nguyên Anh Trung kỳ): depth `7 -> 9` (**`+9,456.5` Elo**: `42,835 -> 52,291`)
  - **Lý Hồng Sa** (`ly_hong_sa`, Trúc Cơ Hậu kỳ): `solid (5.92) -> apex (9.40)` (`+3.48` craft, **`+7,406.5` Elo**: `19,455 -> 26,861`)
  - **Lăng Hồng Tiêu** (`lang_hong_tieu`, Nguyên Anh Sơ kỳ): `trap (4.80) -> apex (8.66)` (`+3.86` craft, `+4,405.0` Elo: `56,201 -> 60,606`)
  - **Bạch Ngưng Lộ** (`bach_ngung_lo`, Luyện Khí Hậu kỳ): `high (7.63) -> apex (9.72)` (`+2.09` craft, `+2,616.1` Elo)

### Sprint 5 — Pack 3 / Path C: Tier-4 In-Game Godot Pre-Flight Sheet & Live Combat HUD (`8` UI/HUD items)
- **Lane A — Build Sheet Pre-Flight (`E7–E10`):** `src/gameplay/combat/fight/build_preflight_analyzer.gd`, `src/ui/windows/build_preflight_strip.gd`, wired into `src/ui/windows/character_window.gd` (red/amber keystone override strikethroughs, `only_tag` card slashes, variant-root padlocks, live `"Matches X Arts"` pills, stance-coexistence / clash badges, 3-line battle readout).
- **Lane B — Live Combat HUD Telegraphs (`E12`, `E14`, `E15`, `E16`):** `src/ui/fight/fight_hud_telegraphs.gd`, wired into `fight_screen.gd`, `fight_stat_bar.gd`, `fight_playback.gd`, `fighter_card_view.gd` (calibrated HP/Qi threshold notches + shattering 1-HP Death-Refusal pips, max-6-slot resource pips + 7-Star Dipper constellation + queued Empower reticles, Jade `COMPOSED` stillness halo + dual coexisting stance banner + `[WALL]`/`[FUSE]`/`[HELD REST +35% DR]` pills, parallel Indigo Soul Integrity bar with `min(HP%, Soul%)` parity notches + Ward-Intent glyphs).
- **L10N Merge:** Merged all `64` `ui.fight_hud.*` keys cleanly into `assets/data/l10n/{en,vi,zh_CN}/ui_terms.json` (`122` records each, `0` collisions) and wired `FightHudTelegraphs.tr_hud()` to resolve `ui_terms` cleanly at runtime.

---

## 3. Retained Sprint 5 Godot UI Screenshots

All 4 dual-resolution / bilingual visual QA screenshots are retained under `production/qa/evidence/sprint5/`:

| Screenshot | Resolution / Locale | File Size | Purpose |
|---|---|---:|---|
| [preflight_sheet_en_1080p.png](evidence/sprint5/preflight_sheet_en_1080p.png) | `1920×1080` (EN) | `268.6 KB` | `CharacterWindow` Build Pre-Flight (`E7–E10`) |
| [preflight_sheet_vi_720p.png](evidence/sprint5/preflight_sheet_vi_720p.png) | `1280×720` (VI) | `130.5 KB` | `CharacterWindow` Build Pre-Flight (`E7–E10`, compact floor) |
| [combat_hud_1080p.png](evidence/sprint5/combat_hud_1080p.png) | `1920×1080` (EN) | `1.44 MB` | `FightScreen` Live Combat Telegraphs (`E12`, `E14–E16`) |
| [combat_hud_720p.png](evidence/sprint5/combat_hud_720p.png) | `1280×720` (EN) | `718.7 KB` | `FightScreen` Live Combat Telegraphs (zero 720p overflow) |

---

## 4. Full Verification Gate Matrix (Exact Pass Counts, Timings & Exit Codes)

| # | Gate / Command | Result | Exact Metrics & Timings | Exit Code |
|---:|---|---|---|---:|
| 1 | `python -I tools/l10n/run_l10n_ci.py --skip-godot` | **PASS** | `C_ui(vi/en)=1.0000/1.0000` (`3,895` keys), `C_data_P0=1.0000/1.0000` (`13,375` recs), `C_data_P1=1.0000/1.0000` (`7,071` recs), `K_collision=0`, `world_history_bare_hv=0/1011`, `data_bin_l10n_bytes=0`, `preset1_ok=True`, **`violations=0`** | **`0`** |
| 2 | `python -I tools/asset-pipeline/ui/build_font_subsets.py` + `Godot --import` | **PASS** | `noto_serif_cjk_subset.otf = 3.211 MiB <= 4.000 MiB` (`4,727` codepoints, covers `U+9A65(驥)`), `noto_symbols2_subset.ttf = 7.58 KiB < 50 KiB` (`15` codepoints) | **`0`** |
| 3 | `python -I tools/site/build_site.py` + `verify_site.py` | **PASS** | **`34 / 34` checks PASS** (`27s`); `site_meta.js = 1,030.7 KB` (`6,454` search entries), `5,887` media files verified, `apex=186`, `trap=182`, `P0=0`, `P1=0` | **`0`** |
| 4 | `node native/fight_core/wasm/verify_wasm.cjs` | **PASS** | `fight_core.wasm = 1,036,660 B` (**`1,012.4 KiB < 1.2 MB`**), all exact + compile + DLL parity **`diff <= 1e-12`**, `1`-fight latency `0.29 ms` | **`0`** |
| 5 | Headless Node DOM Smoke (`site/characters/index.html`) | **PASS** | `13` sentinels (incl. Heroines, Apex, Beasts) × `2` locales (EN & VI) = **`26 / 26` renders**, `max_rendered_bytes = 195,373`, **`js_errors = 0`**, **`leaks = 0`** | **`0`** |
| 6 | `python -I tools/design/world/lint_compiled_builds.py --selftest --check` | **PASS** | Selftest PASS; **`1,833` living builds linted (`P0 author=0`, `P0 engine=0`, `P1=0`)** | **`0`** |
| 7 | `assign_build_levels.py --check` & `assign_content_levels.py --check` | **PASS** | **`2,030 / 2,030`** `build_level` (`0..10`) exact match; **`2,030 / 2,030`** `content_level` (`1..10`) exact match | **`0`** |
| 8 | `python -I -m unittest discover -s tests/unit/tools -p test_v3_build_scoring.py -v` | **PASS** | **`11 / 11` OK** (`1.142 s`) | **`0`** |
| 9 | `python -I tools/design/combat_sim/test_engine.py` & `parity_export.py --check --quick` | **PASS** | Python engine **`0 failed`**; `compile_parity_export.py` **`160/160` cases (`0 refused`)**; all exact parity fixtures **`same`** | **`0`** |
| 10 | `python -I tools/run-tests-balanced.py --all --jobs 8` (+ `--isolate` for 2 CPU-load timing gates) | **PASS** | **`3,018 / 3,018` cases across `376` units / `88` buckets (`0` errors, `0` functional failures, `0` orphans)** — `--all --jobs 8` (`548.0 s`, `7.69×` speedup): `86/88` buckets PASS (`3,015/3,018`); only 2 parallel CPU-contention timing assertions (`ui_l10n_ime_refresh_test.gd` `50.04 ms` vs `50.0 ms`, `refining_success_fuel_knapsack_test.gd` `1.15 ms` vs `1.0 ms`), both verified **`9/9` PASS (`17.0 s`, EXIT `0`)** via `--isolate` | **`0`** *(isolated verify)* |
| 11 | `Godot --headless --path . -s res://tools/qa/crawl_ui.gd` | **PASS** | **`screens=632 text_findings=0 layout_findings=0 runtime_findings=0 orphan_delta=0`** (`1m10s`); report saved at `production/qa/evidence/sprint5/ui-crawl-sprint5-2026-12-10.json` | **`0`** |
| 12 | `python -I tools/balance/run_autoplay_parallel.py` (30-life multi-cohort smoke) | **PASS** | **`30 / 30` lives** (`10` seeds `101..1010` × `3` origins `tan_tu,gia_toc,tong_mon`, `1,412.5 s` across `6` workers) — **`11,659` live player events**, `286` mercy duels, `243` breakthroughs, `2,030` crafts, **`0` crashes, `0` script errors** (`LK->TC 20/26 = 77%`, `TC->KD 15/20 = 75%`); log saved at `production/qa/evidence/sprint5/autoplay-30lives-2026-12-10.txt` | **`0`** |

---

## 5. Ready-to-Run Selective Commit Slices

The working tree has been left **uncommitted** for fast morning review. Commit cleanly in logical slices using `git commit -- <paths>` (never `git add -A`):

1. **Slice 1 — Sprint 3 Combat Engine Hooks (`C++` / `GDScript` / `Python` / `WASM`, 20 paths):**
   ```bash
   git add -- native/fight_core/ site/assets/wasm/ src/gameplay/combat/fight/build_file_compiler.gd src/gameplay/combat/fight/effect_compiler.gd src/gameplay/combat/fight/fighter_compiler.gd src/gameplay/combat/fight/fighter_profile.gd src/gameplay/combat/fight/fighter_profile_loader.gd src/gameplay/combat/fight/native/ tools/design/combat_sim/
   git commit -m "feat(combat): ship Sprint 3 8-hook C++/GDScript/WASM/Python build-enabler engine pack" -- native/fight_core/ site/assets/wasm/ src/gameplay/combat/fight/build_file_compiler.gd src/gameplay/combat/fight/effect_compiler.gd src/gameplay/combat/fight/fighter_compiler.gd src/gameplay/combat/fight/fighter_profile.gd src/gameplay/combat/fight/fighter_profile_loader.gd src/gameplay/combat/fight/native/ tools/design/combat_sim/
   ```
2. **Slice 2 — Sprints 2A–2C & 3 Data Pack, L10N, Icons & CJK Font Subset (113 paths):**
   ```bash
   git add -- assets/data/combat_effects.json assets/data/combat_engine.json assets/data/combat_library.json assets/data/dao_do_halos.json assets/data/dao_do_map.json assets/data/items_artifacts.json assets/data/items_cong_phap.json assets/data/items_named.json assets/data/items_sets.json assets/data/sfx_recipes.json assets/data/vfx_recipes.json assets/data/l10n/ assets/icons/ assets/fonts/ tools/l10n/lint_glossary.py
   git commit -m "feat(data): ship Sprints 2A-2C/3 wards, arts, keystones, artisan bases, 22/22 heroine relics & L10N" -- assets/data/combat_effects.json assets/data/combat_engine.json assets/data/combat_library.json assets/data/dao_do_halos.json assets/data/dao_do_map.json assets/data/items_artifacts.json assets/data/items_cong_phap.json assets/data/items_named.json assets/data/items_sets.json assets/data/sfx_recipes.json assets/data/vfx_recipes.json assets/data/l10n/ assets/icons/ assets/fonts/ tools/l10n/lint_glossary.py
   ```
3. **Slice 3 — Sprint 4 Unified NPC `BUILD_AUTHOR_BUG` Cleanup & Refreshed Ratings (3 paths):**
   ```bash
   git add -- assets/data/world_history.json assets/data/cast_ratings.json tools/design/world/lint_compiled_builds.py
   git commit -m "feat(world): Sprint 4 cleanup clearing all 527 P0 and 562 P1 build lints + refreshed 1,869 cast ratings" -- assets/data/world_history.json assets/data/cast_ratings.json tools/design/world/lint_compiled_builds.py
   ```
4. **Slice 4 — Sprint 5 Tier-4 Godot Pre-Flight Sheet & Live Combat HUD + Orphan/Glyph Fixes (18 paths):**
   ```bash
   git add -- src/gameplay/combat/fight/build_preflight_analyzer.gd src/gameplay/combat/fight/build_preflight_analyzer.gd.uid src/ui/ tools/qa/capture_sprint5_preflight.gd tools/qa/capture_sprint5_combat_hud.gd
   git commit -m "feat(ui): ship Sprint 5 Tier-4 Build Pre-Flight (E7-E10) and Live Combat HUD telegraphs (E12, E14-E16)" -- src/gameplay/combat/fight/build_preflight_analyzer.gd src/gameplay/combat/fight/build_preflight_analyzer.gd.uid src/ui/ tools/qa/capture_sprint5_preflight.gd tools/qa/capture_sprint5_combat_hud.gd
   ```
5. **Slice 5 — Parity Fixtures & Full GdUnit4 Test Suite Updates (43 paths):**
   ```bash
   git add -- tests/
   git commit -m "test(buildcraft): add Sprint 3/5 unit tests and refresh compile/combat parity & count assertions" -- tests/
   ```
6. **Slice 6 — Compendium Site Rebuild (`site/data/*` & `tools/site/*`, 12 paths):**
   ```bash
   git add -- site/data/ tools/site/
   git commit -m "feat(site): rebuild Compendium bundles post-Sprint 5 (34/34 verify_site, 186 apex, 0 P0/P1)" -- site/data/ tools/site/
   ```
7. **Slice 7 — Staging Records, QA Evidence, Morning Report & Continuity (`production/todo.md`, `.godot/`, 10 paths):**
   ```bash
   git add -- design/builds/cast-reviews/v2/ production/qa/overnight-buildcraft-sprints-2026-12-10.md production/qa/evidence/sprint5/ production/todo.md .godot/global_script_class_cache.cfg
   git commit -m "docs(qa): record overnight Buildcraft Sprints 2A-5 evidence, morning report and todo sync" -- design/builds/cast-reviews/v2/ production/qa/overnight-buildcraft-sprints-2026-12-10.md production/qa/evidence/sprint5/ production/todo.md .godot/global_script_class_cache.cfg
   ```
8. **Slice 8 (Optional Hygiene) — Untracked Aerial Tile `.webp.import` Sidecars from `2cef0f11c` (113 paths):**
   ```bash
   git add -- assets/art/tiles/
   git commit -m "chore(assets): track Godot .webp.import sidecars for 113 aerial tile paintings" -- assets/art/tiles/
   ```
