# A Thousand Daos — Round 2 Verification Debate & Review Council Report (`REVIEW-UIUX-ROUND2-SWARM`)

> **Final Council Verdict**: **`PASS WITH MINOR POLISH`** (**`0 P0`** · **`1 P1`** pre-commit fix · **`3 fast P2`** same-commit tweaks · **`3 optional P3`** post-commit items)
> **Scope Audited**: Uncommitted Tri-Review Fix Tree (`git diff HEAD`: 37 files, `+2,118/-794`) + 10 Fresh `1280×720` Vulkan Captures (`production/qa/evidence/uiux-council-2026-12-13/trirev-after/`) + Updated `assets/ui/ornaments/frame_portrait_realm_4.png`
> **Automated QA Receipts**: `197/197` + `30/30` GdUnit4 PASS · `tools/qa/crawl_ui.gd` **`657/657 screens | 0 text | 0 layout | 0 runtime | 0 orphan_delta`** · `run_l10n_ci.py` **`violations=0`**
> **Council Seats**: `ux-art-director` (#129, #134) · `game-hud-strategist` (#130, #135) · `ui-systems-architect` (#131, #133) · `player-playtester` (#132, #136) · `ux-rules-scribe` (synthesis)

---

## 1. Three-Lens Executive Verdict (Code · UI/UX · Player Feeling)

**Every single Round-1 `P0` and `P1` finding across `REVIEW-UIUX-SWARM.md`, `REVIEW-UIUX-CODEX.md`, and `REVIEW-UIUX-CLAUDE.md` is verified CLOSED in both code and live Vulkan pixels.** *A Thousand Daos* now genuinely feels like an authentic, atmospheric, prestigious xianxia grand-strategy RPG — with **only ONE pre-commit `P1` blocker** (`ToastStack` stacking `"Notice: Now playing: ..."` music banners directly over interactive controls in `23`–`27`).

| Review Lens | Round 1 | Round 2 Live (`trirev-after/`) | Post-`P1`+`P2` (~30-line fix) | Council Summary |
|---|---:|---:|---:|---|
| **1. Code Quality, Architecture & Perf (`git diff HEAD`)** | `7.8 / 10` | **`9.5 / 10`** | **`9.6 / 10`** | Clean `_ClampedHolder`, `UiSymbols.realm_index_of` SSOT, `<= 12` cached medallion `ShaderMaterial`s, bounded `192×192` square cache, `60`-row rankings pagination, live + persisted memorial parity (`ADR-0006` clean). |
| **2. UI/UX Visual Craft & Spatial Ergonomics** | `8.2 / 10` | **`9.3 / 10`** | **`9.6 / 10`** | `Vấn Đỉnh Bảng` (`5.2 → 9.6`), `8 px` Z6–`_z3` gutter, R4 dark outer contour, `92×118` vertical Char portrait, unclipped `VITALS`, Option-A circular row medallions, `HintBanner` suppression, painted `Barter` art, 2-zone `Talisman` rows. |
| **3. Player Feeling, Awe & Immersion** | `7.8 / 10` | **`9.2 / 10`** | **`9.6 / 10`** | *Hóa Thần* awe lands, `Vấn Đỉnh Bảng` feels exhilarating, `Codex`/`Sect`/`Rankings` read like heirloom xianxia artifacts; fixing BGM `ToastStack` occlusion restores `Succession`'s solemnity and `Auction`'s tension! |

---

## 2. Round-1 → Round-2 Score Progression (All 10 Re-Audited `trirev-after/` Screens)

*(Composite Council scores out of `/10` across all 4 seats; parenthetical shows score once the single `ToastStack` `P1` + 3 fast `P2`s land.)*

| # | Screen (`trirev-after/`) | Round 1 | **Round 2 Live** | Δ | Post-Fix | Pixel-Verified Round-2 Verdict |
|---|---|---:|---:|---:|---:|---|
| `04` | **Sect (`Nguyên Anh`)** | `9.6` | **`9.4`** | `-0.2` | `9.6` | Tier-3 lower slit sealed, `Founded: Yr 120` fixed, `8 px` `_z3` gutter. Tiny `P2`: `Doãn Ngọc Hà...` 2-char compact trim returned. |
| `05` | **Character (`Hóa Thần`)** | `7.6` | **`9.1`** | **`+1.5`** | `9.5` | Regal `92×118` vertical portrait + dark rim pops off parchment; `VITALS` 100% unclipped; 1-line `THIÊN PHÚ` grades. `P2`: `LINH CĂN` wraps `· X9.00` & clips `94 Cực...`/`77.5 Th...`. |
| `06` | **Rankings (`Hóa Thần`)** | `8.4` | **`9.6`** | **`+1.2`** | `9.6` | Crisp mipmapped R4 Podium frames, clear faces in violet-ringed circular medallions, `#5 Vô Danh (you)` highlighted cleanly. |
| `07` | **Rankings (`Vấn Đỉnh Bảng`)** | `5.2` | **`9.6`** | **`+4.4`** | `9.6` | **Biggest single-round turnaround!** Zero overflow, `8 px` gutter above `_z3`, full Podium, violet R4 vs sapphire R3 rings, embedded `16 px` crest in `Stage`, `15.3M` / muted `11.9M` / `907k`, `Change` & `Fights` restored! |
| `12` | **Codex (`Seen` Contrast)** | `8.8` | **`9.6`** | **`+0.8`** | `9.6` | Opaque vermilion `Seen` pill + crisp dark ink on `U Minh Đạo Tích`; spotless compendium craft. |
| `23` | **Refining Workbench** | `8.0` | **`9.0`** | **`+1.0`** | `9.4` | Painted `artifact_forge.png`, `4,832 stones`/`1,730 stones` (zero `LT`), clear savings line, `HintBanner` suppressed. Docked solely for `Now playing` toast over `Ignite Furnace (Locked)`. |
| `24` | **Talisman Desk** | `8.2` | **`9.1`** | **`+0.9`** | `9.4` | Gorgeous 2-zone rows (`Open in Draw Tab →`, `selected`), `Ink 34 stones`, `Success 78.4%`, zero dead space. Docked for `Now playing` toast + `"0-spiritual-power"` copy. |
| `25` | **Succession Screen** | `9.4` | **`9.3`** | `-0.1` | `9.7` | Painted `win_dao_do` astrolabe + faded memorial portrait inside `EPITAPH SCROLL` deliver real chills — docked solely because 2 stacked `Now playing` toasts cover `Lâm Tiểu Vũ` & `Choose Heir`! |
| `26` | **Auction House** | `9.2` | **`9.3`** | **`+0.1`** | `9.6` | `Your Purse: 12,261 · Locked Escrow: 139` & `1,000` toggle fix Round-1 trap cleanly — docked solely because 2 stacked `Now playing` toasts cover `Current Bid` & `Place Custom Bid`! |
| `27` | **Barter Window** | `7.5` | **`9.1`** | **`+1.6`** | `9.5` | **Huge `R-2` turnaround!** All 4 items show lush real painted art (`Huyền Kim Phi Kiếm`, `Tẩy Tủy Đan`, `Hàn Băng Hộ Tâm Kính`, `Thái Ất Kiếm Quyết`), `1,000` toggle. Docked for 2 music toasts + right header `SELE...` clip. |
| — | **10-Screen Mean** | **`8.19`** | **`9.31`** | **`+1.12`** | **`9.55`** | **Zero `P0`s remaining; `10/10` screens at `>= 9.0 / 10`!** |

---

## 3. Round-1 Finding Closure Audit (100% `P0`/`P1` Closed)

| Round-1 ID | Original Defect | Round-2 Verification Status | Evidence |
|---|---|---|---|
| **P0-1** | `Vấn Đỉnh Bảng` (`07`) overflow past `y = 720`, doubled Podium, wrapped `Realm`, clipped `Change`/`Fights` | **CLOSED** | `_ClampedHolder` (`window_host.gd`), `rankings_window.gd` + `trirev-after/07-rankings-top-mixed.png` (`9.6/10`) |
| **P1-1** | `136×96` (`1.89×`) portrait pancake distortion | **CLOSED** | `92×118` (`0.78` aspect) in `character_window.gd` + `trirev-after/05-realm4-hoa-than-char.png` |
| **P1-2** | `HintBanner` line-2 slice & `_full` footer collision | **CLOSED** | `onboarding_hint_banner.gd` / `map_screen.gd` + `trirev-after/23, 24, 25, 26, 27` (zero hint overlap) |
| **P1-3** | `05` `VITALS` right-edge clip + `THIÊN PHÚ` 3-line overflow | **CLOSED** | `VITALS` 100% unclipped + 1-line `Cực phẩm ↑`/`Thiên ↑` in `trirev-after/05` *(small `LINH CĂN` purity trim tracked as `P2-1`)* |
| **P1-4** | `27-barter` generic `badge_combat_jian` fallback on all 4 items | **CLOSED** | `game_query.gd` `barter_view()` icon hydration + `trirev-after/27-barter-window.png` |
| **P1-5** | HUD `_z3` `0 px` Z6 kiss + per-refresh StyleBox churn | **CLOSED** | `72×90` `_z3` + `8 px` gutter in `trirev-after/04, 05, 06, 07, 12, 27` + cached HUD frame state |
| **P1-6** | `Rankings` 6-node row bloat (`360–600+` nodes) & cramped `30×38` faces | **CLOSED** | `Illustrated.medallion()` + `<= 12` cached `_round_mats` + `60`-row pagination (`trirev-after/06, 07`) |
| **P1-7** | Raw `"LT"` shorthand in `23-refining` & `24-talisman` | **CLOSED** | `4,832 stones` / `1,730 stones` (`23`), `Stones 1,480` / `Ink 34 stones` (`24`) |
| **P2-1..P2-6** | R4 dark contour, `23` anvil / `25` `☯`, `26` Escrow label, `24` 2-zone rows, `04` `Yr 120` | **CLOSED** *(except `sym_talisman.png` → `P3-1`)* | `frame_portrait_realm_4.png`, `trirev-after/04, 23, 24, 25, 26` |

---

## 4. Beat 2 Debate Resolutions & Severity Calibration

1. **`ToastStack` Over `_full` (`#133` vs `#135`, tie-broken by `#136`) — Unanimous ONLY Pre-Commit Blocker (`P1-R2-1`):**
   - `@ui-systems-architect` (`#133`) proved that docking `ToastStack` top-right below `Z1` would cover `26-auction`'s `1,000` toggle & `RIVAL BIDDERS` header; `@game-hud-strategist` (`#135`) proved that removing only BGM toasts still leaves real gameplay toasts parked over `_full`'s bottom buttons (`map_screen.gd:6364-6372`).
   - **Council Resolution:** **(a)** Stop pushing routine BGM `"Now playing:"` track switches into `ToastStack` altogether (the `Z1` `MusicPlayerWidget` already displays the track; if the user clicks Next/Prev, flash inline in the widget); **(b)** for real gameplay toasts while `_full.visible`, enforce `mouse_filter = MOUSE_FILTER_IGNORE` and anchor **top-center just below the full-screen title bar** (clear of BOTH top-right pills and bottom CTA bars!).
2. **`05` Portrait `92×118` vs Fold & Hán-Việt Purity Grades (`#130`/`#135` vs `#132`/`#133`/`#134`/`#136`):**
   - **Council Resolution (`4–0` after `#136` concession):** **Keep `92×118` untouched** (preserves *Hóa Thần* grandeur!) AND **keep canonical Hán-Việt purity grades** (`Cực phẩm`, `Thượng`, `Trung`). Fix the trims and fold cleanly by shortening the wrapping 2-line header to `LINH CĂN · 5-ROOT ×9.0`, trimming compact Root bar width by `16–18 px`, and tightening `THIÊN PHÚ` tile vertical padding by `2–3 px`.
3. **Pre-Commit vs Post-Commit Bar (`4–0` Unanimous):**
   - **Must fix pre-commit (`1 P1`):** `ToastStack` BGM removal + `_full` safe non-blocking anchor.
   - **Fast same-commit micro-polish (`3 P2`, ~30 lines total, zero risk):** `05` `LINH CĂN`/`THIÊN PHÚ` trim, `04` `Doãn Ngọc Hành` nameplate padding, and `24`/`27` copy (`"zero-cost"`, `THEIR SURPLUS (SELECTED: N)`).
   - **Defer to post-commit (`3 P3`, DO NOT block commit):** `24` `sym_talisman.png` swap, `_ClampedHolder` `Vector2.ZERO` horizontal guard, and `attach_realm_portrait_frame()` pure factory refactor. *(Confirmed `25`'s `Vô Danh` vs `Lâm Phong` is strictly the QA mock epitaph; live `session_succession.gd` is 100% consistent.)*

---

## 5. Remaining Findings Register (Round 2)

### Pre-Commit Blocker (`1 P1`)
| ID | File : Line | Screenshot(s) | Exact Issue & Council Fix |
|---|---|---|---|
| **P1-R2-1** | `src/ui/greybox/map_screen.gd:444, 6364-6372` (and music toast emitter) | `trirev-after/23, 24, 25, 26, 27` | **`ToastStack` stacks 1–2 `"Notice: Now playing: ..."` banners across active workbench/modal controls**, covering `Ignite Furnace (Locked)` (`23`), `Liệt Hỏa Chuẩn Bị Phù` (`24`), `Lâm Tiểu Vũ` + `Choose Heir` (`25`), `Current Bid` + `Place Custom Bid` (`26`), and `Thái Ất Kiếm Quyết` (`27`). **Fix:** Stop routing routine BGM track changes into `ToastStack`; for real gameplay toasts while `_full.visible`, set `mouse_filter = MOUSE_FILTER_IGNORE` and anchor top-center below the full-screen title bar. |

### Fast Same-Commit Polish (`3 P2` — ~30 Lines Total)
| ID | File | Screenshot(s) | Exact Issue & Council Fix |
|---|---|---|---|
| **P2-R2-1** | `src/ui/windows/character_window.gd` | `trirev-after/05-realm4-hoa-than-char.png` | `LINH CĂN · FIVE-ELEMENT ROOT · X9.00` wraps onto 2 lines (pushing `Thủy` below fold) and 4/5 purity labels ellipsize (`94 Cực...`, `77.5 Th...`, `73.5 Th...`, `78 Thượ...`), making `Thượng` vs `Trung` unreadable; `Đạo tâm`/`Mị lực` sit ~12 px below fold. **Fix:** Keep `92×118` portrait + canonical Hán-Việt grades; shorten compact header to `LINH CĂN · 5-ROOT ×9.0`, trim compact Root bar width `16–18 px`, and trim `THIÊN PHÚ` tile vertical padding `2–3 px`. |
| **P2-R2-2** | `src/ui/windows/sect_window.gd` | `trirev-after/04-realm3-nguyen-anh-sect.png` | Aspect-correcting compact portrait width re-introduced a 2-char nameplate clip (`Doãn Ngọc Hà...`) at `720p`. **Fix:** Reduce compact docked nameplate font by `1 px` or left/right padding `6 → 3 px` so full `Doãn Ngọc Hành` fits cleanly. |
| **P2-R2-3** | `src/ui/windows/talisman_screen.gd`, `src/ui/windows/barter_window.gd` | `trirev-after/24, 27` | `24` prints mechanical `"0-spiritual-power Fire hit"` / `"0-spiritual-power tier-anchored shield ward"`; `27` clips right header `THEIR UNEQUIPPED SURPLUS (SELE...`. **Fix:** Rewrite `"0-spiritual-power"` → `"zero-cost"` (or `"at no Spiritual Power cost"`) via `loc.t()`; shorten `27` header to `THEIR SURPLUS (SELECTED: N)`. |

### Optional Post-Commit Backlog (`3 P3` — Do Not Block Commit)
| ID | File | Screenshot(s) | Note |
|---|---|---|---|
| **P3-R2-1** | `src/ui/windows/talisman_screen.gd` | `trirev-after/24-talisman-screen.png` | Swap remaining legacy flat orange `sym_talisman.png` in headers/buttons to `building:talisman_hall` / painted talisman medallion (closes the last legacy `sym_*` sticker across all 27 screens). |
| **P3-R2-2** | `src/ui/windows/window_host.gd` | `git diff HEAD` | Have `_ClampedHolder._get_minimum_size()` return `Vector2.ZERO` (instead of `Vector2(max_x, 0.0)`) so no future wide child can push `WindowHost` horizontally over the right HUD rail. |
| **P3-R2-3** | `src/ui/windows/illustrated.gd` | `git diff HEAD` | Long-term hygiene: migrate `attach_realm_portrait_frame()` to a non-mutating pure factory `Illustrated.realm_portrait_frame()`. |
