# Act X: Elixirs, Arrays & Heavenly Treasures — World Canon & Ecological Hooks (`CANON_HOOKS.md`)

- **Authority:** `@a10-lore-advisor` (World Canon, Ecological Grounding, Cast Accuracy & Anti-Spoiler Gate)
- **Canonical Sources Verified:** `assets/data/world_continent.json` (20 regions, 1,458 places, Formula G climate & land qi), `assets/data/world_history.json` (7 Great Sects, 43 Minor Sects, 11 Fallen Sects, 34 Legendary Items, 39 Secret Events, full living/dead cast), `src/gameplay/world/herb_fit.gd`, `assets/data/world_map.json`, and `design/world/depth/act9_provenance_lore/PROVENANCE_BRIEF.md`.
- **World Start Date:** **Thiên Nguyên Year 1200**.
- **Core Tone:** *Phàm Nhân Tu Tiên* — grounded scarcity, cold iron, charcoal ash, damp cave-abode limestone, real caravan prices, and long-memoried regional scars. No mythic hype, no novel IP borrowing, zero secret-tier spoilers.

---

## 0. Critical Formula G & Variant-Qi Alert (Read First!)

Before locking the 17 new herbs in `XIANXIA_GUIDE.md` and `ENGINE_SPEC.md`, note these **exact runtime facts** from `src/gameplay/world/herb_fit.gd`, `assets/data/world_map.json`, and `assets/data/world_continent.json`:

1. **Exact Climate Index Formula (`world_map.json`):**
   - `T_idx = clamp((temp_c - (-10.0)) / (40.0 - (-10.0)) * 100, 0, 100)` (`-10°C -> 0`, `+40°C -> 100`)
   - `R_idx = clamp((rain_mm - 0.0) / (1600.0 - 0.0) * 100, 0, 100)` (`0 mm -> 0`, `1600 mm -> 100`)
2. **Exact Formula G Parameters (`items_herbs.json` + `herb_fit.gd`):**
   - `fit = f_e * f_T * f_R * f_D`, where `e_floor = 0.30`, `s_full_base = 25`, `s_full_variant = 15`, `fall = 30`, `plant_floor = 0.20`.
   - `density_need_by_rarity`: `R1=0`, `R2=0`, `R3=1.0`, `R4=1.2`, `R5=1.5`, `R6=1.8`.
   - **Multi-Element Max Rule:** `herb_fit.gd` evaluates **every element in `elements[]`** and takes the **highest `f_e`**.
3. **CRITICAL — Continent Variant-Qi Scarcity (`world_continent.json` `mu`):**
   - **3 Variant Elements have `0.0` natural land qi everywhere on the continent:** **`huyet` (0 places), `hu_khong` (0 places), `hon_don` (0 places)**.
   - **2 Variant Elements are ultra-rare:** **`phong` (only 5 places across 3 regions: r14, r18, r19)** and **`quang` (only 9 places across 4 regions: r06, r07, r08, r16)**.
   - **3 Variant Elements have strong regional clusters:** **`am` (29 places; peaks in r13, r19, r15, r03, r16)**, **`bang` (23 places; peaks in r07, r15, r08)**, and **`loi` (21 places; peaks in r07, r19, r15, r16)**.
   - **Mandatory Ecological Rule for Variant Herbs:** Any herb carrying a variant element (`bang`, `loi`, `phong`, `quang`, `am`, `huyet`, `hu_khong`, `hon_don`) **MUST list a paired base element in `elements[]`** (e.g., `["bang", "thuy"]`, `["loi", "kim"]`, `["phong", "moc"]`, `["quang", "hoa"]`, `["am", "thuy"]` or `["am", "tho"]`, `["huyet", "hoa"]`, `["hu_khong", "kim"]` or `["hu_khong", "thuy"]`, `["hon_don", "tho"]`). Doing so guarantees:
     - `>= 3` playable growing regions (`fit >= 0.60`) via the paired base element,
     - True ecological peak yield (`f_e = 1.0` via `s_full_variant = 15`) at real variant-qi hotspots or Layer-3 qi pushes,
     - Clean compatibility with Formula B alchemy recipes (`usual` + element value).
4. **Density Reality for R5 (`D_need = 1.5`) & R6 (`D_need = 1.8`) Herbs:**
   - Only **7 regions** have natural places with `D >= 1.8`: **r19** (6 places, max 2.26), **r18** (3, max 2.22), **r14** (6, max 2.11), **r16** (6, max 2.03), **r04** (1, max 1.93), **r15** (1, max 1.91), **r03** (1, max 1.85).
   - **14 regions** have places with `D >= 1.5` (add r02 `1.79`, r07 `1.79`, r06 `1.76`, r20 `1.70`, r12 `1.63`, r08 `1.57`, r13 `1.57`, r09 `1.54`, r11 `1.53`, r05 `1.50`). R5–R6 herbs naturally demand great spirit veins, volcanic calderas, sect mountains, or a high-level `Tụ Linh Trận`!

---

## 1. 20-Region Ecological & Botanical Map (`world_continent.json`)

### 1.1 Complete 20-Region Climate, Biome, Qi & Landmark Table

| ID | Canonical Region Name (EN Gloss) | Holder | `T_c` (`T_idx`) | `R_mm` (`R_idx`) | Dominant Biomes | Dominant Base Qi (Avg / Peak) | Variant Qi Hotspots (Max Share) | `D_max` | Key Ecological Landmarks |
|---|---|---|---|---|---|---|---|---|---|
| **r01** | **Lãnh Nguyệt Lâm** (*Forest of the Cold Moon*) | `tung_dao` | `1.1°C` (**22**) | `757` (**47**) | Temp. forest 78%, Tundra 15%, Swamp 5%, Lake 3% | **Mộc** 40 (60), **Thủy** 28 (51) | — | 1.35 | `Hạo Nguyệt Hồ`, `Hàn Kính Hồ`, `Tàng Châu Đàm`, `Tẩy Nguyệt Đàm`, `Hàm Nguyệt Trang`, `Sương Tùng Các` |
| **r02** | **Tuyết Hỏa Giác** (*Cape of Snow and Fire*) | `thuy_vi` | `6.0°C` (**32**) | `972` (**61**) | Temp. forest 71%, Tundra 17%, Swamp 4%, High mtn 4% | **Thủy** 36 (56), **Mộc** 27 (56), **Hỏa** peaks 48 | — | 1.79 | `Hồ Tâm Thang` (hot spring), `Hỏa Ngọc Mạch` (vein), `Tuyết Để Tuyền`, `Lưu Hỏa Khẩu` (lava vent), `Hồng Lô Cốc`, `Vụ Ẩn Môn` |
| **r03** | **Thanh Loan Lĩnh** (*Ridges of the Blue Peaks*) | `thuy_vi` | `2.2°C` (**24**) | `887` (**55**) | Temp. forest 68%, High mtn 14%, Tundra 13%, Karst 2% | **Mộc** 30 (50), **Thủy** 25 (51), **Kim** peaks 51, **Hỏa** peaks 48 | `am` (24: `Tuyến Thiên Hạp`) | 1.85 | `Thúy Vi Tông`, `Thúy Vi Nhai Đường` (`Thanh Lam Mạch`), `Vân Khởi Quán`, `Tuyến Thiên Hạp`, `Hộ Lâm Đường`, `Lam Yên Thị` |
| **r04** | **Thâm Tùng Hải** (*Deep Sea of Pines*) | `tung_dao` | `4.9°C` (**30**) | `866` (**54**) | Temp. forest 88%, High mtn 8%, Tundra 1% | **Mộc** 40 (55), **Thủy** 19 (51), **Kim** peaks 48 | — | 1.93 | `Tùng Đào Cung`, `Thương Tùng Mạch`, `Thính Đào Nhãn`, `Vạn Hác Viện`, `Tuần Tùng Đường`, `Tùng Hạ Thị` |
| **r05** | **Cửu Khúc Xuyên** (*Land of the Nine-Bend River*) | `tung_dao` | `2.2°C` (**24**) | `697` (**44**) | Temp. forest 85%, Tundra 7%, Swamp 5%, High mtn 3% | **Mộc** 44 (58), **Thủy** 21 (51) | — | 1.50 | `Thải Chi Cốc`, `Bách Thảo Mạch`, `Tẩy Sa Tuyền`, `Lãng Đào Môn`, `Ngạo Tuyết Phái`, `Đào Sa Thị` |
| **r06** | **Dao Quang Lĩnh** (*Ridge of the Jade Light*) | `thien_xu` | `5.3°C` (**31**) | `562` (**35**) | Temp. forest 60%, High mtn 23%, Steppe 9%, Badlands 6% | **Mộc** 28 (57), **Thổ** 22 (37), **Kim** 21 (48) | `quang` (40: `Trích Tinh Phong`, 14: `Tuyết Ngọc Khoáng`), `bang` (10) | 1.76 | `Tinh Tủy Mạch`, `Trích Tinh Phong`, `Tuyết Ngọc Khoáng`, `Cửu Cao Phái`, `Họa Tinh Đường`, `Thanh Đằng Mạch`, `Phá Quân Môn` (ruin) |
| **r07** | **Ngọc Hồ Sơn** (*Mountains of the Jade Vessel*) | `bang_tam` | `1.4°C` (**23**) | `1033` (**65**) | Temp. forest 46%, High mtn 33%, Tundra 9%, Swamp 7%, Glacier 4% | **Thủy** 27 (67), **Kim** 24 (49), **Hỏa** peaks 51 (volcano) | `bang` (40: `Băng Bích Nhai`, `Phong Tuyết Đỉnh`, `Băng Trụ Phong`, 22: `Băng Tâm Các`), `loi` (66: `Băng Phách Mạch`, 26: `Nguyệt Thạch Khoáng`), `quang` (40: `Lê Hoa Am`) | 1.79 | `Băng Tâm Các`, `Băng Phách Mạch`, `Lê Hoa Am`, `Hàn Giao Chử`, `Hàn Ngọc Khoáng`, `Chúc Long Sơn` (volcano), `Hàn Diễm Khẩu` (lava vent) |
| **r08** | **Cô Yên Mạc** (*Desert of the Lone Smoke*) | `bang_tam` | `8.3°C` (**37**) | `264` (**17**) | Steppe 44%, Desert 20%, High mtn 15%, Grass 8%, Badlands 5% | **Thổ** 32 (43), **Kim** 23 (43), **Hỏa** 22 (44) | `quang` (14: `Băng Quan Phong`), `bang` (10: `Tuyết Tôn Phong`) | 1.57 | `Tẩy Kiếm Tuyền`, `Lục Ba Đàm`, `Viên Đề Hạp`, `Tuyết Tôn Phong`, `Dạ Quang Môn`, `Trấn Sa Đường`, `Ôn Thạch Thang` |
| **r09** | **Hàn Sương Châu** (*Land of Cold Frost*) | `bang_tam` | `4.5°C` (**29**) | `947` (**59**) | Temp. forest 69%, Tundra 12%, High mtn 9%, Steppe 4%, Swamp 3% | **Thủy** 30 (56), **Mộc** 28 (50), **Kim** peaks 51, **Hỏa** peaks 50 | `am` (14) | 1.54 | `Tống Khách Thị`, `Noãn Ngọc Tuyền`, `Sương Diễm Sơn` (volcano), `Bình Minh Hồ`, `Phiến Băng Hồ`, `Huyền Minh Động` (deep cave), `Trạc Anh Đài`, `Lãnh Giang Phái` |
| **r10** | **Cô Vụ Đảo** (*Isle of the Lone Wild Duck*) | `lac_ha` | `25.4°C` (**71**) | `1224` (**77**) | Grassland 53%, Bamboo 20%, Jungle 18%, Temp. forest 5% | **Mộc** 30 (50), **Thủy** 25 (41), **Hỏa** 18 (24) | — | 1.20 | `Bình Thủy Môn`, `Nhàn Vân Quán`, `Tương Phùng Thị`, `Tha Hương Tuyền`, `Tẩy Trần Tuyền`, `Phong Vương Mạch` |
| **r11** | **Trường Thiên Nguyên** (*Plain of the Endless Sky*) | `lac_ha` | `16.6°C` (**53**) | `511` (**32**) | Grassland 59%, Steppe 23%, Temp. forest 17% | **Thủy** 25 (58), **Thổ** 23 (41), **Mộc** 23 (39) | — | 1.53 | `Mục Vân Trang`, `Nhạn Trận Môn`, `Tịch Chiếu Đảo`, `Phù Chử Đảo`, `Lạc Nhạn Hồ`, `Trì Vân Mạch` |
| **r12** | **Thu Thủy Loan** (*Bay of Autumn Water*) | `lac_ha` | `21.6°C` (**63**) | `634` (**40**) | Steppe 39%, Grassland 37%, Badlands 9%, Bamboo 5% | **Thổ** 31 (50), **Hỏa** 20 (26), **Mộc** 18 (39), **Kim** peaks 42 | `am` (12) | 1.63 | `Trường Hà Mạch`, `Thiên Bảo Trai`, `Minh Loan Các` (`Tằng Loan Phong`), `Vong Ưu Tuyền`, `Ngọc Lộ Thang`, `Tử Trúc Mạch`, `Vật Hoa Thị` |
| **r13** | **Ngư Ca Xuyên** (*River Land of the Fishermen's Songs*) | `lac_ha` | `14.1°C` (**48**) | `580` (**36**) | Temp. forest 36%, Grass 25%, Steppe 20%, Badlands 9%, Karst 5% | **Mộc** 28 (43), **Thổ** 25 (47), **Thủy** 17 (36), **Hỏa** peaks 38 | `am` (**26**: `U Lan Cốc`, `Hãm Thạch Trấn`, `Ngọc Nhũ Tuyền`, `Oanh Hồi Hạp` — strongest regional `am` cluster!) | 1.57 | `Lạc Hà Tông`, `Nam Phố Đường`, `Yên Quang Các`, `Ngọc Nhũ Tuyền`, `U Lan Cốc`, `Oanh Hồi Hạp`, `Chiết Kích Nguyên` & `Vạn Cốt Trủng` (miasma plain) |
| **r14** | **Thiên Tuyền Nguyên** (*Plain of the Heavenly Jade Wheel*) | `thien_xu` | `9.0°C` (**38**) | `328` (**21**) | High mtn 27%, Steppe 26%, Highland 21%, Temp. forest 15%, Badlands 6% | **Thổ** 38 (62), **Kim** 25 (48), **Hỏa** 16 (32) | `phong` (31: `Tập Trận Khoáng`, 20: `Thương Ưng Đài`), `am` (10) | 2.11 | `Thiên Xu Tông` (`Bắc Thần Điện`), `Hoa Cái Đường`, `Củng Tinh Quán`, `Tử Vi Mạch`, `Phong Văn Hồ`, `Tinh Lạc Hồ`, `Cố Lũy`, `Thương Ưng Đài`, `Thiên Quyền Thị` |
| **r15** | **Ngọc Hành Sơn** (*Mountains of the Jade Balance*) | `thien_xu` | `13.0°C` (**46**) | `611` (**38**) | High mtn 46%, Steppe 20%, Grass 15%, Desert 7%, Badlands 4% | **Kim** 33 (58), **Thổ** 29 (44), **Hỏa** 17 (51) | `loi` (40: `Cùng Mục Phong`, 37: `Hắc Phong Trại`), `am` (26: `Hắc Ưng Phong`), `bang` (10: `Ngân Giáp Phong`) | 1.91 | `Thối Tinh Môn`, `Chân Kim Các`, `Phất Y Cốc`, `Xích Viêm Khẩu` (lava vent), `Vạn Trùng Hạp`, `Cửu U Động` (deep cave) |
| **r16** | **Thê Ngô Lĩnh** (*Ridge Where the Phoenix Roosts*) | `phuong_minh` | `22.3°C` (**65**) | `1864` (**100**) | High mtn 38%, Grass 23%, Bamboo 16%, Jungle 11% | **Kim** 25 (51), **Mộc** 22 (42), **Thổ** 20 (31), **Thủy** 20 (55), **Hỏa** peaks 51 | `loi` (40: `Cao Cương Phong`, 15: `Lưu Kim Khoáng`), `quang` (40: `Cao Cương Phong`), `am` (19: `Chung Nhũ Động`) | 2.03 | `Đan Sơn Mạch`, `Niết Hỏa Khẩu` (lava vent), `Lôi Ngô Lâm` (lightning wood), `Trúc Thực Viên`, `Bách Vũ Các`, `Tương Phi Đảo`, `Thiều Âm Thị` |
| **r17** | **Triêu Dương Nguyên** (*Plain of the Morning Sun*) | `phuong_minh` | `19.5°C` (**59**) | `559` (**35**) | Grassland 47%, Steppe 33%, High mtn 11%, Temp. forest 6% | **Thổ** 27 (39), **Thủy** 19 (46), **Mộc** 19 (32), **Kim** 18 (42), **Hỏa** 18 (28) | `am` (9) | 1.36 | `Lễ Tuyền Phái`, `Vọng Triều Đường`, `Cam Lộ Thang`, `Bạc Hà Đàm`, `Minh Kính Hồ`, `Hàm Ôn Tuyền` |
| **r18** | **Tiêu Vũ Lâm** (*Forest of Rain on Banana Leaves*) | `thinh_vu` | `22.3°C` (**65**) | `929` (**58**) | Grassland 35%, Jungle 18%, High mtn 12%, Steppe 10%, Bamboo 8%, Badlands 7% | **Thổ** 26 (47), **Mộc** 24 (44), **Hỏa** 20 (53), **Kim** 17 (31) | `am` (15), `phong` (14: `Hồi Lôi Phong`), `bang` (6) | 2.22 | `Hồng Đậu Trang`, `Vũ Linh Đường`, `Tế Vũ Mạch`, `Tàn Hà Hồ`, `Ôn Vũ Thang`, `Quế Hương Thang`, `Hồi Lôi Phong` |
| **r19** | **Kinh Trập Sơn** (*Mountains of the Waking Thunder*) | `thinh_vu` | `21.8°C` (**64**) | `1035` (**65**) | High mtn 32%, Grass 25%, Bamboo 18%, Jungle 13%, Steppe 6% | **Kim** 31 (60), **Thổ** 22 (37), **Mộc** 19 (51), **Hỏa** peaks 54 | `loi` (40: `Thính Vũ Lâu`, 37: `Tử Tinh Khoáng`, 23: `Kinh Lôi Mạch`), `phong` (35: `Ủng Vân Phong`, 13: `Hấp Thiết Khoáng`), `am` (34: `Thủ Động Trại`) | 2.26 | `Thính Vũ Lâu`, `Kinh Lôi Mạch`, `Lôi Trúc Lâm` / `Kiếp Trúc Lâm` / `Tiêu Đồng Lâm` / `Hắc Đàn Mộc` (4 lightning woods!), `Tàng Trập Động` (deep cave), `Cốc Vũ Quán`, `Thu Phần Các`, `Xuyên Lâm Môn`, `Hạnh Hoa Thị` |
| **r20** | **Đan Huyệt Châu** (*Coast of the Vermilion Caves*) | `phuong_minh` | `25.8°C` (**72**) | `1450` (**91**) | Grassland 41%, Jungle 35%, Steppe 9%, Bamboo 6% | **Thủy** 33 (59), **Mộc** 22 (43), **Hỏa** 19 (57) | — | 1.70 | `Phượng Minh Cung`, `Phần Vũ Đường`, `Chức Hà Các`, `Chúc Dung Khẩu` & `Luyện Vũ Huyệt` (lava vents), `Chu Sa Tuyền`, `Dục Nhật Đảo`, gate of `Phù Tang Cảnh` |

### 1.2 Element-by-Element Botanical Habitat Guide (For Formula G Alignment)

Use these verified `(T_idx, R_idx)` bands so every herb's lore habitat and numeric Formula G parameters match the live continent:

| Element | Optimal Regions (`fit >= 0.6`) | Recommended Climate Band `(T_idx, R_idx)` | Canonical Ecological Anchors (Public Lore) |
|---|---|---|---|
| **Mộc (Wood)** | r01, r03, r04, r05 (cool pine/river); r10, r16, r18, r19, r20 (warm bamboo/jungle) | Cool forest: `T 25–35, R 45–60`; Warm bamboo/jungle: `T 60–72, R 60–90` | `Thâm Tùng Hải`, `Bách Thảo Mạch` (r05), `Thanh Loan Lĩnh` herb slopes, `Trúc Thực Viên` bamboo groves (r16), `Cô Vụ Đảo` jungles (r10) |
| **Thủy (Water)** | r01, r02, r07, r09 (cold lakes/frost coast); r10, r11, r16, r20 (warm river/coast) | Cold lake/coast: `T 22–32, R 48–65`; Warm delta/coast: `T 60–72, R 65–95` | `Hạo Nguyệt Hồ` & `Tẩy Nguyệt Đàm` (r01), `Bình Minh Hồ` (r09), `Ngọc Nhũ Tuyền` (r13), `Cam Lộ Thang` (r17), `Đan Huyệt Châu` hot coastal marshes (r20) |
| **Hỏa (Fire)** | r08, r14, r15 (dry highlands/badlands); r12, r18, r19, r20 (warm vents/jungles); plus northern volcanic pockets r02, r07, r09 | Arid/volcanic: `T 50–72, R 20–45`; Humid vent/tropical: `T 62–75, R 55–90` | `Chúc Dung Khẩu` & `Luyện Vũ Huyệt` (r20), `Niết Hỏa Khẩu` & `Đan Sơn Mạch` (r16), `Xích Viêm Khẩu` (r15), `Lưu Hỏa Khẩu` & `Hỏa Ngọc Mạch` (r02), `Chúc Long Sơn` (r07) |
| **Thổ (Earth)** | r08, r14, r15 (arid steppe/highland/badlands); r11, r12, r13, r17, r18 (plains & karst) | Highland/badland: `T 35–50, R 18–38`; Warm steppe/karst: `T 48–65, R 32–55` | `Thiên Tuyền Nguyên` badlands & cinnabar hills (r14), `Cô Yên Mạc` dry steppes (r08), `Ngư Ca Xuyên` karst & dusk fields (r13), `Thu Thủy Loan` loam banks (r12) |
| **Kim (Metal)** | r06, r07, r14, r15 (cold/cool high-mountain ore ridges); r16, r19 (warm thunder-ore massifs) | High ore peaks: `T 25–48, R 25–55`; Southern ore massifs: `T 60–68, R 60–90` | `Ngọc Hành Sơn` star-iron slopes (r15), `Dao Quang Lĩnh` & `Tinh Tủy Mạch` (r06), `Kinh Trập Sơn` (`Sa Kim Khoáng`, `Tử Tinh Khoáng`, r19), `Thúy Vi Nhai Đường` iron-vein cliffs (r03) |
| **Băng (Ice) — pair `thuy` or `kim`** | **r07** (`Ngọc Hồ Sơn`, glacier + 7 `bang` sites), r01, r03, r09, high peaks of r08/r15 | `T 18–30, R 45–65` | `Băng Bích Nhai`, `Phong Tuyết Đỉnh`, `Băng Trụ Phong`, `Hàn Ngọc Khoáng`, `Hàn Giao Chử` (r07), `Tuyết Tôn Phong` (r08), `Phiến Băng Hồ` (r09) |
| **Lôi (Thunder) — pair `kim` or `moc`** | **r19** (`Kinh Trập Sơn`), **r16** (`Thê Ngô Lĩnh`), **r15** (`Ngọc Hành Sơn`), **r07** (`Băng Phách Mạch`) | Southern storm massif: `T 55–68, R 55–85` (or cool peak `T 30–50, R 40–65`) | `Kinh Lôi Mạch`, `Lôi Trúc Lâm`, `Kiếp Trúc Lâm`, `Tiêu Đồng Lâm` (r19), `Lôi Ngô Lâm` & `Cao Cương Phong` (r16), `Cùng Mục Phong` (r15), `Băng Phách Mạch` (r07, Year 700 frozen tribulation) |
| **Phong (Wind) — pair `moc` or `tho`** | **r14** (`Thương Ưng Đài`, `Tập Trận Khoáng`), **r19** (`Ủng Vân Phong`), **r18** (`Hồi Lôi Phong`), plus open plains r06/r11/r17 | Open ridge/steppe wind-corridor: `T 38–64, R 22–58` | `Ủng Vân Phong` (r19), `Thương Ưng Đài` (r14), `Hồi Lôi Phong` (r18), `Dao Quang Lĩnh` crane ridges (r06), `Trường Thiên Nguyên` open plains (r11) |
| **Quang (Light) — pair `hoa` or `kim`** | **r06** (`Trích Tinh Phong`, `Tuyết Ngọc Khoáng`), **r07** (`Lê Hoa Am`, `Hàn Ngọc Khoáng`), **r08** (`Băng Quan Phong`), **r16** (`Cao Cương Phong`) | Sun-bleached high peaks: `T 25–45, R 25–60` (or southern ridge `T 55–68, R 50–90`) | `Trích Tinh Phong` (r06), `Cao Cương Phong` (r16), `Băng Quan Phong` (r08), `Triêu Dương Nguyên` morning-sun plains (r17), `Dục Nhật Đảo` (r20) |
| **Ám (Dark/Yin) — pair `thuy` or `tho`** | **r13** (`U Lan Cốc`, `Oanh Hồi Hạp`, `Ngọc Nhũ Tuyền`), **r19** (`Thủ Động Trại`, `Tàng Trập Động`), **r15** (`Hắc Ưng Phong`, `Cửu U Động`), **r03** (`Tuyến Thiên Hạp`), **r16** (`Chung Nhũ Động`) | Shaded karst/gorge/deep cave: `T 42–65, R 35–68` | `U Lan Cốc` & `Oanh Hồi Hạp` (r13), `Cửu U Động` (r15), `Tàng Trập Động` (r19), `Huyền Minh Động` (r09), `Tuyến Thiên Hạp` (r03), `Chung Nhũ Động` (r16) |
| **Huyết (Blood) — MUST pair `hoa` or `moc`** | Zero natural `huyet` land qi (`mu=0.0`); grows in warm Fire/Wood vents, iron-red soil, battle-scarred plains (r13, r16, r18, r19, r20) | `T 55–72, R 45–80` (paired with `hoa` or `moc`) | `Đan Sơn Mạch` cinnabar veins (r16), `Chúc Dung Khẩu` iron-red vent ash (r20), `Tiêu Vũ Lâm` red-clay ravines (r18), border edges of `Chiết Kích Nguyên` (r13) |
| **Hư Không (Void) — MUST pair `kim` or `thuy`** | Zero natural `hu_khong` land qi (`mu=0.0`); anchored in high-altitude mist peaks, deep karst caves, or sea-fog islands (r03, r07, r14, r15, r19) | `T 28–55, R 30–65` (paired with `kim` or `thuy`) | `Cửu U Động` (r15), `Tàng Trập Động` (r19), `Huyền Minh Động` (r09), high cloud-gaps of `Ngọc Hành Sơn` (r15) & `Thiên Tuyền Nguyên` (r14) |
| **Hỗn Độn (Chaos) — MUST pair `tho` or `moc`** | Zero natural `hon_don` land qi (`mu=0.0`); anchored at rare element-clash zones — snow-and-fire capes, volcanic glaciers, high-density veins (r02, r03, r07, r14, r16, r19) | `T 30–62, R 40–75` (paired with `tho` or `moc`) | `Tuyết Hỏa Giác` (`Hỏa Ngọc Mạch` beside tundra, r02), `Ngọc Hồ Sơn` (`Chúc Long Sơn` beside glaciers, r07), `Thê Ngô Lĩnh` (`Đan Sơn Mạch` in monsoon jungle, r16) |

---

## 2. Sect Craft Lineages & Provenance Hooks (`world_history.json`)

### 2.1 The 7 Great Sects (Craft Anchors & Seat Arrays)

| Sect | Est. | Align | Elements | Specialty | Seat Region | Seat Array | Living Head (`sex`, Realm) | Craft, Alchemy, Formation & Treasure Lineage |
|---|---|---|---|---|---|---|---|---|
| **Thiên Xu Tông** | 120 | *Trung* | `kim`, `tho` (+`quang`, `am`) | `tran_su` | r14 (`Bắc Thần Điện`) | — | **Doãn Ngọc Hành** (`M`, NA) | Premier **Formation Masters** of the continent; North Star Compact (510), star-chart boundary steles, assay weights (`Bạch Ngân` mint), stone column arrays (`Xu Trụ Phong`), vault seals. |
| **Tùng Đào Cung** | 200 | *Chính* | `moc`, `thuy` | `phap_tu` | r04 (`Thâm Tùng Hải`) | — | **Đàm Tùng Lại** (`M`, NA) | Pine-resin lacquer, river dikes, acoustic listening-pine wards, northern herb trade via `Thải Chi Cốc` & `Hàm Nguyệt Trang`. Grand Elder **Thôi Khinh Hồng** (`F`, *Hóa Thần*, retired at `Thính Đào Nhãn`). |
| **Lạc Hà Tông** | 290 | *Trung* | `tho`, `moc` | `phap_tu` | r13 (`Ngư Ca Xuyên`) | **`Vân Kiều Trận`** | **Tô Vãn Chiếu** (`F`, NA) | Moved up-mountain in 1185; dusk-silk craft, river trade, patron of `Thiên Bảo Trai`, `Nam Phố Đường`, `Yên Quang Các`, and `Minh Loan Các`. Carries public 1179 debt to `Thiên Bảo Trai`. |
| **Thính Vũ Lâu** | 380 | *Ma* | `kim`, `loi` (`hoa`) | `kiem_tu` | r19 (`Kinh Trập Sơn`) | **`Thiết Vũ Trận`** | **Mạnh Dạ Vũ** (`M`, NA) | Moved to thunder ridge in 1166; rain-quenched blades, thunder-vein arrays (`Kinh Lôi Mạch`), fierce poisons/wards via vassals `Hồng Đậu Trang`, `Thu Phần Các`, `Vũ Linh Đường`. |
| **Băng Tâm Các** | 440 | *Chính* | `thuy`, `bang` | `kiem_tu` | r07 (`Ngọc Hồ Sơn`) | **`Ngọc Hồ Trận`** | **Sở Ngọc Hồ** (`F`, NA) | Cold-forged needles, frost-jade vessels, glacier herb gathering (`Băng Tâm Thảo`), Hall of Cold Law. Employs guest Fire-root alchemist **Viên Chước** (`M`, KĐ). |
| **Phượng Minh Cung** | 480 | *Chính* | `hoa`, `moc` | `phap_tu` | r20 (`Đan Huyệt Châu`) | **`Phượng Sào Trận`** | **Hoa Triêu Dương** (`F`, NA) | Moved seat in 1162; wutong (*ngô đồng*) wood craft, volcanic vent refining (`Chúc Dung Khẩu`, `Đan Sơn Mạch`), fire-silk (`Chức Hà Các`), spirit-grain & aviaries (`Trúc Thực Viên`, `Bách Vũ Các`). |
| **Thúy Vi Tông** | 500 | *Chính* | `moc`, `tho` | **`dan_su`** | r03 (`Thanh Loan Lĩnh`) | **`Xuân Hồi Trận`** | **Ngu Lam Sơn** (`M`, NA) | **Continent's premier Alchemy Great Sect.** Moved down from Cliff Hall in 1001; keeps the famed **`Thanh Lô` (Green Furnace)** lit by **Âu Dương Thanh Lô** (`M`, 470–932), now tended by Furnace Master **Úy Thanh Diễm** (`M`, NA). |

### 2.2 Craft-Specialized Active Minor Sects (Grouped by Act X Domain)

#### A. Alchemy, Pill Furnaces & Medicinal Wine (`dan_su`)
1. **`Thải Chi Cốc`** (Est. **480**, r05 `Cửu Khúc Xuyên`, *Chính*, `moc`/`thuy`, vassal of `Tùng Đào`) — Head **Nghiêm Linh Chi** (`F`, KĐ). Terraced river-bend herb fields, lingzhi (*linh chi*) cultivation, and clean restorative pills.
2. **`Hồng Lô Cốc`** (Est. **650**, r02 `Tuyết Hỏa Giác`, *Chính*, `hoa`/`thuy`, vassal of `Thúy Vi`) — Head **Đồng Hồng Lô** (`M`, KĐ). Volcanic-fire alchemy at *"the furnace said never to cool"* (`Lưu Hỏa Khẩu` / `Hỏa Ngọc Mạch`); also fuses sea-ice and fire-ore under Master Smith **Chử Xích Thiết** (`M`, KĐ).
3. **`Lễ Tuyền Phái`** (Est. **660**, r17 `Triêu Dương Nguyên`, *Chính*, `moc`/`thuy`, vassal of `Phượng Minh`, array **`Triêu Hà Kính`**) — Head **Mai Lễ Tuyền** (`F`, KĐ). Sweet-spring healing tinctures, detoxifying decoctions, and medicinal spirit wine.
4. **`Hồng Đậu Trang`** (Est. **910**, r18 `Tiêu Vũ Lâm`, ***Ma***, `moc`/`thuy`, vassal of `Thính Vũ`, array **`Hồng Giá Trận`**) — Head **Nghê Hồng Đậu** (`F`, KĐ). Fierce red-bean poisons, blood-stirring elixirs, and veiled charm-incense.
5. **`Hoa Cái Đường`** (Est. **1060**, r14 `Thiên Tuyền Nguyên`, *Chính*, `tho`/`kim`, vassal of `Thiên Xu`) — Mistress **La Tử Vi** (`F`, TC). Mineral alchemy from badland cinnabar and sulphur; public cautionary tale: founder **Úy Đan Dương** (`M`, alive, KĐ) was blinded and co-founder **Tôn Luyện Hà** (`F`, 1000–1141) killed by an unstable cinnabar pill in **1141**.
6. **`Yên Quang Các`** (Est. **1065**, r13 `Ngư Ca Xuyên`, *Chính*, `moc`/`tho`, vassal of `Lạc Hà`, array **`Trường Minh Lô`**) — Head **Tào Mộ Tử** (`M`, TC). Founded by **Vi Ngưng Yên** (`F`, 940–1150) & co-founder **Diêm Tử Tô** (`M`, alive, KĐ); brews pills strictly from steppe herbs harvested in the dusk glow; moved to the wild mulberry wood in 1187.

#### B. Spirit Herb Gardens, Farming & Beast Sanctuaries (`linh_thuc_su` & Tamers)
7. **`Hàm Nguyệt Trang`** (Est. **410**, r01 `Lãnh Nguyệt Lâm`, *Chính*, `thuy`, vassal of `Tùng Đào`, array **`Trầm Bích Trận`**) — Mistress **Kiều Nguyệt Châu** (`F`, KĐ). Moon-pool aquaculture: spirit fish, cold-water lotuses, and lake pearls of `Hạo Nguyệt Hồ`.
8. **`Cốc Vũ Quán`** (Est. **610**, r19 `Kinh Trập Sơn`, *Trung*, `moc`, vassal of `Thính Vũ`) — Abbess **Dương Hảo Vũ** (`F`, KĐ). Daoist rain-calling rites, spirit-rice terraces, and `Lôi Trúc Lâm` thunder-bamboo care.
9. **`Cửu Cao Phái`** (Est. **700**, r06 `Dao Quang Lĩnh`, *Chính*, `phong`/`moc`, vassal of `Thiên Xu`) — Head **Ung Hạc Minh** (`F`, KĐ). Premier northern **beast sanctuary**: crane riders, spirit-beast whistles, and wind-marsh pastures.
10. **`Mục Vân Trang`** (Est. **740**, r11 `Trường Thiên Nguyên`, *Trung*, `the_tu`, vassal of `Lạc Hà`) — Head **Khấu Mục Vân** (`M`, KĐ). Open-plain **spirit horse & herd-beast breeders**; lost their best war-horses at `Chiết Kích Nguyên` (803).
11. **`Trúc Thực Viên`** (Est. **760**, r16 `Thê Ngô Lĩnh`, *Chính*, `moc`/`thuy`, vassal of `Phượng Minh`) — Head **Ninh Trúc Thực** (`M`, KĐ). **Spirit farming**: bamboo-seed grain (*trúc thực*) and high-grade spirit-beast feed.
12. **`Hộ Lâm Đường`** (Est. **910**, r03 `Thanh Loan Lĩnh`, *Chính*, `moc`/`thuy`, vassal of `Thúy Vi`) — Founder/Head **Lục Thanh Sam** (`M`, KĐ). Forest wardens, mountain herb pickers, and spirit-wood charcoal suppliers for `Thúy Vi`'s furnaces.
13. **`Bách Vũ Các`** (Est. **1110**, r16 `Thê Ngô Lĩnh`, *Chính*, `moc`/`hoa`, vassal of `Phượng Minh`) — Head **Tạ Thanh Loan** (`F`, TC). **Spirit-bird aviaries**, messenger birds, and shed-plume feather fans.

#### C. Cave-Abode Formations, Ward Arrays & Talismans (`tran_su` & Scribes)
14. **`Củng Tinh Quán`** (Est. **150**, r14 `Thiên Tuyền Nguyên`, *Trung*, `tho`/`kim`, vassal of `Thiên Xu`) — Head **Thẩm Bắc Thần** (`M`, NA, keeps armillary `Tuyền Cơ Nghi`). Star-alignment formations & divination; absorbed blind `Khuy Thiên Các` (last head **Úc Tri Vi**, `M`, 300–690) in **650**.
15. **`Thiên Bảo Trai`** (Est. **350**, r12 `Thu Thủy Loan`, *Trung*, `kim`/`tho`, vassal of `Lạc Hà`) — Mistress **Phan Vật Hoa** (`F`, NA); First Refiner **Khang Thiên Chùy** (`M`, KĐ). Continent's foremost **artifact refining house, vault, and seasonal treasure auction**; washes wares in `Khê Thanh` brooks.
16. **`Vọng Triều Đường`** (Est. **790**, r17 `Triêu Dương Nguyên`, *Chính*, `tran_su`, vassal of `Phượng Minh`) — Head **Ôn Thủ Đăng** (`M`, KĐ). Coastal watch-lamps and storm-breaking sea-ward formations.
17. **`Nhạn Trận Môn`** (Est. **806**, r11 `Trường Thiên Nguyên`, *Chính*, `tran_su`, vassal of `Lạc Hà`) — Head **Mục Hàn Nhạn** (`M`, KĐ); founded by levy captain **Thạch Liệt Hàng** (`M`, 760–1040). Disciplined squad & protective formations.
18. **`Nam Phố Đường`** (Est. **880**, r13 `Ngư Ca Xuyên`, *Chính*, `moc`/`thuy`, vassal of `Lạc Hà`) — Mistress **Châu Phi Vân** (`F`, KĐ). Premier western **talisman ink & paper scribes** (dawn-cloud & dusk-rain styles).
19. **`Họa Tinh Đường`** (Est. **910**, r06 `Dao Quang Lĩnh`, *Chính*, `moc`/`thuy`, vassal of `Thiên Xu`) — Mistress **Kỷ Ngân Chúc** (`F`, KĐ). Dipper-pattern talismans brushed in `Mặc Yên` pine soot.
20. **`Vũ Linh Đường`** (Est. **930**, r18 `Tiêu Vũ Lâm`, *Trung*, `moc`/`hoa`, vassal of `Thính Vũ`) — Mistress **Ân Thanh Linh** (`F`, KĐ). Bronze rain-bell **warning arrays** and perimeter chime-wards.
21. **`Vụ Ẩn Môn`** (Est. **1050**, r02 `Tuyết Hỏa Giác`, *Trung*, `moc`/`thuy`, vassal of `Thúy Vi`) — Head **Bàng Yên Tỏa** (`M`, TC). **Mist formations and concealment arrays** shrouding mountain roads and cave abodes.
22. **`Sương Tùng Các`** (Est. **1060**, r01 `Lãnh Nguyệt Lâm`, *Chính*, `moc`/`thuy`, vassal of `Tùng Đào`) — Head **Văn Hàn Đăng** (`M`, TC); founded by **Chiêm Thư Sương** (`F`, 960–1170). Pine-resin talisman paper and frost-lake ward lanterns.

#### D. Forging, Ore Assay, Sound, Soul & Daoist Retreats
23. **`Thối Tinh Môn`** (Est. **330**, r15 `Ngọc Hành Sơn`, *Trung*, `kim`, vassal of `Thiên Xu`) — Head **Cát Lưu Quang** (`M`, KĐ). High-mountain star-iron forging and snow-melt quenching pools.
24. **`Vân Khởi Quán`** (Est. **540**, r03 `Thanh Loan Lĩnh`, *Chính*, `phap_tu`, vassal of `Thúy Vi`) — Abbot **Tống Tọa Vân** (`M`, NA). **Daoist** mountain abbey (*quán*, NEVER Buddhist!), quiet meditation & heart-stilling retreats.
25. **`Vạn Hác Viện`** (Est. **620**, r04 `Thâm Tùng Hải`, *Chính*, `phap_tu`, vassal of `Tùng Đào`) — Head **Hà Thính Tùng** (`M`, KĐ). Pine-ravine zither (*cầm*) acoustics & spirit-soothing resonances.
26. **`Minh Loan Các`** (Est. **960**, r12 `Thu Thủy Loan`, *Trung*, `kim`/`tho`, vassal of `Lạc Hà`, array **`Bách Chung Diêm`**) — Head **Yến Bội Ngọc** (`F`, KĐ). Bronze ward-bell casting; moved foundry up `Tằng Loan Phong` in 1188.
27. **`Thu Phần Các`** (Est. **960**, r19 `Kinh Trập Sơn`, ***Ma***, `phap_tu`, vassal of `Thính Vũ`) — Founder/Head **Lý Hận Bích** (`F`, KĐ). Soul-tempering arts, tribulation-bamboo (`Kiếp Trúc Lâm`) flutes, and grave-mound wards around `Lôi Trạch Thành`.
28. **`Chân Kim Các`** (Est. **980**, r15 `Ngọc Hành Sơn`, *Trung*, `kiem_tu`, vassal of `Thiên Xu`) — Head **Tưởng Bách Luyện** (`M`, KĐ). Spirit-ore assaying, crucible smelting, and refining hallmarks.
29. **`Phần Vũ Đường`** (Est. **1020**, r20 `Đan Huyệt Châu`, *Trung*, `hoa`/`tho`, vassal of `Phượng Minh`) — Head **Hùng Phần Vũ** (`M`, KĐ). Volcanic-vent body tempering (`Chúc Dung Khẩu`).
30. **`Chức Hà Các`** (Est. **1150**, r20 `Đan Huyệt Châu`, *Trung*, `moc`/`hoa`, vassal of `Phượng Minh`) — Head **Thân Vân Cẩm** (`F`, TC). Fire-silk weaving for heat-proof robes and banners.

### 2.3 All 11 Fallen Sects (Salvage, Ancient Recipes & Treasure Provenance)

1. **`Cửu Thiều Cung`** (**70 → 340**, last head **Lạc Thiều Âm** `F`, NA): Oldest sect; destroyed by Thiên Xu in the *War of the Nine Shao*; `Vân Môn Thành` ruin.
2. **`Hồ Thiên Phái`** (**210 → 425**, r07): Buried under lava & ash when `Chúc Long Sơn` erupted (source of volcanic-glacier salvage tales).
3. **`Khải Lôi Môn`** (**160 → 480**, last head **Hầu Xuân Lôi** `M`, NA): Struck down by founder's own thunder tribulation (`Lôi Trạch Thành` ruin; thunder-vein lore).
4. **`Hàn Giang Môn`** (**300 → 498**, r09): Conquered by Băng Tâm in the *War of the Frost Coast* (`Hàn Sương Châu`).
5. **`Không Sơn Viện`** (**180 → 500**, r03): Ended peacefully with no heir; gifted its hills and `Bạch Vân Phất Trần` to Thúy Vi's founder (*Gift of the Empty Mountain*).
6. **`Xích Thành Môn`** (**250 → 590**, r20): Destroyed by Phượng Minh under Thiên Xu's writ (*War of the Vermilion Caves*); fire-vent ruins still yield charred clay crucibles.
7. **`Lạc Anh Phái`** (**230 → 610**, last head **Khương Vọng Nguyệt** `F`, KĐ): Split in inheritance quarrel; bay & blossom woods fought over in *War of the Petal Shore* (612–620).
8. **`Cô Phàm Các`** (**400 → 705**, last head **Mã Viễn Ảnh** `M`, KĐ): Whole sect and fleet lost at sea in a storm (`Bích Không Cảng` ruin).
9. **`Thôn Hải Môn`** (**640 → 781**): *Ma đạo* sea pirates purged by Thiên Xu, Phượng Minh & Lạc Hà fleets (*The Pirate Purge*).
10. **`Phá Quân Môn`** (**720 → 874**, r06): Rebellious Thiên Xu vassal crushed at `Dao Quang Lĩnh`.
11. **`Kim Cốc Viên`** (**760 → 1003**): Merchant-cultivator garden destroyed by a market crash and great fire (`Kim Cốc Thành` ruin — famed for lost luxury elixirs & jade curios).

### 2.4 Notable Independent Alchemists, Healers, Markets & Secret Domains (Public Lore Only)

- **Cao Đan Hà** (`F`, **420–920**, *Nguyên Anh*, deceased): The most famous alchemist of her age; left a sealed cave abode in the southern mountains (public legend of her `Tử Yên Lô` cauldron — NEVER reveal slot `A-2` coordinates!).
- **Giả Hồi Xuân** (`F`, born 1020, alive, *Kết Đan*): Independent healer of **`Hạnh Hoa Thị`** (r19), famed for purging pill toxicity (*đan độc*) and stubborn meridians that three sect infirmaries turn away.
- **Lạc Đan Thanh** (`M`, born 900, alive, *Kết Đan*): Sharp-tongued pill-seller of **`Vật Hoa Thị`** (r12), pigment-grinder's son.
- **Mạc Quy Khư** (`M`, born -240, alive, *Hóa Thần*): Oldest living hermit on `Dục Nhật Đảo` (r20) near `Phù Tang Cảnh`; publicly known to have survived a *Hóa Thần* tribulation in Year 260 and to answer one question a year.
- **Public Markets:** `Vật Hoa Thị` (r12, pills/relics), `Hạnh Hoa Thị` (r19, healers/herbs), `Tống Khách Thị` (r09, northern frost furs/herbs), `Thiên Quyền Thị` (r14, assay scales), `Lam Yên Thị` (r03, mountain herbs/charcoal), `Tùng Hạ Thị` (r04, pine-forest trade), `Đào Sa Thị` (r05, river herbs), `Thiều Âm Thị` (r16, southern ridges), `Tương Phùng Thị` (r10, island port).
- **Public Mythic Sites (Legends Only):** The 3 Secret Domains (`Phù Tang Cảnh` in r20 hot valley, `Đào Nguyên Cảnh` in r02 petal stream, `Thiết Mã Cảnh` in r14 frozen-river dream) and 3 Deep Caves (`Cửu U Động` r15, `Tàng Trập Động` r19, `Huyền Minh Động` r09) may be cited as **public folklore / rare treasure origin rumours** without revealing exact tiles or hidden-slot mechanics.

### 2.5 Verified Gender & Date Quick-Check Table (Zero Gender Errors!)

| Figure | Sex | Status (Y1200) | Dates | Realm | Public Role |
|---|---|---|---|---|---|
| **Chung Hoài Cực** | **M** | Dead | 40–760 | NA | Founder, Thiên Xu Tông (120) |
| **Kỳ Tùng Ẩn** | **M** | Dead | 70–690 | NA | Founder, Tùng Đào Cung (200) |
| **Nhan Cô Vụ** | **M** | Dead | 150–940 | NA | Founder, Lạc Hà Tông (290) *(TRAP: `M`, NOT `F`!)* |
| **Nhan Tề Phi** | **F** | Dead | 420–803 | NA | Daughter of Nhan Cô Vụ; War Elder, fell at Chiết Kích Nguyên |
| **Phó Tiêu Tương** | **F** | Dead | 240–880 | NA | Founder, Thính Vũ Lâu (380) |
| **Tần Ngưng Sương** | **F** | Dead | 300–1010 | NA | Founder, Băng Tâm Các (440) |
| **Ngô Thê Đồng** | **M** | Dead | 330–1100 | NA | Founder, Phượng Minh Cung (480) |
| **Phùng Yên Hà** | **F** | Dead | 360–1000 | NA | Founder, Thúy Vi Tông (500) |
| **Âu Dương Thanh Lô** | **M** | Dead | 470–932 | KĐ | First Furnace Master of Thúy Vi; Dao partner of Phùng Yên Hà |
| **Úy Thanh Diễm** | **M** | Alive | b. 880 | NA | Current Master of Thúy Vi Furnace Hall (`Thanh Lô`) |
| **Cao Đan Hà** | **F** | Dead | 420–920 | NA | Legendary alchemist of the southern mountains |
| **Giả Hồi Xuân** | **F** | Alive | b. 1020 | KĐ | Independent healer of Hạnh Hoa Thị |
| **Viên Chước** | **M** | Alive | b. 1010 | KĐ | Guest Fire-root alchemist of Băng Tâm Các |
| **Phan Vật Hoa** | **F** | Alive | b. 600 | NA | Mistress of Thiên Bảo Trai (since 1050) |
| **Khang Thiên Chùy** | **M** | Alive | b. 960 | KĐ | First Refiner of Thiên Bảo Trai (Xích Kim furnace) |
| **Thẩm Bắc Thần** | **M** | Alive | b. 480 | NA | Head of Củng Tinh Quán (since 560) |
| **Tống Tọa Vân** | **M** | Alive | b. 420 | NA | Daoist Abbot/Founder of Vân Khởi Quán (540) |
| **Thôi Khinh Hồng** | **F** | Alive | b. 80 | HT | Grand Elder of Tùng Đào Cung (retired at Thính Đào Nhãn) |
| **Sở Ngọc Hồ** / **Tô Vãn Chiếu** / **Hoa Triêu Dương** | **F** | Alive | b. 810 / 890 / 950 | NA | Current Heads of Băng Tâm / Lạc Hà / Phượng Minh |
| **Doãn Ngọc Hành** / **Đàm Tùng Lại** / **Mạnh Dạ Vũ** / **Ngu Lam Sơn** | **M** | Alive | b. 760 / 520 / 700 / 640 | NA | Current Heads of Thiên Xu / Tùng Đào / Thính Vũ / Thúy Vi |
| **Nghiêm Linh Chi** / **Mai Lễ Tuyền** / **Nghê Hồng Đậu** / **La Tử Vi** / **Vi Ngưng Yên** | **F** | Alive (except Vi: 940–1150) | — | KĐ / TC | Mistresses/Founders of Thải Chi / Lễ Tuyền / Hồng Đậu / Hoa Cái / Yên Quang |
| **Đồng Hồng Lô** / **Úy Đan Dương** / **Tào Mộ Tử** / **Diêm Tử Tô** / **Lục Thanh Sam** / **Ninh Trúc Thực** | **M** | Alive | — | KĐ / TC | Heads/Elders of Hồng Lô / Hoa Cái / Yên Quang / Hộ Lâm / Trúc Thực |
| **Dương Hảo Vũ** / **Tạ Thanh Loan** / **Ung Hạc Minh** / **Kiều Nguyệt Châu** / **Châu Phi Vân** / **Kỷ Ngân Chúc** / **Ân Thanh Linh** / **Yến Bội Ngọc** / **Lý Hận Bích** / **Thân Vân Cẩm** | **F** | Alive | — | KĐ / TC | Heads of Cốc Vũ / Bách Vũ / Cửu Cao / Hàm Nguyệt / Nam Phố / Họa Tinh / Vũ Linh / Minh Loan / Thu Phần / Chức Hà |
| **Khấu Mục Vân** / **Bàng Yên Tỏa** / **Văn Hàn Đăng** / **Ôn Thủ Đăng** / **Mục Hàn Nhạn** / **Cát Lưu Quang** / **Tưởng Bách Luyện** / **Hà Thính Tùng** / **Hùng Phần Vũ** | **M** | Alive | — | KĐ / TC | Heads of Mục Vân / Vụ Ẩn / Sương Tùng / Vọng Triều / Nhạn Trận / Thối Tinh / Chân Kim / Vạn Hác / Phần Vũ |

---

## 3. Hard Canon Guardrails (Auto-VETO Rules)

### 3.1 Verified Canon Spellings & Glossary Traps (Zero Exceptions)

| Canonical Form (VI & EN) | Forbidden / Auto-VETO Form | Canon Rule |
|---|---|---|
| **`Phượng Minh Cung`** | ~~Phượng Minh Tông~~, ~~Phượng Minh Palace~~ | Always *Cung*. |
| **`Hàn Tân`** / **`Hàn Tân Thành`** | ~~Lãnh Độ~~ | Cold Ford port contested by Tùng Đào & Thúy Vi. |
| **`Thanh Lô`** (`Âu Dương Thanh Lô`) | ~~Lục Lô~~ | Thúy Vi's Green Furnace. |
| **`Vân Khởi Quán`** / **`Cốc Vũ Quán`** / **`Củng Tinh Quán`** | ~~chùa / thiền / sư / monastery / Buddhist~~ | **Daoist** abbeys (*quán*). Zero Buddhist terminology. |
| **`Kết Đan`** / **`Core Formation`** | ~~Kim Đan~~ (C2), bare HV in EN | Realm 2 (`Luyện Khí` / `Trúc Cơ` / `Kết Đan` / `Nguyên Anh` / `Hóa Thần`). Note: existing `items_herbs.json` `kim_tuy_qua` EN desc has old `"golden core"` — do NOT repeat that in new entries! |
| **`Đạo Nguyên`** / **`Dao Source`** | ~~Đan Điền~~, ~~Dao Origin~~ (C4) | Cultivator's core reservoir. |
| **`Bí Cảnh`** / **`Secret Domain`** | ~~secret realm~~ (C5) | Hidden exploration pockets. |
| **`Luyện Bảo`** / **`Luyện Chế`** / **`Khí Đạo`** | ~~luyện khí~~ for forging/refining (C1) | `Luyện Khí` is strictly Realm 0 (*Qi Refining*). Say `lò luyện bảo`, `thợ luyện bảo`, `khí đạo`. |
| **`nội truyền`** / **`đích truyền`** / **`bí truyền`** | Bare ~~chân truyền~~ (C8) | Flagged by `lint_glossary.py` in JSON overlays. |
| **`chương`** / **`thiên`** / **`tầng công pháp`** / **`tầng trận`** | Ambiguous bare `tầng` next to `công pháp` (C6) | Use unambiguous classifiers. |
| **`linh thạch`** / **`spirit stones`** | ~~silver~~, ~~taels~~, ~~lạng bạc~~, ~~gold coins~~ | Standard cultivator currency. |

### 3.2 Forbidden Secret-Spoiler Blacklist (Zero Tolerance)

Act X herbs, pills, formations, and heavenly treasures are visible in public codices, markets, and tooltips. **NEVER** reference, hint at, or leak ANY of the following secret-tier facts from `world_history.json`:

1. **Craft-Sect Hidden Plots (CRITICAL FOR ACT X):**
   - **`Thối Tinh Môn` (`N-thoi_tinh-04`, `N-thoi_tinh-01b`):** NEVER reveal that the true star-iron seam at `Thiên Ngoại Khoáng` ran dry in 790 and the sect secretly forges ordinary mountain iron while calling it star iron.
   - **`Lễ Tuyền Phái` (`N-le_tuyen-04`):** NEVER reveal that since 1141 porters secretly cart Dawn Hall lake water in sealed tincture barrels to refill the fading sweet spring.
   - **`Thải Chi Cốc` (`N-thai_chi-04`):** NEVER reveal that Nghiêm Linh Chi secretly treated wounded Lạc Hà raiders by lamplight in 1174.
   - **`Thiên Bảo Trai` (`N-thien_bao-03`, `N-thien_bao-04`):** NEVER reveal Lạc Hà's pledged Lone Duck Ring surety, the auction steward's 1180 leak, or Khang Thiên Chùy cutting a secret second key in 1190.
   - **`Sương Tùng Các` (`N-suong_tung-02`):** NEVER reveal Chiêm Thư Sương secretly copying and boxing Tùng Đào's unwritten song-wards in 1135.
   - **`Nam Phố Đường` (`N-nam_pho-04`, `N-loose_south-05`):** NEVER reveal unsigned ward talismans floated down to Lãng Đào's ferries or Lạc Hà's secret night-crates.
   - **`Cốc Vũ Quán` (`N-coc_vu-03`):** NEVER reveal the 1010 secret paid rain-calling at `Thu Trì` to open the Night Rain Market.
   - **`Thu Phần Các` (`N-thu_phan-04`):** NEVER reveal Cơ Ký Âm discovering that `Lôi Trạch` graves chant `Khải Lôi`'s tribulation canon or Lý Hận Bích sealing his copybooks.
   - **`Bách Vũ Các` (`N-bach_vu-04`):** NEVER reveal red-crested writ-bird eggs smuggled from Phượng Minh's Wutong Court aviary in 1196.
   - **`Chức Hà Các` (`N-chuc_ha-03`):** NEVER reveal Tang Tục Lạc secretly reeling fire-silk at `Chúc Dung Khẩu` in 1199.
   - **`Phần Vũ Đường` (`N-phan_vu-02`):** NEVER reveal Ngô Thê Đồng secretly handing `Xích Thành Môn`'s body chapters from the Hall of Spoils to Hùng Phần Vũ in 1020.
   - **`Củng Tinh Quán` (`N-cung_tinh-03`):** NEVER reveal the 1188 Pole Star extinction omen seen in `Tinh Lạc Hồ` or Thẩm Bắc Thần's mirror.
   - **`Vạn Hác Viện` (`N-van_hac-03`):** NEVER reveal Tùng Đào's unwritten canon hidden inside Vạn Hác's zither score.
2. **Great-Sect, Hermit & Legendary Item Secrets (Carried Forward from Act IX):**
   - NEVER reveal **`Tiêu Thiều Quản`** (`C097`/`C182`) is forbidden `Cửu Thiều` contraband hidden from Thiên Xu.
   - NEVER reveal **`Mạc Quy Khư`** (`N-hermits_sages-01`, `N-hermits_sages-10`) burned his spiritual root in `Phù Tang Cảnh`, drank his Year 260 tribulation bolts into `Quy Khư Bình`, or failed to wake in 1198.
   - NEVER reveal **`Băng Tâm Các`**'s `Ngọc Hồ Trận` nodes are warming/weakening.
   - NEVER reveal **`Thiên Xu Tông`**'s unguarded `Tinh Tủy Mạch` (803–806), Từ Nhật Minh's Eclipse Mirror (1188), Đỗ Tinh Hà's `Chiết Kích Nguyên` order, or Ngụy Thiết Luật's filed test-weight (1199).
   - NEVER reveal **`Tùng Đào Cung`**'s weakened Coiled Root pills (Đàm Thanh Giang) or Kỳ Tùng Ẩn's 508 cracked core.
   - NEVER reveal **`Thính Vũ Lâu`**'s Mạnh Lưu Ly parentage, `Đan Sơn` rear-guard sacrifice, Văn Hải Khô's draining, or Lệ Tiêu Hồn's hair-lamp.
   - NEVER reveal **`Đoạn Thương Hải`**'s suspicion of Mạc Quy Khư, **`Tạ` clan**'s forged letters to Vương clan, or exact candidate tiles/slot codes (`A-1..A-6`, `V-1..V-4`, `R-1..R-3`) of hidden abodes/ruins.
   - **Rule of Thumb:** Whenever a figure has `has_secret: true`, anchor lore strictly in **publicly known craft, tools, climate, or open chronicle events**.

### 3.3 Zero ID Collisions Map (`1,660` Occupied IDs Across 9 Registries)

New Act X IDs use `snake_case` Hán-Việt compounds matching each target file's existing style. **NO new ID may collide with ANY ID in ANY of the 9 live registries below:**

1. **`items_herbs.json` (`11` existing — MUST NOT duplicate):**
   `anh_tam_lien`, `bang_tam_thao`, `hoa_linh_chi`, `hoa_than_qua`, `hoang_tinh_sam`, `kim_tuy_qua`, `ngung_khi_thao`, `thanh_tam_lien`, `thiet_tuyen_thao`, `van_nien_moc_linh`, `xich_huyet_dang`.
2. **`items_recipes.json` (`12` existing — MUST NOT duplicate):**
   `dien_tho_dan`, `hoa_anh_dan`, `hoa_than_dan`, `hoang_long_dan`, `hoi_xuan_dan`, `huyet_khi_dan`, `ngung_nguyen_dan`, `tay_tuy_dan`, `thanh_doc_dan`, `tinh_tam_dan`, `truc_co_dan`, `tu_khi_dan`.
3. **`crafting_formations.json` (`3` existing — MUST NOT duplicate):**
   `ho_son`, `thanh_moc`, `tu_linh`.
4. **`items_treasures.json` (`3` existing — MUST NOT duplicate):**
   `dao_an`, `dao_slip`, `linh_can_qua`.
5. **`crafting_diagrams.json` (`50` combat formation IDs — HIGH COLLISION RISK FOR NEW ABODE FORMATIONS!):**
   `ba_hoa`, `bach_quy`, `bang_phong`, `bat_quai`, `boi_thuy`, `cam_am`, `chu_thien`, `con_bang`, `cuu_cung`, `doc_long`, `hac_sat`, `hoa_long_quyen`, `hoi_xuan`, `hon_don`, `huyet_hai`, `khon_tien_vong`, `kim_chung`, `kim_cuong`, `ky_mon`, `lien_hoa`, `lo_luyen`, `loi_dinh`, `luan_hoi`, `luc_hop`, `luong_nghi`, `me_hon`, `ngu_hanh`, `nguyet_anh`, `nhat_nguyet`, `pha_quan`, `phong_hoa_luan`, `phong_loi`, `quy_giap`, `song_long`, `tam_tai`, `thai_cuc_vo_cuc`, `thanh_phong_kiem`, `thap_phuong`, `that_tinh`, `thien_la`, `tho_bich`, `thuy_liem`, `tinh_ha`, `truong_xa`, `tu_mon`, `tu_thien_kiem`, `tu_tuong`, `van_kiem`, `van_thu`, `van_tuong`.
   - *Watch out:* Notice **`lo_luyen`**, **`van_thu`**, **`ngu_hanh`**, **`hoi_xuan`**, **`me_hon`**, **`hon_don`**, **`lien_hoa`**, **`tinh_ha`**, **`bat_quai`**, **`tam_tai`** are ALREADY TAKEN by combat diagrams! Use distinct compound IDs for abode formations (e.g., `dia_hoa_lo`, `linh_cham_dai`, `thanh_mac_dan`, `tinh_tam_tran`, `thanh_tuyen_tran`, `an_vu_tran`, `ngu_thu_vien`, `dan_dinh_tran`, `ngu_hanh_dinh`).
6. **`crafting_talismans.json` (`12` existing — WATCH OUT FOR OVERLAPPING ROOTS):**
   `an_than`, `canh_kim_phu`, `doc_sat_phu`, `hoa_cau`, `huyen_thuan_phu`, `kim_cuong`, `liet_hoa_phu`, `pha_canh`, `suc_dia`, `than_hanh`, `thanh_tam`, `thiet_cot_phu`.
   - *Watch out:* Do not use bare `thanh_tam` or `an_than` for abode arrays or treasures!
7. **Other Live Registries (`1,569` IDs — checked automatically by `check_act10_craft.py`):**
   - `items_named.json` (`666` kebab-case IDs, e.g., `tx-*`, `td-*`, `blade-*`)
   - `items_cong_phap.json` (`269` kebab-case & snake_case IDs, e.g., `am_anh_bi_thuat`)
   - `combat_library.json` (`634` kebab-case IDs)

---

## 4. Wave 2 Canon Audit Gate (`@a10-lore-advisor` Checklist)

Every entry across all 4 Wave 1 packs (`pack_act10_herbs.json`, `pack_act10_pills.json`, `pack_act10_formations.json`, `pack_act10_treasures.json`) MUST pass all 6 checks before `@a10-lore-advisor` signs **APPROVED**:

1. **Ecological Consistency (Herbs):** Every herb's named habitat/region in `lore` matches its `element`/`elements`, `rarity` (`D_need`), and `(temp_ideal, rain_ideal)` Formula G fit on `world_continent.json` (`>= 3` regions with `fit >= 0.60`, and every variant herb lists a paired base element).
2. **Exact Canon Geography & Sects:** Zero invented Great Sects, zero misspelled regions (`Hàn Tân`, `Phượng Minh Cung`, `Thanh Lô`), Daoist *quán* never depicted as Buddhist, and craft lineage matches Section 2.
3. **Dates & Living/Dead Cast Accuracy:** Every named historical figure's **gender (`M`/`F`)**, **birth/death dates**, **realm**, and **alive status in Year 1200** matches Section 2.5 verbatim. No invented Nascent Soul ancestors or fake wars.
4. **Zero Secret-Spoiler Violations:** Zero leakage of any item in Section 3.2 (neither craft-sect secrets nor Great-Sect/legendary secrets nor hidden-slot coordinates).
5. **Zero Cross-Registry ID Collisions:** Zero collisions against all 1,660 existing IDs across the 9 registries (especially the 50 `crafting_diagrams.json` and 12 `crafting_talismans.json` IDs).
6. **Glossary & Tone Alignment:** Zero C1–C10 glossary traps (`Kim Đan`, `Đan Điền`, `luyện khí` for crafting, bare `chân truyền`, silver/coins, `secret realm`), grounded *Phàm Nhân Tu Tiên* register matching Act IX.
