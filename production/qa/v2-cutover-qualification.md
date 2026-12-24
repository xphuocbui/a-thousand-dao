# v2 Cutover Qualification Report — Wave 5 Post-Remediation Refresh

- **Date:** 2026-12-24
- **Base Commit:** `a592d323b1cba8d9a9e9cfb02e60747bb4955c04` (`main` + uncommitted Wave 5R-A/5R-B + `humanizeSlug` fix)
- **Spec:** [wave4-5-spec.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/plans/v2-arch/wave4-5-spec.md) (§3 Lane 5C & §4 Final Cutover Gate)
- **Oracle Baseline:** `../my-game-oracle` (`ec1fde9a9`, untouched, `git status --porcelain` empty)

## 1. Executive Summary

| Verification Gate | Command | Status | Headline Result |
|---|---|---|---|
| **Packaged Desktop, Steam & Real-GPU RSS** | `node v2/apps/desktop/scripts/verify_packaged_release.mjs` | **PASS (exit `0`)** | Fuses locked, `0` `steam_appid.txt`, `0` `electron-updater`, `app://` HTTP `206` Range audio, `utilityProcess` + `NullSteam` + Steam Cloud SHA-256 verified, fresh real-GPU peak RSS **`1,363.85 MiB <= 1,400 MiB`** (`peakPhase: "fight"`, `-274.08 MiB` vs v1 `1,637.93 MiB`) |
| **Web Bundle Budget + 3-Browser WASM Smoke** | `node v2/apps/web/scripts/smoke_3browser_wasm.mjs` | **PASS (exit `0`)** | **`serverMode: "vite-preview"`** (`3/3` bundle assets HTTP `200`, `vite.config.ts` shadowing fixed); bundle budget **`2.450 MiB` gzip <= `5.000 MiB`** (raw `8.304 MiB`); **Chromium `5/5` bit-exact native==WASM `sim_hash` match & `0` errors** (`6.93 s`); Firefox/WebKit `skipped_not_installed` |
| **800-Season Soak (`sim-cli soak`)** | `compare_v1_v2.py --all` (`off`, `compact`, `live_2400`, `full_6000`) | **PASS (`35/35` × 4)** | **All `35/35` checks pass in all 4 modes** (`full_6000`: `8.542 s`, `37.7×` faster than v1 `322.08 s`, `living_end=4,200`, `headline_entropy=0.9984`, `exact_dup_ratio=0.0`, `top10_stem_ratio=0.0131`, `macro_headline_count=54`, `dynamic_eras_distinct=3`, `max_abs_ledger_gap=1.52e-7`, `0` violations) |
| **5-Mutant Rust/TS Mutation Gate** | `python -I v2/tools/run_rust_mutation_gate.py` | **PASS (Lane 5C baseline)** | **`5/5` real mutants caught** (`rc=100` / `rc=1`, `0` compile errors) in detached scratch worktree (`94.08 s` warm `slot-2`, base `a592d323b`), scratch worktree cleanly removed |
| **Web / Desktop Regression Suites** | `test:unit`, `test:wasm-parity`, `test:spikes` | **PASS (exit `0` × 3)** | `EscRouter 40,960/40,960` + L10n/Audio/Tooltip; WASM parity `13/13` byte-identical; Electron S1/S2 spikes (`p50=0.4 ms`, `p99=1.1 ms`, `0` V8 cage errors); release native addons re-staged afterward |
| **Full CI Gate (`v2_check.py`)** | `python -I v2/tools/v2_check.py --ci --json` *(no `ALLOW_LOCK_EDIT`)* | **11/11 PASS** | `sizes` (`472` files, `11` soft warnings, `0` errors), `banned` (`500` files, `0` violations), `code-map`, `locks`, `cargo-fmt`, `cargo-clippy`, `cargo-nextest` (`238/238`, `43.092 s`), `wasm-check`, `pnpm-typecheck`, `pnpm-lint`, `ts-rs-drift` **PASS** (post-`cargo fmt --all`) |

---

## 2. Packaged Desktop, Fuses, Steam Cloud & Real-GPU RSS (`verify_packaged_release.mjs`)

- **Target:** `v2/apps/desktop/dist/packed/win-unpacked/Ten Thousand Daos.exe`
- **Exit Code:** `0` (`ok: true`, `failures: []`)

### 2.1 `@electron/fuses` Binary Wire Inspection (`getCurrentFuseWire`)
- Fuse wire version: `1`
- `RunAsNode`: **`false`**
- `EnableNodeCliInspectArguments`: **`false`**
- `OnlyLoadAppFromAsar`: **`true`**

### 2.2 Package Hygiene & Native Staging
- `resources/app.asar`: present (`15,253,268 B` / `14.55 MiB`, `54` entries); `resources/default_app.asar`: **absent**
- `steam_appid.txt` hits anywhere under `win-unpacked/`: **`0`**
- `electron-updater` hits (`desktop/package.json`, `app.asar/package.json`, `app.asar` listing, `resources/`): **`0`**
- Staged release native binaries in `resources/native/`:
  - `napi-sim.node` (`21,091,840 B`)
  - `napi-steam.node` (`641,536 B`)
  - `steam_api64.dll` (`317,080 B`)
- Staged assets (`build-manifest.json`): `8,771` files (`1,978,404,658 B`), `8,657` excluded

### 2.3 Packaged `--smoke-exit` Verification
- `isPackaged`: **`true`**
- `app://local/` index: HTTP **`200`**
- `app://assets/audio/ui/window_open/window_open.ogg` Range request (`bytes=0-1023`): HTTP **`206`**, `1,024 B`, `Content-Range: bytes 0-1023/13323`
- Local font `app://local/fonts/literata_vf.ttf`: HTTP **`200`**
- `utilityProcess` roundtrip: `addonLoaded=true`, `transport=electron`, `simHash=17994196993532445942`
- `NullSteam` offline fallback: `mode=offline_fallback`, `offline=true`
- Pre-exit Steam Cloud SHA-256 verification (`steamCloudVerifyAndSync`): `ok=true`, `offline=true`, `verifiedCount=0`, `rejectedCount=0`, `manifestSha256=e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` (`offline fallback; saves directory absent (no-op)`)
- Console errors: **`0`**

### 2.4 Fresh Real-GPU Process-Tree RSS (`measure_desktop_rss.mjs`)
- Hardware GPU verified: **`ANGLE (AMD, AMD Radeon RX 9070 XT (0x00007550) Direct3D11 vs_5_0 ps_5_0, D3D11)`** (`Google Inc. (AMD)`, non-software)
- Measurement freshness: `freshlyMeasured=true`, `attempts=1`
- Budget: **`<= 1,400.00 MiB`** (v1 baseline: `1,637.93 MiB`)
- **Peak Total Tree RSS: `1,363.85 MiB`** (`peakPhase: "fight"`, **`36.15 MiB` under budget**, **`274.08 MiB` below v1**)

| Phase | Total WorkingSet (MiB) |
|---|---:|
| `boot_empty` | `1,053.06` |
| `map_y200` | `1,237.63` |
| `dao_do` | `1,266.30` |
| `fight` *(peak)* | **`1,363.85`** |
| `character` | `1,251.20` |
| `sect` | `1,257.89` |

---

## 3. Web Release Bundle Budget & 3-Browser WASM Smoke (`smoke_3browser_wasm.mjs`)

- **Port:** `http://127.0.0.1:4176` (torn down cleanly in `finally:`)
- **Exit Code:** **`0`** (`ok: true`, **`serverMode: "vite-preview"`**)

### 3.1 Core Bundle Budget (`check_bundle_budget.mjs`)
- Core JS + CSS + WASM raw total: **`8.304 MiB`**
- Core JS + CSS + WASM gzip total: **`2.450 MiB`** (`JS=0.397 MiB`, `CSS=0.003 MiB`, `WASM=2.050 MiB`; budget **`<= 5.000 MiB`**, **PASS**, `2.550 MiB` headroom)

### 3.2 `vite preview` Asset Precedence Check (`vite.config.ts`)
- **RESOLVED:** `serveRepoAssetsPlugin` now checks `dist/assets/` first when running under `configurePreviewServer`.
- `GET /`: HTTP **`200`**
- `GET /assets/index-BxNJO02r.js`: HTTP **`200`**
- `GET /assets/rolldown-runtime-BLXQ4ufn.js`: HTTP **`200`**
- `GET /assets/index-wtKAkS_V.css`: HTTP **`200`**

### 3.3 Browser Matrix & Native == WASM `sim_hash` Parity
Loaded all 22/22 `SHARED_CORE_DATA_FILES` matching freshly built `v2/.targets/slot-0/release/sim-cli.exe`:

| Browser | Playwright Binary | Status | Notes |
|---|---|---|---|
| **Chromium** | `chromium-1260\chrome-win64\chrome.exe` | **PASS** (`6.93 s`) | `23` data responses, **`5/5` bit-exact `sim_hash` matches**, `ledgerGap: -2.8e-8`, `0` console / `0` page / `0` WebGL errors |
| **Firefox** | `firefox-1589\firefox\firefox.exe` | **`skipped_not_installed`** | Binary absent locally in `%LOCALAPPDATA%\ms-playwright` (not faked as PASS) |
| **WebKit** | `webkit-2413\Playwright.exe` | **`skipped_not_installed`** | Binary absent locally in `%LOCALAPPDATA%\ms-playwright` (not faked as PASS) |

**Chromium WASM vs Native `sim-cli` Step-by-Step Parity (Post-5R-A Tuning):**

| Checkpoint | Year / Season | Living Count | Native `sim_hash` | Chromium WASM `sim_hash` | Match |
|---|---|---:|---:|---:|---|
| Y200 Import | `Y1202 · Spr` | `5,112` | `8596059884878566559` | `8596059884878566559` | **Exact** |
| Season +1 | `Y1202 · Sum` | `4,544` | `17270638855570622182` | `17270638855570622182` | **Exact** |
| Season +2 | `Y1202 · Aut` | `4,541` | `1286224963332765105` | `1286224963332765105` | **Exact** |
| Season +3 | `Y1202 · Win` | `4,531` | `1861857626335628232` | `1861857626335628232` | **Exact** |
| Season +4 | `Y1203 · Spr` | `4,519` | `3099900979736230328` | `3099900979736230328` | **Exact** |

---

## 4. 800-Season Soak & Performance Ratchet (`compare_v1_v2.py --all`)

- **`sim-cli soak` (seed 11, 800 seasons):**
  - `off`: **`35/35` PASS**, `7.777 s` (`9.640 ms/s`, RSS `78.0 MiB`)
  - `compact`: **`35/35` PASS**, `7.701 s` (`9.546 ms/s`, RSS `85.5 MiB`)
  - `live_2400`: **`35/35` PASS**, `8.139 s` (`10.092 ms/s`, RSS `85.6 MiB`)
  - `full_6000`: **`35/35` PASS**, `8.542 s` (`10.587 ms/s`, RSS `85.6 MiB`, **37.7× faster** than v1 `322.08 s`)
- **`full_6000` key checks:** `living_end=4,200`, `living_na_end=58`, `living_ht_end=8`, `ht_turnover=5`, `headline_entropy=0.9984`, `exact_dup_ratio=0.0`, `top10_stem_ratio=0.0131`, `macro_headline_count=54`, `cast_distinct_kinds_mean=7.93`, `dynamic_eras_total=4` (`3` distinct, `1` post-1350), `great_power_shifts=4`, `permanent_ruins=4`, `war_ended_in_top50=true`, `war_decl_repeat_max=0`, `pool_min_cover_seasons=2.06`, `arc_timeout_pct=4.88%`, `memories_mean=9.77`, `max_abs_ledger_gap=1.52e-7`, `save_load_s=72.5 ms`, `0` violations.
- **`perf_ratchet` (Y200×40s, observer):** `mean=8.265 ms` (`<= 10 ms`), `p99=10.752 ms` (`<= 20 ms`), `TTD2 enc=64.89 ms`, `dec=93.91 ms`, `RSS=282.6 MiB` (`17.9 MiB` post-drop), `living_end=4,299`.

---

## 5. 5-Mutant Rust/TS Mutation Gate (`run_rust_mutation_gate.py`, Lane 5C Baseline)

- **Exit Code:** `0` (**`5/5` caught**, `0` compile errors, `94.08 s` warm `slot-2`, base `a592d323b`)
- **Isolation:** Detached scratch worktree (removed cleanly; active repo and `../my-game-oracle` untouched).

| Mutant | File | Real Mutation | Test Command | Exit | Time | Failure Evidence |
|---|---|---|---|---:|---:|---|
| **RM1** | `v2/crates/sim-state/src/ledger.rs` | `+10.0` unbooked mint in `MoneyLedger::transfer()` | `cargo nextest run -p sim-session --test adversarial_fuzz conservation_fuzz_200_random_multi_season_chains` | `100` | `15.74 s` | `chain 0 step 0 gap=184310.00000002794` |
| **RM2** | `v2/crates/sim-world/src/auctions/clearing_settle.rs` | Skipped `hammer < reserve` re-check in `settle_lot()` (Bug #5) | `cargo nextest run -p sim-world --test world_econ_prune mutation_bug_5_rechecks_reserve_floor_at_settle_after_sect_clamp` | `100` | `4.99 s` | `right: "unsold"` |
| **RM3** | `v2/crates/sim-story/src/agency/arcs.rs` | Flipped `sworn_protected` -> `!sworn_protected` in `resolve_arc_duel()` (Bug #8) | `cargo nextest run -p sim-story --test story_engine sworn_siblings_never_kill_each_other_in_arc_duels` | `100` | `3.21 s` | `sworn sibling killed on seed 1` |
| **RM4** | `v2/apps/web/src/ui/shell/esc_router.ts` | Swapped `modal_open` below `tooltip_first` in `routeEsc()` | `node scripts/test-shell-units.mjs` | `1` | `0.19 s` | `EscRouter mismatch (35840/40960 matched)` |
| **RM5** | `v2/crates/sim-session/src/save.rs` | Disabled SHA-256 check in `decompress_and_verify_ttd2()` | `cargo nextest run -p sim-oracle-tests --test spike_s4 ttd2_rejects_truncated_and_corrupted_archives` | `100` | `12.66 s` | `truncated archive must fail` |

---

## 6. Full CI & Regression Verification (`v2_check.py --ci --json` + Suites)

- `python -I v2/tools/v2_check.py --ci --json` (NO `ALLOW_LOCK_EDIT`, `CARGO_TARGET_DIR=v2/.targets/slot-0`, `CARGO_BUILD_JOBS=2`): **`11/11` PASS, `0` FAIL** (`ok: true`, `mode: "ci"`)
  - **PASS (11):** `sizes` (`472` files, `11` soft warnings, `0` errors — `dynamic_ages.rs` at `895` LOC and `s2_people.rs` at `821` LOC crossed the `800` LOC soft cap after rustfmt expansion), `banned` (`500` files, `0` violations), `code-map` (`in sync`), `locks` (`no locked paths modified`), `cargo-fmt` (`ok`), `cargo-clippy` (`ok`), `cargo-nextest` (`238/238`, `0` skipped, `43.092 s` summary; includes `soak_35_checks`), `wasm-check` (`ok`), `pnpm-typecheck` (`ok`), `pnpm-lint` (`eslint .`), `ts-rs-drift` (`ok`).
  - **Formatting cleanup applied:** `cargo fmt --all` from `v2/` resolved the whitespace-only diffs in the 7 Lane 5R-A/5R-B Rust files (`sim-session/src/views/{mod.rs,world.rs}`, `sim-story/src/agency/dynamic_ages.rs`, `sim-story/src/cast_life/{living_era.rs,marriages.rs}`, `sim-world/src/demographics/s2_people.rs`, `sim-world/src/sects/wars.rs`).
- `pnpm --dir v2 --filter web test:unit`: **PASS (exit `0`)** — `EscRouter 40,960/40,960`, `WindowHost`, `FullScreenHost`, PO catalogs (`en=8574`, `vi=8574`, `zh_CN=5012`), `text_norm` (`60/60` + `45/45`), IME guards, 5-bus Web Audio, `TooltipChain`.
- `pnpm --dir v2 --filter web test:wasm-parity`: **PASS (exit `0`)** — `13/13` byte-identical JSON replies, `11` hash matches, ADR-0007 `sim_hash=8070022672253955950`, `save_snapshot` decoded TTD2 byte-identical.
- `pnpm --dir v2 --filter desktop test:spikes`: **PASS (exit `0`)** — S1 (`offline_fallback`, `99` ticks, `restartExport=true`), S2 (`10,000×64KB`, `p50=0.4 ms`, `p99=1.1 ms`, columnar `270.1 KB` parse `p50=0.7 ms` `p99=1.1 ms`, `cancel=0.3 ms`, `crashRestartCount=1`, `0` V8 cage errors). Release native addons re-staged immediately afterward (`stage-native.mjs --release`, `napi-sim.node = 21,091,840 B`).

---

## 7. Remaining Optional Check & Human-Only Manual Sign-Offs

### Pre-Audit Mechanical Cleanup
1. **RESOLVED:** `cargo fmt --all` applied inside `v2/` across the 7 Lane 5R-A/5R-B Rust files; `python -I v2/tools/v2_check.py --ci --json` (no `ALLOW_LOCK_EDIT`) now reports **`11/11` PASS** (see §6).

### Optional Local Check
2. Install Playwright Firefox/WebKit binaries (`pnpm --dir v2/apps/web exec playwright install firefox webkit`) and re-run `smoke_3browser_wasm.mjs` if full 3-browser local execution is desired before release.

### Human-Only Manual Sign-Off Items (Cannot Be Automated)
1. **Real Windows Unikey / EVKey Live Vietnamese IME Typing:** test Telex/VNI composition, tone-mark replacement, backspace, paste, and `Esc` blur-first behavior in `character_finder` and `title_new_game` on both Desktop Electron and Web.
2. **Real Steam Client Overlay & Steam Deck Test:** launch under an active Steam client (`AppId` configured, no `steam_appid.txt`), confirm live `steam_api64.dll` initialization, Shift+Tab overlay toggle, Steam Input (~14 actions), achievement unlock, and live Steam Cloud SHA-256 pre-exit verification/upload.
3. **Final Cutover Approval:** review refreshed [v2-vs-v1-comparison-report.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/v2-vs-v1-comparison-report.md) + Blind Opus / `Neon (High)` Final Cutover Audit before tagging `legacy-godot-4.7.1-final`.
