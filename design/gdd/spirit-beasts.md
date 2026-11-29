# Spirit Beasts & Spirit Insects (Linh Thú & Linh Trùng / Ngự Thú)

> **Status**: Designed (ready for independent `/design-review` or holistic `/review-all-gdds` pass)
> **Creative Director Review (CD-GDD-ALIGN)**: APPROVED 2026-11-29 (checked against `game-concept.md` Pillars 1–5, MDA aesthetics, and standalone `## Player Fantasy`)
> **Author**: user + agents (economy-designer, systems-designer, game-designer)
> **Last Updated**: 2026-11-29
> **Last Verified**: 2026-11-29
> **Implements Pillar**: Pillar 3 (Power Is Built, Not Given), Pillar 1 (Your Dao, Your Name), Pillar 4 (Every Season Counts), Pillar 2 (Every Number Is Bounded and Visible), Pillar 5 (A World That Remembers)

## Summary

Spirit Beasts (*linh thú*) and Spirit Insects (*linh trùng*, mastery Beast Taming [*Ngự Thú*], skill key `ngu_thu`) form a dual-engine companion system: individual named Spirit Beasts stored in `WorldDB` (`people` records with `is_beast: true`, preserving all 21 authored beasts) that grow across seasons, advance realms via Demon Beast Core (*Yêu Đan*) investment, grant passive mount travel speed, and support one lifelong Blood-Soul Contract (*Huyết Khế*) Natal Spirit Beast; alongside bred Spirit Insect Colonies (*trùng đàn*) across eight original species that multiply from elemental material diets, evolve through 80%-cull Devouring Evolution (*Thôn Phệ Tiến Hóa*), and deploy into combat under a Divine Sense (*thần thức*) Swarm Control Budget. Both engines compile cleanly into Combat's 1-vs-1 pool-less companion path (`c_comp <= 1.0`, dual-engine GDScript/Python parity), book all stone feeding and evolution sinks through Regional Economy's conserved `burn_craft` ledger, repurpose `companion_health_pct` as Companion Vitality/Endurance mitigating post-fight beast injury and swarm attrition, add the Cave Abode `beast_pen` home work, and finalize Đạo Đồ Capabilities `#16`/`#17` plus all Modifier System (`#40`) companion/taming keys.

> **Quick reference** — Layer: `Feature` · Priority: `Alpha` · Key deps: `World Database (#3), Time & Turn (#4), Save/Load (#5), Character Stats (#7), Đạo Đồ (#10), Codex & Karmic Carryover (#12), Combat (#21, #21a, #21b), Modifier System (#40), Effects System (#41), NPC Traits (#42), Regional Economy & Trade (#43), Power Rankings (#44), Trade Goods (#45), Cave Abode (#47), Provinces (#48), Market (#20, provisional), Event Engine (#23), World Generation (#27), Living World Tick (#28)`

## Overview

Spirit Beasts (*linh thú*) and Spirit Insects (*linh trùng*, mastery Beast Taming [*Ngự Thú*], skill key `ngu_thu`) form a dual-engine companion system that turns seasons, Soul Strength (*thần hồn*), Wood (*Mộc*) life-nourishing affinity, regional raw materials, and spirit stones (*linh thạch*) into build-shaping combat and utility assets:

- **Spirit Beasts (*Linh Thú*):** individual named world entities stored in `WorldDB` (`people` records with `is_beast: true`, preserving all 21 authored beasts in `world_history.json`). Tamed from defeated wild encounters or hatched from rare eggs, owned beasts travel with their master, cultivate across seasons when fed, advance realms through invested breakthroughs, carry species tags (`bird`, `crane`, `wolf`, `horse`, `mount`, etc.) that trigger authored `Effects` and mount travel bonuses, and allow **one** lifelong **Blood-Soul Contract (*Huyết Khế*)** Natal Spirit Beast (*Bản Mệnh Linh Thú*).
- **Spirit Insects (*Linh Trùng*):** bred swarm colonies (*trùng đàn*) stored as lightweight colony records on the owner rather than individual `WorldDB` people. Cultivated from broods across eight species with distinct elemental diets (ores, herbs, beast parts, spirit-spring materials), colonies multiply in count (`N`) over seasons, advance realm tiers (`0..4`) through **Devouring Evolution (*Thôn Phệ Tiến Hóa*)** by culling the weak to forge stronger survivors, and deploy into fights under a **Swarm Control Budget** derived from Divine Sense (*thần thức*) and Beast Taming mastery.

Both engines compile deterministically into Combat's 1-vs-1 pool-less companion path (`FighterProfile.companions`, `ADR-0001`, `ADR-0003`), route player feeding and evolution stone costs cleanly through Regional Economy's conserved `burn_craft` sink, repurpose `companion_health_pct` into Companion Vitality/Endurance (reducing post-fight injury/attrition and accelerating growth/loyalty without adding companion HP pools), and finalize the remaining Pending companion/taming keys in the Modifier System (`#40`).

## Player Fantasy

You are a Beast-Sovereign and Swarm-Master whose power grows in living flesh and chittering wings beside you, not in flat stat bonuses. After twenty seasons of feeding spirit ores into your Cave Abode's Beast Pen & Insect Garden (*Linh Thú Viên*) and guiding a hand-reared spirit crane through its Core Formation breakthrough, you step into a cross-realm duel: your bonded crane's strikes feed Wind stacks directly into your own arts while a devour-evolved Tier-3 insect cloud shreds the elder's ward before their slow finisher lands (Pillar 3, *"Power emerges from what the player constructs inside the system — spiritual root, cultivation techniques, crafts and assets — never from picking bigger numbers"*). Every tame probability, Divine Sense control load, seasonal feed bill, and swarm evolution trade-off is printed before you commit (Pillar 2), and every decade invested in a lifelong Blood-Soul companion or a carefully culled colony makes your lifespan's timeline felt in battle (Pillar 1, Pillar 4, Pillar 5).

## Detailed Design

### Core Rules

1. **Scope.** This GDD owns both halves of Beast Taming (*Ngự Thú*, skill key `ngu_thu`, mastery ranks `0–9`):
   - **Spirit Beasts (*Linh Thú*):** wild-encounter taming (`try_tame`), egg hatching (`hatch_beast`), beast slot capacity, seasonal feeding and loyalty, passive seasonal cultivation and active 1-season **Beast Advancement (*Thú Đột Phá*)**, **Blood-Soul Contract (*Huyết Khế*)** Natal Spirit Beasts (*Bản Mệnh Linh Thú*), mount travel bonuses (`mount` tag), post-fight Beast Injury and healing (`tend_beast`), release, and `WorldDB` lifecycle integration (preserving all 21 authored beasts in `world_history.json`).
   - **Spirit Insects (*Linh Trùng*):** the 8-species colony catalogue (`creatures_linh_trung.json`), brood hatching (`hatch_insect`), colony slots, seasonal colony feeding/breeding/maintenance/dormancy modes, **Devouring Evolution (*Thôn Phệ Tiến Hóa*)** and **Swarm Sovereign (*Trùng Vương*)** awakening, **Swarm Control Budget (`B_swarm`)** and per-fight deployment (`N_deploy`), species on-hit combat payloads, and post-fight Swarm Attrition.
   - **Shared infrastructure & contract closures:** the Cave Abode layer-1 home work **Spirit Beast Pen & Insect Garden (`beast_pen`, *Linh Thú Viên*)**, the `craft:beasts` trait edge (`beast_tamer`, `beast_bonded`, `wild_raised`), finalization of Đạo Đồ Capabilities `#16` and `#17`, and closure of Modifier System (`#40`) companion/taming keys (`companion_power_pct`, `companion_speed_pct`, `companion_health_pct` [repurposed as Companion Vitality/Endurance], `beast_slots`, `taming_success`, `swarm_control_pct`).
   - **Out of scope:** Combat's 1-vs-1 pool-less timeline, `c_comp_cap`, `companion_share`, and `creature_mult` (`combat.md` Rule 19, 25, Formulas J & L); raw beast trade goods (`yeu_cot`, `yeu_thu_bi`, `yeu_dan`), `beast_lair` site output, and `hunting_lodge` province production (`trade-goods.md`, `provinces.md`); `MoneyLedger` Formula H conservation mechanics (`regional-economy-trade.md`); market shelf rules for eggs/broods (flagged **provisional** pending Market `#20`); and the 21 authored beast narratives/portraits (`world-generation.md` / art pipeline).

2. **Action economy, turn cost, & guards (Time & Turn `#4`, `hud.md`).**
   - **1-season timed actions (Time & Turn Rule 9 Group 3 — require `focus_yield_share >= 0.50`, blocked while a modal event or mercy decision is pending):**
     - `hatch_beast(egg_item_id)` — hatch a Spirit Beast egg into an owned `WorldDB` beast record;
     - `advance_beast(beast_id, material_selection)` — attempt active **Beast Advancement (*Thú Đột Phá*)** to the next major realm;
     - `bind_natal_beast(beast_id)` — forge a **Blood-Soul Contract (*Huyết Khế*)** with an owned Spirit Beast (`loyalty >= 70`);
     - `tend_beast(beast_id)` — treat an Injured Spirit Beast (clears `injured_seasons` immediately) and restore `+15` loyalty;
     - `hatch_insect(brood_item_id)` — establish a new Spirit Insect Colony from an `insect_brood` item;
     - `evolve_swarm(colony_id, material_selection)` — perform **Devouring Evolution (*Thôn Phệ Tiến Hóa*)** to advance a colony from Tier `t` to `t+1`.
   - **0-season management actions (blocked during modal events / mercy under Look-only lock, except in-context Fight Preparation deployment toggles):**
     - Toggle a Spirit Beast's combat deployment (`active` / `benched`), release a Spirit Beast (`release_beast`), switch an Insect Colony's seasonal care mode (`breed` / `maintain` / `dormant`), set a colony's default deployed count (`N_deploy`), or disband a colony (`disband_colony`).
     - **In-context allowed during blocking Fight Preparation (Foreseen / Ambush only):** adjusting which owned Beasts are active and each deployed colony's `N_deploy` within `B_swarm` before the fight starts (never allowed in Blind fights, which use the persistent default loadout).
   - **Event-driven taming (`try_tame`):** triggered immediately after defeating a wild beast in a real encounter (0 extra seasons, resolved inside the encounter flow).
   - **Seasonal tick (`_pass_season` Step 9b):** runs automatically every season for all owned Spirit Beasts (feeding, loyalty, natural injury recovery, cultivation growth, Natal `bond_years`) and all owned Insect Colonies (feeding, breeding growth, dormancy decay, cross-realm hunger backlash).

3. **Stat & spiritual root affinity — Soul Strength (*Thần Hồn*) primary, Wood (*Mộc*) secondary, matching element.**
   - **Soul Strength (*thần hồn*):** primary beast-and-swarm control stat. Drives Beast Slot capacity (Formulas F1), Divine Sense (`than_thuc`) for Swarm Control Budget `B_swarm` (Formulas F1), and wild taming base odds (`+0.4 pp` per point above neutral `50`, matching shipped `creatures_linh_thu.json`, Formulas F2).
   - **Wood (*Mộc*) purity (secondary life-nourishing affinity):** boosts owned Spirit Beast seasonal cultivation growth (`+0.3%` per Wood purity), Spirit Insect seasonal breeding rate (`+0.3%` per Wood purity), and feeds `max(0.0, Moc) × 0.0025` into F4's uncapped asymptotic feed-cost discount curve (`feed_cut_asym = 0.45`).
   - **Matching-element purity:** during active Beast Advancement (`advance_beast`) and Insect Devouring Evolution (`evolve_swarm`), the owner's purity in the beast's/species' primary element (`Elem_match`, reading `max(variant_purity, constituent_base_purities...)` for variant elements per Spiritual Roots `#6`) adds `+0.15 pp` base success odds per purity (Formulas F2).

4. **Facilities — Cave Abode Spirit Beast Pen & Insect Garden (`beast_pen`, *Linh Thú Viên*).**
   - **Layer-1 Cave Abode home work (`#47` rules 3, 7–9, 14):** 1-slot, **upkept** work in `map_works.json` (`cost_lt = 250`, `cost_growth = 2.4`, `upkeep = 4`, `fade_seasons = 4`, `seasons_per_level = 0` [1 season per build/raise via `MapWorks.cost`], `materials_per_level = 1`, `rarity_min = 2`, `material_elements: ["moc"]` OR `resource_kind == "beast"` [accepts Wood materials or beast-class materials like `yeu_dan`], uncapped levels priced by Cave Abode F3's `2×` surcharge above `free_level(g)`). Build, raise, and upkeep follow Approved `cave-abode.md:46` Rule 14 (`MapWorks` direct purse deduction with Earth `tho_cut`, outside `M`, no `burn_abode` entry).
   - **Two-step effective level read (`CaveAbode.eff_level`):** Before reading `beast_pen` level, check (1) `c.home_id != ""` and `c.location_id == c.home_id`, (2) `not entry.get("left", false)`, and (3) `level > 0`; only then call `CaveAbode.eff_level(gd, qi, c.id, "w:beast_pen", level, 0)` (active while `Active`, `Fading` at positive level, or raising during `Building`; `0` when `Dormant`, `Left`, or away from home).
   - **Per-level effects (while at home):** `+12%` beast seasonal cultivation growth, `+12%` insect seasonal breeding rate, `+4` `taming_success` toward Beast Advancement and Devouring Evolution, `+0.03` raw feed-discount share in F4, and **`0` dormancy loss** for Dormant colonies housed at home. Having `pen_eff >= 1` (at home or anywhere while the pen is Active and un-faded) also grants **`+1` Insect Colony slot**.
   - **Capability `#14` (*Portable Cave Abode*):** per `dao-do.md:261`, Capability `#14` applies strictly to Formations and Spirit Fields; `beast_pen` stays fixed to the abode and does **not** travel.
   - **Province / Sect `hunting_lodge` (`#48`):** continues to govern regional beast-lair production and beast-part supply (`yeu_cot`, `yeu_thu_bi`, `yeu_dan`) with no duplicate player-sheet stacking.

5. **Split Capacity & Cross-Realm (`+1` Realm) Bounds.**
   - **Spirit Beast Slots (`beast_slots_total`, Formulas F1):** structural integer limit on owned living Spirit Beasts: `max_beasts_base (1) + floor(eff(than_hon) / 40) + max(0, floor(beast_slots)) + (2 if Cap #16 else 0)`. Taming or hatching is refused when `owned_beasts.size() >= beast_slots_total`.
   - **Spirit Insect Colony Slots (`colony_slots_total`):** structural integer limit on owned distinct colonies: `1 + floor(ngu_thu_level / 3) + (1 if active_beast_pen else 0) + (1 if Cap #16 else 0)`.
   - **Swarm Control Budget (`B_swarm`, Formulas F1):** Divine Sense (`than_thuc`) × Beast Taming mastery × `swarm_control_pct` (plus `+50%` from Cap `#16`) sets the maximum combined **Swarm Control Load (`Σ load_i ≤ B_swarm`)** deployable in a single fight across all deployed colonies. Uncapped by arbitrary ceilings; bounded by Divine Sense, feeding cost, and load scaling.
   - **Cross-Realm (`+1` Realm *Vượt Cấp*) Contract:**
     - Standard Spirit Beasts cannot advance above `owner.realm_index`.
     - **A Natal Spirit Beast (*Bản Mệnh Linh Thú*)** (Rule 7), **a strongest beast under Cap `#17`** (Rule 11), **OR any devour-evolved Spirit Insect Colony** (Rule 8) may reach **`min(4, owner.realm_index + 1)`** (at most **1** major realm above the owner; never `+2`).
     - **Cross-realm penalties & safeguards:**
       - A `+1` realm Spirit Beast incurs **`2.5×` seasonal feed stones** (`cross_realm_feed_mult = 2.5`) and requires `loyalty >= 60` to deploy (`< 60` triggers **Cross-Realm Unrest**: refuses to fight and loses `-5` loyalty/season until fed back above `60` or tended).
       - A `+1` realm Insect Colony incurs **`3.0×` Swarm Control Load** per deployed insect (`cross_realm_load_mult = 3.0`) and **`2.5×` seasonal feed/diet cost**. If the owner's `B_swarm` drops below total configured deployment load before a fight, `FighterCompiler` deterministically trims deployed counts (`N_deploy`) in reverse colony-priority order down to `B_swarm` (never permitting an unpaid overload). If a `+1` realm colony goes unfed in `Feed & Breed` or `Maintain` mode, **Swarm Backlash** immediately culls `15%` of `N` and inflicts `+5` Heart Demon (*tâm ma*) on the owner.

6. **Spirit Beast Lifecycle: Taming, Feeding, Growth, Advancement, & Mount Utility.**
   - **WorldDB Record (`people` table, `is_beast: true`):** Preserves every field of the 21 authored beasts in `world_history.json` (`species`, `root`, `realm`, `stage`, `owner_id`, `loyalty`, `tags`, `combat: {strikes, power_share}`, `bond`) and extends owned records with `{tu_vi: float, is_natal: bool, bond_years: float, injured_seasons: int, advance_insight_pp: float, active_in_combat: bool}`.
   - **Taming & Hatching:** Defeating a wild beast (`is_beast: true`, `owner_id == ""`, `alive: true`) in an encounter rolls `tame_chance` (Formulas F2) if the owner has a free Beast Slot and chooses to tame (opt-in on victory). Beasts already owned by an NPC cannot be tamed mid-encounter unless freed by event/owner death. Rare `beast_egg` items (events, beast lairs, secret domains, provisional market) hatch in 1 season into a Tier-0 (or egg-authored realm `≤ owner.realm_index`) beast at `loyalty = 85`, granting `xp_per_tame` (`60` XP).
   - **Seasonal Feeding & Loyalty (Step 9b):** Each owned living beast consumes `feed_season` spirit stones every season (`feed_lt_by_season = [2, 10, 75, 500, 3750]`, annualized `[8, 40, 300, 2000, 15000]`, scaled by `cross_realm_feed_mult` and F4's `feed_cut`, routed via `MoneyLedger.player_pay(db, c, "", cost, "burn_craft")`).
     - **Fed:** `loyalty = min(100, loyalty + 2)`, beast gains seasonal cultivation `tu_vi_gain` (Formulas F3), `injured_seasons = max(0, injured_seasons - 1)`, owner gains `xp_per_season_fed` (`3.0` XP per fed beast/season).
     - **Unfed:** `loyalty` drops by `max(1, round(8 × V_mit))` (mitigated by `companion_health_pct`, floored at `50` for Natal Beast or `30` for Cap `#16`), `tu_vi_gain = 0`. If `loyalty` reaches `0`, the non-Natal beast breaks bond (`owner_id = ""`, removed from `c.beasts`) and returns to the wilds. A beast with `loyalty < 30` (or `< 60` when `+1` realm) refuses combat deployment.
   - **Active 1-Season Beast Advancement (*Thú Đột Phá*):** Wild beasts never cultivate; owned beasts cultivate through stages of their current realm automatically when fed, stopping at `stage == max_stage[r]`. To break into `target_r = r + 1` (subject to Rule 5's realm gate), the owner runs `advance_beast` (**1 season**): submits Demon Beast Core (`yeu_dan`) / beast-class material value `V_core[target_r]` (`[80, 240, 800, 2800]` for FE / CF / NS / DT) + spirit-stone fuel (`burn_craft`, Formulas F4).
     - **Success (`advance_chance`, Formulas F2):** beast enters `target_r` stage `0`, `advance_insight_pp` resets to `0`, base `power_share` stays canonical (`0.5`, upgraded by Cap `#17`), owner gains `xp_per_advance[target_r]`.
     - **Safe Failure:** materials and fuel are consumed, beast **never dies**, takes `injured_seasons = 2`, and gains `+15 pp` `advance_insight_pp` (capped at `+45 pp`) toward future attempts.
   - **Mount Travel Utility (`mount` tag):** Any living owned beast carrying `"mount"` in `tags` (e.g., authored `han_vu`, `dap_van`, `hong_tong`) and `injured_seasons == 0` grants passive `travel_speed_pct` (`+15 / +25 / +35 / +45 / +55` for beast realms `0..4`) during non-teleport travel (Travel & Map `#25` Formula D). **Non-stacking:** only the single highest active mount bonus applies.

7. **Blood-Soul Contract (*Huyết Khế*) — Natal Spirit Beast (*Bản Mệnh Linh Thú*).**
   - A cultivator may bind at most **1** living owned Spirit Beast (`loyalty >= 70`) as their **Natal Spirit Beast** via `bind_natal_beast` (1 season, `0` stones). Binding a new Natal Beast while one is already bound is refused until the prior bond ends.
   - **Benefits:**
     1. Accumulates `bond_years += 0.25` every season carried alive, granting an **uncapped** `natal_bond_pct = 5 × sqrt(bond_years)` bonus to that beast's `companion_power_pct` and `companion_speed_pct` (mirroring `#16` Artifact Refining's Natal Treasure `5 × sqrt(years)` curve).
     2. Unlocks `+1` realm Beast Advancement eligibility (`min(4, owner.realm_index + 1)`).
     3. Permanently locks the beast's `loyalty` floor at `50` (it never abandons its master from unpaid feed, though `< 60` still triggers Cross-Realm Unrest if `+1` realm).
     4. Preferred target for Đạo Đồ Capability `#17` (*Beast Soul Union*).
   - **Severance Backlash:** Voluntarily releasing a Natal Beast or losing it to death (old age or lethal event) inflicts **`+15` Heart Demon (*tâm ma*)** and removes **`10%` of current cultivation base (*tu vi*)** (bounded at `0`).

8. **Spirit Insect Colonies (*Linh Trùng*): 8 Species, Feeding/Breeding, & Devouring Evolution (*Thôn Phệ Tiến Hóa*).**
   - **Colony Schema (`Character.insect_colonies` array — lightweight records, never `WorldDB` people):** `{id: String, species_id: String, tier: int (0..4), count: int (>= 1), mode: "breed"|"maintain"|"dormant", deploy_count: int (0..count), sovereign: bool, evolve_insight_pp: float, dormant_seasons: int}`.
   - **Non-Marketable Anti-Arbitrage Rule:** Living insect colonies and surplus insects **cannot be sold for spirit stones** (disbanding returns `0` stones and `0` materials). Excess population exists strictly to feed **Devouring Evolution** or replace combat attrition — eliminating exponential breeding money exploits.
   - **Launch Species Catalogue (`creatures_linh_trung.json` — 8 original species, zero novel IP):**

     | `species_id` | Name (English / Hán-Việt) | Primary Element | Diet Materials (`resource_kind` / items) | Combat `dtype` | Species On-Hit Effect Payload (`combat_effects.json`, using `payload_scale` from F5) |
     |---|---|---|---|---|---|
     | `phe_thiet` | Iron-Gnaw Beetle (*Phệ Thiết Giáp Trùng*) | `kim` | Metal ores (`tinh_thiet`, `tu_kim_sa`, `ore`) | `physical` | Shreds foe defence: `burn_qi` small ward drain (`min(0.08, 0.015 × payload_scale)` of foe `Q_max`, no `to_self`) + `max(1, floor(1.0 × payload_scale))` Metal debuff stacks (`for 4 s`) |
     | `han_tam` | Frost-Silk Worm (*Hàn Tằm*) | `thuy` | Water/Ice materials & herbs (`han_ngoc`, `thuy` herbs) | `cold` | Applies `max(1, floor(1.5 × payload_scale))` Cold (`ice`) debuff stacks (`for 4 s`) |
     | `huyet_sat` | Crimson-Leech Gnat (*Huyết Sát Duệ*) | `moc` | Beast parts (`yeu_thu_bi`, `yeu_cot`, `yeu_dan`) | `physical` | Inflicts `Bleed` (`bleed` tick, `dur 4`, `max(1, floor(1.0 × payload_scale))` stacks) + `5%` owner health leech on swarm direct damage |
     | `xich_diem` | Ember-Wing Moth (*Xích Diệm Nga*) | `hoa` | Fire materials & herbs (`xich_dong`, `dia_hoa_tinh`, `hoa` herbs) | `fire` | Applies `max(1, floor(1.5 × payload_scale))` Fire debuff stacks (`for 4 s`); `0.90×` base swarm `cd` |
     | `loi_cham` | Thunder-Needle Hornet (*Lôi Châm Phong*) | `kim` | Lightning/Metal/Wood (`loi_kich_moc`, `tinh_thiet`, `linh_moc_tam`) | `lightning` | Applies `max(1, floor(1.0 × payload_scale))` Lightning debuff stacks (`for 4 s`); fastest base swarm `cd` (`0.80×`) for rapid companion-hit triggers |
     | `thon_linh` | Spirit-Siphon Cicada (*Thôn Linh Thiền*) | `moc` | Spirit herbs & spring water (`linh_moc_tam`, `linh_tuyen_thuy`, herbs) | `force` | Drains `min(0.06, 0.012 × payload_scale)` of foe `Q_max` via `burn_qi` with `to_self = 0.50` (owner mana sustain engine) |
     | `bich_doc` | Venom-Jade Scarab (*Bích Độc Trùng*) | `tho` | Wood/Earth materials & herbs (`linh_moc_tam`, `huyen_hoang_thach`, `moc` herbs) | `chaos` | Inflicts `Poison` (`poison` tick, `dur 5`, `max(1, floor(1.0 × payload_scale))` stacks) bypassing elemental resistances |
     | `u_anh` | Shadow-Veil Moth (*U Ảnh Điệp*) | `thuy` | Darkness/Water/Beast cores (`han_ngoc`, `linh_tuyen_thuy`, `yeu_dan`) | `soul` | Strikes Soul damage + applies `max(1, floor(1.0 × payload_scale))` Darkness (`am`, *Shadow Erosion*) debuff stacks (`for 5 s`) |

   - **Seasonal Colony Modes (Step 9b):**
     - **`breed` (Feed & Breed):** pays seasonal stones (`feed_swarm_season`, `burn_craft`) + species-diet material value `V_diet_season` (automatically consumed from matching inventory/abode stacks in ascending `(rarity, base_value, item_id)` order; if insufficient materials and player enables `stone_substitute`, pays `1.5×` the missing material value in `burn_craft` stones; if still unaffordable, drops to unpaid shock). On payment: `count = count + max(1, floor(count × g_breed))`, `dormant_seasons = 0`, owner gains `xp_per_season_colony` (`3.0` XP).
     - **`maintain`:** pays `0.35 × feed_swarm_season` stones (`burn_craft`), `0` materials. `count` stays unchanged, `dormant_seasons = 0`, deployable in combat.
     - **`dormant` (Hibernation):** pays `0` stones, `0` materials; **cannot be deployed in combat** (`deploy_count` forced to `0` at compile). Increments `dormant_seasons += 1`; if `dormant_seasons > 8` and owner does **not** have an active `beast_pen` at home, `count = max(1, floor(count × 0.95))` per season.
   - **Devouring Evolution (*Thôn Phệ Tiến Hóa*, `evolve_swarm`, 1 season):**
     - **Gates:** `colony.tier < min(4, owner.realm_index + 1)`, `colony.count >= evolve_min_count[tier]` (`[100, 250, 600, 1500]` for `T0→T1..T3→T4`), plus species-diet structural materials `V_evolve[target_tier]` (`[100, 320, 1100, 3800]`) and stone fuel (`burn_craft`, Formulas F5).
     - **Success (`evolve_chance`, Formulas F2):** culls **`80%`** of the swarm so survivors absorb the essence: `count_new = max(10, floor(count × 0.20))`, `tier += 1`, `evolve_insight_pp = 0`, `deploy_count = min(deploy_count, count_new)`, owner gains `xp_per_evolve[target_tier]`. If `not colony.sovereign`, rolls **Swarm Sovereign (*Trùng Vương*)** awakening (`p_sovereign = clamp(0.10 + 0.05 × target_tier + eff(khi_van) × 0.001, 0.05, 0.50)`): permanently sets `sovereign = true` (`+15%` swarm combat strike & payload potency, `-15%` Swarm Control Load).
     - **Failure:** culls `40%` of the swarm (`count_new = max(1, floor(count × 0.60))`), consumes materials and fuel, `tier` unchanged, adds `+10 pp` `evolve_insight_pp` (capped at `+30 pp`).

9. **Combat Compilation & Dual-Engine Parity (`ADR-0001`, `combat.md` Rule 19 & Formulas J/L).**
   - **Strict 1-vs-1 pool-less contract:** Neither Spirit Beasts nor Spirit Insect Swarms have combat HP pools. They compile into `FighterProfile.companions` (`KIND_COMPANION`) with `0` *linh lực* cost and no spatial positions (`no-spatial-fight.md`, `no-environment-conditions.md`).
   - **Spirit Beast compile:** Every owned living beast with `active_in_combat == true` and meeting its loyalty threshold (`loyalty >= 30`, or `>= 60` if `+1` realm) compiles to one `FighterProfile.Companion`:
     - `c_comp` from Combat Formulas J (`min(c_comp_cap, share / (B_p[owner_realm] × stage_mult[owner_stage]))`, `c_comp_cap = 1.0`), where `share` folds in base `power_share` (`0.5`, or `1.0` under Cap `#17`), `companion_power_pct`, Natal `bond_years`, loyalty factor, and injury penalty (Formulas F3).
     - `cd = max(0.5, 1.0 / max(0.01, 1 + (companion_speed_pct + natal_bond_pct) / 100))`.
     - `dtype` from `beast.combat.strikes` via `ELEM_TYPE`; `tags = ["companion", "beast"] + beast.tags`.
   - **Spirit Insect Swarm compile:** Every owned colony with `mode != "dormant"` and `N_deploy >= 1` (after enforcing `Σ load_i <= B_swarm`) compiles to one `FighterProfile.Companion`:
     - `c_comp` bounded by `c_comp_cap = 1.0` (Formulas F5), `cd` compressed smoothly by `N_deploy` and `companion_speed_pct` down to `cooldown_min = 0.5 s`, `dtype` from species table, `tags = ["companion", "insect", "swarm", species_id]`.
     - Attaches its species on-hit `combat_effects.json` record filtered by `kind: "companion", tags: [species_id]`, with stack/payload count parameterized by `S_N` (evaluated once at compile time so both `fight.gd` and `engine.py` execute deterministic static Effect parameters with zero mid-fight formula drift!).
   - **Strike payload sharing (`combat.md` Formulas L):** Any owner Effect with a `[companion]` strike payload continues to apply `companion_share = 0.5` to every compiled Beast and Swarm companion.

10. **Post-Fight Beast Injury & Swarm Attrition (`companion_health_pct` Vitality/Endurance).**
    - Executes **strictly after real fights** (skipped in `RatingService` simulations, friendly spars, and tribulation dry previews).
    - **Clean Victory Immunity:** If the owner **wins** with `ending_hp / H_max >= 0.50`, **0** Spirit Beasts are injured and **0** Spirit Insects are lost.
    - **Triggers:** Triggered on **Narrow Victory (`ending_hp / H_max < 0.50`)**, **Flight/Escape**, or **Defeat (Down)** — using Formulas F6 (`V_mit = 1 / max(0.25, 1 + companion_health_pct / 100)`):
      - **Swarm Attrition:** each deployed colony loses `lost = floor(N_deploy × loss_rate)`, clamped so `count_after = max(1, count - lost)` (a surviving colony never goes extinct from a single fight; `deploy_count` clamps to `count_after`).
      - **Beast Injury:** each deployed Spirit Beast rolls `p_injure` on deterministic keyed stream `(game_seed, "beast_injury", fight_id, beast_id)`. On injury: `injured_seasons = max(injured_seasons, 4)` (`-30%` effective `power_share` and mount travel bonus disabled while `injured_seasons > 0`).

11. **Đạo Đồ Capabilities (`#16`, `#17`), Traits (`craft:beasts`), & Modifier Key Closures (`#40`).**
    - **Capability `#16` (*Ten Thousand Beasts, One Heart / Vạn Thú Đồng Tâm* — removes `Provisional` in `dao-do.md:263`):** `+2` Spirit Beast slots, loyalty floor `30` on all owned Spirit Beasts, `+50%` `swarm_control_pct`, and `+1` Insect Colony slot.
    - **Capability `#17` (*Beast Soul Union / Thú Hồn Hợp Thể* — clarifies `dao-do.md:264`):** Raises the strongest active Spirit Beast's (preferring Natal Beast) base `power_share` from `0.5` to `1.0` AND unlocks `+1` realm advancement eligibility on that beast. If that beast is **also** a Natal Spirit Beast (which already grants `+1` realm), grants `+20` `companion_power_pct` for that beast instead (enforcing the strict `+1` realm ceiling).
    - **`craft:beasts` traits (`beast_tamer`, `beast_bonded`, `wild_raised` in `traits.json`):** Keep their live `companion_health_pct` sheet modifiers (now active via Vitality/Endurance in F3, F5, F6), and add the `craft:beasts` lifestyle bonus: `+0.20` raw feed-discount share in F4 and `+5 pp` base odds in F2 (`tame_chance`, `advance_chance`, `evolve_chance`).
    - **Modifier System (`#40`) Key Closures:**
      - `companion_power_pct` (`F` pp, `0.4 W`) — Active (`FighterCompiler`, Formulas F3/F5).
      - `companion_speed_pct` (`I`, `0.4 W`) — Active (`fight.gd` / `engine.py`, Formulas F3/F5).
      - `companion_health_pct` (`I`, `0.4 W`) — Active, repurposed as **Companion Vitality/Endurance** (reduces post-fight attrition/injury in F6, unfed loyalty loss in Rule 6, and boosts beast growth/insect breeding by `+0.5%` per point in F3/F5).
      - `beast_slots` (`F, rare`, `15 W`, closes Pending "Beast slots" in `modifiers.md:412`) — Active (`+1` Beast Slot per point, Formulas F1).
      - `taming_success` (`I`, `0.3 W`, closes Pending "taming" in `modifiers.md` OQ 4) — Active (failure-divider bonus on tame, Beast Advancement, and Devouring Evolution in Formulas F2).
      - `swarm_control_pct` (`I`, `0.35 W`, new key registered in `#40`) — Active (scales `B_swarm` in Formulas F1).

### States and Transitions

#### Spirit Beast Lifecycle States

| State | Entry Condition | Active Effects | Valid Transitions |
|---|---|---|---|
| **Wild** | World generation (`world_history.json` / encounter spawn) or released (`owner_id == ""`) | Does not cultivate; eligible as wild combat opponent (`creature_mult = 1.1`) | → **Owned (Active)** via `try_tame` on victory; → **Dead** on lethal kill / old age |
| **Owned (Active)** | `try_tame`, `hatch_beast`, or unbenched with `loyalty >= threshold` (`30`, or `60` if `+1` realm) | Travels with owner; fed seasonally; cultivates; compiles to `FighterProfile.companions`; grants `mount` speed if tagged & uninjured | → **Owned (Benched)** (0-season toggle); → **Owned (Injured)** (post-fight F6 or failed advancement); → **Owned (Disobedient)** (`loyalty < threshold`); → **Natal** (`bind_natal_beast`); → **Wild** (`release_beast` or `loyalty == 0`); → **Dead** |
| **Owned (Natal / *Huyết Khế*)** | `bind_natal_beast` (1 per owner, `loyalty >= 70`) | All Owned benefits + uncapped `5 × sqrt(bond_years)` bonus, `+1` realm cap, loyalty floor `50` | → **Injured** / **Disobedient** (only if `+1` realm & `loyalty ∈ [50, 59]`); → **Wild** (`release_beast` + Severance Backlash); → **Dead** (+ Severance Backlash) |
| **Owned (Injured)** | Post-fight F6 roll or failed `advance_beast` (`injured_seasons > 0`) | `-30%` effective `power_share`; `mount` travel bonus disabled | → **Owned (Active/Natal)** via `tend_beast` (1 season) or `4` fed seasons |
| **Owned (Disobedient)** | `loyalty < 30` (or `< 60` if `+1` realm) | Refuses combat deployment (`c_comp = 0`); if `+1` realm, loses `-5` loyalty/season (Cross-Realm Unrest) | → **Owned (Active/Natal)** once fed/tended back to threshold; → **Wild** at `loyalty == 0` (non-Natal only) |
| **Dead** | Old age or lethal event (`alive = false`) | Removed from `c.beasts`; triggers Severance Backlash if Natal; logged to WorldDB & Codex | Terminal |

#### Spirit Insect Colony States

| State | Entry Condition | Active Effects | Valid Transitions |
|---|---|---|---|
| **Breeding (`breed`)** | `hatch_insect` or 0-season mode switch | Pays seasonal stones + diet materials; multiplies `count` by `g_breed`; deployable up to `B_swarm` | → **Maintained** / **Dormant** (0-season); → **Evolving** (`evolve_swarm`, 1 season); → **Disbanded** |
| **Maintained (`maintain`)** | 0-season mode switch | Pays `0.35×` stone upkeep only, `0` materials; `count` static; deployable up to `B_swarm` | → **Breeding** / **Dormant**; → **Evolving**; → **Disbanded** |
| **Dormant (`dormant`)** | 0-season mode switch | `0` upkeep; **cannot deploy in combat**; loses `-5%` count/season after `8` consecutive dormant seasons unless protected by active `beast_pen` | → **Breeding** / **Maintained**; → **Disbanded** |
| **Disbanded** | `disband_colony` (0-season) | Colony removed; `0` stones / `0` materials refunded | Terminal |

### Interactions with Other Systems

| System | Direction | Data & Contract | Interface Owner |
|---|---|---|---|
| **World Database (`#3`)** | Read / Write | Spirit Beasts live in `"people"` (`is_beast: true`, `owner_id`, `location_id`, `loyalty`, `alive`); Insect Colonies live on owner's `Character.insect_colonies` (never polluting `"people"`). | World DB (`#3`) |
| **Time & Turn (`#4`)** | Read / Hook | 1-season actions obey Rule 9 Group 3 (`focus_yield_share >= 0.50`); seasonal feeding/growth/breeding runs in `_pass_season` Step 9b; travel/teleport updates owned beasts' `location_id`. | Time & Turn (`#4`) |
| **Combat (`#21`, `#21a`, `#21b`) & Effects (`#41`)** | Out | `FighterCompiler` compiles active Beasts and deployed Insect Swarms into `FighterProfile.companions` (`KIND_COMPANION`, `c_comp <= c_comp_cap = 1.0`, `cd >= 0.5 s`, `dtype`, `tags`) + species on-hit Effect instances. Combat reports fight outcome & owner `ending_hp / H_max` back for F6 post-fight attrition/injury. | Combat (`#21`) / Effects (`#41`) |
| **Power Rankings (`#44`)** | Read | `RatingService` compiles owners with their persistent active Beasts & default `N_deploy` Swarms (within `B_swarm`) and skips post-fight F6 attrition/injury during rating simulations. | Power Rankings (`#44`) |
| **Modifier System (`#40`) & Character Stats (`#7`)** | In / Out | Reads `eff(than_hon)`, `than_thuc`, `Moc` & matching element purity, `ngu_thu` level, `khi_van`, and all 6 companion/taming modifiers; outputs passive `travel_speed_pct` from best uninjured `mount` beast. | Character Stats (`#7`) / Modifiers (`#40`) |
| **Regional Economy (`#43`) & Trade Goods (`#45`)** | Out / In | Player stone costs (feeding, advancement, breeding, evolution) route strictly via `MoneyLedger.player_pay(db, c, "", cost, "burn_craft")` (Formula H `|gap| == 0`). Diet & advancement consume raw `ore`, `beast`, `herb`, and `special` materials (`items_materials.json` / `items_herbs.json`). | Regional Economy (`#43`) / Trade Goods (`#45`) |
| **Cave Abode (`#47`)** | In | Reads `beast_pen` effective level via the two-step `CaveAbode.eff_level` pre-guard contract; abode build/raise/upkeep stays inside `MapWorks` per `cave-abode.md` Rule 14. | Cave Abode (`#47`) |
| **Đạo Đồ (`#10`)** | In | Reads Capabilities `#16` (*Ten Thousand Beasts, One Heart*) and `#17` (*Beast Soul Union*). | Đạo Đồ (`#10`) |
| **Codex (`#12`) & Save/Load (`#5`)** | Out | Logs tamed/met beasts and hatched insect species to `Codex.BOOK_BEASTS`; `Character.insect_colonies` and new beast fields serialize cleanly in Save/Load (`#5`), with Continue-mode heir inheritance transferring owned non-Natal beasts (loyalty reset to `60`) and insect colonies (mode set to `maintain`). | Codex (`#12`) / Save/Load (`#5`) |
| **Market (`#20`, provisional)** | In | **Provisional:** high-tier markets/auctions may stock rare `beast_egg` and `insect_brood` items on specialty shelves; living beasts and bred colonies are never resold on generic shelves. | Market (`#20`, provisional) |

## Formulas

### F1. Beast Slot Capacity & Swarm Control Budget (`B_swarm`)

The `beast_slots_total` formula is defined as:

`beast_slots_total = max_beasts_base + floor(eff(than_hon) / than_hon_per_extra_beast) + max(0, floor(beast_slots)) + (cap16_extra_beasts if has_cap16 else 0)`

The `swarm_control_budget` formula is defined as:

`B_swarm = max(1, floor(max(1.0, than_thuc) × (1 + swarm_budget_per_level × L) × max(0.25, 1 + (swarm_control_pct + (50 if has_cap16 else 0)) / 100)))`

`load_i = ceil(N_deploy,i × unit_load[t_i] × (cross_realm_load_mult if t_i > owner_realm else 1.0) × (sovereign_load_mult if sovereign_i else 1.0))`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `max_beasts_base` | int | `1` (safe `1–2`) | data file (`creatures_linh_thu.json`) | Base owned Spirit Beast slots |
| `than_hon_per_extra_beast` | float | `40.0` (safe `30–60`) | data file (`creatures_linh_thu.json`) | Effective Soul Strength per extra Beast Slot |
| `beast_slots` | float | `≥ 0` | calculated (`StatSheet`, rare modifier) | Bonus slots from items/tree |
| `cap16_extra_beasts` | int | `2` | data file (`dao_do_capabilities.json` `#16`) | Bonus Beast Slots from Capability `#16` |
| `than_thuc` | float | `≥ 1.0` | calculated (`CharacterStats`, `eff(than_hon) × than_thuc_mult[r] × (1 + than_thuc_pct/100)`) | Owner's effective Divine Sense (`than_thuc_mult = [1, 3, 10, 30, 100]`) |
| `L` | int | `0–9` | calculated (`c.skill_level("ngu_thu")`) | Beast Taming (*Ngự Thú*) mastery level |
| `swarm_budget_per_level` | float | `0.12` (safe `0.08–0.20`) | data file (`creatures_linh_trung.json`) | Fractional `B_swarm` growth per `ngu_thu` level |
| `swarm_control_pct` | float | `≥ -75` (clamped at `0.25×` factor) | calculated (`StatSheet`) | Modifier scaling Swarm Control Budget |
| `unit_load[t]` | float[] | `[0.25, 0.5, 1.0, 2.0, 4.0]` | data file (`creatures_linh_trung.json`) | Base Swarm Control Load per deployed insect at Tier `0..4` |
| `cross_realm_load_mult` | float | `3.0` (safe `2.0–4.0`) | data file (`creatures_linh_trung.json`) | Load multiplier when `t_i == owner_realm + 1` |
| `sovereign_load_mult` | float | `0.85` (safe `0.75–0.95`) | data file (`creatures_linh_trung.json`) | Load reduction when Swarm Sovereign is awakened |

**Output Range:** `beast_slots_total >= 1` (typically `2–4` mid-game, `5–7` with Cap `#16` and rare modifiers). `B_swarm >= 1`, running `~50` at Qi Refining (`than_hon = 50, L = 0`, deploying up to `200` Tier-0 or `33` cross-realm Tier-1 insects) to `~15,000+` at Deity Transformation specialists (deploying `3,750+` Tier-4 insects). At extreme minimum (`eff(than_hon) = 1, L = 0, swarm_control_pct = -100`), the outer `max(1, ...)` floor holds `B_swarm == 1` (`4` Tier-0 insects), never `0` or negative.
**Example:** Foundation Establishment (`than_thuc_mult = 3`), `eff(than_hon) = 60` (`than_thuc = 180`), `L = 4`, Cap `#16` active (`+50%`): `beast_slots_total = 1 + floor(60/40) + 2 = 4`. `B_swarm = max(1, floor(180 × 1.48 × 1.50)) = 399`. Deploying `100` Tier-2 cross-realm Sovereign insects costs `ceil(100 × 1.0 × 3.0 × 0.85) = 255 ≤ 399`, leaving `144` budget for a `288`-insect Tier-1 support swarm (`ceil(288 × 0.5) = 144`).

---

### F2. Taming, Beast Advancement, & Devouring Evolution Odds

The `tame_chance` formula is defined as (for eligible wild beasts with `beast_realm <= owner_realm`; wild beasts with `beast_realm > owner_realm` are refused before rolling):

`p_raw,tame = clamp(tame_base + (eff(than_hon) - than_hon_neutral) × than_hon_per_point + L × tame_per_level + (0.05 if has_craft_beasts else 0), tame_min, tame_max_pre)`

`tame_chance = clamp(1 - (1 - p_raw,tame) / (1 + max(0, S_tame) / 100) + min(0, S_tame) / 100, tame_min, tame_max)`

The `advance_chance` and `evolve_chance` formulas are defined as:

`p_raw,adv = clamp(adv_base[target_r] + L × 0.04 + Elem_match × 0.0015 + insight_pp / 100 + (0.05 if has_craft_beasts else 0) - (0.15 if target_r > owner_realm else 0), 0.10, 0.90)`

`p_final = clamp(1 - (1 - p_raw) / (1 + max(0, S_tame + 4 × pen_eff) / 100) + min(0, S_tame) / 100, 0.10, 0.95)`

*(Devouring Evolution uses `evolve_base[target_t]` in place of `adv_base[target_r]`, with the same `L`, `Elem_match`, `insight_pp`, `craft:beasts`, cross-realm `-0.15` step, and `pen_eff` failure-divider structure.)*

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `tame_base` | float | `0.15` (safe `0.08–0.25`) | data file (`creatures_linh_thu.json`) | Baseline wild tame probability |
| `than_hon_neutral`, `than_hon_per_point` | float | `50.0`, `0.004` | data file (`creatures_linh_thu.json`) | Soul Strength term in wild taming |
| `tame_per_level` | float | `0.05` (safe `0.03–0.08`) | data file (`creatures_linh_thu.json`) | Per-`ngu_thu`-level wild tame gain |
| `tame_min`, `tame_max_pre`, `tame_max` | float | `0.02`, `0.80`, `0.95` | data file (`creatures_linh_thu.json`) | Bounds matching shipped `[0.02, 0.80]` pre-modifier and `0.95` ceiling |
| `S_tame` | float | any | calculated (`StatSheet.total("taming_success")`) | Taming & evolution mastery modifier |
| `adv_base[target_r]` | float[] | `[—, 0.55, 0.45, 0.35, 0.25]` for `FE..DT` | data file (`creatures_linh_thu.json`) | Base Beast Advancement odds by target realm |
| `evolve_base[target_t]` | float[] | `[—, 0.65, 0.55, 0.45, 0.35]` for `T1..T4` | data file (`creatures_linh_trung.json`) | Base Devouring Evolution odds by target tier |
| `Elem_match` | float | `≥ 0` | calculated (`LinhCan`) | Owner's purity in beast/species primary element |
| `insight_pp` | float | `0–45` (beast) / `0–30` (swarm) | calculated (saved on record) | Failure pity insight (`+15 pp` beast / `+10 pp` swarm per failure) |
| `pen_eff` | int | `≥ 0` | calculated (`CaveAbode.eff_level`, two-step pre-guard) | Effective `beast_pen` level at home (`+4` per level) |

**Output Range:** `tame_chance ∈ [0.02, 0.95]`; `advance_chance` and `evolve_chance ∈ [0.10, 0.95]`. Denominator `1 + max(0, ...)/100 >= 1.0` strictly prevents division by zero.
**Example:** Advancing a Natal Wood/Fire beast to Core Formation (`target_r = 2`, same realm as owner) with `L = 4`, `Elem_match = 60`, `pen_eff = 3`, `S_tame = 10`, `insight_pp = 0`: `p_raw,adv = 0.45 + 0.16 + 0.09 = 0.70`; failure divider `1 + (10 + 12)/100 = 1.22`; `p_final = 1 - 0.30 / 1.22 = 0.754` (**75.4%**).

---

### F3. Spirit Beast Cultivation Growth, Natal Bond, & Combat Compile

The `beast_growth_season` formula is defined as:

`tu_vi_gain = beast_base_tu_vi[r] × (1 + 0.10 × L + 0.003 × max(0, Moc) + 0.12 × pen_eff + 0.005 × max(0, companion_health_pct))`

The `beast_combat_share` formula is defined as:

`natal_bond_pct = 5.0 × sqrt(max(0.0, bond_years))` *(for Natal Beast only; `0` otherwise)*

`loyalty_mult = 0.0 if loyalty < loyalty_min else (0.85 + 0.15 × clamp((loyalty - 30) / 70, 0, 1))`

`share_b = B_p[r_b] × stage_mult[stage_b] × base_share_b × (1 + (companion_power_pct + natal_bond_pct + cap17_natal_bonus) / 100) × loyalty_mult × (0.70 if injured_seasons > 0 else 1.0)`

`c_comp,b = min(c_comp_cap, share_b / (B_p[r_owner] × stage_mult[stage_owner]))` *(exact Combat Formulas J)*

`cd_b = max(cooldown_min, beast_base_cd / max(0.01, 1 + (companion_speed_pct + natal_bond_pct) / 100))`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `beast_base_tu_vi[r]` | float[] | `0.10 × stage_req[r]` (~10 seasons/stage base) | data file (`creatures_linh_thu.json`) | Base seasonal cultivation progress for a fed owned beast |
| `Moc` | float | `≥ 0` | calculated (`LinhCan`) | Owner's Wood purity |
| `companion_health_pct` | float | any | calculated (`StatSheet`) | Companion Vitality/Endurance (`+0.5%` growth/point when positive) |
| `bond_years` | float | `≥ 0` | calculated (`+0.25`/season carried) | Years bonded as Natal Spirit Beast |
| `loyalty_min` | int | `30` (normal) / `60` (`+1` realm) | data file (`creatures_linh_thu.json`) | Minimum loyalty to deploy in combat |
| `base_share_b` | float | `0.5` (default) / `1.0` (strongest under Cap `#17`) | data file (`creatures_linh_thu.json` / beast `combat.power_share`) | Base power share of the beast |
| `cap17_natal_bonus` | float | `20.0` (if Natal AND Cap `#17`) else `0.0` | data file (`dao_do_capabilities.json` `#17`) | Synergy bonus replacing duplicate `+1` realm unlock |
| `c_comp_cap`, `cooldown_min`, `beast_base_cd` | float | `1.0`, `0.5`, `1.0` | data file (`combat_engine.json`) | Combat Formulas J cap and cooldown bounds |

**Output Range:** `c_comp,b ∈ [0.0, 1.0]`, `cd_b ∈ [0.5, 100.0]` s (typically `0.6–1.0` s). `natal_bond_pct` grows without cap (`50%` at `100` years, `100%` at `400` years).
**Example:** A Foundation Establishment Natal Beast (`r_b = r_owner = 1`, same stage, `loyalty = 100`, `bond_years = 16` → `natal_bond_pct = 20%`, `companion_power_pct = 15%`, uninjured, no Cap `#17`): `share_b / (B_p × stage_mult) = 0.5 × 1.35 × 1.0 = 0.675`, so `c_comp,b = 0.675`, `cd_b = 1.0 / 1.20 = 0.833 s`.

---

### F4. Seasonal Feeding Cost, Asymptotic Feed Discount, & Advancement Fuel (`burn_craft`)

The `feed_discount` formula is defined as:

`feed_cut_raw = max(0.0, max(0.0, Moc) × 0.0025 + pen_eff × 0.03 + (0.20 if has_craft_beasts else 0.0))`

`feed_cut = feed_cut_asym × feed_cut_raw / (feed_cut_raw + feed_cut_half)`

The `beast_feed_season` and `beast_advance_fuel` formulas are defined as:

`beast_feed_season = max(1, ceil(feed_lt_by_season[r_b] × (cross_realm_feed_mult if r_b > r_owner else 1.0) × (1 - feed_cut)))`

`beast_advance_fuel = max(1, ceil(linh_thach_max[target_r] × adv_fuel_frac × (1 - feed_cut)))`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `feed_cut_asym`, `feed_cut_half` | float | `0.45`, `0.45` | data file (`creatures_linh_thu.json`) | Asymptotic ceiling (`< 45%` cut) and half-saturation point (uncapped inputs, never reaches `100%` free) |
| `feed_lt_by_season[r]` | int[] | `[2, 10, 75, 500, 3750]` | data file (`creatures_linh_thu.json`) | Seasonal beast feed stones for `QR..DT` (annualized `[8, 40, 300, 2000, 15000]`) |
| `cross_realm_feed_mult` | float | `2.5` (safe `2.0–3.5`) | data file (`creatures_linh_thu.json`) | Upkeep multiplier when companion realm exceeds owner realm |
| `linh_thach_max[target_r]` | int[] | `[80, 600, 5000, 40000, 300000]` | data file (`events_budgets.json`) | Realm budget anchor |
| `adv_fuel_frac` | float | `0.35` (safe `0.25–0.50`) | data file (`creatures_linh_thu.json`) | Spirit-stone fuel share for active Beast Advancement (`burn_craft`) |

**Output Range:** `feed_cut ∈ [0.0, 0.45)`. Every positive feed/fuel bill is an integer `≥ 1` routed through `MoneyLedger.player_pay(db, c, "", cost, "burn_craft")` (zero Formula H conservation gap).
**Example:** Core Formation beast (`r_b = 2`) owned by a Foundation Establishment master (`r_owner = 1`, cross-realm `2.5×`), `Moc = 60`, `pen_eff = 4`, `craft:beasts = true`: `feed_cut_raw = 0.15 + 0.12 + 0.20 = 0.47`, `feed_cut = 0.45 × 0.47 / 0.92 = 0.230` (`23.0%`). `beast_feed_season = ceil(75 × 2.5 × 0.770) = 145` spirit stones/season (`580`/year — affordable for a dedicated FE Beast Master, steep enough to bound hoarding).

---

### F5. Spirit Insect Breeding, Feeding, Devouring Evolution, & Combat Compile

The `swarm_breeding` and `swarm_feed_season` formulas are defined as:

`g_breed = g_breed_base × (1 + 0.08 × L + 0.003 × max(0, Moc) + 0.12 × pen_eff + 0.005 × max(0, companion_health_pct))`

`N_next = N + max(1, floor(N × g_breed))` *(in `breed` mode on full payment)*

`swarm_feed_season = max(1, ceil(feed_per_ref[t] × (N / N_ref[t]) × (cross_realm_feed_mult if t > r_owner else 1.0) × (1 - feed_cut)))`

`V_diet_season = ceil(diet_val_per_ref[t] × (N / N_ref[t]) × (1 - feed_cut))` *(material value consumed in `breed` mode; `0` in `maintain`)*

The `swarm_combat` formulas are defined as (for `N_deploy >= 1`):

`S_N = (N_deploy / N_ref[t])^0.35`

`c_comp,swarm = min(c_comp_cap, c_swarm_base × (U[t] / U[r_owner]) × min(1.5, S_N) × (1 + companion_power_pct / 100) × (1.15 if sovereign else 1.0))`

`cd_swarm = max(cooldown_min, (species_cd_mult × basic_cooldown) / ((1 + 0.25 × ln(1 + S_N)) × max(0.01, 1 + companion_speed_pct / 100)))`

`payload_scale = S_N × (1.15 if sovereign else 1.0)` *(feeds species on-hit stack/drain formulas in Rule 8)*

`evolve_fuel = max(1, ceil(linh_thach_max[target_t] × evolve_fuel_frac × (1 - feed_cut)))`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `g_breed_base` | float | `0.25` (safe `0.15–0.35`) | data file (`creatures_linh_trung.json`) | Base seasonal swarm reproduction rate (`+25%`/season) |
| `N_ref[t]` | int[] | `[50, 120, 300, 750, 1800]` | data file (`creatures_linh_trung.json`) | Reference swarm count per Tier `0..4` (`S_N = 1.0` at `N_ref`) |
| `feed_per_ref[t]` | int[] | `[4, 20, 150, 1000, 7500]` | data file (`creatures_linh_trung.json`) | Seasonal spirit-stone feed at `N == N_ref[t]` |
| `diet_val_per_ref[t]` | int[] | `[15, 60, 240, 960, 3840]` | data file (`creatures_linh_trung.json`) | Seasonal species-diet material value at `N == N_ref[t]` |
| `c_swarm_base` | float | `0.45` (safe `0.35–0.60`) | data file (`creatures_linh_trung.json`) | Base strike coefficient at `t == r_owner` and `S_N == 1.0` |
| `U[r]` | float[] | `[6.31, 15.85, 39.81, 100.0, 251.19]` | data file (`combat_engine.json`) | Combat per-realm unit ladder (`U[t+1]/U[t] ≈ 2.51`) |
| `species_cd_mult` | float | `0.80–1.00` | data file (`creatures_linh_trung.json`) | Species cadence factor (`0.80` `loi_cham`, `0.90` `xich_diem`, `1.00` others) |
| `evolve_min_count[t]` | int[] | `[100, 250, 600, 1500]` for `T0..T3` | data file (`creatures_linh_trung.json`) | Minimum swarm count required to attempt `t → t+1` Devouring Evolution |
| `evolve_fuel_frac` | float | `0.40` (safe `0.25–0.55`) | data file (`creatures_linh_trung.json`) | Spirit-stone fuel share for Devouring Evolution (`burn_craft`) |

**Output Range:** `c_comp,swarm ∈ (0, 1.0]` (never violates Combat Formulas J `c_comp_cap`); `cd_swarm ∈ [0.5, 100.0]` s; `payload_scale` scales continuously without hard cap (bounded by `B_swarm` and linear seasonal feeding cost).
**Example:** Foundation Establishment (`r_owner = 1`, `U[1] = 15.85`) deploying `N_deploy = 100` Tier-2 cross-realm Sovereign Iron-Gnaw Beetles (`t = 2`, `U[2] = 39.81`, `N_ref[2] = 300`, `companion_power_pct = 10%`, `companion_speed_pct = 15%`): `S_N = (100/300)^0.35 = 0.681`, `c_comp,swarm = min(1.0, 0.45 × 2.512 × 0.681 × 1.10 × 1.15) = 0.974`, `cd_swarm = max(0.5, 1.0 / ((1 + 0.25 × ln(1.681)) × 1.15)) = 0.770 s`, `payload_scale = 0.783`. Against a CF foe, the swarm fires every `0.77 s` at near-cap coefficient while shredding ward qi and stacking Metal debuffs.

---

### F6. Post-Fight Beast Injury & Swarm Attrition (`companion_health_pct`)

The `vitality_mitigation` formula is defined as:

`V_mit = 1.0 / max(0.25, 1.0 + companion_health_pct / 100.0)`

The `swarm_attrition` and `beast_injury_chance` formulas are defined as (real fights only; `0` when owner wins with `ending_hp / H_max >= 0.50`):

`loss_rate = clamp(base_loss[outcome] × V_mit, 0.0, 0.60)`

`lost_i = floor(N_deploy,i × loss_rate)` ; `N_after,i = max(1, N_i - lost_i)`

`p_injure = clamp(base_injure[outcome] × V_mit, 0.0, 0.90)`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| `companion_health_pct` | float | any | calculated (`StatSheet`) | Companion Vitality/Endurance modifier (`0` → `1.0×`; `+100` → `0.50×`; `-75` → `4.0×` max) |
| `base_loss[outcome]` | float{} | `{narrow_win: 0.08, flee: 0.20, loss: 0.30}` | data file (`creatures_linh_trung.json`) | Base deployed-swarm attrition fraction by real-fight outcome |
| `base_injure[outcome]` | float{} | `{narrow_win: 0.25, flee: 0.50, loss: 0.75}` | data file (`creatures_linh_thu.json`) | Base Beast Injury probability by real-fight outcome |

**Output Range:** `V_mit ∈ (0, 4.0]`; `loss_rate ∈ [0.0, 0.60]`; `N_after,i >= 1` (zero single-fight extinction); `p_injure ∈ [0.0, 0.90]`.
**Example:** Owner has `beast_tamer` + gear giving `companion_health_pct = +60%` (`V_mit = 1 / 1.60 = 0.625`) and flees a fight with `200` deployed insects and `1` Spirit Beast: `loss_rate = 0.20 × 0.625 = 0.125`, losing `floor(200 × 0.125) = 25` insects (`175` survive); beast injury chance is `0.50 × 0.625 = 31.25%`.

## Edge Cases

- **If `eff(than_hon)` drops so `beast_slots_total` falls below currently owned Spirit Beasts:** existing owned beasts are never forcibly deleted or released; `try_tame` and `hatch_beast` are simply refused until `owned_beasts.size() < beast_slots_total`.
- **If `B_swarm` drops below configured `Σ load_i` before a fight (e.g., gear unequipped or debuff):** `FighterCompiler` deterministically trims deployed counts (`N_deploy`) in reverse colony-slot order until `Σ load_i <= B_swarm`, omitting any colony trimmed to `0` from `FighterProfile.companions` without overwriting the player's saved `deploy_count` preference, and logs the overload trim.
- **If a wild beast defeated in an encounter has `beast.realm_index > owner.realm_index`:** `try_tame` refuses with message `"Its realm is too high for your Divine Sense to bind"` and consumes `0` RNG rolls; `+1` realm Spirit Beasts can only be earned by raising and advancing an owned beast (Pillar 3).
- **If a beast is BOTH the owner's Natal Spirit Beast AND the strongest beast under Đạo Đồ Capability `#17`:** base `power_share` becomes `1.0`, the realm ceiling remains strictly `min(4, owner.realm_index + 1)` (never `+2`), and `cap17_natal_bonus = +20` `companion_power_pct` applies to that beast.
- **If an owner keeps multiple living beasts carrying the `"mount"` tag:** only the single highest active (`injured_seasons == 0`) mount `travel_speed_pct` applies; mount bonuses never stack.
- **If an owner attempts `advance_beast` while `injured_seasons > 0`:** refused in `0` seasons with `"Treat the beast's injury before attempting advancement"`. `bind_natal_beast` remains permitted whenever `loyalty >= 70`.
- **If an owned Natal Spirit Beast dies (old age or lethal event) or is voluntarily released:** removed from `c.beasts`, `is_natal` clears (opening the Natal slot for a future bond), and Severance Backlash (`+15` Heart Demon, `-10%` current *tu vi*, floored at `0`) applies immediately.
- **If a colony in `breed` mode cannot afford its seasonal stones or species-diet materials:** if `stone_substitute == true` and the owner's purse covers `swarm_feed_season + ceil(1.5 × missing_diet_value)`, pay the full amount via `MoneyLedger.player_pay(..., "burn_craft")` and breed normally; otherwise consume `0` stones and `0` materials (atomic refusal), grow `0` insects, and if `tier > owner.realm_index` apply Cross-Realm Swarm Backlash (`count = max(1, floor(count × 0.85))`, `+5` Heart Demon).
- **If Swarm Attrition (F6), Dormancy Decay, or Cross-Realm Backlash would reduce `count` below `1`:** clamp `count_after = max(1, ...)` so an ancestral species colony never suffers silent single-event extinction; only explicit `disband_colony` removes a colony.
- **If `companion_health_pct` is negative:** `V_mit = 1 / max(0.25, 1 + pct/100)` caps the penalty multiplier at `4.0×` (with `loss_rate <= 0.60` and `p_injure <= 0.90`), while F3/F5 cultivation and breeding multipliers read `max(0, companion_health_pct)` so penalties never invert growth negative.
- **If the owner goes Down during a fight (`combat.md` Rule 19):** all Beasts and Swarms immediately stop firing (no posthumous hits), and post-fight F6 evaluates with `outcome = "loss"`.
- **If a fight is a multi-wave Heavenly Tribulation (`#22`):** active Beasts and deployed Swarms fight in every wave with `0` inter-wave attrition; post-fight F6 executes **once** after the entire tribulation finishes on a dedicated isolated RNG stream `(tribulation_id, "beast_injury")` so the outer world `rng` remains byte-identical (`AC-TK-20`).
- **If a fight is a `RatingService` simulation, friendly spar, or preview:** post-fight F6 is skipped completely (`0` attrition, `0` injury).
- **If the owner dies in Continue mode (`codex-karmic-carryover.md`):** owned living beasts transfer to the heir with `is_natal = false`, `bond_years = 0`, and `loyalty = 60` up to the heir's `beast_slots_total` (excess beasts return to the wilds in reverse acquisition order); owned Insect Colonies transfer in `maintain` mode up to the heir's `colony_slots_total` (excess disbanded).
- **If a player attempts to farm spirit stones via exponential Spirit Insect breeding:** blocked by construction — living colonies and surplus insects cannot be sold (`0` resale value), and seasonal feeding scales linearly with `N`.
- **If a combat Effect attempts to apply a body/heal payload to a companion:** per `combat.md` Rule 25, companions have no HP pools, so body/heal payloads do nothing and data lint flags the record.

## Dependencies

| System | Direction | Coupling | Interface / Data Exchanged | Status / Alignment |
|---|---|---|---|---|
| **World Database (`#3`)** | Upstream | Hard | `"people"` table (`is_beast: true`, `owner_id`, `loyalty`, `location_id`, `alive`); Insect Colonies stored on `Character.insect_colonies` | Approved (`world-database.md`) |
| **Time & Turn (`#4`)** | Upstream | Hard | Rule 9 Group 3 (`focus_yield_share >= 0.50`) for 1-season actions; `_pass_season` Step 9b seasonal tick; travel/teleport beast relocation | Approved (`time-and-turn.md`) |
| **Save/Load (`#5`)** | Upstream | Hard | Serializes `Character.insect_colonies` and extended owned-beast fields (`tu_vi`, `is_natal`, `bond_years`, `injured_seasons`, `advance_insight_pp`, `active_in_combat`) | Approved (`save-load.md`) |
| **Character Stats (`#7`) & Spiritual Roots (`#6`)** | Upstream | Hard | Reads `eff(than_hon)`, `than_thuc`, `ngu_thu` mastery (`0–9`), `Moc` & matching element purity, `khi_van`; outputs passive `mount` `travel_speed_pct` | In Review (`character-stats.md`, `linh-can.md`) |
| **Combat (`#21`, `#21a`, `#21b`) & Effects (`#41`)** | Bidirectional | Hard | Compiles `FighterProfile.companions` (`c_comp <= 1.0`, `cd >= 0.5 s`, `dtype`, `tags`) + species on-hit Effects (`ADR-0001` dual-engine parity); reads fight outcome & `ending_hp / H_max` for F6 | Approved (`combat.md` — resolves its **provisional** Spirit Beasts link) |
| **Modifier System (`#40`)** | Bidirectional | Hard | Reads & activates `companion_power_pct`, `companion_speed_pct`, `companion_health_pct` (repurposed Vitality/Endurance), `beast_slots`, `taming_success`, `swarm_control_pct`; companion kind tags (`bird`, `crane`, `insect`, `swarm`, species IDs) | Approved (`modifiers.md` — closes Pending keys in OQ 4; back-link owed for `companion_health_pct` semantics & `swarm_control_pct`) |
| **Regional Economy & Trade (`#43`) & Trade Goods (`#45`)** | Upstream | Hard | All player stone sinks routed via `MoneyLedger.player_pay(db, c, "", cost, "burn_craft")` (Formula H `|gap| == 0`); consumes raw `ore`/`beast`/`herb`/`special` materials | Approved (`regional-economy-trade.md`, `trade-goods.md`) |
| **Cave Abode (`#47`)** | Upstream | Soft | Hosts 1-slot upkept `beast_pen` layer-1 work (`CaveAbode.eff_level` two-step pre-guard; `MapWorks` Rule 14 purse deduction) | Approved (`cave-abode.md`; back-link owed for `beast_pen` row) |
| **Đạo Đồ (`#10`)** | Upstream | Soft | Capabilities `#16` (*Ten Thousand Beasts, One Heart*) and `#17` (*Beast Soul Union*) | In Review (`dao-do.md` — resolves `#16` provisional text) |
| **NPC Traits (`#42`)** | Upstream | Soft | `craft:beasts` lifestyle traits (`beast_tamer`, `beast_bonded`, `wild_raised`) grant `companion_health_pct` + feed/tame bonuses | Approved (`npc-traits.md`) |
| **Travel & Map (`#25`)** | Downstream | Soft | Reads single highest active `mount` beast's `travel_speed_pct` in Formula D; relocates owned beasts on travel/teleport | Designed (`travel-map.md`) |
| **Power Rankings (`#44`)** | Downstream | Soft | Compiles persistent active Beasts & default `N_deploy` Swarms for ratings; skips F6 attrition/injury during rating sims | Approved (`power-rankings.md`) |
| **Heavenly Tribulation (`#22`)** | Downstream | Soft | Multi-wave fights run F6 once post-run on isolated `(tribulation_id, "beast_injury")` stream (`AC-TK-20`) | Approved (`thien-kiep.md`) |
| **Codex (`#12`) & Achievements (`#32`)** | Downstream | Soft | Logs beasts & insect species to `Codex.BOOK_BEASTS`; heir inheritance rules; `ngu_thu` / beast-count achievements | Approved (`codex-karmic-carryover.md`) / Quick Spec (`#32`) |
| **World Generation (`#27`), Living World Tick (`#28`), Event Engine (`#23`), NPC Builds (`#24`)** | Bidirectional | Soft | 21 authored beasts in `world_history.json`; wild encounters, `beast_egg` / `insect_brood` drops; NPC owned-beast aggregate tick | Designed (`#23`, `#27`, `#28`) / Undesigned (`#24`) |
| **Market (`#20`)** | Upstream | Soft (**Provisional**) | Specialty-shelf availability for `beast_egg` and `insect_brood` items; living beasts/colonies never sold on generic shelves | **Undesigned — provisional until `#20` GDD** |

## Tuning Knobs

| Knob | File | Default | Safe Range | Too High Breaks | Too Low Breaks | Interacts With |
|---|---|---|---|---|---|---|
| `max_beasts_base`, `than_hon_per_extra_beast` | `creatures_linh_thu.json` | `1`, `40.0` | `1–2`, `30–60` | Too many `KIND_COMPANION` hits swamp fight logs & crowd out arts | Beast Taming builds feel restricted to 1 slot | `beast_slots`, Cap `#16` |
| `feed_lt_by_season[r]` | `creatures_linh_thu.json` | `[2, 10, 75, 500, 3750]` | `0.5×–2.0×` | Beasts become unaffordable early | Feeding ceases to be a meaningful sink | `feed_cut_asym`, `cross_realm_feed_mult` |
| `feed_cut_asym`, `feed_cut_half` | `creatures_linh_thu.json` | `0.45`, `0.45` | `0.30–0.55`, `0.30–0.60` | Upkeep approaches free for Wood/Pen builds | `beast_pen` and `craft:beasts` feel unrewarding | `feed_lt_by_season`, `feed_per_ref` |
| `cross_realm_feed_mult`, `cross_realm_load_mult` | `creatures_linh_thu.json` / `creatures_linh_trung.json` | `2.5`, `3.0` | `2.0–3.5`, `2.0–4.0` | Cross-realm `+1` companions become unreachable | Every player rushes `+1` swarms with no opportunity cost | `B_swarm`, `c_swarm_base` |
| `swarm_budget_per_level`, `unit_load[t]` | `creatures_linh_trung.json` | `0.12`, `[0.25, 0.5, 1.0, 2.0, 4.0]` | `0.08–0.20`, `0.5×–2.0×` | Trivializes Divine Sense investment; giant swarms hit `c_comp_cap` effortlessly | Swarms fail to reach meaningful `S_N` even for specialists | `N_ref[t]`, Cap `#16` |
| `g_breed_base` | `creatures_linh_trung.json` | `0.25` | `0.15–0.35` | Reaches evolution thresholds in 2–3 seasons, trivializing Pillar 4 | Takes decades to recover from one attrition loss | `evolve_min_count`, `base_loss` |
| `evolve_min_count[t]` | `creatures_linh_trung.json` | `[100, 250, 600, 1500]` | `0.6×–1.5×` | Instant tier climbing without breeding investment | Too slow to reach Tier 3/4 within a 60–120 min life | `g_breed_base`, `devour_ratio` (`0.80`) |
| `c_swarm_base`, `S_N` exponent | `creatures_linh_trung.json` | `0.45`, `0.35` | `0.35–0.60`, `0.25–0.45` | Same-realm swarms cap at `1.0` immediately, making `N_deploy` and `companion_power_pct` inert | Swarms feel weaker than a single basic attack | Combat `c_comp_cap` (`combat_engine.json`), `N_ref` |
| `base_loss`, `base_injure` | `creatures_linh_trung.json` / `creatures_linh_thu.json` | `{0.08, 0.20, 0.30}`, `{0.25, 0.50, 0.75}` | `0.5×–1.5×` | Punishes narrow wins too harshly, discouraging companion play | `companion_health_pct` (Vitality/Endurance) becomes dead stat | `companion_health_pct` (`V_mit`) |
| `adv_fuel_frac`, `evolve_fuel_frac` | `creatures_linh_thu.json` / `creatures_linh_trung.json` | `0.35`, `0.40` | `0.25–0.55` | Competes too hard with Cave Abode / Artifact Refining | Zero economic friction on tier jumps | `linh_thach_max` (`events_budgets.json`) |

## Visual/Audio Requirements

*(Category is `Economy`; brief Art Bible alignment per `design/art/art-bible.md` Sections 1–4 — **Rosewood Campaign Table**: "The world is painted, the furniture is carved, the numbers are printed.")*
- **Print over paint (Art Bible Principle 1):** Every mechanical readout — Beast Slot count (`2 / 4`), Swarm Control Budget bar (`255 / 399 Thần thức`), loyalty score, `bond_years`, `N` / `N_deploy`, feed cost, and tame/evolution probability `Breakdown` — renders as engine-drawn printed type on plain parchment, never baked into beast portraits or insect glyphs.
- **Portraits & glyphs (Art Bible Principle 3 & `placeholder-for-missing-art.md`):** The 21 authored Spirit Beasts display their dedicated portraits (managed in the parallel art session; `PlaceholderArt` magenta stripes until painted). Generic wild beasts and the 8 Spirit Insect species use compositable element-tinted glyphs on carved tiles so adding a new species requires no hand-painted portrait to ship.
- **Audio cues (deferred to `#38` Audio):** Distinct soft cues on tame success/escape, Blood-Soul Contract sealing, Beast Advancement chime, Devouring Evolution chitter-surge, and Swarm Backlash warning.

📌 **Asset Spec** — Visual/Audio requirements are defined. After the art bible is approved, run `/asset-spec system:spirit-beasts` to produce per-asset visual descriptions, dimensions, and generation prompts from this section.

## Game Feel

*(Category is `Economy`; optional feel targets for companion planning and fight legibility.)*
- **Forensic pre-commit clarity (Pillar 2):** Hovering any tame button, Beast Advancement action, Devouring Evolution action, or Swarm Deployment slider displays the exact printed `Breakdown` (success odds, material cost, `burn_craft` stones, post-cull survivor count, and projected combat `c_comp`, `cd`, and species payload stacks) before committing a season.
- **Tangible progression contrast:** Spirit Beasts should feel personal and weighty (named portrait, growing `bond_years`, visible realm badge and mount icon); Spirit Insects should feel numerous and volatile (climbing `N` ticker, dramatic `80%` culling moment when stepping up a tier, visible Swarm Sovereign crown badge).
- **Zero silent punishment:** Cross-Realm Unrest, Swarm Overload trims, and post-fight attrition/injury always surface explicit summary lines in the fight outcome panel and season log.

## UI Requirements

- **Companion Management Surface (new tab or dedicated window `BeastsWindow` — UX spec `design/ux/beasts-window.md`):**
  - **Tab 1 — Spirit Beasts (*Linh Thú*):** Lists owned beasts (`used / beast_slots_total`), portrait (`PlaceholderArt` if unpainted), species/tags (`mount`, `bird`, `crane`, etc.), realm/stage cultivation bar, loyalty bar (highlighting `30` / `60` combat thresholds and Natal/Cap `#16` floors), Injury badge, Active/Benched toggle, Natal Blood-Soul Contract badge (`bond_years`, `5 × sqrt(years)` bonus), seasonal feed bill, and action buttons (`Advance Realm`, `Bind Natal`, `Tend Injury`, `Release`).
  - **Tab 2 — Spirit Insects (*Linh Trùng*):** Displays `Swarm Control Budget` meter (`Σ load_i / B_swarm`) and colony slots (`used / colony_slots_total`). Each colony row shows species glyph, Tier (`0..4`), Swarm Sovereign badge, total count `N`, Care Mode selector (`Breed` / `Maintain` / `Dormant`) with printed seasonal stone + diet material bill and `Stone Substitute` toggle, `Deploy Count` slider (`0..N`, live load readout), and `Devouring Evolution` action with pre-commit survivor preview (`N → floor(0.20 × N)`).
- **Fight Preparation Overlay (`Foreseen` / `Ambush`):** Compact companion strip allowing 0-season pre-fight toggles of owned Spirit Beasts (`Active`/`Benched`) and per-colony `N_deploy` within `B_swarm` (locked/hidden in `Blind` fights, matching `#18` Talismans).
- **Combat Replay Log (`fight-screen.md`):** Clearly distinguishes Beast hits (`[Beast] <Name>`) and Swarm hits (`[Swarm] <Species> ×<N_deploy>`) plus species on-hit stack/drain rows.
- **Accessibility (`accessibility-requirements.md`):** No state conveyed by color alone (Injured, Disobedient, Cross-Realm `+1`, Dormant, Sovereign each carry an explicit text badge/icon); all sliders support keyboard stepping.

**📌 UX Flag — Spirit Beasts & Spirit Insects (`#19`)**: This system has UI requirements. In Phase 4 (Pre-Production), run `/ux-design` to create `design/ux/beasts-window.md` (and update `design/ux/fight-screen.md` for the companion deployment strip) **before** writing epics. Stories that reference UI should cite `design/ux/beasts-window.md`, not the GDD directly.

## Cross-References

| Referenced Document | Section / Rule | What This GDD Reads or Supplies |
|---|---|---|
| `design/gdd/combat.md` | Rule 19, 25, 26; Formulas J (`companion_hit`), L (`companion_share = 0.5`) | Pool-less `KIND_COMPANION` compilation, `c_comp_cap = 1.0`, `creature_mult = 1.1`, no positions, no environment conditions |
| `design/gdd/modifiers.md` | Rule 7, 9, 13; Stat List (`companion_*`, `beast_slots`); OQ 4 | Activates `companion_power_pct`, `companion_speed_pct`, `companion_health_pct` (Vitality/Endurance), `beast_slots`, `taming_success`, `swarm_control_pct`; companion kind tags |
| `design/gdd/effects.md` | Rule 9a–9b, 17 | Companion tag filters (`bird`, `crane`, `insect`, `swarm`, species IDs) and dual-engine verbs (`stacks`, `status`, `burn_qi`, `leech`) |
| `design/gdd/dao-do.md` | Capabilities `#14`, `#16`, `#17` | Finalizes Cap `#16` (*Ten Thousand Beasts, One Heart*) and Cap `#17` (*Beast Soul Union*); confirms `beast_pen` does not travel under Cap `#14` |
| `design/gdd/cave-abode.md` | Rules 3, 7–9, 14; `CaveAbode.eff_level` | Hosts `beast_pen` layer-1 upkept home work with two-step pre-guard and `MapWorks` Rule 14 purse deduction |
| `design/gdd/regional-economy-trade.md` | Formula H (`MoneyLedger`, `burn_craft`) | Conserved booking of all player feeding, advancement, breeding, and evolution stone sinks (`|gap| == 0`) |
| `design/gdd/trade-goods.md` | Raw goods classes (`ore`, `beast`, `herb`, `special`) | Diet and Beast Advancement material consumption (`yeu_dan`, `yeu_cot`, `yeu_thu_bi`, ores, herbs) |
| `design/gdd/time-and-turn.md` | Rule 2 (Look-only lock), Rule 9 Group 3 (`focus_yield_share >= 0.50`), `_pass_season` Step 9b | Turn cost, modal guards, and seasonal companion tick order |
| `design/gdd/travel-map.md` | Formula D (`travel_speed_pct`), beast relocation | Single-highest uninjured `mount` bonus and owned-beast travel relocation |
| `design/gdd/thien-kiep.md` | Rule 7, `AC-TK-20` | Multi-wave companion participation with single post-run F6 roll on isolated RNG stream |
| `design/gdd/codex-karmic-carryover.md` | `BOOK_BEASTS`, Continue-mode heir inheritance | Beast/insect Codex logging and post-death heir transfer rules |
| `design/gdd/npc-traits.md` | `craft:beasts` (`beast_tamer`, `beast_bonded`, `wild_raised`) | Lifestyle trait modifiers (`companion_health_pct`, feed discount, `+5 pp` tame/evolution odds) |
| `design/gdd/world-generation.md` | `world_history.json` (`beasts` array, 21 authored beasts) | Schema preservation for all 21 authored Spirit Beasts and `cast_ratings.json` compatibility |
| `design/art/art-bible.md` | Sections 1–4 (Rosewood Campaign Table, Principles 1 & 3) | Printed numbers over parchment, compositable species glyphs, explicit `PlaceholderArt` |

## Acceptance Criteria

*(QA Lead lens checked: covers Core Rules 1–11, Formulas F1–F6, key Edge Cases, boundary inputs, and cross-system/UI contracts.)*

- **AC-SB-01** [Logic] Rule 5, F1 (Capacity & Swarm Control Budget — Typical & Boundary). **GIVEN** a Foundation Establishment cultivator (`than_thuc_mult = 3`, `eff(than_hon) = 60`, `L = 4`, Cap `#16` active), **WHEN** computing capacity and budget, **THEN** `beast_slots_total == 4` and `B_swarm == 399`; **AND GIVEN** a Qi Refining cultivator at boundary `eff(than_hon) = 1`, `L = 0`, `swarm_control_pct = -100`, **THEN** `beast_slots_total == 1` and `B_swarm == 1` (never `0` or negative).
- **AC-SB-02** [Logic] Rule 6, F2 (Wild Taming & Realm Guard). **GIVEN** a cultivator with `eff(than_hon) = 70`, `L = 2`, `craft:beasts = true`, `taming_success = 20`, **WHEN** evaluating `tame_chance` against a defeated wild beast of equal realm, **THEN** `p_raw,tame = 0.15 + 0.08 + 0.10 + 0.05 = 0.38` and `tame_chance = 1 - 0.62 / 1.20 = 0.4833` (48.3%); **AND GIVEN** a wild beast with `beast.realm_index > owner.realm_index`, **WHEN** `try_tame` runs, **THEN** taming is refused with `0` RNG draws consumed.
- **AC-SB-03** [Logic] Rule 6, F3, F4 (Seasonal Beast Feeding, Loyalty, & Conservation). **GIVEN** an owned Qi Refining beast (`feed_lt_by_season = 2`) with `Moc = 0`, `pen_eff = 0`, `craft:beasts = false`, **WHEN** `_pass_season` Step 9b runs with sufficient spirit stones, **THEN** `2` stones are paid via `MoneyLedger.player_pay(db, c, "", 2, "burn_craft")` (Formula H `|gap| < 1e-6`), `loyalty` rises `+2` (capped at `100`), and `tu_vi` increases by `tu_vi_gain`; **AND WHEN** spirit stones are `0` repeatedly for a non-Natal beast without Cap `#16`, **THEN** `loyalty` drops by `max(1, round(8 × V_mit))` per season and at `0` `owner_id` clears to `""` and the beast leaves `c.beasts`; **AND GIVEN** `Moc = 10000`, `pen_eff = 100`, **THEN** `feed_cut < 0.45` and `beast_feed_season >= 1`.
- **AC-SB-04** [Logic] Rule 6, F2, F4 (Active 1-Season Beast Advancement). **GIVEN** an uninjured owned Qi Refining beast at peak stage (`stage == max_stage[0]`) whose owner is Foundation Establishment, **WHEN** the owner runs `advance_beast` with `V_core >= 80` and required `burn_craft` fuel, **THEN** `1` season elapses, materials and fuel are consumed, and on success `realm_index` becomes `1` (`stage = 0`, `advance_insight_pp = 0`), while on failure the beast remains alive at `realm_index = 0` with `injured_seasons = 2` and `advance_insight_pp += 15` (capped at `45`); **AND WHEN** `advance_beast` is called while `injured_seasons > 0`, **THEN** it is refused in `0` seasons with nothing spent.
- **AC-SB-05** [Logic] Rule 7, F3 (Blood-Soul Contract Natal Beast & Severance). **GIVEN** an owned beast with `loyalty = 75`, **WHEN** the owner runs `bind_natal_beast`, **THEN** `1` season passes, `is_natal = true`, `loyalty` never drops below `50` on missed feedings, after `64` seasons (`bond_years = 16.0`) `natal_bond_pct == 20.0`, and the beast is eligible to advance to `min(4, owner.realm_index + 1)`; **AND WHEN** the Natal beast is released or dies, **THEN** `is_natal` clears, owner gains `+15` Heart Demon, and owner's current `tu_vi` decreases by `10%` (floored at `0`).
- **AC-SB-06** [Logic] Rule 6 (Mount Travel Utility). **GIVEN** an owner holding two living `"mount"` beasts (a Qi Refining horse `+15%` and a Core Formation crane `+35%`), **WHEN** computing non-teleport travel speed, **THEN** `travel_speed_pct` receives exactly `+35%` (non-stacking); **AND WHEN** the crane has `injured_seasons > 0`, **THEN** the bonus falls back cleanly to the uninjured horse's `+15%`.
- **AC-SB-07** [Logic] Rule 8, F5 (Spirit Insect Colony Modes & Anti-Arbitrage). **GIVEN** an `insect_brood` item and a free colony slot, **WHEN** `hatch_insect` runs, **THEN** `1` season passes and a Tier-0 colony (`count = 20`, `mode = "breed"`) is added to `Character.insect_colonies` with `0` rows added to `WorldDB`'s `"people"` table; **WHEN** ticked in `breed` mode with sufficient stones and diet materials, **THEN** `count` grows by `max(1, floor(count × g_breed))` and stones book to `burn_craft`; **WHEN** switched to `maintain`, **THEN** `0.35×` stones and `0` materials are spent and `count` stays unchanged; **WHEN** switched to `dormant`, **THEN** `0` cost is paid, `deploy_count` compiles as `0`, and without an active `beast_pen` `count` decays `-5%` per season only after `8` consecutive dormant seasons (floored at `1`); **AND WHEN** `disband_colony` runs, **THEN** `0` spirit stones and `0` materials are refunded.
- **AC-SB-08** [Logic] Rule 8, F2, F5 (Devouring Evolution & Swarm Sovereign). **GIVEN** a Tier-0 colony with `count = 150 >= evolve_min_count[0] (100)` and required species-diet materials + `burn_craft` fuel, **WHEN** `evolve_swarm` runs and succeeds, **THEN** `1` season elapses, `tier` becomes `1`, `count` becomes `max(10, floor(150 × 0.20)) = 30`, `evolve_insight_pp = 0`, and the Swarm Sovereign awakening roll executes; **AND WHEN** `evolve_swarm` fails, **THEN** `tier` stays `0`, `count` becomes `floor(150 × 0.60) = 90`, and `evolve_insight_pp += 10` (capped at `30`).
- **AC-SB-09** [Logic] Rule 5, F1, F4, F5 (Cross-Realm `+1` Safeguards & Overload Trim). **GIVEN** a Foundation Establishment owner with a Core Formation (`+1`) Natal Beast at `loyalty = 55`, **WHEN** compiling combat and ticking a season, **THEN** the beast does not deploy (`loyalty < 60`), loses `-5` loyalty (floored at `50`), and incurs `2.5×` seasonal feed; **AND GIVEN** two deployed colonies whose combined load exceeds `B_swarm`, **WHEN** `FighterCompiler` compiles the fight, **THEN** `N_deploy` is trimmed deterministically in reverse colony order until `Σ load_i <= B_swarm` without mutating saved preferences; **AND GIVEN** a `+1` realm colony in `breed` mode that cannot pay seasonal upkeep, **THEN** `0` partial resources are consumed, `count = max(1, floor(count × 0.85))`, and owner gains `+5` Heart Demon.
- **AC-SB-10** [Integration] Rule 9, F3, F5 (Combat Compilation & Dual-Engine Parity). **GIVEN** a cultivator owning authored bird beast `tieu_loan` (`tags: ["bird", "luan", "companion"]`) and deploying `100` Tier-2 Iron-Gnaw Beetles (`phe_thiet`), **WHEN** compiled and fought across both GDScript `fight.gd` and Python `engine.py` with the same seed, **THEN** both engines produce identical logs and outcomes, both companions satisfy `0 < c_comp <= 1.0` and `cd >= 0.5 s`, `tieu_loan` triggers `[bird]` authored `combat_effects.json` hooks, and `phe_thiet` triggers its `S_N`-scaled ward-drain and Metal debuff on-hit payload.
- **AC-SB-11** [Logic] Rule 10, F6 (Post-Fight Attrition/Injury & `companion_health_pct`). **GIVEN** a real fight with `1` active beast and `200` deployed insects: **WHEN** the owner wins with `ending_hp / H_max = 0.60`, **THEN** `0` insects are lost and `0` beasts are injured; **WHEN** the owner flees with `companion_health_pct = +60` (`V_mit = 0.625`), **THEN** exactly `floor(200 × 0.20 × 0.625) = 25` insects are lost (`N_after >= 1`) and beast injury rolls at `31.25%` on the deterministic keyed stream; **WHEN** the same fight runs inside `RatingService` or a friendly spar, **THEN** `0` attrition and `0` injury occur; **AND WHEN** `tend_beast` runs on an injured beast, **THEN** `1` season elapses, `injured_seasons` clears to `0`, and `loyalty` rises `+15`.
- **AC-SB-12** [Integration] Rule 4 (Cave Abode `beast_pen` Two-Step Pre-Guard). **GIVEN** a Cave Abode with an active Level-3 `beast_pen`, **WHEN** the owner is at home (`location_id == home_id`, `not left`), **THEN** `pen_eff == 3`, granting `+36%` beast growth and insect breeding, `+12` `taming_success` for advancement/evolution, `+0.09` raw feed-discount share, `0` dormancy decay, and `+1` colony slot, with build/upkeep paid via `MapWorks` (zero `burn_abode` line); **AND WHEN** the owner leaves home (even with Capability `#14`), **THEN** the two-step pre-guard returns `pen_eff == 0` for growth/evolution/feed bonuses.
- **AC-SB-13** [Integration] Rule 11 (Capabilities `#16`/`#17` & Modifier Keys). **GIVEN** a cultivator holding both Capability `#16` and Capability `#17` plus a Natal Beast, **WHEN** evaluating capacity and combat compile, **THEN** Cap `#16` adds `+2` Beast Slots, loyalty floor `30`, `+50%` `swarm_control_pct`, and `+1` Colony Slot; Cap `#17` raises the Natal Beast's `base_share` from `0.5` to `1.0` and adds `+20` `companion_power_pct` while holding the realm ceiling strictly at `owner.realm_index + 1`.
- **AC-SB-14** [Integration] Rule 2, 10 & Edge Cases (Action Guards, Tribulation Isolation, Authored Cast & Save/Load). **GIVEN** a blocking modal event, **WHEN** the player attempts `advance_beast` or `evolve_swarm`, **THEN** refused with `{ok: false, reason: "event_waiting"}` (while Foreseen/Ambush Fight Preparation deployment toggles remain allowed); **GIVEN** a multi-wave Heavenly Tribulation, **WHEN** completed, **THEN** F6 runs once post-run on `(tribulation_id, "beast_injury")` leaving outer world `rng` unchanged (`AC-TK-20`); **AND GIVEN** all `21` authored beasts in `world_history.json` plus `2` player Insect Colonies, **WHEN** saved and reloaded via `Save/Load` (`#5`), **THEN** all fields round-trip identically with `0` schema errors.
- **AC-SB-15** [UI] UI Requirements & Art Bible Alignment. **GIVEN** an open `BeastsWindow` with `1` unpainted Spirit Beast and `1` Spirit Insect Colony, **WHEN** rendered at `1280×720` and `1920×1080`, **THEN** the unpainted beast displays explicit `PlaceholderArt`, all slots/budget/feed/odds figures render as crisp printed UI text with hover `Breakdown` tooltips, and no status badge relies on color alone (verified by retained screenshot in `production/qa/evidence/`).

## Open Questions

| # | Question | Owner | Target Resolution |
|---|---|---|---|
| 1 | **Provisional Market (`#20`) sourcing for `beast_egg` & `insect_brood`:** exact regional specialty-shelf weights, auction availability, and price bands for starter eggs and rare broods (keeping living beasts and bred colonies non-marketable). | `economy-designer` | Market (`#20`) GDD |
| 2 | **NPC Insect Swarms in `BuildGenerator` (`#24`):** whether selected authored cast or generated `ngu_thu` NPCs carry preset Insect Colonies in Phase C (default: player + authored 21 beasts first, NPC swarms opt-in later, matching Formations `npc_use: false`). | `systems-designer` | NPC Build Generation (`#24`) GDD |
| 3 | **Cross-system back-links owed:** update `modifiers.md` (document repurposed `companion_health_pct` Vitality/Endurance, activate `beast_slots` & `taming_success`, register `swarm_control_pct`), `combat.md` (remove `provisional` on Spirit Beasts), `dao-do.md` (replace `#16` provisional text), `cave-abode.md` (add `beast_pen` row), and `travel-map.md` (cite `mount` Formula D hook). | `game-designer` | Holistic `/consistency-check` + `/review-all-gdds` pass |
| 4 | **Non-combat Spirit Insect secondary yield (optional future expansion):** whether specific species (e.g., Frost-Silk Worm *Hàn Tằm*) should ever spin a minor seasonal crafting material at high tiers, or remain purely combat/build engines (current recommendation: pure combat/build engines so `#19` never undermines `#14`/`#45` resource sites). | User | Post-Phase C playtest |
