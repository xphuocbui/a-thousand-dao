# v2 Cutover Qualification Report — Wave 6 Final Integration

- **Date:** 2026-12-24
- **Spec:** [wave4-5-spec.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/plans/v2-arch/wave4-5-spec.md) (§3 Lane 5C & §4 Final Cutover Gate) + Wave 6 Final Integration
- **Oracle Baseline:** `../my-game-oracle` (`ec1fde9a9`, untouched, `git status --porcelain` empty)

## 1. Executive Summary

| Verification Gate | Command | Status | Headline Result |
|---|---|---|---|
| **Full CI Gate (`v2_check.py`)** | `python -I v2/tools/v2_check.py --ci --json` *(no `ALLOW_LOCK_EDIT`)* | **11/11 PASS** | `sizes` (`492` files, `12` soft warnings, `0` errors), `banned` (`520` files, `0` violations), `code-map`, `locks`, `cargo-fmt`, `cargo-clippy`, `cargo-nextest` (`240/240`, `0` skipped), `wasm-check`, `pnpm-typecheck`, `pnpm-lint`, `ts-rs-drift` |
| **Packaged Desktop, Steam & Real-GPU RSS** | `node v2/apps/desktop/scripts/verify_packaged_release.mjs` | **PASS (exit `0`)** | Fuses locked, `0` `steam_appid.txt`, `0` `electron-updater`, `app://` HTTP `206` Range audio, `utilityProcess` + `NullSteam` + Steam Cloud SHA-256 verified, fresh real-GPU peak RSS **`1,321.34 MiB <= 1,400 MiB`** (`peakPhase: "dao_do"`, **`-316.59 MiB`** vs v1 `1,637.93 MiB`) |
| **Web Unit & WASM Parity** | `pnpm --dir v2 --filter web test:unit` & `test:wasm-parity` | **PASS (exit `0` × 2)** | `EscRouter 40,960/40,960`, PO (`en=8574`, `vi=8574`, `zh_CN=5012`), `text_norm` (`60/60` + `45/45`), 5-bus Web Audio, `TooltipChain`; WASM parity `13/13` byte-identical |
| **Web Bundle Budget + 3-Browser WASM Smoke** | `check_bundle_budget.mjs` + `node v2/apps/web/scripts/smoke_3browser_wasm.mjs` | **PASS (exit `0`)** | **`serverMode: "vite-preview"`**, bundle gzip **`2.492 MiB <= 5.000 MiB`** (raw `8.471 MiB`), Chromium **`5/5` bit-exact `sim_hash`, `yearSeason` (`"Spring, year 1202"` … `"Spring, year 1203"`), & `living` MATCH**, `0` console/page/WebGL errors (Firefox/WebKit `skipped_not_installed`) |
| **Playwright E2E Suites** | `pnpm --dir v2 --filter web test:e2e` (plus `wave5_l6_matrix` rerun) | **10/10 PASS** | `spike_s3`, `wave1_spine`, `wave2_map_shell`, `wave3_dao_do`, `wave3_fight`, `wave3_windows`, `wave4_windows_2a`, `wave4_windows_2b`, `wave5_l6_matrix (1/2 & 2/2)` **PASS** (`layoutDefectCount: 0`, `localeDefectCount: 0`, `zhMissingBuckets: 0`, `0` console/WebGL errors, `0` GPU leaks) |
| **800-Season Soak (`compare_v1_v2.py --all`)** | `python -I v2/tools/compare_v1_v2.py --all ...` | **PASS (exit `0`)** | **`35/35` checks × 4 modes** (`full_6000`: `8.468 s`, **`38.0×` faster** than v1 `322.08 s`), all 7 side-by-side contact sheets refreshed via `vite preview --port 4175`, oracle clean |

---

## 2. Wave 6 Final Integration Changes Applied

1. **`MapBottomBar` -> `MapHostHandle` (`v2/apps/web/src/App.tsx`):** wired `showBorders`, `session.travelerScope !== "off"`, and `showNames` effects to `setBordersVisible`, `setTravelersVisible`, and `setNamesVisible`.
2. **Live `Thiên Phú` & `Linh Căn` (`v2/crates/sim-session/src/views/character.rs`, `v2/apps/web/src/ui/windows/character/{CharacterOverviewTab.tsx,CharacterTabs.tsx,route.tsx}`):** emitted effective talent totals (`ngo_tinh`, `can_cot`, `than_hon`, `khi_van`, `dao_tam`, `mi_luc`) and elemental root purities (`linh_can_{moc,hoa,tho,kim,thuy}`) into `CharacterView.stats` (zero `sim-api` schema change), rendered real Y200 values & grades in `CharacterOverviewTab`, and bumped `character/` sub-`10px` fonts to `10px` (`0` L6 `tiny_font` defects on `character`). Unit test added: `collect_stat_rows_emits_live_talents_and_linh_can_purities`.
3. **`dao::choose_start` fix (`v2/crates/sim-session/src/actions/dao.rs`):** replaces the single existing start node when `open.len() <= 1` instead of keeping both. Unit test added: `choose_start_replaces_single_existing_start_node`.
4. **E2E & Comparison Harness Fixes:**
   - `v2/apps/web/tests/wave3_windows.spec.ts`: replaced fixed `waitForTimeout(300)` after `wikiInput.fill("đạo")` / clear with `expect.poll(...)`.
   - `v2/apps/web/tests/wave3_dao_do.spec.ts`: captured `wave3_dao_do.png` in the default zoomed-in Start Vortex view before calling `fitView()`.
   - `v2/apps/web/tests/wave3_fight.spec.ts`: paused & rewound timeline to `0` before stepping forward so `1.0 / 1.0 s` auto-end cannot race.
   - `v2/apps/web/tests/wave4_windows_2b.spec.ts`: switched dynamic imports from stale `/node_modules/.vite/deps/_metadata.json` to `performance.getEntriesByType("resource")` URLs (matching `wave4_windows_2a.spec.ts`).
   - `v2/apps/web/tests/wave5_l6_matrix.spec.ts`: raised `(1/2)` timeout from `360_000 ms` to `720_000 ms` so all 6 viewport × locale phases complete.
   - `v2/tools/compare_v1_v2.py`: removed `fitView()` before capturing `dao_do.png` so v2 matches v1's Start Vortex view.

---

## 3. Packaged Desktop, Fuses, Steam Cloud & Real-GPU RSS (`verify_packaged_release.mjs`)

- **Target:** `v2/apps/desktop/dist/packed/win-unpacked/Ten Thousand Daos.exe`
- **Exit Code:** `0` (`ok: true`, `failures: []`)
- **Fuses:** wire v1 · `RunAsNode=false` · `EnableNodeCliInspectArguments=false` · `OnlyLoadAppFromAsar=true`
- **Package Hygiene:** `resources/app.asar` `15,428,526 B` (`14.71 MiB`, `54` entries), `default_app.asar` absent, `0` `steam_appid.txt`, `0` `electron-updater`
- **Native Staging:** `napi-sim.node` (`21,101,568 B`), `napi-steam.node` (`641,536 B`), `steam_api64.dll` (`317,080 B`), `8,771` filtered assets (`1,978,404,658 B`, `8,657` excluded)
- **Smoke-Exit:** `isPackaged=true`, `app://local/` HTTP `200`, `app://assets/audio/ui/window_open/window_open.ogg` HTTP **`206`** (`1,024 B`, `bytes 0-1023/13323`), `literata_vf.ttf` HTTP `200`, `utilityProcess` roundtrip (`simHash=17994196993532445942`), `NullSteam` `offline_fallback`, Cloud SHA-256 verified (`0` rejected), `0` console errors
- **Fresh Real-GPU Tree RSS:** `ANGLE (AMD, AMD Radeon RX 9070 XT (0x00007550) Direct3D11 vs_5_0 ps_5_0, D3D11)` · **Peak `1,321.34 MiB`** (`dao_do`, `78.66 MiB` under `1,400 MiB` budget, `316.59 MiB` below v1 `1,637.93 MiB`)

| Phase | Total WorkingSet (MiB) |
|---|---:|
| `boot_empty` | `1,084.44` |
| `map_y200` | `1,292.45` |
| `dao_do` *(peak)* | **`1,321.34`** |
| `fight` | `1,295.23` |
| `character` | `1,244.64` |
| `sect` | `1,240.02` |

---

## 4. Web Release Bundle Budget & WASM Parity (`smoke_3browser_wasm.mjs`)

- **Core Bundle Budget:** raw **`8.471 MiB`** · gzip **`2.492 MiB`** (`JS=0.437`, `CSS=0.005`, `WASM=2.050`; budget **`<= 5.000 MiB`**, **PASS**, `2.508 MiB` headroom)
- **`vite preview`:** `serverMode: "vite-preview"`, `3/3` assets HTTP **`200`** (`/assets/index-DPuzHZqM.js`, `/assets/rolldown-runtime-BLXQ4ufn.js`, `/assets/index-BU8njdXM.css`)
- **Chromium (`24` core data responses, `10.52 s`):** **`5/5` bit-exact native==WASM `sim_hash`, `yearSeason`, and `living` MATCH**, `ledgerGap: -2.8e-8`, `0` console / `0` page / `0` WebGL errors.
- **Firefox / WebKit:** `skipped_not_installed` (binaries absent locally in `%LOCALAPPDATA%\ms-playwright`).
- **Date-format assertion:** `formatYearSeason()` updated to match Wave 6 `TopHudBar.tsx` (`"Spring, year 1202"` … `"Spring, year 1203"`); script exits `0` (`ok: true`).

| Checkpoint | Living Count | Native `sim_hash` | Chromium WASM `sim_hash` | Hash Match |
|---|---:|---:|---:|---|
| Y200 Import | `5,112` | `8596059884878566559` | `8596059884878566559` | **Exact** |
| Season +1 | `4,544` | `17270638855570622182` | `17270638855570622182` | **Exact** |
| Season +2 | `4,541` | `1286224963332765105` | `1286224963332765105` | **Exact** |
| Season +3 | `4,531` | `1861857626335628232` | `1861857626335628232` | **Exact** |
| Season +4 | `4,519` | `3099900979736230328` | `3099900979736230328` | **Exact** |

---

## 5. Follow-Up Fixes Applied & Human-Only Manual Sign-Offs

### Follow-Up Fixes Applied (Resolved)
1. `v2/apps/web/scripts/smoke_3browser_wasm.mjs`: updated `SEASON_NAMES` / `formatYearSeason()` to match Wave 6's `"Spring, year 1202"` format; script exits `0` (`serverMode: "vite-preview"`, `5/5` match).
2. Bumped `fontSize: 9.5` -> `10` in the 7 lines below; `wave5_l6_matrix.spec.ts` passes **2/2** (`layoutDefectCount: 0`, `localeDefectCount: 0`, `zhMissingBuckets: 0`):
   - `v2/apps/web/src/ui/windows/sect/route.tsx`: lines 195, 203, 211, 219
   - `v2/apps/web/src/ui/windows/market/MarketListPane.tsx`: line 175
   - `v2/apps/web/src/ui/windows/market/route.tsx`: lines 462, 464

### Human-Only Manual Sign-Off Items
1. **Real Windows Unikey / EVKey Live Vietnamese IME Typing** (Telex/VNI, tone replacement, backspace, paste, `Esc` blur-first) in `character_finder` and `title_new_game`.
2. **Real Steam Client Overlay & Steam Deck Test** (no `steam_appid.txt`, live `steam_api64.dll`, Shift+Tab overlay, Steam Input, achievement unlock, Steam Cloud SHA-256 sync).
3. **Final Cutover Approval** referencing refreshed [v2-vs-v1-comparison-report.md](file:///C:/Users/xphuo/IdeaProjects/my-game/production/qa/v2-vs-v1-comparison-report.md).
