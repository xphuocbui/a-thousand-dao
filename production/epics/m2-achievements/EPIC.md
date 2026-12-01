# Epic: Achievements (Thành Tựu)

> **Milestone**: M2 (Progression, NPC Builds, Achievements & Guidance)
> **Layer**: Foundation *(profile store `AchievementStore` in Foundation + synthetic 11th *Thiên Thư* tab & HUD toast UI in Presentation)*
> **GDD**: `design/gdd/achievements.md` (`#32`, Approved 2026-11-29)
> **UX Spec**: `design/ux/codex-achievements-book.md` *(to be authored & approved via `/ux-design` + `/ux-review` in M2)*
> **Architecture Module**: Profile Persistence & Meta UI (`src/gameplay/meta/achievement_store.gd`, `achievements.gd`, `src/gameplay/session/game_session.gd`, `game_query.gd`, `src/ui/windows/codex_window.gd`, `src/ui/hud/`)
> **Control Manifest**: `docs/architecture/control-manifest.md` (`Manifest Version: 2026-12-01`)
> **Status**: Ready
> **Stories**: 5 stories (0 Done, 5 Ready, 0 Blocked)

## Overview

Delivers **Phases B1–B3** of *Achievements (`#32`)*, closing all `9` surfaced baseline defects (`AC-B01..AC-B09`) and expanding the Terminal-only `18`-badge stub into the full profile-wide, **strictly badge-only** `40`-badge / `6`-category milestone system persisted outside save slots at `user://achievements.json`. **Phase B1** wires `AchievementStore` + `Achievements` into `GameSession` and `MapScreen` (honoring `--achievements-file` and unified `MapScreen._is_test_run()` isolation across `--demo`, `--shot-and-quit`, `--windowed-run`, and `--commands`), upgrades `AchievementStore` to the `ADR-0011` crash-safe `<dst>.swap` write protocol + `<dst>.corrupt.<ts>.bak` quarantine + `take_notice()`, enforces OS-entropy `playthrough_id` (`playthrough_id == ""` denied One Life prestige), `tribulation_enabled`, CLI `--set` cheat flagging, pre-validated `debug`/`buildgen` cheat checks (`AC-DBG-T06`), and unknown `realm_index == -1 -> false` guards, and persists durable character milestones (`breakthrough_ages`, `hoa_than_root_tier`, `ever_joined_sect`, `player_milestones`) immune to S11 pruning and age burn.

**Phase B2** expands `assets/data/meta_achievements.json` to the curated `40`-badge, `6`-category roster (preserving all `18` existing IDs verbatim, zero mechanical stats/items/Karma per Pillar 3 & Ruling A2), implements Continue-heir anti-exploit flat `heir_baselines`, cross-life `meta.hoa_than_root_tiers`, and sibling milestone hooks across `#16` Artifact Refining, `#18` Talismans (*Phù Bảo*), `#19` Spirit Beasts & Spirit Insects, `#20` Market Auctions, `#10` Đạo Đồ, `#13` Sets, `#21` Cross-Realm Combat, `#22` Tribulation, `#26` Sects, `#31` Legendary Quests, `#44` Power Rankings, and `#47` Cave Abode. **Phase B3** adds the synthetic 11th *Achievements (Thành Tựu)* tab inside `CodexWindow` (hotkey `X`, injected via `GameQuery.codex_view()` with `counts_for_karma: false` without mutating `meta_codex.json` or `CodexStore`), builds the bottom-centre HUD unlock toast stack (using semantic localization keys and covered dark-tile badge icons — zero literal `★` tofu) + Season Summary echo driven by `newly_earned_achievements` in `ADR-0006` return payloads, and wires the non-auto-dismissing startup quarantine banner draining `CodexStore.take_notice()` and `AchievementStore.take_notice()`.

### Explicit Non-Goals / Phase D Deferrals
- **Strictly zero mechanical rewards:** the `missing-pieces.md:151` Legacy meta-power proposal is permanently rejected (Pillar 3, `#12` Rule 11).
- **Full `.po` / Tier-2 `meta_achievements` locale overlay translation** belongs to **M3** (`m3-localization`; M2 establishes clean semantic keys and covered icon assets so M3 drops overlays cleanly with zero refactor).
- **Unlock toast SFX cues** belong to **M3** (`m3-audio-integration`).

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|------------------|-------------|
| `ADR-0002: Random Streams` | OS-entropy `playthrough_id` (`Crypto.new().generate_random_bytes(8)`) consumes `0` draws from `session.rng`, preserving strict seed determinism. | LOW |
| `ADR-0005: Tooltip Layer` | Synthetic 11th `CodexWindow` tab, badge condition tooltips, and `LIVE_POLITE` HUD unlock toasts use `TooltipLayer.set_tip()` and Godot 4.7.1 `AccessibilityServer.AccessibilityLiveMode`. | HIGH |
| `ADR-0006: GameSession Facade & Frontend Rule` | Emits `newly_earned_achievements` inside `GameSession` action/lifecycle return payloads (`result.events`); `CodexWindow` reads strictly via `GameQuery.codex_view()` / `GameQuery.achievements_view()`. | MEDIUM |
| `ADR-0010: String Externalization, Localization & TextNorm` | Uses semantic localization keys and covered dark-tile icon textures (banning literal `★` tofu and emoji) ready for M3 `Loc` and `meta_achievements` P0 overlay. | HIGH |
| `ADR-0011: Save Format & WorldDB Persistence` | Keeps `AchievementStore` (`user://achievements.json`) strictly outside save slots with `<dst>.swap` atomic writes, `<dst>.corrupt.<ts>.bak` quarantine + `take_notice()`, unified `_is_test_run()` isolation, and `SAVE_VERSION = 3` additive milestone persistence on `Character`/`GameSession`. | MEDIUM |
| `ADR-0012: Data-Driven Config & Worker Snapshot Contract` | Loads the `40`-badge `assets/data/meta_achievements.json` strictly through frozen `DataRegistry`/`GameData` with `schema_version >= 1`. | MEDIUM |
| `ADR-0014: World Scale, Tick Order & Simulation Budget` | Keeps durable `player_milestones` on `Character` immune to S11 `WorldDB.prune_events()` and evaluates achievements strictly on player actions/lifecycle with zero per-NPC world-tick cost. | MEDIUM |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| `TR-ach-001` | Achievements persist on the player profile outside any save (user://achievements.json) using crash-safe .swap writes, corrupt-file quarantine with startup notice, and unified test-run isolation | `ADR-0011` ✅ |
| `TR-codex-001` | The Codex lives on a player profile outside any save; only a counter of new entries lives in the save | `ADR-0011` ✅ |
| `TR-save-001` | A save/load round trip is deep-equal for every record kind under JSON-normalized numeric equivalence (including stringified 64-bit seeds and RNG state) | `ADR-0011`, `ADR-0002`, `ADR-0012` ✅ |
| `TR-save-004` | Crash-safe Windows backup-swap (.tmp to .swap to target) slot persistence with 64 MiB read cap, <= 25 MiB snapshot and <= 2.0 s p95 off-main-thread save/load, rolling autosave, slot deletion, and validated 4-key frontend block | `ADR-0011`, `ADR-0006` ✅ |
| `TR-session-001` | Frontends reach the world only through GameSession; reads are copies that never write; a frontend runs at most one action or job at a time, off the main thread | `ADR-0006` ✅ |
| `TR-ui-001` | 2D ink-wash UI in Vietnamese, Chinese and English, with accessibility | `ADR-0010`, `ADR-0005`, `ADR-0006` ✅ |
| `TR-ui-002` | One tooltip chain with delay, lock, close grace and depth 5; keyboard open, Tab wrap and Esc routing; accessibility timing settings | `ADR-0005` ✅ |
| `TR-config-001` | All runtime reads of assets/data/*.json pass through DataRegistry/GameData with fail-fast startup envelope validation (schema_version >= 1), recursive post-order freeze at session handoff, and pure-JSON atomic data.bin worker snapshots | `ADR-0012` ✅ |

## Owned Scenario Warnings

None directly owned in `W1–W10` *(honors M0 `W7` via durable `player_milestones` immune to S11 pruning)*.

## Stories

| # | Story | Type | Status | ADR |
|---|-------|------|--------|-----|
| 001 | [40-Badge Achievement Catalogue, Crash-Safe `AchievementStore` & Test-Run Isolation](story-001-achievement-catalogue-and-store-hardening.md) | Config/Data | Ready | ADR-0012, ADR-0011 |
| 002 | [Eligibility Gates, Pure Condition Evaluators, Heir Anti-Exploit & Cross-Life Root Mastery](story-002-eligibility-gates-evaluators-and-heir-anti-exploit.md) | Logic | Ready | ADR-0002, ADR-0011, ADR-0012 |
| 003 | [`GameSession` Wiring, Durable Milestones, Cross-System Hooks & Debug Terminal Parity](story-003-session-wiring-milestones-and-terminal-parity.md) | Integration | Ready | ADR-0006, ADR-0011, ADR-0014, ADR-0002 |
| 004 | [`GameQuery.achievements_view()` Facade & Synthetic 11th `Codex` Book Injection](story-004-game-query-achievements-and-synthetic-codex-book.md) | Logic | Ready | ADR-0006, ADR-0011, ADR-0002 |
| 005 | [`CodexWindow` Synthetic 11th Tab, HUD Unlock Toast Stack & Startup Quarantine Banner UI](story-005-codex-achievements-tab-hud-toasts-and-quarantine-banner.md) | UI | Ready | ADR-0005, ADR-0006, ADR-0010, ADR-0011 |

## Definition of Done

- Every story implemented, reviewed and closed with `/story-done`
- `design/ux/codex-achievements-book.md` authored and `APPROVED` under `/ux-review`
- All `AC-B01..AC-B09` fixes and acceptance criteria of `design/gdd/achievements.md` verified via passing GdUnit4 unit & integration tests (including fault-injected `<dst>.swap` write recovery, `.corrupt.<ts>.bak` quarantine + startup banner, Continue-heir anti-exploit baselines, `--set` cheat flagging, and all `40` badge evaluators)
- Synthetic 11th *Thiên Thư* tab (`CodexWindow`), bottom-centre HUD unlock toast (zero `★` tofu), and startup quarantine banner verified via run-and-observe (`--codex-fixture`) with retained screenshots in `production/qa/evidence/`
