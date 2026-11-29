# Final UI, Map & Art Polish Showcase Audit (`pass-final`)

- **Date:** 2026-11-28
- **Branch / Worktree:** `feat/ui-art-and-polish` at `C:\Users\xphuo\.t3\worktrees\my-game\feat-ui-art-and-polish-c24b4642a866d2ed`
- **Engine:** `C:\Godot\Godot_v4.7.1-stable_win64_console.exe` (Godot 4.7.1 stable)
- **Headless Import:** `Godot --headless --path "<worktree>" --import` -> **`rc = 0`**
- **Capture Mode:** Strictly sequential launches (**16 launches -> 18 PNGs**, `0` overlapping Godot processes, `160.9 s` total wall time), `--windowed`, `--world-cache` (cached world seed 7), **ZERO `--demo`**, isolated test settings (`user://settings.cfg` verified identical before and after: `outliner_open=false`, default `100 %` UI scale).
- **Capture Log:** `production/qa/evidence/ui-polish-overnight/pass-final/capture.log`
- **Godot Error Count (all 16 launches):**
  - `rc = 0` on **16 / 16** launches
  - `SCRIPT ERROR`: **0**
  - `Parse Error`: **0**
  - Non-exit runtime `ERROR:`: **0** *(standard WASAPI dummy audio fallback + console-exit RID/resource/PagedAllocator lines only)*
- **Visual Inspection:** **18 / 18 PNGs** visually inspected via `read_file` — **18 / 18 PASS**, **0 P0**, **0 P1**, **0 regressions**.

---

## Executive Summary

All **18** final showcase captures across `1920×1080` and `1280×720` pass visual inspection cleanly:
- **Pass 9 P0 Keyboard Tooltip Focus-Loss Regression — CLOSED (`tooltip_active_1080.png`):** Pressing `Q` then `Enter` on `_stones` now preserves link focus cleanly across `_fit_view_height()` frames and opens the full 2-card locked nested tooltip chain (`Spirit stones (linh thạch)` -> nested `Spirit stones (linh thạch)` with focused `spiritual qi` outline and corrected `"a cave abode"` copy), clamped cleanly below `Z1`, while `Z5` stays on `End turn: Cultivate` (zero accidental season advance).
- **100% Painted Traits & Bespoke Sect Map Silhouettes Verified Live:** `char_npc_1080.png` (`p5` Sở Ngọc Hồ) renders **12 / 12** painted trait medallions (`frost_veined`, `heart_demon_victor`, Roman-numeral tier pips `III`/`II`) with **zero magenta placeholders**; `map_1080-mid.png` and `map_1080-near_here.png` render crisp bespoke silhouettes (`Tùng Đào Cung`, `Tuần Tùng Đường`, `Vạn Hác Viện`, `Mai Môn`, `Ngạo Tuyết Phái`, `Thúy Vi Tông`, etc.) with zero green halos or nameplate/HUD collisions.
- **All Core Windows, Full Screens & 720p Compact Modes Verified:** `map_1080-*`, `map_720-far`, `province_720`, `char_player_1080`/`720`, `fight_1080`/`720`, `inventory_720`, `sect_1080` (with `sect_founded.png` medallion), `places_1080`, `menu_1080`, `abode_1080`, `dao_do_1080`, and `outliner_1080` all display cohesive Rosewood & Brass styling, crisp contrast, zero raw emojis, zero orphan trailing numbers, and zero HUD overlaps.

---

## Base Capture Invocation

```text
C:\Godot\Godot_v4.7.1-stable_win64_console.exe --path "C:\Users\xphuo\.t3\worktrees\my-game\feat-ui-art-and-polish-c24b4642a866d2ed" --windowed --resolution <WxH> res://src/ui/greybox/map_screen.tscn -- --world-cache --shot-and-quit="<abs_png>" <flags...>
```

---

## Per-Shot Capture Log & Visual Verdicts (18 / 18 Inspected)

| # | Filename | Resolution | Exact Extra Flags | Launch Time / Size | rc / SE / PE / RT | Verdict | Visual Audit Notes |
|---|---|---|---|---|---:|---|---|
| 1 | `map_1080-far.png` | `1920×1080` | `--shots=far:0,mid:8.5,near_here:16` | `11.0 s` batch / `2,617,063 B` | `0 / 0 / 0 / 0` | **PASS** | All 7 Great Sect realm titles unobstructed; zero red "measles" dots; crisp player/abode medallions below `TÙNG ĐÀO CUNG`; dark `Dev: ratings off` micro-pill; clean `Z1`–`Z5` HUD. |
| 2 | `map_1080-mid.png` | `1920×1080` | *(same batch, `mid:8.5`)* | `4,303,906 B` | `0 / 0 / 0 / 0` | **PASS** | Bespoke minor-seat & sect-hall silhouettes render crisply with zero green halos; `Chung Nhũ Quật` / `Bạch Cao Động` cleanly separated; `Tùng Hạ Thị` & `Tùng Đào Cung` nameplates clear; zero HUD collisions. |
| 3 | `map_1080-near_here.png` | `1920×1080` | *(same batch, `near_here:16`)* | `4,862,699 B` | `0 / 0 / 0 / 0` | **PASS** | Streamed hi-res diorama terrain (`pending = 0`), bespoke silhouettes (`Tùng Đào Cung`, `Tuần Tùng Đường`, `Mai Môn`), painted medallions (`23` people badge, abode/market/player), all place labels clear `Z1`–`Z5` safe zones. |
| 4 | `map_720-far.png` | `1280×720` | `--shots=far:0` | `9.9 s` / `1,090,390 B` | `0 / 0 / 0 / 0` | **PASS** | All 7 Great Sect titles legible (`PHƯỢNG MINH / CUNG` smart 2-line wrap); compact icon-only `Z2` rail (`C`..`A`); collapsed `Outliner ▸`; zero HUD collisions. |
| 5 | `province_720.png` | `1280×720` | `--open-window=provinces --window-subject=155` | `9.9 s` / `1,051,172 B` | `0 / 0 / 0 / 0` | **PASS** | Compact `Thiên Xu` (`天樞 · The Heavenly Pivot`) layout: slim banner, 1-row 4-cell strip (`Population 8,000 / 8,000`, `Dev. 61`, `Access 50 %`, `Main good Herbs, rarity 1–2`), brass-rimmed `Overview` tab, full `OVERVIEW` + `Land` above fold, gold province outline on map. |
| 6 | `char_npc_1080.png` | `1920×1080` | `--open-person=p5` | `10.1 s` / `1,297,907 B` | `0 / 0 / 0 / 0` | **PASS** | **Sở Ngọc Hồ**: **12 / 12** painted trait medallions (`frost_veined`, `heart_demon_victor`, `III`/`II` pips), **zero magenta placeholders**, crisp portrait, high-contrast cinnabar `TIES` links, 5-entry `RECENT HISTORY`, zero `⌛` emoji, clean footer. |
| 7 | `char_player_1080.png` | `1920×1080` | `--open-window=character` | `9.8 s` / `1,273,466 B` | `0 / 0 / 0 / 0` | **PASS** | Active brass-rimmed `Overview` tab, full portrait, all 6 `THIÊN PHÚ` + all 6 `VITALS` + `LINH CĂN` bars + painted `CÔNG PHÁP` slot 1 icon (`Bạch Kim Bí Điển`), zero `⌛`, crisp footer. |
| 8 | `char_player_720.png` | `1280×720` | `--open-window=character` | `9.7 s` / `673,178 B` | `0 / 0 / 0 / 0` | **PASS** | Compact portrait + 1-line `TRAITS`, crisp `LINH CĂN` + `VITALS` rows 1–3 (`Pill toxicity`, `Heart demon` titles + values + subtitles visible), clean scrollbar for `THIÊN PHÚ` row 3, zero `Z3`/`Z4` collision. |
| 9 | `fight_1080.png` | `1920×1080` | `--practice-fight` | `10.1 s` / `970,877 B` | `0 / 0 / 0 / 0` | **PASS** | Zero orphan numbers (`[Thủy] 51`, `(Xuân Chủng): 216`, `(Tật Xuất Kiếm Trảm): 0`), zero raw emojis (`◆ empowered`, `3.7 s`), outlined `Health` & `Linh lực` bars, 1-row `Show:` chips, painted `STATUS` icon (`2`), clean formations & playback bar. |
| 10 | `fight_720.png` | `1280×720` | `--practice-fight` | `9.9 s` / `611,019 B` | `0 / 0 / 0 / 0` | **PASS** | Crisp 720p fight layout, balanced 5+3 `Show:` chips, zero orphan numbers, zero raw emojis, outlined bars, painted `STATUS` icon (`2`), crisp footer controls. |
| 11 | `inventory_720.png` | `1280×720` | `--inventory-fixture` | `9.8 s` / `827,495 B` | `0 / 0 / 0 / 0` | **PASS** | 2-column `PHÁP BẢO (5)` grid with rarity rims + `[!] 1 unslotted` crimson badge, active brass-rimmed `All` filter chip, `SELECTED` detail card (`Unequip`/`Nurture`), zero `Z3`/`Z4` overlap. |
| 12 | `sect_1080.png` | `1920×1080` | `--sect-member-fixture` | `10.1 s` / `1,507,413 B` | `0 / 0 / 0 / 0` | **PASS** | `Thiên Xu Tông 天樞宗` Great Sect banner, Head portrait `Doãn Ngọc Hành`, 4-across stat tiles with **`sect_founded.png`** medallion beside `founded yr 120`, bold `▶ inner disciple (nội môn)`, jade `✓` & cinnabar `✗` requirements, subdued unmet `Promote ↓`. |
| 13 | `places_1080.png` | `1920×1080` | `--open-window=places` | `10.9 s` / `2,152,654 B` | `0 / 0 / 0 / 0` | **PASS** | Opens cleanly at scroll `0` (`695 places`), pinned `Thâm Tùng Hải (85)` region, highlighted `Tùng Hạ Thị [Market] [Here]` card #1, folded alphabetical order, `Qi`/`Danger` pills, sticky footer, cleanly clears `Z1` and `Z3`. |
| 14 | `menu_1080.png` | `1920×1080` | `--open-menu=menu` | `9.9 s` / `1,756,278 B` | `0 / 0 / 0 / 0` | **PASS** | Centered Rosewood & Brass `Game menu` over scrim, mountain banner, all 6 buttons (`Resume`..`Quit to desktop`) unclipped with right-aligned shortcuts, `World seed 7 · Xuân, year 1200` + `Copy seed` footer. |
| 15 | `abode_1080.png` | `1920×1080` | `--abode-fixture` | `9.8 s` / `797,293 B` | `0 / 0 / 0 / 0` | **PASS** | Full-screen `Abode: Thanh Phong Cốc` flush below `Z1` (zero top ocean sliver), painted banner, 4-across stat tiles, balanced 2-column layout with `[!]` dormant-slot banner + all 4 `WORKS (4)` cards unclipped. |
| 16 | `dao_do_1080.png` | `1920×1080` | `--open-full=dao_do --dao-do-plan` | `10.1 s` / `778,355 B` | `0 / 0 / 0 / 0` | **PASS** | Full-screen constellation tree flush below `Z1`, uniform 2-row toolbar (`Apply (1)`, brass-rimmed `Metal start ✓`), crisp hover card (`"Click to plan: 1 point after the plan"`), crisp bottom-right minimap. |
| 17 | `outliner_1080.png` | `1920×1080` | `--pin-nearby` | `9.9 s` / `2,621,247 B` | `0 / 0 / 0 / 0` | **PASS** | Expanded Outliner below `Z2` rail: 2-line `PEOPLE` row (`Khâu Phục Linh` + `[neutral]` + `[×]` on line 1, full `Tùng Hạ Thị` on line 2), hairline divider, `PLACES` (`Home: Tùng Hạ Thị [here]`), zero map title overlap. |
| 18 | `tooltip_active_1080.png` | `1920×1080` | `--tip` | `10.1 s` / `2,495,064 B` | `0 / 0 / 0 / 0` | **PASS** | **Pass 9 P0 CLOSED:** Active 2-card locked nested tooltip chain (`Spirit stones (linh thạch)` -> nested `Spirit stones (linh thạch)` with focused `spiritual qi` outline and `"a cave abode"`), Card 1 clamped cleanly below `Z1`, `Z5` stays `End turn: Cultivate`. |

---

## Settings Hygiene Verification

`C:\Users\xphuo\AppData\Roaming\Godot\app_userdata\Ten Thousand Daos\settings.cfg` verified unchanged before and after all 16 launches:
```ini
[player]

outliner_open=false
```
(Default `100 %` UI scale untouched.)
