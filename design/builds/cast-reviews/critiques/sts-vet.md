# Honest Combat & Build System Critique — Slay the Spire / Deckbuilder Tempo & Combo Lens (`sts-vet`)

**Reviewer:** `@sts-vet` (Slay the Spire / Tactical Deckbuilder Tempo & Combo Veteran Playtester)  
**Scope:** Playtest audit of all 50 Pilot Cast Builds (`batch_01` + `batch_02`)  
**Overall System Verdict:** **`8.0 / 10`** — *Shockingly deep, genuinely joyful combo-deck architecture held back from a 9.5/10 by the lack of active art pruning, silent self-sabotage traps, and spender/stance collisions.*

---

## 1. Overall Enjoyment & Impression of the Game/Build System (`8.0 / 10`)

### What Truly Sings
At its best, *Ten Thousand Daos* captures the exact dopamine loop that makes *Slay the Spire* endlessly replayable: **tight 6-to-8-card engines where every art feeds the next art's resource, counter, stance, or detonation window**.

When a build respects deck tightness and tempo math, it feels incredible to copy and pilot:
- **Multi-axis bridging (`doan_thuong_hai`, `9.0`):** `swelling-tide-palm` carries both `water` and `palm` tags—acting like a *Watcher/Silent* bridge card that simultaneously cashes out Tide/Water stacks, returns linh lực, and ticks `answering-palm` toward Thousand Echo, while `brimming-cup` + `Rising Tide` + `Still Water` turn linh lực overflow into a skill-expressive offense/heal minigame.
- **Zero-waste tag-morph loops (`han_tu_nguu`, `9.0`):** `Gale-Edge Sword Heart` morphs all Metal sword arts into Wind, turning a lean 7-card deck into an Evade → Guaranteed Crit (`Blunt-Back Iron Blade`) → Wine Heal/LL (`Cracked Sorghum Wine Gourd`) → `sheathed-edge` → `through-the-mountain` loop with zero dead cards.
- **Self-harm scaling & turbo-CDR engines (`hung_phan_vu`, `8.5`; `ve_van_co`, `8.5`; `on_trong_luong`, `8.5`; `uy_thuong_dien`, `8.0`):** Ironclad *Rupture*-style self-Burn scaling (`into-the-vent` → `feathers-burn`), permanent +60% speed / `-1.5s` CDR cycling (`relay-the-grid`), block-to-linh-lực-drain Barricade tanks (`Keystone Toll Seal` + `Twin Bridges`), and 6-second resistance-shredding flood windows (`open-the-sluice` → `paddy-mud` + `harvest-bloom`) all prove the combat ruleset can sustain distinct, replayable archetypes.
- **Emergent cross-card tech (`bach_ngung_lo`, `7.0`):** Discovering that `deep-winter-form` (lays 2 Ice on every hit) turns a 6-hit `needle-rain` into a single-cast **+12 Ice stack bomb** is peak deckbuilder joy.

### What Breaks the Fun
The exact opposite of StS craft happens whenever a build stacks 3 full techniques without pruning, or hits an opaque rules collision:
- **Bloated 10–12 card decks** (`quan_hoai_son` 12+2, `tham_trung_binh` 12+1, `manh_da_vu` 12+1, `khuat_dinh_cuong` 11+1, `ve_tinh_han` 11, `to_cam_loan` 11, `tieu_lac_anh` 11) feel like drafting every rare card in Act 2 and never visiting a Shop to remove Strikes. Cooldown queues clog, keystones and stances step on each other, and signature payoffs get buried.
- **Silent, punishing self-sabotage traps** ruin piloting trust. A player copying an NPC build should never discover mid-fight that their own song resets their own movement counter (`to_cam_loan`), their posture explodes in their face at 6 seconds (`dong_hong_lo`), their finisher permanently locks 100% of their deck (`ninh_truc_thuc`), or their healing art shuts down their mana keystone for 10 seconds (`diem_tu_to`).

---

## 2. What the Game Should ADD

1. **Active Art Deck Pruning / Slotting Cap (The Missing "Card Removal" Mechanic):**
   - Right now, slotting 3 techniques dumps all 9–12 unlocked arts (plus base-weapon vanilla strikes!) into active rotation. In deckbuilders, **removing weak/clashing cards is half the skill**.
   - **Add:** Let cultivators **mute/bench** individual unlocked arts from their active combat deck (e.g., an active hotbar/deck of **5–8 slotted arts** drawn from all unlocked technique/artifact arts, with optional "tight-deck" synergy or faster rotation clarity). Players (and NPC builds!) could immediately cut vanilla `chaos-bolt` on `mac_quy_khu`, cut `wash-the-feet` on `doan_thanh_lang`, cut `marching-dirge`/`blood-ink-writ` on `nghe_hong_dau`, and bench `phoenix-sings-high-ridge` or `flurry-stance` when they clash.
2. **Pre-Fight Deck Diagnostics ("Deck Doctor" Warnings):**
   - Surface clear, player-readable build warnings before a duel starts whenever the engine detects:
     - **Stripped arts** (`only_tag` deleting 3–8 arts: `thang_vo_ta`, `co_da_lan`, `to_duong_chi`)
     - **0% active trigger/mod matches** (`Fire Feeds Fire` with 0 Fire arts on `lang_hong_tieu`/`tieu_lac_anh`; `Open Sky` with 0 empty slots on `tu_nhat_minh`/`tham_trung_binh`; `First Light` 3pc missing `mountain-cleave` on `luc_thanh_sam`; `The Yearly Seed` 3pc missing a Fire art on `ninh_truc_thuc`; `Heaven's Eye` with 0 Exposed on `tham_chieu_anh`/`ve_tinh_han`)
     - **Direct negative collisions** (`Keen Edge` voiding +45 block on `do_tinh_ha`; `Immovable Mountain` voiding `+12%` curse haste on `tram_tich_duong`; `the-haze-gathers` shutting off `Sun and Rain` on `diem_tu_to`).
3. **Diegetic Combo & Counter Telemetry Bar:**
   - The best decks track invisible micro-resources (`Tide`, `Plumage` 5 colours, `Afterimage`, `Feather`, `Echo`, `Tempo`, `Strata`, `Fray`, `Momentum`, `Hour 1/2/3`, `Movement 1–7`). Add a compact **Combo Pips HUD** showing active counters and highlighting when an art is currently **Empowered / Step 2 / Step 3 ready**—just like StS's glowing yellow card borders!
4. **A Dedicated 1-Slot "Tech / Sideboard" Utility Socket:**
   - Narrow counterplay cards like `clear-heart-mirror` (`so_ngoc_ho`, dead vs non-soul foes) or `ninth-fathom` (`doan_thanh_lang`) shouldn't have to bloat a tight 6-card main deck. Allowing 1 conditional reactive/tech art slot (or Ward/Reserve slot expansion) would dramatically improve defensive deck variety.
5. **More Low-Cost "Cantrip / Bridge" Arts & Reserve Arts:**
   - Across all 50 builds, **Reserve Arts** barely appear (only 4 builds use them: `mac_quy_khu`, `tu_nhat_minh`, `manh_da_vu`, `co_da_lan`) and **Cast/Drain Wards** appear on only 5 builds! Adding accessible 1–2s "0-cost Shiv / Draw" bridge arts (`quick-draw-cut`, `backwash-seal`, `step-back`) and build-defining Reserve Auras for every element would deepen mana-budget decisions tremendously.

---

## 3. What the Game Should IMPROVE

1. **Fix the 7 Hidden Self-Sabotage & Lockout Traps Caught Across the Pilot 50:**
   - **`to_cam_loan` (`6.0`):** `phoenix-sings-high-ridge` carries the `song` tag, which explicitly **resets `remnant-next-movement` back to Movement 1**—making Movement 7 and *Playing Past the Break* unreachable. Exempt Phoenix canon songs (or give players a tag-lock/bench option).
   - **`dong_hong_lo` (`6.5`):** `the-pot-is-finished` lasts **8s** but only grants a **6s** Water buff; with 0 other Water-buff generators, it **self-destructs at 6s** and hits him for 0.6 Fire. Give it an 8s buff or pair him with `brimming-cup`.
   - **`ninh_truc_thuc` (`6.0`):** `the-flowering` permanently **seals all Wood arts**—locking out **6 of 6 cards** in his deck! Either give him a Fire fallback art (which also fixes *Forced to Seed*'s missing Fire trigger!) or change `flowered` to suppress Wood *healing* rather than locking 100% of Wood attacks.
   - **`diem_tu_to` (`6.5`):** `the-haze-gathers` sets `hregen_inc -1000` for 10s, completely shutting off his `Sun and Rain` mana engine while keeping `-30%` max linh lực. Make `the-haze-gathers` bank *post-regen* healing or stop breaking `Sun and Rain` synergy.
   - **`do_tinh_ha` (`5.5`):** `Army-Breaker's Harness` 3pc eats ALL foe Earth stacks **before** `the-seventh-star-falls` strikes, zeroing out `the-pivot-does-not-turn`'s `+4%` Metal damage per Earth stack on his signature finisher. Consume Earth stacks *after* hit calculation (or snapshot them).
   - **`manh_da_vu` (`5.5`):** Slots `the-chain-carries-it-down` (Thunder-root only, dead on his non-Thunder root) alongside `bronze-answers`, and his 6 non-Metal arts constantly wipe `rain-before-the-peal`'s `Gathering Rain` stacks.
   - **`trieu_xich_ha` (`6.5`) & `lang_hong_tieu` (`2.5`):** `flurry-stance` actively suppresses plain sword arts—disabling their own `flying-sword-strike`!
2. **Rescue `c_art=0` Strike-Starved Echo Decks:**
   - `diep_to_quyen` has **7 of 7 arts at `c_art=0`**, starving `cloud-in-the-pool`'s 50% damaging-art echo.
   - `ho_tung_nguyet` (8/9 at `c_art=0`) and `du_tinh_luu` (5/6 at `c_art=0`) only have light `backwash-seal` (1.4) as a damaging target, wasting `backwash-seal` and `The Ninth Bend`'s heavy-echo potential. Every echo/duplicate kit needs at least **1–2 genuine payoff strikes**.
3. **Prune 10–12 Card Bloat & Remove Mandatory Vanilla Base-Weapon Fillers:**
   - High-realm kits should converge toward **6–8 tightly interlocking arts**, not 11–12. And base weapons (`flying-sword-strike`, `fan-gust`, `gourd-spout`) should NEVER force plain filler strikes into a character's active rotation once they have 4+ real technique arts (`to_cam_loan`, `ve_tinh_han`, `lang_hong_tieu`, `tieu_lac_anh`).
4. **Close Orphaned Step/Empower Conditions Across Techniques:**
   - Too many arts have dead Step 2/3 text when slotted outside one exact pairing: `sheathed-edge` (`han_tu_nguu`, wants Temper/Sundered), `coiling-thrust` (`do_tinh_ha`, `ve_tinh_han`, `ngu_tran_bac`, wants Nocked Arrow / 4 Slowed Time), `flint-volley` (`nhiep_tan_sa`, `su_hoanh_duc`, `to_cam_loan`, wants Red Sun Scripture arts), `stone-warden-call` (`khuat_dinh_cuong`, `ve_tinh_han`, wants Deep Vein arts), and `Seven-Star Array Flag` (`doan_ngoc_hanh`, needs 7 formation casts with only 1 toggle formation art). Broaden alternate step triggers to tag-based conditions (e.g., "any Fire art" instead of hard-coding "Red Sun Scripture art") so cross-canon deckbuilding actually blooms!
5. **Fix Systemic `buff` vs. `debuff` Scoped Mod Leaks:**
   - Repeatedly across the roster (`ho_tung_nguyet`, `chau_phi_van`, `phan_vat_hoa`, `ve_van_co`, `thoi_khinh_hong`, `nhiep_co_tan`, `uy_thuong_dien`, `tram_tich_duong`, `to_van_chieu`), items or canons boost `[element, buff]` when the character's entire deck lays `[element, debuff]` (or vice versa). Aligning these scopes immediately cleans up dead lines without inflating power budgets.

---

## 4. What the Game Should REWORK

1. **Rework `only_tag` Hard-Stripping (`Ten Thousand Swords Return`):**
   - Silently deleting **3 to 8 unlocked arts** (`thang_vo_ta` -3, `co_da_lan` -6, `to_duong_chi` -8—erasing her entire Tier-3 MAIN canon!) is the single worst deckbuilder feel-bad in the game. Even worse, all four builds running it (`thang_vo_ta`, `han_tu_nguu`, `to_duong_chi`, `co_da_lan`) only carry **1 sword artifact**, getting just `L5 +8` of its `+32` cap!
   - **Rework:** Change `Ten Thousand Swords Return` from a destructive hard-strip into either: (a) a soft deckbuilder constraint (*"Non-sword arts deal 50% less damage; sword arts gain L5 +6 per slotted sword art, cap +30"*), or (b) pair hard `only_tag` keystones with **dual-tag grants** (like `han_tu_nguu`'s brilliant `Gale-Edge Sword Heart`) and hard-prevent NPC builds from taking `only_tag` if it strips >1 art.
2. **Standardize Stance vs. Field vs. Overlay Slots:**
   - The best recent designs (`rooted-bark` on `luc_thanh_sam`, `sit-against-the-door`/`eighth-month-snow` on `thai_le_tuyet`, `the-pivot-does-not-turn`, `wall-of-red-rock`, `dusk-haze`) wisely use self-counters or combined stances so they don't overwrite the player's primary Stance.
   - Older stances (`mountain-stance` vs `mountain-root-stance` on `on_trong_luong`/`ngu_tran_bac`; `deep-lake-stance` vs `wash-the-feet` on `doan_thanh_lang`; `brazier-form` vs `flurry-stance` on `trieu_xich_ha`; `marching-dirge` vs `dawn-flight` on `chau_phi_van`; `sunset-clouds` vs `one-colour` on `hinh_trong_son`/`tieu_lac_anh`) randomly stomp each other.
   - **Rework:** Separate **1 Body/Combat Stance slot** + **1 Arena Field slot** cleanly engine-wide, so a Field never overwrites a Stance and vice versa.
3. **Rework Destructive Stack-Spender Cannibalization:**
   - Decks with 2–3 spenders (`furnace-heart` + `heat-haze` + `ash-rebirth`; `shatter-palm` + `rime-lock-seal` + `ice-moon-stills-tide`; `sinking-weight` + `last-light-on-the-field`; `gather-more` + `Ten Thousand Poisons`; `furnace-heart` + `steam-from-the-jacket` + `gourd-swallows-flame`) punish players for drafting synergistic cards of the same element!
   - **Rework:** Give spenders either **capped consumption** (e.g., spend up to 10 stacks instead of wiping all 60), **threshold floors** (e.g., `Frost Seal` / `Ten Thousand Poisons` protect a floor of 10 stacks from non-finisher spenders), or explicit Formation Diagram spender gates.
4. **Rework Composed-Wait vs. Fast-Cast Friction:**
   - Mechanics requiring 2–3s with no damaging art (`the-seventh-star-falls`, `The Undefeated`, `Serve a Term`, `fixed-pole`, `rain-before-the-peal`) constantly break whenever a build also owns a 2–4s strike (`co_da_lan`, `do_tinh_ha`, `ngu_tran_bac`, `manh_da_vu`, `lang_hong_tieu`).
   - **Rework:** Either add a **"Sheathe / Hold Cooldown" condition** (so fast arts automatically hold during a Composed charge window) or shift Composed triggers to "while in a Composed stance / no *movement* art fired," letting wait-and-burst decks actually feel tactical instead of accidentally self-canceling.
5. **Rework "Kitchen-Sink" Passive Downsides on Top Builds:**
   - `tu_nhat_minh` has a 9.5/10 6-card active art deck buried under 7 contradictory keystones (`Open Sky` -30% artifact power with 0 empty slots, `Utmost Yin` -20% dmg, `Heaven's Eye` + `Utmost Yang` -60% ward, `Vajra-Hide` -20% heal with 0 `hp_cost` arts). Enforce a **hard keystone cap per realm** (e.g., 1 at Kết Đan, 2–3 at Nguyên Anh, 4 at Hóa Thần) so every keystone choice feels like an iconic *Slay the Spire* Boss Relic rather than a stat-stick soup.

---

## 5. Top 5 Highest-ROI Fixes (Ranked by Player Deckbuilding & Piloting Fun)

| Rank | Fix | Why It's Highest-ROI for Fun | Builds Immediately Improved |
|---:|---|---|---|
| **1** | **Add Active Art Pruning / 5–8 Card Deck Slotting + Stop Forcing Vanilla Base-Weapon Strikes** | Gives players the core *Slay the Spire* thrill of sculpting a razor-tight combo loop and immediately fixes 10–12 card bloat across the cast. | `quan_hoai_son`, `tham_trung_binh`, `manh_da_vu`, `khuat_dinh_cuong`, `ve_tinh_han`, `to_cam_loan`, `tieu_lac_anh`, `lang_hong_tieu`, `nhiep_tan_sa`, `su_hoanh_duc` |
| **2** | **Rework `only_tag` (`Ten Thousand Swords Return`) & Rebuild the 4 Broken Trap Kits** | Eliminates the worst newbie traps where players copy an elder/heroine build only to find 6–8 arts deleted or an entire 7-node Fire tree 100% dead. | `to_duong_chi`, `co_da_lan`, `thang_vo_ta`, `lang_hong_tieu`, `tieu_lac_anh`, `ve_tinh_han` |
| **3** | **Fix the 7 Hidden Self-Sabotage / Lockout / Dead-Trigger Bugs** | Restores complete mechanical trust: no song resetting its own score, no 6s self-destructing posture, no 6/6 deck self-seal, no heal killing its own mana keystone, no dead 3pc set triggers. | `to_cam_loan`, `dong_hong_lo`, `ninh_truc_thuc`, `diem_tu_to`, `do_tinh_ha`, `luc_thanh_sam`, `hinh_trong_son` |
| **4** | **Separate Stance Slot vs. Field Slot & Broaden Cross-Canon Step Triggers** | Eliminates arbitrary stance overwrites and lets players mix-and-match techniques creatively without hitting hard-coded canon-name dead ends. | `doan_thanh_lang`, `on_trong_luong`, `ngu_tran_bac`, `trieu_xich_ha`, `chau_phi_van`, `han_tu_nguu`, `nhiep_tan_sa` |
| **5** | **Add Pre-Fight "Deck Doctor" Conflict Warnings + In-Combat Empower/Counter Pips HUD** | Turns opaque hidden counters (`Plumage`, `Tide`, `Fray`, `Hour`, `Afterimage`, `Momentum`) into readable, deeply satisfying tactical feedback that teaches players how to build and pilot like pros. | **All 50 builds + every player-crafted build** |
