# NPC Interaction & Dialogue

> **Status**: In Design
> **Author**: user + Claude
> **Last Updated**: 2026-12-05 (Acts I–VI "The Deep Weave" Living World Backfill + Task 8 Hardening: `DialogueVoice` reactive `world_flag_lines` [`136`, incl. `60` Act V geopolitical/world-era/phenomena lines `wfl_61..120` + `16` post-`dao_lu` couple-fame lines `wfl_121..136` with optional `exclude_cast_keys: Array[String]` self-gossip filter validated by `DialogueVoice.validate_exclude_cast_keys()` & `InteractionValidator._validate_lines()`], `bond_lines` [`66`, incl. `16/16` timed arrivals, with self-gossip guard], `regional_rumours` [`80` — `4`/region across `20/20` regions, `20` dynamically flag-gated on Act IV/V flags], bespoke `person_lines` [`90` — `100%` of `66` featured + `16` timed arrivals + `8` legends], `supported_tokens` [`15`, incl. `{vocative}`, `{vocative_lead}`], and `InteractionService._pull_news_item` 8-season continental `scripted: true` propagation + Step-4 organic regional rumours preserving `AC-NI-08`; earlier 2026-11-29 back-links from Approved #16, #18, #19, #20)
> **Earlier**: 2026-11-22 (person window spec: rule 4 timed verbs tax the season's focus; the person card shows all traits); 2026-11-20 (NPC Relationships #46 designed: rule 11, loans, Dependencies, OQ 2 answered)
> **Last Verified**: 2026-11-15
> **Implements Pillar**: Pillar 5, A World That Remembers; Pillar 2, Every Number Is Bounded and Visible

## Summary

NPC Interaction & Dialogue is how the player deals with people: a Crusader Kings-style menu of verbs (greet, ask for
news, gift, ask for teaching or a loan, trade, spar, threaten, provoke, ask for work, and later the bond verbs). Each
verb shows whether the person will accept, and why, from a score of attitude, presence, realm gap, traits and
standing, with no dice. Replies come from an authored Vietnamese line library by tone and seniority, with the right
forms of address, and famous people have authored scenes. Attitude, flags and records remember what was done; lasting
bonds belong to NPC Relationships (#46).

> **Quick reference** — Layer: `Presentation` · Priority: `Vertical Slice` · Key deps: `World Database, NPC Traits, Character Stats, Event Engine, Time & Turn; soft: Quests, Sects & Missions, Market (#20), Artifact Refining (#16), Talismans (#18), Spirit Beasts (#19), Combat, Power Rankings, Travel & Map, NPC Relationships (#46, not designed)`

## Overview

NPC Interaction & Dialogue is how the player deals with a person face to face. It works like Crusader Kings' character
interactions: pick someone at your place and choose a verb: greet them, ask for news, ask about someone, give a gift,
ask for teaching or help, trade, spar, threaten, provoke, ask for work, and later the bond verbs (companion, disciple,
sworn sibling, Dao companion). Each verb shows before you choose whether the person **will accept**, with the score's
breakdown (attitude, presence (mị lực), realm gap, their traits, your sect standing), so a refusal is never a mystery
(Pillar 2). Talk itself takes no time; verbs that are real activity (being taught, a spar, a long favour) take part of
a season. Replies come from an authored Vietnamese **line library** keyed by the verb, the result, the person's
attitude, their tone (from their traits) and seniority, with the right forms of address (tiền bối, đạo hữu, sư huynh…);
famous fixed-cast people have their own lines and **authored scenes**, which are Event Engine events fired when you
greet them. What you do is remembered: attitude to the player, flags the Event Engine reads, and records in the World
Database (Pillar 5). This system owns the verbs and the voice; NPC Relationships (#46) will own lasting bonds between
people, and this system only asks for them. Without it the world's 5,000 people are names in a list; with it they are
people who know you.

## Detailed Design

### Core Rules

Direction decisions (user, 2026-11-15): a CK-style interaction menu plus authored scenes; this GDD owns verbs and
voice, #46 owns bonds; talk is free and deeds take time; a layered line library; acceptance is a score with no dice
(CK3); the first set holds the core social, favour, conflict and bond verbs.

**Who and when**

1. **Anyone present.** The player may interact with any living person (not a beast) at the same place. A beast only
   growls (as built).
2. **Meeting.** The first interaction with a person is a **meeting**: their attitude to the player is set to att0
   (NPC Traits F3), and the person becomes **known**. The known list feeds the Event Engine (its rule 19: known
   people live through NPC events, and their news reaches the player). A meeting is a greeting and costs nothing.
3. **Limits.** A person accepts at most `interactions_per_person_per_season` (2) interactions from the player in one
   season, and each verb has its own cooldown with that person (in the verb's record). An interaction that is refused
   still counts. The limit stops pestering, not exploring: there is no limit across people.
4. **Talk is free; deeds take time.** Verbs marked `time` take that share of a season (Time & Turn): teaching 0.25,
   a spar 0.1, a guide's help the travel it covers. Every other verb takes no time. A pending event blocks verbs that
   take time, as it blocks other time-consuming actions (Event Engine rule 9). **How the time is spent** (user decision
   2026-11-22, `design/ux/person.md`): a timed verb is a free action done at once, and its time is taken from the
   season's focus, which then yields (1 − time used) of its normal result (teaching then Cultivate gives 75 % of the
   cultivation; a spar then Travel covers 90 % of the distance). The focus comparison shows the reduced yield; a timed
   verb is refused when less of the season is left than it takes.

**The verb**

5. **A verb is a data record:** an id, a Vietnamese name, its group (social, favour, conflict, bond), **requirements**
   (Event Engine conditions: realm, sect, attitude band, flags, items held, the person's traits), what the player
   **offers** (spirit stones, an item, nothing), its **acceptance** parts (Formulas A), its **effects** on accept and on
   refusal (Event Engine effect vocabulary, through the Event Engine validator and budgets), its **choice tags** (NPC
   Traits rule 8), its cooldown and time, and its line keys (rule 16). A verb whose requirements fail is not shown,
   except bond verbs, which show their missing requirement greyed so the player learns the path.
6. **Acceptance is a score, not a roll.** Before choosing, each verb shows **will accept** or **won't accept** and the
   score's parts (Formulas A). The person accepts when the score is at least 0. The same state gives the same answer;
   the player changes the answer by changing the state (a gift, a better standing, a higher realm), never by asking
   again. Dice appear only where skill meets skill: a spar is a fight, and a threat is a power check (rule 10, Formulas E).
7. **Acting against your own traits.** A verb whose tags oppose one of the player's own traits costs what NPC Traits F7
   says (heart demon or standing); it is never hidden or greyed out (NPC Traits rule 9). A verb that fits a player
   trait may be added for that player (a Vengeful life gets "demand an apology" from someone holding a grudge flag).

**The first set of verbs**

8. **Social.**
   - **Greet (Hàn huyên).** Always accepted. A meeting the first time; afterwards a small attitude gain that shrinks with
     each greeting in the same year (Formulas B). It may fire the person's authored scene (rule 18).
   - **Ask for news (Hỏi tin).** Accepted by score. The person shares one thing they know that the player does not:
     a recent World Database event in their region or sect, a place they have been to (Travel & Map rule 14: it
     becomes heard of), or a **clue** they hold (Travel & Map rule 16; quality by their realm and calling, false
     clues possible). A person with nothing new says so, and the cooldown is not spent.
   - **Ask about someone (Hỏi về người).** Accepted by score. The person tells what they know of a third person: their
     realm, sect, last place, their personality traits (shown), and their own opinion of them (NPC Traits F3).
   - **Give a gift (Tặng lễ).** Always accepted unless their attitude is hostile. Spirit stones or an item; the attitude
     gain follows Formulas B (value against their realm's wealth, their greed, presence, and a yearly fall-off). Refuses
     items flagged `bound: true` (`#16`, `#20`, or taught manuals below), `reserved: true` (`#18` active `sealing_job`
     escrow), `consigned: true` (`#20` auction escrow), equipped items, planted herbs, or living `#19` Spirit Beasts /
     Insect Colonies; gifting an unbound Natal Treasure (`item_id == c.natal_item_id`) requires `Confirm in place`
     (`artifact-refining.md` Rule 9).
   - **Ask for work (Xin việc).** Hands to Quests: if the person has an offer, Quests' rules decide it (Quests rule 2,
     `offers_per_season`). Talking to a person who is the target of a `visit` stage completes it (Quests).
9. **Favours.**
   - **Ask for teaching (Thỉnh giáo).** Needs a teacher above the player's realm, or at the same realm with a technique
     the player lacks. Takes 0.25 of a season. On accept, the player chooses one lesson the teacher can give: a copy of
     a technique manual the teacher has mastered (only to the teacher's sect-mates if it is a sect technique; Công
     Pháp's own rules for fit), or insight: a cultivation speed bonus for the next season (Formulas C). One lesson per
     teacher per year. Any gifted manual copy created by `Ask for teaching` is stamped **`bound: true`**
     (`market.md` Rule 10 / OQ #2c; `item-database.md` Rule 13) so it cannot be flipped into Market stalls, Pavilion
     Pawn, Direct NPC Barter, or Auctions.
   - **Ask for help (Nhờ giúp).** One of: a loan of spirit stones from their purse (Regional Economy & Trade Formula K;
     repaid within a term, rule 15), a guide (travel to a place they know at their knowledge, Travel & Map), or an
     introduction to their sect (a standing step toward joining, Sects & Missions owns the join).
   - **Trade (Giao dịch).** Exchange with the person's own spare goods; attitude changes **what** they show, never a
     separate attitude price factor (Formulas D; user decision 2026-11-15: a price factor on top of presence would open
     a buy-sell loop). **Equipped items are never on offer** (preserved strictly across both tiers). Mutating trade and
     barter commits enforce the **Look-only guard** (`_guard(true)` / `_guard_mutating()`, refusing with
     `{ok: false, reason: "event_waiting"}` whenever a blocking modal event or mercy decision is pending; browsing stays
     unlocked), `market.md` Rule 7's uniform refusal guards (`bound: true`, `reserved: true` [`#18`], `consigned: true`,
     equipped, planted, spent `charges <= 0` *Phù Bảo*, and living `#19` Spirit Beasts / Insect Colonies), and
     `artifact-refining.md` Rule 9's `Confirm in place` on unbound Natal Treasures (`item_id == c.natal_item_id`):
     - **Tier-1 Spare Goods (`InteractionService._exec_trade`):** Uses Market `#20` F1 / Formula G prices (presence
       `eff(mi_luc)`, live sect standing `st`, `#40` `buy_price_pct`/`sell_price_pct`). When
       `InteractionRules.haggle_prices` (`0.90` buy / `1.05` sell) applies to **Tier-1 finished goods**, post-haggle
       prices clamp strictly inside `#20` F1 universal anti-arbitrage bounds (`P_buy_haggled >= P_buy_floor_universal`
       [`0.84×`], `P_sell_haggled <= P_sell_ceil_universal` [`0.792×`]), enforce carry cargo capacity (`AC-TG-45`), and
       preserve `origin_market`. **On-continent raw goods (`ctx.raw == true`) and `linh_thach_khoang` (`9` buy / `7`
       sell, `AC-TG-01b`) are strictly exempt from `haggle_prices`** (trading at un-haggled Formula G `1.10 / 0.90` raw
       prices and fixed `9 / 7` respectively; `market.md` Rule 6, F1, OQ #2i / OQ #3c).
     - **Tier-2 Direct NPC Barter (*Dĩ Vật Dịch Vật* via Z6 `BarterWindow`):** Non-fungible & unique treasures
       (`market.md` Rule 10: `T2+` gear, `grade >= 3`, named/unique artifacts, *Phù Bảo*, `T2+` or `origin == "authored"`
       manuals, `grade >= 2` diagrams/blueprints, `rarity >= 4` or *Phù Bảo* patterns, `rarity >= 3` storage rings,
       `rarity >= 3` beast eggs / `T1+` insect broods, permanent `max_uses > 0` pills, `rarity >= 3` treasures — split
       atomically to `qty == 1` if stackable) open in the dedicated Z6 **`BarterWindow`** (`0.62` width, async
       `BackgroundCall` Stage-2 mirror appraisal under `ADR-0006`'s one-job guard; `market.md` Rule 10 Ch. 2B, Rule 11,
       F7). Entry opens at **`warm` (`att >= 10`)** for unequipped non-unique Tier-2 surplus and **`friendly`
       (`att >= 30`)** for named/unique unequipped pieces (all unequipped treasures at `close`; Formulas D). Both sides
       value items via `#20` F7 (`V_npc(item)` independent of NPC cash purse so `0`-cash NPCs still barter): up to
       **`1.15×`** `V_appraised` (clamped to **`0.79×`** for permanent `max_uses > 0` pills; **`0.55×`** for
       `shelf_origin: true` or `market_bought: true` manuals/blueprints/diagrams/patterns; **`0.80×`** for
       `auction_bought_s` items while `S_abs - auction_bought_s < 4` seasons), NPC unequipped surplus Ask at **`1.25×`**
       `V_appraised`, and bidirectional spirit-stone boot via `MoneyLedger` (`player_boot ∈ [0, c.linh_thach]` or
       `npc_boot ∈ [0, min(cash_max, floor(0.30 × V_npc_received))]`, `0` money minted). Preserves `origin_market`,
       stamps `market_bought: true` on bartered `cong_phap`, and arms `sects.md` F16 on outside-territory
       `sect_owner_id != ""` manuals.
10. **Conflict.**
    - **Spar (Luận bàn).** A foreseen, non-lethal fight through Combat (Event Engine rule 17): it ends at the first
      knockout, no one dies, and the loser's vitality loss is `spar_loss_share` (0.5) of normal. Takes 0.1 season. The
      result counts as a rated fight (Power Rankings rule 12). Attitude after it follows the person's traits (a Brave or
      Martial person respects a hard fight either way; a Proud one resents a loss).
    - **Threaten (Uy hiếp).** A power check (Formulas E): on success the person yields what was demanded, up to the
      event budget and their purse (Formula K), their attitude falls hard and they gain a grudge flag; on failure they
      refuse, and by their traits may attack (an Event Engine fight event, ambush) or leave.
    - **Provoke (Khiêu khích).** Opens a real fight event now (Event Engine, foreseen), with death possible and the
      Event Engine's mercy choice after a win. Attitude falls. In a sect's grounds the sect may react (Sects).
11. **Bonds.** Recruit a companion, take a disciple, swear brotherhood (kết nghĩa), seek Dao
    companionship (đạo lữ). Each has its acceptance score and requirements here; on accept, NPC Relationships (#46)
    creates the bond and owns what it does (`npc-relationships.md`: companion, sư đồ, kết nghĩa and đạo lữ records,
    rule 6's notability gate for kết nghĩa and đạo lữ, and each kind's hook, rule 15a). The verb list gains **repay a debt**
    and **declare enmity** (#46 rule 8: +30 enmity both ways), and a fight event gains **call for help** to sworn siblings (#46 rule 15a,
    `p_help`; a sibling who joins is owed a favour, repaid by a call-in event or optionally at `favour_cost`). The repay
    verb lists each open obligation on a pair (debt, favour, loan) as its own entry; repaying a debt of gratitude asks
    the creditor for a deed with no reward (#46 rule 14). Meeting a person writes the player's met list (#46 rule 6),
    and a bond verb that would evict one of the player's ties names it first (#46 rule 15c). Scores and requirements stay here; #46 refuses a second living master or đạo lữ, which the
    verb shows greyed (rule 5).

**Attitude and memory**

12. **One stored number per person: attitude to the player** (−100 to 100, as built). It moves by verbs (Formulas B),
    quests (Quests Formulas E) and events (Event Engine). Positive changes from verbs scale with presence (Formulas B;
    this GDD owns Character Stats' "scale belongs to NPC Interaction"); losses do not. Each year it drifts one point
    toward the person's opinion of the player (NPC Traits F3), so neglected bonds cool and grudges soften slowly.
    Opinions between two NPCs are computed, never stored (NPC Traits rule 16).
13. **Bands.** Attitude bands name what a person will do and how they speak: hostile (≤ −30), cold (−29 to −10),
    neutral (−9 to 9), warm (10 to 29), friendly (30 to 59), close (60 and up). Hostile and friendly use the existing
    thresholds (`session_actions.json`); cold, warm and close are new.
14. **Deeds are remembered.** A notable interaction (a meeting with a fixed-cast person, a gift above
    `notable_gift_share` of their wealth, a lesson, a loan, a spar, a threat, a provocation, a bond) writes a World
    Database record and an Event Engine flag on the person (`gifted_by`, `taught`, `owes_loan`, `threatened_by`,
    `sparred`), so events, quests and #46 can read it.
15. **Loans fall due.** A loan has a term in seasons (`loan_term`); unpaid at the end, the lender's attitude falls and an
    Event Engine follow-up (the lender comes asking) is scheduled. Repaying early raises attitude a little.

**Voice**

16. **The line library.** Every reply is an authored line (Vietnamese source locale `vi`, localized via
    `design/gdd/localization.md` `#34` Rule 10 & F4), chosen by keys: verb × result (accept, refuse,
    nothing new, first meeting) × attitude band × **tone** × **seniority**. A person's tone comes from their personality
    traits (each trait maps to one tone: courteous, blunt, haughty, gentle, sly, pious, wild, cold; the first held
    trait in catalogue order wins). Seniority is senior, peer or junior by realm gap and, within a sect, rank. Lookup
    falls back from the most specific key to the most general: person → (tone, band, seniority) → (tone, band) → (band)
    → the verb's generic line. A text may have several variants, drawn by a keyed draw so a reload shows the same line.
17. **Forms of address.** Lines use placeholders for how the speaker addresses the player and themselves, chosen by
    seniority, sect, attitude and kinship: tiền bối / vãn bối, đạo hữu / tại hạ, sư huynh / sư tỷ / sư đệ / sư muội in
    one sect, sư phụ / đồ nhi between master and disciple, the plain ngươi / ta for the hostile and the haughty. The
    table of forms is data, driven by the multi-locale `address_table` in `design/gdd/localization.md` Rule 10 & F4
    (`vi` 12-row relational, complete 12-row `en` `{vocative}` table + natural `I`/`you`, `zh` relational mirror; plus `supported_tokens` [`15` canonical tokens including `{vocative}` and `{vocative_lead}`], localized `_default_tokens()`, and sentence-boundary `_capitalize_start()` per `design/ux/person.md:483, 559`).
18. **Authored scenes.** A person (any fixed-cast person, or anyone carrying a flag an event set) may have authored
    conversation scenes: Event Engine events listed under the `on_talk` hook, with their own conditions. When the player
    greets them and a scene's conditions hold, the scene fires instead of the library line. Scenes are how famous people
    tell their history, set up stories, and react to what the player did.
19. **Lines stand alone.** Lines need no LLM and carry placeholders for names, realm labels, places, sects, the person's
    latest history line and the shared rumour. The parked LLM could later voice the same reply inside the same result;
    it never changes the result.

**What NPCs do**

20. **NPCs do not use the menu.** Interactions between NPCs are not simulated verb by verb: their opinions are computed
    (NPC Traits), their acts come from NPC events (Event Engine rule 19), and their bonds from #46. An NPC may still
    start an interaction with the player through an event (a person seeks you out to repay a loan, to thank you, to
    challenge you).

### Living-World Reactive Dialogue & Organic Rumour Discovery (2026-12-05 — Acts I–VI Living World Backfill)

Extended in Acts III–VI ("The Deep Weave") so everyday NPC conversation reflects live continental crises, scripted geopolitics, macro world eras, player relationships with iconic and next-generation cast members, and regional lore across all 20 regions without consuming a single `session.rng` draw (`0` draws; deterministic `RngUtils.keyed_index` over `TextNorm.to_nfc`) and without violating `vi` relational address or `en` `vocative_en` token rules (`#34` Rule 10, Formula F4).

21. **`DialogueVoice` Living-World Extensions (`src/gameplay/interaction/dialogue_voice.gd`, `assets/data/npc_dialogue_lines.json` + `assets/data/l10n/{vi,en}/npc_dialogue_lines.json`):**
    - **`world_flag_lines` (`136` bilingual VI/EN entries; `DialogueVoice.pick_world_reaction`):** Expanded from `60 → 120` in Act V (`wfl_61..wfl_120` for scripted geopolitics, macro world eras, and continental phenomena) and `120 → 136` in Task 8 (adding `16` post-`dao_lu` couple-fame reactive lines `wfl_121..136`). Matches active `EventStore` `"world"` scope flags (`requires_flags` [must be non-empty] and `forbidden_flags`) alongside optional `verbs`, `results`, `sect_keys`, `region_ids`, `tones`, and **`exclude_cast_keys: Array[String]`** filters — reacting live to scripted continental crises & geopolitical/world-era shifts (`ScriptedWorldEvents`), NPC courtships, timed new-generation cast arrivals (`CastLifeEngine`), and post-`dao_lu` couple renown (`story_dl_01..16`).
      - **Speaker Self-Gossip Exclusion (`exclude_cast_keys: Array[String]` — Task 8 Hardening):** `DialogueVoice._entry_excludes_speaker(ed, npc)` skips any `world_flag_lines` entry whose `exclude_cast_keys` lists the speaking NPC's `cast_key`, preventing both spouses and named third-party NPCs from third-person self-gossip on `wfl_121..136`. Malformed (non-Array-of-Strings) values warn once per entry (`_warned_bad_exclude`) and **fail closed** (skipping the entry at runtime), and are strictly rejected at load/CI time by `DialogueVoice.validate_exclude_cast_keys(doc)` wired into `InteractionValidator._validate_lines()` (which also checks every listed key against known `cast_keys` from `world_history.people` and `cast_life_events.timed_arrivals`). Returns `source = "world_flag"`, `fallback_level = -1`, `reaction_id`, and `0` `session.rng` draws.
    - **`bond_lines` (`66` bilingual VI/EN entries, expanded `24 → 66` in Act VI; `DialogueVoice.pick_bond_reaction`):** Covers `50` `featured_cast` stars plus **`16/16` `timed_arrivals`** (`bl_01..bl_66`). Evaluates the player's active `Ties` (`dao_lu`, `friend`, `ket_nghia`, `rival`, `master`, `disciple`, `feud`, `enmity`, `debt`, `favour`) with canonical `target_cast_key` NPCs, filtered by `speaker_sect_keys`, `region_ids`, `tones`, `verbs`, `results`, and optional world flags. Enforces a hard **self-gossip guard** (`target_cast_key != npc.cast_key` so a speaker never gossips about their own bond with the player) and automatically injects `{target}` with the bonded character's display name (`source = "bond"`, `fallback_level = -1`).
    - **`regional_rumours` (`80` bilingual VI/EN entries, expanded `40 → 80` in Act VI — `4` per region across all `20/20` continental regions; `DialogueVoice.pick_regional_rumour`):** Combines `40` baseline entries (`rr_r01..r20`, `2`/region) with `40` Act VI entries (`rr_a6_r01..r20`, `2`/region — half of the Act VI additions [`20` entries, `1`/region] dynamically gated via `requires_flags` on Act IV timed-arrival and Act V geopolitical/world-era/phenomena `"world"` flags). Matches the speaker's `region_id` (or `sect_key`) and active `"world"` flags, skips IDs already in `exclude_ids`, and filters out any rumour whose linked `story_id` is already closed (`_is_story_closed`). Returns `{id, text, place_cid, story_id, region_id}`.
    - **Expanded bespoke `person_lines` (`8 → 48 → 90` characters, full VI & EN parity):** Covers **`100%` of the `66` `featured_cast` stars + `16/16` `timed_arrivals` + `8` continental legends** (`dam_tung_lai`, `doan_ngoc_hanh`, `hoa_trieu_duong`, `mac_quy_khu`, `phan_vat_hoa`, `so_ngoc_ho`, `thoi_khinh_hong`, `to_van_chieu`), each holding bespoke `person:<cast_key>` lines (`fallback_level = 0`) across both VI relational and EN `vocative_en` overlays.
    - **`supported_tokens` (`15` canonical placeholders):** `{you}`, `{self}`, `{npc}`, `{player}`, `{realm}`, `{place}`, `{sect}`, `{history}`, `{rumour}`, `{target}`, `{item}`, `{amount}`, `{lesson}`, **`{vocative}`**, and **`{vocative_lead}`** (sentence-leading capitalized vocative prefix cleanly omitted when blank across `vi`/`en` overlays).
    - **Selection interleaving in `DialogueVoice.pick_line`:** When `reactive_context` is active (`true` by default) and `result == "accept"`: `greet` surfaces matching `bond_lines` then `world_flag_lines` (interleaving 50/50 via `RngUtils.keyed_index("react_slot|...", 2)` when the speaker also has bespoke `person_lines`); `about` checks `pick_bond_reaction` when `locale_opts.target_cast_key` is provided and no `person_lines` apply; `news` falls back to `pick_world_reaction` when no explicit `rumour` token is passed and no `person_lines` apply.
22. **`InteractionService._pull_news_item` Continental News & Organic Rumour Steps (`src/gameplay/interaction/interaction_service.gd`):**
    - Steps 1 (unknown place) and 2 (explicit clue carried by the NPC) remain unchanged.
    - **Step 3 — 8-Season Continental `scripted: true` News Propagation:** Extends WorldDB event lookup so events stamped `data.scripted == true` (from `ScriptedWorldEvents` and `CastLifeEngine`) propagate continent-wide for **`8` seasons** (`max_age = 8 if is_scripted else 4`), using locale-matched `headline_en` / `text_en` when `locale` starts with `"en"` (falling back to `headline_vi` / `ev.text`), and deduplicated per NPC in `npc["shared_news_events"]`.
    - **Step 4 — Organic `regional_rumours` & Non-Hidden Landmark Reveal:** When Steps 1–3 have nothing left to share, `_pull_news_item` invokes `DialogueVoice.pick_regional_rumour(_gd, _db, npc, season_now, seen_rr, raw_lines_v, session.seed_value)`, appends the shared ID to `npc["shared_regional_rumours"]`, and when `place_cid > 0` calls `_reveal_place_by_cid(session, pcid)` to mark non-hidden places in `MapKnowledge` while strictly refusing to reveal `hidden: true` secret realms.
    - **`AC-NI-08` Preservation:** Once Steps 1–4 (including all eligible `regional_rumours`) are exhausted, `_exec_news` returns `nothing_new`, spending **`0`** season interaction count and setting **`0`** cooldown.

### States and Transitions

**A person, seen from the player**

| State | Becomes | When |
|---|---|---|
| Unknown | Known | First interaction (a meeting, att0 set), or met inside an event |
| Known | Known | Attitude moves by band as verbs, quests and events change it |
| Known | Remembered dead | The person dies; the known list keeps them, greyed, with their record |

**A verb, for one person in one season**

| State | Becomes | When |
|---|---|---|
| Hidden | Shown | Requirements hold (bond verbs show greyed with the missing requirement) |
| Shown | Will accept / Won't accept | The score is computed (Formulas A); recomputed whenever the state changes |
| Will accept | Done | The player chooses it; effects apply; cooldown and the per-season count start |
| Won't accept | Refused | The player asks anyway; refusal effects apply (if any); the count is spent |
| Done / Refused | Shown | The cooldown ends and the per-season count has room |

**A loan:** taken → repaid (attitude up a little) or overdue (attitude down, follow-up scheduled) → repaid late or
written off (when the lender dies; loans do not pass to heirs, #46 rule 13).

### Interactions with Other Systems

| System | Direction | What flows | Owner of the interface |
|---|---|---|---|
| World Database (#3) | in / out | People, places, events for news; attitude, known list, cooldowns, loans, records | World DB (storage); this GDD (what is stored) |
| NPC Traits | in | att0 and opinion (F3), trait weights for tags, F7 costs, traits shown on asking about someone | NPC Traits |
| Character Stats (#7) | in | Presence (`eff(mi_luc) − 50`), whose attitude scale this GDD owns (Formulas A, B) | Character Stats (the stat); this GDD (the scale) |
| Event Engine (#23) | in / out | Conditions and effect vocabulary, validator and budgets, the `on_talk` hook, flags; fight events for threats and provocations | Event Engine |
| Time & Turn (#4) | out | Season shares for teaching, spars, guides | Time & Turn |
| Quests (#31) | in / out | Ask for work hands to an offer; a conversation completes a `visit` stage | Quests |
| Sects & Missions (#26) | in / out | Rank and standing in scores; introductions; reactions to a provocation in sect grounds | Sects |
| Market (#20) | in / out | Tier-1 F1 prices & clamped `_exec_trade` haggle bounds (raw goods & `linh_thach_khoang` exempt); Tier-2 `V_appraised`, F7 `V_npc` / `V_npc_ask`, 30% boot cap, provenance flags, Z6 `BarterWindow`, Look-only lock; `bound: true` on `Ask for teaching` manuals | Market (#20) (pricing, appraisal, provenance); this GDD (verbs, attitude gates, Rule 9) |
| Artifact Refining (#16) | in | `bound: true` non-tradable/non-giftable artifacts, unbound Natal Treasure (`c.natal_item_id`) `Confirm in place`, tradable duplicate `artifact_blueprint`s | Artifact Refining (#16) |
| Talismans (#18) | in | `reserved: true` `sealing_job` trade/gift refusal; *Phù Bảo* (`charges >= 1` Tier-2 Barter; spent `charges <= 0` refused) & `talisman_pattern` Barter | Talismans (#18) |
| Spirit Beasts & Spirit Insects (#19) | in | Living beasts growl only (Rule 1) and living beasts/colonies are non-tradable/non-giftable; `beast_egg` & `insect_brood` eligible in Trade/Barter | Spirit Beasts (#19) |
| Regional Economy & Trade | in | Formula K: loans and yields draw on the person's purse | Regional Economy & Trade |
| Combat (#21), Power Rankings | out / in | Spar as a non-lethal foreseen fight; threat odds from fight odds; spars rated | Combat; Power Rankings |
| Travel & Map (#25) | out | Places heard of, clues shared, guided travel | Travel & Map |
| Công Pháp (#9) | out | Technique manual copies by teaching, under its fit rules | Công Pháp |
| NPC Relationships (#46) | out / in | Out: bond verbs ask for bonds; flags and records feed lasting bonds. In: the player's ties for verbs, address and tone | #46 |
| LLM Game Master (#29), parked | in | Could voice a reply later inside the decided result | — |
| Game UI, Debug Terminal | out | The person card, verbs with accept and breakdown, replies, the known list | Game UI |

## Formulas

Every number marked *guess* waits for play. Presence enters as `pr = eff(mi_luc) − 50`, as Character Stats publishes
it (Formulas H); its scale here is this GDD's.

### A. Acceptance score (rule 6)

The acceptance_score formula is defined as:

`S = b_v + k_att · att + k_pr · pr + g_v · |Δr| + k_tr · log2(M) + k_st · standing + Σ flag_v` · accept when `S ≥ 0`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| b_v | int | news 0; ask about 0; trade +10; guide −5; spar −10; introduction −15; loan −20; teaching −25; companion −40; disciple −45; sworn sibling −50; Dao companion −70 | data file (verb record) *(guess)* | How much the verb asks of the person |
| att | int | −100 – 100 | World Database | Their attitude to the player |
| k_att | float | 1 | data file | Weight of attitude |
| pr | float | −49 and up (presence 1 → −49; 150 → 100) | Character Stats H | Presence above the norm |
| k_pr | float | 0.25 | data file *(guess)* | Presence weight: 70 gives +5, 150 gives +25 |
| Δr | int | −4 – 4 | calculated | Their realm index minus the player's |
| g_v | int | teaching −5; loan, guide, introduction −10; spar −15; bond verbs −10; news, ask about, trade 0 | data file (verb record) *(guess)* | Per realm of gap: seniors bother less with juniors, juniors fear seniors |
| M | float | 0.1 – 5 | NPC Traits F2 (the clamped product of their trait weights for the verb's tags) | How the verb suits their traits |
| k_tr | float | 10 | data file *(guess)* | Trait weight: a suited verb (M = 2) +10, an unsuited one (M = 0.5) −10; bounds −33 to +23 |
| standing | float | −100 – 100 | Sects F10 | The player's standing with their sect (0 for a loose cultivator) |
| k_st | float | 0.2 | data file *(guess)* | Standing weight (att0 already counted standing once at the meeting; this term follows it as it changes) |
| flag_v | int | e.g. `owes_loan` −30 on another loan; `taught` +10 on teaching; `spared_by` +20 on any ask | data file (verb record) | Remembered deeds |

**Output Range:** about −220 to 190; only the sign matters, and the card shows every term. A hostile person (−30 or
below) refuses everything but gifts and spars at best.
**Example:** asking a warm-to-friendly elder (attitude 30) one realm above for teaching, presence 50, neutral traits,
no sect: −25 + 30 + 0 − 5 + 0 + 0 = **0 → will accept**. At attitude 25 the score is −5: one gift (Formulas B) closes the
gap. A Greedy merchant (M = 2 on `greedy`) asked for trade at attitude −10: 10 − 10 + 10 = **10 → will accept**.

### B. Attitude change (rules 8, 12)

The attitude_change formula is defined as:

`Δatt = round_half_up(Δ_v · (1 + k_ch · pr))` for a gain; `Δatt = Δ_v` for a loss · applied as
`att' = clamp(att + Δatt, −100, 100)` (attitude is an integer) ·
greeting `Δ_v = greet_gain · 0.5^n_greet` · gift `Δ_v = gift_gain · (1 − e^(−V / W_r)) · M_greedy · 0.5^n_gift` ·
yearly drift `att' = att + sign(op − att) · min(1, |op − att|)`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| Δ_v | float | per verb; at most `attitude_change_max` (10), gifts at most `gift_gain` | data file (verb record) | The verb's base change |
| k_ch | float | 0.01 | data file *(guess)* | Presence scale on gains: presence 1 gives ×0.51, 70 ×1.2, 150 ×2.0 |
| greet_gain | float | 2 | data file *(guess)* | Gain from greeting |
| n_greet, n_gift | int | 0 and up | calculated | Greetings or gifts to this person earlier in the same year |
| gift_gain | float | 15 | data file *(guess)* | Most a single gift can give before presence |
| V | int | ≥ 0 | Item Database base value, or the spirit stones | The gift's value |
| W_r | int | 80 / 600 / 5,000 / 40,000 / 300,000 | registry `event_budget_linh_thach_max` at **their** realm | What counts as a lot to them |
| M_greedy | float | 0.1 – 5 | NPC Traits F2 on tag `greedy` | A greedy person values gifts more |
| op | int | −100 – 100 | NPC Traits F3 | Their computed opinion of the player |

**Output Range:** a gain from 0 to `gift_gain · M · (1 + k_ch · pr)`; attitude always −100 to 100. Repeated gifts in a
year halve each time, so buying a friend takes years, not one purse.
**Example:** 300 spirit stones to a Foundation Establishment (Trúc Cơ) person (W = 600), not greedy, first gift this
year, presence 70: 15 · (1 − e^−0.5) = 5.9, × 1.2 = **+7**. A second, equal gift that year gives 3.54, so **+4**. The same 300
to a Golden Core (Kết Đan) person (W = 5,000) gives 15 · 0.058 · 1.2 = **+1**.

### C. Teaching insight (rule 9)

The teaching_insight formula is defined as:

`bonus = ins_base · (1 + max(0, Δr))` on cultivation speed for the next season

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| ins_base | float | 0.10 | data file *(guess)* | Speed bonus from a same-realm teacher |
| Δr | int | 0 – 4 | calculated | Teacher's realm above the player's |

**Output Range:** +10 % to +50 % for one season. One lesson per teacher per year (rule 9) bounds it.
**Example:** a Nascent Soul (Nguyên Anh) teacher for a Golden Core student: 0.10 · 2 = **+20 %** next season.

### D. Trade by attitude (rule 9)

The trade_offer formula is defined as:

- **Visibility:** `shown(item) = (not equipped(item)) and (band(att) ≥ band_needed(item))`
- **Tier-1 Spare Goods (`_exec_trade`, `market.md` Rule 6 & F1):** Prices equal Market `#20` F1 / Formula G prices (presence `eff(mi_luc)`, live sect standing `st`, `#40` `buy_price_pct`/`sell_price_pct`). When `InteractionRules.haggle_prices` (`0.90` buy / `1.05` sell) applies to **Tier-1 finished goods**:
  `P_buy_haggled = max(P_buy_floor_universal, max(1, ceil(P_buy × 0.90 − 1e-6)))` *(where `P_buy_floor_universal` uses `0.84×`)*
  `P_sell_haggled = min(P_sell_ceil_universal, max(1, floor(P_sell × 1.05 + 1e-6)))` *(where `P_sell_ceil_universal` uses `0.792×`)*
  On-continent raw goods (`ctx.raw == true`) and `linh_thach_khoang` (`9 / 7`, `AC-TG-01b`) are **strictly exempt** from `haggle_prices`. Enforces carry cargo capacity (`AC-TG-45`) and preserves `origin_market`.
- **Tier-2 Direct NPC Barter (*Dĩ Vật Dịch Vật*, Z6 `BarterWindow`, `market.md` Rule 10 Ch. 2B & F7):**
  `V_npc(item) = max(1, floor(V_appraised × WTP_mult))` · `V_npc_ask(item) = max(1, ceil(V_appraised × 1.25 − 1e-6))`
  `boot_max = min(cash_max, floor(0.30 × V_npc_received))` *(NPC → player boot cap; `cash_max = max(0, floor(purse − reserve))`)*
  Trade executes iff `V_npc(player_items) + player_boot ≥ V_npc_ask(npc_items) + npc_boot`.

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| band(att) | enum | hostile … close | rule 13 | Their attitude band |
| band_needed | enum | Tier-1 common spare goods: `neutral` (`att ≥ −9`); Tier-2 non-unique unequipped surplus: `warm` (`att ≥ 10`); Tier-1 better goods (above median rarity) & Tier-2 named/unique unequipped pieces: `friendly` (`att ≥ 30`); all remaining unequipped treasures: `close` (`att ≥ 60`) | data file / `market.md` Rule 10 Ch. 2B | What it takes to be shown an unequipped item (equipped items are never shown, rule 9) |
| P_buy_floor_universal, P_sell_ceil_universal | int | `≥ 1` (`0.84×` / `0.792×`) | `market.md` F1 | Universal Tier-1 finished-good anti-arbitrage bounds clamping `_exec_trade` `haggle_prices` |
| V_appraised, WTP_mult | int, float | `≥ 1`; `[0.55, 1.15]` (caps: `0.79` permanent `max_uses > 0` pills; `0.55` `shelf_origin`/`market_bought`; `0.80` `auction_bought_s` `< 4` seasons) | `market.md` F6, F7 | Reference Tier-2 appraisal and smooth Stage-2 NPC valuation multiplier |
| V_npc_received, cash_max, boot_max | int | `≥ 0` | `market.md` F7; World DB purse | Total NPC valuation of player items (`Σ V_npc`), disposable NPC stones, and 30% NPC-to-player boot cap |

**Output Range:** a hostile or cold person trades nothing; a close one shows everything not equipped. No separate
attitude price factor, so no buy-sell loop beyond Market F1's universal bounds (`0.792 / 0.84 < 0.95`) and Market's
monotone 5-Band Tier-2 hierarchy (user decision 2026-11-15; `market.md` Rules 6, 10).
**Example:** a warm herbalist (`att ≥ 10`) shows 5 common herbs (Tier-1) and unequipped non-unique Tier-2 surplus; at
friendly (`att ≥ 30`), also her 80-year Blood Ginseng and any named/unique unequipped piece. In Tier-2 Barter, a Sword
Elder valuing a player's blade at `V_npc = 7,388` (`cash_max = 4,000`) caps cash boot at `min(4,000, floor(0.30 × 7,388))
= 2,216` LT and asks `1.25 × V_appraised` for any unequipped surplus piece he offers.

### E. Threat check (rule 10)

The threat_check formula is defined as:

`p = clamp(q + k_th · log2(M_cautious), p_min, p_max)` · success on a roll below p (session stream)

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| q | float | 0 – 1 | Event Engine rule 17 (fight odds, keyed samples) | The player's win share against them |
| M_cautious | float | 0.1 – 5 | NPC Traits F2 on tag `cautious` | A cautious person yields more easily, a brave one less |
| k_th | float | 0.1 | data file *(guess)* | Trait weight on the threat |
| p_min, p_max | float | 0.05, 0.95 | data file | No threat is ever certain |

**Output Range:** 0.05 – 0.95.
**Example:** win share 0.70 against a cautious person (M = 2): 0.70 + 0.1 = **80 %**. Against a Brave one (M = 0.5):
**60 %**.

### F. Loans (rule 15)

The loan formula is defined as:

`loan_max = min(loan_share · W_r, purse)` · repay `amount` within `loan_term` seasons · overdue `Δatt = −loan_overdue`
then a follow-up

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| loan_share | float | 0.5 | data file *(guess)* | Most a person lends, as a share of their realm's wealth measure |
| purse | int | ≥ 0 | Regional Economy & Trade (holder) | What they actually hold |
| loan_term | int | 8 seasons | data file *(guess)* | Time to repay |
| loan_overdue | int | 30 | data file *(guess)* | Attitude lost when it falls overdue |

**Output Range:** 0 to half their realm's measure; no interest (money is never created, Formula K).
**Example:** a Trúc Cơ lender with 1,000 in purse lends at most min(300, 1,000) = **300**.

## Edge Cases

- **If the person leaves the place, dies or is absent**: verbs are not shown; the known list keeps them.
- **If a person is met inside an event before any interaction**: they become known with att0 then (rule 2), and the
  next greeting is not a meeting.
- **If the score is exactly 0**: they accept (rule 6).
- **If the player asks a verb shown as "won't accept"**: allowed. It is refused, refusal effects apply (asking a
  hostile person for a loan costs attitude), and the per-season count is spent. Asking can never turn a refusal into
  an acceptance.
- **If a gift is worth 0** (a worthless item): Δatt = 0, and the line says the gift was not valued.
- **If the person has no purse for a loan** (balance 0): the loan verb shows "won't accept: nothing to lend" with the
  purse as the failing part.
- **If the lender dies with a loan open**: it is written off; heirs do not claim it, and a dead borrower's loan is cancelled (#46 rule 13).
- **If the player dies with a loan open**: nothing happens to the lender's purse; the record says the debt died with
  the borrower.
- **If ask-for-news has nothing new**: "nothing new" line; the cooldown and the per-season count are not spent.
- **If a clue shared is false** (Travel & Map rule 16): it is recorded as heard from this person; when the player
  learns it was false, the person's attitude does not change (they believed it), unless they knew (a Deceitful person
  may knowingly pass a false clue: an event flag records it).
- **If two scenes fit on greeting**: the Event Engine's pick rule chooses one by weight (Event Engine rule 7); the
  other waits for a later greeting.
- **If a scene fires on greeting**: the greeting's own attitude gain still applies, once.
- **If a spar's foe has a mortal wound at the end**: in a spar there is no mortal wound: the fight ends at the first
  knockout and both live (rule 10).
- **If a threat succeeds against a person stronger than the player** (q low, but the roll hits): they yield; the
  grudge flag lets their later NPC events strike back.
- **If presence is extreme** (1 or 150): the score term is −12 or +25 and the gain factor ×0.51 or ×2.0; both stay
  inside the bounds above.
- **If the player is in disguise or unknown to a sect** (stealth, false identity): out of scope; Open Questions.
- **If the player tries to trade, barter, or gift a `bound: true`, `reserved: true`, `consigned: true`, equipped,
  planted, spent *Phù Bảo* (`charges <= 0`), or living Spirit Beast/Colony item**: refused atomically with `0` stones
  paid and item untouched (`market.md` Rule 7, `#16`, `#18`, `#19`); an unbound Natal Treasure
  (`item_id == c.natal_item_id`) requires `Confirm in place` (`#16` Rule 9).
- **If a blocking modal event or mercy decision is pending during Trade or Barter**: mutating commits hit
  `_guard(true)` / `_guard_mutating()` and refuse in `0` seasons with `{ok: false, reason: "event_waiting"}` while
  browsing stays unlocked (`market.md` Rule 3, `AC-MK-10b`).
- **If the NPC has `cash_max == 0` in Tier-2 Barter**: `V_npc(item)` remains `>= 1` so item-for-item barter still
  executes; NPC-to-player boot caps at `0` (`boot_max = 0`), while player-to-NPC boot remains allowed (`market.md`
  Rule 10 Ch. 2B).
- **Degenerate: teaching-manual flipping or haggle arbitrage.** Manual copies created by `Ask for teaching` carry
  `bound: true` (`market.md` OQ #2c) and cannot enter Market, Barter, Pawn, Auctions, or gifts; `_exec_trade` Tier-1
  finished haggles clamp inside F1's `0.84` / `0.792` bounds (`0.792 / 0.84 < 0.95`), raw goods & `linh_thach_khoang`
  (`9 / 7`) are strictly exempt from haggle, and Tier-2 Barter obeys `#20`'s monotone 5-Band hierarchy with `0.55×`
  `shelf_origin`/`market_bought`, `0.79×` `max_uses` pill, and `0.80×` 4-season `auction_bought_s` provenance clamps.
- **Degenerate: gift-farming attitude.** Gifts halve each time within a year and scale with the person's realm wealth,
  so maxing a person takes years or a large share of a fortune; attitude also drifts back toward opinion yearly.
- **Degenerate: spar-farming a weak person for rating.** Spars are rated fights: beating a much weaker person moves
  the rating little (Power Rankings), and each spar costs 0.1 season and the person's cooldown.
- **Degenerate: borrow and never repay.** The lender's attitude falls by `loan_overdue`, the follow-up event comes
  asking, and `owes_loan` blocks further loans from anyone who knows the lender (a flag read by their verbs).

## Dependencies

**Upstream**

| System | Hard / Soft | Interface | Has GDD |
|---|---|---|---|
| World Database (#3) | Hard | People, events, places; stores attitude, known list, cooldowns, loans | No (built) |
| NPC Traits | Hard | att0 and opinion (F3), F2 weights for the score, F7 costs | Yes |
| Character Stats (#7) | Hard | Presence `eff(mi_luc) − 50` | Yes |
| Event Engine (#23) | Hard | Conditions, effects, validator, budgets, flags, the `on_talk` hook, fight events | Yes |
| Time & Turn (#4) | Hard | Season shares for time-taking verbs | No (built) |
| Sects & Missions (#26) | Soft | Rank, standing (F10), joining by introduction | Yes |
| Quests (#31) | Soft | Offers and `visit` stages | Yes |
| Market (#20) | Soft | Tier-1 F1 prices & clamped `_exec_trade` haggle bounds (raw goods & `linh_thach_khoang` exempt); Tier-2 `V_appraised`, F7 `V_npc` / `V_npc_ask`, 30% boot cap, provenance flags, Z6 `BarterWindow`, Rule 7 guards, Look-only lock; `bound: true` on `Ask for teaching` manuals | Yes (Approved — `market.md`) |
| Artifact Refining (#16) | Soft | `bound: true` non-tradable/non-giftable artifacts, unbound Natal Treasure (`c.natal_item_id`) `Confirm in place`, tradable duplicate `artifact_blueprint`s | Yes (Approved — `artifact-refining.md`) |
| Talismans (#18) | Soft | `reserved: true` `sealing_job` trade/gift refusal; *Phù Bảo* (`charges >= 1` Tier-2 Barter; spent refused) & `talisman_pattern` Barter | Yes (Approved — `talismans.md`) |
| Spirit Beasts & Spirit Insects (#19) | Soft | Living beasts growl only (Rule 1) and living beasts/colonies are non-tradable/non-giftable; `beast_egg` & `insect_brood` Trade/Barter | Yes (Approved — `spirit-beasts.md`) |
| Regional Economy & Trade | Soft | Purses as holders (Formula K) for loans and yields | Yes |
| Combat (#21), Power Rankings | Soft | Spars, fight odds for threats | Yes |
| Travel & Map (#25) | Soft | Place knowledge, clues | Yes |
| Công Pháp (#9) | Soft | Manual copies and fit for teaching | Yes |
| Localization (#34) | Soft | Multi-locale `address_table` (`vi` 12-row relational, `en` `{vocative}` + natural `I`/`you`, `zh` relational mirror; `localization.md` Rule 10 & F4, per `person.md:483, 559`) | Yes (Designed — `localization.md`) |

**Downstream**

| System | Hard / Soft | Interface |
|---|---|---|
| NPC Relationships (#46) | Hard (for bond verbs) | Bond requests, flags and records |
| Market (#20) | Soft | `BarterWindow` attitude gates (`warm`/`friendly`), Rule 9 no-equipped-gear ban, `_exec_trade` Tier-1 haggle clamp, `Ask for teaching` `bound: true` manuals |
| Quests (#31) | Soft | Conversation completes `visit` |
| Event Engine (#23) | Soft | Known list (its rule 19), `on_talk` scenes, flags from deeds |
| Save/Load (#5) | Hard | Persists NPC attitudes, known list, interaction cooldowns, active loans, and deed flags (`design/gdd/save-load.md:446`, `decision-log.md:213`, Approved) |
| Game UI | Hard | The person card, known list, and Z6 `BarterWindow` |

**Bidirectional check.** NPC Traits, Quests, and Market (#20) already list #30. **Event Engine** gets `on_talk` in its
rule 6 hook list (edited with this GDD). **Character Stats** names "NPC Interaction" as owner of the presence scale
(row 363 and Formulas H), which this GDD now fills. Sects, Regional Economy & Trade, Combat, Power Rankings, Travel &
Map, Công Pháp and the World Database do not name #30; their rows are small and listed in Open Questions rather than
edited now.

**Back-link written 2026-11-25** (world-depth rulings, group 5: dialogue verbs are the first `opens` consumer): **NPC
Traits** (#42, rule 8a; F3) opens 19 `verb:` hooks with a proposed side (self, other, either; catalogue § Hooks by
consumer), each needing its record here (requirements, `b_v`, cooldown, line keys); opinion gains the likes term `lk`.

**Back-links written 2026-11-29** (from Approved `#16` `artifact-refining.md`, `#18` `talismans.md`, `#19`
`spirit-beasts.md`, and `#20` `market.md`): (1) `_exec_trade` Tier-1 finished `haggle_prices` (`0.90` / `1.05`) clamps
strictly inside `#20` F1 universal bounds (`0.84×` buy floor / `0.792×` sell ceiling), enforces `AC-TG-45` cargo cap,
preserves `origin_market`, and strictly exempts on-continent raw goods and `linh_thach_khoang` (`9 / 7`, `AC-TG-01b`);
(2) Tier-2 non-fungible & unique treasures route through Z6 `BarterWindow` (`0.62` width, async `BackgroundCall` Stage-2
mirror appraisal), opening at `warm` (`att >= 10`) for non-unique surplus and `friendly` (`att >= 30`) for named/unique
pieces while preserving Rule 9 (equipped NPC gear never offered), F7 valuation (`1.15×` cap; `0.79×` `max_uses` pills;
`0.55×` `shelf_origin`/`market_bought`; `0.80×` `auction_bought_s` `< 4` seasons; `1.25×` NPC Ask; `30%` NPC boot cap),
and Look-only `_guard(true)` / `_guard_mutating()` (`"reason": "event_waiting"`); (3) `Ask for teaching` manual copies
stamp `bound: true` (`#20` OQ #2c); and (4) uniform Trade/Gift refusal guards sync `#16` (`bound: true`, unbound Natal
`c.natal_item_id` `Confirm in place`), `#18` (`reserved: true`, spent *Phù Bảo*), and `#19` (non-tradable living
beasts/colonies).

## Visual/Audio Requirements

`art-director` not consulted (Lean mode; no art bible yet). Review before production.

- **The person card:** a portrait (fixed cast authored; others by archetype, realm and sect colours), name, realm,
  sect and rank, attitude band as a word and a colour, and **all** of the person's traits (changed 2026-11-22, user
  decision in `design/ux/person.md`: the player always sees everything about everyone; was "the traits the player
  knows"), with their stats, power rating, linh căn and công pháp.
- **Tone is in the words, not effects:** no animation per line. An authored scene uses the Event Engine card.
- **Audio:** a soft cue on a meeting, a warm one on a gift accepted, a cold one on a refusal; a spar uses Combat's audio.

## Game Feel

- **No surprise refusals.** "Will accept / won't accept" is on every verb before choosing, with the reasons; the player
  works toward a yes.
- **People sound like themselves.** A haughty elder and a gentle herbalist answer the same question differently, and
  address the player by the right form (tiền bối, đạo hữu, sư muội).
- **Free to talk, costly to ask.** Greeting and news cost nothing, so exploring the cast is encouraged; teaching and
  loans spend time, favour and future goodwill.
- **Remembered.** A lender comes asking; a spared rival greets you differently; a famous person's scene changes after
  what you did.

## UI Requirements

- **The person card** (above), with the verb list grouped (social, favour, conflict, bond): each verb with will / won't
  accept, the score breakdown on hover or tap, costs and time, and bond verbs greyed with the missing requirement.
- **The reply** under the card: the line, then any effect lines (attitude change with its presence factor, items, the
  clue shared).
- **The known list:** everyone met, with attitude band, last place seen, open loans and flags the player knows of.
- **Trade view (Z6 `BarterWindow`, `market.md` UI Requirements / `AC-MK-11b`):** Dedicated Z6 Side Panel (`0.62` width,
  `"barter": 0.62` in `ui_windows.json`) launched directly from `CharacterWindow` → `Trade` (max 2-level nesting). Shows
  `Will / won't badge` + attitude bands (`neutral` Tier-1; `warm` `att >= 10` Tier-2 non-unique; `friendly` Tier-2
  named/unique; locked goods show the band needed) and explicit Rule 9 `"Equipped items are never offered"` copy across
  2 tabs (**Tier-1 Spare Goods** vs **Tier-2 Barter Tray**). Tier-2 Barter runs off-main-thread `BackgroundCall` Stage-2
  mirror appraisal on `"Propose / Appraise Barter"` (`ADR-0006` one-job guard, `"Appraising…"` busy state, stale-appraisal
  badge when trays change), with `You add` / `They add` Spirit Stone Boot controls (live balance update without
  invalidating cached appraisal, `0`-cash NPC note when `cash_max == 0`), `0.55×`/`0.79×`/`0.80×` provenance/pill cap
  badges & pre-purchase `market_bought` manual tooltip, colorblind-safe `✓ Will accept` / `✗ Short by <X>` meter,
  `Confirm in place` on commit, stale moved/dead NPC read-only banner on `WindowHost` Back, and `🔒` Look-only badges
  during `event_waiting`.
- **Debug terminal:** the same as text, plus the line key chosen and its fallback level.

> **📌 UX Flag — NPC Interaction & Dialogue**: this system has UI requirements. In Pre-Production, run `/ux-design` for
> the person card, the known list and the trade view (`design/ux/barter-window.md`, or shared in
> `design/ux/market-window.md`) before writing epics.

## Cross-References

| This document references | Target GDD | Element | Nature |
|---|---|---|---|
| Rules 2, 12; Formulas A, B | npc-traits.md | F2, F3, F7, rules 8, 9, 16 | Formula dependency |
| Formulas A, B | character-stats.md | Formulas H (presence; scale owned here) | Ownership handoff |
| Rules 5, 18, 20 | event-engine.md | Rules 4, 6 (`on_talk`), 7, 13, 17, 19, 21 | Rule dependency |
| Formulas B, F | design/registry `event_budget_linh_thach_max` | W_r | Data dependency |
| Rule 8 | quests.md | Rule 2, `offers_per_season`, `visit` stage | Ownership handoff |
| Formulas A | sects.md | F10 standing; rank ladder rule 19; F16 forbidden manual leak | Data dependency |
| Rule 9, Formulas F | regional-economy-trade.md | Formula K | Rule dependency |
| Rule 10, Formulas E | combat.md, power-rankings.md | Rules 12, 14; rule 12 | Rule dependency |
| Rule 8 | travel-map.md | Rules 14, 16 | Data dependency |
| Rule 9 | cong-phap.md | Manuals and fit | Rule dependency |
| Rule 9, Formulas D, Edge Cases, UI | market.md (`#20`, Approved) | Rules 3, 6, 7, 10 (Ch. 2B), 11; F1, F6, F7; UI `BarterWindow`; OQ #2c/i, OQ #3c/g | Bidirectional contract |
| Rules 8, 9, Edge Cases | artifact-refining.md (`#16`, Approved) | Rules 5–9 (`bound: true`, Natal `c.natal_item_id`, tradable duplicate `artifact_blueprint`s) | Rule dependency |
| Rules 8, 9, Edge Cases | talismans.md (`#18`, Approved) | Rules 5d, 6 (`reserved: true` escrow, *Phù Bảo* `charges >= 1` / spent refusal, `talisman_pattern`) | Rule dependency |
| Rules 1, 8, 9, Edge Cases | spirit-beasts.md (`#19`, Approved) | Rules 5, 6, 8 (non-tradable living beasts/colonies; `beast_egg` / `insect_brood` Trade/Barter) | Rule dependency |
| Rules 16, 17 | localization.md (`#34`, Designed) | Rule 10 & F4 multi-locale `address_table` (`vi` 12-row, `en` `{vocative}` + `I`/`you`, `zh` relational mirror; `person.md:483, 559`) | Localization contract |
| Dependencies | save-load.md (`#5`, Approved) | Persistence of attitudes, known list, cooldowns, loans, deed flags (`save-load.md:446`, `decision-log.md:213`) | Persistence contract |

## Acceptance Criteria

Test types: [Logic] unit test; [Integration] cross-system test; [Config/Data] data-load check; [UI] retained
screenshot; [Playtest].

- **AC-NI-01** [Logic] Rules 1, 2. **GIVEN** an unknown person at the player's place, **WHEN** the player greets them,
  **THEN** their attitude equals att0 (NPC Traits F3) and they are on the known list; a beast refuses with the growl line.
- **AC-NI-02** [Logic] Rule 3. **GIVEN** 2 interactions with a person this season, **WHEN** a third is tried, **THEN** it
  is refused before the score, with the limit named; a different person accepts.
- **AC-NI-03** [Logic] Rule 4. **GIVEN** teaching accepted, **THEN** 0.25 season passes; a greeting passes none.
- **AC-NI-04** [Config/Data] Rule 5. **GIVEN** a verb record with an unknown condition or effect, **WHEN** data loads,
  **THEN** loading fails naming the verb (Event Engine rule 4).
- **AC-NI-05** [Logic] Rule 6, Formulas A. **GIVEN** teaching, attitude 30, presence 50, Δr 1, neutral traits, no sect,
  **THEN** S = 0 and the card shows "will accept"; at attitude 25, S = −5 and "won't accept". The same state asked twice
  gives the same answer.
- **AC-NI-06** [Logic] Formulas A bounds. **GIVEN** M = 0.1 and M = 5, **THEN** the trait term is −33 and +23.
- **AC-NI-07** [Logic] Rule 7. **GIVEN** a Merciful player choosing Threaten, **THEN** the F7 cost applies and the verb
  was shown, not greyed.
- **AC-NI-08** [Integration] Rule 8, Travel & Map. **GIVEN** a person who knows a place the player has not heard of,
  **WHEN** news is accepted, **THEN** the place becomes heard of for the player; asked again with nothing new, the
  "nothing new" line shows and no count is spent.
- **AC-NI-09** [Logic] Formulas B. **GIVEN** 300 stones to a Trúc Cơ person, presence 70, first gift this year, **THEN**
  +7; a second equal gift the same year gives +4 (3.54 rounded); the same 300 to a Kết Đan
  person gives +1.
- **AC-NI-10** [Logic] Formulas B. **GIVEN** a loss of 10 at presence 150, **THEN** attitude falls by exactly 10.
- **AC-NI-11** [Logic] Formulas B drift. **GIVEN** attitude 40 and opinion 10, **WHEN** a year passes, **THEN** attitude
  is 39.
- **AC-NI-12** [Integration] Rule 8, Quests. **GIVEN** a `visit` stage naming a person, **WHEN** the player greets them,
  **THEN** the stage completes.
- **AC-NI-13** [Logic] Rule 9, Formulas C. **GIVEN** a Nguyên Anh teacher and a Kết Đan student, **THEN** insight gives
  +20 % cultivation speed next season; a second lesson from the same teacher within the year is refused.
- **AC-NI-14** [Logic] Rule 9. **GIVEN** a teacher's sect technique and a student from another sect, **THEN** that manual
  is not offered as a lesson.
- **AC-NI-15** [Integration] Formulas F, Regional Economy. **GIVEN** a Trúc Cơ lender with 1,000, **THEN** the loan is at
  most 300, drawn from their purse (no money created); unpaid after 8 seasons, attitude falls 30 and a follow-up event
  is scheduled.
- **AC-NI-16** [Logic] Formulas D. **GIVEN** a warm person with common Tier-1 spare goods and better/named-unique goods,
  **THEN** common Tier-1 spare goods (and any non-unique Tier-2 surplus) are shown; at friendly the better Tier-1 and
  named/unique unequipped goods are shown too; Tier-1 prices equal the Market's with presence (see `AC-NI-29`/`30` for
  clamped haggle and Tier-2 Barter).
- **AC-NI-17** [Integration] Rule 10, Combat. **GIVEN** an accepted spar, **THEN** the fight is foreseen, ends at the
  first knockout, no one dies, the loser's vitality loss is half the normal amount, 0.1 season passes and the result is
  rated.
- **AC-NI-18** [Logic] Formulas E. **GIVEN** win share 0.70 and M_cautious 2, **THEN** p = 0.80; with q = 1 and M = 5,
  **THEN** p = 0.95.
- **AC-NI-19** [Integration] Rule 10. **GIVEN** a provocation, **THEN** an Event Engine fight event opens at once with
  foreseen situation and the mercy choice after a win.
- **AC-NI-20** [Logic] Rule 11. **GIVEN** #46 not built, **THEN** bond verbs are absent from shipped data (provisional).
- **AC-NI-21** [Logic] Rule 13. **GIVEN** attitudes −30, −10, 0, 10, 30, 60, **THEN** the bands are hostile, cold,
  neutral, warm, friendly, close.
- **AC-NI-22** [Logic] Rule 14. **GIVEN** a lesson, **THEN** the person carries flag `taught` and a World Database record
  exists.
- **AC-NI-23** [Logic] Rule 16. **GIVEN** a person with no own line, a Haughty tone, band friendly, senior, **WHEN** the
  library has only (band) and generic lines for the verb, **THEN** the (band) line is used; a reload shows the same
  variant.
- **AC-NI-24** [Logic] Rule 17. **GIVEN** a sect-mate one rank above the player, **THEN** the line addresses the player
  as sư đệ or sư muội and the speaker as sư huynh or sư tỷ.
- **AC-NI-25** [Integration] Rule 18, Event Engine. **GIVEN** a fixed-cast person with an `on_talk` scene whose
  conditions hold, **WHEN** greeted, **THEN** the scene fires instead of the library line, and the greeting gain
  applies once.
- **AC-NI-26** [Config/Data] Rule 19. **GIVEN** the shipped line library, **THEN** every verb has a generic line for
  every result, and no reply needs an LLM.
- **AC-NI-27** [UI] UI Requirements. **GIVEN** a person card with every verb group, **THEN** a retained screenshot shows
  will / won't accept with breakdown, costs, time, and a greyed bond verb with its missing requirement.
- **AC-NI-28** [Playtest] Game Feel. Do players say people "sound different" and that refusals made sense? Is the
  gift fall-off felt as fair?
- **AC-NI-29** [Logic] Rule 9, Formulas D, Market `#20` F1 (Tier-1 `_exec_trade` haggle clamp & raw/ore exemption).
  **GIVEN** `InteractionService._exec_trade` with `haggle_prices` (`0.90` buy / `1.05` sell): (1) on Tier-1 finished
  goods, `P_buy_haggled >= P_buy_floor_universal` (`0.84×`) and `P_sell_haggled <= P_sell_ceil_universal` (`0.792×`),
  carry cargo capacity (`AC-TG-45`) is enforced, and `origin_market` is preserved; (2) on on-continent raw goods
  (`ctx.raw == true`) and `linh_thach_khoang` (`AC-TG-01b`), `haggle_prices` is strictly skipped (raw goods keep
  Formula G `1.10 / 0.90`; `linh_thach_khoang` stays fixed `9 / 7`).
- **AC-NI-30** [Integration] Rule 9, Formulas D, Market `#20` Rule 10 Ch. 2B / F7 / `BarterWindow`. **GIVEN** Tier-2
  Direct NPC Barter in Z6 `BarterWindow` (`0.62` width, async `BackgroundCall` Stage-2 mirror appraisal): (1) unequipped
  non-unique Tier-2 surplus opens at `warm` (`att >= 10`), named/unique unequipped pieces open at `friendly`
  (`att >= 30`), and equipped NPC gear is never offered (Rule 9); (2) `V_npc(item)` caps at `1.15× V_appraised`
  (`0.79×` for permanent `max_uses > 0` pills; `0.55×` for `shelf_origin`/`market_bought`; `0.80×` for
  `auction_bought_s` `< 4` seasons), NPC surplus Ask is `1.25× V_appraised`, and NPC-to-player spirit-stone boot caps at
  `min(cash_max, floor(0.30 × V_npc_received))` (`0`-cash NPC still barters item-for-item); (3) `bound: true`,
  `reserved: true`, `consigned: true`, equipped, planted, spent *Phù Bảo*, and living beasts/colonies are refused
  atomically (unbound Natal `c.natal_item_id` requires `Confirm in place`); and (4) mutating Trade/Barter commits
  during `event_waiting` hit `_guard(true)` / `_guard_mutating()` and refuse with `{ok: false, reason: "event_waiting"}`.
- **AC-NI-31** [Logic] Rule 9, Market `#20` OQ #2c (`Ask for teaching` manual anti-flip). **GIVEN** an accepted `Ask for
  teaching` lesson granting a technique manual copy, **THEN** the created manual copy is stamped `bound: true` and is
  refused by Market stalls, Pavilion Pawn, Direct NPC Barter, Auctions, and `Give a gift`.
- **AC-NI-32** [Logic] Rule 21 (`DialogueVoice` world & bond reactivity, *2026-12-05 — Acts I–VI Living World Backfill + Task 8 Hardening*).
  **GIVEN** active `EventStore` `"world"` flags and player `Ties` (`dao_lu`, `friend`, `ket_nghia`, `rival`) with a canonical
  cast member, **WHEN** `DialogueVoice.pick_world_reaction` / `pick_bond_reaction` / `pick_line` runs across both `vi`
  (relational) and `en` (`vocative_en`) overlays, **THEN** matching lines from `world_flag_lines` (`136`, incl. `16`
  post-`dao_lu` couple-fame lines `wfl_121..136`), `bond_lines` (`66`,
  incl. `16/16` `timed_arrivals`), and bespoke `person_lines` (`90`: `100%` of `66` featured + `16` arrivals + `8` legends)
  resolve all `15` `supported_tokens` (incl. `{vocative}`, `{vocative_lead}`) with `0` leftover `{tokens}`, `0` `session.rng`
  draws, the speaker never triggers a `bond_lines` entry whose `target_cast_key` equals their own `cast_key` (self-gossip guard),
  and `world_flag_lines` entries carrying optional `exclude_cast_keys: Array[String]` never select a listed speaker (`_entry_excludes_speaker`,
  failing closed with a warning on malformed types and validated against known cast keys by `DialogueVoice.validate_exclude_cast_keys()`
  inside `InteractionValidator._validate_lines()`), preventing both spouses and named third-party NPCs from third-person self-gossip on `wfl_121..136`.
- **AC-NI-33** [Integration] Rule 22 (`InteractionService._pull_news_item` 8-season continental news & Step-4 regional rumours,
  *2026-12-05 — Acts I–VI Living World Backfill*). **GIVEN** an NPC in any of the `20/20` continental regions and a `scripted: true`
  WorldDB event aged `6` seasons (`<= 8`), **WHEN** the player uses `news`, **THEN** Step 3 propagates the continental
  headline (tracked in `shared_news_events`); once Steps 1–3 are exhausted, Step 4 delivers an unshared entry from
  `regional_rumours` (`80`, `4`/region across `20/20` regions, incl. `20` Act IV/V flag-gated entries), records its ID in
  `shared_regional_rumours`, reveals non-hidden `place_cid` to `MapKnowledge` without ever exposing `hidden: true` secret
  realms, and skips rumours linked to closed stories.
- **AC-NI-34** [Integration] Rule 22 (`AC-NI-08` preservation after Step-4 exhaustion, *2026-12-05 — Acts I–IV Living World Backfill*).
  **GIVEN** an NPC whose unknown places, clues, recent 4-season local / 8-season continental events, and eligible
  `shared_regional_rumours` are all exhausted, **WHEN** the player uses `news`, **THEN** `_exec_news` returns `nothing_new`
  and spends `0` per-season interaction count and `0` cooldown.

## Open Questions

| # | Question | Owner | Resolve by |
|---|---|---|---|
| 1 | Bond verbs (companion, disciple, sworn sibling, Dao companion): their effects and NPC-to-NPC bonds | NPC Relationships (#46) | #46 GDD |
| 2 | ~~Heirs and debts~~ **Answered 2026-11-20 by #46 rule 13:** loans are not ties; neither a dead lender's nor a dead borrower's loan passes to heirs. Debts of gratitude (ân tình) owed to the dead do pass to the heirs at half strength | #46 | — |
| 3 | Disguise and false identity (stealth): can the player hide who they are from a person or sect? | user | Later |
| 4 | Line library size: how many lines per verb, tones and bands before the first playable (the audit guessed 300–600)? | user + writer | Before content authoring |
| 5 | Small Dependencies rows naming #30 in Sects, Regional Economy & Trade, Combat, Power Rankings, Travel & Map, Công Pháp | — | Next consistency pass |
| 6 | All numbers marked *guess* (b_v, g_v, k_pr, k_tr, k_st, k_ch, gift_gain, greet_gain, ins_base, loan terms, k_th) | Balance Harness / playtest | First playable |
| 7 | Can NPCs ask the player things through the menu (a request card), or only through events (rule 20)? | user | Before content authoring |
