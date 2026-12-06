# Act VIII: Narrative & Choice Architecture Rubric (`RUBRIC_STRUCTURE.md`)

- **Authority**: `@literary-critic-1` (VETO power over Wave 1 Outlines & Wave 2 JSON Drafts)
- **Applies to**: `@origins` (6 stories, 18 pulses, 18 hooks, 9 quests), `@hoa-than` (8 stories, 6 pulses, 6 hooks, 8 quests, 4 CastLife, 2 SWEs), `@dao-ways` (12 stories, 12 hooks).
- **Pairs with**: `RUBRIC_PROSE.md` (`@literary-critic-2`) and `LORE_BRIEF.md` + `CROSSLINK_CONTRACT.json` (`@lore-advisor`).

---

## 0. Diagnosis From Live Game Data (Why This Gate Exists)

Sampling 304 live stories in `assets/data/events_stories.json` reveals the exact gap between unforgettable arcs and factory-line filler:

| Benchmark | What Works / What Broke | Lesson for Act VIII |
|---|---|---|
| **GOLD**: `story_a5_02_western_drought_rain`, `story_a5_03_dynastic_wedding_intrigue` | Genuine **branching stage tracks** (`s3_rain/s4_rain` vs `s3_stones/s4_stones`; `s3_union/s4_union` vs `s3_leverage/s4_leverage`), mid-branch switching, story-scoped flags + `var_cmp`, **0 filler duels**. | Real forks reshape *what scenes happen next*, not just the final reward box. |
| **GOLD**: `story_a7e_01` (*Phiên Xử Đêm Mưa*), `story_a7p_01` (*Đệ Cửu Khúc Vãn Ca*), `story_a7o_01` (*Tấm Bài Đá Nứt*) | Specific institutional rot (soul-lantern dungeon coup; aging elder's worn bronze oar; doctored ration wax seals), world-flag & rank hooks (`ov_act7_era_1315_thunder_ridge_rift`, `sect_rank_min`). *(Flaw in `a7e_01`: all 4 endings set the exact same `ov_act7_night_rain_tribunal = true`.)* | Ground conflict in concrete stakes, power hierarchies, and era history—and don't erase the player's ending into one flat flag. |
| **ROT**: Act VII aggregate (`128` stories) & `story_a7w_01` / `story_a7w_41` | **122/128** locked to 4 linear stages, **128/128** 1 scalar var, **128/128** mandatory combat (95 with 2 duels, **0** non-combat arcs), **0** stage-forking tracks. Way trials repeat *elder prop riddle → spar where losing still advances → philosophy quiz → platform duel OR risk-free `var_cmp >= 3` win-button*. | **BANNED in Act VIII.** No assembly-line 4-stage templates, no toothless "fail forward", no strictly dominated win-buttons. |

---

## 1. The Irreplaceable Thesis Test (AUTO-VETO Gate)

Every story MUST shatter if you swap out its core subject:
- **`@origins` (`story_a8o_01..06`)**: Must be **impossible** for the other two origins. A *Tán Tu* story hinges on lacking institutional shelter, unregistered veins, or debt-brokers; a *Gia Tộc* story hinges on bloodline obligations, heir/marriage ledgers, or ancestral shame; a *Tông Môn* story hinges on patron factions, sect ledgers, and institutional complicity.
- **`@hoa-than` (`story_a8h_01..08`)**: Must be **impossible** at *Kết Đan* or *Nguyên Anh*. Conflict must operate at *Hóa Thần* scale: thinning *Thiên Địa Nguyên Khí*, lifespan reckoning, Dao-Law scars warping whole prefectures, tributary politics over Great Sects, sealed recluses, or the brutal cost of *Phi Thăng* vs remaining behind.
- **`@dao-ways` (`story_a8w_01..12`)**: Must stage a **living dilemma native to that exact Dao Way's mechanics and philosophy**. If you can replace `Way A` with `Way B` by search-and-replacing 5 nouns, **AUTO-REJECT**.
  - **AUTO-REJECT Pattern**: *"Arrive at sect/ruin → elder holds prop & poses riddle → spar/duel stranger → quiz → duel on platform → comprehend."* Zero Way stories may follow the `a7w_01/a7w_41` exam-gauntlet skeleton.

---

## 2. Choice Architecture — No Comic-Book Triads

**BANNED**:
- **Saint / Neutral / Cartoonishly Greedy** triads (e.g., *"Save everyone for free / Walk away / Murder them for loot"*).
- **Strictly Dominated "Win-Button" Capstones**: A `var_cmp >= 3` climax choice that gives free `tree_point` + `dao_glimpse` + `treasure` with zero check and zero downside (`a7w_01`/`a7w_41` flaw). Unlocked choices must open a **bolder, riskier, or sharper-cost** third path—not a free loot button.
- **Cosmetic Clones**: Two choices with different labels that route to the same stage with nearly identical effects.

**REQUIRED**:
- Every non-exit choice embodies a real ***Phàm Nhân Tu Tiên* trade-off**:
  - Short-term survival vs long-term reputation or lineage debt.
  - Preserving human ties vs cold Dao efficiency / lifespan conservation.
  - Keeping a patron's face (institutional shelter) vs exposing rot (burning allies).
  - Mercy that leaves a dangerous witness vs ruthless closure that breeds `tam_ma` or blood-feud (`tie_add`).
  - Taking a clean lesser cut vs accepting a tainted windfall (`dan_doc`, `tam_ma`, `sect_attitude` penalty, debt flag).
- Every choice must have a **clear rationale a rational cultivator would defend**—no "obviously stupid/evil" filler buttons.

---

## 3. Structural & Pacing Diversity (Mandatory Batch Quotas)

No author may submit a uniform batch of 4-stage duel arcs. Each track MUST hit these exact diversity minimums:

| Track | Stories | Stage-Count Mix | True Stage-Forking (`s3_a` vs `s3_b`) | Non-Combat Stories (`0` combat checks) | Max Stories w/ Climax Duel |
|---|---:|---|---|---|---|
| `@origins` | 6 | At least one **3-stage** crucible, two **4-stage**, one **5-stage** legacy | **>= 2** stories | **>= 2** stories | **<= 2** |
| `@hoa-than` | 8 | At least two **3-stage**, two **4-stage**, two **5-stage** slow-burn | **>= 3** stories | **>= 3** stories | **<= 3** |
| `@dao-ways` | 12 | At least three **3-stage**, four **4-stage**, three **5-stage** | **>= 4** stories | **>= 5** stories | **<= 4** |

- **When combat belongs**: Only when violence is the *irreconcilable consequence* of conflicting interests (a cornered witness, a debt collector collecting in blood, a Law-scarred recluse who will not yield a vein). Never insert a Stage 2 "warm-up spar" or Stage 4 "mandatory exam duel".
- **Varied narrative engines** (mix across your batch): sealed-room negotiation, forensic ledger/anomaly investigation, mentorship/succession tragedy, multi-year pact coming due, market/resource crisis, moral ambush, philosophical inversion where the "orthodox" master is wrong.

---

## 4. Consequence & Mechanical Teeth

Use the engine's full verified toolkit—not just `var_add +1` → `tu_vi` + `story_end(done)`:
- **Tracked State**: Mix `var_cmp` (including signed axes like `stance: -3..3` or dual variables like `trust` + `exposure`) AND **story-scoped `set_flag` / `has_flag`** (like `story_a5_03` tracking *how* you solved Stage 2 to alter Stage 4 options).
- **Failure Branches MUST Pivot or Bite (No Rubber-Stamp Fail-Forward)**:
  - **BANNED**: *"You lose the duel / fail the check, take 12% HP, and the elder still gives you the pass / `+1 clues` and sends you to the exact same Stage 3."* (`a7w_01`, `chronicle_lang_dao_03` flaw.)
  - **REQUIRED**: A failure must either (a) **route to a compromised/harder stage** (`s3_cornered` instead of `s3_leverage`), (b) **lock out a clean ending** via story flag or lost variable, (c) **inflict lasting cost** (`tam_ma`, `dan_doc`, `sect_attitude` drop, enemy `tie_add`, `linh_thach` loss, lost witness), or (d) **end the arc on a bitter/failed outcome** (`fail_flags`, `story_end: failed`).
- **Branch-Distinct Echoes**: World flags (`ov_act8_*` per `CROSSLINK_CONTRACT.json`) must record **meaningful state**, or pair a shared story-completed flag with distinct **outcome flags** / lasting mechanical teeth (`tie_add`, `tie_strengthen`, `sect_attitude`, `sect_standing`, `market_shock`, `grant_trait`, `access`, `reveal_place`, `tam_ma`, `dan_doc`). Never make all endings write the exact same single flag with zero lasting differentiation.

---

## 5. Anti-Snowclone Rules for Pulses, Hooks, Quests, CastLife & SWEs

- **Concrete Scene Rule**: Every pulse (`ev_a8p_*`), hook (`ev_a8h_*`), quest (`qt_a8_*`), CastLife (`cl_a8_*`), and SWE (`swe_a8_*`) MUST anchor on **one concrete, observable artifact or transaction**: an overheard price-rigging whisper, a cracked spirit-stone ledger with mismatched wax, a dying elder's pawned clan tally, a prefecture well running warm from a *Hóa Thần* Law-scar, a Dao-Law anomaly warping ink or rain.
- **AUTO-REJECT Snowclones**:
  - *"Old rival shows up right after breakthrough to demand a duel"* (`ev_a7h_235` cliché).
  - *"Heaven and earth grow quiet; a falling leaf contains ten thousand laws"* (`ev_a7h_236` atmospheric fluff with no choice teeth).
  - *"Apex blade/sword saint blocks mountain pass looking for a worthy cut"* (`ev_a7p_137`).
  - *"Golden invitation sent across all under heaven; forge treasure then duel"* (`qt_a7_134`).
  - Generic errand quests (`qt_errand_*`) lacking a local complication or stake. Compare `qt_a7_01` (blood-stained caravan pennant, 3-day road blockade) as the minimum floor.
- **No Choice-Free Vignettes**: Even a 1-event pulse or hook must present a genuine trade-off (at least 2–3 contrasting pragmatic options; never "accept reward / politely refuse").

---

## 6. Mandatory Wave 1 Outline Template (Fast-Review Format)

Submit one markdown file per track under `design/world/depth/act8_deepening/` (`OUTLINE_ORIGINS.md`, `OUTLINE_HOA_THAN.md`, `OUTLINE_DAO_WAYS.md`). Every story MUST use this exact compact block (8–14 lines per story):

```markdown
### <story_id> — <VI Title> / <EN Title>
- **Thesis & Swap-Test**: <1 sentence: why ONLY this Origin / Hóa Thần weight / exact Dao Way works; what breaks if swapped>
- **Structure**: <3/4/5> stages | **Branching**: <Linear / Forks at s2 into s3_a vs s3_b> | **Combat**: <0 / 1 at sX (why unavoidable)>
- **Entry & Cast**: <trigger hook, realm_min/max, verified cast_key/sect/region>
- **State & Teeth**: vars=`<var(range)>`, story_flags=`<flags>`, world_flags=`<ov_act8_*>`, lasting_teeth=`<tie_add / sect_attitude / tam_ma / market_shock / grant_trait / etc.>`
- **Stage Beats & Trade-Offs**:
  - `s1`: <concrete scene> — Choices: [A: trade-off] / [B: trade-off] / [C: gated/exit]. *Fail bite*: <exact pivot/cost>.
  - `s2`: <escalation/fork> — Choices: [A] / [B] / [C]. *Fail bite*: <exact pivot/cost>.
  - `s3` (or `s3_a` / `s3_b`): ...
  - `sN` (Climax): <2–3 genuinely distinct endings + why none is a free win-button>
```

For **pulses, hooks, quests, CastLife, SWEs**, submit a compact table per surface:
`| ID | Trigger / Scope | Concrete Scene Artifact (<=15 words) | Core Trade-Off (Option A vs Option B vs Option C) | Flag / Mechanical Teeth |`

---

## 7. Outline Gate & Draft Gate VETO Checklist

A submission is **VETOED** (returned for surgical revision) if ANY item fails:
1. **Swap-Test Fail**: Any story works just as well with a different Origin, lower realm, or different Dao Way.
2. **Way-Trial Gauntlet Clone**: Any `story_a8w_*` uses the `a7w` riddle → spar → quiz → platform-duel skeleton.
3. **Comic-Book Triad / Win-Button**: Any stage offers saint/neutral/greedy choices OR a risk-free strictly dominated `var_cmp` capstone.
4. **Batch Monotony**: Track misses its Section 3 quotas (stage counts, true stage-forking, non-combat minimum, climax-duel cap).
5. **Toothless Failures**: Any check/combat failure silently hands the player the same progression reward or next scene with only minor HP loss.
6. **Flat World-Flag Collapse**: Contradictory endings write the exact same outcome state with no lasting mechanical differentiation.
7. **Snowclone Filler**: Any pulse, hook, or quest lacks a concrete physical/social scene anchor or reuses a Section 5 banned template.
