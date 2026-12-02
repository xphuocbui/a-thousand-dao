# Cast Đạo Proposal — All 202 Living Kết Đan, Nguyên Anh & Hóa Thần Cultivators

> **Scope:** Every living cultivator at Core Formation (*Kết Đan*, `173`), Nascent Soul (*Nguyên Anh*, `27`), and Deity Transformation (*Hóa Thần*, `2`) in `assets/data/world_history.json` (`202` total).  
> **Model (Updated per User Ruling):** **All 202** receive an authored canonical Đạo — **`133` Held at Year 1200** (`2` Hóa Thần + `27` Nguyên Anh + `104` Kết Đan) and **`69` Scripted Future Awakenings** (Kết Đan cultivators who begin Year 1200 *Chưa ngộ đạo* with `ways_unlocked: []` and `roll_dao_way: false`, and are **scripted** to awaken their exact authored Đạo on breakthrough or their signature story crisis instead of rolling a random Way).  
> **Validation:** `202 / 202` verified with `0` root-requirement errors against both the 93 Ways in `design/gdd/dao.md` and the 12 live Alpha Ways in `assets/data/dao.json`.  
> **Status:** SAVED DESIGN SPEC (2026-12-02) — canonical proposal for all 202 living Kết Đan+ cast; data companion at `design/world/cast_dao.json`. Not yet wired into runtime `assets/data/world_history.json`.

---

## 1. Creative Philosophy & Two-State Scripted Model

1. **Character Soul Before Element.** Every character's Đạo grows from their **secret, obsession, regret, and combat method** — never from crude element stamping. Across all `202` assigned cultivators, **`77 / 93`** distinct Ways are represented, with no Way exceeding `8` holders across the entire continent.
2. **Two Start States (`held` vs. `scripted`):**
   - **Held at Year 1200 (`133`):** `2/2` Hóa Thần, `27/27` Nguyên Anh, and `104/173` Kết Đan (Tier-A masters, founders, Late/Mid-stage elders, and eccentrics). At worldgen, `CastBuilds.make()` loads their authored `ways_unlocked` directly.
   - **Scripted Future Awakening (`69` Kết Đan):** `69/173` Kết Đan begin Year 1200 **without** a Đạo (`ways_unlocked: []`, `roll_dao_way: false`) — preserving the rarity of *ngộ đạo* at Core Formation while eliminating out-of-character random rolls. Instead, each carries a `scripted_dao` record (`way_id`, `alpha_way_id`, `facet`, `trigger`, `awakening_moment`):
     - **`on_kd_late_or_na` (`62` Early/Mid Kết Đan):** Awakens their scripted Đạo upon reaching Kết Đan Late, breaking through to Nguyên Anh, or firing their signature story event.
     - **`on_na_breakthrough` (`7` Late Kết Đan):** Already at Late Kết Đan without a Way; awakens their scripted Đạo on Nguyên Anh breakthrough or their story crisis.
     - When triggered in `WorldTicker` or `EventEngine`, `DaoWay` grants `scripted_dao` directly (bypassing uniform RNG) and writes the WorldDB `"npc_dao_way"` fact.
3. **Rivalries, Foils & Master-Disciple Divergences:**
   - **Thiên Xu's Constitutional Rift:** Head **Doãn Ngọc Hành** (*Hoàng Đạo · Nhân Hoàng*) vs. Chief Judge **Phương Trực Ngôn** (*Thiên Đạo · Thiên Đạo Vô Thân*), flanked by **Đỗ Tinh Hà** (*Thương Đạo · Phá Quân*) and **Ngũ Trấn Bắc** (*Trấn Đạo · Trấn Thiên*).
   - **The Two Greatest Swords Alive:** **Cố Dạ Lan** (`kim:92`, *Kiếm Đạo · Kiếm Ý*) vs. unbound **Tư Không Hạc Niên** (`kim:94`, *Tiêu Dao Đạo · Vân Hạc*).
   - **Thính Vũ Lâu's Generational Fracture:** **Mạnh Dạ Vũ** (*Ám Đạo · Đêm Sâu*), **Lệ Tiêu Hồn** (*Hồn Đạo*), **Quan Vũ Thanh** (*Vụ Đạo · Yên Vũ*), **Lư Tàn Hà** (*Liên Đạo*), **Mạnh Lưu Ly** (*Nghịch Đạo*), plus scripted-awakening **Ninh Tịch Đăng** (*Hồn Đạo · Hồn Hộ*, dropping her wick shears).
   - **Băng Tâm's Faces of Cold:** **Cố Lăng Sương** (*Thủ Đạo · Canh Giữ*), **Sở Ngọc Hồ** (*Băng Đạo · Đông Kết*), **Khương Lưu Ly** (*Băng Đạo · Sương Giá*), and **Thẩm Hàn Giang** (*Hồng Trần Đạo*).
   - **Hồng Đậu Trang's Secret Family Triangle:** **Nghê Hồng Đậu** (*Mị Đạo*) vs. daughter **Nghê Xuân Chi** (*Độc Đạo · Giải Độc*) vs. unknown father **Ô Thiềm Tử** (*Độc Đạo · Đan Độc*).
   - **Tùng Đào's Soul:** **Thôi Khinh Hồng** (*Vô Vi Đạo*) → **Đàm Tùng Lại** (*Sư Đạo · Truyền Đăng*) → **Vi Thanh Âm** (*Cầm Đạo*) vs. **Nhiếp Cô Tân** (*Si Đạo*), with **Địch Kinh Lâm** (*Hiệp Đạo*) and **Lộ Thu Hà** (*Nhân Quả Đạo · Báo Ứng*) scripted to awaken when the 1172 ice-patrol cover-up breaks.
   - **The Continent's Three Great Financiers:** **Phan Vật Hoa** (*Kỹ Đạo · Giám Bảo*), **Kim Vạn Lý** (*Hồng Trần Đạo*), and **Từ Bỉnh Quyền** (*Nhân Quả Đạo*).

---

## 2. Continent-Wide Distribution Summary

- **Total Assigned:** `202 / 202` (**`133` Held at Year 1200** + **`69` Scripted Future Awakenings**)
- **Distinct Full-Catalogue Ways Represented:** **`77 / 93`** overall (`76 / 93` already active at Year 1200)
- **Most Common Ways (All 202):** **Thủy Đạo** (8), **Thủ Đạo** (7), **Đan Đạo** (7), **Trận Đạo** (7), **Cầm Đạo** (7), **Nhân Quả Đạo** (6), **Kỹ Đạo** (6), **Kim Đạo** (6), **Thú Đạo** (5), **Thổ Đạo** (5), **Hỏa Đạo** (4), **Hư Thực Đạo** (4)
- **Alpha 12 Stand-in Spread (All 202):** `thuy` (50), `moc` (46), `tho` (28), `kim` (27), `hoa` (18), `kiem` (11), `hon` (7), `thoi` (5), `loi` (4), `can_khon` (3), `nghich` (2), `am_duong` (1)
- **Scripted Triggers (69 Kết Đan):** `on_kd_late_or_na` (`62`) · `on_na_breakthrough` (`7`)

---

## 3. Part I — Hóa Thần (Deity Transformation, 2 / 2 Held)

### Mạc Quy Khư (莫歸墟) · `mac_quy_khu` — Unaffiliated (Hóa Thần Late)
- **Root:** `kim:62, moc:64, thuy:74, hoa:66, tho:60, *hon_don:86, *bang:50, *quang:44` | **Role:** The oldest living person (age 1,440): a hermit on Dục Nhật Đảo by the gate of Phù Tang Cảnh, who remembers the world before the sects and answers one question a year
- **Proposed Đạo:** **Hỗn Độn Đạo · *Hồng Mông*** (Primordial Chaos) — Facet: *Tiên Thiên (Before Heaven) / Vô Hình (Unformed)*
- **Alpha 12 Stand-in:** `thoi` (Thời Đạo)
- **Legend Note:** Secondary resonance (if Hóa Thần hold two): Thời Đạo · Quang Âm (Ngưng — Stillness)
- **Authorship Rationale:** The continent's only Primordial Chaos root and its oldest living soul (1,440): walked into Phù Tang Cảnh with a muddy five-element root and emerged remembering the world before Heaven divided the elements. His Quy Khư Vase drank his tribulation and spilled fire and snow together — chaos before form — while his Unmoving Hour Bead holds his last springs asleep.

### Thôi Khinh Hồng (崔輕鴻) · `thoi_khinh_hong` — Tùng Đào Cung (Hóa Thần Mid)
- **Root:** `moc:92, thuy:74` | **Role:** Disciple of the founder; second head of Tùng Đào Cung (690-900), retired to the retreat at Thính Đào Nhãn; the sect's one Hóa Thần
- **Proposed Đạo:** **Vô Vi Đạo · *Vô Vi Nhi Trị*** (Rule by Not Acting) — Facet: *Thuận (Yielding) / Vô Vi Tâm (Non-Acting Heart)*
- **Alpha 12 Stand-in:** `moc` (Mộc Đạo)
- **Legend Note:** Secondary resonance (if Hóa Thần hold two): Mộc Đạo · Khô Vinh (Rừng — Outliving)
- **Authorship Rationale:** Two centuries as Tùng Đào's head without a single war, stepping aside rather than either waging war or surrendering land bought by her dying master's blood. She fights by never falling — leaping like a startled goose out of every killing blow — and listens to the wind in the pines for the canon's unspoken fifteenth layer: ruling, surviving, and prevailing without forcing a strike.

---

## 4. Part II — Nguyên Anh (Nascent Soul, 27 / 27 Held)

### Băng Tâm Các

- **Cố Lăng Sương** (顧凌霜, `co_lang_suong` · NA Late · `thuy:90, *bang:88`) → **Thủ Đạo · *Thủ Hộ*** | Facet: *Canh Giữ (Vigil)* | Alpha: `thuy`  
  *Capstone: Bất Khuất (Unbroken — Nothing passes you).* Let the whole Pavilion call her bitter for 190 years rather than speak a word of her founder's secret last order: sit above the clouds on Băng Bích Nhai and keep the Array's threads tight over the waking fire of Chúc Long Sơn. Her Dao is not ice itself — it is the unbroken watch.
- **Sở Ngọc Hồ** (楚玉壺, `so_ngoc_ho` · NA Mid · `thuy:86, *bang:84`) → **Băng Đạo · *Băng Tâm*** | Facet: *Đông Kết (Freezing)* | Alpha: `thoi`  
  *Capstone: The World Stops.* Found alive in a tent where the herders' fire froze solid, named for the Jade Vessel, ruling by absolute stillness and playing the same three qin pieces alone at night. With `stilled-hour-sutra` and `jade-vessel-ice-heart-canon`, she freezes momentum, council noise, and time itself until nothing moves in her hall.
- **Thẩm Hàn Giang** (沈寒江, `tham_han_giang` · NA Early · `thuy:78, moc:34, *bang:70`) → **Hồng Trần Đạo · *Vạn Trượng Hồng Trần*** | Facet: *Hồng Trần Luyện Tâm (Tempered by the World)* | Alpha: `thuy`  
  *Capstone: Cultivated Among Mortals.* First frost-coast fisher's son to reach Nguyên Anh in Băng Tâm's history — laughs in council, drinks coast wine, keeps two sets of tax books so the mortal fishing towns aren't crushed. Against the ice-born Keepers' cold detachment, his Dao is forged in salt, laughter, and the mortal weight of the coast.

### Củng Tinh Quán

- **Thẩm Bắc Thần** (沈北辰, `tham_bac_than` · NA Late · `tho:82, kim:62, hoa:32, *quang:44`) → **Tinh Đạo · *Tinh Hà*** | Facet: *Tinh Trận (Star Arrays) / Bắc Đẩu (the Dipper)* | Alpha: `tho`  
  *Capstone: The Sky Is Your Array.* Finest formation master alive and keeper of the armillary Tuyền Cơ Nghi for 640 years. Light woke in him staring into Star-Fall Lake; he reads the Dipper's handle like a battlefield array — yet his tragedy is secretly recutting a brass ring at night because even heaven's map was edited to spare the Pivot's pride.

### Lạc Hà Tông

- **Trầm Tịch Dương** (沈夕陽, `tram_tich_duong` · NA Late · `tho:86, moc:56`) → **Nhân Quả Đạo · *Gieo Nhân Gặt Quả*** | Facet: *Nợ (Debts: Owed and Called)* | Alpha: `tho`  
  *Capstone: Every Blow Comes Home.* Walked into the ashes of Vô Định Thành in 803 and found only his wife's counting rods; has counted every stone and every blow since. Both his `ruin-ledger-scripture` and his secret life — quietly buying back a third of Lạc Hà's debt from Thiên Bảo Trai to tear the notes up when the Lone Duck Ring returns — are pure Karma and Ledger.
- **Cảnh Trường Thiên** (景長天, `canh_truong_thien` · NA Early · `tho:74, moc:48, kim:42`) → **Thệ Đạo · *Thiên Thệ*** | Facet: *Tự Thệ (Self-Oaths) / Nợ Ân (Debts of Honour)* | Alpha: `kiem`  
  *Capstone: A Word Is Law.* Dropped Thanh Sương and ran from the miasma of 803; 397 years of iron discipline grew straight out of that shame. Bound by his silent oath to Mục Hàn Nhạn never to drag Nhạn Trận into another war, he flies down every spring to drill their levy for free — a sword-elder whose true power is the vow that constrains him.
- **Tô Vãn Chiếu** (蘇晚照, `to_van_chieu` · NA Early · `tho:80, moc:60, kim:52`) → **Kỳ Đạo · *Nhất Cục Thiên Hạ*** | Facet: *Khí Tử (Sacrifice: Give Up to Gain)* | Alpha: `tho`  
  *Capstone: Every Move Was Planned.* Moved an entire Great Sect up a mountain like a Go master sacrificing a dead corner to seize the centre. She pledged the founder's ring, bought `hundred-blades-canon`, and put even her own kin on the thirty-contract list ('the list is the list') — ruthless positional sacrifice aimed solely at the endgame.

### Phượng Minh Cung

- **Nhiếp Tẫn Sa** (聶燼沙, `nhiep_tan_sa` · NA Mid · `hoa:86, tho:32, moc:20`) → **Hỏa Đạo · *Phần Thiên*** | Facet: *Tro Tàn (Ash: After the Burn)* | Alpha: `hoa`  
  *Capstone: The Furnace Never Cools (Ash Seat).* Burned Phó Thanh Mai out of the saddle at Cô Thành in 724 and has kept the dead man's red-ink note folded in his sleeve for 476 years, tending the ember censer at Chúc Dung Khẩu. He does not walk blazing conquest fire — he walks what remains after the blaze, carrying embers that refuse to die until guilt is answered.
- **Hoa Triêu Dương** (華朝陽, `hoa_trieu_duong` · NA Early · `hoa:88, moc:62`) → **Thái Dương Đạo · *Kim Ô*** | Facet: *Bình Minh (Sunrise) / Nhật Miện (Corona)* | Alpha: `hoa`  
  *Capstone: A Sun That Never Sets.* Born at dawn on Triêu Hà Hồ as the clouds burned red; arrogant, radiant, and determined to raise Phượng Minh beside the Pivot as the south's rightful sun. Even her secret weapon — eight airs of the forbidden Shao pipes — serves a dawn-sovereign's brilliance that dazzles allies and rivals alike.
- **Sử Hoành Dực** (史橫翼, `su_hoanh_duc` · NA Early · `hoa:84, kim:38`) → **Hận Đạo · *Hận Hải Nan Điền*** | Facet: *Kẻ Thù (the Nemesis) / Huyết Thệ (Blood Oath)* | Alpha: `hoa`  
  *Capstone: The World Remembers, and So Do You.* Master of the Hall of Righteousness whose righteousness has curdled into an unfillable sea of hatred since Cố Dạ Lan killed his wife Dụ Đan Huỳnh and took the right-wing fan. He cannot bear hearing that his own palace hides Băng Tâm's Red Plum the exact same way — a righteous war-elder quietly consumed by Hận Đạo.

### Thiên Bảo Trai

- **Phan Vật Hoa** (潘物華, `phan_vat_hoa` · NA Mid · `kim:84, tho:66`) → **Kỹ Đạo · *Thiên Công*** | Facet: *Giám Bảo (Appraisal: True Price)* | Alpha: `kim`  
  *Capstone: Everything Has Its Measure.* Priced a broken sword to within a single spirit stone at age nine, grew a grain of red gold in her dantian for 450 years, and now prices entire sects, human contracts, and treasonous stewards on her auction floor. (Remember: Wealth was folded into Kỹ Đạo's Giám Bảo facet — she is its supreme exemplar.)

### Thiên Xu Tông

- **Đỗ Tinh Hà** (杜星河, `do_tinh_ha` · NA Late · `kim:90, tho:62`) → **Thương Đạo · *Phá Quân*** | Facet: *Xuyên Thấu (Piercing) / Trường Thương (Reach)* | Alpha: `kim`  
  *Capstone: The Point Goes Through.* Four centuries of the Pivot's wars distilled into one patient, merciless thrust of the rebel's `tx-pha-quan-spear`. He knowingly sent his own sworn friend Quý's army into Lạc Hà's miasma because a war ended in one piercing stroke was cheaper than ten years of bleeding — cold, decisive Army-Breaker logic.
- **Doãn Ngọc Hành** (尹玉衡, `doan_ngoc_hanh` · NA Early · `kim:80, tho:78`) → **Hoàng Đạo · *Nhân Hoàng*** | Facet: *Thánh Chỉ (Decrees) / Long Ỷ (the Throne)* | Alpha: `tho`  
  *Capstone: All Under Heaven.* Born under the fifth star of the Dipper on the night the founder died; governs slowly from the centre of the Seven-Star Array by seal and rule. When the Compact's own law threatened to cost the Pivot a vein in 1188, he took the Weight from the Chief Judge himself — choosing imperial stability over impartial law. (Deliberate foil to Phương Trực Ngôn's Thiên Đạo.)
- **Ngũ Trấn Bắc** (伍鎮北, `ngu_tran_bac` · NA Early · `kim:84, tho:46, hoa:30`) → **Trấn Đạo · *Trấn Thiên*** | Facet: *Trấn Thiên (Suppressing Heaven) / Khóa Khí* | Alpha: `kim`  
  *Capstone: Nothing Moves Without Leave.* Literally named Guard-Suppressor of the North; grandson of a legless veteran of Chiết Kích Nguyên, beating the Seventh Star Drum and drafting a war writ against Thính Vũ every spring for 35 years. His Dao is iron suppression — locking down a rogue frontier before it can rise, hunting the lost marshal's banner to seal the north.
- **Phương Trực Ngôn** (方直言, `phuong_truc_ngon` · NA Early · `kim:64, tho:72`) → **Thiên Đạo · *Thiên Đạo Vô Thân*** | Facet: *Công Bằng (Impartial) / Thiên Quy (Heaven's Rules)* | Alpha: `tho`  
  *Capstone: You Are the Law in This Fight.* Daughter of a scale-keeper who learned to read a balance beam before words; the only judge whose verdicts even demonic Thính Vũ never appeals. Her unfinished 1188 judgement found against her own sect head — pure *Thiên Đạo Vô Thân* (Heaven has no favourites), standing in stark ideological opposition to Doãn Ngọc Hành's Hoàng Đạo.

### Thính Vũ Lâu

- **Cố Dạ Lan** (顧夜闌, `co_da_lan` · NA Late · `kim:92`) → **Kiếm Đạo · *Kiếm Tâm Thông Minh*** | Facet: *Kiếm Ý (Sword Intent)* | Alpha: `kiem`  
  *Capstone: Nhất Kiếm (One Sword) / Báo Chiêu (Called Blow).* Pure Metal root (`kim:92`), four hundred duels across the continent, not a single loss; one cut drawn out until it lands. She asked to fight Doãn Ngọc Hành alone, dreams of measuring Tư Không Hạc Niên, and guarded the door while her head drained a guest master without blinking — pure, stripped-down Sword Intent.
- **Mạnh Dạ Vũ** (孟夜雨, `manh_da_vu` · NA Late · `thuy:86, kim:66, *phong:50`) → **Ám Đạo · *Dạ Hành*** | Facet: *Đêm Sâu (Deep Night) / Ẩn (Hiding)* | Alpha: `thuy`  
  *Capstone: Strike from Nowhere.* Extinguished the Tower's lamps with the Night Rain Edict and opened its doors to every ma đạo outlaw; sacrificed his own Dao partner's rear guard to save the sect and hides his daughter's parentage from her. Born listening to raindrops in the dark, he waits in deep night, drains the foe, and strikes once when the room is blind.
- **Lệ Tiêu Hồn** (厲銷魂, `le_tieu_hon` · NA Mid · `hoa:60, kim:68, *loi:84`) → **Hồn Đạo · *Nguyên Thần*** | Facet: *Hồn Kích (Soul Strike) / Linh Bộc (Bound Souls)* | Alpha: `hon`  
  *Capstone: The Body Is a Vessel.* Bronze lamp-caster's son who descended into the soul vaults when the outer lamps went out, tending a thread of every sworn member's soul — plus one forbidden secret lamp for the Head himself. Though blessed with Thunder (`*loi:84`), his name (*Tiêu Hồn*, Soul Melts Away) and dread power belong utterly to Hồn Đạo.

### Thúy Vi Tông

- **Cù Thúy Bách** (瞿翠柏, `cu_thuy_bach` · NA Late · `moc:74, tho:50, kim:40`) → **Mộc Đạo · *Khô Vinh*** | Facet: *Rễ (Roots) / Gai (Thorns)* | Alpha: `moc`  
  *Capstone: The Forest Outlives Everything (Cypress on Bare Stone).* Refused the headship and stayed on the harsh Metal ridge for 194 years beside the founder's sideways-growing pine, hardening disciples on stone through three winters. Her secret grief — knowing the Metal ridge withered her Wood-rooted founder like bark — makes her stubborn *Khô Vinh* (Wither and Bloom) tragically sublime.
- **Ngu Lam Sơn** (虞嵐山, `ngu_lam_son` · NA Late · `moc:82, tho:68`) → **Sinh Tử Đạo · *Sinh Diệt*** | Facet: *Sinh (Life: Healing & Preservation)* | Alpha: `moc`  
  *Capstone: Choosing the Living Shore.* Never learned a killing art, never strikes first, holds councils while walking forest paths. When he felt death in his founder's pulse on the Metal ridge, he walked a hundred days in the mist and moved the entire sect down into the valley so its disciples would *live*. He walks Sinh Tử Đạo by mastering only its Life half — and refusing its Death.
- **Úy Thanh Diễm** (尉青焰, `uy_thanh_diem` · NA Early · `moc:78, hoa:52`) → **Đan Đạo · *Cửu Chuyển*** | Facet: *Đan Lô (the Furnace)* | Alpha: `hoa`  
  *Capstone: Every Pill Is Perfect.* Charcoal-burner's son, apprentice to Cao Đan Hà, carried the Green Furnace still lit on his back down the mountain, tastes every batch, and secretly intends to finish the Hóa Thần tribulation pill that killed his master. The continent's undisputed avatar of Đan Đạo · *Cửu Chuyển*.

### Tùng Đào Cung

- **Đàm Tùng Lại** (譚松籟, `dam_tung_lai` · NA Late · `moc:85, thuy:72`) → **Sư Đạo · *Truyền Đăng*** | Facet: *Giảng Đạo (Teaching) / Đạo Thống (Lineage)* | Alpha: `moc`  
  *Capstone: The Student Surpasses You.* Taught more living elders than anyone on the continent; fights only in answer (`hundred-echo-palm-scripture`), marches only to shelter vassals, and wants a sect that shelters what grows under it rather than spreading. His Dao is *Truyền Đăng* — Passing the Lamp — even as his own Coiled Root Hall hunts the heir he chose.
- **Dụ Tĩnh Lưu** (喻靜流, `du_tinh_luu` · NA Mid · `moc:74, thuy:80`) → **Thủy Đạo · *Nhược Thủy*** | Facet: *Giang Hà (Rivers) / Uyên (the Depths)* | Alpha: `thuy`  
  *Capstone: Water Wears Down the Mountain.* Survived the flood of 700 clinging to a roof with her drowned abbey's lamp, then ran the River Hall's dikes for 360 years after learning her mentor flooded her abbey to save the town. Deep, calm, unsentimental, sending every ninth wave back — she IS the Nine-Bend River held within its banks.
- **Nhiếp Cô Tân** (聶孤津, `nhiep_co_tan` · NA Early · `moc:64, thuy:71`) → **Si Đạo · *Si*** | Facet: *Nhất Niệm (One Thought) / Si Mê (Obsession)* | Alpha: `moc`  
  *Capstone: Master of One Thing, Nothing Else.* Refused a pine name and kept *Cô Tân* (the Lone Ford) for 300 years; buried a master and a son for a head who gave the coast back; binds enemies so they cannot flee. His single-minded obsession with reclaiming the Cold Ford has hollowed out even his honour — letting six of his own dead patrolmen be branded deserters.

### Vân Khởi Quán

- **Tống Tọa Vân** (宋坐雲, `tong_toa_van` · NA Late · `tho:76, moc:72`) → **Thiền Đạo · *Minh Tâm*** | Facet: *Tĩnh Tọa (Stillness) / Không (Emptiness)* | Alpha: `tho`  
  *Capstone: The Mind Does Not Move.* Woodcutter's son, last student of the Empty Mountain, walked upstream until the water ended, sat down, and stayed 660 years ('clouds, too, pass'). Never held a killing art, answers with an echoing palm only if forced — pure *Minh Tâm* Zen stillness.

### Unaffiliated (Hermits & Sages)

- **Đoạn Thương Hải** (段滄海, `doan_thuong_hai` · NA Mid · `thuy:86, hoa:44, kim:48, *loi:56`) → **Kiếp Đạo · *Độ Kiếp*** | Facet: *Kiếp Hậu (After the Calamity) / Kiếp Khí* | Alpha: `loi`  
  *Capstone: Every Calamity Makes You Stronger.* The only living man to survive a Hóa Thần tribulation — waking blind on the shore with Thunder burned into his root and the Mirror of Seas and Fields in his lap. He lives in the aftermath of heaven's lightning, listening to a quiet pool for the sail his master died trying to split the sky to reach.
- **Tư Không Hạc Niên** (司空鶴年, `tu_khong_hac_nien` · NA Mid · `kim:94`) → **Tiêu Dao Đạo · *Tiêu Dao Du*** | Facet: *Vân Hạc (Clouds and Cranes) / Vô Môn (No Sect)* | Alpha: `kiem`  
  *Capstone: Bound by Nothing.* Pure Metal sword sage (`kim:94`) who followed a vanished master for 110 years, carries a Wind sword (`Cô Hạc`) he can never wake, cut his rival's sleeve and called it even so a sect could keep its head, and sits in the Farewell Market teaching no one. His unmatched blade is technique; his *Đạo* is complete freedom — the perfect foil to Cố Dạ Lan's ruthless Kiếm Đạo.

---

## 5. Part III — Kết Đan (Core Formation, All 173 Assigned: 104 Held + 69 Scripted)

> **Reading the tables:** Every Kết Đan cultivator has an authored Đạo. **Held (Y1200)** cultivators start with it active; **Scripted** cultivators start *Chưa ngộ đạo* (`ways_unlocked: []`, `roll_dao_way: false`) and awaken their exact scripted Đạo on the listed **Trigger / Awakening Moment**.

### A. The Seven Great Sects (84 Kết Đan: 50 Held / 34 Scripted)

#### Băng Tâm Các (5 Held · 7 Scripted / 12 Kết Đan)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Khương Lưu Ly** (`khuong_luu_ly`) | Late · TA | **Held (Y1200)** | **Băng Đạo** · *Băng Tâm* | Sương Giá (Frost) | `kiem` | Pure Ice duelist (`*bang:76`, `pure_root_devotee`): sharp, brittle, glazed cold — every cut stacks frost until the fifth shatters. Where her master Sở Ngọc Hồ embodies Băng Đạo's stillness (*Đông Kết*), Lưu Ly walks its cutting edge (*Sương Giá*), desperate to prove she deserves the Vessel. |
| **Phó Ám Hương** (`pho_am_huong`) | Late · TA | **Held (Y1200)** | **Hoa Đạo** · *Lạc Hoa* | Tàn Hoa (Fading) / Hương Tàn (Lingering Scent) | `kiem` | Last survivor of Lãnh Hương Các (age 480), carrying his father's white plum sword while the red twin hangs in Phượng Minh's Hall of Spoils, writing three duel letters he never sends. His 'five petals of cold and a falling plum' is haunting *Lạc Hoa* — beauty that lingers after a house has fallen. |
| **Tiết Hàn Mai** (`tiet_han_mai`) | Late · TA | **Held (Y1200)** | **Trận Đạo** · *Phong Thủy* | Hộ Trận (Ward Arrays) | `thuy` | Keeper of the Jade Vessel Array (`tran_phap: 8`), age 440, feeling three nodes go warm under her feet as the volcano stirs. She never leaves her seal — pure geomantic wardcraft holding a lid over a sleeping mountain. |
| **Lục Hàn Chu** (`luc_han_chu`) | Mid · TC | *Scripted* | **Đao Đạo** · *Cuồng Đao* | Hoành Tảo (Sweeping Cut) | `thuy` | Rough frost-coast skiff captain with a boathook spear, short temper, and a secret pearl-skimming pact with Hàm Nguyệt Trang — awakens a brutal deck-sweeping *Đao Đạo* only when cornered in open water. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Băng Tâm's skiffs clash with Tùng Đào's Lake Hall over the poached pearl beds, forcing him to fight with his back to the gunwale. |
| **Nhạc Băng Thiềm** (`nhac_bang_thiem`) | Mid · TC | **Held (Y1200)** | **Thái Âm Đạo** · *Quảng Hàn* | Nguyệt Quang (Moonlight) | `thuy` | Named for the Moon's Ice Toad, devout lamp-keeper of the burial glacier above the seat — tending the frozen dead under moonlight in quiet seclusion, guarding souls with pale cold radiance. |
| **Ôn Sa Ngọc** (`on_sa_ngoc`) | Mid · TB | *Scripted* | **Ngọc Đạo** · *Ngọc Thanh* | Ngọc Thể (Jade Body) | `tho` | Pragmatic keeper of the old Desert Pavilion ('Warm Jade of the Sand') who skims caravan tolls into cellar jars against the day the seat abandons the desert; her true Dao awakens when she stands her ground to be buried in sand, not ice. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the seat finally orders the Desert Pavilion closed and she refuses to abandon the sand, defending her old hall behind warm jade wards. |
| **Kha Tĩnh Ba** (`kha_tinh_ba`) | Early · TB | *Scripted* | **Thủ Đạo** · *Thủ Hộ* | Canh Giữ (Vigil) | `thuy` | Scarred Ice Soul Vein warden secretly bleeding volcanic heat a hand's width at a time against Array Hall orders — awakens *Thủ Đạo* when his quiet rule-breaking saves the vein. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Chúc Long Sơn surges through Băng Phách Mạch and his forbidden midnight vent-sluice is the only thing keeping the vein from shattering. |
| **Lam Tuyết Điêu** (`lam_tuyet_dieu`) | Early · TB | **Held (Y1200)** | **Thú Đạo** · *Bách Thú* | Linh Khế (Spirit Bond) / Bầy (the Pack) | `thuy` | Elder of the Beast Hall (`linh_thuc: 7`, `beast_bonded`), raising ice sables and secretly feeding an ancient frost-wolf from her own plate after reporting it dead — genuine heart-in-many-bodies *Bách Thú*. |
| **Ngụy Thanh Hàn** (`nguy_thanh_han`) | Early · TB | *Scripted* | **Hư Thực Đạo** · *Hư Hư Thực Thực* | Hư Chiêu (Feints) | `thuy` | Deceitful Pavilion envoy buying Pivot land-roll copies and reading courier letters over northern pepper — awakens *Hư Thực Đạo* the moment his web of half-truths snaps shut on a real diplomatic duel. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When his bribed Pivot rolls and stolen Cô Thành letters finally force Doãn Ngọc Hành back to the table over Tinh Tủy Mạch. |
| **Quách Lẫm** (`quach_lam`) | Early · TC | *Scripted* | **Ám Đạo** · *Dạ Hành* | Ẩn (Hiding) | `thuy` | Paranoid Pavilion treasurer who keeps a sword inside his tax book — awakens *Ám Đạo* only under existential exposure, vanishing before the blade ever shows. **Awakening (`on_na_breakthrough` — NA breakthrough (or story event)):** When his hidden frost-coast accounts are audited by Thẩm Hàn Giang's Hall of Cold Law and he slips out through the dark with the ledger intact. |
| **Tôn Hàn Thạch** (`ton_han_thach`) | Early · TC | *Scripted* | **Thổ Đạo** · *Bất Động Sơn* | Sơn Thể (Mountain Body) | `tho` | Loyal, callous captain of the Desert Pavilion's guard — a stubborn shield on the caravan road who awakens *Thổ Đạo · Sơn Thể* in an unyielding desert last stand. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Đồ Xích Linh's blood-sabre raiders finally hit a caravan he guards on the Đà Linh road and he holds the wagon line alone. |
| **Viên Chước** (`vien_chuoc`) | Early · TB | *Scripted* | **Mệnh Đạo** · *Thiên Cơ* | Khí Vận (Fortune) | `hoa` | Arrogant Fire guest alchemist (`dan_dao: 8`) gambling away Băng Tâm's ash purse at dice; instead of sober *Đan Đạo*, his reckless streak pushes him toward *Mệnh Đạo · Khí Vận* (fortune turned by nerve). **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When he stakes the last of the Pavilion's ash purse on one reckless snow-house throw — and brews a miracle furnace batch from the ashes of his debt. |

#### Lạc Hà Tông (7 Held · 5 Scripted / 12 Kết Đan)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Bồ Tàn Chiếu** (`bo_tan_chieu`) | Late · TB | **Held (Y1200)** | **Bỉ Ngạn Đạo** · *Bỉ Ngạn Hoa Khai* | Độ (Crossing) / Giác Ngộ (Enlightenment) | `tho` | Keeper of Evening Isle where Lạc Hà's dying elders cross over, dropping anchor and singing the Evening Song as the sun sinks — quietly training a young girl to row his own final crossing. Serene *Bỉ Ngạn Đạo · Bỉ Ngạn Hoa Khai*. |
| **Hình Trọng Sơn** (`hinh_trong_son`) | Late · TA | **Held (Y1200)** | **Hận Đạo** · *Hận Hải Nan Điền* | Ghi Hận (Grudges) / Hận Ý | `tho` | Warden of the Miasma Watch at Vô Định's ashes, bitter war-hawk secretly buying dread war-bells cast from 803's dead bronze and meeting Cố Dạ Lan in the grey to break the Compact — a mountain weighed down by ancestral grudge. |
| **Quách Tiếp Vân** (`quach_tiep_van`) | Late · TA | **Held (Y1200)** | **Trận Đạo** · *Phong Thủy* | Linh Mạch (Spirit Veins) / Trận Pháp (Arrays) | `tho` | Master of the Bridge Hall (`tran_phap: 8`) who found the new mountain seat and strung the Cloud Bridge Array across the gorge, quietly bankrupting himself for fifteen years to pay for its outer ring — pure *Trận Đạo · Phong Thủy*. |
| **Tông Thủ Tín** (`tong_thu_tin`) | Late · TB | *Scripted* | **Nhân Quả Đạo** · *Gieo Nhân Gặt Quả* | Nợ (Debts) | `tho` | Honest bookkeeper quietly paying a Hà Khúc widow a copper a week for a lost wage chit; walks in Trầm Tịch Dương's shadow until crisis awakens his own spotless *Nhân Quả Đạo*. **Awakening (`on_na_breakthrough` — NA breakthrough (or story event)):** When the truth of the pledged Lone Duck Ring breaks open and he refuses to falsify a single line of the Counting House books. |
| **Chử Hồng Diệp** (`chu_hong_diep`) | Mid · TB | **Held (Y1200)** | **Mộc Đạo** · *Khô Vinh* | Sinh Trưởng (Growth) | `moc` | Master of the Maple Hall (`linh_thuc: 7`, `dan_dao: 6`) secretly grafting cuttings from the dead old-seat maple onto mountain birch so one red maple lives again on the new peak — gentle, stubborn *Mộc Đạo · Khô Vinh*. |
| **Hách Ánh Hà** (`hach_anh_ha`) | Mid · TA | **Held (Y1200)** | **Kỳ Đạo** · *Nhất Cục Thiên Hạ* | Bố Cục (the Opening) / Khí Tử (Sacrifice) | `tho` | Tô Vãn Chiếu's ambitious envoy and gambler who has known the Lone Duck Ring secret since 1180 and uses it to bargain down interest while curating the thirty-contract list to build her own web of vassal debts — her master's Go board played a generation younger. |
| **Sử Thu Thủy** (`su_thu_thuy`) | Mid · TB | *Scripted* | **Thủ Đạo** · *Thủ Hộ* | Canh Giữ (Vigil) | `tho` | Paranoid bay-warden at Tử Điện Thành secretly paying a Thính Vũ orchardist to spare her grandmother's trees — awakens *Thủ Đạo* defending the one patch of earth she refuses to lose. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When border skirmishes reach her grandmother's secretly protected orchard across the Thính Vũ line and she plants her shield between both armies. |
| **Lận Viễn Phàm** (`lan_vien_pham`) | Early · TB | *Scripted* | **Mộng Đạo** · *Hồ Điệp Mộng* | Mộng (Dream) | `thuy` | Slick island warden overselling shares in an expedition boat to fishwives while secretly longing to see Cô Phàm's lost Rudder sail again — awakens *Mộng Đạo* when his con turns into a true voyage. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When a real southern sea chart with the Rudder drawn on it reaches Cô Vụ Đảo and the swindler realizes he actually means to sail. |
| **Lô Xướng Vãn** (`lo_xuong_van`) | Early · TB | **Held (Y1200)** | **Cầm Đạo** · *Thiên Lại* | Cộng Hưởng (Resonance) | `tho` | Master of the Boat Hall who sings the Evening Song to hold his line through long fights, secretly teaching the forbidden ninth verse cut in 805 on the dark river at night — a grieving boatman's *Cầm Đạo*. |
| **Thịnh Kinh Hàn** (`thinh_kinh_han`) | Early · TB | *Scripted* | **Kiếm Đạo** · *Kiếm Tâm Thông Minh* | Kiếm Tâm (Sword Heart) | `kiem` | Diligent Geese Hall drillmaster fighting shadows in the lower gallery at night because he has never known if he is worthy in a real war — awakens *Kiếm Đạo · Kiếm Tâm* in his first true battle. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** In his first real blood-drawn war, when shadow-sparring in the dark gallery gives way to holding the Geese Hall file under live fire. |
| **Từ Bình Hành** (`tu_binh_hanh`) | Early · TB | *Scripted* | **Thiên Đạo** · *Thiên Đạo Vô Thân* | Công Bằng (Impartial) | `tho` | Temperate law master who quietly filed one grain off his left scale pan so defendants win ties — awakens *Thiên Đạo* the day he breaks precedent to rule truthfully. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When someone finally brings him a case where the Hall of Scales was wrong — and he overturns his own sect's verdict in open hall. |
| **Vưu Chước Kim** (`vuu_chuoc_kim`) | Early · TB | **Held (Y1200)** | **Kim Đạo** · *Bách Luyện* | Lò Rèn (the Forge) | `kim` | Anvil-thunder armourer (`luyen_khi: 8`, `*loi:34`) with a hide like his own anvil, secretly forging a star-iron blade in the back room as a thirty-year apology to Cát Lưu Quang — hammer, storm, and temper. |

#### Phượng Minh Cung (5 Held · 7 Scripted / 12 Kết Đan)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Vu Ngô Đồng** (`vu_ngo_dong`) | Late · TA | **Held (Y1200)** | **Thú Đạo** · *Bách Thú* | Linh Khế (Spirit Bond) | `moc` | First elder of the Wutong Court (`beast_bonded`, spirit birds `xich_quan` & `tieu_vi`), secretly feeding his own Wood qi every night for thirty years to keep the dying ancestral parasol tree alive — sacrificing his Nguyên Anh breakthrough for the birds' roost. |
| **Chử Trì Âm** (`chu_tri_am`) | Mid · TB | **Held (Y1200)** | **Tình Đạo** · *Thất Tình* | Ai (Sorrow) | `kiem` | A Thính Vũ swordsman captured in 1156 who stayed in the fire palace, quietly carving a clay figure of dead Kỷ Vãn Tình every night and setting it facing the pass until a whole shelf is full — haunted *Tình Đạo · Thất Tình* (Sorrow). |
| **Điền Phong Niên** (`dien_phong_nien`) | Mid · TB | *Scripted* | **Bồ Đề Đạo** · *Bồ Đề Bản Vô Thụ* | Thiện Hạnh (Good Deeds) | `moc` | Generous Master of the Hall of Benevolence hiding an off-the-books famine granary — awakens quiet, merit-rich *Bồ Đề Đạo* the winter his hidden rice keeps a city alive. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the famine the palace swore would never come strikes Hoàng Vân Thành and he breaks open his four hundred secret sacks of rice. |
| **Liên Thiều Nghi** (`lien_thieu_nghi`) | Mid · TA | **Held (Y1200)** | **Cầm Đạo** · *Thiên Lại* | Cầm (the Zither) / Vô Thanh (Silence) | `moc` | Master of the Hall of Rites (`qin_player`), playing the Remnant Score to slow the field while obsessing over the forbidden eighth movement she once heard through the palace walls — pure orthodox *Cầm Đạo · Thiên Lại*. |
| **Phàn Vọng Hải** (`phan_vong_hai`) | Mid · TB | *Scripted* | **Thủy Đạo** · *Nhược Thủy* | Triều (Tides) | `thuy` | Stubborn fleet admiral at Thạch Cơ Thành brawling on wooden decks while secretly salvaging a sunken pirate sabre for himself — awakens *Thủy Đạo · Triều* when the sabre breaks water. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When his hired diver raises the lost pirate sabre from the sea floor and he defends his deck against both corsairs and the palace's claim. |
| **Vưu Cẩm Thư** (`vuu_cam_thu`) | Mid · TB | *Scripted* | **Kỹ Đạo** · *Thiên Công* | Giám Bảo (Appraisal) | `hoa` | Pragmatic Master of the Hall of Trust throwing coin darts and quietly appraising every trophy in the Hall of Spoils — awakens *Kỹ Đạo · Giám Bảo* when survival becomes an auction. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the Nest Array's debt forces her to open her secret price-book of the Hall of Spoils — and put a price on Băng Tâm's Red Plum sword. |
| **Hách Chu Lăng** (`hach_chu_lang`) | Early · TB | *Scripted* | **Hận Đạo** · *Hận Hải Nan Điền* | Báo Thù (Vengeance) | `hoa` | Scarred disciple of murdered Dụ Đan Huỳnh smuggling off-the-books guards onto the cinnabar vein — awakens *Hận Đạo · Báo Thù* the moment she faces her master's killer. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Cố Dạ Lan rides back toward Đan Sơn Mạch before the first snow and Hách's secret off-muster vein-wall men hold the pass beside her. |
| **Kế Chu Sa** (`ke_chu_sa`) | Early · TB | *Scripted* | **Độc Đạo** · *Vạn Độc* | Đan Độc (Pill Toxin) | `moc` | Callous cinnabar alchemist dosing outer-gate tea servants by the thimble (`hoa:70, moc:42`) — awakens venomous *Độc Đạo · Đan Độc* when her hidden alchemy is cornered. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Kiều Đan Lô exposes her tea-servant experiments and she swallows her own untested Nguyên Anh substitute to prove the formula. |
| **Lộ Văn Khánh** (`lo_van_khanh`) | Early · TB | *Scripted* | **Cầm Đạo** · *Thiên Lại* | Tiêu (the Flute) | `moc` | Scheming music-market steward hiding a fugitive musician at Kích Khánh Đường to claim credit for restoring the Shao — awakens *Cầm Đạo · Tiêu* when the ciphered score finally sounds. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When he finishes transcribing the hidden musician of 1195's forbidden tunes in flute-cipher and plays them openly across Thiều Âm Thị. |
| **Tang Kế Ti** (`tang_ke_ti`) | Early · TA | **Held (Y1200)** | **Ti Đạo** · *Hồng Tuyến* | Mạng Nhện (the Web) / Trói (Binding) | `hoa` | Literally named *Kế Ti* (Carrying on the Silk), keeper of the fire-silk Nest Array (`tran_phap: 8`) who secretly reeled forbidden new fire-silk at the vent's mouth and spun a sixty-year marriage-dowry web to bind Chức Hà's looms to her array — chillingly exact *Ti Đạo · Hồng Tuyến*! |
| **Thích Hồng Linh** (`thich_hong_linh`) | Early · TB | *Scripted* | **Hỏa Đạo** · *Phần Thiên* | Chân Hỏa (True Flame) | `hoa` | Impatient inner-gate fan master writing to Tào Tẫn Kiên in their vent-village tongue while he answers only in weiqi moves — awakens blazing *Hỏa Đạo* in a duel she refuses to lose. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Tào Tẫn Kiên refuses her third plea and enters the lethal last sitting, driving her to push her feather fan past its breaking point on the stairs. |
| **Trình Hi Quang** (`trinh_hi_quang`) | Early · TA | **Held (Y1200)** | **Hỏa Đạo** · *Phần Thiên* | Chân Hỏa (True Flame) / Niết Bàn | `hoa` | Hoa Triêu Dương's poised chief disciple (`hoa:78`), go-player and diplomat who quietly intends to slip the right-wing fan's return into a peace treaty with Thính Vũ behind his master's back — measured warmth tempering his master's blazing sun. |

#### Thiên Xu Tông (7 Held · 5 Scripted / 12 Kết Đan)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Bộc Trầm Chu** (`boc_tram_chu`) | Late · TB | *Scripted* | **Tửu Đạo** · *Túy Tiên* | Cuồng Hoan (Revelry) | `thuy` | Pirate Purge veteran turned harbour master who sold Kình Nha's coordinates three times for three casks of good winter wine — awakens rollicking *Tửu Đạo* if chaos ever drags him back to sea. **Awakening (`on_na_breakthrough` — NA breakthrough (or story event)):** When all three collectors' hired boats collide over the wreck of Kình Nha at the full moon and he laughs through the gale with his wine gourd in hand. |
| **Quý Thủ Lũy** (`quy_thu_luy`) | Late · TB | **Held (Y1200)** | **Hiếu Đạo** · *Ẩm Thủy Tư Nguyên* | Tổ Tiên (Ancestors) / Truyền Thừa (Inheritance) | `tho` | Quý Trường Kích's granddaughter, keeping the barrow watch at the edge of the poisoned plain and digging into the mound a handspan a night looking for her grandfather's banner-pole — quiet, unbreakable *Hiếu Đạo · Ẩm Thủy Tư Nguyên*. |
| **Sử Ngưng Mặc** (`su_ngung_mac`) | Late · TA | **Held (Y1200)** | **Ấn Đạo** · *Pháp Ấn* | Phược Ấn (Binding Seals) / Hộ Ấn (Seal Wards) | `kim` | Keeper of the Compact Archive (`phu_luc: 6`), whose name means 'Ink That Has Set' — sealing shelves without asking why, writing names that collect debts, and quietly buying purified blood-ink because the Compact's words must never fade. |
| **Đồ Vô Cữu** (`do_vo_cuu`) | Mid · TB | **Held (Y1200)** | **Sát Đạo** · *Tu La* | Sát Ý (Killing Intent) / Đao Phủ (Executioner) | `loi` | The Pivot's cruel, loyal hound (`*loi:48`, `thousand-bolt-scripture`) — outside the sect's lineage, sewing his reports into his coat lining so he can hunt Triệu Huyết Y alone in Thạch Kiều. Relentless *Sát Đạo · Tu La*. |
| **Mâu Tri Viễn** (`mau_tri_vien`) | Mid · TA | **Held (Y1200)** | **Hư Thực Đạo** · *Hư Hư Thực Thực* | Ẩn Thực (Hidden Strength) / Hư Chiêu (Feints) | `kim` | Chief envoy who never strikes first, hides a sealed letter proving four of seven Great Sects would reject Doãn Hi Hòa, and drafts secret peace terms with Thính Vũ — courtly, slippery *Hư Thực Đạo*. |
| **Thiện Thừa Củ** (`thien_thua_cu`) | Mid · TB | **Held (Y1200)** | **Trận Đạo** · *Phong Thủy* | Trận Pháp (Arrays) / Phong Thủy (Geomancy) | `tho` | Named 'Keeps to the Carpenter's Square' (`tran_phap: 7`), keeper of the Seven-Star Array and 129 boundary steles, secretly recutting array patch-plates in his cellar to fix the border kink before dawn — meticulous *Trận Đạo*. |
| **Bách Vong Ngôn** (`bach_vong_ngon`) | Early · TB | **Held (Y1200)** | **Tiêu Dao Đạo** · *Tiêu Dao Du* | Tự Tại (Carefree Heart) | `kim` | Named from Zhuangzi ('forget the words once the meaning is got'), the envoy who forgot his message in 1080, hides a forbidden zither inside his document case, and slips a bar of the Shao into his melody just to see if Doãn Ngọc Hành's ear catches it — playful, unbound *Tiêu Dao Đạo*. |
| **Công Tôn Duẫn** (`cong_ton_duan`) | Early · TA | **Held (Y1200)** | **Kim Đạo** · *Bách Luyện* | Binh Khố (Armoury) / Tinh Kim (Refined Metal) | `kim` | Doãn Ngọc Hành's cold, spotless chief disciple (`kim:70`) wielding a plumb-line sword and a hundred ordered flying edges — quietly writing to four witness-houses under Mâu's seal to take the Seal for himself. Rigid, razor-straight *Kim Đạo*. |
| **Đặng Quân Bình** (`dang_quan_binh`) | Early · TB | *Scripted* | **Thiên Đạo** · *Thiên Đạo Vô Thân* | Công Bằng (Impartial) | `kim` | Paranoid, diligent Master of Weights and Measures — trained under Phương Trực Ngôn, destined to awaken her master's *Thiên Đạo* the day she proves the open scales honest. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** The dawn her decoy Song Kiều ore-porter catches Chân Kim Các's shaved weight red-handed in the open square. |
| **Hình Thủ Tinh** (`hinh_thu_tinh`) | Early · TB | *Scripted* | **Thủ Đạo** · *Thủ Hộ* | Canh Giữ (Vigil) | `kim` | Reclusive warden of Tinh Tủy Mạch who quietly flies oil by night crane to keep an old woman's barrow lamp lit — awakens *Thủ Đạo* when his disputed watch is finally tested. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the lost 803 guard roll surfaces and someone comes to seize Tinh Tủy Mạch, yet he refuses to step one foot off the star-marrow peak. |
| **Nhiếp Minh Tiễn** (`nhiep_minh_tien`) | Early · TB | *Scripted* | **Thương Đạo** · *Phá Quân* | Xung Phong (Charge) | `kim` | Warlike writ officer rewriting old broken-terms columns to justify war on Thính Vũ — awakens *Thương Đạo · Xung Phong* when parchment finally turns into a cavalry charge. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Ngũ Trấn Bắc's war writ is finally sealed and the hawk's ledger-keeper rides to the front behind her master's banner. |
| **Trọng Khắc Kỷ** (`trong_khac_ky`) | Early · TB | *Scripted* | **Hư Thực Đạo** · *Hư Hư Thực Thực* | Hư Chiêu (Feints) | `kim` | Corrupt junior judge who has never fought and sold the same ruling to both Lạc Hà and Tùng Đào — awakens slippery *Hư Thực Đạo* only when both bribes collapse on his head. **Awakening (`on_na_breakthrough` — NA breakthrough (or story event)):** When his clerk Từ Tri Tiết exposes both pre-sold Hà ford receipts at once and Trọng talks — and bluffs — his way out of the Bridge Court alive. |

#### Thính Vũ Lâu (9 Held · 3 Scripted / 12 Kết Đan)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Kiều Mãn Lâu** (`kieu_man_lau`) | Late · TB | *Scripted* | **Thâu Đạo** · *Diệu Thủ* | Trộm Bảo (Steal Treasures) | `thuy` | Greedy Night Rain Market master giving Tower couriers free forged Dipper talismans — awakens *Thâu Đạo · Diệu Thủ* when his forgery becomes indistinguishable from the real thing. **Awakening (`on_na_breakthrough` — NA breakthrough (or story event)):** When he finally steals Họa Tinh Đường's rain-fast stroke whole and passes the Pivot's own gates on a perfect counterfeit Dipper. |
| **Lư Tàn Hà** (`lu_tan_ha`) | Late · TB | **Held (Y1200)** | **Liên Đạo** · *Thanh Liên* | Xuất Bùn (Out of the Mud) / Hương Liên (Lotus Scent) | `thuy` | Founder's last quiet disciple tending the withered lotus and lake graves — secretly rowing the ashes of executed 'deserters' out into the rain at night to bury them beside the founder. Tender, unstained *Liên Đạo · Thanh Liên* inside a demonic sect! |
| **Quan Vũ Thanh** (`quan_vu_thanh`) | Late · TA | **Held (Y1200)** | **Vụ Đạo** · *Yên Vũ* | Màn Sương (Veil) / Sương Mai (Dew) | `thuy` | First elder (age 420), keeper of the old rain tower and the founder's grave, carrying Phượng Minh's secret peace terms in her sleeve for fifteen years so her paranoid head cannot twist them into war. Pure *Vụ Đạo · Yên Vũ* (Misty Rain) — the soul of the old Tower before the lamps went out. |
| **Hầu Vọng Xuân** (`hau_vong_xuan`) | Mid · TA | **Held (Y1200)** | **Lôi Đạo** · *Cửu Thiên Lôi* | Thiên Lôi (Heavenly Thunder) / Phong Bạo (Storm) | `loi` | Ridge-born Thunder heir (`*loi:56`, `bloodline_awakened`) claiming Khải Lôi's blood, wielding a drumstick that hums near three sealed ridge sites while only telling his master about one — fierce, heaven-calling *Lôi Đạo · Cửu Thiên Lôi*. |
| **Nhiếp Vô Thanh** (`nhiep_vo_thanh`) | Mid · TA | **Held (Y1200)** | **Mệnh Đạo** · *Thiên Cơ* | Bói Toán (Divination) / Thiên Cơ (Heaven's Secret) | `hon` | Spirit-eyed Mistress of the Hall of Echoes ('three ears, without a sound') who knows every whisper in the south and commits quiet treason for thirty years — feeding Doãn Ngọc Hành true numbers so neither side panics into a fatal war. Information as *Mệnh Đạo · Thiên Cơ*. |
| **Ô Thiềm Tử** (`o_thiem_tu`) | Mid · TB | **Held (Y1200)** | **Độc Đạo** · *Vạn Độc* | Đan Độc (Pill Toxin) / Nọc (Venom) | `moc` | Master Black Toad (`dan_dao: 8`, `poison_proof`), Night Rain Market poisoner unknowingly dueling his own daughter Nghê Xuân Chi by mail for 150 years — and hiding a cure for Hollow Tide deviation only because it would sell too cheap. Pure *Độc Đạo*. |
| **Phương Đoạn Vũ** (`phuong_doan_vu`) | Mid · TB | **Held (Y1200)** | **Kiếm Đạo** · *Kiếm Tâm Thông Minh* | Kiếm Thể (Edge Body) / Phi Kiếm (Flying Swords) | `kiem` | One of four survivors of Kỷ Vãn Tình's doomed rear guard (`kim:80`, `sword_heart`), drilling Needle Rain volleys while writing out Kỷ's final order a line a month for Mạnh Lưu Ly — stopping right at the line that names the Head. Hard, soldierly *Kiếm Đạo*. |
| **Thạch Liên Hoàn** (`thach_lien_hoan`) | Mid · TB | **Held (Y1200)** | **Kim Đạo** · *Bách Luyện* | Thối Thể (Tempered Body) / Lò Rèn (the Forge) | `kim` | Storm-forge master (`luyen_khi: 8`, `*loi:58`) who secretly recast Mạnh Lưu Ly's glass sword a third time with a hidden flaw so it shatters if she ever raises it against her father/master — loyalty hammered into steel. |
| **Tưởng Lậu Thanh** (`tuong_lau_thanh`) | Mid · TB | **Held (Y1200)** | **Thời Đạo** · *Quang Âm* | Ngưng (Stillness) / Năm Tháng (Years) | `thoi` | Keeper of the Tower's water clock and Hall of Rules, secretly running a second clock a drop behind the first to measure whether the Tower's law or time itself is slipping by an hour a year — austere *Thời Đạo · Quang Âm*. |
| **Hứa Thanh Diêm** (`hua_thanh_diem`) | Early · TB | *Scripted* | **Vụ Đạo** · *Yên Vũ* | Mây (Clouds) | `thuy` | Smooth Rain-faction envoy passing secret mood reports to Vu Ngô Đồng in tea-leaf notes — awakens *Vụ Đạo · Mây* (Clouds: slipping out of every ambush alive) when she inherits Quan's peacemaking. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Quan Vũ Thanh's span ends and Hứa steps into the storm to carry the tea-coded peace terms between the Tower and Phượng Minh alone. |
| **Mạnh Lưu Ly** (`manh_luu_ly`) | Early · TA | **Held (Y1200)** | **Nghịch Đạo** · *Nghịch Thiên Cải Mệnh* | Nghịch Cảnh (Against the Odds) / Bất Phục (Unyielding) | `nghich` | Age 140, burning her own years through glass meridians (`*loi:66`), the only root able to hold the Tower's whole lineage — who read her dead mother's letters and knows her master is both her father and the man who left her mother to die. Blazing, defiant *Nghịch Đạo · Nghịch Thiên Cải Mệnh*! |
| **Ninh Tịch Đăng** (`ninh_tich_dang`) | Early · TB | *Scripted* | **Hồn Đạo** · *Nguyên Thần* | Hồn Hộ (Soul Ward) | `hon` | Compassionate soul-vault keeper keeping a true hidden roll of every dead lamp — awakens protective *Hồn Đạo · Hồn Hộ* the night she refuses to cut another wick. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** The night Lệ Tiêu Hồn orders her to snuff a living member's life-lamp — or she discovers his forbidden lamp for the Head — and she drops the wick shears. |

#### Thúy Vi Tông (7 Held · 5 Scripted / 12 Kết Đan)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Diêm Hải Tảo** (`diem_hai_tao`) | Late · TA | **Held (Y1200)** | **Thủy Đạo** · *Nhược Thủy* | Triều (Tides) / Giang Hà (Rivers) | `thuy` | Salty port-house mistress and gambler who has outlived every pirate she knew, hiding her pirate father's southern-islands sea chart in a false-bottomed salt chest for 400 years without sailing it — bold, brine-cured *Thủy Đạo*. |
| **Hướng Dạ Đăng** (`huong_da_dang`) | Late · TA | **Held (Y1200)** | **Quang Đạo** · *Quang Minh* | Phán Xét (Judgement) / Quang (Radiance) | `moc` | Cold Ford hawk whose quay lamp strips away concealment and denies evasion, driven by childhood vengeance for his murdered warden kin — who quietly put six Tùng Đào patrolmen under the river ice in 1172. Harsh, unforgiving *Quang Đạo* (light used as exposure, not mercy). |
| **Quyền Thanh Lam** (`quyen_thanh_lam`) | Late · TA | **Held (Y1200)** | **Thổ Đạo** · *Bất Động Sơn* | Bàn Căn (Deep Roots) / Sơn Thể (Mountain Body) | `tho` | Diligent first elder (`tho:70, moc:62`) who carries the sect's fields wherever he goes — and in 1006 quietly buried three baskets of the old ridge's soil under the new hall at Cù Thúy Bách's request so the founder's ground never left them. Grounded, faithful *Thổ Đạo*. |
| **Hoàn Cô Bách** (`hoan_co_bach`) | Mid · TA | **Held (Y1200)** | **Thể Đạo** · *Bất Diệt Thể* | Thiết Cốt (Iron Bones) / Cự Nhân (the Giant) | `moc` | Cù Thúy Bách's ridge-hardened champion (`body_tempered`) who cracks guards with roots and banner-pole — hiding the boyish terror of the valley haze where he once nearly drowned in a ditch. Iron flesh forged out of fear. |
| **Khổng Đương Quy** (`khong_duong_quy`) | Mid · TB | *Scripted* | **Đan Đạo** · *Cửu Chuyển* | Linh Điền (Spirit Fields) | `moc` | Patient herb-garden keeper replanting a dead academy's herbs as 'weeds' while Quyền quietly ploughs around them — awakens *Đan Đạo · Linh Điền* when the forgotten garden returns. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the lost Bách Thảo Viện herbs she secretly sowed across Quyền Thanh Lam's fields bloom all at once in a single spring. |
| **Lã Trác Thạch** (`la_trac_thach`) | Mid · TB | **Held (Y1200)** | **Ngọc Đạo** · *Ngọc Thanh* | Điêu Khắc (Carving) / Thuần Khiết (Purity) | `kim` | Reclusive jade-cutter and needle-smith (`luyen_khi: 7`, `kim:72, tho:44`) dreaming of a flawless jade seam to carve one seal he will never sell — quietly slipping bendable jade needles into steel batches to test the Furnace Hall's eye. Pure *Ngọc Đạo · Ngọc Thanh*! |
| **Tất Hành Vụ** (`tat_hanh_vu`) | Mid · TB | **Held (Y1200)** | **Vụ Đạo** · *Yên Vũ* | Màn Sương (Veil) / Mây (Clouds) | `moc` | Master of the Array Hall (`tran_phap: 8`, `thuy:44, moc:62`) who laid the Lotus Throne and quietly folds the lost ninth layer of Haze Walk into his granddaughter's chalk games — playful, mist-veiled *Vụ Đạo · Yên Vũ*. |
| **Biện Vãn Tình** (`bien_van_tinh`) | Early · TB | *Scripted* | **Phong Nguyệt Đạo** · *Phong Hoa Tuyết Nguyệt* | Phong (Wind) | `moc` | Pragmatic poet-envoy slipping Thúy Vi's winter drill dates to Hồ Tùng Nguyệt so patrols never meet on the ice — awakens graceful, evasive *Phong Nguyệt Đạo*. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Hướng Dạ Đăng discovers her leaked drill dates and she dances out of his cold-ford ambush without drawing blood. |
| **Dư Tục Đoạn** (`du_tuc_doan`) | Early · TB | *Scripted* | **Bồ Đề Đạo** · *Bồ Đề Bản Vô Thụ* | Từ Bi (Compassion) | `moc` | Selfless bone-setter secretly slipping high-grade wound pills into the poor's satchels — awakens pure *Bồ Đề Đạo · Từ Bi* when his quiet charity is put on trial. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Tề Tử Tô traces the missing Furnace Hall wound pills to his Green Door Day satchels and he faces discipline without regret. |
| **Lô Dã Hương** (`lo_da_huong`) | Early · TB | *Scripted* | **Thú Đạo** · *Bách Thú* | Săn (the Hunt) | `moc` | Reclusive, jealous marten-breeder (`ngan_ti`) who secretly spays every pup she sells to vassals — awakens keen-scented *Thú Đạo · Săn* on the hunt of her lifetime. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When one of her silver martens actually scents a thousand-year spirit ginseng in wild ground and she must fight rival hunters beside her pack to keep it. |
| **Nhạc Chính Hành** (`nhac_chinh_hanh`) | Early · TB | *Scripted* | **Thổ Đạo** · *Bất Động Sơn* | Trọng Lực (Gravity) | `tho` | Ridge-trained Hall of Rules master ('the Avalanche') who bends one rule a decade out of dread — awakens immovable *Thổ Đạo · Trọng Lực* when he finally faces the exception he feared. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** The day he finally stops signing Quản Ảnh Hồ's decennial exception unread and confronts what her mirror method truly does. |
| **Thiệu Thanh Đài** (`thieu_thanh_dai`) | Early · TA | **Held (Y1200)** | **Bồ Đề Đạo** · *Bồ Đề Bản Vô Thụ* | Từ Bi (Compassion) / Thiện Hạnh (Good Deeds) | `moc` | Pure-hearted true disciple (`moc:80`, `Pure-hearted`) who wins fights by keeping everyone standing with her Green Moss Mirror — and deliberately planted humble moss in the Heir's Garden so she would lose the succession and stay a healer. Luminous *Bồ Đề Đạo*. |

#### Tùng Đào Cung (5 Held · 7 Scripted / 12 Kết Đan)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Cận Tùng Hàn** (`can_tung_han`) | Late · TA | **Held (Y1200)** | **Trận Đạo** · *Phong Thủy* | Phong Thủy (Geomancy) / Hộ Trận (Ward Arrays) | `thuy` | Master of the Array Hall (`tran_phap: 8`) who broke the Cold Ford ice in 904 and listened to drowning men for an hour without opening his array — now secretly retuning his disciple's winter-war flags so they hold a patrol but snap under an army. Cold, precise *Trận Đạo*. |
| **Hồ Tùng Nguyệt** (`ho_tung_nguyet`) | Late · TA | **Held (Y1200)** | **Mộng Đạo** · *Hồ Điệp Mộng* | Mộng (Dream) / Tỉnh (Waking) | `thuy` | Beloved first elder (age 400) of the Hall of Voices whose dreams literally cultivate on the road — gently outmaneuvering Nhiếp Cô Tân by funding a spy out of his own war purse just to recover stolen books instead of war plans. Serene *Mộng Đạo · Hồ Điệp Mộng*. |
| **Bạc Hải Âm** (`bac_hai_am`) | Mid · TB | **Held (Y1200)** | **Thái Âm Đạo** · *Quảng Hàn* | Triều Tịch (Tides) / Nguyệt Tướng (Phases) | `thuy` | Reclusive keeper of Vọng Triều Các's ancient tide canon (`thuy:74`), swelling and drowning foes with lunar tides while secretly teaching the last tide at midwinter to a faster boy before walking into the sea. Deep *Thái Âm Đạo*. |
| **Bồ Hạnh Lâm** (`bo_hanh_lam`) | Mid · TB | *Scripted* | **Sư Đạo** · *Truyền Đăng* | Di Sản (Legacy) | `moc` | Humble Pill Room master breaking a thousand-year oral taboo to hide 200 recipes in his sleeves before poison takes his mind — awakens *Sư Đạo · Di Sản* (passing the lamp against oblivion). **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Khâu Hạnh Nhi reads the herb-cipher sewn inside his sleeves before his lingering poison erases the last of his 200 memorized recipes. |
| **Chử Lan Giang** (`chu_lan_giang`) | Mid · TB | *Scripted* | **Mị Đạo** · *Khuynh Thành* | Thuyết Phục (Persuasion) | `moc` | Gregarious envoy skimming vassal tea-money while nursing a sharp grudge against the Pivot's head — awakens courtly *Mị Đạo · Thuyết Phục* at her finest council coup. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When she stands before Doãn Ngọc Hành at Thạch Kiều and turns the Pivot's own polite smile into a diplomatic concession that costs them dearly. |
| **Tân Mặc Bách** (`tan_mac_bach`) | Mid · TB | *Scripted* | **Thủ Đạo** · *Thủ Hộ* | Canh Giữ (Vigil) | `moc` | Paranoid grey-pine vein warden trading ore lumps to a Pivot stonecutter for survey tokens — awakens stubborn *Thủ Đạo* holding his sect's border line. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the Pivot's survey stones try to creep across Thương Tùng Mạch and the stolen survey tokens he traded malachite for let him nail the fence shut. |
| **Thiều Lăng Ba** (`thieu_lang_ba`) | Mid · TB | **Held (Y1200)** | **Động Tĩnh Đạo** · *Tĩnh Như Xử Nữ, Động Như Thoát Thố* | Động (Motion) / Chuyển Thế (Switching Stances) | `thuy` | Named 'Walking on the Waves' (`thuy:71`), battle-hardened Lake Warden who strikes from Composed balance on deck — and flashes secret bronze-mirror truce signals across Hạo Nguyệt Hồ at dusk to a Băng Tâm skiff captain so fishermen survive the winter. |
| **Địch Kinh Lâm** (`dich_kinh_lam`) | Early · TB | *Scripted* | **Hiệp Đạo** · *Hiệp Cốt* | Chính Nghĩa (Justice) | `moc` | Loyal tiger-hunter secretly carving the six disowned men's names onto buried pine stakes — awakens defiant *Hiệp Đạo · Hiệp Cốt* when loyalty to his master collides with justice for the dead. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** The night he learns that his own hall-master Nhiếp Cô Tân signed the secret 1172 ice order and disowned the six dead patrolmen as deserters. |
| **Lịch Hương Trầm** (`lich_huong_tram`) | Early · TB | *Scripted* | **Thời Đạo** · *Quang Âm* | Năm Tháng (Years) | `thoi` | Devout Incense Hall keeper crafting the sticks that time Tùng Đào's listening — awakens delicate *Thời Đạo* the day her own hand stretches a single mortal breath. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When she catches Hầu Thiện Kế's resin trade and finally rolls one incense stick that burns a full breath beyond its allotted span. |
| **Lộ Thu Hà** (`lo_thu_ha`) | Early · TB | *Scripted* | **Nhân Quả Đạo** · *Gieo Nhân Gặt Quả* | Báo Ứng (Retribution) | `thuy` | Grieving River Hall steward logging patrol hours in her flood-book every night — awakens *Nhân Quả Đạo · Báo Ứng* the day truth calls Nhiếp Cô Tân's debt home. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When her dike-book's night patrol timings match the exact hour the six men walked onto the ice, giving her the proof to sing her son's name back onto the roll. |
| **Từ Tích Cốc** (`tu_tich_coc`) | Early · TB | *Scripted* | **Thủ Đạo** · *Thủ Hộ* | Canh Giữ (Vigil) | `moc` | Cautious granary steward quietly skimming one measure in a hundred into a secret famine cache to starve out a winter war — awakens *Thủ Đạo* keeping his sect fed and solvent. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the Coiled Root Hall demands war funds and his hidden 1% famine store lets the palace outlast winter without ever marching. |
| **Vi Thanh Âm** (`vi_thanh_am`) | Early · TA | **Held (Y1200)** | **Cầm Đạo** · *Thiên Lại* | Cầm (the Zither) / Cộng Hưởng (Resonance) | `moc` | Named 'Clear Sound', Đàm Tùng Lại's newly named heir (`moc:81`, `qin_player`) committing Tùng Đào's gravest taboo: encoding four hundred pages of the unwritten canon into zither tablature hidden inside her instrument so wisdom never dies in one head. Pure, daring *Cầm Đạo*! |

### B. Minor Sects & Vassal Houses (64 Kết Đan across 39 Sects: 40 Held / 24 Scripted)

#### Bình Thủy Môn (2 Held · 0 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Bùi Phiêu Bình** (`bui_phieu_binh`) | Late · TA | **Held (Y1200)** | **Phong Đạo** · *Thanh Phong* | Phiêu (Drift) / Lãng Du (Wanderer) | `thuy` | Named Drifting Duckweed (`*phong:58`, `thuy:74`), rescued from Vô Định's fire by Phong Ý Nhàn, master of the strait crossing who is 'always somewhere else by morning and never quite where the blow lands' — light, slippery, buoyant Phong Đạo. |
| **Lương Bạch Tần** (`luong_bach_tan`) | Early · TA | **Held (Y1200)** | **Vô Tình Đạo** · *Thái Thượng Vong Tình* | Lạnh Lùng (Cold Heart) / Cô Độc (Alone) | `thuy` | Last disciple of ruined Phiêu Bồng Quán, embittered in seclusion, deliberately sabotaging every heir Bùi names at the third-layer turn while teaching everyone else true. Her cold, deliberate refusal to let a successor pass her gate is a twisted *Vô Tình Đạo*. |

#### Chân Kim Các (1 Held · 0 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Tưởng Bách Luyện** (`tuong_bach_luyen`) | Mid · TA | **Held (Y1200)** | **Kim Đạo** · *Bách Luyện* | Tinh Kim (Refined Metal) / Lò Rèn (the Forge) | `kim` | Literally named Hundred Temperings (`Bách Luyện` — the exact *hiệu* of Kim Đạo!), Spirit-eyed assayer who burns away every borrowed buff from a foe, tragically haunted by the one lie he told to cover his granddaughter's shaved weight. |

#### Chức Hà Các (0 Held · 1 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Nhiễm Thanh Lam** (`nhiem_thanh_lam`) | Early · TB | *Scripted* | **Kỹ Đạo** · *Thiên Công* | Luyện Khí (Craft) | `thuy` | Reclusive indigo dyer perfecting a secret fast-red dye in Lam Điện's vats — awakens *Kỹ Đạo · Thiên Công* the day her colour outlives the banners that tried to swallow her pavilion. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Thân Vân Cẩm rejects the palace's sixty-year silk dowry and Nhiễm finally unveils the fast-red bolt that outlasts every palace banner. |

#### Cốc Vũ Quán (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Dương Hảo Vũ** (`duong_hao_vu`) | Mid · TA | **Held (Y1200)** | **Tứ Thời Đạo** · *Xuân Hạ Thu Đông* | Xuân (Spring: Growth & Healing) | `moc` | Abbess whose name comes from Đỗ Phủ's 'good rain that knows its season' — calling rain for farmers at the cost of her own years, secretly slipping a third of her prior's pills to keep her rival's free-rain grove alive. Pure *Tứ Thời Đạo* rooted in Spring. |
| **Thời Tri Tiết** (`thoi_tri_tiet`) | Early · TB | *Scripted* | **Nhân Quả Đạo** · *Gieo Nhân Gặt Quả* | Nợ (Debts) | `moc` | Pragmatic prior who sells rain at posted prices and secretly pledged Dương Hảo Vũ's last breath to a drought buyer — awakens *Nhân Quả Đạo* when his own ledger finally bills him. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the great drought arrives, the Thu Trì buyer calls in his deposit, and the cost of sold rain falls on his own shoulders instead of his abbess's. |

#### Củng Tinh Quán (1 Held · 0 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Tô Tinh Nghi** (`to_tinh_nghi`) | Mid · TA | **Held (Y1200)** | **Tinh Đạo** · *Tinh Hà* | Tinh Quang (Starlight) / Tinh Trận (Star Arrays) | `tho` | Prioress of the armillary, honest and impatient where her master Thẩm Bắc Thần is secretive and slow — locking foes in celestial rings and keeping a secret second star-book so the next warning is spoken in open court. |

#### Cửu Cao Phái (1 Held · 0 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Ung Hạc Minh** (`ung_hac_minh`) | Early · TA | **Held (Y1200)** | **Thú Đạo** · *Bách Thú* | Linh Khế (Spirit Bond) | `can_khon` | Rider of the crane king Thanh Điền (`*phong:76`, `beast_bonded`), fighting from the sky while her crane strikes — wanting only to bring the exhausted old cranes home from the Pivot's vein circuit. Pure sky-borne *Thú Đạo*. |

#### Dạ Quang Môn (2 Held · 0 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Hạng Dạ Bôi** (`hang_da_boi`) | Mid · TA | **Held (Y1200)** | **Đao Đạo** · *Cuồng Đao* | Huyết Đao (Blood Saber) / Cuồng Đao (Mad Saber) | `kim` | Desert raider who knelt to Băng Tâm in 1121 and never forgot the sand under his knees; his `night-glow-blood-sabre-canon` pays health for ferocious sabre cuts — a pride-scarred wolf of *Đao Đạo · Cuồng Đao*. |
| **Đồ Xích Linh** (`do_xich_linh`) | Early · TA | **Held (Y1200)** | **Huyết Đạo** · *Huyết Hải* | Huyết Giá (Blood Price) | `hoa` | Cruel, calculating red-feather blade who raids the caravans off the road, feeds captured drivers to a blood sabre, and deliberately keeps her stepson hostage at Băng Tâm so her toll stays untouched — cold, predatory *Huyết Đạo*. |

#### Hoa Cái Đường (1 Held · 0 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Úy Đan Dương** (`uy_dan_duong`) | Early · TA | **Held (Y1200)** | **Đan Đạo** · *Cửu Chuyển* | Đan Lô (the Furnace) / Cửu Chuyển (Nine Turnings) | `hoa` | Blinded by his own nine-cycle mercury pill (`dan_dao: 9`, `hoa:34`, `poison_proof`), filling his sealed room with mercury fume and secretly teaching a girl the ninth turn by smell alone — solely so someone finishes the pill and pours it into the badland sand. Haunting *Đan Đạo · Cửu Chuyển*. |

#### Hàm Nguyệt Trang (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Kiều Nguyệt Châu** (`kieu_nguyet_chau`) | Mid · TA | **Held (Y1200)** | **Thái Âm Đạo** · *Quảng Hàn* | Kính Nguyệt (Borrowed Light) / Triều Tịch (Tides) | `thuy` | Mistress of the moon-pearl lake who wraps every incoming blow in nacre and reflection before throwing the fist pearl — bargaining, reflecting, and hiding poached northern pearls under a serene lunar surface. |
| **Mục Tiềm Uyên** (`muc_tiem_uyen`) | Early · TB | *Scripted* | **Điếu Đạo** · *Hàn Giang Độc Điếu* | Hồ Lặng (Calm Lake) | `thuy` | Patient keeper of the false-moon lantern smuggling spirit fish fry out by basket each night — awakens serene *Điếu Đạo · Hồ Lặng* as the quiet preserver of living water. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the overseeded shallows die and his secret hidden pond behind Backwater Village becomes the last living home of the moon-pool spirit fish. |

#### Họa Tinh Đường (1 Held · 0 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Kỷ Ngân Chúc** (`ky_ngan_chuc`) | Mid · TA | **Held (Y1200)** | **Họa Đạo** · *Thi Họa* | Bút Pháp (Brushstroke) / Thi Quyển (Living Scroll) | `moc` | Talisman mistress (`phu_luc: 9`) who paints the Seven Stars in rain-fast soot ink that no storm can wash away — secretly holding the purified remnant of a forbidden song-ink while painting by her silver candle until it burns down. |

#### Hồng Lô Cốc (2 Held · 0 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Đồng Hồng Lô** (`dong_hong_lo`) | Late · TA | **Held (Y1200)** | **Hỏa Đạo** · *Phần Thiên* | Đan Hỏa (Pill Fire) | `hoa` | Keeper of the Red Furnace that has never cooled (`dan_dao: 9`, `hoa:84`), burning his own Nascent Soul fire-jade reserve to honour a century-old ash bargain with Băng Tâm. Where Úy Thanh Diễm walks *Đan Đạo*, Đồng walks *Hỏa Đạo*'s Pill Fire facet — pure volcanic furnace heat. |
| **Tần Tuyết Thán** (`tan_tuyet_than`) | Early · TA | **Held (Y1200)** | **Âm Dương Đạo** · *Lưỡng Nghi* | Giao Hòa (Union: Fire & Water) | `am_duong` | Named Charcoal in the Snow (`hoa:62, thuy:60`), author of the Snow Hearth Primer, bursting steam from her own Burn and secretly writing a Water main method for a Fire furnace hall. A living pioneer of *Âm Dương Đạo · Giao Hòa*! |

#### Hồng Đậu Trang (2 Held · 0 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Nghê Hồng Đậu** (`nghe_hong_dau`) | Late · TA | **Held (Y1200)** | **Mị Đạo** · *Khuynh Thành* | Mị Lực (Allure) / Mê Hoặc (Enthral) | `moc` | Gracious tea-mistress of the Red Beans of Longing whose guests never leave — tending her back garden under the charm of the second cup. She wins by making the foe *stay*, walking *Mị Đạo · Khuynh Thành* with a half-asleep sword at her hip. |
| **Nghê Xuân Chi** (`nghe_xuan_chi`) | Early · TA | **Held (Y1200)** | **Độc Đạo** · *Vạn Độc* | Nọc (Venom) / Giải Độc (Antidote) | `moc` | Reclusive gardener of the poison trellises who has secretly traded venoms and antidotes with her unknown father Ô Thiềm Tử for 150 years — waiting to inherit the manor, close the second cup, and send the charmed captives home. Pure *Độc Đạo* (paired against her mother's *Mị Đạo*). |

#### Hộ Lâm Đường (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Lục Thanh Sam** (`luc_thanh_sam`) | Late · TA | **Held (Y1200)** | **Mộc Đạo** · *Khô Vinh* | Rừng (the Forest) | `moc` | Founder of the Forest Wardens (`linh_thuc: 8`), rooted and immovable with his Asking Axe — carrying the heavy guilt of felling the Grandmother Fir in 1150 when it gave no answer, praying a single spirit seedling rises before he dies. |
| **Đằng Bích Lưu** (`dang_bich_luu`) | Early · TB | *Scripted* | **Thủy Đạo** · *Nhược Thủy* | Lưu (Flow) | `thuy` | Brave, grieving raft-master trading river pearls for spirit honey to buy her son another year — awakens *Thủy Đạo · Lưu* riding the crest of a mortal spring flood. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** Riding one last spring-flood lead raft through white water beside her fragile son Lục Lưu Mộc, turning the torrent itself into a shield. |

#### Lãng Đào Môn (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Giang Cửu Khúc** (`giang_cuu_khuc`) | Mid · TA | **Held (Y1200)** | **Thủy Đạo** · *Nhược Thủy* | Giang Hà (Rivers) / Lưu (Flow) | `thuy` | Ferry master of the Nine Bends who bends around blows and lands the anchor — carrying the bitter secret that his own greedy unauthorised toll triggered the Ferry War that burned his fleet and estranged his disciple. |
| **Thương Bạch Phàm** (`thuong_bach_pham`) | Early · TB | *Scripted* | **Thủy Đạo** · *Nhược Thủy* | Giang Hà (Rivers) | `thuy` | Brave boat-mistress building an unnamed ferry out of Đào Sa wreckage to bring Lữ Tẫn Chu home and repay Lạc Hà in free crossings — awakens *Thủy Đạo* on the water she refuses to let lie. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When she launches her secret wreck-timber ferry into the Nine-Bend current and confronts Giang Cửu Khúc over his ten years of stolen tolls. |

#### Lãnh Giang Phái (1 Held · 0 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Bồ Tọa Tuyết** (`bo_toa_tuyet`) | Late · TA | **Held (Y1200)** | **Điếu Đạo** · *Hàn Giang Độc Điếu* | Chờ (Patience) / Hồ Lặng (Calm Lake) | `thuy` | THE literal living embodiment of **Điếu Đạo · *Hàn Giang Độc Điếu*** (Lone Angler on the Cold River)! Reached Kết Đan sitting alone in the snow over a frozen river ice-hole (`Enlightened`, `lone-line-sitting-canon`), a heap of snow that answers twice. |

#### Lê Hoa Am (2 Held · 0 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Thái Lê Tuyết** (`thai_le_tuyet`) | Late · TA | **Held (Y1200)** | **Trấn Đạo** · *Trấn Thiên* | Phong Thuật (Seal Arts) / Lao Ngục (Prison) | `thuy` | Abbess of the Pear Blossom Hermitage (`buddhist_path`, `sealed-cold-sutra`) who holds foes completely still until they stop wanting to fight — keeping the seal shut on Hoắc Hàn Quang's murderous sword above the gate. |
| **Mạnh Tĩnh Chi** (`manh_tinh_chi`) | Early · TA | **Held (Y1200)** | **Tâm Đạo** · *Vấn Tâm* | Tâm Ma (Heart Demons) / Tự Vấn (Self-Questioning) | `kiem` | Oath-bound prioress of the Gate Hermitage who hears the killing sword above the seal speak to her in a man's voice every winter since 1152, and secretly slips road-maps to the men's lodge so the seal will be opened and answered — locked in *Tâm Đạo · Vấn Tâm*. |

#### Lễ Tuyền Phái (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Mai Lễ Tuyền** (`mai_le_tuyen`) | Late · TA | **Held (Y1200)** | **Tửu Đạo** · *Túy Tiên* | Ủ Rượu (Brewing) / Cuồng Hoan (Revelry) | `thuy` | Midwife who delivered Phượng Minh's head, beloved healer drowning her shame in spirit wine as she pours her founder's last eleven dead-jars into the Pivot's fine — bittersweet, brimming *Tửu Đạo · Túy Tiên*. |
| **Nhạc Thuần Nhưỡng** (`nhac_thuan_nhuong`) | Early · TA | *Scripted* | **Tửu Đạo** · *Túy Tiên* | Say Mèm (Hangover) | `thuy` | Greedy cellar master diverting pure spring wine to Kim Vạn Lý and plotting to pledge the healers' hall — awakens the sharp, costly *Say Mèm* facet of *Tửu Đạo* when his debts come due. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** On the drinking night he slips the sick-hall pledge under Mai Lễ Tuyền's seal — only to find the bitter dregs of the spring wine turning against him. |

#### Minh Loan Các (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Yến Bội Ngọc** (`yen_boi_ngoc`) | Mid · TA | **Held (Y1200)** | **Cầm Đạo** · *Thiên Lại* | Cộng Hưởng (Resonance) | `kim` | Cruel, brilliant bell-caster (`luyen_khi: 8`, `qin_player`) whose own body becomes a ward-bell rung by enemy blows, secretly casting dread war-bells from the bronze of 803's dead and tuning them by ringing them until apprentices flee — dark, resonant *Cầm Đạo*. |
| **Ngụy Trầm Âm** (`nguy_tram_am`) | Early · TB | *Scripted* | **Cầm Đạo** · *Thiên Lại* | Vô Thanh (Silence) | `kim` | Stubborn casting-master quietly losing his hearing while teaching an apprentice to pour on a cold furnace at night — awakens *Cầm Đạo · Vô Thanh* (Silence) when sound turns to pure vibration. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** The night his good ear finally goes wholly deaf, and he strikes his master Hoa Minh Hòa's unstruck bell once in the pit — hearing it purely through bone and bronze. |

#### Mục Vân Trang (2 Held · 0 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Khấu Mục Vân** (`khau_muc_van`) | Mid · TA | **Held (Y1200)** | **Thú Đạo** · *Bách Thú* | Linh Khế (Spirit Bond) / Thú Thể (Beast Body) | `tho` | Horse lord of the western plain (`*phong:64`, `beast_bonded`), riding and striking as one thread with his spirit steed Đạp Vân — silently accepting that when the old horse dies, his own life ends beside it. Noble, deeply moving *Thú Đạo*. |
| **Thôi Dương Giác** (`thoi_duong_giac`) | Early · TA | **Held (Y1200)** | **Phong Đạo** · *Thanh Phong* | Cuồng Phong (Gale) / Phiêu (Drift) | `can_khon` | Last disciple of ruined Phù Dao Quán (`*phong:72`, `pure_root_devotee`), named for Zhuangzi's ram's-horn whirlwind — secretly offering her Wind canon to Pivot vassals just to gather three Wind-born children and relight her abbey. |

#### Nam Phố Đường (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Châu Phi Vân** (`chau_phi_van`) | Mid · TA | **Held (Y1200)** | **Ấn Đạo** · *Pháp Ấn* | Hộ Ấn (Seal Wards) / Pháp Ấn (Dharma Seals) | `moc` | Devout talisman mistress (`phu_luc: 8`) who fights with nothing but paper seals, 'loses' her lord's war orders, and secretly sends unsigned ward bundles to protect Lãng Đào's ferries from fire — principled *Ấn Đạo · Pháp Ấn*. |
| **Kha Triêu Phi** (`kha_trieu_phi`) | Early · TA | *Scripted* | **Ấn Đạo** · *Pháp Ấn* | Khoái Ấn (Quick Seals) | `moc` | Ambitious diplomat who tricked his mistress into painting the Ferry War's fire talismans and keeps a blackmail record of her lost orders — awakens swift, incisive *Ấn Đạo · Khoái Ấn*. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Châu Phi Vân 'loses' a fifth war order and he finally sends his copied ledger to Lạc Hà's Vassal Hall, seizing the dusk line in open contest. |

#### Nhàn Vân Quán (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Diệp Tố Quyên** (`diep_to_quyen`) | Late · TA | **Held (Y1200)** | **Họa Đạo** · *Thi Họa* | Sơn Thủy (Landscape) / Chân Dung (Portrait) | `thuy` | Founder of Idle Cloud Abbey (`phu_luc: 8`), painting one reflected cloud a day out of the pool — who painted the lost 705 fleet vanishing into an uncharted fog bank and burned the scroll so no one else would die looking into it. Pure *Họa Đạo · Thi Họa*! |
| **Mễ Phù Vân** (`me_phu_van`) | Early · TB | *Scripted* | **Họa Đạo** · *Thi Họa* | Mặc Thú (Ink Beasts) | `thuy` | Greedy Pool House merchant doling out servants' rice by the ladle and fighting through painted guardians — awakens *Họa Đạo · Mặc Thú* when commerce turns to violence. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When he tries to seize the abbey's scroll trade from Diệp Tố Quyên and his own painted door-guardians wake in earnest to defend his counter. |

#### Nhạn Trận Môn (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Mục Hàn Nhạn** (`muc_han_nhan`) | Mid · TA | **Held (Y1200)** | **Trận Đạo** · *Phong Thủy* | Trận Pháp (Arrays) / Hộ Trận (Ward Arrays) | `tho` | Commander of the Geese Formation (`tran_phap: 7`), taking the first share of every blow his file suffers and using Cảnh Trường Thiên's 803 secret to keep his levies out of Lạc Hà's wars — iron-disciplined *Trận Đạo*. |
| **Đổng Kiên Lũy** (`dong_kien_luy`) | Early · TB | *Scripted* | **Thể Đạo** · *Bất Diệt Thể* | Đồng Bì (Bronze Skin) | `thuy` | Warlike, hard-drinking levy drummer topping up empty casks with lake water — awakens *Thể Đạo · Đồng Bì* only when a real battlefield forces him to stand sober at the drum. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When war finally spills onto Lạc Nhạn Hồ and he beats the spring-levy drum at the front rank sober for the first time in decades. |

#### Phất Y Cốc (1 Held · 0 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Thang Vô Tạ** (`thang_vo_ta`) | Mid · TA | **Held (Y1200)** | **Động Tĩnh Đạo** · *Tĩnh Như Xử Nữ, Động Như Thoát Thố* | Tĩnh Cực Sinh Động (Stillness Bursting into Motion) | `kiem` | Head of the Brushed Sleeve (`kim:86, *phong:56`), who held Tư Không Hạc Niên for three days with afterimages and silently spends his own cultivation seasons lending his Wind to a struggling pupil — striking once from stillness and vanishing. |

#### Phần Vũ Đường (2 Held · 0 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Hùng Phần Vũ** (`hung_phan_vu`) | Early · TA | **Held (Y1200)** | **Thể Đạo** · *Bất Diệt Thể* | Ngọc Tủy (Jade Marrow) / Bất Diệt Thể (Undying Body) | `hoa` | Vent-tempered brawler (`body_tempered`, `fire_tempered`, `hoa:76, tho:70`) who stands in volcanic lava, burns his feathers away, and gets back up — secretly holding Xích Thành Môn's lost body canon and writing its truth into his lease to defy the palace. |
| **Tào Tẫn Kiên** (`tao_tan_kien`) | Early · TA | **Held (Y1200)** | **Nhẫn Đạo** · *Nhẫn Nhất Thời, Phong Bình Lãng Tĩnh* | Chịu Đựng (Bear It) / Kiên Nhẫn (Patience) | `hoa` | Cruel, patient sitting-master and weiqi player who lets foes burn themselves out on his shield — quietly selling out his head's daughter and crafting a succession trap in the vent lease. Cold, iron-willed *Nhẫn Đạo*. |

#### Thiên Bảo Trai (1 Held · 0 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Khang Thiên Chùy** (`khang_thien_chuy`) | Late · TA | **Held (Y1200)** | **Kim Đạo** · *Bách Luyện* | Lò Rèn (the Forge) / Tinh Kim (Refined Metal) | `kim` | First refiner (`luyen_khi: 9`), named Thousand Hammer Strokes, who forged the working copy of Lạc Hà's treasury key, told his mistress it failed, and hid it in furnace slag to return to its rightful owner — artisan's integrity forged in *Kim Đạo · Bách Luyện*. |

#### Thu Phần Các (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Lý Hận Bích** (`ly_han_bich`) | Late · TA | **Held (Y1200)** | **Quỷ Đạo** · *U Minh* | Oán Hồn (Haunting) / Quỷ Môn (Ghost Gate) | `hon` | Founder of the Autumn Graves (`*am:72`, `tran_phap: 7`), named for Lý Hạ's verse 'blood of resentment turns to jade over a thousand years' — secretly laying unclaimed drowned villagers in jade beds to sing Khải Lôi's forbidden tribulation chants out of the earth. Unmistakable *Quỷ Đạo · U Minh*. |
| **Bào Thu Xướng** (`bao_thu_xuong`) | Early · TB | *Scripted* | **Hoàng Tuyền Đạo** · *Hoàng Tuyền Lộ* | Dẫn Hồn (Leading Souls) | `thuy` | Grieving autumn-grave singer quietly leaving the jade-bed censer unlit so unclaimed drowned villagers escape being harvested — awakens merciful *Hoàng Tuyền Đạo · Dẫn Hồn*. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the first cold wind arrives, the jade-bed count comes up short, and he sings the drowned villagers' souls free instead of into Lý Hận Bích's stone. |

#### Thải Chi Cốc (2 Held · 0 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Nghiêm Linh Chi** (`nghiem_linh_chi`) | Mid · TA | **Held (Y1200)** | **Đan Đạo** · *Cửu Chuyển* | Linh Điền (Spirit Fields) / Y Đạo (Medicine) | `moc` | Valley-mistress of the herb terraces (`dan_dao: 7`, `linh_thuc: 7`) keeping her herbs alive in her gourd and sheltering river orphans — sealing the River Hall's harsh orphan-dike contracts unread so the valley survives the winter. |
| **Diêu Tẫn Đan** (`dieu_tan_dan`) | Early · TB | **Held (Y1200)** | **Đan Đạo** · *Cửu Chuyển* | Đan Lô (the Furnace) | `hoa` | Last alchemist of fallen Lăng Tiêu Các (`dan_dao: 8`), secretly copying his dead sect's forbidden recipes onto a young apprentice's practice sheets one page a night so the flame of his old pill hall does not die with him. |

#### Thối Tinh Môn (1 Held · 0 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Cát Lưu Quang** (`cat_luu_quang`) | Early · TA | **Held (Y1200)** | **Kim Đạo** · *Bách Luyện* | Lò Rèn (the Forge) | `kim` | Last smith able to hold the Rite of the Fallen Star (`kim:80, hoa:62`, `luyen_khi: 7`), selling mountain iron as sky-iron for four centuries to keep his gate alive while trying to pass the fire to his heir before his hands fail. |

#### Trúc Thực Viên (2 Held · 0 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Ninh Trúc Thực** (`ninh_truc_thuc`) | Mid · TA | **Held (Y1200)** | **Tứ Thời Đạo** · *Xuân Hạ Thu Đông* | Luân Niên (the Turning Year) / Xuân (Spring) | `moc` | The continent's greatest spirit farmer (`linh_thuc: 9`, `moc:80, hoa:54`), forcing an ancient sixty-year bamboo grove to seed every single spring with his Fire censer — knowing the year he stops, the whole grove blooms, dies, and unleashes a century of rats. Tragic *Tứ Thời Đạo* (forcing the season out of time). |
| **Úy Thương Điền** (`uy_thuong_dien`) | Early · TA | **Held (Y1200)** | **Thủy Đạo** · *Nhược Thủy* | Vũ (Rain) / Triều (Tides) | `thuy` | Honest flood-terrace elder (`pure_root_devotee`, `thuy:66, moc:55`) who has quietly tended a backup sixty-year bamboo grove since 1150 against the day her head's forced grove collapses — patient, clear-eyed *Thủy Đạo*. |

#### Trạc Anh Đài (2 Held · 0 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Phí Nhạn Tâm** (`phi_nhan_tam`) | Mid · TB | **Held (Y1200)** | **Chưởng Đạo** · *Thiên Thủ* | Thiên Chưởng (Thousand Palms) / Nội Kình | `thuy` | Last monk of Tê Nhạn Quán (`buddhist_path`), wielding the hundred-echo palm and secretly diverting terrace grain to feed the wild geese nesting in his ruined abbey — gentle, rhythmic *Chưởng Đạo · Thiên Thủ*. |
| **Đoàn Thanh Lãng** (`doan_thanh_lang`) | Early · TA | **Held (Y1200)** | **Hiệp Đạo** · *Hiệp Cốt* | Phù Nhược (Protecting the Weak) / Chính Nghĩa (Justice) | `thuy` | Frost-coast whale-hunter (`body_tempered`, `ta-canglang-harpoon`) who refuses to sell the Old Ivory's calf to Thiên Bảo and quietly swore his life to fight for Liễu Ngư Ca, secret heir of Hàn Giang Môn — salt-soaked *Hiệp Đạo · Hiệp Cốt*. |

#### Trấn Sa Đường (0 Held · 1 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Tống Thối Kim** (`tong_thoi_kim`) | Early · TB | *Scripted* | **Kỹ Đạo** · *Thiên Công* | Luyện Khí (Refining) | `kim` | Quiet Pavilion sword-smith tempering every tenth war blade a hair too soft to sabotage his head's war — awakens *Kỹ Đạo · Thiên Công* in the single flawless blade he refuses to give to war. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** The day his sabotaged war-order blades shatter in Viên Cô Yên's first skirmish and he draws the one true, unblemished blade he forged for peace. |

#### Tầm Kiếm Đường (0 Held · 1 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Sài Mộ Kiếm** (`sai_mo_kiem`) | Early · TB | *Scripted* | **Si Đạo** · *Si* | Si Mê (Infatuation) | `kiem` | Arrogant sword-teacher humiliated by Tư Không Hạc Niên in three passes in 1130, now sending unsigned insults in his pupil's name — not pure *Kiếm Đạo*, but wounded, petty *Si Đạo* (Obsession with one lost duel). **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Tư Không Hạc Niên finally walks up to Tầm Kiếm Đường in answer to the forged insults and Sài faces him for the second duel. |

#### Vân Khởi Quán (0 Held · 2 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Kha Thủy Cùng** (`kha_thuy_cung`) | Mid · TB | *Scripted* | **Thiền Đạo** · *Minh Tâm* | Thệ Nguyện (Vows) | `kim` | Just, stubborn prior covering missing lamp oil out of his own stipend — awakens *Thiền Đạo · Thệ Nguyện* when his vow to shelter the novices is tested by a Great Sect. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Thúy Vi finally learns of the abbey's secret yearly readings of the Empty Mountain Sutra and he stands alone in the doorway to take the fault. |
| **Lãnh Xuân Giản** (`lanh_xuan_gian`) | Early · TB | *Scripted* | **Ngọc Đạo** · *Ngọc Thanh* | Khúc Xạ (Refraction) | `tho` | Greedy mica-keeper quietly selling clear panes to Thúy Vi silver while hiding the last pure seam — awakens *Ngọc Đạo · Khúc Xạ* behind her Cloud Mother Mirror. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When abbot Tống Tọa Vân passes and she opens the last hidden clear-mica seam, turning crystal panes into refracting mirror-wards. |

#### Vũ Linh Đường (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Chung Tàn Hưởng** (`chung_tan_huong`) | Late · TB | *Scripted* | **Quang Đạo** · *Quang Minh* | Thự Quang (First Light) | `hoa` | Humble retired founder's son buying blue lamp oil with tea-table silver — awakens quiet, luminous *Quang Đạo* the night his father's blue flame burns again. **Awakening (`on_na_breakthrough` — NA breakthrough (or story event)):** The night Ân Thanh Linh's hidden bell line falls and he finally lights his father's blue lamp with smuggled oil before someone who can see its true colour. |
| **Ân Thanh Linh** (`an_thanh_linh`) | Mid · TA | **Held (Y1200)** | **Vực Đạo** · *Lĩnh Vực* | Triển Vực (Unfolding) / Vực Áp (Domain Pressure) | `moc` | Paranoid, brilliant mistress (`tran_phap: 7`, `luyen_khi: 6`) who turned all of Thu Trì Thành's walls into a counter-listening bell domain tuned to the Hall of Echoes' spies — now melting every third ward-bell to keep pouring. Acoustic *Vực Đạo · Lĩnh Vực*! |

#### Vạn Hác Viện (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Hà Thính Tùng** (`ha_thinh_tung`) | Late · TA | **Held (Y1200)** | **Cầm Đạo** · *Thiên Lại* | Vô Thanh (Silence) / Cầm (the Zither) | `can_khon` | The only living master to play the Ten Thousand Ravines Zither Canon to its end (`*phong:60`, `moc:74`), lulling foes into stillness and ending fights with *The Monk's Rest* — who heard the pines' secret canon inside Vi Thanh Âm's tablature and chose silence. Sovereign of *Cầm Đạo*'s Silence facet. |
| **Cù Đồng Mộc** (`cu_dong_moc`) | Early · TB | *Scripted* | **Kỹ Đạo** · *Thiên Công* | Luyện Khí (Craft) | `kim` | Obsessive last zither-maker carving a secret replica so the 1011 original can be buried with him — awakens *Kỹ Đạo · Thiên Công* at the birth of a peerless instrument. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When his secret storm-pine twin of the 1011 zither finally rings with the exact timber of the original under his bare knuckles. |

#### Vọng Triều Đường (1 Held · 1 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Ôn Thủ Đăng** (`on_thu_dang`) | Mid · TA | **Held (Y1200)** | **Thủ Đạo** · *Thủ Hộ* | Canh Giữ (Vigil) / Thuẫn Tường (Shield Wall) | `thuy` | Keeper of the gulf's unsleeping lamp-chain (`tran_phap: 8`) — haunted for 287 years because he sold winter lamp-oil to a wrecker in 913 and drowned his sworn brother in a storm tide, still rendering oil each autumn to buy the wrecker's line off his coast. Guilt-forged *Thủ Đạo · Thủ Hộ*. |
| **Chân Định Lan** (`chan_dinh_lan`) | Early · TA | *Scripted* | **Thổ Đạo** · *Bất Động Sơn* | Trần Bích (Dust Wall) | `tho` | Pragmatic storm-ward elder lobbying Phàn Vọng Hải to build gulf sea-walls over Ôn Thủ Đăng's head — awakens *Thổ Đạo · Bất Động Sơn* standing ankle-deep in a hurricane surge. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the next century-storm tide surges into the gulf and she plants her Breakwater Seal in the surf to hold the sea back by main force. |

#### Vụ Ẩn Môn (0 Held · 1 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Triều Ngũ Lang** (`trieu_ngu_lang`) | Early · TB | *Scripted* | **Hiệp Đạo** · *Hiệp Cốt* | Phù Nhược (Protecting the Weak) | `moc` | Former robber-captain learning his letters from a child's primer at night so he can die keeping the road safe — awakens rough-hewn *Hiệp Đạo* on the road he redeemed. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the boy Ký Thất Lộ — whom he carried out of a bandit raid — grows up and comes for his blood, and Triều stands in the road with his axe lowered. |

#### Xuyên Lâm Môn (2 Held · 0 Scripted / 2)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Phí Thoa Y** (`phi_thoa_y`) | Late · TA | **Held (Y1200)** | **Nhẫn Đạo** · *Nhẫn Nhất Thời, Phong Bình Lãng Tĩnh* | Kiên Nhẫn (Patience) / Âm Ỉ (Slow Burn) | `moc` | The Road Mother (`xl-straw-cape`, `xl-guide-lamp`), never hurrying, keeping the rain-forest roads open while holding Thính Vũ's tempting three-year-old offer to make her head unanswered in her pocket — weatherproof, enduring *Nhẫn Đạo*. |
| **Úc Diệp Thanh** (`uc_diep_thanh`) | Early · TA | **Held (Y1200)** | **Lôi Đạo** · *Cửu Thiên Lôi* | Lôi Thể (Thunder Body) / Thiểm Điện (Lightning) | `loi` | Stubborn, honest staff-fighter (`*loi:58`, `body_tempered`) carrying untaught Thunder in his root — sneaking into his own mines while the Tower drills above, following subterranean drumming toward Hầu Xuân Lôi's sealed vault. Untamed *Lôi Đạo*. |

#### Yên Quang Các (1 Held · 0 Scripted / 1)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Diêm Tử Tô** (`diem_tu_to`) | Mid · TA | **Held (Y1200)** | **Đan Đạo** · *Cửu Chuyển* | Hàn Đan (Cold Pill) / Y Đạo (Medicine) | `moc` | Co-founder (`dan_dao: 9`) who has not lit a furnace since 1150, keeping his Cold Furnace unlit and gathering healing he will not spend — paralyzed by fear of learning whether his dead partner asked Lạc Đan Thanh for the herb that killed her. Grief-stilled *Đan Đạo · Hàn Đan*. |

### C. Unaffiliated — Hermits, Clans, Market Folk & Demonic Figures (14 Held · 11 Scripted / 25 Kết Đan)

| Cultivator | Stage / Tier | Start State | Assigned Đạo · *Hiệu* | Facet | Alpha | Rationale & Awakening Trigger |
|---|---|---|---|---|---|---|
| **Giản Thu Địch** (`gian_thu_dich`) | Late · TB | **Held (Y1200)** | **Phong Nguyệt Đạo** · *Phong Hoa Tuyết Nguyệt* | Phong (Wind) / Tuyết (Snow) | `thoi` | Wind-rooted flute hermit (`*phong:64`) who kept her dead master's abode shut for 340 years, cutting foes in the rests of the falling-plum tune — and playing the second flute's part through the locked door each night until the flute inside began answering in an unknown tune. Ghostly *Phong Nguyệt Đạo*. |
| **Hám Tàn Chung** (`ham_tan_chung`) | Late · TA | **Held (Y1200)** | **Hoàng Tuyền Đạo** · *Hoàng Tuyền Lộ* | Di Ngôn (Last Words) / Dẫn Hồn (Leading Souls) | `hon` | The honest soul pedlar who buys the last breaths of the dying and keeps an immaculate ledger — hiding the single unwritten entry inside his cracked bell: his own mother's breath, taken without asking in 1097. Literally *Hoàng Tuyền Đạo · Di Ngôn*! |
| **Khâu Bạch Thủ** (`khau_bach_thu`) | Late · TA | **Held (Y1200)** | **Cô Đạo** · *Thiên Sát Cô Tinh* | Độc Hành (Walking Alone) / Vô Môn Phái (No Sect) | `tho` | Spirit-eyed, poison-proof ruin-digger (age 310), the ONLY man to walk to the heart of Chiết Kích Nguyên's miasma and come back alive — who saw Lạc Hà's sunset-cloud stones and the dropped blue sword among the bones, touched nothing, and walks utterly alone. *Cô Đạo · Thiên Sát Cô Tinh*. |
| **Khuyết Vãn Hà** (`khuyet_van_ha`) | Late · TB | *Scripted* | **Độc Đạo** · *Vạn Độc* | Đan Độc (Pill Toxin) | `moc` | Callous hermit alchemist (`dan_dao: 8`, `moc:66, hoa:50`) secretly dosing a neighbour's morning gruel to solve her master's fatal pill — awakens cold, clinical *Độc Đạo · Đan Độc*. **Awakening (`on_na_breakthrough` — NA breakthrough (or story event)):** When her secret cassia dosing of Phàn Đỗ Nhược finally proves what killed her master Cao Đan Hà — and she opens the sealed abode. |
| **Kim Vạn Lý** (`kim_van_ly`) | Late · TA | **Held (Y1200)** | **Hồng Trần Đạo** · *Vạn Trượng Hồng Trần* | Thế Gian (the Mortal World) / Duyên Phận (Bonds) | `kim` | Richest merchant of the western plains (`kim:76, tho:60`, `buried-vault-coin-canon`) who runs on secret credit and *loses bets to sect heads on purpose* as untraceable political gifts — fighting with coins and buried vaults, mastering the mortal world's currents via *Hồng Trần Đạo*. |
| **Lạc Đan Thanh** (`lac_dan_thanh`) | Late · TA | **Held (Y1200)** | **Đan Đạo** · *Cửu Chuyển* | Cửu Chuyển (Nine Turnings) / Đan Lô | `hoa` | Pigment-grinder's son (`hoa:80, moc:56`, `dan_dao: 8`) whose very failures come out as priceless pills — hoarding the last Peach Spring kernel and secretly infusing desperate breakthrough pills with Hám Tàn Chung's bought soul-threads. Brilliant, amoral *Đan Đạo*. |
| **Tra Hàm Tuyền** (`tra_ham_tuyen`) | Late · TB | **Held (Y1200)** | **Phệ Đạo** · *Thôn Thiên* | Thôn (Swallow: Drain Linh Lực) / Đói (Hunger) | `thuy` | Văn Hải Khô's embittered disciple carrying the old `hollow-tide-scripture`, drinking village wells dry and sitting on the lip for three days to watch what the children do — planning to drain Tình Sa's bitter well and ask Mạnh Dạ Vũ what his master ate on his last night. Parched, ravenous *Phệ Đạo · Thôn Thiên*! |
| **Đồ Liệt Cơ** (`do_liet_co`) | Mid · TA | **Held (Y1200)** | **Nghịch Đạo** · *Nghịch Thiên Cải Mệnh* | Nghịch Cảnh (Against the Odds) / Vượt Cấp | `nghich` | Last chief of the Hắc Phong rogues (`*loi:34`), who cut the escape rope in 940 to save eleven men and accidentally saved her brother inside the stockade — outlaw thunder-hook fighter surviving 295 years hunted on the Pivot road. Fierce *Nghịch Đạo*. |
| **Giả Hồi Xuân** (`gia_hoi_xuan`) | Mid · TA | **Held (Y1200)** | **Sinh Tử Đạo** · *Sinh Diệt* | Sinh (Life) / Ranh Giới (the Threshold) | `moc` | Apricot-blossom healer (`moc:78, thuy:60`, `dan_dao: 7`) who tastes every new poison Ô Thiềm Tử invents to cure the incurable — blue-lipped, holding 150 years of venom down with her own needles, trading 260 years of lifespan to drag strangers back from death's door. Heroic *Sinh Tử Đạo*. |
| **Khấu Thiên Tứ** (`khau_thien_tu`) | Mid · TA | *Scripted* | **Hiệp Đạo** · *Hiệp Cốt* | Du Hiệp (Wandering Hero) | `moc` | Pragmatic robber-chief who spared a six-year-old boy in 1190 and longs to sit across one last fire from his sworn brother Triều — awakens outlaw *Hiệp Đạo · Du Hiệp*. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Ký Thất Lộ finally climbs Bobtail Ridge for vengeance and Khấu lowers his lynx-bone axe a second time to let the boy try. |
| **Khoái Thiết Ưng** (`khoai_thiet_ung`) | Mid · TB | **Held (Y1200)** | **Sát Đạo** · *Tu La* | Chiến Liên (Battle Streak) / Huyết Hải Tu La | `kim` | Blood-sabre duelist on Hắc Ưng Phong letting defeated climbers bleed into the peak's rock while secretly cheating with a Darkness stone chip in his hilt — savage, predatory *Sát Đạo*. |
| **Ôn Trọng Lương** (`on_trong_luong`) | Mid · TA | *Scripted* | **Thổ Đạo** · *Bất Động Sơn* | Sơn Thể (Mountain Body) | `tho` | Ambitious toll-lord of Song Kiều ('the Heavy Beam') hiding a cracked bridge pillar behind fresh plaster — awakens *Thổ Đạo* the day he must *become* the pillar he faked. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When a loaded ore cart finds the flood-cracked eastern pillar of his north bridge and he literally holds the span up with his own Earth body until the rebuild holds. |
| **Thư Vấn Triều** (`thu_van_trieu`) | Mid · TB | *Scripted* | **Hư Thực Đạo** · *Hư Hư Thực Thực* | Hư Thực Tương Sinh (Empty Becomes Full) | `thuy` | Mạc Quy Khư's ferryman writing forged annual answers while the Hóa Thần sage sleeps — awakens uncanny *Hư Thực Đạo · Hư Thực Tương Sinh* when a lie spoken by the gate becomes truth. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the invented answer he gave Cam Thủ Nguyện about her son's lost boat improbably comes true — or someone finally asks *him* a question in his own name. |
| **Triệu Huyết Y** (`trieu_huyet_y`) | Mid · TA | **Held (Y1200)** | **Huyết Đạo** · *Huyết Hải* | Huyết Giá (Blood Price) / Xuất Huyết (Bleeding) | `hon` | Demon-seeded last disciple of Mặc Huyết Sinh (`*am:68`), wearing the Blood-Red Robe, draining foes with Hollow Tide and hunting her dead master's Blood-Ink abode — while accidentally beginning to teach Băng Tâm's young disciple honestly because she's lonely. Visceral *Huyết Đạo · Huyết Hải*. |
| **Từ Bỉnh Quyền** (`tu_binh_quyen`) | Mid · TA | **Held (Y1200)** | **Nhân Quả Đạo** · *Gieo Nhân Gặt Quả* | Nợ (Debts) / Báo Ứng (Retribution) | `kim` | Mistress of the Từ counting house ('Holds the Steelyard') who pays for every exchange in a fight and expects exact change — holding enough paper to ruin Kim Vạn Lý yet sparing him because a grateful sect head's debtor is worth more standing. Crisp, unsentimental *Nhân Quả Đạo*. |
| **Bào Tế Hải** (`bao_te_hai`) | Early · TA | *Scripted* | **Thủy Đạo** · *Nhược Thủy* | Giang Hà (Rivers) | `thuy` | Stubborn Yên Ba shipwright building southern-water hulls in secret just to earn a berth on the first voyage back to the southern islands since 705 — awakens *Thủy Đạo* on open blue water. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Diêm Hải Tảo finally unfurls her father's 400-year-old southern chart and Bào sails his deep-keeled copper-sheathed hull past the uncharted reef. |
| **Hỗ Tế Xuyên** (`ho_te_xuyen`) | Early · TA | *Scripted* | **Thâu Đạo** · *Diệu Thủ* | Trộm Bảo (Steal Treasures) | `thuy` | `pill_fed` port merchant smuggling Lạc Đan Thanh's counterfeit pills in hidden holds under Thúy Vi's seal — awakens slippery *Thâu Đạo* only when forced to outrun exposure. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Yên Ba's port house moves to weigh his cousin's books against his secret holds of counterfeit Thúy Vi pills and he ghosts the whole fleet out on the fog tide. |
| **Liêu Thính Kim** (`lieu_thinh_kim`) | Early · TB | *Scripted* | **Kỹ Đạo** · *Thiên Công* | Giám Bảo (Appraisal) | `kim` | Deceitful bronze appraiser swindling farmers out of unearthed bells — awakens *Kỹ Đạo · Giám Bảo* the moment greed yields to genuine awe before a complete ancient chime-set. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the farmer who ploughed up the great Cửu Thiều bell calls in a second appraiser and Liêu hears the complete bell-set ring together in one room. |
| **Lục Thương Lẫm** (`luc_thuong_lam`) | Early · TA | *Scripted* | **Nhân Quả Đạo** · *Gieo Nhân Gặt Quả* | Nghiệp (Karma) | `moc` | `pill_fed` landlord who bought his canon with drought-profiteered rice and paid for rain on his own fields alone — awakens heavy, unavoidable *Nhân Quả Đạo · Nghiệp* when his harvest turns bitter. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When Cốc Vũ's prior's second receipt book leaks — exposing the bribed drought rain that killed three Thiều children — and the tenants' reckoning arrives at his granary. |
| **Phàn Cổ Đăng** (`phan_co_dang`) | Early · TA | *Scripted* | **Trận Đạo** · *Phong Thủy* | Động Phủ (Cave Dwelling) | `thuy` | Licensed frost-coast ruin-digger planning to send a Fire-rooted girl into the deadly hall that killed her partner — awakens *Trận Đạo · Động Phủ* unlocking the dead hall's core. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** Inside the scorching fire hall of Băng Hỏa Môn, when she must crack the ancient tomb-lock herself to bring Thiệu Tàn Đăng's bones back to the ice. |
| **Sào Ẩn Lan** (`sao_an_lan`) | Early · TA | **Held (Y1200)** | **Ám Đạo** · *Dạ Hành* | Ẩn (Hiding) / Bóng Tối (Darkness) | `hon` | Disgraced keeper of Hidden Orchid Gorge (`*am:54`), sheltering karst children whose Darkness wakes and writing a gentle Darkness art that dims and lulls rather than kills — secretly drinking small draughts from her own village at night so the children stay innocent. Redemptive *Ám Đạo · Dạ Hành*. |
| **Tạ Cựu Đường** (`ta_cuu_duong`) | Early · TA | **Held (Y1200)** | **Mộng Đạo** · *Hồ Điệp Mộng* | Thực Mộng (Dream into Real) / Mộng Cảnh (Dreamscape) | `moc` | Proud clan head fighting with brush and fan who has written BOTH sides of his clan's correspondence with the vanished Vương house in two hands for forty years so his kin never learn they are alone in the world — living inside a scholarly *Mộng Đạo · Hồ Điệp Mộng*! |
| **Tiêu Thừa Âm** (`tieu_thua_am`) | Early · TA | *Scripted* | **Hiếu Đạo** · *Ẩm Thủy Tư Nguyên* | Tổ Tiên (Ancestors) | `thuy` | Stubborn clan patriarch letting his grandson build an entire grievance-lodge on a lie about why the abbess shut the gate — awakens bittersweet *Hiếu Đạo* facing his father's old cave. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** When the Hòe Âm dispute finally cracks open the gate of Lê Hoa Am and he stands inside the cave his father saw a century ago. |
| **Trịnh Chu Sa** (`trinh_chu_sa`) | Early · TB | *Scripted* | **Ấn Đạo** · *Pháp Ấn* | Pháp Ấn (Dharma Seals) | `moc` | Bitter, expelled Nam Phố talisman-seller peddling his daughter's wards at double price — awakens *Ấn Đạo* only when pride breaks and he reclaims his own brush. **Awakening (`on_kd_late_or_na` — KD Late / NA breakthrough (or story event)):** The day his daughter Trịnh Hồng Tiên discovers he has been selling her finest wards under his own name — forcing him to paint a true master-seal by his own hand or lose her. |
| **Vệ Văn Cơ** (`ve_van_co`) | Early · TA | **Held (Y1200)** | **Trận Đạo** · *Phong Thủy* | Trận Pháp (Arrays) / Phù Lục (Talismans) | `tho` | Củng Tinh Quán's runaway formation-master for hire (`tran_phap: 8`, `tho:74, kim:60`), carrying portable formations wherever he is paid to stand — yet refusing to unmake his master Thẩm Bắc Thần's failing barrow wards at Vạn Cốt Trủng for any price. Masterful *Trận Đạo*. |

---

## 6. Clean Engine Wiring Design (When Approved)

The existing `CastBuilds.make()` (`src/gameplay/world/cast_builds.gd:118-123`) and `DaoWay.npc_roll_way()` (`src/gameplay/dao/dao_way.gd:1791`) already support authored `ways_unlocked` and `roll_dao_way: false`. To support **scripted future awakenings** cleanly:

1. **Held at Year 1200 (`133` characters):** Store `ways_unlocked: ["<alpha_way_id>"]` (plus `canonical_dao: "<way_id>"` and `dao_facet: "<facet>"` for Phase D migration) in `cast_builds`.
2. **Scripted Awakening (`69` Kết Đan):** Store `ways_unlocked: []`, `roll_dao_way: false`, and `scripted_dao: { "way_id": "<way_id>", "alpha_way_id": "<alpha_way_id>", "facet": "<facet>", "trigger": "on_kd_late_or_na" | "on_na_breakthrough" }` on their cast record.
3. **Runtime Awakening Hook (`WorldTicker` / `DaoWay`):** When a cast NPC with `ways_unlocked.is_empty()` and a non-empty `scripted_dao` advances stage/realm (`on_kd_late_or_na` → KD stage `>= 2` or realm `>= 3`; `on_na_breakthrough` → realm `>= 3`) or triggers a bound story event, grant `scripted_dao.alpha_way_id` (or `way_id` once in `dao.json`) directly and log the WorldDB `"npc_dao_way"` fact — zero random Way drift.

---

## 7. Optional Original Authorship: 3 New Ways Suggested by the Cast

1. **Đăng Đạo · *Thủ Đăng* (The Lamp — Keeping the Flame)** — *No root req.* Captures the continent's omnipresent soul lamps, lighthouses, burial lamps, and quay lamps (natural fits: **Ôn Thủ Đăng**, **Hướng Dạ Đăng**, **Ninh Tịch Đăng**, **Chung Tàn Hưởng**).
2. **Hải Đạo · *Thương Hải* (The Vast Sea — Tides, Hulls & Salt)** — *Needs Water ≥ 30.* Captures the frost-coast and southern-islands captains, whale-hunters, and lost-fleet seekers (**Bùi Phiêu Bình**, **Diêm Hải Tảo**, **Đoàn Thanh Lãng**, **Bào Tế Hải**, **Bạc Hải Âm**).
3. **Mặc Đạo · *Mặc Vận* (Ink & Ledger — Words Written That Bind)** — *No root req.* Captures the continent's obsession with ledgers, ciphers, seals, and forbidden ink (**Sử Ngưng Mặc**, **Kỷ Ngân Chúc**, **Châu Phi Vân**, **Tạ Cựu Đường**).
