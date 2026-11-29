# ADR-0011: Save Format and WorldDB Persistence

## Status
Accepted (2026-11-29, user ruling A2; TD-ADR & godot-specialist validated 2026-11-29). Codifies the user's 2026-11-29 ratifications of `save-load.md` OQ #1–#5 and `world-database.md` OQ #1–#7 in `production/session-logs/decision-log.md`, alongside prior decisions in ADR-0006, ADR-0007, ADR-0008, and ADR-0009.

## Date
2026-11-29

## Last Verified
2026-11-29 (Godot 4.7.1; verified against `src/core/save/save_store.gd`, `src/gameplay/meta/codex_store.gd`, `src/gameplay/meta/achievement_store.gd`, `design/gdd/save-load.md`, `design/gdd/world-database.md`, `design/gdd/codex-karmic-carryover.md`, `design/gdd/achievements.md`, `design/gdd/item-database.md`, `design/gdd/travel-map.md`, `design/gdd/quests.md`, `docs/architecture/tr-registry.yaml`, `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md` Probe #1, and `docs/engine-reference/godot/VERSION.md`, `breaking-changes.md`, `deprecated-apis.md`).

## Decision Makers
The user (2026-11-29 author ratifications in `production/session-logs/decision-log.md`; prior rulings in ADR-0007, ADR-0008, ADR-0009), with Lead Architect drafting. Satisfies Required ADR #1 of `docs/architecture/requirements-traceability.md:57`.

## Summary
Save/Load (`#5`) and WorldDB (`#3`) previously lacked a binding persistence ADR, leaving crash-unsafe overwrites, a fail-open `w_meta` compatibility bypass, 64-bit `seed` JSON truncation, mid-season Power Rankings nondeterminism, and unresolved conflicts with `TR-save-002` (`item-database.md` `AC-ID-68`), `TR-save-003` (`travel-map.md`), and `TR-codex-001`. This ADR ratifies compact full-precision slot JSON (`user://saves/<slot>.json`) with canonical `TextNorm.safe_slot_stem()` naming, a uniform Windows-safe `<dst>.swap` backup-swap write protocol separated from `<dst>.corrupt.<ts>.bak` profile quarantine, hybrid `SAVE_VERSION = 3` plus fail-closed `w_meta` refusal stamps, full 20-table (21-table with Phase C2 `auctions`) `WorldDB` snapshots with JSON-normalized structural equality, strict profile-store separation outside save slots, and Phase C off-main-thread rolling autosave, slot deletion, and validated UI sidecars.

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.7 (installed 4.7.1) |
| **Domain** | Core (persistence, serialization, filesystem I/O) |
| **Layer** | Foundation (`docs/architecture/architecture.md` Layer Map: `#3 World DB`, `#5 Save/Load`) |
| **Knowledge Risk** | LOW for `FileAccess`, `DirAccess`, `JSON`, `Marshalls`, `ConfigFile`, `Crypto`, `Time`, `ProjectSettings`, `RandomNumberGenerator`, and `Dictionary.duplicate(true)` (verified on 4.7.1 via Probe #1); MEDIUM for `BackgroundCall` worker `Thread` teardown (inherited from ADR-0006 — `Thread` lifecycle is NOT SOURCEABLE in `docs/engine-reference/godot/`) |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`, `docs/engine-reference/godot/breaking-changes.md`, `docs/engine-reference/godot/deprecated-apis.md`, `docs/engine-reference/godot/current-best-practices.md`, `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md` (Probe #1) |
| **Post-Cutoff APIs Used** | None (relies on Godot 4.4's `FileAccess.store_string() -> bool` return type per `breaking-changes.md:90`; avoids 4.5 `duplicate_deep()`, which is scoped to nested `Resource` trees per `deprecated-apis.md:33`, keeping `Dictionary.duplicate(true)` for plain JSON Dictionaries/Arrays as verified in Probe #1) |
| **Verification Required** | (1) `FileAccess.store_string()` returning `bool` and `FileAccess.flush()` returning `void` (user-space flush to OS page cache, not kernel `fsync`) paired with `get_error() == OK` + `close()` under fault injection (`AC-SL-04`, `AC-SL-25a`). (2) `DirAccess.rename_absolute()` Windows backup-swap protocol and orphan `.swap` recovery on Windows NTFS. (3) Godot 4.7.1 `JSON.parse()` `int -> float` widening + 1–2 ULP non-integral float drift across all 20/21 `WorldDB` tables (`AC-SL-05`, `AC-WD-13`). (4) Signed `int64_t` round-trip of `rng.seed` (assigned *before* `rng.state`) and `seed_value > 2^53` via decimal strings (`AC-SL-06b`). (5) 5,000+ cultivator snapshot size `<= 25 MiB` and desktop save/load latency `<= 2.0 s` p95 off the main thread (`AC-SL-26`). |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | **ADR-0002** (`docs/architecture/adr-0002-random-streams.md`, Random Streams, Accepted: session stream restoration, keyed streams via `RngUtils.stable_hash`, stored quest briefs); **ADR-0006** (`docs/architecture/adr-0006-game-session-facade.md`, GameSession Facade & Frontend Rule, Proposed: single-job off-main-thread execution, copy boundary, `WorldDB` UI ban, Debug Terminal exemption); **ADR-0008** (`docs/architecture/adr-0008-provinces-as-world-records.md`, Provinces as World Records, Accepted — key-name erratum completed 2026-11-29: `provinces` table & `provinces_version` refusal); **ADR-0009** (`docs/architecture/adr-0009-world-depth-export.md`, World-Depth Export, Accepted: `world_data_version` refusal & observational `data_version`); **ADR-0010** (`docs/architecture/adr-0010-string-externalization.md`, String Externalization & `TextNorm`, Accepted: `src/core/text_norm.gd` `TextNorm.safe_slot_stem()` and frozen `(text_key, text_params)` / quest template persistence); **ADR-0012** (`docs/architecture/adr-0012-data-driven-config-and-registry.md`, Data-Driven Config & JSON Numeric Policy, Accepted: IEEE-754 `2^53` integer policy via `DataRegistry.is_json_int()`, Godot JSON float widening, `assets/data/*.json` single-reader & version headers) |
| **Enables** | **ADR-0007** (`docs/architecture/adr-0007-frontend-block-in-saves.md`, Frontend Block in Saves, Accepted — Write-path & expanded 4-key schema amendment completed 2026-11-29); Phase C Milestone 0 P0 Save/Load & WorldDB hardening (`AC-SL-03b..29`, `AC-WD-10b..19`); Phase C rolling autosave & in-game slot deletion (`AC-SL-29`); Phase C2 Market `#20` 21st `WorldDB` table (`"auctions": "c"`); Achievements `#32` `AchievementStore` GUI wiring |
| **Blocks** | Phase C Milestone 0 Save/Load & WorldDB implementation stories; `/architecture-review` PASS gate for `TR-save-001`, `TR-save-002`, `TR-save-003`, `TR-codex-001` (and `TR-quests-001` persistence alignment) |
| **Ordering Note** | Accepted alongside `ADR-0010` (`TextNorm`) and `ADR-0012` (`2^53` / JSON numeric contract) in the Phase C Milestone 0 ADR batch so slot-stem normalization and numeric-equality rules stay synchronized; accept `ADR-0006` alongside or before implementing off-thread save/teardown and the `WorldDB` UI ban. |

## Context

### Problem Statement
*Ten Thousand Daos* is a deterministic 60–120 minute turn-based cultivation roguelite running a 705-province continent with 5,000+ cultivators, ~200,000 items, and centuries of chronicle history (`WorldDB`), paired with profile-wide meta-progression (`CodexStore`, `AchievementStore`) that must survive deaths and save reloads. The 2026-11-22 architecture review (`docs/architecture/architecture-review-2026-11-22.md`) and 2026-11-28/29 reverse-documentation of `#3 World Database` and `#5 Save/Load` at baseline commit `1f0a5fda` exposed five architectural gaps that must be locked before Phase C implementation begins:

1. **Data-loss and corruption hazards on Windows:** `SaveStore.write()` and `AchievementStore.save()` overwrite target files directly with `FileAccess.WRITE` without `flush()`, `get_error()`, `close()`, or backup-swap; `CodexStore.save()` deletes `abs_dst` before retrying `rename_absolute()` and deletes `abs_tmp` on failure (a double-deletion window); `SaveStore` and `GameMenu.slot_name()` do not block Windows reserved DOS device names (`CON`/`NUL`/`AUX`/`PRN`/`COM1-9`/`LPT1-9` — notably colliding with Vietnamese `"Con"`, `"Còn"`, `"Côn"`).
2. **Fail-open compatibility gates and post-mutation validation:** `GameSession.load_dict()` wraps `map_version`, `provinces_version`, and `world_data_version` checks in `if not meta.is_empty()` (silently bypassing ADR-0008 D7 and ADR-0009 D9 when `w_meta` is missing or empty), coerces `"version"` with `int()` (crashing on `null` and truncating `1.5` to `1`), and mutates `seed_value`, `rng`, `year`, `season`, and `_rating_batch` *before* checking `w_meta`. All 6 deserializers lack pre-mutation structural guards.
3. **Unreconciled cross-GDD and TR-registry contracts:** `TR-save-002` and `docs/architecture/architecture.md:158` still cite a `SAVE_VERSION = 4` bump and v1 migration that contradict ADR-0008/0009's `w_meta` refusal model and fail-closed v1 retirement (`save-load.md` OQ #3); `TR-save-003` (`travel-map.md`) still cites seed-plus-delta persistence even though post-Stage-8 world generation takes `~15.2–15.3 s` (`world-database.md` OQ #7, `> 7.5×` over the `<= 2.0 s` p95 load budget); and `TR-save-001` does not account for Godot 4.7.1 `JSON.parse()` `int -> float` widening and 1–2 ULP non-integral float drift.
4. **Determinism, identity, and profile-store gaps:** Raw JSON `seed` and `SeasonBatch.game_seed` truncate 64-bit seeds `> 2^53`; omitting in-flight `_rating_batch` breaks mid-season Power Rankings determinism; deterministic `playthrough_id` hashing falsely latches `death_reloaded = true` on same-seed One Life retries while `""` bypasses the check; `"ended"` saves lack read-only enforcement; `AchievementStore` is unwired in Game UI (`MapScreen`); and `MapScreen` drops `CodexStore.take_notice()`.
5. **ADR-0006 main-thread freezes and missing Phase C features:** `MapScreen._on_save_done()` runs multi-MB `JSON.stringify`, `SaveStore.write()`, sidecar writes, and `_save_rows()` on the main thread; `old.shutdown()` blocks the main thread up to 120 s; sidecars omit `provinces_version`, `world_data_version`, and `save_mtime`/`save_size` staleness guards; and Phase C requires rolling autosave plus in-game slot deletion (`save-load.md` OQ #1 Option B).

### Constraints
- **Platform & Engine:** Godot 4.7.1 (GDScript) targeting Windows desktop first (case-insensitive NTFS, `MAX_PATH` limits, reserved DOS device names, non-replacing `DirAccess.rename_absolute()`, antivirus/indexer file locks).
- **Single-Player Trust Boundary:** Save files are plain JSON under `user://` and locally editable. Cryptographic anti-cheat / obfuscation is explicitly a **non-goal**; the contract is crash safety, corruption detection, safe deserialization (zero crashes, OOMs, or UI deadlocks), path/device-name defense, and honest local `death_reloaded` / `cheated` flags.
- **Zero-Coupling Layering:** `SaveStore` and `TextNorm` sit in Foundation (`src/core/`) with zero gameplay or UI dependencies; `WorldDB` sits in Foundation with zero Config/UI dependencies; Game UI (`src/ui/`) must never reference `WorldDB` directly (ADR-0006 Decision 4) and never run multi-MB serialization or blocking teardown on the main thread (ADR-0006 Decision 6).
- **Determinism (Pillar 2, `TR-sim-001`):** A save/load round trip must resume identical gameplay outcomes without altering `session.rng` draws (including minting `playthrough_id` with 0 `session.rng` draws).

### Requirements
- Satisfy `TR-save-001` (round-trip deep equality under JSON-normalized numeric equivalence across all record kinds), `TR-save-002` (reconciled hybrid `SAVE_VERSION = 3` + fail-closed `w_meta` refusal stamps + v2 refusal), `TR-save-003` (reconciled full `WorldDB` snapshot + static data in `assets/data/*.json`), `TR-codex-001` (profile stores outside save slots, never rolled back), and `TR-quests-001` (quest plans/briefs stored in `WorldDB` `quests` table, never regenerated).
- Meet desktop 5,000+ cultivator budgets: uncompressed save JSON `<= 25 MiB` (soft warning `> 16 MiB`, hard defensive read ceiling `64 MiB`), off-main-thread save and load each `<= 2.0 s` p95 (excluding in-flight Power Rankings batch drain wait), Game Menu `_save_rows()` `< 200 ms`, main-thread hitch `<= 16.7 ms` (never `> 33 ms`).
- Support all 20 baseline `WorldDB` tables plus Phase C2 `#20` Market's 21st table (`"auctions": "c"`) and Phase C additive peer-system schemas (`#11`, `#16`, `#18`, `#19`, `#20`, `#24`, `#32`, `#34`, `#35`).

## Decision

### 1. Opaque Slot JSON Storage & Canonical Slot Naming
1. **Storage format & location:** `SaveStore` (`src/core/save/save_store.gd`) stores opaque JSON payloads at `<root>/<slot>.json` (default `root = "user://saves"`, configured via `assets/data/ui_windows.json` `saves.dir`). `SaveStore` never interprets payload semantics.
2. **Mandatory full-precision compact encoding:** `SaveStore.write()` must serialize via `JSON.stringify(data, "", false, true)` — compact (`""`), unsorted keys (`false`), and **`full_precision = true`** (preserving full IEEE-754 double precision for Pillar 2 determinism).
3. **Defensive read ceiling:** `SaveStore.read()` must check `file.get_length() > 67108864` (`64 MiB`) *before* calling `file.get_as_text()` or `JSON.parse()`, returning `null` without OOM on hostile or corrupted files.
4. **Canonical slot-stem validation (`TextNorm.safe_slot_stem()`):** Both `SaveStore` and `GameMenu.slot_name()` must route slot-stem normalization through **`TextNorm.safe_slot_stem(text, max_bytes = 64)` in `src/core/text_norm.gd`** (`design/gdd/localization.md` Rule 13 & F5; `ADR-0010`), keeping Foundation and UI free of direct `WorldDB` imports (closing `world-database.md` OQ #6 Option B and ADR-0006 Decision 4):
   - Canonicalize UTF-8 NFD to NFC (`TextNorm.to_nfc()`), lowercase, and fold all 67 lowercase Vietnamese diacritics (`TextNorm.fold()`), e.g., `"  Lâm — Trúc Cơ #2!  "` → `"lam_truc_co_2"`.
   - Strip ASCII control characters (`0x00–0x1F`, `0x7F`), collapse non-`[a-z0-9]` runs to single `_`, trim leading/trailing `_`, and fallback empty or dot-only stems (`""`, `"."`, `".."`) to `"save"` (or reject in strict direct-API validation).
   - Truncate to **`<= 64` UTF-8 bytes** (`slot.to_utf8_buffer().size() <= 64`, distinct from the `saves.name_max = 48` UI display-name character limit in `ui_windows.json`) and re-trim trailing `_` *before* the reserved-name check.
   - **Windows reserved DOS device-name defense (post-folding, case-insensitive):** Match the stem before any `.` against `CON`, `PRN`, `AUX`, `NUL`, `COM1`–`COM9`, `LPT1`–`LPT9` — catching Vietnamese words `"Con"`, `"Còn"`, `"Côn"` after diacritic folding — and prefix with `"slot_"` (e.g., `"slot_con"`), re-checking the `<= 64`-byte cap. `SaveStore._path(slot)` must enforce the same reserved-name, control-char, dot-stem, and 64-byte invariants independently so no frontend (including Debug Terminal) can ever open a Windows device handle or exceed `MAX_PATH`.
5. **Case-insensitive overwrite guard:** `GameMenu._save_as()` must detect collisions case-insensitively (`str(x.slot).to_lower() == target.to_lower()`) and arm `"overwrite:" + matched_existing_slot` using the existing row's actual slot casing so Windows case-folding never silently clobbers a Terminal save (`MySave.json`). `SaveStore.describe_path()` returns the globalized OS path for local display only and must not be embedded unredacted into shared diagnostics.

### 2. Crash-Safe Windows-Compatible Backup-Swap Write Protocol & Profile Quarantine
Ratified `2026-11-29` (`save-load.md` OQ #2 Option A; adopted verbatim by `achievements.md` Rule 9 & F4). This single protocol applies uniformly to **`SaveStore`** (`user://saves/<slot>.json`), **`CodexStore`** (`user://codex.json`), and **`AchievementStore`** (`user://achievements.json`):

1. **Directory-path refusal guard:** Resolve `abs_dst = ProjectSettings.globalize_path(dst)`. If `DirAccess.dir_exists_absolute(abs_dst)` is `true` (e.g., a misconfigured `--codex-file <dir>` or `--achievements-file <dir>`), both read and write **must refuse cleanly** without renaming, quarantining, or deleting the directory.
2. **Stage to `.tmp`:** Ensure parent directory exists via `DirAccess.make_dir_recursive_absolute()`. Open `<dst>.tmp` with `FileAccess.WRITE`, write the full JSON string, verify **`file.store_string(payload) == true`** (Godot 4.4+ boolean return, `breaking-changes.md:90`), call `file.flush()` *(flushes user-space C++ buffers to the OS page cache; returns `void` in Godot 4.7.1, not a kernel `fsync`)*, verify **`file.get_error() == OK`**, and call `file.close()`. On any failure, remove `<dst>.tmp` only and return the error (`<dst>` untouched).
3. **Backup existing `<dst>` to `<dst>.swap`:** If `<dst>` already exists:
   - If a stale `<dst>.swap` exists, remove it first. **If removing stale `<dst>.swap` fails, abort cleanly**: delete `<dst>.tmp`, leave `<dst>` untouched, and return the error.
   - Rename `<dst>` → `<dst>.swap` via `DirAccess.rename_absolute()`. If this rename fails, remove `<dst>.tmp`, leave `<dst>` untouched, and return the error.
4. **Commit `<dst>.tmp` → `<dst>` (zero double-deletion invariant):**
   - Call `DirAccess.rename_absolute(abs_tmp, abs_dst)`.
   - On `OK`: best-effort remove `<dst>.swap` and return `OK` / `true`.
   - On failure: **NEVER delete `<dst>.tmp` once `<dst>` has been moved to `<dst>.swap`**. Attempt best-effort restoration of `<dst>.swap` → `<dst>`, preserve whichever `.swap`/`.tmp` files remain on disk, and return the error. This eliminates `CodexStore.save()`'s `1f0a5fda` Windows delete-before-rename double-deletion window.
5. **Orphan `.swap` recovery on read & list:**
   - In `SaveStore.read()`, `CodexStore.load_file()`, and `AchievementStore.load_file()`: if `<dst>` is missing while `<dst>.swap` exists (interrupted write-swap), recover from `<dst>.swap` (restoring or reading it cleanly).
   - In `SaveStore.list_slots()`: enumerate `.json` files **and** surface/recover orphaned `<slot>.json.swap` stems when `<slot>.json` is absent so interrupted saves never vanish from the Load menu.
6. **Strict suffix separation from corrupt-file quarantine:**
   - Transient write-swap backups use **`<dst>.swap`** exclusively.
   - When `<dst>` exists as a regular file and fails open, JSON parse, or schema validation:
     - **`SaveStore.read()`** leaves the corrupt save file **untouched on disk** and returns `null`.
     - **Profile stores (`CodexStore`, `AchievementStore`)** quarantine the corrupt file to **`<dst>.corrupt.<ts>.bak`** (adding `.<n>` disambiguator on collision), reset in-memory state cleanly, and set a one-time `load_notice` drained via **`take_notice() -> String`**. Because `.corrupt.<ts>.bak` uses a distinct suffix, it is **never** auto-recovered on startup and **never** deleted by Step 3's stale-`.swap` cleanup on subsequent saves.
   - `MapScreen` must drain both `_codex_store.take_notice()` and `_achievement_store.take_notice()` at startup and display any non-empty notice in a **non-auto-dismissing UI surface** (not a transient toast).
7. **Deterministic fault-injection seam:** `SaveStore`, `CodexStore`, and `AchievementStore` must accept an injectable file-operations delegate (defaulting to Godot's `FileAccess` / `DirAccess` wrappers) so every failure phase (Steps 2, 3, and 4) is unit-tested deterministically without OS lock flakiness (`AC-SL-04`, `AC-SL-25a`).
8. **ConfigFile fallback stores (`PlayerSettings`, `OutlinerPins`):** `user://settings.cfg` and `user://outliner_pins.cfg` remain lightweight non-atomic `ConfigFile` stores that check `load()` errors cleanly and fall back to defaults (and live outliner pins additionally snapshot into the save's `"frontend"` block per ADR-0007).

### 3. Hybrid Versioning (`SAVE_VERSION = 3`) & Fail-Closed `w_meta` Refusal Gates
Ratified `2026-11-29` (`save-load.md` OQ #3 Option A).

1. **Hybrid versioning policy (`TR-save-002` & `AC-ID-68` reconciliation):**
   - **Envelope version (`SAVE_VERSION = 3`):** Remains at `3` for all current and Phase C saves unless an unmigratable top-level envelope structure break occurs.
   - **Retired `version == 2`:** Explicitly refused with `"This save uses the old 300-level ladder and cannot be loaded."` (`canh-gioi.md` Edge Cases).
   - **Exact-integer version validation:** Reject missing `"version"`, `null`, strings (`"3"`), booleans, non-integer floats (`1.5`), and values outside the IEEE-754 exact-integer range `[-2^53, 2^53]` (`[-9007199254740992, 9007199254740992]`) pre-mutation by delegating to `DataRegistry.is_json_int(v)` (per `ADR-0012:99-105` / `achievements.md` Rule 9) with `"Save version <v> is not supported."`
   - **Historical pre-`w_meta` `version: 1` retirement:** Genuine historical `version: 1` saves predate `w_meta` and can no longer pass the fail-closed `w_meta` gate below. Historical pre-`w_meta` v1 loading is **retired**; `version: 1` is either dropped from `SAVE_VERSIONS_READ` (`[3]`) or retained solely for synthetic current-`w_meta` unit fixtures exercising `Ladder.migrate_record()`.
   - **`item-database.md` `AC-ID-68` & `TR-save-002` reconciliation:** `item-database.md` (`:487, 1024, 1259`, synced 2026-11-29) and this ADR formally supersede `architecture.md:158` and the old `TR-save-002` *"version above 3 required"* wording: Phase C item additions (`bound`, `reserved`, `shelf_protected`, `damage_type`, `origin_market`) and peer-system Phase C fields (`#11`, `#16`, `#18`, `#19`, `#20`, `#24`, `#32`, `#35`) land as **additive idempotent load-time defaults/migrations under `SAVE_VERSION = 3`**, while breaking world-content changes are gated by `w_meta` stamps below. `TR-save-002` in `tr-registry.yaml` should be reworded in `/architecture-review` to reflect `SAVE_VERSION = 3` + fail-closed `w_meta` + v2 refusal.
2. **Fail-closed `w_meta` compatibility gates:**
   - Remove the `1f0a5fda` `if not meta.is_empty()` bypass. Whenever current `assets/data` defines `map_version != ""`, `provinces_version > 0`, or `world_data_version > 0`, a missing or empty `w_meta` **must be refused** (leaving only minimal mock-data unit fixtures without continent/province/history data exempt).
   - `GameData` must assert `provinces_version > 0` and `world_data_version > 0` at data load time (`ADR-0012`) so an accidental `0` in JSON cannot silently disable refusal.
   - Refusal keys checked against `assets/data`:
     - `map_version` vs. `world_continent.json` (World Generation Core Rule 13).
     - `provinces_version` vs. `assets/data/provinces.json` (ADR-0008 Decision 10 — erratum reconciling `schema_version` → `provinces_version` to match `provinces.json:4`, `world_builder.gd:120`, and `game_session.gd:3787` **completed 2026-11-29**).
     - `world_data_version` vs. `assets/data/world_history.json` (ADR-0009 Decision 9).
   - `data_version` (content hash of design sources) stays recorded in `w_meta` for observation only and is **never refused** (ADR-0009 Alternative 3).
3. **Strict pre-mutation gate precedence & 6-deserializer safety:**
   `GameSession.load_dict(d)` must validate **before** calling `_finish_ratings(false)` or mutating `seed_value`, `rng`, `year`, `season`, `db`, or `player`, in this exact order:
   1. Root `d is Dictionary` and exact-integer `version` gate (`version == 2` dedicated refusal, then `SAVE_VERSIONS_READ`).
   2. Required envelope keys (`seed`, `rng_seed`, `rng_state`, `year`, `season`, `player_id`, `db`) and `.is_valid_int()` checks on integer strings.
   3. **Fast-path `w_meta` pre-check** on `d.db["tables"]["world"]["w_meta"]` (after parent `Dictionary` type checks): `w_meta` presence → `map_version` → `provinces_version` → `world_data_version` — executed **before** full `WorldDB.from_dict()` and `O(E)` `_event_index` rebuild so incompatible saves return friendly version errors immediately without wasted work or crashes on changed table schemas.
   4. Structural validation across all remaining deserializers: `WorldDB.from_dict(d.db)` (`raw is Dictionary` per table, matching string `id`), `player_id` existence in `loaded_db.tables.people`, `Character.from_dict()`, `MapKnowledge.from_dict()` (`0 <= w <= continent_w`, `0 <= h <= continent_h`, `(w == 0) == (h == 0)`, base64 charset/length pre-check before `Marshalls.base64_to_raw()` to avoid Godot engine `ERROR:` logs, decoded size `>= (0 if w == 0 else ((w * h + 7) >> 3))`, bounds guards in `_bit_get`/`_bit_set`), `SeasonBatch.from_results()` (string or exact-int `game_seed`, panel/pair shapes), and the `(life_over, playthrough_status, playthrough_mode, player.alive, pending_perk_offer, pending_perk_context)` state-tuple invariants (Section 5).
4. **Ordered idempotent record migrations (Rule 8):** Once validation commits, run migrations in deterministic order (`Ties.migrate` → per-person `LinhCan`, `Ladder`, `CongPhap`, `migrate_tree_record`, `prune_removed_tree_nodes` [with `is_beast` guards, deduplication, surviving `kind == "start"` re-anchoring, and `capabilities` recompute] → Phase C additive peer defaults/sanitizers [`#11`, `#16`, `#18`, `#19`, `#20`, `#24`, `#32`, `#35`] → `_wire()` → `_reallocate_migrated()` [invalidating stale cached `rec["power"]`] → `Character.from_dict()` → active-life-only starter diagram & Cave Abode grandfathering + `sync_player()`). Running the migration pipeline a second time must produce **zero** mutations.

### 4. Full `WorldDB` Snapshot Persistence & JSON Numeric Equivalence (`TR-save-003` Reconciliation)
Ratified `2026-11-29` (`save-load.md` OQ #4 Option A; `world-database.md` OQ #2, #5, #7 Option A).

1. **Full `WorldDB` snapshot over seed-plus-delta (`TR-save-003` reconciliation):**
   - `WorldDB.to_dict()` persists a complete deep-copied snapshot of all **20 baseline tables** (`people`, `sects`, `places`, `regions`, `items`, `events`, `ratings`, `standing`, `world`, `money`, `markets`, `ties`, `provinces`, `event_flags`, `event_followups`, `event_stories`, `event_meta`, `quests`, `quest_boards`, `quest_meta`) plus Phase C2 `#20` Market's **21st table** (`"auctions": "c"`) and `_next_id` counters, bounded by `<= 25 MiB` uncompressed JSON and `<= 2.0 s` p95 off-main-thread save/load (`AC-SL-26`).
   - Static continent terrain grids (`world_continent.json`), province geometric shapes (`world_provinces.json`), item/technique/art/effect/quest catalogues, and authored history templates remain in `assets/data/*.json` and are **never** duplicated into save files (guarded by `w_meta`).
   - This formally reconciles `travel-map.md:511` (synced 2026-11-29) and `TR-save-003` (`tr-registry.yaml:75` should be reworded in `/architecture-review`): replaying post-Stage-8 (`bfc48f75`) 5,000-cultivator world generation on load costs `~15.2–15.3 s` (`> 7.5×` the `<= 2.0 s` load budget) and introduces brittle delta-replay divergence risks across 21 mutable tables.
   - Quest briefs and plans (`TR-quests-001`) persist in the `WorldDB` `quests` table (carrying `(template_id, offer_variant_idx, stages[i].text_variant_idx, slots, params, source_fact)` plus raw-text fallback per `localization.md` Rule 7 / `ADR-0010`) and are never regenerated on reload.
2. **Deep-copy isolation & transient index lifecycle:**
   - `WorldDB.from_dict(d, copy_tables: bool = true)` validates `raw is Dictionary` per table and defaults to deep-copying (`raw.duplicate(true)`) so caller mutations cannot alias live `WorldDB` records (`AC-WD-13b`, `AC-SL-28`). Disk-load paths (`SaveStore.read()` handing over a freshly parsed JSON tree owned exclusively by the load job) may pass `copy_tables = false` to avoid `>= 2×` peak load RAM.
   - Derived indexes (`_living`, `_owner_ix`, `_ord`, `_tie_ix`, `_tie_pair`, `_tie_hook`, `_kids_ix`, `_event_index`) and transient `_hook_dirty` are omitted from saves. `_event_index` rebuilds eagerly after `w_meta` passes; the other four rebuild lazily. Per `world-database.md` OQ #5 Option A (`AC-WD-10b`), `_hook_dirty` remains transient across settled turn-boundary saves, hook-tie mutations always update `_hook_dirty` regardless of `_tie_on`, and `_build_tie_index()` must be a pure read that never writes `_hook_dirty`.
   - Yearly S11 compaction (`WorldDB.prune_events(event_ids)`, `world-database.md` OQ #4 Option A) bounds long-playthrough event bloat in both RAM and save size while preserving `ties` cause payloads (`npc-relationships.md` rule 1b) and `#32` durable character milestones (`breakthrough_ages`, `hoa_than_root_tier`, `ever_joined_sect`, `player_milestones`).
3. **JSON `int -> float` normalized structural equality (`TR-save-001` & `ADR-0012`):**
   - Godot 4.7.1 `JSON.parse()` decodes every JSON number as IEEE-754 `float` (so raw `==` and `recursive_equal()` fail on `int` vs `float`) and can introduce 1–2 ULP drift on non-integral doubles.
   - Round-trip equality across `WorldDB` and session records (`TR-save-001`) is therefore formally defined as **JSON-normalized structural equality**:
     - Finite whole-number floats (`|v| < 1e15` and `v == floor(v)`) equal their `int` value (`RatingService._norm()`).
     - Non-integral floats match within relative tolerance **`<= 1e-12 * max(1.0, |a|)`** (and `RatingService.normalise_loaded()` re-snaps `base`/`offset`/`prev` to exact `0.1` steps via `snappedf(x, 0.1)` and casts `n` to `int`).
     - All dictionary keys, strings, booleans, nulls, and array orders match identically.
     - Domain deserializers (`WorldDB._next_id`, `Character.from_dict()`, `co_duyen_used`, `RatingService.normalise_loaded()`, Phase C `auctions`) cast integer fields/keys back to `int` where typed integer operations or dictionary key lookups require `TYPE_INT`.
4. **64-bit seed/RNG fidelity & mid-season determinism:**
   - Serialize `seed`, `rng_seed`, `rng_state`, and `SeasonBatch.results_to_dict()` `game_seed` as **decimal `String`s** (preventing silent IEEE-754 rounding above `2^53`, `ADR-0012`); loaders accept valid integer strings (`.is_valid_int()`) or exact whole-number JSON floats for backward compatibility with `<= 2^53` saves.
   - **Mandatory Godot RNG restore invariant (`deterministic-sim-core.md` Rule 6):** Assign `rng.seed` **strictly before** `rng.state` (assigning `seed` resets `state`). Treat `rng_state` as a signed `int64_t` (negative decimal strings occur ~50% of the time when bit 63 is set and round-trip bit-exact via `str(rng.state)` / `.to_int()`).
   - **Mid-season Power Rankings continuity (`AC-SL-06b`):** Persist finished `_rating_prev` results in `"rating_pending"` and drain/persist the current season's `_rating_batch` results in `"rating_current"` (both profile-free via `SeasonBatch.results_to_dict()`), restoring `_rating_batch = SeasonBatch.from_results()` on load instead of re-planning against mutated mid-season `WorldDB` (calling `_start_ratings()` only when `"rating_current"` is absent on legacy saves). *(Latency note: draining an in-flight `_rating_batch` can take ~36–50 s mid-season on a 5,000-cultivator world; `<= 2.0 s` p95 explicitly excludes batch drain wait, and Game UI surfaces an explicit waiting status.)*
   - **Transient stepped bulk handles vs. persisted `sealing_job`:** `to_dict()` and `shutdown()` call `multi_end()` to release transient stepped bulk handles (`_bulk_left`, `_bulk_share`, `_multi_run`) **without** cancelling any persisted 8-field `seal_phu_bao` `sealing_job` (`talismans.md` Rule 5, `time-and-turn.md` Rule 7). `load_dict()` explicitly resets transient session state (`_notices`, `_events`, `last_rating_batch`, `last_tribulation`, `_bulk_left = -1`, `_bulk_share = 0`), restores `event_engine.busy`, deep-copies `pending_event`/`pending_meta`/`pending_perk_offer`/`co_duyen_used`, and clamps counters with `maxi(0, ...)` lower bounds.

### 5. Profile-Store Separation, Playthrough Identity, Lifecycle Modes & Test Isolation (`TR-codex-001`)
1. **Strict profile-store boundary:**
   - Profile stores live strictly outside save slots and are **never rolled back** when loading an older save:
     - `CodexStore` → `user://codex.json`
     - `AchievementStore` → `user://achievements.json` (wired into both `GameSession` and `MapScreen` with `--achievements-file` parity, fixing `achievements.md` `AC-B01`)
     - `PlayerSettings` → `user://settings.cfg` (includes `PlayerSettings.locale` per `localization.md` Rule 8)
     - Live `OutlinerPins` cache → `user://outliner_pins.cfg`
   - Save slots store only playthrough-level metadata/counters (`playthrough_mode`, `playthrough_id`, `playthrough_status`, `karma`, `k_new_this_life`, `start_realm_this_life`, `is_heir_life`, `death_reloaded`, `past_ties`, `recognition_used`, `last_death`, `continue_generation`, `fated_continue_generation`, `heir_baselines`, `Character.breakthrough_ages`, `Character.hoa_than_root_tier`, `ever_joined_sect`, `player_milestones`) plus the UI-owned ADR-0007 `"frontend"` block.
   - **Expanded ADR-0007 `"frontend"` block with typed load guards:** Extend `"frontend"` from `{"outliner_pins": Array}` to `{"outliner_pins": Array, "focus_baselines": Dictionary, "once_per_bottleneck": bool, "once_per_lifespan": bool}` (`guidance-layer.md:144` Ruling A3; `time-and-turn.md` Rule 7). `GameSession` never reads or writes `"frontend"`. On load, Game UI validates each field's type independently (`is Dictionary`, `is Array`, `is bool`), falling back per-field (`live pins untouched` / `{}` / `false` / `false`) with zero main-thread crashes or UI deadlocks.
2. **OS-entropy `playthrough_id` & `death_reloaded` latching:**
   - Mint `playthrough_id` in `GameSession.new_game()` from wall-clock + OS cryptographic entropy (`Time.get_unix_time_from_system()` + `Crypto.new().generate_random_bytes(8).hex_encode()`), consuming **`0` draws from `session.rng`** (retaining `spec.playthrough_id` override for deterministic tests).
   - Callers loading saves **must** inject the active profile `CodexStore` into `GameSession.new()`. On loading an active One Life save, if `codex_store.has_life_for_playthrough(playthrough_id)` is `true`, latch `death_reloaded = true` permanently across all future saves of that playthrough. Empty `playthrough_id == ""` denies `one_life` prestige eligibility rather than bypassing reload detection (`achievements.md` Rule 3).
3. **Playthrough state-tuple validation & `"ended"` read-only contract:**
   - Validate `(life_over, playthrough_status, playthrough_mode, player.alive, pending_perk_offer, pending_perk_context)` pre-mutation in `load_dict()`:
     - Present `playthrough_mode` must be `"one_life"` or `"continue"` (reject unrecognized strings; absent key defaults to `"one_life"`).
     - `"active"` requires `life_over == false` and `player.alive == true`.
     - `"succession"` (removing the buggy `"awaiting_succession"` alias from `MapScreen._needs_succession()`) requires `life_over == true`, `playthrough_mode == "continue"`, and `player.alive == false`.
     - `"ended"` requires `life_over == true` and `player.alive == false`, loading into a **read-only chronicle/world view** where map, chronicle, character sheet, and Codex are inspectable, all mutating/time-passing actions are disabled, `SuccessionScreen` never opens, and `GameMenu` offers `New Game` / `Load Game` (`codex-karmic-carryover.md` Rule 3).
     - `pending_perk_offer` must be an `Array` of known perk IDs and **must be empty** whenever `life_over == true` or `playthrough_status != "active"`; when non-empty on an active save, `load_dict()` restores `pending_blocker().kind == "perk_pick"` and `MapScreen._on_load_done()` immediately reopens the Destiny Perk picker (`progression-edges.md` Rule 4).
4. **Unified test-run isolation (`_is_test_run()`):**
   - Consolidate a single `MapScreen._is_test_run()` helper covering `--demo`, `--shot-and-quit`, **and `--windowed-run`**, isolating all five stores simultaneously (`_saves_dir()` → `user://saves_test`; `PlayerSettings`, `OutlinerPins`, `CodexStore`, `AchievementStore` → `""` in-memory unless overridden by `--codex-file` / `--achievements-file`, `AC-SL-27`). Test worldgen cache (`user://world_cache_<seed>_<data_sig>_r<0|1>.json`) stays strictly test-only and is ignored in real play.

### 6. Phase C Rolling Autosave, Slot Deletion, UI Sidecars & Off-Thread Execution
Ratified `2026-11-29` (`save-load.md` OQ #1 Option B, OQ #5 Option A).

1. **Phase C rolling autosave (`AC-SL-29`):**
   - Provide configurable periodic (every `N` seasons) and on-quit rolling autosave rotating across dedicated slots `autosave_1..autosave_K` off the main thread via Section 2's `<dst>.swap` protocol. Rolling autosave **must never overwrite** player-named manual slots.
2. **Phase C slot deletion (`AC-SL-29`):**
   - Expose `SaveStore.delete(slot: String) -> int`, validating `slot` canonically and removing `<root>/<slot>.json` plus any orphaned `<root>/<slot>.json.swap`.
   - Game UI's confirmed Delete action invokes `SaveStore.delete(slot)` and removes the paired `<saves_dir>/meta/<slot>.json` sidecar.
3. **UI-owned sidecars (`meta/<slot>.json`) & Terminal interoperability (OQ #5 Option A):**
   - Keep `meta/<slot>.json` UI-owned (preserving `SaveStore`'s opaque-payload boundary and ADR-0006's Debug Terminal exemption).
   - Sidecar schema: `{name, date, realm, time, unix, playthrough_mode, playthrough_status, version, map_version, provinces_version, world_data_version, save_mtime, save_size}`; check sidecar `write()` return codes.
   - `MapScreen._save_rows()` must replace `row.merge(m, true)` with an **explicit typed allowlist**, compare `save_mtime` and `save_size` against `<slot>.json` (falling back to sidecar-less notice when stale), **fail closed** when a fresh sidecar omits `version`, `map_version`, `provinces_version`, or `world_data_version`, mirror `load_dict()`'s v2 300-level ladder refusal message, and render non-empty `row.reason` on `ok == true` sidecar-less rows without blank `" ·  · "` separators.
   - `TerminalApp._save()` must delete any pre-existing `<root>/meta/<slot>.json` sidecar so overwriting a UI slot from Debug Terminal never leaves stale UI metadata (`AC-SL-17`).
4. **Full off-main-thread save, teardown, and `Quit & Save` contract (ADR-0006 & ADR-0007 amendment):**
   - **Off-thread save:** Main thread captures a deep copy of the expanded `"frontend"` block and sidecar display metadata *before* launching the `BackgroundCall` job; the worker job runs `session.to_dict()` + `"frontend"` attach + `JSON.stringify` + `SaveStore.write()` + sidecar write + `_save_rows()`. *(Follow-up **completed 2026-11-29**: `ADR-0007` amended to match this pre-job capture + worker-thread attach/write and expanded 4-key `"frontend"` schema.)*
   - **Off-thread `old.shutdown()` & thread reaping:** Run `old.shutdown()` off the main thread during load / new-game replacement, track every pending shutdown `Thread`, reap completed handles in `_process()`, and join both active `_job` (shutting down any newly returned `out.session`) and all pending shutdown threads on `NOTIFICATION_WM_CLOSE_REQUEST` / `NOTIFICATION_PREDELETE`. `TerminalApp._load()` and `_start()` must call `old.shutdown()` before replacing `session`.
   - **`Quit & Save` contract:** Check `if _busy():` *before* setting `_quit_after_save = true`; auto-disambiguate case-insensitively colliding default slots with `_2`, `_3`, … (trimming base stem to stay `<= 64` UTF-8 bytes); call `get_tree().quit()` **only** when `err == OK` (otherwise clear `_quit_after_save = false` and keep the menu open with the error visible).

### Architecture Diagram
```text
┌──────────────────────────────────────────────────────────────────────────────┐
│ Presentation Layer: Game UI (MapScreen / GameMenu)   │ Debug Terminal (exempt)│
│  Main Thread (pre-job):                              │  Synchronous calls:   │
│   - Snapshot deep copy of ADR-0007 "frontend" block  │   - save/load/saves   │
│   - Snapshot sidecar display fields                  │   - removes stale     │
│   - Guard _busy() / one-job lock (ADR-0006)          │     meta/<slot>.json  │
└─────────────────────────┬────────────────────────────┴───────────┬───────────┘
                          │ BackgroundCall Worker Thread           │
                          ▼                                        ▼
┌──────────────────────────────────────────────────────────────────────────────┐
│ Application Facade: GameSession (to_dict / load_dict / shutdown)             │
│  Save: sync_player() → multi_end() [keeps sealing_job] → drain _rating_prev  │
│        & _rating_batch → stringify 64-bit seeds/RNG → WorldDB.to_dict()      │
│  Load: Pre-mutation gates (version int → keys → fast-path w_meta → 6 deser.) │
│        → WorldDB.from_dict() → Rule 8 migrations → rng.seed before rng.state │
│        → death_reloaded latch (injected CodexStore) → ratings.normalise()    │
└───────────────┬─────────────────────────────────────────┬────────────────────┘
                │                                         │
                ▼ (Slot Saves — Per-Playthrough)          ▼ (Profile Stores — Never Rolled Back)
┌───────────────────────────────────────┐ ┌────────────────────────────────────┐
│ Foundation: SaveStore + TextNorm      │ │ Profile Stores (Outside Slots)     │
│  TextNorm.safe_slot_stem() <= 64B     │ │  CodexStore       user://codex.json│
│  JSON.stringify(d, "", false, true)   │ │  AchievementStore user://achiev... │
│  64 MiB read cap · delete(slot)       │ │  PlayerSettings   user://settings..│
│  UI sidecar: saves/meta/<slot>.json   │ │  OutlinerPins     user://outliner..│
│  Autosave ring: autosave_1..K         │ │  Corrupt → <dst>.corrupt.<ts>.bak  │
└───────────────────┬───────────────────┘ └─────────────────┬──────────────────┘
                    │ Uniform Windows-Safe Backup-Swap      │
                    ▼ (<dst>.tmp → store/flush/err/close →  ▼
                       clear .swap → dst→.swap → tmp→dst → rm .swap;
                       NEVER delete .tmp after dst→.swap; recover orphan .swap)
            ┌──────────────────────────────────────────────────────────┐
            │ OS Filesystem (user://saves/  &  user://)                │
            │ Static data stays in res://assets/data/*.json (w_meta)   │
            └──────────────────────────────────────────────────────────┘
```

### Key Interfaces
```gdscript
# 1. Foundation: src/core/text_norm.gd (ADR-0010 shared utility)
class_name TextNorm extends RefCounted
static func to_nfc(text: String) -> String
static func fold(text: String) -> String
static func safe_slot_stem(text: String, max_bytes: int = 64) -> String

# 2. Foundation: src/core/save/save_store.gd (opaque slot store + fault-injection seam)
class_name SaveStore extends RefCounted
const MAX_READ_BYTES := 67108864 # 64 MiB
var root: String = "user://saves"
func _init(root_dir: String = "user://saves", file_ops: RefCounted = null) -> void
func write(slot: String, data: Variant) -> int          # OK or Godot Error; <dst>.swap protocol
func read(slot: String) -> Variant                      # Dictionary/Variant or null; 64 MiB cap + .swap recovery
func list_slots() -> PackedStringArray                  # .json basenames + orphaned .json.swap recovery
func delete(slot: String) -> int                        # Removes <slot>.json and orphaned <slot>.json.swap
func describe_path(slot: String) -> String              # Local display only

# 3. Foundation: src/gameplay/world/world_db.gd (20 baseline + 21st Phase C2 "auctions": "c")
func to_dict() -> Dictionary                            # {"tables": deep copy, "next_id": copy}
static func from_dict(d: Dictionary, copy_tables: bool = true) -> WorldDB
func prune_events(event_ids: Array) -> int              # S11 cleanup of _tables["events"] + _event_index; returns count of pruned events (matches ADR-0014:221)

# 4. Application Facade: src/gameplay/session/game_session.gd
const SAVE_VERSION := 3
func _init(game_data, llm_service, dao_do_tree = null, codex_inst = null, achievements_inst = null) -> void
func to_dict() -> Dictionary                            # ## Job. No "frontend" key; stringified 64-bit seeds
func load_dict(d: Dictionary) -> Dictionary             # ## Job. Pre-mutation gates; {ok, lines, newly_earned_achievements}
func shutdown() -> void                                 # ## Job. multi_end() + _finish_ratings(false); off-thread in UI

# 5. Profile Stores: src/gameplay/meta/codex_store.gd & achievement_store.gd
func _init(file_path: String = "", file_ops: RefCounted = null) -> void
func load_file() -> void                                # .swap recovery; corrupt -> <dst>.corrupt.<ts>.bak + load_notice
func save() -> bool                                     # Uniform <dst>.swap protocol; refuses directory paths
func take_notice() -> String                            # One-time startup quarantine alert (non-auto-dismissing in UI)

# 6. UI-Owned Contracts (Game UI only; ignored by GameSession & SaveStore)
# Save["frontend"] (ADR-0007 expanded):
#   {"outliner_pins": Array[String], "focus_baselines": Dictionary,
#    "once_per_bottleneck": bool, "once_per_lifespan": bool}
# <saves_dir>/meta/<slot>.json:
#   {"name": String, "date": String, "realm": String, "time": String, "unix": int,
#    "playthrough_mode": String, "playthrough_status": String, "version": int,
#    "map_version": String, "provinces_version": int, "world_data_version": int,
#    "save_mtime": int, "save_size": int}
```

### Implementation Guidelines
- **Must** emit save JSON exclusively via `JSON.stringify(data, "", false, true)` (`full_precision = true`).
- **Must** check `file.store_string(payload) == true`, call `file.flush()`, verify `file.get_error() == OK`, and call `file.close()` on every write across `SaveStore`, `CodexStore`, and `AchievementStore`.
- **Must never** delete `<dst>.tmp` after `<dst>` has been renamed to `<dst>.swap`, and **must never** delete `<dst>` directly before a Windows rename retry.
- **Must never** conflate transient `<dst>.swap` backups with corrupt-profile quarantine `<dst>.corrupt.<ts>.bak` files, and **must** refuse cleanly without modifying directories when a store path resolves to an existing directory.
- **Must** normalize all save slot stems through `TextNorm.safe_slot_stem()` (`src/core/text_norm.gd`) — applying Windows DOS reserved-name prefixing *after* Vietnamese diacritic folding and capping at `<= 64` UTF-8 bytes — and **must never** import or call `WorldDB.fold()` from `src/ui/` (ADR-0006 Decision 4).
- **Must** validate `version` as an exact integer via `DataRegistry.is_json_int` (enforcing `[-2^53, 2^53]` = `[-9007199254740992, 9007199254740992]` per `ADR-0012:99-105`) and enforce fail-closed `w_meta` presence (`map_version`, `provinces_version`, `world_data_version`) *before* `WorldDB.from_dict()` and *before* mutating any `GameSession` field or cancelling in-flight rating batches.
- **Must never** refuse saves on `w_meta.data_version` (content hash is observational only).
- **Must** serialize 64-bit `seed`, `rng_seed`, `rng_state`, and `SeasonBatch.game_seed` as decimal strings and **must** assign `rng.seed` *before* signed `int64_t` `rng.state` on load.
- **Must** mint `playthrough_id` from wall-clock + OS cryptographic entropy (`Crypto.new().generate_random_bytes()`) and **must never** consume `session.rng` draws for it; **must** inject `CodexStore` into `GameSession.new()` before calling `load_dict()`.
- **Must never** store Codex entries, Achievements, or live player settings inside save slots, and **must never** roll back `CodexStore` or `AchievementStore` when loading an older save (`TR-codex-001`).
- **Must** execute `session.to_dict()`, `"frontend"` attach, `JSON.stringify`, `SaveStore.write()`, sidecar write, `_save_rows()`, and `old.shutdown()` off the main thread in Game UI (ADR-0006), reaping finished shutdown threads in `_process()` and joining all threads on window close.
- **Must** validate every field of the expanded ADR-0007 `"frontend"` block with per-field type guards (`is Dictionary` / `is Array` / `is bool`) and **must** merge `meta/<slot>.json` sidecars through an explicit typed allowlist with `save_mtime`/`save_size` staleness guards.
- **Must never** let rolling autosave (`autosave_1..K`) overwrite a player-named manual save slot, and **must** remove `meta/<slot>.json` whenever `SaveStore.delete(slot)` or `TerminalApp._save()` deletes/overwrites a slot.
- **Must** isolate `--demo`, `--shot-and-quit`, and `--windowed-run` uniformly via `_is_test_run()` across saves, settings, outliner pins, Codex, and Achievements so automated runs never touch real `user://` data.

## Alternatives Considered

### Alternative 1: Seed-Plus-Delta Persistence with Worldgen Replay (`TR-save-003` Literal Wording)
- **Description**: Store only `game_seed`, static data versions, and per-entity deltas relative to freshly generated worldgen output, replaying `WorldBuilder` on every load and applying diffs.
- **Pros**: Smaller on-disk save files (low hundreds of KB to a few MB instead of `<= 25 MiB`).
- **Cons**: Post-Stage-8 (`bfc48f75`) 5,000-cultivator world generation takes `~15.2–15.3 s` (`world-database.md` OQ #7), exceeding the `<= 2.0 s` p95 load budget by `> 7.5×`; diffing and replaying mutations across 21 mutable tables (`people`, `items`, `ties`, `provinces`, `markets`, `auctions`, `events`) adds severe complexity and silent drift risk whenever worldgen tweaks land.
- **Rejection Reason**: Rejected by the user on `2026-11-29` (`save-load.md` OQ #4 Option A; `world-database.md` OQ #7 Option A). Full `WorldDB` snapshots meet the `<= 25 MiB` / `<= 2.0 s` budgets while keeping static terrain grids and catalogues in `assets/data/*.json`.

### Alternative 2: Bump Envelope to `SAVE_VERSION = 4` with Full v3 Item Migration (`AC-ID-68` Original Wording)
- **Description**: Raise `SAVE_VERSION` from `3` to `4`, drop `version: 1`, and maintain a multi-version envelope migration table alongside `w_meta` checks for every subsystem schema addition.
- **Pros**: Literal compliance with the older `architecture.md:158` and pre-sync `AC-ID-68` wording.
- **Cons**: Creates two overlapping compatibility axes (`SAVE_VERSION` bumps vs. `w_meta` refusal stamps from ADR-0008/0009), forces boilerplate envelope version churn for additive Phase C fields (`#11`, `#16`, `#18`, `#19`, `#20`, `#24`, `#32`, `#35`), and contradicts the pre-release refusal precedent already accepted in ADR-0008 D7 and ADR-0009 D9.
- **Rejection Reason**: Rejected by the user on `2026-11-29` (`save-load.md` OQ #3 Option A). Hybrid `SAVE_VERSION = 3` + fail-closed `w_meta` stamps + additive idempotent field defaults cleanly separate unmigratable world breaks from backward-compatible field additions.

### Alternative 3: Binary Serialization (`FileAccess.store_var()` / SQLite) or Direct Overwrite
- **Description**: Replace JSON saves with Godot's binary `store_var()` or embedded SQLite to eliminate `JSON.parse()` `int -> float` widening and shrink files, or keep direct `FileAccess.WRITE` overwrites.
- **Pros**: Binary `store_var()` preserves `TYPE_INT` natively and writes slightly faster; direct overwrite is simpler code.
- **Cons**: `store_var()` breaks human inspection, Debug Terminal/QA diffing, and single-player mod/debug transparency (`save-load.md` Overview trust boundary) and introduces Godot binary-format coupling; SQLite adds a GDExtension native dependency with cross-platform build burden; direct overwrite corrupts a player's 90-minute save on any mid-write crash or Windows file lock.
- **Rejection Reason**: Rejected by the user on `2026-11-29` (`save-load.md` OQ #2 Option A). Compact full-precision JSON with `<dst>.swap` backup-swap delivers crash safety, zero native dependencies, and full debuggability within the `<= 25 MiB` / `<= 2.0 s` budgets.

### Alternative 4: Move `meta/<slot>.json` Sidecars into `SaveStore` or Embed Profile State in Saves
- **Description**: Have `SaveStore.write()` parse the save payload to write sidecars for all frontends, or store Codex/Achievements inside each save slot.
- **Pros**: Debug Terminal saves would automatically get UI sidecars; single-file portability for profile state.
- **Cons**: Violates `SaveStore`'s Foundation-layer opaque-payload boundary (pulling gameplay/UI display formatting into `src/core/save/`); embedding Codex/Achievements into saves violates `TR-codex-001` and allows loading an older save to erase One Life death records and profile discoveries.
- **Rejection Reason**: Rejected by the user on `2026-11-29` (`save-load.md` OQ #5 Option A; `codex-karmic-carryover.md` Rule 7). Keeping sidecars UI-owned with `save_mtime`/`save_size` staleness guards + Terminal invalidation preserves clean layering, and external profile stores uphold `TR-codex-001`.

## Consequences

### Positive
- Eliminates all Windows double-deletion, partial-write corruption, and DOS reserved-name (`CON`/`Còn`/`Côn`) data-loss bugs across `SaveStore`, `CodexStore`, and `AchievementStore`.
- Guarantees zero-mutation refusal on corrupt, version-incompatible, or `w_meta`-mismatched saves before expensive 21-table `WorldDB.from_dict()` and `O(E)` `_event_index` work runs.
- Closes 64-bit `seed` truncation and mid-season Power Rankings drift, making Pillar 2 save/load determinism exact across season boundaries and mid-season reloads.
- Reconciles `TR-save-001`, `TR-save-002`, `TR-save-003`, `TR-codex-001`, and `TR-quests-001` cleanly with shipped architecture and all 2026-11-29 ratified GDDs.
- Keeps the Game UI main thread hitch-free (`<= 16.7 ms`) during multi-MB saves, loads, and session shutdowns, while delivering Phase C rolling autosave and slot deletion.

### Negative
- Full `WorldDB` snapshots occupy more disk space (`<= 25 MiB` target) than a seed-plus-delta scheme and rely on Living World Tick S11 `WorldDB.prune_events()` to cap multi-century event growth.
- Draining an in-flight mid-season `_rating_batch` inside `to_dict()` for mid-season determinism introduces a ~36–50 s save wait if the player saves immediately after a season rollover while ratings are still running (mitigated by explicit UI waiting status and future worklist-persistence optimization).
- Historical pre-`w_meta` `version: 1` saves are retired and can no longer load once `w_meta` fails closed.
- Keeping `meta/<slot>.json` UI-owned means Debug Terminal saves show a fallback notice in Game UI (`"No details for this file"`) rather than rich preview metadata until loaded and re-saved from UI.

## Risks
- **Mid-season `_rating_batch` drain UX stall (~36–50 s):** If players save mid-season while a 5,000-cultivator rating batch is running, `to_dict()` blocks on worker completion. *Mitigation:* Run save off the main thread with an explicit status indicator ("Finishing rankings before saving…"), exclude batch-drain wait from the `<= 2.0 s` serialization budget, and evaluate persisting the season-start planned worklist/seed as a post-Milestone-0 optimization.
- **No kernel `fsync` in Godot `FileAccess.flush()`:** `flush()` flushes Godot/C++ buffers to the OS page cache, not physical disk platters; an OS BSOD or sudden power loss could still lose recently flushed sectors (though `<dst>.swap` keeps either the prior or new committed file intact on NTFS journaled metadata). *Mitigation:* Enforce strict `.tmp` → `.swap` → `.json` ordering, verify `store_string()` + `get_error()` + `close()`, and recover orphan `.swap` on read/list.
- **Peak RAM spike (`>= 2×` `WorldDB`) during save/load deep copies:** Unconditional `.duplicate(true)` on a 25 MiB world during `to_dict()` and `from_dict()` spikes transient RAM. *Mitigation:* Provide `copy_tables: bool = true` on `WorldDB.from_dict()` so disk loads from freshly parsed JSON pass `false`, and enforce S11 `prune_events()` to bound table growth.
- **Windows antivirus/indexer transient locks on `.swap` / `.tmp` renames:** Windows Defender or Search Indexer can momentarily hold a newly closed `.tmp` file. *Mitigation:* Never delete `.tmp` after moving `<dst>` → `.swap`, restore `.swap` → `<dst>` on rename failure, and surface orphaned `.swap` files in `list_slots()` and `read()`.
- **Cross-ADR drift between ADR-0007, ADR-0008, and ADR-0011 (RESOLVED 2026-11-29):** Both amendments are **completed 2026-11-29** (`ADR-0007` updated to pre-job `"frontend"` capture + worker-thread attach/write and expanded 4-key schema; `ADR-0008` Decision 10 corrected from `schema_version` to `provinces_version`).

## GDD Requirements Addressed

| GDD System | Requirement | How This ADR Addresses It |
|---|---|---|
| `design/gdd/save-load.md` | Rules 1–12, OQ #1–#5 (ratified 2026-11-29), `AC-SL-01..29`, `<= 25 MiB` / `64 MiB` / `<= 2.0 s` budgets | Codifies all 12 Core Rules verbatim across Decisions 1–6: `TextNorm.safe_slot_stem()`, `<dst>.swap` / `.corrupt.<ts>.bak`, hybrid `SAVE_VERSION = 3` + fail-closed `w_meta`, full snapshot, profile separation, off-thread save/shutdown, sidecars, Phase C rolling autosave & `SaveStore.delete()` |
| `design/gdd/world-database.md` | Rules 1, 4, 9, 13, 16; OQ #2, #4, #5, #6, #7 (ratified 2026-11-29); `AC-WD-10b`, `AC-WD-13`, `AC-WD-13b`, `AC-WD-15c`, `AC-WD-16b` | Ratifies 20 baseline + 21st Phase C2 `"auctions": "c"` full snapshot, `from_dict(d, copy_tables = true)` with `raw is Dictionary` guard, transient `_hook_dirty` + pure `_build_tie_index()`, S11 `prune_events()`, and `TextNorm` extraction closing ADR-0006 D4 drift |
| `design/gdd/codex-karmic-carryover.md` | `TR-codex-001`, Rules 2, 3, 7, 11 (`AC-CK-03`, `AC-CK-15`, `AC-CK-21`) | Locks `user://codex.json` outside save slots (never rolled back), OS-entropy `playthrough_id`, mandatory `CodexStore` injection for `death_reloaded` latching, and read-only `"ended"` save contract |
| `design/gdd/achievements.md` | Rules 3, 5, 6, 8, 9 (`AC-B01..AC-B04`) | Locks `user://achievements.json` outside save slots, wires `AchievementStore` into `GameSession` & `MapScreen` with uniform `<dst>.swap` + `<dst>.corrupt.<ts>.bak` + directory-path guard + `take_notice()`, empty-ID One Life denial, and persisted milestone fields |
| `design/gdd/item-database.md` | `TR-save-002`, `AC-ID-68` (reconciled 2026-11-29) | Reconciles `AC-ID-68` under hybrid `SAVE_VERSION = 3` + fail-closed `w_meta` + additive idempotent item field defaults (`bound`, `reserved`, `damage_type`, `origin_market`), retiring the `version > 3` bump |
| `design/gdd/travel-map.md` | `TR-save-003` (`:511, 1162`), `MapKnowledge` bitset persistence | Reconciles `TR-save-003` to full `WorldDB` snapshot + static terrain in `assets/data/world_continent.json` guarded by `map_version`; hardens `MapKnowledge.from_dict()` base64 pre-check and bounds guards |
| `design/gdd/quests.md` | `TR-quests-001` (`AC-QS-07`, `AC-QS-71`) | Persists bound quest plans/briefs and localized `(template_id, variant_idx, slots, params, source_fact)` in `WorldDB` `quests` table without regeneration on reload |
| `design/gdd/canh-gioi.md` | `TR-save-001`, Edge Cases (`version == 2` 300-level ladder refusal), `AC-CG-56` | Preserves explicit `version == 2` refusal message and JSON-normalized deep-equal round-trip contract for realm/ladder/bottleneck records |
| `design/gdd/power-rankings.md` | Rule 13, `AC-PR-48` | Persists profile-free `rating_pending` and `rating_current` with stringified `game_seed`, re-snaps `0.1` steps via `RatingService.normalise_loaded()` |
| `design/gdd/localization.md` | Rule 7, Rule 8, Rule 13 & F5 (`TextNorm`) | Delegates slot normalization to `src/core/text_norm.gd` `TextNorm.safe_slot_stem()`, preserves `(text_key, text_params)` in chronicle `events`, and keeps `PlayerSettings.locale` in `user://settings.cfg` |
| `design/gdd/progression-edges.md`, `talismans.md`, `market.md` | `pending_perk_offer` (`perk_pick`), 8-field `sealing_job`, `"auctions": "c"` 21st table | Persists and validates `pending_perk_offer` tuple, preserves `sealing_job` across `to_dict()`/`multi_end()`, and includes Phase C2 `"auctions"` table under `SAVE_VERSION = 3` |

## Performance Implications
- **CPU:** Full `WorldDB` JSON stringify/parse and `O(E)` `_event_index` rebuild execute exclusively on the `BackgroundCall` worker thread in Game UI, keeping main-thread frame time `<= 16.7 ms` (never `> 33 ms`). Fast-path `w_meta` pre-checking avoids wasted `WorldDB.from_dict()` / `_event_index` CPU work on incompatible saves. Pure `_build_tie_index()` eliminates the post-load `_hook_dirty` dirty-all storm, protecting `TR-world-004` (`ties S8b <= 7 ms p95`).
- **Memory:** Uncompressed 5,000+ cultivator snapshot targets `<= 25 MiB` (soft warning `> 16 MiB`; hard `64 MiB` read guard in `SaveStore.read()` prevents OOM). Passing `copy_tables = false` on freshly parsed disk loads avoids `>= 2×` peak load-RAM duplication, and reaping finished off-thread `old.shutdown()` `Thread` handles in `_process()` frees replaced 5,000-cultivator graphs promptly.
- **Load Time:** Full `WorldDB` snapshot eliminates `~15.2–15.3 s` worldgen replay on load, targeting `<= 2.0 s` p95 for both `to_dict() + stringify + write` and `read + load_dict` on desktop hardware (excluding any in-flight mid-season `_rating_batch` drain wait). Opening the Game Menu (`_save_rows()` reading `meta/<slot>.json` sidecars only) stays `< 200 ms`.
- **Network:** Not applicable (offline single-player local `user://` persistence only).

## Migration Plan
1. **ADR Acceptance & Cross-Doc Errata (Phase C Milestone 0 — Pre-Code):**
   - **Completed 2026-11-29:** `ADR-0010` (`TextNorm`), `ADR-0011` (this ADR), and `ADR-0012` (`2^53` / JSON numeric contract) accepted (user ruling A2), and both cross-ADR amendments completed (`ADR-0007` pre-job `"frontend"` capture + worker-thread attach/write + expanded 4-key schema; `ADR-0008` Decision 10 `schema_version` → `provinces_version`). Accept `ADR-0006` alongside `ADR-0005` once Technical Setup verification completes.
   - Update `docs/architecture/tr-registry.yaml` (`TR-save-002`, `TR-save-003` rewordings), `docs/architecture/requirements-traceability.md`, `docs/architecture/architecture.md:158`, and `design/registry/entities.yaml` (`SAVE_VERSION`, `SAVE_VERSIONS_READ`, `playthrough_status`) via `/architecture-review`.
2. **P0 Foundation & Crash-Safety Landings (Phase C Milestone 0):**
   - Implement `src/core/text_norm.gd` (`TextNorm.to_nfc()`, `fold()`, `safe_slot_stem()`), migrate all 8 UI scripts off `WorldDB.fold()`, add `"WorldDB"` to `ui_frontend_rule_test.gd` `BANNED_NAMES`, and wire `SaveStore` / `GameMenu.slot_name()`.
   - Upgrade `SaveStore`, `CodexStore`, and `AchievementStore` to the uniform `<dst>.swap` write protocol, orphan `.swap` recovery, `64 MiB` read cap, directory-path guard, `<dst>.corrupt.<ts>.bak` quarantine + `take_notice()`, and injectable file-ops seam; add `tests/unit/save/save_store_test.gd`.
3. **P0 Session Validation, Determinism & Lifecycle Hardening (Phase C Milestone 0):**
   - Close `GameSession.load_dict()` `w_meta` bypass and implement strict 6-stage pre-mutation validation across all 6 deserializers; harden `WorldDB.from_dict(d, copy_tables = true)` and fix `_hook_dirty` `_tie_on` gating / pure `_build_tie_index()`.
   - Stringify `seed` and `SeasonBatch.game_seed`, persist `"rating_current"`, mint OS-entropy `playthrough_id` (0 `session.rng` draws), enforce `"ended"` read-only mode and state-tuple invariants, fix Rule 8 migration bugs, and wire `AchievementStore` + startup `take_notice()` + unified `_is_test_run()` into `MapScreen`.
4. **P0/P1 Off-Thread Pipeline, Sidecars & Phase C Save Features:**
   - Move `JSON.stringify`, `SaveStore.write()`, sidecar write, `_save_rows()`, and `old.shutdown()` off the main thread with `_process()` thread reaping and clean `NOTIFICATION_WM_CLOSE_REQUEST` / `TerminalApp` teardown; harden `meta/<slot>.json` sidecars + `TerminalApp._save()` invalidation + `Quit & Save` auto-disambiguation (`_2`, `_3`, …).
   - Implement Phase C rolling autosave (`autosave_1..K`) and `SaveStore.delete(slot)` + confirmed `GameMenu` Delete (`AC-SL-29`), and add `"auctions": "c"` as the 21st `WorldDB` table in Phase C2.

## Validation Criteria
- **Storage, naming & crash safety (`tests/unit/save/save_store_test.gd`):** `AC-SL-01`, `AC-SL-02a/b`, `AC-SL-03b`, `AC-SL-04` (fault-injection across `store_string()`, `get_error()`, stale `.swap` removal, `dst→swap`, and `tmp→dst` proving zero double-deletion and orphan `.swap` recovery in `read()` & `list_slots()`), `AC-SL-22` (folded Vietnamese `"Còn"`/`"Côn"` → `"slot_con"`, control chars, `<= 64` UTF-8 bytes, case-insensitive overwrite), and `64 MiB` read cap (`AC-SL-26`).
- **Versioning, fail-closed `w_meta` & 6-deserializer safety (`tests/unit/session/`):** `AC-SL-07`, `AC-SL-08a/b`, `AC-SL-09`, `AC-SL-10`, `AC-SL-11`, `AC-SL-12a/b/c`, `AC-SL-13`, `AC-SL-19`, `AC-WD-15a/c`, `AC-ID-68` (confirming exact-integer `version`, v2 refusal, fail-closed missing/empty `w_meta`, fast-path `w_meta` refusal before `WorldDB.from_dict()`, zero pre-refusal session mutation, base64 syntax pre-check, and idempotent migrations).
- **Full-snapshot round-trip & determinism (`tests/unit/world/`, `tests/unit/ranking/`, `tests/integration/`):** `AC-SL-05`, `AC-SL-06a/b`, `AC-SL-14`, `AC-SL-28`, `AC-WD-10b`, `AC-WD-13`, `AC-WD-13b`, `AC-PR-48`, `AC-QS-07/71` (20/21-table JSON-normalized structural equality within `1e-12 * max(1.0, |a|)`, `seed > 2^53`, signed `int64_t` `rng_state`, mid-season `rating_current` parity, zero shallow aliasing, and pure `_build_tie_index()`).
- **Profile separation, lifecycle & test isolation (`tests/integration/codex/`, `tests/unit/ui/`):** `AC-SL-15`, `AC-SL-16a/b`, `AC-SL-20`, `AC-SL-23`, `AC-SL-25a/b`, `AC-SL-27`, `AC-CK-03/15/21` (Codex/Achievements non-rollback, `.corrupt.<ts>.bak` quarantine + startup `take_notice()`, OS-entropy `playthrough_id`, `"ended"` read-only mode, `pending_perk_offer` `"perk_pick"` restoration, unified `--windowed-run` isolation).
- **Off-thread pipeline, sidecars & Phase C features (`tests/integration/ui/`, `tests/performance/`):** `AC-SL-17`, `AC-SL-18`, `AC-SL-21` (dual `1280x720` screenshots), `AC-SL-24` (off-thread save/shutdown, `sealing_job` survival across `to_dict()`/`multi_end()`, `Quit & Save` disambiguation), `AC-SL-26` (`<= 25 MiB` CI check + `<= 2.0 s` p95 desktop perf harness), `AC-SL-29` (rolling `autosave_1..K` + `SaveStore.delete()` + sidecar removal).

## Related
- **ADRs:** `docs/architecture/adr-0002-random-streams.md` (Accepted), `docs/architecture/adr-0006-game-session-facade.md`, `docs/architecture/adr-0007-frontend-block-in-saves.md` *(Accepted; amendment completed 2026-11-29)*, `docs/architecture/adr-0008-provinces-as-world-records.md` *(Accepted; key-name erratum completed 2026-11-29)*, `docs/architecture/adr-0009-world-depth-export.md` (Accepted), `docs/architecture/adr-0010-string-externalization.md` *(Accepted — String Externalization / `TextNorm`)*, `docs/architecture/adr-0012-data-driven-config-and-registry.md` *(Accepted — Data-Driven Config & JSON Numeric Policy)*.
- **Architecture & Traceability:** `docs/architecture/architecture.md`, `docs/architecture/requirements-traceability.md`, `docs/architecture/tr-registry.yaml`, `production/session-logs/decision-log.md`.
- **Design Documents:** `design/gdd/save-load.md`, `design/gdd/world-database.md`, `design/gdd/codex-karmic-carryover.md`, `design/gdd/achievements.md`, `design/gdd/item-database.md`, `design/gdd/travel-map.md`, `design/gdd/quests.md`, `design/gdd/canh-gioi.md`, `design/gdd/power-rankings.md`, `design/gdd/localization.md`, `design/gdd/progression-edges.md`, `design/gdd/talismans.md`, `design/gdd/market.md`, `design/ux/game-menu.md`.
