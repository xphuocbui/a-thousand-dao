# Act XI: Heavenly Tribulation (*Thiên Kiếp*) — QA Sign-Off & Calibration Evidence Manifest (`2026-12-07`)

- **Owner / Gatekeeper:** `@tk-merger` (Single Writer, Validator & QA Gatekeeper)
- **Swarm Contributors:** `@tk-xianxia-expert`, `@tk-lore-advisor`, `@tk-build-smith`, `@tk-engine`, `@tk-critic-builds`, `@tk-critic-prose`, `@tk-merger`
- **Governing Specs:** `design/gdd/thien-kiep.md` (`AC-TK-01..83`, closing OQs `#2`, `#3`, `#6`, `#7`, `#8`, `#9`), `design/gdd/canh-gioi.md` (closing OQ `#2`), `design/world/depth/act11_thien_kiep/{PACK_SCHEMA,ENGINE_SPEC,BUILD_SPEC,XIANXIA_GUIDE,CANON_HOOKS,RUBRIC_TRIBULATION,RUBRIC_PROSE}.md`
- **Status:** **`2/2 APPROVED (0 P0 / 0 P1 / 0 P2)` — ALL GATES GREEN (`PASS2_BYTE_DIFFS: 0`, `78/78` GdUnit4 PASS across 14 units, `run_l10n_ci.py` `0` violations / `3,875` UI keys / `G_tofu = 0` / `bbox_clips = 0`, 5/5 `1280×720` screenshots verified with 3/3 VI re-captured spotless; ready to commit, zero commits made).**
- **Review Trail:** R1-A (`0 P0 / 2 P1 / 3 P2`) + R1-B (`0 P0 / 2 P1 / 3 P2`) -> Fix Lane F1 -> R2-A **`APPROVED (0 P0 / 0 P1 / 0 P2)`** (`78/78` GdUnit4 PASS, spotless re-captured VI screenshots `01`/`03`/`04`) & R2-B **`APPROVED (0 P0 / 0 P1 / 0 P2)`** (`29/29` exact SHA-256 matches, `PASS2_BYTE_DIFFS: 0`, `0` L10n violations).

---

## 1. Executive Summary

Act XI replaces the 6 provisional starter bosses with a full **two-step, 15-boss Heavenly Tribulation system** built with rich native C++17 `FightCore` kits, live **Đạo Tâm / Heart Demon (OQ #6)** counterplay, **15/15 globally distinct rewards** integrated with Act X treasures/pills, **additive two-step `StatSheet` tempered buffs**, and full **Tier-2 VI/EN localization** + `TribulationScreen` UI polish:

| Step ID | Display Name (VI / EN) | Transition | Waves | Pool (`b/q/s`) | `pool_ramp` / `bm_max` | `baseline_ref` (`off` / `ehp`) | Tempered Buff (`source`, Budget) |
|---|---|---|---:|---|---|---|---|
| `ket_dan_to_nguyen_anh` | *Nguyên Anh Tiểu Thiên Kiếp* / Minor Nascent-Soul Tribulation | `ket_dan` → `nguyen_anh` (R2 → R3) | **2** | **6** (`2/2/2`, `22/22` unique arts) | `1.40` / `1.40` | `4650.0` / `38800.0` | `tribulation_tempered_na` (**`40.0 W`**: `+14% attack_pct`, `+14% defense_pct`, `+8% tam_ma_resist_pct`) |
| `nguyen_anh_to_hoa_than` | *Hóa Thần Đại Thiên Kiếp* / Grand Deity-Transformation Tribulation | `nguyen_anh` → `hoa_than` (R3 → R4) | **3** | **9** (`3/3/3`, `35/35` unique arts) | `1.50` / `1.50` | `1500.0` / `9400.0` | `tribulation_tempered` (**`60.0 W`**: `+30% attack_pct`, `+30% defense_pct`) |

- **Additive 2-Step Stacking:** Clearing both tribulations stacks to **`+44% attack_pct`, `+44% defense_pct`, `+8% tam_ma_resist_pct` (`100.0 W`)** across `StatSheet` `build()`, `build_numeric()`, `build_combat()`, and save/reload roundtrips.
- **Zero Collateral Edits:** `assets/data/cultivation_realms.json`, `assets/data/character_edges.json`, `assets/data/cast_ratings.json`, `assets/data/l10n/zh_CN/`, and `site/data/*.data.js` were **100% untouched** by Act XI.

---

## 2. Complete 15-Boss Roster & Rewards Table (`provisional: false`, `0` `equiv_realm`)

### 2.1 Step 1 — `ket_dan_to_nguyen_anh` (`6` Bosses: `2 body / 2 qi / 2 soul`, `22/22` Unique Arts, `4` Reward Kinds)

| # | Boss ID | VI Name / EN Name | Kind | `mult` | `off` / `ehp` | Library Arts | Reward (`kind:template`, qty, Rarity) | Bilingual Reward Label |
|---:|---|---|---|---:|---:|---|---|---|
| 1 | `tk_na_canh_loi_chuy` | *Canh Kim Lôi Chùy* / Keen-Metal Thunder Hammer | `body` | `1.20` | `744.4` / `37302.0` | `iron-spark`, `metal-splitting-chop`, `sundering-wedge` | `treasure:thien_cong_dao_tinh` (`×1`, `R4`) | *Thiên Công Đạo Tinh* / Heavenly-Artisan Dao Crystal |
| 2 | `tk_na_xich_phong_tuy` | *Xích Phong Đoán Cốt* / Crimson-Gale Bone Scour | `body` | `1.15` | `883.2` / `35739.1` | `bleeding-slash`, `bone-turning-palm`, `crane-descends`, `reckless-gale` | `material:tu_kim_sa` (`×6`, `R5`) | *Tử Kim Sa ×6* / Purple Gold Sand ×6 |
| 3 | `tk_na_thanh_loi_kiet` | *Thanh Lôi Tẩy Tủy* / Azure-Thunder Marrow Wash | `qi` | `1.15` | `647.7` / `39000.4` | `forked-light`, `thunder-needle`, `static-charge`, `chain-arc` | `treasure:ngu_sac_linh_lo` (`×1`, `R4`) | *Ngũ Sắc Linh Lộ* / Five-Hue Spirit Dew |
| 4 | `tk_na_cuu_viem_hoa` | *Cửu Viêm Hỏa Kiếp* / Nine-Blaze Fire Tribulation | `qi` | `1.20` | `619.6` / `40763.6` | `furnace-heart`, `heat-haze`, `ash-rebirth`, `crescent-of-red-sand` | `pill:thanh_lo_nguyen_dan` (`×1`, `R5`, `Q0`) | *Thanh Lộ Nguyên Đan* / Azure-Dew Origin Pill |
| 5 | `tk_na_tam_ma_dao_anh` | *Tâm Ma Đạo Ảnh* / Heart-Demon Dao Shade | `soul` | `1.10` | `1831.0` / `20613.9` | `lamp-oil-lance`, `mind-thorn`, `shadow-erosion-cut` | `treasure:dao_an` (`×1`, `R4`) | *Đạo Ấn* / Dao Seal |
| 6 | `tk_na_am_phong_hon` | *Âm Phong Thực Hồn* / Yin-Wind Soul Gnaw | `soul` | `1.15` | `1836.7` / `21593.5` | `tolling-bell-requiem`, `song-of-heavens-pipes`, `trailing-gale`, `rime-lock-seal` | `talisman:pha_canh` (`×2`, `R3`) | *Phá Cảnh Phù ×2* / Realm-Breaking Talisman ×2 |

### 2.2 Step 2 — `nguyen_anh_to_hoa_than` (`9` Bosses: `3 body / 3 qi / 3 soul`, `35/35` Unique Arts, `3` Reward Kinds)

| # | Boss ID | VI Name / EN Name | Kind | `mult` | `off` / `ehp` | Library Arts | Reward (`kind:template`, qty, Rarity) | Bilingual Reward Label |
|---:|---|---|---|---:|---:|---|---|---|
| 7 | `tk_kim_loi_ton` | *Tử Kim Lôi Tôn* / Purple-Gold Thunder Sovereign | `body` | `1.15` | `219.1` / `9010.2` | `iron-spark`, `anchor-drop`, `bone-turning-palm`, `static-veil` | `treasure:thien_loi_dao_tuy` (`×1`, `R5`) | *Thiên Lôi Đạo Tủy* / Heaven-Thunder Dao Marrow |
| 8 | `tk_cuu_tieu_hinh` | *Cửu Tiêu Thiết Hình* / Nine-Heavens Iron Verdict | `body` | `1.20` | `244.5` / `8073.0` | `metal-splitting-chop`, `binding-thrust`, `ring-the-flaw`, `shatter-edge-cleave` | `talisman:kim_cuong` (`×3`, `R5`, `T4`) | *Kim Cương Phù ×3* / Diamond-Body Talisman ×3 |
| 9 | `tk_huyen_nhac_loi` | *Huyền Nhạc Trấn Kiếp* / Dark-Peak Crushing Tribulation | `body` | `1.25` | `183.4` / `10760.6` | `strata-hammer`, `sinking-weight`, `bastion-reprisal`, `earth-mooring-drop` | `treasure:bat_tu_thanh_moc_tam` (`×1`, `R6`) | *Bất Tử Thanh Mộc Tâm* / Undying Verdant-Wood Heart |
| 10 | `tk_thien_hoa_kiem` | *Thiên Hỏa Lô Kiếp* / Skyfire Furnace Tribulation | `qi` | `1.10` | `210.2` / `9390.6` | `cloud-splitting-bolt`, `furnace-heart`, `heat-haze`, `cut-the-horse` | `pill:thai_thanh_hoa_dan` (`×1`, `R6`, `Q0`) | *Thái Thanh Hóa Đan* / Grand-Purity Transformation Pill |
| 11 | `tk_huyen_bang_loi` | *Huyền Âm Băng Lôi* / Yin-Frost Calamity Lightning | `qi` | `1.20` | `197.7` / `9985.7` | `rolling-peal`, `drowning-palm`, `leaking-seal`, `rime-lock-seal` | `treasure:han_bang_linh_phach` (`×1`, `R5`) | *Hàn Băng Linh Phách* / Glacial-Ice Spirit Amber |
| 12 | `tk_ngu_hanh_loi` | *Ngũ Hành Hợp Lôi* / Five-Element Convergence Bolt | `qi` | `1.15` | `185.4` / `10647.2` | `tribulation-seal`, `blight-canker`, `eclipse-heaven-light-slash`, `drag-of-the-deep` | `treasure:thai_at_tinh_can_lien` (`×1`, `R6`) | *Thái Ất Tịnh Căn Liên* / Grand-Unity Root-Purifying Lotus |
| 13 | `tk_tam_ma_loi_anh` | *Tâm Ma Kính Ảnh* / Heart-Demon Mirror Shade | `soul` | `1.05` | `679.7` / `6638.6` | `heart-lamp-lance`, `lamp-oil-lance`, `forked-light` | `treasure:cuu_chuyen_dinh_hon_chau` (`×1`, `R5`) | *Cửu Chuyển Định Hồn Châu* / Nine-Turn Soul-Anchoring Pearl |
| 14 | `tk_u_minh_than_kiep` | *U Minh Đoạn Hồn Lôi* / Nether-Soul Severing Thunder | `soul` | `1.15` | `668.4` / `6655.6` | `mountain-splitting-thought`, `lamp-threading-needle`, `rolling-thunder`, `silencing-seal` | `treasure:thai_hu_khong_tinh` (`×1`, `R6`) | *Thái Hư Không Tinh* / Grand-Void Astral Crystal |
| 15 | `tk_nghiep_hoa_loi_kiep` | *Nghiệp Quả Thiên Lôi* / Karmic-Debt Heaven Thunder | `soul` | `1.10` | `499.2` / `6354.9` | `soul-ledger-chime`, `deaf-verdict`, `thunder-ninth-verdict`, `blood-ink-writ` | `pill:thanh_hu_tinh_tran_dan` (`×1`, `R6`, `Q1`) | *Thanh Hư Tịnh Trần Đan* / Clear-Void Dust-Washing Pill |

---

## 3. Calibration & Balance Verification (Dual-Engine Parity + Live Cast Spot-Check)

### 3.1 Python C++17 (`N = 4,000`/fighter) vs Live Headless Godot `TribulationHarness.measure()` (`N = 2,000`/fighter)

| Step | Metric | Target Band | Python C++17 (`N = 4,000`) | Live Godot (`N = 2,000`) | Delta vs C++17 | Verdict |
|---|---|---|---:|---:|---:|---|
| **Step 1 (`ket_dan_to_nguyen_anh`)** | `edge_mean` | `[0.90, 0.96]` | `0.9360` | **`0.9330`** | `-0.0030` (`< 0.6 SE`) | **PASS** |
| | `edge_min` (`top_end` / `top_end_the_tu`) | `>= 0.85` | `0.9360` | **`0.9295`** (`0.9365` / `0.9295`) | `-0.0065` | **PASS** |
| | `base_mean` (`typical-r2`) | `[0.55, 0.65]` | `0.6200` | **`0.6185`** (`se = 0.0109`) | `-0.0015` | **PASS** |
| | Failure Spread (`typical-r2`, `body/qi/soul`) | All 3 kinds; max boss `<= 60%` | `766 / 442 / 312` (`max 33.16%`) | **`373 / 244 / 146`** (`0` timeouts, `0%` edge W1 wipe) | Aligned | **PASS** |
| | Combined CF→NS Edge Crossing | `~0.30` (`difficulty-targets.md`) | `0.290` | **`0.289`** (`0.31 × 0.9330`) | Zero `cultivation_realms.json` edits | **PASS** |
| **Step 2 (`nguyen_anh_to_hoa_than`)** | `edge_mean` | `[0.87, 0.93]` | `0.8925` | **`0.8895`** | `-0.0030` (`< 0.5 SE`) | **PASS** |
| | `edge_min` (`top_end` / `top_end_the_tu`) | `>= 0.80` | `0.8780` | **`0.8710`** (`0.8710` / `0.9080`) | `-0.0070` | **PASS** |
| | `base_mean` (`typical-r3`) | `[0.45, 0.55]` | `0.4828` | **`0.4910`** (`se = 0.0112`) | `+0.0082` | **PASS** |
| | Realms `roll_target` (`0.20 / p_t_edge`) | `[0.215, 0.230]` | `0.2241` | **`0.2248`** | `+0.0007` | **PASS** |
| | Failure Spread (`typical-r3`, `soul/qi/body`) | All 3 kinds `>= 10%`, none `> 75%` | `1238 / 472 / 359` (`max 23.30%`) | **`631 / 225 / 162`** (`62.0% / 22.1% / 15.9%`; `0` timeouts) | Aligned | **PASS** |

- **`TribulationRules.validate(gd)` (Live Godot):** **`0` errors** across both steps and all 15 bosses (`AC-TK-68..79`).

### 3.2 OQ #6 Heart Demon / Đạo Tâm Live Counterplay Curve (`N = 200`/profile, Wave-2 `typical`)

| Soul Boss | Tainted (`tam_ma=35, dt=25`) | Shaky (`dt=25`) | Neutral Ref (`dt=0`) | Steadfast (`dt=75`) | Steadfast + `soul_res=30` |
|---|---|---|---|---|---|
| `tk_na_tam_ma_dao_anh` (Step 1) | `9%` HP | `21%` HP | `33%` HP | **`53%` HP** | **`72%` HP** |
| `tk_na_am_phong_hon` (Step 1) | `39%` HP | `48%` HP | `48%` HP | **`62%` HP** | **`77%` HP** |
| `tk_tam_ma_loi_anh` (Step 2) | **`18%` win rate** | `100%` (`11%` HP) | `21%` HP | **`43%` HP** | **`67%` HP** |
| `tk_u_minh_than_kiep` (Step 2) | `15%` HP | `30%` HP | `30%` HP | **`51%` HP** | **`71%` HP** |
| `tk_nghiep_hoa_loi_kiep` (Step 2) | `58%` HP | `63%` HP | `63%` HP | **`70%` HP** | **`82%` HP** |

### 3.3 Seed-101 Live Cast Spot-Check (`WorldBuilder.generate(101)`, `24` Characters × `N = 200` = `4,800` Live Godot Trials)

- **`0` crashes, `0` compile errors, `0` timeouts** (`G3.12–G3.14` PASS).
- **Peak Great-Perfection Gradient:** `tu_nhat_minh` (R3 `stg=3, lvl=100, dt=92, phap_tu`) `p_t = 0.995` (`199/200`, P2 OP outlier accepted per `balance-depth.md`); `gen:p2468` (R2 `stg=3, lvl=80, tan_tu`) `p_t = 0.550` (`body: 82, qi: 6, soul: 2`); unprepped `stg=0–2` NPCs `0.00–0.09` (confirming Great-Perfection prep is essential).
- **Live Cast OQ #6 & `AC-TK-41` Verification:** High-`dao_tam` cast (`la_trac_thach dt=60`: `0` soul deaths; `thach_lien_hoan dt=68`: `1` soul death) deflected Soul waves cleanly vs low-`dao_tam` NPCs (`71–81` soul deaths); `su_ngung_mac` logged `59` flight failures (`AC-TK-41` escape = death).

---

## 4. Automated Test, L10n CI & Critic Sign-Off Gates

| Gate | Command / Authority | Exact Measured Output | Verdict |
|---|---|---|---|
| **Act XI Validator Self-Test** | `python -I tools/design/world/check_act11_tribulation.py --self-test` | Clean 2-pack (15-boss) PASS + **39/39** negative checks verified | **PASS** |
| **Act XI Pack Lint** | `python -I tools/design/world/check_act11_tribulation.py --all` | `0` errors, `0` warnings (Step 1: 6 bosses `2/2/2`, 4 reward kinds; Step 2: 9 bosses `3/3/3`, 3 reward kinds) | **PASS** |
| **Act XI Merger Self-Test & Idempotency** | `python -I tools/design/world/merge_act11_tribulation.py --self-test` & `--check` | `PASS2_BYTE_DIFFS: 0` across all 6 files (`changed=False, written=False`, `zh_CN` untouched) | **PASS** |
| **Combat Balance & Mechanics Critic** | `@tk-critic-builds` (`RUBRIC_TRIBULATION.md` G1–G4) | `0 P0 / 0 P1 / 0 P2` (post-`tk_nghiep_hoa_loi_kiep` G1.5 counterplay fix + Wave 3B live Godot review) | **APPROVED** |
| **Prose & Xianxia Authenticity Critic** | `@tk-critic-prose` (`RUBRIC_PROSE.md` §1–§7) | `0 P0 / 0 P1 / 0 P2` (15/15 `tactical_note` ↔ calibrated `build` mechanical truth + 1:1 VI/EN parity) | **APPROVED** |
| **GdUnit4 Full Tribulation + Regression Sweep** | `python -I tools/run-tests-balanced.py ... --jobs 8` | Pre-R1 **`150/150` cases across 19 units** (`wall 85.3s`, `0/0/0`) + post-R1-A/R1-B fix sweep **`78/78` cases across 14 units** (`wall 73.5s`, `0` errors, `0` failures, `0` orphans; `cast_ratings.json` bit-identical; includes VI zero-English-leak & `tk:` effect-filter regression tests) | **PASS** |
| **Full Launch L10n CI Gate (with Godot)** | `python -I tools/l10n/run_l10n_ci.py` | `C_ui(vi/en)=1.0000/1.0000 (3875 keys)` \| `C_data_P0(vi/en)=1.0000/1.0000 (13143 recs)` \| `C_data_P1(vi/en)=1.0000/1.0000 (7064 recs)` \| `K_collision=0` \| `world_history_bare_hv=0/1011` \| `data_bin_l10n_bytes=0` \| `preset1_ok=True` \| `G_tofu=0` \| `H_ratio=[1.4375,1.5000]` \| `bbox_clips=0` \| `violations=0` | **PASS** |

---

## 5. Retained `1280×720` Visual QA Screenshots (`production/qa/evidence/act11-thien-kiep-2026-12-07/`)

All 5 windowed screenshots were captured via `map_shot_harness.gd` and visually inspected via `read_file` (`0` tofu, `0` overlap, `0` clipping, `0` built-in `tooltip_text`):

1. `production/qa/evidence/act11-thien-kiep-2026-12-07/01-step1-confirm-vi.png` — Step 1 (*Nguyên Anh Tiểu Thiên Kiếp — 2 Đợt*, `Kết Đan → Nguyên Anh`) VI confirmation header, lore, warning banner (zero tabletop jargon), localized VI escape-art warning, `Đan đột phá` / `Hóa Anh Đan (phẩm chất 3)`, and action buttons.
2. `production/qa/evidence/act11-thien-kiep-2026-12-07/02-step1-confirm-en.png` — Step 1 Boss Pool (EN) with visible `Counter:` cues and framed `Keen-Metal Thunder Hammer` `TooltipLayer` card (lore, counter, arts, resist, reward).
3. `production/qa/evidence/act11-thien-kiep-2026-12-07/03-step2-confirm-vi.png` — Step 2 (*Hóa Thần Đại Thiên Kiếp — 3 Đợt*, `Nguyên Anh → Hóa Thần`) Boss Pool (VI) with `Khắc chế:` cues and framed `Tử Kim Lôi Tôn` VI tooltip (`Thể (Vật lý) · Trọng số 1.0`, `Thực lực tương đối: 14% chuẩn cảnh giới`, `Kháng: Vật lý +25, Lôi +40`, zero `tk:` leaks).
4. `production/qa/evidence/act11-thien-kiep-2026-12-07/04-step1-result-vi.png` — Step 1 survival (`2 / 2 Đợt`), localized wave summary (`Hạ gục`, `Khí (Ngũ hành)`), dynamic `40 W` `Hiệu quả vĩnh viễn: Tiểu Kiếp Tôi Luyện [tribulation_tempered_na · 40 W]` (`+14% Công kích · +14% Phòng ngự · +8% Kháng tâm ma`), and reward picker (`Chí bảo · SL 1 · phẩm 4`).
5. `production/qa/evidence/act11-thien-kiep-2026-12-07/05-step2-result-en.png` — Step 2 survival (`3 / 3 Waves Cleared`), Wave 3 (`Heart-Demon Mirror Shade`), `Lasting Buff: Tribulation-Tempered [tribulation_tempered · 60 W]` (`+30% Attack · +30% Defense`), reward picker.

### 5.1 2-Phase Boss Portraits (`30/30` WebP + `.import`, `$0.30` OpenAI `gpt-image-2` `quality=low`)

- **Assets & Pipeline:** `15` Phase-1 stormy-sky vortex portraits (`assets/portraits/tribulation/<id>.webp`) + `15` 1:1 matching Phase-2 manifested boss avatars (`assets/portraits/tribulation/<id>__p2.webp`), all `1024×1536` WebP `q=90` (`11.12 MB` total) + `30/30` Godot `.webp.import` sidecars, indexed under `assets/portraits/portraits.json["tribulation"]` (`30` keys; `"type"` `144` & `"cast"` `2,103` untouched). Prompts archived in `design/world/depth/art/portraits/x-tribulation/1.json` & `design/world/depth/art/x-tribulation-prompts.md`; pipeline in `tools/asset-pipeline/portraits/paint_tribulation.py`.
- **UI & Combat Wiring:** Wired into `PortraitPicker` (`tribulation_texture(boss_id, phase)`), `TribulationScreen` (Phase-1 vortex in Confirm pool cards; Phase-2 manifested avatar on defeated/pushed Wave Result cards), and `FightScreen` (starts at Phase-1 storm vortex and dynamically manifests Phase-2 avatar at `<= 50%` HP with reversible timeline scrub).
- **Visual & Test Verification:** Re-captured all 5 windowed `1280×720` screenshots (`01`–`05`) showing live circular boss portrait medallions (`0` overlap/clipping) and verified **`113/113` GdUnit4 PASS across 13 units** (`tests/unit/tribulation/`, `tests/integration/tribulation/`, `ui_portraits_test.gd`, `ui_fight_playback_test.gd`, `ui_fight_log_test.gd`, wall `93.4s`).
- **Follow-Up Logged:** Heavenly Tribulation boss & wave SFX/VFX item logged in `production/todo.md` §7.4.

---

## 6. Programmatic SHA-256 Digest Manifest (`python -I hashlib.sha256`)

| File | Bytes | SHA-256 |
|---|---:|---|
| `assets/data/tribulation_rules.json` | 4065 | `ef44f6c3d5574cd9142507a35fe1edc5addbdc5f95e061aed9427e498b88fcb3` |
| `assets/data/tribulation_bosses.json` | 47968 | `86710a4b62995c7ff47cdc3caf5f80848d90178a7ef88ac50b3858a949822c19` |
| `assets/data/l10n/vi/tribulation_rules.json` | 830 | `c655dd3961294d4e01043b7f6105c6bb94f64737b0fdcf44b61d63c1b8644272` |
| `assets/data/l10n/en/tribulation_rules.json` | 772 | `6809d8b36c816ca256801d9aadb93a5ec913ca1fab2d10907f20fb4b4d2b1fb2` |
| `assets/data/l10n/vi/tribulation_bosses.json` | 7460 | `3e742a03890707f69644dfeb6b5ad9feea41a940167bceb9d4c4c864c6fb309b` |
| `assets/data/l10n/en/tribulation_bosses.json` | 6652 | `50f545f961c1f849bca49fa77c1f9b7fbd1e5b905d074080c3bfa1879627dce9` |
| `assets/l10n/ui/vi.po` | 416058 | `7ec07ebe61f5b37514803289fa62e42329553c62585f28783ebbd1dc16228de6` |
| `assets/l10n/ui/en.po` | 406959 | `68527ef25a7dfdca3ec104722b4426918a279f03893b34dcb796c85bf14b75ba` |
| `assets/portraits/portraits.json` | 44369 | `4bd77a6b05b2d8bd2b919db42432f05d5b47f683e5601e3d5457fb835d4549aa` |
| `design/world/depth/act11_thien_kiep/pack_step1_na_bosses.json` | 23323 | `77cf34e84fa31628042be712418979ece8ab1f74a852a4fdb49b5c4573a01223` |
| `design/world/depth/act11_thien_kiep/pack_step2_ht_bosses.json` | 34546 | `5dfc10c9c7858c4bf5d609502b77786a19f7fa373f88ce6d3cc43cbedc608092` |
| `design/world/depth/act11_thien_kiep/calibrated_builds_15.json` | 47834 | `306a88ae36bc4c73f9813314d34c171f9fca0bfcf85c1e0f604e9cbfca82dd28` |
| `design/world/depth/art/portraits/x-tribulation/1.json` | 36847 | `ab6f7ede5b667a26c1686339c97ec3a58fda93691324957946fefef55ea45309` |
| `tools/design/world/check_act11_tribulation.py` | 108120 | `acfb21cbc262a83976108fe257d54426fdb73c68bf169295aacb45ae890c7f79` |
| `tools/design/world/merge_act11_tribulation.py` | 25622 | `aa9ace9fef9d4812069b38f878b68a8e599d0cf616309dec3e8acb810702dea3` |
| `tools/l10n/lint_strings.py` | 34425 | `541c32de3aafc703e2534bbb289ca3b7bffe2955427a26ec98cadf3de6d6abc4` |
| `tools/asset-pipeline/portraits/paint_tribulation.py` | 30604 | `26347522a099c1ab9bd270202295db072e0a35cdf87829ed3f2b78c1d8a39464` |
| `src/gameplay/tribulation/tribulation_rules.gd` | 29517 | `b2703bc10dad2f41dafae982aab545a094a5d21256f77222591783c4ad45049e` |
| `src/gameplay/tribulation/tribulation_runner.gd` | 32586 | `8397067324164b973ef49be8297898a05a2c61fb2d39c9984271963ca9d83f99` |
| `src/gameplay/tribulation/tribulation_harness.gd` | 4567 | `253b83715ee9f253a94446ad4ab19ab171f04e60e1f5574021fde21db5df2654` |
| `src/gameplay/session/game_session.gd` | 385568 | `fd9b078fccb3a7ec0faa420eee1255d7f782edc5eb7e77d9ffd0d9999217777c` |
| `src/gameplay/session/game_query.gd` | 207208 | `352304adfb3e6ada5e5d69d4b827532a3c7e06bfa0016c98ba53b34e74b9fe83` |
| `src/ui/windows/tribulation_screen.gd` | 46621 | `8ca10e569529c2d7ee1cba7800b8cf3f6a5404b4d3480ca74ecdbc5971d2e6fe` |
| `src/ui/windows/character_window.gd` | 197673 | `a314e21cd7d665b7568a91afb08b614d2da636aad9bdb491bcbab5c1741f1c9e` |
| `src/ui/greybox/map_screen.gd` | 361787 | `ad188736d7ab5d60c2621dc2adc89e0d66051b3209cd60d41ec22c87a04e7539` |
| `src/ui/greybox/map_shot_harness.gd` | 55447 | `3eef2ec35b953642b840c37ed83d8ad62c9b4b25a3f0f43cbb0c2c09d2ff2bf7` |
| `src/ui/portraits/portrait_picker.gd` | 4722 | `8af314006d6e3c3a8408ba200a485277a303c59e5383d69aca048af0e6ffa907` |
| `src/ui/fight/fight_screen.gd` | 195248 | `2d924f282cc46bf855c0909a4382fcb21291337502ebf090c360a9736116e9d3` |
| `src/debug_terminal/terminal_views.gd` | 76620 | `637cf9b10b586f1e71519c265687cde1172746598faf3db1a02815111c30dc38` |
| `tests/unit/tribulation/tribulation_handoff_test.gd` | 6229 | `efd19b86f0c44bfa8b977c73f3ef29b7a356f34a5637705c00b6b25688159ab4` |
| `tests/unit/tribulation/tribulation_lint_test.gd` | 12957 | `59b297c741048a2b6a67546a3563e4b9d06b7dd891786b747b271487c16206f5` |
| `tests/unit/tribulation/tribulation_ui_test.gd` | 45529 | `1068465c1332c3e85d22f403379ea7b5411f83ab9b1534aa00e97463f2f4c81d` |
| `tests/integration/tribulation/tribulation_run_test.gd` | 26706 | `cd838948692ecd540f032fb9b3a6cef697e8930498133a824d27b2be526ce67e` |
| `tests/integration/tribulation/tribulation_combat_test.gd` | 11547 | `7e440a76249dc6b612290cea8808d67af94eeb33c5e5fd009aab236d1801edb5` |
