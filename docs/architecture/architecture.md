# Ten Thousand Daos — Master Architecture

## Document Status
- **Version:** 2
- **Last Updated:** 2026-12-02 (accepted `ADR-0016` The Way 94-Way Graph Loader, Shared-Pool Persistence & Combat/UI Contract under overnight Milestone 3 authorization for morning user review, closing pre-code gate `TR-dao-001`; `16/16` Accepted ADRs; updated `tr-registry.yaml`, `architecture.md`, and `control-manifest.md` to `2026-12-02`)
- **Engine:** Godot 4.7.1 (installed `4.7.1.stable.official.a13da4feb`; `docs/engine-reference/godot/VERSION.md` pins the 4.7 line), GDScript + single C++17 combat fight core (`native/fight_core/src/` via `godot-cpp 10.0.0-stable` `api_version=4.7` for Godot and `native/fight_core/c_api/` `ctypes` bridge for Python tooling; `ADR-0015`)
- **Workflow / Rigor:** `standard` (`project.yaml`; `project.stage: Technical Setup`)
- **GDDs Covered:** All **47 system GDDs** in `design/gdd/systems-index.md` (`#1`–`#28`, `#21a`, `#21b`, `#30`–`#36`, `#39`–`#48`), plus `design/gdd/game-concept.md`. Five non-system files in `design/gdd/` (`52` top-level `.md` files total) are not counted as systems: `game-concept.md` (concept), `systems-index.md` (index), `npc-traits-catalogue.md` (companion catalogue for `#42`), and the holistic review logs `gdd-cross-review-2026-11-05.md` and `gdd-cross-review-2026-11-29.md`. Of the remaining three catalogued entries in `systems-index.md`: `#29` LLM Game Master is **Parked (2026-11-15)**, `#37` Game UI is governed by UX specs in `design/ux/`, and `#38` Audio is Full Vision (authored in a separate thread).
- **ADRs Referenced:** **`ADR-0001` through `ADR-0016` — all 16 `Accepted`, 0 dependency cycles.**
- **TR Registry & Traceability:** `docs/architecture/tr-registry.yaml` (`34` registered TRs: `32` active, `2` deprecated for parked `#29` LLM; `31/32` active = `96.9%`, `100%` critical & M3 Alpha TRs covered by Accepted ADRs), `docs/architecture/requirements-traceability.md`, `docs/architecture/architecture-review-2026-11-29.md` (`CONCERNS`, `0` blockers), and `docs/architecture/control-manifest.md` (`2026-12-02`).
- **Validation:** `TD-ADR` and `godot-specialist` validated `2026-11-29` across the Milestone 0 ADR batch (`ADR-0005`, `0006`, `0010`–`0014`) and amendments (`ADR-0002`, `0003`, `0007`, `0008`), backed by empirical Godot 4.7.1 API and release-export probes (`production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md`, `production/qa/evidence/tech-setup/export-probe-2026-11-29.md`).

## Engine Knowledge Gap Summary
The model's training data covers Godot to about 4.3; 4.5, 4.6 and 4.7 are post-cutoff (`docs/engine-reference/godot/VERSION.md`). All high-risk runtime assumptions for this game were empirically probed on `4.7.1.stable.official.a13da4feb` on `2026-11-29`.

| Risk | Domain | What matters for this game (verified 2026-11-29 where noted) |
|---|---|---|
| HIGH | GDScript 4.7 | An override of a typed-return method inherits the type and requires an explicit `return`; writing one element of a packed array no longer invokes the property setter (`breaking-changes.md`). Typed `Dictionary[K, V]` is not covered by the engine reference and remains unused. |
| HIGH | GDExtension & `godot-cpp` v10 (`ADR-0015`) | Past LLM cutoff (`godot-cpp 10.0.0-stable` with `api_version=4.7`, `.gdextension` `compatibility_minimum = "4.7"`, `reloadable = false`). **Verified 2026-12-01 (Single-Engine Collapse + Tier 1 Native Optimizations):** `native/fight_core/src/` is the sole C++17 fight engine (`0.2931 ms/fight` release export `-O3` = **145.18×** over tuned GDScript, **805.2×** vs baseline), shared by Godot GDExtension and Python `ctypes` C ABI (`native/fight_core/c_api/` + `build_py.sh` -> `fight_core_py.dll` / `libfight_core_py.so`). Tier 1 adds scoped per-call `std::thread` batching (`rating_batch.hpp`, zero global/static thread pools to avoid Windows `DllMain` deadlock, zero `Variant`/`Object` touches on worker threads, `-pthread` on Linux + multi-threaded ASan/UBSan smoke), `NativeLadder` (`< 1 ms`), `NativeBatchCancel`, same-DLL `DaoDoAllocator` (`NativeDaoDoGraph`/`NativeDaoDoConfig`), and `NativeLibrary` + `FightCore.compile_build_file()` (`0.049 ms` R0–R4 avg). Release export DLL beside `.exe`, `--headless` child worker load, static MinGW UCRT-only imports (0 MinGW runtime DLLs across all 3 Windows DLLs), unified `PCG32`, CI `--import` `.godot/extension_list.cfg`, ASan/UBSan Linux parity/chancy/batch smoke, and missing-library explicit error (`--mode=missing_dll`, zero parse errors, no GDScript fallback) are all verified. |
| HIGH | UI 4.5–4.7, AccessKit & IME | Dual focus (`modules/ui.md`: hover/touch focus is separate from keyboard focus; `ADR-0005`). **Probed 4.7.1 (Probe #4):** `AccessibilityServer` singleton and `Control.accessibility_name` / `accessibility_description` / `accessibility_live` exist, with `Control.accessibility_live` typed as `AccessibilityServer.AccessibilityLiveMode` (`LIVE_OFF=0`, `LIVE_POLITE=1`, `LIVE_ASSERTIVE=2`, moved from `DisplayServer` in 4.7). **Gotchas:** (1) `DisplayServer.accessibility_should_increase_contrast()` (and reduce-animation/transparency/screen-reader) return **tri-state `int`** (`1` enabled, `0` disabled, `-1` unsupported/headless) — always test `== 1`, never truthiness; (2) `DisplayServer.ime_get_text()` logs an `ERROR` unless guarded by `DisplayServer.has_feature(DisplayServer.FEATURE_IME)` (`ADR-0005`, `ADR-0010`). |
| HIGH | Localization 4.7 | **Probed 4.7.1 (Probe #5):** `TranslationPO` does not exist; both raw `.po` and compiled `.mo` load directly via `ResourceLoader.load()` as `Translation` without editor `.import` files (for both `res://` and OS paths), preserving UTF-8 Vietnamese diacritics, `msgctxt`, and `Plural-Forms`. `TranslationDomain` isolates cleanly. **Gotcha:** `OptimizedTranslation.generate()` returns `bool` (`true`) **but drops all `msgctxt` contextual messages** with warnings — `OptimizedTranslation` is explicitly forbidden (`ADR-0010`). |
| MEDIUM | Core Containers & Binary IPC (4.4–4.7) | **Former `.duplicate(true)` `NOT SOURCEABLE` risk retired (Probe #1):** `Dictionary.duplicate(true)` / `Array.duplicate(true)` cleanly deep-copy 3+ level pure JSON trees without mutating source (equivalent to `duplicate_deep(Resource.DEEP_DUPLICATE_NONE)`), while `duplicate_deep(deep_subresources_mode := 1)` exists on `Dictionary`, `Array`, and `Resource` for duplicating nested `Resource` subresources (`ADR-0006`, `ADR-0011`, `ADR-0013`). **Gotchas (Probes #2–#3):** (1) `make_read_only()` is **strictly shallow** — static config requires recursive post-order `freeze()` (`ADR-0012`); (2) `FileAccess.store_var() -> bool` / `store_string() -> bool` return `TYPE_BOOL`, `get_var(false)` returns **mutable** containers (`is_read_only() == false`), and **`store_var(rc, false)` / `get_var(false)` silently encodes `RefCounted`/`Object` as `EncodedObjectAsID` with `err == 0`** — explicit recursive `TYPE_OBJECT` payload validation (`DataRegistry.validate_json_value()`) is mandatory (`ADR-0012`). |
| MEDIUM | Concurrency & Release Exports | `Thread`, `WorkerThreadPool`, and `OS.create_process` remain **NOT SOURCEABLE** in `docs/engine-reference/godot/`. **Probed 4.7.1 (`export-probe-2026-11-29.md`):** Godot 4.7.1 release export templates **strip `-s` / `--script` and `--path`** (causing `RatingWorkerPool`'s `-s` invocation to fork-bomb `map_screen.tscn`); `ADR-0003` Decision 13a mandates `-- --rating-worker` bootstrap user-arg dispatch + `TTD_RATING_WORKER=1` recursion guard. Release preset `[preset.1] "Windows Desktop"` (`build/windows/TenThousandDaos.exe`) exported cleanly (`2.06 GB` `.pck` after `exclude_filter` trim, `67/67` JSONs, `3/3` fonts) and passed headless smoke boot with `-- --ratings-off`. |
| MEDIUM | Rendering | `CanvasItem` lines are thinner in 4.7; `renderer/rendering_method="forward_plus"` uses **Vulkan** as the default rendering driver on Windows through Godot 4.7.2 (**D3D12 is opt-in** via `rendering/rendering_device/driver.windows = "d3d12"` or `--rendering-driver d3d12`, per `docs/engine-reference/godot/modules/rendering.md:17, 70, 75`; neither `project.godot` nor `export_presets.cfg` overrides it); Shader Baker available. |
| MEDIUM | Input | Mouse and keyboard report `DEVICE_ID_MOUSE` / `DEVICE_ID_KEYBOARD`, not `0`. |
| MEDIUM | Audio | `area_mask` defaults to `0`; Full Vision only (`#38` Audio in separate thread). |
| LOW / unused | Physics, Navigation, Multiplayer Networking | No gameplay system uses them. |
| **PARKED** | `HTTPClient` / `HTTPRequest` (`#29` LLM GM) | `#29` LLM Game Master was **parked 2026-11-15**; the shipped game runs 100% offline on authored data. `LlmClient`'s blocking `HTTPClient` poll loop stays dormant and is never invoked during gameplay (`NOT SOURCEABLE` risk no longer on the shipping path). |

Release-export verification builds use `4.7.1.stable.official.a13da4feb` with the official release export templates (`production/qa/evidence/combat-port/timing-spike-2026-11-13.md`, `production/qa/evidence/tech-setup/export-probe-2026-11-29.md`).

## System Layer Map
Platform (Godot 4.7.1, Windows) is the engine and OS, not code we write. Within our code (covering all 47 system GDDs plus `#29` Parked, `#37` Game UI, and `#38` Audio):

| Layer | Systems | Owns exclusively |
|---|---|---|
| **Foundation** | `#1` Config (`DataRegistry`/`GameData`), `#2` Sim Core (`RngUtils`, `Breakdown`), `TextNorm` (`src/core/text_norm.gd`, `ADR-0010`), `#3` World DB, `#4` Time & Turn, `#5` Save/Load (`SaveStore`), profile persistence halves of `#12` Codex (`CodexStore`) & `#32` Achievements (`AchievementStore`, `ADR-0011`), dormant LLM transport (`LlmClient`, **Parked 2026-11-15**) | Data files & frozen registry, seeded streams, UTF-8 NFC/folding, the one record of the world, crash-safe slot & profile persistence |
| **Core (rules kernel)** | `#6` Spiritual Roots, `#7` Character Stats (`StatSheet`, `ADR-0013`), `#40` Modifiers, `#41` Effects, `#8` Realms & Bottlenecks (`Ladder`, `ADR-0013`), `#13` Item DB, `#9` Cultivation Techniques | The stat sheet, the 1..110 realm ladder contract, and every number that is summed |
| **Feature** | `#10` Đạo Đồ (`ADR-0004`), `#11` Progression Edges, `#14` Spirit Herbs & Spirit Fields, `#15` Alchemy, `#16` Artifact Refining, `#17` Formations, `#18` Talismans, `#19` Spirit Beasts & Spirit Insects, `#20` Market & Spirit Stone Economy, `#21` / `#21a` / `#21b` Combat (`ADR-0001`, `ADR-0015`), `#22` Heavenly Tribulation, `#23` Event Engine, `#24` NPC Build Generation, `#25` Travel & Map, `#26` Sects & Missions, `#27` World Generation & History (`ADR-0009`), `#28` Living World Tick (`ADR-0014`), `#30` NPC Interaction & Dialogue (verbs/rules), `#31` Quests, `#39` The Way (`ADR-0016`, M3 Alpha 12 flagship Ways -> 94 Phase D), `#42` NPC Traits, `#43` Regional Economy & Trade, `#44` Power Rankings (`ADR-0003`), `#45` Trade Goods, `#46` NPC Relationships, `#47` Cave Abode & Home Works, `#48` Provinces (`ADR-0008`) | Each system's own rules, records, and seasonal/action logic |
| **Application facade** (top of Feature) | `GameSession` (`ADR-0006`) | The turn loop (`S0` rollover & stepped multi-season), pending blockers/events, save/load & session job API |
| **Presentation** | `#37` Game UI (built map-centric HUD & illustrated carved-hardwood/brass windows, `TooltipLayer` `ADR-0005`), `#35` Guidance Layer (`GameQuery`, `Advisor`, `StateSnapshot`, onboarding hints), `#34` Localization (`Loc`, `LocaleFormat`, `ADR-0010`), `#36` Debug Terminal (permanent raw-access exemption `ADR-0006` D5), UI halves of `#12` Codex (`CodexWindow`/`SuccessionScreen`), `#32` Achievements (book/toasts) & `#30` Dialogue (`CharacterWindow` Interact tab), `#38` Audio (Full Vision, separate thread), `#29` LLM Game Master (**Parked 2026-11-15**, dormant fallback-only) | Screens, windows, tooltips, localization formatting, text I/O, sound |
| **Tooling** (outside the shipped game) | `#33` Balance Simulation Harness (`tools/balance/`), Python combat tooling (`tools/design/combat_sim/` bound to `native/fight_core/c_api/` via stdlib `ctypes`), golden regression suite (`tests/parity/expected/*.json`), content exporters (`export_world.py`, `export_game.py`, `export_cast_ratings.gd`, `tools/asset-pipeline/map/`) | Design-time measurement, golden regression verification, and authored-data compilation |

Four judgement calls:
1. Modifiers (`#40`) and Effects (`#41`) sit in **Core**, not Feature as the systems index groups them. Nearly every system reads them and `StatSheet` cannot be built without them. Combat depends on Core; nothing in Core depends on Combat.
2. Codex (`#12`) and Achievements (`#32`) **span Foundation and Presentation**: their profile stores (`CodexStore` at `user://codex.json`, `AchievementStore` at `user://achievements.json`) live in Foundation outside any save slot (`ADR-0011`, `TR-codex-001`), while their screens, tabs, and unlock toasts live in Presentation.
3. The LLM Game Master (`#29`) is **Parked (2026-11-15)**: the shipped game plays 100% offline on authored Event Engine templates, chains, stories, quests, and NPC interactions. Dormant `LlmClient` / `Narrator` code remains bounded by `EventValidator` budgets if ever unparked.
4. The Balance Harness (`#33`) is **Tooling**: it drives `GameSession` headlessly like any frontend.

## Module Ownership & Concurrency Model
Dependencies point down only. All gameplay code under `GameSession` is plain, single-threaded `RefCounted` GDScript: no `Node`, no scene, no autoload, and no self-spawned threads. The shipped game uses **exactly two bounded concurrency boundaries**:
1. **`BackgroundCall` (`ADR-0006` Decision 6):** the Game UI runs at most **one** session action or job (`new_game`, `load_dict`, `to_dict` + `SaveStore.write`, `shutdown`, turns) at a time on a single worker `Thread`, with **zero reads** from the UI while a job is active (`TooltipLayer.busy`, `TurnController` busy guard).
2. **`RatingService` (`ADR-0003` Decisions 13 & 13a, `ADR-0015` Tier 1):** seasonal Power Rankings batches (up to 60,000 fights/season under OQ3 Option A; `40,906` fights in `382.1 ms` / `5,976` pair fights in `59.7 ms`) now run primarily via **in-process scoped per-call native `std::thread` batching** (`"rating_workers": 0` default in `assets/data/combat_rating_workers.json`; zero global/static thread pools, zero `Variant`/`Object` touches on worker threads, cooperative atomic cancellation via `NativeBatchCancel`). Desktop **worker processes** (`rating_workers > 0`) spawned via `OS.create_process` with `-- --rating-worker` bootstrap user-arg dispatch and `TTD_RATING_WORKER=1` recursion guard (clamped to `threads=1`, reading atomic `data.bin` / `batch.bin` snapshots from recursively frozen `GameData`, `ADR-0012`) remain opt-in, with `WorkerThreadPool` and main-thread time-slicing as fallbacks; completed batches apply deterministically on the next season.

*(The debug terminal entry point is a `SceneTree` script running synchronously.)*

```text
Presentation:  Game UI (MapScreen, Windows, TooltipLayer)   Guidance (GameQuery, Advisor, StateSnapshot)
               Localization (Loc, LocaleFormat)   Codex/Ach UI   Debug Terminal (exempt)   Audio (FV)
                         \                  |                  /
                          v                 v                 v
Application:                        GameSession (ADR-0006: Actions, Jobs, Read-only peeks)
                                            |
Feature:  Event Engine · Combat/Ratings · Travel/Map/Provinces · Crafts/Market/Abode · WorldGen/WorldTicker · Sects/Ties/Quests ...
                    \            \              |              /            /              /
                     v            v             v             v            v              v
Core:            StatSheet (ADR-0013) <- Modifiers (#40) <- Effects (#41) <- Ladder/Realms (#8), Roots, Item DB, Techniques
                                            |
Foundation:  Config (DataRegistry/GameData) · Sim Core (RngUtils/Breakdown) · TextNorm · World DB · Time · SaveStore · CodexStore/AchievementStore
```

**Foundation**

| Module | Owns | Exposes | Consumes | Engine APIs (risk) |
|---|---|---|---|---|
| Config (`DataRegistry`, `GameData`, `ADR-0012`) | **67 top-level JSON files** in `assets/data/` (flat sorted scan; `assets/data/l10n/<locale>/` Tier-2 overlays strictly excluded from `_files` & `data.bin`), envelope-validated (`schema_version >= 1`) and recursively frozen via post-order `make_read_only()` | `DataRegistry.load_dir/freeze/validate_json_value`, typed `GameData` accessors (`gd.combat()`, `gd.realm(i)`, `gd.file(id)`, 10 O(1) indexes) | — | `FileAccess`, `DirAccess`, `JSON`, `make_read_only` (LOW; shallow `make_read_only` & `store_var` `EncodedObjectAsID` gotchas closed by `ADR-0012`) |
| Sim Core (`RngUtils`, `Breakdown`, `ADR-0002`, `ADR-0013`) | Seeded RNG helpers (`stable_hash` with string-embedded `game_seed`), explainable-number `Breakdown` (structured `to_dict().steps` + terminal `lines()`/`fmt()`) | `RngUtils`, `Breakdown` | — | `RandomNumberGenerator` (LOW); `Array.duplicate(true)` verified clean on 4.7.1 (Probe #1) |
| `TextNorm` (`src/core/text_norm.gd`, `ADR-0010`) | Pure-GDScript UTF-8 NFC normalization, Vietnamese/Latin diacritic folding, safe slot stems | `to_nfc`, `fold`, `safe_slot_stem` | — | Pure `String` / `PackedByteArray` (LOW; zero gameplay or UI imports) |
| World DB (`WorldDB`, `ADR-0011`, `ADR-0014`) | All people, provinces, places, sects, items, ties, quests, events, and 20 baseline tables + Phase C2 21st table (`"auctions": "c"`); lazy indexes (`_living`, `_owner_ix`, `_tie_ix`, `_tie_pair`, `_tie_hook`, `_hook_dirty`, `_kids_ix`, `_event_index`) | `add`, `get_record`, `find`, `living`, `items_of`, `ties_of`, `tie_between`, `hook_ties`, `mark_hook_dirty`, `events_of`, `prune_events`, `to_dict`, `from_dict` | — *(zero Config dependency)* | Signals only (LOW) |
| Time & Turn (`#4`, `ADR-0014`) | Season clock held by `GameSession`, `S0` rollover (`OQ-TT-4`), stepped multi-season handles | `season_index`, `clock_label`, `multi_begin/step/continue/end` | Config, Sim Core, World DB | none |
| Save/Load & Profile Stores (`SaveStore`, `CodexStore`, `AchievementStore`, `ADR-0011`, `ADR-0007`) | Slot saves under `user://saves/<slot>.json` (`SAVE_VERSION = 3` + fail-closed `w_meta`, full `WorldDB` snapshot, `64 MiB` read cap) and profile stores (`user://codex.json`, `user://achievements.json`, outside saves); crash-safe `<dst>.tmp` → `<dst>.swap` → `<dst>` writes + profile `<dst>.corrupt.<ts>.bak` quarantine | `SaveStore.write/read/list_slots/delete`, `CodexStore`, `AchievementStore` (`take_notice()`) | `TextNorm`, World DB, session state (opaque to `SaveStore`) | `FileAccess`, `DirAccess`, `JSON`, `ProjectSettings` (LOW; `store_string() -> bool` verified 4.7.1) |
| LLM transport (`LlmClient`, **Parked 2026-11-15**) | Dormant HTTP exchange code only; never invoked in shipped offline gameplay | `chat(messages, json_mode)` (dormant) | Config | `HTTPClient` (dormant / off shipping path) |

**Core (rules kernel)**

| Module | Owns | Exposes | Consumes |
|---|---|---|---|
| Character Stats (`StatSheet`, `ADR-0013`) | Single unidirectional modifier-provider hub (`StatSheet.build()` 8-phase acyclic order), ephemeral value object never cached across turns/jobs, kind partitioning & positive-sum curves | `build`, `add_mod`, `total`, `mult`, `total_except_kind`, `effective`, `tree_breakthrough`, `scoped_lines`, `Breakdown` | Roots, Modifiers, Realms/`Ladder`, every provider through `add_mod()` |
| Realms & Bottlenecks (`Ladder`, `#8`, `ADR-0013`) | Authoritative `cultivation_realms.json` (`1..110` levels, 5 realms, 4 stages) and all level/stage/cost/point arithmetic | `Ladder` static API + `GameData.realm*()` | Config |
| Modifiers (`#40`) | Catalogue of stats, scopes, layers (`L1`–`L5`), and operations | Modifier records and scopes | Config |
| Effects (`#41`) | Shared JSON Effect record format and Status Catalogue | Records only (`ADR-0001` puts the fight interpreter in Combat) | Modifiers |
| Roots (`#6`), Item DB (`#13`), Techniques (`#9`) | Their records, sets, and stat providers | Provider lines to `StatSheet` | Config, World DB |

**Feature (where ownership is easy to get wrong)**

| Module | Owns | Must not |
|---|---|---|
| Combat engine (`Fight` facade, `RatingProfile`, `FightBackend`, single C++17 `fight_core`, `ADR-0001`, `ADR-0015`) | Single C++17 fight engine (`native/fight_core/src/` shared by Godot GDExtension and Python `native/fight_core/c_api/`), `CombatConstants.from_game_data(gd)` (weak-cached), `NativeLibrary` + `FightBackend.compile_build_file()` (`0.049 ms` R0–R4 avg), `NativeLadder`, `NativeBatchCancel`, scoped per-call `std::thread` batching, thin 70-line `fight.gd` facade, and native-only `FightBackend` selector (`ClassDB`-only lookup of `FightCore`; explicit error + `null` on missing library, zero silent fallback, zero parse errors) | Touch `WorldDB`, `GameSession`, or scenes; mutate a profile; apply life costs (caller applies them); bypass `GameData` via `FileAccess`; call engine APIs/GDScript callbacks, touch `Variant`/`Object` on worker threads, or hold global/static thread pools or static mutable state in C++; name `FightCore` directly in GDScript; re-introduce a duplicate GDScript or pure-Python fight loop |
| `FighterCompiler` (Combat's adapter) | Compiling `Character` + `StatSheet` into compact build-file dicts (`build_swap_baseline()` / `character_build_file_with_item_swap()`) and immutable `FighterProfile`s / direct `NativeProfile`s via `FightBackend.compile_build_file()` | Write to `WorldDB`; it reads `Character` and `WorldDB` **read-only** (`ADR-0001`, `ADR-0013`) |
| Power Rankings (`RatingService`, `RatingWorkerPool`, `ADR-0003`, `ADR-0015`) | Primary in-process scoped per-call `std::thread` batching (`"rating_workers": 0` default, `run_pairs_batch` / `run_panels_batch` with `ScopedProbeTeam` / `run_mirrors_batch` / `stable_hash_probe`, `NativeLadder` `< 1 ms` skipping `RatingLadder.prebuild(0..4)`), opt-in `-- --rating-worker --fight-backend=<resolved>` subprocesses (`> 0`, `TTD_RATING_WORKER=1` clamped to `threads=1`), Elo ladder, `cast_ratings.json` precompute + digest validation (no backend hash in `data_version`/`asset_digest`, OQ1), O(1) `world_fight`, closed-form `rating_clash` (wars only) | Spawn workers with `-s` (stripped in 4.7.1 release templates); run full fights on the main thread during seasonal batches; mutate `WorldDB` from a worker |
| Đạo Đồ (`DaoDoTree`, `DaoDoAllocator`, `#10`, `ADR-0004`, `ADR-0015`) | Loading frozen hand-drawn v5 map `assets/data/dao_do_map.json` (8,051 nodes / 7,289 Dao marks / 55 tree Effects) and NPC allocation (`TR-meridian-001`) via same-DLL `DaoDoAllocator` (`NativeDaoDoGraph`, `NativeDaoDoConfig`) through `ClassDB`-only `native_dao_do_allocator.gd` (`0.091 ms` at 566 pts, `20.82 ms` / 1,000 NPCs; GDScript fallback/oracle retained via `BuildGenerator.force_gdscript_allocator`) | Re-introduce the retired procedural tree generator, split `DaoDoAllocator` into a separate DLL, or read JSON outside `GameData` |
| The Way (`DaoWay`, `#39`, `ADR-0016`) | Flat-indexed `assets/data/dao.json` (`schema_version: 1`, 12 flagship Ways Alpha -> 94 Phase D, `110–170` nodes/Way), shared skill-point pool (`dao_node_cost = 2`, `dao_premium = 1.0`, Locked Ruling A1), deterministic keyed `dao_glimpse` offers, `SAVE_VERSION = 3` additive persistence + data-removal refunds, `StatSheet` Phase 8 (`KIND_WAY`), shared `combat_effects.json` + single C++17 `FightCore` compilation, `RatingService.build_sig(p)`, Core Formation+ NPC `P_npc` / `power_mult`, and `DaoDoScreen` `D1` Tab 3 (`WayGraphView`) + `WayGlimpseModal` | Read `dao.json` outside `GameData`, create a separate currency or C++ engine fork, bump `SAVE_VERSION` to `4`, route Way breakthrough lines through `KIND_TREE`, or use global RNG / `stable_hash % N` |
| Event Engine (`#23`, `#31` Quests) | Authored offline templates, chains, stories, flags, hooks, NPC events, budgets, validator, resolver | Block on network calls (`#29` LLM parked) or allow any event value outside its budget |
| World Gen (`#27`, `ADR-0009`), Provinces (`#48`, `ADR-0008`), Living World (`#28`, `ADR-0014`) | Authored `world_continent.json` (705 provinces) & `world_history.json` (1,909 cast, 50 active / 11 fallen sects), per-life fills (`>= 5,000` cultivators), canonical `S1..S11` seasonal tick | Instantiate `Character`/`StatSheet` per NPC inside `WorldTicker.tick()`; run full fights for NPC-vs-NPC world duels |
| Crafts (`#14`–`#19`), Market (`#20`), Regional Economy (`#43`), Trade Goods (`#45`), Cave Abode (`#47`), Relationships (`#46`) | Their own stock, recipes, diagrams, home works, and sparse `6/16` ties (`S8b`) | Read Combat internals directly (expose read-only combat/stat contributions only); violate `MoneyLedger` conservation |

**Application facade: `GameSession` (`ADR-0006`).** Owns the season clock, the player, pending blockers/events, and one `RandomNumberGenerator` stream, exposing marked `## Action.`, `## Job.`, and `## Read-only.` methods returning `{ok, lines, events, ...}`. No lower module holds a back-pointer to `GameSession`.

**Presentation**

| Module | Owns | Consumes |
|---|---|---|
| Game UI (`#37`, **built**; `ADR-0005`, `ADR-0006`, `ADR-0007`) | Map-centric 2D HUD (`MapScreen` over painted far paper + near relief continent), carved-hardwood & brass illustrated windows (`WindowHost`/`FullScreenHost`, `RosewoodTheme`, `UiScale`), `TooltipLayer` + `TooltipChain`, `DaoDoScreen`, `AbodeScreen`, `TribulationScreen`, `SuccessionScreen`, B2 fight screen, `"frontend"` save block | `GameSession` actions/jobs/peeks + `GameQuery`/`StateSnapshot`/`Advisor` (zero direct `WorldDB` or `session.player` access; zero reads during active `BackgroundCall` jobs) |
| Guidance Layer (`#35`: `GameQuery`, `Advisor`, `StateSnapshot`, onboarding hints) | Read-only 3-module query/diff/hint facade returning deep-copied pure-JSON snapshots | `GameSession` (read-only; zero `TerminalViews`/`TerminalIO` coupling) |
| Localization (`#34`: `Loc`, `LocaleFormat`, `ADR-0010`) | Dependency-injected `RefCounted` catalog/overlay loader (`TranslationDomain` + Tier-1 `.po`/`.mo` + Tier-2 `assets/data/l10n/<locale>/`) and locale-aware numeric/short-tier formatters (no Autoload, no `OptimizedTranslation`) | `l10n` config (`GameData`), `TextNorm`, `Breakdown.to_dict().steps` |
| Codex & Achievements UI (`#12`, `#32`) | `CodexWindow`, `SuccessionScreen`, Achievements book/toasts | Foundation `CodexStore` / `AchievementStore` via session/query APIs |
| Debug Terminal (`#36`) | Text I/O (`SceneTree` script, not a scene) and debug/cheat commands | `GameSession` API plus **permanent raw-access exemption** (`ADR-0006` D5); never sets the standard for Game UI |
| Audio (`#38`, Full Vision) | Sound & music (separate thread, not yet integrated) | Game UI, Event Engine |
| LLM Game Master / `Narrator` (`#29`, **Parked 2026-11-15**) | Dormant prompt/narration fallback wrapper only | Event Engine output; never changes state or runs in shipped offline play |

## Data Flow
This game has no gameplay frame loop; simulation is turn-based. Shipped frontends run at most one session action or job at a time on `BackgroundCall`'s worker thread with zero UI reads during execution (`ADR-0006` D6), while seasonal Power Rankings batches run off-process on atomic immutable snapshots (`ADR-0003` D13/13a, `ADR-0012`).

**1. The turn path (`S0` rollover + `S1..S11` tick, `ADR-0014`).**
```text
Frontend ── action / multi_step() ─► BackgroundCall worker thread ─► GameSession.<action>(args)
                                                                        │ _guard(): game? life_over? perk_pick? event? mercy?
                                                                        ▼
                                                                 S0 Outgoing Player Season (_pass_season)
                                                                   Core: StatSheet.build() → CultivationRules, CongPhap
                                                                   Feature: herbs, crafts, upkeep, Step 17 fresh sh=sheet() before old-age check
                                                                        │
                                                                        ▼
                                                                 Clock Advance (season += 1; year rollover)
                                                                        │
                                                                        ▼
                                                                 Incoming _yearly() (Spring) + WorldTicker.tick(rng, year, season)
                                                                   Fixed S1..S11 order: S6 Provinces.season → S7 WorldMoney.season,
                                                                   S8b TieTick (_hook_dirty), S11 Spring compaction & prune_events()
                                                                        │
                                                                        ▼
                                                                 Offline Event Engine: authored templates/chains/stories/hooks
                                                                   EventValidator clamps every number to budgets (#29 LLM parked)
Frontend ◄── {ok, lines, events, ...} (ADR-0006 D7) ◄──────────────────┘
```
- Multi-season actions (`closed_door`, `travel`, `retreat_until_ripe`, `seal_phu_bao`) run via the stepped handle protocol (`multi_begin` / `multi_step` / `multi_continue` / `multi_end`, `ADR-0006`, `ADR-0014`) so bulk waits stay interruptible without violating Formula I budgets or blocking UI frames.
- A *shipped* frontend never reads or writes `db` or `player` directly (`ADR-0006`); it reads exclusively through action returns (`result.events`), marked `GameSession` read peeks, and the `#35` Guidance facade (`GameQuery` / `StateSnapshot` / `Advisor`).

**2. Events, signals, and fights.**
Systems communicate by return value and `result.events` (`ADR-0006` D7) plus a drained notice queue. Gameplay rules never depend on a signal listener, so headless and UI runs are bit-for-bit identical; `life_ended`, `breakthrough_succeeded`, and `WorldDB`'s two signals are retained for the Debug Terminal and tests only, whereas shipped Game UI reads `result.events`. For player fights (`ADR-0001`, `ADR-0002`), the Event Engine builds a `FightRequest`, `CombatService.resolve` compiles both fighters and runs one `Fight` seeded with exactly one `rng.randi()` draw from the session stream, and returns a `FightResult`; the caller applies `life_costs`. NPC-vs-NPC world duels resolve in O(1) via `RatingService` fight-based ratings (`ADR-0003`, 1 session draw on a keyed seed; closed-form `rating_clash` stays only for wars).

**3. Save / load and profile stores (`ADR-0011`, `ADR-0007`).**
```text
Save (off-main-thread job):
  Main thread: MapScreen deep-copies 4-key "frontend" block (ADR-0007) → passes into BackgroundCall job
  Worker:      GameSession.to_dict() (drains in-flight rating batch first; SAVE_VERSION = 3; stringified 64-bit
                 seed/rng_seed/rng_state; full 20/21-table WorldDB.to_dict(); w_meta compatibility stamps;
                 pending_event/meta, life_over, epitaph, cheated, edge, co_duyen_used, rating_current)
               → attaches out["frontend"] → SaveStore.write(slot, out)
               → crash-safe Windows backup-swap: <dst>.tmp → <dst>.swap → <dst> (user://saves/<slot>.json)

Load (off-main-thread job):
  Worker:      SaveStore.read(slot) (64 MiB defensive cap; orphan .swap recovery; corrupt saves untouched → null)
               → GameSession.load_dict(d): pre-mutation version check (v1 migrates, v2 refused, v3 loads) +
                 fail-closed w_meta gates (provinces_version, world_data_version; ADR-0008/0009/0011)
               → WorldDB.from_dict → per-record migrations → _wire() rebuilds services → Character.from_dict
  Main thread: applies returned "frontend" block (outliner_pins & UI convenience keys)
```
- `SAVE_VERSION` stays `3` with fail-closed `w_meta` version gates (`ADR-0011` D3 — superseding the v1 proposal for a `SAVE_VERSION = 4` bump). Authored static world data (`world_continent.json`, `world_history.json`, `dao_do_map.json`) lives in `assets/data/`, while the save persists the mutated live `WorldDB` tables without worldgen replay (`TR-save-003` reconciled in `ADR-0011` D4).
- Cached objects (`FighterProfile`, `StatSheet`) are never serialized and always rebuilt on demand.
- **Profile stores (`CodexStore` `user://codex.json`, `AchievementStore` `user://achievements.json`):** live outside any save slot (`TR-codex-001`, `ADR-0011` D5), use the identical `<dst>.swap` write protocol, and quarantine corrupt files to `<dst>.corrupt.<ts>.bak` with a one-time `take_notice()` alert.

**4. Initialisation order (`ADR-0012`, `ADR-0004`, `ADR-0010`).**
```text
1. GameData.load_from()   → DataRegistry.load_dir("res://assets/data"): sorted flat scan of 67 JSONs
                            (fail-fast full-scan error accumulation; schema_version >= 1; excludes assets/data/l10n/)
                          → optional pre-session CLI --set / test overrides → setup() (10 O(1) indexes)
                          → freeze() (idempotent post-order recursive make_read_only())
2. CombatConstants        → CombatConstants.from_game_data(gd) (single-reader; load_file() retired per ADR-0012)
3. DaoDoTree.load_map(gd) → loads frozen hand-drawn v5 map assets/data/dao_do_map.json (ADR-0004; generator retired)
4. Profile & Loc init     → CodexStore & AchievementStore load (quarantine-safe); Loc(l10n_cfg) loads Tier-1 .po/.mo
                            into TranslationDomain + Tier-2 assets/data/l10n/<locale>/ overlays (ADR-0010)
5. LlmService(gd)         → dormant parked stub (#29 parked 2026-11-15)
6. GameSession._init(...) → holds frozen gd, llm, tree, codex, achievements
7. new_game(seed, spec)   → off-thread job: rng.seed → WorldGenerator.generate → db → _wire() → player → sync_player
   load_dict(d)           → off-thread job: fail-closed version & w_meta gates → WorldDB.from_dict → _wire()
```
Services depend on `db` and therefore exist only after `new_game` or `load_dict`. Direct `FileAccess` reads of `assets/data/*.json` outside `DataRegistry` (`CombatConstants.load_file()`, `game_menu.gd:80`, `character_window.gd:1569`) are retired under `ADR-0012`.

## API Boundaries
Engine types crossing gameplay boundaries are `RefCounted`, `RandomNumberGenerator`, `Signal`, `Dictionary`, `Array`, and `Packed*Array`. No `Node` or `Resource` crosses a gameplay boundary (Godot `Translation` / `TranslationDomain` resources live strictly inside Presentation's `Loc` service), and `Dictionary[K, V]` is unused.

**1. `GameSession`, the application facade (`ADR-0006`)**
```gdscript
# Actions (## Action.) — return {ok: bool, lines: Array[String], events: Array, ...}. Never throw, never print.
func cultivate(seasons: int) -> Dictionary                      # also closed_door, travel, craft, equip, breakthrough, choose ...
func multi_begin(kind: String, params: Dictionary) -> Dictionary
func multi_step() -> Dictionary
func multi_continue() -> Dictionary
func multi_end(opts: Dictionary = {}) -> Dictionary
# Jobs (## Job.) — one at a time, off the main thread via BackgroundCall
func new_game(seed_v: int, spec: Dictionary) -> Dictionary
func load_dict(d: Dictionary) -> Dictionary
func to_dict() -> Dictionary                                    # SAVE_VERSION = 3; drains rating batch first
func shutdown() -> void
# Read-only peeks (## Read-only.) — never mutate to_dict() or RNG state
func pending_blocker() -> Dictionary                            # life_over -> perk_pick -> event -> mercy -> none
func clock_label() -> String
func player_power() -> Dictionary                               # pure peek; "?" when stale/provisional
func sheet() -> StatSheet                                       # ephemeral per call; never cached across jobs
```
- **Frontend rule (`ADR-0006`):** Shipped frontends (`src/ui/`) interact strictly through these methods and the `#35` Guidance boundary (enforced by `tests/integration/ui/ui_frontend_rule_test.gd` and a zero-`WorldDB`-import lint).
- **Permanent Debug Terminal exemption (`ADR-0006` Decision 5):** The Debug Terminal (`#36`) holds a **permanent** raw-access exemption for debugging/cheats (user rulings 2026-11-13 & 2026-11-29) and never sets the standard for Game UI.

**2. Guidance 3-module read boundary (`#35`: `GameQuery`, `StateSnapshot`, `Advisor`, `ADR-0006`)**
- `GameQuery` (`src/gameplay/session/game_query.gd`): static, read-only queries returning pure-JSON deep copies (`duplicate(true)` verified on 4.7.1) with zero `TerminalViews`/`TerminalIO` coupling.
- `StateSnapshot` & `Advisor`: read-only diff/change-line snapshots and guidance hints; never mutate ratings or world state.

**3. `DataRegistry` & `GameData` (`#1` Config, `ADR-0012`)**
- `DataRegistry`: `load_dir(dir_path) -> bool`, `freeze()`, `is_frozen()`, `validate_json_value(v)` (rejects `TYPE_OBJECT` / `EncodedObjectAsID`), `is_json_int(v)` (`[-2^53, 2^53]`).
- `GameData`: `load_from(dir)`, `setup(reg)`, `freeze()`, `file(file_id) -> Dictionary`, and typed system accessors; `CombatConstants.from_game_data(gd)` is the sole runtime combat-constants loader.

**4. `StatSheet` & `Ladder` (`#7`, `#8`, `#40`, `ADR-0013`)**
- `StatSheet.build(c, gd, db, tree) -> StatSheet`: single unidirectional Core provider hub (acyclic 8-phase order); exposes `add_mod`, `total`, `mult`, `total_except_kind`, `effective`, `tree_breakthrough`, `perk_breakthrough`, `scoped_lines`.
- `Breakdown`: every derived number carries an explainable `Breakdown`; UI consumes structured `to_dict().steps` formatted via `LocaleFormat`, while plain-text `lines()`/`fmt()` are restricted to Debug Terminal/logs/tests.
- `Ladder` & `GameData.realm*()`: authoritative `1..110` realm-ladder contract (`TR-realms-001`); no caller hardcodes realm counts or level bounds.

**5. `TextNorm` (Foundation) & `Loc` / `LocaleFormat` (Presentation) (`#34`, `ADR-0010`)**
- `TextNorm` (`src/core/text_norm.gd`): `to_nfc(text)`, `fold(text)`, `safe_slot_stem(text, max_bytes = 64)` — stateless Foundation utility shared without violating `ADR-0006`.
- `Loc` (`src/ui/l10n/loc.gd`, dependency-injected `RefCounted`, no Autoload): `set_locale`, `t`, `tn`, `resolve_data`, `render_quest` (`TR-quests-001`), `render_chronicle`, `locale_changed` signal; owns `LocaleFormat` (`format_int`, `format_decimal`, `format_pct`, `format_short_number`).

**6. Event Engine (`#23`, `#31`)**
- `Narrator.generate_event(ctx, rng, template_id) -> Dictionary`, `EventValidator.normalize(raw, ctx, rng, source) -> Dictionary`, `EventResolver.resolve(c, sheet, rng, event, index) -> Dictionary`. Runs 100% offline on authored templates/chains/stories/hooks; `EventValidator` clamps every value to its budget and drops unknown effects.

**7. Combat & Power Ratings (`ADR-0001`, `ADR-0003`, `ADR-0015`)**
- `CombatService.resolve(FightRequest) -> FightResult`: pure, synchronous, seeded (1 session draw); delegates through native-only `FightBackend.run(...)` (`ClassDB`-only lookup of native `FightCore`, `NativeLibrary`, `NativeLadder`, `NativeBatchCancel`; explicit error + `null` if native library is missing with zero silent fallback and zero parse errors; one boundary call per fight using cached immutable `NativeConstants`/`NativeProfile` handles or direct `FightBackend.compile_build_file()`, `fight.gd` thin 70-line facade); caller applies `life_costs`. `MarketEval` and `MarketAuctions` reuse `FighterCompiler.build_swap_baseline()` + `character_build_file_with_item_swap()` + Clone A + `run_mirrors_batch`. Python tooling (`tools/design/combat_sim/`) invokes the same Godot-free C++17 headers (`native/fight_core/src/` + `pack_common.hpp`) via `native/fight_core/c_api/` and stdlib `ctypes` (`_native_pack.py`, `_native_bridge.py`) with unified `PCG32` RNG.
- `RatingService`: primary in-process scoped per-call `std::thread` batching (`"rating_workers": 0` default in `combat_rating_workers.json`; `pack_ladder`, `scale_profile_rung`, `run_pairs_batch`, `run_panels_batch` with `ScopedProbeTeam`, `run_mirrors_batch`, `stable_hash_probe`) with opt-in `-- --rating-worker --fight-backend=native` subprocesses (`rating_workers > 0`, `TTD_RATING_WORKER=1` clamped to `threads=1`, atomic `data.bin` / `batch.bin`), digest-validated `cast_ratings.json` precompute + Rule 16 fallback (no backend hash in `combat_rankings.json:data_version` or `cast_ratings.json:asset_digest`, OQ1), O(1) `world_fight` (1 session draw), closed-form `rating_clash` for wars.

**8. `SaveStore` & Profile Stores (`ADR-0011`, `ADR-0007`)**
- `SaveStore`: `write(slot, data) -> int`, `read(slot) -> Variant`, `list_slots() -> PackedStringArray`, `delete(slot) -> int` (opaque JSON, `<dst>.swap` backup-swap, `64 MiB` cap, injectable file-ops seam).
- `CodexStore` & `AchievementStore`: profile-scoped persistence outside saves with `<dst>.corrupt.<ts>.bak` quarantine and `take_notice() -> String`.

**9. `LlmService` (`#29`, Parked 2026-11-15)**
- Dormant interface (`use`, `json_call`, `text_call`) retained as fallback-safe mock/stub only; never required by shipped gameplay.

## ADR Audit
The 2026-11-22 review (`docs/architecture/architecture-review-2026-11-22.md`) returned `FAIL` with 6 ADRs (`4` Accepted, `2` Proposed) and `12` coverage gaps across Foundation, Core, and World Scale. As of `2026-12-02`, **all 16 ADRs (`ADR-0001` through `ADR-0016`) are `Accepted`** with **0 dependency cycles**, including `ADR-0015` (Native Fight Core + Single-Engine Collapse + Tier 1 Native Optimizations) and `ADR-0016` (The Way 94-Way Graph Loader, Shared-Pool Persistence & Combat/UI Contract, accepted under overnight M3 authorization for morning user review, closing `TR-dao-001`).

| ADR | Layer | Status | Engine Compat (4.7.1) | GDD / TR Coverage | Track 2 / Pre-Production Follow-ups |
|---|---|---|---|---|---|
| `ADR-0001` Combat Engine in Godot | Core | **Accepted** *(amended 2026-12-01: Stage 1 + Stage 2 collapse)* | ✅ (HIGH risk; thin 70-line `fight.gd` facade + compilers/loaders in GDScript; fight hot loop retired into `ADR-0015` C++17 engine) | `#21`, `#21a`, `#21b`, `#40`, `#41`, `#13`, `#7`; `TR-combat-001`, `002`, `TR-effects-001`, `TR-sim-001` | GDScript hot loop and Python `engine.py` simulation loop retired (`ADR-0015` Stages 1 & 2); rule changes land once in `native/fight_core/src/`, guarded by `tests/parity/expected/*.json` golden fixtures |
| `ADR-0002` Random Streams | Foundation / Core | **Accepted** *(amended 2026-11-29)* | ✅ (LOW risk; `RandomNumberGenerator`, project `stable_hash`) | `#2`, `#23`, `#31`, `#44`; `TR-sim-001`, `TR-sim-002` (D6), `TR-quests-001`, `TR-power-002` | Enforce D4 string-embedded `game_seed` & zero `stable_hash % N` in Track 2 |
| `ADR-0003` Fight-Based Power Ratings | Feature | **Accepted** *(amended 2026-11-22, 2026-11-29)* | ⚠️ MEDIUM (`OS.create_process`/`WorkerThreadPool` NOT SOURCEABLE; `-s` stripped in 4.7.1 release templates) | `#44`, `#21`; `TR-combat-003`, `TR-power-001`, `TR-power-002` | **Critical Track 2 fix (D13a):** replace `-s` with `-- --rating-worker` bootstrap user-arg dispatch + `TTD_RATING_WORKER=1` sentinel; re-verify release export |
| `ADR-0004` Đạo Đồ from the Drawn Map | Feature | **Accepted** | ✅ (LOW risk; JSON + `Dictionary`) | `#10`; `TR-dao-002`, `TR-meridian-001` (with `ADR-0014`) | 4 remaining out-of-fight tree Effects; release-export `TR-meridian-001` timing check |
| `ADR-0005` Tooltip Layer | Presentation | **Accepted** *(2026-11-29, with `ADR-0006`)* | ⚠️ HIGH (4.6 dual focus; 4.7 `AccessibilityServer.AccessibilityLiveMode` & tri-state `int` verified Probe #4) | `#37`, `design/ux/hud.md`; `TR-ui-001`, `TR-ui-002` | **Pre-Production QA gate:** visible-window release-export tooltip demo (`1280x720` & `1920x1080`) + NVDA/Narrator screen-reader check |
| `ADR-0006` `GameSession` Facade & Frontend Rule | Application / Presentation | **Accepted** *(2026-11-29, with `ADR-0005`)* | ✅ LOW facade / MEDIUM `Thread` (`duplicate(true)` verified Probe #1; `BackgroundCall` error checked on 4.7.1) | `#4`, `#35`, `#36`, `#37`; `TR-session-001`, `TR-sim-001` | Track 2 compliance fixes (`WorldDB` UI ban, `GameQuery -> TerminalViews` removal, `TurnController` guards, off-thread `old.shutdown()` reaping) |
| `ADR-0007` Frontend's Own Block in Save Files | Presentation | **Accepted** *(amended 2026-11-29)* | ✅ (LOW risk; plain `Dictionary` + `JSON`) | `#5`, `#37` | Land pre-job main-thread `"frontend"` snapshot + 4-key typed schema in Track 2 |
| `ADR-0008` Provinces as World Records | Feature / World | **Accepted** *(amended 2026-11-29)* | ✅ (LOW risk; `WorldDB` + `JSON`) | `#48`, `#43`, `#25`; partial `TR-travel-001` | Reconciled `provinces_version` & `Provinces.season` errata; monitor `AC-PV-24` (`<= 5 ms`) |
| `ADR-0009` The World-Depth Export | Tooling / Feature | **Accepted** | ✅ (LOW risk; Python exporters + `JSON`) | `#27`, `#26`, `#42`, `#46`; partial `TR-travel-001` | `world_data_version` fail-closed gate wired under `ADR-0011` |
| `ADR-0010` String Externalization, Localization & `TextNorm` | Presentation / Foundation | **Accepted** *(2026-11-29)* | ✅ HIGH risk **empirically verified** (Probes #4 & #5: raw `.po`/`.mo`, `TranslationDomain`, no `OptimizedTranslation`, tri-state AccessKit, `FEATURE_IME`) | `#34`, `#37`, `#3`, `#5`, `#31`; `TR-ui-001`, `TR-quests-001` | Land `TextNorm` (`src/core/text_norm.gd`) in Track 2; build `Loc`/`LocaleFormat` + `.po`/overlay catalogs in M3 |
| `ADR-0011` Save Format & `WorldDB` Persistence | Foundation | **Accepted** *(2026-11-29)* | ✅ (LOW I/O; MEDIUM `BackgroundCall` `Thread`; `store_string()->bool` & `duplicate(true)` verified) | `#3`, `#5`, `#12`, `#32`, `#31`, `#20`; `TR-save-001`, `002`, `003`, `TR-codex-001`, `TR-quests-001` | Track 2 P0s: `<dst>.swap` backup-swap, fail-closed `w_meta`, 64-bit stringified `seed`, slot deletion + rolling autosave, `64 MiB` cap, profile `.corrupt.<ts>.bak` quarantine |
| `ADR-0012` Data-Driven Config & Worker Snapshot Contract | Foundation | **Accepted** *(2026-11-29)* | ✅ LOW I/O / MEDIUM IPC **empirically verified** (Probes #1–#3: shallow `make_read_only`, `store_var` `EncodedObjectAsID` guard) | `#1`, `#41`, `#44`; `TR-effects-001`, `TR-sim-001` (+ new Foundation config TRs in Wave 3) | Track 2 P0s: `DataRegistry.freeze()`, `schema_version >= 1`, `validate_json_value()` `TYPE_OBJECT` guard, retire `CombatConstants.load_file()` & UI `FileAccess` bypasses, atomic `data.bin` |
| `ADR-0013` `StatSheet`, Provider Interface & Realm Ladder Contract | Core | **Accepted** *(2026-11-29)* | ✅ (LOW risk; `duplicate(true)` verified Probe #1) | `#7`, `#8`, `#40`, `#2`, `#11`; `TR-stats-001`, `TR-modifiers-001`, `TR-realms-001`, `TR-sim-001` | Track 2 P0s: Step 17 fresh `sh = sheet()` rebuild, `Breakdown` structured `to_dict().steps` & `1e-6` epsilon, `ProgressionEdges.add_protagonist_mods` inside `StatSheet.build()`, remove hardcoded realm bounds |
| `ADR-0014` World Scale, Tick Order & Simulation Budget | Foundation / Feature | **Accepted** *(2026-11-29)* | ⚠️ MEDIUM (`Thread` / `OS.create_process` NOT SOURCEABLE; shares `ADR-0003` D13a & `ADR-0006` D6) | `#3`, `#4`, `#8`, `#13`, `#24`, `#28`, `#46`, `#48`; `TR-world-001..004`, `TR-items-001`, `TR-meridian-001`, `TR-combat-003`, `TR-power-001`, `002` | **Milestone 0 Track 2 profiling gate:** optimize `WorldTicker.tick()` from `~459 ms` baseline to `<= 150 ms` mean / `<= 250 ms` p99 at `>= 5,000` cultivators & `~200,000` items; add `WorldDB.prune_events()` & S11 compaction |
| `ADR-0015` Native Fight Core (C++ GDExtension) | Core | **Accepted** *(2026-12-01; amended for Single-Engine Collapse Stages 1 & 2 and Tier 1 Native Optimizations)* | ✅ HIGH **empirically verified** (`godot-cpp 10.0.0-stable` `api_version=4.7` + Godot-free `c_api/` `ctypes` bridge; full port `0.2931 ms/fight` = **145.18×** over tuned GDScript; Tier 1: `SeasonBatch` `382.1 ms` / `59.7 ms` pairs = **162×**, `DaoDoAllocator` **77.4×** / **29.8×**, `compile_build_file()` **31.4×** / **~90×** R3, `49/49` exact `<= 7.28e-12`, `113/113` `test_engine.py`, 371-case balanced run 0 Tier-1 failures, CI Linux `.so` + multi-threaded ASan/UBSan + Windows 3 DLLs 0 MinGW deps + `--mode=missing_dll`) | `#21`, `#41`, `#44`, `#10`, `#20`; `TR-combat-001`, `002`, `TR-effects-001`, `TR-power-001`, `002`, `TR-meridian-001`, `TR-sim-001`, `002` | **Complete:** single C++17 engine (`native/fight_core/src/` + `pack_common.hpp`), scoped per-call `std::thread` batching (`rating_workers: 0` default), `DaoDoAllocator`, and `NativeLibrary` + `compile_build_file()` live; maintain `pack_common.hpp` + `native_pack.gd` + `_native_pack.py` alignment & `tests/parity/expected/*.json` golden snapshots |
| `ADR-0016` The Way 94-Way Graph Loader, Shared-Pool Persistence & Combat/UI Contract | Core / Feature / Presentation | **Accepted** *(2026-12-02, overnight M3 authorization; flagged for morning user review)* | ✅ LOW data/sim (`DataRegistry` recursive `freeze()`, pure JSON, `duplicate(true)`); HIGH UI AccessKit/IME inherited & verified (`ADR-0005` / `ADR-0010`) | `#39`, `#10`, `#7`, `#21`, `#23`, `#41`, `#44`; **`TR-dao-001`**, `TR-config-001`, `TR-stats-001`, `TR-modifiers-001`, `TR-effects-001`, `TR-save-001`, `002`, `TR-ui-002`, `TR-session-001` | Execute `m3-the-way-alpha` `story-001` through `story-004` (12 flagship Ways, `< 15 ms` / `<= 4 MB` 94-Way stress test, `StatSheet` Phase 8, `FightCore` capstone parity, `DaoDoScreen` Tab 3 + Glimpse modal screenshots); expand remaining ~82 Ways in Phase D |

**Acyclic ADR Dependency Order (verified 0 cycles, 2026-12-02):**
- **Root:** `ADR-0001`
- **Tier 1:** `ADR-0002` → `0001`; `ADR-0003` → `0001, 0002`; `ADR-0004` → `0001, 0002`
- **Tier 2:** `ADR-0012` → `0003`; `ADR-0015` → `0001, 0003`; `ADR-0010` → `0002, 0012`; `ADR-0013` → `0001, 0004, 0012`
- **Tier 3:** `ADR-0006` → `0002, 0003, 0010, 0012, 0013`; `ADR-0005` → `0006, 0010, 0013`; `ADR-0008` → `0002, 0006`; `ADR-0009` → `0001, 0002, 0004, 0006, 0008`
- **Tier 4:** `ADR-0011` → `0002, 0006, 0008, 0009, 0010, 0012`; `ADR-0007` → `0006, 0011`; `ADR-0014` → `0001, 0002, 0003, 0004, 0006, 0008, 0009, 0011, 0012, 0013`
- **Tier 5:** `ADR-0016` → `0001, 0002, 0003, 0004, 0005, 0006, 0010, 0011, 0012, 0013, 0014, 0015`

## Technical Requirements & Required ADRs
The single source of truth for Technical Requirements is **`docs/architecture/tr-registry.yaml`** (`34` registered TRs: `32` active, `2` deprecated `TR-llm-001`/`TR-llm-002` while `#29` LLM Game Master is parked) paired with the traceability matrix in **`docs/architecture/requirements-traceability.md`** (refreshed in `docs/architecture/architecture-review-2026-11-29.md` across all 47 GDDs and all 14 Accepted ADRs: `30/32` active TRs = `93.8%`, `100%` critical TRs covered). This document intentionally avoids duplicating the row-by-row TR table so requirement text cannot drift.

**Status of the 10 Required ADRs identified in Version 1:**

| v1 Item | Architecture Area | TRs Covered | Current Status (2026-11-29) |
|---|---|---|---|
| **#1** | Save format, migration policy & profile stores | `TR-save-001..003`, `TR-codex-001`, `TR-quests-001` | **Accepted:** `ADR-0011` (with `ADR-0007` for `"frontend"` block; retains `SAVE_VERSION = 3` + fail-closed `w_meta`) |
| **#2** | `GameSession` facade, frontend rule & terminal exemption | `TR-session-001` | **Accepted:** `ADR-0006` (accepted with `ADR-0005`; permanent terminal exemption) |
| **#3** | Random-stream policy | `TR-sim-001`, `TR-sim-002`, `TR-quests-001`, `TR-power-002` | **Accepted:** `ADR-0002` (amended 2026-11-29 for D4 & D6) |
| **#4** | Stat sheet, provider interface & realm ladder | `TR-stats-001`, `TR-modifiers-001`, `TR-realms-001` | **Accepted:** `ADR-0013` |
| **#5** | Data loading, validation & worker snapshots (`GameData`) | `TR-effects-001`, `TR-sim-001` | **Accepted:** `ADR-0012` |
| **#6** | World scale, tick order & simulation budget | `TR-world-001..004`, `TR-items-001`, `TR-meridian-001`, `TR-combat-003`, `TR-power-001` | **Accepted:** `ADR-0014` (with `ADR-0003` for off-process rating batches) |
| **#7** | Fixed-world map pipeline & 94 Ways | `TR-travel-001`, `TR-dao-001` | **Closed:** continent provinces & world-depth pipeline covered by **Accepted `ADR-0008`** & **`ADR-0009`**; `#39` The Way (`TR-dao-001`, 94-Way ~150-node graph architecture) covered by **Accepted `ADR-0016`** (2026-12-02, overnight M3 authorization) |
| **#8** | LLM transport & async calls | `TR-llm-001`, `TR-llm-002` *(deprecated)* | **Parked (2026-11-15)** with `#29` LLM Game Master; no ADR needed unless unparked |
| **#9** | Game UI framework, localization & accessibility | `TR-ui-001`, `TR-ui-002`, `TR-quests-001` | **Accepted:** `ADR-0005` (tooltips & AccessKit) + **`ADR-0010`** (string externalization, typography, `Loc`/`LocaleFormat`, `TextNorm`, AccessKit/IME) |
| **#10** | Combat presentation (fight log & UI) | — | **Built** (B2 fight screen & formation diagram editor shipped); optional future ADR only if presentation architecture changes |

**Deferred to implementation / later milestones:**
- `#38` Audio architecture & implementation (Full Vision; separate thread).
- Phase D expansion of the remaining ~82 of the 94 Ways in `assets/data/dao.json` (data-only using `ADR-0016`'s M3 Alpha schema and linter).

## Architecture Principles
1. **The simulation is headless and deterministic; every frontend is a client.** Gameplay code under `GameSession` is single-threaded `RefCounted` logic with zero UI, scene, or thread knowledge (`TR-sim-001`). Bounded concurrency lives exclusively at the two documented boundaries: `BackgroundCall`'s single-job worker thread (`ADR-0006` D6) and `RatingService`'s off-process workers (`ADR-0003` D13/13a).
2. **Every number is data and every number explains itself.** All gameplay values load from `assets/data/*.json` through frozen `GameData` (`ADR-0012`), and every derived character/cultivation total carries a `Breakdown` (`ADR-0013`) formatted by `LocaleFormat` in Presentation (`ADR-0010`, Pillar 2).
3. **Dependencies point down, and cross-system rules go through one provider interface.** No system reads another system's records to compute a stat (`StatSheet`, `ADR-0013`); all player actions enter through `GameSession`, shipped UI reads stay behind `GameQuery`/`StateSnapshot`/`Advisor` (`ADR-0006`), and shared UTF-8 helpers live in Foundation `TextNorm` (`ADR-0010`).
4. **Authored data and engine budgets are the truth (`#29` LLM parked).** The shipped game runs 100% offline on authored templates, chains, stories, quests, and visible budgets (`#29` LLM Game Master parked 2026-11-15). If an LLM narrator is ever unparked, it remains strictly bounded by `EventValidator` ("the LLM proposes; the engine disposes") and can never change an outcome outside engine budgets.
5. **Full fights are rare, the world is cheap, and engine behavior is measured.** Player fights use `ADR-0001`; NPC-vs-NPC world duels use `ADR-0003` fight-based ratings (wars use `rating_clash`); `WorldTicker` targets `<= 150 ms/season` mean / `<= 250 ms` p99 (`ADR-0014`); and post-cutoff Godot 4.7 behavior is verified by empirical probes and release-export tests, never by memory.

## Open Questions

**Resolved since Version 1 (Closed 2026-11-29):**
- **`duplicate(true)` vs `duplicate_deep()` on 4.7.1:** Closed (`godot-471-api-probes-2026-11-29.md` Probe #1; safe for pure JSON trees, `duplicate_deep()` reserved for nested `Resource`s).
- **`SAVE_VERSION` 4 & what leaves the save:** Closed by `ADR-0011` (`SAVE_VERSION = 3` retained with fail-closed `w_meta` gates; full live `WorldDB` tables saved while static continent/history/tree stay in `assets/data`).
- **Debug terminal raw-access exemption duration:** Closed by `ADR-0006` D5 (permanent exemption; never sets the standard for Game UI).
- **Async LLM calls (`HTTPRequest` vs worker thread):** Closed / Parked (`#29` LLM Game Master parked 2026-11-15; `TR-llm-001`/`002` deprecated).
- **Windows Desktop release export preset:** Closed (`[preset.1] "Windows Desktop"` configured in `export_presets.cfg` and `project.yaml`, verified `2026-11-29`).
- **Typed `Dictionary[K, V]`:** Closed (unused across all boundaries; plain `Dictionary` / `Array` standardized in `ADR-0006`, `ADR-0012`, `ADR-0013`).
- **`ADR-0015` Native Fight Core, OQ1–OQ3 & Single-Engine Collapse Stages 1 & 2 (Closed 2026-12-01):** Full C++17 port (`f21e384d`) measured **0.2931 ms/fight** in Windows release export (**145.18×** over tuned GDScript + Option B+A `42.55 ms`, **805.2×** over `235.99 ms` baseline) with 0 paired diffs; OQ3 Option A budgets (`60,000` fights/season, `combat_rankings.json` + `cast_ratings.json` recalibrated) landed (`61821534`); Stage 1 retired the GDScript `Fight` hot loop (`fight.gd` 70-line facade, native-only `FightBackend`, `FightProbeAdapter`, **240/240** GdUnit4, **49/49** exact `<= 7.28e-12`); Stage 2 retired Python `engine.py`'s simulation loop (`pack_common.hpp`, `native/fight_core/c_api/`, `build_py.sh`, stdlib `ctypes` bridge, unified `PCG32`, `engine.py` 2,949 → 374 lines, **113/113** `test_engine.py`, **49/49** `parity_export.py --check --quick`, `tests/parity/expected/*.json` kept as permanent golden regression snapshots); CI wired for Linux `.so` + `libfight_core_py.so` + ASan/UBSan + Windows 3 DLLs (0 MinGW deps) + `--mode=missing_dll`.
- **`ADR-0015` Tier 1 Native C++ Optimizations & Balanced Test Runner (Closed 2026-12-01):** Item 1 added `NativeLadder` (`< 1 ms`), `NativeBatchCancel`, `Side::reset()`, and scoped per-call `std::thread` batching (`rating_batch.hpp`, `run_pairs_batch`, `run_panels_batch` + `ScopedProbeTeam`, `run_mirrors_batch`, `stable_hash_probe`), flipping `"rating_workers"` default from `-1` to `0` (`SeasonBatch` 40,906 fights in `382.1 ms` / 5,976 pairs in `59.7 ms` = **162×** vs `RatingWorkerPool(12)`; `RatingService.run_panel()` R4 **7.9×** cold / **4.2×** warm; `export_cast_ratings.gd` `~2.0 s` compile+panels). Item 2 added same-DLL `DaoDoAllocator` (`NativeDaoDoGraph`, `NativeDaoDoConfig`, `ClassDB`-only `native_dao_do_allocator.gd`, `BuildGenerator.force_gdscript_allocator` fallback; `0.091 ms` at 566 pts = **77.4×**, `20.82 ms` / 1,000 NPCs = **29.8×**, bit-identical `rng.state`). Item 3 added `NativeLibrary` + `FightCore.compile_build_file()` (`build_compiler.hpp`, hash-table `pack_common.hpp`, interned `GodotValAdapter`) plus `StatSheet.build_combat()`, `CombatConstants` weak cache, and `MarketEval`/`MarketAuctions` swap-baseline + Clone A reuse (`compile_build_file()` `0.049 ms` avg = **31.4×** / **~90×** R3; `plan_season()` **3.29×** cold / **2.91×** warm; `MarketEval` **10.0×**; `MarketAuctions` **6.32×**; `RatingLadder.prebuild` **15.0×** or skipped). Balanced boot-aware LPT runner (`tools/run-tests-balanced.{py,sh}`, `guard_shell.py` 36/36) is default (`rating_session_test.gd` `428 s -> 24.3 s` = **17.6×**); all 3 Windows DLLs (0 MinGW deps), Python checks, 4 new parity/unit suites, and 371-case balanced verification run (0 Tier-1 failures) PASS.

**Remaining Phase C / Pre-Release Open Items:**
- **`WorldTicker` performance optimization (`~459 ms` → `<= 150 ms` mean / `<= 250 ms` p99):** Tracked as a Milestone 0 Track 2 profiling & optimization gate (`ADR-0014`).
- **`ADR-0003` Decision 13a release-export worker dispatch:** Replace `-s` in `RatingWorkerPool.begin()` with `-- --rating-worker` bootstrap user-arg dispatch + `TTD_RATING_WORKER=1` recursion guard, and re-verify `[preset.1] "Windows Desktop"` export with ratings enabled (Milestone 0 Track 2).
- **`ADR-0005` desktop QA validation gates:** Run the visible-window release-export tooltip demo (`1280x720` and `1920x1080`) and NVDA/Narrator screen-reader announcement verification before Pre-Production closeout.
- **`TR-dao-001` (`#39` The Way — 94-Way ~150-node graph architecture) *(Closed 2026-12-02 by `ADR-0016`)*:** Pre-code gate cleared for `m3-the-way-alpha` (12 flagship Ways on full 94-Way schema; remaining ~82 Ways data-only in Phase D); `#38` Audio remains Full Vision (separate thread).
- **Platforms beyond Windows:** `[preset.1] "Windows Desktop"` is the only release export preset today; Linux/macOS targets must be decided before the first release checklist.
- **Wave 3 `/architecture-review` & `/create-control-manifest` *(Completed 2026-11-29; manifest refreshed 2026-12-02 for `ADR-0016`)*:** `docs/architecture/architecture-review-2026-11-29.md` (`CONCERNS`, `0` blockers, `34` TRs) and `docs/architecture/control-manifest.md` (`16/16` Accepted ADRs, `2026-12-02`) are live.
