# Item Database & Generation

> **Status**: In Review (design-review 2026-11-10: NEEDS REVISION, 3 blocking; answers and fixes applied the same day, see `reviews/item-database-review-2026-11-10.md`; confirming re-review 2026-11-10 answered and fixed the same day, see `reviews/item-database-rereview-2026-11-10.md`). D2 applied 2026-11-08: the role tags `ward` and `body` are now `ward_gear` and `body_gear`. **2026-11-12:** rule 20 (named items) expanded with user decisions (copies by rarity, the same plain-modifier budget as a rolled artifact, four sources), Formulas I added, with Edge Cases, Tuning Knobs, AC-ID-88 to 91 and Open Questions 17 to 19. **2026-11-12:** rule 11 (equipping) redesigned with the user: base slots (1 weapon, 1 armour, 2 rings, 1 necklace) cost no thần thức; extra slots take any piece, grow by realm (2 / 3 / 4 / 5 / 6) plus `artifact_slots`, and cost thần thức; `ring` and `necklace` roles and two worn bases added (rule 6, Formulas E). **2026-11-12:** Open Questions 4, 5, 7, 13, 15, 17, 18 closed and 20 partly; **2026-11-13:** 8, 19, 20, 21, 23, 24 closed and 10 narrowed (`named_W_tolerance` 1.05, jewellery affix pool, art power through the gear layers), 22 kept for the harness (user decisions: edible herbs, Lost-item decay, timed effects on the character, rank names, no manual reissue, refining named items up, unique items return, the robe). **2026-11-12:** rule 21 added (user decisions): weapons give attack arts, armour and ward gear ward arts, rings, necklaces and utility an Effect or modifiers and optionally a reserve art; every rolled weapon and ward piece gives its base's common art; item arts use the art slots; the piece's number powers its art; the rule is a blueprint, and authored exceptions are marked and listed by the lint. **2026-11-13 (with the user):** rule 11 changed: no piece costs thần thức; extra slots are free and thần thức adds more (one per `artifact_slot_sense_step` × `ds_ref`, no cap); the Linh affix gives thần thức % (Formulas D, Edge Cases, AC-ID-12, 41, 42, 43, 80 and Open Question 21 follow).
> **Author**: user + agents
> **Last Updated**: 2026-11-29 (back-links synced from Approved `#16` Artifact Refining, `#18` Talismans, `#19` Spirit Beasts, and `#20` Market)
> **Last Verified**: 2026-11-10
> **Amended 2026-11-25** (user rulings, world-depth pass: `design/world/depth/DECISIONS-2026-11-25.md` groups 1, 4, 6, 8 and 11; proposal `design/world/depth/rules-proposals.md` R7): **the authored cast carries signature items, and named items may form sets** whose pieces count only while worn: 2 pieces give plain Modifiers, the full set a hand-written Effect, and the cast's growing gear list makes a set a growth goal (rules 20f, 20g, 22; Formulas J). The 490 proposed items and 166 sets live in `design/world/depth/**/*.items.json`, unpriced until the item pass. Group 11: the set growth goal binds the cast and NPCs only; the player's slots follow rule 11 (rule 22e, Open Question 26).
> **Amended 2026-11-29** (back-links from Approved `#16` `artifact-refining.md`, `#18` `talismans.md`, `#19` `spirit-beasts.md`, and `#20` `market.md`): **Option A `grade.value_mult` compression** (`[1.0, 1.35, 1.9, 2.8, 4.0]` + `round_half_up()` + `WorldEconomy._calibrate()` re-run; `item.value == V_appraised` with `market.md` F6 `tier2_class_mult = [1.00, 1.20, 1.45]`); **Formation `diagram_manual` base valuation** (`[40, 200, 1200, 6000, 30000]`); **cached reverse set index `ItemSets.set_of(gd, named_id)`**; **8-key `stack_key` / `add_or_merge`** (`kind, template, quality, tier, grade, bound, reserved, origin_market`) with explicit non-merging kinds; **new/updated kinds & `ItemRarity.of()` branches** (`artifact_blueprint`, `talisman_pattern`, `is_phu_bao`, `beast_egg`, `insect_brood`, `storage`); and **standard item lifecycle/provenance flags** (`bound`, `reserved` distinct from `shelf_protected`, `consigned`, `shelf_origin`, `market_bought`, `auction_bought_s`, `destroyed_year`).
> **Implements Pillar**: Power Is Built, Not Given (3); Every Number Is Bounded and Visible (2); Every Season Counts (4)

## Summary

The Item Database is the one record of everything a cultivator can hold: what each item is, how it is generated within
engine budgets, what it is worth and what happens when it is used, equipped or traded. Items fall into four
categories (consumable, equippable, crafting, other), an item may have several, and the action taken decides what it
does. It documents the built item system, adds one shared rarity ladder and equippable roles, and is the foundation
Combat's full fight is waiting on.

> **Quick reference** — Layer: `Core` · Priority: `MVP` · Key deps: `Config, Sim Core, World DB`; soft: `Character Stats, Modifier System, Effects System, Combat Defence & Healing`

## Player Fantasy

A build becomes physical: you find a manual, age a herb for years, refine an artifact, and every number on it is one
step away. A rare find reads as luck you can use, waiting reads as saving, and nothing in the pack is mysterious. See Game Feel.

## Overview

The Item Database is the one record of everything a cultivator can hold, find, trade, craft, wear or use
up: herbs (linh thảo), pills (đan dược), artifacts (pháp khí, pháp bảo), technique manuals (công pháp),
formation diagram manuals (trận đồ), artifact blueprints (đồ phổ), talisman patterns (phù lục đồ), materials,
talismans (phù lục) and Talisman Treasures (Phù Bảo), spirit-beast eggs (thú đản) and spirit-insect broods (trùng noãn),
storage pouches and spatial rings (trữ vật đại, trữ vật giới), treasures, and key items (the Dao Seal, Đạo Ấn, is retired: see rule 3). It
decides what an item *is* (its record and its categories), how new items are *made* (generated within
budgets the engine sets), how an item is *valued*, and what happens when it is *used, equipped, consumed or
traded*. Every other economy system, the crafts, the Market, events and the Way read items through it and
add none of their own rules to a record.

Items are split into four categories: **consumables** (used up when their effect fires), **equippable**
(worn or carried and kept, in slots that grow with realm and divine sense [thần thức]), **crafting** (ingredients and materials
that become something else) and **other** (manuals, keys, clues and whatever fits none of these). An item
may carry **several categories**, so a herb can be crafting and also edible; the rules say which
behaviour wins when they conflict (user decision 2026-11-06). Tags, as in Combat, carry what the
categories do not: element, grade, whether an item is poisonous, a ward, body gear or a key.

For the player, items are where a build becomes physical (Pillar 3): a found manual, an aged herb, a
refined artifact. Time is stored in them (Pillar 4), because herbs gain worth with age and pills
carry a quality. Numbers on items are bounded and visible (Pillar 2): even an item an LLM event invents
gets its value and stats from engine budgets, and is a record in the World Database before the player
sees it. The Item Database must stay deterministic from the seed and cheap enough to hold the world's
history, since a living world of 5,000 cultivators owns a lot of items. Combat's full fight waits on this
system and on techniques, abilities and passives (the Combat GDD's build hold).

## Detailed Design

### Core Rules

Numbers are not set here; named values such as `rarity_max` are defined in Formulas and live in the
`items_*.json` files. Rules marked **(assumption)** are the author's reading and wait for confirmation
(Open Questions).

1. **An item is a record in the World Database `items` table.** Every record has an `id`, a `kind`, a
   `name`, an `owner_id` and the fields its kind adds (herb: `age`, `plot`; pill: `quality`; artifact: `base`,
   `grade`, `tier`, `affixes`; and so on). Its categories, tags and rarity are read from its kind and
   template, not stored on it. The record is canonical: whatever it says is the item. Two facts about
   an item sit on the character instead: the equipped list and nurtured years.
2. **Templates are data; records are instances.** Authored content (herbs, recipes, treasures, the
   technique catalogue, talismans) lives in `items_*.json` and the crafting files, and a record points to
   its template by `template`. **Generated** items (artifacts and common manuals) roll their numbers
   from budgets and store them whole on the record, so a later data change never rewrites an item
   that already exists. A value read through a template follows data changes; a rolled value does not.
   **Change:** materials, treasures and talismans copy `value` onto the record today, and will read it from
   the template instead.
3. **Four categories, and an item may have several** (user decision 2026-11-06).
   - **Consumable:** used up when its effect fires.
   - **Equippable:** worn or carried and kept, in slots that grow with realm and divine sense (thần thức).
   - **Crafting:** an ingredient or material that becomes something else.
   - **Other:** manuals, keys, clues and whatever fits none of these.

   | Kind | Categories |
   |---|---|
   | Herb (`herb`), material (`material`) | Crafting |
   | Pill (`pill`), talisman (`talisman`, including multi-charge `is_phu_bao: true` Talisman Treasures), treasure (`treasure`) | Consumable |
   | Artifact (`artifact`) | Equippable |
   | Technique manual (`cong_phap`), formation diagram manual (`diagram_manual`) | Other |
   | Artifact blueprint (`artifact_blueprint`, `#16`), talisman pattern (`talisman_pattern`, `#18`) | Consumable (0-season learn verb) |
   | Spirit-beast egg (`beast_egg`), spirit-insect brood (`insect_brood`, `#19`) | Consumable (1-season hatch verb) |
   | Storage item (`storage`, `#45` / `#20`: `rarity 1–2` Tier-1 pouches/bags, `rarity ≥ 3` Tier-2 spatial rings; no equip slot) | Other |
   | Đạo Ấn seal (**retired 2026-11-10**: the Đạo Đồ's hidden clusters are gone, so it has nothing to open; generation never makes it, and an old save's keys lose `bound` and sell at their value, with a note) | Consumable and other |

   An item's categories come from its kind and template, and a template may add one. A new category is an
   engine change; a new item or tag is data.

   **Synced kind schemas (2026-11-29 back-links from Approved `#16`, `#18`, `#19`, `#20`):**
   - `artifact_blueprint` (`#16` Rule 6): `{id, kind: "artifact_blueprint", name, template /* = repeatable named_id */, grade (1..3), qty, value, bound, reserved, owner_id}`; repeatable non-unique `"craft"` templates only; stackable under 8-key `stack_key` (Formulas G).
   - `talisman_pattern` (`#18` Rule 6): `{id, kind: "talisman_pattern", name, template_id, tier_hint, is_phu_bao_pattern, rarity (2..6), qty: 1, value, bound, reserved, owner_id}`; non-stacking.
   - `talisman` with `is_phu_bao: true` (`#18` Rule 5d, F5): non-stacking rare Talisman Treasure instance carrying `{tier (2..4), rarity (tier + 2 = 4..6), is_phu_bao: true, sealed_art_id, sealed_element, sealed_l4_pts, charges, max_charges (default 3), maker_id, origin_market, blind_auto_arm (default true)}`; burns to ash and is removed when `charges == 0` (refused by Market when `charges <= 0`). Normal scaled/fixed talismans carry `tier (0..4)` and stack under 8-key `stack_key`.
   - `diagram_manual` (`#17` / `#20` F3): `{id, kind: "diagram_manual", name, diagram_id, grade (0..4), qty: 1, value, owner_id}`; non-stacking; `ItemFactory.diagram_manual` stamps `"value": diagram_manual_base_value[grade]`.
   - `beast_egg` (`#19` Rule 6): `{id, kind: "beast_egg", template, family_id, species, element, realm_index (0..3), rarity (1..5), value, tags, bound, reserved, owner_id}`; uses **`"value"`** (NOT `"base_value"`), canonical Hán-Việt `"element"`, and `"tags": ["companion", "beast", ...family_tags]`; non-stacking.
   - `insect_brood` (`#19` Rule 8): `{id, kind: "insect_brood", template, species_id, element, tier (0..4), start_count (default 20), value, tags, bound, reserved, owner_id}`; uses **`"value"`** (NOT `"base_value"`), canonical Hán-Việt `"element"`, and `"tags": ["companion", "insect", "swarm", species_id]`; non-stacking.
   - `storage` (`#45` Rule 16a / `#20` Rules 3–4, 10): non-stacking, slotless carry-capacity item (`rarity 1–6` → `150 / 400 / 1,000 / 2,500 / 6,000 / 15,000` wt; highest owned counts; `rarity 1–2` pouches/bags trade on Tier-1 stalls, `rarity >= 3` spatial rings route strictly to Tier-2 channels).
4. **The action decides what an item does.** Each category grants actions: a consumable can be *used*,
   an equippable *equipped* and *unequipped*, a crafting item *put in* a craft, and a manual *studied*. Every item can also be *held*, *sold* and
   *given*, unless it is bound (rule 13). The player picks the action, so a herb that is crafting and also
   edible is never ambiguous. **A few herbs are edible** (user decision 2026-11-12, Open Question 4): eaten raw, each gives a weaker effect than the pill it makes, authored at the content pass. An **automatic caller** (the Advisor, a bot, an NPC, an auto-use talisman)
   must name the action it wants, and **an item with more than one category is never used up
   automatically** unless the caller named the consumable action for that very item. Every call passes the item, the
   action and a **caller** (`player` or `auto`) (user decision 2026-11-06). A call with caller `auto` and no action is
   refused and logged as one line in the world event log, naming the caller and the item. Only the behaviour is fixed
   here; the signature is settled in an ADR (Open Question 11). A **planted** herb can be neither sold nor given until it is
   harvested.
5. **Tags carry what categories do not.** A tag is a data string with no behaviour of its own: element,
   role (rule 6), effect (poison, cleanse, ward, key), source. Systems read tags; the Item Database only
   stores them and checks them at load, rejecting any tag that is not defined in data. A tag never
   changes what an item is, only what reads it.
6. **Equippable items declare a role by tags** (user decision 2026-11-06): **weapon**, **ward_gear**,
   **body_gear**, **utility**, **ring** and **necklace** (ring and necklace added 2026-11-12 for the base slots of
   rule 11), and a base may carry several (D2, 2026-11-08: `ward` and `body` were renamed so the
   role tag never clashes with the mode tag `ward`). Weapon, ward_gear and utility default from a base's attack
   and defence (Formulas E); **body_gear**, **ring** and **necklace** are always authored, because numbers cannot tell a
   shield from armour, or a ring from a trinket. Combat reads them: a body_gear piece's defence feeds `a_b` (block and body shield), and every other
   piece's defence feeds `a_w` (ward strength, ward efficiency and gear block up to a = 1), whatever its role (Combat
   Defence & Healing Formulas A0, A2, B, which own the mapping; this system owns only the role tag and the base's
   defence number). Attack feeds offence on any piece, with the base's `damage_type` (default Physical; its element
   stays a tag; user decision 2026-11-10, review D5).
   Rule 11 gives each role the slots it may sit in.
7. **Rarity is one shared ladder; each kind keeps its own detail** (user decision 2026-11-06). Every item
   has a rarity rank from 1 to `rarity_max`. Event budgets are keyed by one rarity cap per realm (Formulas F). Value caps
   (`pill_price_max`, `herb_age_max`, `linh_thach_max`) and the treasure whitelist stay as they are. A kind's own state stays on the kind: herb age, pill quality,
   artifact grade and affixes, technique tier. Each kind maps its own grade or tier onto the rarity
   ladder in data.
8. **Generation: the engine owns every number.** A caller chooses the kind, a rarity or grade inside the
   current budget, an element and an optional flavour name (at most 40 characters). The engine rolls
   everything else, clamps it to the budget, and adds the record to the database before anyone sees it.
   Generation is a pure function of the seeded random stream it is given, the budgets and the data, so
   the same inputs always give the same item.
9. **Value.** Every item has a value in spirit stones (linh thạch) per unit, at least 1, computed by its
   kind: a herb from its base value and equivalents (Formula B), a pill from its recipe price and quality, an artifact
   from its base, compressed Option A grade `value_mult` (`[1.0, 1.35, 1.9, 2.8, 4.0]`) and tier via `round_half_up()`
   (Formulas D — unifying `item.value == V_appraised` for rolled artifacts; named/unique/set artifacts layer `market.md` F6's
   `tier2_class_mult = [1.00, 1.20, 1.45]` and `× (1.0 + 0.15 × is_set_piece)`), a `diagram_manual` from
   `diagram_manual_base_value[grade]` (`[40, 200, 1200, 6000, 30000]`, stamped onto `"value"` by `ItemFactory.diagram_manual` so
   `value_of` is never `1` LT), `beast_egg` and `insect_brood` from their `"value"` field (NOT `"base_value"`: eggs
   `[120, 450, 2200, 12000, 45000]`, broods `[120, 500, 2600, 15000, 60000]`), `artifact_blueprint` from `artifact-refining.md`
   Rule 6, `talisman_pattern` from `talismans.md` Rule 6, `is_phu_bao` Talisman Treasures prorated by
   `round_half_up(full_value · charges / max(1, max_charges))` (`talismans.md` F5), and the rest from data. Value is the price
   input: the Market adds its own margin or Tier-2 channel spread and computes no base value from other fields, though it reads
   rarity, template, set membership (`ItemSets.set_of`) and flags to choose stock and channel.
10. **Stacks and instances.** An item with state that differs per unit (a herb's age, an artifact's
    affixes, a manual's progress, a *Phù Bảo*'s sealed art and charges) is an **instance**: one record per item. An item whose
    units are identical (`pill`, `material`, normal `talisman` with `is_phu_bao != true`, and `artifact_blueprint`) is a
    **stack**: one record with a `qty`. Two stacks merge in `add_or_merge` only when all 8 `stack_key` fields match (Formulas G;
    within the same `owner_id`), and a stack with `qty` 0 is removed. `is_phu_bao: true` instances, rolled/named `artifact`s,
    `herb`s, `cong_phap` manuals, `diagram_manual`s, `talisman_pattern`s, `storage` items, `beast_egg`s, `insect_brood`s and
    `treasure`s never merge. Stackable Tier-2 items (`max_uses` pills, `grade >= 2` `artifact_blueprint`s) split atomically to
    `qty == 1` on Tier-2 market channels (`market.md` Rule 9).
11. **Equipping: base slots and extra slots** (user decisions 2026-11-06, 2026-11-10 review D2, 2026-11-12 and
    2026-11-13). A character wears two kinds of slot, and **no piece costs thần thức to wear** (user decision
    2026-11-13, replacing the per-piece cost of 2026-11-12).
    - **Base slots, the same at every realm** (`equip.base_slots`): **1 weapon, 1 armour, 2 rings, 1 necklace**. The
      weapon slot takes a piece with the `weapon` role, the armour slot a `body_gear` piece, a ring slot a `ring` and
      the necklace slot a `necklace`, so a Qi Refining cultivator can always wear a full base loadout (an item set,
      rule 22, is a different thing).
    - **Extra slots, free like the base slots.** An extra slot takes **any equippable piece** (user decision
      2026-11-12): a second flying sword, a bell, a seal, a gourd, a third ring or a second armour. How many extra
      slots a character has (Formulas D, item slots):
      - `equip.extra_slots_by_realm`: 2 / 3 / 4 / 5 / 6 from Qi Refining to Deity Transformation;
      - **plus one for each full `artifact_slot_sense_step` × `ds_ref[r]` of thần thức, with no cap**, the same shape
        as the ward slots of Combat Defence & Healing rule 6 (user decision 2026-11-13). Thần thức buys reach, not
        upkeep;
      - plus `artifact_slots` (the combined extra-slot sum is floored at `0` so negative `artifact_slots` never reduces the `5` base slots).
    - Extra pieces fill the extra slots in equip order. A piece past the count stays equipped but adds nothing, until
      a slot frees up (the count rises, or an earlier extra piece is unequipped).
    - `artifact_slots` is a Character Stats key (its rule 15; flat, integer, rare in the Modifier System) that adds
      extra slots. Đạo Đồ capability #2 (provisional text in its rule 17), the Way's Kim Đạo (Binh Khố),
      keystones, named items and quest rewards feed it as modifiers.
    - **The one-treasure keystone** (`single_artifact`; the Đạo Đồ's Kim keystone Nhất Kiếm Phá Vạn Pháp; user
      decision 2026-11-13): the base slots work as normal, and **at most one extra piece counts**, the first in equip
      order. That one bonded treasure's power is multiplied by `equip.single_artifact_keystone_mult` (2.5). Further
      extra pieces stay equipped but add nothing.
    - Equipping needs an owned equippable item and a free slot that fits it. The player picks the slot; a call that
      names none fills a fitting base slot first, then an extra slot. Combat and Character Stats decide what a piece
      adds; the Item Database decides whether it is held, worn and counted.
12. **Using a consumable.** The system that owns an item's effect applies it (pills through Alchemy and
    Character Stats, talismans through Combat, treasures through their effect), then the Item Database reduces the
    stack by 1. **A timed effect lives on the character** (user decision 2026-11-12, Open Question 7): it is a line on the character with
    an end time (seasons, or seconds in a fight), held and ended by Character Stats; the used pill's record is gone. A capability may keep a talisman (its Effects System record). Some consumables are spent by their system rather than by hand: a talisman at the
    moment it fires, a breakthrough pill at an attempt. A use that is refused leaves the item untouched,
    as a fourth Tẩy Tủy Đan is kept (a Linh Căn Quả is never refused: with all five elements owned it raises the weakest by 8, past 100 too; Spiritual Roots rule 13). **A use shows its preview first only when it needs a choice
    or cannot be undone** (user decision 2026-11-06): the player must pick something (the Linh Căn Quả element), or the
    effect is permanent or can end the life (a breakthrough attempt, a removal under the rule below). Toxicity is never a
    trigger: Character Stats clamps it at 100 and it only weakens later pills, so it is recoverable; it shows in the result. **A removal that would end a life needs a preview** (Realms rule 14): before the player
    unequips, gives or sells an equipped item, the Item Database asks Character Stats for the resulting
    lifespan cap. If that would end the life it shows the cap and the player confirms; otherwise no
    preview appears.
13. **Protected items & standard lifecycle/provenance flags** (confirmed with rule 12 by the user, 2026-11-06; expanded 2026-11-29 from Approved `#16`, `#18`, `#19`, `#20`). Item records carry standardized lifecycle and provenance flags read uniformly across Inventory, Crafting and Market:
    - **`bound: true`** — personal soul-imprint or non-tradable token: cannot be sold, gifted, bartered, pawned, consigned, or used for `deliver` quests. Authored on templates (copied to the record), stamped permanently on `#15` player-brewed breakthrough pills (`effect.type == "breakthrough"`, `codex-karmic-carryover.md` Rule 4a / `alchemy.md` Rule 9), on `#16` Personal Custom Forging, Named Forging (Bind-on-Forge), Tier Raising, and Affix Tempering Mode B (Bind-on-Reforge), and on `#30` gifted manual copies. Permanent across owner death (becomes Lost at the place of death, never decays, and may still be found, looted or stolen; only selling and giving remain refused). Neither `bound` nor `reserved` stops a player using the item. To clear outgrown soul-imprinted gear without touching quest tokens, `InventoryWindow` exposes a `0`-LT confirmed `Discard / Relinquish` verb strictly for `kind == "artifact" && bound == true` (`artifact-refining.md` Rule 7a).
    - **`reserved: true`** — active crafting escrow (distinct from `shelf_protected: true`): set on partial-stack records split into `#18` *Phù Bảo* `sealing_job.reserved_items` (`talismans.md` Rule 5d, F5). Refused by all outbound Market channels (`sell`, `pawn`, `barter`, `consign`) and NPCs; unflagged and re-merged by `stack_key` on job cancel or `#18`'s load-time `sealing_job == null` orphan sanitizer.
    - **`shelf_protected: true`** — dedicated flag for Cultivation Techniques (`#9`) Rule 18 guaranteed par manuals in Market stock (`market.md` Rule 5). Survives yearly `ensure_stock` refreshes and blocks NPC buy/barter/loot/auction; **never** uses `reserved: true` so it cannot collide with `#18`'s load-time orphan sanitizer. Cleared on player purchase and replaced by `shelf_origin: true` and `market_bought: true`.
    - **`consigned: true`** — active Auction consignment escrow (`market.md` Rule 10; paired with `owner_id = "auction:<auction_id>"` and `consignor_id`). Refused by sell, pawn, barter and duplicate consignment until cancelled or settled.
    - **`shelf_origin: true`** — anti-flip provenance flag stamped on `cong_phap`, `artifact_blueprint`, `diagram_manual` and `talisman_pattern` items bought from Tier-1 Stalls or Sect Libraries (`market.md` Rule 10). Caps Barter/Auction `WTP_mult` at `0.55×` and disables outside-territory *chân truyền* `×1.5` Pawn bonus (looted/quested duplicates carry no `shelf_origin` and stay fully tradable).
    - **`market_bought: true`** — anti-flip provenance flag stamped on non-consumed `cong_phap` manuals bought via Tier-1, Showcase, Barter or Auction (`market.md` Rule 10). Caps Barter/Auction `WTP_mult` at `0.55×` and disables the `×1.5` *chân truyền* Pawn bonus.
    - **`auction_bought_s: int`** — absolute season `S_abs = year × 4 + season` when an item was won at Auction (`market.md` Rule 10). Caps Direct NPC Barter resale `WTP_mult` at `0.80×` while `S_abs - auction_bought_s < 4` seasons, expiring cleanly after 4 seasons.
    - **`destroyed_year: int`** — simulation year an item was permanently removed from circulation (destroyed unique return tracking under rule 20c, black-market absorption of outside-territory forbidden manuals, or expired Showcase carryover in `market.md` Rule 10; aligns `WorldDB` history and Continue-mode Rule 18 checks with `item_factory.gd:195–199`).
14. **Ownership.** An item has exactly one owner at any time: a person, a place (a lost item waiting to
    be found), a Market (stock) or no one. **When an NPC dies** (user decisions 2026-11-06 and 2026-11-13), their
    unbound items go to the first of:
    1. **the killer**, if there is one;
    2. **a close relationship**, while relationships are only master and disciple: the living disciple of the highest
       realm (then stage, then the earlier record), else the living master. A future relationship system (family,
       dao companions, sworn siblings) slots in here;
    3. **the sect successor**, if the dead was in a sect: the living member of the same rank with the highest realm,
       else the nearest rank above, else the nearest rank below (`sects.rank_ladder`: ngoại môn, nội môn, trưởng
       lão, tông chủ). A dead sect leader's successor also takes the leadership;
    4. otherwise the items become **Lost at the place of death**, to be looted there.

    Bound items always become Lost there. The player's own death is outside this order. The system that resolves
    the death (Combat, the Event Engine or the Living World) names the killer and calls the Item Database's
    transfer; today only old age kills NPCs (the Living World), and no path names a killer yet. The transfer itself is
    unchanged by that; the Item Database moves nothing by itself (rule 15). Transfers (buying, selling, giving, looting, finding, theft) change the single
    `owner_id` and are logged as events. An item whose owner no longer exists is a data error, caught
    when the world is saved. **Lost items decay** (user decision 2026-11-12, Open Question 5): an ordinary item that has been Lost at a
    place, untouched, for `lost_decay_years` is removed and logged. Named, bound and reserved items, and items at rarity
    `lost_decay_rarity_max` or above, never decay.
15. **Time moves state only through its owning system.** The Item Database never changes a record on its
    own. A **Planted** herb's age is advanced on the season tick by the Spirit Herb system, and a nurtured treasure's
    years are held and advanced on the character. A harvested herb's age is fixed from then on, carried, stored,
    shelved or pooled, so holding herbs earns nothing *(amended 2026-11-15, Trade Goods rule 10)*. A herb gathered from
    wild ground gets its age when gathered (Trade Goods Formula K: `mature_years · 2^j`, seeded).
16. **Items an LLM event invents are bounded.** An event may ask for an item of a kind, a rarity and an
    element. The engine picks the numbers inside the budget in `events_budgets.json` (a treasure must also be on the
    realm's whitelist), creates and registers the record, and only then lets the narration name it. The narration never changes a record
    afterwards (Pillar 2).
17. **Items explain themselves.** Every derived number on an item (a herb's equivalents, a pill's value, an
    artifact's attack) can be shown as a Breakdown, and `describe` gives a one-line summary of any item
    that names its categories, rarity and value.
18. **Items enter and leave by named routes.** Items enter by generation (events, Market stock, crafts,
    loot, world history, the starting kit) and leave by use, sale, destruction or loss. Frequencies belong
    to those systems; the Item Database exposes counts by kind, category and rarity so the Balance
    Harness can watch inflation.
19. **Data is linted at load.** An unknown kind, a tag not defined in data, a rarity outside
    1 to `rarity_max` and an empty `roles` list are all rejected, so none reaches a record. Defined
    tags live in a new `items_tags.json`, which also holds the existing recipe `effect.tag` strings. The lint also
    checks the affix pool against the Modifier System (review ID-07, D6): every affix key is a catalogue modifier
    priced in W, no rolled affix carries a rare modifier, and Chaos resistance is never in the rolled pool (named
    items only, Combat Damage Types rule 5); resistance affixes are counted in points. **Sets (amended 2026-11-25):**
    the lint also checks every item set (rule 22): 2-5 pieces, each an existing named template whose `set` field names
    that set and no other; a 2-piece bonus of plain Modifiers within Formulas J's budget; an Effect at the full set;
    and a base on every piece (a piece with `base: null` is reported, because it cannot be worn and its set can never be
    whole).
20. **Named items** (user decisions 2026-11-10, review D1, and 2026-11-12). A named item is an authored artifact or
    treasure template marked `named`. It is read through its template, like an authored manual, and generation never
    rolls one. A rolled artifact never carries an Effect or a rare modifier.
    - **a. What it holds.** A base, as a rolled artifact has, so its attack, defence and value follow
      Formulas D; a fixed grade from 1 to 4 (a named treasure has its rarity instead); `modifiers`, catalogue modifiers
      with rare ones allowed (Modifier System rule 13), within the budget of Formulas I; `effects`, Effects System records,
      unpriced, and it may be an enabler; and the arts its role gives (rule 21), authored instead of common. **A named
      item's art may join a công pháp suite** by naming the suite as its `group`, so the suite's engines count it as one
      of their own (user decision 2026-11-12, at the fire pilot review); several items may count for one suite. A rolled
      piece's common art never names a suite.
    - **b. Tier.** A named item's tier is set when its record is made, by the realm of what made it, exactly as for a
      rolled artifact. Its modifiers and Effects do not scale with tier. **Artifact Refining may raise a named item's tier**
      and keep its modifiers, Effects and art (user decision 2026-11-12, Open Question 17); the cost belongs to Artifact Refining.
    - **c. Copies depend on rarity** (user decision 2026-11-12). A named item at rarity `unique_rarity_min` (5: an
      artifact of Cực grade, or a rarity-5 treasure) or above is **unique**: at most one record of it exists in a world,
      and no source makes another while it exists. Below that rarity a named item is **repeatable**, and any number may
      exist. **A destroyed unique item returns after a while** (user decision 2026-11-12, Open Question 18): its sources may make it
      again `unique_return_years` after it was destroyed.
    - **d. Sources** (user decision 2026-11-12). Each source is owned by its system, and a template lists the sources it
      can come from:
      - **Events and secret realms:** the Event Engine may award one within the reward bounds (Formulas F, with the
        Legendary exception).
      - **NPC holders:** World Generation places every unique named item at world start, either with an NPC of a fitting
        realm, Kết Đan or higher (`holder_realm_min` 2, user decision 2026-11-13), made at the holder's realm tier
        (NPC Builds equips it where a slot fits), or as Lost at a place, at a tier from Kết Đan up. After that, rule 14 moves it like any other item: trade, gift,
        theft, or its holder's death.
      - **Legendary items are authored as lore first** (user decision 2026-11-15). World Generation & History writes
        each one as a record: name, look, maker, history, and a current holder or the region where it was lost. It
        becomes a unique named template, placed by this rule, only once its Effects are hand-designed. Until then it
        is a codex and history record only and is not placed in the world.
      - **Quest and sect rewards:** a quest may name a named template as its reward; sect rewards wait on Sects & Missions.
      - **Crafting:** Artifact Refining may hold a recipe for a **repeatable** named item. A unique item is never crafted.
    - **e. Markets never stock or restock a named item.** One sold to a Market becomes that Market's stock, as rule 14
      already says.
    - **f. Signature items (new, 2026-11-25; R7, ruling group 1).** The authored cast carries **signature items**: named
      items made for a person or handed down to them. Heads carry 3-4, elders 2-3 and key disciples 1-2, and every
      living tier A person wears at least one piece of a personal or sect set (rule 22). A signature item is an
      ordinary named item: rules 20a-e and 21 apply (base, grade, modifiers within Formulas I, unpriced Effects, arts
      by role), with two exceptions (amended 2026-11-26, user rulings at the Băng Tâm Các review):
      - **Always unique.** Every signature item is unique whatever its rarity (`unique: true`), so rule 20c's
        repeatable grade 2-3 pieces do not apply to it: no source makes a second White Plum while the first exists,
        and a destroyed one returns as rule 20c says for unique items.
      - **Arts by role:** a signature weapon, armour or shield whose record names no authored art or ward gives its
        base's common art or ward (rule 21), marked as an `exception`. Authored arts come only where its story names
        one.

      It adds `holder` (its authored owner at world start), `made_by`, `made_year`, `set` (rule 22) and, when it is a
      World Generation legendary record made real, `legendary_key`.
      - **Authored source:** `design/world/depth/sects/<key>.items.json` and `design/world/depth/people/<group>.items.json`
        (format: `design/world/depth/schema.md`, "signature items and sets"). Do not copy them here.
      - **Counts (measured 2026-11-25):** 490 items in 56 files (432 artifacts, 58 treasures; grade 1 / 2 / 3 / 4:
        5 / 69 / 288 / 128), 429 of them set pieces; 166 sets. No grade-4 artifact or rarity-5 treasure is held
        below Kết Đan. Since every signature item is unique (2026-11-26), some unique ones are held below Kết Đan
        (Sở Hàn Y's Snow Step at Trúc Cơ). The holder's own authored gear places them, and `holder_realm_min` binds
        only rule 20d's random placement, which takes a signature item only when its holder is not in the world.
      - **Status:** every one is `status: "proposal"`, **unpriced and unlinted until the item pass** (user ruling
        2026-11-25: "items stay unpriced proposals until the item pass (item lint to repair)"). The item pass prices
        them against Formulas I and J and lints them; how they then reach the game data (into the `design/items/`
        catalogue, or exported from the depth files) is the item pass's call. A unique one held by an authored person starts with that person (World Generation Edge
        Cases); rule 20d places only the rest.
    - **g. What item and set rules may not read (new, 2026-11-25; ruling groups 1, 6 and 8).** These limits apply to
      every named item's Effects and to every set bonus (rule 22):
      - **No environment conditions.** No rule reads the ground, terrain, biome, weather, place, time of day or season
        (user, 2026-11-25: "this is stupid, remove conditions like this"; time and season followed in group 6). A rule
        may read the fight's own state: health, stacks, wards, Still, Broken, the arts cast. An art named for weather
        (a rain field the wearer casts) is an art, not a condition.
      - **No caps inside pieces.** Where a piece would run away (a store, a stack count, a layer count), it gets a
        **closing cost** (the store is spent all at once, the layers break when hit) or a **decay** (it fades at a
        stated rate), never a hard "at most N" (user ruling, group 8; the standing rule since 2026-11-11 that scaling
        has no caps).
        For example, "each crit you take puts a coin in the vault (at most 5)" becomes "each crit you take puts a coin
        in the vault, and the vault loses one coin every 3 s; your next coin art spends them all" (an illustration, not
        an authored item).
21. **What an item gives, by role** (user decisions 2026-11-12). **This rule is a blueprint, not a law** (user, the same
    day): authored content may break it where a piece is better for it. A base or a named piece may give another kind of
    art, more than one, or none (a ring with an attack art, armour with an Effect and no ward). Each exception is marked
    `exception` on its template with a one-line reason, and the catalogue lint lists exceptions instead of rejecting
    them, so they stay deliberate and visible. Rolled affixes never break it. By default, every equippable piece gives
    modifiers (its rolled affixes, or a named item's authored modifiers) and, by its role:
    - **Weapon** (in the weapon slot, or a weapon treasure in an extra slot): **one attack art**.
    - **Armour (`body_gear`) and ward gear** (a bell, a shield): **one ward art**. A worn armour also brings the ward
      slot its ward sits in (Combat Defence & Healing rule 5, user decision 2026-11-13); ward gear's ward takes an
      ordinary ward or art slot.
    - **Ring, necklace and utility** (a flag, a gourd, a mirror, a drum): **an Effect, or modifiers only, and optionally a
      reserve art**. A reserve art is always on and pays by reserving a share of maximum linh lực, as reserved wards do
      (Combat Defence & Healing rule 10).

    **Rolled and named pieces.** Every rolled weapon gives the **common attack art of its base** (a flying sword's
    strike, a seal's slam) and every rolled armour or ward gear piece the **common ward of its base**. A rolled ring,
    necklace or utility piece gives modifiers only. A named piece gives authored arts instead of the common one, and
    any role may carry an Effect or a reserve art on a named piece (rule 20).

    **Several roles.** A base with several roles gives what its first role gives (Hồ Lô, weapon then utility, gives an
    attack art).

    **Item arts use the art slots** (Combat rule 13). An attack art takes an art slot like a technique or Way art, so a
    cultivator chooses between a sword's strike and a technique's art. A ward art sits in a ward slot or an art slot,
    like any ward (Combat rule 22). A reserve art takes no slot and pays by reservation. An art from an unequipped piece,
    or from an extra piece its wearer cannot control (rule 11), is not available.

    **The piece's number powers its art through the gear layers** (user decision 2026-11-13, Open Question 23). A weapon's attack feeds
    the gear layer L3 and a ward piece's defence feeds ward strength (`a_w`; armour, `a_b`), as rule 6 already says, and
    those scale every art and ward the wearer has, the item's own among them. An item art is an ordinary art: nothing
    scales it beyond that, so grade and tier still matter (Formulas D). The common arts of each base are authored content (Open Question 24); a base
    with none yet gives no art.
22. **Item sets (new, 2026-11-25; R7, user 2026-11-24: "both"; ruling groups 1 and 4).** Named items made together (a
    sect's regalia, a master's pair of swords, a clan's heirloom suite) may form a set that pays its wearer for wearing
    them together.
    - **a. What a set is.** A named template may carry `set: <set id>`. A set record has `id`, `name` ("English
      (Hán-Việt)"), `pieces` (**2 to 5** named template ids), `bonuses` and `story` (who made it, and why it is whole or
      split). A piece belongs to one set at most. A set never changes a piece's own modifiers, Effects or arts; it adds
      lines of its own. Set records export to a new `items_sets.json` (**change**); until the item pass they sit under
      `sets` in the depth items files (rule 20f). **`ItemSets.set_of(gd, named_id)` (2026-11-29, `market.md` F6 / OQ #3e):**
      exposes a cached `O(1)` reverse lookup index built once over `items_sets.json`, returning the owning set ID (`String`)
      for `named_id` or `""` when the named template belongs to no set (consumed by Market `#20` F6 `is_set_piece` appraisal
      and F7 Stage-1 set-piece progression).
    - **b. Bonuses by pieces worn** (Formulas J1, J2):
      - **2 pieces worn:** plain Modifiers (Modifier System catalogue keys, with scopes), about **half one item's
        budget**.
      - **The full set worn:** a **hand-written Effect** (Effects System), unpriced like every Effect (user decision
        2026-11-08), on top of the 2-piece Modifiers. For a 2-piece set both switch on together at 2.
      - A count between 2 and full (3 of 4, 3 or 4 of 5) adds nothing more. There are no other thresholds; an Effect
        authored below the full set is a rule 21-style `exception` with a one-line reason, listed by the lint.
      - Both bonuses are lines on the wearer with the source `set:<id>`, shown in its Breakdown with the count worn
        (rule 17), so a player sees which set is paying and what the next piece would add.
    - **c. Worn, not carried.** A piece counts only while it is **Equipped and counts under rule 11**: in a base slot,
      or in an extra slot within the count (under the `single_artifact` keystone, only the one extra piece that counts).
      A piece in the bag, past the extra-slot count or in a slot its wearer cannot control counts nothing. Two records
      of the same repeatable piece count as one piece. Combat reads the count when it compiles the loadout, like every
      other piece.
    - **d. A set may be split across holders.** Pieces move under rule 14 like any item (succession, gift, theft, a
      holder's death), and a piece keeps its `set` wherever it goes. **A set is whole only when one person wears all of
      it**, so succession and theft matter: a head and a first elder may share a sect's regalia, and the set's `story`
      says who holds what.
    - **e. Sets and the cast's gear list (ruling group 4).** An authored cast member wears the gear list of their build,
      **`1 + realm index` pieces, at most 3** (World Generation rule 6, the format in `design/world/cast_builds.json`;
      Formulas J3), not rule 11's full slot count. It is the same count NPC Build Generation gives random NPCs
      (`world_generation.json` `artifacts_base` 1, `artifacts_per_realm` 1, `artifacts_max` 3). A set meant to be whole
      on its holder has at most that many pieces: up to 3 from Kết Đan up, 2 at Trúc Cơ, and 2 at Luyện Khí as the
      growth goal below. **A Luyện Khí person wears one piece of a 2-piece set and holds the other, and the set bonus
      switches on when they reach Trúc Cơ and their gear list gains a slot** (user, 2026-11-25: "a growth goal"). At
      that breakthrough NPC Builds equips the held piece into the new slot (`design/gdd/npc-builds.md`
      Rule 6b — Designed 2026-11-29; runtime equip is uncapped to Rule 11 `EquipSlots`, while
      `artifacts_max = 3` stays strictly as the worldgen starting budget per Rule 4d; Open Questions 26 & 30 closed). **The growth goal binds the cast and NPCs only** (amended 2026-11-25; user ruling, DECISIONS group 11, Open
      Question 26). The player is not bound by the gear list: their slots follow rule 11, so a Qi Refining player
      can wear both pieces of a 2-piece set at once and gets its bonus at once. Option (b)'s `set_pieces_by_realm` count is not
      adopted.
    - **f. Bigger sets.** The rule allows 4 and 5 pieces, but no authored person can wear one whole while the cast's
      gear list stops at 3, so every set authored on 2026-11-25 has 2 or 3 pieces (99 three-piece, 67 two-piece). A
      4-5 piece set is for the player (whose slots follow rule 11), or for the cast once its gear list grows past 3
      (`artifacts_max`, still open in Open Question 26).
    - **g. Limits.** Rule 20g (no environment conditions, no caps inside pieces) applies to every set bonus.
    - **Measured on the 2026-11-25 proposals:** 144 sets are worn whole by one person (58 two-piece, 86 three-piece);
      18 sets are split across holders; 30 person-set pairs wear part of a set, 3 of them Luyện Khí tier A people
      wearing one piece of a 2-piece set and holding the other. 3 sets can never be whole until their missing base
      exists (Open Question 27). Example: the Ice Heart Regalia (Băng Tâm Tam Bảo, `bt-regalia`) is split. Sở Ngọc Hồ
      wears the Jade Vessel and the Frost Seal and gets the 2-piece Modifiers; Tiết Hàn Mai wears the Clear Heart Mirror
      and gets nothing from the set; the Effect switches on only if one of them comes to wear all three.

### States and Transitions

An item record has these states. A stack with `qty` 0 never exists; it is removed.

| State | Entered when | Leaves when |
|---|---|---|
| Created | Generated or authored, and added to the table | It gets an owner |
| Held | An owner holds it | It is equipped, used, transferred or lost |
| Equipped | An equippable item is in the owner's equipped list | It is unequipped, transferred or the owner dies |
| Planted | A herb is put in a field plot; the only state in which its age advances (rule 15) | It is harvested (its age is then fixed) or dies |
| Lost | Its owner is a place (dropped, abandoned; an owner died with no killer, or the item was bound) | A character finds it |
| Consumed | A consumable is used up, or a craft takes an ingredient | The record is removed |

Bound items can be used, found, looted and stolen, but not sold or given. An item in Market stock is Held by the
Market. Consumed also covers sale to no one, destruction and a dead herb: the record is removed.

### Interactions with Other Systems

Alchemy, Spirit Herbs, Formations, Events, NPC Builds and the Living World are either in review or have no full approved
GDD yet; Artifact Refining (`#16`), Talismans (`#18`), Spirit Beasts (`#19`) and Market (`#20`) are Approved GDDs (synced
2026-11-29). Rows marked **provisional** hold the contract this GDD expects.

| System | Direction | What flows | Owner of the interface |
|---|---|---|---|
| World Database (#3) | in / out | The `items` table and its records, the owner index, event logging for transfers | World DB (storage); this GDD (what an item record is) |
| Config (#1), Sim Core (#2) | in | Data files, the seeded random stream, Breakdown | Config, Sim Core |
| Character Stats (#7) | out / in | Out: equipped affixes, timed pill effects and lifespan pill years. In: the lifespan cap preview for rule 12 | Character Stats (keys, caps); this GDD (the records) |
| Realms & Bottlenecks (#8) | out | Breakthrough pills (tag and quality) and talismans, consumed on use; the unequip preview | Realms (what a gate needs); this GDD (the items and the preview) |
| Cultivation Techniques (#9) | out / in | Manuals as items pointing at templates; generated commons stored whole; the reserved flag | Techniques (record schema, rule 18); this GDD (storage, flags) |
| Đạo Đồ (#10) | none | Retired 2026-11-10: the Đạo Ấn seal key had nothing left to open | — |
| Combat (#21) | out | Equipped pieces with role tags, attack (with its `damage_type`), defence and affixes; consumable arts (talismans); named items' active arts; set bonus lines, read when the loadout compiles (rule 22c; 2026-11-25) | Combat (what a piece adds); this GDD (roles, sets) |
| Combat Defence & Healing (#21a) | out | Role tags and defence numbers; it maps them to `a_w` and `a_b` (its Formulas A0) | Combat Defence (the mapping); this GDD (tags, numbers) |
| Combat Damage Types (#21b) | out | Each base's `damage_type`; named items' active arts declare their parts | Combat Damage Types |
| Modifier System (#40) | in | The catalogue keys and prices affixes and named modifiers use; rare modifiers only on named items; the keys and prices of set 2-piece Modifiers (rule 22, Formulas J2; 2026-11-25) | Modifier System |
| Effects System (#41) | in | The Effect records named items host (rule 20) and the full-set Effects sets host (rule 22; 2026-11-25) | Effects System |
| The Way (#39) | in | `artifact_slots` from Kim Đạo's facet (rule 11) | the Way |
| Alchemy (#15), Spirit Herbs (#14) | in / out | Herbs and pills created and consumed; a Planted herb's age advanced on the tick (**provisional**); harvested ages fixed (rule 15) | Alchemy, Spirit Herbs |
| Artifact Refining (#16) | in / out | 22 bases, 10-entry affix pool, 131 craftable repeatable named templates, `artifact_blueprint` (`kind_offset: 2`, 8-key `stack_key`), permanent `bound: true` + `0`-LT `Discard / Relinquish`, Tier Raising (Rule 20b), Natal `natal_seasons` (Approved 2026-11-29) | Item DB (schemas, uniqueness, slots); Artifact Refining (forging, raising, tempering, nourishing) |
| Formations (#17) | in / out | `diagram_manual` item kind (`value = diagram_manual_base_value[grade]`, `grade 0–4 → rarity 1–5`) (**provisional** pending `#17` review) | Formations (diagrams); this GDD (item record, valuation) |
| Talismans (#18) | in / out | Scaled/fixed normal talismans (8-key `stack_key` with `tier`), non-stacking `is_phu_bao: true` Talisman Treasures (`charges`/`max_charges`, `rarity = tier + 2`, prorated `value_of`), `talisman_pattern`, `reserved: true` escrow (Approved 2026-11-29) | Talismans (drawing, sealing, combat compile); this GDD (schemas, flags, stacks) |
| Spirit Beasts (#19) | in / out | Non-stacking `beast_egg` and `insect_brood` (`value`, `element`, `tags`, explicit `ItemRarity.of()` / `kind_offset` branches) (Approved 2026-11-29) | Spirit Beasts (taming, hatching, evolution); this GDD (item records, rarity) |
| Market (#20) | out / in | Option A `grade.value_mult` (`item.value == V_appraised` + `tier2_class_mult`), `diagram_manual` valuation, `ItemSets.set_of(gd, named_id)`, 8-key `add_or_merge`, `storage` (`r 1–2` Tier-1 / `r >= 3` Tier-2), and lifecycle/provenance flags (`bound`, `reserved`, `shelf_protected`, `consigned`, `shelf_origin`, `market_bought`, `auction_bought_s`, `destroyed_year`) (Approved 2026-11-29) | Market (price, shelves, Tier-2 channels); this GDD (base value, schemas, sets, flags) |
| Event Engine (#23) | in / out | Item requests within a budget; rewards created through generation (**provisional**) | Event Engine (the request); this GDD (the record) |
| NPC Builds (#24), Living World (#28) | in | Items generated for NPCs (`design/gdd/npc-builds.md`, Designed) and moved by the world (`living-world-tick.md`, Designed) | NPC Builds, Living World |
| World Generation (#27), NPC Builds (#24) | in / out | In: signature items' authored holders and the cast's worldgen starting gear list (`1 + realm index` pieces, `artifacts_max = 3` starting budget per `npc-builds.md` Rule 4d) that set sizes follow. Out: set records and the count worn. NPC Builds equips a held set piece at breakthrough uncapped to Rule 11 `EquipSlots` (rules 20f, 22e; `npc-builds.md` Rules 4d & 6b, Designed 2026-11-29) | World Generation (the cast and its builds); NPC Builds (equipping); this GDD (sets and what counts) |
| Save/Load (#5) | out | The records, whole | Save/Load |
| Debug Terminal (#36), Game UI (#37) | out | `describe`, category and tag data, previews | the presentation system |
| Balance Harness (#33) | out | Counts by kind, category and rarity | Balance Harness |

### Build Gaps

This GDD states the target. These rules read as design but are not in the code yet, beyond what Formulas marks **change**. The
acceptance criteria that fail today are listed so the build scope is visible.

| Rule | What the code does today | Criteria |
|---|---|---|
| 1 | Herb records store `rarity`; artifacts, pills, manuals and talismans have none | 01 |
| 2 | Authored manuals copy `value`, `bonuses` and `layers` onto the record | 25 |
| 3, 4, 5 | No categories, actions or tags exist; `use_item` takes no action, and bots call it bare | 02, 03, 04, 37, 38, 39, 40 |
| 8, 16 | Herb and material clamps are silent, and budgets live only in the event validator, so direct factory callers bypass them | 16 |
| 10 | `EventResolver` never merges, so event materials and talismans make new records | 32 |
| 11 | Combat power never checks the slot cap | 43 |
| 12 | `unequip` has no confirm step; `Market.sell` refuses an equipped item instead of unequipping | 44, 45, 46, 47 |
| 14 | Market trades and `give_item` log no event; no owner check runs at save; nothing moves a dead owner's items; Lost items never decay | 50, 51, 52, 92 |
| 15 | Nothing changes here; listed because the nurture years and equipped list sit on the character | — |
| 17 | `describe` shows no category, rarity or value, and items have no Breakdown | 56, 57 |
| 18 | No counts or item measures exist in `tools/balance/` | 58, 71 to 74, 76, 77 |
| Tuning | The quality step 0.5 and the name limit 40 are hardcoded (the potency floor and age floor went with Formula B's curve, 2026-11-20) | — |
| UI | No inventory, detail or equip screens match this GDD | 78 to 83 |
| 11 | ~~No `artifact_slots` stat; a flat `equip.max_slots` (6); every piece costs thần thức; no base or extra slots, no `ring` or `necklace` roles~~ Built 2026-11-13 (`EquipSlots`): base slots, extra slots by realm and thần thức, `artifact_slots`, ring and necklace roles; no piece costs thần thức | 41, 42, 43 |
| 19 | The lint does not check affix keys against the Modifier catalogue, rare modifiers or Chaos resistance; the Thiết Bích affix does not exist | 85a to 85d |
| 20 | No named items, no Effects or rare modifiers on items, no uniqueness or return timer, no named-item budget lint | 85e, 88 to 91, 93 |
| 21 | Items give no arts; a piece's attack and defence feed combat power directly | 94, 95 |
| Formulas D | No `damage_type` on bases | 87 |
| 20f, 20g, 22, Formulas J | No `set` field, set records, `items_sets.json`, set bonus lines or set lint; the 490 signature items and 166 sets exist only as proposals in `design/world/depth/` (2026-11-25) | 98 to 106, 108, 109 |
| 19 (the lint tool) | `tools/design/items/lint_items.py` stops before checking anything: it loads `tools/design/dao_do_rework/editor/export_catalogue.py`, removed with the Đạo Đồ editor on 2026-11-19 (`FileNotFoundError`, reproduced 2026-11-25). It also reads only `design/items/catalogue-*.json`, not the depth files' `{items, sets}` shape, and has no set checks (Open Question 28) | 88, 107 |
| 3, 9, 10, 13, 22a, Formulas A/D/G (`#16/#18/#19/#20` sync, 2026-11-29) | `items_artifacts.json` still ships legacy `grade.value_mult` `[1, 2, 4, 9, 20]` and `item_factory.gd:147, 173` uses `int()` truncation instead of `round_half_up()` (needs `WorldEconomy._calibrate()` re-run); `ItemFactory.diagram_manual` (`item_factory.gd:291–294`) omits `"value"`; `ItemSets.set_of(gd, named_id)` does not exist yet; `add_or_merge` lacks full 8-key `stack_key`; `artifact_blueprint`, `talisman_pattern`, `is_phu_bao`, `beast_egg`, `insect_brood`, `storage` schemas/`ItemRarity.of()` branches and `shelf_protected`/`consigned`/`shelf_origin`/`market_bought`/`auction_bought_s`/`destroyed_year` flags await Phase C implementation | 05, 12, 22, 28, 29, 49 |

Migration (reconciled 2026-11-29 with ratified `design/gdd/save-load.md` `AC-SL-07` & OQ `#3` Option A): saves stay on hybrid `SAVE_VERSION = 3` with fail-closed `w_meta` version stamps and additive idempotent field defaults on load (`bound` defaulted from template, `damage_type` defaulted to Physical, `reserved`/`origin_market` defaulted cleanly; no `version > 3` bump and no legacy v1 pass requirement — reconciled in Required ADR #1). Combat's AC-ID-70 is on hold with the full fight.

## Formulas

Everything below documents the built game unless marked **change**. The built numbers were calibrated by bot
runs and stay as they are; Formula B's `s`, `x_k` and `d` (user decision 2026-11-20), `element_chance`, the grade weights, `value_mult`,
`buy_markup` and `sell_ratio` have no recorded rationale beyond that. Manual price and tier belong to Cultivation
Techniques Formulas E and are not redefined here.

### A. Rarity ladder

The rarity formula is defined as:

`rarity = kind_rank + kind_offset[kind]`, with `1 ≤ rarity ≤ rarity_max`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| rarity_max | int | 6 | data file (**change**: new `items_rarity.json`) | Top of the ladder; herbs already reach 6 |
| kind_rank | int | herb rarity 1–6, material rarity 1–4, artifact grade 0–4, technique (`cong_phap`) tier 0–3, `diagram_manual` `grade + 1` (1–5), `artifact_blueprint` grade 1–3 (`#16`), pill band 1–5, normal talisman `tier` / `material_rarity` 0–4 / 1–3 (`is_phu_bao: true` uses `tier + 2` = 4–6 directly, `#18`), `talisman_pattern` rarity 2–6 (`#18`), `beast_egg` rarity 1–5 (`#19`), `insect_brood` tier 0–4 (`#19`), `storage` rarity 1–6 (`#45`/`#20`), treasure rarity 4–5 | data file | The kind's own rank, unchanged for legacy kinds; explicit `ItemRarity.of()` match branches for synced `#16/#18/#19/#20` kinds |
| kind_offset | int | herb 0, material 1, artifact 1, `cong_phap` 2, `diagram_manual` 0, `artifact_blueprint` 2, pill 1, talisman 1 (`is_phu_bao` bypasses offset via `tier + 2`), `talisman_pattern` 0, `beast_egg` 0, `insect_brood` 1, `storage` 0, treasure 0 | data file (**change**: `items_rarity.json`) | Aligns each kind onto the shared 1–6 ladder (e.g., `artifact_blueprint` grades 1/2/3 → rarity 3/4/5; `beast_egg` `realm_index 0..3` → rarity 1–2 / 3 / 4 / 5; `insect_brood` `tier 0..4` → rarity 1..5; `storage` `r 1–2` pouches / `r 3–6` spatial rings → rarity 1..6) |
| pill band | int | 1–5 | calculated | 1 + the number of `pill_band_edges` [20, 150, 1,500, 8,000, 60,000] strictly below the recipe's price. A recipe above the top edge would be rank 7, and the load lint rejects it until the ladder grows |

**Output Range:** an integer from 1 to 6. No built number changes. Pill quality is state, not rarity.

**Rank names** (user decision 2026-11-12, Open Question 13): the artifact grade words players already see, plus one for rank 6:
1 **Phàm** (Mortal), 2 **Hạ** (Low), 3 **Trung** (Middle), 4 **Thượng** (High), 5 **Cực** (Peak), 6 **Thánh** (Sacred).

| Rank | Herb | Material | Artifact grade | Manual tier | Pill | Talisman | Treasure |
|---|---|---|---|---|---|---|---|
| 1 | Ngưng Khí Thảo, Thanh Tâm Liên | — | Phàm (0) | — | — | — | — |
| 2 | Hỏa Linh Chi, Hoàng Tinh Sâm | rarity 1 | Hạ (1) | Hoàng (0) | Tụ Khí, Thanh Độc, Hồi Xuân | Hỏa Cầu, Kim Cương | — |
| 3 | Xích Huyết Đằng, Băng Tâm Thảo | rarity 2 | Trung (2) | Huyền (1) | Hoàng Long, Tĩnh Tâm, Huyết Khí | Thần Hành | — |
| 4 | Kim Tủy Quả | rarity 3 | Thượng (3) | Địa (2) | Trúc Cơ | Phá Cảnh | — |
| 5 | Vạn Niên Mộc Linh, Anh Tâm Liên | rarity 4 | Cực (4) | Thiên (3) | Ngưng Nguyên, Tẩy Tủy, Diên Thọ | — | Linh Căn Quả |
| 6 | Hóa Thần Quả | — | — | — | Hóa Anh, Hóa Thần | — | — |

**Example:** Trúc Cơ Đan's price of 400 sits above two edges, so its band is 3 and its rarity is 3 + 1 = **4**.

### B. Herb equivalents and value (user decision 2026-11-20; replaces the logarithmic potency)

The herb_equivalent formula is defined as (x = age / `mature_years`):

`E(x) = x` for 0 ≤ x ≤ 1 · `E(x) = 1 + s · (x − 1)` for 1 < x ≤ x_k · `E(x) = E_k · 2^((x − x_k) / d)` for x > x_k, with
`E_k = 1 + s · (x_k − 1)`. **Effective knee and doubling** (herb element rework, user decision 2026-11-21; `production/plans/herb-element-rework.md`): `x_k` and `d` here are `x_k,eff = max(x_k, K_y / mature_years)` and `d_eff = max(d, D_y / mature_years)`, so a short-lived herb's knee and doubling are measured in years and it cannot compound within a few years of planting; a long-lived herb (Kim Tủy Quả and up) keeps `x_k` and `d`.

The herb_value formula is defined as:

`herb_value = max(1, round(base_value · E(x)))`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| age | float | ≥ 0 | record | Years grown |
| mature_years | float | 1–120 | data file (`items_herbs.json`) | Age of full value: the harvest age |
| E | float | 0 – ∞ | calculated | How many mature herbs of its type this herb counts as |
| s | float | 0.1 (safe 0–0.5) | data file *(guess)* | Slope of the plateau; below 1, harvesting at maturity and replanting beats waiting |
| x_k | float | 3 (safe 2–5) | data file *(guess)* | The knee, in mature-ages, where old herbs start to compound |
| d | float | 0.45 (safe 0.3–1.5) | data file *(guess)* | Mature-ages per doubling past the knee |
| K_y, D_y | float | 30, 10 years | data file *(guess; 2026-11-21)* | The least knee age and the least doubling time in years (effective knee and doubling) |
| base_value | int | 2–3,000 | data file | Value at maturity |

**Output Range:** E is 0 at planting, 1 at maturity, 1.2 at the knee, then has no ceiling (user decision 2026-11-20: a
good harvest age for the market, treasures for the patient). Value is at least 1. `age` advances only while the herb is
Planted (rule 15; Trade Goods rule 10). A wild-gathered herb is at age `mature_years · 2^j` (Trade Goods Formula K), so
it counts as E(2^j); market pools and shelves hold herbs at `mature_years` only.
**Why the shape:** a plot that harvests at maturity and replants earns 1 mature herb per mature-age, while a standing
herb earns `s` on the plateau, so farmers, the commons and the market harvest at maturity. Past the knee a held herb
overtakes the harvests it gave up at about 3.7 mature-ages and then doubles every `d_eff`.
**Example:** Hoàng Tinh Sâm (mature 10, base 20): age 5 gives E 0.5, value **10**; age 10 gives 1, value **20**; age 30
gives 1.2, value **24**; age 40 gives 2.4, value **48**; age 60 gives 9.6, value **192** (its doubling is 10 years under `D_y`; it was 112 and 2,438 before 2026-11-21). Kim Tủy Quả (mature 50,
base 150) at age 42 gives 0.84, value **126**.

**Herbs count by element value in recipes** (herb element rework, user decision 2026-11-21; `production/plans/herb-element-rework.md`; Alchemy rule 5). A recipe ingredient is "element ≥ V": herbs of that element whose `herb_value`s add up to V, any mix of ages, so younger herbs stand in at a higher quantity; a multi-element herb fills one ingredient of one of its elements at its full value, and none is split. **Exception:** a breakthrough recipe's main herb needs `qty` herbs of that named herb, each at least `min_age`, with no substitution (Alchemy rules 5 and 11; breakthrough main herb, user decision 2026-11-21 after the Realms re-run).
**Pill quality** reads `ρ = Σ value put in / Σ V` over the recipe's ingredients (Alchemy F3): rank 0 at ρ 1, rank 1 at 1.5, rank 2 at 2.5, rank 3 at 4 *(guesses)*, so putting in older or extra herbs raises it.
**Example:** Trúc Cơ Đan needs Earth ≥ 96 and Fire ≥ 11 (Alchemy F5): two Hoàng Tinh Sâm at 40 (48 each), five mature roots (20 each) or one root at 60 (192); and two mature Hỏa Linh Chi (10 each), since no herb is split.

**Herb catalogue** (herb element rework, user decision 2026-11-21; `production/plans/herb-element-rework.md`). A herb's `element` is a list. Five **basic herbs**, one per element: Ngưng Khí Thảo (Wood), Thanh Tâm Liên (Water), Hỏa Linh Chi (Fire), Hoàng Tinh Sâm (Earth) and Thiết Tuyến Thảo (Metal, Trade Goods' new Metal fallback). Six **multi-element herbs**: Xích Huyết Đằng (Fire + Wood), Băng Tâm Thảo (Water + Metal), Kim Tủy Quả (Metal + Earth), Vạn Niên Mộc Linh (Wood + Earth), Anh Tâm Liên (Water + Wood) and Hóa Thần Quả (Fire + Metal); their base values and rarities are unchanged.

### C. Pill value and margin

The pill_value formula is defined as:

`pill_value = int(price · (1 + 0.5 · quality))`

The craft margin lint is Trade Goods Formula J (`craft_margin`; **change** 2026-11-14: it replaces `pill_margin`, which
bought herbs at the retail markup 1.5, now that raw goods trade at the bulk spread, Regional Economy & Trade Formula G):

`margin = price · yield · sell_ratio · ps_mean / (Σ herb_value(min_age) · qty · bm_raw)`, warning when the margin is above
2.5 and the profit per brew is at least `margin_warn_profit` (600, Trade Goods)

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| price | int | 12–40,000 | data file (`items_recipes.json`) | Recipe base price |
| quality | int | 0–3 | record | Pill quality rank |
| yield | int | 1–2 | data file | Pills per brew |
| bm_raw, sell_ratio | float | 1.10, 0.6 | #43 Formula G (raw bulk buy); data file (`session_actions.json`) | Raw-goods buy factor and the Market's sell ratio, shown here only for the lint |
| ps_mean | float | 0–1 | Alchemy | Mean brew success; 1 in the lint fixture (FX-D) |

**Output Range:** `pill_value` runs from 12 to 100,000 and truncates. A margin below 1 means a pill loses money when
its herbs are bought at the Market, even at 100 % brew success.

**Today's margins (2026-11-14, at raw buy 1.10 and 100 % success; reopens the 2026-11-06 "no change" decision, by user
decision; to be re-derived with Formula B's equivalents, 2026-11-20: a recipe's herbs now cost `Σ q · E(min_age)` mature
herbs at their market price, the cheapest way to meet it).** Every recipe pays: Tụ Khí 3.27, Thanh Độc 3.64, Hồi Xuân 2.45, Hoàng Long 2.81, Tĩnh Tâm 1.15, Trúc Cơ 2.30,
Huyết Khí 1.45, Ngưng Nguyên 5.38, Tẩy Tủy 9.74, Diên Thọ 4.96, Hóa Anh 1.81, Hóa Thần 1.77. Ngưng Nguyên, Tẩy Tủy and
Diên Thọ warn (+1,346 to +2,395 a brew). **Decided 2026-11-14 (user): raise their inputs, keep their prices**: Ngưng
Nguyên 4 Kim Tủy Quả at age 84 + 1 Xích Huyết Đằng at 18 (1.73: Trade Goods Formula J prices each herb at the lowest
age step a held herb can have, so Kim Tủy Quả at `min_age` 84 counts at age 100, value 225; corrected 2026-11-15 from
1.89, which priced it at `herb_value(84)`); Tẩy Tủy 4 Xích Huyết Đằng at 80 + 3 Băng Tâm Thảo at 120
(1.89); Diên Thọ 2 Vạn Niên Mộc Linh at 200 + 1 Kim Tủy Quả at 100 (1.91). A new Qi Refining pill, **Thiết Cốt Đan** (3
Thiết Tuyến Thảo at age 1, yield 2, price 15: 1.82), uses the new Metal herb. Tụ Khí, Thanh Độc and Hoàng Long are above
2.5 but earn +10 to +70 a brew and do not warn. With these recipes no recipe warns.

**Example:** Hồi Xuân Đan, price 18, quality 1: int(18 × 1.5) = **27**. Tĩnh Tâm Đan: 150 × 1 × 0.6 = 90 against 71 × 1.10 = 78.1, so **1.15**.

### D. Artifacts

The artifact formulas are defined as:

`scale = grade.power_mult · tier.power_scale` ; `attack = base.attack · scale` ; `defense = base.defense · scale` ; `value = max(1, round_half_up(base.base_value · grade.value_mult · tier.value_scale))` where `round_half_up(x) = floor(x + 0.5)` (**change** 2026-11-29, `#20` F6 / OQ #2a & #3e: switches `item_factory.gd:147, 173` from `int()` truncation to `round_half_up()`, compresses `grade.value_mult` to Option A `[1.0, 1.35, 1.9, 2.8, 4.0]`, and requires a `WorldEconomy._calibrate()` re-run on implementation; rolled artifacts keep `item.value == V_appraised` as the single source of truth, while named/unique/set artifacts apply `market.md` F6's `tier2_class_mult = [1.00, 1.20, 1.45]` and `× (1.0 + 0.15 × is_set_piece)` via `ItemSets.set_of(gd, named_id)`); no piece has a thần thức cost (rule 11, user decision 2026-11-13)

The item_slots formula (rule 11) is defined as:

`item_slots = 5 + max(0, extra_slots_by_realm[r] + floor(than_thuc / (artifact_slot_sense_step · ds_ref[r])) + artifact_slots)`, where the 5 are the base slots (never reduced below 5 by negative `artifact_slots`) and every slot is free. A thần thức or `artifact_slots` grant counts toward it from any source except a piece in an extra slot

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| grade | int | 0–4 | data file or caller | Phàm to Cực phẩm; rolled by weights 40 / 30 / 18 / 9 / 3 among the grades at or under the cap, so a cap renormalises the odds |
| power_mult, value_mult | float | 1 / 1.3 / 1.7 / 2.2 / 3; **1.0 / 1.35 / 1.9 / 2.8 / 4.0** (**change** 2026-11-29, Option A; was 1 / 2 / 4 / 9 / 20) | data file (`items_artifacts.json`) | Per grade; Option A eliminates the Grade 2→3 cliff and same-base cross-tier inversions (`market.md` F6, OQ #2a) and pairs with `tier2_class_mult = [1.00, 1.20, 1.45]` (`WorldEconomy._calibrate()` re-run required on implementation) |
| affix count | int | 0 / 1 / 2 / 3 / 4 | data file | Per grade |
| tier | int | 0–4 | caller | The realm the item is made for |
| damage_type | enum | Physical (default), any Combat Damage Types type but Soul (Soul comes only from soul arts, Combat Damage Types' type table and Combat rule 24) | data file (base) | The type of the piece's attack; its element is a tag (review D5) |
| power_scale, value_scale | float | 1 / 10 / 100 / 1,000 / 10,000; 1 / 8 / 60 / 400 / 3,000 | data file | Per tier |
| extra_slots_by_realm | int | 2 / 3 / 4 / 5 / 6 | data file | Extra slots by realm, before thần thức |
| ds_ref[r] | float | 45 / 135 / 450 / 1,350 / 4,500 | Combat Defence & Healing Formulas D (talent 45 × `than_thuc_mult`) | The realm's reference thần thức, the same one the ward slots read |
| artifact_slot_sense_step | float | 1.75 (1.5–2.0) | data file (**change**, new 2026-11-13) | +1 extra slot at 1.75 × `ds_ref`, +2 at 3.5 ×, and so on with no cap |
| element_chance | float | 0.6 | data file | Chance an artifact has an element |

**The affix pool** (`items_artifacts.json` `affixes`; keys checked against the Modifier catalogue by rule 19):

| Affix | Key | Range | Weight |
|---|---|---|---|
| Liệt | `artifact_attack_pct` | 10–30 | 20 |
| Kiên | `artifact_defense_pct` | 10–30 | 20 |
| Linh | `than_thuc_pct` (**change** 2026-11-13: was `than_thuc_cost_pct` −10 to −30, a cost no piece has now; 7–18 keeps `w_affix` at 12.8 W) | 7–18 | 12 |
| Tụ Khí | `cultivation_speed_pct` | 2–6 | 8 |
| Hộ Thân | `khi_huyet_pct` | 5–15 | 12 |
| Dưỡng Sinh | `dan_doc_resist_pct` | 5–15 | 8 |
| Tĩnh Tâm | `tam_ma_resist_pct` | 5–15 | 8 |
| Phúc Duyên | `khi_van` | 2–6 | 5 |
| (element word) | `element_affinity_pct`, element-bound | 10–25 | 15 |
| Thiết Bích (**change**, new; in the game's pool 2026-11-13, stored with its Physical scope until fights read resistance) | `resist_pct` Physical, in points | 5–15 (a guess; Black Iron Armour's 11.1 sits inside) | 10 |

No rolled affix is Chaos resistance or any other rare modifier (rule 19; this closes Combat Damage Types Open
Question 3 from this side).

**Affix roll.** For each affix slot, one affix is picked by weight from the 10 in the pool without replacement. A ring or
necklace rolls from the pool without Liệt and Kiên, which act on artifact attack and defence it does not have (user decision 2026-11-13). An
element-bound affix on an item with no element skips that slot, so the item has one affix fewer. Each value is
`snapped(uniform(min, max), 0.1)`. Affixes change neither attack, defense nor value; they apply through Character Stats
and Combat.

**Output Range:** Phi Kiếm's attack runs 30 to 900,000 and its value **20 to 240,000** across grades and tiers under Option A (was 20 to 1,200,000 under legacy `value_mult`).

**Example:** Phi Kiếm at tier 1, grade 2: scale 17, attack **510**, value `round_half_up(20 × 1.9 × 8) =` **304**, two affixes. Ấn (`base_value = 25`) at tier 0, grade 1: attack 52, defense 6.5, value `round_half_up(25 × 1.35 × 1) =` **34**. A Kết Đan character with thần thức 800 (1.78 × `ds_ref` 450) wears 5 + 4 + floor(800 / 787.5) = **10** pieces.

**Non-artifact kind base valuations (synced 2026-11-29 from Approved `#16`, `#18`, `#19`, `#20`):**
- **`diagram_manual` (`#20` F3 / OQ #3e):** `ItemFactory.diagram_manual` stamps `"value": diagram_manual_base_value[grade]` with **`diagram_manual_base_value = [40, 200, 1200, 6000, 30000]`** for grades `0..4` (`crafting_diagrams.json`), so `value_of` is never `1` LT.
- **`beast_egg` & `insect_brood` (`#19` Rules 6, 8):** store `"value"` (NOT `"base_value"`): eggs **`[120, 450, 2200, 12000, 45000]`** LT for rarity `1..5`; broods **`[120, 500, 2600, 15000, 60000]`** LT for tier `0..4`.
- **`artifact_blueprint` (`#16` Rule 6):** `max(1, ceil(base.base_value · tier[blueprint_min_tier[grade]].value_scale · grade.value_mult · 1.5 − 1e-6))` (`blueprint_min_tier = [0, 0, 1, 2]`, using Option A `grade.value_mult`).
- **`talisman_pattern` & `is_phu_bao` (`#18` Rule 6, F5):** standard rare patterns (`rarity 2..5`) `[150, 600, 2400, 9000]` LT; *Phù Bảo* patterns (`T2..T4`, `rarity 4..6`) `[2400, 6000, 12000]` LT; *Phù Bảo* instances (`charges ≥ 1`) prorate `value_of = round_half_up(full_value · charges / max(1, max_charges))` (`full_value = 6,300 / 36,000 / 216,000` LT for `T2 / T3 / T4`).

### E. Role tags

The default_role formula is defined as:

`a = attack / (attack + defense)` ; role = **weapon** if `a ≥ weapon_min`, **ward_gear** if `a ≤ ward_max`, otherwise **utility**. An authored `roles` list on the base replaces this. **body_gear** is only ever authored.

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| attack, defense | float | ≥ 0 | data file | The base's values, before grade and tier |
| weapon_min, ward_max | float | 0.70, 0.30 | data file (**change**) | Thresholds; guesses |
| roles | list | weapon, ward_gear, body_gear, utility | data file (**change**) | Authored override |

**Output Range:** one or more roles. A base with no attack and no defence is utility.

| Base | Attack / defence | a | Role |
|---|---|---|---|
| Phi Kiếm | 30 / 0 | 1.00 | weapon |
| Ấn | 40 / 5 | 0.89 | weapon |
| Phiến | 32 / 5 | 0.86 | weapon |
| Châm | 22 / 0 | 1.00 | weapon |
| Hồ Lô | 25 / 10 | 0.71 | weapon, utility (authored) |
| Kỳ | 15 / 15 | 0.50 | utility |
| Chuông | 10 / 25 | 0.29 | ward_gear |
| Thuẫn | 0 / 35 | 0.00 | ward_gear |
| Giáp | 0 / 30 | 0.00 | body_gear (authored) |
| Nhẫn (ring; **change**, new) | 0 / 0 | — | ring (authored); affixes only |
| Ngọc Bội (necklace or jade pendant; **change**, new) | 0 / 0 | — | necklace (authored); affixes only |
| Đạo Bào (robe; **change**, new; user decision 2026-11-12) | 0 / less than Giáp | 0.00 | body_gear (authored); light armour: less body defence than Giáp, its affixes lean to resistance and thần thức; numbers at the catalogue pass |

**Example:** Chuông: attack 10, defence 25, so a = 10 / (10 + 25) = 0.29, at or under 0.30, so **ward_gear**.

### F. Budgets

**Reward bounds** (review ID-05, D4). A reward from an event, a quest or a tribulation boss is within bounds when it
passes the per-kind checks below (the rarity cap for herbs, materials, artifacts and techniques; `pill_price_max`,
`herb_age_max`, `linh_thach_max` and the whitelist). Pills, talismans and treasures have no rarity cap, so their bound
is their price. **The Legendary exception** (user decision 2026-11-10): a Legendary quest's one item (Quests rule 14,
`legendary_rarity_bonus`) may sit one ladder rank above `realm_rarity_cap[realm]`, for the kinds that have a cap, and never above
`rarity_max`; the lint passes it when the quest record marks it `legendary_reward: true`, and the generator's clamp is not used for it. The lint, not the generator clamp, applies these bounds to quest
and boss rewards (Heavenly Tribulation rule 9).

The realm_rarity_cap formula is defined as (**change**: replaces four per-realm keys, with the same results):

`cap[kind] = realm_rarity_cap[realm] − kind_offset[kind]`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| realm_rarity_cap | int | 3 / 4 / 5 / 5 / 5 | data file (`events_budgets.json`) | One cap per realm on the ladder |
| default_rarity_offset | int | −1 | data file | Replaces `default_artifact_grade_offset` and `default_cong_phap_tier_offset`, both −1 |

| Realm | Ladder cap | Herb | Material | Artifact grade | Technique tier |
|---|---|---|---|---|---|
| Qi Refining | 3 | 3 | 2 | 2 | 1 |
| Foundation Establishment | 4 | 4 | 3 | 3 | 2 |
| Core Formation | 5 | 5 | 4 | 4 | 3 |
| Nascent Soul | 5 | 5 | 4 | 4 | 3 |
| Deity Transformation | 5 | 5 | 4 | 4 | 3 |

**Output Range:** every derived cap equals today's value. These stay as they are: `pill_price_max` (a price cap, because the
ladder is too coarse above Core Formation), `herb_age_max`, `linh_thach_max`, the `treasures` whitelist (it overrides the
rarity cap: Linh Căn Quả is rank 5 and allowed from Foundation Establishment) and the Market's stock keys. Where the
Market reads `material_rarity_max` today, it reads the derived material cap. Pills, talismans and treasures have no rarity cap.

**Known gap (user decision 2026-11-06: leave and measure; compressed 2026-11-29 under Option A).** The rarity cap bounds an artifact's power, not its value. Under legacy `value_mult` (`[1, 2, 4, 9, 20]`), one artifact at the cap ran 0.75× to 6× the realm's `linh_thach_max`; Option A compression (`[1.0, 1.35, 1.9, 2.8, 4.0]`, `market.md` F6) lowers peak rolled artifact value to ~0.48×–1.20× `linh_thach_max` and removes the Grade 2→3 cliff. Formulas H and `WorldEconomy._calibrate()` continue to watch it.

**Example:** at Foundation Establishment, an artifact's grade cap is 4 − 1 = **3**, and the default grade is 3 − 1 = **2**.

### G. Stacks

The stack_key formula (`add_or_merge`, synced 2026-11-29 with `market.md` Rule 9 / OQ #2h, `artifact-refining.md` Rule 6, and `talismans.md` Rule 6) is defined as:

`stack_key = (kind, template, quality, tier, grade, bound, reserved, origin_market)` (with safe `item.get("template", "")` defaulting; scoped to the same `owner_id` inside `add_or_merge` / `WorldDB`) ; two stackable records owned by the same owner merge iff all 8 keys are equal ; `qty = qty_a + qty_b`

The stack_value formula is defined as:

`stack_value = value_of(unit) · qty`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| kind | string | `pill`, `material`, normal `talisman` (`is_phu_bao != true`), `artifact_blueprint` | record | Kinds that stack in `add_or_merge` (`artifact_blueprint` stacks on `template = named_id` and `grade`, splitting atomically to `qty == 1` on Tier-2 market channels per `market.md` Rule 9) |
| template | string | template ID or `""` | record | `item.get("template", "")` (`named_id` for `artifact_blueprint`) |
| quality | int | 0–3 | record | Pills only (`0` otherwise) |
| tier | int | 0–4 | record | **Change (2026-11-29):** talisman tier (`0` otherwise), keeping T0–T4 talismans distinct (`talismans.md` Rule 6) |
| grade | int | 0–3 | record | **Change (2026-11-29):** blueprint grade (`1–3` for `artifact_blueprint`, `0` otherwise; `market.md` Rule 9) |
| bound, reserved | bool | — | record | **Change:** part of the key, so a bound or crafting-escrow (`reserved`) stack never merges with a free one |
| origin_market | string | market ID or `""` | record | **Change (2026-11-29):** Trade Goods (`#45`) / Market (`#20`) provenance key so tariff origins never mix |
| qty | int | ≥ 1 | record | Units |

**Output Range:** Strictly non-merging instance kinds — **`is_phu_bao: true` Talisman Treasures, rolled/named `artifact`s, `herb`s (individual ages), `cong_phap` technique manuals, `diagram_manual`s, `talisman_pattern`s, `storage` pouches/bags/rings, `beast_egg`s, `insect_brood`s, and `treasure`s** — NEVER merge in `add_or_merge`. Stackable Tier-2 items (`max_uses` permanent `pill`s and `grade >= 2` `artifact_blueprint`s) split atomically to `qty == 1` on every Tier-2 market verb (`pawn`, `buy_showcase`, `barter`, `consign`; `market.md` Rule 9). A pill's unit value truncates before it is multiplied.

**Example:** three Hồi Xuân Đan at quality 1 with matching `origin_market`, `bound = false`, `reserved = false`: 3 × 27 = **81**.

### H. Harness measures

All thresholds are proposals with no source; set them after the first run.

| Measure | Alarm |
|---|---|
| Records per cultivator, and the world total at 5,000 cultivators | World above about 200,000, or one cultivator above 200 |
| Item wealth against spirit stones, per realm: `Σ value_of · qty / Σ linh thạch` | Drift above 2× over 100 years |
| Value created against removed, per kind and year | Above 1.5 over 50 years |
| Share of records at rank 5–6 | Above 5 % |
| Breakthrough main herbs in random Market stock | Any (a hard invariant) |
| Craft margin (Trade Goods Formula J) among unrestricted recipes | Above 2.5 with a profit per brew of 600 or more |
| Equipped artifacts their owner cannot control | Above 25 % |

### I. Named-item budget

A named item's plain modifiers get the same budget as a rolled artifact of the same grade (user decision 2026-11-12). Its
Effects stay unpriced (Effects System; user decision 2026-11-08), so the Effect is what a named item adds on top.

The named_W_max formula is defined as:

`named_W_max = affix_count[grade] · w_affix` ; `w_affix = Σ (weight · W(mid roll)) / Σ weight` over the rolled affix pool

The lint passes a named template when `Σ W(modifiers) ≤ named_W_max · named_W_tolerance`.

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| affix_count[grade] | int | 1 / 2 / 3 / 4 for grades 1–4 | data file (`items_artifacts.json`) | As for a rolled artifact. A named treasure uses the grade one rank below its rarity (rarity 4 → 3, rarity 5 → 4) |
| W(modifier) | float | ≥ 0 | Modifier System (catalogue prices) | The price of each modifier on the template; a rare modifier costs its rare price (10–30 W) |
| W(mid roll) | float | 0.4–22.8 | calculated | An affix's price at the middle of its roll range |
| w_affix | float | about 12.8 W | calculated by the lint from the pool | What one rolled affix is worth on average |
| named_W_tolerance | float | 1.05 (user decision 2026-11-13; was 1.25: the 168 catalogue items top out at 1.03) | data file (**change**: new) | How far over the budget a template may go |
| unique_rarity_min | int | 5 | data file (**change**: new) | The rarity from which a named item is unique (rule 20c) |

**Output Range:** `named_W_max` runs from about 12.8 W at grade 1 to about 51 W at grade 4, so the lint passes up to
about 13.4 W and 53.7 W.

**How `w_affix` comes out at 12.8 W.** Mid-roll prices with today's pool: Liệt and Kiên 20 × 0.6 = 12 (weight 20 each);
Linh 20 × 0.8 = 16 (12); Tụ Khí 4 × 2.2 = 8.8 (8); Hộ Thân 10 × 0.6 = 6 (12); Dưỡng Sinh 10 × 1.6 = 16 (8); Tĩnh Tâm
10 × 1.5 = 15 (8); Phúc Duyên 4 × 5 = 20 (5); element affinity 17.5 × 1.3 = 22.75 (15); Thiết Bích 10 points × 0.04 =
0.4 (10). The weighted sum is 1,507.65 over a weight of 118, so **12.8 W**. A change to the pool or a price moves it, and
the lint recomputes it.

**Example:** a Thượng-grade (grade 3) named sword gets 3 × 12.8 = **38.3 W** of plain modifiers, the same as an average
rolled Thượng piece, and the lint passes up to 40.2 W. A rare +1 art slot (20 W) would use about half of it. Its Effect
comes on top, unpriced.

**Authoring target** (user decision 2026-11-12). A named item spends 80–100 % of its budget. An item whose main value is
a strong enabler may spend down to about 60 %, and says why. The lint reports a lower spend as a note, never a finding.

**Reserve arts** (user decision 2026-11-12). A reserve art (rule 21) pays by reserving a share ρ of maximum linh lực, so
its granted modifiers are priced against that reservation, **on top of** the item's budget:

`reserve_W_max = reserve_w_rate · 100 · ρ`

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| ρ | float | 0.05–0.90 | item record | The reserved share (all reservations together stay under `reserve_cap` 0.9, Combat Defence & Healing Formulas C) |
| reserve_w_rate | float | 1.0 (a guess) | data file (**change**: new) | W of modifiers per percentage point reserved; anchored on maximum linh lực's own price, 1.0 W per 1 % |

An Effect inside a reserve art stays unpriced. A reserved **ward** keeps its own price check (Combat Defence & Healing
Formulas F) and is not priced here.

**Example:** Hearth Aura reserves 12 %, so it may grant up to 12 W; its +25 % stack duration and +10 % stack effect
[hoa, debuff] cost 5.0 + 2.5 = 7.5 W.

### J. Item sets (new, 2026-11-25)

Rule 22. **None of the 166 proposed sets is priced yet** (R7 ruling: unpriced until the item pass), so the output ranges
below are the budget, not measured spends.

**J1. Pieces worn and the bonuses on.**

The n_worn formula is defined as:

`n_worn(s, c) = |{ t ∈ pieces(s) : c wears a record of template t that counts under rule 11 }|`

`mods_on = (n_worn ≥ set_bonus_min_pieces)` ; `effect_on = (n_worn = |pieces(s)|)`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| s | set record | — | `items_sets.json` (**change**: new; cached reverse lookup `ItemSets.set_of(gd, named_id)` → set ID or `""`, `market.md` F6 / OQ #3e) | The set |
| c | character | — | World Database | The wearer |
| pieces(s) | set of template ids | 2–5 ids | set record | The set's distinct pieces; two records of one template count once |
| n_worn | int | 0–5 | calculated | Distinct pieces `c` wears that count under rule 11 (base slot, extra slot within the count, or the one `single_artifact` piece) |
| set_bonus_min_pieces | int | 2 | data file (**change**: new) | Pieces worn for the 2-piece Modifiers (R7) |
| mods_on, effect_on | bool | — | calculated | Whether the 2-piece Modifiers and the full-set Effect apply |

**Output Range:** `n_worn` from 0 to the set's size. Nothing applies below 2; the Modifiers apply from 2; the Effect
applies only at the full set, and for a 2-piece set both apply at 2.

**Example:** the Ice Heart Regalia has 3 pieces. Sở Ngọc Hồ wears two, so `n_worn` = 2: `mods_on` (+8 % linh lực,
+10 % heart-demon resistance), `effect_on` false. Tiết Hàn Mai wears the third: `n_worn` = 1, nothing. If Sở comes to
wear the Mirror as well, `n_worn` = 3 and the Effect, The Keeper's Stillness, switches on.

**J2. The 2-piece Modifier budget.**

The set_W_max formula is defined as:

`set_W_max = set_W_share · named_W_max[g_set]` ; `g_set = min(grade of each piece)`

The lint passes a set when `Σ W(2-piece modifiers) ≤ set_W_max · named_W_tolerance`. The full-set Effect is unpriced and
is not counted.

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| set_W_share | float | 0.5 (guess, from R7's "about half a single item's budget") | data file (**change**: new) | The share of one item's plain-modifier budget a set's 2-piece bonus may spend |
| named_W_max[g] | float | about 12.8 / 25.6 / 38.3 / 51 W for grades 1–4 | Formulas I | One named item's plain-modifier budget at grade `g` |
| g_set | int | 1–4 | calculated | The **lowest** grade among the pieces (a guess: the weakest piece bounds the set, so a grade-4 piece paired with a grade-2 piece is not priced as two grade-4s). A treasure uses its Formulas I grade (rarity − 1) |
| W(modifier) | float | ≥ 0 | Modifier System | Each 2-piece modifier's price; a rare modifier costs its rare price, as on a named item |
| named_W_tolerance | float | 1.05 | Formulas I | Shared with named items |

**Output Range:** `set_W_max` runs from about 6.4 W (grade 1) to about 25.6 W (grade 4), so the lint passes up to about
6.7 W and 26.8 W.

**Example:** a set of two grade-3 pieces gets 0.5 × 38.3 = **19.2 W** of 2-piece Modifiers, and the lint passes up to
20.1 W. A set of one grade-4 and one grade-2 piece gets 0.5 × 25.6 = **12.8 W** (passes up to 13.4 W).

**J3. The cast's gear list (read from World Generation; stated here because rule 22e sizes sets by it).**

The n_gear formula is defined as:

`n_gear(r) = min(artifacts_base + r · artifacts_per_realm, artifacts_max)`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| r | int | 0–4 | the person's realm index | 0 Luyện Khí, 1 Trúc Cơ, 2 Kết Đan, 3 Nguyên Anh, 4 Hóa Thần |
| artifacts_base, artifacts_per_realm | int | 1, 1 | data file (`world_generation.json`, built) | The gear count at Luyện Khí and its growth per realm, for random NPCs and the cast build format alike |
| artifacts_max | int | 3 | data file (`world_generation.json`, built) | The longest gear list; owned by World Generation / NPC Build Generation |
| n_gear | int | 1–3 | calculated | Pieces an authored cast member wears |

**Output Range:** 1 / 2 / 3 / 3 / 3 from Luyện Khí to Hóa Thần. A set meant to be whole on its holder has at most
`n_gear(r)` pieces; the one planned exception is the Luyện Khí 2-piece set (rule 22e), sized to `n_gear(1)` = 2.

**Example:** a Luyện Khí disciple has `n_gear(0)` = 1. She wears the Thawing Brazier and keeps the Ember Pendant in her
pack, so `n_worn` = 1 and nothing applies. At Trúc Cơ `n_gear(1)` = 2, the pendant is equipped, `n_worn` = 2, and the
set's Modifiers and Effect both switch on.

## Edge Cases

**Records and data**

- **If an artifact's base is removed from data:** it is treated as a missing template, keeping its rolled numbers.
- **If a template fails the load lint:** the game does not start in development, and the failing template is named.
- **If a saved record points at a template that no longer exists:** the record is kept, shows its stored name with value 1, and can only be held or sold. The loader logs it.
- **If a template's numbers change in data:** template-read values follow on the next load, and rolled values on existing records stay as they are (rule 2).
- **If an item's owner no longer exists at save time:** it is a data error, logged and reported; the item moves to no owner rather than vanishing.

**Generation**

- **If a request is above its budget:** a rarity, grade, tier or age is clamped to the cap and the clamp is logged, so the event still gets an item. A treasure off the whitelist, an over-budget pill or an unknown template is dropped with a warning.
- **If no template fits a rarity and element:** the element filter is dropped first (as built), then the lowest rarity is used. A manual tier with no template falls to the top common tier.
- **If a flavour name is over 40 characters:** it is cut to 40.
- **If an element-bound affix is rolled on an item with no element:** that slot is skipped, and the item has one affix fewer (as built).
- **If a treasure is above the rarity cap but in the realm's whitelist:** the whitelist wins.

**Stacks and values**

- **If part of a stack is sold, given or used:** the stack splits; the moved units keep every field and merge at their destination if a key matches.
- **If two stacks have different owners or flags:** they never merge.
- **If a herb's age is 0:** it counts as 0 equivalents and its value is at least 1.
- **If an affix value is negative:** it stands. No affix in today's pool is negative (Linh was, until 2026-11-13).

**Using and equipping**

- **If a use is refused:** the item stays, and nothing is consumed.
- **If an effect fails after it started:** the item is consumed only after the effect reports success, so a failed effect leaves the item.
- **If an automatic caller gives no action:** the call is refused and logged. The item is not used.
- **If an item has several categories and a craft takes it:** the crafting action consumes it, and no consumable effect fires.
- **If no free slot fits the piece:** it is refused. Any piece fits a free extra slot (rule 11), so this happens only when the base slot for its role is taken and every extra slot is full.
- **If a second armour is worn in an extra slot:** it counts in full; Combat Defence & Healing adds every body_gear piece's defence to `a_b` (its Formulas A2), so stacked armour is allowed and watched (Open Question 22).
- **If a ring or necklace sits in an extra slot:** it counts like any extra piece.
- **If a character advances a realm:** its extra slots grow at once; nothing moves by itself.
- **If more extra pieces are worn than there are extra slots:** those past the count, in equip order, stay equipped, add nothing and warn. A piece in a base slot always counts.
- **If thần thức falls, or an `artifact_slots` source is removed:** the extra-slot count falls; extra pieces stay equipped in order, and those past the count add nothing until a slot frees up.
- **If a piece in an extra slot grants thần thức or `artifact_slots`:** the grant counts everywhere else, but not toward the slot count, so no piece opens its own slot. The same grant on a piece in a base slot counts.
- **If an equipped item is sold, given or stolen:** it is unequipped first, with the rule 12 preview for a player action. A theft has no preview.

**Ownership**

- **If a character dies holding items:** unbound items go to the killer, or become Lost at the place of death when there is none (a natural death); the resolving system makes the call (rule 14), and the Item Database requires a valid new owner and rejects any other.
- **If a bound item's owner dies:** it becomes Lost at that place and stays bound.
- **If a reserved item's source is lost:** Cultivation Techniques rule 18 reissues it through the Market.
- **If a herb is planted:** it stays owned by the planter, and its plot is on the record.

**Named items** (rule 20, Formulas I)

- **If a source asks for a unique named item that already exists:** the request is refused and logged, and the source falls back to its next reward (for an event, its budgeted generated item). Nothing is duplicated.
- **If two sources make the same unique item in one tick:** the first record written wins; the second request is refused as above.
- **If a unique item's holder dies:** rule 14 applies unchanged (to the killer, or Lost at the place), so the item stays unique and in the world.
- **If a unique item is destroyed:** its record is removed and logged; whether it may appear again is Open Question 18 (assumption: yes).
- **If a named template's modifiers cost more than `named_W_max · named_W_tolerance`:** the lint rejects it and names the template, its total and its budget.
- **If a named template names an Effect id or a modifier key that does not exist:** the lint rejects it.
- **If a unique template lists crafting as a source:** the lint rejects it.
- **If a named template's rarity is lowered below `unique_rarity_min` after copies existed as unique:** nothing changes on existing records; sources may then make more.
- **If an event's narration names a named item:** it may only name one the engine has already created (rule 16); the LLM never invents a named item.

**Item sets and signature items** (rules 20f, 20g, 22, Formulas J; new 2026-11-25)

- **If a set piece is held but not equipped:** it counts nothing (rule 22c). Equipping it raises `n_worn` at once, and the next loadout compile applies whatever the new count switches on.
- **If a set piece sits past the extra-slot count, or is a second extra piece under `single_artifact`:** it counts nothing, as it adds nothing under rule 11. When a slot frees up and the piece counts again, it counts toward its set again.
- **If a wearer wears two records of the same repeatable piece:** they count as one piece; a 2-piece set is never whole from two copies of one piece.
- **If a set is split between two people:** each is counted alone. A holder wearing 2 of 3 pieces gets the 2-piece Modifiers; a holder wearing 1 gets nothing from the set.
- **If two people each wear a whole copy of a repeatable set:** both get every bonus. A set with any unique piece can be whole for one person only, because that piece exists once (rule 20c).
- **If a unique set piece is destroyed:** its set cannot be whole until the piece returns after `unique_return_years` (rule 20c). A wearer of the remaining pieces keeps the 2-piece Modifiers while they still wear 2.
- **If a set piece has `base: null`:** it cannot be equipped (it has no role), the lint reports it, and its set can never be whole until a base exists. On the 2026-11-25 proposals this is 5 items and 3 sets (Open Question 27).
- **If a piece's `set` names a set that does not list it, or a set lists a piece whose `set` names another set:** the lint rejects both records.
- **If a set lists a catalogue item from `design/items/` as a piece** (some 2026-11-25 sets do, such as `ice-moonrime-sword`): the catalogue item gains the `set` field at the item pass; until then the lint reports the missing field.
- **If an authored set Effect says "while you hold" the set:** it is read as "while you wear" (rule 22c). The item pass rewords it; 24 set Effects on the 2026-11-25 proposals use "hold" or "carry".
- **If a set bonus and a piece give the same modifier key:** they add, as any two Modifier lines do (Modifier System).
- **If a Luyện Khí cast member's held second piece is gone when they reach Trúc Cơ** (sold, stolen, lost): nothing in the set switches on. What fills the new slot is NPC Builds' call (Open Question 30); today nothing re-equips an NPC at a breakthrough, so it stays empty.
- **If a cast member wears more set pieces than their gear list allows:** the depth checker reports any build whose gear list is not `n_gear(r)` long (`tools/design/world/depth_check.py`, "gear pieces, want"), and the export check `export_world.py --check` should refuse one (a back-link owed by World Generation rule 6; today it checks only that each gear id exists). A 4-5 piece set therefore cannot be whole on any authored person (rule 22f).
- **If a set or item Effect needs an engine feature that does not exist yet** (delayed damage, timer-delay immunity, tick-to-heal, a foe clock stop, a mist tag, Charmed or Sleep holding the caster's arts): the Effect stays as written and waits for the combat port, which lists the features in `design/world/depth/builds/engine-wishes.md` (ruling group 8). Until a feature is built, the Effect does nothing (Open Question 31).
- **If an Effect reads the environment, or holds an "at most N" limit:** it breaks rule 20g; the item pass rewrites it before export (Open Question 29).

## Dependencies

**Upstream (the Item Database needs these).**

| System | Type | Interface | State |
|---|---|---|---|
| World Database (#3) | Hard | The `items` table, owner index, event log | Built, no GDD |
| Config (#1), Sim Core (#2) | Hard | Data files, seeded streams, Breakdown | Built, no GDD |
| Character Stats (#7) | Soft | The lifespan cap for the rule 12 preview; the `artifact_slots` key, which adds extra slots (rule 11) | GDD in review |
| Modifier System (#40) | Soft | Catalogue keys and prices for affixes; rare modifiers on named items only; keys and prices for set 2-piece Modifiers (rule 22, Formulas J2; 2026-11-25) | Approved |
| Effects System (#41) | Soft | The Effect records named items host (rule 20) and full-set Effects (rule 22; 2026-11-25) | Approved |
| World Generation (#27) | Soft | The authored cast: each signature item's `holder`, and the cast build's gear list (`1 + realm index` pieces, at most 3) that set sizes follow (rules 20f, 22e, Formulas J3; new 2026-11-25) | GDD designed; the 2026-11-25 cast and items are proposals in `design/world/depth/` |

**Downstream (these need the Item Database).**

| System | Type | Interface | State |
|---|---|---|---|
| Character Stats (#7) | Hard | Equipped affixes, timed pill effects, lifespan pill years | GDD in review; lists Item DB |
| Realms (#8) | Hard | Breakthrough pills and talismans, the removal preview | GDD in review; lists Item DB |
| Cultivation Techniques (#9) | Hard | Manuals, generated commons, the reserved flag | GDD in review; lists Item DB |
| Đạo Đồ (#10) | — | Retired 2026-11-10 with the Đạo Ấn key (hidden clusters retired) | — |
| Spirit Herbs (#14), Alchemy (#15) | Hard | Herbs, pills, potency | Built, no GDD |
| Artifact Refining (#16) | Hard | 22 bases, 10-entry affix pool, 131 repeatable named templates (`is_unique`, `"craft"`), `artifact_blueprint` (`kind_offset: 2`, 8-key `stack_key`), permanent `bound: true` (Personal Custom / Named / Tier Raise / Mode-B Elevation) + `0`-LT `Discard / Relinquish`, Tier Raising (Rule 20b), Natal `natal_seasons` (Rule 15) | Approved 2026-11-29 (`design/gdd/artifact-refining.md`) |
| Formations (#17) | Hard | `diagram_manual` item kind (`ItemFactory.diagram_manual` stamping `"value": diagram_manual_base_value[grade]`, `grade 0–4 → rarity 1–5`) | GDD designed (`design/gdd/formations.md`), pending review |
| Talismans (#18) | Hard | Scaled/fixed normal talismans (8-key `stack_key` with `tier`), non-stacking `is_phu_bao: true` Talisman Treasures (`charges`/`max_charges`, `rarity = tier + 2`, prorated `value_of`), `talisman_pattern` (`kind_offset: 0`), `reserved: true` escrow (`sealing_job.reserved_items`, distinct from `shelf_protected: true`) | Approved 2026-11-29 (`design/gdd/talismans.md`) |
| Spirit Beasts (#19) | Hard | Non-stacking `beast_egg` and `insect_brood` (`"value"` NOT `"base_value"`, `"element"`, `"tags"`, explicit `ItemRarity.of()` / `items_rarity.json` `kind_offset` branches `0` / `1`) | Approved 2026-11-29 (`design/gdd/spirit-beasts.md`) |
| Market (#20) | Hard | Option A `grade.value_mult` (`[1.0, 1.35, 1.9, 2.8, 4.0]`) + `round_half_up()` + `tier2_class_mult = [1.00, 1.20, 1.45]`, `diagram_manual` valuation, `ItemSets.set_of(gd, named_id)`, 8-key `stack_key` / `add_or_merge`, `storage` (`r 1–2` Tier-1 / `r >= 3` Tier-2), lifecycle/provenance flags (`bound`, `reserved`, `shelf_protected`, `consigned`, `shelf_origin`, `market_bought`, `auction_bought_s`, `destroyed_year`) | Approved 2026-11-29 (`design/gdd/market.md`) |
| Trade Goods (#45) | Hard | Templates, values and rarity of the 23 trade goods; the `trade` block; the craft margin lint (its Formula J replaces `pill_margin`); harvested herb ages fixed and wild ages by its Formula K (rule 15, Formula B) | Approved 2026-11-15 (design-review 12); its Open Question 14 amendments applied here 2026-11-15 |
| Combat (#21) | Hard for the full fight | Role tags, attack, defence, consumable arts; item arts by role, in the art slots, powered by the piece's number (rule 21, Open Question 23) | GDD designed, build on hold; today's duel reads artifacts directly |
| Combat Defence & Healing (#21a) | Hard for the full fight | Role tags and defence numbers, mapped to `a_w` and `a_b`; a second body_gear piece may be worn in an extra slot and counts (rule 11, Open Question 22) | Approved; build on hold |
| Combat Damage Types (#21b) | Hard for the full fight | Each base's `damage_type`; named items' art parts | Approved; build on hold |
| The Way (#39) | Soft | `artifact_slots` and refining for Kim Đạo and Kỹ Đạo facets | In review |
| Heavenly Tribulation (#22) | Soft | Consumable stock used in the waves; the rarity and value bounds that a boss `reward` must pass at lint, and the chosen reward item | GDD designed (`design/gdd/thien-kiep.md` rule 9, Formulas D); build on hold |
| Quests (#31) | Hard | Prices and rarity bounds for quest rewards; item classes for `deliver` and `craft` stages | GDD designed (`design/gdd/quests.md`), in review |
| Travel & Map (#25) | Soft | Maps, jade slips and told secrets as clue items; resources mapped to materials and herbs; `linh_thach_max` for the teleport fee and abode cost | GDD designed (`design/gdd/travel-map.md`), pending review |
| Event Engine (#23), LLM GM (#29) | Hard | Budgeted item requests | Built, no GDD |
| NPC Builds (#24), World Generation (#27), Living World (#28) | Hard | Items for NPCs and history; World Generation places every unique named item at world start and NPC Builds equips it (rule 20d); World Generation places the signature items with their authored holders (rule 20f), and NPC Builds equips a held set piece at breakthrough uncapped to Rule 11 `EquipSlots` (`artifacts_max = 3` kept strictly as worldgen starting budget; `npc-builds.md` Rules 4d & 6b, rule 22e) | Designed (`npc-builds.md`, `world-generation.md`, `living-world-tick.md`); named items and sets not built |
| Save/Load (#5) | Hard | Whole records; hybrid `SAVE_VERSION = 3` + fail-closed `w_meta` (ratified `save-load.md` OQ `#3` Option A; reconciled with `AC-ID-68` in Required ADR #1) | Approved (`save-load.md`) |
| Guidance (#35), Debug Terminal (#36), Game UI (#37), Balance Harness (#33) | Soft | `describe`, previews, counts | Terminal and Guidance built |
| Observer & God Mode (#50) | Soft | Allows God-Mode artifact grants/transfers and displays `w_world_ledgers.artifacts` (`artifact_provenance_max_entries = 32`) | Designed (`design/gdd/observer-god-mode.md`); lists Item DB |
| All-Agent NPC Agency, Travel & Emergent Arcs (#51) | Soft | Tracks unique relic holders (`derived_floor = 1`) and records provenance transfers via `WorldLedgers` | Designed (`design/gdd/npc-agency-and-arcs.md`); lists Item DB |

**Bidirectional check.** Character Stats, Realms, Cultivation Techniques, the Đạo Đồ, Combat, Combat Defence & Healing,
Combat Damage Types, the Modifier and Effects Systems, Quests, Heavenly Tribulation and the Way (`dao.md`, soft row 13) list this system. The systems index
row for #13 gains Character Stats as a soft dependency (the rule 12 read). No
circular dependency is added: crafts and effects act through their own systems, and this system never calls them back
except for the rule 12 preview, which is a read.

**Back-links owed by the 2026-11-25 amendment** (rules 20f, 20g, 22). World Generation (rule 6 should state the cast
build's gear list, `1 + realm index` pieces at most 3, that sets are sized to, and that signature items start with
their authored holders; its export check should refuse a gear list of the wrong length), the Effects System (full-set
Effects as a new host, and rule 20g's no-environment and no-caps limits), the Modifier System (set bonus lines with
source `set:<id>`), Combat (set lines read at loadout compile) and NPC Builds (`npc-builds.md`, equipping a held
set piece at a breakthrough). World Generation becomes a two-way dependency: it already lists this system for rule 20d.
*(Written 2026-11-25 in World Generation, Effects, the Modifier System and Combat; synced 2026-11-29 in Designed `npc-builds.md` Rules 4d & 6b.)*

**Back-link written 2026-11-25** (world-depth rulings; synced 2026-11-29): **NPC Traits** (#42, rule 8a) opens `craft:refining`
(`forge_scarred`) on a refiner; its effects (clamp-upward grade floor and `1.0×` Mode-A affix lock) are defined in Approved **Artifact Refining (`#16`)** Rule 10 (`artifact-refining.md`).

**Combat sub-systems (back-references added by the Combat revision #43, 2026-11-08).** This system and the four
systems split out of Combat depend on each other as follows.

- **Combat Defence & Healing (#21a):** ward_gear defence feeds ward strength, ward efficiency and gear block (up to a = 1); body_gear gives block and body shield (its Formulas A0, A2, B); resistance affixes.
- **Modifier System (#40):** affixes are catalogue modifiers; rare modifiers sit on named items only.
- **Effects System (#41):** named items host Effects (enablers, keystones, statuses).
- **Combat Damage Types (#21b):** an item's active art declares its damage types.

## Tuning Knobs

These values must live in data and never in code. Defaults are in Formulas. Safe ranges are left out on purpose, as in
Combat (user decision 2026-11-06), until real content and bot runs exist. Keys owned elsewhere, such as manual prices and
the Market's margin, stay with their owners.

| Knobs | What they affect |
|---|---|
| `rarity_max`, `kind_offset` (incl. `diagram_manual: 0`, `artifact_blueprint: 2`, `talisman_pattern: 0`, `beast_egg: 0`, `insect_brood: 1`, `storage: 0`), `pill_band_edges` | The shared ladder |
| Formula B's `s`, `x_k`, `d`, each herb's `mature_years` and `base_value` | Herb value over time: the harvest age, the plateau, where old herbs start to compound |
| Each recipe's `price`, `yield` and quality step | Pill value |
| Grade `power_mult`, Option A `value_mult` (`[1.0, 1.35, 1.9, 2.8, 4.0]`), `weight`, affix count; tier `power_scale`, `value_scale` | Artifact power and price (coupled with `market.md` F6 `tier2_class_mult = [1.00, 1.20, 1.45]` and `WorldEconomy._calibrate()`) |
| `diagram_manual_base_value` (`[40, 200, 1200, 6000, 30000]`), `beast_egg` `"value"` (`[120, 450, 2200, 12000, 45000]`), `insect_brood` `"value"` (`[120, 500, 2600, 15000, 60000]`) | Base spirit-stone valuations for formation diagram manuals, spirit-beast eggs and spirit-insect broods (synced 2026-11-29 from `#19` and `#20`) |
| `element_chance`, the affix pool and its weights | What generated artifacts look like |
| `equip.base_slots` (1 weapon, 1 armour, 2 rings, 1 necklace), `equip.extra_slots_by_realm` (2 / 3 / 4 / 5 / 6), both replacing `equip.max_slots`; `artifact_slot_sense_step` (1.75, safe 1.5–2.0: thần thức per further extra slot, as a multiple of `ds_ref`; lower gives soul cultivators more pieces); `artifact_slots` (a Character Stats key, rare, 25 W per extra slot in the Modifier catalogue) | How many pieces a build wears |
| `weapon_min`, `ward_max`, each base's `roles` | Equippable roles |
| `realm_rarity_cap`, `default_rarity_offset` | Event reward strength |
| `unique_rarity_min` | Which named items are unique in a world and which repeat (rule 20c) |
| `unique_return_years` (50, a guess) | How long a destroyed unique item stays gone (rule 20c) |
| `holder_realm_min` (2, Kết Đan; safe 1–3) | The lowest realm World Generation gives a unique named item to at world start (rule 20d); lower puts uniques in reach earlier |
| `lost_decay_years` (30, a guess), `lost_decay_rarity_max` (4) | How long ordinary Lost items last, and from which rarity they never decay (rule 14) |
| `reserve_w_rate` (1.0, a guess) | How much a reserve art may grant per point of linh lực it reserves (Formulas I) |
| `named_W_tolerance` (`w_affix` is computed, not set) | How much plain power a named item may carry beside its Effects (Formulas I) |
| `set_W_share` (0.5, a guess; safe 0.3–0.7; new 2026-11-25) | How much a set's 2-piece Modifiers may spend, as a share of one item's budget (Formulas J2). Lower makes a set worth wearing only for its Effect; higher makes two pieces of a set beat two better unrelated pieces |
| `set_bonus_min_pieces` (2; new 2026-11-25) | Pieces worn for the 2-piece Modifiers (Formulas J1). R7 fixes it at 2; raising it would leave every 2-piece set paying only at full |
| `set_size_min`, `set_size_max` (2, 5; new 2026-11-25) | The pieces a set may have (rule 22a), checked by the lint |
| `artifacts_max` (3; with `artifacts_base` 1 and `artifacts_per_realm` 1, in `world_generation.json`; owned by World Generation, read here) | How many pieces the longest cast gear list holds, and so the largest set an authored person can wear whole (rule 22e, f; Formulas J3; Open Question 26) |

**Knobs that move together.** `kind_offset` and `realm_rarity_cap` together set every kind's cap, so a change to one must be
checked against the built caps (AC-ID-07). Breakthrough recipe herbs and `min_age` are owned by Realms and are calibrated:
never change a herb's `mature_years` or `base_value` without re-running Realms' pill supply.

## Visual/Audio Requirements

Art and audio are deferred with the Game UI (#37). The one binding need is the concept's art pillar "Glyphs, not paintings":
a new item needs no hand-painted asset, so a record's kind, element, rarity and role must be enough to compose its icon.
The terminal shows rarity through a colour and always through a word as well, so nothing depends on colour alone.

## Game Feel

- **Finding something:** a rare item is announced with its rarity and what it could do for this build, so the moment reads as
  luck the player can use.
- **Nothing is mysterious:** every item's value and derived numbers are one step away (rule 17).
- **Time is visible:** a herb shows its age; a Planted herb also shows what its next doubling is worth, so tending a
  field feels like saving (a harvested herb's age is fixed, rule 15).

## UI Requirements

| Screen or element | Must show | Must allow |
|---|---|---|
| Inventory | Items grouped by category, an item appearing under each of its categories, with rarity and value | Filter by category, tag and rarity; pick an action |
| Item detail | `describe` line, categories, tags, rarity, value and any Breakdown (rule 17) | Each action its categories grant, with bound items showing that they cannot be traded |
| Equip panel | Equipped pieces, base and extra slots used and the count, the thần thức the next extra slot needs, roles; for each set with a piece worn, its name, pieces worn of its size, the bonus on and the bonus the next piece adds (rule 22b; 2026-11-25) | Equip and unequip, with the rule 12 preview on a removal that would end a life |
| Use preview | The effect and the choice or irreversible result that needs it | Confirm or back out |

All of these work in the Debug Terminal first, with numbered menus as elsewhere.

> **📌 UX Flag — Item Database:** this system has UI requirements. In Pre-Production, run `/ux-design` for the inventory and
> equip screens before writing epics. Stories that touch this UI should cite `design/ux/[screen].md`, not this GDD.

## Cross-References

| This GDD | Refers to | Mechanic or value | Note |
|---|---|---|---|
| Rules 11, 12 | canh-gioi.md rule 14 | A removal that would end a life needs confirmation | This GDD owns the preview |
| Rule 12 | character-stats.md rules on pills, Formulas I | Lifespan pill years, timed effects, the cap | Read only |
| Rule 13, Edge Cases | cong-phap.md rule 18 | The reserved manual and its fallback | This GDD owns the flag |
| Rule 2, Formulas A | cong-phap.md rules 2, 17, Formulas E | Manuals, tiers, price | Not redefined here |
| Rules 3, 13 | dao-do.md rules 6–15 (retired) | The Đạo Ấn key, retired with them | — |
| Formulas C, F | canh-gioi.md Formulas D, E | Breakthrough recipes, herb `min_age` | Calibrated; never changed here |
| Rule 6, Formulas E | combat-defence.md Formulas A0, A2, B | body_gear defence feeds `a_b` (block and body shield), the rest `a_w` (ward strength, efficiency, gear block) | Combat Defence owns the mapping; this GDD owns the tags and numbers (closes Combat Defence Open Question 13 from this side) |
| Rule 11 | character-stats.md rule 15 (`artifact_slots`); dao-do.md capability #2; dao.md Kim Đạo; modifiers.md (Artifact slots, rare) | Extra equip slots | Read only |
| Formulas D | character-stats.md | Affix stat keys | Read only |
| Rules 20f, 22e, Formulas J3 | world-generation.md rule 6; `design/world/cast_builds.json` `_doc` | The cast's builds, signature items' holders and the gear list of `1 + realm index` pieces (at most 3) | World Generation owns the cast; this GDD owns sets (2026-11-25) |
| Rules 20f, 20g, 22 | `design/world/depth/DECISIONS-2026-11-25.md` groups 1, 4, 6, 8; `rules-proposals.md` R7; `schema.md` | The rulings and the authored items and sets | The depth files are the authored source |
| Rules 3, 9, 10, 13, 20b, Formulas A, D, G | `artifact-refining.md` Rules 5–9, F2, F5–F7 (Approved) | `artifact_blueprint` (`kind_offset: 2`, 8-key `stack_key`), permanent `bound: true` + `0`-LT `Discard / Relinquish`, Tier Raising & Natal `natal_seasons` | Synced 2026-11-29 |
| Rules 3, 9, 10, 13, Formulas A, D, G | `talismans.md` Rules 5d, 6, F5 (Approved) | `talisman_pattern`, non-stacking `is_phu_bao: true` (`charges`/`max_charges`, `rarity = tier + 2`, prorated `value_of`), `reserved: true` escrow (distinct from `shelf_protected: true`), `tier` in 8-key `stack_key` | Synced 2026-11-29 |
| Rules 3, 9, 10, Formulas A, D, G | `spirit-beasts.md` Rules 6, 8, OQ #2 (Approved) | Non-stacking `beast_egg` & `insect_brood` (`"value"` NOT `"base_value"`, `"element"`, `"tags"`, `ItemRarity.of()` / `kind_offset` `0` / `1`) | Synced 2026-11-29 |
| Rules 3, 9, 10, 13, 22a, Formulas A, D, F, G, J1 | `market.md` Rules 5, 9, 10, F3, F6, OQ #2a/h, #3e (Approved) | Option A `grade.value_mult` (`[1.0, 1.35, 1.9, 2.8, 4.0]`) + `round_half_up()` + `tier2_class_mult`, `diagram_manual` valuation, `ItemSets.set_of(gd, named_id)`, 8-key `add_or_merge`, `storage` (`r 1–2` / `r ≥ 3`), lifecycle/provenance flags | Synced 2026-11-29 |

## Acceptance Criteria

Drafted by qa-lead, then updated by the main session for the rulings applied after its report. Formulas H thresholds are
unmeasured proposals. Build Gaps (below Detailed Design) says which criteria describe work not built yet.

Evidence: Logic tests under `tests/unit/items/`, Integration tests under `tests/integration/items/`, Balance Harness output
under `production/qa/evidence/balance/`, terminal evidence under `production/qa/evidence/debug-terminal/`.

**Fixtures.** Tolerance is ±0.01 unless stated. Rolled samples use a fixed list of seeds.

- **FX-D:** shipped `assets/data`, unmodified. The Đạo Ấn template stays in the data only so old saves load (rule 3;
  user decision 2026-11-10, re-review D-2); no criterion reads it from FX-D.
- **FX-K:** a test-only bound key item with the retired Đạo Ấn's record (value 800, `bound`, categories consumable and other, no use). Every criterion below that names Đạo Ấn uses FX-K.
- **FX-O:** an overlay copy of the data with the named values changed, loaded through `GameData`.
- **FX-M:** test-only template `fx_edible_herb`, a herb with categories crafting and consumable and a heal effect.
- **FX-N:** a character with Mị lực 50, so buying is exactly ×1.5 and selling exactly ×0.6.
- **FX-E:** at Core Formation (4 extra slots by realm), thần thức 450 (1.0 × `ds_ref`, no thần thức slot), no capabilities, base slots full, equipped in order into extra slots A, B, C, D and E (E with one `khi_van` +5 affix), each with attack 10.
- **FX-L:** a test-only artifact with a `lifespan_years` +5 affix, equipped by a Qi Refining character (base lifespan 120, curve scale k 18) with no other lifespan bonus, so the cap is 120 without it and 120 + 18 · ln(1 + 5 / 18) = 124.41 with it; the character's age is 121.

**Records, categories and tags**

- **AC-ID-01** [Logic] Rule 1. Given one record of each kind in a fresh World Database, then each has `id`, `kind`, `name` and `owner_id` plus its kind's fields, and none stores `categories`, `tags` or `rarity`.
- **AC-ID-02** [Logic] Rule 3. Given FX-D, then herb and material are [crafting]; pill, talisman and Linh Căn Quả are [consumable]; artifact is [equippable]; manual is [other]; given FX-K, the key is [consumable, other]. Given FX-M, `fx_edible_herb` is [crafting, consumable].
- **AC-ID-03** [Logic] Rule 4. Given each category, then consumable gives use; equippable gives equip and unequip; crafting gives put in; other gives study on a manual. Every unbound item also lists hold, sell and give.
- **AC-ID-04** [Logic] Rule 5. Given two FX-O templates identical except for an extra defined tag, then value, categories and actions are equal.

**Ladder and budgets**

- **AC-ID-05** [Logic] Formulas A. Given FX-D, then every rarity is an integer from 1 to 6 and matches the Formulas A table for herbs, materials, artifact grades, manual tiers, pills, talismans (2 Hỏa Cầu, Kim Cương; 3 Thần Hành; 4 Phá Cảnh) and treasures (5 Linh Căn Quả).
- **AC-ID-06** [Logic] Formulas A. Price 20 gives band 1; 21 gives 2; 150 gives 2; 151 gives 3; 400 gives 3 (rarity 4); 40,000 gives 5 (rarity 6). Given price 60,001 in FX-O, rarity would be 7 and the load lint rejects the recipe.
- **AC-ID-07** [Logic] Formulas F; cited by Tuning Knobs. Given `realm_rarity_cap` 3 / 4 / 5 / 5 / 5 and offsets herb 0, material 1, artifact 1, technique 2, then all 20 caps equal today's `events_budgets.json`: `herb_rarity_max` 3 / 4 / 5 / 5 / 5, `material_rarity_max` 2 / 3 / 4 / 4 / 4, `artifact_grade_max` 2 / 3 / 4 / 4 / 4, `cong_phap_tier_max` 1 / 2 / 3 / 3 / 3. The test holds these as a golden table, and until the change lands also asserts the table equals the file.
- **AC-ID-08** [Logic] Formulas F. Given `default_rarity_offset` −1, the default artifact grade is 1 / 2 / 3 / 3 / 3 and the default technique tier 0 / 1 / 2 / 2 / 2.
- **AC-ID-09** [Config] Rule 7, Formulas F. Given FX-D, these are unchanged: `pill_price_max` 150 / 1,500 / 8,000 / 60,000 / 400,000; `herb_age_max` 40 / 120 / 400 / 1,000 / 3,000; `linh_thach_max` 80 / 600 / 5,000 / 40,000 / 300,000; `treasures` empty at Qi Refining and [linh_can_qua] at the other four realms.

**Generation**

- **AC-ID-10** [Logic] Rule 8. Given a fresh generator with seed S and the same inputs, when an artifact, a common manual, a random herb and a random material are each generated twice, then the records are deep-equal before `db.add`, and the generator's state afterward is equal. Over 20 seeds, at least two artifacts differ.
- **AC-ID-11** [Integration] Rule 8. Given an event asking for an artifact with `attack` 99,999 and `value` 99,999, then the record's attack and value are the Formulas D results.
- **AC-ID-12** [Logic] Formulas D (updated 2026-11-29 for Option A `grade.value_mult` + `round_half_up()`). Given a fixed base and element `kim`: Phi Kiếm tier 1 grade 2 is attack 510, value 304, 2 affixes; Phi Kiếm tier 0 grade 0 is 30, 20, 0 affixes; Phi Kiếm tier 4 grade 4 is 900,000, 240,000, 4 affixes; Ấn tier 0 grade 1 is attack 52, defense 6.5, value 34 (`round_half_up(25 × 1.35)`), 1 affix; Giáp tier 2 grade 3 is defense 6,600, value 3,024, 3 affixes. No record carries a thần thức cost.
- **AC-ID-13** [Logic] Formulas D, affixes. Given 1,000 seeds at grade 4 with element `kim`, each artifact has 4 affixes with distinct ids, each value in range and a multiple of 0.1. Given element `none`, `nguyen_to` never appears and the count is 3 exactly when it was the rolled slot. Attack, defense and value equal the no-affix result.
- **AC-ID-14** [Logic] Formulas D, rolls. Over 100,000 seeds, `roll_grade` with cap 4 gives 40 / 30 / 18 / 9 / 3 % (±1 point). With cap 2, shares are 45.5 / 34.1 / 20.5 % (±1 point). An artifact rolling its own element has one 60 % of the time (±1 point).
- **AC-ID-15** [Logic] Rule 8. A flavour name of 41 characters is cut to 40. A name of 40 is unchanged. Each composed Vietnamese character counts as 1.
- **AC-ID-16** [Integration] Edge Cases. Given a herb request at rarity 9 at Qi Refining, the herb's rarity is at most 3 and one clamp line is logged; the same for material rarity, artifact grade and manual tier. Given an element with no template at the rarity, the element filter is dropped and an item is returned. Given rarity 0, a rank-1 template is returned.
- **AC-ID-17** [Integration] Rule 16, Edge Cases. Given a Linh Căn Quả request at Foundation Establishment (rank 5, cap 4), it is granted. Given the same at Qi Refining, no treasure is created and a warning is logged.
- **AC-ID-18** [Integration] Rule 16. Given a resolving event with an item reward, when the narration is built, the record is already in the `items` table, and after narration it is deep-equal to its state before.

**Values**

- **AC-ID-19** [Logic] Formulas B. Hoàng Tinh Sâm at age 5 is 0.5, value 10; age 10 is 1.0, 20; age 20 is 1.5, 30; age 40 is 2.0, 40. Age 2,560 and age 100,000 are 5.0, value 100. Kim Tủy Quả at age 42 is 0.8742, value 131. At age 0, Ngưng Khí Thảo is 0.1, value 1, and Hóa Thần Quả is 0.1, value 300.
- **AC-ID-20** [Logic] Formulas C. Hồi Xuân Đan at quality 0 is 18, at 1 is 27, at 3 is 45. Hóa Thần Đan at 3 is 100,000. An FX-O recipe at price 15, quality 1, is 22.
- **AC-ID-21** [Logic] Formulas C, lint (revised 2026-11-14 with Trade Goods Formula J and the recipe revision). Given FX-D at raw buy 1.10 and 100 % success, margins (±0.01) are Tụ Khí 3.27, Thanh Độc 3.64, Hồi Xuân 2.45, Hoàng Long 2.81, Tĩnh Tâm 1.15, Trúc Cơ 2.30, Huyết Khí 1.45, Ngưng Nguyên 1.89, Tẩy Tủy 1.89, Diên Thọ 1.91, Hóa Anh 1.81, Hóa Thần 1.77, Thiết Cốt 1.82; no warning is logged, and the game loads. The lint tests the unrounded margin: an FX-O recipe at 2.51 with a profit of 600 warns and loads; at exactly 2.50, or with a profit of 599, it does not warn.
- **AC-ID-22** [Logic] Rule 9 (updated 2026-11-29 for Option A + `#19`/`#20` valuations). Every item in FX-D has a value of at least 1. Tinh Thiết is 15, Linh Căn Quả 4,000, FX-K's key 800, Hỏa Cầu Phù 12, Phá Cảnh Phù 300; `ItemFactory.diagram_manual` stamps `"value"` from `[40, 200, 1200, 6000, 30000]` by grade (never `1` LT); `beast_egg` and `insect_brood` carry `"value"` (`[120, 450, 2200, 12000, 45000]` and `[120, 500, 2600, 15000, 60000]`), `"element"` and `"tags"`. Given FX-N, a quality-1 Hồi Xuân Đan (27) buys at 41 and sells at 16, and a 304 artifact buys at 456 and sells at 182.
- **AC-ID-23** [Logic] Rule 2, Edge Cases. Given a saved Phi Kiếm (attack 510, value 304) and a generated manual, when reloaded under FX-O with base attack, multipliers, scales and manual pricing changed, both records and their `value_of` are unchanged.
- **AC-ID-24** [Logic] Rule 2, Formula B. Given FX-O with Hoàng Tinh Sâm `base_value` 30 (mature 10), an age-40 herb counts as E 5.6 and is worth 168. With `mature_years` 20 as well, E 1.1 and value 33. With Hồi Xuân Đan `price` 20, quality 1 is worth 30.
- **AC-ID-25** [Logic] Rule 2 change. Given FX-O with Tinh Thiết 20, Linh Căn Quả 5,000 and Hỏa Cầu Phù 14, existing records are worth those values and none stores a `value` key.

**Roles**

- **AC-ID-26** [Logic] Formulas E. Given FX-D, Phi Kiếm, Ấn, Phiến and Châm are weapon; Kỳ is utility; Chuông and Thuẫn are ward_gear. Boundary fixtures: 70/30 is weapon, 30/70 is ward, 69/31 and 31/69 are utility. A base of 0/0 is utility with no division error.
- **AC-ID-27** [Logic] Rule 6. Given FX-D, Hồ Lô is [weapon, utility] and Giáp is [body_gear], although Thuẫn and Giáp both have `a` 0.00. No role is ever computed as body_gear. Given six weapon-role artifacts, all six equip.

**Stacks**

- **AC-ID-28** [Logic] Formulas G (updated 2026-11-29 for 8-key `stack_key`). Given two stacks of qty 2 and 3 with the same owner and equal 8-key `stack_key = (kind, template, quality, tier, grade, bound, reserved, origin_market)`, one record remains with qty 5, for `pill`, `material`, normal `talisman` (`is_phu_bao != true`) and `artifact_blueprint`. Given a difference in any one of the 8 key fields (or `owner_id`), two records remain.
- **AC-ID-29** [Logic] Formulas G (updated 2026-11-29). Given two records with the same owner of any non-merging kind (`is_phu_bao: true` Talisman Treasures, rolled/named `artifact`s, `herb`s of equal template and age, `cong_phap` manuals, `diagram_manual`s, `talisman_pattern`s, `storage` items, `beast_egg`s, `insect_brood`s, `treasure`s, or FX-K keys), they stay separate records and never merge in `add_or_merge`.
- **AC-ID-30** [Logic] Rule 10, Formulas G. Given a stack of qty 1, when used or sold, the record is gone. No record with qty 0 or below exists after any step. Three quality-1 Hồi Xuân Đan have stack value 81. Three FX-O pills at price 15, quality 1, have stack value 66.
- **AC-ID-31** [Logic] Edge Cases. Given FX-N and a stack of 3 in stock, when one is bought, stock is 2 and the buyer has 1 with every field kept, merged into a matching stack if one exists. Buying the last unit also merges, for pill, material and talisman alike. Selling 1 of 3 leaves 2.
- **AC-ID-32** [Integration] Rule 10. Given a character holding a stack, when the same key arrives by event reward, craft, explore or purchase, its qty rises and no second record appears.

**Using**

- **AC-ID-33** [Logic] Rule 12. Given FX-N with vitality 0.20, no toxicity and 3 quality-0 Hồi Xuân Đan, when one is used, vitality is 0.70, qty is 2 and toxicity rose.
- **AC-ID-34** [Logic] Rule 12. (A Linh Căn Quả with all five elements at 100 is not refused: it raises the weakest by 8.) Each of these returns `ok` false with the record, character and generator unchanged: a 4th Huyết Khí Đan, a 3rd Diên Thọ Đan, Tẩy Tủy Đan with every owned element at 100 or more, and Trúc Cơ Đan by `use`.
- **AC-ID-35** [Logic] Edge Cases. Given a stub effect that starts and then reports failure, qty is unchanged.
- **AC-ID-36** [Logic] Rule 12. Given Linh Căn Quả and a missing element, when used with no element, the result has `needs_element`, the options and preview lines, and the fruit is kept. With a valid element, the fruit is consumed.
- **AC-ID-37** [Logic] Rule 4, Edge Cases. Given an automatic caller naming no action, the call is refused, one log line names the caller and item, and nothing changes.
- **AC-ID-38** [Logic] Rule 4. Given FX-M and FX-K: an automatic caller naming no action, or another action, consumes nothing; naming use for a different record of the same template consumes nothing on this record; naming use for this exact record reduces it by 1; a player picking use reduces it by 1.
- **AC-ID-39** [Logic] Edge Cases. Given `fx_edible_herb` taken by a craft, it is consumed and the character's vitality, toxicity and pill-use count are unchanged.
- **AC-ID-40** [Integration] Rule 4. Given a 100-year autoplay run, every automatic use names its action, no refusal is logged, and no multi-category item is consumed unnamed.

**Equipping**

- **AC-ID-41** [Logic] Rule 11. At Qi Refining with no `artifact_slots` and thần thức under 78.75 (1.75 × `ds_ref` 45): a weapon, a body_gear piece, two rings and a necklace equip into the base slots; a treasure and a third ring equip into the two extra slots; a further piece of any kind is refused. At thần thức 78.75 a third extra slot opens, and at 157.5 a fourth (no cap). With `artifact_slots` +1 (from capability #2, Kim Đạo or a keystone), a second body_gear piece equips into the next extra slot and its defence counts. At Deity Transformation below the first step, six extra pieces equip and a seventh is refused. No equip changes or spends thần thức. An unowned item, a non-equippable item and an already equipped item are refused.
- **AC-ID-42** [Logic] Rule 11. Given FX-E, all five stay equipped; E is past the count, warned, and adds no attack, defense or `khi_van`. When thần thức reaches 787.5 (1.75 × 450), or when A is unequipped, E adds its attack and +5 `khi_van`.
- **AC-ID-43** [Logic] Edge Cases. Given FX-E at thần thức 787.5, when it drops to 450, no piece is unequipped and AC-ID-42 holds. Given three extra pieces at Qi Refining with their `artifact_slots` +1 source removed by fixture, all three stay equipped, the third adds nothing, and it adds again once a piece is unequipped. An `artifact_slots` or thần thức grant on a piece in an extra slot does not raise the slot count; on a piece in a base slot it does.
- **AC-ID-44** [Logic] Edge Cases. Given an equipped item sold or given by the player, it leaves the equipped list before the transfer. Given a theft, the same with no preview.

**Removal preview**

- **AC-ID-45** [Logic] Rule 12. Given FX-L, when the piece is unequipped unconfirmed, the result has `needs_confirm`, a line naming the new cap and the age, and nothing changes. When confirmed, the piece is unequipped and the character dies at once.
- **AC-ID-46** [Logic] Rule 12. Given FX-L, selling or giving the piece behaves as AC-ID-45. A theft ends the life with no preview. A removal that leaves the cap above the age shows no preview.
- **AC-ID-47** [Logic] Rule 12. Given FX-L, when the preview runs, the character, world database and generator state are unchanged.

**Flags**

- **AC-ID-48** [Logic] Rule 13. Given a bound FX-K key, sell and give are refused and spirit stones and the record are unchanged. Use still consumes it. Every record of a template with `bound` is bound, and the flag survives save and load.
- **AC-ID-49** [Integration] Rule 13 (synced 2026-11-29 with `#18` / `#20`). Given a `shelf_protected: true` Rule 18 par manual in Market stock (distinct from `#18`'s crafting-escrow `reserved: true`), after 5 yearly restocks it is still there; the player can buy it (clearing `shelf_protected` and stamping `shelf_origin: true` + `market_bought: true`) and learn from it, while any NPC buy, barter, loot or auction attempt is refused. Given a `reserved: true` `#18` `sealing_job` split stack, all outbound Market channels refuse it until unflagged.

**Ownership, time and states**

- **AC-ID-50** [Logic] Rule 14. Given a buy, sale, gift, loot, find and theft, each record has exactly one `owner_id` after it, and each logs one event naming the item and both sides.
- **AC-ID-51** [Logic] Rule 14, Edge Cases. Given items owned by a person, a place, a Market and no one, none is flagged at save. Given an owner id that exists nowhere, the save reports it and the item stays with no owner.
- **AC-ID-52** [Integration] Edge Cases. Given a character who dies holding unbound items, they go to the named killer, or are Lost at the place of death when there is none, and an invalid owner is rejected. Given a bound item, its owner becomes the place of death and it stays bound, and a character can find it there.
- **AC-ID-53** [Logic] Edge Cases. Given a planted herb, `owner_id` is the planter, `plot` is 0 or above, and selling it is refused until harvest.
- **AC-ID-54** [Logic] Rule 15. Given one record of each kind and the Spirit Herb tick stubbed out, after 40 seasons all records are deep-equal. With the tick on, only herb `age` changes.
- **AC-ID-55** [Logic] States. Created goes to Held on gaining an owner; Held goes to Equipped, Planted, Lost and Consumed; Equipped goes to Held on unequip; Lost goes to Held on being found; a Consumed record is gone. Illegal moves are refused.

**Explaining and counting**

- **AC-ID-56** [Logic] Rule 17. Given one item of each kind, `describe` returns one line naming its categories, rarity and value.
- **AC-ID-57** [Logic] Rule 17. Given Kim Tủy Quả at age 42, a quality-1 Hồi Xuân Đan and the AC-ID-12 Phi Kiếm, a Breakdown exists for equivalents (0.84), value (27) and attack (510), and its lines match the shown total.
- **AC-ID-58** [Logic] Rule 18. Given 3 herbs, 2 artifacts and 1 FX-K key, counts by kind sum to 6 records, and the key is counted under both consumable and other.

**Load lint**

- **AC-ID-59** [Logic] Rule 19, Edge Cases. Given an FX-O template with each fault in turn (unknown kind, undefined tag, rarity 0, rarity 7, empty `roles`), when the game loads in development, it does not start and the error names the template and the fault.
- **AC-ID-60** [Config] Rule 19. Given FX-D, the lint gives 0 errors and the one AC-ID-21 warning. `items_tags.json` holds `truc_co_dan`, `ngung_nguyen_dan`, `hoa_anh_dan` and `hoa_than_dan`.
- **AC-ID-61** [Logic] Edge Cases. Given a saved record whose template or base is gone, it is kept, shows its stored name, has value 1, offers only hold and sell, and one log line names it.

**Cross-system**

- **AC-ID-62** [Integration] Character Stats. Given a Hộ Thân +10 affix, when equipped `khi_huyet_pct` rises by 10, and when unequipped it returns. Given a quality-0 Diên Thọ Đan at no toxicity at Qi Refining (k 18), the raw pill years rise by 15.0 and the lifespan bonus by 18 · ln(1 + 15 / 18) = 10.91 (Character Stats Formulas I).
- **AC-ID-63** [Integration] Realms. Each breakthrough pill's `effect.tag` equals the `entry_requirement.item_tag` of the realm it enters. Given a pill attempt with a held pill and Phá Cảnh Phù, one of each is consumed whether it passes or fails. A refused attempt consumes neither.
- **AC-ID-64** [Integration] Techniques. Given an owned manual, when learned, the record stays. Given a new world, the rule 18 reserved copies exist. Given the source lost at season N, the same technique is in a starting-province Market at season N + 1 at its normal price, and the World Database records the move.
- **AC-ID-65** Retired 2026-11-10 (the Đạo Ấn seal and the Đạo Đồ's hidden clusters are retired).
- **AC-ID-66** [Integration] Market. Given FX-O with `value_of` stubbed to 100 and FX-N, the buy price is 150 and the sell price 60. A bound item is refused at sale.
- **AC-ID-67** [Integration] Event Engine. Given the keys replaced by `realm_rarity_cap`, the event validator, Market stock and explore loot use the AC-ID-07 caps for each realm. A seeded 100-year run gives identical item records before and after the change.
- **AC-ID-68** [Integration] Save/Load. Given a save with every kind, `bound`, `reserved`, `qty`, affixes, `plot` and `lost`, a round trip at `SAVE_VERSION == 3` with matching fail-closed `w_meta` stamps is deep-equal, and a `SAVE_VERSION == 3` save missing additive item fields (`bound`, `reserved`, `damage_type`, `origin_market`) loads cleanly with idempotent field defaults applied (no `version > 3` bump and no legacy v1 pass requirement, reconciled with ratified `design/gdd/save-load.md` `AC-SL-07` and OQ `#3` Option A in Required ADR #1).
- **AC-ID-69** [Integration] Combat, today's duel. Given one seeded build, chiến lực and duel results are identical before and after role tags land.
- **AC-ID-70** [Integration] Combat, on hold. Given grade-0, tier-0 Thuẫn and Giáp at B_p 100, stage 1.00, `a_w` is 0.35, `a_b` is 0.30 and the gear adds 10.5 to `ws` and `we`. Adding Kỳ makes `a_w` 0.50. A piece tagged ward_gear and body_gear feeds `a_b` only. Block and body shield follow Combat Defence & Healing (12 block per a, 0.60 body shield per `a_b`; gear block uses min(a_w, 1) + a_b).

**Balance Harness (bot measures, on a 5,000-cultivator world over a fixed seed set)**

*AC-ID-72, 73 and 76 stay deferred, not gating, until Open Question 14 defines drift, "value created" and "unrestricted"; AC-ID-82 until Open Question 13 names the ranks.*

- **AC-ID-71** [Integration] Records. The world total is at most 200,000 and no cultivator holds more than 200 records.
- **AC-ID-72** [Integration] Wealth. Per realm, `Σ value_of · qty / Σ linh thạch` drifts by no more than 2× over 100 years.
- **AC-ID-73** [Integration] Flow. Value created against removed, per kind, stays at or below 1.5 over 50 years.
- **AC-ID-74** [Integration] Rarity. At most 5 % of records are rank 5 or 6.
- **AC-ID-75** [Integration] Market herbs. Random stock never holds Hoàng Tinh Sâm, Kim Tủy Quả, Anh Tâm Liên or Hóa Thần Quả.
- **AC-ID-76** [Integration] Margin. No recipe outside the shipped list is below 1. Tĩnh Tâm Đan at 0.85 is the accepted baseline.
- **AC-ID-77** [Integration] Control. At most 25 % of equipped artifacts are ones their owner cannot control.

**UI (Debug Terminal first; transcript or screenshot in `production/qa/evidence/debug-terminal/`)**

- **AC-ID-78** [UI] Inventory. Given a character holding every kind, a retained transcript shows items grouped by category, with the FX-K key under both of its categories, each with rarity and value. Filtering by category, tag and rarity each narrows the list.
- **AC-ID-79** [UI] Item detail. A retained transcript shows the `describe` line, categories, tags, rarity, value and any Breakdown, with a numbered action for each granted action. A bound item shows that it cannot be traded.
- **AC-ID-80** [UI] Equip panel. Given FX-E, a retained screenshot shows the pieces, base and extra slots used (4 of 4 extra, E past the count), the thần thức the next extra slot needs, and each role. FX-L's unequip shows the preview.
- **AC-ID-81** [UI] Use preview. Given Linh Căn Quả, the transcript shows the effect and choice. Backing out leaves every record unchanged.
- **AC-ID-82** [UI] Visual requirements. With colour switched off, every rarity still reads as a word (Open Question 13).
- **AC-ID-83** [UI] Game Feel. Given a Planted Hoàng Tinh Sâm at age 30, the transcript shows age 30, E 1.2, value 24, and at age 40, E 5.6, value 112.
- **AC-ID-97** [Logic] Formula B, recipes. Given Trúc Cơ Đan (2 × Hoàng Tinh Sâm ≥ 40y, 1 Hỏa Linh Chi ≥ 10y; need 11.2 + 1.1 equivalents), THEN 12 mature Hoàng Tinh Sâm and 2 mature Hỏa Linh Chi meet it (ρ 14 / 12.3 = 1.14, rank 0), 11 roots do not, and one 50-year root (E 26.1) with 2 mature Hỏa Linh Chi meets it at ρ 2.29 (rank 1).
- **AC-ID-84** [Logic] Rule 12. Given a breakthrough pill attempt, the result has `needs_confirm` and a preview before anything is consumed, and backing out leaves the pill, talisman and character unchanged. Given a quality-0 Hồi Xuân Đan at toxicity 95, using it shows no preview and toxicity is clamped at 100.
- **AC-ID-85** [Config/Data] Rule 19 and rule 20, one case each:
  - (a) a rolled artifact carrying an Effect fails the lint;
  - (b) a rolled artifact carrying a rare modifier fails;
  - (c) an affix key that is not a catalogue modifier fails;
  - (d) Chaos resistance in the rolled pool fails;
  - (e) a named template with Effects, rare modifiers and an active art passes and is never produced by generation.
- **AC-ID-86** [Logic] Formulas F, reward bounds. A reward with `legendary_reward: true` at Core Formation (cap 5) passes at rarity 6 and fails at 7 (above `rarity_max`); at Qi Refining (cap 3) it passes at 4 and fails at 5; a reward without the flag above the cap fails.
- **AC-ID-87** [Logic] Formulas D, `damage_type`. A base with no `damage_type` reads Physical; a base set to Fire attacks
  as Fire; Soul on an artifact base fails the lint; a version-3 save's artifacts load as Physical.
- **AC-ID-88** [Config/Data] Formulas I. With today's pool, the lint computes `w_affix` as 12.8 W (±0.05). A grade-3 named
  template with 40.2 W of modifiers passes and one with 40.3 W fails; a grade-1 template carrying a 20 W rare modifier fails
  (budget 13.4 W at tolerance).
- **AC-ID-89** [Logic] Rule 20c, uniqueness. Given a rarity-5 named template with one record in the world, an event request,
  a quest reward and a World Generation placement for it are each refused and logged, and each source receives its
  fallback; given a rarity-4 named template, three requests make three records.
- **AC-ID-90** [Logic] Rule 20d, World Generation. A new world contains exactly one record of every unique named template,
  each held by an NPC whose realm fits it or Lost at a place, and a holder's death moves it under rule 14.
- **AC-ID-91** [Config/Data] Rule 20d and 20e. A unique template listing `craft` as a source fails the lint; no Market stock
  generation or restock ever produces a named item, over 100 simulated years.
- **AC-ID-92** [Logic] Rule 14, Lost-item decay. With `lost_decay_years` 30: an ordinary rarity-2 artifact Lost at a place
  is still there after 29 years and removed, with a log line, in year 30; one picked up in year 20 never decays; a named,
  a bound, a reserved and a rarity-4 item Lost for 100 years are all still there.
- **AC-ID-93** [Logic] Rule 20c, a unique item's return. With `unique_return_years` 50: a unique named item destroyed in
  year 100 is refused to every source in year 149 and may be made again in year 150.
- **AC-ID-94** [Logic] Rule 21. Given a rolled Phi Kiếm in the weapon slot, its common attack art is offered for an art
  slot and slotting it uses one of the realm's art slots; unequipping the sword removes the art from the loadout. A rolled
  Giáp gives its common ward; a rolled Nhẫn gives its affixes and no art; Hồ Lô gives an attack art.
- **AC-ID-96** [Config/Data] Rule 21, exceptions. A named ring with an attack art and an `exception` reason passes the lint and
  appears in its list of exceptions; the same ring without a reason is reported as an unmarked exception.
- **AC-ID-95** [Logic] Rule 21. Given a named necklace with a reserve art, compile reserves its share of maximum linh lực
  at t = 0 and no art slot is used; given the same necklace in an extra slot its wearer cannot control, nothing is
  reserved and the art is not available.

**Item sets and signature items (2026-11-25).** Fixture **FX-S**: a 2-piece set S2 (pieces A, B; 2-piece Modifiers
+8 % `linh_luc_pct`; an Effect at 2), a 3-piece set S3 (pieces C, D, E; 2-piece Modifiers +6 % `crit_chance_pct`; an
Effect at 3) and a 5-piece set S5 (pieces F to J), all repeatable, grade 3, every piece an extra-slot piece (a
flying sword, a bell, a seal or a gourd, so it takes no base slot), with a Kết Đan wearer whose extra slots are free
unless a criterion fills them first.

- **AC-ID-98** [Logic · BLOCKING] Rule 22c, worn not carried. **GIVEN** FX-S with A equipped and B in the bag, **THEN**
  the wearer has no `set:S2` line; **WHEN** B is equipped, **THEN** +8 % linh lực and the S2 Effect apply with source
  `set:S2`; **WHEN** A is unequipped, **THEN** both are gone.
- **AC-ID-99** [Logic · BLOCKING] Rule 22b, Formulas J1, thresholds. **GIVEN** FX-S, **THEN** 2 of S3 worn gives +6 %
  crit and no Effect; 3 of S3 gives +6 % crit and the Effect; 4 of S5 gives only S5's 2-piece Modifiers; 1 of any set
  gives nothing.
- **AC-ID-100** [Logic · BLOCKING] Rule 22c with rule 11. **GIVEN** FX-S with C and E counted and D equipped in an
  extra slot past the count, **THEN** S3's `n_worn` is 2 (Modifiers, no Effect); **WHEN** an earlier extra piece is
  unequipped and D counts, **THEN** `n_worn` is 3 and the Effect applies; **GIVEN** the `single_artifact` keystone with C
  and D both in extra slots, **THEN** only the first in equip order counts; **GIVEN** two records of C and nothing else of
  S3, **THEN** `n_worn` is 1.
- **AC-ID-101** [Logic · BLOCKING] Rule 22d, split sets. **GIVEN** X wears C and D and Y wears E, **THEN** X has S3's
  2-piece Modifiers and Y has no `set:S3` line; **WHEN** Y gives E to X and X equips it, **THEN** X has the S3 Effect.
- **AC-ID-102** [Integration · BLOCKING] Rule 22e, the growth goal. **GIVEN** a Luyện Khí cast member with a gear list of
  one (A worn, B held), **THEN** no `set:S2` line; **WHEN** they break through to Trúc Cơ, **THEN** B is equipped in the
  new slot and the S2 Modifiers and Effect apply; **GIVEN** B was stolen before the breakthrough, **THEN** nothing in S2
  applies. *(Unblocked in design 2026-11-29 by `design/gdd/npc-builds.md` Rule 6b; Open Question 30 closed.)*
- **AC-ID-103** [Config/Data · BLOCKING] Formulas J2. With `w_affix` 12.8 W: a set of two grade-3 pieces with 20.1 W of
  2-piece Modifiers passes and one with 20.2 W fails; a set of a grade-4 and a grade-2 piece is held to 13.4 W (12.8 W at
  tolerance 1.05); the full-set Effect is never priced.
- **AC-ID-104** [Config/Data · BLOCKING] Rule 19, set schema. The lint rejects: a set of 1 piece and one of 6; a piece
  whose `set` names a set that does not list it; a piece listed in two sets; a set naming a template that does not
  exist. It notes a set with no Effect at full, and lists an Effect below the full set as an exception (with a reason)
  or reports it unmarked (without).
- **AC-ID-105** [Config/Data · BLOCKING] Rule 19, missing bases. A piece with `base: null` is reported, and its set is
  listed as unable to be whole. On the 2026-11-25 proposals the lint reports 5 such items and 3 such sets.
- **AC-ID-106** [Config/Data · ADVISORY] Rule 20g. The lint's term scan (ground, terrain, biome, weather, place, night,
  dawn, dusk, season; "at most", "up to") lists every item and set Effect that matches, as notes; the item pass reads
  each and leaves none that reads the environment or holds a hard limit in the exported data.
- **AC-ID-107** [Config/Data · BLOCKING] The lint runs. `python -I tools/design/items/lint_items.py` over
  `design/items/catalogue-*.json` and `design/world/depth/**/*.items.json` ends with `checked N items, F findings`, N at
  least 658 (168 catalogue + 490 proposals), and no Python error.
- **AC-ID-108** [Integration · BLOCKING] Rule 20f. A new world holds every exported signature item with its authored
  `holder`, each unique one exactly once (AC-ID-90), none held below `holder_realm_min`, and every cast member's
  equipped pieces equal their build's gear list.
- **AC-ID-109** [UI · BLOCKING] Rule 22b, Breakdown and the equip panel. **GIVEN** FX-S with C and D worn, a retained
  transcript in `production/qa/evidence/debug-terminal/` shows S3's name, "2 of 3", the +6 % crit line with source
  `set:S3`, and the Effect the third piece would add.
- **AC-ID-110** [Logic · BLOCKING] Rule 22e, the player (new, 2026-11-25; ruling group 11). **GIVEN** a Qi Refining
  player with rule 11's slots and both pieces of the 2-piece set S2, **WHEN** both are equipped, **THEN** both are worn
  and S2's 2-piece Modifiers and Effect apply at once, with no gear-list count checked; **GIVEN** a Luyện Khí cast
  member holding the same two pieces, **THEN** AC-ID-102 still holds (one worn, no `set:S2` line).

## Open Questions

| # | Question | Owner | Blocks |
|---|---|---|---|
| 1 | ~~Confirm the bound and reserved flags (rule 13) and the rule 12 removal preview~~ **Closed 2026-11-06** (design review: user confirmed both) | user | — |
| 2 | Artifact value ran 0.75× to 6× the realm's stone cap under legacy `value_mult`; compressed 2026-11-29 under Option A (`[1.0, 1.35, 1.9, 2.8, 4.0]`, `market.md` F6) to ~0.48×–1.20× `linh_thach_max`. Revisit after `WorldEconomy._calibrate()` and the first wealth measure | economy-designer, Balance Harness | Formulas F, H |
| 3 | ~~Where do Đạo Ấn keys come from?~~ **Retired 2026-11-10:** the item is retired with the Đạo Đồ's hidden clusters | — | — |
| 4 | ~~Should any herb have an edible effect?~~ **Closed 2026-11-12:** a few, weaker than the pill they make (rule 4) | — | — |
| 5 | ~~Should ordinary items of dead NPCs be removed?~~ **Closed 2026-11-12:** ordinary Lost items decay after `lost_decay_years` untouched (rule 14). The Formulas H measure still needs data | Balance Harness | Formulas H |
| 6 | Herb rarity means scarcity and artifact grade means power, yet they share one ladder. The ladder fits today only because the caps align; a retune of one kind may need an exception | economy-designer | Formulas A, F |
| 7 | ~~Where is a timed pill effect held?~~ **Closed 2026-11-12:** on the character, with an end time (rule 12). Which pill effects are timed stays with Character Stats rule 12 | — | — |
| 8 | ~~New equippables and roles beyond the 9 built bases~~ **Closed 2026-11-13:** 22 bases in `design/items/bases.json` (13 new, with the ring, necklace and robe) | — | — |
| 9 | All Formulas H thresholds, `weapon_min` and `ward_max` are guesses | economy-designer | Formulas E, H |
| 10 | ~~**To do (user 2026-11-06):** add more items by hand.~~ **Resolved 2026-12-06 (Act X):** Artifacts (`666` named), Herbs **`28`** (`11 -> 28`, all 8 variants paired with base parents), Alchemy Recipes **`34`** (`12 -> 34`, repeatable `T0–T4` + Clean/Fierce `tu_vi` + `element_purity` + `dual_cleanse` + `thien_phu` pills), Cave Abode Formations **`12`** (`3 -> 12`), and Heavenly Treasures **`14`** (`3 -> 14`, `7` capped `TreasureEffects` handlers: `variant_catalyst`, `targeted_purity`, `cleanse_tolerance`, `dao_tea`, `abode_vein_core`, `soul_longevity`, `craft_catalyst`, persisted via `c.pill_uses` with `events_budgets.json` + Auction `"treasure": 4` hooks), all with VI/EN `desc` + `lore` overlays wired through `Loc.resolve_optional_data`. | user, game-designer | Done |
| 11 | The action interface's exact signature. **Behaviour closed 2026-11-06:** a `caller` argument (`player` / `auto`), refusals logged to the world event log. The signature may need an ADR | gameplay-programmer | Implementation only |
| 12 | ~~What counts as a "risk"~~ **Closed 2026-11-06:** a preview shows only for a choice or an irreversible effect (rule 12) | — | — |
| 13 | ~~The six rarity rank names~~ **Closed 2026-11-12:** Phàm, Hạ, Trung, Thượng, Cực, Thánh (Formulas A). Still open: which rank is announced on finding an item | writer, game-designer | AC-ID-82, Game Feel |
| 14 | What Formulas H means by drift and unrestricted recipes, whether windows roll, and whether NPCs count | economy-designer, at the Balance Harness world-scale run (blocks AC-ID-71 to 77) | AC-ID-71 to 77 |
| 15 | ~~Should a sold reserved manual be reissued?~~ **Closed 2026-11-12:** no; it stays reserved Market stock (no NPC takes it) and the player can buy it back | — | — |
| 16 | ~~Đạo Ấn bound to its cluster~~ **Closed 2026-11-06:** bound to its holder; retired with the item 2026-11-10 | — | — |
| 17 | ~~May Artifact Refining raise a named item's tier?~~ **Closed 2026-11-12; cost finalized 2026-11-29:** yes, keeping its modifiers, Effects and art (rule 20b); power-scaled cost and Bind-on-Reforge defined in Approved `artifact-refining.md` Rule 7 / F5 | — | — |
| 18 | ~~May a destroyed unique item return?~~ **Closed 2026-11-12:** yes, after `unique_return_years` (rule 20c) | — | — |
| 19 | ~~`named_W_tolerance` 1.25 is a guess~~ **Closed 2026-11-13:** 1.05 (Formulas I); the 168 items top out at 1.03 | — | — |
| 20 | ~~Ring and necklace values, thần thức cost and affix pool; the robe~~ **Closed:** values and costs in `design/items/bases.json` (ring 15 and 8, necklace 18 and 10); jewellery rolls the pool without Liệt and Kiên (Formulas D, 2026-11-13); robe decided 2026-11-12 | — | — |
| 21 | ~~Is thần thức, not the extra-slot cap, what limits extras?~~ **Closed 2026-11-13, then reversed the same day by the user:** thần thức no longer limits pieces; it adds extra slots (rule 11) | — | — |
| 22 | Extra slots take any piece (rule 11), so armour can stack: each worn armour adds its body defence to `a_b` (Combat Defence & Healing Formulas A2) and, since 2026-11-13, a ward slot of its own. Allowed; measure it at the harness run before limiting anything (user decision 2026-11-13). The option weighed: only the best piece's body defence counts | Balance Harness, Combat Defence & Healing owner | Rule 11 |
| 23 | ~~How an item art's power reads its piece's number~~ **Closed 2026-11-13:** through the gear layers as today (rule 21): attack feeds L3, defence feeds `a_w` / `a_b`; an item art is an ordinary art | — | — |
| 24 | ~~Common arts, common wards, reserve arts~~ **Closed 2026-11-12/13:** each weapon base has a common art (`design/items/common-arts.json`), armour and ward gear use the starter wards, named items carry their reserve arts | — | — |
| 25 | **Hand-off from Regional Economy & Trade (#43, 2026-11-14) & Trade Goods (#45, 2026-11-14):** items gain an `origin_market` tag (synced 2026-11-29 into 8-key `stack_key` in Formulas G; empty on old saves, which then pay no tariff). Selling an item in another market pays that market's import tariff (#43 rule 16, Formula G). Raw goods also need their **good class** (herb, ore, beast, special) and finished goods their **main input's class** (#43 rule 4). Each raw herb and material template gains a `trade` block (`good_class`, `element`, `source`, `weight`; Trade Goods rule 1); 6 new templates (Thiết Tuyến Thảo, Tử Kim Sa, Yêu Cốt, Yêu Thú Bì, Linh Tuyền Thủy, Địa Hỏa Tinh; values are Trade Goods guesses); every catalogue good needs a recipe that uses it (Trade Goods rule 4a); a crafted item takes its main input's `origin_market` (Trade Goods Formula I); the three margin outliers need recipe changes (Trade Goods Open Question 1); Linh Thạch Khoáng stays outside trade. **Decided 2026-11-14 (user):** the 6 goods' values (3 maturing in 1 year, 180, 10, 12, 8, 80); the recipe revision for the three outliers and the new Thiết Cốt Đan (Formula C's margins); a `storage` item kind with capacities by rarity 150 / 400 / 1,000 / 2,500 / 6,000 / 15,000 (30 with none; the best one counts; no slot; `r 1–2` Tier-1 pouches/bags and `r >= 3` Tier-2 spatial rings registered 2026-11-29 in Rule 3 & Formulas A, synced with `market.md` Rules 3–4, 10). **Applied 2026-11-15 (Trade Goods Open Question 14):** a harvested herb's age is fixed and only a Planted herb ages (rule 15, Formula B, States); wild-gathered ages by Trade Goods Formula K; the Ngưng Nguyên margin corrected to 1.73 (Formula C). The `trade` block, the 6 templates, the recipe changes and the `storage` item data records still wait on the data revision | Item Database, #43 | The Item Database revision |
| 26 | ~~**Does the set growth goal bind the player? (2026-11-25)**~~ **Closed 2026-11-29:** (1) Growth goal answered 2026-11-25 (ruling group 11): option (a), binds the **cast and NPCs only**; player slots follow rule 11 (rule 22e amended). (2) Open `artifacts_max = 3` tail closed 2026-11-29 by `design/gdd/npc-builds.md` Rules 4d & 6b: `artifacts_max = 3` is kept strictly as the worldgen starting budget, while runtime equip is uncapped to Rule 11 `EquipSlots` (so Nguyên Anh / Hóa Thần NPCs can wear 4–5 piece sets whole in play) | — | — |
| 27 | **Missing bases (2026-11-25).** The authored items wanted bases that `design/items/bases.json` lacks: spear, halberd, tally, bow, staff, umbrella, flute, panpipe, whisk, sash, scabbard, hook, spade, pole and fishing rod. Writers used the nearest base, or `base: null` for 5 items: `mf-peach-spring-painting`, `lh-scribes-reed-brush`, `tx-pha-quan-spear`, `tx-iron-horse-tally`, `ttg-wolf-winter-bow` (the summary of the pass counted 4; recounted 2026-11-25). Three of them are set pieces, so `tx-breaker-harness`, `tx-iron-horse` and `ttg-three-nights` cannot be whole. Add the bases (roles, attack and defence, `damage_type`, a common art or ward per rule 21), or map each item to an existing base. The `bow` tag already goes onto the library arts (ruling group 8) | game-designer, at the item pass | AC-ID-105; the 3 sets |
| 28 | **The item lint is broken (2026-11-25; build gap).** `tools/design/items/lint_items.py` loads `tools/design/dao_do_rework/editor/export_catalogue.py`, removed with the Đạo Đồ editor on 2026-11-19, so it stops with `FileNotFoundError` before reading any item. The repair: take the modifier prices from where they live now, read the depth files' `{items, sets}` shape as well as `design/items/catalogue-*.json`, and add the set checks (rule 19, Formulas J2) | tools-programmer | AC-ID-88, 104 to 107; pricing the 490 proposals |
| 29 | **Caps and conditions left in the proposals (2026-11-25).** The sweeps removed environment, time and season conditions and caps inside pieces (ruling groups 1, 6, 8), but a text scan still finds "at most" or "up to" in 34 set Effects and 15 item Effects. Some are caps to rewrite as a closing cost or a decay (rule 20g; "each crit puts a coin in the vault (at most 5)"), others are rates or durations that may stand ("at most once a second"). The item pass reads each | game-designer, at the item pass | AC-ID-106 |
| 30 | ~~**Who equips a held set piece when an NPC's gear grows? (2026-11-25)**~~ **Closed 2026-11-29** by `design/gdd/npc-builds.md` Rules 4d & 6b: breakthrough held-gear set equip (`on_breakthrough`) equips a cast/NPC's held set piece into the newly opened slot uncapped to Rule 11 `EquipSlots`, unblocking `AC-ID-102` (`artifacts_max = 3` stays worldgen starting budget only) | — | — |
| 31 | **Engine features some set and item Effects need (2026-11-25).** Delayed damage, timer-delay immunity, tick-to-heal, a foe clock stop, a mist tag, and Charmed or Sleep holding the caster's arts. The Effects stay as written (ruling group 8); the features are listed for the combat port in `design/world/depth/builds/engine-wishes.md`. Until each is built, the Effects that need it do nothing | combat port (gameplay-programmer) | Those Effects; AC-ID-108's world start is unaffected |
