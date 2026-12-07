# Act X: Elixirs, Arrays & Heavenly Treasures — Final QA Sign-Off Report

- **Date:** 2026-12-06
- **Milestone / Campaign:** Act X — Elixirs, Arrays & Heavenly Treasures (*Đan Dược, Động Phủ Trận & Chí Bảo*)
- **Verdict:** **PASS — ALL GATES GREEN (`0` P0, `0` P1, `0` errors, `0` warnings)**
- **Single Merger & QA Recorder:** `@a10-merger` (with Wave 0–5 Engine/QA by `@a10-engine`, Xianxia Authority & Flora/Alchemy Authoring by `@a10-xianxia-expert`, World Canon & Arrays/Treasures Authoring by `@a10-lore-advisor`, Craft Critic Gate by `@a10-critic-craft`, Prose/Glossary Critic Gate by `@a10-critic-prose`)

---

## 1. Executive Summary & Exact Act X Counts

| Domain | Live Base File | Pre-Act X | Added | Post-Act X | Existing Polished | Installed Icons | Live Overlays (`vi`/`en`) |
|---|---|---:|---:|---:|---:|---:|---|
| **Spirit Herbs** | `assets/data/items_herbs.json` | 11 | **+17** | **28** | 11 (`desc` + `lore`) | 17 (`items/`) + 17 (`trade_goods/`) | `assets/data/l10n/{vi,en}/items_herbs.json` |
| **Alchemy Pills** | `assets/data/items_recipes.json` | 12 | **+22** | **34** | 12 (`desc` + `lore`) | 22 (`items/`) | `assets/data/l10n/{vi,en}/items_recipes.json` |
| **Cave Abode Formations** | `assets/data/crafting_formations.json` | 3 | **+9** | **12** | 3 (`desc` + `lore`) | — *(UI arrays)* | `assets/data/l10n/{vi,en}/crafting_formations.json` |
| **Heavenly Treasures** | `assets/data/items_treasures.json` | 3 | **+11** | **14** | 3 (`lore` + `dao_slip` icon) | 12 (`items/`: 11 new + `dao_slip`) | `assets/data/l10n/{vi,en}/items_treasures.json` |
| **Total** | **4 base + 8 VI/EN overlays** | **29** | **+59** | **88** | **29** | **51 `items/` + 17 `trade_goods/` = 68 PNGs (`68/68` `.png.import`)** | **0 `zh_CN/` edits; 0 combat-digest edits** |

### Core Systemic Deliverables
- **Spirit Herbs (`11 -> 28`):** Rarity budget `0` R1 / `2` narrow R2 (`bach_kim_hoa`, `thanh_lo_truc`) / `4` R3 / `5` R4 / `4` R5 / `2` R6; `len(elements) >= 2` on all 17 new herbs (preserving the 5 canonical single-element basic fallbacks); all 8 canonical variant elements (`bang`, `loi`, `phong`, `huyet`, `quang`, `am`, `hu_khong`, `hon_don`) represented and paired with base parents; `fit >= 0.60` across `>= 9` continent regions; `17/17` referenced as `usual` herbs in Act X recipes; legacy `thiet_tuyen_thao` dev draft leak and `kim_tuy_qua` `"golden core"` leak cleanly fixed.
- **Alchemy Pills (`12 -> 34`):** 4 calibrated breakthrough recipes untouched. Added `8` Clean-vs-Fierce `tu_vi` pills across all 5 realms (`luyen_khi`..`hoa_than`), `4` permanent `thien_phu` pills (`ngo_tinh`, `than_hon`, `dao_tam`, `khi_van`), `4` repeatable cleanse/heal pills (`dan_doc`, `tam_ma`, `dual_cleanse`, 100% `heal_pct`), `5` Five-Element Generating-Cycle `element_purity` pills, and `1` apex `lifespan` pill. Resolves `alchemy.md` OQ #7 (Market `#20` repeatable `pill1..pill5` shelves) and fixes all 12 untranslated VI `desc` strings + `hoang_long_dan` EN realm bug.
- **Cave Abode Formations (`3 -> 12`):** 9 unique live `StatSheet` levers (`alchemy_success`, `refining_success`, `talisman_success`, `tam_ma_resist_pct`, `dan_doc_decay`, `stealth`, `companion_power_pct` [`always`], `pill_effect_pct`, `qi_deviation_pct` [`-10.0`/lv]). Unbuilt arrays exposed in `GameQuery.abode().catalogue` (`kind: "array"`) and `AbodeScreen` (`formation_build` + real `next_cost`/yearly upkeep + localized `lore` tooltip).
- **Heavenly Treasures (`3 -> 14`):** All `7` new capped `TreasureEffects` handlers (`variant_catalyst`, `targeted_purity`, `cleanse_tolerance` [recipe-only anti-loop], `dao_tea`, `abode_vein_core` [permanent `home.qi["layer3"]`], `soul_longevity`, `craft_catalyst`) persisted via `c.pill_uses` (zero `SAVE_VERSION` bump). Drop hooks live in `assets/data/events_budgets.json` (`truc_co`..`hoa_than`) and `assets/data/economy.json` (`auction.house_category_weights.treasure = 4`, preserving `artifact: 34` and `storage: 21`, sum `== 100`).
- **L10n Provenance Lore & Tooltip Wiring:** Extended Act IX's `Loc.resolve_optional_data(..., "lore")` pattern across `ItemCardView`, `AbodeScreen`, `CodexWindow`, and `WikiData` for all 4 Act X domains.
- **GDDs & Registry Synced:** Updated `design/gdd/{alchemy,spirit-herbs,formations,item-database,cave-abode}.md` and `design/registry/entities.yaml`.

---

## 2. Exact Programmatic File Manifest (`hashlib.sha256`, Raw UTF-8 NFC LF Bytes)

All 16 staging + merged files verified with `CRLF == False`, UTF-8 NFC normalized, and `PASS2_BYTE_DIFFS: 0`:

| File | Bytes | Exact SHA-256 (64-hex) | CRLF |
|---|---:|---|---|
| `design/world/depth/act10_craft_treasures/pack_act10_herbs.json` | 34,260 | `d98743e948f738bce01831b700edea56c8ae9a59b0be5377054f4626b0d1d444` | `False` |
| `design/world/depth/act10_craft_treasures/pack_act10_pills.json` | 47,172 | `a5fa9155c511fa07897ef5cf41a046cd603689d28ef82b16fc55dd5268e102ce` | `False` |
| `design/world/depth/act10_craft_treasures/pack_act10_formations.json` | 13,485 | `569e40138c664516dd3e0b7e28a72704aa8ec6f9b7ec45d298f229cbb0e86cd8` | `False` |
| `design/world/depth/act10_craft_treasures/pack_act10_treasures.json` | 19,478 | `0fa74f6ac047bc945ea52425a7bae5a577f424728ad64cb22635657b26de80e5` | `False` |
| `assets/data/items_herbs.json` | 14,727 | `4478c237297063ec15ea4c87c42a7af3993039c5e904d1b54df3b9ffc1ab85d5` | `False` |
| `assets/data/items_recipes.json` | 23,264 | `280607d266c21099324303c17c707fbede5288d4d569741043b5b3cbbc4b011c` | `False` |
| `assets/data/crafting_formations.json` | 5,935 | `a081b3fd26f9eca3120e88f9b2f386bc1d348f30848933f48ffb10b0b75010f8` | `False` |
| `assets/data/items_treasures.json` | 6,445 | `7988cb325055ee494b8aa94b64edfd58acb7e2413bba1f340edb961c7dab1e62` | `False` |
| `assets/data/l10n/vi/items_herbs.json` | 12,969 | `16afd1fc9fc206ab238fe8fabe21a67419e9fc6bbfce156485d0ed89b3115626` | `False` |
| `assets/data/l10n/en/items_herbs.json` | 11,527 | `31433f9fa7306718904d655f4fe85949291b933d6cfd84d8fcb3c01147c2611e` | `False` |
| `assets/data/l10n/vi/items_recipes.json` | 15,781 | `9b95055aca92dc354d7a1981e21af4518192d70fa343756ab254e262f2f87dfa` | `False` |
| `assets/data/l10n/en/items_recipes.json` | 13,582 | `833fd2fe433012dea94a06126fc1639262e823038252fa91cab2f13e47ba7faf` | `False` |
| `assets/data/l10n/vi/crafting_formations.json` | 5,841 | `e127444ed06e0bbddfc0143c405743f338e96468021e9499d3d1aade4c8be5a1` | `False` |
| `assets/data/l10n/en/crafting_formations.json` | 4,884 | `8a9683c9e022ce880d46678a60c5867493114a21f0cf0db20cd215f26a699b5c` | `False` |
| `assets/data/l10n/vi/items_treasures.json` | 7,323 | `846663220c73f5b7dfaa49cb6d6f1325cf2e3c14b1135fcdaf59a6c50bd711ff` | `False` |
| `assets/data/l10n/en/items_treasures.json` | 6,099 | `7c2339922d1caa82a5d23827248cfdafcd5e4c4effd95ee512e2a3185e548f21` | `False` |

---

## 3. Wave 0–5 Verification & Review Catch Trail

1. **Wave 0 (Upfront Specs, Schema & Validator):**
   - `@a10-engine`, `@a10-xianxia-expert`, `@a10-lore-advisor`, `@a10-critic-craft`, `@a10-critic-prose`, and `@a10-merger` locked `ENGINE_SPEC.md`, `XIANXIA_GUIDE.md`, `CANON_HOOKS.md`, `RUBRIC_CRAFT.md`, `RUBRIC_PROSE.md`, `PACK_SCHEMA.md`, `check_act10_craft.py` (`--self-test` PASS: 24/24 negative rule checks), and `merge_act10_craft.py` (`--self-test` PASS: `PASS2_BYTE_DIFFS: 0`).
   - **Catches resolved in Wave 0:** Confirmed canonical Light variant ID is `quang` (not `duong`), confirmed exact `thien_phu` soul key is `than_hon` (not `than_thuc`), locked zero ID collisions against `crafting_diagrams.json` (`50`) & `crafting_talismans.json` (`12`), and `@a10-critic-prose` refined `canh_kim_tinh_can_dan` EN name from pinyin `Geng-Metal` to **`Keen-Metal Root-Purifying Pill`**.
2. **Wave 1–2 (Authoring & 4-Pack Multi-Gate Review):**
   - `@a10-xianxia-expert` authored `pack_act10_herbs.json` + `pack_act10_pills.json`; `@a10-lore-advisor` authored `pack_act10_formations.json` + `pack_act10_treasures.json`; `@a10-engine` implemented all 11 `src/` engine/UI extensions cleanly (`220/220` backward-compat tests PASS).
   - **Wave 2 Catches Resolved Before Merge:**
     - `@a10-critic-prose` caught 1 P1 Western mechanical idiom (`phan_thien_dao_dan` `lore_en`: `"racing a dying clock"` -> `"nearing the end of their years"`) + P2 parity polish on `tu_khi_dan`, `ngung_nguyen_dan`, `dia_hoa_dan` (`đá bazan` -> `đá huyền vũ`), `thien_loi_dao_tuy` (`hộp gỗ đồng` -> `hộp gỗ ngô đồng`), and `dao_an` (`dao marks` -> `Dao marks`).
     - `@a10-critic-craft` & `@a10-lore-advisor` noted P2 age/stat polish on `dien_tho_dan` (`170` years / `"handful of winters"`), folded cleanly by `@a10-xianxia-expert`.
     - All 4/4 packs reached **unanimous APPROVED (`0 P0 / 0 P1`)** across every reviewer.
3. **Wave 3A–3B (Merge, Balance Tuning, Tests & Compendium Sync):**
   - `@a10-merger` ran two-pass merge (`PASS2_BYTE_DIFFS: 0`), wired `economy.json` & `events_budgets.json`, and synced 5 GDDs + `entities.yaml`.
   - **Wave 3B Catches Resolved by `@a10-engine`:**
     - Tightened the 2 R2 herbs' climate centers (`bach_kim_hoa` `T=22±15, R=18±15`; `thanh_lo_truc` `T=22±15, R=78±15`) so `map_production_test.gd` Formula H2 settlement herb share stays cleanly centered inside `[0.25, 0.40]` and non-mine total inside `[256k, 384k]`.
     - Preserved both `artifact: 34` and `storage: 21` in `economy.json` (`diagram_manual: 11`, `phu_bao: 10`, `treasure: 4`, sum `100`) so `compact_keeper_and_bankruptcy_test.gd` and `market_auctions_lifecycle_test.gd` pass untouched.
     - Added comprehensive `tests/unit/items/act10_craft_treasures_test.gd` and updated `tools/site/export_codex.py` + `site/codex/index.html`.
4. **Wave 4–5A (51 Staged Item Icons, Visual QC, User Sign-Off, Install & Rebuild):**
   - OpenAI key hit `HTTP 401 expired_secret_key` (`$0.00` spent); user approved Google AI Studio `GEMINI_API_KEY` + `gemini-3.1-flash-image` (permitted for `assets/icons/items/` under `.agents/rules/art-generation.md`), style-anchored per category to `herb_hoa_linh_chi.png`, `pill_hoang_long_dan.png`, `treasure_linh_can_qua.png`.
   - **Wave 4 Visual-QC Catches Repainted Before User Review (`3` repaints):** `treasure_dia_mach_linh_tam` (literal Valentine heart -> golden-amber mineral core boulder), `pill_hau_tho_tinh_can_dan` (flat puck -> spherical earthen pill), `pill_khai_ngo_dan` (crystal prism -> spherical jade-wind pill).
   - User approved all `51/51` icons on `act10-icons-contact-sheet.png`; installed `51` icons to `assets/icons/items/` + `17` herb copies to `assets/icons/trade_goods/`, ran Godot 4.7.1 headless import (`68/68` `.png.import`), and rebuilt/verified Compendium (`29/29 PASS`).
5. **Wave 5B (Final GdUnit4, L10n CI & Retained Windowed `1280×720` Visual QA):**
   - **Wave 5B Visual-QA Catch Fixed by `@a10-engine`:** Removed duplicate `notes.append(tr_desc)` on treasure cards in `src/gameplay/items/item_card.gd:462` spotted while inspecting Shot 2, then re-verified `20/20` item-card/lore tests and recaptured clean screenshots.
6. **Post-Swarm Adversarial Review R1-A & R1-B Catch Trail (`2026-12-06`):**
   - **R1-A (Engine / Tests / Registry — handled in parallel Lane F1):** Independent engine/test/registry hardening pass scoped strictly to `src/`, `tests/`, and `design/registry/entities.yaml`.
   - **R1-B (Content, Ecology, Prose & Tooling — `5` P0 + `11` P1 + `6` prose P2 + `1` base-desc sync, ALL FIXED):**
     - **5 P0s:** Re-anchored `thai_duong_qua` (`Trích Tinh Phong` `fit=0.078` → `Hỏa Ngọc Mạch` in `Tuyết Hỏa Giác` `fit=1.000`) and `xich_tinh_linh_chi` (`Xích Viêm Khẩu` `fit=0.000` → `Đan Sơn Mạch` in `Thê Ngô Lĩnh` `fit=1.000`); removed simile `tựa` on `anh_tam_lien` and restored concrete *sleeping infant* imagery (`dáng hài đồng khép mắt` ↔ `shape of a sleeping infant`); restored `for half a day` on `huyet_khi_dan` (`suốt nửa ngày`) and `for a quarter-hour` on `cuu_chuyen_dinh_hon_chau` (`một khắc`).
     - **11 P1s:** Fixed `huyet_sat_dan` (`unsealed` → `plain`), `dao_an` (`the Khai Môn Era` → `the Age of First Gates`), `hau_tho_linh_sam` (`geothermal root` → `warm, enduring root`), `huyet_ngoc_qua` (`overdrive and healing pills` → `fierce cultivation and healing pills`), `xich_tinh_linh_chi` (`overdrive Nascent Soul pills` → `fierce Nascent Soul pills`), `hon_nguyen_dao_chi` (restored `and longevity`), `thien_ha_ngoc_lien` (restored `and dual-cleanse`), `han_suong_lien` (`cedar boxes` → `pine boxes` + restored cold-glass chime), `truc_co_dan` (aligned EN 1:1 with `tranh giành nhau từng suất vào bí địa`), `linh_can_qua` (`Hàng trăm năm`/`Centuries` → `Ngàn năm`/`A thousand years` to match `once a millennium`), and rewrote `hu_khong_hoa` with a fresh `Tùng Hạ Thị` wax-lined pewter caddy & iron-sand assay tell (eliminating motif overlap with `thai_at_tinh_can_lien` and `thai_hu_khong_tinh`).
     - **6 Prose P2s + Base-Desc Sync:** Aligned `thanh_lo_truc` (`within half a day`), `huyet_ngoc_qua` (`dried banana leaf`), `u_minh_chi` (`cold damp-earth scent`), `thien_nguyen_tho_dan` (classical `gõ chùy đồng` / `bài ngọc` ↔ `strikes the bronze mallet` / `jade tallies`), `hoi_xuan_dan` (`against roving spirit beasts`), `khai_ngo_dan` (`without plain water`), and synced `items_treasures.json` base fallback `desc` for `linh_can_qua` & `dao_an` 1:1 with EN overlays (`88/88` zero-diff parity).
     - **Validator Hardening & Re-Merge:** Added `geothermal`, `overdrive`, and standalone `tựa` to `tools/design/world/check_act10_craft.py` (`--self-test` **27/27** negative checks PASS; `--all --require-polish` `0` errors, `0` warnings), re-merged twice (`PASS2_BYTE_DIFFS: 0`, `0` `zh_CN/` or combat-digest touches), passed `lint_glossary.py` (`K_collision = 0`) & `lint_strings.py` (`violations = 0`), rebuilt & verified Compendium (**29/29 PASS**), and refreshed all `16/16` programmatic SHA-256 digests above.

---

## 4. Full Gate Telemetry Summary

| Gate | Command | Result | Telemetry |
|---|---|---|---|
| **Act X Validator** | `python -I tools/design/world/check_act10_craft.py --all --require-polish` | **PASS** | `0` errors, `0` warnings (`59` new + `29` polish); `--self-test` **27/27** negative checks PASS (incl. `geothermal`, `overdrive`, standalone `tựa`) |
| **Act X Merger** | `python -I tools/design/world/merge_act10_craft.py --all --require-polish` | **PASS** | R1-B re-merge Pass 1: `8` files updated (`88/88` zero-diff pack/overlay/base parity); Pass 2: **`PASS2_BYTE_DIFFS: 0`** |
| **Registry Check** | `bash .agents/scripts/registry.sh validate` | **PASS** | `711` entities · `duplicate=0`, `tr_unknown=0`, `path_missing=0`, `status=0`, `layout=0` |
| **Glossary & Strings** | `python -I tools/l10n/lint_glossary.py` + `lint_strings.py` | **PASS** | `K_collision = 0` (`5939 + 168` key immutability); `C_ui(vi/en)=1.0000`, `C_data(vi/en,P0)=1.0000`, `violations=0` |
| **Godot Import** | `Godot_v4.7.1-stable_win64_console.exe --headless --path . --import --quit` | **PASS** | `EXIT 0`; `68/68` `.png.import` sidecars created (`items_missing=0`, `trade_missing=0`) |
| **GdUnit4 (Wave 3B)** | `python -I tools/run-tests-balanced.py --jobs 8` (items, crafting, l10n, map_production, economy, UI, digest) | **PASS** | **`361/361` cases across `63` suites** (`0` failures/errors/orphans); `cast_ratings.json` bit-identical |
| **GdUnit4 (Wave 5B)** | `ui_wiki_test`, `act10_craft_treasures_test`, `item_lore_tooltip_test`, `ui_abode_screen_test`, `ui_item_card_test`, `ui_frontend_rule_test`, `cast_ratings_digest_and_census_gate_test`, `phase_d_art_assets_test` | **PASS** | **`47/47` cases across `7` units** (`ui_wiki_test.gd` 100% GREEN) + `phase_d_art_assets_test.gd` (`36/36` batch) + post-fix `20/20` PASS |
| **60y Economy Probe** | `world_sim.gd` (seed `101`, `--ratings off`, 240 seasons) | **PASS** | `EXIT 0`; `gap_max_abs=2.98e-7` (`240/240` zero-gap); `ac_re_37_violations=0`; `hoard_violations=0`; `zero_sink_seasons=0`; `pawn_cap_breaches=0`; `pool_below_2s_count=0`; `17` auction treasure lots (`13` cleared = 76%, mean hammer `1.19×`) |
| **L10n Launch CI** | `python -I tools/l10n/run_l10n_ci.py` | **PASS** | `C_ui(vi/en)=1.0000/1.0000 (3826)` · `C_data_P0=1.0000 (13126)` · `C_data_P1=1.0000 (7064)` · `K_collision=0` · `world_history_bare_hv=0/1011` · `data_bin_l10n_bytes=0` · `G_tofu=0` · `bbox_clips=0` · `violations=0` |
| **Compendium Site** | `python -I tools/site/build_site.py` + `python -I tools/site/verify_site.py` | **PASS** | **`29/29` PASS** (`34p/28h/25m`, `14` treasures, `1,657` bilingual lore entries, `5,067` search entries, `4,505/4,505` referenced media files verified on disk) |

---

## 5. Retained Visual Evidence (`production/qa/evidence/act10-craft-treasures-2026-12-06/`)

All 4 retained PNGs visually inspected via `read_file`:
1. **[act10-icons-contact-sheet.png](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act10-craft-treasures-2026-12-06/act10-icons-contact-sheet.png)** — Full 51-tile visual review contact sheet (`17` herbs, `22` pills, `12` treasures). Consistent dark warm-black vignette, crisp painted silhouettes, zero text/watermarks/frames; approved by user.
2. **[01-abode-new-arrays-vi.png](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act10-craft-treasures-2026-12-06/01-abode-new-arrays-vi.png)** — Windowed `1280×720` `AbodeScreen` (VI) showing new arrays (`Tĩnh Tâm Ngưng Thần Trận`, `Ngũ Hành Định Mạch Trận` `-10% qi deviation chance per level`, `[Home]`, `15/yr`) + hover tooltip with VI italic sepia lore (*Vân Khởi Quán*). Zero clipping/tofu.
3. **[02-inventory-act10-items-vi.png](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act10-craft-treasures-2026-12-06/02-inventory-act10-items-vi.png)** — Windowed `1280×720` `InventoryWindow` (VI) showing freshly installed `128×128` painted icons (`Thái Ất Tịnh Căn Liên`, `Hàn Băng Linh Phách`, `Ngộ Đạo Cổ Trà`, `Địa Mạch Linh Tâm`) + single clean effect line + VI italic lore (*Thanh Loan Lĩnh*). Zero duplicate desc, zero magenta placeholders.
4. **[03-inventory-act10-items-en.png](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/evidence/act10-craft-treasures-2026-12-06/03-inventory-act10-items-en.png)** — Windowed `1280×720` `InventoryWindow` (EN) showing crisp Act X icons + EN italic lore on `Hàn Băng Linh Phách` (*Băng Bích Nhai in Ngọc Hồ Sơn*). Zero clipping/tofu/magenta placeholders.

---

## 6. Staged Generation Intermediates & Exact Commit Scope

- **Staged Generation Intermediates (`gitignored`):** `tools/asset-pipeline/icons/ai/gemini/act10/{raw,staged}/` holds the `1024×1024` masters, metadata JSONs, and staged `128×128` PNGs. Because `tools/asset-pipeline/icons/.gitignore` already ignores `ai/`, these intermediates remain cached locally for future repaints while staying 100% excluded from git commits (no extra `.gitignore` change needed).
- **Exact Clean Commit Scope (when coordinator/user commits):**
  - **Engine & UI (`src/`):** `pill_effects.gd`, `treasure_effects.gd`, `item_card.gd`, `game_session.gd`, `game_query.gd`, `market_auctions.gd`, `market_auctions_pool.gd`, `abode_screen.gd`, `item_card_view.gd`, `codex_window.gd`, `wiki_data.gd`
  - **Live Data & VI/EN L10n (`assets/data/`):** `items_herbs.json`, `items_recipes.json`, `crafting_formations.json`, `items_treasures.json`, `economy.json`, `events_budgets.json`, and `assets/data/l10n/{vi,en}/{items_herbs,items_recipes,crafting_formations,items_treasures}.json` *(zero `zh_CN/` or combat-digest files)*
  - **Icons & Imports (`assets/icons/`):** `51` PNGs + `51` `.png.import` in `assets/icons/items/` and `17` PNGs + `17` `.png.import` in `assets/icons/trade_goods/`
  - **Tests (`tests/`):** `tests/unit/items/act10_craft_treasures_test.gd`, `tests/unit/ui/economy_query_test.gd`, `tests/unit/economy/market_stock_test.gd`
  - **Tools & Compendium (`tools/`, `site/`):** `tools/design/world/{check_act10_craft,merge_act10_craft}.py`, `tools/asset-pipeline/icons/gen_act10_item_icons.py`, `tools/site/export_codex.py`, `site/codex/index.html`, rebuilt `site/data/*.js`
  - **Design, GDDs, Registry & QA (`design/`, `production/`):** `design/world/depth/act10_craft_treasures/` (Wave 0 specs + 4 staging packs), `design/gdd/{alchemy,spirit-herbs,formations,item-database,cave-abode}.md`, `design/registry/entities.yaml`, `production/qa/act10-craft-treasures-2026-12-06.md`, and `production/qa/evidence/act10-craft-treasures-2026-12-06/` (4 PNGs)
