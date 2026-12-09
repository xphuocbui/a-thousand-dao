# Path of Exile Buildcraft & Theorycraft Critique — *Ten Thousand Daos* (Pilot 50)

**Reviewer:** `@poe-vet` (Path of Exile Buildcraft & Theorycraft Veteran Playtester)  
**Scope:** Full mechanical audit of all 50 Pilot Cast Builds (`batch_01` + `batch_02`), Đạo Đồ Keystones, Techniques, Combat Arts, Named Artifacts, Sets, and Ways.

---

## 1. Overall Enjoyment & Impression of the Build System — **`8.5 / 10`**

Let me say this up front as a 5,000-hour Path of Exile theorycrafter: **this build engine has the real spark.** Most RPGs slap `+10% Fire Damage` onto 40 items and call it "build variety." *Ten Thousand Daos* actually understands the golden rule of PoE buildcraft — **builds are rule-bending engines (`Enabler -> Feeder -> Payoff`), not stat-sticks.**

When this system clicks, it makes me want to open a spreadsheet and stay up until 3 AM optimizing it:
- **Rule-Bending Uniques:** `wind-heron-fan`'s *Phantom Dodge* (`ung_hac_minh`, `9.5`) — *"Each basic attack that lands counts as an evade for your arts' counters"* — is literal *Cast on Crit* / *Wardloop* brilliance. One unique hijacks an entire stat axis and feeds five separate evade-counter arts at once.
- **Tag-Bridging Conversions:** `one-cut-wandering-sword-canon`'s *Gale-Edge Sword Heart* (`han_tu_nguu`, `8.5`) — granting `[wind, phong]` to every `[metal]` art — is pure PoE "X counts as Y" elegance, letting Metal swords trigger Wind crit-sustain gourds and Wind notables cleanly.
- **Cross-Canon Keystone Bridges:** Discovering that `nhiep_co_tan` (`9.0`, #6 Global Elo) beats his own Sect Head `dam_tung_lai` (`8.0`) by **+11,400 Elo on the exact same two techniques** purely because `Strangling Vines` (`9015`) converts Pine Wave's Wood debuffs into Slowed Time to unlock *Hundred-Fist Rain* and *Thousand Echo* gave me genuine PoE chills.
- **Self-Damage & Downside Inversion:** `hung_phan_vu` (`8.5`) lighting *himself* on fire to stack uncapped `feather_heat` (pure *Eye of Innocence* energy), `su_hoanh_duc` (`9.5`) multiplying 6-hit split feathers through `Fire Lotus` + `Burning Feathers` while deliberately offsetting `-30% crit damage` on gear/tree, `on_trong_luong` (`8.5`) using `Immovable Mountain` to delete stance speed penalties while draining enemy mana dry on 110+ block, and `phan_vat_hoa`'s 4-piece *Hammer Price -> Sold -> Going Once, Going Twice -> Bought Fate* Rube Goldberg machine prove the ceiling here is **9.5/10 generational buildcraft**.

**Why `8.5` and not `9.5` yet?** Because roughly **a third of the 50 builds sabotage their own engines** via unhooked Keystones, silent anti-synergies that automated tag-coherence metrics completely miss, overtuned stat-sticks masking broken trees (`tu_nhat_minh`), crafting notables eating combat passive budgets (`phan_vat_hoa`, `dong_hong_lo`), and `only_tag` hard-stripping (`to_duong_chi`, `co_da_lan`, `thang_vo_ta`). The foundation is incredible — now it needs PoE-grade mechanical hygiene and builder feedback.

---

## 2. What the Game Should ADD

1. **In-Game "Path of Building" Enabler & Anti-Synergy Inspector (Static + Runtime Diagnostics):**
   - Scoped-mod coherence (`100%`) gave false green lights to some of the worst buildcraft traps in the Pilot 50 (`tu_nhat_minh`, `tham_trung_binh`, `ngu_tran_bac`, `tham_chieu_anh`).
   - Add a live **Engine Graph Linter** on the character sheet and cast validator that flags **semantic unhooked rules** in red/amber:
     - *Missing Feeder:* e.g., `Ageless Pine` / `Water Begets Wood` / `Five-Phase Flag` / `Heaven's Eye (Exposed)` / `Seven-Star Flag (7 formation casts)` with `0` or insufficient feeders.
     - *Downside Cannibalization:* e.g., `Open Sky` with `0` empty slots, `Keen Edge` deleting `+45` block rating, `Called Blow` overcapping crit chance by `+18%`, `Still Water` halving 4 healing arts, or `the-haze-gathers` disabling `Sun and Rain`.
     - *Orphaned Set Triggers:* e.g., `hlm-first-light` 3pc asking for `Mountain Cleave` (`luc_thanh_sam`) or `ttv-yearly-seed` 3pc needing a Fire art (`ninh_truc_thuc`).

2. **More PoE-Style Tag-Conversion & Mechanical-Bridge Primitives (Especially "Art Supports"):**
   - Right now, hybrid fantasies like Fire-Sword (`trieu_xich_ha`, `tieu_lac_anh`, `lang_hong_tieu`), Light-Metal (`ve_tinh_han`), or Heal-to-Damage (`diem_tu_to`, `diep_to_quyen`) fail because there are not enough bridges like *Gale-Edge Sword Heart*.
   - Add **Dao Seals / Art Infusions** (PoE Support Gems) or bridge Keystones/Uniques that let a player say: *"Convert 50% of Sword arts to Fire and grant the `[fire]` tag"*, *"Overhealing triggers a Chaos/Wood thorn"*, *"Your Earth debuffs also count as Slowed Time for heavy payoffs"*, or *"Ward breaks trigger your next reserved/ward art."*

3. **Real Reservation Aura & Guard-Ward Ecosystem:**
   - Across all 50 high-end builds, only **4** equip a Reserve Art (`mac_quy_khu`, `tu_nhat_minh`, `manh_da_vu`, `co_da_lan`) and only **4** equip a custom Ward (`tu_nhat_minh`, `quan_hoai_son`, `khuat_dinh_cuong`, `tham_trung_binh`, `to_duong_chi`). Meanwhile, `du_tinh_luu` even has two dead `reserve_eff_pct` notables (`4907`, `4910`) with zero Reserve Arts!
   - Expand Reserve Arts into a core PoE aura-stacking / mana-reservation pillar (elemental heralds, offensive stances, blood-reservation life auras, defensive purity wards) so `reserve_eff_pct` and max linh lực tradeoffs (`Sun and Rain`, `Earthen Armour`) become deep resource puzzles.

4. **Compendium "Copy & Optimize This Build" Blueprint View:**
   - When players inspect or defeat a cast NPC, display their **3-step Engine Card (`Enabler -> Feeder -> Payoff`)** plus any *Dormant / Missing Piece* hook (e.g., `su_hoanh_duc`'s missing Right Wing, `to_van_chieu`'s missing `Thanh Sương`, `thoi_khinh_hong`'s missing `Water Begets Wood`). That turns every NPC encounter into a PoE league-starter idea generator!

---

## 3. What the Game Should IMPROVE

1. **Hook Up Every Unfed Conversion & Persistence Keystone Across the Roster:**
   - `mac_quy_khu` takes `9013 -> 9016 -> 9002` with zero Water/Wood buff generators; `thoi_khinh_hong` takes `9002` Ageless Pine without `9013` Water Begets Wood; `uy_thuong_dien` takes `9013` + 2 dead Water-buff notables with zero Water buffs; `ho_tung_nguyet` misses `9013` to revive her dead Wood-buff canon mod.
   - Fixing these single-node connections immediately creates awe-inspiring "aha!" engines without inventing new content.

2. **Decouple Non-Combat Life-Skill Nodes from Combat Đạo Đồ Budgets:**
   - Right now, lore-faithful alchemists, merchants, and spirit farmers get brutally punished in combat because their Đạo Đồ slots are eaten by `refining_success`, `co_duyen_pct`, `alchemy_success`, `herb_growth_pct`, and `cultivation_speed_pct` (`phan_vat_hoa` 5/7 nodes -> 38% Elo; `dong_hong_lo` 5/6 nodes; `ninh_truc_thuc` farming keystone; `diem_tu_to` 3/6 pill nodes; `ve_tinh_han` `Sun That Never Sets` -> 2.5% Elo).
   - Either move life-skill progression onto an orthogonal **Craft/Dao-Life Wheel** OR give every crafting/farming Keystone & Notable a real combat rider (e.g., *Spirit Garden* boosts Wood regen + Seed generation; *Alchemist's Heart* auto-triggers a free combat elixir pulse; *Sun That Never Sets* grants Light penetration scaling with `dao_tam`).

3. **Enforce Strict Gear Stat Budgets & Give Flagship Heroines Real Enablers:**
   - `tu_nhat_minh`'s 18-mod G4 sword (`+120% artifact_attack_pct`, `+36% atk`, `+28% light/am`, `+55% crit dmg`, `+20% leech`, `+35% healing`, etc.) lets a 4-keystone anti-synergy soup hit 100% Nguyên Anh Elo. In PoE, chase uniques have **1–2 signature build-enabling lines + 2–3 modest stats**, never 18 endgame affixes on one item — stat bloat destroys theorycrafting because raw numbers overpower synergy.
   - Conversely, 6 of 7 flagship heroines (`ve_tinh_han`, `to_cam_loan`, `tham_chieu_anh`, `lang_hong_tieu`, `tieu_lac_anh`, `trieu_xich_ha`) have **zero Named Artifacts and zero Sets**, while `ta_thanh_loan` (`7.5`, 2/2 *Bird Mother* set at Trúc Cơ) proves how much fun a heroine becomes the instant she gets a bespoke 2pc build-enabler!

4. **Clean Up `[buff]` vs `[debuff]` Tag Splits & Unreachable Item/Set Triggers:**
   - Multiple builds accidentally roll `stack_effect_pct['tho'|'moc'|'kim', 'buff']` when their entire kit applies *debuffs* (`tram_tich_duong`, `ve_van_co`, `phan_vat_hoa`, `chau_phi_van`, `to_van_chieu`, `ho_tung_nguyet`, `nhiep_co_tan`). Standardize or lint item/canon `buff` vs `debuff` scopes against actual art outputs, and fix missing set triggers (`luc_thanh_sam`, `ninh_truc_thuc`, `doan_ngoc_hanh`).

---

## 4. What the Game Should REWORK

1. **Rework `Ten Thousand Swords Return` (`4677`) — End `only_tag` Hard-Deletion:**
   - Hard-stripping non-sword arts is the #1 build-bricker in the game (`to_duong_chi` loses 8/12 arts including her entire T3 Main canon; `co_da_lan` loses 6/11; `thang_vo_ta` loses 3/9 including his own sect's `brush-the-sleeve`). Worse, its upside (`+8 L5 per sword artifact carried, cap +32`) caps out at a pathetic **+8 L5** on standard 1-weapon + 1-armour + 1-trinket builds (even hurting `han_tu_nguu` who stripped 0 arts!).
   - **PoE Rework:** Change the downside from hard deletion to a soft PoE commitment (`non-sword damaging arts deal 50% less damage` — letting utility/movement/ward arts stay legal!) and change the scaling from *carried sword artifacts* to **`+6 L5 per sword-tagged art slotted (or per active flying sword), cap +30`**. Now the Keystone rewards actual sword-deck commitment instead of bricking canons or demanding 4 equipped weapons!

2. **Make Keystones Pure Rule-Benders (Trim Free Stat Padding & Fix Trap Tradeoffs):**
   - Currently, Keystones carry huge generic stat lines (`+50% khi_huyet_pct`, `+83.3% crit_damage_pct`, `+750 resist_pct`), which tempts builds like `tu_nhat_minh` (7 keystones) and `mac_quy_khu` (6 keystones) to grab Keystones as stat sticks while completely ignoring their rules and downsides.
   - **PoE Rework:** Shift Keystones toward **low/zero generic stats + high-impact rule changes**, and fix the four clunkiest Keystones:
     - **`Called Blow` (`4678`):** Instead of hard-capping crit at `0.35` (which wastes crit gear on `han_tu_nguu` and `co_da_lan`), convert excess crit above `0.35` into bonus crit damage or faster deterministic meter gain.
     - **`Immovable Mountain` (`3838`):** Broaden `attack_pct ['slow']` to `['heavy']` or `['tho']` (or tag slow heavy Earth arts `slow`) so Earth juggernauts (`on_trong_luong`, `tram_tich_duong`) don't carry a permanently dead Keystone stat.
     - **`Open Sky` (`3726`):** Either boost the empty-slot payoff dramatically (e.g., `+30% ward & +20% attack per empty slot` — true PoE *Facebreaker / Hollow Palm* empty-slot archetype!) and prohibit NPCs with 3/3 full gear from slotting it, or rework it completely.
     - **`Still Water` (`5508`):** Allow excess passive linh lực regen at 100% qi to overflow cleanly into healing (not just discrete `qi_restore` bursts), or soften `-50% external healing` to `-25%` so Water-healing canons (`doan_thuong_hai`, `diep_to_quyen`) don't self-cripple.

3. **Rework Stack-Spender vs. Stack-Persistence Conflict (Snapshot Before Spend / Partial Spend):**
   - Right now, consuming stacks actively sabotages `Frost Seal` (`>=10 Ice stacks never expire` broken by `shatter-palm` / `heart-in-the-jade-vessel`), `Ten Thousand Poisons` (eaten by `gather-more` / `blight-canker`), and `do_tinh_ha`'s 3pc Harness (which consumes Earth stacks *before* `the-seventh-star-falls` reads `the-pivot-does-not-turn`'s `+4%/Earth stack` multiplier!).
   - **PoE Rework:** Standardize a clean engine rule: **all stack-spending payoffs calculate damage multipliers BEFORE consuming stacks** (snapshot order), and give persistence Keystones (`Frost Seal`, `Ten Thousand Poisons`, `Fire Feeds Fire`) a protected floor (e.g., *"spenders cannot reduce stacks below 10 / half"*), just like `phan_vat_hoa`'s brilliant *Going Once, Going Twice* keeping 1/3 of spent Metal stacks.

---

## 5. Top 5 Highest-ROI Fixes (Ranked by Theorycraft Excitement & Mimicability)

1. **Rework `Ten Thousand Swords Return` (`4677`) + Build the Semantic Anti-Synergy Linter:** Instantly un-bricks `to_duong_chi`, `co_da_lan`, and `thang_vo_ta`, unlocks `han_tu_nguu`'s true ceiling, and stops future dead Keystones (`Open Sky` 3/3, unfed `Ageless Pine`/`Water Begets Wood`, unproccable `Heaven's Eye`, `Keen Edge` deleting +45 block) from ever shipping silently.
2. **Rebuild the 4 Bricked Heroine/Trap Kits (`lang_hong_tieu`, `tieu_lac_anh`, `ve_tinh_han`, `ngu_tran_bac`) & Give Flagship Heroines Signature 2pc Sets:** Players naturally gravitate toward heroines to learn and copy builds; turning `ve_tinh_han` (2.5% Elo) and `lang_hong_tieu` (31% coherence) into genuine Fire-Sword / Starlight-Sword PoE engines with 2pc sets (like `ta_thanh_loan`'s *Bird Mother*) is massive player-facing ROI.
3. **Decouple Life-Skill Tree Nodes from Combat Budgets (or Add Dual Combat Riders):** Immediately rescues brilliant gear engines like `phan_vat_hoa` (38% -> 75%+ Elo), `dong_hong_lo`, `ninh_truc_thuc`, and `diem_tu_to`, letting players play crafters/alchemists/farmers without gimping their combat build.
4. **Add "Snapshot-Before-Spend" & Stack-Persistence Floors + Fix Orphaned Set/Buff Scopes:** Fixes `do_tinh_ha`'s Harness anti-synergy, rescues `tram_tich_duong` (70% -> 90%+ coherence -> instant 8.5+ star!), activates `luc_thanh_sam`'s and `ninh_truc_thuc`'s 3pc sets, and fixes `thoi_khinh_hong`/`ho_tung_nguyet`/`uy_thuong_dien`'s single-node Keystone gaps.
5. **Reign In Stat-Stick G4 Outliers (`tu_nhat_minh`) & Expand Tag-Bridge Uniques + Reserve Auras:** Keeping chase uniques focused on **rule-bending enablers** (*Phantom Dodge*, *Gale-Edge Sword Heart*, *The Censer Remembers*, *Going Once, Going Twice*) rather than 18-line stat dumps preserves the exact Path of Exile magic that makes *Ten Thousand Daos* special.
