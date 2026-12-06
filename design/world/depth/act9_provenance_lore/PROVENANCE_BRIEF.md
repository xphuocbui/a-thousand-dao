# Act IX: Artifacts, Canons & Arts Provenance Lore — Canon & Provenance Brief (`PROVENANCE_BRIEF.md`)

- **Authority:** `@a9-lore-advisor` (canon grounding, provenance mapping, anti-contradiction & anti-spoiler gate)
- **Machine-Readable Index:** `design/world/depth/act9_provenance_lore/PROVENANCE_INDEX.json` (`1,569` verified IDs: `666` `items_named` + `269` `items_cong_phap` + `634` `combat_library`; `100` exact pilot IDs; `0` missing; `0` duplicates; `0` split item sets; `0` split multi-art groups)
- **Pairs With:** `PACK_SCHEMA.md` (`@a9-lore-merger`), `RUBRIC_PROVENANCE.md` (`@a9-critic-craft`), `RUBRIC_PROSE_LORE.md` (`@a9-critic-prose`)
- **Core Aesthetic:** *Phàm Nhân Tu Tiên* — unsentimental, grounded scarcity, chipped lacquer, kiln ash, cold iron, real workshop prices, and long-memoried regional/sect scars. World starts in **Thiên Nguyên Year 1200**.

---

## 1. Shard & Pack Ownership Map (`1,569` IDs, `15` Disjoint Packs)

Every author MUST query `PROVENANCE_INDEX.json` (`shards["@<handle>"].waves` and `entries[domain][id]`) and write ONLY their locked filenames:

| Author | Domain | Pilot (`20` ea) | Batch 1 | Batch 2 | Total | Shard Scope & Cohesion |
|---|---|---|---|---|---|---|
| `@a9-gear-1` | `items_named` | `pack_act9_gear1_pilot.json` | `pack_act9_gear1_b1.json` (`156`) | `pack_act9_gear1_b2.json` (`157`) | **333** | 7 Great Sects + Eclipse (`tx`, `td`, `lh`, `tvl`, `bt`, `tv`, `pm`, `nhat`) + 10 craft/elemental families (`metal`, `fire`, `blade`, `body`, `force`, `earth`, `wood`, `water`, `wind`, `ice`). `0` split sets. |
| `@a9-gear-2` | `items_named` | `pack_act9_gear2_pilot.json` | `pack_act9_gear2_b1.json` (`156`) | `pack_act9_gear2_b2.json` (`157`) | **333** | 42 Minor Sects + 6 Rogue/Clan/Hermit/Demonic/Loose tracks (`mf`, `cl`, `hs`, `ls`, `dm`, `ln`) + 3 craft families (`thunder`, `soul`, `general`). `0` split sets. |
| `@a9-tech` | `items_cong_phap` | `pack_act9_tech_pilot.json` | `pack_act9_tech_b1.json` (`124`) | `pack_act9_tech_b2.json` (`125`) | **269** | All 269 technique templates (`main`/`secret`/`body`, Tiers `0–3`). Never include the 4 `tier.*` L10n records. |
| `@a9-arts-1` | `combat_library` | `pack_act9_arts1_pilot.json` | `pack_act9_arts1_b1.json` (`148`) | `pack_act9_arts1_b2.json` (`149`) | **317** | Metal, Fire, Thunder, Earth, Ice, Dark technique groups + balanced neutral/physical arts across all 5 sources. `0` split multi-art groups. |
| `@a9-arts-2` | `combat_library` | `pack_act9_arts2_pilot.json` | `pack_act9_arts2_b1.json` (`148`) | `pack_act9_arts2_b2.json` (`149`) | **317** | Wood, Water, Wind, and remaining neutral/physical technique groups across all 5 sources. `0` split multi-art groups. |

---

## 2. Verified Canon Spellings & Anti-Error Table (Zero Exceptions)

Every single item below is a verified Act VIII / Glossary trap. Violations are automatic **VETO**s:

| Canonical Form (VI & EN) | Forbidden / Wrong Form | Canon Fact |
|---|---|---|
| **`Phượng Minh Cung`** | ~~Phượng Minh Tông~~, ~~Phượng Minh Palace~~ | Great Sect (Fire/Wood, founded Year 480 by Ngô Thê Đồng). Always *Cung*. |
| **`Hàn Tân`** / **`Hàn Tân Thành`** | ~~Lãnh Độ~~ | The Cold Ford coast contested by Tùng Đào & Thúy Vi (668 & 901–905). |
| **`Thanh Lô`** (`Âu Dương Thanh Lô`) | ~~Lục Lô~~ | Thúy Vi Tông's Green Furnace & First Furnace Master (founder's Dao partner). |
| **`Vân Khởi Quán`** | ~~chùa/thiền/sư/monastery/Buddhist~~ | **Daoist** abbey (*quán*, founded 540, head Tống Tọa Vân). Never Buddhist imagery. |
| **`Nhan Cô Vụ`** vs **`Nhan Tề Phi`** | Conflating founder & daughter | **Nhan Cô Vụ** (150–940) founded Lạc Hà Tông in **290** and laid the miasma array in **802**. Her daughter **Nhan Tề Phi** (420–803) was War Elder, carried `Thanh Sương`, and fell at Chiết Kích Nguyên in **803**. |
| **`Kết Đan`** / **`Core Formation`** | ~~Kim Đan~~ (C2), bare HV in EN | Realm 2. EN realms: `Qi Refining`, `Foundation Establishment`, `Core Formation`, `Nascent Soul`, `Deity Transformation`. |
| **`Đạo Nguyên`** / **`Dao Source`** | ~~Đan Điền~~, ~~Dao Origin~~ (C4) | Cultivator's core reservoir / Đạo Đồ root. |
| **`Bí Cảnh`** / **`Secret Domain`** | ~~secret realm~~ (C5) | Hidden exploration pockets (`Phù Tang Cảnh`, `Đào Nguyên Cảnh`). |
| **`Luyện Bảo`** / **`Luyện Chế`** / **`Khí Đạo`** | ~~luyện khí~~ for crafting (C1) | `Luyện Khí` is strictly Realm 0 (*Qi Refining*). Say `chợ luyện bảo`, `thợ luyện bảo`, `lò luyện bảo` (never `chợ luyện khí` or `luyện khí sư`). |
| **`nội truyền`** / **`đích truyền`** / **`bí truyền`** | Bare ~~chân truyền~~ (C8) | Tier-2 JSON overlays lack `.po` `msgctxt`, so `lint_glossary.py` flags bare `chân truyền`. |
| **`tầng công pháp`** / **`chương`** / **`thiên`** | Ambiguous bare `tầng` next to `công pháp` (C6) | Use `chương`/`thiên`/`đoạn`/`tầng công pháp` (`chapter`/`stanza`/`technique layer`). |
| **`linh thạch`** / **`spirit stones`** | ~~silver~~, ~~taels~~, ~~lạng bạc~~, ~~coins~~ | Standard cultivator currency. |

---

## 3. Provenance Guide: The 7 Great Sects (Year 1200)

Ground Great Sect gear (`a9-gear-1`), canons (`a9-tech`), and arts (`a9-arts-1`/`2`) in each sect's actual material craft and institutional mood:

1. **`Thiên Xu Tông` (`tx`, `nhat`)** — Founded **120** | Alignment: *Trung* | Elements: **Metal, Earth** | Specialty: **Formation Masters (*Trận Sư*)** | Seat: `Bắc Thần Điện` (Thiên Tuyền Nguyên, r14) | Head: **Doãn Ngọc Hành**.
   - *Craft & Mood:* Enforcement of the **510 North Star Compact**, iron tallies, war writs, brass assay weights, star-charts, archive robes, border steles, disciplined garrison metalwork (`Tinh Hán Thành`, `Thái Nhất Phong`, `Thạch Quyền Phong`, `Bạch Ngân` mint).
2. **`Tùng Đào Cung` (`td`)** — Founded **200** | Alignment: *Chính* | Elements: **Wood, Water** | Specialty: **Spellcasters (*Pháp Tu*)** | Seat: `Thâm Tùng Hải` (r4) | Head: **Đàm Tùng Lại** (Grand Elder: **Thôi Khinh Hồng**, *Hóa Thần*).
   - *Craft & Mood:* Pine-resin lacquer, weathered timber, river barges and flood dikes (`Cửu Khúc Xuyên`, `Đào Thanh Thành`), chain-forged river defenses (`Thiết Tỏa Quan`), listening-pine acoustics, quiet factional tension (`Coiled Root Hall` vs river wardens).
3. **`Lạc Hà Tông` (`lh`)** — Founded **290** by **Nhan Cô Vụ** | Alignment: *Trung* | Elements: **Earth, Wood** | Specialty: **Spellcasters (*Pháp Tu*)** | Seat: `Ngư Ca Xuyên` (r13) | Head: **Tô Vãn Chiếu**.
   - *Craft & Mood:* Dusk-cloud silk, river-boat lanterns, heavy western lacquer, mourning restraint since **803 Chiết Kích Nguyên** (fishers still skip one dusk verse), quiet austerity under the **1179 Thiên Bảo Trai debt**.
4. **`Thính Vũ Lâu` (`tvl`)** — Founded **380** by **Phó Tiêu Tương** on fallen `Khải Lôi Môn`'s ground | Alignment: *Ma* | Elements: **Metal, Fire** (plus Thunder/Blade craft) | Specialty: **Sword Cultivators (*Kiếm Tu*)** | Seat: `Kinh Trập Sơn` (r19) | Head: **Mạnh Dạ Vũ**.
   - *Craft & Mood:* Rain-quenched steel, bamboo umbrellas (`Tương Phi Đảo`), wet-gravel dueling courtyards, sharp-edged glass/amethyst blades, thunder-vein rods (`Kinh Lôi Mạch`), ruthless *Night Rain Edict* pragmatism.
5. **`Băng Tâm Các` (`bt`)** — Founded **440** | Alignment: *Chính* | Elements: **Ice, Water** | Specialty: **Sword Cultivators (*Kiếm Tu*)** | Seat: `Ngọc Hồ Sơn` (r7) | Head: **Sở Ngọc Hồ**.
   - *Craft & Mood:* Cold-forged frost needles, black-backed mirrors, clear ice-jade vessels, strict solstice Frost Tests (`Hàn Sương Châu`), austere Hall of Cold Law licensing frost-coast ruin-diggers, quiet resentment since the rejected **1188 Tinh Tủy Mạch petition**.
6. **`Phượng Minh Cung` (`pm`)** — Founded **480** by **Ngô Thê Đồng** on fallen `Cửu Thiều Cung`'s empty land | Alignment: *Chính* | Elements: **Fire, Wood** | Specialty: **Spellcasters (*Pháp Tu*)** | Seat: `Đan Huyệt Châu` (r20) | Head: **Hoa Triêu Dương**.
   - *Craft & Mood:* Wutong wood (*ngô đồng*), red-feather rite registries, volcanic vent ash (`Chúc Dung Khẩu`), cinnabar braziers (`Đan Sơn Mạch`), gilded chime-tubes, ceremonial poise masking hard border warfare (`Cô Thành` 724, `Đan Sơn` 1150–1158).
7. **`Thúy Vi Tông` (`tv`)** — Founded **500** by **Phùng Yên Hà** (gifted the hills by `Không Sơn Viện`) | Alignment: *Chính* | Elements: **Wood, Earth** | Specialty: **Alchemists (*Đan Sư*)** | Seat: `Thanh Loan Lĩnh` (r3) | Head: **Ngu Lam Sơn**.
   - *Craft & Mood:* Charcoal-clamped robes, cliff-bark shields, pill-ash sieves, mountain herb baskets, the enduring **`Thanh Lô` (Green Furnace)** lit by **Âu Dương Thanh Lô**, quiet debt to `Không Sơn Viện`'s Gift of the Empty Mountain.

---

## 4. Notable Minor Sects, 11 Fallen Sects, Clans & Rogue Markets

### Key Active Minor Sects (`43` total in `world_history.json` — check `sect_anchor` in `PROVENANCE_INDEX.json`)
- **Trade, Assay & Craft:** `Thiên Bảo Trai` (`tb`, founded 350, head Phan Vật Hoa — continent's premier vault, lender, and refiner washing wares in Khê Thanh brooks); `Chân Kim Các` (`ck`, 980 — assay coins, hallmarks, ore scales); `Hồng Lô Cốc` (`hlo`, 650 — volcanic-fire alchemists); `Hoa Cái Đường` (`hc`, 1060 — red-badlands cinnabar refiners); `Minh Loan Các` (`ml`, 960 — bell-founders who moved up Tằng Loan Phong in 1188).
- **Daoist, Star & Formation Houses:** `Củng Tinh Quán` (`ct`, 150, head Thẩm Bắc Thần — armillary star-readers who absorbed blind Khuy Thiên Các in 650); `Vân Khởi Quán` (`vk`, 540, head Tống Tọa Vân — Daoist abbey); `Nam Phố Đường` (`np`, 880 — dawn-cloud & dusk-rain talisman/formation house); `Sương Tùng Các` (`st`, 1060 — birch-bark & resin talismans); `Nhạn Trận Môn` (`nt`, 806 — born from levy captain Thạch Liệt Hàng's 40-man wet-cloth withdrawal out of Chiết Kích Nguyên!).
- **Martial, Fire, Soul & Regional Houses:** `Lê Hoa Am` (`lh` vassal / `le_hoa`, 600 — ice/metal nuns); `Phần Vũ Đường` (`pvd`, 1020, head Hùng Phần Vũ — revived `Xích Thành Môn`'s fire arts in the same vents); `Hồng Đậu Trang` (`hd`, 910, *ma* — red-bean poison/longing alchemists holding `Phi Hồng`); `Thu Phần Các` (`tp`, 960, *ma* — autumn-grave bells, tribulation-bamboo flutes, Yellow Springs craft); `Dạ Quang Môn` (`dq`, 970, *ma* — desert raiders tamed by Băng Tâm in 1121); `Cửu Cao Phái` (`cc`, 700 — crane-riders of the nine marshes); `Vạn Hác Viện` (`vh`, 620 — pine-ravine zither scholars); `Bình Thủy Môn` (`bth`, 520), `Lãng Đào Môn` (`ld`, 790), `Vọng Triều Đường` (`vtd`, 790 — breakwaters & sea jetties), `Trúc Thực Viên` (`ttv`, 760 — bamboo-and-water planters), `Hộ Lâm Đường` (`hlm`, 910), `Thải Chi Cốc` (`tc`, 480 — lingzhi pickers), `Thối Tinh Môn` (`tht`, 330 — star-quenching bladesmiths), `Phất Y Cốc` (`py`, 560 — contract swords).

### All 11 Fallen Sects (Rich Salvage & Historical-Scar Provenance!)
1. **`Cửu Thiều Cung`** (**70 → 340**): Oldest sect; destroyed by Thiên Xu in the *War of the Nine Shao* for mind-bending music arts. `Phượng Minh Cung` rose on its empty land 140 years later (`Vân Môn Thành` ruin).
2. **`Hồ Thiên Phái`** (**210 → 425**): Buried under lava when Chúc Long Sơn erupted (`Phi Tuyết` lost beneath ash).
3. **`Khải Lôi Môn`** (**160 → 480**): Founder Hầu Xuân Lôi struck down by his own tribulation (`Lôi Trạch Thành`, `Nghênh Lôi Trại` abandoned; `Thính Vũ Lâu` rose on its ground).
4. **`Hàn Giang Môn`** (**300 → 498**): Conquered by Băng Tâm in the *War of the Frost Coast* (`Hàn Sương Châu`).
5. **`Không Sơn Viện`** (**180 → 500**): Ended peacefully with no heir; its master gifted the hills and `Bạch Vân Phất Trần` to Thúy Vi's founder (*Gift of the Empty Mountain*).
6. **`Xích Thành Môn`** (**250 → 590**): Turned to burning villages; destroyed by Phượng Minh under Thiên Xu's writ (*War of the Vermilion Caves*). `Phần Vũ Đường` revived its fire arts in 1020.
7. **`Lạc Anh Phái`** (**230 → 610**): Split over twin swords `Phi Hồng` & `Tàn Hồng`; last head vanished; Thính Vũ & Lạc Hà fought the *War of the Petal Shore* (612–620) over its bay and forest.
8. **`Cô Phàm Các`** (**400 → 705**): Whole sect and fleet vanished at sea in a storm (`Bích Không Cảng` ruin).
9. **`Thôn Hải Môn`** (**640 → 781**): *Ma đạo* sea pirates purged by Thiên Xu, Phượng Minh & Lạc Hà fleets (*The Pirate Purge*).
10. **`Phá Quân Môn`** (**720 → 874**): Rebellious Thiên Xu vassal crushed after rising against its neighbors (`Dao Quang Lĩnh` ruin; spear taken by Thiên Xu).
11. **`Kim Cốc Viên`** (**760 → 1003**): Destroyed by a market crash and great fire (`Kim Cốc Thành` ruin; `Lục Châu` lost in the ashes).

### Clans (`cl`) & Rogue Markets (`mf`, `ln`, `ls`, `dm`)
- **7 Canonical Clans:** `Tạ` (Phong Lâm Trấn), `Lục` (Phong Đăng Trấn — paddies & granaries), `Ôn` (Song Kiều Trấn — twin bridges & tolls), `Tiêu` (Hòe Âm Trấn — locust road, dye works & post inn), `Thẩm` (Bạch Sa Trấn), `Lâm` (Lộc Minh Trấn), `Vương` (Đạo Hương Trấn), plus port/silk houses (`Hỗ` ship-house at Yên Ba, `Đới` silk-reelers at Tang Điền).
- **Key Rogue Markets:** `Vật Hoa Thị` (pill/relic stalls), `Thiên Quyền Thị` (Từ counting house, assay scales), `Hạnh Hoa Thị` (apricot-blossom market, healers & soul-pedlars), `Tống Khách Thị` (frontier frost market), `Lam Yên Thị`, `Tùng Hạ Thị`, `Đào Sa Thị`, `Thiều Âm Thị`.

---

## 5. Key Historical Timeline (Thiên Nguyên Calendar; Start = Year 1200)

- **0–119 (*Hoang Kỷ*):** Hermits, wild beasts; `Cửu Thiều Cung` (70) stands alone.
- **120–339 (*Khai Môn Kỷ*):** `Thiên Xu` (120), `Tùng Đào` (200), `Lạc Hà` (**290**, Nhan Cô Vụ) open gates; Year **260**: Mạc Quy Khư survives *Hóa Thần* tribulation (public record); Year **335–340**: *War of the Nine Shao* destroys `Cửu Thiều Cung`.
- **340–509 (*Thất Tọa Kỷ*):** `Thính Vũ` (380), `Băng Tâm` (440), `Phượng Minh` (480), `Thúy Vi` (500) rise; `Hồ Thiên` (425), `Khải Lôi` (480), `Hàn Giang` (498), `Không Sơn` (500) end. **502–509 (*War of the Pivot*):** Tùng Đào & Lạc Hà march on the heart; in **508**, Thiên Xu breaks `Thiết Tỏa Quan` (the thousand-fathom river chain sinks with smith Vưu Liên Hoàn; Thiệu Song Phong dies holding the gates).
- **510–789 (*Bắc Thần Kỷ*):** `Bắc Thần Ấn` stamps the **510 North Star Compact**. **590**: `Xích Thành Môn` falls. **610–620**: `Lạc Anh` splits; *Petal Shore* war. **650**: `Hồng Lô Cốc` founded; blind `Khuy Thiên Các` merges into `Củng Tinh Quán`. **668–672 (*Haze-and-Pine War*):** Tùng Đào seizes `Hàn Tân` without a writ. **700**: Ice swordsman Hoắc Hàn Quang dies in failed tribulation (freezing lightning on Ngọc Hồ Sơn); `Cửu Cao Phái` founded; Mạc Quy Khư settles on `Dục Nhật Đảo`; `Mặc Huyết Sinh` murders his master Sách Viễn Thư for a blood-ink brush. **722–728 (*Desert Road War*) & 724 (*Cô Thành*):** `Lãnh Hương Các` plum-blossom riders charge Phượng Minh's siege lines and die to a person; a four-year-old boy escapes with a red-ink manual sewn into a dead father's cape. **776–781**: *The Pirate Purge* ends `Thôn Hải Môn`.
- **790–805 (*Chiết Kích Chi Chiến* — War of Broken Halberds):** Lạc Hà & Thính Vũ break the Compact. In **802**, Nhan Cô Vụ quietly lays the buried array beneath the plain. In **803**, the war ends in one day at **`Chiết Kích Nguyên`**: Marshal Quý Trường Kích and ten thousand die, `Vô Định Thành` burns into miasma, `Thanh Sương` falls on the plain, Nhan Tề Phi dies, `Mục Vân Trang` loses its war-horses, and Thạch Liệt Hàng's forty levy soldiers walk out backward breathing through one wet cloth (`Nhạn Trận Môn` founded 806).
- **806–1200 (*Tranh Mạch Kỷ* — Age of Vein Wars):** **874**: `Phá Quân` crushed. **901–905**: Thúy Vi retakes `Hàn Tân` under writ. **1003**: `Kim Cốc Viên` burns. **1060**: Over the island sea, a *Deity Transformation* tribulation kills Đoạn Thương Hải's master (blinding Đoạn behind `Thương Tang Kính`); Ôn Châu Liêm dies taking Nam Phố's dusk-half art; `Sương Tùng Các` & `Hoa Cái Đường` founded. **1097**: A Nam Phố talisman puts its copyist to sleep for three days, driving an ink-grinder into the karst. **1150–1158**: *Cinnabar Vein War* (`Đan Sơn Mạch`, Thính Vũ beaten by Phượng Minh + Thiên Xu); Úy Thanh Diễm forms Nascent Soul over `Thanh Lô` burning Sơ Hiểu Lâm's Grandmother Fir. **1179**: Lạc Hà borrows heavily from `Thiên Bảo Trai` to raise a new seat. **1188**: Thiên Xu rejects Băng Tâm's claim to `Tinh Tủy Mạch` (Doãn Ngọc Hành borrows the Chief Judge's Weight himself); `Minh Loan Các` moves its foundry up Tằng Loan Phong. **1200**: Game starts.

---

## 6. Provenance for Unclaimed, Common & Wild Entries

Roughly `154` named items, `19` zero-owner manuals, and `181` unowned/common/family arts have **empty `owner_cast_keys`** (or generic outer-disciple distribution). Rules:
- **NEVER invent fake major historical figures** (no invented Nascent Soul ancestors, no fake continent-shaking wars, no fake Great Sect decrees).
- **Anchor in small, real, verifiable textures:** unnamed craftspeople (`thợ đúc`, `thợ may`, `kẻ chép thuê`, `người gác đê`, `lão đốt than`), real trade lanes and markets (`Vật Hoa Thị`, `Thiên Quyền Thị`, `Hạnh Hoa Thị`, `Tống Khách Thị`, `Cửu Khúc Xuyên` barges, `Cô Yên Mạc` caravans), real materials (tung oil, hemp thread, husk ash, birch resin, kiln soot, river reed, chipped bronze), and pragmatic cultivator habits (checking a weld before paying, drying a groove before dawn, folding a manual inside an oilcloth pouch).
- **Match Grade/Tier Weight:** Grade `1` / Tier `0` (*Hoàng*) / `part_common` / `common_arts` MUST feel cheap, worn, practical, and easy to lose on a bad road—never grand or mythic.

---

## 7. Matching `world_history.json` Cast Builds Without Contradictions or Spoilers

`PROVENANCE_INDEX.json` gives every author exact `owner_cast_keys`, `owner_roster` (`name`, `sect`, `realm`, `alive`, `role`, `has_secret`), `set` (`set_id`, `set_peers`), `legendary`, `parent_item_ids`, and `parent_tech_id`.

1. **Object-to-Person Seam, Never a Mini-Biography:** If an item has a unique holder (e.g., `giả_hoi_xuan` holds `mf-apricot-gourd` + `mf-clinic-pendant`), show **how that specific object sits in their hands or workshop**—and give each piece in a holder's kit or item set (`set.set_peers`) a **distinct facet** (never repeat the same anecdote on both robe and sword, or on an item and its `parent_item_ids` combat art!).
2. **Respect Dead vs Living & Realms:** Check `alive` and `realm` in `owner_roster`. Never refer to a *Core Formation* (*Kết Đan*) holder as a Nascent Soul elder, or a living Year-1200 artisan as "ancient dust."
3. **Zero Spoiler Rule (`has_secret: true` & Secret Legendary Provenance):** `228` cast members holding named gear carry hidden secrets meant for in-game discovery. Tooltips MUST stick to **publicly observable craft, wear, and known history**—NEVER spoil:
   - **`pm-tieu-thieu-quan`** (`hoa_trieu_duong`): Publicly an old chime-pipe kept in Phượng Minh's vaults; **NEVER** state that Thiên Xu is kept ignorant or expose it openly as Cửu Thiều's forbidden contraband.
   - **`hs-quy-khu-vase`** (`mac_quy_khu`): Publicly an ancient sea-holding vessel older than the calendar; **NEVER** reveal it drank Mạc Quy Khư's Year 260 tribulation bolts!
   - **`hs-mirror-of-seas-and-fields`** (`doan_thuong_hai`): Publicly survived his master's Year 1060 tribulation and cost him his sight; **NEVER** reveal his secret suspicion of Mạc Quy Khư.
   - **`tx-bac-than-an`** (`doan_ngoc_hanh`) & **`tx-pha-quan-spear`** (`do_tinh_ha`): Publicly the 510 Compact seal and 874 rebel trophy; **NEVER** reveal Đỗ Tinh Hà's Chiết Kích Nguyên order, the unguarded Tinh Tủy Mạch secret, or the 1188 Pole Star extinction omen.
   - **`td-wandering-dragon-sash`** (`thoi_khinh_hong`) & **`td-ferryman-gourd`** (`dam_thanh_giang`): **NEVER** reveal Kỳ Tùng Ẩn's 508 cracked core or Đàm Thanh Giang's weakened Coiled Root pills.
   - **`lh-tu-dien`** (`to_van_chieu`) & **`lh-vo-dinh-tally`** (`tram_tich_duong`): **NEVER** reveal the pledged Lone Duck Ring surety, the locked underground carving, or Trầm Tịch Dương's secret debt buyback.
   - **`tvl-tuong-phi-tan`** (`manh_da_vu`), **`tvl-glass-flying-sword`** (`manh_luu_ly`), **`tvl-night-far-gone`** (`co_da_lan`), **`tvl-iron-rain-bell`** (`le_tieu_hon`): **NEVER** reveal Mạnh Lưu Ly's parentage, the Đan Sơn rear-guard sacrifice, Văn Hải Khô's draining, or Lệ Tiêu Hồn's hair-lamp.
   - **`bt-jade-vessel`** (`so_ngoc_ho`) & **`bt-clear-heart-mirror`** (`tiet_han_mai`): **NEVER** reveal that the Jade Vessel Array's nodes are quietly warming/weakening.
   - **`cl-*`** (`ta_cuu_duong` of Tạ clan): **NEVER** reveal the 40-year two-handed forged letters to Vương clan.
   - **General rule:** Whenever `has_secret: true` appears in `owner_roster`, treat the holder's private motives as off-limits and anchor the lore in physical craft, public lineage, or quiet sensory wear.
