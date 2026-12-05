# Acts I–VI Complete Session Synopsis — Storylines, Living-World Arcs & Design Goals (2026-12-05)

**Campaign Span:** *Acts I–VI Living-World Content & Systems Expansion* (*Vạn Đạo Trường Sinh* / *Ten Thousand Daos*)  
**Date:** 2026-12-05  
**Scope:** Ground-truth design & narrative reference synthesized directly from merged live datasets ([`events_stories.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/events_stories.json), [`world_scripted_events.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/world_scripted_events.json), [`cast_life_events.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/cast_life_events.json), [`events_hooks.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/events_hooks.json), [`quest_templates.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/quest_templates.json), [`npc_dialogue_lines.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/npc_dialogue_lines.json), [`world_place_lore.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/world_place_lore.json), [`world_history.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/world_history.json)) and all six staging packs (`design/world/depth/{overnight,act2,act3,act4,act5,act6}_2026_12_05/`).  
**Editorial Purpose:** Serves as the master narrative map for Acts I–VI AND the zero-overlap batching handoff for **Task 7** (`68` session stories / `243` authored events partitioned into `5` balanced editorial polish batches).

---

## 1. Executive Overview & Acts I–VI Progression Arc

Over six sequential acts, the continent of *Ten Thousand Daos* (*Vạn Đạo Trường Sinh*) evolved from a static historical snapshot at Year 1200 into a **150-year autonomous living cultivation world (`Y1200–Y1350`)** where generations visibly age, romance and rivalries culminate in *Đạo Lữ* vows, sects wage wars or sign dynastic treaties, spiritual qi ebbs and awakens across regions, and NPCs live autonomous lives that react to the player without ever overriding player agency.

### Act-by-Act Design Progression

| Act | Campaign Pillar | What Was Added | Overarching Design Goal |
|---|---|---|---|
| **Act I** | *Chronicle of the New Era* ([Report](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/overnight-content-depth-2026-12-05.md)) | `ScriptedWorldEvents` engine + 3-phase portrait aging (`p0 → __p1 → __p2`); `16` aging Young Seeds (`48` portraits) + `16` Heroines (`20` portraits); `48` scripted milestones (`Y1204–Y1268`, `144` branches); `20` Phase-1 stories (`71` events); `36` hooks; `36` deepened places; `18` pre-1200 era chronicles (`N-era-01..18`). | Establish long-horizon temporal momentum and emotional attachment: give the player peers who visibly grow up across 60+ years and memorable heroines who reject passive tropes across every Great Sect and rogue path. |
| **Act II** | *Hundred Sects Contending & Beauties of the Dao* ([Report](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/act2-content-depth-2026-12-05.md)) | `22` Phase-2 romance/`dao_lu`, cross-heroine, and grown-seed sequel stories (`74` events); `18` existing young standouts upgraded to 3-phase aging (`36` image-conditioned portraits, `36` scripted arcs `Y1212–Y1285`, `18` hooks); `43` middle-sect continental push (`16` new casts, `48` ties, `24` crises `Y1208–Y1345`, `100` deepened places, `24` hooks, `12` chronicles `N-mid-01..12`). | Deliver intimate relationship payoffs (`dao_lu` or sworn-rival closures), elevate legacy Year-1200 youth so the original roster ages beside newcomers (`34` full 3-phase characters), and extend continental life to a 150-year horizon where the `43` middle sects matter. |
| **Act III** | *The Connected Web* ([Report](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/act3-connected-world-2026-12-05.md)) | Systemic world ripples (`sect_relations`, `market_shock`, `reveal_places`, `place_scar`) wired onto `43` scripted events / `116` branches (both baseline `default` and player-agency); reactive `DialogueVoice` + `InteractionService` (8-season continental news + organic rumors); `+180` cross-sect ties (`50/50` sects); `10` multi-sect ensemble sagas (`38` events); `20` crisis hooks; `12` world-connected quest templates; `+24` `person_lines`, `36` `world_flag_lines`, `24` `bond_lines`, `40` `regional_rumours`. | Break siloed narrative bubbles: make events physically alter diplomacy, prices, and spiritual land qi; make NPCs across all 20 regions gossip about crises and player bonds; and let heroines and seeds from rival sects share the same stage. |
| **Act IV** | *Living Cast* ([Report](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/act4-living-cast-2026-12-05.md)) | Autonomous `CastLifeEngine` in `WorldTicker` S8 (`66` featured cast); `16` timed & pool-refill cast arrivals (`12F + 4M`, `Y1214–Y1295`, `16` portraits); `8` authored 3-stage NPC-to-NPC courtship arcs (`24` stages) guarded by hard `is_player_courting` lock; `36` autonomous scenarios (`12` expedition, `10` war, `8` cultivation, `6` bond); `+28` hooks; `+16` arrival `person_lines`; `+24` `world_flag_lines`. | Give named NPCs genuine off-screen agency between milestones—exploring ruins, fighting in sect wars, forming organic ties, and courting peers—while continuously replenishing the cast with next-generation arrivals across a 100-year playthrough. |
| **Act V** | *Grand Geopolitics, World Eras & Mythic Phenomena* ([Report](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/act5-geopolitics-and-world-eras-2026-12-05.md)) | `6` geopolitical mutations (`sect_diplomacy`, `sect_war_start`/`end`, `trade_partnership`, `royal_marriage`, `vassal_loyalty`) + `3` macro era mutations (`region_qi_shift`, `great_project_start`, `technique_dissemination`); `+60` scripted events (`+180` branches, `Y1208–Y1346`: `24` Geopolitics, `20` World Eras/Wonders/Qi, `16` Mythic Phenomena); `+40` playable hooks; `+60` `world_flag_lines` (`wfl_61..120`). | Elevate the world from personal drama to macro-historical epochs: player-mediable sect wars, dynastic alliance marriages, regional Golden Ages and Great Droughts, Great Wonder construction, technique revolutions, and *Thiên Địa* Qi awakenings—all under strict MoneyLedger Formula H conservation. |
| **Act VI** | *Grand Weave — Full-Cast Voices, Arrival Stories & Era Sagas* | `16` new stories (`60` events: `8` Arrival Romance/Dao stories `story_arr_01..08` + `8` Act V World-Era & Mythic Sagas `story_a5_01..08`); `+4` cross-gen courtship arcs (`court_09..12`, `12` total / `36` stages); `+24` deep-weave autonomous scenarios (`60` total: `12` Act V-reactive, `6` multi-part sequels, `6` cross-gen arrival encounters); `+12` hooks; `+12` era quest templates; `+42` `person_lines` (`90` total); `+42` `bond_lines` (`66` total); `+40` `regional_rumours` (`80` total). | Close every narrative loop across the 150-year simulation: turn Act IV arrivals into full romanceable protagonists, let the player step inside Act V's biggest Wonders/Calamities/Phenomena as interactive sagas, give every major figure a bespoke voice and bond gossip, and crown the century with an elegiac Y1340+ epilogue. |

### Cumulative Acts I–VI Living-World Totals

| Domain / System | Pre-Session Baseline | Act I | Act II | Act III | Act IV | Act V | Act VI (Live Final) | Session Delta |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| **Stories (`events_stories.json`)** | `92` | `112` | `134` | `144` | `144` | `144` | **`160`** | **`+68`** |
| **Story Events (`events_stories.json`)** | `128` | `199` | `273` | `311` | `311` | `311` | **`371`** | **`+243`** |
| **Scripted World Events / Branches (`Y1204–Y1346`)** | `0` / `0` | `48` / `144` | `108` / `324` | `108` / `324` | `108` / `324` | `168` / `504` | **`168` / `504`** | **`+168` / `+504`** |
| **World-Mutating Scripted Events / Branches** | `0` / `0` | `0` / `0` | `0` / `0` | `43` / `116` | `43` / `116` | `103` / `296` | **`103` / `296`** | **`+103` / `+296`** |
| **Autonomous `CastLifeEngine` Scenarios** | `0` | `0` | `0` | `0` | `36` | `36` | **`60`** | **`+60`** |
| **Authored 3-Stage NPC Courtship Arcs / Stages** | `0` / `0` | `0` / `0` | `0` / `0` | `0` / `0` | `8` / `24` | `8` / `24` | **`12` / `36`** | **`+12` / `+36`** |
| **Timed & Pool-Refill Next-Gen Arrivals (`Y1214–Y1295`)** | `0` | `0` | `0` | `0` | `16` | `16` | **`16`** | **`+16`** |
| **Interactive Hook Templates (`events_hooks.json`)** | `395` | `431` | `473` | `493` | `521` | `561` | **`573`** | **`+178`** |
| **World-Connected Quest Templates (`quest_templates.json`)** | `42` | `42` | `42` | `54` | `54` | `54` | **`66`** | **`+24`** |
| **Bespoke `person_lines` (VI & EN)** | `8` | `8` | `8` | `32` | `48` | `48` | **`90`** | **`+82`** |
| **Reactive `bond_lines` (VI & EN)** | `0` | `0` | `0` | `24` | `24` | `24` | **`66`** | **`+66`** |
| **Reactive `world_flag_lines` (VI & EN)** | `0` | `0` | `0` | `36` | `60` | `120` | **`120`** | **`+120`** |
| **Organic `regional_rumours` (`20/20` regions, VI & EN)** | `0` | `0` | `0` | `40` | `40` | `40` | **`80`** | **`+80`** |
| **Deepened Places (`world_place_lore.json`, `20/20` regions)** | `0` *(1,494 base)* | `36` | `136` | `136` | `136` | `136` | **`136`** *(1,494 total)* | **`+136`** |
| **Historical Chronicles (`world_history.json`)** | `979` | `997` | `1,009` | `1,009` | `1,009` | `1,009` | **`1,009`** | **`+30`** |
| **Authored Cast (`world_history.json` + Live Arrivals)** | `1,945` (`1,784` liv.) | `1,977` (`1,816`) | `1,993` (`1,832`) | `1,993` | `1,993` + `16` arr. | `1,993` + `16` arr. | **`2,009`** (`1,993` + `16`) | **`+64`** (`+48` Y1200 + `16` arr.) |
| **Authored Relationship Ties (`world_history.json`)** | `2,072` | `2,168` | `2,216` | `2,396` | `2,396` | `2,396` | **`2,396`** (`35.7%` cross-sect) | **`+324`** (`50/50` sects) |
| **Installed Cast Portraits (`__p1` / `__p2` phase variants)** | `1,966` (`0`) | `2,034` (`36`) | `2,086` (`72`) | `2,086` (`72`) | `2,102` (`72`) | `2,102` (`72`) | **`2,102`** (`72` phase) | **`+136`** (`+72` phase) |

---

## 2. Complete Catalog of ALL 68 Session Storylines (`story_*`)

Every single one of the **68** stories added in Acts I, II, III, and VI (`92` pre-session → `160` live; `243` authored events) is verified against live [`events_stories.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/events_stories.json), [`l10n/en/events_stories.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/l10n/en/events_stories.json), and its staging pack. All `68` stories initiate on `on_arrive` hooks with `person_alive` guards on their featured cast.

---

### 2.1 Act I — Heroine Phase-1 Stories (`10` Stories · `35` Events)
*Staging pack:* [`pack_stories_heroines.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/overnight_2026_12_05/pack_stories_heroines.json)

#### 1. `story_her_to_cam_loan` — *Khúc Thiều Đêm Tro* / *Seventh Movement on the Ash Terrace*
- **Act:** Act I (Heroine Phase-1) · **Events:** `4` (`st_tcl_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Tô Cẩm Loan (`to_cam_loan`, Phượng Minh Cung)
- **Trigger / Year Conditions:** `on_arrive` at a Phượng Minh Cung holding, Đan Huyệt Châu (`R20`), or Thê Ngô Lĩnh (`R16`); `to_cam_loan` alive; no year gate.
- **Synopsis:** On a red-stone terrace warmed by Chúc Dung Khẩu's embers, Tô Cẩm Loan challenges the player to match three beats of her feather-fan Shao cadence, then is caught beside a cracked ritual bell and a silk ledger short by three hundred measures she secretly siphoned for struggling artisans. Depending on the player's response, she either strips away her court mask at midnight to perform the forbidden Seventh Movement (`3a`, bonded) or clashes openly atop the Vermilion Terrace under Fan Master Thích Hồng Linh's gaze as an unbowed martial rival (`3b`, rival).
- **Design Goal:** Establishes Phượng Minh Cung's aesthetic of volcanic glamour concealing disciplined civic conscience, giving the player an immediate choice between intimate confidence and high-heat martial rivalry.

#### 2. `story_her_ve_tinh_han` — *Kiếm Bút Bắc Thần* / *Starlight Writ of North Star Hall*
- **Act:** Act I (Heroine Phase-1) · **Events:** `4` (`st_vth_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Vệ Tinh Hàn (`ve_tinh_han`, Thiên Xu Tông)
- **Trigger / Year Conditions:** `on_arrive` at a Thiên Xu Tông holding or Thiên Tuyền Nguyên (`R14`); `ve_tinh_han` alive; no year gate.
- **Synopsis:** On the midnight steps of Bắc Thần Điện, Nascent Soul Sword-Scribe Vệ Tinh Hàn tests the player's sword-intent like an unedited legal brief, before the player catches her agonizing over a secretly sealed border treaty drafted by Sect Head Doãn Ngọc Hành that threatens to crush a minor branch unfairly. Together they either share quiet fourth-watch tea atop the Star Observatory as she unclasps her severe mantle (`3a`, bonded) or expose the revised treaty in open daybreak before the hall elders (`3b`, rival/respect).
- **Design Goal:** Grounding Thiên Xu Tông's "law and order" hegemony in a nuanced Nascent Soul jurist who balances institutional loyalty against personal justice, setting up late-era Compact politics.

#### 3. `story_her_tan_tuyet_cam` — *Huyền Ấm Đêm Tuyết* / *Warm Strings in the Sealed Pass*
- **Act:** Act I (Heroine Phase-1) · **Events:** `4` (`st_ttc_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Tần Tuyết Cầm (`tan_tuyet_cam`, Băng Tâm Các)
- **Trigger / Year Conditions:** `on_arrive` at a Băng Tâm Các holding or Ngọc Hồ Sơn (`R7`); `tan_tuyet_cam` alive; no year gate.
- **Synopsis:** Snow seals a celadon pavilion where Tần Tuyết Cầm tests visitors with a razor-sharp frost zither chord; during a third-watch blizzard, the player discovers she removes her freezing-talisman in secret to hide a cracked soundboard and a clay flask of warm southern ginger wine. The arc resolves either beside hearth-light as she plays her mother's forbidden southern river ballad (`3a`, bonded) or in a crisp dawn zither-and-blade exchange on the plum terrace watched by Elder Phó Ám Hương (`3b`, rival).
- **Design Goal:** Humanizes Băng Tâm Các's austere "heart of ice" doctrine through the tension between inherited sect chill and suppressed maternal warmth, offering a signature acoustic-cultivation fantasy.

#### 4. `story_her_hua_thanh_dao` — *Ước Thệ Ba Trăm Năm* / *Three-Century Peach-Vein Vow*
- **Act:** Act I (Heroine Phase-1) · **Events:** `3` (`st_htd_1`, `2`, `3`)
- **Featured Cast & Sects:** Hứa Thanh Đào (`hua_thanh_dao`, Tùng Đào Cung)
- **Trigger / Year Conditions:** `on_arrive` at a Tùng Đào Cung holding or Thâm Tùng Hải (`R4`); `hua_thanh_dao` alive; no year gate.
- **Synopsis:** Nascent Soul alchemist Hứa Thanh Đào rejects shallow pill-seekers in the Spirit-Peach Cloister until the player brings pure spring water without asking for longevity elixirs, finding her tending a centuries-old scarred root-vein blistered by an ancient furnace mistake. By morning, a single green shoot breaks through the scarred bark as she brews peach-blossom tea beneath the pines and welcomes the player into her quiet three-century vow.
- **Design Goal:** Subverts the "meek healer/alchemist" trope with a formidable 365-year-old Nascent Soul elder carrying quiet historical guilt, anchoring Tùng Đào Cung's alchemy culture in stewardship rather than hoarding.

#### 5. `story_her_tieu_lac_anh` — *Kiếm Ý Hoàng Hôn* / *Sunset-Edge Duel*
- **Act:** Act I (Heroine Phase-1) · **Events:** `4` (`st_tla_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Tiêu Lạc Anh (`tieu_lac_anh`, Lạc Hà Tông)
- **Trigger / Year Conditions:** `on_arrive` at a Lạc Hà Tông holding or Ngư Ca Xuyên (`R13`); `tieu_lac_anh` alive; no year gate.
- **Synopsis:** On a wind-swept cliff, fiery Lạc Hà swordswoman Tiêu Lạc Anh scoffs at polite bows and demands three unsparing sunset sword strokes; the next morning, when poisoned crossbow ambushers target her guarded flank on a steep caravan trail, the player fights beside her. She either invites the player to share sunset-peach wine standing squarely at her unguarded left (`3a`, bonded) or seals a spirited blade pact under crimson clouds before War Elder Cảnh Trường Thiên (`3b`, rival).
- **Design Goal:** Delivers the quintessential *giang hồ* sword-heroine fantasy—earned solely through courage under steel—while introducing Lạc Hà Tông's frontier-patrol grit.

#### 6. `story_her_tham_tich_vu` — *Màn Mưa Che Mật Tín* / *Behind the Rain-Screen*
- **Act:** Act I (Heroine Phase-1) · **Events:** `3` (`st_ttv_1`, `2`, `3`)
- **Featured Cast & Sects:** Thẩm Tịch Vũ (`tham_tich_vu`, Thính Vũ Lâu)
- **Trigger / Year Conditions:** `on_arrive` at a Thính Vũ Lâu holding, Kinh Trập Sơn (`R19`), or Tiêu Vũ Lâm (`R18`); `tham_tich_vu` alive; no year gate.
- **Synopsis:** Beneath a spotted-bamboo umbrella with a clapperless bronze bell, intelligence operative Thẩm Tịch Vũ weighs strangers through silken deflection until a rain-drenched brush with rival Mạnh Lưu Ly's watch reveals a hidden ledger and silver parcel tucked inside her hollow umbrella ribs to protect her surviving kin in Thu Trì Thành. Before dawn on a lantern-lit canal bridge, she tilts the umbrella back past her shoulder and meets the player's eyes unguarded for the first time.
- **Design Goal:** Opens a window into Thính Vũ Lâu's shadowy espionage network, turning a spymaster's guarded cynicism into fragile trust built on kept secrets.

#### 7. `story_her_lam_thuy_uyen` — *Thú Ngữ Bích Lâm* / *The Orchid Sovereign's Test*
- **Act:** Act I (Heroine Phase-1) · **Events:** `3` (`st_ltu_1`, `2`, `3`)
- **Featured Cast & Sects:** Lâm Thúy Uyển (`lam_thuy_uyen`, Thúy Vi Tông)
- **Trigger / Year Conditions:** `on_arrive` at a Thúy Vi Tông holding or Thanh Loan Lĩnh (`R3`); `lam_thuy_uyen` alive; no year gate.
- **Synopsis:** Ignoring sect pedigrees, beast-tamer Lâm Thúy Uyển lets her wary mist-leopard and emerald crane judge the player's steadiness, then rings her silver bell when pill-collar poachers corner a wounded wild spirit stag by a creek. After saving the stag together, she leads the player down the hidden trail of the Jade-Orchid Sanctuary where her beasts rest calmly at their feet.
- **Design Goal:** Showcases Thúy Vi Tông's internal ethical divide—voluntary beast companionship versus forced pill-collar exploitation—making non-human spirit ecology an emotional core.

#### 8. `story_her_ngu_tich_nguyet` — *Kính Nguyệt Định Tinh* / *Silver Mirror of the Moon Pavilion*
- **Act:** Act I (Heroine Phase-1) · **Events:** `3` (`st_ntn_1`, `2`, `3`)
- **Featured Cast & Sects:** Ngu Tịch Nguyệt (`ngu_tich_nguyet`, Hàm Nguyệt Trang)
- **Trigger / Year Conditions:** `on_arrive` at a Hàm Nguyệt Trang holding or Lãnh Nguyệt Lâm (`R1`); `ngu_tich_nguyet` alive; no year gate.
- **Synopsis:** Seemingly half-lost stargazing on a pale lake pier, Ngu Tịch Nguyệt effortlessly turns back challengers who step onto flawed array tiles; during an eclipse omen on the pavilion roof, the player notices star-dust on her sleepless sleeves as she secretly repairs hairline cracks in the pearl-bed lunar array. Once the omen clears, she turns her silver mirror toward the mirror-still lake and shares her hidden star-sight with the player.
- **Design Goal:** Gives the northern middle sect Hàm Nguyệt Trang a poetic astronomer-arrayist protagonist whose dreamy exterior hides fierce technical mastery and quiet vigilance.

#### 9. `story_her_kim_ngoc_khe` — *Bàn Tính Vàng & Di Vật Thất Lạc* / *Golden Abacus & Stolen Heirlooms*
- **Act:** Act I (Heroine Phase-1) · **Events:** `4` (`st_knk_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Kim Ngọc Khê (`kim_ngoc_khe`, Thiên Bảo Trai; guest: Hứa Thải Điệp, Thải Chi Cốc)
- **Trigger / Year Conditions:** `on_arrive` at a Thiên Bảo Trai holding or Thu Thủy Loan (`R12`); `kim_ngoc_khe` alive; no year gate.
- **Synopsis:** On the lantern-lit floor of Thiên Bảo Trai, sharp-tongued appraiser Kim Ngọc Khê exposes rigged jade with her red-gold abacus, then teams up with Thải Chi healer Hứa Thải Điệp and the player to dismantle Steward Tiền Ngũ Phân's crooked auction ring preying on Khê Thanh Thôn villagers. Afterward, she either walks the twilight road to anonymously leave stolen heirlooms on poor thresholds (`3a`, bonded) or spins a triumphant appraisal wager on the upper gallery before Phan Vật Hoa (`3b`, rival).
- **Design Goal:** Injects sharp mercantile wit and social-justice intrigue into the continent's trade capital while cross-linking Thiên Bảo Trai with Thải Chi Cốc early in the game.

#### 10. `story_her_lang_hong_tieu` — *Rượu Mận Hồng Tiêu* / *Plum Wine Under Crimson Clouds*
- **Act:** Act I (Heroine Phase-1) · **Events:** `3` (`st_lht_1`, `2`, `3`)
- **Featured Cast & Sects:** Lăng Hồng Tiêu (`lang_hong_tieu`, Tán Tu)
- **Trigger / Year Conditions:** `on_arrive` in Thê Ngô Lĩnh (`R16`), Cô Yên Mạc (`R8`), or Hàn Sương Châu (`R9`); `lang_hong_tieu` alive; no year gate.
- **Synopsis:** Lounging on a border-tavern rafter in sectless crimson silk, Nascent Soul rogue Lăng Hồng Tiêu tosses her plum-wine gourd to test the player's mettle before Đồ Liệt Cơ's hired bounty hunters spring a twilight ambush trying to use the player as leverage. After scattering the trap together, she pours three bowls of plum wine at a nameless shrine and confesses why she walked away from a suffocating bloodline lineage.
- **Design Goal:** Anchors the unaligned *Tán Tu* romantic fantasy—an untamed Nascent Soul free spirit who prizes authentic companionship over sect power and foreshadows the wider rogue network.

---

### 2.2 Act I — Young Seed Phase-1 Coming-of-Age Stories (`10` Stories · `36` Events)
*Staging pack:* [`pack_stories_seeds.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/overnight_2026_12_05/pack_stories_seeds.json)

#### 11. `story_seed_bach_ngung_lo` — *Sương Trên Khe Ấm* / *Rime Over the Warm Fissure*
- **Act:** Act I (Young Seed Phase-1) · **Events:** `4` (`st_bnl_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Bạch Ngưng Lộ (`bach_ngung_lo`, Băng Tâm Các)
- **Trigger / Year Conditions:** `on_arrive` at a Băng Tâm Các holding or Ngọc Hồ Sơn (`R7`); `bach_ngung_lo` alive; no year gate.
- **Synopsis:** Sixteen-year-old Bạch Ngưng Lộ secretly seals a warm steam fissure leaking from Cold Flame Vent with a cracked celadon bowl, then faces the winter solstice Frost Test on frozen Hàn Giao Chử under First Elder Tiết Hàn Mai's watch. Depending on the player's guidance, she either embraces "living rime" that wraps warmth without freezing the heart (`3a`, warm bond) or steels herself into an unrippled icicle in crisp Inner Gate white silk (`3b`, stern rival).
- **Design Goal:** Launches the continent's premier Northern prodigy arc—planting the cracked celadon cup motif that will echo 20+ years later in Act II and up to her Y1258 Nascent Soul ascension.

#### 12. `story_seed_tham_chieu_anh` — *Nhật Thực Nơi Đài Bắc Thần* / *Eclipse on North Star Terrace*
- **Act:** Act I (Young Seed Phase-1) · **Events:** `4` (`st_ov_tca_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Thẩm Chiếu Ảnh (`tham_chieu_anh`, Thiên Xu Tông)
- **Trigger / Year Conditions:** `on_arrive` at a Thiên Xu Tông holding or Thiên Tuyền Nguyên (`R14`); `tham_chieu_anh` alive; no year gate.
- **Synopsis:** Caught after curfew on the sundial terrace measuring Dipper shadows with a blackened bronze mirror shard, young Thẩm Chiếu Ảnh risks her standing during the astral Sun-and-Shade Mirror Trial watched by Grand Arbiter Từ Nhật Minh's secluded pavilion. With the player's counsel, she either keeps the warm corona beside her eclipsed light (`3a`, bonded) or sharpens a cool, composed boundary atop the high terrace (`3b`, stern rival).
- **Design Goal:** Establishes the Central Plains' future Nascent Soul *Eclipse Arbiter* (`Y1268`), contrasting orthodox Dipper light with her forbidden umbral counter-angle.

#### 13. `story_seed_do_thanh_tieu` — *Khúc Tiêu Giải Độc Rừng Tùng* / *Pine-Flute Antidote in the Grove*
- **Act:** Act I (Young Seed Phase-1) · **Events:** `3` (`st_ov_dtt_1`, `2`, `3`)
- **Featured Cast & Sects:** Đỗ Thanh Tiêu (`do_thanh_tieu`, Tùng Đào Cung)
- **Trigger / Year Conditions:** `on_arrive` at a Tùng Đào Cung holding or Thâm Tùng Hải (`R4`); `do_thanh_tieu` alive; no year gate.
- **Synopsis:** Fifteen-year-old Đỗ Thanh Tiêu secretly paces bitter wild-pine embers behind the resin sheds with a bamboo vertical flute; when blighted sap threatens to rupture the second furnace room in Master Bồ Hạnh Lâm's absence, she uses flute cadence alongside the player to calm the boiling counter-toxin cauldron. By morning beneath the revived pines, she packs antidote vials beside her green-jade pine-cone hairpin with newfound quiet confidence.
- **Design Goal:** Introduces an original music-paced alchemy mechanic in prose and seeds a gentle prodigy who grows into Tùng Đào Cung's Grand Pill Mistress by the 1236 Herb-Vein Bloom.

#### 14. `story_seed_trieu_xich_ha` — *Kiếm Ráng Chiều Bên Cầu Núi* / *Dusk Sword by the Mountain Bridge*
- **Act:** Act I (Young Seed Phase-1) · **Events:** `4` (`st_ov_txh_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Triệu Xích Hà (`trieu_xich_ha`, Lạc Hà Tông; cameo: Hàn Truy Phong)
- **Trigger / Year Conditions:** `on_arrive` at a Lạc Hà Tông holding or Ngư Ca Xuyên (`R13`); `trieu_xich_ha` alive; no year gate.
- **Synopsis:** Practicing among rusted wartime iron markers at an abandoned smelter beneath the mountain bridge, fiery seventeen-year-old Triệu Xích Hà takes on a high-stakes cliffside sunset duel watched by skeptical counting-house observers while fellow seed Hàn Truy Phong guards the ring. Afterwards, she either shares roast chestnuts on the bridge steps with her guard lowered (`3a`, bonded) or hones reckless flare into ember-tempered steel aiming straight at the player (`3b`, rival).
- **Design Goal:** Captures classic youth *shōnen/wuxia* tournament heat in Lạc Hà Tông while organically introducing peer camaraderie with Hàn Truy Phong.

#### 15. `story_seed_chuong_vu_cam` — *Tiếng Bước Chân Trong Hiên Mưa* / *Footsteps Under the Rain Pavilion*
- **Act:** Act I (Young Seed Phase-1) · **Events:** `3` (`st_ov_cvc_1`, `2`, `3`)
- **Featured Cast & Sects:** Chương Vũ Cầm (`chuong_vu_cam`, Thính Vũ Lâu)
- **Trigger / Year Conditions:** `on_arrive` at a Thính Vũ Lâu holding or Kinh Trập Sơn (`R19`); `chuong_vu_cam` alive; no year gate.
- **Synopsis:** In a flooded waterside pavilion, sixteen-year-old Chương Vũ Cầm reads a fleeing eavesdropper's footfalls off a single plucked zither string and uncovers a forged ledger; during a tense inquiry in the Hall of Echoes where Mistress Nhiếp Vô Thanh walks barefoot across wet gravel to test her ear, the player helps steady her testimony. On the quiet lower veranda afterward, as blind disciple Ung Thính Thiền passes, she plays an unguarded duet in the rain.
- **Design Goal:** Showcases Thính Vũ Lâu from a novice's tense coming-of-age vantage—acoustic deduction under ruthless elder scrutiny—setting up her eventual rise to Mistress of Rain-Needle Court.

#### 16. `story_seed_sam_man_dang` — *Bầy Thú Nhỏ Giữa Rừng Thúy Vi* / *Emerald Cub in the Cedar Mist*
- **Act:** Act I (Young Seed Phase-1) · **Events:** `4` (`st_ov_smd_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Sầm Mạn Đằng (`sam_man_dang`, Thúy Vi Tông)
- **Trigger / Year Conditions:** `on_arrive` at a Thúy Vi Tông holding or Thanh Loan Lĩnh (`R3`); `sam_man_dang` alive; no year gate.
- **Synopsis:** Barefoot on a mossy cedar bough behind Hundred-Herbs Garden, fifteen-year-old Sầm Mạn Đằng shelters a crippled silver marten and a newborn emerald spirit cub; when rogue hunters stretch iron-toothed snare nets across the cedar slope, she weaves living vines beside the player to break the ambush. She either welcomes the player to a sunlit moss nest on the bough (`3a`, warm bond) or claims wild thorned emerald vines atop Thanh Loan Ridge as a proud guardian (`3b`, rival).
- **Design Goal:** Delivers a tactile, nature-wild prodigy contrast to urban sect politics, establishing her lifelong silver marten companion who reappears grown in Act II.

#### 17. `story_seed_du_nguyet_giam` — *Bóng Trăng Lệch Trên Hạo Nguyệt Hồ* / *Stray Moonlight on Hạo Nguyệt Lake*
- **Act:** Act I (Young Seed Phase-1) · **Events:** `3` (`st_ov_dng_1`, `2`, `3`)
- **Featured Cast & Sects:** Dư Nguyệt Giám (`du_nguyet_giam`, Hàm Nguyệt Trang)
- **Trigger / Year Conditions:** `on_arrive` at a Hàm Nguyệt Trang holding or Lãnh Nguyệt Lâm (`R1`); `du_nguyet_giam` alive; no year gate.
- **Synopsis:** Using a brass oil tray on the false-moon terrace at midnight, sixteen-year-old Dư Nguyệt Giám detects a rogue mirror-spirit twisting moon-tide qi into reverse currents that threaten Lam Hàm Sương's spirit-fish hatcheries. After refracting the currents safely from the white-stone lake pier together, she entrusts her pearl-inked clam-shell star chart to the player under still fourth-watch waters.
- **Design Goal:** Gives the rising middle-sect generation an observational, puzzle-minded prodigy whose clam-shell star chart bridges Hàm Nguyệt's craft with later astronomical plots.

#### 18. `story_seed_vuong_kim_tri` — *Kim Mặc Phù Nơi Sàn Đấu Giá* / *Golden-Ink Seals on the Auction Floor*
- **Act:** Act I (Young Seed Phase-1) · **Events:** `4` (`st_ov_vkt_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Vương Kim Tri (`vuong_kim_tri`, Thiên Bảo Trai)
- **Trigger / Year Conditions:** `on_arrive` at a Thiên Bảo Trai holding or Thu Thủy Loan (`R12`); `vuong_kim_tri` alive; no year gate.
- **Synopsis:** Seventeen-year-old apprentice Vương Kim Tri taps a lead-cored red-gold ingot to catch hairline forgery beneath wax seals, then exposes Steward Tiền Ngũ Phân's counterfeit mine contract live on Vật Hoa Market's auction stage beneath Mistress Phan Vật Hoa's gallery. Depending on the player's play, she shares jasmine tea and confides her newly entrusted vault key (`3a`, bonded) or snaps her gilded ledger shut with fox-bright competitive zest (`3b`, rival).
- **Design Goal:** Builds a young mercantile tactician who rises from junior appraiser to host of the `Y1246` Third Rising Stars Assembly, proving wealth and wits are valid cultivation paths.

#### 19. `story_seed_diep_suong_ngai` — *Mật Đêm Trên Ruộng Linh Chi* / *Night Nectar on the Lingzhi Terraces*
- **Act:** Act I (Young Seed Phase-1) · **Events:** `3` (`st_ov_dsn_1`, `2`, `3`)
- **Featured Cast & Sects:** Diệp Sương Ngải (`diep_suong_ngai`, Thải Chi Cốc)
- **Trigger / Year Conditions:** `on_arrive` at a Thải Chi Cốc holding or Cửu Khúc Xuyên (`R5`); `diep_suong_ngai` alive; no year gate.
- **Synopsis:** Before fifth watch on mist-soaked lingzhi terraces, fifteen-year-old Diệp Sương Ngải tends glowing ice-blue frost-moths harvesting nocturnal medicinal nectar; when a sudden pocket of damp ridge miasma threatens to snuff the swarm and rot the buds, she and the player shelter the terraces through daybreak. Outside the valley sick-house, where Lữ Niệm Hà receives the fever-curing nectar for river folk, she opens up about her quiet devotion to symbiotic swarm-medicine.
- **Design Goal:** Spotlights Thải Chi Cốc's humble, mortal-serving agrarian alchemy and establishes an insect-symbiotic *Trùng Đạo* prodigy outside combat stereotypes.

#### 20. `story_seed_ninh_da_dang` — *Ánh Đèn Bến Đò Mù Sương* / *Lantern at the Fogbound Ferry*
- **Act:** Act I (Young Seed Phase-1) · **Events:** `4` (`st_ov_ndd_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Ninh Dạ Đăng (`ninh_da_dang`, Tán Tu)
- **Trigger / Year Conditions:** `on_arrive` at a Lạc Hà Tông holding or Ngư Ca Xuyên (`R13`); `ninh_da_dang` alive; no year gate.
- **Synopsis:** Holding an oxidized bronze lantern on a fogbound timber dock, sixteen-year-old wandering prodigy Ninh Dạ Đăng guides three trembling mortal ferries past midnight phantom mist and corrupt toll-picket patrols using folded river-shadows. By dawn under ferryman Yến Hồi Độ's awning, she either unlaces her travel boots by a warm hearth for the first time in years (`3a`, bonded) or stays poised on her skiff prow greeting the player as a swift-wake rival (`3b`, rival).
- **Design Goal:** Creates the iconic rogue-generation anchor—a compassionate street-smart *Tâm Đăng* prodigy who grows from a teen ferry-guide into a continental legend appearing in Acts II, III, and VI.

---

### 2.3 Act II — Heroine Phase-2 `dao_lu` & Cross-Heroine Sequels (`12` Stories · `40` Events)
*Staging pack:* [`pack_act2_romance_sequels.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act2_2026_12_05/pack_act2_romance_sequels.json)

#### 21. `story_her2_to_cam_loan` — *Vũ Khúc Song Hành* / *Dance of Two Flames*
- **Act:** Act II (Heroine Phase-2) · **Events:** `4` (`st_h2_tcl_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Tô Cẩm Loan (`to_cam_loan`, Phượng Minh Cung)
- **Trigger / Year Conditions:** `on_arrive` at Phượng Minh Cung / Đan Huyệt Châu (`R20`) / Thê Ngô Lĩnh (`R16`); `to_cam_loan` alive; Phase-1 flag (`ov_her_to_cam_loan_bonded` or `_rival`) OR (`attitude >= 20` & `year >= 1208`).
- **Synopsis:** Subterranean tremors rattle the Nest Array as Tô Cẩm Loan steps into the forbidden Seventh Movement, triggering Nest Array Elder Tang Kế Ti to seal the fire-silk vault and audit her diverted Ngô Đồng Đình commissions. Standing with her through the audit culminates either in a *Đạo Lữ* vow on a shared breath atop the Ash Terrace (`3a`, `dao_lu`) or an unmasked pact as eternal rivals above the volcanic ridge (`3b`, rival).
- **Design Goal:** Delivers the full emotional and political payoff to Tô Cẩm Loan's Phase-1 silk-ledger secret, preserving player freedom between true *Đạo Lữ* romance and respected martial rivalry.

#### 22. `story_her2_ve_tinh_han` — *Tinh Đấu Ước Thề* / *Vow Beneath the North Star*
- **Act:** Act II (Heroine Phase-2) · **Events:** `3` (`st_h2_vth_1`, `2`, `3`)
- **Featured Cast & Sects:** Vệ Tinh Hàn (`ve_tinh_han`, Thiên Xu Tông)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Xu Tông / Thiên Tuyền Nguyên (`R14`); `ve_tinh_han` alive; Phase-1 flag OR (`attitude >= 20` & `year >= 1208`).
- **Synopsis:** An imperial Compact tribunal before Bắc Thần Điện challenges Vệ Tinh Hàn's lenient border verdict, threatening to strip her Sword-Scribe seal beneath Từ Nhật Minh's shadow; after surviving the hearing, she keeps a rare vulnerable midnight watch beneath the bronze armillary dome. On a crystal night above the hall, she sets her seven-star Dipper crown on the balustrade and seals her *Đạo Lữ* vow beneath the North Star.
- **Design Goal:** Pays off three centuries of stoic legal isolation with an earned moment where a Nascent Soul Sword-Scribe chooses an equal partner over solitary duty.

#### 23. `story_her2_tan_tuyet_cam` — *Băng Cầm Hòa Điệu* / *Duet on the Frozen String*
- **Act:** Act II (Heroine Phase-2) · **Events:** `4` (`st_h2_ttc_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Tần Tuyết Cầm (`tan_tuyet_cam`, Băng Tâm Các)
- **Trigger / Year Conditions:** `on_arrive` at Băng Tâm Các / Ngọc Hồ Sơn (`R7`); `tan_tuyet_cam` alive; Phase-1 flag OR (`attitude >= 20` & `year >= 1208`).
- **Synopsis:** During a solstice blizzard concert before northern envoys, a stern steward suspects Tần Tuyết Cầm's zither case hides forbidden ginger wine, prompting her to openly untie her freezing-talisman before Sect Head Sở Ngọc Hồ and play her warm southern melody unashamed. Afterward, she either shares spiced ginger wine behind a winter-plum screen to seal a *Đạo Lữ* bond (`3a`, `dao_lu`) or names the player Băng Tâm Các's sworn confidant (`3b`, confidant).
- **Design Goal:** Completes her arc from hidden shame to public self-acceptance within Băng Tâm Các's strictest hall, honoring both romantic and platonic confidant paths.

#### 24. `story_her2_hua_thanh_dao` — *Đào Hoa Bất Lão* / *Blossoms Beyond Three Centuries*
- **Act:** Act II (Heroine Phase-2) · **Events:** `3` (`st_h2_htd_1`, `2`, `3`)
- **Featured Cast & Sects:** Hứa Thanh Đào (`hua_thanh_dao`, Tùng Đào Cung)
- **Trigger / Year Conditions:** `on_arrive` at Tùng Đào Cung / Thâm Tùng Hải (`R4`); `hua_thanh_dao` alive; Phase-1 flag OR (`attitude >= 20` & `year >= 1208`).
- **Synopsis:** Hứa Thanh Đào begins the final kiln-firing of her three-century vein-mending oath in the Spirit-Peach Cloister, then unseals three luminous jade-peach elixirs at midnight beside the scarred northern root to lay her youthful guilt to rest. At dawn under flowering peach boughs, free of centuries-old weariness, she pours two cups of blossom tea for all springs to come (`dao_lu`).
- **Design Goal:** Offers a mature, deeply serene Nascent Soul romance built on shared closure and quiet longevity rather than youthful melodrama.

#### 25. `story_her2_tieu_lac_anh` — *Tà Dương Vấn Kiếm* / *Crossing Blades at Dusk*
- **Act:** Act II (Heroine Phase-2) · **Events:** `3` (`st_h2_tla_1`, `2`, `3`)
- **Featured Cast & Sects:** Tiêu Lạc Anh (`tieu_lac_anh`, Lạc Hà Tông)
- **Trigger / Year Conditions:** `on_arrive` at Lạc Hà Tông / Ngư Ca Xuyên (`R13`); `tieu_lac_anh` alive; Phase-1 flag OR (`attitude >= 20` & `year >= 1208`).
- **Synopsis:** Dismissing soft flatterers climbing Vân Kiều Trận, Tiêu Lạc Anh invites the player to cross unsparing steel; on a misty ridge patrol, Cô Vụ Đảo sea-raider remnants strike right as her childhood meridian wound stiffens on her left-side pivot, and the player guards her blind side. Under burning sunset clouds, she unknots a ribbon from her scarlet sash to tie onto the player's hilt (`dao_lu`).
- **Design Goal:** Turns martial pride and physical vulnerability into deep earned intimacy—giving action-oriented players a thrilling sword-companion *Đạo Lữ* climax.

#### 26. `story_her2_tham_tich_vu` — *Dưới Tán Ô Mưa* / *Beneath One Rain-Parasol*
- **Act:** Act II (Heroine Phase-2) · **Events:** `3` (`st_h2_ttv_1`, `2`, `3`)
- **Featured Cast & Sects:** Thẩm Tịch Vũ (`tham_tich_vu`, Thính Vũ Lâu)
- **Trigger / Year Conditions:** `on_arrive` at Thính Vũ Lâu / Kinh Trập Sơn (`R19`) / Tiêu Vũ Lâm (`R18`); `tham_tich_vu` alive; Phase-1 flag OR (`attitude >= 20` & `year >= 1208`).
- **Synopsis:** A rival intelligence clique aligned with Mạnh Lưu Ly launches a Night Rain purge targeting Thu Trì Thành channels; through a blinding storm, the player asks neither coin nor Tower secrets to fight off shadow-assassins cornering Thẩm Tịch Vũ's surviving grandchildren. With her kin safe, she tilts her oiled-paper umbrella squarely over the player's shoulder on a lantern-slick bridge, letting the rain dampen her own sleeve (`dao_lu`).
- **Design Goal:** Resolves her spy-thriller family stakes with a classic *wuxia* gesture of complete trust—choosing unconditional protection over transactional intelligence.

#### 27. `story_her2_lam_thuy_uyen` — *Linh Thú Chứng Tâm* / *Witness of the Spirit Grove*
- **Act:** Act II (Heroine Phase-2) · **Events:** `3` (`st_h2_ltu_1`, `2`, `3`)
- **Featured Cast & Sects:** Lâm Thúy Uyển (`lam_thuy_uyen`, Thúy Vi Tông)
- **Trigger / Year Conditions:** `on_arrive` at Thúy Vi Tông / Thanh Loan Lĩnh (`R3`); `lam_thuy_uyen` alive; Phase-1 flag OR (`attitude >= 20` & `year >= 1208`).
- **Synopsis:** As an ancient grove vein awakens and her emerald crane alights directly on the player's shoulder, Furnace Hall enforcers march into the jade creek with forced pill-collars to shackle newly awakened spirit cubs. After standing together across the mossy gorge to shatter the collars, Lâm Thúy Uyển—unpracticed in flowery speech—unclasps her silver beast-bell beneath emerald boughs as her witness-vow (`dao_lu`).
- **Design Goal:** Completes Thúy Vi Tông's beast-sanctuary arc with a direct stand against internal sect abuse, grounding her *Đạo Lữ* vow in shared stewardship of wild life.

#### 28. `story_her2_ngu_tich_nguyet` — *Nguyệt Kính Song Ảnh* / *Twin Reflections in the Moon Mirror*
- **Act:** Act II (Heroine Phase-2) · **Events:** `3` (`st_h2_ntn_1`, `2`, `3`)
- **Featured Cast & Sects:** Ngu Tịch Nguyệt (`ngu_tich_nguyet`, Hàm Nguyệt Trang)
- **Trigger / Year Conditions:** `on_arrive` at Hàm Nguyệt Trang / Lãnh Nguyệt Lâm (`R1`); `ngu_tich_nguyet` alive; Phase-1 flag OR (`attitude >= 20` & `year >= 1208`).
- **Synopsis:** Ahead of a rare total lunar eclipse over Hạo Nguyệt Hồ, Ngu Tịch Nguyệt hands the player her spare silver lens atop the observatory roof; when totality hits and false-moon projections threaten the pearl beds, she scatters silver dust in star-arcs while the player anchors her array alongside Mục Tiềm Uyên's deep sluices. Under clearing mirror skies, she points to two stars she drew linked by a single silver line on the glowing roof chart (`dao_lu`).
- **Design Goal:** Elevates a middle-sect heroine to full *Đạo Lữ* splendor through a cooperative celestial-array set piece that feels distinctly lunar, quiet, and romantic.

#### 29. `story_her2_kim_ngoc_khe` — *Bàn Tính Không Đong Lòng* / *What the Golden Abacus Cannot Weigh*
- **Act:** Act II (Heroine Phase-2) · **Events:** `3` (`st_h2_knk_1`, `2`, `3`)
- **Featured Cast & Sects:** Kim Ngọc Khê (`kim_ngoc_khe`, Thiên Bảo Trai)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Bảo Trai / Thu Thủy Loan (`R12`); `kim_ngoc_khe` alive; `year >= 1209`; Phase-1 flag OR (`attitude >= 20` & `year >= 1209`).
- **Synopsis:** Newly ascended to Core Formation (visibly displaying her `__p1` portrait), Kim Ngọc Khê springs a velvet-gloved bloodless coup inside Thiên Bảo Trai's private appraisal hall witnessed by Phòng Tứ Giá, forcing syndicate agents to buy back every forged debt-note at ruinous loss. Once market lanterns dim, she snaps her private ledger shut and admits the one debt her golden abacus cannot weigh (`dao_lu`).
- **Design Goal:** Pairs Kim Ngọc Khê's `Y1209` Core Formation portrait upgrade with a clever heist-counterheist finale, celebrating brain-over-brawn mercantile triumph.

#### 30. `story_her2_lang_hong_tieu` — *Một Chén Mận Giữa Mây Hồng* / *One Cup of Plum Wine in Crimson Clouds*
- **Act:** Act II (Heroine Phase-2) · **Events:** `3` (`st_h2_lht_1`, `2`, `3`)
- **Featured Cast & Sects:** Lăng Hồng Tiêu (`lang_hong_tieu`, Tán Tu)
- **Trigger / Year Conditions:** `on_arrive` in Thê Ngô Lĩnh (`R16`), Cô Yên Mạc (`R8`), or Hàn Sương Châu (`R9`); `lang_hong_tieu` alive; Phase-1 flag OR (`attitude >= 20` & `year >= 1208`).
- **Synopsis:** Under storm clouds at a mountain outpost, Đồ Liệt Cơ's bandit remnants and sect bounty hunters spring a massive coordinated ambush; refusing to shelter the player behind Nascent Soul suppression, Lăng Hồng Tiêu fights back-to-back with the player in crimson petals as true equals. At dawn amid hot-spring mist on a weathered pavilion ridge, she shakes her gourd for one final shared cup of plum wine (`dao_lu`).
- **Design Goal:** Delivers the rogue-cultivator romance climax: equality between a roaming Nascent Soul legend and the player forged under live steel rather than sect ceremony.

#### 31. `story_her2_cross_flame_sunset` — *Phượng Hỏa Gặp Tà Dương* / *When Phoenix Flame Meets Sunset Edge*
- **Act:** Act II (Cross-Heroine) · **Events:** `4` (`st_h2_cfs_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Tô Cẩm Loan (`to_cam_loan`, Phượng Minh Cung), Tiêu Lạc Anh (`tieu_lac_anh`, Lạc Hà Tông)
- **Trigger / Year Conditions:** `on_arrive` at Phượng Minh Cung / Lạc Hà Tông / `R20`/`R16`/`R13`/`R12`; both heroines alive; Phase-1 flag on either OR (`attitude >= 20` & `year >= 1208`).
- **Synopsis:** At a border relay banquet between Phượng Minh Cung and Lạc Hà Tông, Tô Cẩm Loan's silky teasing clashes with Tiêu Lạc Anh's blistering sunset steel—until daring mountain raiders ambush a caravan hauling Phượng Minh tribute silk and both heroines catch them in a devastating crossfire of flame-ribbons and sword-light. Afterward, the player steers them into either a warm sunset toast uniting the two beauties (`3a`) or a spirited three-way rivalry pact (`3b`).
- **Design Goal:** Proves heroines exist in a shared social universe—creating charismatic banter and cross-sect chemistry between the continent's two fiercest fire-and-steel personalities.

#### 32. `story_her2_cross_star_rain` — *Bắc Thần Đối Màn Mưa* / *North Star Against the Rain-Screen*
- **Act:** Act II (Cross-Heroine) · **Events:** `4` (`st_h2_csr_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Vệ Tinh Hàn (`ve_tinh_han`, Thiên Xu Tông), Thẩm Tịch Vũ (`tham_tich_vu`, Thính Vũ Lâu)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Xu Tông / Thính Vũ Lâu / `R14`/`R15`/`R18`/`R19`; both heroines alive; Phase-1 flag on either OR (`attitude >= 20` & `year >= 1208`).
- **Synopsis:** A sealed scroll listing Thu Trì Thành refugees who breached Compact border clauses lands in the player's hands, forcing a tense third-watch candlelight parley between Thiên Xu Sword-Scribe Vệ Tinh Hàn (demanding open law) and Thính Vũ spymaster Thẩm Tịch Vũ (demanding shadow protection for civilians). The player mediates either an open dawn repeal granting lawful immunity (`3a`) or a silent mercy pact erasing civilian names from the brief (`3b`).
- **Design Goal:** Contrasts the continent's two great institutional philosophies—transparent Compact Law versus covert Rain-Screen mercy—through a razor-sharp diplomatic thriller between two heroines.

---

### 2.4 Act II — Grown-Up Young Seed Phase-2 Sequels (`10` Stories · `34` Events)
*Staging pack:* [`pack_act2_seed_sequels.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act2_2026_12_05/pack_act2_seed_sequels.json)

#### 33. `story_seed2_bach_ngung_lo` — *Chén Sứ Năm Xưa Trên Ngọc Hồ* / *The Cracked Celadon Cup Returns*
- **Act:** Act II (Young Seed Phase-2) · **Events:** `4` (`st_s2_bnl_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Bạch Ngưng Lộ (`bach_ngung_lo`, Băng Tâm Các)
- **Trigger / Year Conditions:** `on_arrive` at Băng Tâm Các / Ngọc Hồ Sơn (`R7`); `year >= 1222`; `bach_ngung_lo` alive.
- **Synopsis:** Now a poised Core Formation master surrounded by five orbiting rime-mirrors—still wearing her chipped white-jade dewdrop pin—Bạch Ngưng Lộ faces a third-watch surge from the Cold Flame side-vein rattling the Jade Vessel Array beneath First Elder Tiết Hàn Mai's gaze. Stabilizing the vein together leads either to her unpinning her youth hairpin beside a warm celadon cup in falling snow (`3a`, `dao_lu`) or measuring unyielding frost as peer rivals (`3b`, rival).
- **Design Goal:** Delivers the signature "watch a teenager grow into a master" emotional payoff—calling back the exact cracked celadon cup from `Y1200–1206` after 20+ years of world simulation.

#### 34. `story_seed2_tham_chieu_anh` — *Nhật Thực Dưới Cửu Tinh* / *Eclipse Beneath the Nine Stars*
- **Act:** Act II (Young Seed Phase-2) · **Events:** `4` (`st_s2_tca_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Thẩm Chiếu Ảnh (`tham_chieu_anh`, Thiên Xu Tông)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Xu Tông / Thiên Tuyền Nguyên (`R14`); `year >= 1222`; `tham_chieu_anh` alive.
- **Synopsis:** Standing in obsidian Dipper brocade beside Grand Arbiter Từ Nhật Minh, mature Thẩm Chiếu Ảnh confronts a midnight umbral surge on Twin-Shadow Ridge that threatens to freeze her heart into total seclusion like her master. With the player's steadiness, she either lays her 1196 blackened bronze shard between them in an unbroken corona (`3a`, `dao_lu`) or floats twin black-bronze and white-jade rings in a formal rival measure witnessed by Elder Chu Tinh Khu (`3b`, rival).
- **Design Goal:** Connects Thẩm Chiếu Ảnh's youth curiosity to her looming Nascent Soul fate, letting the player decide whether she rejects Từ Nhật Minh's lonely path for companionship.

#### 35. `story_seed2_do_thanh_tieu` — *Khúc Tiêu Tùng Hương* / *Pine-Scent Flute at the Elixir Kiln*
- **Act:** Act II (Young Seed Phase-2) · **Events:** `3` (`st_s2_dtt_1`, `2`, `3`)
- **Featured Cast & Sects:** Đỗ Thanh Tiêu (`do_thanh_tieu`, Tùng Đào Cung)
- **Trigger / Year Conditions:** `on_arrive` at Tùng Đào Cung / Thâm Tùng Hải (`R4`); `year >= 1220`; `do_thanh_tieu` alive.
- **Synopsis:** The once-shy fifteen-year-old now steadies rumbling tier-4 elixir furnaces with her emerald jade flute; when thousand-year pine resin ignites dangerously at midnight under Master Bồ Hạnh Lâm's watchful silence, she and the player salvage three luminous dew-pills. At sunrise beside her old soot-stained earthenware brazier, she shares the dew-pills beneath the pines (`dao_lu`).
- **Design Goal:** Celebrates artisan mastery and quiet devotion, showing how a humble stolen tea-brazier evolved into a tier-4 Pill Mistress's signature harmony.

#### 36. `story_seed2_trieu_xich_ha` — *Thất Kiếm Xích Hà* / *Seven Blades of the Evening Cloud*
- **Act:** Act II (Young Seed Phase-2) · **Events:** `4` (`st_s2_txh_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Triệu Xích Hà (`trieu_xich_ha`, Lạc Hà Tông)
- **Trigger / Year Conditions:** `on_arrive` at Lạc Hà Tông / Ngư Ca Xuyên (`R13`); `year >= 1220`; `trieu_xich_ha` alive.
- **Synopsis:** Commanded by seven wheeling ember-steel flying swords, grown Triệu Xích Hà returns to the abandoned smelter below Cloud Bridge just as Tô Vãn Chiếu's merchant faction arrives with a seal to pave over Nhan Tề Phi's old wartime markers. Defending the memory of the forge together culminates either in planting seven ember blades in a sunset semicircle to unclasp her worn copper hairpin (`3a`, `dao_lu`) or a blazing twenty-year rematch on the western cliff (`3b`, rival).
- **Design Goal:** Anchors Triệu Xích Hà's growth in Lạc Hà Tông's internal martial-vs-mercantile conflict while rewarding players who remembered her youthful training ground.

#### 37. `story_seed2_chuong_vu_cam` — *Mưa Đêm Không Dối Trá* / *Rain That Tells No Lies*
- **Act:** Act II (Young Seed Phase-2) · **Events:** `3` (`st_s2_cvc_1`, `2`, `3`)
- **Featured Cast & Sects:** Chương Vũ Cầm (`chuong_vu_cam`, Thính Vũ Lâu)
- **Trigger / Year Conditions:** `on_arrive` at Thính Vũ Lâu / Kinh Trập Sơn (`R19`); `year >= 1221`; `chuong_vu_cam` alive.
- **Synopsis:** Now Mistress of Rain-Needle Court, Chương Vũ Cầm recognizes the player's single footstep through night rain and dismisses all attendants; when Đàm Văn Trung's listeners close in on an old Nhiếp Vô Thanh dossier threatening an innocent witness beneath the rain-bridge, she deploys seven water-needles over her zither with the player's backing. Under moonlit clearing eaves, she removes every court mask and sets down her silver raindrop plectrum (`dao_lu`).
- **Design Goal:** Completes her rise from anxious novice to Court Mistress, rewarding the player for being the one person whose footsteps she never has to interrogate.

#### 38. `story_seed2_sam_man_dang` — *Bạch Điêu Giữa Đại Lâm* / *The White Marten of the Deep Canopy*
- **Act:** Act II (Young Seed Phase-2) · **Events:** `3` (`st_s2_smd_1`, `2`, `3`)
- **Featured Cast & Sects:** Sầm Mạn Đằng (`sam_man_dang`, Thúy Vi Tông)
- **Trigger / Year Conditions:** `on_arrive` at Thúy Vi Tông / Thanh Loan Lĩnh (`R3`); `year >= 1221`; `sam_man_dang` alive.
- **Synopsis:** Walking the deep terraces with her now-radiant adult white marten draped across her shoulders, Core Formation Sầm Mạn Đằng fights alongside the player to defend a leaking ancient mulberry spirit-tree from miasma-crazed beasts and iron-snare poachers. High on the spirit-tree's topmost bough amid blooming stone-orchids, with the white marten curled between them, she vows a life beneath a canopy without cages (`dao_lu`).
- **Design Goal:** Visualizes time's passage not just through human aging but through her rescued crippled kit growing into a luminous spirit beast guardian.

#### 39. `story_seed2_du_nguyet_giam` — *Tam Kính Soi Trăng* / *Three Mirrors Under the Harvest Moon*
- **Act:** Act II (Young Seed Phase-2) · **Events:** `3` (`st_s2_dng_1`, `2`, `3`)
- **Featured Cast & Sects:** Dư Nguyệt Giám (`du_nguyet_giam`, Hàm Nguyệt Trang)
- **Trigger / Year Conditions:** `on_arrive` at Hàm Nguyệt Trang / Lãnh Nguyệt Lâm (`R1`); `year >= 1222`; `du_nguyet_giam` alive.
- **Synopsis:** Orbiting three silver astrolabe mirrors beneath the harvest moon, grown Dư Nguyệt Giám faces a sudden westward star-pull at lunar zenith threatening to invert Hạo Nguyệt Lake's spirit tide while Mục Tiềm Uyên and Lam Hàm Sương watch breathlessly. Acting as her fixed anchor inside the star-array calms the lake into silver silk and earns her tranquil *Đạo Lữ* vow (`dao_lu`).
- **Design Goal:** Turns a shy teen mirror-apprentice into an accomplished lake astrolabe master whose personal metaphor—needing one still anchor point to measure the turning sky—seals the romance.

#### 40. `story_seed2_vuong_kim_tri` — *Giá Trị Của Một Lời Hẹn* / *The Worth of an Unpriced Promise*
- **Act:** Act II (Young Seed Phase-2) · **Events:** `3` (`st_s2_vkt_1`, `2`, `3`)
- **Featured Cast & Sects:** Vương Kim Tri (`vuong_kim_tri`, Thiên Bảo Trai)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Bảo Trai / Thu Thủy Loan (`R12`); `year >= 1221`; `vuong_kim_tri` alive.
- **Synopsis:** Presiding over Vật Hoa Market with three orbiting brass weights, Vương Kim Tri uncovers a chest of counterfeit-sealed ore planted by Tiền Ngũ Phân's faction on Phan Vật Hoa's gilded scales to frame junior appraisers. After defeating the trap together, she places her battered youth keepsake on one brass pan in the quiet back parlor—leaving the other empty to name the treasure beyond appraisal (`dao_lu`).
- **Design Goal:** Rewards players who saw past Thiên Bảo Trai's mercenary surface, completing Vương Kim Tri's arc from clever apprentice to incorruptible custodian of trade standards.

#### 41. `story_seed2_diep_suong_ngai` — *Sương Nga Nở Hoa Đêm* / *Frost-Moths Over the Night Blossom*
- **Act:** Act II (Young Seed Phase-2) · **Events:** `3` (`st_s2_dsn_1`, `2`, `3`)
- **Featured Cast & Sects:** Diệp Sương Ngải (`diep_suong_ngai`, Thải Chi Cốc)
- **Trigger / Year Conditions:** `on_arrive` at Thải Chi Cốc / Cửu Khúc Xuyên (`R5`); `year >= 1222`; `diep_suong_ngai` alive.
- **Synopsis:** Surrounded by three luminous frost-moths over night-blooming jade lingzhi, mature Diệp Sương Ngải keeps a pre-dawn vigil at the mist kiln condensing rare life-extending dew when a sudden cold snap rolls into the valley. Sheltering the moths and dew-petals together brings a pale pink sunrise where she pours two cups of newly brewed dew beside her original moth hairpin (`dao_lu`).
- **Design Goal:** Provides a hushed, restorative pastoral romance arc that honors patient caretaking and small-sect agrarian dignity.

#### 42. `story_seed2_ninh_da_dang` — *Bến Đèn Đêm Không Lạc* / *The Ferry Lantern That Never Dims*
- **Act:** Act II (Young Seed Phase-2) · **Events:** `4` (`st_s2_ndd_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Ninh Dạ Đăng (`ninh_da_dang`, Tán Tu)
- **Trigger / Year Conditions:** `on_arrive` at Lạc Hà Tông / Ngư Ca Xuyên (`R13`) / Thê Ngô Lĩnh (`R16`); `year >= 1221`; `ninh_da_dang` alive.
- **Synopsis:** Now famous across three provinces for her three floating amber-violet shoal beacons, grown Ninh Dạ Đăng confronts Đoan Mộc Thính's toll-pickets who have stretched river chains across the fogbound narrows to trap fleeing mortals and wounded rogues. Breaking the chains together leads either to her unlacing her travel boots beside a warm hearth with her silver pin unfastened (`3a`, `dao_lu`) or a light-hearted lantern-shadow contest on the stone bridge (`3b`, rival).
- **Design Goal:** Completes the wandering-seed fantasy—demonstrating that even without a Great Sect backing her, Ninh Dạ Đăng became a protective legend of the Eastern ferries.

---

### 2.5 Act III — Multi-Character Continental Ensemble Sagas (`10` Stories · `38` Events)
*Staging pack:* [`pack_act3_ensemble_sagas.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act3_2026_12_05/pack_act3_ensemble_sagas.json)

#### 43. `story_ens_prodigy_backstage` — *Thập Phương Tân Tú: Sau Bức Màn* / *Ten-Directions Prodigy: Backstage*
- **Act:** Act III (Continental Ensemble) · **Events:** `4` (`st_ens_pb_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Thẩm Chiếu Ảnh & Khương Trực Kiếm (Thiên Xu Tông), Triệu Xích Hà & Tô Mộ Vân (Lạc Hà Tông), Bạch Ngưng Lộ (Băng Tâm Các)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Xu Tông / Lạc Hà Tông / `R14`/`R11` / market or city; `year >= 1210`; all 5 prodigies alive.
- **Synopsis:** Behind the tournament curtains, Khương Trực Kiếm challenges Triệu Xích Hà's scabbard under strict rules until Thẩm Chiếu Ảnh's dual-mirror sense detects a blackened sabotage wire cross-linking Bạch Ngưng Lộ's Ice node with Triệu Xích Hà's Flame node to rig bets. Uniting the five youths either produces a private Five-Youth Accord beneath the rear stone arch (`3a`) or a dramatic torchlit exposure of the rigged wager ledger before the tribunal dais (`3b`).
- **Design Goal:** Turns the Ten-Directions Prodigy Assembly from a headline into a lived cross-sect youth ensemble, forging friendships across rival Great Sects early in the century.

#### 44. `story_ens_ice_fire_vein` — *Băng Hỏa Giao Mạch: Ước Bắc Nam* / *Ice and Flame: North-South Pact*
- **Act:** Act III (Continental Ensemble) · **Events:** `4` (`st_ens_if_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Tô Cẩm Loan (Phượng Minh Cung), Tần Tuyết Cầm & Bạch Ngưng Lộ (Băng Tâm Các)
- **Trigger / Year Conditions:** `on_arrive` at Phượng Minh Cung / Băng Tâm Các / `R9`/`R16`/`R20` / market, city, or spirit vein; `year >= 1218`; all 3 alive.
- **Synopsis:** Plain lacquer crates at a relay post radiate freezing chill—smuggled Northern Cold-Jade intended to collar an unstable Southern volcanic crucible; inside the test vault, an earth-fire surge forces Bạch Ngưng Lộ's living rime, Tần Tuyết Cầm's frost zither, and Tô Cẩm Loan's phoenix control into desperate harmony. Afterwards, the player brokers either a secret Cold-Jade Corridor pact over warm mist-tea (`3a`) or stands beside them during a tense elder audit over covert exports (`3b`).
- **Design Goal:** Bridges the continent's North–South elemental extremes (Frost vs. Flame), demonstrating how younger reformists cooperate secretly even when conservative elders feud.

#### 45. `story_ens_eclipse_altar` — *Nhật Thực Chi Dạ: Thiên Xu Đàn* / *Eclipse Night: Star-Pivot Altar*
- **Act:** Act III (Continental Ensemble) · **Events:** `4` (`st_ens_ea_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Thẩm Chiếu Ảnh & Vệ Tinh Hàn (Thiên Xu Tông), Ngu Tịch Nguyệt (Hàm Nguyệt Trang), Ninh Dạ Đăng (Tán Tu)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Xu Tông / Hàm Nguyệt Trang / `R14`/`R15`/`R10`; `year >= 1238`; all 4 alive.
- **Synopsis:** Ahead of the `1242` Solar Eclipse, North Pivot compass needles shudder off true north, uniting Thiên Xu jurist Vệ Tinh Hàn, Eclipse prodigy Thẩm Chiếu Ảnh, Hàm Nguyệt stargazer Ngu Tịch Nguyệt, and rogue lantern-keeper Ninh Dạ Đăng across all four corners of the eclipsed altar during totality. Depending on how the player channels the surge, either the corona restores cleanly above the plains (`3a`) or the ancient outer seal splits open to reveal clearer skies and recalculations (`3b`).
- **Design Goal:** Gives the mid-century `Y1242` Solar Eclipse a playable four-corner ensemble climax linking Great Sect, middle sect, and unaligned *Tán Tu* perspectives.

#### 46. `story_ens_thirteen_pavilions` — *Thập Tam Các: Liên Minh Trung Môn* / *League of Thirteen Pavilions*
- **Act:** Act III (Continental Ensemble) · **Events:** `4` (`st_ens_tp_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Kim Ngọc Khê (Thiên Bảo Trai), Ngu Tịch Nguyệt (Hàm Nguyệt Trang), Liễu Bình Lan (Bình Thủy Môn), Hạ Triều Dao (Lãng Đào Môn), Lâm Chiếu Loan (Minh Loan Các), Tạ Trúc Quân (Trúc Thực Viên)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Bảo / Bình Thủy / Lãng Đào / Hàm Nguyệt / `R12`/`R5`/`R10`; `year >= 1225`; all 6 alive.
- **Synopsis:** Six middle-sect delegates gather behind closed riverfront doors to resist predatory Great-Sect tariff hikes; when Great-Sect tax envoys march on the harbor gate with sealing writs, Lâm Chiếu Loan's acoustic mirror catches their whispered price-gouging scheme and Ngu Tịch Nguyệt exposes their harbor ledger. The player's leadership either stamps the united Charter of the Thirteen Pavilions (`3a`) or fractures the summit into a harbor walkout (`3b`).
- **Design Goal:** Gives the `43` middle sects collective political agency—foreshadowing Act V's `Y1296–1302` Middle-Sect Autonomy movement with an unforgettable six-woman commercial summit.

#### 47. `story_ens_scarlet_night_tide` — *Hồng Đậu Dạ Quang: Ám Triều Nam* / *Scarlet Bean and Nightglow*
- **Act:** Act III (Continental Ensemble) · **Events:** `4` (`st_ens_sn_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Tống Hồng Tụ (Hồng Đậu Trang), Đàm Dạ Hỏa (Dạ Quang Môn), Thẩm Tịch Vũ (Thính Vũ Lâu)
- **Trigger / Year Conditions:** `on_arrive` at Hồng Đậu / Dạ Quang / Thính Vũ / `R8`/`R18`/`R19`; `year >= 1220`; all 3 alive.
- **Synopsis:** Under rain-soaked night-market eaves, Hồng Đậu Trang's thorn-tagged "poison" jars actually hold clean fever-antidote for flooded villages; when righteous inspection squads seal all four gates, three gray-zone survival codes clash—Tống Hồng Tụ's masked mercy, Đàm Dạ Hỏa's desert justice against a slave-factor, and Thẩm Tịch Vũ's veiled surveillance. They resolve either over quiet unpoisoned tea after delivering every cure (`3a`) or in a tense dawn reckoning at the mist gate (`3b`).
- **Design Goal:** Explores the continent's moral twilight—showing that demonic/covert middle sects operate on complex survival ethics rather than cartoon villainy.

#### 48. `story_ens_southern_storm_sea` — *Lôi Triều Nam Hải: Liên Châu Độ* / *Thunder Tide of Southern Sea*
- **Act:** Act III (Continental Ensemble) · **Events:** `3` (`st_ens_ss_1`, `2`, `3`)
- **Featured Cast & Sects:** Hạ Triều Dao & Phàn Kinh Đào (Lãng Đào Môn), Sa Kình Nhi (Bình Thủy Môn), Lâm Thúy Uyển (Thúy Vi Tông)
- **Trigger / Year Conditions:** `on_arrive` at Lãng Đào / Bình Thủy / Thúy Vi / `R10`/`R12`/`R2` / island, lake, or city; `year >= 1222`; all 4 alive.
- **Synopsis:** As a sunken Nascent Soul galleon rises between jagged shoals under black squall-clouds, coastal crews converge to unlock its star-iron chest—only for a lethal thunder-tide to shatter the mainmast, forcing Phàn Kinh Đào to secretly ground stray lightning with his hidden Thunder root while Sa Kình Nhi and Lâm Thúy Uyển calm sea currents and beasts. Over a lantern-warm quay tavern afterward, the four split ancient sea-charts, Cold Iron, and a resonant bronze tide-bell.
- **Design Goal:** Delivers a swashbuckling maritime treasure-salvage adventure that showcases the Southern Sea's coastal sects working across sect boundaries.

#### 49. `story_ens_verdant_beast_pulse` — *Tùng Đào Cổ Dược & Bách Thú* / *Ancient Roots & Beast Pulse*
- **Act:** Act III (Continental Ensemble) · **Events:** `3` (`st_ens_vb_1`, `2`, `3`)
- **Featured Cast & Sects:** Hứa Thanh Đào & Đỗ Thanh Tiêu (Tùng Đào Cung), Lâm Thúy Uyển & Sầm Mạn Đằng (Thúy Vi Tông), Tống Thúy Vũ (Bách Vũ Các)
- **Trigger / Year Conditions:** `on_arrive` at Tùng Đào / Thúy Vi / Bách Vũ / `R4`/`R3`/`R16` / forest, spirit vein, or beast lair; `year >= 1216`; all 5 alive.
- **Synopsis:** When a centuries-scarred border spirit-vein bursts into jade-dew shoots, greedy outer harvesters plant iron snares to rip up the ancient root-herbs whole, panicking wild beast packs against the ward perimeter. Two generations of Tùng Đào alchemists and Thúy Vi beast-keepers—flanked by Bách Vũ canopy archer Tống Thúy Vũ—combine flute cadence, living vines, and life-wood essence to forge a lasting Covenant of Herb-Grove and Beast Sanctuary.
- **Design Goal:** Unites the continent's Wood/Life/Beast lineages across three sects and two generations (mentor + prodigy pairs), visually paying off Hứa Thanh Đào's 300-year root-vein oath.

#### 50. `story_ens_starfall_vault` — *Vân Đồ Tàn Bi: Khai Cổ Khố* / *Cloud-Chart & Starfall Vault*
- **Act:** Act III (Continental Ensemble) · **Events:** `4` (`st_ens_sv_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Cù Vân Đồ (Vân Khởi Quán), Tống Mặc Tinh (Họa Tinh Đường), Vương Kim Tri (Thiên Bảo Trai), Chử Xích Thiết (Hồng Lô Cốc)
- **Trigger / Year Conditions:** `on_arrive` at Vân Khởi / Họa Tinh / Thiên Bảo / Hồng Lô / `R3`/`R6`/`R12` / ruin, mine, spirit vein, or peak; `year >= 1228`; all 4 alive.
- **Synopsis:** Four middle-sect artisans—geomancer Cù Vân Đồ, star-painter Tống Mặc Tinh, appraiser Vương Kim Tri, and volcano-smith Chử Xích Thiết—decode a pre-cataclysm Dipper stele and work together to unseal a pressurized star-iron vault door without shattering it. Depending on player choice, they either cleanly share the pre-cataclysm leyline rubbings, star-iron blanks, and antique seal-dies (`3a`) or defend the vault core against greedy broker retinues swarming the shaft (`3b`).
- **Design Goal:** Celebrates the "craftsman heist" fantasy—letting four non-combatant middle-sect specialists (geomancy, ink-arrays, appraisal, smithing) headline an epic dungeon delve.

#### 51. `story_ens_autumn_lantern_banquet` — *Hồng Nhan Tứ Tuyệt: Đêm Thu* / *Autumn Banquet: Four Heroines*
- **Act:** Act III (Continental Ensemble) · **Events:** `4` (`st_ens_al_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Tô Cẩm Loan (Phượng Minh Cung), Tần Tuyết Cầm (Băng Tâm Các), Thẩm Chiếu Ảnh (Thiên Xu Tông), Tống Hồng Tụ (Hồng Đậu Trang)
- **Trigger / Year Conditions:** `on_arrive` at lake, city, or blessed land / `R10`/`R12`/`R14`; `year >= 1224`; all 4 alive.
- **Synopsis:** Four celebrated women from four rival traditions—vermilion fan, frost zither, eclipse mirror, and velvet thorn-silk—share one rosewood table above an autumn lake, trading dazzling contests of grace where Tần Tuyết Cầm frosts cup rims and Tô Cẩm Loan melts them with warm fan-air. The evening ends either in a rare four-way osmanthus-wine harmony beneath four colored lanterns (`3a`) or a lingering moonlit keepsake exchange on the stone bridge (`3b`).
- **Design Goal:** Delivers the quintessential classical *xianxia* salon set-piece—pure wit, elegance, and cross-sect heroine chemistry without needing a monster battle to create tension.

#### 52. `story_ens_century_promise` — *Thế Hệ Kế Thừa: Hẹn Trăm Năm* / *Inheritors: A Century Promise*
- **Act:** Act III (Continental Ensemble) · **Events:** `4` (`st_ens_cp_1`, `2`, `3a`, `3b`)
- **Featured Cast & Sects:** Thẩm Chiếu Ảnh (Thiên Xu Tông), Tô Cẩm Loan (Phượng Minh Cung), Bạch Ngưng Lộ (Băng Tâm Các), Triệu Xích Hà (Lạc Hà Tông), Đỗ Thanh Tiêu (Tùng Đào Cung), Ninh Dạ Đăng (Tán Tu)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Xu Tông / `R14`/`R15` / great seat, blessed land, or peak; `year >= 1255`; player `realm >= 2` (Core Formation+); all 6 alive.
- **Synopsis:** Half a century after their youth, six familiar faces—now standing as Core Formation and Nascent Soul pillars—converge on the sundial terrace just as a deep continental spirit-vein tremor threatens to make Phượng Minh flame and Băng Tâm frost recoil against North Pivot light. Calming the pulse together lets the player shape the century's ideology: carving a formal Century Compact into a white-jade stele (`3a`) or swearing an Oath of the Open Horizon that rejects rigid stone tablets (`3b`).
- **Design Goal:** Serves as the emotional mid-century summit of Acts I–III—rewarding long-horizon players with a reunion of characters they watched grow up from teenagers into continental pillars.

---

### 2.6 Act VI — Next-Generation Arrival Romance & Dao Stories (`8` Stories · `30` Events)
*Staging pack:* [`pack_act6_arrival_stories.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act6_2026_12_05/pack_act6_arrival_stories.json)

#### 53. `story_arr_01_to_ngan_tuyet` — *Ngân Tuyết: Sương Hoa Đo Mạch* / *Silver Frost: Hoarfrost Veins*
- **Act:** Act VI (Arrival Romance & Dao) · **Events:** `4` (`st_arr_01_a..d`)
- **Featured Cast & Sects:** Tô Ngân Tuyết (`to_ngan_tuyet`, Băng Tâm Các; cameos: Tiết Hàn Mai, Sở Ngọc Hồ, Sở Hàn Y)
- **Trigger / Year Conditions:** `on_arrive` at Băng Tâm Các / Ngọc Hồ Sơn (`R7`); world flag `cl_arrived_to_ngan_tuyet` (`Y1214–1218`); `to_ngan_tuyet` alive.
- **Synopsis:** Surveying indigo frost-vein fractures left by the `1213` Glacier Cold-Tide with a silver hoarfrost hairpin, young Tô Ngân Tuyết shares her frost-vein ledger in the scriptorium beside Elder Tiết Hàn Mai, then proves her restrained Hoarfrost Blossom swordplay against Sở Hàn Y on the frozen terrace before Sect Master Sở Ngọc Hồ. On a clear winter night atop Hồi Lộ Phong, she offers a carved second silver hairpin (`dao_lu` / companion path).
- **Design Goal:** Turns the very first Act IV arrival into a reactive post-Cold-Tide heroine whose arc directly reflects `Y1213` world consequences and Băng Tâm Các's next generation.

#### 54. `story_arr_02_tieu_thien_chi` — *Thiên Chỉ: Thất Tinh Định Trận* / *Seven Stars: Dial of the Frontier*
- **Act:** Act VI (Arrival Romance & Dao) · **Events:** `4` (`st_arr_02_a..d`)
- **Featured Cast & Sects:** Tiêu Thiên Chỉ (`tieu_thien_chi`, Thiên Xu Tông; cameos: Doãn Hi Hòa, Nhiếp Minh Tiễn, Doãn Ngọc Hành)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Xu Tông / Thiên Tuyền Nguyên (`R14`); world flag `cl_arrived_tieu_thien_chi` (`Y1216–1220`); `tieu_thien_chi` alive.
- **Synopsis:** Fresh from the First Rising Stars Assembly, array-scholar Tiêu Thiên Chỉ notices a click in her seven-star bronze compass along Tinh Lạc Hồ, uncovers a cracked boundary pillar beneath Bàn Căn Mạch with Elder Nhiếp Minh Tiễn, and refuses to let stewards fudge Thiên Quyền Market's ward drift during Sect Master Doãn Ngọc Hành's audit. Beneath clear observatory starlight, she engraves twin stars inside the inner bronze ring of her perfectly balanced dial.
- **Design Goal:** Gives Thiên Xu Tông a bright, precision-obsessed next-gen arrayist whose honesty under bureaucratic audit anchors frontier ward engineering as a romantic/Dao motif.

#### 55. `story_arr_03_chu_hoa_linh` — *Hòa Linh: Tàn Tro Phượng Hỏa* / *Gentle Ember: Phoenix Plume*
- **Act:** Act VI (Arrival Romance & Dao) · **Events:** `4` (`st_arr_03_a..d`)
- **Featured Cast & Sects:** Chu Hòa Linh (`chu_hoa_linh`, Phượng Minh Cung; cameos: Chúc Hiểu Nghi, Hoa Triêu Dương, Du Diễm Ca)
- **Trigger / Year Conditions:** `on_arrive` at Phượng Minh Cung / Đan Huyệt Châu (`R20`); world flag `cl_arrived_chu_hoa_linh` (`Y1220–1225`); `chu_hoa_linh` alive.
- **Synopsis:** Carrying a gentle healing ember from the `1219` Phoenix-Ash Ruin, Chu Hòa Linh mends burn-scarred meridians by Chu Sa Tuyền, raises a sheltering fire-screen with Chúc Hiểu Nghi when Đan Thạch Khoáng vents scalding ash over Tang Điền Trấn, and proves before Sect Master Hoa Triêu Dương that sheltering flame can endure Du Diễm Ca's ferocious phoenix blaze. On the basalt shore of Dục Nhật Đảo in fine night rain, her unquenched ember warms the player's palm.
- **Design Goal:** Expands Phượng Minh Cung's elemental identity beyond destructive fire by introducing a protective, healing-flame heroine shaped directly by the `1219` ruin opening.

#### 56. `story_arr_04_mai_nhu_suong` — *Như Sương: Ba Chiêu Hàn Mai* / *Winter Plum: Three Honest Cuts*
- **Act:** Act VI (Arrival Romance & Dao) · **Events:** `3` (`st_arr_04_a..c`)
- **Featured Cast & Sects:** Mai Như Sương (`mai_nhu_suong`, Ngạo Tuyết Phái; cameos: Phó Ngạo Sương, Lăng Đạp Tuyết)
- **Trigger / Year Conditions:** `on_arrive` at Ngạo Tuyết Phái / Cửu Khúc Xuyên (`R5`); world flag `cl_arrived_mai_nhu_suong` (`Y1222–1226`); `mai_nhu_suong` alive.
- **Synopsis:** Bluntly calling out three wasted strokes from boastful sword-duelists at Đào Sa Market, Ngạo Tuyết swordswoman Mai Như Sương is assigned by Sect Master Lăng Đạp Tuyết to hold the frozen river crossing near Hàn Mai Thôn against armed ruffians with three unyielding strokes. At quiet Tĩnh Thủy Quán under late-winter plum blossoms, she skips flowery speech and lays her dark plum-wood pin directly on the stone table for the player.
- **Design Goal:** Gives a beloved middle sword sect (Ngạo Tuyết Phái) a crisp, zero-pretense arrival romance focused on austere sword truth and direct loyalty.

#### 57. `story_arr_05_diep_hoang_ha` — *Hoàng Hà: Kiếm Ảnh Ráng Chiều* / *Dusk-Glow Blade of Ngư Ca*
- **Act:** Act VI (Arrival Romance & Dao) · **Events:** `4` (`st_arr_05_a..d`)
- **Featured Cast & Sects:** Diệp Hoàng Hà (`diep_hoang_ha`, Lạc Hà Tông; cameos: Hình Lạc Nhạn, Tăng Vân Tiêu, Tô Vãn Chiếu)
- **Trigger / Year Conditions:** `on_arrive` at Lạc Hà Tông / Ngư Ca Xuyên (`R13`); world flag `cl_arrived_diep_hoang_ha` (`Y1230–1236`); `diep_hoang_ha` alive.
- **Synopsis:** Unsealing sunset wine at Hạc Đinh Market after the Second Rising Stars Assembly, carefree swordswoman Diệp Hoàng Hà is accused by Tăng Vân Tiêu of shirking river-escort duty amid `1231` Sword-Rain Stele ripples—when she was actually patrolling covertly—before setting the sky ablaze in Sect Master Tô Vãn Chiếu's evening sword trial. Drifting by skiff across golden dusk waters, she unties her crimson-dusk sword tassel beside a gourd of plum wine.
- **Design Goal:** Refreshes Lạc Hà Tông in the 1230s with a joyful, wine-and-blade free spirit who echoes the `1231` Sword-Rain Stele while keeping mid-century playthroughs vibrant.

#### 58. `story_arr_06_khang_kim_uyen` — *Kim Uyên: Ngọc Nhãn Thu Thủy* / *Golden Eye: Thu Thủy Ledgers*
- **Act:** Act VI (Arrival Romance & Dao) · **Events:** `4` (`st_arr_06_a..d`)
- **Featured Cast & Sects:** Khang Kim Uyên (`khang_kim_uyen`, Thiên Bảo Trai; cameos: Khang Thiên Chùy, Phan Vật Hoa)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Bảo Trai / Thu Thủy Loan (`R12`); world flag `cl_arrived_khang_kim_uyen` (`Y1237–1242`); `khang_kim_uyen` alive.
- **Synopsis:** Spotting a counterfeit Core Formation spirit-ore seal at a single glance on Vật Hoa Market, Khang Kim Uyên resists Elder Khang Thiên Chùy's pressure to rubber-stamp shady night-market wares for clan coffers, then wins Thu Thủy Loan's trade-seal authority in Sect Master Phan Vật Hoa's open appraisal test. Late at night in the locked upper gallery, she sets down her loupe beside cooled tea and asks what lies beyond silver scales.
- **Design Goal:** Deepens Thiên Bảo Trai's multi-generational mercantile saga in the 1240s, pitting clan nepotism against personal integrity in high-stakes appraisals.

#### 59. `story_arr_07_le_tu_vu` — *Tử Vũ: Chuông Sấm Đêm Nhật Thực* / *Storm-Violet: Eclipse Thunder*
- **Act:** Act VI (Arrival Romance & Dao) · **Events:** `4` (`st_arr_07_a..d`)
- **Featured Cast & Sects:** Lệ Tử Vũ (`le_tu_vu`, Thính Vũ Lâu; cameos: Mạnh Lưu Ly, Ung Thính Thiền, Mạnh Dạ Vũ)
- **Trigger / Year Conditions:** `on_arrive` at Thính Vũ Lâu / Kinh Trập Sơn (`R19`); world flag `cl_arrived_le_tu_vu` (`Y1242–1246`); `le_tu_vu` alive.
- **Synopsis:** Emerging in post-`1242` Solar Eclipse storm-violet trim with a bronze bell beside Mạnh Lưu Ly, Lệ Tử Vũ investigates wild lightning in Tiêu Đồng Lâm where Ung Thính Thiền blames woodcutters for stolen storm-wood, uncovering deeper awakening continental qi surges before Tower Master Mạnh Dạ Vũ. As the cloudburst breaks over Thính Vũ Lâu's eaves, she unties her storm-bell cord to share one unburdened thunder-beat with the player.
- **Design Goal:** Links the `1242` Solar Eclipse directly to Act V's awakening Heaven-Earth qi shifts through a thunder-aligned Thính Vũ investigator.

#### 60. `story_arr_08_nguyet_thanh_tra` — *Thanh Trà: Ấm Trà Đêm Trăng* / *Moonlit Tea: Eve of the 1300s*
- **Act:** Act VI (Arrival Romance & Dao) · **Events:** `3` (`st_arr_08_a..c`)
- **Featured Cast & Sects:** Nguyệt Thanh Trà (`nguyet_thanh_tra`, Tán Tu; cameo: Nghê Hồng Đậu)
- **Trigger / Year Conditions:** `on_arrive` in Lãnh Nguyệt Lâm (`R1`) / town, lake, or forest; world flag `cl_arrived_nguyet_thanh_tra` (`Y1288–1295`); `nguyet_thanh_tra` alive.
- **Synopsis:** Amid late-century leyline unrest and the `1288` spring blight, unaligned tea-master Nguyệt Thanh Trà brews calming Hạo Nguyệt moon-dew tea beneath bamboo groves and soothes miasma-stricken young disciples sent by Nghê Hồng Đậu. Under a full moon mirrored across Hạo Nguyệt Hồ, she sets two celadon cups on a lakeside boulder—offering one shared kettle to weather the turbulent 1300s together.
- **Design Goal:** Ensures even players 90 years deep into a campaign meet a brand-new, soothing late-century companion whose Tea Dao grounds the frenetic transition into the 1300s.

---

### 2.7 Act VI — World-Era, Geopolitical & Mythic Sagas (`8` Stories · `30` Events)
*Staging pack:* [`pack_act6_world_era_sagas.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/design/world/depth/act6_2026_12_05/pack_act6_world_era_sagas.json)

#### 61. `story_a5_01_celestial_observatory` — *Thiên Thê Quan Tinh: Công Trình Trăm Năm* / *The Celestial Observatory: Building a Wonder*
- **Act:** Act VI (World-Era Saga) · **Events:** `4` (`st_a5_01_a..d`)
- **Featured Cast & Sects:** Thẩm Chiếu Ảnh, Vệ Tinh Hàn & Doãn Ngọc Hành (Thiên Xu Tông), Thẩm Bắc Thần (Củng Tinh Quán)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Xu / Củng Tinh / `R14`/`R15` / city, great seat, or minor seat; world flag `era_04_celestial_observatory_fired` (`Y1209+`); all 4 alive.
- **Synopsis:** Tremors shake the scaffolding of the newly founded Celestial Cloud Ladder, leading into a bedrock trench where a buried pre-migration stele siphons starlight from the main pillars. Working with Doãn Ngọc Hành, Vệ Tinh Hàn, Thẩm Chiếu Ảnh, and Củng Tinh Quán's Thẩm Bắc Thần, the player chooses between raising the capstone in a Night of Alignment (`c`) or descending into the buried pre-migration eclipse dome beneath the plinth (`d`).
- **Design Goal:** Turns Act V's `great_project_start` mechanic from an economic progress bar into a tangible architectural mystery uniting Great and minor astronomical sects.

#### 62. `story_a5_02_western_drought_rain` — *Tây Cương Cầu Vũ: Bách Thảo Khô Héo* / *Prayers for Rain: The Great Western Drought*
- **Act:** Act VI (World-Era Saga) · **Events:** `4` (`st_a5_02_a..d`)
- **Featured Cast & Sects:** Viên Cô Yên (Trấn Sa Đường), Sở Ngọc Hồ (Băng Tâm Các), Hạng Dạ Bôi (Dạ Quang Môn), Nghiêm Linh Chi (Thải Chi Cốc)
- **Trigger / Year Conditions:** `on_arrive` at Trấn Sa / Băng Tâm / Dạ Quang / `R8`/`R7`/`R9` / market, town, or city; world flag `era_08_western_drought_fired` (`Y1216+`); all 4 alive.
- **Synopsis:** During the `1216` Great Western Drought, salt-crusted cisterns unite Trấn Sa Đường's Viên Cô Yên and Băng Tâm Sect Head Sở Ngọc Hồ, only to uncover thirty hoarded crates of relief pills guarded by Dạ Quang Môn's Hạng Dạ Bôi above a sun-baked fissure rich in rare drought-tempered amber seams. The player decides whether to unseal the Jade Vessel atop a rain-altar to drench the parched western bazaars (`c`) or harvest the desert's amber spirit stones and crimson roots before the fissure seals (`d`).
- **Design Goal:** Dramatizes Act V's regional Great Drought (`region_qi_shift` negative scar) with a sharp moral dilemma between humanitarian relief and crisis profiteering.

#### 63. `story_a5_03_dynastic_wedding_intrigue` — *Hoa Chúc Ngầm Đao: Đám Cưới Liên Minh* / *Blades Beneath the Lanterns: The Alliance Wedding*
- **Act:** Act VI (World-Era Saga) · **Events:** `4` (`st_a5_03_a..d`)
- **Featured Cast & Sects:** Tô Cẩm Loan (Phượng Minh Cung), Phương Trực Ngôn (Thiên Xu Tông)
- **Trigger / Year Conditions:** `on_arrive` at Tùng Đào / Thúy Vi / Lạc Hà / Phượng Minh / `R3`/`R4`/`R13`/`R16` / city or sect seat; world flag `geo_marriage_1217_fired` OR `geo_marriage_1237_fired`; both alive.
- **Synopsis:** Beneath crimson wedding lanterns of a Great-Sect dynastic alliance wedding, Tô Cẩm Loan spots an old blood-feud cipher leaking slow venom into the dowry wine, and Thiên Xu jurist Phương Trực Ngôn pins an ash-cloaked assassin carrying a hardliner conspiracy compact. The player resolves the crisis either by raising public wedding cups to openly reaffirm the pact (`c`) or brokering a quiet dawn restitution and writ of passage inside a shuttered study (`d`).
- **Design Goal:** Lets the player physically step inside Act V's `royal_marriage` diplomatic events as a high-society court thriller, showing that dynastic treaties have lethal enemies.

#### 64. `story_a5_04_phantom_night_market` — *Hắc Thị Quỷ Phiên: Mười Đêm Bóng Tối* / *Ten Nights of the Phantom Market*
- **Act:** Act VI (World-Era Saga) · **Events:** `4` (`st_a5_04_a..d`)
- **Featured Cast & Sects:** Tống Hồng Tụ (Hồng Đậu Trang), Đàm Dạ Hỏa (Dạ Quang Môn), Vương Kim Tri (Thiên Bảo Trai)
- **Trigger / Year Conditions:** `on_arrive` at Thiên Bảo / Hồng Đậu / Dạ Quang / `R12`/`R8`/`R18` / market, city, or town; world flag `phen_09_phantom_night_market_fired` (`Y1226+`); all 3 alive.
- **Synopsis:** On the third night of the `1226` Phantom Night-Market, fox-masked Tống Hồng Tụ and appraiser Vương Kim Tri track a lost pre-migration scripture slab to a tenth-night barge auction while Great-Sect inspectors tighten a lantern cordon outside the hull. The player navigates either a bloodless dawn closure bringing the ancient jade scripture into daylight (`c`) or a shadowy getaway to a willow anchorage with Đàm Dạ Hỏa burning false passes (`d`).
- **Design Goal:** Brings the continent's mythic black-market phenomenon to life with a smoky noir-auction arc uniting three underworld/mercantile specialists.

#### 65. `story_a5_05_thien_dia_awakening` — *Thiên Địa Linh Mạch: Kỷ Nguyên Đổi Mới* / *When Heaven and Earth Shift: The First Awakening*
- **Act:** Act VI (World-Era Saga) · **Events:** `3` (`st_a5_05_a..c`)
- **Featured Cast & Sects:** Đàm Tùng Lại & Đỗ Thanh Tiêu (Tùng Đào Cung), Doãn Ngọc Hành (Thiên Xu Tông), Sầm Mạn Đằng (Thúy Vi Tông)
- **Trigger / Year Conditions:** `on_arrive` at Tùng Đào / Thiên Xu / Thúy Vi / `R4`/`R14`/`R3`/`R5` / spirit vein, forest, peak, or blessed land; world flag `era_18_thien_dia_first_awakening_fired` (`Y1235+`); Đàm Tùng Lại & Doãn Ngọc Hành alive.
- **Synopsis:** As the `1235` First Awakening of Heaven and Earth surges across Eastern and Central spirit veins, Tùng Đào Sect Head Đàm Tùng Lại and Thiên Xu Sect Head Doãn Ngọc Hành confront a stone-scaled ancient guardian beast emerging from a split pre-migration array at the East-Central junction. Pacifying the awakened veins together lets both Great Sect leaders look out at dawn over rejuvenated valleys ushering in a richer era of cultivation.
- **Design Goal:** Gives Act V's sweeping *Thiên Địa* Qi Revival (`region_qi_shift` continental surge) a mythic kaiju-guardian centerpiece starring two sitting Great Sect Masters.

#### 66. `story_a5_06_star_iron_crater` — *Tinh Vẫn Lạc Hải: Tranh Đoạt Thiên Thiết* / *Where the Stars Fell: The Meteorite Crater*
- **Act:** Act VI (World-Era Saga) · **Events:** `4` (`st_a5_06_a..d`)
- **Featured Cast & Sects:** Cát Lưu Quang (Thối Tinh Môn), Tưởng Bách Luyện (Chân Kim Các), Vệ Tinh Hàn (Thiên Xu Tông), Kim Ngọc Khê (Thiên Bảo Trai)
- **Trigger / Year Conditions:** `on_arrive` at Thối Tinh / Chân Kim / Thiên Xu / `R15`/`R14`/`R13` / mine, lake, island, or peak; world flag `phen_02_star_iron_shower_fired` (`Y1244+`); all 4 alive.
- **Synopsis:** White steam rises from a shoreline crater left by the `1244` Star-Iron Meteorite Shower, exposing a cauldron-sized Star-Iron core contested by Chân Kim Các's Tưởng Bách Luyện (demanding sole assaying rights), Thối Tinh Môn's Cát Lưu Quang (urging a shared regional forge), Vệ Tinh Hàn, and Kim Ngọc Khê. The player either kindles a Joint Furnace beside the crater shore (`c`) or wins legal certification to claim a celestial-script core fragment (`d`).
- **Design Goal:** Celebrates forging sects and celestial resource rushes, converting Act V's meteor shower event into a contested artisan-diplomacy story.

#### 67. `story_a5_07_rogue_free_academy` — *Vô Danh Thư Viện: Tiếng Nói Tán Tu* / *The Free Academy: A Voice for the Unaffiliated*
- **Act:** Act VI (World-Era Saga) · **Events:** `4` (`st_a5_07_a..d`)
- **Featured Cast & Sects:** Tống Tọa Vân & Mạc Vân Thư (Vân Khởi Quán), Diệp Tố Quyên (Nhàn Vân Quán), Đinh Phá Sơn & Ninh Dạ Đăng (Tán Tu)
- **Trigger / Year Conditions:** `on_arrive` at Vân Khởi / Nhàn Vân / Thúy Vi / `R3`/`R10`/`R14` / minor seat, city, town, or abode; world flag `phen_07_rogue_free_academy_fired` (`Y1269+`); Tống Tọa Vân, Mạc Vân Thư, Diệp Tố Quyên & Đinh Phá Sơn alive.
- **Synopsis:** After Vân Khởi Quán opens the `1269` Rogue Free Academy to unaffiliated cultivators, Great-Sect inspectors plant boundary stakes demanding invasive manual audits; at a dawn open-courtyard tribunal, Diệp Tố Quyên presents attested shelf-lists while granite-firm Đinh Phá Sơn stands beside hundreds of rogues. The player secures either fiercely independent unbroken shelves beneath crane banners (`c`) or a formal Chartered Commons granting unaffiliated seekers recognized standing (`d`).
- **Design Goal:** Gives the continent's *Tán Tu* underclass a constitutional triumph—tying Act V's Free Academy phenomenon directly to Act I rogue heroes Đinh Phá Sơn and Ninh Dạ Đăng.

#### 68. `story_a5_08_century_lanterns_epilogue` — *Hoa Đăng Bách Niên: Hồi Ức Cửu Châu* / *Lanterns of a Hundred Years: Nine Provinces*
- **Act:** Act VI (World-Era Saga) · **Events:** `3` (`st_a5_08_a..c`)
- **Featured Cast & Sects:** Doãn Ngọc Hành & Thẩm Chiếu Ảnh (Thiên Xu Tông), Đàm Tùng Lại (Tùng Đào Cung), Mạc Quy Khư & Ninh Dạ Đăng (Tán Tu); cameos: Hoa Triêu Dương, Sở Ngọc Hồ
- **Trigger / Year Conditions:** `on_arrive` at great/minor seat, city, lake, or blessed land / `R14`/`R4`/`R13`/`R16`/`R8`; `year >= 1340`; world flag `phen_16_century_lanterns_fired` OR `era_20_grand_spirit_tide_fired`; Doãn Ngọc Hành & Đàm Tùng Lại alive.
- **Synopsis:** After more than a century of turning eras, the `1340` Century Spirit-Tide and `1346` Century Lanterns gather frosted-temple legends—Doãn Ngọc Hành, Đàm Tùng Lại, Hoa Triêu Dương, Sở Ngọc Hồ, Mạc Quy Khư, and the once-young Thẩm Chiếu Ảnh and Ninh Dạ Đăng—around a blank white-jade Century Stele at the riverside altar. Together they carve the memory of the nine provinces' century as the final sky-lantern fades into the first dawn of a new era.
- **Design Goal:** Provides the grand elegiac capstone to a 140+ year campaign—honoring every war, wonder, romance, and rising generation that shaped the continent since Year 1200.

---

## 3. Living-World Systems & Event Arcs Added Across Acts I–VI

### 3.1 168 Scripted Continental Events (`504` Branches, `Y1204–Y1346`)
*Live source:* [`assets/data/world_scripted_events.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/world_scripted_events.json) · *Engine:* [`scripted_world_events.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/scripted_world_events.gd)  
Every event defines `3` deterministic branches (`player-allied/steered`, `rival/disrupted`, and `default/baseline`) evaluated via `EventStore` world flags with `0` `session.rng` consumption and strict MoneyLedger Formula H conservation.

| Pillar (Act) | Count / Branches | Span | Representative Examples | Overarching Design Goal |
|---|---:|---|---|---|
| **Young Seed Milestones (Act I)** | `32` / `96` | `Y1204–Y1230` | `swe_dps_1204_quarry_stand`, `swe_bnl_1206_truc_co` → `swe_bnl_1222_ket_dan`, `swe_tca_1207_eclipse_array` → `swe_tca_1223_ket_dan` (all `16` Seeds × 2 waves) | Drive organic 25-year coming-of-age growth (`Luyện Khí → Trúc Cơ → Kết Đan`), awakening canonical Dao Ways and flipping portraits from `p0` youth to `__p1` prime automatically. |
| **Heroine Turning Points (Act I)** | `6` / `18` | `Y1209–Y1224` | `swe_knk_1209_ket_dan`, `swe_htd_1212_ket_dan`, `swe_lbl_1214_ket_dan`, `swe_ytd_1216_ket_dan` (`4` `__p1` ascensions); `swe_tcl_1215_seventh_movement`, `swe_lht_1224_crimson_duel` | Give younger heroines visible Core Formation ascensions (`__p1`) and give senior heroines legendary world-chronicle moments the player can influence. |
| **Continental Era Mega-Arcs (Act I)** | `10` / `30` | `Y1206–Y1268` | Three Rising Stars Assemblies (`1206/1226/1246`), Glacier Cold-Tide (`1213`), Phoenix-Ash Ruin (`1219`), Sword-Rain Stele (`1231`), Herb-Vein Bloom (`1236`), Solar Eclipse (`1242`), Nascent Soul Ascensions (`1258` Bạch Ngưng Lộ, `1268` Thẩm Chiếu Ảnh) | Anchor the first 70 years with tentpole continental holidays, calamities, and transcendent ascensions that serve as shared chronological landmarks for quests, rumors, and arrivals. |
| **18 Existing Young Standouts (Act II)** | `36` / `108` | `Y1212–Y1285` | `swe_ex_doan_thuong_hi_1212_ket_dan` → `1267_nguyen_anh`, `swe_ex_ho_tieu_dam_1219/1274`, `swe_ex_trinh_van_thanh_1226/1285` (`18` legacy youth × Core & Nascent Soul waves) | Prevent original Year-1200 youth from stagnating next to Act I Seeds—upgrading `18` legacy characters to full `p0 → __p1 → __p2` aging and Nascent Soul prominence (`34` total 3-phase characters). |
| **Middle-Sect Continental Crises (Act II)** | `24` / `72` | `Y1208–Y1345` | `swe_cr_1208_da_quang_desert_toll`, `swe_cr_1214_le_hoa_tam_kiem_pass`, `swe_cr_1237_ngao_tuyet_phat_y_duel`, `swe_cr_1280_continental_vein_shift`, `swe_cr_1300_continental_middle_sect_league`, `swe_cr_1325_continental_demonic_tide`, `swe_cr_1345_continental_golden_tide` | Give all `43` middle sects regional crises stretching to Year `1345`, making non-Great-Sect borders dynamic and extending campaign storytelling across 150 years. |
| **Systemic Ripple Layer (Act III)** | *43 events / 116 branches overlaid* | `Y1206–Y1345` | `43` baseline `default` ripples + `73` player-agency ripples (`sect_relations`, `market_shock`, `reveal_places`, `22` `place_scar` branches across Tùng Đào, Lê Hoa, Thu Phần, Hàn Diễm, Chúc Dung, etc.) | Ensure scripted history physically mutates diplomacy, commodity markets, hidden map landmarks, and local spiritual qi—diverging dramatically when the player intervenes (`235` sect pairs diverged in Pass B probe). |
| **Grand Geopolitics (Act V)** | `24` / `72` | `Y1208–Y1338` | `5` Wars (`swe_geo_01..05`: Thunder-Sword Ridge `1215` to Flame-and-Sword `1318`), `5` Alliances (`06..10`: Star-Pine `1210` to Century Peace `1338`), `4` Feuds/Schisms (`11..14`: Frost-Flame `1212` to Star-Phoenix `1308`), `4` Trade Charters (`15..18`), `4` Royal Marriages (`19..22`: Đàm Thanh Giang–Hướng Vãn Chu `1217`, Lữ Tẫn Chu–Chúc Hiểu Nghi `1237`, Liễu Ngư Ca–Lam Hàm Sương `1262`, Trình Hi Quang–Hách Ánh Hà `1324`), `2` Vassal Pivots (`23..24`) | Drive macro-historical sect statecraft: player-mediable wars via `SectPolitics` (`border_clash` safe indemnity), enduring diplomatic alliances/feuds, dual-market corridors, player-guardrail-respecting dynastic weddings, and vassal autonomy arcs. |
| **World Eras, Wonders & *Thiên Địa* Qi (Act V)** | `20` / `60` | `Y1209–Y1340` | `3` Golden Ages (`swe_era_01..03`: `1211/1247/1310`), `4` Great Wonders (`04..07`: Celestial Cloud Ladder `1209`, Grand Alchemy Furnace `1229`, Southern Sea Breakwater `1256`, Grand Spirit-Gathering Array `1292`), `3` Great Droughts (`08..10`: `1216/1261/1320`), `3` Unrests (`11..13`: `1221/1271/1328`), `4` Technique Inventions (`14..17`: `1214/1239/1267/1305`), `3` *Thiên Địa* Qi Awakenings (`18..20`: `1235/1284/1340`) | Make the continent breathe in multi-decade ecological, architectural, and technological cycles—shifting regional qi density (`region_qi_shift`), launching fundable Great Projects (`great_project_start`), and spreading new martial/dao arts (`technique_dissemination`). |
| **Mythic, Cultural & Economic Phenomena (Act V)** | `16` / `48` | `Y1219–Y1346` | Beast Pilgrimage (`1222`), Star-Iron Shower (`1244`), Sword Mound Resonance (`1274`), Crimson Lotus Tide (`1314`), Grand Arts Convocation (`1219`), Apothecary Crusade (`1241`), Rogue Free Academy (`1269`), Alchemy Olympiad (`1304`), Phantom Night-Market (`1226`), Twin Mines Reversal (`1259`), Beast-Tamers Compact (`1286`), Anti-Monopoly Charter (`1331`), Mirror Mirage Island (`1232`), Dao Synthesis Debate (`1281`), Tribulation Beacon (`1316`), Century Lanterns (`1346`) | Fill the 150-year timeline with iconic *xianxia* wonders, cultural festivals, black-market booms, and mythic omens that cross-pollinate diplomacy, trade, techniques, and Act VI sagas. |

---

### 3.2 Autonomous Cast Life (`CastLifeEngine` — Acts IV & VI)
*Live source:* [`assets/data/cast_life_events.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/cast_life_events.json) · *Engine:* [`cast_life_engine.gd`](file:///C:/Users/xphuo/IdeaProjects/my-game/src/gameplay/world/cast_life_engine.gd)  
Runs deterministically inside `WorldTicker` S8 across `66` base featured cast (expanding dynamically to `82` as arrivals enter) with `0` `session.rng` draws, zero-flush S2 parity, and a strict `is_player_courting` player-agency lock.

#### A. All 12 Authored 3-Stage NPC-to-NPC Courtship Arcs (`36` Stages: *Spark → Trial → Vow/Parted*)
Every arc branches onto live `SectPolitics` war states (allowing wartime `parted` heartbreak vs. peaceful `dao_lu` union) and halts immediately at any stage if the player claims, courts (`attitude >= 35`), or holds a romance flag on either partner.

| # | Arc ID (Act) | Pair & Sects | VI / EN Title | S1 Trigger / Year | Progression & World-Branching | Design Goal |
|---:|---|---|---|---|---|---|
| 1 | `court_01_dusk_and_storm` (IV) | Triệu Xích Hà (`lac_ha`) + Phàn Kinh Đào (`lang_dao`) | *Kiếm Ráng Gặp Đao Bão* / *Dusk-Sword Meets Storm-Tide Saber* | `Y1231+`, `arc_tan_tu_2_held` | Nine-Bends Sandbar → Rising Squalls → Vow / War-Parted | Pairs two hot-blooded Act I martial seeds across river and sea sects after the Second Assembly. |
| 2 | `court_02_frost_and_granite` (IV) | Bạch Ngưng Lộ (`bang_tam`) + Đinh Phá Sơn (*Tán Tu*) | *Sương Sống Và Đá Núi* / *Living Rime and Mountain Granite* | `Y1222+` | Glacier Shelf Warmth → Shattered Seam → Granite Bench Thaw / Parted | Contrasts an elite Northern ice prodigy with an unaligned mountain titan, bridging sect and rogue worlds. |
| 3 | `court_03_glacier_cairn` (IV) | Văn Thanh Lê (`le_hoa`) + Mạc Tam Phong (`tam_kiem`) | *Đá Mài Nơi Đèo Hồi Lộ* / *Whetstones at Hồi Lộ Pass* | `Y1218+`, any `ov_cr_1214_pass_*` | Winter Solstice Poultice → Three Passes → Pear Blossoms / Parted | Pays off the `Y1214` Lê Hoa Pass crisis with an austere mature romance between two northern middle-sect sword sentinels. |
| 4 | `court_04_sleeve_and_sunset` (IV) | Tiêu Lạc Anh (`lac_ha`) + Thang Vô Tạ (`phat_y`) | *Phất Y Đón Ánh Tà Dương* / *Brushed Sleeve and Sunset Blade* | `Y1220+` | Cup After Tariff Table → Wind-Swept Gorge → Brushed Sleeve & Sun / Parted | Gives a fiery Great-Sect heroine an authentic autonomous rival-to-lover option if unpursued by the player. |
| 5 | `court_05_eclipse_and_iron` (IV) | Thẩm Chiếu Ảnh (`thien_xu`) + Khương Trực Kiếm (`thien_xu`) | *Bóng Nhật Thực Và Thẻ Sắt* / *Eclipse Shadow and Law-Iron Tally* | `Y1226+`, `ov_ktk_ket_dan` | Warm Bronze Shard → Night Watch on Bắc Thần → Sunlight Without Seclusion / Parted | Same-sect Thiên Xu slow burn between Eclipse insight and unbending Law-Iron integrity. |
| 6 | `court_06_dusk_petals_seal` (IV) | Lý Khê Thư (`nam_pho`) + Tạ Quy Yến (`lac_ha`) | *Cánh Hoa Chìm Và Ấn Én* / *Sinking Dusk-Petal and Swallow Seal* | `Y1228+` | Two Halves of Brook-Tide Talisman → Joint Seal Archives → Two Red Seals / Parted | Links two Act II elevated legacy youth across an allied river-and-sword frontier. |
| 7 | `court_07_miasma_millet_jar` (IV) | Đồ Tiểu Liên (`lac_ha`) + Hồ Đăng Sơn (`lac_ha`) | *Hũ Kê Đêm Trăng Tối* / *Millet Jar Before the Miasma Watch* | `Y1224+` | Secret Millet Jar → Dark-Moon Crossing → Homeward from Landing / Parted | Grounds Lạc Hà Tông's frontier patrols in tender, everyday comradeship between legacy disciples. |
| 8 | `court_08_terrace_spirit_grain` (IV) | Mễ Điền Nhi (`thuy_vi`) + Cung Hoàng Tinh (`thuy_vi`) | *Thửa Ruộng Thứ Tư Dưới Trời Thúy Vi* / *The Fourth Spirit-Plot at Thúy Vi* | `Y1221+` | Midnight Watering → Old Family Debt & Ledger → Golden Harvest / Parted | Showcases agrarian spirit-farming life inside Thúy Vi Tông through humble shared labor. |
| 9 | `court_09_pine_gale_and_frost_moth` (VI) | Diệp Sương Ngải (`thai_chi`) + Lưu Tùng Nhai (`tung_dao`) | *Gió Tùng Và Bướm Sương* / *Pine-Gale and the Frost-Moth* | `Y1224+`, `cl_arrived_luu_tung_nhai` | Wormwood Beneath Pines → Frost-Mist Over Terraces → Deep Pine Sea Vow / Parted | Bridges an Act I Young Seed with an Act IV Arrival across two allied Eastern herbal/alchemy houses. |
| 10 | `court_10_still_tide_and_cauldron` (VI) | Thủy Vãn Triều (`binh_thuy`) + Mộc Tĩnh Hoài (`thuy_vi`) | *Triều Lặng Và Lò Dược Xanh* / *Still Tide and the Verdant Cauldron* | `Y1252+`, both `cl_arrived_*` | Herb Skiff Across Strait → Storm-Tide Vigil → Vow / Quiet Pier Parting | Pure next-generation pairing between two Act IV Arrivals linking coastal trade and verdant alchemy. |
| 11 | `court_11_woven_ember_and_starlight` (VI) | Vân Tố Khanh (`chuc_ha`) + Hạng Tinh Sa (`da_quang`) | *Tơ Ráng Chiều Và Ánh Sao Sa Mạc* / *Woven Dusk-Threads and Desert Starlight* | `Y1262+`, both `cl_arrived_*` | Loom-Threads & Desert Starlight → Wartime Star-Signal Silk → Vow / Severed Threads | High-contrast mid-century romance between a silk-weaver and a desert night-blade middle-sect arrival. |
| 12 | `court_12_lunar_mirror_and_dipper_ink` (VI) | Dư Nguyệt Giám (`ham_nguyet`) + Tống Mặc Tinh (`hoa_tinh`) | *Kính Nguyệt Và Mực Bắc Đẩu* / *Lunar Mirror and Dipper Ink* | `Y1226+` | Shared Star-Scroll → Shielding Charts in Wartime Snow → Vow / Clouded Mirror | Unites an Act I lake-astrolabe Seed with an Act II astronomical brush-master across two scholar middle sects. |

#### B. All 16 Timed & Pool-Refill Next-Generation Arrivals (`12F + 4M`, `Y1214–Y1295`, Act IV)
Triggered by continental era flags OR the `or_pool_refill_below` safeguard (replenishing unattached female featured cast automatically if early-generation heroines marry or pass away):
- **Early Wave (`Y1214–Y1226`, `5` casts, refill `< 16`):** Tô Ngân Tuyết (`bang_tam`, `1214`, post-Cold-Tide), Tiêu Thiên Chỉ (`thien_xu`, `1216`, post-Assembly 1), Lưu Tùng Nhai (`tung_dao`, `1218`), Chu Hòa Linh (`phuong_minh`, `1220`, post-Phoenix-Ash), Mai Như Sương (`ngao_tuyet`, `1222`).
- **Mid-Century Wave (`Y1230–Y1252`, `6` casts, refill `< 14`):** Diệp Hoàng Hà (`lac_ha`, `1230`, post-Assembly 2), Mộc Tĩnh Hoài (`thuy_vi`, `1236`, post-Herb Bloom), Khang Kim Uyên (`thien_bao`, `1237`), Lệ Tử Vũ (`thinh_vu`, `1242`, post-Eclipse), Hạng Tinh Sa (`da_quang`, `1246`, post-Assembly 3), Thủy Vãn Triều (`binh_thuy`, `1248`).
- **Late-Century Wave (`Y1258–Y1295`, `5` casts, refill `< 12`):** Vân Tố Khanh (`chuc_ha`, `1258`, post-North Nascent Soul), Bạch Hạc Linh (`cuu_cao`, `1268`, post-Pivot Nascent Soul), Tạ Tuyết Ngạn (*Tán Tu*, `1273`), Lý Tinh Uyên (*Tán Tu*, `1280`), Nguyệt Thanh Trà (*Tán Tu*, `1288`).
- **Design Goal:** Prevents "late-game cast entropy" over 100+ year campaigns by seeding fresh, painted, voiced, romanceable next-generation cultivators whose backstories explicitly grow out of earlier world events.

#### C. All 60 Autonomous Cast-Life Scenarios (Acts IV & VI)
Grouped by design function across `cast_life_events.json` (`36` Act IV + `24` Act VI deep-weave):
1. **Autonomous Ruin & Frontier Expeditions (`12` Act IV: `cl_exp_01..12`):** Unsealing Starfall Ruins, harvesting Glacial Marrow post-1213, rekindling Phoenix Kilns post-1219, raising sunken galleons, calming Hundred-Beast Valley, decoding formation labyrinths, mirage vaults, Thunder-Cliff lightning jade, Eclipse-lit shrines post-1242, and restoring middle-sect crypts. *Goal:* Populate the seasonal chronicle with adventurous off-screen NPC deeds that organically yield items, breakthroughs, and cross-sect camaraderie.
2. **Active Sect-War & Frontier Defense (`10` Act IV: `cl_war_01..10`):** Six `requires_sect_war: true` battlefield scenarios (vanguard charge, holding broken formation walls, behind-lines rescue, rival duels, secret battlefield mercy, war-banner capture) + four frontier patrols/escorts. *Goal:* Turn `SectPolitics` and Act V wars into lived character drama where named NPCs fight, save rivals, or earn scars on live fronts.
3. **Cultivation & Market-Shock Collaboration (`8` Act IV: `cl_cul_01..08`):** Two `requires_market_shock: true` crisis responses (co-refining emergency pills, stabilizing talisman caravans) + Dao debates, dawn sparring, array co-study, beast taming, breakthrough guardian duty, and tea-alchemy tasting. *Goal:* Make economic shocks and quiet seasons alike produce authentic scholarly and martial bonds.
4. **Organic Bond Milestones (`6` Act IV: `cl_bnd_01..06`):** Moonlit and cross-sect sworn-sibling oaths (`ket_nghia`), life-debt repayment (`debt`), rival rematches (`rival`), rivalry escalating into bitter feud (`enmity`), and senior-to-junior mentorship. *Goal:* Keep the continent's social graph organically evolving without requiring player presence.
5. **Act V-Reactive Era & Phenomenon Scenarios (`12` Act VI: `cl_dw_01..12`):** Featured cast directly react to Act V world flags—harvesting the `1244` Star-Iron crater, running `1216` Western Drought relief convoys, kindling the `1229` Grand Alchemy Furnace, sparring in the `1211` Eastern Golden Age, competing in the `1304` Alchemy Olympiad, crossing paths in the `1226` Phantom Market, keeping vigil at the `1235` First Awakening, answering the `1274` Sword-Mound Resonance, duetting at the `1219` Grand Arts Convocation, patrolling `1221` Western Unrest, tempering meridians under the `1316` Tribulation Beacon, and sailing to the `1232` Mirror Mirage Island. *Goal:* Close the loop between macro Act V world history and micro Act IV character autonomy.
6. **Multi-Part Autonomous Sequel Chains (`6` Act VI: `cl_dw_13..18`):** Returning at Core Formation to conquer the previously collapsed Starfall Vault (`cl_exp_starfall_collapsed`), honourable rematch over a Sword Tomb relic, sworn siblings riding to each other's aid, climactic duel of a bitter feud, mentored junior rescuing their elder, and a joint expedition funded by a past trade alliance. *Goal:* Give off-screen NPC chronicles genuine narrative memory and multi-decade callbacks.
7. **Cross-Generation Arrival Encounters (`6` Act VI: `cl_dw_19..24`):** Veteran Băng Tâm elder mentoring Tô Ngân Tuyết, Chu Hòa Linh forging with veteran smiths, Diệp Hoàng Hà challenging Lạc Hà prodigies, Hạng Tinh Sa testing Central Plains defenders, Bạch Hạc Linh debating cloud-crane formations, and Nguyệt Thanh Trà hosting a late-century tea parley. *Goal:* Seamlessly weave Act IV arrivals into the established cast roster so generations visibly interact.

---

### 3.3 Interactive Hooks, World Quests, Reactive Dialogue, Places, Chronicles, Ties & Portraits

| Living-World Pillar | Session Additions & Live Totals | Breakdown Across Acts I–VI | Design Goal |
|---|---|---|---|
| **Interactive Hooks (`events_hooks.json`)** | **`+178` → `573`** | **Act I (`+36`):** `6` bonus Seed + `6` bonus Heroine + `12` world/seasonal (`ev_ov_w01..12`) + `12` romance/Dao-companion (`ev_ov_r01..12`). **Act II (`+42`):** `18` existing-standout (`ev_ex_*`) + `24` middle-sect (`ev_mid_01..24`). **Act III (`+20`):** `20` world-flag crisis hooks (`ev_a3_cr_01..20`). **Act IV (`+28`):** `16` cast-life follow-ups (`ev_a4_cl_01..16`) + `12` arrival welcomes (`ev_a4_arr_01..12`). **Act V (`+40`):** `16` geopolitical war/treaty/marriage hooks (`ev_a5_geo_01..16`, incl. war mediation) + `12` era/wonder (`ev_a5_era_01..12`) + `12` mythic phenomena (`ev_a5_phen_01..12`). **Act VI (`+12`):** `12` deep-weave courtship & Act V-reactive hooks (`ev_a6_cl_01..12`). | Give players immediate, low-friction agency on arrival, travel, talk, or season start to steer scripted world flags, court companions, mediate sect wars, and stumble into regional flavor across all 20 regions. |
| **World-Connected Quest Templates (`quest_templates.json`)** | **`+24` → `66`** | **Act III (`+12`, `qt_a3_01..12`):** Crisis relief pill convoys, border cease-fire couriers, feud mediation, old debt settlement, ruin stele transcription, breakthrough ward escort, market-stabilization caravans, honor-duel arbitration, vein survey, neutral frontier passage, manual recovery, Compact envoy. **Act VI (`+12`, `qt_a6_01..12`):** Wonder stone supply, drought water talismans, wedding gift escort, meteorite ore survey, unrest tax mediation, new-technique trial, Phantom Market broker, beast migration watch, awakening qi-vein stabilizer, war prisoner exchange, Alchemy Olympiad commission, Wonder keystone recovery. | Turn every major Act III–V world crisis, war, drought, wonder, and phenomenon into actionable, repeatable gameplay contracts that reward players for participating in living history. |
| **Reactive Dialogue & Regional Rumors (`npc_dialogue_lines.json`)** | **`90` `person_lines` · `66` `bond_lines` · `120` `world_flag_lines` · `80` `regional_rumours`** *(all VI & EN)* | **`person_lines` (`8 → 90`, `+82`):** `+24` Act III iconic cast + `+16` Act IV arrivals + `+42` Act VI full-cast coverage (all remaining Seeds, Heroines, Middle-Sect leads, Great Sect Heads, and elevated youth). **`bond_lines` (`0 → 66`):** `24` Act III + `42` Act VI sect/peer reactions to player `dao_lu`/`friend`/`rival` bonds (with strict self-gossip guard). **`world_flag_lines` (`0 → 120`):** `36` Act III + `24` Act IV + `60` Act V (`wfl_01..120`) reacting to active wars, wonders, droughts, arrivals, and crises. **`regional_rumours` (`0 → 80`):** `40` Act III + `40` Act VI = exactly **`4` organic rumors per region across all `20/20` regions** (revealing non-hidden landmarks without leaking secret realms). | Make the world *talk back*: ensure every major character speaks in an unmistakable voice, NPCs gossip about the player's bonds and ongoing wars/wonders, and tavern rumors naturally guide exploration across every province. |
| **Deepened Places (`world_place_lore.json`)** | **`136` deepened** *(of `1,494` total, `20/20` regions)* | **Act I (`36`):** `29` newly authored + `7` deepened landmarks across `20/20` regions. **Act II (`100`):** Exactly `5` places per region across all `20/20` regions (`32` middle-sect seats, `16` ruins, `14` cities, `11` spirit veins, `5` markets, lakes, gorges, islands, hot springs, peaks, volcanoes). | Replace sparse map pins with evocative geographic storytelling—anchoring stories, middle sects, and regional rumors in rich bilingual sensory detail in every corner of the continent. |
| **Pre-1200 Historical Chronicles (`world_history.json`)** | **`+30` → `1,009`** | **Act I (`+18`, `N-era-01..18`, `Y792–Y1190`):** Foreshadows the Prodigy Assemblies, Cold Flame seal, Chúc Dung dormancy, and glacial omens. **Act II (`+12`, `N-mid-01..12`, `Y745–Y1193`):** Establishes centuries-old oaths, tariffs, craft pacts, and rivalries among the `43` middle sects. | Make post-1200 events feel like the natural culmination of 450 years of recorded history rather than isolated scripts, with `0` bare Hán-Việt L10n violations. |
| **Cross-Sect Social Web (`world_history.json`)** | **`+324` → `2,396` ties** (`35.7%` cross-sect) | **Act I (`+96`):** Seed/Heroine ties (`2,072 → 2,168`). **Act II (`+48`):** Middle-sect cast ties (`2,168 → 2,216`). **Act III (`+180`):** Pure cross-sect social web (`125` `friend`, `38` `rival`, `11` `debt`, `3` `enmity`, `1` `ket_nghia`, `1` `kin`, `1` `master`) connecting **`50/50` active sects** (`855` cross-sect ties = `35.7%`). Plus dynamic ties emitted live by `CastLifeEngine` (`106+` in 150y). | Transform isolated sect islands into a dense continental society where every Great and middle sect shares friendships, debts, rivalries, and loyalties. |
| **Portraits & Life-Phase Variants (`portraits.json`)** | **`+136` → `2,102`** (`72` phase variants) | **Act I (`+68`):** `48` Young Seed 3-phase (`16 × 3`) + `20` Heroine (`16` base + `4` `__p1`). **Act II (`+52`):** `36` image-conditioned existing-standout `__p1`/`__p2` (`18 × 2`) + `16` middle-sect base portraits. **Act IV (`+16`):** `16` next-gen arrival base portraits. (`148` total `gpt-image-2` `low` calls incl. `12` QC repaints, `~$2.25` token-rate total, `0` orphans). | Visually embody time and mastery: `34` characters visibly age from teen to elder across `p0 → __p1 → __p2` (`+4` `__p1` Heroines = `38` `__p1` + `34` `__p2` = `72` phase variants), while every middle-sect lead and timed arrival carries bespoke painted identity. |

---

## 4. Handoff Section for Task 7 — Editorial Polish Batches (`gemini-4-neon`, `high`)

The **68** session storylines (`243` authored events) are partitioned below into **5 balanced, zero-overlap editorial polish batches** (`13–14` stories and `47–50` events per batch) so Task 7 can immediately fan out `5` parallel `gemini-4-neon` (`high`) editorial review/polish lanes cleanly across [`assets/data/events_stories.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/events_stories.json) and [`assets/data/l10n/{vi,en}/events_stories.json`](file:///C:/Users/xphuo/IdeaProjects/my-game/assets/data/l10n/en/events_stories.json) (staging or applying per-batch patches before a single serial merge barrier).

### Partition Summary Table

| Batch | Thematic Scope | Stories | Events | Target Focus for Editorial Polish |
|---|---|---:|---:|---|
| **Batch 1** | Act I Heroine Phase-1 (`10`) + Act I Young Seed Phase-1 Part A (`4`) | `14` | `50` | First-impression voice sharpness, Hán-Việt/EN parity, distinct heroine cadence, early seed youth motifs (cracked cup, eclipse shard, pine flute, dusk blade). |
| **Batch 2** | Act I Young Seed Phase-1 Part B (`6`) + Act II Heroine Phase-2 Part A (`8`) | `14` | `47` | Youth-to-romance tonal bridge, Phase-1 → Phase-2 callback accuracy, `dao_lu` vow emotional resonance & rival-path dignity. |
| **Batch 3** | Act II Heroine/Cross-Heroine Phase-2 Part B (`4`) + All Act II Grown-Up Seed Phase-2 (`10`) | `14` | `48` | Cross-heroine banter rhythm, 20-year aging callbacks (hairpins, keepsakes, grown white marten, Core Formation maturity), `dao_lu` / rival branch symmetry. |
| **Batch 4** | All Act III Continental Ensemble Sagas (`10`) + Act VI Arrival Stories Part A (`3`) | `13` | `50` | Multi-speaker scene clarity (`3–6` named NPCs per scene), sect-voice contrast, Century Promise summit weight, early post-crisis arrival continuity. |
| **Batch 5** | Act VI Arrival Stories Part B (`5`) + All Act VI World-Era & Mythic Sagas (`8`) | `13` | `48` | Late-generation arrival freshness, Act V world-flag reactivity accuracy (Wonders, Drought, Wedding, Phantom Market, Awakening, Crater, Academy), Y1340+ epilogue cadence. |
| **Total** | **All 68 Session Storylines (`Acts I, II, III & VI`)** | **`68`** | **`243`** | **Exact 100% coverage · `0` duplicates · `0` omissions** |

### Exact `story_id` Lists per Batch

#### Batch 1 (`14` stories · `50` events)
1. `story_her_to_cam_loan` (4)
2. `story_her_ve_tinh_han` (4)
3. `story_her_tan_tuyet_cam` (4)
4. `story_her_hua_thanh_dao` (3)
5. `story_her_tieu_lac_anh` (4)
6. `story_her_tham_tich_vu` (3)
7. `story_her_lam_thuy_uyen` (3)
8. `story_her_ngu_tich_nguyet` (3)
9. `story_her_kim_ngoc_khe` (4)
10. `story_her_lang_hong_tieu` (3)
11. `story_seed_bach_ngung_lo` (4)
12. `story_seed_tham_chieu_anh` (4)
13. `story_seed_do_thanh_tieu` (3)
14. `story_seed_trieu_xich_ha` (4)

#### Batch 2 (`14` stories · `47` events)
1. `story_seed_chuong_vu_cam` (3)
2. `story_seed_sam_man_dang` (4)
3. `story_seed_du_nguyet_giam` (3)
4. `story_seed_vuong_kim_tri` (4)
5. `story_seed_diep_suong_ngai` (3)
6. `story_seed_ninh_da_dang` (4)
7. `story_her2_to_cam_loan` (4)
8. `story_her2_ve_tinh_han` (3)
9. `story_her2_tan_tuyet_cam` (4)
10. `story_her2_hua_thanh_dao` (3)
11. `story_her2_tieu_lac_anh` (3)
12. `story_her2_tham_tich_vu` (3)
13. `story_her2_lam_thuy_uyen` (3)
14. `story_her2_ngu_tich_nguyet` (3)

#### Batch 3 (`14` stories · `48` events)
1. `story_her2_kim_ngoc_khe` (3)
2. `story_her2_lang_hong_tieu` (3)
3. `story_her2_cross_flame_sunset` (4)
4. `story_her2_cross_star_rain` (4)
5. `story_seed2_bach_ngung_lo` (4)
6. `story_seed2_tham_chieu_anh` (4)
7. `story_seed2_do_thanh_tieu` (3)
8. `story_seed2_trieu_xich_ha` (4)
9. `story_seed2_chuong_vu_cam` (3)
10. `story_seed2_sam_man_dang` (3)
11. `story_seed2_du_nguyet_giam` (3)
12. `story_seed2_vuong_kim_tri` (3)
13. `story_seed2_diep_suong_ngai` (3)
14. `story_seed2_ninh_da_dang` (4)

#### Batch 4 (`13` stories · `50` events)
1. `story_ens_prodigy_backstage` (4)
2. `story_ens_ice_fire_vein` (4)
3. `story_ens_eclipse_altar` (4)
4. `story_ens_thirteen_pavilions` (4)
5. `story_ens_scarlet_night_tide` (4)
6. `story_ens_southern_storm_sea` (3)
7. `story_ens_verdant_beast_pulse` (3)
8. `story_ens_starfall_vault` (4)
9. `story_ens_autumn_lantern_banquet` (4)
10. `story_ens_century_promise` (4)
11. `story_arr_01_to_ngan_tuyet` (4)
12. `story_arr_02_tieu_thien_chi` (4)
13. `story_arr_03_chu_hoa_linh` (4)

#### Batch 5 (`13` stories · `48` events)
1. `story_arr_04_mai_nhu_suong` (3)
2. `story_arr_05_diep_hoang_ha` (4)
3. `story_arr_06_khang_kim_uyen` (4)
4. `story_arr_07_le_tu_vu` (4)
5. `story_arr_08_nguyet_thanh_tra` (3)
6. `story_a5_01_celestial_observatory` (4)
7. `story_a5_02_western_drought_rain` (4)
8. `story_a5_03_dynastic_wedding_intrigue` (4)
9. `story_a5_04_phantom_night_market` (4)
10. `story_a5_05_thien_dia_awakening` (3)
11. `story_a5_06_star_iron_crater` (4)
12. `story_a5_07_rogue_free_academy` (4)
13. `story_a5_08_century_lanterns_epilogue` (3)
