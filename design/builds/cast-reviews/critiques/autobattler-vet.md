# Auto-Battler Meta & Execution Critique — *Ten Thousand Daos* (Pilot 50 Playtest)

- **Reviewer:** `@autobattler-vet` (Auto-Battler / TFT / Backpack Battles Meta Veteran)
- **Scope:** Full ground-truth audit of all 50 Pilot Cast builds (`batch_01` + `batch_02`), simulated Elo outcomes, keystone `closes` interactions, stance/field rules, trigger chains, and BL10 Combat Formation Diagram readiness.
- **Overall Enjoyment & System Verdict:** **`8.0 / 10`** — *Deep, genuinely exciting Backpack-Battles-meets-Xianxia buildcraft with elite ceiling, currently bottlenecked by naive default auto-AI, missing BL10 Formation Diagrams, and silent self-bricking traps.*

---

## 1. Overall Enjoyment & Impression of the Combat/Build System (`8.0 / 10`)

As an auto-battler veteran, *Ten Thousand Daos* hits the exact dopamine loop that makes *Backpack Battles*, *TFT*, and *Mechabellum* addictive: **building an engine out of interlocking triggers, watching it spin up over a 30–60s duel, and seeing clever mechanical synergies beat raw stats.**

### What Truly Sings
- **Zero-micro feedback engines feel incredible when they click.** Watching `mac_quy_khu`'s *Before the Sects* seed dual Ice+Fire stacks into *All Rivers Return to the Abyss* while *Vase of the Abyss* stops time for 2 seconds; seeing `ung_hac_minh`'s *Phantom Dodge* turn basic attacks into deterministic evade counters alongside crane king Thanh Điền; watching `nhiep_co_tan`'s *Strangling Vines* auto-Slow foes every 5 Wood stacks to unlock *Hundred Echo Palm*'s peak tiers; or seeing `ta_thanh_loan`'s 3 spirit birds flood *All Birds Bow* feathers into *Shed Feathers Burn* — **these are legitimately S-tier auto-battler fantasies.**
- **Multi-layered trigger diversity is unusually rich.** Split multihit crits (`sleet-volley`, `thorn-rain`, `needle-rain`), delayed payout banks (`The Ash Seat`, `Vô Định Tally`, `The Dusk Field`), deterministic crit meters (`Called Blow`), reserve auras (`Still Reflection`, `Sun-Moon Eclipse Halo`), and clock-stops (`Bell of the Frozen Bolt`, `The Miasma Watch`, `Rime Lotus`) give the game real tactical identity beyond generic stat sticks.
- **The hidden BL10 goldmine (`cast_builds.diagram`):** Almost every underperforming "clever" build in the Pilot 50 (`tham_bac_than`, `phan_vat_hoa`, `do_tinh_ha`, `chau_phi_van`, `co_da_lan`, `to_cam_loan`) is actually a *brilliant* engine trapped inside dumb cooldown-spam AI. Giving players (and NPCs) expressive Combat Formation Diagrams will be a massive "aha!" multiplier for the entire game.

### What Currently Breaks Enjoyment & Readability
- **Naive auto-AI punishes clever combos and rewards passive bricks.** Across the 50 builds, passive sustain/block/retaliation walls (`luc_thanh_sam` at `1.821x` Kết Đan median, `on_trong_luong` at `1.479x` median, `tram_tich_duong` at `80%` Nguyên Anh despite 70% coherence) wildly outperform high-concept combo builds (`tham_bac_than` 45%, `phan_vat_hoa` 37.5%, `do_tinh_ha` 50%, `chau_phi_van` 50%) — not because the combos lack power, but because default cooldown-spam AI constantly breaks Composed waits, prematurely wipes permanent stacks, and overwrites stances.
- **Silent self-bricking is brutal and opaque.** Nothing feels worse in an auto-battler than slotting an exciting Keystone or artifact and watching your win rate collapse for a hidden reason: `Ten Thousand Swords Return` deleting 3–8 arts (`thang_vo_ta`, `co_da_lan`, `to_duong_chi`), `Open Sky` subtracting `-30%` artifact power when 3 slots are full (`tu_nhat_minh`, `tham_trung_binh`), `Earth Vein Tap` setting linh lực regen to `0` while no formation stands (`ngu_tran_bac`, `tham_trung_binh`), or `the-flowering` permanently silencing all 6 of `ninh_truc_thuc`'s Wood arts mid-fight.
- **Combat clarity risk:** With 6–12 active arts, 15+ counters (e.g., `five-colour-plumage` tracking 15 internal flags!), stacked wards, and hidden keystone downsides, a 45-second real-time duel will look like opaque fireworks unless the UI surfaces *which trigger fired* and *which condition failed*.

---

## 2. What the Game Should ADD

1. **Five Core Combat Formation Diagram Primitives (for Players & BL10 NPCs):**
   To make Formation Diagrams genuinely transformative rather than cosmetic stat links, ship these exact programmable nodes:
   - **Threshold Gate (`IF stack/hp/qi >= X`):** Prevents spenders (`Furnace Heart`, `Shatter Palm`, `Hammer Price`, `Gather More`, `Last Light`, `The Flowering`) from firing early and wrecking stack floors or set triggers.
   - **Composed Hold Window (`HOLD damaging arts for Ns while summons/fields run`):** Essential for *Army-Breaker Spear*, *The Seventh Star Falls*, *Return to the Scabbard*, *Fixed Pole*, and *The Sea Answers* (`do_tinh_ha`, `ngu_tran_bac`, `co_da_lan`, `thang_vo_ta`, `dam_tung_lai`).
   - **Cycle / Echo Router (`ROUTE Nth cast / guaranteed crit / replay to Art X`):** Lets players deliberately aim *Backwash Seal* (3rd Water), *Ninth Bend* (9th Water), *Drumbeat* (4th crit), *Notched Iron Answers* / *Read the Water* (guaranteed crit), *Second Spring* (3rd Spring), and *Echo of the Dodge* onto high-impact finishers instead of 0-damage stances.
   - **Clock / Phase Scheduler (`AT t=0s / 5.5s / 10.5s` or `AFTER t >= 12s`):** Makes *The Twelve Hours* Armillary (`tham_bac_than`, `ve_van_co`), *Paper Laid at Dawn* (`chau_phi_van`), and *Pulse-0 Earth Vein Tap* openers execute deterministically.
   - **Stance Lock / Priority Rule (`KEEP Stance A; suppress Stance B unless HP <= X%`):** Stops toggle stances (`Deep Winter`, `Mountain`, `Brazier`, `Rooted`) from flipping off right before payoffs.

2. **Pre-Fight "Build Lint" Warnings & Post-Fight Auto-Battler Telemetry:**
   - **Loadout Red/Amber Badges:** Immediately flag in the UI whenever a player equips a Keystone that strips slotted arts (`only_tag`), zeroes a stat they invested in (`Layered Earth` vs `read-the-water`; `Keen Edge` vs `+45` block; `Immovable Mountain` vs `art_speed`), activates with zero valid targets (`Open Sky` with 0 empty slots; `Heaven's Eye` with 0 Exposed arts), or leaves scoped mods dead (`lang_hong_tieu` 9 dead Fire mods).
   - **Post-Fight Execution Diagnostics (Backpack Battles / TFT style):** Show a crisp 5-line execution breakdown after every duel: *(a)* DPS & Healing by art/summon/set, *(b)* Uptime % on Stances/Fields/Composed, *(c)* **Missed Trigger Report** (e.g., *"Hammer Price fired 3x at <10 Metal stacks — Sold triggered 0/3"*, *"Phoenix Sings reset Remnant Score 4x"*), and *(d)* Qi-starvation seconds (especially for `Earth Vein Tap` / `Rising Tide`).

3. **Late-Fight Overtime / "Tribulation Pressure" Escalation (Anti-Stall Valve):**
   - Starting around `t = 40s`, ramp a symmetric battlefield pressure modifier (e.g., gradually increasing healing reduction and block/ward pierce) so pure regen/block stat-walls (`luc_thanh_sam`, `on_trong_luong`, `thoi_khinh_hong`, `gia_hoi_xuan`) cannot infinitely stalemate or grind out every damage archetype without closing the fight.

4. **Wider Reserve Art & Reactive Cast-Ward Variety Across All Elements:**
   - Across 50 elite builds, only **4** equip a Reserve Art (`mac_quy_khu`, `tu_nhat_minh`, `manh_da_vu`, `co_da_lan`) and only **6** equip a Named Ward! Reserve Arts (trading max linh lực for permanent tempo/utility) and Reactive Wards are two of the cleanest auto-battler levers in the engine — add bespoke Reserve Arts/Wards across Wood, Fire, Earth, Ice, and Companion gear (and let `du_tinh_luu`'s `+10% reserve_eff_pct` notables actually shine!).

---

## 3. What the Game Should IMPROVE

1. **Default Spender & Execute AI Smarters (Even Without a Custom Diagram):**
   Even at BL1–BL9 before custom diagrams, default auto-AI should follow basic common-sense guardrails:
   - Never fire an all-stack consumer (`Gather More`, `Shatter Palm`, `Heart in the Jade Vessel`, `Last Light`, `Steam from the Jacket`) if doing so drops an active permanent-stack keystone below its floor (`Frost Seal` 10 Ice, `Abyss` 6 Ice/6 Fire) unless it kills the foe or heals below 40% HP.
   - Never fire `Hammer Price` below 10 Metal stacks when `Seal of the Land's Riches` is equipped and `assay-the-ore` is <2s from ready.
   - Never fire self-locking ultimates like `the-flowering` (`ninh_truc_thuc`) at 65% HP when 100% of remaining arts are Wood! Gate self-seal ultimates strictly to lethal execute (`foe_hp <= 25%`) or near-death panic (`self_hp <= 25%`).
   - Never fire a non-score `song` art (`phoenix-sings-high-ridge`) mid-way through `remnant-next-movement` movements 2–7 (`to_cam_loan`).

2. **Standardize Stance & Field Coexistence:**
   Some arts are brilliantly coded to coexist (`bark-closes` merging into `rooted-bark` on `luc_thanh_sam`; `sit-against-the-door` and `eighth-month-snow` preserving `deep-winter-form` on `thai_le_tuyet`; `open-the-sluice` preserving `rooted-form` on `uy_thuong_dien`; `the-pivot-does-not-turn` sitting beside `mountain-stance`). Meanwhile others needlessly collide (`brazier-form` vs `flurry-stance`, `mountain-stance` vs `mountain-root-stance`, `sunset-cloud` vs `one-colour`, `deep-lake-stance` vs `wash-the-feet`, `rooted-form` vs `rain-through-the-needles`, `marching-dirge` vs `catch-the-morning-cloud`). **Separate "Body/Form Stance" and "Battlefield Field" into two clean, non-colliding slots engine-wide.**

3. **Audit & Fix Unreachable/Self-Breaking Art & Set Conditions Across the Cast:**
   - `dong_hong_lo`: `The Pot Is Finished` (8s posture) spawns 6s Water/Fire buffs with no Water-buff refresher, causing guaranteed self-damage at second 6. Extend its own buffs to 8s or refresh on Fire/Water cast.
   - `doan_ngoc_hanh`: `Seven-Star Array Flag` needs 7 formation casts when his only formation art is a once-raised stance (`the-pivot-does-not-turn`). Count pulse ticks of active formations or lower threshold / add a repeatable formation art.
   - `diep_to_quyen`: `Cloud in the Pool` echoes "damaging arts" on a 7-art kit with ZERO `c_art > 0` arts. Let it echo *any* art or give her a direct Water brush-strike.
   - `luc_thanh_sam` / `ninh_truc_thuc` / `hinh_trong_son`: Fix 3pc set triggers referencing arts the NPC doesn't even own (`Mountain Cleave`, Fire art, `Anchor Drop`).
   - `han_tu_nguu` / `do_tinh_ha` / `co_da_lan` / `to_duong_chi`: Check `Called Blow`'s 35% crit cap — right now it silently punishes high-crit sword builds instead of rewarding them.

4. **Guarantee Pulse-0 Formation Priority for `Earth Vein Tap` Builds:**
   Any build running `Earth Vein Tap` (`quan_hoai_son`, `khuat_dinh_cuong`, `doan_ngoc_hanh`, `tham_trung_binh`, `ngu_tran_bac`) should automatically prioritize its lowest-cost formation art on pulse 0 (or carry a 3s grace regen window at fight start) so auto-AI never opens with three 8%-qi Deep Vein arts at `0` qi regen.

---

## 4. What the Game Should REWORK

1. **Rework `only_tag` Hard-Stripping Keystones (`Ten Thousand Swords Return`):**
   Hard-stripping non-matching arts (`to_duong_chi`: 8/12 stripped; `co_da_lan`: 6/11 stripped; `thang_vo_ta`: 3/9 stripped) is a catastrophic trap for both NPCs and players experimenting with multi-technique hybrids — especially when the upside scales per *sword artifact carried* (+8 per sword, cap +32), meaning a 1-sword character loses half their kit and `-30%` ward strength for a measly `+8 L5`!
   - **Proposed Rework:** Replace hard art-stripping with a clean soft constraint: *"Sword arts gain +4 L5 per slotted sword art (cap +28); non-sword damaging arts deal 50% less damage (utility/ward/movement/stance arts still function normally)."* Now pure-sword builds still win big, while hybrids and sect-flavor movement/defensive arts (`Brush the Sleeve`, `The Pivot Does Not Turn`) don't vanish into thin air.

2. **Rework "Don't Cast for Ns" Composed Mechanics for Real-Time Auto-Combat:**
   Mechanics requiring 3–10 seconds of firing zero damaging arts (`The Seventh Star Falls`, `Return to the Scabbard`, `The Sea Answers`, `Fixed Pole`) are fundamentally at war with default auto-battler cooldown AI, turning flagship builds (`do_tinh_ha`, `ngu_tran_bac`, `co_da_lan`, `thang_vo_ta`) into 15%–50% Elo traps.
   - **Proposed Rework:** Give wait-scaling arts an **intrinsic charging state** ("While this art is off cooldown and holding, your other damaging arts wait up to X s until Momentum/Scabbard reaches target") OR tie them directly to a first-class Formation Diagram `Hold` node that comes pre-authored on every Composed-wait character.

3. **Separate Out-of-Combat Lifestyle/Crafting Keystones from Combat Keystone Slots:**
   In an auto-battler, forcing `ninh_truc_thuc` (`Spirit Garden`), `dong_hong_lo` (`Alchemist's Heart`), and `ve_tinh_han` (`Sun That Never Sets` — with a combat `-30%` heart-demon resistance penalty!) to spend combat Đạo Đồ keystone slots on non-combat farming/cultivation stats creates lopsided duels where martial specialists get massive combat multipliers while scholars/alchemists fight down a keystone.
   - **Proposed Rework:** Either give every lifestyle keystone a real secondary combat hook (e.g., *Spirit Garden* boosts Wood/Seed procs; *Alchemist's Heart* brews a free auto-tonic every 15s; *Sun That Never Sets* adds Light crit/anti-blind) OR move pure world-economy keystones to a non-combat Career/Craft track.

4. **Rebalance Passive Sustain/Block Bricks vs. Active Combo Engines:**
   Right now, `luc_thanh_sam` (64.5k Elo at Kết Đan!), `on_trong_luong` (52.3k Elo at Kết Đan), and `tram_tich_duong` (63.9k Elo at Nguyên Anh) prove that stacking unconditional regen/block/qi-drain with zero micro dominates the current 60s combat sandbox. Pairing **Overtime Tribulation Pressure (40s+)** with **smarter spender/diagram execution for combo kits** will keep tank archetypes strong without letting 6-art passive walls out-Elo higher-realm sect leaders.

---

## 5. Top 5 Highest-ROI Fixes (Ranked by Player Enjoyment & Auto-Combat Depth)

| Rank | Fix | Why It Has the Highest ROI |
|---:|---|---|
| **1** | **Ship the 5 Formation Diagram Primitives & Author BL10 Diagrams for the Cast** | Instantly transforms 15+ underperforming combo/array/wait builds (`tham_bac_than`, `phan_vat_hoa`, `do_tinh_ha`, `chau_phi_van`, `co_da_lan`, `ngu_tran_bac`, `to_cam_loan`) from frustrated AI whiffs into exhilarating tactical machines — and gives players the deepest build-crafting playground in the genre. |
| **2** | **Rework `Ten Thousand Swords Return` (`only_tag`) & Add Pre-Fight Build Lint Warnings** | Eliminates the #1 worst feel-bad brick in the game (`to_duong_chi`, `co_da_lan`, `thang_vo_ta`) and catches dead keystones (`Open Sky` with 3 items, `Heaven's Eye` with 0 Exposed, `lang_hong_tieu` 9 dead Fire mods) before a player ever enters a fight. |
| **3** | **Split Form-Stance vs. Battlefield-Field Slots & Fix Spender AI Guardrails** | Eliminates silent stance overwrites (`Brazier`/`Flurry`, `Mountain`/`Mountain Root`, `Sunset Cloud`/`One Colour`) and stops naive AI from wiping `Frost Seal` / `Ten Thousand Poisons` stacks or locking all 6 arts with `the-flowering`. |
| **4** | **Add Post-Fight Auto-Battler Execution Telemetry ("Missed Triggers" + Uptime + DPS)** | Turns opaque 45s particle clashes into readable, learnable puzzles where players immediately see *why* they won or lost and get hooked tuning their Formation Diagram for the rematch. |
| **5** | **Add 40s+ Overtime Escalation & Rebuild Broken Heroine/Trap Kits (`ve_tinh_han`, `lang_hong_tieu`, `tieu_lac_anh`)** | Curbs passive Kết Đan sustain/block curve-breakers (`luc_thanh_sam`, `on_trong_luong`) while ensuring marquee heroines actually function in real-time combat instead of crashing to 2.5%–35% realm Elo. |
