# Act XI: Heavenly Tribulation (*Thiên Kiếp*) — Combat Build & Calibration Specification

> **Owner:** `@tk-build-smith` (Combat Build Architect & Balance Calibration Specialist)
> **Scope:** Full `FighterCompiler.from_build_file()` boss build schema, exact Step 1 (`ket_dan_to_nguyen_anh`) & Step 2 (`nguyen_anh_to_hoa_than`) mathematical scaling, all **15 distinct boss mechanical archetypes** (`6` Step 1 + `9` Step 2), and live **Đạo Tâm / Heart Demon (OQ #6)** combat integration.
> **Synced With:** `PACK_SCHEMA.md` (#421), `RUBRIC_PROSE.md` (#422), `RUBRIC_TRIBULATION.md` (#423), `XIANXIA_GUIDE.md` (#424), `ENGINE_SPEC.md` (#425), `CANON_HOOKS.md` (#426), and `production/qa/evidence/tech-setup/a4-calibration-2026-11-30.md`.
> **Verification Status:** All 15 archetype art kits (`22/22` unique Step 1 arts, `35/35` unique Step 2 arts), inline effects, counters, `body` shields, and `foe.life.dao_tam` Heart-Demon triggers have been **compile-verified (`0` errors, `0` unmodelled notes)** and smoke-tested through the native C++17 `FightCore` engine.

---

## 1. Full `FighterCompiler.from_build_file()` Boss Build Capabilities

`TribulationRunner.compile_boss(boss_rec, dest_realm, m_eff, gd, errors)` (`src/gameplay/tribulation/tribulation_runner.gd:7-35`) compiles each boss record by:
1. Cloning `boss_rec.build`, extracting any `build.resist` and merging `boss_rec.resist` into `resist_map`.
2. Overwriting `d.name = boss_rec.id`, `d.realm = clampi(dest_realm, 0, max_r)`, `d.n_body *= m_eff`, `d.n_qi *= m_eff`.
3. Calling `FighterCompiler.from_build_file(d, gd, [], errors)` -> `BuildFileCompiler.compile()` -> `FighterProfileLoader.from_sim_build()`.
4. Setting `prof.boss = true`, `prof.id = boss_rec.id`, and applying `resist_map` onto `prof.resist` (validated against `CombatConstants.DTYPES`: `phys`, `elem`, `fire`, `cold`, `lightning`, `force`, `chaos`, `soul`, `light`).

### 1.1 Exact Allowed Top-Level Keys Inside `boss.build`

`BuildFileCompiler.compile()` (`src/gameplay/combat/fight/build_file_compiler.gd:7-49,336-338`) **strictly rejects any unknown key** with `"field <k> is not compiled for a Character"`. Below is the complete verified capability map for rich PoE/RMJI-style tribulation bosses:

| Field in `boss.build` | Type / Sub-schema | Engine Effect & Boss Design Role |
|---|---|---|
| `layers` *(required)* | `[L1, L2, L3, L4, L5]` (`float[5]`) | Five multiplicative offence layers (`L1` soft-caps at `200` slope `0.5`, hard caps `[400, 300, 250, 150, 100]`). Primary knob for boss raw hit scale `M`. |
| `arts` *(required)* | `Array[Dict]` (`2..5` entries; AC-TK-73) | Each entry is `{"lib": "<art_id>"}` (optionally with art overrides) or an inline art dict (`id`, `c_art`, `cost_share`, `cooldown`, `element`, `kind`, `buff`, `debuff`, `statuses`, `soul_part`, `soul_pct`, `bypass`, `split`, `guards`, `steps`, `empower`, `charges`, `tags`, `convert`, etc.). **Zero escape arts** (`escape == 0.0`), `cooldown >= 0.5`, `soul_part <= 0.30`. All 15 bosses use real `combat_library.json` arts (`{"lib": "..."}`) which automatically expand their embedded `effects`, `counters`, `states`, `steps`, `empower`, `statuses`, and `buff`/`debuff` stacks! |
| `n_body`, `n_qi` | `float` | Base wave-1 body & linh lực pool multipliers; multiplied by `m_eff` each wave. `HP = 16 · U[r] · (n_body · m_eff) · 4.0 · realm_def[r]`; `Qi = 26 · U[r] · (n_qi · m_eff)`. |
| `stage_mult` | `float` (default `1.0`) | Stage scaling multiplier (keep `1.0` for clean math). |
| `ward` | `Dict` (`WARD_KEYS`: `model="drain"`, `payload`, `drain_base`, `ws_base`, `we`, `layers`, `block`, `shield_prep_pts`) | Main drain ward. Sets `ward_pts`, `drain`, and ward `block` (scaled by `BLOCK_UNIT[dest_realm]`). |
| `body` | `Dict` (`BODY_KEYS`: `block`, `resistance`, `shield`, `layers`) | **Thể Tu / Body-Shield layer!** Compiles directly to `body_block`, `body_pts`, `body_shield` (`0.0–0.90` share), and `bs_mult = _defence_layers(body.layers)`. Turns a `body` boss into a true physical/elemental juggernaut countered by Chaos/Soul/Penetration! |
| `no_ward` | `bool` (default `false`) | Removes drain ward and extra wards completely (pure body-shield juggernaut option). |
| `wards` | `Array[Dict]` (`{name, source, own_slot, fields: {model, payload, block, shield, cost, drain_base/reserve, cooldown, up, evade}}`) | Extra wards (`drain`, `per_hit`, `reserved`, `cast` models; respects `ward_slots_by_realm` + `divine_sense` slots, or `own_slot: true`). |
| `purity` | `Dict[element -> float]` | Element purity (`fire`, `water`, `ice`, `earth`, `metal`, `wood`, `thunder`, `wind`, `dark`, `light`). Scales buff/debuff stack power (`+0.2%` per purity point) and satisfies library art `requires.root_has` gates. |
| `divine_sense` | `float` (default `1.0`) | Soul-clash ratio numerator (`rho = ds_att / (ds_def · (1 + soul_res/100))`, `pct ∝ rho²`, capped at `0.30`). Primary lethality knob for `soul` bosses. |
| `effects` | `Array[EffectDict]` | **Inline C++17 `FightCore` Effects!** Full access to all 38 `EVENTS` (`always`, `fight_start`, `pulse`, `art_fired`, `foe_art_fired`, `hit_landed`, `was_hit`, `crit`, `blocked`, `evaded`, `soul_hit`, `tick_dealt`, `status_applied`, `wounded`, `broken`, etc.), all 108 `MOD_KEYS` (`L1..L5`, `soul_res`, `x_soul`, `crit`, `crit_mult`, `evade`, `acc`, `art_speed`, `pierce`, `pen`, `bypass`, `status_chance`, `status_resist`, `timer_resist`, `curse_effect`, `ward_pct`, `hregen`, `regen`, `leech_hp`, `leech_qi`, `ignore_block`, `shield_hold`, etc.), all 39 `ACTIONS` (`mod`, `counter`, `state`, `status`, `stacks`, `free_hit`, `burn_qi`, `shield`, `cleanse`, `summon`, `return_damage`, etc.), `if` conditions (including **`foe.life.dao_tam`**, **`foe.tam_ma`**, **`foe.hp_share`**, **`foe.qi_share`**, **`foe.status.*`**, **`foe.debuff.*`**, **`own.counter.*`**, **`cycle.<n>`**, **`tag.tribulation`**), `scale`, and `limit` (`cooldown`, `per_pulse`, `per_fight`). |
| `counters` | `Array[Dict]` (`{id, cap, start, each_for, ...}`) | Boss phase / stack / charge counters driven by `effects` (e.g., `anvil_charge`, `kiln_heat`, `mountain_weight`, `five_cycle`, `karma_tally`). |
| `states` | `Array[Dict]` (`{id, start, mods, override_element}`) | Multi-stance / phase state machines toggled by `{"state": {"set": "<id>"}}`. |
| `tech_effects`, `tree_effects` | `Array[String]` | Pulls any named Effect directly from `assets/data/combat_effects.json` (`5,939` live effects) by name. |
| `modifiers` | `Array[Dict]` (`{key, value, scope?}`) | Character stat-sheet lines (`CHARACTER_MODS.passive` + `static`). *(See §1.2 parity note!)* |
| `tags` | `Array[String]` | Fighter tags (e.g., `["demonic"]`, `["ghost"]`) readable by player anti-demon/anti-ghost effects (`foe.has_tag.demonic`, `foe.has_tag.ghost`). |
| `companions` | `Array[Dict]` | Boss summoned spirit/lightning familiars (`{c, dtype, cd, tags, comp_id, comp_name, comp_kind, count}`). |
| `stack_eff`, `stack_dur`, `stack_alias`, `reserved` | `Dict` / `float` | Custom elemental stack effectiveness/duration scaling, stack aliasing, and reserved linh lực share. |
| `diagram` | `Dict` | Stripped by `FighterCompiler.from_build_file()` before `BuildFileCompiler` and applied via `Diagrams.apply_payload()`. Not needed for tribulation bosses (formations belong to the defender). |

### 1.2 Critical Schema & Dual-Engine Parity Gotchas (DO NOT VIOLATE)

1. **NEVER put `soul_res`, `x_soul`, `crit`, `crit_mult`, `evade`, `acc`, `tam_ma`, `body_shield`, or `shields` directly at the top level of `boss.build`!** `BuildFileCompiler.compile()` rejects all of those as unknown top-level fields.
   - Put `body_shield` inside `build.body = {"block": ..., "resistance": ..., "shield": ..., "layers": [...]}`.
   - Put passive combat stats (`soul_res`, `x_soul`, `crit`, `crit_mult`, `evade`, `acc`, `art_speed`, `pierce`, `pen`, `bypass`, `status_chance`, `timer_resist`, `curse_effect`) inside **`build.effects` with `"on": "always"`** (e.g. `{"id": "tk:foo_passive", "on": "always", "do": [{"mod": {"soul_res": 25.0, "x_soul": 10.0}}]}`).
   - **Why `build.effects` (`on: "always"`) over `build.modifiers`?** While GDScript `BuildFileCompiler._expand()` accepts `modifiers`, Python `fight.py`'s `expand_library()` does **not** strip `modifiers`. Using `build.effects` (`on: "always"`) is **100% bit-for-bit identical in BOTH GDScript `BuildFileCompiler` AND Python `fight.py`** (enabling instant 4,000-run native C++17 sweeps during Wave 2 calibration before final Godot `TribulationHarness.measure()` sign-off!).
2. **Place `resist` at top-level `boss.resist` (NOT inside `boss.build`):** Matches `PACK_SCHEMA.md` and `TribulationRunner.compile_boss()`, which applies `boss_rec.resist` onto `prof.resist` after compilation.
3. **NEVER include `equiv_realm`** on any boss record (`AC-TK-74`). `dest_realm` from the step always governs realm suppression (`g = 1`, `SUPP[1] = 0.10`).
4. **Never set `c_heal` / high `hregen` on tribulation bosses** that could push Wave-last kill times past `stall_time = 60.0 s` (`AC-TK-71`). Note also `FightRequest.no_heal = true` applies during tribulation waves.
5. **Check `requires.root_has` on every chosen library art:** Any library art with `requires.root_has` (e.g., `dawn-call` requires `light`, `the-chain-carries-it-down` requires `thunder`) is silently dropped if the boss's `purity` lacks that element. Every art chosen in §3 has `requires == {}` (zero risk of silent drop).

---

## 2. Exact Mathematical Scaling for Both Steps

### 2.1 Engine Constants & Reference Fighters (`combat_engine.json` + `combat_reference_fighters.json`)

| Realm | ID | `U[r]` | `BLOCK_UNIT[r]` | `realm_def[r]` | Role in Act XI |
|---|---|---:|---:|---:|---|
| R2 | `ket_dan` | `39.81` | `0.6672` | `1.674305` | Step 1 player realm (`g = 1` vs R3 boss, `SUPP[1] = 0.10`) |
| R3 | `nguyen_anh` | `100.00` | `2.2540` | `2.251757` | **Step 1 `dest_realm = 3`**; Step 2 player realm (`g = 1` vs R4 boss) |
| R4 | `hoa_than` | `1758.33` | `48.1810` | `2.737550` | **Step 2 `dest_realm = 4`** (`×7.0` Locked Ruling A4 Option B) |

Exact compiled metrics of all six reference fighters from `assets/data/combat_reference_fighters.json` (`HP = 16 · U · n_body · 4 · realm_def`; `Qi = 26 · U · n_qi`; `w = ward_pts / (ward_pts + 100)`; `EHP = HP + Qi / drain` when ward breaks before HP; `Off(g=1) = U · M · crit_EV · c_rate · 0.90`):

| Reference Fighter | Realm | `M` | `HP` | `Qi` | `ward_pts` (`w`) | `drain` | `block` | `body_shield` | Exact `Off(g=1)` | Exact `EHP` | Fight Power `F = Off × EHP` |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| **`typical-r2`** | R2 | `31.08` | `24,605` | `5,777` | `777.2` (`0.886`) | `0.4062` | `86.9` | `0.00` | **`4,648.1`** | **`38,825.3`** | **`1.805 × 10⁸`** |
| `top_end-r2` | R2 | `210.00` | `6,825` | `1,346` | `23,328.9` (`0.996`) | `0.0094` | `17.0` | `0.00` | `34,711.9` | `149,892.3` | `5.203 × 10⁹` |
| `top_end_the_tu-r2` | R2 | `210.00` | `5,119` | `1,035` | `60.0` (`0.375`) | `2.0000` | `0.0` | `0.90` | `34,711.9` | `5,636.6` *(+90% BS)* | `1.957 × 10⁸` *(ex-BS)* |
| **`typical-r3`** | R3 | `93.74` | `175,658` | `30,663` | `1,037.8` (`0.912`) | `0.2647` | `198.2` | `0.00` | **`38,443.8`** | **`291,513.1`** | **`1.121 × 10¹⁰`** |
| `top_end-r3` | R3 | `256.00` | `23,058` | `3,380` | `23,328.9` (`0.996`) | `0.0094` | `17.0` | `0.00` | `106,293.6` | `382,432.2` | `4.065 × 10¹⁰` |
| `top_end_the_tu-r3` | R3 | `256.00` | `17,294` | `2,600` | `60.0` (`0.375`) | `2.0000` | `0.0` | `0.90` | `106,293.6` | `18,593.5` *(+90% BS)* | `1.976 × 10⁹` *(ex-BS)* |

### 2.2 Step 1 — `ket_dan_to_nguyen_anh` (*Nguyên Anh Tiểu Thiên Kiếp*, `dest_realm = 3`)

- **Truthful Per-Step `baseline_ref`:** **`{"off": 4650.0, "ehp": 38800.0}`** (`F_ref = 1.8042 × 10⁸`) — directly computed from live post-Đạo-Đồ `typical-r2` (`Off(g=1) = 4,648.1`, `EHP = 38,825.3`).
  - **Why truthful post-Đạo-Đồ `typical-r2` instead of a legacy pre-Đạo-Đồ constant?** Unlike Step 2 (whose `1500 / 9400` anchor is locked by existing unit tests `AC-TK-63/64/70/71`), Step 1 is brand new. Using exact `typical-r2` means every Step 1 boss's `off_estimate` is its **real** compiled DPS, its `ehp_estimate` is its **real** compiled EHP (`HP_wave1 + Qi_wave1 / drain_eff + body_shield_eff`), its lint `kill_t = ehp_estimate · m_eff_last / 4650.0` directly predicts real Wave-2 fight duration (`~12–28 s`, safely `<= 60.0 s`), and its `r_b = (off_estimate · ehp_estimate) / 1.8042e8` lands honestly in **`[0.14, 0.32] ⊂ [0.10, 0.35]`**!
- **Recommended Step 1 Config Parameters:**
  - `from_realm`: `"ket_dan"`, `to_realm`: `"nguyen_anh"` (`dest_realm = 3`, `U[3] = 100.0`, `BLOCK_UNIT[3] = 2.254`)
  - `wave_count`: **`2`**
  - `pool_ramp`: **`1.40`** (`w_1 = 1.00`, `w_2 = 1.40`, `Σ w_k = 2.40`)
  - `bm_max`: **`1.40`** (`bm_max <= pool_ramp`; worst-case `m_eff = 1.40 × 1.40 = 1.96 <= m_cap 10.0`)
  - `rest_pulses`: `8` (inherits top-level default)
  - `tempered_buff_w`: **`40.0`** (`source: "tribulation_tempered_na"`, synced with `ENGINE_SPEC.md` #425 & `CANON_HOOKS.md` #426)
  - `targets`: **`{"p_t_edge": 0.93, "p_t_edge_tol": 0.03, "p_t_edge_floor": 0.85, "p_t_base": 0.60, "p_t_base_tol": 0.05, "harness_n": 4000}`**
    - Combined edge breakthrough survival (`cultivation_realms.json` `gate_factor = 0.32` × `p_t_edge = 0.93` = `0.288` vs `0.30` target — zero edits to `cultivation_realms.json` needed, per `CANON_HOOKS.md` #426!).
    - Pool size: **`6` bosses** (`2 body / 2 qi / 2 soul`, equal `weight = 1.0` -> **`33.3% / 33.3% / 33.3%`**; `6 × 5 = 30` ordered 2-wave permutations).
- **Step 1 Boss Parameter Envelopes (`dest_realm = 3`, `U[3] = 100.0`, `14,411 HP` per `n_body = 1.0`, `2,600 Qi` per `n_qi = 1.0`):**
  - **Body & Qi Bosses (`4` bosses):** `layers` around `[45..58, 30..40, 20..28, 10..15, 5..10]` (`M ≈ 3.1–4.5`), `n_body ≈ 1.45–2.10` (`HP_w1 ≈ 21k–34k`), `n_qi ≈ 1.35–1.95`, `ward.ws_base ≈ 46–75`, `ward.block ≈ 6.5–12.0`, `boss_pool_mult ∈ [1.10, 1.25]`, `off_estimate ≈ 850–1,400`, `ehp_estimate ≈ 36,000–52,000` (`r_b ∈ [0.18, 0.32]`, `kill_t_w2 ≈ 13–21 s`).
  - **Soul Bosses (`2` bosses):** `layers` around `[20..30, 15..20, 10..15, 5..8, 0]` (`M ≈ 1.6–2.1`), `n_body ≈ 0.85–1.15` (`HP_w1 ≈ 13k–18k`, squishy vs burst!), `n_qi ≈ 1.10–1.40`, `ward.ws_base ≈ 55–65`, `ward.block ≈ 5.5–7.5`, `divine_sense ≈ 1.65–2.05`, `boss_pool_mult ∈ [1.05, 1.15]`, `off_estimate ≈ 950–1,350`, `ehp_estimate ≈ 24,000–34,000` (`r_b ∈ [0.14, 0.25]`, `kill_t_w2 ≈ 8–12 s`).

### 2.3 Step 2 — `nguyen_anh_to_hoa_than` (*Hóa Thần Đại Thiên Kiếp*, `dest_realm = 4`)

- **Confirmed Step 2 `baseline_ref`:** **`{"off": 1500.0, "ehp": 9400.0}`** (`F_ref = 1.41 × 10⁷`) — preserves 100% backward compatibility with `thien-kiep.md` Formulas C/D and existing unit test fixtures (`AC-TK-63/64/70/71`).
  - **Physical Post-Đạo-Đồ Conversion Reference:** Under post-Đạo-Đồ `typical-r3` (`Off = 38,443.8`, `EHP = 291,513.1`), `1` Step-2 normalized `off_estimate` unit corresponds to `~25.63` real post-Đạo-Đồ R3 DPS and `1` normalized `ehp_estimate` unit corresponds to `~31.01` real post-Đạo-Đồ R3 EHP. Under `U[4] = 1758.33`, `n_body = 1.0` yields **`308,064 HP`** and `n_qi = 1.0` yields **`45,717 Qi`** (so `n_body ≈ 0.26–0.36` yields `HP_w1 ≈ 85k–130k` — the exact A4 Option B `1/7` scaled envelope verified in `a4-calibration-2026-11-30.md`).
- **Confirmed Step 2 Config Parameters:**
  - `from_realm`: `"nguyen_anh"`, `to_realm`: `"hoa_than"` (`dest_realm = 4`, `U[4] = 1758.33`, `BLOCK_UNIT[4] = 48.181`)
  - `wave_count`: **`3`**
  - `pool_ramp`: **`1.50`** (`w_1 = 1.00`, `w_2 = 1.50`, `w_3 = 2.25`, `Σ w_k = 4.75`)
  - `bm_max`: **`1.50`** (worst-case `m_eff = 1.50 × 2.25 = 3.375 <= m_cap 10.0`)
  - `rest_pulses`: `8`
  - `tempered_buff_w`: **`60.0`** (`source: "tribulation_tempered"`, stacks additively with Step 1's `tribulation_tempered_na`)
  - `targets`: **`{"p_t_edge": 0.90, "p_t_edge_tol": 0.03, "p_t_edge_floor": 0.80, "p_t_base": 0.50, "p_t_base_tol": 0.05, "harness_n": 4000}`** (`roll_target ∈ [0.215, 0.230]`)
  - Pool size: **`9` bosses** (`3 body / 3 qi / 3 soul`, equal `weight = 1.0` -> **`33.3% / 33.3% / 33.3%`**; `9 × 8 × 7 = 504` ordered 3-wave permutations).
- **Step 2 Boss Parameter Envelopes (`dest_realm = 4`, `U[4] = 1758.33`, `BLOCK_UNIT[4] = 48.181`):**
  - **Body & Qi Bosses (`6` bosses):** `layers` around `[46..56, 32..38, 22..26, 9..12, 4..6]` (`M ≈ 2.7–3.2`), `n_body ≈ 0.27–0.34` (`HP_w1 ≈ 95k–130k`), `n_qi ≈ 0.28–0.36`, `ward.ws_base ≈ 52–96`, `ward.block ≈ 3.0–5.5`, `boss_pool_mult ∈ [1.10, 1.25]`, `off_estimate ≈ 400–460`, `ehp_estimate ≈ 7,600–8,600` (`r_b ∈ [0.21, 0.28]`, `kill_t_w3 ≈ 12.5–16.2 s <= 60.0 s`).
  - **Soul Bosses (`3` bosses):** `layers` around `[6..14, 0..6, 0, 0, 0]` (`M ≈ 1.06–1.21`), `n_body ≈ 0.095–0.120` (`HP_w1 ≈ 31k–42k`), `n_qi ≈ 0.130–0.155`, `ward.ws_base ≈ 76–84`, `ward.block ≈ 1.7–2.2`, `divine_sense ≈ 1.70–2.05`, `boss_pool_mult ∈ [1.05, 1.15]`, `off_estimate ≈ 390–430`, `ehp_estimate ≈ 7,200–8,100` (`r_b ∈ [0.20, 0.25]`, `kill_t_w3 ≈ 11.3–14.0 s <= 60.0 s`).

### 2.4 Why Our Multi-Threat Calibration Beats the Old Starter Pool (Pilot Telemetry)

In the old 6-boss starter pool (`a4-calibration-2026-11-30.md`), `top_end_the_tu-r3` suffered **100% of its deaths from Soul** (`{soul: 168}`) because `top_end_the_tu`'s `90% body_shield` ignored plain phys/elem strikes. In our native C++17 pilot run (`N = 200`, untuned first pass) of the 9-boss Step 2 architecture below:
- **Step 2 (`nguyen_anh_to_hoa_than`):** `top_end-r3 = 0.930` (`by_kind: {body: 8, qi: 1, soul: 5}`), `top_end_the_tu-r3 = 0.880` (`by_kind: {body: 7, qi: 17}`) -> **`edge_mean = 0.905`**, **`edge_min = 0.880`**; `typical-r3` failures split almost evenly across all three threat kinds (**`soul: 59, body: 52, qi: 46`**)!
  - **Wave 2 calibration move (Step 2):** Trim Body/Qi `n_body` by `~15%` (`0.34–0.36 -> 0.28–0.31`) and lightly trim Wave-3 duration so `typical-r3` rises cleanly from `0.215` into **`0.50 ± 0.03`** while keeping `edge_mean ∈ [0.88, 0.92]` and all 3 threat kinds active!
- **Step 1 (`ket_dan_to_nguyen_anh`):** Untuned pilot gave `typical-r2 = 0.775` (`by_kind: {soul: 36, body: 9}`), `top_end-r2 = 1.000`, `top_end_the_tu-r2 = 1.000`.
  - **Wave 2 calibration move (Step 1):** Increase Step 1 offensive bite (`layers` +12–18%, Body `pressed`/Chaos-bypass pressure on `top_end_the_tu`, Qi `leaking_ward`/`burn_qi` pressure on `top_end`, and Soul `divine_sense` `1.55–1.65 -> 1.80–2.00`) so `typical-r2` lands cleanly in **`0.60 ± 0.03`** and `edge_mean` lands cleanly in **`0.93 ± 0.02`** (`edge_min >= 0.85`) with zero Wave-1 edge wipes!

**Golden Rule (`thien-kiep.md` Formulas C):** *One knob cannot tune both targets.* Boss `n_body` / `n_qi` / base `layers` tune `p_t_base` (`typical`), whereas anti-ward (`leaking_ward`, `burn_qi`, `bypass`), anti-body-shield (`pressed`/`ignore_block`, `chaos` free hits where `stops_cap_chaos = 0.50`, `sundered`/`eroded`), and Soul (`divine_sense`, `slackened_soul`) tune `p_t_edge` (`top_end` & `top_end_the_tu`) independently.

---

## 3. All 15 Distinct Boss Mechanical Archetypes

**Global Uniqueness Guarantee:**
- **Step 1 (`6` bosses, `2 body / 2 qi / 2 soul`, equal `weight = 1.0`):** **`22 / 22` unique `combat_library.json` arts** — ZERO shared arts between any two Step 1 bosses!
- **Step 2 (`9` bosses, `3 body / 3 qi / 3 soul`, equal `weight = 1.0`):** **`35 / 35` unique `combat_library.json` arts** — ZERO shared arts between any two Step 2 bosses!
- Every art has `escape == 0`, `cooldown >= 0.5`, `requires == {}`, and verified compilation (`0` errors, `0` notes).

### 3.1 Step 1 — `ket_dan_to_nguyen_anh` (6 Bosses: `2 body / 2 qi / 2 soul`)

| # | Boss ID & Title (from `XIANXIA_GUIDE.md`) | `main_kind` | `off_shares` (`b/q/s`) | `mult` | `arts` (100% Unique in Step 1) | `resist` & Defense Profile | Signature Mechanics (`effects` / `counters` / `body`) | Clear Player Counterplay |
|---|---|---|---|---:|---|---|---|---|
| **1** | `tk_na_canh_loi_chuy`<br>*Canh Kim Lôi Chùy* (Keen-Metal Thunder Hammer) | `body` | `0.64 / 0.28 / 0.08` | `1.15` | `iron-spark`, `metal-splitting-chop`, `sundering-wedge` | `phys: 30, lightning: 25`<br>Ward `ws 58, blk 9.0` + **`body` (`shield 0.35, blk 8.0, res 35`)**; `purity {metal: 70, thunder: 65}` | **Anvil-Charge Counter (`anvil_charge` cap 4):** `was_hit` (1/pulse) builds charges; at 4, next `art_fired` resets & drops `free_hit (c=1.15, lightning)` + guaranteed `sundered`. Passive `pierce +12, crit +8`. | Phys/Lightning resist, Block/Body-shield, Cleanse vs `sundered`/`bleed`, or slower heavy strikes (avoid feeding `was_hit` charges). |
| **2** | `tk_na_xich_phong_tuy`<br>*Xích Phong Đoán Cốt* (Crimson-Gale Bone Scour) | `body` | `0.66 / 0.26 / 0.08` | `1.10` | `bleeding-slash`, `bone-turning-palm`, `crane-descends`, `reckless-gale` | `phys: 20, force: 30`<br>Agile Ward `ws 46, blk 6.5` + **`evade +14, art_speed +12`**; `purity {wind: 70, fire: 45}` | **Crimson Bleed Scour:** `hit_landed (phys)` while `foe.status.bleed >= 2` (3 s CD) triggers `free_hit (c=0.75, force)` + `pressed` (60%, ignores block). Pairs `off_guard` + `qi_disruption` + high tempo. | Accuracy (`acc`) to pierce `evade`, Cleanse/Status-resist to keep `bleed < 2`, Phys/Force resist, Qi regen vs `qi_disruption`. |
| **3** | `tk_na_thanh_loi_kiet`<br>*Thanh Lôi Tẩy Tủy* (Azure-Thunder Marrow Wash) | `qi` | `0.18 / 0.72 / 0.10` | `1.10` | `forked-light`, `thunder-needle`, `static-charge`, `chain-arc` | `lightning: 40, cold: 20`<br>Strong Ward `ws 70, blk 9.0`; `purity {thunder: 80, wood: 45}` | **Static Ward-Melt:** `crit` (3 s CD) applies `2` Thunder debuffs (`crit_taken` / `critdmg_taken`) + `burn_qi (4%)`. Combines with `leaking_ward` (`thunder-needle`) & `static-charge` buffs. Passive `crit +12, pen(lightning) +8`. | Lightning resist, high Linh Lực / `regen_bonus` against `leaking_ward` & `burn_qi`, Cleanse vs Thunder debuffs, Phys/Fire burst (`0` resist). |
| **4** | `tk_na_cuu_viem_hoa`<br>*Cửu Viêm Hỏa Kiếp* (Nine-Blaze Fire Tribulation) | `qi` | `0.20 / 0.70 / 0.10` | `1.15` | `furnace-heart`, `heat-haze`, `ash-rebirth`, `crescent-of-red-sand` | `fire: 40, lightning: 20`<br>Ward `ws 68, blk 8.5`; `purity {fire: 80, thunder: 55}` | **Escalating Kiln (`kiln_heat` cap 6):** Each `tick_dealt` (1/pulse) adds `+1 kiln_heat` (`+4 L5`/stack, up to `+24 L5`). At `>= 5`, `art_fired` (6 s CD) unleashes `3` Fire debuffs + `withering` (70%). | Fire resist, Cleanse / Cleansing Ward to strip Burn before `kiln_heat` snowballs, Cold/Water offense (`0` resist), fast Wave-2 burst. |
| **5** | `tk_na_tam_ma_dao_anh`<br>*Tâm Ma Đạo Ảnh* (Heart-Demon Dao Shade) | `soul` | `0.18 / 0.34 / 0.48` | `1.05` | `lamp-oil-lance`, `mind-thorn`, `shadow-erosion-cut` | `soul: 30, chaos: 25`<br>Light Ward `ws 56, blk 6.0`; `ds ~1.80`; `tags: ["demonic"]`; `purity {dark: 65, thunder: 55}` | **OQ #6 Flagship Heart-Demon Mirror:** `soul_hit` (5 s CD) inflicts `afraid` (70%). Passive `soul_res +20, x_soul +10`. **Đạo Tâm Refraction:** `foe.life.dao_tam >= 55` -> `-28 x_soul, -15 L5`; shaky `0 < dao_tam < 35` -> `+18 x_soul, +12 L5`; `foe.tam_ma >= 25` -> `+20 x_soul`. | **Đạo Tâm (`>= 55`)**, Soul resistance / Soul Ward, anti-`demonic` bonuses, Cleanse vs `slackened_soul`/`afraid`, direct DPS burst (small HP pool). |
| **6** | `tk_na_am_phong_hon`<br>*Âm Phong Thực Hồn* (Yin-Wind Soul Gnaw) | `soul` | `0.16 / 0.36 / 0.48` | `1.10` | `tolling-bell-requiem`, `song-of-heavens-pipes` (`soul_part 0.30`), `trailing-gale`, `rime-lock-seal` | `soul: 25, cold: 30`<br>Frost Ward `ws 58, blk 6.5`; `ds ~1.70`; `tags: ["ghost"]`; `purity {ice: 65, wind: 60}` | **Soul-Gnaw Ghost-Fire:** `soul_hit` (4 s CD) lays `2` stacks of `ghost_fire` (Soul DoT ticks, 85%). Pairs `heavy_breath` + `slowed_time` + `curse_effect +15`. **Đạo Tâm Anchor:** `foe.life.dao_tam >= 55` -> `-20 x_soul, -20 status_chance`. | **Đạo Tâm (`>= 55`)**, Soul & Cold resist, Cleanse vs `ghost_fire` & `heavy_breath`, anti-`ghost` bonuses, Fire/Phys burst. |

**Step 1 Baseline Estimates (`baseline_ref = {off: 4650.0, ehp: 38800.0}`, `F_ref = 1.8042e8`):**
Target `off_estimate ∈ [850, 1400]`, `ehp_estimate ∈ [24000, 52000]` -> `r_b ∈ [0.14, 0.32]` (inside `[0.10, 0.35]`), Wave-2 `kill_t ∈ [8 s, 22 s]` (well under `60.0 s`). Exact finalized estimates will be computed from the Wave-2 calibrated builds.

---

### 3.2 Step 2 — `nguyen_anh_to_hoa_than` (9 Bosses: `3 body / 3 qi / 3 soul`)

| # | Boss ID & Title (from `XIANXIA_GUIDE.md`) | `main_kind` | `off_shares` (`b/q/s`) | `mult` | `arts` (100% Unique in Step 2) | `resist` & Defense Profile | Signature Mechanics (`effects` / `counters` / `body`) | Clear Player Counterplay |
|---|---|---|---|---:|---|---|---|---|
| **1** | `tk_kim_loi_ton` *(preserved ID)*<br>*Tử Kim Lôi Tôn* (Purple-Gold Thunder Sovereign) | `body` | `0.62 / 0.28 / 0.10` | `1.15` | `iron-spark`, `anchor-drop`, `bone-turning-palm`, `static-veil` | `phys: 25, lightning: 40`<br>Ward `ws 88, blk 5.2` + **`body` (`shield 0.25, blk 2.5, res 25`)**; `purity {thunder: 85, metal: 65}` | **Sovereign Thunder Retort:** `was_hit` (3 s CD) fires `free_hit (c=0.55, lightning)` + grants `1` Metal buff stack (`dmg_phys`). Passive `pierce +15, crit +10`. Heavy phys + `qi_disruption` + ward retort. | Phys/Lightning resist, Block/Body-shield, Qi regen vs `qi_disruption`, heavy slow hits over multi-hit spam. |
| **2** | `tk_cuu_tieu_hinh` *(preserved ID)*<br>*Cửu Tiêu Thiết Hình* (Nine-Heavens Iron Verdict) | `body` | `0.68 / 0.22 / 0.10` | `1.20` | `metal-splitting-chop`, `binding-thrust`, `ring-the-flaw`, `shatter-edge-cleave` | `phys: 35, lightning: 30`<br>Martial Ward `ws 84, blk 5.5` + `evade +8`; `purity {metal: 85, thunder: 70}` | **Executioner Verdict:** `hit_landed` vs `sundered` foe (4 s CD) applies `pressed` (85%, **ignores block** — threatens `top_end_the_tu`!). Below `55%` foe HP: `+25 L5, +15 pen (phys)`. Chains `sundered` + `exposed` + `bleed`. | Status-resist / Cleanse to strip `sundered`/`exposed` before `pressed` lands, Phys resist, keeping HP > 55% between waves. |
| **3** | `tk_huyen_nhac_loi` *(new)*<br>*Huyền Nhạc Trấn Kiếp* (Dark-Peak Crushing Tribulation) | `body` | `0.66 / 0.24 / 0.10` | `1.25` | `strata-hammer`, `sinking-weight`, `bastion-reprisal`, `earth-mooring-drop` | `phys: 35, fire: 20`<br>**Heavy Body-Shield Juggernaut:** Ward `ws 52, blk 3.0` + **`body` (`shield 0.55, blk 4.8, res 55, layers [25,20]`)**; `purity {earth: 90, thunder: 60}` | **Crushing Mountain Weight (`mountain_weight` cap 5):** Every 4th pulse (`cycle.4 == 0`), gains `+1 mountain_weight` + `2` Earth buffs (`phys_dampen`). Scales `+6 L4, +4 pen` per stack (up to `+30 L4, +20 pen`). Phys hits inflict `weighed` (80%, `-15% art_speed`). | Chaos/Soul/Elemental penetration (bypasses `body_shield` & `phys` resist), burst DPS before 20 s ramp, avoid grind stalls. |
| **4** | `tk_thien_hoa_kiem` *(preserved ID)*<br>*Thiên Hỏa Lô Kiếp* (Skyfire Furnace Tribulation) | `qi` | `0.18 / 0.70 / 0.12` | `1.10` | `cloud-splitting-bolt`, `furnace-heart`, `heat-haze`, `cut-the-horse` | `fire: 40, lightning: 40`<br>Ward `ws 92, blk 4.5`; `purity {fire: 85, thunder: 85}` | **Skyfire Crucible:** Fire `hit_landed` (2 s CD) piles `+2` Fire debuffs (Burn). When `foe.debuff.fire >= 4`, `art_fired` (4 s CD) triggers `free_hit (c=0.90, fire)` + `withering` (80%). Passive `pen(fire) +12, pen(lightning) +10`. | Fire & Lightning resist, Cleanse / Cleansing Ward to keep Burn `< 4`, Cold/Water offense (`0` resist). |
| **5** | `tk_huyen_bang_loi` *(preserved ID)*<br>*Huyền Âm Băng Lôi* (Yin-Frost Calamity Lightning) | `qi` | `0.16 / 0.74 / 0.10` | `1.20` | `rolling-peal`, `drowning-palm`, `leaking-seal`, `rime-lock-seal` | `cold: 40, lightning: 35`<br>Frost Ward `ws 96, blk 4.6`; `purity {ice: 85, water: 75, thunder: 80}` | **Qi-Starvation Frost:** Cold `hit_landed` (3 s CD) stacks `+2` Ice debuffs (`cost_up`). Pairs `leaking_ward`, `heavy_breath`, `qi_disruption`. Once `foe.qi_share <= 0.30`: gains `+25 L5, +0.15 bypass` to punish dry wards! | Cold & Lightning resist, high Linh Lực pool / `regen_bonus` / cost reduction to stay `> 30%` Qi, Cleanse, Fire burst (`0` resist). |
| **6** | `tk_ngu_hanh_loi` *(new)*<br>*Ngũ Hành Hợp Lôi* (Five-Element Convergence Bolt) | `qi` | `0.18 / 0.72 / 0.10` | `1.15` | `tribulation-seal`, `blight-canker`, `eclipse-heaven-light-slash` (`bypass 0.25`), `drag-of-the-deep` | `lightning: 30, chaos: 30, fire: 20, cold: 20`<br>Ward `ws 90, blk 4.4`; `purity {thunder: 80, wood: 75, dark: 75, water: 65, fire: 60}` | **Five-Element Convergence (`five_cycle` cap 5):** Every `art_fired` ticks `+1`; at 4 casts, resets and unleashes **`free_hit (c=1.10, chaos)`** (cuts `body_shield` at `stops_cap_chaos = 0.50`!) + `2` stacks of `eroded` (`-24 res_all`, 90%). Passive `status_chance +15, art_speed +8`. | All-resist / Chaos resist, Cleanse vs `eroded`/`stagnation`/Poison, **Physical/Metal burst** (`phys` resist is `0`!). |
| **7** | `tk_tam_ma_loi_anh` *(preserved ID)*<br>*Tâm Ma Kính Ảnh* (Heart-Demon Mirror Shade) | `soul` | `0.20 / 0.32 / 0.48` | `1.05` | `heart-lamp-lance`, `lamp-oil-lance`, `forked-light` | `soul: 35, lightning: 35`<br>Mirror Ward `ws 78, blk 1.8`; `ds ~1.75`; `tags: ["demonic"]`; `purity {thunder: 80, dark: 70}` | **OQ #6 Apex Heart-Demon Mirror:** `soul_hit` (5 s CD) inflicts `afraid` (75%). Passive `soul_res +25, x_soul +12`. **Đạo Tâm Refraction:** `foe.life.dao_tam >= 70` -> `-32 x_soul, -18 L5`; shaky `0 < dao_tam < 45` -> `+20 x_soul, +15 L5`; `foe.tam_ma >= 25` -> `+22 x_soul`. | **Đạo Tâm (`>= 70`)**, Soul resist / Soul Ward, anti-`demonic` bonuses, Cleanse vs `slackened_soul`/`afraid`, aggressive burst (small HP pool). |
| **8** | `tk_u_minh_than_kiep` *(preserved ID)*<br>*U Minh Đoạn Hồn Lôi* (Nether-Soul Severing Thunder) | `soul` | `0.18 / 0.34 / 0.48` | `1.15` | `mountain-splitting-thought`, `lamp-threading-needle`, `rolling-thunder`, `silencing-seal` | `soul: 40, lightning: 35, chaos: 25`<br>Nether Ward `ws 80, blk 1.8`; `ds ~1.95`; `tags: ["ghost"]`; `purity {thunder: 85, dark: 80}` | **Nether Sever & Ghost-Fire:** `soul_hit` (4 s CD) lays `2` `ghost_fire` stacks (85%). Pairs `slackened_soul` + `silence`. Passive `soul_res +25, timer_resist +20`. **Đạo Tâm Anchor:** `foe.life.dao_tam >= 75` -> `-28 x_soul, -20 status_chance`; `foe.tam_ma >= 25` -> `+22 x_soul`. | **Đạo Tâm (`>= 75`)**, Soul resist / Soul Ward, Cleanse vs `silence`/`ghost_fire`, anti-`ghost` bonuses, Phys/Fire burst (`0` resist). |
| **9** | `tk_nghiep_hoa_loi_kiep` *(new)*<br>*Nghiệp Quả Thiên Lôi* (Karmic-Debt Heaven Thunder) | `soul` | `0.18 / 0.34 / 0.48` | `1.10` | `soul-ledger-chime`, `deaf-verdict`, `thunder-ninth-verdict`, `blood-ink-writ` | `soul: 30, lightning: 40, phys: 20`<br>Karmic Ward `ws 82, blk 2.0`; `ds ~1.85`; `tags: ["demonic"]`; `purity {thunder: 85, metal: 70}` | **Karmic Ledger (`karma_tally` cap 5):** Each `foe_art_fired` (1/pulse) adds `+1 karma_tally`; at 5, next `art_fired` resets and fires **`free_hit (c=0.95, soul)`** + `slackened_soul` (90%). Pairs `withering` + `stagnation`. **Đạo Tâm Clarity:** `foe.life.dao_tam >= 70` -> `-25 x_soul, -15 L5`. | **Đạo Tâm (`>= 70`)**, Soul & Lightning resist, Cleanse vs `stagnation`/`slackened_soul`, slower heavy-impact arts (avoid spam-feeding `karma_tally`), Cold/Fire burst (`0` resist). |

**Step 2 Baseline Estimates (`baseline_ref = {off: 1500.0, ehp: 9400.0}`, `F_ref = 1.41e7`):**
Target `off_estimate ∈ [390, 460]`, `ehp_estimate ∈ [7200, 8600]` -> `r_b ∈ [0.20, 0.28]` (inside `[0.10, 0.35]`), Wave-3 `kill_t ∈ [11.3 s, 16.2 s]` (well under `60.0 s`).

---

## 4. Heart Demon / Đạo Tâm (OQ #6) — Live Engine Design

Per `thien-kiep.md` OQ #6, a cultivator's **Đạo Tâm** (*Dao Heart*) should meaningfully resist Heart-Demon / Soul tribulations — **without breaking reference-fighter calibration** and **without mutating `cast_ratings.json` digests**.

### 4.1 Zero-Code Live Plumbing Already in Engine
- `FighterCompiler._character_tags_and_life()` (`src/gameplay/combat/fight/fighter_compiler.gd:612-613`) **already compiles** `life.dao_tam = sheet.effective("dao_tam", c)` onto every Character's `FighterProfile`!
- `EffectCompiler._read()` (`src/gameplay/combat/fight/effect_compiler.gd:417-422`) **already compiles** `foe.life.dao_tam` and `foe.tam_ma` directly into C++17 `FightCore`!
- Reference fighters in `combat_reference_fighters.json` have empty `life` (`foe.life.dao_tam == 0.0`) and `tam_ma == 0.0`.

### 4.2 Three-Band Heart-Demon Response Curve (Verified in C++17)

Every Soul tribulation boss (`2` in Step 1, `3` in Step 2) implements this exact 3-band contract via inline `build.effects`:
1. **Calibration Baseline (`foe.life.dao_tam == 0`, reference fighters):** Baseline Soul pressure (`divine_sense`, `soul_pct`/`soul_part`, `slackened_soul`, `afraid`/`ghost_fire`) runs cleanly so `TribulationHarness.measure()` is 100% predictable.
2. **Steadfast Đạo Tâm Refraction (`foe.life.dao_tam >= 55` in Step 1 / `>= 70–75` in Step 2):** The player's forged Dao Heart shatters the illusion, slashing the boss's `x_soul` by **`-20` to `-32`** and `L5` / `status_chance` by **`-15` to `-20`**.
3. **Unsteady Dao Heart / Heart-Demon Backlash (`0 < foe.life.dao_tam < 35–45`, OR `foe.tam_ma >= 25`):** A live player who rushed tribulation with a neglected Dao Heart or unresolved `tam_ma` feeds the Heart Demon (`+18` to `+22 x_soul`, `+12` to `+15 L5`). *(Gating the crack rule with `foe.life.dao_tam > 0` ensures unseeded reference fighters at `0.0` are never penalized!)*

**Live C++17 Verified Outcome (`typical-r2` vs Step 1 Soul boss prototype, seed 101):**

| Player Profile | Wave-1 Result | End HP | End Qi | Takeaway |
|---|---|---:|---:|---|
| Tainted (`dao_tam = 45, tam_ma = 35`) | Win `17.7 s` | **`17%`** | **`2%`** | Critical danger entering Wave 2 |
| Shaky (`dao_tam = 25`) | Win `17.7 s` | **`20%`** | **`5%`** | Punishes neglected Dao Heart |
| Reference Fighter (`dao_tam = 0`) | Win `17.7 s` | **`32%`** | **`18%`** | Clean calibration baseline |
| Steadfast (`dao_tam = 75`) | Win `17.7 s` | **`51%`** | **`37%`** | **+19 pp HP & +19 pp Qi** saved by Đạo Tâm alone |
| Steadfast + Soul Res (`dao_tam = 75, soul_res = 30`) | Win `17.7 s` | **`71%`** | **`57%`** | Prepared build dominates Soul tribulation |

---

## 5. Wave 2 & Wave 3 Calibration Workflow

1. **Wave 2 Authoring (`pack_step1_na_bosses.json` + `pack_step2_ht_bosses.json`):**
   - `@tk-build-smith` calibrates exact `layers`, `n_body`, `n_qi`, `ward`, `body`, `divine_sense`, `effects`, `off_estimate`, `ehp_estimate`, and `off_shares` for all 15 bosses using a **4,000-run native C++17 sweep** per reference build (`typical`, `top_end`, `top_end_the_tu` at R2 and R3) to hit:
     - **Step 1 (`ket_dan_to_nguyen_anh`, 2w):** `edge_mean ∈ [0.91, 0.95]` (target `0.93 ± 0.03`), `edge_min >= 0.85`, `base_mean ∈ [0.57, 0.63]` (target `0.60 ± 0.05`), `0` timeouts, no single boss `> 60%` of baseline deaths, edge Wave-1 wipe `<= 3%`.
     - **Step 2 (`nguyen_anh_to_hoa_than`, 3w):** `edge_mean ∈ [0.88, 0.92]` (target `0.90 ± 0.03`), `edge_min >= 0.80`, `base_mean ∈ [0.47, 0.53]` (target `0.50 ± 0.05`), `roll_target ∈ [0.215, 0.230]`, failures across all 3 threat kinds (`body`, `qi`, `soul`), `0` timeouts.
   - Collaborates with `@tk-xianxia-expert` (bilingual `name`, `lore`, `tactical_note` per `RUBRIC_PROSE.md`) and `@tk-lore-advisor` (15 distinct rewards & tempered buffs per `CANON_HOOKS.md`).
2. **Wave 3 Verification (Coordinated Single-Godot Run):**
   - After `@tk-engine` lands per-step `TribulationRules` / `TribulationHarness` upgrades and `@tk-merger` merges both packs, run live Godot `TribulationHarness.measure()` (`N >= 2,000` per reference build) + live cast spot-check (4–6 R2 & 4–6 R3 authored cast builds) to confirm 100% parity with Python C++17 sweep and close `AC-TK-67` & `AC-TK-68..79` with `0` lint errors.
