# ADR-0015: The Native Fight Core (C++ GDExtension)

## Status
Accepted (approved by user 2026-12-01; spike verdict **GO**, `prototypes/native-fight-spike/RESULTS.md`; **Amended 2026-12-01 — Single-Engine Collapse: Stages 1 & 2 Complete; Tier 1 Native Batching, Đạo Đồ Allocator & Direct Build Compiler Complete**)

## Date
2026-12-01

## Last Verified
2026-12-02 (Tier 1 `fight_core` verified 2026-12-01 after full C++17 port `f21e384d`, OQ3 budgets `61821534`, Single-Engine Collapse Stages 1 & 2, and Tier 1 Native C++ Optimizations: `native/fight_core/src/` hosts scoped per-call `std::thread` batching (`rating_batch.hpp`, `NativeLadder`, `NativeBatchCancel`), native Đạo Đồ allocator (`DaoDoAllocator`, `NativeDaoDoGraph`, `NativeDaoDoConfig`), and direct build compilation (`NativeLibrary`, `FightCore.compile_build_file()`, `build_compiler.hpp`) with `"rating_workers": 0` default across all 3 Windows DLLs at 0 MinGW runtime DLL imports, `test_engine.py`, `parity_export.py --check --quick`, and 371-case `tools/run-tests-balanced.py`; **2026-12-02 cross-reference:** `native/fight_core/` left completely untouched by Tier 2B/2C, which added separate standalone `native/world_core/` (`bin/world_core.gdextension`) reusing prebuilt `native/godot-cpp` and ADR-0015's `ClassDB`-only adapter pattern via `WorldSimBackend`, plus `TestFixtures.cached_session()`/`cached_world()` and `tools/run-tests-balanced.py` `--prune-stale` / `max_unknown_per_bucket = 1`)

## Decision Makers
The user (2026-11-30: commission the C++ GDExtension port of the fight core for the ×10 goal, keeping the game's spirit
and every Effect's logic identical without requiring bit-identity; 2026-12-01: accept ADR-0015 and the ADR-0001
amendment, and rule on Open Questions OQ1–OQ3), with the assistant drafting.

## Summary
Rating fights (ADR-0003) cost 52.95 ms each after identical-results GDScript tuning (`bf3928c57`) and ~48.0 ms after
Option B+A (`d8c2871ea`), and the user wants to run more of them. This ADR moves the fight core (`Fight`,
`FighterState`, `EffectRunner`, `DefencePath`, `StackMath`, `CombatConstants`) into a C++ GDExtension built with
godot-cpp `10.0.0-stable` (`api_version=4.7`). The rest of the game reaches it through one call a fight via
`FightBackend`, and the GDScript engine stays as the oracle and as an automatic fallback, held to the Python sim parity
bar (`tests/parity`), paired fight-by-fight comparison against GDScript per port slice on the same seeds, and a
statistical bar against GDScript. The Effect-free spike passed **GO** on 2026-12-01 at **366.8×** in a release export
(**430.9×** in editor headless), **9/9** exact Python parity within `2.3e-13`, and **1,700/1,700** paired fights
identical to GDScript.

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.7 (4.7.1 installed) |
| **Domain** | Core (scripting: native GDExtension; no scene, physics, rendering or UI) |
| **Layer** | Core |
| **Knowledge Risk** | HIGH: GDExtension and godot-cpp v10 are past the LLM cutoff and were not covered by `docs/engine-reference/godot/`; godot-cpp changed its versioning in v10 (`production/drafts/godot-cpp-4.7-notes.md`, section 1) |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`, `breaking-changes.md` (no GDExtension entries that matter); `production/drafts/godot-cpp-4.7-notes.md` (godot-cpp README, `tools/*.py` at `10.0.0-stable`; godot-docs `4.7` `gdextension_file.rst`; Godot `4.7.1-stable` sources for the loader, Windows library loading, export and `RandomPCG`); `prototypes/native-fight-spike/RESULTS.md` (2026-12-01 empirical spike) |
| **Post-Cutoff APIs Used** | godot-cpp `10.0.0-stable` with `api_version=4.7` (`.gdextension` `compatibility_minimum = "4.7"`). The core uses no engine API in the fight loop; at the boundary only `RefCounted`, `Packed*Array`, `Dictionary`, `Array` and `ClassDB` registration |
| **Verification Required** | (1) Release export places `fight_core.windows.template_release.x86_64.dll` beside the `.exe` and loads it — **VERIFIED (2026-12-01, `prototypes/native-fight-spike/RESULTS.md`)**. (2) Child worker processes launched with `--headless` load the same DLL in the release export — **VERIFIED (2026-12-01, spike child `--headless -- --probe` printed `FightCore registered: true`)**. (3) CI's `--import` run writes `.godot/extension_list.cfg` so that the native class exists (**remaining to verify in full port / CI**). (4) The MinGW DLL imports no MinGW runtime DLL (`objdump -p` shows only `KERNEL32.dll` and `api-ms-win-crt-*` UCRT imports) — **VERIFIED (2026-12-01, `prototypes/native-fight-spike/RESULTS.md`)**. (5) A missing DLL falls back to GDScript with a warning and no parse error (**remaining to verify in full port / CI**) |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | ADR-0001 (the engine, its parity suite, and the 2026-12-01 amendment reopening Alternative 1); ADR-0003 (fight-based ratings, worker processes, Fallback Hierarchy) |
| **Enables** | Raising `season_fight_budget`, `worldgen_fight_budget`, and the other fight budgets of `power-rankings.md` at the same wall time **after** the full C++ port lands and real-fight speedup is measured (OQ3 ruling 2026-12-01) |
| **Blocks** | Stories that port fight-core code to C++. It does not block GDScript combat work, which continues on the oracle |
| **Ordering Note** | All pre-port prerequisites have landed: identical-results GDScript tuning (`bf3928c57`, 52.95 ms/fight, 4.46×), the Effect-free native spike (`prototypes/native-fight-spike/RESULTS.md`, **GO**), and Option B+A (`d8c2871ea`, ~48.0 ms/fight, 1.13× further, combat GDDs re-reviewed APPROVED). The full port (Migration Plan step 4) may now proceed |

## Context

### Problem Statement
Power is measured by fights (ADR-0003): about 10,000 a season, more at world generation, and the user wants more,
since more fights give better ratings. The cost of a fight now limits how many can run. Measured over 300 real
same-realm NPC fights (editor binary, headless):

| Engine | ms per fight | Speedup vs baseline |
|---|---|---|
| GDScript baseline (2026-11-30) | 235.99 | 1.00× |
| GDScript identical-results tuning (`bf3928c57`, 2026-12-01) | 52.95 | 4.46× |
| GDScript after Option B+A (`d8c2871ea`, 2026-12-01; combat GDDs re-reviewed APPROVED) | ~48.0 | ~4.92× (1.13× further) |

The remaining cost is the language, not the rules:
- **Call overhead.** A GDScript call costs about 0.3 µs, and `m()` 0.7–1.4 µs, with about 250,000 `m()` calls in a
  heavy fight.
- **String-keyed lookups** in `always_by_key`, `listeners`, the `k.buff`/`k.debuff`/`k.status` tables, `statuses`
  and `counters`.
- **Per-hit Dictionary allocation** for contexts and events, with every float boxed as a Variant.
- **String `match` dispatch** in `EffectRunner.read` and `EffectRunner.run`.
- **O(n) loops over RefCounted `StackBatch` objects**, about 80 ns a batch.

By phase (measured on the 2026-11-30 profile): `act` 62 % (`hit` 47 %) and `pulse` 33 % (the element tick loop 22 %,
trimmed further by Option B+A in `d8c2871ea`). More GDScript tuning removes these one call site at a time; native code
removes them everywhere at once.

### Current State
`src/gameplay/combat/fight/` holds the GDScript engine. The core this ADR moves is ~4,350 lines: `fight.gd`,
`effect_runner.gd`, `fighter_state.gd`, `combat_constants.gd`, `defence_path.gd` and `stack_math.gd`. The compilers and
loaders around it (~2,330 lines: `fighter_compiler.gd`, `build_file_compiler.gd`, `fighter_profile_loader.gd` and
`effect_compiler.gd`) stay in GDScript.

Fights are constructed in two places in `src/`: `CombatService.resolve` (`combat_service.gd`) and `RatingService`
(`rating_service.gd`). They are also constructed in the parity suite, in combat unit test files and in performance
probes. The mechanism tests are white-box: `tests/unit/combat/fight_*_test.gd` (~126 test functions) reach into
`Fight` internals about 1,000 times. They touch `f.a`/`f.b` about 750 times, plus `f.apply_status`, `f.m`, `f.hit`,
`f.act`, `f.add_stacks`, `f.reading`, `f.heal`, `f.pulse` and `_defeat_check`, about 30 entry points in all.

The local native toolchain is installed and verified (2026-12-01): MinGW `g++ 16.2.0` (Scoop), `SCons 4.11.1`
(`python -m SCons`), and `godot-cpp 10.0.0-stable` (`api_version=4.7`). CI runs on `ubuntu-latest`
(`.github/workflows/tests.yml`). `.gitignore` drops `bin/`, `*.dll` and `*.so`.

### Constraints
- **Determinism per seed within one backend and platform** (TR-sim-001, AC-CB-01); identity across platforms is not
  promised (`combat.md` Open Question 15).
- **A counted chance consumes no draw** (TR-sim-002); the draw points stay where they are.
- **No clock, no engine nodes, no global state; runs headless** (TR-combat-001, AC-CB-05). This applies to the C++
  too: no `OS`, `Time` or singleton calls in the core.
- **Results apply in a fixed order** across worker processes, threads and single-threaded runs (ADR-0003 decisions 3
  and 13; AC-PR-52).
- **Data-driven.** Every number still comes from `assets/data` through `CombatConstants` and the compiled profiles;
  no constant is baked into C++.
- **Windows desktop is the only shipped platform for now;** CI is Linux.
- **The user rulings of 2026-11-30 and 2026-12-01:** the native core need not be bit-identical to GDScript, while the
  spirit and every Effect's logic stay the same; the Python sim parity bar stays intact AND each port slice is checked
  against GDScript fight by fight on the same seeds (OQ2).

### Requirements
- At least ×10 faster than the tuned GDScript on the same fights (spike bar cleared at **366.8×** release / **430.9×**
  editor on Effect-free fights; full-port real-fight speedup measured before raising budgets per OQ3).
- One boundary crossing a fight, with no callback into GDScript during a fight.
- The ADR-0001 decision 4 parity bar against the Python sim, paired fight-by-fight checking per slice against GDScript
  on the same seeds, plus a statistical bar against the GDScript engine.
- An automatic fallback to GDScript, and a way to force either backend.
- Works unchanged inside ADR-0003's worker processes and `WorkerThreadPool` threads.

## Decision

1. **Scope.** `Fight`, `FighterState`, `EffectRunner`, `DefencePath`, `StackMath` and `CombatConstants`' runtime
   tables move to C++ as a GDExtension named `fight_core`. These stay GDScript:
   - `FighterCompiler`, `FighterProfileLoader`, `BuildFileCompiler`, `EffectCompiler` and the art compilers;
   - `CombatService`, `RatingService` and the rest of the ranking code;
   - `FightRequest`, `FightResult`, `FighterEnd` and `FightLogRow`.

   Effect validation stays where it is, at load in `EffectCompiler`.

2. **The boundary: one call a fight.**
   - **Constants are packed once.** `NativeConstants` is built once per `CombatConstants` instance (once per data
     load and per worker) and cached on it.
   - **Profiles are packed once.** A `NativeProfile` handle is built once per `FighterProfile` and cached on the
     profile (`FighterProfile.native`). Profiles are immutable (ADR-0001), so the cache never goes stale; a rebuilt
     profile is a new object with no handle. Packing happens where compiling happens: on the main thread in the
     coordinator (ADR-0003 decision 2), and in each worker after it rebuilds its fighters.
   - **One run call.** `FightCore.run(na, nb, nk, seed, order, setup, log_enabled)` runs the whole fight and returns
     one packed result: winner, ending, time, both sides' end values, `fired`, meters, deciding layer, and log rows
     only when `log_enabled`. A GDScript adapter turns that result into `FightResult`, `FighterEnd` and
     `FightLogRow` objects, so callers see the same types as today. `setup` carries `FightRequest`'s `no_heal`, kept
     tags and starting shares.
   - **No callbacks into GDScript during a fight,** and no engine calls inside the core.

3. **Native data design.**
   - **Interned int ids.** Stat and mod keys, elements, statuses, events, dtypes, readables, counters, meters,
     stance states and tags are interned to int ids at pack time. The vocabulary is built from `CombatConstants`
     and the data files, so a new key in data needs no C++ change. There are no String keys in the hot loop.
     Strings exist only at pack and unpack.
   - **Code enums** cover only what the code itself defines: Effect events, action verbs, condition ops, readables
     and filter fields. The packer refuses an unknown name, as the loader does.
   - **Stack batches** are typed structs (element, kind, count, power, applier, start, until), stored per side, per
     kind and per element, with a next expiry kept per element. Counting, ticking and expiring touch only the
     element concerned.
   - **Effects compile to typed structs:** event id, filter (a list of typed field and value tests, with tags as a
     bitmask), conditions, scale, limit, chance, held, and an action list of `{verb enum, typed args}`.
     `read`/`run` dispatch by `switch` on the enum.
   - **Contexts and events** are small structs on the stack (dtype, element, kind, art, source, group, status,
     is_crit, tags), never Dictionaries.
   - **Events go only to listeners.** Each side holds a per-event listener list, and an event with no listener costs
     one array check.
   - **No allocation in the loop.** Each fight owns its storage, sized at start and reused across the fights of one
     worker (or plain per-fight vectors until profiling warrants reuse, as in the spike). There is no global mutable
     state: the core is reentrant, so threads can run fights side by side.
   - **Effect recursion is capped** at the Combat GDD's trigger depth with an explicit counter, as ADR-0001 requires.
     A native stack overflow kills the process.

4. **Design wins carried over from the GDScript tuning.** These are independent of the language and keep their
   meaning:
   - **Always-on mods are presummed per context.** Mods with no conditions and no scale are summed once per key and
     context signature; only conditional or scaled mods are evaluated per read.
   - **Buff and debuff sums are incremental.** An append adds to the running sum; any other change (expiry, steal,
     cleanse, move) drops the sum, and the next read recomputes it.
   - **The cull list is precomputed:** each side's `cull` actions, in Effect and action order, built once a fight.
   - **Events and contexts are built lazily,** only when a listener exists or a mod may read them.
   - **Per-fight tables** hold the tick coefficients and tick dtype per element, stack power per side, element and
     kind, and duration % per side, element and kind.

5. **RNG.** Each fight is deterministic per seed (TR-sim-001), with **the same draw points as the GDScript engine**:
   the order coin at each pulse and each action step, evade, crit, status chances, chance Effects drawn when their
   event fires, and escape rolls. A counted chance draws nothing (TR-sim-002).
   - **Copied PCG32 (verified in spike):** the core copies Godot's `RandomPCG` (`PCG32`, `PCG_DEFAULT_INC_64`,
     `randf` = `ldexp((float)(w2 | 0x80000001), -32 - clz(w1))` with `w1` drawn first). The spike verified it
     reproduces Godot's `RandomNumberGenerator` identically across 16,000 draws over 8 seeds (including negative and
     `> 2^32` seeds) and gave 1,700/1,700 identical paired fights against GDScript.
   - Matching the stream enables per-slice paired fight-by-fight verification (decision 6c / OQ2). The core must never
     call back into a Godot `RandomNumberGenerator` per draw.

6. **The parity standard (incorporating OQ2 ruling 2026-12-01).**
   - **(a) Against the Python sim:** the `tests/parity` bar is unchanged. Every chance-free fixture, run with the
     fixed order, gives the same event rows, every number within `1e-6`, and the same winner and end state. Every
     chancy fixture is within 5 % mean time and 0.05 win share over 1,000 seeds. `combat_parity_test.gd` runs once
     per backend.
   - **(b) Mechanism tests:** every test in `tests/unit/combat/` passes against the native backend. Tests that only
     build profiles and call `run()` take the backend as a parameter. The white-box tests drive a **test probe** that
     both backends implement: field get and set on each side, plus the ~30 entry points the tests call. The probe
     is compiled into the native library only with `DEBUG_ENABLED` (`template_debug`), never into `template_release`.
   - **(c) Paired fight-by-fight check & statistical comparison against GDScript:**
     - **Per-slice paired gate (OQ2):** every port slice is checked fight by fight against GDScript on the same seeds
       in COIN order (matching the spike's paired harness, which hit 1,700/1,700 with 0 differing fights). Any
       differing fight must be investigated and explained before the slice closes.
     - **Full-port statistical check** over 5,000 or more fights per matchup, on a fixed matchup set (same-realm NPC
       pairs at every realm, the typical mirrors, the heavy-Effect builds):

       | Measure | Bar |
       |---|---|
       | Win rate per matchup | within ±2 pp |
       | Mean fight length | within ±3 % |
       | Panel ratings | within ±25 Elo |

       With the same seeds on both backends, report the share of fights with a different winner and investigate any
       matchup above 1 %.
       *Noise note:* for unpaired runs at 5,000 fights, the standard error of a difference in win share near 50 % is
       about 1.0 pp, so ±2 pp is about 2σ, and about 1 matchup in 20 fails by chance. A failing matchup is rerun at
       20,000 fights before it counts as a failure, as ADR-0001 decision 4 did for its seed count.
   - **(d) The GDScript engine stays as the oracle:** it is not deleted, and it keeps its own parity tests.

7. **Backend selection and fallback.**
   - **One selector** decides which engine runs a fight: `FightBackend.run(a, b, k, seed, order, setup, log)` in
     GDScript. `CombatService.resolve` and `RatingService` call it instead of `Fight.new`.
   - **Automatic fallback.** `auto`, the default, selects native when `ClassDB.class_exists(&"FightCore")`, and the
     GDScript `Fight` otherwise. The check is made once per process, with a warning printed when it falls back.
     GDScript never names the native class as an identifier, so a missing DLL cannot cause a parse error.
   - **Forcing a backend:** a project setting `combat/fight_backend` (`auto` / `native` / `gdscript`) and a user
     argument `--fight-backend=<name>`. The argument wins. A forced `native` with no library is an error, not a
     silent fallback.
   - **A failed pack falls back for that fight only.** If the packer refuses a profile, that fight runs in GDScript and
     an error is logged. Packing is deterministic, so this does not break AC-PR-52. A test asserts that every library
     profile and every fixture packs.
   - **Extending ADR-0003's Fallback Hierarchy.** The backend choice sits across the process, thread and main-thread
     tiers: each tier runs whichever backend is selected, and the fallback from native to GDScript applies in each.
   - **No backend hash in rating versions (OQ1):** the backend is NOT hashed into `combat_rankings.json`'s
     `data_version` or `cast_ratings.json`'s `asset_digest`.

8. **Worker processes.** Workers are the same binary, so they load the same library: the DLL beside the `.exe` in an
   export, or `res://bin/windows/` in development.
   - **No recursion:** the core starts no process and touches no environment; the `TTD_RATING_WORKER=1` guard is
     unchanged.
   - **No protocol change beyond one argument:** the coordinator passes its resolved backend as
     `--fight-backend=<name>`, so a whole batch runs on one backend.
   - **A worker that cannot run the named backend refuses its share.** Its share then runs on threads through
     ADR-0003's existing failure path, which keeps AC-PR-52's identical results across worker counts.

9. **Build and CI.**
   - **Toolchain.** `SCons 4.11.1` (`python -m SCons`) plus `godot-cpp` at tag **`10.0.0-stable`** as a git
     submodule, `api_version=4.7`, and `.gdextension` `compatibility_minimum = "4.7"`, `reloadable = false`.
   - **Locally (installed 2026-12-01):** MinGW-w64 `g++ 16.2.0` from Scoop and `SCons 4.11.1`. Build commands:
     `python -m SCons platform=windows target=template_debug use_mingw=yes` and the same with
     `target=template_release`. `use_static_cpp` stays on, so no MinGW runtime DLLs ship (verified via `objdump -p`:
     only `KERNEL32.dll` and UCRT imports). MSVC works without `use_mingw`.
   - **Library names.** `fight_core.windows.template_debug.x86_64.dll` is loaded by the editor binary, headless test
     runs and development workers. `fight_core.windows.template_release.x86_64.dll` is loaded by the release export.
     Timings that decide anything are taken in the release export, as ADR-0001 requires.
   - **CI.** The `godot-gdunit4` job builds the Linux `template_debug` `.so` (gcc on `ubuntu-latest`) before the
     import step. It runs the parity and combat suites on both backends, and it asserts that the native class exists
     when testing the native backend. A `windows-latest` build-only job compiles the DLL to catch Windows-only errors.
   - **Platforms.** Windows desktop is the only shipped platform for now. The Linux `.so` exists only for CI.
   - **No overlapping builds.** Never rebuild while tests or a rating batch run: Windows locks the DLL in every
     non-editor process.

10. **Code location.**
    - `native/fight_core/` holds `SConstruct`, `src/*.cpp|hpp` and a `.gdignore` so Godot does not scan it. (Tier 2B/2C's separate standalone world-simulation GDExtension lives in `native/world_core/` with `bin/world_core.gdextension` and zero touches to `native/fight_core/`, governed by `ADR-0014`.)
    - `native/godot-cpp/` is the submodule, at the pinned `10.0.0-stable` tag (prebuilt static libraries reused by both `fight_core` and `world_core`).
    - `bin/fight_core.gdextension` is committed through a `.gitignore` negation, `!bin/fight_core.gdextension`.
    - `bin/windows/*.dll` and `bin/linux/*.so` are build outputs and are not committed.
    - The GDScript adapter, packer and selector live in `src/gameplay/combat/fight/native/`.
    - Backend-parameterised tests stay in `tests/unit/combat/` and `tests/parity/`. Optional pure C++ unit tests go in
      `native/fight_core/tests/`.
    - `.claude/docs/directory-structure.md` and `.agents/docs/directory-structure.md` record `native/` and `bin/`.
    - `.claude/engines/engines.tsv` and `.agents/engines/engines.tsv` need no change: the code root stays `src/`.

### Architecture Diagram

```
FighterCompiler / FighterProfileLoader (GDScript) ──► FighterProfile ──pack once──► NativeProfile (cached on profile)
CombatConstants (GDScript, from assets/data)      ──pack once──► NativeConstants (cached)
                                                                       │
CombatService.resolve / RatingService ──► FightBackend.run(...) ──auto/native──► FightCore.run(na, nb, nk, seed, ...)
                                               │                                    │  one call, no callbacks
                                               │                                    ▼
                                               │                         packed result (+ log rows if asked)
                                               │                                    │
                                               └──gdscript / fallback──► Fight.new(...).run()   (the oracle)
                                                                                    ▼
                                                     FightResult / FighterEnd / FightLogRow (GDScript types)

Worker process (same binary, --headless -- --rating-worker --fight-backend=<resolved>) ──► same DLL, same path

Python sim ◄── tests/parity (exact + statistical) ──► GDScript engine ◄── paired + statistical ──► native core
                                       └──────────────── tests/parity (exact + statistical) ──────────────┘
```

### Key Interfaces

```gdscript
## The one selector (GDScript). Callers never construct Fight or FightCore directly.
class_name FightBackend extends RefCounted
enum Kind { AUTO, NATIVE, GDSCRIPT }
static func resolved() -> Kind                       # once per process: CLI arg, then project setting, then AUTO
static func run(a: FighterProfile, b: FighterProfile, k: CombatConstants, fight_seed: int,
		order: Fight.Order, setup: FightSetup, log_enabled: bool) -> FightResult
```

```cpp
// Registered class (C++). Every handle is read-only once built.
class FightCore : public godot::RefCounted {
    static Ref<NativeConstants> pack_constants(const Dictionary &k);           // from CombatConstants.to_native()
    static Ref<NativeProfile>   pack_profile(const Ref<NativeConstants> &k,   // from FighterProfile.to_native()
                                             const Dictionary &p);             // error string on refusal
    static Dictionary run(const Ref<NativeProfile> &a, const Ref<NativeProfile> &b,
                          const Ref<NativeConstants> &k, int64_t seed, int order,
                          const Dictionary &setup, bool log_enabled);           // packed result
};
```

### Implementation Guidelines
- **The core must never** call `OS`, `Time`, `Engine`, a singleton, the scene tree or the global random functions,
  and must never call back into GDScript during a fight.
- **Every Effect's logic must stay the same** as in the GDScript engine and the sim: the same events, filters,
  conditions, scale, limits, chance, held payloads, actions and readables, in the same order.
- **Draw points must stay the same:** a roll is drawn when its event fires, then compared, so a skipped condition
  never shifts the stream (ADR-0001); a counted chance draws nothing.
- **Floating point:** all floats must be `double`. The build must not use `-ffast-math`, and must set
  `-ffp-contract=off` (MinGW and gcc) or `/fp:precise` (MSVC). Divisions and roundings follow the GDScript
  engine's explicit casts (ADR-0001's porting hazards).
- **No String or Variant in the fight loop;** ids are interned at pack time.
- **Errors are return codes,** never exceptions: godot-cpp builds with exceptions off. Debug builds must
  bounds-check every indexed access.
- **The packer must refuse** an unknown event, verb, mod key, element, dtype or readable by name. It must never match
  nothing silently.
- **A rule change must land** in the sim, the GDScript engine and the native core in the same change, with its
  mechanism test in all three, and the parity suite (plus paired GDScript check) must pass on both backends.
- **The core must be reentrant:** no static mutable state, and one fight's storage per call or per worker.
- **GDScript must reach the native class only through `ClassDB`,** never by naming it.

## Alternatives Considered

### Alternative 1: Keep tuning GDScript
- **Description:** Continue the identical-results tuning of 2026-11-30.
- **Pros:** One language for game code; no toolchain or build step.
- **Cons:** The easy wins are taken (235.99 → 52.95 ms in `bf3928c57`, ~48.0 ms after Option B+A in `d8c2871ea`). What
  remains is GDScript's per-call, per-lookup and per-allocation cost, spread over the whole loop.
- **Estimated Effort:** Low per step, with falling returns.
- **Rejection Reason:** It cannot plausibly reach ×10 over ~48 ms.

### Alternative 2: Move only the Effect runner to a GDExtension (ADR-0001's old fallback)
- **Description:** Native `EffectRunner`; the timeline, defence path and stacks stay in GDScript.
- **Pros:** A smaller port.
- **Cons:**
  - Hundreds of thousands of boundary crossings a fight (about 250,000 for `m()` alone), each costing at least a
    GDScript call plus Variant marshalling.
  - Fighter state split across two languages: either slow Variant reads or a mirrored copy kept in sync.
  - `hit` (47 %) and the tick loop (22 %) stay in GDScript.
- **Estimated Effort:** About half of this ADR's port.
- **Rejection Reason:** The crossings eat the saving (see the 2026-12-01 ADR-0001 amendment).

### Alternative 3: A C++ engine module (custom engine build)
- **Description:** Compile the core into a custom Godot build.
- **Pros:** Deepest integration; no DLL to ship.
- **Cons:** The editor and every export template must be rebuilt from source per platform, and every engine upgrade
  means another engine build.
- **Estimated Effort:** Higher, and ongoing.
- **Rejection Reason:** A GDExtension gives the same speed for this self-contained core without forking the engine
  (godot-docs `about_godot_cpp.rst`).

### Alternative 4: Rust (godot-rust) or C#
- **Description:** The same port in another language.
- **Pros:** Rust's memory safety reduces crash risk.
- **Cons:** Both are off the studio stack: C# needs the .NET editor build, and Rust is a new toolchain and language.
  godot-cpp is the official binding.
- **Estimated Effort:** Similar to C++ for Rust, plus learning; higher for C#.
- **Rejection Reason:** godot-cpp is official and is what the existing `godot-gdextension-specialist` agent covers.
  Rust stays an option if crash safety proves costly.

## Consequences

### Positive
- Over ×10 fights in the same wall time (spike measured **366.8×** in release export on Effect-free fights, leaving
  large headroom for the Effect interpreter), so rating budgets can grow without longer End turns once the full port
  is measured (OQ3; `power-rankings.md` Season budget; ADR-0003 decision 13).
- Native code avoids GDScript's per-call/Variant contention, so the `WorkerThreadPool` tier should scale better than
  GDScript's ×2.5 (ADR-0003 Risks). This is expected, **not measured**.
- The GDScript engine remains a readable oracle, and the game runs without the DLL.

### Negative
- **Three engines to keep in step** (the sim, GDScript and C++); every rule change costs more.
- **A native toolchain** (SCons, MinGW, a godot-cpp submodule) on every development machine and in CI.
- **A native crash kills its process,** with no GDScript error (see Risks).
- **A port of about 4,350 lines** of GDScript, plus the packer, adapter and test probe.
- **Ratings shift slightly** at the switch if any floating-point or order edge differs, and need recalibrating once
  after the port lands.

### Neutral
- Callers see the same `FightResult` types; the worker protocol gains one argument (`--fight-backend=<name>`).

## Risks
- **Crash safety.** An out-of-bounds index or a null dereference kills a worker, or the game itself in the thread
  tier and in player fights. Mitigations:
  - bounds-checked accessors in debug builds;
  - an ASan and UBSan Linux build in CI running the parity and mechanism suites;
  - a soak run over every library profile and fixture pair before the default flips to native;
  - for workers, ADR-0003's crash path (share rerun on threads) already exists;
  - for in-process fights, a crash is a release blocker, with no runtime mitigation;
  - the trigger-depth cap stops runaway recursion.
- **Toolchain drift.** A godot-cpp, compiler or engine upgrade changes the build. Mitigations:
  - pin the godot-cpp tag (`10.0.0-stable`), and pin the CI compiler version;
  - record both in `docs/engine-reference/godot/VERSION.md`;
  - an engine upgrade rebuilds and reruns both backends' suites; `compatibility_minimum = "4.7"` stops an older engine
    from loading the library.
- **Rule changes need C++ and the Python sim** (and GDScript). Mitigations: the parity suite and paired check on both
  backends in CI fail any change made in one place only; ADR-0001's "land in all engines in the same change" now names
  three.
- **Platform builds.** Windows only for now. Any later platform (Linux or Steam Deck, macOS) needs its own build and
  `[libraries]` entry. Without one, that platform falls back to GDScript at the old speed and the old budgets.
- **Effect interpreter parity and cost.** Option B+A landed at `d8c2871ea` (retiring the pre-port DoT rule risk;
  combat GDDs re-reviewed APPROVED). The main remaining risk is Effect semantics parity across ~55 tree Effects and
  library Effects — not speed, given the spike's 366.8× headroom. Mitigation: slice-by-slice port with paired
  fight-by-fight checks against GDScript (OQ2) plus `tests/parity` and probe-driven mechanism tests.
- **White-box tests.** About 1,000 references into `Fight` internals need the test probe (decision 6b). A probe that
  drifts from the real core would test nothing. Mitigation: the probe calls the core's real functions, and the
  parity suite (black-box) plus paired fight checks are the final gate.
- **Ratings drift at the switch.** Fight results move within the statistical bar (or 0 diff where paired-identical),
  so measured ratings are recalibrated once (Migration Plan step 6), and every batch runs on one backend only
  (decision 8).
- **The DLL is missing in a release.** The game silently falls back to GDScript (at least ×10 slower). Mitigation: the
  release checklist and the export check assert the DLL is present, and the game logs which backend it resolved.
- **Remaining unverified engine facts:** export DLL placement (1), child worker loading (2), and static MinGW UCRT-only
  imports (4) are **VERIFIED** by the 2026-12-01 spike (`prototypes/native-fight-spike/RESULTS.md`); CI's `--import`
  writing `.godot/extension_list.cfg` (3) and missing-DLL fallback (5) remain to verify during the full port / CI setup.

## Resolved Open Questions (2026-12-01)
1. **OQ1 — Backend in the data version:** **No backend hash** in `combat_rankings.json` (`data_version`) or
   `cast_ratings.json` (`asset_digest`). The parity/statistical bar makes the backends interchangeable for ratings,
   and hashing the backend would mark every fighter Stale whenever the DLL is missing.
2. **OQ2 — Parity bar against the Python sim and GDScript:** **Keep** the Python sim parity bar (`tests/parity`: exact
   within `1e-6`, chancy 1,000-seed statistical bar) **AND** check each port slice against GDScript fight by fight on
   the same seeds in COIN order (as the spike did, hitting 1,700/1,700 identical).
3. **OQ3 — Raising the fight budgets:** Raise `season_fight_budget`, `worldgen_fight_budget`, and related budgets in
   `power-rankings.md` **after** the full C++ port lands and real-fight speedup (with Effects) is measured.

## GDD Requirements Addressed

| GDD System | Requirement | How This ADR Addresses It |
|------------|-------------|--------------------------|
| power-rankings.md | Season budget: `season_fight_budget` 10,000 (about 140 s at 13.7 ms, per its own note); AC-PR-51 (at most 10,000 fights off the main thread, no frame over 33 ms, the player's panel within 200 ms; world-generation panels within 120 s on 8 workers); TR-power-001 | At least ×10 per fight, so the same budget takes a fraction of the CPU, and budgets can be raised after full-port measurement (OQ3); the player's synchronous panel shrinks the same way |
| power-rankings.md | Rule 13 and AC-PR-52: results identical across 1 and 8 workers; TR-power-002 | One backend per batch (decision 8); a reentrant, deterministic core (decisions 3, 5) |
| combat.md | Rules 1 and 15, AC-CB-01: deterministic per seed, draws in the order of Formulas I; TR-sim-001, TR-sim-002 | Decision 5: same draw points, copied PCG32 per fight (verified across 16,000 draws / 8 seeds), counted chances draw nothing |
| combat.md | AC-CB-05 and TR-combat-001: no clock, nodes or global state; runs headless | Implementation Guidelines: the core makes no engine calls and keeps no static state |
| combat.md | TR-combat-002: one full fight under 50 ms in a headless export | Kept as the GDScript fallback's limit; the native core targets at least ×10 over tuned GDScript (≤ 4.8 ms real fight) |
| effects.md | Effect records interpreted with the same semantics | Decision 3 (typed Effect structs) and Implementation Guidelines (every Effect's logic the same; validation unchanged) |

## Performance Implications
- **Spike measurements (`prototypes/native-fight-spike/RESULTS.md`, 2026-12-01, 17 Effect-free fixtures, Windows 11, Godot 4.7.1, baseline `bf3928c57`):**
  - **Release export (`template_release`, `-O3`):** `4.755 ms` → `0.0130 ms/fight` = **366.8×** (per-fixture range `254×–477×`, bar `≥ 10×`).
  - **Editor headless (`template_debug`, `-O2`):** `5.569 ms` → `0.0129 ms/fight` = **430.9×** (per-fixture range `326×–549×`).
  - **Exact parity vs Python sim (`t1`–`t3`):** **9/9 PASS**, max abs diff **2.3e-13** (bar `1e-6`).
  - **Paired fight-by-fight vs GDScript (same seeds, COIN order):** **1,700/1,700 fights, 0 differing**; copied PCG32 reproduces Godot `RandomNumberGenerator` across 16,000 draws / 8 seeds.
- **Full-port CPU target:** `≤ 4.8 ms` per real same-realm NPC fight in the release export (`≥ 10×` over tuned + Option B+A GDScript at ~48.0 ms/fight). Real-fight speedup with the Effect interpreter is measured once the full port lands; fight budgets (`power-rankings.md`) are raised afterward (OQ3).
- **Memory:** one packed `NativeProfile` per cached `FighterProfile` (estimated a few KB; verify at 5,000 fighters in full port), and per-fight storage (or worker-reused storage if profiling asks for it). The DLL is a few MB.
- **Load Time:** the DLL loads at engine start; constants are packed once per data load, and profiles are packed with compiling.
- **Network:** none.

## Migration Plan
1. **Prerequisites — DONE (except main-repo submodule wiring):**
   - Identical-results GDScript tuning committed at `bf3928c57` (`52.95 ms/fight`, `4.46×` vs `235.99 ms`).
   - Local toolchain installed: MinGW `g++ 16.2.0` (Scoop) and `SCons 4.11.1` (`python -m SCons`).
   - Remaining: add the `native/godot-cpp/` submodule at `10.0.0-stable` to the main repository when starting step 4.
2. **Spike, with a go/no-go — DONE, VERDICT: GO (2026-12-01, `prototypes/native-fight-spike/RESULTS.md`):**
   - Ported the Effect-free subset (`17` fixtures: `9` exact `t1`–`t3`, `3` chancy `t2`/`t3`, `5` `t6_typical_mirror_r*`).
   - Measured **366.8×** in release export (`4.755 ms` → `0.0130 ms/fight`, range `254×–477×`) and **430.9×** in editor headless (`5.569 ms` → `0.0129 ms/fight`, range `326×–549×`), clearing the `≥ 10×` bar by >36×.
   - Exact `t1`–`t3` parity vs Python sim: **9/9 PASS**, max abs diff **2.3e-13** (`< 1e-6`).
   - Paired fight-by-fight vs GDScript (same seeds, COIN order): **1,700/1,700 fights, 0 differing**; PCG32 matched across 16,000 draws / 8 seeds.
   - Release-export checks (1) DLL beside `.exe`, (2) child worker `--headless` loading, and (4) `objdump -p` UCRT-only imports **VERIFIED**.
3. **Option B+A — DONE (`d8c2871ea`, 2026-12-01):**
   - Landed one Burn/Poison tick per applier per element per pulse + storage merge of identical batches across Python sim, GDScript, Embers data, and parity fixtures (~48.0 ms/fight, `1.13×` further).
   - Combat GDDs (`combat.md`, `effects.md`, `combat-defence.md`) re-reviewed **APPROVED** (`0` blocking).
4. **The full port,** in ADR-0001's slices: the timeline and defence → stacks, statuses and curses → the Effect
   interpreter → multi-step arts and empowers → the depth features (`t10`–`t33`). Each slice is gated on:
   - its `tests/parity` fixtures (exact `1e-6` + chancy 1,000-seed bar),
   - the `DEBUG_ENABLED` probe-driven `tests/unit/combat/` mechanism tests, and
   - **paired fight-by-fight comparison against GDScript on the same seeds (COIN order)** (OQ2).
5. **The backend switch.**
   - Add `FightBackend`, and route `CombatService` and `RatingService` through it.
   - Add the `--fight-backend=<name>` worker argument.
   - Add CI on both backends (including Linux `.so`, Windows build job, `--import` `extension_list.cfg` check, and missing-DLL fallback check).
   - Run the full-port paired + statistical comparison (decision 6c) and measure real-fight speedup in the release export.
6. **Ratings recalibration.**
   - Rerun the ladder calibration (ADR-0003 decision 6) once after the full port lands.
   - Regenerate `assets/data/cast_ratings.json` and its `asset_digest` (`RatingService.cast_asset_digest`; no backend hash per OQ1).
   - Check AC-PR-51 and AC-PR-52 on the native backend.
7. **Flip the default to `auto`** (native when present), after the release-export validation and the soak run. Then
   update `power-rankings.md` fight budgets based on the measured real-fight speedup (OQ3).

**Rollback plan:** set `combat/fight_backend = gdscript`, or delete `bin/fight_core.gdextension`. The GDScript engine
is untouched throughout, so rollback is a setting. Ratings calibrated on native stay within ±25 Elo of the GDScript
ones; recalibrate only if a mismatch is seen.

## Validation Criteria
- **Spike (PASSED 2026-12-01):** at least ×10 over the tuned GDScript on the same Effect-free fights in the release
  export (**366.8×** measured); exact `t1`–`t3` fixtures within `1e-6` (**9/9**, max `2.3e-13`); paired fight-by-fight
  vs GDScript (**1,700/1,700**, 0 differing).
- **Parity:** every `tests/parity` fixture passes on the native backend: exact fixtures within `1e-6` event by event,
  chancy fixtures within 5 % mean time and 0.05 win share over 1,000 seeds.
- **Per-slice paired check (OQ2):** each port slice passes paired fight-by-fight comparison against GDScript on the
  same seeds (COIN order), with every discrepancy explained or fixed.
- **Mechanism tests:** every `tests/unit/combat/` test passes on the native backend through the `DEBUG_ENABLED` probe.
- **Statistical comparison against GDScript,** 5,000 or more fights per matchup: win rate within ±2 pp, mean length
  within ±3 %, panel ratings within ±25 Elo; paired fights with a different winner reported.
- **Determinism:** AC-CB-01 and AC-PR-52 on the native backend: results identical across 1 and 8 workers and across
  the process and thread tiers.
- **Fallback:** with the DLL removed, the game and the tests run on GDScript with one warning; a forced `native`
  errors.
- **Release export:** the DLL sits beside the `.exe`, workers load it, and `objdump` lists no MinGW runtime DLLs
  (spike-verified; re-verify on full port export).
- **CI:** the native class is asserted present when the native backend is tested; the ASan and UBSan run is clean.

## 2026-12-01 Amendment (Single-Engine Collapse: Stages 1 & 2)

After the full C++17 GDExtension port landed (`f21e384d`) and OQ3 Option A rating budgets were deployed (`61821534`) —
measuring **0.2931 ms/fight** in a Windows release export (`-O3`, **145.18×** over tuned GDScript + Option B+A at
42.55 ms, **805.2×** over the 2026-11-30 baseline of 235.99 ms) with **49/49** exact parity (`max_diff = 7.28e-12`),
**6,200/6,200** paired COIN fights (0 diffs), **300/300** paired real NPC fights (0 diffs), and a **3,150-profile** soak
(0 refusals / 0 crashes) — maintaining three parallel combat engines (Python `engine.py`, GDScript `Fight`, and C++
`fight_core`) was pure maintenance drag. Both retirement stages have now been executed and verified, collapsing the
repository to **one single C++17 combat fight engine**.

### Single Source of Truth
`native/fight_core/src/` (`pcg32.hpp`, `types.hpp`, `defence_path.hpp`, `effect_runner.hpp`, `fight_engine.hpp`,
`pack_common.hpp`) is now the **only** combat fight engine in the repository, shared by:
- **Godot** via the `FightCore` GDExtension (`native/fight_core/src/fight_core.{h,cpp}`, `fight_probe.{h,cpp}`,
  `register_types.cpp` -> `bin/windows/fight_core.windows.template_{debug,release}.x86_64.dll` /
  `bin/linux/libfight_core.linux.template_debug.x86_64.so`), and
- **Python tooling** (`tools/design/combat_sim/`) via the Godot-free C ABI (`native/fight_core/c_api/` ->
  `bin/windows/fight_core_py.dll` / `bin/linux/libfight_core_py.so`), loaded with stdlib `ctypes` (**zero** `pip`
  dependencies).

### Stage 1 — Retirement of the GDScript `Fight` Hot Loop (Complete & Verified)
Supersedes Decision 6d (keeping GDScript as oracle) and Decision 7's automatic fallback to GDScript:
1. **Deleted legacy GDScript engine files:** `src/gameplay/combat/fight/fighter_state.gd{,.uid}`,
   `src/gameplay/combat/fight/effect_runner.gd{,.uid}`, and `src/gameplay/combat/fight/defence_path.gd{,.uid}`.
2. **Thin `fight.gd` compatibility facade:** Slimmed `src/gameplay/combat/fight/fight.gd` from 2,816 lines to 70 lines,
   preserving the public black-box surface (`Fight.Order`, `KIND_*`, `FIRE_LOG_MS`, `LAYER_KEYS`, `no_heal`, `tags`,
   `setup`, `Fight.new(...).run()`, `log_rows()`) while delegating execution to `FightBackend.run(...)`.
3. **Native-only `FightBackend` (explicit error, zero silent fallback, zero parse errors):**
   - `FightBackend` (`src/gameplay/combat/fight/native/fight_backend.gd`) now defines `enum Kind { AUTO, NATIVE }`
     (`"gdscript"` logs an explicit retirement error and is rejected).
   - GDScript still never names `FightCore`, `NativeConstants`, or `NativeProfile` as type identifiers (all lookup and
     invocation go through `ClassDB` and `Object.call`), so a missing native library **never causes a GDScript parse
     error**.
   - When the native library is absent or a native run fails, `FightBackend.run(...)` logs an explicit error and returns
     `null` — there is no silent fallback.
   - Workers always receive `--fight-backend=native` (`FightBackend.effective_name()`).
4. **White-box tests on `FightProbe` / `FightProbeAdapter`:** All 9 white-box combat test suites are ported to
   `FightProbeAdapter` (`src/gameplay/combat/fight/native/fight_probe_adapter.gd`), driving the `DEBUG_ENABLED`-only
   `FightProbe` (stripped from `template_release`).
5. **Stage 1 verification:** **240/240** GdUnit4 combat/parity/integration cases and **49/49** exact parity fixtures
   (`max_diff = 7.28e-12`) PASS; CI verifies missing-library explicit error handling with zero parse errors via
   `tools/perf/native_slice_gate.gd -- --slice=0 --mode=missing_dll`.

### Stage 2 — Retirement of Python `engine.py`'s Simulation Loop (Complete & Verified)
Supersedes the dual-implementation Python simulation loop in `tools/design/combat_sim/engine.py`:
1. **Shared Godot-free unpacker (`pack_common.hpp`):** Extracted `native/fight_core/src/pack_common.hpp`, instantiated
   by both `GodotValAdapter` (`native/fight_core/src/fight_core.cpp`) and `JsonValAdapter`
   (`native/fight_core/c_api/fight_c_api.cpp`), so Godot and Python decode constants, profiles, Effects, and setups
   through one C++ implementation.
2. **Godot-free C ABI & fast standalone build:** Added `native/fight_core/c_api/` (`mini_json.hpp`, `fight_c_api.h`,
   `fight_c_internal.hpp`, `fight_c_api.cpp`, `fight_c_probe.cpp`) and `native/fight_core/build_py.sh` (~10 s static
   MinGW build on Windows -> `bin/windows/fight_core_py.dll`; ~2 s gcc build on Linux -> `bin/linux/libfight_core_py.so`;
   **0** MinGW runtime DLLs verified by `objdump -p` in CI).
3. **Stdlib `ctypes` bridge & slimmed `engine.py`:** Added `tools/design/combat_sim/_native_pack.py` and
   `tools/design/combat_sim/_native_bridge.py` (stdlib `ctypes`, zero `pip` dependencies), and slimmed
   `tools/design/combat_sim/engine.py` from 2,949 lines to **374 lines** (retaining combat constants, dataclasses,
   `from_sim`, `validate`, and helpers while delegating all fight execution and white-box probes to `fight_core_py`).
4. **Unified PCG32 RNG across Godot and Python:** Both runtimes now share `native/fight_core/src/pcg32.hpp`, retiring
   the historical Python-vs-Godot RNG stream divergence.
5. **Permanent golden regression snapshots:** `tests/parity/expected/*.json` (49 exact + 13 chancy fixtures) remain
   committed as permanent golden regression snapshots guarding the single C++17 engine across future rule and
   optimization changes.
6. **Stage 2 verification:** **113/113** `test_engine.py`, **49/49** `parity_export.py --check --quick`,
   `export_combat_library.py --check`, and `fight.py --selftest` PASS; CI builds `libfight_core_py.so` (Linux) and
   `fight_core_py.dll` (Windows, verified 0 MinGW runtime DLLs) and runs all Python checks under `FC_NO_AUTOBUILD=1`.

### Updated Architecture & Single-Engine Rule-Change Workflow

```text
                       ┌────────────────────────────────────────────────────────────────┐
                       │  Single C++17 Fight Core — native/fight_core/src/              │
                       │  pcg32.hpp · types.hpp · defence_path.hpp · effect_runner.hpp  │
                       │  fight_engine.hpp · pack_common.hpp  (100% Godot-free)         │
                       └───────────────────────┬────────────────────────┬───────────────┘
                                               │                        │
                      GodotValAdapter          │                        │  JsonValAdapter
                      (fight_core.cpp)         ▼                        ▼  (c_api/fight_c_api.cpp)
                    Godot GDExtension (godot-cpp 10.0.0)          C ABI (fight_core_py.dll / .so)
                                │                                       │
                                ▼                                       ▼
          FightBackend (native-only, ClassDB) + native_pack.gd    ctypes (_native_bridge.py / _native_pack.py)
          Fight (70-line facade) · CombatService · RatingService  engine.py (374-line helpers) · fight.py · sweeps
                                │                                       │
                                └───────────► tests/parity/expected/*.json (62 golden snapshots) ◄──────────┘
```

- **Landing a combat rule change:** Edit `native/fight_core/src/` **once**; keep `pack_common.hpp`,
  `src/gameplay/combat/fight/native/native_pack.gd`, and `tools/design/combat_sim/_native_pack.py` aligned whenever
  packed schema fields change; rebuild both the Godot GDExtension (`native/fight_core/build.sh` / SCons) and the Python
  C ABI (`bash native/fight_core/build_py.sh`); verify `test_engine.py`, `parity_export.py --check --quick`,
  `export_combat_library.py --check`, and GdUnit4 `tests/unit/combat` & `tests/parity`.

### Updated Consequences (Superseding 3-Engine Tradeoffs)
- **Positive:**
  - **3 engines collapsed to 1 single C++17 engine**, permanently eliminating triple-maintenance burden and cross-engine
    rule drift.
  - **Unified PCG32 RNG** across Godot and Python tooling enables exact seed-for-seed reproducibility across both
    runtimes.
  - **Native speed in Python design tooling** (`fight.py`, sweeps, calibration) with zero `pip` dependencies and a ~2–10 s
    standalone rebuild (`build_py.sh`).
  - **Golden regression safety:** `tests/parity/expected/*.json` (49 exact + 13 chancy) permanently guard the single
    C++17 engine against unintended regressions.
- **Negative:**
  - **Native build is now mandatory** to execute fights in Godot (`fight_core` GDExtension) and Python (`build_py.sh` ->
    `fight_core_py`); there is no GDScript or pure-Python runtime fallback when binaries are missing (absent libraries
    fail explicitly with zero parse errors).
  - The legacy rollback path (`combat/fight_backend = gdscript`) is retired; reverting a combat rule change uses git
    history and the committed golden regression suite.

## 2026-12-01 Amendment (Tier 1 Native C++ Optimizations & Balanced Test Runner)

Building on the single C++17 `fight_core` GDExtension, Tier 1 removes the remaining per-fight Godot boundary crossings,
subprocess spawn overhead, GDScript Đạo Đồ heap allocation cost, and GDScript build-compilation overhead while keeping
the single-DLL footprint (`0` extra DLLs or CI build jobs) and GDScript fallback/oracle safety:

1. **Item 1 — Native `std::thread` Batching & `NativeLadder`:**
   - **New native classes & methods (`native/fight_core/src/rating_batch.hpp`, `fight_engine.hpp` `Side::reset()`, `fight_core.{h,cpp}`):**
     - Registered `NativeLadder` (scales 5 `k=0` typical profiles across `[-256..+256]` in `< 1 ms`, skipping
       `RatingLadder.prebuild(0..4)` completely when loaded) and `NativeBatchCancel` (cooperative atomic cancellation).
     - Bound `pack_ladder`, `scale_profile_rung`, `run_pairs_batch`, `run_panels_batch` (panel-level work-stealing plus
       lockstep probe-fight parallelization `ScopedProbeTeam` for small/single panels), `run_mirrors_batch`, and
       `stable_hash_probe`.
   - **Threading & ABI discipline:** Worker threads use scoped per-call `std::thread` execution with **zero**
     global/static thread pools (avoiding Windows `DllMain` loader deadlock), **zero** Godot `Variant` or `Object`
     touches on worker threads, and **zero** MinGW runtime DLL imports on Windows. Linux builds link `-pthread` and
     CI runs a multi-threaded `rating_batch.hpp` ASan+UBSan smoke test in `.github/workflows/tests.yml`.
   - **Worker default flipped (`assets/data/combat_rating_workers.json`):** Flipped `"rating_workers"` default from `-1`
     to `0` so in-process native `std::thread` batching is now primary across `season_batch.gd`, `rating_service.gd`,
     `rating_worker.gd`, `market_eval.gd`, `market_auctions.gd`, and `export_cast_ratings.gd`. `RatingWorkerPool`
     subprocesses remain opt-in when `rating_workers > 0`, with `TTD_RATING_WORKER=1` clamped to `threads=1`.
   - **Measured speedups (headless Godot 4.7.1, 16-core Windows):**
     - `SeasonBatch.run(true)`: `40,906`-fight full season in **`382.1 ms`** (`~107k fights/s`); `5,976` pair fights in
       **`59.7 ms`** vs `9,694 ms` for `RatingWorkerPool(12)` (**162× faster**).
     - `RatingService.run_panel()`: R4 cold **`78.95 ms -> 9.99 ms`** (**7.9×**), warm **`27.95 ms -> 6.68 ms`**
       (**4.2×**).
     - `export_cast_ratings.gd`: full `1,769`-entry recompute in **`~2.0 s`** compile+panels (`11.47 s` incl. worldgen).

2. **Item 2 — Native Đạo Đồ Tree Allocator (`DaoDoAllocator`):**
   - **Same-DLL registration (`native/fight_core/src/dao_do_allocator.{h,cpp}`):** Registered `NativeDaoDoGraph`,
     `NativeDaoDoConfig`, and `DaoDoAllocator` inside `fight_core` (`0` extra DLLs or CI jobs), wired through an
     ADR-0015 Decision 7 `ClassDB`-only GDScript adapter (`src/gameplay/dao_do/native_dao_do_allocator.gd`) with the
     GDScript allocator retained as fallback/oracle (`BuildGenerator.force_gdscript_allocator` in
     `src/gameplay/build/build_generator.gd`).
   - **Exact parity:** Reuses `fc::Pcg32` (`rng.get_state()` / `set_state()` handoff), exact FIFO `(score DESC, seq ASC)`
     binary max-heap, and exact `LinhCan` `recompute_derived` math.
   - **Measured speedups:** `566` pts (`r=4` median) **`7.045 ms -> 0.091 ms`** (**77.4×**, p95 `0.13 ms` vs `50 ms`
     `TR-meridian-001` budget); `1,000` realistic worldgen NPCs (`47,091` nodes) **`619.66 ms -> 20.82 ms`** (**29.8×**,
     bit-identical final `rng.state` `8870137763172998528`).

3. **Item 3 — `NativeLibrary` + `FightCore.compile_build_file()` + GDScript/MarketEval Hot Path:**
   - **Direct C++ build compilation (`native/fight_core/src/{build_compiler.hpp,pack_common.hpp,fight_core.{h,cpp}}`):**
     Registered `NativeLibrary` (`pack_library` pre-compiles `combat_library.json`, `combat_effects.json`,
     `items_sets.json` once per `GameData`; `compile_build_file` compiles compact `build_file` + `diagram` directly into
     `NativeProfile`), optimized `pack_common.hpp` with hash-table keyword lookups (remaining 100% Godot-free for
     Python `c_api`), and optimized `GodotValAdapter` with an interned key cache and single-lookup `try_get`.
   - **GDScript & `MarketEval` optimizations (`combat_constants.gd`, `stat_sheet.gd`, `fighter_compiler.gd`,
     `build_file_compiler.gd`, `effect_compiler.gd`, `rating_ladder.gd`, `market_eval.gd`, `market_auctions.gd`,
     `rating_service.gd`):** Added `CombatConstants` weak cache, `StatSheet.build_combat()`, single `controlled()` /
     `artifact_numbers()`, scoped-line aggregation, shallow-clone `RatingLadder`, `FighterCompiler.build_swap_baseline()`
     + `character_build_file_with_item_swap()` + Clone A reuse in `MarketEval`/`MarketAuctions`, and wired all 5 hot
     callers directly to `FightBackend.compile_build_file()`.
   - **Measured speedups:** `compile_build_file()` R0–R4 avg **`0.049 ms`** (**31.4×** vs Phase 1 GDScript, **~90×** at
     R3 vs pre-Tier-1 `6.24 ms`); `RatingService.plan_season()` S1 cold **`9,899 ms -> 3,008 ms`** (**3.29×**), S2 warm
     **`1,320 ms -> 454 ms`** (**2.91×**); `MarketEval.eval_mirror_duels()` R3 × 5 items **`93.5 ms -> 9.34 ms`**
     (**10.0×**); `MarketAuctions.precompute_late_lot_mirrors()` (8 finalists / 48 duels) **`144.5 ms -> 22.86 ms`**
     (**6.32×**); `RatingLadder.prebuild(0..4)` **`501.3 ms -> 33.5 ms`** (**15.0×**, skipped completely when
     `NativeLadder` is loaded).

4. **Balanced GdUnit4 Runner & Tier 1 Verification:**
   - Added boot-aware LPT bin-packing runner (`tools/run-tests-balanced.{py,sh}`, `.agents/rules/test-runner.md`,
     `.claude/rules/test-runner.md`, enforced by `.agents/hooks/guard_shell.py` [`36/36` hook tests pass]);
     `rating_session_test.gd` dropped from `428 s` to `24.3 s` (**17.6×**).
   - All 3 Windows DLLs (`template_debug`, `template_release`, `fight_core_py.dll`) built cleanly with `0` MinGW runtime
     DLL imports; Python `test_engine.py` & `parity_export.py --check --quick` PASS; new parity/unit suites
     (`rating_native_batch_test.gd`, `dao_do_allocator_native_parity_test.gd`, `market_eval_delta_parity_test.gd`,
     `native_compile_parity_test.gd`) all PASS; 371-case balanced verification run passed with `0` Tier-1 failures
     (only expected sibling M2 `m2-nb-003` `cast_ratings.json` digest drift, regen owned by `m2-nb-006`).

### 2026-12-02 Cross-Reference — Separate `native/world_core/` GDExtension & Test Suite Speedup
- **Zero coupling to `native/fight_core/`:** Tier 2B/2C world-simulation kernels (`NativeWorldGeo`, `WorldSimCore`, `NativeDaoDoTree`; `ADR-0014`) live in a **separate standalone C++17 GDExtension** (`native/world_core/`, `bin/world_core.gdextension`) that reuses the prebuilt `native/godot-cpp` static libraries with **zero edits to `native/fight_core/`** and zero MinGW runtime DLL imports (`objdump -p` verified: only `KERNEL32.dll` + `api-ms-win-crt-*`), plus Linux SCons + parity, ASan+UBSan `test_smoke.cpp` (11/11 suites), and Windows DLL verification in `.github/workflows/tests.yml`.
- **Pattern reuse with distinct fallback policy:** `src/gameplay/world/world_sim_backend.gd` (`WorldSimBackend`) strictly follows ADR-0015's `ClassDB`-only discovery pattern (never naming native classes in GDScript). Unlike `FightBackend` (whose GDScript fight hot loop was retired in Stage 1), `WorldSimBackend` preserves **100% intact GDScript oracle fallback** honoring `WorldSimBackend.force_gdscript = true` and `WORLD_SIM_FORCE_GDSCRIPT=1` (bit-identical hashes across native and GDScript).
- **Test Runner & Fixture Speedup:** `tools/run-tests-balanced.py` gained `--prune-stale` and `max_unknown_per_bucket = 1`, paired with process-wide `TestFixtures.cached_session()` / `cached_world()` (`DaoTestSuite` wrappers; 125+ suites migrated with zero assertions weakened; `session_reads_test.gd` `138 s -> 22.1 s`, `balance_harness_test.gd` `92 s -> 7.9 s`, top 12 suites `1,705 s -> 395.8 s` = **`4.31×`**).

## Related
- `docs/architecture/adr-0001-combat-engine-in-godot.md` (the combat engine; amended 2026-12-01 for Alternative 1 reopening and Stage 1 + Stage 2 Single-Engine Collapse)
- `docs/architecture/adr-0003-fight-based-power-ratings.md` (ratings, decisions 2, 3, 6, 13 and 13a, Fallback Hierarchy)
- `docs/architecture/adr-0004-dao-do-from-the-drawn-map.md` (Đạo Đồ v5 map and NPC allocation)
- `docs/architecture/adr-0014-world-scale-and-simulation-budget.md` (world scale and simulation budget; fight batches and `TR-meridian-001` allocation)
- `prototypes/native-fight-spike/RESULTS.md` (Effect-free spike GO measurements, 2026-12-01)
- `production/drafts/godot-cpp-4.7-notes.md` (the godot-cpp, `.gdextension`, build and loading research)
- `design/gdd/combat.md`, `design/gdd/power-rankings.md`, `design/gdd/effects.md`
- `native/fight_core/src/` (`rating_batch.hpp`, `dao_do_allocator.{h,cpp}`, `build_compiler.hpp`, `pack_common.hpp`, `fight_engine.hpp`, `fight_core.{h,cpp}`), `native/fight_core/c_api/`, `native/fight_core/build_py.sh`, `src/gameplay/combat/fight/`, `src/gameplay/dao_do/native_dao_do_allocator.gd`, `src/gameplay/build/build_generator.gd`, `assets/data/combat_rating_workers.json`, `tools/run-tests-balanced.{py,sh}`, `tests/parity/combat_parity_test.gd`, `tests/parity/expected/`, `tests/unit/combat/`, `tests/unit/ranking/rating_native_batch_test.gd`, `tests/unit/dao_do/dao_do_allocator_native_parity_test.gd`, `tests/unit/economy/market_eval_delta_parity_test.gd`, `tests/unit/combat/native_compile_parity_test.gd`, `tools/design/combat_sim/engine.py`, `tools/design/combat_sim/_native_pack.py`, `tools/design/combat_sim/_native_bridge.py`
