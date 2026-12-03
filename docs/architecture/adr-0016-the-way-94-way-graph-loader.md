# ADR-0016: The Way (Đạo) 94-Way Graph Loader, Shared-Pool Persistence & Combat/UI Contract

## Status
Accepted (User-ratified 2026-12-02; originally authored 2026-12-02 under M3 execution directive, closing TR-dao-001) (`docs/architecture/architecture-review-2026-11-29.md:128–131, 243`).

## Date
2026-12-02

## Last Verified
2026-12-03 (grounded against Godot 4.7.1, `design/gdd/dao.md` R2 `/design-review` `APPROVED` 2026-12-03, `assets/data/dao.json` 93-Way packed pure-JSON wire format, `assets/data/combat_effects.json`, `src/gameplay/dao/dao_way.gd`, `src/gameplay/items/treasure_effects.gd`, `src/gameplay/combat/ranking/rating_service.gd`, and `src/ui/dao_do/dao_do_screen.gd`).

## Decision Makers
User-ratified 2026-12-02; Lead Architect (originally authored 2026-12-02 under M3 execution directive, closing `TR-dao-001`), grounded in user decisions recorded in `design/gdd/dao.md` (2026-11-05 through 2026-11-11, plus **Locked Ruling A1** 2026-11-29) and `ADR-0001`–`ADR-0015`.

## Summary
System `#39` The Way (*Đạo*) defines up to **94 broad Ways**, each a hand-authored planar cluster graph of `110–170` nodes (~150 default, ~14,100 nodes at full catalogue scale) sharing the single Đạo Đồ skill-point pool at a flat `2` points/node (`dao_node_cost = 2`, `dao_premium = 1.0`, Locked Ruling A1). To clear the mandatory pre-code gate for `m3-the-way-alpha` (`TR-dao-001`) without blocking Alpha on authoring all 94 Ways, this ADR defines the full **94-Way production schema** in `assets/data/dao.json` (`schema_version: 1`) — scoped to **12 flagship Ways** for Milestone 3 Alpha and extended purely via data additions in Phase D — alongside:
1. A flat-indexed, pure-JSON `DataRegistry`/`GameData` loader (`DaoWay` / `DaoWayCatalog`) meeting `< 15 ms` load and `<= 4 MB` RAM budgets at full 94-Way scale (`ADR-0012`);
2. Strict shared skill-point pool accounting with `#10` Đạo Đồ and Side-Trees (`unspent = points_total - open_dao_marks - side_tree_points_spent - way_points_spent`, no respec, `ADR-0004`);
3. Event-driven deterministic Way glimpses (`3` offered, pick `1`, max `4` Ways/life — one per realm from Foundation Establishment) using keyed RNG streams (`ADR-0002`);
4. Additive `SAVE_VERSION = 3` persistence on `Character` and `GameSession` with idempotent data-removal refund migration (`ADR-0011`, zero `SAVE_VERSION = 4` bump);
5. `StatSheet.build()` Phase 8 integration (`KIND_WAY`, `< 0.5 ms` with `O(1)` empty fast-exit, structured `Breakdown` attribution, `ADR-0013`), single C++17 combat engine integration via the shared `combat_effects.json` vocabulary (`ADR-0001`, `ADR-0015`, zero engine forks), `RatingService.build_sig(p)` parity (`ADR-0003`), and Core Formation+ NPC Way assignment (`Formulas D3`);
6. Activation of the reserved 3rd `D1` Tab bar tab (`The Way` / *Đạo*) in `DaoDoScreen` plus the Way Glimpse selection modal routed strictly through `GameSession`/`GameQuery` (`ADR-0006`) and `TooltipLayer` (`ADR-0005`).

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.7 (4.7.1 installed, `4.7.1.stable.official.a13da4feb`) |
| **Domain** | Core (`StatSheet` Phase 8, `FighterCompiler`), Feature (`DaoWay`, shared-pool accounting, Event Engine `dao_glimpse`, NPC assignment, `RatingService`), Presentation (`DaoDoScreen` 3rd `D1` tab, `WayGraphView`, Way Glimpse modal) |
| **Layer** | Spans Core, Feature, Application (`GameSession`), and Presentation (downward dependencies only) |
| **Knowledge Risk** | LOW for data loading, graph queries, `StatSheet`, persistence, and deterministic RNG (`FileAccess` via `DataRegistry`, `JSON`, `Dictionary`, `Array`, `PackedInt32Array`, `RandomNumberGenerator`, all empirically verified on 4.7.1 in Probes #1–#3); HIGH only where the Presentation UI touches Godot 4.7 AccessKit (`AccessibilityServer.LIVE_POLITE`, tri-state `int` `== 1` checks, `FEATURE_IME` guards, `CanvasItem` non-feathered lines — all empirically verified on 4.7.1 in Probe #4 and governed by `ADR-0005` / `ADR-0010`) |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`, `breaking-changes.md`, `deprecated-apis.md`, `current-best-practices.md`; `production/qa/evidence/tech-setup/godot-471-api-probes-2026-11-29.md` (Probes #1–#5); `ADR-0001`–`ADR-0015` |
| **Post-Cutoff APIs Used** | None beyond already-verified Godot 4.7.1 APIs: `AccessibilityServer.LIVE_POLITE`, `DisplayServer.has_feature(DisplayServer.FEATURE_IME)`, `DisplayServer.accessibility_should_reduce_animation() == 1`, recursive post-order `make_read_only()` (`ADR-0012`), `duplicate(true)` on pure JSON trees (`ADR-0006`), and existing `FightCore` GDExtension (`ADR-0015`, `godot-cpp 10.0.0-stable` `api_version=4.7`) |
| **Verification Required** | (1) `dao.json` load + recursive `freeze()` + `validate_json_value()` timing (`< 15 ms` full 94-Way extrapolated / `< 3 ms` 12-Way Alpha) and `<= 4 MB` RAM budget measured headless; (2) `StatSheet.build()` Phase 8 `< 0.5 ms` with `O(1)` empty fast-exit verified; (3) Way combat Effects & capstones pass `test_engine.py`, `parity_export.py --check --quick`, and GdUnit4 `tests/unit/combat` + `tests/unit/dao`; (4) `DaoDoScreen` `The Way` tab and Glimpse modal verified via run-and-observe windowed screenshots at `1280×720` and `1920×1080` (`<= 200 ms` re-open, `<= 16.7 ms` frame, `0` frontend-rule / built-in-tooltip violations). |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | `ADR-0001` (Combat Engine & single JSON Effect vocabulary), `ADR-0002` (Deterministic keyed RNG streams), `ADR-0003` (Fight-based Power Ratings & `build_sig`), `ADR-0004` (Frozen Đạo Đồ v5 map & shared point pool), `ADR-0005` (`TooltipLayer`, `EscRouter`, AccessKit), `ADR-0006` (`GameSession` facade, `BackgroundCall`, pure-peek `GameQuery`), `ADR-0010` (`Loc`-ready UI keys, `TextNorm.fold()`, IME/AccessKit), `ADR-0011` (`SAVE_VERSION = 3` additive persistence), `ADR-0012` (`DataRegistry`/`GameData` recursive `freeze()` & pure-JSON `data.bin`), `ADR-0013` (`StatSheet` 8-phase provider & `Breakdown`), `ADR-0014` (`WorldTicker` tick order & NPC scale), `ADR-0015` (Single C++17 `fight_core` engine & `NativeLibrary`/`compile_build_file()`) |
| **Enables** | Milestone 3 Epic `m3-the-way-alpha` (`story-001` through `story-004`), Phase D 94-Way content rollout (~82 remaining Ways as pure data additions), and Phase D balance harness validation (`design/gdd/dao.md` Open Questions 4 & 5) |
| **Blocks** | Implementation stories for `m3-the-way-alpha` (`TR-dao-001`) |
| **Ordering Note** | Mandatory pre-code gate for `m3-the-way-alpha`. Must be `Accepted` and reflected in `docs/architecture/control-manifest.md` before writing any `#39` code or data. Verified acyclic (`Tier 5` leaf depending on `ADR-0001`–`0006`, `0010`–`0015`; `0` cycles). |

## Context

### Problem Statement
`docs/architecture/architecture-review-2026-11-29.md` (`lines 128–131, 243`) flagged `TR-dao-001` (`94 Ways, each a graph of about 150 nodes`) as the single remaining uncovered gameplay technical requirement blocking Milestone 3 Epic `m3-the-way-alpha`. Without a governing ADR before code is written, five high-impact integration seams risk drifting across stories or creating rework during Phase D's expansion from 12 Alpha Ways to all 94 Ways:
1. **Data schema & memory scaling:** Naive nested object graphs or per-Way JSON files would either bloat `DataRegistry` (`94` extra top-level files + `data.bin` serialization overhead) or break `ADR-0012`'s flat scan and `<= 4 MB` RAM budget.
2. **Shared skill-point pool & Locked Ruling A1 (`2026-11-29`):** `#10` Đạo Đồ (`1 pt/node`), Side-Trees (`1 pt/rank`, `SideTree.shared_point_budget()`), and `#39` The Way (`dao_node_cost = 2`, `dao_premium = 1.0`) share one unspent counter (`Character.tree_points`). Any separate currency or unpriced stat inflation would break the ratified W/pt parity invariant (`1.2 W/pt` small, `8.0 W/pt` notable, `>= 1.86 W/pt` priced mean).
3. **Combat engine & Effect vocabulary drift:** With `ADR-0015` collapsing the repository to **one single C++17 combat engine** (`native/fight_core/src/` shared by Godot GDExtension and Python `c_api`), introducing bespoke GDScript Way combat hooks or a separate Way Effect runner would violate `ADR-0001`/`ADR-0015` and break `FighterCompiler`/`NativeLibrary`/`RatingService` parity.
4. **Save format stability (`ADR-0011`):** Adding Way unlocks, open nodes, realm glimpses, and pending offers must stay strictly additive under `SAVE_VERSION = 3` (no `SAVE_VERSION = 4` bump) and safely refund removed nodes/Ways on future catalogue updates (`AC-DAO-13`, `19`, `24`).
5. **UI & Localization boundary (`ADR-0005`, `ADR-0006`, `ADR-0010`):** `DaoDoScreen` already reserves a 3rd `D1` tab for `#39` The Way (`design/ux/dao-do-view.md:42–45`); activating it and adding the Way Glimpse selection modal must obey pure-peek `GameQuery`, `BackgroundCall`, `TooltipLayer`, `EscRouter`, and `Loc`-ready string keys without colliding with parallel `m3-localization` work.

### Constraints
- **Production schema from Day 1:** Alpha ships **12 flagship Ways** (`~1,500–1,800` nodes), but the schema, loader, linter, save format, combat compiler, and UI must support all **94 Ways (~14,100 nodes)** with zero code or save-schema changes in Phase D.
- **No runtime reads of `design/`:** `tools/design/dao_do_rework/regions/dao_*.py` stays design-time authoring tooling only; the game reads `assets/data/dao.json` strictly through `DataRegistry`/`GameData` (`ADR-0012`).
- **Locked Ruling A1 (2026-11-29):** `dao_node_cost = 2`, `dao_premium = 1.0` (`W_small = 2.4 W`, `W_notable = 16.0 W`, priced mean `>= 1.86 W/pt`).
- **No respec (single data-migration exception):** Bought Way nodes are permanent; refunds occur only when a future `dao.json` removes a previously bought node or Way (`AC-DAO-13`, `19`, `24`).
- **Deterministic headless simulation:** Zero `Node`, scene, autoload, or global RNG usage in `src/gameplay/dao/` (`TR-sim-001`, `ADR-0002`, `ADR-0006`).
- **Single C++17 combat engine:** Zero GDScript combat loops or C++ engine forks (`ADR-0015`).

### Requirements
- **`TR-dao-001`:** 94 Ways, each a graph of about 150 nodes (`110–170` nodes, planar, connected, 5 facets, 2–6 capstones at shortest-path depth `>= 10` nodes / `20` pts).
- **`TR-effects-001`:** Way Effects and capstones are validated JSON records in the shared `combat_effects.json` vocabulary.
- **`TR-modifiers-001`, `TR-stats-001`:** Every Way stat line enters `StatSheet.build()` with integer-grid quantization and structured `Breakdown` attribution; `StatSheet.build()` stays `< 0.5 ms`.
- **`TR-save-001`, `TR-save-002`:** Additive `SAVE_VERSION = 3` persistence with JSON-normalized deep-equal round-trips and idempotent migration refunds.
- **`TR-config-001`:** `assets/data/dao.json` passes `DataRegistry` envelope validation (`schema_version >= 1`), recursive post-order `freeze()`, and pure-JSON `data.bin` checks.
- **`TR-combat-001`, `TR-combat-002`, `TR-power-001`, `TR-power-002`, `TR-sim-001`, `TR-ui-002`, `TR-session-001`:** Full compliance with existing Accepted ADRs.

## Decision

### 1. Single Flat-Indexed `assets/data/dao.json` (`schema_version: 1`) & `DaoWay` Loader (`TR-dao-001`, `TR-config-001`)

All Ways ship in **one** top-level pure-JSON file, `assets/data/dao.json` (`schema_version: 1`), loaded automatically by `DataRegistry.load_dir("res://assets/data")` and accessed exclusively via `gd.file("dao")` (`ADR-0012`).

**Canonical `assets/data/dao.json` Schema:**
```json
{
  "schema_version": 1,
  "baseline": "m3-alpha-1",
  "constants": {
    "dao_node_cost": 2,
    "dao_premium": 1.0,
    "dao_node_count": 150,
    "dao_node_min": 110,
    "dao_node_max": 170,
    "dao_keystone_min": 2,
    "dao_keystone_max": 6,
    "dao_capstone_depth": 10,
    "dao_node_tol": 0.2,
    "dao_rate_cap_pct": 10.0,
    "dao_req_purity_min": 30,
    "dao_shared_minor_max": 4,
    "dao_art_share_max": 0.2,
    "dao_two_art_max": 2,
    "dao_glimpses_per_realm": 1,
    "dao_glimpse_realm_min": 1,
    "dao_offer_size": 3,
    "dao_open_min": 6,
    "npc_dao_chance": 0.5,
    "npc_dao_share": 0.25
  },
  "ways": [
    {
      "id": "kiem",
      "name": "Kiếm Đạo",
      "title": "Kiếm Tâm Thông Minh",
      "gloss": "The Sword — a Sword Heart, Clear and Bright",
      "summary": "Precision blades, flying swords, cold steel, and unmoving sword intent.",
      "category": "arms",
      "accent": "#C8D6E5",
      "req": {},
      "theme_stats": ["attack_pct", "crit_chance_pct", "crit_damage_pct", "pierce_pct", "accuracy_pct", "art_speed_pct", "art_cost_pct", "artifact_attack_pct", "block_rating", "body_shield_pct", "khi_huyet_pct", "than_thuc_pct", "soul_res_pct", "tam_ma_resist_pct"],
      "facets": [
        {"id": "heart", "name": "Kiếm Tâm", "gloss": "Sword Heart", "angle_deg": -62.0},
        {"id": "cold", "name": "Hàn Phong", "gloss": "Cold Edge", "angle_deg": -31.0},
        {"id": "intent", "name": "Kiếm Ý", "gloss": "Sword Intent", "angle_deg": 0.0},
        {"id": "flying", "name": "Phi Kiếm", "gloss": "Flying Swords", "angle_deg": 31.0},
        {"id": "body", "name": "Kiếm Thể", "gloss": "Edge Body", "angle_deg": 62.0}
      ],
      "start_id": 0,
      "nodes": [
        {"id": 0, "x": 0.0, "y": 0.0, "kind": "start", "facet": "root", "name": "Kiến Kiếm (Glimpse of the Sword)", "mods": []},
        {"id": 1, "x": 0.0, "y": 2.4, "kind": "road", "facet": "intent", "name": "Kiếm Lộ", "mods": [{"stat": "attack_pct", "value": 2.4, "w": 2.4, "scope": ["sword"]}]},
        {"id": 140, "x": 0.0, "y": 15.2, "kind": "capstone", "facet": "intent", "name": "Nhất Kiếm (One Sword)", "mods": [], "effect": "One Sword", "effect_tier": "keystone", "closes": "You may slot only one sword art.", "rivals": ["kiem:141"]}
      ],
      "edges": [[0, 1], [1, 2]]
    }
  ]
}
```

**Schema & Loader Rules:**
- **Stable ID ordering:** `ways` is stored in canonical ascending `id` string order (never display-table numbers), ensuring Fisher–Yates offers (`Formulas D2`) are invariant to catalogue renumbering (`dao.md` review D-16).
- **Dense per-Way node IDs (`0..N-1`):** Each Way's `nodes` array uses dense integer IDs starting at `start_id = 0` (`id == array_index` for new/exported Ways, with fallback map indexing if a future Phase D edit deprecates an ID; IDs are append-only once shipped). `edges` is a compact `Array` of `[u, v]` integer pairs.
- **Pure-JSON & recursive `freeze()` compatibility (`ADR-0012`):** Contains strictly `Dictionary`, `Array`, `String`, `int`/`float`, and `bool` — zero `TYPE_OBJECT` values — so `DataRegistry.validate_json_value()`, post-order recursive `freeze()`, and atomic `data.bin` worker snapshots succeed unchanged.
- **Lazy, read-only index cache (`src/gameplay/dao/dao_way.gd`, `class_name DaoWay extends RefCounted`):** Builds a thread-safe weak cache keyed by `gd.get_instance_id()` + `is_same(cached_src, gd.file("dao"))` (matching `StatSheet._units_map_for` and `FighterCompiler._combat_keys_for`), storing `way_by_id: Dictionary`, per-Way `node_by_id: Dictionary`, and per-Way `adj: Dictionary` (`int -> PackedInt32Array`). Never mutates frozen `GameData` containers.
- **Scoped Alpha 12 Flagship Ways (`m3-the-way-alpha`):** Ships **12 flagship Ways** (`110–170` nodes each, ~1,500–1,800 nodes total) satisfying `dao_open_min >= 6` (`AC-DAO-21`):
  1. `kiem` — **Kiếm Đạo** · *Kiếm Tâm Thông Minh* (Sword pilot, 158 nodes, **open #1**)
  2. `kim` — **Kim Đạo** · *Bách Luyện* (Metal, `req: kim >= 30`)
  3. `moc` — **Mộc Đạo** · *Khô Vinh* (Wood, `req: moc >= 30`)
  4. `thuy` — **Thủy Đạo** · *Nhược Thủy* (Water, `req: thuy >= 30`)
  5. `hoa` — **Hỏa Đạo** · *Phần Thiên* (Fire, `req: hoa >= 30`, includes Đan Hỏa alchemy facet)
  6. `tho` — **Thổ Đạo** · *Bất Động Sơn* (Earth, `req: tho >= 30`)
  7. `loi` — **Lôi Đạo** · *Cửu Thiên Lôi* (Thunder variant, `req: loi >= 30`)
  8. `am_duong` — **Âm Dương Đạo** · *Lưỡng Nghi* (Yin & Yang, **open #2**)
  9. `thoi` — **Thời Đạo** · *Quang Âm* (Time — herb ageing, lifespan & haste utility, **open #3**)
  10. `can_khon` — **Càn Khôn Đạo** · *Tụ Lý Càn Khôn* (Space — evade, Force & travel utility, **open #4**)
  11. `hon` — **Hồn Đạo** · *Nguyên Thần* (Soul — thần thức, soul wards & spirit servants, **open #5**)
  12. `nghich` — **Nghịch Đạo** · *Nghịch Thiên Cải Mệnh* (Defying Heaven — rule-changer & risky-breakthrough capstone archetype, **open #6**)
- **Automated Linter (`tools/design/dao/lint_dao.py` + GdUnit4 parity check):** Validates every `AC-DAO-01`, `21`, `22`, `23`, `26`, `27`, `28` invariant on `assets/data/dao.json`: `110 <= N <= 170`, connectivity & reachability from `start_id`, zero edge crossings, `min_spacing >= 0.6`, capstone BFS depth `>= dao_capstone_depth` (`10` nodes = `20` pts), `2 <= capstones <= 6`, Locked Ruling A1 per-node W bands (`1.92–2.88 W` small/road, `12.8–19.2 W` stat notable, priced mean `>= 1.86 W/pt`), facet slot table (`<= 1` major, `<= 2` minor per facet; `<= 4` shared minor/Way; `<= 20%` Ways with an art; `<= 2` Ways with 2 arts), symmetric rival declarations (intra- and cross-Way), `cultivation_speed_pct <= 10%` per Way, `theme_stats` adherence, `dao_open_min >= 6`, and cross-file validation against `assets/data/combat_effects.json` and `assets/data/combat_library.json`.

### 2. Shared Skill-Point Pool Contract & Locked Ruling A1 (`ADR-0004`)

- **One shared pool:** `Character.tree_points` remains the single unspent point balance for `#10` Đạo Đồ (`1 pt/mark`), Side-Trees (`1 pt/rank`), and `#39` The Way (`dao_node_cost = 2 pts/node`):
  $$\text{unspent} = \text{points\_total} - \text{open\_dao\_marks} - \text{side\_tree\_points\_spent} - \text{way\_points\_spent}$$
- **Unified budget helper:** `SideTree.shared_point_budget(c, tree, gd)` replaces the placeholder `var way_spent: int = 0` (`src/gameplay/dao_do/side_tree.gd:152`) with `DaoWay.points_spent_total(c, gd)` (counting non-start open Way nodes × `dao_node_cost`), so `D1 Points`, `GameQuery.dao_do()`, `GameQuery.side_trees()`, and `GameQuery.dao_ways()` always report identical figures (`AC-DAO-08`).
- **Atomic allocation (`DaoWay.apply_allocations(c, gd, db, way_id, node_ids)`):** Validates all-or-nothing against:
  1. Way is in `c.ways_unlocked` (`AC-DAO-07`);
  2. Each `node_id` exists, is not already open, and shares an edge with an already-open or earlier-in-batch node (`start_id` is open from the glimpse);
  3. Total cost `node_ids.size() * dao_node_cost <= c.tree_points` (on shortfall, refuses cleanly naming the exact shortfall);
  4. Capstone rival exclusion: refuses if any node in `node.rivals` (either `"<way_id>:<node_id>"` or matching held Effect name across any Way) is already open or earlier in the same batch (`AC-DAO-07`, `AC-DAO-28`);
  5. Shared `minor` deduplication: if a node holds a `shared_minor` Effect already held via another glimpsed Way and carries no stat line, refuses and names the source Way (`dao.md` Rule 3, `AC-DAO-23`); if it also carries stat lines, marks the duplicate Effect suppressed while permitting path traversal.
- **Derived Way state & WorldDB events (`AC-DAO-14`):** `DaoWay.way_state(c, gd, way_id)` derives `"unknown"` / `"glimpsed"` / `"keystoned"` / `"mastered"` from `c.ways_unlocked` and `c.way_nodes_open` (never stored). Buying any capstone node writes **exactly one** WorldDB event per capstone purchased (even when it transitions directly from `Glimpsed` to `Mastered`); completing the last non-capstone node writes none.
- **No respec:** Bought nodes are never refunded by player action (`AC-DAO-07`).

### 3. Event-Driven Way Glimpse & Deterministic Selection (`ADR-0002`, `ADR-0006`)

- **Eligibility (`dao.md` Rule 5, Formulas D2, `AC-DAO-06`):** `DaoWay.eligible_ways(c, gd)` returns Ways not in `c.ways_unlocked` whose `req` holds (`elements`: `c.linh_can.purity(el) >= max(dao_req_purity_min, req_min)`; `variants`: `c.linh_can.variants.has(v)` or variant purity `>= dao_req_purity_min`; `min_base_elements`: base element count with purity `>= dao_req_purity_min`; `tech_kinds`: slotted or known technique matches). Requirements are checked **once at the glimpse**, never re-checked after unlock (`AC-DAO-06`, `AC-DAO-24`).
- **Per-realm allowance (`AC-DAO-05`):** A glimpse is allowed iff `c.realm_index >= dao_glimpse_realm_min` (`1`) and `not c.way_glimpses_used.has(str(c.realm_index))`. Unused allowances do not carry forward across realms. On the 5-realm ladder (`0..4`), a character gains at most `4` glimpses (Foundation Establishment, Core Formation, Nascent Soul, Deity Transformation).
- **Deterministic Fisher–Yates offer (`ADR-0002` Decision 4, `AC-DAO-04`):** Seed a local `RandomNumberGenerator` with:
  ```gdscript
  var offer_rng := RandomNumberGenerator.new()
  offer_rng.seed = RngUtils.stable_hash("dao_offer:%s:%s:%d" % [game_seed_str, c.id, c.realm_index])
  ```
  Over `E = DaoWay.eligible_ways(c, gd)` (already in canonical sorted `dao.json` `id` order), compute `k = mini(offer_size, E.size())` and perform exact `k` draws (`j = i + offer_rng.randi_range(0, E.size() - 1 - i)`, swap `E[i]` and `E[j]`, return `E.slice(0, k)`). Consumes **0** draws from `session.rng`, never uses `stable_hash % N`, and is bit-identical across runs.
- **Event Engine & `GameSession` blocker contract:**
  - `EventValidator` recognizes effect type `"dao_glimpse"` (player-only — skipped in `resolve_npc` via `player_only_effects`) and refuses/strips it when `c.realm_index < dao_glimpse_realm_min` or `c.way_glimpses_used.has(str(c.realm_index))`.
  - When `EventResolver` resolves `"dao_glimpse"`: if `E.is_empty()`, skip cleanly without consuming the realm's allowance (`AC-DAO-17`); otherwise populate `session.pending_way_glimpse = {"realm": c.realm_index, "offer": offer_ids, "source_event": event_id}` and emit a structured event entry in `result.events`.
  - `GameSession.pending_blocker()` checks `life_over -> perk_pick -> way_glimpse -> event -> mercy -> none` (and `_guard()` blocks normal turn actions while `not pending_way_glimpse.is_empty()`).
  - `GameSession.way_pick_glimpse(way_id: String)` (`## Action.`):
    - `way_id == ""` (Decline): marks `c.way_glimpses_used[str(realm)] = true`, clears `pending_way_glimpse`, leaves all offered Ways in `E` (`AC-DAO-17`).
    - `way_id` in `pending_way_glimpse.offer`: appends `way_id` to `c.ways_unlocked`, initializes `c.way_nodes_open[way_id] = [start_id]` (free start node), marks `c.way_glimpses_used[str(realm)] = true`, clears `pending_way_glimpse`, writes one WorldDB event (`AC-DAO-14`), syncs player, bumps `state_revision`, and returns `{ok, way_id, lines, events}`.

### 4. Additive `SAVE_VERSION = 3` Persistence & Migration Refunds (`ADR-0011`, `TR-save-001`, `TR-save-002`)

**No `SAVE_VERSION = 4` bump.** All fields are strictly additive with clean empty defaults for pre-M3 `SAVE_VERSION = 3` saves:
- **`Character` fields (`src/gameplay/character/character.gd`):**
  - `ways_unlocked: Array = []` — `Array` of `String` Way IDs in unlock order (player: `0..4`; NPCs at Core Formation+: `0..1`).
  - `way_nodes_open: Dictionary = {}` — `way_id: String -> Array` of `int` opened node IDs (`start_id = 0` included; cast explicitly back to `int` in `Character.from_dict()` for JSON-normalized round-trip equality per `TR-save-001`).
  - `way_glimpses_used: Dictionary = {}` — `str(realm_index): String -> true` (string keys for JSON round-trip fidelity).
- **`GameSession` field (`src/gameplay/session/game_session.gd`):**
  - `pending_way_glimpse: Dictionary = {}` — serialized in `GameSession.to_dict()` and pre-mutation validated in `GameSession.load_dict()` (must be `Dictionary`; if non-empty, playthrough must be active, `"offer"` must be non-empty `Array` of valid `dao.json` Way IDs, `"realm"` must be exact JSON int via `DataRegistry.is_json_int()`).
- **Idempotent load-time reconciliation (`DaoWay.reconcile_character(c, gd)`):** Called on load (and before reads/applies if needed) after `WorldDB.from_dict()`:
  - If a `way_id` in `c.ways_unlocked` no longer exists in `dao.json`, refund `bought_non_start_count * dao_node_cost` into `c.tree_points` and remove the deleted Way from `ways_unlocked` and `way_nodes_open` (`AC-DAO-24`).
  - If any `node_id` in `c.way_nodes_open[way_id]` no longer exists in that Way's `nodes` (excluding `start_id`), refund `dao_node_cost` per removed node into `c.tree_points` and remove only the missing IDs — all surviving bought nodes stay open (`AC-DAO-13`, `AC-DAO-19`).
  - If new nodes were added to a previously Mastered Way, nothing is refunded or revoked; derived state reads `"keystoned"` and no second capstone WorldDB event is emitted (`AC-DAO-24`).

### 5. `StatSheet` Phase 8, Single C++17 Combat Engine, `RatingService` & NPC Assignment (`ADR-0001`, `ADR-0003`, `ADR-0013`, `ADR-0015`)

- **`StatSheet` Phase 8 (`src/gameplay/character/stat_sheet.gd`, `ADR-0013`):**
  - Add `const KIND_WAY := "way"`. Because `KIND_WAY != KIND_TREE`, any Way stat line on `breakthrough_chance` automatically routes into `other_breakthrough()` under the `10 pp` `q_extras_ceiling_pp` ceiling without inflating Đạo Đồ's `tree_breakthrough_k` curve (`dao.md` Rule 4, `AC-DAO-09`, `AC-DAO-18`).
  - Add `DaoWay.add_mods_to_sheet(c, gd, sheet)` (and `add_mods_numeric` / combat fast-path variant) inside `StatSheet.build()`, `build_numeric()`, and `_build_combat_pre_item_into()` with an **`O(1)` fast-exit** (`if c.way_nodes_open.is_empty(): return`) so the 99% of NPCs without per-node Way graphs pay **0 allocations and ~0 ns**.
  - Structured `Breakdown` attribution: `"The Way: %s — %s" % [way_name, node_name]`. Scoped lines route cleanly into `_scoped` (`scoped_lines()`). Static `"lines"` of held Way Effects in `combat_effects.json` enter identically to Đạo Đồ tree Effects.
  - Curved stats (`herb_growth_pct`, `alchemy_success`, `lifespan`) pass through Character Stats' existing character-wide diminishing-return curves (`AC-DAO-09`).
- **Single C++17 Combat Engine Integration (`ADR-0001`, `ADR-0015`):**
  - **Shared JSON Effect vocabulary (`assets/data/combat_effects.json`):** Every Way combat Effect (`minor`, `major`, `keystone`, `enabler`) is registered as a validated entry in `assets/data/combat_effects.json` (and `hosts` includes `"dao"` / `host_dao` lists hosting Way IDs). Out-of-fight Way Effects (e.g., herb ageing, travel, breakthrough-odds modifiers) declare `"not_run": true` in `combat_effects.json` (or live in dedicated non-combat rule hooks) exactly like Đạo Đồ's out-of-fight Effects.
  - **`FighterCompiler` & `BuildFileCompiler` / `NativeLibrary` (`build_compiler.hpp`):** `FighterCompiler.character_build_file()` collects held Way combat Effect names via `DaoWay.held_effects(c, gd)` (skipping suppressed duplicate shared minors) and appends them in deterministic sorted order into `d["tree_effects"]` alongside Đạo Đồ's `tree.held_effects(c)` (setting `d["tree_lines_on_sheet"] = true`), plus appends any owned rare Way arts (`node.art`) to the character's available art list without forcing a slot past the realm art-slot limit (`dao.md` Edge Cases).
  - **Zero C++ engine forks:** Because `build_file_compiler.gd`, `native/fight_core/src/build_compiler.hpp`, and `tools/design/combat_sim/fight.py` already consume `d["tree_effects"]` + `combat_effects.json` through the single C++17 engine (`native/fight_core/src/`), **zero new build-file keys and zero engine forks** are required for standard Way Effects. If any flagship Way capstone requires a clean generic combat op not yet in `native/fight_core/src/`, it lands **once** in `native/fight_core/src/` + `pack_common.hpp`/`native_pack.gd`/`_native_pack.py` + `tests/parity/expected/*.json` with both `build.sh` and `build_py.sh` rebuilt (`ADR-0015`).
- **`RatingService.build_sig(person)` parity (`ADR-0003`):** Append normalized `ways_unlocked` and `way_nodes_open` (plus NPC `way_power_mult` / `ways_unlocked` when present) to `RatingService.build_sig(person)` so every Way unlock or node purchase invalidates the cached rating cleanly, and `GameSession.way_apply()` triggers `_sync_and_rate()` synchronously just like `tree_apply()` and `side_tree_apply()`.
- **Core Formation+ NPC Way Assignment (`dao.md` Rule 11, Formulas D3, `AC-DAO-11`, `12`, `16`, `25`):**
  - When an NPC is generated at `realm_index >= 2` (Core Formation+) in `BuildGenerator` or advances into a new realm `>= 2` in `WorldTicker` while `ways_unlocked.is_empty()`:
    - Seed a deterministic local RNG with `RngUtils.stable_hash("npc_dao:%s:%s:%d" % [game_seed_str, npc_id, realm_index])` (or passed deterministic `rng` when `game_seed` is absent in unit tests; zero global RNG).
    - Roll once via `RngUtils.chance(r, npc_dao_chance)` (`0.5`). On success, select uniformly from `DaoWay.eligible_ways(c, gd)` in stable `dao.json` ID order. If `E` is empty, treat as failed so the NPC may roll again next realm (`AC-DAO-12`).
    - On assignment: set `c.ways_unlocked = [way_id]` (at most 1 Way; never rolls again in later realms), write **one** WorldDB fact (`AC-DAO-25`).
  - **Allocation & `power_mult` (`AC-DAO-11`, `AC-DAO-16`):** For an NPC with a Way (`not c.ways_unlocked.is_empty()` and `not c.is_player`):
    - Compute `P_npc = mini(C_dao, int(floorf(npc_dao_share * float(points_total))))` and `map_points = points_total - P_npc`.
    - Pass `map_points` (not `points_total`) to `BuildGenerator.allocate()` / `DaoDoAllocator`.
    - Apply `power_mult = (float(map_points) + dao_premium * float(P_npc)) / float(map_points)` (`1.330–1.333` at `dao_premium = 1.0`, `npc_dao_share = 0.25`; `1.000` when no Way) to the NPC's compiled combat power scaling (`stage_mult` / `FighterCompiler` NPC Way multiplier, matching how `power_mult` scales combat output without constructing a 150-node graph per NPC).

### 6. Presentation: `DaoDoScreen` 3rd `D1` Tab, Way Glimpse Modal & Guidance (`ADR-0005`, `ADR-0006`, `ADR-0010`)

- **Activate 3rd `D1` Tab (`src/ui/dao_do/dao_do_screen.gd`, `design/ux/dao-do-view.md:42–45`):**
  - Add `const TAB_THE_WAY := "the_way"` alongside `TAB_DAO_DO` and `TAB_SIDE_TREES` in `DaoDoScreen`'s `D1` `Tab bar` (always visible from Foundation Establishment or whenever the player holds at least 1 Way; cleanly shows empty-state hint before the first glimpse).
  - Share the unified `D1` Points counter badge (`Points: <unspent> unspent · <open> Đạo Đồ · <side> Side · <way> Way`) and `TooltipLayer` tooltip (`ADR-0005`, zero built-in `tooltip_text`).
  - Extend `has_uncommitted()`, `reset_plan()`, `reset_all_plans()`, and `EscRouter` **Keep / Discard / Cancel** prompts to cover pending Way plans identically to Đạo Đồ and Side-Trees.
- **`WayGraphView` (`src/ui/dao_do/way_graph_view.gd`):**
  - Left/top Way switcher listing only glimpsed Ways with derived state badges (`Glimpsed` / `Keystoned` / `Mastered`) and points spent.
  - Interactive zoomable/pannable 2D graph canvas rendering the selected Way's `110–170` authored nodes, planar edges (widened for Godot 4.7 non-feathered `CanvasItem` lines), facet sector labels, buyable frontier highlights, shortest-route multi-node planning (`2 pts/node`), rival-capstone & duplicate-shared-minor lock indicators, and `Confirm in place` `Apply plan` emitting `action_requested("way_apply", [way_id, node_ids])` via `BackgroundCall`.
  - Floating mouse-transparent `D3` Node card (`AccessibilityServer.LIVE_POLITE`, `>= 4.5:1` contrast) plus `TooltipLayer` capstone/rival/marginal-gain breakdowns (`ADR-0005`).
- **Way Glimpse Selection Modal (`src/ui/dao_do/way_glimpse_modal.gd`):**
  - Displayed automatically when `GameSession.pending_blocker().kind == "way_glimpse"`. Renders up to `dao_offer_size` (`3`) Way cards (Hán-Việt name, poetic *hiệu*, English gloss, requirement met, 5 facets preview, capstone tease, `TooltipLayer` detail tips) plus a `Confirm in place` `Choose` button and explicit `Decline (uses this realm's glimpse)` button, committing off-thread via `GameSession.way_pick_glimpse(way_id)` (`ADR-0006`).
- **Pure-Peek Boundary & Guidance (`ADR-0006`):**
  - Add `GameQuery.dao_ways(s: GameSession) -> Dictionary` returning deep-copied (`duplicate(true)`) pure-JSON snapshots of glimpsed Ways, shared point budget, node buyability/shortfalls, rival/shared-minor lock reasons, marginal gains on curved stats, and `pending_way_glimpse` (leaving `s.to_dict()` and `s.rng.state` bitwise identical).
  - Add `#39` hooks to `Advisor` (`src/gameplay/session/advisor.gd`): `dao_glimpse_unused` heads-up from Foundation Establishment while the realm's glimpse is unused (showing unspent points and noting `110–170` nodes / `20` pts to first capstone; disappears once used, `AC-DAO-15`), pre-buy marginal-gain preview on curved stats, and duplicate shared-minor dead-end marker (`design/gdd/dao.md:787–794`).
- **Localization-Ready Strings (`ADR-0010`):** Keep all UI labels structured with clean `Loc`-ready message keys and English/Hán-Việt fallback text so `m3-localization` can wire `.po` + Tier-2 `assets/data/l10n/<locale>/dao.json` overlays with zero refactoring (and zero file collisions with `m3-localization`).

### Architecture Diagram

```text
assets/data/dao.json (schema_version: 1, 12 Alpha -> 94 Phase D Ways, pure JSON)
assets/data/combat_effects.json (shared Way + Đạo Đồ Effect vocabulary)
        │
        ▼ (DataRegistry.load_dir -> validate_json_value -> post-order freeze() -> data.bin)
GameData (frozen) ──► DaoWay (src/gameplay/dao/dao_way.gd, weak-cached O(1) graph index)
        │
        ├──► EventValidator / EventResolver ("dao_glimpse")
        │       └── keyed RNG ("dao_offer:<seed>:<cid>:<realm>") ──► GameSession.pending_way_glimpse
        │                                                                └── way_pick_glimpse(id)
        │
        ├──► Shared Pool (Character.tree_points) ◄──► DaoDoTree (1 pt) + SideTree (1 pt) + DaoWay (2 pts)
        │       └── GameSession.way_apply(way_id, node_ids) ──► Character.way_nodes_open (SAVE_VERSION = 3)
        │
        ├──► StatSheet.build() Phase 8 (KIND_WAY, O(1) empty fast-exit, Breakdown "The Way: <w> — <n>")
        │
        ├──► FighterCompiler.character_build_file() ──► d["tree_effects"] + Way arts
        │       └── Single C++17 FightCore / NativeLibrary (ADR-0015) & Python fight_core_py
        │       └── RatingService.build_sig(p) (includes ways_unlocked & way_nodes_open)
        │
        ├──► BuildGenerator / WorldTicker (Core Formation+ NPC 1-Way roll, P_npc & power_mult)
        │
        └──► Presentation (ADR-0005 / ADR-0006):
                GameQuery.dao_ways(s) + Advisor (#39 hints)
                ──► DaoDoScreen D1 Tab 3 ("The Way") + WayGraphView + WayGlimpseModal
```

### Key Interfaces

```gdscript
## Pure RefCounted Way graph loader, validator, shared-pool allocator & modifier provider.
class_name DaoWay extends RefCounted
const DATA_FILE := "dao"
static func catalog(gd: GameData) -> Dictionary                           # weak-cached O(1) index over frozen gd.file("dao")
static func constants(gd: GameData) -> Dictionary                         # dao_node_cost, dao_premium, etc.
static func points_spent_total(c: Character, gd: GameData) -> int         # non-start open nodes * dao_node_cost
static func way_state(c: Character, gd: GameData, way_id: String) -> String # "unknown"|"glimpsed"|"keystoned"|"mastered"
static func meets_requirement(c: Character, gd: GameData, way: Dictionary) -> bool
static func eligible_ways(c: Character, gd: GameData) -> Array            # canonical sorted id order
static func roll_glimpse_offer(c: Character, gd: GameData, game_seed_str: String, offer_bonus: int = 0) -> Array
static func validate_allocations(c: Character, gd: GameData, way_id: String, node_ids: Array) -> Dictionary
static func apply_allocations(c: Character, gd: GameData, db: WorldDB, way_id: String, node_ids: Array) -> Dictionary
static func reconcile_character(c: Character, gd: GameData) -> Dictionary # idempotent load refund for removed Ways/nodes
static func add_mods_to_sheet(c: Character, gd: GameData, sheet: StatSheet) -> void # O(1) fast-exit when empty
static func held_effects(c: Character, gd: GameData) -> Array             # deduplicated combat Effect names (sorted)
static func held_arts(c: Character, gd: GameData) -> Array                # owned rare Way art IDs (sorted)
static func npc_roll_way(c: Character, gd: GameData, db: WorldDB, game_seed_str: String, rng: RandomNumberGenerator = null) -> String
static func npc_point_split(c: Character, gd: GameData, points_total: int) -> Dictionary # {p_npc, map_points, power_mult}
```

```gdscript
## GameSession additions (ADR-0006 marked facade)
## Action. Commits a Way pick (or "" to decline) from pending_way_glimpse.
func way_pick_glimpse(way_id: String) -> Dictionary
## Action. Allocates ordered Way nodes all-or-nothing at dao_node_cost (2 pts/node).
func way_apply(way_id: String, node_ids: Array) -> Dictionary

## GameQuery addition (pure-peek deep copy)
static func dao_ways(s: GameSession) -> Dictionary
```

### Implementation Guidelines
- **Never read `assets/data/dao.json` via `FileAccess` under `src/`** — always read through `gd.file("dao")` (`ADR-0012`).
- **Never mutate frozen `dao.json` dictionaries or arrays** — build read-only weak-cached index tables in `DaoWay`.
- **Never use global RNG or `stable_hash % N`** for Way glimpse offers or NPC Way assignment — always seed a local `RandomNumberGenerator` with `RngUtils.stable_hash("dao_offer:...")` or `"npc_dao:..."` (`ADR-0002`).
- **Never bump `SAVE_VERSION` to `4`** — persist `ways_unlocked`, `way_nodes_open`, `way_glimpses_used`, and `pending_way_glimpse` additively under `SAVE_VERSION = 3` (`ADR-0011`).
- **Never compute Way combat effects in a separate GDScript loop or C++ engine fork** — route all Way combat Effects through `assets/data/combat_effects.json` and `d["tree_effects"]` into the single C++17 `FightCore` engine (`ADR-0015`).
- **Never route Way breakthrough stat lines through `KIND_TREE`** — use `StatSheet.KIND_WAY` so they count under the `10 pp` q-extras ceiling (`AC-DAO-18`).
- **Never bypass `GameQuery.dao_ways(s)` or `TooltipLayer.set_tip()` in `DaoDoScreen` / `WayGraphView` / `WayGlimpseModal`** (`ADR-0005`, `ADR-0006`).

## Alternatives Considered

### Alternative 1: 94 Separate JSON Files (`assets/data/dao/<slug>.json`)
- **Description:** Store one JSON file per Way inside an `assets/data/dao/` subdirectory loaded lazily on demand.
- **Pros:** Smaller individual files for hand-editing.
- **Cons:** Violates `ADR-0012`'s flat top-level `DataRegistry.load_dir()` rule (which strictly excludes subdirectories so `assets/data/l10n/` stays out of `_files` and `data.bin`), adds 94 separate `FileAccess` opens at startup or breaks frozen immutable snapshots for rating workers when an NPC or player Way compiles.
- **Rejection Reason:** One flat-indexed `assets/data/dao.json` (`~450 KB` Alpha, `~3.2 MB` full 94-Way) fits comfortably inside `DataRegistry`'s flat scan, recursive `freeze()`, and `data.bin` snapshot contract with `< 15 ms` load time. Authoring still stays modular in `tools/design/dao/` scripts that compile into `assets/data/dao.json`.

### Alternative 2: Separate Skill-Point Currency for The Way
- **Description:** Grant dedicated "Dao Insight Points" on realms/events instead of sharing `Character.tree_points` with `#10` Đạo Đồ.
- **Pros:** Simpler UI accounting without modifying `SideTree.shared_point_budget()`.
- **Cons:** Directly contradicts `design/gdd/dao.md` Rule 7, Pillar 3 build trade-offs, and **Locked Ruling A1** (`dao_node_cost = 2`, `dao_premium = 1.0`, exact W/pt parity with `#10` Đạo Đồ).
- **Rejection Reason:** Violates ratified GDD and Locked Ruling A1.

### Alternative 3: Per-Node Way Graph Allocation for NPCs
- **Description:** Run a native or GDScript graph allocator over each Core Formation+ NPC's 150-node Way graph during worldgen and realm-ups.
- **Pros:** NPCs would hold concrete Way Effects in fights.
- **Cons:** Adds ~700+ Core Formation+ NPC Way allocations to worldgen and save size (~100+ KB save bloat) and contradicts `design/gdd/dao.md` Rule 11 & Formulas D3 (`power_mult`, zero per-node NPC state).
- **Rejection Reason:** `dao.md` Rule 11 explicitly specifies abstract `P_npc` / `power_mult` with zero per-node NPC state; concrete NPC Way graphs remain out of scope unless a future post-Alpha balance pass explicitly requests them.

### Alternative 4: Separate Full-Screen `TheWayScreen` Instead of `DaoDoScreen` `D1` Tab 3
- **Description:** Create a standalone full-screen window with its own HUD button and hotkey.
- **Pros:** Smaller `DaoDoScreen` script.
- **Cons:** Duplicates the shared `D1` Points counter, `Keep / Discard / Cancel` guard, `EscRouter` stack, and `TooltipLayer` Points breakdown, and ignores the `D1` `Tab bar` slot explicitly reserved in `design/ux/dao-do-view.md:42–45` and built in `m2-gd-007`.
- **Rejection Reason:** Activating `DaoDoScreen`'s reserved 3rd `D1` tab keeps one unified shared-point experience across `Đạo Đồ`, `Side-Trees`, and `The Way`.

## Consequences

### Positive
- Clears the final pre-code architecture gate (`TR-dao-001`), unblocking Milestone 3 Epic `m3-the-way-alpha` (`31/32` active TRs = `96.9%` covered by Accepted ADRs; `100%` of Alpha/M3 TRs covered).
- Guarantees **zero schema or code churn** when Phase D scales from 12 Alpha flagship Ways to all 94 catalogue Ways.
- Zero new C++ combat engine forks (`ADR-0015`) and zero `SAVE_VERSION` bumps (`ADR-0011`).
- Enforces **Locked Ruling A1** (`dao_node_cost = 2`, `dao_premium = 1.0`) both in data linting and runtime shared-pool accounting.

### Negative
- Increases `assets/data/dao.json` + `data.bin` size by `~0.45 MB` in Alpha and `~3.2 MB` at full 94-Way Phase D scale (well within budget).
- Adds a new `pending_way_glimpse` blocker state to `GameSession.pending_blocker()`, `to_dict()`, and `load_dict()` pre-mutation validation.

### Neutral
- Out-of-fight Way Effects (e.g., Time herb ageing, Space travel, risky breakthrough Effects) reuse the established `ADR-0004` / `m2-gd-006` pattern (`not_run: true` in `combat_effects.json` + dedicated domain hooks) rather than inventing a new Effect subsystem.

## Risks
- **Capstone op gaps in `native/fight_core/src/`:** A flagship Way capstone might need a combat primitive not yet in `combat_effects.json`. *Mitigation:* Story 003 audits all 12 flagship Ways' Effects against `EffectCompiler` / `pack_common.hpp` up front; any needed generic op lands once in `native/fight_core/src/` with full `build.sh` + `build_py.sh` rebuild and golden regression checks (`ADR-0015`), while strictly non-combat Effects stay in domain hooks.
- **94-Way load/RAM scaling in Phase D:** Extrapolating from 12 Ways to 94 Ways could exceed `< 15 ms` if `DaoWay` builds eager `Dictionary` clones per Way. *Mitigation:* `DaoWay` caches lightweight `PackedInt32Array` adjacency lists over frozen `GameData` arrays (zero deep-copying of node dicts) and Story 001 includes a 94-Way synthetic stress benchmark test asserting `< 15 ms` load and `<= 4 MB` RAM.
- **Parallel M3 localization file contention:** `m3-localization` runs in parallel during M3. *Mitigation:* `m3-the-way-alpha` touches zero `.po` files or `src/ui/l10n/` files, keeping all new UI labels cleanly structured for `Loc` follow-up integration.

## GDD Requirements Addressed

| GDD System | Requirement | How This ADR Addresses It |
|---|---|---|
| `design/gdd/dao.md` | `TR-dao-001`: 94 Ways, each a graph of about 150 nodes (`110–170`), 5 facets, 2–6 capstones at depth `>= 10` | Decision 1: Flat-indexed `assets/data/dao.json` (`schema_version: 1`) + `DaoWay` weak-cached O(1) index + `lint_dao.py` (`AC-DAO-01`, `21`–`23`, `26`–`28`), scoped to 12 flagship Ways for Alpha and expandable to 94 via data only |
| `design/gdd/dao.md`, `dao-do.md` | Locked Ruling A1 (`dao_node_cost = 2`, `dao_premium = 1.0`, exact W/pt parity, shared pool, no respec) | Decision 2: Unified `SideTree.shared_point_budget()` + `DaoWay.apply_allocations()` all-or-nothing validation (`AC-DAO-02`, `03`, `07`, `08`) |
| `design/gdd/dao.md` | Rules 5, 6, 9, Formulas D2: Event-driven `dao_glimpse` (`3` offered, pick `1`, max `4`/life, deterministic Fisher–Yates) | Decision 3: Keyed RNG `"dao_offer:<seed>:<cid>:<realm>"` + `EventValidator`/`EventResolver` + `GameSession.way_pick_glimpse()` (`AC-DAO-04`, `05`, `06`, `14`, `17`) |
| `design/gdd/dao.md`, `save-load.md` | `TR-save-001`, `TR-save-002`: Persistence & data-removal refund migration | Decision 4: Additive `SAVE_VERSION = 3` fields (`ways_unlocked`, `way_nodes_open`, `way_glimpses_used`, `pending_way_glimpse`) + idempotent `DaoWay.reconcile_character()` (`AC-DAO-13`, `19`, `24`) |
| `design/gdd/dao.md`, `character-stats.md`, `combat.md`, `power-rankings.md` | `TR-stats-001`, `TR-modifiers-001`, `TR-effects-001`, `TR-combat-001..002`, NPC Formulas D3 | Decision 5: `StatSheet` Phase 8 `KIND_WAY` (`AC-DAO-09`, `18`), shared `combat_effects.json` + single C++17 `FightCore`, `RatingService.build_sig(p)`, and Core Formation+ NPC roll + `P_npc` / `power_mult` (`AC-DAO-11`, `12`, `16`, `25`) |
| `design/gdd/dao.md`, `design/ux/dao-do-view.md` | `TR-ui-002`, `TR-session-001`: Way list, graph UI, glimpse modal, Advisor hooks | Decision 6: `DaoDoScreen` 3rd `D1` tab (`WayGraphView`), `WayGlimpseModal`, pure-peek `GameQuery.dao_ways()`, `Advisor` `#39` hints (`AC-DAO-15`) |

## Performance Implications
- **Load time (`dao.json` parse + `DataRegistry.validate_json_value()` + post-order `freeze()` + `DaoWay` index build):** **`< 15 ms`** at full 94-Way (~14,100-node) scale (`< 3 ms` for 12-Way Alpha).
- **RAM footprint:** **`<= 4 MB`** total (parsed frozen `dao.json` + `DaoWay` `PackedInt32Array` adjacency cache) at full 94-Way scale (`<= 0.7 MB` for 12-Way Alpha).
- **`data.bin` snapshot impact:** `+0.45 MB` Alpha / `+3.2 MB` full 94-Way (total `data.bin` remains `<= 20 MiB`, well within `ADR-0012` worker load budgets).
- **`StatSheet.build()` Phase 8:** **`O(1)` fast-exit** when `c.way_nodes_open.is_empty()` (`0` allocations); `< 0.05 ms` overhead for a player with 4 glimpsed Ways, keeping total `StatSheet.build()` **`< 0.5 ms`** (`ADR-0013`).
- **Combat & Ratings (`ADR-0015`):** Zero additional boundary crossings per fight; Way Effects pack into `NativeProfile` once at compile time (`<= 0.29–4.8 ms/fight`, well under `TR-combat-002` `50 ms`).
- **UI responsiveness (`ADR-0005`):** `DaoDoScreen` `The Way` tab open/switch `<= 200 ms`; 150-node canvas pan/zoom/hover redraw `<= 16.7 ms` (never `> 33 ms`).

## Migration Plan
1. **Pre-code gate (this ADR):** Register `ADR-0016` in `docs/architecture/architecture.md`, `docs/architecture/tr-registry.yaml`, and `docs/architecture/control-manifest.md`; decompose `m3-the-way-alpha` into 4 sequential stories (`story-001` through `story-004`).
2. **Story 001 (`m3-way-001`):** Author `assets/data/dao.json` (`schema_version: 1`, 12 flagship Ways), `tools/design/dao/lint_dao.py`, and `src/gameplay/dao/dao_way.gd` graph loader + 94-Way synthetic perf test.
3. **Story 002 (`m3-way-002`):** Wire `Character` additive `SAVE_VERSION = 3` fields, `SideTree.shared_point_budget()` integration, `EventValidator`/`EventResolver` `dao_glimpse`, `GameSession` (`way_pick_glimpse`, `way_apply`, `pending_way_glimpse`), `GameQuery.dao_ways()`, `StatSheet` Phase 8 `KIND_WAY`, and `Advisor` `#39` hooks.
4. **Story 003 (`m3-way-003`):** Wire Way combat Effects & capstones into `combat_effects.json`, `FighterCompiler`, `RatingService.build_sig(p)`, and Core Formation+ NPC Way assignment (`Formulas D3` `P_npc`/`power_mult`), with GdUnit4 + Python `test_engine.py` / `parity_export.py` parity verification.
5. **Story 004 (`m3-way-004`):** Activate `DaoDoScreen` `D1` Tab 3 (`The Way`), build `WayGraphView` and `WayGlimpseModal`, pass frontend-rule & no-builtin-tooltip tests, and capture 4 visually inspected windowed screenshots at `1280×720` and `1920×1080`.
6. **Phase D (post-Alpha):** Author and lint the remaining ~82 Ways into `assets/data/dao.json` + `combat_effects.json` with zero schema or engine changes.

## Validation Criteria
- `tools/design/dao/lint_dao.py` and GdUnit4 `tests/unit/dao/dao_way_loader_test.gd` pass all `AC-DAO-01`, `02`, `03`, `21`, `22`, `23`, `26`, `27`, `28` checks plus synthetic 94-Way `< 15 ms` / `<= 4 MB` stress test.
- `tests/integration/dao/dao_way_session_test.gd` verifies `AC-DAO-04`–`09`, `13`, `14`, `17`, `18`, `19`, `24`, shared-pool invariant, `SAVE_VERSION = 3` round-trip, and `GameQuery.dao_ways()` pure-peek immutability.
- `tests/integration/dao/dao_way_combat_and_npc_test.gd` + Python `test_engine.py` & `parity_export.py --check --quick` verify Way capstones in `FightCore`, `RatingService.build_sig(p)`, and `AC-DAO-11`, `12`, `16`, `25`.
- `tests/integration/ui/ui_the_way_test.gd` + `ui_frontend_rule_test.gd` + `ui_no_builtin_tooltips_test.gd` pass with `0` violations, and 4 retained PNG screenshots in `production/qa/evidence/` pass visual inspection at `1280×720` and `1920×1080` (`AC-DAO-15`).

## Amendment (2026-12-03) — Shipped 93-Way Packed Format, R15b Avatar Slot, Themed Glimpses & `dao_slip`

Supersedes the pre-Wave-3 12-Way Alpha scope notes above where expanded by the shipped 2026-12-02/03 implementation (all core `ADR-0016` invariants — `dao_node_cost = 2`, `dao_premium = 1.0`, `SAVE_VERSION = 3`, single C++17 `FightCore`, and `GameQuery` pure-peek — remain unchanged):

1. **Packed Pure-JSON 93-Way Wire Format (`assets/data/dao.json`, `DaoWay._decode_packed_way()`):**
   - Ships all **93 live Ways** across 10 categories (`13,817` nodes, `16,935` edges, `330` capstones, `1,722` unique Way Effects across `1,723` Dao-hosted `combat_effects.json` entries including `1` Way Art rider `song-of-heavens-pipes`, with `0` legacy omissions; `#83` ◇ *Binh Đạo* is archived whole pending a future mass-battle extension).
   - Each Way stores geometry, modifiers, and edges in compact pure-JSON packed arrays/strings (`nodes_pack` incl. optional col-8 `art`, `mods_pack`, `edges_pack`, plus `node_count` and `edge_count` integrity fields) so `DataRegistry.load_dir()` passes pure-JSON validation, recursive `freeze()`, and `data.bin` snapshotting within the `< 15 ms` / `<= 4 MB` budgets. `DaoWay` decodes lazily into a thread-safe weak-cached CSR `PackedInt32Array` adjacency index without mutating frozen `GameData`, and `lint_dao.py` / `DaoWay.validate_catalog()` validate unpacked node records.
2. **R15b 5th Dao Slot (*The Avatar Walks* / `phan_than`):**
   - Opening *The Avatar Walks* raises `DaoWay.max_ways(c, gd)` from `BASE_MAX_WAYS = 4` to `AVATAR_MAX_WAYS = 5`, activates the once-per-life `"avatar"` glimpse slot key (`DaoWay.AVATAR_GLIMPSE_KEY = "avatar"`, `DaoWay.glimpse_slot_key()`), persists the 5th Way ID in additive `SAVE_VERSION = 3` field `Character.avatar_way_id`, and scales stat-line values of `avatar_way_id` by `AVATAR_STAT_SCALE = 0.5` across `add_mods_to_sheet()`, `add_mods_numeric()`, and `add_mods_combat()` while preserving Effects and capstones at full effect.
   - `RatingService.build_sig(p)` (`src/gameplay/combat/ranking/rating_service.gd`) fingerprints normalized `ways_unlocked`, `way_nodes_open`, **and non-empty `avatar_way_id`** (tested in `rating_service_test.gd`) so R15b 5th-Way stat scaling invalidates cached Elo ratings directly.
3. **Themed Glimpses, Event Engine World Content & Year-0 Cast Daos:**
   - `DaoWay.roll_glimpse_offer()` supports optional `preferred_ways`, `preferred_category`, and `offer_bonus` (e.g., `+1` at Lineage Sanctums for up to 4 cards), pinning eligible matching Ways to Card #1+ via keyed stream `"dao_offer_themed:<seed>:<cid>:<slot>:<theme>"` (still `0` draws on `session.rng`, strictly obeying `meets_requirement()`).
   - `EventConditions` implements `player_has_way`, `player_can_glimpse_way`, and `npc_has_scripted_dao`, driving `ev_dao_glimpse_natural_pulse`, `ev_dao_glimpse_insight` (gated on `player_can_glimpse_way`), **10** bespoke Category Lineage Heritage Stories (20 stage events), **93** bespoke player Way Comprehension Trials (`ev_dao_trial_<way_id>`), and **202** living Kết Đan+ Year-0 Cast Elders (`133` Held + `69` Scripted Awakening via `npc_dao_awaken`).
4. **Way-Attuned & Unattuned `dao_slip` (*Đạo Giản*, `TreasureEffects._use_dao_slip()`):**
   - Non-fungible Way-attuned slips (`way_id != ""`, awarded by Way Trials) pin `way_id` to Card #1 (`source_event: "dao_slip:<way_id>"`) when unheld & eligible, or consume for Dao Resonance (`+1 tree_point` once per Way tracked in `dao_slip_res:<way_id>`, `0.15 × stage_cost` tu vi and `-5` tâm ma on repeats) when already held. Unattuned slips (`way_id == ""`, awarded by the 10 Lineage Heritage Stories) open a generic unpinned glimpse (`source_event: "dao_slip"`). Ineligible uses refuse cleanly and retain the item in inventory.
5. **Track B/C `FightCore` & UI Integration:**
   - Single C++17 `FightCore` executes Track B/C primitives (`R4` `free_slots[kind]`, `R8` situation-gated `prep_choices` exposed in `FightScreen`, `R9` `ground_tag` domains, `R30` `swap_loadout`/`remove_art`/`copy_foe_art`/`max_guards_per_art`, `R35` `batch_grow`/`batch_decay_*`, `R37` `snap_cd_to_pulse`/`cost_over_pulse`/`body_as_L3`/`unscoped_to_scope`/`leech_on_ticks`) with zero engine forks.

## Related
- `design/gdd/dao.md` (`#39` The Way, Locked Ruling A1 2026-11-29)
- `design/ux/dao-do-view.md` (`D1` Tab bar reservation)
- `docs/architecture/adr-0001-combat-engine-in-godot.md`, `adr-0002-random-streams.md`, `adr-0003-fight-based-power-ratings.md`, `adr-0004-dao-do-from-the-drawn-map.md`, `adr-0005-tooltip-layer.md`, `adr-0006-game-session-facade.md`, `adr-0010-string-externalization.md`, `adr-0011-save-format-and-worlddb-persistence.md`, `adr-0012-data-driven-config-and-registry.md`, `adr-0013-stat-sheet-and-provider-interface.md`, `adr-0014-world-scale-and-simulation-budget.md`, `adr-0015-native-fight-core.md`
- `production/epics/m3-the-way-alpha/EPIC.md`
- `tools/design/dao_do_rework/regions/dao_sword.py` (approved Sword pilot v2)
