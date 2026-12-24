# R2-05 — `sim-world` adversarial re-check of the Wave 8 `F4` fixes

- **Scope:** `v2/crates/sim-world/src/**` against `H04_sim_world.md` (F01–F17) and the world items of `C04_opus_high_story_world.md`; v1 oracle read-only.
- **Tree:** HEAD `57d19570b` plus the uncommitted Wave 8 changes. Other lanes were editing during the review, so line numbers may drift by a few lines. Final harness build: 2026-12-24 19:13.
- **Method:** source reading, plus a scratch Rust harness outside the repo that links the real crates. Observer runs: seed 11 (800 seasons), seeds 7 and 23 (400 seasons each). One player scenario through `SimHost::post`. No repo tests were run. Raw outputs and harness source: `%TEMP%/r205/` (`s11.txt`, `s7.txt`, `s23.txt`, `s11_fix.txt`, `fx_*.txt`, `pl.txt`, `pl2.txt`, `harness/`).
- **Labels:** **LIVE** = seen in a run. **READ** = source only.

## Verdict: FAIL — 5 P0, 14 P1

The ledger, death, pruning, birth, tie-parsing and live-bidding fixes hold. The sect economy, Great Projects and the player's shop do not work.

### Answers to the four hunt questions

| Question | Answer |
|---|---|
| Ties: all op shapes accepted, enmity kept? | **Yes** for parsing and for enmity against friend/rival writes. The reverse direction differs from v1 (P1-12). |
| Markets: buys deliver? | **Yes** for herb1/ore1/beast1/special1. **No** for pills, talismans, artifacts: always `out_of_stock` (P0-4). |
| Markets: sells remove owned items? | Only goods previously bought by class. **Every starting item is refused** (P0-5). |
| Regional stock and prices vary? | **Yes** for the 4 raw classes (herb1 0.51–1.91). **No** for crafted: same price in all 7 markets, stock 0. |
| `MoneyLedger` conserves? | **Yes.** Largest gap 1.3e-7 (6.9e-7 in the counterfactual run). |
| Auctions: counter-bids, no full `max_bid` charge, no refund mint? | **Yes.** Bid 1,025 → NPC countered 1,077; proxy max 3,234 paid 1,528; `minted` unchanged across the auction. |
| Diverse lots? | Diverse kinds, but every lot is a stub with no template (P1-4). |
| 1,010 pre-1200 events kept? | **Yes**, 1010/1010 on all three seeds, to Y1400 on seed 11. |
| 0 dead heads at Y1300? | **Yes.** The maximum was 0 in every season of every run. |
| ~5,000 living? | **Yes**, 4,952–5,001 at checkpoints. |
| Great Projects credit `pool_lt`? | Yes. |
| Great Projects complete stages? | **No.** Stage total 34 → 34 over 800 seasons, and 5 pools stall at the target even when funded (P0-3). |

---

## P0

### P0-1 — Sect levels collapse to near zero in the first year (LIVE, NEW regression from the F06 fix)
- **Proof:** `economy/world_money_late.rs:369` now calls `sects/works.rs:33 build_best`. HEAD only burned the cash there. `build_best` reads `invested_of` (`works.rs:60`), adds this season's spend and **overwrites** `levels[track]` (`works.rs:76-86`). `invested` was never seeded: `sects/economy.rs:252 seed_investment` has zero callers.
- **Live, seed 11, sum over 50 sects:**

| Season | holdings | institutions | military | trade |
|---|---|---|---|---|
| start | 181 | 176 | 182 | 181 |
| 1 | 61 | 176 | 182 | 181 |
| 4 | 61 | 44 | 47 | 72 |
| 800 | 61 | 38 | 54 | 42 |

  Seeds 7 and 23 behave the same. Calling `seed_investment` once before season 1 keeps levels at 181/176/182/187 and they then grow.
- **Knock-on:** holdings sets the sect's share of mine income (`world_money.rs run_mines`), and military feeds `war_defense_mult`.
- **v1:** `world/world_builder.gd:82`.
- **Fix:** call `seed_investment(sect_economy_config(), &mut db)` at the end of sect seeding in worldgen, and on load for any sect that has `levels` but no `invested`. In `build_best`, if a track is missing from `invested`, start from `total_cost(cfg, track, level)`. Add a test that `build_best(ε)` never lowers a level.

### P0-2 — The stone faucet is about 16× too small, so the sect economy goes bankrupt (LIVE, pre-existing, cross-lane: `sim-session`)
- **Proof:** `v2/crates/sim-session/src/worldgen_topo.rs:574-583` hardcodes site output (`spirit_vein` 200, `mine` 14, `beast_lair` 12, herb 12, all × density). v1 `world/map_production.gd:197-222 init_site` uses `site_grade_value × kind_value_mult / unit_value` from `map_resources.json`. The same constants are in HEAD's `worldgen.rs:639`, so F4 did not cause this. Round 1 missed it.

| Site kind | v2 base output | v1 formula |
|---|---|---|
| spirit vein | 23,439 | 507,600 |
| ore mine | 2,091 | 19,772 |
| beast lair | 1,734 | 73,600 |

- **Measured mint:** v2 **11,737 stones a season**; v1 **171,939–198,680** (`production/qa/gameplay-polish-review-2026-12-13/world-sim-60y-seed11.md`).
- **Effect, v2 seed 11:** total treasuries 1,575,000 → 82,994 (Y1205) → 1,437 (Y1210, 48 of 50 sects at zero). Market pools 315,000 → 10,995 by Y1230. Sectless cultivators reach 2,495 at Y1300. 96 % of auction lots go unsold.
- **Counterfactual** (v1 base formula + `seed_investment`, 400 seasons): treasuries 929,316, sectless 12, 96 % of lots sold.
- **Porting the base formula is not enough.** That run mints a flat 253,800 a season, veins never deplete, and NPC purses grow 2.0 M → 23.6 M (v1 holds about 3.4 M in total). Also:
  1. Port `settle_weight` (`map_production.gd:468`, nearest settlement in reach). `provinces/map_production.rs:236-263` looks up the site's own kind, so every vein gets the `none` weight 0.5.
  2. Port `reserve_start_choices` and `reserve_seasons` (60).
  3. Re-check the stones sink and `season_upkeep_and_tribute` (P1-1) against v1's −2 %…+5 % a year band.
- **Gate:** assert mint per season and total money within a band of v1 at Y1210 and Y1260.

### P0-3 — Great Projects can never finish a stage by sect funding (LIVE; F05 NOT FIXED)
- **Proof:** `provinces/great_projects.rs:403-404` sets `npc_alloc = min(need, …)`, then `gp_cash = npc_alloc × (1 − goods_frac)`. Only that **half** is credited (`world_money_late.rs:359`). Each season therefore closes half of the remaining gap. `credit_sect_allocation` stops at `rem <= 1e-6` (`great_projects.rs:428`), while completion needs `pool + 1e-9 >= target` (`:445`).
- **Live, faucet repaired, remaining gap at season 120 and again at season 240:**

| Project | Target | Gap s=120 | Gap s=240 |
|---|---|---|---|
| l34 | 127,776 | 1.28e-6 | 1.28e-6 |
| l874 | 159,720 | 1.30e-6 | 1.30e-6 |
| l39 | 351,384 | 27,093 | 1.24e-6 |
| l214 | 351,384 | 33,292 | 1.96e-6 |
| l47 | 72,600 | 2.5e-4 | 1.93e-6 |

  In 400 seasons only one stage completed (l33). Its sect owns two projects, and the bug below overfilled the first.
- **Second bug, `:433`:** `put = rem.min(need.max(rem))` always equals `rem`, so everything goes to the first project in string order and the surplus is not passed on.
- **Fix:** credit `npc_alloc` (cash + goods share) as v1 does (`great_projects_sim.gd:57-72`, whole stones). Use `put = rem.min(need)`. Complete the stage when `target − pool < 1.0`. Add a test that a funded single-project sect completes a stage.

### P0-4 — Pills, talismans and artifacts can never be bought (LIVE; F04 half fixed)
- **Proof:** `sim-session/src/worldgen_topo.rs:17-25 MARKET_CLASSES` still lists `pill1/talisman1/artifact1`, seeded into `"classes"` (`worldgen_links.rs:218`), where nothing supplies them. `economy/market_ops.rs:256` searches `"classes"` before `"crafted"`, so the empty copy wins.
- **Live:** the `"classes"` copies have stock 0 in all 7 markets from season 1, with prices rising to 1.60–1.80. Buying each of the three returned `out_of_stock` while the `crafted` copy still held stock.
- **The `crafted` copy also runs dry.** In `economy/world_economy_cal.rs:120-200` output and demand are frozen at equal values, so stock only decays: pill 371 → 0 by Y1240, all three 0 by Y1350. Price is the same in every market. The counterfactual run does not change the empty `"classes"` copies.
- **Fix:** remove the three IDs from `MARKET_CLASSES`, and strip them from `"classes"` on load. Recompute crafted output and demand each season from workshop activity, regional need and player turnover (v1 `economy/world_economy.gd:2038, 2620`).

### P0-5 — The player cannot sell anything they own by item (LIVE; F09 half fixed)
- **Proof:** `sim-session/src/actions/economy.rs:42-51` rejects any `good_id` that is not a key of the market's `"classes"`, before `bulk_sell` can resolve an item ID.
- **Live:** item IDs `i536`–`i539` and template IDs `ngung_khi_thao`, `hoa_cau` were all refused with `not_for_sale`. Those are the player's whole starting inventory. Only the class key `herb1` worked.
- **Pricing:** `:53-54` always pass a unit value of `10.0`, so real item value and the class's value are ignored. Selling `herb1` consumed the player's two herbs worth 2 each at the flat 10 value.
- **Fix:** for `side == "sell"`, resolve the ID as item, then template, then class. Pass `0.0` so `market_ops` uses the real value. Keep the class check for buys, across both buckets.

---

## P1

| ID | Finding and proof | Fix |
|---|---|---|
| **P1-1** LIVE | **Track upkeep and vassal tribute never run.** `sects/economy.rs:311 season_upkeep_and_tribute` has no caller; no `upkeep` or tribute cause appears in 800 seasons of ledger. Building upkeep is charged 100 % in cash (`world_money_late.rs:141`); v1 charges `1 − goods_frac` (50 %) and books the rest to `kind_due` (`sects/sect_works.gd:1000`). Works investment also counts only the cash half. | Call it in S7a before stipends, with the v1 cash/goods split and the two-unpaid-seasons level drop (`sect_economy.gd:315`). Halve the building cash charge. |
| **P1-2** LIVE | **Rarity 2–3 goods have no market.** Provinces make herb2 7,210, herb3 4,018, ore2 37,012, special2 6,880 a season at start, but no such class exists. Buying `herb2` or `beast2` gives `not_for_sale`. H04 F04 step 3 was not done. | Seed herb1–3, ore1–2, beast1–2, special1–2. |
| **P1-3** LIVE | **NPC power is on two scales.** Worldgen uses `15×(1+4r+0.3s)` (`sim-session/worldgen.rs:352`), so realm 2 is 135–148. `on_breakthrough`/`on_stage_up` set the build estimate (`build_gen/generator.rs:209`), about 15,000 for realm 2. Growth is capped at **2 NPCs a season** (`sim-session/ticker/mod.rs:518`). At Y1300, 3,589 of 3,829 newborn Luyện Khí still have exactly 15. World duels are decided on this number. | Use one estimator at worldgen, birth, stage-up and breakthrough. Call `refresh_power` for everyone who advanced; keep the cap for tree allocation only. |
| **P1-4** LIVE | **Auction lots are unusable stubs.** All have an empty `template_id` and names like "Spirit Artifact #4" (`auctions/bidding_lots.rs:99-206`). 13,944 of 13,944 lots came from the house. No NPC consignments, `grand_venue_id` always −1 in the sampled auction, `house_category_weights` unused. | Build lots from real templates with rolled stats; add NPC surplus and grand venues (v1 `market_auctions_bidding.gd:909, 1663-1765`). |
| **P1-5** LIVE | **NPC bidding has no valuation.** `auctions/bidding.rs:130-146` takes the richest NPCs and sets their limit to `min(1.35 × value, cash)`. Funded run: 6,500 of 6,696 sales at exactly 1.35×. Shipping tree: 405 of 587 at the 0.90 reserve, 109 at 1.35. | Port need-based evaluation (`N_mirror`), feud spite and great-seat visitors. |
| **P1-6** READ | **A failed attacker is punished as if conquered.** `sects/wars.rs:194` calls `conclude_war(d, a)`, which takes a region from the attacker, makes it a vassal, or fines it. v1's `failed` branch only drops military and attitude (`sect_politics.gd`, `end == "failed"`). Score is still ±15 a season, with no war deaths (v1 `_war_losses:3087`), weariness or war cost. | Pass an outcome (`won`/`failed`/`truce`) to `conclude_war`. Port losses through `npc_death`. |
| **P1-7** LIVE | **Vassal politics are inert.** Loyalty is pulled toward 50 (`sects/politics.rs:484`); by Y1210 all 43 vassals are `restless` and stay so to Y1400. No rebellion, secession or founding. `attitude_target` (`:130`) still ignores grudges, wars and pacts. AI wars follow a fixed gap of at least 10 years (`:620`): 25 in 200 years. Truces are always accepted (`wars.rs:127`). | Port v1 `sect_politics.gd:910-955, 2760, 6276`. Replace the 50 pull with real drivers. |
| **P1-8** LIVE | **Ratings cover almost nobody.** The ID mismatch is fixed, but the batch cap went from 2 to **1 fighter a year** (`sim-session/ticker/gd_bridge.rs:152`), always from the lowest IDs. 45 of 5,000 are rated at Y1400. | Compile up to `live_budget`, rotating over all living fighters. |
| **P1-9** LIVE | **Treasure Pavilion showcases are always empty** (0 items at every checkpoint). `economy/pavilion.rs:278 curate_showcase_yearly` now restocks but still has no caller. Its items also lack templates. | Call it each Spring and once at worldgen; use real templates. |
| **P1-10** LIVE/READ | **Great Projects have no life cycle.** No funding→building seasons, upkeep decay or NPC opening of new projects. Funding follows `founder_sect_id` (`great_projects.rs:393, 419`), so after conquest the loser keeps paying. Perks (`:203 project_perk_value`) have no caller. Story-opened projects have no founder, phase or cost (`sim-story/scripted/extra_mutations.rs:278`), so they stay at stage 0. | Port `great_projects_sim.gd:335, 444, 1818-2060`; pay by current holder; fill story projects through one constructor. |
| **P1-11** READ | **No heirs.** `demographics/s2_people.rs:651` passes no heir. The comment in `npc_death` promises a spouse or eldest child, but the code only uses `req.heir`. Estates always go to the sect or are burned. | Port `Inheritance.heir_of` (`inheritance.gd:73`) and call it when `heir` is `None`. |
| **P1-12** READ | **Any enmity write erases a strong friendship.** `ties/ties_ops.rs:562-586` replaces `soft` even for delta 1. v1 refuses when a stronger soft tie holds (`relationships/ties.gd:955-961`) and when a feud exists (`:931-934`). | Compare `100 × delta` with the current level before switching kind, both ways. |
| **P1-13** READ | **Buying by class gives a nameless good.** The item's name and template are the class ID (`herb1`), with no cargo check, and bulk sales have no price slippage (v1 `market.gd:1818, 1927, 1989`). | Pick a real good of that class; add cargo and slippage. |
| **P1-14** READ | **Beasts and colonies are still shallow.** `demographics/beasts.rs run_s6_beasts` still gives a flat +5 to every loyal hatched beast, with no feeding or loyalty drift. Colonies in `breed` grow 10 % a season with no feed cost or cap. Owned beasts fall 36 → 3 by Y1400 (LIVE). | Port `insect_colony_keeper.gd:863-940` and `world_ticker_demographics.gd:754-825`. |

## P2
- `_ht_heirless_estate` is written (`world_money_late.rs:440`) and never read, so a heirless Hóa Thần's stones would freeze. No case occurred in the runs. v1 consumes it in `dynamic_ages_engine.gd:535-560`.
- `w_market_shocks` is written by `sim-story` in several places and never applied to prices.
- Ruined province buildings only accumulate: 0 → 357 of 1,448 by Y1400, with no NPC repair in v2. I did not check v1's repair rate.
- `effective_war_odds`, `sync_natal_pause`, `apply_cast_build_to_person` and `allocate_npc_build` still have no production caller.
- `economy/mod.rs:295` still falls back silently on an `economy.json` parse error. The compact dues rate is hardcoded at the correct 0.025 (`world_money_late.rs:236`).

---

## Fix verification

| H04 | Status | Note |
|---|---|---|
| F01 death settlement | **FIXED**, two gaps | 0 stranded purses on 3 seeds. Heirs P1-11; HT estate P2. |
| F02 auction bidding | **FIXED** (LIVE) | Counter-bid, proxy minimum raise, passing and delivery all work. |
| F03 refunds, split order | **FIXED** | No mint in any auction path. |
| F04 class keys, crafted | **PARTIAL** | Double count fixed, `burn_craft` live. P0-4, P1-2. |
| F05 Great Projects | **NOT FIXED** | Credited but stalls. P0-3, P1-10. |
| F06 sect config, hooks | **PARTIAL + REGRESSION** | Promotion `realm` key and economy config fixed. P0-1, P1-1. `admits_core` is not checked at promotion (`sim-session/actions/sects.rs:109`). |
| F07 beasts | **PARTIAL** | JSON keys fixed. Lifecycle P1-14. Hatch count still 10 (`beasts_colonies.rs:116`). |
| F08 lot creation | **PARTIAL** | Kinds vary. P1-4, P1-5. |
| F09 links, pavilion, trades | **PARTIAL** | Market links, pawn routing, stock and item transfer fixed. P0-5, P1-9, P1-13. |
| F10 build hooks | **NOT FIXED** | `refresh_power` still has no caller and no Đạo Đồ mods. |
| F11 cave abode | **PARTIAL** | Costs read `events_budgets.json`. No ruin placement or array fade. |
| F12 politics, wars | **PARTIAL** | Goal and target region honoured; dues 0.025. P1-6, P1-7. |
| F13 tie ops | **FIXED** | Residual parity gap P1-12. |
| F14 rating IDs | **PARTIAL** | IDs fixed; coverage worse, P1-8. |
| F15 famine cover | **FIXED** (READ) | Object and array regions handled; `ruin_chance` used. |
| F16 config, access | **PARTIAL** | War check added. Silent fallback and unused sections remain. |
| F17 pruning, duels, births | **PARTIAL** | Protected IDs and birth target fixed. World duels still use power ratio, no fight or Elo (`duels.rs:214`). |

**C04 items:** P1-6 goal fixed, losses and failed-attacker rule not. P1-7 pacing improved but scripted. P1-8 and P1-9 not fixed. P1-14 not fixed.

## Suggested order
1. P0-1, P0-3, P0-4, P0-5: small, local, each with one regression test.
2. P0-2 with P1-1, tuned together against v1's money band. Re-run auctions, sect membership and projects afterwards; their current numbers are distorted by the empty treasuries.
3. P1-3 and P1-8, because duels and rankings depend on them.

## Limits
- **Not checked:** C04 P1-28 (marriages), C04 P1-29 (fallen-sect markets), saved-game loading, and v1 run side by side. v1 figures come from its stored 60-year report and source.
- The counterfactual used place density in place of v1's `effective_base_density`, so its totals are approximate.
- Dropped after checking: "unsold house lots are deleted". v1 does the same (`market_auctions_clearing.gd:1598-1606`).
