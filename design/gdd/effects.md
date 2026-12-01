# Effects System (Hiệu Ứng)

> **Status**: Revised 2026-11-09 for the Combat economy revision (#44), part 3: element stacks (rule 9a, Formulas D), Burn and Poison become Fire's and Wood's debuffs, Frostbite and Shock retire, no tick or burn caps, overflow readable (decisions in `design/research/economy-revision-44-decisions.md`). Earlier: designed 2026-11-08; `/design-review` 2026-11-08 overnight (lean, passes 1–4): NEEDS REVISION; revised 2026-11-08 with the user's answers; daytime re-review 2026-11-08 (lean, three passes): NEEDS REVISION, see `reviews/effects-review-log.md`; revised the same day with the user's answers to all 24 items (more reads and actions; the qi-tick path; last acts resolve requesting side first and win only on overkill). Second re-review 2026-11-08b: NEEDS REVISION; its fixes and the user's answers applied the same day (`reviews/rereview-2026-11-08b/effects.md`)
> **Author**: user + agents
> **Last Updated**: 2026-12-01 (re-review fixes after 2026-12-01 NEEDS REVISION: Option B ruling #7 within-pulse grouping and mid-pulse cleanse, Option A identity tuple & 4 debuff exclusion guards, Scatter Gale stack cleanse, AC-EF-16/29/69/70, AC-EF-89–90, Formulas A/C/D, Dependencies & LLM GM parked sync). Earlier: 2026-11-25..12-01 (world-depth duel readings, no environment, no caps, Option B+A amendments; see Amended lines below). Earlier: 2026-11-13 (35 Effects from the named-item catalogue added to Starter Effects, approved as drafted by the user: Scaling 4, Trigger 12, Conversion 1, Rule change 5, Enablers 13; source `design/research/effects-from-items-draft.md`). Earlier: 2026-11-11 (W5 and B5: the ward and body layers' fifth layer is an Effect payload only, like L5; Combat Defence & Healing Formulas A0). Earlier: 2026-11-10 (re-review fixes: tick-cap text, Shock AC, stack lint horizon and rounding, cleansing ward owner, Spiritual Roots dependency). Earlier: 2026-11-09 (#44 part 3). Earlier: 2026-11-08 (second re-review 2026-11-08b applied; see `reviews/rereview-2026-11-08b/effects.md`)
> **Last Verified**: 2026-11-10 (confirming re-review)
> **Implements Pillar**: Your Dao, Your Name (1); Power Is Built, Not Given (3); Every Number Is Bounded and Visible (2)
> **Amended 2026-11-25** (user rulings, world-depth pass: `design/world/depth/DECISIONS-2026-11-25.md` groups 1, 6, 8, 9 and 11; proposals `design/world/depth/builds/duel-readings.md` and `builds/engine-wishes.md`): **duel-reading vocabulary, no environment, no caps inside pieces.** Effects read the duel readings through fixed keys (`allies`, `alone`, `foe_moved`, `still`, `moving`, `displaced`, `planted`, `rooted`, `pinned`, `at_range`, `broken`, `wounded`; rule 17, Status Catalogue), never terrain, weather, place, time of day or season (rule 18), and a piece that would run away gets a close or a decay instead of a cap (rule 19). The Effects authored in `design/world/depth/builds/authored/` exist as unpriced proposals (Authored Effects). Group 11: R34's "home ground" hook now reads the side's own laid arrays; the `own_abode` and `vein` place bonuses are gone (Combat rules 12, 26).
> **Amended 2026-11-26** (user, `design/world/depth/DECISIONS-2026-11-26.md`): **no spatial fight; one side against one side.** The reading keys are now `foe_pressed`, `since_act`, `composed`, `composed_time`, `pressing`, `broken`, `wounded`, `field_up` and `diagram_laid` (rule 17). Displace, Root, Pin, Spread and Lay a field Piece are removed from rule 6, the duel statuses (Displaced, Rooted, Pinned) and the Planted immunity are gone, and field Pieces become plain self-counter charges with their own timers (rule 8). `allies` and `alone` are postponed with fights of several fighters (Combat rule 25).
> **Amended 2026-12-01** (user, Option B and Option A; `production/drafts/dot-one-tick-per-source-amendment.md` section 7, answers 1-11 accepted): **Burn and Poison tick once per applier and element a pulse** on that applier's summed live batches; ticks read the applier's values at the tick; identical grants may be stored as one batch where nothing can tell them apart (rule 9a); Embers Feed the Hearth is once a pulse, 0.8 %; new AC-EF-88–90. Needs a `/design-review` re-review.
> **Scope**: Every build piece with a rule in it: conditions, scaling, triggers, conditional conversion, overflow, rule changes, keystones and enablers. An Effect usually grants Modifier System modifiers (`design/gdd/modifiers.md`) as its payload (user decision 2026-11-07). Plain numbers on a stat are Modifiers, not Effects; so is a plain conversion share (`convert_pct`, user decision 2026-11-08).
> **Reference only**: Part 2 of `design/quick-specs/modifier-inventory.md` (361 effect candidates, mostly from the overnight run). This GDD is designed from scratch and adopts only what passes its rules.

## Summary

The Effects System holds every build piece with a rule in it: conditions, scaling, triggers, conversion, rule
changes, statuses, keystones and enablers. Each Effect is hand-designed as one plain sentence, usually granting
Modifier System modifiers as its payload, and works only through the engine's listed reads and actions under
Combat's limits. Effects give builds their identity and stay unpriced until the end-of-project balance pass.

> **Quick reference** — Layer: `Feature` · Priority: `MVP` · Key deps: `Modifier System, Combat, Combat Defence & Healing, Combat Damage Types`

## Overview

An **Effect** is any build piece with a rule in it. "+12 % sword damage while your linh lực is above
half", "when you crit, your other arts' timers shorten by 0.5 s", "your basic attack carries your root's
element", "once a fight, a killing blow leaves you at 1 health": each is an Effect. Most Effects grant
plain modifiers from the Modifier System as their payload; some change a rule outright. Keystones (strong
rules that close something off) and enablers (the piece a build is built on) are Effects too, and so are
statuses, the burns, poisons and curses placed on a target.

Every Effect is hand-designed (user decision 2026-11-07): it has its own one-sentence rule, its own limits
and, for keystones and enablers, what it closes. There is no composing grammar and no price yet. Effects
are balanced once the game is finished. What this system fixes is the shape every Effect must take: the
record, what an Effect may read and do, the limits the engine enforces on all of them, and the rules for the
hard cases, such as costs that outlive the fight, what happens at Down, counted chance and statuses with
no end.

Effects are where builds get their identity (Pillar 1). Modifiers make a build bigger; Effects make it
different.

## Detailed Design

### Core Rules

> `game-designer` and `systems-designer` not consulted for this section — Lean mode. Review manually before production.

**What an Effect is**

1. **An Effect is a hand-designed rule piece** (user decision 2026-11-07). Each one is authored on its own, with
   no shared grammar. Every Effect record nonetheless states the same fields, so the engine, the Breakdown and
   NPC Builds can handle it:

   | Field | Meaning |
   |---|---|
   | `id`, name | English name with Hán-Việt, e.g. Flowing Water (Lưu Thủy) |
   | `kind` | One of the kinds in rule 2. Descriptive, for designers and filters |
   | `rule` | One plain sentence the player reads. It is the specification |
   | `reads` | What it looks at, from the readable list (rule 5), each with its read time: compile, instant start or live (events need none) |
   | `payload` | Catalogue modifiers (Modifier System) and/or actions (rule 6) |
   | `limits` | How often and how much: per pulse, per fight, cooldown, a threshold its payoff empties, a decay (amended 2026-11-25: no cap inside the piece, rule 19) |
   | `closes` | Keystones and enablers only: what it forbids or costs |
   | `domain`, `tags` | Classification tags from the shared vocabulary (Modifier System rule 9), plus its kind |
   | `hosts` | Which sources may carry it (rule 13). `affix` (a rolled affix) is a host value; enablers may never list it |
   | `host_dao` | Way Effects only: the Daos whose graphs hold it. One Dao for a capstone or a `major`; a `minor` from the shared pool may list several (dao.md rule 3, user decision 2026-11-10) |
   | `npc` | `true` if NPC Builds may use it (rule 15) |
   | `tier` | `minor`, `major`, `keystone` or `enabler` (rule 4): a rough size set by eye, so hosts can bound how much a build holds |
   | `price` | `unpriced` until the end-of-game balance pass (user decision 2026-11-07) |

2. **Kinds describe an Effect; they do not build it.**

   | Kind | It… | Example |
   |---|---|---|
   | Conditional | grants its payload while something holds | +12 % sword damage while linh lực is above 50 % |
   | Scaling | grows with a count; a count that could run away carries a close or a decay, not a cap (amended 2026-11-25, rule 19) | +2 % damage per empty art slot |
   | Trigger | does something when an event happens | on a crit, your other arts' timers shorten by 0.5 s |
   | Conversion | changes a part's damage type or tags, or counts one quantity as another, with a condition or a rule; a plain share converted is the `convert_pct` modifier | while your formation is prepared, half your formation power counts as ward strength |
   | Overflow | uses what a cap clipped | tick damage the cap clips burns the target's linh lực |
   | Rule change | changes a rule outright | your basic attack carries your root's element |
   | Status | is placed on a target: a tick or a curse | Burn, Poison, Weaken (rule 9) |
   | Keystone | a strong rule paid for by what it closes | no ward ever; +large body shield |
   | Enabler | opens a channel, rule or resource and closes something | arts may be paid in spirit stones; linh lực pays for nothing |

3. **Modifier or Effect.** If a piece is a plain number on one stat, optionally narrowed by tags, it is a
   modifier (Modifier System), never an Effect. Anything with a condition, a count, an event or a rule is an
   Effect. An unconditional "+X" inside an Effect must use a stat from the Modifier System's Stat List, with an
   operation that stat allows. While Effects are unpriced (rule 4) its value is the designer's, not a
   catalogue grade; the balance pass prices it with the rest of the Effect.

4. **Effects are unpriced for now, but every Effect has a tier** (user decisions 2026-11-07 and 2026-11-08). An
   Effect carries `price: unpriced`: no W value, no price check, no budget. Its value depends too much on the
   build around it for one price to be right. Instead every Effect carries a **tier**, a rough size a designer
   sets by eye:

   | Tier | Meaning | Typical host slot |
   |---|---|---|
   | `minor` | A small edge that helps a build it fits | a Way node, a technique's lesser art, an item affix line on a named item |
   | `major` | Changes how a build plays or what it is good at | a Way notable at a facet's far end, a technique's main art, a named artifact |
   | `keystone` | A strong rule paid for by what it closes (rule 14) | a tree keystone, a Way capstone |
   | `enabler` | The piece a build is built on, opening and closing something (rule 14) | a named artifact, a technique, a Way capstone |

   Each host GDD says how many Effects of each tier its slots hold, so the total power a build carries stays
   bounded without valuing anything exactly. Engine limits (rule 7) still apply, because they keep fights finite
   and readable. The end-of-project balance pass measures Effects with the harness (Open Questions 1).

**What an Effect may read and do**

5. **Readable quantities.** An Effect may read only what the engine exposes. Today's list is drawn from the
   inventory's conditions:
   - **in a fight:** own and enemy health and linh lực (as shares); shields and their state; fight time;
     pulses; events this fight (hits, crits, evades, kills, firings, statuses applied); slots and loadout;
     the hit's damage type, element and tags; the realm gap; preparation and the request's allowed ground tags
     (amended 2026-11-25: never a place-derived tag, rule 18); foreseen or blind; the duel readings (rule 17,
     2026-11-25);
   - **from the sheet, read at compile:** owned stats; attributes (thiên phú); heart demon (tâm ma) and
     toxicity (đan độc); craft levels; root purity; lifespan and age; free thần thức (thần thức minus what
     artifacts bind); carried spirit stones; the strongest companion's power share;
   - **added with the starter catalogue** (user decision 2026-11-07): health restored to the side this fight; the
     number of distinct statuses of the side's own on the target; the event "a shield breaks";
   - **added with the review** (user decision 2026-11-08): **a named cap's clipped amount** (an event, one per
     named cap: `cooldown_min`, a layer cap and the others an Effect names; the regeneration and tick caps are gone
     with #44);
     **ward payments made against your hits** (an event: the linh lực the enemy's wards pay when your hit
     meets them); **a status's stack count on the target** (live);
   - **added with the Combat economy revision** (#44, 2026-11-09): **element stack counts** on either side, by
     element and by buff or debuff (live); **overflow**, the linh lực regeneration and gain lost to a full pool
     (an event each pulse it happens; it replaces "regeneration clip"); **the share of linh lực remaining** is
     already readable as own linh lực;
   - **added with the re-review** (user decision 2026-11-08, re-review EF 1): sheet reads at compile: **your main
     root's element**, **your formation's level**, **your cultivation base and stage**, **an art's authored
     record** (cooldown, cost, parts); events: **the Down step** (step 1 and step 2), **a failed brew**, **a death in
     an event**; and, live, **the chance about to be rolled** (read at each would-be roll, for counted chance);
   - **added with the shared-rules decisions** (user decisions 2026-11-11; Đạo shared rules R12, R13, R20 and
     build-run suggestions 2 and 5). **Every Effect that reads one of these carries its own bound in its record**
     (amended 2026-11-25: a rate limit, a threshold its payoff empties, a decay or a close, never a cap; rule 19).
     - events: **a heal restored** (the amount, after Withering and other healing changes); **a hit fully stopped
       by wards** (no part reached health or the body shield); **your stacks or curse were cleansed** (the count,
       or the curse and the time it had left); **a soul hit took linh lực** (the amount); **a tick's prevented
       points** (the share of the tick resistance stopped);
     - live: **arts you fired this instant**; **the enemy's firings this fight** (they count in "firings this
       fight"); **pool shortfall** (what a cost or bill could not take from an empty pool); **the extra art cost
       your Ice stacks added**; **health overflow** (healing lost to a full pool, per pulse); **the heart demon and
       thần thức pools** (Combat rule 11, R12);
     - at compile: **each layer's total before its cap**; **the pieces you control** (count and roles: artifacts,
       companions, wards); **the target is
       a boss**; a part's **conversion history** (its earlier types are a
       scope and a readable);
     - **life readables** (Character Stats' "life readables" section, read at compile): kill count, win streak and
       higher-realm knockouts this life; World Database grudges, oaths, kindness and debts; merit, incense and
       renown; Blood Purity, Dao Heart, Calamity Marks, Soul charges, Tipsiness; the foe's tags `demonic`, `ghost`
       and `undead`; world time and season (amended 2026-11-25: world time and season may feed life Effects only,
       never a fight payload, rule 18).

   - **added with the world-depth pass** (2026-11-26; `design/world/depth/builds/engine-wishes.md` §2). Every
     Effect that reads one carries its own bound (rule 19).
     - events: **a pill burned** (`pill_burned {element, grade, failed}`); **linh lực drained** (`qi_drained
       {amount}`, the points moved from the foe to you); **healed** (`healed {source}`, a heal received, a leech by
       your own hit counting as a source; the heal-restored event also reports **`overflow`**, the share lost to full
       health); **an element batch ran out** (`batch_expired {element, stacks}`); **a ward absorbed a hit**
       (`ward_absorbed {amount}`, for each hit a ward or a ward share stops or loses to, beside "a shield breaks");
       **an escape failed** (`escape_failed`); **a soul art reached you** (`soul_taken {amount, art_id, tags}`, raised
       on the side a soul art lands on, the attacker's side keeping *soul hit*, and also when a reflect stops it; new
       2026-11-26, world-depth Băng Tâm Các); **a decoy took a hit** (`decoy_struck {kind, art_id}`, raised on the
       decoy's owner when one of its decoys absorbs a hit at the avoid step; the striker is the foe; new 2026-11-26,
       world-depth Băng Tâm Các); **healing overflowed** (`heal_overflow {amount, share, source?}`, raised whenever
       healing exceeds the target's missing health — both partial overshoots and full-health or `heal_cap` heals —
       carrying the lost health `amount` and `share` of maximum health, while `heal_restored` stays strictly gated on
       health actually increasing; new 2026-11-27, world-depth Stage 6 `b01`, `thuy_vi`);
     - live: **lost in the last N s**, your health and linh lực lost over the last N seconds and the foe's buffs and
       wards gained over them (`own.lost_last.<pool>.<seconds>`, a per-side record of each pulse's losses and gains);
     - on a self-counter: **the hour a Piece was laid**, the pulse each batch was laid (`laid_at`), read as its 5 s
       hour of the fight.
     - live: **your stance ward** (rule 6, Grow a ward), its size now and its highest this fight, as shares of your
       maximum health (`own.ward_share`, `own.ward_peak`), and its size as a share of that peak (`own.ward_of_peak`, 0
       with no peak; new 2026-11-26, world-depth Băng Tâm Các).

     "A time window starting" is not an event (R20): an Effect uses a pulse check or a time conditional instead. **A
     batch expiring is an event since 2026-11-26** (`batch_expired`; the Starter Effect Wildfire's "batch end" reads
     it; it was not an event before).
   - **in life:** the season, the place, the sect, and the World DB facts the Event Engine exposes (life Effects
     only; rule 18 keeps them out of fights).

   **Clarifications** (build-run suggestion 5, 2026-11-11): linh lực shares are read against the **usable**
   maximum, as start shares already are; an **empty art slot** holds no art, talisman, escape art or ward;
   **overflow is read whole**, so every Effect that reads the overflow event reads the whole amount, never a split.

   An Effect that needs something not on the list asks for an engine addition first; the list is extended in
   this GDD. Each read says *when* it is read: at compile (fixed for the fight), at the start of each instant
   (Combat rule 10's guard time), or live. Events need no read time: they are read when they happen. Sheet
   reads are always compile, except the chance about to be rolled, and a conditional's condition is always instant
   start (rule 8).

6. **Actions.** Besides granting modifiers, an Effect may use only the engine's actions:

   | Action | Owner |
   |---|---|
   | Free hit | Combat Formulas G (`c_trig`, trigger budget) |
   | Apply or cleanse a status | this GDD (rule 9); Combat Formulas F |
   | Restore health, linh lực or a body shield | Combat Defence & Healing rules 16–19. Restores of health and body shields count as healing; a linh lực restore does not, and is clipped at the usable maximum (Combat Defence & Healing rule 10; re-review EF 20) |
   | Refund an art's cost, up to that cost | Combat rule 9 |
   | Waive an art's cost: the art fires without the cost in the pool, and nothing is paid (re-review EF 6) | Combat rule 9 |
   | Burn linh lực: take linh lực off the target, with no cap (`qi_burn_cap` removed, user decision 2026-11-09, #44) | this GDD; Combat Formulas F |
   | Grant element stacks: a number of buff stacks of an element to its owner, or debuff stacks to the target, for a duration or for the fight (rule 9a) | this GDD |
   | Cleanse element stacks: a number of debuff stacks, oldest first; a share of every debuff batch; or every debuff stack of one element (rule 9a) | this GDD |
   | Enforce a closing rule at compile: the `closes` of a keystone or enabler, applied for the whole fight (or, for a life Effect, while it holds). It may forbid (a ward, a slot kind, a companion, regeneration), set Combat Defence & Healing's `cannot_slot_wards` and `no_default_ward` flags, lower an owner's cap (Called Blow's crit cap), scale a named cost or pool (Formation Within a Formation's upkeep, Glass Meridians' body shields), or set a shared floor (Blood Casting with Withering) (re-review EF 2; 2026-11-08b EF-02) | the rule's owner |
   | Convert a share of a hit, under a condition (a plain share is `convert_pct`; none in the starter set yet). The target may be `least_resisted`, chosen when the hit lands; it still uses one of the two conversions, and only capstones and majors may use it (R10, 2026-11-11) | Combat Damage Types rule 6 |
   | Reserve linh lực | Combat Defence & Healing rule 10 |
   | Raise or lower a ward, or change its payload while a condition holds | Combat Defence & Healing rules 5–9 |
   | Move a timer: shorten your own, or delay the enemy's. Delays are bounded (R1, 2026-11-11): each further delay on the same target within `delay_falloff_window` (3 s) moves half the seconds of the one before, and the target's `timer_resist_pct` shortens every delay. The fight log shows each delay | Combat rule 13. An art's next firing is never sooner than `cooldown_min` after its last |
   | Pay an art's cost in health (not damage, so nothing reduces it; it can put the side Down, and the Down step, refusals included, then runs as usual) | this GDD; it is neither damage nor healing |
   | Pay art and ward costs from carried spirit stones, reported after the fight | this GDD; rule 10 |
   | Report a life cost (rule 10) | this GDD; the caller applies it |
   | Add a tag to an art or its hits, for modifier scopes only (never defence) | Combat rule 6; Modifier System rule 8 |
   | Add a slot of a named kind (an art slot that takes only one kind of piece): talisman, artifact_active, escape, pill or feint, through the key `free_slots[kind]`. No total cap; each source's own cost is the limit (R4, 2026-11-11) | Combat Formulas A2 |
   | Skip a roll (evade, crit or a status chance): the roll is not drawn and its result is fixed | Combat rule 15; Combat Formulas C, I |
   | Multiply a sheet share by a fixed factor, read at compile and clipped by its owner's cap (if any; `c_comp_cap` retired in `spirit-beasts.md` F3/F5) | the share's owner |
   | Fire an art as a last act, at Down step 2 | rule 11; Combat rule 9 |
   | Raise a host's cap by a fixed amount (a formation's maximum level, a stack cap) | the cap's owner |
   | Change a life output (what a brew, a refinement or an event yields, including an event's outcome such as surviving a death) on the seeded life stream | the output's owner (Alchemy, Artifact Refining [`artifact-refining.md`, life-output refining Effects host boundary], Event Engine) |
   | Refuse Down, at Down step 1, within the side's refusal budget (R5, 2026-11-11) | rule 11 |
| Strip buff stacks: `strip_buff(n, element)` removes n of the foe's buff stacks of one element (by default its largest pile), oldest batch first, at most once per pulse per source. The **steal** variant grants the removed stacks to the owner as a new batch with the time they had left (R16, 2026-11-11) | this GDD, rule 9a |
| Consume stacks: `consume(element, side, n)` removes up to n stacks of an element from a side, oldest batch first, and passes the count to the same Effect's payload; one Breakdown line (R19, 2026-11-11) | this GDD, rule 9a |
| Skip ward shields with a share of a hit: `bypass_share` on a part. That share skips ward shields only and still meets resistance, block and the body shield; shares from all sources add, capped at 50 % per hit (R2, 2026-11-11) | Combat Defence & Healing |
| Widen what a shield stops: add damage types or ticks to a shield's `stops` list, at a share. Answers to the counters are capped at 50 % of Chaos and 30 % of Soul, and each source closes something real; base shields never stop ticks (R3, 2026-11-11) | Combat Defence & Healing |
| Add a Soul part to a non-soul art, at most 30 % of its damage. That part meets only soul defence and shares the soul lockout; converting to Soul stays forbidden (R11, 2026-11-11) | Combat (soul rules) |
| Avoid a hit: a decoy absorbs a whole hit, an untargetable window drops hits, or a companion takes a share, at the avoid step before evade, within the side's per-pulse avoid budget (`avoid_budget`, start 2). Ticks are never avoided (R6, 2026-11-11). An Effect grants decoys with `decoy {n}`; each absorbs one whole hit and raises *a decoy took a hit* (2026-11-26) | Combat Defence & Healing (defence path) |
| Turn healing into damage: while the target carries Withering, healing it would receive is dealt to it as damage instead (Crossing the Line, R12, 2026-11-11) | Combat Defence & Healing rule 19 |
| Pay a cost from the heart demon or thần thức pool (R12, 2026-11-11) | Combat rule 11 (the pools) |
| Lay carried ground: at fight start, at foreseen 100 %, ambush 70 %, blind 50 % strength; the Domain is the one carried ground that unfolds mid-fight (R9, 2026-11-11) | Combat rule 12 |
| Write a layer total (clip or raise): capstones only, one per Way, logged; reading layer totals stays free (R15d, 2026-11-11) | Combat (layers) |
| Cull: set the target Down at the defeat check when its health is at or below a threshold (`cull_threshold`, start 8 %); capstones only, and Sát Đạo is the only source (R15c, 2026-11-11) | rule 11 |
   | Count a chance on a meter instead of rolling it (keystones only) | rule 12, Formulas A |
   | *Removed 2026-11-26 (no spatial fight, Combat rule 25):* Displace, Root and Pin, Spread, and Lay a field Piece. A knock-back is written as Move a timer on the foe's soonest art; a laid object is a charge of a self-counter (rule 8) | Combat rule 25 |
   | **Hold damage** (new 2026-11-26, world-depth `a-file-of-one`; **deferred 2026-11-26**, user: its only consumer is parked with the Geese Stance, so it is not built until fights of several fighters return): move a share of a hit you take into your side's held-damage pool. Each pulse the pool lands `pool ÷ pulses left` on you as damage that skips wards; a heal pays the pool off first, then restores health. The pool has no cap: the pulses close it (rule 19) | this GDD; Combat Defence & Healing |
   | **Delay immunity** (new 2026-11-26; the state flag `delay_immune`): while you hold it, Move a timer skips you (world-depth `the-ninth-verse`) | rule 6, Move a timer |
   | **Turn a tick into healing** (new 2026-11-26; `convert_tick_to_heal {share}`): a tick you take that matches the Effect's status tag heals you for that share of it instead of hurting. The mirror of Crossing the Line (R12; world-depth `bitter-medicine`) | Combat Defence & Healing rule 19 |
   | **Stop a side's clock** (new 2026-11-26; `stop_clock {side, seconds}`): for that time the side's art timers, basic attack, companions and stack countdowns do not advance, while the other side's do. `timer_resist_pct` shortens the stop, and it never breaks `cooldown_min`. Sleep uses it (world-depth `the-world-before`, `asleep`) | Combat rule 13 (the timeline) |
   | **Upkeep on a self-counter** (new 2026-11-26; `upkeep {pool, per_stack}`): each pulse, every stack of a self-counter costs its owner the named amount from the named pool, and a stack left unpaid ends. This is the closing cost rule 19 relies on for standing charges (world-depth `laid-ward-on-the-next-stroke`) | rule 19; Combat rule 11 (the pools) |
   | **Grow a ward** (new 2026-11-26, world-depth Băng Tâm Các; `ward_grow {share, of, past_peak}`): raise your **stance ward**, a ward shield of your own (Combat Defence & Healing rule 6) that stops damage like any ward shield and costs nothing to keep up. If you hold none, it creates one. It grows by `share` of your maximum health (`of: "hp"`) or of its own peak (`of: "peak"`, a refill: it stops at the peak unless `past_peak`). It has no ceiling of its own: a release condition, an upkeep or the foe's damage closes it (rule 19). A foe breaking it raises *a shield breaks*. **Hold a ward** (`ward_fixed`, a mod for N s): while you hold it, the stance ward stops hits but loses nothing. **Release a ward** (`release_ward {dtype, more_per_stack, consume}`): end the stance ward and deal what it still holds to the foe as damage of that type, `more_per_stack` more for each stack the same action consumes (every stack of the named element, no cap); the hit meets the foe's defence | this GDD; Combat Defence & Healing rules 5–9 |
   | **Reflect a soul art** (new 2026-11-26, world-depth Băng Tâm Các; the mod `soul_reflect`, a count): while you hold a charge, the next soul art that would land on you does nothing to you, and its caster takes Cold damage equal to the health it would have taken from you; the hit meets the caster's defence. Each reflected art spends one charge. A soul art the soul lockout or `rho_min` already stops is not reflected and spends nothing. The mirror of Returning Wave's first-hit reflect (`reflect_first`), for soul arts only | this GDD; Combat (soul rules) |
   | **Burn a pill** (new 2026-11-26; `burn_pill`): spend a prepared pill from the pill slot. Its element and grade become the payload, and in a fight a pill can fail (`failed`), drawn on the fight's seeded stream (world-depth `pill-smoke`) | this GDD; Alchemy (the pill) |
   | **Hold curses fast** (new 2026-11-27, world-depth Stage 6 `b01`, `thien_xu`; the mod `curse_fast`, 1 or more): while it holds, any curse status you lay cannot be removed by the target's cleanses (`cleanse {status}` or `cleanse {curses}`); it ends only on time. Mirrors `talisman_fast` for curse statuses | this GDD (rule 9) |

   The list is closed (user decision 2026-11-08). A new action is an engine addition, added here before any
   Effect uses it. An Effect never changes the foe's stats directly: it applies a status, or gives its owner a
   modifier such as "your hits ignore 15 block" (R21, 2026-11-11).

7. **Engine limits apply to every Effect.**
   - **Triggers:** Combat rule 9 and Formulas G: a fixed resolution order, chain depth 2, at most 6 firings per
     side between pulses, and trigger damage inside Formulas G's trigger budget (floor included; Combat owns
     the numbers). A trigger never fires itself twice in one chain.
   - **Caps** stay with their owners: layer caps, crit, evade and resistance caps, the
     reservation cap (the heal and tick caps were removed by #44). An Effect's modifiers are clipped like any others.
   - **Determinism:** every chance uses the fight's seeded stream (Combat rule 15). A chance of 0 or 1 draws
     nothing; for a status that is its apply chance after status resistance, so a guaranteed status against
     any status resistance takes a draw (Combat Formulas F, user decision 2026-11-10).
   - **Readability:** every Effect that applies, fires or is clipped writes a Breakdown line with its name and
     what it did (Combat rule 16).
   - **Ties go to slot order** (re-review EF 11): when an Effect picks "the longest cooldown", "the least time left"
     or "the next ready art" and two arts tie, the one in the earlier slot is picked.

8. **When an Effect applies.**
   - A **conditional** Effect's condition is read at the start of each instant, as Combat reads guards; its
     payload applies for that whole instant.
   - A **scaling** Effect's count is read when its `reads` says (compile, instant start or live), and its bound
     (rule 19: a decay, a close, or a threshold its payoff spends; pre-2026-11-25 records retain their existing caps,
     Open Question 12) is part of its record.
   - A **trigger** resolves right after the event that set it off, in Combat rule 9's order.
   - **Life effects** (outside fights) resolve when the Event Engine or the season tick reaches them.
   - A **held** Effect (build-run suggestion 9, 2026-11-11) banks its payload when its trigger fires and spends it
     on the owner's **next event of a named kind** ("your next art", "your next basic attack"). The record caps what
     can be banked, and anything banked is lost at fight end. It writes one Breakdown line when banked and one when
     spent.
   - A **self-counter** (Đạo shared rule R7, 2026-11-11) is one generic record: `id`; the **event that adds** to it
     and how much; its **bound** (amended 2026-11-25: a decay, a close, or a threshold its payoff spends; no cap,
     rule 19); its **decay rule** (per pulse, by a share per second, on an event, or none); and the **Effects that
     read it** (its count is readable live). Every self-counter carries the tag `growing`, so counter-pieces can
     read the tag. Fury, Spin, Hunger, Seal Marks and Stars are self-counters. A side may run any number of them;
     each is bounded by its own decay or close.
     - **Charges with their own timers** (new 2026-11-25 as field Pieces; generalised 2026-11-26, no spatial fight):
       a self-counter's record may give each charge its **own timer** and its **own blows count**: a foe hit that
       lands wears one blow off, and the charge ends at 0 blows or when its timer runs out, whichever comes first.
       A laid stele, flag, bell or seal is written this way. It is a plain self-counter: no place, no ally count.

   **Preparation choices** (Đạo shared rule R8, 2026-11-11). A **preparation-choice record** holds its `id`, its
   effects, and the situations that allow it (foreseen, ambush, blind; Combat rule 12's table). Vows, decrees,
   sacrifices, incense and inscriptions are preparation choices. The choice is made before the fight, the Advisor
   can preset it, and each source that offers one gives one pick, with no total cap. In the fight the chosen effects
   work as compile-time Effects.

**Statuses**

9. **This system owns the status catalogue** (user decision 2026-11-07). A status is an Effect placed on a
   target by an art, a trigger, a talisman or a side's own laid or carried ground (amended 2026-11-25: never by the
   place, rule 18). Combat keeps the formulas and caps (Combat rules 7–8,
   Formulas F). Each status record states:
   - its **damage type** if it ticks (Combat Damage Types rule 1) or the rule it changes if it is a curse;
   - its **strength** (`c_tick` for a tick, or the curse's number), only where the status has a number: a lock or a
     block such as Sealed Meridian or Silence has none (re-review EF 4); its **duration** in pulses; and
     its **stacking**: refresh, stack to a cap, the stronger wins, or **none**, where a recast does nothing while it
     runs (re-review EF 12). A recast refreshes unless the record says otherwise;
   - its **cleanse tags**;
   - its **tags** (re-review EF 22, with Modifier System item 4): its status tag (`burn`, `qi_disruption` and the
     rest, the Modifier System's status family), its mode (`over_time` for a tick, `curse` for a curse), its damage
     type for a tick, and any effect tag (`poison`). Modifier scopes read these (Modifier System rule 8).

   **A status may have no duration** (user decision 2026-11-07; overnight decision 11) only if its caster pays a
   standing cost every pulse while it runs and a cleanse can clear it. It ends if the caster cannot pay.

9a. **Element stacks** (user decisions 2026-11-09, Combat economy revision #44). Each element has a **buff**, held
    by its owner, and a **debuff**, placed on a foe, counted in stacks:

    | Element | Buff, per stack | Debuff, per stack |
    |---|---|---|
    | Fire (Hỏa) | +1.2 % damage dealt: a factor on all of the side's direct damage, outside M; companion hits count (build-run suggestion 5, 2026-11-11) | **Burn**: Fire damage each pulse, `c_tick` 0.019 per stack (Status Catalogue) |
    | Water (Thủy) | +0.5 % maximum linh lực, +0.025 pp linh lực regeneration | — (Ice carries the pair's debuff) |
    | Earth (Thổ) | Physical damage taken **1.1 % dampened** (Modifier System rule 6a; no cap) | −1.2 pp accuracy |
    | Metal (Kim) | +1.2 % Physical damage dealt | +1.8 % Physical damage taken |
    | Wood (Mộc) | +0.1 pp health regeneration | **Poison**: Chaos damage each pulse, `c_tick` 0.019 per stack (Status Catalogue) |
    | Ice (Băng) | — (Water carries the pair's buff) | +3.9 % art cost (also an art-slot ward's cast cost, never a ward-slot payment, except drain bills under Băng Đạo's Absolute Zero; Combat Defence & Healing Edge Cases) |
    | Thunder (Lôi) | +0.7 pp accuracy, +0.35 pp crit chance | +1.2 pp crit chance and +5 % crit damage taken |
    | Wind (Phong) | +7.5 % art speed (meets `cooldown_min` after a few stacks; to become dampen-shaped) | −1.2 pp evade |
    | Darkness (Ám) | **Shadow Veil**: +0.85 pp evade (global `evade_cap` still applies) | **Shadow Erosion**: +3.4 % Chaos and Soul damage taken, and healing received **5 % dampened** (`÷ (1 + 0.05 × stacks)`, strictly positive in `(0, 1]`, never inverts to damage) |

    **Equal value** (user decision 2026-11-10): every element's buff is worth about the same, and every debuff about
    the same, against the typical foe; the numbers above were fitted to that (Formulas D). Matchups still differ on
    purpose: Earth resists Physical only, accuracy and evade stacks need a foe with evade, Ice hurts costly kits most,
    and Darkness favours Chaos/Soul kits and anti-sustain matchups.

    - **Two separate tracks.** A side may carry buff stacks, debuff stacks, both or neither. Chaos (Hỗn Độn) and Light
      (Quang) have no stacks; Void and Blood are archived (Spiritual Roots).
    - **Batches.** Each grant is a batch with its own timer: the source (an art record, an Effect, an item) says how
      many stacks and for how long, or "for the fight". Batches never refresh one another and never merge across
      differing grants; see **Identical grants** below (an Effect may make its owner's batches grow or decay, rule 16),
      and **a batch lasts at least 2 pulses** (build-run suggestion 4d, 2026-11-11). A side's count for an element is
      the sum of its live batches. Burn and Poison tick once a pulse per `(applier, element)` group, on the sum of that
      applier's live batches of the element (Combat rule 7, Formulas F; Option B, user decision 2026-12-01); a batch's
      timer, cleansing, marks and source tags stay its own. **Identical grants** (Option A, user decision 2026-12-01):
      when a new grant with `n > 0` matches the side's newest (last) batch (also `n > 0`) in the same track (buff or
      debuff) on every field except stack count — same element, source, expiry, length, stack power, and (for debuffs)
      mark and source tags (rule 9b, e.g. `talisman`) — its stacks are added to that last batch instead of appending a
      new one. This is storage only, done only where nothing in a fight can tell one batch of `n1 + n2` from two
      adjacent batches of `n1` and `n2`: buffs merge whenever that identity matches, while a debuff batch stays apart
      under four exclusion guards: (1) either batch has fractional stacks, (2) the target has a cleansing ward
      (`cleanse_share > 0`), (3) either side (source or target) listens to `batch_ended`, or (4) either side guards the
      element with Embers Never Die (`swap_buff`).
    - **Granted stacks never roll** (build-run suggestion 5, 2026-11-11): stacks an art or Effect grants directly
      always land, with no status chance; cleansing is the answer.
    - **No cap** on stacks (user decision). Global caps still hold: crit chance, the resistance cap, the evade cap.
      Curse caps do not apply to stacks, so Ice stacks raise art cost past Heavy Breath's +50 % and Darkness debuff
      stacks dampen healing received past Withering's −50 % without ever inverting a heal to damage.
    - **Which element.** A stack belongs to its source's element tag (Kim, Mộc, Thủy, Hỏa, Thổ, Băng, Lôi, Phong, Ám),
      never to the damage type, so a converted hit builds the stacks of the art's element.
    - **Purity powers stacks:** every stack's effect is multiplied by `(1 + stack_purity_factor × P)` (0.002), P the
      purity in that element of the **applier** for a debuff (fixed at compile for the fight; a batch moved to another
      side uses the mover's) and of the **holder** for a buff, uncapped (Ice's purity is Water's since 2026-11-19, and
      Darkness uses its own Convergence purity, Spiritual Roots rule 10); enemies, beasts and tribulations use
      `stack_purity` 0 (an NPC cultivator uses its root) unless their record sets one (Spiritual Roots rule 8a,
      Formulas H; review decision 2026-11-10).
    - **Debuff ticks are the applier's damage.** Burn and Poison deal one tick per `(applier, element)` group each
      pulse, on the summed stacks of that applier's live batches, at the applier's values at that pulse; the stack
      power is fixed for the fight (Combat Formulas F; user decision 2026-12-01, Option B), so the applier's damage
      increases count. **Within-pulse order (ruling #7):** at the start of the pulse's element-tick step, groups are
      formed from the side's current debuff list in order of each `(applier, element)` group's first batch; each
      group's `Σ n` is read live when its turn comes, so a cleanse raised by an earlier group's tick reduces a later
      group; any group at `0` stacks when its turn comes is skipped (no tick, no `tick_dealt` or `tick_taken` event, no
      log row); batches added mid-step do not tick until the next pulse.
    - **Cleansing is the answer to a pile** (user decision). A **cleansing ward** removes a share of every debuff
      batch on its side each pulse (`cleanse_share`, Formulas D). A cleanse art or Effect removes a number of debuff
      stacks, oldest first; rare ones remove every debuff stack of one element.
    - **Arts pay for the stacks they grant** in the art lint (Formulas D). Effects stay unpriced (rule 4).
    - **Enemies, beasts and tribulations** use the same rules; a tribulation may forbid cleansing in its own rules.
    - **Linh lực for every element** comes from keystones in each element's tree, not from stacks (user decision
      2026-11-09; Đạo Đồ content pass).

**The hard cases**

9b. **Source and companion tags** (new, 2026-11-26; world-depth Stage 4, `builds/engine-wishes.md` §3; user approval).
    - **A batch or mark remembers its source.** Every element-stack batch, status stack and mark keeps the tags of
      the art that laid it. A cleanse skips a batch or mark whose source carries `talisman` while its holder has an
      Effect that says so (world-depth `rainfast-ink`, `stars-on-the-foe`); without that Effect, talisman stacks
      cleanse as usual. Debuff batches with differing source tags never share storage under rule 9a's Identical grants
      (`talisman` is carried on the batch mark).
    - **Companions carry tags.** A companion record carries `tags` (for example `crane`, `bird`), and its hit events
      carry them, so an Effect can filter "a hit by a crane or bird companion" (world-depth `a-crane-for-the-rider`,
      `birds-pay-court-to-the-phoenix`, `birds-bring-the-fire`).

10. **Costs that outlive the fight are reported, never applied in the fight** (user decision 2026-11-07;
    overnight decision 4). An Effect may spend or raise heart demon, lifespan years, seasons, toxicity, spirit
    stones, root purity, cultivation base or stage (re-review EF 9). The values it reads are taken before the fight. The fight's result reports every
    such cost or gain, as it already reports vitality, and the caller applies it afterwards (Combat rule 14).
    Kills still add no heart demon unless an Effect says so.

11. **Down has one defined step** (user decision 2026-11-07; overnight decision 5). At the defeat check
    (Combat rule 10), after all of the instant's damage:
    1. **Refusals.** Each side's Effects that refuse Down (for example "once a fight, a killing blow leaves you
       at 1 health") are checked in that side's slot order, and the first unspent one saves it: health is set to
       1 and that Effect is Spent. **Refusal budget** (Đạo shared rule R5, 2026-11-11): a side may refuse Down
       **once per fight** from all its sources combined; a capstone that says "twice" raises the budget to 2, and
       nothing raises it higher. Once the budget is spent, no other refusal fires. At most one fires per Down. A side saved by one is not Down. A refusal is not healing: it works under `no_heal`
       (Combat Defence & Healing rule 19).
    2. **Last acts.** For a side still Down, its Effects that act at Down (a final art, a parting curse) resolve
       once, then the side is Down. Their damage enters a follow-up check. The side making the last act cannot
       refuse a second time; a side the last act puts Down runs this step as usual, refusal included.
    3. **Wounds that run on** (a ledger of deferred damage, a curse that outlives its caster) are not resolved
       in the fight. They are reported in the result, and the caller applies them (rule 10).

    **Last acts are not refusals** and have no limit (R5). **Cull** (R15c, 2026-11-11): a cull Effect checks its
    target at the defeat check; at or below `cull_threshold` of maximum health the target is Down, and this step runs
    as usual, so a refusal within the budget can still save it (at 1 health, where the next check can cull again).

    If both sides are saved, both are at 1 and the fight goes on. If both fall, Combat rule 10's overkill and
    draw rules decide as usual.

    **An extended last act** (new, 2026-11-26; world-depth `pine-wave-fifteenth-layer`; user approval). An Effect may
    give step 2 a window, `last_act_window {seconds}`: the Down side stays in the fight for that time, untargetable and
    inactive, and only the free hits its Effect names (banked waves) fire. If the foe goes Down within the window, the
    fight is a **draw** (Combat rule 10's draw: both left at 1 health, `wound: grave`), not a win on overkill. When the
    window ends the side is Down as usual. A refusal cannot fire during the window, and the window never extends.

    **Order and overkill** (user decision 2026-11-08, re-review EF 7): when both sides reach this step in one
    instant, the requesting side (the side that opened the fight, Combat rule 10) resolves first, each side's
    Effects and draws in its slot order. A Down side keeps its overkill for the follow-up check, so a last act that
    downs the enemy wins the fight only if the enemy's overkill share is larger than its own. A last act's damage
    counts toward its target's overkill for the instant (Combat Formulas C), whether or not the target is already
    Down (user decision 2026-11-08b, EF-05), so a last act can swing a double knockout. Equal shares within
    `overkill_epsilon` are a draw.

12. **Counted chance is a keystone rule** (user decision 2026-11-07; overnight decision 9). A keystone may turn
    one of its owner's chances (crit, evade, a status chance) into a **count**. **One exception** (new, 2026-11-26;
    world-depth `playing-past-the-break`, user approval): its meter is kept between fights as a life state, and its p
    reads khí vận; every other counted chance starts each fight at `counted_start` (Formulas A):
    - each time the chance would be rolled, its probability is added to a visible meter instead;
    - when the meter reaches 1, the event happens and 1 is taken off.

    No seeded draw is used, so a counted build is deterministic. Fortune does not shift counted chance. Only a
    keystone may grant it, and only one chance per keystone.

**Keystones, enablers and hosts**

13. **Who may carry Effects.** Hosts are set per Effect, from:
    - the Đạo Đồ (keystones; its 25 live capabilities are re-expressed in this catalogue: those with a
      real closing cost as keystones, the rest as rule changes or another kind, user decision 2026-11-07;
      re-review EF 8);
    - the Way (Đạo): notables and capstones in its graph (dao.md rule 3);
    - cultivation techniques and their arts;
    - items: named artifacts, treasures, talismans, pills;
    - formations and a side's own laid or carried ground (amended 2026-11-25: the place hosts nothing, rule 18);
    - spirit beasts;
    - progression edges and spiritual roots;
    - statuses (on the target).

    A keystone or enabler is exclusive with any keystone or enabler its host marks as rival (enablers added 2026-11-10 for Way capstones, dao.md review D-09). An enabler is a named piece (an
    artifact, a technique, a keystone or a Way capstone), never a rolled affix.

14. **Keystones and enablers state what they close.** Their `closes` field is part of the rule and shows in the
    tooltip: "You can never use a ward" is read by the player before "+large body shield". A keystone or enabler
    without a real closing cost is rejected in review. A cost in `closes` that is a plain number on a Stat List stat is
    granted as a payload modifier at compile, using that stat's allowed operation: Unyielding Breath `khi_huyet_pct`
    −15, Glass Meridians `khi_huyet_pct` −25, Heart Demon's Blade `qi_deviation_pct` +100. A close that is a report
    uses rule 10, and every other close uses the closing-rule action.

15. **NPCs and the LLM Game Master.** NPC Builds may use any Effect whose record marks it `npc: true`, under the
    same rules. The LLM Game Master (#29, **parked 2026-11-15**: the game plays completely without an LLM; rule
    retained as a dormant guard) never creates an Effect and, while Effects are unpriced, never grants one; it may
    grant modifiers only (Modifier System rule 16).

16. **Extended rules for named Effects** (Đạo shared rules R23–R37, 2026-11-11; decided by Claude on the user's
    instruction: "limitless scaling, avoid caps and limits"). Each is open to any Effect whose record uses it, at the
    tier stated, with no numeric cap beyond the record's own numbers and `closes`. Where a line elsewhere says the
    opposite, it points here.
    - **Split hits** (R23): an art may split its hit into N sub-hits at stated shares (the total may pass 100 %, and
      the art lint prices the total). Each sub-hit is a hit for Effects, wards, block, crit and on-hit sustain; the
      firing counts once for cooldowns, lockouts and the trigger budget.
    - **Defence on ticks and block twice** (R24): a share of the owner's block or evade may meet ticks; block may apply
      a second time to a part it already cut by more than half.
    - **Shields that hold** (R25, major or capstone): a shield floor (past 0 the shield keeps stopping a share), or a
      named type that does not wear the shield down.
    - **Damage outside the one path** (R26): store a share of dealt damage on the target as a status and release it
      straight to health (the path of Crossing the Line, Combat Defence & Healing rule 19); deal a share of a hit to
      every ward shield the target has up, besides the normal path; strike the owner's own side (it meets the owner's
      defence); make the foe's next art also hit the foe.
    - **Status rules bent** (R27): change a status's stacking (refresh to stack, one batch per damage type, a second
      standing copy with its own fee), remove a reapply lockout, give a status cleanse resistance or a cleanse lock.
      The 3 curse slots and the 1–5 pulse clamp still hold.
    - **Immunities and ignores** (R28, major or capstone): immunity to curses that name a tag or type; immunity to
      the foe's on-hit triggers; hits that ignore the defender's dampen; a per-hit limit on health lost.
      (The Planted exception of 2026-11-25 is removed with Displace, 2026-11-26.)
    - **States** (R29): self-states (forms, stances) that swap a modifier set, tags and an art's element tag; guards
      may read the state; a state may suppress named arts; a switch may turn the owner's conditional Effects off.
    - **Loadout changes** (R30): swap to a prepared second loadout (on a Down refusal); remove an own art for the rest
      of the fight; copy a foe's fired art into an empty slot (its record, the owner's stats, full cost); an art with
      two guards (both must hold); one seen art stored as a talisman.
    - **Many companions** (R31): Combat rule 19's companion is **one per source**, with no total cap, each on its own
      timer and power share; an Effect may replace a companion's power-share source.
    - **Soul lockout per art** (R32): a capstone may give each soul art its own lockout (that Way's cap shift, Dao
      rule 4); a clone's soul art runs on the clone's own lockout.
    - **Certain and instant escape** (R33): "skip a roll" (rule 6) covers the escape roll, and an Effect may set the
      escape channel to 0.
    - **Life and progression hooks** (R34): `dao_offer_size` +1 per source; free skill points as an output; a fight
      among your own laid arrays counts as foreseen (amended 2026-11-25, ruling group 11: was "home ground", read from the
      `own_abode` place bonus, which is removed; the arrays come as the side's preparation, Combat rule 12); an extra artifact slot (`artifact_slots`, Item Database rule 11) per source; the foe's profile counts
      (slotted arts by tag, healing arts) readable at compile.
    - **Batches that change size** (R35): an owner's batches may grow or decay by a stated amount each pulse, though
      rule 9a's batches otherwise never change size.
    - **Hoa's petal channel** (R36): petals are their own channel outside `trig_budget` (R18's one exception).
    - **Small hooks** (R37): convert unscoped bonuses to one scope; kind-locked slots keyed by a form tag (`free_slots[palm]`, rule 6, R4); snap a cooldown to the pulse; leech that reads
      ticks; a cost paid over a pulse; body cultivation counting as gear for L3; lower a foe's `growing`
      self-counter (a counter, not a stat, so R21 holds); a Soul tick that meets only soul defence; a carried ground
      that arrives mid-fight (its own tags only, never a place tag; amended 2026-11-25, rule 18).
    - **States for the readings** (new, 2026-11-25; renamed 2026-11-26): R29 states may carry the tags `field` (a
      Field), `composed` (a composed stance) and `pressing` (a pressing stance). A held stance, a state that
      suppresses your damaging arts, needs a written release condition (Combat rule 25). A state may not be both
      `composed` and `pressing`.

    Proposed stat keys (`Needs key` in the Đạo drafts) are accepted in principle and enter Character Stats rule 15
    and the Modifier Stat List when their Way is drawn.

**Duel readings, environment and caps (new, 2026-11-25)**

17. **The duel-reading vocabulary** (new, 2026-11-25; user rulings, DECISIONS group 9; **rewritten 2026-11-26**: no
    spatial fight, one side against one side). Combat rule 25 says what each reading means in a fight of one fighter
    plus companions against one foe, with no positions; this rule gives the keys an Effect's `reads` uses for them.
    They join rule 5's list. As a condition each is read at instant start (rule 8); as a count or a duration it is
    read live. Numbers are Combat Formulas L.

    | Key | Value | Read time | True when, or what it counts |
    |---|---|---|---|
    | `foe_pressed` | bool | instant start | The foe fired a damaging or movement art, or evaded one of your hits, within `act_window` (1 s) |
    | `since_act` | seconds, per side | live | Time since that side last fired a damaging or movement art or evaded |
    | `composed`, `composed_time` | bool; seconds | instant start; live | A composed stance is up, or `composed_after` (2 s) has passed since your last damaging or movement art or evade; `composed_time` is the seconds since Composed began |
    | `pressing` | bool | instant start | A pressing stance is up, or within `pressing_after` (1 s) of an evade or movement art; never while Composed |
    | `broken`, `wounded` | event once a fight; latched bool | event; instant start | The foe's (`broken`) or your own (`wounded`) health first falls to `broken_threshold` (25 %) or below; Combat rule 9's pool-crossing event, latched |
    | `field_up` | bool | instant start | An R29 state tagged `field` of yours is up |
    | `diagram_laid` | bool | compile | Your combat diagram is laid (Formations rule 9, read only) |

    - **Removed 2026-11-26** (no spatial fight): `displaced`, `planted`, `rooted`, `pinned`, `at_range` and
      `field_pieces`. **Postponed** (one side against one side): `allies` and `alone`. Renamed: `still` and
      `still_time` are `composed` and `composed_time`, `moving` is `pressing`, `foe_moved` is `foe_pressed`.
    - **Payload words.** A body payload (heal, ward, shield, linh lực, cleanse, damage taken, evade) lands on you.
      A strike payload (damage, art speed, fury stacks, a strike) that names your companions goes to each at
      `companion_share` (half), through the `[companion]` scope. "Ally", "allies", "every ally" and "every foe" are
      not used (Combat rule 25).
    - **Tags.** On R29 states: `field`, `composed`, `pressing` (rule 16). On arts: `movement` (a dash, a step, a
      flourish; the escape art counts). These join the Modifier System's rule 9 vocabulary.
    - **Not readable**, by rule 18: the place, terrain, biome, ground (other than your own laid or carried ground),
      weather, time of day or season.
18. **No environment conditions** (new, 2026-11-25; user rulings, DECISIONS groups 1 and 6). An Effect that applies
    in a fight never reads terrain, biome, ground, weather, place, time of day or season, in its condition, its
    count, its trigger or its payload. It reads the two fighters' own state and each side's own preparation (Combat
    rule 26). The user, 2026-11-25: **"this is stupid, remove conditions like this"**.
    - **Ground** in this GDD means a side's own laid or carried ground object only (a formation, a landscape scroll,
      the Domain), never the place the fight happens in.
    - Images of land, weather and the hour stay as lore and names.
    - **Life Effects** (rule 8, outside fights) may still read the season and the place (rule 5, "in life").
      Season-paced cultivation stays, since seasons are turns. Time-of-day cultivation rules become flavour, and
      place-gated cultivation gates are removed; the land-match cultivation speed carries those stories (group 6).
    - Review and the lint reject a fight Effect that reads one.
    - Vụ Ẩn's mist counter ("a foe's Wind art lifts its mist") is not an environment read: the mist is the side's
      own Field. It stays as an Effect wish (group 6) and needs the `mist` tag (Combat Open Question 29).
19. **No caps inside pieces** (new, 2026-11-25; user ruling, DECISIONS group 8, on the standing direction "scale without caps").
    An Effect, status row or self-counter authored from now on carries **no cap of its own** (no "to 30 %", no "to 5
    Debts", no "at most 3 wards", no "10 momentum").
    - Where a piece would run away, it gets **a closing cost or a decay** instead: a store that decays by a share
      each second, an upkeep per standing charge, a halving on a heavy blow, each mark on its own timer, or a
      payoff that spends the count.
    - These are not caps and stay: **thresholds** a payoff empties (five Lost, a cup of five); **rate limits** ("at
      most N a pulse", "once a second"); a bound on a drawback (a 20 % tiring).
    - **Engine limits** keep their owners (rule 7: trigger depth and budget, layer caps, crit and evade caps, the
      refusal budget, the 3 curse slots and the curse clamp).
    - Records written before this rule that carry internal caps (Starter Effects, Đạo Đồ Effects, original lineage
      counts) are not rewritten here; Open Question 12 lists them for the balance pass.
    - The applied removals are in `design/world/depth/builds/authored/WIRED.md`, "Group 8 rulings".

### Status Catalogue

> Drafted by `game-designer` 2026-11-07; inserted as drafted (user decision). Bounds are Combat Formulas F:
> `c_tick` 0.15–0.5 per stack, duration 2–6 pulses, stack cap 5, the lint `c_tick · duration ≤ 1.2 · c_art`,
> at most 3 curses of at most 5 pulses. Since #44 (2026-11-09) ticks have no cap per tick or per pulse, and Burn and
> Poison are element debuffs, **exempt** from the `c_tick` range, the stack cap and the duration lint above (Formulas D's charge prices them instead; rule 9a): batches with no stack cap, `c_tick` 0.019 per stack, priced by Formulas D.

**Ticks**

| Status | Damage type | Strength | Duration | Stacking | Cleanse tags | Tags | Rule |
|---|---|---|---|---|---|---|---|
| Burn (Thiêu Đốt) — **Fire's debuff** | Fire | c_tick 0.019 per stack | per batch, set by its source | Element stack batches (rule 9a): no cap; identical grants may share storage; one tick per applier a pulse | fire, cleanse | burn, over_time, fire | Burns each pulse and wears down body shields (Fire does not pass them). Was a single status with c_tick 0.35 where the stronger Burn won (#44) |
| Poison (Trúng Độc) — **Wood's debuff** | Chaos | c_tick 0.019 per stack | per batch, set by its source | Element stack batches (rule 9a): no cap; identical grants may share storage; one tick per applier a pulse | poison, cleanse | poison, over_time, chaos | Passes every shield by default; only Chaos and all resistance cut it. Was 0.15 per stack to 5 (#44) |
| Bleed (Xuất Huyết) | Physical | 0.20 per stack | 4 | Stacks to 5; each stack keeps its own timer | bleed, cleanse | bleed, over_time, physical | Body shields soak it; block never does |
| ~~Frostbite (Đống Thương)~~ | Cold | — | — | — | — | — | **Retired (#44):** Ice's debuff is the art-cost rise (rule 9a); Rime Lock reads Ice stacks |
| ~~Shock (Lôi Chấn)~~ | Lightning | — | — | — | — | — | **Retired (#44):** Thunder's debuff is crit exposure (rule 9a) |
| Qi Disruption (Loạn Khí) | Force (qi burn) | 0.30 per stack | 3 | Stacks to 3 | force, cleanse | qi_disruption, over_time, force | Ticks linh lực, not health, with no cap per pulse (`qi_burn_cap` removed, user decision 2026-11-09, #44; rule 6). Its path is all + Force resistance → linh lực, passing every shield (user decision 2026-11-08, re-review EF 3 with Combat Damage Types rule 4) |
| Corpse Rot (Thi Độc) — **standing** | Chaos | 0.15, one stack | none | None (a recast does nothing while it runs) | poison, cleanse | corpse_rot, over_time, chaos, poison | Never ends on its own. Its caster pays 2 % of their maximum linh lực every pulse (Formulas B); it ends the pulse that goes unpaid, or on a cleanse. Never merges with Poison |

Light has no tick (its status is Exposed) and Soul never ticks (Combat Damage Types rule 1).

**Standing statuses skip the duration lint** (user decision 2026-11-08), since `c_tick · duration` has no
duration to read. They are bound instead by their standing cost (Formulas B) and `c_tick ≤ 0.15`.

**Curses**

| Curse | Rule changed | Strength | Duration | Stacking | Cleanse tags | Tags | Rule |
|---|---|---|---|---|---|---|---|
| Sundered (Phá Giáp) | Resistance down, for the damage type of the applying hit's largest part after conversion (ties go to the first type in Combat Damage Types' order). When no hit applies it (a talisman, a side's laid or carried ground, a trigger; amended 2026-11-25, rule 18), the applying record names the type; an all-Soul hit cannot apply it (Slackened Soul is its Soul counterpart; re-review EF 5) | −150 points per stack (2026-11-10) | 4 | Stacks to 3 | curse, cleanse | sundered, curse | No shred cap or floor since 2026-11-10: below 0 points a part is amplified (Combat Defence & Healing rule 3) |
| Exposed (Hiển Hình) | All resistance down | −100 points (2026-11-10) | 3 | Refresh | curse, light, cleanse | exposed, curse, light | Light's status: the target is laid bare |
| Sealed Meridian (Phong Mạch) | Layer lock: one named layer, L2 to L5, counts as 1.0 | — | 2 | None | curse, seal, cleanse | sealed_meridian, curse | Cannot be reapplied to that target for 2 pulses after it ends |
| Off Guard (Sơ Hở) | Guard open: the target's evade counts as 0 while it holds, with no draw (Combat Formulas I) | — | 1 (the record's N) | Refresh | curse, cleanse | off_guard, curse | New 2026-11-26 (user): the reading of "the foe cannot evade for N s", which replaced the removed Rooted (Combat rule 25). It takes a curse slot like any curse |
| Bound (Phược Thân) | Flight blocked: the target's escape fails while it holds, with no draw; its cost and cooldown stay paid (Combat rule 10) | — | 2 (the record's N) | None | curse, bind, cleanse | bound, curse | New 2026-11-26 (user: "cannot flee" stays without positions, Combat rule 25). Hooks, nets and binding arts. It does not touch evade |
| Silence (Cấm Ngôn) | Tag block: arts with the named tag cannot fire, and modifiers needing it do not apply | — | 3 | None | curse, seal, cleanse | silence, curse | May not name `ward`, `basic` or `escape`; the same 2-pulse reapply lockout |
| Stagnation (Trệ Khí) | Regeneration dampened: linh lực **and** health regeneration are divided by (1 + D / 100), D = 1 per stack (Modifier System rule 6a) | 1 % dampened per stack | 3 | Stacks with no cap; a new stack refreshes all | curse, cleanse | stagnation, curse | Pairs with drain and Force builds. 100 stacks halve regeneration, 200 leave a third; it never stops it (user decision 2026-11-10, replacing the full block that starved linh lực after #44) |
| Heavy Breath (Trọng Tức) | Art cost raise | +25 % per stack | 4 | Stacks to 2 (+50 %, `curse_cost_raise_max`) | curse, cleanse | heavy_breath, curse | — |
| Leaking Ward (Lậu Hộ) | Drain wards bill more | +50 % (`curse_drain_raise_max`) | 3 | Refresh | curse, ward, cleanse | leaking_ward, curse, ward | Drain wards only |
| Withering (Khô Héo) | Healing taken down | −50 % (`curse_heal_taken_max`, new) | 4 | Refresh | curse, cleanse | withering, curse | The healer's answer |
| Slackened Soul (Tùng Hồn) | Soul resistance down | −15 pp per stack (Combat revision D12); no floor since 2026-11-10, so below 0 it amplifies soul hits (Combat Formulas E2) | 2 | Stacks to 2 | curse, soul, cleanse | slackened_soul, curse, soul | — |
| Slowed Time (Hoãn Thời) | The target's art timers and basic attack run slower | 6 % per stack (`slowed_time_pct`), 30 % at 5 stacks | 3 | Stacks to 5; a new stack refreshes all | curse, cleanse | slowed_time, curse | Thời Đạo's curse (Đạo shared rule R1, 2026-11-11). The target's `timer_resist_pct` shrinks it; a slower timer never breaks `cooldown_min` |
| Charmed (Mê Hoặc) | Held: the target's arts that come ready while it holds wait until it ends (Move a timer; the falloff and `timer_resist_pct` apply), and its basic attacks miss | — | 2 | None (a recast does nothing while it runs) | curse, charm, cleanse | charmed, curse | **Holds its caster** (below; new 2026-11-26, world-depth d34). A direct hit by the charmer that lands (a trigger or a free hit) ends it at once; ticks and companion hits do not. Reapply lockout 10 pulses |
| Drunk (Túy) | Timers slowed and aim lost | Per stack: the target's art timers and basic attack run 8 % slower (its own number beside Slowed Time; `timer_resist_pct` shrinks it; never past `cooldown_min`) and its `accuracy_pct` is 10 lower; at 3 or more stacks it also takes 10 % more damage from Water parts | 3 | **No stack cap** (ruling 2026-11-25, group 8): each stack runs its own 3 pulses, and a new stack does not refresh the others | curse, cleanse | drunk, curse, water | New 2026-11-26 (world-depth d39). The misses come from the evade roll through lower accuracy, never a new "fires at nothing" chance |
| Sleep (Hôn Thụy) | Clock stopped: the target's art timers and basic attack do not run (Stop a side's clock, rule 6) | — | 3 (the target's `timer_resist_pct` shortens it; at least 1) | None | curse, sleep, cleanse | asleep, curse, darkness | **Holds its caster** (below; new 2026-11-26, world-depth d40): their curses and wards still fire. A direct hit that lands (a companion, a trigger or a free hit) wakes the target at once and deals 20 % less; ticks do not wake it. Reapply lockout 6 pulses |

**Statuses that hold their caster** (new, 2026-11-26; world-depth d34, d40). A row marked "holds its caster" sets the
flag `holds_caster`. While the status runs, its caster is in an R29 held state that suppresses their arts with a damage
part and their basic attack, and that state ends with the status. A direct hit by the caster's side that lands ends the
status (Charmed excepts companion hits, Sleep does not); ticks never end it. The curse clamp and the 3 curse slots apply
as for any curse, and Drunk's uncapped stacks are bounded by how fast stacks are laid (rule 19).

**A counted curse that takes no curse slot** (new, 2026-11-26; world-depth `black-under-white`, user approval): one
named curse may be counted, not slotted, so it does not use one of the 3 curse slots; the curse clamp still applies.

**Curse durations** (Đạo shared rule R22, 2026-11-11): apply every change, both shortenings on the holder and
lengthenings by the applier, then clamp the result to 1–`curse_duration_max` (5) pulses. Halves round down, and a
duration never goes below 1. An Effect may change a status's stacking, remove its reapply lockout, or give it cleanse resistance
or a cleanse lock (rule 16, R27); the 3 curse slots and this clamp still hold.

**Duel statuses** (new, 2026-11-25; **removed 2026-11-26**, no spatial fight, Combat rule 25). Displaced, Rooted
and Pinned, and the Planted immunity, are gone. An Effect that wants "evade counts as 0 for N s" uses the Off Guard
curse, and one that wants a knock-back uses Move a timer (rule 6).

### Starter Effects

> Drafted by `game-designer` 2026-11-07, filtered from `modifier-inventory.md` Part 2 and new pieces; inserted
> as drafted (user decision). Every record is `price: unpriced`. **L5 +N** is N points in Combat's layer L5
> (cap 100), granted through `damage_more` on L5, which only Effects may grant (Modifier System rule 6).
> **W5 +N** and **B5 +N** are the defence twins (2026-11-11): N points in the ward layer W5 (`ward_more`) or the body
> layer B5 (`body_more`), cap 100 each, also granted only by Effects (Combat Defence & Healing Formulas A0). No
> record in this catalogue grants them yet.
> **Tiers** (rule 4): keystones and enablers carry their own tier. Of the rest, these are `major`: Flowing Water,
> Echo, Shattering Ward, Blood Drinker, Final Clause, Marked Prey, Gorged,
> Field Walls, Overheat, Elemental Fist, Measured Stroke, Talisman Sleeve and Great Essence-Draining Art. Every
> other starter Effect is `minor`. Statuses carry no tier; the art or Effect that applies them does.
> **Hosts:** MM Đạo Đồ, Way node or capstone, Tech technique or art, Item named item, Tal talisman, Form
> formation, Beast spirit beast, Root spiritual root. Every record is `npc: true` except Seal of Full Payment and the four life
> Effects, which NPC Builds summarises its own way.

**Conditional**

| Name | Rule | Reads | Payload / action | Limits | Closes | Hosts | Build families | From |
|---|---|---|---|---|---|---|---|---|
| Steady Breath (Bình Tức) | While your linh lực is at 50 % or above, arts in this piece's scope deal more. | Own linh lực, instant start | L5 +12, scope set by the host (e.g. sword) | — | — | Way, Tech, Item | Sword, ward caster, cheap arts | Steady Thread, Steady Breath |
| Spent Breath (Khí Tận) | While your linh lực is at 30 % or below, arts in this piece's scope deal more. | Own linh lực, instant start | L5 +12, scoped | — | — | Way, Tech, Item | Burnout, dark path, Force | Spent Breath, Running Low |
| Kindled Wound (Trì Nhiệt) | Your Fire parts deal more to a target bearing your Burn (your Fire debuff stacks). | Element stack counts on the target, instant start | L5 +15, scope [fire] | — | — | Way, Tech, Item | Fire arts, Fire-converted sword, status | Heat Held, Keeping Heat |
| Pack Hunt (Quần Liệp) | Your companion's hits deal more to a target bearing any of your statuses. | Statuses on the target, instant start | L5 +15, scope [companion] | — | — | Beast, Way, Item | Companion, poison, curse | new |
| Beneath Notice (Bất Túc Đạo) | Against an enemy of a higher realm, your escape is likelier. | Realm gap, instant start | `escape_pct` +15 (inside `escape_bonus` 0.3) | — | — | MM, Way, Item | Escape, low-realm survivor, fortune | Beneath Notice |

**Scaling**

| Name | Rule | Reads | Payload / action | Limits | Closes | Hosts | Build families | From |
|---|---|---|---|---|---|---|---|---|
| Marked Prey (Tiêu Ký) | Your hits deal more for each different status of yours on the target. | Distinct own statuses on the target, instant start | L5 +4 each | Cap +16 | — | Way, Tech, Item | Curse, poison, companion, Fire | Marked Target, Sick Body, Crowded Sky, Opened Guard |
| Bare Rack (Không Giá) | Your basic attack and companion hits deal more for each empty art slot. | Slots, compile | L5 +5 each, scope [basic] or [companion] (`combat_effects.json:277` updates `[companion]` to `L5: 5` once `KIND_COMPANION` reads `layers_m()`, `spirit-beasts.md` Rule 9/11; `[basic]` adopted in #43) | Cap +20 | — | MM, Way | Martial basic attack, companion | Bare Rack, Still Hand, Idle Hands |
| Gorged (Bão Lôi) | Your hits deal more for every 1 % of maximum health restored to you this fight. | Health restored this fight, live | L5 +1 per 1 % | Cap +30 | — | Way, Tech | Healer-fighter, lifesteal body, sword | Gorged |
| Open Sky (Không Thiên) | Your wards are stronger for each extra item slot you leave empty. | Empty extra item slots, compile | `defense_pct` +5 per empty extra slot | None (no cap; the slot count already bounds it) | — | MM, Way | Ward, soul, artifact-free | Open Sky (re-read 2026-11-13, user decision: nothing binds thần thức since Item Database rule 11 changed, so it reads empty extra slots, which thần thức still feeds) |
| Sword Chorus (Kiếm Hợp Minh) | Your sword artifact arts deal 6 % more for each other equipped artifact that gives you a sword art, with no cap. | Equipped artifacts carrying a sword art, compile | damage_more on sword artifact arts, per other sword artifact | — | Your arts that are not sword arts deal 15 % less. | Named Item | blade; The Sword Hall (Kiếm Các), a new build | item Sword-Nest Flag (`catalogue-blade`), enabler |
| Planted Banner (Thụ Kỳ) | Your Earth parts deal 2 % more for every 4 Earth buff stacks you hold. | Your Earth buff stacks, live | More damage on Earth parts | — | — | Item | earth; The Field Lord and The Mountain That Pays | item Boundary Flag of the Field Lord (`catalogue-earth`), minor |
| Wheel in the Flag (Ngũ Hành Tụ Kỳ) | Your arts deal 5 % more for each element whose buff stacks you hold, up to five elements. | Elements with at least one of your buff stacks, live | damage more, 5 % per element held | — | — | Named Item | general; The Wheel of Generation, The Overcomer, The Primordial Sage | item Five-Phase Flag (`catalogue-general`), minor |
| Sap Rises (Nhựa Thăng) | Each Wood buff stack you hold adds 1 % healing, up to 20 %. | Your Wood buff stacks, live | healing_pct, 1 per stack, at most 20 | — | — | Item, Way | wood; The Evergreen Wall | item Heartwood Bulwark (`catalogue-wood`), minor |

**Trigger**

| Name | Rule | Reads | Payload / action | Limits | Closes | Hosts | Build families | From |
|---|---|---|---|---|---|---|---|---|
| Flowing Water (Lưu Thủy) | When you crit, your other arts' timers shorten by 0.5 s. | Crit event | Move timers | 3 firings per pulse; never below `cooldown_min` | — | MM, Way | Crit, sword, tempo | Flowing Water |
| Echo (Hồi Âm) | When one of your arts lands a hit, it has a 25 % chance to strike again for free. | Hit event | Free hit, c_trig 0.5, same tags (chance × c_trig 0.125) | Once per firing; trigger budget | — | Way, Tech, Item | Element arts, sword, talisman | Echo |
| Opening Cut (Khai Huyết) | When a Physical hit of yours crits, it applies one Bleed stack. | Crit event, the hit's type (event) | Apply Bleed | 1 per hit | — | Way, Tech, Item | Sword, crit, fist | Thin Bleed |
| Shattering Ward (Toái Hộ) | When one of your shields breaks, it bursts against the enemy. | Shield breaks (event) | Free Force hit, c_trig 0.6 | 1 per pulse, 3 per fight | — | Way, Tech, Item | Ward shield, body shield (thể tu) | Shattering Ward |
| Blood Drinker (Ẩm Huyết) | When your hit removes enemy health, you restore 6 % of what it dealt. | Hit event | Restore health (healing) | Direct hits only, never ticks or trigger hits; 0 under `no_heal` | — | Tech, Item, Way | Sword, body, dark path, beast | new |
| Iron Skin Renewed (Thiết Bì Phục) | When you fire an art with a Physical part, your body shield regains 2 % of maximum health. | Firing event | Restore body shield (healing) | 1 per pulse | — | Tech (luyện thể), Item | Thể tu, Physical sword | new |
| Soul Wound (Thương Hồn) | When your soul art lands, the enemy's next ready art is delayed by 0.5 s. | Soul hit event | Move the enemy's timer | Once per `soul_lockout` | — | Way, Tech | Soul, control, ward stall | Soul Wound |
| Rime Lock (Sương Tỏa) | When your Ice stacks on a target reach 10, that target's art with the least time left is delayed by 1 s. | Element stack counts on the target (live), a stack applied (event) | Move the enemy's timer | Once per 4 pulses per target | — | Way, Tech, Item | Cold, control, ticker | new (#44: was 3 Frostbite stacks) |
| Final Clause (Mạt Khoản) | Once a fight, as you go Down, your longest-cooldown art fires at no cost. | Down step 2 (event); an art's authored record (cooldown), compile | Fire the art with its cost waived (a last act); "longest" means the authored cooldown, and a tie goes to the earlier slot; *Phù Bảo* is excluded (`talismans.md` F5) | Once per fight; its damage enters the follow-up check | — | Tech, Item | Dark path, burst Fire, sword | Final Clause |
| Stone Answers (Thạch Ứng) | When your body shield or a ward stops damage, you strike back with a free Physical hit worth 25 % of the damage stopped, at most 6 % of your maximum health per pulse. | Damage stopped by your shields and wards, live | A free Physical hit (Return channel), capped per pulse | — | None (a trigger; the cap per pulse is its limit) | Named Item | body; Mirror Hide and Debt of Stone builds | item Ring of the Answering Stone (`catalogue-body`), trigger |
| Debt of Stone (Thạch Trái) | When an art of yours is paid in health, you gain 1 Earth buff stack for 15 s for each 2 % of maximum health paid. | Health paid by your arts, live (exempt: *Phù Bảo* cross-realm `hp_blood` ignition payment, `talismans.md` F5) | Earth buff stacks on you | — | — | Item | earth; The Deep Vein health-payer | item Necklace of Stone Debt (`catalogue-earth`), minor |
| Phoenix Mend (Phượng Dũ) | When you restore health with an art, the enemy gains 1 Burn stack for each 1 % of your maximum health restored, at most 6 a pulse, at your Burn's values. | Health restored by your arts, live | Fire debuff stacks on the enemy | — | — | Item, Way, Tech | fire; The Phoenix Feather | item Phoenix Plume Armour (`catalogue-fire`), minor |
| Embers Feed the Hearth (Tàn Hỏa Dưỡng Lô) | Each pulse your Burn ticks, you regain 0.8 % of your maximum linh lực (user decision 2026-12-01: was 0.4 % a tick, at most 2 a pulse; one Burn tick a pulse since Option B). | Your Burn tick dealt (event) | Linh lực restored to you | 1 per pulse | — | Item, Way, Tech | fire; Burn builds that want their ticks to pay back | item Ring of the Fed Hearth (`catalogue-fire`), minor |
| Bought Fate (Mãi Mệnh) | Once a fight, a roll that goes against you (a crit you take, an evade that fails, an escape that fails) goes your way instead. | Rolls against you (event) | One roll flipped in your favour | — | Each flip burns spirit stones worth 5 % of the spirit stones you carry; with none carried it does nothing. | Named Item | general; Any build that dies to one bad roll | item Heaven-Purchasing Coin (`catalogue-general`), enabler |
| Toll Taker (Thu Thuế Giả) | When the enemy pays art cost that your Ice stacks added, you restore linh lực equal to 10 % of that extra cost. | The extra art cost your Ice stacks add to the enemy's arts, live | Linh lực restored to you | — | — | Item, Way, Tech | ice; The Frozen Treasury | item Black Ledger Mirror (`catalogue-ice`), minor |
| Lightning Drinker (Ẩm Lôi) | When a Lightning part hits you, 20 % of the damage it deals after resistance returns as linh lực. | Lightning damage you take, live | Linh lực restored | — | — | Item, Way | thunder; The Tribulation Rider | item Tribulation Rod (`catalogue-thunder`), minor |
| Backflow (Hồi Lưu Triều) | When you restore health with an art, you regain linh lực equal to 20 % of the health restored, at most 3 % of your maximum linh lực a pulse. | Health restored by your arts, live | Linh lực restored | — | — | Item, Way, Tech | water; The Overflowing Cup and Tide builds | item Ring of the Returning Tide (`catalogue-water`), minor |
| Owed Water (Thiếu Thủy) | When your linh lực falls to 20 % of maximum or below, you regain 15 % of your maximum linh lực over the next 5 s. Once every 20 s. | Linh lực pool, live | Linh lực restored over time | — | — | Item, Way, Tech | water; Builds that run dry before the foe | item Owed Water Pendant (`catalogue-water`), minor |
| Wind at Your Back (Thuận Phong) | When you evade, you gain 1 Wind buff stack for 4 s, at most 2 a pulse. | Evade (event) | Wind buff stacks on you | 2 per pulse | — | Item, Way, Tech | wind; The Gale Dancer and The Untouchable | item Four-Winds Banner (`catalogue-wind`), minor |
| Scatter Gale (Tán Phong) | When you evade, you cleanse your own debuff stacks, at most 2 stacks every 6 s. | Evade (event) | Cleanse of your own debuff stacks, oldest first, up to 2 stacks (rule 6) | Once per 6 s | — | Item, Way, Tech | wind; The Evade Dancer | item Scatter-Gale Pendant (`catalogue-wind`), minor |
| Gripping Root (Triền Căn) | When your Physical Wood hit lands, the target's art with the least time left is delayed by 0.5 s, once per 2 s. | Your Physical Wood hit landing (event) | The target's soonest art is delayed 0.5 s | Once per 2 s | — | Item, Way | wood; The Strangler Fig | item Thousand Roots Banner (`catalogue-wood`), minor |

**Conversion and overflow**

| Name | Kind | Rule | Reads | Payload / action | Limits | Hosts | Build families | From |
|---|---|---|---|---|---|---|---|---|
| Field Walls (Điền Thành) | Conversion | If your formation is prepared, half of your formation power also counts as ward strength. | Preparation, compile (fixed for the fight; re-review EF 23) | `defense_pct` = 0.5 × `formation_power_pct` | Nothing in blind fights | Form, Way | Formation, ward | Field Walls |
| Spillover (Dật Độc) | Overflow | Your ticks also burn the target's linh lực, 25 % of the damage each deals after resistance. | A tick dealt (event) | Burn linh lực, with no second resistance step (re-review EF 3) | None (no burn cap since #44) | Way, Tech, Item | Poison, status, anti-ward | Spillover (#44: was the tick cap's clipped amount) |
| Still Water (Tĩnh Thủy) | Overflow | Linh lực lost to a full pool restores health at half that amount. | Overflow (event) | Restore health (healing) | — (no heal cap or decay since #44) | MM, Way | Ward caster, healer, cheap arts | Still Water |
| Overheat (Quá Nhiệt) | Overflow | Art speed that `cooldown_min` clips on an art becomes extra damage for that art, point for point. | Art speed (compile), the art's cooldown | L5 on that art | Cap +30 | Way, MM | Tempo, quick arts, crit | Overheat |
| Brimming Cup (Mãn Bôi) | Conversion | Linh lực lost to a full pool fills your Cup: you gain 1 Water buff stack for 8 s for every 5 % of maximum linh lực lost, at most 2 stacks a pulse. | Overflow (event) | Water buff stacks | 2 stacks per pulse | Item, Way, Tech | water; The Overflowing Cup | item Underground Spring Censer (`catalogue-water`), minor |

Plain scoped conversions are `convert_pct` modifiers, not Effects (user decision 2026-11-08b, re-review EF-01,
DT-07, MD-09). Flame-Tempered Edge (40 % Physical → Fire, [sword]), Thunder Palm (50 % Force → Lightning, [palm])
and Rot Seeps In (25 % Physical → Chaos, [moc]) moved out of this list: their hosts grant scoped `convert_pct`
at catalogue grades (+15 pp on a notable), and a build reaches 40–50 % by stacking sources inside the 2 per hit.
Only conversions with a condition (Field Walls) stay Effects.
Stacked conversion into Chaos is watched in the balance pass; Chaos passes body shields (user decision 2026-11-08c, re-review EF-05, option A).

**Rule change**

| Name | Rule | Reads | Payload / action | Limits | Hosts | Build families | From |
|---|---|---|---|---|---|---|---|
| Elemental Fist (Ngũ Hành Quyền) | Your basic attack carries your main root's element tag. | Main root's element, compile | Adds a tag (modifier scopes only, never defence) | — | Way, Root, Tech | Element arts, martial basic attack, body | Elemental Fist |
| First Move (Tiên Thủ) | Your first art of the fight costs no linh lực. | Firings this fight, live | Waive the cost | Once per fight | Way, Item | Alpha-strike sword, Fire burst, soul opener | First Move |
| Measured Stroke (Định Trảm) | Your arts with an authored cooldown of 20 s or more cannot be evaded and cannot crit. | An art's authored record, compile | Skips the evade and crit rolls | — | Way, Tech | Slow nukes, formation arts, anti-evasion | Measured Stroke |
| Cold Feet (Hàn Túc) | Your escape art's first firing comes at `cooldown_min`. | — | Move a timer | First firing only | MM, Item, Tal | Escape, low-realm survivor, fortune | Cold Feet |
| Talisman Sleeve (Phù Tụ) | One talisman that carries a guard takes no art slot. | Loadout, compile | Adds a `free_slots[talisman]` slot (sits outside `slot_count` and outside Combat Formation diagrams, `talismans.md` Rule 3) | 1 talisman | Item, Way | Talisman, escape, preparation | Talisman sleeve |
| Lingering Afterimage (Dư Ảnh Bất Tán) | Your Blade counters (Afterimages, Coils) do not decay. **Closes:** Your basic attack deals 30 % less. | Counter decay per pulse, live | Blade counters keep their count until spent | — | Named Item | blade; The Sword Hall and the Afterimage Sword Canon | item Ring of Unbroken Edges (`catalogue-blade`), enabler |
| First Stand (Tiên Lập) | At the start of a fight, your body shield is already raised to 30 % of your maximum health. **Closes:** None (once, at the start; it does not refill) | Fight start, your maximum health | Body shield set to 30 % of health at t = 0 | — | Named Item | body; Mountain-Splitting Axe and Bulwark builds | item Pendant of the First Stand (`catalogue-body`), trigger |
| Unmoved Stance (Bất Động Thế) | The art-speed and basic-speed penalties of your stances do not apply to you. **Closes:** Your evade is 0 while a stance is on. | Your stance states, live | Stance speed penalties removed | — | Named Item | earth; The Mountain That Pays | item Unmoving Gate Shield (`catalogue-earth`), enabler |
| Embers Never Die (Tàn Hỏa Bất Diệt) | Your Burn on a target cannot be cleansed. A cleanse that would remove it removes the same number of your own Fire buff stacks instead. **Closes:** Your own wards cannot cleanse you. | Cleanses on the target (event) | Cleanse immunity for your Burn | — | Named Item | fire; Burn builds against cleansing foes (Clear Heart Ward, cleansing curses) | item Undying Ember Lantern (`catalogue-fire`), enabler |
| Moss Ledger (Đài Sổ) | Poison stacks you lay cannot be cleansed for their first 4 s. | Poison batch applied (event) | A 4 s cleanse-immunity window on each Poison batch you lay | — | Item, Way | wood; The Wood poisoner's light armour | item Moss-Ledger Robe (`catalogue-wood`), minor |

**Keystones**

| Name | Rule | Reads | Payload / action | Limits | Closes | Hosts | Build families | From |
|---|---|---|---|---|---|---|---|---|
| Called Blow (Báo Chiêu) | Your crit chance is counted on a visible meter, not rolled. | The chance about to be rolled, live (at each would-be roll) | Counted chance (rule 12); enforce a closing rule | One chance | Crit chance cap 0.50 → 0.35 | MM, Way capstone | Crit, sword, deterministic | Called Blow |
| Unyielding Breath (Bất Khuất) | Once a fight, a blow that would put you Down leaves you at 1 health. | Down step 1 (event) | Refusal | Once per fight | Maximum health −15 % (`khi_huyet_pct` −15) | MM | Body, escape window, dark path | Unyielding Breath |
| Burning Lifespan (Nhiên Thọ) | Once a fight, when your health first falls to 30 % or below, you burn years for 5 s of fury. | Own health, live | L5 +40 on all hits and `art_speed_pct` +30, for 5 s | Once per fight | When it fires, the result reports 2 % of your realm's base lifespan in years lost, win or lose (rule 10) | MM, Tech (ma đạo) | Dark path, sword, body comeback | Burning Lifespan |
| No Ward (Vô Hộ) | You can never use a ward, and your body hardens instead. | Hits reaching your health (events) | `body_shield_pct` +25; after each pulse in which no hit reached your health, the body shield regains 2 % of maximum health; enforces `cannot_slot_wards` and `no_default_ward` (Combat Defence & Healing rule 5) | — (shields are uncapped, Combat Defence & Healing rule 9) | No ward of any kind, including the default ward and soul wards | MM | Thể tu, Physical sword | No Ward |
| Glass Meridians (Lưu Ly Kinh Mạch) | Your arts run far faster, on a fragile body. | — | `art_speed_pct` +40; enforce a closing rule | `cooldown_min` | Maximum health −25 % (`khi_huyet_pct` −25); your body shields hold half | MM | Tempo, crit, element caster | Glass Meridians |
| Heart Demon's Blade (Tâm Ma Nhập Đao) | Your hits deal more for every point of heart demon above 30. | Heart demon, compile | L5 +1 per point | Cap +40 | Qi deviation chance × 2 (`qi_deviation_pct` +100); every fight you win reports +1 heart demon | MM | Dark path, sword, soul | Capability #25 |
| Ten Thousand Beasts, One Heart (Vạn Thú Đồng Tâm) | Expand beast and insect swarm capacity and hold beast loyalty at or above 30. | Companion slots & swarm budget, compile / out-of-fight | `+2` Spirit Beast slots, loyalty floor `30`, `+50%` `swarm_control_pct`, `+1` Insect Colony slot (`spirit-beasts.md` Rule 11) | Mutually exclusive with Capability `#17` (Beast Soul Union); obeys max `1` living / `1` combat-active `+1` realm Spirit Beast | 3 explicit `"on": "always"` `"mod"` actions: `dmg_more: -0.15` on `art`, `dmg_more: -0.15` on `basic`, and `cost_red: -0.15` (`+15%` owner art *linh lực* cost across all arts) | MM, Beast | Wide pack, insect swarm | Capability `#16` (`spirit-beasts.md` Rule 11) |
| Beast Soul Union (Thú Hồn Hợp Thể) | Your sole companion's power share counts double (and unlocks `+1` realm advancement eligibility, or `+20%` compile-time `cap17_natal_bonus` if Natal Beast). | Sole companion's share, compile | Companion share `×2` (uncapped: `c_comp_cap` removed, `spirit-beasts.md` F3/F5; sole Insect Swarm scales `c_swarm_base ×2` only, `payload_scale` stays `1×`); enforce a closing rule | Mutually exclusive with Capability `#16` | Unified `StatSheet` `"bonus_slots": -1` (via `StatSheet._add_capability_mods()`) and `"max_companions": 1` (only one companion fights with you; enforced in `BuildFileCompiler` & `fight.py`) | MM, Beast | Tall solo companion, martial basic attack | Capability `#17` (`spirit-beasts.md` Rule 11) |

**Enablers**

| Name | Rule | Reads | Payload / action | Limits | Closes | Hosts | Build families | From |
|---|---|---|---|---|---|---|---|---|
| Blood Casting (Huyết Tế) | When your linh lực cannot pay for an art, you pay the shortfall in health, 1 for 1. | Own linh lực, live (at firing) | Pay the cost in health: not damage; it can put you Down, and the Down step, refusals included, then runs as usual; enforce a closing rule | — | Healing taken −50 % for the fight (one floor with Withering: together they never go below −50 %) | Tech (ma đạo), named Item | Dark path, tempo, body | Blood Casting |
| Water Table (Thủy Mạch) | You gain 30 % of the linh lực the enemy's drain wards pay against your hits. | Ward payments against your hits (event) | Restore linh lực (not healing); enforce a closing rule | Up to your usable maximum (Combat Defence & Healing rule 10) | Your linh lực never regenerates in fights | Item, Way capstone | Force anti-ward, ward duelist, soul | Water Table |
| Paid in Advance (Tiên Phó) | *(Revised for `talismans.md` `cost_share = 0`: normal combat talismans already cost `0` linh lực.)* Waives cross-realm *Phù Bảo* `pb_qi_share` ignition cost (or redesigned to grant talisman stock/power at content pass, `talismans.md:61, 582`). | Fight compile / *Phù Bảo* ignition | Waive *Phù Bảo* ignition linh lực cost (or stock/power payload); enforce a closing rule | Stock / *Phù Bảo* charges still run out | You may slot only talismans, wards and the escape art | Named Item, Tech | Talisman, preparation, escape | Paid in Advance (`talismans.md:61, 582`) |
| Grave-Silk Shroud (Liệm Thi Y) | Corpse Rot is on the enemy from t = 0 without taking a slot. | — | Apply the standing status | Corpse Rot's standing cost applies | 15 % of maximum linh lực reserved for the fight | Named Item | Poison, dark path, ward caster | Grave-Silk Shroud |
| Seal of Full Payment (Túc Phó Ấn) (`npc: false`) | Your arts and wards are paid in carried spirit stones. | Carried stones, compile (before the fight) | Pay costs in stones; stones spent are reported | Stones carried. Stones never pay a standing status's upkeep: linh lực still pays it (re-review EF 18) | Linh lực pays for nothing except standing upkeep; a winner who knocks you out takes 10 % of your carried stones (reported) | Named Item | Wealth or Kỹ, ward, talisman | Seal of Full Payment |
| Shield Pays the Blood (Thuẫn Thế Huyết) | Health that your arts would cost is paid from your body shield first, point for point; once the shield is gone, health pays again. | Your arts' health costs and your body shield, live (exempt: *Phù Bảo* cross-realm `hp_blood` ignition payment, `talismans.md` F5) | Health costs paid by body shield | — | Your healing is 20 % weaker. | Named Item | body; Marrow Tithe builds | item Vajra-Hide Armour (`catalogue-body`), enabler |
| Fan the Pyre (Phiến Hỏa Liệu Nguyên) | Each Fire hit you land refreshes the duration of every Burn batch you have on the target. | Your Fire hits landing (event) | Burn batches on the target restart their timers | — | Your direct Fire hits deal 8 % less (softened from 15 %, user decision 2026-11-13). | Named Item | fire; The Bonfire's keystone piece | item Ashen Phoenix Fan (`catalogue-fire`), enabler |
| Unmaking Glass (Hủy Nguyên Kính) | Each hit you land strips 1 buff stack from the target, from its largest pile, at most once a pulse. Each stack stripped counts as a status you landed, so it feeds your Fray and every read of the foe's distinct statuses. | Your hits landing (event); the target's buff stacks, live | Removes 1 foe buff stack a pulse; counts as a status application | 1 per pulse | Your own buff stacks last 25 % shorter. | Named Item | force-chaos; The Unmaker | item Mirror of Primordial Chaos (`catalogue-force-chaos`), enabler |
| Deep Freeze (Thâm Đống) | Each time your Ice stacks on a target cross a multiple of 10, that target's art with the least time left is delayed by 1 s, once every 2 pulses. | Your Ice stacks on the target crossing a multiple of 10 (event) | A 1 s delay on the target's art with the least time left | Once per 2 pulses | Your arts cost 10 % more linh lực. | Named Item | ice; The Frost Lock's keystone piece | item Deep Freeze Ring (`catalogue-ice`), enabler |
| Edge Returns the Breath (Phong Hồi Khí) | Each crit with a Physical hit restores 0.8 % of your maximum linh lực. | Your Physical crits (event) | linh_luc_on_crit_pct 0.8 | — | Your non-Physical hits cannot crit. | Item, Way | metal; The Thousand Cuts | item Ring of the Returning Edge (`catalogue-metal`), enabler |
| Whetstone Vow (Ma Thạch Thệ) | Art costs you pay in health are halved. | Art costs paid in health, live (exempt: *Phù Bảo* cross-realm `hp_blood` ignition payment, `talismans.md` F5) | Health costs halved | — | You can never heal above 80 % of your maximum health. | Named Item | metal; Blood on the Whetstone | item Blood-Seasoned Whetstone (`catalogue-metal`), enabler |
| Armoury Count (Binh Khí Kê) | Your hits deal 4 % more for each equipped weapon-base artifact you carry. | Equipped artifacts on weapon bases, compile | damage_more 4 per weapon-base artifact | — | Your wards are 15 % weaker. | Named Item | metal; Armoury Mind | item Armoury Banner (`catalogue-metal`), enabler |
| Plucked Time (Huyền Trì) | When one of your song arts lands a soul hit, the enemy's next ready art is delayed by 0.4 s, at most once a second. | Your song arts landing soul hits (event) | Delay of the enemy's next ready art | Once per second | Your arts that are neither soul nor song deal 15 % less. | Named Item | soul-song-seal; The Zither Player's keystone | item Thousand-String Zither (`catalogue-soul-song-seal`), enabler |
| Lamp-Lit Reading (Đăng Chiếu) | Each different status of yours on the target lowers its soul resistance by 3 points, to at most 5 statuses. | Your different statuses on the target, live | Soul resistance reduction on the target | Cap 5 statuses | Your own soul resistance is 15 points lower. | Named Item | soul-song-seal; Soul builds against high soul resistance (their stated weakness) | item Ninth Vigil Heart-Lamp (`catalogue-soul-song-seal`), enabler |
| Verdict Stands (Phán Quyết Bất Diệt) | Your Thunder debuff stacks on a Slowed target cannot expire. | Slowed Time on the target, live | Thunder stacks on a Slowed foe never expire | — | Thunder stacks you lay on a foe that is not Slowed last 25 % shorter. | Named Item | thunder; The Thunderclap | item Seal of the Ninth Tribulation (`catalogue-thunder`), enabler |
| Drumbeat (Cổ Tiết) | Every fourth art you fire in a fight is a guaranteed crit, and each such crit gives you 1 Thunder buff stack. | Arts fired this fight, live | Guaranteed crit; Thunder buff stack | — | Your other arts have 8 less crit chance. | Named Item | thunder; The Thunder Drum | item Heartbeat of Heaven Drum (`catalogue-thunder`), enabler |
| Sea Already Deep (Hải Dĩ Thâm) | You begin every fight with 8 Water buff stacks that last the whole fight. | Fight start (event) | Water buff stacks for the fight | — | Your arts cost 10 % more linh lực. | Named Item | water; The Deep Sea and The Moon in the Well | item Mirror of the Drowned Moon (`catalogue-water`), enabler |
| Phantom Dodge (Ảnh Tị) | Each basic attack of yours that lands counts as an evade for your arts' counters and held payloads, at most twice a pulse. | Your basic attacks landing (event) | An evade event for your counters, Breath and Echoes | 2 per pulse | You evade 10 pp less. | Named Item | wind; The Gale Dancer's keystone piece | item Nine-Gale Heron Fan (`catalogue-wind`), enabler |

**Life, cultivation and crafting** (live capabilities re-expressed)

| Name | Kind | Rule | Reads | Payload / action | Limits | Closes | Hosts | From |
|---|---|---|---|---|---|---|---|---|
| Soul Leaves the Body (Linh Hồn Xuất Khiếu) | Keystone | Once per realm, a death in an event leaves you alive at 5 % vitality. | A death in an event (event) | Change a life output (the event's outcome): survive at 5 % vitality | Once per realm | You lose one stage (reported; user decision 2026-11-08) | MM | Capability #5 |
| Great Essence-Draining Art (Hấp Tinh Đại Pháp) | Trigger | When you knock out a cultivator, you take cultivation base worth 5 % of your current stage, and your heart darkens. | A knockout (event); your stage, before the fight | Report base gained and +2 heart demon (re-review EF 8: a Trigger, so its cost is payload) | Cultivators only | — (a Trigger; nothing closed) | MM, Tech | Capability #9 |
| Strange Pill Reborn (Dị Đan Hóa Sinh) | Rule change | A failed brew has a 30 % chance to yield a random lesser pill instead of ash. | A failed brew (event) | Change a life output (seeded life stream) | Once per brew | — (reclassified as a rule change: it closes nothing) | MM | Capability #11 |
| Formation Within a Formation (Trận Trung Trận) | Keystone | Your formations may exceed their maximum by 2 levels. | Formation level, compile | Raise a host's cap; enforce a closing rule | +2 levels | Upkeep for those levels × 2 | MM | Capability #15 |
| Unbreakable Dao Heart — `safe_failure` (Bất Diệt Đạo Tâm) | Rule change | On any failed breakthrough (pill or bare), cultivation base (*tu vi*) loss is `0` and raw heart-demon gain is multiplied by `safe_failure_tam_ma_mult` (`0.5`). | Breakthrough failure (event) | Change a life output (rule-change Effect flag `safe_failure: 1`, `progression-edges.md` Rule 3; not a priced Modifier) | — | — | Destiny Perk (`bat_diet_dao_tam`) | Progression Edges (`#11`, `progression-edges.md` Rule 3) |
| Sealing Exhaustion (Phong Ấn Hư Hạo) | Rule change (timed) | After sealing a Talisman Treasure (*Phù Bảo*), cultivation speed is `−30 %` and no new *Phù Bảo* seal may start while active. | Season end / sealing attempt | `cultivation_speed_pct` `−30` and blocks consecutive *Phù Bảo* sealing (`talismans.md` Rule 4, F5) | `4` seasons on success, `2` seasons on failure | — | Talismans (`#18`) | Talismans (`talismans.md` Rule 4, F5) |

**Domain and tags** (re-review EF 14, before data entry). Every fight Effect above has domain `combat`; Soul Leaves the
Body, Great Essence-Draining Art and `safe_failure` (*Bất Diệt Đạo Tâm*) have `cultivation`; Strange Pill Reborn, Formation Within a Formation and Sealing Exhaustion have
`crafting` (Sealing Exhaustion also touches `cultivation`). Each record's tags are its kind (`conditional`, `scaling`, `trigger`, `conversion`, `overflow`,
`rule_change`, `status`, `keystone`, `enabler`), plus the stat-family and scope tags of its payload modifiers (Modifier System
rule 9), plus the status tags of any status it applies. Data entry writes them out; the smoke check's lint
(AC-EF-45) checks they match this rule.

**Capabilities without a closing cost** (user decision 2026-11-07): the live capabilities that close nothing
(about 11, such as #2, #3, #6, #8, #10, #12, #14, #18, #20, #21, #24 — `#16` moved to Keystones with its 3-action closing cost in `spirit-beasts.md` Rule 11) are **rule-change Effects**, not
keystones; #9 and #11 above are re-expressed already. The ones with a real cost stay keystones. Their place in the tree is decided at the tree rework.

**Inventory filter, in short.** About 52 inventory rows were kept, most merged into the Effects above. The rest:
- about 28 are plain numbers (including the three scoped conversions; they belong in the Modifier System);
- about 30 are dead under the new damage and defence model (body guard, the qi kind, the element cycle, ward
  pass or phase, one ward at a time, Lava);
- about 130 need a subsystem invented for one overnight build;
- about 30 read something the engine does not expose;
- about 20 fail the one-sentence rule or break the game;
- about 40 are duplicate grades of kept entries;
- about 30 are deferred, not rejected, until the tree rework or a Combat key: Five Phases Cycle, Sheathed
  Blade, Against the Heavens, Home Ground, Standing Array, Seeing Eye, Soul Pressure, Mirror Ward, Spirit
  Severing, Focused Mind, Empty Hand, One Root, Heaven's Favour (a reroll needs a new action), and the
  remaining ~7 capabilities (25 live, less the 6 above and about 12 rule changes; settled with Open Question 4).

### Đạo Đồ Effects (content pass, 2026-11-19)

> Drafted in the Đạo Đồ content pass (`design/dao-do/content-method.md`), approved by the user section by section on
> 2026-11-19. Every record is `price: unpriced` and `npc: true`, host `MM`. Keystones carry their own tier (rule 4).
> Fights are duels (Combat rule 1), so none assumes several foes.

**Keystone variants of starter Effects.** A keystone must close something. These five starters close nothing, so the
tree's keystone adds a closing; the starter records stay as they are.

| Starter | Tree keystone | Closing added |
|---|---|---|
| Overheat | Fire, rim (c901 keystone_rim_L) | Your art costs +35 % |
| Open Sky | Earth (c902 keystone_w) | Artifact power −30 % |
| Still Water | Water (c904 keystone_dark) | Healing taken from every other source −50 % |
| Flowing Water | Water (c904 keystone_hook) | Your art costs +40 % |
| Bare Rack | Wood (c905 keystone_e) | Maximum health −15 % (`combat_effects.json:277` updates `[companion]` to `L5: 5` once `KIND_COMPANION` reads `layers_m()`, `spirit-beasts.md` Rule 9/11) |

**Keystones: Fire and Earth**

| Name | Rule | Reads | Payload / action | Limits | Closes | Hosts | Build families | From |
|---|---|---|---|---|---|---|---|---|
| Ever-Burning Furnace (Vĩnh Nhiên Lô) | Every Burn stack your hits apply returns linh lực. | Burn stacks applied (event) | +0.2 pp of maximum linh lực per stack | 10 stacks a pulse | Your linh lực regeneration is 0 | MM | Burn, Fire caster | Đạo Đồ keystone, Fire (c901 keystone_L) |
| Alchemist's Heart (Đan Tâm) | The first pill you take in each fight counts twice. | Pill use (event) | That pill's effect applies a second time | Once per fight | Pill toxicity fades half as fast | MM | Alchemist, pill fighter | Đạo Đồ keystone, Fire (c901 keystone_rim_R) |
| Immovable Mountain (Bất Động Sơn) | Slowed Time and timer delays never land on you. | Incoming delay or slow | Refusal | — | Art speed modifiers do nothing for you | MM | Heavy hitter, slow arts, body | Đạo Đồ keystone, Earth (c902 keystone_rim_R) |
| Earth Vein Tap (Địa Mạch Dẫn) | While your own formation stands, your linh lực regenerates faster; with none, not at all. | Own formation, live | `linh_luc_regen_inc_pct` +50 while it stands | — | No linh lực regeneration while no formation of yours stands | MM | Formation caster | Đạo Đồ keystone, Earth (c902 keystone_rim_L) |

**Keystones: Metal, Water and Wood**

| Name | Rule | Reads | Payload / action | Limits | Closes | Hosts | Build families | From |
|---|---|---|---|---|---|---|---|---|
| Ten Thousand Swords Return (Vạn Kiếm Quy Tông) | Your sword arts deal more for each sword artifact you carry. | Carried sword artifacts, compile | L5 +8 per sword artifact | Cap +32 | Only arts with the `sword` form tag may be slotted; your wards are 30 % weaker | MM | Flying swords, sword | Đạo Đồ keystone, Metal (c903 keystone −12) |
| Autumn Harvest (Thu Hoạch) | Your crits refund the art's cost. | Crit event | Restore the art's linh lực cost | 3 firings per pulse | Your linh lực regeneration is 0 | MM | Crit, Metal caster | Đạo Đồ keystone, Metal (c903 keystone_rim_R) |
| Thousand Talismans (Thiên Phù) | The talismans you draw before a fight cost no stock for their first two uses. | Talisman use (event) | No stock spent | 2 per fight | Arts that are not talismans deal 30 % less | MM | Talisman | Đạo Đồ keystone, Water (c904 keystone_rim_L); talisman stock is Pending, so the rule switches on with the Talismans GDD |
| Boundless Sea (Vô Biên Hải) | Your linh lực pool doubles but no longer regenerates on its own: only leech, on-crit and overflow restore it. | — | `linh_luc_pct` × 2 at compile; regeneration to 0 | — | As the rule, and linh lực on hit gives nothing | MM | Big pool, drain, Water caster | Đạo Đồ keystone, Water (c904 keystone_rim_R) |
| Spirit Garden (Linh Viên) | Herbs in your spirit fields ripen a season sooner. | Field harvest (season) | One season off each growth | — | You can keep at most one spirit beast (`spirit-beasts.md` Rule 5 / Edge Cases: overrides `beast_slots_total` to `min(1, ...)` for new taming/hatching without deleting existing owned beasts) | MM | Spirit fields, herbs, alchemy supply | Đạo Đồ keystone, Wood (c905 keystone_w) |
| Ten Thousand Poisons (Vạn Độc) | Your Poison batches last until the fight ends. | Poison batches (rule 9a) | Batch duration to the end of the fight | — | Your hits deal 25 % less (`dmg_more` [hit] −25, a true multiplier like every "N % less" closing, user decision 2026-11-21): poison does the work | MM | Poison, Wood | Đạo Đồ keystone, Wood (c905 keystone_rim_R) |
| Sun and Rain (Nhật Vũ) | Your health regeneration also restores linh lực, at half the amount (as a share of each pool). | Health regeneration pulse | Restore linh lực | — | Maximum linh lực −30 % (`linh_luc_pct` −30) | MM | Regeneration caster | Đạo Đồ keystone, Wood (c905 keystone_rim_L) |

**Keystones: the islands** (Thunder's keystone is the starter Glass Meridians, which already closes something)

| Name | Rule | Reads | Payload / action | Limits | Closes | Hosts | Build families | From |
|---|---|---|---|---|---|---|---|---|
| Heaven's Eye (Thiên Nhãn) | Your crits against an Exposed foe deal more. | Crit event; the foe's Exposed | L5 +20 on that hit | — | Your ward strength is 30 % lower | MM | Light, crit (pairs with Dawn's Daybreak, which applies Exposed) | Đạo Đồ keystone, Light (c931 keystone_gate_R) |
| Sun That Never Sets (Bất Lạc Nhật) | Each season you cultivate, you also gain 1 point of đạo tâm. | Season end (cultivation) | `dao_tam` +1, permanent | +10 per realm | You can never conceal yourself (stealth counts 0, and Concealed Breath #20 cannot be held); heart-demon resistance −30 % | MM | Long life, cultivation | Đạo Đồ keystone, Light (c931 keystone_gate_L) |
| Hidden Moon (Ẩn Nguyệt) | Your evade also counts as crit chance, point for point. | Evade, compile | `crit_chance_pct` + evade | — | Your block and body shield count nothing; maximum health −20 % | MM | Evasion, crit, Darkness | Đạo Đồ keystone, Darkness (c933 keystone_pendant) |

**Keystones near the starts and mid-land** (added 2026-11-19 so every start has a keystone 6–10 points away, then a
pair in each land's open middle; approved by the user 2026-11-19)

| Name | Rule | Reads | Payload / action | Limits | Closes | Hosts | Build families | From |
|---|---|---|---|---|---|---|---|---|
| Fire Feeds Fire (Dĩ Hỏa Dưỡng Hỏa) | Your Burn stacks on the foe never fall off while you hit it at least once every 3 s. | Burn batches (rule 9a), hit events | Batch duration held | — | Water (Thủy) arts you slot deal 50 % less | MM | Burn, Fire caster | Đạo Đồ, Fire, start (c901 keystone_start) |
| Layered Earth (Hậu Thổ Tích) | Each hit you block raises your defence by 3 % until the fight ends. | Block event | `defense_pct` +3 per block | Cap +30 | Your evade counts nothing | MM | Block, body, Earth | Đạo Đồ, Earth, start (c902 keystone_start) |
| Keen Edge (Lợi Phong) | Your hits ignore the foe's block. | Foe's block rating, compile | Block rating counts 0 against your hits | — | Your own block rating counts nothing | MM | Crit, sword, Metal | Đạo Đồ, Metal, start (c903 keystone_start) |
| Frost Seal (Băng Phong) | Your Ice stacks on the foe stop falling off once it holds 10 or more. | Ice batches (rule 9a) | Batch duration held | — | Fire (Hỏa) arts you slot deal 50 % less | MM | Ice, Water caster | Đạo Đồ, Water, by the Ice start (c904 keystone_start) |
| Rising Tide (Triều Dâng) | While your linh lực is above half, your Water stacks count double. | Own linh lực, live | Water buff stacks × 2 | — | While your linh lực is below half, your Water stacks do nothing | MM | Full-pool caster, Water | Đạo Đồ, Water, start (c904 keystone_tide_a) |
| Ebb Tide (Triều Rút) | The first time in a fight your linh lực falls below 30 %, restore 30 % of it. | Own linh lực (event) | Restore linh lực | Once per fight | Maximum linh lực −15 % (`linh_luc_pct` −15) | MM | Comeback caster, Water | Đạo Đồ, Water, start (c904 keystone_tide_b) |
| Ageless Pine (Vạn Niên Tùng) | Your Wood buff stacks never fall off during a fight. | Wood batches (rule 9a) | Batch duration held | — | Fire resistance −25 % (`resist_pct` [fire] −25) | MM | Regeneration, Wood | Đạo Đồ, Wood, start (c905 keystone_start) |
| Utmost Yang (Dương Cực) | Your hits deal more for each different base element among your slotted arts. | Slotted arts, compile | L5 +6 per element | Cap +30 | Your wards are 30 % weaker | MM | Chaos, five-element arts | Đạo Đồ, Chaos land, Taiji (c79 keystone_yang) |
| Utmost Yin (Âm Cực) | You resist more for each different base element among your slotted arts. | Slotted arts, compile | `resist_pct` +6 per element | Cap +30 | Your hits deal 20 % less | MM | Chaos, five-element, defence | Đạo Đồ, Chaos land, Taiji (c79 keystone_yin) |
| Nirvana (Niết Bàn) | Once per fight, the blow that would kill you leaves you at 30 % health instead. | Lethal hit (event) | Health set to 30 % | Once per fight | Healing taken −30 % (`healing_taken_pct` −30) | MM | Last stand, body, Fire | Đạo Đồ, Fire, mid-land (c901 keystone_mid_a) |
| Fire Lotus (Hỏa Liên) | Your crits apply two more Burn stacks. | Crit event | +2 Burn stacks (rule 9a) | — | Crit damage −30 % (`crit_damage_pct` −30) | MM | Burn, crit | Đạo Đồ, Fire, mid-land (c901 keystone_mid_b) |
| Mountain's Weight (Sơn Nhạc Trọng) | Your hits deal more for each 10 % of maximum health you hold above the foe's. | Both maximum healths, fight start | L5 +4 per 10 % | Cap +32 | Art speed −20 % (`art_speed_pct` −20) | MM | Big health, heavy hitter, Earth | Đạo Đồ, Earth, mid-land (c902 keystone_mid_a) |
| Earthen Armour (Thổ Giáp) | After 3 s without being hit, your body shield refills 10 % a pulse. | Hits taken, pulse | Body shield restored | — | Maximum linh lực −20 % (`linh_luc_pct` −20) | MM | Body shield, body cultivator | Đạo Đồ, Earth, mid-land (c902 keystone_mid_b) |
| Metal Begets Water (Kim Sinh Thủy) | Each hit of a Metal art you land adds one Water buff stack to you. | Hit event | +1 Water buff stack (rule 9a) | 1 a hit | Wood (Mộc) arts you slot deal 50 % less | MM | Metal-Water hybrid, caster | Đạo Đồ, Metal, mid-land (c903 keystone_mid_a) |
| Hundred Refinements (Bách Luyện) | Half your artifact power also counts as attack. | Artifact power, compile | `attack_pct` + 0.5 × `artifact_power_pct` | — | Art speed −20 % (`art_speed_pct` −20) | MM | Artifact, Metal | Đạo Đồ, Metal, mid-land (c903 keystone_mid_b) |
| Water Begets Wood (Thủy Sinh Mộc) | Your Water buff stacks also count as Wood buff stacks. | Water batches (rule 9a) | Counted as Wood too | — | Earth (Thổ) arts you slot deal 50 % less | MM | Water-Wood hybrid, regeneration | Đạo Đồ, Water, mid-land (c904 keystone_mid_a) |
| Returning Wave (Hồi Lãng) | The first hit you take in each fight does you no harm and strikes the foe instead, at full damage. | First hit taken (event) | Damage returned to the foe | Once per fight | Maximum health −15 % (`khi_huyet_pct` −15) | MM | Reflect, evasion, Water | Đạo Đồ, Water, mid-land (c904 keystone_mid_b) |
| Strangling Vines (Đằng Triền) | Each time the foe reaches 5 Wood debuff stacks, it is Slowed Time for 1 s. | Wood batches on the foe (rule 9a) | Slowed Time 1 s | Once per 6 s | Art speed −15 % (`art_speed_pct` −15) | MM | Wood debuff, control | Đạo Đồ, Wood, mid-land (c905 keystone_mid_a) |
| Wood Begets Fire (Mộc Sinh Hỏa) | Your Wood buff stacks also count as Fire buff stacks. | Wood batches (rule 9a) | Counted as Fire too | — | Metal (Kim) arts you slot deal 50 % less | MM | Wood-Fire hybrid | Đạo Đồ, Wood, mid-land (c905 keystone_mid_b) |

**Effects on big pictures** (at most one per picture, on its crown notable; smaller than a keystone, no closing cost)

| Name | Rule | Reads | Payload / action | Limits | Closes | Hosts | Build families | From |
|---|---|---|---|---|---|---|---|---|
| Eruption (Bộc Phát) | Your costly Fire arts (cost share 10 % or more) deal more. | The art's cost share (`costly` tag), compile | L5 +15 on those arts | — | — | MM | Fire caster, big costly arts | Đạo Đồ, Fire F8 Volcano (c105 trident) |
| Wildfire (Dã Hỏa) | When one of your Burn batches runs out, half its stacks rekindle as a new batch. | Batch end (event) | New Burn batch, half the stacks, 2 pulses | Once per batch | — | MM | Burn | Đạo Đồ, Fire F5 Prairie Fire (c53 fleur) |
| Burning Ground (Địa Hỏa) | Your Earth arts leave burning ground: the foe gains 2 Burn stacks. | Earth art hit | Burn +2 stacks | Once per art firing | — | MM | Earth-Fire hybrid | Đạo Đồ, Earth B1 Kiln Hill (c65 hill) |
| Grinding Weight (Trọng Ma) | Your slow arts apply a stack of Slowed Time. | Slow art hit | Slowed Time +1 stack | Once per art firing | — | MM | Earth, control | Đạo Đồ, Earth E5 Millstone (c19 ridge) |
| Thorns (Đảo Thích) | A blocked hit returns a share of its damage to the attacker. | Block event | Physical damage, 30 % of the blocked amount | Once per pulse | — | MM | Block, body | Đạo Đồ, Wood D6 Thorn Hedge (c39 bough) |
| Tide (Thủy Triều) | Your Water damage rises and falls in a 6-pulse cycle. | Fight time | L5 +0 to +20 by the cycle | — | — | MM | Water caster, tempo | Đạo Đồ, Water W3 Moon over the Tide (c17 turning_wave) |
| Reflection (Phản Chiếu) | After you evade, your next art deals more. | Evade event | L5 +15 on the next art | Once per evade | — | MM | Evasion, counter | Đạo Đồ, Water B5 Mirror Lake (c11 pond) |
| Daybreak (Phá Hiểu) | Your first Light hit each fight lays the foe bare (Exposed). | First Light hit | Apply Exposed (3 pulses) | Once per fight | — | MM | Light | Đạo Đồ, Light L4 Dawn (c931 flames_090) |
| First Thunder (Tiên Lôi) | Your first art each fight fires at `cooldown_min`. | Fight start | Move a timer | First firing only | — | MM | Tempo, opener | Đạo Đồ, Thunder T3 Thunder Step (c932 bolt_out_chain) |
| Heaven's Verdict (Thiên Phán) | Your slow Thunder arts deal more against a foe below half health. | Foe health, live | L5 +20 | — | — | MM | Burst, Thunder | Đạo Đồ, Thunder T4 Heaven's Hammer (c932 storm_566) |
| Dark of the Moon (Sóc Ám) | After you evade, your next hit crits. | Evade event | Next hit crits | Once per pulse | — | MM | Evasion, crit | Đạo Đồ, Darkness K3 New Moon (c933 full_moon) |
| Before Heaven (Tiên Thiên) | Your damage and resistance grow with the number of elements your root owns. | Root elements, compile | L5 +4 and `resist_pct` +40 per owned element | Cap 5 elements | — | MM | Chaos root, hybrids | Đạo Đồ, Hub H4 Before Heaven (c79 swirl_arm_01) |

### Authored Effects (world-depth proposals, 2026-11-25)

The world-depth pass authored Effects for the lineage techniques, items and sets that its builds wanted (user
ruling, DECISIONS group 7: proposals now, unpriced, reviewed once later). They are **not copied here**. The authored
source is `design/world/depth/builds/authored/`:

| File | What it holds | Count |
|---|---|---|
| `auth-eff-1.json` (`.md`) | Wishes d1–d25: Effect records in rule 1's shape, with their wires onto techniques, items and sets | 26 Effect records, 43 wires |
| `auth-eff-2.json` (`.md`) | Wishes d27–d49 (d26 dropped with rb-30, group 4): Effect records and status rows | 23 Effect records and 3 status rows (Charmed, Drunk, Asleep), 34 wires; 2 wishes refused |
| `auth-tech.json` (`.md`) | Group (e): techniques and arts, with the DSL words they need (`new_vocab`) | 14 entries (10 arts, 3 Effects, 1 technique), 28 wires; 2 not authored |
| `auth-mod.json` (`.md`) | Group (b): plain Modifier lines (not Effects, rule 3), listed for completeness | 28 entries, 72 wires |
| `WIRED.md` | Which wires were applied to the depth files, the conflicts, and the group 8 cap removals | — |

All of them carry `price: unpriced` and `status: proposal`. They used the 2026-11-25 duel-reading words; the 2026-11-26 rewrite pass moves them to rule 17's current keys (no
positions, one side against one side). They read no environment (rule 18)
and, in the JSON records, carry no internal caps (rule 19; WIRED.md "Group 8 rulings"; some `auth-eff-*.md` summary
rows still quote the old caps, and the JSON is the source). Those that need an engine
feature not yet in rules 5–6 stay proposals until it is added (Combat Open Question 29, `builds/engine-wishes.md`).
The catalogue pass lints them against this GDD and moves the accepted ones into the catalogue (Open Question 13).

### States and Transitions

**An Effect in a fight**

| State | Meaning | Enters when | Leaves when |
|---|---|---|---|
| Idle | Its host is active, but it is not applying | Fight start, or its condition stops holding | Its condition holds, or its event happens |
| Active | Its payload applies (conditional, scaling, rule change) | Condition true at an instant's start | Condition false at a later instant's start |
| Fired | A trigger resolved this instant | Its event, within limits | The instant ends |
| On cooldown | A trigger waits out its own cooldown | It fired | Its cooldown ends (a scheduled wake-up, Combat rule 10) |
| Spent | A once-per-fight Effect has been used | It fired or refused Down | Never in this fight |

**A status on a target:** Applied → Ticking or Cursing (each pulse) → Expired (duration 0), Cleansed, or Ended
(a standing status whose caster could not pay). A recast refreshes unless the record says otherwise.

**A charge with its own timer** (rule 8; was a field Piece, 2026-11-25): Added → Standing → Burnt out (its blows reach
0) or Ended (its timer). (The duel statuses' states are removed with them, 2026-11-26.)

### Interactions with Other Systems

| System | Direction | Data | Interface owner |
|---|---|---|---|
| Modifier System (#40) | in | Catalogue modifiers used as payloads; tag vocabulary | Modifier System |
| Combat (#21) | in / out | Events, instants, guards, the trigger order and budget, the defeat check, results; since 2026-11-25 the duel readings' definitions and numbers (Combat rule 25, Formulas L) and the no-environment rule (rule 26). Out: free hits, refunds, timer moves, Down refusals, Breakdown lines, reported life costs; the reading keys (rule 17; rewritten 2026-11-26, Displace, Root, Pin, Spread, field Pieces and the duel statuses removed) | Combat (timeline, limits, what each reading means); this GDD (the Effects, the keys and statuses) |
| Combat Defence & Healing (#21a) | out | Heals and restores, reservations, ward changes | Combat Defence & Healing (rules); this GDD (sources) |
| Combat Damage Types (#21b) | out | Conditional conversion Effect records (none yet); statuses' damage types | Combat Damage Types (the conversion rules and steps); this GDD (the records) |
| Character Stats (#7), Realms (#8) | in / out | Readable sheet values at compile. Out: reported heart demon, lifespan years, seasons, toxicity, spirit stones, root purity, cultivation base and stage (applied by the caller; rule 10) | Character Stats; Realms |
| Đạo Đồ (#10), The Way (#39), Cultivation Techniques (#9) | out | Keystones, Way nodes and capstones, technique and art Effects | each host |
| Item DB (#13), Talismans (#18), Formations (#17), Alchemy (#15), Spirit Beasts (#19) | out | Named items' Effects, talisman statuses, laid and carried ground Effects, pill Effects, beast Effects. In (2026-11-25): whether the combat diagram is laid (`diagram_laid`, read only) | each host |
| Event Engine (#23), Time & Turn (#4) | in / out | Life Effects (season, place, events); never in a fight (rule 18) | Event Engine |
| NPC Builds | out | Effects marked `npc: true` | NPC Builds |
| Debug Terminal, Game UI (#37) | out | Rule text, `closes`, Breakdown lines, counted-chance meters, status icons | Game UI |

## Formulas

> Effects are unpriced (rule 4), so this section holds only the mechanical rules that need numbers. Trigger
> damage, free hits and the trigger budget are Combat Formulas G; ticks and curse bounds are Combat Formulas F;
> heals and restores are Combat Defence & Healing Formulas E.

### A. Counted chance

The counted_chance formula is defined as:

`meter ← meter + p` at each point where the chance would be rolled ; if `meter ≥ 1`: the event happens and `meter ← meter − 1` ; `meter_0 = counted_start / 1000` (except rule 12's persistent-meter exception `playing-past-the-break`, whose meter carries across fights as life state and whose `p` reads khí vận)

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| p | float, held as per-mille int | 0–1 | the chance's own formula (Combat Formulas C, I; Formulas F), after its caps | The chance that would have been rolled, rounded to the nearest thousandth, half up (0.2875 → 288; re-review EF 10). Fortune does not shift it (except `playing-past-the-break`, whose `p` reads khí vận per rule 12) |
| meter | float, held as per-mille int | 0 to < 2 | calculated, per side, per counted chance | Visible in the Breakdown and the HUD |
| counted_start | int | 0–999 per mille | keystone record | Where the meter starts each fight (default 0; unused by rule 12's `playing-past-the-break`, which persists its meter across fights) |

**Output Range:** over n opportunities, the event happens `floor(counted_start / 1000 + Σ p)` times: the long-run rate
equals the chance to within 0.0005 (the rounding of p), with no variance. No seeded draw is taken. The meter and p are held as whole thousandths
(per-mille integers), so sums are exact: 0.30 is 300, and the meter pays out at 1,000.

**Example:** crit chance 0.30, counted, starting at 0: hits 1–3 add 0.3 each (0.9); hit 4 reaches 1.2, so it crits
and the meter falls to 0.2; hit 7 reaches 1.1 and crits. Over 10 hits there are exactly **3** crits.

### B. Standing status

The standing_status formula is defined as:

`upkeep_n = standing_cost · qi_max_caster` paid by the caster at every pulse while the status runs, before the status ticks ; if the caster cannot pay, or is Down, the status ends at that pulse without ticking

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| standing_cost | float | 0.01–0.10 | status record | Share of the caster's maximum linh lực per pulse |
| qi_max_caster | float | > 0 | Combat Formulas A | The caster's maximum linh lực |

**Output Range:** the status lasts while the caster pays; a cleanse with a matching tag ends it at once.

**Example:** Corpse Rot (`standing_cost` 0.02) on a caster with 172.7 linh lực costs **3.45** per pulse, against the
6.05 per pulse a typical caster regenerates since #44, so regeneration pays it with 2.6 to spare.

### C. The Down step

The down_step order is defined as:

`sides in order, the requesting side first (Combat rule 10); for each side with health ≤ 0 after the instant: (1) refusals in slot order while refusal_budget > 0: first unspent usable one sets health ← 1 (or its named share, e.g. Nirvana's 30 %), decrements refusal_budget, and is Spent ; (2) if still ≤ 0: if an unspent last_act_window applies, it opens once per fight (replacing other last acts and the Down event; the side stays untargetable and inactive while only its named free hits fire; a foe falling within the window makes the fight a draw, else the side is Down when the window ends); otherwise last acts resolve once, in slot order ; (3) a follow-up defeat check judges (1)–(2)'s damage; the side that made the last act cannot refuse again, and a side newly put Down runs (1)–(2) ; (4) wounds that run on are written to the result`

**Variables:**

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| refusal | Effect | once per fight | Effect record | "Refuses Down"; health is set to 1 (or the record's named health share) |
| refusal_budget | int | 1 (default) or 2 ("twice" capstone); hard ceiling 2 | Rule 11 (R5) | Total refusals a side may use in one fight across all its sources combined; once spent, no other refusal fires |
| last act | Effect | once per fight | Effect record | Resolves at Down; its damage is ordinary damage |
| last_act_window | Effect | once per fight | Rule 11 (2026-11-26) | Extended last-act window in seconds; replaces other last acts and the Down event; never extends, no refusal during the window, foe Down within the window ends the fight in a draw |
| follow-up check | step | — | Combat rule 10 | Uses Combat's overkill and draw rules. A Down side keeps its overkill. A last act's damage is added to its target's `damage_in_instant` (Combat Formulas C) whether or not that target is already Down, so a last act wins only if the enemy's overkill share ends larger than its own, and shares within `overkill_epsilon` are a draw (user decisions 2026-11-08 and 2026-11-08b, EF-05) |

**Output Range:** at most one refusal per side per Down, capped by `refusal_budget` (1 per fight by default; 2 only with
a "twice" capstone), each refusal Effect once per fight, and one round of last acts (or one non-extending
`last_act_window`) per Down, so the step always ends.

**Example:** side A is at −12 after an instant. Its Unyielding Breath refuses Down, so A is at 1 and the keystone
is Spent. Next instant A falls to −3. No refusal is left, so A's Parting Curse (a last act) applies its curse to B,
and A is Down.

### D. Element stacks (#44)

The element stack formulas are defined as:

`count(side, element, kind) = Σ live batches`; Burn and Poison tick on `Σ n` of one applier's live batches (Combat Formulas F) ; linear buff and debuff effects are `per_stack · count · (1 + stack_purity_factor · P)` (rule 9a's table, with `stack_effect_pct` also multiplying stack power), while dampened effects (Earth buff Physical dampening, Darkness debuff healing dampening) apply as the divisor `÷ (1 + D / 100)` where `D = per_stack · count · (1 + stack_purity_factor · P)` (strictly positive in `(0, 1]`, never inverting) ; a cleansing ward removes `cleanse_share · stacks` from every debuff batch on its side each pulse ; an art that grants stacks lints at `c_art ≤ lint · (1 − charge)`, where `charge = Σ w_kind · stacks · seconds` per firing, buff and debuff charges simply add (the two-sided discount was removed 2026-11-10: re-measured at 1.00); an art whose `charge` **exceeds 0.6 fails the lint** and is not clipped, so one firing grants at most 40 debuff or 60 buff stack-seconds (build-run suggestion 4c, 2026-11-11). A batch "for the fight" is charged as **60 s** (the fatigue start); the lint compares the capped coefficient **rounded down to 0.01**; a batch below **0.05** stacks is removed (user decisions 2026-11-10, re-review)

| Variable | Type | Range | Source | Description |
|---|---|---|---|---|
| per_stack | float | rule 9a | data file (`element_stacks`) | One stack's effect |
| stack_purity_factor, P | float | 0.002; ≥ 0 (uncapped) | Spiritual Roots rule 8a, Formulas H | Purity multiplier `(1 + stack_purity_factor · P)` on stack power (holder's P for buffs, applier's compile-fixed P for debuffs) |
| cleanse_share | float | 0.25 (0.25–0.5) | ward record | Share of each debuff batch a cleansing ward removes per pulse |
| w_kind | float | buff 0.010, debuff 0.015 per stack-second, the same for every element (user decision 2026-11-10: equal-value stacks) | data file | What one stack held for one second is worth, as a share of the art's damage. The per-stack numbers of rule 9a were fitted so every element meets these (`tools/design/combat_sim/equalfit.py`) |
| lint | float | Combat Formulas C | Combat | The art's damage limit before the charge |

**Output Range:** counts from 0 with no cap; a debuff batch under a cleansing ward falls by `cleanse_share` each
pulse; the charge runs from 0 to 0.6, so an art that grants stacks keeps at least 40 % of its damage.

**Why these weights.** Every element's per-stack numbers were fitted so that a typical kit granting 1 buff stack for
10 s per firing breaks even with the typical build when it pays a 0.010 charge per stack-second, and a kit granting 2
debuff stacks for 6 s per hit breaks even at 0.015 (the foe at 10 % evade, so accuracy and evade stacks act). Debuffs
are worth more per stack-second because they can be cleansed. A kit granting both sides is worth the sum of the two
(re-measured after equalising: factor 1.00 on average, `twosidefit.py`), so the charges add with no discount.

**Slowed Time** (Đạo shared rule R1, 2026-11-11): a slowed timer's remaining time is stretched by
`× (1 + slowed_time_pct × stacks × max(0, 1 − timer_resist_pct / 100))`, stacks capped at 5 (the `max(0, …)` floor
prevents `timer_resist_pct > 100` from inverting a slow into haste; `stop_clock` uses the same floor). Example: 5
stacks, no resistance, a 4 s cooldown becomes 4 × 1.30 = **5.2 s**. A delay (rule 6) moves
`d × 0.5^k × max(0, 1 − timer_resist_pct / 100)` seconds, k the number of earlier delays on the same target inside
`delay_falloff_window` (never negative).

**Example:** a Fire art (cost 0.075, cooldown 4 s, lint 3.55) granting 1 buff stack for 10 s and 2 Burn stacks for
6 s per hit: charge = 0.010 × 10 + 0.015 × 12 = **0.28**, so c_art ≤ 3.55 × 0.72 = **2.55**. A cleansing ward
at 0.25 takes a batch of 8 Burn stacks to 6, then 4.5, then 3.4.

## Edge Cases

> `systems-designer` not consulted for this section — Lean mode. Review manually before production.

**Records**
- **If an Effect's record lacks a field rule 1 requires, or its `rule` is more than one sentence**: review rejects
  it.
- **If an Effect reads a quantity not on the readable list, or uses an action not on the action list**: it is
  rejected until the engine addition is made (rules 5–6).
- **If an Effect grants an unconditional plain number not in the modifier catalogue**: rejected (rule 3).
- **If an Effect's only payload is an unconditional, tag-scoped conversion share**: it is flagged as a `convert_pct`
  modifier, not an Effect (rule 3; AC-EF-58).
- **If a keystone or enabler has an empty or token `closes`**: rejected (rule 14).
- **If an Effect other than a status has no tier, or a keystone or enabler is tiered `minor` or `major`**: rejected (rule 4).
- **If a host slot receives an Effect of a tier the host does not allow there**: rejected; the host GDD's slot
  table decides.
- **If two keystones a host marks as rivals are both taken**: the second cannot be taken.

**In a fight**
- **If a conditional Effect's condition changes mid-instant**: it keeps the state it had at the instant's start
  (rule 8), as Combat's guards do.
- **If triggers would exceed 6 firings, chain depth 2, or the trigger damage budget**: the excess is clipped and
  logged "trigger budget", as Combat Formulas G says.
- **If a trigger sets itself off in its own chain**: it does not fire again in that chain.
- **If a timer move would take an art below `cooldown_min`**: it stops at `cooldown_min`.
- **If a refund would return more than the art cost**: it returns the cost.
- **If an Effect's modifiers pass a cap**: the cap's owner clips them; the Breakdown names the cap.
- **If a counted chance and a rolled chance apply to the same event**: the keystone's counted chance replaces the
  roll for that one chance only; other chances still roll.

**Statuses**
- **If a standing status's caster cannot pay its pulse cost, or is Down**: the status ends at that pulse.
- **If a status is cleansed by a matching tag**: it ends at once and its remaining ticks are lost.
- **If a recast meets a status of the same id**: it refreshes the duration, unless the record says it stacks, the
  stronger wins, or none (then nothing happens).
- **If a curse would pass its Combat bound** (`curse_cost_raise_max`, `curse_drain_raise_max` and the rest): it is
  clipped to the bound.

**Life costs and Down**
- **If an Effect reports a life cost the character cannot pay** (more years than remain, more stones than held):
  the caller applies what it can and reports the shortfall; it never makes the fight's result untrue.
- **If two refusals are ready on one side**: only the first in slot order takes effect at that Down; the other
  stays unspent and may save the side at a later Down in the same fight **only while refusal budget remains** (1 per
  fight by default; 2 only with a "twice" capstone, rule 11, Formulas C, AC-EF-75). Once the refusal budget is spent,
  no other refusal fires.
- **If both sides refuse Down in the same instant**: both are at 1 health and the fight goes on.
- **If a last act's damage downs the other side**: the follow-up check uses Combat's overkill and draw rules, and
  each side keeps its overkill: the last act wins only if the enemy's overkill share is larger.
- **If a last act hits a side that is already Down**: its damage adds to that side's overkill for the instant, so it
  can swing a double knockout (rule 11). Equal shares within `overkill_epsilon` are a draw.
- **If Final Clause, Rime Lock or Soul Wound find two arts tied**: the earlier slot is picked (rule 7).
- **If a status with stacking "none" is recast while it runs**: nothing happens (rule 9).
- **If a status is applied with no hit** (a talisman, a side's laid or carried ground, a trigger) and its rule reads "the applying hit":
  the applying record names the type; Sundered on an all-Soul hit is not applied.
- **If an Effect restores linh lực**: it is not healing, and it is clipped at the usable maximum (rule 6); what is
  lost to a full pool is overflow (rule 5).
- **If a side holds no element stacks and an Effect reads them**: the count is 0.
- **If a cleansing ward and new stacks land in one pulse**: stacks applied between pulses first count at the next
  pulse (Combat rule 10), so the ward removes its share from the batches present at the pulse, before new ones.
- **If Ice stacks would raise art cost past `curse_cost_raise_max`**: they do; that cap binds curses only (rule 9a).
- **If an earlier Burn or Poison group's tick cleanses stacks or adds new batches mid-pulse** (rule 9a, Option B ruling
  #7): `(applier, element)` groups are formed from the debuff list at the start of the element-tick step in
  first-appearance order; each group reads its `Σ n` live when its turn comes, a group reduced to `0` stacks is skipped
  (no tick, no `tick_dealt`/`tick_taken` event, no log row), and batches added mid-step wait until the next pulse.

**Duel readings, environment and caps (new, 2026-11-25)**
- **If an Effect reads a reading word that rule 17 has no key for** ("an ally beside you", "ten paces away", "knocked
  back"): it is rejected like any unlisted read (rule 5); the removed and postponed words of Combat rule 25 are not
  mapped (rewritten 2026-11-26).
- **If a charge's blows reach 0 and its timer ends in the same instant**: it ends once, and Effects reading
  "a charge burns out" fire once.
- **If a body payload names a companion**: it does nothing (companions have no pools, Combat rule 25).
- **If an Effect reads `broken` and the foe was already below 25 % at fight start**: it fires at the first pulse
  (Combat Formulas L, assumption).
- **If an Effect reads the season, the place, terrain, weather or the hour for a fight payload**: review and the lint
  reject it (rule 18). A life Effect with the same read is accepted.
- **If a new piece's count could grow without end and carries neither a decay, a close nor a spending threshold**:
  review flags it (rule 19); engine limits still bound the fight meanwhile.

**NPCs and the LLM Game Master**
- **If an NPC build picks an Effect without `npc: true`**: NPC Builds skips it.
- **If the LLM Game Master proposes an Effect** (#29, parked 2026-11-15; dormant guard): the engine rejects it while Effects are unpriced (rule 15).

## Dependencies

| System | Kind | What this system needs | Status | Lists this system? |
|---|---|---|---|---|
| Modifier System (#40) | Hard | Catalogue modifiers as payloads; tags; since 2026-11-25 the `[companion]` scope for strike payloads, `timer_resist_pct`, and the reading tags of rule 17 in its rule 9 vocabulary | Approved (2026-11-08b / 2026-11-10; synced 2026-11-29) | Yes (rule 17 reading tags & `[companion]` scope registered in Rules 8–9 on 2026-11-29) |
| Combat (#21) | Hard | Instants, guards, trigger order and budget, curse bounds, tick formulas, the defeat check, results; since 2026-11-25 the duel readings and their numbers (rule 25, Formulas L) and the no-environment rule (rule 26) | Approved (2026-11-10; amended 2026-11-25/29; ADR-0001 Accepted) | Yes (rule 9 triggers, rule 7 statuses, Down step, rule 25 cites rule 17) |
| Combat Defence & Healing (#21a) | Hard | Heal and restore rules, reservation, wards, the cleansing ward payload (`cleanse_share`) | Approved (2026-11-10) | Yes |
| Spiritual Roots (#6) | Hard | Purity's stack power (rule 8a, Formulas H) for rule 9a | Implemented; GDD Cross-Review Waived (2026-11-29, 0 blockers) | Yes (rule 8a) |
| Heavenly Tribulation (#22) | Soft | Its waves run the Down step (refusals and last acts) like any fight | Implemented; Approved for rules (2026-11-06; synced 2026-11-29) | Yes (Dependencies note, Combat revision #43) |
| Combat Damage Types (#21b) | Hard | Damage types of statuses; conversion | Approved (2026-11-10; Darkness synced 2026-11-28) | Yes |
| Character Stats (#7), Realms (#8) | Soft | Readable sheet values; applying reported life costs | Implemented; GDD Cross-Review Waived (2026-11-29, 0 blockers) | Yes (`character-stats.md`, `canh-gioi.md`) |
| Đạo Đồ (#10) | Soft (host) | Keystones; its 25 live capabilities move here as Effects | Implemented (frozen v5 map, ADR-0004); GDD Cross-Review Waived (2026-11-29, 0 blockers) | Yes (`dao-do.md`) |
| The Way (#39), Cultivation Techniques (#9) | Soft (hosts) | Nodes, capstones, technique and art Effects | In Review (`#39`, Alpha); Implemented / Cross-Review Waived (`#9`, 2026-11-29) | Yes (`dao.md`, `cong-phap.md`) |
| Item DB (#13), Artifact Refining (#16), Talismans (#18), Formations (#17), Alchemy (#15), Spirit Beasts (#19) | Soft (hosts) | Named-item, life-output refining (`artifact-refining.md`), talisman (*Phù Bảo* exemptions & `Sealing Exhaustion`, `talismans.md`), ground (`formations.md`), pill (`alchemy.md`) and beast/swarm (Cap `#16`/`#17`, `spirit-beasts.md`) Effects | Approved (`#16`, `#17`, `#18`, `#19`); Cross-Review Waived (`#13`, `#15`, 2026-11-29) | Yes (`item-database.md`, `artifact-refining.md`, `talismans.md`, `formations.md`, `alchemy.md`, `spirit-beasts.md`) |
| Progression Edges (#11) | Soft (host) | `safe_failure` (*Bất Diệt Đạo Tâm*) rule-change Effect flag (`safe_failure_tam_ma_mult = 0.5`, `progression-edges.md` Rule 3) | Approved (2026-11-29) | Yes (`progression-edges.md`) |
| Event Engine (#23) | Soft | Life Effects; World DB reads | Implemented; GDD Cross-Review Waived (2026-11-29, 0 blockers) | Yes (`event-engine.md`) |
| NPC Builds (#24) | Soft | `npc: true` Effects; Rule 5d enforces `AC-EF-34` `npc: false` filter | Approved (2026-11-29) | Yes (`npc-builds.md` Rule 5d) |
| NPC Relationships (#46) | Soft | The "has a Dao companion" group condition Effects may test (#46 rule 15a) | Implemented; Approved (2026-11-21; synced 2026-11-29) | Yes (`npc-relationships.md`) |

**Back-link written 2026-11-25** (world-depth rulings): **Item Database** (#13, rules 20g, 22): a full item set is a
new Effect host (the full-set bonus is one hand-written Effect, Item DB Formulas J); rule 20g holds set bonuses to this
GDD's rules 18 and 19 (no environment conditions, no caps inside pieces).

## Visual/Audio Requirements

> `art-director` not consulted — Lean mode; the current client is the text Debug Terminal.

- Every Effect that fires or applies shows its name in the fight log, in its host's colour.
- Statuses show an icon in their damage type's colour (Combat Damage Types, Visual/Audio) with stacks and
  remaining pulses; curses show a broken-chain mark.
- A counted chance shows a meter that fills and flashes when it pays out.
- A refusal of Down has its own beat: a pause line in the log ("refuses to fall") and, later, a sound (Audio,
  #38).

## Game Feel

- **An Effect should read as a sentence and play as a promise.** When "on a crit, shorten your other timers"
  fires, the player should see the timers jump.
- **Keystones should feel like vows.** The tooltip leads with what is given up.
- **Counted chance should feel planned.** The meter makes the next crit something the player can see coming.
- **Refusing Down should be a moment,** used once, remembered.

## UI Requirements

- **Tooltip shape:** name; kind; for keystones and enablers, `closes`; then the one-sentence rule and limits.
- **Filters** by kind and by classification tag, as for modifiers.
- **Fight HUD:** status icons with stacks and pulses; counted-chance meters; Spent marks on once-per-fight
  Effects.
- **Breakdown:** one line per Effect that applied, fired or was clipped, with the reason.
- **Result screen:** reported life costs (rule 10) and wounds that run on (rule 11), each named by the Effect that
  caused it.

> **📌 UX Flag — Effects System**: This system has UI requirements. In Phase 4 (Pre-Production), run `/ux-design`
> for the Effect tooltip, the status HUD and the fight result screen **before** writing epics.

## Cross-References

| This document | References | Value or rule | Use |
|---|---|---|---|
| Rules 1, 3, 6, 15; Starter Effects | modifiers.md rules 1, 6, 8, 9, 16 | Modifier record, L5 only from Effects, scope tags, tag vocabulary, LLM limits | Read |
| Rules 5–8, 11; Formulas B | combat.md rules 6, 9, 10, 13, 15, 16; Formulas A, A2, C, G, I, J | Tags, triggers, instants, guards, the defeat check, timers, seeded draws, Breakdown, maximum linh lực, slots, rolls, trigger budget, companion share | Read |
| Rules 6, 11; Formulas | combat-defence.md rules 5–10, 16–19 (rule 19: a refusal is not healing); Formulas E | Wards, reservation, heals and restores | Read |
| Rules 6, 9; Status Catalogue | combat-damage-types.md rules 1, 4, 6, 7 | Damage types, how a tick meets the defence path, conversion, what passes a shield | Read |
| Rule 9 | combat.md rules 7–8, Formulas F | Statuses, curses, tick formula, curse bounds | Read; the status catalogue moves here |
| Rules 9–12 | overnight `decisions.md` decisions 4, 5, 9, 11 | Life costs, Down, counted chance, standing statuses | Adopted (user decisions 2026-11-07) |
| Rule 10 | combat.md rule 14 | A fight ends with a result, never a consequence | Read |
| Rule 13 | `dao_do_capabilities.json` | The 25 live capabilities | Become keystones (those with a real closing cost) or rule-change Effects in this catalogue |
| Rules 6, 16, 17, 18; Status Catalogue (duel statuses) | combat.md rules 25, 26, Formulas L; design/world/depth/builds/duel-readings.md | The reading definitions, numbers and hooks | Read (2026-11-25) |
| Rule 19 | DECISIONS-2026-11-25.md group 8; builds/authored/WIRED.md "Group 8 rulings" | No caps inside pieces; what bounds each authored piece now | Adopted (2026-11-25) |
| Authored Effects | design/world/depth/builds/authored/ | The world-depth Effect proposals | Pointer; not copied |

## Tuning Knobs

Added 2026-11-08; no value changed. Effects themselves are unpriced (rule 4), so these are the shared limits,
not prices. Safe ranges are design estimates.

| Knob | Default | Safe range | What it tunes | Source |
|---|---|---|---|---|
| `standing_cost` | per status, 0.01–0.10 (Corpse Rot 0.02) | 0.01–0.10 | What a standing status costs its caster each pulse | Formulas B |
| `counted_start` | 0 per mille | 0–999 | Where a counted chance's meter starts | Formulas A |
| Status strengths, durations, stack caps | Status Catalogue | Combat Formulas F's bounds | How hard ticks and curses hit | Status Catalogue |
| Curse bounds (`curse_cost_raise_max`, `curse_drain_raise_max`, `curse_heal_taken_max`; `curse_shred_max` and `curse_soul_shred_max` retired 2026-11-10) | +50 %, +50 %, −50 % | Combat Formulas F | The most a stack of curses can do | Status Catalogue |
| Reapply lockout (Sealed Meridian, Silence) | 2 pulses | 1–3 | How often a lock can be kept up | Status Catalogue |
| Starter limits (per pulse, per fight, cooldowns, caps) | each record | set by eye per Effect | Each Effect's size until the balance pass | Starter Effects |
| Tier allowances per host | each host GDD | each host GDD | How many Effects a build holds | Rule 4 |
| Element stack values | rule 9a's table | ±50 % each | How much a stack does | Rule 9a, Formulas D |
| Batch removal threshold; whole-fight charge horizon | 0.05 stacks; 60 s | 0.01–0.1; 45–75 s | When a thinned batch disappears; how a "for the fight" grant is priced | Formulas D |
| `cleanse_share` | 0.25 per pulse | 0.25–0.5 | How fast a cleansing ward clears debuff piles | Formulas D |
| Stack weights `w_kind` | buff 0.010, debuff 0.015 per stack-second | 0.008–0.012; 0.012–0.018 | What arts pay for granting stacks; refit rule 9a's numbers (`equalfit.py`) when these change | Formulas D |
| Charge cap | 0.6 (above it the art fails the lint, 2026-11-11) | 0.5–0.7 | The least damage an art that grants stacks keeps (the two-sided factor was removed 2026-11-10) | Formulas D |
| `delay_falloff_window` | 3 s | 2–5 s | How fast repeated delays on one target lose strength (R1, 2026-11-11) | Rule 6, Formulas D |
| `slowed_time_pct` | 6 % per stack, 5 stacks | 4–10 % | How much Slowed Time stretches the target's timers | Status Catalogue, Formulas D |
| `curse_duration_max` | 5 pulses | 4–6 | The longest any curse lasts after every duration change (R22) | Status Catalogue |
| `avoid_budget` | 2 per pulse | 1–3 | How many hits a side may avoid each pulse (R6) | Rule 6; Combat Defence & Healing |
| `cull_threshold` | 8 % of maximum health | 5–12 % | When Sát's cull takes a target (R15c) | Rules 6, 11 |
| Refusal budget | 1 per fight; 2 with a "twice" capstone | fixed | How often a side may refuse Down (R5) | Rule 11 |
| Minimum batch length | 2 pulses | 1–3 | The shortest element stack batch (build-run suggestion 4d) | Rule 9a |
| Duel reading knobs (`act_window`, `composed_after`, `pressing_after`, `broken_threshold`, `companion_share`; rewritten 2026-11-26) | Combat Formulas L | Combat Tuning Knobs | What each reading key of rule 17 sees | Combat (owner) |

## Acceptance Criteria

> Drafted by `qa-lead` 2026-11-08. Its gaps are fixed in rules 1, 3, 6 and 11, Formulas A–C, Edge Cases and the
> Burn row. Tests go in `tests/unit/effects/` [Logic] and `tests/integration/effects/` [Integration]; screenshots
> in `production/qa/evidence/` [UI]. Effects are unpriced (rule 4), so nothing here checks price or balance.
> Fixtures come from the Starter Effects and the Status Catalogue unless marked *test fixture*.

**Records and validation**

- **AC-EF-01** [Logic] Rule 1. **GIVEN** the Steady Breath record with each rule-1 field it must state removed in turn (including `tier`, `npc` and its read's read time; `closes` is for keystones and enablers only, and events need no read time), plus a copy whose `rule` is two sentences, **WHEN** validated, **THEN** each copy is rejected with an error naming the record and the field, and the intact record is accepted.
- **AC-EF-02** [Logic] Rule 2. **GIVEN** two copies of Steady Breath that differ only in `kind`, **WHEN** the same seeded fight runs with each, **THEN** the logs and results are identical.
- **AC-EF-03** [Logic] Rule 3. **GIVEN** an Effect whose unconditional payload names a stat not in the Modifier System's Stat List, or an operation that stat does not allow, **WHEN** validated, **THEN** it is rejected. **GIVEN** No Ward's +25 `body_shield_pct`, **THEN** it is accepted.
- **AC-EF-04** [Logic] Rule 4. **GIVEN** a record with `price` other than `unpriced`, or with a W, weight or budget field, **THEN** it is rejected. **AND** a search of Effect data and the Effects code finds no W value and no price-check call. **GIVEN** a keystone tiered `minor`, or a `major` Effect placed in a host slot that allows only `minor`, **THEN** it is rejected.
- **AC-EF-05** [Logic] Rule 5. **GIVEN** a read not on the readable list, or a read with no read time, **THEN** the record is rejected. **GIVEN** Gorged (live), **WHEN** 5 % of maximum health is restored partway through an instant, **THEN** the next hit in that instant gets L5 +5.
- **AC-EF-06** [Logic] Rule 6. **GIVEN** a record using an action not on the action list, **THEN** it is rejected until the action is added.
- **AC-EF-07** [Integration] Rule 6, paying in health. **GIVEN** Blood Casting, linh lực 10 and an art cost of 25, **WHEN** the art fires, **THEN** linh lực goes to 0 and health drops by exactly 15, with no resistance, ward or shield applied, and nothing counts it as damage or healing (Blood Drinker and Gorged are untouched). **WHEN** that takes health to 0 or below, **THEN** the Down step runs, and a ready refusal may save the side.
- **AC-EF-08** [Integration] Rule 6, delaying an enemy timer. **GIVEN** Soul Wound, **WHEN** a soul art lands, **THEN** the enemy's next ready art is delayed by 0.5 s; a second soul hit inside `soul_lockout` delays nothing.

**Engine limits (rule 7) and timing (rule 8)**

- **AC-EF-09** [Logic] **GIVEN** a chain event → trigger → trigger → trigger, **THEN** the third-level trigger does not fire and is logged. **GIVEN** 8 eligible firings for one side between two pulses, **THEN** 6 fire and 2 are dropped and logged "trigger cap" (`trig_cap`; "trigger budget" is the damage clip of AC-EF-10, Combat Formulas G).
- **AC-EF-10** [Logic] Combat Formulas G (restated by the Combat revision #43). **GIVEN** six free hits of 2.30 (13.81 in total) against FX-T with the Common Ward, and 13.34 direct damage since the last pulse, **THEN** 6.67 (0.5 × 13.34) is applied and "trigger budget" is logged.
- **AC-EF-11** [Logic] **GIVEN** Echo with its chance forced to 1 (*test fixture*), **WHEN** an art hits, **THEN** exactly one free hit follows, and it does not fire Echo again in that chain.
- **AC-EF-12** [Integration] **GIVEN** Effect modifiers raising the crit sum to 0.62, **THEN** Combat applies 0.50, and the Breakdown names the Effect and the crit cap.
- **AC-EF-13** [Logic] **GIVEN** a fixed seed, **WHEN** the same fight runs twice, **THEN** the logs are byte-identical. **GIVEN** a chance of exactly 0 or 1, **THEN** the seeded stream does not advance.
- **AC-EF-14** [Integration] **GIVEN** a fight where Effects apply, fire and are clipped, **THEN** each event writes one Breakdown line naming the Effect and what it did, and an Effect that does nothing writes none.
- **AC-EF-15** [Logic] Rule 8. **GIVEN** Steady Breath at 55 % linh lực when an instant starts, **WHEN** linh lực falls to 40 % during it, **THEN** every hit in that instant gets L5 +12, and none in the next instant does.

**Statuses (rule 9, Formulas B, catalogue)**

- **AC-EF-16** [Logic] Rule 9. **GIVEN** a status missing its damage type (tick) or rule (curse), or missing duration, stacking, cleanse tags or tags, or a status with a number (such as Stagnation, 1 % dampened per stack) but no strength, **THEN** it is rejected. **GIVEN** Sealed Meridian, Silence, Off Guard or Bound with no strength, **THEN** each is accepted. **GIVEN** Sealed Meridian recast while it runs, **THEN** nothing happens. **GIVEN** Exposed recast, **THEN** its duration refreshes and it does not stack.
- **AC-EF-17** [Logic] Rule 9. **GIVEN** a status with no duration that lacks a `standing_cost` or a cleanse tag, **THEN** it is rejected.
- **AC-EF-18** [Logic] Formulas B. **GIVEN** a standing status with `standing_cost` 0.03 (*test fixture*) on a caster with `qi_max` 172.7, **THEN** upkeep is 5.181 per pulse (shown 5.2), paid before it ticks. **WHEN** the caster cannot pay, or is Down, **THEN** it ends that pulse without ticking. **WHEN** a matching cleanse lands, **THEN** it ends at once and its remaining ticks are lost.
- **AC-EF-19** [Logic] Burn (Fire's debuff, #44). **GIVEN** a batch of 2 Burn stacks for 6 s and a second batch of 3 for 4 s on one target, **THEN** the count is 5, the first batch's timer is not refreshed, the count is 2 after 4 s and 0 after 6 s, and while both batches live the target takes one Burn tick a pulse, on 5 stacks (Option B, user decision 2026-12-01).
- **AC-EF-20** [Logic] Poison (Wood's debuff, #44). **GIVEN** 40 Poison stacks in several batches, **THEN** all 40 count (no cap), each tick is Chaos, and it passes ward and body shields.
- **AC-EF-21** [Logic] Bleed. **GIVEN** stacks applied at pulse 0 and pulse 2, **THEN** the first expires after pulse 4 and the second ticks until pulse 6.
- **AC-EF-22** [Logic] Rime Lock (#44). **GIVEN** Rime Lock and a target with 9 of your Ice stacks, **WHEN** a 10th lands, **THEN** its art with the least time left is delayed by 1 s, at most once per 4 pulses per target. **GIVEN** a status record named Frostbite or Shock, **THEN** load rejects it as retired.
- **AC-EF-23** [Logic] Silence. **GIVEN** a Silence naming `ward`, `basic` or `escape`, **THEN** it is rejected. **WHEN** a Silence is reapplied within 2 pulses of ending, **THEN** it fails and is logged.
- **AC-EF-24** [Logic] Sundered and Exposed. **GIVEN** 3 Sundered stacks (−450 points) and Exposed (−100 points) on a part with R 448, **THEN** R is −102 and the part is multiplied by 2.02 (no shred cap, no floor; Combat Defence & Healing rule 3). **GIVEN** 2 Slackened Soul stacks on soul resistance 20, **THEN** it is −10 (no floor).
- **AC-EF-25** [Logic] Corpse Rot. **GIVEN** the loaded catalogue, **THEN** Corpse Rot is the only status with no duration. **GIVEN** Corpse Rot and Poison on one target, **THEN** they never merge, and neither is capped per tick or per pulse.
- **AC-EF-26** [Logic] Qi Disruption. **GIVEN** 3 stacks whose ticks pass 5 % of the target's `qi_max`, **THEN** linh lực loses the full amount (no cap since #44) and health loses nothing. **GIVEN** Force resistance 20 points, `no_default_ward`, and full ward and body shields, **THEN** each tick is divided by 1.20 and both shields are unchanged.

**Life costs, Down and counted chance (rules 10–12, Formulas A and C)**

- **AC-EF-27** [Integration] Rule 10. **GIVEN** Heart Demon's Blade with heart demon 50 before the fight, **THEN** the payload is L5 +20. **WHEN** the side wins, **THEN** the result reports +1 heart demon while the sheet still reads 50, and it reads 51 only after the caller applies the result. **GIVEN** a kill with no Effect that adds heart demon, **THEN** none is reported.
- **AC-EF-28** [Logic] Formulas C. **GIVEN** side A at −12 after an instant, holding Unyielding Breath and Final Clause, **THEN** A is set to 1 and Unyielding Breath is Spent. **WHEN** A later falls to −3, **THEN** no refusal fires, Final Clause fires A's longest-cooldown art at no cost, its damage enters a follow-up check using Combat's overkill and draw rules, and A is Down without a second refusal. **GIVEN** A Down with overkill share 0.20 and B standing at 4 with `health_max` 100, **WHEN** A's last act deals 44, **THEN** B's share is 0.40 and A wins; **WHEN** it deals 14, B's share is 0.10 and B wins; **WHEN** the last act deals 24, B's share is 0.20, equal to A's within `overkill_epsilon`, so it is a draw. **GIVEN** both sides Down in one instant, `health_max` 100 on each, B the requesting side with no last act, A at overkill share 0.20 and B at −10 (share 0.10), **THEN** B's step resolves first, and A's last act of 20 adds to B's overkill: B's share is 0.30 against A's 0.20, so A wins.
- **AC-EF-29** [Logic] Rule 11. **GIVEN** two refusals ready on one side, **THEN** only the first in slot order fires at that Down; at a later Down the second fires only if refusal budget remains (1 per fight by default, so it does not fire unless a "twice" capstone raises the budget to 2; see AC-EF-75). **GIVEN** both sides going Down in one instant, each holding a refusal with budget left, **THEN** both are at 1 and the fight continues. **GIVEN** a last act that puts side B Down, **THEN** B may use its own unspent refusal if its refusal budget remains.
- **AC-EF-30** [Logic] Formulas A. **GIVEN** Called Blow with crit chance 0.30 (300 per mille) and the meter at 0, **WHEN** 10 hits land, **THEN** hits 4, 7 and 10 crit (exactly 3), the meter reads 0 after hit 10, and no seeded draw is consumed.
- **AC-EF-31** [Logic] Rule 12. **GIVEN** counted chance on an Effect that is not a keystone, or one keystone counting two chances, **THEN** the record is rejected. **GIVEN** Called Blow and Echo together, **THEN** crits are counted and Echo still rolls.

**Hosts, closes and NPCs (rules 13–15)**

- **AC-EF-32** [Logic] Rule 13. **GIVEN** an Effect attached to a host type missing from its `hosts`, or an enabler listing `affix`, **THEN** it is rejected. **GIVEN** a keystone taken, **WHEN** its host's rival keystone is chosen, **THEN** the second cannot be taken.
- **AC-EF-33** [Logic] Rule 14. **GIVEN** a keystone or enabler whose `closes` is empty, "—" or "none", **THEN** it is rejected.
- **AC-EF-34** [Integration] Rule 15. **GIVEN** NPC Builds choosing from the catalogue, **THEN** it never picks an Effect with `npc: false`. **GIVEN** the LLM Game Master (#29, parked 2026-11-15; dormant guard) proposing an Effect, **THEN** the engine rejects it, while a modifier grant is accepted.

**Starter Effects as fixtures**

- **AC-EF-35** [Logic] Flowing Water. **GIVEN** 4 crits in one pulse, **THEN** timers move 3 times and the 4th is logged as clipped. **GIVEN** an art whose next firing would come sooner than `cooldown_min` after its last, **THEN** the move stops at `cooldown_min`.
- **AC-EF-36** [Logic] Echo. **WHEN** validated, **THEN** chance × `c_trig` = 0.125 and it is accepted; a *test fixture* with 0.8 × 0.8 = 0.64 is rejected.
- **AC-EF-37** [Logic] Blood Drinker. **GIVEN** a direct hit removing 200 health, **THEN** 12 is restored (no decay or cap since #44); ticks and trigger hits restore 0; every case restores 0 under `no_heal`.
- **AC-EF-38** [Logic] Iron Skin Renewed (#44). **GIVEN** `health_max` 1,000 with 30 already healed this pulse, **WHEN** it fires at t = 40, **THEN** the body shield regains its full 20 (no heal cap, no decay); under `no_heal` it regains 0.
- **AC-EF-39** [Integration] Burning Lifespan. **GIVEN** a realm base lifespan L (*test fixture*), **WHEN** it fires, **THEN** the result reports 0.02 · L years lost on a win and on a loss alike, and age does not change during the fight.
- **AC-EF-40** [Integration] No Ward. The two flags now exist (Combat Defence & Healing rule 5, re-review CD 11). **GIVEN** No Ward, **THEN** there is no default ward, ward and soul-ward arts cannot be slotted, and `body_shield_pct` is +25.
- **AC-EF-41** [Logic] Called Blow. **GIVEN** a crit sum of 0.50 and a fortune modifier, **THEN** the counted p is 0.35, and adding or removing fortune leaves it unchanged.
- **AC-EF-42** [Logic] Elemental Fist. **GIVEN** a Fire root, **THEN** the basic attack takes Fire-element-scoped damage modifiers, and its resistance is still Physical: a defender with Fire resistance 0.5 and Physical 0 takes unreduced damage.
- **AC-EF-43** [Integration] Seal of Full Payment. **GIVEN** 1,000 carried stones, **THEN** linh lực pays for nothing and stones spent are reported, not deducted mid-fight; a knockout reports a 100-stone loss to the winner; NPC Builds never picks it.
- **AC-EF-44** [Logic] L5 payloads. **GIVEN** a `damage_more` L5 modifier on a source that is not an Effect, **THEN** it is rejected (Modifier System rule 6); Kindled Wound's L5 +15 is accepted. **GIVEN** a `ward_more` W5 or `body_more` B5 modifier on a source that is not an Effect, **THEN** it is rejected the same way (2026-11-11).
- **AC-EF-48** [Logic] Spillover (#44). **GIVEN** a tick of 12 after resistance, **THEN** the target also loses 3 linh lực, with no second resistance step and no burn cap. **GIVEN** a Qi Disruption tick of 7 and Spillover burns of 6 in one pulse, **THEN** 13 comes off and nothing is clipped.
- **AC-EF-49** [Logic] Water Table (ward payment event; restore linh lực). **GIVEN** the enemy's drain wards paying 20 against your hits and your pool 5 below your usable maximum, **THEN** you regain 5 (not 6), it is not healing, and your linh lực never regenerates.
- **AC-EF-50** [Logic] Beast Soul Union (multiply a share; reconciled with `spirit-beasts.md` Rule 11 & `AC-SB-13`). **GIVEN** a sole companion whose base share is `0.40`, **THEN** its `c_comp` is `0.80`. **GIVEN** `0.60`, **THEN** `1.20` is **not** clipped (`c_comp_cap` removed in `spirit-beasts.md` F3/F5; sole Insect Swarm doubles `c_swarm_base` only while `payload_scale` stays `1×`). Its closing cost emits unified `StatSheet` `"bonus_slots": -1` (via `StatSheet._add_capability_mods()`) and `"max_companions": 1` (enforced in `BuildFileCompiler` & `fight.py`, `AC-EF-62`).
- **AC-EF-51** [Logic] Formation Within a Formation (raise a cap). **GIVEN** a formation maximum of level 5, **THEN** level 7 may be laid, and its upkeep for levels 6 and 7 is doubled.
- **AC-EF-52** [Logic] Strange Pill Reborn (change a life output). **GIVEN** a failed brew and a seeded life stream, **THEN** over seeds 1–10,000 the share that yields a lesser pill is between 0.28 and 0.32, the same seed always gives the same result, and a fight's stream is untouched.
- **AC-EF-53** [Logic] Talisman Sleeve (add a slot). **GIVEN** a talisman with a guard, **THEN** it takes no art slot; a second such talisman does.
- **AC-EF-54** [Logic] Measured Stroke (skip a roll; an art's authored record). **GIVEN** an art with an authored cooldown of 20 s, **THEN** no evade or crit roll is drawn and the seeded stream does not advance; at 19.9 s, both rolls happen.
- **AC-EF-55** [Logic] First Move (waive a cost). **GIVEN** a pool of 5 and a first art costing 25, **THEN** it fires, the pool stays 5, and drain wards see no dip.
- **AC-EF-56** [Integration] Soul Leaves the Body (death in an event; change a life output). **GIVEN** an event that would kill the character, **THEN** they survive at 5 % vitality, the result reports one stage lost, and a second death in the same realm kills.
- **AC-EF-57** [Integration] Great Essence-Draining Art (stage read before the fight; rule 10). **GIVEN** a stage whose span is S cultivation base (*test fixture*), **WHEN** the side knocks out a cultivator, **THEN** the result reports +0.05 · S base and +2 heart demon, the sheet is unchanged until the caller applies it, and a creature knockout reports nothing.
- **AC-EF-58** [Logic] Rule 3 (re-review EF-01). **GIVEN** an Effect record whose only payload is an unconditional, tag-scoped conversion share, **WHEN** the lint runs, **THEN** it is flagged as a `convert_pct` modifier, not an Effect.
- **AC-EF-59** [Logic] Paid in Advance (forbid a slot kind). **GIVEN** Paid in Advance and a loadout with a sword art in a slot, **WHEN** compiled, **THEN** it is rejected and names the art; a loadout of talismans, wards and the escape art compiles.
- **AC-EF-60** [Logic] Blood Casting with Withering (shared floor). **GIVEN** Blood Casting (−50 % healing taken) and Withering (−50 %) on one side and a heal of 100, **THEN** 50 is received, not 0 and not 25, and the Breakdown names the floor.
- **AC-EF-61** [Logic] Glass Meridians (scale a pool). **GIVEN** a body shield pool of 200 before the keystone, **THEN** it is 100 with it, and maximum health is 25 % lower.
- **AC-EF-62** [Logic] Beast Soul Union (forbid a companion). **GIVEN** two companions in the loadout, **WHEN** compiled, **THEN** it is rejected and names the second.
- **AC-EF-63** [Logic] Rule 9a, batches. **GIVEN** an art granting 1 Fire buff stack for 10 s fired at t 1, 3 and 5, **THEN** the count is 1, 2, 3 at t 5 and falls to 0 at t 15, and Fire damage dealt is +3.6 % at t 6.
- **AC-EF-64** [Logic] Rule 9a, no cap. **GIVEN** 250 Water buff stacks, **THEN** maximum linh lực is +125 % and the regeneration bonus +6.25 pp before Combat's diminishing returns; nothing is clipped. **GIVEN** 120 Thunder buff stacks on a side with crit chance 0.1, **THEN** crit chance stops at `crit_chance_cap`.
- **AC-EF-65** [Logic] Rule 9a, Ice past the curse cap. **GIVEN** Heavy Breath at +50 % and 30 Ice stacks on a side, **THEN** its art costs are ×1.5 × 2.17, and the log names both.
- **AC-EF-66** [Logic] Rule 9a, element tag. **GIVEN** a Metal-tagged art whose Physical is converted to Fire, granting stacks, **THEN** it grants Metal stacks, not Fire. **GIVEN** a record granting Chaos or Light stacks, **THEN** load rejects it. **GIVEN** Darkness (Ám) stacks (Shadow Veil / Shadow Erosion, 2026-11-28), **THEN** 10 buff stacks at purity 0 add +8.5 pp evade (clamped at `evade_cap` and zeroed by `no_evade`), 10 debuff stacks multiply Chaos and Soul damage taken (direct Chaos, `dark`/`wood` Chaos arts, converted-to-Chaos parts, Chaos ticks, direct Soul, `soul_part`, and unreflected `soul_hit` health and linh lực losses) by `1.34` while leaving Physical and Fire unchanged, and 10 debuff stacks divide healing received (heal arts, health regeneration, leech; bypassed by `ignore_taken`) by `1.50` — strictly positive at any stack count without inverting to damage.
- **AC-EF-67** [Logic] Rule 9a, debuff ticks. **GIVEN** a Burn batch applied while the applier has +40 % Fire damage, **WHEN** the bonus later drops, **THEN** the next tick uses the new value; the stack power does not change in a fight (user decision 2026-12-01).
- **AC-EF-68** [Logic] Formulas D, cleansing ward. **GIVEN** `cleanse_share` 0.25 and a Burn batch of 8, **THEN** it is 6, 4.5 and 3.375 after three pulses; a batch below 0.05 stacks is removed. **GIVEN** a cleanse art removing 5 stacks against batches of 3 (older) and 4, **THEN** the older is gone and the newer holds 2. **GIVEN** an element-wide cleanse, **THEN** every debuff batch of that element is removed and other elements stay.
- **AC-EF-69** [Config/Data] Formulas D, lint. **GIVEN** a Fire art with cost 0.075, cooldown 4 s, 1 buff stack for 10 s and 2 Burn stacks for 6 s per hit, **THEN** its charge is 0.28 and c_art 2.55 passes, 2.56 fails (the lint rounds 2.556 down to 0.01). **GIVEN** an art whose charge would exceed 0.6, **THEN** the lint rejects the art (not clipped; see AC-EF-80). **GIVEN** an art granting no stacks, **THEN** its charge is 0.
- **AC-EF-70** [Logic] Rule 5, overflow. **GIVEN** a full pool and regeneration of 6.05, **THEN** the overflow event carries 6.05 and Still Water restores `6.05 / 2 = 3.025` health (displayed `3.02` at 2 decimals, half-to-even) with no cap. **GIVEN** a pool 2 short of full, **THEN** overflow is 4.05.

**Added 2026-11-11 (Đạo shared rules and build-run suggestions)**

- **AC-EF-71** [Logic] Delay falloff. **GIVEN** three 1 s delays on the same foe art within 3 s and `timer_resist_pct` 0, **THEN** the art moves 1 s, 0.5 s and 0.25 s. **GIVEN** `timer_resist_pct` 20, **THEN** the first delay moves 0.8 s.
- **AC-EF-72** [Logic] Slowed Time. **GIVEN** 5 stacks on a foe whose art has a 4 s cooldown, **THEN** its timer runs 5.2 s. **GIVEN** a 6th stack, **THEN** the stretch stays 1.30 and every stack's duration refreshes.
- **AC-EF-73** [Logic] Strip and steal. **GIVEN** a foe with Fire buff batches of 2 (older) and 4 stacks and `strip_buff(3, fire)`, **THEN** the 2-stack batch is removed and the other falls to 3. **GIVEN** the steal variant, **THEN** the owner gains a 3-stack Fire buff batch with the time the removed stacks had left. **GIVEN** a second strip from the same source in the same pulse, **THEN** nothing is removed and the Breakdown says why.
- **AC-EF-74** [Logic] Consume. **GIVEN** a foe with 6 Ice debuff stacks and `consume(ice, foe, 10)`, **THEN** 6 are removed and the payload reads 6.
- **AC-EF-75** [Logic] Refusal budget. **GIVEN** a side with two refusal Effects and no "twice" capstone, **WHEN** it goes Down twice, **THEN** the first Down is refused and the second is not. **GIVEN** a "twice" capstone, **THEN** both are refused and a third is not.
- **AC-EF-76** [Logic] Cull. **GIVEN** a foe at 7 % health with refusal budget left and a cull source at 8 %, **THEN** the foe is saved at 1 health; **WHEN** the next defeat check runs, **THEN** it is culled and goes Down.
- **AC-EF-77** [Logic] Curse clamp. **GIVEN** a 4-pulse curse lengthened by 2 pulses, **THEN** it lasts 5. **GIVEN** a 3-pulse curse halved, **THEN** it lasts 1.
- **AC-EF-78** [Logic] Granted stacks. **GIVEN** an art granting a debuff batch, **THEN** no value is drawn from the seeded stream for it. **GIVEN** a batch authored at 1 pulse, **THEN** it lasts 2.
- **AC-EF-79** [Logic] Held payload. **GIVEN** a held payload banked by a trigger, **THEN** it is spent on the owner's next event of the named kind and writes a "spent" line. **GIVEN** a payload still banked at fight end, **THEN** a "lost" line is written and nothing applies.
- **AC-EF-80** [Logic] Lint. **GIVEN** an art whose stack charge is 0.61, **THEN** the lint fails it. **GIVEN** 0.60, **THEN** it passes with `c_art ≤ lint × 0.40`.

**Added 2026-11-25 (duel readings, no environment, no caps inside pieces)**

- **AC-EF-81** [Logic] Rule 17, the keys (rewritten 2026-11-26). **GIVEN** a record reading each rule 17 key with its listed read time, **THEN** it is accepted. **GIVEN** a record reading `composed` live as a condition, a removed key (`at_range`, `rooted`, `field_pieces`), a postponed key (`allies`, `alone`) or a reading word with no key ("ten paces away"), **THEN** it is rejected and the error names the read. The truth tables of the keys themselves are Combat's AC-CB-94 to AC-CB-100.
- **AC-EF-82** [Logic] Rule 17, payload routing (rewritten 2026-11-26). **GIVEN** a side with one companion and an Effect granting "you and your companions" +10 % damage and +20 % art speed, and a 10 % heal, **THEN** you are healed 10 % once, your hits get +10 % and the companion's +5 %, and your art speed rises 20 % and the companion's timer speed 10 % (through the `[companion]` scope).
- **AC-EF-83** *Removed 2026-11-26* (Displace and Planted, no spatial fight).
- **AC-EF-84** *Removed 2026-11-26* (Root and Pin, no spatial fight).
- **AC-EF-85** [Logic] Rule 8, charges with their own timers (rewritten 2026-11-26). **GIVEN** a charge added with 3 blows and a 10 s timer, **WHEN** 3 foe hits land on you within 4 s, **THEN** it burns out at the third hit's instant and the counter drops by 1 from the next instant. **GIVEN** no foe hit lands, **THEN** it ends at 10.000 s. **GIVEN** a foe hit that you evade, **THEN** no blow wears off.
- **AC-EF-86** [Config/Data] Rule 18. **GIVEN** the shipped Effect and status data, **WHEN** the lint runs, **THEN** it reports how many records it checked and rejects by name any fight Effect whose reads, condition, count or payload names terrain, biome, ground (other than the side's own laid or carried ground), weather, place, time of day or season. **GIVEN** a test fight Effect reading "at night", **THEN** it is rejected; **GIVEN** a life Effect reading the season, **THEN** it is accepted.
- **AC-EF-87** [Config/Data] Rule 19. **GIVEN** a test record dated after 2026-11-25 whose `limits` field holds a cap on its own count or store ("to 30 %"), **WHEN** the record lint runs, **THEN** it reports a rule 19 finding naming the record and the field. **GIVEN** the same record with a decay by a share per second, a close, or a threshold its payoff spends instead, **THEN** no finding is reported. **GIVEN** a "once a second" rate limit, **THEN** no finding is reported. **GIVEN** the Starter and Đạo Đồ records written before 2026-11-25, **THEN** the lint lists their caps in a separate report section and fails nothing (Open Question 12).
- **AC-EF-88** [Logic] Rule 9a, one tick per applier (Option B, user decision 2026-12-01). **GIVEN** Burn batches of 2 and 3 stacks from A and 4 from B on one target, **THEN** each pulse logs two Burn ticks, A's on 5 stacks and B's on 4, in the order their first batches stand in the list; the summed damage equals the per-batch sum within 1e-9; tick_dealt fires once for A and once for B; **GIVEN** an earlier tick in the pulse cleanses a group to 0, **THEN** that group does not tick.
- **AC-EF-89** [Logic] Rule 9a, identical-grant storage merge (Option A, user decision 2026-12-01). **GIVEN** two adjacent positive-stack grants (`n > 0`) on the same track (buff or debuff) with identical element, source, expiry, length, stack power and (for debuffs) mark/source tags, and no debuff exclusion guard active, **THEN** the second grant merges into the newest batch (`n1 + n2`) with identical fight results and logs. **GIVEN** grants that differ in element, source, expiry, length, mark or source tags (rule 9b, e.g. `talisman` vs plain), or a non-adjacent matching batch, **THEN** they stay separate batches. **GIVEN** identical debuff grants where (1) either batch has fractional stacks, (2) the target carries a cleansing ward (`cleanse_share > 0`), (3) either side listens to `batch_ended`, or (4) either side guards the element with Embers Never Die (`swap_buff`), **THEN** the grants stay separate batches.
- **AC-EF-90** [Logic] Embers Feed the Hearth (Starter Effects; Option B, user decision 2026-12-01). **GIVEN** a fighter with Embers Feed the Hearth and 1 Burn batch or 5 separate Burn batches from the same applier ticking on the foe in a pulse, **THEN** `tick_dealt` fires once for Fire that pulse and the applier regains `0.8 %` of its maximum linh lực once that pulse (clipped at usable maximum), regardless of Burn batch count.

**Data and UI**

- **AC-EF-45** [Config/Data] **GIVEN** the shipped Effect and status data, **WHEN** the smoke check's lint runs, **THEN** every Effect other than a status has all rule-1 fields with `price: unpriced` and a valid `tier` (statuses carry none), every Effect's `domain` and `tags` match the Domain and tags rule and use only tags in the shared vocabulary (Modifier System rule 9), every keystone and enabler has a non-empty `closes`, every tick has a damage type and every curse a rule; it reports how many records it checked, and any failure names the record.
- **AC-EF-46** [UI] **GIVEN** the tooltips for No Ward and for Seal of Full Payment, **THEN** `closes` appears above the payload; one screenshot each is kept in `production/qa/evidence/`.
- **AC-EF-47** [UI] **GIVEN** a fight with Called Blow, **THEN** the HUD meter is visible, fills on each hit and flashes on payout; screenshots before and at a payout are kept in `production/qa/evidence/`.

## Open Questions

| # | Question | Owner | Resolve by |
|---|---|---|---|
| 1 | **How Effects get priced** (plan agreed 2026-11-08). Not by formula: an Effect's value depends on the build. At the end of the project, once the fight engine and content exist: (a) run reference builds against reference enemies with and without each Effect in `tools/balance/` (autoplay bot, NPC cohort, the overnight fight calculator), deterministic and logged; (b) convert the change in time-to-kill and survival to W, using +1 % increased damage as the yardstick; (c) take the value to the builds that want the Effect, not an average across all builds; (d) fix only outliers that break the macro targets (player edge about 0.70; one realm up wins, two realms up about half the time, never three). Until then tiers bound builds, designers size by eye, and the LLM Game Master grants no Effect | user + systems-designer | Balance pass |
| 2 | ~~Combat Formulas F's curse bounds need restating for the new defence: add `curse_heal_taken_max` 0.5, `curse_soul_shred_max` 0.30 and a reapply lockout; restate `curse_shred_max` as resistance points across Sundered and Exposed; retire or remap `curse_pass_raise_max` (no ward pass any more)~~ **Done 2026-11-08:** restated in Combat Formulas F by the Combat revision (#43): `curse_heal_taken_max` 0.50, `curse_soul_shred_max` 30 pp, `curse_reapply_lockout` 2 pulses, `curse_shred_max` on resistance, `curse_pass_raise_max` retired | user + systems-designer | Combat revision (#43) |
| 3 | Closed 2026-11-08: Combat Defence & Healing rule 5 now defines `cannot_slot_wards` and `no_default_ward` (re-review EF 16, CD 11) | — | Closed |
| 4 | Which of the 25 live capabilities close nothing (about 12) and become rule changes, and where each sits in the redesigned tree | user | Đạo Đồ redesign |
| 5 | About 30 inventory Effects are deferred, not rejected (Five Phases Cycle, Sheathed Blade, Against the Heavens, Home Ground, Standing Array, Seeing Eye, Soul Pressure, Mirror Ward, Spirit Severing, Focused Mind, Empty Hand, One Root, Heaven's Favour and others). Revisit at the tree rework and as Combat keys arrive | game-designer | Đạo Đồ redesign |
| 6 | The Way, techniques and items will add most Effects. Each new one follows rule 1's record and rules 5–7's limits; a build session should check this catalogue before inventing a piece | user | Way and technique design |
| 7 | Rerolling a chance (Heaven's Favour) needs a new action; decide whether rerolls exist at all next to counted chance | user | When a reroll piece is wanted |
| 8 | Register this GDD's entities: the status catalogue's new curse bounds, `counted_chance`, `standing_status` and the Down step. **Done:** all are in `design/registry/entities.yaml` (checked 2026-11-08); `counted_chance`'s output range is corrected to `floor(counted_start / 1000 + Σ p)` (re-review EF 17) | user | Done |
| 9 | Two ways to pay in health, kept on purpose (re-review EF 15): Blood Casting can put you Down, while Combat's `body_cost_share` never takes health below 1. Record the difference in the Combat revision (#43) | user + systems-designer | Combat revision (#43) |
| 10 | **Closed 2026-11-29 (Group-2 backfill):** Talismans (`talismans.md`), Formations (`formations.md`), Alchemy (`alchemy.md`), Spirit Beasts (`spirit-beasts.md`), the Event Engine (`event-engine.md`) and NPC Builds (`npc-builds.md`, Rule 5d `AC-EF-34` `npc: false` filter) all now have GDDs and cross-reference this GDD | — | Closed |
| 11 | **Balance-pass watch item (EF-05, accepted 2026-11-08c).** Stacked Physical → Chaos `convert_pct` has no cap below 100 %. About 7 notables at +15 pp turn all Physical into Chaos, which passes body shields. Accepted as a slightly OP build. Measure it in the Open Question 1 pass; fix only if it breaks the macro targets | user + systems-designer | Balance pass |
| 12 | **Records with internal caps written before rule 19** (2026-11-25). Starter and Đạo Đồ Effects with a cap inside the piece (for example Before Heaven's "Cap 5 elements", the Scaling example's old "to +12 %") and original lineage counts the wishes did not author (Plant the Stele's three, Walk Slowly's 8, Army-Breaker's momentum cap; WIRED.md "What stays") are not rewritten. At the balance pass, decide for each whether it becomes a close or a decay, or stays as a threshold | user + systems-designer | Balance pass |
| 13 | **The authored Effects** (`design/world/depth/builds/authored/`: 49 Effect records, 3 status rows, 3 technique Effects, 10 arts, 1 technique) wait on the catalogue pass: lint each against rules 1–7 and 17–19, add the engine features they need first (Combat Open Question 29), and resolve WIRED.md's "Still open" items (an art id that does not exist yet, two texts that read one clause two ways) | catalogue pass | Content pass |
| 14 | **Engine wishes that change this GDD's rules.** `builds/engine-wishes.md` asks for an "element batch runs out" event, against R20 ("a batch expired is not an event"; the Starter Effect Wildfire already reads "batch end"); a status flag `holds_caster` and a `delay_immune` state flag (a second carve-out from rule 6's Move a timer, beside Planted); `convert_tick_to_heal`; and `upkeep` on self-counters, the close rule 19 relies on for standing field Pieces. Each needs a rule here before any Effect uses it (rule 6: the action list is closed). **Answered 2026-11-26** (user): `holds_caster` (Status Catalogue), `delay_immune`, `convert_tick_to_heal`, `stop_clock`, self-counter `upkeep` and `burn_pill` (rule 6) are in, and a batch expiring is an event (rule 5, R20 amended) | user, gameplay-programmer | The combat port |
| 15 | ~~Can Displaced, Rooted and Pinned be cleansed?~~ **Moot 2026-11-26**: those statuses are removed (no spatial fight, Combat rule 25) | — | — |
