# Character Stats

> **Status**: In Review (design-review 2026-11-10: NEEDS REVISION, 4 blocking; answers and fixes applied the same day, see `reviews/character-stats-review-2026-11-10.md`; confirming re-review 2026-11-10 (NEEDS REVISION) answered and fixed the same day, see `reviews/character-stats-rereview-2026-11-10.md`).
> **Creative Director Review (CD-GDD-ALIGN)**: skipped (Lean mode)
> **Author**: user + Claude
> **Last Updated**: 2026-11-29 (`#16`, `#18`, `#19`, `#20` Approved back-links: `presence_price` deprecated by `#43`/`#20` F1, craft & companion stat keys/labels synced, Approved deps updated); 2026-11-10 (re-review fixes); 2026-11-09 (#44 part 5: stat keys; accepted 2026-11-10)
> **Last Verified**: 2026-11-10
> **Implements Pillar**: Pillar 2 (Every Number Is Bounded and Visible), Pillar 3 (Power Is Built, Not Given); touches Pillar 1 (Your Dao, Your Name)
> **Amended 2026-11-25** (user rulings, world-depth pass: `design/world/depth/DECISIONS-2026-11-25.md` group 12): a talent's grade is shown from its effective value, with the base grade beside it (rule 5, Formula B, AC-CS-08).
> **Amended 2026-11-29** (`#16`, `#18`, `#19`, `#20` Approved back-links): `presence_price` deprecated/superseded by Regional Economy (`#43`) `shop_price` and Market (`#20`) F1 `market_retail_modifiers` (`entities.yaml:237`); live craft, companion, and Tier-1 retail stat keys/labels synced (rule 15, Formulas H, Parameter keys, Dependencies, Cross-References, AC-CS-44).

## Summary

Character Stats is the numeric identity of every cultivator. It covers:
- **Innate talents:** six, rolled at birth on 1–100, graded Lower to Heavenly, and
  changed only by capped pills and events.
- **State:** toxicity, heart demon and vitality, which rise and fall each season.
- **Derived values:** divine sense, vitality, spiritual power and the combat power realm
  term, each scaled by realm and stage.

Every bonus from every system lands on one stat sheet with its source, so any number can
be explained. This GDD owns the stat keys, their units and precision, and each
character's capability set.

> **Quick reference** — Layer: `Core` · Priority: `MVP` · Key deps: `Spiritual Roots (Linh Căn), Sim Core, Config`

## Overview

Character Stats is the numeric identity of every cultivator, the player and every NPC
alike. It has three layers.

- **Innate talent (thiên phú).** Six talents rolled at birth on 1–100: comprehension (ngộ
  tính), physique (căn cốt), soul strength (thần hồn), fortune (khí vận), Dao heart (đạo
  tâm) and presence (mị lực). Each is graded from Lower (Hạ) to Heavenly (Thiên). The
  spiritual root (linh căn) sits beside them, but Spiritual Roots owns its rules. Talents
  change only through rare, capped effects: a talent pill limited to a few uses per life,
  or an event.
- **State.** What changes every season: cultivation base (tu vi), age against lifespan
  (thọ nguyên), vitality (khí huyết), pill toxicity (đan độc), heart demon (tâm ma) and
  spirit stones (linh thạch).
- **Derived values.** What the first two produce: divine sense (thần thức), maximum
  vitality, spiritual power (linh lực) and the realm term of combat power (chiến lực). Each
  is a realm base × the stage multiplier × talent and modifiers.

Every modifier from anywhere (root variants and generating pairs, the Đạo Đồ and
its capabilities, the cultivation technique, magic treasures, consumables and tools,
destiny perks, formations, craft mastery) lands on one stat sheet with its source, so any
total can be explained. Craft mastery (đạo nghệ) levels sit alongside, rise only by
practice, and may add modifiers on their own craft keys (rule 12).

The system exists because every other system speaks through it. It owns the stat keys,
their units and meaning, and the character's capability set. It never decides when stats
rise (Realms & Bottlenecks does) or what a node gives (the Đạo Đồ does). It carries
two pillars:
- **Pillar 3:** talent is the hand you are dealt, and power is what you build with it.
- **Pillar 2:** every number on the sheet has a visible breakdown.

## Detailed Design

This section documents the system as built in the debug terminal, plus the contracts
Realms & Bottlenecks and the Đạo Đồ rely on. Open Question 6 lists what is specified
here but not built yet.

### Core Rules

**Innate talent (thiên phú)**

1. **The six talents.** Values are integers.

   | Talent | Key | Drives |
   |---|---|---|
   | Comprehension (ngộ tính) | `ngo_tinh` | Cultivation speed, learning techniques, technique strength, enlightenment (đốn ngộ), recipes, pill-attempt breakthrough chance |
   | Physique (căn cốt) | `can_cot` | Maximum vitality, body cultivation |
   | Soul strength (thần hồn) | `than_hon` | Divine sense: magic treasure control, detection, formation complexity |
   | Fortune (khí vận) | `khi_van` | Lucky encounters (kỳ ngộ), rare finds, crafting crits, the ceiling of LLM-invented rewards |
   | Dao heart (đạo tâm) | `dao_tam` | Resisting qi deviation; pill-attempt breakthrough chance |
   | Presence (mị lực) | `mi_luc` | NPC attitude, prices, what people share |

2. **Birth.**
   - **Fated birth (Thiên Định):** each talent is rolled from N(`roll.mean`, `roll.sd`),
     rounded and clamped to 1–100.
   - **Self-made birth (Tự Định):** the player sets each talent freely in 1–100 (values
     outside are rejected at input), and achievements are off.
   - An origin may adjust one talent at birth (for example a wandering cultivator gets
     +5 fortune), clamped to 1–100.
3. **Grades.** A talent's base value falls in a grade band: Lower (Hạ) 1–30, Middle
   (Trung) 31–60, Upper (Thượng) 61–85, Supreme (Cực phẩm) 86–99, Heavenly (Thiên) 100.
4. **Permanent change.** The base value changes only through:
   - a talent pill: an effect of type `stat`, limited per life by the recipe's
     `max_uses`; its gain is Formulas D's `talent_gain`;
   - an event effect inside the Event Engine's budget.

   The base value stays clamped to 1–100. Climbing realms never changes it. Root
   variants give modifiers, not base changes.
5. **Effective talent.** Effective value = base + the stat sheet's flat modifiers on that
   talent's key, clamped to 1–150. Every rule that reads a talent reads the effective
   value. ~~The grade shown is the base value's grade.~~ **Amended 2026-11-25** (user ruling, world-depth group 12;
   NPC Traits Open Question 16): the grade shown is the **effective value's grade, with the base grade beside it**
   when they differ, e.g. **"Upper (base Middle, Genius +20)"**: comprehension base 45 (Middle) with `quick_minded`
   tier 3 reads 65 (Upper). The bracket names the base grade and each NPC Traits talent tier on that talent by its
   tier name and add; other flats (gear, tree) sit in the Breakdown. When both grades are the same, the grade shows
   alone. An effective value above 100 grades as Heavenly (Thiên), the top band. Display only: no rule's input
   changes, since every rule already reads the effective value. Applies to the person card (`design/ux/person.md`)
   and the character sheet (`design/ux/character-sheet.md`, C3 Thiên phú).

**State**

6. **State values.** Each is a number held on the character:

   | Value | Range | Owner of its rules |
   |---|---|---|
   | Cultivation base (tu vi) | ≥ 0 | Realms & Bottlenecks |
   | Age | years, +0.25 per season, and #23's burn (Realms rule 18) | Time & Turn |
   | Vitality (khí huyết, current) | a fraction of maximum, above 0 and up to 1.0 while alive (rule 9) | this GDD |
   | Pill toxicity (đan độc) | 0–100, decimal | this GDD |
   | Heart demon (tâm ma) | 0–100, decimal | this GDD |
   | Spirit stones (linh thạch) | integer ≥ 0 | Market |
| Craft mastery (đạo nghệ) | per craft, `skills[id]` = {level, xp}: level an integer from 0 (untrained) to the craft's `max_level` (Alchemy 9), xp ≥ 0. Level n + 1 costs `xp_per_level` × (n + 1) | this GDD stores it; each craft sets its `max_level`, xp and what a level does |

7. **Pill toxicity.**
   - **Gain:** each pill adds its toxicity × (1 − `dan_doc_resist_pct` ÷ 100), with the factor clamped to 0.1–2.0, so negative resistance (a penalty)
     raises the gain.
   - **Effects:** it slows cultivation and weakens pills, unless `dan_doc_no_penalty` is
     held (Formulas).
   - **Decay** each season: the natural rate + Water (Thủy) purity × k + `dan_doc_decay`.
8. **Heart demon.**
   - **Gains:**
     - each failed breakthrough (+15, Realms & Bottlenecks);
     - events;
     - capability #9's +2 per knockout of a cultivator.

     Every gain is reduced by `tam_ma_resist_pct`, with the factor clamped to 0.1–2.0, so negative resistance (a penalty)
     raises the gain.
   - **Knockouts add none** (user decision, 2026-11-04). The only knockout-based gain is
     capability #9's +2, and only while #9 is held.
   - **Decay:** `tam_ma_natural_decay` per season (0.25, set by Realms & Bottlenecks).
     Calming pills and events can lower it further.
   - **Effects:** see the thresholds table under States and Transitions.
9. **Vitality.**
   - **Losses:** failed breakthroughs (40 % of maximum), mission wounds, event effects, and a fight's end
     vitality, which Combat writes.
   - **The floor:** a failed breakthrough, a mission wound or a fight stops at 5 %
     (`vitality_floor`). A vitality-loss event effect has no floor.
   - **Fatal event:** a vitality-loss event effect that brings vitality to 0 or below is a
     fatal event, and the character dies. Capability #5 can survive it (the Đạo Đồ's
     catalogue).
   - **Recovery:** `injury_recovery_frac_per_season` of maximum each season.
   - A great breakthrough refills it.
   - A qi deviation sets it to the 5 % floor (Realms & Bottlenecks rule 10).

9a. **Life readables** (Đạo shared rule R13, user decisions 2026-11-11). Values a life gathers that Effects may read
    at compile (Effects rule 5). This GDD stores the counters; the systems named own how they change.

    | Readable | Range | Who changes it |
    |---|---|---|
    | Kill count, win streak, higher-realm knockouts this life | integers ≥ 0; the streak resets on a loss | Combat's result, applied by the caller |
    | Grudges, oaths, kindness, debts | per person, from the World Database | World Database, Event Engine |
    | Merit (công đức), incense (hương hỏa), renown (danh vọng) | ≥ 0 | events, sects, deeds |
    | Blood Purity, Calamity Marks, Soul charges, Tipsiness | each with a range set by its Way | the Way that grants it (Huyết, Kiếp, Hồn, Tửu) |
    | Dao Heart | the effective `dao_tam` talent (rule 5), not a new resource | rule 4 |
    | World time and season | — | Time & Turn |

    The foe's tags `demonic`, `ghost` and `undead` are profile tags (Combat rule 18), not character stats; they are
    listed for completeness. **Per life:** every counter starts at 0 for a new character, except what a Luân Hồi or
    Sư piece passes on (Đạo shared rule R15a). **No ceiling on life-earned power** (user decision 2026-11-11):
    permanent bonuses Effects build from these readables have no shared cap; each Effect's own cap is the limit.

**Derived values**

10. **The four realm-scaled values.** Each takes the realm's multiplier and the stage
    multiplier from Realms & Bottlenecks, ×1.00 to ×1.45:
    - **Divine sense** (thần thức) = effective soul strength × per point × realm
      multiplier × stage multiplier × (1 + `than_thuc_pct`).
    - **Maximum vitality** = effective physique × per point × realm multiplier × stage
      multiplier × (1 + `khi_huyet_pct`).
    - **Spiritual power** (linh lực) = realm base × stage multiplier × technique power ×
      (1 + `linh_luc_pct`).
    - **The realm term of combat power** = the realm's power base × stage multiplier.
      Combat owns everything else in combat power.
11. **Element-driven multipliers**, as built: herb growth (Wood [Mộc] purity), field
    plots (Earth [Thổ]), pill-toxicity decay (Water [Thủy]) and mission income (Metal
    [Kim]). Herb growth and mission income multiply the purity term by the stat term;
    field plots and toxicity decay add them (Formulas G). Spiritual Roots owns the
    purities.

**The stat sheet**

12. **Modifiers.** Every bonus or penalty is a modifier {source, stat, value}. There are
    twelve source kinds:
    - root variants (biến dị linh căn: purity-scaled role lines, Formulas G);
    - Spiritual Roots generating pairs (`cultivation_speed_pct` +3 each, Formulas I);
    - Đạo Đồ Dao marks and capabilities;
    - the active cultivation technique;
    - equipped magic treasures (artifact-local keys excluded: Combat applies them);
    - Item DB consumables and tools (fertilisers, timed pill effects), while they act;
    - destiny perks;
    - formations;
    - craft mastery (đạo nghệ): a craft's mastery level may add sheet modifiers on its
      own craft keys. Spirit Fields mastery adds `herb_growth_pct` (cross-GDD review 04f,
      C2); the curve belongs to the craft's system (Spirit Herbs & Spirit Fields, system
      14, for this one: Linh Điền mastery, xp from growth years in plots, `design/gdd/spirit-herbs.md` F4), and the mastery level itself stays in this GDD;
    - the Way (Đạo): stat lines and Effects on its notables (`dao.md` rules 3 and 4);
    - `tribulation_tempered`: the survivor's lasting buff (`thien-kiep.md`);
    - `quest_boon`: a quest's lasting gain (`quests.md` Formulas D).

    Element stack power (`1 + stack_purity_factor × P`, Spiritual Roots Formulas H) is a root term inside the stack
    rule, not a sheet modifier; the sheet key `stack_effect_pct` multiplies on top of it.

    The sheet keeps every modifier with its source, so `explain` can show any total.
13. **Stacking.**
    - Values of the same key **add**.
    - A `_pct` key then applies once, as × (1 + total ÷ 100).
    - A flag key (`unit: flag`) is on when its total is above 0.
    - Talent keys add flat to the effective talent (rule 5).
    - `cultivation_speed_per_element_pct` is multiplied by the root's base element count and
      added to the `cultivation_speed_pct` total before the single multiplier, as built.
    - `lifespan_years` and `lifespan_pct` stack by these rules; Realms & Bottlenecks owns
      the lifespan formula (its rule 14): (realm lifespan + the lifespan bonus, curved
      by rule 14 below and Formulas I) × (1 + `lifespan_pct` ÷ 100).
14. **Curves and caps.** The Đạo Đồ's Dao marks' summed `breakthrough_chance` follows that system's curve,
    `k · ln(1 + Σ / k)` with `tree_breakthrough_k` (8 pp; Đạo Đồ Formulas F, replacing the 8 pp clamp on
    2026-11-10). It is applied to the tree's modifiers only, and the sheet shows the curve line. Other sources of the
    same key are not curved by it. The summed per-attempt extras that `breakthrough_chance`
    joins (pill quality, comprehension, Dao heart, the tree's share, the Chaos variant's line, event bonuses; destiny
    perks excluded) also meet Realms & Bottlenecks' q-extras ceiling in its Formulas C,
    which Realms owns and sets; this GDD does not define its value.
    - **Character-wide bonus curves** (user decision 2026-11-10, "no caps", replacing the 2026-11-04 ceilings). Three
      totals slow down instead of stopping (Formulas I): herb growth and the lifespan bonus follow `k · ln(1 + Σ⁺ / k)`
      with k the old ceiling's value, and `alchemy_success` dampens the brew's failure chance. They feed breakthrough
      odds through pill supply (Realms Formulas D), so the curves keep small bonuses close to the old limits
      (`herb_growth_pct` 10, the lifespan bonus 15 % of the realm's base lifespan) and let large stacks keep paying a
      little; Realms reads the curves and re-calibrates first, then this GDD retunes only the curve scales, not the
      form (user decision 2026-11-10, review D4). The
      lifespan bonus is lifespan pill years plus every `lifespan_years` modifier. An
      equipped treasure's lifespan is its `lifespan_years` modifier and is counted once,
      inside that sum; there is no separate treasure term.
    - **Penalties apply after the curve** (user decision 2026-11-04, fourth-pass review).
      The curve bends only the sum of the positive modifiers; the negative ones are
      added afterwards: total = curve(Σ positive) + Σ negative. Each modifier is
      sorted by its own sign, so a source with a bonus and a penalty on the same key
      feeds both sums. Bonus therefore never absorbs a penalty: a +60 source with a −20 penalty gives
      10 · ln 7 − 20 = −0.5, not 10 · ln(1 + 40 / 10) = 16.1.
    - **A negative `alchemy_success` total does nothing past zero** (user decision 2026-11-10, review D3): the
      dampened sum is floored at 0 (Modifier System rule 6a), so penalties cancel bonuses but never raise the failure
      chance. `alchemy_success` is a dampened (`D`) stat in the Stat List. *(Synced 2026-11-29: `refining_success`
      [`#16` Rule 10], `talisman_success` [`#18` Rule 7], and `taming_chance` [`#19` Rule 11, superseding
      `taming_success`] use the same `D` failure-chance divider `fail ÷ (1 + max(0, total) / 100)` in their own craft
      formulas.)*
    - **A negative lifespan bonus is allowed** (no earlier rule bounded it). It lowers the
      cap below the realm's base lifespan. A change the player makes that would put the
      cap at or below the character's age needs Realms rule 14's confirmation; a loss
      without a player choice follows Realms' Edge Case for it.
    - **What is curved.** A root term is a purity factor inside a formula, and
      it never enters the sheet; every sheet modifier on a curve key is curved,
      whatever its source. So the root terms (Wood's herb growth and
      Earth's plots, Formulas G; Fire's brew success, +0.25 pp per purity point, in
      Realms Formulas D and owned by Alchemy) are not curved. Nor are `field_plots`
      (no upper bound since 2026-11-10, `max_plots` removed; a deliberate build lever: extra plots can beat the
      breakthrough odds, and Realms' targets assume none (user decision 2026-11-04)) or
      `lifespan_pct` (bounded below). Alchemy's own brew-success terms are not sheet
      modifiers, so they are not capped either: Đan Đạo level (+6 pp per level, up to 54 pp
      at level 9) and comprehension (+0.1 pp per point) sit in Alchemy's base brew success,
      which Realms' p_brew0 carries. The sheet shows each curve as a line (Σ⁺ → its curved value). A variant's role
      lines are sheet modifiers, not root terms; none of the eight sits on a curve key. Any source of `lifespan_years`
      or `herb_growth_pct` counts under its curve (user decisions 2026-11-04, cross-GDD
      reviews W10 and 04f, B1).
    - **`lifespan_pct` sources and bound** (user decision 2026-11-05; reconciled 2026-11-28 for v5 Đạo Đồ). Two
      exact-scale (`rule 4`) perk/keystone sources sit inside this **+45** data bound: the destiny perk Thọ Nguyên
      Dư Dả (`tho_nguyen`, +20) and the live v5 tree's sole `lifespan_pct` keystone, Sun That Never Sets (Bất Lạc
      Nhật, `#8995`, +6.6 — replacing the placeholder Wood keystone Vạn Cổ Trường Thanh +25; total **+26.6 ≤ +45**).
      This is a bound on exact-scale perk and keystone data, not a runtime clamp: a new perk or keystone source must
      fit inside +45 or reopen this decision (Open Question 7). The filled v5 Đạo Đồ content pass (2026-11-19) also
      placed **158** purity-scaled small and notable `lifespan_pct` lines across the tree (`131` small/notable
      remaining in `assets/data/dao_do_map.json` after `content-decisions.md` #34's `breakthrough_spread` converted
      26 lifespan notables into `breakthrough_chance`); those small/notable lines sit outside the perk-and-keystone
      bound (reported to the user 2026-11-19; AC-CS-56, Open Question 7).
15. **Stat keys.** This GDD owns every key, its unit and its meaning. Units:
    - `pct`: percentage points, so 1 = +1 %;
    - `flat`: a plain number;
    - `years`;
    - `flag`: on/off;
    - `points`: resistance and penetration counted in points (`resist_pct`, `resist_pen_pct`: damage ÷ (1 + R/100),
      no cap; Combat Defence & Healing rule 3), so 1 point is not 1 pp; and layer points for `damage_more`.

    Precision follows the Đạo Đồ's Formulas F: 0.1 for `pct` keys, `points` keys (`resist_pct`,
    `resist_pen_pct`, `damage_more`), `stealth` and `lifespan_years`; 0.01 for the six talent keys (`ngo_tinh`, `can_cot`,
    `than_hon`, `khi_van`, `dao_tam`, `mi_luc`), `dan_doc_decay`, `density_bonus`, and the two regeneration keys
    `health_regen_pct` and `linh_luc_regen_pct` (Modifier System re-review MD 16, 2026-11-08); 0.001 for the three
    linh lực-on-event keys (#44); 0.01 for `basic_coef_add` and `art_coef_add`; 1 for `stack_grant`, `free_slots`, `field_plots`,
    `alchemy_yield`, `artifact_slots`, `talisman_stock`, `beast_slots`, `bonus_slots`, `block_rating`, `convert_pct`
    (whole pp; user decision 2026-11-08b, DT-10) and flags, as in the registry's `stat_precision_grid` (with
    `character_stat_labels.json` `precision_overrides` `"artifact_slots": 1`, `"beast_slots": 1`, `"bonus_slots": 1`,
    and `"talisman_stock": 1`; v5 Đạo Đồ content keys such as `refine_grade_chance`, `taming_chance`, `talisman_power_pct`,
    `companion_power_pct`, `companion_speed_pct`, and `companion_health_pct` retain their `0.01` `precision_overrides`).
    **`field_plots`, `artifact_slots`, `talisman_stock`, `beast_slots`, and `bonus_slots` are integers** (precision `1`, `precision_overrides: 1`; all `field_plots` sources, including Spirit Herbs' `plots_per_field_level` from the Linh Điền field work, are strictly integers, and off-grid fractional values fail validation per AC-CS-34).

    | Group | Keys (unit) |
    |---|---|
    | Cultivation | `cultivation_speed_pct`, `cultivation_speed_per_element_pct` (pct, × the root's base element count), `density_bonus` (flat qi density), `breakthrough_chance` (pct, pill attempts only) |
    | Combat | `attack_pct`, `defense_pct` (ward strength: Combat Formulas D), `khi_huyet_pct`, `linh_luc_pct`, `than_thuc_pct`, `artifact_power_pct` (pct); artifact-local: `artifact_attack_pct`, `artifact_defense_pct`, `element_affinity_pct` (pct, applied by Combat only; `than_thuc_cost_pct` retired 2026-11-13, Item DB rule 11); `single_artifact` (flag); `artifact_slots` (flat, integer, rare: Item DB rule 11; `#16` Artifact Refining Rule 9 Cap `#3` `+1` slot, `precision_overrides: 1`); fight rolls and sustain (added by the Combat GDD 2026-11-06): `crit_chance_pct`, `crit_damage_pct`, `evade_pct`, `accuracy_pct`, `pierce_pct`, `art_cost_pct`, `linh_luc_regen_pct`, `status_resist_pct`, `ward_efficiency_pct`, `soul_res_pct` (pct); `body_guard_pct` retired (Combat revision #43); the rest of Combat's Parameter keys (consistency C14, added 2026-11-09): `art_speed_pct`, `x_soul`, `escape_pct`, `resist_pct` and `resist_pen_pct` (points), `body_shield_pct`, `recharge_delay_pct`, `cast_ward_duration_pct`, `status_duration_taken_pct`, `health_regen_pct`, `healing_pct`, `healing_taken_pct`, `reserve_eff_pct` (pct); `block_rating`, `convert_pct`, `damage_more` (layer points), `bonus_slots` (flat, integer, `CHARACTER_MODS.out_of_fight`, `character_stat_labels.json` `{"name": "art slots", "unit": "flat"}`, `precision_overrides` `"bonus_slots": 1`, written by `StatSheet._add_capability_mods()` for `#19` Cap `#17` `−1`), `bonus_ward_slots` (flat); Combat economy revision #44 (2026-11-09): `linh_luc_regen_inc_pct`, `health_regen_inc_pct`, `art_cost_health_pct`, `leech_linh_luc_pct`, `leech_health_pct` (pct); `linh_luc_on_hit_pct`, `linh_luc_on_crit_pct`, `linh_luc_on_kill_pct` (pp of maximum linh lực per event); element stack keys `stack_effect_pct`, `stack_duration_pct` (pct) and `stack_grant` (flat, integer), each scoped by element (Effects System rule 9a); Đạo shared rules and build-run suggestions (2026-11-11, synced with `#19` Rule 11 on 2026-11-29): `opening_haste_pct`, `basic_speed_pct`, `companion_speed_pct` (`I`, pct, `CHARACTER_MODS.passive`), `timer_resist_pct`, `curse_effect_pct`, `ward_bill_pct`, `companion_health_pct` (`I`, pct, `CHARACTER_MODS.out_of_fight`, UI label `"Companion Vitality / Endurance"` in `character_stat_labels.json` — strictly out-of-combat attrition/injury/loyalty mitigation & growth/breeding boost), `companion_power_pct` (multiplicative `I`, pct, `CHARACTER_MODS.passive`, runtime `comp.c × max(0.0, 1.0 + mod("companion_power") / 100.0)`), `status_duration_pct` (pct); `free_slots` (flat, integer, keyed by kind: talisman, artifact_active, escape, pill, feint); `basic_coef_add`, `art_coef_add` (flat coefficient; `art_coef_add` is an Effect payload only) |
    | Toxicity and heart demon | `tam_ma_resist_pct`, `dan_doc_resist_pct`, `pill_effect_pct` (pct); `dan_doc_decay` (flat per season); `dan_doc_no_penalty`, `safe_failure` (flag); `qi_deviation_pct` (pct: the qi deviation chance is × (1 + total ÷ 100); +100 doubles it) |
    | Lifespan | `lifespan_years` (years), `lifespan_pct` (pct) |
    | Crafts and economy | `alchemy_success` (`D`, pct, dampened: rule 14), `refining_success` (`D`, pct, failure-divider: `#16` Rule 10; `character_stat_labels.json` label flagged for rename from `"luyện khí success"` to `Khí Đạo`/`Luyện Bảo`), `refine_grade_chance` (`F (pp)`, flat, `W = 1.5`: `#16` Rule 10), `talisman_success` (`D`, pct, failure-divider: `#18` Rule 7), `talisman_power_pct` (`I`, pct: `#18` Rule 7), `talisman_keep_pct` (`F (pp)`, dampened preservation: `#18` Rule 7), `talisman_stock` (`F, rare`, flat, integer, `+1` per-fight use cap on normal combat talismans: `#18` Rule 7), `talisman_ink_pct` (`I`, pct, lower=better: `#18` Rule 7), `taming_chance` (`D`, flat/pp, failure-divider, `CHARACTER_MODS.out_of_fight`, live key superseding draft `taming_success`: `#19` Rule 11), `beast_slots` (`F, rare`, flat, integer, `CHARACTER_MODS.out_of_fight`, `character_stat_labels.json` `{"name": "beast slots", "unit": "flat"}`, `precision_overrides` `"beast_slots": 1`: `#19` Rule 11), `swarm_control_pct` (`I`, pct, `CHARACTER_MODS.out_of_fight`, `character_stat_labels.json` `{"name": "swarm control budget", "unit": "pct"}`: `#19` Rule 11), `formation_power_pct`, `herb_growth_pct`, `mission_income_pct`, `formation_upkeep_pct` (pct); `buy_price_pct` (`I`, pct, lower=better) and `sell_price_pct` (`I`, pct, higher=better) — strictly scoped to Tier-1 finished retail stalls + `#30` Tier-1 finished haggle only (`#20` Rule 6 & F1, universal bounds `0.56`/`1.32`); `alchemy_yield` (flat pills); `field_plots` (flat, integer) |
    | World | `travel_speed_pct`, `co_duyen_pct` (pct); `stealth` (flat) |
    | Talents | `ngo_tinh`, `can_cot`, `than_hon`, `khi_van`, `dao_tam`, `mi_luc` (flat, onto the effective talent) |

    `resist_cap_pct` is retired (resistance has no cap since 2026-11-10). A Stat List key still marked Pending in the
    Modifier System is reserved here and validated once its owner leaves Pending. A key not in this table is rejected
    by data validation, and an LLM-written fill is
    repaired (the Đạo Đồ's validator). The six talent keys display by their
    `character_attributes.json` names; `character_stat_labels.json` gives their unit.

**Capabilities**

16. **The capability set.** Each character, player or NPC, holds a set of capability ids
    (`capabilities`).
    - Only the Đạo Đồ adds to it, when a capability notable is opened. The add
      function is reachable only from the Đạo Đồ's grant, enforced by the API
      shape and code review.
    - Host systems read it.
    - It is saved with the character.
    - An NPC's simplified `npc_effect` is applied by its host, as the Đạo Đồ
      specifies.
17. **#4 Blood Commands Spirit (Huyết Ngự Linh), hosted here:**
    - spiritual power gains 20 % of maximum vitality, as a sheet line;
    - while current vitality is below 30 %, an `attack_pct` −20 modifier is on the sheet.
18. **#25 Heart Demon Turned to Strength (Tâm Ma Hóa Lực), hosted here:**
    - while heart demon is above 50, the sheet adds `attack_pct` = heart demon ÷ 2;
    - it always adds `qi_deviation_pct` +100, which doubles the qi deviation chance.
19. **#2 Divided Divine Sense (Thần Thức Phân Hóa), sheet line hosted here:** it adds
    `than_thuc_pct` +20 (`params.than_thuc_pct`) as a sheet line. Its extra magic treasure
    slot belongs to the treasure host.

**What the player cannot do:**
- raise a talent's base value above 100 or permanently by more than the pills' use
  limits;
- raise talents by climbing;
- edit the capability set directly;
- carry modifiers from a magic treasure that isn't equipped.

### States and Transitions

The character is Alive or Dead. Death comes from old age, a fatal qi deviation or a fatal
event (rule 9). Realms & Bottlenecks and Time & Turn own the first two triggers.

Heart demon has thresholds rather than states:

| Heart demon | What it means |
|---|---|
| below 20 | Calm |
| 20 and above | Heart demon intrusion events become eligible (`requires_tam_ma` 20, as built) |
| above 20 | The Nascent Soul condition fails (it holds at ≤ 20) |
| above 50 | Capability #25 adds attack |
| 90 and above | A qi deviation after a failed breakthrough kills |

Vitality bands, for display and the Advisor:
- full: 100 %;
- injured: below 50 %;
- critical: below 30 %, where capability #4 adds its −20 % attack;
- floor: 5 %, after a failed breakthrough or a mission wound (rule 9).

### Interactions with Other Systems

Spiritual Roots, Realms & Bottlenecks, Cultivation Techniques, the Đạo Đồ, the Way, the Item Database,
Combat (with Combat Defence & Healing and Combat Damage Types), the Modifier System, the Effects System, Heavenly
Tribulation, Quests, Artifact Refining (`#16`, Approved), Talismans (`#18`, Approved), Spirit Beasts & Spirit
Insects (`#19`, Approved), and Market & Spirit Stone Economy (`#20`, Approved) have GDDs. Any remaining
unwritten interfaces are provisional.

| System | Direction | Data | Interface owner |
|---|---|---|---|
| Spiritual Roots (Linh Căn) | in | per-element purity, root variants with their purities (their role lines, Formulas G), `n_base`, `n_eff`, and one `cultivation_speed_pct` +3 modifier per generating pair owned (source "Tương sinh: <from> → <to>") | Spiritual Roots |
| Realms & Bottlenecks | in / out | in: realm, level, stage multiplier, heart demon +15 per failure, vitality −40 %; out: effective comprehension and Dao heart, the comprehension factor `comp` (Formulas J), `breakthrough_chance` (tree share curved), the bonus curves on herb growth and lifespan and the alchemy dampen (rule 14), which Realms reads and calibrates first, `qi_deviation_pct`, `safe_failure`, heart demon | Realms (the ladder); this GDD (the stats) |
| The Way (Đạo) | in | Dao stat lines and Effects on notables as modifier sources (rule 12) | the Way |
| Modifier System, Effects System | in | the Stat List (keys, ops, prices, grids) and the Effect records whose payloads are sheet modifiers | Modifier System; Effects System |
| Combat Defence & Healing, Heavenly Tribulation, Quests | in | defence keys in points; `tribulation_tempered` and `quest_boon` modifiers (rule 12) | each owner |
| Đạo Đồ | in | Dao mark modifiers {source, stat, value}; capability ids into the set | Đạo Đồ (what nodes give); this GDD (keys, units, the set) |
| Cultivation Techniques | in | technique bonuses (modifiers) and technique power for spiritual power | Cultivation Techniques |
| Item DB (magic treasures, pills) | in | equipped treasure affixes; pill effects (toxicity, talent pills, heart demon pills) | Item DB |
| Progression Edges (`#11`, `design/gdd/progression-edges.md`) | in | destiny perk modifiers, flags, and unified `StatSheet.build()` protagonist gate bonus injection (`breakthrough_bonus_by_gate`, itemized `KIND_PERK` `"Thiên mệnh: nhân vật chính"`, `progression-edges.md` Rule 8 & F2) | Progression Edges |
| Formations | in | formation modifiers (`density_bonus` and others) | Formations |
| Combat | out / in | out: attack, defense, the four derived values, artifact-local keys; in: vitality loss | Combat |
| Event Engine | in / out | in: heart demon, talent and vitality effects inside budget; out: fortune (reward ceiling), heart demon thresholds (event eligibility) | Event Engine |
| Market (`#20`, Approved), NPC Interaction | out | `eff(mi_luc)`, `buy_price_pct`, `sell_price_pct` (Tier-1 finished retail stalls + `#30` Tier-1 finished haggle via `#20` F1 `market_retail_modifiers`); presence attitude term (`eff(mi_luc) − 50`) | Market (`#20`), NPC Interaction |
| Crafts (Alchemy, Artifact Refining `#16` Approved, Talismans `#18` Approved, Spirit Fields, Spirit Beasts & Spirit Insects `#19` Approved) | out / in | out: craft mastery levels (`luyen_khi`, `phu_luc`, `ngu_thu`, etc.), element multipliers, finalized craft & companion stat keys (rule 15); in: modifiers a craft grants from its mastery level (Spirit Fields: `herb_growth_pct`, through the rule 14 curve) | each craft |
| Guidance Layer (`#35`, Designed `guidance-layer.md`), Debug Terminal, Game UI | out | the sheet, `explain` breakdowns, grades, thresholds, and migrated Advisor warnings (`pill_toxicity_cut`, `talent_pill_refused`, `pre_ns_tam_ma`) | Guidance Layer |
| Save/Load | out | talents, state values, craft mastery, the capability set, the lifespan bonus from pills (`pill_years`), per-life use counts of every pill with `max_uses` | Save/Load |

## Formulas

Proposed with `systems-designer` (2026-11-04). Values marked *guess* need a bot run.
Realm abbreviations: QR, FE, CF, NS, DT (`design/glossary.md`).

### A. Talent roll and grade

The talent_roll formula is defined as:

`talent = clamp(round(N(mean, sd)), 1, 100)` ; `grade = the first band with talent ≤ band.max`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| mean, sd | float | 45, 16 | data file (`roll.mean`, `roll.sd`) | Distribution of a Fated birth roll (kept, user decision 2026-11-04) |
| talent | int | 1–100 | calculated | A talent's base value, rolled once at birth |
| band.max | int | 30 / 60 / 85 / 99 / 100 | data file (`grade_bands`) | Lower / Middle / Upper / Supreme / Heavenly |

**Output Range:** 1–100. Because of rounding, the band edges sit at raw values 30.5, 60.5,
85.5 and 99.5.

| Grade | Share per talent | Reading |
|---|---|---|
| Lower 1–30 | 18.2 % (0.27 % of rolls clamp to 1) | about 1 in 5 |
| Middle 31–60 | 65.1 % | the norm |
| Upper 61–85 | 16.1 % | about 1 in 6 |
| Supreme 86–99 | 0.54 % | about 1 in 190 |
| Heavenly 100 | 0.033 % | about 1 in 3,000 |

Across six talents, 3.4 % of characters have at least one Supreme-or-better talent and
0.2 % have a Heavenly one. A Heavenly talent nearly always comes from a talent pill, an
event or a Self-made birth.

**Example:** a raw roll of 72.4 → 72, Upper. A raw 103 → 100, Heavenly. A raw −3 → 1,
Lower.

### B. Effective talent

The effective_talent formula is defined as:

`eff(t) = clamp(base(t) + Σ flat(t), 1, 150)`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| base(t) | int | 1–100 | calculated (A, talent pills, events) | Innate value; any origin bonus is already applied, clamped to 100 |
| Σ flat(t) | float | about −20 to +40 | calculated (stat sheet) | All modifiers on that talent key |
| eff(t) | float | 1–150 | calculated | What every rule reads; the grade shown comes from eff(t), with base(t)'s grade beside it when they differ (rule 5, amended 2026-11-25) |

**Output Range:** 1–150.

**Example:** comprehension base 45 plus a perk's +10 = **55**.
Presence base 5 with a −10 penalty → clamped to **1**.

### C. Realm-scaled derived values

The derived_values formulas are defined as:

`divine_sense = eff(than_hon) · k_ts · M_ts[realm] · stage_mult · max(0, 1 + than_thuc_pct/100)`

`vitality_max = max(1, eff(can_cot) · k_kh · M_kh[realm] · stage_mult · max(0, 1 + khi_huyet_pct/100))`

`spiritual_power = B_ll[realm] · stage_mult · tech_power · max(0, 1 + linh_luc_pct/100) + [#4] · c4 · vitality_max`

`combat_realm_term = B_p[realm] · stage_mult`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| k_ts, k_kh | float | 1.0, 10 | data file (`than_thuc_per_than_hon`, `khi_huyet_per_can_cot`) | Per-point factors |
| M_ts | float | 1 / 3 / 10 / 30 / 100 | data file (`than_thuc_mult`) | Divine sense realm multiplier, QR to DT |
| M_kh | float | 1 / 4 / 15 / 50 / 150 | data file (`khi_huyet_mult`) | Vitality realm multiplier |
| B_ll | float | 100 / 800 / 6,000 / 50,000 / 400,000 | data file (`linh_luc_base`) | Spiritual power base |
| B_p | float | 100 / 1,000 / 10,000 / 100,000 / 1,000,000 | data file (`power_base`) | Combat power base |
| stage_mult | float | 1.00–1.45 | calculated (Realms & Bottlenecks, Formulas B) | Small-breakthrough multiplier |
| tech_power | float | 0.5–3.355 | calculated (Cultivation Techniques, Formulas C: tier `power_mult` × layer depth × comprehension strength, never under 0.5; 0.5 with no main method) | Cultivation technique power |
| [#4], c4 | bool, float | 0/1, 0.20 | calculated, data file (`linh_luc_conversion`) | Capability #4; added after the pct step, so `linh_luc_pct` does not multiply it |

**Output Range:** all ≥ 0; maximum vitality ≥ 1. Displayed values round half away from
zero (65.25 → 65, 652.5 → 653). **The realm bases stay as built**
(answering Realms & Bottlenecks' Open Question 7). The smallest great-breakthrough jump
is next base ÷ (base × 1.45) = 3.0 ÷ 1.45 = ×2.07, for divine sense and vitality. That is
still above the in-realm ladder's ×1.45. Spiritual power jumps at least ×5.17 and combat
power ×6.9. The step limit is (1 + 3s)² < 3, so s < 0.244.

At talent 45, with technique power 1.0 and no bonuses (stage ×1.00 / ×1.45):

| Realm | Divine sense | Max vitality | Spiritual power | Combat realm term |
|---|---|---|---|---|
| QR | 45 / 65 | 450 / 653 | 100 / 145 | 100 / 145 |
| FE | 135 / 196 | 1,800 / 2,610 | 800 / 1,160 | 1,000 / 1,450 |
| CF | 450 / 653 | 6,750 / 9,788 | 6,000 / 8,700 | 10,000 / 14,500 |
| NS | 1,350 / 1,958 | 22,500 / 32,625 | 50,000 / 72,500 | 100,000 / 145,000 |
| DT | 4,500 / 6,525 | 67,500 / 97,875 | 400,000 / 580,000 | 1,000,000 / 1,450,000 |

Capability #4 can only be opened from Core Formation on (Đạo Đồ: capability
clusters are gated at Core Formation or later). At physique 45 and stage ×1.00 it adds
about +22 % spiritual power at CF, +9 % at NS and +3 % at DT, so 20 % stays. The share
scales with physique: at physique 100 it is about +50 % at CF, and at 150 about +75 %.

**Example:** CF late stage (×1.30) with soul strength 60: divine sense = 60 × 1.0 × 10 ×
1.30 = **780**.

### D. Pill toxicity (đan độc)

The toxicity formulas are defined as:

`gain = tox_pill · clamp(1 − R_d/100, f_min, f_max)` ; `dd' = clamp(dd + gain, 0, 100)`

`cultivation_mult = 1 if dan_doc_no_penalty, else max(0, 1 − dd/D_c)`

`pill_potency = (1 + q_step · quality) · P_dd · max(0, 1 + pill_effect_pct/100) · [s_r if made for a lower realm]`, with `P_dd = 1 if dan_doc_no_penalty, else max(floor_c, 1 − dd/D_p)`

`talent_gain = max(1, round(value · pill_potency))` ; `base' = clamp(base + talent_gain, 1, 100)`

`decay = max(0, d_nat + k_w · purity_water + dan_doc_decay)` ; `dd' = max(0, dd − decay)` each season

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| tox_pill | float | 0–about 20 | data file (recipe `toxicity`) | The pill's toxicity |
| R_d | float | −100 to 90 | calculated (`dan_doc_resist_pct`) | Toxicity resistance; negative from penalties |
| f_min, f_max | float | 0.1, 2.0 | data file | Resist factor clamp |
| dd | float | 0–100 | calculated | Current toxicity |
| D_c | float | 200 | data file (`dan_doc_divisor`) | Cultivation divisor: at most −50 % (kept on purpose) |
| D_p | float | 100 | data file (`toxicity_effect_divisor`) | Pill divisor: potency can fall to 0 (kept on purpose) |
| floor_c | float | 0.25 for cleansing pills, 0 otherwise | data file (`cleanse_potency_floor`) | Cleansing pills (toxicity and heart demon types) keep at least 25 % strength, which removes the soft lock at toxicity 100 |
| q_step | float | 0.25 | data file (`quality_effect_step`) | Potency per quality grade |
| quality | int | 0 upward | Item DB | The pill's quality grade |
| s_r | float | 0.1 | data file (`realm_scale_penalty`) | Potency factor of a pill made for a lower realm |
| value | float | per recipe | data file (recipe `effect.value`) | A talent pill's listed gain |
| d_nat, k_w | float | 1.0, 0.05 | data file (`dan_doc_natural_decay`, `dan_doc_decay_per_purity`) | Natural decay and Water purity factor |

**Output Range:**
- gain: 0.1 to 2.0 × the pill's toxicity;
- cultivation multiplier: 0.5–1.0;
- potency: 0 upward;
- talent gain: 1 upward, an integer, rounded half away from zero; the base stays at most
  100;
- decay: 0 upward.

Potency is computed before the pill's own toxicity is added. `dan_doc_no_penalty` protects
pill potency as well as cultivation, as rule 7 states. Talent gain follows the purity
pills' rule (Spiritual Roots), so a talent pill always gives at least +1, even at potency
0, and it spends one use.

**Example:** a pill worth 100 cultivation base, quality 2, toxicity 8, taken at toxicity
40 with 20 % resistance:
- potency = 1.5 × 0.6 = 0.9, so it gives **+90** cultivation base;
- toxicity rises by 8 × 0.8 = 6.4, to **46.4**;
- cultivation then runs at × 0.768;
- with Water purity 60 and `dan_doc_decay` +0.5, decay is 1 + 3 + 0.5 = 4.5 a season,
  so toxicity is **41.9** the next season.

### E. Heart demon (tâm ma) and qi deviation

The heart_demon formulas are defined as:

`gain = amount · clamp(1 − R_t/100, f_min, f_max) · (0.5 if safe_failure and the source is a failed breakthrough)` ; `hd' = clamp(hd + gain, 0, 100)`

`hd' = max(0, hd − d_t)` each season

`P_dev = clamp(max(0, hd − eff(dao_tam)/k_b) · max(0, 1 + qi_deviation_pct/100), 0, 100)` %

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| amount | float | 15 per failed breakthrough; events; +2 per knockout (#9) | data file (`failure_tam_ma_gain` 15) | Knockouts add none (user decision) |
| R_t | float | −100 to 90 | calculated (`tam_ma_resist_pct`) | Heart demon resistance; negative from penalties (e.g. Destruction −10 → gains ×1.10) |
| d_t | float | 0.25 per season | data file (`tam_ma_natural_decay`) | Natural decay |
| k_b | float | 2 | data file (`tam_ma_backlash_divisor`) | Dao heart divisor |
| qi_deviation_pct | float | 0–100 | calculated (stat sheet) | Capability #25 adds +100, doubling the chance |

**Output Range:** heart demon 0–100; P_dev 0–100 %. The order matches Realms &
Bottlenecks rule 10: gain first, then the deviation roll with the new value. Death needs a
deviation **and** heart demon ≥ 90.

**Example:** Dao heart 30 (threshold 15), no resistance, 8 seasons between failures:

| | Without #25 | With #25 |
|---|---|---|
| Failure 1: heart demon 15 | 0 % | 0 % |
| Failure 2: 13 + 15 = 28 | 13 % | 26 % |
| Failure 3: 26 + 15 = 41 | 26 % | 52 % |
| Failure 4: 39 + 15 = 54 | 39 % | 78 %, and attack +27 |

### F. Vitality (khí huyết)

The vitality formulas are defined as:

`v' = max(v_floor, v − loss)` for a failed breakthrough or a mission wound ; `v' = max(v_floor, v_end)` after a fight (Combat writes `v_end`) ; `v' = v − loss`, fatal at `v' ≤ 0`, for an event effect ; `v' = min(1, v + r_v)` each season ; `attack_pct −20 while v < 0.30` (capability #4)

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| v | float | above 0, up to 1.0 | calculated | Current vitality as a fraction of maximum |
| v_floor | float | 0.05 | data file (`breakthrough.vitality_floor`) | Floor of a failed breakthrough or a mission wound |
| loss | float | 0.4 per failed breakthrough; 0.2 per mission wound; event effects 0.15–0.60 | data file (`failure_khi_huyet_loss_frac`, `injury_khi_huyet_loss_pct`, the event's `khi_huyet_loss_pct`) | |
| r_v | float | 0.25 | data file (`injury_recovery_frac_per_season`) | Recovery per season |
| v_c | float | 0.4 | data file (`duel.injured_power_floor`) | Combat's floor on the vitality factor |

**Output Range:** above 0, up to 1.0 while alive; 0 or below is a fatal event. A great
breakthrough sets v = 1. Combat starts a fight's health at max(v, `v_c`) of its maximum. Vitality is compared in integer tenths of a percent, round(v × 1000) half away from
zero, so 0.05 + 0.25 lands exactly on 300.

**Example:** a failure takes vitality from 1.0 to 0.6, then 0.85, then 1.0. A qi
deviation sets 0.05, then 0.30, 0.55, 0.80 and 1.0. An event effect of 15 % at 0.05 is
fatal; a failed breakthrough at 0.05 leaves 0.05.

### G. Element-driven multipliers

The element_multipliers formulas are defined as:

`herb_growth = (1 + k_h · purity_wood) · max(0, 1 + herb_growth_pct / 100)`

`mission_income = (1 + k_m · purity_metal) · max(0, 1 + mission_income_pct/100)`

`plots = max(1, base_plots + ⌊k_f · purity_earth⌋ + total(field_plots))` (deterministic integer formula, aligned with `design/gdd/spirit-herbs.md` Rule 3 & F2 and Realms Formulas D; no upper bound since 2026-11-10). Because `base_plots`, `plots_per_field_level` (`int`, default `1`), and `total(field_plots)` (including the Linh Điền field work's integer `field_level × plots_per_field_level`, `design/gdd/spirit-herbs.md` rule 4) are all strictly integers (`precision_overrides: 1`, AC-CS-34), flooring the Earth-purity term `⌊k_f · purity_earth⌋` and flooring the whole sum `⌊base_plots + k_f · purity_earth + total(field_plots)⌋` are algebraically identical; `CharacterRules.field_plots` also applies `floor` defensively on `sheet.total("field_plots")`.

Toxicity decay is in D. `total(field_plots)` is the stat sheet's `field_plots` total.
Herb growth and mission income multiply; field plots and toxicity decay add (rule 11).

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| purity_* | float | 0 (absent), 10–100 at birth, uncapped after rare raises (Spiritual Roots rule 8a) | calculated (Spiritual Roots) | Element purity, read in full with no cap (user decision 2026-11-10) |
| k_h, k_m | float | 0.008, 0.008 | data file (`herb_growth_pct_per_purity`, `mission_income_pct_per_purity`, stored as 0.8 %) | Per purity point |
| k_f | float | 0.04 | data file (`field_plots_per_purity`) | Plots per Earth purity point |
| base_plots | int | 3 | data file | `max_plots` 12 removed 2026-11-10 (no caps) |
| herb_growth_pct | float | after the rule 14 curve (scale 10); negative allowed | calculated (stat sheet total after Formulas I) | Herb growth bonus, curved, with penalties added after the curve (rule 14); the factor `max(0, 1 + herb_growth_pct/100)` floors at 0 |
| mission_income_pct | float | no ceiling (not a rule 14 key), negative allowed | calculated (stat sheet total after Formulas I) | Mission income bonus; the factor floors at 0 |
| total(field_plots) | int | any integer (precision `1`); final `plots` clamped to `≥ 1` | calculated (stat sheet) | Extra integer plots (tree, edges, and Linh Điền field work `field_level × plots_per_field_level`) |

**Output Range:** the purity term is 1.0–1.8 at birth purities, and keeps rising past purity 100 (no cap). Herb growth is 0 and up, with no upper bound (the bonus follows rule 14's curve); it reaches 0 when `herb_growth_pct` is −100 or below. Mission
income is ≥ 0, with no upper bound set here because `mission_income_pct` has no ceiling.
Field plots 1 and up, with no upper bound.

**Variant roles.** Each owned variant adds its `variant_effects` lines to the sheet, with the
source "Biến dị: <data name>":

`value(v, k) = floor(per_purity(v, k) · purity_v / 0.1) · 0.1`

The floor is taken in integer arithmetic on hundredths, and the value follows the variant's
current purity. Spiritual Roots Formulas E owns the coefficients and prices. None of the
eight variants' keys is on a rule 14 curve. For example, Thunder at purity 47 gives
`attack_pct` +14.1.

**Example:** Wood 60 with `herb_growth_pct` +10 (curved to +6.9) → 1.48 × 1.0693 = **1.583**.
Earth 60 (`60 × 0.04 = 2.4 → ⌊2.4⌋ = 2`) with
`field_plots` +3 → 3 + 2 + 3 = **8** plots (Earth 40 with `field_plots` +1 and field level 3 → 3 + `⌊1.6⌋` + 1 + 3 = **8** plots).

### H. Fortune and presence factors

These formulas use fortune and presence as the code does today; this GDD owns them, and
the listed systems consume them.

| Formula | Consumer |
|---|---|
| Reward ceiling = `0.75 + 0.005 · eff(khi_van)` (× the event budget's spirit stone and cultivation base caps) | Event Engine |
| Check chance = `clamp(0.5 + (stat − difficulty) · 0.01 + (eff(khi_van) − 50) · 0.002 [+ stealth · 0.01 when evading], 0.05, 0.95)`. The fortune term is omitted when the checked stat is fortune | Event Engine |
| Every fight roll that is not 0 or 1 (crit, evade, status, trigger, escape) gains `(fortune_self − fortune_other) · 0.001`, added before the roll's own cap. A rating clash gains `(fortune_A − fortune_B) · 0.001`, clamped 0.02–0.98 (Combat Formulas I, K) | Combat |
| Alchemy crit chance = `eff(khi_van) · 0.0015` | Alchemy |
| **[DEPRECATED — `presence_price`, superseded 2026-11-29 by Regional Economy (`#43`) `shop_price` and Market (`#20`, Approved) F1 `market_retail_modifiers`, matching `entities.yaml:237`]:** ~~`charm = (eff(mi_luc) − 50) · 0.004`; buy = ⌈value × 1.5 × (1 − charm)⌉; sell = max(1, ⌊value × 0.6 × (1 + charm)⌋)~~. Replaced for Tier-1 finished retail stalls (incl. unbought `shelf_protected: true` Rule 18 par manuals) and `#30` Tier-1 finished haggle by Formula G + clamped `ch = clamp((eff(mi_luc) − 50) × 0.004, −0.20, +0.20)` (both on-continent and off-continent) + live sect standing `st` + asymptotic `buy_price_pct`/`sell_price_pct` under universal combined bounds `f_buy_mod = max(0.56, (1 − ch) × stp × m_buy)` (`min_buy = 0.84`) and `f_sell_mod = min(1.32, (1 + ch) × sts × m_sell)` (`max_sell = 0.792`). Never applies to on-continent raw goods, `linh_thach_khoang`, or Tier-2 channels | Market (`#20`, Approved) / Regional Economy (`#43`) |
| NPC attitude: this GDD publishes `eff(mi_luc) − 50`; the scale belongs to NPC Interaction (not built) | NPC Interaction |

**Output Range:** reward ceiling 0.755–1.5 (1.0 at fortune 50); clamped retail charm `ch ∈ [−0.20, +0.20]` (replacing legacy unclamped `−0.196` to `+0.40`).
**Derived limit:** under Market (`#20`) F1 `market_retail_modifiers`, `ch` clamps to `[−0.20, +0.20]` and universal combined bounds `f_buy_mod >= 0.56` (`min_buy = 0.84`) / `f_sell_mod <= 1.32` (`max_sell = 0.792`, ratio `0.792 / 0.84 = 0.9429 < 0.95`) guarantee zero Tier-1 finished-good arbitrage loops unconditionally across every `eff(mi_luc)`, standing, modifier, and `#30` haggle state (superseding the legacy unclamped presence `157` / `0.00429` bound).

**Rounding:** buy and sell are computed from unrounded float Formula G inputs with a single final rounding using the Formula I tolerance (`buy = ⌈x − 1e-6⌉`, `sell = ⌊x + 1e-6⌋`), owned by Market (`#20`) F1.

**Example:** fortune 55 → reward ceiling 1.025, alchemy crit 8.25 %. Presence 70 → `ch = +0.08`; presence 100 or 150 → `ch` clamps at `+0.20` (`market.md` F1).

### I. Stat sheet stacking and precision

The stacking formulas are defined as:

`total(k) = Σ v_i` ; for `breakthrough_chance`: `total = k_tree · ln(1 + Σ_tree v_i / k_tree) + Σ_other v_i`, k_tree = 8 pp (no clamp)

for `herb_growth_pct`: `total = k · ln(1 + Σ⁺ v_i / k) + Σ⁻ v_i`, k = 10 ; for `alchemy_success`: `fail' = fail ÷ (1 + max(0, total) / 100)`, total = Σ v_i, applied to the brew's failure chance (Alchemy and Realms Formulas D), so success approaches 100 % and never reaches it

lifespan bonus: `B_life = k_life · ln(1 + (pill_years + Σ⁺ lifespan_years) / k_life) + Σ⁻ lifespan_years`, with `k_life = f_life · L_realm`

`Σ⁺` sums the modifiers with v_i > 0 and `Σ⁻` those with v_i < 0, so penalties apply
after the curve (rule 14; curves replaced the caps 2026-11-10). An equipped treasure's lifespan is its
`lifespan_years` modifier, counted once inside `Σ⁺ lifespan_years`; there is no separate
treasure term.

`mult(k) = max(0, 1 + total(k)/100)` for `_pct` keys ; `flag(k) = total(k) > 0`

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| v_i | int (precision units) | per key | calculated | One modifier, quantized once when it enters the sheet |
| k_tree | float | 8 pp | data file (`tree_breakthrough_k`, owned by the Đạo Đồ) | Curve scale on the tree's share (Đạo Đồ Formulas F) |
| k | float | `herb_growth_pct` 10 (curve scale; was a ceiling) | data file (`bonus_curves`) | Curve scale on the positive modifiers of every source; `alchemy_success` now dampens failure instead (no k), craft mastery's sheet modifiers included (rule 12; Alchemy's level term is not one, rule 14); penalties are added after it (rule 14) |
| f_life | float | 0.15 (guess) | data file (`bonus_curves.lifespan_frac`) | Scale of the lifespan bonus curve as a share of the realm's base lifespan (was a ceiling) |
| L_realm | int | 120 / 200 / 500 / 1,000 / 2,000 | data file (Realms & Bottlenecks) | The realm's base lifespan |
| pill_years | float | ≥ 0 | stored on the character (Item DB lifespan pills) | Lifespan years from pills taken; the raw sum is kept (Edge Cases) |
| Σ⁺, Σ⁻ | float | Σ⁺ ≥ 0, Σ⁻ ≤ 0 | calculated | Sums of a key's positive and negative modifiers, each modifier sorted by its own sign |
| B_life | float | unbounded but slow (a log curve); negative allowed | calculated | The lifespan bonus Realms rule 14 adds to the base lifespan |

Realms & Bottlenecks reads the curves and calibrates against them first; this GDD then retunes only the curve
scales (review D4). Realms' `bonus_ceiling_target` (each gate's birth-mix mean S with stacked curve bonuses, best
plot play and one talisman ≤ 0.45, measured ≤ 0.48, Realms AC-CG-60) owns the computed figures.
The target covers lives without extra plots: those are builds outside the target, per
Realms AC-CG-60 (user decision 2026-11-04). The tree's `breakthrough_chance` share (after its curve) is also
inside Realms Formulas C's q-extras ceiling, which Realms owns.

**Output Range:** multipliers ≥ 0; flags 0/1. A curved total rises without limit but slowly (k · ln(1 + Σ⁺/k)) and
has no lower bound but the sum of its penalties; its `_pct` multiplier floors at 0. Curve outputs are floats, shown to
0.1 and compared at 1e-6 in tests; they are not quantized (the rounding rule below quantizes modifiers, not curved
totals).
`B_life` can be negative, which puts the lifespan cap below the realm's base (rule 14).
Spiritual Roots' generating-pair modifiers (`cultivation_speed_pct` +3 each, 0–15 in all)
are ordinary entries in the sum.

**Rounding rule:** quantize at storage, by flooring, once.
- Modifiers are stored as integer units of their key's precision (0.1, 0.01 or 1), so sums
  are exact and tests are reproducible.
- Authored values (data, the tree) must already sit on their key's grid.
  An off-grid authored value fails data validation. A valid one is stored as
  round(x × units), which survives floating-point error: 0.29 × 100 = 28.999… is stored
  as 29.
- Computed modifiers (#25's heart demon ÷ 2, NPC simplifications) are floored when they
  enter, with a tolerance: floor(x × units + 1e-6).
- Flooring, as the Đạo Đồ's Formulas F does, can never overstate a bonus.
- Derived values (C) stay floats and are rounded only on display.

**Example:** heart demon 54.25 → #25 adds 27.125 → stored **27.1**. Tree modifiers of
5.0 and 4.5 pp on `breakthrough_chance` → 8 · ln(1 + 9.5 / 8) = 6.26, plus a +12 perk (not curved) =
**18.26**. Two secret arts with `herb_growth_pct` 25 each plus a tree +6 → 10 · ln(6.6) =
**18.9**. A +60 with a −20 penalty → 10 · ln(7) − 20 = **−0.5**, so herb growth takes × 0.995;
a +5 with the −20 → 4.05 − 20 = **−15.9**. `alchemy_success` +2, +2 and +3 → 7, so a 50 % failure chance becomes
50 / 1.07 = **46.7 %**; with −10 alone the dampened sum floors at 0 and the chance stays **50 %**.
In QR (base lifespan 120), two arts with `lifespan_years` 15 →
18 · ln(1 + 30 / 18) = **17.7** years; add a `lifespan_years` −5 penalty → **12.7**.

### J. Comprehension factor

The comprehension_factor formula is defined as:

`comp = 1 + ngo_tinh_eff ÷ ngo_tinh_divisor`

Realms & Bottlenecks multiplies `comp` into the cultivation rate (its Formulas I).
Cultivation Techniques' mastery and its `comp_strength` (its Formulas F, which can fall below 1) read effective
comprehension directly, not `comp`.

**Variables:**
| Variable | Type | Range | Source | Description |
|----------|------|-------|--------|-------------|
| ngo_tinh_eff | float | 1–150 | calculated (Formulas B) | Effective comprehension (ngộ tính) |
| ngo_tinh_divisor | float | 200 (as built) | data file (`cultivation_realms.json`) | How much comprehension speeds cultivation |
| comp | float | 1.005–1.75 | calculated | The comprehension factor |

**Output Range:** 1.005 at comprehension 1, 1.5 at 100, 1.75 at the clamp of 150. Never
below 1, so comprehension only ever speeds cultivation.

**Example:** comprehension 45 (the roll mean) gives 1 + 45 ÷ 200 = **1.225**; 50 gives
**1.25**, the value the Realms and Spiritual Roots examples use. (Added 2026-11-04,
cross-GDD review N5: the factor was built but had no formula in any GDD.)

### Parameter keys

**`character_attributes.json`:**
- `roll` {mean 45, sd 16, min 1, max 100}; `grade_bands`.
- `derived`:
  - `than_thuc_per_than_hon` 1.0, `khi_huyet_per_can_cot` 10;
  - `dan_doc_natural_decay` 1.0;
  - `tam_ma_natural_decay` 0.25, read-only here: Realms & Bottlenecks owns the value;
  - `injury_recovery_frac_per_season` 0.25;
  - `resist_factor_min` 0.1, `resist_factor_max` 2.0;
  - `cleanse_potency_floor` 0.25;
  - `linh_luc_conversion` 0.20 (#4);
  - `effective_talent_min` 1, `effective_talent_max` 150;
  - `heart_demon_strength` {threshold 50, divisor 2, deviation_pct 100} for #25.
- `bonus_curves` {`herb_growth_pct` 10, `lifespan_frac` 0.15} (were `bonus_ceilings`, which also held `alchemy_success` 3;
  2026-11-10). Each curve bends the positive modifiers only; penalties are added after it (rule 14).

**`character_elements.json`** (owned by Spiritual Roots): `variants` and `variant_effects` (per
variant a list of {`stat`, `per_purity`}), read by Formulas G's variant role lines. The
effect kinds "root" and "ceiling_raise" were removed with the relocated mutations.

**The fortune, presence and pill factors (Formulas D, F and H):**
- `events_budgets.json`: `khi_van_ceiling.base` 0.75, `khi_van_ceiling.per_point` 0.005;
  `check.base` 0.5, `check.per_point` 0.01, `check.khi_van_per_point` 0.002,
  `check.khi_van_neutral` 50, `check.stealth_per_point` 0.01, `check.min` 0.05,
  `check.max` 0.95.
- `combat_rules.json`: `duel.khi_van_per_point` 0.001, `duel.min_win_chance` 0.02,
  `duel.max_win_chance` 0.98, `duel.injured_power_floor` 0.4.
- `items_recipes.json`: `alchemy.khi_van_crit_per_point` 0.15 (%).
- `session_actions.json`: *(deprecated legacy `presence_price` keys `market.mi_luc_price_per_point` 0.004, `market.buy_markup` 1.5, `market.sell_ratio` 0.6 — superseded by Regional Economy `#43` `shop_price` and Market `#20` `economy.json` `shop` F1 `market_retail_modifiers`: `ch ∈ [−0.20, +0.20]`, `f_buy_floor = 0.56`, `f_sell_ceil = 1.32`)*; `pill.toxicity_effect_divisor` 100, `pill.quality_effect_step`
  0.25, `pill.realm_scale_penalty` 0.1.

**`cultivation_realms.json`:**
- per realm: `than_thuc_mult`, `khi_huyet_mult`, `linh_luc_base`, `power_base`;
- `ladder.stage_power_step` 0.37 (2026-12-10 user ruling: geometric `stage_mult = (1 + 0.37)^s` = `1.00 / 1.37 / 1.8769 / 2.5714`, was 0.15), one global key;
- `breakthrough.failure_khi_huyet_loss_frac` 0.4;
- `breakthrough.vitality_floor` 0.05, read-only here: Realms & Bottlenecks owns it, and
  this is its only copy;
- `cultivation.dan_doc_divisor` 200;
- `cultivation.ngo_tinh_divisor` 200 (owned here, Formulas J).

**`character_stat_labels.json`:** every rule 15 key has an entry with its unit. Talent
display names come from `character_attributes.json` (rule 15). Synced craft & companion
label/precision contracts (`#16`, `#18`, `#19`, `#20`, Approved):
- `precision_overrides`: integer overrides `"artifact_slots": 1`, `"beast_slots": 1`, `"bonus_slots": 1`, `"talisman_stock": 1` (alongside existing `"field_plots": 1`, `"alchemy_yield": 1`).
- `#16`: `refining_success` (flagged to rename legacy `"luyện khí success"` label to `Khí Đạo`/`Luyện Bảo` per `artifact-refining.md:589`), `refine_grade_chance` (`unit: "flat"`), `artifact_slots` (`unit: "flat"`).
- `#18`: `talisman_success`, `talisman_power_pct`, `talisman_keep_pct`, `talisman_stock`, `talisman_ink_pct`.
- `#19`: `taming_chance` (live key, superseding draft `taming_success`), `beast_slots` (`{"name": "beast slots", "unit": "flat"}`), `swarm_control_pct` (`{"name": "swarm control budget", "unit": "pct"}`), `companion_power_pct` (multiplicative `I`), `companion_speed_pct`, `companion_health_pct` (display label updated to `"Companion Vitality / Endurance"`, `out_of_fight`), `bonus_slots` (`{"name": "art slots", "unit": "flat"}`).
- `#20`: `buy_price_pct`, `sell_price_pct` (Tier-1 finished retail stalls + `#30` Tier-1 finished haggle only).

## Edge Cases

**Talents**

- **If a talent pill would raise a base already at 100, or the pill's per-life uses are
  spent:** it cannot be taken and is not consumed. The item explains why.
- **If a talent pill would overshoot 100** (for example +5 at 97): it is taken, consumed
  and clamped at 100. Its preview shows the real gain (+3) first.
- **If potency would round a talent pill's gain to 0:** it gives +1 and spends one use
  (Formulas D).
- **If an origin bonus would push a talent above 100:** it is clamped to 100.
- **If an event or pill would lower a talent's base below 1:** it is clamped to 1. The
  grade is Lower, and the base never reads 0 or negative.
- **If modifiers push an effective talent below 1 or above 150:** it is clamped. The
  breakdown shows the clamp line.
- **If a Self-made birth sets every talent to 100:** that is allowed. Achievements are
  off for that life.

**State**

- **If a pill is taken at toxicity 100:** the gain is clamped at 100. A normal pill's
  potency is 0; a cleansing pill keeps 25 %; a talent pill still gives its minimum +1.
  Before the player takes it, the Advisor warns
  what the pill will actually do.
- **If heart demon or toxicity would go below 0 or above 100:** it is clamped.
- **If resistance goes below −100:** the factor stops at ×2.0. Above 90 % it stops at
  ×0.1, so a gain never disappears entirely.
- **If vitality is at 5 % and a failed breakthrough or a mission wound hits:** it stays
  at 5 %, and the character lives.
- **If a vitality-loss event effect brings vitality to 0 or below:** that is a fatal event
  (rule 9), and the character dies, whatever vitality was before. With capability #5
  unused this realm, the character survives at 5 % and loses one stage.
- **If recovery lands vitality exactly on 30 %:** capability #4's −20 % attack is off,
  because it applies strictly below 30 %. The comparison uses integer tenths of a
  percent.

**Derived values**

- **If the realm or stage changes:** all four derived values are recomputed at once.
  After a stage loss they fall with the stage multiplier.
- **If a `_pct` total is below −100:** its multiplier is floored at 0, never negative.
- **If capability #4 is held:** its 20 % of maximum vitality is added after the
  spiritual power percentage, so `linh_luc_pct` does not multiply it. `khi_huyet_pct`
  does, through maximum vitality.
- **If the character is an NPC:** the same formulas apply. Only the source of the
  modifiers differs.

**Stat sheet**

- **If data names an unknown stat key:** loading fails with a data validation error. An
  unknown key in an LLM-written fill is repaired by the Đạo Đồ's validator.
- **If a magic treasure is unequipped:** its modifiers leave the sheet immediately, unless
  the change would put the lifespan cap at or below the character's age. Then Realms
  rule 14's confirmation comes first, and declining leaves the treasure equipped.
- **If a great breakthrough raises the realm's base lifespan:** the raw lifespan sum is kept and re-curved with the
  larger k (f_life × the new L_realm), so the same years count for more (Realms rule 14).
- **If a curve key holds a large bonus and a penalty:** the penalty applies after the curve, so the bonus does not
  absorb it (rule 14). A +60 `herb_growth_pct` with a −20 penalty gives 10 · ln 7 − 20 = −0.5, and herb growth takes
  × 0.995. The sheet shows the curve line (60 → 19.5) and then the penalty line. At −100 or below the herb growth
  factor floors at 0 (`max(0, …)`, Formulas G), never negative.
- **If `alchemy_success` sums below zero** (−100, −150): the dampened sum floors at 0 and the failure chance is
  unchanged; it never divides by zero or turns negative (rule 14).
- **If a fight leaves the character wounded:** Combat writes the vitality it ended with, and the 5 % floor
  (`vitality_floor`) applies after a fight as after a mission wound (rule 9).
- **If lifespan penalties push the lifespan bonus below 0:** that is allowed, and the
  cap falls below the realm's base lifespan. A player change that would put the cap at
  or below the age needs Realms rule 14's confirmation first.
- **If a capability is granted twice:** the set ignores the duplicate.
- **If the tree's `breakthrough_chance` modifiers are large:** the tree's share keeps rising on its curve
  (8 pp → 5.5, 16 pp → 8.8); other sources add on top, and the sum still meets Realms' q-extras ceiling.
- **If a flag key's sources sum to 0 or less** (a penalty cancelling a grant): the flag
  is off.
- **If a computed modifier is not on the precision grid:** it is floored when it enters
  the sheet (Formulas I).

**Capabilities**

- **If heart demon is exactly 50 with #25:** there is no attack bonus; it applies only
  above 50. The jump from +0 to +25 just above 50 is intended.
- **If the character holds both #4 and #25:** both sheet lines apply independently.

**Economy**

- **If presence is extreme:** charm stays in −0.196 to +0.40. A sale always pays at least
  1 spirit stone.

**Saves**

- **If a save has no capability set:** it loads as an empty set.
- **If a save stores heart demon or toxicity outside 0–100:** the values are clamped on
  load and the clamp is logged.

## Dependencies

Spiritual Roots, Realms & Bottlenecks, Cultivation Techniques, the Đạo Đồ, the Way
(Đạo), Artifact Refining (`#16`, Approved), Talismans (`#18`, Approved), Spirit Beasts &
Spirit Insects (`#19`, Approved), and Market & Spirit Stone Economy (`#20`, Approved)
have GDDs among the systems below; any remaining unwritten interface is provisional. When
each GDD is written, it must list Character Stats in its own Dependencies section.

**Upstream (hard):**

| # | System | What Character Stats needs from it |
|---|---|---|
| 1 | Data-Driven Config | `character_attributes.json`, `character_stat_labels.json`, `character_elements.json`, the realm multipliers in `cultivation_realms.json` |
| 2 | Deterministic Simulation Core | The seeded RNG for talent rolls; Breakdown for every derived value |
| 6 | Spiritual Roots (Linh Căn) | Element purities, root variants with their purities and role lines, `n_base`, `n_eff`, generating-pair `cultivation_speed_pct` modifiers (up to +15 in all; they stack additively under Formulas I) |

**Modifier and value sources (soft).** Each pushes values into the sheet through one
provider interface. Character Stats never calls them, which breaks the cycles described
below.

| # | System | What it provides | Without it |
|---|---|---|---|
| 8 | Realms & Bottlenecks | Realm, level and stage multiplier, held on the character | Every realm-scaled value stays at QR early |
| 10 | Đạo Đồ | Dao mark modifiers and capability ids | No tree bonuses |
| 39 | The Way (Đạo) | Dao stat-line modifiers and Effect payloads with the Dao and node as their source (`design/gdd/dao.md` rules 3 and 4; Effects on notables, not capability-style records; no cap raises and no root factors) | No Dao bonuses |
| 9 | Cultivation Techniques | Technique bonuses and technique power | Spiritual power at `no_tech_power` 0.5 (Cultivation Techniques rule 11) |
| 13 | Item DB | Equipped treasure affixes, consumables and tools (fertilisers, timed pill effects), lifespan pill years | No item bonuses |
| 11 | Progression Edges (`design/gdd/progression-edges.md`) | Destiny perk modifiers, flags, and unified `StatSheet.build()` protagonist gate bonus injection (`KIND_PERK`, `progression-edges.md` Rule 8 & F2) | No player edge |
| 42 | NPC Traits | Trait stat rows (source `trait`); reads fortune for the fate-given roll and Dao heart for the personality swap; adds heart demon for acting against traits (`design/gdd/npc-traits.md` F1, F4, F7, F8; added 2026-11-14) | No trait rows |
| 17 | Formations | Formation modifiers | No formation bonuses |
| 14 | Spirit Herbs & Spirit Fields | Linh Điền mastery `herb_growth_pct` (per-level value owned there, `spirit-herbs.md` F4) and the field work's plots as a `field_plots` source (its rule 4) | No mastery growth bonus |
| 22 | Heavenly Tribulation | The `tribulation_tempered` line: a lasting modifier source granted once, on surviving the Deity Transformation tribulation, using existing stat keys within `tempered_buff_w` (`design/gdd/thien-kiep.md` rule 9, Formulas E) | No tempered buff |
| 31 | Quests | The `quest_boon` line: a lasting modifier source granted on a major quest, using existing stat keys within `quest_boon_w` and a lifetime `quest_gain_cap_w` (`design/gdd/quests.md` rule 11, Formulas D) | No quest gains |
| 46 | NPC Relationships | `cultivation_speed_pct` rows with source `tie`: +5 for a disciple whose master lives at a higher realm, +8 for each đạo lữ in the same place at the end of the season; rows added and removed by #46's hook pass at the end of S8b (`npc-relationships.md` rule 15a, Formula F) | No tie rows |

**Downstream:**
- **Every system that reads a stat:** Realms & Bottlenecks, Combat, Event Engine, Market,
  NPC Interaction, every craft, Travel & Map, NPC Builds, the Living World Tick, Guidance Layer
  (`#35`, Designed `design/gdd/guidance-layer.md` — hosts migrated `AC-CS-50` warnings `pill_toxicity_cut`,
  `talent_pill_refused`, `pre_ns_tam_ma`), the UI, Save/Load and the Balance Harness.
- **Capability #4 and #25 behaviour, and #2's sheet line,** are hosted here.

**Cycles and how they are broken.** Realms ↔ Character Stats, and every modifier source ↔
Character Stats:
- Sources depend on the provider interface and the stat keys this GDD owns.
- Character Stats depends on neither the sources nor Realms. It reads the realm and stage
  values held on the character.
- The built `StatSheet.build` calls `ProgressionEdges` and `Formations` directly. Moving
  those calls behind the provider interface is an implementation change (becomes an
  ADR).

**Combat sub-systems (back-references added by the Combat revision #43, 2026-11-08).** This system and the four
systems split out of Combat depend on each other as follows.

- **Modifier System (#40):** reads the sheet sums, the precision grid, the curve scales and the provider interface; its Stat List names the keys this GDD must add (the defence and offence keys of Combat's Parameter keys, consistency C14).
- **Combat Defence & Healing (#21a):** reads maximum health and linh lực, thần thức and `ds_ref`, and căn cốt (body defence).
- **Effects System (#41):** reads sheet values at compile; the caller applies the life costs Effects report (heart demon, lifespan, toxicity, purity) through this GDD's rules.

**Back-links written 2026-11-25** (world-depth rulings, `design/world/depth/DECISIONS-2026-11-25.md`):
- **Sects & Missions** (#26, rule 20d, F21): Sects reads the realm, and a no-lean sect's intake ranks candidates
  by one talent (`recruit_by`: `can_cot`, `than_hon`, `ngo_tinh` or `dao_tam`).
- **NPC Traits** (#42, F1b, F6b): talent tiers are flat modifiers on the talent keys (`talent_tier_add` +6 / +12 /
  +20 for gifts, the same down for flaws), summed on the sheet; Waning years reads lifespan left (`waning_share`
  0.10). **Answered 2026-11-25** (NPC Traits Open Question 16, ruling group 12): the grade shown is the effective
  value's, with the base beside it, e.g. "Upper (base Middle, Genius +20)" (rule 5 here owns the display).

**Back-links written 2026-11-29** (`#16`, `#18`, `#19`, `#20` Approved GDDs):
- **Artifact Refining (`#16`, Approved — `design/gdd/artifact-refining.md` Rules 9–10):** stores `luyen_khi` (*Khí Đạo*)
  mastery (`0–9`); reads `ngo_tinh`, `khi_van`, `heart_demon`, `refining_success` (`D` failure-divider; UI label flagged
  for rename from `"luyện khí success"` to `Khí Đạo`/`Luyện Bảo`), `refine_grade_chance` (`F (pp)`, `W = 1.5`), and
  `artifact_slots` (integer, `precision_overrides: 1`; Capability `#3` `+1` slot).
- **Talismans (`#18`, Approved — `design/gdd/talismans.md` Rules 7–8):** stores `phu_luc` (*Phù Đạo*) mastery (`0–9`);
  finalizes and reads `talisman_success` (`D` failure-divider), `talisman_power_pct` (`I`), `talisman_keep_pct` (`F (pp)`,
  dampened preservation), `talisman_stock` (`F, rare`, flat integer), and `talisman_ink_pct` (`I`, lower=better).
- **Spirit Beasts & Spirit Insects (`#19`, Approved — `design/gdd/spirit-beasts.md` Rule 11 & OQ #2):** stores `ngu_thu`
  (*Ngự Thú*) mastery (`0–9`); closes and reads `taming_chance` (`D` failure-divider, live key superseding draft
  `taming_success`), `beast_slots` (`F, rare`, integer, `precision_overrides: 1`, `CHARACTER_MODS.out_of_fight`),
  `swarm_control_pct` (`I`, `CHARACTER_MODS.out_of_fight`), `companion_power_pct` (multiplicative `I`,
  `CHARACTER_MODS.passive`), `companion_speed_pct` (`I`, `CHARACTER_MODS.passive`), `companion_health_pct` (`I`,
  `CHARACTER_MODS.out_of_fight`, UI display label `"Companion Vitality / Endurance"`), and `bonus_slots` (`F`, integer,
  `precision_overrides: 1`, `CHARACTER_MODS.out_of_fight`, written by `StatSheet._add_capability_mods()` for Cap `#17` `−1`).
- **Market & Spirit Stone Economy (`#20`, Approved — `design/gdd/market.md` Rule 6 & F1):** deprecates and supersedes
  `presence_price` with Regional Economy (`#43`) `shop_price` and Market (`#20`) F1 `market_retail_modifiers` (clamped
  `ch ∈ [−0.20, +0.20]` + universal bounds `f_buy_mod >= 0.56` / `f_sell_mod <= 1.32`, matching `entities.yaml:237`);
  activates `buy_price_pct` and `sell_price_pct` strictly for Tier-1 finished retail stalls + `#30` Tier-1 finished
  haggle only.

## Tuning Knobs

Ranges marked *derived* follow from another constraint in this GDD or an approved one.

| Knob | Value | Safe range | What it moves |
|---|---|---|---|
| `roll.mean` / `roll.sd` | 45 / 16 | 40–50 / 12–20 | Talent rarity: Supreme 0.54 %, Heavenly 0.033 % |
| `grade_bands` | 30 / 60 / 85 / 99 / 100 | keep in order | How talents are labelled |
| Effective talent clamp | 1–150 | upper 120–157 (legacy `presence_price` loop constraint superseded 2026-11-29 by Market `#20` F1 `ch ∈ [−0.20, +0.20]` clamp and universal `0.56`/`1.32` bounds) | How far modifiers can push a talent |
| `stage_power_step` (Realms & Bottlenecks) | 0.37 (2026-12-10 user ruling: geometric `stage_mult = (1 + 0.37)^s` = `1.00 / 1.37 / 1.8769 / 2.5714`) | 0.30–0.40; *derived* hard limit `< 0.442` (since `1.442^3 ≈ 3.0`, staying below `3×` Divine Sense realm multiplier, strictly monotonic) | The in-realm ladder against the great-breakthrough jump |
| Realm multipliers and bases | as Formulas C | each realm ratio ≥ (1 + 3 × step)² (*derived*) | Realm jumps |
| `than_thuc_per_than_hon`, `khi_huyet_per_can_cot` | 1.0, 10 | ±50 % | How much soul strength and physique matter |
| `linh_luc_conversion` (#4) | 0.20 | 0.05–0.25 | #4's spiritual power: about +22 % at CF at physique 45, about +50 % at physique 100 |
| `dan_doc_divisor` (cultivation) | 200 | 200–400; *derived*: below 200 the slowdown would exceed the −50 % that Formula D's 0.5–1.0 output range promises | The cultivation slowdown at full toxicity (−50 % at 200) |
| `toxicity_effect_divisor` (pills) | 100 | 100–200 | Pill potency at high toxicity |
| `quality_effect_step` | 0.25 | 0.15–0.35 (*guess*) | How much a pill's quality raises its effect |
| `realm_scale_penalty` | 0.1 | 0.05–0.25 (*guess*) | How little a pill made for a lower realm still does |
| `cleanse_potency_floor` | 0.25 | 0.1–0.5 | How well cleansing works at toxicity 100 |
| `dan_doc_natural_decay`, `dan_doc_decay_per_purity` | 1.0, 0.05 | 0.5–2.0, 0.02–0.08 | Toxicity recovery; Water's value |
| `resist_factor_min` / `resist_factor_max` | 0.1 / 2.0 | 0.05–0.25 / 1.5–2.0 | Resistance floor and how much penalties bite |
| `failure_tam_ma_gain` (Realms & Bottlenecks) | 15 | 10–20 and at most `nascent_tam_ma_max`, as in Realms & Bottlenecks | Retry cost |
| `tam_ma_natural_decay` | 0.25 | 0.15–0.25; *derived*: Realms' n_90 (⌈90 ÷ (15 − decay × T_r)⌉) must stay at 7–10, which holds up to about 0.256 (at 0.5 it is 8 / 11 / 12 / 28) | Heart demon recovery |
| #25 threshold, divisor, deviation bonus | 50, 2, +100 | 40–60, 2–4, 50–100 | #25's reward and risk |
| `tam_ma_backlash_divisor` | 2 | 2–4 | How much Dao heart protects |
| `backlash_death_tam_ma_threshold` | 90 | 80–95 | When a deviation kills |
| `injury_recovery_frac_per_season` | 0.25 | 0.15–0.4 | How long injuries last |
| `failure_khi_huyet_loss_frac` | 0.4 | 0.2–0.5 | Injury from a failed breakthrough |
| `herb_growth_pct_per_purity`, `mission_income_pct_per_purity` | 0.8 % | 0.4–1.0 % | Wood's and Metal's value |
| `field_plots_per_purity` | 0.04 | 0.02–0.06 (a guess) | Land; `max_plots` removed 2026-11-10 (no caps) |
| Fortune reward ceiling | 0.75 + 0.005 × fortune | base 0.6–0.9 | LLM reward size |
| Fortune in checks, duels | 0.002, 0.001 per point | 0–0.004, 0–0.002 | Luck against skill |
| `mi_luc_price_per_point` *(deprecated legacy `presence_price`)* | 0.004 | Superseded 2026-11-29 by Regional Economy (`#43`) `shop_price` and Market (`#20`, Approved) F1 `market_retail_modifiers` (`ch = clamp((eff(mi_luc) − 50) × 0.004, −0.20, +0.20)`, universal `f_buy_mod >= 0.56` / `f_sell_mod <= 1.32`) | Tier-1 finished retail prices (`#20`) |
| Precision grid | 0.1 / 0.01 / 1 | fixed (Đạo Đồ, Formulas F) | Stacking |
| `ngo_tinh_divisor` | 200 | 150–300 | How much comprehension speeds cultivation: ×1.225 at 45 (200), ×1.30 at 45 (150). Moving it moves every realm's years (Realms years table) |
| `bonus_curves` (was `bonus_ceilings`) | `herb_growth_pct` 10, `lifespan_frac` 0.15 as curve scales; `alchemy_success` now dampens failure (2026-11-10) | `herb_growth_pct` k 5–10 and `lifespan_frac` 0.10–0.15, at most the current values until the bot run (AC-CG-60) confirms headroom; *derived*: the derived limit is Realms' `bonus_ceiling_target`: with `gate_factor` set to 1, each gate's birth-mix mean S at the reference stack through the curves, best plot play and one talisman ≤ 0.45, measured ≤ 0.48 (Realms AC-CG-60), which owns the computed figures. The target covers lives without extra plots; those are builds outside the target, per Realms AC-CG-60. Penalties apply after the curve (rule 14) | How far a dedicated alchemy build can push breakthrough odds and lifespan |

## Visual/Audio Requirements

Deferred to the Game UI GDD (system 37). Intent: grades get distinct colours, from Lower
to Heavenly; heart demon at 20 and above, and again at 90 and above, reads as danger.

## Game Feel

Not specified at this tier. Intent: the sheet should read like a cultivator's self-
knowledge. A roll of a Supreme talent should feel like news, and a modifier's source
should always be one `explain` away.

## UI Requirements

These apply to the Debug Terminal now and to the Game UI later.
- **The sheet.** It shows the six talents with base value, effective value and grade; the
  state values with their ranges; the four derived values; and the craft mastery levels.
- **`explain <stat>`.** It prints every source of any stat or derived value, every clamp
  line and the tree's curved share.
- **Thresholds.** Heart demon shows its bands (20, 50, 90) and the current qi deviation
  chance. Toxicity shows its cultivation and pill penalties. Vitality shows its band.
- **Warnings** (Advisor):
  - a pill whose potency will be cut by toxicity;
  - a talent pill that cannot be taken;
  - before a Nascent Soul attempt, heart demon high enough that one more failed
    breakthrough (its gain after resistance) would push it above 20.

## Cross-References

| Document | Relationship |
|---|---|
| `design/gdd/dao.md`, `modifiers.md`, `effects.md` | Dao stat lines and Effects as sources; the Stat List; Effect payloads |
| `design/gdd/combat.md`, `combat-defence.md`, `combat-damage-types.md` | Combat keys, defence in points, vitality after a fight |
| `design/gdd/thien-kiep.md`, `quests.md` | `tribulation_tempered` and `quest_boon` modifiers |
| `design/gdd/game-concept.md` | Character Stats (three layers, draft formulas), birth modes, Pillars 2 and 3 |
| `design/gdd/canh-gioi.md` | Stage multiplier (Formulas B), heart demon gain and decay, the Nascent Soul condition, qi deviation (rule 10, which must read `qi_deviation_pct`); Realms Formulas D (pill supply reads `herb_growth_pct`, `alchemy_success` and h); `bonus_ceiling_target` (AC-CG-60); this GDD answers its Open Questions 6 and 7 |
| `design/gdd/dao-do.md` | Dao mark modifiers, stat weights and precision (Formulas F), capabilities #4 and #25, the tree's breakthrough curve (`tree_breakthrough_k`) |
| `design/gdd/linh-can.md` | Element purities, base element count, root variant role lines and the generating-pair `cultivation_speed_pct` modifiers that enter the sheet |
| `design/gdd/cong-phap.md` | Technique bonuses through the provider interface, `tech_power` (Formulas C), and the slot-dependent lifespan years that Realms rule 14's confirmation covers |
| `design/gdd/artifact-refining.md` (`#16`, Approved) | `luyen_khi` mastery (0–9), `refining_success` (`D`, `Khí Đạo`/`Luyện Bảo` label rename), `refine_grade_chance` (`F (pp)`), `artifact_slots` (Cap `#3` `+1` slot, `precision_overrides: 1`) |
| `design/gdd/talismans.md` (`#18`, Approved) | `phu_luc` mastery (0–9), finalized keys `talisman_success` (`D`), `talisman_power_pct` (`I`), `talisman_keep_pct` (`F (pp)`), `talisman_stock` (`F`, integer), `talisman_ink_pct` (`I`, lower=better) |
| `design/gdd/spirit-beasts.md` (`#19`, Approved) | `ngu_thu` mastery (0–9), finalized keys `taming_chance` (`D`, superseding `taming_success`), `beast_slots` (`precision_overrides: 1`), `swarm_control_pct`, `companion_power_pct` (multiplicative `I`), `companion_speed_pct`, `companion_health_pct` (`"Companion Vitality / Endurance"`, `out_of_fight`), `bonus_slots` (`precision_overrides: 1`, Cap `#17` `−1`) |
| `design/gdd/market.md` (`#20`, Approved) & `regional-economy-trade.md` (`#43`) | Supersedes `presence_price` via `#43` `shop_price` and `#20` F1 `market_retail_modifiers` (`ch ∈ [−0.20, +0.20]`, universal `0.56`/`1.32` bounds); activates `buy_price_pct`/`sell_price_pct` for Tier-1 finished stalls + `#30` Tier-1 finished haggle only |
| `design/glossary.md` | Terms |
| `assets/data/character_attributes.json`, `character_stat_labels.json`, `character_elements.json` | The data this GDD's keys change |
| `src/gameplay/character/stat_sheet.gd`, `character_rules.gd`, `src/gameplay/items/pill_effects.gd` | The code that builds this GDD |

## Acceptance Criteria

Drafted with `qa-lead`, which recomputed every GDD number in double precision.

- **Gate levels.** Logic, Integration and UI are BLOCKING; Config/Data is ADVISORY.
- **Logic suites** live in `tests/unit/character/` and **integration suites** in
  `tests/integration/character/`. Both extend `DaoTestSuite`, use an injected seeded RNG
  or stub, and compare floats with `assert_near` at 1e-6 unless stated.
- **UI evidence** is a debug-terminal transcript in
  `production/qa/evidence/debug-terminal/`.

**Talents**

- **AC-CS-01** [Logic] Formula A, statistical test. 200,000 Fated rolls from a fixed
  seed:
  - every value is an integer in 1–100;
  - grade shares are Lower 18.2 % ±0.5, Middle 65.1 % ±0.5, Upper 16.1 % ±0.5, Supreme
    0.54 % ±0.15 and Heavenly 0.033 % ±0.020 (percentage points);
  - raw values below 0.5 are 0.27 % ±0.06;
  - the same seed repeats the same sequence.
- **AC-CS-02** [Logic] Formula A. Stub raw values 72.4 / 103 / −3 / 30.49 / 30.5 give 72
  Upper / 100 Heavenly / 1 Lower / 30 Lower / 31 Middle.
- **AC-CS-03** [Logic] Rule 3. Bases 1, 30 → Lower; 31, 60 → Middle; 61, 85 → Upper;
  86, 99 → Supreme; 100 → Heavenly.
- **AC-CS-04** [Logic] Rule 2, Self-made birth.
  - All talents at 100 is accepted, and achievements are off: a stub achievement store
    receives no writes.
  - A value of 0 or 101 is rejected at input.
  - A Fated birth keeps achievements on.
- **AC-CS-05** [Logic] Rule 2. An origin's +5 fortune turns 98 into 100 (clamped) and 40
  into 45; the other talents are unchanged.
- **AC-CS-06** [Logic] Rule 4, Formulas D and edge cases. A fixture talent pill gives
  comprehension +5, with 2 uses, quality 0 and recipe toxicity 0, taken at toxicity 0.
  - From base 45: the pills give 50, then 55. The third is refused, is not consumed, and
    carries its own reason.
  - At base 100 it is refused and not consumed.
  - At base 97 it is consumed, gives 100, and its preview shows +3.
  - `talent_gain`: value 5 at potency 1.5 gives 8; value 2 at potency 0.75 gives 2; value 2
    at potency 0.48 and at potency 0 each give 1.
- **AC-CS-07a** [Logic] Rule 4 and edge cases. An event effect of −10 on base 5 gives 1,
  Lower, with the effective value still 1 or more.
- **AC-CS-07** [Logic] Rule 4.
  - Climbing QR → FE → CF never changes comprehension base 45.
  - A perk's +10 shows as a sheet modifier with the perk as its source, for an
    effective 55.
  - An event's +3 on base 99 gives 100.
- **AC-CS-08** [Logic] Formula B, for each of the six talent keys:
  - 45 + 10 = 55;
  - 5 − 10 → 1, with a clamp line;
  - 100 + 60 → 150, with a clamp line;
  - base 58 + 10 = 68, with the grade shown as "Upper (base Middle)" (rule 5, amended 2026-11-25; was Middle);
  - for comprehension only: base 45 with `quick_minded` tier 3 shows "Upper (base Middle, Genius +20)"; for each key,
    base 45 + 5 shows "Middle" alone and base 100 + 30 shows "Heavenly" alone.

**State**

- **AC-CS-09** [Logic] Formula D, a toxicity-10 pill.
  - Resistance 20 / 95 / −100 / −150 gives a gain of 8.0 / 1.0 / 20.0 / 20.0.
  - A toxicity-10 pill with resistance 0 taken at toxicity 95 gives 100, not 105.
- **AC-CS-10** [Logic] Formula D example.
  - Potency is taken before the toxicity is added: +90.0 cultivation base (80.4 would
    fail).
  - Toxicity goes to 46.4, the cultivation multiplier is 0.768, and the next season's
    toxicity is 41.9.
- **AC-CS-11** [Logic] Rule 7.
  - At toxicity 100 without the flag: cultivation ×0.5 and a normal quality-2 pill's
    potency is 0.
  - With `dan_doc_no_penalty`: cultivation ×1.0 and the pill's potency is 1.5.
  - `pill_effect_pct` −150 gives potency 0.
  - A quality-0 lower-realm pill at toxicity 0 has potency 0.1.
- **AC-CS-12** [Logic] The cleansing floor, quality 0.
  - At toxicity 100: a toxicity cleanser and a heart demon calmer each have potency 0.25;
    a normal pill has 0.
  - At toxicity 80 a cleanser has 0.25; at 50 it has 0.5.
- **AC-CS-13** [Logic] Formula D decay.
  - Water 0 and no bonus decay 1.0 a season.
  - Toxicity 0.6 decays to 0.
  - `dan_doc_decay` −2 gives a decay of 0.
- **AC-CS-14** [Logic] Rule 8, Formula E. From a failed breakthrough's +15:
  - resistance 0 / 20 / −10 / 95 / −150 gives 15 / 12 / 16.5 / 1.5 / 30;
  - `safe_failure` at −10 gives 8.25, but an event's 15 is not halved;
  - #9's +2 at resistance 50 gives 1.0;
  - heart demon 95 + 15 gives 100.
- **AC-CS-15** [Logic] Formula E decay. 15 falls to 13.0 after 8 seasons; 0.1 falls to 0.
- **AC-CS-16** [Logic] Formula E example (Dao heart 30, 8 seasons apart):
  - heart demon after failures 1–4 is 15 / 28 / 41 / 54;
  - the qi deviation chance is 0 / 13 / 26 / 39 %, or 0 / 26 / 52 / 78 % with #25;
  - #25's attack line (+27.0) appears only after failure 4.
- **AC-CS-17** [Logic] Formula E clamps.
  - Heart demon 100 with Dao heart 1 and #25 gives 100 %.
  - 10 / 30 gives 0 %.
  - `qi_deviation_pct` −150 gives 0 %; +50 at 54 / 30 gives 58.5 %.
  - Dao heart 30 + 10 makes heart demon 54 give 34 %, proving the effective value is
    used.
- **AC-CS-18** [Integration] Gain before roll (Realms rule 10). Dao heart 30, stub draw
  0.70:
  - heart demon 80, then a failure → 95, chance 80 %, deviation, death. Rolling first
    would give 65 % and no deviation, so that fails the test;
  - heart demon 70, draw 0.69 → 85, a deviation that isn't fatal, vitality 0.05;
  - a forced deviation from 75 reaches exactly 90 and is fatal; from 74.9 it reaches 89.9
    and is not.
- **AC-CS-19** [Integration] The Realms failure contract. A failed FE→CF pill attempt
  with resistance 20:
  - heart demon +12.0, vitality 1.0 → 0.6;
  - with `safe_failure`, heart demon +6.0;
  - a knockout without #9 leaves heart demon unchanged, and with #9 adds +2.0 before
    resistance (provisional until the Combat build story lands; not blocking).
- **AC-CS-20** [Logic] Formula F, in tenths of a percent:
  - a failure: 1000 → 600 → 850 → 1000;
  - a deviation: 50 → 300 → 550 → 800 → 1000;
  - a failure at 300 → 50;
  - a failure at 50 → 50, still alive;
  - an event effect of 50 % at 1000 → 500, still alive;
  - an event effect of 15 % at 50 is fatal: the character is dead;
  - the same event with capability #5 unused: alive at 50, one stage lower;
  - a great breakthrough at 550 → 1000.
- **AC-CS-21** [Logic] Rule 17, #4's boundary.
  - Holding #4 at vitality 0.299, the −20 attack line is present.
  - At 0.05 plus one recovery (exactly 300) and at 0.30 set directly, it is absent.
  - Without #4 there is no line at 0.05.

**Derived values**

- **AC-CS-22** [Logic] Formula C table at talent 45. All 40 cells match the exact floats
  within 1e-6 (for example 65.25, 9,787.5, 580,000). The display rounds half away from
  zero, giving 65, 196, 653, 1,958 and 9,788.
- **AC-CS-23** [Logic] Formula C example. Divine sense 780.0; with `than_thuc_pct` +50,
  1,170.0.
- **AC-CS-24** [Logic] Floors.
  - `khi_huyet_pct` −150 → maximum vitality 1.
  - `linh_luc_pct` −200 → spiritual power 0.
  - `than_thuc_pct` −100 → divine sense 0.
- **AC-CS-25** [Logic] Rule 17, #4. CF ×1.00, physique 45:
  - spiritual power 6,000 without it, 7,350 with it;
  - with `linh_luc_pct` +50 it is 10,350, not 11,025;
  - adding `khi_huyet_pct` +20 gives 10,620.
- **AC-CS-26** [Integration] Realms' stage multiplier.
  - Stage 0 → 3 raises all four derived values ×1.45 (within 1e-6).
  - A stage loss from 2 to 1 moves all four from ×1.30 to ×1.15 together.
  - CF → NS takes divine sense from 652.5 to 1,350.
- **AC-CS-27** [Logic] An NPC and the player with identical inputs get identical derived
  values and qi deviation chance.
- **AC-CS-28** [Logic] Formula G.
  - Wood 60 with `herb_growth_pct` +10 → curve 6.93 → 1.48 × 1.069315 = 1.5826 (±1e-4); Metal 50 → 1.4.
  - Wood 60 with `herb_growth_pct` sources summing to +40 → curve 16.09, with a curve line (40 → 16.1) → 1.718.
  - Earth 60 with +3 → 8 plots.
  - Earth 100 with +7 → 14 (no upper bound); Earth 0 with −5 → 1.
  - Wood 150 → 1 + 0.008 × 150 = 2.2 before the bonus (purity past 100, Spiritual Roots rule 8a).
  - Metal 150 → mission income 1 + 0.008 × 150 = 2.2 before the bonus; Earth 150 → 3 + ⌊0.04 × 150⌋ = 9 plots;
    Water 150 → pill-toxicity decay +7.5 (0.05 per purity point, as Water 60 gives +3.0).
  - `herb_growth_pct` −150 → 0.
  - Plots are an integer.

**Stat sheet**

- **AC-CS-29** [Logic] Rule 13.
  - `attack_pct` +10 and +15 give multiplier 1.25, not 1.265.
  - −150 gives 0.
  - A flag at +1 is on; at +1 −1 or −1 it is off.
- **AC-CS-30** [Logic] Rule 12.
  - *(Provisional until Spirit Fields mastery and timed consumables have a built path,
    Open Question 6; it waits on the Spirit Fields and Item DB timed-consumable stories.)* Twelve modifiers, one
    from each of rule 12's twelve source kinds, keep
    their {source, stat, value} and sum to the total.
  - Unequipping a treasure removes its modifiers in the same call.
  - Artifact-local keys appear in no sheet total.
- **AC-CS-31** [Logic] Rule 14.
  - Tree 5.0 + 4.5 plus a perk's 12 → 6.262 + 12 = 18.262 (±1e-3), with a curve line from 9.5 to 6.26.
  - Tree 3.0 + 4.0 plus the perk → 5.029 + 12 = 17.029.
  - The perk alone → 12.0.
- **AC-CS-32** [Integration] Pill attempts use effective talents and the curved tree
  share, at FE→CF rank 0 with no talisman, tree 9.5 pp and a perk's 12 pp:
  - Realms receives q_tree 0.0626 and q_bonus 0.12 (the q values below are to be recomputed in Realms' revision
    with the curved q_tree);
  - effective comprehension 20 (base 10 + 10) and Dao heart 20: the extras are 0.095, under
    the ceiling, and q = 0.26 (the base talents would give 0.255);
  - clamp case: comprehension 55 and Dao heart 40 effective: the extras are 0.1175, clamped
    to 0.10, and q = 0.265 (Realms AC-CG-25).
- **AC-CS-33** [Logic] Formula I, computed values.
  - #25 at heart demon 54.25 is stored as 271 units, at 50.1 as 250.
  - A computed 3.456 is stored as 345.
  - Ten +0.1 modifiers sum to exactly 10 units.
- **AC-CS-34** [Logic] Formula I, authored values.
  - `khi_van` 0.29 / 0.57 / 1.13 is stored as 29 / 57 / 113 units. A naive
    `floor(x * 100)` gives 28 / 56 / 112, so run it first and watch it fail.
  - An off-grid authored value (`field_plots` 2.5) fails validation.
- **AC-CS-35** [Logic] Rule 15.
  - A fixture with the key `atack_pct` fails validation, naming the key and its source.
  - Every rule 15 key passes.
  - [Integration] The same key in an LLM fill is repaired by the Đạo Đồ's validator
    and never reaches the sheet.
- **AC-CS-36** [Config/Data] Parameter keys.
  - Every listed `derived` value is present.
  - `stage_power_step` is one global 0.37 with geometric `stage_mult = (1 + 0.37)^s` (`1.00 / 1.37 / 1.8769 / 2.5714`; 2026-12-10 user ruling, was 0.15).
  - The renamed `…_frac` keys are present and the old `…_pct` names are gone.
  - `vitality_floor` exists only as `breakthrough.vitality_floor`.
  - Every rule 15 key has a label entry with its unit, and the six talents show their
    `character_attributes.json` names.

**Capabilities**

- **AC-CS-37** [Integration] Rule 16. Opening notable #4 adds id 4; granting it again
  keeps the set at size 1; the sheet shows #4's lines.
- **AC-CS-38** [Integration] Rule 12. A Dao mark giving comprehension +1.5 lands with
  source exactly `Đạo Đồ: <name> #<id>`, and effective comprehension rises by 1.5.
- **AC-CS-39** [Logic] Rule 18, #25.
  - The attack line is absent at heart demon 50.0, +25.0 at 50.1, and +27.1 at 54.25.
  - At 30 there is no attack line but `qi_deviation_pct` +100.
  - Without #25 there is neither line.
- **AC-CS-40** [Integration] Realms reads `qi_deviation_pct`. Heart demon 54, Dao heart
  30, draw 0.70: with #25 the roll uses 78 % and deviates; without it, 39 % and no
  deviation.
- **AC-CS-41** [Logic] #4 and #25 together, at heart demon 60 and vitality 0.2: attack
  lines −20 and +30, multiplier 1.10.

**Economy factors**

- **AC-CS-42** [Logic] Formula H, fortune.
  - Fortune 55 → reward ceiling 1.025, alchemy crit 0.0825.
  - Fortune 50 → 1.0; 1 → 0.755; 150 → 1.5.
  - Base 50 + 5 gives 1.025 (the effective value).
- **AC-CS-43** [Logic] Formula H, checks.
  - Stat 60, difficulty 50, fortune 70 → 0.64; when evading with stealth 10 → 0.74.
  - A fortune check omits the fortune term: fortune 70, difficulty 50 → 0.70, not 0.74.
  - The chance clamps to 0.95 and 0.05.
  - Duel fortune 80 against 30 → +0.05, kept within 0.02–0.98.
- **AC-CS-44** [Logic] Formula H, presence (`presence_price` pricing **deprecated / superseded 2026-11-29** by Regional Economy `#43` `shop_price` and Market `#20` F1 `market_retail_modifiers`, `entities.yaml:237` — active retail pricing & anti-arbitrage verification owned by `market.md` `AC-MK-07a` / `AC-MK-07b` with clamped `ch ∈ [−0.20, +0.20]` and universal bounds `f_buy_mod >= 0.56` / `f_sell_mod <= 1.32`).
  - **Active:** The NPC attitude term published is `eff(mi_luc) − 50`.
  - **Active:** Retail charm clamps cleanly to `ch = clamp((eff(mi_luc) − 50) × 0.004, −0.20, +0.20)` (presence 70 → `+0.08`; presence 100 and 150 both clamp to `+0.20`; presence 1 → `−0.196`).
  - *(Legacy `presence_price` baseline on value 1,000, superseded by `AC-MK-07a`/`AC-MK-07b`)*: presence 70 → buy 1,380, sell 648; presence 1 → value 1 sells for 1; single-rounded Formula I `1e-6` tolerance keeps exact integer products exact, and buy never falls below sell.

**Persistence**

- **AC-CS-45** [Logic] An in-memory round trip keeps every value equal: talent bases,
  state values, craft mastery, the capability set {4, 25}, the lifespan bonus from pills
  and pill use counts. The derived values match after load.
- **AC-CS-46** [Logic] Load hardening.
  - A save with no capabilities loads an empty set.
  - Heart demon 120 → 100, and toxicity −5 → 0.
  - Each clamp logs exactly one warning.

**UI (debug terminal transcripts)**

- **AC-CS-47** [UI] The sheet shows:
  - talents as base / effective and grade, e.g. "45 / 55 Middle";
  - presence by its label;
  - state values with their ranges, the four derived values and craft mastery.
- **AC-CS-48** [UI] `explain`.
  - `explain breakthrough_chance` shows two Đạo Đồ lines, the curve line 9.5 → 6.26, the
    perk +12 and a total of 18.26.
  - `explain mi_luc` at 5 − 10 shows the clamp to 1.
- **AC-CS-49** [UI] Thresholds.
  - Heart demon 54 shows the 20 / 50 / 90 bands and 39 % (78 % with #25).
  - Toxicity 46.4 shows cultivation ×0.768 and potency ×0.536.
  - Vitality 0.25 shows "critical".
- **AC-CS-50** [UI] Advisor warnings *(migrated to `design/gdd/guidance-layer.md`, Designed — warning IDs `pill_toxicity_cut`, `talent_pill_refused`, `pre_ns_tam_ma`)*:
  - a pill whose potency will be cut;
  - a talent pill refused at 100 and one with its uses spent, each with its own reason;
  - heart demon one failure away from 20 before a Nascent Soul attempt: with resistance
    20 (a failure adds 12), heart demon 9 warns (9 + 12 = 21) and 8 does not (8 + 12 = 20,
    which is not above 20).

- **AC-CS-51** [Logic] Rule 13, per-element stacking. With 3 base elements,
  `cultivation_speed_per_element_pct` +2 adds 6 to the cultivation speed percentage. With
  `cultivation_speed_pct` +10 as well, the rate multiplier is 1.16.
- **AC-CS-52** [Logic] Lifespan stacking. A realm lifespan of 200 (k = 0.15 × 200 = 30), a pill bonus of 10,
  `lifespan_years` +5 and `lifespan_pct` +10 give a bonus of 30 · ln(1 + 15 / 30) = 12.16 and a cap of
  (200 + 12.16) × 1.10 = 233.4. With `lifespan_years` +30 instead, the bonus is 30 · ln(1 + 40 / 30) = 25.42 and the
  cap is 248.0, with a curve line (Realms rule 14).
- **AC-CS-53** [Logic] Formulas J. Effective comprehension 1 / 45 / 50 / 100 / 150
  gives `comp` 1.005 / 1.225 / 1.25 / 1.5 / 1.75 with `ngo_tinh_divisor` 200, and the
  rate breakdown's comprehension line shows that value. A +10 comprehension modifier
  at base 45 gives 1.275.
- **AC-CS-54** [Logic] Rule 14, bonus curves.
  - Two technique `herb_growth_pct` 25 lines plus a tree +6 give 10 · ln(6.6) = 18.9, with a curve line; Wood purity
    50 still multiplies herb growth by 1.4 on top.
  - Penalties after the curve: a +60 source with a −20 penalty gives −0.5, with a curve line (60 → 19.5) and a
    separate penalty line; a +5 with a −20 gives −15.9; +8 and +6 give 10 · ln(2.4) = 8.8.
  - *(Provisional until system 14 defines the mastery curve.)* A Spirit Fields mastery `herb_growth_pct` +6 with a
    technique +8 gives 8.8; the breakdown names the +6's source as the Spirit Fields craft.
  - `alchemy_success` 2 + 2 turns a 50 % failure chance into 48.1 %; +2, +2 and +3 into 46.7 %; a total of −100 or
    −150 leaves it at 50 % (floored at 0, no division by zero).
  - At QR (base lifespan 120, k 18), a lifespan pill of 10 plus two `lifespan_years` 15 lines give
    18 · ln(1 + 40 / 18) = 21.1; at FE (200, k 30), a pill of 10 plus one `lifespan_years` 15 line gives
    30 · ln(1 + 25 / 30) = 18.2.
  - `field_plots` and `lifespan_pct` are not curved.
  - A stored lifespan sum of 40 counts 21.1 in QR, 25.4 in FE and 32.1 in CF (k 75), with the raw sum unchanged.

- **AC-CS-55** [Logic] Rule 19, #2. Holding #2 adds a `than_thuc_pct` +20 line, and divine
  sense at CF ×1.00 with soul strength 45 goes from 450 to 540. Without #2 there is no
  line.
- **AC-CS-56** [Config/Data] Rule 14, `lifespan_pct` (reconciled 2026-11-28 for the live v5 Đạo Đồ map). Across the
  destiny perks and the tree keystones (whose lines are exact under Đạo Đồ rule 4), the only `lifespan_pct` sources
  are `tho_nguyen` (+20) and the v5 keystone Sun That Never Sets (Bất Lạc Nhật, `#8995`, +6.6 — replacing the
  placeholder Wood keystone Vạn Cổ Trường Thanh +25), summing to **+26.6 ≤ +45** (verified by
  `tests/unit/character/character_stats_test.gd:test_lifespan_pct_sources_stay_inside_the_bound_ac56`). At QR with
  two +15 arts (lifespan bonus 17.7), the cap is `(120 + 17.7) × 1.266 = 174.3` with the live pair (and
  `(120 + 17.7) × 1.45 = 199.7` at the +45 ceiling).
  - *Reconciliation with v5 tree small and notable lines:* The 2026-11-19 v5 content pass placed **158**
    purity-scaled small and notable `lifespan_pct` lines across the tree (reported to the user 2026-11-19; **131**
    small/notable lines — 104 small + 27 notable, making 132 total with the keystone — remain in
    `assets/data/dao_do_map.json` after `content-decisions.md` #34's `breakthrough_spread` converted 26 lifespan
    notables into `breakthrough_chance`). Those small and notable tree lines are excluded from the +45 perk-and-keystone
    bound pending the user's Đạo Đồ content review (Open Question 7); Đạo Đồ v5 loader and Stage 11B balance runs
    confirmed that Realms gate targets hold with them live.
- **AC-CS-57** [Integration] Heart demon thresholds. A template with `requires_tam_ma` 20
  is not eligible at 19.9 and is eligible at 20.0; the Nascent Soul condition holds at 20.0
  and fails at 20.1.

**Not testable here, by design:**
- That only the Đạo Đồ adds capabilities: a code-review and API-shape item.
- Event effects "inside the budget": blocked by Open Question 4.
- Combat-owned pieces beyond the fortune delta, and NPC `npc_effect` values (Đạo Đồ
  GDD).
- The talents' unbuilt roles, the attitude scale and Visual/Audio: Open Questions 2–5.

## Open Questions

| # | Question | Owner | Blocks |
|---|---|---|---|
| 1 | ~~Spiritual Roots' purity rules and each root mutation's modifiers~~ **Answered 2026-11-04 by the Spiritual Roots GDD:** the purity rules and variant roles are in `linh-can.md` (redesigned 2026-11-04); the values here follow it | — | — |
| 2 | ~~What attack and defense mean in combat, and how combat uses vitality~~ **Closed 2026-11-10:** the Combat GDDs answer it (health starts at max(v, `v_c`) of its maximum; the vitality floor applies after a fight, Edge Cases) | — | — |
| 3 | The NPC attitude scale that presence feeds | NPC Interaction GDD | Formulas H |
| 4 | Event Engine budgets for talent, heart demon and vitality effects | Event Engine GDD | Rule 4 (event talent changes) |
| 5 | The talents' unbuilt roles: soul strength's formation complexity and detection | the respective systems | Rule 1 |
| 6 | Specified here, not built yet: the provider interface for modifier sources; a talent pill's gain preview (AC-CS-06); the Advisor's per-pill warnings and the Nascent Soul heart demon warning (AC-CS-50; only the general toxicity and heart demon warnings exist); the vitality band names and heart demon bands on the sheet (AC-CS-49); load-time rejection of unknown stat keys and off-grid authored values (AC-CS-34, AC-CS-35); capability #9's +2 heart demon; Spirit Fields mastery's `herb_growth_pct` and timed consumables as sheet sources (AC-CS-30); automated tests for most ACs (`tests/unit/character/` covers few, and none carry AC ids) | implementation story | Building this GDD |
| 7 | ~~`lifespan_pct` is outside the lifespan ceiling; who may grant it?~~ **Answered 2026-11-05 (user decision); reconciled 2026-11-28:** exact-scale perk + keystone sources stay inside the +45 bound (`tho_nguyen` +20 and v5 keystone Sun That Never Sets `#8995` +6.6 = +26.6 ≤ +45; rule 14, AC-CS-56). Still open for the user's Đạo Đồ content review: the v5 tree's 158 filled small/notable `lifespan_pct` lines (131 small/notable remaining in `assets/data/dao_do_map.json` after #34's `breakthrough_spread`), which sit outside the +45 perk-and-keystone bound, and any future Way/treasure source. Both the v5 loader pass (2026-11-20) and Stage 11B (2026-11-28) confirmed Realms gate targets hold with the live v5 tree | user, Realms & Bottlenecks | Đạo Đồ content review; any new `lifespan_pct` source |
| 8 | **Realms calibration after the no-caps change (2026-11-10).** The rule 14 ceilings became curves, `alchemy_success` dampens failure and `max_plots` is gone. Realms' gate odds assumed the ceilings and 12 plots at most (12 plots already gave 0.78–0.88 against the 0.30 target): re-run its calibration and, if a gate drifts, tune the curve scales, not caps (review D4: Realms first). Realms text to revise: rule 14 (lifespan "at most 15 %"), Formulas D (`n_plots` clamp to 12, `p_brew`'s additive `alchemy_success`, `herb_growth_pct` "at most 10"), AC-CG-60, its Open Question 12, the `bonus_ceiling_target` note; the tree share is now a curve (Đạo Đồ Formulas F) | user, systems-designer | Realms & Bottlenecks |
