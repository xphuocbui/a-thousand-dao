# Save Compatibility Contract — *Ten Thousand Daos* 1.0

**Status:** Active (1.0 Ship Policy — FP-76 / TR-14)  
**Extends:** [ADR-0011 — Save Format and WorldDB Persistence](adr-0011-save-format-and-worlddb-persistence.md)  
**Primary Implementations:** `src/core/save/save_store.gd`, `src/core/save/atomic_file_store.gd`, `src/gameplay/session/session_persistence.gd`, `src/ui/greybox/map_save_coordinator.gd`, `src/gameplay/meta/achievements.gd`

---

## 1. Purpose

This document defines the binding **1.0 save-compatibility guarantee** for *Ten Thousand Daos* (`Vạn Đạo Trường Sinh`). Every `1.0.x` patch release MUST preserve loadability of all saves created on `1.0.0` (and on late `0.9.x` release candidates sharing the same frozen stamps below) without silent data loss or bricked runs.

---

## 2. Wire Format, Compression & Size Caps (`SaveStore`)

### 2.1 Transparent Gzip & Legacy Plain-JSON Compatibility
- **Format detection by magic bytes (never by filename extension):** All save slots are stored as `<root>/<canonical_slot>.json`. On read, `SaveStore.is_gzip_bytes()` inspects the first two bytes for the RFC 1952 gzip header (`0x1F 0x8B`).
  - If `0x1F 0x8B` is present, `SaveStore._read_payload_text()` decompresses via `PackedByteArray.decompress_dynamic(cap, FileAccess.COMPRESSION_GZIP)` and decodes UTF-8.
  - Otherwise, the file is decoded directly as legacy plain-text UTF-8 JSON.
- **Write threshold:** When `compress_saves == true` (the default), payloads with UTF-8 length `>= GZIP_MIN_BYTES` (`1024 B`) are transparently gzip-compressed. Tiny sidecars (such as `meta/<slot>.json`) remain plain UTF-8 JSON.
- **Backward compatibility promise:** `SaveStore.read()` MUST continue to accept both gzip-compressed and legacy uncompressed UTF-8 JSON files across the entire `1.x` lifecycle.

### 2.2 Split Read Caps & Write-Side Growth Guard (FP-09 / TR-08)
Because a 5,000-cultivator world snapshot compresses ~7–8× under gzip (e.g., ~27.4 MiB uncompressed → ~3.65 MiB on disk at Year 10), on-disk and decompressed caps are strictly separated:

| Constant (`SaveStore`) | Value | Scope |
|---|---|---|
| `MAX_COMPRESSED_READ_BYTES` (alias `MAX_READ_BYTES`) | `67,108,864 B` (`64 MiB`) | Hard cap on raw on-disk file length checked **before** `get_buffer()` / `get_as_text()`. |
| `MAX_DECOMPRESSED_READ_BYTES` | `268,435,456 B` (`256 MiB`) | Hard cap on decompressed UTF-8 JSON passed to `decompress_dynamic()`. |
| `WRITE_WARN_DECOMPRESSED_BYTES` | `134,217,728 B` (`128 MiB`, 50%) | Write-side warning threshold (`push_warning` + `last_write_size_warning`). |

- **Never silently brick a save on write:** If a write crosses `50%` (`128 MiB`) or `100%` (`256 MiB`) of `MAX_DECOMPRESSED_READ_BYTES` (or `64 MiB` compressed), `SaveStore.write()` emits an explicit warning with exact byte/MiB figures so growth regressions are caught immediately in QA and logs.

### 2.3 Atomic Commit, Orphan Recovery & Filename Safety
- Every save write uses the Windows-safe `<dst>.tmp` → `<dst>.swap` backup-swap protocol (`SaveStore._write_bytes_atomic` / `AtomicFileStore.write_text`) with `flush()` + `get_error()` verification and zero double-deletion after `dst → .swap`.
- Both `SaveStore.read()` and `SaveStore.list_slots()` automatically surface and recover orphaned `<slot>.json.swap` files if a crash interrupted the final rename.
- Slot stems are normalized via `TextNorm.safe_slot_stem` (UTF-8 NFC, Vietnamese diacritic folding, control-char stripping, `<= 64` UTF-8 bytes, Windows DOS reserved names `CON`/`NUL`/`AUX`/`PRN`/`COM1..9`/`LPT1..9` prefixed with `slot_`).
- A corrupt or incompatible save file is **never modified, deleted, or quarantined** by `SaveStore.read()`.

---

## 3. Version Stamps & Major/Minor `world_data_version` Policy

### 3.1 Frozen 1.0 Stamps
Pre-mutation load validation (`SessionPersistence.load_dict()` and `MapSaveCoordinator.build_save_rows()`) checks four structural stamps:

| Stamp | Live 1.0 Value | Source File | Gate Type |
|---|---|---|---|
| `version` (`SAVE_VERSION`) | `3` (`SAVE_VERSIONS_READ = [3]`) | `src/gameplay/session/session_persistence.gd` | Hard equality / supported-set check |
| `w_meta.map_version` | `"c0deaf04bb7f894f"` | `assets/data/world_continent.json` | Hard equality check |
| `w_meta.provinces_version` | `2` | `assets/data/provinces.json` | Hard equality check |
| `w_meta.world_data_version` | `1` | `assets/data/world_history.json` | Hard equality check |

### 3.2 `1.0.x` Patch Policy (Strict Freeze)
Across all `1.0.x` bugfix, balance, localization, UI, audio, and minor content patches:
1. **`SAVE_VERSION`, `map_version`, `provinces_version`, and `world_data_version` are FROZEN.** Do not bump any of these four values in a `1.0.x` patch.
2. **Observational data edits stay compatible:** Tuning values in `assets/data/*.json`, localization `.po`/overlay updates, VFX/audio configs, new additive events/quests/items/recipes, and bugfixes in simulation code do **not** require a version bump.
3. **Never delete or repurpose existing IDs in `1.0.x`:** Existing place IDs, province IDs, sect IDs, fixed-cast IDs, item IDs, diagram IDs, and Way IDs referenced by active saves MUST remain valid or be reconciled gracefully on load.

### 3.3 `1.x` Minor & `2.0` Major Expansion Policy
When a future expansion genuinely changes continent topology (`map_version`), province partitioning (`provinces_version`), authored world history/cast roster (`world_data_version`), or the core envelope schema (`SAVE_VERSION`):
1. **Prefer additive migration first:** If a `SAVE_VERSION` bump (`3 → 4`) can be upgraded deterministically in memory inside `SessionPersistence.load_dict()`, add the previous version to `SAVE_VERSIONS_READ` and run a pure pre-mutation migrator (like the existing Đạo Đồ redraw point refund).
2. **Breaking world-layout bumps (`map_version` / `provinces_version` / `world_data_version`):** Reserve strictly for major expansions (`1.1+` / `2.0`), announce prominently in release notes, keep the fail-closed localized incompatibility message in the Load menu (`MapSaveCoordinator.build_save_rows()`), and ship an opt-in legacy beta branch (e.g., `1.0-legacy`) so players can finish in-progress multi-century runs.

---

## 4. Additive-Field Defaults & Graceful Reconciliation

Every new field introduced to the save envelope, `Character`, or any `WorldDB` table in `1.0.x` MUST obey all four rules:

1. **Optional on read with deterministic defaults:** Never append new keys to the required-key rejection list in `SessionPersistence.load_dict()` (`["seed", "rng_seed", "rng_state", "year", "season", "player_id", "db"]`). Always deserialize new fields with `.get("new_field", <safe_default>)`.
2. **Strict type validation only when present:** Follow the existing pattern (`if data.has("field") and not (data["field"] is <Type>): return _err(...)`) so absent fields default cleanly while corrupt present values still fail closed.
3. **Active-life-only grandfathering (ADR-0011 §3 Rule 8):** Post-load structural backfills (starter formation diagram, Cave Abode record creation/reconciliation, `DaoWay.reconcile_character()` point refunds for removed Way nodes) MUST run **only** when `not s.life_over and s.player.alive` so deceased/ended playthroughs remain immutable historical records.
4. **Zero-mutation on rejection:** `SessionPersistence.load_dict()` validates the envelope, `w_meta`, `WorldDB` tables, `Character`, and pending modal state **before** mutating any live `GameSession` field or cancelling active rating batches.

---

## 5. One Life (`MODE_ONE_LIFE`) & `death_reloaded` Semantics

*Ten Thousand Daos* ships two playthrough modes (`KarmicRules.MODE_CONTINUE`, default/recommended, and `KarmicRules.MODE_ONE_LIFE`, opt-in permadeath):

1. **Save & Load Controls in One Life:**
   - **`F9` Quick-Load** is disabled in `MODE_ONE_LIFE` (`can_quickload_mode`).
   - **`F5` Quicksave** and manual saves remain available as save-and-exit bookmarks so players are never forced to keep the game open across sessions (rolling autosave also runs on exit, including `Alt+F4` / window close).
2. **Post-Death Reload Latch (`death_reloaded`, Rule 11 / `AC-CK-21`):**
   - Each playthrough carries an immutable `playthrough_id` stored in both the save file and the profile-level `CodexStore`.
   - When a player dies in `MODE_ONE_LIFE`, the ended life is recorded in `CodexStore` under that `playthrough_id`.
   - If the player later loads an earlier save from that same `playthrough_id` while `not s.life_over`, `SessionPersistence.load_dict()` calls `Achievements.should_mark_death_reloaded(playthrough_mode, playthrough_id, codex_store)` and permanently latches `s.death_reloaded = true` (and saves with `playthrough_id == ""` in One Life also latch `death_reloaded = true` as a fail-closed guard).
   - Once `death_reloaded == true`, `Achievements.one_life_eligible()` returns `false` permanently for that playthrough, disqualifying `one_life` prestige badges while allowing the player to keep playing the loaded save without error.
3. **Profile Store Isolation:** Cross-life stores (`codex.json`, `achievements.json`) live outside per-slot saves, enforce their own `16 MiB` `MAX_READ_BYTES` cap, and quarantine corrupt files to `.corrupt.<ts>.bak` with a persistent non-auto-dismissing `ProfileNoticeAlert` (`MapScreen`) rather than silently wiping profile history.

---

## 6. Release & PR Checklist for Save-Touching Changes

Before shipping any change touching `src/core/save/`, `src/gameplay/session/session_persistence.gd`, `WorldDB` schemas, or `w_meta` version stamps:

- [ ] `python -I tools/run-tests-balanced.py tests/unit/core/save_store_test.gd tests/unit/core/profile_store_hardening_test.gd --jobs 1` passes 100%.
- [ ] All newly serialized fields default safely when absent from an older `SAVE_VERSION = 3` save.
- [ ] None of `SAVE_VERSION`, `map_version`, `provinces_version`, or `world_data_version` changed in a `1.0.x` patch.
- [ ] Save-growth benchmark confirms uncompressed payload stays well below `WRITE_WARN_DECOMPRESSED_BYTES` (`128 MiB`) and `roundtrip_ok == true`.
