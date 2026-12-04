# Story 003: Native World Core Bounds Safety, Atomic Bake & Thread-Safe Dispatch

> **Epic**: Code Review Remediation (`code-review-remediation`)
> **Status**: Done
> **Layer**: Feature
> **Type**: Logic
> **Estimate**: M (0.5 / 1.0 / 1.5 d)
> **Manifest Version**: 2026-12-02
> **Last Updated**: 2026-12-04

## Context

**GDD**: `design/gdd/living-world-tick.md`, `design/gdd/world-database.md`, `design/gdd/travel-map.md`, `design/gdd/dao-do.md`
**Requirement**: `TR-world-002`, `TR-world-003`, `TR-sim-001`, `TR-travel-001`, `TR-dao-002`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0014: World Scale, Tick Order, and Simulation Budget`, `ADR-0015: The Native Fight Core (C++ GDExtension)` (standalone GDExtension & `ClassDB`-only discovery conventions)
**ADR Decision Summary**: Routes all native world-simulation kernels (`NativeWorldGeo`, `WorldSimCore`, `NativeDaoDoTree`) through `WorldSimBackend` via `ClassDB`-only discovery in standalone `native/world_core/`, preserving 100% bit-identical GDScript oracle parity (`WORLD_SIM_FORCE_GDSCRIPT=1` / `WorldSimBackend.force_gdscript = true`), strict IEEE `-ffp-contract=off` float determinism, zero MinGW runtime DLL imports, and safe memory/concurrency invariants across all native and grid boundary code.
**ADR Version**: `ADR-0014`: `2026-12-02`; `ADR-0015`: `2026-12-02`

**Engine**: Godot 4.7.1 | **Risk**: MEDIUM
**Engine Notes**: `native/world_core/` compiles against prebuilt `native/godot-cpp` (`api_version=4.7`, `bin/world_core.gdextension` `compatibility_minimum = "4.7"`, `reloadable = false`) with `-ffp-contract=off` and static MinGW C++ runtime (`0` MinGW runtime DLL imports). `GDExtensionManager.load_extension()` mutates global `ClassDB` and must not race across threads or run concurrently from `BackgroundCall` worker threads.

**Control Manifest Rules (this layer)**:
- Required: Route all `world_core` calls exclusively through `WorldSimBackend` via `ClassDB.class_exists(...)` / `ClassDB.instantiate(...)`; keep `native/world_core/` strictly separate from `native/fight_core/`; preserve 100% bit-identical GDScript oracle parity under `WorldSimBackend.force_gdscript = true` and `WORLD_SIM_FORCE_GDSCRIPT=1`; validate all indirect indices and buffer sizes at the native/binary boundary without C++ exceptions or UB; synchronize shared GDExtension scratch buffers and extension loading safely.
- Forbidden: Never name `NativeWorldGeo`, `WorldSimCore`, or `NativeDaoDoTree` directly as GDScript identifiers; never touch `native/fight_core/` for world-sim changes; never throw C++ exceptions or compile with `-ffast-math` / FMA contraction; never rebuild Windows DLLs while Godot tests are running; never regress `WorldTicker.tick()` (`<= 150 ms` mean, `<= 250 ms` p99).
- Guardrail: `WorldTicker.tick()` stays `<= 150 ms` mean / `<= 250 ms` p99 (baseline `72.75 ms` mean in `editor_debug`); `NativeDaoDoTree.path_to` stays `~11.65 us/call` and `sum_plain_mods` `~12.84 us/NPC` with `0` native-vs-GDScript diffs.

---

## Acceptance Criteria

*From full-codebase code review (`lane3.md` §2.2, §2.3, §2.4, §2.5, §2.9, §2.10, §5.3; `engine.md` Finding #3) and `ADR-0014` / `ADR-0015`:*

- [x] **Indirect Index Bounds Hardened Across `world_core` Kernels (`ADR-0014`, `ADR-0015`)**: `WorldSimCore::step_money_npcs` (`world_sim_core.cpp` / `world_money_solver.hpp`), `WorldSimCore::step_sect_attitudes` (`world_sim_core.cpp` / `world_misc_solver.hpp`), and `NativeWorldGeo::set_event_seed` (`world_sim_core.cpp` / `world_geo_solver.hpp`) validate all indirect index bounds, negative sizes, and null buffer preconditions before dereferencing; out-of-range or mismatched inputs fail cleanly without OOB reads/writes or null-pointer dereference.
- [x] **Atomic `NativeDaoDoTree::bake` & `ContinentGrid` Bounds/Atomicity (`ADR-0014`, `TR-travel-001`, `TR-dao-002`)**: `NativeDaoDoTree::bake` (`world_sim_core.cpp`) constructs and validates the full `wc::DaoDoTreeData` in a local staging object before swapping into `this->tree` (leaving prior baked state intact on any validation error, matching `NativeWorldGeo::bake`); `ContinentGrid._read()` (`continent_grid.gd`) validates `comp_len >= 0`, `raw_len >= 0`, and `at + comp_len <= buf.size()` before slicing/decompressing; and `ContinentGrid.load_qi()` (`continent_grid.gd`) validates dimensions before overwriting `width`, `height`, or `_layers`.
- [x] **Thread-Safe `WorldSimBackend` Extension Loading & Shared Scratch Buffer Isolation (`ADR-0014`, `ADR-0015`)**: `WorldSimBackend._ensure_extension_loaded()` (`world_sim_backend.gd`) synchronizes `_load_attempted` and extension loading strictly under `_mutex` (avoiding unlocked off-thread `GDExtensionManager.load_extension()` races), and shared mutable scratch/output members on `WorldSimCore` (`world_sim_core.h`), `NativeDaoDoTree` (`world_sim_core.h`), and `NativeWorldGeo` (`world_sim_core.h`) are protected against concurrent access (via `std::atomic_flag` + RAII stack-local fallback on contention and `std::shared_mutex`), eliminating C++ data races/UB under concurrent callers.
- [x] **`world_core` DLL Rebuilt, Parity Preserved & Adversarial Tests Passing (`TR-sim-001`)**: `native/world_core` rebuilt cleanly (`template_debug` + `template_release`) with `0` MinGW runtime DLL imports, `native/world_core/test_smoke.cpp` passes (exit code `0`); GdUnit4 suites & `WORLD_SIM_FORCE_GDSCRIPT=1` parity checks queued for Wave 1 Godot barrier.

---

## Implementation Notes

- **C++17 Indirect Index Validation:**
  - **`step_money_npcs` (`world_sim_core.cpp:734-740` & `world_money_solver.hpp:167, 171-178, 212-213, 240-245, 264-287, 310-312`):**
    - Validate `n_sects >= 0`, `n_markets >= 0`, and array length invariants before entering `wc::solve_money_npcs`.
    - Inside/before solver, guard every indirect index:
      - `soa_s5[i]`: `0 <= s5 && s5 < sect_pay_1_len` (when `s5 >= 0`).
      - `si = soa_sect[i]`: check `0 <= si && si < n_sects` before indexing `out.insolvent_left[si]` / `out.insolvent_paid[si]` (especially in the `sp_v < 0.0` branch where `si` could be `-1`).
      - `rl = soa_rl[i]`: check `0 <= rl && rl < stip_cash_len` (currently `5`).
      - `mi`: check `0 <= mi && mi < n_markets` (not only `mi >= 0`) before indexing `out.m_turnover[mi]`, `m_burned[mi]`, `m_comm_left[mi]`.
      - `fidx`: check `0 <= fidx && fidx < n_markets * 5` before indexing `out.m_fill_sum[fidx]` / `out.m_fill_n[fidx]`.
    - On invalid input at the `world_sim_core.cpp` entry point, return an empty/error `Dictionary` (matching existing error conventions) so GDScript cleanly detects failure instead of triggering UB.
  - **`step_sect_attitudes` (`world_sim_core.cpp:1207-1238` & `world_misc_solver.hpp:141-149`):**
    - Validate `g_n >= 0`, `borders_mat.size() >= g_n * g_n` (using `int64_t` multiplication to avoid overflow), and verify every non-negative `great_gidx[i]` satisfies `great_gidx[i] < g_n` (and `in.borders_mat != nullptr` whenever `g_n > 0`) before indexing `in.borders_mat[gi * g_n + gj]`.
  - **`NativeWorldGeo::set_event_seed` (`world_sim_core.cpp:475-477` & `world_geo_solver.hpp:235-236`):**
    - Validate `topo.baked` and `prov_ids.size() == topo.n_provs` before mutating `topo.prov_hash_prefix` (return `false` / log error on mismatch without mutating `topo.prov_hash_prefix`), and defensively check `i < static_cast<int>(topo.prov_hash_prefix.size())` in `world_geo_solver.hpp:235-236`.
- **Atomic `NativeDaoDoTree::bake` (`world_sim_core.cpp:1618-1724`):**
  - Mirror `NativeWorldGeo::bake` (`world_sim_core.cpp:209, 470`): populate `wc::DaoDoTreeData next_tree;`, perform all offset/length/monotonicity validations (`grant_off`, `mod_off`, edges, nodes), and only on full success assign `this->tree = std::move(next_tree);` (under the tree's concurrency guard) and return `true`.
- **Concurrency Hardening (`world_sim_core.h:56-139` & `world_sim_backend.gd:24-65`):**
  - **Recommended zero-overhead pattern for `NativeDaoDoTree` (`path_scratch`, `mod_scratch`, `mod_out`, `path_out`):** Use `std::atomic_flag busy = ATOMIC_FLAG_INIT;` + RAII guard that reuses the member scratch buffers on the uncontended fast path (`0` heap allocations in single-threaded tick) and falls back to stack-local scratch structs on rare contention — identical to the proven pattern in `native/fight_core/src/dao_do_allocator.cpp:697-708`! For `bake()` vs read concurrency, guard `tree` swaps cleanly (or use a `std::shared_mutex` / `std::mutex` where `bake()` takes exclusive ownership).
  - **For `WorldSimCore` (`money_out`, `miss_out`, `econ_out`, etc.):** Apply the same `std::atomic_flag` + RAII stack-local fallback (or `std::mutex`) so concurrent invocations on the shared `_core` handle can never race on member `std::vector` outputs while keeping the uncontended single-threaded tick allocation-free.
  - **For `WorldSimBackend._ensure_extension_loaded()` (`world_sim_backend.gd:24-65`):** Lock `_mutex` around `_load_attempted` checks/writes and `GDExtensionManager.load_extension(_EXTENSION_PATH)`. Because `GDExtensionManager.load_extension()` mutates `ClassDB` (main-thread-sensitive in Godot), ensure eager load on the main thread when available (or check `OS.get_thread_caller_id() == OS.get_main_thread_id()` before calling `GDExtensionManager.load_extension()`, logging cleanly if a worker thread encounters an unloaded extension rather than mutating `ClassDB` off-thread).
- **`ContinentGrid` Bounds & Atomicity (`continent_grid.gd:57-61, 156`):**
  - In `_read()` (`L156`), verify `comp_len >= 0`, `raw_len >= 0`, and `at + comp_len <= buf.size()` before `buf.slice(at, at + comp_len).decompress(raw_len, ...)`, and reject decompression if `out.size() != raw_len`.
  - In `load_qi()` (`L57-61`), read into local variables and check dimension compatibility against `width`/`height` *before* assigning `width`, `height`, or `_layers` so a failed `load_qi()` leaves the existing grid completely intact.
- **Rebuild Hygiene:**
  - Rebuild `native/world_core/` (ensure no Godot processes hold the Windows DLL open), run `native/world_core/test_smoke.cpp`, verify `0` MinGW runtime DLL imports, and run `world_core_native_parity_test.gd` both with native enabled and under `WORLD_SIM_FORCE_GDSCRIPT=1`.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- `production/epics/code-review-remediation/story-001-foundation-layering-and-profile-store-hardening.md`: `WorldDB.evict_all_caches()` DIP inversion and `MapChange` cache eviction.
- `production/epics/code-review-remediation/story-002-native-fight-core-memory-safety-and-parity.md`: `native/fight_core/` C++17 fixes.
- `production/epics/code-review-remediation/story-005-world-conservation-abode-and-economy-fixes.md`: `CaveAbode.npc_season()` `PackedByteArray` COW fix and economy/world gameplay fixes.
- Hardcoded 5-realm (`0..4`) stride refactor in `world_people_solver.hpp` / `world_money_solver.hpp` (`ADR-0013` drift) and `WorldTicker` S2 multi-segment error handling / `DaoWay` / `TalentPlace` cache cleanups (handled in subsequent World/ADR-drift stories).

---

## Files

*Planned code, native, and test files:*

- `native/world_core/src/world_sim_core.h` (modify — add `std::atomic_flag` / mutex synchronization for shared scratch/output buffers on `WorldSimCore` and `NativeDaoDoTree` at L56-139)
- `native/world_core/src/world_sim_core.cpp` (modify — bounds validation in `step_money_npcs` L734-740, `step_sect_attitudes` L1207-1238, `set_event_seed` L475-477; atomic staging in `NativeDaoDoTree::bake` L1618-1724; scratch-buffer concurrency guards)
- `native/world_core/src/world_money_solver.hpp` (modify — defensive indirect-index bounds checks at L167, 171-178, 212-213, 240-245, 264-287, 310-312)
- `native/world_core/src/world_misc_solver.hpp` (modify — `g_n`, `borders_mat != nullptr`, and `great_gidx[i] < g_n` guards at L141-149)
- `native/world_core/src/world_geo_solver.hpp` (modify — `prov_hash_prefix` bounds guard at L235-236)
- `src/gameplay/world/world_sim_backend.gd` (modify — synchronize `_ensure_extension_loaded()` & `_load_attempted` under `_mutex` at L24-65)
- `src/gameplay/world/continent_grid.gd` (modify — `_read()` slice/decompress bounds check at L156; atomic `load_qi()` validation before mutation at L57-61)
- `bin/windows/libworld_core*.dll` (rebuilt binary)
- `native/world_core/test_smoke.cpp` (modify — add C++ adversarial OOB, null-buffer, atomic-bake, and concurrent scratch-buffer tests)
- `tests/unit/world/world_core_bounds_and_safety_test.gd` (new — GdUnit4 adversarial OOB/bounds, `NativeDaoDoTree::bake` atomicity, `ContinentGrid` truncated/mismatched load, and concurrent `WorldSimBackend` / `NativeDaoDoTree` tests)

---

## QA Test Cases

*Automated test specs (Logic):*

- **AC-1**: Adversarial indirect-index & null-buffer rejection in `world_core`
  - Given: A live `WorldSimCore` and baked `NativeWorldGeo` via `WorldSimBackend`.
  - When: Calling (a) `step_money_npcs` with `soa_s5[i] = -1` / `>= n_sects*5`, `soa_sect[i] = -1` (with `sp_v < 0.0`) / `>= n_sects`, `soa_rl[i] = 99`, and `mi = n_markets`; (b) `step_sect_attitudes` with `g_n = 0` (`borders_mat = []`) and `great_gidx = [0]`, and with `great_gidx = [g_n]`; and (c) `NativeWorldGeo.set_event_seed()` with `prov_ids.size() != topo.n_provs`.
  - Then: Every adversarial call returns cleanly with a failure/empty result (zero crash, zero heap corruption, zero mutation of `topo.prov_hash_prefix` on mismatch).
  - Edge cases: `g_n = -1`, empty arrays (`0` NPCs / `0` sects / `0` markets), and valid boundary indices (`n_sects - 1`, `n_markets - 1`, `g_n - 1`) all behave cleanly.
- **AC-2**: Atomic `NativeDaoDoTree::bake` & `ContinentGrid` bounds/atomicity
  - Given: A validly baked `NativeDaoDoTree` and a validly loaded `ContinentGrid` (`width = W`, `height = H`).
  - When: (a) Calling `NativeDaoDoTree.bake()` with malformed `grant_off` / `mod_off` (out of range or non-monotonic); (b) calling `ContinentGrid._read()` on a truncated binary header where `at + comp_len > buf.size()`; and (c) calling `ContinentGrid.load_qi()` with a mismatched-dimension file.
  - Then: (a) `bake()` returns `false` and subsequent `path_to()`/`sum_plain_mods()` calls still return exact results from the prior valid bake; (b) `_read()` fails cleanly without OOB crash; and (c) `load_qi()` returns error while preserving the prior `width`, `height`, and `_layers`.
  - Edge cases: `comp_len < 0`, `raw_len < 0`, and corrupted zlib payload whose decompressed size `!= raw_len`.
- **AC-3**: Thread-safe `WorldSimBackend` loading & concurrent scratch-buffer isolation
  - Given: Multiple worker threads concurrently invoking `WorldSimBackend.is_native_available()`, `WorldSimBackend.get_core()`, and `NativeDaoDoTree.path_to()` / `sum_plain_mods()` on a shared `DaoDoTree` instance.
  - When: Running concurrent multi-thread loops (both in C++ `test_smoke.cpp` and GdUnit4).
  - Then: Zero data races, zero corrupted output vectors, and exact parity with single-threaded golden outputs; `world_core_native_parity_test.gd` passes bit-identically against `WORLD_SIM_FORCE_GDSCRIPT=1`.
  - Edge cases: `WorldSimBackend.force_gdscript = true` fallback remains 100% functional and bit-identical.

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- C++ native smoke & adversarial suite: compile & run `native/world_core/test_smoke.cpp` (exit code `0`, `0` failures)
- Automated GdUnit4 suites: `python -I tools/run-tests-balanced.py tests/unit/world/world_core_bounds_and_safety_test.gd tests/unit/world/world_core_native_parity_test.gd tests/unit/core/core_and_world_native_bugfixes_test.gd tests/unit/dao_do` (exit code `0`, `0` failures, `0` orphans)
- GDScript oracle parity check with `WORLD_SIM_FORCE_GDSCRIPT=1`
- DLL import check confirming `0` MinGW runtime DLL imports on `bin/windows/libworld_core*.dll`

**Status**: [x] C++ native suite, DLL checks & Story 010 GdUnit4 / `WORLD_SIM_FORCE_GDSCRIPT=1` parity gate passed (2026-12-04; see `production/qa/code-review-remediation-gate.md`)
  - `native/world_core/test_smoke.cpp` compiled (`-std=c++17 -fno-exceptions -ffp-contract=off -Wall -Wextra -Werror -O2`) and passed (`0` failures, exit code `0`)
  - `bin/windows/world_core.windows.template_debug.x86_64.dll` & `bin/windows/world_core.windows.template_release.x86_64.dll` rebuilt cleanly; `objdump -p` verified `0` MinGW runtime DLL imports (only `KERNEL32.dll` and Windows UCRT `api-ms-win-crt-*`)

---

## Dependencies

- Depends on: None (independent of `story-001`, though coordinates with `story-001` on `WorldDB` cache eviction if both touch `world_sim_backend.gd`)
- Unlocks: Clean thread-safe `world_core` foundation for `production/epics/code-review-remediation/story-005-world-conservation-abode-and-economy-fixes.md`
