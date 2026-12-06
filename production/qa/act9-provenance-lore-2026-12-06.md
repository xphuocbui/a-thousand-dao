# Act IX: Artifacts, Canons & Arts Provenance Lore — QA & Merge Report (`2026-12-06`)

- **Campaign:** `act9_provenance_lore` (*Vạn Cổ Trường Sinh / Ten Thousand Daos*)
- **Verdict:** **PASS (4/4 Strictly-Serial QA Gates Green + Round-1 Hardening F1/F2/F3 + Round-2 Hardening Complete · `1,569/1,569` Live Coverage · `PASS2_BYTE_DIFFS: 0` · `21/21` SHA-256 Verified · `0` Base JSON / `cast_ratings.json` / `zh_CN` Touches)**
- **Authoritative Schema / UI / Merger / QA:** `@a9-lore-merger` (hardened via Round-1 Independent Review `R1-1`/`R1-2`/`R1-3` → Fix Lanes F1/F2/F3, and Round-2 Re-Review `R2-1` APPROVED / `R2-2` APPROVED / `R2-3` 1 P1 + 9 P2 micro-polishes fixed)
- **Review Gates Cleared (`15/15` packs, `3/3` campaign reviewers + `3/3` Round-1 & `3/3` Round-2 independent adversarial reviewers):** `@a9-lore-advisor` (Canon & Anti-Contradiction), `@a9-critic-craft` (Zero Stat-Parroting & 7-Angle Craft), `@a9-critic-prose` (Bilingual VI/EN Prose & Glossary C1–C10), Round-1 (`R1-1`/`R1-2`/`R1-3`), and Round-2 (`R2-1` APPROVED `0/0/0`, `R2-2` APPROVED `0/0`, `R2-3` `0` P0 / `1` P1 fixed + `9` P2 micro-polishes applied)
- **Run result:** `VERIFIED` — real windowed Godot 4.7.1 Vulkan Forward+ (`1280×720`) screenshots captured and visually inspected across VI & EN for named artifacts (`ItemCardView`), cultivation techniques (`ItemCardView` + `TooltipLayer`), and combat arts (`TooltipLayer` + `GrantArtLore`), followed by post-hardening Barrier F3 full Gate 1–3 + 7-suite UI/formation smoke verification.

---

## 1. Architecture Invariants & Before / After Live Metrics

All `1,569` provenance entries (`3,138` VI/EN strings) were merged **strictly into the 6 Tier-2 L10n overlay files** under `assets/data/l10n/{vi,en}/` via `python -I tools/design/world/merge_act9_lore.py --all` (UTF-8 NFC, LF `\n`, sorted deterministic keys):

- **Zero `cast_ratings.json` digest invalidation:** Base `assets/data/{items_named,items_cong_phap,combat_library}.json` (all hashed by `RatingService.CAST_ASSET_FILES`) remain **100% untouched**; `cast_ratings_digest_and_census_gate_test.gd` passes unmodified.
- **Zero `data.bin` bloat:** `DataRegistry.load_dir()` scans only top-level `assets/data/*.json` (`data_bin_l10n_bytes == 0`).
- **Zero `zh_CN` or unrelated file mutation:** Only the 6 target VI/EN overlay files were written (`git status --short assets/data/` confirmed 6 modified files, 0 base JSON and 0 `zh_CN` changes); existing `"name"` strings and all 4 `items_cong_phap` `tier.*` records (`tier.hoang`, `tier.huyen`, `tier.dia`, `tier.thien`) are preserved verbatim.
- **Idempotency (`PASS2_BYTE_DIFFS: 0`):** Post-Round-2 Pass 1 applied all micro-fix deltas across the `4` affected live overlay files (`items_named`: `~4` VI / `~3` EN; `items_cong_phap`: `~0` VI / `~0` EN; `combat_library`: `~3` VI / `~1` EN; `written=4 unchanged=2`); immediate Pass 2 re-run reported `written=0 unchanged=6` (`PASS2_BYTE_DIFFS: 0`).

| Live Tier-2 Overlay Domain | Overlay Records | Preserved Non-Lore | Before Lore | Added (Act IX) | After Lore | VI / EN Parity |
|---|---:|---:|---:|---:|---:|---|
| `items_named.json` | 666 | 0 | 0 | **+666** | **666 / 666** | `100%` (VI & EN) |
| `items_cong_phap.json` | 273 | 4 (`tier.*`) | 0 | **+269** | **269 / 269** | `100%` (VI & EN) |
| `combat_library.json` | 634 | 0 | 0 | **+634** | **634 / 634** | `100%` (VI & EN) |
| **Total** | **1,573** | **4** | **0** | **+1,569** | **1,569 / 1,569** | **`3,138` strings (`100%`)** |

### Merged Live L10n Overlay SHA-256 Fingerprints (6/6 Verified)

| File | Records | Lore Entries | Bytes | SHA-256 |
|---|---:|---:|---:|---|
| `assets/data/l10n/vi/items_named.json` | 666 | 666 | 247,488 | `655725029769c3f37d388a284c53613ca1f964d86d1c9bbc6cf02786e26d2c30` |
| `assets/data/l10n/en/items_named.json` | 666 | 666 | 210,404 | `9d9e031447b791d14a3400211bdf9485c0b9bd432aae6842fb5bf1e683757151` |
| `assets/data/l10n/vi/items_cong_phap.json` | 273 | 269 | 94,214 | `77ae293dfa1339a21ec58de825adb0b204b2f610e94f5c6e7f54bccd95ac37f3` |
| `assets/data/l10n/en/items_cong_phap.json` | 273 | 269 | 80,314 | `2b7dafd3ca6cd1f74422380626f2e588b0b8bc5f4b067df1e02ad89c0a85ea3c` |
| `assets/data/l10n/vi/combat_library.json` | 634 | 634 | 218,220 | `0b27f94f5072ec9e8b149262f873f4a896600fef87b628ae85ed3a355a8f10ee` |
| `assets/data/l10n/en/combat_library.json` | 634 | 634 | 179,504 | `4fd3c8f7f9d912c82caee7e13aa15dd43db36d479cfc6b26d34a7f39125df807` |

---

## 2. Complete 15-Pack Staging Manifest (`design/world/depth/act9_provenance_lore/`)

All 15 packs passed `python -I tools/design/world/check_act9_lore.py --all` (`packs=15`, `entries=1569`, `unique_ids=1569/1569`, `coverage(all_live)=1569/1569`, `errors=0`, `warns=0`) and `15/15` 64-character SHA-256 + byte-size disk verification:

| Pack File | Owner | Domain | Wave | Entries | Angles (Max) | VI Len | EN Len | Bytes | SHA-256 |
|---|---|---|---|---:|---|---:|---:|---:|---|
| `pack_act9_gear1_pilot.json` | `@a9-gear-1` | `items_named` | `pilot` | 20 | 7/7 (3/20) | 171..220 | 197..231 | 12,205 | `3e3baf8fc201f787d4a21fb861b74ec6157593077c18d48d5b210cc3e9bcaa66` |
| `pack_act9_gear1_b1.json` | `@a9-gear-1` | `items_named` | `b1` | 156 | 7/7 (26/156) | 109..220 | 128..238 | 89,521 | `4f5f88cc013b18fc3a850128ab4ea874ea4794586301d9f1f5978cd41d80a80d` |
| `pack_act9_gear1_b2.json` | `@a9-gear-1` | `items_named` | `b2` | 157 | 7/7 (28/157) | 158..220 | 149..234 | 91,209 | `bb98a8c074ffa93367778a88e7d1ac42642676c658caecfc27d1a5ca0c1010f9` |
| `pack_act9_gear2_pilot.json` | `@a9-gear-2` | `items_named` | `pilot` | 20 | 7/7 (3/20) | 184..217 | 203..236 | 12,382 | `a300f940f94f11d3d99c33cacd00e869c440729969cd8872ca3abf41184c608c` |
| `pack_act9_gear2_b1.json` | `@a9-gear-2` | `items_named` | `b1` | 156 | 7/7 (31/156) | 137..220 | 122..233 | 90,925 | `26f70f3a1b69698b9ff82d3d1c2cc5bb9cbab5b8ed4691dbf511905d4a3027f9` |
| `pack_act9_gear2_b2.json` | `@a9-gear-2` | `items_named` | `b2` | 157 | 7/7 (26/157) | 144..220 | 156..240 | 93,442 | `b86137c074355aa08d1469eca486c3040fc4c7c34a6f8e4d2e08c7b8de1f422c` |
| `pack_act9_tech_pilot.json` | `@a9-tech` | `items_cong_phap` | `pilot` | 20 | 7/7 (4/20) | 165..201 | 173..226 | 11,684 | `6a073957683abcd214fc49fb0c2f437729d4596b02316e96b13d6c4226088a82` |
| `pack_act9_tech_b1.json` | `@a9-tech` | `items_cong_phap` | `b1` | 124 | 7/7 (22/124) | 137..200 | 135..209 | 64,699 | `11714c92cf1653512a318e3296f829f5c6690217fab81589e461e760c6708846` |
| `pack_act9_tech_b2.json` | `@a9-tech` | `items_cong_phap` | `b2` | 125 | 7/7 (21/125) | 138..213 | 128..230 | 68,273 | `fbc92bdffb73a171fc514b7b129cba995d18b651034f5086ebf340154b8315f6` |
| `pack_act9_arts1_pilot.json` | `@a9-arts-1` | `combat_library` | `pilot` | 20 | 7/7 (3/20) | 146..192 | 145..201 | 10,309 | `818450fd1b6d8064f965dcf593361c6d4bcacfb646ba66337df021bb986af3a4` |
| `pack_act9_arts1_b1.json` | `@a9-arts-1` | `combat_library` | `b1` | 148 | 7/7 (25/148) | 128..216 | 129..215 | 79,718 | `d2795f9687167b43c8de6161c93d32774315a0297b8e75738e86f2cb8f90f4fa` |
| `pack_act9_arts1_b2.json` | `@a9-arts-1` | `combat_library` | `b2` | 149 | 7/7 (23/149) | 153..217 | 141..221 | 81,315 | `747c79cec7dcddfab4674ed70a09b47230c630d1d80a5b11d7377ebaaa4a4c3e` |
| `pack_act9_arts2_pilot.json` | `@a9-arts-2` | `combat_library` | `pilot` | 20 | 7/7 (3/20) | 177..213 | 199..232 | 12,214 | `bd0dede08ae2f069ccaca9a83e5c0b227817b5ac69b066a28a9c51eddc069bae` |
| `pack_act9_arts2_b1.json` | `@a9-arts-2` | `combat_library` | `b1` | 148 | 7/7 (25/148) | 151..191 | 150..224 | 78,769 | `6d7e2fe916140f128da7942a4b106ed8e42bddef9dbdb0335c029b8bda2a8db1` |
| `pack_act9_arts2_b2.json` | `@a9-arts-2` | `combat_library` | `b2` | 149 | 7/7 (25/149) | 151..219 | 148..231 | 82,676 | `fccdce4eaebbf04fff9e1675cde1ede6a5eb33fb612b1703ed8f5a1baac8d979` |

---

## 3. Global Craft, Angle, Opener & Anti-Snowclone Telemetry

- **Character Budgets (`100%` within 1280×720 tooltip targets):**
  - `lore_vi`: **`109..220`** chars (mean **`185.7`**, target `55..220`, hard `45..260`)
  - `lore_en`: **`122..240`** chars (mean **`186.0`**, target `55..240`, hard `45..260`)
- **Global 7-Angle Balance (`1,569` entries; `7/7` represented in every pack):**

| Angle | `items_named` | `items_cong_phap` | `combat_library` | Global Total | Share |
|---|---:|---:|---:|---:|---:|
| `maker_quirk` | 114 | 41 | 88 | **243** | 15.5% |
| `field_test` | 96 | 44 | 100 | **240** | 15.3% |
| `side_effect` | 105 | 45 | 90 | **240** | 15.3% |
| `sect_ledger` | 96 | 39 | 96 | **231** | 14.7% |
| `historical_scar` | 92 | 39 | 88 | **219** | 14.0% |
| `mortal_origin` | 93 | 32 | 94 | **219** | 14.0% |
| `lineage_dispute` | 70 | 29 | 78 | **177** | 11.3% |

- **Opener & Jaccard Diversity (`check_act9_lore._content_tokens`):**
  - Banned template openers: **`0`** across all `3,138` strings.
  - Max identical 3-word opener in any single pack: **`2` VI / `2` EN** (strict craft bar `< 4`, validator hard cap `< 5` per 150). Global top 3-word openers across all 1,569 entries: VI `'bắt nguồn từ'` (`6`), EN `'băng tâm các'` / `'phượng minh cung'` (`9`, sect proper nouns).
  - **Within-Pack Jaccard Maxima** (limit `< 0.60`, craft bar `< 0.55`):
    - VI: **`0.309`** (`pack_act9_gear1_b1.json`: `ice-moonrime-sword` vs `lh-bolt-ice-bell`)
    - EN: **`0.312`** (`pack_act9_gear1_b1.json`: `ice-moonrime-sword` vs `lh-bolt-ice-bell`)
  - **Cross-Pack Jaccard Maxima** (limit `< 0.65`, further lowered by F2):
    - VI: **`0.333`** (`pack_act9_gear2_b1.json:mf-pledge-coin` vs `pack_act9_gear2_b2.json:mf-golden-valley-seal`; down from `0.472`)
    - EN: **`0.327`** (`pack_act9_gear2_b1.json:mf-pledge-coin` vs `pack_act9_gear2_b2.json:mf-golden-valley-seal`; down from `0.413`)

---

## 4. Three-Reviewer Catch Trail (Resolved Pre-Merge)

1. **`@a9-lore-advisor` (Canon, Chronology & Anti-Spoiler Gate — `15/15` GREEN):**
   - Verified `100%` of shard partition (`0` split item sets across `166/166`, `0` split sect armories across `50/50`, `0` split multi-art combat groups), all chronicle year anchors (`200..1200`), cast gender/lifespan consistency, Daoist hygiene for `Vân Khởi Quán`/`Phù Dao Quán`/`Tê Nhạn Quán`/`Nhàn Vân Quán`, and zero spoilers on all `228` `has_secret: true` holders (`pm-tieu-thieu-quan`, `hs-quy-khu-vase`, `tx-pha-quan-spear`, `tvl-tuong-phi-tan`, `bt-jade-vessel`, `tb-*`).
2. **`@a9-critic-craft` (Zero Stat-Parroting & 7-Angle Craft Gate — `15/15` GREEN, `0` VETOs):**
   - Verified `0` stat-parroting or `combat_library.rule` restatements, `54/54` `item`-sourced arts describing stroke/gesture/recoil distinctly from parent item lore, `0` set-internal angle duplicates, multi-piece holder kit facet separation, and strict Tier/Grade tone scaling from humble Hoàng/Grade 0–1 utility to sparse, cold Địa/Thiên stillness.
3. **`@a9-critic-prose` (Bilingual Prose & Glossary C1–C10 Gate — `15/15` GREEN):**
   - Verified `lint_glossary.py` (`check_c6_c8=True`, strict) **`0` violations** across all `3,138` strings (zero C1–C10, zero bare `chân truyền`, zero bare `tầng`/`layer`).
   - Caught and resolved **19 surgical prose/anachronism/continuity/parity fixes** across Wave 2–3 prior to initial merge (including `flare-up` `dầu hỏa`→`nhựa thông`, `undertow-litany` `siết chặt`, `pine-warden-staff-and-bow-canon` highwaymen vs road-wardens, `well-mouth-spring` `bi đông`, `green-fire-eats-dead-wood` `Thanh Lô`, `hlo-nine-year-ember` `trụi lông mày`, `hs-fifth-month-plum` death vs disappearance, `apricot-second-spring` `Giả Hồi Xuân` F gender, `listening-rain-sutra` Year 380 vs 480 Khải Lôi Môn, `yq-purple-haze-gourd` 50 vs 70 years, and `tb-land-riches-seal` `Phan Vật Hoa` VI/EN parity).

---

## 5. Round-1 Independent Adversarial Review Hardening (R1-1, R1-2, R1-3 → F1 + F2 + F3)

Following the initial merge, three independent adversarial reviewers (`R1-1` Architecture/UI/QA, `R1-2` Lore Canon/Craft, `R1-3` Bilingual Prose/Glossary) audited the full changeset and all 15 staging packs. Findings were resolved cleanly across two parallel fix lanes (`F1`, `F2`) and verified in serial Barrier Step `F3`:

- **Fix Lane F1 (Code / UI / Tools / Regression Tests):**
  - **Auction & Market / Claim Box / Inventory / Refining / Formation / Talisman Tooltip Parity:** Exposed pure-data `"named"`, `"tech_id"`, and `"template"` on `QueryMarket.auction_view()` lots (`src/gameplay/session/query_market.gd`) and wired provenance lore into `AuctionHouse._build_live_bidding_view()`, `MarketWindow._build_claim_box_panel()`, `InventoryWindow._item_tip()`, `RefiningWindow._build_r3_upgrade()` & `_build_r3_natal()`, `FormationBoard.show_view()` (+ `CharacterWindow._build_formations()` plain pool & `board.loc`), and `TalismanScreen._populate_tab3_left()`.
  - **BBCode & `loc_override` Hardening:** Escaped literal `[` as `[lb]` in both `ItemCardView` and `TooltipLayer` italic lore blocks; forwarded `loc_override` through `ItemCardView.build_compare()`, `_make_effect_card()`, `_make_set_section()`, and `InventoryWindow._build_detail()`.
  - **Regression Tests (+3 cases):** Added `test_auction_lot_view_shape_resolves_lore`, `test_bbcode_brackets_escaped_in_item_card_view_and_tooltip_layer_lore`, and `test_item_card_view_loc_override_forwards_en_vs_vi_independently` to `tests/unit/ui/item_lore_tooltip_test.gd` (4 → 7 cases; Gate 3 suite 59 → 62 cases).
  - **Validator & Merger Hardening:** Verified both `python -I tools/design/world/check_act9_lore.py --self-test` and `python -I tools/design/world/merge_act9_lore.py --self-test` pass cleanly (including expanded modernism/hygiene lints).
- **Fix Lane F2 (69 Lore Pack Fixes Across All 15 Staging Packs):**
  - Applied **69 targeted canon, craft, anti-modernism, and VI/EN prose parity fixes** across all `15` packs (`items_named`: `~21` VI / `~35` EN; `items_cong_phap`: `~5` VI / `~6` EN; `combat_library`: `~10` VI / `~15` EN live overlay entries updated on F3 Pass 1).
  - Preserved `1,569/1,569` live coverage, `7/7` angles per pack, `0` errors / `0` warns in `check_act9_lore.py --all`, and reduced cross-pack Jaccard maxima (`VI 0.472 → 0.333`, `EN 0.413 → 0.327`).
- **Barrier Step F3 (Serial Merge, QA Gates & Report Integrity):**
  - Re-ran cross-pack check (`0` errors / `0` warns), two-pass idempotent merge (`Pass 1: written=6`; `Pass 2: written=0 unchanged=6`, `PASS2_BYTE_DIFFS: 0`), `git status --short assets/data/` isolation check (`0` base JSON / `0` `zh_CN` touches), strictly-serial Gates 1–3 + 7-suite F1 UI/formation smoke check (`97/97` PASS).
  - Permanently resolved **R1-1 P1-3** (programmatically computed and verified `21/21` exact 64-character SHA-256 digests and exact byte sizes for all `6` live overlays + all `15` staging packs) and **R1-1 P2-3** (corrected the `RefiningWindow` blueprint builder reference to `_build_r3_blueprints`).
- **Round-2 Hardening (`R2-1` APPROVED `0/0/0`, `R2-2` APPROVED `0/0`, `R2-3` `1` P1 + `9` P2s Fixed, Zero `src/` Edits):**
  - Applied **R2-3 P1-1** (`items_named:general-mirror-of-second-seat` EN `"auditing relics"` → `"tallying relics"`) and **9 P2 micro-polishes** across 6 staging packs (`pm-tieu-thieu-quan` VI tightened to `<= 220` chars with `"chưa một lần mở trước người ngoài"`, `tx-bridge-court-jade` & `tx-heavenly-weight` VI `"tại Kiều Đình ở Thạch Kiều Thành"`, `earth-quarryman-pick` EN `"in a few strokes"`, `gourd-spout` EN `"draft"`, `dm-karst-lamp` VI `"nhũ đá vôi"`, `hlo-steam-censer` EN `"main kiln door"`, `landslide` VI `"núi Chúc Long phun lửa"`, `balance-the-books` VI `"Thư lại nhà họ Từ"`, `mountain-press-seal` VI `"dấu kiểm nhận"`).
  - Hardened `MODERNISM_EN_RE` in `tools/design/world/check_act9_lore.py` with `audit(?:s|ed|ing)?` (+ self-test coverage), re-ran `check_act9_lore.py --self-test` & `--all` (`0` errors, `0` warns across `1,569` entries), executed two-pass idempotent merge (`Pass 1: written=4 unchanged=2`, `Pass 2: written=0 unchanged=6`, `PASS2_BYTE_DIFFS: 0`, `0` base JSON / `0` `zh_CN` touches), re-verified strictly-serial L10n CI (`violations=0`) and GdUnit4 L10n/tooltip/digest suites (`40/40` PASS), and refreshed all `21/21` exact 64-character SHA-256 digests and byte sizes above.

---

## 6. UI Tooltip Wiring Summary (ADR-0006 & ADR-0010 Compliant)

| File | Layer | Provenance Lore Wiring |
|---|---|---|
| `src/ui/l10n/loc.gd` | L10n | Added `resolve_optional_data(domain, record_id, field)` with lazy overlay cache, `default_fallback_locale` fallback, `en_PSEUDO` wrapping, and silent `""` return on absent IDs (`tier.*`, `basic`, procedural items). |
| `src/gameplay/items/item_card.gd` | Gameplay (pure data) | Exposed `"tech_id"` (`cong_phap`) and `"blueprint_id"` (`artifact_blueprint`) on `card.header` alongside `"named"` (zero `Loc` import). |
| `src/gameplay/session/query_market.gd` | Gameplay (pure data) | Exposed `"named"`, `"tech_id"`, and `"template"` on `auction_view()` lot dictionaries for downstream UI lore resolution (zero `Loc` import). |
| `src/ui/windows/item_card_view.gd` | UI | Added `resolve_card_lore()`, `resolve_item_lore()`, BBCode-escaped (`[`→`[lb]`) italic sepia-ink `LoreSection`/`ItemCardLore` in `populate_body()`, `GrantArtLore` in `_make_granted_card()`, `italics_font_size` overrides, full `loc_override` forwarding (`build_compare`, `_make_effect_card`, `_make_set_section`, `_t`), and silent procedural omission. |
| `src/ui/tooltip/tooltip_layer.gd` | UI | Added optional `"lore"` italic block (`LoreDivider` + BBCode-escaped `TooltipLore`) on standard dictionary tooltips and threaded `_loc()` into `ItemCardView.populate_body()`. |
| `src/ui/fight/fight_screen.gd` | UI | Wired `combat_library` `"lore"` into `_art_tip(side, i)`. |
| `src/ui/formations/formation_board.gd` | UI | Wired `combat_library` `"lore"` into `show_view()` formation node tooltips via `_loc()`. |
| `src/ui/windows/character_window.gd` | UI | Wired `combat_library` `"lore"` into `_build_formations()` plain pool icons (`_art_icon`), threaded `_loc()` to `FormationBoard.loc`, wired `_art_card` art lore, and wired `items_cong_phap` `"lore"` into `_build_cong_phap` (slotted & spare rows) and `_build_chooser`. |
| `src/ui/windows/inventory_window.gd` | UI | Wired `ItemCardView.resolve_item_lore()` into `_item_tip()` and threaded `_loc()` into `ItemCardView.build_compare()` and `ItemCardView.populate_body()` in `_build_detail()`. |
| `src/ui/windows/refining_window.gd` | UI | Wired `items_named` `"lore"` into `_build_r3_blueprints()`, and `ItemCardView.resolve_item_lore()` into `_build_r3_upgrade()` and `_build_r3_natal()`. |
| `src/ui/windows/talisman_screen.gd` | UI | Wired `combat_library` `"lore"` into `_populate_tab3_left()` seal-art tooltips (`SelectSealArt_*`). |
| `src/ui/windows/market_window.gd` | UI | Wired `ItemCardView.resolve_item_lore()` into `_build_claim_box_panel()`, `_build_auctions_tab()` lot rows, and `_build_item_tooltip()` fallback tooltips. |
| `src/ui/windows/auction_house.gd` | UI | Wired `ItemCardView.resolve_item_lore()` into `_build_live_bidding_view()` live lot inspection tooltip. |
| `src/ui/windows/barter_window.gd` | UI | Wired `ItemCardView.resolve_item_lore()` into `_build_tier1_row()` and `_build_tier2_card()` item tooltips. |
| `tests/unit/ui/item_lore_tooltip_test.gd` | Tests | **7 cases**: `Loc.resolve_optional_data`, `ItemCard` header IDs, `ItemCardView` + `TooltipLayer` VI/EN rendering & procedural omission, auction-lot view shape lore resolution, BBCode bracket escaping, and `loc_override` EN vs VI forwarding. |
| `tests/unit/l10n/act9_provenance_lore_test.gd` | Tests | **2 cases**: live verification of all `1,569/1,569` IDs across VI & EN + silent empty-state for `tier.*`/`tier.0`/`basic`/unknown + `en_PSEUDO`. |

---

## 7. Strictly-Serial QA Gate Results (Post-Round-2 Hardening)

| Gate | Command | Result | Key Telemetry |
|---|---|---|---|
| **Pre-Merge Check** | `python -I tools/design/world/check_act9_lore.py --all` | **PASS** | `packs=15`, `entries=1569`, `unique_ids=1569/1569`, `coverage(all_live)=1569/1569`, `errors=0`, `warns=0` |
| **Tool Self-Tests** | `check_act9_lore.py --self-test` & `merge_act9_lore.py --self-test` | **PASS** | Schema, live-ID, shard, hygiene, C1–C10, modernism (incl. `audit(?:s|ed|ing)?`), angle, opener, Jaccard, NFC/LF, idempotency, and Pass-1 abort verified |
| **Merge Pass 1 & 2** | `python -I tools/design/world/merge_act9_lore.py --all` (×2) | **PASS** | Pass 1 `written=4 unchanged=2` (Round-2 deltas applied); Pass 2 `written=0 unchanged=6` (`PASS2_BYTE_DIFFS: 0`); `0` base JSON / `0` `zh_CN` edits |
| **Gate 1 (Import)** | `Godot_v4.7.1-stable_win64_console.exe --headless --path . --import --quit` | **PASS** | `exit 0` (`19.51s`), 0 parse/load errors, all global classes registered (`FormationBoard`, `AuctionHouse`, `CharacterWindow`, `InventoryWindow`, `ItemCardView`, `MarketWindow`, `RefiningWindow`, `TalismanScreen`; zero `src/` edits in Round-2) |
| **Gate 2 (L10n CI)** | `python -I tools/l10n/run_l10n_ci.py` | **PASS** | `exit 0` (`13s`): `C_ui=1.0000/1.0000` (3826 keys), `C_data_P0=1.0000/1.0000` (13067 recs), `C_data_P1=1.0000/1.0000` (7064 recs), `K_collision=0`, `world_history_bare_hv=0/1011`, `data_bin_l10n_bytes=0`, `preset1_ok=True`, `G_tofu=0`, `H_ratio=[1.4375,1.5000]`, `bbox_clips=0`, `violations=0` |
| **Gate 3 (GdUnit4 Post-R2)** | `python -I tools/run-tests-balanced.py --jobs 8 tests/unit/l10n tests/unit/ui/item_lore_tooltip_test.gd tests/integration/world/cast_ratings_digest_and_census_gate_test.gd` | **PASS** | **`40/40` cases across 10 units in 4 buckets** (`wall 26.8s`, speedup `2.63x`) — live `1,569/1,569` lore, glossary lint, `data.bin` zero-bloat, 7-case tooltip suite, and bit-identical `cast_ratings.json` digest (plus `62/62` core & `97/97` UI/formation smoke green after F1, with zero `src/` edits in Round-2) |
| **Gate 4 (Visual)** | Real windowed Godot 4.7.1 Vulkan Forward+ (`1280×720`) capture | **PASS** | 4 retained PNGs visually inspected via `read_file` — crisp Literata Italic sepia-ink lore, zero clipping, zero tofu, clean VI/EN switching |

---

## 8. Retained Visual Evidence (`production/qa/evidence/act9-provenance-lore-2026-12-06/`)

1. **`01-vi-named-gear-and-combat-art.png`** — VI `ItemCardView` (*Edge-Hiding Robe / Tàng Nhận Đạo Bào*) + `TooltipLayer` (*Autumn Comes / Thu Lai*): antique-brass divider cleanly separates Grants (`HỘ` pill) from italic sepia-ink VI provenance lore (`ItemCardLore`); right-hand combat art tooltip shows `Đã khóa`, `LoreDivider`, and italic VI `TooltipLore`. Zero clipping, crisp Vietnamese stacked diacritics, zero tofu.
2. **`02-en-named-gear-and-combat-art.png`** — EN counterpart (`WARD`, `Locked`, 1:1 EN italic `ItemCardLore` and `TooltipLore`, crisp Hán-Việt diacritics `Lôi Trạch` / `Ương Ca` in Literata Italic).
3. **`03-vi-technique-manual-and-slot.png`** — VI `ItemCardView` (*Debt Ledger Blade / Huyết Trái Đao Lục*) showing BOTH granted-art italic `GrantArtLore` (*Debt Blade / Huyết Trái Kiếm*) AND distinct manual-level italic `ItemCardLore`, paired with Tier-3 slotted technique `TooltipLayer` (*Eclipse Profound Radiance Canon / Nhật Thực Huyền Quang Kinh*). Zero clipping, zero tofu.
4. **`04-en-technique-manual-and-slot.png`** — EN counterpart (`ART`, `Locked`, distinct EN italic `GrantArtLore` + `ItemCardLore` + `TooltipLore`, clean layout inside `1280×720`).

---

## 9. Selective Commit Path List (Excludes Unrelated Workspace Files)

Commit **ONLY** these Act IX paths (explicitly excluding unrelated workspace files: `production/todo.md`, `production/plans/fight-screen-vfx-sfx-rework.md`, `assets/icons/**/*.import`, `assets/portraits/**/*.import`, `design/builds/overnight-2026-11-07/`, and `production/qa/evidence/world-economy/sim-101.md`):

- `assets/data/l10n/vi/items_named.json`
- `assets/data/l10n/en/items_named.json`
- `assets/data/l10n/vi/items_cong_phap.json`
- `assets/data/l10n/en/items_cong_phap.json`
- `assets/data/l10n/vi/combat_library.json`
- `assets/data/l10n/en/combat_library.json`
- `design/world/depth/act9_provenance_lore/`
- `src/gameplay/items/item_card.gd`
- `src/gameplay/session/query_market.gd`
- `src/ui/l10n/loc.gd`
- `src/ui/tooltip/tooltip_layer.gd`
- `src/ui/fight/fight_screen.gd`
- `src/ui/formations/formation_board.gd`
- `src/ui/windows/item_card_view.gd`
- `src/ui/windows/character_window.gd`
- `src/ui/windows/inventory_window.gd`
- `src/ui/windows/refining_window.gd`
- `src/ui/windows/talisman_screen.gd`
- `src/ui/windows/market_window.gd`
- `src/ui/windows/auction_house.gd`
- `src/ui/windows/barter_window.gd`
- `tools/design/world/check_act9_lore.py`
- `tools/design/world/merge_act9_lore.py`
- `tests/unit/l10n/act9_provenance_lore_test.gd`
- `tests/unit/l10n/act9_provenance_lore_test.gd.uid`
- `tests/unit/ui/item_lore_tooltip_test.gd`
- `tests/unit/ui/item_lore_tooltip_test.gd.uid`
- `production/qa/act9-provenance-lore-2026-12-06.md`
- `production/qa/evidence/act9-provenance-lore-2026-12-06/`
