# Review Log — Talismans (`design/gdd/talismans.md`)

## Review — 2026-11-29 — Verdict: MAJOR REVISION NEEDED
Review mode: full · Workflow: standard
Scope signal: L
Specialists: game-designer, systems-designer, economy-designer, qa-lead, ux-designer, creative-director
Blocking items: 14 | Recommended: 6
Summary: Core player fantasy ("prepared tactician" turning spare seasons and spirit ink into guarded 0-linh-lực combat slips and a single emergency-glass Phù Bảo), Soul Strength + Water affinity, and the locked Phá Cảnh Phù contract are strong, but Round 1 fails on cross-system integration and unchecked math (0/14 ACs pass cleanly). Major blockers include F3's 10^tier scaling mismatch against Combat U_r and illegal 6th damage layer, uncraftable Water/Fire/Earth tiers against items_materials.json, non-existent realm_tu_vi_req[tier] soft-locking climbing CF/NS and DT L110 Phù Bảo sealing, missing Formations (#17) and Travel & Map (#25) integrations, talisman_ink_cut_pct vs modifiers.md talisman_ink_pct collision, Formula H burn_craft conservation break + arbitrage printers (>2.5× to 6.56×), Heavenly Tribulation RNG/keep-roll paradox, false AC-TL-01 boundary math, broken state tables, and UX/Art Bible safety/contrast conflicts.
Prior verdict resolved: First review
Findings:
- [BLOCKING] Formulas F3 / Rule 5a: `talisman_power_scale = [1..10,000]` mismatches Combat's `U_r = [6.31..251.19]` (`251×` over-scaled or `10,000×` double-scaled), `talisman_power_pct` creates an unbudgeted 6th layer + L4 double-dip, normal talismans lack a wielder realm gate, and Combat's `cost_share = 0` art lint is omitted `[game-designer, systems-designer]`
- [BLOCKING] Rule 5d / Formulas F5: *Phù Bảo* allows unlimited simultaneous slotting and instant 0-mana cross-realm bursts with vague activation delay, ignores all Phù Đạo build stats, lacks Combat compile contract (`U_sealed_tier`, `M`, `supp`, Soul/Shield/Heal), sealable-art whitelist, F1 `base_difficulty`, `tier` selection clarity, per-fight charge limit, and failure handling `[game-designer, systems-designer, economy-designer, qa-lead]`
- [BLOCKING] Interactions / Dependencies / Rule 5a: Formations (`#17`, `formations.md:226`) completely omitted, leaving `+art_cost_pct` node drawback bypasses, Feed-link *Phù Bảo* haste machine-gunning, Effect-node extra firing stock ambiguity, duplicate-template slotting, and `0`-mana `linh_luc_on_hit_pct` generation unaddressed `[game-designer]`
- [BLOCKING] Rule 6 / Formulas F2 & F5: Requiring `rarity >= min_rarity[tier]` (`1/2/3/4/4`) AND `>= 1` element-matching material makes Water T2–T4 / all Water *Phù Bảo* and Fire/Earth T3–T4 100% uncraftable against `assets/data/items_materials.json` (and collapses `CraftEconomy` slots where `Γ = ∅`) `[systems-designer, economy-designer]`
- [BLOCKING] Formulas F5 / Rule 5d: `realm_tu_vi_req[tier]` does not exist in `canh-gioi.md` (`tu_vi_required` removed); `5%` of `T_c` soft-locks climbing CF L41–79 and early NS, DT L110 (`bottleneck_bar = none`) permanently locks peak grandmasters out, and deducting from `bottleneck_bar` silently exits `At the bottleneck` `[game-designer, systems-designer, economy-designer, qa-lead]`
- [BLOCKING] Rule 7 / Formulas F1 & F2 / Registry: Invents `talisman_ink_cut_pct` (higher=better, swallows penalties) conflicting with canonical `talisman_ink_pct` (`I`, lower=better, `0.15 W` in `modifiers.md:414` / `entities.yaml:3916`); declares `talisman_success` op `F` instead of `D` (matching `alchemy_success` in `modifiers.md:442`) `[game-designer, systems-designer, economy-designer, qa-lead]`
- [BLOCKING] Formulas F2 & F5 / Boundary Checks: Own-use `< 1.0 / 2.5` margin proof is mathematically false—uncapped linear `talisman_altar` yield pushes T4 to `2.63–3.68×`, untier-locked `pha_canh` prints `3.43–4.56×` (`+316k–400k` LT/season) or drops T0 gate `120 -> 10` LT, *Phù Bảo* prints `+1k/+7k/+51k` LT/success (single T4 sale exceeds world `F_mine`), `talisman5`/`talisman6` Trade Goods classes are undefined, and negative `altar_level` is unclamped `[game-designer, systems-designer, economy-designer, qa-lead]`
- [BLOCKING] Rule 6 / States / Dependencies: Booking gross `ink` to Formula H `burn_craft` upfront before refunding `50%` on `calligrapher` fail breaks `ΔM` money conservation (`gap != 0`); claims to close `trade-goods.md` OQ 9 without defining `a[c,g]`, multi-tier `μ_c`, or NPC workshop `burn_craft` payer `[economy-designer]`
- [BLOCKING] Rule 5a / Formulas F4 / AC-TL-12: Heavenly Tribulation (`#22`) multi-wave rules leave per-wave vs. per-run `fight_stock_cap`, prep/*Phù Bảo* carry-over, and keep-roll timing paradoxical, risk outer-world `rng` leak violating `AC-TK-20`, omit `max(0, owned_qty)`, and omit `talisman_keep_pct = 0` in `AC-TL-12` `[systems-designer, qa-lead]`
- [BLOCKING] Rule 5c / Formulas / Dependencies: World Utility talismans (`Thần Hành`, `Ẩn Thân`, `Súc Địa`) have zero formulas, zero magnitudes/tier scaling, thematic overlap (`Thần Hành` doing hide checks), zero ACs, and omit Travel & Map (`#25`) from Dependencies `[game-designer, systems-designer, qa-lead]`
- [BLOCKING] Rule 5b / Edge Cases / AC-TL-06: Fight-Start Prep `"opt-in ... on by default when held"` is self-contradictory, creates an accidental-burn trap on trivial fights with ambiguous multi-item auto-arm, and contradicts Edge Case `:277` & `combat.md:283, 752, 1332` via `"unless pre-slotted"` / `"Blind ambush"` `[game-designer, systems-designer, qa-lead, ux-designer]`
- [BLOCKING] Rule 6 / Item DB / Schema: `stack_key` omits `bound`/`reserved` (`item-database.md:702`), `kind: "talisman_pattern"` is unregistered (`item-database.md:212` rejects unknown kinds), *Phù Bảo* lacks `rarity`/`origin_market`, `hoa_cau`/`kim_cuong` category treatment conflicts across `:43` vs `:372, 379`, and no `crafting_talismans.json` schema table is defined `[systems-designer]`
- [BLOCKING] States / Formulas F5 / Acceptance Criteria: 4 dangling states (`Refused`, `Used`, `Sold`, `Exhausted`) and Table 2 `:90` auto-unslotting surviving talismans; `AC-TL-01` & `:252` boundary claim (`5.0%` at `L=0, than_hon=1, ts=-50`) is mathematically false (`35.2%` at `diff_eff=55`, needs `diff_eff >= 86`) and misses `0.95` clamp; F5 `ink_pb` lacks `- 1e-6` causing IEEE-754 overshoot (`13,276` at T3 `0.41`, `3,151` at T2 `0.20`); zero seeded-RNG determinism ACs (`ADR-0002`) `[qa-lead]`
- [BLOCKING] Visual/Audio / UI Requirements / Rule 2: Conflates persistent `CombatTab` with pre-fight Fight Preparation, omits `free_slots[talisman]` distinction and *Phù Bảo* emergency default guard / per-fight safety latch; Visual Requirements (`:328-330`) violates Art Bible §3/§4/§7 (element rim vs rarity rim, vermilion/jade/gold-inked clashes, banned `1.5:1` brass-on-parchment); Rule 2 omits `hud.md:36-43` `Look-only lock` on 0-season slotting/guard/pattern actions during blocking events; `InventoryWindow` `"used automatically"` contradicts opt-in prep and 4 player touchpoints are missing `[ux-designer]`
- [RECOMMENDED] Formulas F2 & F4: Replace hard scaling caps (`keep_pct_cap = 0.75`, `thuy_ink_cut_cap = 0.35`, linear `max_ink_cut = 0.50` wall, linear `altar_bonus_yield`) with asymptotic/dampened curves honoring both `scale-without-caps` and `modifiers.md` Rule 7 `[game-designer, economy-designer]`
- [RECOMMENDED] Rule 5b / Formulas F2: Scope Fight-Start Prep talismans by build tags (`builds-are-the-game`) and raise slotted combat `yield_base` (`4–6`, rebalanced unit value) to prevent season ammo-grind against `talisman_stock` `[game-designer]`
- [RECOMMENDED] Formulas F1, F2, F5, F6: Add `max(0.0, fail_raw)` in F1, `and altar_active` in F1/F2, clarify Water double-dip + innate variant root `Elem_match`, guard `max(1, max_charges)` in F5, clarify float/int XP + `L == 9` cap in F6, and exclude *Phù Bảo* from `crit_bonus_yield` `[systems-designer, qa-lead]`
- [RECOMMENDED] Rule 4 / Rule 6 / Rule 9: Pin deterministic tie-breakers for `origin_market` and smart-default material picker, multi-stack consumption order, NPC combatant talismans & `Power Rankings`, home+sect non-stacking, surplus material non-refund, `talisman_pattern` pricing, `talisman_altar` `tho_cut` & `cave-abode.md` Rule 14 (`player_net`), and *Phù Bảo* `V_q0 = full_value` `[game-designer, systems-designer, economy-designer, qa-lead]`
- [RECOMMENDED] UI Requirements: Rename `TalismanWindow` -> `TalismanScreen` (`FullScreenHost` per `hud.md:47`) and specify Phase 4 `/ux-design` handoff items (manual material override, `origin_market` warning, *Phù Bảo* Decision Window confirmation, pre-CF locked preview tab, post-fight `Talismans Used` / burn-to-ash summary, location banner, repeat-draw ergonomics, guard presets, and full Accessibility checklist) `[ux-designer]`
- [RECOMMENDED] Whole Doc / Acceptance Criteria: Run `han-viet-terminology` sweep (English primary + Hán-Việt parenthetical on first use, no raw snake_case UI labels), split bundled ACs (`AC-TL-01..14`), add Save/Load migration AC, and cite `production/qa/evidence/` in `AC-TL-14` `[game-designer, ux-designer, qa-lead]`
Reviewed-Content-Hash: design/gdd/talismans.md e621c267d8e193d660c47f3a79e2f8ef1012fa7a
Reviewed-Content-Hash: design/registry/entities.yaml 81f0aab420f57c6d5cbe373898d80ba1794865d4
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md a97e820b576005d9fa1460cc568a4e26dd33da88
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/modifiers.md db9046bdd222e76820aa96ede583f73dea409acd
Reviewed-Content-Hash: design/gdd/canh-gioi.md 0895674473ce7c4144af8cd36832e246e0263345
Reviewed-Content-Hash: design/gdd/combat.md dccfeb2614006f8d563bab8e177fe6d426fa4573
Reviewed-Content-Hash: design/gdd/combat-defence.md f2b147dd913e21f9df2a85041a3deb493c7829d4
Reviewed-Content-Hash: design/gdd/thien-kiep.md 94f9647267840b3bf5c8769af03abefd41a33aa8
Reviewed-Content-Hash: design/gdd/trade-goods.md 4114de5549c4bfffef3fe811c59a175c6cac4188
Reviewed-Content-Hash: design/gdd/regional-economy-trade.md 9084dfbd255e932a97758bd1b5e83345088fa717
Reviewed-Content-Hash: design/gdd/dao-do.md 109be181f5c1922863c46a82767208620cb97746
Reviewed-Content-Hash: design/gdd/npc-traits.md a0b8ada2b6921f873c1220a787cd379fc6560eb2
Reviewed-Content-Hash: design/gdd/npc-traits-catalogue.md 97fe8139a773abf26f93ea610b595463e41f307c
Reviewed-Content-Hash: design/gdd/cave-abode.md 778872c293211717a7ebe29e9e4e62de1fa1f5f8
Reviewed-Content-Hash: design/gdd/item-database.md deecc2e2f9d9cc9e3d07ff0f5ee2b62af610bb42
Reviewed-Content-Hash: design/gdd/character-stats.md 4495f351685bb12a91025c1cf8eeb056b6d06d7e
Reviewed-Content-Hash: design/gdd/formations.md 3a3b92ce1f71d2b406b26e90bad864bae3068c00
Reviewed-Content-Hash: design/gdd/artifact-refining.md 0757124087f59e11336fca437bea2cfecd53538d
Reviewed-Content-Hash: design/art/art-bible.md 20ffdeb68cb564156626938fbe3c52b04e46ba2c
Reviewed-Content-Hash: assets/data/crafting_talismans.json cd80e10ad829a09ba20e10cca241a6ad40a273a2
Reviewed-Content-Hash: assets/data/items_materials.json db7a41e1a870276f7538973f0ebcc6a1554573a6
Reviewed-Content-Hash: assets/data/province_buildings.json 1669335e9bb906fee411f1370b95ca4089a732c1

## Review — 2026-11-29 — Verdict: NEEDS REVISION
Review mode: full · Workflow: standard
Scope signal: M
Specialists: game-designer, systems-designer, economy-designer, qa-lead, ux-designer, creative-director
Blocking items: 11 | Recommended: 7
Summary: Round 2 rebuilt the GDD's structural spine — closing Round 1's `10^tier` attack mismatch, `realm_tu_vi_req` soft-lock, Formations/Tribulation omissions, canonical `talisman_ink_pct`/`talisman_success` keys, and player Formula H `burn_craft` conservation (`0/50,000` violations) while restoring 5-element T0–T4 craftability. Eleven concrete Blocking defects remain across combat fantasy (`Phù Bảo` `~2.4%` CF EHP, triple catch-22, unspecified `pb_windup`/`over_time`/Safety Latch), ward/layer contracts (`kim_cuong` missing payload, T0 ward spam, `κ = 0` lint, illegal `W4`/`W1`/`B4`/`[metal]`/`[body]` routing), economy exploits (uncapped low-rarity/herb catalyst substitution pushing T4 margin to `2.29–3.03×`, NPC workshop 1-batch ink + Treasury Rule `AC-RE-60` break, Formula E `talisman5`, *Phù Bảo* `sell_pl` crash `AC-TG-33`), and internal/cross-GDD contradictions (`suc_dia` FE vs T2 + missing `an_than`/`suc_dia` specs + >2s cap, `Phá Cảnh Phù` opt-in vs `canh-gioi.md:166` default-ON, `origin_market` vs Formula I, F6 `xp_override` 3-way conflict, State Table 1 off-by-one `Sealing Exhaustion` tick bug, `Look-only lock` active-event deadlock, and Art Bible tile/contrast/bevel conflicts). Fixing these 11 surgical items positions `talismans.md` for approval in Round 3.
Prior verdict resolved: Partial (5/14 Blocking + 1/6 Recommended closed cleanly; 9/14 Blocking + 5/6 Recommended partially closed; 2 net-new regressions introduced)
Findings:
- [BLOCKING] Rule 5d / Formulas F5 / Game Feel / UI / AC-TL-13: *Phù Bảo* `pb_base_M = [4.0, 5.5, 7.0]` deals only `~101 HP` (`2.4%` CF `#44` EHP), stacks a triple cooldown/windup/qi/`HP ≤ 30%` catch-22, leaves `pb_windup` channel mechanics, `over_time`/secondary stats, and sealing `element` unspecified, omits Safety Latch from Core Rules/F5/Table 2/`AC-TL-13` with contradictory defaults (`:475` vs `:490`), places the Blind-fight notice in skipped Fight Preparation (`fight-screen.md:46`), and lets `*Opener ≥ 0 s*` bypass the unguarded warning `[game-designer, qa-lead, ux-designer, systems-designer]`
- [BLOCKING] Rule 5b / Data Schema / Formulas F3: `kim_cuong` (`:165`) lacks a concrete ward payload/duration, `:250` falsely claims wards scale on `U_r[tier]` (enabling `15 LT` T0 ward spam at DT), `κ = 0` breaks `combat-defence.md` Formulas F lint (`div/0`), `:253–254` routes `talisman_power_pct` into character-wide `W4` and non-existent `W1`, and `:61` uses non-canonical `[metal]`/`[body]` tags and routes Body Prep to `W4` instead of `B4 body_more` `[game-designer, systems-designer]`
- [BLOCKING] Rule 6 / Boundary Checks / AC-TL-04: Uncapped low-rarity matching materials or aged spirit herbs (`herb_value`) alongside `≥ 1` substrate let `1` R4 unit (`1.3%`) + `98.7%` aged herb/R1 ore bypass `min_rarity[tier]` gating and push T4 Prep margin to `2.29–3.03×` (`+15.4k–24.2k LT/season`, failing Formula J `2.5`) `[economy-designer, qa-lead]`
- [BLOCKING] Rule 9 / Edge Cases / AC-TL-13 / AC-TL-16: NPC workshop ink (`0.625 × 24 × val_scale[tier]`) is 1 batch's ink (missing output volume `out[m,c]`/`ps_at`), charges an undefined sect-treasury share breaking Regional Economy Treasury Rule (`AC-RE-60`), and omits `AC-RE-51` calibration; Trade Goods Formula E `band_edges` maps T4 Prep (`9,600`) to undefined `talisman5`; *Phù Bảo* sales are not excluded from `(talisman, 4)` `sell_pl`/`S` (crashing `P` to `0.60` for `>20` seasons, `AC-TG-33`); `AC-TL-13` mislabels `value_of = 4,200` as resale `[economy-designer, systems-designer]`
- [BLOCKING] Rule 5c / Data Schema / Formulas F7 / Boundary Checks / AC-TL-03 / AC-TL-11: Fixed-tier `suc_dia` (`tier 2`) vs `:67` (`tier ≤ wielder.realm_index`) directly contradicts F7 Example (`:363`) and `AC-TL-11` (`:535`) on an FE (`realm_index = 1`) traveler (and traps QR scribes crafting `than_hanh` at `L=1`); `an_than`/`suc_dia` (and starter prep/damage type) omit crafting specs despite `:374` margins; >2-season / >3-stretch cap truncation lacks a piecewise equation; Boundary Checks / `AC-TL-03` omit the explicit `bm_raw · V_mat + ink` Formula J note `[game-designer, systems-designer, economy-designer, qa-lead]`
- [BLOCKING] Rule 5c / States / UI / AC-TL-10: `Phá Cảnh Phù` is labeled `"opt-in"` (OFF by default) at `:66, 124, 126, 492–493`, contradicting locked `canh-gioi.md:165–167` (ON by default on the realm step's first pill attempt; player may toggle OFF) `[game-designer, systems-designer, qa-lead, ux-designer]`
- [BLOCKING] Rule 6 / Edge Cases / AC-TL-16: `origin_market` uses `base_value × qty` and breaks ties unconditionally by lexicographically smallest ID, contradicting `trade-goods.md:546–548` Formula I (`crafted_origin`: held `V_i · q_i` with herb potency; shared origin → crafter's market for differing ties or untagged inputs → lowest ID only in marketless regions) `[game-designer, systems-designer, economy-designer, qa-lead]`
- [BLOCKING] Formulas F6: `xp_override` has a 3-way self-contradiction between `:329` (`max(xp_base[tier], template.xp_override or 0)` → `100`), `:334` (hedges both `100` and `80`), and `:338` (overrides directly → `80` / `35`) `[game-designer, systems-designer, qa-lead]`
- [BLOCKING] States and Transitions: Table 1 omits `Sealing → Sealing` self-loop, non-cancelled blocking-event resume, death mid-sealing, and `Configured`/`Ready → Idle` exit, and has an off-by-one tick bug (`Done` running `_pass_season` after `Succeeded`/`Failed` adds an extra sealing season and immediately ticks `Sealing Exhaustion` `4→3` / `2→1`); Table 2 `Slotted → Sold` omits unslotting on `qty == 0` (`:405`), retains stale `"fight is Blind"` (`:126`), and omits dual-use `than_hanh` depletion `[qa-lead, ux-designer]`
- [BLOCKING] Rule 2 / Edge Cases / AC-TL-14: `Look-only lock` (`:36–37, 385, 538`) bans *all* mutating talisman actions during any blocking event without exempting in-context toggles on the active Event Card (`Thần Hành`/`Ẩn Thân`) or its Fight Preparation overlay (Fight-Start Prep, *Phù Bảo* Safety Latch), self-deadlocking them `[ux-designer]`
- [BLOCKING] Visual/Audio / UI Requirements: Conflates Art Bible §7.1/§7.2 dark lacquered tiles with `interaction-patterns.md:643` rarity-framed inventory tiles and omits Formation-node rendering (`diagram-editor.md:47`); *Phù Bảo* `"double-bevel frame + wax-seal corner notch"` collides with §3 Ward double-line frame and §7.6 reserved badge corners; parchment rarity hexes fail contrast (`1.05–1.6:1`) on rosewood (`CombatTab`/`FightScreen`); amber banner (`:489`) omits `#6E4600`/`#E0A040` + `⚠` glyph `[ux-designer]`
- [RECOMMENDED] Rule 5a / Overview: Author mechanical rules for promised `cleanse` talismans (`:27, 53`) or drop the promise, and verify `hoa_cau` (`0` L2, `2` stock) avoids being a slot-trap in 30–60 s fights `[game-designer]`
- [RECOMMENDED] Rule 5a / Rule 5b / Formulas F3: Remove orphan `unscoped` prep row (`:265`) and unscoped `[ward]` starter prep (`:169`); exempt `leech_linh_luc_pct` from `0`-mana generation (`:53`); state `free_slots[talisman]` sits outside Formation diagrams and clarify post-`share` `+art_cost_pct` ordering `[game-designer, systems-designer]`
- [RECOMMENDED] Rule 5c / Rule 6 / Formulas F6 / Boundary Checks: Exclude `Phá Cảnh Phù` from generic Market shelves (`alchemy.md:39`) and tune `than_hanh` so neither is cheaper to buy than draw; add `talisman_pattern` `base_value`/`rarity`; review `talisman_altar` pricing (`200/2.2/3` vs `talisman_hall` `2000/2.2/30` & `earth_fire_furnace` `1000/2.5/15`), upkeep rounding, & material scaling; add `reserved_ink` escrow against auto-upkeep; add `0.792` max-city-sell margin check & pin `:160` lint to `sr_fin = 0.60` `[economy-designer, systems-designer]`
- [RECOMMENDED] Data Schema / Registry: Add ~25 missing F1–F7 constants, dual-use `than_hanh`, `talisman_pattern` `base_value`, and `is_phu_bao` stack-merge exemption to `:151–169`; sync 7 of 14 stale `entities.yaml` entries `[systems-designer]`
- [RECOMMENDED] Acceptance Criteria: Fix `AC-TL-18` fixed-tier legacy migration (`than_hanh → 1`, `pha_canh → 2`, scaled → `0`); pin Tribulation Prep vs Slotted RNG draw order + `AC-TK-31` clamp & `AC-TK-53` death path; split bundled `AC-TL-03, 12, 14`; add ACs for negative `talisman_power_pct`, `kim_cuong`/ward/`stage_eff`, `talisman_altar`/`burn_abode`, Power Rankings exclusion, mixed `+ink_pct`+discount, `calligrapher` pre-flight, herb picker, & Formations *Phù Bảo* edge cases; tighten tolerances/preconditions on `AC-TL-01, 02, 05, 09, 11, 12, 13, 19` `[qa-lead]`
- [RECOMMENDED] Rule 5c / Rule 5d / States: Clarify voluntary `Sealing` cancel outside blocking events, Event Engine `flee_score` back-link, and looted/gifted *Phù Bảo* defaults `[game-designer]`
- [RECOMMENDED] UI Requirements / AC-TL-19: Add `hud.md:31–33` `_pass_season` vs Focus+End-Turn transition note, name `TalismanScreen`'s HUD entry point (Z2 locked at 10 buttons), and capture remaining Phase 4 `/ux-design` handoff items (Z5 progress + Stop latch + 7 boundary triggers, Decision Window lifespan/prediction blocks, `hud.md:51–54` hover/middle-click/`Q`/`F2`/Gamepad `Y`/level-1 Breakdown/no Godot `tooltip_text`, `16 px` Inventory badge floor, Red-Green Colourblind / Gamepad / hit-target / 40% VI expansion / `PlaceholderArt`, Fight Screen `pb_windup` chip & non-fire reasons, Travel Focus Comparison cap warnings, `InventoryWindow` `talisman_pattern` home & `WindowHost` naming, multi-resolution `AC-TL-19`) `[ux-designer]`
Reviewed-Content-Hash: design/gdd/talismans.md c5f8c147d43599e0c87893a1d47816b8cd180fc6
Reviewed-Content-Hash: design/registry/entities.yaml e3eb1b4d93c893fb74eafb6451b0ce6668ffca7a
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md a97e820b576005d9fa1460cc568a4e26dd33da88
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/modifiers.md db9046bdd222e76820aa96ede583f73dea409acd
Reviewed-Content-Hash: design/gdd/canh-gioi.md 0895674473ce7c4144af8cd36832e246e0263345
Reviewed-Content-Hash: design/gdd/combat.md dccfeb2614006f8d563bab8e177fe6d426fa4573
Reviewed-Content-Hash: design/gdd/combat-defence.md f2b147dd913e21f9df2a85041a3deb493c7829d4
Reviewed-Content-Hash: design/gdd/thien-kiep.md 94f9647267840b3bf5c8769af03abefd41a33aa8
Reviewed-Content-Hash: design/gdd/travel-map.md c7db1a492a4eccee175ae010f98b8c96bfaf64f4
Reviewed-Content-Hash: design/gdd/trade-goods.md 4114de5549c4bfffef3fe811c59a175c6cac4188
Reviewed-Content-Hash: design/gdd/regional-economy-trade.md 9084dfbd255e932a97758bd1b5e83345088fa717
Reviewed-Content-Hash: design/gdd/dao-do.md 109be181f5c1922863c46a82767208620cb97746
Reviewed-Content-Hash: design/gdd/npc-traits.md a0b8ada2b6921f873c1220a787cd379fc6560eb2
Reviewed-Content-Hash: design/gdd/cave-abode.md 778872c293211717a7ebe29e9e4e62de1fa1f5f8
Reviewed-Content-Hash: design/gdd/item-database.md deecc2e2f9d9cc9e3d07ff0f5ee2b62af610bb42
Reviewed-Content-Hash: design/gdd/character-stats.md 4495f351685bb12a91025c1cf8eeb056b6d06d7e
Reviewed-Content-Hash: design/gdd/formations.md 3a3b92ce1f71d2b406b26e90bad864bae3068c00
Reviewed-Content-Hash: design/gdd/artifact-refining.md c02da7f3c0a6e10c1724fc05ca661135812e7da3
Reviewed-Content-Hash: design/gdd/alchemy.md f1c493503acf3471d11d9c16940387721eea9abd
Reviewed-Content-Hash: design/art/art-bible.md 20ffdeb68cb564156626938fbe3c52b04e46ba2c
Reviewed-Content-Hash: design/ux/hud.md a73538c324d1a6b573490e8149984b4d11ff6156
Reviewed-Content-Hash: design/ux/fight-screen.md 44c75b54cd7800a4e4737e3fef1b118e374be989
Reviewed-Content-Hash: design/ux/inventory.md a3480c3894d2a5b9e07c9cce36348d7021ed73ed
Reviewed-Content-Hash: design/ux/diagram-editor.md 5b8b825f0976b1df2126334f56c55aeb6afb86e4
Reviewed-Content-Hash: design/ux/interaction-patterns.md 24a7bf7d317143742327ddc9c5c1608e0258e51a
Reviewed-Content-Hash: design/accessibility-requirements.md 963ebd59e92f9b9eba1377a658e660772c158a29
Reviewed-Content-Hash: assets/data/crafting_talismans.json cd80e10ad829a09ba20e10cca241a6ad40a273a2
Reviewed-Content-Hash: assets/data/items_materials.json db7a41e1a870276f7538973f0ebcc6a1554573a6
Reviewed-Content-Hash: assets/data/province_buildings.json 1669335e9bb906fee411f1370b95ca4089a732c1

## Review — 2026-11-29 — Verdict: NEEDS REVISION
Review mode: full · Workflow: standard
Scope signal: M
Specialists: game-designer, systems-designer, economy-designer, qa-lead, ux-designer, creative-director
Blocking items: 13 | Recommended: 14
Summary: Round 3 confirms `talismans.md` is structurally sound and aligned with `game-concept.md` Pillars 1–5 — closing Round 2's `Phá Cảnh Phù` default-ON contract, `origin_market` Formula I, unified F6 `xp_override`, partitioned `Look-only lock`, 5-element T0–T4 craftability, Formula J margins, and `#44` *Phù Bảo* base calibration — while surfacing 13 targeted, implementation-breaking defects across *Phù Bảo* playability (`Own Health ≤ 50%` vs `live_qi` catch-22, non-existent `Stunned` curse, raw `c_art` 5.625× chasm + `over_time × M_pb` instant-kill / `Corpse Rot` exploit), F3 ward/cleanse math (`kim_cuong` `tp < 0` Ward Prep double-dip, `thanh_tam` `ceil()` suppression bypass + missing scope/RNG order), live economy contracts (`pool:<market_id>` vs live `pool:<m.sect_id>` zeroing burns/payouts, `talisman_altar` `burn_abode` contradicting Approved `cave-abode.md:46` Rule 14, self-contradictory `reserved_ink` escrow, `entities.yaml:3058` `* qi_use` & `L` symbol collisions), State Tables 1–2 FSM races/broken *Phù Bảo* transitions, AC arithmetic/unit errors (`AC-TL-03b`, `AC-TL-11`), and Art Bible / `fight-screen.md` visual violations (`:554, 588, 596, 643`). All 13 items have clear surgical fixes positioning `#18` Talismans for `APPROVED` in Round 4.
Prior verdict resolved: Partial (4/11 Blocking + 2/7 Recommended closed cleanly; 7/11 Blocking + 5/7 Recommended partial or introduced regressions)
Findings:
- [BLOCKING] Rule 5d / Formulas F5 / Game Feel / AC-TL-13 (`B-R3-1`): *Phù Bảo* default guard (`Own Health ≤ 50%`) vs. `live_qi ≥ pb_qi_share × qi_use` (`12%–35%`) creates a `#44` Combat catch-22 where drain wards empty `live_qi` to `0` at `60.7%–100%` HP, stalling `gap ≥ 1` emergency activation until death; allow blood-essence (*tinh huyết*) shortfall ignition from health (never below `1` HP) or drain remaining `live_qi` + windup penalty `[game-designer]`
- [BLOCKING] Rule 5d / Formulas F5 / Edge Cases / AC-TL-13 (`B-R3-2`): Cites non-existent curse `Stunned` (`effects.md:576–595` & `modifiers.md:199` have `Silence`, `Sleep` [`asleep`], `Charmed` [`charmed`]) and omits whether an aborted `pb_windup` resets `pb_ready_cd` (`2.5 s`) `[game-designer, systems-designer, qa-lead]`
- [BLOCKING] Rule 5d / Formulas F5 (`B-R3-3`): Raw `sealed_art.c_art ∈ [1.2, 6.75]` creates a 5.625× chasm (`c_art = 6.75, l4 = 40` strips >100% peer CF mana + ~79% HP, "12 s donor art" meta); `over_time` ticks multiply by full burst `M_pb` (`45..112`) on top of direct hit (`20,763` peer 1-charge instant kill; `98–100%` boss Q strip); whitelist omits standing `Corpse Rot`, `Qi Disruption`, authored curses, `#44` Burn/Poison element-stack handling, and applied vs. total `stacks` `[game-designer, systems-designer]`
- [BLOCKING] Formulas F3 / Registry (`B-R3-4`): `kim_cuong` `talisman_power_pct < 0` branch (`:309`, `entities.yaml:3015`) omits `(W4_tal_base / W4)`, double-dipping negative `tp` when Ward Prep (`huyen_thuan_phu`) is armed `[systems-designer, qa-lead, creative-director]`
- [BLOCKING] Rule 5a / Formulas F3 / AC-TL-06b (`B-R3-5`): `thanh_tam` `ceil(0.50 × supp × stacks)` evaluates to `1` for `stacks = 1..2` even at T0 vs. DT (`supp = 0.25`), nullifying realm suppression; omits per-debuff/non-element-tick scope, `:60` omits `"thuy"` tag (vs. `:201`), and omits Combat Formulas I RNG draw order `[systems-designer, game-designer, creative-director]`
- [BLOCKING] Rule 9 / Formulas F2 / Edge Cases / AC-TL-16 (`B-R3-6`): Literal `pool:<market_id>` (`:126–127, 157, 271, 510–511, 640`) conflicts with live `MoneyLedger` commons-pool key `pool:<m.sect_id>` (`m.id = "mk:<sect_id>"` in `world_economy.gd:80–81`), lazily creating phantom `0`-balance pools that zero NPC ink burns and *Phù Bảo* payouts while passing `gap == 0`; also omits `WorldMoney.season()` tick placement `[economy-designer, creative-director]`
- [BLOCKING] Rule 4 / Formulas F6 / AC-TL-14b / Registry (`B-R3-7`): Requiring `talisman_altar` build/raise/upkeep to book into Formula H `burn_abode` (`:50, 172–173, 401, 468, 527–528, 614, 638`, `entities.yaml:7142`) directly contradicts Approved `cave-abode.md:46` Rule 14 and live `map_works.gd:202, 248` (player-only layer-1 works sit inside `player_net` with NO `burn_abode` entry) `[economy-designer, systems-designer, creative-director]`
- [BLOCKING] Rule 5d / Rule 6 / Formulas F5 / AC-TL-12a/12b (`B-R3-8`): Self-contradictory `reserved_ink` escrow (`:93` "remaining in the character's ledger balance" vs. `:110, 141, 362` burning from `reserved_ink` and returning to `c.linh_thach`) either breaks auto-upkeep immunity (`cave_abode.gd:259`, `map_works.gd:247`, `market.gd:330`) or silently under-burns in `MoneyLedger.burn("player", ...)` (`money_ledger.gd:150`); pin player-only deduct-at-start → restore-first → burn-once sequence `[economy-designer]`
- [BLOCKING] Registry / Formulas F2 & F5 (`B-R3-9`): `entities.yaml:3058` multiplies `pb_qi_share` by `* qi_use` (unit contradiction squaring `qi_use` against `:364`); `entities.yaml:2992, 7142` and `talismans.md:50, 401` reuse `L` (*Phù Đạo* level) instead of `altar_level_eff` for `talisman_altar` `[systems-designer]`
- [BLOCKING] States and Transitions / AC-TL-12b (`B-R3-10`): State Table 1 (`:140`) final-tick (`seasons_remaining == 1`) death/blocking-event race unconditionally enters `Drawn` and burns escrowed ink on a corpse instead of `Cancelled`; State Table 2 (`:152–158`) wrongly puts Blind Auto-Arm *Phù Bảo* on `Held → Armed`, omits `Sold` from `Slotted`, makes *Phù Bảo* `Armed` unreachable/unslotting and routes it through `Triggered` (`p_keep`), and breaks dual-use `than_hanh` Event loop `[qa-lead]`
- [BLOCKING] Boundary Checks / AC-TL-03b / AC-TL-11 (`B-R3-11`): `AC-TL-03b` (`:624`) asserts false range `0.516–0.619` for "every template" (failing `pha_canh 0.347` & *Phù Bảo* `0.411–0.419`), calls undefined `draw_cost(ps)`, and omits asymptote inputs; `AC-TL-11` (`:633`) uses `s` (seconds) instead of `seasons`, asserts false exact equality (`2.630` vs. `2 + 17/27`), and omits route/tile/`owned_qty = 1, keep = 0` preconditions `[qa-lead]`
- [BLOCKING] Visual/Audio / AC-TL-19 (`B-R3-12`): Replacement *Phù Bảo* visual spec (`:554`) breaks Art Bible §7.2/§8.6 (cinnabar tassel violates 1-hue monochrome on Combat tiles), §8.5/§8.6 (protruding medallion breaks border alpha & clips `116×132` Inventory cards / `32×32 px` Formation nodes), and §7.6 (`● ● ○` + `2/3` exceeds 30% badge cap on `32–50 px` tiles) `[ux-designer]`
- [BLOCKING] UI Requirements / AC-TL-19 (`B-R3-13`): `Fight Screen` (`:588, 596, 643`) contradicts `fight-screen.md`: `pb_windup` chip "over the slot" obscures `32×32 px` Formation nodes (move to `STATUS` row per `fight-screen.md:148`), 81-char Blind header overflows `40`-char cap (`fight-screen.md:338`), omits `"Blind Auto-Arm OFF"` (vs. `:505`) & `"Readiness timer not elapsed"`, and `36×36 px` floor contradicts `fight-screen.md:122, 201, 293`'s `32×32 px` Formation-node floor `[ux-designer]`
- [RECOMMENDED] Rule 5b / Data Schema / AC-TL-09 (`R-R3-1`): Scope `huyen_thuan_phu`'s `W4` payload strictly to shield-payload wards (never scaling `Common Ward`), keep `kim_cuong` eligible for `has_slotted_shield_ward`, disable/refuse Fight Prep arming when no shield ward is slotted, and test in `AC-TL-09` `[systems-designer, game-designer, qa-lead, creative-director]`
- [RECOMMENDED] Data Schema / Game Feel (`R-R3-2`): Change `hoa_cau` default guard from always-true `foe health ≤ 100%` (contradicts `combat.md:342`) to `own spiritual power ≤ 50%` or `foe health ≤ 50%` `[game-designer]`
- [RECOMMENDED] Rule 5a / Formations (`R-R3-3`): Treat unarmed (`SAFE` / `blind_auto_arm == false`) *Phù Bảo* as `"empty"` for Formation node rules & adjacency, and specify `-damage` / `-art_speed_pct` behavior on `ARMED` *Phù Bảo* `[game-designer]`
- [RECOMMENDED] Data Schema / F5 / AC-TL-15 (`R-R3-4`): Add 4 hardcoded F5 constants (`sealer_l4_per_level`, `sealer_l4_per_tp`, `pb_qi_mit_per_level`, `exhaustion_cultivation_speed_pct`) to Data Schema `:187`; specify live vs. snapshotted stats at `Drawn`; clarify Tribulation Safety Latch carry-over and deterministic `AC-TL-15` waves `[systems-designer, qa-lead]`
- [RECOMMENDED] Rule 5a / Formulas F5 (`R-R3-5`): Fix `:65` negative-node `carried_ground_share` parenthetical (`unscaled by diagram strength S, multiplied by carried_ground_share` per `formations.md:119`) and define/apply `round_ms` on converted cooldowns (`combat.md:159, 668`) `[systems-designer]`
- [RECOMMENDED] Rule 6 (`R-R3-6`): Reorder smart-default material picker (`:105`) so `rarity asc` precedes `is_element_match desc` (preventing automatic burning of R2–R4 treasures on T0/T1 draws) and add deterministic material-catalyst tie-breaker `[economy-designer]`
- [RECOMMENDED] Rule 9 / F5 / AC-TL-13 (`R-R3-7`): Define *Phù Bảo* private resale `slip_eff = slip_read_only(q_sold, V = 0)` with `mg_sell = 1.0, charm/standing/tar_in = 0` + `AC-TG-26` capped-offer preview (preventing live `EconomyRules.slip` collapse to `0.044`/`0.0028`) `[economy-designer]`
- [RECOMMENDED] Edge Cases / Open Questions (`R-R3-8`): Document multi-market / multi-season sourcing and OQ 4 shelf-cap review for T4 draws (`9,000` LT) and T3/T4 *Phù Bảo* (`6,400 / 36,000` LT) exceeding single-city R4 shelf cap (`6,000` LT) `[economy-designer]`
- [RECOMMENDED] Data Schema / Boundary Checks (`R-R3-9`): Resolve T1 `V_mat = 55` real-item quantization (`60/65` LT) slightly breaking buy-vs-draw on `than_hanh`/`an_than` (bump `base_value` `38→40, 40→42` or set `V_mat_talisman[1] = 50`) `[economy-designer]`
- [RECOMMENDED] Acceptance Criteria (`R-R3-10`): Add Tolerance Header, concrete fixtures on `AC-TL-03a/14b/16`, and missing assertions (1-season normal draw vs. 0-season refusal, `-30% cultivation_speed_pct` on `Sealing Exhaustion`, `AC-TL-02/07/08/13/17/18` edge checks) `[qa-lead]`
- [RECOMMENDED] Rule 2 / Edge Cases / UI / AC-TL-14a (`R-R3-11`): Clarify `Breakthrough Preview` Look-only lock wording (`:475, 590, 637` — read-only preview remains open; triggering/toggling locked) and log owed back-link to `hud.md:36–43` & `interaction-patterns.md:232–240` `[ux-designer]`
- [RECOMMENDED] UI Requirements (`R-R3-12`): Add `CombatTab` `1280×720` zone layout, `kim_cuong` plain-slot vs. bronze-ring frame, always-true custom guard warning (`Own/Foe Health ≤ 100%`), `design/ux/diagram-editor.md` in `:599`, `TalismanScreen` → Map return for Z5 stepping, and Z7 Decision Window requirements/`before → after`/worst risk band `[ux-designer]`
- [RECOMMENDED] UI Requirements (`R-R3-13`): Fix Gamepad tab switching from `LB`/`RB` to `LT`/`RT` (`interaction-patterns.md:524–525`), and add Gamepad `Inspect mode`, click-to-assign alternatives, and `≤ 3 flashes/s` cap `[ux-designer]`
- [RECOMMENDED] UI Requirements / AC-TL-19 (`R-R3-14`): Expand `AC-TL-19` to cover Breakthrough Preview, Event Cards, Z5 Sealing Progress, Formation node, custom tooltips, colourblind, Reduced Motion, `150%` UI scale, and 40% VI expansion; add `accessibility-requirements.md` & `hud.md` to `:599` `[ux-designer, qa-lead]`
Reviewed-Content-Hash: design/gdd/talismans.md 8f43d919f4e6ecb5c9442415d5e50d1d09f86975
Reviewed-Content-Hash: design/registry/entities.yaml fd50a20a42f5ba9d83d72dd996180680c19a3258
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md a97e820b576005d9fa1460cc568a4e26dd33da88
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/modifiers.md db9046bdd222e76820aa96ede583f73dea409acd
Reviewed-Content-Hash: design/gdd/effects.md f3671f0c22724b890e26b6d39565d7f458fe8eb7
Reviewed-Content-Hash: design/gdd/canh-gioi.md 0895674473ce7c4144af8cd36832e246e0263345
Reviewed-Content-Hash: design/gdd/combat.md dccfeb2614006f8d563bab8e177fe6d426fa4573
Reviewed-Content-Hash: design/gdd/combat-defence.md f2b147dd913e21f9df2a85041a3deb493c7829d4
Reviewed-Content-Hash: design/gdd/thien-kiep.md 94f9647267840b3bf5c8769af03abefd41a33aa8
Reviewed-Content-Hash: design/gdd/travel-map.md c7db1a492a4eccee175ae010f98b8c96bfaf64f4
Reviewed-Content-Hash: design/gdd/trade-goods.md 4114de5549c4bfffef3fe811c59a175c6cac4188
Reviewed-Content-Hash: design/gdd/regional-economy-trade.md 9084dfbd255e932a97758bd1b5e83345088fa717
Reviewed-Content-Hash: design/gdd/dao-do.md 109be181f5c1922863c46a82767208620cb97746
Reviewed-Content-Hash: design/gdd/npc-traits.md a0b8ada2b6921f873c1220a787cd379fc6560eb2
Reviewed-Content-Hash: design/gdd/cave-abode.md 778872c293211717a7ebe29e9e4e62de1fa1f5f8
Reviewed-Content-Hash: design/gdd/item-database.md deecc2e2f9d9cc9e3d07ff0f5ee2b62af610bb42
Reviewed-Content-Hash: design/gdd/character-stats.md 4495f351685bb12a91025c1cf8eeb056b6d06d7e
Reviewed-Content-Hash: design/gdd/formations.md 3a3b92ce1f71d2b406b26e90bad864bae3068c00
Reviewed-Content-Hash: design/gdd/artifact-refining.md b374347dc454f87db66a46d33b708e94a0510bb5
Reviewed-Content-Hash: design/gdd/alchemy.md f1c493503acf3471d11d9c16940387721eea9abd
Reviewed-Content-Hash: design/art/art-bible.md 20ffdeb68cb564156626938fbe3c52b04e46ba2c
Reviewed-Content-Hash: design/ux/hud.md a73538c324d1a6b573490e8149984b4d11ff6156
Reviewed-Content-Hash: design/ux/fight-screen.md 44c75b54cd7800a4e4737e3fef1b118e374be989
Reviewed-Content-Hash: design/ux/inventory.md a3480c3894d2a5b9e07c9cce36348d7021ed73ed
Reviewed-Content-Hash: design/ux/diagram-editor.md 5b8b825f0976b1df2126334f56c55aeb6afb86e4
Reviewed-Content-Hash: design/ux/interaction-patterns.md 24a7bf7d317143742327ddc9c5c1608e0258e51a
Reviewed-Content-Hash: design/accessibility-requirements.md 963ebd59e92f9b9eba1377a658e660772c158a29
Reviewed-Content-Hash: assets/data/crafting_talismans.json cd80e10ad829a09ba20e10cca241a6ad40a273a2
Reviewed-Content-Hash: assets/data/items_materials.json db7a41e1a870276f7538973f0ebcc6a1554573a6
Reviewed-Content-Hash: assets/data/items_herbs.json 44d16f7e715cce8a3b579ea64a1c9b7c9c234547
Reviewed-Content-Hash: assets/data/province_buildings.json 1669335e9bb906fee411f1370b95ca4089a732c1
Reviewed-Content-Hash: assets/data/economy.json daac86342407698f9b7e460c938c86735adf206d
Reviewed-Content-Hash: assets/data/map_works.json 2205b138edb25af7640e9f307387ff23047eed63

## Review — 2026-11-29 — Verdict: NEEDS REVISION
Review mode: full · Workflow: standard
Scope signal: M
Specialists: game-designer, systems-designer, economy-designer, qa-lead, ux-designer, creative-director
Blocking items: 12 | Recommended: 21
Summary: Round 4 confirms `talismans.md` has a coherent, pillar-aligned architecture — all 8 GDD sections pass, `entities.yaml` is clean (`548` entries, `0` errors), 50,000-trial Formula H conservation holds (`0` violations), and all 6 Round 3 UX/Art Bible items closed cleanly — but the Round 3 revision pass introduced targeted regressions and left partial closures on 12 consolidated Blocking items across *Phù Bảo* blood-essence ignition (1-HP free-discount exploit + low-HP suicide trap + zero UI/Fight-Screen/tooltip visibility), unguarded *Phù Bảo* pre-activation `Silence`/`Charmed`/`Sleep` bypass, F3 `huyen_thuan_phu` `W4` leak into `Common Ward` & `AC-TL-09` contradiction, T0/T1 smart-default picker dead-end + herb value sort bug, three live-code economy contracts (`phu_bao_sale` 0-LT destruction, `market.gd` `Dp = 1.0` resale collapse, and `GameSession._end_life()` death-rollback ordering + partial-stack splitting), and four QA math/persistence/FSM defects (`AC-TL-03b` false `≤` bounds, `AC-TL-12a` `2,125` LT purse error, missing `sealing_job` Save/Load fields, and Table 1 final-tick non-fatal event `Continue`). All 12 are surgical fixes requiring no structural redesign.
Prior verdict resolved: Partial (6/13 Blocking + 10/14 Recommended cleanly closed; 7/13 Blocking + 4/14 Recommended partial/reopened/regressed; 3 net-new Blocking items surfaced)
Findings:
- [BLOCKING] Rule 5d / Formulas F5 / Tuning Knobs / Edge Cases / AC-TL-13 (`B-R4-1`, regressed `B-R3-1`): Clamping `hp_blood` to `live_hp - 1.0` while gating only on `live_hp > 1.0` (`:90, 369, 373–375, 526, 664`) creates a 1-HP free-discount exploit (`>97%` tax waived at `live_qi = 0, live_hp = 2`) and a `20% → 1` HP suicide trap, and omits `Shield Pays the Blood`/`Whetstone Vow`/`Debt of Stone` interactions; require full affordability `live_hp - 1.0 >= hp_need - 1e-6` with tunable `pb_blood_ratio = 0.50` and explicitly exempt `hp_blood` from those 3 Effects `[game-designer, creative-director]`
- [BLOCKING] Rule 5d / Formulas F5 / Edge Cases / AC-TL-13 (`B-R4-2`, partial `B-R3-2`): Pre-activation gate (`:369`) omits `Silence` (blocking `talisman`/`sealed_element`), `Charmed` (`charmed`), and `Sleep` (`asleep`), letting `gap == 0` fire through all three curses, making pre-afflicted `gap ≥ 1` burn non-refundable `qi_paid`/`hp_blood` and self-abort/reset `pb_ready_cd`, and leaving `Sleep`'s `stop_clock` vs. `pb_ready_cd` undefined; gate pre-activation on `not Silenced/Charmed/Asleep` (waiting with `0` spend and no reset), scope `:376` aborts to mid-channel applications, and pause `pb_ready_cd` during `Sleep` `[game-designer, creative-director]`
- [BLOCKING] Rule 5b / Catalogue / Formulas F3 / AC-TL-06b / AC-TL-09 (`B-R4-3`, partial `B-R3-4` / contradiction `R-R3-1`): `:310–312, 333, 656` fold `huyen_thuan_phu` into character-wide `y_4`/`W4` (leaking into `Common Ward` and creating `ws`/`W4` ratio mismatch), while `AC-TL-09` (`:659`) asserts `+28 W4` on `kim_cuong` at `tp = +40` contradicting F3's `+20 + 40 = +60 W4_tal`; separate `y_4,other` (`W4_standing`), `W4_shield` (non-talisman shield wards), and `W4_tal` (`kim_cuong`, `1 + ws_tal/100`), and update `:333`, `AC-TL-06b`, `AC-TL-09`, and `entities.yaml:3018` `[game-designer, systems-designer, qa-lead, creative-director]`
- [BLOCKING] Rule 6 / Edge Cases / AC-TL-04 (`B-R4-4`, regressed `R-R3-6`): Smart-default material picker (`:106, 506, 653`) dead-ends on T0 (`hoa/thuy/moc/tho`) and T1 (`moc/tho`) without matching herbs against `items_materials.json` (Step 1 picks neutral R1/R2 substrate while Step 2 finds no below-`min_rarity` catalyst), and sorting matching herbs by `age == mature_years` before `herb_value asc` burns a `3,000` LT unaged R6 `hoa_than_qua` ahead of an `11` LT 10-year `hoa_linh_chi`; add deterministic Step 2 qualifying-substrate fallback (`1` cheapest matching `rarity ≥ min_rarity[tier]` substrate) and sort herb catalysts by `(herb_value asc, age asc, origin_market asc, item_id asc)` `[systems-designer, economy-designer, qa-lead]`
- [BLOCKING] Rule 9 / Formulas F5 / Edge Cases / AC-TL-13 (`B-R4-5`, partial `B-R3-6`): `phu_bao_sale` (`:128, 362, 531, 664`) destroys a *Phù Bảo* for `0` LT in on-continent marketless regions (`sect_id == ""` → `money_ledger.gd:191`) or depleted pools (`floor(balance) < 1`), and pre-clamping against `0.0` breaks off-continent `MoneyLedger.player_take` (`money_ledger.gd:187–190`); specify explicit 3-branch settlement (off-continent `max(1, floor(value_of * 0.60))`, marketless refuse, on-continent refuse if `floor(pool_balance) < 1`) `[economy-designer]`
- [BLOCKING] Rule 9 / Formulas F5 / Edge Cases / AC-TL-13 / AC-TL-16 (`B-R4-6`, partial `R-R3-7`, escalated): `slip_read_only(q_sold, V = 0)` on `(talisman, 4)` (`:128, 362, 531, 664, 668`) omits crafted-class `Dp`; live `market.gd:292–300` defaults `Dp = 1.0`, collapsing *Phù Bảo* resale by `99%` (`3,780 → 35` LT) after 1 normal Tier-3 sale; explicitly define crafted-class `Dp` using `(talisman, 4)` demand base (`D_min` floor) and fallback `slip_eff = 1.0` when absent `[economy-designer, creative-director]`
- [BLOCKING] Rule 5d / States Table 1 / Formulas F5 / Edge Cases / AC-TL-12a/12b (`B-R4-7`, partial `B-R3-8`): Live `GameSession._end_life()` (`game_session.gd:3153, 3175`) runs `_settle_player_purse` & `items_on_death` BEFORE `_pass_season()` returns (or directly from `choose()`), stranding `reserved_ink` and leaving `reserved: true` permanently stuck, and partial-stack splitting is unspecified (`:94, 141–143, 363, 530, 662–663`); mandate root death-cleanup hook inside `_end_life()` before purse/item settlement, split exact quantities into dedicated `reserved: true` records at start (`Market.sell` refuses `reserved: true`), and re-merge on `Cancelled` `[economy-designer]`
- [BLOCKING] Boundary Checks / AC-TL-03b (`B-R4-8`, partial `B-R3-11`): Three mathematically false `≤` assertions in `AC-TL-03b` (`:457, 467, 649–651` — T4 Prep `0.60` = `1.67619 > 1.676`, `an_than` `0.792` = `1.82042 > 1.820`, `pha_canh` `0.792` = `0.56038 > 0.560`) and unspecified `ink_asym` rounding; pin `ink_asym = max(1, ceil(ink_frac * uv * yield_base * 0.50 - 1e-6))` and raise bounds to `≤ 1.677`, `≤ 1.821`, `≤ 0.561` `[qa-lead]`
- [BLOCKING] Formulas F5 / AC-TL-12a (`B-R4-9`, reopened `R-R3-10`): `2,125` LT purse-balance arithmetic error in `AC-TL-12a` (`:662`: burning `3,938` from `10,000` leaves **`6,062` LT**, not `3,937`) and misleading parenthetical in F5 (`:367`: `"leaving ink_pb − ink_net in c.linh_thach"`) `[qa-lead]`
- [BLOCKING] Rule 5d / Data Schema / Dependencies / AC-TL-18 (`B-R4-10`, net-new): Save/Load `sealing_job` contract (`:94, 188, 560, 670`) lists only `seasons_remaining` and `reserved_ink`, omitting mandatory persisted fields (`tier`, `sealed_art_id`, `sealed_element`, `pattern_id`, `reserved_items`, `pending_resolution`) needed to resolve or cancel after reload `[qa-lead]`
- [BLOCKING] States Table 1 / Edge Cases / AC-TL-12b (`B-R4-11`, reopened `B-R3-10`): Table 1 (`:142`) and `AC-TL-12b` (`:663`) leave final-tick (`seasons_remaining == 1`) non-fatal blocking-event **Continue** undefined (risking an off-by-one extra season); transition to `seasons_remaining = 0` / `pending_resolution = true` so `Continue → Drawn` with `0` extra seasons (`Cancel`/death → `Cancelled` before `Drawn`) `[qa-lead]`
- [BLOCKING] UI Requirements / AC-TL-19 (`B-R4-12`, net-new): Blood-essence (*tinh huyết*) shortfall ignition has ZERO UI, Fight Screen, or level-1 tooltip visibility (`:609–612, 671`), violating Pillar 2, `hud.md:54`, `interaction-patterns.md:123`, and `fight-screen.md:17, 148, 154, 180`; disclose `pb_windup`/`qi_cost`/blood-essence risk on level-1 tooltip, `CombatTab`, and Fight Preparation Safety Latch (`gap ≥ 1`), and add Fight Screen Combat Log lines, labelled floating HP-loss indicator, `STATUS`-row `pb_windup` progress bar + tooltip, Post-Fight `Talismans Used` blood-essence readout, and `AC-TL-19` checks `[ux-designer, creative-director]`
- [RECOMMENDED] UI Requirements / AC-TL-19 (`R-R4-1`, downgraded from UX-B2): Align `InventoryWindow` empty-state strictly to `inventory.md:107, 144` (`"none"` / `"You carry nothing yet."`); move `"You hold no talismans yet."` to `TalismanScreen` or remove it `[ux-designer, creative-director]`
- [RECOMMENDED] Rule 4 / F6 / Dependencies / AC-TL-14b (`R-R4-2`): Clarify `talisman_altar` `MapWorks` direct `c.linh_thach -= cost` outside `M` (never decrementing `m_books.player_net` without a burn line) and add `stat: "talisman_altar"`, `material_elements`, and `snappedf` back-link notes at `:549` `[economy-designer, creative-director]`
- [RECOMMENDED] Rule 5a / Dependencies (`R-R4-3`): Add owed back-link to `effects.md:729` (`Paid in Advance` silently obsoleted by `cost_share = 0`) and cross-reference `Talisman Sleeve` (`effects.md:704`) `[game-designer]`
- [RECOMMENDED] Rule 5d / F5 / Tuning Knobs (`R-R4-4`): Replace hard `pb_sealer_l4_cap = 40` ceiling with a smooth asymptotic curve to honor `scale-without-caps` `[game-designer]`
- [RECOMMENDED] Rule 5a/5d / F5 (`R-R4-5`): Define `pb.compiled_tags` explicitly for Formations & `Silence`, specify positive Formation bonuses/Gate/adjacency & `Final Clause` (`effects.md:665`) on `ARMED` *Phù Bảo*, and revisit `body_cost_share > 0` exclusion for *thể tu* `[game-designer, systems-designer]`
- [RECOMMENDED] Rule 5a/7 / F3 (`R-R4-6`): State `thanh_tam` rolls are unshifted by `khi_van`, cite debuff cleanse locks (`effects.md:359, 708–709`), tighten default guard to `"own cleansable debuff/curse ≥ 1"`, and list `thanh_tam` as unscaled by `talisman_power_pct` in Rule 7 `:117` `[game-designer]`
- [RECOMMENDED] Rule 5d / F5 (`R-R4-7`): Explicitly state donor attached Effects/conditional bonuses are omitted on *Phù Bảo* compile and tighten added-Soul exclusion wording at `:93` `[systems-designer]`
- [RECOMMENDED] Rule 5b / F3 (`R-R4-8`): Clarify dual-payload wards scale shield payload only under `huyen_thuan_phu` `[systems-designer]`
- [RECOMMENDED] Rule 4 / F1/F6 / Edge Cases (`R-R4-9`): Align `talisman_altar` active-level reads with `cave-abode.md:67–68` (`Fading` while `level > 0` & raise-in-progress `Building` via `MapWorks.effective_level`) `[systems-designer]`
- [RECOMMENDED] AC-TL-02 (`R-R4-10`): Pin `talisman_success_total = 0` & unclamped `p0`, and specify constituent base purities for Thunder variant-root test `[qa-lead]`
- [RECOMMENDED] AC Tolerance Header (`R-R4-11`): Add unitless ratio/margin (`±0.0005`) and float LT/unit (`±0.05`) tolerances to `:642` `[qa-lead]`
- [RECOMMENDED] F7 / AC-TL-11 (`R-R4-12`): Clarify `"jungle tile 35 (route tile k = 45)"` and tighten `an_than` probabilities to `25.78%` / `13.85%` `[qa-lead]`
- [RECOMMENDED] Rule 5a/5c / F2 / AC-TL-17 (`R-R4-13`): Pin F2, normal-fight `p_keep`, and combined Travel keep RNG draw orders, and make multi-stack deduction order universal across all consumption paths `[qa-lead]`
- [RECOMMENDED] States Table 2 (`R-R4-14`): Keep `Slotted → Sold` distinct from `Exhausted` (`:154`) and add `Held → Held` partial stack sale (`:153`) `[qa-lead]`
- [RECOMMENDED] AC-TL-06b/13/18/19 (`R-R4-15`): Sharpen `AC-TL-06b` (`W4` scopes & same-realm `thanh_tam`), `AC-TL-13` (`gap == 0` & `hp_need` refusal boundary), `AC-TL-18` (full fields), and `AC-TL-19` (interactive QA checklist beyond screenshots) `[qa-lead]`
- [RECOMMENDED] Visual/Audio (`R-R4-16`): Specify §7.5 colour-field hue fallback for elementless Combat tiles (`kim_cuong`, `than_hanh`) and `kim_cuong`'s §7.3 stacked-bar badge `[ux-designer]`
- [RECOMMENDED] UI Requirements (`R-R4-17`): Dock `CombatTab` Talisman zones onto `diagram-editor.md:27–50` `C1–C5` layout so `C2` Board isn't crushed at `1280×720` `[ux-designer]`
- [RECOMMENDED] Visual/Audio / UI Requirements (`R-R4-18`): Clarify Phase 4 1-season draw focus vs. `hud.md:664` & `art-bible.md:182` cinnabar commit rule `[ux-designer]`
- [RECOMMENDED] UI Requirements (`R-R4-19`): Add 1-line helper note under `Blind-Fight Auto-Arm` clarifying Foreseen/Ambush always start `SAFE` `[ux-designer]`
- [RECOMMENDED] UI Requirements (`R-R4-20`): Place `2/3` numeral on `116×132` Inventory cards (`● ● ○` pips in `Selected` pane only) and document `"Open Workshop"` button in `:612` row `[ux-designer]`
- [RECOMMENDED] UI Requirements / AC-TL-19 (`R-R4-21`): Assert keyboard focus order, AccessKit names/states, and `UiScale` bounds (`100%` at `1280×720`, `150%` at `1920×1080`, `75%` floor) in `AC-TL-19` `[ux-designer]`
Reviewed-Content-Hash: design/gdd/talismans.md 2876661613de7f54f95f36271feddd85a388b39c
Reviewed-Content-Hash: design/registry/entities.yaml 42411ac00498e2fe1beb7d61940145486f333a59
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md a97e820b576005d9fa1460cc568a4e26dd33da88
Reviewed-Content-Hash: design/gdd/game-concept.md 298b328c3fc46b9031e6f213f6d0d4a8eb26b320
Reviewed-Content-Hash: design/gdd/modifiers.md db9046bdd222e76820aa96ede583f73dea409acd
Reviewed-Content-Hash: design/gdd/effects.md f3671f0c22724b890e26b6d39565d7f458fe8eb7
Reviewed-Content-Hash: design/gdd/canh-gioi.md 0895674473ce7c4144af8cd36832e246e0263345
Reviewed-Content-Hash: design/gdd/combat.md dccfeb2614006f8d563bab8e177fe6d426fa4573
Reviewed-Content-Hash: design/gdd/combat-defence.md f2b147dd913e21f9df2a85041a3deb493c7829d4
Reviewed-Content-Hash: design/gdd/thien-kiep.md 94f9647267840b3bf5c8769af03abefd41a33aa8
Reviewed-Content-Hash: design/gdd/travel-map.md c7db1a492a4eccee175ae010f98b8c96bfaf64f4
Reviewed-Content-Hash: design/gdd/trade-goods.md 4114de5549c4bfffef3fe811c59a175c6cac4188
Reviewed-Content-Hash: design/gdd/regional-economy-trade.md 9084dfbd255e932a97758bd1b5e83345088fa717
Reviewed-Content-Hash: design/gdd/dao-do.md 109be181f5c1922863c46a82767208620cb97746
Reviewed-Content-Hash: design/gdd/npc-traits.md a0b8ada2b6921f873c1220a787cd379fc6560eb2
Reviewed-Content-Hash: design/gdd/cave-abode.md 778872c293211717a7ebe29e9e4e62de1fa1f5f8
Reviewed-Content-Hash: design/gdd/item-database.md deecc2e2f9d9cc9e3d07ff0f5ee2b62af610bb42
Reviewed-Content-Hash: design/gdd/character-stats.md 4495f351685bb12a91025c1cf8eeb056b6d06d7e
Reviewed-Content-Hash: design/gdd/formations.md 3a3b92ce1f71d2b406b26e90bad864bae3068c00
Reviewed-Content-Hash: design/gdd/artifact-refining.md 436cea9def3ff95d5c1fdb9bd6251c9f0b10ba8a
Reviewed-Content-Hash: design/gdd/alchemy.md f1c493503acf3471d11d9c16940387721eea9abd
Reviewed-Content-Hash: design/art/art-bible.md 20ffdeb68cb564156626938fbe3c52b04e46ba2c
Reviewed-Content-Hash: design/ux/hud.md a73538c324d1a6b573490e8149984b4d11ff6156
Reviewed-Content-Hash: design/ux/fight-screen.md 44c75b54cd7800a4e4737e3fef1b118e374be989
Reviewed-Content-Hash: design/ux/inventory.md a3480c3894d2a5b9e07c9cce36348d7021ed73ed
Reviewed-Content-Hash: design/ux/diagram-editor.md 5b8b825f0976b1df2126334f56c55aeb6afb86e4
Reviewed-Content-Hash: design/ux/interaction-patterns.md 24a7bf7d317143742327ddc9c5c1608e0258e51a
Reviewed-Content-Hash: design/accessibility-requirements.md 963ebd59e92f9b9eba1377a658e660772c158a29
Reviewed-Content-Hash: assets/data/crafting_talismans.json cd80e10ad829a09ba20e10cca241a6ad40a273a2
Reviewed-Content-Hash: assets/data/items_materials.json db7a41e1a870276f7538973f0ebcc6a1554573a6
Reviewed-Content-Hash: assets/data/items_herbs.json 44d16f7e715cce8a3b579ea64a1c9b7c9c234547
Reviewed-Content-Hash: assets/data/province_buildings.json 1669335e9bb906fee411f1370b95ca4089a732c1
Reviewed-Content-Hash: assets/data/economy.json daac86342407698f9b7e460c938c86735adf206d
Reviewed-Content-Hash: assets/data/map_works.json 2205b138edb25af7640e9f307387ff23047eed63
Reviewed-Content-Hash: src/gameplay/economy/money_ledger.gd 8b8cceeaba7166c602bb9b2357a192434a1d561a
Reviewed-Content-Hash: src/gameplay/economy/world_money.gd 5ec0118df1d5b09eb4a506c5bd09b36ac8834917
Reviewed-Content-Hash: src/gameplay/economy/world_economy.gd 87e149c7698d03b4ce86dd73c7fa7ffb327dc9cd
Reviewed-Content-Hash: src/gameplay/economy/market.gd 36083d0e6bc50b2262b4bca8d750ed32ee277a69
Reviewed-Content-Hash: src/gameplay/world/map_works.gd b4ac3aee62f5ee44d006d08783583351056468e2
Reviewed-Content-Hash: src/gameplay/session/game_session.gd 72cf73f88151e47f7e6e6430b804affe8199b497

## Review — 2026-11-29 — Verdict: APPROVED
Review mode: lean · Workflow: standard
Scope signal: M
Specialists: none (lean single-session review covering Design, Systems, Economy, QA, and UX)
Blocking items: 0 | Recommended: 0
Summary: Round 5 (`lean`) confirms `talismans.md` is complete (`6/6` required + `2/2` advisory sections at `standard` tier), internally and cross-system consistent, and ready for implementation — closing all `12/12` Round 4 Blocking items (`B-R4-1`..`B-R4-12`) and `21/21` Recommended Revisions (`R-R4-1`..`R-R4-21`) with zero regressions. Independent `python -I` verification confirmed every formula (`F1–F7`), smooth asymptotic `sealed_l4_pts`, `pb_blood_ratio = 0.50` full-affordability ignition, separated `W4_standing`/`W4_shield`/`W4_tal` scaling, all 25 `(tier, element)` material-only craftability pairs + smart-default Step 2 qualifying-substrate fallback + value-first herb catalyst sort against live `items_materials.json`/`items_herbs.json`, exact `ink_asym` & `AC-TL-03b` Formula J bounds (`0.60` & `0.792`), `AC-TL-12a` `6,062` LT purse math, 8-field `sealing_job` & final-tick `pending_resolution`, `GameSession._end_life()` death-cleanup ordering, 3-branch *Phù Bảo* collector resale with crafted-class `Dp`, `50,000`-trial Formula H conservation (`0` violations), and `14/14` `entities.yaml` entries (`548` total, `0` errors, `0` cross-registry value conflicts).
Prior verdict resolved: Yes (12/12 Blocking + 21/21 Recommended cleanly closed; 0 regressions)
Findings:
- none
Nice-to-Have:
- [NICE-TO-HAVE] Rule 9 / F5 (`market.gd:292–300` back-link): When implementing crafted-class `_place_demand`, consider normalizing market-wide `m.crafted["talisman4"].d` by market-wide settlement weight (`Σ_{p' ∈ m.regions} w_{p'}`) rather than single-region weight (`Σ_{p' ∈ region} w_{p'}`) so multi-region markets sum place shares to `1.0` (single-region `AC-TL-16` fixture stays unchanged).
- [NICE-TO-HAVE] Boundary Checks / AC-TL-03b: Keep 2-decimal precision (`58.75` LT vs. `58.8` LT) in unit-test fixtures for `than_hanh` quantized `draw_cost(0.80)` so it does not sit on the `±0.05` tolerance boundary.
Reviewed-Content-Hash: design/gdd/talismans.md 24d823c2b0ccdac8985ae020207073ef14e57a2a
Reviewed-Content-Hash: design/registry/entities.yaml 27abe51263a8e7da610aebe1a593fbb5f547a19f
Reviewed-Content-Hash: .agents/skills/design-review/SKILL.md a97e820b576005d9fa1460cc568a4e26dd33da88
Reviewed-Content-Hash: design/gdd/effects.md f3671f0c22724b890e26b6d39565d7f458fe8eb7
Reviewed-Content-Hash: design/gdd/canh-gioi.md 0895674473ce7c4144af8cd36832e246e0263345
Reviewed-Content-Hash: design/gdd/modifiers.md db9046bdd222e76820aa96ede583f73dea409acd
Reviewed-Content-Hash: design/gdd/cave-abode.md 778872c293211717a7ebe29e9e4e62de1fa1f5f8
Reviewed-Content-Hash: design/gdd/trade-goods.md 4114de5549c4bfffef3fe811c59a175c6cac4188
Reviewed-Content-Hash: design/gdd/item-database.md deecc2e2f9d9cc9e3d07ff0f5ee2b62af610bb42
Reviewed-Content-Hash: design/ux/inventory.md a3480c3894d2a5b9e07c9cce36348d7021ed73ed
Reviewed-Content-Hash: design/ux/diagram-editor.md 5b8b825f0976b1df2126334f56c55aeb6afb86e4
Reviewed-Content-Hash: assets/data/items_materials.json db7a41e1a870276f7538973f0ebcc6a1554573a6
Reviewed-Content-Hash: assets/data/items_herbs.json 44d16f7e715cce8a3b579ea64a1c9b7c9c234547
Reviewed-Content-Hash: assets/data/map_works.json 2205b138edb25af7640e9f307387ff23047eed63
Reviewed-Content-Hash: assets/data/province_buildings.json 1669335e9bb906fee411f1370b95ca4089a732c1
Reviewed-Content-Hash: src/gameplay/economy/market.gd 36083d0e6bc50b2262b4bca8d750ed32ee277a69
Reviewed-Content-Hash: src/gameplay/economy/money_ledger.gd 8b8cceeaba7166c602bb9b2357a192434a1d561a
Reviewed-Content-Hash: src/gameplay/economy/world_money.gd 5ec0118df1d5b09eb4a506c5bd09b36ac8834917
Reviewed-Content-Hash: src/gameplay/economy/world_economy.gd 87e149c7698d03b4ce86dd73c7fa7ffb327dc9cd
Reviewed-Content-Hash: src/gameplay/economy/craft_economy.gd d81b534143b6deb3ac5206ba47ccfb7247dfb094
Reviewed-Content-Hash: src/gameplay/world/map_works.gd b4ac3aee62f5ee44d006d08783583351056468e2
Reviewed-Content-Hash: src/gameplay/session/game_session.gd 72cf73f88151e47f7e6e6430b804affe8199b497
