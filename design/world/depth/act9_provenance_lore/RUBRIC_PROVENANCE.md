# Act IX: Provenance Lore Craft Rubric (`RUBRIC_PROVENANCE.md`)

- **Authority**: `@a9-critic-craft` (VETO power over Wave 1 Calibration Pilot [`100` entries] & all Wave 2–3 batches [`1,569` entries])
- **Scope**: `items_named` (`666`: `494` unique holder + `172` family/craft), `items_cong_phap` (`269`: Tiers `0–3`), `combat_library` (`634`: `426` `part_authored`, `96` `family`, `54` `item`, `50` `part_common`, `8` `common_arts`).
- **Pairs with**: `PROVENANCE_BRIEF.md` + `PROVENANCE_INDEX.json` (`@a9-lore-advisor`), `RUBRIC_PROSE_LORE.md` (`@a9-critic-prose`), `PACK_SCHEMA.md` (`@a9-lore-merger`).
- **Repo Voice Benchmark (`world_place_lore.json`)**: Terse, tactile, unsentimental, lived-in (*"still leaves the empty academy untouched"*; *"the whole palace lowers its voice near her courtyard"*). No mythic inflation, no RPG catalog filler.

---

## 1. Zero Stat-Parroting & Swap-Test (AUTO-VETO)

Lore sits directly beside numbers, modifiers, and mechanical `rule` text in the tooltip. Restating mechanics wastes the player's eye and triggers **automatic VETO**.

- **BANNED (Stat / Rule Parroting)**:
  - Named gear: restating modifiers, wards, or scopes (*"Increases evasion and blocks fire attacks"* / *"Cung cấp thêm linh lực và kháng tâm ma"*).
  - Techniques (`items_cong_phap`): describing tier speed, layer count, or generic elemental affinity (*"A strong Wood manual that speeds up Qi absorption"*).
  - Combat arts (`combat_library`): **paraphrasing the live `rule` field** (e.g., turning `empty-lungs`'s 5 s immunity or `bleeding-slash`'s Bleed stack into prose).
  - Item-bound arts (`54` `source: "item"` arts such as `ash-feather-gale`, `blade-twin-edge-return`): **never** copy-paste or summarize the parent item's lore; focus on the *gesture, timing habit, recoil, or counter-tell* of the stroke itself.
- **REQUIRED (What Provenance Must Carry)**: Every line must anchor on at least one concrete reality invisible in the stat block: **who forged/copied/issued/used it, what physical quirk or quiet price clings to it, or what specific memory/dispute shaped it**.
- **Irreplaceable Swap-Test (AUTO-VETO)**: If swapping out the item/manual/art name lets the line fit ten other entries in the same element or family (`110` Wood items, `93` Water items, `82` Metal items), **VETO**.
- **Unique Holder Discipline (`494` `unique: true` items)**: Never write a miniature Wikipedia bio (*"Owned by X, a strong elder of Y sect"*). Show the **object-to-person seam**: why they patched it, kept a flawed copy, refused to re-quench it, or left a mark on its hilt/margin.

---

## 2. Seven Provenance Angles (Mandatory Rotation)

Every entry must tag one of the exact `PACK_SCHEMA.md` `angle` values and embody it concretely—never slap a label on generic description:

| Angle Key | Core Focus | Concrete Texture Examples |
|---|---|---|
| `maker_quirk` | Flawed batch, recycled stock, eccentric artisan habit | Cracked clay mold left a ridge on the grip; hammered from salvaged river-chain iron; smith quenched only in third-frost well water. |
| `historical_scar` | Battlefield relic, war aftermath, fallen sect (per `PROVENANCE_BRIEF.md`) | Stripped off a ferryman's skiff after the Ferry War; copied from half-charred slips salvaged after Chiết Kích Nguyên (803). |
| `side_effect` | Quiet, tactile, unsentimental physical or mental price | Chills the wrist through woolen sleeves; leaves ink-black calluses; dulls salt on the tongue for three days; draws night moths to the scabbard. |
| `sect_ledger` | Institutional provenance, bureaucracy, pawning, confiscation | Stamped for outer-court night patrols; seized by a Discipline Hall clerk over an unpaid spirit-stone fine; pawned during a famine year. |
| `mortal_origin` | Rustic, working-world root adapted by cultivators | Borrowed from salt-rakers' breathing cadence, ferrymen's pole-checks, grave-diggers' lime knots, or mountain woodcutters' winter stances. |
| `lineage_dispute` | Heresy, sealed stanzas, feuding branches, quiet abandonment | Sealed in the archive after an elder's third disciple snapped his meridians; two branches still argue whether the seventh stanza is a gloss or a trap. |
| `field_test` | Veteran rule of thumb, forgery tell, backlash survival trick | Real pieces sweat pale salt before rain; veterans listen for a flat knock on the collar to spot market counterfeits; never draw the third breath on an empty stomach. |

### Mandatory Distribution Quotas
- **Wave 1 Pilot (`20` entries/track)**: At least **6 of 7** angles used; no single angle `> 5` entries (`25%`); no two consecutive entries in the same family/group/tier sharing an angle.
- **Wave 2–3 Batches (`~124–157` entries/pack)**: **All 7 angles** represented (minimum `6%` each unless domain-justified; hard floor `>= 5` angles), no single angle **`> 30%`** (tighter than validator's `35%` floor), and **no 3 consecutive entries** in the same family/group/tier sharing an angle.

---

## 3. Anti-Snowclone & Opener Caps

Factory-line cadence kills `1,569` tooltips faster than any typo.

- **Banned Template Openers (AUTO-VETO)**:
  - **VI**: `"Rèn từ..."`, `"Được rèn từ..."`, `"Tương truyền..."`, `"Tương truyền xưa..."`, `"Một môn công pháp..."`, `"Bản công pháp..."`, `"Chiêu thức này..."`, `"Pháp khí này..."`, `"Bảo vật này..."`
  - **EN**: `"Forged from..."`, `"Crafted from..."`, `"Legend says..."`, `"Said to be..."`, `"A cultivation technique..."`, `"This art..."`, `"This artifact..."`, `"Passed down from..."`
- **Banned Cliché Closers**: Do not end repeated entries with stock cadence (*"...vẫn còn lưu lại tới nay"* / *"...still lingers to this day"*, *"...người đời hiếm ai biết"* / *"...few mortals know"*).
- **Strict Craft Caps** (tighter than `check_act9_lore.py` hard fails):
  - **3-Word Opener Cap**: Any normalized 3-word opener must appear **`< 4` times per 150-entry batch** (and **`<= 1` time** in a 20-entry pilot; validator hard cap `< 5`).
  - **Family/Tier Jaccard Cap**: Token Jaccard similarity (excluding stopwords) **`< 0.55`** between any two entries in the **same family, technique `group`, or tier** (`< 0.60` anywhere in a pack, `< 0.65` cross-pack).
  - **Syntactic Variety**: Rotate clause structures—start with a person/clerk, a sensory detail, a year/place, a workshop flaw, a veteran warning, or a physical mark rather than always `[Subject] + [was made by]`.

---

## 4. Tier & Grade Weight Scaling

Weight MUST match actual rarity and realm ceiling. **Over-inflating common gear or under-baking apex canons is an AUTO-VETO.**

| Tier / Grade Band | Datasets Covered | Required Provenance Weight | Auto-VETO Violations |
|---|---|---|---|
| **Low** | `items_named` Grade `0–1` (`34`), `items_cong_phap` Tier `0` Hoàng (`83`) & common Tier `1` Huyền (`102`), `combat_library` `common_arts` / `part_common` (`58`) | Humble, utilitarian, rough-edged: market stalls, outer-court patrol issue, rustic mortal trades, cheap repairs, petty workshop shortcuts, practical survival habits. | World-shattering claims, ancient immortals, cosmic bloodlines, or epic prophecy on a Qi Refining robe or Hoàng manual. |
| **Mid** | `items_named` Grade `2` (`130`), seasoned Tier `1–2` Huyền/Địa manuals, `combat_library` `family` (`96`) & mid-tier `part_authored` | Regional workshop pedigree, inner-court ledgers, local lineage splits, specific craftsman quirks, tangible backlash prices paid by Foundation/Core cultivators. | Generic fluff with no craft anchor, or melodramatic *Hóa Thần* scale attached to a routine sect drill. |
| **High / Apex** | `items_named` Grade `3–4` (`342` + `160`), `items_cong_phap` Tier `2` Địa (`64`) & Tier `3` Thiên (`20`), signature *Nguyên Anh*–*Hóa Thần* arts | Sparse, cold, heavy **historical stillness**. Convey age and weight through restraint—an unwashed stain, a sealed margin, a courtyard that still lowers its voice, a cost borne silently over centuries. | Anime boasts, thunderous hyperbole (*"cleaves heaven and earth"*, *"unrivaled under the sky"*), or loud exposition. |

---

## 5. Pilot & Batch Review Checklist (6-Point VETO Scorecard)

Every Wave 1 Pilot (`20` entries/author) and Wave 2–3 production batch will be scored on these 6 gates:

| # | Gate | Pass Bar | Trigger for VETO |
|---|---|---|---|
| **C1** | **Zero Stat-Parroting** | `0` entries narrate numbers, modifiers, buffs, or paraphrase `combat_library.rule`. | Any `>= 1` stat-parrot or rule-paraphrase line. |
| **C2** | **Specificity & Swap-Test** | Every entry carries an irreplaceable material/human/institutional anchor; unique holder items show the object-person seam, not a bio dump. | `> 1` generic/interchangeable line in pilot (or `> 2%` in a batch) failing the Swap-Test. |
| **C3** | **7-Angle Rotation** | Pilot: `>= 6/7` angles, max `25%` per angle, `0` adjacent same-family repeats. Batch: `7/7` (floor `5/7`), max `30%`, `0` triple-in-a-row same-family repeats. | Skewed angle distribution, fake angle tags that don't match prose, or monotone runs. |
| **C4** | **Anti-Snowclone & Openers** | `0` banned openers; `< 4` identical 3-word openers per `150` entries (`<= 1` in pilot); Jaccard `< 0.55` within same family/group/tier. | Any banned opener, opener cluster `>= 4`, or Jaccard pair `>= 0.55` within a family/tier. |
| **C5** | **Tier / Grade Weight** | Tone scales cleanly from humble/utilitarian (Grade `0–1`/Hoàng/common) to cold historical stillness (Grade `3–4`/Địa–Thiên/apex). | Epic hyperbole on low-tier gear/manuals, or melodramatic boasts on apex relics/canons. |
| **C6** | **Cross-Domain & Sibling Distinctness** | `item`-sourced arts (`54`) do not echo parent item lore; sibling items in a set/holder kit each reveal a distinct facet rather than repeating one backstory. | Duplicate anecdote recycled across a holder's robe + sword + embedded art. |

**Verdict Policy**: **`PASS`** (`6/6` green, `0` Auto-VETOs) → advances to merge queue. **`VETO`** (any Auto-VETO or failed gate) → author rewrites flagged IDs and resubmits before Wave progression; `@a9-critic-craft` re-audits the diff and full-pack opener/Jaccard metrics.
