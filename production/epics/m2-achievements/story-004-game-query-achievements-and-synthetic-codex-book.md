# Story 004: `GameQuery.achievements_view()` Facade & Synthetic 11th `Codex` Book Injection

> **Epic**: Achievements (Thành Tựu) (`m2-achievements`)
> **Status**: Done
> **Layer**: Presentation
> **Type**: Logic
> **Estimate**: S
> **Manifest Version**: 2026-12-01
> **Last Updated**: 2026-12-01

## Context

**GDD**: `design/gdd/achievements.md` (`#32`, Rules 8 & 10, Formula F5, `AC-AC-18`, `AC-AC-19`)
**Requirement**: `TR-session-001`, `TR-codex-001`, `TR-ach-001`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: `ADR-0006: GameSession Facade & Frontend Rule`, `ADR-0011: Save Format & WorldDB Persistence`, `ADR-0002: Random Streams`
**ADR Decision Summary**: Adds stateless, side-effect-free `GameQuery.achievements_view(s, book)` returning deep-copied snapshots (`duplicate(true)`) with Formula F5 orphan-safe completion counts and injects the synthetic 11th *Achievements* book into `GameQuery.codex_view(s)` with `counts_for_karma: false` without ever touching `meta_codex.json` or `CodexStore`.
**ADR Version**: `2026-11-29`

**Engine**: Godot 4.7.1 | **Risk**: LOW
**Engine Notes**: Plain stateless `static func` GDScript inside `GameQuery` using pure-JSON `Dictionary.duplicate(true)` / `Array.duplicate(true)` (empirically verified clean on Godot 4.7.1 in `ADR-0006` Probe #1). Zero `Node`, scene, `FileAccess`, or RNG calls.

**Control Manifest Rules (this layer)**:
- Required: Keep `GameQuery.achievements_view()` and `GameQuery.codex_view()` strictly pure-peek (`to_dict()`, `rng.state`, and `AchievementStore` byte-identical before/after), returning deep copies via `duplicate(true)`; keep `GameQuery` stateless (no `static var` caches; ephemeral memoization only in non-serialized `GameSession._read_cache` if needed); add unit tests verifying frontend boundary & pure-peek invariance.
- Forbidden: Never mutate `WorldDB`, `session.rng`, `CodexStore`, or `AchievementStore` inside `GameQuery`; never drain `store.take_notice()` inside `GameQuery` (peek `store.load_notice` non-destructively instead); never add `"achievements"` to `assets/data/meta_codex.json` or `CodexStore`.
- Guardrail: `GameQuery.achievements_view()` and `GameQuery.codex_view()` complete in `<= 10 ms` headless (`0` disk I/O, `0` RNG draws).

---

## Acceptance Criteria

*From GDD `design/gdd/achievements.md` (Rules 8 & 10, Formula F5, `AC-AC-18`, `AC-AC-19`), scoped to this story:*

- [x] **AC-1 (`GameQuery.achievements_view(s, book)` pure-peek contract & start-menu support — `AC-AC-18`)**: `GameQuery.achievements_view(s: GameSession, book: Achievements = null) -> Dictionary` returns a deep-copied, strictly read-only snapshot containing: `total: int`, `earned_count: int`, `pct: float`, ordered `6`-category `categories: Array` of `{id, name_key, name, earned_count, total, entries: [{id, name, desc, category, one_life, requires_tribulation, earned, life, year, age, progress_key, progress_params, progress_text}]}`, `eligibility: {can_earn_normal, can_earn_one_life, can_earn_tribulation, birth_mode, cheated, playthrough_mode, death_reloaded, tribulation_enabled, reason_entries, reasons}`, sorted `hoa_than_root_tiers: Array[int]`, and non-destructive `notice: String` (`store.load_notice`); accepts `s == null` with an explicit `book` for start-menu inspection; mutating any returned dictionary/array does not affect subsequent calls; and `s.to_dict()`, `s.rng.state`, and `AchievementStore.load_notice` remain identical before and after the call (`0` writes, `0` RNG draws, `<= 10 ms` headless).
- [x] **AC-2 (Formula F5 profile completion & orphan-ID bounds — `AC-AC-18`)**: `GameQuery.achievements_view()` computes `earned_count` strictly over the intersection of `store.earned` and the active catalogue `A` (`0 <= earned_count <= total`, `pct = 0.0` when `total == 0` else `100.0 * float(earned_count) / float(total)`), ensuring category `total` values sum to `total` (`11 + 11 + 4 + 6 + 4 + 4 = 40`) and category `earned_count` values sum to `earned_count`, so unknown legacy/modded IDs in `store.earned` never inflate `earned_count > total` or `pct > 100.0` while remaining preserved untouched in `store.earned` on save; and `ngu_can_hoa_than` includes structured tier progress (`earned_tiers.size()` of `5`, listing completed and remaining root tiers).
- [x] **AC-3 (Synthetic 11th book in `GameQuery.codex_view(s)` & `CodexStore` zero-Karma isolation — `AC-AC-19`)**: `GameQuery.codex_view(s)` computes `av = GameQuery.achievements_view(s)`, appends the synthetic 11th book descriptor `{"id": "achievements", "name_key": "ui.codex.book.achievements", "name": "Achievements (Thành Tựu)", "effect": "", "counts_for_karma": false, "has_known_tier": false, "earned": av.earned_count, "total": av.total}` to `books` (preserving all `10` knowledge/lives books untouched), and embeds `out["achievements"] = av`, without adding `"achievements"` to `assets/data/meta_codex.json` or `CodexStore`; earning `5` achievements with `0` Codex entries leaves `CodexStore.total_entries() == 0`, `s.k_new_this_life == 0`, and `KarmicRules.karma_earned()` contributing `0` Karma from achievements.

---

## Implementation Notes

*Derived from `ADR-0006`, `ADR-0011`, and `design/gdd/achievements.md` Rules 8, 10 & Formula F5:*

- In `src/gameplay/session/game_query.gd`:
  - Add `static func achievements_view(s: GameSession, book: Achievements = null) -> Dictionary`:
    - Resolve `var active_book: Achievements = book if book != null else (s.achievements if s != null else null)`. If `active_book == null` or `active_book.store == null`, return a clean empty structure (`total: 0, earned_count: 0, pct: 0.0, categories: [], eligibility: {...}, hoa_than_root_tiers: [], notice: ""`).
    - Group `active_book.all()` by the ordered `6` categories from `active_book.categories()`. Intersect `active_book.store.earned` against active catalogue IDs for `earned_count`, `pct`, and per-category rollups (Formula F5).
    - Populate semantic keys (`name_key: "ui.achievements.cat." + cat_id`, `reason_entries: [{reason_key, params}]`, `progress_key`/`progress_params` on `ngu_can_hoa_than`) alongside clean English/Hán-Việt fallback text (`name`, `reasons`, `progress_text`) so M2 UI renders cleanly today and M3 localization can swap lookups mechanically with zero data-shape changes.
    - Populate `eligibility` directly from `Achievements.enabled_for()`, `Achievements.one_life_eligible()`, `s.cheated`, `s.playthrough_mode`, `s.death_reloaded`, and `s.tribulation_enabled`.
    - Peek `active_book.store.load_notice` directly (NEVER call `take_notice()` inside `GameQuery`).
    - Return `.duplicate(true)` so UI mutations cannot corrupt underlying store or catalogue dictionaries.
  - Update `static func codex_view(s: GameSession) -> Dictionary`:
    - Keep `codex_overview(s)` / `codex_book(s, bid)` strictly scoped to the `10` `Codex` books (preserving existing `codex_ui_test.gd` contracts if it inspects `codex_overview` directly), and in `codex_view(s)` append the synthetic 11th `"achievements"` descriptor to `ov["books"]` and attach `ov["achievements"] = achievements_view(s)`. Verify whether any existing tests assert `codex_view(s).books.size() == 10` and update/align cleanly.
- Add pure-peek assertions to `tests/unit/session/session_reads_test.gd` (or dedicated `tests/unit/meta/achievements_query_test.gd`) covering `s.to_dict()` & `rng.state` invariance, orphan-ID clamping, start-menu `s == null`, and `KarmicRules` zero-Karma isolation.

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 001–003: Catalogue JSON, `AchievementStore`, `Achievements` rule evaluation, `GameSession` wiring, and milestone hooks.
- Story 005: `CodexWindow` UI rendering of the synthetic 11th tab, HUD Toast stack, startup quarantine banner, and run-and-observe screenshots.
- M3 (`m3-localization`): Routing `name_key`/`reason_key`/`meta_achievements` through `Loc.t()` and `assets/data/l10n/` overlays.

---

## Files

*The code and test files this story creates or changes. `/create-stories` lists the planned ones; `/dev-story` replaces the list with the files it changed; `/story-done` checks scope against it.*

- `src/gameplay/session/game_query.gd`
- `tests/unit/meta/achievements_query_test.gd` (new)
- `tests/unit/session/session_reads_test.gd`
- `production/epics/m2-achievements/story-004-game-query-achievements-and-synthetic-codex-book.md`

*(Verified `tests/unit/codex/codex_ui_test.gd` passes 8/8 unchanged; 11th-tab UI rendering updates belong to Story 005.)*

---

## QA Test Cases

*Written by qa-lead at story creation. The developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: `GameQuery.achievements_view()` pure-peek invariance, deep copy, and `s == null` start-menu inspection
  - Given: Active `GameSession` with `AchievementStore` having `load_notice = "sample notice"` and `3` earned badges, plus a standalone `Achievements` instance with `s == null`
  - When: Capturing `before_dict = s.to_dict()` and `before_rng = s.rng.state`, calling `v = GameQuery.achievements_view(s)`, mutating `v.categories[0].entries[0].name = "MUTATED"` and `v.hoa_than_root_tiers.append(99)`, calling `achievements_view(s)` again, and calling `achievements_view(null, book)`
  - Then: `s.to_dict()` and `s.rng.state` are identical before/after, `store.load_notice` is still `"sample notice"` (not drained), the second call is unaffected by mutations to `v`, `achievements_view(null, book)` returns valid `earned_count`/`categories`/`total == 40`, and call latency is `<= 10 ms`
  - Edge cases: `achievements_view(null, null)` returns an empty well-formed dictionary with `total == 0`, `pct == 0.0`, zero crash

- **AC-2**: Formula F5 orphan-ID clamping and category rollup invariants
  - Given: `AchievementStore` holding `3` valid catalogue IDs + `2` unknown legacy/modded IDs (`"mod_custom_1"`, `"mod_custom_2"`), plus `meta.hoa_than_root_tiers = [1, 3]`
  - When: Calling `GameQuery.achievements_view(s)` and then calling `store.save()` / reloading
  - Then: `total == 40`, `earned_count == 3`, `pct == 7.5`, category `total`s equal `[11, 11, 4, 6, 4, 4]` (sum `40`), category `earned_count`s sum to `3`, `ngu_can_hoa_than` exposes `2 / 5` tier progress (`hoa_than_root_tiers == [1, 3]`), and both unknown IDs remain intact in `store.earned`
  - Edge cases: Empty catalogue (`total == 0`) returns `pct == 0.0` (no divide-by-zero); `40` valid + `2` unknown returns `earned_count == 40` and `pct == 100.0` (never `105.0`)

- **AC-3**: Synthetic 11th book in `GameQuery.codex_view(s)` and zero-Karma `CodexStore` isolation
  - Given: Continue-mode Fated session that earns `5` achievements and `0` Codex knowledge entries before dying
  - When: Calling `cv = GameQuery.codex_view(s)` and computing `KarmicRules.karma_earned(...)`
  - Then: `cv.books` ends with `{"id": "achievements", "counts_for_karma": false, "has_known_tier": false, "earned": 5, "total": 40}` (`books.size() == 11`), `cv.achievements.earned_count == 5`, `CodexStore` and `meta_codex.json` contain `0` `"achievements"` entries, `s.k_new_this_life == 0`, and achievements add `0` Karma
  - Edge cases: Switching to `"achievements"` never alters `CodexStore.total_entries()` or `lives_count`

---

## Test Evidence

**Story Type**: Logic
**Required evidence**:
- Logic: `tests/unit/meta/achievements_query_test.gd` and `tests/unit/session/session_reads_test.gd` — must exist and pass via headless GdUnit4

**Status**: [x] Verified passing on 2026-12-01 (Godot 4.7.1 headless GdUnit4; `0` errors, `0` failures, `0` orphans, exit code `0`):
- `tests/unit/meta/achievements_query_test.gd`: **4/4 PASSED** (exit `0`, `0` orphans; measured `GameQuery.achievements_view()` latency: **`0.379 ms`**, well under `<= 10 ms` guardrail)
- `tests/unit/session/session_reads_test.gd`: **23/23 PASSED** (exit `0`, `0` orphans; includes `GameQuery.achievements_view` pure-peek & deep-copy invariance)
- `tests/unit/codex/codex_ui_test.gd`: **8/8 PASSED** (exit `0`, `0` orphans)
- `tests/integration/meta/achievements_session_integration_test.gd`: **6/6 PASSED** (exit `0`, `0` orphans)
- `tests/integration/ui/ui_frontend_rule_test.gd`: **2/2 PASSED** (exit `0`, `0` orphans)

---

## Dependencies

- Depends on: `production/epics/m2-achievements/story-002-eligibility-gates-evaluators-and-heir-anti-exploit.md`, `production/epics/m2-achievements/story-003-session-wiring-milestones-and-terminal-parity.md`
- Unlocks: `production/epics/m2-achievements/story-005-codex-achievements-tab-hud-toasts-and-quarantine-banner.md`
