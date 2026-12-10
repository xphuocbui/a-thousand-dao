# Phase 1 Art, Iconography & Asset Pipeline Audit — Vic3/EU5 Inline Symbol & Eye-Candy UI Overhaul

- **Date:** 2026-12-11
- **Branch:** `feat/ui-ux-windows-symbols-eyecandy`
- **Scope:** Art Bible compliance rules, UI JSON/theme kit audit, full on-disk icon & UI furniture inventory (with pixel/alpha verification), `tools/asset-pipeline/` workflow & environment check, canonical `UiSymbols` taxonomy (Tier A immediate wiring vs. Tier B creation), and hybrid zero-waste production plan.

---

## 1. Executive Summary & Critical Findings

The project already possesses a massive painted asset library (**2,337+ icon PNGs**, **22 UI furniture PNGs**, **55 Great Project banners**, **18 map symbols**, and **4 Đạo Đồ WebP atlases**), yet **zero `RichTextLabel` widgets in `src/ui/` currently render inline `[img]` symbols** (`0` occurrences across the entire `src/ui/` tree). Virtually all tooltips, breakdown rows, event texts, item cards, and window headers are plain text or underlined text links.

### Top 7 Actionable Findings
1. **Live Missing-Asset Bug:** `res://assets/icons/ui/achievement_earned.png` is hardcoded in `src/ui/hud/toast_stack.gd:23` and `src/ui/windows/codex_window.gd:16`, but **does not exist on disk** (falls back to magenta `PlaceholderArt` stripes).
2. **3 Z2 Window Buttons Have No Medallion Icons:** `assets/data/ui_windows.json` defines 12 Z2 window buttons, of which `quests` (`J`), `news` (`N`), and `codex` (`X`) lack `win_*.png` medallions.
3. **Vitals & Elements Reuse Stand-In Icons:** `ui_windows.json` maps `illustrated.vital_icons` to top-bar HUD stand-ins (`health -> res_lifespan`, `linh_luc -> res_cultivation`, `than_thuc -> res_renown`, `vitality -> res_rating`), and `illustrated.element_icons` covers only the 5 base elements via `status/buff_*.png`.
4. **Existing Procedural Element Chip Renderer (`RosewoodTheme`):** `src/ui/theme/rosewood_theme.gd:41-99, 779-935` already defines all **11 canonical Art Bible §7.5 element hues**, distinct geometric shapes, and Okabe-Ito `red_green` colorblind swaps, rendered as a binary `20×20` procedural `ImageTexture`. Replacing or upgrading this with supersampled `64×64` antialiased PNG emblems unlocks crisp `[img]` inline rendering inside `RichTextLabel` tooltips and headers while maintaining 100% WCAG/CB compliance.
5. **Resolution & Alpha Inconsistencies to Watch:**
   - 6 icons in `assets/icons/ui/` (`status_combat`, `status_lock`, `status_shield`, `status_star`, `status_warn`, `zoom_fit`) are only **`32×32` RGBA** (soft at 150% `UiScale` / 1440p+), while the other 37 are `128×128` RGBA.
   - `assets/icons/ties/*.png` (`64×64` RGBA, 11 files) are downscaled near-duplicates (mean pixel diff `4.16/255`) of `assets/icons/ui/tie_*.png` (`128×128` RGBA). Always prefer the `128×128` copies for inline/card wiring.
   - `assets/icons/status/`: the 16 active combat element buffs/debuffs are `128×128` transparent RGBA cutouts, while the 2 inactive entries (`buff_ice.png`, `debuff_water.png`) and all 8 `element_*.png` are `256×256` opaque RGB squares.
   - `assets/icons/trade_goods/`: **45** are clean `128×128` transparent RGBA cutouts; **17** older herb/material entries are `128×128` opaque RGB squares.
6. **Zero Decorative Chrome Beyond Basic Frames:** `assets/ui/` has 6 nine-slice primitives (`frame_window`, `frame_board`, `card_tooltip`, `plaque_wood`, `plaque_cinnabar`, `bar_trough`) + 4 top-bar pieces + 2 procedural textures, but **zero ornamental section dividers, filigree rules, corner flourishes, realm crest sockets, rarity ribbons, or tooltip lock pins** (`Illustrated.inset` currently draws a plain `1px ColorRect`).
7. **Pipeline Ready & Ultra-Low Cost:** Python `PIL` (`13.0.0`), `numpy` (`2.5.5`), and `OPENAI_API_KEY` (present in environment; value unprinted) are all available. A hybrid strategy (supersampled PIL/numpy vector-enamel generator for `64×64` inline symbols + `gpt-image-2.6-sunburst` `quality="low"` for hero realm crests, missing window medallions, and an ornament sheet) delivers the entire Vic3/EU5 visual overhaul for **~$0.14–$0.22 USD total**.

---

## 2. Art Bible Constraints & Design Rules (`design/art/art-bible.md`)

Every new inline symbol, medallion, and ornament **must** obey the approved Rosewood Campaign Table visual language:

### 2.1 Primary Palette & Hard Bans (§4)
| Token | Hex | Approved Use | Hard Restrictions |
|---|---|---|---|
| **Rosewood** | `#2A1A12` (texture limit `#40291B`) | Window frames, top bar, fight board, name plaques | Never lighter than `#40291B` under text; never standalone backing for Water/Darkness chips |
| **Brass** | `#C9A25A` | Fittings, rims, dividers, headings **on wood** | **BANNED on parchment** (`1.5:1` contrast — use Gilt `#5E4316`); **NEVER a bar fill** |
| **Parchment** | `#E3D4AE` (texture limit `#D8C7A0`) | All reading surfaces (windows, tooltips, cards) | Never darker than `#D8C7A0` under text |
| **Iron-Gall Ink** | `#2B2118` | All body text & numbers on parchment (`9.4–10.0:1`) | Polarity numbers stay in ink or dark semantic ramp (`#14523B` / `#84191B`) |
| **Bone** | `#E8D9B5` | Body text on wood (`9.7–12.0:1`) & cinnabar buttons (`7.0:1`) | — |
| **Cinnabar** | `#84191B` | **Commit buttons ONLY** (End turn, event choices) + underlined terms on parchment | **BANNED on wood** (`1.9:1` — use light cinnabar `#E88A78`); never use for ordinary buttons |
| **Gilt** | `#5E4316` | Section headings, brass accent text on parchment (`5.5–6.0:1`) | — |
| **Element Chip Backing** | `#0B0D10` + `#1E2227` border | Mandatory dark backing for all 11 §7.5 element symbols | Required so Water `#2A50E0` (`>= 3.08:1`) and Darkness `#8A3AB8` pass WCAG non-text contrast |

### 2.2 Semantic, Rarity & Accessibility Rules (§4, §7.4–§7.6)
- **Rarity Ladder (Item names & rims only — rarity word always shown):**
  1. `Phàm`: `#2B2118` (ink)
  2. `Hạ`: `#14523B` (jade)
  3. `Trung`: `#1F4580` (lapis)
  4. `Thượng`: `#5E2A84` (amethyst)
  5. `Cực`: `#5E4316` (gilt)
  6. `Thánh`: `#7A1030` (wine)
  *(Colorblind swap defined in `RosewoodTheme.RARITY_COLORS_PAPER_CB`.)*
- **Semantic Polarity:** Buff/gain `#5BD66B` vs. debuff/loss `#E5384F` on dark surfaces; on parchment use halos + `▲`/`▼` glyphs or dark semantic ink (`#14523B` / `#84191B`, CB `#1B5A8C` / `#8F3500`).
- **Mandatory Backup Cues (Never Color Alone):**
  - Lifespan warning (`#E0A040` / `#6E4600`) **always paired with an hourglass icon**.
  - Ward shield (`#7AB8D8`) **hatched with chamfered end cap** to separate from `linh lực` (`#4A8CE6`).
  - Gain / loss **always paired with `▲`/`▼` or `+/−`**; danger adds a **warning triangle**.
  - Elements & damage types **always carry a distinct geometric silhouette** (Palette v2, §7.5, F8 completed 2026-12-04):
    - `kim` Metal `#FFFFFF` (ingot, strictly silver-white — NO gold!)
    - `moc` Wood `#22B07A` (leaf)
    - `thuy` Water `#2A50E0` (drop)
    - `hoa` Fire `#FF7A1A` (flame)
    - `tho` Earth `#B47A40` (3-peak mountain)
    - `bang` Ice `#C8F8FF` (6-point crystal)
    - `loi` Thunder `#B060FF` (lightning bolt)
    - `phong` Wind `#B5F5E0` (3 wind curls)
    - `quang` Light `#FFFBE0` (radiant sun)
    - `am` Darkness `#8A3AB8` (crescent moon)
    - `hon_don` Chaos `#C02CA8` (vortex spiral)
    - Damage-type additions: Physical `#BFB39A`, Force `#E58FB5`, Soul `#CFC4FF`.
- **UI Furniture & Motion (§7.10–§7.15, §8.1–§8.7):**
  - Side frame border budget `8 px` at `1280×720`; carved lattice (`hồi văn`) in title bars & corners only; **never place ornament behind body text**.
  - States (hover, pressed, selected, disabled, focus) are drawn in-engine, **never baked into textures**.
  - Nine-slice UI chrome pieces must export both `2×` (`foo.png`) and `1×` (`foo_1x.png`) copies because Godot `StyleBoxTexture` renders fixed margins at the texture's own pixel size (`assets/ui/kit.json`).
  - Format: `PNG`, sRGB, 8-bit `RGBA`, straight alpha, no embedded ICC profile, lowercase `snake_case` ASCII filenames, **border alpha `0` on transparent medallions/symbols** (`10–12%` padding so bilinear/LANCZOS downscaling never clips edges).
  - Typography: Cormorant Garamond SemiBold (`>= 20 px` only), Literata upright/italic + `tnum` tabular numerals for all numbers (`assets/fonts/`).

---

## 3. UI Data & Theme Integration Audit

| File | Current Coverage | Gaps for Vic3/EU5 Inline Symbols & Eye-Candy |
|---|---|---|
| `assets/data/ui_hud.json` | Topbar kit (4 textures, 6 `res_*`, 4 `season_*`), `link_styles` (wood + `paper` overrides), `fight_screen` (all status/counter/stance/effect mappings), `theme` palette + variable fonts + `noto_symbols2_subset.ttf`. | No `symbols` registry; `link_styles` only styles text color/bold/italic/underline without inline icon prefixing. |
| `assets/data/ui_windows.json` | `illustrated.element_icons` (5 base elements -> `status/buff_*.png`), `vital_icons` (4 top-bar stand-ins), `talent_icons` (6 `tp_*.png`), `tie_kinds` (11 `ties/*.png` 64px), `window_buttons.list` (12 buttons). | Missing `icon` on `quests`, `news`, `codex`; `element_icons` missing 6 elements (`bang`, `loi`, `phong`, `quang`, `am`, `hon_don`); `vital_icons` lack dedicated HP/Qi/Spiritual-Sense glyphs; `tie_kinds` points to 64px `ties/` instead of 128px `ui/tie_*`. |
| `assets/ui/kit.json` | 6 nine-slice pieces (`frame_board`, `frame_window`, `plaque_wood`, `plaque_cinnabar`, `bar_trough`, `card_tooltip`), all with `2×` + `_1x`. | No decorative dividers, section header ribbons, corner flourishes, realm crest frames, rarity ribbons, or tooltip lock pin. |
| `assets/data/ui_terms.json` | 11 glossary `terms` + 8 `wiki` entries using `[[key\|shown words]]`. | Zero inline symbol references; adding automatic term-key -> symbol resolution in `TooltipLayer` / `LinkStyle` turns every `[[linh_thach\|...]]`, `[[canh_gioi\|...]]`, `[[tho_nguyen\|...]]` into an inline-iconized Paradox tooltip automatically. |
| `src/ui/` (`RichTextLabel` audit) | 9 scripts use `RichTextLabel` (`fight_log_view.gd`, `fight_screen.gd`, `item_card_view.gd`, `province_window.gd`, `text_panel.gd`, `window_ui_helpers.gd`, `centre_window.gd`, `rosewood_theme.gd`, `debug_console.gd`). | **0 uses of `[img` BBCode** anywhere in `src/ui/`. `TooltipLayer` currently renders body segments as plain `Label` + `LinkButton` nodes in a flow/column; adding an inline `TextureRect` chip or `RichTextLabel` `[img]` helper unlocks Vic3/EU5 density globally. |

---

## 4. Full On-Disk Asset Inventory & Pixel/Alpha Verification

Measured directly with Python Pillow (`13.0.0`) + `numpy` (`2.5.5`) across all asset directories:

| Directory | Count | Pixel Size(s) | Mode | Alpha / Cutout Quality | Notes & Inline Usability |
|---|---:|---|---|---|---|
| `assets/icons/hud/` | **10** | `128×128` (10) | RGBA (10) | **Clean 0-alpha border** (`38–39%` trans, `bmax=0`) | Gold-standard medallions (`cut_topbar.py` validated). 6 `res_*` + 4 `season_*`. Ready for immediate `[img]` inline use. |
| `assets/icons/ui/` (medallions) | **37** | `128×128` (37) | RGBA (37) | Circular mask (`26%` trans, corners `0`, `bmax=5` AA rim) | `bubble_*` (6), `prov_*` (3), `sect_*` (2), `tie_*` (11), `tp_*` (6), `win_*` (9). Great inline & header medallions. |
| `assets/icons/ui/` (mini status) | **6** | **`32×32` (6)** | RGBA (6) | Rounded square (`4.7%` trans, `bmax=19`) | `status_combat`, `status_lock`, `status_shield`, `status_star`, `status_warn`, `zoom_fit`. **Low-res for 150% scale** — upgrade to `64×64`. |
| `assets/icons/ties/` | **11** | `64×64` (11) | RGBA (11) | Circular mask (`24.6%` trans, `bmax=7`) | Near-duplicate half-res copies of `ui/tie_*.png`. Prefer `ui/tie_*.png`. |
| `assets/icons/buildings/` | **21** | `128×128` (21) | RGBA (21) | Beveled brass square (`3%` rounded corner trans) | Full EU4-style province buildings (`alchemy_hall`..`warding_wall`). Great for province/abode cards & tooltips. |
| `assets/icons/wards/` | **17** | `256×256` (16), `96×96` (1) | RGB (16), RGBA (1) | Opaque painted tiles (`ward_default` 96px RGBA) | Combat ward slots & inspect tooltips. |
| `assets/icons/insects/` | **8** | `128×128` (8) | RGB (8) | Opaque painted tiles | All 8 canonical Spirit Insect species (`bich_doc`..`xich_diem`). |
| `assets/icons/status/` — `buff_*` | **9** | `128×128` (8), `256×256` (1) | RGBA (8), RGB (1) | 8 clean cutouts (`46–80%` trans, `bmax=0`); **`buff_ice` opaque RGB** | Active 8 combat buffs are transparent cutouts; `buff_ice` unused in `combat_engine.json`. |
| `assets/icons/status/` — `debuff_*` | **9** | `128×128` (8), `256×256` (1) | RGBA (8), RGB (1) | 8 clean cutouts (`54–70%` trans, `bmax=0`); **`debuff_water` opaque RGB** | Active 8 combat debuffs are transparent cutouts; `debuff_water` unused in `combat_engine.json`. |
| `assets/icons/status/` — `element_*` | **8** | `256×256` (8) | RGB (8) | Opaque dark squares (`0%` trans) | Only 8 elements (`earth, fire, ice, metal, thunder, water, wind, wood`); missing `quang`, `am`, `hon_don`. |
| `assets/icons/status/` — `status_*` | **13** | `256×256` (13) | RGB (13) | Opaque painted tiles | All 13 combat statuses (`bleed`, `corpse_rot`, `exposed`, `heavy_breath`, `leaking_ward`, `qi_disruption`, `sealed_meridian`, `silence`, `slackened_soul`, `slowed_time`, `stagnation`, `sundered`, `withering`). |
| `assets/icons/status/` — `stance_*` | **12** | `256×256` (12) | RGB (12) | Opaque painted tiles | 12 combat stances (`brazier`..`swallow`). |
| `assets/icons/status/` — `counter_*` | **29** | `256×256` (29) | RGB (29) | Opaque painted tiles | 29 build counters (`afterimage`..`twin`). |
| `assets/icons/status/` — `effect_*` | **85** | `256×256` (85) | RGB (85) | Opaque painted tiles | 85 build/trigger effects (`ageless_pine`..`written_in_the_ledger`). |
| `assets/icons/trade_goods/` | **62** | `128×128` (62) | **RGBA (45), RGB (17)** | 45 clean cutouts (`36–71%` trans, `bmax=0`); **17 opaque RGB** | Includes 9 `class_*` (`herb1..3`, `ore1..2`, `beast1..2`, `special1..2`) + 53 goods. The 17 opaque RGB herbs (`bach_kim_hoa`, `dia_nhu_sam`, etc.) look boxed on parchment unless framed or keyed. |
| `assets/icons/traits/` | **157** | `128×128` (157) | RGBA (157) | Circular medallions (`26%` trans, `bmax=5`) | Complete personality/callings/fate/gained set with `index.json` metal-rim grouping. |
| `assets/icons/items/` | **884** | `128×128` (884) | RGB (884) | Opaque painted tiles | `named_` (731), `pill_` (34), `artifact_` (32), `herb_` (28), `material_` (25), `treasure_` (14), `talisman_` (13), `cong_` (6), `diagram_` (1). |
| `assets/icons/arts/` | **664** | `128×128` (664) | RGB (664) | Opaque painted tiles (Palette v2 F8 verified) | Full combat arts catalogue. |
| `assets/icons/techniques/` | **295** | `128×128` (295) | RGB (295) | Opaque painted tiles | Full công pháp manual catalogue. |
| `assets/icons/dao_do/game/` | **4 sheets** | WebP atlases + `icons.json` | WebP | Framed tree node sheets | Used by `DaoDoCanvas`; 7,276-node icon mapping. |
| `assets/map/symbols/` | **18** | `128×128` (18) | RGBA (18) | Cutout Style-G silhouettes w/ soft shadow | 8 settlement kinds (`great_seat`, `minor_seat`, `city`, `town`, `market`, `village`, `mine`, `sect_hall`) + 10 `gp_*` landmarks. |
| `assets/ui/` | **22** | Mixed `2×` + `_1x` | RGBA (20), RGB (2) | `bars/` (2), `frames/` (6), `plaques/` (4), `textures/` (2 @ 512²), `topbar/` (8) | Complete core furniture kit (`kit.json`), zero ornamental dividers/flourishes yet. |
| `assets/illustrations/great_projects/` | **55** | `640×256` (55) | RGB (55) | 2.5:1 panoramic banners | 10 projects × base + stages `s0..s4`. |

---

## 5. Asset Pipeline & Environment Audit (`tools/asset-pipeline/`)

### 5.1 Environment Availability (No Secrets Printed)
- **Python Pillow (`PIL`):** Available (`13.0.0`)
- **NumPy (`numpy`):** Available (`2.5.5`)
- **`OPENAI_API_KEY`:** Present in `os.environ` (`True`; Windows HKCU fallback also supported by repo scripts)
- **External SDKs (`openai`, `cairosvg`, `skimage`, `scipy`):** Not installed — **all repo scripts use Python stdlib `urllib.request` + `PIL` + `numpy` directly** (zero dependency installs needed).

### 5.2 Proven Repo Generation Patterns & Standing Policy
1. **Standing Model & Quality Policy (enforced in latest pipelines: `paint_remaining_places.py`, `batch_paint_tiles.py`, `gen_daodo_halos_openai.py`, VFX generators):**
   - Endpoint: `POST https://api.openai.com/v1/images/generations` (never `/v1/images/edits`).
   - Model: **`gpt-image-2.6-sunburst`** (legacy icon scripts used `gpt-image-2`; new runs should default to `gpt-image-2.6-sunburst`).
   - Quality: **`quality="low"` ONLY** (standing user rule `image-quality-low`: never `medium` or `high` without explicit approval).
   - Pricing benchmarks recorded in repo scripts:
     - `1024×1024` `quality="low"`: **`~$0.006–$0.011` / image**
     - `1536×1024` `quality="low"`: **`~$0.015` / image**
2. **Medallion Masking (`gen_ui_icons.py`, `gen_traits.py`):**
   - Prompts paint a round brass-rimmed dark ink-blue enamel medallion on pure black (`#000000`).
   - Post-process resizes to `128×128` RGBA and applies an antialiased `512×512 -> 128×128` circular alpha mask `(10, 10, 502, 502)`. *(Note: tightening the circle by ~2–4px or zeroing outer border pixels eliminates the `bmax=5` fringe.)*
3. **Chroma-Key Cutout (`cut_topbar.py`, `cut_kit.py`, `gen_trade_goods_icons.py`, `gen_combat_status_icons.py`):**
   - Because OpenAI `gpt-image-2*` rejects `background="transparent"` (HTTP 400), floating symbols and UI chrome sheets are generated on a flat opposing chroma color (`#00FF00` green, `#FF00FF` magenta, or `#0000FF` blue), despilled, border-seeded keyed, trimmed (`alpha > 16`), and centered with `~10–12%` transparent margin (`112×112` inside `128×128`, border alpha `0`).
4. **Nine-Slice UI Furniture (`cut_kit.py`, `cut_topbar.py`):**
   - Outputs both `2×` (`foo.png`) and `_1x` (`foo_1x.png`) textures and writes pixel margins to `assets/ui/kit.json`.
   - `remap_paper()` clamps painted parchment luminance strictly into `#D8C7A0`–`#E3D4AE`.

---

## 6. Canonical Inline Symbol Taxonomy (`UiSymbols`)

### 6.1 Proposed Engine Architecture (`UiSymbols`)
Create a single data-driven registry **`assets/data/ui_symbols.json`** backed by **`src/ui/theme/ui_symbols.gd`** (`class_name UiSymbols`):
- `UiSymbols.tex(id: String, cb: bool = false) -> Texture2D` — cached once, zero per-frame alloc, swaps `_cb` variant automatically when `colourblind == "red_green"`.
- `UiSymbols.path(id: String, cb: bool = false) -> String` — resolves `res://...` for both static symbols and dynamic domain prefixes (`elem:`, `realm:`, `trait:`, `building:`, `status:`, `ward:`, `good:`, `item:`, `art:`, `tech:`, `insect:`).
- `UiSymbols.bb(id: String, px: int = 18, cb: bool = false) -> String` — emits `[img=<px>x<px>]<res://...>[/img]` for `RichTextLabel` (with optional `UiScale` sizing and clean plain-text fallback when missing).
- `UiSymbols.inline_chip(id: String, text: String, px: int = 18, cb: bool = false) -> HBoxContainer` — lightweight inline icon + label pair for non-BBCode headers, stat rows, and buttons.
- **Automatic Term-Link Iconization:** Map `ui_terms.json` term keys (`linh_thach`, `linh_khi`, `dong_phu`, `tu_vi`, `dot_pha`, `binh_canh`, `canh_gioi`, `luyen_khi`, `tho_nguyen`, `mua`, `linh_can`) to `UiSymbols` IDs so `TooltipLayer` and rich text blocks automatically prefix highlighted concepts with their `16–18px` inline emblem — instant Victoria 3 / EU5 nested-tooltip readability without rewriting prose!

---

### 6.2 Tier A — Already On Disk (Wire Immediately, `$0` Cost)

#### A1. Core HUD Resources & Seasons (`assets/icons/hud/`, `128×128` RGBA, border-clean)
| `symbol_id` | Asset Path | Primary Inline Contexts |
|---|---|---|
| `linh_thach` / `spirit_stone` | `res://assets/icons/hud/res_linh_thach.png` | Costs, prices, upkeep, market, barter, auction, fuel, treasury |
| `lifespan` / `tho_nguyen` | `res://assets/icons/hud/res_lifespan.png` | Lifespan readouts, aging, pills, lifespan-cost effects |
| `cultivation` / `tu_vi` | `res://assets/icons/hud/res_cultivation.png` | Tu Vi progress, qi density, cultivation speed, focus gain |
| `rating` / `combat_rating` | `res://assets/icons/hud/res_rating.png` | Power rating, rankings, duel comparison, preflight |
| `renown` / `danh_vong` | `res://assets/icons/hud/res_renown.png` | Renown, fame, faction standing, social weight |
| `sect_contrib` / `cong_hien` | `res://assets/icons/hud/res_sect.png` | Sect contribution, pavilion prices, sect missions |
| `season_spring` | `res://assets/icons/hud/season_spring.png` | Date cartouche, calendar, herb cycles, news timestamps |
| `season_summer` | `res://assets/icons/hud/season_summer.png` | Date cartouche, calendar, seasonal events |
| `season_autumn` | `res://assets/icons/hud/season_autumn.png` | Date cartouche, calendar, auctions, harvest |
| `season_winter` | `res://assets/icons/hud/season_winter.png` | Date cartouche, calendar, seclusion/upkeep |

#### A2. Six Core Attributes — Thiên Phú (`assets/icons/ui/`, `128×128` RGBA)
| `symbol_id` | Asset Path | Label (VI / EN) |
|---|---|---|
| `tp_ngo_tinh` | `res://assets/icons/ui/tp_ngo_tinh.png` | Ngộ Tính / Comprehension |
| `tp_can_cot` | `res://assets/icons/ui/tp_can_cot.png` | Căn Cốt / Physique |
| `tp_than_hon` | `res://assets/icons/ui/tp_than_hon.png` | Thần Hồn / Soul Strength |
| `tp_khi_van` | `res://assets/icons/ui/tp_khi_van.png` | Khí Vận / Fortune |
| `tp_dao_tam` | `res://assets/icons/ui/tp_dao_tam.png` | Đạo Tâm / Dao Heart |
| `tp_mi_luc` | `res://assets/icons/ui/tp_mi_luc.png` | Mị Lực / Presence |

#### A3. Eleven Relationship Ties (`assets/icons/ui/`, `128×128` RGBA — prefer over 64px `ties/`)
| `symbol_id` | Asset Path | Tie Kind |
|---|---|---|
| `tie_kin` | `res://assets/icons/ui/tie_kin.png` | Thân tộc (Kin) |
| `tie_master` | `res://assets/icons/ui/tie_master.png` | Sư phụ (Master) |
| `tie_disciple` | `res://assets/icons/ui/tie_disciple.png` | Đồ đệ (Disciple) |
| `tie_ket_nghia` | `res://assets/icons/ui/tie_ket_nghia.png` | Kết nghĩa (Sworn Sibling) |
| `tie_dao_lu` | `res://assets/icons/ui/tie_dao_lu.png` | Đạo lữ (Dao Companion) |
| `tie_companion` | `res://assets/icons/ui/tie_companion.png` | Đồng hành (Companion) |
| `tie_friend` | `res://assets/icons/ui/tie_friend.png` | Bằng hữu (Friend) |
| `tie_rival` | `res://assets/icons/ui/tie_rival.png` | Đối thủ (Rival) |
| `tie_debt` | `res://assets/icons/ui/tie_debt.png` | Ân tình (Debt of Gratitude) |
| `tie_enmity` | `res://assets/icons/ui/tie_enmity.png` | Thù hận (Enmity) |
| `tie_feud` | `res://assets/icons/ui/tie_feud.png` | Huyết thù (Blood Feud) |

#### A4. Province, Sect, Map Bubble & Window Medallions (`assets/icons/ui/`, `128×128` RGBA)
| `symbol_id` | Asset Path | Context |
|---|---|---|
| `prov_pop` | `res://assets/icons/ui/prov_pop.png` | Province population |
| `prov_dev` | `res://assets/icons/ui/prov_dev.png` | Province development / site tier |
| `prov_access` | `res://assets/icons/ui/prov_access.png` | Province market access / route |
| `sect_founded` | `res://assets/icons/ui/sect_founded.png` | Sect founding / heritage / stele |
| `sect_members` | `res://assets/icons/ui/sect_members.png` | Sect headcount / disciples / roster |
| `bubble_abode` | `res://assets/icons/ui/bubble_abode.png` | Abode quick action / home indicator |
| `bubble_explore` | `res://assets/icons/ui/bubble_explore.png` | Exploration / site discovery |
| `bubble_market` | `res://assets/icons/ui/bubble_market.png` | Market / trade action |
| `bubble_people` | `res://assets/icons/ui/bubble_people.png` | Local NPCs / social encounters |
| `bubble_sect` | `res://assets/icons/ui/bubble_sect.png` | Sect hall / sect services |
| `bubble_work` | `res://assets/icons/ui/bubble_work.png` | Works / crafting / labor |
| `win_character` | `res://assets/icons/ui/win_character.png` | Character window header & Z2 button |
| `win_inventory` | `res://assets/icons/ui/win_inventory.png` | Inventory window header & Z2 button |
| `win_relationships` | `res://assets/icons/ui/win_relationships.png` | Relationships window header & Z2 button |
| `win_sect` | `res://assets/icons/ui/win_sect.png` | Sect window header & Z2 button |
| `win_provinces` | `res://assets/icons/ui/win_provinces.png` | Province window header & Z2 button |
| `win_rankings` | `res://assets/icons/ui/win_rankings.png` | Rankings window header & Z2 button |
| `win_places` | `res://assets/icons/ui/win_places.png` | Places window header & Z2 button |
| `win_dao_do` | `res://assets/icons/ui/win_dao_do.png` | Đạo Đồ window header & Z2 button |
| `win_abode` | `res://assets/icons/ui/win_abode.png` | Cave Abode window header & Z2 button |

#### A5. Existing Micro-Status, Map Settlements & Trade Good Classes
- **Micro-status (`assets/icons/ui/`, currently `32×32` — wire now, upgrade to `64×64` in Tier B):** `status_combat`, `status_lock`, `status_shield`, `status_star`, `status_warn`, `zoom_fit`.
- **Map Place Kinds (`assets/map/symbols/`, `128×128` RGBA):** `place_great_seat`, `place_minor_seat`, `place_city`, `place_town`, `place_market`, `place_village`, `place_mine`, `place_sect_hall`, plus 10 `gp_<kind>`.
- **Trade Good Classes (`assets/icons/trade_goods/`, `128×128` RGBA cutouts):** `good_herb1`, `good_herb2`, `good_herb3`, `good_ore1`, `good_ore2`, `good_beast1`, `good_beast2`, `good_special1`, `good_special2`.
- **Dynamic Prefix Resolvers (2,200+ assets, zero manual table bloat):**
  - `buff:<elem>` -> `assets/icons/status/buff_<elem>.png` (8 transparent RGBA cutouts; skip `ice`)
  - `debuff:<elem>` -> `assets/icons/status/debuff_<elem>.png` (8 transparent RGBA cutouts; skip `water`)
  - `status:<id>` / `stance:<id>` / `counter:<id>` / `effect:<id>` -> `assets/icons/status/<prefix>_<id>.png` (139 tiles)
  - `ward:<id>` -> `assets/icons/wards/ward_<id>.png` (17 tiles)
  - `building:<id>` -> `assets/icons/buildings/<id>.png` (21 tiles)
  - `insect:<id>` -> `assets/icons/insects/<id>.png` (8 tiles)
  - `trait:<id>` -> resolved via `assets/icons/traits/index.json` (157 medallions)
  - `trade_good:<id>` -> `assets/icons/trade_goods/<id>.png` (62 icons)
  - `item:<id>` / `art:<id>` / `tech:<id>` -> `assets/icons/{items,arts,techniques}/...` (1,843 tiles)

---

### 6.3 Tier B — Missing High-Frequency Inline Symbols & Eye-Candy Ornaments

#### B1. 11 Canonical Element Emblems (+ Colorblind Swaps = 22 files)
- **Folder:** `assets/icons/symbols/elem_<id>.png` & `elem_<id>_cb.png` (`64×64` RGBA, rendered at `256×256` 4× supersampled)
- **Grammar (Art Bible §7.5 & `RosewoodTheme`):** Rounded dark-obsidian enamel tile (`#0B0D10`) with 2px inner glow/rim in exact §7.5 hue, crisp `#F4F1E8` luminous core silhouette, thin `#1E2227` outer bevel, `6%` transparent margin (`border alpha == 0`).
- **IDs (11 canonical + 2 optional variant roots):**
  1. `elem_kim` (Metal — `#FFFFFF`, forged ingot)
  2. `elem_moc` (Wood — `#22B07A`, upright leaf)
  3. `elem_thuy` (Water — `#2A50E0`, water drop)
  4. `elem_hoa` (Fire — `#FF7A1A`, twin-lick flame)
  5. `elem_tho` (Earth — `#B47A40`, 3-peak mountain)
  6. `elem_bang` (Ice — `#C8F8FF`, 6-point frost crystal)
  7. `elem_loi` (Thunder — `#B060FF`, jagged lightning bolt)
  8. `elem_phong` (Wind — `#B5F5E0`, 3 flowing wind curls)
  9. `elem_quang` (Light — `#FFFBE0`, radiant 4-ray sun)
  10. `elem_am` (Darkness — `#8A3AB8`, crescent moon)
  11. `elem_hon_don` (Chaos — `#C02CA8`, vortex spiral)
  - *(Optional bonus for Linh Căn variant display in Character/Wiki: `elem_huyet` Blood `#C04040` crimson droplet + `elem_hu_khong` Void `#7A6BE0` fractured ring, matching `character_elements.json`.)*
- **Also add 3 Damage-Type badges (`64×64` RGBA):** `dmg_physical` (`#BFB39A` steel blade/impact), `dmg_force` (`#E58FB5` concentric shockwave ring), `dmg_soul` (`#CFC4FF` spirit wisp/bell-wave) — completes Art Bible §7.5 & closes §7.8 **F7**!

#### B2. 5 Realm Crest Emblems (Hero Eye-Candy Medallions)
- **Folder:** `assets/icons/symbols/realm_<id>.png` (`128×128` RGBA, transparent outside ornate silhouette)
- **Usage:** Character header & breakthrough card, Rankings tier dividers, Sect elder/disciple badges, Relationships NPC cards, Event/Succession headers, Tooltips.
- **Canonical 5 Realms (`cultivation_realms.json`):**
  1. `realm_luyen_khi` (**Qi Refining / Luyện Khí**) — weathered bronze octagonal seal with swirling pale mist & a single nascent qi spark.
  2. `realm_truc_co` (**Foundation Establishment / Trúc Cơ**) — carved celadon-jade & bronze lotus terrace pillar anchoring condensed azure qi.
  3. `realm_ket_dan` (**Core Formation / Kết Đan**) — polished gilded brass medallion cradling a radiant golden-amber inner core orb (`Kim Đan`).
  4. `realm_nguyen_anh` (**Nascent Soul / Nguyên Anh**) — ornate imperial gold-and-lapis halo framing a serene luminous spirit-lotus & nascent soul aura.
  5. `realm_hoa_than` (**Deity Transformation / Hóa Thần**) — supreme celestial brass-and-ivory sovereign crest with cosmic starlight crown and twin cloud scrolls.

#### B3. Missing Window & Toast Medallions (`assets/icons/ui/`, `128×128` RGBA)
Matches `gen_ui_icons.py` exact brass-rimmed deep ink-blue enamel medallion style:
1. `achievement_earned.png` — **CRITICAL FIX** (already referenced by `toast_stack.gd` & `codex_window.gd`!): golden laurel & cinnabar-tasseled imperial jade seal.
2. `win_quests.png` — **Z2 gap (`J`)**: pinned imperial bounty edict scroll with a wax seal.
3. `win_news.png` — **Z2 gap (`N`)**: a flying messenger crane carrying a tied scroll above cloud curls.
4. `win_codex.png` — **Z2 gap (`X`)**: an ornate clasped ancient tome (`Thiên Thư`) with a subtle golden constellation on its cover.
5. *(Optional polish, +3)* `win_beasts.png` (carved spirit-beast crest), `win_economy.png` (brass balance scale & coin string), `win_wiki.png` (open scholar's ledger with brush).

#### B4. Core Combat, Cultivation & RPG Stat Inline Symbols (`assets/icons/symbols/sym_<id>.png`, `64×64` RGBA)
Designed specifically to stay **razor-sharp at `16–22 px` inline** on **both** `#E3D4AE` parchment and `#2A1A12` rosewood (dark charcoal-ink rim `#1A100B` + warm brass/enamel interior):

| Group | `symbol_id` (Count) | Visual Silhouette & Palette |
|---|---|---|
| **Vitals & Combat (11)** | `sym_hp` (Khí Huyết), `sym_qi` (Linh Lực), `sym_than_thuc` (Spiritual Sense), `sym_atk`, `sym_def`, `sym_speed`, `sym_crit`, `sym_penetration`, `sym_dodge`, `sym_regen`, `sym_ward` | Crimson blood-drop/heart (`#C04040`), sapphire qi-orb (`#4A8CE6`), luminous third-eye (`#CFC4FF`), crossed-or-single upright blade, iron buckler, winged swift-arrow, 4-point starburst strike, piercing arrow-through-plate, curving afterimage dash, sprouting emerald cross-leaf, **hatched chamfered ward shield (`#7AB8D8`)**. |
| **Cultivation & Fate (8)** | `sym_dao_mark`, `sym_mastery`, `sym_bottleneck`, `sym_breakthrough`, `sym_tribulation`, `sym_karma`, `sym_dan_doc`, `sym_heart_demon` | Glowing golden node-star, ascending 3-chevron brass seal, cracked stone gate/seal, shattering golden aura burst, violet storm-cloud + bolt, yin-yang fate wheel, murky green-violet poison vial, cracked crimson-violet mask. |
| **Craft & Domains (6)** | `sym_formation`, `sym_alchemy`, `sym_forge`, `sym_talisman`, `sym_beast`, `sym_insect` | Octagonal bagua array, 3-legged pill cauldron, smithing hammer & anvil, yellow brushed talisman slip, paw/tiger crest, horned beetle crest. |
| **World, Action & Meta (10)** | `sym_quest`, `sym_chronicle`, `sym_event`, `sym_odds`, `sym_cost`, `sym_reward`, `sym_time`, `sym_travel`, `sym_reputation`, `sym_sect_rank` | Wax-sealed scroll, bound annals quill, glowing diamond spark, 6-sided brass die, outgoing coin-arrow, open treasure coffer, **brass hourglass (Art Bible §4 mandatory!)**, compass/boot trail, laurel-hand opinion seal, tiered jade tablet. |
| **Item Kind Micro-Icons (4)** | `sym_scroll`, `sym_herb`, `sym_pill`, `sym_artifact` | Tied bamboo/paper scripture, 3-leaf spirit herb, glossy round elixir pill, gleaming jian-blade relic. |
| **Semantic & Upgrades (6 + 6)** | `sym_rarity_star`, `sym_positive_up`, `sym_negative_down`, `sym_warning`, `sym_check_ok`, `sym_cross_no` (+ `64×64` crisp replacements for `ui/status_combat`, `status_lock`, `status_shield`, `status_star`, `status_warn`, `zoom_fit`) | 5-point gilded star, crisp emerald/CB-blue `▲` chevron, crisp crimson/CB-vermilion `▼` chevron, amber exclamation triangle, jade checkmark seal, cinnabar cross seal. |

*(Total B4: **45** `64×64` inline symbols + **6** `64×64` HD upgrades for legacy `32×32` `ui/` icons = **51** crisp sprites.)*

#### B5. Ornate UI Chrome / Eye-Candy Furniture (`assets/ui/ornaments/`, `2×` + `_1x`, registered in `assets/ui/kit.json`)
| Asset | Export (`2×` / `_1x`) | Nine-Slice / Usage | Impact |
|---|---|---|---|
| `divider_brass_filigree.png` | `512×24` / `256×12` | 3-slice horizontal carved brass rule with central cloud-knot diamond | Replaces flat `1px ColorRect` inside `Illustrated.inset()` and tooltip section breaks across **all 20+ windows**. |
| `header_ribbon_wood.png` | `320×56` / `160×28` | Nine-slice carved rosewood & brass-beveled sub-header banner | Upgrades plain text section headers in Character, Sect, Province, Economy, Rankings, Codex. |
| `corner_flourish_brass.png` | `64×64` / `32×32` | Single top-left antique brass fretwork corner (mirrored 4× in engine via `flip_h`/`flip_v`) | Elevates portraits, Great Project banners, Event cards, and Hero modal frames with zero layout bloat. |
| `crest_socket_realm.png` | `160×160` / `80×80` | Ornate octagonal brass-and-lacquer emblem socket | Frames the 5 Realm Crests & Sect/Window hero medallions cleanly on parchment. |
| `rarity_ribbon_mask.png` | `128×36` / `64×18` | Neutral bone-white silk-and-brass nine-slice ribbon (`self_modulate` tinted in-engine by §4 rarity color) | One texture gives all 6 rarity tiers (Phàm..Thánh) authentic Vic3/CK3 header banners. |
| `tooltip_pin_brass.png` | `48×48` / `24×24` | Small brass pushpin/clasp icon (Art Bible §7.10) | Visually marks locked tooltips in `TooltipLayer` instead of text-only indicator. |

---

## 7. Recommended Hybrid Creation Strategy & Cost Estimate

Trying to AI-paint 60 tiny `18px` inline icons wastes budget and produces muddy, inconsistent silhouettes at small sizes. Conversely, drawing ornate realm crests or carved brass filigree purely with basic PIL shapes looks flat next to the painted Rosewood theme kit. **The optimal solution splits creation cleanly into two tracks:**

### Track 1 — Deterministic Supersampled PIL + NumPy Enamel Symbol Renderer (`$0.00` API Cost)
- **Script to create:** `tools/asset-pipeline/icons/gen_inline_symbols.py`
- **Produces (~76 PNGs in ~3 seconds, 100% reproducible):**
  - **22** Element Emblems (`11` standard + `11` CB `red_green` + optional `2` Blood/Void variants + `3` Damage-Type badges) at `64×64` RGBA (drawn at `256×256` 4× SSAA, soft radial element glow strictly inside `#0B0D10` dark tile, crisp `#F4F1E8` core, `#1E2227` bevel, `border alpha == 0`).
  - **45** Core Combat/Cultivation/RPG Stat Inline Symbols (`sym_*.png`) at `64×64` RGBA (4× SSAA vector paths with subtle vertical metallic/enamel shading gradients, specular top-left rim light matching Art Bible lighting, and `#1A100B` dark ink outline so every glyph pops equally on `#E3D4AE` parchment and `#2A1A12` rosewood).
  - **6** Crisp `64×64` RGBA replacements for the blurry `32×32` `assets/icons/ui/{status_*,zoom_fit}.png`.
  - **Built-in automated QA:** Outputs a dual-surface QC contact sheet (`production/qa/evidence/ui-symbols-inline-qc.png`) previewing every symbol at `16px`, `20px`, `32px`, and `64px` on both `#E3D4AE` parchment and `#2A1A12` rosewood, and asserts `size`, `RGBA`, `border_alpha == 0`, and WCAG contrast ratios.

### Track 2 — OpenAI `gpt-image-2.6-sunburst` (`quality="low"` ONLY) for Hero Emblems & Painted Chrome
- **Script to create:** `tools/asset-pipeline/icons/gen_ui_eyecandy_openai.py` (uses stdlib `urllib.request`, `ThreadPoolExecutor(max_workers=6)`, strictly `model="gpt-image-2.6-sunburst"`, `quality="low"`, never prints API key) + `tools/asset-pipeline/ui/cut_ornaments.py` (reuses `cut_topbar.py` chroma-key & `_1x` pattern).
- **Produces (~16–19 hero assets across 11–16 API calls):**

| Batch | Assets | API Size | Calls | Est. Cost (`low`) | Post-Process |
|---|---|---|---:|---:|---|
| **2A. 5 Realm Crests** | `realm_luyen_khi`, `realm_truc_co`, `realm_ket_dan`, `realm_nguyen_anh`, `realm_hoa_than` | `1024×1024` | 5 | ~$0.04–$0.05 | Chroma-key cutout -> `128×128` RGBA (`border alpha == 0`) |
| **2B. 4 Mandatory Missing UI Medallions** | `achievement_earned`, `win_quests`, `win_news`, `win_codex` | `1024×1024` | 4 | ~$0.03–$0.04 | Exact `gen_ui_icons.py` brass-rim dark-enamel circle mask -> `128×128` RGBA |
| **2C. 3 Optional Window Medallions** | `win_beasts`, `win_economy`, `win_wiki` | `1024×1024` | 3 | ~$0.02–$0.03 | Same as 2B |
| **2D. 1–2 Ornate UI Chrome Sheets** | `divider_brass_filigree`, `header_ribbon_wood`, `corner_flourish_brass`, `crest_socket_realm`, `rarity_ribbon_mask`, `tooltip_pin_brass` | `1536×1024` | 2 | ~$0.03 | Chroma-key `#00FF00` -> crop, trim, export `2×` + `_1x`, update `assets/ui/kit.json` |
| **Repaint Buffer (~25%)** | Rerolls for any QC rejects | Mixed | 3–4 | ~$0.03–$0.05 | Keep provenance + contact sheet in `production/qa/evidence/` |
| **TOTAL TRACK 2** | **16–18 painted hero assets** | — | **14–18 calls** | **~$0.15–$0.20 USD** | Zero medium/high calls; full provenance logged |

### Recommended Execution Order for Phase 2+
1. **Wire Tier A + Build `UiSymbols` & `ui_symbols.json` first:** Immediate `$0` win across all windows & tooltips, including fixing `tie_kinds` to `128×128` and adding automatic `[[term]]` inline icon prefixing in `TooltipLayer` / `RichTextLabel` helpers.
2. **Run Track 1 (`gen_inline_symbols.py`, `$0`):** Generate all 22 Element Emblems + 3 Damage-Type Badges + 45 Stat/RPG Inline Symbols + 6 HD `ui/status_*` upgrades, verify dual-surface QC sheet, and upgrade `RosewoodTheme.element_icon_texture()` to load the crisp `64×64` PNGs.
3. **Run Track 2 (`gen_ui_eyecandy_openai.py` + `cut_ornaments.py`, `~$0.15–$0.20`):** Paint the 5 Realm Crests, fix `achievement_earned.png` + 3 missing Z2 `win_*` medallions, and cut the 6 carved brass/rosewood ornament pieces into `assets/ui/ornaments/` + `kit.json`.
4. **Upgrade `Illustrated` & `TooltipLayer` Chrome:** Swap `Illustrated.inset()`'s `1px ColorRect` for `divider_brass_filigree_1x.png`, add `Illustrated.realm_badge()` and `Illustrated.rarity_ribbon()`, wire `tooltip_pin_brass_1x.png` to locked tooltips, and run the visual screenshot verification loop at `1280×720` and `1920×1080`.
