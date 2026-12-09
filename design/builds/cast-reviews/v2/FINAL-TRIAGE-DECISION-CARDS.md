# Post-Sprint-1 Build-Enabler Triage — Final Studio Decision Cards (`86 / 86`)

> **Compiled By:** 4-Chair `/swarm` Triage Panel (`@poe-sts-vet`, `@lore-cast-advocate`, `@engine-architect`, `@triage-chair`)  
> **Machine-Readable Ledger:** [`final_triage_cards.json`](final_triage_cards.json) (`86 / 86` verified)  
> **Source Funnel:** [`POST-SPRINT1-TRIAGE-FUNNEL.md`](POST-SPRINT1-TRIAGE-FUNNEL.md) & [`triage_candidates.json`](triage_candidates.json) (live post-Sprint-1 `502` reviewed / `1,833` living builds)

---

## Executive Summary

After Round 1 live-code auditing and Round 2 peer debate, the 3 voting chairs reached **unanimous or 0-YES consensus on `81 / 86` candidates**, leaving **only `5` crisp Split Votes** (`A12`, `A14`, `C16`, `D2`, `E2`) for your final call.

### 1. Studio Recommendation Counts (`86` Candidates)

| Recommendation | Count | Share | Batch A | Batch B | Batch C | Batch D | Batch E | Rule |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| **STRONG YES** | **43** | 50.0% | 10 | 9 | 8 | 8 | 8 | Unanimous `3/3 YES` flagship enabler (`5/5` buildcraft or high P0/trap unbrick) |
| **YES** | **21** | 24.4% | 3 | 6 | 6 | 2 | 4 | Unanimous `3/3 YES` solid complementary enabler |
| **MERGE** | **2** | 2.3% | 0 | 1 | 1 | 0 | 0 | Unanimous `3/3 MERGE` (`B5 -> B14`, `C12 -> C11`) |
| **SPLIT VOTE** | **5** | 5.8% | 2 | 0 | 1 | 1 | 1 | Genuine `YES` vs `MERGE/DEFER/CUT` split — **needs your call (`5` total)** |
| **DEFER** | **11** | 12.8% | 1 | 2 | 2 | 3 | 3 | `0 YES` votes, majority `DEFER` — clean Wave 2 / Sprint 3 backlog |
| **CUT** | **4** | 4.7% | 0 | 0 | 4 | 0 | 0 | `0 YES` votes, majority `CUT` (S1 duplicate, degenerate loop, or stat-stick) |
| **TOTAL** | **86** | **100.0%** | **16** | **18** | **22** | **14** | **16** | **`64` Unanimous Keeps (`STRONG YES + YES`) + `2` Merges** |

### 2. Ground-Truth Implementation Layer Breakdown (`@engine-architect` Live Code Audit)

Spot-checking `native/fight_core/src/{types,effect_runner,fight_engine,build_compiler}.hpp` uncovered **11 major layer reclassifications**: **`50 / 86` candidates (`58.1%`) are TRUE `Data-Only JSON` with ZERO C++ edits**—including ALL `16/16` Wards/Reserves (`A1–A16`), ALL `18/18` Active Arts (`B1–B18`), `C3/C6/C8`, and both `E4` (the last 2 live P0 engine gaps!) and `E6` (44 false-clean mods!). Meanwhile, **`C20` is literally Already in Sprint 1** (`fight_engine.hpp:1937–4037`).

| True Implementation Layer | All `86` | `STRONG YES + YES` (`64`) | `MERGE` (`2`) | `SPLIT VOTE` (`5`) | `DEFER / CUT` (`15`) | Key Engine Reality |
|---|---:|---:|---:|---:|---:|---|
| **Data-Only JSON** | **50** | **41** | 1 | 3 | 5 | All `A1–A16` (incl. `A4, A9`), all `B1–B18`, `C3, C6, C8`, `11/14` Batch D, plus **`E4`** & **`E6`**! |
| **Small C++ Hook** | **23** | **15** | 1 | 1 | 6 | Only **`8` distinct primitives** (`~130m` C++ core) unlock all `15` unanimous C++ keeps (`E1` downgraded from Med -> Small!) |
| **Godot UI/HUD** | **10** | **8** | 0 | 0 | 2 | Thin UI renderers on existing `lint_compiled_builds.py` & `Side` telemetry (`E7–E10`, `E12`, `E14–E16`) |
| **Med C++ System** | **2** | **0** | 0 | 1 | 1 | Only `2` items: **`E2`** (Non-Lethal Win Modes, Split Vote, `60m`) & **`D7`** (Seasonal Calendar Upkeep, Deferred, `45m`) |
| **Already in Sprint 1** | **1** | **0** | 0 | 0 | 1 | **`C20`** (`Sound of Silence`) — Held-Rest ward keep + `35%` DR + `+30% MORE/sec` already live in `fight_engine.hpp`! |

### 3. Shared C++ Primitives Leverage Table

Implementing just **`8` small C++ primitives (`130 min` core C++ + GDScript parity)** unlocks **all `15` approved C++ Keystones/Relics/Systems** (plus `C12` merged into `C11`, and optional Split Vote `C16` for zero extra C++ architecture):

| Shared C++ Primitive | Core C++ Effort | Unanimous Keeps Unlocked | Merged / Split / Deferred | Live Engine Hook Point |
|---|---:|---|---|---|
| `compile_counts_and_life_bridge` | 15m | `C4`, `C9`, `C10`, `C17`, `D8` | — | `build_compiler.hpp` (`count_exact`, `active_art_count`, `art_speed_deficit`, forward `out_of_fight` crafting/life stats to `Profile::life`) |
| `stat_and_stack_inherit` | 18m | `C2`, `C13` | Split: `C16`; C19(CUT) | `build_compiler.hpp:3088` (extend `stack_alias`/`unscoped_to_scope` for foe-debuff-as-own-buff & cross-tag/companion stat inheritance) |
| `overcap_and_flood_pool` | 20m | `C11`, `E1` | Merge: `C12`; C15(DEFER) | `effect_runner.hpp:1866` (emit `EV_OVERFLOW` in `V_GAIN_QI`, add `RK_OVERCAP_RES` & `RK_QI_MAX_BONUS_PCT`; NO infinite-duration retention) |
| `multi_stance_policy` | 20m | `E5` | C22(DEFER) | `fight_engine.hpp:187` (upgrade scalar `Side::state_idx` to coexisting 2-slot/bitset + `StateDef.coexists_with`) |
| `incomplete_set_count` | 15m | `C5`, `D5` | — | `build_compiler.hpp:4919` (allow `pieces: 1` fractured shards + expose `counts[incomplete_sets]` & `no_full_set`) |
| `counter_reset_guard` | 12m | `C7` | C1(CUT) | `effect_runner.hpp` (`MK_PROTECT_COUNTER` preventing cross-`[song]` arts from wiping Remnant Score/Nine Shao counters) |
| `damage_stagger` | 20m | `C14` | — | `fight_engine.hpp` (35% hit-damage stagger pool ticking over 4s for Petrified Blood low-life survival) |
| `trigger_can_crit` | 10m | `C21` | — | `fight_engine.hpp:3598` (3-line `MK_TRIGGER_CRIT` exemption allowing passive bells/echoes/reflects to crit) |
| `virtual_cost_credit` | 12m | *(none — optional/deferred)* | E3(DEFER) | `fight_engine.hpp:3288,3348` (`MK_VIRTUAL_COST_CREDIT` crediting pre-waiver HP/Qi cost — **DEFERRED**) |
| `non_lethal_win_mode` | 60m | *(none — optional/deferred)* | Split: `E2` | `fight_engine.hpp:380-396` + GDScript + `assign_build_levels.py` (outlast/disengage/pacifist win modes — **SPLIT VOTE / Med C++**) |

### 4. Binding Balance & Engineering Guardrails (Consensus Across All 3 Chairs)
- **`E1` (`overcap_and_flood_pool`):** Ship ONLY `V_GAIN_QI` overflow emission + `RK_OVERCAP_RES` + `RK_QI_MAX_BONUS_PCT`. **Explicitly STRIP infinite-duration retention** (matches `C19` CUT; prevents reviving pre-Sprint-1 `Verdant Cycle` immortality).
- **`C3` (`Iron Covenant`):** Author zero-crit via `crit: -999`, **NOT** `crit_cap_to: 0` (`fight_engine.hpp:1429` silently ignores `cap_to <= 0`!).
- **`A14` (`Storm-Screen Ward`, if approved):** Explicitly **ban** any bypass of `Glass Meridians`' half-shield downside—never erase a keystone's `Closes`.
- **`D8` (`Crafting/Travel Bridge Relics`):** Strictly gate life-skill scaling to **opt-in unique relic slots** (never a global passive crafting DPS tax).
- **Mandatory Scaling Caps:** Cap overheal conversion on `A2`, 1x/fight clock-freeze on `A7`, max `3` incomplete sets on `C5`, max `10` self-Poison stacks on `C9`, max-Qi bonus cap on `C11`, Blood Ward cap on `C14`, `-40%` speed conversion cap on `C17`, `+25%` chime ward-efficiency cap on `C21`; add real interest recoil to `C6` and `-20%` non-Song damage downside to `C7`.

---

## Batch A — Wards & Reserve Arts (`16` Candidates)

Filling the `494 / 502` zero-ward and `496 / 502` zero-reserve void — **all `16 / 16` verified 100% Data-Only JSON!**

| ID | Name | Enables (Plain English) | Unbricked / Total | True Layer | Votes (PoE/Lore/Eng) | Studio Rec & Note |
|:---:|---|---|---:|:---:|:---:|---|
| **A1** | **Drain Ward — Pear-Blossom Frost Veil (Ice / Cold Ward)** | Ice/Frost Drain Ward turning incoming hits into Chill/Ice stacks & sustain for Ice-sword builds. | **35** / 66 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3; pure Data-Only Drain Ward filling the Ice-sword ward void (3 Heroines, 11 traps). |
| **A2** | **Cast Ward — Simmer-Lid Wood & Alchemy Ward** | Wood/Alchemy Cast Ward triggered on heal/pill/simmer casts for apothecary, herb & furnace builds. | **103** / 188 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 flagship (103 unbricked, 27 traps); Data-Only JSON. Guardrail: cap overheal conversion. |
| **A3** | **Reactive / Counter-Thorns & Overheal-Reflect Ward** | Reactive Thorns/Reflect Ward firing on hit/block/evade or banking overheal wrath for counter kits. | **65** / 106 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 core StS Flame-Barrier / counter ward (65 unbricked, 30 traps); Data-Only JSON. |
| **A4** | **t=0 Cornerstone Anchor Reserve & Earth Formation Ward** | Frame-0 Anchor Reserve + Earth/Formation Ward protecting slow Stele/Array rampers at t=0. | **85** / 155 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5; Engine verified Data-Only (`WM_RESERVED` + `EV_FIGHT_START`, zero C++!). Breaks Thiên Xu clones. |
| **A5** | **Dipper-Metal & Sword-Parry Ward** | [metal, sword] Parry Ward defending Metal/Sword builds without breaking Dipper streaks or sword-only bars. | **60** / 102 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 tag-constraint solver (60 unbricked, 24 traps); Data-Only JSON preserving Metal/Sword streaks. |
| **A6** | **Spirit-Parasol Canopy & Water/Mirror-Tide Ward** | Water/Rain/Mirror Canopy Ward rewarding deliberate shield breaks with Tide/mist reflection charges. | **39** / 73 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 break-payoff Canopy Ward rescuing Heroine `tham_tich_vu` + 39 builds; Data-Only JSON. |
| **A7** | **Glacier-Lock & Frozen-Tide Reserve Art** | Ice/Water threshold Reserve Art firing at low HP/chill milestones to blunt burst spikes. | **38** / 70 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 threshold Ice/Water Reserve (38 unbricked); Data-Only. Guardrail: 1x/fight clock-freeze cap. |
| **A8** | **Hundred-Bell Eaves & Soul-Cadence Reserve Art** | [metal/soul, bell, song] Reserve Art tolling automatically at HP/stack milestones for musicians. | **29** / 53 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 Bell/Zither Reserve rescuing 3 Heroines & 29 musical builds; Data-Only JSON. |
| **A9** | **Rest-as-Charge Silence Ward & Musical Cadence Ward** | Musical/Soul Silence Ward that stays active through voluntary Held Rest to guard quiet casters. | **15** / 25 | `Data-Only JSON` | `YES / YES / YES` | **YES** — Unanimous 3/3 after R2; Engine verified Data-Only (`held_rest` never disables `xwards`), distinct from A8 reserve. |
| **A10** | **Furnace Ash-Veil & Quench-Steam Fire Ward** | Fire/Ash/Steam Ward converting self-Burn recoil and quench-steam vents into active shields. | **35** / 65 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 self-Burn recoil-to-shield ward (35 unbricked, 5 Heroines); Data-Only JSON. |
| **A11** | **Blood-Ward & 1-HP Death-Refusal / Last-Breath Reserve** | Blood Ward (overleech-to-shield) + 1x/fight 1-HP Last-Breath Reserve for low-life Blood builds. | **13** / 22 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 low-life pillar (`EV_DOWN + V_REFUSE_DOWN` already live like Nine Wicks); Data-Only JSON. |
| **A12** | **Oath-Covenant & Radiant Sun-Stele Sanctuary Ward** | Light/Seal Cast Ward protecting Oath/Law & Radiant Sun-Stele builds with Exposed synergy. | **18** / 27 | `Data-Only JSON` | `MERGE(A4) / YES / YES` | **SPLIT VOTE** — 2 YES (Lore/Eng: Data-Only Light/Law sect identity) vs 1 MERGE into A4 (PoE: avoid 15th stat-ward bloat). |
| **A13** | **Grave-Veil & Dark Omen-Curse Ward** | Dark/Grave-Veil Ward that hexes attackers or detonates Curse/Omen stacks when broken. | **13** / 20 | `Data-Only JSON` | `YES / YES / YES` | **YES** — Unanimous 3/3 after R2; Data-Only break-to-Curse detonation ward pairing cleanly with B3's 40 Curse builds. |
| **A14** | **Storm-Screen & Lightning-Arc Thunder Ward** | Thunder/Storm Ward discharging Thunder stacks on hit for Thính Vũ Lâu lightning kits. | **9** / 14 | `Data-Only JSON` | `CUT / YES / YES` | **SPLIT VOTE** — 2 YES (Lore/Eng: Data-Only Thính Vũ Thunder identity) vs 1 CUT (PoE: 9 builds, muddled). Guardrail if YES: NO Glass Meridians bypass. |
| **A15** | **White-Sail Veil & Wind Escape-Tempo Reserve** | Wind/Mobility Ward & Disengage Reserve converting evades into shield recovery and tempo. | **29** / 45 | `Data-Only JSON` | `YES / YES / YES` | **YES** — Unanimous 3/3 evasion/mobility Reserve for Wind dodgers & Lạc Hà boatmen (29 unbricked); Data-Only JSON. |
| **A16** | **Qi-Reservoir, Coin-Vault & Companion-Link Reserve Arts** | Emergency Qi-bank, Coin-vault & Beast-link Reserve trio for OOM/merchant/tamer edge cases. | **29** / 46 | `Data-Only JSON` | `DEFER / DEFER / DEFER` | **DEFER** — Unanimous 3/3 DEFER: Data-Only grab-bag of 3 unrelated fixes; flagships already rescued by D1/D3/B18/C6. |

### Split Votes Needing Your Call — Batch A
- **`A12` (Oath-Covenant & Radiant Sun-Stele Sanctuary Ward)** [`Data-Only JSON`, `15m`, `18/27`]: 2 YES (Lore/Eng: Data-Only Light/Law sect identity) vs 1 MERGE into A4 (PoE: avoid 15th stat-ward bloat).
- **`A14` (Storm-Screen & Lightning-Arc Thunder Ward)** [`Data-Only JSON`, `15m`, `9/14`]: 2 YES (Lore/Eng: Data-Only Thính Vũ Thunder identity) vs 1 CUT (PoE: 9 builds, muddled). Guardrail if YES: NO Glass Meridians bypass.

---

## Batch B — Active Arts, Weapon Loops & Missing Tag Kits (`18` Candidates)

Unbricking live post-Sprint-1 `LINT-B03/B04/B05/B07/B17/B19/B21/B22/B25` failures — **all `18 / 18` verified 100% Data-Only JSON, ZERO Split Votes!**

| ID | Name | Enables (Plain English) | Unbricked / Total | True Layer | Votes (PoE/Lore/Eng) | Studio Rec & Note |
|:---:|---|---|---:|:---:|:---:|---|
| **B1** | **Rain-Veil Sword Cut (Non-loi Thunder/Rain Active Art)** | Non-Lôi [metal, sword, rain] active cut unbricking root-locked Thính Vũ Lâu builds (LINT-B07). | **14** / 15 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Data-Only P0 unbricker (13 live LINT-B07 root-locked Thính Vũ Lâu traps). |
| **B2** | **Elemental & Artisan Needle Suite (Fire / Rime-Pin / Herb-Pulse / Đào Sa)** | Fire/Ice/Wood/Earth [needle] active arts waking up dead 0-needle LINT-B04 artisan sets. | **20** / 34 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 Data-Only elemental needle suite curing 0-needle LINT-B04 loops & 3 Heroines. |
| **B3** | **Grave-Lining, Darkness-Starter & Mind-Blanking Curse Arts** | Active [soul/dark, curse] arts activating dead Grave Drum echoes & 0-curse LINT-B19 trees. | **41** / 67 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Data-Only Curse unbricker (41 builds) waking dead Grave Drum & LINT-B19 trees. |
| **B4** | **Vermilion Brushstroke (c_art > 0 Brush / Ink Active Art)** | Damaging [wood/ink, brush] active art giving painters & Reed-Brush scribes a real win condition. | **19** / 32 | `Data-Only JSON` | `YES / YES / YES` | **YES** — Unanimous 3/3 Data-Only damaging brush art rescuing all 5 cloud-in-the-pool painters & 2 Heroines. |
| **B5** | **Aloud-Verse Chime (1.8s Fast Soul Cantrip)** | Fast 1.8s [soul, song] cantrip fixing van_nhan_huong's LINT-B21 6.25s > 6.0s clock break. | **1** / 3 | `Data-Only JSON` | `MERGE(B14) / MERGE(B14) / MERGE(B14)` | **MERGE INTO B14** — Unanimous 3/3 MERGE -> B14: fold `van_nhan_huong`'s 1.8s `[soul, song]` cantrip into B14's fast-CD pack. |
| **B6** | **Cavalry Lance Charge & True Spear / Pole Arts** | Kinetic [spear/pole, physical] momentum arts pairing with Sprint 1's new thuong spear base. | **23** / 32 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 Data-Only kinetic spear/pole arts pairing with Sprint 1's `thuong` base (23 builds, 3 Heroines). |
| **B7** | **Hunter's Volley & Pure Archery Bow Suite** | Nocked-arrow & volley [bow, physical] arts deepening Sprint 1's cung archery loop. | **10** / 25 | `Data-Only JSON` | `YES / YES / YES` | **YES** — Unanimous 3/3 Data-Only archery volley arts completing Sprint 1's `cung` base (10 builds, Heroine `trieu_xich_ha`). |
| **B8** | **Staff-Flow & Artisan Con-Stick Arts** | Active [staff] arts pairing with Sprint 1's con base for courier & bamboo-staff fighters. | **4** / 7 | `Data-Only JSON` | `DEFER / DEFER / DEFER` | **DEFER** — Unanimous 3/3 DEFER: Data-Only staff flavor with 0 live traps / 0 P0s; clean Wave 2 weapon expansion. |
| **B9** | **Blood-Ink Writ (`blood-ink-canon`) & Ember-Quench Blood Sabre Arts** | Missing blood-ink-writ (LINT-B04) + HP-cost Blood Sabre active spenders. | **7** / 15 | `Data-Only JSON` | `YES / YES / YES` | **YES** — Unanimous 3/3 Data-Only; ships missing set-required `blood-ink-writ` (LINT-B04) + Blood Sabre spenders. |
| **B10** | **Evening-Market Fan, Non-Resetting Song & Zither/Bell Active Arts** | Active [fan] arts (0-fan LINT-B04 fix) + non-resetting [song]/zither/bell arts (LINT-B17). | **28** / 52 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Data-Only dual unbricker (28 builds, 12 traps, 3 Heroines) fixing 0-fan B04 & song B17. |
| **B11** | **Quench-Steam Valve, Venom-Detonator & Furnace Self-Burn Finishers** | Fire/Water quench-steam, poison-burst & self-Burn fist status-detonator finishers. | **32** / 62 | `Data-Only JSON` | `DEFER / DEFER / DEFER` | **DEFER** — Unanimous 3/3 DEFER: only 2 raw pitches; A2/A10/D14 already elevate smiths & alchemists in Sprint 2. |
| **B12** | **Repeatable Granary Refill & Lower-Layer Payoff Unlocks (Catch / Burning Thread)** | Repeatable Opened Granary refill (LINT-B22) + lower-layer Catch/Burning Thread unlocks (LINT-B25). | **9** / 14 | `Data-Only JSON` | `YES / YES / YES` | **YES** — Unanimous 3/3 Data-Only; fixes 1-use Opened Granary exhaustion (B22) & unreachable Catch/Thread layers (B25). |
| **B13** | **Second T0 Starters & Stub-Rescue Active Arts (0-Offense / 1-Art / 0-Art Main)** | T0 damaging starter arts rescuing 0-offense/1-art traps & lang_hong_tieu's 0-art main canon (LINT-B05/B22). | **27** / 34 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Data-Only highest trap-rescue density (20 traps incl. Heroine `lang_hong_tieu` 0-art main canon). |
| **B14** | **Quick Flaw-Strike & Fast-CD Debuff-Bridge Arts (LINT-B21 CD > Decay Fixers)** | Fast-CD (<=2.5s) debuff-bridge cantrips curing impossible LINT-B21 CD > decay timers. | **7** / 9 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 Data-Only fast-CD (<=2.5s) debuff bridges curing LINT-B21 clocks; absorbs B5 cleanly. |
| **B15** | **Oath-Seal, Frost-Tomb Seal, Radiant Sun-Stele & Plumb-Line Formation Arts** | Active [seal, formation, light/earth/ice] arts fixing 0-seal & 0-Exposed LINT-B03/B04 kits. | **25** / 36 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Data-Only [seal/formation] unbricker (25 builds, 14 traps) waking dead Exposed/Seal kits. |
| **B16** | **Ferry-Anchor, Cold-Geese / Breath-Held Sword, White-Sail & Mist-Axe Lạc Hà Arts** | Lạc Hà dual-tag active kit (Ferry-Anchor, Cold-Geese/Breath-Held Swords, White-Sail) fixing LINT-B04. | **30** / 41 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 Data-Only Lạc Hà dual-tag kit unbricking 30 builds & 12 traps (Ferry-Anchor, Cold-Geese, White-Sail). |
| **B17** | **Tidal Surge Mana-Spender, Meltwater Ice-Sword & Canal-Skiff Omen Detonator** | Heavy %max-Qi Water spender, Meltwater Ice-Sword & Canal-Skiff Omen detonator. | **9** / 19 | `Data-Only JSON` | `YES / YES / YES` | **YES** — Unanimous 3/3 Data-Only Water %max-Qi spender + Meltwater Sword + Omen detonator; essential C11/E1 payoff. |
| **B18** | **Abacus Barrage, Night-Market Hireling, Vault-Shears & Beast Pack-Fang Arts** | Merchant/Vault active arts (Abacus Barrage, Hireling, Vault-Shears) + Beast Pack-Fang arts. | **8** / 12 | `Data-Only JSON` | `YES / YES / YES` | **YES** — Unanimous 3/3 Data-Only rescuing 8/8 traps (2 Heroines, merchants, vault-shears & beast pack-fang). |

### Split Votes Needing Your Call — Batch B
- *None in Batch B — 100% 3-Chair alignment (`15` Unanimous Keeps, `1` Merge, `2` Defer, `0` Cut).*

---

## Batch C — Build-Around Keystones (`Upside + Closes`) (`22` Candidates)

PoE/StS-grade build-around Keystones — `3` Data-Only, `11` Small C++ on shared hooks, `1` Merge (`C12 -> C11`), `4` Cut (incl. `C20` Already in Sprint 1).

| ID | Name | Enables (Plain English) | Unbricked / Total | True Layer | Votes (PoE/Lore/Eng) | Studio Rec & Note |
|:---:|---|---|---:|:---:|:---:|---|
| **C1** | **[B1] Balanced Scales / Unbroken Counter** | Keystone stopping non-Metal arts from resetting Dipper counters + per-cycle scaling (S1 0.2 overlap). | **6** / 14 | `Small C++ Hook` | `CUT / CUT / DEFER` | **CUT** — 0 YES (CUT/CUT/DEFER): S1 0.2 fixed rolled pokes, fake downside, A5/B15 tags + C7 cover remaining cases. |
| **C2** | **[B2] Petrified Heartwood / Generating-Cycle Bridge** | Five-Element Generating-Cycle keystone (Wood feeds Fire; 50% foe debuffs count as own buffs; -15% dur). | **10** / 13 | `Small C++ Hook` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 PoE/Xianxia centerpiece (Ngũ Hành Generating Cycle); shares `stat_and_stack_inherit` (18m). Guard against recursion. |
| **C3** | **[B3] Iron Covenant / Zero-Crit Verdict** | Zero-Crit Law keystone (0% crit for +22% MORE Force/Earth/Seal + No-Crit Pact; fixes LINT-B02). | **8** / 15 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Data-Only Resolute Technique (cures B02). Engine gotcha: use `crit: -999`, NEVER `crit_cap_to: 0`! |
| **C4** | **[B4] One Sword Only (Non-Stripping Single-Blade Keystone)** | Single-Blade keystone rewarding 1 sword without stripping stances (fixes 6 P0 LINT-B01 traps). | **8** / 10 | `Small C++ Hook` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Lone-Blade keystone rescuing 6 P0 LINT-B01 traps without stripping stances; shares `compile_counts_and_life_bridge`. |
| **C5** | **[B5] Keeper of the Shard (Incomplete-Set Keystone)** | Incomplete-Set keystone rewarding mismatched 1pc/2pc shards while disabling full 3/3 bonuses. | **9** / 19 | `Small C++ Hook` | `YES / YES / YES` | **YES** — Unanimous 3/3 after R2; pairs with D5 on one 15m `incomplete_set_count` hook. Guardrail: cap at 3 incomplete sets. |
| **C6** | **[B6] Ledger of Coin, Debt & Short-Selling** | Bidirectional Debt & Short-Selling merchant keystone turning foe actions/cleanses into ledger payoffs. | **10** / 21 | `Data-Only JSON` | `YES / YES / YES` | **YES** — Unanimous 3/3; Engine verified Data-Only (all Debt/Credit/Burn-Qi verbs live!). Guardrail: add real interest recoil downside. |
| **C7** | **[B7] Unbroken Cadence (Non-Resetting Musical Sequence Keystone)** | Musical Sequence keystone stopping cross-Song arts from wiping Remnant Score/Nine Shao (LINT-B17). | **7** / 10 | `Small C++ Hook` | `YES / YES / YES` | **YES** — Unanimous 3/3 musical Dao curing 5 P0 LINT-B17 wipes; `counter_reset_guard` (12m). Guardrail: -20% non-Song dmg downside. |
| **C8** | **[B8] Never Drawn Blood / Empty Mountain Stillness** | Pacifist restraint keystone (-40% opening dmg/no opening crits for 6s -> heavy ward & reflect payoff). | **7** / 10 | `Data-Only JSON` | `YES / YES / YES` | **YES** — Unanimous 3/3; Engine verified Data-Only (`RK_TIME <= 6`, `V_RETURN_DAMAGE` live!). Bridges pacifist fantasy in Sprint 2. |
| **C9** | **[B9] Mithridatic Vessel / Living Apothecary** | Self-Poison apothecary keystone (cap 50% Poison res, gain MORE dmg from self-Poison + herb/pill bridge). | **5** / 18 | `Small C++ Hook` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 PoE Golden Rule self-poison build-around; shares `compile_counts_and_life_bridge`. Guardrail: cap counted Poison at 10. |
| **C10** | **[B10] Endless Road, Steady Pace (Thin-Deck <=4 Arts Keystone)** | Thin-Deck (<=4 arts) ascetic keystone boosting heavy finishers & Thorns basic attacks. | **4** / 11 | `Small C++ Hook` | `YES / YES / YES` | **YES** — Unanimous 3/3 StS thin-deck (<=4 arts) keystone; shares `compile_counts_and_life_bridge`. Supports Heroine `tham_chieu_anh`. |
| **C11** | **[B11] Steeped to Saturation (Water Archmage Keystone)** | Water Archmage keystone doubling Water Qi costs to scale spell power off max Qi (+ C12 overflow). | **5** / 11 | `Small C++ Hook` | `YES / YES / YES` | **YES** — Unanimous 3/3 Water Archmage keystone on `overcap_and_flood_pool`; absorbs C12. Guardrail: cap max-Qi bonus. |
| **C12** | **[B12] Arcane Flood / Overflow Reservoir** | Overflow Reservoir keystone banking excess Qi regen/gain into ward & damage spikes. | **3** / 8 | `Small C++ Hook` | `MERGE(C11) / MERGE(C11) / MERGE(C11)` | **MERGE INTO C11** — Unanimous 3/3 MERGE -> C11: identical 3 Water builds & `overcap_and_flood_pool` hook; unify into one Water Archmage. |
| **C13** | **[B13] Spiritual Aid of the Hundred Birds / Frozen Pack** | Spiritual Aid tamer keystone sharing companion power onto player Cold/Fan arts (-15% personal HP). | **5** / 10 | `Small C++ Hook` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 PoE Spiritual Aid hybrid-tamer keystone pairing with D3 beasts; shares `stat_and_stack_inherit`. |
| **C14** | **[B14] Blood-Debt Petrification / Asura's Blood-Price** | Petrified Blood keystone staggering 35% of hit damage over 4s & converting overleech to Blood Ward. | **5** / 10 | `Small C++ Hook` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 PoE Petrified Blood low-life keystone (`damage_stagger`, 20m). Guardrail: cap Blood Ward. |
| **C15** | **[B15] Mokou's Furnace / Tempered in One's Own Fire** | Self-Burn tank keystone (-50% self-Burn, Fire leech/pen, overcap Fire-res transfer; S1 0.3 overlap). | **5** / 10 | `Small C++ Hook` | `CUT / DEFER / DEFER` | **DEFER** — 0 YES (CUT/DEFER/DEFER): S1 0.3 overlap + 4 stacked upsides risk Chieftain tank outlier; A10/C2 carry Furnace now. |
| **C16** | **[B16] Untaught Root Surge (Variant-Root Phys-as-Extra Keystone)** | Untaught Variant-Root keystone adding +30% Phys-as-Extra when your highest Variant Root has 0 arts. | **4** / 8 | `Small C++ Hook` | `DEFER / YES / YES` | **SPLIT VOTE** — 2 YES (Lore/Eng: prodigy trope for 2 Heroines, piggybacks on `stat_and_stack_inherit`) vs 1 DEFER (PoE: free +30% stat-stick for 1 P0). |
| **C17** | **[B17] Gravity of the Mountain (Slow-Speed-to-More-Damage Keystone)** | Slow-to-Power keystone converting negative art-speed penalties into MORE heavy-hit damage (100% speed cap). | **7** / 16 | `Small C++ Hook` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 stat-inversion keystone; Engine flagged Small C++ (`compile_counts_and_life_bridge`). Guardrail: cap at -40% speed. |
| **C18** | **[B18] Dual-Resource Harmonic (Linh Lực <-> Thần Thức Alternation)** | Dual-resource keystone granting +15% haste & 8% refund when alternating Qi and Divine-Sense arts. | **2** / 7 | `Small C++ Hook` | `CUT / CUT / DEFER` | **CUT** — 0 YES (CUT/CUT/DEFER): win-more stat-stick (+15% haste/8% refund) needing a bespoke `POOL_THAN_THUC` hook for 2 builds. |
| **C19** | **[B19] Cold-Kept Vitality (Ice-Frozen HoT/Seed Keystone)** | Cryo-vitality keystone freezing HoT/Seed decay timers while Chilled + Ice-to-Wood debuff scaling. | **4** / 8 | `Small C++ Hook` | `CUT / CUT / CUT` | **CUT** — Unanimous 3/3 CUT: freezing HoT/Seed decay risks reviving pre-S1 `Verdant Cycle` infinite sustain; banned under E1 guardrail. |
| **C20** | **[B20] Sound of Silence (Held-Rest Nuke Keystone)** | Held-Rest silence-nuke keystone (ward keep + 40% DR + 40% MORE/sec — already shipped in S1 0.3). | **7** / 10 | `Already in Sprint 1` | `CUT / CUT / CUT` | **CUT** — Unanimous 3/3 CUT: **Already in Sprint 1!** `fight_engine.hpp:1937-4037` already ships Held-Rest ward keep + 35% DR + 30% MORE/sec. |
| **C21** | **[MINED-KS1] Unstruck Bronze, Unending Ring (Passive/Triggered Bell & Proc Crit Keystone)** | Triggered-Proc Crit keystone letting passive bells/echoes/reflects crit (-20% active-cast damage). | **8** / 15 | `Small C++ Hook` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 triggered-proc crit keystone (`trigger_can_crit`: 3 lines at `fight_engine.hpp:3598`). Guardrail: cap chime ward at +25%. |
| **C22** | **[MINED-KS2] Array Sovereign / Twin-Stance Harmony (Formation & Coexisting-Stance Keystone)** | Dual-Stance keystone letting arbitrary non-coexisting stances stack at -15% speed (overlaps E5). | **64** / 105 | `Small C++ Hook` | `CUT / DEFER / DEFER` | **DEFER** — 0 YES (CUT/DEFER/DEFER): overlaps E5's clean `multi_stance_policy` and invites abusive dual-stance stacking with C17. |

### Split Votes Needing Your Call — Batch C
- **`C16` ([B16] Untaught Root Surge (Variant-Root Phys-as-Extra Keystone))** [`Small C++ Hook`, `15m`, `4/8`]: 2 YES (Lore/Eng: prodigy trope for 2 Heroines, piggybacks on `stat_and_stack_inherit`) vs 1 DEFER (PoE: free +30% stat-stick for 1 P0).

---

## Batch D — Heroine Signature Relics, Spirit Beasts, Blank Relics & De-Cloning Sets (`14` Candidates)

Rescuing generic-geared Heroines, `10` missing Spirit Beasts (`LINT-B08`), `27` blank named relics + `7790` (`LINT-B13`), Artisan bases & Sect De-Cloning.

| ID | Name | Enables (Plain English) | Unbricked / Total | True Layer | Votes (PoE/Lore/Eng) | Studio Rec & Note |
|:---:|---|---|---:|:---:|:---:|---|
| **D1** | **Heroine Signature Relic Wave 1 (8 Priority Broken/Trap Heroines)** | Signature named relics for the 8 highest-priority trapped/broken Heroines (Wave 1). | **8** / 8 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Data-Only Wave 1 signature relics rescuing the 8 priority trapped/broken Heroines. |
| **D2** | **Heroine Signature Relic Wave 2 (14 Remaining Generic-Geared Heroines)** | Signature named relics for the remaining 14 generic-geared Heroines (completing 22/22). | **8** / 14 | `Data-Only JSON` | `DEFER / YES / YES` | **SPLIT VOTE** — 2 YES (Lore/Eng: Data-Only, complete all 22/22 Heroines now) vs 1 DEFER (PoE: pull 2 traps into D1/D3, hold 12 healthy for Wave 2). |
| **D3** | **The 10 Missing Bonded Spirit Beasts (+ Live LINT-B08 Tamer Unbrickers)** | Author the 10 missing bonded Spirit Beasts, unbricking every live LINT-B08 tamer. | **18** / 29 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Data-Only authoring of all 10 missing bonded Spirit Beasts, curing every live LINT-B08 tamer. |
| **D4** | **27 Standalone Effectless Named Relics + Empty Notable 7790 (Live LINT-B13)** | Add real 1-line effects to all 27 blank named relics + empty Dao Do notable 7790 (LINT-B13). | **28** / 29 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Data-Only fix giving all 27 blank named relics + empty notable 7790 real effects (28 LINT-B13 builds). |
| **D5** | **Fractured-Regalia & Split-Authority Partial-Set Shards (SYS-A11)** | 1pc/2pc fractured-heirloom bonuses rewarding lore-broken regalia without forcing 3/3 completion. | **7** / 8 | `Small C++ Hook` | `YES / YES / YES` | **YES** — Unanimous 3/3 after R2; 1pc fractured-heirloom hooks share C5's 15m `incomplete_set_count` hook (or Data-Only solo lines). |
| **D6** | **Hidden-Set Discovery & Secret-Lining Sets (SYS-A11)** | Undercover Hidden-Set & secret-lining 2pc sets for covert/espionage builds. | **5** / 5 | `Data-Only JSON` | `DEFER / DEFER / DEFER` | **DEFER** — Unanimous 3/3 DEFER: Engine verified Data-Only 2pc sets, but narrow 5-build covert scope waits behind D1-D4. |
| **D7** | **Seasonal Relic Maintenance & Reweaving Sets (SYS-A11)** | Out-of-fight seasonal calendar gear maintenance & reweaving upkeep sets. | **4** / 10 | `Med C++ System` | `CUT / DEFER / DEFER` | **DEFER** — 0 YES (CUT/DEFER/DEFER): Engine verified Med C++ System (out-of-fight seasonal calendar loop) for 1 trap; upkeep chore. |
| **D8** | **Crafting, Alchemy & Travel-to-Combat Bridge Relics (SYS-A12)** | Opt-in unique relics bridging refining, alchemy, herb-growth & travel mastery into combat riders. | **10** / 39 | `Small C++ Hook` | `YES / YES / YES` | **YES** — Unanimous 3/3 after R2; piggybacks free on `compile_counts_and_life_bridge`. Guardrail: strict opt-in unique-slot gating. |
| **D9** | **Humble Artisan, Clerk & Con-Artist Weapon Bases** | Native Artisan weapon bases (Abacus, Brush, Fan, Bell, Hammer, Shears, Ferry Pole) replacing generic axes. | **46** / 85 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Data-Only Artisan weapon bases (46 unbricked, 17 traps) ending jarring axes on clerks/painters/con-artists. |
| **D10** | **Thiên Xu Tông De-Cloning & Nguyên Anh Elder Sets (la_trung_tin + LINT-B15)** | Nguyên Anh Elder la_trung_tin signature regalia + Thiên Xu Tông de-cloning sets. | **29** / 52 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 Data-Only giving sole generic Nguyên Anh Elder `la_trung_tin` his set & de-cloning Thiên Xu (29 builds). |
| **D11** | **Lạc Hà Tông & Thính Vũ Lâu De-Cloning Signature Sets** | Lạc Hà Tông & Thính Vũ Lâu signature sets fixing broken triggers and breaking clone templates. | **43** / 75 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 Data-Only de-cloning Lạc Hà & Thính Vũ Lâu sets across 43 unbricked builds & 4 Heroines. |
| **D12** | **Phượng Minh, Minh Loan & Musical Lineage Signature Sets** | Phượng Minh, Minh Loan & Musical Lineage signature sets curing Remnant Score self-resets. | **33** / 64 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 Data-Only musical lineage sets curing Remnant Score self-resets across 33 builds & 4 Heroines. |
| **D13** | **Ice, Wood-Cycle, Red-Sun & Blood/Tomb Sect De-Cloning Sets** | Wave 2 cosmetic/sect de-cloning sets for Ice, Wood-Cycle, Red-Sun & Blood/Tomb clusters. | **97** / 155 | `Data-Only JSON` | `DEFER / DEFER / DEFER` | **DEFER** — Unanimous 3/3 DEFER: Data-Only Wave 2 cosmetic/sect de-cloning behind D10-D12 (traps `phan_co_dang`/`trieu_huyet_y` covered by B9/B15/D4). |
| **D14** | **Bespoke Combat Pills, Poultices & Pill-Rider Relics (Belt Expansion)** | Authored Combat Pills, venom vials & pill-rider relics paying off Sprint 1's Combat Pill Belt. | **21** / 48 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 Data-Only authored combat pills & gourds paying off Sprint 1's Pill Belt (0.6) across 21 builds. |

### Split Votes Needing Your Call — Batch D
- **`D2` (Heroine Signature Relic Wave 2 (14 Remaining Generic-Geared Heroines))** [`Data-Only JSON`, `45m`, `8/14`]: 2 YES (Lore/Eng: Data-Only, complete all 22/22 Heroines now) vs 1 DEFER (PoE: pull 2 traps into D1/D3, hold 12 healthy for Wave 2).

---

## Batch E — Remaining Engine Primitives & Tier 4 In-Game Godot UI/HUD Upgrades (`16` Candidates)

Killing the last `2` live P0s (`E4`, Data-Only!), `32` live P1 stance clashes (`E5`), `44` false-clean mods (`E6`, Data-Only!), and `8` high-impact Godot UI/HUD upgrades.

| ID | Name | Enables (Plain English) | Unbricked / Total | True Layer | Votes (PoE/Lore/Eng) | Studio Rec & Note |
|:---:|---|---|---:|:---:|:---:|---|
| **E1** | **[SYS-A04] Overcap, Infinite-Duration, Overleech & Mana-Overflow / Archmage Hooks** | Qi-gain overflow emission, overcap resist read & max-Qi bonus read backing C11/C14/A11 (no inf-dur). | **17** / 35 | `Small C++ Hook` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3; Engine downgraded Med -> Small C++ (20m `overcap_and_flood_pool`). **Guardrail: STRIP infinite-duration retention!** |
| **E2** | **[SYS-A09] Non-Lethal / Disengage / Outlast / Con-Artist Win Modes & Pacifist Scoring** | Non-lethal, disengage, outlast & con-artist win modes + pacifist Elo scoring in combat sim. | **23** / 31 | `Med C++ System` | `DEFER / YES / DEFER` | **SPLIT VOTE** — 1 YES (Lore: iconic Jianghu pacifist/con-artist/outlast wins, 23 builds) vs 2 DEFER (PoE/Eng: 60m Med C++ + Elo changes + stall-meta risk; C8 bridges S2). |
| **E3** | **[SYS-A10] Virtual Cost Credit (Free-Pay Synergy Hook)** | Virtual HP/Qi cost credit so cost-waiver relics don't break pay-life/pay-Qi triggers. | **3** / 4 | `Small C++ Hook` | `DEFER / DEFER / DEFER` | **DEFER** — Unanimous 3/3 DEFER after R2: clean 12m hook, but only 3 Blood builds already rescued by A11/B9/C14. |
| **E4** | **bind-the-flame Wall-Mode vs. Fuse-Mode Toggle (Last 2 Live P0 ENGINE_SYSTEM_GAPs!)** | bind-the-flame Wall vs Fuse mode branching — eliminates the final 2 live P0 engine gaps (LINT-B24). | **2** / 5 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5; Engine verified **Data-Only JSON** (10m)! Kills the final 2 live P0 engine gaps (`on_thu_dang`, Heroine `yen_thinh_dang`). |
| **E5** | **Legal Multi-Stance Coexistence & Stance-Slot Policy Engine (32 Live P1 LINT-B12 Builds)** | 2-slot/bitset multi-stance coexistence engine resolving 32 live P1 LINT-B12 stance-clash builds. | **40** / 42 | `Small C++ Hook` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 `multi_stance_policy` (20m Small C++), resolving 32 live P1 LINT-B12 multi-stance friction builds (46 living). |
| **E6** | **False-Clean Scoped-Mod & Residual Engine-Gap Cleanup (41 LINT-B23 + 10 P1 B03 + 1 B25)** | Data/build cleanup fixing 44 false-clean scoped mods & residual LINT-B23/B03/B25 gaps. | **44** / 48 | `Data-Only JSON` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3; Engine verified **Data-Only JSON** (15m) fixing 44 false-clean scoped mods & residual B23/B03/B25 gaps. |
| **E7** | **[UI #1] Pre-Flight Red/Amber Keystone Override Strikethroughs & only_tag Card Slashes** | Pre-Flight UI: Red/Amber Keystone override strikethroughs & only_tag stripped-card slashes. | **8** / 9 | `Godot UI/HUD` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 thin Pre-Flight UI consumer rendering Keystone override strikethroughs & `only_tag` card slashes. |
| **E8** | **[UI #2] Pre-Flight Red Variant-Root Padlocks & 0-Damage Bar Banners** | Pre-Flight UI: Red Variant-Root padlocks (Requires Lôi >= 40) & 0-damage bar alert banners. | **7** / 7 | `Godot UI/HUD` | `YES / YES / YES` | **YES** — Unanimous 3/3 after R2; thin Pre-Flight UI rendering Variant-Root padlocks & 0-damage banners (ships in same pass as E7). |
| **E9** | **[UI #3] Pre-Flight Live 'Matches X Arts' & Phantom-Tree Pills** | Pre-Flight UI: Live green/red "Matches X Arts" & phantom-tree pills across 192+ builds. | **14** / 16 | `Godot UI/HUD` | `YES / YES / YES` | **STRONG YES** — Unanimous 3/3 highest-leverage buildcraft teacher UI: live green/red "Matches X Arts" & phantom-tree pills (192+ builds). |
| **E10** | **[UI #4] Pre-Flight Self-Interference, Charge-Poacher, Clock Chips & 'Coexists' Badge** | Pre-Flight UI: Self-interference clock chips & green "Coexists" dual-stance badges (pairs with E5). | **13** / 18 | `Godot UI/HUD` | `YES / YES / YES` | **YES** — Unanimous 3/3 after R2; zero-authoring Pre-Flight renderer for E5's green `Coexists` badge & conflict clock chips. |
| **E11** | **[UI #5] One-Glance 3-Line 'Battle Readout' Sheet Header** | Pre-Flight UI: Hand-authored 3-line "Battle Readout" tactical header across all 502 sheets. | **2** / 2 | `Godot UI/HUD` | `DEFER / DEFER / DEFER` | **DEFER** — Unanimous 3/3 DEFER after R2: authoring 502 bespoke 3-line blurbs is clean Wave 2 polish behind automated badges (E7-E10). |
| **E12** | **[UI #6] Live Combat HUD — Calibrated HP/Qi Threshold Notches & Shattering 1-HP Pips** | Combat HUD: Calibrated HP/Qi threshold notches & shattering 1-HP death-refusal pips. | **5** / 12 | `Godot UI/HUD` | `YES / YES / YES` | **YES** — Unanimous 3/3 zero-clutter Combat HUD HP/Qi threshold notches & shattering 1-HP death-refusal pips (pairs with A11). |
| **E13** | **[UI #7] Live Combat HUD — Dedicated Encounter Clock Widget (Dusk / Hours / Grain Rain)** | Combat HUD: Multi-ring Dusk Bell / 12 Celestial Hours / Grain Rain encounter clock widget. | **4** / 10 | `Godot UI/HUD` | `DEFER / DEFER / DEFER` | **DEFER** — Unanimous 3/3 DEFER after R2: heaviest custom HUD dial (45m) for 4 unbricked builds; clean Wave 2 HUD polish. |
| **E14** | **[UI #8] Live Combat HUD — Max-6-Slot Resource Pips, Constellation Counters & Empower Reticles** | Combat HUD: Max-6-slot resource pips, 7-star Dipper constellation & queued Empower reticles. | **14** / 31 | `Godot UI/HUD` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Combat HUD resource pips, 7-star Dipper constellation & Empower reticles across 110+ builds. |
| **E15** | **[UI #9] Live Combat HUD — Composed Stillness Halo, Stance Banner & Mode/Silence Pill** | Combat HUD: Jade Composed Stillness halo (147 builds), Stance banner & Wall/Fuse/Silence pills. | **7** / 7 | `Godot UI/HUD` | `YES / YES / YES` | **YES** — Unanimous 3/3 Combat HUD Composed Stillness halo (147 builds / 29.3% of cast), Stance banner & Wall/Fuse/Silence pills. |
| **E16** | **[UI #10] Live Combat HUD — Dual-Track HP/Soul Bar (Parity Notches) & Ward-Intent Icons** | Combat HUD: Parallel HP/Soul parity bars (60+ builds) & Ward-Intent icons (Canopy/Vessel/Mirror). | **7** / 10 | `Godot UI/HUD` | `YES / YES / YES` | **STRONG YES** — Unanimous 5/5 Combat HUD parallel HP/Soul parity tracks (60+ Soul builds) & Ward-Intent icons pairing with Batch A. |

### Split Votes Needing Your Call — Batch E
- **`E2` ([SYS-A09] Non-Lethal / Disengage / Outlast / Con-Artist Win Modes & Pacifist Scoring)** [`Med C++ System`, `60m`, `23/31`]: 1 YES (Lore: iconic Jianghu pacifist/con-artist/outlast wins, 23 builds) vs 2 DEFER (PoE/Eng: 60m Med C++ + Elo changes + stall-meta risk; C8 bridges S2).

---

## Final Sprint Execution Estimate (If All `64` `STRONG YES + YES` Approved)

Approving all **`64` unanimous studio keeps** (`43 STRONG YES + 21 YES`, automatically absorbing unanimous merges `B5 -> B14` and `C12 -> C11`) splits cleanly into **3 parallel execution packs**:

| Execution Pack | Items | Scope Breakdown | Serial Estimate | Parallel Wall-Clock Est. |
|---|---:|---|---:|---|
| **1. Data-Only Pack** (`Zero C++`) | **41** | `13` Batch A Wards/Reserves (`195m`) + `15` Batch B Active Arts incl. `B5->B14` (`270m`) + `3` Keystones `C3/C6/C8` (`37m`) + `8` Batch D Relics/Beasts/Bases/Sets/Pills (`225m`) + `2` P0/P1 Data Fixes `E4/E6` (`25m`) | `752m` (`12.5h`) | **~2.5–3.0 hrs** (4–5 parallel JSON lanes + single QA-merger) |
| **2. Engine-Hook Pack** (`Small C++`) | **15** | **`8` deduplicated C++ primitives** (`130m` C++ & GDScript parity: `compile_counts_and_life_bridge`, `stat_and_stack_inherit`, `overcap_and_flood_pool`, `multi_stance_policy`, `incomplete_set_count`, `counter_reset_guard`, `damage_stagger`, `trigger_can_crit`) + `15` Keystone/Relic JSON entries incl. `C12->C11` | `221m` (`3.7h`) | **~1.5–2.0 hrs** (1 C++/parity lane -> 2 JSON lanes + `run-tests-balanced.py`) |
| **3. Godot UI/HUD Pack** (`Tier 4`) | **8** | `4` Pre-Flight Sheet overlays (`E7, E8, E9, E10` — `90m`) + `4` Live Combat HUD widgets (`E12, E14, E15, E16` — `110m`) | `200m` (`3.3h`) | **~1.5–2.0 hrs** (Pre-Flight lane + Combat HUD lane + headless screenshot QA) |
| **TOTAL (`STRONG YES + YES`)** | **64** | **`41` Data-Only + `15` Small C++ (`8` hooks) + `8` Godot UI/HUD** | **`1173m` (`19.6h`)** | **~4.5–5.5 hrs total wall-clock** (or 2 crisp sprints: Data+Hooks first, UI second) |

### Optional Incremental Add-Ons (Your Call on the `5` Split Votes)
| Split ID | Pack | Incremental Cost | Impact if Approved |
|:---:|---|---:|---|
| **`A12`** | Data-Only Pack | `+15m` (Data-Only JSON) | Distinct Light/Oath Sanctuary Ward (`18/27` builds) instead of folding tags into `A4`. |
| **`A14`** | Data-Only Pack | `+15m` (Data-Only JSON) | Distinct Thính Vũ Thunder Ward (`9/14` builds), **strictly banning `Glass Meridians` bypass**. |
| **`C16`** | Engine-Hook Pack | `+15m` (shares `stat_and_stack_inherit`!) | Untaught Variant-Root `+30%` Phys-as-Extra Keystone (`4/8` builds, 2 Heroines). |
| **`D2`** | Data-Only Pack | `+45m` (Data-Only JSON) | Completes ALL `22/22` Heroine Signature Relics now (`8/14` unbricked, incl. 2 live traps). |
| **`E2`** | Dedicated Med C++ Sub-Sprint | **`+60m` Med C++ + Elo scoring** | Full Non-Lethal / Disengage / Outlast / Con-Artist win modes (`23/31` builds; `C8` bridges Sprint 2 if deferred). |
