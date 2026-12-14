# Gameplay Polish Council — Audit #02: Min-Maxing RPG & PoE Buildcraft

- **Reviewer:** `@playtester-rpg` (Hardcore Min-Maxing RPG & Path of Exile Buildcraft Playtester)
- **Audit Target:** Live `HEAD` (`64b8fa496`, post-Dec-13 Waves A–C)
- **Date:** 2026-12-14
- **Standing Rulings Observed:** Builds are the game (PoE-style modifier stacking + enablers); limitless scaling (no arbitrary numeric caps); slightly OP builds are fine (no nerf/rebalance churn loops); weak `tan_tu` start intended; sustain is king; pure auto-replay; no spatial/weather/multi-fighter combat.

---

## Executive Diagnosis

### What Waves A–C Already Elevated to 9–10/10 (Do Not Break)
- **Engine & Parity Foundation:** `StatSheet`, `FighterCompiler`, `BuildFileCompiler`, and `BuildPreflightAnalyzer` (now aligned on `> 0.0` purity root gates) compile 754 named items (`0` missing in `combat_library.json`, `0` missing effects in `combat_effects.json`, `0` empty `reserve_arts`), 173 sets (`0` slot conflicts, `0` `not_run` set bonuses), 8,066 Đạo Đồ nodes (`0` pending notables), and 301 Dao Ways cleanly.
- **Main-Tree Planning & Respec Ergonomics:** `DaoDoScreen` supports shortest-path multi-node planning (`_plan_route`), live `GameQuery.build_delta()` (`Δ Power`, `matched_art_count`, `unmatched_mods`), concave subtree respec + `Tẩy Mạch Đan`, `DaoDoMastery.unallocate_mastery()`, within-Way node respec, and `SideTree` active-loadout gating with ownership-loss auto-refund.
- **Sustain Telemetry & Dynamic Way Engine:** `GameQuery.combat_sustain_telemetry()` exposes L1–L5 saturation and Qi regen/burn/OOM timing, and `DaoWay` now scores all 301 Ways dynamically against equipped gear, arts, and masteries.

### Where PoE Buildcraft & Itemization Still Break Down on Live `HEAD`
1. **Crafting-to-Build Traps:** Elevating a Grade-2 artifact to Grade-3 (`temper_elevate`) permanently skips Masterwork Art generation, while `masterwork_authored_art()` ignores weapon/gear type for 31 of 32 bases (a Fire Flying Sword has only a 5.7% chance to roll a sword art).
2. **Half-Wired Ergonomics & Blind-Buy Screens:** The backend already builds full PoE2 `ItemCard` + `compare` (`build_delta`) payloads for Auctions and NPC Barter, yet `AuctionHouse` and `BarterWindow` discard `card` completely; `query_market.gd` omits `EquipSlots.EXTRA` (blinding Ward Gear & Utility comparisons); `RefiningWindow` Blueprints/Upgrades show zero `build_delta`; and `WayGraphView`/`SideTreeView` plan completely blind compared to the main Đạo Đồ.
3. **Ghost Stats & Unwired Plumbing:** Pre-rework `than_thuc_cost_pct` has `0` runtime readers yet still sits on Side-Trees and 6 Dao Ways; `focus_category` Way attunement (`dao_way.gd:93`) has `0` external callers; 18/19 `K` Dao Way capstones remain `not_run: true`; and 10 named-item `not_run` effects lack both runtime hosts and UI badges.
4. **Late-Game Itemization & Chase Ceiling:** Rolled artifacts still cap out at 10 flat non-scaling affixes (with jewelry restricted to 7 non-offensive utility mods), **168/173 sets (97.1%)** have zero craftable pieces and zero rumor/target-farm loops, `0/95` Cluster Masteries have mechanical hooks, `Thể Tu` has `0` Thiên-tier manuals, and Đạo Đồ damage conversion is 100% `physical>fire`.

---

## Findings Ledger (`P0` – `P3`)

### P0 — Critical Buildcraft Traps, Broken Upgrade Loops & Blind-Buy Ergonomics

#### [P0-1] `temper_elevate` (Grade 2 → 3) Permanently Omits Masterwork Arts & `masterwork_authored_art()` Ignores Base Type for 31/32 Bases
- **Category:** `Gameplay` | **Effort:** `S`
- **Verified Evidence:**
  - `src/gameplay/items/item_factory.gd:394-400` — Freshly forged Grade-3/4 combat artifacts automatically roll `item["arts"] = [mw_art]` via `masterwork_authored_art()`.
  - `src/gameplay/crafting/refinery.gd:2777-2816` (`temper_elevate`) — Elevating a Grade-2 artifact to Grade-3 (`2.5×` fuel, full materials, permanently sets `item["bound"] = true`) increments `grade`, appends 1 affix, and calls `_items.recompute_artifact_stats(item)`, **never rolling `item["arts"]`**! Elevating Grade-3 → Grade-4 likewise never upgrades a Grade-3 `part_common` art into `part_authored`.
  - `src/gameplay/items/item_factory.gd:447-473` — `masterwork_authored_art()` ONLY filters by weapon type when `base_id == "con"` (Staff). All 31 other bases pull uniformly from `part_authored_pool(element)`: on live `combat_library.json`, a Grade-3/4 Flying Sword (`phi_kiem`) has only a **5.7% (`8/140`)** chance of rolling a `sword` art for Fire, **4.3% (`7/163`)** for Water, **3.7% (`7/189`)** for Wood, and **5.5% (`8/146`)** for Earth — far more likely to roll a `ward` (`22–29` arts) or `heal` (`11–31` arts), with zero Tempering mechanism to re-roll a mismatched art.
- **Player Impact:** Investing huge materials + `2.5×` fuel to elevate a cherished Grade-2 Natal or custom weapon permanently bricks it out of the Masterwork Art system, while crafting a Grade-4 elemental Flying Sword feels like an off-class lottery that routinely hands you a Ward or Song art.
- **Concrete Polish Proposal:**
  1. In `refinery.gd:2798-2807`, when `target_grade >= 3` and `item.get("arts", []).is_empty()` (and `attack > 0 or defense > 0`), roll `masterwork_authored_art()` onto `item["arts"]`; when elevating `3 -> 4`, upgrade any `part_common` art to `part_authored`.
  2. In `item_factory.gd:447-468`, map base IDs/roles (`phi_kiem → sword`, `thuong/mao/tien_tieu → spear/pierce`, `cung → bow`, `giap/dao_bao/thuan/chuong → ward/body`, `cam/sao_do → song`, `an/but_long → seal`, `co/ky/ban_tinh → formation`) to prefer tag-matched arts in `part_authored_pool(element)` (falling back to element pool only when empty).
  3. Add an optional Mode-A Refining toggle (or catalyst) to re-attune a rolled Masterwork Art on Grade-3+ custom items.

#### [P0-2] `AuctionHouse` & `BarterWindow` Discard Pre-Built PoE2 `ItemCard` + `build_delta` Comparisons (Plus Extra-Slot & Refining Blueprint Blind Spots)
- **Category:** `Both` | **Effort:** `S`
- **Verified Evidence:**
  - `src/gameplay/session/query_market.gd:847` (Auction lots) and `:1090` (NPC Barter offers) ALREADY call `ItemCard.build(gd, it, lctx/n_ctx)` with `_market_card_ctx()` (`:1217-1256`), computing full PoE2 `ItemCard` + `compare` (`Δ Power`, ATK/DEF, mod matches, set progress, effects, arts).
  - `src/ui/windows/auction_house.gd:945-1014` and `src/ui/windows/barter_window.gd:1200-1230` have **0 references** to `lot["card"]` / `it["card"]` / `ItemCardView.build_compare()`. Players bidding tens of thousands of LT at Grand Auctions or trading rare gear with elders see only plain `ItemFactory.describe()` text + price appraisal — no `Δ Power`, no mod-match count, no set-piece progress!
  - `src/gameplay/session/query_market.gd:1239-1255` — `_market_card_ctx()` ONLY iterates `EquipSlots.base_slot_names(gd)` (`weapon`, `armour`, `ring`, `necklace`), omitting `EquipSlots.EXTRA` (unlike Inventory at `game_query.gd:2732`). Every **Ward Gear** (`chuong`, `thuan`, `kinh`, `dang`) and **Utility/Formation Flag** (`ho_lo`, `ky`, `co`, `ban_tinh`) gets `compare = {}` across Market, Auction, and Barter.
  - `src/ui/windows/refining_window.gd:1940-2035` (`TAB_BLUEPRINTS`) and `query_refining.gd` — Inspecting a craftable Named Blueprint or Tier Raise/Elevate target shows **0** `build_delta` / `ItemCardView.build_compare()` preview before committing a full season and rare materials.
- **Player Impact:** The three highest-stakes gear-acquisition moments in the game (Grand Auctions, Elder Barter, Named Forging) strip away the exact PoE upgrade-evaluation tooling that Inventory and Market already enjoy.
- **Concrete Polish Proposal:**
  1. Wire `lot.get("card")` and `entry.get("card")` directly into `AuctionHouse` (Current Lot Card + hover tooltip) and `BarterWindow` (item tooltips + selection detail) via `ItemCardView.build_header/build_compare/populate_body` (`S`).
  2. Extend `query_market.gd:1239` to fall back to `EquipSlots.EXTRA` (comparing against weakest active extra-slot piece or showing `+New Extra Slot` when capacity is open) (`XS`).
  3. Add a compact `Δ Power · Set X/Y · N matched arts` compare strip to `RefiningWindow` Tab 2 (Blueprints) & Tab 3 (Tier Raise / Grade Elevate) using a pure-peek `GameQuery.build_delta` hypothetical swap (`S`).

#### [P0-3] Ghost Stat `than_thuc_cost_pct` (`0` Runtime Readers) Still Consumes Points in Side-Trees & 6 Dao Ways + 10 Unbadged `not_run` Named-Item Effects
- **Category:** `Gameplay` | **Effort:** `XS–S`
- **Verified Evidence:**
  - `src/gameplay/items/equip_slots.gd:5` — *"Every slot is free: no piece costs thần thức."* Repo-wide scan across `src/` and `native/` confirms **0 runtime readers** of `than_thuc_cost_pct` (only a search alias at `dao_do_screen.gd:120` and stat labels).
  - Yet `assets/data/dao_do_side_trees.json:2035` (`item_blade` apex `Awakened Sword Spirit`, `+5.0` supposed downside) and `:2375` (`item_vessel` node `grace_2`, `-4.0` supposed perk!) plus **11 mod entries across 6 Dao Ways** in `assets/data/dao.json` (`kim`, `ky_craft`, `ngoc`, `thai_hu`, `than_niem`, `thue_cost`) still allocate `than_thuc_cost_pct`. Spending 1 Side-Tree point on `item_vessel:grace_2` or 2 Dao Way points on those nodes produces literally zero effect.
  - `assets/data/items_named.json` × `combat_effects.json`: **10 named items** (`chc-first-weave-robe`, `ln-old-bronze-lamp`, `ln-thawing-brazier`, `ls-false-cloud-seal`, `mf-peach-spring-painting`, `td-clear-sound-zither`, `td-pine-heart-censer`, `tv-well-field-seal`, `ct-tuyen-co-nghi`, `hs-vien-anh-cham`) carry `not_run` out-of-fight effects with **0 GDScript runtime hosts** anywhere in `src/gameplay/` and **0 UI badges** in `ItemCardView` (unlike `WayGraphView`).
- **Player Impact:** Pure buildcraft trap: players pay irreversible or scarce points for a deleted mechanic, or chase named uniques for out-of-fight effects that never fire.
- **Concrete Polish Proposal:**
  1. Replace every `than_thuc_cost_pct` entry in `dao_do_side_trees.json` and `dao.json` with a real live stat (`than_thuc_pct`, `art_cost_pct`, or `ward_efficiency_pct`) and remove the dead label/alias (`XS`).
  2. Badge `not_run` named-item effects in `ItemCardView` immediately (`XS`), or wire compact out-of-fight hooks (e.g., `+5%` clue/ruin bonus for `Flame Leans`/`Compass Sense`/`The Dipper Guides`, `+3%` seclusion speed for `One Stick of Listening`) (`S`).

---

### P1 — High-Impact Buildcraft Depth, Chase Loops & Theorycrafting Ergonomics

#### [P1-1] `focus_category` / Sect-Stele Way Attunement Is 100% Unwired (`dao_way.gd:93`) & 18/19 `K` Way Capstones Remain Dead (`not_run: true`)
- **Category:** `Gameplay` | **Effort:** `S` (Attunement) + `M` (18 Capstones)
- **Verified Evidence:**
  - `src/gameplay/dao/dao_way.gd:93, 1965, 2277, 2366, 2470` — The dynamic 301-Way affinity scorer ALREADY implements `focus_category: String = ""` with `DEFAULT_FOCUS_CATEGORY_WEIGHT = 4.0`. However, `src/gameplay/session/game_session.gd:6419-6440, 8565` passes `""` on every glimpse roll and reroll, and `src/ui/dao_do/way_glimpse_modal.gd` exposes **0** category-focus controls.
  - `assets/data/dao.json` × `assets/data/combat_effects.json`: **644 / 5,468** Way effect links across **272 / 301** Ways are still `not_run: true`, including **18 non-Avatar `K` capstones** (`dan/Every Pill Is Perfect`, `kim/Living Arsenal`, `ky_craft/Everything Carried Is Self-Made`, `ky_craft/Heaven's Craftsmanship`, `ky_craft/Hands Stained with Ink`, `huyet/Bloodline Sovereign`, `kiep/Heaven's Gambler`, `nghich/Rewrite Fate`, `menh/Heaven's Secret`, `tieu_dao/Carefree Immortal`, `tieu_dao/Wanderer of Heaven and Earth`, `hong_tran/Cultivated among Mortals`, `hong_tran/Every Bond a Root`, `hieu/Lineage Blessing`, `su/The Student Surpasses You`, `tam/Ask and Be Answered`, `than/The Faith Never Fades`, `thau/Wondrous Hand`). `src/ui/dao_do/way_graph_view.gd` confirms `OUT_OF_FIGHT_LIVE_EFFECTS` has only 3 entries (`Innate Understanding`, `The Avatar Walks`, `Every Move Was Planned`), and repo-wide search across `src/gameplay/` returns **0 callers** for all 18 capstones.
- **Player Impact:** Warning badges stop players from getting blindsided, but entire signature fantasies (*Sword Arsenal*, *Master Alchemist*, *Self-Made Refiner*, *Heaven's Gambler*, *Bloodline Sovereign*) still culminate in stat-stick capstones whose headline rules do nothing; meanwhile players cannot even use the already-coded `focus_category` bias to steer their once-per-realm Way glimpse toward their archetype.
- **Concrete Polish Proposal:**
  1. Wire `focus_category` in `GameSession` + `WayGlimpseModal` (let the player pick 1 of the 10 `VALID_CATEGORIES` before spending their realm glimpse reroll, or attune a category at a Sect Stele/Đạo Đồ screen prior to breakthrough) (`S`).
  2. Wire live GDScript/combat rules for the **18 dead `K` capstones** (starting with the highest-fantasy buildcraft apexes: `Living Arsenal`, `Every Pill Is Perfect`, `Everything Carried Is Self-Made`, `Heaven's Craftsmanship`, `Bloodline Sovereign`, `Heaven's Gambler`, `Rewrite Fate`) (`M`).

#### [P1-2] Rolled Artifact Affix Drought (10 Flat Non-Scaling Affixes; Jewelry Restricted to 7 Utility Mods) & Zero Target-Chase for 168/173 Sets
- **Category:** `Gameplay` | **Effort:** `M`
- **Verified Evidence:**
  - `assets/data/items_artifacts.json` + `src/gameplay/items/item_factory.gd:51-57` — `_roll_affix_entry()` rolls raw `rng.randf_range(a.min, a.max)` with **zero tier scaling** (`T0 Pháp khí == T4 Tiên khí phỏng chế`). Only **10 affixes** exist across the entire itemization system, and 3 (`liet`, `kien`, `nguyen_to`) have `exclude_roles: ["ring", "necklace"]`, leaving **rings and necklaces with ONLY 7 utility/defensive affixes** (`than_thuc_pct`, `cultivation_speed_pct`, `khi_huyet_pct`, `dan_doc_resist_pct`, `tam_ma_resist_pct`, `khi_van`, `resist_pct: physical`) — zero offense, crit, cast speed, Qi regen, resist pen, ward efficiency, stack effect, or companion power!
  - `assets/data/items_sets.json` × `assets/data/items_named.json` — All **173/173** sets consist exclusively of named items, and **168/173 (97.1%) have 0 craftable pieces** (`all_craft = 5, any_craft = 5, zero_craft = 168`). There is **0** Set Rumor Tracking or Codex target-lead system anywhere in `src/` to hunt missing sibling pieces.
- **Player Impact:** Crafted/dropped non-named rings and necklaces feel completely homogeneous across a 1,000-year life, late-game Refining (T3/T4) fails to excite on affix rolls, and finding 1/3 of an iconic set creates a frustrating dead end with no agency to pursue the rest.
- **Concrete Polish Proposal:**
  1. Expand `items_artifacts.json` affixes from 10 → ~24 build-relevant stats (crit chance/damage, art speed, Qi regen, ward efficiency, pierce/resist pen, stack effect/duration, companion power, elemental `attack_pct`/`resist_pct` valid on rings/necklaces) mapped cleanly into `crafting_refining.json:f4_element_affixes`, with gentle tier scaling (`[1.0, 1.15, 1.35, 1.6, 1.85]`) (`M`).
  2. Add **Set Rumor Tracking**: once a player owns ≥1 piece of a set (or unlocks it in Codex), enable a 1-click **"Inquire About Sibling Pieces"** action at Markets/Thiên Cơ/Taverns that spawns a `Discovery` rumour or flags the holder's region/upcoming auction (`M`).

#### [P1-3] Theorycrafting Asymmetry: `build_delta` Works on Main Đạo Đồ (`dao_do_screen.gd:276`), But Dao Ways & Side-Trees Plan Blind
- **Category:** `Both` | **Effort:** `S–M`
- **Verified Evidence:**
  - `src/gameplay/session/game_query.gd:9658-9755` (`build_delta`) evaluates ONLY `{pending_nodes, pending_masteries}` and `{equip}`.
  - `src/ui/dao_do/way_graph_view.gd` and `src/ui/dao_do/side_tree_view.gd` have **0** `build_delta` / `matched_art_count` / `Δ Power` / `Δ Qi OOM` hooks — despite Dao Way nodes costing `2` shared points each and Side-Trees hosting scoped combat multipliers that can go dormant or miss art tags.
- **Player Impact:** Planning main-tree nodes feels like *Path of Building* (`+4.2% Power · 3 matched arts · 0 unmatched`), then switching to the **The Way** or **Side-Tree** tab immediately strips away all live impact feedback right where point costs are highest.
- **Concrete Polish Proposal:**
  1. Extend `GameQuery.build_delta()` to accept `{pending_way_id, pending_way_nodes}` and `{pending_side_tree_id, pending_side_ranks}` (`S`).
  2. Render the exact same live plan-delta bar (`Δ Power`, `matched arts`, `unmatched mods`, `Δ Qi OOM`) in `WayGraphView` and `SideTreeView` (`S`).

---

### P2 — Archetype Depth, Synergy Discovery & Crafting-to-Build Polish

#### [P2-1] Endgame Archetype Holes: `0` Thiên-Tier Body Manuals, `0/95` Mechanical Cluster Masteries, Monoculture `physical>fire` Conversion, & 5 Blueprint-Less Bases
- **Category:** `Gameplay` | **Effort:** `M`
- **Verified Evidence:**
  - `assets/data/items_cong_phap.json` — `body` (`Thể Tu`) manuals: `T0: 3, T1: 5, T2: 1, T3: 0` (**zero Thiên-tier Body manuals!**); variant T3s have only `1` each for `am`, `loi`, `quang`, `hon_don`.
  - `assets/data/dao_do_masteries.json` — All **95 options** across the **19 Cluster Mastery groups** grant pure flat stat bumps (`0/95` have an `effect` or mechanical rule).
  - `assets/data/dao_do_map.json` — Out of 8,066 nodes, only **6 nodes** (`#2758, #2760, #2761, #2763, #2767, #2791`) grant `convert_pct`, and **all 6 are `physical>fire`**. `dao.json` has `0` `convert_pct` mods; `items_named.json` has `1` (`fire`).
  - `assets/data/items_named.json` × `items_artifacts.json` — 5 of 32 artifact bases (`loi_truong`, `ban_tinh`, `but_long`, `quat_so`, `keo_cat`) have **0** craftable named blueprints.
- **Player Impact:** Pure Body cultivators hit a progression ceiling at Địa-tier; PoE-style damage-conversion theorycrafting is locked almost exclusively to `physical>fire`; and Cluster Masteries feel like extra travel nodes rather than build-defining pivots.
- **Concrete Polish Proposal:**
  1. Author 2–3 T3 Body (`Thể Tu`) manuals + 1–2 extra T3 manuals for `loi`/`am`/`quang`/`hon_don` (`M`).
  2. Upgrade 1 headline option per Cluster Mastery group (19 options total) with a compact engine-native mechanical trigger/rule (e.g., `stack_grant`, conversion, ward-on-crit, Qi-on-block) (`M`).
  3. Add 3–4 non-fire conversion notables (`physical>cold`, `physical>lightning`, `physical>force`, `element>chaos`) in matching Đạo Đồ sectors + 1 craftable blueprint each for the 5 orphaned bases (`S`).

#### [P2-2] Thin Combat Consumable Buildcraft (3 Slotted Talismans, 5 Fight-Prep Talismans, 0 Qi Belt Pills) & Home-Only Cave Abode Array Disconnect
- **Category:** `Both` | **Effort:** `S–M`
- **Verified Evidence:**
  - `assets/data/crafting_talismans.json` — Only **3** `slotted_combat` talismans (`hoa_cau`, `kim_cuong`, `thanh_tam`) and **5** `fight_prep` talismans (`liet_hoa_phu`, `canh_kim_phu`, `doc_sat_phu`, `thiet_cot_phu`, `huyen_thuan_phu`), leaving Water/Ice/Thunder/Wind/Soul offense and Drain/Soul/Curse defense unrepresented.
  - `assets/data/items_recipes.json` — Out of 35 alchemy recipes, only **2** (`hoi_xuan_dan`, `sinh_co_tao_hoa_dan`) are `heal_pct` and **0** restore Linh Lực (Qi) on the Combat Belt, despite sustain/Qi being the true life bar!
  - `assets/data/crafting_formations.json` + `src/gameplay/crafting/formations.gd:268` — **10 of 12** Cave Abode arrays are `applies: "home"` (including `ho_son` Defense, `an_vu_tran` Stealth, `tinh_tam_tran` Heart Demon Resist, `dan_van_tran` Pill Potency); only `thanh_moc` and `ngu_thu_vien` apply globally without Capability #14.
- **Player Impact:** Talisman crafters and alchemists have limited build-tailoring levers for non-Fire/Metal/Wood archetypes, and players invest heavily in Cave Abode arrays without clearly realizing `ho_son`/`dan_van_tran` turn off the instant they travel to a Secret Realm or Tournament.
- **Concrete Polish Proposal:**
  1. Add 1–2 Combat Belt Qi-recovery elixirs (`Hồi Linh Đan` / `Tụ Nguyên Đan`, tuned cleanly to sustain rules) and 4–5 missing elemental/defensive Prep & Slotted Talismans (`S–M`).
  2. Badge `Home Only` vs `Global (Always Active)` prominently on every array card in `AbodeScreen` (plus live dormant indicator when away from home without Capability #14) (`XS–S`).

#### [P2-3] Spirit Beast & Insect Build Transparency (`BeastsWindow` Missing Effective Combat Share & Element-Stack Synergy Readout)
- **Category:** `Game Feel` | **Effort:** `S`
- **Verified Evidence:**
  - `assets/data/creatures_linh_thu.json` — Multi-beast scaling applies `beast_base_share: 0.35` and `multi_beast_share_mults: [1.0, 0.75, 0.55]` (`floor: 0.45`). All 8 Beast families and 8 Insect species apply specific elemental buff/debuff stacks or Qi-burn/shield/heal hooks on `hit_landed`.
  - `src/ui/windows/beasts_window.gd:1380, 1832, 2127` — Displays `Pack Resonance` pills cleanly, but shows **0** effective `multi_beast_share` multiplier, **0** compiled combat contribution (`companion_power_pct` total), and **0** synergy callout telling the player which of their slotted arts/notables consume that beast/colony's elemental stacks!
- **Player Impact:** Running a 2nd or 3rd beast silently hits a `75%`/`55%` share penalty without explanation, and players cannot easily see which Beast family or Insect colony feeds their specific elemental/stack build.
- **Concrete Polish Proposal:**
  - Add a compact **Combat Synergy Strip** per companion in `BeastsWindow` showing: active share multiplier (`100% / 75% / 55%`), effective `companion_power_pct`, hook summary, and matching slotted arts/notables (`"Feeds 3 of your Ice/Debuff arts"`) (`S`).

---

### P3 — Post-Launch / Deep PoE Ergonomics

#### [P3-1] Loadout Snapshots / Build Export & Long-Tail `not_run` Way Minors (`625` nodes)
- **Category:** `Both` | **Effort:** `M–L`
- Allow players to save/swap 2–3 named **Build Loadout Profiles** (Equipment + Công Pháp + Formation Preset) for pivoting between Tribulation, Duel, and Cultivation setups, plus a deterministic build-code export for theorycrafting; gradually convert the remaining ~625 non-capstone `not_run` Way minor flavor nodes post-launch.
