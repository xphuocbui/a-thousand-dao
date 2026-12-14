# Gameplay & Game Feel Polish Audit — Xianxia Cultivation & *Phàm Nhân Tu Tiên* Fantasy Lens

**Reviewer:** `@playtester-xianxia` (*Phàm Nhân Tu Tiên* & Xianxia Cultivation Enthusiast Playtester)  
**Audit Date:** 2026-12-14 (fresh post-Dec-13 verification on live `HEAD`)  
**Scope:** Cultivation Ladder & Bottleneck Drama · Companions, Relationships, Sects & *Giang Hồ* Feel · Narrative Loop, Quests, Events & Origin Fantasy · Heavenly Tribulation (*Thiên Kiếp*) & Ascension (*Phi Thăng*) Climax  
**Standing Rulings Observed:** Systemic *Phàm Nhân Tu Tiên* cultivation (zero novel IP); English + Hán-Việt terminology; weak `tan_tu` start is sacred; builds are the game; limitless scaling; hold macro targets (`0.70/0.70/0.30/0.20`, `~27 NA / ~3 HT`); no LLM required; seasonal turns.

---

## Executive Verdict — What Already Shines (Do Not Break)

Following Waves A–C.5 (Dec 13), the core xianxia architecture is genuinely remarkable:
1. **Systemic *Phàm Nhân* Cultivation Math:** 5-root late-game inversion (`0.3×` LK → `6.0×` NA → `9.0×` HT, `assets/data/character_attributes.json:46-52`), root-to-craft coupling, nonlinear `E(x)` herb aging, *Đan Độc* dampening, C¹ soft-knee breakthrough curve + overflow backlash mitigation (`src/gameplay/cultivation/cultivation_rules.gd:250-360`), and Continue-mode Cave Abode escrow + Heir Estate Picker (`src/gameplay/session/session_succession.gd:54-142`).
2. **Authored Literary Soul:** `301/301` localized poetic *Đạo Ngôn* (`dao_quote`) surfaced in `WayGlimpseModal` (`src/ui/dao_do/way_glimpse_modal.gd:352, 565`) and `WayGraphView` (`1742`), provenance lore wired into `ItemCardView`/`CodexWindow`/`PlacesPanel`, 15 bespoke NA/HT Tribulation bosses with dual-phase portraits, flipbooks, ElevenLabs SFX, and live `step_mode` wave reveals (`src/ui/greybox/map_screen.gd:11567-11569`).
3. **Newly Shipped Pillar Fixes Verified Live:** Lv 110 player-initiated Ascension Ritual & distinct *An nhiên tọa hóa* Peaceful Retirement (`src/gameplay/session/game_session.gd:7940-8222`), `learn_sect_cong_phap` + Sect Treasury, `tong_chu` succession + Enforcement Hall, and `ClosedDoor` wake toggles + post-seclusion emergence hook (`src/gameplay/session/session_multi_runner.gd:1029-1075`).

**What still holds *Ten Thousand Daos* back from an unforgettable 10/10 xianxia experience** is not math — it is **hollow emotional membranes**: newly added Lv 110 Ascension bosses shipping with `0/8` art/VFX/audio while earlier tribulations have `15/15`; iconic *giang hồ* bonds (`companion`, `dao_lu`, `su_do`, `ket_nghia`, `feud`) whose hooks and formulas sit uncalled in code; a solo cultivator unable to meditate away Heart Demons; a `Gia Tộc` origin that evaporates after Season 1; and dry tabletop RNG logs (`"Roll 73 vs 70%."`) in the game's highest emotional climaxes.

---

## Findings by Priority

### P0 — Critical Gameplay & Fantasy Immersion Breaks

#### [P0-1] Climax Cliff: All 8 Lv 110 *Cửu Thiên Phi Thăng Kiếp* Ascension Bosses Have ZERO Portraits, ZERO VFX Flipbooks, and ZERO Signature SFX (`0/8` vs `15/15` for NA/HT)
- **Tag:** `Game Feel`
- **Player Impact:** After 100+ hours ascending from mortal Qi Refining to Lv 110 *Hóa Thần* pinnacle, the player initiates the grand 4-wave **Nine Heavens Ascension Tribulation (*Cửu Thiên Phi Thăng Kiếp*)** — and suddenly steps DOWN in audiovisual spectacle compared to mid-game Nguyên Anh/Hóa Thần tribulations. Every single Ascension wave lacks its manifested portrait, flipbook spell animation, harmonized storm palette, and bespoke signature SFX.
- **Verified Live Evidence:**
  - `assets/data/tribulation_bosses.json` defines `23` bosses: `6` for `ket_dan_to_nguyen_anh`, `9` for `nguyen_anh_to_hoa_than`, and **`8` Ascension bosses** (`tk_asc_kim_cuong_thien_hinh`, `tk_asc_thai_son_ap_dinh`, `tk_asc_cuu_tieu_loi_bao`, `tk_asc_thai_duong_chan_hoa`, `tk_asc_van_dao_tam_ma`, `tk_asc_thai_hu_hon_kiep`, `tk_asc_khong_gian_liet_kiep`, `tk_asc_cuu_thien_pha_gioi`).
  - `assets/portraits/portraits.json` (`"tribulation"` list): **`30` entries (`15` NA/HT bosses × Phase 1 / `__p2`), `0` entries for `tk_asc_*`** (`0` matching files under `assets/portraits/`).
  - `src/ui/fight/fight_vfx_layer.gd:156-336` & `assets/vfx/flipbooks/trib_*.webp`: **`15/15` NA/HT bosses registered with custom palettes, mandalas, projectiles, and flipbooks; `0/8` `tk_asc_*` bosses registered.**
  - `assets/audio/` (`boss_tk_*.ogg`): **`15/15` NA/HT bosses have bespoke signature SFX; `0/8` `tk_asc_*` bosses have signature SFX.**
  - `src/ui/windows/tribulation_screen.gd:419-431` (`_tribulation_accent_for_wave`): Wave 4's `"realm_barrier"` domain (`tk_asc_khong_gian_liet_kiep`, `tk_asc_cuu_thien_pha_gioi`) has no branch and falls through to default purple `Color(0.72, 0.50, 0.96, 1.0)`.
- **Concrete Polish Proposal:**
  1. **Immediate (`XS`):** Register all 8 `tk_asc_*` bosses in `fight_vfx_layer.gd` with distinct Celestial Gold / Solar White / Astral Silver / Void-Tear Violet palettes, mandalas, and mapped fallback flipbooks/SFX, plus add a dedicated `realm_barrier` golden-void sky palette in `tribulation_screen.gd:419-431` and a triumphant **Heavenly Gate Golden-Lotus Ascent VFX** on Wave 4 clear.
  2. **Full Asset Pass (`M`):** Generate the 16 Phase-1/Phase-2 portraits (`assets/portraits/` + `portraits.json`), 8 flipbooks (`trib_tk_asc_*.webp`), and 8 signature audio cues (`boss_tk_asc_*.ogg`) so the game's ultimate climax matches and surpasses Act XI NA/HT tribulations.
- **Effort:** `XS` (immediate shader/VFX/palette wiring) + `M` (full bespoke art/audio pack)

---

#### [P0-2] The Hollow *Giang Hồ* Social Layer: `Recruit Companion` Does Nothing, `Ties.p_help`/`Ties.errand`/`avenger_max`/`gratitude_max` Are Dead Code, `Đạo Lữ` Spouses Can't Co-Reside, and Blood Feuds Never Hunt You
- **Tag:** `Both` (`Gameplay` + `Game Feel`)
- **Player Impact:** *Phàm Nhân Tu Tiên*'s living world lives on *ân oán tình thù* (debts of gratitude, sworn brotherhood, master-disciple lineage, Dao companions, and mortal blood feuds). Right now, the player has 36 rich interaction verbs — yet recruiting a **Companion (*Chiêu mộ đồng hành*)** does literally nothing, marrying a **Dao Companion (*Đạo Lữ*)** lets them wander across 705 provinces breaking their own `+8%` aura and dual-cultivation, taking a **Disciple** gives the Master zero active/passive interaction, and creating a **Blood Feud (*Huyết Hải Thâm Thù*)** never triggers an ambush or vendetta!
- **Verified Live Evidence:**
  - `assets/data/npc_interactions.json:484-514` & `src/gameplay/interaction/interaction_service.gd:1775`: `companion` writes `pin.companion = true` (`+20` opinion in `npc_relationships.json:4`), and **0 gameplay readers** check `pin.companion` anywhere in `src/gameplay/` (`travel.gd`, `tie_tick.gd`, `fighter_compiler.gd`, `cave_abode.gd`).
  - `src/gameplay/relationships/ties.gd:907-927` & `assets/data/npc_relationships.json:25-33`: `Ties.p_help(gd, op, favour_owed)` (sworn sibling answering a help call) and `Ties.errand(gd, player_realm, disciple_realm)` (sending a disciple on errands), plus `avenger_max: 1` and `gratitude_max: 1`, have **0 callers/readers anywhere in `src/`**.
  - `src/gameplay/relationships/tie_tick.gd:600-692`: `su_do` grants only `+5%` speed to the disciple (`L666-667`, 0 Master mechanics); `dao_lu` grants `+8%` speed *strictly when `p_loc == o.location_id`* (`L668-669`), yet there is **no Co-Reside / Invite to Cave Abode verb** to keep your spouse at home.
  - `feud` across `src/gameplay/world/`, `src/gameplay/economy/`, `src/gameplay/events/` and `assets/data/events_templates.json`: **0 reactive ambush/vendetta/auction counter-bid mechanics** (`0` mentions in `events_templates.json`, `2` in `events_hooks.json`, `1` in `events_stories.json`).
- **Concrete Polish Proposal:** Activate 1 signature xianxia payoff per pinned bond by wiring the formulas that already exist in `ties.gd` and `npc_relationships.json`:
  1. **`dao_lu` (Dao Companion):** Add **"Invite to Cave Abode (*Đồng Cư Động Phủ*)"** interaction verb — pins spouse's home to `player.home_id` (unless abducted/war-called), preserving `+8%` cultivation aura, convenient `propose_dual_cultivation`, and `-3 tam_ma`/year Dao-Heart harmony.
  2. **`su_do` (Master / Disciple):** Wire `Ties.errand()` (`ties.gd:922`) as a **"Dispatch Disciple Errand (*Phái Đệ Tử Lịch Luyện*)"** verb (returns regional herbs/rumors/materials & gives disciple XP), and allow designating a living Master, Disciple, or `dao_lu` at your location as **Breakthrough Protector (*Hộ Pháp*)** (`-30%` backlash severity on failed breakthroughs).
  3. **`companion` & `ket_nghia`:** Make a pinned `companion` follow `player.location_id` on travel (granting `-20%` travel ambush hazard + scouting rumor bonus), and wire `Ties.p_help()` (`ties.gd:907`) for sworn-sibling warning letters / emergency aid.
  4. **`feud` (Blood Feud):** Wire `avenger_max` into 1 travel/road **Vendetta Ambush** pulse (`events_templates.json` / `travel.gd`) and occasional **Auction Counter-Bidding** by living feud-holders so *ân oán* actually bites back.
- **Effort:** `M` (cleanly splittable into two `S` deliverables: Co-Reside/Protector/Companion travel + `Ties.errand`/`p_help`/Feud vendetta)

---

### P1 — High-Impact Gameplay & Xianxia Feel Polish

#### [P1-1] Passive-Only `Tâm Ma` (Heart Demon) Loop: 15-Year Decay With Zero Solo Meditation Verb (`Tĩnh Tâm Điều Tức`) & Silent Seclusion Pause
- **Tag:** `Both` (`Gameplay` + `Game Feel`)
- **Player Impact:** One failed breakthrough adds `+15 tam_ma` (`cultivation_realms.json:200`), which decays at `0.25`/season (`character_attributes.json:59`) — **60 seasons (15 in-game years)** of waiting! The only calming pill (`Tĩnh Tâm Đan`, `items_recipes.json:155-182`) requires Đan Đạo Lv 3 + `68` Water value of `Băng Tâm Thảo`, and NPC reductions (`exhort`/`counsel`/`counsel_deviation`, `interaction_service.gd:2148-2226`) require specific NPC traits. A secluded cultivator in their own Cave Abode cannot actively meditate to pacify their own Dao Heart, and when `wake_heart_demon` triggers at `tam_ma >= 40` during seclusion, it simply stops the clock with no dramatic confrontation!
- **Verified Live Evidence:**
  - `assets/data/character_attributes.json:59` (`tam_ma_natural_decay: 0.25`), `src/gameplay/session/game_session.gd:1446` (only passive tick).
  - `src/gameplay/session/session_multi_runner.gd:837-845`: `wake_heart_demon` returns `{"stop_reason": "heart_demon"}` without firing an interactive Heart Demon event.
- **Concrete Polish Proposal:**
  1. Add **Quiet Contemplation (*Tĩnh Tâm Điều Tức*)** as a 1-season focus action at any safe home/abode: grants `0 tu_vi`, removes `6 + floor(dao_tam / 15)` `tam_ma` (bonus from incense/Water-vein/Tĩnh Thất), and gives a small `+1 dao_tam` tempering cap per realm.
  2. When `wake_heart_demon` fires during seclusion (`tam_ma >= 40`), trigger a 3-choice **Heart Demon Intrusion (*Tâm Ma Xâm Nhập*)** event: *(a) Steel Dao Heart* (`dao_tam` check → `-10 tam_ma` + small insight), *(b) Burn Calming Pill/Incense* (safe `-15 tam_ma`), or *(c) Indulge Demonic Shortcut* (`+tu_vi` burst at `+10 tam_ma` & qi-deviation risk).
- **Effort:** `S–M`

---

#### [P1-2] Origin Fantasy Collapse After Season 1 (Especially `Gia Tộc` Missing `clan_id` & Thin Ongoing Identity)
- **Tag:** `Both` (`Gameplay` + `Game Feel`)
- **Player Impact:** Birth creation offers three classic xianxia archetypes — *Tán Tu* (Rogue Cultivator), *Tông Môn* (Sect Disciple), and *Gia Tộc* (Clan Heir). While `tan_tu` enjoys 60 pulse templates and 9 stories, **`gia_toc` and `tong_mon` evaporate after Season 1**: `gia_toc` spawns 1 renamed parent and 0–2 siblings in a town **without even assigning a `clan_id`**, and then gives zero clan-hall anchor, zero family crises, and zero heirloom duties for the rest of a 1,000-year life.
- **Verified Live Evidence:**
  - `assets/data/events_hooks.json`: **`0` origin-gated hooks** for `tan_tu`, `tong_mon`, or `gia_toc`.
  - `assets/data/events_stories.json` (`342` stories): only **`4` `gia_toc`** and **`4` `tong_mon`** (vs `9` `tan_tu`).
  - `assets/data/events_templates.json` (`224` templates): **`6` `gia_toc`** and **`6` `tong_mon`** vs **`60` `tan_tu`**.
  - `src/gameplay/session/game_session.gd:582-583, 3012-3074` (`_clan_family`): renames parent/siblings and links `kin`, but **never sets `clan_id`** on `player`, `parent`, or `peers` (leaving clan-based hooks and `invoke_clan` identity half-disconnected).
- **Concrete Polish Proposal:**
  1. **Quick Fix (`XS`):** Mint a deterministic `clan_id` (`"clan_player_%s"`) in `_clan_family()` (`game_session.gd:3054-3073`) shared across player, parent, and siblings, and let `gia_toc` heirs access `invoke_clan` (`interaction_service.gd:2094`) with their clan surname.
  2. **Origin Arc Polish (`M`):** Author 3 concise realm-milestone hooks (LK→TC→KD) per origin (`9` hooks total): *Gia Tộc* (Family Elder's Dying Bequest → Rival Clan Raid / Defend Ancestral Vein → Establish Clan Branch); *Tông Môn* (Outer Peak Trial → Elder Sponsorship Dilemma → Inner Sanctum Oath); *Tán Tu* (Black-Market Scrap Map → Rogue Alliance Pact → Self-Made Senior Reputation).
- **Effort:** `XS` (`clan_id` fix) + `M` (9 origin milestone hooks)

---

#### [P1-3] Dry Tabletop-Log Breakthroughs (`"Roll 73 vs 70%."`) & Silent Minor-Stage Crossings
- **Tag:** `Game Feel`
- **Player Impact:** Crossing from *Luyện Khí* to *Trúc Cơ* or *Trúc Cơ* to *Kết Đan* — after decades of planting Spirit Herbs, brewing pills, and building arrays — is the signature emotional climax of early/mid-game *Phàm Nhân Tu Tiên*. Today, `breakthrough()` outputs raw tabletop debug text (`"Roll 73 vs 70%."`) inside a plain `_centre_summary` box, and the Golden Dao-Lotus breakthrough VFX (`character_window.gd:1049`) **doesn't even play** if you triggered Breakthrough from the Map HUD/Advisor rather than `CharacterWindow`! Meanwhile, crossing minor stages (*Sơ kỳ → Trung kỳ → Hậu kỳ → Đại viên mãn* — a massive `+37%` geometric power leap!) passes silently with zero consolidation beat.
- **Verified Live Evidence:**
  - `src/gameplay/session/game_session.gd:7346, 7381, 7397`: Emits literal `"Roll %.0f vs %.0f%%."` and dry stat-delta prose.
  - `src/ui/greybox/map_screen.gd:7454-7460`: Triggers `_audio.trigger_breakthrough_stinger()` and opens plain `_centre_summary(...)`, never calling `NonCombatVfxFx` on the map viewport.
  - `src/ui/windows/character_window.gd:1033-1053`: Golden Dao-Lotus VFX only fires inside `CharacterWindow.show_view()`.
  - `src/gameplay/cultivation/cultivation_rules.gd:154-170`: `_climb()` increments `c.stage` with zero minor-stage milestone event/beat.
- **Concrete Polish Proposal:**
  1. Replace raw `"Roll X vs Y%"` headline lines in `game_session.gd:7346-7407` with realm-specific atmospheric xianxia prose (*"Spiritual qi surges through your dantian like a bursting dam — your Foundation Pillars crystallize!"* / *"Meridians shudder under stray qi; the pill's essence scatters before the Golden Core can form."*), keeping the exact roll/odds cleanly inside a secondary breakdown/tooltip line.
  2. Fire a non-blocking **Golden Dao-Lotus Breakthrough Celebration** directly on `MapScreen` (`NonCombatVfxFx.play_radial_celebration`) whenever a non-tribulation Great Breakthrough succeeds from any entry point.
  3. Add a crisp 1-beat **Minor-Stage Consolidation Toast + Jade Ink-Ring Pulse** (*"Trúc Cơ Trung Kỳ — Foundation Stabilized, +37% Realm Stature"*) when `stages > 0` outside bulk fast-forwarding (or summarized on exit).
- **Effort:** `S`

---

#### [P1-4] Flat Sect Life: Generic `mission()` Cash Button, Unreachable `Chân Truyền` Core Disciple Rank, & Wilderness-Only Abodes (Hardcoded Ground Walk)
- **Tag:** `Both` (`Gameplay` + `Game Feel`)
- **Player Impact:** Wave B brilliantly added Scripture Pavilion manuals, Sect Treasury, Warscore quests, and `tong_chu` headship — yet day-to-day sect life STILL has three glaring *Phàm Nhân* immersion cracks:
  1. Clicking **Sect Mission** (`mission()`) is a featureless 1-click cash dispenser with zero flavor or choice.
  2. An Inner Disciple or Elder cannot open a **Sect Spirit-Peak Cave Abode (*Linh Phong Động Phủ*)** inside their own sect — they must wander into the wilderness AND `open_abode()` forces a hardcoded `"ground"` walk even if they own a Flying Boat or mount!
  3. The iconic **Core Disciple (*Chân Truyền Đệ Tử*)** rank — the bridge between Inner Disciple and Elder where a senior takes you under their wing — is collapsed out of the player ladder (`ngoai_mon → noi_mon → truong_lao → tong_chu`).
- **Verified Live Evidence:**
  - `src/gameplay/session/game_session.gd:2024-2060`: `mission()` computes a flat `sect_base_income` payout with zero task variety or sect-archetype flavor.
  - `src/gameplay/session/game_session.gd:2779-2860`: `open_abode()` rejects non-wilderness tiles (`L2786`), and `L2817-2822` hardcodes `tg.trip(..., "ground", ...)` (`"You walk %.2f season(s)..."`).
  - `src/gameplay/sects/sect_members.gd:60-73`: `_CANONICAL_LADDER_RANK` maps `chan_truyen` back onto `noi_mon`, making `chan_truyen` unachievable for the player despite NPCs holding it (`L29`, `build_generator.gd:45`).
- **Concrete Polish Proposal:**
  1. **Immediate (`XS`):** Fix `open_abode()` (`game_session.gd:2817-2822`) to resolve the player's fastest travel mode (Flying Boat / Mount / Foot) instead of hardcoded `"ground"`.
  2. **Sect Spirit-Peak Abode (`S`):** Allow `noi_mon`+ members to claim a Sect Spirit-Peak Abode at their sect HQ (using sect peak density, `-25%` upkeep, forfeited on desertion/expulsion).
  3. **Sect Hall Assignment Board (`M`):** Upgrade `mission()` at a sect HQ into 3 archetype-flavored seasonal assignments (e.g., *Herb-Garden Tending* [+LT +Alchemy/Herb XP], *Mountain Gate Patrol* [+LT +Standing +small Combat/Patrol event chance], *Scripture Transcription* [+Contribution +`ngo_tinh`/manual progress]) — keeping it crisp and 1-click without 4X bloat. Optionally unlock **Core Disciple (*Chân Truyền*)** honorific via Elder/Master sponsorship (`su_do` + Inner rank).
- **Effort:** `XS` (travel mode) + `S` (Sect Peak Abode) + `M` (Sect Hall assignments)

---

### P2 — Medium-Impact Xianxia Depth & World Feel

#### [P2-1] Empty Ruined Cave Abodes (`_npc_ruin`): Missing the Classic *Cổ Tu Động Phủ* (Ancient Cultivator Ruin) Thrill
- **Tag:** `Both` (`Gameplay` + `Game Feel`)
- **Player Impact:** Finding a fallen Golden Core or Nascent Soul elder's hidden *động phủ* — overgrown with century-old herbs, half-broken spirit arrays, and a final jade slip — is pure *Phàm Nhân Tu Tiên* magic. Currently, dead NPC abodes spawn as completely barren dirt shells.
- **Verified Live Evidence:**
  - `src/gameplay/world/cave_abode.gd:844-941` (`_npc_ruin`): Populates `"Phế động phủ của <Name>"` with `"layer1": {}, "order": [], "dormant": []` — zero surviving herbs, zero intact array remnants, zero relics.
- **Concrete Polish Proposal:** When a Kết Đan+ NPC's ruin spawns, seed a deterministic lightweight `ruin_cache`: 1–2 surviving overgrown herbs (aged by elapsed seasons since death, capped cleanly), 1 damaged Level-1/2 array remnant (restorable at half cost if claimed), and a realm-appropriate chance of a **Fallen Senior's Jade Slip** (small manual/recipe/tu_vi inheritance) claimed via a 1-season **Explore Ruin (*Thám Hiểm Phế Động*)** action.
- **Effort:** `S–M`

---

#### [P2-2] Spirit Beast Upkeep & Non-Combat Utility: Allow Monster-Core/Herb Feeding & Family Exploration Perks
- **Tag:** `Both` (`Gameplay` + `Game Feel`)
- **Player Impact:** Raising Spirit Beasts (*Linh Thú*) and Blood-Soul Insects (*Linh Trùng*) is awesome in combat and advancement (`BeastKeeper`, `InsectColonyKeeper`), but day-to-day upkeep feels like paying a cash subscription (`feed_lt_by_season: [2, 10, 75, 500, 3750]`). A xianxia beast tamer should be able to toss surplus monster cores (*Yêu Đan*) or elemental herbs to their beast for food & loyalty, and feel their beast's presence outside fights (beyond mount speed).
- **Verified Live Evidence:**
  - `src/gameplay/character/beast_keeper.gd:225-236, 1326-1390` & `assets/data/creatures_linh_thu.json:18-24`: Seasonal feeding strictly deducts spirit stones; only `advance_beast` (`L740-848`) accepts beast cores/herbs. Outside `mount_travel_speed_pct` (`L112-118`), beasts offer zero non-combat utility.
- **Concrete Polish Proposal:**
  1. Add **"Feed Core / Spirit Herb (*Cho Ăn Yêu Đan / Linh Thảo*)"** action crediting `1–4` seasons of prepaid feed + `+5` loyalty (uses matching-element herbs or `yeu_dan_kim`/`yeu_hon_tinh`).
  2. Give each major beast family 1 lightweight non-combat perk while active & loyal (e.g., Fox/Avian `+15%` wild search herb/clue yield; Tortoise/Earth reduces abode upkeep fade risk; Insect/Wood `+5%` herb field growth).
- **Effort:** `M`

---

#### [P2-3] Personalized *Xuất Quan* (Post-Seclusion Emergence) Chronicle & Story Trigger Breadth
- **Tag:** `Game Feel`
- **Player Impact:** Emerging from a 10–25 year *Bế Quan* seclusion in *Phàm Nhân Tu Tiên* is haunting because time moved on without you — elders died, juniors overtook you, wars redrew borders. Today, `trigger_post_seclusion_emergence` fires a generic `on_year_start` story/hook/pulse without a personal summary of **who you knew that aged, broke through, or died** while your cave door was sealed. Meanwhile, `96.2%` (`329/342`) of authored stories still have primary `on_arrive`/`on_talk` hooks (only `28` have `secondary_hooks`), keeping secluded cultivators narrative-starved.
- **Verified Live Evidence:**
  - `src/gameplay/events/event_engine.gd:273-370` (`trigger_post_seclusion_emergence`): Fires 1 story/hook/pulse with no snapshot diff of known ties/sect changes during the retreat.
  - `assets/data/events_stories.json`: Primary `start.hook` = `on_arrive: 239`, `on_talk: 90` (`329/342 = 96.2%`); only `28` stories have `secondary_hooks` (`15` `on_year_start`, `13` `on_breakthrough`).
- **Concrete Polish Proposal:** Snapshot known ties/sect status at `multi_begin("closed_door")` and prepend a crisp 3–5 line **Emergence Chronicle (*Xuất Quan Ký Sự*)** on exiting `>= 3y` retreats ("During your 12-year seclusion: Master Trần passed away at age 482; rival Lục Minh condensed his Golden Core; Thiên Kiếm Tông seized 2 border provinces"), and add `secondary_hooks` to ~40 more non-location-locked stories.
- **Effort:** `S`

---

### P3 — Quick Polish & Hygiene

#### [P3-1] Remove Dev/LLM Jargon From Player-Visible `khi_van` Attribute Description
- **Tag:** `Game Feel`
- **Player Impact:** Breaks xianxia immersion and contradicts Standing Ruling #6 ("no LLM required").
- **Verified Live Evidence:** `assets/data/character_attributes.json:7`: `"desc": "Fortune: kỳ ngộ, rare finds, crafting crits, ceiling of LLM-invented rewards"`.
- **Concrete Polish Proposal:** Replace with `"Fortune: kỳ ngộ encounters, rare finds, crafting crits, and serendipitous windfalls."`
- **Effort:** `XS`

---

## Cross-Genre Debate Tensions for Wave 2

1. **Climax Spectacle vs. Pure Buildcraft Speed (`@playtester-rpg`, `@playtester-battler`, `@senior-designer`):** Should we invest art/VFX/audio budget into the **8 Lv 110 Ascension Tribulation bosses** (`P0-1`) and **non-tribulation Breakthrough ceremony + Minor-Stage beats** (`P1-3`), or keep endgame iteration crisp and mechanical? My stance: *Ten Thousand Daos* already has 9.5/10 math — an Ascension boss with no portrait/flipbook/SFX after a 100-hour run is an emotional betrayal that undermines every buildcraft hour leading up to it.
2. **Social *Giang Hồ* Payoffs vs. Power Creep / Scope Bloat (`@playtester-rpg`, `@playtester-gsg`, `@playtester-econ`):** Activating `dao_lu` Co-Reside, `su_do` Breakthrough Protector + `Ties.errand()`, `companion` travel guard, and `feud` vendettas (`P0-2`) breathes *Phàm Nhân* life into the 5,000-NPC world — how do we keep these payoffs **mechanically meaningful without inflating macro breakthrough rates (`0.70/0.70/0.30/0.20`) or turning the game into a dating/errand spreadsheet**? (My proposal: Protector mitigates *backlash severity*, never breakthrough probability; `Ties.errand` uses existing `npc_relationships.json` stipend-bounded `B_errand`!)
3. **Solo `Tâm Ma` Meditation (`Tĩnh Tâm Điều Tức`) vs. Alchemy/Market Demand (`@playtester-econ`, `@senior-designer`):** Does giving secluded players an active 1-season `Tĩnh Tâm Điều Tức` meditation verb (`-6..-12 tam_ma`, `0 tu_vi`, `P1-1`) undermine `Tĩnh Tâm Đan` pill economics, or is trading a whole season of cultivation (3 months of lifespan & zero `tu_vi`) a fair xianxia tradeoff while pills remain the instant zero-season premium option?
