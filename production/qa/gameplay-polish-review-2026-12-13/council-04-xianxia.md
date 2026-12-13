# Council Report 04 — Xianxia Enthusiast Playtester (`@playtester-xianxia`)

**Game:** *Ten Thousand Daos* (*Vạn Đạo Trường Sinh*)  
**Audit Target:** Live `HEAD` (code + `assets/data/*.json`, read-only inspection)  
**Lens:** *Phàm Nhân Tu Tiên* (mortal-to-immortal systemic ascent) / *Amazing Cultivation Simulator* / *Tale of Immortal*  
**Standing Rulings Honored:** Original IP only; weak `tan_tu` start is sacred; macro scarcity (`~27` Nguyên Anh / `~3` Hóa Thần per 5,000 cultivators, `0.70/0.70/0.30/0.20` player edge) is deliberate; limitless scaling & build-centric non-spatial combat; no LLM required.

---

## 1. Where the Xianxia Fantasy Already Shines (Protect These Pillars)

Before touching a single knob, the council must recognize how much of the *Phàm Nhân Tu Tiên* soul is already genuinely built into live `HEAD`. None of these pillars should be flattened in the name of generic RPG "QoL":

1. **Multi-Root Late-Game Inversion & Element-to-Craft Coupling:**
   - `assets/data/character_attributes.json:46-52` nails the defining *Phàm Nhân* arc: a 5-root *Ngũ Linh Căn* mortal endures brutal early-game drag (`0.3×` early Luyện Khí vs `1.0×` Single-Root), yet overtakes in Kết Đan (`1.8×–3.8×`) and explodes in Nguyên Anh (`6.0×`) and Hóa Thần (`9.0×`).
   - `src/gameplay/character/linh_can.gd:56-106` & `character_rules.gd:47-108` tie roots to birthplace spirit-vein affinity (`land_factors`, `variant_land_boost`) and tangible life-skills: Wood speeds herb growth, Earth adds field plots and cuts array upkeep, Water accelerates *đan độc* decay and cuts talisman ink, Fire boosts alchemy/refining, Metal boosts mission yield. That makes your root feel like your destiny, not a cosmetic tooltip.
2. **Real Herb-Aging & Pill-Toxicity Alchemy:**
   - `assets/data/items_herbs.json` (28 herbs), `items_recipes.json` (34 recipes), `src/gameplay/crafting/herb_field.gd`, and `alchemy.gd` deliver authentic immortal-herb patience: nonlinear age-equivalent scaling (`E(x)` knee at 30 years, doubling every 10 years), biome/climate/qi `HerbFit`, strict main-herb age floors for breakthrough pills (`hoang_tinh_sam >= 40y`, `kim_tuy_qua >= 42y`, `anh_tam_lien >= 60y`, `hoa_than_qua >= 100y`), zero-fuel breakthrough pill firing (`alchemy.gd:244-245`), and *đan độc* potency dampening (`src/gameplay/items/pill_effects.gd:64-70`) with a cleansing floor of `0.25`.
3. **Genuine Multi-Wave Heavenly Tribulation (*Thiên Kiếp*) Climax:**
   - `assets/data/tribulation_rules.json`, `tribulation_bosses.json`, and `src/gameplay/tribulation/tribulation_runner.gd` craft 15 distinct tribulation bosses (6 for 2-wave *Tiểu Thiên Kiếp* Kết Đan→Nguyên Anh; 9 for 3-wave *Đại Thiên Kiếp* Nguyên Anh→Hóa Thần) testing Body, Qi, and Soul sequentially with `no_heal = true`, carried-over HP/Qi shares (`rest_pulses = 8`), and permanent `tempered_buff` + reward choices.
   - Best of all, `Tâm Ma Đạo Ảnh` & `Âm Phong Thực Hồn` (`tribulation_bosses.json:556-615`, `712-747`) dynamically inspect `foe.life.dao_tam` (`>= 55` weakens boss; `< 35` strengthens boss) and `foe.tam_ma >= 25`. Your whole lifetime's cultivation conduct literally manifests inside the lightning cloud.
4. **Authentic Companion & Talisman/Treasure Craft:**
   - `src/gameplay/character/beast_keeper.gd` (8 beast families) & `insect_colony_keeper.gd` (8 spirit insect species) implement *Thần Thức*-budgeted swarm control (`B_swarm`), Pack Resonance, cross-realm `+1` Blood-Soul Contract (*Huyết Khế*) with real death backlash (`+15 tam_ma` + *tu vi* loss), Natal Treasure (*Bản Mệnh Pháp Bảo*) nourishment & involuntary break backlash (`+8 tam_ma`, `refinery.gd:2892`), and *Phù Bảo* multi-season sealing seclusion (`talismans.gd`, `session_multi_runner.gd:320-408`).
5. **Living Social Memory & Trait-Betrayal Consequences:**
   - `src/gameplay/relationships/ties.gd`, `tie_tick.gd`, `families.gd`, and `interaction_rules.gd` build clan/spouse attitude ripples (`_ripple_clan_attitude`), cross-generation feud/debt inheritance (`_inherit`), sect celibacy & *bối phận* (seniority) romance restrictions, and `F7` acting-against-own-traits Heart Demon gain (`interaction_rules.gd:489-509`).
6. **Rich Content Corpus:**
   - 915 hook templates (`events_hooks.json`), 342 multi-stage stories (`events_stories.json`), 224 pulse templates (`events_templates.json`), 50 sects with suffix-derived leader titles (`Am Chủ`, `Quán Chủ`, `Cung Chủ`, `sect_members.gd:145-155`), and multi-realm Dao-trial resonance hooks (`on_breakthrough`: 59, `on_tribulation_end`: 49).

---

## 2. Ranked Gameplay Polish Findings

### P0 — Critical Fantasy Gaps (Payoff Cliffs & Dead-End Promises)

#### P0-1: Anticlimactic Ascension (*Phi Thăng Thượng Giới*) — Zero Ascension Tribulation, Pure Free-Click Hook, Dead Stay Reward
- **Evidence:**
  - Reaching Lv 110 Hóa Thần Đại Viên Mãn triggers `ev_hook_pinnacle_hoa_than_110` (`assets/data/events_hooks.json`, `src/gameplay/session/game_session.gd:1000-1013`), followed later by `ev_hook_pinnacle_ascend_revisit` (`cooldown_seasons: 12`, random `on_season_start` roll).
  - In **both** hooks, the Ascension choice (`"Phi Thăng Thượng Giới ... [Kết thúc kiếp này]"`) has `"check": {"type": "none"}` and immediately fires `{"type": "ascend_upper_realm"}`. Zero combat, zero tribulation, zero Dao Heart or treasure gate.
  - Meanwhile, declining ascension in `ev_hook_pinnacle_ascend_revisit` awards `{"type": "tu_vi", "budget_frac": [0.04, 0.08]}` — which is 100% wasted because Lv 110 is hard-capped (`src/gameplay/cultivation/cultivation_rules.gd:120-124`).
  - There is no player-initiated "Trigger Ascension" (*Khởi Động Phi Thăng*) action — if you stay to finish loose ends, you must wait for a 12-season RNG `on_season_start` hook to let you ascend.
- **Root Cause:** Ascension was wired as an event-hook epilogue button rather than the final gameplay climax of the tribulation ladder (`tribulation_rules.json` stops at `nguyen_anh_to_hoa_than`).
- **Concrete Polish Proposal:**
  1. Add a dedicated player-initiated **Ascension Ritual (*Phi Thăng Nghi Thức*)** action unlocked at Hóa Thần Lv 110 (usable at any high-density spirit peak or own Grade-4+ Cave Abode), replacing passive RNG-only waiting on `ev_hook_pinnacle_ascend_revisit`.
  2. Route Ascension through a bespoke **4-Wave *Cửu Thiên Phi Thăng Kiếp* (Ascension Tribulation)** in `tribulation_runner.gd` (Body → Qi → Soul/Heart-Demon → Spatial Rift *Hư Không Giới Bích*), reusing existing tribulation bosses + 1–2 apex rift guardians. Surviving triggers `ascend_upper_realm` with a higher Karmic Legacy tier; failing severely wounds/backlashes instead of ending cheaply (allowing a mortal elder to retreat, reforge their Natal Treasure, or pass the torch).
  3. Replace the dead `tu_vi` reward on "stay in the mortal realm" in `ev_hook_pinnacle_ascend_revisit` with `dao_tam` / `tam_ma` calm, Dao Insight (`tree_point` once), or world-reputation / legacy-stele boons.
- **Effort:** `M`

#### P0-2: Sect Head (`tong_chu`) & Core Disciple (`chan_truyen`) Are Unreachable Dead Ends Despite Live Gameplay Gates
- **Evidence:**
  - `assets/data/sects_members.json:271-282` only defines promotion gates for `noi_mon` (Realm 1, 400 contrib) and `truong_lao` (Realm 2, 3,000 contrib, 40 standing). `chan_truyen` (Core Disciple) has no promotion path at all (`build_generator.gd:1544` defines it in the ladder, `sect_members.gd` skips it).
  - `src/gameplay/sects/sect_members.gd:8-11` explicitly comments that head seat / trials / sect store / services are `"Not built yet"`. Yet `sect_members.gd:451-456` tells Elder players in live UI text that the `tong_chu` seat opens when the head dies/retreats or by trial!
  - In reality, **zero code paths or events** ever set `player.sect_rank = "tong_chu"` (verified across all `src/gameplay/*.gd` and `assets/data/events_*.json`). Worse, `src/gameplay/world/inheritance.gd:143` & `198` explicitly exclude `bool(p.get("is_player", false))` from `sect_successor` and `_hereditary_clan_successor`!
  - Yet **live gameplay systems already gate apex rewards behind `tong_chu`**:
    - `assets/data/sects_teaching.json:68-70, 146-148, 168-170` lock apex formations (`chu_thien`, `tu_thien_kiem`) exclusively to `tong_chu`.
    - `src/gameplay/session/game_session.gd:8001, 8210, 8870` check `player.sect_rank == "tong_chu"` to award the `sect_leader_or_founded` legacy milestone.
    - `src/gameplay/sects/sect_politics.gd:3223-3241` gives `tong_chu` superior diplomatic influence (`rank_bonus: 15.0` vs `8.0`).
- **Root Cause:** NPC sect succession was implemented while player ascension to Sect Head / Core Disciple / Sect Founding remained stubbed, leaving broken promises in UI copy and unreachable `tong_chu`-gated content.
- **Concrete Polish Proposal:**
  1. **Unblock `inheritance.gd:143` for qualified Elder players** (or fire a mandatory `on_sect_head_vacancy` succession election/challenge hook when the sitting head dies/retreats and the player is a top-realm `truong_lao` with high standing).
  2. **Add a Sect Head Succession Trial (*Tranh Đoạt Chưởng Môn*):** an Elder (`truong_lao`, Realm >= Kết Đan/Nguyên Anh matching sect tier, Standing >= 70, Contrib >= 8,000) can petition the Elder Council or challenge the sitting head (peaceful abdication if elderly/friendly, or martial duel in demonic/martial sects) to claim `tong_chu`.
  3. **Optional alternative for `tan_tu` / ex-Elders:** a lightweight **Open Mountain Gate (*Khai Sơn Lập Phái*)** ritual at Nguyên Anh+ with a Grade-4+ Cave Abode + ≥2 disciples, granting `tong_chu` of a custom player sect (minimalist footprint — reuses existing sect table without bloating into a 4X minigame).
  4. Either wire `chan_truyen` (Core Disciple, Realm 1+, personal disciple of an Elder/Head, unlocks 1 signature manual early) or remove dead `chan_truyen` ladder references so rank progression is honest.
- **Effort:** `M`

#### P0-3: Scripture Pavilion (*Tàng Kinh Các*) Sect Công Pháp Is Display-Only & Sect Treasury Exchange Does Not Exist
- **Evidence:**
  - `assets/data/sects_teaching.json` authors complete `cong_phap` lists for all 50 sects, and `src/gameplay/session/game_query.gd:6018-6132` (`_sect_teaching_manuals`) computes `eligible`, `rank`, and `is_signature` to render the Scripture Pavilion (*Tàng Kinh Các*) in the Sect Window.
  - `src/gameplay/items/item_factory.gd:926` even implements `sect_cong_phap_manuals(sect_key, rank)` — which has **zero callers** anywhere in `src/`!
  - `src/gameplay/session/game_session.gd:6377-6414` (`learn_sect_diagram`) and `src/ui/windows/sect_window.gd:2331` ONLY allow exchanging contribution for crafting/formation diagrams — there is **no `learn_sect_cong_phap` action** and **no Sect Treasury (*Tông Môn Bảo Khố*)** to trade contribution for sect pills, spirit herbs, talisman blanks, or breakthrough materials (`sect_members.gd:9-10`).
- **Root Cause:** Diagram learning was hooked up, while the companion Công Pháp redemption and Treasury Exchange actions were never wired to `GameSession`.
- **Concrete Polish Proposal:**
  1. Wire `learn_sect_cong_phap(manual_id)` in `game_session.gd` (mirroring `learn_sect_diagram`): consumes sect contribution, enforces rank + standing + `is_signature` Elder/Core gate, and hands out or directly teaches the sect's authored Công Pháp via `item_factory.sect_cong_phap_manuals(...)`.
  2. Add a **Sect Treasury Exchange (*Đổi Bảo Khố*)** tab (3–6 realm-scaled seasonal stock slots per sect: sect-specialty herbs, breakthrough-pill sub-ingredients, cleansing pills, spirit-stone stipends, sect-element cores) bought with **Contribution**, not Linh Thạch — giving Inner/Elder cultivators a real *Phàm Nhân* reason to serve their sect instead of treating Contribution as a dead stat after 3,000.
- **Effort:** `S–M`

---

### P1 — High-Impact Xianxia Loop Depth & Agency Polish

#### P1-1: Biological Children Are Impossible for the Player — Breaking Half of Multi-Generation Succession
- **Evidence:**
  - `src/gameplay/relationships/families.gd:299, 328` explicitly excludes `bool(p.get("is_player", false))` from family/birth indexing, and `db.note_child(...)` has only **one** caller in the entire codebase (`families.gd:160`).
  - Consequently, `db.children_of(player.id)` is **always empty**, even though `KarmicRules.heir_candidates` (`src/gameplay/meta/karmic_rules.gd:275, 310-314`) and `session_succession.gd:802, 817` explicitly prioritize biological children (`"child"` / `"child & disciple"`) for heir selection and estate inheritance!
- **Root Cause:** Procedural NPC birth generation excluded the player to avoid uncontrolled spam, and no player-facing family/childbirth or adoption event/action was added in its place.
- **Concrete Polish Proposal:**
  - When the player has a living `dao_lu` spouse (without celibacy constraints), fire an occasional opt-in **Heir Birth (*Sinh Tử Truyền Thừa*)** domestic event (e.g., once every 8–12 years while below child cap, or via an intentional "Establish Bloodline / Adopt Heir" interaction), spawning a named child linked via `db.note_child(player.id, child_id)` with inherited Linh Căn tendencies (small bias from both parents, still honoring root rarity). Also allow **Formal Adoption (*Nhận Nghĩa Tử*)** of an orphaned youth disciple. This immediately brings `KarmicRules.heir_candidates`'s `"child & disciple"` path to life!
- **Effort:** `S`

#### P1-2: Heart Demons (*Tâm Ma*) & Dao Heart (*Đạo Tâm*) Are Flat Mid-Loop (15-Year Passive Decay, No *Tĩnh Tâm* Action, Sparse Mid-Realm Teeth)
- **Evidence:**
  - Passive decay is `tam_ma_natural_decay = 0.25`/season (`assets/data/character_attributes.json:59`, `game_session.gd:1391`) — just **1 point/year**. A single failed breakthrough (`+15 tam_ma`, `cultivation_rules.gd:336-346`) or dead Blood-Soul beast (`+15 tam_ma`) takes **15 in-game years** to clear naturally!
  - Yet there is **no dedicated player action** to meditate/calm Heart Demons (*Tĩnh Tâm Tọa Thiền* / *Trảm Tâm Ma*): players must either find/brew `tinh_tam_dan` (Lv 3) / `bang_tam_ngung_than_dan` (Lv 6) or hunt down specific NPCs with `counsel`/`exhort`/`play_for` (`interaction_service.gd:1945, 2100, 2154`).
  - Conversely, outside breakthrough conditions, backlash death (`>= 90`), `heart_demon_strength` (`tam_ma > 50` in `stat_sheet.gd:1114`), and 2 Nguyên Anh tribulation bosses, Heart Demons barely haunt day-to-day cultivation: only **4** `tam_ma_min` pulse events exist in the entire corpus (`events_templates.json`), and zero Heart Demon invasion fights trigger during high-`tam_ma` closed-door seclusion.
- **Root Cause:** `tam_ma` acts primarily as a breakthrough gate number rather than an active inner-demon struggle with dedicated counterplay.
- **Concrete Polish Proposal:**
  1. Add a **Quiet Contemplation / Heart-Cleansing (*Tĩnh Tâm Điều Tức*)** seasonal action (usable in Cave Abode, Sect, or tranquil biomes; scaled by `dao_tam` + Wood/Water/Buddhism-Dao affinity, trading cultivation speed for `-6 to -12 tam_ma` + small `+dao_tam` recovery).
  2. When `tam_ma >= 40` during `closed_door`, introduce a real **Heart Demon Intrusion (*Tâm Ma Xâm Nhập*)** chance — either a spiritual mirror-duel or a Dao-Heart temptation choice (accept demonic shortcut for `+tu_vi` + more `tam_ma`, or resist to slash `tam_ma` and gain `+dao_tam`).
  3. Surface `dao_tam` impact earlier than Nguyên Anh: let high `dao_tam` (`>= 60`) grant modest resistance to breakthrough `tam_ma` backlash (without inflating success probability!) and strengthen resistance to temptation/mental arts.
- **Effort:** `M`

#### P1-3: Sect Missions (`mission()`) Are a Generic One-Click Cash Print & Sect Discipline / Expulsion Has Zero Systemic Teeth
- **Evidence:**
  - `src/gameplay/session/game_session.gd:1874-1934` (`mission()`) is a single generic stat-multiplier button (`10 * realm_scale * kim_mult`, flat 10% injury chance, zero mission choice, zero sect identity, zero enemy or skill check).
  - **Zero expulsion / Enforcement Hall (*Chấp Pháp Đường*) system exists** in `src/gameplay/` (only 1 occurrence of `expel` in the entire repo — closing secret realms at `game_session.gd:1152`). A player can murder fellow disciples or sink their own sect's standing to `-100` and stay a sitting Elder forever.
  - Meanwhile, `leave_sect(true)` (desertion) only sets standing `-35` and `deserted_sects[sect_id] = year` — with no lasting Enforcement Hall hunt or sect-wide blacklist outside a one-off hook.
- **Root Cause:** `mission()` predates the richer `sect_works.gd` / `quest_service.gd` layers, and sect discipline was deferred alongside the `sect_members.gd` stubs.
- **Concrete Polish Proposal:**
  1. Replace single-button `mission()` with a **Sect Hall Assignment Board (3 rotating seasonal tasks)** keyed to rank & sect specialty (e.g., *Herb Garden Patrol* [Wood/Alchemy], *Border Demon Purge* [Combat], *Mine Vein Escort* [Metal/Travel], *Array Maintenance* [Formation], *Elder Envoy* [Social/Standing]) — rewarding both Contribution and small thematic materials/herbs instead of flat cash.
  2. Wire **Sect Discipline & Enforcement Hall (*Chấp Pháp Đường*)**: dropping below `-25` standing in your own sect triggers a formal Warning / Penance Duty; dropping below `-50` (or murdering a fellow sect member with witnesses) triggers **Expulsion (*Trục Xuất Sư Môn*)** + `deserted_sects` mark; deserting with sect signature manuals triggers a persistent Enforcement Envoy ambush hook (`ev_a7h_12`, properly gated on betrayal/hostile standing!) until you defeat them, pay blood-price, or reach a realm above the sect's apex.
- **Effort:** `M`

#### P1-4: Iconic Xianxia Social Bonds (`dao_lu`, `su_do`, `ket_nghia`, `feud`) Have Thin Mechanical Payoffs
- **Evidence:**
  - `src/gameplay/relationships/tie_tick.gd:600-692` & `assets/data/npc_relationships.json:23-24`: having a higher-realm Master (`su_do`) gives only `+5%` `cultivation_speed_pct`; standing in the same place as your `dao_lu` gives only `+8%` `cultivation_speed_pct`.
  - `propose_dual_cultivation` (`interaction_service.gd:2105-2151`) gives a temporary `+15%/+20%` speed buff for 2 seasons — identical in structure to a minor pill.
  - **`ket_nghia` (Sworn Siblings / *Kết Nghĩa Kim Lan*)** has only **7 references** outside `relationships/` (`dialogue_voice.gd`, `game_query.gd`, `interaction_service.gd`, `world_builder.gd`, `event_validator.gd`) — **zero gameplay mechanics** (no mutual defense, no gift/auction discount, no shared breakthrough protection).
  - **`feud` (Blood Feud / *Huyết Hải Thâm Cừu*)** on individual NPCs has no active hunter/vendetta escalation against the player outside generic dialogue hostility and occasional NPC-vs-NPC simulation.
- **Root Cause:** The relationship graph (`ties.gd`) is architecturally rich, but downstream gameplay systems rarely query pinned bonds beyond `dao_lu`/`su_do` speed scalars and dialogue prefixes.
- **Concrete Polish Proposal:**
  - Give each iconic pinned bond **one unmistakable xianxia mechanical payoff**:
    - **`su_do` (Master–Disciple):** Master can **Protect Breakthrough (*Hộ Pháp*)** when co-located (reduces breakthrough backlash injury/`tam_ma` by 35%, never inflating success odds!) and periodically gift 1–2 realm-matched insights or hand-me-down pills/talismans; taking a Disciple lets you assign them herb-field tending or sect errands while you enter closed-door seclusion.
    - **`dao_lu` (Dao Companion):** Co-located **Shared Cave Abode** (spouses share abode qi & split upkeep), **Dual-Cultivation Harmony** (`-5 tam_ma` + shared Dao-Heart stability alongside speed), and **Tribulation Protector (*Hộ Pháp Độ Kiếp*)** moral anchor.
    - **`ket_nghia` (Sworn Siblings):** **Mutual Rescue / Trade Favors** (no-markup material barter, warning letter if a mutual enemy or Enforcement Envoy approaches, and optional ally intervention or vengeance hook if one dies).
    - **`feud` (Blood Feud):** Active **Vendetta Escalation** — a surviving higher-or-equal-realm feud rival (or their elder/sect after you kill their junior — classic *"kill the young master, out comes the old ancestor"*) can intercept you on travel or bid aggressively against you at auctions!
- **Effort:** `M`

---

### P2 — Structural Polish & Friction Reduction

#### P2-1: Direct `closed_door(years)` Ignores Bottlenecks & Small Breakthroughs Lack Ritual Texture
- **Evidence:**
  - `src/gameplay/session/game_session.gd:1817-1869` (`closed_door(years)`) loops seasons and only stops on death or companion alerts — it does **not** pause on hitting a major bottleneck, wasting remaining seclusion years at 0 *tu vi* gain (unlike stepped `multi_begin("closed_door")` in `session_multi_runner.gd:466-509`, which properly checks `now_bn` and `lifespan_warn`).
  - Minor stage transitions (`Sơ → Trung → Hậu → Đại Viên Mãn`, `cultivation_rules.gd:154-170`) happen silently inside the passive *tu vi* loop with zero feedback beyond a counter tick — no mini-insight, no Qi-consolidation choice, no Dao resonance feel.
- **Root Cause:** Legacy synchronous `closed_door()` diverged from `session_multi_runner.gd`, and minor breakthroughs have no micro-beat.
- **Concrete Polish Proposal:**
  1. Unify `closed_door(years)` to stop on bottleneck entry (unless started at bottleneck) and lifespan-warning thresholds, matching `session_multi_runner.gd:472-502`.
  2. Add a crisp, non-blocking **Minor Stage Consolidation beat** (brief poetic breakthrough log + 1-choice mini-boon on hitting *Hậu Kỳ* / *Đại Viên Mãn*: e.g. temper Qi for `-3 tam_ma`, stabilize foundation for `+2 dao_tam`, or comprehend an equipped art for XP) without adding tedious grind.
- **Effort:** `S`

#### P2-2: Cave Abode (*Động Phủ*) Loop Gaps — Wilderness-Only Ground Walk, Empty NPC Ruins, No Sect Mountain Abodes
- **Evidence:**
  - `src/gameplay/session/game_session.gd:2563-2602` (`open_abode`) requires walking `"ground"` (ignoring mounts/flight!) to an unoccupied wilderness tile — even a Sect Inner Disciple or Elder cannot open a **Sect Peak Cave Abode (*Sơn Phong Động Phủ*)** inside their sect's spirit vein, disconnecting the Sect and Abode/Herb-Field loops.
  - `src/gameplay/world/cave_abode.gd:844-941` (`_npc_ruin`) spawns `"Phế động phủ của %s"` when Grade-3+ loose cultivators die — an awesome *Phàm Nhân* trope! — **yet the spawned ruin is an empty shell** (`order: []`, `dormant: []`, no abandoned herb plots, no decaying guardian array, no remnant jade slip or corpse relic).
- **Root Cause:** Abodes were modeled strictly as wilderness map pins, and NPC ruins only record tile/grade metadata.
- **Concrete Polish Proposal:**
  1. Allow `noi_mon` / `truong_lao` sect members to claim a **Sect Spirit-Peak Abode** (subsidized upkeep, shares sect spirit-vein density, forfeited upon leaving/expulsion — creating huge stakes for sect loyalty!).
  2. Fix `open_abode` travel mode to use the player's best available travel mode (mount/flight when unlocked) instead of hardcoded `"ground"`.
  3. Populate `_npc_ruin` Cave Abodes with **1–2 persistent inheritance remnants** (a surviving aged herb patch, a damaged guardian array to crack via Formation skill, and 1 dead-owner heirloom/jade slip/pill vial), turning dead NPC elders into genuine *Phàm Nhân* cave-ruin treasure hunts!
- **Effort:** `M`

#### P2-3: Spirit Beasts & Insects — Thin Non-Combat Bond Life & Harsh Mid-Realm Economy Pinch
- **Evidence:**
  - `assets/data/creatures_linh_thu.json` (`feed_lt_by_season: [2, 10, 75, 500, 3750]`) & `creatures_linh_trung.json` (`feed_per_ref: [3, 15, 110, 750, 5500]`) impose steep seasonal feeding upkeep (`500–5,500` Linh Thạch/season at Nguyên Anh/Hóa Thần) while `wild_drop_rates` for advancement cores (`yeu_dan_kim`, `yeu_hon_tinh`) sit at a flat `0.25` chance with no targeted beast-hunting contract loop.
  - Outside combat compilation (`fighter_compiler.gd:2402, 2499`), mount speed, and feeding/advancement buttons (`beast_keeper.gd`, `insect_colony_keeper.gd`), spirit beasts and insect swarms have minimal presence in world events, cave-abode guarding, or herb-hunting utility.
- **Root Cause:** Companion systems were designed primarily as combat force-multipliers with economy sinks.
- **Concrete Polish Proposal:**
  1. Give beasts/swarms **1 iconic non-combat xianxia utility** per family/species (e.g., Earth/Burrowing beasts scout wild spirit herbs or mineral veins; Spirit Insects guard Cave Abode herb fields against pests/raiders or accelerate pollination; Flying beasts unlock aerial travel earlier).
  2. Allow feeding beasts/swarms with surplus monster cores / wild herbs (not pure Linh Thạch) so hunting wild yao beasts directly feeds your companion loop.
- **Effort:** `S–M`

#### P2-4: `on_leave_sect` Hooks Ignore Honorable Departure vs Desertion (`ev_a7h_12` Ambushes Honorable Retirees)
- **Evidence:**
  - In `assets/data/events_hooks.json`, `ev_a7h_12` (*"Chấp Pháp Sứ Đuổi Theo Ngoài Dặm Núi"* — Enforcement Envoy chases you down shouting *"Rời tông đâu dễ phủi tay là xong"*) has `conditions: None` and spawns a fresh stranger (`npc.mode = "new"`).
  - Consequently, an Elder who departs a sect **honorably** with `+60` standing can still be jumped as a traitor 3 miles from the gate, while an actual deserter who stole secrets may draw *"Chén Trà Tiễn Biệt Dưới Cổng Đá"* (`ev_a7h_11`, also `conditions: None`)!
- **Root Cause:** `on_leave_sect` hooks do not branch on `deserted` / sect standing conditions.
- **Concrete Polish Proposal:** Gate hostile `on_leave_sect` hooks (`ev_a7h_12`, `ev_a7h_13`) on `deserted == true` or `sect_standing < 0`, and gate warm farewell hooks (`ev_a7h_11`, `ev_a7h_14`) on honorable departure (`deserted == false` and `sect_standing >= 0`). Where possible, pull an actual sect Elder/Enforcement NPC from `db` instead of `npc.mode = "new"`.
- **Effort:** `XS`

---

### P3 — Polish & Ritual Atmosphere

#### P3-1: Heavenly Tribulation Pre-Flight Ritual & Prep Telegraphing (*Độ Kiếp* Anticipation)
- **Evidence:**
  - `src/gameplay/tribulation/tribulation_runner.gd` & `tribulation_bosses.json` have awesome hidden depth (`dao_tam >= 55` weakening `Tâm Ma Đạo Ảnh`, `tam_ma >= 25` empowering it, `no_heal = true`, 2-wave vs 3-wave endurance, `rest_pulses = 8`, Body/Qi/Soul wave typing).
  - However, players approaching their first Kết Đan→Nguyên Anh or Nguyên Anh→Hóa Thần breakthrough do not get an in-world **Tribulation Preparation Checklist (*Chuẩn Bị Độ Kiếp*)** telegraphing *why* Dao Heart, Cleansing Tâm Ma, Defensive Talismans/Formations, and Qi Endurance matter across 2–3 no-heal waves — making preparation feel opaque rather than a tense, deliberate *Phàm Nhân* pre-tribulation campaign (forging lightning-warding treasures, laying a protective array at your Cave Abode, brewing Qi-restoration/soul pills, clearing Tâm Ma).
- **Root Cause:** Tribulation boss rules live in data (`tribulation_bosses.json`), while the pre-breakthrough UI focuses primarily on probability percentage and required pill.
- **Concrete Polish Proposal:** Add a concise **Tribulation Omen / Pre-Flight Panel (*Thiên Kiếp Dự Cảm*)** once at Kết Đan ĐVM / Nguyên Anh ĐVM showing: wave count (2 vs 3), wave domains (Body / Qi / Soul), `no_heal` warning, current `dao_tam` & `tam_ma` readiness band, and whether a Defensive Array / Soul Talisman / Natal Treasure is equipped. Zero stat hand-holding — pure atmospheric tactical anticipation!
- **Effort:** `S`

---

## 3. Debate Questions for Peers (Wave 2)

1. **For `@playtester-rpg` & `@senior-designer` — Protecting the Mortal Struggle vs RPG QoL Smoothing:**  
   *Phàm Nhân Tu Tiên*'s emotional payoff comes from **scarcity and dread**: starting as a dirt-poor 5-root `tan_tu`, sweating over a 40-year herb for one Trúc Cơ Đan, and knowing most cultivators die at Kết Đan (`0.70/0.70/0.30/0.20` player edge; `~27` Nguyên Anh / `~3` Hóa Thần per 5,000). Where should we draw the hard line between **good UX clarity** (e.g., stopping `closed_door` at bottleneck, Tribulation pre-flight omens, *Tĩnh Tâm* meditation) versus **genre-killing RPG flattening** (e.g., guaranteeing breakthrough pills in shops, softening early `tan_tu` poverty, or inflating breakthrough odds)?

2. **For `@playtester-battler` & `@senior-designer` — Should *Phi Thăng* (Ascension) Require a 4-Wave *Cửu Thiên Lôi Kiếp* Climax?**  
   Right now, Hóa Thần Lv 110 Ascension is literally `"check": {"type": "none"}` in an RNG hook (`ev_hook_pinnacle_hoa_than_110`). From a combat/build payoff perspective, should Ascension demand a culminating **4-Wave Ascension Tribulation** that tests the player's finished Hóa Thần build, Natal Treasure, Dao Heart, and Soul/Body/Qi endurance — or is there a pacing reason to keep a peaceful/narrative ascension option alongside a martial Ascension Tribulation?

3. **For `@playtester-gsg` & `@senior-designer` — Sect Head (`tong_chu`) & Sect Founding: Core Xianxia Climax or 4X Scope Trap?**  
   Live `HEAD` already locks apex formations (`chu_thien`, `tu_thien_kiem`), diplomacy bonuses, and the `sect_leader_or_founded` legacy milestone behind `tong_chu`, yet makes `tong_chu` 100% unreachable for the player (`inheritance.gd:143` explicitly excludes `is_player`). How deep should `tong_chu` / Sect Founding go so it satisfies the immortal-patriarch fantasy (*Tông Chủ / Khai Sơn Lập Phái*) without dragging a personal-cultivation game into a tedious Grand Strategy micromanagement trap?
