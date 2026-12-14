# Codex & Karmic Carryover

> **Status**: In Design
> **Author**: user + Claude
> **Last Updated**: 2026-12-14 (amended for `#50` Observer & God Mode `observer_mode`/`sandbox_mode` Codex & Karma isolation, `POST_DEATH_OBSERVER` *"Keep Watching World"* escrow settlement & `life_over = false`, and Possession `SessionSuccession.hydrate_player_from_record`; earlier 2026-11-21 design review round 1 revisions)
> **Last Verified**: 2026-11-21
> **Implements Pillar**: Pillar 5 "A World That Remembers"; Pillar 3 "Power Is Built, Not Given"
> **Creative Director Review (CD-GDD-ALIGN)**: REVISED 2026-11-21 — the concern (Pillars 3 and 4: a groomed strong heir as a cheap spare life) answered by `heir_cost` (rule 4). Player Fantasy not authored at the standard tier, so not checked.
> **Amended 2026-12-14** (`#50` `observer-god-mode.md` Rules 2, 3, 8; `ADR-0017`): blocks ALL profile-global `CodexStore` discovery & `Lives` writes AND Karmic Carryover earnings whenever `observer_mode == true OR sandbox_mode == true` (closing the omniscient Read-Only Observer Codex loophole); clarifies that post-death *"Keep Watching World"* (`POST_DEATH_OBSERVER`) finalizes eligible mortal awards & the mortal `Lives` Codex entry ONCE, settles any held Continue-mode estate/abode/companion escrow (`w_succession_escrow`) after explicit heir-forfeiture confirmation, and clears `life_over = false`; and specifies that God-Mode Possession (`#50` Rule 8) uses the extracted side-effect-free `SessionSuccession.hydrate_player_from_record(s, pid)` helper (zero karma/perk/generation/estate side effects) and reuses shipped `prior_player` / `prior_player_ids`.

## Summary

Codex & Karmic Carryover decides what outlives a death. A playthrough is started in one of two **modes**: **One Life**
(nhất sinh), where the first death ends the playthrough, or **Continue** (luân hồi kế thừa), where the player goes on
in the same world as a successor. Across all playthroughs a profile-level **Codex** records what the player has
discovered (recipes and variant roots, world knowledge, techniques and items, and the lives lived). Karmic carryover
gives the next life knowledge and unlocked starting options, never stat power.

> **Quick reference** — Layer: `Feature` · Priority: `Vertical Slice` · Key deps: `Save/Load, World DB, Item DB, Alchemy, Spiritual Roots, Achievements, Progression Edges, NPC Relationships, World Generation`

## Overview

Codex & Karmic Carryover is the game's meta-progression: what survives when a cultivator dies. At a new game the
player picks a **mode** for the playthrough. In **One Life** (nhất sinh) a death is final: the playthrough ends with
its epitaph and chronicle, and only the Codex and achievements remain. In **Continue** (luân hồi kế thừa) the world
goes on and so does the player, as a **successor** in the same world: the world keeps its history, the sect, the
feuds and the graves the last life left (Pillar 5, "A World That Remembers").

Behind both modes sits the **Codex** (thiên thư), a record kept on the player's profile across every playthrough. It
holds what the player has discovered: alchemy and crafting recipes and the variant roots (biến dị linh căn) seen or
owned; world knowledge of the fixed continent (secrets uncovered, hidden places, the fixed cast met and their fates,
history learned); cultivation techniques, named items, spirit beasts and herbs met; and the chronicle of every life
lived. Because the world is the same in every playthrough (World Generation, fixed world), this knowledge stays true,
and a returning player plays better because they know more, not because they start stronger.

**Karmic carryover** is what one life hands the next in Continue mode: knowledge from the Codex and unlocked starting
options, never a stat bonus (Pillar 3, "Power Is Built, Not Given"; the intended weak start and the breakthrough
targets stay untouched). The system exists so that death in a game about lifespan is a turn of the story, not only a
loss, and so the Achiever's urge to collect has a home.

## Detailed Design

### Core Rules

**Modes**

1. **A mode per playthrough.** A new game starts in one of two modes, chosen with the birth mode and fixed for the
   whole playthrough (stored in the save, shown on the save slot):
   - **One Life (nhất sinh):** the first death of the player's character ends the playthrough.
   - **Continue (luân hồi kế thừa):** a death opens the succession step (rule 4), and the playthrough goes on in the
     same world.
2. **Saves are ordinary in both modes** (user decision 2026-11-21: reload allowed). One Life only means there is no
   successor; a save made before the death can still be loaded. The Codex is not rolled back by loading (rule 7).
3. **One Life's end.** On the death the game writes the epitaph and the chronicle (as built), adds the life to the
   Codex (rule 9), marks the playthrough **ended**, and offers a new game *(Amended 2026-12-14 — `#50` `observer-god-mode.md` Rule 2: the death / succession screen in both One Life and Continue modes also offers **"Keep Watching World"** [`POST_DEATH_OBSERVER`], which finalizes eligible mortal awards and the mortal `Lives` Codex entry ONCE before transition, settles any held Continue-mode estate/abode/companion escrow after explicit heir-forfeiture confirmation, and clears `life_over = false` so the detached world clock and ratings run cleanly without altering `sandbox_mode` or revoking prior achievements — while blocking all subsequent profile-global `CodexStore` discovery writes while `observer_mode == true` or `sandbox_mode == true`)*. An ended playthrough can be read (its
   chronicle and world) but not played on. Ended is a status of the save: an earlier save of the same playthrough is
   still Active (rule 2). Each playthrough has a `playthrough_id` stored in its saves (rule 11).

**Succession (Continue mode)**

4. **The succession step.** When the player dies in Continue mode, `GameSession._end_life()` first runs NPC
   Relationships rule 13 (passing ties to heirs) and pre-estate death refunds (`MarketAuctions.on_person_death` and
   talisman `sealing_job` refund), then **holds** both the dead player's post-refund material estate (`purse_dead` and
   items, rule 4a) and surviving companions (rule 4b) intact on `last_death.player_id` across the saveable
   `playthrough_status == "succession"` holding window until the player chooses one successor:
   - **An heir:** any living child or disciple of the dead player (NPC Relationships kin as parent, or sư đồ as
     master). Play moves to that person (`heir_id`) as they are: their realm, build, items, ties, sect and place, plus
     their bounded Continue-mode estate share (rule 4a, Formulas D) and eligible held companions (rule 4b) both settled
     to that same chosen `heir_id` inside `succeed_heir(heir_id, opts)`. *(Amended 2026-12-14 — `#50` `observer-god-mode.md` Rules 2 & 8; `ADR-0017`: the Continue succession screen also offers **"Keep Watching World"** (`POST_DEATH_OBSERVER`) alongside heirs, rebirth, and ending the playthrough — requiring an explicit heir-forfeiture confirmation modal, finalizing eligible mortal awards & the mortal `Lives` Codex entry ONCE, settling any held Continue-mode estate/abode/companion escrow (`w_succession_escrow` / `last_death.player_id`) via standard death settlement so nothing remains orphaned, and clearing `life_over = false`. Observer/God-Mode **Possession** (`Nhập Thể`, `#50` Rule 8) NEVER calls `succeed_heir()` directly; instead it uses the extracted side-effect-free **`SessionSuccession.hydrate_player_from_record(s, pid)`** helper [zero karma, destiny-perk, `continue_generation`/`fated_continue_generation`, or estate side effects] and reuses shipped **`prior_player` / `prior_player_ids`** while latching `sandbox_mode = true`.)* **An heir costs karma by their realm**
     (`heir_cost`, Formulas B; user decision 2026-11-21 & Locked Ruling A2): a Luyện Khí (`r_heir = 0`) heir remains
     free (`0` Karma) to keep Continue mode accessible, while a stronger heir must be paid for by what the lives before
     did, so a groomed disciple is not a free spare life. An heir the karma cannot pay for is shown greyed with the
     cost.
     - **4a. Continue-Mode Estate Holding Window, Cap & Tax (Locked Ruling A2 — anti-skip guard for `0`-Karma heirs):**
       To keep `0`-Karma Luyện Khí heirs accessible without letting a Continue player funnel an endgame fortune,
       stockpiled breakthrough pills, or century-old herbs into a fresh Qi Refining heir to skip early-game Spirit Field
       / Alchemy / lifespan gates (Pillar 4) and break the per-life `0.70 / 0.70 / 0.30 / 0.20` pacing targets, material
       estate settlement is unified with Rule 4b's saveable Continue `"succession"` holding window:
       0. **Unified `"succession"` holding window & resolution paths:** In Continue mode, `GameSession._end_life()`
          (strictly **after** `MarketAuctions.on_person_death` and talisman `sealing_job` refund restore escrowed stones
          and items) **holds** `dead_player`'s post-refund `purse_dead` and items intact alongside Rule 4b's surviving
          companions across saveable `playthrough_status == "succession"` (never settling `_settle_player_purse` or
          `items_on_death` prematurely before succession is chosen; One-Life death still settles immediately inside
          `_end_life()`). On **`succeed_heir(heir_id, opts)`**, apply Formula D (`continue_heir_estate` using the
          chosen `heir_id`'s `r_heir`) and clauses 1–3 below to that **same chosen `heir_id`** (routing
          `purse_dead − heir_purse` via Living World Tick Formula F and moving excluded/over-cap unbound items to Lost
          at the place of death via `WorldDB.items_on_death`, alongside Rule 4b companion transfer). On
          **`succeed_rebirth(opts)`, `end_playthrough()`, or post-death *"Keep Watching World"* (`enter_observer_mode("post_death")`, after explicit heir-forfeiture confirmation)**, settle the held material estate (`w_succession_escrow` / `last_death.player_id`) via standard Living World
          Tick Rule 9 / Formula F (`Inheritance.heir_of` if any, else sect treasury / `W_dead`, plus
          `WorldDB.items_on_death`) alongside Rule 4b companion wild release / colony clearing (and clear `life_over = false` when entering `POST_DEATH_OBSERVER`).
       1. **Breakthrough pills & aged breakthrough main herbs excluded:** Player-brewed breakthrough pills
          (`effect.type == "breakthrough"`) are bound to the brewer (`bound: true`) on creation, and any remaining
          un-brewed/gifted breakthrough pills as well as breakthrough main herbs (`breakthrough_main_herbs(gd)`) are
          excluded from Continue-mode heir estate transfer (moving to Lost at the place of death via World DB
          `items_on_death` when `succeed_heir(heir_id)` runs).
       2. **Taxed & realm-capped spirit stone purse (Formula D, Formula H-conserving):** On `succeed_heir(heir_id)`,
          the chosen heir receives at most
          `heir_purse = min(floor(purse_dead × (1 − estate_tax_rate)), heir_purse_cap_by_realm[r_heir])` (defaults
          `estate_tax_rate = 0.50` *(guess)*, `heir_purse_cap_by_realm = [200, 1200, 10000, 80000, 300000]` *(guess)*).
          The taxed/excess remainder `purse_dead − heir_purse` routes strictly through Living World Tick Formula F (to
          the dead player's sect treasury if a member, else `W_dead` burned from the region so Formula H `|gap| == 0`).
       3. **Signature heirloom continuity vs. capped bulk stockpile:** On `succeed_heir(heir_id)`, up to
          `heir_heirloom_max` (`3` *(guess)*) unbound equipped/signature items (prioritizing unique/named artifacts,
          *Phù Bảo*, and highest-tier equipped gear, still gated by the heir's realm equip rules; bound items stay bound
          and become Lost per Item DB Rule 14) plus up to `heir_misc_item_cap` (`5` *(guess)*) non-breakthrough unbound
          items (manuals gated by `tier <= r_heir + 1`, strictly excluding breakthrough pills and breakthrough main
          herbs) transfer to the chosen `heir_id`. Any excluded or over-cap unbound items become Lost at the place of
          death via `items_on_death`.
     - **4b. Companion `"succession"` Holding Window (`spirit-beasts.md` Rule 6 & Edge Cases):** Because
       `playthrough_status == "succession"` is saveable (`save-load.md` Rule 10) and precedes the player's choice:
       1. In Continue mode, `GameSession._end_life()` (after any post-combat/tribulation F6 attrition,
          `MarketAuctions.on_person_death`, and talisman `sealing_job` refund) clears `is_natal = false` on any Natal
          Beast and **holds** BOTH the post-refund material estate (`purse_dead`/items, Rule 4a) AND all surviving
          living beasts (`owner_id == dead_player.id`, preserving prior `was_natal` / `bond_years` for deterministic
          priority sorting) and `dead_player.insect_colonies` intact across the `"succession"` holding window — never
          releasing companions to wilds or settling the estate prematurely during Continue `_end_life()`. *(One-Life
          death settles the estate via Living World Tick Rule 9 / Formula F + `items_on_death`, releases surviving
          beasts to wilds, and clears colonies immediately inside `_end_life()`.)*
       2. On **`succeed_heir(heir_id, opts)`**, settle BOTH the held material estate (Rule 4a Formula D, using
          `heir_id`'s `r_heir`) AND eligible held beasts (`realm_index <= min(4, heir.realm_index + 1)`) and eligible /
          `heirloom_locked` `insect_colonies` from `last_death.player_id` to the **same player-chosen `heir_id`** per
          Rule 4a and `spirit-beasts.md` Edge Cases (deterministic priority, heir slot caps, combined Cap `#17` & `+1`
          beast roster guard), then release all uninherited/excess beasts to the wilds (`owner_id = ""`,
          `is_natal = false`) and disband over-slot colonies. **Unified chosen-heir settlement:** both material estate
          and companion inheritance follow the player's chosen `heir_id` together (even when `Inheritance.heir_of`
          would have named a different default sibling/disciple).
       3. On **`succeed_rebirth(opts)`, `end_playthrough()`, AND post-death *"Keep Watching World"* (`enter_observer_mode("post_death")`, after explicit heir-forfeiture confirmation)**, settle the held material estate (`w_succession_escrow` / `last_death.player_id`) via standard
          Living World Tick Rule 9 / Formula F (`Inheritance.heir_of` if any, else sect treasury / `W_dead`, plus
          `items_on_death`) AND immediately release all held surviving beasts of `last_death.player_id` to the wilds
          (`owner_id = ""`, `is_natal = false`) and clear `dead_player.insect_colonies` so no estate, abode escrow, or companions remain
          orphaned on a dead owner record.
     - **4c. Core Formation+ Heir Natal Treasure Tenure Handoff (`npc-builds.md` Rule 7 & `artifact-refining.md` Rule 9):**
       Core Formation+ NPCs store Natal Treasure tenure lazily in `(natal_base_seasons, natal_anchor_season)` while
       player tenure ticks per season in `player.natal_seasons` (`_pass_season` Step 9b). Inside
       `GameSession.succeed_heir(heir_id, opts)`, strictly **before** handing control to `heir`, materialize:
       - If `heir.natal_item_id != ""`: set
         `heir.natal_seasons = heir.natal_base_seasons if heir.natal_paused else natal_seasons_eff(heir, season_index())`
         (matching `npc-builds.md:140` and `artifact-refining.md:91`, so paused NPC heirs retain their banked
         `natal_base_seasons` instead of reading `0` from `natal_seasons_eff`, while unpaused heirs materialize
         `heir.natal_base_seasons + max(0, season_index() - heir.natal_anchor_season) × (2 if heir.has_capability(3) else 1)`
         when `heir.natal_anchor_season >= 0`), and reset **`heir.natal_base_seasons = 0`** and
         **`heir.natal_anchor_season = -1`** (preserving `heir.natal_paused`).
       - If `heir.natal_item_id == ""`: ensure `heir.natal_seasons = 0`, `heir.natal_base_seasons = 0`,
         `heir.natal_anchor_season = -1`, and `heir.natal_paused = false`.
       This preserves 100% of an NPC heir's accumulated Natal bond tenure with zero wipe-to-0 and zero double-counting.
   - **A rebirth (chuyển thế):** a new person, created as at a new game (birth mode, origin, roll), enters the same
     world `rebirth_years` after the death. The world ticks through those years first (Living World Tick, as the
     closed-door command does). The reborn is a stranger to the world: no ties, no estate. **Recognition** (user
     decision 2026-11-21): the people who held a tie with the dead player at the death (kept in the playthrough's save
     as `past_ties`: ids and kinds) feed a past-life event pool. Authored events may let one of them sense the past
     life (a recognition, a test, a renewed feud), at most `recognition_max` a life; no tie carries by itself, and an
     event forms ties only by its own effects.

   Rebirth is always offered, so a Continue playthrough never ends for lack of an heir; the player may also choose to
   end it.
5. **What the successor brings.** Every successor, heir or reborn:
   - picks one **destiny perk** (thiên mệnh) from `3 + perk_extra` rolled options in Fated birth, or any one in
     Self-made birth (Progression Edges part 1; Formulas). A perk the person already holds is not offered again.
     **An heir keeps the dead life's birth mode** (Fated or Self-made; `cheated` stays on the save); a reborn picks it
     as at a new game. Rules 6 and 9 read that mode;
   - has the protagonist's edge from then on: fortuitous encounters and the breakthrough bonus (Progression Edges
     parts 3 and 4), as every player life does;
   - knows what the Codex knows (rules 7–8);
   - if reborn, also receives the two starting Phá Cảnh Phù (Progression Edges part 2). An heir does not: they are
     not newly born.

   Nothing else carries: no stats, no purity, no cultivation base, no items beyond what rule 4a's bounded Continue-mode
   heir estate rules hand an heir (Pillar 3 & Locked Ruling A2; the breakthrough targets 0.70 / 0.70 / 0.30 / 0.20 are
   measured per life with the edge).
6. **Karma (nghiệp duyên) is per playthrough.** Each life that ends in Continue mode earns karma from what it did
   (Formulas), subject to the rule 9 gate (a Self-made, `cheated`, `observer_mode == true`, `sandbox_mode == true` *(Amended 2026-12-14, `#50` Rule 3)*, `debug` or `buildgen` life earns 0). Karma is spent only at that playthrough's next succession, on starting options:
   - an heir (`heir_cost` by the heir's realm, rule 4);
   - extra destiny perk options (`perk_extra`);
   - a **lineage rebirth**: a reborn may start as an outer disciple of the dead life's sect, or in its clan, if that
     sect or clan still exists (the three ordinary origins stay free).

   Unspent karma carries to the next succession of the same playthrough. Karma never crosses playthroughs and never
   exists in One Life.

**The Codex (thiên thư)**

7. **A profile record.** The Codex lives on the player's profile, outside any save (like `user://achievements.json`),
   and is shared by every playthrough of both modes. An entry is written the moment it is earned and is never
   removed: loading an older save does not undo it. Entries are keyed by authored ids, which are the same in every
   game because the world is fixed (World Generation); facts rolled per game (where a hidden place lies this time) are
   never stored as Codex truths.
8. **What it holds, and what each entry does in a life.** An entry has a level, **seen** or **known**:

   | Book | Seen when | Known when | Effect in later lives (knowledge, not possession) |
   |---|---|---|---|
   | Recipes (đan phương, khí phương, phù, trận) | A recipe is shown or found | The player crafts it once | Known: the recipe is known from the start of a life; materials, skill and the success roll are unchanged |
   | Variant roots (biến dị linh căn) | Seen on any person | Owned by the player | Seen: its description; known: its formation conditions (Spiritual Roots) |
   | World: secrets and hidden places | A rumour names it | The player enters it | Known: its lore and its 2–3 candidate sites show as rumours; which site holds it this game does not |
   | World: the fixed cast | Met | — | Their profile (name, sect, known traits) and their fates in past lives |
   | World: history | A history entry is learned | — | Readable from the start |
   | Techniques (công pháp), named items | Seen | Owned | Their requirements and description; never the thing itself |
   | Beasts and herbs | Met or found | Tamed or harvested | Their kinds, ages and uses |
   | Lives | — | A life ends | The epitaph, chronicle summary, realm, age and cause of death |

9. **Who writes the Codex.** Only Fated-birth (Thiên Định) lives that are not marked `cheated` and have **`observer_mode == false` AND `sandbox_mode == false`** *(Amended 2026-12-14 — `#50` `observer-god-mode.md` Rule 3, `ADR-0011`, `ADR-0017`)* write entries, as for
   achievements. Self-made birth, `debug` / `buildgen` lives, and **all saves where `observer_mode == true OR sandbox_mode == true`** read the Codex but add nothing — **blocking ALL profile-global `CodexStore` discovery writes AND Karmic Carryover earnings** (closing the omniscient Read-Only Observer Codex discovery loophole as well as sandbox mutation leaks so normal roguelite progression stays unpolluted). A non-sandbox mortal life's `Lives` entry is written ONCE at its death (in One Life or Continue mode, prior to any `POST_DEATH_OBSERVER` transition); while `observer_mode == true OR sandbox_mode == true` (including a `POSSESSED_SANDBOX` host's death), `CodexStore` rejects all writes including `Lives` entries, enforced defensively in both `Codex.record_life()` (`codex.gd:79-83`) and **`Codex.record_life_data(life_rec)` (`codex.gd:130-133`)** (returning `{}` without calling `store.add_life()` whenever `bool(life_rec.get("sandbox_mode", false)) or str(life_rec.get("mode", "")) == "observer" or str(life_rec.get("playthrough_status", "")) == "observer"`).
10. **The Codex is read, not spent.** Reading it costs nothing and changes nothing in the world; it is the player's
    memory. The advisor, craft lists and map may show Codex knowledge (a known recipe in the craft list, a rumoured
    site on the map), marked as remembered.

**Achievements**

11. Achievements (`design/gdd/achievements.md`, `#32`) stay as built (earned in Fated-birth, uncheated lives, kept across lives) and count in both modes; a
    successor's deeds count like any life's, subject to `achievements.md` Rule 5's Continue-heir anti-exploit gate (mirroring Formula A's `start_realm_this_life`) and Ruling A2 `fated_continue_generation` for `ke_thua_tam_dai`. **A small set of One Life achievements** (user decision 2026-11-21:
    prestige, marked `one_life` in `meta_achievements.json`) is earned only in a One Life playthrough with a non-empty OS-entropy `playthrough_id` (empty-ID denial, `achievements.md` Rule 3) whose save has
    not been reloaded past a death: loading a save whose `playthrough_id` already has a Lives entry in the Codex (each
    Lives entry records its `playthrough_id`) marks that save `death_reloaded`, and a marked save earns no One Life
    achievement. Achievements also display as a synthetic 11th *Thiên Thư* tab appended by `GameQuery.codex_view()` (not stored in `meta_codex.json` or `CodexStore`) with `counts_for_karma: false` (`achievements.md` Rule 10).

### States and Transitions

| Thing | From | To | Trigger | Rule |
|---|---|---|---|---|
| Playthrough | — | Active (life 1) | New game: mode, birth mode, origin chosen | 1 |
| Playthrough | Active | Ended | Death in One Life | 3 |
| Playthrough | Active | Succession | Death in Continue (after `MarketAuctions.on_person_death` & talisman `sealing_job` refund; post-refund `purse_dead`/items & surviving beasts/`insect_colonies` held intact on `last_death.player_id` with `is_natal = false`) | 4, 4a, 4b |
| Playthrough | Succession | Ended / Observer (`POST_DEATH_OBSERVER`) | The player ends a Continue playthrough at succession, or confirms heir-forfeiture to enter *"Keep Watching World"* (`POST_DEATH_OBSERVER`, clearing `life_over = false` after finalizing eligible mortal awards & mortal `Lives` entry ONCE); held estate/abode/companion escrow (`w_succession_escrow`) settled via Living World Tick Rule 9 / Formula F + `items_on_death`, held beasts released to wilds, colonies cleared | 4, 4a, 4b |
| Playthrough | Succession | Active (life n + 1) | An heir chosen (play moves at once; held estate settled to chosen `heir_id` via 4a Formula D, companions transferred/excess released to same `heir_id` per 4b, `heir.natal_seasons` materialized per 4c) or a rebirth chosen (held estate settled via Living World Tick Rule 9 / Formula F + `items_on_death`, held beasts released/colonies cleared per 4b; after `rebirth_years` of world ticks) | 4–4c |
| Codex entry | none | Seen | A seeing event in a writing life | 7–9 |
| Codex entry | Seen or none | Known | A knowing event in a writing life | 7–9 |
| Karma | 0 | k | A Continue life ends | 6 |
| Karma | k | k − spent | Spent at succession | 6 |

A Codex entry never goes back down; karma never goes below 0.

### Interactions with Other Systems

| System | Direction | What passes | Owner of the interface |
|---|---|---|---|
| **Session** (death flow, built) | in / out | In: the player's death, epitaph, chronicle. Out: the mode's end or the succession step, the new player character | Session runs the flow; this GDD the rules |
| **Save / Load** (#5) | in / out | The playthrough's mode, karma and status in the save; the Codex in its own profile file, never rolled back | Save/Load (format) |
| **NPC Relationships** (#46) | in | Rule 13 runs at the death first; an heir successor keeps their own ties (answers #46 Open Question 5) | #46 |
| **Living World Tick** (#28) | in / out | The estate at the death (rule 9 there); the `rebirth_years` of ticks before a reborn enters | Tick |
| **Sects & Missions** (#26) | in | If the dead player led a sect, Sects' succession picks the new head as for anyone; an heir successor may or may not be it | Sects |
| **Progression Edges** (#11) | out | The successor's destiny perk pick (`3 + perk_extra`), two-step reload-safe `pending_perk_offer`/`commit_perk()` and `perks`/`unheld_perks`/`total_perks` view emission (`progression-edges.md` Rule 4), the edge, a reborn's starting talismans | Progression Edges (`progression-edges.md`) |
| **World Generation** (#27) | in | Stable authored ids; hidden places' candidate sites; origins | World Gen |
| **Item Database** (#13), **Alchemy** (#15) and the crafts | in / out | Recipes seen and crafted; a known recipe is known at the start of a life; repeatable named `artifact_blueprint`s (`#16`) and rare `talisman_pattern`s (`#18`) | Item DB, crafts |
| **Spirit Beasts** (#19) | in / out | `Codex._authored_catalogue(BOOK_BEASTS)` (21 authored beasts + 8 Beast Families + 8 Insect Species); Continue-mode `"succession"` holding window (Rule 4b), deterministic inheritance to player-chosen `heir_id` (`<= min(4, heir.realm_index + 1)`, heir Cap `#17` + `+1` beast guard, `heirloom_locked` dormancy exemption), and wild release on Rebirth / `end_playthrough()` / One-Life death | Spirit Beasts (`spirit-beasts.md`) |
| **Artifact Refining** (#16) & **NPC Builds** (#24) | in / out | Rule 4c `succeed_heir()` Natal Treasure handoff materializing `heir.natal_seasons` from NPC lazy `(natal_base_seasons, natal_anchor_season)` before player control begins | Artifact Refining (`artifact-refining.md`), NPC Builds (`npc-builds.md`) |
| **Market** (#20) | in / out | One-Life vs. Continue auction escrow & Claim Box death handling (`on_person_death` strictly before `_settle_player_purse`) and post-merge `_codex_note_item` | Market (`market.md`) |
| **Spiritual Roots** (#6) | in | Variant roots seen and owned; formation conditions shown | Spiritual Roots |
| **Achievements** (#32) | in / out | Shared Fated + uncheated writing gate; Rule 5 Continue-heir anti-exploit mirroring Formula A `start_realm_this_life`; Ruling A2 `fated_continue_generation` (`ke_thua_tam_dai`); Rule 10 synthetic 11th *Thiên Thư* tab appended by `GameQuery.codex_view()` (`counts_for_karma: false`, not stored in `meta_codex.json` or `CodexStore`); OS-entropy `playthrough_id` + empty-ID denial | Achievements (`achievements.md`) |
| **Guidance Layer** (#35), **Debug Terminal** (#36), **Game UI** (#37) | out | Codex knowledge shown in the advisor (`Designed (guidance-layer.md)`), Debug Terminal (`debug-terminal.md:428`, `decision-log.md:213`), craft lists and the map, marked as remembered | Guidance, Terminal, UI |

## Formulas

Values marked *(guess)* are first numbers for the balance pass. Realm index r: Luyện Khí 0, Trúc Cơ 1, Kết Đan 2,
Nguyên Anh 3, Hóa Thần 4.

### A. Karma earned by a life

The karma_earned formula is defined as:

`karma_earned = realm_karma[r_max] + floor(K_new / known_per_karma)`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| r_max | int | 0–4 | the life | Highest realm the life reached; an heir's life counts only realms gained after succession (an heir who gains none earns 0 from `realm_karma`, so paying for an heir who then dies is a strict loss) |
| realm_karma | int | 0 / 1 / 2 / 4 / 6 by r_max | data file *(guess)* | Karma for how far the life got |
| K_new | int | ≥ 0 | a counter in the save | Entries this life raised to **known** for the first time on the profile; the Lives book is not counted. The counter lives in the save and goes back with it on a reload (the Codex does not), so a replayed life finds the entries already known and counts 0 |
| known_per_karma | int | 10 (safe ≥ 1) | data file *(guess)* | New known entries per point of karma |

**Output Range:** 0 upward; in practice 0 to about 12 (a Hóa Thần life that learns 60 new things). Only Continue
lives earn it (rule 6); a writing gate applies as for the Codex (rule 9: a Self-made or cheated life earns 0).
**Example:** a life dies at Trúc Cơ (1) after crafting, owning or entering 25 things new to the Codex:
1 + floor(25 / 10) = **3**.

### B. Spending karma at succession

The karma_spend formula is defined as:

`options = 3 + perk_extra` ; `perk_extra ≤ min(perk_extra_max, karma − heir_cost[r_heir]·heir − lineage_cost·lineage, max(0, unheld − 3))`, and 0 in Self-made birth ; `heir · lineage = 0` (lineage is a rebirth option) ; `karma_left = karma − heir_cost[r_heir] · heir − perk_extra − lineage_cost · lineage`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| karma | int | ≥ 0 | the playthrough | Unspent karma, carried from earlier successions of this playthrough |
| perk_extra | int | 0 – `perk_extra_max` | the player's choice | Extra destiny perk options, 1 karma each |
| perk_extra_max | int | 3 | data file *(guess)* | At most 6 options, of the 8 perks |
| lineage | bool | 0 or 1 | the player's choice | A rebirth into the dead life's sect (outer disciple) or clan, if it still exists (rule 6) |
| lineage_cost | int | 3 | data file *(guess)* | Karma for a lineage rebirth |
| heir, r_heir | bool; int | 0 or 1; 0–4 | the player's choice | An heir chosen, and their realm (a mortal or realm-less heir counts as 0) |
| unheld | int | 0–8 | the successor | Destiny perks the successor does not yet hold |
| heir_cost | int | 0 / 1 / 3 / 6 / 10 by the heir's realm | data file *(guess)* | Karma for an heir; a Luyện Khí heir is free (rule 4; user decision 2026-11-21) |

**Output Range:** `options` 3–6; `karma_left` ≥ 0 (a spend that would go below 0 is not offered).
**Example:** with 4 karma, a rebirth into the old sect (3) plus 1 extra perk option: 4 options, 0 karma left. A life
that dies at Nguyên Anh after 30 new discoveries earns 4 + 3 = 7: enough for a Nguyên Anh heir (6) and 1 extra perk
option, or a Kết Đan heir (3) with 3 extra options and 1 left. A Hóa Thần heir (10) needs karma saved over lives.

### C. Rebirth gap

`rebirth_years = start_age(origin)` (16 for every origin today, `character.gd`)

The reborn is born in the season of the death and the game resumes when they reach the origin's start age, so the
world ticks `4 × rebirth_years` seasons (64) first, as the closed-door command does (Living World Tick AC-LW-40: 400
seasons within 60 s, so 64 seasons take about 10 s).

`recognition_max` = 2 *(guess)*: past-life recognition events a reborn's life may draw (rule 4).

### D. Continue-mode heir estate cap & tax (Locked Ruling A2)

In Continue mode, `GameSession._end_life()` (after `MarketAuctions.on_person_death` and talisman `sealing_job` refund) holds the dead player's post-refund `purse_dead` and items intact alongside Rule 4b's surviving companions across saveable `playthrough_status == "succession"`. When the player chooses `succeed_heir(heir_id)`, the `continue_heir_estate` formula runs against that held estate using the chosen `heir_id`'s `r_heir`:

`heir_purse = min(floor(purse_dead × (1 − estate_tax_rate)), heir_purse_cap_by_realm[r_heir])` ; `purse_remainder = purse_dead − heir_purse` (routed to the dead player's sect treasury if a member, else `W_dead` per Living World Tick Formula F, preserving Formula H `|gap| == 0`).

Unbound item transfer to the chosen `heir_id` is capped at `heir_heirloom_max` equipped/signature heirloom items (prioritizing unique/named gear, *Phù Bảo*, and highest-tier equipped artifacts) plus `heir_misc_item_cap` non-breakthrough unbound items (`tier <= r_heir + 1` for manuals). Player-brewed breakthrough pills carry `bound: true` on creation, and all breakthrough pills (`effect.type == "breakthrough"`) and breakthrough main herbs (`breakthrough_main_herbs(gd)`) are excluded from heir transfer; excluded and over-cap unbound items become Lost at the place of death via `WorldDB.items_on_death` (while bound items stay bound and become Lost per Item DB Rule 14). If the player chooses `succeed_rebirth()` or `end_playthrough()` instead, Formula D does not run: the held material estate settles via standard Living World Tick Rule 9 / Formula F (`Inheritance.heir_of` if any, else sect treasury / `W_dead`, plus `WorldDB.items_on_death`) alongside Rule 4b companion wild release / colony clearing.

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| purse_dead | int | ≥ 0 | dead player (`linh_thach`) | Spirit stones held across `"succession"` after `MarketAuctions.on_person_death` & talisman `sealing_job` refund |
| estate_tax_rate | float | 0.50 (safe 0.25–0.75) | data file *(guess)* | Share of purse taxed away on Continue heir succession |
| heir_purse_cap_by_realm | int[5] | 200 / 1,200 / 10,000 / 80,000 / 300,000 by `r_heir` | data file *(guess)* | Maximum spirit stones the chosen `heir_id` of realm `r_heir` can inherit |
| heir_heirloom_max | int | 3 (safe 1–5) | data file *(guess)* | Maximum unbound equipped/signature heirlooms preserved for the chosen `heir_id` |
| heir_misc_item_cap | int | 5 (safe 2–10) | data file *(guess)* | Maximum additional non-breakthrough unbound items transferred to the chosen `heir_id` |

**Output Range:** `heir_purse` in `[0, min(purse_dead, heir_purse_cap_by_realm[r_heir])]`; `heir_purse + purse_remainder == purse_dead` exactly (Formula H conserved).
**Example:** a Nascent Soul player dies in Continue mode with post-refund `purse_dead = 120,000` LT, `2` player-brewed *Hóa Anh Đan*, `3` aged `anh_tam_lien` herbs, `3` equipped signature artifacts, and `20` miscellaneous unbound items; all remain held intact on `last_death.player_id` across saveable `playthrough_status == "succession"`. When `succeed_heir(heir_id)` selects a `0`-Karma Luyện Khí (`r_heir = 0`) heir, Formula D settles to that chosen `heir_id`: `heir_purse = min(floor(120,000 × 0.50), 200) = 200` LT (remaining `119,800` LT routes via Formula F to sect treasury or `W_dead`), the `3` signature artifacts transfer to `heir_id` as heirlooms (unequippable until the heir reaches their tier), up to `5` non-breakthrough misc items transfer to `heir_id`, and the breakthrough pills, breakthrough main herbs, and remaining `15` misc items move to Lost at the death place via `items_on_death` (alongside Rule 4b companion transfer to the same `heir_id`). Choosing `succeed_rebirth()` or `end_playthrough()` instead settles the held estate via Living World Tick Rule 9 / Formula F (`Inheritance.heir_of` if any, else sect treasury / `W_dead`, plus `items_on_death`) and releases/clears held companions per Rule 4b.

**Feedback loop.** Karma buys more perk options, a better perk can make a stronger life, and a stronger life earns more
karma. It is mild and capped: `perk_extra_max` 3, and a perk is one of the eight existing birth perks, so the loop
never adds stat power beyond what a lucky Fated roll gives. Formula D prevents the companion wealth loop where a
`0`-Karma Qi Refining heir could inherit a high-realm ancestor's entire cash/pill/herb stockpile to bypass early realm
gates.

## Edge Cases

**Succession**
- **If the player dies with no living child or disciple:** only rebirth (and ending the playthrough) is offered
  (rule 4).
- **If a child or disciple is the killer** (or the death's known killer by NPC Relationships rule 13): they are not
  offered as heir, as #46 strikes a killer from the heirs.
- **If an heir dies in the same season as the player:** candidates are read after S8b settles the season's deaths, so
  a dead heir is never offered.
- **If the dead player led a sect:** Sects' succession picks the new head as for anyone (Sects rule 15); the heir the
  player chooses may or may not be that head.
- **If the heir is in seclusion, imprisoned, injured or mid-errand:** play moves to them in that state; nothing is
  reset.
- **If the heir carries NPC traits:** they keep them with their stat rows, and their traits colour the player's events
  the way NPC Traits gates options: a trait-gated option appears for them (a Ruthless heir is offered the ruthless
  choice). Nothing is forced; the player still chooses (user decision 2026-11-21).
- **If the successor already holds some destiny perks:** `perk_extra` is only offered up to `max(0, unheld − 3)`
  (Formulas B), so no karma is ever charged for an option that cannot be shown; with `unheld` ≤ 3 all unheld perks
  show. With none left, the pick is skipped.
- **If a lineage rebirth's sect or clan is gone when the reborn enters** (destroyed during the `rebirth_years` of
  ticks): the reborn starts as a loose cultivator (tán tu) in that region and the `lineage_cost` is refunded.
- **If a Continue life was Self-made or cheated:** a successor is still offered; that life earns no karma and writes
  no Codex entries except its Lives entry (rule 9).

**Saves and the Codex**
- **If the player loads a save from before a death:** the Codex keeps everything written since, including the Lives
  entry of the death that was undone (rule 7); karma lives in the save and goes back with it.
- **If the Codex file is missing or unreadable:** the game plays on with an empty Codex, keeps the bad file aside
  as a backup and says so once; play is never blocked by the Codex.
- **If a data update removes an authored id an entry points to:** the entry is kept but hidden; it reappears if the
  id returns.
- **If a known recipe needs a craft level the life does not have:** it shows as known and not yet usable.
- **If a hidden place was entered in an earlier game:** the Codex shows its 2–3 candidate sites, never the site it
  took this game (rule 8); finding it is still play.

**One Life**
- **If the player dies in One Life and then loads an earlier save:** allowed (rule 2); the playthrough is Active
  again in that save, the earlier death stays in the Codex, and the save is marked `death_reloaded`: it earns no One
  Life achievement (rule 11).

- **If the player saves and reloads while in Continue-mode `"succession"` with held estate or surviving beasts / `insect_colonies`:** Rules 4a and 4b hold BOTH `dead_player`'s post-refund material estate (`purse_dead` and items, after `MarketAuctions.on_person_death` and talisman `sealing_job` refund) AND surviving beasts (`owner_id == last_death.player_id`, `is_natal = false`) and `insect_colonies` intact across the saveable `"succession"` window until the player completes their choice; choosing `succeed_heir(heir_id)` settles both the held material estate (Formula D using `heir_id`'s `r_heir`, routing remainder via Formula F and excluded/over-cap unbound items to Lost via `items_on_death`) and eligible companions to that same `heir_id` (and releases excess), while choosing either `succeed_rebirth()` or `end_playthrough()` settles the held material estate via standard Living World Tick Rule 9 / Formula F (`Inheritance.heir_of` if any, else sect treasury / `W_dead`, plus `items_on_death`) and releases all held beasts to wilds and clears colonies.
- **If the chosen heir is Core Formation+ and already attuned to a Natal Treasure as an NPC:** Rule 4c materializes `heir.natal_seasons = heir.natal_base_seasons if heir.natal_paused else natal_seasons_eff(heir, season_index())` and clears `natal_base_seasons = 0, natal_anchor_season = -1` (preserving `heir.natal_paused`) inside `succeed_heir()` before player control begins, so decades of NPC Natal bond tenure neither wipe to `0` nor double-count once `_pass_season` Step 9b starts ticking.

**Degenerate strategies**
- **Grooming a strong disciple as a spare life:** priced, not banned: an heir costs `heir_cost` karma by their realm
  (rule 4), so a Nguyên Anh heir needs a life that reached about Nguyên Anh and discovered much, and a Hóa Thần heir
  needs karma saved over lives. A weak heir and a rebirth stay free.
- **Using a `0`-Karma Luyện Khí heir as an estate vessel to skip early-game gates:** blocked by rule 4a & Formulas D
  (Locked Ruling A2): player-brewed breakthrough pills bind to the brewer, breakthrough pills and breakthrough main
  herbs never transfer, spirit stones are taxed and capped at `heir_purse_cap_by_realm[r_heir]` (`200` LT at Luyện Khí,
  remainder conserved via Formula F), and unbound inventory transfers only up to `heir_heirloom_max` (`3`) signature
  heirlooms plus `heir_misc_item_cap` (`5`) non-breakthrough items (with high-tier heirlooms still realm-gated on equip).
- **Farming karma from the Codex:** `K_new` counts only entries known for the first time on the profile, a finite
  set, so karma from discovery runs out (Formulas A).
- **Reloading to farm Codex entries:** the set of entries is finite and entries give knowledge only; accepted.

## Dependencies

**Upstream (this system needs them)**

| System | Hard / Soft | Interface | Has GDD |
|---|---|---|---|
| Session (death flow) | Hard | The player's death, epitaph, chronicle, new game | No (built) |
| Save / Load (#5) | Hard | Mode, status and karma in the save; the Codex profile file | No (built) |
| World Database (#3) | Hard | People, kin, events, stable ids | No (built) |
| NPC Relationships (#46) | Hard | Children and disciples (heir candidates); rule 13 at the death | Yes |
| Living World Tick (#28) | Hard | Estate at the death (rule 9); the ticks before a rebirth | Yes |
| Progression Edges (#11) | Hard | Destiny perks, two-step reload-safe `pending_perk_offer`/`commit_perk()`, `perks`/`unheld_perks`/`total_perks` view emission (`progression-edges.md` Rule 4), the edge, starting talismans | Yes (`progression-edges.md`) |
| World Generation & History (#27) | Hard | Fixed authored ids, candidate sites, origins, history entries | Yes |
| Item Database (#13), Alchemy (#15), Artifact Refining (#16), Talismans (#18) | Soft | Recipes seen and crafted; Codex discovery tracking for repeatable named `artifact_blueprint`s (`#16`, `artifact-refining.md`) and rare `talisman_pattern`s (`#18`, `talismans.md`) | Yes (`item-database.md`, `alchemy.md`, `artifact-refining.md`, `talismans.md`) |
| Artifact Refining (#16) & NPC Builds (#24) | Soft | Recipes/blueprints seen and crafted; Rule 4c `succeed_heir()` handoff materializing `heir.natal_seasons` from NPC lazy `(natal_base_seasons, natal_anchor_season)` | Yes (`artifact-refining.md`, `npc-builds.md`) |
| Spirit Beasts (#19) | Soft | `Codex._authored_catalogue(BOOK_BEASTS)` (21 authored beasts + 8 Beast Families + 8 Insect Species); Rule 4b Continue-mode `"succession"` holding window, deterministic inheritance to chosen `heir_id` (`<= min(4, heir.realm_index + 1)`, heir Cap `#17` + `+1` beast guard, `heirloom_locked` dormancy exemption); Rebirth & `end_playthrough()` wild release | Yes (`spirit-beasts.md`) |
| Market (#20) | Soft | One-Life vs. Continue auction escrow & Claim Box death handling (`on_person_death` strictly before `_settle_player_purse`) and post-merge `_codex_note_item` | Yes (`market.md`) |
| Spiritual Roots (#6) | Soft | Variant roots and their formation conditions | Yes |
| Sects & Missions (#26) | Soft | Succession of a sect the player led; a lineage rebirth's sect | Yes |
| Achievements (#32) | Soft | Shared Fated + uncheated gate; Rule 5 Continue-heir anti-exploit mirroring Formula A `start_realm_this_life`; Ruling A2 `fated_continue_generation` (`ke_thua_tam_dai`); Rule 10 synthetic 11th *Thiên Thư* tab appended by `GameQuery.codex_view()` (`counts_for_karma: false`, not stored in `meta_codex.json` or `CodexStore`); OS-entropy `playthrough_id` + empty-ID denial | Yes (`achievements.md`) |

**Downstream (they read this system)**

| System | Hard / Soft | Interface |
|---|---|---|
| Guidance Layer (#35) | Soft | Codex knowledge in the advisor, marked as remembered (`Designed (guidance-layer.md)`) |
| Debug Terminal (#36) | Soft | `Codex`, `CodexStore`, `KarmicRules`, `succeed_heir`, `succeed_rebirth`, `end_playthrough` (`decision-log.md:213`, `debug-terminal.md:428`) |
| Game UI (#37) | Soft | The mode choice, the succession screen, the Codex screens |
| NPC Relationships (#46) | Soft | Its Open Question 5 (successor play) is answered by rule 4 |
| Observer & God Mode (#50) *(Added 2026-12-14)* | Soft | Blocks ALL profile-global `CodexStore` discovery/`Lives` writes & Karmic Carryover earnings whenever `observer_mode == true OR sandbox_mode == true` (`#50` Rule 3); adds *"Keep Watching World"* (`POST_DEATH_OBSERVER`, `#50` Rule 2) finalizing eligible mortal awards & mortal `Lives` ONCE, settling held Continue-mode `w_succession_escrow` after explicit heir-forfeiture confirmation, and clearing `life_over = false`; uses side-effect-free `SessionSuccession.hydrate_player_from_record(s, pid)` (zero karma/perk/generation/estate side effects) and shipped `prior_player` / `prior_player_ids` for Possession (`#50` Rule 8) (`design/gdd/observer-god-mode.md`) |

**Back-links written 2026-11-21 (updated for Group-2 GDDs):** NPC Relationships Open Question 5 (answered by rule 4); Achievements (the shared
gate, the `one_life` set, `death_reloaded`, Rule 5 Continue-heir anti-exploit mirroring Formula A `start_realm_this_life`, Ruling A2 `fated_continue_generation` (`ke_thua_tam_dai`), Rule 10 synthetic 11th *Thiên Thư* tab appended by `GameQuery.codex_view()` with `counts_for_karma: false` and not stored in `meta_codex.json` or `CodexStore`, and OS-entropy `playthrough_id` + empty-ID denial; `design/gdd/achievements.md`); Progression Edges
(the successor's perk pick, two-step reload-safe `pending_perk_offer`/`commit_perk()` and `perks`/`unheld_perks`/`total_perks` view emission per Rule 4, talismans only for a reborn, the heir's birth mode;
`design/gdd/progression-edges.md`); Event Engine (the past-life pool); NPC Traits (an heir's traits);
Living World Tick (the estate and the rebirth ticks); World Generation (stable ids and candidate sites).

**Back-link written 2026-11-25** (world-depth rulings, `design/world/depth/DECISIONS-2026-11-25.md` group 12): World
Generation rule 3a adds a chronicle kind **`hidden`** (4 events today, such as N-lang_dao-03), kept out of the public
chronicle and annals until the player uncovers it "by event or Codex". A Codex entry for a `hidden` event that the
player uncovered in a past life uncovers it in the new game too (it then shows in the annals; World Generation Open
Question 15). The Codex stores only the event's stable id, which is the same every game (World Generation rule 2).
The entry kind that records an uncovered event is owed here.

**Back-link written 2026-12-14** (Observer & God Mode `#50`, `design/gdd/observer-god-mode.md` Rules 2, 3, 8; `ADR-0017`): ALL profile-global `CodexStore` discovery/`Lives` writes and Karmic Carryover earnings are blocked whenever `observer_mode == true OR sandbox_mode == true` (closing the omniscient Read-Only Observer Codex loophole); the One Life / Continue death & succession screen offers *"Keep Watching World"* (`POST_DEATH_OBSERVER`), which finalizes eligible mortal awards & the mortal `Lives` Codex entry ONCE, settles any held Continue-mode estate/abode/companion escrow (`w_succession_escrow`) after explicit heir-forfeiture confirmation, and clears `life_over = false`; and God-Mode Possession (`#50` Rule 8) uses the extracted side-effect-free `SessionSuccession.hydrate_player_from_record(s, pid)` helper (zero karma/perk/generation/estate side effects) and reuses shipped `prior_player` / `prior_player_ids`.

## Visual/Audio Requirements

The Codex is a book (thiên thư) in the art bible's ink-wash style (§7): one page per entry, a seen entry drawn in faint
ink, a known one in full ink. A death in One Life closes with the epitaph on a stele; the succession screen shows the
dead and the candidates as portraits on one scroll. No new audio is required; a page-turn and a single bell at a
death are candidates for the audio pass (Audio #38).

## Game Feel

A death in Continue is a turn, not a menu: the epitaph shows first, then the succession screen, and the first season
of the new life follows without a loading break for an heir. For a rebirth the 64 seasons of world ticks show as a
short chronicle of the years passing (the news of those years), so the gap reads as time, not as a wait.

## UI Requirements

- **New game:** mode (One Life or Continue) beside the birth mode and origin, each with one line saying what it means.
  The save slot shows the mode.
- **Succession screen (Continue):** the epitaph; each heir candidate (relation, realm, age, sect, place, notable
  ties); rebirth with its origins (lineage marked with its karma cost and whether the sect or clan still exists); the
  karma total, the spend, and the perk options; "end this playthrough".
- **Codex:** books by rule 8's table, each entry seen or known, with its effect stated; a Lives book listing every
  life (mode, realm, age, cause of death). Known knowledge in other screens (craft list, map rumours) carries a
  "remembered" mark.
- The screens themselves belong to a UX spec (`/ux-design`) before implementation.

## Cross-References

| This GDD | Refers to | Where | Why |
|---|---|---|---|
| Rule 4 | Rule 13 (inheritance), Open Question 5 | `npc-relationships.md` | Ties at the death; successor play |
| Rule 4 | Rule 9 (death and estate); closed-door ticks, AC-LW-40 | `living-world-tick.md` | The estate; the rebirth gap |
| Rule 5 | Destiny perk, edge parts 1–4; Rule 4 two-step reload-safe `pending_perk_offer`/`commit_perk()` and `perks`/`unheld_perks`/`total_perks` view emission | `design/gdd/progression-edges.md` | What a successor gets |
| Rules 7, 9, 11 | Achievements' file and gate; Rule 5 Continue-heir anti-exploit (`start_realm_this_life`); Ruling A2 `fated_continue_generation` (`ke_thua_tam_dai`); Rule 10 synthetic 11th *Thiên Thư* tab appended by `GameQuery.codex_view()` (`counts_for_karma: false`, not stored in `meta_codex.json` or `CodexStore`); OS-entropy `playthrough_id` + empty-ID denial | `design/gdd/achievements.md` | The same profile pattern and gate |
| Rule 8; Dependencies | Repeatable named `artifact_blueprint`s (`#16`) & rare `talisman_pattern`s (`#18`) | `artifact-refining.md`, `talismans.md` | Codex discovery tracking |
| Rule 4, 4b, 8; Dependencies | `Codex._authored_catalogue(BOOK_BEASTS)` (21 authored beasts + 8 Beast Families + 8 Insect Species); `"succession"` holding window, Continue inheritance to chosen `heir_id`, & Rebirth / `end_playthrough()` wild release | `spirit-beasts.md` | Beast book & succession |
| Rule 4c; Dependencies | `succeed_heir()` Natal Treasure tenure materialization from NPC lazy `(natal_base_seasons, natal_anchor_season)` | `npc-builds.md`, `artifact-refining.md` | Core Formation+ heir Natal continuity |
| Rules 3, 4; Dependencies | One-Life vs. Continue auction escrow & Claim Box death handling (`on_person_death` strictly before `_settle_player_purse`) + post-merge `_codex_note_item` | `market.md` | Death settlement & discovery |
| Dependencies | Debug Terminal (`#36`) & Guidance Layer (`#35`, `Designed`) | `debug-terminal.md:428`, `guidance-layer.md` | Terminal commands & Advisor Codex hints (`decision-log.md:213`) |
| Rule 8 | Fixed world, candidate sites, origins | `world-generation.md` | What the Codex may store as true |
| Rule 8 | Variant roots | `linh-can.md` | Seen and known variant roots |
| Rules 3, 4, 6, 9; Dependencies *(Added 2026-12-14)* | `observer_mode == false && sandbox_mode == false` karma/Codex write gate, *"Keep Watching World"* (`POST_DEATH_OBSERVER`) one-time mortal award/`Lives` finalization + `w_succession_escrow` settlement + `life_over = false`, side-effect-free `SessionSuccession.hydrate_player_from_record(s, pid)` + shipped `prior_player` / `prior_player_ids` | `design/gdd/observer-god-mode.md` (`#50` Rules 2, 3, 8); `docs/architecture/adr-0017-observer-mode-and-sandbox-interventions.md` | Observer/sandbox Codex isolation, clean post-death continuation, and side-effect-free Possession hydration |

## Acceptance Criteria

Tags: [Logic] gdUnit4 unit test in `tests/unit/codex/`; [Integration] in `tests/integration/codex/`; [UI] a retained
screenshot in `production/qa/evidence/`. Tests use a Codex file in a temporary folder, never the player's profile
(as Achievements' `--achievements-file`). Numbers come from the data file.

- **AC-CK-01** [Integration] Rule 1. **GIVEN** a new game in One Life, **THEN** the save holds the mode and it cannot
  be changed during the playthrough; the same for Continue.
- **AC-CK-02** [Integration] Rule 3. **GIVEN** One Life, **WHEN** the player dies, **THEN** the playthrough is Ended,
  the Lives entry is written, and no successor is offered.
- **AC-CK-03** [Integration] Rule 2. **GIVEN** One Life with a save from before the death, **WHEN** it is loaded,
  **THEN** play resumes, and the Codex still holds the death's Lives entry.
- **AC-CK-04** [Integration] Rules 4, 4a, 4b. **GIVEN** Continue and a player with 2 living children and 3 living
  disciples, one of whom is the known killer, **WHEN** the player dies, **THEN** the succession step offers the 2
  children, the 2 other disciples, rebirth and "end"; NPC Relationships rule 13 and pre-estate death refunds
  (`MarketAuctions.on_person_death` and talisman `sealing_job` refund) ran before it, while post-refund
  `purse_dead`/items and surviving companions remain held on `last_death.player_id` across saveable
  `playthrough_status == "succession"` until a succession choice resolves.
- **AC-CK-05** [Integration] Rules 4, 4a, 4b. **GIVEN** a Continue-mode death holding post-refund `purse_dead`/items and
  surviving companions across `playthrough_status == "succession"`, **WHEN** `succeed_heir(heir_id)` is chosen, **THEN**
  play moves to `heir_id` with their own realm, items and ties unchanged, plus their bounded Continue-mode estate share
  settled to `heir_id` using `heir_id`'s `r_heir` (Rule 4a, Formulas D) and eligible companions transferred to that same
  `heir_id` (Rule 4b).
- **AC-CK-06** [Integration] Rules 4, Formulas C. **GIVEN** a rebirth is chosen, **THEN** 64 seasons of world ticks
  run, and a new person at age 16 with no ties enters the same world; the world's history shows those years.
- **AC-CK-07** [Logic] Rule 5. **GIVEN** an heir successor in Fated birth with karma 0, **THEN** they pick one of 3
  rolled destiny perks they do not hold, gain the edge, and receive no Phá Cảnh Phù; **GIVEN** a reborn, **THEN**
  they also receive 2 Phá Cảnh Phù.
- **AC-CK-08** [Logic] Formulas A. **GIVEN** a Continue life that reached Trúc Cơ and made 25 entries known for the
  first time, **THEN** it earns 3 karma; **GIVEN** the same life made those entries known in an earlier life, **THEN**
  it earns 1.
- **AC-CK-09** [Logic] Formulas B. **GIVEN** 4 karma, **THEN** offering lineage (3) plus 1 extra perk option leaves 0;
  a spend above the karma held is not offered; `perk_extra` never exceeds 3.
- **AC-CK-10** [Logic] Rule 6. **GIVEN** a One Life playthrough, **THEN** no karma is ever earned; **GIVEN** a new
  Continue playthrough, **THEN** it starts with 0 karma whatever earlier playthroughs earned.
- **AC-CK-11** [Integration] Edge Cases. **GIVEN** a lineage rebirth into a sect destroyed during the 64 seasons,
  **THEN** the reborn starts as a loose cultivator in that region and 3 karma is refunded.
- **AC-CK-12** [Logic] Rules 7, 9. **GIVEN** a Fated-birth life crafts a recipe, **THEN** its entry is known in the
  Codex file at once; **GIVEN** a Self-made or `cheated` life does the same, **THEN** nothing is written except, at
  death, its Lives entry.
- **AC-CK-13** [Integration] Rule 8. **GIVEN** a recipe known in the Codex, **WHEN** a new life starts in either
  mode, **THEN** it is in the craft list marked remembered, and crafting it still needs its materials and level.
- **AC-CK-14** [Integration] Rule 8. **GIVEN** a hidden place entered in an earlier game, **WHEN** a new game rolls
  it to another of its candidate sites, **THEN** the Codex shows all of its candidate sites and not which one holds it.
- **AC-CK-15** [Logic] Rule 7. **GIVEN** a save made at 7 Codex entries and 3 entries written after it, **WHEN**
  that save is loaded, **THEN** the Codex still holds 10 entries.
- **AC-CK-16** [Logic] Edge Cases. **GIVEN** an unreadable Codex file, **THEN** the game starts with an empty Codex,
  keeps the old file as a backup, and shows one notice.
- **AC-CK-17** [Logic] Edge Cases. **GIVEN** an heir successor who already holds 6 of the 8 perks and has 2 karma,
  **THEN** `perk_extra` is capped at 0 (unheld 2 < 3), the 2 unheld perks show and karma stays 2; **GIVEN** 5 held and
  3 karma, **THEN** `perk_extra` is capped at 0 and 3 options show; **GIVEN** a Self-made successor, **THEN**
  `perk_extra` is not offered.
- **AC-CK-20** [Logic] Rule 4, Formulas B. **GIVEN** 5 karma and heirs at Luyện Khí, Kết Đan and Nguyên Anh,
  **THEN** the Luyện Khí heir costs 0, the Kết Đan heir 3, and the Nguyên Anh heir (6) shows greyed with its cost.
- **AC-CK-21** [Integration] Rule 11. **GIVEN** a One Life playthrough, **WHEN** the player dies and then loads an
  earlier save, **THEN** that save is marked `death_reloaded` and a `one_life` achievement reached after it is not
  earned; **GIVEN** a Continue playthrough, **THEN** no `one_life` achievement is ever earned.
- **AC-CK-22** [Integration] Rule 4. **GIVEN** a rebirth after a death with 5 `past_ties`, **WHEN** the reborn's
  life runs, **THEN** at most `recognition_max` (2) past-life events fire, each naming one of those 5, and no tie
  exists between the reborn and them unless an event's effect made it.
- **AC-CK-23** [Integration] Rules 4, 4a, 4b, Formulas D (Locked Ruling A2 — Unified Continue `"succession"` Estate
  Holding Window, Cap & Tax). **GIVEN** a Nascent Soul player dying in Continue mode with post-refund
  `purse_dead = 120,000` LT (after `MarketAuctions.on_person_death` and talisman `sealing_job` refund), `2`
  player-brewed breakthrough pills (`bound: true`), `2` aged breakthrough main herbs, `3` unbound equipped signature
  artifacts, and `10` miscellaneous unbound items who saves and reloads while in `playthrough_status == "succession"`,
  **THEN** `purse_dead` and all held items remain intact on `last_death.player_id` across the reload (not prematurely
  settled into `Inheritance.heir_of` or Lost during `_end_life()`); **WHEN** `succeed_heir(heir_id)` selects a
  `0`-Karma Luyện Khí (`r_heir = 0`) heir (even when `Inheritance.heir_of` would have named a different NPC), **THEN**
  the heir costs `0` Karma, inherits exactly
  `heir_purse = min(floor(120,000 × (1 − estate_tax_rate)), heir_purse_cap_by_realm[0])` (`200` LT) while the remaining
  `119,800` LT routes via Living World Tick Formula F to the sect treasury or `W_dead` (`Formula H |gap| == 0`),
  inherits up to `heir_heirloom_max` (`3`) signature heirlooms and `heir_misc_item_cap` (`5`) non-breakthrough items,
  and inherits **0** breakthrough pills and **0** breakthrough main herbs (excluded/over-cap unbound items move to Lost
  at the death place via `items_on_death`, alongside Rule 4b companion transfer to the same `heir_id`); **AND GIVEN** a
  second reload from `"succession"` where `succeed_rebirth()` or `end_playthrough()` is called instead, **THEN** the
  held material estate settles via standard Living World Tick Rule 9 / Formula F (`Inheritance.heir_of` if any, else
  sect treasury / `W_dead`, plus `items_on_death`, `Formula H |gap| == 0`) alongside Rule 4b companion wild release /
  colony clearing.
- **AC-CK-24** [Integration] Rules 4a, 4b (Unified Estate & Companion `"succession"` Holding Window). **GIVEN** a
  Continue-mode player with `2` living Spirit Beasts (one Natal) and `1` Spirit Insect Colony who dies and saves while
  in `playthrough_status == "succession"`, **WHEN** reloaded, **THEN** both beasts remain held on
  `last_death.player_id` with `is_natal == false`, the colony remains intact, and post-refund `purse_dead`/items remain
  held; **WHEN** `succeed_heir(chosen_heir_id)` is called, **THEN** BOTH the bounded material estate (Rule 4a Formula D)
  AND eligible companions transfer to `chosen_heir_id` (and excess release to wilds / disband); **AND GIVEN** a second
  reload where `succeed_rebirth()` or `end_playthrough()` is called instead, **THEN** the held material estate settles
  via standard Living World Tick Rule 9 / Formula F (`Inheritance.heir_of` if any, else sect/`W_dead` +
  `items_on_death`), all held beasts release to wilds (`owner_id == ""`, `is_natal == false`), and
  `dead_player.insect_colonies` is cleared.
- **AC-CK-25** [Integration] Rule 4c (Core Formation+ Heir Natal Tenure Materialization). **GIVEN** a Core Formation
  NPC heir holding `natal_item_id != ""` with lazy `natal_base_seasons = 40`, `natal_anchor_season = 1200`,
  `natal_paused = false`, and `has_capability(3) == false`, **WHEN** `succeed_heir(heir_id)` runs at
  `season_index() == 1240`, **THEN** `player.natal_seasons` materializes to `80` (`40 + (1240 - 1200) × 1`),
  `player.natal_base_seasons == 0`, `player.natal_anchor_season == -1`, and advancing 1 season ticks
  `player.natal_seasons` to `81` (zero wipe and zero double-count); **AND GIVEN** `natal_paused = true` with
  `natal_base_seasons = 40` and `natal_anchor_season = -1`, **THEN** `player.natal_seasons` materializes to `40`
  (`heir.natal_base_seasons`, preserving `heir.natal_paused == true` rather than reading `0` from `natal_seasons_eff`).
- **AC-CK-18** [UI] **GIVEN** a Continue death, **THEN** the succession screen shows the epitaph, the candidates,
  rebirth with its origins and costs, the karma and the perk options. Screenshot: `codex-succession.png`.
- **AC-CK-19** [UI] **GIVEN** a Codex with seen and known entries in each book, **THEN** the Codex screen shows them
  apart and states each effect. Screenshot: `codex-books.png`.

## Open Questions

| # | Question | Owner | By |
|---|---|---|---|
| 1 | ~~Spare-life heirs~~ **Answered 2026-11-21:** an heir costs karma by realm (`heir_cost` 0 / 1 / 3 / 6 / 10; rule 4, Formulas B) | user | Answered |
| 2 | ~~One Life achievements~~ **Answered 2026-11-21:** all achievements count in both modes, plus a small `one_life` set, lost to a save reloaded past a death (rule 11) | user | Answered |
| 3 | Values marked *(guess)*: `realm_karma`, `known_per_karma` 10, `perk_extra_max` 3, `lineage_cost` 3, `heir_cost`, `recognition_max` 2, `estate_tax_rate` 0.50, `heir_purse_cap_by_realm` `[200, 1200, 10000, 80000, 300000]`, `heir_heirloom_max` 3, `heir_misc_item_cap` 5. Kept as first guesses (user 2026-11-21 & Locked Ruling A2); tuned by autoplay runs of Continue playthroughs | systems-designer | Balance pass |
| 4 | ~~An NPC heir's traits~~ **Answered 2026-11-21:** stat rows kept, and trait-gated event options appear for the player; nothing forced (Edge Cases) | user | Answered |
| 5 | ~~A reborn's link to the past life~~ **Answered 2026-11-21:** a stranger, but a past-life event pool fed by `past_ties`, at most `recognition_max` a life; no tie carries by itself (rule 4) | user | Answered |
